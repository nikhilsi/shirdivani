"""The family timing fixtures (#694) are what the pipeline gives today.

ios/ShirdiVaniTests/Fixtures/FamilyTiming holds what time_readings.py and word_timings.py give on small made-up
chapters, and on difflib, words, fold, cost, read_heard and round, for the Swift port's tests (FamilyTimingTests). A
change to the pipeline without new fixtures would leave the port checked against old answers, so this fails until
make_fixtures.py there is run again (family timing review, finding 5).
"""
import importlib.util
import unittest
from pathlib import Path

GENERATOR = Path(__file__).resolve().parents[2] / "ios/ShirdiVaniTests/Fixtures/FamilyTiming/make_fixtures.py"


class FamilyTimingFixturesTest(unittest.TestCase):
    def test_fixtures_are_current(self):
        spec = importlib.util.spec_from_file_location("make_fixtures", GENERATOR)
        mf = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mf)
        self.assertEqual(mf.stale(), [], f"run python3 -I {GENERATOR.relative_to(GENERATOR.parents[4])}")


if __name__ == "__main__":
    unittest.main()
