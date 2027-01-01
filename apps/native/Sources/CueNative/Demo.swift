import SwiftUI

/// Made-up meetings, for working on the UI and for pictures of it. The README has the words that can follow `CueNative demo`.
@MainActor
enum Demo {
  nonisolated static let isOn = CommandLine.arguments.contains("demo")

  static var section: MeetingView.Section? {
    let words = CommandLine.arguments
    return words.contains("notes") ? .notes : words.contains("transcript") ? .transcript : words.contains("summary") ? .summary : nil
  }

  /// `--theme rose`
  static var theme: Theme? {
    let words = CommandLine.arguments
    return words.firstIndex(of: "--theme").flatMap { at in Theme.builtIn.first { words.count > at + 1 && $0.id == words[at + 1] } }
  }

  /// Everything the demo keeps, gone with the next restart of the Mac.
  nonisolated static let folder = FileManager.default.temporaryDirectory.appending(path: "cue-demo-\(UUID().uuidString)")

  /// The demo's own settings, the same every time. What follows on the command line still wins.
  static func settings() -> Settings {
    let name = "cue-demo"
    guard let store = UserDefaults(suiteName: name) else { return Settings() }
    store.removePersistentDomain(forName: name)
    let settings = Settings(store: store)
    Keys.made = [settings.speech.rawValue: "made-up"]
    (settings.hidden, settings.standIn) = (false, assistant)
    settings.terms = ["Noor Trading", "Atlas Coffee", "Khaled", "Sara"]
    settings.instructions = "I sell yearly plans to small companies. Keep it short."
    settings.memory = "I prefer short answers.\nKhaled decides at Noor Trading."
    settings.connectors = Array(connectors.prefix(2))
    settings.knowsVoices = true
    return settings
  }

  /// Opens the settings, or shows the small window in place of the main one.
  static func show(_ app: AppModel, in window: NSWindow) {
    let words = CommandLine.arguments
    app.tabs.current.section = section
    if words.contains("tabs") {
      let first = app.tabs.current
      app.library.meetings.dropFirst().prefix(isCall ? 3 : .max).forEach { app.tabs.open(.meeting($0), apart: true) }
      if isCall { app.tabs.select(first) }
    }
    if words.contains("blank") { app.tabs.open(.blank, apart: true) }
    if words.contains("settings") { app.openSettings(words.lazy.compactMap(SettingsView.Page.init).first ?? .general) }
    app.next = Event(title: "Trial run with Atlas Coffee", start: .now + 2_400, end: .now + 4_200, people: ["Maya", "Omar"])
    if isCall {
      Task {
        await app.record()
        guard words.contains("ask"), let meeting = app.recorder.meeting else { return }
        try? await Task.sleep(for: .seconds(36))  // Right after they asked.
        await app.coach(for: meeting).ask("What did they just ask?")
      }
    }
    if words.contains("voices"), let meeting = app.library.meetings.first {
      // The second person hasn't been named in this one yet.
      meeting.resembles["them-2"] = meeting.names.removeValue(forKey: "them-2")
    }
    if words.contains("scene") { return DemoScene.show(app, in: window) }
    if words.contains("approval"), let meeting = app.tabs.meeting {
      Task {
        let details = words.contains("worst") ? WorstCase.details : "Start: 12 January, 10:00\nTitle: Kickoff with Noor Trading\nWith: Khaled"
        _ = await app.coach(for: meeting).approve("Calendar: create event", details)
      }
    }
    guard words.contains("capsule") || words.contains("offer") else { return }
    app.capsuleOpen = words.contains("open")
    if words.contains("problem") { app.library.meetings.first?.problem = "Transcription stopped: the connection was lost. The recording goes on." }
    if words.contains("nudge") { app.freshNudge = app.library.meetings.first?.chat.last?.id }
    if words.contains("empty") { app.library.meetings.first?.transcript = Transcript() }
    guard words.contains("--snapshot") else { return }
    if words.contains("subtitles"), let meeting = app.library.meetings.first {
      window.contentView = NSHostingView(rootView: SubtitlesView(meeting: meeting, settings: app.settings, width: 1_040).background(Color.muted))
      return window.setContentSize(NSSize(width: 1_100, height: 200))
    }
    let place = FloatingPlace()
    let view = NSHostingView(
      rootView: FloatingView(app: app, mode: app.settings.coachMode, place: place, demo: capsule(app), demoCall: offered).background(Color.muted)
        .ignoresSafeArea())
    view.sizingOptions = []
    window.minSize = .zero
    window.contentView = NSView()
    window.contentView?.addSubview(view)
    place.makeRoom = { [weak window] room in
      window?.setContentSize(room.insetBy(dx: -FloatingPlace.margin, dy: -FloatingPlace.margin).size)
      if let content = window?.contentView { view.frame = place.frame(in: content) }
    }
  }

  static var updates: Updates {
    CommandLine.arguments.contains("ready")
      ? Updates(state: .ready("0.2.0"), notes: "- Follow a call in two languages at once.\n- Summaries are written faster.") : Updates()
  }

  /// The made-up call is on.
  static var isCall: Bool { CommandLine.arguments.contains("call") }
  /// The small window without a recording.
  static var isIdle: Bool { CommandLine.arguments.contains("idle") }
  private static var offered: String? { CommandLine.arguments.contains("offer") ? "com.apple.FaceTime" : nil }
  private static func capsule(_ app: AppModel) -> Meeting? { offered == nil ? app.library.meetings.first : nil }

  /// The small window as it floats during a call.
  static func floating(_ app: AppModel) -> FloatingWindow? {
    guard CommandLine.arguments.contains("capsule") || offered != nil else { return nil }
    return FloatingWindow(app: app, mode: app.settings.coachMode, demo: capsule(app), demoCall: offered)
  }

  /// `--after 20` waits that many seconds, for a call to get going.
  private static var wait: Double {
    let words = CommandLine.arguments
    return words.firstIndex(of: "--after").flatMap { words.count > $0 + 1 ? Double(words[$0 + 1]) : nil } ?? 1.5
  }

  static func snapshot(of window: NSWindow) -> Bool {
    let words = CommandLine.arguments
    if words.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    if words.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
    guard let at = words.firstIndex(of: "--snapshot"), words.count > at + 1 else { return false }
    window.orderBack(nil)
    // As in the app, where typing starts nowhere.
    DispatchQueue.main.async { window.makeFirstResponder(nil) }
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
      // The system's own capture, because the glass is drawn outside the app.
      let capture = try? Process.run(
        URL(filePath: "/usr/sbin/screencapture"), arguments: ["-x", "-o", "-l", "\(window.windowNumber)", words[at + 1]])
      capture?.waitUntilExit()
      exit(0)
    }
    return true
  }
}
