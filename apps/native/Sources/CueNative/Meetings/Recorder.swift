import AVFAudio
import Observation

/// Records one meeting at a time: both sides' audio, transcribed as it goes.
@MainActor @Observable
final class Recorder {
  enum State { case idle, starting, live, stopping }

  private(set) var state = State.idle
  private(set) var meeting: Meeting?
  private(set) var startedAt: Date?
  /// The other side has been digital silence since the start: nobody is playing sound, or macOS refused.
  private(set) var themSilent = false
  var onLine: ((Line) -> Void)?

  private var microphone: Microphone?
  private var system: SystemAudio?
  private var transcribers: [any Transcribing] = []
  private var readers: [Task<Void, Never>] = []

  func start(_ meeting: Meeting, with provider: SpeechProvider, _ setup: SpeechSetup) async throws {
    guard state == .idle else { return }
    (state, self.meeting, themSilent) = (.starting, meeting, false)
    meeting.problem = nil
    do {
      let now = Date.now
      meeting.date = now
      let mine = try open(.me, for: meeting, since: now, with: provider, setup)
      let theirs = try open(.them, for: meeting, since: now, with: provider, setup)
      let microphone = Microphone()
      self.microphone = microphone
      let echo = EchoFilter()
      try await microphone.start { buffer, time in mine(buffer, echo.clean(buffer, at: time)) }
      let system = SystemAudio()
      self.system = system
      let heard = Heard()
      try system.start { buffer, time in
        if !buffer.isSilent { heard.mark() }
        echo.hear(buffer, at: time)
        theirs(buffer, buffer.int16Data)
      }
      startedAt = now
      state = .live
      Task {
        try? await Task.sleep(for: .seconds(15))
        while state == .live, startedAt == now, !heard.value {
          themSilent = true
          try? await Task.sleep(for: .seconds(1))
        }
        themSilent = false
      }
    } catch {
      await stop()
      throw error
    }
  }

  func stop() async {
    guard state == .live || state == .starting else { return }
    state = .stopping
    microphone?.stop()
    system?.stop()
    (microphone, system) = (nil, nil)
    await withTaskGroup { group in
      for transcriber in transcribers { group.addTask { await transcriber.finish() } }
    }
    for reader in readers { await reader.value }
    (transcribers, readers) = ([], [])
    if let meeting, let startedAt { meeting.duration = Date.now.timeIntervalSince(startedAt) }
    meeting?.save()
    (meeting, startedAt, themSilent) = (nil, nil, false)
    state = .idle
  }

  /// Starts one side's transcription and recording, and returns where its audio goes: what is kept, and what is
  /// written down.
  private func open(_ side: Side, for meeting: Meeting, since start: Date, with provider: SpeechProvider, _ setup: SpeechSetup) throws
    -> @Sendable (_ kept: AVAudioPCMBuffer, _ written: Data) -> Void
  {
    let transcriber = provider.transcriber(setup, separateSpeakers: side == .them)
    let file = "\(side.rawValue).m4a"
    nonisolated(unsafe) let recording = try Recording(at: meeting.folder.appending(path: file)) { Date.now.timeIntervalSince(start) }
    meeting.audio.append(file)
    transcribers.append(transcriber)
    transcriber.start()
    readers.append(
      Task {
        for await event in transcriber.events {
          if case .failed(let reason) = event { meeting.problem = reason }
          if let line = meeting.transcript.apply(event, from: side, at: Date.now.timeIntervalSince(start)) { onLine?(line) }
        }
      })
    return { kept, written in
      do { try recording.write(kept) } catch { NSLog("saving \(side.rawValue) audio failed: \(error)") }
      transcriber.send(written)
    }
  }
}

/// Set from the audio thread, read by the UI.
private final class Heard: @unchecked Sendable {
  private let lock = NSLock()
  private var heard = false
  var value: Bool { lock.withLock { heard } }
  func mark() { lock.withLock { heard = true } }
}
