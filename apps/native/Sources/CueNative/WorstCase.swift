import Foundation

/// `CueNative demo worst …`: the longest, shortest and oddest things real meetings hold, to see what breaks.
@MainActor
enum WorstCase {
  private static let people = [
    "Aleksandra Wiśniewska-Kowalczyk", "bartholomew.fitzgerald@northwind-industries-holdings.example.com", "Jo", "عبدالرحمن بن عبدالعزيز القحطاني",
    "Nguyễn Thị Phương Thảo", "Christopher Montgomery III", "Sam", "Ada", "🦊 Mika", "Omar", "Priya", "Lars-Erik Söderström-Lindqvist",
  ]
  private static let arabic =
    "الفريق يحتاج إلى نقل جميع المحادثات القديمة من النظام السابق قبل نهاية الشهر، مع الحفاظ على سجل العملاء والوسوم والملاحظات الداخلية، ثم مراجعة الصلاحيات لكل فرع على حدة قبل الإطلاق."
  private static let english =
    "The team needs every past session moved from the old system before the end of the month, with the customer history, tags and internal notes intact, and then a review of each branch's permissions before anyone goes live with it."
  private static let link =
    "https://docs.northwind-industries.example.com/onboarding/2026/12/annual-plan-migration-checklist?version=final-v12&branch=riyadh"

  /// What the coach asks to send.
  static let details = "To: \(people.joined(separator: ", "))\nLink: \(link)\nBody: \(english)\n\(arabic)\n\(english)"

  static func library() -> Library {
    let library = Library(root: FileManager.default.temporaryDirectory.appending(path: "cue-worst-\(UUID().uuidString)"))
    func add(_ title: String, daysAgo: Double, minutes: Double, _ fill: (Meeting) -> Void = { _ in }) {
      let meeting = library.add(title: title, at: .now - daysAgo * 86_400 - 600)
      meeting.duration = minutes * 60
      fill(meeting)
    }
    add("Old one with a table", daysAgo: 420, minutes: 754) {
      $0.summary = "| Plan | Seats | Price |\n|---|---|---|\n| Basic | 10 | 1,200 USD |\n| Growth | 1,284 | 12,400 USD |"
    }
    add("Only notes", daysAgo: 60, minutes: 0) { $0.notes = "- [ ] Send **the plan**\n- [x] Call `billing`\n\(link)" }
    add("Not summarized", daysAgo: 9, minutes: 1) { $0.transcript = Transcript(lines: [Line(side: .me, start: 0, text: "Ok")]) }
    add("", daysAgo: 4, minutes: 0)
    add("Q", daysAgo: 3, minutes: 60) { $0.summary = "It was short." }
    add("اجتماع مراجعة خطة نقل البيانات والصلاحيات مع فريق العمليات في جميع الفروع قبل الإطلاق النهائي", daysAgo: 2, minutes: 61) {
      $0.summary = "# الملخص\n- \(arabic)\n- **الصلاحيات:** \(arabic)\n- تم"
      $0.event = Event(title: "", start: .now, end: .now, people: [people[3]])
    }
    add("Northwind Industries Holdings <> Contoso: bi-daily pilot standup and migration review (rescheduled again)", daysAgo: 0, minutes: 187) {
      full($0)
    }
    return library
  }

  private static func full(_ meeting: Meeting) {
    meeting.event = Event(title: "", start: .now, end: .now, people: people)
    meeting.names = ["them-1": people[0], "them-2": people[1], "them-3": people[2]]
    meeting.goal = "Get them to agree to the yearly plan with 1,284 seats before the contract they have now ends"
    meeting.notes = "\(english)\n\n\(arabic)\n\n\(link)"
    let said: [(Side, Int?, String)] = [
      (.them, 1, english + " " + english), (.me, nil, "Ok"), (.them, 2, arabic + " " + arabic), (.them, 3, link),
      (.me, nil, "السعر 12,400 USD في السنة، ok?"),
      (.them, 4, "🦊"),
    ]
    meeting.transcript = Transcript(
      lines: said.enumerated().map { Line(side: $1.0, speaker: $1.1, start: Double($0) * 1_900, end: Double($0) * 1_900 + 60, text: $1.2) })
    meeting.summary = """
      # Where the migration stands
      \(english)
      - **Migration:** \(english)
      - \(arabic)
        - See \(link)
          - A third level, with `inline code` and a [link](https://example.com).
      - [ ] Not done yet

      | Plan | Seats | Price per year |
      |---|---|---|
      | Basic | 10 | 1,200 USD |
      | النمو | 1,284 | 12,400 USD |

      > "We can't wait until March."

      ```
      curl -X POST https://api.example.com/v1/sessions --header "Content-Type: application/json" --data '{"seats":1284}'
      ```

      ---

      ## Next Steps
      \((1...12).map { "\($0). **\(people[$0 % people.count]):** send the plan." }.joined(separator: "\n"))
      """
    let sources = (1...9).map {
      Source(title: "\($0). \(english.prefix($0 * 20))", url: URL(string: "https://docs.northwind-industries-\($0).example.com/a/b/c")!)
    }
    var steps = [
      Step(
        id: "1", title: "Searched the web for \(english.prefix(60))…", state: .done, symbol: "globe", input: "Query: \(english)",
        output: english + english + english, sources: sources),
      Step(
        id: "2", title: "Looked into the contract", state: .done, symbol: "person.crop.circle.badge.questionmark", input: "Prompt: \(english)",
        output: link),
      Step(
        id: "3", title: "Read a_very_long_file_name_for_the_migration_plan_final_v12.pdf", state: .failed, symbol: "doc.text",
        output: "The file is damaged."),
    ]
    steps.append(Step(id: "4", title: "Read contract.pdf", state: .done, symbol: "doc.text", parent: "2"))
    let move = Move(
      tag: "open_question", headline: "أجب عن سؤال الخصم قبل أن ينتقل الحديث إلى موضوع آخر", verb: .say, line: arabic,
      caveat: "No discount was agreed yet.", quote: english,
      speaker: people[1], at: "1:03:20")
    if CommandLine.arguments.contains("review") {
      meeting.chat = [
        Message(
          kind: .wrapUp, text: "", talk: Talk(meeting.transcript.lines, name: meeting.name),
          wrapUp: WrapUp(
            commitments: [
              .init(who: people[1], what: english, when: "before the end of January"), .init(who: "You", what: arabic, when: nil),
              .init(who: "", what: link, when: nil),
            ],
            questions: [arabic, "When?"], followUp: "\(english)\n\n\(link)\n\n\(arabic)", wentWell: [arabic], nextTime: [move]))
      ]
      return
    }
    meeting.chat = [
      Message(kind: .question, text: "?"),
      Message(kind: .answer, text: "No."),
      Message(
        kind: .question, text: arabic, images: 1, attached: ["annual-plan-migration-checklist-final-v12.pdf", "Weekly planning", "release-notes"]),
      Message(
        kind: .answer, text: meeting.summary, thought: Thought(text: "**Checking the contract**\n\n\(english)", seconds: 134), steps: steps,
        talk: Talk(meeting.transcript.lines, name: meeting.name)),
      Message(kind: .change, text: "Added to the notes: \(english)"),
      Message(kind: .nudge, text: "", move: move),
      Message(kind: .question, text: link),
      Message(kind: .error, text: "Claude stopped: \(english)", retry: "?"),
    ]
  }
}
