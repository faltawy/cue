import SwiftUI

/// `CueNative demo [worst] [summary|notes|transcript|review|settings [appearance|transcription|coach|tools]|capsule [open] [idle] [problem] [empty] [nudge] [subtitles]|offer|approval|tabs|blank] [--light|--dark] [--theme <name>] [--snapshot <png>] [-coachMode seamless]`: made-up meetings, for working on the UI.
@MainActor
enum Demo {
  nonisolated static let isOn = CommandLine.arguments.contains("demo")

  static var section: MeetingView.Section? {
    let words = CommandLine.arguments
    return words.contains("notes") ? .notes : words.contains("transcript") ? .transcript : words.contains("summary") ? .summary : nil
  }

  /// `--theme rose`
  static var theme: Theme? {
    let words = CommandLine.arguments
    return words.firstIndex(of: "--theme").flatMap { at in Theme.builtIn.first { words.count > at + 1 && $0.id == words[at + 1] } }
  }

  static func library() -> Library {
    let library = Library(root: FileManager.default.temporaryDirectory.appending(path: "cue-demo-\(UUID().uuidString)"))
    let said: [(Side, Int?, String)] = [
      (.them, 1, "السلام عليكم، كم سعر الباقة السنوية لو عندنا ٥٠ موظف؟"),
      (.me, nil, "وعليكم السلام، خليني أتأكد لك من السعر وأرجع لك."),
      (.them, 2, "طيب، ومتى نقدر نبدأ؟ لأن الـ contract الحالي ينتهي نهاية يناير."),
      (.me, nil, "Sure, let me check the January slots and send you two dates today."),
      (.them, 1, "وهل فيه خصم لو دفعنا السنة كاملة مقدماً؟"),
    ]
    for (days, title) in [
      (40, "Hiring sync"), (33, "مراجعة خطة الإطلاق"), (3, "Weekly planning"), (1, "Design review"), (0, "Annual plan with Noor Trading"),
    ] {
      let meeting = library.add(title: title, at: .now - Double(days) * 86_400 - 5_000)
      meeting.duration = 1_800 + Double(days) * 60
      meeting.names = ["them-1": "Khaled"]
      if days > 0 { meeting.names["them-2"] = ["Sara", "Omar", "نورة"][days % 3] }
      meeting.notes = "Ask about their current contract.\n\nالميزانية تقريباً ٢٠ ألف."
      meeting.transcript = Transcript(
        lines: said.enumerated().map { Line(side: $1.0, speaker: $1.1, start: Double($0) * 21 + 4, end: Double($0) * 21 + 20, text: $1.2) })
      meeting.summary = """
        # السعر والعقد
        - يسأل خالد عن سعر **الباقة السنوية** لخمسين موظفاً.
        - العقد الحالي ينتهي نهاية يناير، ويريدون البدء قبلها.

        # Start date
        - Two possible start dates in January, to be sent today.
          - Depends on the onboarding slots.
        - They asked for a discount if the year is paid up front.

        # Next Steps
        1. **You:** send the annual price for 50 people.
        2. **Khaled:** confirm the end date of the current contract.
        """
      meeting.chat = [
        Message(kind: .question, text: "Catch me up"),
        Message(
          kind: .answer,
          text: """
            They want the **yearly price for 50 people** and a start before the end of January.
            - Still open: is there a discount for paying up front?
            - You promised the price and two January dates today.

            ```move
            {"tag": "open_question", "headline": "Answer the discount question", "verb": "Say", "line": "نعم، خليني أأكد لك الخصم مع السعر اليوم.", "caveat": "No discount was agreed yet.", "speaker": "Khaled", "at": "1:28", "quote": "وهل فيه خصم لو دفعنا السنة كاملة مقدماً؟"}
            ```
            """, thought: Thought(seconds: 4), steps: steps, talk: Talk(meeting.transcript.lines, name: meeting.name)),
        Message(
          kind: .nudge, text: "",
          move: Move(
            tag: "vague_promise", headline: "Give the start date an owner", verb: .ask, line: "مين عندكم يعتمد تاريخ البداية؟",
            quote: "ومتى نقدر نبدأ؟", speaker: "Speaker 2", at: "0:46")),
      ]
      if CommandLine.arguments.contains("review") {
        meeting.chat = [
          Message(
            kind: .wrapUp, text: "", talk: Talk(meeting.transcript.lines, name: meeting.name),
            wrapUp: WrapUp(
              commitments: [
                .init(who: "You", what: "Send the annual price for 50 people", when: "today"),
                .init(who: "Khaled", what: "Confirm when the contract ends", when: nil),
              ],
              questions: ["Is there a discount for paying the year up front?"],
              followUp: "شكراً على وقتكم اليوم.\n\nبرسل لكم السعر السنوي لخمسين موظف وموعدين في يناير، وخالد يأكد لنا تاريخ نهاية العقد الحالي.",
              wentWell: ["You offered two concrete dates instead of a vague “soon”."],
              nextTime: [
                Move(
                  tag: "open_question", headline: "Answer the discount question first", verb: .say,
                  line: "الخصم وارد، وأأكد لك النسبة اليوم مع السعر.", quote: "وهل فيه خصم؟", speaker: "Khaled", at: "1:28")
              ]))
        ]
      }
    }
    return library
  }

  private static let steps = [
    Step(
      id: "1", title: "Searched your meetings for yearly price", state: .done, symbol: "magnifyingglass", input: "Query: yearly price",
      output: "Weekly planning, 28 Dec\nDesign review, 30 Dec"),
    Step(
      id: "2", title: "Searched the web for annual discount contract norms", state: .done, symbol: "globe",
      input: "Query: annual discount contract norms",
      output: "Most vendors give 10 to 20 percent for a year up front.",
      sources: [
        Source(title: "How annual discounts work", url: URL(string: "https://example.com/annual-discounts")!),
        Source(title: "Pricing a yearly plan", url: URL(string: "https://example.org/yearly-plan")!),
      ]),
    Step(id: "3", title: "Read price-list.pdf", state: .failed, symbol: "doc.text", output: "The file is damaged."),
  ]

  /// Opens the settings, or shows the small window in place of the main one.
  static func show(_ app: AppModel, in window: NSWindow) {
    let words = CommandLine.arguments
    app.tabs.current.section = section
    if words.contains("tabs") { app.library.meetings.dropFirst().forEach { app.tabs.open(.meeting($0), apart: true) } }
    if words.contains("blank") { app.tabs.open(.blank, apart: true) }
    if words.contains("settings") { app.openSettings(words.lazy.compactMap(SettingsView.Page.init).first ?? .general) }
    app.next = Event(title: "Design review", start: .now + 2_400, end: .now + 4_200, people: ["Sara", "Omar"])
    if words.contains("approval"), let meeting = app.tabs.meeting {
      Task {
        let details = words.contains("worst") ? WorstCase.details : "Start: 12 January, 10:00\nTitle: Kickoff with Noor Trading\nWith: Khaled"
        await app.coach(for: meeting).approve("Calendar: create event", details)
      }
    }
    guard words.contains("capsule") || words.contains("offer") else { return }
    app.capsuleOpen = words.contains("open")
    if words.contains("problem") { app.library.meetings.first?.problem = "Transcription stopped: the connection was lost. The recording goes on." }
    if words.contains("nudge") { app.freshNudge = app.library.meetings.first?.chat.last?.id }
    if words.contains("empty") { app.library.meetings.first?.transcript = Transcript() }
    guard words.contains("--snapshot") else { return }
    if words.contains("subtitles"), let meeting = app.library.meetings.first {
      window.contentView = NSHostingView(rootView: SubtitlesView(meeting: meeting, settings: app.settings, width: 1_040).background(Color.muted))
      return window.setContentSize(NSSize(width: 1_100, height: 200))
    }
    let place = FloatingPlace()
    let view = NSHostingView(
      rootView: FloatingView(app: app, mode: app.settings.coachMode, place: place, demo: capsule(app), demoCall: call).background(Color.muted)
        .ignoresSafeArea())
    view.sizingOptions = []
    window.minSize = .zero
    window.contentView = NSView()
    window.contentView?.addSubview(view)
    place.makeRoom = { [weak window] room in
      window?.setContentSize(room.insetBy(dx: -FloatingPlace.margin, dy: -FloatingPlace.margin).size)
      if let content = window?.contentView { view.frame = place.frame(in: content) }
    }
  }

  static var updates: Updates {
    CommandLine.arguments.contains("ready")
      ? Updates(state: .ready("0.2.0"), notes: "- Follow a call in two languages at once.\n- Summaries are written faster.") : Updates()
  }

  /// The small window without a recording.
  static var isIdle: Bool { CommandLine.arguments.contains("idle") }
  private static var call: String? { CommandLine.arguments.contains("offer") ? "com.apple.FaceTime" : nil }
  private static func capsule(_ app: AppModel) -> Meeting? { call == nil ? app.library.meetings.first : nil }

  /// The small window as it floats during a call.
  static func floating(_ app: AppModel) -> FloatingWindow? {
    guard CommandLine.arguments.contains("capsule") || call != nil else { return nil }
    return FloatingWindow(app: app, mode: app.settings.coachMode, demo: capsule(app), demoCall: call)
  }

  static func snapshot(of window: NSWindow) -> Bool {
    let words = CommandLine.arguments
    if words.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    if words.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
    guard let at = words.firstIndex(of: "--snapshot"), words.count > at + 1 else { return false }
    window.orderBack(nil)
    // As in the app, where typing starts nowhere.
    DispatchQueue.main.async { window.makeFirstResponder(nil) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
      // The system's own capture, because the glass is drawn outside the app.
      let capture = try? Process.run(
        URL(filePath: "/usr/sbin/screencapture"), arguments: ["-x", "-o", "-l", "\(window.windowNumber)", words[at + 1]])
      capture?.waitUntilExit()
      exit(0)
    }
    return true
  }
}
