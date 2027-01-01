# Privacy and your data

Your meetings are files on your Mac. There is no Cue account and no Cue server, and Cue doesn't collect how you use it. Something leaves your Mac only for a service you chose, or for one of the downloads below.

## What leaves your Mac

| What | Where it goes | When |
| ---- | ------------- | ---- |
| The sound of a call, and the names and words to expect | The transcription service you chose | While you record. Not with TinyASR or Apple |
| A question you dictate | The same service | While you speak it |
| Transcript, notes, the meeting's title, its calendar entry, your instructions and what the coach remembers | The AI you chose | For the summary, the review, your questions, and when the coach looks for something to suggest |
| What you add to a question: files, images, past meetings | The AI you chose | When you send it |
| What the coach reads in your folder, past meetings and tools | The AI you chose | When an answer or a suggestion needs it |
| Searches and pages it opens | The web | When **The web** is on and it needs something |
| What it asks your tools | The tools you turned on | When it uses them |
| A check for a new version, and its download | GitHub | 30 seconds after Cue opens and then every 6 hours. You can turn it off |
| The download of a transcription language | Hugging Face for TinyASR, Apple for Apple | When you click **Download**. Cue may also fetch a missing part of TinyASR when it opens |
| The download of what recognises voices | Hugging Face | When you turn on **Recognise voices** |

Claude Code and Codex are apps of their own. What they and the services keep is up to their makers and your account there.

### Keep everything on your Mac

Choose **TinyASR** or **Apple** in **Settings → Transcription**, and in **Settings → Coach** choose **Other** with a server that runs on your Mac, such as Ollama. Calls, summaries and the coach then work without the internet.

## Where it is

| Place | What is in it |
| ----- | ------------- |
| `~/Library/Application Support/Cue Native/Meetings` | Your meetings, one folder each. See [The files](meetings.md#the-files) |
| `~/Library/Application Support/Cue Native/Speech` | The languages of TinyASR, and what recognises voices |
| `~/Library/Application Support/Cue Native/voices.json` | The voices Cue knows, if you turned that on |
| `~/Library/Preferences/com.faltawy.cue-native.plist` | Your settings, with your instructions and what the coach remembers |
| Your Keychain, as `com.faltawy.cue-native` | Keys, tokens and passwords |

The meetings are not encrypted by Cue. FileVault, in **System Settings → Privacy & Security**, encrypts your whole Mac.

The coach reads the folder you gave it and never writes to it. It can't open files there whose names start with `.env`.

## Voices

**Recognise voices** is off until you turn it on. Then Cue keeps a list of numbers for each person you name, which says how their voice sounds. It is made on your Mac, never leaves it, and isn't given to the AI or the transcription service. Nobody can play it back as speech, but it can identify a person, so treat it like the recordings.

- To forget one person, click the **×** beside their name in **Settings → Transcription**.
- To forget everyone, turn the setting off.
- Deleting a meeting doesn't forget the voices in it.

## Delete it

To delete one meeting with its sound, move it to the Trash and empty the Trash.

To delete everything:

1. If **Find meetings in Spotlight** is on in **Settings → General**, turn it off, so that Spotlight forgets them too. Then quit Cue with ⌘Q.
2. In Finder, choose **Go → Go to Folder…**, paste `~/Library/Application Support`, and move **Cue Native** to the Trash. In `~/Library/Caches`, do the same with **com.faltawy.cue-native**.
3. Open Terminal and run `defaults delete com.faltawy.cue-native` for the settings, and `tccutil reset All com.faltawy.cue-native` for the permissions.
4. Open **Keychain Access**, search for `com.faltawy.cue-native`, and delete what it finds.
5. Move **Cue** from Applications to the Trash.
