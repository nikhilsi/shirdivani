# ShirdiVani: Spec

**Status:** Approved by Nikhil on Dec 1, with all nine open questions answered. Revised the same day after an independent review. Every finding has a written answer in [reviews/2026-12-01-spec-review.md](reviews/2026-12-01-spec-review.md)  
**Date:** December 1, 2026  
**Repo:** nikhilsi/shirdivani · **Site:** shirdivani.app · **Tracking:** CenterEye area shirdivani, tasks #677 to #687 (one per build step in section 6), idea #664 for history

---

## 1. What it is

ShirdiVani is a free iPhone app for Shri Sai Satcharitra, the life and teachings of Shri Sai Baba of Shirdi. You read along while a person reads the book aloud. The sentence being read is highlighted.

It is made first for Nikhil and his family. A small circle of testers on iPhone comes next. It is a gift: no ads, no accounts, no tracking, no in-app purchases.

It is the third app in a family:

- **AmritBani** (nikhilsi/amritbani, in TestFlight) is the closest. Its player, the reader that follows the voice, voices with a fallback, the line-timing pipeline, Continue and the Cloudflare R2 hosting carry over.
- **GitaVani** (nikhilsi/gitavani, on the App Store) is where AmritBani's themes, settings, onboarding, help and about screens came from.

The new parts are prose instead of verse lines, the parayan schedules and the random passage.

## 2. How the book is organized

- **The original** is Marathi verse (ovis) by Govind Raghunath Dabholkar, called Hemadpant. It has 53 chapters by the Shri Saibaba Sansthan's count and was published in November 1930.
- **N.V. Gunaji's English** (1944) is prose, "adapted" from the Marathi. It runs from chapter 1 to chapter 50. An Epilogue follows.
  - It joins three pairs into single chapters: 16 and 17, 18 and 19, 43 and 44. Every English reading found does the same.
  - The original's chapter 50 is folded into English chapter 39. The original's 51 is English 50. The Epilogue is the original's 52 (Gunaji's notes in chapter 50 and the Epilogue).
  - So the English book has 48 readings: 47 chapters and the Epilogue. Some readers number the Epilogue 51. The Epilogue holds the Fala Shruti.
- **Inside a chapter** is a list of units, each of one kind: the chapter line, a summary of its stories, story headings, sentences of prose, notes and the closing line ("Bow to Shri Sai. Peace be to all"). Readers read all of them aloud except, in places, the notes.
- **Other languages** number their chapters differently. The Sansthan's Hindi edition (translated by Shivram Thakur) and the Marathi need a chapter map. With it, switching language lands on the same story. It is built when the second language comes in (open question 2).

**What lights up.** The verse apps light the line being recited. Prose has no lines. ShirdiVani lights the sentence being read. It also lights a heading or summary while that is read (open question 3).

## 3. What's in the first version

The whole English book in six voices with everything below. Hindi and Marathi follow (open question 2).

### 3.1 Home

**Look and feel:** AmritBani's, home layout included (Nikhil, Dec 1). New design only where the book needs something AmritBani lacks, such as the parayan card.

**One picture** (Nikhil, Dec 1): a photograph of Shri Sai Baba at the top of the home screen, where the printed book has his picture before the first chapter. It is the photograph of Baba seated on the stone, taken in Shirdi around 1915, public domain ([Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Shirdi_sai2.jpg)). The same picture is the lock screen's and CarPlay's artwork while a chapter plays (3.3). There are no pictures in the chapter list or inside chapters.

- **Continue:** a banner with where you stopped, showing the chapter and the first words of the sentence.
- **Today's parayan,** when one is running (3.5).
- **Random passage** (3.6).
- **The chapters,** each with its number and a short title. The titles are written by hand from each chapter's summary, in Gunaji's words, for Nikhil's OK.
- **Search** (Nikhil, Dec 5, from AmritBani; #718): a search bar on the home screen, at the bottom on iPhone with iOS 26 and later, at the top elsewhere. It finds words from the book in the bundled text, so it works without the internet. There is one way to search, not AmritBani's three. The rules are in `SearchLogic.swift`, with tests:
  - Every typed word must be in one unit, in any order. Whole words only, no prefixes: "sai" finds Sai and not "said".
  - Capitals, accents and punctuation don't matter: "Sāī" finds "Sai". Anything but a letter, a digit, an apostrophe or a hyphen splits words. The book's curly apostrophes (’ and ‘) and the plain one are the same. At a word's edges an apostrophe is a quotation mark and goes. A possessive "'s" goes too, so "baba" finds "Baba's". Inside a word it goes and the word stays whole, so "dont" finds "don't" and "don" doesn't. A comma between digits goes, so "1000" finds "1,000".
  - A hyphenated word counts as its parts and as one joined word: "snakebite" finds "Snake-Bite" and "brahmajnana" finds "Brahma-Jnana", and "snake" or "bite" still finds it. Typed with its hyphen, a word finds the joined word or all its parts in one unit, so "snake-bite" finds whatever "snake bite" finds.
  - A plural counts both ways: "snake" finds "snakes" and "snakes" finds "snake". A trailing "s" or "es" is added or taken off, and a "y" after a consonant turns into "ies" and back ("story" and "stories", "duty" and "duties"). Limits keep short words apart. The shorter word has at least three letters, so "is", "was", "his" and "yes" find only themselves. A word ending in "s" takes no second "s", so "his" doesn't find "hiss". "es" goes only after s, x, z, ch, sh or o, so "mango" finds "mangoes" and "notes" doesn't find "not". After a vowel, "y" takes a plain "s" ("day" and "days"). A few pairs that aren't plurals still match, such as "new" and "news". Irregular plurals (wife and wives) don't.
  - A chapter's number finds its chapter, as the list and the chapter line show it: "23", "xxiii" or "chapter 23" puts chapter XXIII's row first. "16", "17" or "xvi" finds the reading that joins XVI and XVII, and "epilogue" the Epilogue. A number that isn't a chapter, such as "1000", is searched as a word.
  - Chapter titles, as the chapter list shows them, are searched too. Matching chapters come next, as chapter rows, and open as the list opens them. Then comes every unit found, in book order, with no cap; the list builds its rows as they scroll into view. Each shows its chapter line and the sentence, up to four lines, as a favorite does. Two kinds of unit aren't searched. The title unit is only the chapter line ("Chapter XXIII"); the chapter row stands for it. The closing line ("Bow to Shri Sai - Peace be to all") ends all 48 readings and would fill the results for "peace" or "sai".
  - A unit found opens the book at it, marked as a favorite is (3.7). A heading, a summary or a note is marked the same way as a sentence. It moves no place, and Play starts from it.
  - The search runs 200 ms after the last keystroke, off the main thread. The book's words are gathered once, when the bar is first tapped. Back keeps the search; the house clears it. Every way off Home puts the keyboard away before the next screen opens, so the search doesn't come back on after the house.
  - "Shama snake" finds 23.2, 23.26, 23.32 and 23.47.

### 3.2 The reading screen

- Gunaji's text in its paragraphs, under the story headings.
- The unit being read is highlighted and the page scrolls with it. A Follow switch turns both off, so you can read on your own: the highlight stops and the page stays still. Turning Follow back on goes straight to the sentence being read, in the chapter the play has moved on to if it left this one meanwhile (Nikhil, Dec 5, from AmritBani #712; #717). Opening the chapter playing with Follow off still shows where it's at, with nothing lit, as AmritBani does; that's also the saved place (3.4; #716 and #717 review, finding 2).
- The word being read lights up inside the lit sentence, in the page's color on the margin bar's color (Nikhil, Dec 5, from AmritBani #673; #716). A sentence without word times (4.3) lights whole. Settings' Highlight each word turns it off; it's on by default. Like the sentence's highlight, it shows only with Follow on.
- Tap any sentence to play from there.
- Font size, the four themes (Sattva, Parchment, Dusk, Lotus) and Dynamic Type.
- As in AmritBani, the highlighted sentence also gets a bar in the margin. The highlight doesn't rely on color alone. Follow scrolling jumps instead of gliding under Reduce Motion.

### 3.3 Playing

- **Six voices.** Nikhil (Dec 1): offer every reader as a voice, as GitaVani and AmritBani do. All six read the same text (4.2). You pick the voice and the choice is remembered. The chapter screen shows which voice is playing. The default voice is Sai Anand Foundation's reading (Nikhil, Dec 1). Avani Pandya was the first default; Nikhil heard static in her recordings (44 of her 49 files are 64 kbps, and her own site has the same files) and chose the cleanest reading, on the condition that its timings matched hers. They do: 98.6% of units lit for each, on the 45 chapters both read in full. Sai Anand's chapters 6, 8 and 20 are incomplete (20 stops before its closing extract), so those three play in Avani's voice, the backup.
- **When a voice lacks a chapter.** If a voice's chapter is cut short or fails the timing check, that chapter plays in the default voice, or in the backup voice (Avani Pandya) when the default lacks it too. The chapter screen says so, for example "Chapter VI in Avani Pandya's reading". This is AmritBani's rule for a voice that lacks a length.
- **A chapter plays into the next,** to the end of the book. A car ride doesn't stop every quarter hour. This also covers reading the whole book in one sitting (akhand parayan). A parayan day stops at the end of that day's chapters (3.5), and a random passage at the end of its paragraph (3.6).
- **It keeps playing with the phone locked.** The lock screen, Control Center and headphones show the chapter, with the photograph of Baba as its artwork (3.1). They can play, pause and skip back or forward 15 seconds. A phone call or Siri pauses it. All of this is AmritBani's player.
- **CarPlay:** open question 6.
- **Speed:** 0.25x, 0.5x, 0.75x, 1x, 1.25x, 1.5x and 2x. The voice keeps its natural pitch at every speed. The choice is remembered. This is AmritBani's player too.
- **Family voices** (Nikhil, Dec 6; #694; [docs/family-voice-spec.md](family-voice-spec.md)): someone in the family records a chapter in the app, reading from its text, or brings in a recording from Files. The phone times it with Apple's recognizer and the pipeline's rules, and it plays as a voice after the six, with the sentence and the word lit. One person is one voice across their chapters; a chapter they haven't recorded plays in the default voice by the rule above, with the same line under the player. Until its timing is done it plays without the highlight. It's offered on iOS 26 or later, where the phone has Apple's English recognizer: the voice list from a chapter's player ends with Add a family voice. Settings, Family voices lists the recordings, with Share, Send to Nikhil (TestFlight builds) and Remove.

### 3.4 Continue where you stopped

Daily reading (dainik parayan) is a few pages a day, picking up where you stopped. The app opens to Continue.

- **Continue is the daily reading place.** Playing or reading a chapter opened from the chapter list or from Continue moves it.
- **Each running parayan keeps its own place** (3.5). A random passage moves neither (3.6).
- A place is the chapter, the seconds into it and the unit.
- While playing, it is saved every few seconds. It is also saved on pause, on an interruption and when the app goes to the background. This is AmritBani's rule.
- Reading without playing also moves the place. It becomes the first unit whose top edge is at or below the top of the reading area when you leave. This is new code (section 5).
- After a change of voice, the place is restored by unit, not by seconds.

### 3.5 Parayan

A parayan is a list of days. Pick a schedule and a start day.

- **Today** is the first day not yet done. Each day also shows its date counted from the start, as a guide only. Nothing is lost if a day slips.
- **A day is done** when its last chapter plays to the end in a play started from the parayan screen, or when you tap Mark read after reading it without audio. A chapter opened from the chapter list, Continue or a random passage never finishes a day.
- **Undo:** the most recent day done, by play or by Mark read, can be marked unread after a confirmation. Today goes back one day; the parayan's place stays as it is (Nikhil, Dec 1; parayan review finding 3).
- Today's chapters play from the parayan's own place and stop at the end of the day.

The schedules:

- **Saptah, 7 days,** starting on any day. The split comes from the Sansthan's Hindi edition, as quoted in a temple newsletter ([source](https://groups.google.com/g/weekly_puja_group/c/eOb7Rdy6DYk)): chapters 1 to 6, 7 to 13, 14 to 22, 23 to 28, 29 to 35, 36 to 42 and 43 to the end. It is applied to the English chapter numbers as given. The joined chapters fall inside one day each: 16-17 and 18-19 on day 3, 43-44 on day 7. The Epilogue ends day 7. Whether the Hindi edition numbers its chapters as the English does is unchecked. The chapter map checks it when Hindi comes in.
- **Thursday to Thursday, 8 days.** It starts on a Thursday, Baba's day. It runs the same seven days. Day 8 reads the Epilogue again. A slipped day doesn't move day 8; it just shows its date.
- **A chapter a day,** one reading a day. Devotees call it the 51-day parayan. In English it runs 48 days (open question 5).

### 3.6 Random passage

Opening the book anywhere, reading what's there and closing it is a common practice (random parayan). One button opens the book at a random paragraph and reads it.

- It starts only at a body paragraph whose first sentence is lit in the chosen voice. Never a heading, the closing line or mid-sentence.
- The paragraph has at least 12 words, so a one-line exchange such as chapter XXXIX's "Nana - Yes." doesn't start one. Without the internet it picks only among chapters on the phone (parayan review findings 2 and 6).
- **It reads that one paragraph and stops** (Nikhil, Dec 6, after using it on his iPhone: "Today it feels like it keep going"). Until then it ran on through the chapter and into the next, as any play does. It stops by itself at the end of the paragraph's last unit; when that unit is dark, at the end of its own span. The next paragraph, the closing line and the next chapter don't start. The rules are in `ParayanLogic.passageParagraph`, with tests.
- It stops paused, not ended. The paragraph stays on screen, the page doesn't move, and nothing after the paragraph is lit. Its last sentence stays lit; nothing is lit when that sentence is dark, and the one before it when it's timed at no length. The lock screen, Control Center and headphones show it paused and work as for any pause.
- **Play after it stops carries on** from the next paragraph, as any play does, into the next chapter (3.3).
- Pause and Play inside the paragraph still stop at its end. So does a tap on one of its sentences on the passage's screen, before or after the stop: it reads from there to the paragraph's end again. A tap on a dark sentence plays from the next lit one, so a tap on a dark last sentence counts as outside. A seek (the slider, the lock screen's 15-second skips), Next or Previous, another chapter, or a tap on a sentence outside the paragraph ends the stop, and the play goes on from there as any play does. A change of voice keeps the stop, at the paragraph's end in the new voice. A favorite or a search result opened in the same chapter plays as its own play, with no stop (3.7).
- It doesn't move Continue or a parayan's place (3.4), and neither does anything played from its screen afterwards: Play after the stop or a tapped sentence. Neither does reading on there without audio.

### 3.7 Carried over from AmritBani

Onboarding, a Help screen and an About screen. About credits Hemadpant, N.V. Gunaji, every reader and the text source. Support address: support@shirdivani.app.

Favorites and the share card, from AmritBani (open question 8; step 9):
- Touch and hold a paragraph to keep one of its sentences in Favorites or share it as a picture. A paragraph is too long for a card, so a paragraph of several sentences lists them by their first words.
- Favorites are kept on the phone by sentence ID, the newest first, so they survive updates. The heart at the top right of every screen opens them. A favorite opens the book at its sentence, marked; like a random passage, it moves no place (3.6). One whose sentence is gone after a text change stays listed as gone until removed.
- The mark, for a favorite or a search result (3.1): a soft tint behind the sentence, the accent's underline and a thin mark in the margin. The sentence opens about a third of the way down the screen. That's where Follow keeps the sentence being read. When the text flows again (the phone turns, or the text size changes), it goes back there, until the page has been scrolled.
  - The tint is the theme's accent at 16% over the page. It's softer than the highlight: nearer the page's own color. The highlight means the sentence is being read. In Dusk the tint is another color too: a warm brown against the highlight's violet. Text on it passes 4.5:1 in all four themes (`scripts/check_theme_contrast.py`).
  - Phone test T20 (Dec 6) asked for it. With only the underline and the margin mark, the sentence was hard to find inside a long paragraph.
  - If the player lights the marked sentence, the highlight shows instead. The mark ends when the chapter starts playing from that screen.
- The card shows the chapter line, the sentence, the book's name and the app's, in the reader's theme. No picture.

**App icon** (Nikhil, Dec 1): Baba from the 1915 photograph, lifted out of it so the stone wall drops away, in the photograph's own tones on saffron that deepens toward a clay diya before him. Made by `design/icon/make_icon.py` (Apple's on-device subject lifting, then the photo's crop and tone, then the lamp), rendered to `design/icon/AppIcon-1024.png`. Chosen from seven drafts: a lamp, the dhuni, a neem leaf, the photograph, and three ways of putting the photograph with the lamp.

## 4. Data

### 4.1 Text

**One text for every voice.** The six readers read the same edition, word for word with each other, in the two chapters checked (4.4). No typed copy of that edition has been found.

- saibaba.org (Shirdi Sai Baba Sanstha, USA) has a page for each of the 48 readings, named in its index (sai1 to sai50, sai16_17, sai18_19, sai43_44, epilogue). The Sansthan's own typed edition (a 2008 copy, hosted on ashramsofindia.com) has the same wording.
- The readers' edition differs from it in many places. In chapter 11 the readers say "a small mattress" for "a small beautiful bed", "an ocean of affection" for "a stream of affection", "enrolled" for "enlisted" and "neck" for "throat". The reviewer counted 39 such places in chapter 1 and 69 in chapter 11 where at least five of the six readers agree.

**How the text is made:**

1. Fetch the 48 pages. They are cp1252, not UTF-8.
2. Join words broken across lines and fix plain typing slips ("Dababhat" for Dadabhat, "rotoated").
3. Transcribe every reading in every voice and align each one to the page.
4. Where at least five of the six voices agree on wording that differs from the page, take their wording.
5. List places where two to four voices agree for a by-ear check.
6. Every change in steps 2 to 4 goes into `data/text/corrections.json` with the page's wording, the new wording and the reason (a slip, or how many voices agreed).
7. Read every proposed change beside what all six voices say there, and keep, fix or reject it (`data/text/readers-check.json`, applied by `apply_readers_check.py`). Added Dec 1: the recognizer makes the same mistake in every voice often enough that counting alone let about 1 change in 12 through wrong.

Results (Dec 1): `readers_wording.py` proposed 1,186 changes after its filters (sound-alike words, glosses in brackets, negations, names, words that move, sentence breaks). Read one by one: 951 kept, 171 fixed, 64 rejected. The text carries 1,122 of the readers' changes and 141 other corrections. About 3,400 places where the voices differ from the page but don't clearly agree stay as printed, listed in `data/text/readers-review.json`.

**Units and IDs:**

- Each chapter is a list of units: title, summary, heading, sentence, note, closing. The structure comes from each page's markup, checked against the page chapter by chapter.
- Chapter keys: 1 to 50, 16-17, 18-19, 43-44 and E for the Epilogue.
- A unit's ID is its chapter key and its place in the chapter, such as 11.42. Places, timings and favorites use these IDs.
- IDs freeze at the first TestFlight. From then on, the validator compares every build with the last released list. An ID may not vanish or change its text unless the change is listed.
- Chapter titles live in `data/text/titles.json`, written by hand.

**The splitter** keeps an abbreviation list (Mr., Mrs., Dr., Rs., i.e., viz., etc., A.D. and initials) and keeps numbered lists such as "(1) ... (2) ..." inside their sentence. It has unit tests (section 7).

**Size:** about 100,000 words, estimated Dec 1 from the recordings' length. It ships inside the app.

The pipeline, in Python as in AmritBani:

- `fetch_text.py` pulls the 48 pages into `data/raw/` (not committed).
- `transcribe_readings.py` transcribes every reading of every voice into `data/raw/`.
- `build_app_data.py` builds the units, applies the corrections and writes the app's files.
- `validate_app_data.py` checks four things: all 48 readings are present, IDs are unique, IDs match the last release, and every timing points at a unit that exists. It also reports, for each voice, the share of each sentence's words heard.

### 4.2 Audio

**Six voices.** Seven English readings were found on Dec 1. Six read the whole book. Each episode's length was checked against its chapter's word count (`check_completeness.py`):

| Reader | Hours | Years | Chapters at the expected length | Notes |
|---|---|---|---|---|
| Avani Pandya (shrisaikrupa.com) | 12.8 | 2020 | all 48 | The Epilogue is split over two episodes, with an aarti after it |
| Nergish Nirmal Udhas | 13.7 | 2020 | all 48 | A quiet recording |
| Sai Deodhar (MnM Talkies) | 12.1 | 2022 to 2023 | all 48 | The loudest and most produced. Her show notes promise explanations; none in the two chapters checked |
| Om Sai SatCharitra | 11.4 | 2021 to 2025 | all 48; long in chapter 1 and the Epilogue | Reader not named. A short prayer of its own opens and closes each chapter |
| Sai Anand Foundation | 12.0 | 2023 to 2026 | 46: chapter 6 at half length, chapter 8 short | Reader not named. A Gita verse opens chapter 1 |
| Surekha Pandurangan | 13.6 | 2020 | 43: chapters 37 and 41 in two episodes each; 47, 48 and 50 long | Probably repeated takes. The alignment finds them |

Saai Lakshmi's reading is abridged and isn't a voice.

**Added words.** A reader's own prayer, verse or aarti before or after a chapter stays in the audio. Nothing lights up during it.

**The copies:**

- AAC at a constant 128 kbps with faststart, mono where the original is mono, as AmritBani's `prepare_book_audio.py` makes them. Seeks land exactly.
- Loudness evened out to -18 LUFS across every chapter and voice. This step is new; AmritBani has none.
- A reading can be made from several files joined (Avani's Epilogue) or from one file trimmed (Surekha's repeats).
- Timings are made from the final copies.

**Hosting:** our own copies on Cloudflare R2 under shirdivani.app, as AmritBani does. The app doesn't depend on anyone else's server.

- The six voices are about 76 hours, roughly 4.4 GB.
- AmritBani's bucket held 7.68 GB on Dec 1. If both apps share the OmSpark Cloudflare account, the total runs about 2 GB past R2's free 10 GB. That costs about 3 cents a month at $0.015 per GB a month. It goes in the approval line with the other hosting steps.

**On the phone:** as AmritBani. The first Play streams and keeps a copy. A Downloads setting keeps a voice's whole book for offline listening, over Wi-Fi only.

**Family recordings** (#694, [docs/family-voice-spec.md](family-voice-spec.md) F3): made or brought in on the phone and kept there, in Application Support/FamilyVoices, apart from the downloads in Application Support/Audio. Unlike downloads they stay in iCloud backup, since they can't be downloaded again, and no clean-up touches them. They're AAC, mono, 64 kbps: about 30 MB an hour. Each is saved the moment it's finished or chosen, before its timing, which sits beside it once done. Downloads skip them, and they never stream.

### 4.3 Timings

AmritBani's tool does three things. Apple's on-device recognizer gives word times. A word-level alignment matches them to the text. A per-line check confirms each line. Here the line is a unit: mostly a sentence.

- **English should time well.** With no tuning, the recognizer heard 83 to 91% of the page's words in order (4.4). The misses are mostly names, plus the places where the readers' edition differs from the page. Once the text follows the readers (4.1), the second kind goes away.
- **Calibration:** AmritBani calibrated against Khalis Foundation's timing files. No timing files exist for these recordings. So two recognizers (Apple's and whisper.cpp) are compared on two chapters. Nikhil also checks one chapter by ear on his phone.
- **A unit that fails the check** stays dark, as in AmritBani. The highlight goes off there and returns at the next unit that passed.
- **Every voice is timed.** Each chapter's pass rate is recorded per voice. A chapter below the bar plays in the default voice (3.3).
- **Word times** (#716, `scripts/word_timings.py`, after AmritBani's). Each lit sentence and note gets the start of every word after its first. The words are the whitespace-separated pieces of its text with a letter or a digit, split the same way in the app (`ReaderLogic.wordRanges`). The recognizer's words heard inside the sentence's time are aligned to its words with the unit timing's own matching. A heard word starts where it was heard; the rest are placed between their neighbors by length. A sentence gets word times when at least half of words 2 to n were heard, and every word stays lit at least 0.15 s. The step adds a field and changes nothing else in a timing file. Results (Dec 5), lit sentences and notes with word times in the recordings the app plays: Sai Anand 5,196 of 5,217 (99.6%), Avani 5,497 of 5,529 (99.4%), Nergish 5,526 of 5,555 (99.5%), Sai Deodhar 5,521 of 5,551 (99.5%), Om Sai 5,535 of 5,564 (99.5%), Surekha 5,518 of 5,544 (99.5%), 32,793 of 32,960 in all (99.5%), as the validator counts them. Sai Anand's chapters 6, 8 and 20 have word times too, but play in Avani's voice (3.3), so they aren't counted (#716 and #717 review, nit 3). Of words 2 to n, 93 to 96% per voice were placed from hearing. Readers often read the glosses in brackets: 55% (Surekha) to 86% (Om Sai) of bracketed words were heard. No hand-made answer exists for words, so the check that counts is Nikhil's ear on his phone.

### 4.4 Trial (Dec 1)

Scripts and number-only results are in `scripts/trials/2026-12-01-english-readers/`. Chapters 1 and 11 from each reading were transcribed and compared with saibaba.org's text.

| Reader | Chapter 1, page words heard | Chapter 11, page words heard | Stretches of 12+ words that differ |
|---|---|---|---|
| Avani Pandya | 85.9% | 82.9% | none |
| Om Sai SatCharitra | 91.4% | 87.1% | its own prayer at each chapter's start and end |
| Sai Anand Foundation | 86.3% | 86.2% | a Gita verse before chapter 1 |
| Nergish Nirmal Udhas | 87.4% | 86.8% | none |
| Surekha Pandurangan | 87.0% | 85.1% | none |
| Sai Deodhar | 85.7% | 86.4% | none (one recognizer slip) |
| Saai Lakshmi | 65.8% | 86.1% | skips 317 words of chapter 1 and the opening of chapter 11 |

No reader skips or adds a passage of 12 words or more in either chapter, except as shown. The remaining gap is word-level: names, and the places where the readers' edition differs from the page (4.1).

## 5. How it's built

- **Platform:** iPhone first, iOS 17 or later, SwiftUI with `@Observable` and UserDefaults, as AmritBani. Android later.
- **No external packages.** SwiftUI, Foundation, AVFoundation, MediaPlayer and UIKit only, and Apple's Speech and UniformTypeIdentifiers for family voices (#694).
- **Starting point:** a new Xcode project that copies AmritBani's player, voices and fallback, places, downloads, following reader, theme system, settings, onboarding, help and about screens. It then adapts them. The code is copied rather than shared. Each app stays simple on its own.
- **New code:**
  - the prose reader, with units in place of lines;
  - saving the place while reading without audio (3.4);
  - a place per mode: Continue, each parayan (3.4);
  - the parayan schedules;
  - the random passage.
- **Network:** only for audio. Everything already downloaded works offline.
- **Privacy:** no accounts, no analytics and no tracking in the app. The privacy label says no data collected.

## 6. Build order

Each step is a CenterEye task with what done means: #677 to #687, in order.

1. **Text and transcripts.** Fetch the pages. Download and transcribe every reading of the six voices (on Nikhil's go). Build the units, the corrections and the titles. Done when the validator passes on all 48 readings and the corrections file is complete.
2. **App shell** from AmritBani's pieces: themes with the highlight color, settings, about, onboarding. Done when it runs on Nikhil's iPhone with the chapter list showing.
3. **Reader.** Chapters with their units. Done when Nikhil has read a few named chapters on his phone.
4. **Audio for the default voice.** Make the copies, time every unit, upload to R2 (on Nikhil's go). Done when every chapter has a recorded pass rate and plays from R2.
5. **One chapter end to end.** Chapter 11 in the default voice, with the highlight, lock-screen controls, Continue and speed, on Nikhil's iPhone. This is the first milestone.
6. **The other five voices.** Copies, timings and upload, with the fallback for any chapter below the bar.
7. **The whole book.** Chapter into chapter, Continue across chapters, the voice picker, downloads and a CarPlay check in the car.
8. **Parayan and random passage.**
9. **The rest.** Help, About and onboarding text. Favorites and the share card if they stay in.
10. **Website.** shirdivani.app with a landing page, privacy and support, the way amritbani.app works.
11. **Breaker pass, phone walk, TestFlight.** A separate agent attacks the finished app. Nikhil walks it on his phone. Then it goes to testers through TestFlight (on Nikhil's go). The App Store comes on Nikhil's go.

Hindi and then Marathi follow. Each gets its own spec section first.

## 7. Testing

- The data validator (4.1) runs on every data build.
- Unit tests for the parts that can go wrong quietly: the sentence splitter (with the abbreviations and numbered lists found in the book), finding the current unit, saving and restoring each kind of place, the parayan days and the voice fallback.
- Timing checks on every chapter of every voice, with each pass rate recorded.
- A phone walk script in `docs/` for each release: a parayan day with the screen locked, a call in the middle, speed changes, a voice change mid-chapter, Continue after closing the app, a random passage.

## 8. Open questions

All nine are answered. Nikhil took every lean on Dec 1 ("yes to all") and chose the default voice.

1. **The default voice.** Decided Dec 1: Avani Pandya, for now. All six are offered (3.3). The R2 storage for the six voices (about 3 cents a month past the free tier, 4.2) goes in the approval line with the other hosting steps.
2. **Hindi and Marathi in the first version?** Lean: the first TestFlight is English. Hindi comes next and Marathi after it. Each comes in when its text and recording are ready. A typed Marathi text is the one gap found so far.
3. **What lights up.** Lean: the sentence, plus a heading or summary while it's read. A paragraph runs too long to follow. Single words would flicker.
4. **Parayan days.** Lean: as in 3.5. Today is the first day not done. A slipped day shows its date and nothing more. No reminders in the first version.
5. **The chapter-a-day schedule.** Lean: one reading a day, 48 days in English, named "A chapter a day". Its description says devotees call it the 51-day parayan and why English has 48.
6. **CarPlay.** Lean: the first version relies on the Now Playing controls AmritBani already has. Whether those show on CarPlay for an app without Apple's CarPlay audio entitlement is unverified. AmritBani can be tried in the car today. A library you browse on the car's screen needs that entitlement. Apple grants it on request. Later, if wanted.
7. **The random passage.** Lean: as in 3.6.
8. **Favorites and the share card.** Lean: carry both over from AmritBani.
9. **The text.** Lean: follow the readers, as in 4.1. Where the six agree, the screen shows what they say. Typing slips are fixed. Every change is listed.

## 9. Not in the first version

- Hindi and Marathi (open question 2).
- Nikhil's own English reading (perhaps a later version).
- Computer voices. Human recordings only.
- Explanations or commentary.
- Aarti, except where a reader adds it.
- Chapters 11 and 15 as a daily set.
- Pictures in the chapter list or inside chapters (Nikhil, Dec 1: not wanted).
- Accounts, sync between devices, or a server beyond hosting files.
