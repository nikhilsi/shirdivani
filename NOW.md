# Now

**Last Updated:** December 1, 2026

## Phase: build

The spec ([docs/spec.md](docs/spec.md)) is approved (Dec 1). It was revised after an independent review ([answers](docs/reviews/2026-12-01-spec-review.md)). The build steps (spec section 6) are CenterEye tasks #677 to #687 in the shirdivani area. There's no deadline.

| Step | What | State |
|---|---|---|
| 1 (#677) | Text and transcripts: pages, units, corrections, titles | Done Dec 1: 48 readings, 6,024 units, all 291 files transcribed, 1,122 readers' wording changes read and checked one by one (spec 4.1). Titles approved by Nikhil |
| 2 (#678) | App shell from AmritBani: look, home layout, themes, settings | Done Dec 1 (420417b), 4 tests pass. Checked by Nikhil on his iPhone ("looking good"). The photograph of Baba added to home after |
| 3 (#679) | The prose reader | Done Dec 1 (a3dba89; reviewed, [answers](docs/reviews/2026-12-01-reader-review.md)). Nikhil read chapter 11 on his iPhone ("yes good") |
| 4 (#680) | Avani Pandya's audio: copies, timings, R2 | Done Dec 1: 48 copies (AAC 128 kbps, -18 LUFS) on R2 at audio.shirdivani.app; timings 98.4% lit after their review (65f2d38; [answers](docs/reviews/2026-12-01-timings-review.md)) |
| 5 (#681) | Chapter 11 end to end on Nikhil's iPhone | Done Dec 1: player reviewed and fixed ([answers](docs/reviews/2026-12-01-player-review.md)). Nikhil heard chapter 11 in step in Avani's voice and then in Sai Anand's, the new default ("yes good") |
| 6 (#682) | The other five voices | Done Dec 1: all six voices on R2 (288 files checked by ETag). Timings: Sai Anand 98.6% on its complete chapters, Nergish 98.9%, Sai Deodhar 98.5%, Om Sai 99.1%, Surekha 98.7% (her takes and cuts in data/audio/source-edits.json) |
| 7 (#683) | The whole book: chapter into chapter, voice picker, downloads, CarPlay check | Done Dec 1: Nikhil approved (5/5). The CarPlay check moved to step 11's phone walk |
| 8 (#684) | Parayan schedules and the random passage | Built, reviewed and fixed Dec 1 (54aa44a; [answers](docs/reviews/2026-12-01-parayan-review.md)). Nikhil chose (b): a day counts only from the parayan screen, with Mark unread. On his iPhone, waiting for his look |
| 9 (#685) | Help, About, onboarding text, favorites, share card | Built, reviewed and fixed Dec 1 (a231ea5; [answers](docs/reviews/2026-12-01-step9-review.md)). On his iPhone. Left: Nikhil reads all app text once (docs/app-text-for-review.md); the app icon (he narrowed it to the lamp or the photo with the lamp) |
| 10 (#686) | Website at shirdivani.app | Done Dec 1: live on GitHub Pages (omsparkllc/shirdivani-site, from ~/src/gh/shirdivani-site) with HTTPS enforced; DNS in the OmSpark Cloudflare account; Google Analytics G-9L0F1SES4T; landing and support text approved by Nikhil |
| 11 (#687) | Breaker pass, phone walk, TestFlight | To do |

## Decided (Nov 30 and Dec 1)

- Name and site: ShirdiVani, shirdivani.app (registered at Cloudflare).
- Read along while a human recording plays. The sentence being read is highlighted. It remembers where you stopped. It keeps playing with the phone locked.
- Parayan: 7-day, Thursday to Thursday, 51-day, daily and a random passage.
- Audio and text in English, Hindi and Marathi. No explanation or commentary.
- Human recordings only. No computer voices.
- Any text edition is fine. The recording picks the text. The words on screen must match the reader.
- Licensing is Nikhil's call.
- Six English voices, as in GitaVani and AmritBani (Nikhil, Dec 1).
- The default voice is Sai Anand Foundation's reading, the cleanest sound (Nikhil, Dec 1, on the condition its timings matched Avani's; both 98.6% on the 45 chapters both read in full). Avani Pandya is the backup for Sai Anand's incomplete chapters 6, 8 and 20.
- Voice quality matters more than speed (Nikhil, Dec 1). Sources of 128 kbps or more are copied at 192 kbps.
- The spec's nine open questions take their leans (Nikhil, Dec 1: "yes to all").
- AmritBani's look and feel and home layout, without over-fixating on design (Nikhil, Dec 1).
- One picture: a photograph of Shri Sai Baba at the top of home and as the lock-screen artwork. No pictures in the chapter list or chapters (Nikhil, Dec 1).

## Approvals (Nikhil, Dec 1)

- Commits, pushes and testing in this repo, without stopping to ask.
- The steps Claude can't take alone: downloading the six readings, the R2 bucket and uploads (about 2 GB past the free 10 GB, about 3 cents a month), the website deploy and its DNS, and the TestFlight upload.
- Still a check with Nikhil right before it: the App Store submission. Anything else paid needs his go.

## Next

1. Phone round 1 on Nikhil's iPhone (Dec 2 morning): steps 8 and 9, the voices and the icon, in AmritBani's test-page pattern (tools/phone-test/, docs/phone-tests/round-N.json, results in docs/phone-tests/results.md; card ids start at T1).
2. The app text read-through (docs/app-text-for-review.md) for Nikhil's OK, with the hedging lines cut first (About's "It is in the public domain", "Every change is listed in ShirdiVani's public code").
3. Step 11 (#687): the breaker pass, then the phone walk with CarPlay, then TestFlight.

## Notes for later steps

- Every step gets an independent review before Nikhil tests it. Findings and answers go in `docs/reviews/`.
- App text for new screens gets drafted for Nikhil's OK (CenterEye writing-rules, rule 28). The draft chapter titles (`data/text/titles.json`, Gunaji's own words) go to him when the reader shows them on his phone (step 3).
- The book's summaries and closing lines join their parts with "--" on the page. The reader shows each part on its own line instead.
- Readers say "Shri Sai Satcharitra" before each chapter line. The title unit's timing has to cover it.
- Keep CenterEye tasks, this file and checkpoints current as each piece of work lands.
- R2: bucket shirdivani-audio (OmSpark Cloudflare account) at https://audio.shirdivani.app, created Dec 1. Uploads use the aws profile `shirdivani-r2` (Nikhil's key; see the CenterEye pat-registry card). `python3 -I scripts/upload_audio.py --check avani` checks every public address.
- Simulator tests that play audio end with `xcrun simctl terminate <device> com.nikhilsi.ShirdiVani.debug`. On Dec 1 a test left chapters playing on Nikhil's laptop.
- Test builds for Nikhil's iPhone: `xcodebuild -project ios/ShirdiVani/ShirdiVani.xcodeproj -scheme ShirdiVani -configuration Debug -destination 'id=<iPhone UDID>' -derivedDataPath data/raw/build build`, then `xcrun devicectl device install app --device <UDID> data/raw/build/Build/Products/Debug-iphoneos/ShirdiVani.app`. Run `scripts/build_app_data.py` first.
- App text drafts (About, Help, onboarding) are in `docs/app-text-for-review.md` for Nikhil's OK before TestFlight.
