"""Tests for the word timings (scripts/word_timings.py, #716)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import time_readings as tr  # noqa: E402
import word_timings as wt  # noqa: E402


def heard(text, start=0.0, step=0.5, skip=()):
    """Words heard one every `step` seconds, normalized the way read_heard normalizes. Words at the indexes in
    `skip` aren't heard (time still passes)."""
    out, t = [], start
    for i, w in enumerate(text.split()):
        if i not in skip:
            for k in tr.words(w):
                out.append((k, round(t, 2), round(t + step * 0.8, 2)))
        t += step
    return out


class DisplayWordsTest(unittest.TestCase):
    def test_pieces_with_a_letter_or_digit(self):
        self.assertEqual(wt.display_words("Baba - the Fakir -- came: :- & went."),
                         ["Baba", "the", "Fakir", "came:", "went."])

    def test_hyphens_numbers_apostrophes_brackets_quotes(self):
        text = "In 1916 (or so) the court-yard of Baba's 'Masjid' saw (1) Mhalsapati and (2) \"Shama\"."
        self.assertEqual(wt.display_words(text),
                         ["In", "1916", "(or", "so)", "the", "court-yard", "of", "Baba's", "'Masjid'", "saw", "(1)",
                          "Mhalsapati", "and", "(2)", "\"Shama\"."])

    def test_lone_marks_are_not_words(self):
        self.assertEqual(wt.display_words("( \" , ; ! . ? -"), [])

    def test_in_brackets(self):
        self.assertEqual(wt.in_brackets("the manifested (Sagun Brahman) Sai, (1) the"),
                         [False, False, True, True, False, True, False])


class PlaceTest(unittest.TestCase):
    def test_every_word_heard(self):
        text = "Baba sat under the neem tree."
        words = wt.display_words(text)
        got = heard(text, start=10.0)
        out, why, placed = wt.time_entry(words, 10.0, 13.0, got, [g[1] for g in got])
        self.assertIsNone(why)
        self.assertEqual(out, [10.0, 10.5, 11.0, 11.5, 12.0, 12.5])
        self.assertEqual(placed, [1, 2, 3, 4, 5])

    def test_an_unheard_word_goes_between_its_neighbors_by_length(self):
        text = "Baba sat under the neem tree."
        words = wt.display_words(text)
        got = heard(text, start=10.0, skip={3})          # "the" not heard
        out, why, placed = wt.time_entry(words, 10.0, 13.0, got, [g[1] for g in got])
        self.assertIsNone(why)
        self.assertNotIn(3, placed)
        self.assertTrue(out[2] < out[3] < out[4])
        # "under" (5 letters) gets 5/8 of the time between "under" and "neem", "the" the rest
        self.assertAlmostEqual(out[3], 11.0 + 1.0 * 5 / 8)

    def test_too_few_heard_lights_whole(self):
        text = "Baba sat under the neem tree."
        words = wt.display_words(text)
        got = heard(text, start=10.0, skip={1, 2, 3, 4})
        out, why, _ = wt.time_entry(words, 10.0, 13.0, got, [g[1] for g in got])
        self.assertIsNone(out)
        self.assertEqual(why, "too_few")

    def test_too_short_lights_whole(self):
        text = "Baba sat under the neem tree."
        words = wt.display_words(text)
        got = heard(text, start=10.0, step=0.1)
        out, why, _ = wt.time_entry(words, 10.0, 10.6, got, [g[1] for g in got])   # 6 words need 0.9 s
        self.assertIsNone(out)
        self.assertEqual(why, "too_short")

    def test_crowded_words_each_stay_lit_long_enough(self):
        starts = wt.spread([0.0, 0.05, 0.1, 0.12, 2.0], end=2.1)
        gaps = [b - a for a, b in zip(starts, starts[1:])] + [2.1 - starts[-1]]
        self.assertEqual(starts[0], 0.0)
        self.assertTrue(all(g >= wt.MIN_WORD - 1e-9 for g in gaps))

    def test_two_words_on_one_heard_word_the_second_is_unheard(self):
        words = ["over", "come"]
        got = [("overcome", 5.0, 5.6)]
        self.assertEqual(wt.match_words(words, got)[1], None)

    def test_words_heard_at_one_instant_count_once(self):
        words = wt.display_words("Baba sat down")
        got = [("baba", 1.0, 1.3), ("sat", 1.5, 1.7), ("down", 1.5, 1.7)]
        out, heard_n, placed = wt.place_words(words, wt.match_words(words, got), 1.0, 3.0)
        self.assertEqual(placed, [1])
        self.assertEqual(heard_n, 1)

    def test_a_hyphened_word_starts_where_its_first_part_was_heard(self):
        words = wt.display_words("the court-yard was")
        got = [("the", 0.0, 0.2), ("court", 0.4, 0.6), ("yard", 0.7, 0.9), ("was", 1.0, 1.2)]
        self.assertEqual(wt.match_words(words, got), [0.0, 0.4, 1.0])

    def test_inline_words_layout(self):
        doc = {"voice": "v", "timings": [{"id": "1.1", "start": 0.0, "end": 1.0, "passed": True, "words": [0.5, 0.75]},
                                         {"id": "1.2", "start": 1.0, "end": 2.0, "passed": False}]}
        text = wt.dumps(doc)
        self.assertIn('"words": [0.5, 0.75]', text)
        import json
        self.assertEqual(json.loads(text), doc)


if __name__ == "__main__":
    unittest.main()
