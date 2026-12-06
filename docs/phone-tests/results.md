# Phone test results

Each round's tests are in `round-N.json`; pages build to `~/Downloads/shirdivani-phone-test-round-N.html` with `python3 -I tools/phone-test/build_test_page.py docs/phone-tests/round-N.json --out ~/Downloads/shirdivani-phone-test-round-N.html`. Test ids keep counting across rounds (round 1 starts at T1).

The rounds run on Nikhil's iPhone 15 Pro, in the debug build "ShirdiVani (test)" (com.nikhilsi.ShirdiVani.debug).

## Round 1: voices, parayan, random passage, favorites and sharing, downloads

Prepared Dec 1, 2026: 14 cards, T1 to T14. Waiting for Nikhil.

Dec 5, 2026: the same page is also a private claude.ai artifact, so it opens on the phone away from the Mac: https://claude.ai/artifact/GoMuQrJmawghBFHtYj6XtP. It is built from round-1.json. On Dec 6 cards T15 to T22 were added for the Dec 5 features (word by word, Follow, search, the accessibility look) before Nikhil started, and the page was republished at the same link.

## CarPlay (Dec 5, 2026)

Nikhil, in his car, with the Dec 1 test build: "Car play works." This was the CarPlay check carried to #687 (spec open question 6). The build has no CarPlay entitlement; it uses AmritBani's Now Playing code.
