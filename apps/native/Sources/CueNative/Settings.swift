import AppKit
import Observation
import Security

/// How the coach is there during a call.
enum CoachMode: String, CaseIterable { case window, seamless }

enum SubtitleStyle: String, CaseIterable { case band, shadow, off }

enum SubtitleSize: String, CaseIterable {
  case small, medium, large
  var points: CGFloat {
    switch self {
    case .small: 18
    case .medium: 22
    case .large: 28
    }
  }
}

@MainActor @Observable
final class Settings {
  @ObservationIgnored private let store: UserDefaults
  /// Answers in place of the chosen AI, in the demo and the tests.
  @ObservationIgnored var standIn: ((_ prompt: String) -> any Assistant)?

  init(store: UserDefaults = .standard) {
    self.store = store
    appearance = store.string(forKey: "appearance").flatMap(Appearance.init) ?? .system
    theme = store.string(forKey: "theme") ?? Theme.cue.id
    ownTheme = store.string(forKey: "ownTheme") ?? ""
    icon = store.string(forKey: "icon").flatMap(AppIcon.init) ?? .cue
    ownIcon = store.data(forKey: "ownIcon")
    speech = store.string(forKey: "speech").flatMap(SpeechProvider.init) ?? .soniox
    expected =
      store.stringArray(forKey: "expected")
      ?? (store.stringArray(forKey: "languages") ?? Locale.preferredLanguages).compactMap {
        Locale(identifier: $0).language.languageCode?.identifier
      }
    languages = (store.stringArray(forKey: "languages") ?? Locale.preferredLanguages).map { Locale(identifier: $0) }
    hidden = store.object(forKey: "hidden") as? Bool ?? true
    assistant = store.string(forKey: "assistant").flatMap(AssistantProvider.init) ?? .claude
    models = store.dictionary(forKey: "models") as? [String: String] ?? [:]
    customURL = store.string(forKey: "customURL") ?? AssistantProvider.custom.baseURL
    servers = Self.load([ToolServer].self, "servers", store) ?? []
    connectors = Self.load([Connector].self, "connectors", store) ?? []
    web = store.object(forKey: "web") as? Bool ?? true
    folder = store.string(forKey: "folder").map { URL(filePath: $0) }
    effort = store.string(forKey: "effort").flatMap(Effort.init)
    nudges = store.object(forKey: "nudges") as? Bool ?? true
    offersCalls = store.object(forKey: "offersCalls") as? Bool ?? true
    coachMode = store.string(forKey: "coachMode").flatMap(CoachMode.init) ?? .window
    barStays = store.object(forKey: "barStays") as? Bool ?? true
    subtitles = store.string(forKey: "subtitles").flatMap(SubtitleStyle.init) ?? .band
    subtitleSize = store.string(forKey: "subtitleSize").flatMap(SubtitleSize.init) ?? .medium
    subtitlesMe = store.bool(forKey: "subtitlesMe")
    instructions = store.string(forKey: "instructions") ?? ""
    words = store.string(forKey: "words") ?? ""
    memory = store.string(forKey: "memory") ?? ""
    knowsVoices = store.bool(forKey: "knowsVoices")
    usesCalendar = store.bool(forKey: "usesCalendar")
    notifies = store.bool(forKey: "notifies")
    inSpotlight = store.bool(forKey: "inSpotlight")
    updates = store.object(forKey: "updates") as? Bool ?? true
  }

  enum Appearance: String, CaseIterable { case system, light, dark }

  var appearance: Appearance { didSet { store.set(appearance.rawValue, forKey: "appearance") } }
  /// The name of one that comes with Cue, or "own".
  var theme: String { didSet { store.set(theme, forKey: "theme") } }
  /// The CSS of a shadcn/ui theme.
  var ownTheme: String { didSet { store.set(ownTheme, forKey: "ownTheme") } }
  var icon: AppIcon { didSet { store.set(icon.rawValue, forKey: "icon") } }
  /// A finished icon made from the user's picture, as a PNG.
  var ownIcon: Data? { didSet { store.set(ownIcon, forKey: "ownIcon") } }
  var speech: SpeechProvider { didSet { store.set(speech.rawValue, forKey: "speech") } }
  /// The codes of the languages a service is told to expect.
  var expected: [String] { didSet { store.set(expected, forKey: "expected") } }
  /// What people speak, for transcription on this Mac.
  var languages: [Locale] { didSet { store.set(languages.map(\.identifier), forKey: "languages") } }
  var assistant: AssistantProvider { didSet { store.set(assistant.rawValue, forKey: "assistant") } }
  /// The chosen model of each assistant.
  var models: [String: String] { didSet { store.set(models, forKey: "models") } }
  var customURL: String { didSet { store.set(customURL, forKey: "customURL") } }
  /// What the coach may use besides the meeting. Only Claude and Codex can.
  var servers: [ToolServer] { didSet { save(servers, "servers") } }
  var connectors: [Connector] { didSet { save(connectors, "connectors") } }
  var web: Bool { didSet { store.set(web, forKey: "web") } }
  /// The coach reads this one in every meeting that has none of its own.
  var folder: URL? { didSet { store.set(folder?.path, forKey: "folder") } }
  /// How hard the coach thinks. Nil: quickly during a call, more before and after.
  var effort: Effort? { didSet { store.set(effort?.rawValue, forKey: "effort") } }
  /// Coach speaks up by itself during a call.
  var nudges: Bool { didSet { store.set(nudges, forKey: "nudges") } }
  var coachMode: CoachMode { didSet { store.set(coachMode.rawValue, forKey: "coachMode") } }
  /// The seamless look's bar is there all through the call, and not only when it is called or needs an answer.
  var barStays: Bool { didSet { store.set(barStays, forKey: "barStays") } }
  var subtitles: SubtitleStyle { didSet { store.set(subtitles.rawValue, forKey: "subtitles") } }
  var subtitleSize: SubtitleSize { didSet { store.set(subtitleSize.rawValue, forKey: "subtitleSize") } }
  /// What the user says is in the subtitles as well.
  var subtitlesMe: Bool { didSet { store.set(subtitlesMe, forKey: "subtitlesMe") } }
  /// Offers to record when a call app starts using the microphone.
  var offersCalls: Bool { didSet { store.set(offersCalls, forKey: "offersCalls") } }
  /// Keeps Cue out of screenshots and shared screens during a call.
  var hidden: Bool { didSet { store.set(hidden, forKey: "hidden") } }
  /// Added to every prompt.
  var instructions: String { didSet { store.set(instructions, forKey: "instructions") } }
  /// Names and terms that transcription should expect, separated by commas.
  var words: String { didSet { store.set(words, forKey: "words") } }

  /// Facts the coach keeps from one meeting to the next, one per line.
  var memory: String { didSet { store.set(memory, forKey: "memory") } }
  /// Suggests names for voices that were named in an earlier call.
  var knowsVoices: Bool { didSet { store.set(knowsVoices, forKey: "knowsVoices") } }
  /// Names recordings after the calendar, and tells the coach who is invited.
  var usesCalendar: Bool { didSet { store.set(usesCalendar, forKey: "usesCalendar") } }
  /// Says when a summary is ready.
  var notifies: Bool { didSet { store.set(notifies, forKey: "notifies") } }
  /// Looks for new versions of Cue by itself.
  var updates: Bool { didSet { store.set(updates, forKey: "updates") } }
  var inSpotlight: Bool { didSet { store.set(inSpotlight, forKey: "inSpotlight") } }

  func forget(_ fact: String) { memory = memory.components(separatedBy: "\n").filter { $0 != fact }.joined(separator: "\n") }

  var terms: [String] {
    get { TagField.new(in: words, besides: []) }
    set { words = newValue.joined(separator: ", ") }
  }

  /// What is drawn now. A theme of your own that can't be read leaves Cue's.
  var look: Theme {
    theme == Theme.own ? Theme(id: Theme.own, css: ownTheme) ?? .cue : Theme.builtIn.first { $0.id == theme } ?? .cue
  }

  var iconImage: NSImage { icon.image(theme: look, picture: ownIcon) }

  var speechSetup: SpeechSetup { SpeechSetup(key: Keys.load(speech.rawValue), terms: terms, languages: languages, expected: expected) }

  var model: String {
    get { models[assistant.rawValue] ?? (assistant == .claude ? "sonnet" : "") }
    set { models[assistant.rawValue] = newValue }
  }

  var server: ChatAPI.Server {
    .init(
      name: assistant.name, baseURL: assistant == .custom ? customURL : assistant.baseURL, key: Keys.load(assistant.rawValue),
      needsKey: assistant != .custom)
  }

  func makeAssistant(_ prompt: String, effort: Effort = .low, toolbox: Toolbox? = nil) -> any Assistant {
    if let standIn { return standIn(prompt) }
    let system = Prompts.adding(instructions, memory, to: prompt)
    return switch assistant {
    case .claude: Claude(system: system, model: model.isEmpty ? "sonnet" : model, effort: effort, toolbox: toolbox)
    case .codex: Codex(system: system, model: model, effort: effort, toolbox: toolbox)
    case .openAI, .gemini, .openRouter, .custom: ChatAPI(server: server, model: model, system: system)
    }
  }

  /// The folder the coach reads for a meeting, while it exists.
  func folder(for project: Project) -> URL? {
    let chosen: URL? =
      switch project {
      case .standard: folder
      case .nothing: nil
      case .folder(let own): own
      }
    return chosen.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
  }

  func toolbox(for project: Project = .standard) -> Toolbox? {
    guard assistant.isAgent else { return nil }
    let servers = servers.filter(\.enabled).map {
      Toolbox.Server(name: $0.name, url: $0.url, header: $0.header(secret: Keys.load(ToolServer.account($0.name))), allowsChanges: $0.allowsChanges)
    }
    let folder = folder(for: project)
    return Toolbox(
      servers: servers, connectors: assistant == .claude ? connectors : [], web: web, folder: assistant == .claude ? folder : nil,
      skills: assistant == .claude ? Skill.all(in: folder).map(\.folder) : [])
  }

  /// Takes over the coach settings of the first Cue, once. Its secrets stay where they are.
  func adoptFromCue(_ file: URL = URL.applicationSupportDirectory.appending(path: "com.hyprnote.stable/coach.json")) {
    struct Old: Decodable {
      struct Auth: Decodable {
        let kind: String
        let name: String?
        let username: String?
      }
      struct Server: Decodable {
        let name: String
        let url: String
        let auth: Auth?
        let allowChanges: Bool?
        let enabled: Bool?
      }
      struct Link: Decodable {
        let id: String
        let name: String
        let url: String
        let allowChanges: Bool?
      }
      let provider: String?
      let model: String?
      let codexModel: String?
      let project: String?
      let instructions: String?
      let nudges: Bool?
      let webAccess: Bool?
      let mcpServers: [Server]?
      let claudeConnectors: [Link]?
    }
    guard !store.bool(forKey: "adopted"), let data = try? Data(contentsOf: file) else { return }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let old: Old
    do { old = try decoder.decode(Old.self, from: data) } catch {
      Log.error("the first Cue's coach settings can't be read", error)
      return
    }
    store.set(true, forKey: "adopted")
    if store.string(forKey: "assistant") == nil, let provider = old.provider.flatMap(AssistantProvider.init) { assistant = provider }
    if let model = old.model, !model.isEmpty { models["claude"] = models["claude"] ?? model }
    if let model = old.codexModel, !model.isEmpty { models["codex"] = models["codex"] ?? model }
    if instructions.isEmpty { instructions = old.instructions ?? "" }
    if folder == nil, let project = old.project, FileManager.default.fileExists(atPath: project) { folder = URL(filePath: project) }
    (nudges, web) = (old.nudges ?? nudges, old.webAccess ?? web)
    let known = Set(servers.map(\.name))
    servers += (old.mcpServers ?? []).filter { !known.contains($0.name) }.map {
      let auth: ToolServer.Auth =
        switch $0.auth?.kind {
        case "bearer": .token
        case "basic": .basic(user: $0.auth?.username ?? "")
        case "header": .header(name: $0.auth?.name ?? "")
        default: .none
        }
      return ToolServer(name: $0.name, url: $0.url, auth: auth, allowsChanges: $0.allowChanges ?? false, enabled: $0.enabled ?? true)
    }
    if connectors.isEmpty {
      connectors = (old.claudeConnectors ?? []).map { Connector(id: $0.id, name: $0.name, url: $0.url, allowsChanges: $0.allowChanges ?? false) }
    }
  }

  private static func load<T: Decodable>(_ type: T.Type, _ key: String, _ store: UserDefaults) -> T? {
    store.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
  }
  private func save(_ value: some Encodable, _ key: String) { store.set(try? JSONEncoder().encode(value), forKey: key) }
}

/// Keys and tokens, in the Keychain under each provider's or tool's name.
enum Keys {
  /// Used instead of the Keychain once it is there: the demo and the tests never touch the real ones.
  @MainActor static var made: [String: String]?

  private static func query(_ account: String) -> [CFString: Any] {
    [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.faltawy.cue-native", kSecAttrAccount: account]
  }

  @MainActor static func load(_ account: String) -> String {
    if let made { return made[account] ?? "" }
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query(account).merging([kSecReturnData: true]) { $1 } as CFDictionary, &item)
    guard status == errSecSuccess, let data = item as? Data else { return "" }
    return String(decoding: data, as: UTF8.self)
  }

  @MainActor static func save(_ key: String, for account: String) throws {
    let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
    guard key != load(account) else { return }
    guard made == nil else {
      made?[account] = key
      return
    }
    SecItemDelete(query(account) as CFDictionary)
    guard !key.isEmpty else { return }
    let status = SecItemAdd(query(account).merging([kSecValueData: Data(key.utf8)]) { $1 } as CFDictionary, nil)
    if status != errSecSuccess { throw CueError("Couldn't save the key in the Keychain (error \(status)).") }
  }
}
