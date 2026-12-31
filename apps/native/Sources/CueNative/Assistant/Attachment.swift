import AppKit
import PDFKit

/// Something the user adds to a question.
struct Attachment: Identifiable, Sendable {
  enum Content: Sendable {
    /// A PNG.
    case image(Data)
    /// What the AI is told, besides the question.
    case text(String)
  }
  /// About 40 pages.
  private static let longest = 120_000

  let id = UUID()
  let name: String
  let symbol: String
  let content: Content

  static func image(_ picture: NSImage) -> Attachment? {
    picture.pngForChat.map { Attachment(name: "Image", symbol: "photo", content: .image($0)) }
  }

  static func skill(_ skill: Skill) throws -> Attachment {
    let text = """
      <skill name="\(skill.name)" folder="\(skill.folder.path)">
      \(try skill.instructions)
      </skill>
      The user chose this skill for the question below. Follow it, also where it asks for another length or shape than usual. Its other files are in \
      its folder, if you can read files. You can't run commands or change files here: do the rest, and say what is left for the user.
      """
    return Attachment(name: skill.name, symbol: "wand.and.stars", content: .text(text))
  }

  @MainActor static func meeting(_ meeting: Meeting) -> Attachment {
    let title = meeting.title.isEmpty ? "Untitled" : meeting.title
    let parts = [
      meeting.summary.isEmpty ? nil : "Summary:\n\(meeting.summary)", meeting.notes.isEmpty ? nil : "Notes:\n\(meeting.notes)",
      meeting.transcript.lines.isEmpty ? nil : "Transcript:\n\(meeting.text(of: meeting.transcript.lines))",
    ]
    let text = shortened(parts.compactMap(\.self).joined(separator: "\n\n"))
    return Attachment(
      name: title, symbol: "calendar",
      content: .text(
        "<other_meeting title=\"\(title)\" date=\"\(meeting.date.formatted(date: .long, time: .shortened))\">\n\(text)\n</other_meeting>"))
  }

  static func file(_ url: URL) throws -> Attachment {
    if let picture = NSImage(contentsOf: url), url.pathExtension.lowercased() != "pdf", let image = image(picture) { return image }
    let name = url.lastPathComponent
    guard let text = url.pathExtension.lowercased() == "pdf" ? PDFDocument(url: url)?.string : try? String(contentsOf: url, encoding: .utf8),
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw CueError("\(name) has no text Cue can read. Images, PDFs and text files work.") }
    return Attachment(name: name, symbol: "doc.text", content: .text("<file name=\"\(name)\">\n\(shortened(text))\n</file>"))
  }

  private static func shortened(_ text: String) -> String {
    text.count > longest ? "\(text.prefix(longest))\n(The rest was left out: it is too long.)" : text
  }
}

extension [Attachment] {
  var images: [Data] { compactMap { if case .image(let data) = $0.content { data } else { nil } } }
  var texts: [String] { compactMap { if case .text(let text) = $0.content { text } else { nil } } }
}

extension NSImage {
  /// At most 1,568 pixels on the long side: models shrink anything bigger.
  fileprivate var pngForChat: Data? {
    guard let source = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let scale = min(1, 1_568 / Double(max(source.width, source.height)))
    let (width, height) = (Int(Double(source.width) * scale), Int(Double(source.height) * scale))
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.interpolationQuality = .high
    context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
  }
}
