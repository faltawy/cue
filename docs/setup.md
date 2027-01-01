# Setup

Cue needs two things before your first call: something that writes down what is said, and an AI for the summary and the coach. Both are in the settings. Open them with ⌘, or the gear above the list of meetings.

If macOS won't open Cue at all, see [Cue won't open the first time](troubleshooting.md#cue-wont-open-the-first-time).

## Choose how to transcribe

In **Settings → Transcription**, pick one. You can switch whenever you like; each keeps its own key.

| Provider | Needs | Good to know |
| -------- | ----- | ------------ |
| Soniox | A key | Tells the people on the other side apart |
| Deepgram | A key | Tells the people on the other side apart |
| ElevenLabs | A key | Shows everyone on the other side as one voice |
| TinyASR | A download | Free, works offline on your Mac. Gets fewer words right than the services above, and shows the other side as one voice |
| Apple | A download | Free, part of macOS. Fine for clear English, one language at a time. Shows the other side as one voice |

With a service, paste its key in the field under it. It saves by itself.

With TinyASR or Apple, add the language you speak in calls and click **Download**.

### Calls in more than one language

The services hear by themselves which language is spoken. For Soniox and Deepgram, add what people speak in your calls under **Languages**: they get more of it right, and still write down the others. TinyASR hears only the languages you added. With Apple you choose one.

### Names and words

Under **Names and words**, add the people, companies and products that should be spelled right. People invited to the meeting are added by themselves when Cue uses your calendar.

## Choose the AI

In **Settings → Coach**, choose the **Agent**. It writes the summaries and answers as the coach.

| Agent | Needs | Can use [files and tools](coach.md#give-it-files-and-tools) |
| ----- | ----- | --------------------------------- |
| Claude | Claude Code on your Mac, signed in | Yes |
| Codex | Codex on your Mac, signed in | Yes, except folders and the tools on a Claude account |
| OpenAI, Gemini, OpenRouter | A key | No |
| Other | The address of a server that speaks OpenAI's API, such as Ollama or LM Studio on your Mac | No |

- **Claude and Codex** use the sign-in you already have. If you aren't signed in, click **Sign in…** and finish in your browser. Cue doesn't install them for you.
- **With a key or a server**, also choose a **Model**: type its name, or click **List models** and pick one.
- **Claude** starts on Sonnet, **Codex** on its own default.

## Allow what macOS asks

macOS asks the first time Cue needs something.

| Permission | What for | When it asks |
| ---------- | -------- | ------------ |
| Microphone | Your side of the call | Your first recording or dictated question |
| System audio | The other side: the sound your Mac plays | Your first recording |
| Calendars | Names and people of your meetings | When you turn on **Use your calendar** |
| Notifications | Saying that a summary is ready | When you turn on **Tell me when a summary is ready** |

To change your mind later, go to **System Settings → Privacy & Security**, or **Notifications**. The sound of the Mac is under **Screen & System Audio Recording**.

## Use your calendar

Turn on **Use your calendar** in **Settings → General**. Cue then names recordings after your meetings, tells the coach who is invited, and shows what is next above your meetings and in the menu bar.

It reads the calendars of your Mac, so a Google or Exchange calendar has to be added in **System Settings → Internet Accounts** first. All-day events, and meetings you declined, are left out.

## Coming from the earlier Cue

The first time you open this Cue, it copies your meetings from version 0.17 or earlier: notes, summaries, transcripts and sound. It also takes over how you had set up the coach. To copy meetings that were added later, go to **Settings → General** and click **Import**.

- The earlier Cue keeps everything it had. Nothing in it is changed.
- Locked notes are not copied.
- Keys and passwords are not copied. Paste them again.
- Folders, tags, contacts, templates, and dictation into other apps are not in this Cue.

The guides of the earlier Cue are [still here](https://github.com/faltawy/cue/tree/v0.17.0/docs).
