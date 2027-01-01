import AppKit
import Observation

@MainActor @Observable
final class AppModel {
  let library: Library
  let tabs: Tabs
  let settings: Settings
  let recorder: Recorder
  let voices: Voices
  let player = Player()
  let dictation = Dictation()
  let updates = Demo.isOn ? Demo.updates : Updates()
  var showsCoach = true
  /// Something that isn't about one meeting.
  var notice: String?
  var capsuleOpen = false
  /// Whether the user wants the small window. Nil leaves it to Cue: there during a recording, while Cue isn't in front.
  private(set) var floats: Bool?
  /// The suggestion the small window shows, until it is too old to use.
  var freshNudge: UUID?
  @ObservationIgnored var openMain: (() -> Void)?
  @ObservationIgnored private var detector = CallDetector()
  private(set) var callOffer: String?
  private(set) var callEnded = false
  /// Between a press on Record and the recording.
  @ObservationIgnored private var preparing = false
  /// The next meeting in the calendar.
  var next: Event?
  @ObservationIgnored private let calendar = CalendarEvents()
  @ObservationIgnored lazy var notifier = Notifier { [weak self] in self?.open($0) }
  private var coaches: [String: Coach] = [:]
  /// What was just done and can be taken back.
  private(set) var undoable: (id: UUID, text: String, undo: () -> Void)?
  @ObservationIgnored private lazy var tools = CoachTools { [weak self] in try await self?.use(tool: $1, in: $0, $2) ?? "" }

  init(library: Library, settings: Settings? = nil, store: UserDefaults? = nil, hearing: Hearing = Hearing()) {
    let settings = settings ?? Settings()
    (self.library, self.settings, recorder) = (library, settings, Recorder(hearing: hearing))
    voices = Voices(file: library.root.deletingLastPathComponent().appending(path: "voices.json"), read: hearing.voice)
    tabs = Tabs(library: library, store: store)
    tabs.left = { [weak self] in self?.left($0) }
    recorder.onLine = { [weak self] line in
      guard let self, let meeting = recorder.meeting else { return }
      if line.side == .them { compareVoices(in: meeting) }
      guard settings.nudges else { return }
      Task {
        guard let nudge = await self.coach(for: meeting).heard(line) else { return }
        self.freshNudge = nudge.id
        try? await Task.sleep(for: .seconds(90))
        if self.freshNudge == nudge.id { self.freshNudge = nil }
      }
    }
  }

  /// Nothing Cue shows is in screenshots or shared screens now.
  var hides: Bool { recorder.state != .idle && settings.hidden }

  func completeSpeech() {
    Task {
      do { try await TinySpeech.completeDownloads() } catch { Log.error("the language detector didn't arrive", error) }
    }
  }

  func coach(for meeting: Meeting) -> Coach {
    if let coach = coaches[meeting.id] { return coach }
    let setup = CoachSetup(
      make: { [settings] in settings.makeAssistant($0, effort: $1, toolbox: $2) },
      toolbox: { [settings, weak self] in
        guard var toolbox = settings.toolbox(for: meeting.project) else { return nil }
        do { if let own = try await self?.tools.server(for: meeting.id) { toolbox.servers.append(own) } } catch {
          Log.error("the coach's own tools are off", error)
        }
        return toolbox
      },
      // During the call answers must be quick; before and after, they can be thought through.
      effort: { [settings, weak self] in settings.effort ?? (self?.isRecording(meeting) == true ? .low : .medium) },
      live: { [weak self] in self?.isRecording(meeting) == true })
    let coach = Coach(for: meeting, setup: setup)
    coaches[meeting.id] = coach
    return coach
  }

  func openSettings(_ page: SettingsView.Page) {
    tabs.open(.settings(page), apart: true)
    openMain?()
  }

  /// Typing stops with the page, and the next question uses what was changed in the settings.
  private func left(_ page: Tab.Page) {
    NSApp?.mainWindow?.makeFirstResponder(nil)
    if dictation.listening { Task { await dictation.finish() } }
    guard case .settings = page else { return }
    notice = nil
    coachChanged()
  }

  /// In the open tab, or in a new one with ⌘ held, as in a browser.
  func open(_ meeting: Meeting) {
    let click = NSApp?.currentEvent.map { $0.type == .leftMouseUp && $0.modifierFlags.contains(.command) }
    tabs.open(.meeting(meeting), apart: click ?? false)
  }

  /// The coach beside a meeting.
  func showCoach() {
    if tabs.current.meeting == nil, let meeting = tabs.meeting ?? library.meetings.first { tabs.open(.meeting(meeting), apart: true) }
    showsCoach = true
    openMain?()
  }

  /// Shows the moment a coach's card points at, like 12:05.
  func show(_ time: String, in meeting: Meeting) {
    guard let seconds = Line.seconds(time) else { return }
    let tab = tabs.open(.meeting(meeting))
    (tab.section, tab.jump) = (.transcript, seconds)
    openMain?()
  }

  /// Why the other side of the call may be missing.
  var silence: String? {
    recorder.themSilent
      ? "No sound from the other side yet. If someone is talking, allow Cue in System Settings → Privacy & Security → Screen & System Audio Recording."
      : nil
  }

  /// The meeting the small window is about.
  var floating: Meeting? { recorder.meeting ?? (floats == nil ? nil : tabs.meeting) }

  func news(in meeting: Meeting) -> News {
    let approval = coach(for: meeting).approvals.first
    // The newest suggestion, until it is rated, closed or too old to use.
    let nudge = meeting.chat.last { $0.kind == .nudge }.flatMap { $0.id == freshNudge && $0.useful == nil ? $0 : nil }
    // The seamless look keeps suggestions out of the way. They are in the chat, in Cue.
    let shows = approval == nil && settings.coachMode == .window
    return News(problem: meeting.problem, approval: approval, nudge: shows ? nudge : nil)
  }

  func float() {
    if recorder.meeting == nil, tabs.meeting == nil { tabs.open(.meeting(library.meetings.first ?? library.add()), apart: true) }
    (floats, capsuleOpen) = (true, true)
  }

  func unfloat() { (floats, capsuleOpen) = (false, false) }

  func isRecording(_ meeting: Meeting) -> Bool { recorder.meeting?.id == meeting.id }

  /// Records into the open note when nothing was recorded in it yet, else into a new one. False when it couldn't start.
  @discardableResult
  func record() async -> Bool {
    guard recorder.state == .idle, !preparing else { return true }
    preparing = true
    defer { preparing = false }
    notice = nil
    await dictation.finish()
    dismissCall()
    guard var setup = await speechSetup() else { return false }
    let meeting = tabs.meeting.flatMap { $0.isAhead ? $0 : nil } ?? library.add()
    tabs.hold(meeting)
    if settings.usesCalendar, meeting.event == nil { meeting.event = Event.current(in: calendar.today(), at: .now) }
    if meeting.title.isEmpty, let event = meeting.event { meeting.title = event.title }
    setup.terms += meeting.event?.people ?? []
    player.pause()
    defer { library.sort() }
    do {
      try await recorder.start(meeting, with: settings.speech, setup)
      coach(for: meeting).warmUp()
      // Hidden was for the last call.
      if floats == false { floats = nil }
      return true
    } catch {
      tabs.release()
      Log.error("the recording didn't start", error)
      meeting.problem = error.localizedDescription
      return false
    }
  }

  /// Opens the settings instead when transcription isn't ready.
  private func speechSetup() async -> SpeechSetup? {
    var setup = settings.speechSetup
    if let local = settings.speech.local {
      setup.languages = await local.ready(settings.languages)
      if !setup.languages.isEmpty { return setup }
      notice = "Download a language first, so this Mac can write down what is said."
    } else {
      if !setup.key.isEmpty { return setup }
      notice = "Add your \(settings.speech.name) key first, or choose TinyASR, which needs none."
    }
    openSettings(.transcription)
    return nil
  }

  func dictate(_ write: @escaping (String) -> Void) async {
    guard recorder.state == .idle, let setup = await speechSetup() else { return }
    player.pause()
    do { try await dictation.start(with: settings.speech, setup, write: write) } catch { notice = "Dictation stopped: \(error.localizedDescription)" }
  }

  /// Another folder for one meeting's coach.
  func use(_ project: Project, in meeting: Meeting) {
    guard meeting.project != project else { return }
    meeting.project = project
    coach(for: meeting).settingsChanged()
  }

  /// Folders used lately, for choosing one again.
  var recentFolders: [URL] {
    var seen = Set([settings.folder].compactMap(\.self))
    return library.meetings.compactMap { if case .folder(let url) = $0.project { url } else { nil } }.filter { seen.insert($0).inserted }
  }

  /// A change made beside the question, such as another model.
  func coachChanged() { coaches.values.forEach { $0.settingsChanged() } }

  func stop() async {
    guard let meeting = recorder.meeting, recorder.state != .stopping else { return }
    await recorder.stop()
    tabs.release()
    learnVoices(in: meeting)
    (floats, capsuleOpen, freshNudge) = (floats ?? false, false, nil)
    if tabs.current.meeting?.id == meeting.id || player.meeting?.id == meeting.id { player.load(meeting) }
    coach(for: meeting).settingsChanged()
    Task {
      await summarize(meeting)
      if settings.notifies, !meeting.summary.isEmpty, !NSApp.isActive { notifier.summaryReady(meeting.id, title: meeting.title) }
    }
    if Talk(meeting.transcript.lines, name: meeting.name) != nil { Task { await coach(for: meeting).review() } }
  }

  /// Cue was cut off during a recording.
  func finishInterrupted() async {
    for meeting in library.meetings where recorder.meeting?.id != meeting.id {
      guard await meeting.finishAudio() else { continue }
      if player.meeting?.id == meeting.id { player.load(meeting) }
      if meeting.duration == 0 { meeting.duration = meeting.transcript.lines.last?.ending ?? 0 }
      meeting.save()
      learnVoices(in: meeting)
    }
  }

  func summarize(_ meeting: Meeting) async {
    let old = meeting.summary
    await meeting.summarize(with: settings.makeAssistant(Prompts.summary, effort: .medium))
    if !old.isEmpty, meeting.summary != old { offerUndo("Summary written again") { meeting.summary = old } }
    if settings.inSpotlight { Spotlight.add([meeting]) }
  }

  /// Hears the recording again on this Mac, in the languages of the settings.
  func rewrite(_ meeting: Meeting) async {
    guard !isRecording(meeting), meeting.rewriting == nil, let sides = Rewriter.sides(of: meeting) else { return }
    meeting.rewriting = 0
    defer { meeting.rewriting = nil }
    let languages = await TinySpeech.ready(settings.languages)
    guard !languages.isEmpty else {
      settings.speech = .tiny
      notice = "Download a language first, so this Mac can write the recording down."
      return openSettings(.transcription)
    }
    do {
      let new = try await Rewriter.transcript(of: sides, languages: languages, terms: settings.terms + (meeting.event?.people ?? [])) { done in
        Task { @MainActor in if meeting.rewriting != nil { meeting.rewriting = done } }
      }
      guard !new.lines.isEmpty else { throw CueError("nobody was heard speaking") }
      let (transcript, names) = (meeting.transcript, meeting.names)
      (meeting.transcript, meeting.resembles) = (new, [:])
      // TinyASR doesn't tell the people on the other side apart, so a name only stays when there was one.
      let theirs = names.filter { $0.key.hasPrefix("them") }
      if theirs.count == 1 { meeting.names["them"] = theirs.first?.value }
      coach(for: meeting).settingsChanged()
      compareVoices(in: meeting)
      offerUndo("Transcript written again") { (meeting.transcript, meeting.names) = (transcript, names) }
    } catch { meeting.problem = "The transcript stays as it was: \(error.localizedDescription)" }
  }

  func delete(_ meeting: Meeting) {
    guard !isRecording(meeting) else { return }
    player.pause()
    coaches.removeValue(forKey: meeting.id)?.reset()
    Spotlight.remove(meeting.id)
    do {
      let place = try library.delete(meeting)
      let (open, several) = (tabs.tab(of: meeting) != nil, tabs.several)
      tabs.forget(meeting, next: library.meetings.first)
      guard let place else { return }
      offerUndo("Moved to Trash") { [weak self] in
        self?.restore(meeting, from: place)
        if open { self?.tabs.open(.meeting(meeting), apart: several) }
      }
    } catch { notice = "Couldn't delete it: \(error.localizedDescription)" }
  }

  func undo() {
    let last = undoable
    undoable = nil
    last?.undo()
  }

  private func offerUndo(_ text: String, _ undo: @escaping () -> Void) {
    let id = UUID()
    undoable = (id, text, undo)
    Task {
      try? await Task.sleep(for: .seconds(10))
      if undoable?.id == id { undoable = nil }
    }
  }

  private func restore(_ meeting: Meeting, from place: URL) {
    do {
      try library.restore(meeting, from: place)
      if settings.inSpotlight { Spotlight.add([meeting]) }
    } catch { notice = "Couldn't put it back; it is still in the Trash. \(error.localizedDescription)" }
  }

  func importFromCue() {
    do {
      let count = try library.importFromCue()
      if tabs.current.isBlank, !tabs.several, let latest = library.meetings.first { open(latest) }
      notice = count == 0 ? "Everything in Cue is already here." : "Imported \(count) meetings from Cue."
    } catch {
      notice = error.localizedDescription
    }
  }

  // MARK: The Mac

  /// From Spotlight or a notification.
  func open(_ id: String) {
    guard let meeting = library.meetings.first(where: { $0.id == id }) else { return }
    open(meeting)
    openMain?()
  }

  /// A note for a meeting in the calendar, to prepare in and record into.
  func open(_ event: Event) {
    let meeting = library.meetings.first { $0.event == event } ?? library.add(title: event.title, at: event.start)
    meeting.event = event
    open(meeting.id)
  }

  func useCalendar(_ on: Bool) async {
    do { settings.usesCalendar = on ? try await calendar.ask() : false } catch {
      notice = "Couldn't open the calendar: \(error.localizedDescription)"
    }
    if on, !settings.usesCalendar { notice = "Allow Cue in System Settings → Privacy & Security → Calendars." }
    lookAhead()
  }

  func notify(_ on: Bool) async {
    do { settings.notifies = on ? try await notifier.ask() : false } catch {
      notice = "Couldn't turn on notifications: \(error.localizedDescription)"
    }
    if on, !settings.notifies { notice = "Allow Cue in System Settings → Notifications." }
  }

  func showInSpotlight(_ on: Bool) {
    settings.inSpotlight = on
    if on { Spotlight.add(library.meetings) } else { Spotlight.removeAll() }
  }

  func watchCalendar() {
    Task {
      while true {
        lookAhead()
        try? await Task.sleep(for: .seconds(60))
      }
    }
  }

  private func lookAhead() {
    let new = settings.usesCalendar ? Event.next(in: calendar.today(), at: .now) : nil
    if next != new { next = new }
  }

  // MARK: Updates

  func watchUpdates() {
    guard Updates.released else { return }
    Task {
      try? await Task.sleep(for: .seconds(30))
      while true {
        if settings.updates { await updates.check() }
        try? await Task.sleep(for: .seconds(6 * 3600))
      }
    }
  }

  /// Why Cue can't restart right now.
  var updateWaits: String? {
    if recorder.state != .idle { return "Cue can restart once the recording stops." }
    if coaches.values.contains(where: \.answering) { return "Cue can restart once the coach has answered." }
    if library.meetings.contains(where: \.summarizing) { return "Cue can restart once the summary is written." }
    return nil
  }

  // MARK: Calls

  func watchCalls() {
    Task {
      while true {
        if settings.offersCalls {
          // Asking the audio system can take a moment.
          let apps = await Task.detached { CallApps.onMicrophone() }.value
          detector.update(apps, recording: recorder.state != .idle, at: .now)
          showCalls()
        } else {
          dismissCall()
        }
        try? await Task.sleep(for: .seconds(2))
      }
    }
  }

  func dismissCall() {
    detector.dismiss()
    showCalls()
  }

  private func showCalls() {
    if callOffer != detector.offer { callOffer = detector.offer }
    if callEnded != detector.ended { callEnded = detector.ended }
  }
}
