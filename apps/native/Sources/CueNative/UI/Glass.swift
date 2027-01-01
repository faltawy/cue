import SwiftUI

/// What is behind the window, blurred. macOS makes it solid when Reduce Transparency is on.
struct Backdrop: NSViewRepresentable {
  let material: NSVisualEffectView.Material

  func makeNSView(context _: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    (view.material, view.blendingMode, view.state) = (material, .behindWindow, .active)
    return view
  }
  func updateNSView(_: NSVisualEffectView, context _: Context) {}
}

extension View {
  /// A side panel: a sheet of glass beside the page. Only the panels and the small window are glass; the page and its
  /// controls stay solid.
  func panel() -> some View {
    glass(shadow: 8)
      .padding(Column.gap)
  }

  func glass(shadow: Double, solid: Double = 0.85) -> some View {
    background(Color.sidebar.opacity(solid)).background(Backdrop(material: .sidebar)).clipShape(.rect(cornerRadius: Radius.xl2))
      .outline(.sidebarBorder, Radius.xl2)
      .background {
        RoundedRectangle(cornerRadius: Radius.xl2).fill(Color.background).shadow(color: .black.opacity(0.12), radius: shadow, y: shadow / 4)
      }
  }

  /// Level with the window's buttons, and with the header of the page beside it.
  func panelHeader() -> some View { frame(height: 36).padding(.horizontal, 8).padding(.bottom, 8) }

  /// The top of a page. Under the tabs it has no line, because theirs is the edge.
  @ViewBuilder func pageHeader(_ tabs: Tabs) -> some View {
    if tabs.several { frame(height: 52) } else { frame(height: 52).hairline(.bottom) }
  }

  /// Themes keep the chosen row close to the panel's colour, too close to see on glass, so it gets a little ink as well.
  func sidebarRow(selected: Bool, hovering: Bool) -> some View {
    background {
      RoundedRectangle(cornerRadius: Radius.md).fill(Color.sidebarAccent.opacity(selected ? 1 : hovering ? 0.5 : 0))
        .overlay { RoundedRectangle(cornerRadius: Radius.md).fill(Color.sidebarAccentForeground.opacity(selected ? 0.05 : 0)) }
    }
    .contentShape(.rect)
  }

  /// Around what is being typed in.
  func focusRing(_ focused: Bool, _ radius: Double) -> some View {
    overlay {
      RoundedRectangle(cornerRadius: radius + 3).strokeBorder(Color.ring.opacity(focused ? 0.35 : 0), lineWidth: 3).padding(-3).allowsHitTesting(
        false)
    }
    .motion(.hover, value: focused)
  }

  func outline(_ color: Color, _ radius: Double) -> some View { overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(color) } }
}
