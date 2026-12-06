# Search review: December 5, 2026

**Reviewer:** an independent agent (Claude Opus), cold, given commit 4fe1e58 (#718, search the book by its words from Home). It ran a scratch copy of the app, checked against 4fe1e58 with cmp, on throwaway iPhone 17 and iPad Pro 11 Simulators on iOS 27.2, with extra launch aids. Taps were simulated by appending to the navigation path, as a NavigationLink does. It also ran SearchLogic over the bundled book on the Mac.

**Result:** no blockers, 4 should-fix, 6 nits. Fixed: findings 1 to 3, and nits 5, 6, 7 and 7a. Finding 4 is fixed with the owner's shorter wording. Nits 8 and 9 move to the accessibility pass, task #719. Two more changes went in with these fixes (below the nits): a heading or summary opened from a result is now underlined, and the README says where the app is.

**Checked and fine:**
- 151 Swift tests and 67 Python tests passed then, and the Debug build had no warnings.
- The Release build has none of the SV launch aids.
- The test package's SearchLogic.swift is a symlink to the app's, so the two can't drift.
- The plural fold had no asymmetric pairs across the book's 7,670 words.
- Book order: 16-17 before 18-19, the Epilogue last, chapter rows first.
- Empty, punctuation-only and 10,000-character queries don't crash. A 5,000-word query took under 93 ms, off the main thread.
- The index takes about 4.5 MB, beside the 48 chapters already cached.
- Opened results are marked: note 7.25 underlined, 18-19.4 marked.
- At the largest text size rows wrap, stop at four lines and don't overlap.

**After the fixes:** 162 Swift tests (10 new, 3 rewritten) and 74 Python tests pass, and so does `validate_app_data.py`. The Simulator build has no code warnings. On throwaway iPhone 17 and iPad Pro 11 (M5) Simulators on iOS 27.2, the fixes were checked by launch arguments and with real taps from a scratch UI test, a separate Xcode project outside the repo, deleted afterwards. Random passage played a local copy of chapter 11, offline and muted. The app was stopped after every run and both Simulators were deleted afterwards. Screenshots are in [docs/phone-tests/2026-12-05-search-fixes](../phone-tests/2026-12-05-search-fixes/).

---

## Should fix

**1. The house can leave search switched on.** Only result rows put the keyboard away before opening (HomeView's `open()`). Every other way off Home pushed with the keyboard still up: the ?, the heart and the gear, Continue, the parayan row, Random passage and the chapter rows. After the house, iOS turned search back on, with an empty field and the keyboard up. AmritBani's navigation re-review found the same (its finding 1). Putting the keyboard away before the push fixed it; doing it in the house's closure or in HomeView's `onDisappear` did not.

*Answer:* Accepted. Every way off Home now goes through one helper, `ContentView.navigate`, which puts the keyboard away and then pushes. The chapter rows, Continue and the parayan row are buttons with a link's chevron, as result rows already were (`rowButton`). The ? calls it, Random passage calls it when its play starts, and the toolbar's heart and gear call it through the environment (`navigateTo`), on every screen. HomeView's own `open()` is gone.

Checked with real taps, search tapped open, then the push, then the house:
- **iPhone 17:** before the fix (a build of the commit before these fixes), a chapter row, Continue, the parayan row and Random passage each left search on after the house ([1](../phone-tests/2026-12-05-search-fixes/1-house-before-fix-search-back-on.png)); a result row didn't. After the fix, all five leave it off ([2](../phone-tests/2026-12-05-search-fixes/2-house-after-fix-search-off.png)). While the field is active on iPhone, the toolbar is hidden, so the ?, heart and gear can't be tapped then.
- **iPad Pro 11:** real taps didn't bring search back even before the fix: a tap on a row or a toolbar button ends the search first. The reviewer's iPad repro used simulated pushes. After the fix, a chapter row, Continue, the parayan row, Random passage, a result, the ? and the heart all leave search off ([3](../phone-tests/2026-12-05-search-fixes/3-ipad-house-after-help-search-off.png)). The gear couldn't be checked this way; see "Seen while checking" below.

*Fixed in:* ContentView.swift (`navigate`), AppToolbar.swift (`navigateTo`; the heart and gear are buttons), HomeView.swift (`rowButton`, the ? button), docs/spec.md 3.1.

**2. "-ies" plurals don't fold.** "story" didn't find "stories" (85 times in the book). The book has 41 such pairs, 236 occurrences in all (calamities, duties, difficulties, qualities, remedies and others). So "story" found chapters 1 and 41 but none of the seven titled "Stories of..." (21, 26, 29, 36, 40, 49, 50).

*Answer:* Accepted. `forms` turns a "y" after a consonant into "ies" and back, with the same three-letter limit on the shorter word. After a vowel the plain "s" does it ("day" and "days"). "story" now finds all nine chapters with a story in the title ([5](../phone-tests/2026-12-05-search-fixes/5-story-finds-the-stories-chapters.png)) and 188 units. All 41 pairs fold. A new test checks the fold goes both ways across the whole book: no asymmetric pairs among its words, about 8,100 now (the reviewer counted 7,670; hyphenated words now also count joined, nit 7a).

*Fixed in:* SearchLogic.swift (`forms`, `takesIES`), SearchLogicTests (story and stories, duty and duties, fly and flies, day and days, short words such as "dies" kept apart, the book-wide check), docs/spec.md 3.1.

**3. The 48 closing lines crowd results.** "Bow to Shri Sai - Peace be to all" ends every chapter and was searched: "peace" listed 78 units, 48 of them that line; "shri sai" 69 with 48. It's the reason the builder gave for skipping title units.

*Answer:* Accepted. Closing units are skipped, as title units are. "peace" now lists 30 units, none a closing line ([6](../phone-tests/2026-12-05-search-fixes/6-peace-no-closing-lines.png)); "shri sai" lists 21.

*Fixed in:* SearchLogic.swift (`init`), SearchLogicTests (`testTheClosingLineIsntSearched`, `testTheClosingLinesDontCrowdTheResults`), docs/spec.md 3.1.

**4. The placeholder is cut off, more than the app text doc said.** On the iPhone 17 the tapped field showed "Words from the book, like Shama s…", so the example was never whole on iPhone. On iPad the idle field showed "Words from the book, l…". The doc said it was cut only until tapped.

*Answer:* Fixed with the owner's shorter wording: "Search the book" (approved by Nikhil on Dec 5). It shows whole, idle and tapped, on iPhone ([11](../phone-tests/2026-12-05-search-fixes/11-placeholder-iphone-idle.png), [12](../phone-tests/2026-12-05-search-fixes/12-placeholder-iphone-tapped.png)) and iPad ([13](../phone-tests/2026-12-05-search-fixes/13-placeholder-ipad-idle.png), [14](../phone-tests/2026-12-05-search-fixes/14-placeholder-ipad-tapped.png)). Help keeps its "Shama snake" example.

*Fixed in:* HomeView.swift (the prompt), docs/app-text-for-review.md.

## Nits

**5. The list stopped at 200 without saying so.** "baba" ended at 6.76, in chapter 6 of 48; "sai" at 11.16.

*Answer:* Accepted. The plan the owner approved had no cap. Every unit found is listed: "baba" 1,843 units, through the Epilogue; "sai" 421. The results are a List, which builds rows as they scroll into view. Checked with real flicks: "sai" scrolled to its last rows in the Epilogue ([8](../phone-tests/2026-12-05-search-fixes/8-sai-scrolled-to-the-epilogue.png)), with 6 to 9 cells alive at any time. The Simulator recorded no hitch figures, so smoothness on a phone is for the phone check.

*Fixed in:* SearchLogic.swift (`maxUnits` gone), HomeView.swift (a comment), SearchLogicTests (`testEveryUnitFoundIsListedInBookOrder`, `testSaiInTheBookFindsSaiNeverSaidAndEveryOne`), docs/spec.md 3.1, docs/app-text-for-review.md.

**6. Chapter numbers found nothing.** "23", "xxiii" and "chapter 23" returned nothing, though the list shows "23".

*Answer:* Accepted. `namedChapter` puts the reading a query names first, before the chapters whose titles match. A reading's names are its numbers in digits and Roman numerals, and a joined key itself; the Epilogue's is its chapter line. "chapter" or "chapters" in front is optional, and "and" and "&" don't count.
- "23", "xxiii", "XXIII", "chapter 23" and "chapter xxiii" show chapter XXIII first ([7](../phone-tests/2026-12-05-search-fixes/7-23-chapter-xxiii-first.png)).
- "16", "17", "xvi", "16-17" and "Chapters XVI & XVII" find the 16-17 reading; "43" finds 43-44.
- "epilogue" finds the Epilogue. Its title is "Epilogue", so it was already found that way; now it also comes first.
- Chapter 39's line is "Chapter XXXIX & L", where L is the original's chapter 50. Names come from the reading's own numbers, not its line, so "L" and "50" both find this book's chapter 50.
- "1000" isn't a chapter, so it's searched as a word and finds 47.65 ("1,000").

*Fixed in:* SearchLogic.swift (`namedChapter`, `names`, `roman`), SearchLogicTests (a small book, and every reading's number and numeral in the bundled book), docs/spec.md 3.1, docs/app-text-for-review.md.

**7. Spec 3.1 didn't mention curly apostrophes.**

*Answer:* Accepted. It says the book's curly apostrophes and the plain one are the same.

*Fixed in:* docs/spec.md 3.1.

**7a. Small matching gaps, the owner's call.** "dont" didn't find "don't"; "snakebite" and "brahmajnana" didn't find "snake-bite" and "Brahma-jnana"; "1000" didn't find "1,000"; irregular plurals don't fold; typed accents ("Sāī") found nothing.

*Answer:* Accepted, but irregular plurals, as asked. Each fold applies to the book and to what's typed:
- An apostrophe inside a word goes and the word stays whole: "dont" and "don't" find the same 14 units, and "don" doesn't find "don't". The possessive fold comes first, so "baba" still finds "Baba's". One cost: "won't" reads as "wont", a word once in the book, so "wont" finds 16 units.
- A hyphenated word also counts joined: "snakebite" finds 23.26, and "brahmajnana" finds the 16-17 chapter row and 10 units. Its parts still find it alone. A hyphenated query finds the joined word or every part, so "snake-bite" still finds what "snake bite" finds. "sadguru" now finds 70 units, "Sad-guru" (41 times in the book) among them. A double hyphen in the book is a dash between words, so it doesn't join them.
- A comma between digits goes: "1000" finds 47.65.
- Accents fold: "Sāī" finds what "sai" finds.
- Building the index takes about 115 ms on the Mac in a debug build, against about 80 ms before, once and off the main thread. Only text that needs the new steps (non-ASCII, digits, a double hyphen) pays for them.

*Fixed in:* SearchLogic.swift (`words`, `pieces`, `chunks`, `withoutDigitCommas`, `cleaned`, `Wanted`), SearchLogicTests, docs/spec.md 3.1.

**8. Result rows' chapter line is low contrast.** Accent on card is 2.86:1 in Parchment, the default theme, against 4.5:1 for small text. Home's captions and chapter numbers already use it.

*Answer:* Moves to the accessibility pass, task #719.

*Fixed in:* not changed here.

**9. VoiceOver gets no announcement** when results arrive or "No sentences found" shows. The same as AmritBani.

*Answer:* Moves to the accessibility pass, task #719.

*Fixed in:* not changed here.

## Also done with these fixes

**10. A heading or summary opened from a result had only the thin mark in the margin,** while a sentence or note was underlined. The builder noted it as a known gap in 4fe1e58.

*Answer:* A marked heading or summary is now underlined as a marked sentence is, with the same thin mark. It's in ChapterView's marked styling, so it holds for any route that marks a unit, a search result or a favorite; a closing line opened from Favorites is underlined too. The lit highlight, the lit word and Follow are unchanged. 23.26, a heading, and 23.2, the summary, open underlined ([9](../phone-tests/2026-12-05-search-fixes/9-23.26-heading-underlined.png), [10](../phone-tests/2026-12-05-search-fixes/10-23.2-summary-underlined.png)). "Shama snake" still finds 23.2, 23.26, 23.32 and 23.47 ([4](../phone-tests/2026-12-05-search-fixes/4-shama-snake-four-results.png)).

*Fixed in:* ChapterView.swift (`markable`, `headingWords`, `lines`), docs/spec.md 3.1.

**11. The README still said "In design."**

*Answer:* It now says the app is built, runs on the developer's iPhone as a test build, and TestFlight is next.

*Fixed in:* README.md.

## The builder's three additions

The reviewer's view:
- **Dropping a possessive "'s": right.** 14 chapter titles say "Baba's". Its only other effect in the book is that "one's" (6 times) folds to "one".
- **Curly apostrophes as plain ones: right, and needed.** The book has 175 ’ mixed with straight ones, and the iPhone keyboard types ’. ‘ only ever opens a quote, so treating it as an apostrophe is harmless.
- **Skipping title units: right.** All 48 hold only the chapter line. The same reasoning covers the closing lines (finding 3), and it's why numbers found nothing (nit 6).

## Seen while checking

On the iPad, with the field active, the scripted first tap on the gear ended the search and moved the toolbar, so Settings didn't open. The same happened before these fixes, so it isn't new. Not checked by hand; not changed.

## Not checked

The reviewer didn't check, and these fixes didn't either:
- Anything that plays audio: Play from a result, opening a result while another chapter plays, places during play. Random passage was played muted, from a local copy, only for finding 1.
- iOS 17 and 18 (no runtime on this Mac), and iOS 26.3.
- Rotation, VoiceOver speech, and the scroll position on Back.
- Taps on a phone. The fixes were tapped on the Simulator by a scripted UI test; the reviewer's taps were simulated.
