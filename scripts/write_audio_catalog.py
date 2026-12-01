"""Write the audio catalog the app reads: each voice's readings on audio.shirdivani.app, with length,
size and sha1 (spec 3.3, 4.2; steps 5 to 7). The app uses the size to tell a whole download from a cut one.

Reads data/raw/copies/manifest.json (prepare_audio.py, not in the repo) and data/timings/<voice>/ (the
timings and their pass rates). Writes data/audio/catalog.json, which is in the repo, so a fresh clone builds
the app without the raw audio. Run it after prepare_audio.py, time_readings.py and upload_audio.py.

Which voice plays a chapter (spec 3.3): the one the listener chose, else the default, else the backup, the
first of them that reads it. A voice never plays a chapter it leaves out. A chapter is left out when:
- it's known to be incomplete (INCOMPLETE below, with the reason; for example cut short);
- the voice has no copy of it (for example Surekha Pandurangan's repeated takes, until one is chosen);
- its timings light fewer than PASS_BAR of its units, so the highlight couldn't follow the voice.
Each left-out chapter and its reason are written into the catalog.

Every voice with copies (the copies manifest), timings (data/timings/<voice>/summary.json) and its copies
checked on R2 (data/audio/uploaded.json, written by upload_audio.py, sha1 for sha1) is listed, in ORDER. A
voice missing any of the three is skipped and the reason printed. Each voice carries a credit line for the
voice picker (CREDITS) and how a sentence names its reading (READINGS).

Usage: python3 -I scripts/write_audio_catalog.py
"""
import json
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
MANIFEST = REPO / "data/raw/copies/manifest.json"
TIMINGS = REPO / "data/timings"
CATALOG = REPO / "data/audio/catalog.json"
BASE_URL = "https://audio.shirdivani.app/"

NAMES = {
    "saianand": "Sai Anand Foundation",
    "avani": "Avani Pandya",
    "nergish": "Nergish Nirmal Udhas",
    "deodhar": "Sai Deodhar",
    "omsai": "Om Sai SatCharitra",
    "surekha": "Surekha Pandurangan",
}
# The default and the backup (Nikhil, Dec 1): Sai Anand's is the cleanest recording; Avani's reads every chapter.
DEFAULT, BACKUP = "saianand", "avani"
# The order the voice picker shows them: the default, the backup, then the others.
ORDER = ["saianand", "avani", "nergish", "deodhar", "omsai", "surekha"]
UPLOADED = REPO / "data/audio/uploaded.json"
# Where each recording comes from, for the voice picker (a draft in docs/app-text-for-review.md, for Nikhil's
# OK). Only what spec 4.2 records: two of the readers aren't named.
CREDITS = {
    "saianand": "From the Sai Anand Foundation's podcast. The reader isn't named.",
    "avani": "From Avani Pandya's podcast, at shrisaikrupa.com.",
    "nergish": "From Nergish Nirmal Udhas's podcast.",
    "deodhar": "From MnM Talkies' podcast.",
    "omsai": "From the Om Sai SatCharitra podcast. The reader isn't named.",
    "surekha": "From Surekha Pandurangan's podcast.",
}
# How the app's sentences name each voice's reading: "Chapter VI plays in Avani Pandya's reading." A foundation or a
# podcast has no voice, and takes "the" (voices review, finding 8). A draft in docs/app-text-for-review.md.
READINGS = {
    "saianand": "the Sai Anand Foundation's reading",
    "avani": "Avani Pandya's reading",
    "nergish": "Nergish Nirmal Udhas's reading",
    "deodhar": "Sai Deodhar's reading",
    "omsai": "the Om Sai SatCharitra reading",
    "surekha": "Surekha Pandurangan's reading",
}
# A chapter whose timings light fewer units than this is left out for that voice.
PASS_BAR = 0.80
# Chapters known to be incomplete in a voice's recording, with why. Episode length against word count is
# scripts/trials/2026-12-01-english-readers/check_completeness.py.
INCOMPLETE = {
    "saianand": {
        "6": "cut short: the recording runs about half the chapter's expected length",
        "8": "cut short: the recording runs 0.71 of the chapter's expected length",
        "20": "the reading stops before the chapter's closing extract",
    },
}


def voice_entry(vid, copies, keys, rate_of):
    """One voice's catalog entry: the readings it plays and the chapters it leaves out, with why.
    `copies` is the copies manifest, `keys` every chapter key, `rate_of(vid, key)` a timing pass rate or None."""
    have = {c["reading"]: c for c in copies if c["voice"] == vid}
    readings, left_out = {}, {}
    for key in sorted(set(keys) | set(have)):
        rate = rate_of(vid, key)
        if key in INCOMPLETE.get(vid, {}):
            left_out[key] = INCOMPLETE[vid][key]
        elif key not in have:
            left_out[key] = "no copy yet"
        elif rate is None:
            left_out[key] = "no timings yet"
        elif rate < PASS_BAR:
            left_out[key] = f"timings light only {rate:.0%} of its units"
        else:
            c = have[key]
            readings[key] = {"file": c["file"], "seconds": c["seconds"], "bytes": c["bytes"], "sha1": c["sha1"]}
    return {"id": vid, "name": NAMES[vid], "credit": CREDITS[vid], "reading": READINGS[vid], "readings": readings,
            "left_out": left_out}


def timing_rate(vid, key):
    timing = TIMINGS / vid / f"{key}.json"
    return json.loads(timing.read_text())["pass_rate"] if timing.exists() else None


def listed_voices(copies, uploaded, timed):
    """The voices to list, in ORDER, and why each other voice is skipped. `uploaded` is data/audio/uploaded.json,
    `timed(vid)` whether its timings exist."""
    listed, skipped = [], {}
    for vid in ORDER:
        mine = {c["reading"]: c["sha1"] for c in copies if c["voice"] == vid}
        if not mine:
            skipped[vid] = "no copies"
        elif not timed(vid):
            skipped[vid] = "no timings"
        elif uploaded.get(vid) != mine:
            skipped[vid] = "copies not checked on R2 (upload_audio.py)"
        else:
            listed.append(vid)
    return listed, skipped


def main():
    copies = json.loads(MANIFEST.read_text())
    keys = sorted({c["reading"] for c in copies if c["voice"] == BACKUP})
    uploaded = json.loads(UPLOADED.read_text()) if UPLOADED.exists() else {}
    listed, skipped = listed_voices(copies, uploaded, lambda v: (TIMINGS / v / "summary.json").exists())
    for vid, why in skipped.items():
        print(f"{vid:9} not listed: {why}")
    voices = []
    for vid in listed:
        entry = voice_entry(vid, copies, keys, timing_rate)
        voices.append(entry)
        size = sum(r["bytes"] for r in entry["readings"].values()) / 1e6
        print(f"{vid:9} {len(entry['readings'])} readings, {size:.0f} MB; left out: {', '.join(entry['left_out']) or 'none'}")
    CATALOG.parent.mkdir(parents=True, exist_ok=True)
    CATALOG.write_text(json.dumps({"base_url": BASE_URL, "default_voice": DEFAULT, "backup_voice": BACKUP,
                                   "pass_bar": PASS_BAR, "voices": voices},
                                  ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
