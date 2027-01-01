import Foundation

/// What the coach's own tools do.
extension AppModel {
  func use(tool: String, in meeting: String, _ arguments: [String: Any]) async throws -> String {
    guard let meeting = library.meetings.first(where: { $0.id == meeting }) else { throw CueError("This meeting is gone.") }
    func text(_ name: String) throws -> String {
      guard let value = (arguments[name] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
        throw CueError("\(name) is missing.")
      }
      return value
    }
    let coach = coach(for: meeting)
    switch tool {
    case "search_meetings":
      let words = try text("query").split(separator: " ").map(String.init)
      let found = library.meetings.filter { one in one.id != meeting.id && words.allSatisfy(one.matches) }.prefix(20)
      return found.isEmpty
        ? "No meeting has all of these words. Try fewer or other words."
        : found.map { "\($0.id) · \($0.title.isEmpty ? "Untitled" : $0.title) · \($0.date.formatted(date: .abbreviated, time: .shortened))" }.joined(
          separator: "\n")
    case "read_meeting":
      let id = try text("id")
      guard let other = library.meetings.first(where: { $0.id == id }) else { throw CueError("There is no meeting with this id.") }
      return
        "\(other.title), \(other.date.formatted(date: .long, time: .shortened))\n\n<notes>\n\(other.notes)\n</notes>\n\n<summary>\n\(other.summary)\n</summary>\n\n<transcript>\n\(other.text(of: other.transcript.lines))\n</transcript>"
    case "name_speaker":
      let (speaker, name) = (try text("speaker"), try text("name"))
      guard let voice = meeting.transcript.all.first(where: { $0.side == .them && meeting.name(of: $0) == speaker })?.voice else {
        throw CueError("Nobody here is shown as \(speaker).")
      }
      let old = meeting.names[voice]
      self.name(voice, name, in: meeting)
      coach.changed("\(speaker) is now \(name)") { [weak self] in self?.name(voice, old, in: meeting) }
      return "Done."
    case "add_to_notes":
      let addition = try text("text")
      let old = meeting.notes
      let new = old.isEmpty ? addition : "\(old)\n\n\(addition)"
      meeting.notes = new
      // Typing after it wins: only what was added goes.
      coach.changed("Added to your notes") {
        meeting.notes = meeting.notes == new ? old : meeting.notes.replacing(addition, with: "", maxReplacements: 1)
      }
      return "Added."
    case "rename_meeting":
      let (title, old) = (try text("title"), meeting.title)
      meeting.title = title
      coach.changed("Renamed to “\(title)”") { meeting.title = old }
      return "Renamed."
    case "remember":
      let fact = try text("fact").replacing("\n", with: " ")
      let old = settings.memory
      guard !old.components(separatedBy: "\n").contains(fact) else { return "You already knew that." }
      settings.memory = old.isEmpty ? fact : "\(old)\n\(fact)"
      coach.changed("Will remember: \(fact)") { [settings] in settings.forget(fact) }
      return "Remembered."
    case "forget":
      let (fact, old) = (try text("fact"), settings.memory)
      settings.forget(fact)
      guard settings.memory != old else { throw CueError("Nothing remembered says exactly that.") }
      coach.changed("Forgot: \(fact)") { [settings] in settings.memory = old }
      return "Forgotten."
    case "stop_recording":
      guard isRecording(meeting) else { throw CueError("This meeting isn't being recorded.") }
      coach.changed("Stopped the recording", undo: nil)
      Task { await stop() }
      return "Stopped."
    default: throw CueError("There is no tool called \(tool).")
    }
  }
}
