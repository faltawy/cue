import SwiftUI

/// The seamless look: a small bar at the top of the screen. It opens into a place to ask with the answer under it, or into
/// what can't wait, always as one piece.
struct BarView: FloatingContent {
  @Bindable var app: AppModel
  let place: FloatingPlace
  var demo: Meeting?
  var demoCall: String?
  /// At their full size from the start. One that isn't wanted any more stays until it is out of sight.
  @State private var built: [Face] = []
  @State private var heights: [Face: CGFloat] = [:]
  @State private var visible: Face?
  /// The news as it was while there was any, to close with.
  @State private var lastNews = News()
  @State private var hovering = false
  @State private var chatHeight: CGFloat = 0
  /// The last message there was when it was folded. What came before it isn't in the way the next time.
  @State private var read: Message.ID?
  /// The same for the open bar, which keeps what it shows until it is out of sight.
  @State private var cleared: Message.ID?

  private enum Face {
    case rest, asking, news, offer, ended
    var width: CGFloat {
      switch self {
      case .rest: 190
      case .offer, .ended: 320
      case .news: 440
      case .asking: 560
      }
    }
    /// The height of its first line.
    var line: CGFloat {
      switch self {
      case .rest: 32
      case .asking, .offer: 48
      case .ended: 44
      case .news: 40
      }
    }
    var hasMark: Bool { self != .offer }
  }

  private var wanted: Face {
    guard meeting != nil else { return .offer }
    if app.capsuleOpen { return .asking }
    if !news.id.isEmpty { return .news }
    return app.callEnded ? .ended : call != nil && !recording ? .offer : .rest
  }

  /// Nil until it has been measured.
  private var size: CGSize? { heights[wanted].map { CGSize(width: wanted.width, height: $0) } }

  /// The height of the first line now, on the way from one state to the next.
  private var line: CGFloat { min(place.card.height, visible?.line ?? 0) }

  var body: some View {
    ZStack(alignment: .topLeading) {
      ForEach(built, id: \.self) { face in
        content(face).frame(width: face.width).fixedSize().onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[face] = $0 }
          .fading(in: visible == face).geometryGroup().allowsHitTesting(visible == face)
          // Every first line has the same middle on the way, so that the dot and the first word stay in one place.
          .offset(y: (line - face.line) / 2)
      }
      if visible?.hasMark == true { mark.padding(.leading, 14).frame(height: line) }
    }
    .card(at: place, alignment: .topLeading, shadow: 8, solid: 0.7)
    .opacity(visible == .rest && !hovering ? 0.75 : 1).motion(.enter, value: hovering)
    .onChange(of: news.id, initial: true) { if !news.id.isEmpty { lastNews = news } }
    .onChange(of: wanted, initial: true) { old, _ in
      if old == .asking, wanted != .asking, let meeting, !app.coach(for: meeting).answering { read = meeting.chat.last?.id }
      if !built.contains(wanted) { built.append(wanted) }
      // Open, only the front of the line: the rest of it is for selecting text.
      place.handle = CGSize(width: wanted == .asking ? 40 : .infinity, height: wanted.line)
    }
    .onChange(of: size, initial: true) {
      place.follow {
        size
      } along: {
        visible = wanted
      } then: {
        if wanted != .asking { cleared = read }
        built.removeAll { $0 != wanted }
        heights = heights.filter { $0.key == wanted }
      }
    }
  }

  @ViewBuilder private func content(_ face: Face) -> some View {
    if let meeting {
      switch face {
      case .rest: rest
      case .asking: asking(meeting)
      case .news: news(of: meeting)
      case .ended: CallEnded(app: app).padding(.leading, Self.start - 14)
      case .offer: if let call { CallOffer(app: app, call: call) }
      }
    } else if let call {
      CallOffer(app: app, call: call)
    }
  }

  /// Where the words begin, after the mark.
  private static let start: CGFloat = 40

  @ViewBuilder private var mark: some View {
    if recording { LiveDot(pulses: true).frame(width: 18) } else { CueMark() }
  }

  private var rest: some View {
    let answering = meeting.map { app.coach(for: $0).answering } ?? false
    let answered = meeting.map { messages(in: $0, after: read).contains { $0.kind == .answer } } ?? false
    return HStack(spacing: 0) {
      Button {
        app.capsuleOpen = true
      } label: {
        HStack(spacing: 8) {
          Text(app.recorder.state == .stopping ? "Saving…" : answering ? "Thinking…" : answered ? "Answer ready" : "Ask").font(.asking)
            .foregroundStyle(Color.mutedForeground).shimmer(answering)
          Spacer(minLength: 0)
          if let silence = app.silence {
            Image(systemName: "speaker.slash").font(.system(size: 11)).foregroundStyle(Color.mutedForeground).help(silence)
          }
          if let start = app.recorder.startedAt, !hovering {
            Text(start, style: .timer).font(.label).monospacedDigit().foregroundStyle(Color.mutedForeground).fixedSize()
          }
        }
        .foregroundStyle(Color.foreground).padding(.leading, Self.start).frame(height: Face.rest.line).contentShape(.rect)
      }
      .buttonStyle(.bare).help("Ask the coach (⇧⌘K)")
      if hovering { controls.padding(.trailing, 2) } else { Color.clear.frame(width: 14, height: 1) }
    }
    .onHover { hovering = $0 }
  }

  @ViewBuilder private var controls: some View {
    if recording {
      IconButton("Stop recording", "stop.fill") { Task { await app.stop() } }.disabled(app.recorder.state != .live)
    } else {
      IconButton("Record", "record.circle") { Task { if await !app.record() { app.openMain?() } } }
    }
    IconButton(recording ? "Hide. The recording goes on" : "Hide", "xmark") { app.unfloat() }
  }

  private func asking(_ meeting: Meeting) -> some View {
    let coach = app.coach(for: meeting)
    let shown = messages(in: meeting, after: cleared).filter { $0.kind != .nudge }
    return VStack(spacing: 0) {
      Composer(app: app, meeting: meeting, live: recording, next: nil, startsTyping: true, slim: true)
        .overlay(alignment: .topTrailing) {
          HStack(spacing: 0) {
            MenuButton("Coach options", "ellipsis", items: options(meeting))
            IconButton("Make it small (Esc)", "chevron.up") { app.capsuleOpen = false }
          }
          .padding(.trailing, 8).frame(height: Face.asking.line)
        }
      if let problem = meeting.problem ?? app.silence { Notice(text: problem).padding([.horizontal, .bottom], 12) }
      if !shown.isEmpty || !coach.approvals.isEmpty || coach.reviewing {
        ChatScroller {
          ChatView(app: app, meeting: meeting, messages: shown).padding(14)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { chatHeight = $0 }
        }
        .frame(height: min(chatHeight, 340)).hairline(.top)
      }
      if app.callEnded { CallEnded(app: app).hairline(.top) }
    }
    .onExitCommand { app.capsuleOpen = false }
  }

  /// From the last question on, without what was there when it was folded.
  private func messages(in meeting: Meeting, after read: Message.ID?) -> ArraySlice<Message> {
    let question = meeting.chat.lastIndex { $0.kind == .question } ?? max(0, meeting.chat.count - 1)
    let next = meeting.chat.lastIndex { $0.id == read }.map { $0 + 1 } ?? 0
    return meeting.chat[max(question, next)...]
  }

  private func options(_ meeting: Meeting) -> [MenuItem] {
    let record =
      recording
      ? MenuItem(title: "Stop recording", symbol: "stop.fill", disabled: app.recorder.state != .live) { Task { await app.stop() } }
      : MenuItem(title: "Record", symbol: "record.circle") { Task { if await !app.record() { app.openMain?() } } }
    return [
      record,
      MenuItem(
        title: "Show the last answer", symbol: "text.bubble", disabled: meeting.lastAnswer == nil || !messages(in: meeting, after: cleared).isEmpty
      ) {
        (read, cleared) = (nil, nil)
      },
      MenuItem(title: "Open in Cue", symbol: "macwindow") { app.open(meeting.id) },
      MenuItem(title: "Hide", symbol: "eye.slash", detail: recording ? "It goes on recording" : nil) { app.unfloat() }, .divider,
    ] + app.coachOptions(for: meeting, live: recording)
  }

  private func news(of meeting: Meeting) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        Text(lastNews.approval == nil ? "Something went wrong" : "The coach needs your yes").font(.ui)
          .foregroundStyle(Color.mutedForeground).lineLimit(1)
        Spacer(minLength: 8)
        if lastNews.approval == nil { IconButton("Close", "xmark") { meeting.problem = nil } }
      }
      .padding(.leading, Self.start).padding(.trailing, lastNews.approval == nil ? 6 : 12).frame(height: Face.news.line)
      if let problem = lastNews.problem { Notice(text: problem).padding([.horizontal, .bottom], 10) }
      if let approval = lastNews.approval {
        Confirmation(approval: approval) { app.coach(for: meeting).answer(approval, yes: $0) }.padding([.horizontal, .bottom], 10)
      }
    }
  }
}
