enum SpeechEvent: Equatable, Sendable {
  /// The sentence so far; replaces the previous partial.
  case partial(String, speaker: Int?)
  /// The sentence is done.
  case final(String, speaker: Int?)
  case failed(String)

  var isFinal: Bool { if case .final = self { true } else { false } }
}

struct SpeechToken {
  let text: String
  let isFinal: Bool
  let speaker: Int?
  static let end = SpeechToken(text: "", isFinal: true, speaker: nil)
  var isEnd: Bool { isFinal && text.isEmpty }
}

/// Turns tokens into sentences: one ends at a pause or when another person starts talking. Final tokens come once;
/// the others are sent again until they are final.
struct SentenceBuilder: Sendable {
  private var done = ""
  private var speaker: Int?

  mutating func take(_ tokens: [SpeechToken]) -> [SpeechEvent] {
    var events: [SpeechEvent] = []
    var tail = ""
    for token in tokens {
      if token.isEnd {
        events += flush()
        continue
      }
      guard token.isFinal else {
        tail += token.text
        continue
      }
      if let who = token.speaker, let speaker, who != speaker { events += flush() }
      speaker = token.speaker ?? speaker
      done += token.text
    }
    let text = (done + tail).trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.isEmpty { events.append(.partial(text, speaker: speaker)) }
    return events
  }

  mutating func flush() -> [SpeechEvent] {
    defer { (done, speaker) = ("", nil) }
    let text = done.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? [] : [.final(text, speaker: speaker)]
  }
}
