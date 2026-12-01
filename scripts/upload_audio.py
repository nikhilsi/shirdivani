"""Copy a voice's readings to ShirdiVani's Cloudflare R2 bucket, then check each one answers at its
public address, https://audio.shirdivani.app/<voice>/<reading>.m4a (spec 4.2; step 4 #680, step 6 #682).

Uploads the copies listed in data/raw/copies/manifest.json (prepare_audio.py), after checking each file
against the sha1 recorded there. The sha1 is stored on the object as metadata; an object already in the
bucket at the same size and sha1 is skipped. Objects are cached for a year, and phones keep a file whose
size matches, so a changed copy goes under a new folder name, never over an old key (as AmritBani does):
an object already there with another sha1 is refused, not overwritten (voices review, finding 5).

Each copy is then checked at its public address: status 200, its size, and its ETag, which is the copy's
MD5 (or, uploaded in parts, the MD5 of its 8 MB parts' MD5s), so the bytes served are the bytes here.
--check does only that, uploading nothing.

Either way, data/audio/uploaded.json is brought up to date: a voice whose every copy checks out is
recorded (reading and sha1), and a voice with any problem is taken out, so write_audio_catalog.py lists
only voices whose audio is really on R2.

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


def local_etags(path, part=8 * 1024 * 1024):
    """The ETags R2 can give this file: its MD5 when uploaded whole, and, uploaded in parts of `part` bytes (aws
    s3 cp's default above 8 MB), the MD5 of the parts' MD5s, a dash and the number of parts."""
    whole, parts = hashlib.md5(), []
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(part), b""):
            whole.update(chunk)
            parts.append(hashlib.md5(chunk).digest())
    return {whole.hexdigest(), hashlib.md5(b"".join(parts)).hexdigest() + f"-{len(parts)}"}


def public_head(key):
    """(status, size, content type, ETag) at the public address."""
    req = urllib.request.Request(PUBLIC + key, method="HEAD", headers={"User-Agent": "ShirdiVani upload check"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return (r.status, int(r.headers.get("Content-Length") or 0), r.headers.get("Content-Type"),
                    (r.headers.get("ETag") or "").strip('"'))
    except urllib.error.HTTPError as e:
        return e.code, 0, None, ""


def record_checked(record, voices, copies, bad_voices):
    """uploaded.json brought up to date: each voice checked here is recorded when all its copies passed, and
    taken out when any failed."""
    for voice in voices:
        mine = [c for c in copies if c["voice"] == voice]
        if not mine:
            continue
        if voice in bad_voices:
            record.pop(voice, None)
        else:
            record[voice] = {c["reading"]: c["sha1"] for c in sorted(mine, key=lambda c: c["reading"])}
    return record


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
        refused = False
        if only_check:
            action = "checked"
        else:
            remote_size, remote_sha1 = remote_object(key)
            if remote_size is None:
                aws("s3", "cp", str(path), f"s3://{BUCKET}/{key}", "--content-type", "audio/mp4",
                    "--cache-control", "public, max-age=31536000, immutable", "--metadata", "sha1=" + digest)
                action = "uploaded"
            elif (remote_size, remote_sha1) == (size, digest):
                action = "already there"
            else:
                action, refused = "REFUSED", True
        status, length, ctype, etag = public_head(key)
        ok = not refused and status == 200 and length == size and etag in local_etags(path)
        bad += not ok
        if not ok:
            bad_voices.add(c["voice"])
        if refused:
            note = "  ANOTHER COPY IS THERE: a changed copy goes under a new folder, never over an old key"
        elif status != 200:
            note = "  NOT SERVED"
        elif length != size:
            note = "  SIZE MISMATCH"
        elif not ok:
            note = "  CONTENT MISMATCH (ETag)"
        else:
            note = ""
        print(f"{action:14} {key:22} {size / 1e6:6.1f} MB  public {status} {ctype}{note}", flush=True)
    print(f"{len(copies)} copies, {bad} problems")
    record = record_checked(json.loads(UPLOADED.read_text()) if UPLOADED.exists() else {}, voices, copies, bad_voices)
    UPLOADED.write_text(json.dumps(record, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
