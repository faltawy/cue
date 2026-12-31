import SwiftUI

/// A list of words, like shadcn's combobox with chips: each is a chip, and the ones already known are offered while
/// typing. Return or a comma adds; ← goes to the chips, where ⌫ takes one out.
struct TagField: View {
  let prompt: String
  let known: [String]
  /// Whether words that aren't known can be added too.
  var anything = true
  @Binding var tags: [String]
  @State private var text = ""
  @State private var chosen: Int?
  @State private var menu = MenuWindow()
  @FocusState private var typing: Bool

  var body: some View {
    Flow(spacing: 6) {
      ForEach(Array(tags.enumerated()), id: \.element) { index, tag in
        TagChip(text: tag, chosen: index == chosen) { remove(index) }.onTapGesture { (typing, chosen) = (true, index) }
      }
      TextField(text: $text, prompt: Text(tags.isEmpty || !anything ? prompt : "Add another").foregroundStyle(Color.mutedForeground)) { EmptyView() }
        .textFieldStyle(.plain).font(.ui).foregroundStyle(Color.foreground).focused($typing).frame(minWidth: 120).frame(height: 24)
        .padding(.horizontal, 4)
        .onSubmit { if !menu.pickHighlighted() { add(text) } }
        .onKeyPress(.leftArrow) { go(-1) }
        .onKeyPress(.rightArrow) { go(1) }
        .onKeyPress(.downArrow) { move(.downArrow) }
        .onKeyPress(.upArrow) { move(.upArrow) }
        // A Mac's ⌫ sends the second of these.
        .onKeyPress(keys: [.delete, "\u{7F}", .deleteForward]) { _ in takeOut() }
        .onExitCommand {
          menu.close()
          chosen = nil
        }
    }
    .padding(.horizontal, 6).padding(.vertical, 5).modifier(TagChrome(focused: typing))
    .background { MenuAnchor(menu: menu) }
    .contentShape(.rect).pointerStyle(.horizontalText).onTapGesture { (typing, chosen) = (true, nil) }
    .onChange(of: text) {
      if text.contains(where: Self.separates) { add(text) }
      if !text.isEmpty { chosen = nil }
      suggest()
    }
    .onChange(of: tags) { suggest() }
    .onChange(of: typing) {
      if typing { return }
      add(text)
      chosen = nil
      menu.close()
    }
    .onGeometryChange(for: CGRect.self) {
      $0.frame(in: .global)
    } action: { _ in
      menu.follow()
    }
    .onDisappear { menu.close() }
  }

  nonisolated static func separates(_ character: Character) -> Bool { ",،\n".contains(character) }

  /// The words in a typed or pasted text that aren't there yet.
  nonisolated static func new(in text: String, besides tags: [String]) -> [String] {
    var seen = Set(tags.map { $0.lowercased() })
    return text.split(whereSeparator: separates).map { $0.trimmingCharacters(in: .whitespaces) }.filter {
      !$0.isEmpty && seen.insert($0.lowercased()).inserted
    }
  }

  private func add(_ text: String) {
    let new = Self.new(in: text, besides: tags)
    tags += anything ? new : new.compactMap { word in known.first { $0.localizedCaseInsensitiveCompare(word) == .orderedSame } }
    self.text = ""
  }

  private func remove(_ index: Int) {
    guard tags.indices.contains(index) else { return }
    tags.remove(at: index)
    chosen = nil
  }

  private func suggest() {
    guard typing, chosen == nil else { return menu.close() }
    let typed = text.trimmingCharacters(in: .whitespaces)
    let rest = Self.new(in: known.joined(separator: ","), besides: tags)
    let matches = (typed.isEmpty ? rest : rest.filter { $0.localizedStandardContains(typed) }).prefix(8)
    var items = matches.map { name in MenuItem(title: name) { add(name) } }
    if anything, !items.isEmpty { items.insert(.heading("From your meetings"), at: 0) }
    if anything, !typed.isEmpty, !Self.new(in: typed, besides: tags + matches).isEmpty {
      items += (items.isEmpty ? [] : [.divider]) + [MenuItem(title: "Add “\(typed)”", symbol: "plus") { add(typed) }]
    }
    if items.isEmpty { menu.close() } else { menu.suggest(items) }
  }

  private func move(_ key: NSEvent.SpecialKey) -> KeyPress.Result {
    if menu.isOpen { menu.move(key) } else { suggest() }
    return .handled
  }

  /// Between the chips, and back into the text after the last one.
  private func go(_ step: Int) -> KeyPress.Result {
    guard text.isEmpty, !tags.isEmpty, chosen != nil || step < 0 else { return .ignored }
    let next = (chosen ?? tags.count) + step
    chosen = next >= tags.count ? nil : max(0, next)
    menu.close()
    return .handled
  }

  /// The first ⌫ chooses the last chip, and the next one takes it out.
  private func takeOut() -> KeyPress.Result {
    guard text.isEmpty, !tags.isEmpty else { return .ignored }
    guard let index = chosen else { return go(-1) }
    tags.remove(at: index)
    chosen = tags.isEmpty ? nil : min(index, tags.count - 1)
    return .handled
  }
}

private struct TagChrome: ViewModifier {
  let focused: Bool
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    content.frame(maxWidth: .infinity, alignment: .leading).background(Color.field(scheme), in: .rect(cornerRadius: Radius.md))
      .outline(focused ? .ring : .input, Radius.md).focusRing(focused, Radius.md)
  }
}

private struct TagChip: View {
  let text: String
  let chosen: Bool
  let remove: () -> Void
  @State private var hovering = false

  var body: some View {
    HStack(spacing: 5) {
      Text(text).font(.labelMedium).lineLimit(1)
      Button(action: remove) { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).opacity(hovering || chosen ? 1 : 0.5) }
        .buttonStyle(.bare).accessibilityLabel("Remove \(text)")
    }
    .foregroundStyle(chosen ? Color.primaryForeground : .secondaryForeground).padding(.leading, 8).padding(.trailing, 7).frame(height: 24)
    .background(chosen ? Color.primary : .secondary, in: .rect(cornerRadius: Radius.sm)).contentShape(.rect).onHover { hovering = $0 }
  }
}

/// Puts things side by side, and on a new line when there is no room left.
struct Flow: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
    let places = places(subviews, in: proposal.width ?? .infinity)
    return CGSize(width: places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
    for (view, place) in zip(subviews, places(subviews, in: bounds.width)) {
      view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
    }
  }

  private func places(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
    var next = CGPoint.zero
    var lowest: CGFloat = 0
    return subviews.map { view in
      var size = view.sizeThatFits(.unspecified)
      if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
      if next.x > 0, next.x + size.width > width { next = CGPoint(x: 0, y: lowest + spacing) }
      defer { (next.x, lowest) = (next.x + size.width + spacing, max(lowest, next.y + size.height)) }
      return CGRect(origin: next, size: size)
    }
  }
}
