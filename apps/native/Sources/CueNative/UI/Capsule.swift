import SwiftUI

/// The one small window on top of the call. It offers to record, then stays as a pill that opens into the transcript and
/// the coach. It only grows and shrinks: same corners, same place.
struct CapsuleView: View {
  @Bindable var app: AppModel
  var demo: Meeting?
  var demoCall: String?
  /// How large it wants to be. The window goes there, and what is in it stays where it will be.
  var resize: (CGSize) -> Void = { _ in }
  /// What is under the pill. It stays until the window has closed over it.
  @State private var below: Below?

  private enum Below { case coach, news }

  private var meeting: Meeting? { demo ?? app.recorder.meeting }
  private var wanted: Below? { meeting.flatMap { app.capsuleOpen ? .coach : hasNews($0) ? .news : nil } }
  private var width: CGFloat? { wanted == .coach ? 380 : wanted == .news || app.callEnded || meeting == nil ? 320 : nil }

  var body: some View {
    CapsuleLayout(width: width, opened: wanted != nil, resize: resize) {
      VStack(spacing: 0) {
        if let meeting {
          if app.callEnded { ended.hairline(.bottom) }
          pill(meeting)
        } else if let call = demoCall ?? app.callOffer {
          offer(call)
        }
      }
      Group {
        if let meeting {
          switch below {
          case .coach: open(meeting).frame(width: 380)
          case .news: news(of: meeting).frame(width: 320)
          case nil: EmptyView()
          }
        }
      }
      .transition(.asymmetric(insertion: .opacity, removal: .identity)).opacity(wanted == nil ? 0 : 1)
      .animation(.easeOut(duration: 0.16), value: wanted)
    }
    .background(Color.sidebar.opacity(0.85)).background(Backdrop(material: .hudWindow)).clipShape(.rect(cornerRadius: Radius.xl2))
    .outline(.sidebarBorder, Radius.xl2)
    .tint(Color.foreground)
    .task(id: wanted) {
      if wanted == nil {
        try? await Task.sleep(for: .seconds(CapsuleWindow.travel))
        if Task.isCancelled { return }
      }
      withAnimation(.easeOut(duration: 0.16)) { below = wanted }
    }
  }

  private func hasNews(_ meeting: Meeting) -> Bool {
    meeting.problem != nil || !app.coach(for: meeting).approvals.isEmpty || nudge(in: meeting) != nil
  }

  /// What can't wait until the pill is opened.
  @ViewBuilder private func news(of meeting: Meeting) -> some View {
    let coach = app.coach(for: meeting)
    if let problem = meeting.problem { Notice(text: problem).padding([.horizontal, .bottom], 10) }
    if let approval = coach.approvals.first {
      Confirmation(approval: approval) { coach.answer(approval, yes: $0) }.padding([.horizontal, .bottom], 10)
    } else if let nudge = nudge(in: meeting), let move = nudge.move {
      suggestion(nudge, move).hairline(.top)
    }
  }

  private func offer(_ call: String) -> some View {
    HStack(spacing: 10) {
      if let icon = CallApps.icon(call) { Image(nsImage: icon).resizable().frame(width: 28, height: 28) }
      VStack(alignment: .leading, spacing: 0) {
        Text("On a call?").font(.strong).foregroundStyle(Color.foreground)
        Text(CallApps.name(call)).font(.label).foregroundStyle(Color.mutedForeground).lineLimit(1)
      }
      Spacer(minLength: 4)
      IconButton("Not now", "xmark") { app.dismissCall() }
      Button("Record") { Task { if await !app.record() { app.openMain?() } } }.buttonStyle(.cue(.primary))
    }
    .padding(10)
  }

  private var ended: some View {
    HStack(spacing: 6) {
      Text("Call over?").font(.strong).foregroundStyle(Color.foreground)
      Spacer()
      Button("Keep going") { app.dismissCall() }.buttonStyle(.cue(.ghost))
      Button("Stop") { Task { await app.stop() } }.buttonStyle(.cue(.primary))
    }
    .padding(.leading, 14).padding(.trailing, 8).frame(height: 44)
  }

  private func pill(_ meeting: Meeting) -> some View {
    HStack(spacing: 8) {
      Button {
        app.capsuleOpen.toggle()
      } label: {
        HStack(spacing: 8) {
          LiveDot(pulses: true)
          if app.recorder.state == .stopping {
            Text("Saving…").font(.uiMedium)
          } else {
            Text(app.recorder.startedAt ?? .now, style: .timer).font(.uiMedium).monospacedDigit().fixedSize()
          }
          if app.capsuleOpen {
            Text(meeting.title.isEmpty ? "Recording" : meeting.title).font(.ui).foregroundStyle(Color.mutedForeground).lineLimit(1)
              .transition(.asymmetric(insertion: .opacity, removal: .identity))
          }
          Spacer(minLength: 0)
          if !app.capsuleOpen, let silence = app.silence {
            Image(systemName: "speaker.slash").font(.system(size: 11)).foregroundStyle(Color.mutedForeground).help(silence)
          }
          Image(systemName: app.capsuleOpen ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .medium)).foregroundStyle(
            Color.mutedForeground)
        }
        .foregroundStyle(Color.foreground).frame(height: 40).contentShape(.rect).animation(.easeOut(duration: 0.16), value: app.capsuleOpen)
      }
      .buttonStyle(.bare).help(app.capsuleOpen ? "Make it small" : "Show the transcript and the coach")
      IconButton("Stop recording", "stop.fill") { Task { await app.stop() } }.disabled(app.recorder.state != .live)
    }
    .padding(.leading, 14).padding(.trailing, 6)
  }

  /// The newest suggestion, until it is rated, closed or too old to use.
  private func nudge(in meeting: Meeting) -> Message? {
    meeting.chat.last { $0.kind == .nudge }.flatMap { $0.id == app.freshNudge && $0.useful == nil ? $0 : nil }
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
        EmptyState(title: "Listening…", text: "Words appear here as people speak.").frame(height: 150)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(meeting.transcript.all.suffix(12)) { LineView(line: $0, name: meeting.name(of: $0), live: false) }
          }.padding(12)
        }
        .defaultScrollAnchor(.bottom).frame(height: 150)
      }
      CoachView(app: app, meeting: meeting, live: true, inCapsule: true).frame(height: 400).hairline(.top)
    }
    .hairline(.top).onExitCommand { app.capsuleOpen = false }
  }
}

/// The pill, and what is under it at its full size against the right edge, whatever the window shows of it so far.
private struct CapsuleLayout: Layout {
  let width: CGFloat?
  let opened: Bool
  let resize: (CGSize) -> Void

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
    let pill = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
    let below = opened ? subviews.dropFirst().map { $0.sizeThatFits(.unspecified).height }.reduce(0, +) : 0
    let size = CGSize(width: width ?? pill.width, height: pill.height + below)
    Task { @MainActor in resize(size) }
    return proposal.replacingUnspecifiedDimensions(by: size)
  }

  func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
    let across = ProposedViewSize(width: bounds.width, height: nil)
    subviews[0].place(at: bounds.origin, proposal: across)
    let top = bounds.minY + subviews[0].sizeThatFits(across).height
    for view in subviews.dropFirst() { view.place(at: CGPoint(x: bounds.maxX, y: top), anchor: .topTrailing, proposal: .unspecified) }
  }
}

/// The capsule's window. It takes the size of what it shows, from its top right corner, and stays out of screen shares.
@MainActor
final class CapsuleWindow {
  private final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
  }
  private let panel = Panel(
    contentRect: NSRect(x: 0, y: 0, width: 320, height: 56), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

  private var shown = false
  /// Once it is small again, the keyboard goes back to the app that had it.
  var open = false {
    didSet {
      guard oldValue, !open, shown, panel.isKeyWindow else { return }
      panel.orderOut(nil)
      panel.orderFrontRegardless()
    }
  }
  var hides = true { didSet { panel.sharingType = hides ? .none : .readOnly } }

  /// How long it takes to open or close.
  static let travel = 0.2
  /// Where the user put its top right corner. Opening near an edge of the screen moves it away only for as long as it is open.
  private var corner = NSPoint.zero
  private var size = CGSize.zero

  init(app: AppModel, demo: Meeting? = nil, demoCall: String? = nil) {
    panel.title = "Cue"
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = true
    panel.isMovableByWindowBackground = true
    let view = NSHostingView(rootView: CapsuleView(app: app, demo: demo, demoCall: demoCall) { [weak self] in self?.fit($0) })
    view.sizingOptions = []
    panel.contentView = view
    if let screen = NSScreen.main?.visibleFrame { panel.setFrameTopLeftPoint(NSPoint(x: screen.maxX - 340, y: screen.maxY - 16)) }
    if demo == nil, demoCall == nil { panel.setFrameAutosaveName("capsule") }
    corner = NSPoint(x: panel.frame.maxX, y: panel.frame.maxY)
    NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, NSEvent.pressedMouseButtons != 0 else { return }
        self.corner = NSPoint(x: self.panel.frame.maxX, y: self.panel.frame.maxY)
      }
    }
    NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: panel, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.panel.invalidateShadow() }
    }
  }

  /// Typing goes here, without leaving the call's app.
  func takeKeyboard() { panel.makeKey() }

  func show(_ visible: Bool) {
    guard visible != shown else { return }
    shown = visible
    if visible, !panel.isVisible {
      panel.alphaValue = 0
      panel.orderFrontRegardless()
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = visible ? 0.2 : 0.1
      panel.animator().alphaValue = visible ? 1 : 0
    } completionHandler: {
      MainActor.assumeIsolated { if !self.shown { self.panel.orderOut(nil) } }
    }
  }

  private func fit(_ size: CGSize) {
    guard size.width > 0, size.height > 0, size != self.size else { return }
    let opens = size.height != self.size.height
    self.size = size
    var frame = NSRect(x: corner.x - size.width, y: corner.y - size.height, width: size.width, height: size.height)
    if let screen = (panel.screen ?? NSScreen.main)?.visibleFrame {
      frame.origin.x = min(max(frame.minX, screen.minX), screen.maxX - size.width)
      frame.origin.y = min(max(frame.minY, screen.minY), screen.maxY - size.height)
    }
    NSAnimationContext.runAnimationGroup {
      // Another digit in the time isn't worth a movement.
      $0.duration = shown && opens && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? Self.travel : 0
      $0.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.8, 0.25, 1)
      panel.animator().setFrame(frame, display: true)
    }
  }
}
