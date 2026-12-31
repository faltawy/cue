import Foundation

/// Just enough of an MCP client to check a server and list its tools; the assistants call the tools themselves.
struct ToolServerClient {
  struct Tool: Decodable, Sendable {
    struct Hints: Decodable, Sendable { let readOnlyHint: Bool? }
    let name: String
    let annotations: Hints?
  }
  enum Problem: LocalizedError, Equatable {
    case needsToken(browser: Bool)
    case needsPassword
    case other(String)
    var errorDescription: String? {
      switch self {
      case .needsToken: "It needs an access token, or the one saved was turned down."
      case .needsPassword: "It needs a user name and password, or the ones saved were turned down."
      case .other(let reason): reason
      }
    }
  }

  let url: URL
  var header: (name: String, value: String)?

  func check() async throws -> (name: String?, tools: [Tool]) {
    struct Hello: Decodable {
      struct Info: Decodable { let name: String? }
      let protocolVersion: String
      let serverInfo: Info?
    }
    struct Page: Decodable {
      let tools: [Tool]
      let nextCursor: String?
    }
    let client: [String: Any] = ["protocolVersion": "2025-06-18", "capabilities": [String: Any](), "clientInfo": ["name": "cue", "version": "1"]]
    let (hello, session) = try await call(Hello.self, "initialize", client, session: nil)
    _ = try await send(["jsonrpc": "2.0", "method": "notifications/initialized"], session: session)
    var tools: [Tool] = []
    var cursor: String?
    for _ in 0..<20 {
      let page = try await call(Page.self, "tools/list", cursor.map { ["cursor": $0] } ?? [:], session: session).0
      tools += page.tools
      cursor = page.nextCursor
      if cursor == nil { break }
    }
    return (hello.serverInfo?.name, tools)
  }

  private struct Reply<Result: Decodable>: Decodable {
    struct Failure: Decodable { let message: String }
    let id: Int?
    let result: Result?
    let error: Failure?
  }

  private func call<T: Decodable>(_ type: T.Type, _ method: String, _ params: [String: Any], session: String?) async throws -> (T, String?) {
    let (bytes, response) = try await send(["jsonrpc": "2.0", "id": 1, "method": method, "params": params], session: session)
    let session = response.value(forHTTPHeaderField: "Mcp-Session-Id") ?? session
    func read(_ data: Data) throws -> T? {
      guard let reply = try? JSONDecoder().decode(Reply<T>.self, from: data), reply.id == 1 else { return nil }
      if let error = reply.error { throw Problem.other(error.message) }
      return reply.result
    }
    if response.mimeType == "text/event-stream" {
      for try await line in bytes.lines where line.hasPrefix("data:") {
        if let result = try read(Data(line.dropFirst(5).utf8)) { return (result, session) }
      }
    } else if let result = try read(await bytes.reduce(into: Data()) { $0.append($1) }) {
      return (result, session)
    }
    throw Problem.other("There is no tool server at this address.")
  }

  private func send(_ message: [String: Any], session: String?) async throws -> (URLSession.AsyncBytes, HTTPURLResponse) {
    var request = URLRequest(url: url, timeoutInterval: 10)
    request.httpMethod = "POST"
    request.httpBody = try JSONSerialization.data(withJSONObject: message)
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
    if let session { request.setValue(session, forHTTPHeaderField: "Mcp-Session-Id") }
    if let header { request.setValue(header.value, forHTTPHeaderField: header.name) }
    let (bytes, response) = try await URLSession.shared.bytes(for: request)
    guard let response = response as? HTTPURLResponse else { throw Problem.other("There is no tool server at this address.") }
    if response.statusCode == 401 || response.statusCode == 403 {
      let challenge = response.value(forHTTPHeaderField: "WWW-Authenticate") ?? ""
      throw challenge.lowercased().hasPrefix("basic") ? Problem.needsPassword : .needsToken(browser: challenge.contains("resource_metadata"))
    }
    guard (200..<300).contains(response.statusCode) else {
      throw Problem.other("There is no tool server at this address (error \(response.statusCode)).")
    }
    return (bytes, response)
  }
}
