"""The validator's word time checks (scripts/validate_app_data.py, check_words; #716 and #717 review, nit 7)."""
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import textlib  # noqa: E402
import validate_app_data as vad  # noqa: E402

# One reading: a title, a six-word sentence and a two-word sentence.
CHAPTERS = [{"key": "1", "units": [
    {"id": "1.1", "kind": "title", "text": "Chapter I"},
    {"id": "1.2", "kind": "sentence", "text": "Baba sat under the neem tree."},
    {"id": "1.3", "kind": "sentence", "text": "He smiled."},
]}]


def entries(words_2=(11.0, 11.5, 12.0, 12.5, 13.0), words_3=(14.5,)):
    """The reading's timing entries; 1.2 runs 10 to 14 s, 1.3 14 to 15 s. None leaves a list out."""
    out = [{"id": "1.1", "start": 0.0, "end": 10.0, "passed": True},
           {"id": "1.2", "start": 10.0, "end": 14.0, "passed": True},
           {"id": "1.3", "start": 14.0, "end": 15.0, "passed": True}]
    if words_2 is not None:
        out[1]["words"] = list(words_2)
    if words_3 is not None:
        out[2]["words"] = list(words_3)
    return out


class CheckWordsTest(unittest.TestCase):
    def check(self, timing_entries):
        """check_words on an app folder holding one voice with this reading's entries: (problems, timed, lit)."""
        with tempfile.TemporaryDirectory() as tmp:
            app = Path(tmp)
            (app / "timings/v").mkdir(parents=True)
            (app / "voices.json").write_text(json.dumps({"voices": [{"id": "v", "readings": {"1": {}}}]}))
            (app / "timings/v/1.json").write_text(json.dumps({"chapter": "1", "entries": timing_entries}))
            problems = []
            with mock.patch.object(textlib, "APP_DIR", app):
                timed, lit = vad.check_words(CHAPTERS, problems)
        return problems, timed, lit

    def test_sound_word_times_pass(self):
        problems, timed, lit = self.check(entries())
        self.assertEqual(problems, [])
        self.assertEqual((timed, lit), (2, 2))

    def test_a_wrong_count(self):
        problems, _, _ = self.check(entries(words_2=(11.0, 11.5, 12.0, 12.5)))
        self.assertEqual(problems, ["v: 1.2: 4 word starts for 6 words"])

    def test_starts_out_of_order(self):
        problems, _, _ = self.check(entries(words_2=(11.0, 12.0, 11.5, 12.5, 13.0)))
        self.assertEqual(len(problems), 1)
        self.assertIn("v: 1.2: a word lit -0.50 s", problems[0])

    def test_a_word_lit_under_a_tenth_of_a_second(self):
        problems, _, _ = self.check(entries(words_2=(11.0, 11.05, 12.0, 12.5, 13.0)))
        self.assertEqual(len(problems), 1)
        self.assertIn("v: 1.2: a word lit 0.05 s (under 0.1 s)", problems[0])

    def test_the_last_word_lit_under_a_tenth_of_a_second(self):
        problems, _, _ = self.check(entries(words_2=(11.0, 11.5, 12.0, 12.5, 13.95)))
        self.assertEqual(len(problems), 1)
        self.assertIn("v: 1.2: a word lit 0.05 s (under 0.1 s)", problems[0])

    def test_a_start_outside_the_entry(self):
        before, _, _ = self.check(entries(words_2=(9.5, 11.5, 12.0, 12.5, 13.0)))
        after, _, _ = self.check(entries(words_3=(15.5,)))
        self.assertEqual(len(before), 1)
        self.assertIn("v: 1.2: a word lit -0.50 s", before[0])
        self.assertEqual(len(after), 1)
        self.assertIn("v: 1.3: a word lit -0.50 s", after[0])

    def test_lit_sentences_with_no_word_times(self):
        problems, timed, lit = self.check(entries(words_2=None, words_3=None))
        self.assertEqual(problems, ["v: 1 has lit sentences and no word times; run word_timings.py"])
        self.assertEqual((timed, lit), (0, 2))


if __name__ == "__main__":
    unittest.main()
