# Accessibility fixes review: December 6, 2026

**Reviewer:** an independent agent (Claude Opus), given phase 2 of #719: the committed app changes 0edd5a0 to 1bd5912 (theme colors and the contrast script, tap areas and the player's layout, screen titles, About, VoiceOver and search, Downloads' layout) and the UI test changes then uncommitted (the test code review's fixes and the expected issues). It read the diffs, the run logs and lists, and one screenshot, measured some strings with AppKit fonts in throwaway scripts, and ran the contrast check. It used no Simulator and edited nothing.

**Result:** 1 must-fix, 2 should-fix, 4 nits. All fixed. Finding 1 changes what the owner asked for (VoiceOver moves when results arrive); the change and why are below for his OK.

**Checked and fine (reviewer):**
- Every theme's accent and secondary text are 4.5:1 or more on the page and on cards (the lowest, Parchment's accent on cards, 4.59:1); black or white on the accent is 5.07:1 or more.
- All seven list headers and notes take the theme's secondary color; no other system gray is left.
- The speed, Previous, Next, Follow, Start over, Downloads' buttons, About's links and Skip have 44-point frames with a content shape. Skip is about 8:1.
- ContrastCheckView, its route, the random passage's file-address rule and -SVFresh's delete are all debug-only. -SVFresh deletes the recordings folder before the store is made, and the store makes it again when it writes.
- The only Dynamic Type caps in code are the player's (the first accessibility size) and the drawn title's (XXXL), so the looked-at List flags don't hide a cap.
- Titles in code take the localized screenTitle and chapter lines the verbatim one; the drawn title hidden from VoiceOver stops the double reading.
- The pixel method's wide-button case really tests the fix: counted the old way it would land on the page at the card's corners, about 1.09:1.
- Every screen's marker and step is asserted; the reader growth check fails if the block is missing; the Follow test can fail.
- No new words on screen; About's label is A3's own words.
- The other new rules are narrow: the clocks, the voice sheet's crossing row, Settings-only "A" and "Aa", the four-line height rule. Contrast in a pass of its own loosens nothing.

**After the fixes:** Both Simulators, iOS 27.2, the Debug build with every fix: all twelve UI tests pass on the iPad Air 11-inch and then on the iPhone 17 (ten walk-throughs, testSweep, testThemes). The 162 logic tests and 74 pipeline tests pass, and so do the validator and the contrast check.

---

## Must fix

**1. VoiceOver was pulled off the search field while the person typed.** Each time the first result changed, focus moved to it. The search runs 200 ms after a keystroke, so that happened after most early letters ("s", "sh", "sha"), and VoiceOver read the whole row over the letter's echo. With a Braille or hardware keyboard the VoiceOver cursor also left the field being typed into.

*Answer:* Accepted. The owner asked for focus to move when results arrive; moving it while the person is still typing works against them, so it now moves when the search is submitted (the keyboard's Search key). If the results for those words are already on screen, VoiceOver moves to the first one then; if they're still coming, it moves when they arrive. While typing, VoiceOver stays in the field. "No sentences found" is said when nothing matches: once, at low priority, while typing (so the letter's echo isn't cut off), and at the default priority when the search is submitted. No new words. **For the owner's OK:** this is "when the search is submitted", not "when results arrive".

*Fixed in:* HomeView.swift (`onSubmit(of: .search)`, `submit`, `sayNothingFound`, `runSearch`), docs/app-text-for-review.md, docs/testing/test-plan.md.

## Should fix

**2. The "less than half in the clear" skip was broader than its reason.** The pixel check measures only the clear part, so skipping without measuring is needed only when too little is in the clear to measure. A three-line text with one whole line in the clear was passed unmeasured.

*Answer:* Accepted. Contrast on page content is expected only when less than 8 points of it is in the clear; anything more is measured there. Home's rows under the search field (y 825, under a field starting at 808) have no clear part and are still skipped.

*Fixed in:* AuditRules.swift (`isUnderABar`, `expectedReason`'s comment), docs/testing/test-plan.md, the test code review's answers to S1 and S2.

**3. The check that found "Chapters XLIII & X..." could no longer fail.** The drawn title is hidden from VoiceOver, so the audit can't see it, and flags on the system's title under it are expected. The fit is tight at XXXL, where the title stops growing.

*Answer:* Accepted. testSweep now checks every screen's title by size: the title's width in the headline style at that text size (XXXL at most), at 60% (its smallest), with 8 points to spare on each side, must fit between the top bar's leading and trailing buttons, from their frames. A title that wouldn't fit fails as cut off. Every screen's title fits on both devices at all three sizes in the final runs.

*Fixed in:* SweepTests.swift (`checkTitleFits`), docs/testing/test-plan.md.

## Nits

- **The docs had placeholders.** Fixed with the final runs' numbers.
- **The last Release build was from before ContrastCheckView.** Fixed: a Release build for the Simulator builds cleanly, and its binary has none of the test aids' strings (contrastCheck, SVFresh, SVBaseURL, check.wide).
- **Downloads at AX4 and AX5 with both Download and Remove showing** would put them side by side in about 350 to 400 points, more than an iPhone row's 330. Fixed: they're side by side where they fit and one under the other where they don't (ViewThatFits). The sweep doesn't reach that state (nothing is stored), so it was checked by reading the code only.
- **"…" as the looked-at lists' prefix marker** clashed with real labels ending in "…" (Home's Continue line, "Loading…"). Fixed: a prefix entry ends in "*".
