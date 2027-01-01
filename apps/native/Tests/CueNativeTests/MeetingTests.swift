import AVFAudio
import Foundation
import Testing

@testable import CueNative

@Test func editorNotesBecomeMarkdown() {
  let json = """
    {"type":"doc","content":[
      {"type":"heading","attrs":{"level":2},"content":[{"type":"text","text":"Price"}]},
      {"type":"bulletList","content":[
        {"type":"listItem","content":[
          {"type":"paragraph","content":[{"type":"text","marks":[{"type":"bold"}],"text":"Khaled: "},{"type":"text","text":"asks"}]},
          {"type":"bulletList","content":[{"type":"listItem","content":[{"type":"paragraph","content":[{"type":"text","text":"twice"}]}]}]}]},
        {"type":"listItem","content":[{"type":"paragraph","content":[{"type":"text","text":"done"}]}]}]}]}
    """
  #expect(ProseMirror.markdown(json) == "## Price\n\n- **Khaled:** asks\n  - twice\n- done")
}

@Test func peopleTalkingAtOnceKeepWholeSentences() {
  func word(_ id: String, _ text: String, _ start: Double, _ channel: Int) -> CueImport.Word {
    .init(id: id, text: text, start_ms: start, end_ms: start + 200, channel: channel)
  }
  let lines = CueImport.lines(
    [word("a", "How", 0, 1), word("b", " yes", 100, 0), word("c", " much?", 300, 1), word("d", " Fifty.", 600, 1), word("e", " Later.", 9000, 1)],
    speakers: ["a": 1, "c": 1, "d": 2, "e": 2], offset: 10)
  #expect(lines.map(\.text) == ["How much?", "yes", "Fifty.", "Later."])
  #expect(lines.map(\.speaker) == [1, nil, 2, 2])
  #expect(lines.last?.start == 19)
}

@Test func theTitleIsTakenOffTheSummary() {
  #expect(Meeting.split("Title: خطة الإطلاق\n\n# Plan\n- one") == ("خطة الإطلاق", "# Plan\n- one"))
  #expect(Meeting.split("# Plan") == (nil, "# Plan"))
}

@Test @MainActor func aMeetingComesBackAsItWasSaved() throws {
  let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let meeting = Library(root: root).add(title: "Plan")
  meeting.notes = "ملاحظة"
  meeting.names = ["them-1": "Khaled"]
  meeting.transcript.apply(.final("Hi", speaker: 1), from: .them, at: 3)
  meeting.chat = [Message(kind: .question, text: "Why?")]
  meeting.save()
  let again = try #require(Library(root: root).meetings.first)
  #expect(again.title == "Plan" && again.notes == "ملاحظة" && again.chat == meeting.chat)
  #expect(again.text(of: again.transcript.lines) == "[0:03] Khaled: Hi")
}

@Test func aGapInTheSoundStaysAGapInTheFile() async throws {
  let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
  defer { try? FileManager.default.removeItem(at: url) }
  nonisolated(unsafe) var now = 1.0
  let second = AVAudioPCMBuffer(pcmFormat: Speech16k.format, frameCapacity: 16_000)!
  second.frameLength = 16_000
  do {
    let recording = try Recording(at: url) { now }
    try recording.write(second)
    now = 6
    try recording.write(second)
  }
  #expect(try await Recording.finish(url))
  let length = try AVAudioFile(forReading: url)
  #expect(abs(Double(length.length) / length.processingFormat.sampleRate - 6) < 0.1)
}

@Test func theMeetingUnderWayWinsOverALongBlockAroundIt() {
  let now = Date.now
  func event(_ title: String, _ from: Double, _ to: Double) -> Event { Event(title: title, start: now + from * 60, end: now + to * 60) }
  let day = [event("Focus", -120, 180), event("Standup", -5, 10), event("Review", 45, 60), event("Lunch", 90, 120)]
  #expect(Event.current(in: day, at: now)?.title == "Standup")
  #expect(Event.next(in: day, at: now)?.title == "Review")
  // Joining a few minutes early.
  #expect(Event.current(in: day, at: now + 37 * 60)?.title == "Review")
  #expect(Event.current(in: [day[2]], at: now) == nil)
}

@Test @MainActor func aMeetingTellsItsFirstPoints() {
  let meeting = Library(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)).add(title: "Plan")
  meeting.notes = "# Plan\nAsk about the contract.\n\nالميزانية ٢٠ ألف."
  #expect(meeting.gist == ["Ask about the contract.", "الميزانية ٢٠ ألف."])
  meeting.summary = "Intro.\n\n# Price\n- They want the **yearly** price.\n  - For 50 people.\n- متى نبدأ؟\n- Three\n- Four"
  #expect(meeting.gist == ["They want the yearly price.", "متى نبدأ؟", "Three"])
}

@Test func markdownKeepsTablesBoxesAndAddresses() {
  let blocks = MarkdownBlock.parse("- [x] Call\n- See https://example.com/a\n\n| Plan | Seats |\n|---|---|\n| Basic | |\n| Growth | 12 |\n\n> Later")
  #expect(blocks.map(\.kind).prefix(2) == [.item(.box(checked: true), depth: 1), .item(.bullet, depth: 1)])
  #expect(blocks[0].plain == "Call")
  #expect(blocks[1].text.runs.compactMap(\.link).map(\.absoluteString) == ["https://example.com/a"])
  guard case .table(let rows) = blocks[2].kind else {
    Issue.record("the table is gone")
    return
  }
  #expect(rows.map { $0.map { String($0.characters) } } == [["Plan", "Seats"], ["Basic", ""], ["Growth", "12"]])
  #expect(blocks[3].kind == .quote && blocks[3].plain == "Later")
}
