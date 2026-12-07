# Device run review: December 6, 2026

## The device run

The first run of all fourteen UI tests on Nikhil's iPhone 15 Pro (iOS 27.2.1, 393 by 852 points), the Debug build of 3b48264, the recordings streamed: 11 passed, 1 skipped and 2 failed, in 47 minutes.

- **Passed:** the ten other walk-throughs (Follow, leaving Home with search open, the saptah's Day 1, Mark read and unread, the random passage, a favorite, Highlight each word, the pixel check, the audit's 52 screens with no issue left, Play ends the mark), and testSweep with no issue. The pixel check's known numbers measured 10.79, 2.86, 2.86 and 4.58:1, as on the Simulators. The reader's title block grew 2.2 times at AX-XL (31 to 68 points).
- **Skipped:** testSearchFindsShamaSnake, which types; typing on an iOS 27 device drops letters (FB24932647).
- **Failed:** testMarkedUnitLandsInView and testThemes, below. Neither showed on the iPhone 17 or iPad Simulators. A new iPhone 15 Pro Simulator (iOS 27.2) shows both, to the point, so it's now in the test plan's run list.

**1. testMarkedUnitLandsInView: two causes.**
- At AX-XL, 23.32's first line was at y 6620, 6,507 points below the top bar, with chapter XXIII's earlier yoga story on the screen. The test's screen recording shows why. The phone opened the app on its side, and 23.32 landed in view there, tint and all. Two seconds later the app turned upright. The page kept its offset in points while the text flowed again into a narrower column, about twice as tall, so the offset now pointed far up the chapter. The sweep's screen of the same sentence was taken upright, and was fine. On the Simulator, opened on its side and turned upright, 23.32 ends at y 6620, the same point.
- At AX-XL, 26.60 landed at y 142, 5% down. Its start in its 19,145-point paragraph was estimated by characters at 0.5274 of the way down; the text's own layout puts it at 0.5193, 155 points higher, so the page went that much too far. The Simulator gives y 142 too. On the iPhone 17's wider column the same estimate happened to land at 23%.
- The reader is a plain VStack, so the older note about a lazy stack guessing the heights of rows it hasn't drawn doesn't apply.

**2. testThemes: "Om Sai SatCharitra" in the voice sheet at 1.85:1 (1.41 in Dusk), at (42, 841, 146, 20).** On iOS 27 the sheet floats 8 points above the screen's lower edge. On the 852-point screen the sheet's list ends at 844, so 2.9 points of that name show. The pixels measured, 841 to 852, are the sheet's rounded edge and the dimmed page past it. Nothing is wrong on the screen: the audit measured a row the sheet's own edge hides.

## The fixes

- 92f66f2: a marked sentence's start is read from the text's own layout (Text.Layout); once the page settles it's checked, and landed again once if more than a line off; when the width changes it lands again, unless the reader has scrolled since. The walk-throughs run upright, and walk-through 11 adds 23.32 opened on its side and turned upright.
- 412a129: a narrow expectation for the voice sheet: contrast on a text in its list with less than 8 points showing above the sheet's visible bottom.
- 6b7e3c6: the review's fixes (below).
- fcc746f: the drawn titles on narrow iPhones, from AmritBani (below, "Seen while fixing").

## The review

**Reviewer:** an independent agent (Claude Opus), cold, given 92f66f2 and 412a129 and the device run's result bundle, attachments and screen recording. It read the diffs and the code around them, ran the logic tests (195) and the pipeline tests (75), and built the app. On its own iPhone 15 Pro Simulator (iOS 27.2, 393 by 852), deleted after, it ran testMarkedUnitLandsInView (passed, with the commit's numbers) and probes: a turn and a turn back at seven timings, scrolling then turning, a drag then a turn, 26.60 turned at both sizes, the voice sheet's geometry, and one change of the text size with simctl. It ran no sweep, nothing on a device and nothing on the network. It edited nothing in the repo and removed its worktree.

**Result:** 1 must-fix, 3 should-fix, 7 nits. Fixed: the must-fix, the three should-fix and nits 5 (in part), 6, 7, 8 and 11. Declined with reasons: nits 9 and 10.

**Checked and fine (reviewer):**
- The causes the commits give are borne out by the device evidence: the recording shows 23.32 marked and in view on its side, then the turn and the yoga story; 26.60 landed 161 points short of its target, as the 155-point error in the estimate predicts; and in the Lotus screenshot the sheet's edge sits at about 844 with no glyph of "Om Sai SatCharitra" showing (its probe: the list from 403.7 to 844.0, the name from 841.1 to 860.6).
- UTF-16 counts: the built book's 6,023 units are ASCII plus U+2018 and U+2019, so every count agrees; `utf16Start` joins units as FlowingPiece does.
- iOS 17: Text.Layout, Text.LayoutKey and CharacterIndex are marked iOS 17.0 in the iOS 27.2 SDK, and the changed files build with no warnings. Without a layout the code falls back to the estimate and skips the check. Not run on iOS 17 or 18 (no runtime here).
- Place saving is untouched: marked opens use `.nowhere`. In a chapter followed into, `block(of:)` is nil, so no landing starts. The mark ends with this screen's play, and Follow's scroll counts as a scroll.
- Scrolling cost: FrameStore isn't observable, so nothing redraws, and only the piece holding the marked unit reads its layout. Not profiled.
- The landing test fails on the old code, and would fail without the re-landing (6643). Without the measurement it fails only on the 393-point Simulator (26.60 at AX-XL, 5%), which the run list now includes.
- The voice sheet's expectation applies only there, only to contrast, and only to text with less than 8 points showing. Its rows share one style (VoicesView.row), which testThemes measures in full on the Voices screen.

---

## Must fix

**1. A width change during a landing was ignored, so the unit could still end 6,600 points down.** The width handler acted only when `frames.landed` was set, and a landing cleared it for 0.6 seconds. A second turn in that window was dropped: the landing in flight checked the unit before it and recorded the page after it, at the new width, and never brought it back. The reviewer's probe (opened upright, turned on its side, turned back) left 23.32 at y 6643 (1142%) in 4 runs of 4 with 500 to 650 ms between the turns, and at 32% with 0, 300 or 900 ms. It also noted that an iPad window being resized sends width changes all the way through, so "resizing the iPad's window puts it back" wasn't shown.

*Answer:* Accepted. Each landing now has a number (FrameStore.landing). A newer one takes over, and every step of an older one stops, as does every step once the mark has ended. What starts a landing again is now the content itself flowing again: its frame changing size, whatever the cause (finding 2). A run of changes, as a window being resized sends, lands the unit once, a quarter second after the last. Walk-through 11 adds the reviewer's case: 23.32 turned on its side and back upright 0.6 seconds apart. An iPad window can't be resized from XCUITest, so that isn't tested, and the spec no longer names it; a resize changes the content's size just as a turn does.

*Fixed in:* ChapterView.swift (`landMarked`, `reader`, FrameStore), WalkThroughTests.swift (`testMarkedUnitLandsInView`), docs/spec.md 3.7.

## Should fix

**2. A text-size change while the page was open lost the marked unit.** Only a new width brought it back, but a new text size makes the text flow again at the same width. The reviewer's simctl change to AX-XL with 26.60 open left a later paragraph on the screen and no mark. Such a reflow could also move the page at the same width and be read as the reader scrolling, so the commit message's "a move at the same width is the reader's" wasn't strictly true.

*Answer:* Accepted. The content's frame now decides both: a change in its size means the text flowed again and the unit lands again; a move of more than 8 points with its size unchanged means the reader scrolled (ReaderLogic.scrolledSinceLanding takes the height too, with a logic test for a taller page at the same width). The same simctl change on an iPhone 17 Simulator now leaves 26.60 a third of the way down, tint and all. The spec says the sentence goes back there when the text flows again, the phone turning or the text size changing. This answer corrects 92f66f2's message.

*Fixed in:* ChapterView.swift (FrameStore.contentMoved), ReaderLogic.swift, ReaderLogicTests.swift, docs/spec.md.

**3. "Scrolled, then turned, the page stays" had no test, and neither did the check after a landing.** A build that always landed again would yank the reader back on every turn and still pass. The check never fired on any Simulator, so nothing exercised it.

*Answer:* Accepted. Walk-through 11 adds two cases. 23.32 is scrolled away with two swipes, turned on its side and back, and must stay above the top bar, where the reader left it. 26.60 opens with `-SVLandByEstimate YES`, a new debug aid that makes the first scroll go by the estimate, as one made before the text's layout is in would; the check must then land it 15% to 50% down. On the 393-point Simulator the estimate alone leaves it 5% down (y 142), and with the check it lands at 32%.

*Fixed in:* ChapterView.swift (`landsByEstimate`), ContentView.swift (the list of aids), WalkThroughTests.swift, docs/testing/test-plan.md (walk-through 11, the launch aids).

**4. The test plan pointed three times to a section that didn't exist** ("Dec 6, below").

*Answer:* Accepted. The section is there now: "The first device run (Dec 6, 2026)", with the phone's results, both causes, the fixes and the runs.

*Fixed in:* docs/testing/test-plan.md.

## Nits

- **5. The check can fight the reader.** Neither the check nor a landing after a turn looked again at whether the mark was still on or the reader had scrolled. *Answer:* Partly accepted. Every step of a landing now stops if the mark has ended or a newer landing has begun (finding 1), and a landing after a turn starts only if the reader hasn't scrolled since the last one. A reader who grabs the page in the first half second after opening can still be pulled back once by the check. Telling that scroll from a late layout in the same moment needs the scroll's phase (iOS 18 only) or a guess at timing, and the check is what puts right a first scroll made before the text's layout is in (finding 3's case), so it stays.
- **6. `scrolledSinceLanding` was never reset.** Opening again (onAppear on the way back from a pushed screen) landed the unit but left the flag set, so the next turn left it alone. *Answer:* Fixed: every landing clears it.
- **7. The orientation was set only in setUp.** The device opened the app on its side 30 seconds into the test; whether an orientation set once holds against the phone's sensor isn't known. *Answer:* Fixed: `launch()` sets it at every launch, upright unless a case asks otherwise.
- **8. The audit rule failed open** when the list's frame had no height (`return 0`, so every contrast flag in the list would pass). *Answer:* Fixed: it returns nil, and the rule doesn't apply.
- **9. Two definitions of the sheet's bottom.** The older cut-off rule uses the screen's edge (852), the new contrast rule the list's (844). *Answer:* Declined. The brief for this change was to loosen nothing else, and moving the older rule's edge up to the sheet's would let one more case through. The two differ only for a row ending in the 8 points between the two edges, which hasn't happened; there a flag would stand and fail the run, the safe way.
- **10. Texts with 8 points or more showing are still measured partly outside the sheet.** `clearPart` stops at the window's bottom, so up to 8 points of the sheet's edge and the page past it are in the measured area, and a row flagged whole would measure its name over 841 to 852 and fail falsely. *Answer:* Declined for now. Each case it names fails closed: a false failure, not a hidden one. The measured area is shared by every screen's contrast check, and clipping it for this one list needs the screen passed down to it. If a false failure shows up, that's the fix.
- **11. Prose.** *Answer:* Fixed: `shownInVoiceSheet`'s comment and the test plan say the text is counted between the list's top and the sheet's visible bottom. The commit message's "a move at the same width is the reader's" is corrected in finding 2's answer.

## Seen while fixing: the drawn titles on narrow iPhones

The AmritBani session found its drawn titles cut off with "..." on narrow iPhones, where no audit can see them (the drawn title is hidden from VoiceOver), and fixed them in its 80384e9 and that commit's review. Here the titles were looked at by eye and measured from the screenshots, on the iPhone 15 Pro Simulator (393 points) and a new iPhone SE (3rd generation) Simulator (375 points, iOS 27.2), at the default size, XXL, XXXL and AX-XL. The titles were the five longest chapter lines (Chapters XLIII & XLIV, Chapters XVIII & XIX, Chapters XVI & XVII, Chapter XXXIX & L, Chapter XXXVIII). ShirdiVani's About screen is titled "About", which is short.

- **393 points, before:** every title whole and readable at every size. From XXL up the bar gives the title about 129 points, and "Chapters XLIII & XLIV" shrinks to about 0.6 of the headline, right at the one-line title's floor.
- **375 points, before:** cut off at XXL, XXXL and AX-XL: "Chapters XLIII &...", "Chapters XVIII &...", "Chapters XVI &...", "Chapter XXXIX...". The bar gives the title about 111 points there. Whole at the default size; "Chapter XXXVIII" whole at every size.
- **Why testSweep didn't show it:** it runs at the default size, XXXL and AX-XL, not XXL, and only on the run list's phones, none of them 375 points wide. Run on the SE, its old rule (60% of the headline, 8 points beside the buttons) would have failed "Chapters XLIII & XLIV" at XXXL and AX-XL (150 points needed of 145), but it never looks at XXL, where the title is already cut. The bar leaves the title about 17 points beside its buttons, not 8: the drawn titles end 33 to 35 points inside the gap between the buttons, on both phones.
- **Fix:** AmritBani's title, ported: one line in the headline style when it fits, or else two lines in the footnote style, kept at the standard size and shrunk to 60% at most (AppToolbar's ScreenTitle). testSweep's title check now checks that, with 17 points a side, and also opens the four next-longest chapter lines at every size.
- **After:** on both Simulators every one of the five is whole at all four sizes. On the SE, from XXL up, the four longest take two lines of 13-point text ("Chapters XLIII" over "& XLIV"), and "Chapters XLIII & XLIV" does at the default size too; the others fit on one line there. On the 393-point phone only "Chapters XLIII & XLIV" takes two lines, from XXL up; the rest stay on one. "Chapter XXXVIII" is on one line everywhere. The VoiceOver-only list of a paragraph's sentences (SentenceChooser) is titled with the chapter line too. XCUITest can't open it, so it wasn't seen; it has only Done in its bar, so it has more room than a chapter screen.
- **Not changed:** the run list doesn't gain a 375-point Simulator; whether it should is Nikhil's call. testSweep's title check now uses the bar's real margins, on whichever phone it runs.

## Seen in the final runs: two failures on the 393-point Simulator that main has too (not changed)

Both were fixed on Dec 7, in the tests, not the app: "The two failures on the 393-point Simulator, fixed", below.

The full suite on the iPhone 15 Pro Simulator fails three tests, from two causes. Neither is this change's: origin/main (3b48264), built in a worktree of its own, fails both the same way on the same Simulator. Both pass on Nikhil's iPhone, the same size, in the device run. Neither shows on the iPhone 17 Simulator.

1. **Home's chapter number "1" in Dusk, 4.14:1** (testThemes and the walk-through audit, the same flag). It's the last row on Home, at (36, 772, 10, 19), above the search field at the bottom. The search field's glass pill is drawn from about y 776, ten points above its accessibility frame (786), so only the top 4 points of the "1" show. The "under a bar" rule goes by the frame, so it measures the 14 points from 772 to 786, mostly glass, and the Simulator's glass there measures 4.14:1 in Dusk; the phone's measured 6.51:1. The light themes measure 4.58 to 4.86 on both and pass. A probe measuring only the pixels (no audit) gave the same numbers on main and on this branch, theme by theme, twice each.
   - *Not changed:* excusing it would move the shared "under a bar" rule's edge up to the drawn glass, which loosens it on every screen with the search field. The brief for this change was to loosen nothing else. Proposed for Nikhil: measure the search bar from its drawn glass, not its frame (as the voice sheet's rule now does for that sheet), or keep Home's last row clear of the search field.
2. **testSearchClosesWhenLeavingHome: "the parayan screen opened" fails.** With search open and the keyboard up, the test taps Today's parayan at the top quarter of its row, (196, 449). That's 29 points above the search field (478), and on this Simulator the parayan screen doesn't open. On the iPhone 17 Simulator the field sits 22 points lower. Three runs on this branch and one on main all fail the same way.
   - *Not changed:* where the test taps is chosen by what a person can reach (its comment, from the Dec 5 probe), and the phone passes as it is. Proposed for Nikhil: probe where a tap on that row works on the 393-point Simulator, and tap there, or check the row's caption instead.

## After the fixes

All on the Debug build with every fix, recordings from data/raw/copies, on Simulators made for this work (iOS 27.2) and deleted after:
- **iPhone 17:** all fourteen UI tests pass, with no issue left in the audit, testSweep (21 screens at three sizes, 20 second looks and the four long chapter lines' titles) or testThemes.
- **iPhone 15 Pro:** 11 pass and 3 fail, from the two causes above that main has too. (Fixed Dec 7, below.) testSweep, testMarkedUnitLandsInView and the voice sheet's rule pass: testThemes expects "Om Sai SatCharitra" in all four themes ("2.9 points of it showing") and overrules nothing new.
- **iPad Air 11-inch (M4):** testMarkedUnitLandsInView, testPlayEndsTheMark and testSearchFindsShamaSnake pass.
- **Where the marked units land** (23.32, 26.60, the heading 23.26 and the summary 23.2, as a share of the reading area):

| | Default | AX-XL | Turned upright | Turned and back | First scroll by the estimate | Scrolled, then turned and back |
|---|---|---|---|---|---|---|
| iPhone 15 Pro, before (3b48264) | 27, 29, 35, 19% | 27, 5, 35, 30% | 1138% | not run | not run | not run |
| iPhone 15 Pro, after | 32, 32, 35, 19% | 32, 32, 35, 30% | 32% | 32% | 32% (5% by the estimate alone) | stays at y -1032 |
| iPhone 17, after | 32, 32, 35, 18% | 32, 32, 35, 29% | 32% | 32% | 23% | stays at y -1055 |
| iPad, after | 32, 32, 34, 12% | 32, 32, 34, 19% | 32% | 32% | 29% | stays at y -974 |

  The summary sits under the chapter's title, where the page can't scroll it lower. On the iPhone 17 and the iPad the estimate alone lands within a line of the target, so the check leaves it; on the 393-point phone it moves 26.60 from 5% to 32%.
- **A text-size change** with 26.60 open (simctl, default to AX-XL, iPhone 17): it lands again a third of the way down.
- **Titles:** as above, whole at every size on the 393- and 375-point Simulators.
- The 195 logic tests and the 75 pipeline tests pass, and so do validate_app_data.py and check_theme_contrast.py.

**To rerun the two failed tests on Nikhil's iPhone:** `cd ios/ShirdiVani && xcodebuild test -project ShirdiVani.xcodeproj -scheme ShirdiVani -destination 'id=00008130-001A6502269A001C' -derivedDataPath /private/tmp/sv-device-rerun -only-testing:ShirdiVaniUITests/WalkThroughTests/testMarkedUnitLandsInView -only-testing:ShirdiVaniUITests/SweepTests/testThemes`.


## The rerun on Nikhil's iPhone (Dec 7, 2026, 6:10 to 6:27 AM PT)

With Nikhil's OK, the phone upright and untouched, at 93d3c7f: `testMarkedUnitLandsInView` passed (105 s) and `testThemes` passed (903 s). Both device failures are fixed on the device itself.

## The two failures on the 393-point Simulator, fixed (Dec 7, 2026)

The two failures above ("Seen in the final runs") that only the iPhone 15 Pro-size Simulator showed, now that it's in the run list. Probed on a new iPhone 15 Pro Simulator (iOS 27.2, 393 by 852 points), deleted after, at 1805eaa, with a probe test kept out of the repo. No app code changed.

**1. Home's chapter number "1" in Dusk, 4.14:1: a measuring artifact.**
- *What was measured.* With Continue and a parayan showing, Home's first screenful ends on chapter I's row, (16, 754.7, 361, 52). Its "1" is the text (36, 772.5, 9.7, 18). The search field's frame is (28, 786, 337, 28), and its glass pill is drawn at (28, 776, 337, 48), the field's container in the accessibility tree. The rule measured from 772.5 to the field's frame at 786. In 2-point slices: 772.5 to 776.5 is the card above the digit (1.00:1; a text's frame starts above its digit), 776.5 to 778.5 is the digit's tip beside the glass's corner (6.51:1 in Dusk, the accent's own number on a card), and below that the glass hides it (2.32, 1.30, then 1.0). In the screenshot only that tip of the "1" shows. Fewer than 20 of the measured pixels were the digit's, so the measure's 20th fell on the glass's edge. The light themes measured 4.58 to 4.86 the same way, passing by luck.
- *Why not an app fix.* The row isn't stuck under the field: it's where the first screenful ends, and a list longer than the screen always has a row there. Scrolled to its end, Home's last row (Epilogue) ends at y 746, 30 points above the glass. The "1" is hidden by the glass, not drawn faintly. A bottom inset would change only the list's end, which is already clear. Taps on chapter I's row above the glass at rest (y 758, 766 and 772) didn't open it either (item 2): it's a row to scroll to, like the "2" under the field.
- *Fix.* The rule's clear area now ends at the top of the search field's glass, read from the tree, not at the field's frame (AuditRules' searchGlassTop): the field's container that is as wide as the field, centered on it and at most 12 points taller on each side. Only the search field, and no margin; without such a container, the field's frame, as before. The "1" then has 3.5 points in the clear and is skipped as under a bar. A text drawn whole above the glass is still measured whole, as S1 asked: on a first launch, Home's "2", 4 points above the glass, is (the review). On the iPhone 17 the change moved nothing in the audits' lists.
- *Cost.* One snapshot of the window, 0.03 to 0.05 seconds, beside clearPart's own 0.3.

**2. testSearchClosesWhenLeavingHome: the field's bar takes taps above its glass.**
- With the keyboard up the top bar hides and Home moves up: Today's parayan is at (16, 422, 361, 106), the field at (8, 478, 317, 28) on the keyboard (from y 568), and its glass at (8, 468, 317, 48). The test tapped the row's top quarter, y 449, 19 points above the glass. Taps at y 433, 436, 440 and 444 opened the parayan screen; 449 and 465 didn't, and the screen stayed as it was, search open and the keyboard up. So neither the keyboard nor the drawn field covers that spot: the field's bar takes taps 20 to 24 points above its glass. XCUITest's isHittable said yes all along; its hit test doesn't see that band. At rest the same band covered chapter I's row (item 1).
- On the iPhone 17 the field sits 22 points lower, so the same tap was 41 points above the glass. Nikhil's iPhone, the size of this Simulator, passed as it was; why (its keyboard's height, perhaps) wasn't looked at.
- *Fix.* The test first drags Home up, slowly and held at its end so it doesn't coast, until the row is just under the top bar; then opens search; checks, on an iPhone, where the field is below the row, that the whole row is 44 points or more above the field's frame; and taps the row itself. Here the row is then at y 85 to 191 with search open. What it proves is unchanged: search open with the keyboard up, a row tapped, the house, and search stays closed for three seconds.

### The review

**Reviewer:** an independent agent (Claude Opus), cold, given the diff, the background above and this work's probe log and screenshots as evidence to check. In a worktree of its own, on its own iPhone 15 Pro Simulator (iOS 27.2), both deleted after, it ran the changed walk-through 4 times (all passed), the same walk-through on an app with the keyboard's put-away (`resignFirstResponder` in ContentView.navigate) taken out (it fails at "search stays closed", so the scroll hides nothing), and probes of its own: Home and Home on a first launch at the default size, XXXL and AX-XL, search results with the keyboard up and put away, the moment the keyboard comes up, and the elements beside the field. It ran no sweep and nothing on a device. It edited nothing in the repo.

**Result:** no must-fix, 3 should-fix, 4 nits. It found both rulings right: the digit's own color measures 6.5:1, so the 4.14 came from the glass, and a bottom inset changes only the list's end, which is clear. Fixed: the three should-fix and nits 1 and 2. Not changed, with reasons: nits 3 and 4.

**Checked and fine (reviewer):**
- The glass container is the drawn pill: 776 at rest at all three sizes (around a field 33 points tall from XXXL up), 468 in the tree and about 467.7 in the pixels with the keyboard up. With the keyboard up at AX-XL the field is (8, 455, 317, 61) with no taller container, and the glass is drawn at 455, so falling back to the frame is right.
- The element's frame matched the snapshot's 10 times in 10 in each of 12 states, and in 6 reads right as the keyboard came up. A mismatch falls back to the strict side.
- On a first launch, Home's "2" at 754 to 772, 4 points above the glass, is measured whole.
- The other callers: WalkThroughTests' clearPart calls are on reader screens with no search field low on the screen; search results' rows are still measured in their clear part (the edge moves from 478 to 468 with the keyboard up); on the iPad the field is in the top bar, so searchGlassTop never runs.
- The drag starts in the gap above the row and doesn't coast; the new check passes with room (the row's bottom at 191, the limit 434) and fails clearly if the drag doesn't happen.

**Should fix**

1. **The glass guard was looser than the evidence.** Any container as wide as the field and up to twice as tall qualified, which could move the edge up a whole field's height (28 points at the default size, 61 with the keyboard up at AX-XL), more than the 16-point margin S1 took out; the comment said nothing larger could stand in. Today only the real glass qualifies.
   *Answer:* Accepted. The glass must also be centered on the field (within a point) and at most 12 points taller on each side; every state seen had 10 or 7.7, centered. The comment says so.
   *Fixed in:* AuditRules.swift (`searchGlassTop`).
2. **A test comment misstated the probe.** It said the bar took taps up to 34 points above the field's frame; the tap 29 points above did nothing and the one 34 above opened the row.
   *Answer:* Accepted, reworded that way.
   *Fixed in:* WalkThroughTests.swift.
3. **The docs weren't updated:** the test plan's rule and walk-through 2, and the "not changed" items here and in the test plan.
   *Answer:* Accepted. The test plan's expected issues and walk-through 2 say what changed, its first device run's final runs and this review's "Seen in the final runs" point here, and the test plan has a section for this work.
   *Fixed in:* docs/testing/test-plan.md, this file.

**Nits**

- **1. "10 points above and below" holds only at the default size;** from XXXL up it's 7.7, and with the keyboard up at AX-XL the rule falls back to the frame. *Answer:* Fixed: the comment gives both and the fallback.
- **2. A stronger case for (b):** the digit's own color measures 6.5:1, and its tip shows beside the glass's corner, not above it. *Answer:* Fixed, in the comment and above.
- **3. The search bar's close button** (with the keyboard up, (342, 473, 38, 38)) isn't in the field's tree, so the rule takes it for page content under the bar and skips its contrast, before this change as after. *Answer:* Not changed. It's not this change's, and measuring it would mean adding the system's own close button to the bars' trees, which this brief didn't cover. Written down here.
- **4. At AX-XL, Home's "Today's parayan" caption** now has 8.3 points in the clear (16 before); the sweep might flag it. *Answer:* No change needed: testSweep's audit doesn't check contrast (cut-off text, labels and tap areas only), and contrast is audited at the default size (testThemes and the walk-through audit).

### After the fixes

The Debug build with the review's fixes, recordings from data/raw/copies, on Simulators made for this work (iOS 27.2) and deleted after, one at a time:
- **iPhone 15 Pro:** all twenty UI tests pass, in 69 minutes: the eighteen walk-throughs, testSweep and testThemes, each with no issue left. In testThemes and the walk-through audit, Home's "1" and "The Story of Grinding Wheat" are expected in all four themes, as page content under the search field's glass; nothing else on Home or search results moved.
- **iPhone 17:** all twenty pass, in 70 minutes, with no issue left. The Home rows its audits expect ("2", "Object of Writing the Work", and on a first launch "Sai Baba's Sanction and Promise") are at or below the field's frame, as before.
- **iPad Air 11-inch (M4):** testSearchClosesWhenLeavingHome passes, the search field in the top bar and the row just under it.
- On both iPhones the pixel check's known numbers measure 10.79, 2.86, 2.86 and 4.58:1, and the marked units land as on Dec 6 (iPhone 15 Pro at the default size 32, 32, 35 and 19%; at AX-XL 32, 32, 35 and 30%; 32% after each turn).
- The 221 logic tests and the 75 pipeline tests pass.
