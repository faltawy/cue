import AVFAudio
import Accelerate

/// Takes the other side's voice, coming out of the speakers, back out of the microphone. macOS's own echo removal would turn the
/// microphone down for the call app too; this only touches what Cue transcribes.
///
/// It learns how the room carries the Mac's sound to the microphone, and subtracts that: a frequency-domain Kalman filter
/// (Enzner and Vary, 2006), which keeps learning while both sides talk. What it can't subtract is silenced while the user isn't talking.
final class EchoFilter: @unchecked Sendable {
  private static let block = 256
  private static let bins = 2 * block
  /// How late an echo can be: 16 blocks are 256 ms.
  private static let reach = 16
  /// How fast it forgets a room that changed.
  private static let memory: Float = 0.997
  /// In blocks: heard before the user's first sound, so it isn't clipped, and after the last one.
  private static let before = 12
  private static let after = 25

  private let lock = NSLock()
  private let forward = try! vDSP.DiscreteFourierTransform(count: bins, direction: .forward, transformType: .complexComplex, ofType: Float.self)
  private let inverse = try! vDSP.DiscreteFourierTransform(count: bins, direction: .inverse, transformType: .complexComplex, ofType: Float.self)
  private let zeros = [Float](repeating: 0, count: bins)
  private var theirs = Track()
  private var mine = Track()

  /// The last blocks of the other side's sound, newest first, and for each how the room carries it and how unsure that is.
  private var sound = [Spectrum](repeating: Spectrum(), count: reach)
  private var room = [Spectrum](repeating: Spectrum(), count: reach)
  private var doubt = [[Float]](repeating: [Float](repeating: 1, count: bins), count: reach)
  private var rest = [Float](repeating: 0, count: bins)

  private var waiting: [[Float]] = []
  private var quiet = 0
  private var restLevel: Float = 0
  private var echoLevel: Float = 0

  /// What the Mac plays. `time` is when the buffer starts, on the Mac's clock.
  func hear(_ buffer: AVAudioPCMBuffer, at time: TimeInterval) {
    lock.withLock { theirs.append(buffer.samples, at: time) }
  }

  /// The microphone without the echo, a fifth of a second later.
  func clean(_ buffer: AVAudioPCMBuffer, at time: TimeInterval) -> Data {
    lock.withLock {
      mine.append(buffer.samples, at: time)
      var out: [Int16] = []
      while mine.samples.count >= Self.block {
        let start = mine.start
        theirs.drop(before: start - Self.block)
        let left = subtract(theirs[(start - Self.block)..<(start + Self.block)], from: mine[start..<(start + Self.block)])
        mine.drop(before: start + Self.block)
        waiting.append(left)
        guard waiting.count > Self.before else { continue }
        let next = waiting.removeFirst()
        out += quiet > Self.before + Self.after ? [Int16](repeating: 0, count: Self.block) : next.map { Int16(max(-1, min($0, 1)) * 32_767) }
      }
      return out.withUnsafeBytes { Data($0) }
    }
  }

  private func subtract(_ played: [Float], from heard: [Float]) -> [Float] {
    sound.removeLast()
    sound.insert(Spectrum(forward.transform(real: played, imaginary: zeros)), at: 0)

    var predicted = Spectrum()
    for part in 0..<Self.reach { predicted.add(sound[part], times: room[part]) }
    let echo = Array(signal(predicted).suffix(Self.block))
    let left = vDSP.subtract(heard, echo)
    learn(from: Spectrum(forward.transform(real: Array(zeros.prefix(Self.block)) + left, imaginary: zeros)))

    restLevel = 0.8 * restLevel + 0.2 * vDSP.meanSquare(left)
    echoLevel = max(vDSP.meanSquare(echo), 0.75 * echoLevel)  // a room rings on
    quiet = restLevel > 0.7 * echoLevel ? 0 : quiet + 1
    return left
  }

  private func learn(from left: Spectrum) {
    var expected = [Float](repeating: 1e-9 * Float(Self.bins), count: Self.bins)
    for bin in 0..<Self.bins { rest[bin] = 0.5 * rest[bin] + 0.5 * left.power(bin) }
    vDSP.add(expected, rest, result: &expected)
    for part in 0..<Self.reach {
      for bin in 0..<Self.bins { expected[bin] += 0.5 * sound[part].power(bin) * doubt[part][bin] }
    }
    for part in 0..<Self.reach {
      var step = Spectrum()
      for bin in 0..<Self.bins {
        let gain = doubt[part][bin] / expected[bin]
        let (re, im) = (sound[part].real[bin], sound[part].imaginary[bin])
        step.real[bin] = gain * (re * left.real[bin] + im * left.imaginary[bin])
        step.imaginary[bin] = gain * (re * left.imaginary[bin] - im * left.real[bin])
        doubt[part][bin] *= max(1 - 0.5 * gain * sound[part].power(bin), 0)
      }
      // Each part of the room is one block long.
      let kept = Array(signal(step).prefix(Self.block) + zeros.prefix(Self.block))
      step = Spectrum(forward.transform(real: kept, imaginary: zeros))
      let memory = Self.memory
      for bin in 0..<Self.bins {
        room[part].real[bin] = memory * (room[part].real[bin] + step.real[bin])
        room[part].imaginary[bin] = memory * (room[part].imaginary[bin] + step.imaginary[bin])
        doubt[part][bin] = memory * memory * doubt[part][bin] + (1 - memory * memory) * room[part].power(bin)
      }
    }
  }

  private func signal(_ spectrum: Spectrum) -> [Float] {
    vDSP.divide(inverse.transform(real: spectrum.real, imaginary: spectrum.imaginary).real, Float(Self.bins))
  }

  private struct Spectrum {
    var real = [Float](repeating: 0, count: EchoFilter.bins)
    var imaginary = [Float](repeating: 0, count: EchoFilter.bins)

    init() {}
    init(_ parts: (real: [Float], imaginary: [Float])) { (real, imaginary) = parts }

    func power(_ bin: Int) -> Float { real[bin] * real[bin] + imaginary[bin] * imaginary[bin] }

    mutating func add(_ a: Spectrum, times b: Spectrum) {
      for bin in 0..<EchoFilter.bins {
        real[bin] += a.real[bin] * b.real[bin] - a.imaginary[bin] * b.imaginary[bin]
        imaginary[bin] += a.real[bin] * b.imaginary[bin] + a.imaginary[bin] * b.real[bin]
      }
    }
  }
}

/// One side's samples, each with its place on the Mac's clock.
private struct Track {
  private(set) var samples: [Float] = []
  private(set) var start = 0

  mutating func append(_ new: [Float], at time: TimeInterval) {
    let place = Int(time * Speech16k.format.sampleRate)
    let end = start + samples.count
    // The clock readings wobble by some milliseconds while the samples follow each other. More than that is a real gap.
    if abs(place - end) > 800 {
      if place > end, place - end < 16_000 { samples += [Float](repeating: 0, count: place - end) } else { (samples, start) = ([], place) }
    }
    samples += new
  }

  mutating func drop(before place: Int) {
    let count = min(max(place - start, 0), samples.count)
    samples.removeFirst(count)
    start += count
  }

  /// Silence where there is nothing.
  subscript(_ range: Range<Int>) -> [Float] {
    let known = range.clamped(to: start..<(start + samples.count))
    guard !known.isEmpty else { return [Float](repeating: 0, count: range.count) }
    return [Float](repeating: 0, count: known.lowerBound - range.lowerBound) + samples[(known.lowerBound - start)..<(known.upperBound - start)]
      + [Float](repeating: 0, count: range.upperBound - known.upperBound)
  }
}

extension AVAudioPCMBuffer {
  fileprivate var samples: [Float] {
    guard let data = int16ChannelData?[0] else { return [] }
    return UnsafeBufferPointer(start: data, count: Int(frameLength)).map { Float($0) / 32_768 }
  }
}
