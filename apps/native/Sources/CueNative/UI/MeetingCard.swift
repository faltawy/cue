import SwiftUI

/// What a meeting was about, without opening it.
struct MeetingCard: View {
  let meeting: Meeting
  let live: Bool

  var body: some View {
    let gist = meeting.gist
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text(meeting.title.isEmpty ? "Untitled" : meeting.title).font(.strong).foregroundStyle(Color.foreground).lineLimit(3).direction(
          of: meeting.title)
        Text([when, meeting.length].compactMap(\.self).joined(separator: " · ")).font(.caption_).foregroundStyle(Color.mutedForeground)
          .monospacedDigit()
      }
      if let people {
        Label {
          Text(people).lineLimit(3)
        } icon: {
          Image(systemName: "person.2").font(.system(size: 10))
        }
        .font(.label).foregroundStyle(Color.mutedForeground)
      }
      if let missing { Text(missing).font(.label).foregroundStyle(Color.mutedForeground) }
      if !gist.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(gist.indices, id: \.self) { index in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
              if gist.count > 1 { Text("•").foregroundStyle(Color.mutedForeground) }
              Text(gist[index]).foregroundStyle(Color.foreground).lineLimit(3)
            }
            .font(.label).direction(of: gist[index])
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// The first few. Someone who is only an address goes by what is before the @.
  private var people: String? {
    let names = meeting.people.map { $0.contains("@") ? String($0.prefix { $0 != "@" }) : $0 }
    let shown = names.count > 5 ? names.prefix(4) + ["\(names.count - 4) more"] : names[...]
    return names.isEmpty ? nil : shown.formatted(.list(type: .and))
  }

  private var missing: String? {
    if live { return "Recording now." }
    guard meeting.summary.isEmpty else { return nil }
    if meeting.summarizing { return "Writing the summary…" }
    return meeting.isEmpty ? (meeting.notes.isEmpty ? "Nothing in it yet." : nil) : "No summary yet."
  }

  private var when: String {
    let format = Date.FormatStyle.dateTime.weekday().day().month().hour().minute()
    return meeting.date.formatted(Calendar.current.isDate(meeting.date, equalTo: .now, toGranularity: .year) ? format : format.year())
  }
}

extension Meeting {
  /// "1h 3m", for one of a minute or more.
  var length: String? { duration < 60 ? nil : Duration.seconds(duration).formatted(.units(allowed: [.hours, .minutes], width: .narrow)) }

  /// The first points of the summary, or of the notes before there is one.
  var gist: [String] {
    let blocks = MarkdownBlock.parse(summary.isEmpty ? notes : summary)
    let points = blocks.filter { if case .item(let marker, depth: 1) = $0.kind { marker != .none } else { false } }
    return (points.isEmpty ? blocks.filter { $0.kind == .text } : points).prefix(3).map(\.plain)
  }
}
