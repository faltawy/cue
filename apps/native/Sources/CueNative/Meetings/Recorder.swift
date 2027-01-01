import AVFAudio
import Observation

/// Where a recording's sound comes from, what writes it down, and what knows a voice. The demo and the tests have their own.
struct Hearing {
  var microphone: () -> any SoundSource = { Microphone() }
  var system: () -> any SoundSource = { SystemAudio() }
  var transcriber: (SpeechProvider, SpeechSetup, Side) -> any Transcribing = { $0.transcriber($1, separateSpeakers: $2 == .them) }
  var voice: Voices.Reader = VoicePrint.read
}

/// Records one meeting at a time: both sides' audio, transcribed as it goes.
@MainActor @Observable
final class Recorder {
  enum State { case idle, starting, live, stopping }

  private(set) var state = State.idle
  private(set) var meeting: Meeting?
  private(set) var startedAt: Date?
  /// The other side has been digital silence since the start: nobody is playing sound, or macOS refused.
  private(set) var themSilent = false
  var onLine: ((Line) -> Void)?

  private let hearing: Hearing
  private var microphone: (any SoundSource)?
  private var system: (any SoundSource)?
  private var recordings: [Recording] = []
  private var transcribers: [any Transcribing] = []
  private var readers: [Task<Void, Never>] = []
  private var ending: Task<Void, Never>?

  init(hearing: Hearing = Hearing()) { self.hearing = hearing }

  func start(_ meeting: Meeting, with provider: SpeechProvider, _ setup: SpeechSetup) async throws {
    guard state == .idle else { return }
    (state, self.meeting, themSilent) = (.starting, meeting, false)
    meeting.problem = nil
    do {
      let now = Date.now
      meeting.date = now
      let mine = try open(.me, for: meeting, since: now, with: provider, setup)
      let theirs = try open(.them, for: meeting, since: now, with: provider, setup)
      let microphone = hearing.microphone()
      self.microphone = microphone
      let echo = EchoFilter()
      try await microphone.start { buffer, time in mine(buffer, echo.clean(buffer, at: time)) }
      // Stopped while macOS was still asking about the microphone.
      guard self.microphone === microphone else { return microphone.stop() }
      let system = hearing.system()
      self.system = system
      let heard = Heard()
      try await system.start { buffer, time in
        if !buffer.isSilent { heard.mark() }
        echo.hear(buffer, at: time)
        theirs(buffer, buffer.int16Data)
      }
      startedAt = now
      state = .live
      Task {
        try? await Task.sleep(for: .seconds(15))
        while state == .live, startedAt == now, !heard.value {
          themSilent = true
          try? await Task.sleep(for: .seconds(1))
        }
        themSilent = false
      }
    } catch {
      await stop()
      throw error
    }
  }

  /// Returns once the last words are in, also when it was already stopping.
  func stop() async {
    if ending == nil, state != .idle { ending = Task { await finish() } }
    await ending?.value
  }

  private func finish() async {
    state = .stopping
    let length = startedAt.map { Date.now.timeIntervalSince($0) }
    microphone?.stop()
    system?.stop()
    (microphone, system) = (nil, nil)
    recordings.forEach { $0.close() }
    recordings = []
    await withTaskGroup { group in
      for transcriber in transcribers { group.addTask { await transcriber.finish() } }
    }
    for reader in readers { await reader.value }
    (transcribers, readers) = ([], [])
    if let length {
      _ = await meeting?.finishAudio()
      meeting?.duration = length
    } else {
      // It never began, so the note can be recorded into again.
      meeting?.forgetAudio()
    }
    meeting?.save()
    (meeting, startedAt, themSilent, ending) = (nil, nil, false, nil)
    state = .idle
  }

  /// Starts one side's transcription and recording, and returns where its audio goes: what is kept, and what is
  /// written down.
  private func open(_ side: Side, for meeting: Meeting, since start: Date, with provider: SpeechProvider, _ setup: SpeechSetup) throws
    -> @Sendable (_ kept: AVAudioPCMBuffer, _ written: Data) -> Void
  {
    let transcriber = hearing.transcriber(provider, setup, side)
    let file = "\(side.rawValue).m4a"
    let recording = try Recording(at: meeting.folder.appending(path: file)) { Date.now.timeIntervalSince(start) }
    meeting.audio.append(file)
    recordings.append(recording)
    transcribers.append(transcriber)
    transcriber.start()
    readers.append(
      Task {
        for await event in transcriber.events {
          if case .failed(let reason) = event { meeting.problem = reason }
          if let line = meeting.transcript.apply(event, from: side, at: Date.now.timeIntervalSince(start)) { onLine?(line) }
        }
      })
    return { kept, written in
      do { try recording.write(kept) } catch { Log.error("the sound couldn't be saved", error) }
      transcriber.send(written)
    }
  }
}

/// Set from the audio thread, read by the UI.
private final class Heard: @unchecked Sendable {
  private let lock = NSLock()
  private var heard = false
  var value: Bool { lock.withLock { heard } }
  func mark() { lock.withLock { heard = true } }
}
