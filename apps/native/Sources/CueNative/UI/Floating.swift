import SwiftUI

/// The coach on top of other apps, in the look the user chose.
struct FloatingView: View {
  let app: AppModel
  let mode: CoachMode
  let place: FloatingPlace
  var demo: Meeting?
  var demoCall: String?

  var body: some View {
    switch mode {
    case .window: CapsuleView(app: app, place: place, demo: demo, demoCall: demoCall)
    case .seamless: BarView(app: app, place: place, demo: demo, demoCall: demoCall)
    }
  }
}

/// What can't wait until the coach is opened.
struct News {
  var problem: String?
  var approval: Approval?
  var nudge: Message?
  var id: [String] { [problem, approval?.id.uuidString, nudge?.id.uuidString].compactMap { $0 } }
}

/// What both looks are about.
@MainActor
protocol FloatingContent: View {
  var app: AppModel { get }
  var demo: Meeting? { get }
  var demoCall: String? { get }
}

extension FloatingContent {
  var call: String? { demoCall ?? app.callOffer }
  /// A call is offered in place of the coach, unless the user put that there.
  var meeting: Meeting? { demo ?? app.recorder.meeting ?? (call != nil && app.floats != true ? nil : app.floating) }
  var recording: Bool { demo != nil ? !Demo.isIdle : app.recorder.meeting != nil }
  var news: News { meeting.map(app.news) ?? News() }
}

struct CueMark: View {
  private static let image = NSImage(contentsOf: resources.appending(path: "MenuBar/default.png")) ?? NSImage()
  var body: some View { Image(nsImage: Self.image).resizable().renderingMode(.template).frame(width: 18, height: 18) }
}

struct CallOffer: View {
  let app: AppModel
  let call: String

  var body: some View {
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
}

struct CallEnded: View {
  let app: AppModel

  var body: some View {
    HStack(spacing: 6) {
      Text("Call over?").font(.strong).foregroundStyle(Color.foreground)
      Spacer()
      Button("Keep going") { app.dismissCall() }.buttonStyle(.cue(.ghost))
      Button("Stop") { Task { await app.stop() } }.buttonStyle(.cue(.primary))
    }
    .padding(.leading, 14).padding(.trailing, 8).frame(height: 44)
  }
}

extension View {
  /// The one card of a floating window, drawn where its place says.
  func card(at place: FloatingPlace, shadow: Double = 14, solid: Double = 0.85) -> some View {
    frame(width: place.card.width, height: place.card.height, alignment: place.alignment).glass(shadow: shadow, solid: solid)
      .offset(x: place.card.minX, y: place.card.minY)
      .padding([.leading, .top], FloatingPlace.reach)
      .frame(width: 2 * FloatingPlace.reach, height: 2 * FloatingPlace.reach, alignment: .topLeading)
      .tint(Color.foreground)
  }
}

/// Where the card is, from the point the user put it at, with y going down. The window has room for all of a movement from
/// before it starts until after it ends, and shows that part of a larger view, so only the card moves.
@MainActor @Observable
final class FloatingPlace {
  /// Around the card, for its shadow.
  static let margin: CGFloat = 24
  /// How far the view goes from the point, which is in the middle of it, to every side.
  static let reach: CGFloat = 1_200
  fileprivate(set) var card = CGRect.zero
  @ObservationIgnored fileprivate(set) var room = CGRect.zero
  @ObservationIgnored fileprivate var goal = CGRect.zero
  @ObservationIgnored private var moving = false
  /// How much of it, from its top left, it can be dragged by.
  @ObservationIgnored var handle = CGSize.zero
  /// Off the point, where the screen ends before the card would.
  @ObservationIgnored fileprivate var fitted: (CGSize) -> CGRect = { CGRect(origin: CGPoint(x: -$0.width, y: 0), size: $0) }
  /// What stays where it is in the card while that grows.
  fileprivate(set) var alignment = Alignment.topTrailing
  @ObservationIgnored var makeRoom: (CGRect) -> Void = { _ in }

  /// From the corner to the left and down, or as far off it as the screen needs.
  static func fit(_ size: CGSize, to corner: NSPoint, in screen: NSRect) -> CGRect {
    CGRect(
      x: min(max(-size.width, screen.minX - corner.x), screen.maxX - corner.x - size.width),
      y: max(min(0, corner.y - screen.minY - size.height), corner.y - screen.maxY), width: size.width, height: size.height)
  }

  enum Side { case left, middle, right }

  /// Which part of the top of the screen is nearest.
  static func side(of point: NSPoint, in screen: NSRect) -> Side {
    let part = (point.x - screen.minX) / screen.width
    return part < 1 / 3 ? .left : part > 2 / 3 ? .right : .middle
  }

  /// The point there, a little under the menu bar.
  static func top(_ side: Side, of screen: NSRect) -> NSPoint {
    let x =
      switch side {
      case .left: screen.minX + 12
      case .middle: screen.midX
      case .right: screen.maxX - 12
      }
    return NSPoint(x: x, y: screen.maxY - 8)
  }

  /// Down from the top of the screen, in its middle or by the side the point is nearest to.
  static func hang(_ size: CGSize, from point: NSPoint, in screen: NSRect) -> CGRect {
    let side = side(of: point, in: screen)
    let top = top(side, of: screen)
    let left = side == .left ? 0 : side == .middle ? size.width / 2 : size.width
    return CGRect(x: top.x - left - point.x, y: point.y - top.y, width: size.width, height: size.height)
  }

  /// Shows the room, and nothing else, of the view in its window's content.
  func frame(in content: NSView) -> NSRect {
    NSRect(
      x: -Self.reach - room.minX + Self.margin, y: content.bounds.height - Self.reach + room.minY - Self.margin, width: 2 * Self.reach,
      height: 2 * Self.reach)
  }

  /// Moves to a size once it is known. Building what is in it takes a few frames; the movement starts after them instead
  /// of losing them.
  func follow(_ size: @escaping () -> CGSize?, along change: @escaping () -> Void, then done: @escaping () -> Void) {
    Task {
      try? await Task.sleep(for: .milliseconds(30))
      if let size = size() { move(to: size, along: change, then: done) }
    }
  }

  fileprivate func move(to size: CGSize, along change: @escaping () -> Void = {}, then done: @escaping () -> Void = {}) {
    let new = fitted(size)
    let first = card.isEmpty
    let still = first || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    // Asked twice, it would have nothing left to move and end before the first one is there.
    if moving, new == goal { return withAnimation(Motion.window.animation(still: still), change) }
    (goal, moving) = (new, true)
    room = first ? new : room.union(new)
    makeRoom(room)
    withAnimation(Motion.window.animation(still: still), completionCriteria: .removed) {
      card = new
      change()
    } completion: { [self] in
      guard goal == new else { return }
      moving = false
      room = new
      makeRoom(new)
      done()
    }
  }
}

/// The coach's window over other apps. It takes the size of what it shows, from the point the user put it at, and stays out
/// of screen shares.
@MainActor
final class FloatingWindow {
  private final class Panel: NSPanel {
    /// Whether it can be dragged by this point, buttons included, and how it goes along.
    var isHandle: (NSPoint) -> Bool = { _ in false }
    var drag: (NSPoint) -> Void = { _ in }
    var drop: () -> Void = {}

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
        if drags {
          drop()
        } else {
          super.sendEvent(event)
          super.sendEvent(next)
        }
        return
      }
    }
  }
  private let panel = Panel(
    contentRect: NSRect(x: 0, y: 0, width: 320, height: 56), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

  let mode: CoachMode
  /// It may be on another screen now.
  var dropped: () -> Void = {}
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

  /// Where the user put it: its top right corner, or the middle of its top in the seamless look.
  private var point = NSPoint.zero {
    didSet { if keepsPlace { UserDefaults.standard.set(NSStringFromPoint(point), forKey: placeKey) } }
  }
  private let keepsPlace: Bool
  private var placeKey: String { mode == .window ? "capsuleCorner" : "barPlace" }
  private let place = FloatingPlace()
  private var moves: (any NSObjectProtocol)?

  init(app: AppModel, mode: CoachMode, demo: Meeting? = nil, demoCall: String? = nil) {
    self.mode = mode
    keepsPlace = demo == nil && demoCall == nil
    panel.title = "Cue"
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.isMovableByWindowBackground = mode == .window
    let view = NSHostingView(rootView: FloatingView(app: app, mode: mode, place: place, demo: demo, demoCall: demoCall))
    view.sizingOptions = []
    panel.contentView?.addSubview(view)
    if keepsPlace, let saved = UserDefaults.standard.string(forKey: placeKey) {
      point = NSPointFromString(saved)
    } else if let screen = NSScreen.main?.visibleFrame {
      point = mode == .window ? NSPoint(x: screen.maxX - 20, y: screen.maxY - 16) : FloatingPlace.top(.middle, of: screen)
    }
    panel.isHandle = { [weak self] in self?.isHandle($0) ?? false }
    panel.drag = { [weak self] in self?.drag(to: $0) }
    panel.drop = { [weak self] in self?.land() }
    place.fitted = { [weak self] size in
      guard let self else { return .zero }
      return mode == .window ? FloatingPlace.fit(size, to: point, in: screen) : FloatingPlace.hang(size, from: point, in: screen)
    }
    alignCard()
    place.makeRoom = { [weak self] in self?.makeRoom($0) }
    moves = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { if NSEvent.pressedMouseButtons != 0 { self?.moved() } }
    }
  }

  /// For good, when the other look takes over.
  func close() {
    moves.map(NotificationCenter.default.removeObserver)
    panel.close()
  }

  /// What it may cover of the screen it is on.
  var screen: NSRect { screen(at: mode == .window ? NSPoint(x: point.x - 1, y: point.y - 1) : point) }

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
    let (x, y) = (point.x - FloatingPlace.margin + place.room.minX, panel.frame.height - point.y - FloatingPlace.margin + place.room.minY)
    return CGRect(origin: place.card.origin, size: place.handle).intersection(place.card).contains(CGPoint(x: x, y: y))
  }

  /// Anywhere, on any screen, but all of it.
  private func drag(to origin: NSPoint) {
    let screen = screen(at: NSEvent.mouseLocation)
    let frame = NSRect(origin: origin, size: panel.frame.size).insetBy(dx: FloatingPlace.margin, dy: FloatingPlace.margin)
    let x = min(max(frame.minX, screen.minX), screen.maxX - frame.width)
    let y = max(min(frame.minY, screen.maxY - frame.height), screen.minY)
    panel.setFrameOrigin(NSPoint(x: x - FloatingPlace.margin, y: y - FloatingPlace.margin))
  }

  private func makeRoom(_ room: CGRect) {
    let frame = NSRect(x: point.x + room.minX, y: point.y - room.maxY, width: room.width, height: room.height)
    panel.setFrame(frame.insetBy(dx: -FloatingPlace.margin, dy: -FloatingPlace.margin), display: false)
    if let content = panel.contentView { content.subviews.first?.frame = place.frame(in: content) }
    panel.displayIfNeeded()
  }

  /// Dragged: the point is wherever the card is now, also when the edge of the screen had kept it off the old one.
  private func moved() {
    let goal = place.goal
    point = NSPoint(
      x: panel.frame.minX + FloatingPlace.margin - place.room.minX, y: panel.frame.maxY - FloatingPlace.margin + place.room.minY)
    take(NSPoint(x: point.x + (mode == .window ? goal.maxX : goal.midX), y: point.y - goal.minY))
  }

  /// Let go: the seamless look goes to the nearest part of the top of the screen.
  private func land() {
    guard mode == .seamless else { return }
    take(FloatingPlace.top(FloatingPlace.side(of: point, in: screen), of: screen))
    alignCard()
    place.move(to: place.goal.size)
    dropped()
  }

  /// Counts from another point, without moving anything.
  private func take(_ new: NSPoint) {
    let (x, y) = (point.x - new.x, new.y - point.y)
    guard x != 0 || y != 0 else { return }
    point = new
    place.goal = place.goal.offsetBy(dx: x, dy: y)
    place.card = place.card.offsetBy(dx: x, dy: y)
    place.room = place.room.offsetBy(dx: x, dy: y)
    makeRoom(place.room)
  }

  private func alignCard() {
    guard mode == .seamless else { return }
    place.alignment =
      switch FloatingPlace.side(of: point, in: screen) {
      case .left: .topLeading
      case .middle: .top
      case .right: .topTrailing
      }
  }
}
