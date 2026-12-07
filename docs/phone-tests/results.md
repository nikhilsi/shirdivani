# Phone test results

Each round's tests are in `round-N.json`; pages build to `~/Downloads/shirdivani-phone-test-round-N.html` with `python3 -I tools/phone-test/build_test_page.py docs/phone-tests/round-N.json --out ~/Downloads/shirdivani-phone-test-round-N.html`. Test ids keep counting across rounds (round 1 starts at T1).

The rounds run on Nikhil's iPhone 15 Pro, in the debug build "ShirdiVani (test)" (com.nikhilsi.ShirdiVani.debug).

## Round 1: voices, parayan, random passage, favorites and sharing, downloads

Prepared Dec 1, 2026: 14 cards, T1 to T14. Waiting for Nikhil.

Dec 5, 2026: the same page is also a private claude.ai artifact, so it opens on the phone away from the Mac: https://claude.ai/artifact/GoMuQrJmawghBFHtYj6XtP. It is built from round-1.json. On Dec 6 cards T15 to T22 were added for the Dec 5 features (word by word, Follow, search, the accessibility look) before Nikhil started, and the page was republished at the same link.

### Answers, Dec 6 (the Dec 6 test build, installed 10:20 AM PT)

- T1 Icon: looks right.
- T2 Voice mid-chapter, T3 Chapter VI, T4 Random passage: work.
- T5 Start, T6 Day 1 by play, T8 Mark read, T9 Mark unread, T10 Locked phone: work. T7: still Day 2, as it should be.
- T11 Favorite, T12 Share card: work.
- T13 Download: works. Nikhil: "the text update under download seems to be at 59mb for a long time." Cause: the row counts only files that have finished, and the background session fetches all 48 files at once, so few finish until near the end. Fixed: the line counts the bytes already received for files still downloading, never goes back and never passes the total (b8038cb, 75c0c3c, plus a Stop race fix; docs/reviews/2026-12-06-download-progress-review.md). On the Simulator it read 33 MB at 10 seconds with no file landed yet.
- T14 Airplane mode: works.
- T15 Word by word (Sai Anand): in step.
- T16 Word by word in another voice (Avani Pandya): good (Nikhil, Dec 6: "t16 was good too. just forgot to check the answer.").
- T17 Highlight each word: works.
- T18 Long paragraph: smooth. This answers the word highlight review's finding 1 on the device: chapter XXVI's longest paragraph scrolls smoothly on the iPhone 15 Pro while the word moves, at 1x, so the iOS 18 TextRenderer path isn't needed.
- T19 Follow, T21 More search: work.
- T20 Search: works. Nikhil: "the underline was very hard to figure out though." A sentence opened from search (or a favorite) is marked only by a thin underline and a thin margin mark, which is hard to find inside a long paragraph. Fix below.
  - Fixed in a1a191b, with the independent review's answers in the commit after it ([review](../reviews/2026-12-06-marked-sentence-review.md)). The marked sentence now has a soft tint behind it: the theme's accent at 16% over the page. Its underline and margin mark stay. It opens about a third of the way down the page, not a line under the top bar. Headings, summaries and notes look the same. Screenshots are in [2026-12-06-marked-sentence](2026-12-06-marked-sentence/). T20 needs a re-test on the phone. In Sattva and Lotus the tint is a paler shade of the highlight's color, so the re-test also opens a marked sentence there with nothing playing: it should not pass for the sentence being read (review, should-fix 4).
- T22 Looks: looks right.

## CarPlay (Dec 5, 2026)

Nikhil, in his car, with the Dec 1 test build: "Car play works." This was the CarPlay check carried to #687 (spec open question 6). The build has no CarPlay entitlement; it uses AmritBani's Now Playing code.

## Round 2: the three fixes from round 1 (search tint, download line, random passage)

Prepared Dec 6, 2026: 3 cards, T23 to T25, from [round-2.json](round-2.json). On the phone at https://claude.ai/artifact/4eGQMiYotm7vAtzjvXPPhz. Installed on Nikhil's iPhone Dec 6, about 3 PM PT, with a1a191b, 378fc8a, b8038cb, 75c0c3c, c92cf98, ce91002 and 5ef7e35.

Nikhil: "all 3 perfect!!!" T23 (the search result's tint), T24 (the download line climbs) and T25 (a random passage reads one paragraph and stops) all pass.

## Round 3: family voices (#694)

Prepared Dec 7, 2026: 5 cards, T26 to T30, from [round-3.json](round-3.json). On the phone at https://claude.ai/artifact/NPznamP2EbN1GyT6o26Xau. The family voices build (1805eaa) was installed on Nikhil's iPhone at about 6:30 AM PT. Waiting for Nikhil.
