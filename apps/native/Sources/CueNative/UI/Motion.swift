import SwiftUI

/// Cue's motion: barely there. Things that are used all day, like tabs, lists and pages, just change; what appears by itself
/// fades in, and only the small window and a picked option travel.
enum Motion {
  case hover, enter, layout

  func animation(still: Bool) -> Animation? {
    switch self {
    case .hover: .easeOut(duration: 0.08)
    case .enter: .easeOut(duration: 0.12)
    case .layout: still ? nil : .easeOut(duration: 0.18)
    }
  }
}

extension View {
  func motion(_ motion: Motion, value: some Equatable) -> some View { modifier(Moving(motion: motion, value: value)) }

  /// Fades down and up while something goes on.
  func breathing() -> some View { modifier(Breathing()) }
}

private struct Moving<Value: Equatable>: ViewModifier {
  let motion: Motion
  let value: Value
  @Environment(\.accessibilityReduceMotion) private var still
  func body(content: Content) -> some View { content.animation(motion.animation(still: still), value: value) }
}

private struct Breathing: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var still

  func body(content: Content) -> some View {
    if still {
      content
    } else {
      content.phaseAnimator([1, 0.6]) { view, opacity in
        view.opacity(opacity)
      } animation: { _ in
        .easeInOut(duration: 1.2)
      }
    }
  }
}
