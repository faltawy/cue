import AVFAudio

/// One side's audio file. Gaps in what the device delivers become silence, so both files keep the call's clock.
final class Recording: @unchecked Sendable {
  /// Written from the audio thread, closed from the main one.
  private let lock = NSLock()
  private var file: AVAudioFile?
  private let clock: () -> TimeInterval

  init(at url: URL, clock: @escaping () -> TimeInterval) throws {
    self.clock = clock
    file = try AVAudioFile(
      forWriting: url,
      settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000],
      commonFormat: .pcmFormatInt16, interleaved: true)
  }

  /// The file can only be played once it is closed.
  func close() { lock.withLock { file = nil } }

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
