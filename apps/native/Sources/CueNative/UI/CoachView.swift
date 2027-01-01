import SwiftUI

struct CoachView: View {
  let app: AppModel
  @Bindable var meeting: Meeting
  let live: Bool
  var inCapsule = false
  @State private var editingGoal = false
  @FocusState private var typingGoal: Bool

  private var coach: Coach { app.coach(for: meeting) }

  var body: some View {
    VStack(spacing: 0) {
      header
      if editingGoal || !meeting.goal.isEmpty { goal }
      if meeting.chat.isEmpty, !coach.reviewing {
        EmptyState(
          title: "Coach",
          text: live
            ? "Ask anything about the call. I also speak up when it matters."
            : meeting.isAhead
              ? "I can look through past meetings, files and tools, and tell you where things stand before it starts."
              : "Ask anything about this meeting.")
      } else {
        ChatScroller {
          ChatView(app: app, meeting: meeting, messages: meeting.chat).padding(16)
        }
        .id(meeting.id)
      }
      Composer(app: app, meeting: meeting, live: live, next: meeting.lastAnswer?.next, startsTyping: inCapsule)
    }
  }

  /// What the user wants from the meeting, in its own line at the top. Only the coach sees it.
  private var goal: some View {
    HStack(spacing: 8) {
      Image(systemName: "scope").font(.system(size: 12)).foregroundStyle(Color.mutedForeground)
      TextField(text: $meeting.goal, prompt: Text("What do you want from this meeting?").foregroundStyle(Color.mutedForeground)) { EmptyView() }
        .textFieldStyle(.plain).truncationMode(.tail).font(.ui).foregroundStyle(Color.foreground).focused($typingGoal).onSubmit { typingGoal = false }
        .onExitCommand { typingGoal = false }.help("Your goal. Only the coach sees it.")
    }
    .padding(.horizontal, 16).frame(height: 34).hairline(.bottom)
    .onAppear { typingGoal = editingGoal }.onChange(of: typingGoal) { if !typingGoal { editingGoal = false } }
  }

  private var header: some View {
    HStack(spacing: 6) {
      Text("Coach").font(.strong).foregroundStyle(Color.foreground)
      if meeting.intent != .general { Text(meeting.intent.name).font(.label).foregroundStyle(Color.mutedForeground) }
      Spacer()
      if meeting.quiet, live { Button("Quiet") { meeting.quiet = false }.buttonStyle(.cue(.ghost)).help("Let the coach speak up again") }
      if !inCapsule { IconButton("Open in a small window", "pip.enter") { app.float() } }
      MenuButton("Coach options", "ellipsis", items: app.coachOptions(for: meeting, live: live) { (editingGoal, typingGoal) = (true, true) })
    }
    .padding(.leading, 8).frame(height: inCapsule ? 40 : 36).padding(.horizontal, 8).padding(.bottom, inCapsule ? 0 : 8).hairline(.bottom)
  }
}

/// Messages, and what is going on after them.
struct ChatView: View {
  let app: AppModel
  let meeting: Meeting
  let messages: [Message]

  var body: some View {
    let coach = app.coach(for: meeting)
    VStack(alignment: .leading, spacing: 14) {
      ForEach(messages) { message in
        MessageView(message: message, coach: coach, meeting: meeting) { app.show($0, in: meeting) }
      }
      ForEach(coach.approvals) { approval in Confirmation(approval: approval) { coach.answer(approval, yes: $0) } }
      if coach.answering, meeting.chat.last?.kind == .question { waiting("Thinking…") }
      if coach.reviewing { waiting("Reviewing the meeting…") }
    }
  }

  private func waiting(_ text: String) -> some View { Text(text).font(.ui).foregroundStyle(Color.mutedForeground).shimmer() }
}

extension Meeting {
  var lastAnswer: Answer? { chat.last { $0.kind == .answer }.map { Answer($0.text) } }
}

extension AppModel {
  /// The coach's menu. Without a place to type the goal, it isn't offered.
  func coachOptions(for meeting: Meeting, live: Bool, setGoal: (() -> Void)? = nil) -> [MenuItem] {
    let (coach, answer) = (coach(for: meeting), meeting.lastAnswer)
    var items = [
      MenuItem(title: "New chat", symbol: "plus.bubble", disabled: coach.answering, shortcut: .init("o", modifiers: [.command, .shift])) {
        coach.newChat()
      },
      MenuItem(title: "Copy last answer", symbol: "doc.on.doc", disabled: answer == nil, shortcut: .init("c", modifiers: [.command, .shift])) {
        copyText(answer?.plain ?? "")
      },
    ]
    if !live {
      items.append(
        MenuItem(title: "Review the meeting", symbol: "checklist", disabled: coach.reviewing || meeting.transcript.lines.isEmpty) {
          Task { await coach.review() }
        })
    }
    items += [.divider, .heading("I'm here to")]
    items += Intent.allCases.map { intent in
      MenuItem(title: intent.purpose, checked: meeting.intent == intent) { meeting.intent = intent }
    }
    items.append(.divider)
    if let setGoal { items.append(MenuItem(title: meeting.goal.isEmpty ? "Set a goal" : "Change the goal", symbol: "scope", run: setGoal)) }
    return items + [
      MenuItem(title: "Stay quiet in this meeting", symbol: "bell.slash", checked: meeting.quiet) { meeting.quiet.toggle() },
      .divider,
      MenuItem(title: "Seamless during calls", symbol: "captions.bubble", checked: settings.coachMode == .seamless) { [settings] in
        settings.coachMode = settings.coachMode == .seamless ? .window : .seamless
      },
      MenuItem(title: "Coach settings", symbol: "gearshape") { self.openSettings(.coach) },
    ]
  }
}

private struct MessageView: View {
  let message: Message
  let coach: Coach
  let meeting: Meeting
  let open: (String) -> Void
  @State private var hovering = false

  private var last: Bool { meeting.chat.last { $0.kind == message.kind }?.id == message.id }

  /// What came with a question.
  private var extras: [String] {
    (message.attached ?? []) + (pictures.isEmpty ? message.images.map { [$0 == 1 ? "1 image" : "\($0) images"] } ?? [] : [])
  }
  private var pictures: [Data] { coach.pictures[message.id] ?? [] }

  private var sources: [Source] {
    var seen = Set<URL>()
    return (message.steps ?? []).flatMap { $0.sources ?? [] }.filter { seen.insert($0.url).inserted }
  }

  var body: some View {
    switch message.kind {
    case .question:
      VStack(alignment: .trailing, spacing: 4) {
        HStack(alignment: .bottom, spacing: 2) {
          HStack(spacing: 0) {
            MessageAction.copy(message.text)
            MessageAction("Change and ask again", "pencil") {
              coach.rewind(to: message)
              coach.retyped = message.text
            }
            .disabled(coach.answering)
          }
          .opacity(hovering ? 1 : 0).motion(.hover, value: hovering)
          Text(message.text).font(.reading).foregroundStyle(Color.foreground).textSelection(.enabled).multilineTextAlignment(.leading)
            .environment(\.layoutDirection, isRightToLeft(message.text) ? .rightToLeft : .leftToRight)
            .padding(.horizontal, 12).padding(.vertical, 8).background(Color.muted, in: .rect(cornerRadius: Radius.xl))
        }
        if !pictures.isEmpty {
          Flow(spacing: 6) { ForEach(Array(pictures.enumerated()), id: \.offset) { Thumbnail(data: $0.element, size: 64, radius: Radius.md) } }
        }
        if !extras.isEmpty {
          Text(extras.joined(separator: " · ")).font(.caption_).foregroundStyle(Color.mutedForeground).multilineTextAlignment(.trailing).lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .trailing).contentShape(.rect).onHover { hovering = $0 }
    case .answer:
      let answer = Answer(message.text)
      VStack(alignment: .leading, spacing: 10) {
        if message.thought != nil || message.steps != nil { Trace(thought: message.thought, steps: message.steps ?? []) }
        if !answer.text.isEmpty { MarkdownText(answer.text, keepsLines: true) }
        if let move = answer.move { MoveCard(move: move, open: open) }
        if let talk = message.talk, !message.text.isEmpty { TalkBars(talk: talk) }
        if !sources.isEmpty { Sources(sources: sources) }
        if !message.text.isEmpty, !(last && coach.answering) {
          HStack(spacing: 0) {
            MessageAction.copy(answer.plain)
            if last { MessageAction("Answer again", "arrow.clockwise") { Task { await coach.again() } }.disabled(coach.answering) }
          }
          // An older answer's are only there to be found, so they don't push the next question away.
          .padding(.leading, -8).padding(.bottom, last ? 0 : -14).opacity(last || hovering ? 1 : 0).motion(.hover, value: hovering)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect).onHover { hovering = $0 }
    case .nudge:
      if let move = message.move { MoveCard(move: move, accent: true, useful: message.useful, rate: { coach.rate(message, useful: $0) }, open: open) }
    case .change:
      HStack(spacing: 6) {
        Image(systemName: "checkmark").font(.system(size: 9, weight: .semibold))
        Text(message.text).lineLimit(2)
        if coach.undos[message.id] != nil { Button("Undo") { coach.undo(message) }.buttonStyle(.cue(.ghost)) }
      }
      .font(.label).foregroundStyle(Color.mutedForeground)
    case .wrapUp:
      if let wrapUp = message.wrapUp {
        WrapUpCard(wrapUp: wrapUp, talk: message.talk, addToNotes: { meeting.notes += (meeting.notes.isEmpty ? "" : "\n\n") + $0 }, open: open)
      }
    case .error:
      VStack(alignment: .leading, spacing: 6) {
        Notice(text: message.text)
        if let retry = message.retry, meeting.chat.last?.id == message.id {
          Button("Try again") { Task { await coach.retry(retry) } }.buttonStyle(.cue(.secondary)).disabled(coach.answering)
        }
      }
    }
  }
}
