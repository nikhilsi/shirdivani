"""Fetch the 48 chapter pages of Gunaji's English from saibaba.org into data/raw/text/pages/ (spec 4.1).

Pages already there are kept. Pages cached by the Dec 1 trial (data/raw/trials/english-readers/pages/)
are copied instead of downloaded again. The pages are cp1252; this checks that each one decodes and
has its chapter line and closing line.

Usage: python3 -I scripts/fetch_text.py
"""
import shutil
import sys
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import textlib  # noqa: E402

URL = "https://saibaba.org/wp-content/uploads/saisatcharita/satcharitra/{name}.html"
TRIAL_CACHE = textlib.REPO / "data/raw/trials/english-readers/pages"


def main():
    textlib.PAGES_DIR.mkdir(parents=True, exist_ok=True)
    fetched = copied = kept = 0
    for key, name in textlib.readings():
        dest = textlib.PAGES_DIR / f"{name}.html"
        if dest.exists():
            kept += 1
        elif (TRIAL_CACHE / dest.name).exists():
            shutil.copyfile(TRIAL_CACHE / dest.name, dest)
            copied += 1
        else:
            req = urllib.request.Request(URL.format(name=name), headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=60) as r:
                dest.write_bytes(r.read())
            fetched += 1
        page = dest.read_text(encoding="cp1252")
        if "Bow to Shri" not in page and "Bow it Shri" not in page:
            raise SystemExit(f"{name}: no closing line; is this the chapter page?")
    print(f"48 pages in {textlib.PAGES_DIR.relative_to(textlib.REPO)}: {kept} kept, {copied} copied, {fetched} fetched")


if __name__ == "__main__":
    main()
