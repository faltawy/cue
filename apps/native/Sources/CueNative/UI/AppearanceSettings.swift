import SwiftUI

struct AppearanceSettings: View {
  @Bindable var settings: Settings

  var body: some View {
    SettingRow(title: "Light or dark", detail: "System follows your Mac.", beside: true) {
      Segmented(options: Settings.Appearance.allCases.map { ($0, $0.rawValue.capitalizedFirst) }, selection: $settings.appearance)
    }
    IconPicker(settings: settings)
    VStack(alignment: .leading, spacing: 10) {
      SettingHeading(title: "Theme", detail: "The colours and corners of everything. Each has a light and a dark side.")
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 12)], spacing: 14) {
        ForEach(Theme.builtIn) { theme in ThemeCard(theme: theme, selected: settings.theme == theme.id) { settings.theme = theme.id } }
        ThemeCard(theme: own, selected: isOwn) { useOwn() }
      }
    }
    if isOwn {
      VStack(alignment: .leading, spacing: 8) {
        SettingHeading(
          title: "Your own theme",
          detail: "Paste any theme made for shadcn/ui, such as one from tweakcn.com, or change the values here. You see it at once.")
        ThemeEditor(css: $settings.ownTheme)
        if Theme(id: Theme.own, css: settings.ownTheme) == nil {
          Notice(text: "There are no colours in this yet, so Cue keeps its own. A theme starts with “:root { --background: …”.")
        }
      }
      .transition(.opacity)
    }
  }

  private var isOwn: Bool { settings.theme == Theme.own }
  private var own: Theme { Theme(id: Theme.own, css: settings.ownTheme) ?? Theme(id: Theme.own, css: settings.look.css) ?? .cue }

  /// The first time, it starts as a copy of the theme in use.
  private func useOwn() {
    if settings.ownTheme.isEmpty { settings.ownTheme = settings.look.css }
    settings.theme = Theme.own
  }
}

private struct ThemeEditor: View {
  @Binding var css: String
  @FocusState private var typing: Bool
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    TextEditor(text: $css).font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.foreground).scrollContentBackground(.hidden)
      .focused($typing).padding(8).frame(height: 260).background(Color.field(scheme), in: .rect(cornerRadius: Radius.md))
      .outline(typing ? .ring : .input, Radius.md).focusRing(typing, Radius.md).environment(\.layoutDirection, .leftToRight)
  }
}

/// A theme's own colours, as a tiny Cue window.
private struct ThemeCard: View {
  let theme: Theme
  let selected: Bool
  let choose: () -> Void
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Button(action: choose) {
      VStack(alignment: .leading, spacing: 6) {
        preview.frame(height: 76).clipShape(.rect(cornerRadius: Radius.lg)).outline(selected ? .primary : .border, Radius.lg)
          .focusRing(selected, Radius.lg)
        HStack(spacing: 4) {
          Text(theme.name).font(selected ? .labelMedium : .label).foregroundStyle(selected ? Color.foreground : .mutedForeground)
          if selected { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.foreground) }
        }
      }
    }
    .buttonStyle(.bare).accessibilityLabel(theme.name).accessibilityAddTraits(selected ? .isSelected : [])
  }

  private var preview: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 5) {
        bar(.sidebarForeground, 18)
        bar(.mutedForeground, 22)
        bar(.mutedForeground, 14)
        Spacer(minLength: 0)
      }
      .padding(8).frame(width: 40, alignment: .leading).frame(maxHeight: .infinity).background(color(.sidebar))
      VStack(alignment: .leading, spacing: 5) {
        bar(.foreground, 40)
        bar(.mutedForeground, 52)
        Spacer(minLength: 0)
        HStack(spacing: 4) {
          RoundedRectangle(cornerRadius: theme.radius * 0.4).fill(color(.primary)).frame(width: 28, height: 13)
          RoundedRectangle(cornerRadius: theme.radius * 0.4).fill(color(.secondary)).strokeBorder(color(.border)).frame(width: 22, height: 13)
        }
      }
      .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(color(.background))
    }
  }

  private func bar(_ token: Theme.Token, _ width: Double) -> some View { Capsule().fill(color(token)).frame(width: width, height: 4) }
  private func color(_ token: Theme.Token) -> Color { Color(nsColor: theme.color(token, dark: scheme == .dark)) }
}
