# Spec review: December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given the spec, the trial, and AmritBani's spec, NOW and code. It had read-only web access. It was told not to raise licensing, scale, computer voices or the choice of voice. It downloaded the 48 saibaba.org chapter pages and three short episodes, transcribed them with AmritBani's transcriber. It edited nothing.

**Result:** 14 findings: 2 blockers, 9 should-fix, 3 nits. All 14 accepted. The spec was revised the same day (`docs/spec.md`).

**Checked before accepting:** the two blockers were re-checked by the author.

- Chapter 11: saibaba.org has "a small beautiful bed", "a stream of affection", "enlisted" and "throat". All six readers' transcripts have "mattress", "ocean", "enrolled" and "neck" in those places. The Sansthan's own typed edition (a 2008 PDF hosted on ashramsofindia.com) has saibaba.org's wording, not the readers'.
- Episode length against word count, for every reading of every voice (`check_completeness.py`): Sai Anand's chapter 6 runs at half the expected length and chapter 8 at 0.71. Surekha's feed has two episodes each for chapters 37 and 41. Her chapters 47 and 48 run at about twice the expected length. Avani Pandya, Nergish Nirmal Udhas and Sai Deodhar have every reading within the expected range.
- sai50.html says the original's chapter 50 is folded into English chapter 39 and the original's 51 is English 50. epilogue.html calls the Epilogue the original's chapter 52.

---

## Blockers

**1. The readers don't read saibaba.org's wording.** In 39 places in chapter 1 and 69 in chapter 11, at least five of the six readers say the same thing and it differs from the page. shirdibooks.com doesn't match the readers either.  
*Answer:* Accepted. The readers all read one edition. No typed copy of it has been found. That still gives one text for every voice, made this way:
- Start from saibaba.org's pages.
- Transcribe every reading in every voice and align each one to the page.
- Where at least five of the six voices agree on wording that differs from the page, take their wording.
- Every change goes into `data/text/corrections.json` with the page's wording, the new wording and how many voices agreed. Places where two to four voices agree are listed for a by-ear check.
- The validator reports, for each voice, the share of each sentence's words heard.

The spec no longer says "word for word" against the page. It says the six read the same edition, word for word with each other, in the chapters checked. Open question 9's lean now follows the readers.  
*Fixed in:* spec 4.1, 4.2, 4.4, 8 (question 9); trial README.

**2. "Six are complete" rested on episode titles.**  
*Answer:* Accepted. `check_completeness.py` now compares every episode's length with its chapter's word count. Results are in 4.2.
- Nikhil asked on Dec 1 why the app doesn't offer every reader as a voice, as GitaVani and AmritBani do. So the spec offers all six.
- Where a voice's chapter is cut short or fails the timing check, that chapter plays in the default voice and the screen says so. This is AmritBani's rule for a voice that lacks a length.
- The alignment finds Surekha's repeats. Only one reading of each passage is kept.
- The Fala Shruti is part of Gunaji's Epilogue. Every complete reading has it, so that reason is gone from open question 1. Avani's Epilogue is two episodes. An aarti follows it. The aarti stays in the audio unlit, like the other readers' additions.  
*Fixed in:* spec 3.3, 4.2, 8 (question 1); trial README.

## Should fix

**3. Some text that is read aloud had no ID.** The chapter line, the summary, the story headings and the closing "Bow to Shri Sai" line are all read aloud. Notes appear in chapters 7, 8, 13 and 25.  
*Answer:* Accepted. Each chapter is a list of units. Each unit has a kind: title, summary, heading, sentence, note or closing. Every unit gets an ID and can light up. A note that no voice reads shows unlit. The chapter keys are 1 to 50, with 16-17, 18-19 and 43-44 for the joined chapters and E for the Epilogue. The structure is generated from each page's markup and checked against the page, one chapter at a time.  
*Fixed in:* spec 2, 4.1.

**4. Splitting sentences needs more than a period rule.**  
*Answer:* Accepted. The splitter keeps an abbreviation list (Mr., Mrs., Dr., Rs., i.e., viz., etc., A.D. and initials) and keeps numbered lists inside their sentence. It has unit tests built from the cases the reviewer counted. Pages are read as cp1252. Words broken across lines are joined. Each join is listed in the corrections file.  
*Fixed in:* spec 4.1, 7.

**5. Positional IDs got fixed too early.**  
*Answer:* Accepted. The text is corrected against every voice's transcripts before any ID is relied on. So downloading and transcribing the readings moves into step 1. IDs freeze at the first TestFlight. From then on, the validator compares every build with the last released list. An ID may not vanish or change its text unless the change is listed, the way AmritBani guards its timed lines.  
*Fixed in:* spec 4.1, 6.

**6. Chapters have no titles.**  
*Answer:* Accepted. `data/text/titles.json` is written by hand from each chapter's summary, in Gunaji's words. It goes to Nikhil for his OK with the rest of the app text.  
*Fixed in:* spec 3.1, 4.1.

**7. The chapter facts and the saptah split were incomplete.**  
*Answer:* Accepted. Section 2 now gives the fold of the original's chapters 50 to 52. The 7-day split now cites its source: a temple newsletter quoting the Sansthan's Hindi edition. It is applied to the English chapter numbers as given. Nobody has checked yet whether the Hindi edition numbers its chapters the way the English does. The chapter map checks that when the Hindi text comes in.  
*Fixed in:* spec 2, 3.5.

**8. The parayan rules had gaps.**  
*Answer:* Accepted. 3.5 now sets one rule for each gap:
- A parayan is a list of days. Today is the first day not done. Each day shows its date from the start, as a guide only.
- A day is done when its last chapter plays to the end, or with a Mark read button for reading without audio.
- Thursday to Thursday is its own 8-day schedule. Day 8 reads the Epilogue again. Some readers number it 51. A missed day doesn't move day 8; it just shows its date.
- The 7-day saptah starts on any day.
- "51 days" is renamed "A chapter a day". It runs 48 days in English.  
*Fixed in:* spec 3.5, 8 (questions 4 and 5).

**9. One Continue place served four modes.**  
*Answer:* Accepted.
- Continue is the daily reading place. Playing or reading from the chapter list or from Continue moves it.
- Each running parayan has its own place.
- A random passage moves neither. Like any play, it runs on into the next chapter until stopped (3.3).  
*Fixed in:* spec 3.4, 3.6.

**10. Saving the place without playing is new code.**  
*Answer:* Accepted. It is listed under new code. "The top of the screen" means the first unit whose top edge is at or below the top of the reading area.  
*Fixed in:* spec 3.4, 5.

**11. The audio copies were underspecified.**  
*Answer:* Accepted.
- Every copy is AAC at a constant 128 kbps with faststart, mono where the original is mono, as AmritBani's `prepare_book_audio.py` makes them.
- Loudness is evened out to -18 LUFS. This is a new step; AmritBani has none.
- Timings are made from the final copies.
- A reading can be several files joined (Avani's Epilogue) or one file trimmed (Surekha's repeats).  
*Fixed in:* spec 4.2, 4.3.

## Nits

**12. The trial's drop-cap fix glued "I" to the next word.**  
*Answer:* Accepted. The trial now joins a drop cap at the markup (a single letter in its own FONT tag) and decodes cp1252. The rerun raised "text heard" by up to 1.5 points. The spec and README carry the new figures.  
*Fixed in:* check_readers.py, results.json, spec 4.4, trial README.

**13. There are more than "a few" typing slips. The joined chapters' page names were unknown.**  
*Answer:* Accepted. All slips go through the corrections file. The page names come from the site's index (sai16_17, sai18_19, sai43_44, epilogue); all 48 pages fetch.  
*Fixed in:* spec 4.1.

**14. A random paragraph could be a heading, the closing line or an unlit sentence.**  
*Answer:* Accepted. A random passage starts only at a body paragraph whose first sentence is lit in the chosen voice.  
*Fixed in:* spec 3.6.
