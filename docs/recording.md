# Recording calls

Cue records your microphone and the sound your Mac plays, so it works with any call app and no bot joins. When you stop, it writes the summary and the coach reviews the call.

Tell the people on the call that you are recording. Cue doesn't tell them for you.

## Start

Any of these works:

- Press **Record** (⌘R) in Cue.
- Choose **Record** in the menu bar.
- Click **Record** in the small window that asks **On a call?** It comes when a call app starts using the microphone: Zoom, Teams, Slack, FaceTime, WhatsApp, Discord, Telegram, Webex, or a browser. Turn it off with **Offer to record calls** in **Settings → General**.

Cue records into the meeting you have open if nothing has been recorded in it yet. Otherwise it starts a new one.

## Stop

Press ⌘R again, click the stop button, or choose **Stop Recording** in the menu bar. The coach can stop it too, if you ask.

When the call app lets go of the microphone, Cue asks **Call over?** It goes on recording until you click **Stop**.

Quitting Cue during a call also stops and saves the recording, but no summary is written. Open the meeting later and click **Write summary**.

## During the call

![A call being recorded: the transcript on the left, the coach's answer on the right, and three other meetings open in tabs](screenshots/call.png)

- **The transcript** writes itself as people speak. You are "You"; the others are "Speaker 1", "Speaker 2" and so on, or "Them" when your provider can't tell them apart.
- **Notes** is for your own. The summary covers whatever you write there.
- **The coach** is beside it, and on top of other apps when Cue isn't in front. See [The coach](coach.md).
- **Other meetings** open in tabs. The call keeps the first one, and ⌘1 takes you back to it.

Cue doesn't show up in the screen you share or in screenshots while it records. To take a screenshot of it, turn off **Hide Cue while recording** in **Settings → General**.

## After the call

![The summary of a meeting beside the coach's review of it](screenshots/meeting.png)

The **Summary** has the main points and the next steps, in the language of the call. Click **Edit** to change it. In the **⋯** menu you can copy it, share it, or write it again. Writing it again replaces what is there; **Undo** stays below your meetings for 10 seconds.

To change how summaries are written, say so under **Your instructions** in **Settings → Coach**.

### Say who is who

Click a name in the transcript and type the right one, or pick it from the list. Every line of that voice gets the name.

### Let Cue suggest who it is

Turn on **Recognise voices** in **Settings → Transcription**. When someone you named before is in another call, the transcript says so, for example **Speaker 2 sounds like Sara**. Click **Use this name**, or the **×** if it's someone else. Cue never fills in a name by itself.

- It learns from the calls in which you named someone, also the ones from before you turned it on.
- It needs a few sentences from a person, and asks during the call or after it.
- It works best with Soniox or Deepgram, which tell the people on the other side apart. With the others it works when one person is on the other side.
- Over a phone line a voice sounds different, so it misses people more often. Name them again there and it learns that too.

In some places you need people's permission to keep what identifies their voice. See [Privacy and your data](privacy.md#voices).

### Listen again

Press play above the transcript, or click the time of a line to hear it from there.

### Write the transcript again

If a call was heard in the wrong language, choose **Write transcript again** in the **⋯** menu. It always uses TinyASR on your Mac, so it is free, and it needs the right language downloaded in **Settings → Transcription**. It shows the other side as one voice. Meetings copied from the earlier Cue can't be written again.

### Translate a line

Right-click a line and choose **Translate**.

## When something goes wrong

- **The connection drops.** Cue goes on recording and connects again by itself. It still writes down the last 30 seconds of what was said meanwhile.
- **It can't connect again, or the key is wrong.** The meeting says so. The sound is still recorded, so you can use **Write transcript again** after the call.
- **Cue or the Mac stops in the middle.** Open Cue again: the words and the sound up to then are in the meeting. Click **Write summary** to sum up what is there.
