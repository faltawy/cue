import Foundation

/// What can turn the call into text. All of them stream.
enum SpeechProvider: String, CaseIterable, Identifiable {
  case soniox, deepgram, elevenLabs, tiny, mac
  var id: Self { self }

  var name: String {
    switch self {
    case .soniox: "Soniox"
    case .deepgram: "Deepgram"
    case .elevenLabs: "ElevenLabs"
    case .tiny: "TinyASR"
    case .mac: "Apple"
    }
  }

  var detail: String {
    switch self {
    case .soniox, .deepgram: "Tells the people on the other side apart."
    case .elevenLabs: "Shows everyone on the other side as one voice."
    case .tiny:
      "Free and private: works offline on this Mac, without a key. Gets fewer words right than the services above."
    case .mac: "Free and private: macOS's own. Fine for clear English; it misses most of an Arabic call."
    }
  }

  /// Set for the ones that listen on this Mac. The others are services, and need a key.
  var local: (any LocalSpeech.Type)? {
    switch self {
    case .soniox, .deepgram, .elevenLabs: nil
    case .tiny: TinySpeech.self
    case .mac: MacSpeech.self
    }
  }

  /// The codes of the languages it can be told to expect. It writes down the others too, only not as well.
  var hints: [String] {
    switch self {
    case .soniox: Soniox.languages
    case .deepgram: Deepgram.languages
    case .elevenLabs, .tiny, .mac: []
    }
  }

  /// `endpoint` sends it to another host, for checking against a stand-in server.
  func transcriber(_ setup: SpeechSetup, separateSpeakers: Bool, endpoint: URL? = nil) -> any Transcribing {
    // One it doesn't know can make it refuse the call.
    let (key, terms, expected) = (setup.key, setup.terms, setup.expected.filter(hints.contains))
    let service: any SpeechService
    switch self {
    case .soniox: service = Soniox(key: key, separateSpeakers: separateSpeakers, terms: terms, expected: expected)
    case .deepgram: service = Deepgram(key: key, separateSpeakers: separateSpeakers, terms: terms, expected: expected)
    case .elevenLabs: service = ElevenLabs(key: key, terms: terms)
    case .tiny: return TinyTranscriber(languages: setup.languages, terms: terms)
    case .mac: return MacTranscriber(language: setup.languages.first ?? .current, terms: terms)
    }
    return Transcriber(name: name, service: service, endpoint: endpoint)
  }
}

struct SpeechSetup: Sendable {
  var key = ""
  /// Names and words to expect.
  var terms: [String] = []
  /// For the ones on this Mac, which hear no others.
  var languages = [Locale.current]
  /// For the services.
  var expected: [String] = []
}

enum SpeechSignal: Equatable {
  case speech(SpeechEvent)
  case finished
  /// Trying again won't help: a wrong key, no credit.
  case refused(String)
  case dropped(String)
}

/// How one service talks over its WebSocket. Audio is 16 kHz 16-bit mono.
protocol SpeechService: Sendable {
  typealias Frame = URLSessionWebSocketTask.Message
  var request: URLRequest { get }
  var hello: String? { get }
  /// Sent when there is no audio for a few seconds; every service hangs up on silence.
  var keepAlive: Frame { get }
  /// Asks for the last words.
  var finish: Frame { get }
  func audio(_ data: Data) -> Frame
  mutating func read(_ message: String) throws -> [SpeechSignal]
  /// What was heard but not finished when the connection dropped.
  mutating func flush() -> [SpeechEvent]
}

extension SpeechService {
  var hello: String? { nil }
  func audio(_ data: Data) -> Frame { .data(data) }

  static func url(_ base: String, _ query: [(String, String)]) -> URL {
    var parts = URLComponents(string: base)!
    parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
    return parts.url!
  }

  static func decode<T: Decodable>(_ type: T.Type, _ message: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(type, from: Data(message.utf8))
  }
}
