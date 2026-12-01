"""Tests for scripts/textlib.py: the sentence splitter, corrections, and the page parser.

The splitter cases are real passages from saibaba.org's pages. The parser tests need the pages
in data/raw/text/pages/ (scripts/fetch_text.py) and are skipped without them.

Run: python3 -m unittest discover -s scripts/tests
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import textlib  # noqa: E402

HAVE_PAGES = (textlib.PAGES_DIR / "sai1.html").exists()


class SplitterTest(unittest.TestCase):
    def split(self, text):
        return textlib.split_sentences(text)

    def assertOne(self, text):
        self.assertEqual(self.split(text), [text])

    def test_titles_before_names(self):
        self.assertOne("It was therefore, composed and supplied by an able and worthy devotee of Sai Baba, "
                       "Mr. B.V. Deo (Retired Mamlatdar) of Thana.")
        self.assertOne("Dr. Pandit accompanied him to the Masjid.")
        self.assertOne("On the recommendation of Sai Baba, Messrs. Bapusaheb Jog and Kakasaheb Dixit came.")

    def test_rupees_and_numbers(self):
        self.assertOne("He was willing to pay me the sum of Rs. 40,000/- in four instalments.")
        self.assertEqual(self.split("He got one on Rs.15/- p.m. Then he steadily got promotions."),
                         ["He got one on Rs.15/- p.m.", "Then he steadily got promotions."])

    def test_numbered_list_stays_in_its_sentence(self):
        self.assertOne("Stories of (1) V.H. Thakur (2) Anantrao Patankar and (3) Pandharpur Pleader.")
        self.assertOne("Towards the end of this Chapter three cases are cited in footnotes: "
                       "1. Madhavrao Deshpande suffered from Piles.")
        self.assertOne("3. Nanasaheb Chandorkar also once suffered from intense stomach-pain.")

    def test_viz_ie_etc(self):
        self.assertOne("It was the firm conviction of Baba that Knowledge is not possible, unless there is the prior "
                       "act of grinding of all our impulses, desires, sins; and of the three gunas, viz. Sattva, Raja "
                       "and Tama; and the Ahamkara.")
        self.assertOne('He always said, "Allah Malik" i.e. God is the sole Proprietor.')
        self.assertEqual(self.split("This is open to all the four varnas (Brahmins, etc.). The other Sadhanas are hard."),
                         ["This is open to all the four varnas (Brahmins, etc.).", "The other Sadhanas are hard."])

    def test_chapter_number_ends_a_sentence(self):
        self.assertEqual(self.split("This was already described in Chapter 28. When Megha died, all the villagers came."),
                         ["This was already described in Chapter 28.", "When Megha died, all the villagers came."])

    def test_time_and_era(self):
        self.assertEqual(self.split("Baba fell down at about 10 P.M. His breathing stopped."),
                         ["Baba fell down at about 10 P.M.", "His breathing stopped."])
        self.assertOne("In 1916 A.D. I retired from Government Service.")
        self.assertOne('"It was sometime after 1910 A.D. that I went, one fine morning, to the Masjid in Shirdi."')

    def test_no_as_abbreviation_and_as_answer(self):
        self.assertEqual(self.split("We now come to the last Chapter (No. 52 in the original). In this Hemadpant gave "
                                    "his concluding remarks."),
                         ["We now come to the last Chapter (No. 52 in the original).",
                          "In this Hemadpant gave his concluding remarks."])
        self.assertEqual(self.split("Were they able to stay there longer? No. Nobody could go there of his own accord."),
                         ["Were they able to stay there longer?", "No.", "Nobody could go there of his own accord."])

    def test_quotes_split_per_sentence(self):
        text = ('Baba got wild and started abusing them saying, "Ladies, are you gone mad? Whose father\'s property '
                'are you looting away? Have I borrowed any wheat from you?"')
        self.assertEqual(self.split(text), [
            'Baba got wild and started abusing them saying, "Ladies, are you gone mad?',
            "Whose father's property are you looting away?",
            'Have I borrowed any wheat from you?"',
        ])
        self.assertEqual(self.split("He lived on alms!’ Some people who had come there thought likewise."),
                         ["He lived on alms!’", "Some people who had come there thought likewise."])
        self.assertEqual(self.split('"Do not disappoint me." Sai Baba then asked him.'),
                         ['"Do not disappoint me."', "Sai Baba then asked him."])

    def test_lowercase_after_period_is_not_a_break(self):
        self.assertOne("He hinted as it were. and went away.")

    def test_initials(self):
        self.assertOne("R.B. Sathe married second time.")
        self.assertOne("Professor G.G. Narke, M.A. of the College of Engineering, wrote it.")


class CorrectionsTest(unittest.TestCase):
    def test_applies_once(self):
        paras = [("sentence", "Four bold women, fro m the crowd, forced their way up.")]
        fixes = [{"chapter": "1", "page": "fro m", "fixed": "from", "reason": "word broken"}]
        out, applied = textlib.apply_corrections("1", paras, fixes)
        self.assertEqual(out[0][1], "Four bold women, from the crowd, forced their way up.")
        self.assertEqual(applied, [0])

    def test_rejects_missing_or_repeated(self):
        paras = [("sentence", "the the the")]
        with self.assertRaises(ValueError):
            textlib.apply_corrections("1", paras, [{"chapter": "1", "page": "the", "fixed": "a", "reason": "x"}])
        with self.assertRaises(ValueError):
            textlib.apply_corrections("1", paras, [{"chapter": "1", "page": "nowhere", "fixed": "a", "reason": "x"}])

    def test_other_chapters_untouched(self):
        paras = [("sentence", "fro m")]
        out, applied = textlib.apply_corrections("2", paras, [{"chapter": "1", "page": "fro m", "fixed": "from", "reason": "x"}])
        self.assertEqual(out[0][1], "fro m")
        self.assertEqual(applied, [])


class DisplayPartsTest(unittest.TestCase):
    """Summaries and closing lines split into one part per line (reader review finding 7)."""

    def test_spaced_hyphen_and_double_hyphen_both_break(self):
        self.assertEqual(textlib.display_parts("Bow to Shri Sai - Peace be to all"), ["Bow to Shri Sai", "Peace be to all"])
        self.assertEqual(textlib.display_parts("Bow to Shri Sai-- Peace be to all"), ["Bow to Shri Sai", "Peace be to all"])
        self.assertEqual(textlib.display_parts("Sai, as Sagun Brahman -- Dr. Pandit's Worship -- Haji Sidik Falke --Control over the Elements"),
                         ["Sai, as Sagun Brahman", "Dr. Pandit's Worship", "Haji Sidik Falke", "Control over the Elements"])

    def test_compound_words_stay_whole(self):
        parts = textlib.display_parts("Baba’s Stories as Beacon - Light - His Motherly Love - His sweet and Nectar - like Words.")
        self.assertEqual(parts, ["Baba’s Stories as Beacon-Light", "His Motherly Love", "His sweet and Nectar-like Words."])
        self.assertIn("Baba’s Return with Chand Patil’s Marriage-party",
                      textlib.display_parts("Baba’s Return with Chand Patil’s Marriage - party - Welcomed and Addressed as \"Sai\""))
        self.assertEqual(textlib.display_parts("Rama-Navami Festival"), ["Rama-Navami Festival"])

    def test_unspaced_breaks_and_numbered_stories(self):
        self.assertEqual(textlib.display_parts("Importance of Human Birth-Sai Baba Begging Food - Bayajabai's Service")[:2],
                         ["Importance of Human Birth", "Sai Baba Begging Food"])
        self.assertEqual(textlib.display_parts("Stories of (1) V.H. Thakur (2) Anantrao Patankar and (3) Pandharpur Pleader."),
                         ["Stories of (1) V.H. Thakur", "(2) Anantrao Patankar and", "(3) Pandharpur Pleader."])
        self.assertEqual(textlib.display_parts("Sai Leelas - Experience of (1) Kaka Mahajani - (2) Dhumal Pleader"),
                         ["Sai Leelas", "Experience of (1) Kaka Mahajani", "(2) Dhumal Pleader"])

    def test_a_summary_without_breaks_is_one_part(self):
        self.assertEqual(textlib.display_parts("How Hemadpant was Accepted and Blessed"), ["How Hemadpant was Accepted and Blessed"])


class ReadingsTest(unittest.TestCase):
    def test_forty_eight_readings_in_order(self):
        keys = [k for k, _ in textlib.readings()]
        self.assertEqual(len(keys), 48)
        self.assertEqual(keys[15:17], ["16-17", "18-19"])
        self.assertIn("43-44", keys)
        self.assertNotIn("17", keys)
        self.assertEqual(keys[-1], "E")
        self.assertEqual(dict(textlib.readings())["43-44"], "sai43_44")


@unittest.skipUnless(HAVE_PAGES, "run scripts/fetch_text.py first")
class ParserTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.structure = textlib.load_json(textlib.STRUCTURE)
        cls.corrections = textlib.load_json(textlib.CORRECTIONS)["corrections"]

    def units(self, key):
        return textlib.chapter_units(key, dict(textlib.readings())[key], self.structure, self.corrections)[0]

    def test_chapter_1(self):
        units = self.units("1")
        self.assertEqual((units[0]["kind"], units[0]["text"]), ("title", "Chapter I"))
        self.assertEqual(units[1]["kind"], "summary")
        self.assertTrue(units[2]["text"].startswith("According to the ancient"))  # the drop cap joined
        self.assertIn(("heading", "Philosophical Significance of Grinding"), [(u["kind"], u["text"]) for u in units])
        self.assertEqual(units[-1]["kind"], "closing")
        self.assertIn("Four bold women, from the crowd", " ".join(u["text"] for u in units))
        self.assertEqual([u["id"] for u in units[:3]], ["1.1", "1.2", "1.3"])

    def test_book_header_dropped(self):
        for key in ("1", "20", "25"):
            self.assertTrue(self.units(key)[0]["text"].startswith("Chapter"), key)
        self.assertEqual(self.units("E")[0]["text"], "Epilogue")

    def test_notes(self):
        self.assertEqual(self.units("8")[-1]["kind"], "note")       # the footnote after the closing line
        self.assertTrue(any(u["kind"] == "note" and u["text"].startswith("Note--(1) Mhalsapati") for u in self.units("7")))
        self.assertTrue(any(u["kind"] == "note" for u in self.units("25")))

    def test_two_paragraph_summary_and_plain_headings(self):
        summaries = [u["text"] for u in self.units("28") if u["kind"] == "summary"]
        self.assertEqual(summaries, ["Sparrows Drawn To Shirdi", "(1) Lakhamichand - (2) Burhanpore Lady - (3) Megha"])
        headings = [u["text"] for u in self.units("25") if u["kind"] == "heading"]
        self.assertIn("(2) Grain-Dealing", headings)

    def test_closing_line_variants(self):
        self.assertEqual(self.units("48")[-1]["text"], "Bow to Shri Sai - Peace be to all")  # "Shri sai" on the page
        self.assertEqual(self.units("7")[-1]["text"], "Bow to Shri Sai -- Peace be to all")   # "Bow it" on the page
        self.assertEqual(self.units("23")[-1]["kind"], "closing")                              # not italic on the page


if __name__ == "__main__":
    unittest.main()
