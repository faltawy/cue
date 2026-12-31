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
            : meeting.isEmpty
              ? "I can look through past meetings, files and tools, and tell you where things stand before it starts."
              : "Ask anything about this meeting.")
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            ForEach(meeting.chat) { message in
              MessageView(message: message, coach: coach, meeting: meeting) { app.show($0, in: meeting) }
            }
            ForEach(coach.approvals) { ApprovalCard(approval: $0, coach: coach) }
            if coach.answering, meeting.chat.last?.kind == .question { waiting("Thinking…") }
            if coach.reviewing { waiting("Reviewing the meeting…") }
          }
          .padding(16)
        }
        .defaultScrollAnchor(.bottom)
      }
      Composer(app: app, meeting: meeting, live: live, next: lastAnswer?.next)
    }
  }

  /// What the user wants from the meeting, in its own line at the top. Only the coach sees it.
  private var goal: some View {
    HStack(spacing: 8) {
      Image(systemName: "scope").font(.system(size: 12)).foregroundStyle(Color.mutedInk)
      TextField(text: $meeting.goal, prompt: Text("What do you want from this meeting?").foregroundStyle(Color.faintInk)) { EmptyView() }
        .textFieldStyle(.plain).font(.ui).foregroundStyle(Color.ink).focused($typingGoal).onSubmit { typingGoal = false }
        .onExitCommand { typingGoal = false }.help("Your goal. Only the coach sees it.")
    }
    .padding(.horizontal, 16).frame(height: 34).hairline(.bottom)
    .onAppear { typingGoal = editingGoal }.onChange(of: typingGoal) { if !typingGoal { editingGoal = false } }
  }

  private func waiting(_ text: String) -> some View { Text(text).font(.ui).foregroundStyle(Color.mutedInk).breathing() }

  private var header: some View {
    HStack(spacing: 6) {
      Text("Coach").font(.strong).foregroundStyle(Color.ink)
      if meeting.intent != .general { Text(meeting.intent.name).font(.label).foregroundStyle(Color.mutedInk) }
      Spacer()
      if meeting.quiet, live { Button("Quiet") { meeting.quiet = false }.buttonStyle(.cue(.ghost)).help("Let the coach speak up again") }
      MenuButton("Coach options", "ellipsis", items: options)
    }
    .padding(.leading, 8).frame(height: inCapsule ? 40 : 36).padding(.horizontal, 8).padding(.bottom, inCapsule ? 0 : 8).hairline(.bottom)
  }

  private var options: [MenuItem] {
    var items = [
      MenuItem(title: "New chat", symbol: "plus.bubble", disabled: coach.answering, shortcut: .init("o", modifiers: [.command, .shift])) {
        coach.newChat()
      },
      MenuItem(title: "Copy last answer", symbol: "doc.on.doc", disabled: lastAnswer == nil, shortcut: .init("c", modifiers: [.command, .shift])) {
        copyText(lastAnswer?.plain ?? "")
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
    return items + [
      .divider,
      MenuItem(title: meeting.goal.isEmpty ? "Set a goal" : "Change the goal", symbol: "scope") { (editingGoal, typingGoal) = (true, true) },
      MenuItem(title: "Stay quiet in this meeting", symbol: "bell.slash", checked: meeting.quiet) { meeting.quiet.toggle() },
      .divider, MenuItem(title: "Coach settings", symbol: "gearshape") { app.openSettings(.coach) },
    ]
  }

  private var lastAnswer: Answer? { meeting.chat.last { $0.kind == .answer }.map { Answer($0.text) } }
}

private struct MessageView: View {
  let message: Message
  let coach: Coach
  let meeting: Meeting
  let open: (String) -> Void

  /// What came with a question.
  private var extras: [String] { (message.attached ?? []) + (message.images.map { [$0 == 1 ? "1 image" : "\($0) images"] } ?? []) }

  var body: some View {
    switch message.kind {
    case .question:
      VStack(alignment: .trailing, spacing: 4) {
        Text(message.text).font(.reading).foregroundStyle(Color.ink).textSelection(.enabled)
          .padding(.horizontal, 12).padding(.vertical, 8).background(Color.muted, in: .rect(cornerRadius: Radius.card))
        if !extras.isEmpty { Text(extras.joined(separator: " · ")).font(.caption_).foregroundStyle(Color.mutedInk).lineLimit(2) }
      }
      .frame(maxWidth: .infinity, alignment: .trailing)
    case .answer:
      let answer = Answer(message.text)
      VStack(alignment: .leading, spacing: 10) {
        if let steps = message.steps { StepList(steps: steps) }
        if !answer.text.isEmpty { MarkdownText(answer.text, keepsLines: true) }
        if let move = answer.move { MoveCard(move: move, open: open) }
        if let talk = message.talk, !message.text.isEmpty { TalkBars(talk: talk) }
      }
    case .nudge:
      if let move = message.move { MoveCard(move: move, accent: true, useful: message.useful, rate: { coach.rate(message, useful: $0) }, open: open) }
    case .change:
      HStack(spacing: 6) {
        Image(systemName: "checkmark").font(.system(size: 9, weight: .semibold))
        Text(message.text).lineLimit(2)
        if coach.undos[message.id] != nil { Button("Undo") { coach.undo(message) }.buttonStyle(.cue(.ghost)) }
      }
      .font(.label).foregroundStyle(Color.mutedInk)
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
