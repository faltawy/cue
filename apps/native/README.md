# Cue for Mac, in Swift

Cue rebuilt in Swift: records a call, shows the live transcript, coaches privately during it, and keeps the notes and summary. No packages; only macOS frameworks, the TinyASR library, and the installed `claude` or `codex` when you choose one of them.

- `scripts/build-tinyasr` builds the TinyASR library from a fixed version of its source. Needed once, and needs Rust.
- `scripts/build-app` builds `build/Cue.app`, signed with the certificate named in `git config cue.signingIdentity` (or `CUE_SIGNING_IDENTITY`). Quit the app first.
- `scripts/package` packs the built app into the disk image and the zip of a release (`docs/RELEASING.md`).
- `swift run CueNative demo [worst] [summary|notes|transcript|review|settings [appearance|transcription|coach|tools]|capsule [open] [idle] [problem] [empty] [nudge] [subtitles]|offer|approval] [--light|--dark] [--theme <name>] [--snapshot <png>]` opens made-up meetings, for working on the UI. With `worst`, the longest, shortest and oddest ones (`WorstCase`). `-coachMode seamless` shows the seamless look.
- `swift run CueNative transcribe|ask|watch|summarize|coach|rewrite|import …` runs one part without the window. Settings can follow, like `-assistant codex -speech deepgram`; `CUE_KEY` and `CUE_SPEECH_URL` stand in for the saved key and the real service.
- `swift test`; `xcrun swift-format format -i -r Sources Tests`

How it works:

- `Audio/` records the microphone and everything the Mac plays as two streams, so "You" and the others are never mixed up. `Speech/` sends each to Soniox, Deepgram or ElevenLabs: one `SpeechService` per provider, one `Transcriber` that keeps the connection. `TinyTranscriber` and `MacTranscriber` do it on this Mac instead. Apple's hears one language per call; `TinyListener` checks which of the chosen ones is being spoken and hears a sentence again when it was another one. `Rewriter` does the same for a saved recording. TinyASR's models are downloaded from Hugging Face when chosen, and checked against the checksums in `TinySpeech`. `Dictation` uses the same ones for speaking to the coach.
- `EchoFilter` keeps the other side's voice, coming from the speakers, out of what is transcribed as "You". The saved recording stays as it was.
- `Assistant/` has one `Assistant` per kind of AI: `Claude` and `Codex` run your own signed-in command-line app and can use tools; `ChatAPI` is any service with OpenAI's chat API and can't. `Coach` is a meeting's chat, the watcher that decides whether to speak up, and the review after the call. The watcher may look things up but never change anything.
- `Toolbox` decides what a tool may do. Tools only read until the user allows changes for that server, and Gmail never sends. In the chat, Claude can ask for a change that isn't allowed, and the user answers on a card; Codex is only given the tools it may use. `CoachTools` serves the coach's own tools (search meetings, name a voice, add to notes, rename, remember, stop) on 127.0.0.1 with a token made at each launch.
- A question can carry skills (`Skill`: Claude Code's and Codex's own folders), past meetings, files and pictures (`Attachment`). The coach reads the default folder, or the one chosen for that meeting; outside it, only the folders of skills.
- `Updates` looks for a newer `native-v*` release on GitHub, and only installs one signed with the same certificate. A released app looks by itself, one built here only when asked in the settings.
- `Mac/` is the calendar, Spotlight, notifications, the menu bar and the window picker. All but the menu bar and the picker are off until turned on in the settings.
- The coach ends an answer with a fenced `move` block, which becomes the Say/Ask card, and sometimes a `next` block, which becomes the first chip. Plain text, so every AI can do it.
- `Meetings/` keeps each meeting as a folder in `~/Library/Application Support/Cue Native/Meetings`: `meeting.json`, `notes.md`, `summary.md`, `chat.json` and the audio. The folder keeps the name the app had at first, next to the first Cue's own. `CueImport` copies meetings from the first Cue and only reads its library.
- `UI/` follows the first Cue's design spec (`docs/design/cue.md`): same fonts and sizes. Every colour, corner and font is one of shadcn/ui's tokens (`Theme`): `Resources/Themes/*.css` are shadcn themes, and a theme copied from shadcn's site can be pasted in the settings. `Elements` are the parts of the coach's chat, after shadcn's AI Elements. `Menus` replaces the system's menus and pickers, and only connecting or editing a tool opens a dialog (`ToolDialog`). Movement is short and rare, and goes through `Motion`, which honours Reduce Motion.
- While recording, every window is hidden from screen sharing and screenshots; the small one always is. A switch in the settings turns that off. Keys and tokens are in the Keychain and reach `claude` and `codex` through the environment, never the command line.

On-device transcription, measured on 31 Dec 2026 on 90 seconds of two real calls, as the share of words that differ from the cloud's transcript: English 40% with TinyASR and 53% with Apple, Arabic 54% and 89%. English words inside Arabic come out in Arabic letters. The settings say the services are better.

The echo filter needs a few words at the start of a call to learn the room, and those can still show up under "You". Don't use macOS's voice processing instead: tried on 31 Dec 2026, it removes most of the echo but also turns the microphone down by about 30 dB for the call app, so the other side can hardly hear the user.
