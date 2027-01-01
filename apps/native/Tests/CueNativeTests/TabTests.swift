import Foundation
import Testing

@testable import CueNative

@MainActor
private func library() -> Library {
  let library = Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
  for (days, title) in [(3, "C"), (2, "B"), (1, "A")] { _ = library.add(title: title, at: .now - Double(days) * 86_400) }
  return library
}

extension Tabs {
  /// Like "A *B settings", with a star at the one in front.
  fileprivate var shown: String {
    all.map { ($0 === current ? "*" : "") + ($0.meeting?.title ?? $0.settings?.rawValue ?? "blank") }.joined(separator: " ")
  }
}

@Test @MainActor func aMeetingOpensInTheTabOrInOneOfItsOwn() {
  let library = library()
  let (a, b, c) = (library.meetings[0], library.meetings[1], library.meetings[2])
  let tabs = Tabs(library: library, store: nil)
  #expect(tabs.shown == "*A")
  tabs.open(.meeting(b))
  #expect(tabs.shown == "*B")
  tabs.open(.meeting(a), apart: true)
  #expect(tabs.shown == "B *A")
  tabs.open(.meeting(b), apart: true)
  #expect(tabs.shown == "*B A")
  tabs.open(.blank, apart: true)
  tabs.open(.meeting(c), apart: true)
  #expect(tabs.shown == "B *C A")
  tabs.open(.settings(.coach), apart: true)
  tabs.open(.settings(.updates), apart: true)
  #expect(tabs.shown == "B C *updates A")
}

@Test @MainActor func closingATabGoesBackAndItCanBeReopened() {
  let library = library()
  let tabs = Tabs(library: library, store: nil)
  tabs.open(.meeting(library.meetings[1]), apart: true)
  tabs.open(.meeting(library.meetings[2]), apart: true)
  tabs.select(tabs.all[0])
  var left: [String] = []
  tabs.left = { if case .settings(let page) = $0 { left.append(page.rawValue) } }
  tabs.open(.settings(.general), apart: true)
  #expect(tabs.shown == "A *general B C" && left.isEmpty)
  tabs.close(tabs.current)
  #expect(tabs.shown == "*A B C" && left == ["general"])
  tabs.reopen()
  #expect(tabs.shown == "A *general B C" && !tabs.canReopen)
  while tabs.several { tabs.close(tabs.current) }
  #expect(!tabs.canClose(tabs.current))
}

@Test @MainActor func theCallsTabIsFirstAndStays() {
  let library = library()
  let (a, b, c) = (library.meetings[0], library.meetings[1], library.meetings[2])
  let tabs = Tabs(library: library, store: nil)
  tabs.open(.meeting(b), apart: true)
  tabs.hold(c)
  #expect(tabs.shown == "*C A B")
  tabs.close(tabs.current)
  #expect(tabs.shown == "*C A B")
  tabs.move(tabs.all[2], to: 0)
  #expect(tabs.shown == "*C B A")
  tabs.close(tabs.all[1])
  tabs.close(tabs.all[1])
  tabs.open(.meeting(a))
  #expect(tabs.shown == "C *A")
  tabs.release()
  tabs.close(tabs.all[0])
  #expect(tabs.shown == "*A")
}

@Test @MainActor func tabsComeBackAfterARestart() throws {
  let name = UUID().uuidString
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let library = library()
  let tabs = Tabs(library: library, store: store)
  tabs.current.section = .notes
  tabs.open(.meeting(library.meetings[1]), apart: true)
  tabs.open(.settings(.tools), apart: true)
  tabs.open(.blank, apart: true)
  tabs.select(tabs.all[1])
  let gone = Library(root: library.root)
  #expect(Tabs(library: gone, store: store).shown == "A *B tools")
  #expect(Tabs(library: gone, store: store).all[0].section == .notes)
  _ = try gone.delete(gone.meetings[0])
  #expect(Tabs(library: gone, store: store).shown == "*B tools")
}

@Test @MainActor func aDeletedMeetingsTabGoesWithIt() {
  let library = library()
  let app = AppModel(library: library)
  let (a, b) = (library.meetings[0], library.meetings[1])
  app.tabs.open(.meeting(b), apart: true)
  app.delete(b)
  #expect(app.tabs.shown == "*A" && !app.tabs.canReopen)
  app.undo()
  #expect(app.tabs.shown == "A *B")
  app.tabs.close(app.tabs.current)
  app.delete(a)
  #expect(app.tabs.shown == "*B")
}
