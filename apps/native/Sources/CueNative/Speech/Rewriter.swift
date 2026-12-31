import AVFAudio

/// Writes a recording down again on this Mac, for one that was heard in the wrong language.
enum Rewriter {
  /// The audio of the two sides. Meetings from the old Cue have both in one file, which can't be told apart.
  @MainActor static func sides(of meeting: Meeting) -> [Side: URL]? {
    let files = [Side.me, .them].filter { meeting.audio.contains("\($0.rawValue).m4a") }
    guard !files.isEmpty else { return nil }
    return Dictionary(uniqueKeysWithValues: files.map { ($0, meeting.folder.appending(path: "\($0.rawValue).m4a")) })
  }

  @concurrent static func transcript(
    of sides: [Side: URL], languages: [Locale], terms: [String], progress: @Sendable (Double) -> Void
  ) async throws -> Transcript {
    var transcript = Transcript()
    let tracks = try sides.map { side, url in try Track(side: side, url: url, languages: languages, terms: terms) }
      .sorted { $0.side == .them && $1.side == .me }  // The filter has to know what was played before it hears the echo.
    let echo = EchoFilter()
    let length = tracks.map(\.file.length).max() ?? 0
    var place: AVAudioFramePosition = 0
    while place < length {
      try Task.checkCancellation()
      for _ in 0..<100 {
        let time = Double(place) / Speech16k.format.sampleRate
        for track in tracks { try track.read(at: time, through: echo) }
        place += 1600
      }
      let last = place >= length
      await withTaskGroup { group in
        for track in tracks { group.addTask { track.listen(last: last) } }
      }
      // Together, so the lines of both sides end up in the order they were spoken.
      let heard = try tracks.flatMap { track in try track.take().map { (side: track.side, time: $0.time, event: $0.event) } }.sorted {
        $0.time < $1.time
      }
      for (side, time, event) in heard { transcript.apply(event, from: side, at: time) }
      progress(min(Double(place) / Double(length), 1))
    }
    return Transcript(lines: transcript.lines)
  }
}

/// One side of the recording. Read by one task at a time.
private final class Track: @unchecked Sendable {
  let side: Side
  let file: AVAudioFile
  private let listener: TinyListener
  private var waiting: [(time: TimeInterval, sound: [Float])] = []
  private var heard: Result<[(time: TimeInterval, event: SpeechEvent)], any Error> = .success([])

  init(side: Side, url: URL, languages: [Locale], terms: [String]) throws {
    self.side = side
    file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: true)
    listener = try TinyListener(languages: languages, terms: terms)
  }

  /// The next tenth of a second.
  func read(at time: TimeInterval, through echo: EchoFilter) throws {
    guard file.framePosition < file.length, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1600) else { return }
    try file.read(into: buffer)
    if side == .them { echo.hear(buffer, at: time) }
    waiting.append((time, (side == .me ? echo.clean(buffer, at: time) : buffer.int16Data).samples))
  }

  func listen(last: Bool) {
    heard = Result {
      var events = try waiting.flatMap { time, sound in try listener.hear(sound).map { (time, $0) } }
      if last { events += try listener.finish().map { (Double(file.length) / file.processingFormat.sampleRate, $0) } }
      return events
    }
    waiting = []
  }

  func take() throws -> [(time: TimeInterval, event: SpeechEvent)] { try heard.get() }
}
