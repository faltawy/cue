import Foundation

/// One line the user could say next, and the moment that calls for it.
struct Move: Codable, Equatable, Sendable {
  enum Verb: String, Codable, Sendable {
    case say = "Say"
    case ask = "Ask"
  }
  var tag: String?
  let headline: String
  let verb: Verb
  let line: String
  var caveat: String?
  /// Where the fact in the line came from.
  var source: String?
  var quote: String?
  var speaker: String?
  /// When it was said, as in the transcript: 12:05.
  var at: String?

  var label: String { (tag ?? "suggestion").replacing("_", with: " ").capitalizedFirst }
}

/// The coach's review after a meeting.
struct WrapUp: Codable, Equatable, Sendable {
  struct Commitment: Codable, Equatable, Sendable {
    let who: String
    let what: String
    let when: String?
    var text: String { "\(["you", ""].contains(who.lowercased()) ? "" : "\(who): ")\(what)\(when.map { " (\($0))" } ?? "")" }
  }
  let commitments: [Commitment]
  let questions: [String]
  let followUp: String
  let wentWell: [String]
  let nextTime: [Move]
}

/// How much each person spoke.
struct Talk: Codable, Equatable, Sendable {
  struct Share: Codable, Equatable, Sendable {
    let name: String
    let seconds: TimeInterval
  }
  let shares: [Share]
  let longest: TimeInterval
  let questions: Int

  /// Nil when there is too little to judge. `last` limits it to the most recent seconds.
  init?(_ lines: [Line], last: TimeInterval = .infinity, name: (Line) -> String) {
    let from = (lines.last?.ending ?? 0) - last
    var (seconds, order): ([String: TimeInterval], [String]) = ([:], ["You"])
    var (longest, questions, since): (TimeInterval, Int, TimeInterval?) = (0, 0, nil)
    for line in lines where line.ending > from {
      let start = max(line.start, from)
      let who = line.side == .me ? "You" : name(line)
      if !order.contains(who) { order.append(who) }
      seconds[who, default: 0] += max(0, line.ending - start)
      if line.side == .me {
        since = since ?? start
        longest = max(longest, line.ending - since!)
        questions += line.text.count { "?؟".contains($0) }
      } else {
        since = nil
      }
    }
    guard seconds.values.reduce(0, +) >= 60 else { return nil }
    shares = order.map { Share(name: $0, seconds: seconds[$0] ?? 0) }
    (self.longest, self.questions) = (longest, questions)
  }

  var total: TimeInterval { shares.map(\.seconds).reduce(0, +) }
  func percent(_ share: Share) -> Int { Int((share.seconds / total * 100).rounded()) }
  var text: String {
    "Talk time: \(shares.map { "\($0.name) \(percent($0))%" }.joined(separator: ", ")); your longest stretch \(Line.time(longest)); questions you asked: \(questions)"
  }
}

/// What the user wants from a meeting; it changes what counts as helpful.
enum Intent: String, Codable, CaseIterable, Sendable {
  case general, listening, presenting, supporting, negotiating
  var name: String { rawValue.capitalizedFirst }
  /// Completes "I'm here to".
  var purpose: String {
    switch self {
    case .general: "Just talk"
    case .listening: "Listen"
    case .presenting: "Present"
    case .supporting: "Support someone"
    case .negotiating: "Negotiate"
    }
  }
  var guidance: String {
    switch self {
    case .general: "Follow the conversation and the user's apparent purpose; don't assume a sales, leadership or persuasion goal."
    case .listening: "Listening: help them understand and make room for others. Silence is often useful, and speaking little is not a problem."
    case .presenting: "Presenting: support a clear explanation and real audience questions. Long turns are expected."
    case .supporting: "Supporting: acknowledge the impact people state and ask what help is wanted. Don't rush to solutions."
    case .negotiating:
      "Negotiating: clarify needs, limits and options, and protect the user's stated boundaries without treating the other side as an opponent."
    }
  }
}

/// Models wrap JSON in prose or code fences.
func decodeJSON<T: Decodable>(_ type: T.Type, in reply: String) -> T? {
  guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end else { return nil }
  let decoder = JSONDecoder()
  decoder.keyDecodingStrategy = .convertFromSnakeCase
  return try? decoder.decode(type, from: Data(reply[start...end].utf8))
}

/// An answer as it is written: the words, then a line to say and a question to ask next, each in a block of its own.
/// A block that is still arriving stays hidden.
struct Answer {
  let text: String
  var move: Move?
  var next: String?

  /// For the clipboard.
  var plain: String { [text, move.map { "\($0.verb.rawValue): \($0.line)" } ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n") }

  init(_ written: String) {
    text = written.prefix(upTo: written.firstRange(of: #/```(move|next)/#)?.lowerBound ?? written.endIndex)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    for block in written.matches(of: #/```(move|next)\s(.+?)```/#.dotMatchesNewlines()) {
      if block.1 == "move" {
        move = decodeJSON(Move.self, in: String(block.2))
      } else {
        next = block.2.trimmingCharacters(in: .whitespacesAndNewlines)
      }
    }
  }
}

extension String {
  var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
