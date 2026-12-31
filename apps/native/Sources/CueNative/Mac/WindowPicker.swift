import AppKit
import ScreenCaptureKit

/// Lets the user point at a window or a screen and takes one picture of it. The Mac's own picker needs no permission,
/// because nothing but what the user points at can be seen.
@MainActor
final class WindowPicker: NSObject, SCContentSharingPickerObserver {
  private var reply: CheckedContinuation<SCContentFilter?, any Error>?

  func picture() async throws -> NSImage? {
    guard reply == nil else { return nil }
    let picker = SCContentSharingPicker.shared
    picker.add(self)
    picker.isActive = true
    defer {
      picker.isActive = false
      picker.remove(self)
    }
    guard
      let filter = try await withCheckedThrowingContinuation({ reply in
        self.reply = reply
        picker.present()
      })
    else { return nil }
    let settings = SCStreamConfiguration()
    settings.width = Int(filter.contentRect.width * Double(filter.pointPixelScale))
    settings.height = Int(filter.contentRect.height * Double(filter.pointPixelScale))
    settings.showsCursor = false
    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: settings)
    return NSImage(cgImage: image, size: filter.contentRect.size)
  }

  private func answer(_ result: Result<SCContentFilter?, any Error>) {
    reply?.resume(with: result)
    reply = nil
  }

  nonisolated func contentSharingPicker(_: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for _: SCStream?) {
    Task { @MainActor in answer(.success(filter)) }
  }
  nonisolated func contentSharingPicker(_: SCContentSharingPicker, didCancelFor _: SCStream?) { Task { @MainActor in answer(.success(nil)) } }
  nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) { Task { @MainActor in answer(.failure(error)) } }
}
