import SwiftUI

// What an agent's chat is made of, after shadcn/ui's AI Elements (ui.shadcn.com/docs/ai-elements): the same parts and looks.

/// One thing the agent did, as a quiet line. When there is more to see, it opens.
struct TraceRow<Detail: View>: View {
  let title: String
  var symbol: String?
  var note: String?
  var state = Step.State.done
  /// Open until the user says otherwise.
  var opens = false
  @ViewBuilder let detail: Detail
  @State private var chosen: Bool?
  @State private var hovering = false

  private var open: Bool { chosen ?? opens }
  private var plain: Bool { Detail.self == EmptyView.self }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if plain {
        line
      } else {
        Button {
          chosen = !open
        } label: {
          line.contentShape(.rect)
        }
        .buttonStyle(.bare).onHover { hovering = $0 }.accessibilityValue(open ? "Open" : "Closed")
      }
      if open, !plain {
        VStack(alignment: .leading, spacing: 8) { detail }
          .font(.label).foregroundStyle(Color.mutedForeground).padding(.leading, 15).padding(.trailing, 4)
          .overlay(alignment: .leading) { Color.border.frame(width: 1) }
          .padding(.leading, 7).padding(.top, 8).padding(.bottom, 4)
      }
    }
  }

  private var line: some View {
    HStack(spacing: 8) {
      if let symbol { Image(systemName: symbol).font(.system(size: 11)).frame(width: 15) }
      Text(title).lineLimit(1).shimmer(state == .running)
      if let note { Text(note).monospacedDigit().opacity(0.7).fixedSize() }
      if !plain {
        Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)).rotationEffect(.degrees(open ? 90 : 0)).padding(.leading, -3)
      }
    }
    .font(.ui).foregroundStyle(state == .failed ? Color.destructive : hovering ? .foreground : .mutedForeground).help(title)
  }
}

extension TraceRow where Detail == EmptyView {
  init(title: String, symbol: String? = nil, note: String? = nil, state: Step.State = .done) {
    self.init(title: title, symbol: symbol, note: note, state: state) { EmptyView() }
  }
}

/// How the agent got to its answer: its thinking, then what it looked at. Several finished steps fold into one line.
struct Trace: View {
  let thought: Thought?
  let steps: [Step]

  var body: some View {
    let own = steps.filter { $0.parent == nil }
    VStack(alignment: .leading, spacing: 8) {
      if let thought { ThoughtRow(thought: thought) }
      if own.count > 2 {
        let running = own.last { $0.state == .running }
        let failed = own.count { $0.state == .failed }
        TraceRow(
          title: running?.title ?? "Took \(own.count) steps", symbol: "list.bullet", note: failed > 0 ? "\(failed) failed" : nil,
          state: running == nil ? .done : .running, opens: running != nil
        ) { rows(own) }
      } else {
        rows(own)
      }
    }
  }

  private func rows(_ steps: [Step]) -> some View {
    ForEach(steps) { step in StepRow(step: step, inside: self.steps.filter { $0.parent == step.id }) }
  }
}

private struct ThoughtRow: View {
  let thought: Thought

  var body: some View {
    let title =
      thought.seconds.map {
        $0 < 1
          ? "Thought for a moment" : "Thought for \(Duration.seconds($0.rounded()).formatted(.units(allowed: [.minutes, .seconds], width: .narrow)))"
      } ?? "Thinking"
    let state = thought.seconds == nil ? Step.State.running : .done
    if thought.text.isEmpty {
      TraceRow(title: title, symbol: "lightbulb", state: state)
    } else {
      TraceRow(title: title, symbol: "lightbulb", state: state, opens: state == .running) {
        MarkdownText(thought.text, keepsLines: true).opacity(0.75)
      }
    }
  }
}

/// A tool call, from what went in to what came out; or a helper, with its own calls.
private struct StepRow: View {
  let step: Step
  let inside: [Step]

  var body: some View {
    if inside.isEmpty, step.input == nil, step.output == nil {
      TraceRow(title: step.title, symbol: step.symbol, state: step.state)
    } else {
      TraceRow(title: step.title, symbol: step.symbol, state: step.state, opens: step.state == .running && !inside.isEmpty) {
        ForEach(inside) { TraceRow(title: $0.title, symbol: $0.symbol, state: $0.state) }
        if inside.isEmpty, let input = step.input { Text(input).lineLimit(8).textSelection(.enabled).direction(of: input) }
        if let output = step.output { Output(text: output) }
      }
    }
  }

  private struct Output: View {
    let text: String

    var body: some View {
      ScrollView {
        Text(text).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).direction(of: text)
          .frame(maxWidth: .infinity, alignment: .leading).padding(10)
      }
      .fadesWhereMoreIsBelow().frame(maxHeight: 180).fixedSize(horizontal: false, vertical: true).background(
        Color.muted, in: .rect(cornerRadius: Radius.md))
    }
  }
}

/// The pages behind an answer.
struct Sources: View {
  let sources: [Source]
  @Environment(\.openURL) private var openURL

  var body: some View {
    TraceRow(title: "Used \(sources.count) \(sources.count == 1 ? "source" : "sources")", symbol: "globe") {
      ForEach(sources, id: \.url) { source in
        Button {
          openURL(source.url)
        } label: {
          HStack(spacing: 6) {
            Text(source.title).lineLimit(1).truncationMode(.tail)
            Text(source.url.host() ?? "").lineLimit(1).opacity(0.7).layoutPriority(-1)
            Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .semibold))
          }
          .contentShape(.rect)
        }
        .buttonStyle(.bare).help(source.url.absoluteString)
      }
    }
  }
}

/// Asks before the agent changes anything.
struct Confirmation: View {
  let approval: Approval
  let answer: (Bool) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "wrench.and.screwdriver").font(.system(size: 12)).foregroundStyle(Color.foreground).frame(width: 30, height: 30)
          .background(Color.muted, in: .rect(cornerRadius: Radius.sm)).outline(.border, Radius.sm)
        VStack(alignment: .leading, spacing: 4) {
          Text("\(approval.title)?").font(.strong).foregroundStyle(Color.foreground)
          if !approval.detail.isEmpty {
            ScrollView {
              Text(approval.detail).font(.label).foregroundStyle(Color.mutedForeground).textSelection(.enabled).direction(of: approval.detail)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fadesWhereMoreIsBelow().frame(maxHeight: 180).fixedSize(horizontal: false, vertical: true)
          }
        }
      }
      HStack(spacing: 8) {
        Spacer()
        Button("Deny") { answer(false) }.buttonStyle(.cue(.secondary))
        Button("Allow once") { answer(true) }.buttonStyle(.cue(.primary))
      }
    }
    .padding(12).background(Color.card, in: .rect(cornerRadius: Radius.lg)).outline(.border, Radius.lg)
  }
}

/// What can be done with a message, right under it.
struct MessageAction: View {
  let label: String
  let symbol: String
  let action: () -> Void
  @State private var done = false

  init(_ label: String, _ symbol: String, action: @escaping () -> Void) { (self.label, self.symbol, self.action) = (label, symbol, action) }

  static func copy(_ text: String) -> MessageAction { MessageAction("Copy", "doc.on.doc") { copyText(text) } }

  var body: some View {
    Button {
      action()
      done = true
      Task {
        try? await Task.sleep(for: .seconds(1.5))
        done = false
      }
    } label: {
      Image(systemName: done && label == "Copy" ? "checkmark" : symbol).font(.system(size: 11))
    }
    .buttonStyle(.cueIcon).help(label).accessibilityLabel(label)
  }
}

/// The thread. It follows the answer being written, unless the user scrolled up to read; then a button leads back down.
struct ChatScroller<Content: View>: View {
  @ViewBuilder let content: Content
  @State private var place = ScrollPosition(edge: .bottom)
  @State private var away = false

  var body: some View {
    ScrollView { content }
      .scrollPosition($place).defaultScrollAnchor(.bottom, for: .initialOffset).defaultScrollAnchor(.top, for: .alignment)
      .onScrollGeometryChange(for: Extent.self) {
        Extent(
          height: $0.contentSize.height, below: $0.contentSize.height + $0.contentInsets.bottom - $0.visibleRect.maxY, room: $0.containerSize.height)
      } action: { old, new in
        // Growing, or less room, moves the end away; only the user scrolling means they left it.
        if !away, new.height > old.height || new.room < old.room { place.scrollTo(edge: .bottom) } else { away = new.below > 40 }
      }
      .overlay(alignment: .bottom) {
        if away {
          Button {
            withAnimation(.easeOut(duration: 0.18)) { place.scrollTo(edge: .bottom) }
          } label: {
            Image(systemName: "arrow.down").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.foreground).frame(width: 28, height: 28)
              .background(Color.popover, in: .circle).overlay { Circle().strokeBorder(Color.border) }.shadow(
                color: .black.opacity(0.08), radius: 4, y: 1)
          }
          .buttonStyle(.bare).help("Go to the end").accessibilityLabel("Go to the end").padding(.bottom, 12).transition(.opacity)
        }
      }
      .motion(.enter, value: away)
  }

  private struct Extent: Equatable {
    let height: Double
    let below: Double
    let room: Double
  }
}

extension View {
  /// A light passing over words that stand for work going on.
  func shimmer(_ on: Bool = true) -> some View { modifier(Shimmer(on: on)) }
}

private struct Shimmer: ViewModifier {
  let on: Bool
  @Environment(\.accessibilityReduceMotion) private var still

  func body(content: Content) -> some View {
    if on, !still {
      TimelineView(.animation(minimumInterval: 1 / 30)) { time in
        let at = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2 * 1.6 - 0.3
        content.mask {
          LinearGradient(
            stops: [
              .init(color: .black, location: at - 0.3), .init(color: .black.opacity(0.35), location: at), .init(color: .black, location: at + 0.3),
            ],
            startPoint: .leading, endPoint: .trailing)
        }
      }
    } else {
      content
    }
  }
}

extension View {
  /// On a scroll view: its last line fades until the end is in view, so nobody takes the visible part for the whole.
  func fadesWhereMoreIsBelow() -> some View { modifier(FadeBelow()) }
}

private struct FadeBelow: ViewModifier {
  @State private var more = false

  func body(content: Content) -> some View {
    content.onScrollGeometryChange(for: Bool.self) {
      $0.visibleRect.maxY < $0.contentSize.height - 1
    } action: {
      more = $1
    }
    .mask {
      VStack(spacing: 0) {
        Color.black
        LinearGradient(colors: [.black, more ? .clear : .black], startPoint: .top, endPoint: .bottom).frame(height: 32)
      }
    }
  }
}
