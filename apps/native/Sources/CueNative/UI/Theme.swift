import AppKit
import CoreText
import SwiftUI

/// Cue's colours: ink on warm paper, and the same two turned around in the dark. Colour is only for what is live, what
/// can't be taken back, and telling voices apart.
extension Color {
  static let ink = token(0x04080B, 0xF4F3F0)
  static let mutedInk = token(0x4D5556, 0xA4ABAC)
  static let faintInk = token(0x6A7172, 0x848C8E)
  // Tints of the ink, so they look right on any part of the glass.
  static let muted = ink.opacity(0.06)
  static let pressed = ink.opacity(0.11)
  static let line = ink.opacity(0.12)
  static let fieldLine = ink.opacity(0.22)
  static let primaryFill = token(0x0C1217, 0xFEFDFA)
  static let onPrimary = token(0xFEFDFA, 0x0C1217)
  static let page = token(0xFEFDFA, 0x0C1217)
  static let card = token(0xFFFFFF, 0x182128)
  static let raised = token(0xFFFFFF, 0x232D35)
  /// Over the blur of a side panel: enough for reading, with a little of what is behind still showing.
  static let panel = token(0xF8F6F1, 0x10171D, opacity: (0.84, 0.86))
  /// The light along a pane of glass's upper edge.
  static let shine = token(0xFFFFFF, 0xFFFFFF, opacity: (0.9, 0.14))
  static let live = token((0.62, 0.21, 25), (0.66, 0.20, 25))
  static let destructive = token((0.53, 0.20, 27), (0.68, 0.19, 27))
  static let speakers = [
    token((0.50, 0.09, 250), (0.75, 0.08, 250)), token((0.50, 0.08, 165), (0.75, 0.08, 165)), token((0.52, 0.09, 70), (0.77, 0.08, 70)),
    token((0.50, 0.09, 300), (0.75, 0.08, 300)), token((0.51, 0.10, 30), (0.75, 0.09, 30)), token((0.50, 0.08, 125), (0.75, 0.07, 125)),
  ]

  private static func token(_ light: Int, _ dark: Int, opacity: (Double, Double) = (1, 1)) -> Color {
    func color(_ hex: Int) -> NSColor {
      NSColor(srgbRed: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
    }
    return dynamic(color(light).withAlphaComponent(opacity.0), color(dark).withAlphaComponent(opacity.1))
  }

  private static func token(_ light: (Double, Double, Double), _ dark: (Double, Double, Double)) -> Color { dynamic(oklch(light), oklch(dark)) }

  private static func dynamic(_ light: NSColor, _ dark: NSColor) -> Color {
    Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
  }

  private static func oklch(_ value: (Double, Double, Double)) -> NSColor {
    let (l, c, h) = (value.0, value.1, value.2 * .pi / 180)
    let (a, b) = (c * cos(h), c * sin(h))
    let (x, y, z) = (
      pow(l + 0.3963377774 * a + 0.2158037573 * b, 3), pow(l - 0.1055613458 * a - 0.0638541728 * b, 3),
      pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
    )
    func srgb(_ v: Double) -> Double { v <= 0.0031308 ? max(0, 12.92 * v) : min(1, 1.055 * pow(v, 1 / 2.4) - 0.055) }
    return NSColor(
      srgbRed: srgb(4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z), green: srgb(-1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z),
      blue: srgb(-0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z), alpha: 1)
  }
}

/// The files that ship with the app.
let resources: URL = {
  #if DEBUG
    URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Resources")
  #else
    Bundle.main.resourceURL!
  #endif
}()

/// Inter for Latin, IBM Plex Sans Arabic for Arabic, in Cue's type scale.
enum Typeface {
  static func register() {
    let folder = resources.appending(path: "Fonts")
    for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
      CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil)
    }
  }

  enum Weight: String { case regular = "Regular", medium = "Medium", semibold = "SemiBold" }

  static func font(_ size: CGFloat, _ weight: Weight = .regular) -> NSFont {
    let arabic = NSFontDescriptor(name: "IBMPlexSansArabic-\(weight.rawValue)", size: size)
    let inter = NSFontDescriptor(name: "Inter-\(weight.rawValue)", size: size).addingAttributes([.cascadeList: [arabic]])
    return NSFont(descriptor: inter, size: size) ?? .systemFont(ofSize: size)
  }
}

extension Font {
  private static func cue(_ size: CGFloat, _ weight: Typeface.Weight = .regular) -> Font { Font(Typeface.font(size, weight)) }
  static let caption_ = cue(11.5)
  static let captionMedium = cue(11.5, .medium)
  static let label = cue(12)
  static let labelMedium = cue(12, .medium)
  static let ui = cue(13)
  static let uiMedium = cue(13, .medium)
  static let strong = cue(13.5, .semibold)
  static let reading = cue(14)
  static let title_ = cue(15, .semibold)
  static let pageTitle = cue(20, .semibold)
}

/// Decided by the first letter, like the Unicode paragraph rule.
func isRightToLeft(_ text: String) -> Bool {
  guard let first = text.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
  return (0x0590...0x08FF).contains(first.value) || (0xFB1D...0xFEFC).contains(first.value)
}

extension View {
  /// Lays the view out the way its text reads, whatever the app's language.
  func direction(of text: String) -> some View {
    frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
      .environment(\.layoutDirection, isRightToLeft(text) ? .rightToLeft : .leftToRight)
  }

  func hairline(_ edge: Edge) -> some View {
    overlay(
      alignment: Alignment(
        horizontal: edge == .leading ? .leading : edge == .trailing ? .trailing : .center,
        vertical: edge == .top ? .top : edge == .bottom ? .bottom : .center)
    ) {
      Rectangle().fill(Color.line).frame(width: edge == .leading || edge == .trailing ? 1 : nil, height: edge == .top || edge == .bottom ? 1 : nil)
    }
  }
}
