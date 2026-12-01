"""Tests for the unit timings (scripts/time_readings.py, spec 4.3)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import time_readings as tr  # noqa: E402


def heard(text, start=0.0, step=0.5, gaps=None):
    """Words heard one every `step` seconds; gaps maps a word index to extra silence before it."""
    out, t = [], start
    for i, w in enumerate(text.split()):
        t += (gaps or {}).get(i, 0.0)
        out.append((w, round(t, 2), round(t + step * 0.8, 2)))
        t += step
    return out


def unit(uid, kind, text):
    return {"id": uid, "kind": kind, "text": text}


class TimeUnitsTest(unittest.TestCase):
    def test_every_unit_lit_in_order(self):
        units = [unit("1.1", "title", "Chapter I"), unit("1.2", "sentence", "Baba came to the village."),
                 unit("1.3", "sentence", "He sat under the neem tree."), unit("1.4", "closing", "Bow to Shri Sai - Peace be to all")]
        got = heard("chapter one baba came to the village he sat under the neem tree bow to shri sai peace be to all")
        t = tr.time_units(units, got)
        self.assertTrue(all(e["passed"] for e in t))
        self.assertEqual([e["start"] for e in t], sorted(e["start"] for e in t))
        self.assertEqual(t[1]["end"], t[2]["start"])

    def test_leading_unmatched_words_pull_the_start_back(self):
        units = [unit("1.1", "sentence", "Baba came to the village."),
                 unit("1.2", "sentence", "Xqzv Pfrt went to the river and sat down there.")]
        got = heard("baba came to the village mumble went to the river and sat down there")
        t = tr.time_units(units, got)
        self.assertTrue(t[1]["passed"])
        # Starts at "mumble" (word 5), one heard word before the first good word, not at "went".
        self.assertEqual(t[1]["start"], got[5][1])

    def test_pull_back_stops_at_the_previous_unit(self):
        units = [unit("1.1", "sentence", "Baba came to the village."),
                 unit("1.2", "sentence", "Xqzv Pfrt Wlkm went to the river and sat down there.")]
        got = heard("baba came to the village went to the river and sat down there")
        t = tr.time_units(units, got)
        self.assertGreater(t[1]["start"], got[4][1])      # never before "village" ends

    def test_a_skipped_sentence_stays_dark_between_lit_ones(self):
        units = [unit("1.1", "sentence", "Baba came to the village."),
                 unit("1.2", "sentence", "This sentence was never read aloud by anyone."),
                 unit("1.3", "sentence", "He sat under the neem tree for many years.")]
        got = heard("baba came to the village he sat under the neem tree for many years")
        t = tr.time_units(units, got)
        self.assertEqual([e["passed"] for e in t], [True, False, True])
        self.assertLessEqual(t[0]["end"], t[1]["start"] + 1e-6)
        self.assertLessEqual(t[1]["end"], t[2]["start"] + 1e-6)

    def test_the_title_takes_the_spoken_book_name(self):
        units = [unit("1.1", "title", "Chapter I"), unit("1.2", "sentence", "Baba came to the village and stayed.")]
        got = heard("shree sacharitra chapter one baba came to the village and stayed")
        t = tr.time_units(units, got)
        self.assertEqual(t[0]["start"], got[0][1])

    def test_a_prayer_before_the_title_stays_dark(self):
        units = [unit("1.1", "title", "Chapter I"), unit("1.2", "sentence", "Baba came to the village and stayed.")]
        got = heard("om namo bhagavate namah chapter one baba came to the village and stayed")
        t = tr.time_units(units, got)
        self.assertEqual(t[0]["start"], got[4][1])      # "chapter", not "om"

    def test_the_closing_ends_at_its_last_word(self):
        units = [unit("1.1", "sentence", "Baba came to the village and stayed there."),
                 unit("1.2", "closing", "Bow to Shri Sai - Peace be to all")]
        got = heard("baba came to the village and stayed there bow to shri sai peace be to all "
                    "jai jai sai ram aarti sung after the chapter ends here")
        t = tr.time_units(units, got)
        self.assertTrue(t[1]["passed"])
        all_word = next(g for g in got if g[0] == "all")
        self.assertAlmostEqual(t[1]["end"], all_word[2] + 0.3, places=2)

    def test_a_garbled_closing_still_lights(self):
        units = [unit("1.1", "sentence", "Baba came to the village and stayed there."),
                 unit("1.2", "closing", "Bow to Shri Sai - Peace be to all")]
        got = heard("baba came to the village and stayed there boutishre say peace to all jai")
        self.assertTrue(tr.time_units(units, got)[1]["passed"])

    def test_short_units_need_every_word(self):
        units = [unit("1.1", "sentence", "He will surely attain the supreme."), unit("1.2", "sentence", "Amen!"),
                 unit("1.3", "closing", "Bow to Shri Sai - Peace be to all")]
        got = heard("he will surely attain the supreme amen bow to shri sai peace be to all")
        self.assertTrue(tr.time_units(units, got)[1]["passed"])


class OrderTest(unittest.TestCase):
    def test_longest_rising_run(self):
        pairs = [(0, 1.0), (1, 5.0), (2, 2.0), (3, 3.0), (4, 4.0), (5, 0.5)]
        self.assertEqual(tr.longest_rising(pairs), {0, 2, 3, 4})

    def test_a_unit_out_of_order_goes_dark(self):
        units = [unit("1.1", "sentence", "Baba came to the village."),
                 unit("1.2", "sentence", "He sat under the neem tree."),
                 unit("1.3", "sentence", "Baba came to the village.")]
        got = heard("baba came to the village he sat under the neem tree")
        t = tr.time_units(units, got)
        lit = [e["start"] for e in t if e["passed"]]
        self.assertEqual(lit, sorted(set(lit)))


class WordsTest(unittest.TestCase):
    def test_roman_numerals_in_the_chapter_line(self):
        self.assertEqual(tr.unit_words({"kind": "title", "text": "Chapters XLIII & XLIV"}),
                         ["chapters", "forty", "three", "forty", "four"])
        self.assertEqual(tr.unit_words({"kind": "title", "text": "Chapter I"}), ["chapter", "one"])

    def test_numbers_and_ordinals(self):
        self.assertEqual(tr.words("the 1st day of 1910 and 12 men"), ["the", "first", "day", "of", "1910", "and", "twelve", "men"])

    def test_cost_folds_spelling_toward_sound(self):
        self.assertLess(tr.cost("bowtoshri", "boutishre"), tr.GOOD)
        self.assertLess(tr.cost("sai", "say"), tr.GOOD)
        self.assertGreater(tr.cost("village", "river"), tr.GOOD)


if __name__ == "__main__":
    unittest.main()
