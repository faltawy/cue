import Foundation
import Observation

@MainActor @Observable
final class Library {
  private(set) var meetings: [Meeting] = []
  /// Everyone in them, the latest first.
  var people: [String] {
    var seen = Set<String>()
    return Array(meetings.flatMap(\.people).filter { seen.insert($0).inserted }.prefix(40))
  }
  var selected: Meeting?
  let root: URL

  static var defaultRoot: URL { URL.applicationSupportDirectory.appending(path: "Cue Native/Meetings") }

  init(root: URL) {
    self.root = root
    let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
    meetings = folders.compactMap {
      do { return try Meeting(folder: $0) } catch {
        NSLog("skipping \($0.lastPathComponent): \(error)")
        return nil
      }
    }
    sort()
    selected = meetings.first
  }

  func add(title: String = "", at date: Date = .now) -> Meeting {
    let id = UUID().uuidString.lowercased()
    let meeting = Meeting(.init(id: id, title: title, date: date, duration: 0, names: [:], audio: [], lines: []), folder: root.appending(path: id))
    meeting.save()
    meetings.append(meeting)
    sort()
    selected = meeting
    return meeting
  }

  /// To the Trash. Returns where it is there, for putting it back.
  func delete(_ meeting: Meeting) throws -> URL? {
    meeting.save()
    var place: NSURL?
    try FileManager.default.trashItem(at: meeting.folder, resultingItemURL: &place)
    meetings.removeAll { $0.id == meeting.id }
    if selected?.id == meeting.id { selected = meetings.first }
    return place as URL?
  }

  func restore(_ meeting: Meeting, from trash: URL) throws {
    try FileManager.default.moveItem(at: trash, to: meeting.folder)
    meetings.append(meeting)
    sort()
    selected = meeting
  }

  func importFromCue() throws -> Int {
    let known = Set(meetings.map(\.id))
    let added = try CueImport(into: root).run(skipping: known).map { try Meeting(folder: $0) }
    meetings += added
    sort()
    selected = selected ?? meetings.first
    return added.count
  }

  func saveAll() { meetings.forEach { $0.saveIfNeeded() } }

  private func sort() { meetings.sort { $0.date > $1.date } }

  /// Meetings by day for the last week, then by month.
  static func grouped(_ meetings: [Meeting], now: Date = .now) -> [(label: String, meetings: [Meeting])] {
    let calendar = Calendar.current
    var groups: [(label: String, meetings: [Meeting])] = []
    for meeting in meetings {
      let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: meeting.date), to: calendar.startOfDay(for: now)).day ?? 0
      let label =
        switch days {
        case ...0: "Today"
        case 1: "Yesterday"
        case 2..<7: meeting.date.formatted(.dateTime.weekday(.wide))
        default: meeting.date.formatted(.dateTime.month(.wide).year())
        }
      if groups.last?.label == label { groups[groups.count - 1].meetings.append(meeting) } else { groups.append((label, [meeting])) }
    }
    return groups
  }
}
