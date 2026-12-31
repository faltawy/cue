import AVFAudio

/// One side's audio file. Gaps in what the device delivers become silence, so both files keep the call's clock.
final class Recording {
  private let file: AVAudioFile
  private let clock: () -> TimeInterval

  init(at url: URL, clock: @escaping () -> TimeInterval) throws {
    self.clock = clock
    file = try AVAudioFile(
      forWriting: url,
      settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32_000],
      commonFormat: .pcmFormatInt16, interleaved: true)
  }

  func write(_ buffer: AVAudioPCMBuffer) throws {
    let expected = AVAudioFramePosition(clock() * Speech16k.format.sampleRate) - AVAudioFramePosition(buffer.frameLength)
    if expected - file.length > 8000 { try silence(expected - file.length) }
    try file.write(from: buffer)
  }

  private func silence(_ frames: AVAudioFramePosition) throws {
    var left = frames
    while left > 0, let empty = AVAudioPCMBuffer(pcmFormat: Speech16k.format, frameCapacity: 16_000) {
      empty.frameLength = AVAudioFrameCount(min(left, 16_000))
      empty.int16ChannelData?[0].update(repeating: 0, count: Int(empty.frameLength))
      try file.write(from: empty)
      left -= AVAudioFramePosition(empty.frameLength)
    }
  }
}
