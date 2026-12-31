import Foundation
import Testing

@testable import CueNative

@Test @MainActor func theSmallWindowOpensFromItsCornerAndNeverOffTheScreen() {
  let screen = NSRect(x: 0, y: 0, width: 1_500, height: 900)
  let size = CGSize(width: 380, height: 590)
  #expect(FloatingPlace.fit(size, to: NSPoint(x: 1_480, y: 880), in: screen) == CGRect(x: -380, y: 0, width: 380, height: 590))
  // By the bottom left: 180 to the right, and 530 up.
  #expect(FloatingPlace.fit(size, to: NSPoint(x: 200, y: 60), in: screen) == CGRect(x: -200, y: -530, width: 380, height: 590))
}

@Test @MainActor func theBarHangsFromTheNearestPartOfTheTop() {
  let screen = NSRect(x: 1_500, y: 0, width: 1_500, height: 900)
  func held(at x: CGFloat) -> NSRect {
    let point = NSPoint(x: x, y: 400)
    let card = FloatingPlace.hang(CGSize(width: 660, height: 58), from: point, in: screen)
    return NSRect(x: point.x + card.minX, y: point.y - card.maxY, width: card.width, height: card.height)
  }
  #expect(held(at: 2_100) == NSRect(x: 1_920, y: 834, width: 660, height: 58))
  #expect(held(at: 1_700) == NSRect(x: 1_512, y: 834, width: 660, height: 58))
  #expect(held(at: 2_800) == NSRect(x: 2_328, y: 834, width: 660, height: 58))
}

@Test @MainActor func subtitlesAreTheLastTwoRowsUntilTheyHadTheirTime() {
  let first = Line(side: .them, speaker: 1, start: 0, text: "Can we start in January?")
  let mine = Line(side: .me, start: 5, text: "Yes, I have two dates.")
  let last = Line(side: .them, speaker: 2, start: 9, text: "Is there a discount if we pay the whole year up front, before the current contract ends?")
  let transcript = Transcript(lines: [first, mine, last])

  #expect(Subtitles.lines(of: transcript, withMine: false, after: nil) == [first, last])
  #expect(Subtitles.lines(of: transcript, withMine: true, after: nil) == [mine, last])
  #expect(Subtitles.lines(of: transcript, withMine: false, after: first) == [last])
  #expect(Subtitles.lines(of: transcript, withMine: false, after: last) == [])
  // It went on after a pause.
  var paused = last
  paused.text = "Is there"
  #expect(Subtitles.lines(of: transcript, withMine: false, after: paused) == [last])

  func rows(_ width: CGFloat) -> [Subtitles.Row] {
    Subtitles.rows(of: [first, last], name: { $0.speaker == 1 ? "Khaled" : "Sara" }, size: 30, width: width)
  }
  #expect(rows(4_000).map(\.name) == ["Khaled", "Sara"])
  #expect(rows(4_000).map(\.text) == [first.text, last.text])
  // The longer line needs both rows, and more.
  #expect(rows(500).map(\.line) == [last, last])
  #expect(rows(500).last?.text.hasSuffix("contract ends?") == true)
}
