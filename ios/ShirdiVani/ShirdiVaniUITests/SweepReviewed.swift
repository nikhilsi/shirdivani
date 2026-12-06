/// Cut-off text flags that a person has looked at in the screenshot and found whole on screen, by device, text size,
/// screen and label ("iPhone XXXL Help: Search"), so they're listed instead of failing. The audit walk-through looks
/// them up at the default size. Any flag not here fails until someone crops it out of the screenshot, looks, and,
/// if the text is whole, adds it with the date.
let reviewedClipping: Set<String> = [
    // Dec 5, 2026 (#719), cropped from the first audit run and the first sweep on the iPhone 17 Simulator: the
    // player's voice capsule reads "Voice: Sai Anand Foundation" whole at the default size and XXXL. At AX-XL it is
    // really cut ("Voice: Sai Anand F..."), so AX-XL isn't here.
    "iPhone default Chapter XI: Voice: Sai Anand Foundation",
    "iPhone default Chapter XI playing: Voice: Sai Anand Foundation",
    "iPhone default Chapters XLIII & XLIV: Voice: Sai Anand Foundation",
    "iPhone XXXL Chapter XI: Voice: Sai Anand Foundation",
    "iPhone XXXL Chapter XI playing: Voice: Sai Anand Foundation",
    "iPhone XXXL Chapters XLIII & XLIV: Voice: Sai Anand Foundation",
]
