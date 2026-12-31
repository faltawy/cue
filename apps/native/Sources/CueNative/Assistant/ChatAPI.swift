import Foundation

/// Any service with OpenAI's chat API: OpenAI, Gemini, OpenRouter, Ollama and others.
actor ChatAPI: Assistant {
  struct Server: Sendable {
    let name: String
    let baseURL: String
    let key: String
    var needsKey = false
  }

  private let server: Server
  private let model: String
  private let system: String
  private var history: [[String: Any]] = []
  private var running: Task<Void, Never>?

  init(server: Server, model: String, system: String) {
    (self.server, self.model, self.system) = (server, model, system)
  }

  var remembers: Bool { !history.isEmpty }

  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent> {
    let pictures: [[String: Any]] = images.map { ["type": "image_url", "image_url": ["url": "data:image/png;base64,\($0.base64EncodedString())"]] }
    history.append(["role": "user", "content": pictures.isEmpty ? text : pictures + [["type": "text", "text": text]]])
    let (events, out) = AsyncStream.makeStream(of: AssistantEvent.self)
    running = Task { await run(out) }
    return events
  }

  func interrupt() { running?.cancel() }

  func stop() {
    interrupt()
    history = []
  }

  private func run(_ out: AsyncStream<AssistantEvent>.Continuation) async {
    defer { out.finish() }
    var answer = ""
    do {
      guard !server.needsKey || !server.key.isEmpty else { throw CueError("Add your \(server.name) key in Settings.") }
      guard !model.isEmpty else { throw CueError("Choose a \(server.name) model in Settings.") }
      var request = try Self.request(server, "chat/completions")
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      let messages: [[String: Any]] = [["role": "system", "content": system]] + history
      request.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "stream": true, "messages": messages])
      let (bytes, response) = try await URLSession.shared.bytes(for: request)
      if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
        throw Self.failure(server, status, try await bytes.reduce(into: Data()) { $0.append($1) })
      }
      for try await line in bytes.lines where line.hasPrefix("data:") {
        let data = Data(line.dropFirst(5).utf8)
        if let chunk = try? JSONDecoder().decode(Chunk.self, from: data), let text = chunk.choices.first?.delta?.content {
          answer += text
          out.yield(.text(text))
        } else if let problem = try? JSONDecoder().decode(Problem.self, from: data) {
          throw CueError("\(server.name): \(problem.error.message)")
        }
      }
      guard !answer.isEmpty else { throw CueError("\(server.name) sent an empty answer.") }
      history.append(["role": "assistant", "content": answer])
      out.yield(.done)
    } catch {
      guard !Task.isCancelled else {
        if !answer.isEmpty { history.append(["role": "assistant", "content": answer]) }
        out.yield(.done)
        return
      }
      out.yield(.failed(error.localizedDescription))
    }
  }

  static func models(of server: Server) async throws -> [String] {
    struct List: Decodable {
      struct Model: Decodable { let id: String }
      let data: [Model]
    }
    let (data, response) = try await URLSession.shared.data(for: request(server, "models"))
    if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw failure(server, status, data) }
    return try JSONDecoder().decode(List.self, from: data).data.map { $0.id.hasPrefix("models/") ? String($0.id.dropFirst(7)) : $0.id }.sorted()
  }

  private static func request(_ server: Server, _ path: String) throws -> URLRequest {
    guard let url = URL(string: server.baseURL.trimmingCharacters(in: .whitespaces)), url.scheme?.hasPrefix("http") == true else {
      throw CueError("\"\(server.baseURL)\" isn't a web address.")
    }
    var request = URLRequest(url: url.appending(path: path), timeoutInterval: 60)
    if !server.key.isEmpty { request.setValue("Bearer \(server.key)", forHTTPHeaderField: "Authorization") }
    return request
  }

  private static func failure(_ server: Server, _ status: Int, _ body: Data) -> CueError {
    // Gemini wraps the same thing in a list.
    let problem = (try? JSONDecoder().decode(Problem.self, from: body)) ?? (try? JSONDecoder().decode([Problem].self, from: body))?.first
    return CueError("\(server.name): \(problem?.error.message ?? "error \(status)")")
  }

  private struct Chunk: Decodable {
    struct Choice: Decodable { let delta: Delta? }
    struct Delta: Decodable { let content: String? }
    let choices: [Choice]
  }
  private struct Problem: Decodable {
    struct Detail: Decodable { let message: String }
    let error: Detail
  }
}
