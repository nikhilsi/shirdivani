"""Check the contrast of ShirdiVani's theme colors (spec 3.2), with the WCAG 2.x formula.

Adapted from AmritBani's scripts/check_theme_contrast.py. Reads ios/ShirdiVani/ShirdiVani/Theme/AppTheme.swift
and prints, for each theme:
  - primary and secondary text on the page and on cards (at least 4.5:1),
  - the accent on the page and on cards (at least 4.5:1): it colors text and icons too, such as Home's captions
    and chapter numbers, the player's controls and the parayan's buttons,
  - black or white on the accent, whichever has more contrast (onAccentColor; at least 4.5:1),
  - primary text on the highlight, the sentence being read (at least 7:1),
  - the highlight against the page (at least 1.4:1). AmritBani never checks this. In a paragraph taller than
    the screen the margin bar marks the whole paragraph, so the tint and the underline are what single out the
    sentence (reader review finding 2). 1.4:1 is this app's bar, not a WCAG one: the tint is the second cue,
    the underline the first;
  - the bar color, which draws the margin bar and the underline, against the highlight and the page
    (at least 3:1, WCAG's bar for marks that aren't text);
  - the word being read (#716): the page color on the bar color (at least 4.5:1), and that word's box
    against the highlight around it (the bar on the highlight, above).
Exits 1 when any pair falls below its bar.

Usage: python3 -I scripts/check_theme_contrast.py
"""
import re
import sys
from pathlib import Path

SWIFT = Path(__file__).resolve().parents[1] / "ios/ShirdiVani/ShirdiVani/Theme/AppTheme.swift"


def lum(rgb):
    def ch(c):
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(c) for c in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def main():
    src = SWIFT.read_text(encoding="utf-8")
    themes = re.findall(r"static let (\w+) = AppTheme\((.*?)\n    \)", src, re.S)
    failed = False
    for name, body in themes:
        col = {k: tuple(float(x) for x in v) for k, *v in re.findall(
            r"(\w+): Color\(red: ([\d.]+), green: ([\d.]+), blue: ([\d.]+)\)", body)}
        checks = [
            ("primary on page", ratio(col["primaryTextColor"], col["backgroundColor"]), 4.5),
            ("secondary on page", ratio(col["secondaryTextColor"], col["backgroundColor"]), 4.5),
            # Text sits on cards too (Home's rows, the lists, the player), and the accent colors text and icons
            # (Continue, Follow, the speed, the voice, Start, Mark read): Apple's accessibility audit found the
            # accent below 4.5:1 in Sattva, Parchment and Lotus, and Parchment's secondary text at 4.48:1 on cards
            # (#719, Dec 5). The same pairs as AmritBani's script (#714).
            ("primary on card", ratio(col["primaryTextColor"], col["cardBackgroundColor"]), 4.5),
            ("secondary on card", ratio(col["secondaryTextColor"], col["cardBackgroundColor"]), 4.5),
            ("accent on page", ratio(col["accentColor"], col["backgroundColor"]), 4.5),
            ("accent on card", ratio(col["accentColor"], col["cardBackgroundColor"]), 4.5),
            # Drawn on the accent (the player's loading spinner on the Play button): black or white, whichever
            # has more contrast (onAccentColor).
            ("on-accent on accent", max(ratio((0, 0, 0), col["accentColor"]), ratio((1, 1, 1), col["accentColor"])), 4.5),
            ("primary on highlight", ratio(col["primaryTextColor"], col["highlightColor"]), 7.0),
            ("highlight against page", ratio(col["highlightColor"], col["backgroundColor"]), 1.4),
            ("bar on highlight", ratio(col["highlightBarColor"], col["highlightColor"]), 3.0),
            ("bar on page", ratio(col["highlightBarColor"], col["backgroundColor"]), 3.0),
            ("lit word (page on bar)", ratio(col["backgroundColor"], col["highlightBarColor"]), 4.5),
        ]
        line = ", ".join("%s %.2f:1%s" % (label, r, "" if r >= need else " (BELOW %.1f)" % need) for label, r, need in checks)
        print("%-9s %s" % (name, line))
        failed |= any(r < need for _, r, need in checks)
    if failed:
        print("CONTRAST CHECK FAILED")
        sys.exit(1)
    print("contrast check passed")


if __name__ == "__main__":
    main()
