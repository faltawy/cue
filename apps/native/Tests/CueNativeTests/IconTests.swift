import AppKit
import Testing

@testable import CueNative

@MainActor @Test func aPictureBecomesAnIconAndOneWithItsOwnShapeKeepsIt() throws {
  func red(leaving inset: Double) throws -> (edge: Double, middle: Double) {
    let picture = NSImage(size: NSSize(width: 300, height: 200), flipped: false) { all in
      NSColor.red.setFill()
      all.insetBy(dx: inset, dy: inset).fill()
      return true
    }
    let icon = try #require(AppIcon.finished(picture).flatMap { NSBitmapImageRep(data: $0) })
    #expect(icon.pixelsWide == 512 && icon.pixelsHigh == 512)
    // Just inside the edge of the tile that a plain picture fills, and the middle.
    let edge = try #require(icon.colorAt(x: 56, y: 256))
    let middle = try #require(icon.colorAt(x: 256, y: 256))
    return (edge.redComponent, middle.redComponent)
  }
  let plain = try red(leaving: 0)
  #expect(plain.edge > 0.9 && plain.middle > 0.9)
  let shaped = try red(leaving: 60)
  #expect(shaped.edge < 0.1 && shaped.middle > 0.9)
}
