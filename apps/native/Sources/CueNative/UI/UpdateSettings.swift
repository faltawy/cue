import SwiftUI

/// Which version this is, whether there is a newer one, and what that brings.
struct UpdateSettings: View {
  let app: AppModel
  @Bindable var settings: Settings

  private var updates: Updates { app.updates }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 12) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40)
        SettingHeading(title: "Cue \(Updates.version)", detail: status)
        Spacer(minLength: 0)
        if updates.busy { ProgressView().controlSize(.small) }
        if updates.isReady {
          Button("Restart to update") { updates.restart() }.buttonStyle(.cue(.primary)).disabled(app.updateWaits != nil)
        } else {
          Button("Check now") { Task { await updates.check() } }.buttonStyle(.cue(.secondary)).disabled(updates.busy)
        }
      }
      .padding(12)
      if let version, !updates.notes.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          Text("New in \(version)").font(.uiMedium)
          MarkdownText(updates.notes)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).hairline(.top)
      }
    }
    .background(Color.card, in: .rect(cornerRadius: Radius.xl)).outline(.border, Radius.xl)
    SettingSwitch(
      title: "Update by itself",
      detail: Updates.released
        ? "Looks for a new version every few hours, and installs it when you quit or restart Cue. Nothing about you is sent."
        : "This copy was built on this Mac, so it only looks when you ask. A released one does it by itself.",
      isOn: Updates.released ? $settings.updates : .constant(false)
    )
    .disabled(!Updates.released)
  }

  private var version: String? {
    switch updates.state {
    case .downloading(let version), .ready(let version): version
    case .idle, .checking, .failed: nil
    }
  }

  private var status: String {
    switch updates.state {
    case .idle: updates.checked.map { "No newer version. Checked at \($0.formatted(date: .omitted, time: .shortened))." } ?? "Not checked yet."
    case .checking: "Checking…"
    case .downloading(let version): "Downloading \(version)…"
    case .ready(let version): app.updateWaits ?? "\(version) is ready. It is installed when you quit or restart Cue."
    case .failed(let problem): problem
    }
  }
}
