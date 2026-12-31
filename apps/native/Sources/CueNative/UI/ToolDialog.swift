import SwiftUI

/// Connects a tool, or changes one. For a new one it asks for the address first, then only for what that server needs.
struct ToolDialog: View {
  enum Purpose: Identifiable {
    case add
    case edit(ToolServer)

    var server: ToolServer? { if case .edit(let server) = self { server } else { nil } }
    var id: String { server?.name ?? "" }
  }
  private enum Kind: Hashable { case none, token, password, header }

  let purpose: Purpose
  let taken: Set<String>
  /// Codex can't stop to ask.
  let asks: Bool
  let save: (_ server: ToolServer, _ old: ToolServer?) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var url: String
  @State private var name: String
  /// Nil until a new server has answered.
  @State private var kind: Kind?
  @State private var user = ""
  @State private var headerName = ""
  @State private var secret = ""
  @State private var allowsChanges: Bool
  @State private var busy = false
  @State private var problem: String?

  init(purpose: Purpose, taken: Set<String>, asks: Bool, save: @escaping (_ server: ToolServer, _ old: ToolServer?) -> Void) {
    (self.purpose, self.taken, self.asks, self.save) = (purpose, taken, asks, save)
    let server = purpose.server
    _url = State(initialValue: server?.url ?? "")
    _name = State(initialValue: server?.name ?? "")
    _allowsChanges = State(initialValue: server?.allowsChanges ?? false)
    switch server?.auth {
    case nil: break
    case .none?: _kind = State(initialValue: Kind.none)
    case .token?: _kind = State(initialValue: .token)
    case .basic(let user)?:
      _kind = State(initialValue: .password)
      _user = State(initialValue: user)
    case .header(let name)?:
      _kind = State(initialValue: .header)
      _headerName = State(initialValue: name)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 4) {
        Text(purpose.server.map { "Edit \($0.name)" } ?? "Add a tool").font(.title_).foregroundStyle(Color.foreground)
        if purpose.server == nil {
          Text("Look for “MCP” in the tool's own settings or help pages. The address often ends in /mcp.")
            .font(.label).foregroundStyle(Color.mutedForeground).fixedSize(horizontal: false, vertical: true)
        }
      }
      labelled("Address") { SettingField(prompt: "https://example.com/mcp", text: $url) }
      if let kind { details(kind) }
      if let problem { Notice(text: problem) }
      HStack(spacing: 8) {
        Spacer()
        Button("Cancel") { dismiss() }.buttonStyle(.cue(.secondary)).keyboardShortcut(.cancelAction)
        Button(action: kind == nil ? find : connect) {
          Text(busy ? "Connecting…" : kind == nil ? "Continue" : purpose.server == nil ? "Add" : "Save")
        }
        .buttonStyle(.cue(.primary)).keyboardShortcut(.defaultAction).disabled(busy || incomplete)
      }
    }
    .padding(22).frame(width: 440).background(Color.popover).presentationBackground(Color.popover)
  }

  @ViewBuilder private func details(_ kind: Kind) -> some View {
    labelled("Name") { SettingField(prompt: "crm", text: $name) }
    labelled("Signs in with") {
      Segmented(
        options: [(.none, "Nothing"), (.token, "Token"), (.password, "Password"), (.header, "Header")],
        selection: Binding {
          kind
        } set: {
          self.kind = $0
        })
    }
    if kind == .password { labelled("User name") { SettingField(prompt: "", text: $user) } }
    if kind == .header { labelled("Header") { SettingField(prompt: "X-API-Key", text: $headerName) } }
    if kind != .none {
      labelled(kind == .token ? "Token" : kind == .password ? "Password" : "Value") {
        SettingField(prompt: keepsSecret ? "Leave empty to keep the saved one" : "Stays in your Keychain", text: $secret, secret: true)
      }
    }
    SettingRow(title: "Changes", detail: "Whether the coach may change things there.", beside: true) {
      ChangesChoice(allowed: $allowsChanges, asks: asks)
    }
  }

  private func labelled(_ title: String, @ViewBuilder field: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.labelMedium).foregroundStyle(Color.mutedForeground)
      field()
    }
  }

  private var address: URL? {
    URL(string: url.trimmingCharacters(in: .whitespaces)).flatMap { ["http", "https"].contains($0.scheme) && $0.host() != nil ? $0 : nil }
  }

  private var auth: ToolServer.Auth {
    switch kind {
    case nil, .none?: .none
    case .token?: .token
    case .password?: .basic(user: user)
    case .header?: .header(name: headerName)
    }
  }

  /// The saved secret is only for the place and the sign-in it was given for.
  private var keepsSecret: Bool { Self.keepsSecret(of: purpose.server, at: address, auth: auth) }

  static func keepsSecret(of server: ToolServer?, at address: URL?, auth: ToolServer.Auth) -> Bool {
    guard let server, server.auth != .none, server.auth == auth, let old = URL(string: server.url), let address else { return false }
    return old.scheme == address.scheme && old.host() == address.host() && old.port == address.port
  }

  private var incomplete: Bool {
    guard let kind else { return url.isEmpty }
    return url.isEmpty || name.isEmpty || kind == .password && user.isEmpty || kind == .header && headerName.isEmpty
      || kind != .none && secret.isEmpty && !keepsSecret
  }

  /// Asks a new server what it needs.
  private func find() {
    attempt { address in
      do {
        let server = try await ToolServerClient(url: address).check()
        (kind, name) = (Kind.none, suggested(server.name ?? address.host() ?? ""))
      } catch let failure as ToolServerClient.Problem {
        switch failure {
        case .needsToken(let browser):
          (kind, name) = (.token, suggested(address.host() ?? ""))
          if browser { problem = "This server usually signs in through the browser, which Cue can't do. A token works if it gives you one." }
        case .needsPassword: (kind, name) = (.password, suggested(address.host() ?? ""))
        case .other(let reason): problem = reason
        }
      }
    }
  }

  private func suggested(_ text: String) -> String {
    let parts = text.lowercased().split(separator: ".").filter { !["www", "mcp", "api", "com"].contains($0) && Int($0) == nil }
    return (parts.first.map(String.init) ?? "").replacing(#/[^a-z0-9_-]+/#, with: "-")
  }

  private func connect() {
    let old = purpose.server
    guard name.wholeMatch(of: #/[a-z0-9-]+/#) != nil else {
      problem = "Use lowercase letters, digits and - for the name."
      return
    }
    guard name != Toolbox.ownServer, name == old?.name || !taken.contains(name) else {
      problem = "That name is taken."
      return
    }
    attempt { address in
      let key = keepsSecret && secret.isEmpty ? Keys.load(ToolServer.account(old?.name ?? "")) : secret
      let server = ToolServer(name: name, url: address.absoluteString, auth: auth, allowsChanges: allowsChanges, enabled: old?.enabled ?? true)
      // A new name alone shouldn't wait for a server that is off.
      if server.url != old?.url || server.auth != old?.auth || !secret.isEmpty {
        _ = try await ToolServerClient(url: address, header: server.header(secret: key)).check()
      }
      try Keys.save(auth == .none ? "" : key, for: ToolServer.account(name))
      if let old, old.name != name { try Keys.save("", for: ToolServer.account(old.name)) }
      save(server, old)
      dismiss()
    }
  }

  private func attempt(_ work: @escaping (URL) async throws -> Void) {
    guard let address else {
      problem = "Enter an address that starts with http:// or https://."
      return
    }
    (busy, problem) = (true, nil)
    Task {
      defer { busy = false }
      do { try await work(address) } catch let failure as ToolServerClient.Problem { problem = failure.localizedDescription } catch {
        problem = "Couldn't reach it: \(error.localizedDescription)"
      }
    }
  }
}
