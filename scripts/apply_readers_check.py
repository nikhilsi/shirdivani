"""Apply the read-through check of the readers' wording (spec 4.1; step 1 #677).

readers_wording.py proposes changes where five or six voices say something other than the page.
Each proposal was then read beside what all six voices say there, and judged keep, fix (with a
corrected replacement) or reject. This applies those verdicts to data/text/corrections.json:
a kept change stays, a fixed one takes the corrected wording, a rejected one is removed and goes to
the review list.

The verdicts live in data/text/readers-check.json, keyed by chapter, page wording and the proposed
wording, so they apply again after readers_wording.py runs again. With --import, the verdict files
from the read-through (data/raw/text/check/verdicts-*.json, matched to readers-evidence.json) are
first merged into readers-check.json.

Usage: python3 -I scripts/apply_readers_check.py [--import]
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import textlib  # noqa: E402

CHECK = textlib.REPO / "data/text/readers-check.json"
RAW = textlib.REPO / "data/raw/text"
REVIEW = textlib.REPO / "data/text/readers-review.json"
REASON = "readers' wording"


def key(chapter, page, proposed):
    return f"{chapter}␟{page}␟{proposed}"


def import_verdicts(check):
    evidence = {e["n"]: e for e in json.loads((RAW / "readers-evidence.json").read_text())}
    added = 0
    for f in sorted((RAW / "check").glob("verdicts-*.json")):
        for v in json.loads(f.read_text()):
            e = evidence[v["n"]]
            if v["verdict"] not in ("keep", "fix", "reject") or (v["verdict"] == "fix" and not v.get("fixed", "").strip()):
                raise SystemExit(f"{f.name}: item {v['n']} has a bad verdict: {v}")
            entry = {"chapter": e["chapter"], "page": e["page"], "proposed": e["fixed"], "verdict": v["verdict"]}
            if v["verdict"] == "fix":
                entry["fixed"] = textlib.normalize(v["fixed"])
            if v.get("note"):
                entry["note"] = v["note"]
            check[key(e["chapter"], e["page"], e["fixed"])] = entry
            added += 1
    return added


def main():
    data = json.loads(CHECK.read_text()) if CHECK.exists() else {"about": "", "verdicts": []}
    check = {key(v["chapter"], v["page"], v["proposed"]): v for v in data["verdicts"]}
    if "--import" in sys.argv:
        print(f"imported {import_verdicts(check)} verdicts")
    data["about"] = ("Each readers' wording change read beside what all six voices say there: keep, fix "
                     "(with the corrected wording) or reject. Applied by scripts/apply_readers_check.py.")
    data["verdicts"] = sorted(check.values(), key=lambda v: (v["chapter"], v["page"]))
    CHECK.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")

    corrections = textlib.load_json(textlib.CORRECTIONS)
    review = json.loads(REVIEW.read_text()) if REVIEW.exists() else {"items": []}
    out, counts = [], {"keep": 0, "fix": 0, "reject": 0, "unchecked": 0}
    for c in corrections["corrections"]:
        if not c["reason"].startswith(REASON):
            out.append(c)
            continue
        v = check.get(key(c["chapter"], c["page"], c["fixed"]))
        if v is None and c["reason"].endswith("corrected on reading"):
            counts["fix"] += 1          # applied by an earlier run
            out.append(c)
            continue
        if v is None:
            counts["unchecked"] += 1
            out.append(c)
        elif v["verdict"] == "keep":
            counts["keep"] += 1
            out.append(c)
        elif v["verdict"] == "fix":
            counts["fix"] += 1
            out.append({**c, "fixed": v["fixed"], "reason": c["reason"] + ", corrected on reading"})
        else:
            counts["reject"] += 1
            review["items"].append({"chapter": c["chapter"], "page_words": c["page"], "said": c["fixed"],
                                    "voices": [], "of": 6, "why": "rejected on reading: " + v.get("note", "")})
    corrections["corrections"] = out
    textlib.CORRECTIONS.write_text(json.dumps(corrections, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    REVIEW.write_text(json.dumps(review, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(", ".join(f"{n} {k}" for k, n in counts.items()))


if __name__ == "__main__":
    main()
