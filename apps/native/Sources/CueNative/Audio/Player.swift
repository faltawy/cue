import AVFAudio
import Observation

/// Plays a meeting back; both sides' files play together.
@MainActor @Observable
final class Player {
  private(set) var meeting: Meeting?
  private(set) var playing = false
  private(set) var time: TimeInterval = 0
  private(set) var duration: TimeInterval = 0
  private var players: [AVAudioPlayer] = []
  private var ticking: Task<Void, Never>?

  func load(_ meeting: Meeting) {
    pause()
    self.meeting = meeting
    players = meeting.audio.compactMap { try? AVAudioPlayer(contentsOf: meeting.folder.appending(path: $0)) }
    (time, duration) = (0, players.map(\.duration).max() ?? 0)
  }

  func toggle() { playing ? pause() : play(from: time) }

  func play(from start: TimeInterval) {
    guard let device = players.first?.deviceCurrentTime else { return }
    seek(to: start)
    players.filter { time < $0.duration }.forEach { $0.play(atTime: device + 0.05) }
    playing = true
    ticking?.cancel()
    ticking = Task {
      while !Task.isCancelled, let longest = players.max(by: { $0.duration < $1.duration }) {
        try? await Task.sleep(for: .milliseconds(200))
        if Task.isCancelled { return }
        guard longest.isPlaying else {
          (playing, time) = (false, 0)
          return
        }
        time = longest.currentTime
      }
    }
  }

  func seek(to newTime: TimeInterval) {
    time = min(max(newTime, 0), duration)
    let resume = playing
    players.forEach {
      if !resume { $0.pause() }
      $0.currentTime = min(time, $0.duration)
      // One side can be over before the other.
      if resume, !$0.isPlaying, time < $0.duration { $0.play() }
    }
  }

  func pause() {
    ticking?.cancel()
    players.forEach { $0.pause() }
    playing = false
  }
}
