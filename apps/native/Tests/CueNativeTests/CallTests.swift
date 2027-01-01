import AVFAudio
import Foundation
import Testing

@testable import CueNative

/// A whole call in a second, without a microphone, a service, an AI or the Keychain.
@MainActor private func app(_ hearing: Hearing? = nil) throws -> AppModel {
  let store = try #require(UserDefaults(suiteName: "cue-tests-\(UUID().uuidString)"))
  let settings = Settings(store: store)
  Keys.made = [settings.speech.rawValue: "made-up"]
  settings.standIn = Demo.assistant
  return AppModel(
    library: Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)), settings: settings,
    hearing: hearing ?? Demo.hearing(wordsPerSecond: 200))
}

@MainActor private func until(_ done: () -> Bool) async throws {
  for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(20)) }
  #expect(done())
}

@Test @MainActor func aCallIsRecordedWrittenDownAndSummedUp() async throws {
  let app = try app()
  #expect(await app.record())
  let meeting = try #require(app.recorder.meeting)
  #expect(app.tabs.held?.id == meeting.id)
  try await until { meeting.transcript.lines.count == Demo.call.count }
  for side in [Side.me, .them] {
    #expect(meeting.transcript.lines.filter { $0.side == side }.map(\.text) == Demo.call.filter { $0.side == side }.map(\.text))
  }
  await app.stop()
  #expect(app.recorder.state == .idle && app.tabs.held == nil && meeting.duration > 0)
  try await until { !meeting.summary.isEmpty && !meeting.summarizing }
  #expect(meeting.title == "Annual plan with Noor Trading" && meeting.summary.hasPrefix("# Price"))
  #expect(app.player.meeting?.id == meeting.id && app.player.duration > 0)

  app.library.saveAll()
  let again = try #require(Library(root: app.library.root).meetings.first)
  #expect(again.transcript.lines == meeting.transcript.lines && again.summary == meeting.summary && again.audio == ["me.m4a", "them.m4a"])
}

@Test @MainActor func aCallThatWasCutOffKeepsItsSound() async throws {
  let app = try app()
  await app.record()
  let meeting = try #require(app.recorder.meeting)
  try await until { meeting.transcript.lines.count == Demo.call.count }
  meeting.save()
  // What is on the disk in the middle of the call is all a crash leaves.
  let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.copyItem(at: app.library.root, to: root)
  await app.stop()

  let next = AppModel(library: Library(root: root), settings: app.settings)
  let found = try #require(next.library.meetings.first)
  next.player.load(found)
  #expect(next.player.duration == 0)
  await next.finishInterrupted()
  #expect(next.player.duration > 0.1 && found.duration > 0.1 && found.problem == nil)
  #expect(try FileManager.default.contentsOfDirectory(atPath: found.folder.path).filter { $0.hasSuffix(".aac") }.isEmpty)
}

@Test @MainActor func stoppingInTheMiddleKeepsTheLastWords() async throws {
  let app = try app(Demo.hearing([(.them, 1, "one two three four five six seven eight")], wordsPerSecond: 20))
  await app.record()
  let meeting = try #require(app.recorder.meeting)
  try await until { meeting.transcript.live.first?.text.hasPrefix("one two three") == true }
  async let first: Void = app.stop()
  async let second: Void = app.stop()
  _ = await (first, second)
  #expect(meeting.transcript.lines.first?.text.hasPrefix("one two three") == true && meeting.transcript.live.isEmpty)
}

private final class Refused: SoundSource {
  func start(_: @escaping SoundHandler) async throws { throw CueError("No microphone found.") }
  func stop() {}
}

@Test @MainActor func aRecordingThatCouldNotStartLeavesTheNoteAsItWas() async throws {
  var hearing = Demo.hearing(wordsPerSecond: 1)
  hearing.microphone = { Refused() }
  let app = try app(hearing)
  let note = app.library.add(title: "Plan")
  app.open(note)
  #expect(await !app.record())
  #expect(note.problem == "No microphone found." && note.isEmpty && app.recorder.state == .idle && app.tabs.held == nil)
  await app.record()
  #expect(app.library.meetings.count == 1)
}

/// macOS is still asking about the microphone.
private final class Asking: SoundSource {
  private(set) var (asked, running) = (false, false)
  private var answer: CheckedContinuation<Void, Never>?
  func start(_: @escaping SoundHandler) async throws {
    await withCheckedContinuation { (answer, asked) = ($0, true) }
    running = true
  }
  func allow() { answer?.resume() }
  func stop() { running = false }
}

@Test @MainActor func stoppingBeforeTheMicrophoneIsAllowedRecordsNothing() async throws {
  let asking = Asking()
  var hearing = Demo.hearing(wordsPerSecond: 200)
  hearing.microphone = { asking }
  let app = try app(hearing)
  let recording = Task { await app.record() }
  try await until { asking.asked }
  await app.stop()
  asking.allow()
  _ = await recording.value
  #expect(app.recorder.state == .idle && !asking.running)
}

@Test @MainActor func recordingIntoAnOlderNotePutsItFirst() async throws {
  let app = try app()
  let note = app.library.add(title: "Prepared last week", at: .now - 7 * 86_400)
  app.library.add(title: "Yesterday", at: .now - 86_400).notes = "Something"
  app.open(note)
  await app.record()
  #expect(app.library.meetings.first?.id == note.id)
  await app.stop()
}

@Test @MainActor func aPastMeetingWithOnlyASummaryIsNotRecordedInto() async throws {
  let app = try app()
  let old = app.library.add(title: "Imported", at: .now - 7 * 86_400)
  old.summary = "What was agreed"
  app.open(old)
  await app.record()
  #expect(app.recorder.meeting != nil && app.recorder.meeting?.id != old.id && old.isEmpty)
  await app.stop()
}

@Test @MainActor func anAnswerThatComesLateDoesNotBringADeletedMeetingBack() async throws {
  let library = Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
  let meeting = library.add(title: "Plan")
  let place = try #require(try library.delete(meeting))
  defer { try? FileManager.default.removeItem(at: meeting.folder) }
  meeting.summary = "Late"
  meeting.save()
  #expect(!FileManager.default.fileExists(atPath: meeting.folder.path))
  try library.restore(meeting, from: place)
  #expect(Library(root: library.root).meetings.first?.summary == "Late")
}

@Test @MainActor func aSummaryWrittenAgainCanBeTakenBack() async throws {
  let app = try app()
  let meeting = app.library.add(title: "Plan")
  (meeting.transcript, meeting.summary) = (Transcript(lines: [Line(side: .me, start: 0, text: "Hi")]), "My own words")
  await app.summarize(meeting)
  #expect(meeting.summary.hasPrefix("# Price"))
  app.undo()
  #expect(meeting.summary == "My own words")
}
