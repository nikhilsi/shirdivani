# Trial: which English recordings read Gunaji word for word? (Dec 1, 2026)

The question: read-along needs the words on screen to match what the reader says. Which English recordings of Shri Sai Satcharitra read N.V. Gunaji's English exactly? Which ones skip, add or explain?

## What was used

- Recordings: seven English podcast readings, found through Apple Podcasts search on Dec 1. Feeds and IDs are in `check_readers.py`. Chapters 1 and 11 from each (11 is one of the chapters devotees read daily). Not in the repo.
- Text: Gunaji's English as typed on saibaba.org (Shirdi Sai Baba Sanstha, USA), one page per chapter. Not in the repo. shirdibooks.com has a lightly edited version of the same text ("an ancient and revered custom" for "the ancient and revered custom"). No reading follows that edit. The readers do differ from saibaba.org in many single words, the same way as each other (see Results).
- Recognizer: Apple SpeechAnalyzer, en-US, through AmritBani's build of `scripts/tools/transcribe.swift` with `TIMINGS=1`, on macOS 27.2.

## Steps

1. Read each feed: episode count, hours, dates, which chapters are present.
2. Download chapters 1 and 11, convert to 16 kHz mono WAV, transcribe.
3. Compare the words heard with Gunaji's words for the chapter (a word-level sequence match). "Text heard" is the share of the chapter's words found in order in the transcript. "Heard in text" is the share of the transcript found in the chapter.
4. List every stretch of 12 or more words where the two differ: a skipped passage, an added prayer, or commentary.

Run it again with `python3 -I check_readers.py 1 11`. It caches downloads in `data/raw/trials/english-readers/`.

## Results

`results.json` holds the numbers only.

| Reader | Episodes | Hours | Ch 1 text heard | Ch 11 text heard | Stretches of 12+ words that differ |
|---|---|---|---|---|---|
| Avani Pandya (shrisaikrupa.com) | 49 | 12.8 | 85.9% | 82.9% | none |
| Om Sai SatCharitra | 48 | 11.4 | 91.4% | 87.1% | a short prayer of its own at the start and end of each chapter |
| Sai Anand Foundation | 51 | 12.0 | 86.3% | 86.2% | a Gita verse before chapter 1 |
| Nergish Nirmal Udhas | 48 | 13.7 | 87.4% | 86.8% | none |
| Surekha Pandurangan | 53 | 13.6 | 87.0% | 85.1% | none |
| Sai Deodhar (MnM Talkies) | 49 | 12.1 | 85.7% | 86.4% | one recognizer slip (the three gunas), no commentary |
| Saai Lakshmi | 48 | 10.1 | 65.8% | 86.1% | skips 317 words of chapter 1's salutations and the opening of chapter 11 |

- The first six read the whole of both chapters. None skips or adds a passage of 12 words or more, apart from the additions shown.
- They don't read saibaba.org word for word. They read one edition, the same as each other, that differs from the page in many single words. In chapter 11 all six say "a small mattress", "an ocean of affection", "enrolled" and "neck" where the page has "a small beautiful bed", "a stream of affection", "enlisted" and "throat". The spec review counted 39 such places in chapter 1 and 69 in chapter 11 where at least five of the six agree. The Sansthan's 2008 typed edition has the page's wording. No typed copy of the readers' edition has been found.
- The rest of the 9 to 17% of words missed are mostly Sanskrit and Marathi names ("Hemadpant" heard as "Hamathan", "Vaishampayan" as "vaishoparan"). They cluster in the same passages for every voice, such as chapter 1's list of rishis.
- Saai Lakshmi's reading is abridged. It has no Epilogue.
- MnM Talkies' show notes say Sai Deodhar "explains Baba's philosophy in each episode". Neither chapter checked has any explanation.
- Gunaji's book joins three pairs of chapters: 16 and 17, 18 and 19, 43 and 44. Every reading joins them the same way.

Not checked word by word: the other 46 chapters of each reading. The text pipeline transcribes them all.

## Are all the chapters complete?

Episode titles don't show whether a chapter was read to its end. `check_completeness.py` compares every episode's length with its chapter's word count on saibaba.org. A chapter at under 0.8 or over 1.25 times the reader's usual pace is flagged. `completeness.json` holds the numbers.

| Reader | Usual pace | Flags |
|---|---|---|
| Avani Pandya | 137 words a minute | none |
| Nergish Nirmal Udhas | 127 | none |
| Sai Deodhar | 141 | none |
| Om Sai SatCharitra | 151 | chapter 1 and the Epilogue long (its own prayers) |
| Sai Anand Foundation | 144 | chapter 6 at half length, chapter 8 at 0.71 |
| Surekha Pandurangan | 137 | chapters 37 and 41 in two episodes each; 47, 48 and 50 long |

Avani Pandya's Epilogue runs over two episodes ("Epilogue" and "Fala Shruti & Book Aarti"). The check counts them together. The Fala Shruti is part of Gunaji's Epilogue. Every complete reading has it.

## Chapter 1 to listen to

The listening page, `listen.html`, plays the same 70 seconds of chapter 1 from each of the six (published privately at https://claude.ai/artifact/9SrF3VBWNbx7R8vyfy1sXy). `make_clips.py` cuts the clips into `data/raw/trials/english-readers/clips/`, starting at "It was sometime after 1910" with loudness evened out. The clips aren't in the repo.

The whole chapter 1 of each, on Apple Podcasts:

- [Avani Pandya](https://podcasts.apple.com/us/podcast/01-sai-chapter-shri-sai-satchritra/id1513775027?i=1000474844124)
- [Om Sai SatCharitra](https://podcasts.apple.com/us/podcast/sai-satcharitra-chapter-1-audio-in-english/id1562274717?i=1000516383853)
- [Sai Anand Foundation](https://podcasts.apple.com/us/podcast/chapter-1-sai-satcharitra-english-audio-book/id1807284154?i=1000702683732)
- [Nergish Nirmal Udhas](https://podcasts.apple.com/us/podcast/sai-satcharitra-chapter-1/id1522577036?i=1000483321251)
- [Surekha Pandurangan](https://podcasts.apple.com/us/podcast/sri-sai-satcharitra-chapter-1/id1501840341?i=1000467638908)
- [Sai Deodhar](https://podcasts.apple.com/us/podcast/chapter-1/id1650739087?i=1000584916192)

## Sound of chapter 1

| Reader | Format | Loudness |
|---|---|---|
| Avani Pandya | MP3, 128 kbps, mono | -23.3 LUFS |
| Om Sai SatCharitra | MP3, 260 kbps, stereo | -17.1 LUFS |
| Sai Anand Foundation | AAC, 128 kbps, mono | -21.3 LUFS |
| Nergish Nirmal Udhas | AAC, 134 kbps, stereo | -26.0 LUFS |
| Surekha Pandurangan | AAC, 128 kbps, stereo | -27.5 LUFS |
| Sai Deodhar | MP3, 128 kbps, stereo | -16.7 LUFS |

Loudness can be evened out when the copies are made. It doesn't decide anything. The voice does.
