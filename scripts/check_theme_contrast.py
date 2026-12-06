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
    against the highlight around it (the bar on the highlight, above);
  - the marked tint, behind the unit a search result or a favorite opens at (markedColor; phone test T20).
    Primary text on it is at least 4.5:1 (a marked unit is drawn in the primary color). The accent's underline on
    it is at least 3:1. Against the page the tint is at least 1.2:1: it has to be seen. Against the highlight it's
    at least 1.15:1: it mustn't pass for the sentence being read. Contrast alone misses hue and depth of color. The
    tint must also be 10 or more from each in CIE Lab distance (CIE76, D65). About 2 is the smallest difference an
    eye sees side by side. These bars are this app's, not WCAG's. They were set just under the Dec 6 colors (1.24,
    1.16, 10.3 and 12.0 at the least). They stop the tint from getting fainter or nearer the highlight. Whether
    marked and lit look clearly different was judged by eye, in screenshots of both side by side in each theme
    (docs/phone-tests/2026-12-06-marked-sentence). The tint must be the accent at 16% over the page, rounded to three
    places, as AppTheme says.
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


def lab(rgb):
    """CIE L*a*b* of an sRGB color, with the D65 white."""
    def ch(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(c) for c in rgb)
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883

    def f(t):
        return t ** (1 / 3) if t > (6 / 29) ** 3 else t / (3 * (6 / 29) ** 2) + 4 / 29
    return 116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z))


def distance(a, b):
    """CIE76 color difference: the straight line between two colors in L*a*b*."""
    return sum((p - q) ** 2 for p, q in zip(lab(a), lab(b))) ** 0.5


# The marked tint is the accent at this share over the page (AppTheme.markedColor).
MARKED_SHARE = 0.16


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
            ("primary on marked tint", ratio(col["primaryTextColor"], col["markedColor"]), 4.5),
            ("accent underline on marked tint", ratio(col["accentColor"], col["markedColor"]), 3.0),
            ("marked tint against page", ratio(col["markedColor"], col["backgroundColor"]), 1.2),
            ("marked tint against highlight", ratio(col["markedColor"], col["highlightColor"]), 1.15),
        ]
        distances = [
            ("marked tint from page", distance(col["markedColor"], col["backgroundColor"]), 10),
            ("marked tint from highlight", distance(col["markedColor"], col["highlightColor"]), 10),
        ]
        line = ", ".join("%s %.2f:1%s" % (label, r, "" if r >= need else " (BELOW %.2f)" % need) for label, r, need in checks)
        line += ", " + ", ".join("%s %.1f in Lab%s" % (label, d, "" if d >= need else " (BELOW %d)" % need)
                                 for label, d, need in distances)
        expected = tuple(round(p * (1 - MARKED_SHARE) + a * MARKED_SHARE, 3)
                         for p, a in zip(col["backgroundColor"], col["accentColor"]))
        derived = all(abs(m - e) < 0.0015 for m, e in zip(col["markedColor"], expected))
        if not derived:
            line += ", marked tint NOT the accent at %d%% over the page (that is %s)" % (MARKED_SHARE * 100, expected)
        print("%-9s %s" % (name, line))
        failed |= any(r < need for _, r, need in checks + distances) or not derived
    if failed:
        print("CONTRAST CHECK FAILED")
        sys.exit(1)
    print("contrast check passed")


if __name__ == "__main__":
    main()
