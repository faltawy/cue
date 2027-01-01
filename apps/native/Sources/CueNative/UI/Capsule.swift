import SwiftUI

/// The one small window on top of the call. It offers to record, then stays as a pill that opens into the transcript and
/// the coach. All of it moves as one, out of the corner the pill's button is in and back into it.
struct CapsuleView: FloatingContent {
  @Bindable var app: AppModel
  let place: FloatingPlace
  var demo: Meeting?
  var demoCall: String?
  /// What is under the pill, at its full size from the start. The one that isn't wanted any more stays until it is out of sight.
  @State private var built: [Below] = []
  @State private var heights: [Below: CGFloat] = [:]
  @State private var visible: Below?
  @State private var top = CGSize.zero
  /// The news as it was while there was any, to close with.
  @State private var lastNews = News()

  fileprivate enum Below: CaseIterable {
    case news, coach
    var width: CGFloat { self == .coach ? 380 : 320 }
  }

  private var wanted: Below? { meeting == nil ? nil : app.capsuleOpen ? .coach : news.id.isEmpty ? nil : .news }

  /// Nil until everything in it has been measured.
  private var size: CGSize? {
    guard top.height > 0 else { return nil }
    guard let wanted else { return CGSize(width: meeting == nil || app.callEnded || call != nil ? 320 : top.width, height: top.height) }
    return heights[wanted].map { CGSize(width: wanted.width, height: top.height + $0) }
  }

  var body: some View {
    ZStack(alignment: .topTrailing) {
      ForEach(built, id: \.self) { below in
        content(below).frame(width: below.width).fixedSize().onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[below] = $0 }
          .opacity(visible == below ? 1 : 0).allowsHitTesting(visible == below).padding(.top, top.height)
      }
      header.frame(width: place.card.width)
        .background {
          header.fixedSize().hidden().onGeometryChange(for: CGSize.self, of: \.size) {
            top = $0
            place.handle = CGSize(width: .infinity, height: $0.height)
          }
        }
    }
    .card(at: place, alignment: .topTrailing)
    .onChange(of: news.id, initial: true) { if !news.id.isEmpty { lastNews = news } }
    .onChange(of: wanted, initial: true) { if let wanted, !built.contains(wanted) { built.append(wanted) } }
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

  @ViewBuilder private func content(_ below: Below) -> some View {
    if let meeting {
      switch below {
      case .coach: open(meeting)
      case .news: news(of: meeting)
      }
    }
  }

  @ViewBuilder private var header: some View {
    if let meeting {
      VStack(spacing: 0) {
        pill(meeting)
        if app.callEnded { CallEnded(app: app).hairline(.top) } else if let call, !recording { CallOffer(app: app, call: call).hairline(.top) }
      }
    } else if let call {
      CallOffer(app: app, call: call)
    }
  }

  private func news(of meeting: Meeting) -> some View {
    VStack(spacing: 0) {
      if let problem = lastNews.problem { Notice(text: problem).padding([.horizontal, .bottom], 10) }
      if let approval = lastNews.approval {
        Confirmation(approval: approval) { app.coach(for: meeting).answer(approval, yes: $0) }.padding([.horizontal, .bottom], 10)
      } else if let nudge = lastNews.nudge, let move = nudge.move {
        suggestion(nudge, move).hairline(.top)
      }
    }
  }

  private func pill(_ meeting: Meeting) -> some View {
    HStack(spacing: 8) {
      Button {
        app.capsuleOpen.toggle()
      } label: {
        HStack(spacing: 8) {
          if recording {
            LiveDot(pulses: true)
          } else {
            CueMark()
          }
          if !recording {
            Text("Cue").font(.uiMedium).fixedSize()
          } else if app.recorder.state == .stopping {
            Text("Saving…").font(.uiMedium)
          } else {
            Text(app.recorder.startedAt ?? .now, style: .timer).font(.uiMedium).monospacedDigit().fixedSize()
          }
          Color.clear.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity).overlay(alignment: .leading) {
            // As wide as it will be, so it isn't cut anew at every step.
            Text(meeting.title.isEmpty ? recording ? "Recording" : "Untitled" : meeting.title).font(.ui).foregroundStyle(Color.mutedForeground)
              .lineLimit(1)
              .frame(width: max(0, Below.coach.width - top.width), alignment: .leading).opacity(visible == .coach ? 1 : 0)
          }
          .clipped().geometryGroup().accessibilityHidden(visible != .coach)
          if let silence = app.silence {
            Image(systemName: "speaker.slash").font(.system(size: 11)).foregroundStyle(Color.mutedForeground).help(silence)
          }
          Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium)).foregroundStyle(Color.mutedForeground)
            .rotationEffect(.degrees(visible == .coach ? 180 : 0))
        }
        .foregroundStyle(Color.foreground).frame(height: 40).contentShape(.rect)
      }
      .buttonStyle(.bare).help(app.capsuleOpen ? "Make it small" : "Show the transcript and the coach")
      HStack(spacing: 0) {
        if recording {
          IconButton("Stop recording", "stop.fill") { Task { await app.stop() } }.disabled(app.recorder.state != .live)
        } else {
          IconButton("Record", "record.circle") { Task { if await !app.record() { app.openMain?() } } }
        }
        IconButton(recording ? "Hide. The recording goes on" : "Hide", "xmark") { app.unfloat() }
      }
    }
    .padding(.leading, recording ? 14 : 10).padding(.trailing, 6)
  }

  private func suggestion(_ message: Message, _ move: Move) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text("\(move.verb.rawValue) · \(move.headline)").font(.labelMedium).foregroundStyle(Color.mutedForeground).lineLimit(1)
        Spacer()
        IconButton("Close", "xmark") { app.freshNudge = nil }
      }
      Text(move.line).font(.reading).lineSpacing(4).foregroundStyle(Color.foreground).textSelection(.enabled).fixedSize(
        horizontal: false, vertical: true
      )
      .direction(of: move.line).padding(.trailing, 8)
    }
    .padding(.leading, 14).padding(.trailing, 6).padding(.top, 4).padding(.bottom, 12)
  }

  private func open(_ meeting: Meeting) -> some View {
    VStack(spacing: 0) {
      if let problem = meeting.problem ?? app.silence { Notice(text: problem).padding(12) }
      if meeting.transcript.all.isEmpty {
        if recording { EmptyState(title: "Listening…", text: "Words appear here as people speak.").frame(height: 150) }
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(meeting.transcript.all.suffix(12)) { LineView(line: $0, name: meeting.name(of: $0), live: false) }
          }.padding(12)
        }
        .defaultScrollAnchor(.bottom).defaultScrollAnchor(.top, for: .alignment).frame(height: 150)
      }
      CoachView(app: app, meeting: meeting, live: recording, inCapsule: true).frame(height: 400).hairline(.top)
    }
    .hairline(.top).onExitCommand { app.capsuleOpen = false }
  }
}
