"""Trial, Dec 1, 2026: which English recordings read N.V. Gunaji's text word for word?

For each podcast feed below it reads the episode list, then downloads the chosen
chapters, transcribes them with Apple's on-device recognizer and compares the
words heard with Gunaji's text of the same chapter.

Usage: python3 -I check_readers.py [chapter ...]     (default: 1 11)

Downloads, transcripts and the Gunaji pages go to data/raw/trials/english-readers/
(not in the repo). results.json next to this script holds numbers only.

The transcriber is AmritBani's build of scripts/tools/transcribe.swift. Set
TRANSCRIBE to its path, or keep an AmritBani checkout next to this repo.
"""
import difflib
import html
import json
import os
import re
import subprocess
import sys
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
WORK = REPO / "data/raw/trials/english-readers"
TRANSCRIBE = os.environ.get("TRANSCRIBE", str(REPO.parent / "amritbani/data/raw/tools/transcribe"))
ITUNES = {"itunes": "http://www.itunes.com/dtds/podcast-1.0.dtd"}

# Apple Podcasts ID and RSS feed for each English reading found on Dec 1.
READERS = {
    "avani":    ("Avani Pandya (shrisaikrupa.com)", 1513775027, "https://anchor.fm/s/20273da8/podcast/rss"),
    "omsai":    ("Om Sai SatCharitra (reader not named)", 1562274717, "https://anchor.fm/s/55dd4258/podcast/rss"),
    "saianand": ("Sai Anand Foundation (reader not named)", 1807284154, "https://anchor.fm/s/da470038/podcast/rss"),
    "nergish":  ("Nergish Nirmal Udhas", 1522577036, "https://anchor.fm/s/2a9c9288/podcast/rss"),
    "surekha":  ("Surekha Pandurangan", 1501840341, "https://anchor.fm/s/14afd8b8/podcast/rss"),
    "mnm":      ("Sai Deodhar (MnM Talkies)", 1650739087, "https://anchor.fm/s/f7558334/podcast/rss"),
    "saai":     ("Saai Lakshmi", 1517879888, "https://anchor.fm/s/162da684/podcast/rss"),
}

# Gunaji's English, as typed on saibaba.org (Shirdi Sai Baba Sanstha, USA), one page per chapter.
GUNAJI_PAGE = "https://saibaba.org/wp-content/uploads/saisatcharita/satcharitra/sai{n}.html"

# A stretch of at least this many words that differs between the text and what was heard
# is listed: a skipped passage, an added prayer, or commentary.
BIG = 12


def fetch(url, path):
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=120) as r:
            path.write_bytes(r.read())
    return path


def seconds(d):
    s = 0
    for part in (d or "0").split(":"):
        s = s * 60 + int(float(part))
    return s


def episodes(key):
    root = ET.parse(fetch(READERS[key][2], WORK / f"{key}.rss.xml")).getroot()
    items = list(reversed(root.find("channel").findall("item")))  # oldest first
    return [
        {
            "title": it.findtext("title").strip(),
            "date": (it.findtext("pubDate") or "")[:16],
            "seconds": seconds(it.findtext("itunes:duration", namespaces=ITUNES)),
            "url": it.find("enclosure").get("url"),
        }
        for it in items
    ]


def feed_facts(eps):
    covered, epilogue = set(), False
    for e in eps:
        if re.search(r"epilogue", e["title"], re.I):
            epilogue = True
        covered.update(int(n) for n in re.findall(r"\b(\d{1,2})\b", e["title"]) if 1 <= int(n) <= 51)
    return {
        "episodes": len(eps),
        "hours": round(sum(e["seconds"] for e in eps) / 3600, 1),
        "first_episode": eps[0]["date"],
        "last_episode": eps[-1]["date"],
        "chapters_1_to_50_missing": [n for n in range(1, 51) if n not in covered],
        "epilogue": epilogue or 51 in covered,
    }


def chapter_episode(eps, n):
    pattern = re.compile(rf"((chapter|ch\.?)\s*0*{n}(?!\d)(?!\s*&))|(^0*{n} Sai Chapter)", re.I)
    return next((e for e in eps if pattern.search(e["title"])), None)


def audio_facts(src):
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
         "stream=codec_name,sample_rate,channels,bit_rate", "-of", "json", str(src)],
        capture_output=True, text=True, check=True)
    s = json.loads(probe.stdout)["streams"][0]
    loud = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-i", str(src), "-af", "ebur128", "-f", "null", "-"],
                          capture_output=True, text=True).stderr
    lufs = re.findall(r"^\s+I:\s+(-?[\d.]+) LUFS", loud, re.M)
    return {"codec": s.get("codec_name"), "sample_rate": int(s.get("sample_rate", 0)),
            "channels": s.get("channels"), "kbps": round(int(s.get("bit_rate", 0)) / 1000),
            "loudness_lufs": float(lufs[-1]) if lufs else None}


def words(text):
    text = text.lower().replace("\u2019", "'").replace("\u2018", "'")
    return [w.strip("'") for w in re.sub(r"[^a-z0-9' ]+", " ", text).split() if w.strip("'")]


def gunaji_words(n):
    page = fetch(GUNAJI_PAGE.format(n=n), WORK / f"gunaji-ch{n}.html").read_text(encoding="cp1252", errors="replace")
    page = re.sub(r"(?is)<(script|style).*?</\1>", " ", page)
    page = re.sub(r"([A-Z])</FONT>(?=[a-z])", r"\1", page, flags=re.I)  # a drop cap is one letter in its own <FONT>
    text = " ".join(html.unescape(re.sub(r"<[^>]+>", " ", page)).split())
    text = re.sub(r"^.*?Chapter [IVXL]+\s*", "", text, count=1)  # the page header
    text = re.sub(r"\s*Back\s*$", "", text)                       # the page footer
    return words(text)


def heard_words(wav):
    out = wav.with_suffix(".transcript.txt")
    if not out.exists():
        run = subprocess.run([TRANSCRIBE, "en-US", str(wav)], capture_output=True, text=True,
                             env={**os.environ, "TIMINGS": "1"}, check=True)
        out.write_text(run.stdout, encoding="utf-8")
    timed = re.findall(r"(\S+)@[\d.]+-[\d.]+", out.read_text(encoding="utf-8"))
    return words(" ".join(timed))


def compare(text, heard):
    sm = difflib.SequenceMatcher(None, text, heard, autojunk=False)
    matched = sum(b.size for b in sm.get_matching_blocks())
    big = [
        {"kind": op, "at_text_word": i1, "text_words": i2 - i1, "heard_words": j2 - j1}
        for op, i1, i2, j1, j2 in sm.get_opcodes()
        if op != "equal" and max(i2 - i1, j2 - j1) >= BIG
    ]
    return {
        "text_words": len(text),
        "heard_words": len(heard),
        "text_heard_pct": round(100 * matched / len(text), 1),
        "heard_in_text_pct": round(100 * matched / len(heard), 1) if heard else 0.0,
        "big_differences": big,
    }


def main():
    chapters = [int(a) for a in sys.argv[1:]] or [1, 11]
    WORK.mkdir(parents=True, exist_ok=True)
    results = {"chapters": chapters, "text_source": GUNAJI_PAGE, "readers": {}}
    for key, (label, apple_id, rss) in READERS.items():
        eps = episodes(key)
        r = {"label": label, "apple_podcasts_id": apple_id, "feed": rss, **feed_facts(eps), "chapters": {}}
        for n in chapters:
            ep = chapter_episode(eps, n)
            if not ep:
                r["chapters"][str(n)] = None
                continue
            src = fetch(ep["url"], WORK / f"{key}-ch{n}.audio")
            wav = WORK / f"{key}-ch{n}.wav"
            if not wav.exists():
                subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", str(src),
                                "-ac", "1", "-ar", "16000", str(wav)], check=True)
            r["chapters"][str(n)] = {"episode": ep["title"], "seconds": ep["seconds"],
                                      **audio_facts(src), **compare(gunaji_words(n), heard_words(wav))}
            c = r["chapters"][str(n)]
            print(f"{key:9} ch{n:<3} text heard {c['text_heard_pct']:5.1f}%  heard in text {c['heard_in_text_pct']:5.1f}%"
                  f"  big differences {len(c['big_differences'])}")
        results["readers"][key] = r
    (HERE / "results.json").write_text(json.dumps(results, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
