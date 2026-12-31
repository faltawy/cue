import AVFAudio
import Testing

@testable import CueNative

/// Made-up voices: noise that comes and goes, so it is loud in some places and silent in others.
private func voice(_ seed: UInt64, seconds: Double, talks: (Double) -> Bool) -> [Float] {
  var state = seed
  var last: Float = 0
  return (0..<Int(seconds * 16_000)).map { index in
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    last = 0.6 * last + 0.4 * (Float(state >> 40) / Float(1 << 23) - 1)
    return talks(Double(index) / 16_000) ? last * 0.5 : 0
  }
}

/// What the filter leaves of the microphone, lined up with what went in.
private func filtered(mine: [Float], theirs: [Float]) throws -> [Float] {
  func buffer(_ samples: ArraySlice<Float>) throws -> AVAudioPCMBuffer {
    let data = samples.map { Int16($0 * 32_767) }.withUnsafeBytes { Data($0) }
    return try #require(AVAudioPCMBuffer(int16Data: data))
  }
  let filter = EchoFilter()
  var out = Data()
  for start in stride(from: 0, to: mine.count, by: 1_600) {
    let part = start..<min(start + 1_600, mine.count)
    let time = 100 + Double(start) / 16_000
    filter.hear(try buffer(theirs[part]), at: time)
    out += filter.clean(try buffer(mine[part]), at: time)
  }
  return out.withUnsafeBytes { $0.bindMemory(to: Int16.self).map { Float($0) / 32_767 } }
}

private func level(_ samples: some Collection<Float>) -> Float { (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot() }

@Test func theirVoiceLeavesTheMicrophoneAndMineStays() throws {
  let theirs = voice(1, seconds: 12) { _ in true }
  let me = voice(2, seconds: 12) { (8..<10).contains($0) }
  // The room: the speakers reach the microphone 30 ms later, and once more off a wall.
  let echo = theirs.indices.map { index in
    0.3 * (index >= 480 ? theirs[index - 480] : 0) + 0.1 * (index >= 1_100 ? theirs[index - 1_100] : 0)
  }
  let left = try filtered(mine: zip(echo, me).map(+), theirs: theirs)
  let (alone, talking) = (80_000..<120_000, 131_200..<156_800)
  #expect(level(echo[alone]) > 0.02)
  #expect(level(left[alone]) < level(echo[alone]) / 30)
  let error = level(talking.map { left[$0] - me[$0] })
  #expect(error < level(me[talking]) / 5)
}

@Test func withHeadphonesNothingIsTakenAway() throws {
  let theirs = voice(1, seconds: 4) { _ in true }
  let me = voice(2, seconds: 4) { (1..<3).contains($0) }
  let left = try filtered(mine: me, theirs: theirs)
  let talking = 20_000..<44_000
  #expect(level(me[talking]) > 0.02)
  #expect(level(talking.map { left[$0] - me[$0] }) < level(me[talking]) / 5)
}
