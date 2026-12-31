import Foundation
import Testing

@testable import CueNative

@Test @MainActor func onlyThisAppsAssistantsReachTheCoachsTools() async throws {
  let tools = CoachTools { meeting, tool, arguments in "\(meeting) \(tool) \(arguments["query"] ?? "")" }
  let server = try await tools.server(for: "m1")
  let url = try #require(URL(string: server.url))
  let found = try await ToolServerClient(url: url, header: server.header).check()
  #expect(found.name == "cue" && found.tools.map(\.name).contains("name_speaker"))
  await #expect(throws: ToolServerClient.Problem.needsToken(browser: false)) { try await ToolServerClient(url: url).check() }
}

@Test @MainActor func aSavedSecretIsOnlyKeptForTheSameServer() throws {
  let saved = ToolServer(name: "crm", url: "https://crm.example.com/mcp", auth: .token)
  func keeps(_ address: String, _ auth: ToolServer.Auth = .token) -> Bool {
    ToolDialog.keepsSecret(of: saved, at: URL(string: address), auth: auth)
  }
  #expect(keeps("https://crm.example.com/mcp") && keeps("https://crm.example.com/v2/mcp"))
  #expect(!keeps("https://other.example.com/mcp") && !keeps("http://crm.example.com/mcp") && !keeps("https://crm.example.com:8443/mcp"))
  #expect(!keeps("https://crm.example.com/mcp", .basic(user: "sara")))
  #expect(!ToolDialog.keepsSecret(of: nil, at: URL(string: saved.url), auth: .token))
}
