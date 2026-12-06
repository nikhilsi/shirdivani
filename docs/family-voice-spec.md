# Family voices: ShirdiVani's spec section

**Status:** Plan agreed by Nikhil on Dec 6, 2026 ("yes go ahead with the trial"). The trial passed the same day (below). The screen text was approved by Nikhil the same day ("yes ok to all"). Task #694. It follows AmritBani's family voices (its docs/family-voice-spec.md, task #667), changed for a book read chapter by chapter.

**Why:** Nikhil began recording an English reading of the book years ago, to share it with everyone, and stopped halfway. This lets him, or anyone's family, record chapters in the app and have them play as a voice with the sentence highlighted. His own recordings can then become a seventh voice for everyone.

## What the listener sees

1. **In the voice list,** a last entry: **Add a family voice**.
2. **Who's reading:** pick a family voice already added, or type a new name. One person is one voice across all their chapters.
3. **Record or choose a recording:**
   - **Record now** shows the chapter's text, with Start, Pause and Finish, so the reader can read from the screen.
   - **Choose a recording** opens Files, for a recording made earlier: a voice memo saved to Files, or an audio file.
4. **Getting the sentences ready:** the phone works out when each sentence and word starts.
5. **Ready:** the new voice is chosen and plays like any other: the sentence and the word highlighted, the lock screen, Continue, speed and parayan. It says how many sentences will be highlighted. Sentences it couldn't follow stay plain, and the whole recording still plays. Chapters this person hasn't recorded play in the default voice (Sai Anand Foundation's reading), the way any voice missing a chapter does (spec 3.3).
6. **Settings, Family voices** lists every recording with its voice and chapter. Each has Share, Send to Nikhil (TestFlight builds only) and Remove.

## Decisions

| # | Decision | Why |
|---|---|---|
| F1 | **Timing on the phone with Apple's own recognizer** (SpeechAnalyzer and SpeechTranscriber, en-US, on the device), then the pipeline's own rules (scripts/time_readings.py for sentences, scripts/word_timings.py for words), ported to Swift and checked against the Python row for row on all 288 committed timings. Offered on iOS 26 or later; on older iOS the entry doesn't show. | The trial (below): the phone times a chapter as well as the Mac pipeline, in seconds, with no permission and no download. The same recognizer and rules made the six voices' timings, so a family voice behaves like them. |
| F2 | **One person, one voice, any number of chapters.** A second recording of the same chapter by the same person replaces the first, after asking. | One name per person keeps the voice list clear. |
| F3 | **Recordings stay on the phone, in iCloud backup,** unlike downloads. Saved as AAC, mono, 64 kbps: about 30 MB an hour, about 400 MB for the whole book. Kept apart from downloaded recordings so no clean-up touches them. A recording is saved the moment it's finished or chosen, before its timing; until it's timed it plays without the highlight, and its timing is tried again at the next launch. | They can't be downloaded again, so nothing may lose one (AmritBani review, finding 2). |
| F4 | **What can be imported:** whatever iOS's own audio engine opens: m4a (Voice Memos), mp3, wav, aac, caf. WhatsApp voice notes (Ogg Opus) aren't offered. | No outside packages. |
| F5 | **Send to Nikhil shows only in TestFlight builds.** | It's for the beta. The App Store version has Share. |
| F6 | **Playback is the catalog's:** a family voice is one more voice in the list the voice picker, the fallback, Continue and parayan read. Its files and timings come from the phone instead of the bundle and R2; downloads skip it. | One player, one set of rules. |
| F7 | **Nikhil's own reading for everyone:** recordings he sends go through the same pipeline as the six voices (copies, timings, R2) and become a seventh catalog voice. | #694's first goal. |

## The trial (Dec 6, 2026)

Scripts and results: scripts/trials/2026-12-06-family-voice/. A trial app transcribed Avani Pandya's chapter XI copy (784.9 s) on Nikhil's iPhone 15 Pro (iOS 27.2.1), and compare.py timed it with the pipeline's rules against the committed timings.

- Transcribed in 10.9 s on the phone. No speech permission asked or needed. No download: the en-US model was already installed.
- 101 of 102 units lit (one heading dark), starts at a median of 0.0 s from the committed ones, 99% within 0.5 s and 100% within 1 s. Word times on 94 of 95 sentences, the same as committed.
- Identical to the Mac reading the same m4a. The iOS 26.3 and 27.2 Simulators don't have SpeechTranscriber, so this feature is checked on devices only.

Still to learn during the build: a recording made through the phone's microphone in a room, and a reader other than a podcast's.

## The screen's words (approved by Nikhil, Dec 6)

- Voice list entry and sheet title: **Add a family voice**
- Intro: "Record someone in your family reading {chapter}, or choose a recording you already have. ShirdiVani highlights each sentence as they read it. The recording stays on this iPhone and in its iCloud backup."
- "Who is reading?" Name field: "Name, like Mataji"
- Buttons: **Record now**, **Choose a recording**
- Recording: "Tap Start, then read from the text below. Tap Finish at the end." Buttons: **Start**, **Pause**, **Resume**, **Finish**
- Closing while recording: "Delete this recording?" Buttons: **Delete**, **Keep recording**
- Replacing: "{name} already has a recording of {chapter}. Replace it?" Buttons: **Replace**, **Cancel**
- Working: "Getting the sentences ready. This can take a minute."
- Ready: "Ready. {n} of {total} sentences will be highlighted as {name} reads."
- Few sentences: "ShirdiVani could follow {n} of {total} sentences. The others won't be highlighted, but the whole recording plays."
- Can't open: "ShirdiVani can't open this recording. Try one from Voice Memos."
- Microphone permission (iOS asks once): "ShirdiVani uses the microphone to record someone reading the book."
- Microphone turned off: "ShirdiVani can't use the microphone. Turn it on in Settings, ShirdiVani."
- Settings row and screen title: **Family voices**, with "Recordings your family made" under the row
- Row actions: **Share**, **Send to Nikhil** (TestFlight builds), **Remove**
- Remove: "Remove {name}'s recording of {chapter}? It's deleted from this iPhone."
- Screen footer: "Family voices stay on this iPhone and in its iCloud backup."
- Help entry, **Family voices**: "In a chapter, tap the voice name and choose Add a family voice. Record someone in your family, or choose a recording you have. ShirdiVani highlights each sentence as they read."
- The Send to Nikhil note: "ShirdiVani family voice: {chapter}, {name}, {minutes} min. {n} of {total} sentences highlighted. App {version}, iOS {version}."
- About, A5 (Privacy), changed to name the recordings: "ShirdiVani does not collect anything about you. Your settings, your favorites, your family's recordings and your place in the book stay on your phone. The app uses the internet only for recordings."

The website's privacy page gets the same change, in words for Nikhil's OK, before a build with family voices goes to testers.
