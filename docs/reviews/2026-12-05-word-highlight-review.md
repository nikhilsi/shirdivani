# Word highlight and Follow review: December 5, 2026

**Reviewer:** an independent agent (Claude Opus), given two commits: 973726b (#717, Follow off stops the highlight; Follow on jumps back) and 73f20c7 (#716, the word being read lights inside the lit sentence, with `scripts/word_timings.py` adding the "words" start times to lit sentences and notes). It worked on a scratch copy of the app with counters in the reader's view bodies, put local voice copies into the app's container, and ran it on an iPhone 17 Pro Simulator on iOS 27.2.

**Result:** no blockers, 2 should-fix, 6 nits, and an aside about older code. Fixed: findings 2 to 7 and the aside. Finding 1 is answered with a device check before any change to the drawing. Finding 8 is the owner's question and stays as it is. One item from the "not checked" list (VoiceOver's links on the lit sentence) was looked at afterwards and is below as finding 10.

**Checked and fine:**
- Every timing field other than "words" is identical to 7e50552 in all 288 timing files.
- The Python and Swift word splits agree on all 6,023 units.
- Every word list is sound by the validator's rules.
- A second run of the word step gives the same files.
- The lit word passes contrast in every theme, 4.54:1 (Parchment) to 7.55:1 (Dusk).
- The Follow runs and the voice-change runs.

**After the fixes:** 74 Python tests (7 new) and 152 Swift tests (1 new) pass. The word step, the validator and the contrast check pass, and the word step and the validator now count the same: word times on 32,793 of 32,960 lit sentences and notes. The Simulator build has no warnings. On a throwaway iPhone 17 Pro Simulator (iOS 27.2), with local voice copies in the app's container, muted, the app stopped after every run and the Simulator deleted afterwards, the fixes were checked by launch arguments and by tapping through a scratch UI test (also deleted). A build of the commits before the fixes showed findings 2 and 9 first. Screenshots are in [docs/phone-tests/2026-12-05-word-highlight-fixes](../phone-tests/2026-12-05-word-highlight-fixes/).

---

## Should fix

**1. Each new word lays out the whole paragraph piece again.** FlowingPiece rebuilds its Text for every word, so SwiftUI measures and lays out the piece each time. Measured on the Simulator (M5 Pro) in chapter 26's 922-word paragraph (26.35 to 26.79): 15 ms at the median and 18 ms at the 95th percentile of main-thread time per word change, against 3 to 4 ms with Highlight each word off. Building the AttributedString takes about 1 ms; the rest is SwiftUI's layout.

*Answer:* Accepted as a question to settle on the phone, not changed now. The Simulator's numbers don't say whether an iPhone hitches: measure on Nikhil's iPhone 15 Pro with Instruments (Animation Hitches) at 1x and 2x in 26.35 to 26.79 while scrolling, before choosing. If it hitches, the planned fix is an iOS 18+ TextRenderer path: each word carries a static text attribute, and the renderer draws the lit word's box from a property, so the Text's content doesn't change per word and nothing is laid out again. iOS 17 keeps today's path. NOW.md's next steps have the device check.

*Fixed in:* not changed; NOW.md (the device check).

**2. With Follow off, opening the chapter that's loaded landed at its top, with nothing lit, instead of where the play is.** `open()` took the follow path whenever the chapter's play was loaded and no passage was asked for, and `keepInView` then returned at its `guard follow`, so nothing scrolled and the place path never ran. Repro: `-SVPlay 26 -SVSeek 263 -SVPauseAfter 5 -SVOpenAfter 7:chapter:26 -followAlong NO`. Continue was 26.38 at 265 s, and the screen showed the chapter's title.

*Answer:* Accepted. With Follow off, opening still scrolls once to the unit playing, with nothing lit. Before the recording's first unit, it opens at the screen's place, as before. This matches spec 3.4 and AmritBani (its Follow review, nit 5: "opening a bani shows where it's at, which is also the saved place"). `keepInView` no longer checks Follow; its callers do: Follow on when the play moves, and once on opening either way. Spec 3.2 now says so.

*Fixed in:* ChapterView.swift (`keepInView`, `open`, the `followUnit` handler), docs/spec.md 3.2. Checked with the repro: before the fix, the title ([1-follow-off-open-before.png](../phone-tests/2026-12-05-word-highlight-fixes/1-follow-off-open-before.png)); after, 26.38 in the top third of the screen with nothing lit, paused at 4:25 ([2-follow-off-open-after.png](../phone-tests/2026-12-05-word-highlight-fixes/2-follow-off-open-after.png)).

## Nits

**3. The word step's counts included recordings the app doesn't play.** `word_timings.py` counted every timing file, including Sai Anand's chapters 6, 8 and 20, which play in Avani's voice (`data/audio/catalog.json` lists them as left out). So spec 4.3 and `data/timings/words.json` said Sai Anand 5,382 of 5,403 and 32,979 of 33,146 in all, while the validator said 32,793 of 32,960.

*Answer:* Accepted, as AmritBani's word highlight review (nit 8) did. Every timing file still gets word times; the counts cover only the recordings the catalog lists as readings. Sai Anand is now 5,196 of 5,217 (99.6%), and all six voices 32,793 of 32,960 (99.5%), the validator's numbers. The rewrite changed only words.json; every timing file came out byte for byte the same.

*Fixed in:* word_timings.py, data/timings/words.json, docs/spec.md 4.3.

**4. Follow on before a chapter's first unit did nothing until the title started.** Before the first unit nothing is playing, so the unit to follow was nil. Om Sai's first unit starts as late as 40.4 s (chapter 8).

*Answer:* Accepted, as AmritBani did (its Follow review, finding 2). Turning Follow on uses the recording's first unit when nothing plays yet, while this chapter's play is loaded and hasn't ended.

*Fixed in:* ChapterView.swift (`firstTimedUnit`). Checked by tapping: Om Sai's chapter 8 playing, Follow tapped off and the page scrolled down at 0:16 ([3a](../phone-tests/2026-12-05-word-highlight-fixes/3a-omsai-8-scrolled-follow-off-0-16.png)), then Follow tapped on at 0:18 went to the title ([3b](../phone-tests/2026-12-05-word-highlight-fixes/3b-follow-on-at-0-18-goes-to-the-title.png)). The build before the fix left the page where it was at 0:34. Follow went off by a tap, not by `-followAlong NO`: with that launch argument, tapping Follow on didn't move the page in a control run either, with a sentence playing in chapter 11 on the path these fixes don't touch, so it can't test this.

**5. firstWords' doc comment sat above the new `// MARK: Words` and `wordRanges`.**

*Answer:* Accepted. It's back on `firstWords`.

*Fixed in:* ReaderLogic.swift.

**6. The `-highlightWords NO` launch argument was ignored.** AppSettings read `object(forKey:) as? Bool`, and a launch argument arrives as the string "NO".

*Answer:* Accepted. It reads `bool(forKey:)` when the key is set, as the font size already does, so both a launch argument and the Settings switch's stored Bool work. Unset still means on. The switch is unchanged.

*Fixed in:* AppSettings.swift. Checked: with `-highlightWords NO` the lit sentence shows no word box ([4-highlight-words-no.png](../phone-tests/2026-12-05-word-highlight-fixes/4-highlight-words-no.png)).

**7. The validator's word checks had no Python tests.**

*Answer:* Accepted. `scripts/tests/test_validate_words.py` runs `check_words` on a small app folder: sound word times pass; a wrong count, starts out of order, a word lit under 0.1 s (a middle word, and the last), a start before the unit or after it, and a reading with lit sentences but no word times each fail with their message.

*Fixed in:* scripts/tests/test_validate_words.py (new).

**8. Follow is remembered across launches.** Not a bug: AmritBani does the same.

*Answer:* The owner's question. Left as it is.

*Fixed in:* not changed.

## Aside (older than these commits)

**9. After a play ended, Nergish chapters whose first unit starts at 0.0 lit their title again.** Ten of her readings start at 0.0 (15, 18-19, 20, 30, 35, 37, 39, 45, 46 and the Epilogue). The end of a play puts the clock back to 0 (`setTime(0)`), and the unit lit at 0 is the title. With Follow on, the page also jumped to the top.

*Answer:* Accepted. After a play ends nothing is lit or playing until it plays again. The rule is `PlaybackLogic.readingNow(at:in:finished:)`, which gives the unit lit, the unit playing and the word, and nothing once the play has finished; `setTime` uses it. The word already cleared; now the unit and the unit playing do too, as they already did for every recording whose first unit starts after 0. Checked that it leaves the rest alone:
- **Play again:** Play after the end lights the title at once.
- **Start over:** it loads the chapter, which clears `finished` before the clock is set, so the title lights at 0.
- **Continue:** the end of a play already clears the place for its target (a finished book starts from the top); nothing here reads the lit unit.
- **The parayan's end of day:** the day is marked read as before, and nothing stays lit.

*Fixed in:* PlaybackLogic.swift (`ReadingNow`, `readingNow`), PlaybackService.swift (`setTime`), PlaybackLogicTests (`testNothingIsLitAfterAPlayEndsEvenWhenTheFirstUnitStartsAtZero`). Checked on the Simulator with Nergish's readings:
- Her Epilogue played to its end: before the fix, the title lit and the page jumped to the top ([6a](../phone-tests/2026-12-05-word-highlight-fixes/6a-epilogue-end-before.png)); after it, nothing is lit and the page stays ([6b](../phone-tests/2026-12-05-word-highlight-fixes/6b-epilogue-end-after.png)). Play then lit the title at 0:01 ([6c](../phone-tests/2026-12-05-word-highlight-fixes/6c-play-again-lights-the-title.png)).
- Start over on chapter 15, with Continue in it, lit the title at 0:00 ([7](../phone-tests/2026-12-05-word-highlight-fixes/7-start-over-lights-the-title.png)).
- A chapter-a-day parayan's day 15 (chapter 15) played to its end: the day was marked read (day 16 next, 15 done), Continue stayed at 8.1, and nothing was lit ([8](../phone-tests/2026-12-05-word-highlight-fixes/8-parayan-day-end.png)).

## Looked at afterwards

**10. The lit sentence is three attributed runs with the same link. Would VoiceOver's links rotor list it three times?** The reviewer didn't check this.

*Answer:* Checked in the accessibility tree, not with VoiceOver. A scratch UI test read the tree on the Simulator with chapter 11 paused at 2:09 and "beyond" lit inside 11.17 ([5-word-lit-one-link.png](../phone-tests/2026-12-05-word-highlight-fixes/5-word-lit-one-link.png)). The lit paragraph (11.6 to 11.31, 26 sentences) has 26 links, and 11.17 is one link labeled with the whole sentence. With Highlight each word off it's the same 26. SwiftUI joins neighboring runs that carry the same link into one link element, so the rotor should list the sentence once. VoiceOver itself needs the phone; it's in NOW.md's device check.

*Fixed in:* nothing to fix.

## Not checked

The reviewer didn't check, and these fixes didn't either: performance on a device (finding 1), VoiceOver itself, the iOS 17 runtime, large text sizes and the Parchment and Lotus themes by eye, the random passage by running, real taps on a phone, and the word times' accuracy by ear. The parayan's end of day was run once here, for the aside (finding 9).
