import Foundation

/// A tool server (MCP) the user added by address.
struct ToolServer: Codable, Equatable, Identifiable, Sendable {
  enum Auth: Codable, Equatable, Sendable {
    case none, token
    case basic(user: String)
    case header(name: String)
  }
  var name: String
  var url: String
  var auth = Auth.none
  var allowsChanges = false
  var enabled = true
  var id: String { name }

  static func account(_ name: String) -> String { "tool:\(name)" }

  /// The header that signs in, with its secret.
  func header(secret: String) -> (name: String, value: String)? {
    switch auth {
    case .none: nil
    case .token: ("Authorization", "Bearer \(secret)")
    case .basic(let user): ("Authorization", "Basic \(Data("\(user):\(secret)".utf8).base64EncodedString())")
    case .header(let name): (name, secret)
    }
  }
}

/// A connector from the user's Claude account. Only Claude can use it.
struct Connector: Codable, Equatable, Identifiable, Sendable {
  let id: String
  let name: String
  let url: String
  var allowsChanges = false

  static let prefix = "claude_ai_"
  var server: String { Self.prefix + name.replacing(#/[^A-Za-z0-9_-]/#, with: "_") }
}

/// Everything the coach may reach besides what it is told.
struct Toolbox: Sendable {
  struct Server: Sendable {
    let name: String
    let url: String
    let header: (name: String, value: String)?
    let allowsChanges: Bool
    /// The secret travels in the environment: command lines are visible to every program.
    var variable: String { "CUE_TOOL_" + name.uppercased().replacing("-", with: "_") }
  }
  static let ownServer = "cue"
  /// Asks the user, who sees the tool and exactly what it would be given.
  typealias Approve = @Sendable (_ tool: String, _ input: String) async -> Bool

  var servers: [Server] = []
  var connectors: [Connector] = []
  var web = false
  /// A folder it may read. Claude only: Codex can't be held to one folder.
  var folder: URL?
  /// The folders of the user's skills, which it may read too.
  var skills: [URL] = []
  /// Set for the chat, where the user is there to answer.
  var approve: Approve?

  /// For looking things up unasked.
  var readingOnly: Toolbox {
    var copy = self
    copy.servers = servers.map { Server(name: $0.name, url: $0.url, header: $0.header, allowsChanges: false) }
    for index in copy.connectors.indices { copy.connectors[index].allowsChanges = false }
    copy.approve = nil
    copy.skills = []
    return copy
  }

  var environment: [String: String] {
    Dictionary(servers.compactMap { server in server.header.map { (server.variable, $0.value) } }) { $1 }
  }

  /// `readOnly` is what the server says about the tool, when it says anything.
  func refusal(server: String, tool: String, readOnly: Bool?) -> String? {
    if server == Self.ownServer, servers.first(where: { $0.name == server })?.allowsChanges != false { return nil }
    let connector = connectors.first { $0.server == server }
    guard let allowsChanges = connector?.allowsChanges ?? servers.first(where: { $0.name == server })?.allowsChanges else {
      return "\(server) isn't turned on for the coach."
    }
    if readOnly ?? Self.soundsReadOnly(tool) { return nil }
    if connector?.name.hasPrefix("Gmail") == true {
      if Self.drafts.contains(tool), allowsChanges { return nil }
      return "The coach only reads mail and, when changes are allowed, writes drafts. The user sends them."
    }
    return allowsChanges ? nil : "\(tool) may change something, and the user hasn't allowed changes for \(connector?.name ?? server)."
  }

  func mayRead(_ path: String) -> Bool {
    let file = URL(filePath: path).standardizedFileURL.resolvingSymlinksInPath()
    return !file.lastPathComponent.hasPrefix(".env") && skills.contains { file.path == $0.path || file.path.hasPrefix($0.path + "/") }
  }

  private static let drafts = ["create_draft", "update_draft"]

  /// Whether a refused tool is one the user can say yes to.
  func mayAsk(server: String, tool: String) -> Bool {
    if let connector = connectors.first(where: { $0.server == server }) { return !connector.name.hasPrefix("Gmail") || Self.drafts.contains(tool) }
    return servers.contains { $0.name == server }
  }

  static func soundsReadOnly(_ tool: String) -> Bool {
    tool.prefixMatch(of: #/(get|list|search|find|read|query|fetch|recall|describe|show|count|lookup)(_|-|[A-Z]|$)/#) != nil
  }
}

extension Step {
  /// A call as it starts.
  init(id: String, tool: String, input: [String: Any], parent: String? = nil) {
    let page = tool == "WebFetch" ? (input["url"] as? String).flatMap(URL.init) : nil
    self.init(
      id: id, title: Self.title(tool: tool, input: input), symbol: Self.symbol(tool: tool), input: input.isEmpty ? nil : Self.readable(input),
      sources: page.map { [Source(title: $0.lastPathComponent.isEmpty ? $0.host() ?? "" : $0.lastPathComponent, url: $0)] }, parent: parent)
  }

  mutating func finish(_ result: String, failed: Bool) {
    state = failed ? .failed : .done
    output = result.isEmpty ? nil : result.count > 2_000 ? result.prefix(2_000) + "…" : result
    // A web search answers with `Links: [{"title": …, "url": …}]` in one line.
    if let links = result.split(separator: "\n").first(where: { $0.hasPrefix("Links: [") }) {
      sources = try? JSONDecoder().decode([Source].self, from: Data(links.dropFirst(7).utf8))
    }
  }

  static func readable(_ input: [String: Any]) -> String {
    input.sorted { $0.key < $1.key }.map { "\($0.key.replacing("_", with: " ").capitalizedFirst): \($0.value)" }.joined(separator: "\n")
  }

  static func symbol(tool: String) -> String {
    switch tool {
    case "Read": "doc.text"
    case "Grep", "Glob": "folder"
    case "WebSearch", "WebFetch": "globe"
    case "Agent": "person.crop.circle.badge.questionmark"
    default: tool.hasSuffix("__search_meetings") ? "magnifyingglass" : "wrench.adjustable"
    }
  }

  /// What a tool call looks like to the user.
  static func title(tool: String, input: [String: Any]) -> String {
    func short(_ key: String) -> String { (input[key] as? String).map { $0.count > 60 ? $0.prefix(60) + "…" : $0 } ?? "" }
    switch tool {
    case "Read": return "Read \(URL(filePath: short("file_path")).lastPathComponent)"
    case "Grep", "Glob": return "Searched your files for \(short("pattern"))"
    case "WebSearch": return "Searched the web for \(short("query"))"
    case "Agent": return "Looked into \(short("description"))"
    case "WebFetch": return "Read \(URL(string: short("url"))?.host() ?? "a web page")"
    default:
      let parts = tool.components(separatedBy: "__")
      guard parts.count >= 3 else { return tool }
      if parts[1] == Toolbox.ownServer, parts[2] == "search_meetings" { return "Searched your meetings for \(short("query"))" }
      return title(server: parts[1], tool: parts[2...].joined(separator: "__"))
    }
  }

  static func title(server: String, tool: String) -> String {
    let server = server.hasPrefix(Connector.prefix) ? String(server.dropFirst(Connector.prefix.count)) : server
    let words = tool.replacing("_", with: " ")
    return server == Toolbox.ownServer ? words.prefix(1).uppercased() + words.dropFirst() : "\(server.replacing("_", with: " ")): \(words)"
  }
}
