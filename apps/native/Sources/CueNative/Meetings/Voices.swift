import Foundation
import Observation

/// The voices of people the user named, to suggest the same name when they are in another call.
@MainActor @Observable
final class Voices {
  /// How one person sounded in one meeting.
  struct Sample: Codable, Equatable {
    let name: String
    let meeting: String
    let voice: String
    let print: VoicePrint
  }

  typealias Reader = @Sendable (_ pieces: [Range<TimeInterval>], _ recording: URL) async throws -> VoicePrint?

  private(set) var samples: [Sample] {
    didSet {
      // Someone new to compare with.
      compared = [:]
      save()
    }
  }
  /// One after the other, in the order they were asked for.
  @ObservationIgnored private var work: Task<Void, Never>?
  /// Changes when everyone is forgotten, so that nothing asked for before is learned after.
  @ObservationIgnored private var round = 0
  /// How much of a voice there was when it was last compared, so that a call isn't read again on every line.
  @ObservationIgnored private var compared: [String: TimeInterval] = [:]
  @ObservationIgnored private let file: URL
  @ObservationIgnored private let read: Reader

  /// A voice sounds a little different in every call, and so many calls are enough to know it.
  private static let most = 5

  init(file: URL, read: @escaping Reader) {
    (self.file, self.read) = (file, read)
    guard let data = try? Data(contentsOf: file) else {
      samples = []
      return
    }
    do { samples = try JSONDecoder().decode([Sample].self, from: data) } catch {
      Log.error("the known voices can't be read", error)
      samples = []
    }
  }

  var people: [String] { Set(samples.map(\.name)).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }

  func forget(_ name: String) { samples.removeAll { $0.name == name } }
  func forgetAll() {
    round += 1
    samples = []
  }

  /// Who a voice without a name sounds like.
  func suggestion(for voice: String, in meeting: Meeting) -> String? {
    guard meeting.names[voice] == nil, let name = meeting.resembles[voice], meeting.declined?[voice] != name else { return nil }
    return samples.contains { $0.name == name } ? name : nil
  }

  /// Learns how the person sounds whose name this voice has, or forgets it when the name was taken away.
  func learn(_ voice: String, in meeting: Meeting) { queue { await $0.learnNow(voice, in: meeting) } }

  /// Looks for a name for the voices that have none.
  func compare(_ meeting: Meeting) { queue { await $0.compareNow(meeting) } }

  /// Done with everything asked for so far.
  func settle() async { await work?.value }

  private func queue(_ next: @escaping @MainActor (Voices) async -> Void) {
    work = Task { [work, round, weak self] in
      await work?.value
      if let self, self.round == round { await next(self) }
    }
  }

  private func learnNow(_ voice: String, in meeting: Meeting) async {
    let (name, round) = (meeting.names[voice], round)
    let print = name == nil ? nil : await hear(voice, in: meeting)
    guard meeting.names[voice] == name, self.round == round else { return }
    let old = samples.first { $0.meeting == meeting.id && $0.voice == voice }
    guard let name, let print else {
      // A name that stays keeps what was learned with it, even if the recording is gone.
      if let old, old.name != name { samples.removeAll { $0 == old } }
      return
    }
    let others = samples.filter { $0 != old }
    let surplus = others.filter { $0.name == name }.dropLast(Self.most - 1)
    samples = others.filter { !surplus.contains($0) } + [Sample(name: name, meeting: meeting.id, voice: voice, print: print)]
  }

  private func compareNow(_ meeting: Meeting) async {
    let round = round
    for voice in Set(meeting.transcript.lines.filter { $0.side == .them }.map(\.voice)) where meeting.names[voice] == nil && !samples.isEmpty {
      let key = "\(meeting.id) \(voice)"
      let length = Self.pieces(of: voice, in: meeting.transcript.lines).reduce(0) { $0 + $1.upperBound - $1.lowerBound }
      guard meeting.resembles[voice] == nil, length >= (compared[key] ?? 0) + 5 else { continue }
      compared[key] = length
      let print = await hear(voice, in: meeting)
      guard self.round == round else { return }
      meeting.resembles[voice] = print.flatMap(closest)
    }
  }

  private func closest(to print: VoicePrint) -> String? {
    let all = Dictionary(grouping: samples, by: \.name).map { (name: $0, likeness: VoicePrint(middleOf: $1.map(\.print)).likeness(to: print)) }
    return all.max { $0.likeness < $1.likeness }.flatMap { $0.likeness >= VoicePrint.alike ? $0.name : nil }
  }

  private func hear(_ voice: String, in meeting: Meeting) async -> VoicePrint? {
    guard let recording = meeting.recording(of: .them) else { return nil }
    let pieces = Self.pieces(of: voice, in: meeting.transcript.lines)
    guard !pieces.isEmpty else { return nil }
    do { return try await read(pieces, recording) } catch {
      Log.error("a voice couldn't be read", error)
      return nil
    }
  }

  /// The longest stretches in which this voice speaks. A line ends when its words are in, about a second after they were said,
  /// and by then someone else may be speaking.
  static func pieces(of voice: String, in lines: [Line]) -> [Range<TimeInterval>] {
    lines.filter { $0.voice == voice && $0.ending - $0.start >= 3 }.map { $0.start..<min($0.ending - 1, $0.start + 10) }
      .sorted { $0.upperBound - $0.lowerBound > $1.upperBound - $1.lowerBound }.prefix(6).sorted { $0.lowerBound < $1.lowerBound }
  }

  private func save() {
    do {
      if samples.isEmpty {
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
      } else {
        try JSONEncoder().encode(samples).write(to: file, options: .atomic)
      }
    } catch { Log.error("the known voices couldn't be saved", error) }
  }
}

extension AppModel {
  /// Nil takes the name away.
  func name(_ voice: String, _ name: String?, in meeting: Meeting) {
    meeting.names[voice] = name
    if settings.knowsVoices { voices.learn(voice, in: meeting) }
  }

  func compareVoices(in meeting: Meeting) {
    if settings.knowsVoices { voices.compare(meeting) }
  }

  /// At the end of a call there is more of everyone to learn from.
  func learnVoices(in meeting: Meeting) {
    guard settings.knowsVoices else { return }
    for voice in meeting.names.keys.sorted() where voice.hasPrefix(Side.them.rawValue) { voices.learn(voice, in: meeting) }
    voices.compare(meeting)
  }

  /// On begins with the people who were named before. Off forgets everyone.
  func knowVoices(_ on: Bool) async {
    guard on else {
      settings.knowsVoices = false
      return voices.forgetAll()
    }
    do { try await VoiceModel.shared.download() } catch {
      notice = "Couldn't download what it needs: \(error.localizedDescription)"
      return
    }
    settings.knowsVoices = true
    for meeting in library.meetings.reversed() { learnVoices(in: meeting) }
  }
}
