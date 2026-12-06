/// Flags that a person has looked at in the screenshots and found fine, so they're listed instead of failing. Any flag
/// not here fails until someone crops it out of the screenshot, looks, and, if the text is fine, adds it with the date.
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
    "iPhone Home: Opens the book at a random paragraph and plays from there.",
    "iPhone Home, first launch: Random passage",
    "iPhone Home, first launch: Opens the book at a random paragraph and plays from there.",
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
