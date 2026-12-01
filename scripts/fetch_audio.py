"""Download every reading of the six English voices (spec 4.2, step 1 #677).

Each podcast episode is mapped to one of the book's 48 readings: chapters 1 to 50 with 16-17,
18-19 and 43-44 joined, and E for the Epilogue. A reading spread over several episodes keeps
every part (Avani Pandya's Epilogue; Surekha Pandurangan's repeated chapters, sorted out later by
alignment). Episodes outside the book (meditations, trailers, a standalone aarti) are skipped.

Files go to data/raw/audio/<voice>/<reading>[_p<n>].<ext>, with data/raw/audio/manifest.json
listing each one's episode title, date, length in the feed, size and sha1. Already downloaded
files of the same size are kept.

Usage: python3 -I scripts/fetch_audio.py
"""
import hashlib
import json
import re
import time
import urllib.request
import xml.etree.ElementTree as ET
from email.utils import parsedate_to_datetime
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
AUDIO = REPO / "data/raw/audio"
ITUNES = {"itunes": "http://www.itunes.com/dtds/podcast-1.0.dtd"}
AGENT = {"User-Agent": "Mozilla/5.0"}

# The six voices, default first (spec 3.3).
VOICES = {
    "avani":    ("Avani Pandya", "https://anchor.fm/s/20273da8/podcast/rss"),
    "nergish":  ("Nergish Nirmal Udhas", "https://anchor.fm/s/2a9c9288/podcast/rss"),
    "deodhar":  ("Sai Deodhar", "https://anchor.fm/s/f7558334/podcast/rss"),
    "omsai":    ("Om Sai SatCharitra", "https://anchor.fm/s/55dd4258/podcast/rss"),
    "saianand": ("Sai Anand Foundation", "https://anchor.fm/s/da470038/podcast/rss"),
    "surekha":  ("Surekha Pandurangan", "https://anchor.fm/s/14afd8b8/podcast/rss"),
}
JOINED = {16: "16-17", 17: "16-17", 18: "18-19", 19: "18-19", 43: "43-44", 44: "43-44"}
SKIP = re.compile(r"meditation|MWS|intro|trailer|apolog|^Sai Baba- Shri|^Sri Sai Satcharitra-Aarati", re.I)


def reading_of(title):
    """The book reading an episode holds, or None for an episode outside the book."""
    if SKIP.search(title):
        return None
    if re.search(r"epilogue|chapter 51|fala shruti", title, re.I):
        return "E"
    numbers = [int(n) for n in re.findall(r"\d{1,2}", title)]
    if not numbers or not 1 <= numbers[0] <= 50:
        return None
    return JOINED.get(numbers[0], str(numbers[0]))


def get(url, attempts=4):
    for i in range(attempts):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=180) as r:
                return r.read()
        except Exception:
            if i == attempts - 1:
                raise
            time.sleep(5 * (i + 1))


def episodes(rss):
    root = ET.fromstring(get(rss))
    items = root.find("channel").findall("item")
    items.sort(key=lambda it: parsedate_to_datetime(it.findtext("pubDate")))
    return items


def main():
    manifest = []
    for voice, (label, rss) in VOICES.items():
        folder = AUDIO / voice
        folder.mkdir(parents=True, exist_ok=True)
        parts = {}
        for it in episodes(rss):
            title = it.findtext("title").strip()
            reading = reading_of(title)
            if not reading:
                continue
            parts.setdefault(reading, []).append(it)
        for reading, items in parts.items():
            for n, it in enumerate(items, 1):
                url = it.find("enclosure").get("url")
                ext = ".m4a" if re.search(r"\.m4a($|\?)", url) else ".mp3"
                name = reading + (f"_p{n}" if len(items) > 1 else "") + ext
                path = folder / name
                expected = int(it.find("enclosure").get("length") or 0)
                if not (path.exists() and path.stat().st_size > 0 and (not expected or path.stat().st_size == expected)):
                    data = get(url)
                    path.write_bytes(data)
                data = path.read_bytes()
                manifest.append({
                    "voice": voice, "reader": label, "reading": reading, "part": n, "parts": len(items),
                    "file": f"{voice}/{name}", "episode": it.findtext("title").strip(),
                    "date": parsedate_to_datetime(it.findtext("pubDate")).date().isoformat(),
                    "feed_seconds": it.findtext("itunes:duration", namespaces=ITUNES),
                    "bytes": len(data), "sha1": hashlib.sha1(data).hexdigest(),
                })
        got = sorted({m["reading"] for m in manifest if m["voice"] == voice})
        print(f"{voice:9} {len([m for m in manifest if m['voice'] == voice]):3} files, {len(got)} readings", flush=True)
    (AUDIO / "manifest.json").write_text(json.dumps(manifest, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
