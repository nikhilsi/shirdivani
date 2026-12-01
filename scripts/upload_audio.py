"""Copy a voice's readings to ShirdiVani's Cloudflare R2 bucket, then check each one answers at its
public address, https://audio.shirdivani.app/<voice>/<reading>.m4a (spec 4.2; step 4 #680, step 6 #682).

Uploads the copies listed in data/raw/copies/manifest.json (prepare_audio.py), after checking each file
against the sha1 recorded there. The sha1 is stored on the object as metadata; an object already in the
bucket at the same size and sha1 is skipped. Objects are cached for a year, so a changed copy goes under
a new folder name, never over an old key (as AmritBani does).

A voice whose every copy checks out at its public address is recorded in data/audio/uploaded.json
(reading and sha1), so write_audio_catalog.py lists only voices whose audio is really on R2.

Uses the aws command-line tool with the "shirdivani-r2" profile, which holds the bucket's access key
(never in this repo). Nothing goes to Amazon: R2 speaks the same upload protocol, and the endpoint
below is Cloudflare's. Modeled on AmritBani's scripts/upload_audio.py.

Usage:
    python3 -I scripts/upload_audio.py voice [voice ...]            # upload and check
    python3 -I scripts/upload_audio.py --check voice [voice ...]    # only check the public addresses
"""
import hashlib
import json
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
COPIES = REPO / "data/raw/copies"
BUCKET = "shirdivani-audio"
ENDPOINT = "https://58ada9261161c4454f308218ac672f8c.r2.cloudflarestorage.com"
PROFILE = "shirdivani-r2"
PUBLIC = "https://audio.shirdivani.app/"
UPLOADED = REPO / "data/audio/uploaded.json"


def aws(*args, check=True):
    return subprocess.run(["aws", *args, "--endpoint-url", ENDPOINT, "--profile", PROFILE],
                          capture_output=True, text=True, check=check)


def remote_object(key):
    """(size, sha1 from our metadata) for an object in the bucket, or (None, None)."""
    r = aws("s3api", "head-object", "--bucket", BUCKET, "--key", key, check=False)
    if r.returncode != 0:
        return None, None
    head = json.loads(r.stdout)
    return head.get("ContentLength"), (head.get("Metadata") or {}).get("sha1")


def sha1(path):
    h = hashlib.sha1()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def public_head(key):
    req = urllib.request.Request(PUBLIC + key, method="HEAD", headers={"User-Agent": "ShirdiVani upload check"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, int(r.headers.get("Content-Length") or 0), r.headers.get("Content-Type")
    except urllib.error.HTTPError as e:
        return e.code, 0, None


def main():
    args = sys.argv[1:]
    only_check = "--check" in args
    voices = [a for a in args if a != "--check"]
    if not voices:
        sys.exit(__doc__)
    copies = [c for c in json.loads((COPIES / "manifest.json").read_text()) if c["voice"] in voices]
    bad = 0
    bad_voices = set()
    for c in copies:
        key, path = c["file"], COPIES / c["file"]
        size, digest = path.stat().st_size, sha1(path)
        if digest != c["sha1"]:
            sys.exit(f"{path} doesn't match the sha1 prepare_audio.py recorded; make the copy again first")
        if only_check:
            action = "checked"
        elif remote_object(key) == (size, digest):
            action = "already there"
        else:
            aws("s3", "cp", str(path), f"s3://{BUCKET}/{key}", "--content-type", "audio/mp4",
                "--cache-control", "public, max-age=31536000, immutable", "--metadata", "sha1=" + digest)
            action = "uploaded"
        status, length, ctype = public_head(key)
        ok = status == 200 and length == size
        bad += not ok
        if not ok:
            bad_voices.add(c["voice"])
        note = "" if ok else ("  SIZE MISMATCH" if status == 200 else "  NOT SERVED")
        print(f"{action:14} {key:22} {size / 1e6:6.1f} MB  public {status} {ctype}{note}", flush=True)
    print(f"{len(copies)} copies, {bad} problems")
    # Record each voice whose copies all answer at their public address, with what was checked.
    record = json.loads(UPLOADED.read_text()) if UPLOADED.exists() else {}
    for voice in voices:
        mine = [c for c in copies if c["voice"] == voice]
        if mine and voice not in bad_voices:
            record[voice] = {c["reading"]: c["sha1"] for c in sorted(mine, key=lambda c: c["reading"])}
    UPLOADED.write_text(json.dumps(record, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
