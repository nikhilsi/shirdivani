# ShirdiVani: Spec

**Status:** Draft for Nikhil's approval. The first open question is the English recording. Nikhil picks it by ear (section 8)  
**Date:** December 1, 2026  
**Repo:** nikhilsi/shirdivani · **Site:** shirdivani.app · **Tracking:** CenterEye area shirdivani, idea #664

---

## 1. What it is

ShirdiVani is a free iPhone app for Shri Sai Satcharitra, the life and teachings of Shri Sai Baba of Shirdi. You read along while a person reads the book aloud. The sentence being read is highlighted.

It is made first for Nikhil and his family. A small circle of testers on iPhone comes next. It is a gift: no ads, no accounts, no tracking, no in-app purchases.

It is the third app in a family:

- **AmritBani** (nikhilsi/amritbani, in TestFlight) is the closest. Its player, the reader that follows the voice, the line-timing pipeline, Continue and the Cloudflare R2 hosting carry over.
- **GitaVani** (nikhilsi/gitavani, on the App Store) is where AmritBani's themes, settings, onboarding, help and about screens came from.

The new parts are prose instead of verse lines, the parayan schedules and the random passage.

## 2. How the book is organized

- **The original** is Marathi verse (ovis) by Govind Raghunath Dabholkar, called Hemadpant. It has 53 chapters by the Shri Saibaba Sansthan's count and was published in November 1930.
- **N.V. Gunaji's English** (1944) is prose, "adapted" from the Marathi. It runs from chapter 1 to chapter 50. An Epilogue follows. It joins three pairs into single chapters: 16 and 17, 18 and 19, 43 and 44. Every English reading found does the same. So the English book has 47 chapters and the Epilogue: 48 readings. Some readers number the Epilogue 51.
- **Inside a chapter:** paragraphs of prose. Each story has a heading.
- **Other languages** number their chapters differently. The Sansthan's Hindi edition (translated by Shivram Thakur) and the Marathi need a chapter map. With it, switching language lands on the same story. It is built when the second language comes in (open question 2).

**What lights up.** The verse apps light the line being recited. Prose has no lines. ShirdiVani lights the sentence being read (open question 3).

## 3. What's in the first version

The whole English book with everything below. Hindi and Marathi follow (open question 2).

### 3.1 Home

- **Continue:** a banner with where you stopped, showing the chapter and the first words of the sentence.
- **Today's parayan,** when one is running (3.5).
- **Random passage** (3.6).
- **The chapters,** each with its number and title.

### 3.2 The reading screen

- Gunaji's text in its paragraphs, under the story headings.
- The sentence being read is highlighted and the page scrolls with it. A Follow switch turns the scrolling off so you can read ahead.
- Tap any sentence to play from there.
- Font size, the four themes (Sattva, Parchment, Dusk, Lotus) and Dynamic Type.
- As in AmritBani, the highlighted sentence also gets a bar in the margin. The highlight doesn't rely on color alone. Follow scrolling jumps instead of gliding under Reduce Motion.

### 3.3 Playing

- **A chapter plays into the next,** to the end of the book. A car ride doesn't stop every quarter hour. This also covers reading the whole book in one sitting (akhand parayan). A parayan day stops at the end of that day's chapters (3.5).
- **It keeps playing with the phone locked.** The lock screen, Control Center and headphones show the chapter. They can play, pause and skip back or forward 15 seconds. A phone call or Siri pauses it. All of this is AmritBani's player.
- **CarPlay:** open question 6.
- **Speed:** 0.25x, 0.5x, 0.75x, 1x, 1.25x, 1.5x and 2x. The voice keeps its natural pitch at every speed. The choice is remembered. This is AmritBani's player too.

### 3.4 Continue where you stopped

Daily reading (dainik parayan) is a few pages a day, picking up where you stopped. The app opens to Continue.

- A place is the chapter, the seconds into it and the sentence.
- It is saved every few seconds while playing. It is also saved on pause, on an interruption and when the app goes to the background. This is AmritBani's rule.
- Reading without playing also moves the place: the sentence at the top of the screen when you leave.

### 3.5 Parayan

Pick a schedule and a start day. The app shows today's chapters, plays them and marks the day done.

- **Saptah, 7 days.** The Sansthan's Hindi edition splits the book as chapters 1 to 6, 7 to 13, 14 to 22, 23 to 28, 29 to 35, 36 to 42 and 43 to the end. The joined English chapters fall inside one day each: 16 and 17 and 18 and 19 on day 3, 43 and 44 on day 7. The Epilogue ends day 7.
- **Thursday to Thursday.** The same seven days starting on a Thursday, Baba's day. On the eighth day, a Thursday, the last chapter is read again.
- **51 days,** one chapter a day. The English book has 48 readings (open question 5).
- How a missed day works, the start day and reminders: open question 4.

### 3.6 Random passage

Opening the book anywhere and reading what your eyes land on is a common practice (random parayan). One button opens the book at a random paragraph and plays from there (open question 7). It keeps playing on through the chapter until you stop.

### 3.7 Carried over from AmritBani

Onboarding, a Help screen and an About screen with credits for Hemadpant, N.V. Gunaji, the Sansthan's edition, the reader and the text source. Support address: support@shirdivani.app. Favorites and sharing a passage as an image card: open question 8.

The app icon is designed with Nikhil, as AmritBani's was.

## 4. Data

### 4.1 Text

- **Gunaji's English, in its traditional wording.** Every complete reading follows it (4.4).
- **Typed source:** saibaba.org (Shirdi Sai Baba Sanstha, USA) has one page per chapter. The pages are clean text with a few typing slips such as "Wordly" and "rotoated". The site's PDF can't be used: its font has no readable text layer. shirdibooks.com has an edited version that no reading follows. saibaba.org keeps the pages for the joined chapters and the Epilogue at other addresses; the pipeline finds them.
- **Typing slips:** open question 9.
- **IDs:** every chapter, paragraph and sentence gets a fixed ID, such as 11.4.2 for chapter 11, paragraph 4, sentence 2. Places, timings and favorites use these IDs.
- **Size:** about 100,000 words, estimated Dec 1 from the recordings' length. It ships inside the app.

The pipeline, in Python as in AmritBani:

- `fetch_text.py` pulls every chapter into `data/raw/` (not committed).
- `build_app_data.py` splits each chapter into headings, paragraphs and sentences with their IDs. It writes the app's files.
- `validate_app_data.py` checks all 48 readings are present, IDs are unique and every timing points at a sentence that exists.

### 4.2 Audio

**English: the recording Nikhil picks** (open question 1). Seven English readings were found on Dec 1. Six are complete and read Gunaji word for word in both chapters checked (4.4):

| Reader | Episodes | Hours | Years | Notes |
|---|---|---|---|---|
| Avani Pandya (shrisaikrupa.com) | 49 | 12.8 | 2020 | The book's own chapters, nothing added. Ends with a Fala Shruti and book aarti episode. 128 kbps mono |
| Om Sai SatCharitra | 48 | 11.4 | 2021 to 2025 | Reader not named. A short prayer of its own opens and closes each chapter. 260 kbps stereo |
| Sai Anand Foundation | 51 | 12.0 | 2023 to 2026 | Reader not named. A Gita verse opens chapter 1. Two meditation episodes besides the book |
| Nergish Nirmal Udhas | 48 | 13.7 | 2020 | Quiet recording |
| Surekha Pandurangan | 53 | 13.6 | 2020 | Quiet recording. Ends with an aarti episode |
| Sai Deodhar (MnM Talkies) | 49 | 12.1 | 2022 to 2023 | The loudest and most produced. Her show notes promise explanations; none in the two chapters checked |

Saai Lakshmi's reading is abridged and isn't a candidate.

**Hosting:** our own copies on Cloudflare R2 under shirdivani.app, as AmritBani does. The app doesn't depend on anyone else's server.

- One English reading is about 0.75 GB at 128 kbps.
- AmritBani's bucket held 7.68 GB on Dec 1. If both apps share the OmSpark Cloudflare account, English fits inside R2's free 10 GB. Hindi and Marathi would bring it close to the limit. Past it, R2 charges by the GB each month.
- The copies keep the original's quality. Loudness is evened out across chapters.

**On the phone:** as AmritBani. The first Play streams and keeps a copy. A Downloads setting keeps the whole book for offline listening, over Wi-Fi only.

**Added words:** a reader's own prayer before or after a chapter stays in the audio and nothing lights up during it.

### 4.3 Sentence timings

AmritBani's tool does three things. Apple's on-device recognizer gives word times. A word-level alignment matches them to the text. A per-line check confirms each line. Here the line is a sentence.

- **English should time well.** With no tuning, the recognizer heard 83 to 90% of Gunaji's words in order (4.4). Most misses are Sanskrit and Marathi names. A sentence passes on its other words.
- **Calibration:** AmritBani calibrated against Khalis Foundation's timing files. No timing files exist for these recordings. So two recognizers (Apple's and whisper.cpp) are compared on two chapters. Nikhil also checks one chapter by ear on his phone.
- **A sentence that fails the check** stays dark, as in AmritBani. The highlight goes off there and returns at the next sentence that passed.

### 4.4 Trial (Dec 1)

Scripts and number-only results are in `scripts/trials/2026-12-01-english-readers/`. Chapters 1 and 11 from each reading, transcribed and compared with Gunaji's text.

| Reader | Chapter 1, text heard | Chapter 11, text heard | Stretches of 12+ words that differ |
|---|---|---|---|
| Avani Pandya | 84.7% | 82.8% | none |
| Om Sai SatCharitra | 90.3% | 86.9% | its own prayer at each chapter's start and end |
| Sai Anand Foundation | 85.2% | 86.1% | a Gita verse before chapter 1 |
| Nergish Nirmal Udhas | 86.2% | 86.7% | none |
| Surekha Pandurangan | 85.8% | 84.9% | none |
| Sai Deodhar | 84.5% | 86.3% | none (one recognizer slip) |
| Saai Lakshmi | 64.4% | 85.9% | skips 317 words of chapter 1 and the opening of chapter 11 |

The other 46 chapters of each reading weren't checked. The timing step checks every sentence of the chosen one.

## 5. How it's built

- **Platform:** iPhone first, iOS 17 or later, SwiftUI with `@Observable` and UserDefaults, as AmritBani. Android later.
- **No external packages.** SwiftUI, Foundation, AVFoundation, MediaPlayer and UIKit only.
- **Starting point:** a new Xcode project that copies AmritBani's player, places, downloads, following reader, theme system, settings, onboarding, help and about screens. It then adapts them. The code is copied rather than shared. Each app stays simple on its own.
- **New code:** the prose reader (paragraphs and sentences in place of lines), the parayan schedules and the random passage.
- **Network:** only for audio. Everything already downloaded works offline.
- **Privacy:** no accounts, no analytics and no tracking in the app. The privacy label says no data collected.

## 6. Build order

Each step becomes a CenterEye task with what done means, once this spec is approved.

1. **Text pipeline.** Fetch, split, IDs, build and validate (4.1). Done when the validator passes on all 48 readings.
2. **App shell** from AmritBani's pieces: themes with the highlight color, settings, about, onboarding. Done when it runs on Nikhil's iPhone with the chapter list showing.
3. **Reader.** Chapters with headings, paragraphs and sentences. Done when Nikhil has read a few named chapters on his phone.
4. **Audio.** Download the chosen reading, make the copies, time every sentence, upload to R2 (on Nikhil's go). Done when every chapter has a recorded pass rate and plays from R2.
5. **One chapter end to end.** Chapter 11 with the highlight, lock-screen controls, Continue and speed, on Nikhil's iPhone. This is the first milestone.
6. **The whole book.** Chapter into chapter, Continue across chapters, downloads and a CarPlay check in the car.
7. **Parayan and random passage.**
8. **The rest.** Help, About and onboarding text. Favorites and the share card if they stay in.
9. **Website.** shirdivani.app with a landing page, privacy and support, the way amritbani.app works.
10. **Breaker pass, phone walk, TestFlight.** A separate agent attacks the finished app. Nikhil walks it on his phone. Then it goes to testers through TestFlight (on Nikhil's go). The App Store comes on Nikhil's go.

Hindi and then Marathi follow. Each gets its own spec section first.

## 7. Testing

- The data validator (4.1) runs on every data build.
- Unit tests for the parts that can go wrong quietly: splitting sentences, finding the current sentence, saving and restoring a place, the parayan days.
- Timing checks on every chapter of the chosen recording. Each chapter's pass rate is recorded.
- A phone walk script in `docs/` for each release: a parayan day with the screen locked, a call in the middle, speed changes, Continue after closing the app, a random passage.

## 8. Open questions

Each has a lean. The leans are the defaults unless Nikhil decides otherwise.

1. **The English recording.** Nikhil picks by ear from the six in 4.2. Lean: Avani Pandya. Hers follows the book's own chapters with nothing added. It includes the Fala Shruti. The research's other reason for her no longer holds: five more readings are just as complete.
2. **Hindi and Marathi in the first version?** Lean: the first TestFlight is English. Hindi comes next and Marathi after it. Each comes in when its text and recording are ready. A typed Marathi text is the one gap found so far.
3. **What lights up.** Lean: the sentence. A paragraph runs too long to follow. Single words would flicker.
4. **Parayan days.** Lean: any start day. Thursday is offered first. Days follow the calendar from the start. A day not read stays open and can still be read. No reminders in the first version.
5. **51 days in English.** Lean: one reading a day. The English schedule runs 48 days. The app says why.
6. **CarPlay.** Lean: the first version relies on the Now Playing controls AmritBani already has. Whether those show on CarPlay for an app without Apple's CarPlay audio entitlement is unverified: AmritBani can be tried in the car today. A library you browse on the car's screen needs that entitlement. Apple grants it on request. Later, if wanted.
7. **The random passage.** Lean: a random paragraph start, never mid-sentence.
8. **Favorites and the share card.** Lean: carry both over from AmritBani.
9. **Typing slips in the text.** Lean: fix plain typing slips only. Each fix is listed in a corrections file with the original and the reason. Wording stays as printed, even where a reader says it a little differently.

## 9. Not in the first version

- Hindi and Marathi (open question 2).
- Nikhil's own English reading (perhaps a later version).
- Computer voices. Human recordings only.
- Explanations or commentary.
- Aarti.
- Chapters 11 and 15 as a daily set.
- Accounts, sync between devices, or a server beyond hosting files.
