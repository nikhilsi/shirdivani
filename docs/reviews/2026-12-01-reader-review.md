# Reader review (step 3, #679): December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given the step 3 commit (fd18509), the spec, AmritBani's reader and its reviews. It built the app, ran the tests and took simulator screenshots, measured line positions with CoreText, and edited nothing.

**Result:** 10 findings: 2 blockers, 4 should-fix, 4 nits. All 10 accepted and fixed the same day.

**Checked before accepting:**

- The blank paragraph at the largest sizes: the reviewer's screenshot of chapter 26 shows only the margin bar.
- Continue moving on a peek: the reviewer's screenshot shows home reading "Chapter XII / Chapter XII" after chapter 12 was only opened.
- The highlight's contrast against the page, recomputed: 1.19 (Sattva), 1.14 (Parchment), 1.41 (Dusk) and 1.24 (Lotus).

---

## Blockers

**1. At the largest sizes, whole paragraphs went blank.** With the app's font at 32 to 34 and the system at its largest accessibility size, the text reached about 100 to 106 pt. The longest paragraphs of chapters 6 and 26 drew nothing, and words broke mid-word. The `-fontSize` launch argument was ignored, so the earlier "largest type" screenshot was at 20.
*Answer:* Accepted.
- The reader's text is capped at 48 pt, not the 60 first proposed. Measured with New York (the reader's serif) over every word in the book: at 48 pt every word in chapters 6 and 26 fits a line on a 375-point and a 393-point phone, and 19 pieces in the whole book don't fit a 393-point one (long Sanskrit compounds such as "Kalpavrikshadhikam"). At 60 pt it is 226 pieces, including "Harishchandra" and "Transformation" in chapters 6 and 26.
- A long paragraph is cut into a few text views of whole sentences, stacked with the paragraph's line gap. Each piece is kept under about 4,000 points by estimate, far below the size that drew blank (roughly 85,000 to 110,000 points by the same estimate). At the default 20 pt only the longest paragraph in the book comes near the budget; at 48 pt a piece is about 895 characters.
- `-fontSize 34` now works as a launch argument.
- After the fix, chapters 26 and 6 at the largest size with font 34 draw their longest paragraphs at the start and in the middle, with no word broken (`docs/phone-tests/2026-12-01-reader/ax5-font34-ch26-start.png`, `-ch26-mid`, `-ch6-start`, `-ch6-mid`).
*Fixed in:* ReaderLogic.swift (`maxFontSize`, `readerFontSize`, `chunkBudget`, `chunks`), ChapterView.swift (`size`, `flowing`), AppSettings.swift (init).

**2. Within a paragraph, only a faint tint marked the lit sentence.** The margin bar marks the whole paragraph, which is often taller than the screen.
*Answer:* Accepted.
- The lit sentence gets an underline in the theme's bar color. SwiftUI's Text on iOS 17 can't set an underline's thickness (the thick and double styles don't draw in Text, tried Dec 1), so it is the font's own underline weight, which grows with the text.
- The tints are stronger in all four themes.
- `scripts/check_theme_contrast.py` (adapted from AmritBani's) now also checks the highlight against the page, at 1.4:1 or better. That bar is this app's, not WCAG's: the underline is the first cue and the tint the second. Text on the highlight is held to 7:1.
- Highlight against page, before and after: Sattva 1.19 to 1.45, Parchment 1.14 to 1.45, Dusk 1.41 to 1.76, Lotus 1.24 to 1.45. Text on the highlight after: 11.96, 8.05, 7.50 and 9.09. The bar on the highlight after: 3.28, 3.13, 4.29 and 3.35.
- Screenshots of chapter 11 with a sentence lit in each theme: `after-lit-sattva.png`, `after-lit-parchment.png`, `after-lit-dusk.png`, `after-lit-lotus.png`.
*Fixed in:* ChapterView.swift (`attributed`), AppTheme.swift, scripts/check_theme_contrast.py.

## Should fix

**3. Just opening a chapter moved Continue.**
*Answer:* Accepted. The reader records where the page sat once the chapter has opened, fresh or at the Continue place. When it closes, the place is saved only if the page has moved since. Leaving before that opening position is recorded (before the first scroll lands) saves nothing either. Checked on the simulator: with the place at 6.105, opening chapter 12 and sending the app to the background left home showing Chapter VI (`home-after-peek-ch12.png`).
*Fixed in:* ChapterView.swift (`opening`, `open`, `savePlace`).

**4. At large sizes the place could jump ahead past unread text.**
*Answer:* Accepted. The place finder gets the bottom of the reading area. When the next unit to start begins below the screen, the unit cut by the top edge is kept instead. The same goes for a block whose last sentence is cut when the next block starts below the screen. A new test covers both.
*Fixed in:* ReaderLogic.swift (`firstUnit`), ChapterView.swift (`savePlace`), ReaderLogicTests.swift.

**5. Opening at the place could hide the sentence's start at large sizes.**
*Answer:* Accepted. Opening lands the sentence's estimated start about two lines below the top (twice 1.4 times the text size, never past 40% of the screen), so an estimate a line or two off still shows its first words. Checked at the largest size on 18-19.284: "He who trusts Him entirely," is on screen (`ax5-open-at-18-19-284.png`).
*Fixed in:* ReaderLogic.swift (`openTarget`), ChapterView.swift (`open`), ReaderLogicTests.swift.

**6. Saving the place would clash with the player.**
*Answer:* Accepted. The reader doesn't save the place while something is lit; the player owns it then. ContinuePlace gains the optional seconds the spec asks for. A place saved before it existed still decodes (tested).
*Fixed in:* ChapterView.swift (`savePlace`), ReaderLogic.swift (`ContinuePlace`), ReaderLogicTests.swift.

## Nits

**7. Summaries and closing lines split inconsistently.** Only the "--" separator split; most pages use " - ".
*Answer:* Accepted. The data build now writes each summary's and closing line's parts (`textlib.display_parts`). It breaks at "--", at a spaced hyphen, at three unspaced breaks the pages use ("Birth-Sai", "Fruition-Variety", "Upadesh-Teachings") and before a numbered story "(2)" onward. Seven spaced hyphens that are one word stay whole ("Beacon - Light", "Nectar - like", "Marriage - party", "Pseudo - Guru", "Sleeping - board", "Snake - Bite", "Kirtan - Paddhati"). Every closing line is now two lines. All 110 summary and closing units were read after the split. A Python test covers the rules, and a Swift test checks the data carries the parts.
*Fixed in:* scripts/textlib.py, AppData.swift (`displayParts`), test_textlib.py, DataDecodeTests.swift.

**8. The Continue row repeated the chapter line when the place was the title.**
*Answer:* Accepted. For a title or summary unit the row shows the chapter's title (`ReaderLogic.continueWords`). Checked on the simulator: "Chapter XII / Sai Leelas".
*Fixed in:* ReaderLogic.swift, HomeView.swift, ReaderLogicTests.swift.

**9. `playFrom` was not observed.**
*Answer:* Accepted. It is observed now, so a chapter already on screen turns its sentences into links when the player sets it.
*Fixed in:* NowReading.swift.

**10. A doc comment didn't match the code.**
*Answer:* Accepted. The comment on `position(of:)` now says the reader uses the start for both Follow and opening.
*Fixed in:* ReaderLogic.swift.

---

**Not verified after the fixes:** a save after a real scroll (simctl can't scroll; the save path is the same apart from the new guards), leaving within the first quarter second, VoiceOver, and anything on a physical iPhone.

**Test aid added:** the debug launch option `-SVPlace <unit>` sets the Continue place, for the checks above.
