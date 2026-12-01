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
        for k in tr.words(w) or [w]:          # normalized the way read_heard normalizes
            out.append((k, round(t, 2), round(t + step * 0.8, 2)))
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


class ReviewFindingsTest(unittest.TestCase):
    """The timings review of Dec 1, 2026 (docs/reviews/2026-12-01-timings-review.md)."""

    def test_a_paraphrased_dark_unit_gets_its_own_span(self):
        # Finding 1: the reader says the middle sentence differently. It stays dark, the sentence
        # before it ends at its own last word. The dark one gets a span of its own.
        units = [unit("1.1", "sentence", "Baba came to the village."),
                 unit("1.2", "sentence", "Xqzv pfrt wlkm zzyx vbnq qwrt."),
                 unit("1.3", "sentence", "He sat under the neem tree for many years.")]
        got = heard("baba came to the village one morning he walked about the lanes slowly "
                    "he sat under the neem tree for many years")
        t = tr.time_units(units, got)
        self.assertEqual([e["passed"] for e in t], [True, False, True])
        village = next(g for g in got if g[0] == "village")
        self.assertAlmostEqual(t[0]["end"], village[2] + tr.TAIL, places=2)
        self.assertGreater(t[1]["end"] - t[1]["start"], 2.0)
        self.assertLessEqual(t[1]["end"], t[2]["start"] + 1e-6)

    def test_an_added_passage_before_the_closing_stays_dark(self):
        # Finding 2: the reader sings an aarti before the closing line, and its last "amen" must not
        # pull the sentence before it across the whole aarti.
        units = [unit("E.1", "sentence", "May all be happy and peaceful in the world amen"),
                 unit("E.2", "closing", "Bow to Shri Sai - Peace be to all")]
        aarti = " ".join(["jai sai ram aarti kariye"] * 12) + " amen"
        got = heard("may all be happy and peaceful in the world " + aarti + " bow to shri sai peace be to all")
        t = tr.time_units(units, got)
        world = next(g for g in got if g[0] == "world")
        self.assertTrue(t[0]["passed"])
        self.assertLess(t[0]["end"], world[2] + 1.0)
        self.assertTrue(t[1]["passed"])
        self.assertGreater(t[1]["start"], got[-8][1] - 0.01)

    def test_a_start_after_unmatched_head_words_follows_the_longest_pause(self):
        # Finding 3: the previous sentence ends with a name the recognizer misses. The next one starts
        # with words it misses too. The start goes after the pause, not onto the name.
        units = [unit("1.1", "sentence", "Then he bowed before the Xqzvpfrt."),
                 unit("1.2", "sentence", "Wlkm Zzyx went to the river and sat down there.")]
        got = heard("then he bowed before the murti mumble went to the river and sat down there", gaps={6: 1.2})
        t = tr.time_units(units, got)
        self.assertTrue(t[1]["passed"])
        self.assertEqual(t[1]["start"], got[6][1])          # "mumble", after the pause

    def test_ordinal_chapter_lines_light(self):
        for spoken, line in (("chapter 25th", "Chapter XXV"), ("chapter second", "Chapter II")):
            units = [unit("1.1", "title", line), unit("1.2", "sentence", "Baba came to the village and stayed.")]
            got = heard(spoken + " baba came to the village and stayed")
            self.assertTrue(tr.time_units(units, got)[0]["passed"], spoken)

    def test_one_heard_word_counts_once(self):
        # Finding 6: one heard word matched to three text words is one word of credit, not three.
        units = [unit("1.1", "sentence", "Baba came to the village and stayed there long."),
                 unit("1.2", "sentence", "Stick quietly beta gamma delta epsilon zeta."),
                 unit("1.3", "sentence", "He sat under the neem tree for many years.")]
        got = heard("baba came to the village and stayed there long stickquietlybeta "
                    "he sat under the neem tree for many years")
        self.assertFalse(tr.time_units(units, got)[1]["passed"])

    def test_a_two_word_unit_lights_with_one_good_word(self):
        units = [unit("1.1", "sentence", "He will surely attain the supreme."), unit("1.2", "sentence", "Amen Hari!"),
                 unit("1.3", "closing", "Bow to Shri Sai - Peace be to all")]
        got = heard("he will surely attain the supreme amen bow to shri sai peace be to all")
        self.assertTrue(tr.time_units(units, got)[1]["passed"])

    def test_a_garbled_closing_passes_at_its_lower_bar(self):
        units = [unit("1.1", "sentence", "Baba came to the village and stayed there."),
                 unit("1.2", "closing", "Bow to Shri Sai - Peace be to all")]
        got = heard("baba came to the village and stayed there powders resign peace to all")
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
        # Ordinals become cardinals on both sides (timings review finding 4).
        self.assertEqual(tr.words("the 1st day of 1910 and 12 men"), ["the", "one", "day", "of", "1910", "and", "twelve", "men"])
        self.assertEqual(tr.words("chapter 25th"), ["chapter", "twenty", "five"])
        self.assertEqual(tr.words("chapter second"), ["chapter", "two"])
        self.assertEqual(tr.words("(1) first"), ["one", "one"])

    def test_cost_folds_spelling_toward_sound(self):
        self.assertLess(tr.cost("bowtoshri", "boutishre"), tr.GOOD)
        self.assertLess(tr.cost("sai", "say"), tr.GOOD)
        self.assertGreater(tr.cost("village", "river"), tr.GOOD)


if __name__ == "__main__":
    unittest.main()
