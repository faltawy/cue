import Foundation
import Observation

/// What the coach needs from the app around it.
struct CoachSetup {
  let make: (_ prompt: String, _ effort: Effort, _ toolbox: Toolbox?) -> any Assistant
  /// Nil when the chosen AI can't use tools.
  let toolbox: () async -> Toolbox?
  var effort: () -> Effort = { .medium }
  /// The call is still on.
  var live: () -> Bool = { true }
  /// Seconds between two looks at the call.
  var pace: TimeInterval = 20
}

/// Something the coach wants to do that needs the user's yes.
struct Approval: Identifiable {
  let id = UUID()
  let title: String
  let detail: String
  fileprivate let reply: CheckedContinuation<Bool, Never>
}

/// A meeting's private coach: answers questions, may speak up during the call, and reviews it afterwards.
@MainActor @Observable
final class Coach {
  private enum Pace {
    static let gap: TimeInterval = 60
    static let window: TimeInterval = 600
    static let most = 4
    /// Long enough to look one thing up.
    static let stale: TimeInterval = 40
  }

  private(set) var answering = false
  private(set) var reviewing = false
  private(set) var approvals: [Approval] = []
  /// Asked while an answer was being written.
  private var queued: (question: String, attachments: [Attachment])?
  /// What came with the last question, for asking it again after an error.
  private var attachments: [Attachment] = []
  /// The images of the questions asked since Cue was opened. They are not saved with the meeting.
  private(set) var pictures: [Message.ID: [Data]] = [:]
  /// How to take back each change it made, by message.
  private(set) var undos: [UUID: () -> Void] = [:]
  private let meeting: Meeting
  private let setup: CoachSetup
  private var chat: (any Assistant)?
  private var watcher: (any Assistant)?
  private var told: Set<UUID> = []
  private var toldNotes: String?
  private var toldWatcher: Set<UUID> = []
  private var remarks: [String] = []
  private var (checking, waiting) = (false, false)
  /// The settings changed during an answer.
  private var outdated = false
  private var lastCheck = Date.distantPast
  private var spoke: [Date] = []

  init(for meeting: Meeting, setup: CoachSetup) {
    (self.meeting, self.setup) = (meeting, setup)
  }

  func warmUp() { Task { await assistant().warmUp() } }

  /// Ends its conversations. The next question starts a new one that is told everything again.
  func reset() {
    let old = [chat, watcher]
    (chat, watcher, outdated) = (nil, nil, false)
    Task { for assistant in old { await assistant?.stop() } }
  }

  /// Lets an answer finish first.
  func settingsChanged() {
    if answering { outdated = true } else { reset() }
  }

  func newChat() {
    guard !answering else { return }
    reset()
    meeting.chat = []
    undos = [:]
  }

  func interrupt() {
    approvals.forEach { answer($0, yes: false) }
    Task { await chat?.interrupt() }
  }

  func answer(_ approval: Approval, yes: Bool) {
    guard let index = approvals.firstIndex(where: { $0.id == approval.id }) else { return }
    approvals.remove(at: index).reply.resume(returning: yes)
  }

  func approve(_ title: String, _ detail: String) async -> Bool {
    await withCheckedContinuation { approvals.append(Approval(title: title, detail: detail, reply: $0)) }
  }

  private func assistant() async -> any Assistant {
    if let chat { return chat }
    var toolbox = await setup.toolbox()
    if let chat { return chat }
    toolbox?.approve = { [weak self] in await self?.approve($0, $1) ?? false }
    let new = setup.make(toolbox == nil ? Prompts.coach : "\(Prompts.coach)\n\(Prompts.tools)", setup.effort(), toolbox)
    chat = new
    return new
  }

  func ask(_ question: String, with attachments: [Attachment] = []) async {
    guard !answering else {
      // The new question matters more than the end of the old answer.
      queued = (question, attachments)
      return interrupt()
    }
    self.attachments = attachments
    let (images, names) = (attachments.images, attachments.filter { if case .text = $0.content { true } else { false } }.map(\.name))
    let shown = Message(
      kind: .question, text: question, images: images.isEmpty ? nil : images.count, attached: names.isEmpty ? nil : names)
    if !images.isEmpty { pictures[shown.id] = images }
    switch Shortcut(rawValue: question) {
    case .catchUp: await send(Prompts.catchUp, shown: shown, talk: Talk(meeting.transcript.all, last: 600, name: meeting.name))
    case .prepare: await send(Prompts.prepare, shown: shown)
    case nil: await send((attachments.texts + [question]).joined(separator: "\n\n"), shown: shown, images: images)
    }
  }

  func retry(_ question: String) async { await ask(question, with: attachments) }

  /// What is typed and not asked yet, wherever the coach is open.
  var draft = ""
  /// A question to be changed and asked again.
  var retyped: String?

  /// Forgets a question and everything after it.
  func rewind(to question: Message) {
    guard !answering, let index = meeting.chat.firstIndex(where: { $0.id == question.id }) else { return }
    reset()
    meeting.chat.removeSubrange(index...)
  }

  /// Another answer to the last question.
  func again() async {
    guard let question = meeting.chat.last(where: { $0.kind == .question }) else { return }
    rewind(to: question)
    await retry(question.text)
  }

  private func send(_ question: String, shown: Message, images: [Data] = [], talk: Talk? = nil) async {
    answering = true
    let earlier = meeting.chat
    meeting.chat.append(shown)
    let chat = await assistant()
    let new = await !chat.remembers || toldNotes == nil
    if new { (told, toldNotes) = ([], nil) }
    let context = context(earlier: new ? earlier : nil, talk: talk)

    var answer = Message(kind: .answer, text: "", talk: talk)
    var newParagraph = false
    var (thinking, thought): (Date?, TimeInterval) = (nil, 0)
    func show() {
      if let index = meeting.chat.lastIndex(where: { $0.id == answer.id }) { meeting.chat[index] = answer } else { meeting.chat.append(answer) }
    }
    func stopThinking() {
      guard let start = thinking else { return }
      thought += Date.now.timeIntervalSince(start)
      thinking = nil
      answer.thought?.seconds = thought
      show()
    }
    for await event in await chat.ask("\(context)\n\n\(question)", images: images) {
      if case .thinking = event {} else { stopThinking() }
      switch event {
      case .thinking(let piece):
        thinking = thinking ?? .now
        answer.thought = Thought(text: (answer.thought?.text ?? "") + piece)
        show()
      case .text(let piece):
        answer.text += newParagraph && !answer.text.isEmpty ? "\n\n\(piece)" : piece
        newParagraph = false
        show()
      case .step(let step):
        var steps = answer.steps ?? []
        if let index = steps.firstIndex(where: { $0.id == step.id }) { steps[index] = step } else { steps.append(step) }
        (answer.steps, newParagraph) = (steps, true)
        show()
      case .done: break
      case .failed(let reason):
        meeting.chat.append(Message(kind: .error, text: reason, retry: shown.text))
        // Start over next time, with everything it needs.
        await chat.stop()
        toldNotes = nil
      }
    }
    stopThinking()
    if let steps = answer.steps, steps.contains(where: { $0.state == .running }) {
      answer.steps = steps.map { step in
        var step = step
        if step.state == .running { step.state = .failed }
        return step
      }
      show()
    }
    answering = false
    if outdated { reset() }
    if let next = queued {
      queued = nil
      await ask(next.question, with: next.attachments)
    }
  }

  private var purpose: String { "The user's intent: \(meeting.intent.guidance)\(meeting.goal.isEmpty ? "" : " Their goal: \(meeting.goal)")" }

  private func context(earlier: [Message]?, talk: Talk?) -> String {
    var parts: [String] = []
    if let earlier {
      let lines = earlier.compactMap { message -> String? in
        switch message.kind {
        case .question: "User: \(message.text)"
        case .answer: "Coach: \(message.text)"
        case .nudge: message.move.map { "Coach, unasked: \($0.line)" }
        case .change, .wrapUp, .error: nil
        }
      }
      if !lines.isEmpty { parts.append("<earlier_chat>\n\(lines.joined(separator: "\n"))\n</earlier_chat>") }
      parts.append("Meeting: \(meeting.title.isEmpty ? "untitled" : meeting.title), \(meeting.date.formatted(date: .long, time: .shortened))")
      if let event = meeting.event {
        parts.append("<calendar>\n\(event.title)\nWith: \(event.people.joined(separator: ", "))\n\(event.notes)\n</calendar>")
      }
    }
    parts.append("Now: \(Date.now.formatted(date: .abbreviated, time: .shortened)). \(purpose)")
    if toldNotes != meeting.notes, !meeting.notes.isEmpty { parts.append("<notes>\n\(meeting.notes)\n</notes>") }
    toldNotes = meeting.notes
    let fresh = meeting.transcript.all.filter { !told.contains($0.id) }
    told.formUnion(meeting.transcript.lines.map(\.id))
    parts.append("<transcript>\n\(fresh.isEmpty ? "(nothing new)" : meeting.text(of: fresh))\n</transcript>")
    if let talk { parts.append(talk.text) }
    return parts.joined(separator: "\n\n")
  }

  /// After the other side finishes a sentence: is there something the user should say right now?
  func heard(_ line: Line) async -> Message? {
    guard line.side == .them, !waiting else { return nil }
    // A question right after the last look gets its own a little later: the other side may say nothing more until it is answered.
    let rest = max(lastCheck.addingTimeInterval(setup.pace), (spoke.last ?? .distantPast).addingTimeInterval(Pace.gap)).timeIntervalSinceNow
    guard rest <= setup.pace else { return nil }
    if rest > 0 {
      waiting = true
      try? await Task.sleep(for: .seconds(rest))
      waiting = false
    }
    let now = Date.now
    spoke.removeAll { now.timeIntervalSince($0) > Pace.window }
    guard setup.live(), !checking, !answering, !meeting.quiet, spoke.count < Pace.most else { return nil }
    (checking, lastCheck) = (true, now)
    defer { checking = false }
    let watcher: any Assistant
    if let known = self.watcher {
      watcher = known
    } else {
      let toolbox = await setup.toolbox()?.readingOnly
      watcher = setup.make(toolbox == nil ? Prompts.nudge : "\(Prompts.nudge)\n\(Prompts.lookUp)", .low, toolbox)
      self.watcher = watcher
    }
    if await !watcher.remembers { toldWatcher = [] }
    let fresh = meeting.transcript.lines.filter { !toldWatcher.contains($0.id) }
    toldWatcher.formUnion(fresh.map(\.id))
    let message = ([purpose] + remarks + ["<transcript>\n\(meeting.text(of: fresh))\n</transcript>"]).joined(separator: "\n\n")
    remarks = []
    do {
      let move = decodeJSON(Move.self, in: try await watcher.reply(to: message))
      guard let move, setup.live(), !answering, !meeting.quiet, Date.now.timeIntervalSince(now) < Pace.stale else { return nil }
      spoke.append(.now)
      let nudge = Message(kind: .nudge, text: "", move: move)
      meeting.chat.append(nudge)
      return nudge
    } catch {
      await watcher.stop()
      NSLog("the coach couldn't check the call: \(error.localizedDescription)")
      return nil
    }
  }

  func rate(_ message: Message, useful: Bool) {
    guard let index = meeting.chat.firstIndex(where: { $0.id == message.id }), let move = message.move else { return }
    meeting.chat[index].useful = useful
    remarks.append("The user found your suggestion \"\(move.headline)\" \(useful ? "useful" : "not useful").")
  }

  /// Promises, open questions, a follow-up and feedback, once the call is over.
  func review() async {
    guard !reviewing, !meeting.transcript.lines.isEmpty else { return }
    reviewing = true
    defer { reviewing = false }
    let talk = Talk(meeting.transcript.lines, name: meeting.name)
    let reviewer = setup.make(Prompts.wrapUp, .medium, nil)
    do {
      let reply = try await reviewer.reply(
        to:
          "\(purpose)\n\(talk?.text ?? "")\n\n<notes>\n\(meeting.notes)\n</notes>\n\n<transcript>\n\(meeting.text(of: meeting.transcript.lines))\n</transcript>"
      )
      guard let wrapUp = decodeJSON(WrapUp.self, in: reply) else { throw CueError("The review came back unreadable. Try again.") }
      meeting.chat.removeAll { $0.kind == .wrapUp }
      meeting.chat.append(Message(kind: .wrapUp, text: "", talk: talk, wrapUp: wrapUp))
    } catch {
      meeting.chat.append(Message(kind: .error, text: "Couldn't review the meeting: \(error.localizedDescription)"))
    }
    await reviewer.stop()
  }

  /// Shows a change in the chat, with a way back.
  func changed(_ text: String, undo: (() -> Void)?) {
    let message = Message(kind: .change, text: text)
    meeting.chat.append(message)
    undos[message.id] = undo
  }

  func undo(_ change: Message) {
    guard let undo = undos.removeValue(forKey: change.id), let index = meeting.chat.firstIndex(where: { $0.id == change.id }) else { return }
    undo()
    meeting.chat[index].text += " · undone"
  }
}
