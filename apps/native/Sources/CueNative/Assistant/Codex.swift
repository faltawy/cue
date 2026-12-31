import Foundation

/// The user's own `codex`. Each question is one run that is handed the whole conversation, because only a one-off run can
/// leave the user's Codex settings, and the connectors in them, out of it.
actor Codex: Assistant {
  private static let off = ["shell_tool", "unified_exec", "apps", "plugins", "multi_agent", "browser_use", "computer_use", "view_image"]

  private let system: String
  private let model: String
  private let effort: Effort
  private let toolbox: Toolbox?
  private var history: [(who: String, text: String)] = []
  private var process: Process?
  private var interrupted = false

  init(system: String, model: String = "", effort: Effort = .low, toolbox: Toolbox? = nil) {
    (self.system, self.model, self.effort, self.toolbox) = (system, model, effort, toolbox)
  }

  var remembers: Bool { !history.isEmpty }

  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent> {
    history.append(("User", text))
    interrupted = false
    return AsyncStream { out in Task { await run(images, out) } }
  }

  func interrupt() {
    interrupted = true
    process?.terminate()
  }

  func stop() {
    interrupt()
    history = []
  }

  private func run(_ images: [Data], _ out: AsyncStream<AssistantEvent>.Continuation) async {
    defer { out.finish() }
    let folder = FileManager.default.temporaryDirectory.appending(path: "cue-codex-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    do {
      guard let codex = findTool("codex") else { throw CueError("Codex isn't installed on this Mac.") }
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let pictures = try images.enumerated().map { index, image in
        let file = folder.appending(path: "\(index).png")
        try image.write(to: file)
        return file.path
      }
      let tools = await Self.config(toolbox) { out.yield(.step($0)) }
      if interrupted {
        out.yield(.done)
        return
      }
      let process = Process()
      process.executableURL = codex
      let config =
        Self.off.map { "features.\($0)=false" }
        + [
          "web_search=\"\(toolbox?.web == true ? "live" : "disabled")\"", #"approval_policy="never""#, "project_doc_max_bytes=0",
          #"model_reasoning_effort="\#(effort.rawValue)""#,
        ] + tools
      process.arguments =
        ["exec", "--ephemeral", "--ignore-user-config", "--ignore-rules", "--skip-git-repo-check", "--sandbox", "read-only", "--json"]
        + (model.isEmpty ? [] : ["--model", model]) + pictures.flatMap { ["--image", $0] }
        + config.flatMap { ["-c", $0] } + ["-"]
      process.currentDirectoryURL = folder
      // The Codex sign-in pays, never an API key left in the environment.
      process.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("OPENAI_") && !$0.key.hasPrefix("CODEX_") }
        .merging(toolbox?.environment ?? [:]) { $1 }
      let (stdin, stdout, stderr) = (Pipe(), Pipe(), Pipe())
      (process.standardInput, process.standardOutput, process.standardError) = (stdin, stdout, stderr)
      try process.run()
      self.process = process
      let errors = Task { await stderr.lines.reduce(into: "") { $0 += $1 + "\n" } }
      let conversation = history.map { "<message from=\"\($0.who)\">\n\($0.text)\n</message>" }.joined(separator: "\n")
      try stdin.fileHandleForWriting.write(
        contentsOf: Data("\(system)\n\nThe conversation so far. Reply to the last message with the reply only.\n\n\(conversation)".utf8))
      try stdin.fileHandleForWriting.close()

      var (answer, failure) = ("", "")
      for await line in stdout.lines {
        guard let event = try? JSONDecoder().decode(Event.self, from: Data(line.utf8)) else { continue }
        if let step = event.step { out.yield(.step(step)) }
        if event.item?.type == "reasoning", let thought = event.item?.text { out.yield(.thinking(thought + "\n\n")) }
        if event.item?.type == "agent_message", let text = event.item?.text { answer = text }
        if let message = event.error?.message ?? (event.type == "error" ? event.message : nil) { failure = message }
      }
      if interrupted {
        out.yield(.done)
        return
      }
      guard !answer.isEmpty else {
        let reason = failure.isEmpty ? await errors.value : failure
        throw CueError(reason.isEmpty ? "Codex stopped before answering." : reason)
      }
      history.append(("You", answer))
      out.yield(.text(answer))
      out.yield(.done)
    } catch {
      out.yield(.failed(error.localizedDescription))
    }
  }

  /// Codex doesn't ask before a tool call, so it is only given the tools it may use.
  static func config(_ toolbox: Toolbox?, unreachable: (Step) -> Void) async -> [String] {
    guard let toolbox else { return [] }
    var settings: [String] = []
    for server in toolbox.servers {
      guard let url = URL(string: server.url) else { continue }
      do {
        let tools = try await ToolServerClient(url: url, header: server.header).check().tools
          .filter { toolbox.refusal(server: server.name, tool: $0.name, readOnly: $0.annotations?.readOnlyHint) == nil }.map(\.name)
        let key = "mcp_servers.\(server.name)"
        settings += [
          "\(key).url=\(quoted(server.url))", "\(key).enabled_tools=[\(tools.map(quoted).joined(separator: ","))]",
          "\(key).default_tools_approval_mode=\"approve\"",
        ]
        if let header = server.header { settings.append("\(key).env_http_headers={\(quoted(header.name))=\(quoted(server.variable))}") }
      } catch {
        unreachable(Step(id: "unreachable-\(server.name)", title: "Couldn't reach \(server.name): \(error.localizedDescription)", state: .failed))
      }
    }
    return settings
  }

  private static func quoted(_ text: String) -> String {
    (try? JSONEncoder().encode(text)).map { String(decoding: $0, as: UTF8.self).replacing("\\/", with: "/") } ?? "\"\""
  }

  private struct Event: Decodable {
    struct Item: Decodable {
      let id: String?
      let type: String
      let text: String?
      let server: String?
      let tool: String?
      let query: String?
      let status: String?
    }
    struct Failure: Decodable { let message: String }
    let type: String
    let item: Item?
    let error: Failure?
    let message: String?

    var step: Step? {
      guard let item, let id = item.id else { return nil }
      let state: Step.State = type == "item.completed" ? (item.status == "failed" ? .failed : .done) : .running
      return switch item.type {
      case "mcp_tool_call":
        Step(id: id, title: Step.title(server: item.server ?? "", tool: item.tool ?? ""), state: state, symbol: Step.symbol(tool: ""))
      case "web_search":
        Step(id: id, title: Step.title(tool: "WebSearch", input: ["query": item.query ?? ""]), state: state, symbol: Step.symbol(tool: "WebSearch"))
      default: nil
      }
    }
  }
}
