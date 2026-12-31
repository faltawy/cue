import Observation

/// Speaking a question instead of typing it, with the same transcription as the calls.
@MainActor @Observable
final class Dictation {
  private(set) var listening = false
  /// What is being said right now.
  private(set) var words = ""
  @ObservationIgnored private var microphone: Microphone?
  @ObservationIgnored private var transcriber: (any Transcribing)?

  /// `write` gets each finished sentence.
  func start(with provider: SpeechProvider, _ setup: SpeechSetup, write: @escaping (String) -> Void) async throws {
    guard !listening else { return }
    let transcriber = provider.transcriber(setup, separateSpeakers: false)
    let microphone = Microphone()
    (self.transcriber, self.microphone, listening, words) = (transcriber, microphone, true, "")
    do {
      try await microphone.start { buffer, _ in transcriber.send(buffer.int16Data) }
    } catch {
      (self.transcriber, self.microphone, listening) = (nil, nil, false)
      throw error
    }
    transcriber.start()
    defer { end() }
    for await event in transcriber.events {
      switch event {
      case .partial(let text, _): words = text
      case .final(let text, _):
        words = ""
        write(text)
      case .failed(let reason): throw CueError(reason)
      }
    }
  }

  /// The last words still arrive.
  func finish() async {
    microphone?.stop()
    microphone = nil
    await transcriber?.finish()
  }

  private func end() {
    microphone?.stop()
    (microphone, transcriber, listening, words) = (nil, nil, false, "")
  }
}
