import SwiftUI

/// The one small window on top of the call. It offers to record, then stays as a pill that opens into the transcript and
/// the coach. All of it moves as one, out of the corner the pill's button is in and back into it.
struct CapsuleView: View {
  @Bindable var app: AppModel
  let place: CapsulePlace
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

  private struct News {
    var problem: String?
    var approval: Approval?
    var nudge: Message?
    var id: [String] { [problem, approval?.id.uuidString, nudge?.id.uuidString].compactMap { $0 } }
  }

  private static let mark = NSImage(contentsOf: resources.appending(path: "MenuBar/default.png")) ?? NSImage()
  private var call: String? { demoCall ?? app.callOffer }
  /// A call is offered in place of the pill, unless the user put that there.
  private var meeting: Meeting? { demo ?? app.recorder.meeting ?? (call != nil && app.floats != true ? nil : app.floating) }
  private var recording: Bool { demo != nil ? !Demo.isIdle : app.recorder.meeting != nil }

  /// What can't wait until the pill is opened.
  private var news: News {
    guard let meeting else { return News() }
    let approval = app.coach(for: meeting).approvals.first
    return News(problem: meeting.problem, approval: approval, nudge: approval == nil ? nudge(in: meeting) : nil)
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
            place.handle = $0.height
          }
        }
    }
    .frame(width: place.card.width, height: place.card.height, alignment: .topTrailing).glass(shadow: 14)
    .offset(x: place.card.minX, y: place.card.minY)
    .padding([.leading, .top], CapsulePlace.reach).frame(width: 2 * CapsulePlace.reach, height: 2 * CapsulePlace.reach, alignment: .topLeading)
    .tint(Color.foreground)
    .onChange(of: news.id, initial: true) { if !news.id.isEmpty { lastNews = news } }
    .onChange(of: wanted, initial: true) { if let wanted, !built.contains(wanted) { built.append(wanted) } }
    .onChange(of: size, initial: true) {
      // Building the coach takes a few frames; the movement starts after them instead of losing them.
      Task {
        try? await Task.sleep(for: .milliseconds(30))
        guard let size else { return }
        place.move(to: size) {
          visible = wanted
        } then: {
          built.removeAll { $0 != wanted }
          heights = heights.filter { $0.key == wanted }
        }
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
        if app.callEnded { ended.hairline(.top) } else if let call, !recording { offer(call).hairline(.top) }
      }
    } else if let call {
      offer(call)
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
          if recording {
            LiveDot(pulses: true)
          } else {
            Image(nsImage: Self.mark).resizable().renderingMode(.template).frame(width: 18, height: 18)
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
        if recording { EmptyState(title: "Listening…", text: "Words appear here as people speak.").frame(height: 150) }
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            ForEach(meeting.transcript.all.suffix(12)) { LineView(line: $0, name: meeting.name(of: $0), live: false) }
          }.padding(12)
        }
        .defaultScrollAnchor(.bottom).frame(height: 150)
      }
      CoachView(app: app, meeting: meeting, live: recording, inCapsule: true).frame(height: 400).hairline(.top)
    }
    .hairline(.top).onExitCommand { app.capsuleOpen = false }
  }
}

/// Where the card is, from the corner the user put it at, with y going down. The window has room for all of a movement from
/// before it starts until after it ends, and shows that part of a larger view, so only the card moves.
@MainActor @Observable
final class CapsulePlace {
  /// Around the card, for its shadow.
  static let margin: CGFloat = 24
  /// How far the view goes from the corner, which is in the middle of it, to every side.
  static let reach: CGFloat = 1_200
  fileprivate(set) var card = CGRect.zero
  @ObservationIgnored fileprivate(set) var room = CGRect.zero
  @ObservationIgnored fileprivate var goal = CGRect.zero
  /// How much of its top it can be dragged by.
  @ObservationIgnored fileprivate var handle: CGFloat = 0
  /// Off the corner, where the screen ends before the card would.
  @ObservationIgnored fileprivate var fitted: (CGSize) -> CGRect = { CGRect(origin: CGPoint(x: -$0.width, y: 0), size: $0) }
  @ObservationIgnored var makeRoom: (CGRect) -> Void = { _ in }

  /// From the corner to the left and down, or as far off it as the screen needs.
  static func fit(_ size: CGSize, to corner: NSPoint, in screen: NSRect) -> CGRect {
    CGRect(
      x: min(max(-size.width, screen.minX - corner.x), screen.maxX - corner.x - size.width),
      y: max(min(0, corner.y - screen.minY - size.height), corner.y - screen.maxY), width: size.width, height: size.height)
  }

  /// Shows the room, and nothing else, of the view in its window's content.
  func frame(in content: NSView) -> NSRect {
    NSRect(
      x: -Self.reach - room.minX + Self.margin, y: content.bounds.height - Self.reach + room.minY - Self.margin, width: 2 * Self.reach,
      height: 2 * Self.reach)
  }

  fileprivate func move(to size: CGSize, along change: @escaping () -> Void, then done: @escaping () -> Void) {
    let new = fitted(size)
    goal = new
    let first = card.isEmpty
    room = first ? new : room.union(new)
    makeRoom(room)
    let still = first || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    withAnimation(Motion.window.animation(still: still), completionCriteria: .removed) {
      card = new
      change()
    } completion: { [self] in
      guard goal == new else { return }
      room = new
      makeRoom(new)
      done()
    }
  }
}

/// The capsule's window. It takes the size of what it shows, from its top right corner, and stays out of screen shares.
@MainActor
final class CapsuleWindow {
  private final class Panel: NSPanel {
    /// Whether it can be dragged by this point, buttons included, and how it goes along.
    var isHandle: (NSPoint) -> Bool = { _ in false }
    var drag: (NSPoint) -> Void = { _ in }

    override var canBecomeKey: Bool { true }
    /// Otherwise the room for the shadow keeps the card away from the menu bar.
    override func constrainFrameRect(_ frame: NSRect, to _: NSScreen?) -> NSRect { frame }

    /// The pill is nearly all button, so what a press on it means is known only once the mouse moves or lets go.
    override func sendEvent(_ event: NSEvent) {
      guard event.type == .leftMouseDown, isHandle(event.locationInWindow) else { return super.sendEvent(event) }
      let (start, origin) = (NSEvent.mouseLocation, frame.origin)
      var drags = false
      while let next = nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
        let mouse = NSEvent.mouseLocation
        drags = drags || hypot(mouse.x - start.x, mouse.y - start.y) > 3
        if drags { drag(NSPoint(x: origin.x + mouse.x - start.x, y: origin.y + mouse.y - start.y)) }
        guard next.type == .leftMouseUp else { continue }
        if !drags {
          super.sendEvent(event)
          super.sendEvent(next)
        }
        return
      }
    }
  }
  private let panel = Panel(
    contentRect: NSRect(x: 0, y: 0, width: 320, height: 56), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

  private(set) var shown = false
  /// Once it is small again, the keyboard goes back to the app that had it.
  var open = false {
    didSet {
      guard oldValue, !open, shown, panel.isKeyWindow else { return }
      panel.orderOut(nil)
      panel.orderFrontRegardless()
    }
  }
  var hides = true { didSet { panel.sharingType = hides ? .none : .readOnly } }

  /// Where the user put its top right corner.
  private var corner = NSPoint.zero {
    didSet { if keepsPlace { UserDefaults.standard.set(NSStringFromPoint(corner), forKey: Self.cornerKey) } }
  }
  private let keepsPlace: Bool
  private static let cornerKey = "capsuleCorner"
  private let place = CapsulePlace()

  init(app: AppModel, demo: Meeting? = nil, demoCall: String? = nil) {
    keepsPlace = demo == nil && demoCall == nil
    panel.title = "Cue"
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.isMovableByWindowBackground = true
    let view = NSHostingView(rootView: CapsuleView(app: app, place: place, demo: demo, demoCall: demoCall))
    view.sizingOptions = []
    panel.contentView?.addSubview(view)
    if keepsPlace, let saved = UserDefaults.standard.string(forKey: Self.cornerKey) {
      corner = NSPointFromString(saved)
    } else if let screen = NSScreen.main?.visibleFrame {
      corner = NSPoint(x: screen.maxX - 20, y: screen.maxY - 16)
    }
    panel.isHandle = { [weak self] in self?.isHandle($0) ?? false }
    panel.drag = { [weak self] in self?.drag(to: $0) }
    place.fitted = { [weak self] size in
      guard let self else { return .zero }
      return CapsulePlace.fit(size, to: corner, in: screen(at: NSPoint(x: corner.x - 1, y: corner.y - 1)))
    }
    place.makeRoom = { [weak self] in self?.makeRoom($0) }
    NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { if NSEvent.pressedMouseButtons != 0 { self?.moved() } }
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

  /// What it may cover of the screen this point is on.
  private func screen(at point: NSPoint) -> NSRect {
    (NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main)?.visibleFrame ?? .infinite
  }

  private func isHandle(_ point: NSPoint) -> Bool {
    let (x, y) = (point.x - CapsulePlace.margin + place.room.minX, panel.frame.height - point.y - CapsulePlace.margin + place.room.minY)
    return place.card.contains(CGPoint(x: x, y: y)) && y < place.card.minY + place.handle
  }

  /// Anywhere, on any screen, but all of it.
  private func drag(to origin: NSPoint) {
    let screen = screen(at: NSEvent.mouseLocation)
    let frame = NSRect(origin: origin, size: panel.frame.size).insetBy(dx: CapsulePlace.margin, dy: CapsulePlace.margin)
    let x = min(max(frame.minX, screen.minX), screen.maxX - frame.width)
    let y = max(min(frame.minY, screen.maxY - frame.height), screen.minY)
    panel.setFrameOrigin(NSPoint(x: x - CapsulePlace.margin, y: y - CapsulePlace.margin))
  }

  private func makeRoom(_ room: CGRect) {
    let frame = NSRect(x: corner.x + room.minX, y: corner.y - room.maxY, width: room.width, height: room.height)
    panel.setFrame(frame.insetBy(dx: -CapsulePlace.margin, dy: -CapsulePlace.margin), display: false)
    if let content = panel.contentView { content.subviews.first?.frame = place.frame(in: content) }
    panel.displayIfNeeded()
  }

  /// Dragged: the corner is wherever the card is now, also when the edge of the screen had kept it off the old one.
  private func moved() {
    let shift = CGPoint(x: place.goal.maxX, y: place.goal.minY)
    corner = NSPoint(
      x: panel.frame.minX + CapsulePlace.margin - place.room.minX + shift.x, y: panel.frame.maxY - CapsulePlace.margin + place.room.minY - shift.y)
    guard shift != .zero else { return }
    place.goal = place.goal.offsetBy(dx: -shift.x, dy: -shift.y)
    place.card = place.card.offsetBy(dx: -shift.x, dy: -shift.y)
    place.room = place.room.offsetBy(dx: -shift.x, dy: -shift.y)
  }
}
