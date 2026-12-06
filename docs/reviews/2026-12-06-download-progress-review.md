# Download progress review: December 6, 2026

**Reviewer:** an independent agent (Claude Opus), cold, given commit b8038cb (phone test T13: the Downloads row's "Downloading: x of y" counts bytes still arriving, not only finished files). It was asked to hunt for bugs in the counting: double counts, races between the session's queue and the main queue, relaunch, Stop and Remove, shared files and memory. It read the commit and the whole of each file it touches, ran the logic tests, and built for the Simulator. It used no Simulator and edited nothing.

**Result:** no must-fix, 1 should-fix, 3 nits. The should-fix came before this change: Stop could miss a book's tasks still being made. Findings 1, 3 and 4 are fixed. Finding 2 is answered and not changed.

**Checked and fine (reviewer):**
- A file never counts twice. Each file counts from the phone or from the most any running task has received, never both. This holds for a file the play-ahead downloader lands during a book's download, for two tasks for one file (a relaunch), and for a file that landed while its task's last report was still on the way.
- The order on the main queue is safe. The session's queue runs one call at a time, and `getAllTasks` answers on it too. A report that includes a task always reaches the main queue before that task's file does, and the delegate drops the task before handing the file over. A stale listing can't bring a finished task back (`bulkDone`). A listing that drops a task before its file is placed makes the true count dip, and the row holds what it showed until the file lands.
- Bytes received are cleared when a file lands (before the stopped-task check, so that path clears too), when a task ends or fails, on Stop and Remove, at the launch clean-up, and on every rebuild of the queue. A stopped task's late report is dropped.
- Memory: the store keeps bytes only for tasks still queued, the delegate only for tasks running (each cancel also reports its end), and the row's last figure once per voice. At most four reports a second reach the main queue.
- Never back, never past: the last figure is cleared only when a download starts, is stopped or removed, or ends. The row can't drop out of Downloading in mid-download, as the queue is rebuilt and published in one turn of the main queue.
- Shared files: Sai Anand Foundation's chapters VI, VIII and XX count once in each row that asks for them, and Stop and Remove never touch a file another request still needs.
- Relaunch: the listing brings each running task's count so far, and later reports take the larger count. A file that landed while the app was closed arrives before or after the listing, and both orders are safe. R2 sends the recordings with no content encoding, at the catalog's size (a HEAD of avani/1.m4a), so bytes received compare directly with file sizes.
- Concurrency: the delegate's lock (`OSAllocatedUnfairLock`, with a Sendable state) suits a Sendable delegate, and it's only ever taken on the session's queue. The figure the row keeps isn't observed, so writing it while the screen is drawn is safe, and drawing twice gives the same figure.
- Unchanged: Wi-Fi only, the free-space check, Stop and Remove, the play-ahead handover, the size and sha1 checks, the backup exclusion. The two lines keep their localized keys, so no new words are on screen.

**Before the review,** on a throwaway iPhone 17 Simulator (iOS 27.2) with the Debug build of b8038cb, Avani Pandya's whole book from audio.shirdivani.app (public reads, muted, nothing written to R2). Screenshots are in [docs/phone-tests/2026-12-06-download-progress](../phone-tests/2026-12-06-download-progress/).
- Read every 5 seconds, the line went 5.9, 18.5, 34.7, 49.8, 65.5, 90.6, 106.2, 123.7, 140.5, 154, 174.7, 191.1, 204.5 and 211 MB of 745.6 MB, never back ([1](../phone-tests/2026-12-06-download-progress/1-avani-10s-18.5mb.png), [2](../phone-tests/2026-12-06-download-progress/2-avani-30s-90.6mb.png), [3](../phone-tests/2026-12-06-download-progress/3-avani-60s-191.1mb.png)). No file landed in those 75 seconds, so the old line would have read zero all the while: the shape of T13's "59 MB for a long time".
- Stopped at 75 seconds: the row went back to Download with nothing on the phone, and the saved request was cleared ([4](../phone-tests/2026-12-06-download-progress/4-avani-stopped-nothing-landed.png)).
- Relaunch: started again from nothing, the app was ended at 20 seconds at 120.2 MB ([5](../phone-tests/2026-12-06-download-progress/5-relaunch-20s-120.2mb-before-the-app-ends.png)). Opened again 10 seconds later, the row read 190.7 MB within a second, as the session had carried on ([6](../phone-tests/2026-12-06-download-progress/6-relaunch-reopened-1s-190.7mb.png)), then 193.7, 203.3 and 215.2 MB. Stopped (by the launch aid, which asks for the book again and stops it 4 seconds later), it showed the six short chapters that had landed, "79.1 MB of 745.6 MB on this iPhone" ([7](../phone-tests/2026-12-06-download-progress/7-relaunch-stopped-79.1mb-landed.png)). They were deleted, the app ended, and the Simulator deleted afterwards.

**After the fixes:** Findings 1, 3 and 4 fixed (75c0c3c, and the Stop fix after it); finding 2 answered. On the fixed build in a throwaway iPhone 17 Simulator (iOS 27.2), downloading Avani Pandya's book from audio.shirdivani.app: the line read 33 MB of 745.6 MB at 10 seconds with no file landed yet (the old line would have read zero), and Stop at 20 seconds left the row at Download. 171 logic tests and 74 Python tests pass; 12 of 12 UI tests passed on b8038cb.

---

## Should fix

**4. Stop could miss a book's tasks still being made.** Download makes the book's tasks off the main queue and records them on it afterwards. Stop cancels by file from a listing of the session's tasks. If Stop came while the tasks were still being made, the listing missed the ones made after it: they weren't cancelled, were recorded as running, downloaded in full and were put in place, while the row showed Download because the voice's request was gone. The way to hit it is a quick second tap where Download becomes Stop. This came before this change; AmritBani has the same code. The reviewer also noted that Stop's listing only marks the tasks it finds as done, without taking them off the running list; today that leaves a cancelled task counted as queued until its end is reported.

*Answer:* Accepted. Each Download call is numbered, and a file whose task is being made remembers which call is making it. When the tasks are recorded, one whose file was stopped since, or started again by a later call, is cancelled and marked done instead. Stop already forgets the files being made, so nothing else changes. With that, a task can't be recorded after Stop, so the listing's tasks are never on the running list either. On the fixed build, a Stop on the next main-queue turn after Download left no file on the phone after 60 seconds. The old build gave the same 0 in that test, so the Simulator's window is narrower than one main-queue turn; the fix closes the race in the code either way.

*Fixed in:* DownloadStore.swift (`starting` keeps the call's number, `downloadAll`, `stopAll`'s comment).

## Nits

**1. Two comments said more than the code.** `DownloadProgress.bytes` said the result is never less than `shown`, but the book's size wins when `shown` is larger, as a test asserts. The delegate's `sentAt` was "when the store last heard"; it's when the delegate last sent.

*Answer:* Accepted. They say "never less than `shown` (up to the book's size)" and "when they were last sent to the store".

*Fixed in:* AudioData.swift, DownloadStore.swift.

**2. The throttle sends at the start of each quarter second and holds the rest.** Bytes that arrive less than 250 ms after a send wait for the next report. If transfers then pause (Wi-Fi lost), "Waiting for Wi-Fi: x of y" shows up to about a quarter second of transfer less than arrived, until transfers resume or the app opens again. The reviewer suggested no change.

*Answer:* Not changed. While a book downloads, reports come many times a second, so the next send is never far off. When transfers pause the line is still, a few MB short at most and never past the truth, and a file that lands counts in full from the phone. A send after each held report would need a timer off the session's queue for a figure no one can see move.

**3. The store's merge had no tests, and neither does a book that lists a file twice.** The tests covered only `DownloadProgress.bytes`. The store's own rules, keeping only tasks still queued and never lowering a task's count, weren't reached, since DownloadStore.swift isn't in the test package. The rule counts a file listed twice once, but the row's total (`Group.total`) doesn't, so the line would stop short of the total. No book lists a file twice today (the reviewer checked all six: 48 entries, 48 files each).

*Answer:* Accepted for the merge: it is now `DownloadProgress.merge`, which the store uses for the session's reports and the launch listing alike, with three tests: a stopped task's late report is dropped, a listing older than the last report doesn't lower a task, and a task no longer running is forgotten. Not changed for a file listed twice: a book takes one recording per chapter, and each is the copy made for that voice and chapter (`write_audio_catalog.py`), so none repeats today. Nothing checks for it, though. If one did repeat, the line would stop that file's size short of the total while downloading, never past it, and the row would still say "On this iPhone" once every file landed.

*Fixed in:* AudioData.swift (`DownloadProgress.merge`), DownloadStore.swift (`receiving`, `refreshQueued`), VoiceChoiceTests (three tests).
