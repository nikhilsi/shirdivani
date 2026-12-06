# Test code review: December 5, 2026

**Reviewer:** an independent agent (Claude Opus), given the phase 1 test code of #719: commits 169456b (the UI test target, test names and launch aids) and 84e351a (the test plan and the first run). It read the code and the first run's result bundles, and ran nothing that changed the repo. It edited nothing. Phase 2 (the accessibility fixes) answered it in the same pass.

**Result:** 1 blocker, 7 should-fix, 7 nits. All fixed. One nit (the Debug build's VoiceOver value) is answered in the test plan, since it's how debug builds are meant to work.

**After the fixes:** Both Simulators, iOS 27.2, the Debug build with every fix: all twelve UI tests pass on the iPad Air 11-inch and then on the iPhone 17 (ten walk-throughs, testSweep, testThemes). The 162 logic tests and 74 pipeline tests pass, and so do the validator and the contrast check.

---

## Blocker

**B1. The pixel check's known failure was a bug phase 2 was always going to fix.** testPixelContrastMethod used Parchment's Download button (the accent on a card, 2.86:1) as the text it must fail. Deepening the accent (0edd5a0) made it 4.59:1, so the test would fail, and it never had a failure that stays put.

*Answer:* Accepted. A debug-only screen, `-SVOpen contrastCheck` (Views/Debug/ContrastCheckView.swift), draws text at known contrasts in fixed colors that don't follow the themes: Parchment's page, card and text, and its accent before and after Dec 5. The test measures four cases and each must be within 0.3 of its number: a known pass (10.78:1), a known failure (2.86:1), a row read as one whose faint line decides (2.86:1), and a wide button whose short word decides (4.59:1). On the iPhone they measure 10.79, 2.86, 2.86 and 4.58. The Download button stays in the test as the app's own text, and now must pass: 4.58:1 in Parchment's Downloads.

*Fixed in:* ContrastCheckView.swift (new, DEBUG only), ContentView.swift (the route), WalkThroughTests.swift (testPixelContrastMethod).

## Should fix

**S1. The 16-point margin above the search field hid a real failure.** Home's chapter number "1" at (36, 775, 10, 19) was skipped as under a bar, though it's drawn whole about 4 points above the field. It measured 2.86:1.

*Answer:* Accepted. The margin is gone. Page content is skipped only when less than 8 points of it is in the clear (S2), so text just above the field is measured. That "1" is the accent on a card, 4.59:1 since 0edd5a0. The rows under the field are still skipped: Home's "2" and "Object of Writing the Work" at y 825 to 846, under a field whose frame starts at 808.

*Fixed in:* AuditRules.swift (`isUnderABar`, `clearPart`, `bars`).

**S2. Tall reader paragraphs were never contrast-checked.** A paragraph's single text, such as (6, -491, 380, 2114) in chapter XI, touches an edge of the screen, and anything touching an edge was skipped.

*Answer:* Accepted. An element is skipped only when less than 8 points of it is in the clear (between the top bar and the player or search field, on the screen), too little to measure. Anything with more is measured in its clear part only (`measuredFrame`), so the bars' own glass and icons don't speak for it. A first version skipped anything less than half in the clear; phase 2's own review pointed out that the clear part could be measured, so it is. The comment on the expected issues says the same.

*Fixed in:* AuditRules.swift (`isUnderABar`, `measuredFrame`, `contrastOnScreen`, `expectedReason`'s comment).

**S3. Two ways the pixel measure misread.** A text read as one with texts inside it (Home's "Continue, Chapter XI, Similarly Saints..." at (40, 464, 740, 59)) was measured whole, so its dark headline decided. And the 0.5% was counted against the whole frame: on the iPad, Parayan's Start (780 by 75) measured 1.09:1 from the page at the card's corners, though its text is 4.39:1.

*Answer:* Accepted, both. A text with texts inside is measured by those, and the faintest decides. The 0.5% is counted against the pixels that aren't the background (at least 20), so a short word on a wide frame decides, not the corners. ContrastCheckView has a case for each (B1): the row read as one measures 2.86:1 (its faint line), the wide button 4.58:1 (its word).

*Fixed in:* AuditRules.swift (`contrastOnScreen`, `textContrast`), ContrastCheckView.swift, WalkThroughTests.swift.

**S4. The row rule let through any cut-off flag in a favorite or search row.** It passed the chapter line too, and in the run it passed "Once Shama was bitten by a poisonous snake." and "To the surprise of all...", which are whole on two lines.

*Answer:* Accepted. The rule now passes only a sentence that really reaches four lines: its height over the height of a line of its font (body, serif) at that text size, from the same fonts on the device, must be 3.5 lines or more. Flags on shorter rows fail unless a person has looked at them in the screenshot and found them whole; those are listed in SweepReviewed.swift with the date. On the iPhone two favorites are whole on two lines at the default size and on two and three at XXXL ("Once Shama was bitten by a poisonous snake." and "To the surprise of all..."), so those four flags are listed. At AX-XL both reach four lines (one cut there, one whole) and pass the rule. The iPad flags none.

*Fixed in:* AuditRules.swift (`expectedReason`, `sentenceLineHeight`), SweepReviewed.swift.

**S5. Nothing checked that a screen arrived.** open() slept 4 seconds; the playing screen's 30-second wait for a lit sentence was ignored; the keyboard step tapped only if the key appeared.

*Answer:* Accepted. Every screen in TestAids.screens names a marker: its top bar's title, the sheet's bar, a row's test name, the lit sentence, the card's image. open() waits for it (30 seconds for a playing chapter, 20 otherwise) and fails the test if it doesn't come. A step returns whether it worked: the results with the keyboard up check the keyboard is there; the keyboard-away step fails if the Search key doesn't appear or the keyboard doesn't go.

*Fixed in:* TestAids.swift (`Screen.ready`, `then`, `open`).

**S6. The Follow test couldn't fail its "into view" check, and "nothing lit" looked only at a trait.** The search test's "in view" looked at the whole paragraph.

*Answer:* Accepted. With Follow off, the test now swipes the page on, away from the sentence that was lit, and checks that sentence's own link is out of view. After Follow on, the sentence being read (read again from the lit block's value, since it moves on) must have its own link in view. "Nothing lit" is checked by the trait and by the pixels (no box of Parchment's highlight color in the reading area), six times over three seconds; the pixel check first sees the tint while Follow is on. The search test checks unit 23.32's own link. A sentence's link has the unit's address as its identifier (`shirdivani-unit://unit?id=<unit>`), not its value.

*Fixed in:* WalkThroughTests.swift (testFollowOffStopsTheHighlight, testSearchFindsShamaSnake, `unitLink`, `hasTint`, `hasBox`).

**S7. "No walk-through depends on the network" wasn't true, and the plan had stale claims.** The random passage picks among chapters by the network monitor, so offline on a fresh Simulator it opened nothing. data/raw and data/app aren't in git.

*Answer:* Accepted. In debug builds, with `-SVBaseURL` pointing at a file address (the Mac's copies), the random passage counts every chapter as reachable, as it would online; `-SVOffline YES` still acts offline. The test plan now says the UI tests need this Mac's data/app (to build) and data/raw/copies (to play on the Simulator, else they stream), and its stale lines are fixed: thirteen audited screens, the Follow and pixel walk-throughs as they are now, the expected issues as they are now.

*Fixed in:* PlaybackService.swift (`playRandomPassage`), docs/testing/test-plan.md.

## Nits

- **The voice sheet's rule passed any cut-off flag with no element.** Fixed: only while a row of the sheet's list does cross the screen's lower edge.
- **"A" and "Aa" passed for Dynamic Type on every screen.** Fixed: Settings only.
- **Nothing checked the reader's text really grows.** Fixed: testSweep checks chapter XI's title block at AX-XL is at least 1.5 times its default height. Chapter XI's title block is 31, 41 and 68 points tall on the iPhone (2.2 times) and 37, 49 and 74 on the iPad (2.0 times).
- **The audit walk-through didn't pin the text size.** Fixed: it launches at the default size, as its flags are filed.
- **testSearchClosesWhenLeavingHome checked once, after a second.** Fixed: every 0.2 seconds for three seconds.
- **-SVFresh left recordings on the phone.** Fixed: it also deletes the app's recordings folder (DownloadStore.folder). On the Simulator with the Mac's copies nothing is kept anyway (a download keeps only an HTTP 200), but a device streams and keeps chapters, and the next one is fetched.
- **The Debug build has VoiceOver read "lit 11.11" on the lit paragraph.** Answered: that's the test value, debug builds only. The test plan now says VoiceOver by hand uses a Release or TestFlight build.

## Found while fixing

- **Contrast flags with no element on Home.** In one full audit pass the audit lost the element of its contrast flags on Home's rows under the search field. A contrast-only pass names them ("2" and "Object of Writing the Work" at y 825; on a first launch "Sai Baba's Sanction and Promise" at 806), under the field's glass. testAccessibilityAudit now audits contrast in a pass of its own, so every contrast flag has its element and its rule.
- **The word check saw the player.** Since Parchment's accent is within 16 of the bar color in each channel, the Highlight each word test found a "word" in the Play button, where the lit paragraph's frame runs on under the player. It now looks only at the clear part of the lit blocks.
