import AppKit

/// Cue in the menu bar: starts and stops a recording, and shows the next meeting.
@MainActor
final class MenuBar: NSObject, NSMenuDelegate {
  private let app: AppModel
  private let capsule: CapsuleWindow
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

  init(app: AppModel, capsule: CapsuleWindow) {
    (self.app, self.capsule) = (app, capsule)
    super.init()
    item.button?.imagePosition = .imageLeading
    item.menu = NSMenu()
    item.menu?.delegate = self
    update()
  }

  /// Cue's own mark: its dot grows while recording, has a ring while the coach listens, and a second dot when it has something to say.
  func update() {
    let said = app.freshNudge != nil
    let name =
      app.recorder.state == .idle ? "default" : !app.settings.nudges ? "recording" : said ? "coach_nudged" : "coach"
    let image = NSImage(contentsOf: resources.appending(path: "MenuBar/\(name).png"))
    image?.size = NSSize(width: 18, height: 18)
    image?.isTemplate = true
    image?.accessibilityDescription = name == "default" ? "Cue" : "Cue, recording"
    item.button?.image = image
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    if let start = app.recorder.startedAt {
      menu.addItem(.sectionHeader(title: "Recording for \(Line.time(Date.now.timeIntervalSince(start)))"))
      add("Stop Recording", to: menu) { [app] in Task { await app.stop() } }
    } else {
      add("Record", to: menu) { [app] in Task { await app.record() } }
    }
    if let next = app.next {
      menu.addItem(.separator())
      menu.addItem(.sectionHeader(title: "Next, at \(next.start.formatted(date: .omitted, time: .shortened))"))
      add(next.title, to: menu) { [app] in app.open(next) }
    }
    menu.addItem(.separator())
    add("Open Cue", to: menu) { [app] in app.openMain?() }
    if capsule.shown {
      add("Hide the Small Window", to: menu) { [app] in app.unfloat() }
    } else {
      add("Show the Small Window", to: menu) { [app] in app.float() }
    }
    add("Settings…", to: menu) { [app] in app.openSettings(.general) }
    if case .ready(let version) = app.updates.state, app.updateWaits == nil {
      add("Restart to Update to \(version)", to: menu) { [app] in app.updates.restart() }
    }
    menu.addItem(.separator())
    menu.addItem(withTitle: "Quit Cue", action: #selector(NSApplication.terminate), keyEquivalent: "")
  }

  private func add(_ title: String, to menu: NSMenu, action: @escaping () -> Void) {
    let item = NSMenuItem(title: title, action: #selector(run), keyEquivalent: "")
    (item.target, item.representedObject) = (self, action)
    menu.addItem(item)
  }

  @objc private func run(_ item: NSMenuItem) { (item.representedObject as? () -> Void)?() }
}
