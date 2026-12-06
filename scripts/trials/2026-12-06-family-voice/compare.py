"""Trial #694 (Dec 6, 2026): how well does a transcript time Avani Pandya's chapter XI, next to the committed timings?

Given a word-timed transcript of data/raw/copies/avani/11.m4a in transcribe.swift's text format (from the Mac
tool, or from the trial app on an iPhone), this times the chapter with the pipeline's own rules: time_readings.py
for each unit's start, end and check, then word_timings.py's word step. Both run through their own file functions
in a temporary folder; nothing in data/ is written. The result is compared with the committed
data/timings/avani/11.json, made from the Mac's transcript (data/raw/transcripts-copies/avani/11.txt).

It reports:
- the lit units on each side, and the units lit on only one side;
- for units lit on both, the absolute start difference: median, 90th percentile, share within 0.5 s and 1 s
  (and the median signed difference, this transcript minus the committed one);
- the share of lit sentences that got word times, on each side;
- where both sides have word times for a unit, the absolute word start difference (median, 90th percentile);
- the raw transcript agreement: the share of the Mac transcript's words found in order in this one.

Run on the Mac transcript itself, it should reproduce the committed timings exactly (the control).

Usage: python3 -I scripts/trials/2026-12-06-family-voice/compare.py TRANSCRIPT [--out RESULT.json]
"""
import argparse
import json
import shutil
import statistics
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "scripts"))
import time_readings as tr  # noqa: E402
import word_timings as wt  # noqa: E402

VOICE, KEY = "avani", "11"
COMMITTED = tr.TIMINGS / VOICE / f"{KEY}.json"
MAC_TRANSCRIPT = tr.TRANSCRIPTS / VOICE / f"{KEY}.txt"


def time_transcript(transcript):
    """The chapter's timing document made from this transcript: time_readings.time_chapter, then
    word_timings.time_chapter, pointed at a temporary folder."""
    saved = wt.TIMINGS, wt.TRANSCRIPTS
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        heard = tmp / "transcripts" / VOICE / f"{KEY}.txt"
        heard.parent.mkdir(parents=True)
        shutil.copyfile(transcript, heard)
        tr.time_chapter(VOICE, KEY, transcripts=tmp / "transcripts", out=tmp / "timings")
        wt.TIMINGS, wt.TRANSCRIPTS = tmp / "timings", tmp / "transcripts"
        try:
            _, doc = wt.time_chapter(VOICE, KEY, wt.new_stats())
        finally:
            wt.TIMINGS, wt.TRANSCRIPTS = saved
    return doc


def quantile(xs, q):
    """Linear interpolation between the closest ranks."""
    xs = sorted(xs)
    if not xs:
        return None
    pos = q * (len(xs) - 1)
    lo = int(pos)
    hi = min(lo + 1, len(xs) - 1)
    return xs[lo] + (xs[hi] - xs[lo]) * (pos - lo)


def r(x, n=3):
    return None if x is None else round(x, n)


def word_share(doc, kinds):
    """Lit sentences and notes (the kinds word_timings.py times) with word times, of all lit ones."""
    lit = [e for e in doc["timings"] if e["passed"] and kinds[e["id"]] in wt.KINDS]
    timed = sum("words" in e for e in lit)
    return {"with_word_times": timed, "lit_sentences": len(lit), "share": r(timed / len(lit) if lit else None, 4)}


def in_order(a, b):
    """How many of a's words are found in order in b: the longest common subsequence."""
    prev = [0] * (len(b) + 1)
    for x in a:
        cur = [0]
        for j, y in enumerate(b):
            cur.append(prev[j] + 1 if x == y else max(prev[j + 1], cur[j]))
        prev = cur
    return prev[-1]


def compare(transcript):
    units = json.loads((tr.APP / f"{KEY}.json").read_text(encoding="utf-8"))["units"]
    kinds = {u["id"]: u["kind"] for u in units}
    ref = json.loads(COMMITTED.read_text(encoding="utf-8"))
    if ref["text"] != tr.text_hash(units):
        raise SystemExit(f"{COMMITTED} was made for other text than data/app/chapters/{KEY}.json; rebuild first")
    doc = time_transcript(transcript)
    here = {e["id"]: e for e in doc["timings"]}
    there = {e["id"]: e for e in ref["timings"]}
    ids = [u["id"] for u in units]

    both = [i for i in ids if here[i]["passed"] and there[i]["passed"]]
    diffs = [here[i]["start"] - there[i]["start"] for i in both]
    gaps = [abs(d) for d in diffs]
    word_gaps, word_units = [], 0
    for i in both:
        a, b = here[i].get("words"), there[i].get("words")
        if a and b and len(a) == len(b):
            word_units += 1
            word_gaps += [abs(x - y) for x, y in zip(a, b)]

    mac = [g[0] for g in tr.read_heard(MAC_TRANSCRIPT)]
    this = [g[0] for g in tr.read_heard(transcript)]
    found = in_order(mac, this)

    return {
        "transcript": str(Path(transcript).resolve().relative_to(REPO)) if Path(transcript).resolve().is_relative_to(REPO)
        else Path(transcript).name,
        "committed": str(COMMITTED.relative_to(REPO)),
        "units": len(ids),
        "identical_to_committed": doc["timings"] == ref["timings"],
        "lit": {"this": sum(here[i]["passed"] for i in ids), "committed": sum(there[i]["passed"] for i in ids)},
        "lit_only_here": [i for i in ids if here[i]["passed"] and not there[i]["passed"]],
        "lit_only_committed": [i for i in ids if there[i]["passed"] and not here[i]["passed"]],
        "start_difference_s": {
            "units_lit_on_both": len(both),
            "median": r(statistics.median(gaps) if gaps else None),
            "p90": r(quantile(gaps, 0.9)),
            "within_0_5": r(sum(g <= 0.5 for g in gaps) / len(gaps) if gaps else None, 4),
            "within_1": r(sum(g <= 1.0 for g in gaps) / len(gaps) if gaps else None, 4),
            "median_signed": r(statistics.median(diffs) if diffs else None),
            "max": r(max(gaps) if gaps else None),
        },
        "word_times": {"this": word_share(doc, kinds), "committed": word_share(ref, kinds)},
        "word_start_difference_s": {
            "units_with_word_times_on_both": word_units,
            "words": len(word_gaps),
            "median": r(statistics.median(word_gaps) if word_gaps else None),
            "p90": r(quantile(word_gaps, 0.9)),
        },
        "transcript_agreement": {
            "mac_words": len(mac),
            "words": len(this),
            "mac_words_found_in_order": found,
            "share": r(found / len(mac) if mac else None, 4),
        },
    }


def show(res):
    s, w, t = res["start_difference_s"], res["word_times"], res["transcript_agreement"]
    ws = res["word_start_difference_s"]
    print(f"transcript: {res['transcript']}")
    print(f"identical to the committed timings: {res['identical_to_committed']}")
    print(f"lit units: {res['lit']['this']} here, {res['lit']['committed']} committed, of {res['units']}")
    print(f"lit only here: {res['lit_only_here'] or 'none'}; lit only in the committed: {res['lit_only_committed'] or 'none'}")
    if s["units_lit_on_both"]:
        print(f"start difference over {s['units_lit_on_both']} units lit on both: median {s['median']} s, "
              f"90th percentile {s['p90']} s, max {s['max']} s; within 0.5 s {100 * s['within_0_5']:.1f}%, "
              f"within 1 s {100 * s['within_1']:.1f}%; median signed {s['median_signed']} s")
    for side in ("this", "committed"):
        x = w[side]
        share = "n/a" if x["share"] is None else f"{100 * x['share']:.1f}%"
        print(f"word times ({side}): {x['with_word_times']} of {x['lit_sentences']} lit sentences ({share})")
    if ws["words"]:
        print(f"word start difference over {ws['words']} words in {ws['units_with_word_times_on_both']} units: "
              f"median {ws['median']} s, 90th percentile {ws['p90']} s")
    print(f"transcript agreement: {t['mac_words_found_in_order']} of the Mac's {t['mac_words']} words found in order "
          f"({100 * t['share']:.1f}%); this transcript has {t['words']} words")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("transcript", type=Path)
    ap.add_argument("--out", type=Path, help="write the numbers here as JSON")
    args = ap.parse_args()
    res = compare(args.transcript)
    show(res)
    if args.out:
        args.out.write_text(json.dumps(res, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
