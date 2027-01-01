import Foundation
import Observation

/// One of the pages open in the main window.
@MainActor @Observable
final class Tab: Identifiable {
  enum Page {
    case blank
    case meeting(Meeting)
    case settings(SettingsView.Page)
  }

  nonisolated let id = UUID()
  fileprivate(set) var page: Page
  /// Which part of the meeting shows. Nil until it has been looked at.
  var section: MeetingView.Section?
  /// The moment the transcript should show.
  var jump: TimeInterval?
  /// Counts up, so the tab looked at last has the highest. Zero is never.
  fileprivate(set) var seen = 0

  init(_ page: Page = .blank, section: MeetingView.Section? = nil) { (self.page, self.section) = (page, section) }

  var meeting: Meeting? { if case .meeting(let meeting) = page { meeting } else { nil } }
  var settings: SettingsView.Page? { if case .settings(let page) = page { page } else { nil } }
  var isBlank: Bool { if case .blank = page { true } else { false } }
}

/// What is open in the main window. There is always a tab, and nothing is open twice.
@MainActor @Observable
final class Tabs {
  private(set) var all: [Tab]
  private(set) var current: Tab
  /// The meeting being recorded: its tab is the first, and stays.
  private(set) var held: Meeting?
  private var closed: [(tab: Tab, at: Int)] = []
  /// Another page came in front of this one.
  @ObservationIgnored var left: (Tab.Page) -> Void = { _ in }
  @ObservationIgnored private let store: UserDefaults?
  private static let key = "tabs"

  /// Those of the last time, or else the latest meeting.
  init(library: Library, store: UserDefaults?) {
    self.store = store
    let saved = store?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
    let tabs = (saved?.tabs ?? []).map { entry -> Tab? in
      if let page = entry.settings.flatMap(SettingsView.Page.init) { return Tab(.settings(page)) }
      return library.meetings.first { $0.id == entry.meeting }.map { Tab(.meeting($0), section: entry.section) }
    }
    let front = saved.flatMap { tabs.indices.contains($0.front) ? tabs[$0.front] : nil } ?? tabs.lazy.compactMap(\.self).first
    current = front ?? Tab(library.meetings.first.map(Tab.Page.meeting) ?? .blank)
    all = front == nil ? [] : tabs.compactMap(\.self)
    if all.isEmpty { all = [current] }
    current.seen = 1
  }

  var several: Bool { all.count > 1 }
  /// The meeting in front, or else the open one looked at last.
  var meeting: Meeting? { all.filter { $0.meeting != nil }.max { $0.seen < $1.seen }?.meeting }
  var canReopen: Bool { !closed.isEmpty }

  func tab(of meeting: Meeting) -> Tab? { all.first { $0.meeting?.id == meeting.id } }
  func isHeld(_ tab: Tab) -> Bool { held != nil && tab.meeting?.id == held?.id }
  func canClose(_ tab: Tab) -> Bool { several && !isHeld(tab) }

  func select(_ tab: Tab) {
    guard tab !== current else { return }
    change { current = tab }
  }

  func step(_ by: Int) {
    guard let at = index(of: current) else { return }
    select(all[(at + by + all.count) % all.count])
  }

  /// In this tab, or `apart` in one of its own. Where it is already open, that tab comes to the front.
  @discardableResult
  func open(_ page: Tab.Page, apart: Bool = false) -> Tab {
    if let there = all.first(where: { Self.same($0.page, page) }) {
      change {
        there.page = page
        current = there
      }
    } else if current.isBlank || !apart && !isHeld(current) {
      change { (current.page, current.section, current.jump) = (page, nil, nil) }
    } else {
      change {
        let tab = Tab(page)
        all.insert(tab, at: (index(of: current) ?? all.count - 1) + 1)
        current = tab
      }
    }
    return current
  }

  /// Back to the one looked at before it.
  func close(_ tab: Tab) {
    guard canClose(tab), let at = index(of: tab) else { return }
    change {
      all.remove(at: at)
      if !tab.isBlank { closed = closed.suffix(19) + [(tab, at)] }
      guard tab === current else { return }
      let last = all.max { $0.seen < $1.seen }
      current = last.flatMap { $0.seen > 0 ? $0 : nil } ?? all[min(at, all.count - 1)]
    }
  }

  func reopen() {
    guard let (tab, at) = closed.popLast() else { return }
    change {
      if let there = all.first(where: { Self.same($0.page, tab.page) }) {
        current = there
      } else {
        all.insert(tab, at: min(max(at, first), all.count))
        current = tab
      }
    }
  }

  /// Never before the meeting being recorded.
  func move(_ tab: Tab, to place: Int) {
    guard !isHeld(tab), let at = index(of: tab) else { return }
    let place = min(max(place, first), all.count - 1)
    guard place != at else { return }
    all.insert(all.remove(at: at), at: place)
    save()
  }

  func hold(_ meeting: Meeting) {
    let tab = open(.meeting(meeting), apart: true)
    all.removeAll { $0 === tab }
    all.insert(tab, at: 0)
    held = meeting
    save()
  }

  func release() { held = nil }

  /// The meeting is gone. The only tab shows another instead.
  func forget(_ meeting: Meeting, next: Meeting?) {
    closed.removeAll { $0.tab.meeting?.id == meeting.id }
    guard let tab = tab(of: meeting) else { return }
    if canClose(tab) {
      close(tab)
      closed.removeAll { $0.tab === tab }
    } else {
      open(next.map(Tab.Page.meeting) ?? .blank)
    }
  }

  func save() {
    let kept = all.filter { !$0.isBlank }
    let front = kept.max { $0.seen < $1.seen }
    let tabs = kept.map { Saved.Entry(meeting: $0.meeting?.id, section: $0.section, settings: $0.settings?.rawValue) }
    store?.set(try? JSONEncoder().encode(Saved(tabs: tabs, front: kept.firstIndex { $0 === front } ?? 0)), forKey: Self.key)
  }

  /// The first place a tab can have.
  private var first: Int { held == nil ? 0 : 1 }

  private func index(of tab: Tab) -> Int? { all.firstIndex { $0 === tab } }

  private func change(_ make: () -> Void) {
    let (tab, page) = (current, current.page)
    make()
    current.seen = (all.map(\.seen).max() ?? 0) + 1
    if tab !== current || !Self.same(page, current.page) { left(page) }
    save()
  }

  private static func same(_ one: Tab.Page, _ other: Tab.Page) -> Bool {
    switch (one, other) {
    case (.meeting(let one), .meeting(let other)): one.id == other.id
    case (.settings, .settings): true
    default: false
    }
  }

  private struct Saved: Codable {
    struct Entry: Codable {
      var meeting: String?
      var section: MeetingView.Section?
      var settings: String?
    }
    var tabs: [Entry]
    var front: Int
  }
}
