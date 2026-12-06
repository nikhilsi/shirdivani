"""Check the app's text files (spec 4.1). Run after build_app_data.py.

Checks:
- all 48 readings are present, in book order, and match a fresh build from the pages;
- every chapter opens with its title unit and has exactly one closing line;
- every unit has a known kind and non-empty text, and IDs are unique and numbered in order;
- every correction in data/text/corrections.json is applied exactly once;
- every reading has a title;
- every reading a voice lists has timings made against today's text, one per unit in order;
- word times (#716): only on lit sentences and notes, one start for each word after the first (the app's own
  split, word_timings.display_words), rising, inside the unit, each word lit at least 0.1 s, the last
  included; and a reading with lit sentences but no word times at all fails (run word_timings.py);
- the default and backup voices exist, no chapter is both left out and a reading, and every chapter plays in
  the default or the backup voice.

The ID freeze check is switched off until the first TestFlight (spec 4.1). Then the released
ID list is saved to data/text/released-ids.json and FREEZE_IDS is set to True. From then on, an
ID may not vanish or change its text unless the change is listed there.

Usage: python3 -I scripts/validate_app_data.py
"""
import json
import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_app_data  # noqa: E402
import textlib  # noqa: E402
import word_timings  # noqa: E402

FREEZE_IDS = False
RELEASED_IDS = textlib.REPO / "data/text/released-ids.json"


def check_frozen_ids(chapters, problems):
    """Every released ID must still exist with the same text, unless its change is listed."""
    released = textlib.load_json(RELEASED_IDS)
    allowed = set(released.get("changed", []))
    now = {u["id"]: u["text"] for ch in chapters for u in ch["units"]}
    for uid, text in released["ids"].items():
        if uid in allowed:
            continue
        if uid not in now:
            problems.append(f"released ID {uid} is gone")
        elif now[uid] != text:
            problems.append(f"released ID {uid} changed its text")


def check_audio(chapters, problems):
    """Every reading a voice lists has timings in data/app made against today's text (step 5). The default and
    backup voices exist, a left-out chapter is never also a reading, and every chapter plays in the default or
    the backup voice (spec 3.3)."""
    voices_path = textlib.APP_DIR / "voices.json"
    if not voices_path.exists():
        return
    hashes = {ch["key"]: build_app_data.text_hash(ch["units"]) for ch in chapters}
    catalog = textlib.load_json(voices_path)
    by_id = {v["id"]: v for v in catalog["voices"]}
    for role in ("default_voice", "backup_voice"):
        if catalog.get(role) and catalog[role] not in by_id:
            problems.append(f"the {role.replace('_', ' ')} {catalog[role]} isn't in the catalog")
    for voice in catalog["voices"]:
        both = set(voice["readings"]) & set(voice.get("left_out") or {})
        if both:
            problems.append(f"{voice['id']}: left out and also a reading: {', '.join(sorted(both))}")
    order = [by_id[v] for v in (catalog.get("default_voice"), catalog.get("backup_voice")) if v in by_id]
    for key in hashes:
        if order and not any(key in v["readings"] for v in order):
            problems.append(f"{key} plays in neither the default nor the backup voice")
    for voice in catalog["voices"]:
        for key in voice["readings"]:
            if key not in hashes:
                problems.append(f"{voice['id']}: {key} isn't a reading")
            elif not (textlib.APP_DIR / "timings" / voice["id"] / f"{key}.json").exists():
                problems.append(f"{voice['id']}: no timings for {key} against today's text; run time_readings.py")
            src = build_app_data.TIMINGS / voice["id"] / f"{key}.json"
            if src.exists():
                ids = [e["id"] for e in textlib.load_json(src)["timings"]]
                units = [u["id"] for ch in chapters if ch["key"] == key for u in ch["units"]]
                if ids != units:
                    problems.append(f"{voice['id']}: {key} timings don't list the chapter's units in order")


MIN_LIT = 0.1   # the app's clock ticks every 0.1 s; a word lit for less may never show


def check_words(chapters, problems):
    """The word times in the app's timing files (#716). Returns (entries with word times, lit sentences)."""
    voices_path = textlib.APP_DIR / "voices.json"
    if not voices_path.exists():
        return 0, 0
    units = {u["id"]: u for ch in chapters for u in ch["units"]}
    timed = lit = 0
    for voice in textlib.load_json(voices_path)["voices"]:
        for key in voice["readings"]:
            path = textlib.APP_DIR / "timings" / voice["id"] / f"{key}.json"
            if not path.exists():
                continue
            entries = textlib.load_json(path)["entries"]
            here = 0
            for e in entries:
                u = units.get(e["id"])
                drawn = u is not None and e["passed"] and u["kind"] in word_timings.KINDS
                lit += drawn
                if "words" not in e:
                    continue
                here += 1
                where = f"{voice['id']}: {e['id']}"
                if not drawn:
                    problems.append(f"{where}: word times on a unit that isn't a lit sentence or note")
                    continue
                n = len(word_timings.display_words(u["text"]))
                ws = e["words"]
                if len(ws) != n - 1:
                    problems.append(f"{where}: {len(ws)} word starts for {n} words")
                    continue
                starts = [e["start"]] + ws
                gaps = [b - a for a, b in zip(starts, starts[1:])] + [e["end"] - starts[-1]]
                if min(gaps) < MIN_LIT - 1e-9:
                    problems.append(f"{where}: a word lit {min(gaps):.2f} s (under {MIN_LIT} s) or out of order")
            timed += here
            if here == 0 and any(e["passed"] and units.get(e["id"], {}).get("kind") in word_timings.KINDS for e in entries):
                problems.append(f"{voice['id']}: {key} has lit sentences and no word times; run word_timings.py")
    return timed, lit


def main():
    problems = []
    fresh, applied = build_app_data.build()
    keys = [k for k, _ in textlib.readings()]
    titles = textlib.load_json(textlib.TITLES)["titles"]
    corrections = textlib.load_json(textlib.CORRECTIONS)["corrections"]

    index_path = textlib.APP_DIR / "index.json"
    if not index_path.exists():
        raise SystemExit("data/app/index.json is missing: run scripts/build_app_data.py first")
    index = textlib.load_json(index_path)["chapters"]
    if [c["key"] for c in index] != keys:
        problems.append("index.json doesn't list the 48 readings in book order")

    seen_ids = set()
    kinds = Counter()
    for ch in fresh:
        path = textlib.APP_DIR / "chapters" / f"{ch['key']}.json"
        if not path.exists():
            problems.append(f"{ch['key']}: chapter file missing")
            continue
        if textlib.load_json(path) != ch:
            problems.append(f"{ch['key']}: chapter file is out of date; run build_app_data.py")
        units = ch["units"]
        if not units or units[0]["kind"] != "title":
            problems.append(f"{ch['key']}: doesn't open with its title")
        closings = [u for u in units if u["kind"] == "closing"]
        if len(closings) != 1:
            problems.append(f"{ch['key']}: {len(closings)} closing lines")
        for n, u in enumerate(units, start=1):
            kinds[u["kind"]] += 1
            if u["kind"] not in textlib.KINDS:
                problems.append(f"{u['id']}: unknown kind {u['kind']}")
            if not u["text"].strip():
                problems.append(f"{u['id']}: empty")
            if u["id"] != f"{ch['key']}.{n}":
                problems.append(f"{u['id']}: expected {ch['key']}.{n}")
            if u["id"] in seen_ids:
                problems.append(f"{u['id']}: duplicate ID")
            seen_ids.add(u["id"])
            if re.search(r"\s{2,}", u["text"]):
                problems.append(f"{u['id']}: double space")
        if ch["key"] not in titles or not titles[ch["key"]].strip():
            problems.append(f"{ch['key']}: no title in titles.json")

    counts = Counter(applied)
    for i in range(len(corrections)):
        if counts[i] != 1:
            problems.append(f"correction {i} applied {counts[i]} times: {corrections[i]['page']!r}")

    if FREEZE_IDS:
        check_frozen_ids(fresh, problems)
    check_audio(fresh, problems)
    timed, lit = check_words(fresh, problems)

    sentences = kinds["sentence"] + kinds["note"]
    words = sum(len(u["text"].split()) for ch in fresh for u in ch["units"])
    by_reason = Counter(c["reason"] for c in corrections)
    print(f"{len(fresh)} readings, {len(seen_ids)} units: " + ", ".join(f"{k} {kinds[k]}" for k in textlib.KINDS))
    print(f"{sentences} sentences (notes included), {words} words")
    print(f"{len(corrections)} corrections: " + ", ".join(f"{n} {r}" for r, n in by_reason.most_common()))
    if lit:
        print(f"word times on {timed} of {lit} lit sentences and notes in the app's readings ({100 * timed / lit:.1f}%)")
    if problems:
        print(f"FAILED: {len(problems)} problems")
        for p in problems[:50]:
            print("  " + p)
        raise SystemExit(1)
    print("OK")


if __name__ == "__main__":
    main()
