import AVFAudio
import Foundation

/// A call without a microphone, a service or an AI: the same recording, coach and summary as in a real one, with made-up
/// words, sound and answers.
extension Demo {
  static func hearing(_ said: [(side: Side, speaker: Int?, text: String)] = call, wordsPerSecond: Double = 3) -> Hearing {
    Hearing(
      microphone: { MadeUpSound() }, system: { MadeUpSound() },
      transcriber: { _, _, side in MadeUpSpeech(said, side: side, pace: wordsPerSecond) },
      voice: { _, _ in nil })
  }

  static func assistant(_ prompt: String) -> any Assistant { MadeUpAssistant(prompt) }
}

/// A quiet hum.
private final class MadeUpSound: SoundSource {
  private var humming: Task<Void, Never>?

  func start(_ onBuffer: @escaping SoundHandler) async throws {
    humming = Task.detached {
      while !Task.isCancelled, let buffer = AVAudioPCMBuffer(pcmFormat: Speech16k.format, frameCapacity: 1_600) {
        buffer.frameLength = 1_600
        for frame in 0..<1_600 { buffer.int16ChannelData?[0][frame] = Int16(200 * sin(Double(frame) * 2 * .pi / 160)) }
        onBuffer(buffer, ProcessInfo.processInfo.systemUptime)
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
  }

  func stop() { humming?.cancel() }
}

/// Says its side's lines word by word, each when its turn comes.
private final class MadeUpSpeech: Transcribing {
  let events: AsyncStream<SpeechEvent>
  private let out: AsyncStream<SpeechEvent>.Continuation
  private let said: [(side: Side, speaker: Int?, text: String)]
  private let side: Side
  private let pace: Double
  private nonisolated(unsafe) var speaking: Task<Void, Never>?

  init(_ said: [(side: Side, speaker: Int?, text: String)], side: Side, pace: Double) {
    (events, out) = AsyncStream.makeStream(of: SpeechEvent.self)
    (self.said, self.side, self.pace) = (said, side, pace)
  }

  func start() {
    let started = ContinuousClock.now
    speaking = Task { [said, side, pace, out] in
      var word = 0.0
      for line in said {
        let words = line.text.split(separator: " ")
        for count in 1...words.count {
          word += 1
          do { try await Task.sleep(until: started + .seconds(word / pace)) } catch {
            // Cut off in the middle, what was said so far still counts.
            if line.side == side, count > 1 { out.yield(.final(words.prefix(count - 1).joined(separator: " "), speaker: line.speaker)) }
            return
          }
          if line.side == side { out.yield(.partial(words.prefix(count).joined(separator: " "), speaker: line.speaker)) }
        }
        if line.side == side { out.yield(.final(line.text, speaker: line.speaker)) }
      }
    }
  }

  func send(_: Data) {}

  func finish() async {
    speaking?.cancel()
    await speaking?.value
    out.finish()
  }
}

/// Answers each of Cue's own prompts the way the real ones do.
private actor MadeUpAssistant: Assistant {
  private let prompt: String
  private(set) var remembers = false
  private var answering: Task<Void, Never>?

  init(_ prompt: String) { self.prompt = prompt }

  func ask(_ text: String, images _: [Data]) -> AsyncStream<AssistantEvent> {
    remembers = true
    let (events, out) = AsyncStream.makeStream(of: AssistantEvent.self)
    let reply = reply(to: text)
    answering = Task {
      for word in reply.split(separator: " ", omittingEmptySubsequences: false) {
        if Task.isCancelled { break }
        out.yield(.text("\(word) "))
        try? await Task.sleep(for: .milliseconds(25))
      }
      out.yield(.done)
      out.finish()
    }
    return events
  }

  func interrupt() { answering?.cancel() }

  func stop() {
    interrupt()
    remembers = false
  }

  private func reply(to text: String) -> String {
    switch prompt {
    case Prompts.summary:
      "Title: Annual plan with Noor Trading\n\n# Price\n- 50 people today, maybe 80 later.\n\n# Next Steps\n- **You:** send the offer today."
    case Prompts.wrapUp: json(Demo.wrapUp)
    case let prompt where prompt.hasPrefix(Prompts.nudge): text.contains("What if we grow") ? json(Demo.nudge) : "NOTHING"
    default:
      "Tell them **new people join at the same rate**. You agreed that in Weekly planning.\n\n```move\n\(json(Demo.nudge))\n```"
    }
  }

  private func json(_ value: some Encodable) -> String {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? ""
  }
}
