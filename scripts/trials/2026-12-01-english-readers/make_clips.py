"""Cut the same passage of chapter 1 from each complete English reading, for listening side by side.

The passage starts just before "It was sometime after 1910 A.D." (the story of grinding wheat)
and runs 70 seconds. The start comes from each reading's own transcript, so check_readers.py
runs first. Loudness is evened out to -18 LUFS, so a quiet recording isn't heard as a worse voice.

Usage: python3 -I make_clips.py
Clips go to data/raw/trials/english-readers/clips/ (not in the repo).
"""
import re
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORK = HERE.parents[2] / "data/raw/trials/english-readers"
READERS = ["avani", "omsai", "saianand", "nergish", "surekha", "mnm"]
LEAD_IN = 2.4   # seconds before "1910": "It was sometime after"
LENGTH = 70.0


def story_start(key):
    text = (WORK / f"{key}-ch1.transcript.txt").read_text(encoding="utf-8")
    for word, start in re.findall(r"(\S+)@([\d.]+)-[\d.]+", text):
        if word.strip(",.").startswith("1910"):
            return float(start)
    raise SystemExit(f"{key}: no '1910' in the chapter 1 transcript")


def main():
    out = WORK / "clips"
    out.mkdir(exist_ok=True)
    for key in READERS:
        start = max(0.0, story_start(key) - LEAD_IN)
        clip = out / f"{key}.mp3"
        subprocess.run([
            "ffmpeg", "-nostdin", "-loglevel", "error", "-y",
            "-ss", f"{start:.2f}", "-t", f"{LENGTH:.0f}", "-i", str(WORK / f"{key}-ch1.audio"),
            "-af", f"loudnorm=I=-18:TP=-1.5:LRA=11,afade=t=in:d=0.3,afade=t=out:st={LENGTH - 0.8:.1f}:d=0.8",
            "-vn", "-ac", "1", "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "128k", str(clip),
        ], check=True)
        print(f"{key:9} from {start:6.1f} s -> {clip.name}")


if __name__ == "__main__":
    main()
