import Foundation

struct Soniox: SpeechService {
  let request = URLRequest(url: URL(string: "wss://stt-rt.soniox.com/transcribe-websocket")!)
  let hello: String?
  let keepAlive = Frame.string(#"{"type":"keepalive"}"#)
  let finish = Frame.string("")
  private var sentences = SentenceBuilder()

  init(key: String, separateSpeakers: Bool, terms: [String]) {
    let config: [String: Any] = [
      "api_key": key, "model": "stt-rt-v5", "audio_format": "pcm_s16le", "sample_rate": 16_000, "num_channels": 1,
      "language_hints": ["ar", "en"], "enable_endpoint_detection": true, "enable_speaker_diarization": separateSpeakers,
      "context": ["terms": terms],
    ]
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
