"""Word timings (#716, from AmritBani #673): when each word of a lit sentence starts, so the reader can light
the word being read inside the lit sentence.

Input: each voice's unit timings (data/timings/<voice>/<key>.json, from time_readings.py), the app's text
(data/app/chapters/<key>.json) and the recognizer's word-timed transcript of each copy
(data/raw/transcripts-copies/<voice>/<key>.txt), the same one the unit timings were made from.

Output: the same timing files, in place. Each lit sentence or note gets the start of every word after its first:

    {"id": "11.42", "start": 120.4, "end": 126.2, "passed": true, "words": [120.9, 121.3, ...]}

Word 1 starts with the unit. An entry without "words" lights as a whole sentence, as before. No other field of
any entry changes (checked on every run). Only sentences and notes get word times: the reader draws those as
flowing text, word by word. Titles, summaries, headings and closing lines light whole.

What a word is: a whitespace-separated piece of the unit's text with a letter or a digit in it, exactly as
the app splits it (ReaderLogic.wordRanges). A piece with neither ("-", "--", "&") isn't a word and never lights
on its own.

How a unit's words are timed:
- The heard words whose middle falls inside the entry, a quarter second either side, are aligned to the unit's
  words with time_readings.py's own normalizing and alignment (words, align, cost), so words match the way the
  unit timings did. A display word can hold several normalized words ("court-yard"); its start is where its
  first one was heard.
- A word's first normalized word counts as heard when it matched at time_readings.GOOD or better, on a heard
  word after every heard word an earlier word already used (two words matched to one heard word: the second
  is unheard), inside the entry and at least MIN_GAP after the word before it. Several words heard at one
  instant count once.
- The rest are placed between their neighbors by length in letters.
- A unit gets word times when at least half of words 2 to n were placed from hearing (word 1 always starts
  with the unit, so it doesn't count). Else it lights whole.
- Every word stays lit at least MIN_WORD seconds, so the app's clock shows it: where words crowd, the later
  ones move later, and where the last ones would run past the unit's end, they move earlier. A unit too
  short to give each word that long lights whole.
- Readers skip the glosses in brackets ("(Sagun)"); those words are unheard and placed by length. The report
  counts how often that happens.

Writes, committed: the timing files (each through a temporary file, so a stopped run never leaves half a
file; every transcript is checked for before anything is written; running it again gives the same files),
and data/timings/words.json, the counts per voice. Every timing file gets word times, but the counts cover only
the recordings the app plays (the audio catalog's readings), so they match the validator's: Sai Anand's
chapters 6, 8 and 20 are left out and play in Avani's voice (#716 and #717 review, nit 3, as AmritBani's word
highlight review, nit 8).

Order after a text change: time_readings.py (which writes entries without words), then this, then
build_app_data.py, which copies the files into the app.

Usage:
    python3 -I scripts/word_timings.py                  # every voice
    python3 -I scripts/word_timings.py avani nergish    # some voices
    python3 -I scripts/word_timings.py --check          # report only, write nothing
"""
import bisect
import json
import os
import re
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import time_readings as tr  # noqa: E402

REPO = tr.REPO
APP = tr.APP
TRANSCRIPTS = tr.TRANSCRIPTS
TIMINGS = tr.TIMINGS
REPORT = TIMINGS / "words.json"
CATALOG = REPO / "data/audio/catalog.json"
VOICES = ("saianand", "avani", "nergish", "deodhar", "omsai", "surekha")
KINDS = ("sentence", "note")   # drawn as flowing text, word by word

PAD = 0.25          # seconds either side of an entry whose heard words are aligned to it
MIN_SHARE = 0.5     # a unit gets word times when at least this share of words 2 to n were placed from hearing
MIN_GAP = 0.05      # a heard start counts only this long or more after the word before it
MIN_WORD = 0.15     # each word stays lit at least this long; the app's clock ticks every 0.1 s


def display_words(text):
    """The unit's words as the app splits them: whitespace-separated pieces with a letter or a digit."""
    return [w for w in text.split() if any(c.isalnum() for c in w)]


def in_brackets(text):
    """For each display word, whether it sits inside round or square brackets (a gloss readers often skip)."""
    out, depth = [], 0
    for w in text.split():
        opened = depth > 0 or w.startswith(("(", "["))
        depth += w.count("(") + w.count("[") - w.count(")") - w.count("]")
        depth = max(depth, 0)
        if any(c.isalnum() for c in w):
            out.append(opened)
    return out


def letters(w):
    return max(1, sum(1 for c in w if c.isalpha()))


def heard_in(got, start, end, starts, pad=PAD):
    """The heard words whose middle falls inside the entry, a pad either side. starts: the heard words' start
    times, for a sorted lookup (a heard word lasts well under 10 seconds)."""
    lo = bisect.bisect_left(starts, start - pad - 10.0)
    hi = bisect.bisect_right(starts, end + pad)
    return [g for g in got[lo:hi] if start - pad <= (g[1] + g[2]) / 2 <= end + pad]


def match_words(words, heard):
    """Each display word's heard start, or None. A display word's start is its first normalized word's, when
    that matched at tr.GOOD or better on a heard word after every heard word an earlier word used."""
    norm = [tr.words(w) for w in words]
    exp, owner = [], []
    for k, ws in enumerate(norm):
        exp += ws
        owner += [k] * len(ws)
    starts = [None] * len(words)
    if not heard or not exp:
        return starts
    match = tr.align(exp, [g[0] for g in heard])
    used = -1           # the last heard word any earlier word matched
    first_of = {}
    for i, k in enumerate(owner):
        first_of.setdefault(k, i)
    for i in range(len(exp)):
        m = match.get(i)
        if m is None:
            continue
        gs, ge, c = m
        k = owner[i]
        if i == first_of[k] and c <= tr.GOOD and gs > used:
            starts[k] = heard[gs][1]
        if c <= tr.GOOD:
            used = max(used, ge)
    return starts


def place_words(words, heard_starts, start, end):
    """Every word's start, and how many of words 2 to n were placed from hearing: word 1 at the unit's start,
    a heard word where it was heard when that's in order and inside the entry, the rest between their
    neighbors by length in letters."""
    n = len(words)
    known = [None] * n
    known[0] = start
    prev = start
    heard = 0
    for k in range(1, n):
        s = heard_starts[k]
        if s is not None and prev + MIN_GAP <= s <= end - MIN_GAP:
            known[k] = s
            prev = s
            heard += 1
    weight = [letters(w) for w in words]
    out = list(known)
    k = 0
    while k < n:
        if out[k] is not None:
            k += 1
            continue
        a, b = k - 1, k
        while b < n and out[b] is None:
            b += 1
        lo = out[a]
        hi = out[b] if b < n else end
        total = sum(weight[a:b])
        for j in range(k, b):
            out[j] = lo + (hi - lo) * sum(weight[a:j]) / total
        k = b
    return out, heard, [k for k in range(1, n) if known[k] is not None]


def spread(starts, end, gap=MIN_WORD):
    """Keeps every word lit at least `gap` seconds, word 1 staying at the unit's start: later words move later
    where words crowd, then earlier where the last ones would run past the end. None when the unit is too
    short to give each word that long."""
    n = len(starts)
    if end - starts[0] < n * gap:
        return None
    out = list(starts)
    for k in range(1, n):
        out[k] = max(out[k], out[k - 1] + gap)
    limit = end - gap
    for k in range(n - 1, 0, -1):
        out[k] = min(out[k], limit)
        limit = out[k] - gap
    return out


def time_entry(words, start, end, got, starts_index):
    """The word starts for one lit unit (word 1 included), or None with the reason it lights whole. Also the
    indexes of the words placed from hearing."""
    heard_starts = match_words(words, heard_in(got, start, end, starts_index))
    placed, heard, from_hearing = place_words(words, heard_starts, start, end)
    if heard < MIN_SHARE * (len(words) - 1):
        return None, "too_few", from_hearing
    out = spread(placed, end)
    if out is None:
        return None, "too_short", from_hearing
    return out, None, from_hearing


def new_stats():
    return {"lit": 0, "lit_drawn": 0, "timed": 0, "too_few": 0, "too_short": 0, "one_word": 0,
            "words": 0, "words_heard": 0, "bracket_words": 0, "bracket_words_heard": 0}


def time_chapter(voice, key, stats):
    """The chapter's timing document with word times on its lit sentences and notes. Checks that no existing
    field changed."""
    path = TIMINGS / voice / f"{key}.json"
    doc = json.loads(path.read_text(encoding="utf-8"))
    units = {u["id"]: u for u in json.loads((APP / f"{key}.json").read_text(encoding="utf-8"))["units"]}
    got = tr.read_heard(TRANSCRIPTS / voice / f"{key}.txt")
    index = [g[1] for g in got]
    before = [{k: v for k, v in e.items() if k != "words"} for e in doc["timings"]]
    entries = []
    for e in doc["timings"]:
        e = {k: v for k, v in e.items() if k != "words"}
        unit = units[e["id"]]
        if e["passed"]:
            stats["lit"] += 1
        if not e["passed"] or unit["kind"] not in KINDS:
            entries.append(e)
            continue
        stats["lit_drawn"] += 1
        words = display_words(unit["text"])
        if len(words) < 2:
            stats["one_word"] += 1
            entries.append(e)
            continue
        starts, why, from_hearing = time_entry(words, e["start"], e["end"], got, index)
        stats["words"] += len(words) - 1
        stats["words_heard"] += len(from_hearing)
        brackets = in_brackets(unit["text"])
        heard_set = set(from_hearing)
        for k in range(1, len(words)):
            if brackets[k]:
                stats["bracket_words"] += 1
                stats["bracket_words_heard"] += k in heard_set
        if starts is None:
            stats[why] += 1
            entries.append(e)
            continue
        stats["timed"] += 1
        e["words"] = [round(s, 2) for s in starts[1:]]     # MIN_WORD leaves room for rounding
        entries.append(e)
    after = [{k: v for k, v in e.items() if k != "words"} for e in entries]
    if json.dumps(before) != json.dumps(after):
        raise SystemExit(f"{voice} {key}: an existing field would change; stopping")
    doc["timings"] = entries
    return path, doc


def dumps(doc):
    """time_readings.py's layout (indent 1), with each "words" list on one line, so a timing file's diff shows
    one added line per lit sentence."""
    lists = {}
    entries = []
    for i, e in enumerate(doc["timings"]):
        if "words" in e:
            mark = f"@@words{i}@@"
            lists[mark] = json.dumps(e["words"], separators=(", ", ": "))
            e = {**e, "words": mark}
        entries.append(e)
    text = json.dumps({**doc, "timings": entries}, ensure_ascii=False, indent=1)
    for mark, value in lists.items():
        text = text.replace(f'"{mark}"', value, 1)
    return text + "\n"


def write(path, doc):
    """Through a temporary file in the same folder, so a stopped run never leaves half a file."""
    text = dumps(doc)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".words-", suffix=".json")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def summary(s):
    return {"lit_units": s["lit"], "lit_sentences_and_notes": s["lit_drawn"], "with_word_times": s["timed"],
            "share": round(s["timed"] / max(1, s["lit_drawn"]), 4),
            "too_few_words_heard": s["too_few"], "too_short_for_its_words": s["too_short"], "one_word": s["one_word"],
            "words_2_to_n": s["words"], "placed_from_hearing": s["words_heard"],
            "bracket_words": s["bracket_words"], "bracket_words_heard": s["bracket_words_heard"]}


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    check = "--check" in sys.argv[1:]
    voices = args or list(VOICES)
    keys = [c["key"] for c in json.loads((APP.parent / "index.json").read_text())["chapters"]]
    jobs = [(v, k) for v in voices for k in keys if (TIMINGS / v / f"{k}.json").exists()]
    missing = [f"{v}/{k}" for v, k in jobs if not (TRANSCRIPTS / v / f"{k}.txt").exists()]
    if missing:
        raise SystemExit("missing transcripts: " + ", ".join(missing))
    shipped = {v["id"]: set(v["readings"]) for v in json.loads(CATALOG.read_text())["voices"]}
    report = json.loads(REPORT.read_text()) if REPORT.exists() else {}
    report.setdefault("voices", {})
    for v in voices:
        stats = new_stats()
        # A recording the app doesn't play is timed too, but left out of the counts.
        docs = [time_chapter(v, k, stats if k in shipped.get(v, ()) else new_stats()) for vv, k in jobs if vv == v]
        if not check:
            for path, doc in docs:
                write(path, doc)
        s = summary(stats)
        report["voices"][v] = s
        print(f"{v:9} {s['with_word_times']:5}/{s['lit_sentences_and_notes']:<5} lit sentences with word times "
              f"({100 * s['share']:.1f}%); too few heard {s['too_few_words_heard']}, too short "
              f"{s['too_short_for_its_words']}; bracket words heard {s['bracket_words_heard']}/{s['bracket_words']}",
              flush=True)
    report["rules"] = {"pad": PAD, "min_share": MIN_SHARE, "min_gap": MIN_GAP, "min_word": MIN_WORD,
                       "good_word_cost": tr.GOOD, "kinds": list(KINDS)}
    tot = {k: sum(r[k] for r in report["voices"].values()) for k in ("lit_sentences_and_notes", "with_word_times")}
    report["total"] = {**tot, "share": round(tot["with_word_times"] / max(1, tot["lit_sentences_and_notes"]), 4)}
    if not check:
        REPORT.write_text(json.dumps(report, indent=1) + "\n", encoding="utf-8")
    print(f"all: {tot['with_word_times']}/{tot['lit_sentences_and_notes']} ({100 * report['total']['share']:.1f}%)")


if __name__ == "__main__":
    main()
