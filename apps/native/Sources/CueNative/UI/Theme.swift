import AppKit
import Observation
import SwiftUI

/// Cue's look, as the design tokens of shadcn/ui: a theme is one of its CSS files, so any made for it works here too.
struct Theme: Identifiable, Equatable {
  /// What each one colours is described at ui.shadcn.com/docs/theming. The voices are Cue's own, to tell people apart.
  enum Token: String, CaseIterable {
    case background, foreground, card, popover, primary, secondary, muted, accent, destructive, border, input, ring, sidebar
    case cardForeground = "card-foreground"
    case popoverForeground = "popover-foreground"
    case primaryForeground = "primary-foreground"
    case secondaryForeground = "secondary-foreground"
    case mutedForeground = "muted-foreground"
    case accentForeground = "accent-foreground"
    case sidebarForeground = "sidebar-foreground"
    case sidebarAccent = "sidebar-accent"
    case sidebarAccentForeground = "sidebar-accent-foreground"
    case sidebarBorder = "sidebar-border"
    case voice1 = "voice-1"
    case voice2 = "voice-2"
    case voice3 = "voice-3"
    case voice4 = "voice-4"
    case voice5 = "voice-5"
    case voice6 = "voice-6"

    static let voices: [Token] = [.voice1, .voice2, .voice3, .voice4, .voice5, .voice6]

    /// What an older theme, or a short one, uses in its place.
    fileprivate var standIn: Token? {
      switch self {
      case .sidebar: .background
      case .sidebarForeground, .cardForeground, .popoverForeground: .foreground
      case .sidebarAccent: .accent
      case .sidebarAccentForeground: .accentForeground
      case .sidebarBorder: .border
      case .card, .popover: .background
      default: nil
      }
    }
  }

  static let own = "own"

  let id: String
  let css: String
  private var light: [Token: NSColor] = [:]
  private var dark: [Token: NSColor] = [:]
  /// In points. The corners of everything follow from it.
  private(set) var radius = 10.0

  var name: String { id == Self.own ? "Your own" : id.capitalizedFirst }

  func color(_ token: Token, dark isDark: Bool) -> NSColor {
    if let own = (isDark ? dark : light)[token] ?? light[token] { return own }
    if let standIn = token.standIn, light[standIn] != nil { return color(standIn, dark: isDark) }
    return self.id == Theme.cue.id ? .magenta : Theme.cue.color(token, dark: isDark)
  }

  /// Nil when there are no colours in it.
  init?(id: String, css: String) {
    (self.id, self.css) = (id, css)
    let css = css.replacing(#//\*.*?\*//#.dotMatchesNewlines(), with: "")
    var values: (light: [String: String], dark: [String: String]) = ([:], [:])
    for block in css.matches(of: #/([^{}]*)\{([^{}]*)\}/#) {
      let pairs = block.2.split(separator: ";").compactMap { line -> (String, String)? in
        guard let pair = line.wholeMatch(of: #/\s*--([\w-]+)\s*:\s*(.+?)\s*/#.dotMatchesNewlines()) else { return nil }
        return (String(pair.1), String(pair.2))
      }
      if block.1.contains(".dark") {
        values.dark.merge(pairs) { $1 }
      } else if block.1.contains(":root") {
        values.light.merge(pairs) { $1 }
      }
    }
    light = Self.colors(values.light)
    dark = Self.colors(values.light.merging(values.dark) { $1 })
    if let size = values.light["radius"]?.wholeMatch(of: #/([\d.]+)(rem|px)?/#), let number = Double(size.1) {
      radius = min(size.2 == "px" ? number : number * 16, 24)
    }
    if light.isEmpty { return nil }
  }

  private static func colors(_ values: [String: String]) -> [Token: NSColor] {
    Token.allCases.reduce(into: [:]) { colors, token in
      var value = values[token.rawValue]
      // One token can be another: var(--primary).
      for _ in 0..<4 { if let name = value?.wholeMatch(of: #/var\(--([\w-]+)\)/#) { value = values[String(name.1)] } }
      colors[token] = value.flatMap(NSColor.init(css:))
    }
  }

  static let cue = load("cue")!
  static let builtIn =
    [cue] + ["neutral", "stone", "zinc", "mauve", "olive", "mist", "taupe", "blue", "green", "orange", "rose", "violet"].compactMap(load)

  private static func load(_ name: String) -> Theme? {
    (try? String(contentsOf: resources.appending(path: "Themes/\(name).css"), encoding: .utf8)).flatMap { Theme(id: name, css: $0) }
  }
}

extension NSColor {
  /// As CSS writes them: oklch(), hsl(), rgb(), #hex, and the bare "240 10% 4%" of older shadcn themes.
  convenience init?(css: String) {
    let text = css.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if let hex = text.wholeMatch(of: #/#([0-9a-f]{3,8})/#)?.1 {
      let digits = hex.count < 6 ? hex.map { "\($0)\($0)" }.joined() : String(hex)
      guard digits.count == 6 || digits.count == 8, let number = UInt32(digits.padding(toLength: 8, withPad: "f", startingAt: 0), radix: 16) else {
        return nil
      }
      func part(_ shift: UInt32) -> Double { Double(number >> shift & 0xFF) / 255 }
      self.init(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
      return
    }
    guard let call = text.wholeMatch(of: #/(?:(oklch|hsla?|rgba?)\()?([^()]+)\)?/#) else { return nil }
    let parts = call.2.split { " ,/".contains($0) }.map { part -> (value: Double, percent: Bool)? in
      let number = part.prefix { "+-.0123456789".contains($0) }
      return Double(number).map { ($0, part.hasSuffix("%")) }
    }
    guard (3...4).contains(parts.count), let a = parts[0], let b = parts[1], let c = parts[2] else { return nil }
    let alpha = parts.count == 4 ? parts[3].map { $0.percent ? $0.value / 100 : $0.value } ?? 1 : 1
    switch call.1 {
    case "oklch":
      self.init(lightness: a.percent ? a.value / 100 : a.value, chroma: b.percent ? b.value * 0.004 : b.value, hue: c.value, alpha: alpha)
    case "rgb", "rgba":
      let parts = [a, b, c].map { $0.percent ? $0.value / 100 : $0.value / 255 }
      self.init(srgbRed: parts[0], green: parts[1], blue: parts[2], alpha: alpha)
    default:
      guard b.percent, c.percent else { return nil }
      let (saturation, light) = (b.value / 100, c.value / 100)
      func part(_ n: Double) -> Double {
        let k = (n + a.value / 30).truncatingRemainder(dividingBy: 12)
        return light - saturation * min(light, 1 - light) * max(-1, min(k - 3, 9 - k, 1))
      }
      self.init(srgbRed: part(0), green: part(8), blue: part(4), alpha: alpha)
    }
  }

  private convenience init(lightness l: Double, chroma: Double, hue: Double, alpha: Double) {
    let (a, b) = (chroma * cos(hue * .pi / 180), chroma * sin(hue * .pi / 180))
    let (x, y, z) = (
      pow(l + 0.3963377774 * a + 0.2158037573 * b, 3), pow(l - 0.1055613458 * a - 0.0638541728 * b, 3),
      pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)
    )
    func srgb(_ v: Double) -> Double { v <= 0.0031308 ? max(0, 12.92 * v) : min(1, 1.055 * pow(v, 1 / 2.4) - 0.055) }
    self.init(
      srgbRed: srgb(4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z), green: srgb(-1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z),
      blue: srgb(-0.0041960863 * x - 0.7034186147 * y + 1.7076147010 * z), alpha: alpha)
  }
}

/// The theme everything is drawn with. Views that use a colour are drawn again when it changes.
@MainActor @Observable
final class Look {
  static let current = Look()
  var theme = Theme.cue

  fileprivate func color(_ token: Theme.Token) -> Color {
    let theme = theme
    return Color(nsColor: NSColor(name: nil) { theme.color(token, dark: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua) })
  }
}

/// Named as in shadcn/ui.
@MainActor
extension Color {
  static var background: Color { Look.current.color(.background) }
  static var foreground: Color { Look.current.color(.foreground) }
  static var card: Color { Look.current.color(.card) }
  static var cardForeground: Color { Look.current.color(.cardForeground) }
  static var popover: Color { Look.current.color(.popover) }
  static var popoverForeground: Color { Look.current.color(.popoverForeground) }
  static var primary: Color { Look.current.color(.primary) }
  static var primaryForeground: Color { Look.current.color(.primaryForeground) }
  static var secondary: Color { Look.current.color(.secondary) }
  static var secondaryForeground: Color { Look.current.color(.secondaryForeground) }
  static var muted: Color { Look.current.color(.muted) }
  static var mutedForeground: Color { Look.current.color(.mutedForeground) }
  static var accent: Color { Look.current.color(.accent) }
  static var accentForeground: Color { Look.current.color(.accentForeground) }
  static var destructive: Color { Look.current.color(.destructive) }
  static var border: Color { Look.current.color(.border) }
  static var input: Color { Look.current.color(.input) }
  static var ring: Color { Look.current.color(.ring) }
  static var sidebar: Color { Look.current.color(.sidebar) }
  static var sidebarForeground: Color { Look.current.color(.sidebarForeground) }
  static var sidebarAccent: Color { Look.current.color(.sidebarAccent) }
  static var sidebarAccentForeground: Color { Look.current.color(.sidebarAccentForeground) }
  static var sidebarBorder: Color { Look.current.color(.sidebarBorder) }

  /// Fields and outlined buttons: the page itself in the light, a little lighter than it in the dark.
  static func field(_ scheme: ColorScheme) -> Color { scheme == .dark ? .input.opacity(0.3) : .background }

  static func voice(_ number: Int) -> Color {
    let voices = Theme.Token.voices
    return Look.current.color(voices[((number - 1) % voices.count + voices.count) % voices.count])
  }
}

/// Corners, on shadcn's scale. A shape inside another is rounder by less, so the two curves stay parallel.
@MainActor
enum Radius {
  static var sm: Double { Look.current.theme.radius * 0.6 }
  static var md: Double { Look.current.theme.radius * 0.8 }
  static var lg: Double { Look.current.theme.radius }
  static var xl: Double { Look.current.theme.radius * 1.4 }
  static var xl2: Double { Look.current.theme.radius * 1.8 }
  static var xl3: Double { Look.current.theme.radius * 2.2 }
}
