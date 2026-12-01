"""Write the audio catalog the app reads: each voice's readings on audio.shirdivani.app, with length,
size and sha1 (spec 4.2; step 5 #681). The app uses the size to tell a whole download from a cut one.

Reads data/raw/copies/manifest.json (prepare_audio.py, not in the repo) and lists only voices that have
timings in data/timings/<voice>/. Writes data/audio/catalog.json, which is in the repo, so a fresh clone
builds the app without the raw audio. Run it after prepare_audio.py and upload_audio.py.

Usage: python3 -I scripts/write_audio_catalog.py
"""
import json
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
MANIFEST = REPO / "data/raw/copies/manifest.json"
TIMINGS = REPO / "data/timings"
CATALOG = REPO / "data/audio/catalog.json"
BASE_URL = "https://audio.shirdivani.app/"

# Every voice, default first (spec 3.3). Only those with copies and timings are written.
VOICES = [
    ("avani", "Avani Pandya"),
    ("nergish", "Nergish Nirmal Udhas"),
    ("deodhar", "Sai Deodhar"),
    ("omsai", "Om Sai SatCharitra"),
    ("saianand", "Sai Anand Foundation"),
    ("surekha", "Surekha Pandurangan"),
]


def main():
    copies = json.loads(MANIFEST.read_text())
    voices = []
    for vid, name in VOICES:
        if not (TIMINGS / vid).is_dir():
            continue
        readings = {c["reading"]: {"file": c["file"], "seconds": c["seconds"], "bytes": c["bytes"], "sha1": c["sha1"]}
                    for c in copies if c["voice"] == vid}
        if readings:
            voices.append({"id": vid, "name": name, "readings": readings})
            print(f"{vid:9} {len(readings)} readings, {sum(r['bytes'] for r in readings.values()) / 1e6:.0f} MB")
    CATALOG.parent.mkdir(parents=True, exist_ok=True)
    CATALOG.write_text(json.dumps({"base_url": BASE_URL, "default_voice": VOICES[0][0], "voices": voices},
                                  ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
