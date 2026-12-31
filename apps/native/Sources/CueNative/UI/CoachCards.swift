import SwiftUI

struct CopyButton: View {
  let label: String
  let text: String
  var kind = CueButton.Kind.ghost
  @State private var copied = false

  var body: some View {
    Button {
      copyText(text)
      copied = true
      Task {
        try? await Task.sleep(for: .seconds(1.5))
        copied = false
      }
    } label: {
      HStack(spacing: 5) {
        Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 11)).frame(width: 13)
        Text(copied ? "Copied" : label)
      }
    }
    .buttonStyle(.cue(kind))
  }
}

func copyText(_ text: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}

private struct Card<Content: View>: View {
  var accent = false
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 8) { content }
      .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Color.card, in: .rect(cornerRadius: Radius.xl)).outline(
        accent ? .input : .border, Radius.xl)
  }
}

/// A line to say, why, and the moment that calls for it.
struct MoveCard: View {
  let move: Move
  var accent = false
  var useful: Bool?
  var rate: ((Bool) -> Void)?
  var open: ((String) -> Void)?

  var body: some View {
    Card(accent: accent) {
      VStack(alignment: .leading, spacing: 2) {
        Text(move.label).font(.captionMedium).foregroundStyle(Color.mutedForeground)
        Text(move.headline).font(.strong).foregroundStyle(Color.foreground).direction(of: move.headline)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(move.verb.rawValue).font(.captionMedium).foregroundStyle(Color.mutedForeground)
        Text(move.line).font(.reading).lineSpacing(4).foregroundStyle(Color.foreground).textSelection(.enabled).direction(of: move.line)
      }
      if let caveat = move.caveat, !caveat.isEmpty { Text(caveat).font(.label).foregroundStyle(Color.mutedForeground).direction(of: caveat) }
      if let source = move.source, !source.isEmpty {
        Label(source, systemImage: "doc.text.magnifyingglass").font(.label).foregroundStyle(Color.mutedForeground).lineLimit(2)
      }
      if let quote = move.quote, !quote.isEmpty { QuoteLine(quote: quote, speaker: move.speaker, at: move.at, open: open) }
      HStack(spacing: 2) {
        CopyButton(label: "Copy", text: move.line).padding(.leading, -10)
        Spacer()
        if let rate {
          rating("Useful", "hand.thumbsup", true, rate)
          rating("Not useful", "hand.thumbsdown", false, rate)
        }
      }
      .padding(.bottom, -4)
    }
  }

  private func rating(_ label: String, _ symbol: String, _ value: Bool, _ rate: @escaping (Bool) -> Void) -> some View {
    IconButton(label, useful == value ? "\(symbol).fill" : symbol) { rate(value) }.disabled(useful != nil && useful != value)
  }
}

private struct QuoteLine: View {
  let quote: String
  let speaker: String?
  let at: String?
  let open: ((String) -> Void)?

  var body: some View {
    Button {
      if let at { open?(at) }
    } label: {
      VStack(alignment: .leading, spacing: 1) {
        Text([speaker, at].compactMap(\.self).joined(separator: " · ")).font(.caption_).foregroundStyle(Color.mutedForeground).monospacedDigit()
        Text("“\(quote)”").font(.label).foregroundStyle(Color.mutedForeground).lineLimit(3).direction(of: quote)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.bare).disabled(at == nil || open == nil).help("Show it in the transcript")
  }
}

struct TalkBars: View {
  let talk: Talk

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      ForEach(talk.shares, id: \.name) { share in
        HStack(spacing: 8) {
          Text(share.name).font(.label).foregroundStyle(Color.mutedForeground).lineLimit(1).frame(width: 84, alignment: .leading).help(share.name)
          GeometryReader { area in
            Capsule().fill(Color.input).overlay(alignment: .leading) {
              Capsule().fill(share.name == "You" ? Color.foreground : .mutedForeground).frame(
                width: area.size.width * share.seconds / max(talk.total, 1))
            }
          }
          .frame(height: 4)
          Text("\(talk.percent(share))%").font(.caption_).monospacedDigit().foregroundStyle(Color.mutedForeground).frame(
            width: 34, alignment: .trailing)
        }
      }
      Text("Your longest stretch \(Line.time(talk.longest)) · \(talk.questions) \(talk.questions == 1 ? "question" : "questions") asked").font(
        .caption_
      ).foregroundStyle(Color.mutedForeground).monospacedDigit()
    }
  }
}

struct WrapUpCard: View {
  let wrapUp: WrapUp
  let talk: Talk?
  let addToNotes: (String) -> Void
  let open: (String) -> Void
  @State private var added = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Card {
        heading("Promises")
        if wrapUp.commitments.isEmpty { Text("None were made.").font(.ui).foregroundStyle(Color.mutedForeground) }
        ForEach(Array(wrapUp.commitments.enumerated()), id: \.offset) { _, promise in item(promise.text) }
        if !wrapUp.commitments.isEmpty {
          Button(added ? "Added" : "Add to notes") {
            addToNotes(wrapUp.commitments.map { "- [ ] \($0.text)" }.joined(separator: "\n"))
            added = true
          }
          .buttonStyle(.cue(.secondary)).disabled(added)
        }
        if !wrapUp.questions.isEmpty {
          heading("Still open").padding(.top, 6)
          ForEach(Array(wrapUp.questions.enumerated()), id: \.offset) { _, question in item(question) }
        }
      }
      if !wrapUp.followUp.isEmpty {
        Card {
          heading("Follow-up")
          Text(wrapUp.followUp).font(.reading).lineSpacing(4).foregroundStyle(Color.foreground).textSelection(.enabled).direction(of: wrapUp.followUp)
          CopyButton(label: "Copy follow-up", text: wrapUp.followUp, kind: .secondary)
        }
      }
      if let talk {
        Card {
          heading("Talk time")
          TalkBars(talk: talk)
        }
      }
      if !wrapUp.wentWell.isEmpty {
        Card {
          heading("Went well")
          ForEach(Array(wrapUp.wentWell.enumerated()), id: \.offset) { _, text in item(text) }
        }
      }
      if !wrapUp.nextTime.isEmpty {
        heading("Next time")
        ForEach(Array(wrapUp.nextTime.enumerated()), id: \.offset) { _, move in MoveCard(move: move, open: open) }
      }
    }
  }

  private func heading(_ text: String) -> some View { Text(text).font(.labelMedium).foregroundStyle(Color.mutedForeground) }
  private func item(_ text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text("•").foregroundStyle(Color.mutedForeground)
      Text(text).foregroundStyle(Color.foreground).textSelection(.enabled)
    }
    .font(.reading).direction(of: text)
  }
}
