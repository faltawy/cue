import AVFAudio
import Speech

/// Speech recognition on this Mac.
protocol LocalSpeech {
  /// Whether it can tell by itself which of a few languages is spoken.
  static var takesSeveral: Bool { get }
  static func languages() async -> [Locale]
  static func isReady(_ language: Locale) async -> Bool
  static func download(_ language: Locale) async throws
}

extension LocalSpeech {
  /// The chosen languages that are on this Mac.
  static func ready(_ languages: [Locale]) async -> [Locale] {
    var ready: [Locale] = []
    for language in takesSeveral ? languages : Array(languages.prefix(1)) where await isReady(language) { ready.append(language) }
    return ready
  }
}

enum LocalLanguage {
  static func name(of language: Locale) -> String { Locale.current.localizedString(forIdentifier: language.identifier) ?? language.identifier }
}

/// macOS's own speech recognition: no key, no cost, and the call never leaves this Mac.
enum MacSpeech: LocalSpeech {
  static let takesSeveral = false

  static func languages() async -> [Locale] {
    let known = await SpeechTranscriber.supportedLocales + DictationTranscriber.supportedLocales
    // "mul" is a mix of languages, which can't be picked.
    let one = Dictionary(known.map { ($0.identifier, $0) }) { first, _ in first }.values.filter { !$0.identifier.hasPrefix("mul") }
    return one.sorted { LocalLanguage.name(of: $0).localizedStandardCompare(LocalLanguage.name(of: $1)) == .orderedAscending }
  }

  static func isReady(_ language: Locale) async -> Bool { await AssetInventory.status(forModules: [engine(for: language).module]) == .installed }

  /// Gets the language from Apple.
  static func download(_ language: Locale) async throws {
    try await AssetInventory.assetInstallationRequest(supporting: [engine(for: language).module])?.downloadAndInstall()
  }

  /// The newer engine is better but knows fewer languages; Arabic is only in the other one.
  fileprivate enum Engine {
    case speech(SpeechTranscriber)
    case dictation(DictationTranscriber)

    var module: any SpeechModule {
      switch self {
      case .speech(let module): module
      case .dictation(let module): module
      }
    }
  }

  fileprivate static func engine(for language: Locale) async -> Engine {
    if let known = await SpeechTranscriber.supportedLocale(equivalentTo: language) {
      return .speech(SpeechTranscriber(locale: known, preset: .progressiveTranscription))
    }
    return .dictation(
      DictationTranscriber(
        locale: language, contentHints: [.farField], transcriptionOptions: [.punctuation],
        reportingOptions: [.volatileResults, .frequentFinalization],
        attributeOptions: []))
  }
}

/// One side of the call, turned into text on this Mac.
final class MacTranscriber: Transcribing {
  let events: AsyncStream<SpeechEvent>
  private let out: AsyncStream<SpeechEvent>.Continuation
  private let audio: AsyncStream<AnalyzerInput>
  private let input: AsyncStream<AnalyzerInput>.Continuation
  private let language: Locale
  private let terms: [String]

  init(language: Locale, terms: [String]) {
    (self.language, self.terms) = (language, terms)
    (events, out) = AsyncStream.makeStream(of: SpeechEvent.self)
    (audio, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
  }

  func start() { Task { await run() } }

  func send(_ data: Data) {
    if let buffer = AVAudioPCMBuffer(int16Data: data) { input.yield(AnalyzerInput(buffer: buffer)) }
  }

  func finish() async { input.finish() }

  private func run() async {
    defer { out.finish() }
    do {
      let engine = await MacSpeech.engine(for: language)
      let analyzer = SpeechAnalyzer(modules: [engine.module])
      let context = AnalysisContext()
      context.contextualStrings[.general] = terms
      try await analyzer.setContext(context)
      let reader = Task {
        switch engine {
        case .speech(let module): for try await result in module.results { emit(result.text, isFinal: result.isFinal) }
        case .dictation(let module): for try await result in module.results { emit(result.text, isFinal: result.isFinal) }
        }
      }
      _ = try await analyzer.analyzeSequence(audio)
      try await analyzer.finalizeAndFinishThroughEndOfInput()
      try await reader.value
    } catch {
      out.yield(.failed("This Mac couldn't write down the call: \(error.localizedDescription)"))
    }
  }

  private func emit(_ text: AttributedString, isFinal: Bool) {
    let text = String(text.characters).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
    if !text.isEmpty { out.yield(isFinal ? .final(text, speaker: nil) : .partial(text, speaker: nil)) }
  }
}
