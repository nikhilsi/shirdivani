"""Build the app's text files from the chapter pages (spec 4.1).

Reads data/raw/text/pages/ (fetch_text.py), data/text/structure.json, corrections.json and titles.json.
Writes data/app/chapters/<key>.json, one per reading, and data/app/index.json. data/app/ is not in the
repo; the Xcode build copies it in.

Usage: python3 -I scripts/build_app_data.py
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import textlib  # noqa: E402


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


if __name__ == "__main__":
    main()
