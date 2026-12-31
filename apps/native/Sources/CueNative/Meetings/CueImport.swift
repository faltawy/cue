import Foundation
import SQLite3

/// Copies meetings out of the first Cue's library. It only reads that library; audio is an APFS clone, so it takes no extra disk.
struct CueImport {
  static let source = URL.applicationSupportDirectory.appending(path: "Cue")
  let into: URL

  struct Word: Decodable {
    let id: String
    let text: String
    let start_ms: Double
    let end_ms: Double
    let channel: Int
  }
  private struct Hint: Decodable {
    let word_id: String
    let type: String
    let value: String
  }
  private struct HintValue: Decodable {
    let human_id: String?
    let channel: Int?
    let speaker_index: Int?
  }

  func run(skipping known: Set<String>) throws -> [URL] {
    let db = try Database(Self.source.appending(path: "app.db"))
    // Locked notes stay in Cue, which asks for the password.
    let sessions = try db.rows(
      """
      SELECT id, title, coalesce(nullif(started_at, ''), created_at) FROM sessions
      WHERE deleted_at IS NULL AND locked = 0 AND event_json NOT LIKE '%onboarding-demo%'
      """)
    let people = Dictionary(try db.rows("SELECT id, name FROM humans").map { ($0[0], $0[1]) }) { first, _ in first }
    return try sessions.compactMap { session in
      let (id, title, started) = (session[0], session[1], session[2])
      guard !known.contains(id) else { return nil }
      let documents = try db.rows(
        "SELECT kind, body FROM session_documents WHERE session_id = ? AND deleted_at IS NULL AND body <> '' ORDER BY sort_order, created_at", id)
      func text(_ kinds: String...) -> String {
        documents.filter { kinds.contains($0[0]) }.map { ProseMirror.markdown($0[1]) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
      }
      var (lines, names): ([Line], [String: String]) = ([], [:])
      var offset = 0.0
      let transcripts = try db.rows(
        "SELECT words_json, speaker_hints_json FROM transcripts WHERE session_id = ? AND deleted_at IS NULL ORDER BY started_at_ms", id)
      for transcript in transcripts {
        let words = try JSONDecoder().decode([Word].self, from: Data(transcript[0].utf8))
        let hints = try JSONDecoder().decode([Hint].self, from: Data(transcript[1].utf8))
        var speakers: [String: Int] = [:]
        for hint in hints {
          guard let value = try? JSONDecoder().decode(HintValue.self, from: Data(hint.value.utf8)) else { continue }
          if hint.type == "provider_speaker_index" { speakers[hint.word_id] = value.speaker_index.map { $0 + 1 } }
          if hint.type == "user_speaker_assignment", let channel = value.channel, let name = value.human_id.flatMap({ people[$0] }), !name.isEmpty {
            names[Line(side: channel == 0 ? .me : .them, speaker: value.speaker_index.map { $0 + 1 }, start: 0, text: "").voice] = name
          }
        }
        let part = Self.lines(words, speakers: speakers, offset: offset)
        lines += part
        offset += (words.map(\.end_ms).max() ?? 0) / 1000
      }
      let folder = into.appending(path: id)
      guard !title.isEmpty || !lines.isEmpty || !documents.isEmpty else { return nil }
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let files =
        (try? FileManager.default.contentsOfDirectory(at: Self.source.appending(path: "sessions/\(id)"), includingPropertiesForKeys: nil)) ?? []
      let audio = files.filter { $0.lastPathComponent == "audio.mp3" }
      for file in audio where !FileManager.default.fileExists(atPath: folder.appending(path: file.lastPathComponent).path) {
        try FileManager.default.copyItem(at: file, to: folder.appending(path: file.lastPathComponent))
      }
      let details = Meeting.Details(
        id: id, title: title, date: try Date(started, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)),
        duration: offset,
        names: names, audio: audio.map(\.lastPathComponent), lines: lines)
      try Data(text("note").utf8).write(to: folder.appending(path: "notes.md"))
      try Data(text("summary", "template_output").utf8).write(to: folder.appending(path: "summary.md"))
      // Last: a folder without it is an import that was cut off, and is imported again.
      try JSONEncoder().encode(details).write(to: folder.appending(path: "meeting.json"))
      return folder
    }
  }

  /// Joins words into lines per side first, so two people talking at once don't cut each other up.
  static func lines(_ words: [Word], speakers: [String: Int], offset: TimeInterval = 0) -> [Line] {
    var lines: [Line] = []
    for (channel, words) in Dictionary(grouping: words, by: \.channel) {
      var current: Line?
      var end = 0.0
      for word in words.sorted(by: { $0.start_ms < $1.start_ms }) {
        let speaker = channel == 0 ? nil : speakers[word.id]
        let long = (current?.text.count ?? 0) > 240 && current?.text.last.map { ".؟?!،".contains($0) } == true
        if current == nil || current?.speaker != speaker || word.start_ms - end > 2000 || long {
          if let current { lines.append(current) }
          current = Line(side: channel == 0 ? .me : .them, speaker: speaker, start: offset + word.start_ms / 1000, text: "")
        }
        current?.text += word.text
        end = word.end_ms
      }
      if let current { lines.append(current) }
    }
    return lines.compactMap { line in
      var line = line
      line.text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
      return line.text.isEmpty ? nil : line
    }
    .sorted { $0.start < $1.start }
  }
}

/// Cue stores notes as editor JSON; here they are Markdown.
enum ProseMirror {
  private struct Node: Decodable {
    struct Attributes: Decodable {
      let level: Int?
      let checked: Bool?
      let status: String?
    }
    struct Mark: Decodable { let type: String }
    let type: String
    let attrs: Attributes?
    let content: [Node]?
    let marks: [Mark]?
    let text: String?
  }

  static func markdown(_ json: String) -> String {
    guard let doc = try? JSONDecoder().decode(Node.self, from: Data(json.utf8)) else { return json }
    return blocks(doc.content ?? []).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func blocks(_ nodes: [Node]) -> String { nodes.map(block).filter { !$0.isEmpty }.joined(separator: "\n\n") }

  private static func block(_ node: Node) -> String {
    let children = node.content ?? []
    switch node.type {
    case "heading": return String(repeating: "#", count: node.attrs?.level ?? 1) + " " + inline(children)
    case "bulletList", "taskList": return children.map { item($0, marker: "-") }.joined(separator: "\n")
    case "orderedList": return children.enumerated().map { item($1, marker: "\($0 + 1).") }.joined(separator: "\n")
    case "blockquote": return blocks(children).split(separator: "\n", omittingEmptySubsequences: false).map { "> \($0)" }.joined(separator: "\n")
    case "codeBlock": return "```\n\(inline(children))\n```"
    default: return children.contains { $0.type == "text" || $0.type == "hardBreak" } ? inline(children) : blocks(children)
    }
  }

  private static func item(_ node: Node, marker: String) -> String {
    let box = node.type == "taskItem" ? (node.attrs?.checked == true || node.attrs?.status == "done" ? "[x] " : "[ ] ") : ""
    let body = (node.content ?? []).map(block).filter { !$0.isEmpty }.joined(separator: "\n")
    let indent = String(repeating: " ", count: marker.count + 1)
    return "\(marker) \(box)" + body.replacing("\n", with: "\n\(indent)")
  }

  private static func inline(_ nodes: [Node]) -> String {
    nodes.map { node in
      guard let text = node.text else { return node.type == "hardBreak" ? "\n" : inline(node.content ?? []) }
      let marks = Set((node.marks ?? []).map(\.type))
      if marks.contains("code") { return "`\(text)`" }
      if marks.contains("bold") || marks.contains("strong") {
        let core = text.trimmingCharacters(in: .whitespaces)
        return core.isEmpty ? text : text.replacing(core, with: "**\(core)**", maxReplacements: 1)
      }
      return text
    }
    .joined()
  }
}

private final class Database {
  private var handle: OpaquePointer?

  init(_ url: URL) throws {
    guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw CueError("Couldn't open Cue's library.") }
    sqlite3_busy_timeout(handle, 3000)
  }

  deinit { sqlite3_close(handle) }

  func rows(_ sql: String, _ value: String? = nil) throws -> [[String]] {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure }
    defer { sqlite3_finalize(statement) }
    if let value { sqlite3_bind_text(statement, 1, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
    var rows: [[String]] = []
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_ROW: rows.append((0..<sqlite3_column_count(statement)).map { sqlite3_column_text(statement, $0).map { String(cString: $0) } ?? "" })
      case SQLITE_DONE: return rows
      default: throw failure
      }
    }
  }

  private var failure: CueError { CueError("Couldn't read Cue's library: \(String(cString: sqlite3_errmsg(handle)))") }
}
