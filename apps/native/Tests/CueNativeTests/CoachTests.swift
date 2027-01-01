import Foundation
import Testing

@testable import CueNative

/// Answers with what it is given and keeps what it was asked.
private actor Script: Assistant {
  private(set) var asked: [String] = []
  private var replies: [[AssistantEvent]]
  var remembers: Bool { !asked.isEmpty }
  init(_ replies: [[AssistantEvent]]) { self.replies = replies }

  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent> {
    asked.append(text)
    let reply = replies.isEmpty ? [.done] : replies.removeFirst()
    return AsyncStream { out in
      reply.forEach { out.yield($0) }
      out.finish()
    }
  }
  func interrupt() {}
  func warmUp() {}
  func stop() { asked = [] }
}

@MainActor private func meeting(_ said: [(Side, String)]) -> Meeting {
  let meeting = Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).add(title: "Plan")
  meeting.transcript = Transcript(lines: said.enumerated().map { Line(side: $1.0, start: Double($0) * 40, end: Double($0) * 40 + 30, text: $1.1) })
  return meeting
}

private let nudge = #"{"tag":"pushback","headline":"Answer the price","verb":"Say","line":"السعر ثابت لسنة."}"#

@Test func theBlocksAreHiddenWhileTheyArriveAndReadWhenTheyAreThere() {
  let written =
    "They want a price.\n\n```move\n{\"headline\":\"h\",\"verb\":\"Ask\",\"line\":\"متى؟\",\"at\":\"1:28\"}\n```\n```next\nDraft the price email\n```"
  let answer = Answer(written)
  #expect(answer.text == "They want a price.")
  #expect(answer.move?.line == "متى؟" && answer.move?.verb == .ask && answer.move?.at == "1:28")
  #expect(answer.next == "Draft the price email")
  let arriving = Answer(String(written.dropLast(8)))
  #expect(arriving.text == "They want a price." && arriving.move == answer.move && arriving.next == nil)
  // Code of any other kind is part of the answer.
  #expect(Answer("Run ```ls```").text == "Run ```ls```")
}

@Test func timesPointBackIntoTheTranscript() {
  #expect(Line.seconds("1:28") == 88)
  #expect(Line.seconds("1:02:03") == 3_723)
  #expect(Line.seconds("later") == nil)
}

@Test func talkTimeCountsStretchesAndQuestions() throws {
  func line(_ side: Side, _ start: Double, _ end: Double, _ text: String) -> Line { Line(side: side, start: start, end: end, text: text) }
  let lines = [line(.me, 0, 30, "متى نبدأ؟"), line(.me, 30, 60, "Ok?"), line(.them, 60, 120, "Soon"), line(.me, 120, 150, "Fine")]
  let talk = try #require(Talk(lines) { _ in "Khaled" })
  #expect(talk.shares == [.init(name: "You", seconds: 90), .init(name: "Khaled", seconds: 60)])
  #expect(talk.longest == 60 && talk.questions == 2)
  #expect(try #require(Talk(lines, last: 90) { _ in "Khaled" }).shares == [.init(name: "You", seconds: 30), .init(name: "Khaled", seconds: 60)])
  #expect(Talk([lines[0]]) { _ in "Khaled" } == nil)
}

@Test @MainActor func eachQuestionBringsOnlyWhatIsNew() async throws {
  let meeting = meeting([(.them, "How much?")])
  let script = Script([[.text("Fifty."), .done], [.text("Soon."), .done], [.failed("gone")], [.text("Back."), .done]])
  let coach = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in script }, toolbox: { nil }))
  await coach.ask("One")
  meeting.transcript.apply(.final("And when?", speaker: nil), from: .them, at: 100)
  await coach.ask("Two")
  let asked = await script.asked
  #expect(asked[0].contains("How much?"))
  #expect(asked[1].contains("And when?") && !asked[1].contains("How much?"))
  // After a failure it is told everything again, with the chat so far.
  await coach.ask("Three")
  #expect(meeting.chat.last?.kind == .error && meeting.chat.last?.retry == "Three")
  await coach.ask("Four")
  let again = try #require(await script.asked.first)
  #expect(again.contains("How much?") && again.contains("And when?") && again.contains("Coach: Fifty."))
}

@Test @MainActor func whatIsAddedGoesWithTheQuestionAndWithAnotherTry() async throws {
  let meeting = meeting([(.them, "How much?")])
  let other = Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).add(title: "Kickoff")
  other.summary = "The price was fifty."
  let script = Script([[.failed("gone")], [.text("Fifty."), .done], [.text("Yes."), .done]])
  let coach = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in script }, toolbox: { nil }))
  await coach.ask("What did we say?", with: [.meeting(other)])
  #expect(meeting.chat.first?.text == "What did we say?" && meeting.chat.first?.attached == ["Kickoff"])
  // The failure ended that chat, so what follows was all asked again.
  await coach.retry("What did we say?")
  await coach.ask("Sure?")
  let asked = await script.asked
  try #require(asked.count == 2)
  #expect(asked[0].contains("The price was fifty.") && asked[0].hasSuffix("What did we say?"))
  #expect(asked[1].hasSuffix("Sure?") && !asked[1].contains("The price was fifty."))
}

@Test @MainActor func itSpeaksUpAtMostOnceAMinuteAndNeverWhenQuiet() async throws {
  let meeting = meeting([(.them, "It is too expensive")])
  let line = meeting.transcript.lines[0]
  let watcher = Script([[.text("NOTHING"), .done]])
  let silent = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in watcher }, toolbox: { nil }))
  #expect(await silent.heard(line) == nil)
  #expect(await watcher.asked.count == 1)

  let coach = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in Script([[.text(nudge), .done]]) }, toolbox: { nil }))
  meeting.quiet = true
  #expect(await coach.heard(line) == nil)
  meeting.quiet = false
  #expect(await coach.heard(line)?.move?.line == "السعر ثابت لسنة.")
  #expect(await coach.heard(line) == nil)
}

@Test @MainActor func aQuestionRightAfterALookIsNotMissed() async throws {
  let meeting = meeting([(.them, "Hello")])
  let watcher = Script([[.text("NOTHING"), .done], [.text(nudge), .done]])
  var live = true
  let coach = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in watcher }, toolbox: { nil }, live: { live }, pace: 0.3))
  #expect(await coach.heard(meeting.transcript.lines[0]) == nil)
  meeting.transcript.apply(.final("How much is it?", speaker: nil), from: .them, at: 100)
  #expect(await coach.heard(meeting.transcript.lines[1]) != nil)
  #expect(await watcher.asked.last?.contains("How much is it?") == true)

  let late = Coach(
    for: meeting,
    setup: CoachSetup(make: { _, _, _ in Script([[.text("NOTHING"), .done], [.text(nudge), .done]]) }, toolbox: { nil }, live: { live }, pace: 0.3))
  _ = await late.heard(meeting.transcript.lines[0])
  live = false
  #expect(await late.heard(meeting.transcript.lines[1]) == nil)
}

@Test @MainActor func theCoachsChangesCanBeUndone() async throws {
  let app = AppModel(library: Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)))
  let meeting = app.library.add(title: "Plan")
  meeting.notes = "Mine"
  meeting.transcript = Transcript(lines: [Line(side: .them, speaker: 1, start: 0, text: "Hi")])
  _ = try await app.use(tool: "add_to_notes", in: meeting.id, ["text": "Theirs"])
  #expect(meeting.notes == "Mine\n\nTheirs")
  _ = try await app.use(tool: "name_speaker", in: meeting.id, ["speaker": "Speaker 1", "name": "Khaled"])
  app.coach(for: meeting).undo(try #require(meeting.chat.first))
  #expect(meeting.notes == "Mine")
  #expect(meeting.name(of: meeting.transcript.lines[0]) == "Khaled")
  await #expect(throws: CueError.self) { try await app.use(tool: "stop_recording", in: meeting.id, [:]) }
}

@Test func toolsOnlyReadUntilChangesAreAllowed() {
  func box(_ allows: Bool) -> Toolbox {
    Toolbox(
      servers: [.init(name: "crm", url: "http://x", header: nil, allowsChanges: allows)],
      connectors: [Connector(id: "1", name: "Gmail (work)", url: "u", allowsChanges: allows)])
  }
  let gmail = "claude_ai_Gmail__work_"
  #expect(box(false).refusal(server: "crm", tool: "search_people", readOnly: nil) == nil)
  #expect(box(false).refusal(server: "crm", tool: "log_fact", readOnly: nil) != nil)
  #expect(box(true).refusal(server: "crm", tool: "log_fact", readOnly: nil) == nil)
  // What the server says wins over the name.
  #expect(box(false).refusal(server: "crm", tool: "brief", readOnly: true) == nil)
  #expect(box(false).refusal(server: "crm", tool: "get_and_delete", readOnly: false) != nil)
  #expect(box(true).refusal(server: gmail, tool: "create_draft", readOnly: false) == nil)
  for tool in ["send_message", "reply", "forward", "trash_message"] { #expect(box(true).refusal(server: gmail, tool: tool, readOnly: false) != nil) }
  #expect(box(false).refusal(server: gmail, tool: "create_draft", readOnly: false) != nil)
  #expect(box(true).refusal(server: "other", tool: "search", readOnly: true) != nil)
}

@Test func secretsStayOffTheCommandLine() async throws {
  let box = Toolbox(servers: [.init(name: "crm", url: "http://127.0.0.1:1/mcp", header: ("Authorization", "Bearer hush"), allowsChanges: false)])
  let config = try Claude.config(box)
  #expect(config.contains("${CUE_TOOL_CRM}") && !config.contains("hush"))
  #expect(box.environment == ["CUE_TOOL_CRM": "Bearer hush"])
}

@Test func aCallIsOfferedOnceAndItsEndIsNoticed() {
  var detector = CallDetector()
  let start = Date.now
  func see(_ apps: Set<String>, _ seconds: Double, recording: Bool = false) { detector.update(apps, recording: recording, at: start + seconds) }
  see(["zoom"], 0)
  #expect(detector.offer == nil)
  see(["zoom"], 5)
  #expect(detector.offer == "zoom")
  detector.dismiss()
  see(["zoom"], 10)
  #expect(detector.offer == nil)
  // Another call later is a new question.
  see([], 30)
  see(["zoom"], 40)
  see(["zoom"], 45)
  #expect(detector.offer == "zoom")
  see(["zoom"], 46, recording: true)
  see([], 50, recording: true)
  #expect(!detector.ended)
  see([], 60, recording: true)
  #expect(detector.ended)
}

@Test @MainActor func theFirstCuesCoachSettingsAreTakenOnce() throws {
  let name = "cue-test-\(UUID().uuidString)"
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let file = FileManager.default.temporaryDirectory.appending(path: "\(name).json")
  defer { try? FileManager.default.removeItem(at: file) }
  try
    #"{"provider":"codex","model":"opus","nudges":false,"mcp_servers":[{"name":"crm","url":"http://x/mcp","auth":{"kind":"bearer"},"allow_changes":true}],"claude_connectors":[{"id":"1","name":"Gmail","url":"u"}]}"#
    .write(to: file, atomically: true, encoding: .utf8)
  let settings = Settings(store: store)
  settings.adoptFromCue(file)
  #expect(settings.assistant == .codex && settings.models["claude"] == "opus" && !settings.nudges)
  #expect(settings.servers == [ToolServer(name: "crm", url: "http://x/mcp", auth: .token, allowsChanges: true)])
  #expect(settings.connectors.map(\.name) == ["Gmail"])
  settings.servers = []
  settings.adoptFromCue(file)
  #expect(settings.servers.isEmpty)
  #expect(Settings(store: store).connectors.map(\.name) == ["Gmail"])
}

@Test @MainActor func newSettingsWaitForTheAnswerBeingWritten() async throws {
  let meeting = meeting([(.them, "How much?")])
  let (events, out) = AsyncStream.makeStream(of: AssistantEvent.self)
  var made = 0
  let coach = Coach(
    for: meeting,
    setup: CoachSetup(
      make: { _, _, _ in
        made += 1
        return Slow(events)
      }, toolbox: { nil }))
  let asking = Task { await coach.ask("One") }
  while !coach.answering { await Task.yield() }
  coach.settingsChanged()
  out.yield(.text("Fifty."))
  out.yield(.done)
  out.finish()
  await asking.value
  #expect(meeting.chat.last?.text == "Fifty.")
  await coach.ask("Two")
  #expect(made == 2)
}

private actor Slow: Assistant {
  let events: AsyncStream<AssistantEvent>
  let remembers = true
  init(_ events: AsyncStream<AssistantEvent>) { self.events = events }
  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent> { events }
  func interrupt() {}
  func stop() {}
}

/// Writes until it is interrupted.
private actor Endless: Assistant {
  private(set) var asked = 0
  private var out: AsyncStream<AssistantEvent>.Continuation?
  let remembers = true
  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent> {
    asked += 1
    return AsyncStream {
      out = $0
      $0.yield(.text("Well"))
    }
  }
  func interrupt() {
    out?.yield(.done)
    out?.finish()
  }
  func stop() {}
}

@Test @MainActor func aNewQuestionReplacesTheAnswerBeingWritten() async throws {
  let meeting = meeting([(.them, "How much?")])
  let endless = Endless()
  let coach = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in endless }, toolbox: { nil }))
  let first = Task { await coach.ask("One") }
  while meeting.chat.last?.kind != .answer { await Task.yield() }
  await coach.ask("Two")
  while meeting.chat.count < 4 { await Task.yield() }
  coach.interrupt()
  await first.value
  #expect(meeting.chat.map(\.text) == ["One", "Well", "Two", "Well"])
}

@Test @MainActor func aChangeWaitsForTheUsersAnswer() async throws {
  var toolbox: Toolbox?
  let coach = Coach(
    for: meeting([]),
    setup: CoachSetup(
      make: {
        toolbox = $2
        return Script([])
      }, toolbox: { Toolbox() }))
  await coach.ask("One")
  let approve = try #require(toolbox?.approve)
  for yes in [true, false] {
    let reply = Task { await approve("Create event", "Title: Kickoff") }
    while coach.approvals.isEmpty { await Task.yield() }
    #expect(coach.approvals[0].detail == "Title: Kickoff")
    coach.answer(coach.approvals[0], yes: yes)
    #expect(await reply.value == yes)
  }
  // Stopping is a no.
  let reply = Task { await approve("Create event", "") }
  while coach.approvals.isEmpty { await Task.yield() }
  coach.interrupt()
  #expect(await reply.value == false)
  #expect(coach.approvals.isEmpty)
}

@Test func lookingUnaskedNeverChangesAnything() {
  let box = Toolbox(
    servers: [
      .init(name: "crm", url: "http://x", header: nil, allowsChanges: true),
      .init(name: Toolbox.ownServer, url: "http://y", header: nil, allowsChanges: true),
    ], connectors: [Connector(id: "1", name: "Gmail", url: "u", allowsChanges: true)], approve: { _, _ in true })
  let reading = box.readingOnly
  #expect(reading.approve == nil)
  for (server, change, look) in [
    ("crm", "log_fact", "search"), (Toolbox.ownServer, "stop_recording", "search_meetings"), ("claude_ai_Gmail", "create_draft", "search_threads"),
  ] {
    #expect(box.refusal(server: server, tool: change, readOnly: nil) == nil)
    #expect(reading.refusal(server: server, tool: change, readOnly: nil) != nil)
    #expect(reading.refusal(server: server, tool: look, readOnly: nil) == nil)
  }
  // Even a yes doesn't send mail.
  #expect(!box.mayAsk(server: "claude_ai_Gmail", tool: "send_message") && box.mayAsk(server: "claude_ai_Gmail", tool: "create_draft"))
}

@Test @MainActor func whatItRemembersReachesTheNextMeeting() async throws {
  let name = UUID().uuidString
  let store = try #require(UserDefaults(suiteName: name))
  defer { store.removePersistentDomain(forName: name) }
  let app = AppModel(
    library: Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)), settings: Settings(store: store))
  let meeting = app.library.add(title: "Plan")
  _ = try await app.use(tool: "remember", in: meeting.id, ["fact": "Khaled runs finance"])
  _ = try await app.use(tool: "remember", in: meeting.id, ["fact": "Prefers short answers"])
  #expect(Settings(store: store).memory == "Khaled runs finance\nPrefers short answers")
  app.coach(for: meeting).undo(try #require(meeting.chat.first))
  #expect(app.settings.memory == "Prefers short answers")
  await #expect(throws: CueError.self) { try await app.use(tool: "forget", in: meeting.id, ["fact": "Prefers"]) }
}

@Test @MainActor func aQuestionCanBeAskedAgainWithoutWhatCameAfterIt() async throws {
  let meeting = meeting([(.them, "How much?")])
  let script = Script([
    [.text("Fifty."), .done], [.thinking("Is it "), .thinking("soon?"), .text("Soon."), .done], [.text("In May."), .done],
  ])
  let coach = Coach(for: meeting, setup: CoachSetup(make: { _, _, _ in script }, toolbox: { nil }))
  await coach.ask("One")
  await coach.ask("Two")
  let thought = try #require(meeting.chat.last?.thought)
  #expect(thought.text == "Is it soon?" && thought.seconds != nil)
  await coach.again()
  #expect(meeting.chat.map(\.text) == ["One", "Fifty.", "Two", "In May."])
  coach.rewind(to: meeting.chat[2])
  #expect(meeting.chat.map(\.text) == ["One", "Fifty."])
}

@Test func aWebSearchLeavesItsSources() throws {
  var step = Step(id: "1", tool: "WebSearch", input: ["query": "yearly discounts"])
  #expect(step.input == "Query: yearly discounts" && step.state == .running)
  step.finish("Web search results\n\nLinks: [{\"title\":\"Discounts\",\"url\":\"https://example.com/a\"}]\n\nMost give ten percent.", failed: false)
  let page = try #require(URL(string: "https://example.com/a"))
  #expect(step.state == .done && step.sources == [Source(title: "Discounts", url: page)])
}

@Test func stepsSavedBeforeTheyHadDetailsStillOpen() throws {
  let step = try JSONDecoder().decode(Step.self, from: Data(#"{"id":"1","title":"Read plan.md","state":"done"}"#.utf8))
  #expect(step.title == "Read plan.md" && step.state == .done && step.output == nil)
}
