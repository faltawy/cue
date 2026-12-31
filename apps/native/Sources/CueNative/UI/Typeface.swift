import CoreText
import SwiftUI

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
  /// Something to say out loud, read at a glance.
  static let spoken = cue(19, .medium)
  static let asking = cue(17)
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
      Rectangle().fill(Color.border).frame(width: edge == .leading || edge == .trailing ? 1 : nil, height: edge == .top || edge == .bottom ? 1 : nil)
    }
  }
}
