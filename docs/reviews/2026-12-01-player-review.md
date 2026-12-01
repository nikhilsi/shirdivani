# Player review: December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given the step 5 commit (85b601f), the spec, AmritBani's player and its own player, sets, book playback, downloads and breaker reviews. It built the app, ran the tests, and played chapters on a throwaway simulator (streaming from audio.shirdivani.app, playing into the next chapter at 0.25x, 1x and 2x, a dead stream host, downloads). It edited nothing.

**Result:** 10 findings: 1 blocker, 3 should-fix, 6 nits. All 10 accepted and fixed the same day. It confirmed that AmritBani's fixes survived the copy: the two-item queue, defaultRate, .timeDomain pitch, resume only on shouldResume, the headphones-out pause, no auto-start after the end, the failure that stops the queue, and downloads at their exact sizes, excluded from backup.

**Checked before accepting:** the blocker was traced in the code by the author: ContentView saved on every background, pause() saved even when already paused, and the interruption handler saved on every call, all through a saveNow() that only checked that something was loaded. With ShirdiVani's single Continue place, each of those wrote a paused chapter's place over the reader's. The elsewhere screen state was seen on the reviewer's screenshot.

---

## Blocker

**1. A paused player overwrote the reader's Continue place.** Play chapter 11 and pause; read chapter 30, which moves Continue; the next lock, call or headphones-out put chapter 11 back.
*Answer:* Accepted. The player writes its place only while playing, including the moment playing stops: a pause from playing, an interruption that paused it, a failure mid-play, a chapter ending. A paused player writes nothing. The rule is `PlaybackLogic.writesPlace(on:isPlaying:)`, used by every save in the player. ContentView's background save and the headphones-out pause go through it, and pause() writes before it stops. A test plays the reviewer's sequence: chapter 11 paused, chapter 30 read, then a background, a call, headphones out, a second pause, a tick, a load and a jump. Continue stays at chapter 30.
*Fixed in:* PlaybackLogic.swift (writesPlace), PlaybackService.swift (savePlace, writePlace, pause, interruptions, route changes, stream failure), ContentView.swift, PlaybackLogicTests.

## Should fix

**2. A chapter screen that isn't the one playing showed a bare Play that restarted it.**
*Answer:* Accepted. AmritBani's PlayingElsewhereStrip is ported: when another chapter plays, the screen shows "Playing: *chapter line* · *title*" with Pause, and tapping the chapter's name takes the screen to the chapter playing. AmritBani's jumps counter is ported too, with the chapter the jump left: when the listener moves the player (Next, Previous, the lock screen), that chapter's screen follows even with Follow off. Checked on the simulator with Follow off as chapter 11 played into 12 (docs/phone-tests/2026-12-01-player/after-elsewhere-strip.png).
*Fixed in:* PlayingElsewhereStrip.swift (new), PlaybackService.swift (jumps, jumpedFrom), ChapterView.swift.

**3. The screen auto-locked while reading along.**
*Answer:* Accepted. AmritBani's ScreenAwake.swift is copied. A chapter screen holds it while its own chapter is loaded and playing, by its own token.
*Fixed in:* Views/Common/ScreenAwake.swift (new), ChapterView.swift.

**4. Steps 7 and 8 would trip over the place, the playlist and the item.**
*Answer:* Accepted, prepared now.
- ContinuePlace carries the voice of its seconds (optional, so old places decode). A place picks up at its seconds only in that same voice; in another voice, at its unit's start in that voice's timings. A place saved before places had a voice counts as the default voice's.
- The playlist gives each chapter its voice: the chosen one, or the default voice where the chosen one lacks it (spec 3.3). A chapter cut short or below the timing bar is left out of that voice's catalog and so falls back here. Each Item carries its voice, so it loads its own timings and shows its own reader on the lock screen.
- AppSettings has the chosen voice (nil for the default). changeVoice rebuilds the playlist from the unit playing, playing or paused as it was (AmritBani sets finding 4). When the chapter playing keeps its voice, only the chapters after it change.
- Each load carries a place target: Continue, a parayan's own place (AppSettings.parayanPlaces), or none for a random passage (spec 3.4, 3.6). The player and the reader both read and write through it.
- Tests use a two-voice catalog: the fallback, a chapter neither voice reads, canPlay, resume by seconds in the same voice and by unit in another, and an old place without a voice.
*Fixed in:* ReaderLogic.swift (ContinuePlace), PlaybackLogic.swift, AppSettings.swift, PlaybackService.swift, ChapterView.swift (placeTarget replaces movesContinue), PlaybackLogicTests.

## Nits

**5. The stall timer wasn't restarted on a load or a jump.**
*Answer:* Accepted. restartStallTimer, as in AmritBani, runs on both.
*Fixed in:* PlaybackService.swift.

**6. The spinner on the Play button was faint.**
*Answer:* Accepted. It uses the theme's onAccentColor.
*Fixed in:* PlayerBar.swift.

**7. After a seek into a dark unit, Follow left the page where it was.**
*Answer:* Accepted. The player publishes the unit playing, lit or not (NowReading.playing). Follow keeps it in view; only the highlight stays off. Checked on the simulator at 1:50 in chapter 13, inside the dark heading 13.16: the page moved to it (after-follow-dark-unit-13-16.png).
*Fixed in:* NowReading.swift, PlaybackService.swift (setTime), ChapterView.swift.

**8. Accessibility of the bar.**
*Answer:* Accepted.
- Play before the chapter is loaded is labeled "Continue" when it will pick up at a saved place.
- Start over has a 44 pt target.
- Previous and Next are dimmed while disabled.
- The problem messages and "Waiting for the internet." are announced as they appear. While the recording loads, Play's VoiceOver value is "Loading".
- New wording is in docs/app-text-for-review.md as drafts.
*Fixed in:* PlayerBar.swift, docs/app-text-for-review.md.

**9. The privacy manifest needed a file-timestamp entry.**
*Answer:* Accepted. File Timestamp with reason C617.1 is added, as AmritBani did for the same size check.
*Fixed in:* PrivacyInfo.xcprivacy.

**10. Tapping a sentence in a chapter with no timings restarted the chapter.**
*Answer:* Accepted. It shows a note above the player for 4 seconds, read out by VoiceOver: "This sentence can't be played on its own." (drafted; AmritBani says "This line has no recording."). Nothing reloads.
*Fixed in:* PlaybackService.swift (play(chapter:fromUnit:), showNote), PlayerBar.swift.

## Not checked

The phone-only parts: the lock screen and its artwork, calls, headphones, real taps (including the paused-then-read sequence of finding 1 end to end; its rule is covered by a test), CarPlay, and memory over all 48 chapters.
