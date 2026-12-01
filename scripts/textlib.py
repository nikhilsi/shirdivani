"""Shared text code for ShirdiVani: reading saibaba.org's chapter pages, finding each chapter's
units, and splitting prose into sentences (spec 4.1).

A chapter is an ordered list of units. Each unit has a kind (title, summary, heading, sentence,
note, closing), the paragraph it comes from and its text. The pages are Word 97 HTML in cp1252.
Styles mark the kinds: the chapter line is red and bold, headings are blue, the closing line
("Bow to Shri Sai") is red and bold. Summaries and a few headings are not marked consistently,
so data/text/structure.json lists them for each chapter, checked against the page by hand.
"""
import html
import json
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
PAGES_DIR = REPO / "data/raw/text/pages"
STRUCTURE = REPO / "data/text/structure.json"
CORRECTIONS = REPO / "data/text/corrections.json"
TITLES = REPO / "data/text/titles.json"
APP_DIR = REPO / "data/app"

KINDS = ("title", "summary", "heading", "sentence", "note", "closing")


def readings():
    """The 48 readings of Gunaji's English, in book order: (chapter key, page name)."""
    out = []
    for n in range(1, 51):
        if n in (17, 19, 44):
            continue
        if n in (16, 18, 43):
            out.append((f"{n}-{n + 1}", f"sai{n}_{n + 1}"))
        else:
            out.append((str(n), f"sai{n}"))
    out.append(("E", "epilogue"))
    return out


# Page parsing

_TOKEN = re.compile(r"<[^>]*>|[^<]+", re.S)
_RED, _BLUE = "#ff0000", "#0000ff"


def _paragraphs(page):
    """Split a page into paragraphs, each with its alignment and the style of most of its text."""
    body = page[page.upper().find("<BODY"):]
    # A drop cap is one capital letter closed in its own FONT tag: "<P>A</FONT>ccording".
    body = re.sub(r"([A-Z])</FONT>(?=[a-z])", r"\1", body, flags=re.I)
    bold = italic = 0
    fonts = []
    paras, cur = [], None

    def finish():
        if cur is not None and cur["chunks"]:
            paras.append(cur)

    for tok in _TOKEN.findall(body):
        if tok.startswith("<"):
            m = re.match(r"</?\s*([A-Za-z]+)", tok)
            name = m.group(1).upper() if m else ""
            closing = tok.startswith("</")
            if name == "P":
                finish()
                if closing:
                    cur = None
                else:
                    a = re.search(r'ALIGN="?(\w+)', tok, re.I)
                    cur = {"align": a.group(1).upper() if a else "", "chunks": []}
            elif name == "B":
                bold += -1 if closing else 1
            elif name == "I":
                italic += -1 if closing else 1
            elif name == "FONT":
                if closing:
                    if fonts:
                        fonts.pop()
                else:
                    c = re.search(r'COLOR="?(#\w+)', tok, re.I)
                    fonts.append(c.group(1).lower() if c else None)
            continue
        if cur is None:
            if not tok.strip():
                continue
            cur = {"align": "", "chunks": []}
        color = next((c for c in reversed(fonts) if c), None)
        cur["chunks"].append((tok, bold > 0, italic > 0, color))
    finish()

    out = []
    for p in paras:
        raw = html.unescape("".join(c[0] for c in p["chunks"]))
        weights = {}
        for text, b, i, color in p["chunks"]:
            n = len(text.strip())
            if n > 1:
                weights[(b, i, color)] = weights.get((b, i, color), 0) + n
        style = max(weights, key=weights.get) if weights else (False, False, None)
        out.append({"align": p["align"], "raw": raw, "style": style})
    return out


def normalize(text):
    """Whitespace to single spaces. Line breaks become spaces too; words split by a line
    break ("fro m") are joined by entries in the corrections file, so each join is listed."""
    text = text.replace("\x1a", " ")
    return " ".join(text.split())


def read_page(name):
    return (PAGES_DIR / f"{name}.html").read_text(encoding="cp1252")


def page_paragraphs(name):
    """The page's paragraphs with their text, style and alignment, minus the site's own lines
    (the book header at the top, the Back link and empty paragraphs)."""
    out = []
    for p in _paragraphs(read_page(name)):
        text = normalize(p["raw"])
        if not text or text == "Back":
            continue
        out.append({"text": text, "style": p["style"], "align": p["align"]})
    # The first line is the site's book header ("Shri Sai Satcharitra"), except on the
    # Epilogue page, whose first line is its title.
    if out and out[0]["style"] == (False, False, _RED) and "Satcharit" in out[0]["text"]:
        out = out[1:]
    return out


def classify(name, structure):
    """Give each paragraph of a page its kind. Returns a list of (kind, text)."""
    paras = page_paragraphs(name)
    rule = structure.get(name, {})
    summaries = set(rule.get("summary", []))
    headings = set(rule.get("heading", []))
    notes = set(rule.get("note", []))
    out = []
    seen_closing = False
    for i, p in enumerate(paras):
        text, (bold, italic, color), centered = p["text"], p["style"], p["align"] == "CENTER"
        if i == 0:
            kind = "title"
        elif i in summaries:
            kind = "summary"
        elif i in headings:
            kind = "heading"
        elif i in notes:
            kind = "note"
        elif re.match(r"Bow (to|it) Shri Sai", text, re.I) and color == _RED:
            kind = "closing"
        elif color == _BLUE:
            kind = "heading"
        elif re.match(r"\W*(\[\s*\*\s*)?note\b", text, re.I):
            kind = "note"
        elif seen_closing:
            kind = "note"
        else:
            kind = "sentence"
        if kind == "closing":
            seen_closing = True
        out.append((kind, text))
    return out


# Sentences

# Words that end in a period without ending the sentence, when a capital or digit follows.
ABBREVIATIONS = {
    "Mr", "Mrs", "Dr", "Messrs", "Prof", "Capt", "St", "Smt",
    "Rs", "Nos", "Vol", "Ch", "Dist", "Dt", "Govt", "Rly",
    "viz", "i.e", "e.g", "cf", "vs", "etc", "ibid",
}
# These do end a sentence when a capital follows: "about 10 P.M. His breathing stopped".
SENTENCE_ENDING_ABBREVIATIONS = {"A.M", "P.M", "A.D", "B.C"}
_BOUNDARY = re.compile(r"([.!?]+)([’'\")\]]*)(\s+)(?=[“‘\"'(\[]*[A-Z0-9])")


def _ends_sentence(text, dot):
    """Is the period (or ? or !) at index dot a sentence end? Looks at the word before it."""
    if text[dot] in "?!":
        return True
    start = dot
    while start > 0 and not text[start - 1].isspace():
        start -= 1
    word = text[start:dot].lstrip("(\"'‘“[")
    if word in SENTENCE_ENDING_ABBREVIATIONS:
        # Except before the pronoun: "In 1916 A.D. I retired from Government Service."
        return not re.match(r"\s+I\s", text[dot + 1:])
    if word == "No":
        # "No. 52" is an abbreviation; "He said No. Then" is not.
        return not text[dot + 1:].lstrip()[:1].isdigit()
    if word in ABBREVIATIONS:
        return False
    # Initials: "B.V. Deo", "G.K. Dixit", "R.B. Sathe".
    if re.fullmatch(r"(?:[A-Z]\.)*[A-Z]", word):
        return False
    # A list number at the start of a passage or after a colon: "footnotes: 1. Madhavrao".
    if re.fullmatch(r"\d{1,2}", word):
        before = text[:start].rstrip()
        if not before or before[-1] in ":.;":
            return False
    return True


def split_sentences(text):
    """Split one paragraph into sentences. A sentence ends at . ? or ! (with any closing quote
    or bracket) when a space and a capital, digit, opening quote or bracket follow, and the
    word before the period is not an abbreviation, initial or list number. Numbered items
    such as "(1) ... (2) ..." stay inside their sentence."""
    out, start = [], 0
    for m in _BOUNDARY.finditer(text):
        dot = m.end(1) - 1
        if not _ends_sentence(text, dot):
            continue
        piece = text[start:m.end(2)].strip()
        if piece:
            out.append(piece)
        start = m.end(3)
    rest = text[start:].strip()
    if rest:
        out.append(rest)
    return out


# Display parts of summaries and closing lines

# The pages join a summary's stories, and the closing line's two halves, with " - " or "--". The
# reader shows each part on its own line (reader review finding 7). A few spaced hyphens are the
# typesetting of one hyphenated word, not a break between stories; a few unspaced ones are breaks.
COMPOUND_JOINS = ("Beacon - Light", "Nectar - like", "Marriage - party", "Pseudo - Guru",
                  "Sleeping - board", "Snake - Bite", "Kirtan - Paddhati")
UNSPACED_BREAKS = ("Birth-Sai", "Fruition-Variety", "Upadesh-Teachings")
_BREAK = "\u0000"


def display_parts(text):
    """A summary or closing line split into the parts the reader shows one per line: at "--", at a
    spaced hyphen (except the compound words above), at the listed unspaced breaks, and before a
    numbered story "(2)", "(3)" and on. The unit's text itself is not changed."""
    s = text
    for c in COMPOUND_JOINS:
        s = s.replace(c, c.replace(" - ", "-"))
    for b in UNSPACED_BREAKS:
        s = s.replace(b, b.replace("-", _BREAK))
    s = re.sub(r"\s*--\s*", _BREAK, s)
    s = re.sub(r"\s+[-–]\s+", _BREAK, s)
    s = re.sub(r"\s+(?=\((?:[2-9]|1\d)\))", _BREAK, s)
    parts = [p.strip() for p in s.split(_BREAK)]
    # A break before a numbered story can leave a lone hyphen behind ("Mahajani - (2) Dhumal").
    parts = [p.strip(" -") for p in parts]
    return [p for p in parts if p]


# Corrections and units

def load_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def apply_corrections(key, paras, corrections):
    """Apply the corrections listed for one chapter to its (kind, text) paragraphs.
    Each correction's page wording must occur exactly once in the chapter.
    Returns the new paragraphs and, for each correction applied, its index in the list."""
    paras = [list(p) for p in paras]
    applied = []
    for idx, c in enumerate(corrections):
        if c["chapter"] != key:
            continue
        hits = [(i, p[1].count(c["page"])) for i, p in enumerate(paras) if c["page"] in p[1]]
        total = sum(n for _, n in hits)
        if total != 1:
            raise ValueError(f"chapter {key}: correction {idx} matches {total} times: {c['page']!r}")
        i = hits[0][0]
        paras[i][1] = normalize(paras[i][1].replace(c["page"], c["fixed"]))
        applied.append(idx)
    return [tuple(p) for p in paras], applied


def chapter_units(key, name, structure, corrections):
    """The chapter's units with IDs, after corrections. Returns (units, applied indexes)."""
    paras, applied = apply_corrections(key, classify(name, structure), corrections)
    units = []
    for pnum, (kind, text) in enumerate(paras, start=1):
        pieces = split_sentences(text) if kind in ("sentence", "note") else [text]
        for piece in pieces:
            if not piece:
                continue
            unit = {"id": f"{key}.{len(units) + 1}", "kind": kind, "paragraph": pnum, "text": piece}
            if kind in ("summary", "closing"):
                unit["parts"] = display_parts(piece)
            units.append(unit)
    return units, applied
