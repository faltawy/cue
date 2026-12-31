import SwiftUI

/// What is being said, along the bottom of the screen: two rows at most, like in a film.
struct SubtitlesView: View {
  let meeting: Meeting
  let settings: Settings
  let width: CGFloat
  /// The last line as it was when it had been there long enough.
  @State private var past: Line?

  var body: some View {
    let lines = Subtitles.lines(of: meeting.transcript, withMine: settings.subtitlesMe, after: past)
    let rows = Subtitles.rows(of: lines, name: meeting.name, size: settings.subtitleSize.points, width: width)
    SubtitleRows(rows: rows, style: settings.subtitles, size: settings.subtitleSize.points)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
      .task(id: lines.last) {
        guard let last = lines.last, (try? await Task.sleep(for: .seconds(6))) != nil else { return }
        past = last
      }
  }
}

/// How they look over a call.
struct SubtitleSample: View {
  let settings: Settings
  private static let line = Line(side: .them, speaker: 1, start: 0, text: "Can we start in January?")

  var body: some View {
    let size = settings.subtitleSize.points
    let rows = Subtitles.rows(of: [Self.line], name: { _ in "Sara" }, size: size, width: 600)
    SubtitleRows(rows: rows, style: settings.subtitles, size: size).frame(maxWidth: .infinity).frame(height: 110)
      .background(
        LinearGradient(colors: [Color(white: 0.62), Color(white: 0.44)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: Radius.xl))
  }
}

struct SubtitleRows: View {
  let rows: [Subtitles.Row]
  let style: SubtitleStyle
  let size: CGFloat

  var body: some View {
    VStack(spacing: size * 0.1) {
      ForEach(rows) { row in
        text(of: row).font(Font(Typeface.font(size, .medium))).lineLimit(1).fixedSize()
          // Arabic marks reach further up and down than its line does.
          .padding(.horizontal, size * 0.42).frame(height: size * 1.75)
          .background(Color(red: 0.05, green: 0.045, blue: 0.04).opacity(style == .band ? 0.74 : 0), in: .rect(cornerRadius: size * 0.24))
          .shadow(color: .black.opacity(style == .shadow ? 1 : 0), radius: 1.5)
          .shadow(color: .black.opacity(style == .shadow ? 0.8 : 0), radius: 5, y: 1)
          .transition(.opacity)
      }
    }
    // The voices' colours for the dark, whatever the app looks like.
    .environment(\.colorScheme, .dark).motion(.enter, value: rows.map(\.id))
  }

  private func text(of row: Subtitles.Row) -> Text {
    // Reads the way its whole line does, also when this part starts in the other script.
    let direction = Text(verbatim: row.rightToLeft ? "\u{200F}" : "\u{200E}")
    let words = Text(verbatim: row.text).foregroundStyle(.white.opacity(row.newest ? 1 : 0.72))
    guard let name = row.name else { return Text("\(direction)\(words)") }
    let color: Color = row.line.side == .me ? .white : .voice(row.line.speaker ?? 1)
    return Text("\(direction)\(Text(verbatim: name).foregroundStyle(color)) \(words)")
  }
}

enum Subtitles {
  struct Row: Identifiable, Equatable {
    let line: Line
    /// Which row of the line it is.
    let number: Int
    /// Who says it, where the line starts.
    let name: String?
    let text: String
    let newest: Bool
    let rightToLeft: Bool
    var id: String { "\(line.id) \(number)" }
  }

  /// The last two lines, without the ones that had been there long enough.
  static func lines(of transcript: Transcript, withMine: Bool, after past: Line?) -> [Line] {
    let lines = transcript.all.filter { withMine || $0.side == .them }
    guard let past, let index = lines.lastIndex(where: { $0.id == past.id }) else { return lines.suffix(2) }
    return lines[(lines[index].text == past.text ? index + 1 : index)...].suffix(2)
  }

  /// The last two rows. A row that is full stays as it is while the next one is being said.
  @MainActor
  static func rows(of lines: [Line], name: (Line) -> String, size: CGFloat, width: CGFloat) -> [Row] {
    let font = Typeface.font(size, .medium)
    return Array(
      lines.flatMap { line in
        let start = String(name(line).prefix(24)) + " "
        let said = line.text.replacing(#/\s+/#, with: " ")
        return split(start + said, font: font, width: width).enumerated().map { number, text in
          let hasName = number == 0 && text.hasPrefix(start)
          return Row(
            line: line, number: number, name: hasName ? String(start.dropLast()) : nil, text: hasName ? String(text.dropFirst(start.count)) : text,
            newest: line.id == lines.last?.id, rightToLeft: isRightToLeft(said))
        }
      }.suffix(2))
  }

  private static func split(_ text: String, font: NSFont, width: CGFloat) -> [String] {
    let typesetter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
    let whole = text as NSString
    var rows: [String] = []
    var start = 0
    while start < whole.length {
      let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, width))
      rows.append(whole.substring(with: NSRange(location: start, length: count)).trimmingCharacters(in: .whitespaces))
      start += count
    }
    return rows
  }
}

/// Over everything at the bottom of the screen. Clicks go through it.
@MainActor
final class SubtitlesWindow {
  private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
  private let settings: Settings
  private var meeting: Meeting?
  private var screen = NSRect.zero
  var hides = true { didSet { panel.sharingType = hides ? .none : .readOnly } }

  init(settings: Settings) {
    self.settings = settings
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
  }

  /// Nil takes them away.
  func show(_ meeting: Meeting?, on screen: NSRect) {
    guard meeting !== self.meeting || screen != self.screen else { return }
    (self.meeting, self.screen) = (meeting, screen)
    guard let meeting else { return panel.orderOut(nil) }
    let width = min(screen.width * 0.72, 1_100)
    let view = NSHostingView(rootView: SubtitlesView(meeting: meeting, settings: settings, width: width - 60))
    view.sizingOptions = []
    panel.contentView = view
    panel.setFrame(NSRect(x: screen.midX - width / 2, y: screen.minY + screen.height * 0.05, width: width, height: 170), display: true)
    panel.orderFrontRegardless()
  }
}
