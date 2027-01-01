# Cue

<img src="apps/desktop/public/assets/app-icons/stable-light.png" alt="Cue app icon" width="96" />

Cue is a meeting notepad for your Mac with a live coach. It records your calls without a bot joining them, writes down what is said as it is said, sums it up when you stop, and tells you what to say when it matters.

Your meetings are files on your Mac. There is no Cue account and no Cue server.

![A video call with Cue's coach open at the top of the screen, answering "What did they just ask?", and what is said along the bottom like subtitles](docs/screenshots/seamless.jpg)

## See Cue in action

Every person, company and word in these pictures is made up.

**During the call.** The transcript writes itself, and the coach answers from it and from your past meetings. Look something up in another tab and come back with one click.

![A call being recorded: the transcript on the left, the coach's answer on the right, and three other meetings open in tabs](docs/screenshots/call.png)

**In front of the call.** Keep the coach in a small window that stays on top, or in a bar at the top of the screen with subtitles, as in the first picture. Neither shows up when you share your screen.

![The coach's small window over a video call, suggesting an answer to a question that was just asked](docs/screenshots/small-window.jpg)

**After the call.** A summary with next steps, and how it went.

![The summary of a meeting beside the coach's review of it](docs/screenshots/meeting.png)

<details>
<summary>Themes and icons</summary>

Light, dark, or whatever your Mac does, in a theme and with an icon you like.

![The appearance settings with Cue's icons and themes](docs/screenshots/themes-and-icons.png)

</details>

## What you need

- A Mac with Apple silicon (M1 or later) and macOS 26 Tahoe or later
- For the summaries and the coach, one of: Claude Code or Codex, installed and signed in, or a key for another AI service
- For the transcript, one of: a free model that runs on your Mac, or a key for a transcription service

## Install

1. Open the [releases](https://github.com/faltawy/cue/releases), and download `Cue_<version>_aarch64.dmg` from the newest one. The release GitHub calls "Latest" is the earlier Cue, 0.17.
2. Open it and drag **Cue** into **Applications**.
3. Open **Cue**. macOS says it can't check it, because Cue is signed with its own certificate and not one from Apple. If you trust this repository, open **System Settings → Privacy & Security**, scroll to **Security**, and click **Open Anyway**.

Newer versions then install from inside Cue, under **Settings → Updates**.

## Your first call

1. In **Settings → Transcription**, download a model or paste a key. In **Settings → Coach**, choose the AI.
2. Press **Record** (⌘R) when the call begins. macOS asks once for the microphone and for the sound of the Mac.
3. Ask the coach anything, or wait until it speaks up. ⇧⌘K brings it over whatever you are doing.
4. Press ⌘R again when the call ends. The summary is there a moment later.

## Get help

Found a problem? [Open an issue](https://github.com/faltawy/cue/issues). [Troubleshooting](docs/troubleshooting.md#report-a-problem) lists what to include.

## Development

### Cue for Mac

`apps/native` is the app, in Swift. Its [README](apps/native/README.md) has how it works and how to build it. To look around with made-up meetings, without a key or a microphone:

```sh
cd apps/native
scripts/build-tinyasr     # once, needs Rust
swift run CueNative demo
```

### The earlier Cue

Version 0.17 and before. Its guides:

| Guide | What's in it |
| ----- | ------------ |
| [Setup](docs/setup.md) | Permissions, AI providers, transcription, calendar, notifications, menu bar |
| [Recording meetings](docs/recording.md) | Start and stop, transcript, speakers, summary, upload, export, what happens if something goes wrong |
| [The coach](docs/coach.md) | Asking, Catch me up, nudges, wrap-up, what the coach can and can't do |
| [Notes, folders and tags](docs/notes.md) | Finding notes, writing, folders, tags, locking, deleting, calendar |
| [Contacts](docs/people.md) | People, organizations and meeting participants |
| [Templates](docs/templates.md) | How summaries are laid out |
| [Dictation and dictionary](docs/dictation.md) | Speak into any app; teach Cue your words |
| [Keyboard shortcuts](docs/shortcuts.md) | Every shortcut in one place |
| [Settings reference](docs/settings.md) | Every setting, page by page |
| [Privacy and your data](docs/privacy.md) | What leaves your Mac, where your data lives, how to delete it |
| [Updates](docs/updates.md) | How updates arrive and what's new |
| [Troubleshooting](docs/troubleshooting.md) | Fixes for common problems, logs, reporting a bug |

Where it lives:

- `apps/desktop`: the Tauri 2 app (React, TypeScript, Vite) and its Rust host in `apps/desktop/src-tauri`.
- `apps/coach`: the coach, a Bun sidecar compiled into the app bundle. `plugins/coach` starts and talks to it.
- `crates/*`, `plugins/*`: Rust crates and Tauri plugins the app links.
- `packages/*`: shared TypeScript packages (UI, editor, database adapters).

Requirements: macOS 15+, Xcode with the Metal toolchain, Node 22, pnpm (version in `package.json#packageManager`), Bun, Rust (version in `rust-toolchain.toml`) and [process-compose](https://github.com/F1bonacc1/process-compose).

```sh
pnpm install
(cd apps/coach && bun install && bun run build:sidecar)   # builds the coach sidecar
pnpm dev                                                   # builds shared UI, then runs the app with the dev feature
```

A signed local bundle:

```sh
cd apps/desktop
APPLE_SIGNING_IDENTITY="<your codesign identity>" pnpm exec tauri build --debug --bundles app --features dev
```

Checks:

```sh
pnpm -F @anlg/ui build && pnpm -F @anlg/desktop typecheck && pnpm -F @anlg/desktop test
(cd apps/coach && bun run typecheck && bun test)
cargo check -p desktop --features dev
cargo test -p tauri-plugin-coach
```

## Licence

Cue is based on [Anarlog](https://github.com/fastrepl/anarlog) by Fastrepl, Inc., under the [MIT License](LICENSE). See [LICENSING.md](LICENSING.md).
