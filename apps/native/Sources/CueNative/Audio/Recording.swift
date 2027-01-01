import AVFoundation

/// One side's audio file. Gaps in what the device delivers become silence, so both files keep the call's clock.
/// An `.m4a` can't be read until it is finished, so the sound goes into an `.aac` first: that one survives a crash.
final class Recording: @unchecked Sendable {
  /// Written from the audio thread, closed from the main one.
  private let lock = NSLock()
  private var file: AVAudioFile?
  private let clock: () -> TimeInterval

  init(at url: URL, clock: @escaping () -> TimeInterval) throws {
    self.clock = clock
    file = try AVAudioFile(
      forWriting: Self.draft(of: url),
      settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000],
      commonFormat: .pcmFormatInt16, interleaved: true)
  }

  func close() { lock.withLock { file = nil } }

  private static func draft(of url: URL) -> URL { url.deletingPathExtension().appendingPathExtension("aac") }

  /// What can be read of it now.
  static func readable(_ url: URL) -> URL { FileManager.default.fileExists(atPath: draft(of: url).path) ? draft(of: url) : url }

  static func remove(_ url: URL) {
    for file in [url, draft(of: url)] { try? FileManager.default.removeItem(at: file) }
  }

  /// Turns what was recorded into the file it was meant to be, without touching the sound. False when that was done before.
  static func finish(_ url: URL) async throws -> Bool {
    let draft = draft(of: url)
    guard FileManager.default.fileExists(atPath: draft.path) else { return false }
    guard let export = AVAssetExportSession(asset: AVURLAsset(url: draft), presetName: AVAssetExportPresetPassthrough) else {
      throw CueError("the sound can't be read")
    }
    // The encoder puts this much silence in front, and an `.aac` can't say so.
    export.timeRange = CMTimeRange(start: CMTime(value: 2112, timescale: 16_000), duration: .positiveInfinity)
    try? FileManager.default.removeItem(at: url)  // Half of it, when this was cut short before.
    try await export.export(to: url, as: .m4a)
    try FileManager.default.removeItem(at: draft)
    return true
  }

  func write(_ buffer: AVAudioPCMBuffer) throws {
    lock.lock()
    defer { lock.unlock() }
    guard let file else { return }
    let expected = AVAudioFramePosition(clock() * Speech16k.format.sampleRate) - AVAudioFramePosition(buffer.frameLength)
    if expected - file.length > 8000 { try silence(expected - file.length, in: file) }
    try file.write(from: buffer)
  }

  private func silence(_ frames: AVAudioFramePosition, in file: AVAudioFile) throws {
    var left = frames
    while left > 0, let empty = AVAudioPCMBuffer(pcmFormat: Speech16k.format, frameCapacity: 16_000) {
      empty.frameLength = AVAudioFrameCount(min(left, 16_000))
      empty.int16ChannelData?[0].update(repeating: 0, count: Int(empty.frameLength))
      try file.write(from: empty)
      left -= AVAudioFramePosition(empty.frameLength)
    }
  }
}
