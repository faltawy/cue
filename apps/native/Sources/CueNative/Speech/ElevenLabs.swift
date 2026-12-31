import Foundation

struct ElevenLabs: SpeechService {
  let request: URLRequest
  private var unfinished = ""

  init(key: String, terms: [String]) {
    let query = [("model_id", "scribe_v3_live"), ("audio_format", "pcm_16000"), ("commit_strategy", "vad"), ("multilang_mode", "true")]
    var request = URLRequest(url: Self.url("wss://api.elevenlabs.io/v1/speech-to-text/realtime", query + terms.map { ("keyterms", $0) }))
    request.setValue(key, forHTTPHeaderField: "xi-api-key")
    self.request = request
  }

  /// It has no keep-alive message; a little silence does the same.
  var keepAlive: Frame { audio(Data(count: 3_200)) }
  var finish: Frame { Self.chunk(Data(), commit: true) }
  func audio(_ data: Data) -> Frame { Self.chunk(data, commit: false) }

  private static func chunk(_ data: Data, commit: Bool) -> Frame {
    .string(#"{"message_type":"input_audio_chunk","audio_base_64":"\#(data.base64EncodedString())","commit":\#(commit),"sample_rate":16000}"#)
  }

  private struct Message: Decodable {
    let messageType: String
    let text: String?
    let error: String?
  }

  mutating func read(_ message: String) throws -> [SpeechSignal] {
    let message = try Self.decode(Message.self, message)
    let text = (message.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    switch message.messageType {
    case "partial_transcript":
      guard !text.isEmpty else { return [] }
      unfinished = text
      return [.speech(.partial(text, speaker: nil))]
    case "committed_transcript":
      unfinished = ""
      return text.isEmpty ? [] : [.speech(.final(text, speaker: nil))]
    case "auth_error", "quota_exceeded", "unaccepted_terms", "invalid_request", "input_error":
      return [.refused(message.error ?? message.messageType)]
    default:
      return message.error.map { [.dropped($0)] } ?? []
    }
  }

  mutating func flush() -> [SpeechEvent] {
    defer { unfinished = "" }
    return unfinished.isEmpty ? [] : [.final(unfinished, speaker: nil)]
  }
}
