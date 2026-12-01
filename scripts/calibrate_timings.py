"""Calibrate the unit timings against a second recognizer (spec 4.3; step 4 #680).

No timing files exist for these recordings, so the check is two recognizers that work differently.
For each chapter given, this transcribes the voice's copy with whisper.cpp (large-v3-turbo, English,
word timestamps), times the units from that transcript exactly as time_readings.py does from Apple's,
and compares the starts of units both lit: the median difference and the share within 0.5 s and 1 s.
It also reports, for a few bars on the share of words matched, how many units would light and how
many of those agree with whisper within a second.

Writes data/timings/calibration.json. Whisper transcripts are cached in data/raw/transcripts-whisper/.

Usage: python3 -I scripts/calibrate_timings.py voice chapter [chapter ...]
"""
import json
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import time_readings as tr  # noqa: E402

REPO = tr.REPO
WHISPER = "whisper-cli"
MODEL = Path.home() / "src/gh/amritbani/data/raw/tools/ggml-large-v3-turbo.bin"
OUT = REPO / "data/raw/transcripts-whisper"


def whisper_transcript(voice, key):
    out = OUT / voice / f"{key}.txt"
    if out.exists() and out.stat().st_size > 0:
        return out
    if not MODEL.exists():
        sys.exit(f"whisper model not found at {MODEL}")
    with tempfile.TemporaryDirectory() as tmp:
        wav, base = Path(tmp) / "a.wav", Path(tmp) / "out"
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(REPO / "data/raw/copies" / voice / f"{key}.m4a"),
                        "-ac", "1", "-ar", "16000", str(wav)], check=True)
        subprocess.run([WHISPER, "-m", str(MODEL), "-f", str(wav), "-l", "en", "-ml", "1", "-sow", "-mc", "0",
                        "-dtw", "large.v3.turbo", "-oj", "-of", str(base), "-np"], check=True, capture_output=True)
        segments = json.loads((Path(str(base) + ".json")).read_text(encoding="utf-8", errors="replace"))["transcription"]
    words = []
    for seg in segments:
        text = seg["text"].replace("�", "").strip()
        if text and " " not in text:
            words.append(f"{text}@{seg['offsets']['from'] / 1000:.2f}-{seg['offsets']['to'] / 1000:.2f}")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(f"whisper en {voice}/{key}\n   timings: {' '.join(words)}\n", encoding="utf-8")
    return out


def main():
    voice, keys = sys.argv[1], sys.argv[2:]
    rows, diffs, by_bar = [], [], {}
    for key in keys:
        units = json.loads((tr.APP / f"{key}.json").read_text())["units"]
        apple = tr.read_heard(tr.TRANSCRIPTS / voice / f"{key}.txt")
        whisper = tr.read_heard(whisper_transcript(voice, key))
        w = {e["id"]: e for e in tr.time_units(units, whisper)}
        for bar in (0.4, 0.5, 0.6, 0.7):
            saved, tr.MIN_MATCHED = tr.MIN_MATCHED, bar
            a = tr.time_units(units, apple)
            tr.MIN_MATCHED = saved
            lit = [e for e in a if e["passed"]]
            both = [e for e in lit if w[e["id"]]["passed"]]
            near = [e for e in both if abs(e["start"] - w[e["id"]]["start"]) <= 1.0]
            b = by_bar.setdefault(bar, {"units": 0, "lit": 0, "lit_in_both": 0, "within_1s": 0})
            b["units"] += len(a)
            b["lit"] += len(lit)
            b["lit_in_both"] += len(both)
            b["within_1s"] += len(near)
        a = tr.time_units(units, apple)
        d = [abs(e["start"] - w[e["id"]]["start"]) for e in a if e["passed"] and w[e["id"]]["passed"]]
        diffs += d
        rows.append({"chapter": key, "units": len(a), "apple_lit": sum(e["passed"] for e in a),
                     "whisper_lit": sum(e["passed"] for e in w.values()), "compared": len(d),
                     "median_s": round(statistics.median(d), 3), "within_0_5s": round(sum(x <= 0.5 for x in d) / len(d), 4),
                     "within_1s": round(sum(x <= 1.0 for x in d) / len(d), 4), "worst_s": round(max(d), 2)})
        print(rows[-1])
    result = {"voice": voice, "chapters": rows,
              "overall": {"compared": len(diffs), "median_s": round(statistics.median(diffs), 3),
                          "within_0_5s": round(sum(x <= 0.5 for x in diffs) / len(diffs), 4),
                          "within_1s": round(sum(x <= 1.0 for x in diffs) / len(diffs), 4)},
              "min_matched_share": {str(k): {**v, "agree_within_1s": round(v["within_1s"] / max(1, v["lit_in_both"]), 4),
                                             "lit_share": round(v["lit"] / v["units"], 4)} for k, v in by_bar.items()},
              "chosen_min_matched_share": tr.MIN_MATCHED}
    (tr.TIMINGS / "calibration.json").write_text(json.dumps(result, indent=1) + "\n", encoding="utf-8")
    print(json.dumps(result["overall"]), json.dumps(result["min_matched_share"], indent=0))


if __name__ == "__main__":
    main()
