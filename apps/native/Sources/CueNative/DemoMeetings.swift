import AVFAudio
import Foundation

/// Made-up people, companies and talks, for the demo, the command line and the pictures in the README.
extension Demo {
  static func library() -> Library {
    let library = Library(root: folder.appending(path: "Meetings"))
    func add(_ title: String, daysAgo: Double, at hour: Int, minutes: Double, _ fill: (Meeting) -> Void) {
      let day = Calendar.current.startOfDay(for: .now - daysAgo * 86_400)
      // Early in the morning, today's meetings would still be to come.
      let meeting = library.add(title: title, at: min(day + Double(hour) * 3_600, .now - 3_600))
      meeting.duration = minutes * 60
      fill(meeting)
      meeting.save()
    }

    add("Hiring: product designer", daysAgo: 41, at: 15, minutes: 46) {
      $0.names = ["them-1": "Lina"]
      $0.summary =
        "# Portfolio\n- Lina led the redesign of a booking app.\n- Strong on research, newer to design systems.\n\n# Next Steps\n- **You:** send the take-home by Monday."
    }
    add("مراجعة خطة الإطلاق", daysAgo: 34, at: 11, minutes: 38) { arabic($0) }
    add("Quarterly numbers", daysAgo: 20, at: 10, minutes: 52) {
      $0.names = ["them-1": "Omar"]
      $0.summary =
        "# Revenue\n- Up 14% on the last quarter, mostly from yearly plans.\n- Two renewals moved to January.\n\n# Next Steps\n- **Omar:** share the forecast."
    }
    add("Onboarding with Atlas Coffee", daysAgo: 6, at: 13, minutes: 41) {
      $0.names = ["them-1": "Maya"]
      $0.summary =
        "# Setup\n- Three shops go live first, the rest in February.\n- Maya wants training in the evening, after closing.\n\n# Next Steps\n- **You:** book two training sessions."
    }
    add("Weekly planning", daysAgo: 3, at: 9, minutes: 27) {
      $0.names = ["them-1": "Sara", "them-2": "Omar"]
      $0.summary =
        "# This week\n- The website launch moves to Thursday.\n- Yearly plans: 15% off when the year is paid up front.\n\n# Next Steps\n- **Sara:** final copy by Tuesday."
    }
    add("Website launch", daysAgo: 1, at: 16, minutes: 33) {
      $0.names = ["them-1": "Sara", "them-2": "Maya"]
      $0.summary =
        "# Launch\n- Goes live on Thursday at 10:00.\n- Maya checks the pages on a phone the day before.\n\n# Next Steps\n- **You:** approve the home page."
    }
    add("Design review", daysAgo: 1, at: 11, minutes: 24) {
      $0.names = ["them-1": "Omar"]
      $0.summary =
        "# Checkout\n- One page instead of three.\n- The price stays in view the whole way.\n\n# Next Steps\n- **Omar:** a prototype on Friday."
    }
    add("Annual plan with Noor Trading", daysAgo: 0, at: 10, minutes: 2.6) { first($0) }
    know(["Khaled", "Sara", "Omar", "Maya"])
    return library
  }

  /// Their voices were learned in earlier calls.
  static func know(_ people: [String]) {
    let samples = people.map { Voices.Sample(name: $0, meeting: "", voice: "", print: VoicePrint([])) }
    try? JSONEncoder().encode(samples).write(to: folder.appending(path: "voices.json"))
  }

  private static func first(_ meeting: Meeting) {
    meeting.names = ["them-1": "Khaled", "them-2": "Sara"]
    meeting.goal = "Agree on the yearly plan this month"
    meeting.notes = """
      They compare us with what they have now. Price matters less than the move.

      - 50 people, maybe 80 by the summer
      - Budget: about 20,000 a year
      - Ask who signs
      """
    guard !isCall else { return }
    meeting.transcript = Transcript(lines: lines(call))
    meeting.summary = """
      # Where they are
      - Noor Trading has **50 people** on the plan and expects about 80 by the summer.
      - Their current contract ends on **31 January**, and they want to move before that.
      - Moving the old records worries them more than the price.

      # Price
      - 15% off when the year is paid up front.
      - New people during the year are added at the same rate.

      # Start
      - Two dates on the table: 12 or 19 January.
        - Moving the records takes about a week.

      # Next Steps
      1. **You:** send the offer and both dates today.
      2. **Khaled:** confirm who signs.
      3. **Sara:** export the old records for a trial run.
      """
    let talk = Talk(meeting.transcript.lines, name: meeting.name)
    meeting.chat = [
      Message(kind: .question, text: "Catch me up"),
      Message(
        kind: .answer,
        text: """
          They want the **yearly plan for 50 people**, moved over before 31 January.
          - Still open: what happens when they grow to 80.
          - You promised the offer and two dates today.

          ```move
          {"tag": "open_question", "headline": "Answer the growth question", "verb": "Say", "line": "New people join at the same rate, so growing to 80 won't change your price per person.", "source": "Weekly planning", "speaker": "Khaled", "at": "1:22", "quote": "What if we grow to eighty people?"}
          ```
          ```next
          Draft the offer
          ```
          """, thought: Thought(seconds: 3), steps: steps, talk: talk),
    ]
    if CommandLine.arguments.contains("review") {
      meeting.chat = [Message(kind: .wrapUp, text: "", talk: talk, wrapUp: wrapUp)]
    }
    if let sound = try? silence(150, at: meeting.folder.appending(path: "me.m4a")) { meeting.audio = [sound] }
  }

  private static func arabic(_ meeting: Meeting) {
    meeting.names = ["them-1": "نورة", "them-2": "خالد"]
    meeting.notes = "الإطلاق يوم الخميس.\n\nAsk Khaled about the API limits."
    meeting.transcript = Transcript(
      lines: lines([
        (.them, 1, "السلام عليكم، خلونا نراجع خطة الإطلاق قبل الخميس."), (.me, nil, "وعليكم السلام، الصفحات جاهزة، باقي الـ checkout."),
        (.them, 2, "متى تكون جاهزة؟ لأن الـ contract الحالي ينتهي نهاية يناير."),
        (.me, nil, "Sure, let me check the January slots and send you two dates today."), (.them, 1, "ممتاز، وهل نحتاج تدريب للفريق؟"),
      ]))
    meeting.summary = """
      # الإطلاق
      - الموعد يوم **الخميس** الساعة العاشرة.
      - صفحة الـ checkout هي آخر ما تبقى.

      # الخطوات القادمة
      1. **أنت:** إرسال موعدين في يناير اليوم.
      2. **نورة:** تجهيز تدريب الفريق.
      """
    meeting.chat = [
      Message(kind: .question, text: "وش وعدتهم؟"),
      Message(
        kind: .answer,
        text: """
          وعدتهم بموعدين في يناير، اليوم.

          ```move
          {"tag": "vague_promise", "headline": "Give the start date an owner", "verb": "Ask", "line": "مين عندكم يعتمد تاريخ البداية؟", "speaker": "خالد", "at": "0:20", "quote": "متى تكون جاهزة؟"}
          ```
          """),
    ]
  }

  /// What is said in the made-up call.
  nonisolated static let call: [(side: Side, speaker: Int?, text: String)] = [
    (.them, 1, "Thanks for making the time. We have fifty people today, and our contract ends on the thirty-first of January."),
    (.me, nil, "Good to know. So you'd want to be up and running before that?"),
    (.them, 1, "Exactly. We can't have a week where nobody can work."),
    (.them, 2, "For me the big question is the old records. Six years of them."),
    (.me, nil, "We move them for you. It takes about a week, and you keep working while it runs."),
    (.them, 2, "Could we try it first with a part of the data?"),
    (.me, nil, "Yes. Send me an export, and we'll do a trial run before you sign anything."),
    (.them, 1, "And the price? What if we grow to eighty people?"),
    (.me, nil, "I'll send you the offer today, with two start dates in January."),
    (.them, 1, "Great. I'll find out who signs on our side."),
  ]

  nonisolated static let wrapUp = WrapUp(
    commitments: [
      .init(who: "You", what: "Send the offer and two start dates", when: "today"),
      .init(who: "Khaled", what: "Find out who signs", when: nil),
      .init(who: "Sara", what: "Export the old records for a trial run", when: nil),
    ],
    questions: ["What does it cost when they grow to eighty people?"],
    followUp:
      "Thanks for your time today.\n\nI'll send the offer with two start dates, 12 and 19 January. Khaled finds out who signs, and Sara exports the old records so we can do a trial run first.",
    wentWell: ["You offered a trial run as soon as Sara worried about the old records."],
    nextTime: [
      Move(
        tag: "open_question", headline: "Answer the growth question first", verb: .say,
        line: "New people join at the same rate, so growing to eighty won't change your price per person.",
        quote: "What if we grow to eighty people?",
        speaker: "Khaled", at: "1:22")
    ])

  nonisolated static let nudge = Move(
    tag: "open_question", headline: "Answer the growth question", verb: .say,
    line: "New people join at the same rate, so growing to eighty won't change your price per person.", source: "Weekly planning",
    quote: "What if we grow to eighty people?", speaker: "Khaled")

  static let steps = [
    Step(
      id: "1", title: "Searched your meetings for yearly plan", state: .done, symbol: "magnifyingglass", input: "Query: yearly plan",
      output: "Weekly planning\nQuarterly numbers"),
    Step(
      id: "2", title: "Searched the web for moving old records", state: .done, symbol: "globe", input: "Query: moving old records",
      output: "Most moves are tried with a part of the data first.",
      sources: [
        Source(title: "How to move old records", url: URL(string: "https://example.com/moving-records")!),
        Source(title: "A checklist for the first week", url: URL(string: "https://example.org/first-week")!),
      ]),
  ]

  nonisolated static let connectors = ["Gmail", "Google Calendar", "Google Drive", "Linear", "Notion"].map {
    Connector(id: $0, name: $0, url: "https://example.com/\($0.lowercased().replacing(" ", with: "-"))")
  }

  /// Somebody's home folder, as far as Cue looks at it.
  nonisolated static let home: URL = {
    let home = folder.appending(path: "Home")
    for (name, about) in [
      ("offer", "Writes an offer from what was agreed in a meeting."), ("follow-up", "Writes the message after a meeting, in your own tone."),
      ("research", "Finds out who a company is before you talk to them."), ("weekly-report", "Sums up the meetings of a week."),
    ] {
      let skill = home.appending(path: ".claude/skills/\(name)")
      try? FileManager.default.createDirectory(at: skill, withIntermediateDirectories: true)
      try? Data("---\nname: \(name)\ndescription: \(about)\n---\n\(about)\n".utf8).write(to: skill.appending(path: "SKILL.md"))
    }
    return home
  }()

  /// Each line begins a little after the one before it ends.
  private static func lines(_ said: [(side: Side, speaker: Int?, text: String)]) -> [Line] {
    var at: TimeInterval = 3
    return said.map { side, speaker, text in
      let line = Line(side: side, speaker: speaker, start: at, end: at + Double(text.split(separator: " ").count) * 0.7, text: text)
      at = (line.end ?? at) + 1.5
      return line
    }
  }

  private static func silence(_ seconds: Double, at url: URL) throws -> String {
    let recording = try Recording(at: url) { seconds }
    if let quiet = AVAudioPCMBuffer(pcmFormat: Speech16k.format, frameCapacity: 1_600) {
      quiet.frameLength = 1_600
      try recording.write(quiet)
    }
    recording.close()
    return url.lastPathComponent
  }
}
