import AVFAudio

enum Speech16k {
  static let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
}

/// Converts whatever a device delivers into one fixed format, keeping the converter's state between buffers.
final class Resampler {
  private let target: AVAudioFormat
  private var converter: AVAudioConverter?

  init(to target: AVAudioFormat = Speech16k.format) {
    self.target = target
  }

  func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    if buffer.format == target { return buffer }
    if converter?.inputFormat != buffer.format {
      converter = AVAudioConverter(from: buffer.format, to: target)
      converter?.downmix = true
    }
    guard let converter else { return nil }
    let frames = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / buffer.format.sampleRate) + 32
    guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: frames) else { return nil }
    var given = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
      if given {
        status.pointee = .noDataNow
        return nil
      }
      given = true
      status.pointee = .haveData
      return buffer
    }
    return error == nil && out.frameLength > 0 ? out : nil
  }
}

extension AVAudioPCMBuffer {
  convenience init?(int16Data data: Data) {
    let frames = data.count / MemoryLayout<Int16>.size
    self.init(pcmFormat: Speech16k.format, frameCapacity: AVAudioFrameCount(frames))
    guard frames > 0, let samples = int16ChannelData?[0] else { return nil }
    frameLength = AVAudioFrameCount(frames)
    data.withUnsafeBytes { UnsafeMutableRawPointer(samples).copyMemory(from: $0.baseAddress!, byteCount: frames * MemoryLayout<Int16>.size) }
  }

  /// The samples of a 16-bit mono buffer.
  var int16Data: Data {
    guard let samples = int16ChannelData?[0] else { return Data() }
    return Data(bytes: samples, count: Int(frameLength) * MemoryLayout<Int16>.size)
  }

  var isSilent: Bool {
    guard let samples = int16ChannelData?[0] else { return true }
    return !UnsafeBufferPointer(start: samples, count: Int(frameLength)).contains { $0 != 0 }
  }
}
