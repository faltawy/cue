import EventKit

/// A calendar event, as far as a meeting needs it.
struct Event: Codable, Equatable, Sendable {
  let title: String
  let start: Date
  let end: Date
  /// Everyone invited except the user.
  var people: [String] = []
  var notes = ""

  /// The one the user is most likely in: under way, or about to begin. The latest to start wins over a long block around it.
  static func current(in events: [Event], at now: Date) -> Event? {
    events.filter { $0.start.timeIntervalSince(now) < 600 && $0.end > now }.max { $0.start < $1.start }
  }

  static func next(in events: [Event], at now: Date) -> Event? { events.filter { $0.start > now }.min { $0.start < $1.start } }
}

/// The user's calendars, read only.
final class CalendarEvents {
  private let store = EKEventStore()

  static var allowed: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

  func ask() async throws -> Bool { try await store.requestFullAccessToEvents() }

  func today() -> [Event] {
    guard Self.allowed else { return [] }
    let day = store.predicateForEvents(withStart: .now - 4 * 3_600, end: .now + 12 * 3_600, calendars: nil)
    return store.events(matching: day).filter { event in
      !event.isAllDay && event.status != .canceled && event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } != true
    }
    .map { event in
      let people = (event.attendees ?? []).filter { !$0.isCurrentUser && $0.participantType != .room && $0.participantType != .resource }
      return Event(
        title: event.title ?? "", start: event.startDate, end: event.endDate, people: people.compactMap(\.name), notes: event.notes ?? "")
    }
  }
}
