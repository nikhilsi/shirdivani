"""Trial, Dec 1, 2026: is every chapter of each English reading complete?

Episode titles say nothing about whether a chapter was read to its end. This compares each
episode's length with the chapter's word count. A reader's pace is steady, so a chapter that
runs at under 0.8 or over 1.25 times that reader's usual seconds per word is flagged: cut
short, read twice, or with something added.

Usage: python3 -I check_completeness.py   (after check_readers.py, which caches the feeds)
Writes completeness.json next to this script (numbers only).
"""
import html
import json
import re
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))  # python3 -I leaves the script's folder off the path
import check_readers as cr  # noqa: E402

PAGES = "https://saibaba.org/wp-content/uploads/saisatcharita/satcharitra/{name}.html"
JOINED = {"16": "16+17", "17": "16+17", "18": "18+19", "19": "18+19", "43": "43+44", "44": "43+44"}
CANDIDATES = ["avani", "omsai", "saianand", "nergish", "surekha", "mnm"]


def units():
    """The 48 readings of Gunaji's English and their page names on saibaba.org."""
    out = {}
    for n in range(1, 51):
        key = JOINED.get(str(n), str(n))
        out[key] = "sai" + key.replace("+", "_")
    out["E"] = "epilogue"
    return out


def word_count(name):
    page = cr.fetch(PAGES.format(name=name), cr.WORK / "pages" / f"{name}.html").read_text(encoding="cp1252", errors="replace")
    page = re.sub(r"(?is)<(script|style).*?</\1>", " ", page)
    return len(html.unescape(re.sub(r"<[^>]+>", " ", page)).split())


def episode_unit(title):
    if re.search(r"meditation|MWS|intro|trailer|apolog|^Sai Baba- Shri", title, re.I):
        return None
    if re.search(r"epilogue|chapter 51", title, re.I):
        return "E"
    if re.search(r"fala", title, re.I):
        return "E"          # Avani Pandya's Epilogue runs on into this episode
    if re.search(r"aarati|arati", title, re.I):
        return None
    m = re.search(r"(\d{1,2})\s*(?:&|-|\.|,)\s*(\d{1,2})", title)
    if m:
        return f"{int(m.group(1))}+{int(m.group(2))}"
    m = re.search(r"(\d{1,2})", title)
    return JOINED.get(str(int(m.group(1))), str(int(m.group(1)))) if m else None


def main():
    words = {k: word_count(name) for k, name in units().items()}
    result = {"words_per_reading": words, "readers": {}}
    for key in CANDIDATES:
        parts = {}
        for ep in cr.episodes(key):
            u = episode_unit(ep["title"])
            if u:
                parts.setdefault(u, []).append(ep["seconds"])
        rate = {u: sum(s) / words[u] for u, s in parts.items() if u in words}
        usual = statistics.median(rate.values())
        flags = []
        for u in words:
            if u not in parts:
                flags.append({"reading": u, "issue": "missing"})
                continue
            ratio = rate[u] / usual
            if len(parts[u]) > 1 and u != "E":
                flags.append({"reading": u, "issue": f"{len(parts[u])} episodes"})
            if ratio < 0.8 or ratio > 1.25:
                flags.append({"reading": u, "issue": "short" if ratio < 0.8 else "long", "ratio": round(ratio, 2)})
        result["readers"][key] = {"label": cr.READERS[key][0], "words_per_minute": round(60 / usual), "flags": flags}
        print(f"{key:9} {round(60 / usual):4} words/min  flags: " +
              (" ".join(f"{f['reading']}:{f['issue']}" + (f"({f['ratio']})" if "ratio" in f else "") for f in flags) or "none"))
    (cr.HERE / "completeness.json").write_text(json.dumps(result, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
