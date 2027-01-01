import SwiftUI

struct CueButton: ButtonStyle {
  enum Kind { case primary, secondary, ghost, destructive }
  var kind = Kind.secondary
  var icon = false

  func makeBody(configuration: Configuration) -> some View { Label(kind: kind, icon: icon, configuration: configuration) }

  private struct Label: View {
    let kind: Kind
    let icon: Bool
    let configuration: Configuration
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    var body: some View {
      configuration.label
        .font(.uiMedium).lineLimit(1).fixedSize()
        .padding(.horizontal, icon ? 0 : 10).frame(width: icon ? 28 : nil, height: 28)
        .foregroundStyle(ink)
        .background(fill, in: .rect(cornerRadius: Radius.md)).outline(edge, Radius.md)
        .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
        .contentShape(.rect).pointerStyle(enabled ? .link : nil)
        .onHover { hovering = $0 }
        .motion(.hover, value: hovering)
    }

    private var ink: Color {
      switch kind {
      case .primary: .primaryForeground
      case .secondary: hovering ? .accentForeground : .foreground
      case .ghost: hovering ? .accentForeground : .mutedForeground
      case .destructive: .destructive
      }
    }
    private var edge: Color {
      switch kind {
      case .primary, .ghost: .clear
      case .secondary: scheme == .dark ? .input : .border
      case .destructive: .destructive.opacity(0.4)
      }
    }
    private var fill: Color {
      switch kind {
      case .primary: .primary.opacity(hovering ? 0.9 : 1)
      case .secondary: hovering ? .accent : .field(scheme)
      case .ghost: hovering ? .accent : .clear
      case .destructive: .destructive.opacity(hovering ? 0.1 : 0)
      }
    }
  }
}

/// For whatever brings its own look, such as a row. The hand says it can be clicked.
struct BareButton: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View { Label(configuration: configuration) }

  private struct Label: View {
    let configuration: Configuration
    @Environment(\.isEnabled) private var enabled
    var body: some View {
      configuration.label.opacity(configuration.isPressed ? 0.7 : 1).contentShape(.rect).pointerStyle(enabled ? .link : nil)
    }
  }
}

extension ButtonStyle where Self == BareButton {
  static var bare: BareButton { BareButton() }
}

extension ButtonStyle where Self == CueButton {
  static func cue(_ kind: CueButton.Kind) -> CueButton { CueButton(kind: kind) }
  static var cueIcon: CueButton { CueButton(kind: .ghost, icon: true) }
}

/// The system's switch is glass on this macOS; this one is ink.
struct CueSwitch: ToggleStyle {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      Capsule().fill(configuration.isOn ? Color.primary : .input).frame(width: 34, height: 20)
        .overlay(alignment: configuration.isOn ? .trailing : .leading) {
          Circle().fill(configuration.isOn ? Color.primaryForeground : scheme == .dark ? .foreground : .background).shadow(
            color: .black.opacity(0.15), radius: 1, y: 0.5
          ).padding(2)
        }
        .contentShape(.capsule).motion(.layout, value: configuration.isOn)
    }
    .buttonStyle(.bare).opacity(enabled ? 1 : 0.5).accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
  }
}

struct IconButton: View {
  let label: String
  let symbol: String
  var action: () -> Void

  init(_ label: String, _ symbol: String, action: @escaping () -> Void) { (self.label, self.symbol, self.action) = (label, symbol, action) }

  var body: some View {
    Button(action: action) { Image(systemName: symbol).font(.system(size: 13)) }.buttonStyle(.cueIcon).help(label).accessibilityLabel(label)
  }
}

struct Chip: View {
  let text: String
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Text(text).font(.label).foregroundStyle(hovering ? Color.foreground : .mutedForeground).lineLimit(1).fixedSize()
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(hovering ? Color.accent : .clear, in: .rect(cornerRadius: Radius.md)).outline(.border, Radius.md).motion(.hover, value: hovering)
    }
    .buttonStyle(.bare).onHover { hovering = $0 }
  }
}

struct SearchField: View {
  let prompt: String
  var height = 32.0
  @Binding var text: String
  var focus: FocusState<Bool>.Binding

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.mutedForeground)
      TextField(text: $text, prompt: Text(prompt).foregroundStyle(Color.mutedForeground)) { EmptyView() }.textFieldStyle(.plain).font(.ui)
        .focused(focus)
      if !text.isEmpty {
        Button("Clear", systemImage: "xmark") { text = "" }.labelStyle(.iconOnly).buttonStyle(.bare).foregroundStyle(Color.mutedForeground).font(
          .system(size: 10))
      }
    }
    .padding(.horizontal, 10).frame(height: height)
    .background(Color.card, in: .rect(cornerRadius: Radius.md)).outline(focus.wrappedValue ? .foreground : .border, Radius.md).motion(
      .hover, value: focus.wrappedValue)
  }
}

struct Segmented<Value: Hashable>: View {
  let options: [(value: Value, label: String)]
  @Binding var selection: Value
  /// The option with something new behind it.
  var news: Value?
  /// Only words, where a box would be one too many.
  var plain = false
  /// The highlight slides from one option to the next.
  @Namespace private var pill
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    HStack(spacing: plain ? 14 : 0) {
      ForEach(options, id: \.value) { option in
        let selected = option.value == selection
        Button {
          selection = option.value
        } label: {
          HStack(spacing: 6) {
            Text(option.label).font(.uiMedium).foregroundStyle(selected ? Color.foreground : .mutedForeground)
            if option.value == news { Circle().fill(Color.primary).frame(width: 6, height: 6).accessibilityLabel("New") }
          }
          .padding(.horizontal, plain ? 0 : 10).frame(height: 24)
          .background {
            if selected, !plain {
              RoundedRectangle(cornerRadius: Radius.sm).fill(scheme == .dark ? Color.input : .background).shadow(
                color: .black.opacity(0.12), radius: 1.5, y: 0.5
              )
              .matchedGeometryEffect(id: "selected", in: pill)
            }
          }
          .contentShape(.rect)
        }
        .buttonStyle(.bare).accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
    .padding(2).background(plain ? .clear : Color.muted, in: .rect(cornerRadius: Radius.md)).fixedSize().motion(.layout, value: selection)
  }
}

struct LiveDot: View {
  /// While something is being recorded.
  var pulses = false
  @Environment(\.accessibilityReduceMotion) private var still
  var body: some View { Dot(pulses: pulses && !still).frame(width: 7, height: 7) }

  /// A layer, because SwiftUI would redraw all through the call; macOS animates this one by itself.
  private struct Dot: NSViewRepresentable {
    let pulses: Bool

    func makeNSView(context _: Context) -> NSView {
      let view = NSView()
      view.wantsLayer = true
      view.layer?.cornerRadius = 3.5
      return view
    }

    func updateNSView(_ view: NSView, context: Context) {
      view.layer?.backgroundColor = Color.destructive.resolve(in: context.environment).cgColor
      guard pulses else {
        view.layer?.removeAllAnimations()
        return
      }
      guard view.layer?.animation(forKey: "pulse") == nil else { return }
      let pulse = CABasicAnimation(keyPath: "opacity")
      (pulse.fromValue, pulse.toValue, pulse.duration) = (1, 0.5, 1.2)
      (pulse.autoreverses, pulse.repeatCount, pulse.isRemovedOnCompletion) = (true, .infinity, false)
      pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      view.layer?.add(pulse, forKey: "pulse")
    }
  }
}

struct Notice: View {
  let text: String
  var close: (() -> Void)?
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Image(systemName: "exclamationmark.circle").font(.system(size: 12)).foregroundStyle(Color.mutedForeground)
      Text(text).font(.ui).foregroundStyle(Color.mutedForeground).textSelection(.enabled)
      Spacer(minLength: 0)
      if let close { IconButton("Close", "xmark", action: close).padding(.vertical, -6).padding(.trailing, -6) }
    }
    .padding(.horizontal, 10).padding(.vertical, 6).background(Color.card, in: .rect(cornerRadius: Radius.md)).outline(.border, Radius.md)
  }
}

struct EmptyState: View {
  let title: String
  let text: String
  var body: some View {
    VStack(spacing: 4) {
      Text(title).font(.title_).foregroundStyle(Color.foreground)
      Text(text).font(.ui).foregroundStyle(Color.mutedForeground).multilineTextAlignment(.center)
    }
    .frame(maxWidth: 340).frame(maxWidth: .infinity, maxHeight: .infinity).padding(24)
  }
}

struct FieldChrome: ViewModifier {
  let focused: Bool
  @Environment(\.colorScheme) private var scheme

  func body(content: Content) -> some View {
    content.textFieldStyle(.plain).font(.ui).foregroundStyle(Color.foreground).padding(.horizontal, 10).frame(minHeight: 32)
      .background(Color.field(scheme), in: .rect(cornerRadius: Radius.md)).outline(focused ? .ring : .input, Radius.md)
      .focusRing(focused, Radius.md)
  }
}
