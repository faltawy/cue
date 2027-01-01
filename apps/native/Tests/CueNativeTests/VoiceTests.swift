import AVFAudio
import Foundation
import Testing

@testable import CueNative

private let khaled = VoicePrint([1, 0, 0])
private let sara = VoicePrint([0, 1, 0])

/// Hears Khaled in every recording of one meeting, and Sara in the others.
@MainActor private func app() throws -> (app: AppModel, first: Meeting, next: Meeting) {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  let library = Library(root: folder.appending(path: "Meetings"))
  let (first, next, other) = (library.add(title: "First"), library.add(title: "Next"), library.add(title: "Other"))
  for meeting in [first, next, other] {
    meeting.audio = ["them.m4a"]
    meeting.transcript = Transcript(lines: [Line(side: .them, speaker: 1, start: 0, end: 20, text: "Hello")])
  }
  let hers = other.folder.lastPathComponent
  let store = try #require(UserDefaults(suiteName: UUID().uuidString))
  let hearing = Hearing(voice: { _, recording in recording.path.contains(hers) ? sara : khaled })
  let app = AppModel(library: library, settings: Settings(store: store), hearing: hearing)
  app.settings.knowsVoices = true
  app.name("them-1", "Sara", in: other)
  return (app, first, next)
}

@MainActor @Test func aNamedVoiceIsSuggestedInTheNextCall() async throws {
  let (app, first, next) = try app()
  app.name("them-1", "Khaled", in: first)
  app.compareVoices(in: next)
  await app.voices.settle()
  #expect(app.voices.suggestion(for: "them-1", in: next) == "Khaled")
  #expect(next.names.isEmpty)

  let again = AppModel(library: Library(root: app.library.root), settings: app.settings)
  #expect(again.voices.people == ["Khaled", "Sara"])

  next.declined = ["them-1": "Khaled"]
  #expect(app.voices.suggestion(for: "them-1", in: next) == nil)
  next.save()
  #expect(Library(root: app.library.root).meetings.first { $0.id == next.id }?.declined == ["them-1": "Khaled"])
}

@MainActor @Test func aWrongNameIsForgottenWithTheVoice() async throws {
  let (app, first, next) = try app()
  app.name("them-1", "Omar", in: first)
  app.name("them-1", "Khaled", in: first)
  await app.voices.settle()
  #expect(app.voices.people == ["Khaled", "Sara"])
  app.compareVoices(in: next)
  app.name("them-1", nil, in: first)
  await app.voices.settle()
  #expect(next.resembles == ["them-1": "Khaled"])
  #expect(app.voices.people == ["Sara"])
  #expect(app.voices.suggestion(for: "them-1", in: next) == nil)
}

@MainActor @Test func turningItOffForgetsEveryoneAlsoWhoIsBeingLearned() async throws {
  let (app, first, _) = try app()
  await app.voices.settle()
  let file = app.library.root.deletingLastPathComponent().appending(path: "voices.json")
  #expect(FileManager.default.fileExists(atPath: file.path))
  app.name("them-1", "Khaled", in: first)
  await app.knowVoices(false)
  await app.voices.settle()
  #expect(app.voices.people.isEmpty)
  #expect(!FileManager.default.fileExists(atPath: file.path))
}

@MainActor @Test func aVoiceIsReadWhereNobodyElseSpeaks() {
  let lines = [
    Line(side: .them, speaker: 1, start: 0, end: 6, text: "long enough"), Line(side: .them, speaker: 2, start: 6, end: 30, text: "someone else"),
    Line(side: .them, speaker: 1, start: 30, end: 31, text: "yes"), Line(side: .them, speaker: 1, start: 40, end: 70, text: "very long"),
  ]
  #expect(Voices.pieces(of: "them-1", in: lines) == [0..<5, 40..<50])
}

@Test func severalPeopleAreNotOneVoice() throws {
  let close = VoicePrint([1, 0.3, 0])
  #expect(VoicePrint.agreed([khaled, close, sara]) == nil)
  let most = try #require(VoicePrint.agreed([khaled, close, khaled, sara]))
  #expect(most.likeness(to: khaled) > 0.9)
}

@Test func pausesAreNotAPartOfAVoice() {
  let word = (0..<16_000).map { sin(Float($0) / 10) / 4 }
  let pause = [Float](repeating: 0.0001, count: 32_000)
  #expect(VoicePrint.spoken(word + pause + word).count == 32_000)
}

@Test func aRecordingCanBeReadWhileItGoesOn() throws {
  let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
  let recording = try Recording(at: url) { 0 }
  defer { Recording.remove(url) }
  let second = try #require(AVAudioPCMBuffer(int16Data: Data(repeating: 1, count: 32_000)))
  for _ in 0..<5 { try recording.write(second) }
  #expect(try AVAudioFile(forReading: Recording.readable(url)).length > 4 * 16_000)
}
