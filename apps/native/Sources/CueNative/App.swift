import AppKit
import Carbon.HIToolbox
import SwiftUI

@main @MainActor
enum CueNative {
  private static let delegate = AppDelegate()  // NSApplication doesn't retain it.

  static func main() {
    // Not an async main: the app would then run inside one main-actor job, and no other could ever start.
    if ["transcribe", "rewrite", "ask", "summarize", "watch", "coach", "import"].contains(
      CommandLine.arguments.dropFirst().first)
    {
      Task {
        await CommandLineTools.run(Array(CommandLine.arguments.dropFirst()))
        exit(0)
      }
      dispatchMain()
    }
    Typeface.register()
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.regular)
    NSApplication.shared.mainMenu = menu()
    NSApplication.shared.run()
  }

  private static func menu() -> NSMenu {
    func submenu(_ title: String, _ items: [(String, Selector, String)]) -> NSMenuItem {
      let item = NSMenuItem()
      item.submenu = NSMenu(title: title)
      for (name, action, key) in items {
        item.submenu?.addItem(withTitle: name, action: action, keyEquivalent: key)
      }
      return item
    }
    let window = submenu(
      "Window",
      [
        ("Show Next Tab", #selector(AppDelegate.nextTab), "\t"),
        ("Show Previous Tab", #selector(AppDelegate.previousTab), "\u{19}"),
        ("Show or Hide the Coach on Top", #selector(AppDelegate.toggleFloating), ""),
        ("Minimize", #selector(NSWindow.performMiniaturize), "m"),
      ])
    window.submenu?.items[0].keyEquivalentModifierMask = .control
    window.submenu?.items[1].keyEquivalentModifierMask = [.control, .shift]
    let bar = NSMenu()
    bar.items = [
      submenu(
        "Cue",
        [
          ("Check for Updates…", #selector(AppDelegate.checkForUpdates), ""),
          ("Settings…", #selector(AppDelegate.openSettings), ","),
          ("Hide Cue", #selector(NSApplication.hide), "h"),
          ("Quit Cue", #selector(NSApplication.terminate), "q"),
        ]),
      submenu(
        "File",
        [
          ("New Tab", #selector(AppDelegate.newTab), "t"),
          ("Reopen Closed Tab", #selector(AppDelegate.reopenTab), "T"),
          ("Close Tab", #selector(AppDelegate.closeTab), "w"),
          ("Close Window", #selector(NSWindow.performClose), "W"),
        ]),
      submenu(
        "Edit",
        [
          ("Undo", Selector(("undo:")), "z"), ("Redo", Selector(("redo:")), "Z"),
          ("Cut", #selector(NSText.cut), "x"),
          ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste), "v"),
          ("Select All", #selector(NSText.selectAll), "a"),
        ]),
      window,
    ]
    return bar
  }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
  private lazy var app = AppModel(
    library: Demo.isOn
      ? (CommandLine.arguments.contains("worst") ? WorstCase.library() : Demo.library())
      : Library(root: Library.defaultRoot),
    settings: Demo.isOn ? Demo.settings() : nil, store: Demo.isOn ? nil : .standard, hearing: Demo.isOn ? Demo.hearing() : Hearing())
  private var window: NSWindow!
  private var floating: FloatingWindow?
  private lazy var subtitles = SubtitlesWindow(settings: app.settings)
  private var hotKey: HotKey?
  /// `NSApp.isActive` also says so while the small window has the keyboard and the call's app is in front.
  private var inFront = false
  private var menuBar: MenuBar?

  func applicationDidFinishLaunching(_: Notification) {
    if !Demo.isOn, app.library.meetings.isEmpty,
      FileManager.default.fileExists(atPath: CueImport.source.appending(path: "app.db").path)
    {
      app.importFromCue()
    }

    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.title = "Cue"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    // An empty toolbar makes the title bar as tall as the headers, which centres the window's buttons on them.
    window.toolbar = NSToolbar()
    window.toolbarStyle = .unified
    window.titlebarSeparatorStyle = .none
    window.minSize = NSSize(width: 900, height: 520)
    window.delegate = self
    let view = NSHostingView(rootView: MainView(app: app))
    view.safeAreaRegions = []  // The headers line up with the window's buttons by themselves.
    window.contentView = view
    window.center()
    if !Demo.isOn { window.setFrameAutosaveName("main") }

    watchLook()
    app.openMain = { [weak self] in self?.showMain() }
    if Demo.isOn { Demo.show(app, in: window) }
    if Demo.snapshot(of: window) { return }
    if Demo.isOn, let floating = Demo.floating(app) {
      self.floating = floating
      let open = app.capsuleOpen
      app.float()
      app.capsuleOpen = open
      return watchApp()
    }
    if !Demo.isOn {
      app.settings.adoptFromCue()
      Task { await app.finishInterrupted() }
      menuBar = MenuBar(
        app: app, floats: { [weak self] in self?.floats ?? false },
        openCoach: { [weak self] in self?.openCoach() })
      _ = app.notifier  // A click on a notification can be what starts Cue.
      app.watchCalls()
      app.watchCalendar()
      app.watchUpdates()
      app.completeSpeech()
      hotKey = HotKey(kVK_ANSI_K, cmdKey | shiftKey) { [weak self] in self?.summon() }
    }
    watchApp()
    NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
    ) { [weak self] note in
      // Sheets and dialogs are windows of their own.
      MainActor.assumeIsolated {
        if self?.app.hides == true { (note.object as? NSWindow)?.sharingType = .none }
      }
    }
    showMain()
    // Typing starts nowhere, instead of in the title, where the first key would replace it.
    DispatchQueue.main.async { self.window.makeFirstResponder(nil) }
  }

  /// On top of whatever is in front, ready to type.
  private func openCoach() {
    app.float()
    updateWindows()
    floating?.takeKeyboard()
  }

  /// ⇧⌘K from any app: the coach.
  private func summon() {
    if !inFront, app.recorder.meeting != nil || floats || floating?.shown == true {
      guard floats, app.capsuleOpen else { return openCoach() }
      app.capsuleOpen = false
      updateWindows()
    } else {
      app.showCoach()
    }
  }

  /// In full screen the toolbar is a bar of its own, always there, over the top of the page.
  func windowWillEnterFullScreen(_: Notification) { window.toolbar = nil }
  func windowDidExitFullScreen(_: Notification) { window.toolbar = NSToolbar() }

  private func showMain() {
    window.makeKeyAndOrderFront(nil)
    NSApplication.shared.activate()
  }

  private func watchLook() {
    withObservationTracking {
      Look.current.theme = Demo.isOn ? Demo.theme ?? app.settings.look : app.settings.look
      if !Demo.isOn {
        NSApp.appearance =
          switch app.settings.appearance {
          case .system: nil
          case .light: NSAppearance(named: .aqua)
          case .dark: NSAppearance(named: .darkAqua)
          }
        // Nil is the one in the app, which macOS draws best.
        NSApp.applicationIconImage = app.settings.icon == .cue ? nil : app.settings.iconImage
      }
    } onChange: {
      Task { @MainActor in self.watchLook() }
    }
  }

  /// While recording, nothing Cue shows can be seen by people the screen is shared with, unless the settings allow it. The small window is on top of
  /// other apps during a call, and wherever the user is when it has something to ask.
  private func watchApp() {
    withObservationTracking(updateWindows) { Task { @MainActor in self.watchApp() } }
  }

  private func updateWindows() {
    let recording = app.recorder.state != .idle
    window?.sharingType = app.hides ? .none : .readOnly
    if floating?.mode != app.settings.coachMode {
      floating?.close()
      floating = FloatingWindow(app: app, mode: app.settings.coachMode)
      floating?.dropped = { [weak self] in self?.updateWindows() }
    }
    floating?.hides = app.settings.hidden
    floating?.open = app.capsuleOpen
    let asks = recording ? app.callEnded : app.callOffer != nil
    menuBar?.update()
    let seamless = app.settings.coachMode == .seamless
    let waits =
      seamless && !app.settings.barStays && !app.capsuleOpen
      && app.floating.map(app.news)?.id.isEmpty != false
    floating?.show(asks || floats && !waits)
    subtitles.hides = app.settings.hidden
    let captioned = seamless && recording && floats && app.settings.subtitles != .off
    subtitles.show(captioned ? app.floating : nil, on: floating?.screen ?? .zero)
  }

  /// The coach is on top of other apps, though in the seamless look its bar may wait to be called.
  private var floats: Bool {
    (app.floats ?? (app.recorder.state != .idle && !inFront)) && app.floating != nil
  }

  func application(
    _: NSApplication, continue activity: NSUserActivity,
    restorationHandler _: @escaping ([any NSUserActivityRestoring]) -> Void
  )
    -> Bool
  {
    guard let meeting = Spotlight.meeting(in: activity) else { return false }
    app.open(meeting)
    return true
  }

  @objc func toggleFloating() { floats ? app.unfloat() : app.float() }

  @objc func newTab() {
    app.tabs.open(.blank, apart: true)
    showMain()
  }

  @objc func reopenTab() {
    app.tabs.reopen()
    showMain()
  }

  /// The window instead, when it has one page or isn't the main one. The call's tab stays.
  @objc func closeTab() {
    guard NSApp.keyWindow === window, app.tabs.several else {
      return NSApp.keyWindow?.performClose(nil) ?? ()
    }
    app.tabs.close(app.tabs.current)
  }

  @objc func nextTab() { app.tabs.step(1) }
  @objc func previousTab() { app.tabs.step(-1) }

  func validateMenuItem(_ item: NSMenuItem) -> Bool {
    switch item.action {
    case #selector(nextTab), #selector(previousTab): app.tabs.several
    case #selector(reopenTab): app.tabs.canReopen
    case #selector(closeTab):
      NSApp.keyWindow !== window || !app.tabs.several || app.tabs.canClose(app.tabs.current)
    default: true
    }
  }

  @objc func checkForUpdates() {
    app.openSettings(.updates)
    Task { await app.updates.check() }
  }

  @objc func openSettings() { app.openSettings(.general) }

  func applicationDidResignActive(_: Notification) {
    inFront = false
    updateWindows()
  }
  func applicationDidBecomeActive(_: Notification) {
    inFront = true
    updateWindows()
  }

  func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
    showMain()
    return true
  }

  /// Quitting mid-call still saves the last words.
  func applicationWillTerminate(_: Notification) {
    do { try app.updates.replace() } catch { Log.error("the update couldn't be installed", error) }
  }

  func applicationShouldTerminate(_ application: NSApplication) -> NSApplication.TerminateReply {
    app.tabs.save()
    guard app.recorder.state != .idle else {
      app.library.saveAll()
      return .terminateNow
    }
    Task {
      await app.recorder.stop()
      app.library.saveAll()
      application.reply(toApplicationShouldTerminate: true)
    }
    return .terminateLater
  }
}
