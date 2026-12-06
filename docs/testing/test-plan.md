# ShirdiVani test plan

**Started:** December 5, 2026 (#719), from AmritBani's (#714). This is the list of everything the app does, from the spec ([docs/spec.md](../spec.md), section 3), with how each part is tested. It's also the current feature list: when a feature changes, this file changes in the same commit.

## How we test

Each layer catches a different kind of problem.

| Code | Layer | What it catches | Runs |
|---|---|---|---|
| L | Logic tests (`cd ios/ShirdiVaniTests && swift test`, 162 today) | Wrong rules: search, places, parayan days, the voice fallback, the random passage's starts, favorites | Every change |
| D | Data checks (`scripts/validate_app_data.py`, the pipeline tests `python3 -m unittest discover -s scripts/tests` (74 today), `scripts/check_theme_contrast.py`) | Missing or broken text, units, timings, word times, colors | Every data build |
| U | UI tests (`ShirdiVaniUITests/WalkThroughTests`, ten tests) | A feature that doesn't work when a person uses it | Every change to a screen; all of them, on the Simulator and Nikhil's iPhone, before a build goes out |
| S | Sweeps (`ShirdiVaniUITests/SweepTests`) | Cut-off text, missing labels, small tap areas and poor contrast, in any theme or text size, on iPhone and iPad | Before a build goes out |
| E | Claude exploring, and looking at the sweeps' screenshots | Things that don't fit together: an icon here but not there, wording, layout | Before each phone round |
| P | Phone round with Nikhil | What needs a person: sound, word timing by ear, the lock screen, the car, feel | Before a build goes out, smaller than before |
| R | Independent code review (an Opus agent) | Bugs in the code itself | Every change |
| C | Promise check | A build that doesn't match the spec, the store listing or what Nikhil told testers | Before every build goes out |

"Today" below says what covered a feature before this setup. "Plan" is what the setup adds. A test name in the plan means it's built and runs now; "planned" means it isn't written yet. Where no automatic test can reach (sound, how something feels), the plan says P.

## Home and finding things

| Feature | Today | Plan |
|---|---|---|
| Home: the photograph, the book's name, Continue, Today's parayan, Random passage, the 48 readings | P (step 2 on Nikhil's iPhone, Dec 1) | U: the parayan row opens its screen (testSearchClosesWhenLeavingHome); Continue and Random passage (testRandomPassageWithASeed); planned: each chapter row opens its chapter. S |
| Continue: the place by unit; reading without audio moves it; a chapter opened at it scrolls there | L (places, first unit on screen), R (reader review 3, 4, 6; player review 1), P (step 5, chapter XI) | U: a random passage leaves Continue where it was (testRandomPassageWithASeed). P: close the app, reopen, Continue |
| Search the book's words from Home; results open at the unit, marked; Back keeps the search, the house clears it | L (SearchLogic, 25 tests), R (search review), Simulator screenshots (docs/phone-tests/2026-12-05-search) | U: "Shama snake" finds 23.2, 23.26, 23.32 and 23.47 and opens 23.32 marked (testSearchFindsShamaSnake; Simulator only, it types); leaving Home with search open (testSearchClosesWhenLeavingHome). S: search results |
| Favorites: touch and hold a paragraph to keep a sentence; the heart opens them; a gone sentence stays listed | L (FavoritesLogic, 15 tests), R (step 9 review), P (round 1, waiting) | U: a favorite added from a paragraph shows in Favorites (testFavoriteFromAParagraph). S: Favorites |
| Share a sentence as a picture card | R (step 9 review), P (round 1, waiting) | S: the card (`-SVOpen card:11.42`). P: the share sheet and Save Image |

## Parayan and the random passage

| Feature | Today | Plan |
|---|---|---|
| Schedules: saptah (7 days), Thursday to Thursday (8 days), a chapter a day (48 days); today is the first day not done; dates as a guide | L (ParayanLogic, 39 tests), R (parayan review), P (round 1, waiting) | U: a saptah started on a fixed Thursday shows Day 1 with Chapters I to VI, on its screen and on Home (testSaptahStartsOnDayOne, `-SVToday`). S: choosing and day 3 |
| Mark read and Mark unread, each asking first | L, R (parayan review 3), P (round 1, waiting) | U: Mark read moves to Day 2, Mark unread brings Day 1 back (testMarkReadThenUnread) |
| A day's play stops at the end of its chapters, and its last chapter playing to the end marks it read | L (playOrder, dayEnded), R, P (round 1, waiting) | Planned: U with `-SVParayanPlay` and `-SVSeek` near a day's end. P |
| Random passage: a lit first sentence of a paragraph of 12 words or more; on the phone's chapters only, offline; moves no place | L (passage starts), R (parayan review 2, 6, 7), P (round 1, waiting) | U: one seed opens the same paragraph twice and leaves Continue alone (testRandomPassageWithASeed, `-SVSeed`) |

## Reading

| Feature | Today | Plan |
|---|---|---|
| The prose reader: the title, the summary's lines, story headings, paragraphs, notes, the closing line | R (reader review), P (step 3, Nikhil read chapter XI) | S: chapters XI and XLIII & XLIV at three text sizes |
| Text size and Dynamic Type; the reader caps its own text at 48 pt so the largest sizes draw (reader review 1) | L (readerFontSize, chunks), R | S: three text sizes on iPhone and iPad. The cap is a written expectation in the audit |
| Four themes (Sattva, Parchment, Dusk, Lotus) with a highlight and a margin bar | D (check_theme_contrast.py) | S: every screen in each theme, the pixels deciding contrast (testThemes). U: the audit in each theme |
| Accessibility: the lit block is selected, the margin bar and underline beside the tint, Reduce Motion, VoiceOver actions for favorites | R (reader review 2, step 9 review 8) | U: Apple's audit on eleven screens in four themes (testAccessibilityAudit). S. P: VoiceOver by hand |

## Listening

| Feature | Today | Plan |
|---|---|---|
| Play a chapter; the sentence being read is lit and the page follows | L (the unit at a time), P (step 5) | U: a sentence of chapter XI is lit while it plays (testFollowOffStopsTheHighlight) |
| The word being read lights inside the lit sentence; Settings' Highlight each word | L (word ranges), D (word times on 99.5% of lit sentences), R (word highlight review) | U: on, the screenshot shows a lit word; off in Settings, the sentence stays lit with no word (testHighlightEachWordOff). P: word timing by ear |
| Follow off: nothing lit and the page still; on: straight back to the sentence being read | R (#716 and #717 review), Simulator screenshots (docs/phone-tests/2026-12-05-follow) | U: testFollowOffStopsTheHighlight, from AmritBani |
| Tap a sentence to play from it; Previous and Next by sentence | L (start times), R (player review 10), P (step 5) | Planned: U |
| Speed from 0.25x to 2x, natural pitch, remembered | L (speeds), P (step 5) | Planned: U (the speed changes and stays). P for the sound |
| Six voices; a chapter a voice lacks plays in the default or the backup, and the screen says so | L (VoiceChoice, 16 tests; AudioData), D (the catalog), R (voices review), P (step 7: "approved with 5/5 stars") | S: Voices and the voice sheet. Planned: U (another voice keeps playing). P |
| A chapter plays into the next, to the end of the book | L (playlists), R (voices review 3) | P |
| Lock screen, Control Center, headphones; calls and Siri pause | P (step 5) | P (no automatic way to lock a device in a test) |
| CarPlay through the Now Playing controls | P (Nikhil in his car, Dec 5) | P |
| Downloads: a voice's whole book, Wi-Fi only, the free-space check, Stop and Remove that spare shared files | L (SharedDownloads), R (voices review 1, 5, 6, 7), P (round 1, waiting) | S: Downloads. P for real downloads (the tests never reach R2) |

## The rest

| Feature | Today | Plan |
|---|---|---|
| Onboarding, Help, About | R (step 9 review), P | S: each, onboarding through `-SVOpen onboarding`. C: Help matches what the app does |
| Settings: theme, text size, Highlight each word, Voice, Downloads, About, Help | P | S. U: Highlight each word (testHighlightEachWordOff) |
| The app's words | Nikhil's read-through (waiting) | C |

## The UI tests

Run them all: `cd ios/ShirdiVani && xcodebuild test -project ShirdiVani.xcodeproj -scheme ShirdiVani -destination 'id=<Simulator or iPhone>' -derivedDataPath /private/tmp/<folder>`. One class or test: add `-only-testing:ShirdiVaniUITests/WalkThroughTests` (or `/SweepTests/testThemes`). Read results with `xcrun xcresulttool get test-results summary --path <bundle>`, and the screenshots and lists with `xcrun xcresulttool export attachments --path <bundle> --output-path <folder>`. Tests that play end with `xcrun simctl terminate <device> com.nikhilsi.ShirdiVani.debug`.

**Launch aids** (debug builds only; ContentView lists them):

| Aid | What it does |
|---|---|
| `-SVOpen <screen>` | Opens a screen: home, settings, help, about, voices, downloads, parayan, favorites, onboarding, `chapter:<key>`, `parayanChapter:<key>`, `favorite:<unit>`, `search:<words>`, `voiceSheet:<key>`, `card:<unit>` |
| `-SVFresh YES` | Starts from a clean slate: no place, parayan, favorites or settings from an earlier test. Every UI test uses it |
| `-SVMute YES` | Plays silently. Every UI test uses it |
| `-SVBaseURL <url>` | Plays the recordings from another address. On the Simulator the tests give the repo's own copies, `file:///<repo>/data/raw/copies/` (the same 285 files as audio.shirdivani.app, by size and sha1), so no walk-through depends on the network. A device streams, and so does a clone without data/raw (it isn't in git) |
| `-SVToday YYYY-MM-DD` | Fixes today for the parayan |
| `-SVSeed <n>` | Picks the same random passage every time |
| `-selectedTheme <theme>` | sattva, parchment, dusk or lotus (UserDefaults) |
| `-SVPlay <key>`, `-SVSeek <s>`, `-SVPlace <unit>`, `-SVParayan <schedule>:<start>:<days done>`, `-SVFavorites <units>` and the others | From the earlier steps; ContentView describes each |

**Test names** (accessibility identifiers, which VoiceOver never reads): `player.bar`, `player.play`, `player.follow`, `player.previous`, `player.next`, `player.speed`, `player.startOver`, `player.voice`; `home.continue`, `home.parayan`, `home.random`, `home.chapter.<key>`; `search.result.<unit>`, `search.chapter.<key>`; `parayan.schedule.<schedule>`, `parayan.start`, `parayan.continue`, `parayan.today.<key>`, `parayan.markRead`, `parayan.unread`, `parayan.day.<n>`, `parayan.stop`, `parayan.another`; `settings.highlightWords`; `favorites.row`; `reader.block` on each block of the reader. The lit block is selected; in debug builds its value is "lit <unit>" (the lit sentence is a run inside the paragraph), and a block opened marked has "marked <unit>". The lit word stays invisible to VoiceOver. Search's field can't take a test name (SwiftUI's `searchable`), so the tests find it as the screen's search field.

**Walk-throughs (WalkThroughTests):**

1. Follow: chapter XI playing; Follow off leaves nothing lit; Follow on lights the sentence and brings it into view.
2. Leaving Home with search open: open search, tap Today's parayan, then the house; search stays closed with no keyboard.
3. Search: "Shama snake" finds the four units of the snake-bite story and opens 23.32 marked. Simulator only (Apple's typing bug on devices, FB24932647).
4. Saptah: started on Thursday Dec 3 (`-SVToday`), Day 1 reads Chapters I to VI, on its screen and Home.
5. Mark read, then Mark unread, each confirmed.
6. Random passage: the same seed opens the same paragraph twice, and Continue doesn't move.
7. Favorites: touch and hold a paragraph in chapter XI, keep its first sentence, and it's the one in Favorites.
8. Highlight each word: on, the screenshot shows a lit word inside the lit sentence; off in Settings, the sentence stays lit with no word. The word is invisible to VoiceOver, so the pixels decide: a filled box of the theme's bar color at least 6 points wide and 8 tall. The margin bar (4 points wide) and the underline (about 1 point) don't count. The "on" half checks the method sees a word at all.
9. The pixel contrast check, both ways: in Parchment's Downloads a voice's name must pass and a Download button (the accent on the card, 2.86:1 by the theme's colors) must fail.
10. Accessibility: Apple's audit on Home (as used, and on a first launch), chapter XI playing, Settings, Voices, Downloads, About, Help, Favorites, the parayan screen (choosing, and on day 3) and search results (keyboard up, and put away), in all four themes.

**Sweeps (SweepTests):** eighteen screens and sheets (TestAids.screens: Home as used and on a first launch, chapter XI, chapters XLIII & XLIV, chapter XI playing, the voice sheet, Settings, Voices, Downloads, About, Help, Favorites, the parayan screen choosing and on day 3, onboarding, search results with the keyboard up and put away, the share card). `testSweep` runs each at three text sizes (default, XXXL, AX-XL) with a screenshot and Apple's audit for cut-off text, labels and tap areas. `testThemes` runs each in all four themes for contrast, and measures search results' rows from the screenshot, since Apple's audit doesn't flag them. Run both on an iPhone and an iPad Simulator, one at a time: with both running at once, the audit lost the element for many of its flags. English only, so there's no language sweep.

**Expected issues** are written in AuditRules.swift (`expectedReason`), which the audit and both sweeps share, each with its reason. Each run lists the ones it met in the "expected (with the reason)" attachment.
- Apple's contrast audit misreads text on iOS 26's see-through glass. When it flags contrast, the test measures the text's own pixels in a screenshot taken then (in each text's frame the largest color group is the background, and the text's contrast is what the most different 0.5% of pixels reach; a row's faintest text; a button whose label is one text is measured as itself), and the pixels decide at 4.5:1. What they overrule is listed in the "contrast the screenshot overruled" attachment. A row whose texts VoiceOver reads as one label can't be measured, so its flag stands.
- Page text scrolling under the top bar, the search field or the player is measured against the bar, so it's skipped. Nothing in a bar's own accessibility tree is skipped, and only bars that can be tapped count.
- Controls that are switched off are left out of contrast (WCAG 1.4.3).
- The reader's text (test name "reader.block") grows through the app's own scale, up to 48 points (reader review finding 1), which Apple's dynamic type check can't see. It goes by the reader's own elements, not by frame: a tall paragraph's frame reaches under the player.
- The theme samples ("Aa") and the text size slider's end letters ("A") are pictures of a setting at a fixed size.
- Home's Continue line shows the sentence's first words on one line, on purpose (spec 3.1). A favorite's or a search result's row shows up to four lines, on purpose (step 9 review finding 5).
- The voice sheet cuts its rows at its lower edge until scrolled; the audit flags those without naming one.
- The system's own controls: the search field's Clear text button and the keyboard's empty typing-prediction slots.
- Text flagged as cut off fails unless a person has looked at that exact flag in its screenshot and found the text whole (SweepReviewed.swift: the player's voice capsule at the default size and XXXL on iPhone).
- When a flag that stands names no element, the run keeps that screen's accessibility tree ("Tree ..."), so a person can find it.

## First run (Dec 5, 2026)

On two Simulators made for the run and deleted after (iPhone 17 and iPad Air 11-inch M4, iOS 27.2), the Debug build, recordings from data/raw/copies. Phase 2 of #719 fixes what they found; the same tests prove the fixes.

**Walk-throughs:** all nine pass on both (Follow, leaving Home with search open, "Shama snake", saptah Day 1, Mark read and unread, the random passage, a favorite, Highlight each word, the pixel check both ways). The pixel check measures a voice's name at 10.79:1 and a Download button at 2.86:1, the theme's own numbers.

**The audit and the sweeps fail,** listing these, grouped by cause. Numbers are measured from the screenshots.

1. **The accent is too faint for small text.** On cards: 2.86:1 in Parchment, 3.44 in Lotus, 4.38 in Sattva; Dusk passes. On the page: 3.10 in Parchment, 3.68 in Lotus. Where: Home's Continue and Today's parayan captions and the chapter numbers; the player's 1x, Follow, Start over and voice capsule; the chapter lines in Favorites, search results and the parayan's day; the parayan's Start, Mark read, Mark Day 2 unread and Today; the chosen theme's name in Settings; About's links; the voice sheet's Done (3.2 in Parchment, 3.7 in Lotus).
2. **The system's gray list headers and footers:** 3.44 in Sattva, 3.27 in Parchment, 3.34 in Lotus. "Schedule", "Voices", "Days", "Today: Day 3 · Saturday, Dec 5", and the notes under Voices, Downloads and the parayan.
3. **Parchment's secondary text on cards: 4.48:1.** The voices' credits, the books' sizes in Downloads, "Saptah · Day 3 of 7", the player's times, Home's Random passage line.
4. **Tap areas under 44 points.** The player's speed (18 by 18) and, from the screen's tree, Previous and Next (25 by 21) and Follow (58 by 15); the audit names the speed and flags one more player control without a name. Downloads' six Download buttons (70 by 18, flagged without names). About's links (19 tall). Onboarding's Skip (30 by 18).
5. **Cut off.** "Chapters XLIII & XLIV" in the top bar reads "Chapters XLIII & X..." on iPhone at every size (the iPad has room). The player's "Continue from" line, cut to one line at every size on both. The voice capsule at AX-XL on iPhone, "Voice: Sai Anand F...".
6. **Dynamic Type.** About's "ShirdiVani" heading doesn't grow (a fixed 24 points). Flagged as growing only partly, cause not found (they use text styles and look grown at AX-XL): Home's Random passage row, the list footers and the Days header, the player's times, the parayan's Start, Mark read and Mark Day 2 unread, and the "Start day" label.
7. **Labels.** About's "saibaba.org" link isn't a human-readable label to the audit.
8. **Onboarding's Skip** is also faint: 3.43:1.

What Apple's audit misses: it flagged nothing in search results' rows, keyboard up or put away, though their chapter lines are the accent on the card, so the theme sweep measures those rows from the screenshot: their "Chapter XXIII" lines measure 2.86:1 in Parchment, 3.44 in Lotus and 4.38 in Sattva. It doesn't flag Downloads' Download buttons for contrast either, though they measure 2.86:1 in Parchment (testPixelContrastMethod uses one as its known failure). On the iPad's busiest screens (Home's chapter list, the parayan's days, the Parchment credits) the full audit gives contrast flags without an element, so they can't be measured there; the contrast-only theme sweep names the same ones. It can't hear VoiceOver either: that search results arrive unannounced (search review finding 9) needs VoiceOver by hand.

The pixels overruled nine flags in the theme sweeps: in the voice sheet, "Om Sai SatCharitra" at its lower edge (10.8 to 16:1) and its Done in Sattva and Dusk (4.6 to 5.1:1); on the iPad in Dusk, Home's chapter number 7 (6.5:1).

## What still needs a person

- How the recitations sound, at every speed, and whether each word lights on time.
- The lock screen, Control Center, headphones, calls and the car.
- Real downloads over Wi-Fi.
- VoiceOver by hand.
- Whether it feels right.
