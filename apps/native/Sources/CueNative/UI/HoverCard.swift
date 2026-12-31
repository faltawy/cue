import SwiftUI

extension View {
  /// More about something, beside it, when the pointer rests on it. After shadcn/ui's Hover Card.
  func hoverCard(@ViewBuilder _ card: @escaping () -> some View) -> some View { modifier(HoverCard(card: card)) }
}

private struct HoverCard<Card: View>: ViewModifier {
  @ViewBuilder let card: () -> Card
  @State private var anchor = NSView()

  func body(content: Content) -> some View {
    content.background { Anchor(view: anchor) }
      .onHover { inside in
        if inside { HoverCardWindow.shared.enter(anchor) { NSHostingView(rootView: surface) } } else { HoverCardWindow.shared.leave(anchor) }
      }
      .onDisappear { HoverCardWindow.shared.leave(anchor) }
  }

  private var surface: some View {
    card().padding(14).frame(width: 288, alignment: .leading).fixedSize()
      .background(Color.popover, in: .rect(cornerRadius: Radius.lg)).outline(.border, Radius.lg)
  }

  private struct Anchor: NSViewRepresentable {
    let view: NSView
    func makeNSView(context _: Context) -> NSView { view }
    func updateNSView(_: NSView, context _: Context) {}
  }
}

/// The one card there is, in its own window so it can reach past the edge of the panel. It is only looked at, never clicked.
@MainActor
private final class HoverCardWindow {
  static let shared = HoverCardWindow()

  private weak var anchor: NSView?
  private var panel: NSPanel?
  private var opening: Task<Void, Never>?
  private var closed = Date.distantPast
  private var watching: Any?

  func enter(_ anchor: NSView, card: @escaping () -> NSView) {
    // From one row to the next there is nothing to wait for.
    let moving = panel != nil || Date.now.timeIntervalSince(closed) < 0.3
    close()
    self.anchor = anchor
    watching = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]) { [weak self] event in
      self?.close()
      return event
    }
    opening = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(moving ? 60 : 500))
      if !Task.isCancelled { self?.open(card(), fading: !moving) }
    }
  }

  func leave(_ anchor: NSView) {
    if self.anchor === anchor { close() }
  }

  private func open(_ card: NSView, fading: Bool) {
    guard let anchor, let parent = anchor.window, let screen = parent.screen?.visibleFrame else { return }
    let (place, size) = (parent.convertToScreen(anchor.convert(anchor.bounds, to: nil)), card.fittingSize)
    let right = place.maxX + 12
    let origin = NSPoint(
      x: right + size.width <= screen.maxX ? right : place.minX - 12 - size.width,
      y: max(place.maxY - size.height, screen.minY + 8))
    let panel = NSPanel(
      contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.float(over: parent)
    panel.ignoresMouseEvents = true
    panel.contentView = card
    self.panel = panel
    parent.addChildWindow(panel, ordered: .above)
    guard fading else { return }
    panel.alphaValue = 0
    NSAnimationContext.runAnimationGroup {
      $0.duration = 0.12
      panel.animator().alphaValue = 1
    }
  }

  private func close() {
    opening?.cancel()
    if let watching { NSEvent.removeMonitor(watching) }
    if let panel {
      panel.parent?.removeChildWindow(panel)
      panel.orderOut(nil)
      closed = .now
    }
    (anchor, panel, opening, watching) = (nil, nil, nil, nil)
  }
}

extension NSPanel {
  /// Looks like part of `parent`, and is as hidden from screen sharing as it.
  func float(over parent: NSWindow) {
    (isOpaque, backgroundColor, hasShadow, isReleasedWhenClosed) = (false, .clear, true, false)
    (level, sharingType, appearance) = (parent.level, parent.sharingType, parent.effectiveAppearance)
  }
}
