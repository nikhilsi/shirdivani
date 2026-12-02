# Parayan review: December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given the step 8 commit (428ca38: the parayan schedules and the random passage), spec 2, 3.4, 3.5 and 3.6, and the earlier reviews. It checked the day splits against data/app/index.json, ran the tests, and tried a saptah day and a random passage on a throwaway simulator, which it deleted. It edited nothing.

**Result:** 7 findings: 1 blocker, 1 should-fix, 5 nits. All 7 accepted and fixed; finding 3 went to Nikhil, who chose option (b).

The reviewer confirmed these hold:
- The splits: Saptah's days hold 6, 7, 7, 6, 7, 7 and 8 readings, 48 in all, with 16-17 and 18-19 on day 3, and 43-44 and the Epilogue on day 7. Thursday to Thursday adds the Epilogue alone as day 8, and A chapter a day runs 48 days.
- Dates count from noon, so a month boundary, daylight saving, a clock change or a time zone change doesn't move them.
- No new path writes a place while the player is paused (the player review's rule).
- On the simulator, day 1 finished by playing chapter VI at 2x, in Avani Pandya's reading, from a seek near the end. A random passage moved neither Continue nor the parayan's place.

**After the fixes:** 116 Swift tests pass (13 new) and so do the 54 Python tests. The validator passes. The simulator and generic iPhone builds have no warnings. Simulator checks are on the booted iPhone 17 Pro simulator, muted, with the app stopped afterwards. Screenshots are in [docs/phone-tests/2026-12-01-parayan-fixes](../phone-tests/2026-12-01-parayan-fixes/).

---

## Blocker

**1. The chapter screen's Play controlled whatever play had that chapter loaded, whichever place it wrote.** `isLoaded` compared only the chapter. Four cases followed:
- A paused Continue play resumed under a parayan day, running past the day and moving Continue.
- A parayan play resumed from the chapter list.
- On Thursday to Thursday, a detached play of the Epilogue resumed on day 8 and never finished day 8.
- After a day ended, Play replayed the last reading under the parayan's target, writing its place into a reading that wasn't today's.

*Answer:* Accepted. A chapter screen counts the loaded play as its own only when three things hold. The play is on this chapter, it hasn't finished, and its place target matches the screen's own, as `ParayanLogic.play(from:)` resolves it (a parayan reading that isn't today's any more resolves to a play that writes no place). Otherwise the screen shows the playing-elsewhere strip when the other play is playing, and its Play and its sentences start the screen's own play.
- `playChapter` and `play(chapter:fromUnit:)` use the same check, so the bar and a tapped sentence agree.
- A screen follows the player into the next chapter only when it's the screen's own play, so a Continue play no longer takes a parayan day's screen along.
- `finished` is now observed, so the screens see a play end.

Tests: one for each of the reviewer's cases, plus the screen's own play and detaching.

On the simulator:
- A Continue play paused in chapter I, then day 1's chapter I opened: the screen doesn't count it as loaded (Previous and Next disabled, no position), so Play starts the parayan's play (01).
- The same, with the Continue play still playing: the strip shows "Playing: Chapter I" with Pause (02).
- A parayan play paused in chapter XIV, then XIV opened from the chapter list: not loaded (03).
- Day 1's last reading played to its end: the day counts, and the finished play no longer belongs to the screen (04).

The Thursday day 7 Mark read case needs a tap, so it's covered by its unit test only.

*Fixed in:* ParayanLogic.swift (`controlsLoadedPlay`, `detached`), PlaybackService.swift (`isLoaded`, `playChapter`, `play(chapter:fromUnit:)`, `detach`, observed `finished`), ChapterView.swift (`isLoaded` and following), ParayanLogicTests.

## Should fix

**2. Offline, the random passage usually failed.** It drew from every chapter, downloaded or not.
*Answer:* Accepted. Without the internet it picks only among chapters whose recording, in the voice that would play it, is on the phone. When there are none, the Random passage row says "No chapter is on this iPhone to play without the internet." for 5 seconds, and VoiceOver reads it out. The app already watched the network with the system's NWPathMonitor in DownloadsView. PlaybackService now keeps one too, so nothing new is added.

On the simulator, with `-SVOffline`:
- Every pick was a chapter on the phone.
- With the downloaded test audio cleared, the row showed the note (07).
- Online, the pick still comes from the whole book.

The first `-SVOffline` aid stopped the monitor after starting it, and its first report then said online; the aid now never starts it.
*Fixed in:* ParayanLogic.swift (`passageReadings`), PlaybackService.swift (`playRandomPassage`, the network monitor), ContentView.swift, HomeView.swift, ParayanLogicTests.

## Nits

**3. A day counted as done from its last reading alone,** however that reading was reached, with no undo.
*Answer:* Nikhil chose (b), Dec 1.
- A day counts done by playing only when its last reading finishes in the parayan's own play, started from the parayan screen (its place target). A chapter opened from the chapter list, Continue or a random passage never finishes a day. Finding 1's fix closes the way a chapter-list screen could resume a parayan play.
- The most recent day done, by play or by Mark read, has "Mark Day *n* unread" under it on the parayan screen. It asks first, then today goes back one day. The parayan's place stays as it is. A play of the parayan loaded at the time stops writing its place, as after Mark read.

Spec 3.5 says the same. Tests cover:
- A day completing only from the parayan's own play.
- Undo after a play.
- Undo after Mark read, on a finished parayan.
- Undo stopping at day 1.

On the simulator: the row under day 1 of a chapter-a-day (06). The confirmation needs a tap.

The option not taken was (a): keep the spec's first words.
*Fixed in:* ParayanLogic.swift (`dayEnded(_:target:…)`, `undoLastDay`, `lastDayDone`), PlaybackService.swift (`reachedEnd`), AppSettings.swift (`undoParayanDay`), ParayanView.swift (the row and its confirmation), docs/spec.md 3.5, ParayanLogicTests.

**4. There was no sign that a day finished.**
*Answer:* Accepted. When a day finishes by playing, "Day *n* is read." shows above the player through `showNote`, which VoiceOver reads out. On the simulator: "Day 1 is read." after chapter VI ended (04).
*Fixed in:* PlaybackService.swift (`reachedEnd`).

**5. "Today:" could carry a date that isn't today.**
*Answer:* Accepted. The heading says "Today: Day *n* · *date*" only when that day's date is today. Otherwise it gives the day and its own date: a slipped day, a future start, or a day reached early. On the simulator:
- Thursday to Thursday on Tuesday, Dec 1 reads "Day 8 · Thursday, Dec 3" (05).
- An on-time chapter-a-day reads "Today: Day 2 · Tuesday, Dec 1" (06).

*Fixed in:* ParayanLogic.swift (`isOnItsDate`), ParayanView.swift, ParayanLogicTests.

**6. The random passage leaned toward chapter XXXIX** and its one-line exchanges.
*Answer:* Accepted. A paragraph needs at least 12 words across its sentences to start a passage (`passageMinimumWords`), and the pick stays even among the rest. In the built book the rule leaves 622 of the 659 starts, every reading keeps some, and XXXIX drops from 59 starts (9.0%) to 28 (4.5%). Spec 3.6 states the rule.
*Fixed in:* ParayanLogic.swift (`passageStarts`), docs/spec.md 3.6, ParayanLogicTests.

**7. The home row said "plays it"; the first tap decoded 96 files on the main thread.**
*Answer:* Accepted.
- The row now says "Opens the book at a random paragraph and plays from there.", matching spec 3.6 and Help H9.
- The decoding moved off the main thread: `DataService.preload` decodes the chapters and timings not cached yet in a detached task, then caches them. Random passage awaits it, and a second tap meanwhile does nothing.
- On the simulator, a tap took 90 to 125 ms to start playing, all off the main thread except the cache merge and the player setup. That was measured on launches where nothing was cached, so it's the first-tap cost.

*Fixed in:* DataService.swift (`preload`), PlaybackService.swift, ContentView.swift, HomeView.swift.

---

## Test aids added (debug builds only)

- `-SVOffline YES` acts as if there were no internet.
- `-SVPauseAfter <seconds>` and `-SVOpenAfter <seconds>:<screen>` follow `-SVPlay` or `-SVParayanPlay`, for screens that share a chapter with another play.
- The random passage's test print gives the time taken, whether the app thinks it's online, and the readings on the phone.
