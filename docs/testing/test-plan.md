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
| Search the book's words from Home; results open at the unit, marked; Back keeps the search, the house clears it | L (SearchLogic, 25 tests), R (search review), Simulator screenshots (docs/phone-tests/2026-12-05-search) | U: "Shama snake" finds 23.2, 23.26, 23.32 and 23.47 and opens 23.32 marked, by its value and by the marked tint in the screenshot (testSearchFindsShamaSnake; Simulator only, it types); where a marked unit lands (testMarkedUnitLandsInView); Play ends the mark (testPlayEndsTheMark); leaving Home with search open (testSearchClosesWhenLeavingHome). S: search results, chapter XXIII opened marked |
| Favorites: touch and hold a paragraph to keep a sentence; the heart opens them; a gone sentence stays listed | L (FavoritesLogic, 15 tests), R (step 9 review), P (round 1, waiting) | U: a favorite added from a paragraph shows in Favorites (testFavoriteFromAParagraph); a favorite opens marked, as a search result does (testMarkedUnitLandsInView, testPlayEndsTheMark). S: Favorites, chapter XXIII opened marked |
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
| Four themes (Sattva, Parchment, Dusk, Lotus) with a highlight, a margin bar and a marked tint | D (check_theme_contrast.py) | S: every screen in each theme, the pixels deciding contrast (testThemes). U: the audit in each theme |
| Accessibility: the lit block is selected, the margin bar and underline beside the tint, Reduce Motion, VoiceOver actions for favorites, VoiceOver moving to the first search result | R (reader review 2, step 9 review 8) | U: Apple's audit on thirteen screens in four themes (testAccessibilityAudit). S. P: VoiceOver by hand, on a Release or TestFlight build |

## Listening

| Feature | Today | Plan |
|---|---|---|
| Play a chapter; the sentence being read is lit and the page follows | L (the unit at a time), P (step 5) | U: a sentence of chapter XI is lit while it plays (testFollowOffStopsTheHighlight) |
| The word being read lights inside the lit sentence; Settings' Highlight each word | L (word ranges), D (word times on 99.5% of lit sentences), R (word highlight review) | U: on, the screenshot shows a lit word; off in Settings, the sentence stays lit with no word (testHighlightEachWordOff). P: word timing by ear |
| Follow off: nothing lit and the page still; on: straight back to the sentence being read | R (#716 and #717 review), Simulator screenshots (docs/phone-tests/2026-12-05-follow) | U: testFollowOffStopsTheHighlight, from AmritBani: off, nothing lit by the trait or the drawn tint for three seconds; on, after the page was moved away, the sentence being read is back in view |
| Tap a sentence to play from it; Previous and Next by sentence | L (start times), R (player review 10), P (step 5) | Planned: U |
| Speed from 0.25x to 2x, natural pitch, remembered | L (speeds), P (step 5) | Planned: U (the speed changes and stays). P for the sound |
| Six voices; a chapter a voice lacks plays in the default or the backup, and the screen says so | L (VoiceChoice, 16 tests; AudioData), D (the catalog), R (voices review), P (step 7: "approved with 5/5 stars") | S: Voices and the voice sheet. Planned: U (another voice keeps playing). P |
| A chapter plays into the next, to the end of the book | L (playlists), R (voices review 3) | P |
| Lock screen, Control Center, headphones; calls and Siri pause | P (step 5) | P (no automatic way to lock a device in a test) |
| CarPlay through the Now Playing controls | P (Nikhil in his car, Dec 5) | P |
| Downloads: a voice's whole book, Wi-Fi only, the free-space check, Stop and Remove that spare shared files, a line that counts bytes still arriving | L (SharedDownloads; DownloadProgress, 6 tests), R (voices review 1, 5, 6, 7; download progress review), P (round 1: T13 found the line still for a long time), Simulator screenshots (docs/phone-tests/2026-12-06-download-progress) | S: Downloads. P for real downloads (the tests never reach R2) |

## The rest

| Feature | Today | Plan |
|---|---|---|
| Onboarding, Help, About | R (step 9 review), P | S: each, onboarding's three pages through `-SVOpen onboarding` (pages 2 and 3 with `-SVOnboardingPage`). C: Help matches what the app does |
| Settings: theme, text size, Highlight each word, Voice, Downloads, About, Help | P | S. U: Highlight each word (testHighlightEachWordOff) |
| The app's words | Nikhil's read-through (waiting) | C |

## The UI tests

They need this Mac's data: data/app (the book, built by the pipeline; the app can't build without it) and data/raw/copies (the recordings, for the Simulator) are both left out of git. A clone without data/raw streams the recordings instead.

Run them all: `cd ios/ShirdiVani && xcodebuild test -project ShirdiVani.xcodeproj -scheme ShirdiVani -destination 'id=<Simulator or iPhone>' -derivedDataPath /private/tmp/<folder>`. One class or test: add `-only-testing:ShirdiVaniUITests/WalkThroughTests` (or `/SweepTests/testThemes`). Read results with `xcrun xcresulttool get test-results summary --path <bundle>`, and the screenshots and lists with `xcrun xcresulttool export attachments --path <bundle> --output-path <folder>`. Tests that play end with `xcrun simctl terminate <device> com.nikhilsi.ShirdiVani.debug`.

**Launch aids** (debug builds only; ContentView lists them):

| Aid | What it does |
|---|---|
| `-SVOpen <screen>` | Opens a screen: home, settings, help, about, voices, downloads, parayan, favorites, onboarding, `chapter:<key>`, `parayanChapter:<key>`, `favorite:<unit>`, `search:<words>`, `voiceSheet:<key>`, `card:<unit>`, and `contrastCheck` (text at known contrasts in fixed colors, for the pixel check's own test) |
| `-SVFresh YES` | Starts from a clean slate: no place, parayan, favorites, settings or recordings on the phone from an earlier test. Every UI test uses it. On a device it clears the test app's own data |
| `-SVMute YES` | Plays silently. Every UI test uses it |
| `-SVBaseURL <url>` | Plays the recordings from another address. On the Simulator the tests give the repo's own copies, `file:///<repo>/data/raw/copies/` (the same 285 files as audio.shirdivani.app, by size and sha1). With a file address the random passage counts every chapter as reachable, as it would online, so no walk-through depends on the network. A device streams, and so does a clone without data/raw |
| `-SVToday YYYY-MM-DD` | Fixes today for the parayan |
| `-SVSeed <n>` | Picks the same random passage every time |
| `-SVOnboardingPage <n>` | The page onboarding opens on, counted from 0: 1 is the second page (O2, Parayan) and 2 the third (O3, Settings). From step 2 (OnboardingView). The sweeps give it with `-SVOpen onboarding` |
| `-selectedTheme <theme>` | sattva, parchment, dusk or lotus (UserDefaults) |
| `-SVPlay <key>`, `-SVSeek <s>`, `-SVPlace <unit>`, `-SVParayan <schedule>:<start>:<days done>`, `-SVFavorites <units>` and the others | From the earlier steps; ContentView describes each |

**Test names** (accessibility identifiers, which VoiceOver never reads; `check.*` are on the contrast check screen): `player.bar`, `player.play`, `player.follow`, `player.previous`, `player.next`, `player.speed`, `player.startOver`, `player.voice`; `home.continue`, `home.parayan`, `home.random`, `home.chapter.<key>`; `search.result.<unit>`, `search.chapter.<key>`; `parayan.schedule.<schedule>`, `parayan.start`, `parayan.continue`, `parayan.today.<key>`, `parayan.markRead`, `parayan.unread`, `parayan.day.<n>`, `parayan.stop`, `parayan.another`; `settings.highlightWords`; `favorites.row`; `reader.block` on each block of the reader. The lit block is selected; in debug builds its value is "lit <unit>" (the lit sentence is a run inside the paragraph), and a block opened marked has "marked <unit>". The lit word stays invisible to VoiceOver. Search's field can't take a test name (SwiftUI's `searchable`), so the tests find it as the screen's search field.

**Walk-throughs (WalkThroughTests):**

1. Follow: chapter XI playing in Parchment; Follow off leaves nothing lit, by the trait and by the pixels, for three seconds; the page is swiped away from the sentence; Follow on lights the sentence being read and its own link is in view.
2. Leaving Home with search open: open search, tap Today's parayan, then the house; search stays closed with no keyboard.
3. Search: "Shama snake" finds the four units of the snake-bite story and opens 23.32 marked, its own link in view. Marked by the block's value and by the pixels: a filled box of Parchment's marked tint at least 20 points wide and 8 tall in the sentence's part of the clear reading area (phone test T20). Simulator only (Apple's typing bug on devices, FB24932647).
4. Saptah: started on Thursday Dec 3 (`-SVToday`), Day 1 reads Chapters I to VI, on its screen and Home.
5. Mark read, then Mark unread, each confirmed.
6. Random passage: the same seed opens the same paragraph twice, and Continue doesn't move.
7. Favorites: touch and hold a paragraph in chapter XI, keep its first sentence, and it's the one in Favorites.
8. Highlight each word: on, the screenshot shows a lit word inside the lit sentence; off in Settings, the sentence stays lit with no word. The word is invisible to VoiceOver, so the pixels decide: a filled box of the theme's bar color at least 6 points wide and 8 tall, in the part of the lit blocks between the top bar and the player (the Play button is close to the bar color). The margin bar (4 points wide) and the underline (about 1 point) don't count. The "on" half checks the method sees a word at all.
9. The pixel contrast check, against numbers that stay put (`-SVOpen contrastCheck`): a known pass (10.78:1), a known failure (2.86:1), a row read as one whose faint line decides (2.86:1) and a wide button whose short word decides, not the page at its card's corners (4.59:1), each within 0.3. Then the app's own text in Parchment's Downloads: a voice's name and a Download button must pass.
10. Accessibility: Apple's audit on Home (as used, and on a first launch), chapter XI playing, Settings, Voices, Downloads, About, Help, Favorites, the parayan screen (choosing, and on day 3) and search results (keyboard up, and put away), in all four themes, at the default text size. Contrast is audited in a pass of its own: in one full pass the audit lost the element of some contrast flags.
11. Where a marked unit lands (phone test T20): 23.32 (mid-paragraph), 26.60 (deep in chapter XXVI's 922-word paragraph), the heading 23.26 and the summary 23.2. Each is opened as a favorite, at the default size and at AX-XL. Its first line must sit 15% to 50% of the way down the area between the top bar and the player. The summary sits just under the chapter's title, where the page can't scroll it lower, so it needs only to be a line or more below the top bar. Each must also be two lines or more above the player. Where each landed is kept as a list, on a failure too.
12. Play ends the mark: 23.32 opened marked shows the tint. Play plays from it. Lit (then paused), it shows the highlight and not the tint, by the pixels. The lit look would hide a mark that hadn't ended, so Follow is then turned off. With nothing lit, no block may be marked and the sentence may have no tint.

**Sweeps (SweepTests):** twenty-one screens and sheets (TestAids.screens: Home as used and on a first launch, chapter XI, chapters XLIII & XLIV, chapter XXIII opened at 23.32 marked, chapter XI playing, the voice sheet, Settings, Voices, Downloads, About, Help, Favorites, the parayan screen choosing and on day 3, onboarding's three pages, search results with the keyboard up and put away, the share card). Each screen names a marker (its title, a row, the lit sentence, the marked block, the card; for onboarding's pages 2 and 3 the page's title, which must also be on the screen), and a screen that doesn't arrive fails. `testSweep` runs each at three text sizes (default, XXXL, AX-XL) with a screenshot and Apple's audit for cut-off text, labels and tap areas, and checks the reader's text grows (chapter XI's title block at AX-XL at least 1.5 times its default height). At AX-XL every screen that scrolls (all but the share card) gets a second look after one swipe up, named "(scrolled)", since the first screenful hides the rows lower down (from AmritBani, Dec 6). `testThemes` runs each in all four themes for contrast, and measures search results' rows from the screenshot, since Apple's audit doesn't flag them. Run both on an iPhone and an iPad Simulator, one at a time: with both running at once, the audit lost the element for many of its flags. Then look at the screenshots at the two largest sizes for words broken mid-word, which the audit doesn't flag (on Dec 6 the eye found Downloads' "Down-load" at AX-XL). English only, so there's no language sweep.

**Pictures of flagged text:** every audit keeps each text it flags as cut off as its own picture, taken while the audit looks ("Flagged: ..." in the result bundle), so a person can see whether it's whole. Crops of a screenshot taken before the audit showed the wrong spot in AmritBani's runs, since the audit itself can move the page. The system's title, never drawn, has none.

**Expected issues** are written in AuditRules.swift (`expectedReason`), which the audit and both sweeps share, each with its reason. Each run lists the ones it met in the "expected (with the reason)" attachment. Each is narrow: it names its element or its area. A rule is never widened to turn a run green.
- Apple's contrast audit misreads text on iOS 26's see-through glass. When it flags contrast, the test measures the text's own pixels in a screenshot taken then, and the pixels decide at 4.5:1. In each text's frame the largest color group is the background, and the text's contrast is what the most different 0.5% of the other pixels reach (at least 20). A row, a button or a text read as one is measured by the texts inside it, the faintest deciding; a button whose label is one text is measured as itself. What they overrule is listed in the "contrast the screenshot overruled" attachment. A row whose texts are joined into one label with nothing inside can't be measured, so its flag stands. The method is checked against text at known contrasts (walk-through 9).
- Page text under the top bar, the search field or the player, or off the screen, is measured against the bar, so it's skipped when less than 8 points of it is in the clear. Anything with more in the clear (a tall paragraph, a line half under a bar) is measured there. Nothing in a bar's own accessibility tree is skipped, and only bars that can be tapped count.
- A screen's title is drawn by screenTitle and hidden from VoiceOver, so the audit can't see it cut off: testSweep checks each title fits between the top bar's buttons at its smallest (60% of the headline style at that text size).
- Controls that are switched off are left out of contrast (WCAG 1.4.3).
- The reader's text (test name "reader.block") grows through the app's own scale, up to 48 points (reader review finding 1), which Apple's dynamic type check can't see. It goes by the reader's own elements, not by frame. testSweep checks that it grows.
- The player stops growing at the first accessibility text size, on purpose, so the page keeps room to read (as AmritBani's): "partially unsupported" in the player's own tree.
- The system's screen title, kept in place under the app's own drawn title (screenTitle) for VoiceOver and the back button, and never drawn: text in a top bar whose label is that bar's title.
- In Settings, the theme samples ("Aa") and the text size slider's end letters ("A") are pictures of a setting at a fixed size.
- Home's Continue line shows the sentence's first words on one line, on purpose (spec 3.1). A favorite's or a search result's sentence stops at four lines, on purpose (step 9 review finding 5): only a sentence whose height is 3.5 lines of its font or more.
- The voice sheet cuts its rows at its lower edge until scrolled; the audit flags those without naming one. Only while a row of its list crosses the screen's lower edge.
- On the sweep's second look at Home (as used, and on a first launch), the audit scrolls Home's list on by itself while it looks and flags text cut off without naming any (Dec 6, item 2 below). Only on those two second looks, only flags with no element, and only when a different row is at the top of the list than when the audit began. The screen as it is then is kept as a picture.
- The system's own controls: the search field's Clear text button and the keyboard's empty typing-prediction slots.
- Text flagged as cut off fails unless a person has looked at that exact flag in its picture and found the text whole (SweepReviewed.swift, by device, size, screen and label; a second look is its own screen, "Downloads (scrolled)").
- "Partially unsupported" Dynamic Type flags on a list's text fail unless a person has looked at them in the sweep's screenshots and found the text grown (SweepReviewed.swift, by device, screen and label). See the phase 2 notes below for why the audit flags them.
- When a flag that stands names no element, the run keeps that screen's accessibility tree ("Tree ..."), so a person can find it.

## First run (Dec 5, 2026)

On two Simulators made for the run and deleted after (iPhone 17 and iPad Air 11-inch M4, iOS 27.2), the Debug build, recordings from data/raw/copies. Phase 2 of #719 fixed what they found (below); the same tests prove the fixes. This section is the record of that first run.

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

## Phase 2: the fixes (Dec 6, 2026)

The first run's findings, fixed in the commits from 0edd5a0 on, tested on two new Simulators (iPhone 17 and iPad Air 11-inch M4, iOS 27.2), deleted after. Contrast numbers are the theme's colors (check_theme_contrast.py) and, where measured, the screenshot's pixels.

1. **The accent:** ShirdiVani's four themes had AmritBani's colors from before its Dec 5 fixes, so they take AmritBani's new ones. Accent on cards: Parchment 2.86 to 4.59:1, Lotus 3.43 to 4.62, Sattva 4.37 to 4.64. On the page: Parchment 3.10 to 4.98, Lotus 3.68 to 4.95, Sattva 4.77 to 5.07. Dusk is unchanged (6.51 and 7.55). A Download button measures 4.58:1 on screen (2.86 before). The bar colors didn't change, so the lit word (4.54 to 7.55:1) and the highlight measure as before.
2. **List headers and footers** take the theme's secondary color: 5.02:1 (Parchment) to 5.95 (Dusk) on the page, from the system gray's 3.27 to 3.44.
3. **Parchment's secondary text on cards:** 4.48 to 4.63:1 (AmritBani's new secondary).
4. **Tap areas:** the player's speed (18 by 18 points before), Previous and Next (25 by 21), Follow (58 by 15, now 59 by 45), Downloads' buttons (70 by 18), About's links (19 tall) and onboarding's Skip (30 by 18) are 44 points or more. The sweep flags no tap area on either device. Skip is also 70% of the text color now, about 8:1 (3.43 before).
5. **Cut off:** every screen's title is drawn by screenTitle and shrinks to fit, so "Chapters XLIII & XLIV" is whole on iPhone at every size. The player's "Continue from" line has no line limit (its words are already the sentence's first eight) and Start over goes under it at the accessibility sizes; the longest in the book reads whole in four lines at AX-XL. The player stops growing at the first accessibility size and its voice capsule may wrap, so "Voice: Sai Anand Foundation" is whole at AX-XL. Seen in the screenshots and fixed too: at AX-XL Downloads broke "Download" into "Down-load"; its buttons now go under the words at those sizes.
6. **Dynamic Type:** About's heading grows (24 points at the default, a scaled metric). The "partially unsupported" flags: the player's are its cap, on purpose. The player's times are also the caption2 style, which a probe screen showed is flagged wherever it is (footnote and caption beside it weren't). The rest are rows and notes on the four List screens (Home's Random passage, the parayan's Start, Start day, Mark read, Mark Day 2 unread and Days, and the notes under Voices, Downloads and the parayan). Each is a text style and is grown in the sweep's XXXL and AX-XL screenshots; only rows low on a List screen are flagged, and on a probe screen the same row was flagged or not by where it sat. Most likely the audit, raising the text size in the running app, loses a List's rows as they're pushed off the screen. They're listed by name as looked at (SweepReviewed.swift).
7. **About's saibaba.org link** reads "saibaba.org, the site of the Shirdi Sai Baba Sanstha, USA" to VoiceOver, A3's own words. No new words.
8. **The iPad's contrast flags with no element** (Home's chapter list, the parayan's days, the Parchment credits): the full audit loses the element of some contrast flags; a contrast-only pass names them. On Home they're rows under the search field's glass. The audit now checks contrast in a pass of its own, and none is left on either device.
9. **VoiceOver and search:** when the search is submitted (the keyboard's Search key), VoiceOver moves to the first result, or says "No sentences found". While typing it stays in the field and says only "No sentences found", quietly, when nothing matches. Moving it after each letter, as first built, talked over the typing (the phase 2 review). Needs VoiceOver by hand.

The test code review of phase 1 ([its answers](../reviews/2026-12-05-test-code-review.md)) was folded in at the same time, and phase 2 had its own independent review ([its answers](../reviews/2026-12-06-accessibility-fixes-review.md)).

**Expected, with the reason (AuditRules.swift), as of the final run:** contrast under a bar (Home's rows under the search field; on the iPad a heading under the top bar and a line at the screen's lower edge); the reader's own scale; the player's cap; the system's title kept under the drawn one; Settings' fixed-size samples; Home's one-line Continue line; a favorite's or search result's sentence at four lines; the voice sheet's cut rows while one crosses its edge; the search field's Clear text button and the keyboard's empty prediction slots; and the looked-at lists in SweepReviewed.swift: two favorites whole on two and three lines on iPhone, and the List rows' Dynamic Type flags above. The pixels overrule a few contrast flags, each 4.58:1 or more on screen: the voice sheet's Done (4.93 to 5.16:1) and "Om Sai SatCharitra" at its lower edge (10.8 to 16:1), and on the iPad Home's chapter number 7 (4.58 to 6.50:1).

**Final runs (Dec 6), the Debug build with every fix, recordings from data/raw/copies:** all twelve UI tests pass on the iPad Air 11-inch and then on the iPhone 17: the ten walk-throughs (the audit's 52 screens with no issue left), testSweep (18 screens at three sizes) and testThemes (18 screens in four themes). The pixel check's known numbers measure 10.79, 2.86, 2.86 and 4.58:1 on both. The reader's title block grows 2.2 times at AX-XL on iPhone (31 to 68 points) and 2.0 times on iPad (37 to 74). The 162 logic tests and 74 pipeline tests pass, and so do validate_app_data.py and check_theme_contrast.py. A Release build for the Simulator builds and carries none of the test aids.

## From AmritBani, after reading phase 2 (Dec 6, 2026)

AmritBani read phase 2's fixes, made the same ones in its copy, and found three more things there (its commits fcc43f1 and eb4eed9). Each was checked here on two new Simulators (iPhone 17 and iPad Air 11-inch M4, iOS 27.2), deleted after.

1. **Downloads breaking words at XXXL.** AmritBani's Downloads broke a reciter's name mid-word at XXXL too ("Rajinder-pal", beside both buttons), so it puts the buttons under the words from XXXL up. Here every Downloads row was looked at at XXXL on both Simulators, with nothing on the device (Download only) and with one chapter of each voice on it (Download and Remove, the recordings copied into the Simulator's app folder): all six names and the buttons' words are whole. On the iPhone the names wrap between words ("Sai Anand / Foundation", "Nergish / Nirmal Udhas", "Surekha / Pandurangan") and Download and Remove go one under the other, at the right (the phase 2 review's ViewThatFits); the words keep about 215 points, and the longest word, "SatCharitra", needs about 155. On the iPad every row's words fit on their lines, with both buttons beside them. AmritBani's rows put both buttons side by side, which left the name about 120 points. **Not changed:** the buttons still go under the words only at the accessibility sizes. Stop wasn't seen (it needs a real download), but it shows alone and is shorter than Download, so its row has more room. Every other screen at XXXL was paged through to its end on both Simulators, read by eye from the screenshots, and checked with the Mac's text recognition for lines that end in a hyphen. No word is broken mid-word. The only breaks inside a word are at the text's own hyphens: Home's chapter titles on the iPhone ("Kirtan-/Paddhati", "Marriage-/Party", "Non-/compliance", "Maid-/Servant", "Vishnu-/Sahasra Nam") and the reader ("all-/pervasiveness", "sack-/cloth", "Sub-/Inspector").
2. **The sweep's second look.** Ported: at AX-XL every screen that can scroll (all but the share card) is looked at again after one swipe up, as "(scrolled)". The page is still by then: watched for 12 seconds after the swipe on both Simulators, Home's list didn't move. Some screens fit at AX-XL and get the same look twice (on the iPad onboarding, Favorites, Voices and the parayan's choosing screen; on the iPhone Favorites). The voice sheet's second look is the sheet raised to its full height. What the second looks turned up:
   - Nothing broken in the app. In the screenshots every scrolled screen's text is whole: Downloads' lower rows with the buttons under the words, Settings' lower rows, the parayan's days, search results, Help and About.
   - **Home's second look, both devices (as used, and on a first launch):** 1 to 6 flags of text cut off on each, with no element named. Cause, from a probe on both Simulators: the audit scrolls Home's list on by itself while it looks. After the swipe the list stood still for 12 seconds; during the audit it moved six or seven rows (about 850 points on the iPad). On the first look, at the top of the list, and at the list's end, the audit doesn't move it and flags nothing. With no element, nothing can be measured or pictured on its own. **Answer:** a narrow written expectation in AuditRules (`expectedReason`): only on Home's two second looks, only cut-off flags with no element, and only when a different row is at the top of the list than when the audit began (noted before the audit, compared in the handler). Each audit keeps the screen as it is then ("Flagged: ...: no element"), so a person can still look.
   - **Settings' second look, iPhone:** "Dusk" and "Lotus" flagged as cut off. The audit had scrolled the page back up to the themes while it looked: Dusk was at y 298, off the top in the screenshot taken just before. Their own pictures show each name whole on one line. Listed as looked at (SweepReviewed.swift); AmritBani's second look flagged its theme names the same way.
3. **Pictures of flagged text.** Ported into the shared audit (AuditRules' `audit`), so the walk-through's audit and both sweeps keep them: each text flagged as cut off is kept as its own picture, taken while the audit looks, except the system's title (never drawn) and an element off the screen. A flag with no element keeps the whole screen as it is then, once an audit. They settled the Settings flags above, where the screenshot taken before the audit doesn't show the themes at all. On the iPhone the final run kept 30: Home's Continue line and the two favorites at each size and in each theme, the favorites again on the second look, Settings' two theme names, and the screen for each flag with no element (the voice sheet's cut rows, Home's second looks). The iPad's audits flagged no cut-off text with an element, so it kept only Home's two second looks.

The change to the UI tests had an independent review (an Opus agent). It found: items 2 and 3 missing here (added); the Home rule matched more names than its comment said (now the two names exactly); the voice sheet's rule had been widened to its second look with no flag to show for it (put back); "moved" compared a frame to the point, so a 1-point shift would have counted (now a different row at the top); a flag passed by the Home rule left nothing to look at (now the screen is kept); the picture could be asked of an element off the screen (now skipped); the row's words could be read from a row with none (now checked); and wording out of step. All fixed.

**Final runs (Dec 6), the Debug build, recordings from data/raw/copies, after the review's fixes:** all twelve UI tests pass on the iPhone 17 and then on the iPad Air 11-inch: the ten walk-throughs (the audit's 52 screens with no issue left), testSweep (18 screens at three sizes, and 17 second looks at AX-XL) and testThemes (18 screens in four themes). The pixel check's known numbers measure 10.79, 2.86, 2.86 and 4.58:1 on both. The reader's title block grows 2.2 times at AX-XL on iPhone (31 to 68 points) and 2.0 times on iPad (37 to 74). The 162 logic tests and 74 pipeline tests pass, and so do validate_app_data.py and check_theme_contrast.py. No app code changed.

## Onboarding's pages 2 and 3 (Dec 6, 2026)

The sweeps opened onboarding on its first page only (O1), so its second and third pages (O2 Parayan, O3 Settings) were never swept or audited. They're now screens of their own, "Onboarding, page 2" and "Onboarding, page 3", in the sweep and the theme sweep: twenty screens, with nineteen second looks at AX-XL. Checked on two new Simulators (iPhone 17 and iPad Air 11-inch M4, iOS 27.2), deleted after.

1. **How they open.** OnboardingView has had a debug-only aid since step 2 that nothing used: `-SVOnboardingPage <n>`, the page to start on, counted from 0. Read in the code first, then tried on the iPhone Simulator with `-SVOpen onboarding`: the page indicator read "page 2 of 3" and "page 3 of 3". So there's no new aid; ContentView's list of aids now names it. Each page is ready on its title, looked for in the page's own scroll view, since Home stays in the tree under the cover. Its step checks that the title is on the screen, so a page kept beside the one showing can't stand in for it. In that probe only the page showing had its title in the tree.
2. **What they show,** in the screenshots at every size and in every theme, on both devices:
   - Default and XXXL: the icon, the title and the words whole, with room to spare above the page dots.
   - AX-XL on the iPhone: the words run past the first screenful, under the page dots, to the top of the gold button, as page 1's do; the scroll view keeps them from being cut off (AmritBani's breaker finding 8). The second look after a swipe up shows the rest whole, ending above the dots. On the iPad each page fits at AX-XL, so its second look is the same screen.
   - No word is broken mid-word at any size: lines break between words, and "7-day" stays whole.
   - Next (page 2) and Get started (page 3), measured from the screenshots: 354 points wide on the iPhone and 772 on the iPad, about 52 tall at the default size, 60 at XXXL and 80 at AX-XL. Black on the gold, 9.7:1 by the colors. Skip (page 2) is at least 44 by 44 points and 70% of the text color, 8.5:1 on white and 10:1 on black by the colors. Page 3 has no Skip; a spacer keeps Get started where Next was.
   - Themes: onboarding draws on the system background, so in Sattva, Parchment and Lotus it's white with black words, and in Dusk black with white words. The gold button and its black label are the same in all four.
   - Seen, not changed: on the iPad, O3 still says "your phone's text size". The words are Nikhil's to change.
3. **Flags: none.** On both devices the sweep's audit (cut-off text, labels and tap areas, at three sizes and on the second look) and the theme sweep's (contrast, in four themes) flagged nothing on either page: no issue, nothing expected and nothing overruled. No fix and no new expectation. Onboarding isn't one of the walk-through audit's screens, so the audit's other checks (Dynamic Type among them) haven't looked at it, as before; the screenshots show its words growing with the text size.

The change had an independent review (an Opus agent). It found the code sound and the claims borne out by the runs, and asked for this text to say which of the audit's checks ran on onboarding, that the probe was on the iPhone only, that the aid dates from step 2, and the button heights rounded. All fixed.

**Final runs (Dec 6), the Debug build, recordings from data/raw/copies:** all twelve UI tests pass on the iPhone 17 and then on the iPad Air 11-inch: the ten walk-throughs (the audit's 52 screens with no issue left), testSweep (20 screens at three sizes, and 19 second looks at AX-XL) and testThemes (20 screens in four themes). The pixel check's known numbers measure 10.79, 2.86, 2.86 and 4.58:1 on both. The reader's title block grows 2.2 times at AX-XL on iPhone (31 to 68 points) and 2.0 times on iPad (37 to 74). The 162 logic tests and 74 pipeline tests pass, and so do validate_app_data.py and check_theme_contrast.py. The app's code didn't change, only a comment in ContentView.

## The marked sentence, phone test T20 (Dec 6, 2026)

T20 found the sentence a search result opens at hard to find: a thin underline and a 2-point margin mark, a line under the top bar. It now has a soft tint (the accent at 16% over the page) and opens about a third of the way down (spec 3.7). Checked on new iPhone 17 and iPad Air 11-inch (M4) Simulators (iOS 27.2), deleted after.

1. **Contrast.** check_theme_contrast.py checks the tint in all four themes. Primary text on it is 9.46:1 or more and the accent's underline 3.96:1 or more. The tint is 1.24:1 or more against the page and 1.16:1 or more against the highlight. In CIE Lab distance it's 10.3 or more from the page and 12.0 or more from the highlight. Those last four bars sit just under these numbers: they stop the tint from getting fainter or nearer the highlight. Whether marked and lit look clearly different was judged by eye, in screenshots of both side by side in each theme.
2. **Where it lands,** from testMarkedUnitLandsInView, as a share of the area between the top bar and the player.
   - iPhone, default size: 23.32 at 28%, 26.60 at 29%, the heading 23.26 at 35% and the summary 23.2 at 18%. At AX-XL: 31%, 23%, 35% and 29%. Before the fix, at the default size, 23.32 was at 5% and 26.60 at 6%.
   - iPad, default size: 30%, 27%, 34% and 12%. At AX-XL: 30%, 29%, 34% and 19%.
   - Sentences land about a line high: their start in the paragraph is estimated by characters. The heading's start is exact. The summary sits just under the chapter's title, and the page can't scroll it lower.
3. **The tests can fail.** On the app before the fix the new checks fail: the search walk-through's tint check, testPlayEndsTheMark's tint check and testMarkedUnitLandsInView at 23.32. On a build whose mark never ends, testPlayEndsTheMark fails too: with Follow off, one block is still marked. Its first version passed that build (the review's finding 1).
4. **Sweeps.** The new screen, chapter XXIII opened at 23.32, had no flags at any of the three sizes, on the second look or in any theme. Nothing stood, nothing was expected and nothing was overruled.

The change had an independent review (an Opus agent): 4 should-fix and 7 nits ([answers](../reviews/2026-12-06-marked-sentence-review.md)).

**Final runs (Dec 6), the Debug build with the review's fixes, recordings from data/raw/copies:** all fourteen UI tests pass on the iPhone 17: the twelve walk-throughs (the audit's 52 screens with no issue left), testSweep (21 screens at three sizes, and 20 second looks at AX-XL) and testThemes (21 screens in four themes). The pixel check's known numbers measure 10.79, 2.86, 2.86 and 4.58:1. The three walk-throughs this change adds or changes also pass on the iPad; the full sweeps weren't run there. The 182 logic tests and 74 pipeline tests pass, and so do validate_app_data.py and check_theme_contrast.py. Screenshots are in docs/phone-tests/2026-12-06-marked-sentence.

## What still needs a person

- How the recitations sound, at every speed, and whether each word lights on time.
- The lock screen, Control Center, headphones, calls and the car.
- Real downloads over Wi-Fi.
- VoiceOver by hand, on a Release or TestFlight build: a Debug build has VoiceOver read the test value on the lit paragraph ("lit 11.11"). Check that VoiceOver moves to the first search result when the search is submitted, stays in the field while typing, and says "No sentences found".
- Whether it feels right.
