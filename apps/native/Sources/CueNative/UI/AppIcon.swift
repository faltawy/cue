import SwiftUI

/// The icons Cue can wear in the Dock. All but the first and your own are Cue's mark in other colours.
enum AppIcon: String, CaseIterable {
  case cue, light, mono, amber, blue, green, rose, violet, theme, own

  private struct Colors {
    let tile: NSColor
    let mark: NSColor
    let dot: NSColor
  }

  /// The one Cue is built with.
  static let original = NSImage(contentsOf: resources.appending(path: "icon.icns")) ?? NSImage()
  private static let size = 1024.0
  /// Where macOS expects the tile, which leaves room for its shadow.
  private static let tile = NSRect(x: 100, y: 100, width: 824, height: 824)

  var name: String {
    switch self {
    case .theme: "Match theme"
    case .own: "Your own"
    default: rawValue.capitalizedFirst
    }
  }

  /// `picture` is what `finished` made.
  @MainActor func image(theme: Theme, picture: Data?) -> NSImage {
    guard let colors = colors(theme) else { return self == .own ? picture.flatMap { NSImage(data: $0) } ?? Self.original : Self.original }
    return Self.draw {
      Self.drawTile {
        colors.tile.setFill()
        Self.tile.fill()
      }
      let ring = NSBezierPath()
      ring.appendArc(withCenter: NSPoint(x: 462, y: 512), radius: 158, startAngle: 45, endAngle: 315)
      (ring.lineWidth, ring.lineCapStyle) = (72, .round)
      colors.mark.setStroke()
      ring.stroke()
      colors.dot.setFill()
      NSBezierPath(ovalIn: NSRect(x: 646, y: 457, width: 110, height: 110)).fill()
    }
  }

  private func colors(_ theme: Theme) -> Colors? {
    func colors(_ tile: String, _ mark: String, _ dot: String) -> Colors? {
      guard let tile = NSColor(css: tile), let mark = NSColor(css: mark), let dot = NSColor(css: dot) else { return nil }
      return Colors(tile: tile, mark: mark, dot: dot)
    }
    return switch self {
    case .cue, .own: nil
    case .light: colors("#f5f4f1", "#1c1c1c", "#dea254")
    case .mono: colors("#1c1c1c", "#f2f2f2", "#f2f2f2")
    case .amber: colors("#dea254", "#1c1c1c", "#fffaf0")
    case .blue: colors("#2f66d0", "#f5f7fb", "#b9d0ff")
    case .green: colors("#2c7a58", "#f3f8f5", "#b5e6ca")
    case .rose: colors("#cf4467", "#fcf5f7", "#ffcbd7")
    case .violet: colors("#6a50cc", "#f7f5fc", "#d5caff")
    case .theme:
      Colors(
        tile: theme.color(.primary, dark: false), mark: theme.color(.primaryForeground, dark: false), dot: theme.color(.voice3, dark: true))
    }
  }

  /// A picture in the shape of an app icon, as a PNG. One that has a shape of its own keeps it.
  @MainActor static func finished(_ picture: NSImage) -> Data? {
    guard let source = picture.cgImage(forProposedRect: nil, context: nil, hints: nil), source.width > 0, source.height > 0,
      let corner = NSBitmapImageRep(cgImage: source).colorAt(x: 0, y: 0)
    else { return nil }
    let (width, height) = (Double(source.width), Double(source.height))
    let shaped = corner.alphaComponent < 0.1
    let scale = shaped ? min(size / width, size / height) : max(tile.width / width, tile.height / height)
    let place = NSRect(x: (size - width * scale) / 2, y: (size - height * scale) / 2, width: width * scale, height: height * scale)
    let image = draw { if shaped { picture.draw(in: place) } else { drawTile { picture.draw(in: place) } } }
    // Twice the largest the Dock shows.
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 512, pixelsHigh: 512, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: 512, height: 512))
    return bitmap.representation(using: .png, properties: [:])
  }

  private static func draw(_ content: @escaping () -> Void) -> NSImage {
    NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
      content()
      return true
    }
  }

  /// The rounded square every Mac icon has, with its shadow and a fine edge.
  private static func drawTile(_ content: () -> Void) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let shape = RoundedRectangle(cornerRadius: 185, style: .continuous).path(in: tile).cgPath
    // A shadow is measured in pixels, whatever the scale of the drawing.
    let pixels = abs(context.userSpaceToDeviceSpaceTransform.a)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * pixels), blur: 24 * pixels, color: CGColor(gray: 0, alpha: 0.3))
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.addPath(shape)
    context.clip()
    content()
    context.addPath(shape)
    context.setStrokeColor(CGColor(gray: 0.5, alpha: 0.3))
    context.setLineWidth(6)
    context.strokePath()
    context.endTransparencyLayer()
    context.restoreGState()
  }
}

struct IconPicker: View {
  @Bindable var settings: Settings
  @State private var problem: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      SettingHeading(
        title: "App icon", detail: "In the Dock while Cue is open. Click “Your own” to use a picture, and again to choose another.")
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 14) {
        ForEach(AppIcon.allCases, id: \.self) { icon in
          IconCard(
            name: icon.name, image: icon == .own && settings.ownIcon == nil ? nil : icon.image(theme: settings.look, picture: settings.ownIcon),
            selected: settings.icon == icon
          ) { choose(icon) }
        }
      }
      if let problem { Notice(text: problem) }
    }
  }

  private func choose(_ icon: AppIcon) {
    problem = nil
    if icon == .own, settings.icon == .own || settings.ownIcon == nil {
      let panel = NSOpenPanel()
      (panel.allowedContentTypes, panel.prompt) = ([.image], "Use")
      guard panel.runModal() == .OK, let url = panel.url else { return }
      guard let picture = NSImage(contentsOf: url).flatMap(AppIcon.finished) else {
        problem = "\(url.lastPathComponent) can't be read as a picture."
        return
      }
      settings.ownIcon = picture
    }
    settings.icon = icon
  }
}

private struct IconCard: View {
  let name: String
  let image: NSImage?
  let selected: Bool
  let choose: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: choose) {
      VStack(spacing: 4) {
        Group {
          if let image {
            Image(nsImage: image).resizable().interpolation(.high)
          } else {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.input, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
              .overlay { Image(systemName: "plus").font(.system(size: 14)).foregroundStyle(Color.mutedForeground) }.padding(6)
          }
        }
        .frame(width: 64, height: 64)
        Text(name).font(selected ? .labelMedium : .label).foregroundStyle(selected ? Color.foreground : .mutedForeground)
      }
      .padding(.vertical, 8).frame(maxWidth: .infinity)
      .background(hovering && !selected ? Color.accent.opacity(0.5) : .clear, in: .rect(cornerRadius: Radius.lg))
      .outline(selected ? .primary : .clear, Radius.lg).focusRing(selected, Radius.lg).contentShape(.rect)
    }
    .buttonStyle(.bare).onHover { hovering = $0 }.accessibilityLabel(name).accessibilityAddTraits(selected ? .isSelected : [])
  }
}
