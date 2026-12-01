"""The audio catalog's left-out rule (spec 3.3; write_audio_catalog.py)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import write_audio_catalog as wac  # noqa: E402


def copy(voice, key):
    return {"voice": voice, "reading": key, "file": f"{voice}/{key}.m4a", "seconds": 600.0, "bytes": 10, "sha1": "x"}


class LeftOutRule(unittest.TestCase):
    keys = ["1", "2", "6", "8", "20", "37"]

    def test_known_incomplete_chapters_are_left_out_with_their_reason(self):
        copies = [copy("saianand", k) for k in self.keys]
        e = wac.voice_entry("saianand", copies, self.keys, lambda v, k: 0.99)
        self.assertEqual(sorted(e["left_out"]), ["20", "6", "8"])
        self.assertIn("cut short", e["left_out"]["6"])
        self.assertEqual(sorted(e["readings"]), ["1", "2", "37"])

    def test_a_chapter_with_no_copy_is_left_out(self):
        copies = [copy("surekha", k) for k in self.keys if k != "37"]
        e = wac.voice_entry("surekha", copies, self.keys, lambda v, k: 0.99)
        self.assertEqual(e["left_out"], {"37": "no copy yet"})

    def test_a_chapter_below_the_timing_bar_or_untimed_is_left_out(self):
        copies = [copy("nergish", k) for k in self.keys]
        rates = {"1": 0.79, "2": None}
        e = wac.voice_entry("nergish", copies, self.keys, lambda v, k: rates.get(k, 0.95))
        self.assertEqual(e["left_out"]["1"], "timings light only 79% of its units")
        self.assertEqual(e["left_out"]["2"], "no timings yet")
        self.assertNotIn("1", e["readings"])
        self.assertIn("6", e["readings"])

    def test_readings_and_left_out_never_overlap(self):
        copies = [copy("saianand", k) for k in self.keys]
        e = wac.voice_entry("saianand", copies, self.keys, lambda v, k: 0.5 if k == "2" else 0.99)
        self.assertFalse(set(e["readings"]) & set(e["left_out"]))


class ListedVoices(unittest.TestCase):
    copies = [copy("saianand", "1"), copy("avani", "1"), copy("surekha", "1"), copy("nergish", "1")]

    def test_a_voice_is_listed_once_copies_timings_and_upload_check_agree(self):
        uploaded = {v: {"1": "x"} for v in ("saianand", "avani", "surekha", "nergish")}
        listed, skipped = wac.listed_voices(self.copies, uploaded, lambda v: v != "nergish")
        self.assertEqual(listed, ["saianand", "avani", "surekha"])      # in the picker's order
        self.assertEqual(skipped["nergish"], "no timings")
        self.assertEqual(skipped["deodhar"], "no copies")

    def test_a_copy_changed_since_its_upload_check_is_not_listed(self):
        uploaded = {"saianand": {"1": "x"}, "avani": {"1": "old"}}
        listed, skipped = wac.listed_voices(self.copies, uploaded, lambda v: True)
        self.assertEqual(listed, ["saianand"])
        self.assertIn("not checked on R2", skipped["avani"])
        self.assertIn("not checked on R2", skipped["surekha"])

    def test_every_voice_has_a_name_a_credit_and_a_reading(self):
        for vid in wac.ORDER:
            self.assertIn(vid, wac.NAMES)
            self.assertTrue(wac.CREDITS[vid].endswith("."))
            self.assertTrue(wac.READINGS[vid].endswith("reading"))
            self.assertIn(wac.NAMES[vid], wac.READINGS[vid])


if __name__ == "__main__":
    unittest.main()
