import Foundation
import Observation

enum Side: String, Codable, Sendable { case me, them }

struct Line: Identifiable, Equatable, Codable, Sendable {
  var id = UUID()
  let side: Side
  var speaker: Int?
  /// Seconds since the recording started.
  let start: TimeInterval
  var end: TimeInterval?
  var text: String

  /// Who this voice is, for naming it.
  var voice: String { "\(side.rawValue)\(speaker.map { "-\($0)" } ?? "")" }
  var time: String { Self.time(start) }
  /// Imported lines don't have an end; people say about two and a half words a second.
  var ending: TimeInterval { end ?? start + Double(text.split(separator: " ").count) * 0.4 }

  static func seconds(_ time: String) -> TimeInterval? {
    let parts = time.split(separator: ":").map { Double($0) }
    guard (2...3).contains(parts.count), !parts.contains(nil) else { return nil }
    return parts.reduce(0) { $0 * 60 + ($1 ?? 0) }
  }
  static func time(_ seconds: TimeInterval) -> String {
    Duration.seconds(seconds).formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond))
  }
}

/// Finished lines in the order they were started, and what each side is saying right now.
struct Transcript: Equatable {
  private(set) var lines: [Line] = []
  private(set) var speaking: [Side: Line] = [:]

  init(lines: [Line] = []) { self.lines = lines }

  /// Returns the line that was finished, if any.
  @discardableResult
  mutating func apply(_ event: SpeechEvent, from side: Side, at now: TimeInterval) -> Line? {
    switch event {
    case .partial(let text, let speaker):
      var line = speaking[side] ?? Line(side: side, start: now, text: text)
      (line.text, line.speaker) = (text, speaker)
      speaking[side] = line
      return nil
    case .final(let text, let speaker):
      var line = speaking.removeValue(forKey: side) ?? Line(side: side, start: now, text: text)
      (line.text, line.speaker, line.end) = (text, speaker, now)
      lines.insert(line, at: lines.lastIndex { $0.start <= line.start }.map { $0 + 1 } ?? 0)
      return line
    case .failed:
      return nil
    }
  }

  var live: [Line] { speaking.values.sorted { $0.start < $1.start } }
  var all: [Line] { lines + live }
}

struct Message: Identifiable, Codable, Equatable {
  /// `change` is something the coach did to the meeting.
  enum Kind: String, Codable { case question, answer, nudge, change, wrapUp, error }
  var id = UUID()
  let kind: Kind
  var text: String
  var images: Int?
  /// The names of the skills, meetings and files that came with a question.
  var attached: [String]?
  var thought: Thought?
  var steps: [Step]?
  var move: Move?
  var useful: Bool?
  var talk: Talk?
  var wrapUp: WrapUp?
  /// The question to send again after an error.
  var retry: String?
}

/// The coach thinking before it answers.
struct Thought: Codable, Equatable {
  var text = ""
  /// Nil while it goes on.
  var seconds: TimeInterval?
}

/// Which folder the coach reads in a meeting.
enum Project: Codable, Equatable, Sendable {
  /// The one in the settings.
  case standard
  case nothing
  case folder(URL)
}

/// A meeting is a folder: meeting.json, notes.md, summary.md, chat.json and its audio.
@MainActor @Observable
final class Meeting: Identifiable {
  struct Details: Codable {
    var id: String
    var title: String
    var date: Date
    var duration: TimeInterval
    var names: [String: String]
    var audio: [String]
    var lines: [Line]
    var intent: Intent?
    var goal: String?
    var event: Event?
    var project: Project?
    var declined: [String: String]?
  }

  nonisolated let id: String
  let folder: URL
  var title: String { didSet { changed() } }
  var date: Date { didSet { changed() } }
  var duration: TimeInterval { didSet { changed() } }
  /// Names the user gave to voices.
  var names: [String: String] { didSet { changed() } }
  /// Names Cue suggested for a voice and the user didn't want.
  var declined: [String: String]? { didSet { changed() } }
  /// Who the voices without a name sound like.
  var resembles: [String: String] = [:]
  var audio: [String] { didSet { changed() } }
  var transcript: Transcript { didSet { if transcript.lines != oldValue.lines { changed() } } }
  var notes: String { didSet { changed() } }
  var summary: String { didSet { changed() } }
  var chat: [Message] { didSet { changed() } }

  var intent: Intent { didSet { changed() } }
  var goal: String { didSet { changed() } }
  /// What the calendar says about it.
  var event: Event? { didSet { changed() } }
  var project: Project { didSet { changed() } }
  /// The coach doesn't speak up by itself.
  var quiet = false

  var summarizing = false
  /// How much of the recording has been heard again.
  var rewriting: Double?
  var problem: String?
  private var saving: Task<Void, Never>?
  /// It is in the Trash. An answer or a summary may still arrive, and mustn't bring its folder back.
  var deleted = false

  init(_ details: Details, notes: String = "", summary: String = "", chat: [Message] = [], folder: URL) {
    id = details.id
    self.folder = folder
    title = details.title
    date = details.date
    duration = details.duration
    names = details.names
    declined = details.declined
    audio = details.audio
    transcript = Transcript(lines: details.lines)
    intent = details.intent ?? .general
    goal = details.goal ?? ""
    event = details.event
    project = details.project ?? .standard
    self.notes = notes
    self.summary = summary
    self.chat = chat
  }

  convenience init(folder: URL) throws {
    func text(_ name: String) -> String { (try? String(contentsOf: folder.appending(path: name), encoding: .utf8)) ?? "" }
    let details = try JSONDecoder().decode(Details.self, from: Data(contentsOf: folder.appending(path: "meeting.json")))
    let chat = (try? Data(contentsOf: folder.appending(path: "chat.json"))).flatMap { try? JSONDecoder().decode([Message].self, from: $0) }
    self.init(details, notes: text("notes.md"), summary: text("summary.md"), chat: chat ?? [], folder: folder)
  }

  /// Who was invited, and who was named.
  var people: [String] {
    var seen = Set<String>()
    return ((event?.people ?? []) + names.values.sorted()).filter { !$0.isEmpty && seen.insert($0).inserted }
  }
  var isEmpty: Bool { transcript.all.isEmpty && audio.isEmpty }
  /// It hasn't taken place yet. Old ones can have only a summary.
  var isAhead: Bool { isEmpty && summary.isEmpty }

  func name(of line: Line) -> String {
    if let name = names[line.voice] { return name }
    return switch line.side {
    case .me: "You"
    case .them: line.speaker.map { "Speaker \($0)" } ?? "Them"
    }
  }

  func text(of lines: [Line]) -> String { lines.map { "[\($0.time)] \(name(of: $0)): \($0.text)" }.joined(separator: "\n") }

  func matches(_ search: String) -> Bool {
    title.localizedStandardContains(search) || notes.localizedStandardContains(search) || summary.localizedStandardContains(search)
      || transcript.lines.contains { $0.text.localizedStandardContains(search) }
  }

  /// Saves shortly after the last change, so typing doesn't write on every key.
  private func changed() {
    saving?.cancel()
    saving = Task {
      try? await Task.sleep(for: .seconds(1))
      if !Task.isCancelled { save() }
    }
  }

  func save() {
    saving?.cancel()
    saving = nil
    guard !deleted else { return }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let details = Details(
        id: id, title: title, date: date, duration: duration, names: names, audio: audio, lines: transcript.lines, intent: intent, goal: goal,
        event: event, project: project, declined: declined)
      try JSONEncoder().encode(details).write(to: folder.appending(path: "meeting.json"), options: .atomic)
      try Data(notes.utf8).write(to: folder.appending(path: "notes.md"), options: .atomic)
      try Data(summary.utf8).write(to: folder.appending(path: "summary.md"), options: .atomic)
      try JSONEncoder().encode(chat).write(to: folder.appending(path: "chat.json"), options: .atomic)
    } catch {
      Log.error("a meeting couldn't be saved", error)
      problem = "Couldn't save this meeting: \(error.localizedDescription)"
    }
  }

  /// One side's sound, also while it is still being recorded. Meetings from the old Cue have both sides in one file.
  func recording(of side: Side) -> URL? {
    let file = "\(side.rawValue).m4a"
    return audio.contains(file) ? Recording.readable(folder.appending(path: file)) : nil
  }

  func forgetAudio() {
    for file in audio { Recording.remove(folder.appending(path: file)) }
    audio = []
  }

  /// After a recording, and at the next start when Cue was cut off in the middle of one. False when there was nothing to do.
  func finishAudio() async -> Bool {
    var finished = false
    for file in audio {
      do { finished = try await Recording.finish(folder.appending(path: file)) || finished } catch {
        problem = "Couldn't save the sound of this meeting: \(error.localizedDescription)"
      }
    }
    return finished
  }

  func saveIfNeeded() {
    if saving != nil { save() }
  }

  func summarize(with assistant: any Assistant) async {
    guard !summarizing, !transcript.lines.isEmpty else { return }
    (summarizing, problem) = (true, nil)
    defer { summarizing = false }
    do {
      let reply = try await assistant.reply(to: "<notes>\n\(notes)\n</notes>\n\n<transcript>\n\(text(of: transcript.lines))\n</transcript>")
      let (title, summary) = Self.split(reply)
      self.summary = summary
      if self.title.isEmpty, let title { self.title = title }
    } catch {
      Log.error("the summary failed", error)
      problem = "Couldn't write the summary: \(error.localizedDescription)"
    }
    await assistant.stop()
  }

  nonisolated static func split(_ reply: String) -> (title: String?, summary: String) {
    let reply = reply.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let title = reply.prefixMatch(of: #/Title: *(.+)/#) else { return (nil, reply) }
    return (String(title.1).trimmingCharacters(in: .whitespaces), reply[title.range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines))
  }
}
