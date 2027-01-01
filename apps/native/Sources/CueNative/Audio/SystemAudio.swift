import AVFAudio
import CoreAudio

/// Everything the Mac plays except Cue itself: the other side of the call. macOS asks for "System Audio Recording"
/// the first time; when it is refused the tap still runs and delivers only zeros.
final class SystemAudio: SoundSource {
  private var tap = AudioObjectID(kAudioObjectUnknown)
  private var device = AudioObjectID(kAudioObjectUnknown)
  private var proc: AudioDeviceIOProcID?
  private let queue = DispatchQueue(label: "cue.system-audio", qos: .userInitiated)

  func start(_ onBuffer: @escaping SoundHandler) throws {
    do {
      try open(onBuffer)
    } catch {
      stop()
      throw error
    }
  }

  private func open(_ onBuffer: @escaping SoundHandler) throws {
    let description = CATapDescription(monoGlobalTapButExcludeProcesses: Self.ownProcess().map { [$0] } ?? [])
    description.isPrivate = true
    try check(AudioHardwareCreateProcessTap(description, &tap), "listen to the Mac's sound")

    var stream = AudioStreamBasicDescription()
    try read(tap, kAudioTapPropertyFormat, &stream)
    guard let format = AVAudioFormat(streamDescription: &stream) else { throw CueError("Unsupported system audio format.") }

    let settings: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Cue call audio",
      kAudioAggregateDeviceUIDKey: UUID().uuidString,
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceTapAutoStartKey: false,
      kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
    ]
    try check(AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device), "open the Mac's sound")

    let resampler = Resampler()
    try check(
      AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { _, input, time, _, _ in
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: input, deallocator: nil), buffer.frameLength > 0,
          let out = resampler.convert(buffer)
        else { return }
        onBuffer(out, AVAudioTime.seconds(forHostTime: time.pointee.mHostTime))
      }, "read the Mac's sound")
    try check(AudioDeviceStart(device, proc), "start the Mac's sound")
  }

  func stop() {
    if let proc {
      AudioDeviceStop(device, proc)
      AudioDeviceDestroyIOProcID(device, proc)
    }
    if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
    if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
    proc = nil
    device = AudioObjectID(kAudioObjectUnknown)
    tap = AudioObjectID(kAudioObjectUnknown)
  }

  private static func ownProcess() -> AudioObjectID? {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    var pid = getpid()
    var object = AudioObjectID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object)
    return status == noErr && object != kAudioObjectUnknown ? object : nil
  }

  private func read<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T) throws {
    var address = AudioObjectPropertyAddress(
      mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    try check(AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value), "read the sound format")
  }

  private func check(_ status: OSStatus, _ action: String) throws {
    if status != noErr { throw CueError("Cue couldn't \(action) (error \(status)).") }
  }
}
