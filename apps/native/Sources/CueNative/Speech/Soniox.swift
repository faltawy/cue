import Foundation

struct Soniox: SpeechService {
  static let languages = """
    af ar az be bg bn bs ca cs cy da de el en es et eu fa fi fr gl gu he hi hr hu id is it ja kk kn ko lt lv mk ml mr ms nl no pa pl pt ro ru sk \
    sl sq sr su sv sw ta te th tl tr uk ur uz vi zh
    """.components(separatedBy: " ")

  let request: URLRequest
  let hello: String?
  let keepAlive = Frame.string(#"{"type":"keepalive"}"#)
  let finish = Frame.string("")
  private var sentences = SentenceBuilder()

  init(key: String, separateSpeakers: Bool, terms: [String], expected: [String]) {
    var request = URLRequest(url: URL(string: "wss://stt-rt.soniox.com/transcribe-websocket")!)
    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    self.request = request
    var config: [String: Any] = [
      "model": "stt-rt-v6", "audio_format": "pcm_s16le", "sample_rate": 16_000, "num_channels": 1,
      "enable_endpoint_detection": true, "enable_speaker_diarization": separateSpeakers,
      "context": ["terms": terms],
    ]
    if !expected.isEmpty { config["language_hints"] = expected }
    hello = (try? JSONSerialization.data(withJSONObject: config)).map { String(decoding: $0, as: UTF8.self) }
  }

  private struct Message: Decodable {
    struct Token: Decodable {
      let text: String
      let isFinal: Bool?
      let speaker: Speaker?
    }
    /// Sent as "1" or 1.
    struct Speaker: Decodable {
      let number: Int?
      init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        number = if let text = try? value.decode(String.self) { Int(text) } else { try value.decode(Int.self) }
      }
    }
    let tokens: [Token]?
    let finished: Bool?
    let errorCode: Int?
    let errorMessage: String?
  }

  mutating func read(_ message: String) throws -> [SpeechSignal] {
    let message = try Self.decode(Message.self, message)
    if let error = message.errorMessage {
      let hopeless = message.errorCode.map { (400..<500).contains($0) && $0 != 408 && $0 != 429 } ?? false
      return [hopeless ? .refused(error) : .dropped(error)]
    }
    let tokens = (message.tokens ?? []).map {
      ["<end>", "<fin>"].contains($0.text) ? .end : SpeechToken(text: $0.text, isFinal: $0.isFinal == true, speaker: $0.speaker?.number)
    }
    return sentences.take(tokens).map(SpeechSignal.speech) + (message.finished == true ? [.finished] : [])
  }

  mutating func flush() -> [SpeechEvent] { sentences.flush() }
}
