import SwiftUI

/// Where the user asks the coach. `/` brings up skills and commands, `@` past meetings.
struct Composer: View {
  let app: AppModel
  @Bindable var meeting: Meeting
  let live: Bool
  /// What the last answer suggests asking next.
  let next: String?
  var startsTyping = false
  /// One line without a box, with everything else under it.
  var slim = false
  @State private var attachments: [Attachment] = []
  @State private var skills: [Skill] = []
  @State private var highlighted = 0
  @State private var problem: String?
  @State private var picking = false
  @State private var picker = WindowPicker()
  @State private var pasting: Any?
  @FocusState private var typing: Bool

  private var coach: Coach { app.coach(for: meeting) }
  private var settings: Settings { app.settings }
  private var draft: String {
    get { coach.draft }
    nonmutating set { coach.draft = newValue }
  }

  var body: some View {
    Group {
      if slim {
        VStack(alignment: .leading, spacing: 10) {
          line
          Group {
            chosen
            suggested
            if query == nil {
              HStack(spacing: 2) {
                chips
                choices(namesFolder: false)
              }
            }
            if let problem { Notice(text: problem) }
          }
          .padding(.horizontal, 12)
        }
        .padding(.bottom, 12)
      } else {
        VStack(alignment: .leading, spacing: 8) {
          suggested
          if query == nil { chips }
          if let problem { Notice(text: problem) }
          box
        }
        .padding(12).hairline(.top)
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      attach(urls)
      return true
    }
    .fileImporter(isPresented: $picking, allowedContentTypes: [.image, .pdf, .text, .sourceCode, .json], allowsMultipleSelection: true) { result in
      attach((try? result.get()) ?? [])
    }
    .task(id: settings.folder(for: meeting.project)) {
      let folder = settings.folder(for: meeting.project)
      skills = await Task.detached { Skill.all(in: folder) }.value
    }
    .onChange(of: query?.words) { highlighted = 0 }
    .onChange(of: typing, initial: true) { watchPasting() }
    .onChange(of: coach.retyped) {
      guard let text = coach.retyped else { return }
      (draft, typing, coach.retyped) = (text, true, nil)
    }
    .onAppear { if startsTyping { typing = true } }
    .onDisappear {
      if let pasting { NSEvent.removeMonitor(pasting) }
      pasting = nil
      Task { await app.dictation.finish() }
    }
  }

  // MARK: The box

  private var box: some View {
    VStack(alignment: .leading, spacing: 6) {
      chosen
      field.font(.ui).padding(.horizontal, 8).padding(.top, 6)
      ViewThatFits(in: .horizontal) {
        controls(namesFolder: true)
        controls(namesFolder: false)
      }
    }
    .padding(6).background(Color.card, in: .rect(cornerRadius: Radius.xl2)).outline(typing ? .input : .border, Radius.xl2)
    .contentShape(.rect).pointerStyle(.horizontalText).onTapGesture { typing = true }
  }

  /// Leaves room at both ends for what is around it.
  private var line: some View {
    HStack(spacing: 6) {
      field.font(.asking)
      MenuButton("Add to your question", "plus", items: additions)
      if !live { microphone }
      send
    }
    .padding(.leading, 44).padding(.trailing, 46).padding(.vertical, 14).frame(minHeight: 56)
  }

  private var field: some View {
    TextField(
      text: Bindable(coach).draft,
      prompt: Text(app.dictation.listening ? "Listening…" : "Ask anything, or / for skills").foregroundStyle(Color.mutedForeground),
      axis: .vertical
    ) {
      EmptyView()
    }
    .lineLimit(1...8).textFieldStyle(.plain).lineSpacing(3).foregroundStyle(Color.foreground).focused($typing).onSubmit(submit)
    .onKeyPress(phases: [.down, .repeat], action: press)
  }

  /// What comes with the question, and what is being dictated.
  @ViewBuilder private var chosen: some View {
    if !attachments.isEmpty {
      Flow(spacing: 6) { ForEach(attachments) { item in AttachmentChip(item: item) { attachments.removeAll { $0.id == item.id } } } }
        .padding(.horizontal, 6).padding(.top, 4)
    }
    if !app.dictation.words.isEmpty {
      Text(app.dictation.words).font(.ui).foregroundStyle(Color.mutedForeground).padding(.horizontal, 8).direction(of: app.dictation.words)
    }
  }

  @ViewBuilder private var suggested: some View {
    let found = suggestions
    if let query, !found.isEmpty {
      SuggestionList(title: query.sign == "/" ? "Skills and commands" : "Past meetings", suggestions: found, highlighted: $highlighted, pick: pick)
    }
  }

  @ViewBuilder private var send: some View {
    if coach.answering, blank {
      round("stop.fill", "Stop (Esc)") { coach.interrupt() }.keyboardShortcut(.cancelAction)
    } else {
      round("arrow.up", "Send (⏎)", action: submit).disabled(blank).opacity(blank ? 0.35 : 1)
    }
  }

  /// In a narrow panel the folder is only its icon.
  private func controls(namesFolder: Bool) -> some View {
    HStack(spacing: 2) {
      MenuButton("Add to your question", "plus", items: additions)
      choices(namesFolder: namesFolder)
      Spacer(minLength: 4)
      if !live { microphone }
      send
    }
  }

  @ViewBuilder private func choices(namesFolder: Bool) -> some View {
    if settings.assistant == .claude { FolderMenu(app: app, meeting: meeting, named: namesFolder) }
    ModelMenu(app: app)
  }

  private var chips: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 6) {
        if live { Chip(text: Shortcut.catchUp.rawValue) { ask(Shortcut.catchUp.rawValue) }.keyboardShortcut("j").help("⌘J") }
        ForEach(questions, id: \.self) { text in Chip(text: text) { ask(text) } }
      }
    }
    .scrollIndicators(.never)
    // Fades out at the edge instead of cutting a word.
    .mask {
      HStack(spacing: 0) {
        Color.black
        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
      }
    }
  }

  private var questions: [String] {
    let usual =
      live
      ? ["What did they just ask?", "What should I say?", "What have I promised?"]
      : meeting.isEmpty ? [Shortcut.prepare.rawValue] : ["Draft a follow-up", "What did I promise?", "What's still open?"]
    return [next].compactMap(\.self).filter { !usual.contains($0) } + usual
  }

  private var microphone: some View {
    let listening = app.dictation.listening
    return IconButton(listening ? "Stop dictating" : "Dictate", listening ? "waveform" : "mic") {
      if listening {
        Task { await app.dictation.finish() }
      } else {
        Task { await app.dictate { draft += (draft.isEmpty || draft.last?.isWhitespace == true ? "" : " ") + $0 } }
      }
      typing = true
    }
    .foregroundStyle(listening ? Color.destructive : .mutedForeground)
  }

  private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.primaryForeground).frame(width: 28, height: 28)
        .background(
          Color.primary, in: .circle)
    }
    .buttonStyle(.bare).help(label).accessibilityLabel(label)
  }

  // MARK: Suggestions

  /// What is being typed after a `/` or an `@`, at the end of the draft.
  private var query: (sign: Character, words: String)? { Self.query(in: draft) }

  static func query(in draft: String) -> (sign: Character, words: String)? {
    guard let match = draft.firstMatch(of: #/(?:^|\s)([\/@])([^\s\/@]*)$/#), let sign = match.1.first else { return nil }
    return (sign, String(match.2))
  }

  private var suggestions: [Suggestion] {
    guard let query else { return [] }
    let all =
      query.sign == "/" ? commands + skills.map(suggestion) : app.library.meetings.filter { $0.id != meeting.id && !$0.isBlank }.map(suggestion)
    guard !query.words.isEmpty else { return Array(all.prefix(80)) }
    let words = query.words
    // Names that start with it come before the ones that only contain it.
    let starting = all.filter { $0.title.localizedLowercase.hasPrefix(words.localizedLowercase) }
    let ids = Set(starting.map(\.id))
    return Array((starting + all.filter { !ids.contains($0.id) && $0.title.localizedStandardContains(words) }).prefix(80))
  }

  private var commands: [Suggestion] {
    var all: [Suggestion] = []
    func add(_ title: String, _ about: String, _ symbol: String, run: @escaping () -> Void) {
      all.append(Suggestion(id: "command:\(title)", title: title, about: about, symbol: symbol, run: run))
    }
    if !meeting.isEmpty { add(Shortcut.catchUp.rawValue, "Where the meeting stands and what to do next", "clock") { ask(Shortcut.catchUp.rawValue) } }
    if !live {
      add(Shortcut.prepare.rawValue, "What is known about these people and this subject", "sparkle.magnifyingglass") {
        ask(Shortcut.prepare.rawValue)
      }
    }
    if !live, !meeting.transcript.lines.isEmpty {
      add("Review the meeting", "Promises, open questions and a follow-up", "checklist") { Task { await coach.review() } }
    }
    if !meeting.chat.isEmpty { add("New chat", "Forget this one and start again", "plus.bubble") { coach.newChat() } }
    return all
  }

  private func suggestion(_ skill: Skill) -> Suggestion {
    Suggestion(id: "skill:\(skill.name)", title: skill.name, about: skill.about, symbol: "wand.and.stars") {
      attach { [try .skill(skill)] }
    }
  }

  private func suggestion(_ meeting: Meeting) -> Suggestion {
    Suggestion(
      id: meeting.id, title: meeting.title.isEmpty ? "Untitled" : meeting.title, about: meeting.date.formatted(date: .abbreviated, time: .shortened),
      symbol: "calendar"
    ) { attachments.append(.meeting(meeting)) }
  }

  private func pick(_ suggestion: Suggestion) {
    if let query { draft.removeLast(query.words.count + 1) }
    suggestion.run()
    typing = true
  }

  private func press(_ key: KeyPress) -> KeyPress.Result {
    let found = suggestions
    switch key.key {
    case .upArrow where !found.isEmpty: highlighted = (highlighted + found.count - 1) % found.count
    case .downArrow where !found.isEmpty: highlighted = (highlighted + 1) % found.count
    case .tab where !found.isEmpty: pick(found[min(highlighted, found.count - 1)])
    case .escape where !found.isEmpty: draft.removeLast((query?.words.count ?? 0) + 1)
    case .upArrow where draft.isEmpty:
      guard let last = meeting.chat.last(where: { $0.kind == .question }) else { return .ignored }
      draft = last.text
    case .return where key.modifiers.contains(.shift): NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor), to: nil, from: nil)
    case .delete where draft.isEmpty && !attachments.isEmpty: attachments.removeLast()
    default: return .ignored
    }
    return .handled
  }

  // MARK: Attaching

  private var additions: [MenuItem] {
    [
      MenuItem(title: "Use a skill", symbol: "wand.and.stars", detail: "/") { type("/") },
      MenuItem(title: "Add a past meeting", symbol: "calendar", detail: "@") { type("@") }, .divider,
      MenuItem(title: "Choose files…", symbol: "paperclip") { picking = true },
      MenuItem(title: "Show it a window…", symbol: "macwindow") { showWindow() },
      MenuItem(title: "Paste", symbol: "doc.on.clipboard", disabled: !canPaste, run: paste),
    ]
  }

  private func type(_ sign: String) {
    draft += (draft.isEmpty || draft.last?.isWhitespace == true ? "" : " ") + sign
    typing = true
  }

  private func attach(_ make: () throws -> [Attachment]) {
    do {
      attachments = Array((attachments + (try make())).prefix(8))
      problem = nil
    } catch { problem = error.localizedDescription }
  }

  private func attach(_ urls: [URL]) {
    attach { try urls.filter(\.isFileURL).map(Attachment.file) }
    typing = true
  }

  private func showWindow() {
    Task {
      do { if let picture = try await picker.picture() { attach { [.image(picture)].compactMap(\.self) } } } catch {
        problem = "Couldn't see it: \(error.localizedDescription)"
      }
      typing = true
    }
  }

  /// Something other than words, which the text field takes by itself.
  private var canPaste: Bool {
    NSPasteboard.general.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
      || NSPasteboard.general.string(forType: .string) == nil && NSPasteboard.general.canReadObject(forClasses: [NSImage.self])
  }

  private func paste() {
    let files = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    if !files.isEmpty { return attach(files) }
    let pictures = NSPasteboard.general.readObjects(forClasses: [NSImage.self]) as? [NSImage] ?? []
    attach { pictures.compactMap(Attachment.image) }
  }

  /// ⌘V with a picture or a file, which a text field would refuse.
  private func watchPasting() {
    if let pasting { NSEvent.removeMonitor(pasting) }
    pasting = nil
    guard typing else { return }
    pasting = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "v", canPaste else {
        return event
      }
      paste()
      return nil
    }
  }

  // MARK: Sending

  private var blank: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && attachments.isEmpty }

  private func submit() {
    let found = suggestions
    if !found.isEmpty { return pick(found[min(highlighted, found.count - 1)]) }
    guard !blank else { return }
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    let sending = attachments
    (draft, attachments, problem) = ("", [], nil)
    Task {
      await app.dictation.finish()
      await coach.ask(text.isEmpty ? (sending.texts.isEmpty ? "What do you see here?" : "Use this for our meeting.") : text, with: sending)
    }
  }

  private func ask(_ text: String) { Task { await coach.ask(text) } }
}

extension Meeting {
  /// Nothing to tell about it.
  fileprivate var isBlank: Bool { transcript.lines.isEmpty && notes.isEmpty && summary.isEmpty }
}

private struct Suggestion: Identifiable {
  let id: String
  let title: String
  let about: String
  let symbol: String
  let run: () -> Void
}

private struct SuggestionList: View {
  let title: String
  let suggestions: [Suggestion]
  @Binding var highlighted: Int
  let pick: (Suggestion) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title).font(.caption_).foregroundStyle(Color.mutedForeground).padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 2)
      ScrollViewReader { scroll in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) { ForEach(Array(suggestions.enumerated()), id: \.element.id) { row($1, at: $0) } }
            .padding(5)
        }
        .scrollIndicators(.never).onChange(of: highlighted) {
          if suggestions.indices.contains(highlighted) { scroll.scrollTo(suggestions[highlighted].id) }
        }
      }
      .frame(height: min(Double(suggestions.count) * 42 + 10, 262))
    }
    .background(Color.popover, in: .rect(cornerRadius: Radius.xl)).outline(.border, Radius.xl)
  }

  private func row(_ item: Suggestion, at index: Int) -> some View {
    Button {
      pick(item)
    } label: {
      HStack(spacing: 10) {
        Image(systemName: item.symbol).font(.system(size: 12)).foregroundStyle(Color.mutedForeground).frame(width: 16)
        VStack(alignment: .leading, spacing: 1) {
          Text(item.title).font(.uiMedium).foregroundStyle(Color.foreground)
          if !item.about.isEmpty { Text(item.about).font(.caption_).foregroundStyle(Color.mutedForeground) }
        }
        .lineLimit(1)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 8).frame(height: 42)
      .background(index == highlighted ? Color.accent : .clear, in: .rect(cornerRadius: Radius.md)).contentShape(.rect)
    }
    .buttonStyle(.bare).onHover { if $0 { highlighted = index } }.help(item.about)
  }
}

private struct AttachmentChip: View {
  let item: Attachment
  let remove: () -> Void
  @State private var hovering = false

  private var isImage: Bool { if case .image = item.content { true } else { false } }

  var body: some View {
    HStack(spacing: 6) {
      if case .image(let data) = item.content {
        Thumbnail(data: data, size: 40, radius: Radius.sm)
      } else {
        Image(systemName: item.symbol).font(.system(size: 11)).foregroundStyle(Color.mutedForeground)
        Text(item.name).font(.label).foregroundStyle(Color.foreground).lineLimit(1).truncationMode(.middle).frame(
          maxWidth: 170, alignment: .leading
        )
        .fixedSize()
      }
      Button(action: remove) {
        Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(hovering ? Color.foreground : .mutedForeground)
      }
      .buttonStyle(.bare).accessibilityLabel("Remove \(item.name)")
    }
    .padding(.leading, isImage ? 3 : 8).padding(.trailing, 8).frame(height: isImage ? 46 : 26)
    .background(Color.muted, in: .rect(cornerRadius: Radius.md)).onHover { hovering = $0 }
  }
}

/// The folder the coach reads in this meeting.
private struct FolderMenu: View {
  let app: AppModel
  let meeting: Meeting
  let named: Bool

  private var folder: URL? { app.settings.folder(for: meeting.project) }
  private var missing: URL? { if case .folder(let url) = meeting.project, folder == nil { url } else { nil } }

  var body: some View {
    MenuButton(help: folder.map { "The coach can read \($0.shortPath)" } ?? "Choose a folder the coach can read", style: .cue(.ghost), items: items) {
      HStack(spacing: 5) {
        Image(systemName: missing == nil ? "folder" : "questionmark.folder").font(.system(size: 11))
        if named {
          Text((folder ?? missing)?.lastPathComponent ?? "Folder").font(.label).lineLimit(1).truncationMode(.middle).frame(maxWidth: 96).fixedSize()
        }
        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
      }
    }
  }

  private var items: [MenuItem] {
    let standard = app.settings.folder
    var items = [
      MenuItem.heading(missing.map { "\($0.lastPathComponent) isn't there any more" } ?? "In this meeting, the coach reads"),
      MenuItem(
        title: standard?.lastPathComponent ?? "No folder", symbol: standard == nil ? "nosign" : "folder", detail: "Default",
        checked: meeting.project == .standard
      ) { app.use(.standard, in: meeting) },
    ]
    items += app.recentFolders.prefix(5).map { url in
      MenuItem(title: url.lastPathComponent, symbol: "folder", checked: meeting.project == .folder(url)) { app.use(.folder(url), in: meeting) }
    }
    if standard != nil {
      items.append(MenuItem(title: "No folder", symbol: "nosign", checked: meeting.project == .nothing) { app.use(.nothing, in: meeting) })
    }
    items += [
      .divider,
      MenuItem(title: "Another folder…", symbol: "folder.badge.plus") { if let url = chooseFolder() { app.use(.folder(url), in: meeting) } },
    ]
    if case .folder(let url) = meeting.project, folder != nil {
      items.append(
        MenuItem(title: "Use \(url.lastPathComponent) in every meeting", symbol: "pin") {
          app.settings.folder = url
          app.use(.standard, in: meeting)
          app.coachChanged()
        })
    }
    return items
  }
}

@MainActor func chooseFolder() -> URL? {
  let panel = NSOpenPanel()
  (panel.canChooseDirectories, panel.canChooseFiles, panel.prompt) = (true, false, "Choose")
  return panel.runModal() == .OK ? panel.url : nil
}

extension URL {
  var shortPath: String { path(percentEncoded: false).replacing(NSHomeDirectory(), with: "~", maxReplacements: 1) }
}

/// Which AI answers and how hard it thinks, in every meeting.
private struct ModelMenu: View {
  let app: AppModel

  var body: some View {
    let settings = app.settings
    MenuButton(help: "The AI that answers", style: .cue(.ghost), items: items) {
      HStack(spacing: 5) {
        Text(settings.assistant == .claude ? settings.model.capitalizedFirst : settings.model.isEmpty ? settings.assistant.name : settings.model)
          .font(.label).lineLimit(1).truncationMode(.middle).frame(maxWidth: 90).fixedSize()
        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
      }
    }
  }

  private var items: [MenuItem] {
    let settings = app.settings
    func use(_ assistant: AssistantProvider, _ model: String? = nil) {
      settings.assistant = assistant
      if let model { settings.model = model }
      app.coachChanged()
    }
    var items = [MenuItem.heading("Claude")]
    items += [("sonnet", "Sonnet", "Fast"), ("opus", "Opus", "Smartest"), ("haiku", "Haiku", "Fastest")].map { model, name, about in
      MenuItem(title: name, detail: about, checked: settings.assistant == .claude && settings.model == model) { use(.claude, model) }
    }
    items += [.heading("Other")]
    let other = settings.assistant == .claude ? .codex : settings.assistant
    items += Set([AssistantProvider.codex, other]).sorted { $0.name < $1.name }.map { provider in
      MenuItem(title: provider.name, checked: settings.assistant == provider) { use(provider) }
    }
    if settings.assistant.isAgent {
      items += [.divider, .heading("Thinking")]
      items.append(
        MenuItem(title: "Automatic", detail: "Quick in calls", checked: settings.effort == nil) {
          settings.effort = nil
          app.coachChanged()
        })
      items += Effort.allCases.map { effort in
        MenuItem(title: effort.name, checked: settings.effort == effort) {
          settings.effort = effort
          app.coachChanged()
        }
      }
    }
    return items + [.divider, MenuItem(title: "More in settings", symbol: "gearshape") { app.openSettings(.coach) }]
  }
}
