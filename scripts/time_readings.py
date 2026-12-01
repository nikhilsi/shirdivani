"""Time every unit of a voice's readings against its recordings (spec 4.3; step 4 #680 for Avani
Pandya, step 6 #682 for the other five).

Input: the app's text (data/app/chapters/<key>.json, from build_app_data.py) and the recognizer's
word-timed transcript of each copy (data/raw/transcripts-copies/<voice>/<key>.txt, from
transcribe_readings.py --copies). Output: data/timings/<voice>/<key>.json, one entry per unit
with its start, end and whether it passed, plus data/timings/<voice>/summary.json.

How a chapter is timed:
1. Words. The units' words and the heard words are normalized the same way (lowercase, numbers
   under 100 and Roman numerals in the chapter line spelled out).
2. Alignment. Exact matches anchor the alignment (difflib's longest matching blocks). Between
   anchors, a small dynamic program matches the rest one to one, one to two or two to one, with a
   word cost from letter similarity; a match is good at cost 0.45 or less, as in AmritBani. Heard
   words before the first unit and after the last are free: a reader's own prayer or verse.
3. Starts. A unit starts at its first good word. Unmatched words at its head pull the start back
   over at most that many heard words (plus one), never past the previous unit's last good word.
   The chapter line also takes the spoken book name before it ("Shri Sai Satcharitra"), if heard.
   A unit ends where the next one starts. The closing line, and anything after it, ends at its
   own last good word: what follows (an aarti) stays dark.
4. Check. A unit passes when at least half its words are good and the words heard inside its
   time match its own text at least as well as either neighbor's. A unit of one or two words
   passes only if all its words are good. Passed starts must rise; the longest rising run is kept.
5. Dark units keep a start and end, shared out by word count between their lit neighbors, so a
   tap can still play from near them. They don't light up.

The text's words are hashed into each file, so a timing file made for older text is easy to spot.

Usage: python3 -I scripts/time_readings.py voice [chapter ...] [--transcripts DIR] [--out DIR]
"""
import argparse
import bisect
import difflib
import hashlib
import json
import re
import sys
from functools import lru_cache
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
APP = REPO / "data/app/chapters"
TRANSCRIPTS = REPO / "data/raw/transcripts-copies"
TIMINGS = REPO / "data/timings"

GOOD = 0.45          # a matched word counts as good at this cost or lower (AmritBani's bar)
MIN_MATCHED = 0.5    # share of a unit's words that must be good (spec 4.3, AmritBani's rule)
SKIP_TEXT = 0.9      # cost of a text word nobody was heard saying
SKIP_HEARD = 0.7     # cost of a heard word that is in no unit
BOOK_NAME = ("shri", "sri", "shree", "sree", "sai", "satcharitra", "sacharitra", "satcharita", "charitra")

_WORD = re.compile(r"[A-Za-z0-9]+(?:'[A-Za-z]+)?")
_ONES = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()
_TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split()
_ORDINALS = {"1st": "first", "2nd": "second", "3rd": "third", "4th": "fourth", "5th": "fifth", "6th": "sixth",
             "7th": "seventh", "8th": "eighth", "9th": "ninth", "10th": "tenth", "11th": "eleventh", "12th": "twelfth"}
_ROMAN = {"I": 1, "V": 5, "X": 10, "L": 50, "C": 100}


def number_words(n):
    if n < 20:
        return [_ONES[n]]
    if n < 100:
        return [_TENS[n // 10]] + ([_ONES[n % 10]] if n % 10 else [])
    return [str(n)]


def roman(s):
    """The value of a Roman numeral, or None."""
    if not re.fullmatch(r"[IVXLC]+", s):
        return None
    total = 0
    for a, b in zip(s, s[1:] + " "):
        v = _ROMAN[a]
        total += -v if b != " " and _ROMAN[b] > v else v
    return total


def words(text, romans=False):
    """Normalized words: lowercase, apostrophes kept inside words, numbers under 100 spelled out,
    ordinals as words, and (for the chapter line) Roman numerals as numbers."""
    out = []
    for w in _WORD.findall(text.replace("’", "'").replace("‘", "'")):
        r = roman(w) if romans and w.isupper() else None
        if r:
            out.extend(number_words(r))
            continue
        w = _ORDINALS.get(w.lower(), w.lower())
        out.extend(number_words(int(w)) if w.isdigit() and int(w) < 100 else [w])
    return out


def unit_words(unit):
    return words(unit["text"], romans=unit["kind"] == "title")


def read_heard(path):
    """The heard words as (word, start, end), in time order."""
    text = Path(path).read_text(encoding="utf-8")
    got = []
    for w, s, e in re.findall(r"(\S+)@(\d+(?:\.\d+)?)-(\d+(?:\.\d+)?)", text):
        for k in words(w):
            got.append((k, float(s), float(e)))
    got.sort(key=lambda g: g[1])
    return got


def fold(w):
    """Spelling folded toward sound, so "boutishre" can match "bow to shri" and "say" "sai"."""
    for a, b in (("sh", "s"), ("ph", "f"), ("ck", "k"), ("c", "k"), ("q", "k"), ("z", "s"), ("w", "u"),
                 ("y", "i"), ("ee", "i"), ("oo", "u"), ("'", "")):
        w = w.replace(a, b)
    w = re.sub(r"(?<=[^aeiou])h", "", w)
    return re.sub(r"(.)\1+", r"\1", w)


@lru_cache(maxsize=None)
def cost(a, b):
    """0 for the same word, rising to 1 as the letters (folded toward sound) differ."""
    if a == b:
        return 0.0
    fa, fb = fold(a), fold(b)
    if fa == fb:
        return 0.05
    return 1.0 - difflib.SequenceMatcher(None, fa, fb).ratio()


def _gap(exp, got, i0, i1, j0, j1, match):
    """Fuzzy alignment of exp[i0:i1] with got[j0:j1], between two exact anchors."""
    n, m = i1 - i0, j1 - j0
    if n == 0 or m == 0:
        return
    if n * m > 400_000:          # too big to fill: leave it unmatched rather than stall
        return
    INF = float("inf")
    D = [[INF] * (m + 1) for _ in range(n + 1)]
    how = [[None] * (m + 1) for _ in range(n + 1)]
    D[0][0] = 0.0
    for i in range(n + 1):
        for j in range(m + 1):
            d = D[i][j]
            if d == INF:
                continue
            if i < n and j < m:
                c = d + cost(exp[i0 + i], got[j0 + j])
                if c < D[i + 1][j + 1]:
                    D[i + 1][j + 1], how[i + 1][j + 1] = c, (1, 1)
            if i < n and j + 1 < m:
                c = d + cost(exp[i0 + i], got[j0 + j] + got[j0 + j + 1]) + 0.1
                if c < D[i + 1][j + 2]:
                    D[i + 1][j + 2], how[i + 1][j + 2] = c, (1, 2)
            if i + 1 < n and j < m:
                c = d + cost(exp[i0 + i] + exp[i0 + i + 1], got[j0 + j]) + 0.1
                if c < D[i + 2][j + 1]:
                    D[i + 2][j + 1], how[i + 2][j + 1] = c, (2, 1)
            if i < n and j + 2 < m:
                c = d + cost(exp[i0 + i], got[j0 + j] + got[j0 + j + 1] + got[j0 + j + 2]) + 0.2
                if c < D[i + 1][j + 3]:
                    D[i + 1][j + 3], how[i + 1][j + 3] = c, (1, 3)
            if i + 2 < n and j < m:
                c = d + cost(exp[i0 + i] + exp[i0 + i + 1] + exp[i0 + i + 2], got[j0 + j]) + 0.2
                if c < D[i + 3][j + 1]:
                    D[i + 3][j + 1], how[i + 3][j + 1] = c, (3, 1)
            if i < n and d + SKIP_TEXT < D[i + 1][j]:
                D[i + 1][j], how[i + 1][j] = d + SKIP_TEXT, (1, 0)
            if j < m and d + SKIP_HEARD < D[i][j + 1]:
                D[i][j + 1], how[i][j + 1] = d + SKIP_HEARD, (0, 1)
    i, j = n, m
    while i or j:
        di, dj = how[i][j]
        if di and dj:
            a = "".join(exp[i0 + k] for k in range(i - di, i))
            b = "".join(got[j0 + k] for k in range(j - dj, j))
            c = cost(a, b)
            for k in range(i - di, i):
                match[i0 + k] = (j0 + j - dj, j0 + j - 1, c)
        i, j = i - di, j - dj


def align(exp, got):
    """Match text words to heard words. exp and got are lists of normalized words.
    Returns {text index: (first heard index, last heard index, cost)}."""
    match = {}
    blocks = difflib.SequenceMatcher(None, exp, got, autojunk=False).get_matching_blocks()
    # A lone common word far from its neighbors can anchor wrongly; keep blocks of two or more,
    # or one rare word (four letters or longer).
    anchors = [b for b in blocks if b.size >= 2 or (b.size == 1 and len(exp[b.a]) >= 4)]
    ia = ja = 0
    for b in anchors:
        if b.size == 0:
            continue
        if b.a < ia or b.b < ja:
            continue
        # Between anchors: the text before the first one and the heard words after the last one are
        # free on the heard side only (a reader's own opening or closing words).
        _gap(exp, got, ia, b.a, ja, b.b, match)
        for k in range(b.size):
            match[b.a + k] = (b.b + k, b.b + k, 0.0)
        ia, ja = b.a + b.size, b.b + b.size
    _gap(exp, got, ia, len(exp), ja, min(len(got), ja + 3 * (len(exp) - ia) + 10), match)
    return match


def _similar(a, b):
    if not a or not b:
        return 0.0
    return difflib.SequenceMatcher(None, a, b, autojunk=False).ratio()


def longest_rising(values):
    """Indexes of the longest strictly rising subsequence of (index, value) pairs."""
    tails, prev, idx = [], {}, []
    for k, (i, v) in enumerate(values):
        pos = bisect.bisect_left(tails, v)
        if pos == len(tails):
            tails.append(v)
            idx.append(k)
        else:
            tails[pos] = v
            idx[pos] = k
        prev[k] = idx[pos - 1] if pos else None
    out, k = [], idx[-1] if idx else None
    while k is not None:
        out.append(values[k][0])
        k = prev[k]
    return set(out)


def time_units(units, got):
    """Time one chapter's units against its heard words. Returns one entry per unit."""
    toks = [unit_words(u) for u in units]
    exp, owner = [], []
    for ui, t in enumerate(toks):
        exp += t
        owner += [ui] * len(t)
    heard = [g[0] for g in got]
    match = align(exp, heard) if exp and heard else {}

    n = len(units)
    good = [[] for _ in range(n)]          # per unit: heard indexes of its good words, in text order
    first_k = [None] * n                   # text position (within the unit) of the first good word
    pos = 0
    for ui, t in enumerate(toks):
        for k in range(len(t)):
            m = match.get(pos + k)
            if m and m[2] <= GOOD:
                if first_k[ui] is None:
                    first_k[ui] = k
                good[ui].append(m)
        pos += len(t)

    starts, ends = [None] * n, [None] * n
    last_good_end = [max((g[1] for g in good[ui]), default=None) for ui in range(n)]
    prev_last = -1
    for ui in range(n):
        if not good[ui]:
            continue
        j = good[ui][0][0]
        lead = first_k[ui]
        if lead:                            # unmatched words at the unit's head pull the start back
            j = max(prev_last + 1, j - (lead + 1))
        if units[ui]["kind"] == "title":    # the spoken book name before "Chapter"
            k = j - 1
            while k >= 0 and k > prev_last and j - k <= 5 and min(cost(heard[k], b) for b in BOOK_NAME) <= 0.4 \
                    and got[j][1] - got[k][1] < 4.0:
                k -= 1
            j = k + 1
        starts[ui] = got[j][1]
        prev_last = last_good_end[ui]

    # The check.
    passed = [False] * n
    for ui in range(n):
        if starts[ui] is None:
            continue
        share = len(good[ui]) / len(toks[ui]) if toks[ui] else 0.0
        if len(toks[ui]) <= 2:
            passed[ui] = share == 1.0
            continue
        if share < MIN_MATCHED:
            continue
        lo = good[ui][0][0]
        hi = last_good_end[ui]
        inside = heard[lo:hi + 1]
        own = _similar(toks[ui], inside)
        before = _similar(toks[ui - 1], inside) if ui > 0 else 0.0
        after = _similar(toks[ui + 1], inside) if ui + 1 < n else 0.0
        passed[ui] = own >= before and own >= after

    # Passed starts must rise.
    keep = longest_rising([(ui, starts[ui]) for ui in range(n) if passed[ui]])
    passed = [p and ui in keep for ui, p in enumerate(passed)]

    # Ends: the next lit start; the closing line (and anything after it) ends at its last good word.
    closing = next((ui for ui, u in enumerate(units) if u["kind"] == "closing"), None)
    lit = [ui for ui in range(n) if passed[ui]]
    for a, ui in enumerate(lit):
        nxt = lit[a + 1] if a + 1 < len(lit) else None
        tail = closing is not None and ui >= closing
        if nxt is not None and not tail:
            ends[ui] = starts[nxt]
        else:
            ends[ui] = got[last_good_end[ui]][2] + 0.3 if last_good_end[ui] is not None else starts[ui] + 1.0

    # Dark units: share the gap between lit neighbors by word count.
    total_end = got[-1][2] if got else 0.0
    ui = 0
    while ui < n:
        if passed[ui]:
            ui += 1
            continue
        a = ui
        while ui < n and not passed[ui]:
            ui += 1
        lo = ends[a - 1] if a > 0 and ends[a - 1] is not None else (starts[a] or 0.0)
        hi = starts[ui] if ui < n else max(lo, total_end)
        if hi < lo:
            hi = lo
        weights = [max(1, len(toks[k])) for k in range(a, ui)]
        span, t = hi - lo, lo
        for k, w in zip(range(a, ui), weights):
            d = span * w / sum(weights)
            starts[k], ends[k] = round(t, 2), round(t + d, 2)
            t += d
    return [{"id": u["id"], "start": round(starts[i], 2), "end": round(ends[i], 2), "passed": passed[i]}
            for i, u in enumerate(units)]


def text_hash(units):
    return hashlib.sha1("\n".join(u["id"] + "\t" + u["text"] for u in units).encode("utf-8")).hexdigest()[:16]


def time_chapter(voice, key, transcripts=TRANSCRIPTS, out=TIMINGS):
    chapter = json.loads((APP / f"{key}.json").read_text(encoding="utf-8"))
    units = chapter["units"]
    got = read_heard(transcripts / voice / f"{key}.txt")
    entries = time_units(units, got)
    lit = sum(e["passed"] for e in entries)
    doc = {"voice": voice, "chapter": key, "audio": f"{voice}/{key}.m4a", "text": text_hash(units),
           "units": len(entries), "passed": lit, "pass_rate": round(lit / len(entries), 4), "timings": entries}
    path = out / voice / f"{key}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return doc


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("voice")
    ap.add_argument("chapters", nargs="*")
    ap.add_argument("--transcripts", type=Path, default=TRANSCRIPTS)
    ap.add_argument("--out", type=Path, default=TIMINGS)
    args = ap.parse_args()
    index = json.loads((APP.parent / "index.json").read_text())["chapters"]
    keys = [c["key"] for c in index if not args.chapters or c["key"] in args.chapters]
    rows = []
    for key in keys:
        d = time_chapter(args.voice, key, args.transcripts, args.out)
        rows.append({"chapter": key, "units": d["units"], "passed": d["passed"], "pass_rate": d["pass_rate"], "text": d["text"]})
        print(f"{args.voice:9} {key:6} {d['passed']:4}/{d['units']:<4} {100 * d['pass_rate']:5.1f}%", flush=True)
    if not args.chapters:
        units = sum(r["units"] for r in rows)
        lit = sum(r["passed"] for r in rows)
        summary = {"voice": args.voice, "units": units, "passed": lit, "pass_rate": round(lit / units, 4),
                   "good_word_cost": GOOD, "min_matched_share": MIN_MATCHED, "chapters": rows}
        (args.out / args.voice / "summary.json").write_text(json.dumps(summary, indent=1) + "\n", encoding="utf-8")
        print(f"{args.voice}: {lit}/{units} units lit ({100 * lit / units:.1f}%)")


if __name__ == "__main__":
    main()
