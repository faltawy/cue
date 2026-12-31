import SwiftUI

/// Cue's motion: barely there. Things that are used all day, like tabs, lists and pages, just change; what appears by itself
/// fades in, and only the small window, a picked option and the card about a meeting travel.
enum Motion {
  /// `window` is the small window: slow enough to follow, and turned around halfway without a jolt.
  /// While its shape moves, what was in it has gone before what comes is there, so the two are never read over each other.
  case hover, enter, layout, window, leave, arrive

  func animation(still: Bool) -> Animation? {
    switch self {
    case .hover: .easeOut(duration: 0.08)
    case .enter: .easeOut(duration: 0.12)
    case .layout: still ? nil : .easeOut(duration: 0.18)
    case .window: still ? nil : .smooth(duration: 0.35)
    case .leave: .easeOut(duration: 0.1)
    case .arrive: .easeOut(duration: 0.2).delay(still ? 0 : 0.06)
    }
  }
}

extension View {
  func motion(_ motion: Motion, value: some Equatable) -> some View { modifier(Moving(motion: motion, value: value)) }
  /// Only how visible it is. Where it is goes along with the shape around it.
  func fading(in shown: Bool) -> some View { modifier(Fading(shown: shown)) }
}

private struct Moving<Value: Equatable>: ViewModifier {
  let motion: Motion
  let value: Value
  @Environment(\.accessibilityReduceMotion) private var still
  func body(content: Content) -> some View { content.animation(motion.animation(still: still), value: value) }
}

private struct Fading: ViewModifier {
  let shown: Bool
  @Environment(\.accessibilityReduceMotion) private var still
  func body(content: Content) -> some View {
    content.animation((shown ? Motion.arrive : .leave).animation(still: still)) { $0.opacity(shown ? 1 : 0) }
  }
}
