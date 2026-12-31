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

  private enum Face {
    case rest, asking, news, offer, ended
    var width: CGFloat {
      switch self {
      case .rest, .offer, .ended: 330
      case .news: 560
      case .asking: 660
      }
    }
  }

  private static let line: CGFloat = 56

  private var wanted: Face {
    guard meeting != nil else { return .offer }
    if app.capsuleOpen { return .asking }
    if !news.id.isEmpty { return .news }
    return app.callEnded ? .ended : call != nil && !recording ? .offer : .rest
  }

  /// Nil until it has been measured.
  private var size: CGSize? { heights[wanted].map { CGSize(width: wanted.width, height: $0) } }

  var body: some View {
    ZStack(alignment: place.alignment) {
      ForEach(built, id: \.self) { face in
        content(face).frame(width: face.width).fixedSize().onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[face] = $0 }
          .opacity(visible == face ? 1 : 0).allowsHitTesting(visible == face)
      }
    }
    .card(at: place)
    .onChange(of: news.id, initial: true) { if !news.id.isEmpty { lastNews = news } }
    .onChange(of: wanted, initial: true) {
      if !built.contains(wanted) { built.append(wanted) }
      // Open, only the front of the line: the rest of it is for selecting text.
      place.handle = CGSize(width: wanted == .asking ? 40 : .infinity, height: Self.line)
    }
    .onChange(of: size, initial: true) {
      place.follow {
        size
      } along: {
        visible = wanted
      } then: {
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
      case .ended: CallEnded(app: app)
      case .offer: if let call { CallOffer(app: app, call: call) }
      }
    } else if let call {
      CallOffer(app: app, call: call)
    }
  }

  @ViewBuilder private var mark: some View {
    if recording { LiveDot(pulses: true).frame(width: 18) } else { CueMark() }
  }

  private var rest: some View {
    let answering = meeting.map { app.coach(for: $0).answering } ?? false
    return HStack(spacing: 0) {
      Button {
        app.capsuleOpen = true
      } label: {
        HStack(spacing: 8) {
          mark
          Text(app.recorder.state == .stopping ? "Saving…" : answering ? "Thinking…" : "Ask the coach").font(.ui)
            .foregroundStyle(Color.mutedForeground).shimmer(answering)
          Spacer(minLength: 0)
          if let silence = app.silence {
            Image(systemName: "speaker.slash").font(.system(size: 11)).foregroundStyle(Color.mutedForeground).help(silence)
          }
          if let start = app.recorder.startedAt, !hovering {
            Text(start, style: .timer).font(.label).monospacedDigit().foregroundStyle(Color.mutedForeground).fixedSize()
          }
        }
        .foregroundStyle(Color.foreground).padding(.leading, 12).frame(height: 42).contentShape(.rect)
      }
      .buttonStyle(.bare).help("Ask the coach (⇧⌘K)")
      if hovering { controls.padding(.horizontal, 6) } else { KeyHint("⇧⌘K").padding(.leading, 10).padding(.trailing, 12) }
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
    let shown = meeting.chat.suffix(from: meeting.chat.lastIndex { $0.kind == .question } ?? max(0, meeting.chat.count - 1))
    return VStack(spacing: 0) {
      Composer(app: app, meeting: meeting, live: recording, next: meeting.lastAnswer?.next, startsTyping: true, slim: true)
        .overlay(alignment: .topLeading) { mark.padding(.leading, 16).frame(height: Self.line) }
        .overlay(alignment: .topTrailing) {
          MenuButton("Coach options", "ellipsis", items: options(meeting)).padding(.trailing, 12).frame(height: Self.line)
        }
      if let problem = meeting.problem ?? app.silence { Notice(text: problem).padding([.horizontal, .bottom], 12) }
      if !shown.isEmpty || !coach.approvals.isEmpty || coach.reviewing {
        ChatScroller {
          ChatView(app: app, meeting: meeting, messages: Array(shown)).padding(16)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { chatHeight = $0 }
        }
        .frame(height: min(chatHeight, 420)).hairline(.top)
      }
      if app.callEnded { CallEnded(app: app).hairline(.top) }
    }
    .onExitCommand { app.capsuleOpen = false }
  }

  private func options(_ meeting: Meeting) -> [MenuItem] {
    let record =
      recording
      ? MenuItem(title: "Stop recording", symbol: "stop.fill", disabled: app.recorder.state != .live) { Task { await app.stop() } }
      : MenuItem(title: "Record", symbol: "record.circle") { Task { if await !app.record() { app.openMain?() } } }
    return [
      record,
      MenuItem(title: "Open in Cue", symbol: "macwindow") { app.open(meeting.id) },
      MenuItem(title: "Hide", symbol: "eye.slash", detail: recording ? "It goes on recording" : nil) { app.unfloat() }, .divider,
    ] + app.coachOptions(for: meeting, live: recording)
  }

  private func news(of meeting: Meeting) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 8) {
        mark
        Text(lastNews.title).font(.ui)
          .foregroundStyle(Color.mutedForeground).lineLimit(1)
        Spacer(minLength: 8)
        KeyHint("⇧⌘K to ask")
        if lastNews.approval == nil { IconButton("Close", "xmark") { (app.freshNudge, meeting.problem) = (nil, nil) } }
      }
      .padding(.leading, 12).padding(.trailing, lastNews.approval == nil ? 6 : 12).frame(height: 42)
      if let problem = lastNews.problem { Notice(text: problem).padding([.horizontal, .bottom], 10) }
      if let approval = lastNews.approval {
        Confirmation(approval: approval) { app.coach(for: meeting).answer(approval, yes: $0) }.padding([.horizontal, .bottom], 10)
      } else if let move = lastNews.nudge?.move {
        VStack(alignment: .leading, spacing: 6) {
          Text(move.line).font(.spoken).lineSpacing(5).foregroundStyle(Color.foreground).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true).direction(of: move.line)
          if let caveat = move.caveat, !caveat.isEmpty {
            Text(caveat).font(.ui).foregroundStyle(Color.mutedForeground).fixedSize(horizontal: false, vertical: true).direction(of: caveat)
          }
        }
        .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 16)
      }
    }
  }
}

extension News {
  fileprivate var title: String {
    if approval != nil { return "The coach needs your yes" }
    return nudge?.move.map { "\($0.verb.rawValue) · \($0.headline)" } ?? "Something went wrong"
  }
}

/// The keys that do something, beside it.
private struct KeyHint: View {
  let keys: String
  init(_ keys: String) { self.keys = keys }
  var body: some View {
    Text(keys).font(.caption_).foregroundStyle(Color.mutedForeground).padding(.horizontal, 6).padding(.vertical, 2)
      .background(Color.muted, in: .rect(cornerRadius: Radius.sm)).fixedSize()
  }
}
