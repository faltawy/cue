import Foundation
import Testing

@testable import CueNative

@Test @MainActor func theSmallWindowOpensFromItsCornerAndNeverOffTheScreen() {
  let screen = NSRect(x: 0, y: 0, width: 1_500, height: 900)
  let size = CGSize(width: 380, height: 590)
  #expect(CapsulePlace.fit(size, to: NSPoint(x: 1_480, y: 880), in: screen) == CGRect(x: -380, y: 0, width: 380, height: 590))
  // By the bottom left: 180 to the right, and 530 up.
  #expect(CapsulePlace.fit(size, to: NSPoint(x: 200, y: 60), in: screen) == CGRect(x: -200, y: -530, width: 380, height: 590))
}
