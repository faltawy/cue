import ServiceManagement
import SwiftUI

/// Everything saves as it changes.
struct SettingsView: View {
  enum Page: String, CaseIterable {
    case general, appearance, transcription, coach, tools, updates
  }

  let app: AppModel
  let page: Page

  var body: some View {
    VStack(spacing: 0) {
      header
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          if let notice = app.notice { Notice(text: notice) { app.notice = nil } }
          switch page {
          case .general: GeneralSettings(app: app, settings: app.settings)
          case .appearance: AppearanceSettings(settings: app.settings)
          case .transcription: TranscriptionSettings(app: app, settings: app.settings)
          case .coach: CoachSettings(settings: app.settings)
          case .tools: ToolSettings(app: app, settings: app.settings)
          case .updates: UpdateSettings(app: app, settings: app.settings)
          }
        }
        .frame(maxWidth: 600, alignment: .leading).padding(32).frame(maxWidth: .infinity)
      }
      .id(page)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .foregroundStyle(Color.foreground)
  }

  private var header: some View {
    HStack(spacing: 8) {
      Text("Settings").font(.strong).fixedSize()
      Spacer(minLength: 8)
      ViewThatFits(in: .horizontal) {
        Segmented(options: pages, selection: shown, news: app.updates.isReady ? .updates : nil, plain: app.tabs.several)
        Choice(label: "Page", options: pages.map { ($0.value, $0.label) }, selection: shown)
      }
      if !app.tabs.several {
        Spacer(minLength: 8)
        NewTabButton(app: app)
        RecordButton(app: app)
      }
    }
    .padding(.horizontal, 16).pageHeader(app.tabs)
  }

  private var pages: [(value: Page, label: String)] { Page.allCases.map { ($0, $0.rawValue.capitalizedFirst) } }
  private var shown: Binding<Page> { Binding(get: { page }, set: { app.openSettings($0) }) }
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
  }
}

private struct TranscriptionSettings: View {
  let app: AppModel
  @Bindable var settings: Settings

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingHeading(title: "Provider", detail: "Turns the call into text. Switch whenever you like; each keeps its own key.")
      ForEach(SpeechProvider.allCases) { ProviderRow(provider: $0, settings: settings) }
    }
    SettingRow(title: "Names and words", detail: "People, companies and products to spell right.") {
      TagField(prompt: "For example: Acme, Khaled", known: app.library.people, tags: $settings.terms)
    }
    VoiceSettings(app: app)
  }
}

/// Whether voices are recognised, and whose.
private struct VoiceSettings: View {
  let app: AppModel
  @State private var downloading = false

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingRow(
        title: "Recognise voices",
        detail:
          "Once you name someone, Cue suggests the name when they are in another call. What it knows of a voice stays on this Mac, and turning this off deletes it.",
        beside: true
      ) {
        if downloading {
          ProgressView().controlSize(.small)
        } else {
          Toggle("Recognise voices", isOn: isOn).toggleStyle(CueSwitch())
        }
      }
      if app.settings.knowsVoices {
        if app.voices.people.isEmpty {
          Text("Nobody yet. Click a name in a transcript and type who it is.").font(.label).foregroundStyle(Color.mutedForeground)
        } else {
          Flow(spacing: 6) { ForEach(app.voices.people, id: \.self) { name in TagChip(text: name) { app.voices.forget(name) } } }
        }
      }
    }
  }

  private var isOn: Binding<Bool> {
    Binding {
      app.settings.knowsVoices
    } set: { on in
      downloading = on
      Task {
        await app.knowVoices(on)
        downloading = false
      }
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
            if !provider.hints.isEmpty { ExpectedLanguages(provider: provider, chosen: $settings.expected) }
            Text("The call's audio goes to \(provider.name) and nowhere else. The key stays in your Keychain.").font(.label).foregroundStyle(
              Color.mutedForeground)
          }
        }
      }
    }
    .padding(12).background(Color.card, in: .rect(cornerRadius: Radius.xl)).outline(selected ? .primary : .border, Radius.xl)
  }
}

/// The languages a service should expect. It may be told none.
private struct ExpectedLanguages: View {
  let provider: SpeechProvider
  @Binding var chosen: [String]

  var body: some View {
    SettingRow(title: "Languages", detail: "What people speak in your calls. Others are written down too, only less well.") {
      TagField(
        prompt: "Add a language", known: provider.hints.map(name).sorted { $0.localizedStandardCompare($1) == .orderedAscending }, anything: false,
        tags: names)
    }
  }

  private func name(_ code: String) -> String { Locale.current.localizedString(forLanguageCode: code) ?? code }

  private var names: Binding<[String]> {
    Binding {
      chosen.filter(provider.hints.contains).map(name)
    } set: { names in
      // Another service may know the ones this one doesn't.
      chosen = names.compactMap { one in provider.hints.first { name($0) == one } } + chosen.filter { !provider.hints.contains($0) }
    }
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
