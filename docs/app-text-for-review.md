# App text waiting for Nikhil's OK

Drafted Dec 1, 2026 with the app shell (step 2, #678). Rule: app text gets Nikhil's OK before it ships (CenterEye writing-rules, rule 28: a title and two to four short sentences, no taglines, no payoff clauses, no marketing lines). Each entry is marked built (in the shell now, as a draft) or later (drafted for a step still to come).

Labels and buttons that AmritBani already uses, as Nikhil approved them there, are listed once at the end and not repeated here.

## Onboarding

| ID | State | Title | Text |
|---|---|---|---|
| O1 | built | ShirdiVani | Read Shri Sai Satcharitra while it is read aloud. The sentence being read is highlighted. Reading works without internet. It's free. There are no ads and no sign-in. |
| O2 | later (step 8) | Parayan | Pick a 7-day saptah, Thursday to Thursday, or a chapter a day. The home screen shows today's chapters. You can also open the book at a random passage. |
| O3 | built | Settings | The gear at the top right holds your choices. Pick a theme and a text size there. ShirdiVani also follows your phone's text size. |

O1 follows AmritBani's approved first page. The shell shows O1 and O3 only, since parayan isn't built yet.

## About

| ID | State | Heading | Text |
|---|---|---|---|
| A1 | built | About | ShirdiVani is a free app for reading Shri Sai Satcharitra while it is read aloud. The sentence being read is highlighted. There are no ads and no sign-in. The app doesn't track you. |
| A2 | built | The book | Govind Raghunath Dabholkar wrote Shri Sai Satcharitra in Marathi verse. Shri Sai Baba gave him the name Hemadpant. The book was published in 1930. N.V. Gunaji's English came out in 1944. |
| A3 | built | The text | The English text comes from saibaba.org, the site of the Shirdi Sai Baba Sanstha, USA. ShirdiVani fixes typing slips and follows the wording the readers use. Every change is listed in ShirdiVani's public code. |
| A4 | built | Readers | Each voice in the catalog, its name and where its recording comes from (the credit lines under "Voices and downloads" below). Built from the catalog, so it never names a reader or a count the app doesn't have (voices review, finding 8). |
| A5 | built | Privacy | ShirdiVani does not collect anything about you. Your settings and your place in the book stay on your phone. The app uses the internet only for recordings. |
| A6 | built | (link) | Write to us: support@shirdivani.app |
| A7 | built | The photograph | The photograph of Shri Sai Baba was taken in Shirdi around 1915. It is in the public domain. Link: The photograph on Wikimedia Commons |

Below A3, a link row: saibaba.org.

## Help

| ID | State | Title | Text |
|---|---|---|---|
| H1 | built | Going home | Tap the house at the top left of any screen. |
| H2 | built | Themes and text size | There are four themes. They are Sattva (light), Parchment (warm), Dusk (dark) and Lotus (saffron). Set the text size in Settings. ShirdiVani also follows your phone's text size. |
| H3 | built | Questions | Write to support@shirdivani.app. |
| H4 | later (step 5) | Following along | Open a chapter and tap Play. The sentence being read is highlighted. The page moves with it. Tap any sentence to play from there. Turn off Follow to read ahead. |
| H5 | later (step 5) | Speed | Tap 1x in the player. Choose any speed from 0.25x to 2x. The voice keeps its pitch. |
| H6 | later (step 3) | Continue | ShirdiVani remembers where you stopped reading or listening. The home screen shows it under Continue. |
| H7 | later (step 7) | Voices | Tap Voice under the player to choose a reader. If a reader's recording of a chapter is incomplete, that chapter plays in the Sai Anand Foundation's reading, or in Avani Pandya's. The voice list shows which chapters. |
| H8 | later (step 8) | Parayan | Pick a schedule and a start day. Today's chapters show on the home screen. Tap Mark read if you read a day without listening. |
| H9 | later (step 8) | Random passage | Tap Random passage on the home screen. It opens the book at a random paragraph and plays from there. Your Continue place doesn't move. |
| H10 | later (step 7) | Without the internet | A chapter is kept on your phone after it first plays. It then plays without the internet. Downloads in Settings keeps a voice's whole book. |

H1 to H3 follow AmritBani's approved entries, with the names changed.

## On the home screen

| Where | Text |
|---|---|
| Heading under the bar | Shri Sai Satcharitra |
| Bar title | ShirdiVani |
| Today's parayan row, with no parayan | Today's parayan · Start a parayan · Saptah, Thursday to Thursday, or a chapter a day (built, step 8) |
| Today's parayan row, while one runs | Today's parayan · *today's readings, such as Chapters XIV to XXII* · *the schedule* · Day *n* of *total*, for example "Saptah · Day 3 of 7" (built, step 8) |
| Today's parayan row, once every day is read | Today's parayan · Parayan complete · *the schedule*. All *total* days are read. (built, step 8) |
| Random passage row | Random passage · Opens the book at a random paragraph and plays from there. (built, step 8; shown only when the build has recordings. "plays from there" matches spec 3.6 and H9: parayan review finding 7) |
| Random passage row, without the internet and no chapter on the phone | No chapter is on this iPhone to play without the internet. (built, draft; shown in place of the footnote for 5 seconds and read out by VoiceOver; "iPad" on an iPad. Parayan review finding 2) |
| Continue row, once the reader sets a place | Continue · *the chapter line, such as Chapter XI* · *the chapter's title* |
| Chapter rows | *the number* · *the draft title from data/text/titles.json* |

## Settings

| Where | Text |
|---|---|
| Font size preview | Bow to Shri Sai. Peace be to all. (the book's closing line) |
| Theme swatches | Aa, in the reading font (AmritBani shows ੴ) |
| Rows | About ShirdiVani · Credits, sources and privacy; Help · How each part of the app works |

## Errors

| Where | Text |
|---|---|
| The bundled book is missing | The book is missing from this build. |
| The bundled book can't be read | The book couldn't be read: *the system's reason* |
| A chapter can't be read | This chapter couldn't be read. |

## Parayan (step 8)

Built Dec 1 (step 8, #684), as drafts. The screen opens from Today's parayan on the home screen.

| Where | Text | State |
|---|---|---|
| The screen's title | Parayan | built |
| Choosing: the section | Schedule | built |
| Schedule names | Saptah, 7 days / Thursday to Thursday, 8 days / A chapter a day, 48 days | built, draft |
| Under Saptah | The book in seven days, starting on any day. The days follow the Sansthan's Hindi edition. | built, draft |
| Under Thursday to Thursday | Starts on a Thursday, Baba's day. The same seven days, then the Epilogue again on day 8. | built, draft |
| Under A chapter a day | One reading a day. Devotees call it the 51-day parayan. This English book joins three pairs of chapters, so it takes 48 days. | built, draft (spec 8, question 5) |
| The start day | Start day · *a date*. Thursday to Thursday offers Thursdays only: the last one and the next four, for example "Thursday, Dec 3" | built |
| Under the start day | The dates are a guide. If you miss a day, the next day waits for you. | built, draft |
| The button | Start | built |
| Running: the heading | *the schedule's name* · Started *weekday, month day* · Day *n* of *total* | built, draft |
| Running: today's section | Today: Day *n* · *weekday, month day*, when that day's date is today; otherwise Day *n* · *weekday, month day*, for example "Day 8 · Thursday, Dec 3" (a slipped day, a future start, or a day reached early) | built, draft (parayan review finding 5) |
| Today's place, when it's in one of today's readings | Continue · *the chapter line* · *the sentence's first words* | built, as on the home screen |
| Today's readings | *the chapter line* · *the title* (the Epilogue shows its name once) | built |
| The button under today | Mark read | built, draft |
| Mark read asks | Mark Day *n* read? · Mark read · Cancel | built, draft |
| Under today | Play reads today's chapters and stops at the end of the day. If you read without listening, tap Mark read. | built, draft |
| The days section | Days | built |
| Each day | Day *n* · *short weekday, month day* · *its readings, such as Chapters I to VI, Chapters XLIII to L and the Epilogue, The Epilogue, Chapter XI* · Today (on today's row) | built, draft |
| VoiceOver value on a day that's done | Read | built, draft |
| Under the most recent day done | Mark Day *n* unread | built, draft (parayan review finding 3, Nikhil's option b) |
| Mark unread asks | Mark Day *n* unread? · Day *n* becomes today again. · Mark unread · Cancel | built, draft |
| Above the player when a day finishes by playing | Day *n* is read. | built, draft; read out by VoiceOver, gone after 4 seconds (parayan review finding 4) |
| Stop | Stop this parayan · under it: One parayan runs at a time. | built, draft |
| Stop asks | Stop this parayan? · The days you have read and your place in it are forgotten. · Stop parayan · Cancel | built, draft |
| Once every day is read | All *total* days are read. · Start another parayan | built, draft |

Help (H8, H9) and the onboarding page about parayan (O2) above are still drafts for step 9, which builds Help, About and onboarding (#685).

## The player (step 5)

| Where | Text | State |
|---|---|---|
| VoiceOver label on the Previous button | Previous sentence | built, draft (AmritBani says "Previous line") |
| VoiceOver label on the Next button | Next sentence | built, draft (AmritBani says "Next line") |
| The voice under the controls | Voice: Sai Anand Foundation | built, step 7: AmritBani's "Voice: *name*" capsule. It opens the voice list. With one voice in the catalog it shows the name alone |
| The strip above the player when another chapter plays | Playing: *chapter line* · *title* | built, AmritBani's "Playing: *name*" (player review finding 2) |
| VoiceOver hint on that strip's chapter name | Opens the chapter playing | built, draft |
| VoiceOver label on Play before the chapter is loaded, when there's a place to pick up at | Continue | built, draft (finding 8) |
| VoiceOver value on Play while the recording loads | Loading | built, draft (finding 8) |
| Note above the player when a tapped sentence has no timing | This sentence can't be played on its own. | built, draft; AmritBani says "This line has no recording." (finding 10) |
| Under the player when a chapter plays in another voice than the one chosen (the chosen voice's reading of it is incomplete) | Chapter VI in Avani Pandya's reading | built, draft; the chapter line and the reading are filled in ("the Sai Anand Foundation's reading" for the default: a foundation or a podcast has no voice). AmritBani says "Bhai Jarnail Singh at Taksal length" for its length fallback |

## Voices and downloads (step 7)

| Where | Text | State |
|---|---|---|
| Settings rows | Voice · *the chosen voice's name*; Downloads · Keep a voice's whole book on this iPhone | built, draft. AmritBani says "Keep reciters and whole books on this iPhone" |
| The voice list's title | Voice | built |
| Under each voice: where the recording comes from | From the Sai Anand Foundation's podcast. The reader isn't named. / From Avani Pandya's podcast, at shrisaikrupa.com. / From Nergish Nirmal Udhas's podcast. / From MnM Talkies' podcast. / From the Om Sai SatCharitra podcast. The reader isn't named. / From Surekha Pandurangan's podcast. | built, draft (scripts/write_audio_catalog.py). Only what spec 4.2 records |
| Under a voice that lacks chapters | Chapters VI, VIII and XX play in Avani Pandya's reading. | built, draft; the chapters and the reading are filled in, numbered as the chapter lines number them. "Chapter XXXVII plays in the Sai Anand Foundation's reading." for one chapter |
| How a sentence names each reading | the Sai Anand Foundation's reading / Avani Pandya's reading / Nergish Nirmal Udhas's reading / Sai Deodhar's reading / the Om Sai SatCharitra reading / Surekha Pandurangan's reading | built, draft (scripts/write_audio_catalog.py, READINGS) |
| Under the voice list | Every voice reads the same text. Your choice is remembered. | built, draft |
| Downloads: the section | Voices | built |
| Downloads: under each voice | The whole book · *size* | built, draft. A voice's book includes the chapters another voice fills in, so every chapter plays without the internet |
| Downloads: under the list | Downloads wait for Wi-Fi. They keep going when the iPhone is locked. A chapter that has played is already on this iPhone. Free space on this iPhone: *size*. | built, draft; AmritBani's with the middle sentence added |
| Downloads: removing | Remove *the reading* from this iPhone? It will play from the internet again. You can download it here again. | built, draft; AmritBani's with the reading named, for example "Remove the Sai Anand Foundation's reading from this iPhone?" |
| Downloads: not enough space | Downloading *the reading* needs *size*. There's room for *size*. That counts what's already downloading. It also leaves 300 MB free for the iPhone. | built, AmritBani's with the reading named |
| VoiceOver labels on a voice's Download, Stop and Remove | Download *the reading* / Stop downloading *the reading* / Remove *the reading* | built, draft (voices review, finding 9) |
| VoiceOver hint on Voice under the player | Opens the voice list | built, draft (voices review, finding 9) |

The download states are AmritBani's: Download, Stop, Remove, Downloading: *x* of *y*, Waiting for Wi-Fi: *x* of *y*, *x* of *y* on this iPhone, On this iPhone, Not enough space, OK.

VoiceOver also announces the problem messages and "Waiting for the internet." as they appear (finding 8). The player's other words are AmritBani's, unchanged: Continue from: *the sentence's first words*, Start over, Play, Pause, Speed, Follow, Follow along, Position, Waiting for the internet., This recording is missing from the app., The recording couldn't play. Check your internet connection. Then tap Play to try again.

## Kept as AmritBani has them

Home, Help, Settings, About, Theme, Font size, Preview at *n* points, Continue, Next, Get started, Skip, Loading…, Unable to load, the theme names (Sattva, Parchment, Dusk, Lotus).
