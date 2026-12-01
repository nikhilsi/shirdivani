"""Correct the text to the wording the readers share (spec 4.1, steps 3 to 6; step 1 #677).

The six voices read one edition that differs from saibaba.org's pages in many single words
("a small mattress" where the page has "a small beautiful bed"). For each chapter this aligns
every voice's transcript with the page, word by word, and collects the places where a voice says
something else. Where at least five voices say the same other thing, the text takes their wording.

A shared difference is applied only when it is a change of words a recognizer would spell
right: every heard word is an English word. It is left alone when it is only spelling
("humour" heard as "humor", "to-day" as "today") or numbers ("3" for "three"). Shared differences
with a word that isn't in the dictionary (usually a name the recognizer mishears the same way)
and differences two to four voices share go to data/text/readers-review.json for a by-ear check.

The changes go into data/text/corrections.json with the reason "readers' wording (n of m
voices)". A run replaces the entries an earlier run wrote and keeps every other entry.

Usage: python3 -I scripts/readers_wording.py [--transcripts DIR] [chapter ...]
"""
import argparse
import difflib
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import textlib  # noqa: E402

TRANSCRIPTS = textlib.REPO / "data/raw/transcripts"
REVIEW = textlib.REPO / "data/text/readers-review.json"
VOICES = ["avani", "nergish", "deodhar", "omsai", "saianand", "surekha"]
REASON = "readers' wording"
AGREE = 5          # voices that must say the same thing (spec 4.1)
MAX_SPAN = 12      # longer differences are skipped or added passages, not wording
_WORD = re.compile(r"[A-Za-z0-9]+(?:'[A-Za-z]+)?")
_ONES = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".split()
_TENS = "_ _ twenty thirty forty fifty sixty seventy eighty ninety".split()


def number_words(n):
    if n < 20:
        return [_ONES[n]]
    if n < 100:
        return [_TENS[n // 10]] + ([_ONES[n % 10]] if n % 10 else [])
    return [str(n)]


def norm_tokens(text):
    """Lowercase words with apostrophes kept inside them, numbers under 100 spelled out."""
    out = []
    for w in _WORD.findall(text.replace("’", "'").replace("‘", "'")):
        w = w.lower()
        out.extend(number_words(int(w)) if w.isdigit() and int(w) < 100 else [w])
    return out


def page_tokens(paras):
    """Every word of the chapter's paragraphs: (normalized word, paragraph index, start, end)."""
    toks = []
    for p, (_, text) in enumerate(paras):
        for m in _WORD.finditer(text):
            for w in norm_tokens(m.group(0)):
                toks.append((w, p, m.start(), m.end()))
    return toks


def heard(voice, key, folder):
    parts = sorted(folder.glob(f"{voice}/{key}.txt")) or sorted(folder.glob(f"{voice}/{key}_p*.txt"))
    if not parts:
        return None
    words = []
    for part in parts:
        words += re.findall(r"(\S+)@[\d.]+-[\d.]+", part.read_text(encoding="utf-8"))
    return norm_tokens(" ".join(words))


_DICT = None


def english(word):
    global _DICT
    if _DICT is None:
        _DICT = {w.strip().lower() for w in open("/usr/share/dict/words", encoding="utf-8")}
        _DICT |= {"a", "i", "he'd", "he's", "it's", "i'm", "don't", "didn't", "baba's", "sai"}
    if word in _DICT or any(c.isdigit() for c in word):
        return True
    for suffix in ("'s", "s", "es", "ed", "d", "ing", "ly", "er", "est"):
        if word.endswith(suffix) and word[: -len(suffix)] in _DICT:
            return True
    return False


def spelling_only(page, said):
    """True when the two differ only in spelling, hyphens or joined words."""
    def fold(words):
        s = "".join(words)
        for a, b in (("our", "or"), ("ise", "ize"), ("yse", "yze"), ("isation", "ization"), ("tre", "ter"),
                     ("lled", "led"), ("lling", "ling"), ("ogue", "og"), ("ence", "ense"), ("mme", "m")):
            s = s.replace(a, b)
        return s
    return fold(page) == fold(said)


def sound(words):
    """A rough sound key: what a recognizer mishears sounds like the word that was said."""
    s = "".join(words).lower()
    for a, b in (("ph", "f"), ("ck", "k"), ("q", "k"), ("c", "k"), ("z", "s"), ("w", "v"), ("y", "i"), ("dh", "d"), ("th", "t")):
        s = s.replace(a, b)
    s = re.sub(r"([a-z])\1+", r"\1", s)            # double letters
    s = re.sub(r"(?<=[^aeiou])h", "", s)           # bh, kh, sh after a consonant
    return s[:1] + re.sub(r"[aeiou]", "", s[1:])    # vowels after the first letter


def sounds_alike(page, said):
    a, b = sound(page), sound(said)
    return bool(a and b) and difflib.SequenceMatcher(None, a, b).ratio() >= 0.65


SMALL = {"a", "an", "the", "and", "or", "of", "to", "in", "on", "at", "by", "for", "with", "as", "is", "was",
         "be", "he", "his", "him", "it", "its", "that", "this", "then", "so", "but", "all", "now", "very", "also"}
MAX_APPLY = 4      # a longer shared rewrite goes to review: the word alignment can garble it


def kind_of(toks, paras, i1, i2, said):
    """Why a difference shared by enough voices is applied, skipped or held for review."""
    page = [t[0] for t in toks[i1:i2]]
    words = [paras[t[1]][1][t[2]:t[3]] for t in toks[i1:i2]]
    after = [paras[t[1]][1][t[3]:t[3] + 1] for t in toks[i1:i2]]
    if any(re.fullmatch(r"[IVXLC]{2,}", w) or (len(w) == 1 and w.isupper() and a == ".") for w, a in zip(words, after)):
        return "review: an initial, abbreviation or Roman numeral"
    if not all(english(w) for w in said):
        return "review: a heard word isn't in the dictionary"
    if sounds_alike(page, said):
        return "skip: sounds like the page, so probably the recognizer"
    if set(page) & set(said):
        return "review: the same words in a different order"
    if any(len(h) >= 3 and h != w and sounds_alike([w], [h]) for w in page for h in said):
        return "review: a misheard word inside a longer change"
    if max(len(page), len(said)) > MAX_APPLY:
        return "review: a long rewrite"
    if i2 - i1 > 1 and toks[i1][1] == toks[i2 - 1][1]:
        between = paras[toks[i1][1]][1][toks[i1][3]:toks[i2 - 1][2]]
        if re.search(r"[;:.!?]", between):
            return "review: crosses a sentence break"
    if not said and any(w in (toks[i1 - 1][0] if i1 else "", toks[i2][0] if i2 < len(toks) else "") for w in page):
        return "review: a repeated word"
    if not said and all(w in SMALL for w in page):
        return "review: only small words missing"
    if not page and all(w in SMALL for w in said):
        return "review: only small words added"
    return "apply"


def differences(page, said):
    """The places where one voice differs from the page: (i1, i2, words said)."""
    sm = difflib.SequenceMatcher(None, page, said, autojunk=False)
    return {(i1, i2, tuple(said[j1:j2])) for op, i1, i2, j1, j2 in sm.get_opcodes()
            if op != "equal" and max(i2 - i1, j2 - j1) <= MAX_SPAN}


def correction(key, paras, toks, group):
    """One correction entry for a group of nearby changes in one paragraph, with enough
    words around it that its page wording occurs once in the chapter."""
    p = toks[group[0][0] if group[0][0] < len(toks) else -1][1]
    text = paras[p][1]
    para_idx = [i for i, t in enumerate(toks) if t[1] == p]
    lo, hi = min(g[0] for g in group), max(g[1] for g in group)
    for pad in range(2, 40):
        a = max(para_idx[0], lo - pad)
        b = min(para_idx[-1], max(hi, lo + 1) - 1 + pad)
        start, end = toks[a][2], toks[b][3]
        page = text[start:end]
        if sum(t.count(page) for _, t in paras) == 1:
            break
    fixed = page
    for i1, i2, said in sorted(group, reverse=True):
        words = " ".join(said)
        if i1 < i2:
            s, e = toks[i1][2] - start, toks[i2 - 1][3] - start
            capital = text[toks[i1][2]].isupper()
            if capital and words:
                words = words[0].upper() + words[1:]
            fixed = fixed[:s] + words + fixed[e:]
            if capital and not words:
                # A capitalized word was dropped: the next word takes the capital.
                k = next((k for k in range(s, len(fixed)) if fixed[k].isalpha()), None)
                if k is not None:
                    fixed = fixed[:k] + fixed[k].upper() + fixed[k + 1:]
        else:
            s = toks[i1][2] - start
            fixed = fixed[:s] + words + " " + fixed[s:]
    return {"chapter": key, "page": page, "fixed": tidy(fixed)}


def changed_phrase(page, group):
    """The group's words as the voices say them, with one page word on each side."""
    lo, hi = min(g[0] for g in group), max(g[1] for g in group)
    out = [page[lo - 1]] if lo else []
    i = lo
    for i1, i2, said in sorted(group):
        out += page[i:i1] + list(said)
        i = i2
    out += page[i:hi]
    return out + ([page[hi]] if hi < len(page) else [])


def tidy(text):
    """No space before punctuation, and no comma left where a dropped word stood."""
    text = textlib.normalize(text)
    text = re.sub(r"([.!?][\"”’)]?)\s*[,;]\s*", r"\1 ", text)
    text = re.sub(r"\s+([,.;:?!])", r"\1", text)
    return textlib.normalize(re.sub(r"^[,;]\s*", "", text))


def chapter(key, name, structure, base, folder):
    paras, _ = textlib.apply_corrections(key, textlib.classify(name, structure), base)
    toks = page_tokens(paras)
    page = [t[0] for t in toks]
    said = {v: heard(v, key, folder) for v in VOICES}
    said = {v: w for v, w in said.items() if w}
    count = {}
    for v, words in said.items():
        for d in differences(page, words):
            count.setdefault(d, []).append(v)
    apply, review = [], []
    for (i1, i2, words), voices in sorted(count.items()):
        if len(voices) < 2 or spelling_only(page[i1:i2], words):
            continue
        shared = len(voices) >= AGREE and len(said) >= AGREE
        why = kind_of(toks, paras, i1, i2, list(words)) if shared else "review: two to four voices agree"
        if why.startswith("skip") or (not shared and sounds_alike(page[i1:i2], words)):
            continue
        if why == "apply":
            apply.append((i1, i2, words, len(voices)))
        else:
            review.append({"chapter": key, "page_words": " ".join(page[i1:i2]), "said": " ".join(words),
                           "voices": sorted(voices), "of": len(said), "why": why[8:], "at": i1})
    # A sentence is never half fixed: changes near a held rewrite are held with it.
    held = [r["at"] for r in review if r["why"] in ("a long rewrite", "the same words in a different order",
                                                    "a misheard word inside a longer change", "crosses a sentence break")]
    near = [a for a in apply if any(abs(a[0] - h) <= 10 for h in held)]
    for a in near:
        apply.remove(a)
        review.append({"chapter": key, "page_words": " ".join(page[a[0]:a[1]]), "said": " ".join(a[2]),
                       "voices": [], "of": len(said), "why": "near a held rewrite", "at": a[0]})
    # Nearby changes in one paragraph become one correction, so no two overlap.
    groups = []
    for ch in apply:
        if groups and ch[0] - groups[-1][-1][1] <= 3 and toks[min(ch[0], len(toks) - 1)][1] == toks[groups[-1][0][0]][1]:
            groups[-1].append(ch)
        else:
            groups.append([ch])
    out = []
    spoken = {v: " " + " ".join(w) + " " for v, w in said.items()}
    for g in groups:
        if len(g) > 1:
            gone = {w for x in g for w in page[x[0]:x[1]]}
            added = {w for x in g for w in x[2]}
            if gone & added:
                review.append({"chapter": key, "page_words": " ".join(page[g[0][0]:g[-1][1]]),
                               "said": " | ".join(" ".join(x[2]) for x in g), "voices": [], "of": len(said),
                               "why": "the same words in a different order", "at": g[0][0]})
                continue
        c = correction(key, paras, toks, [x[:3] for x in g])
        # The last check: the changed words with one neighbor on each side must be heard whole
        # in all but one of the agreeing voices. A garbled merge of nearby changes fails here.
        phrase = " " + " ".join(changed_phrase(page, [x[:3] for x in g])) + " "
        whole = [v for v, text in spoken.items() if phrase in text]
        if len(whole) < AGREE - 1:
            review.append({"chapter": key, "page_words": c["page"], "said": c["fixed"], "voices": sorted(whole),
                           "of": len(said), "why": "the corrected phrase isn't heard whole", "at": g[0][0]})
            continue
        c["reason"] = f"{REASON} ({min(x[3] for x in g)} of {len(said)} voices)"
        out.append(c)
    return out, review


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--transcripts", type=Path, default=TRANSCRIPTS)
    ap.add_argument("chapters", nargs="*")
    args = ap.parse_args()
    structure = textlib.load_json(textlib.STRUCTURE)
    data = textlib.load_json(textlib.CORRECTIONS)
    base = [c for c in data["corrections"] if not c["reason"].startswith(REASON)]
    keep = [c for c in data["corrections"] if c["reason"].startswith(REASON) and args.chapters and c["chapter"] not in args.chapters]
    new, review = [], []
    for key, name in textlib.readings():
        if args.chapters and key not in args.chapters:
            continue
        c, r = chapter(key, name, structure, base, args.transcripts)
        new += c
        review += r
        print(f"{key:6} {len(c):3} changes, {len(r):3} to review", flush=True)
    data["corrections"] = base + keep + new
    textlib.CORRECTIONS.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    REVIEW.write_text(json.dumps({"about": "Shared differences from the page that weren't applied: "
                                  "two to four voices agree, or a heard word isn't in the dictionary. For a by-ear check.",
                                  "items": review}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(new)} changes written, {len(review)} places to review")


if __name__ == "__main__":
    main()
