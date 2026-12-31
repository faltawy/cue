import SwiftUI

/// What the coach can reach besides the meeting: what is on first, then what could be.
struct ToolSettings: View {
  let app: AppModel
  @Bindable var settings: Settings
  @State private var found: [Connector]?
  @State private var problem: String?
  @State private var dialog: ToolDialog.Purpose?
  /// Counts the edits, so the rows connect again.
  @State private var edits = 0

  private var isClaude: Bool { settings.assistant == .claude }
  /// On the Claude account, but not turned on here.
  private var available: [Connector] { (found ?? []).filter { connector in !settings.connectors.contains { $0.id == connector.id } } }

  var body: some View {
    Text(
      "The coach can look things up while you talk, so you don't have to. It only reads. Before it changes anything, it shows you what and waits for your yes, unless you say it needn't."
    )
    .font(.reading).lineSpacing(4).foregroundStyle(Color.mutedForeground)
    if !settings.assistant.isAgent {
      ToolGroup {
        HStack(spacing: 12) {
          Text("\(settings.assistant.name) can't use tools. Claude and Codex can.").font(.ui).foregroundStyle(Color.foreground)
          Spacer()
          Button("Change the agent") { app.settingsPage = .coach }.buttonStyle(.cue(.secondary))
        }
        .padding(14)
      }
    }
    ToolGroup(title: "It can use") {
      ToolRow(symbol: "globe", name: "The web", about: "Searches and reads public pages.") {
        Toggle("The web", isOn: $settings.web).toggleStyle(CueSwitch())
      }
      Divided {
        ToolRow(
          symbol: "folder", name: settings.folder?.lastPathComponent ?? "A folder on this Mac",
          about: settings.folder.map { "\($0.shortPath). Every meeting starts with it; you can pick another beside the question." }
            ?? "A project, or a folder of notes. Every meeting starts with it, and you can pick another beside the question."
        ) {
          if settings.folder == nil {
            Button("Choose…") { settings.folder = chooseFolder() }.buttonStyle(.cue(.secondary))
          } else {
            MenuButton(
              "Folder options", "ellipsis",
              items: [
                MenuItem(title: "Choose another…", symbol: "folder") { if let folder = chooseFolder() { settings.folder = folder } },
                MenuItem(title: "Stop using it", symbol: "xmark", destructive: true) { settings.folder = nil },
              ])
          }
        }
      }
      if isClaude { ForEach($settings.connectors) { $connector in Divided { ConnectorRow(connector: $connector) { turnOff(connector) } } } }
      ForEach($settings.servers) { $server in
        Divided {
          ServerRow(server: $server, asks: isClaude, edits: edits) {
            dialog = .edit(server)
          } remove: {
            remove(server)
          }
        }
      }
    }
    more
    SettingRow(title: "Something else?", detail: "Most work tools can be connected with an address (MCP).", beside: true) {
      Button("Add a tool…") { dialog = .add }.buttonStyle(.cue(.secondary))
    }
    .sheet(item: $dialog) { purpose in
      ToolDialog(purpose: purpose, taken: Set(settings.servers.map(\.name)), asks: isClaude, save: save)
    }
    .task(id: settings.assistant) { if isClaude, found == nil { await look() } }
  }

  /// The user's Claude account already knows how to reach these.
  @ViewBuilder private var more: some View {
    if !isClaude {
      if settings.assistant == .codex {
        Text("The tools on your Claude account work when the coach runs on Claude.").font(.label).foregroundStyle(Color.mutedForeground)
      }
    } else if let problem {
      ToolGroup(title: "From your Claude account") {
        HStack(spacing: 12) {
          SettingHeading(title: "Couldn't see them", detail: problem)
          Spacer()
          Button("Try again") { Task { await look() } }.buttonStyle(.cue(.secondary))
        }
        .padding(14)
      }
    } else if found == nil {
      ToolGroup(title: "From your Claude account") {
        HStack(spacing: 10) {
          ProgressView().controlSize(.small)
          Text("Looking at what you have there…").font(.ui).foregroundStyle(Color.mutedForeground)
        }
        .padding(14)
      }
    } else if !available.isEmpty {
      ToolGroup(title: "Ready to turn on, from your Claude account") {
        ForEach(available) { connector in
          Divided(first: connector.id == available.first?.id) {
            ToolRow(symbol: connector.kind.symbol, name: connector.shortName, about: connector.kind.about) {
              Button("Turn on") { settings.connectors.append(connector) }.buttonStyle(.cue(.secondary))
            }
          }
        }
      }
    } else if settings.connectors.isEmpty {
      Text("Tools you connect on claude.ai show up here.").font(.label).foregroundStyle(Color.mutedForeground)
    }
  }

  private func look() async {
    problem = nil
    do { found = try await Claude.connectors() } catch { problem = error.localizedDescription }
  }

  private func turnOff(_ connector: Connector) { settings.connectors.removeAll { $0.id == connector.id } }

  private func save(_ server: ToolServer, replacing old: ToolServer?) {
    if let old, let index = settings.servers.firstIndex(where: { $0.name == old.name }) {
      settings.servers[index] = server
      edits += 1
    } else {
      settings.servers.append(server)
    }
  }

  private func remove(_ server: ToolServer) {
    do { try Keys.save("", for: ToolServer.account(server.name)) } catch { NSLog("the secret of a removed tool is still in the Keychain: \(error)") }
    settings.servers.removeAll { $0.name == server.name }
  }
}

/// Rows that belong together, in one card.
private struct ToolGroup<Content: View>: View {
  var title: String?
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let title { Text(title).font(.uiMedium).foregroundStyle(Color.foreground) }
      VStack(alignment: .leading, spacing: 0) { content }
        .frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: .rect(cornerRadius: Radius.xl)).outline(.border, Radius.xl)
    }
  }
}

/// A row with a line above it, unless it is the first.
private struct Divided<Content: View>: View {
  var first = false
  @ViewBuilder let content: Content

  var body: some View {
    if !first { Rectangle().fill(Color.border).frame(height: 1).padding(.leading, 54) }
    content
  }
}

private struct ToolRow<Control: View>: View {
  let symbol: String
  let name: String
  let about: String
  var problem = false
  @ViewBuilder let control: Control

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: symbol).font(.system(size: 13)).foregroundStyle(Color.foreground).frame(width: 28, height: 28)
        .background(Color.muted, in: .rect(cornerRadius: Radius.md))
      VStack(alignment: .leading, spacing: 1) {
        Text(name).font(.uiMedium).foregroundStyle(Color.foreground)
        Text(about).font(.label).foregroundStyle(problem ? Color.destructive : .mutedForeground).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      control
    }
    .padding(.horizontal, 14).padding(.vertical, 10)
  }
}

/// Whether it may change things there, in words.
struct ChangesChoice: View {
  @Binding var allowed: Bool
  let asks: Bool

  var body: some View {
    Choice(label: "Changes", options: [(false, asks ? "Asks first" : "Only reads"), (true, "Changes freely")], selection: $allowed)
  }
}

private struct ConnectorRow: View {
  @Binding var connector: Connector
  let turnOff: () -> Void

  var body: some View {
    ToolRow(symbol: connector.kind.symbol, name: connector.shortName, about: connector.kind.about) {
      if connector.isMail {
        Choice(label: "Drafts", options: [(false, "Asks before a draft"), (true, "Writes drafts")], selection: $connector.allowsChanges)
      } else {
        ChangesChoice(allowed: $connector.allowsChanges, asks: true)
      }
      IconButton("Turn off", "xmark", action: turnOff)
    }
  }
}

private struct ServerRow: View {
  @Binding var server: ToolServer
  /// Codex can't stop to ask.
  let asks: Bool
  let edits: Int
  let edit: () -> Void
  let remove: () -> Void
  private enum Status: Equatable {
    case checking
    case connected(Int)
    case failed(String)
  }
  @State private var status = Status.checking
  /// The server turned the secret down.
  @State private var refused = false

  private var about: String {
    guard server.enabled else { return "Paused." }
    return switch status {
    case .checking: "Connecting…"
    case .connected(let count): "Connected. It can do \(count) \(count == 1 ? "thing" : "things")."
    case .failed(let reason): reason
    }
  }
  private var failed: Bool { if case .failed = status { server.enabled } else { false } }

  var body: some View {
    ToolRow(symbol: failed ? "exclamationmark.triangle" : "puzzlepiece.extension", name: server.name, about: about, problem: failed) {
      if failed { Button(refused ? "Fix…" : "Try again") { if refused { edit() } else { Task { await check() } } }.buttonStyle(.cue(.secondary)) }
      if server.enabled, !failed { ChangesChoice(allowed: $server.allowsChanges, asks: asks) }
      MenuButton(
        "More", "ellipsis",
        items: [
          MenuItem(title: "Edit…", symbol: "pencil", run: edit),
          MenuItem(title: server.enabled ? "Pause" : "Use it again", symbol: server.enabled ? "pause" : "play") { server.enabled.toggle() },
          .divider, MenuItem(title: "Remove", symbol: "trash", destructive: true, run: remove),
        ])
    }
    .task(id: edits) { await check() }
  }

  private func check() async {
    guard let url = URL(string: server.url) else { return }
    (status, refused) = (.checking, false)
    do {
      let tools = try await ToolServerClient(url: url, header: server.header(secret: Keys.load(ToolServer.account(server.name)))).check().tools
      status = .connected(tools.count)
    } catch let problem as ToolServerClient.Problem {
      status = .failed(problem.localizedDescription)
      if case .other = problem {} else { refused = true }
    } catch is CancellationError {
      return
    } catch {
      status = .failed("Couldn't reach it. Is it running? \(error.localizedDescription)")
    }
  }
}

extension Connector {
  var isMail: Bool { name.hasPrefix("Gmail") }
  /// A second account of the same service has a code after its name.
  var shortName: String { name.replacing(#/ [0-9a-f]{8}$/#, with: " (another account)").capitalizedFirst }

  /// What the coach gets from the ones people often have.
  var kind: (symbol: String, about: String) {
    let known: [(String, String, String)] = [
      ("Gmail", "envelope", "Finds past emails with the people in the call. Never sends."),
      ("Google Calendar", "calendar", "Sees when you're free, and what comes next."),
      ("Google Drive", "doc.on.doc", "Finds and reads your documents."),
      ("Claude Docs", "doc.text", "Reads the documents you made with Claude."),
      ("Slack", "number", "Finds what was said in your channels."),
      ("Linear", "checklist", "Knows where an issue or a project stands."),
      ("Jira", "checklist", "Knows where an issue or a project stands."),
      ("Atlassian", "checklist", "Knows your issues and pages."),
      ("Asana", "checklist", "Knows where your tasks stand."),
      ("Notion", "book.closed", "Finds and reads your pages."),
      ("HubSpot", "person.2", "Knows your contacts, companies and deals."),
      ("Intercom", "bubble.left.and.bubble.right", "Finds past customer conversations."),
      ("ClickHouse", "cylinder.split.1x2", "Answers questions from your data."),
      ("Krisp", "waveform", "Searches the meetings you keep there."),
      ("Avoma", "waveform", "Searches the meetings you keep there."),
      ("Figma", "paintbrush", "Looks at your designs."),
      ("GitHub", "chevron.left.forwardslash.chevron.right", "Looks at your code and pull requests."),
      ("Stripe", "creditcard", "Looks up customers and payments."),
    ]
    return known.first { name.localizedLowercase.hasPrefix($0.0.localizedLowercase) }.map { ($0.1, $0.2) } ?? (
      "puzzlepiece.extension", "Looks things up in \(shortName)."
    )
  }
}
