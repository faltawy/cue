import Foundation

/// The user's own `claude`, kept running so each question starts fast and it remembers the ones before.
actor Claude: Assistant {
  struct ServerStatus {
    let name: String
    let status: String
    let connector: Connector?
    let readOnly: [String: Bool]
  }

  private let system: String
  private let model: String
  private let effort: Effort
  private let toolbox: Toolbox?
  private var process: Process?
  private var input: FileHandle?
  private var answer: AsyncStream<AssistantEvent>.Continuation?
  private var steps: [String: Step] = [:]
  private var waiting: [String: CheckedContinuation<[ServerStatus], Never>] = [:]
  private var starting: Task<Void, Never>?
  private var interrupted = false
  private var errors = ""

  init(system: String, model: String = "sonnet", effort: Effort = .low, toolbox: Toolbox? = nil) {
    (self.system, self.model, self.effort, self.toolbox) = (system, model, effort, toolbox)
  }

  var remembers: Bool { process?.isRunning == true }

  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent> {
    let (events, out) = AsyncStream.makeStream(of: AssistantEvent.self)
    answer?.finish()
    answer = out
    (interrupted, steps) = (false, [:])
    Task {
      do {
        if !remembers { try launch() }
        await starting?.value
        let pictures: [[String: Any]] = images.map {
          ["type": "image", "source": ["type": "base64", "media_type": "image/png", "data": $0.base64EncodedString()]]
        }
        try send(["type": "user", "message": ["role": "user", "content": pictures + [["type": "text", "text": text]]]])
      } catch {
        out.yield(.failed(error.localizedDescription))
        out.finish()
      }
    }
    return events
  }

  func interrupt() {
    guard answer != nil else { return }
    interrupted = true
    try? send(["type": "control_request", "request_id": UUID().uuidString, "request": ["subtype": "interrupt"]])
  }

  /// Starts `claude` ahead of the first question.
  func warmUp() {
    if !remembers { try? launch() }
  }

  func stop() {
    process?.terminationHandler = nil
    process?.terminate()
    ended()
  }

  /// The connectors on the user's Claude account.
  static func connectors() async throws -> [Connector] {
    if Demo.isOn { return Demo.connectors }
    let claude = Claude(system: "")
    try await claude.launch(onlyOurServers: false)
    var found: [ServerStatus] = []
    for _ in 0..<20 where found.isEmpty {
      try await Task.sleep(for: .milliseconds(400))
      found = await claude.servers().filter { $0.connector != nil }
    }
    await claude.stop()
    return found.compactMap(\.connector).sorted { $0.name < $1.name }
  }

  private func launch(onlyOurServers: Bool = true) throws {
    guard let claude = findTool("claude") else { throw CueError("Claude Code isn't installed on this Mac.") }
    let process = Process()
    process.executableURL = claude
    var arguments = [
      "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages", "--verbose",
      "--model", model, "--effort", effort.rawValue, "--system-prompt", system, "--setting-sources", "", "--no-session-persistence",
    ]
    if onlyOurServers { arguments.append("--strict-mcp-config") }
    var builtIn: [String] = []
    if let toolbox {
      if toolbox.folder != nil || !toolbox.skills.isEmpty { builtIn += ["Read", "Grep", "Glob"] }
      if toolbox.web { builtIn += ["WebSearch", "WebFetch"] }
      if toolbox.approve != nil {
        builtIn.append("Agent")
        arguments += ["--agents", Self.helper]
      }
      // It asks `permit` before using anything else, or a file outside the folder it starts in.
      arguments += [
        "--permission-prompt-tool", "stdio", "--permission-mode", "default", "--disallowedTools", "Read(**/.env*)", "--mcp-config",
        try Self.config(toolbox),
      ]
    }
    process.arguments = arguments + ["--tools", builtIn.joined(separator: ",")]
    process.currentDirectoryURL = try toolbox?.folder ?? Self.emptyFolder()
    // The Claude sign-in pays, never an API key left in the environment.
    process.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") && !$0.key.hasPrefix("CLAUDE") }
      .merging(toolbox?.environment ?? [:]) { $1 }
    let (stdin, stdout, stderr) = (Pipe(), Pipe(), Pipe())
    (process.standardInput, process.standardOutput, process.standardError) = (stdin, stdout, stderr)
    process.terminationHandler = { ended in Task { await self.exited(ended) } }
    errors = ""
    try process.run()
    self.process = process
    input = stdin.fileHandleForWriting
    Task { for await line in stdout.lines { read(line) } }
    Task { for await line in stderr.lines { errors += line + "\n" } }
    if let toolbox, !toolbox.servers.isEmpty || !toolbox.connectors.isEmpty {
      // Tools that connect after a question was sent are missing from its answer.
      starting = Task {
        for _ in 0..<20 where remembers {
          let servers = await servers()
          if !servers.isEmpty, !servers.contains(where: { $0.status == "pending" }) { return }
          try? await Task.sleep(for: .milliseconds(250))
        }
      }
    }
  }

  /// Digs through long pages and meetings on its own, so the conversation stays short and several can work at once.
  private static let helper =
    #"{"researcher":{"description":"Looks one thing up in the user's meetings, files, tools or the web and returns only the facts, with where each came from.","prompt":"\#(Prompts.researcher)","disallowedTools":["Agent"]}}"#

  /// It may read whatever is where it starts, so that is nothing unless the user chose a folder.
  private static func emptyFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "cue-empty")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  static func config(_ toolbox: Toolbox) throws -> String {
    var servers: [String: [String: Any]] = [:]
    for server in toolbox.servers {
      servers[server.name] = ["type": "http", "url": server.url, "headers": server.header.map { [$0.name: "${\(server.variable)}"] } ?? [:]]
    }
    for connector in toolbox.connectors { servers[connector.server] = ["type": "claudeai-proxy", "url": connector.url, "id": connector.id] }
    return String(decoding: try JSONSerialization.data(withJSONObject: ["mcpServers": servers]), as: UTF8.self)
  }

  private func send(_ message: [String: Any]) throws {
    var line = try JSONSerialization.data(withJSONObject: message)
    line.append(0x0A)
    try input?.write(contentsOf: line)
  }

  private func servers() async -> [ServerStatus] {
    guard remembers else { return [] }
    return await withCheckedContinuation { reply in
      let id = UUID().uuidString
      waiting[id] = reply
      do { try send(["type": "control_request", "request_id": id, "request": ["subtype": "mcp_status"]]) } catch {
        waiting.removeValue(forKey: id)?.resume(returning: [])
      }
    }
  }

  private func read(_ line: String) {
    guard let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else { return }
    let content = (message["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
    switch message["type"] as? String {
    case "stream_event":
      let event = message["event"] as? [String: Any]
      // A helper's words are for Claude, not for the user.
      guard message["parent_tool_use_id"] as? String == nil else { return }
      if (event?["content_block"] as? [String: Any])?["type"] as? String == "thinking" { answer?.yield(.thinking("")) }
      let delta = event?["delta"] as? [String: Any]
      if let thought = delta?["thinking"] as? String { answer?.yield(.thinking(thought)) }
      if let text = delta?["text"] as? String { answer?.yield(.text(text)) }
    case "assistant":
      for block in content where block["type"] as? String == "tool_use" {
        guard let id = block["id"] as? String, let name = block["name"] as? String else { continue }
        let step = Step(id: id, tool: name, input: block["input"] as? [String: Any] ?? [:], parent: message["parent_tool_use_id"] as? String)
        steps[id] = step
        answer?.yield(.step(step))
      }
    case "user":
      for block in content where block["type"] as? String == "tool_result" {
        guard let id = block["tool_use_id"] as? String, var step = steps.removeValue(forKey: id) else { continue }
        let parts = (block["content"] as? [[String: Any]])?.compactMap { $0["text"] as? String }
        step.finish(block["content"] as? String ?? parts?.joined(separator: "\n") ?? "", failed: block["is_error"] as? Bool == true)
        answer?.yield(.step(step))
      }
    case "control_request": Task { await permit(message) }
    case "control_response":
      guard let response = message["response"] as? [String: Any], let id = response["request_id"] as? String else { return }
      waiting.removeValue(forKey: id)?.resume(returning: Self.servers(in: response["response"] as? [String: Any] ?? [:]))
    case "result":
      let failed = message["is_error"] as? Bool == true && !interrupted
      answer?.yield(failed ? .failed(message["result"] as? String ?? "Claude couldn't answer.") : .done)
      finishAnswer()
    default: break
    }
  }

  private func finishAnswer() {
    answer?.finish()
    answer = nil
  }

  private static func servers(in response: [String: Any]) -> [ServerStatus] {
    (response["mcpServers"] as? [[String: Any]] ?? []).compactMap { server in
      guard let name = server["name"] as? String, let status = server["status"] as? String else { return nil }
      let config = server["config"] as? [String: Any]
      var connector: Connector?
      if server["source"] as? String == "claudeai", let id = config?["id"] as? String, let url = config?["url"] as? String {
        connector = Connector(id: id, name: name.hasPrefix("claude.ai ") ? String(name.dropFirst(10)) : name, url: url)
      }
      let hints = (server["tools"] as? [[String: Any]] ?? []).compactMap { tool -> (String, Bool)? in
        guard let name = tool["name"] as? String, let hint = (tool["annotations"] as? [String: Any])?["readOnly"] as? Bool else { return nil }
        return (name, hint)
      }
      return ServerStatus(name: name, status: status, connector: connector, readOnly: Dictionary(hints) { $1 })
    }
  }

  /// Claude asks before each tool call.
  private func permit(_ message: [String: Any]) async {
    guard let id = message["request_id"] as? String, let request = message["request"] as? [String: Any],
      request["subtype"] as? String == "can_use_tool", let tool = request["tool_name"] as? String
    else { return }
    let input = request["input"] as? [String: Any] ?? [:]
    var refusal = await refusal(of: tool, input)
    if refusal != nil, let toolbox, let approve = toolbox.approve, let (server, name) = Self.split(tool), toolbox.mayAsk(server: server, tool: name) {
      let approved = await approve(Step.title(server: server, tool: name), Step.readable(input))
      refusal = approved ? nil : "The user said no."
    }
    let decision: [String: Any] =
      refusal.map { ["behavior": "deny", "message": $0] } ?? ["behavior": "allow", "updatedInput": input]
    try? send(["type": "control_response", "response": ["subtype": "success", "request_id": id, "response": decision]])
  }

  private func refusal(of tool: String, _ input: [String: Any]) async -> String? {
    guard let toolbox else { return "The coach has no tools here." }
    if ["WebSearch", "WebFetch"].contains(tool) { return toolbox.web ? nil : "The coach can't use the web." }
    if ["Read", "Grep", "Glob"].contains(tool), let path = (input["file_path"] ?? input["path"]) as? String, toolbox.mayRead(path) { return nil }
    guard let (server, name) = Self.split(tool) else { return "That is outside what the coach may read." }
    let readOnly = server == Toolbox.ownServer ? nil : await servers().first { $0.name == server }?.readOnly[name]
    return toolbox.refusal(server: server, tool: name, readOnly: readOnly)
  }

  /// `mcp__server__tool`
  private static func split(_ tool: String) -> (server: String, tool: String)? {
    let parts = tool.components(separatedBy: "__")
    return parts.count >= 3 && parts[0] == "mcp" ? (parts[1], parts[2...].joined(separator: "__")) : nil
  }

  private func exited(_ process: Process) {
    guard process === self.process else { return }
    let reason = errors.trimmingCharacters(in: .whitespacesAndNewlines)
    answer?.yield(.failed(reason.isEmpty ? "Claude stopped." : reason))
    ended()
  }

  private func ended() {
    process = nil
    starting?.cancel()
    starting = nil
    finishAnswer()
    waiting.values.forEach { $0.resume(returning: []) }
    waiting = [:]
  }
}
