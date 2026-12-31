import SwiftUI

/// `CueNative demo [summary|notes|transcript|review|settings [transcription|coach|tools]|capsule [open]|offer|approval] [--light|--dark] [--snapshot <png>]`: made-up meetings, for working on the UI.
@MainActor
enum Demo {
  static var tab: MeetingView.Tab? {
    let words = CommandLine.arguments
    return words.contains("notes") ? .notes : words.contains("transcript") ? .transcript : words.contains("summary") ? .summary : nil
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
            """, steps: [Step(id: "1", title: "Searched meetings", state: .done)], talk: Talk(meeting.transcript.lines, name: meeting.name)),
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

  /// Opens the settings, or shows the small window in place of the main one.
  static func show(_ app: AppModel, in window: NSWindow) {
    let words = CommandLine.arguments
    if words.contains("settings") { app.settingsPage = words.lazy.compactMap(SettingsView.Page.init).first ?? .general }
    app.next = Event(title: "Design review", start: .now + 2_400, end: .now + 4_200, people: ["Sara", "Omar"])
    if words.contains("approval"), let meeting = app.library.selected {
      Task {
        await app.coach(for: meeting).approve("Calendar: create event", "Start: 12 January, 10:00\nTitle: Kickoff with Noor Trading\nWith: Khaled")
      }
    }
    guard words.contains("capsule") || words.contains("offer") else { return }
    app.capsuleOpen = words.contains("open")
    let offers = words.contains("offer")
    let capsule = CapsuleView(app: app, demo: offers ? nil : app.library.meetings.first, demoCall: offers ? "com.apple.FaceTime" : nil)
    let view = NSHostingView(rootView: capsule.padding(20).background(Color.muted))
    window.minSize = .zero
    window.contentView = view
    window.setContentSize(view.fittingSize)
  }

  static func snapshot(of window: NSWindow) -> Bool {
    let words = CommandLine.arguments
    if words.contains("--light") { NSApp.appearance = NSAppearance(named: .aqua) }
    if words.contains("--dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
    guard let at = words.firstIndex(of: "--snapshot"), words.count > at + 1 else { return false }
    window.orderBack(nil)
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
