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
        if inside {
          HoverCardWindow.shared.enter(anchor) { NSHostingView(rootView: HoverCardSurface(presence: $0, card: card())) }
        } else {
          HoverCardWindow.shared.leave(anchor)
        }
      }
      .onDisappear { HoverCardWindow.shared.leave(anchor) }
  }

  private struct Anchor: NSViewRepresentable {
    let view: NSView
    func makeNSView(context _: Context) -> NSView { view }
    func updateNSView(_: NSView, context _: Context) {}
  }
}

@MainActor @Observable
private final class HoverCardPresence {
  var shown = false
  /// Which side of the row it is on, and so where it grows from.
  var onTheRight = true
}

private struct HoverCardSurface<Card: View>: View {
  /// Around the card, for its shadow.
  static var margin: Double { 20 }

  let presence: HoverCardPresence
  let card: Card
  @Environment(\.accessibilityReduceMotion) private var still

  var body: some View {
    let small = !presence.shown && !still
    card.padding(14).frame(width: 288, alignment: .leading).fixedSize()
      .background(Color.popover, in: .rect(cornerRadius: Radius.lg)).outline(.border, Radius.lg)
      .compositingGroup().shadow(color: .black.opacity(0.16), radius: 9, y: 4)
      .scaleEffect(small ? 0.95 : 1, anchor: presence.onTheRight ? .topLeading : .topTrailing)
      .offset(x: small ? (presence.onTheRight ? -8 : 8) : 0)
      .opacity(presence.shown ? 1 : 0)
      .animation(.easeOut(duration: presence.shown ? HoverCardWindow.arriving : HoverCardWindow.leaving), value: presence.shown)
      .padding(Self.margin)
      .onAppear { presence.shown = true }
  }
}

/// The one card there is, in its own window so it can reach past the edge of the panel. It is only looked at, never clicked.
@MainActor
private final class HoverCardWindow {
  static let shared = HoverCardWindow()
  static let arriving = 0.18
  static let leaving = 0.1

  private weak var anchor: NSView?
  private var panel: NSPanel?
  private var presence = HoverCardPresence()
  /// Opening, moving or leaving.
  private var next: Task<Void, Never>?
  private var watching: Any?

  func enter(_ anchor: NSView, card: @escaping (HoverCardPresence) -> NSView) {
    self.anchor = anchor
    // What the user does next matters more than the card.
    watching =
      watching
      ?? NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]) { [weak self] event in
        self?.close()
        return event
      }
    // From one row to the next there is nothing to wait for.
    after(panel == nil ? 0.5 : 0.05) { $0.show(card) }
  }

  func leave(_ anchor: NSView) {
    guard self.anchor === anchor else { return }
    self.anchor = nil
    guard panel != nil else { return close() }
    // The pointer may be on its way to the next row.
    after(0.08) {
      $0.presence.shown = false
      $0.after(Self.leaving) { $0.close() }
    }
  }

  private func after(_ seconds: Double, _ step: @escaping (HoverCardWindow) -> Void) {
    next?.cancel()
    next = Task { [weak self] in
      try? await Task.sleep(for: .seconds(seconds))
      if let self, !Task.isCancelled { step(self) }
    }
  }

  private func show(_ card: (HoverCardPresence) -> NSView) {
    guard let anchor, let parent = anchor.window, let screen = parent.screen?.visibleFrame else { return close() }
    let view = card(presence)
    let (place, size) = (parent.convertToScreen(anchor.convert(anchor.bounds, to: nil)), view.fittingSize)
    let (gap, margin) = (12.0, HoverCardSurface<EmptyView>.margin)
    presence.onTheRight = place.maxX + gap + size.width - 2 * margin <= screen.maxX
    let frame = NSRect(
      x: presence.onTheRight ? place.maxX + gap - margin : place.minX - gap + margin - size.width,
      y: max(place.maxY + margin - size.height, screen.minY + 8 - margin), width: size.width, height: size.height)

    guard let panel else {
      let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      panel.float(over: parent)
      (panel.hasShadow, panel.ignoresMouseEvents, panel.contentView) = (false, true, view)
      self.panel = panel
      return parent.addChildWindow(panel, ordered: .above)
    }
    // The card that is there glides to the next row, already telling about it.
    presence.shown = true
    panel.contentView = view
    panel.setFrame(NSRect(x: frame.minX, y: panel.frame.maxY - frame.height, width: frame.width, height: frame.height), display: true)
    NSAnimationContext.runAnimationGroup {
      $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : Self.arriving
      $0.timingFunction = CAMediaTimingFunction(name: .easeOut)
      panel.animator().setFrame(frame, display: true)
    }
  }

  private func close() {
    next?.cancel()
    if let watching { NSEvent.removeMonitor(watching) }
    if let panel {
      panel.parent?.removeChildWindow(panel)
      panel.orderOut(nil)
    }
    (anchor, panel, next, watching, presence) = (nil, nil, nil, nil, HoverCardPresence())
  }
}

extension NSPanel {
  /// Looks like part of `parent`, and is as hidden from screen sharing as it.
  func float(over parent: NSWindow) {
    (isOpaque, backgroundColor, hasShadow, isReleasedWhenClosed) = (false, .clear, true, false)
    (level, sharingType, appearance) = (parent.level, parent.sharingType, parent.effectiveAppearance)
  }
}
