# Now

**Last Updated:** December 6, 2026

## Phase: build, nearly done

The spec ([docs/spec.md](docs/spec.md)) is approved (Dec 1). It was revised after an independent review ([answers](docs/reviews/2026-12-01-spec-review.md)). The build steps (spec section 6) are CenterEye tasks #677 to #687 in the shirdivani area. There's no deadline.

Version 1 (English) has every planned feature and runs on Nikhil's iPhone as "ShirdiVani (test)". The website is live. TestFlight hasn't started.

| Step | What | State |
|---|---|---|
| 1 (#677) | Text and transcripts: pages, units, corrections, titles | Done Dec 1: 48 readings, 6,023 units (5.33 removed later as a typing slip, 6cedbf0), 1,264 corrections, each readers' wording change read and checked (spec 4.1). Titles approved by Nikhil |
| 2 (#678) | App shell from AmritBani: look, home layout, themes, settings | Done Dec 1 (420417b). Checked by Nikhil on his iPhone. The photograph of Baba added to home after |
| 3 (#679) | The prose reader | Done Dec 1 (a3dba89; [review](docs/reviews/2026-12-01-reader-review.md)). Nikhil read chapter 11 on his iPhone |
| 4 (#680) | Avani Pandya's audio: copies, timings, R2 | Done Dec 1 (65f2d38; [review](docs/reviews/2026-12-01-timings-review.md)) |
| 5 (#681) | Chapter 11 end to end on Nikhil's iPhone | Done Dec 1 ([review](docs/reviews/2026-12-01-player-review.md)). Nikhil heard it in Avani's voice, then Sai Anand's |
| 6 (#682) | The other five voices | Done Dec 1: all six voices on R2 (288 files, checked by ETag). Lit sentences: Sai Anand 98.6% on its complete chapters, Avani 98.4%, Nergish 98.9%, Sai Deodhar 98.5%, Om Sai 99.1%, Surekha 98.7% |
| 7 (#683) | Chapter into chapter, voice picker, downloads | Done Dec 1 (c239e97; [review](docs/reviews/2026-12-01-voices-review.md)). Nikhil: "approved with 5/5 stars" |
| 8 (#684) | Parayan schedules and the random passage | Built, reviewed and fixed Dec 1 (54aa44a; [review](docs/reviews/2026-12-01-parayan-review.md)). Nikhil chose: a day counts only when its last chapter plays from the parayan screen, with Mark unread. On his iPhone; phone round 1 tests it |
| 9 (#685) | Help, About, onboarding text, favorites, share card | Built, reviewed and fixed Dec 1 (a231ea5; [review](docs/reviews/2026-12-01-step9-review.md)). On his iPhone; phone round 1 tests it. The app text waits for his one read-through |
| 10 (#686) | Website at shirdivani.app | Done Dec 1. On Cloudflare since Dec 4: files in nikhilsi/websites, folder shirdivani, published by hand (the old omsparkllc/shirdivani-site repo is archived). DNS in the OmSpark Cloudflare account, Google Analytics G-9L0F1SES4T. Landing and support text approved by Nikhil |
| 11 (#687) | Breaker pass, phone walk, TestFlight | Started Dec 1: bundle ID com.nikhilsi.ShirdiVani registered; App Store Connect record created (Apple ID 6841763619, SKU shirdivani) |

## From AmritBani (Nikhil, Dec 5: "Yes to all 1-4")

- #717 Follow off stops the highlight too; Follow on jumps back: built Dec 5 (973726b), reviewed and fixed Dec 5 ([review](docs/reviews/2026-12-05-word-highlight-review.md), with #716).
- #716 the word being read lights inside the lit sentence, with Settings' Highlight each word: built Dec 5 (73f20c7), reviewed and fixed Dec 5 (same review). Word times on 99.5% of lit sentences across the six voices (spec 4.3).
- #718 search the book by its words, from a search bar on Home: built Dec 5 (4fe1e58; spec 3.1), reviewed and fixed Dec 5 ([review](docs/reviews/2026-12-05-search-review.md)). "Shama snake" finds the four units of chapter XXIII's snake-bite story.
- #694 family voices (record someone reading, timed on the phone): plan, trial and words approved Dec 6 ([spec](docs/family-voice-spec.md)). Built Dec 6 in two parts: the pipeline's timing rules in Swift ([review](docs/reviews/2026-12-06-family-timing-review.md)), then the feature: the recording sheet, timing on the phone with Apple's recognizer, storage in iCloud backup, playing as a voice after the six, Settings' Family voices, Help and About ([review](docs/reviews/2026-12-06-family-voices-review.md)). Checked on the Simulators with a Mac transcript standing in for the recognizer; the phone checks are listed in the spec. iOS 26 or later.
- Each gets an independent review, then a phone check on Nikhil's iPhone.

## Where to pick up (Dec 5, evening)

1. A new test build on Nikhil's iPhone, when he's home (the install runs over Wi-Fi). It carries word-by-word (#716), the Follow change (#717) and search (#718). He listens to word-by-word, since only an ear can judge word timing.
2. The device check from the word highlight review ([review](docs/reviews/2026-12-05-word-highlight-review.md), finding 1): Instruments' Animation Hitches at 1x and 2x in chapter 26's long paragraph (26.35 to 26.79) while scrolling. If it hitches, the planned fix is an iOS 18+ TextRenderer path; iOS 17 keeps today's. In the same sitting, check that VoiceOver's links rotor lists a lit sentence once (finding 10).
3. Phone round 1: 14 cards, T1 to T14, built from [docs/phone-tests/round-1.json](docs/phone-tests/round-1.json). It opens on the phone at https://claude.ai/artifact/GoMuQrJmawghBFHtYj6XtP (a built page publishes from data/raw/, since the artifact tool can't attach files from ~/Downloads). Add cards for word-by-word, Follow and search before he starts, then republish. Record answers in [docs/phone-tests/results.md](docs/phone-tests/results.md), fix what fails, re-test only what changed.
4. The app text read-through. First cut the hedging lines in [docs/app-text-for-review.md](docs/app-text-for-review.md): A3's "Every change is listed in ShirdiVani's public code." and A7's "It is in the public domain." (Nikhil, Dec 1: such lines "feel like CYA"). Then send him the whole text as one page.
5. #694 family voices: built (Dec 6). Next, phone test cards for what only the iPhone can check (the spec's "Still to check on Nikhil's iPhone": the microphone in a room, real transcription and its time, the model's download, an interruption, Share and Send to Nikhil, the lock screen with a family voice, a poor recording in a Release build). Before a build with family voices goes to testers, the website's privacy page changes, in the words proposed in the spec, after Nikhil's OK.
6. #719 deep testing: built and green on the Simulators (Dec 5 and 6). Test plan in [docs/testing/test-plan.md](docs/testing/test-plan.md); UI tests in ios/ShirdiVani/ShirdiVaniUITests (walk-throughs, Apple's audit in four themes, sweeps at three text sizes); accessibility fixes from AmritBani's round and the sweeps (theme accents, headers, 44-point controls, titles that fit). AmritBani's three follow-ups (Dec 6) were checked: Downloads is whole at XXXL on iPhone and iPad (no change), and the sweep's second look at AX-XL and the pictures of flagged text are ported (test plan, "From AmritBani, after reading phase 2"). Left: the same UI tests on Nikhil's iPhone (ask him first; the phone stays unlocked and untouched), and VoiceOver by hand on a Release or TestFlight build (Debug builds read the lit unit's test value aloud).
7. Step 11: the breaker pass (an independent review of the whole app), the phone walk, then TestFlight.
   - Use a public link, as for AmritBani, so Nikhil can share it without adding emails.
   - Apple reviews the first public build.
   - Draft the tester texts for his OK in `appstore/metadata/`, as AmritBani has them: the beta description, what to test, and the message with the link.

## Decided (Nov 30 and Dec 1)

- Name and site: ShirdiVani, shirdivani.app (registered at Cloudflare).
- Read along while a human recording plays. The sentence being read is highlighted. It remembers where you stopped. It keeps playing with the phone locked.
- Parayan: 7-day saptah, Thursday to Thursday, a chapter a day, and a random passage. A day counts as read only when its last chapter plays to the end from the parayan screen, or with Mark read. Mark unread takes the latest day back (Nikhil, Dec 1).
- Audio and text in English, Hindi and Marathi, English first. No explanation or commentary.
- Human recordings only. No computer voices.
- Any text edition is fine. The recording picks the text. The words on screen must match the reader.
- Licensing is Nikhil's call.
- Six English voices, as in GitaVani and AmritBani (Nikhil, Dec 1).
- The default voice is Sai Anand Foundation's reading, the cleanest sound. Avani Pandya is the backup for Sai Anand's incomplete chapters 6, 8 and 20.
- Voice quality matters more than speed (Nikhil, Dec 1). Sources of 128 kbps or more are copied at 192 kbps.
- The spec's nine open questions take their leans (Nikhil, Dec 1: "yes to all").
- AmritBani's look and feel and home layout, without over-fixating on design.
- One picture: the 1915 photograph of Shri Sai Baba at the top of home and as the lock-screen artwork. No pictures in the chapter list or chapters.
- App icon: option E1d, Baba lifted out of the same photograph, on saffron with a clay diya before him (Nikhil, Dec 1). `design/icon/make_icon.py` remakes it.
- Public text and app text: plain facts, no hedging or cover-yourself lines (Nikhil, Dec 1).
- TestFlight through a public link (Nikhil, Dec 1).
- CarPlay works through the Now Playing controls, with no CarPlay entitlement (Nikhil, in his car, Dec 5).

## Approvals (Nikhil, Dec 1)

- Commits, pushes and testing in this repo, without stopping to ask.
- The steps Claude can't take alone: downloading the six readings, the R2 bucket and uploads, the website deploy and its DNS (done), the App Store Connect record (done), and the TestFlight upload.
- Still a check with Nikhil right before it: the App Store submission. Anything else paid needs his go.

## Notes

- Every step gets an independent review before Nikhil tests it. Findings and answers go in `docs/reviews/`.
- Phone tests follow AmritBani's pattern: `tools/phone-test/build_test_page.py docs/phone-tests/round-N.json --out ~/Downloads/shirdivani-phone-test-round-N.html`. It has one feature per section and about 13 to 15 cards a round. Card ids keep counting across rounds.
- App text for new screens gets drafted for Nikhil's OK (CenterEye writing-rules, rule 28) in `docs/app-text-for-review.md`.
- The book's summaries and closing lines join their parts with "--" on the page. The reader shows each part on its own line instead.
- Readers say "Shri Sai Satcharitra" before each chapter line. The title unit's timing has to cover it.
- A text correction that removes or adds a unit shifts the IDs after it in that chapter. Re-time that chapter for all six voices (`scripts/time_readings.py <voice>`), then `scripts/word_timings.py` (time_readings.py writes entries without word times, and the validator fails a reading with none), then rebuild and validate.
- R2: bucket shirdivani-audio (OmSpark Cloudflare account) at https://audio.shirdivani.app. Uploads use the aws profile `shirdivani-r2` (Nikhil's key; see the CenterEye pat-registry card). `python3 -I scripts/upload_audio.py --check <voice>` compares every public file with the local copy and keeps `data/audio/uploaded.json` honest. A changed copy goes under a new key, never over an old one.
- Simulator tests that play audio end with `xcrun simctl terminate <device> com.nikhilsi.ShirdiVani.debug`. On Dec 1 a test left chapters playing on Nikhil's laptop.
- Background helpers must not leave wait loops behind. A `pgrep -f` loop matches its own shell and never ends; two did on Dec 1.
- Test builds for Nikhil's iPhone (iPhone 15 Pro, UDID 00008130-001A6502269A001C, installs over Wi-Fi):
  1. Run `scripts/build_app_data.py`.
  2. Run `xcodebuild -project ios/ShirdiVani/ShirdiVani.xcodeproj -scheme ShirdiVani -configuration Debug -destination 'id=<UDID>' -derivedDataPath data/raw/build build`.
  3. Run `xcrun devicectl device install app --device <UDID> data/raw/build/Build/Products/Debug-iphoneos/ShirdiVani.app`.
- Website: files in nikhilsi/websites, folder shirdivani (~/src/gh/websites/shirdivani), on Cloudflare since Dec 4, 2026 and published by hand (see that repo's README). The old repo omsparkllc/shirdivani-site is archived. Every word on it needs Nikhil's OK. The privacy page must match what the app does.
- Mail: support@shirdivani.app works through Microsoft 365. DKIM and DMARC aren't set yet; this is a small item on the domain-registry card.
