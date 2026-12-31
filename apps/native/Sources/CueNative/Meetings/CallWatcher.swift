import AppKit
import CoreAudio

/// Decides when to offer a recording and when a recorded call seems over, from which call apps hold the microphone.
struct CallDetector {
  /// Opening a microphone for a moment isn't a call.
  private static let steady: TimeInterval = 4
  /// Switching microphones isn't the end of one.
  private static let gone: TimeInterval = 8
  private static let patience: TimeInterval = 45

  private(set) var offer: String?
  private(set) var ended = false
  private var seen: [String: (since: Date, last: Date)] = [:]
  private var answered: Set<String> = []
  private var hadCall = false
  private var offeredAt = Date.distantPast

  mutating func update(_ onMicrophone: Set<String>, recording: Bool, at now: Date) {
    for app in onMicrophone { seen[app] = (seen[app]?.since ?? now, now) }
    seen = seen.filter { now.timeIntervalSince($0.value.last) < Self.gone }
    answered.formIntersection(seen.keys)
    guard !recording else {
      offer = nil
      answered.formUnion(seen.keys)
      if !seen.isEmpty { (hadCall, ended) = (true, false) } else if hadCall { ended = true }
      return
    }
    (hadCall, ended) = (false, false)
    if let offer {
      if now.timeIntervalSince(offeredAt) > Self.patience { answered.insert(offer) }
      if seen[offer] == nil || answered.contains(offer) { self.offer = nil }
    }
    if offer == nil, let app = seen.filter({ !answered.contains($0.key) && now.timeIntervalSince($0.value.since) >= Self.steady }).keys.sorted().first
    {
      (offer, offeredAt) = (app, now)
    }
  }

  mutating func dismiss() {
    if let offer { answered.insert(offer) }
    (offer, hadCall, ended) = (nil, false, false)
  }
}

enum CallApps {
  /// The process that holds the microphone, by the start of its name, and the app it belongs to.
  private static let known: [(process: String, app: String)] = [
    ("us.zoom.xos", "us.zoom.xos"), ("com.microsoft.teams2", "com.microsoft.teams2"), ("com.tinyspeck.slackmacgap", "com.tinyspeck.slackmacgap"),
    ("com.apple.FaceTime", "com.apple.FaceTime"), ("com.apple.avconferenced", "com.apple.FaceTime"),
    ("net.whatsapp.WhatsApp", "net.whatsapp.WhatsApp"),
    ("com.hnc.Discord", "com.hnc.Discord"), ("ru.keepcoder.Telegram", "ru.keepcoder.Telegram"),
    ("com.webex.meetingmanager", "com.webex.meetingmanager"),
    ("com.google.Chrome", "com.google.Chrome"), ("com.apple.WebKit.GPU", "com.apple.Safari"), ("com.apple.Safari", "com.apple.Safari"),
    ("company.thebrowser.dia", "company.thebrowser.dia"), ("company.thebrowser.Browser", "company.thebrowser.Browser"),
    ("com.brave.Browser", "com.brave.Browser"), ("com.microsoft.edgemac", "com.microsoft.edgemac"), ("org.mozilla.firefox", "org.mozilla.firefox"),
  ]

  static func app(of process: String) -> String? { known.first { process.lowercased().hasPrefix($0.process.lowercased()) }?.app }

  static func onMicrophone() -> Set<String> {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr else { return [] }
    var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &processes) == noErr else { return [] }
    return Set(
      processes.compactMap { process in
        var (running, size): (UInt32, UInt32) = (0, 4)
        address.mSelector = kAudioProcessPropertyIsRunningInput
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &running) == noErr, running != 0 else { return nil }
        var bundle: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioProcessPropertyBundleID
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &bundle) == noErr, let bundle else { return nil }
        return app(of: bundle.takeRetainedValue() as String)
      })
  }

  static func name(_ app: String) -> String {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: app).map {
      FileManager.default.displayName(atPath: $0.path).replacing(".app", with: "")
    } ?? "another app"
  }
  static func icon(_ app: String) -> NSImage? {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: app).map { NSWorkspace.shared.icon(forFile: $0.path) }
  }
}
