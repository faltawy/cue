import AVFAudio
import AVFoundation

/// Takes a piece of sound and when it started, on the Mac's clock.
typealias SoundHandler = @Sendable (AVAudioPCMBuffer, TimeInterval) -> Void

protocol SoundSource: AnyObject {
  func start(_ onBuffer: @escaping SoundHandler) async throws
  func stop()
}

/// The user's own voice.
final class Microphone: SoundSource {
  private let engine = AVAudioEngine()
  private var observer: NSObjectProtocol?

  func start(_ onBuffer: @escaping SoundHandler) async throws {
    guard await AVCaptureDevice.requestAccess(for: .audio) else {
      throw CueError("Cue can't use the microphone. Allow it in System Settings → Privacy & Security → Microphone.")
    }
    try tap(onBuffer)
    // Plugging in headphones stops the engine and can change its format.
    observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
      guard let self else { return }
      engine.inputNode.removeTap(onBus: 0)
      do { try tap(onBuffer) } catch { Log.error("the microphone didn't start again", error) }
    }
  }

  private func tap(_ onBuffer: @escaping SoundHandler) throws {
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0 else { throw CueError("No microphone found.") }
    let resampler = Resampler()
    input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, when in
      if let out = resampler.convert(buffer) { onBuffer(out, AVAudioTime.seconds(forHostTime: when.hostTime)) }
    }
    engine.prepare()
    try engine.start()
  }

  func stop() {
    if let observer { NotificationCenter.default.removeObserver(observer) }
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
  }
}
