# Family voices review: December 6, 2026

**Reviewer:** an independent agent (Claude Opus), given commits f1e5db9 to 897d12f cold (f362d04 to becb58d after a rebase onto main; #694 part 2: recording or choosing a chapter, timing it on the phone with SpeechAnalyzer and FamilyTiming, storage, playing as a voice, Settings' Family voices, Help and About, with their tests and docs). It read the code, the family voice spec, spec 3.3 to 3.6 and 4.2, AmritBani's family voices review and code, and the Speech framework's interface in the iOS 27.2 SDK. It built Debug and Release (for the Simulator and, unsigned, for iOS), ran the 214 logic tests and the three family walk-throughs on its own iPhone 17 Simulator (iOS 27.2), and probed the Debug app with the test aids from a scratch copy of the project. It edited nothing in the repo and deleted its Simulator.

**Result:** 1 blocker, 6 should-fix, 10 nits. Fixed: the blocker, S1, S2, S3, S5 and S6 (S5 and S6 in part: their words are Nikhil's to give), and nits 1 to 6, 8, 9 and 10. Answered: S4 (Nikhil's call) and nit 7.

**Checked and fine (reviewer):**
- Release binaries for the Simulator and for iOS carry none of the test aids. Info.plist has the approved microphone text and no speech permission text.
- Every AmritBani review fix holds: saved before timing and timed again at launch (closed at 34%, the voice wasn't chosen, and the recording was timed at the next launch and played lit); closing asks before deleting a recording in progress; the session changes only after Start and goes back to the player's, off only when nothing plays; Remove and Replace stop a player that holds the recording; numbers aren't reused after Remove or Replace; cancellation reaches the work off the main thread and progress only goes up; the screen stays on while timing; only an interruption's start pauses, and nothing resumes by itself; stereo is mixed to mono (a 48 kHz stereo WAV became 1-channel 44.1 kHz AAC at about 63 kbps, 714.99 s, with a timing equal to the committed surekha/11); shared files are named "Name, Chapter XI.m4a"; VoiceOver reads each row's menu as "Mataji, Chapter XI".
- The store writes the index before memory changes and before deletes; a timing that ends after a Remove or Replace changes nothing; an undecodable index is set aside.
- The player reads one merged catalog; a family file never streams or downloads; the random passage counts it as on the phone; stop() writes the place then unloads; the default-voice fallback and its line; a removed chosen voice falls back to the default; a timing that ends lights its loaded chapter.
- Every Speech call matches the SDK's interface and is set up as transcribe.swift and the trial set it up; iOS 26 availability is guarded.
- Send to Nikhil: a debug build shows it only with `-SVTestFlight`, the Simulator never, and a build with a provisioning profile never.
- Every new string matches the approved list; the only others are "Close" (documented) and "Done" (an existing word).
- Models compile in Swift 6 mode; no warnings; the docs' counts were right.

**After the fixes** (Dec 6): the 221 logic tests pass (4 new; 3 more came in with the rebase onto main) and the 75 pipeline tests. Three new walk-throughs (eighteen in all) cover the blocker, Replace, and a timing stopped by closing; the sheet's recording and paused steps join the sweeps (thirty screens). The runs on the three Simulators are in docs/testing/test-plan.md, "Family voices".

---

## Blocker

**B1. The Add sheet's chapter followed the player while the sheet was open.** ChapterView built the sheet with `key: shown`, and `shown` moves on when the play goes into the next chapter (Follow on, or the lock screen's Next with Follow off). The player keeps playing through the name, Files, the bringing-in and the timing; only Start pauses it. The reviewer's probe: chapter XI near its end, Add a family voice, and within the minute the sheet said "Chapter XII"; Avani's chapter XI then gave "ShirdiVani could follow 4 of 120 sentences" and was filed as "Probe, Chapter XII". If the person had a recording of the next chapter, it was replaced and deleted without asking.

*Answer:* Accepted. The sheet takes its chapter once, when it opens, and keeps it for as long as it's open (`@State`, set in its init). The replace question, the save, the text to read from, the chapter line and Ready all use it. A new walk-through plays chapter XI from 14 seconds before its end, opens the sheet, waits 20 seconds while the play goes into chapter XII, and checks the sheet still says Chapter XI, that Ready says 102 of 102 (chapter XI's text), and that Family voices lists it as "Probe, Chapter XI". With the old behavior put back, it fails ("reading Chapter XII").

*Fixed in:* AddFamilyVoiceView (`key`, its init), ChapterView, WalkThroughTests (`testFamilyVoiceSheetKeepsItsChapter`).

## Should fix

**S1. After a Replace, places resumed the new recording at the old one's seconds.** `resumeTime` uses a place's seconds whenever its voice matches, and a replaced recording keeps its voice. The probe: Mataji's chapter XI paused at 703.8 s, replaced by a 543-second recording; Play sought past its end and chapter XII played.

*Answer:* Accepted. Before a recording is replaced or removed, `PlaybackService.release` stops the player if it holds it, as before, and then every place in that voice and chapter (Continue's and each parayan's) keeps its unit and loses its seconds, so it picks up by sentence (`PlaybackLogic.Places.forgetSeconds`, through `AppSettings.forgetSeconds`). Places in the voice's other chapters, and other voices' places, keep their seconds. A logic test checks all four cases and that the place then resumes at its unit's start.

*Fixed in:* PlaybackLogic (`Places.forgetSeconds`), AppSettings, PlaybackService (`release`), AddFamilyVoiceView (`save`), FamilyVoicesView (`remove`), FamilyVoiceLogicTests (`testAReplacedOrRemovedRecordingsPlacesPickUpByUnit`).

**S2. A lost, unreadable or set-aside index left every earlier recording invisible, and voice numbers started again at 1.** Recording numbers were protected by the folders on the phone, but the next voice number lived only in the index, an index that couldn't be read was taken as no index and written over at the next add, and nothing brought recordings back from their folders. The probe: with a broken index.json, Mataji's folder stayed on the phone unlisted, and a new voice "Papa" became voice 1, so the saved choice of `family-1` and its Continue place named Papa. One likely trigger, untested: iOS starting the app early, before the phone's first unlock, when Application Support can't be read.

*Answer:* Accepted, all three parts.
- An index that's there but can't be read locks the store: nothing is written, added, removed or timed, and at launch, once the book has loaded, it's read again (`reopen`).
- One that can't be decoded is set aside, as before, and one gone while numbered folders are on the phone is rebuilt at launch: each folder's recording is read back with the name and chapter its file name gives ("Mataji, Chapter XI.m4a"; the chapter is the chapter line the name ends with, so a name with a comma reads back whole) and, when it was timed, its timing.json. One person is one voice again by name. A file whose name can't be read is left where it is, unlisted, never deleted (`FamilyVoiceLogic.recovered`, `nameAndChapter`).
- The next voice number is also kept in the app's settings and the larger one taken, so a rebuilt voice gets a new number and an old choice can't name someone else.
Three logic tests: file names read back (a comma in the name, the Epilogue, a joined chapter, a name the app made safe, and ones that can't be read), a rebuild with new voice numbers past the kept one (timed ones timed, the rest saved, an unreadable name left out), and a rebuild that adds to the recordings already listed.

*Fixed in:* FamilyVoiceStore (`load`, `reopen`, `found`, the locked and lost states, the kept voice number), FamilyVoiceLogic (`Found`, `nameAndChapter`, `recovered`), ContentView (reopen at launch), FamilyVoiceLogicTests.

**S3. Start, Pause, Resume and Finish were 34 points tall, and the pairs never stacked.** The sweeps saw only the idle Start.

*Answer:* Accepted. They're at least 46 points tall, as Record now and Choose a recording are, and the pair goes one under the other at the accessibility sizes (AnyLayout, so they stay the same views). A debug aid, `-SVFamilyRecorder recording|paused`, shows the recording step as it looks while recording and paused (12:34 in) with no microphone, and both are new sweep screens. The sheet's X is a bar button the system sizes, as the house, the heart and the gear are on every screen, and the sweeps' tap-area audit passes it; left as it is.

*Fixed in:* AddFamilyVoiceView (`recordingButton`, `controls`), FamilyRecorder (`showForTests`), FamilyVoiceDebug, TestAids (two screens).

**S4. Send to Nikhil would show to App Review.** App Review installs the App Store build with a sandbox receipt and no provisioning profile, so the check is true for a reviewer. The spec's "TestFlight is the only build with both" was wrong.

*Answer:* Accepted as a fact; the decision is Nikhil's. No check at run time tells App Review from TestFlight: both have the sandbox receipt. A build made only for TestFlight, never submitted, would; that's a second build to make and upload for each release. AmritBani's check is the same, and AmritBani went through review on Dec 6. The spec now says so and asks Nikhil to choose. App Store customers never see it, and neither does a build from Xcode or a debug build.

*Fixed in:* docs/family-voice-spec.md (the Send to Nikhil paragraph, "For Nikhil"). The commit message of b3a6607 (d069788 after the rebase) says otherwise; this answer stands in for it.

**S5. The model's download had never run, the trial's fallback was dropped, and its failure is misleading.** The trial reserved the locale and tried again when the install failed; the app didn't. If iOS wants the locale reserved, or the phone is offline on first use, every timing fails and shows "ShirdiVani could follow 0 of N sentences", which reads as a poor recording.

*Answer:* Accepted in part. The install now does what the trial did: if it fails, the locale is reserved (`AssetInventory.reserve(locale:)`) and the install is tried once more. Both paths need a phone without the model; that's on the phone check list. The words: the spec has none for "Apple's English model couldn't be downloaded", so the failure still shows the few-sentences line with none followed, and the recording is timed again at the next launch. Words for it are asked of Nikhil in the spec.

*Fixed in:* FamilyTranscriber (`runs`, `install`), docs/family-voice-spec.md.

**S6. A recording that couldn't be saved stranded the recorder.** The recorder stayed finished, so Start did nothing, and the can't-open line is the wrong words for a recording made in the app.

*Answer:* Accepted in part. The recorder is reset (`reset()`), so Start works again, and the file stays in the app's temporary folder rather than being deleted. It's rare (a full phone). The words are Nikhil's to give; until then the can't-open line says it didn't work. Asked in the spec.

*Fixed in:* FamilyRecorder (`reset`), AddFamilyVoiceView (`save`), docs/family-voice-spec.md.

## Nits

**1. A stop could be taken for a failure, and a sheet closed just as its work finished could still save or choose.** *Answer:* Accepted. The store counts a timing as stopped when its task was cancelled, whatever the recognizer threw. The sheet saves nothing after it's closed (a converted file is deleted) and doesn't choose a voice closed on. *Fixed in:* FamilyVoiceStore (`startTiming`), AddFamilyVoiceView (`bringIn`, `startTiming`).

**2. A double tap on Start could start two recorders.** *Answer:* Accepted. Start sets a starting state before asking for the microphone, and the button is off meanwhile. *Fixed in:* FamilyRecorder (`Phase.starting`), AddFamilyVoiceView.

**3. The lock screen's or headphones' Play during a recording could start the chapter, which then played aloud after Finish.** *Answer:* Accepted. While a family voice is being recorded, the player's Play does nothing (`recordingFamilyVoice`, set by the recorder and cleared when it ends or can't start). *Fixed in:* PlaybackService (`play`), FamilyRecorder.

**4. `settings` was unused in the sheet.** *Answer:* Accepted; gone. *Fixed in:* AddFamilyVoiceView, ChapterView.

**5. The can't-open line wasn't announced to VoiceOver.** *Answer:* Accepted; it's announced as it appears, as the microphone line is. *Fixed in:* AddFamilyVoiceView.

**6. Family voices stayed open and empty after the last recording was removed.** *Answer:* Accepted. It goes back to Settings, where the row is gone too. The Remove walk-through checks it. *Fixed in:* FamilyVoicesView, WalkThroughTests (`testFamilyVoiceRemoveAsksFirst`).

**7. No limit on retries: a recording whose timing fails every time is heard again at every launch.** *Answer:* Kept. A failure comes from the recognizer or its model not running (FamilyTiming throws only when stopped; its one other error can't be reached), and those fail early, before the audio is heard, so a retry costs little. A cap would leave a recording plain for good after a few launches offline, with no way to time it again, since the spec has no Try again. If the phone round shows otherwise, a cap is a small change.

**8. Test gaps: Replace, closing mid-timing then the next launch, Delete this recording?, the recording and paused layouts, and the store's file handling.** *Answer:* Accepted where the Simulator can reach. New walk-throughs: Replace asks first, Cancel brings nothing in and Replace leaves one recording (`testFamilyVoiceReplaceAsksFirst`); a recording closed on mid-timing isn't chosen, stays, and is timed at the next launch and plays lit (`testFamilyVoiceClosedMidTimingIsTimedAtTheNextLaunch`, with `-SVFamilySlow` making the stand-in transcript take 8 seconds). The recording and paused layouts are sweep screens (S3). The store's rebuild rules have logic tests (S2). "Delete this recording?" needs a recording in progress, which needs the microphone: it's on the phone check list. The store's file moves stay covered by the walk-throughs, which go through them.

**9. Docs out of step.** *Answer:* Accepted. Walk-through 13's text and the test's comment say the voice is chosen as the timing ends, not at Done. The spec's "Cancel keeps it" says a tap outside the question keeps it (iOS 27 shows it as a popover with no Cancel). spec.md section 5 names UniformTypeIdentifiers. This review now exists at the link the spec and NOW.md give. The commit messages of b3a6607 (d069788 after the rebase) ("the buttons stack at large sizes", true then of the first step's buttons only) and bb2e310 (f120f24; "Done chooses her voice") can't change; this answer stands in for them. *Fixed in:* docs/testing/test-plan.md, docs/family-voice-spec.md, docs/spec.md, WalkThroughTests.

**10. "Keep recording" might not show.** On iOS 27 a confirmation dialog from a bar button is a popover that drops its cancel button, as the Remove question showed. *Answer:* Accepted. "Delete this recording?" is an alert now, which always shows Delete and Keep recording, the approved words. The Remove question stays a confirmation dialog, as the parayan's Mark read is; a tap outside it is its cancel. *Fixed in:* AddFamilyVoiceView.

## Not checked

- Everything that needs a phone: real transcription and its time, the model's download and the locale's reservation, any speech permission prompt, recording through the microphone, interruptions, "Delete this recording?" while recording, timing with the app in the background, the Share and Send to Nikhil sheets, the lock screen with a family voice, receipts in TestFlight and App Review, iCloud backup and restore, and the app started before the phone's first unlock.
- Files in iCloud Drive that aren't downloaded yet, chosen from Files.
- FamilyTiming's internals (part 1, reviewed separately).
