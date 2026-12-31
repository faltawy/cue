import AppKit
import Testing

@testable import CueNative

private func hex(_ color: NSColor?) -> String? {
  guard let color = color?.usingColorSpace(.sRGB) else { return nil }
  let parts = [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
  return parts.map { String(format: "%02x", Int(($0 * 255).rounded())) }.joined()
}

@Test func coloursAreReadTheWaysThemesWriteThem() {
  #expect(hex(NSColor(css: "#0c1217")) == "0c1217ff" && hex(NSColor(css: "#fff8")) == "ffffff88")
  #expect(hex(NSColor(css: "rgb(4 8 11 / 20%)")) == "04080b33" && hex(NSColor(css: "rgba(255, 0, 0, 0.5)")) == "ff000080")
  // The values browsers show for these.
  #expect(hex(NSColor(css: "oklch(0.577 0.245 27.325)")) == "e7000bff" && hex(NSColor(css: "oklch(1 0 0 / 10%)")) == "ffffff1a")
  #expect(hex(NSColor(css: "hsl(221.2 83.2% 53.3%)")) == "2563ebff" && hex(NSColor(css: "221.2 83.2% 53.3%")) == "2563ebff")
  #expect(NSColor(css: "0 1px 2px black") == nil && NSColor(css: "") == nil && NSColor(css: "Inter, sans-serif") == nil)
}

@Test func aPastedThemeColoursLightAndDark() throws {
  let css = """
    @import "tailwindcss"; /* --background: red; */
    @layer base {
      :root { --radius: 1rem; --background: #ffffff; --foreground: #111111; --primary: #ff0000; --ring: var(--primary); --accent: #eeeeee }
      .dark { --background: #000000; --foreground: #eeeeee; }
    }
    @theme inline { --color-background: var(--background); --radius-lg: var(--radius); }
    """
  let theme = try #require(Theme(id: "own", css: css))
  #expect(theme.radius == 16)
  #expect(hex(theme.color(.background, dark: false)) == "ffffffff" && hex(theme.color(.background, dark: true)) == "000000ff")
  // Not said for the dark, so the same as in the light.
  #expect(hex(theme.color(.primary, dark: true)) == "ff0000ff" && hex(theme.color(.ring, dark: false)) == "ff0000ff")
  // Themes from before the sidebar had colours of its own.
  #expect(hex(theme.color(.sidebar, dark: true)) == "000000ff" && hex(theme.color(.sidebarAccent, dark: false)) == "eeeeeeff")
  // Not in it at all.
  #expect(theme.color(.destructive, dark: false) == Theme.cue.color(.destructive, dark: false))
  #expect(Theme(id: "own", css: "body { color: red }") == nil)
}

@Test func theThemesThatComeWithCueAreCompleteAndReadable() {
  #expect(Theme.builtIn.count == 13)
  func light(_ color: NSColor, over back: NSColor) -> Double {
    let (color, back) = (color.usingColorSpace(.sRGB)!, back.usingColorSpace(.sRGB)!)
    func part(_ a: CGFloat, _ b: CGFloat) -> Double {
      let v = a * color.alphaComponent + b * (1 - color.alphaComponent)
      return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * part(color.redComponent, back.redComponent) + 0.7152 * part(color.greenComponent, back.greenComponent) + 0.0722
      * part(color.blueComponent, back.blueComponent)
  }
  for theme in Theme.builtIn {
    for dark in [false, true] {
      let page = theme.color(.background, dark: dark)
      for (text, on) in [
        (Theme.Token.foreground, Theme.Token.background), (.mutedForeground, .background), (.mutedForeground, .sidebar), (.mutedForeground, .card),
      ] + Theme.Token.voices.map({ ($0, .background) }) {
        let (a, b) = (light(theme.color(text, dark: dark), over: page), light(theme.color(on, dark: dark), over: page))
        #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4, "\(theme.id) \(dark ? "dark" : "light"): \(text) on \(on)")
      }
    }
  }
}

@Test func pastedWordsBecomeSeparateChips() {
  #expect(TagField.new(in: "Acme, خالد، acme,\nNoor Trading,, ", besides: ["Khaled"]) == ["Acme", "خالد", "Noor Trading"])
  #expect(TagField.new(in: "khaled, Sara", besides: ["Khaled"]) == ["Sara"])
}
