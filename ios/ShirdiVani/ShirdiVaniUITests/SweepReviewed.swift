/// Flags that a person has looked at in the screenshots and found fine, so they're listed instead of failing. Any flag
/// not here fails until someone looks at it and, if the text is fine, adds it with the date. A cut-off flag's own
/// picture, taken as the audit flagged it, is kept as "Flagged: <the look's name>: <label>" (AuditRules.audit; in a
/// sweep the look's name is "<device> <size> <screen>"). A crop of the screen's screenshot can show the wrong spot,
/// since the audit can move the page.
/// AuditRules.isReviewed looks them up; an entry ending in "*" matches by its start, for a label with a number in it
/// that changes from run to run.

/// Cut-off text flags found whole on screen, by device, text size, screen and label ("iPhone XXXL Help: Search").
/// The audit walk-through looks them up at the default size.
let reviewedClipping: Set<String> = [
    // Dec 6, 2026 (#719), from the first sweep after the fixes, iPhone 17 Simulator: two favorites, each whole on two
    // or three lines (the four-line rule in AuditRules passes only a sentence that reaches four).
    "iPhone default Favorites: To the surprise of all, Baba kept silent without uttering a single word.",
    "iPhone default Favorites: Once Shama was bitten by a poisonous snake.",
    "iPhone XXXL Favorites: To the surprise of all, Baba kept silent without uttering a single word.",
    "iPhone XXXL Favorites: Once Shama was bitten by a poisonous snake.",
    // Dec 6, 2026, the second look at AX-XL, iPhone 17 Simulator: the audit scrolled Settings back up to the themes
    // while it looked (Dusk at y 298, off the top in the screenshot taken just before), and flagged two theme names.
    // Their own pictures, taken then, show each whole on one line. AmritBani's second look flagged its theme names too.
    "iPhone AX-XL Settings (scrolled): Dusk",
    "iPhone AX-XL Settings (scrolled): Lotus",
    // Dec 6, 2026 (#694), iPhone 17 Simulator: the same on Settings with the Family voices row. Their own pictures show
    // each whole on one line.
    "iPhone AX-XL Settings, family voice (scrolled): Dusk",
    "iPhone AX-XL Settings, family voice (scrolled): Lotus",
    // The player's voice capsule (Dec 5) isn't flagged since it may wrap to two lines (#719), so its entries are gone.
]

/// "Partially unsupported" Dynamic Type flags on a list's text, found grown in the sweep's screenshots at XXXL and
/// AX-XL (or pushed below the screen there), by device, screen and label, from the audit walk-through at the default
/// size. Every one is a text style. They come only on the four List screens, and only on rows and notes low on the
/// screen, which the larger sizes push down and off it; the same text styles on About, Help and Settings (scroll
/// views) and the rows higher up aren't flagged. The likely cause: a List takes rows off the screen out of the
/// accessibility tree, so as the audit raises the text size in the running app it loses them before the largest
/// sizes. On a probe screen the same row was flagged or not by where it sat (#719, Dec 6).
let reviewedDynamicType: Set<String> = [
    // Dec 6, 2026, iPhone 17 Simulator, all four themes.
    "iPhone Home: Random passage",
    "iPhone Home, first launch: Random passage",
    // Dec 6, 2026, iPhone 17 Simulator, all four themes: the same row's line in the words Nikhil approved that day
    // (it said "and plays from there." before), flagged as the old words were, and grown in the sweep's Home
    // screenshots at XXXL and AX-XL.
    "iPhone Home: Opens the book at a random paragraph and reads it.",
    "iPhone Home, first launch: Opens the book at a random paragraph and reads it.",
    "iPhone Voices: Every voice reads the same text. Your choice is remembered.",
    "iPhone Downloads: Downloads wait for Wi-Fi. They keep going when the iPhone is locked. A chapter that has played is already on this iPhone. Free space on this iPhone: *",
    "iPhone Parayan, choosing: Start day",
    "iPhone Parayan, choosing: Start",
    "iPhone Parayan, choosing: The dates are a guide. If you miss a day, the next day waits for you.",
    // Dec 6, 2026, iPad Air 11-inch Simulator, all four themes.
    "iPad Voices: Every voice reads the same text. Your choice is remembered.",
    "iPad Downloads: Downloads wait for Wi-Fi. They keep going when the iPad is locked. A chapter that has played is already on this iPad. Free space on this iPad: *",
    "iPad Parayan, choosing: Start",
    "iPad Parayan, day 3: Mark read",
    "iPad Parayan, day 3: Play reads today's chapters and stops at the end of the day. If you read without listening, tap Mark read.",
    "iPad Parayan, day 3: Days",
    "iPad Parayan, day 3: Mark Day 2 unread",
]
