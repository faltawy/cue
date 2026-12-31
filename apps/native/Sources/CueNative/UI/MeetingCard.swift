import SwiftUI

/// What a meeting was about, without opening it.
struct MeetingCard: View {
  let meeting: Meeting

  var body: some View {
    let gist = meeting.gist
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        Text(meeting.title.isEmpty ? "Untitled" : meeting.title).font(.strong).foregroundStyle(Color.foreground).lineLimit(3).direction(
          of: meeting.title)
        Text([when, meeting.length].compactMap(\.self).joined(separator: " · ")).font(.caption_).foregroundStyle(Color.mutedForeground)
          .monospacedDigit()
      }
      if !meeting.people.isEmpty {
        Label {
          Text(meeting.people.formatted(.list(type: .and))).lineLimit(2)
        } icon: {
          Image(systemName: "person.2").font(.system(size: 10))
        }
        .font(.label).foregroundStyle(Color.mutedForeground)
      }
      if gist.isEmpty {
        Text(meeting.isEmpty ? "Nothing in it yet." : "No summary yet.").font(.label).foregroundStyle(Color.mutedForeground)
      } else {
        VStack(alignment: .leading, spacing: 5) {
          ForEach(gist, id: \.self) { point in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
              Text("•").foregroundStyle(Color.mutedForeground)
              Text(point).foregroundStyle(Color.foreground).lineLimit(2)
            }
            .font(.label).direction(of: point)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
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
    let lines = (summary.isEmpty ? notes : summary).split(separator: "\n").filter { !$0.hasPrefix("#") }
    let points = lines.filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") }.map { $0.dropFirst(2) }
    return (points.isEmpty ? lines : points).prefix(3).map { line in
      (try? AttributedString(markdown: String(line))).map { String($0.characters) } ?? String(line)
    }
  }
}
