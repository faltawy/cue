import AVFAudio
import Foundation
import Testing

@testable import CueNative

/// Everything a service makes of its messages.
private func events(_ service: any SpeechService, _ messages: [String]) throws -> [SpeechEvent] {
  var service = service
  return try messages.flatMap { try service.read($0) }.compactMap { if case .speech(let event) = $0 { event } else { nil } }
}

@Test func wordsTurnFinalWithoutRepeatingAndAPauseEndsTheSentence() throws {
  let seen = try events(
    Soniox(key: "k", separateSpeakers: true, terms: [], expected: []),
    [
      #"{"tokens":[{"text":"كم ","is_final":false,"speaker":"1"},{"text":"السعر","is_final":false,"speaker":"1"}]}"#,
      #"{"tokens":[{"text":"كم ","is_final":true,"speaker":"1"},{"text":"السعر؟","is_final":false,"speaker":"1"}]}"#,
      #"{"tokens":[{"text":"السعر؟","is_final":true,"speaker":"1"},{"text":"<end>","is_final":true}]}"#,
    ])
  #expect(seen == [.partial("كم السعر", speaker: nil), .partial("كم السعر؟", speaker: 1), .final("كم السعر؟", speaker: 1)])
}

@Test func anotherPersonStartsANewSentence() throws {
  let seen = try events(
    Soniox(key: "k", separateSpeakers: true, terms: [], expected: []),
    [
      #"{"tokens":[{"text":"Hello","is_final":true,"speaker":1},{"text":" Hi","is_final":true,"speaker":2},{"text":"<end>","is_final":true}]}"#
    ])
  #expect(seen == [.final("Hello", speaker: 1), .final("Hi", speaker: 2)])
}

@Test func linesKeepTheOrderPeopleStartedTalkingIn() {
  var transcript = Transcript()
  transcript.apply(.partial("long", speaker: nil), from: .them, at: 0)
  transcript.apply(.partial("yes", speaker: nil), from: .me, at: 1)
  transcript.apply(.final("yes", speaker: nil), from: .me, at: 2)
  transcript.apply(.final("long answer", speaker: nil), from: .them, at: 3)
  #expect(transcript.lines.map(\.text) == ["long answer", "yes"])
  #expect(transcript.speaking.isEmpty)
}

@Test func directionFollowsTheFirstLetter() {
  #expect(isRightToLeft("«نور» with Noor"))
  #expect(!isRightToLeft("1. Ask: كم السعر؟"))
}

@Test func deepgramWordsKeepTheirSpeaker() throws {
  let seen = try events(
    Deepgram(key: "k", separateSpeakers: true, terms: [], expected: []),
    [
      #"{"type":"Metadata","channel":[0,1]}"#,
      #"{"type":"Results","is_final":false,"speech_final":false,"channel":{"alternatives":[{"transcript":"hello","words":[{"word":"hello","speaker":0}]}]}}"#,
      #"{"type":"Results","is_final":true,"speech_final":true,"channel":{"alternatives":[{"transcript":"Hello there. Hi.","words":[{"word":"hello","punctuated_word":"Hello","speaker":0},{"word":"there","punctuated_word":"there.","speaker":0},{"word":"hi","punctuated_word":"Hi.","speaker":1}]}]}}"#,
    ])
  #expect(seen.last == .final("Hi.", speaker: 2))
  #expect(seen.contains(.final("Hello there.", speaker: 1)))
}

@Test func elevenLabsKeepsWhatWasSaidWhenItDrops() throws {
  var service = ElevenLabs(key: "k", terms: [])
  _ = try service.read(#"{"message_type":"partial_transcript","text":"نبدأ يوم"}"#)
  #expect(service.flush() == [.final("نبدأ يوم", speaker: nil)])
  guard case .refused = try #require(try service.read(#"{"message_type":"auth_error","error":"Invalid key"}"#).first) else {
    Issue.record("a wrong key should not be retried")
    return
  }
}

@Test func tinyASRsWordsBecomeSentences() throws {
  let said = """
    [{"type":"partial","open":[{"text":"How"}],"tail":[{"text":"mush"}]},{"type":"commit","words":[{"text":"How"},{"text":"much?"}]},
    {"type":"commit","words":[{"text":"Fifty"}]},{"type":"eou","p":0.2},{"type":"commit","words":[{"text":"dollars"}]},{"type":"eou","p":0.9}]
    """
  var sentence = SentenceBuilder()
  let heard = try JSONDecoder().decode([TinyListener.Heard].self, from: Data(said.utf8))
  let events = heard.filter { !$0.tokens.isEmpty }.flatMap { sentence.take($0.tokens) }
  #expect(events.first == .partial("How mush", speaker: nil))
  #expect(
    events.filter { if case .final = $0 { true } else { false } } == [.final("How much?", speaker: nil), .final("Fifty dollars", speaker: nil)])
}

@Test func soundForThisMacKeepsItsSamples() throws {
  let samples: [Int16] = [0, 1, -1, .max, .min]
  let data = samples.withUnsafeBytes { Data($0) }
  let buffer = try #require(AVAudioPCMBuffer(int16Data: data))
  #expect(buffer.int16Data == data)
  #expect(AVAudioPCMBuffer(int16Data: Data()) == nil)
}

@Test func servicesAreToldOnlyTheLanguagesTheyKnow() throws {
  let spoken = ["ar", "ur", "xh"]  // Each service knows one of the last two.
  #expect(spoken.filter(SpeechProvider.soniox.hints.contains) == ["ar", "ur"])
  #expect(spoken.filter(SpeechProvider.deepgram.hints.contains) == ["ar", "xh"])

  let soniox = Soniox(key: "secret", separateSpeakers: true, terms: [], expected: ["ar", "ur"])
  let message = try #require(soniox.hello)
  let hello = try #require(try JSONSerialization.jsonObject(with: Data(message.utf8)) as? [String: Any])
  #expect(hello["language_hints"] as? [String] == ["ar", "ur"])
  let url = try #require(Deepgram(key: "k", separateSpeakers: true, terms: [], expected: ["ar", "xh"]).request.url)
  let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
  #expect(query.filter { $0.name == "language_hint" }.map(\.value) == ["ar", "xh"])
}

/// From 15 January 2027 it refuses a key that comes in the first message.
@Test func sonioxGetsItsKeyWithTheConnection() throws {
  let soniox = Soniox(key: "secret", separateSpeakers: true, terms: [], expected: [])
  #expect(soniox.request.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
  let hello = try #require(soniox.hello)
  #expect(hello.contains("pcm_s16le") && !hello.contains("secret"))
}
