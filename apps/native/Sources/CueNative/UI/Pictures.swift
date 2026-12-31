import SwiftUI

/// A picture of the chat, small. A click shows it large.
struct Thumbnail: View {
  let data: Data
  let size: Double
  let radius: Double
  @State private var picture: NSImage?

  var body: some View {
    Button {
      if let picture { PictureWindow.show(picture) }
    } label: {
      ZStack {
        Color.muted
        if let picture { Image(nsImage: picture).resizable().scaledToFill() }
      }
      .frame(width: size, height: size).clipShape(.rect(cornerRadius: radius)).outline(.border, radius).contentShape(.rect)
    }
    .buttonStyle(.bare).help("Show the image").accessibilityLabel("Show the image")
    .onAppear { picture = picture ?? NSImage(data: data) }
  }
}

/// A picture over everything, as large as it is or the screen allows. A click, Esc, space or another window closes it.
@MainActor
private final class PictureWindow: NSObject, NSWindowDelegate {
  private final class Panel: NSPanel {
    var onClose: () -> Void = {}
    override var canBecomeKey: Bool { true }
    /// Esc and space.
    override func keyDown(with event: NSEvent) { if [53, 49].contains(event.keyCode) { onClose() } else { super.keyDown(with: event) } }
  }

  private static var opened: PictureWindow?
  private let panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

  static func show(_ picture: NSImage) {
    opened?.close()
    guard let parent = NSApp.currentEvent?.window ?? NSApp.keyWindow, let screen = parent.screen ?? .main else { return }
    opened = PictureWindow(picture, over: parent, on: screen)
  }

  private init(_ picture: NSImage, over parent: NSWindow, on screen: NSScreen) {
    super.init()
    let pixels = picture.representations.first.map { CGSize(width: $0.pixelsWide, height: $0.pixelsHigh) } ?? picture.size
    let size = Self.fit(pixels, scale: screen.backingScaleFactor, in: screen.visibleFrame.size)
    panel.float(over: parent)
    panel.contentView = NSHostingView(rootView: PictureView(picture: picture) { [weak self] in self?.close() })
    panel.setFrame(
      NSRect(
        x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2, width: size.width, height: size.height),
      display: true)
    panel.onClose = { [weak self] in self?.close() }
    panel.delegate = self
    parent.addChildWindow(panel, ordered: .above)
    panel.alphaValue = 0
    panel.makeKeyAndOrderFront(nil)
    fade(to: 1)
  }

  /// As sharp as it is, never larger, and with some of the screen left around it.
  static func fit(_ pixels: CGSize, scale: Double, in screen: CGSize) -> CGSize {
    let shrink = min(1 / scale, screen.width * 0.85 / pixels.width, screen.height * 0.85 / pixels.height)
    return CGSize(width: max(120, (pixels.width * shrink).rounded()), height: max(80, (pixels.height * shrink).rounded()))
  }

  func windowDidResignKey(_: Notification) { close() }

  private func close() {
    guard Self.opened === self else { return }
    Self.opened = nil
    panel.delegate = nil
    if panel.isKeyWindow { panel.parent?.makeKey() }
    fade(to: 0) { [panel] in
      panel.parent?.removeChildWindow(panel)
      panel.orderOut(nil)
    }
  }

  private func fade(to alpha: Double, then done: @escaping @MainActor () -> Void = {}) {
    NSAnimationContext.runAnimationGroup {
      $0.duration = 0.12
      panel.animator().alphaValue = alpha
    } completionHandler: {
      MainActor.assumeIsolated(done)
    }
  }
}

private struct PictureView: View {
  let picture: NSImage
  let close: () -> Void

  var body: some View {
    Button(action: close) {
      Image(nsImage: picture).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.background)
        .clipShape(.rect(cornerRadius: Radius.xl)).outline(.border, Radius.xl).contentShape(.rect)
    }
    .buttonStyle(.bare).accessibilityLabel("Close the image")
    .overlay(alignment: .topTrailing) {
      IconButton("Close", "xmark", action: close).background(Color.popover, in: .rect(cornerRadius: Radius.md)).outline(.border, Radius.md).padding(8)
    }
  }
}
