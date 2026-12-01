# Voices review: December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given the step 7 commit (6d25f92: the voice picker and whole-voice downloads), the spec, AmritBani's downloads, sets and breaker reviews, and its own player review. It built the app, ran the tests, compared every catalog file's public ETag on R2 with the local copy's MD5, and tested Downloads on a throwaway simulator, which it deleted. It edited nothing.

**Result:** 10 findings: 2 blockers, 4 should-fix, 4 nits. All 10 accepted. Nine are fixed; for one part of finding 7 the answer is that the overlap is real and stays. The reviewer confirmed that the downloads review's fixes survived: the queue kept by task, a late report dropped, tasks made off the main thread, the free-space check, Waiting for Wi-Fi, the early completion. It also confirmed the exact-size check, the backup exclusion, the fallback note with no voice chosen, and the player review's rule that only a playing player writes the place. All 141 catalog files on R2 matched their local copies byte for byte.

**Checked before accepting:** the two blockers were traced in the code. Sai Anand Foundation's whole book really does include Avani Pandya's chapters VI, VIII and XX (48.3 MB), and `removeAll` and `stopAll` acted on every file in a row. The privacy manifest listed only UserDefaults and File Timestamp, while `DownloadStore.freeBytes` reads the disk-space API.

**After the fixes:** 77 Swift tests and 54 Python tests pass. The simulator and iPhone builds have no warnings. All six voices are on R2, and `upload_audio.py --check` passed all 288 copies by status, size and ETag; the catalog now lists six voices. On a throwaway simulator, since deleted, with screenshots in [docs/phone-tests/2026-12-01-voices-fixes](../phone-tests/2026-12-01-voices-fixes/):
- Downloads with Sai Anand's whole book on the phone.
- Avani's download started alone, running, stopped, and then complete, with all 48 files landed and each one matching the catalog's size and sha1.
- The finding 3 example played out.
- A voice change in mid-chapter.
- The voice list and About.

Playback in these tests was muted, and the app was stopped after each one.

---

## Blockers

**1. Removing or stopping one voice broke another voice's download.** Removing Avani deleted chapters VI, VIII and XX from Sai Anand's whole book; starting only Avani's download made Sai Anand's row say "Downloading" with its own Stop, which cancelled Avani's files.
*Answer:* Accepted. A voice's download is now a request by voice, kept across launches (UserDefaults, as the background session keeps its tasks), and it ends when none of its files is still downloading.
- A row says Downloading and offers Stop only for the voice that asked.
- Stop cancels the files that voice asked for, less those another request still needs.
- Remove deletes the voice's files on the phone, less those another voice's book needs while that book is wholly on the phone or still downloading. The row offers Remove only when something would go.
- The rule is `SharedDownloads` in AudioData.swift, with five tests.

On the simulator:
- With Sai Anand's whole book planted, the Avani row shows "48.3 MB of 745.6 MB on this iPhone" with Download and no Remove (downloads-saianand-whole.png).
- With only Avani's download started, Sai Anand's row says Download, not Downloading (downloads-avani-running.png). After Stop, neither row is downloading and the saved request is cleared (downloads-avani-stopped.png).
- With Avani's book complete, Sai Anand's row counts the shared 48.3 MB and has no Remove (downloads-avani-landed.png).

*Fixed in:* AudioData.swift (SharedDownloads), DownloadStore.swift (requests, isDownloading, downloadAll by voice, stop, remove), DownloadsView.swift, VoiceChoiceTests.

**2. The privacy manifest didn't declare the disk-space API** (ITMS-91053: App Store Connect refuses the upload, as in AmritBani's breaker pass).
*Answer:* Accepted. `NSPrivacyAccessedAPICategoryDiskSpace` with E174.1 (checking for room before writing) and 85F4.1 (showing free space to the listener). Checked in the built app's bundle.
*Fixed in:* PrivacyInfo.xcprivacy.

## Should fix

**3. After a voice change, chapters already played kept the old voice.** Play chapter V in Sai Anand into VI (Avani's), choose Avani, press Previous: chapter V played in Sai Anand under a stale note.
*Answer:* Accepted. A voice change rebuilds the whole playlist, from its first chapter, in the voice chosen now, and finds the chapter playing in it. Replayed on the simulator with launch aids for the voice change and Previous: chapter VI played in Avani's reading with its note (ch6-before-voice-change.png). After choosing Avani and Previous, chapter V plays at 24:32, which is Avani's recording; Sai Anand's is 22:33. No note shows (ch5-after-voice-change-previous.png).
*Fixed in:* PlaybackService.swift (changeVoice, playlistItems), ContentView.swift (DEBUG launch aids).

**4. A voice change brought back two problems AmritBani fixed:** it downloaded ahead even when paused, and always re-queued the next chapter.
*Answer:* Accepted. AmritBani's replacePlaylist rules are followed. Downloads ahead happen only while playing. When the chapter playing keeps its recording, the next chapter is queued again only when its recording changed and our item is still in the player. When the chapter changes recording, it carries on from the unit playing, playing or paused as it was. `load` lost its autoplay path; every load plays. Mid-chapter on the simulator, Sai Anand to Surekha Pandurangan in chapter XI: the same sentence stays lit, now at 4:36 in Surekha's recording (ch11-saianand-before.png, ch11-surekha-after.png).
*Fixed in:* PlaybackService.swift.

**5. `uploaded.json` could stay stale, and the R2 check was weaker than its docstring.**
*Answer:* Accepted, all four parts.
- A voice with any problem is now taken out of uploaded.json, not left in.
- Every check, upload or `--check`, compares the public ETag with the copy's MD5 (or its 8 MB multipart ETag) as well as status and size. `--check` uploads nothing. It does bring uploaded.json up to date, and the docstring now says so, since the record is what the catalog trusts.
- An object already at a key with another sha1 is refused, not overwritten: a changed copy goes under a new folder.
- The app keeps a download only when its size and the catalog's sha1 match. The sha1 is now decoded from the catalog and carried in each background task's description. It is checked off the main thread: the background session's delegate runs on its own queue, sets a checked file aside, and hands it to the store on the main queue in order. A file already on the phone still counts by its size. With the refusal above, a changed copy always arrives under a new path, and the launch clean-up removes the old one.

Tests cover the ETags and the record. All 288 copies passed the new check.
*Fixed in:* upload_audio.py, test_upload_audio.py (new), AudioData.swift (sha1), DownloadStore.swift (isWhole, the delegate).

**6. A whole-voice download skipped the file the play-ahead downloader was fetching,** so moving to another chapter could leave the book a chapter short.
*Answer:* Accepted. The background session now takes over that file. A whole-voice download queues every file not on the phone and not already queued. Any of them waiting in the play-ahead queue is dropped from it, and the one the play-ahead downloader is fetching is cancelled there.
*Fixed in:* DownloadStore.swift (downloadAll).

## Nits

**7. Sizes were counted twice.**
*Answer:* Accepted for the free-space check: what a download needs now leaves out files already queued, which are counted once, in what's queued. Not changed for the rows' totals. Each row's "The whole book" is what that voice needs on the phone, and two books really do share Avani's VI, VIII and XX, so the rows aren't meant to add up. The rows' stored counts are right too: a shared file on the phone counts toward both books, because both play it.
*Fixed in:* DownloadsView.swift (start).

**8. The new app text was uneven.**
*Answer:* Accepted.
- Each voice now has a reading phrase in the catalog, such as "Avani Pandya's reading", "the Sai Anand Foundation's reading" and "the Om Sai SatCharitra reading". The fill-in line, the note under the player, the remove dialog, the not-enough-space alert and the VoiceOver labels all use it.
- The picker numbers chapters as the chapter lines do: "Chapters VI, VIII and XX play in Avani Pandya's reading."
- About's Readers section is built from the catalog, each voice with its credit, so it never names a reader or a count the app doesn't have. Help H7 (not built yet) no longer says six.
- docs/app-text-for-review.md and the example in spec 3.3 are updated.

*Fixed in:* write_audio_catalog.py (READINGS), AudioData.swift (reading, readingName), PlaybackLogic.swift (fillInLine, numeral), PlaybackService.swift, DownloadsView.swift, AboutView.swift, ContentView.swift.

**9. Accessibility:** the Downloads buttons didn't name their voice, and Voice had no hint.
*Answer:* Accepted. VoiceOver now hears "Download *the reading*", "Stop downloading *the reading*" and "Remove *the reading*". Voice under the player has the hint "Opens the voice list".
*Fixed in:* DownloadsView.swift, PlayerBar.swift.

**10. The launch clean-up left empty folders behind.**
*Answer:* Accepted. After removing unlisted files, it removes the folders left empty, deepest first, never the root. On the simulator it removed a planted `old/1.m4a` with its folder, and an empty `stale/deeper/`. A test covers it.
*Fixed in:* PlaybackLogic.swift (emptyFolders), DownloadStore.swift (removeUnlisted), VoiceChoiceTests.

## Seen along the way, not a finding

The background session downloads a voice's 48 files all at once, so on the simulator the first file landed only after about 3.5 minutes, near the end of the whole book. That's how step 7 already worked: it queues every file at once, as AmritBani's code does. A listener who stops partway keeps nothing from that run. Worth a look in the breaker pass (step 11): fewer files at a time would make a stopped download keep what it finished.
