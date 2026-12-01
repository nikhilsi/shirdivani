"""Transcribe every downloaded reading with Apple's on-device recognizer (spec 4.1, step 1 #677).

Reads data/raw/audio/manifest.json (from fetch_audio.py). Each file is converted to 16 kHz mono
WAV in a temporary folder, transcribed in en-US with word times, and saved to
data/raw/transcripts/<voice>/<name>.txt. A transcript that already exists is kept, so the run can
stop and start again. The transcriber is built from scripts/tools/transcribe.swift on first use.

With --copies it transcribes the app's copies instead (data/raw/copies/manifest.json, from
prepare_audio.py) into data/raw/transcripts-copies/. Timings are made from the copies (spec 4.2).

Usage: python3 -I scripts/transcribe_readings.py [--copies] [voice ...]
"""
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
AUDIO = REPO / "data/raw/audio"
OUT = REPO / "data/raw/transcripts"
SRC = REPO / "scripts/tools/transcribe.swift"
TOOL = REPO / "data/raw/tools/transcribe"


def transcriber():
    if not TOOL.exists() or TOOL.stat().st_mtime < SRC.stat().st_mtime:
        TOOL.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["swiftc", "-O", "-parse-as-library", str(SRC), "-o", str(TOOL)], check=True)
    return str(TOOL)


def main():
    global AUDIO, OUT
    args = sys.argv[1:]
    if "--copies" in args:
        args.remove("--copies")
        AUDIO, OUT = REPO / "data/raw/copies", REPO / "data/raw/transcripts-copies"
    voices = set(args)
    tool = transcriber()
    files = [m for m in json.loads((AUDIO / "manifest.json").read_text()) if not voices or m["voice"] in voices]
    done = 0
    for m in files:
        out = OUT / (m["file"].rsplit(".", 1)[0] + ".txt")
        if out.exists() and out.stat().st_size > 0:
            done += 1
            continue
        out.parent.mkdir(parents=True, exist_ok=True)
        start = time.time()
        with tempfile.TemporaryDirectory() as tmp:
            wav = os.path.join(tmp, "audio.wav")
            subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", str(AUDIO / m["file"]),
                            "-vn", "-ac", "1", "-ar", "16000", wav], check=True)
            run = subprocess.run([tool, "en-US", wav], capture_output=True, text=True,
                                 env={**os.environ, "TIMINGS": "1"}, check=True)
        out.write_text(run.stdout, encoding="utf-8")
        done += 1
        print(f"{done:3}/{len(files)} {m['file']:28} {time.time() - start:5.0f} s", flush=True)
    print(f"done: {done} of {len(files)} transcripts", flush=True)


if __name__ == "__main__":
    main()
