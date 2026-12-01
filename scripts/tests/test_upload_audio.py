"""The upload check's ETags and its record of voices checked on R2 (upload_audio.py; voices review, finding 5)."""
import hashlib
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import upload_audio as ua  # noqa: E402


def copy(voice, key, sha1="x"):
    return {"voice": voice, "reading": key, "file": f"{voice}/{key}.m4a", "sha1": sha1}


class ETags(unittest.TestCase):
    def test_a_file_has_its_md5_and_its_multipart_etag(self):
        data = bytes(range(256)) * 40          # 10,240 bytes: three parts of 4,096
        with tempfile.NamedTemporaryFile() as f:
            f.write(data)
            f.flush()
            tags = ua.local_etags(f.name, part=4096)
        parts = [hashlib.md5(data[i:i + 4096]).digest() for i in range(0, len(data), 4096)]
        self.assertEqual(tags, {hashlib.md5(data).hexdigest(), hashlib.md5(b"".join(parts)).hexdigest() + "-3"})


class Record(unittest.TestCase):
    def test_a_voice_that_passed_is_recorded_and_one_that_failed_is_taken_out(self):
        copies = [copy("avani", "1", "a1"), copy("avani", "2", "a2"), copy("nergish", "1", "n1")]
        record = {"nergish": {"1": "n1"}, "surekha": {"1": "s1"}}
        out = ua.record_checked(record, ["avani", "nergish"], copies, bad_voices={"nergish"})
        self.assertEqual(out["avani"], {"1": "a1", "2": "a2"})
        self.assertNotIn("nergish", out)
        self.assertEqual(out["surekha"], {"1": "s1"})       # not checked this run: left as it was

    def test_a_voice_with_no_copies_is_left_alone(self):
        out = ua.record_checked({"omsai": {"1": "o1"}}, ["omsai"], [], bad_voices=set())
        self.assertEqual(out, {"omsai": {"1": "o1"}})


if __name__ == "__main__":
    unittest.main()
