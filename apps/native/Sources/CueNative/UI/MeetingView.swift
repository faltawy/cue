import SwiftUI
import Translation

struct MeetingView: View {
  enum Section: String, Codable { case summary, notes, transcript }

  @Bindable var app: AppModel
  let tab: Tab
  @Bindable var meeting: Meeting
  let front: Bool
  @State private var editing = false

  private var live: Bool { app.isRecording(meeting) }

  /// Until one is chosen, the one that says most.
  private var section: Section {
    tab.section ?? (live ? .transcript : !meeting.summary.isEmpty ? .summary : meeting.isEmpty ? .notes : .transcript)
  }

  var body: some View {
    VStack(spacing: 0) {
      header
      if !app.tabs.several { sections.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 10) }
      if let problem = meeting.problem ?? app.notice ?? (live ? app.silence : nil) {
        Notice(text: problem, close: meeting.problem ?? app.notice == nil ? nil : { (meeting.problem, app.notice) = (nil, nil) })
          .padding(.horizontal, 16).padding(.top, 10)
      }
      Group {
        switch section {
        case .summary: summary
        case .notes: editor($meeting.notes, prompt: "Write anything. The summary and the coach read it too.")
        case .transcript: TranscriptView(app: app, tab: tab, meeting: meeting)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .onAppear { tab.section = section }
    .onChange(of: front, initial: true) { if front, !live, app.player.meeting?.id != meeting.id { app.player.load(meeting) } }
    .onDisappear { if app.player.meeting?.id == meeting.id { app.player.pause() } }
    .onChange(of: live) { _, live in tab.section = live ? .transcript : .summary }
  }

  private var sections: some View {
    Segmented(
      options: [(.summary, "Summary"), (.notes, "Notes"), (.transcript, "Transcript")],
      selection: Binding(get: { section }, set: { tab.section = $0 }), plain: app.tabs.several)
  }

  private var header: some View {
    HStack(spacing: 8) {
      VStack(alignment: .leading, spacing: 0) {
        TextField("Untitled", text: $meeting.title).textFieldStyle(.plain).truncationMode(.tail).font(.strong).foregroundStyle(Color.foreground).help(
          meeting.title)
        Text(meeting.date.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute())).font(.caption_).foregroundStyle(
          Color.mutedForeground
        )
        .monospacedDigit().lineLimit(1)
      }
      if app.tabs.several {
        sections.padding(.trailing, 8)
      } else {
        NewTabButton(app: app)
        RecordButton(app: app)
      }
      MenuButton("More", "ellipsis", items: options)
      IconButton(app.showsCoach ? "Hide coach" : "Show coach", "sidebar.right") { app.showsCoach.toggle() }.keyboardShortcut("\\")
    }
    .padding(.horizontal, 16).pageHeader(app.tabs)
  }

  private var options: [MenuItem] {
    let (unwritten, silent) = (meeting.summary.isEmpty, meeting.transcript.lines.isEmpty)
    return [
      MenuItem(
        title: unwritten ? "Write summary" : "Write summary again", symbol: "text.badge.checkmark", disabled: silent || live || meeting.summarizing
      ) { Task { await app.summarize(meeting) } },
      MenuItem(
        title: "Write transcript again", symbol: "waveform", disabled: live || meeting.rewriting != nil || Rewriter.sides(of: meeting) == nil
      ) {
        tab.section = .transcript
        Task { await app.rewrite(meeting) }
      },
      MenuItem(title: "Copy summary", symbol: "doc.on.doc", disabled: unwritten) { copyText(meeting.summary) },
      MenuItem(title: "Copy transcript", symbol: "text.quote", disabled: silent) { copyText(meeting.text(of: meeting.transcript.lines)) },
      MenuItem(title: "Share summary…", symbol: "square.and.arrow.up", disabled: unwritten) { share(meeting.summary) }, .divider,
      MenuItem(title: "Show in Finder", symbol: "folder") { NSWorkspace.shared.open(meeting.folder) },
      MenuItem(title: "Move to Trash", symbol: "trash", destructive: true, disabled: live) { app.delete(meeting) },
    ]
  }

  private func share(_ text: String) {
    guard let window = NSApp.keyWindow, let view = window.contentView else { return }
    let place = view.convert(window.mouseLocationOutsideOfEventStream, from: nil)
    NSSharingServicePicker(items: [text]).show(relativeTo: NSRect(origin: place, size: .init(width: 1, height: 1)), of: view, preferredEdge: .minY)
  }

  @ViewBuilder private var summary: some View {
    if meeting.summarizing {
      EmptyState(title: "Writing the summary…", text: "You can keep using Cue meanwhile.")
    } else if editing {
      VStack(spacing: 0) {
        editor($meeting.summary, prompt: "")
        HStack {
          Spacer()
          Button("Done") { editing = false }.buttonStyle(.cue(.primary))
        }
        .padding(12)
      }
    } else if meeting.summary.isEmpty {
      if meeting.transcript.lines.isEmpty {
        EmptyState(title: "No summary yet", text: "Cue writes one when a recording ends.")
      } else {
        VStack(spacing: 12) {
          Text("No summary yet").font(.title_).foregroundStyle(Color.foreground)
          Button("Write summary") { Task { await app.summarize(meeting) } }.buttonStyle(.cue(.primary)).disabled(live)
        }
        .frame(maxHeight: .infinity)
      }
    } else {
      ScrollView {
        MarkdownText(meeting.summary).frame(maxWidth: 720).padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 60).frame(maxWidth: .infinity)
      }
      .overlay(alignment: .bottomTrailing) {
        Button("Edit") { editing = true }.buttonStyle(.cue(.secondary)).padding(16)
      }
    }
  }

  private func editor(_ text: Binding<String>, prompt: String) -> some View {
    TextEditor(text: text).font(.reading).lineSpacing(5).foregroundStyle(Color.foreground).tint(Color.foreground).scrollContentBackground(.hidden)
      .overlay(alignment: .topLeading) {
        if text.wrappedValue.isEmpty {
          Text(prompt).font(.reading).foregroundStyle(Color.mutedForeground).padding(.leading, 5).allowsHitTesting(false)
        }
      }
      .frame(maxWidth: 730).padding(.horizontal, 19).padding(.top, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

struct RecordButton: View {
  let app: AppModel

  var body: some View {
    switch app.recorder.state {
    case .idle:
      Button {
        Task { await app.record() }
      } label: {
        HStack(spacing: 6) {
          LiveDot()
          Text("Record")
        }
      }.buttonStyle(.cue(.secondary)).keyboardShortcut("r")
    case .live:
      Button {
        Task { await app.stop() }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "stop.fill").font(.system(size: 9))
          if let start = app.recorder.startedAt { Text(start, style: .timer).monospacedDigit() }
        }
      }
      .buttonStyle(.cue(.destructive)).help("Stop recording").keyboardShortcut("r")
    case .starting, .stopping: ProgressView().controlSize(.small).frame(width: 60)
    }
  }
}

struct TranscriptView: View {
  let app: AppModel
  let tab: Tab
  let meeting: Meeting
  /// The line whose voice is being named.
  @State private var naming: UUID?
  /// The line a coach's card pointed at.
  @State private var marked: UUID?

  /// The recording that is ready to play is this one.
  private var mine: Bool { app.player.meeting?.id == meeting.id }

  var body: some View {
    VStack(spacing: 0) {
      if !meeting.audio.isEmpty, !app.isRecording(meeting), mine, app.player.duration > 0 {
        PlayerBar(player: app.player).padding(.horizontal, 16).padding(.top, 10)
      }
      if let offer {
        VoiceOffer(voice: offer.shown, name: offer.name, answer: answer).padding(.horizontal, 16).padding(.top, 10).transition(.opacity)
      }
      if let done = meeting.rewriting {
        EmptyState(
          title: "Writing the transcript again…", text: "\(done.formatted(.percent.precision(.fractionLength(0)))). You can keep using Cue meanwhile."
        )
      } else if meeting.transcript.all.isEmpty {
        EmptyState(
          title: app.isRecording(meeting) ? "Listening…" : "No transcript",
          text: app.isRecording(meeting) ? "Words appear here as people speak." : "Press Record when the call begins.")
      } else {
        ScrollViewReader { scroll in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
              // One list, so a line that is finished stays where it was being spoken.
              ForEach(meeting.transcript.all) { line in
                row(line, live: meeting.transcript.speaking[line.side]?.id == line.id).padding(8)
                  .background(marked == line.id ? Color.muted : .clear, in: .rect(cornerRadius: Radius.md)).padding(-8).id(line.id)
              }
            }
            .frame(maxWidth: 720).padding(.horizontal, 24).padding(.vertical, 20).frame(maxWidth: .infinity)
            .motion(.enter, value: marked)
          }
          .defaultScrollAnchor(app.isRecording(meeting) ? .bottom : .top)
          // The first words of a call are at the top, and only a full page follows the end.
          .defaultScrollAnchor(.top, for: .alignment)
          .onChange(of: tab.jump, initial: true) {
            guard let jump = tab.jump else { return }
            tab.jump = nil
            marked = meeting.transcript.lines.last { $0.start <= jump + 1 }?.id
            if let marked { scroll.scrollTo(marked, anchor: .center) }
          }
        }
      }
    }
    .motion(.layout, value: offer?.voice)
    .task(id: meeting.id) { app.compareVoices(in: meeting) }
  }

  /// The first voice without a name that sounds like someone.
  private var offer: (voice: String, shown: String, name: String)? {
    for line in meeting.transcript.lines {
      if let name = app.voices.suggestion(for: line.voice, in: meeting) { return (line.voice, meeting.name(of: line), name) }
    }
    return nil
  }

  private func answer(_ yes: Bool) {
    guard let offer else { return }
    if yes {
      app.name(offer.voice, offer.name, in: meeting)
    } else {
      meeting.declined = (meeting.declined ?? [:]).merging([offer.voice: offer.name]) { $1 }
    }
  }

  /// Who a voice could be: people of this meeting, then those of the others, the latest first.
  private var known: (here: [String], elsewhere: [String]) {
    var seen = Set<String>()
    let here = meeting.people.filter { seen.insert($0).inserted }
    return (here, app.library.people.filter { !seen.contains($0) })
  }

  private func row(_ line: Line, live: Bool) -> some View {
    LineView(
      line: line, name: meeting.name(of: line), live: live,
      playing: mine && app.player.playing && app.player.time >= line.start && app.player.time < line.start + 3,
      rename: { naming = line.id },
      play: { if mine, app.player.duration > 0 { app.player.play(from: line.start) } },
      naming: naming == line.id
        ? VoiceName(current: meeting.names[line.voice] ?? "", alike: app.voices.suggestion(for: line.voice, in: meeting), known: known) { name in
          if let name { app.name(line.voice, name.isEmpty ? nil : name, in: meeting) }
          naming = nil
        } : nil)
  }
}

/// Asks whether a voice is who it sounds like.
private struct VoiceOffer: View {
  let voice: String
  let name: String
  let answer: (Bool) -> Void

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "person.wave.2").font(.system(size: 12)).foregroundStyle(Color.mutedForeground)
      Text("\(voice) sounds like \(Text(name).font(.uiMedium)).").font(.ui).foregroundStyle(Color.foreground).lineLimit(1).truncationMode(.middle)
      Spacer(minLength: 8)
      Button("Use this name") { answer(true) }.buttonStyle(.cue(.secondary)).fixedSize()
      IconButton("It's someone else", "xmark") { answer(false) }
    }
    .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6).background(Color.card, in: .rect(cornerRadius: Radius.md)).outline(
      .border, Radius.md)
  }
}

/// Names a voice right where it speaks. Every line of that voice gets the name.
struct VoiceName: View {
  let current: String
  /// Who it sounds like.
  let alike: String?
  let known: (here: [String], elsewhere: [String])
  /// Nil when nothing should change.
  let done: (String?) -> Void
  @State private var name: String
  @State private var menu = MenuWindow()
  @FocusState private var typing: Bool

  init(current: String, alike: String?, known: (here: [String], elsewhere: [String]), done: @escaping (String?) -> Void) {
    (self.current, self.alike, self.known, self.done) = (current, alike, known, done)
    _name = State(initialValue: current)
  }

  var body: some View {
    TextField(text: $name, prompt: Text("Who is this?").foregroundStyle(Color.mutedForeground)) { EmptyView() }
      .textFieldStyle(.plain).font(.labelMedium).foregroundStyle(Color.foreground).focused($typing).frame(width: 164)
      .padding(.horizontal, 6).frame(height: 21).background(Color.card, in: .rect(cornerRadius: Radius.sm)).outline(.input, Radius.sm)
      .background { MenuAnchor(menu: menu) }
      .padding(.vertical, -3).offset(x: -7)  // As high as the name it stands in for, so that nothing below it moves.
      .onSubmit { if !menu.pickHighlighted() { finish(name) } }
      .onExitCommand { done(nil) }
      .onKeyPress(.downArrow) { move(.downArrow) }
      .onKeyPress(.upArrow) { move(.upArrow) }
      .onChange(of: name) { menu.suggest(suggestions) }
      .onChange(of: typing) { _, typing in if typing { menu.suggest(suggestions) } else { finish(name) } }
      .onGeometryChange(for: CGRect.self) {
        $0.frame(in: .global)
      } action: { _ in
        menu.follow()
      }
      // Not at once: the click that brought the field still moves the focus.
      .onAppear { Task { typing = true } }
      .onDisappear { menu.close() }
  }

  private var suggestions: [MenuItem] {
    let typed = name.trimmingCharacters(in: .whitespaces)
    let searching = !typed.isEmpty && typed != current
    func people(_ title: String, _ names: [String]) -> [MenuItem] {
      let matches = searching ? names.filter { $0.localizedStandardContains(typed) } : names
      return matches.isEmpty
        ? [] : [.heading(title)] + matches.map { person in MenuItem(title: person, checked: person == current) { finish(person) } }
    }
    var items =
      people("Sounds like", [alike].compactMap(\.self)) + people("In this meeting", known.here.filter { $0 != alike })
      + people("From other meetings", known.elsewhere.filter { $0 != alike })
    if searching, !(known.here + known.elsewhere).contains(typed) {
      items += (items.isEmpty ? [] : [.divider]) + [MenuItem(title: "Name them “\(typed)”", symbol: "plus") { finish(typed) }]
    } else if !searching, !current.isEmpty {
      items += [.divider, MenuItem(title: "Remove the name", symbol: "xmark") { finish("") }]
    }
    return items.isEmpty ? [.heading("Type a name. It's here next time.")] : items
  }

  private func move(_ key: NSEvent.SpecialKey) -> KeyPress.Result {
    menu.move(key)
    return .handled
  }

  private func finish(_ name: String) { done(name.trimmingCharacters(in: .whitespaces)) }
}

struct LineView: View {
  let line: Line
  let name: String
  let live: Bool
  var playing = false
  var rename: (() -> Void)?
  var play: (() -> Void)?
  var naming: VoiceName?
  @State private var translating = false

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 6) {
        if let naming {
          naming
        } else {
          Button(name) { rename?() }.buttonStyle(.bare).font(.labelMedium).foregroundStyle(color).allowsHitTesting(rename != nil).help(
            "Name this voice")
        }
        Button(line.time) { play?() }.buttonStyle(.bare).font(.caption_).monospacedDigit().foregroundStyle(
          playing ? Color.foreground : .mutedForeground
        )
        .allowsHitTesting(play != nil).help("Play from here")
      }
      Text(line.text).font(.reading).lineSpacing(4).foregroundStyle(live ? Color.mutedForeground : .foreground).textSelection(.enabled)
    }
    .contextMenu {
      Button("Translate") { translating = true }
      Button("Copy") { copyText(line.text) }
    }
    .translationPresentation(isPresented: $translating, text: line.text)
    .direction(of: line.text)
  }

  private var color: Color { line.side == .me ? .foreground : .voice(line.speaker ?? 1) }
}

private struct PlayerBar: View {
  let player: Player

  var body: some View {
    HStack(spacing: 10) {
      Button {
        player.toggle()
      } label: {
        Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.system(size: 11)).foregroundStyle(Color.primaryForeground).frame(
          width: 28, height: 28
        )
        .background(Color.primary, in: .circle)
      }
      .buttonStyle(.bare).help(player.playing ? "Pause" : "Play")
      time(player.time)
      GeometryReader { area in
        ZStack(alignment: .leading) {
          Capsule().fill(Color.input)
          Capsule().fill(Color.foreground).frame(width: area.size.width * player.time / max(player.duration, 1))
        }
        .frame(height: 4).frame(maxHeight: .infinity).contentShape(.rect)
        .pointerStyle(.link)
        .gesture(DragGesture(minimumDistance: 0).onChanged { player.seek(to: $0.location.x / area.size.width * player.duration) })
      }
      .environment(\.layoutDirection, .leftToRight)
      time(player.duration)
    }
    .padding(.horizontal, 10).frame(height: 40).background(Color.card, in: .rect(cornerRadius: Radius.xl)).outline(.border, Radius.xl)
  }

  private func time(_ seconds: TimeInterval) -> some View {
    Text(Line(side: .me, start: seconds, text: "").time).font(.caption_).monospacedDigit().foregroundStyle(Color.mutedForeground)
  }
}
