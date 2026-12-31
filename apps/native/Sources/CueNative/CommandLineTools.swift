import AVFAudio

/// The same pieces without the window, for checking them against a recording:
///   CueNative transcribe <audio file> [seconds]
///   CueNative rewrite <audio file>, all at once with TinyASR
///   CueNative ask <transcript file> <question>, watch <transcript file>, summarize <transcript file>
///   CueNative coach <question|review|listen> [tool server address], on a made-up meeting; an address ending in ?yes allows changes
///   CueNative import <folder>
/// `-speech deepgram`, `-assistant codex` and the other settings can follow any of them.
enum CommandLineTools {
  static func run(_ arguments: [String]) async {
    do {
      switch arguments.first {
      case "transcribe" where arguments.count > 1:
        try await transcribe(
          URL(filePath: arguments[1]), seconds: arguments.count > 2 ? Double(arguments[2]) : nil)
      case "rewrite" where arguments.count > 1: try await rewrite(URL(filePath: arguments[1]))
      case "ask" where arguments.count > 2: await ask(Prompts.coach, "\(try transcript(arguments[1]))\n\n\(arguments[2])")
      case "watch" where arguments.count > 1: await ask(Prompts.nudge, try transcript(arguments[1]))
      case "summarize" where arguments.count > 1: await ask(Prompts.summary, try transcript(arguments[1]))
      case "coach" where arguments.count > 1:
        await coach(arguments[1], tools: arguments.count > 2 && arguments[2].hasPrefix("http") ? arguments[2] : nil)
      case "import" where arguments.count > 1: try await importMeetings(into: URL(filePath: arguments[1]))
      default:
        print(
          "usage: CueNative transcribe <audio file> [seconds] | rewrite <audio file> | ask <transcript file> <question> | watch <transcript file> | summarize <transcript file> | coach <question> [tool server] | import <folder>"
        )
      }
    } catch {
      print("error: \(error.localizedDescription)")
    }
  }

  private static func transcript(_ path: String) throws -> String {
    "<transcript>\n\(try String(contentsOf: URL(filePath: path), encoding: .utf8))\n</transcript>"
  }

  private static func transcribe(_ url: URL, seconds: Double?) async throws {
    let environment = ProcessInfo.processInfo.environment
    let (provider, languages) = await MainActor.run { (Settings().speech, Settings().languages) }
    for language in languages { try await provider.local?.download(language) }
    let transcriber = provider.transcriber(
      SpeechSetup(key: environment["CUE_KEY"] ?? Keys.load(provider.rawValue), languages: languages), separateSpeakers: true,
      endpoint: environment["CUE_SPEECH_URL"].flatMap(URL.init))
    let file = try AVAudioFile(forReading: url)
    let resampler = Resampler()
    transcriber.start()
    let started = ContinuousClock.now
    let reader = Task {
      var firstWords: Duration?
      for await event in transcriber.events {
        firstWords = firstWords ?? started.duration(to: .now)
        switch event {
        case .final(let text, let speaker): print("\(speaker.map { "[\($0)] " } ?? "")\(text)")
        case .failed(let reason): print("failed: \(reason)")
        case .partial: break
        }
      }
      FileHandle.standardError.write(
        Data("first words after \(firstWords.map { "\($0)" } ?? "never"), done after \(started.duration(to: .now))\n".utf8))
    }
    let rate = file.processingFormat.sampleRate
    let end = min(file.length, seconds.map { AVAudioFramePosition($0 * rate) } ?? file.length)
    while file.framePosition < end, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(rate / 10)) {
      try file.read(into: buffer)
      if let out = resampler.convert(buffer) { transcriber.send(out.int16Data) }
      try await Task.sleep(until: started + .seconds(Double(file.framePosition) / rate))
    }
    await transcriber.finish()
    await reader.value
  }

  private static func rewrite(_ url: URL) async throws {
    let languages = await MainActor.run { Settings().languages }
    let started = ContinuousClock.now
    let transcript = try await Rewriter.transcript(of: [.them: url], languages: languages, terms: []) { _ in }
    transcript.lines.forEach { print("\($0.time) \($0.text)") }
    print("done after \(started.duration(to: .now))")
  }

  private static func ask(_ system: String, _ text: String) async {
    let assistant = await MainActor.run { Settings().makeAssistant(system) }
    let started = ContinuousClock.now
    var first: Duration?
    for await event in await assistant.ask(text, images: []) {
      switch event {
      case .text(let text):
        first = first ?? started.duration(to: .now)
        print(text, terminator: "")
      case .step(let step): print("[\(step.state.rawValue)] \(step.title)")
      case .thinking: break
      case .done: print("\n(first words after \(first.map { "\($0)" } ?? "never"), done after \(started.duration(to: .now)))")
      case .failed(let reason): print("failed: \(reason)")
      }
    }
    await assistant.stop()
  }

  /// The whole coach, with its tools, on a made-up meeting.
  @MainActor private static func coach(_ question: String, tools: String?) async {
    let name = "cue-command-line"
    guard let store = UserDefaults(suiteName: name) else { return }
    defer { store.removePersistentDomain(forName: name) }
    let settings = Settings(store: store)
    if let tools { settings.servers = [ToolServer(name: "test", url: tools)] }
    let app = AppModel(library: Demo.library(), settings: settings)
    guard let meeting = app.library.meetings.first else { return }
    meeting.chat = []
    let coach = app.coach(for: meeting)
    let answers = Task {
      while !Task.isCancelled {
        for approval in coach.approvals {
          print("asked: \(approval.title) (\(approval.detail))")
          coach.answer(approval, yes: tools?.hasSuffix("?yes") == true)
        }
        try? await Task.sleep(for: .milliseconds(100))
      }
    }
    defer { answers.cancel() }
    if question == "review" {
      await coach.review()
    } else if question == "listen", let line = meeting.transcript.lines.last {
      _ = await coach.heard(line)
    } else {
      await coach.ask(question)
    }
    for message in meeting.chat {
      if let thought = message.thought { print("thought for \(thought.seconds ?? -1) seconds") }
      message.steps?.forEach {
        print("[\($0.state.rawValue)] \($0.title), \($0.output?.count ?? 0) characters back, \($0.sources?.count ?? 0) sources")
      }
      print("\(message.kind.rawValue): \(message.text)\(message.move.map { " \($0)" } ?? "")\(message.wrapUp.map { " \($0)" } ?? "")")
    }
    print("title: \(meeting.title); voices: \(meeting.names); notes: \(meeting.notes.count) characters")
    coach.reset()
    try? await Task.sleep(for: .milliseconds(300))
  }

  /// Counts only: what is in the meetings stays out of the terminal.
  private static func importMeetings(into folder: URL) async throws {
    let library = await Library(root: folder)
    let count = try await library.importFromCue()
    await MainActor.run {
      let all = library.meetings
      print(
        "imported \(count); lines \(all.map(\.transcript.lines.count).reduce(0, +)); with summary \(all.count { !$0.summary.isEmpty }); with notes \(all.count { !$0.notes.isEmpty }); with audio \(all.count { !$0.audio.isEmpty }); named voices \(all.map(\.names.count).reduce(0, +)); untitled \(all.count { $0.title.isEmpty })"
      )
    }
  }
}
