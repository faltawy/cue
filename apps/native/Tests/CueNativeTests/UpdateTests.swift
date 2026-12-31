import Foundation
import Security
import Testing

@testable import CueNative

@Test func theNewestNativeReleaseIsTheUpdate() throws {
  func release(_ tag: String, draft: Bool = false, file: String = "Cue_Native_aarch64.zip") -> String {
    #"{"tag_name":"\#(tag)","draft":\#(draft),"assets":[{"name":"Cue_Native.dmg","browser_download_url":"https://example.com/dmg"},"#
      + #"{"name":"\#(file)","browser_download_url":"https://example.com/\#(tag)"}]}"#
  }
  let list = [
    release("v0.17.0"), release("native-v0.9.0"), release("native-v0.10.0"), release("native-v0.11.0", draft: true), release("native-v0.12.0-beta.1"),
    release("native-v0.13.0", file: "notes.txt"),
  ]
  let releases = try JSONDecoder().decode([Updates.Release].self, from: Data("[\(list.joined(separator: ","))]".utf8))
  let new = Updates.newest(in: releases, after: "0.9.0")
  #expect(new?.version == "0.10.0" && new?.download.absoluteString == "https://example.com/native-v0.10.0")
  #expect(Updates.newest(in: releases, after: "0.10.0") == nil)
}

@Test func anUpdateHasToBeSignedByTheSameMaker() throws {
  func requirement(_ text: String) throws -> SecRequirement {
    var requirement: SecRequirement?
    #expect(SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess)
    return try #require(requirement)
  }
  let app = URL(filePath: "/System/Applications/Calculator.app")
  try Updates.verify(app, against: requirement("anchor apple"))
  #expect(throws: CueError.self) {
    try Updates.verify(app, against: requirement(#"certificate leaf = H"0000000000000000000000000000000000000000""#))
  }
}
