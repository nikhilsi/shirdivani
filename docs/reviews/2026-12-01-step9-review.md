# Step 9 review: December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given the step 9 commit (8213e2f: Help, About and onboarding text, favorites and the share card), spec 3 and 3.7, docs/app-text-for-review.md, AmritBani's reviews of its favorites and share card, and the earlier ShirdiVani reviews. It ran the tests, and drove the app with a scratch UI test on a throwaway simulator, which it deleted. It edited nothing.

**Result:** 10 findings: 1 blocker, 4 should-fix, 5 nits. All 10 accepted. Finding 7's possible duplicate (5.33) is in the source page itself and is left as the page has it (below).

The reviewer confirmed these hold:
- Touch and hold on a paragraph with links opens the Favorites and Share menu, with no system link menu competing, and a tap still plays from the sentence.
- A kept sentence shows its checkmark, and the heart fills.
- The card draws correctly for 4.9 (136 words), 16-17.4 and E.50 in Parchment, Dusk and Lotus.
- A missing ID gets its note row.
- A favorite opened while a different chapter plays is marked, holds still and writes no place.

**After the fixes:** 131 Swift tests pass (3 new) and so do the 54 Python tests. The validator passes. The simulator and generic iPhone builds have no warnings. Findings 1, 2, 3 and 6 were re-checked by tapping, with a UI test on a throwaway iPhone 17 Pro simulator (muted, the app stopped and the simulator deleted afterwards). Screenshots are in [docs/phone-tests/2026-12-01-step9-fixes](../phone-tests/2026-12-01-step9-fixes/).

---

## Blocker

**1. Save Image was missing from the share sheet.** The app didn't declare `NSPhotoLibraryAddUsageDescription`, so iOS left Save Image out (AmritBani library review, finding 4, hadn't survived the copy).

*Answer:* Accepted. Both configurations declare it, in AmritBani's wording with the name and a sentence: "ShirdiVani saves a sentence's card to your photos when you choose Save Image." It's listed in docs/app-text-for-review.md for Nikhil's OK.

*Fixed in:* project.pbxproj (both configurations). Checked in the built Info.plist, and by tapping: the share sheet shows Save Image ([1-share-sheet-save-image.png](../phone-tests/2026-12-01-step9-fixes/1-share-sheet-save-image.png)).

## Should fix

**2. A favorite in the same chapter as another play for no place lost its mark, and the page moved to that play.** `marked` and `followsPlay` relied on `isLoaded`, which is true for any play of this chapter that writes no place: a random passage's, or one started from an earlier favorite.

*Answer:* Accepted. A favorite's screen has its own flag, `startedHere`, like AmritBani's `holdFollow`. It's set only when this screen starts or taps a play (Play, Start over, a tapped sentence). Until then the screen doesn't treat any loaded play as its own: the favorite keeps its mark, Follow holds still, the screen doesn't follow that play into the next chapter, and the playing-elsewhere strip offers Pause. Other screens are unchanged.

*Fixed in:* ChapterView.swift (`startedHere`, `ownsPlays`). Checked by tapping: 11.40 played from its favorite, then 11.99 was opened from Favorites. The page stayed at 11.99 with its mark, and the strip said Chapter XI was playing ([2b-second-favorite-keeps-its-mark.png](../phone-tests/2026-12-01-step9-fixes/2b-second-favorite-keeps-its-mark.png)).

**3. Play on a favorite's screen started the chapter from its title.** `playChapter` with no place starts at 0, so Follow scrolled to the top and the mark went.

*Answer:* Accepted. Until this screen's own play starts, Play plays from the favorite's sentence (or the next lit one), writing no place. After that, Play works as on any screen.

*Fixed in:* ChapterView.swift (`play()`). Checked by tapping: Play on 11.99 started there, and eight seconds later the next sentence, 11.100, was lit at 13:21 of the chapter ([3b-play-starts-at-the-favorite.png](../phone-tests/2026-12-01-step9-fixes/3b-play-starts-at-the-favorite.png)).

**4. O2 merged two schedules.** "A 7-day saptah, Thursday to Thursday" read as one saptah run from Thursday to Thursday.

*Answer:* Accepted. O2 is now "Pick a 7-day saptah, Thursday to Thursday in 8 days, or a chapter a day. The home screen shows today's chapters. You can also open the book at a random passage." It's a draft for Nikhil's OK.

*Fixed in:* OnboardingView.swift, docs/app-text-for-review.md.

**5. Long favorites took over the list.** A row showed the whole sentence, so 4.9 filled most of the screen, and at the largest text size one row ran for several screens.

*Answer:* Accepted. A row shows up to four lines. The whole sentence is one tap away, and VoiceOver still reads all of it.

*Fixed in:* FavoritesView.swift.

## Nits

**6. The share sheet's preview showed the text, not the card.**

*Answer:* Accepted. The card goes to the sheet through `CardSource`, a `UIActivityItemSource` whose `LPLinkMetadata` carries the card as its image. Its heading is the chapter line, then "Shri Sai Satcharitra", with the chapter first because the sheet cuts a long heading off at its end. Every app still gets the image, plus the text as before.

*Fixed in:* ShareCard.swift. Checked by tapping: the sheet's heading shows the card and "Chapter XI, Shri Sai Satcharitra" (same screenshot as finding 1).

**7. Very long sentence menus, and two labels that read the same.** Paragraph 26.12 lists 45 sentences. In 5.33 and 5.34 the nine-word labels match.

*Answer:* Accepted in part:
- **Long lists stay.** Every sentence stays choosable.
- **Labels that match get more words.** Two labels in a paragraph that would match get three more words at a time until they differ, or until the sentences are whole (`FavoritesLogic.menuLabels`). Tests cover 5.33 and 5.34, identical sentences (no endless loop), and every paragraph in the book, which now has no two labels alike unless the sentences themselves are the same.
- **5.33 is in the page itself.** saibaba.org's chapter 5 reads "The carts were loosened in the open court-yard of Khandoba's temple." and then the same words again, continuing ", and the members of the party descended one by one, and the Fakir also got down." The parser and the corrections didn't make it. All six readers say the sentence once, so it may be a typing slip on the page. It's left as the page has it; dropping 5.33 as a correction is a text decision, outside this review.

*Fixed in:* FavoritesLogic.swift, SentenceMenu.swift, FavoritesLogicTests.swift.

**8. VoiceOver.** Favorite and Share were only in the context menu. A favorite's paragraph carried the "Selected" trait meant for the paragraph being read. The missing-favorite row said "Swipe left".

*Answer:* Accepted:
- **Actions on paragraphs.** A one-sentence block has VoiceOver actions: Add to Favorites (or Remove from Favorites) and Share. A paragraph of several sentences has one action, "Favorites and sharing". It opens `SentenceChooser`, a list of the paragraph's sentences, each with Add to Favorites (or Remove) and Share, under the chapter line and with Done.
- **Selected trait.** Only the paragraph being read is Selected. A favorite's paragraph keeps just its visual mark.
- **Missing favorites.** The row now says "Swipe left or touch and hold to remove it." It has a Remove from Favorites context menu item and a VoiceOver action of the same name.

*Fixed in:* SentenceMenu.swift, ChapterView.swift, FavoritesView.swift. Not checked with VoiceOver; the simulator can't run it. That waits for the phone.

**9. Gaps in the text.** Help didn't say how to remove a favorite. A5 didn't list favorites among what stays on the phone. H8 didn't say plainly that a day counts only from the parayan screen.

*Answer:* Accepted. Drafts for Nikhil's OK:
- **H8:** "Pick a schedule and a start day. Today's chapters show on the home screen. A day counts as read when its last chapter plays to the end from the parayan screen, or when you tap Mark read. Mark unread under the latest day takes it back."
- **H11** adds: "To remove one, swipe it left there, or choose it again under Favorites."
- **A5:** "Your settings, your favorites and your place in the book stay on your phone."

*Fixed in:* HelpView.swift, AboutView.swift, docs/app-text-for-review.md.

**10. Details in the doc and a test fixture.** A blank line split the Help table, and the test fixture's closing line used "--".

*Answer:* Accepted. The blank line is gone. The fixture now uses the closing line as 40 of the 48 chapters have it, "Bow to Shri Sai - Peace be to all". Five chapters do have "--" in the data. The card and the menu show the line's two parts either way.

*Fixed in:* docs/app-text-for-review.md, FavoritesLogicTests.swift.
