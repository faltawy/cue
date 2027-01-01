import SwiftUI

/// The open tabs, above the page and the coach. There once a second one is open.
struct TabBar: View {
  let app: AppModel
  @State private var space = 0.0
  /// The tab being dragged: where it was, and how far it went.
  @State private var drag: (id: UUID, from: Int, by: Double)?

  private static let gap = 2.0
  private static let widths = 104.0...200.0
  /// The call's also shows how long it has been going.
  private static let held = 156.0

  private var tabs: Tabs { app.tabs }

  var body: some View {
    HStack(spacing: 8) {
      ScrollViewReader { scroll in
        ScrollView(.horizontal) {
          HStack(spacing: Self.gap) {
            ForEach(Array(tabs.all.enumerated()), id: \.element.id) { place, tab in item(tab, place) }
          }
          .motion(.layout, value: tabs.all.map(\.id))
        }
        .scrollIndicators(.never)
        .frame(maxWidth: Double(tabs.all.count) * (Self.widths.upperBound + Self.gap) - Self.gap)
        .onGeometryChange(for: Double.self) {
          $0.size.width
        } action: {
          space = $0
        }
        .onChange(of: tabs.current.id, initial: true) { scroll.scrollTo(tabs.current.id) }
        // The call takes the first place, and more room.
        .onChange(of: tabs.held?.id) { scroll.scrollTo(tabs.current.id) }
      }
      .layoutPriority(1)
      NewTabButton(app: app)
      Spacer(minLength: 0)
      RecordButton(app: app).fixedSize()
    }
    .frame(height: 36).padding(.top, 8).padding(.horizontal, 12)
    .accessibilityElement(children: .contain).accessibilityLabel("Tabs")
  }

  private func item(_ tab: Tab, _ place: Int) -> some View {
    let dragged = drag.flatMap { $0.id == tab.id ? $0 : nil }
    let step = width(of: tab) + Self.gap
    return TabItem(
      tab: tab, front: tab === tabs.current, started: tabs.isHeld(tab) ? app.recorder.startedAt : nil, held: tabs.isHeld(tab), number: place + 1,
      dragged: dragged != nil, select: { tabs.select(tab) }, close: { tabs.close(tab) },
      move: { by in
        guard let by, !tabs.isHeld(tab) else {
          drag = nil
          return
        }
        let from = drag?.id == tab.id ? drag?.from ?? place : place
        drag = (tab.id, from, by)
        tabs.move(tab, to: from + Int((by / step).rounded()))
      }
    )
    .frame(width: width(of: tab))
    .offset(x: dragged.map { $0.by - Double(place - $0.from) * step } ?? 0).zIndex(dragged == nil ? 0 : 1)
    .transaction { if dragged != nil { $0.animation = nil } }
  }

  /// They share the room there is, down to where a title can't be read.
  private func width(of tab: Tab) -> Double {
    let count = Double(tabs.all.count)
    let even = (space - (count - 1) * Self.gap) / count
    guard tabs.held != nil, even < Self.held else { return min(max(even, Self.widths.lowerBound), Self.widths.upperBound) }
    return tabs.isHeld(tab) ? Self.held : max((space - Self.held) / (count - 1) - Self.gap, Self.widths.lowerBound)
  }
}

struct NewTabButton: View {
  let app: AppModel
  var body: some View { IconButton("New tab (⌘T)", "plus") { app.tabs.open(.blank, apart: true) } }
}

private struct TabItem: View {
  let tab: Tab
  let front: Bool
  let started: Date?
  let held: Bool
  let number: Int
  let dragged: Bool
  let select: () -> Void
  let close: () -> Void
  let move: (Double?) -> Void
  @State private var hovering = false

  private var title: String {
    switch tab.page {
    case .blank: "New tab"
    case .meeting(let meeting): meeting.title.isEmpty ? "Untitled" : meeting.title
    case .settings: "Settings"
    }
  }

  var body: some View {
    HStack(spacing: 7) {
      if held { LiveDot(pulses: true) }
      Text(title).font(.uiMedium).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
      if let started { Text(started, style: .timer).font(.label).monospacedDigit().fixedSize() }
    }
    .foregroundStyle(front ? Color.foreground : .mutedForeground)
    .padding(.leading, 11).padding(.trailing, held ? 11 : hovering || front ? 30 : 8).frame(height: 30)
    .background(Color.muted.opacity(front || dragged ? 1 : hovering ? 0.5 : 0), in: .rect(cornerRadius: Radius.md))
    .overlay { TabMouse(select: select, close: close, move: move) }
    .overlay(alignment: .trailing) {
      if !held, hovering || front {
        Button("Close tab", systemImage: "xmark", action: close).labelStyle(.iconOnly).buttonStyle(CloseButton()).padding(.trailing, 5)
      }
    }
    .onHover { hovering = $0 }.motion(.hover, value: hovering).help(title)
    .background {
      if number < 10 { Button("", action: select).keyboardShortcut(KeyEquivalent(Character("\(number)"))).opacity(0).accessibilityHidden(true) }
    }
    .accessibilityElement(children: .contain).accessibilityLabel(title).accessibilityAddTraits(front ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction(.default, select)
  }

  private struct CloseButton: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.font(.system(size: 9, weight: .semibold)).foregroundStyle(hovering ? Color.foreground : .mutedForeground)
        .frame(width: 20, height: 20).background(Color.foreground.opacity(hovering ? 0.1 : 0), in: .rect(cornerRadius: Radius.sm))
        .contentShape(.rect).onHover { hovering = $0 }
    }
  }
}

/// A view of AppKit's own, because the top of the window would otherwise move the window instead of the tab.
private struct TabMouse: NSViewRepresentable {
  let select: () -> Void
  let close: () -> Void
  /// How far it was dragged. Nil when it is let go.
  let move: (Double?) -> Void

  func makeNSView(context _: Context) -> Mouse { Mouse() }
  func updateNSView(_ view: Mouse, context _: Context) { view.tab = self }

  final class Mouse: NSView {
    var tab: TabMouse?
    private var start: CGFloat?
    private var moving = false

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
      (start, moving) = (event.locationInWindow.x, false)
      tab?.select()
    }
    override func mouseDragged(with event: NSEvent) {
      guard let start else { return }
      let by = event.locationInWindow.x - start
      if !moving, abs(by) < 5 { return }
      moving = true
      tab?.move(by)
    }
    override func mouseUp(with _: NSEvent) {
      if moving { tab?.move(nil) }
      (start, moving) = (nil, false)
    }
    override func otherMouseUp(with event: NSEvent) { event.buttonNumber == 2 ? tab?.close() : super.otherMouseUp(with: event) }
  }
}
