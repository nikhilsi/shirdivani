# Family voices: ShirdiVani's spec section

**Status:** Plan agreed by Nikhil on Dec 6, 2026 ("yes go ahead with the trial"). The trial passed the same day (below). The screen text was approved by Nikhil the same day ("yes ok to all"). Built Dec 6 in two parts: the timing rules in Swift (part 1, [review](reviews/2026-12-06-family-timing-review.md)) and the feature (part 2, [review](reviews/2026-12-06-family-voices-review.md)). Checked on the Simulators; the phone checks are below. Task #694. It follows AmritBani's family voices (its docs/family-voice-spec.md, task #667), changed for a book read chapter by chapter.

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

## What was built (Dec 6, 2026)

**Where it shows.** Add a family voice is the last entry of the voice list opened from Voice under a chapter's player, for that chapter. Settings' voice list has no chapter, so it lists the family voices without the entry. It shows only where the phone can time a recording: iOS 26 or later, `SpeechTranscriber.isAvailable`, and the en-US model not "unsupported" by AssetInventory (`FamilyTranscriber.isOffered`, checked once at launch). Elsewhere neither the entry nor Help's Family voices entry shows; recordings already made still play.

**The sheet** (`AddFamilyVoiceView`), in the approved words. It keeps the chapter it opened for, though the player under it moves on to the next chapter while it's open (review, B1):
1. Who is reading: the names already added as buttons, or a new name. "mataji" joins Mataji, under the name first given. Record now and Choose a recording wait for a name. If this person already has this chapter, the replace question comes first.
2. Record now: the chapter's text to read from (the title and headings in bold, long paragraphs in pieces so they always draw), with Start, then Pause and Finish, then Resume. The buttons are 44 points or more and stack at the accessibility sizes. The screen stays on while recording. A call or Siri pauses it and it waits for Resume; the lock screen's and headphones' Play wait until the recording ends. Closing while recording asks "Delete this recording?" as an alert, so Keep recording always shows (iOS 27 shows a confirmation dialog from a bar button without its cancel button). Microphone turned off shows the approved line; Start tries again once it's turned on.
3. Choose a recording opens Files for m4a, mp3, wav, aac and caf. The file is brought in as AAC, mono, 64 kbps, stereo mixed to mono. One that can't be opened shows the approved line under the buttons.
4. The recording is saved at once, then timed: "Getting the sentences ready. This can take a minute." with a bar. The screen stays on. Closing stops the timing; the recording stays and is timed at the next launch.
5. Ready, or the few-sentences line under half, with Done. The voice is chosen as the timing ends.

**Timing** (`FamilyTranscriber`, `FamilyVoiceStore`): SpeechAnalyzer and SpeechTranscriber, en-US, on the device, with each word's audio time, as transcribe.swift and the trial set them up. If the en-US model isn't on the phone, AssetInventory installs it first. The runs go to `FamilyTiming` (part 1), which gives the chapter's timing entries and word times in the bundle's form. The bar follows the model's download (to 20%), then the audio heard (to 95%). "n of total" counts every unit the chapter lights: the title, the summary, headings, sentences, notes and the closing line, as the pipeline counts lit units.

**Storage** (F3): Application Support/FamilyVoices, in iCloud backup (nothing marks it otherwise), apart from downloads in Application Support/Audio, which the launch clean-up reads. `index.json` keeps the voices (number, name), the recordings (number, voice, chapter, file, length, size, timing state, units lit and total) and the next numbers. Each recording has a numbered folder with the recording, named for sharing ("Mataji, Chapter XI.m4a"), and its `timing.json` beside it once timed. The rules are `FamilyVoiceLogic`'s, with logic tests:
- The index is written before the list in memory changes, and before any file is deleted. A numbered folder already on the phone is never written over or reused, so a lost index can't lead to one.
- An index that's there but can't be read yet (as before the phone's first unlock, when iOS can start the app early) locks the store: nothing is written over it, and it's read again at launch. One that can't be decoded is set aside, and one gone while recordings are on the phone is rebuilt at launch from the numbered folders, named by their files ("Mataji, Chapter XI.m4a") and their timings. The next voice number is kept outside the index too, in the app's settings, so a rebuilt voice gets a new number and an old choice can't name someone else (review, S2).
- Voice and recording numbers are never reused, after Remove or Replace.
- Timing states: saved, timing, timed, failed. At launch, one left in timing (the app closed) is saved again, and every saved or failed one is timed again, one at a time, oldest first.
- A recording timed with nothing lit plays as one not yet timed: without the highlight.

**Playing** (F6): the family voices join the catalog's six as voices after them (`VoiceCatalog.adding`), so the voice picker, the fallback, Continue, parayan and random passage read one list. A family recording plays only from the phone; downloads skip it. A chapter the voice lacks plays in the default voice, or the backup, with the existing line ("Chapter XII in the Sai Anand Foundation's reading"). Not yet timed, it plays without the highlight, and a tap on a sentence says it can't play on its own. When its timing ends while it's loaded, it lights from then on. When a recording is replaced or removed, a place in it (Continue's or a parayan's) picks up by its sentence, not its seconds, which were a moment in the old recording (review, S1).

**Settings, Family voices**: shown once there's a recording. Rows by voice, in the order added, then chapter in book order, each with the chapter and its length. Each row's menu (VoiceOver reads its name and chapter) has Share, Send to Nikhil in TestFlight builds, and Remove, which asks first. Remove and Replace stop the player first when it holds that recording. A voice whose last recording goes leaves the list, and if it was chosen the choice goes back to the default.

**Send to Nikhil, TestFlight only** (F5): it shows only with the sandbox receipt and no provisioning profile in the app. A build from Xcode on a device keeps its profile, the App Store's customers get the receipt named "receipt", debug builds never show it (the sweeps' `-SVTestFlight` aside), and neither does the Simulator. One other build has both: the one App Review installs. So a reviewer who adds a family voice would see Send to Nikhil (review, S4). AmritBani's check is the same and it went through review. No check at run time tells App Review from TestFlight; a build made only for TestFlight would. Nikhil's call (below).

**Help and About:** Help's Family voices entry sits right after Following along, before Highlight each word and Voices, where AmritBani's sits. About's A5 is the new text.

**Words the spec doesn't have, and what was done instead:**
- A timing that fails (the recognizer or its model couldn't run) shows the few-sentences line with none followed, then Done. That's true of it: the recording is saved and plays without the highlight, and its timing is tried again at the next launch. AmritBani shows "This couldn't start. Try again." with Try again; ShirdiVani has no approved words for that.
- A recording that can't start (another app holding the microphone) shows Start again, with no message.
- The sheet's close button is an X that VoiceOver reads as "Close", as iOS's own sheets do.
- The microphone line has no Open Settings button: no approved words.
- A finished recording that can't be saved (a full phone) shows the can't-open line and Start works again; the recording stays in the app's temporary folder. Words for it are Nikhil's to give.
- If Apple's English model can't be downloaded (offline the first time), the timing fails and shows the few-sentences line with none followed, as any failed timing does, and it's tried again at the next launch. Words that say so are Nikhil's to give.

**Test aids** (debug builds only; FamilyVoiceDebug): no Simulator has SpeechTranscriber, so `-SVFamilyTranscript <file>` stands in for the recognizer with a Mac transcript and offers family voices; `-SVFamilyFile <file>` stands in for Files; `-SVFamilyAdd <name>:<key>` adds, times and chooses a voice at launch; `-SVTestFlight YES` shows Send to Nikhil; `-SVOpen familyVoices`, `addFamilyVoice:<key>` and `familyRecord:<key>` open the new screens; `-SVFresh` clears FamilyVoices too.

## Checked so far

- **Logic tests** (`FamilyVoiceLogicTests`, 26): the index (one person one voice in any capitals, replace, remove, numbers never reused after either, a folder already on the phone never taken, safe file names, saving and loading), the fallback with a family voice (after the six, the default and backup kept, a chapter it lacks in the default then the backup, a place resumed by unit in another voice), and the timing states (saved to timing to timed, failed and cut-off timings tried again at launch, a stopped timing saved again, a timing ending after its recording was replaced changing nothing, nothing lit playing without the highlight, the half bar).
- **On the Simulator** (iPhone 17, iOS 27.2), Avani Pandya's chapter XI copy brought in through Choose a recording, with her Mac transcript standing in for the recognizer: stored as AAC, mono, 44.1 kHz, 63 kbps (6.4 MB for 13 minutes), not excluded from backup. Timed as 102 of 102 units, and its timing.json equals the committed `data/timings/avani/11.json` entry for entry, word times included. Brought in, saved and timed in under 4 seconds with the app's launch.
- **Walk-throughs:** add from a file, see "Ready. 102 of 102 sentences will be highlighted as Avani reads.", play it lit, Continue after the app is closed and opened again in her voice and then by unit in another voice (testFamilyVoiceFromAFile); Remove asks first, a tap outside the question keeps it (iOS 27 shows it as a popover with no Cancel), Remove stops the player that held it and the voice goes back to the default (testFamilyVoiceRemoveAsksFirst); chapter XII, which she hasn't recorded, plays in the default voice with the existing line (testFamilyVoiceFallsBackToTheDefault); after the review, the sheet keeps its chapter while the play moves on (testFamilyVoiceSheetKeepsItsChapter), Replace asks first and Cancel brings nothing in (testFamilyVoiceReplaceAsksFirst), and a recording closed on mid-timing stays and is timed at the next launch (testFamilyVoiceClosedMidTimingIsTimedAtTheNextLaunch).
- **Sweeps:** the voice sheet with a family voice, the sheet's first step, its recording step and its Ready step, Settings with the Family voices row, Family voices, and its Remove question, at three text sizes, the second look and four themes, on an iPhone 17, an iPhone 15 Pro (393 by 852 points, the size of Nikhil's phone) and an iPad Air Simulator. Every new screen's drawn title fits at all three sizes on the iPhone 15 Pro. Apple's audit runs on the sheet and Family voices in four themes too. What the runs found and how it was fixed is in docs/testing/test-plan.md, "Family voices".
- **The rest of the UI suite** passes on the iPhone 17, and the walk-throughs above pass on all three Simulators.

**Still to check on Nikhil's iPhone** (the Simulators can't): recording through the microphone in a room, real transcription and its time on the phone (and whether any permission is asked; the trial saw none on iOS 27.2.1, and the app carries no speech recognition usage text), the model's download where it's missing (with the locale reserved and a second try if the first fails, as the trial did), an interruption while recording, "Delete this recording?" with Keep recording, Share and Send to Nikhil, the lock screen with a family voice, and timing a poor recording in a Release build.

**For Nikhil** (review, S4 to S6):
- Send to Nikhil would show to App Review too. Keep it so (AmritBani's went through), or show it only in a build made for TestFlight and never submitted.
- Words for two failures the spec doesn't cover: Apple's English model couldn't be downloaded, and a recording couldn't be saved. Until then both use the nearest approved line.

## The website's privacy page

It changes before a build with family voices goes to testers, in words for Nikhil's OK. Proposed, from AmritBani's approved page (Dec 5) with ShirdiVani's names:
- "What stays on your phone" gains two sentences after "Recordings you download stay there too.": "So do family voices you record. If you use iCloud backup, they are in it too."
- A new section, **Microphone**, before Photos: "Your iPhone asks you first. ShirdiVani listens only while you record a family voice. Nothing it hears leaves your phone. A family voice you record stays on your phone unless you share it."
- Under "When the app uses the internet", after the recordings paragraph: "The first time you add a family voice, your iPhone may download Apple's English speech model from Apple."
- The date at the top changes.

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
