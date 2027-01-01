import AVFAudio
import CoreML

/// What a voice sounds like, as numbers. Those of one person point the same way.
struct VoicePrint: Codable, Equatable, Sendable {
  private let values: [Float]

  init(_ values: [Float]) {
    let length = values.reduce(0) { $0 + $1 * $1 }.squareRoot()
    self.values = length > 0 ? values.map { $0 / length } : values
  }

  init(middleOf prints: [VoicePrint]) {
    self.init((prints.first?.values.indices ?? 0..<0).map { at in prints.reduce(0) { $0 + $1.values[at] } })
  }

  /// 1 is the same voice, and around 0 is another one.
  func likeness(to other: VoicePrint) -> Float { zip(values, other.values).reduce(0) { $0 + $1.0 * $1.1 } }

  /// Measured on 1 January 2027 on public recordings of 26 people, compared across recordings and once through a phone line.
  /// Two people were never more than 0.48 alike. One person was 0.84 in the middle, and 0.61 through the phone.
  static let alike: Float = 0.5
  /// Pieces of one person in one recording were at least 0.52 alike; with a second person among them, 0.32 at most.
  private static let together: Float = 0.42

  /// The voice in these pieces of a recording. Nil when too little was said, or when it is more than one person.
  @concurrent static func read(_ pieces: [Range<TimeInterval>], of file: URL) async throws -> VoicePrint? {
    let file = try AVAudioFile(forReading: file, commonFormat: .pcmFormatFloat32, interleaved: false)
    let clips = try pieces.map { spoken(try sound(of: $0, in: file)) }.filter { $0.count >= Int(rate) }
    guard clips.reduce(0, { $0 + $1.count }) >= Int(5 * rate) else { return nil }
    var prints: [VoicePrint] = []
    for clip in clips { prints.append(try await VoiceModel.shared.print(of: clip)) }
    return agreed(prints)
  }

  /// What most of them have in common. One in four may be someone who was talking in between.
  static func agreed(_ prints: [VoicePrint]) -> VoicePrint? {
    func closeness(_ one: VoicePrint) -> Float { prints.reduce(0) { $0 + $1.likeness(to: one) } }
    guard let middle = prints.max(by: { closeness($0) < closeness($1) }) else { return nil }
    let same = prints.filter { $0.likeness(to: middle) >= together }
    return same.count * 4 >= prints.count * 3 ? VoicePrint(middleOf: same) : nil
  }

  private static let rate = Speech16k.format.sampleRate

  private static func sound(of piece: Range<TimeInterval>, in file: AVAudioFile) throws -> [Float] {
    let start = AVAudioFramePosition(piece.lowerBound * rate)
    let count = AVAudioFrameCount((piece.upperBound - piece.lowerBound) * rate)
    guard start >= 0, start < file.length, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count) else { return [] }
    file.framePosition = start
    try file.read(into: buffer, frameCount: count)
    return Array(UnsafeBufferPointer(start: buffer.floatChannelData?[0], count: Int(buffer.frameLength)))
  }

  /// Without the pauses: the model takes silence for a part of the voice.
  static func spoken(_ sound: [Float]) -> [Float] {
    let moment = Int(rate / 50)
    let moments = stride(from: 0, to: sound.count, by: moment).map { sound[$0..<min($0 + moment, sound.count)] }
    let loudness = moments.map { ($0.reduce(0) { $0 + $1 * $1 } / Float($0.count)).squareRoot() }
    guard let loud = loudness.sorted().dropLast(loudness.count / 20).last, loud > 0 else { return [] }
    return zip(moments, loudness).filter { $1 > loud / 20 }.flatMap(\.0)
  }
}

/// WeSpeaker's model for telling voices apart (github.com/wenet-e2e/wespeaker), in FluidInference's version for Core ML.
actor VoiceModel {
  static let shared = VoiceModel()

  private static let source =
    "https://huggingface.co/FluidInference/speaker-diarization-coreml/resolve/7eab74f3463c736418d0eb10296261ae581146c9/wespeaker_v2.mlmodelc"
  private static let folder = URL.applicationSupportDirectory.appending(path: "Cue Native/Speech/voices.mlmodelc")
  private static let files = [
    "analytics/coremldata.bin": "d2b1fcde6121aea3ff0e14c1dc50d09dacb0314a2e89156353c31804230a422f",
    "coremldata.bin": "6feb2472a71fa9d8a84020c85206138a4f6261c565c9884bf518d59dd5838da7",
    "metadata.json": "ddc4858b4051254098015cd0b97080149839d697faf7b036f933190e70b26758",
    "model.mil": "2850f775d6ba659f01f616fed77ce6a45a25de3eb7e4bf3a4b07b658be4e13dd",
    "weights/weight.bin": "34004f6798d35cad7071e2fdc67e63faaa782f53697e1cb49bcb452cf81ae151",
  ]

  /// It has places for three pieces of ten seconds, but only reads the first one right.
  private static let (places, samples, steps) = (3, 160_000, 589)
  private var model: MLModel?

  func download() async throws {
    guard !FileManager.default.fileExists(atPath: Self.folder.path) else { return }
    let part = Self.folder.appendingPathExtension("part")
    try? FileManager.default.removeItem(at: part)
    for (file, checksum) in Self.files {
      let arrived = try await Download.file(URL(string: "\(Self.source)/\(file)")!, checksum: checksum)
      let place = part.appending(path: file)
      try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
      try FileManager.default.moveItem(at: arrived, to: place)
    }
    try FileManager.default.moveItem(at: part, to: Self.folder)
  }

  func print(of sound: [Float]) throws -> VoicePrint {
    let model = try self.model ?? MLModel(contentsOf: Self.folder)
    self.model = model
    let wave = try MLMultiArray(shape: [Self.places, Self.samples] as [NSNumber], dataType: .float32)
    let mask = try MLMultiArray(shape: [Self.places, Self.steps] as [NSNumber], dataType: .float32)
    wave.withUnsafeMutableBufferPointer(ofType: Float.self) { wave, _ in
      wave.update(repeating: 0)
      // Said again until it is full: with silence after them, short pieces of different people look alike.
      for at in 0..<Self.samples { wave[at] = sound[at % sound.count] }
    }
    mask.withUnsafeMutableBufferPointer(ofType: Float.self) { mask, _ in
      mask.update(repeating: 0)
      mask[..<Self.steps].update(repeating: 1)
    }
    let answer = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["waveform": wave, "mask": mask]))
    guard let values = answer.featureValue(for: "embedding")?.multiArrayValue else { throw CueError("the voice model gave no answer") }
    return VoicePrint((0..<values.shape[1].intValue).map { values[[0, $0] as [NSNumber]].floatValue })
  }
}
