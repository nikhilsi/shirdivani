# Random passage review: December 6, 2026

**Reviewer:** an independent agent (Claude Opus), cold, given commit ce91002 (a random passage reads its one paragraph and stops, paused, at its end; Nikhil, Dec 6) and the seven rules Nikhil agreed for it. It read the commit, spec 3.3 to 3.6, the parayan and player reviews, and the whole of PlaybackService, ParayanLogic, PlaybackLogic, ChapterView and PlayerBar. It ran the logic and pipeline tests, built Debug and Release, timed the player's boundary call on the Mac, and played passages on its own iPhone 17 Simulator (iOS 27.2), muted, from data/raw/copies, deleted after. It edited nothing.

**Result:** no must-fix, 3 should-fix, 7 nits. All 10 fixed or answered: findings 1, 2, 3, 4 and 6 to 10 are fixed; finding 5 is answered in the spec. Two more points go to Nikhil (below).

**Checked and fine (reviewer):**
- Every path that moves or reloads the player keeps or ends the stop as the rules say. A new play, another chapter (Next and Previous chapter, the headphones' and lock screen's track commands, Next or Previous sentence across a chapter), a seek (the slider, the 15-second skips, VoiceOver's adjust, lock screen scrubbing, Next or Previous sentence inside the chapter) and Play after the stop all end it. Pause, headphones out and an interruption keep it, and an interruption's end resumes with it. A voice change rebuilds it in the new voice's timings. A stream failure keeps it, and the retry stops at the same place.
- The boundary observer can't fire in another chapter: every chapter change clears the stop first, which removes it, and the call checks the chapter too. A call already queued when the stop is cleared does nothing.
- Measured on the Mac with the same recording (saianand/35.m4a), muted: the boundary call comes 0.1 to 0.2 ms past the stop, at 1x and 2x. The 0.1-second clock then reports once more at the stop, right after the pause; that is the report the stopped check drops, and without it 35.123 would light. A clock report past the stop that comes before the boundary call stops the play instead of moving the clock, so the next sentence never lights and Follow has nothing to scroll to. Each of the four parts (the boundary call, the clock's fallback, the rest point and the stopped check) is needed.
- No place moves: the stop's pause and every later play from the passage's screen write to no place. The player review's finding 1 (a paused player writes nothing) and the parayan review's finding 1 (a screen controls only its own play) still hold.
- The debug aid and its log are in debug builds only: a Release build succeeds and its binary has neither string.
- The approved words are on Home and in Help exactly, and in docs/app-text-for-review.md.
- In the built book, over 3702 passage paragraphs in every voice: the next unit never starts before the stop (3398 start at it, 304 after it), the rest point is always on the paragraph's own unit, no paragraph mixes kinds, and the closest any stop comes to its recording's end is 2.6 seconds.
- Rule 7: not reusing the parayan's stop is right. That stop ends the playlist, which finishes the play: nothing lit, the clock back to 0, the place cleared, and no screen owning the play. That breaks rules 2 and 3, and a playlist can't end mid-chapter.
- The rule chosen for a tap inside the paragraph (it reads to the paragraph's end again, before or after the stop) is sound: it serves "so it can be read again", as Pause and Play keeping the stop do.
- Nothing to remove as over-engineering. The kind check in `passageParagraph` and the "recording ended first" path are defensive only.

**For Nikhil, not changed:**
- Previous sentence is the natural "say that again" button, but under rule 5 it ends the stop, while tapping the same sentence keeps it. So after the stop, Previous and then Play runs on into the next paragraph. A tap on the sentence reads it again and stops.
- Nothing announces the stop. With the phone locked or with VoiceOver, the reading just ends. A spoken note, as a parayan day's "Day *n* is read." has, would need words he approves.

**Before the review,** on a throwaway iPhone 17 Simulator (iOS 27.2), the Debug build, muted, recordings from data/raw/copies: seed 719 picks chapter XXXV's Insomnia Case, 35.113 to 35.122 (71 seconds). Played from 5 seconds before its end, it stopped at 698.29 with 35.122 lit and the heading 35.123 dark, paused, its playlist kept. All twelve walk-throughs passed, and so did testSweep and testThemes; 191 logic tests and 75 pipeline tests passed.

**After the fixes:** on the same Simulator, all twelve walk-throughs pass, and testRandomPassageWithASeed now fails on a build that stops 3 seconds early (the position reads 11:35, not 11:38) and on one where a tap inside the paragraph ends the stop. 192 logic tests and 75 pipeline tests pass. The reviewer's own runs: seed 55 (a dark last unit) stopped at 141.79 with nothing lit; seed 151 (a last unit timed at no length) stopped at 506.65 with 35.85 lit; seed 719 at 2x stopped as at 1x.

---

## Should fix

**1. The rules for what keeps or ends the stop had no test.** The logic tests covered only where the stop is (`passageParagraph`), and the walk-through only the stop and Play after it. Pause and Play keeping it, a tap inside before or after the stop, a tap outside, a seek, Next and Previous, and the voice change could all regress with every test passing.

*Answer:* Accepted. The tap's rule is now `ParayanLogic.tapKeepsPassage`, with a test: one of the paragraph's sentences keeps the stop; a sentence of a later paragraph, the same unit ID in another chapter, and a dark last sentence whose play starts past the stop end it. The walk-through now pauses and plays again before the stop and checks it still stops at its end, then taps the paragraph's last sentence after the stop and checks it reads it again and stops at 11:38 again. A build where a tap inside ends the stop fails it. The rest (a seek, Next, Previous, another chapter, a new play, Play after the stop) is one line at each of PlaybackService's entry points, which the test package can't compile (AVFoundation); the walk-through covers Play after the stop, and the reviewer traced the others by reading.

*Fixed in:* ParayanLogic.swift (`tapKeepsPassage`), PlaybackService.swift (`play(chapter:fromUnit:target:)` uses it), ParayanLogicTests (`testATapInsideThePassagesParagraphKeepsItsStop`), WalkThroughTests (`testRandomPassageWithASeed`).

**2. The walk-through couldn't fail on an early stop.** With `-SVPassageNearEnd 8` the play starts inside 35.122 (682.74 to 698.34). Any stop in the last 8 seconds passed: the label turns to Play, 35.122 is lit, and it stays.

*Answer:* Accepted. After the stop, the test checks the Position slider reads 11:38 (698.29 seconds, where the clock rests). With the stop moved 3 seconds early it fails on "11:35".

*Fixed in:* WalkThroughTests (`testRandomPassageWithASeed`).

**3. A favorite's or search result's screen inherited the stop.** A favorite opened in the passage's chapter plays for no place too, so the player counts the passage's play as the favorite screen's. If the favorite's sentence is inside the passage's paragraph, its Play or a tapped sentence kept the stop, and the favorite's play stopped at the paragraph's end; the same favorite opened with nothing loaded plays on. A likely way there: keep a sentence of the passage in Favorites, then open it from the heart.

*Answer:* Accepted. A favorite's or search result's screen ends any passage's stop before its Play or a tapped sentence (`endPassageStop`), so its play runs on as a favorite's does. The passage's own screen is the only one with no mark, so nothing changes there. Spec 3.6 says so.

*Fixed in:* PlaybackService.swift (`endPassageStop`), ChapterView.swift (`play()` and the tap handler), docs/spec.md 3.6.

## Nits

**4. A voice change could leave a live stop behind the clock.** If the unit playing is the paragraph's last and is dark in the new voice, the play resumed at the next lit unit, past the stop, so the boundary was never crossed. Paused, the next paragraph showed lit and Follow scrolled to it; on Play, the clock's fallback snapped back to the paragraph's end and paused.

*Answer:* Accepted. When the new voice would resume at or past the stop, it resumes at the paragraph's end, where the stop then comes at once. Rare; read, not run.

*Fixed in:* PlaybackService.swift (`changeVoice`).

**5. A tap on a dark sentence inside the paragraph counts as outside when the next lit unit is past the paragraph.** A tap on a dark sentence plays from the next lit one, so a tap on the paragraph's dark last sentence plays on with no stop. 9 of the 622 default-voice passages end in a dark unit. Spec 3.6 didn't say so.

*Answer:* Kept, and said in spec 3.6. Playing a dark sentence from its own start would be a second rule for taps, for nine paragraphs, where the reading of that sentence failed its timing check anyway. `tapKeepsPassage`'s test covers the case.

*Fixed in:* docs/spec.md 3.6.

**6. Spec 3.6 said the last sentence stays lit.** Not for the 9 default-voice passages with a dark last unit (nothing is lit; seed 55, run) or 35.81 to 35.86, whose last unit is timed at no length (35.85 stays lit; seed 151, run). The behavior is right; the words weren't.

*Answer:* Accepted. It says nothing after the paragraph is lit; its last sentence stays lit, nothing when that one is dark, and the one before it when it's timed at no length.

*Fixed in:* docs/spec.md 3.6.

**7. Spec 3.6 named Start over among the plays from the passage's screen.** That screen never shows it: the player shows Start over only beside a place to continue from, and a random passage has none.

*Answer:* Accepted. Taken out.

*Fixed in:* docs/spec.md 3.6.

**8. A comment in ParayanLogic was stale:** a parayan reading that isn't today's "plays again as a random passage plays: on through the book".

*Answer:* Accepted. It plays "as a play for no place does".

*Fixed in:* ParayanLogic.swift (`play(from:)`).

**9. A logic test claimed what it can't check:** that the player stops if the recording ends first. That path is in PlaybackService, untested, and unreachable with today's data.

*Answer:* Accepted. The comment now says where that path is and that no passage comes within 2.6 seconds of its recording's end, so it never runs today. The built-book test asserts every stop is inside its recording.

*Fixed in:* ParayanLogicTests (`testAOneParagraphChapterStopsAtItsEnd`).

**10. The test plan said seven new logic tests but named six.**

*Answer:* Accepted. With finding 1's test there are eight, and it names all eight.

*Fixed in:* docs/testing/test-plan.md.
