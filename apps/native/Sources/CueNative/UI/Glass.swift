import SwiftUI

/// Corners. A shape inside another is rounder by less, so the two curves stay parallel.
enum Radius {
  static let control = 9.0
  static let segment = 7.0
  static let field = 11.0
  static let menu = 12.0
  static let card = 14.0
  static let composer = 20.0
  static let capsule = 20.0
  static let panel = 18.0
}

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
    background(Color.panel).background(Backdrop(material: .sidebar)).clipShape(.rect(cornerRadius: Radius.panel))
      .overlay {
        RoundedRectangle(cornerRadius: Radius.panel)
          .strokeBorder(LinearGradient(colors: [.shine, .shine.opacity(0.3)], startPoint: .top, endPoint: .bottom))
      }
      .background { RoundedRectangle(cornerRadius: Radius.panel).fill(Color.page).shadow(color: .black.opacity(0.12), radius: 8, y: 2) }
      .padding(Column.gap)
  }

  /// Level with the window's buttons, and with the header of the page beside it.
  func panelHeader() -> some View { frame(height: 36).padding(.horizontal, 8).padding(.bottom, 8) }

  func outline(_ color: Color, _ radius: Double) -> some View { overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(color) } }
}
