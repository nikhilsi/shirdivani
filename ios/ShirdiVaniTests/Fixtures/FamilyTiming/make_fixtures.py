"""Fixtures for FamilyTimingTests (#694, family voices part 1): what the Swift port of scripts/time_readings.py and
scripts/word_timings.py (ios/ShirdiVani/ShirdiVani/Models/FamilyTiming.swift and Difflib.swift) must give, made by
the Python itself, so the check runs on any Mac, without data/raw.

Writes, next to this file:
- avani-11/: Avani Pandya's chapter XI as the pipeline timed it: the units (data/app/chapters/11.json), the Mac's
  transcript (data/raw/transcripts-copies/avani/11.txt) and the committed timings (data/timings/avani/11.json),
  copied as they are. Left as it is when data/raw or data/app isn't on this Mac.
- cases/<name>/: small made-up chapters for the edge rules: chapter.json, transcript.txt (transcribe.swift's format)
  and expected.json, the timing file that time_readings.time_chapter, then word_timings.time_chapter, make from them
  (pointed at a temporary folder, as compare.py does).
- raises/<name>/: a made-up chapter and transcript on which time_readings.py raises (chapter.json says what); the
  port throws there instead.
- difflib.json: SequenceMatcher's matching blocks and ratio on seeded random sequences of letters and of word ids,
  autojunk on and off, some long enough (200 or more) for its popular-element rule.
- words.json: words(), fold(), cost(), read_heard() and round(x, 2) on picked and seeded random inputs.

Running it again gives the same files. Nothing in data/ is written. With check it writes nothing and says which
fixtures differ from what the pipeline gives today; scripts/tests/test_family_timing_fixtures.py runs that, so a change
to time_readings.py or word_timings.py without new fixtures fails the pipeline's tests.

Usage: python3 -I ios/ShirdiVaniTests/Fixtures/FamilyTiming/make_fixtures.py [check]
"""
import difflib
import json
import random
import shutil
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[3]
sys.path.insert(0, str(REPO / "scripts"))
import time_readings as tr  # noqa: E402
import word_timings as wt  # noqa: E402


# The made-up cases

class Reading:
    """A made-up transcript: words said one after another, each lasting by its length, written as transcribe.swift
    writes a result (its text, then its timings line)."""

    def __init__(self, t=0.5):
        self.t = t
        self.results = []

    def say(self, text, pace=1.0):
        words, tokens = [], []
        for w in text.split():
            d = (0.12 + 0.045 * len(w)) * pace
            tokens.append(f"{w}@{self.t:.2f}-{self.t + d:.2f}")
            words.append(w)
            self.t += d + 0.04 * pace
        self.results.append(" ".join(words) + "\n   timings: " + " ".join(tokens))
        return self

    def pause(self, seconds):
        self.t += seconds
        return self

    def text(self):
        return "en-US audio.wav: " + " ".join(self.results) + "\n"


def unit(key, n, kind, paragraph, text, parts=None):
    u = {"id": f"{key}.{n}", "kind": kind, "paragraph": paragraph, "text": text}
    if parts:
        u["parts"] = parts
    return u


def chapter(key, line, title, units):
    return {"key": key, "order": 1, "title": title, "chapter_line": line,
            "units": [unit(key, i + 1, *u) for i, u in enumerate(units)]}


AARTI = ("Aarti Sai Baba saukhya datara jiva charana rajatali dyava dasa visava bhakta visava aarti Sai Baba "
         "jalauniya ananga swaswarupi rahe danga mumukshu janam davi nija dola Shri Ranga")


def cases():
    """(name, what it checks, chapter, transcript)."""
    out = []

    c = chapter("12", "Chapter XII", "Devotees at Shirdi", [
        ("title", 1, "Chapter XII"),
        ("summary", 2, "Baba's Leelas -- Devotees at Shirdi", ["Baba's Leelas", "Devotees at Shirdi"]),
        ("sentence", 3, "Let us now see how Baba received the devotees who came to Shirdi."),
        ("sentence", 3, "He gave each of them Udi, and sent them home with his blessings."),
        ("closing", 4, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Shri Sai Satcharitra, Chapter 12.").pause(0.8).say("Baba's Leelas, devotees at Shirdi.")
         .pause(0.9).say("Let us now see how Baba received the devotees who came to Shirdi.").pause(0.5)
         .say("He gave each of them Udi and sent them home with his blessings.").pause(0.9)
         .say("Bow to Shri Sai. Peace be to all.").pause(2.5).say(AARTI, pace=1.6).say(AARTI, pace=1.6))
    out.append(("aarti-after-closing", "the book name before the chapter line; the closing line ends just after its "
                "last good word, not at the end of an aarti read after it", c, r.text()))

    c = chapter("7", "Chapter VII", "Kakasaheb and Narayan Maharaj", [
        ("title", 1, "Chapter VII"),
        ("sentence", 2, "Baba lived in the old mosque for many years."),
        ("heading", 3, "* * *"),
        ("heading", 3, "Kakasaheb Dixit"),
        ("sentence", 4, "Kakasaheb came to Shirdi in the year 1909, after he hurt his leg in London."),
        ("heading", 5, "Narayan Maharaj"),
        ("sentence", 6, "Then the saint came from Pune that very day."),
        ("sentence", 6, "Baba welcomed him."),
        ("closing", 7, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Chapter seven.").pause(1.0).say("Baba lived in the old mosque for many years.").pause(1.4)
         .say("Kakasaheb came to Shirdi in the year 1909 after he hurt his leg in London.").pause(1.6)
         .say("ramayana").pause(1.2)
         .say("the saint came from Pune that very day.").pause(0.6).say("Baba welcomed him.").pause(1.0)
         .say("Bow to Shri Sai, peace be to all."))
    out.append(("unheard-headings", "a separator with no words, a heading not read at all and a heading heard "
                "garbled: all dark, sharing out "
                "the time between their lit neighbors; the sentence after the garbled one, its first word not read, "
                "doesn't start on the heading's garbled word, which sounds more like the heading than like its head", c, r.text()))

    c = chapter("15", "Chapter XV", "Narada Kirtan", [
        ("title", 1, "Chapter XV"),
        ("sentence", 2, "Baba liked the Kirtan of Narada, sung with devotion."),
        ("sentence", 2, "Cholkar, a poor clerk, made a vow to offer sugar to Baba."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Om Sai Ram. Om Sai Ram. Shri Sadguru Sainath Maharaj ki jai. Om Shri Ganeshaya namah. "
                       "Om Shri Saraswatyai namah. Om Shri Gurubhyo namah. I bow to Shri Sai Baba with all my heart.")
         .pause(2.0).say("Shri Sai Satcharitra. Chapter fifteen.").pause(1.0)
         .say("Baba liked the Kirtan of Narada sung with devotion.").pause(0.7)
         .say("Cholkar a poor clerk made a vow to offer sugar to Baba.").pause(1.0)
         .say("Bow to Shri Sai, peace be to all."))
    out.append(("own-prayer-first", "a reader's own prayer before the chapter: free words before the first unit; "
                "the chapter line starts at the spoken book name, not in the prayer", c, r.text()))

    c = chapter("20", "Chapter XX", "The Maid's Song", [
        ("title", 1, "Chapter XX"),
        ("sentence", 2, "Das Ganu could not understand one verse of the Isha Upanishad."),
        ("sentence", 2, "Baba said that the maid servant of Kakasaheb would solve his difficulty."),
        ("sentence", 2, "Das Ganu went to Vile Parle and heard her sing."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Chapter twenty.").pause(1.0)
         .say("Das Ganu could not understand one verse of the Isha Upanishad.").pause(0.8)
         .say("Baba said that the maid servant of Kakasaheb would").pause(1.5)
         .say("Baba said that the maid servant of Kakasaheb would solve his difficulty.").pause(0.7)
         .say("Das Ganu went to Vile Parle,").pause(9.5).say("and heard her sing.").pause(1.0)
         .say("Bow to Shri Sai, peace be to all."))
    out.append(("sentence-read-twice", "a sentence started, then read again whole; and a sentence broken by a long "
                "pause, its good words in two clusters more than 8 s apart", c, r.text()))

    c = chapter("3", "Chapter III", "Sai's Sanction", [
        ("title", 1, "Chapter III"),
        ("sentence", 2, "Baba gave his sanction to the work."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    out.append(("empty-transcript", "nothing heard: every unit dark, from 0", c, "en-US audio.wav: \n"))
    out.append(("one-heard-word", "one heard word, the chapter line's first", c,
                "en-US audio.wav: Chapter\n   timings: Chapter@0.40-0.90\n"))

    c = chapter("25", "Chapter XXV", "Damu Anna", [
        ("title", 1, "Chapter XXV"),
        ("sentence", 2, "On the 2nd day, Damu Anna (Kasar) of Ahmednagar came with 25 mangoes."),
        ("sentence", 2, "He was the first of three brothers, and the second son was born in 1909."),
        ("note", 3, "(1) Rs. 25 then was a large sum (the Note)."),
        ("sentence", 4, "Baba ate the mangoes quickly."),
        ("closing", 5, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Chapter 25th.").pause(1.0)
         .say("On the second day Damu Anna of Ahmednagar came with twenty five mangoes.").pause(0.8)
         .say("He was the 1st of 3 brothers and the 2nd son was born in 1909.").pause(0.8)
         .say("One. Rupees twenty five then was a large sum.").pause(0.8)
         .say("Baba ate the mangoes quickly.", pace=0.3).pause(4.0)
         .say("Bow to Shri Sai, peace be to all."))
    out.append(("numbers-and-glosses", "Roman numerals, numbers, ordinals both ways; a gloss in brackets not read; "
                "a note with word times; a sentence read too fast for its words to light one by one", c, r.text()))

    c = chapter("9", "Chapter IX", "Leaving Shirdi", [
        ("title", 1, "Chapter IX"),
        ("sentence", 2, "Tatya Kote Patil wanted to go to the market at Kopergaon."),
        ("sentence", 2, "Baba told him not to hurry, but he went on all the same."),
        ("sentence", 2, "His horse fell into a ditch on the way."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Chapter nine.").pause(1.0)
         .say("Baba told him not to hurry but he went on all the same.").pause(0.8)
         .say("Tatya Kote Patil wanted to go to the market at Kopergaon.").pause(0.8)
         .say("His horse fell into a ditch on the way.").pause(1.0)
         .say("Bow to Shri Sai, peace be to all."))
    out.append(("read-out-of-order", "two sentences read in the wrong order: the one out of place fails the check, "
                "its heard words matching a neighbor better", c, r.text()))

    c = chapter("31", "Chapter XXXI", "Twenty-Five Brothers", [
        ("title", 1, "Chapter XXXI"),
        ("sentence", 2, "This is the story of a large family."),
        ("heading", 3, "Twenty"),
        ("sentence", 4, "Five brothers lived there in peace."),
        ("sentence", 4, "Baba blessed them all, and the family grew."),
        ("closing", 5, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Chapter thirty one.").pause(1.0).say("This is the story of a large family.").pause(1.0)
         .say("25 brothers lived there in peace.").pause(0.8)
         .say("Baba blessed them all, and the family grew.").pause(1.0).say("Bow to Shri Sai, peace be to all."))
    out.append(("rising-starts", "a heard number split across two units: both start at once, and passed starts "
                "must rise, so one goes dark", c, r.text()))

    c = chapter("33", "Chapter XXXIII", "Half Heard", [
        ("title", 1, "Chapter XXXIII"),
        ("sentence", 2, "Baba sat quietly near the fire and watched the devotees come."),
        ("sentence", 2, "Then he rose, walked to the door of the mosque and looked out at the rain."),
        ("sentence", 2, "Baba ate the mangoes quickly."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Chapter thirty three.").pause(1.0)
         .say("Baba sat zoo fog hm the bog and watched um dove come.").pause(1.0)
         .say("Gem pea rows walked fob vat floor of nub mosque bed hooked lout pat the grain.").pause(1.0)
         .say("Baba ate the mangoes quickly.", pace=0.2).pause(4.0).say("Bow to Shri Sai, peace be to all."))
    out.append(("half-heard", "a sentence with under 40% of its words heard well: dark, its own first good word "
                "marking where its span starts; a sentence lit with under half its words placed from hearing, and one "
                "read too fast for its words: both light whole, without word times", c, r.text()))

    filler = ("wordless chants and long humming fill this unexpected opening while the family settles down quietly "
              "before reading begins properly today").split()
    long_text = " ".join(f"{w}{i}" for i, w in enumerate((filler * 40)[:700]))
    c = chapter("40", "Chapter XL", "A Long Gap", [
        ("title", 1, "Chapter XL"),
        ("sentence", 2, "Text nobody reads aloud: " + " ".join(f"silent{i}word" for i in range(640)) + "."),
        ("sentence", 3, "Baba then went to Lendi garden as usual."),
        ("closing", 4, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say(long_text, pace=0.5).pause(1.0).say("Baba then went to Lendi garden as usual.").pause(1.0)
         .say("Bow to Shri Sai, peace be to all."))
    out.append(("too-big-gap", "a stretch too big for the dynamic program (more than 400,000 cells) is left "
                "unmatched, as in the Python", c, r.text()))

    c = chapter("2", "Chapter II", "Two Results", [
        ("title", 1, "Chapter II"),
        ("heading", 2, "The Work"),
        ("sentence", 3, "Hemadpant began to write the Satcharitra."),
        ("closing", 4, "Bow to Shri Sai -- Peace be to all"),
    ])
    r = (Reading().say("Shree Sai Sat charitra chapter II.").pause(1.0).say("The Work.").pause(1.0)
         .say("Hemadpant began to write the Sat charitra.").pause(1.0).say("Bow to Shri Sai, peace be to all."))
    out.append(("book-name-and-merges", "the book name heard in pieces, and words heard split or run together "
                "(one text word to two heard words)", c, r.text()))
    c = chapter("4", "Chapter IV", "A Long Heard Word", [
        ("title", 1, "Chapter IV"),
        ("sentence", 2, "Baba smiled."),
        ("sentence", 2, "He spoke kindly to all who came."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    text = ("en-US audio.wav: Chapter four. Baba smiled. He spoke kindly to all who came.\n   timings: "
            "Chapter@0.50-0.90 four.@0.95-1.30 Babasmiled.@2.00-14.00 He@2.50-3.10 spoke@3.15-3.50 kindly@3.55-3.95 "
            "to@4.00-4.15 all@4.20-4.45 who@4.50-4.70 came.@4.75-5.10 Bow@6.00-6.20 to@6.25-6.35 Shri@6.40-6.70 "
            "Sai,@6.75-7.00 peace@7.10-7.40 be@7.45-7.55 to@7.60-7.70 all.@7.75-8.10\n")
    out.append(("long-heard-word", "a lit sentence of two words heard as one word lasting 12 s, overlapping the next "
                "sentence: no heard word's middle falls inside its time, so it lights whole", c, text))
    return out


def raising_cases():
    """(name, what it checks, chapter, transcript) where time_readings.py raises: the port throws there."""
    c = chapter("5", "Chapter V", "Overlapping Words", [
        ("title", 1, "Chapter V"),
        ("sentence", 2, "He gave the poor twenty"),
        ("sentence", 2, "Nine zero coins were left in his bag."),
        ("closing", 3, "Bow to Shri Sai -- Peace be to all"),
    ])
    text = ("en-US audio.wav: Chapter five. He gave the poor 25,000 coins were left in his bag.\n   timings: "
            "Chapter@0.50-0.90 five.@0.95-1.30 He@2.00-2.20 gave@2.25-2.50 the@2.55-2.70 poor@2.75-3.10 "
            "25,000@3.20-4.10 coins@4.20-4.60 were@4.65-4.85 left@4.90-5.20 in@5.25-5.40 his@5.45-5.65 bag.@5.70-6.10 "
            "Bow@7.00-7.20 to@7.25-7.35 Shri@7.40-7.70 Sai,@7.75-8.00 peace@8.10-8.40 be@8.45-8.55 to@8.60-8.70 "
            "all.@8.75-9.10\n")
    return [("overlapping-words", "one heard 25,000 is three words at the same time; the unit after the lit one "
             "ending on its first word starts unmatched on its last, every pause before it negative, and the "
             "Python's min() over no candidates raises ValueError (5.3)", c, text)]


def time_case(ch, transcript):
    """The timing file the pipeline makes, through its own file functions, in a temporary folder."""
    saved = tr.APP, wt.APP, wt.TIMINGS, wt.TRANSCRIPTS
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        (tmp / "app/chapters").mkdir(parents=True)
        (tmp / "app/chapters" / f"{ch['key']}.json").write_text(json.dumps(ch), encoding="utf-8")
        (tmp / "transcripts/family").mkdir(parents=True)
        (tmp / "transcripts/family" / f"{ch['key']}.txt").write_text(transcript, encoding="utf-8")
        tr.APP = wt.APP = tmp / "app/chapters"
        try:
            tr.time_chapter("family", ch["key"], transcripts=tmp / "transcripts", out=tmp / "timings")
            wt.TIMINGS, wt.TRANSCRIPTS = tmp / "timings", tmp / "transcripts"
            _, doc = wt.time_chapter("family", ch["key"], wt.new_stats())
        finally:
            tr.APP, wt.APP, wt.TIMINGS, wt.TRANSCRIPTS = saved
    return doc


# difflib, words, fold, cost, read_heard, round

def blocks(a, b, autojunk):
    m = difflib.SequenceMatcher(None, a, b, autojunk=autojunk)
    return [list(x) for x in m.get_matching_blocks()], repr(m.ratio())


def difflib_cases(rng):
    out = []
    for n in range(160):
        alphabet = rng.choice(["ab", "abc", "abcdeh", "aeiouksnrt", "aaaaabbbcdefghij"])
        la = rng.choice([0, 1, 3, 8, 15, 30, 60, 220, 260, 400]) if n % 4 else rng.randint(0, 12)
        lb = rng.choice([0, 1, 3, 8, 15, 30, 60, 200, 250, 401]) if n % 3 else rng.randint(0, 12)
        a = "".join(rng.choice(alphabet) for _ in range(la))
        b = "".join(rng.choice(alphabet) for _ in range(lb))
        if n % 5 == 0 and a:
            b = b[: lb // 2] + a[: la // 2] + b[lb // 2:]        # a long shared run
        aj = n % 2 == 0
        bl, ratio = blocks(a, b, aj)
        out.append({"kind": "letters", "a": a, "b": b, "autojunk": aj, "blocks": bl, "ratio": ratio})
    for n in range(60):
        vocab = rng.choice([3, 10, 40, 400])
        la = rng.choice([0, 2, 20, 120, 300, 600])
        lb = rng.choice([0, 2, 20, 199, 200, 350, 600])
        # Zipf-like, so a few ids are common enough to be popular
        a = [min(int(rng.paretovariate(1.2)) - 1, vocab - 1) for _ in range(la)]
        b = [min(int(rng.paretovariate(1.2)) - 1, vocab - 1) for _ in range(lb)]
        if n % 3 == 0 and a:
            b = b[: lb // 3] + a[la // 4: la // 2] + b[lb // 3:]
        aj = n % 2 == 1
        bl, ratio = blocks(a, b, aj)
        out.append({"kind": "ids", "a": a, "b": b, "autojunk": aj, "blocks": bl, "ratio": ratio})
    return out


def words_cases(rng):
    texts = ["Chapter XXV", "Chapters XVI & XVII", "Chapter XLIII and XLIV", "Chapter I", "Chapter C", "CIVIL MIX IC",
             "IIII VX X1 XI's xi", "the 25th of May, 1909", "first second third twentieth fiftieth twenty-first",
             "(1) (2nd) 3rd 4th 11th 21st 99th 100th 1ST 22ND", "007 0 00 000 099 100 12345678901234567890123",
             "don't Baba’s ‘Sai’ rock'n'roll o'clock5 90's 'tis ' '' x'",
             "café naïve Sāī résumé é Ⅻ ٣٤ ½ ²", "Rs. 25 -- & - ... (Sagun) [Nirgun]", "", "   ", "---",
             "Shri Sai Satcharitra", "SHRI SAI", "MCMIX MMXXVI", "LXXXVIII XC XCIX"]
    words = [{"text": t, "romans": r, "words": tr.words(t, romans=r)} for t in texts for r in (False, True)]
    folds = ["shirdi", "phala", "kakasaheb", "ckq", "zwy", "eeoo", "eee", "oooo", "hh", "hhh", "ahh", "shh", "thhe",
             "sai's", "boutishre", "chhota", "bhakti", "who", "why", "yy", "aabbcc", "x", "h"]
    folds += ["".join(rng.choice("aeiouhshpckcqzwy'") for _ in range(rng.randint(1, 9))) for _ in range(120)]
    fold = [{"word": w, "fold": tr.fold(w)} for w in folds]
    pairs = [("sai", "sai"), ("sai", "say"), ("shirdi", "sirdi"), ("satcharitra", "sacharita"), ("bow", "boutishre"),
             ("peace", "pees"), ("chapter", "chapters"), ("a", "b"), ("kakasaheb", "kakasahebdixit")]
    long_b = "".join(tr.words("Text nobody reads aloud for a very long while, " * 6))
    pairs += [("text", long_b), ("nobody", long_b), ("aloud", long_b), (long_b, "while"), (long_b, long_b[:-1])]
    for _ in range(120):
        a = "".join(rng.choice("abcdehiknorstuy'") for _ in range(rng.randint(1, 12)))
        b = "".join(rng.choice("abcdehiknorstuy'") for _ in range(rng.randint(1, 12)))
        pairs.append((a, b))
    cost = [{"a": a, "b": b, "cost": repr(tr.cost(a, b))} for a, b in pairs]
    transcripts = ["a@1-2b@3-4", "x@@1.5-2", "Sai,@4.32-4.98 Sri@2.10-4.32", "@1-2", "w@1.-2", "w@1.5-2.5.7",
                   "w@1.5x-2", "foo@1-2@3-4", "é@1-2 naïve@1.00-2.00 Baba’s@1-2", "two@٣-٤ three@1.٥-2",
                   "w@1-2 v@3-4\tu@5-6\nt@7-8 s@9-10", "w@99999999999999999999-1",
                   "b@5-6 a@1-2 c@1-3 d@1-2.5 e@0.5-9", "Chapter@0.96-1.74 11@1.74-2.10 XXV@2.10-2.50",
                   "en-US audio.wav: plain words@here\n   timings: plain@0.10-0.20 words@here@0.20-0.30",
                   "rock'n'roll@1-2 don't@2-3 25th@3-4 first@4-5", "nothing at all", ""]
    heard = []
    with tempfile.TemporaryDirectory() as tmp:
        for t in transcripts:
            p = Path(tmp) / "t.txt"
            p.write_text(t, encoding="utf-8")
            heard.append({"transcript": t, "heard": [[w, repr(s), repr(e)] for w, s, e in tr.read_heard(p)]})
    xs = [k / 8 for k in range(0, 400)] + [rng.uniform(0, 3000) for _ in range(300)]
    xs += [round(rng.uniform(0, 3000), 2) + rng.choice([0.005, -0.005, 0.0049999, 0.0050001]) for _ in range(300)]
    xs += [-0.001, -0.005, 0.0, 2.675, 1.005]
    rounds = [[repr(x), repr(round(x, 2))] for x in xs]
    return {"words": words, "fold": fold, "cost": cost, "read_heard": heard, "round": rounds}


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def write_lines(path, value):
    """A list, or a dict of lists, with one item per line."""
    def items(xs):
        return "[\n" + ",\n".join(json.dumps(x, ensure_ascii=False) for x in xs) + "\n]"
    if isinstance(value, list):
        text = items(value)
    else:
        text = "{\n" + ",\n".join(f"{json.dumps(k)}: {items(v)}" for k, v in value.items()) + "\n}"
    path.write_text(text + "\n", encoding="utf-8")


def write_all(out, quiet=False):
    """Every fixture, written under out."""
    app, raw = tr.APP / "11.json", tr.TRANSCRIPTS / "avani/11.txt"
    if app.exists() and raw.exists():
        (out / "avani-11").mkdir(parents=True, exist_ok=True)
        shutil.copyfile(app, out / "avani-11/chapter.json")
        shutil.copyfile(raw, out / "avani-11/transcript.txt")
        shutil.copyfile(tr.TIMINGS / "avani/11.json", out / "avani-11/expected.json")
    elif not quiet:
        print("data/app or data/raw isn't here: avani-11 left as it is")
    for name, what, ch, transcript in cases():
        d = out / "cases" / name
        d.mkdir(parents=True, exist_ok=True)
        write_json(d / "chapter.json", {**ch, "about": what})
        (d / "transcript.txt").write_text(transcript, encoding="utf-8")
        doc = time_case(ch, transcript)
        (d / "expected.json").write_text(wt.dumps(doc), encoding="utf-8")
        lit = sum(e["passed"] for e in doc["timings"])
        timed = sum("words" in e for e in doc["timings"])
        if not quiet:
            print(f"{name:22} {lit}/{len(doc['timings'])} lit, {timed} with word times: {what}")
    for name, what, ch, transcript in raising_cases():
        d = out / "raises" / name
        d.mkdir(parents=True, exist_ok=True)
        try:
            time_case(ch, transcript)
        except ValueError as e:
            write_json(d / "chapter.json", {**ch, "about": what, "raises": f"ValueError: {e}"})
            (d / "transcript.txt").write_text(transcript, encoding="utf-8")
            if not quiet:
                print(f"{name:22} raises ValueError: {what}")
        else:
            raise SystemExit(f"{name}: expected time_readings.py to raise")
    rng = random.Random(694)
    write_lines(out / "difflib.json", difflib_cases(rng))
    write_lines(out / "words.json", words_cases(rng))


def stale():
    """The fixtures that differ from what the pipeline gives today (avani-11 only when data/raw is here), and any
    that are missing or extra."""
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        write_all(tmp, quiet=True)
        made = {p.relative_to(tmp) for p in tmp.rglob("*") if p.is_file()}
        kept = {p.relative_to(HERE) for p in HERE.rglob("*") if p.is_file() and p.suffix in (".json", ".txt")}
        if not (tmp / "avani-11").exists():
            kept = {p for p in kept if p.parts[0] != "avani-11"}
        return sorted(str(p) for p in made ^ kept) + \
            sorted(str(p) for p in made & kept if (tmp / p).read_bytes() != (HERE / p).read_bytes())


def main():
    if sys.argv[1:] == ["check"]:
        differ = stale()
        if differ:
            raise SystemExit("stale; run make_fixtures.py again: " + ", ".join(differ))
        print("the fixtures are what the pipeline gives")
    else:
        write_all(HERE)


if __name__ == "__main__":
    main()
