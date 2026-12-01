# Now

**Last Updated:** December 1, 2026

## Phase: build

The spec ([docs/spec.md](docs/spec.md)) is approved (Dec 1). It was revised after an independent review ([answers](docs/reviews/2026-12-01-spec-review.md)). The build steps (spec section 6) are CenterEye tasks #677 to #687 in the shirdivani area. There's no deadline.

| Step | What | State |
|---|---|---|
| 1 (#677) | Text and transcripts: pages, units, corrections, titles | Text done Dec 1: 48 readings, 6,024 units, all 291 files transcribed, 1,122 readers' wording changes read and checked one by one (spec 4.1). Left: Nikhil's OK on the draft titles (with step 3) |
| 2 (#678) | App shell from AmritBani: look, home layout, themes, settings | Done Dec 1 (420417b), 4 tests pass. Checked by Nikhil on his iPhone ("looking good"). The photograph of Baba added to home after |
| 3 (#679) | The prose reader | Built and reviewed Dec 1 (a3dba89; [answers](docs/reviews/2026-12-01-reader-review.md)). Next: Nikhil reads chapters on his phone |
| 4 (#680) | Avani Pandya's audio: copies, timings, R2 | Copies made and transcribed Dec 1 (48, AAC 128 kbps, -18 LUFS). Timings being built. R2 needs Nikhil's upload key |
| 5 (#681) | Chapter 11 end to end on Nikhil's iPhone | To do |
| 6 (#682) | The other five voices | To do |
| 7 (#683) | The whole book: chapter into chapter, voice picker, downloads, CarPlay check | To do |
| 8 (#684) | Parayan and the random passage | To do |
| 9 (#685) | Help, About, onboarding text, favorites, share card | To do |
| 10 (#686) | Website at shirdivani.app | To do |
| 11 (#687) | Breaker pass, phone walk, TestFlight | To do |

## Decided (Nov 30 and Dec 1)

- Name and site: ShirdiVani, shirdivani.app (registered at Cloudflare).
- Read along while a human recording plays. The sentence being read is highlighted. It remembers where you stopped. It keeps playing with the phone locked.
- Parayan: 7-day, Thursday to Thursday, 51-day, daily and a random passage.
- Audio and text in English, Hindi and Marathi. No explanation or commentary.
- Human recordings only. No computer voices.
- Any text edition is fine. The recording picks the text. The words on screen must match the reader.
- Licensing is Nikhil's call.
- Six English voices, as in GitaVani and AmritBani (Nikhil, Dec 1). The default is Avani Pandya, for now (Nikhil, Dec 1).
- The spec's nine open questions take their leans (Nikhil, Dec 1: "yes to all").
- AmritBani's look and feel and home layout, without over-fixating on design (Nikhil, Dec 1).
- One picture: a photograph of Shri Sai Baba at the top of home and as the lock-screen artwork. No pictures in the chapter list or chapters (Nikhil, Dec 1).

## Approvals (Nikhil, Dec 1)

- Commits, pushes and testing in this repo, without stopping to ask.
- The steps Claude can't take alone: downloading the six readings, the R2 bucket and uploads (about 2 GB past the free 10 GB, about 3 cents a month), the website deploy and its DNS, and the TestFlight upload.
- Still a check with Nikhil right before it: the App Store submission. Anything else paid needs his go.

## Next

1. Step 1 (#677): when the transcripts finish, run `readers_wording.py` on all 48 readings and work through the review list.
2. Step 3 (#679): the prose reader. The draft chapter titles go to Nikhil there.

## Notes for later steps

- Every step gets an independent review before Nikhil tests it. Findings and answers go in `docs/reviews/`.
- App text for new screens gets drafted for Nikhil's OK (CenterEye writing-rules, rule 28). The draft chapter titles (`data/text/titles.json`, Gunaji's own words) go to him when the reader shows them on his phone (step 3).
- The book's summaries and closing lines join their parts with "--" on the page. The reader shows each part on its own line instead.
- Readers say "Shri Sai Satcharitra" before each chapter line. The title unit's timing has to cover it.
- Keep CenterEye tasks, this file and checkpoints current as each piece of work lands.
- Test builds for Nikhil's iPhone: `xcodebuild -project ios/ShirdiVani/ShirdiVani.xcodeproj -scheme ShirdiVani -configuration Debug -destination 'id=<iPhone UDID>' -derivedDataPath data/raw/build build`, then `xcrun devicectl device install app --device <UDID> data/raw/build/Build/Products/Debug-iphoneos/ShirdiVani.app`. Run `scripts/build_app_data.py` first.
- App text drafts (About, Help, onboarding) are in `docs/app-text-for-review.md` for Nikhil's OK before TestFlight.
