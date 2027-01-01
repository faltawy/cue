import Foundation

struct CueError: LocalizedError {
  let errorDescription: String?
  /// Where it was thrown, which is all the log says about it.
  let place: String
  init(_ message: String, file: StaticString = #fileID, line: UInt = #line) { (errorDescription, place) = (message, "\(file):\(line)") }
}

/// Something the assistant looked up or changed on the way to its answer.
struct Step: Codable, Equatable, Identifiable, Sendable {
  enum State: String, Codable, Sendable { case running, done, failed }
  let id: String
  let title: String
  var state = State.running
  var symbol: String?
  /// What was asked of the tool, and the beginning of what came back.
  var input: String?
  var output: String?
  /// Pages it found on the web.
  var sources: [Source]?
  /// The helper's step it belongs to.
  var parent: String?
}

struct Source: Codable, Equatable, Sendable {
  let title: String
  let url: URL
}

enum AssistantEvent: Sendable {
  case text(String)
  /// Empty for the ones that only say that they think.
  case thinking(String)
  /// Sent again with the same id when it ends.
  case step(Step)
  case done
  case failed(String)
}

/// One conversation with an AI. It sees only what it is sent and, for the coach's chat, the tools in its `Toolbox`.
protocol Assistant: Actor {
  /// Whether it still remembers what it was told.
  var remembers: Bool { get }
  /// `images` are PNGs.
  func ask(_ text: String, images: [Data]) -> AsyncStream<AssistantEvent>
  /// Stops the answer being written; what was said so far stays in the conversation.
  func interrupt()
  /// Gets ready ahead of the first question.
  func warmUp()
  /// Ends the conversation and forgets it.
  func stop()
}

extension Assistant {
  func warmUp() {}

  /// The whole answer at once.
  func reply(to text: String) async throws -> String {
    var reply = ""
    for await event in ask(text, images: []) {
      switch event {
      case .step, .thinking: break
      case .text(let piece): reply += piece
      case .done: return reply
      case .failed(let reason): throw CueError(reason)
      }
    }
    throw CueError("The answer was cut off.")
  }
}

/// How hard to think before answering, for the ones that can be told.
enum Effort: String, CaseIterable {
  case low, medium, high

  var name: String {
    switch self {
    case .low: "Quick"
    case .medium: "Balanced"
    case .high: "Deep"
    }
  }
}

enum AssistantProvider: String, CaseIterable, Identifiable {
  case claude, codex, openAI, gemini, openRouter, custom
  var id: Self { self }

  var name: String {
    switch self {
    case .claude: "Claude"
    case .codex: "Codex"
    case .openAI: "OpenAI"
    case .gemini: "Gemini"
    case .openRouter: "OpenRouter"
    case .custom: "Other"
    }
  }

  var detail: String {
    switch self {
    case .claude: "Runs Claude Code on this Mac with your own sign-in. Can use tools."
    case .codex: "Runs Codex on this Mac with your own sign-in. Can use tools. Slower: answers arrive in one piece."
    case .openAI, .gemini: "Uses your own key. Can't use tools."
    case .openRouter: "One key for models from many companies. Can't use tools."
    case .custom: "Any server that speaks OpenAI's API, such as Ollama or LM Studio on this Mac. Can't use tools."
    }
  }

  /// These run a command-line app that is already signed in.
  var isAgent: Bool { self == .claude || self == .codex }

  var baseURL: String {
    switch self {
    case .claude, .codex: ""
    case .openAI: "https://api.openai.com/v1"
    case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai"
    case .openRouter: "https://openrouter.ai/api/v1"
    case .custom: "http://localhost:11434/v1"
    }
  }
}

/// An app opened from Finder doesn't get the shell's PATH.
func findTool(_ name: String) -> URL? {
  let home = FileManager.default.homeDirectoryForCurrentUser.path
  return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.bun/bin", "\(home)/.volta/bin"]
    .map { "\($0)/\(name)" }.first(where: FileManager.default.isExecutableFile).map { URL(filePath: $0) }
}

extension Pipe {
  /// `FileHandle.bytes` reads every pipe on one thread, so a quiet stderr would hold up the answer.
  var lines: AsyncStream<String> {
    AsyncStream { out in
      nonisolated(unsafe) var rest = Data()
      fileHandleForReading.readabilityHandler = { handle in
        let data = handle.availableData
        guard !data.isEmpty else {
          handle.readabilityHandler = nil
          out.finish()
          return
        }
        rest.append(data)
        while let end = rest.firstIndex(of: 0x0A) {
          out.yield(String(decoding: rest[rest.startIndex..<end], as: UTF8.self))
          rest.removeSubrange(rest.startIndex...end)
        }
      }
    }
  }
}
