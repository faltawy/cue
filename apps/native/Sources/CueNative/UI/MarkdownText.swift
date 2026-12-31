import SwiftUI

/// Markdown with Cue's type, each paragraph in its own direction. Foundation does the parsing.
struct MarkdownText: View {
  private let blocks: [MarkdownBlock]

  /// `keepsLines`: a single new line stays one, as in a chat.
  init(_ markdown: String, keepsLines: Bool = false) {
    blocks = MarkdownBlock.parse(keepsLines ? markdown.replacing("\n", with: "  \n") : markdown)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(blocks) { block in view(of: block).foregroundStyle(Color.foreground).textSelection(.enabled).padding(.top, space(above: block)) }
    }
  }

  private func space(above block: MarkdownBlock) -> Double {
    if block.id == 0 { return 0 }
    return switch block.kind {
    case .heading: 20
    case .item: 6
    case .code, .table, .rule: 14
    case .text, .quote: 10
    }
  }

  @ViewBuilder private func view(of block: MarkdownBlock) -> some View {
    switch block.kind {
    case .text: text(block)
    case .heading: Text(block.text).font(.title_).direction(of: block.plain)
    case .item(let marker, let depth):
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        sign(marker).foregroundStyle(Color.mutedForeground).frame(minWidth: numbersWidth(marker), alignment: .trailing)
        Text(block.text).lineSpacing(5)
      }
      .font(.reading).padding(.leading, Double(depth - 1) * 18).direction(of: block.plain)
    case .quote:
      text(block).foregroundStyle(Color.mutedForeground).padding(.leading, 12)
        .overlay(alignment: .leading) { Color.border.frame(width: 2) }.direction(of: block.plain)
    case .code:
      Text(block.text).font(.system(size: 12, design: .monospaced)).lineSpacing(3).direction(of: "")
        .padding(10).background(Color.muted, in: .rect(cornerRadius: Radius.md))
    case .rule: Color.border.frame(height: 1)
    case .table(let rows): Table(rows: rows)
    }
  }

  private func text(_ block: MarkdownBlock) -> some View { Text(block.text).font(.reading).lineSpacing(5).direction(of: block.plain) }

  /// The same for the whole list, so its text stays in line from 9 to 10.
  private func numbersWidth(_ marker: MarkdownBlock.Marker) -> Double {
    guard case .number = marker else { return 14 }
    return blocks.contains { if case .item(.number(let number), _) = $0.kind { number > 9 } else { false } } ? 22 : 14
  }

  private func sign(_ marker: MarkdownBlock.Marker) -> some View {
    switch marker {
    case .bullet: Text("•")
    case .number(let number): Text("\(number).").monospacedDigit()
    case .box(let checked): Text(Image(systemName: checked ? "checkmark.square" : "square")).font(.system(size: 12))
    case .none: Text("")
    }
  }

  private struct Table: View {
    let rows: [[AttributedString]]

    var body: some View {
      Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 0) {
        ForEach(rows.indices, id: \.self) { row in
          GridRow {
            ForEach(rows[row].indices, id: \.self) { column in
              Text(rows[row][column]).font(row == 0 ? .labelMedium : .label).foregroundStyle(row == 0 ? Color.mutedForeground : .foreground)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 7)
            }
          }
          if row < rows.count - 1 { Color.border.frame(height: 1) }
        }
      }
      .direction(of: rows.first.map { $0.map { String($0.characters) }.joined() } ?? "")
    }
  }
}

struct MarkdownBlock: Identifiable {
  enum Marker: Equatable {
    case bullet
    case number(Int)
    case box(checked: Bool)
    /// Another paragraph of the same item.
    case none
  }
  enum Kind: Equatable {
    case text, heading, quote, code, rule
    case item(Marker, depth: Int)
    case table([[AttributedString]])
  }

  let id: Int
  var kind: Kind
  var text: AttributedString

  var plain: String { String(text.characters) }

  static func parse(_ markdown: String) -> [MarkdownBlock] {
    guard let parsed = try? AttributedString(markdown: markdown, options: .init(interpretedSyntax: .full)) else {
      return [MarkdownBlock(id: 0, kind: .text, text: AttributedString(markdown))]
    }
    var blocks: [MarkdownBlock] = []
    var (last, lastItem, table): (PresentationIntent?, Int?, Int?)
    for run in parsed.runs {
      let intent = run.presentationIntent
      var piece = AttributedString(parsed[run.range])
      if run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true { piece.font = Font(Typeface.font(14, .semibold)) }
      if run.link != nil { piece.underlineStyle = .single }
      if let cell = Cell(intent) {
        if table != cell.table { blocks.append(MarkdownBlock(id: blocks.count, kind: .table([]), text: "")) }
        table = cell.table
        blocks[blocks.count - 1].add(piece, to: cell)
      } else if intent == last, !blocks.isEmpty {
        blocks[blocks.count - 1].text += piece
      } else {
        let (kind, item) = kind(of: intent, after: lastItem)
        lastItem = item
        blocks.append(MarkdownBlock(id: blocks.count, kind: kind, text: piece))
      }
      last = intent
    }
    return blocks.map(\.finished)
  }

  private struct Cell {
    var (table, row, column, columns) = (0, 0, 0, 0)

    init?(_ intent: PresentationIntent?) {
      var found = false
      for part in intent?.components ?? [] {
        switch part.kind {
        case .table(let all): (table, columns, found) = (part.identity, all.count, true)
        case .tableRow(let index): row = index
        case .tableCell(let index): column = index
        default: break
        }
      }
      if !found { return nil }
    }
  }

  private mutating func add(_ piece: AttributedString, to cell: Cell) {
    guard case .table(var rows) = kind else { return }
    // Empty cells and rows aren't mentioned.
    while rows.count <= cell.row { rows.append(Array(repeating: "", count: cell.columns)) }
    if rows[cell.row].indices.contains(cell.column) { rows[cell.row][cell.column] += piece }
    kind = .table(rows)
  }

  private static func kind(of intent: PresentationIntent?, after last: Int?) -> (Kind, item: Int?) {
    var (kind, depth, ordered): (Kind, Int, Bool) = (.text, 0, false)
    var item: (id: Int, ordinal: Int)?
    for part in intent?.components ?? [] {
      switch part.kind {
      case .header: kind = .heading
      case .codeBlock: kind = .code
      case .thematicBreak: kind = .rule
      case .blockQuote: kind = .quote
      case .orderedList, .unorderedList:
        if depth == 0, case .orderedList = part.kind { ordered = true }
        depth += 1
      case .listItem(let ordinal): item = item ?? (part.identity, ordinal)
      default: break
      }
    }
    guard kind == .text, let item else { return (kind, item?.id) }
    return (.item(item.id == last ? .none : ordered ? .number(item.ordinal) : .bullet, depth: depth), item.id)
  }

  /// With its checkbox and the addresses in it. The parser knows neither.
  private var finished: MarkdownBlock {
    var block = self
    if case .item(.bullet, let depth) = kind, let box = plain.prefixMatch(of: #/\[([ xX])\] /#) {
      block.kind = .item(.box(checked: box.1 != " "), depth: depth)
      block.text.removeSubrange(block.text.startIndex..<block.text.index(block.text.startIndex, offsetByCharacters: 4))
    }
    // The parser leaves the line break before the closing fence.
    if kind == .code, plain.last?.isNewline == true { block.text.characters.removeLast() }
    guard kind != .code, plain.contains("://"), let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
      return block
    }
    let plain = block.plain
    for match in detector.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
      guard let url = match.url, url.scheme?.hasPrefix("http") == true, let range = Range(match.range, in: block.text) else { continue }
      block.text[range].link = url
      block.text[range].underlineStyle = .single
    }
    return block
  }
}
