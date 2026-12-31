import SwiftUI

struct CoachSettings: View {
  @Bindable var settings: Settings
  @State private var signIn: SignIn?
  @State private var signingIn = false
  @State private var models: [String] = []
  @State private var problem: String?

  var body: some View {
    calls
    SettingRow(title: "Agent", detail: settings.assistant.detail, beside: true) {
      Choice(label: "Agent", options: AssistantProvider.allCases.map { ($0, $0.name) }, selection: $settings.assistant)
    }
    .task(id: settings.assistant) {
      (signIn, models, problem) = (nil, [], nil)
      if settings.assistant.isAgent { signIn = await SignIn.check(settings.assistant) }
    }
    if settings.assistant.isAgent {
      account
    } else {
      if settings.assistant == .custom {
        SettingRow(title: "Address", detail: "Ends in /v1 for most servers.") {
          SettingField(prompt: AssistantProvider.custom.baseURL, text: $settings.customURL)
        }
      }
      SettingRow(
        title: settings.assistant == .custom ? "Key" : "\(settings.assistant.name) key",
        detail: settings.assistant == .custom
          ? "Leave it empty if the server doesn't need one."
          : "What you ask, with the transcript and notes, goes to \(settings.assistant.name). The key stays in your Keychain."
      ) {
        KeyField(account: settings.assistant.rawValue).id(settings.assistant)
      }
    }
    model
    if let problem { Notice(text: problem) }
    SettingRow(title: "Your instructions", detail: "Who you are and how the coach and the summary should answer. These win over Cue's own.") {
      SettingField(prompt: "For example: keep it short, never promise dates.", text: $settings.instructions, lines: 2...6)
    }
    SettingRow(
      title: "What it remembers",
      detail: "One fact per line, used in every meeting. The coach adds to it when you ask, and you can change anything here."
    ) {
      SettingField(prompt: "Nothing yet. Try telling the coach: remember that I prefer short answers.", text: $settings.memory, lines: 2...8)
    }
    SettingSwitch(
      title: "Speak up during calls",
      detail:
        "The coach suggests a line when it matters, and looks up what you were asked. At most once a minute and four times in ten minutes. Seamless mode doesn't show them; they are in Cue.",
      isOn: $settings.nudges)
  }

  @ViewBuilder private var calls: some View {
    SettingRow(
      title: "During calls",
      detail: settings.coachMode == .window
        ? "A small window with the transcript and the coach. It goes anywhere on the screen."
        : "A bar at the top of the screen to ask in, and what is said as subtitles at the bottom.", beside: true
    ) {
      Segmented(options: [(.window, "Small window"), (.seamless, "Seamless")], selection: $settings.coachMode)
    }
    if settings.coachMode == .seamless {
      SettingRow(
        title: "The bar",
        detail: settings.barStays ? "Small at the top all through the call." : "Comes with ⇧⌘K, and when something needs your answer.",
        beside: true
      ) {
        Segmented(options: [(true, "Always there"), (false, "When called")], selection: $settings.barStays)
      }
      SettingRow(title: "Subtitles", detail: "The last two rows of what is being said. Clicks go through them.", beside: true) {
        Segmented(options: [(.band, "On a band"), (.shadow, "Shadow"), (.off, "Off")], selection: $settings.subtitles)
      }
      if settings.subtitles != .off {
        SettingRow(title: "Subtitle size", detail: "As large as it is here.", beside: true) {
          Segmented(options: SubtitleSize.allCases.map { ($0, $0.rawValue.capitalized) }, selection: $settings.subtitleSize)
        }
        SubtitleSample(settings: settings)
        SettingSwitch(title: "Subtitles for your own words", detail: "Off, they show only what others say.", isOn: $settings.subtitlesMe)
      }
    }
  }

  private var account: some View {
    SettingRow(title: "Account", detail: accountDetail, beside: true) {
      if signingIn {
        ProgressView().controlSize(.small)
      } else if signIn == .signedOut {
        Button("Sign in…") {
          signingIn = true
          Task {
            do { try await SignIn.start(settings.assistant) } catch { problem = error.localizedDescription }
            signIn = await SignIn.check(settings.assistant)
            signingIn = false
          }
        }
        .buttonStyle(.cue(.secondary))
      }
    }
  }

  private var accountDetail: String {
    if signingIn { return "Finish signing in in your browser." }
    return switch signIn {
    case nil: "Checking…"
    case .missing: "\(settings.assistant == .claude ? "Claude Code" : "Codex") isn't installed on this Mac."
    case .signedOut: "Not signed in."
    case .signedIn(let who): who.isEmpty ? "Signed in." : "Signed in as \(who)."
    }
  }

  @ViewBuilder private var model: some View {
    if settings.assistant == .claude {
      SettingRow(title: "Model", detail: "Sonnet is the default. Opus is slower and smarter.") {
        Segmented(options: [("sonnet", "Sonnet"), ("opus", "Opus"), ("haiku", "Haiku")], selection: $settings.model)
      }
    } else {
      SettingRow(
        title: "Model", detail: settings.assistant == .codex ? "Leave it empty for Codex's default." : "Pick one from the list, or type its name."
      ) {
        HStack(spacing: 8) {
          SettingField(prompt: settings.assistant == .codex ? "Default" : "Model name", text: $settings.model)
          if !settings.assistant.isAgent {
            if models.isEmpty {
              Button("List models") {
                Task {
                  problem = nil
                  do { models = try await ChatAPI.models(of: settings.server) } catch { problem = error.localizedDescription }
                }
              }
              .buttonStyle(.cue(.secondary))
            } else {
              Choice(label: "Model", options: models.map { ($0, $0) }, selection: $settings.model)
            }
          }
        }
      }
    }
  }
}
