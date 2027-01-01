import Foundation
import Testing

@testable import CueNative

@Test func theLogSaysWhatWentWrongWithoutRepeatingAnyWords() throws {
  let missing = #expect(throws: (any Error).self) { try Data(contentsOf: URL(filePath: "/nowhere/Atlas Coffee.json")) }
  #expect(Log.kind(of: try #require(missing)) == "NSCocoaErrorDomain 260 < NSPOSIXErrorDomain 2")

  let wrong = #expect(throws: (any Error).self) { try JSONDecoder().decode([Intent].self, from: Data(#"["Atlas Coffee"]"#.utf8)) }
  #expect("\(try #require(wrong))".contains("Atlas Coffee"))
  #expect(Log.kind(of: try #require(wrong)) == "DecodingError: can't read 0")

  #expect(
    Log.kind(of: CueError("The service said: Atlas Coffee", file: "CueNative/ChatAPI.swift", line: 7)) == "CueError at CueNative/ChatAPI.swift:7")
}
