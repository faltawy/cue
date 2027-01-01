import Foundation

/// Streams one side of the call to a speech service, and reconnects when the connection drops.
private actor SpeechStream {
  private static let maxQueued = 16_000 * 2 * 30  // 30 seconds of audio, kept while reconnecting
  private static let maxRetries = 5

  private let name: String
  private var service: any SpeechService
  private let endpoint: URL?
  private let emit: @Sendable (SpeechEvent) -> Void
  private let close: @Sendable () -> Void
  private var socket: URLSessionWebSocketTask?
  private var queued = Data()
  private var finishing = false
  private var ended = false
  private var retries = 0
  private var lastSent = ContinuousClock.now
  private var keepAlive: Task<Void, Never>?

  init(
    name: String, service: any SpeechService, endpoint: URL?, emit: @escaping @Sendable (SpeechEvent) -> Void, close: @escaping @Sendable () -> Void
  ) {
    (self.name, self.service, self.endpoint, self.emit, self.close) = (name, service, endpoint, emit, close)
  }

  func connect() async {
    var request = service.request
    if let endpoint, let url = request.url, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) {
      (parts.scheme, parts.host, parts.port) = (endpoint.scheme, endpoint.host(), endpoint.port)
      request.url = parts.url
    }
    let socket = URLSession.shared.webSocketTask(with: request)
    self.socket = socket
    socket.resume()
    Task { await receive(from: socket) }
    do { if let hello = service.hello { try await socket.send(.string(hello)) } } catch { return }  // `receive` sees it too.
    keepAlive?.cancel()
    keepAlive = Task { await self.stayOpen() }
    await drain()
    if finishing { try? await socket.send(service.finish) }
  }

  func send(_ data: Data) async {
    guard !ended, !finishing else { return }
    queued.append(data)
    if queued.count > Self.maxQueued { queued.removeFirst(queued.count - Self.maxQueued) }
    await drain()
  }

  func finish() async {
    guard !ended, !finishing else { return }
    await drain()
    finishing = true
    try? await socket?.send(service.finish)
    for _ in 0..<50 where !ended { try? await Task.sleep(for: .milliseconds(100)) }
    end()
  }

  private func drain() async {
    guard let socket, socket.closeCode == .invalid, !queued.isEmpty else { return }
    let data = queued
    queued = Data()
    lastSent = .now
    do { try await socket.send(service.audio(data)) } catch { queued = data + queued }
  }

  private func stayOpen() async {
    while !Task.isCancelled, !ended {
      try? await Task.sleep(for: .seconds(3))
      if !finishing, lastSent.duration(to: .now) > .seconds(3) { try? await socket?.send(service.keepAlive) }
    }
  }

  private func receive(from socket: URLSessionWebSocketTask) async {
    while !ended, socket === self.socket {
      do {
        guard case .string(let text) = try await socket.receive() else { continue }
        for signal in try service.read(text) {
          switch signal {
          case .speech(let event):
            retries = 0
            emit(event)
          case .finished: end()
          case .refused(let reason): return refuse(reason)
          case .dropped(let reason): return await dropped(reason)
          }
        }
      } catch {
        guard socket === self.socket else { return }
        Log.error("the transcription service hung up", error)
        // A wrong key can also be turned away before the connection opens.
        if let status = (socket.response as? HTTPURLResponse)?.statusCode, (400..<500).contains(status), status != 408, status != 429 {
          return refuse([401, 403].contains(status) ? "the key wasn't accepted" : "the connection was refused (\(status))")
        }
        return await dropped(error.localizedDescription)
      }
    }
  }

  private func refuse(_ reason: String) {
    if !finishing { emit(.failed("\(name): \(reason)")) }
    end()
  }

  private func dropped(_ reason: String) async {
    guard !ended else { return }
    socket?.cancel()
    socket = nil
    service.flush().forEach(emit)
    guard !finishing, retries < Self.maxRetries else {
      if !finishing { emit(.failed("Lost the connection to \(name): \(reason)")) }
      end()
      return
    }
    retries += 1
    try? await Task.sleep(for: .seconds(retries))
    if !ended { await connect() }
  }

  private func end() {
    guard !ended else { return }
    ended = true
    keepAlive?.cancel()
    service.flush().forEach(emit)
    socket?.cancel(with: .normalClosure, reason: nil)
    close()
  }
}

/// One per side of the call. Takes 16 kHz 16-bit mono audio; `events` ends once the last words are in.
protocol Transcribing: Sendable {
  var events: AsyncStream<SpeechEvent> { get }
  func start()
  func send(_ data: Data)
  func finish() async
}

/// Uses a service on the internet.
final class Transcriber: Transcribing {
  let events: AsyncStream<SpeechEvent>
  private let audio: AsyncStream<Data>.Continuation
  private let stream: SpeechStream
  private let pump: Task<Void, Never>

  /// `endpoint` sends it to another host, for checking against a stand-in server.
  init(name: String, service: any SpeechService, endpoint: URL? = nil) {
    let (events, out) = AsyncStream.makeStream(of: SpeechEvent.self)
    let (chunks, audio) = AsyncStream.makeStream(of: Data.self)
    let stream = SpeechStream(name: name, service: service, endpoint: endpoint, emit: { out.yield($0) }, close: { out.finish() })
    self.events = events
    self.audio = audio
    self.stream = stream
    pump = Task { for await chunk in chunks { await stream.send(chunk) } }
  }

  func start() { Task { await stream.connect() } }
  func send(_ data: Data) { if !data.isEmpty { audio.yield(data) } }
  func finish() async {
    audio.finish()
    await pump.value
    await stream.finish()
  }
}
