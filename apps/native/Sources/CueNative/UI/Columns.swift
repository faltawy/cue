import SwiftUI

/// A side column's width: the user drags its edge, and it stays that way.
struct Column {
  let key: String
  let standard: Double
  let limits: ClosedRange<Double>

  static let sidebar = Column(key: "sidebarWidth", standard: 244, limits: 180...400)
  static let coach = Column(key: "coachWidth", standard: 340, limits: 280...640)
  /// Around the floating side panels.
  static let gap = 8.0
  /// What the middle keeps when the window gets narrow.
  static let middle = 380.0

  func snapping(_ width: Double) -> Double { abs(width - standard) < 6 ? standard : width }

  func fitting(_ width: Double, in space: Double) -> Double { max(limits.lowerBound, min(width, limits.upperBound, space)) }
}

/// The gap beside a side panel. Drag to resize; it catches at the standard width, and a double-click goes back to it.
struct ColumnEdge: View {
  let column: Column
  /// The panel is to the right, so dragging left widens it.
  var trailing = false
  /// The width on screen, and the most there is room for.
  let shown: Double
  let space: Double
  @AppStorage private var width: Double
  @State private var start: Double?
  @State private var hovering = false

  init(_ column: Column, trailing: Bool = false, shown: Double, space: Double) {
    (self.column, self.trailing, self.shown, self.space) = (column, trailing, shown, space)
    _width = AppStorage(wrappedValue: column.standard, column.key)
  }

  var body: some View {
    Color.clear.frame(width: 0)
      .overlay {
        Capsule().fill(Color.mutedForeground).frame(width: 3, height: 36).opacity(start != nil || hovering ? 1 : 0).motion(.hover, value: hovering)
          .frame(width: 12).frame(maxHeight: .infinity).contentShape(.rect).pointerStyle(.columnResize).onHover { hovering = $0 }
          .gesture(drag).onTapGesture(count: 2) { width = column.standard }.offset(x: (trailing ? 0.5 : -0.5) * Column.gap)
      }
      .zIndex(1)
  }

  private var drag: some Gesture {
    DragGesture(minimumDistance: 1, coordinateSpace: .global)
      .onChanged { value in
        let from = start ?? shown
        start = from
        let new = column.snapping(column.fitting(from + (trailing ? -1 : 1) * value.translation.width, in: space))
        if new == column.standard, width != new { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        width = new
      }
      .onEnded { _ in start = nil }
  }
}
