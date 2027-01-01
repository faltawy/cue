import Foundation

/// Instructions the user keeps for Claude Code or Codex. The coach can follow one for a question, whichever AI it runs on.
struct Skill: Identifiable, Equatable, Sendable {
  let name: String
  let about: String
  let folder: URL
  var id: String { name }

  /// The project's own come first, then the user's, then those of plugins.
  static func all(in project: URL?, home: URL = Demo.isOn ? Demo.home : .homeDirectory) -> [Skill] {
    let places = [".claude/skills", ".agents/skills", ".codex/skills"]
    var found = places.compactMap { project?.appending(path: $0) }.flatMap { skills(in: $0) }
    found += places.flatMap { skills(in: home.appending(path: $0)) }
    for (plugin, folder) in plugins(home) { found += skills(in: folder.appending(path: "skills"), prefix: "\(plugin):") }
    var names = Set<String>()
    return found.filter { names.insert($0.name).inserted }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  var instructions: String {
    get throws { try String(contentsOf: folder.appending(path: "SKILL.md"), encoding: .utf8) }
  }

  private static func skills(in place: URL, prefix: String = "") -> [Skill] {
    ((try? FileManager.default.contentsOfDirectory(at: place, includingPropertiesForKeys: nil)) ?? []).compactMap { folder in
      guard let text = try? String(contentsOf: folder.appending(path: "SKILL.md"), encoding: .utf8) else { return nil }
      return Skill(name: prefix + folder.lastPathComponent, about: about(text), folder: folder.resolvingSymlinksInPath())
    }
  }

  /// The description at the top of the file, on one line or folded under it.
  static func about(_ text: String) -> String {
    let top = text.components(separatedBy: "\n---").first ?? ""
    guard let match = top.firstMatch(of: #/(?m)^description:[ \t]*(?:[>|][-+]?[ \t]*)?(.*(?:\n[ \t]+.*)*)/#) else { return "" }
    return match.1.split(whereSeparator: \.isWhitespace).joined(separator: " ").trimmingCharacters(in: ["\"", "'"])
  }

  private static func plugins(_ home: URL) -> [(name: String, folder: URL)] {
    struct Installed: Decodable {
      struct Copy: Decodable {
        let scope: String
        let installPath: String
      }
      let plugins: [String: [Copy]]
    }
    guard let data = try? Data(contentsOf: home.appending(path: ".claude/plugins/installed_plugins.json")),
      let installed = try? JSONDecoder().decode(Installed.self, from: data)
    else { return [] }
    return installed.plugins.sorted { $0.key < $1.key }.compactMap { plugin, copies in
      copies.first { $0.scope == "user" }.map { (String(plugin.prefix { $0 != "@" }), URL(filePath: $0.installPath)) }
    }
  }
}
