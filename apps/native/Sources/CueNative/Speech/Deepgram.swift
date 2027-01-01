import Foundation

struct Deepgram: SpeechService {
  static let languages = """
    af ar be bg bn bs ca cs da de el en es et fa fi fr gl gu he hi hr hu id it ja kn ko lt lv mk mr ms nl no pl pt ro ru sk sl sr sv ta te th tl \
    tr uk vi xh zh zu
    """.components(separatedBy: " ")

  let request: URLRequest
  let keepAlive = Frame.string(#"{"type":"KeepAlive"}"#)
  let finish = Frame.string(#"{"type":"CloseStream"}"#)
  private var sentences = SentenceBuilder()

  init(key: String, separateSpeakers: Bool, terms: [String], expected: [String]) {
    var query = [
      ("model", "nova-3"), ("language", "multi"), ("encoding", "linear16"),
      ("sample_rate", "16000"), ("channels", "1"), ("interim_results", "true"), ("smart_format", "true"), ("endpointing", "300"),
    ]
    if separateSpeakers { query.append(("diarize_model", "latest")) }
    query += expected.map { ("language_hint", $0) } + terms.map { ("keyterm", $0) }
    var request = URLRequest(url: Self.url("wss://api.deepgram.com/v1/listen", query))
    request.setValue("Token \(key)", forHTTPHeaderField: "Authorization")
    self.request = request
  }

  private struct Message: Decodable {
    struct Channel: Decodable { let alternatives: [Alternative] }
    struct Alternative: Decodable {
      let transcript: String
      let words: [Word]?
    }
    struct Word: Decodable {
      let word: String
      let punctuatedWord: String?
      let speaker: Int?
    }
    let type: String
    let isFinal: Bool?
    let speechFinal: Bool?
    let channel: Channel?
    let description: String?
  }
  private struct Kind: Decodable { let type: String }

  mutating func read(_ message: String) throws -> [SpeechSignal] {
    // Other messages reuse the same field names for other things.
    guard try ["Results", "Error"].contains(Self.decode(Kind.self, message).type) else { return [] }
    let message = try Self.decode(Message.self, message)
    if message.type == "Error" { return [.dropped(message.description ?? "unknown error")] }
    let heard = message.channel?.alternatives.first
    let isFinal = message.isFinal == true
    var tokens = (heard?.words ?? []).map {
      SpeechToken(text: " " + ($0.punctuatedWord ?? $0.word), isFinal: isFinal, speaker: $0.speaker.map { $0 + 1 })
    }
    if tokens.isEmpty, let text = heard?.transcript, !text.isEmpty { tokens = [SpeechToken(text: " " + text, isFinal: isFinal, speaker: nil)] }
    if message.speechFinal == true { tokens.append(.end) }
    return sentences.take(tokens).map(SpeechSignal.speech)
  }

  mutating func flush() -> [SpeechEvent] { sentences.flush() }
}
