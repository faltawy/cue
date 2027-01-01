import CTinyASR
import CryptoKit
import Foundation

/// TinyASR (github.com/dkaraush/tinyasr): small models that listen for one language on this Mac. No key, no cost, and the call
/// never leaves it. On real calls it got more words right than macOS's own recognition, above all in Arabic. With several
/// languages to choose from, it hears which one is being spoken.
enum TinySpeech: LocalSpeech {
  private static let source = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models"
  private static let folder = URL.applicationSupportDirectory.appending(path: "Cue Native/Speech")
  /// Each file is named after the languages it knows, and has the checksum it must match.
  private static let models = [
    "am": "51a75b6df8bdc1b1d220015c5a9849499dfe63b8e1c59b7e9d4fa5777f6bb827",
    "ar": "ab77dcb6a17fd2b4b0d0ecf1534f6b1147ab28dbabcd6e5a4c4340bdd5eeb4e3",
    "be": "550c75a2e67f7d9a8f9a294a30d174ea3d4e6823035ce7905581f034c406f744",
    "bg-sr-hr-bs-sl-mk": "5a0818f88129b4ca15a6e5684901329a056661d9b8b8025d69ac8bb242d9d189",
    "bn": "acf676cdf33b97072f83224a5af7af105f1a4d86d7e448b6a4afc5d387cba791",
    "el": "d3f8672c1908d2bcc34c92ee33b32ea89deea0c0e94559b923d5b4a7f3cc2361",
    "en-es-it-pt": "7f2dcfcf16abd076769291aff538afa48ae08697c1ec69b90c7b9896f28b2e20",
    "en-fa": "026ec5da9f9eede7619f2c18e1fe2766a389dd6368f998572d2edc7cb9e36411",
    "en-km": "3c967ecf85208ef859f8610084df306b844f01a82f072aeda1413f960774d590",
    "en-ru-uk": "5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53",
    "fa": "88dce8f9af55e337f325834222808017fe5764a35e5a8ac52375b4779808e71f",
    "fr-de": "bad824503ae2250abab9004e36e863746e540209e01200a2294314e185a6b226",
    "gu-bn-pa-si-or-as": "5199fb8981ed019731d7baa1b078043607814b9c10ee76f0ef741a4583d9c83d",
    "he": "dcda824d137c690816796803af6dfccaab82beb3a1d9387e446803b12aa2d365",
    "hi-mr-ur": "e3e961db0dfb0fc7508b70015280a1e7aae97d5a458840ca08b7d475e59a94ed",
    "hu-fi-et": "1a9748a89206e1dd0d34111d36e9c26e6ce81118da9258287601adcaaebca353",
    "id-ms": "5f4dc3a9a59b4ffbac3dfcef3cbd487c1859cb3967f38c1400e7a85230ae7eac",
    "ja": "a45ae9ceefd835f445129186d305162ee40a2c7603b2c8bd762e4a51cbb303d7",
    "ka-hy": "28977ea8f4dae34968e1bc8f717dc8c34773fdbad97e5991c4fa369e22e5d73b",
    "kk-ky": "9af0bc3bb49824d7c5e02a9f81118b19d5d8984af75479a8ab18e8e0ccc7bd12",
    "ko": "90628502ceb88b0d06f7d47a0d01f2a2c5be7ff5df940050c8a58837396a24f0",
    "ku": "142e1985f19571e75761fecd7d40d27d67f6c21090e4245cdebbb28205b08ae8",
    "lt-lv": "908d833e27a77289c20ff114b9567e45836d33eb7b79af037df649906b7d6991",
    "mn": "4ad0c074a4996f2e7de27a96504b5967fb53dc218b1c701c7c7b34d87f50f295",
    "my": "d0deec7b8c745e5f66424c3b98e745d300b0c5f881372a040216dfcbdffda7ce",
    "nl-sv-no-da-is-af": "f3953e13b986071c11fc333ae6d9ca973fc0a67e9364fb5203e4ac7082e8d234",
    "pl-cs-sk": "66ecf9a7b787e9dc77e8b1eb56357e38f309101ea8c531825b34961f8da891fd",
    "ro-sq": "3ded1e7a2330cf38ebabbf1521d90f91ab6f3c32fbf01be009910fc190546d91",
    "ta-te-kn-ml": "650a602c38c3472f0edc7aed79419fa059dc1b8887dc2e49e2333503add04853",
    "tg": "362f72d70df36b7c7dfeb78b440165d2c3035468dcb39eed0997aa371ebe2f69",
    "th-lo": "0293cfe94a3a344c308365e348570427d6436f7bcc737da961d69eedc4c2b7d8",
    "tk": "17c8a03f92f6a80f3d20536fea81b685b8fe801f7b2226c767cf0f27fb27c967",
    "tr-az": "8c24de3262e4615cb0734a32be7ebf9e48eaddf60d9a9bfd4f95d16bb0691a78",
    "tt-ba": "3417ec872ce7cd9fff0935534a01d788d05b66d5c3e1b6c84f2b46d020442052",
    "uz": "28593eb4d94907077162a508c3953913e25ee1ae7e1c49888812e86e4a955546",
    "vi": "57435cb0ccc03aabd571b15fe550dcb5474f7abc75d4e7f541aaa7d5cf6d25fe",
    "yue": "8e7cce5aed5c546930259bb7f0eb5073b72194c2a403775b5b30e00c32fec29e",
    "zh": "533cd1ccf30fc6f4e0308dfa81f80f0323bacc51a927c1850a24e7a8e176bb59",
  ]
  /// Finds where someone is speaking.
  private static let voices = (file: "silero_vad.onnx", checksum: "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13")

  /// Hears which language is spoken.
  private static let detector = (file: "tinylid.bin", checksum: "40237963d6012b31ac8a62a3efe887f0a1a1a07ed6dd99bf0b3e48b739029876")

  static let takesSeveral = true

  static func languages() -> [Locale] {
    models.keys.flatMap { $0.split(separator: "-") }.reduce(into: Set()) { $0.insert(String($1)) }.map { Locale(identifier: $0) }.sorted {
      LocalLanguage.name(of: $0).localizedStandardCompare(LocalLanguage.name(of: $1)) == .orderedAscending
    }
  }

  static func isReady(_ language: Locale) -> Bool {
    guard let model = model(for: language) else { return false }
    return has(model.file) && has(voices.file)
  }

  static func download(_ language: Locale) async throws {
    guard let model = model(for: language) else { throw CueError("TinyASR doesn't know this language.") }
    try await fetch([model, voices, detector])
  }

  /// For languages that were here before Cue could tell them apart.
  static func completeDownloads() async throws {
    if has(voices.file), !has(detector.file) { try await fetch([detector]) }
  }

  private static func has(_ file: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: file).path) }

  private static func fetch(_ files: [(file: String, checksum: String)]) async throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (file, checksum) in files where !has(file) {
      let (packed, response) = try await URLSession.shared.download(from: URL(string: "\(source)/\(file).gz")!)
      defer { try? FileManager.default.removeItem(at: packed) }
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CueError("the download was refused") }
      guard SHA256.hash(data: try Data(contentsOf: packed)).map({ String(format: "%02x", $0) }).joined() == checksum else {
        throw CueError("the file arrived damaged")
      }
      try await unpack(packed, to: folder.appending(path: file))
    }
  }

  fileprivate static func load(_ language: Locale) throws -> TinyModel {
    guard let model = model(for: language) else { throw CueError("TinyASR doesn't know this language.") }
    return try TinyModel.open(folder.appending(path: model.file), voices: folder.appending(path: voices.file))
  }

  /// Nil while it isn't downloaded.
  fileprivate static func loadDetector() throws -> LanguageDetector? {
    guard has(detector.file) else { return nil }
    return try LanguageDetector(folder.appending(path: detector.file), voices: folder.appending(path: voices.file))
  }

  /// Kurdish has to be told apart by its variant.
  fileprivate static func code(_ language: Locale) -> String {
    let code = language.language.languageCode?.identifier ?? "en"
    return code == "ku" ? "ku-Kurmanji" : code
  }

  private static func model(for language: Locale) -> (file: String, checksum: String)? {
    guard let code = language.language.languageCode?.identifier else { return nil }
    // English is in several; the first is made for it.
    return models.sorted { $0.key < $1.key }.first { $0.key.split(separator: "-").contains { $0 == code } }.map { ("\($0.key).tzf", $0.value) }
  }

  private static func unpack(_ file: URL, to place: URL) async throws {
    let part = place.appendingPathExtension("part")
    FileManager.default.createFile(atPath: part.path, contents: nil)
    let gunzip = Process()
    gunzip.executableURL = URL(filePath: "/usr/bin/gunzip")
    gunzip.standardInput = try FileHandle(forReadingFrom: file)
    gunzip.standardOutput = try FileHandle(forWritingTo: part)
    try gunzip.run()
    gunzip.waitUntilExit()
    guard gunzip.terminationStatus == 0 else { throw CueError("the file couldn't be unpacked") }
    try FileManager.default.moveItem(at: part, to: place)
  }
}

/// A loaded model. Both sides of a call listen with the same one.
private final class TinyModel: @unchecked Sendable {
  private struct Loaded { weak var model: TinyModel? }
  private static let lock = NSLock()
  nonisolated(unsafe) private static var loaded: [URL: Loaded] = [:]

  let pointer: OpaquePointer

  private init(_ file: URL, voices: URL) throws {
    var reason = [CChar](repeating: 0, count: 512)
    guard let pointer = tinyasr_load_file(file.path, voices.path, &reason, reason.count) else { throw CueError(String(cString: reason)) }
    self.pointer = pointer
  }
  deinit { tinyasr_free(pointer) }

  static func open(_ file: URL, voices: URL) throws -> TinyModel {
    try lock.withLock {
      if let model = loaded[file]?.model { return model }
      let model = try TinyModel(file, voices: voices)
      loaded[file] = Loaded(model: model)
      return model
    }
  }
}

private final class LanguageDetector {
  private let pointer: OpaquePointer
  private let names: [String]

  init(_ file: URL, voices: URL) throws {
    let (model, vad) = (try Data(contentsOf: file), try Data(contentsOf: voices))
    let pointer = model.withUnsafeBytes { tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
    guard let pointer else { throw CueError("the language detector is damaged") }
    self.pointer = pointer
    names = (0..<tinylid_num_languages(pointer)).map { String(cString: tinylid_language(pointer, $0)) }
    _ = vad.withUnsafeBytes { tinylid_set_vad(pointer, $0.bindMemory(to: UInt8.self).baseAddress, $0.count) }
  }
  deinit { tinylid_free(pointer) }

  /// Nil when too little was said to be sure.
  func language(of sound: some Collection<Float>, among codes: [String]) -> String? {
    let sound = Array(sound)
    var speech = [Float](repeating: 0, count: sound.count)
    let count = Int(tinylid_speech(pointer, sound, sound.count, &speech))
    guard count >= 24_000 else { return nil }
    var chances = [Float](repeating: 0, count: names.count)
    guard tinylid_predict(pointer, speech, count, 16_000, 1, &chances) == 0 else { return nil }
    // It knows a hundred languages, so what counts is how much likelier one is than the others that were chosen.
    let among = codes.map { code in (code: code, chance: names.firstIndex(of: code).map { chances[$0] } ?? 0) }
    guard let best = among.max(by: { $0.chance < $1.chance }), best.chance > 0.2, best.chance > 0.8 * among.map(\.chance).reduce(0, +) else {
      return nil
    }
    return best.code
  }
}

/// Turns one voice track into sentences. The library listens for one language at a time, so with several to choose from this
/// checks what is being spoken, and hears the sentence again when it was another one.
final class TinyListener {
  /// What the library says after each piece of sound.
  struct Heard: Decodable {
    struct Word: Decodable { let text: String }
    let type: String
    /// Final words.
    let words: [Word]?
    /// Words that may still change.
    let open: [Word]?
    let tail: [Word]?
    /// How likely the sentence ended at a pause.
    let p: Double?

    var tokens: [SpeechToken] {
      switch type {
      case "commit":
        (words ?? []).flatMap { word in
          let token = SpeechToken(text: word.text + " ", isFinal: true, speaker: nil)
          return word.text.last.map(".?!؟。".contains) == true ? [token, .end] : [token]
        }
      case "partial": ((open ?? []) + (tail ?? [])).map { SpeechToken(text: $0.text + " ", isFinal: false, speaker: nil) }
      case "eou": (p ?? 0) > 0.5 ? [.end] : []
      default: []
      }
    }
  }

  private static let second = 16_000

  private let models: [(code: String, model: TinyModel)]
  private let detector: LanguageDetector?
  private let terms: String
  private var current = 0
  private var session: OpaquePointer?
  private var sentence = SentenceBuilder()
  /// The last seconds, and how much of them came after the last finished sentence.
  private var recent: [Float] = []
  private var unfinished = 0
  private var unchecked = 0
  /// The words of this sentence so far are in the right language.
  private var wordsAreRight = false

  init(languages: [Locale], terms: [String]) throws {
    models = try languages.map { (TinySpeech.code($0), try TinySpeech.load($0)) }
    detector = models.count > 1 ? try TinySpeech.loadDetector() : nil
    self.terms = terms.joined(separator: ", ")
    try listen(for: 0)
  }
  deinit { tinyasr_session_free(session) }

  func hear(_ sound: [Float]) throws -> [SpeechEvent] {
    let events = try events(tinyasr_session_push(session, sound, sound.count))
    guard let detector else { return events }
    recent = (recent + sound).suffix(15 * Self.second)
    unfinished += sound.count
    unchecked += sound.count
    let ended = events.contains(where: \.isFinal)
    guard ended || unchecked >= Self.second else { return events }
    unchecked = 0
    defer { if ended { (unfinished, wordsAreRight) = (0, false) } }
    let codes = models.map(\.code)
    guard let language = detector.language(of: recent.suffix(3 * Self.second), among: codes), let heard = codes.firstIndex(of: language) else {
      return events
    }
    if heard == current {
      wordsAreRight = true
      return events
    }
    // It began a little before it was noticed.
    var length = 3 * Self.second
    while length < min(unfinished, recent.count),
      detector.language(of: recent.suffix(length + Self.second).prefix(2 * Self.second), among: codes) == language
    { length += Self.second }
    let before = wordsAreRight ? events.filter(\.isFinal) + (try finish()).filter(\.isFinal) : []
    try listen(for: heard)
    wordsAreRight = true
    let missed = Array(recent.suffix(length))
    return before + (try self.events(tinyasr_session_push(session, missed, missed.count)))
  }

  func finish() throws -> [SpeechEvent] { try events(tinyasr_session_finish(session)) + sentence.flush() }

  private func listen(for index: Int) throws {
    var reason = [CChar](repeating: 0, count: 512)
    guard let new = tinyasr_session_new(models[index].model.pointer, models[index].code, nil, 0, 0, &reason, reason.count) else {
      throw CueError(String(cString: reason))
    }
    if !terms.isEmpty { tinyasr_session_set_context(new, terms, nil, nil, 0) }
    tinyasr_session_free(session)
    (session, current, sentence) = (new, index, SentenceBuilder())
    // Words in the very first moment can take the whole first sentence with them, so it begins with a little silence.
    _ = tinyasr_session_push(new, [Float](repeating: 0, count: Self.second / 4), Self.second / 4)
  }

  private func events(_ reply: UnsafePointer<CChar>?) throws -> [SpeechEvent] {
    guard let reply else { return [] }
    let tokens = try JSONDecoder().decode([Heard].self, from: Data(String(cString: reply).utf8)).flatMap(\.tokens)
    return tokens.isEmpty ? [] : sentence.take(tokens)
  }
}

/// One side of the call, turned into text by TinyASR.
final class TinyTranscriber: Transcribing {
  let events: AsyncStream<SpeechEvent>
  private let out: AsyncStream<SpeechEvent>.Continuation
  private let audio: AsyncStream<Data>
  private let input: AsyncStream<Data>.Continuation
  private let languages: [Locale]
  private let terms: [String]

  init(languages: [Locale], terms: [String]) {
    (self.languages, self.terms) = (languages, terms)
    (events, out) = AsyncStream.makeStream(of: SpeechEvent.self)
    (audio, input) = AsyncStream.makeStream(of: Data.self)
  }

  func start() { Task.detached(priority: .userInitiated) { await self.run() } }
  func send(_ data: Data) { input.yield(data) }
  func finish() async { input.finish() }

  private func run() async {
    defer { out.finish() }
    do {
      let listener = try TinyListener(languages: languages, terms: terms)
      for await data in audio { try listener.hear(data.samples).forEach { out.yield($0) } }
      try listener.finish().forEach { out.yield($0) }
    } catch {
      out.yield(.failed("TinyASR couldn't write down the call: \(error.localizedDescription)"))
    }
  }
}

extension Data {
  /// Of 16-bit sound.
  var samples: [Float] { withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32_768 } } }
}
