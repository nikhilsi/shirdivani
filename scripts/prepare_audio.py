"""Make the app's copies of each voice's readings (spec 4.2; step 4 #680 for Avani Pandya, step 6 #682
for the other five).

Each copy is AAC from Apple's encoder at a constant bitrate with its index at the front, so a seek
lands exactly and streaming starts at once, as AmritBani's prepare_book_audio.py makes them. Mono
sources stay mono. A source of 128 kbps or more is copied at 192 kbps, so encoding it again adds
nothing you can hear (Nikhil, Dec 1: "high quality of voice is important"). A lower source (most of
Avani Pandya's are 64 kbps) is copied at 128 kbps, since more can't bring back what it lost. Loudness is evened out to -18 LUFS in two passes (measure, then a linear
gain), so every chapter and voice plays at the same level. AmritBani has no loudness step.

A reading spread over several episodes is joined only where the parts run on from each other
(Avani Pandya's Epilogue). data/audio/source-edits.json picks one of several complete takes
(Surekha Pandurangan's chapters 37 and 41) and ends an episode that runs on into another chapter
(her 47, 48 and 50), each with its reason. Any other reading with several takes is skipped.

Copies go to data/raw/copies/<voice>/<reading>.m4a, listed in data/raw/copies/manifest.json with
length, size and sha1. An existing copy is kept.

Usage: python3 -I scripts/prepare_audio.py voice [voice ...]
"""
import hashlib
import json
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
AUDIO = REPO / "data/raw/audio"
COPIES = REPO / "data/raw/copies"
TARGET = "I=-18:TP=-1.5:LRA=11"
JOIN = {("avani", "E")}          # parts that run on from each other
EDITS = {k: v for k, v in json.loads((REPO / "data/audio/source-edits.json").read_text()).items() if k != "about"}


def probe(path, entries):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", entries,
                          "-of", "json", str(path)], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def duration(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "json", str(path)],
                         capture_output=True, text=True, check=True).stdout
    return float(json.loads(out)["format"]["duration"])


def measure(inputs, chain):
    """First pass: the loudness of the joined parts, as loudnorm reports it."""
    args = ["ffmpeg", "-nostdin", "-hide_banner"] + sum((["-i", str(p)] for p in inputs), [])
    args += ["-filter_complex", chain + f"loudnorm={TARGET}:print_format=json", "-f", "null", "-"]
    err = subprocess.run(args, capture_output=True, text=True, check=True).stderr
    return json.loads(err[err.rindex("{"): err.rindex("}") + 1])


def bitrate_for(inputs):
    """192k when every source part is 128 kbps or better (allowing for a source reported a little under), else 128k."""
    rates = [int(probe(p, "stream=bit_rate")["streams"][0].get("bit_rate") or 0) for p in inputs]
    return "192k" if rates and min(rates) >= 120_000 else "128k"


def make_copy(voice, reading, parts, out, end=None):
    inputs = [AUDIO / p["file"] for p in parts]
    channels = max(probe(p, "stream=channels")["streams"][0]["channels"] for p in inputs)
    rate = bitrate_for(inputs)
    join = "".join(f"[{i}:a]" for i in range(len(inputs))) + f"concat=n={len(inputs)}:v=0:a=1," if len(inputs) > 1 else "[0:a]"
    if end is not None:
        # The episode runs on into another chapter: keep only up to `end` seconds (source-edits.json).
        join += f"atrim=end={end},asetpts=PTS-STARTPTS,"
    m = measure(inputs, join)
    norm = (f"loudnorm={TARGET}:measured_I={m['input_i']}:measured_TP={m['input_tp']}:measured_LRA={m['input_lra']}"
            f":measured_thresh={m['input_thresh']}:offset={m['target_offset']}:linear=true")
    tmp = out.with_suffix(".part.m4a")
    args = ["ffmpeg", "-nostdin", "-v", "error", "-y"] + sum((["-i", str(p)] for p in inputs), [])
    args += ["-filter_complex", join + norm + "[a]", "-map", "[a]", "-ac", str(min(channels, 2)), "-ar", "44100",
             "-c:a", "aac_at", "-aac_at_mode", "cbr", "-b:a", rate, "-movflags", "+faststart", str(tmp)]
    subprocess.run(args, check=True)
    tmp.replace(out)


def main():
    voices = sys.argv[1:]
    if not voices:
        sys.exit(__doc__)
    manifest = json.loads((AUDIO / "manifest.json").read_text())
    listing_path = COPIES / "manifest.json"
    listing = []                     # this run's entries; merged into the file at the end
    for voice in voices:
        readings = {}
        for m in manifest:
            if m["voice"] == voice:
                readings.setdefault(m["reading"], []).append(m)
        for reading, parts in readings.items():
            parts.sort(key=lambda p: p["part"])
            edit = EDITS.get(voice, {}).get(reading, {})
            if "take" in edit:
                parts = [p for p in parts if p["part"] == edit["take"]]
            if len(parts) > 1 and (voice, reading) not in JOIN:
                print(f"{voice:9} {reading:6} skipped: {len(parts)} takes and no choice in source-edits.json", flush=True)
                continue
            out = COPIES / voice / f"{reading}.m4a"
            out.parent.mkdir(parents=True, exist_ok=True)
            if not (out.exists() and out.stat().st_size > 0):
                make_copy(voice, reading, parts, out, end=edit.get("end"))
            data = out.read_bytes()
            seconds = duration(out)
            listing.append({"voice": voice, "reading": reading, "file": f"{voice}/{reading}.m4a",
                            "from": [p["file"] for p in parts], "seconds": round(seconds, 2),
                            "bytes": len(data), "sha1": hashlib.sha1(data).hexdigest()})
            print(f"{voice:9} {reading:6} {seconds / 60:5.1f} min  {len(data) / 1e6:5.1f} MB", flush=True)
    # Re-read the file right before writing and replace only this run's voices, so two runs for
    # different voices at the same time don't overwrite each other's entries.
    current = json.loads(listing_path.read_text()) if listing_path.exists() else []
    listing = [c for c in current if c["voice"] not in voices] + listing
    listing.sort(key=lambda c: (c["voice"], c["reading"]))
    listing_path.write_text(json.dumps(listing, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
