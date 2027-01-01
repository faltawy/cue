# The coach

The coach follows your call, answers what you ask, and tells you what to say when it matters. Only you see it. Before a call it gets you ready, and afterwards it tells you how it went.

It runs on the AI you chose in [Setup](setup.md#choose-the-ai).

## Open it

- **In Cue**, it is beside every meeting. ⌘\ shows or hides it.
- **On top of other apps**, it is there by itself during a call while Cue isn't in front. ⇧⌘K opens it from any app, and makes it small again.
- **Without a call**, choose **Open the Coach** in the menu bar.

### The small window

![The coach's small window over a video call, suggesting an answer to a question that was just asked](screenshots/small-window.jpg)

It shows how long you have been recording, and opens into the last lines of the transcript and the coach. Drag it anywhere. The **×** hides it, and the recording goes on.

### Seamless

![A video call with the coach open at the top of the screen, and what is said along the bottom like subtitles](screenshots/seamless.jpg)

A bar at the top of the screen to ask in, and what is said as subtitles at the bottom. Drag the bar to the middle or to a corner. Esc makes it small.

Turn it on under **During calls** in **Settings → Coach**, or with **Seamless during calls** in the coach's **⋯** menu. The settings also have whether the bar stays or only comes when you call it, and how the subtitles look. Suggestions don't appear over the call in this mode; they are in the chat, in Cue.

## Ask

Type a question and press Return. ⇧Return starts a new line, and ↑ in an empty box brings back your last question. You can ask in any language, and it answers in that one.

| Ask | What you get |
| --- | ------------ |
| **Catch me up** (⌘J during a call) | What is being discussed, what is still waiting for you, what you promised, and a line to say next |
| **Prepare me** (before a call) | Where things stand with these people, what they may raise, and how to open. With Claude or Codex, it looks that up in your past meetings, files and tools |
| **Review the meeting** (after a call) | The review, written again |

Before and after calls you can also speak: click the microphone, and click it again when you are done. You send the question yourself.

### Add something to a question

Click **+**, or type a sign:

- `/` for a skill or a command. Skills are the ones you have for Claude Code or Codex, in your home folder or in the folder the coach reads.
- `@` for a past meeting.
- Files and images: choose, paste or drop them. Images, PDFs and text files work, up to eight.
- **Show it a window…** takes a picture of one window, such as a slide someone is sharing.

### Under an answer

- **The steps** it took and the pages it used. Open them to see what it looked at.
- **Copy**, and **Answer again** for another try.
- To change a question, rest the pointer on it and click the pencil. What came after it in the chat goes away.

**New chat** (⇧⌘O) in the **⋯** menu starts over.

## When it speaks up

During a call the coach may suggest a line by itself, such as an answer to a question you were just asked. It does so at most once a minute and four times in ten minutes, and not while it is answering you.

A suggestion says what to say or ask, and why. Click the quote to see that moment in the transcript. **Useful** and **Not useful** tell it what helps you in this call.

- To stop it for one meeting, choose **Stay quiet in this meeting** in the **⋯** menu.
- To stop it for good, turn off **Speak up during calls** in **Settings → Coach**.

## Tell it what you are there for

In the **⋯** menu, under **I'm here to**, choose whether you listen, present, support someone or negotiate. **Set a goal** is for what you want from this meeting. Both change what it suggests.

## After the call

When you stop, the coach reviews the call:

- **Promises**: who promised what, and by when. **Add to notes** puts them in your notes as a list to tick off.
- **Still open**: questions nobody answered.
- **Follow-up**: a message to the others, ready to copy.
- **Talk time**: how much each person spoke.
- **Went well** and **Next time**: with the moment, and words you could have used.

## Give it files and tools

This needs Claude or Codex. Everything is in **Settings → Tools**.

- **The web.** On at first. It searches and reads public pages.
- **A folder**, with Claude only. A project, or a folder of notes, that it may read in every meeting. To use another one in a single meeting, click the folder beside the question.
- **From your Claude account**, with Claude only. What you connected on claude.ai, such as your mail, calendar or documents. Nothing is used until you click **Turn on**.
- **Something else.** Click **Add a tool…** and paste the address of an MCP server. If it needs a token or a password, Cue asks for it. Servers that only sign in through a browser don't work.

It can always search your other meetings, whatever you turn on.

### What it may change

In your other tools it only reads, unless you allow more. Each tool has a choice:

| Choice | What it means |
| ------ | ------------- |
| **Asks first** (Claude) | It shows you what it wants to do, and waits for your yes |
| **Only reads** (Codex) | It can't change anything |
| **Changes freely** | It doesn't ask |

With the Gmail of your Claude account it never sends anything. The most it can do is write a draft.

In Cue itself, it changes things when you ask: it can name a voice, add to your notes, rename the meeting, remember something, or stop the recording. Each change is in the chat. All but stopping the recording can be undone there until you quit Cue.

It never changes your files.

## What it knows about you

In **Settings → Coach**:

- **Your instructions**: who you are, and how it should answer. They also count for summaries.
- **What it remembers**: facts it uses in every meeting. Say "remember that I prefer short answers" and it adds a line, with Claude or Codex. You can change or delete anything there.

## Which AI, and how hard it thinks

Click the name of the AI beside the question to switch. With Claude or Codex you can also choose how hard it thinks. **Automatic** is quick during calls and takes more time before and after.
