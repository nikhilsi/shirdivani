"""Build the app's text files from the chapter pages (spec 4.1).

Reads data/raw/text/pages/ (fetch_text.py), data/text/structure.json, corrections.json and titles.json.
Writes data/app/chapters/<key>.json, one per reading, data/app/index.json, and from data/audio/catalog.json
and data/timings/ the voices catalog and each voice's timings (step 5). data/app/ is not in the
repo; the Xcode build copies it in.

Usage: python3 -I scripts/build_app_data.py
"""
import hashlib
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import textlib  # noqa: E402

CATALOG = textlib.REPO / "data/audio/catalog.json"
TIMINGS = textlib.REPO / "data/timings"


def build():
    """Returns (chapters, applied): each chapter's dict, and the indexes of the corrections applied."""
    structure = textlib.load_json(textlib.STRUCTURE)
    corrections = textlib.load_json(textlib.CORRECTIONS)["corrections"]
    titles = textlib.load_json(textlib.TITLES)["titles"]
    chapters, applied = [], []
    for order, (key, name) in enumerate(textlib.readings(), start=1):
        units, done = textlib.chapter_units(key, name, structure, corrections)
        applied += done
        chapters.append({
            "key": key,
            "order": order,
            "page": f"{name}.html",
            "title": titles[key],
            "chapter_line": units[0]["text"],
            "units": units,
        })
    return chapters, applied


def main():
    chapters, applied = build()
    out = textlib.APP_DIR / "chapters"
    out.mkdir(parents=True, exist_ok=True)
    for ch in chapters:
        (out / f"{ch['key']}.json").write_text(json.dumps(ch, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    index = [{
        "key": ch["key"],
        "order": ch["order"],
        "title": ch["title"],
        "chapter_line": ch["chapter_line"],
        "units": len(ch["units"]),
        "words": sum(len(u["text"].split()) for u in ch["units"]),
    } for ch in chapters]
    (textlib.APP_DIR / "index.json").write_text(json.dumps({"chapters": index}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    units = sum(i["units"] for i in index)
    words = sum(i["words"] for i in index)
    print(f"Wrote {len(chapters)} chapters to {textlib.APP_DIR.relative_to(textlib.REPO)}: {units} units, {words} words, "
          f"{len(applied)} corrections applied")
    write_audio(chapters)


def text_hash(units):
    """The same hash time_readings.py stores with each chapter's timings."""
    return hashlib.sha1("\n".join(u["id"] + "\t" + u["text"] for u in units).encode("utf-8")).hexdigest()[:16]


def write_audio(chapters):
    """The audio catalog (data/audio/catalog.json, from write_audio_catalog.py) as data/app/voices.json, and
    each voice's timings as data/app/timings/<voice>/<key>.json (step 5). A chapter whose timings were made
    against other text is left out, and plays without the highlight, until time_readings.py runs again. Each
    lit sentence's word starts (word_timings.py, #716) are copied with it."""
    if not CATALOG.exists():
        print("No audio catalog yet (scripts/write_audio_catalog.py): the app is text only")
        return
    catalog = json.loads(CATALOG.read_text())
    (textlib.APP_DIR / "voices.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    hashes = {ch["key"]: text_hash(ch["units"]) for ch in chapters}
    for voice in catalog["voices"]:
        out = textlib.APP_DIR / "timings" / voice["id"]
        out.mkdir(parents=True, exist_ok=True)
        written, stale = 0, []
        for key in voice["readings"]:
            src = TIMINGS / voice["id"] / f"{key}.json"
            t = json.loads(src.read_text()) if src.exists() else None
            target = out / f"{key}.json"
            if t is None or t["text"] != hashes.get(key):
                stale.append(key)
                target.unlink(missing_ok=True)
                continue
            # The word starts of a lit sentence ride along when word_timings.py made them (#716).
            entries = [{"id": e["id"], "start": e["start"], "end": e["end"], "passed": e["passed"],
                        **({"words": e["words"]} if "words" in e else {})} for e in t["timings"]]
            target.write_text(json.dumps({"chapter": key, "entries": entries}, separators=(",", ":")) + "\n", encoding="utf-8")
            written += 1
        note = f"; out of date, left out: {', '.join(stale)}" if stale else ""
        print(f"Timings for {voice['id']}: {written} chapters{note}")


if __name__ == "__main__":
    main()
