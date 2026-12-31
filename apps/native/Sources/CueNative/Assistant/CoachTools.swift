import Foundation
import Network

/// The coach's own tools, as a small MCP server on this Mac that Claude and Codex both understand.
/// Each meeting has its own address, and nothing answers without this launch's token.
@MainActor
final class CoachTools {
  typealias Handler = (_ meeting: String, _ tool: String, _ arguments: [String: Any]) async throws -> String

  private static let list: [[String: Any]] = [
    tool(
      "search_meetings", "Find the user's past meetings by words in their title, notes, summary or transcript. Returns ids, titles and dates.",
      ["query": "Words to look for"], readOnly: true),
    tool("read_meeting", "A past meeting's notes, summary and transcript.", ["id": "From search_meetings"], readOnly: true),
    tool(
      "name_speaker", "Give a voice in this meeting its name.",
      ["speaker": "As shown in the transcript, like Speaker 1", "name": "The person's name"]),
    tool("add_to_notes", "Add text to the end of this meeting's notes.", ["text": "Markdown"]),
    tool("rename_meeting", "Change this meeting's title.", ["title": "The new title"]),
    tool("remember", "Keep one lasting fact for every later meeting.", ["fact": "One short sentence"]),
    tool("forget", "Drop a remembered fact.", ["fact": "The fact, word for word"]),
    tool("stop_recording", "Stop recording this meeting. The call itself goes on. This can't be undone.", [:]),
  ]

  private static func tool(_ name: String, _ description: String, _ arguments: [String: String], readOnly: Bool = false) -> [String: Any] {
    [
      "name": name, "description": description, "annotations": ["readOnlyHint": readOnly],
      "inputSchema": [
        "type": "object", "properties": arguments.mapValues { ["type": "string", "description": $0] }, "required": arguments.keys.sorted(),
      ],
    ]
  }

  private let token = UUID().uuidString
  private let handler: Handler
  private var listener: NWListener?

  init(handler: @escaping Handler) { self.handler = handler }

  func server(for meeting: String) async throws -> Toolbox.Server {
    let port = try await start()
    return .init(
      name: Toolbox.ownServer, url: "http://127.0.0.1:\(port)/\(meeting)", header: ("Authorization", "Bearer \(token)"), allowsChanges: true)
  }

  private func start() async throws -> UInt16 {
    if let port = listener?.port?.rawValue, port != 0 { return port }
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let listener = try NWListener(using: parameters)
    self.listener = listener
    listener.newConnectionHandler = { connection in
      connection.start(queue: .main)
      Task { @MainActor in await self.serve(connection) }
    }
    let states = AsyncStream { out in
      listener.stateUpdateHandler = { out.yield($0) }
      listener.start(queue: .main)
    }
    for await state in states {
      switch state {
      case .ready: return listener.port?.rawValue ?? 0
      case .failed(let error), .waiting(let error):
        self.listener = nil
        throw error
      default: break
      }
    }
    throw CueError("The coach's tools couldn't start.")
  }

  private func serve(_ connection: NWConnection) async {
    defer { connection.cancel() }
    let request = CFHTTPMessageCreateEmpty(nil, true).takeRetainedValue()
    func header(_ name: String) -> String? { CFHTTPMessageCopyHeaderFieldValue(request, name as CFString)?.takeRetainedValue() as String? }
    var body: Data { CFHTTPMessageCopyBody(request)?.takeRetainedValue() as Data? ?? Data() }
    var received = 0
    // Asking for the body before the headers are in makes CFNetwork take everything for body.
    while !CFHTTPMessageIsHeaderComplete(request) || body.count < Int(header("Content-Length") ?? "") ?? 0 {
      guard let data = await connection.read(), received + data.count < 1_000_000 else { return }
      received += data.count
      guard data.withUnsafeBytes({ CFHTTPMessageAppendBytes(request, $0.baseAddress!, data.count) }) else { return }
    }
    guard header("Authorization") == "Bearer \(token)" else { return await connection.answer(401) }
    guard CFHTTPMessageCopyRequestMethod(request)?.takeRetainedValue() as String? == "POST",
      let message = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any], let method = message["method"] as? String
    else { return await connection.answer(405) }
    guard let id = message["id"] else { return await connection.answer(202) }
    let meeting = (CFHTTPMessageCopyRequestURL(request)?.takeRetainedValue() as URL?)?.lastPathComponent ?? ""
    var reply: [String: Any] = ["jsonrpc": "2.0", "id": id]
    if let result = await result(method, message["params"] as? [String: Any] ?? [:], meeting) {
      reply["result"] = result
    } else {
      reply["error"] = ["code": -32601, "message": "Unknown method"]
    }
    await connection.answer(200, try? JSONSerialization.data(withJSONObject: reply))
  }

  private func result(_ method: String, _ params: [String: Any], _ meeting: String) async -> [String: Any]? {
    switch method {
    case "initialize":
      return [
        "protocolVersion": params["protocolVersion"] ?? "2025-06-18", "capabilities": ["tools": [String: Any]()],
        "serverInfo": ["name": "cue", "version": "1"],
      ]
    case "ping": return [:]
    case "tools/list": return ["tools": Self.list]
    case "tools/call":
      do {
        let text = try await handler(meeting, params["name"] as? String ?? "", params["arguments"] as? [String: Any] ?? [:])
        return ["content": [["type": "text", "text": text]]]
      } catch {
        return ["content": [["type": "text", "text": error.localizedDescription]], "isError": true]
      }
    default: return nil
    }
  }
}

extension NWConnection {
  fileprivate func read() async -> Data? {
    await withCheckedContinuation { done in
      receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in done.resume(returning: data?.isEmpty == false ? data : nil) }
    }
  }

  fileprivate func answer(_ status: Int, _ body: Data? = nil) async {
    let head =
      "HTTP/1.1 \(status) \(HTTPURLResponse.localizedString(forStatusCode: status))\r\nContent-Type: application/json\r\nContent-Length: \(body?.count ?? 0)\r\nConnection: close\r\n\r\n"
    await withCheckedContinuation { done in
      send(
        content: Data(head.utf8) + (body ?? Data()), contentContext: .finalMessage, isComplete: true,
        completion: .contentProcessed { _ in done.resume() })
    }
  }
}
