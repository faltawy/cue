import SwiftUI

/// One row of a menu.
struct MenuItem {
  enum Kind { case action, heading, divider }
  var kind = Kind.action
  var title = ""
  var symbol: String?
  var detail: String?
  var checked = false
  var destructive = false
  var disabled = false
  var shortcut: KeyboardShortcut?
  var run: () -> Void = {}

  static let divider = MenuItem(kind: .divider)
  static func heading(_ title: String) -> MenuItem { MenuItem(kind: .heading, title: title) }

  fileprivate var height: CGFloat {
    switch kind {
    case .action: 28
    case .heading: 24
    case .divider: 9
    }
  }
  fileprivate var isPickable: Bool { kind == .action && !disabled }
}

/// A button that opens a menu in Cue's own look. The system's are thick glass, whatever the app looks like.
struct MenuButton<Content: View>: View {
  let help: String
  var style = CueButton.cueIcon
  let items: [MenuItem]
  @ViewBuilder let label: Content
  @State private var menu = MenuWindow()

  var body: some View {
    Button {
      menu.toggle(items)
    } label: {
      label
    }
    .buttonStyle(style).help(help).accessibilityLabel(help)
    .background { MenuAnchor(menu: menu) }
    .background {
      // The keys work while the menu is closed.
      ForEach(items.indices.filter { items[$0].shortcut != nil }, id: \.self) { index in
        Button("", action: items[index].run).keyboardShortcut(items[index].shortcut).disabled(items[index].disabled).opacity(0).accessibilityHidden(
          true)
      }
    }
  }
}

/// Behind what a menu opens from, so the menu knows where that is.
struct MenuAnchor: NSViewRepresentable {
  let menu: MenuWindow
  func makeNSView(context _: Context) -> NSView {
    let view = NSView()
    menu.anchor = view
    return view
  }
  func updateNSView(_: NSView, context _: Context) {}
}

extension MenuButton where Content == Image {
  init(_ help: String, _ symbol: String, items: [MenuItem]) {
    self.init(help: help, items: items) { Image(systemName: symbol) }
  }
}

/// Shows the chosen value, and a menu to choose another.
struct Choice<Value: Hashable>: View {
  let label: String
  let options: [(value: Value, name: String)]
  @Binding var selection: Value

  var body: some View {
    MenuButton(
      help: label, style: .cue(.secondary),
      items: options.map { option in
        MenuItem(title: option.name, checked: option.value == selection) { selection = option.value }
      }
    ) {
      HStack(spacing: 6) {
        Text(options.first { $0.value == selection }?.name ?? "Choose…")
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.mutedInk)
      }
    }
  }
}

/// The menu's own window, so it can reach past the edge of the one it belongs to.
@MainActor
final class MenuWindow: NSObject, NSWindowDelegate {
  private final class Panel: NSPanel {
    /// Nil under a text field, which keeps the keys.
    var onKey: ((NSEvent) -> Void)?
    override var canBecomeKey: Bool { onKey != nil }
    override func keyDown(with event: NSEvent) { onKey?(event) }
  }

  private final class Content: NSHostingView<MenuList> {
    /// The first click picks, though the window isn't key.
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
  }

  private static weak var opened: MenuWindow?

  weak var anchor: NSView?
  private var panel: Panel?
  private var state: MenuState?

  func toggle(_ items: [MenuItem]) {
    if panel != nil { close() } else { open(items, takesKeys: true) }
  }

  /// Under a text field, which stays the one being typed in. Called again when the items change.
  func suggest(_ items: [MenuItem]) {
    close()
    open(items, takesKeys: false)
  }

  /// The field's arrow keys.
  func move(_ key: NSEvent.SpecialKey) { state?.move(key) }

  /// Runs what the arrow keys chose, if anything.
  func pickHighlighted() -> Bool {
    guard let state, let index = state.highlighted else { return false }
    pick(state.items[index])
    return true
  }

  /// Stays with its field when that scrolls.
  func follow() {
    guard let panel, let origin = origin(for: panel.frame.size) else { return }
    panel.setFrameOrigin(origin)
  }

  private func pick(_ item: MenuItem) {
    close()
    item.run()
  }

  private var place: NSRect? { anchor.flatMap { view in view.window?.convertToScreen(view.convert(view.bounds, to: nil)) } }

  private func origin(for size: NSSize) -> NSPoint? {
    guard let place, let screen = (anchor?.window?.screen ?? NSScreen.main)?.visibleFrame else { return nil }
    let below = place.minY - 4 - size.height
    return NSPoint(
      x: min(max(place.minX, screen.minX + 8), screen.maxX - size.width - 8),
      y: below >= screen.minY ? below : min(place.maxY + 4, screen.maxY - size.height))
  }

  private func open(_ items: [MenuItem], takesKeys: Bool) {
    let state = MenuState(items)
    let view = Content(rootView: MenuList(state: state) { [weak self] in self?.pick(items[$0]) })
    let size = NSSize(width: min(max(view.fittingSize.width, 180), 320), height: view.fittingSize.height)
    guard let parent = anchor?.window, let origin = origin(for: size) else { return }
    let panel = Panel(
      contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    (panel.isOpaque, panel.backgroundColor, panel.hasShadow, panel.isReleasedWhenClosed) = (false, .clear, true, false)
    (panel.level, panel.sharingType, panel.appearance) = (parent.level, parent.sharingType, parent.effectiveAppearance)
    panel.contentView = view
    panel.delegate = self
    if takesKeys {
      panel.onKey = { [weak self] event in
        if event.keyCode == 53 { self?.close() } else if let index = state.press(event) { self?.pick(items[index]) }
      }
    }
    Self.opened?.close()
    Self.opened = self
    (self.panel, self.state) = (panel, state)
    parent.addChildWindow(panel, ordered: .above)
    if takesKeys { panel.makeKeyAndOrderFront(nil) }
  }

  func close() {
    guard let panel else { return }
    (self.panel, state) = (nil, nil)
    if panel.canBecomeKey { panel.parent?.makeKey() }
    panel.parent?.removeChildWindow(panel)
    panel.orderOut(nil)
  }

  /// A click anywhere else closes it. One on its own button is left to the button.
  func windowDidResignKey(_: Notification) {
    if NSEvent.pressedMouseButtons != 0, place?.contains(NSEvent.mouseLocation) == true { return }
    close()
  }
}

@MainActor @Observable
private final class MenuState {
  let items: [MenuItem]
  var highlighted: Int?
  /// Moved by the keys, so the list has to follow.
  var reached: Int?

  init(_ items: [MenuItem]) {
    self.items = items
    reached = items.firstIndex(where: \.checked)
  }

  /// The row to run, when the key chose one.
  func press(_ event: NSEvent) -> Int? {
    switch event.specialKey {
    case .downArrow?, .upArrow?: move(event.specialKey)
    case .carriageReturn, .enter: return highlighted
    default:
      guard let typed = event.characters, !typed.isEmpty else { return nil }
      if typed == " " { return highlighted }
      let named = pickable.filter { items[$0].title.localizedLowercase.hasPrefix(typed.localizedLowercase) }
      move(to: named.first { $0 > highlighted ?? -1 } ?? named.first ?? highlighted)
    }
    return nil
  }

  func move(_ key: NSEvent.SpecialKey?) {
    let rows = pickable
    move(to: key == .downArrow ? rows.first { $0 > highlighted ?? -1 } ?? rows.first : rows.last { $0 < highlighted ?? items.count } ?? rows.last)
  }

  private var pickable: [Int] { items.indices.filter { items[$0].isPickable } }

  private func move(to row: Int?) { (highlighted, reached) = (row, row) }
}

private struct MenuList: View {
  let state: MenuState
  let pick: (Int) -> Void

  var body: some View {
    ScrollViewReader { scroll in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          ForEach(state.items.indices, id: \.self) { index in row(state.items[index], at: index).frame(height: state.items[index].height).id(index) }
        }
        .padding(5)
      }
      .scrollIndicators(.never)
      .onChange(of: state.reached, initial: true) { _, row in if let row { scroll.scrollTo(row) } }
    }
    .frame(height: min(state.items.map(\.height).reduce(10, +), 440))
    .background(Color.raised, in: .rect(cornerRadius: Radius.menu)).outline(.line, Radius.menu)
  }

  @ViewBuilder private func row(_ item: MenuItem, at index: Int) -> some View {
    switch item.kind {
    case .divider: Rectangle().fill(Color.line).frame(height: 1).padding(.horizontal, 8).frame(maxHeight: .infinity)
    case .heading:
      Text(item.title).font(.caption_).foregroundStyle(Color.mutedInk).lineLimit(1).padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.bottom, 3)
    case .action:
      Button {
        pick(index)
      } label: {
        HStack(spacing: 8) {
          if let symbol = item.symbol { Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(ink(item).opacity(0.7)).frame(width: 16) }
          Text(item.title).font(.ui).foregroundStyle(ink(item)).lineLimit(1).truncationMode(.middle)
          Spacer(minLength: 12)
          if let detail = item.detail ?? item.shortcut?.glyphs { Text(detail).font(.caption_).foregroundStyle(Color.faintInk).lineLimit(1) }
          if item.checked { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.ink) }
        }
        .padding(.horizontal, 8).frame(maxHeight: .infinity)
        .background(state.highlighted == index ? Color.muted : .clear, in: .rect(cornerRadius: Radius.menu - 5)).contentShape(.rect)
      }
      .buttonStyle(.bare).disabled(item.disabled).opacity(item.disabled ? 0.4 : 1)
      .onHover { inside in
        if inside, item.isPickable { state.highlighted = index } else if state.highlighted == index { state.highlighted = nil }
      }
      .accessibilityAddTraits(item.checked ? .isSelected : [])
    }
  }

  private func ink(_ item: MenuItem) -> Color { item.destructive ? .destructive : .ink }
}

extension KeyboardShortcut {
  fileprivate var glyphs: String {
    let signs: [(EventModifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
    return signs.filter { modifiers.contains($0.0) }.map(\.1).joined() + String(key.character).uppercased()
  }
}
