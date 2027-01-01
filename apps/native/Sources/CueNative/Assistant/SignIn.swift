import Foundation

/// The sign-in of the Claude or Codex installed on this Mac. Cue never sees it, only whether there is one.
enum SignIn: Equatable {
  case missing, signedOut
  case signedIn(String)

  static func check(_ provider: AssistantProvider) async -> SignIn {
    if Demo.isOn { return .signedIn("sara@example.com") }
    switch provider {
    case .claude:
      struct Status: Decodable {
        let loggedIn: Bool
        let email: String?
      }
      guard let output = try? await run("claude", ["auth", "status"]) else { return .missing }
      guard let status = decodeJSON(Status.self, in: output.text), status.loggedIn else { return .signedOut }
      return .signedIn(status.email ?? "")
    case .codex:
      guard let output = try? await run("codex", ["login", "status"]) else { return .missing }
      return output.code == 0 ? .signedIn("") : .signedOut
    default: return .signedIn("")
    }
  }

  /// Opens the browser, and returns when the sign-in there is finished or given up.
  static func start(_ provider: AssistantProvider) async throws {
    let output = try await provider == .claude ? run("claude", ["auth", "login"]) : run("codex", ["login"])
    if output.code != 0 { throw CueError("The sign-in didn't finish.") }
  }

  private static func run(_ tool: String, _ arguments: [String]) async throws -> (code: Int32, text: String) {
    guard let url = findTool(tool) else { throw CueError("\(tool) isn't installed on this Mac.") }
    let process = Process()
    (process.executableURL, process.arguments) = (url, arguments)
    process.environment = ProcessInfo.processInfo.environment.filter {
      !["ANTHROPIC_", "CLAUDE", "OPENAI_", "CODEX_"].contains(where: $0.key.hasPrefix)
    }
    let output = Pipe()
    (process.standardOutput, process.standardError, process.standardInput) = (output, FileHandle.nullDevice, FileHandle.nullDevice)
    try process.run()
    let text = await output.lines.reduce(into: "") { $0 += $1 + "\n" }
    process.waitUntilExit()
    return (process.terminationStatus, text)
  }
}
