import ServiceManagement
import SwiftUI

/// Takes the whole window. Everything saves as it changes.
struct SettingsView: View {
  enum Page: String, CaseIterable {
    case general, appearance, transcription, coach, tools

    var symbol: String {
      switch self {
      case .general: "gearshape"
      case .appearance: "paintpalette"
      case .transcription: "waveform"
      case .coach: "bubble.left"
      case .tools: "wrench.and.screwdriver"
      }
    }
  }

  let app: AppModel
  let page: Page

  var body: some View {
    HStack(spacing: 0) {
      navigation.panel().frame(width: 260)
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          Text(page.rawValue.capitalizedFirst).font(.pageTitle)
          if let notice = app.notice { Notice(text: notice) }
          switch page {
          case .general: GeneralSettings(app: app, settings: app.settings)
          case .appearance: AppearanceSettings(settings: app.settings)
          case .transcription: TranscriptionSettings(settings: app.settings, people: app.library.people)
          case .coach: CoachSettings(settings: app.settings)
          case .tools: ToolSettings(app: app, settings: app.settings)
          }
        }
        .frame(maxWidth: 600, alignment: .leading).padding(.horizontal, 32).padding(.vertical, 48).frame(maxWidth: .infinity)
      }
      .id(page)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .foregroundStyle(Color.foreground)
  }

  private var navigation: some View {
    VStack(alignment: .leading, spacing: 1) {
      Button {
        app.closeSettings()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "chevron.left").font(.system(size: 11, weight: .medium))
          Text("Back")
        }
      }
      .buttonStyle(.cue(.ghost)).keyboardShortcut(.cancelAction).help("Back to your meetings (Esc)").padding(.top, 48).padding(.bottom, 8)
      ForEach(Page.allCases, id: \.self) { item in
        PageRow(page: item, selected: item == page) { app.settingsPage = item }
      }
      Spacer()
      if app.recorder.state != .idle { RecordButton(app: app) }
    }
    .padding(.horizontal, 8).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct PageRow: View {
  let page: SettingsView.Page
  let selected: Bool
  let open: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: open) {
      HStack(spacing: 8) {
        Image(systemName: page.symbol).font(.system(size: 12)).foregroundStyle(Color.mutedForeground).frame(width: 18)
        Text(page.rawValue.capitalizedFirst).font(selected ? .uiMedium : .ui).foregroundStyle(Color.foreground)
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).frame(height: 32)
      .sidebarRow(selected: selected, hovering: hovering)
    }
    .buttonStyle(.bare).onHover { hovering = $0 }.accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private struct GeneralSettings: View {
  let app: AppModel
  @Bindable var settings: Settings
  @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

  var body: some View {
    SettingSwitch(
      title: "Offer to record calls", detail: "A small window asks when Zoom, Meet, Slack or another call app starts using the microphone.",
      isOn: $settings.offersCalls)
    SettingSwitch(
      title: "Use your calendar", detail: "Names recordings after your meetings, tells the coach who is invited, and shows what's next.",
      isOn: Binding(get: { settings.usesCalendar }, set: { on in Task { await app.useCalendar(on) } }))
    SettingSwitch(
      title: "Hide Cue while recording", detail: "Keeps it out of screenshots and out of the screen you share. Turn it off to take a screenshot.",
      isOn: $settings.hidden)
    SettingSwitch(
      title: "Tell me when a summary is ready", detail: "A notification, when you are in another app.",
      isOn: Binding(get: { settings.notifies }, set: { on in Task { await app.notify(on) } }))
    SettingSwitch(
      title: "Find meetings in Spotlight", detail: "Titles, notes and summaries show up in the Mac's own search. They stay on this Mac.",
      isOn: Binding(get: { settings.inSpotlight }, set: app.showInSpotlight))
    SettingSwitch(title: "Open at login", detail: "Ready in the menu bar before your first call.", isOn: $opensAtLogin)
      .onChange(of: opensAtLogin) {
        do { try opensAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch {
          app.notice = "Couldn't change it: \(error.localizedDescription)"
          opensAtLogin = SMAppService.mainApp.status == .enabled
        }
      }
    SettingRow(title: "Meetings from the old Cue", detail: "Copies any that aren't here yet. The old app keeps its own.", beside: true) {
      Button("Import") { app.importFromCue() }.buttonStyle(.cue(.secondary))
    }
    if Updates.released {
      SettingSwitch(
        title: "Update by itself",
        detail: "Gets new versions from GitHub, and installs them when you quit or restart Cue. Nothing about you is sent.",
        isOn: $settings.updates)
      UpdateRow(app: app)
    }
  }
}

private struct UpdateRow: View {
  let app: AppModel

  var body: some View {
    SettingRow(title: "Cue \(Updates.version)", detail: detail, beside: true) {
      if case .ready = app.updates.state {
        Button("Restart to update") { app.updates.restart() }.buttonStyle(.cue(.primary)).disabled(app.updateWaits != nil)
      } else {
        Button("Check now") { Task { await app.updates.check() } }.buttonStyle(.cue(.secondary)).disabled(busy)
      }
    }
  }

  private var busy: Bool {
    switch app.updates.state {
    case .checking, .downloading: true
    case .idle, .ready, .failed: false
    }
  }

  private var detail: String {
    switch app.updates.state {
    case .idle: app.updates.checked.map { "Up to date, checked at \($0.formatted(date: .omitted, time: .shortened))." } ?? "Not checked yet."
    case .checking: "Checking…"
    case .downloading(let version): "Downloading \(version)…"
    case .ready(let version): app.updateWaits ?? "\(version) is ready."
    case .failed(let problem): problem
    }
  }
}

private struct TranscriptionSettings: View {
  @Bindable var settings: Settings
  let people: [String]

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingHeading(title: "Provider", detail: "Turns the call into text. Switch whenever you like; each keeps its own key.")
      ForEach(SpeechProvider.allCases) { ProviderRow(provider: $0, settings: settings) }
    }
    SettingRow(title: "Names and words", detail: "People, companies and products to spell right.") {
      TagField(prompt: "For example: Acme, Khaled", known: people, tags: $settings.terms)
    }
  }
}

/// A transcription provider; the chosen one opens to take its key.
private struct ProviderRow: View {
  let provider: SpeechProvider
  @Bindable var settings: Settings

  private var selected: Bool { settings.speech == provider }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Button {
        settings.speech = provider
      } label: {
        HStack(spacing: 10) {
          Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 14)).foregroundStyle(
            selected ? Color.primary : .mutedForeground)
          SettingHeading(title: provider.name, detail: provider.detail)
          Spacer(minLength: 0)
        }
        .contentShape(.rect)
      }
      .buttonStyle(.bare).accessibilityAddTraits(selected ? .isSelected : [])
      if selected {
        Group {
          if let local = provider.local {
            LocalLanguagePicker(speech: local, chosen: $settings.languages).id(provider)
          } else {
            KeyField(account: provider.rawValue)
            Text("The call's audio goes to \(provider.name) and nowhere else. The key stays in your Keychain.").font(.label).foregroundStyle(
              Color.mutedForeground)
          }
        }
      }
    }
    .padding(12).background(Color.card, in: .rect(cornerRadius: Radius.xl)).outline(selected ? .primary : .border, Radius.xl)
  }
}

/// The languages to listen for, which have to be on this Mac first.
private struct LocalLanguagePicker: View {
  let speech: any LocalSpeech.Type
  @Binding var chosen: [Locale]
  @State private var languages: [Locale] = []
  @State private var missing: [Locale] = []
  @State private var ready = false
  @State private var downloading = false
  @State private var problem: String?

  var body: some View {
    Group {
      if speech.takesSeveral {
        TagField(prompt: "Add a language", known: languages.map(LocalLanguage.name), anything: false, tags: names)
      } else {
        Choice(label: "Language", options: languages.map { ($0, LocalLanguage.name(of: $0)) }, selection: first)
      }
    }
    .task(id: chosen) { await look() }
    HStack(spacing: 8) {
      if downloading {
        ProgressView().controlSize(.small)
        Text("Downloading…").font(.label).foregroundStyle(Color.mutedForeground)
      } else if !missing.isEmpty {
        Button("Download \(missing.map(LocalLanguage.name).formatted())") { download() }.buttonStyle(.cue(.primary))
      } else if ready {
        Label(chosen.count > 1 && speech.takesSeveral ? "Ready. Cue hears which one is spoken." : "Ready", systemImage: "checkmark").font(.label)
          .foregroundStyle(Color.mutedForeground)
      }
    }
    if let problem { Notice(text: problem) }
  }

  private var names: Binding<[String]> {
    Binding {
      chosen.map(LocalLanguage.name)
    } set: { names in
      chosen = names.compactMap { name in languages.first { LocalLanguage.name(of: $0) == name } }
    }
  }
  private var first: Binding<Locale> { Binding(get: { chosen.first ?? .current }, set: { chosen = [$0] }) }

  private func look() async {
    problem = nil
    if languages.isEmpty { languages = await speech.languages() }
    // The Mac writes its languages its own way, such as en_EG.
    let known = chosen.compactMap { language in
      languages.contains(language) ? language : languages.first { $0.language.languageCode == language.language.languageCode }
    }
    if known != chosen, !known.isEmpty { chosen = known }
    let wanted = speech.takesSeveral ? known : Array(known.prefix(1))
    let here = await speech.ready(wanted)
    (missing, ready) = (wanted.filter { !here.contains($0) }, !here.isEmpty)
  }

  private func download() {
    downloading = true
    Task {
      do { for language in missing { try await speech.download(language) } } catch {
        problem = "Couldn't download it: \(error.localizedDescription)"
      }
      let failed = problem
      await look()
      (problem, downloading) = (failed, false)
    }
  }
}
