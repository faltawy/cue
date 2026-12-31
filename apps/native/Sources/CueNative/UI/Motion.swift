import SwiftUI

/// Cue's motion: barely there. Things that are used all day, like tabs, lists and pages, just change; what appears by itself
/// fades in, and only the small window, a picked option and the card about a meeting travel.
enum Motion {
  /// `window` is the small window: slow enough to follow, and turned around halfway without a jolt.
  case hover, enter, layout, window

  func animation(still: Bool) -> Animation? {
    switch self {
    case .hover: .easeOut(duration: 0.08)
    case .enter: .easeOut(duration: 0.12)
    case .layout: still ? nil : .easeOut(duration: 0.18)
    case .window: still ? nil : .smooth(duration: 0.35)
    }
  }
}

extension View {
  func motion(_ motion: Motion, value: some Equatable) -> some View { modifier(Moving(motion: motion, value: value)) }
}

private struct Moving<Value: Equatable>: ViewModifier {
  let motion: Motion
  let value: Value
  @Environment(\.accessibilityReduceMotion) private var still
  func body(content: Content) -> some View { content.animation(motion.animation(still: still), value: value) }
}
