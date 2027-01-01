# Troubleshooting

If your problem isn't here, [report it](#report-a-problem).

## Cue won't open the first time

macOS says it can't check Cue for malicious software. That is because Cue is signed with its own certificate and not with one from Apple, so Apple hasn't checked it.

If you trust the copy you downloaded from the [releases of this repository](https://github.com/faltawy/cue/releases/latest):

1. Drag **Cue** into **Applications** and try to open it.
2. Close the warning, and open **System Settings → Privacy & Security**.
3. Scroll to **Security** and click **Open Anyway** next to the message about Cue.
4. Confirm with your password or Touch ID.

You only do this once per copy. The button is there for about an hour after you tried to open Cue. On a Mac that your work manages, it may not be allowed.

If macOS says that Cue contains malware or will damage your Mac, don't open it, and [report it](#report-a-problem).

## Record opens the settings instead

Transcription isn't set up. Download a language, or add the key of the service you chose. See [Choose how to transcribe](setup.md#choose-how-to-transcribe).

## The other side isn't heard

After 15 seconds without any sound from your Mac, Cue says **No sound from the other side yet**. If someone is talking:

1. Open **System Settings → Privacy & Security → Screen & System Audio Recording** and allow Cue.
2. Stop, and record again.

## I'm not heard

Allow Cue in **System Settings → Privacy & Security → Microphone**. Cue uses the microphone chosen in **System Settings → Sound → Input**.

## The transcript stopped

The meeting says why, and the sound is still being recorded.

- **The key wasn't accepted.** Check it in **Settings → Transcription**.
- **The connection was lost.** Cue tries five times. After that, stop and record again to go on with the transcript.

After the call, [write the transcript again](recording.md#write-the-transcript-again) to fill what is missing.

## The transcript is in the wrong language, or full of mistakes

- Check the languages in **Settings → Transcription**. The services get more words right, above all in a call with several languages.
- Add names under **Names and words**.
- [Write the transcript again](recording.md#write-the-transcript-again) for a call you already had.

## There is no summary

Open **Summary** and click **Write summary**. If that fails, the meeting says why: most often the AI isn't signed in, or has no key or model. See [Choose the AI](setup.md#choose-the-ai).

## Claude or Codex "isn't installed on this Mac"

Install it, sign in, and come back to **Settings → Coach**. Cue looks for it in `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `~/.bun/bin` and `~/.volta/bin`. If yours is somewhere else, put a link to it in one of these.

## The coach never speaks up

- **Speak up during calls** has to be on in **Settings → Coach**.
- If the coach's header says **Quiet**, click it.
- In Seamless mode its suggestions don't appear over the call. They are in the chat, in Cue.
- It only speaks up when it has something useful, so a quiet call is normal.

## A tool doesn't work

**Settings → Tools** says what is wrong under its name. Click **Fix…** to give it a new token, or **Try again** if it was off.

## Cue is missing from my screenshot

That is on purpose while it records, and always for the coach's window. Turn off **Hide Cue while recording** in **Settings → General**.

## macOS asks for my password

Cue keeps its keys in your Keychain, and macOS may ask before a new version can read them. Enter the password of your Mac and choose **Always Allow**.

## Report a problem

[Open an issue](https://github.com/faltawy/cue/issues) with:

- The version of Cue, from **Settings → Updates**, and of macOS
- What you did, what you expected, and what happened
- What Cue said about it, word for word or as a picture
- What Cue wrote in the Mac's log. Run this in Terminal within an hour and copy what it prints:

  ```sh
  /usr/bin/log show --last 1h --predicate 'subsystem == "com.faltawy.cue-native"'
  ```

  It has what failed and when, and nothing from your meetings.

Anyone can read an issue. Take out names and anything else private first, from pictures too.
