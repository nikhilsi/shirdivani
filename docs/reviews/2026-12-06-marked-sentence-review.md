# Marked sentence review: December 6, 2026

**Reviewer:** an independent agent (Claude Opus), cold, given commit a1a191b (phone test T20: the sentence a search result or a favorite opens at gets a soft tint and lands about a third down). It read the diff and recomputed the contrast script's numbers in its own script (WCAG luminance, CIE Lab, CIEDE2000). It ran the logic tests, the pipeline tests and the contrast check. On its own iPhone 17 Simulator (iOS 27.2), from a worktree of a1a191b, it ran the three new walk-throughs, then a mutant build whose mark never ends. It also ran the pixel method on the before and after screenshots. It edited nothing in the repo and deleted its Simulator after.

**Result:** 0 must-fix, 4 should-fix, 7 nits. Fixed: should-fix 1 to 3 and nits 2 to 7. Should-fix 4 is about the look: it stays as asked, with the script's bars explained and a look added to T20's re-test. Nit 1 was tried and taken back. The guard it asked for broke the iPad, and the iPad showed the risk it guarded against doesn't happen (below).

**Checked and fine (reviewer):**
- Where marked units land matches the commit: 28%, 29%, 34% and 18% at the default size, 31%, 23%, 34% and 29% at AX-XL. The heading (its start is exact) lands right at a third.
- The pixel check: in screenshot 1 (before) the tint's color fills at most 1 row of the reading area, 24 needed; in screenshot 4 (after) it runs 81 rows. The page and card colors are more than 16 off in a channel. It fails before the fix and passes after, for the right reason.
- The contrast script's math: sRGB linearization, the D65 matrix, Lab's f(t), CIE76 and the WCAG ratio. All four tints are the accent at 16% over the page, rounded.
- Secondary text on the tint would be 4.06 to 4.59:1, so drawing marked text in the primary color is needed. Primary on the tint is 9.46:1 or more.
- Follow, Continue and the random passage are unchanged: keepInView keeps its target and the range. `open()` takes the new path only when `start == markUnit`, which only the favorite route gives (search and Favorites both use it). The lit word and `savePlace` are untouched.
- When the marked unit is lit, the lit look wins (FlowingPiece, `markable`, `blockView`).
- A play elsewhere lighting another sentence of the same paragraph (screenshot 10): the marked sentence keeps its tint and underline, and the block shows the lit bar. The 2-point mark was hidden that way before this commit too.
- Headings, summaries, notes and closing lines get the same look (screenshot 12). The title can't be marked.
- No new words on screen. The sweep screen is ready on its debug value: 21 screens and 20 second looks.
- The new logic test would catch the clamp coming back.

**After the fixes:** all fourteen UI tests pass on a new iPhone 17 Simulator (iOS 27.2), deleted after: the twelve walk-throughs, testSweep (21 screens) and testThemes (21 screens in four themes), with no issue left. Marked units now land at 28%, 29%, 35% and 18% at the default size and 31%, 23%, 35% and 29% at AX-XL (the heading's two moved a point with nit 2's offset). The three walk-throughs this change adds or changes also pass on a new iPad Air 11-inch (M4) Simulator, deleted after. The 182 logic tests and 74 pipeline tests pass, and so do validate_app_data.py and check_theme_contrast.py.

---

## Should fix

**1. testPlayEndsTheMark couldn't catch a mark that doesn't end.** Once 23.32 is lit, `blockView` reports "lit 23.32" whether or not the mark has ended, and FlowingPiece draws the lit look first. So neither the debug value nor the pixels could tell. The reviewer's mutant (`marked` always returning `markUnit`) passed the test.

*Answer:* Accepted. After the pause the test turns Follow off, which draws nothing lit. Then no block may be marked, and 23.32's part of the page may show no marked tint. The same mutant now fails it ("the mark ended when the play started": 1 marked block, not 0). The app as it is passes. The lit unit is now read before the pause (nit 5).

*Fixed in:* WalkThroughTests.swift (`testPlayEndsTheMark`), docs/testing/test-plan.md (walk-through 12, the T20 section).

**2. "Lighter than the highlight" is wrong in Dusk.** There the tint is darker than the highlight (luminance 0.034 against 0.060). The spec, the reader's header comment and the commit message said "lighter".

*Answer:* Accepted. Both sit above Dusk's dark page, and the tint is nearer the page. The spec and the reader's header now say "softer than the highlight: nearer the page's own color", as AppTheme did. The spec's sentence no longer reads as if being lighter meant "being read". a1a191b's message can't change, so this answer corrects it.

*Fixed in:* docs/spec.md 3.7, ChapterView.swift (its header).

**3. Walk-through 11 in the test plan described another check.** It said "at least a line below the top bar". The test checks 15% to 50% of the reading area and two lines above the player.

*Answer:* Accepted. It now says what the test checks, including the summary's own bound (below, "Seen while fixing").

*Fixed in:* docs/testing/test-plan.md (walk-through 11).

**4. Marked and lit differ mostly by lightness in Sattva, Parchment and Lotus.** The two underlines look the same (accent against bar color, CIEDE2000 1.7, 3.0, 0.0 and 1.1). In Sattva and Lotus the tints share a hue (1.16:1 apart; CIEDE2000 9.3 and 9.8). The script's bars sit just under the values reached, so they stop the tint getting worse but don't show it's clearly different. Side by side the two can be told apart. Alone, a tinted and underlined sentence could pass for the one being read; the margin differs most (a 2-point mark in the secondary color against the lit 4-point bar).

*Answer:* Partly accepted. The look stays as asked: a soft tint lighter than the highlight, "for example the highlight color at reduced opacity, or the accent at a low opacity". Both share the highlight's hue in these three themes. The accent was the pick because in Dusk it gives another color. Besides the tint, the two differ in the margin and in the lit word's box. A lit sentence also means a chapter is playing. The script now says its bars were set just under the Dec 6 colors and that the eye judged "clearly different", in the side-by-side screenshots. T20's re-test asks Nikhil to open a marked sentence in Sattva and Lotus with nothing playing. If it passes for the sentence being read there, the next step is a different underline for the mark, such as a dotted one, which is his to choose.

*Fixed in:* scripts/check_theme_contrast.py (its docstring), docs/phone-tests/results.md (T20's re-test).

## Nits

- **Anchors far outside 0 to 1 are untested.** Where a block is about as tall as the screen, `a` gets large, and an error in either height would be multiplied by it. *Answer:* Tried, then taken back. A guard keeping `a` in range when the block was within a tenth of the screen's height broke the iPad. There 23.32's paragraph is 965 points tall in a 960-point page. With the guard it opened at the paragraph's top, with 23.32 about 7% down. Without it, `a` is about -46 and 23.32 landed at 30%, against a 33% target. The heights are SwiftUI's own layout sizes, so nothing was multiplied. ReaderLogic's comment now says so, in place of "whatever a is", and a logic test pins the iPad case.
- **A heading's first line is 12 points below its block's top, not 6.** *Answer:* Fixed. On the iPad the heading's element starts at the block's top (406, exactly the target), so its text starts at 418.
- **The landing list was lost on a failure.** *Answer:* Fixed. A Swift defer doesn't run when XCTest stops a failing test, so the test now measures everything first, keeps the list, then checks.
- **"A third of the way down", where sentences land at 28% to 29%.** *Answer:* Fixed: "about a third". A sentence's start is estimated by characters and lands about a line high. ReaderLogic's comment says 23.32 lands at 175 against 203.
- **testPlayEndsTheMark could flake** if the 3-second sentence ended before the pause. *Answer:* Fixed: the lit unit is read before the pause.
- **Only the iPhone was run.** *Answer:* The three walk-throughs this change adds or changes also pass on an iPad Air 11-inch (M4) Simulator (iOS 27.2), deleted after. At the default size 23.32 lands 30% down, 26.60 27%, the heading 34% and the summary 12%; at AX-XL 30%, 29%, 34% and 19%. [Screenshot 14](../phone-tests/2026-12-06-marked-sentence/14-after-ipad-23.32-parchment.png). The full sweeps weren't run on the iPad.
- **Prose.** *Answer:* Fixed: each sentence it named is rewritten without the tacked-on clause.

## Seen while fixing

On the iPad the summary 23.2 lands 12% down. It sits just under the chapter's title, and the page can't scroll it lower. The landing test now asks the summary only to be a line or more below the top bar; the 15% to 50% check stays for the sentences and the heading.
