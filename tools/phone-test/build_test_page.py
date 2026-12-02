"""Build a phone test page for ShirdiVani from a round's data file. Standard library only.

  python3 -I tools/phone-test/build_test_page.py docs/phone-tests/round-N.json --out ~/Downloads/shirdivani-phone-test-round-N.html

Copied Dec 1, 2026 from AmritBani's builder (nikhilsi/amritbani, tools/phone-test). That one came from
the ops sweep's review builder with two changes: test data holds nothing personal, so there's no repo
guard, and the template saves answers under "phone-test-" so they never mix with the sweep's. One card
per test: what to do, what you should see, Works / Doesn't work / Something else, a note. "Copy my
answers" copies new or changed answers to paste back.
Prints CHECK lines and exits 1 when the data has a problem.
"""
import argparse
import json
import os
import re
import sys
from datetime import datetime

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, "test-page-template.html")
KINDS = {"cards", "rows", "info", "missed"}
ID_RE = re.compile(r"^[A-Z][A-Z0-9]*$")
# Writing rules: no em dash or anything that reads as one, and no double hyphen.
BANNED = {
    "—": "em dash",
    "―": "horizontal bar",
    "⸺": "two-em dash",
    "⸻": "three-em dash",
    "--": "double hyphen",
}


def is_text(v):
    return isinstance(v, str) and v.strip() != ""


def text_list(v, allow_empty=True):
    return isinstance(v, list) and all(isinstance(x, str) for x in v) and (allow_empty or len(v) > 0)


def check_item(it, where, seen, problems):
    if not isinstance(it, dict):
        problems.append(f"{where} has an item that is not an object")
        return
    iid = it.get("id")
    if not isinstance(iid, str) or not ID_RE.match(iid) or iid == "MISSED":
        problems.append(f"{where}: item id {iid!r} must look like Y1 or O12 (capital letter first, letters and digits) and not be MISSED")
        iid = repr(iid)
    elif iid in seen:
        problems.append(f"item id {iid} is repeated")
    seen.add(iid)
    if not is_text(it.get("title")):
        problems.append(f"{iid} needs a title")
    for f in ("lines", "options", "refs"):
        if f in it and not text_list(it[f]):
            problems.append(f"{iid}: '{f}' must be a list of strings")
    for f in ("short", "due", "lean", "done", "notePrompt"):
        if f in it and not isinstance(it[f], str):
            problems.append(f"{iid}: '{f}' must be a string")


def check(run):
    if not isinstance(run, dict):
        return ["the top level must be an object"]
    problems, seen, missed = [], set(), 0
    if not is_text(run.get("id")):
        problems.append("'id' must be a non-empty string (it keys the saved answers)")
    if not is_text(run.get("title")):
        problems.append("'title' must be a non-empty string")
    if "meta" in run and not isinstance(run["meta"], str):
        problems.append("'meta' must be a string")
    if "deadlines" in run and not text_list(run["deadlines"]):
        problems.append("'deadlines' must be a list of strings")
    sections = run.get("sections")
    if not isinstance(sections, list) or not sections:
        problems.append("'sections' must be a non-empty list")
        return problems
    for i, sec in enumerate(sections):
        where = f"section {i}"
        if not isinstance(sec, dict):
            problems.append(f"{where} must be an object")
            continue
        kind = sec.get("kind")
        if kind not in KINDS:
            problems.append(f"{where} has kind {kind!r}")
            continue
        if not is_text(sec.get("title")):
            problems.append(f"{where} needs a title")
        if kind in ("cards", "rows"):
            items = sec.get("items")
            if not isinstance(items, list) or not items:
                problems.append(f"{where} ({sec.get('title')!r}) needs a non-empty items list")
                continue
            for it in items:
                check_item(it, where, seen, problems)
        elif kind == "info":
            groups = sec.get("groups")
            if not isinstance(groups, list) or not groups:
                problems.append(f"{where} ({sec.get('title')!r}) needs a non-empty groups list")
                continue
            for g in groups:
                if not isinstance(g, dict) or not is_text(g.get("label")) or not text_list(g.get("lines"), allow_empty=False):
                    problems.append(f"{where}: each group needs a label and a non-empty list of lines")
        else:
            missed += 1
            if "prompt" in sec and not isinstance(sec["prompt"], str):
                problems.append(f"{where}: 'prompt' must be a string")
    if missed > 1:
        problems.append("only one 'missed' section is allowed")
    text = json.dumps(run, ensure_ascii=False)
    for b, name in BANNED.items():
        if b in text:
            problems.append(f"data contains a {name}; rephrase it")
    return problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("data")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    problems = []
    run = None
    if not problems:
        try:
            with open(args.data, encoding="utf-8") as f:
                run = json.load(f)
        except (OSError, json.JSONDecodeError) as e:
            problems.append(f"cannot read {args.data}: {e}")
    if run is not None:
        problems += check(run)
    for p in problems:
        print("CHECK:", p)
    if problems:
        sys.exit(1)
    with open(TEMPLATE, encoding="utf-8") as f:
        page = f.read()
    marker = "/*RUN_DATA*/null"
    if marker not in page:
        sys.exit("CHECK: template has no data marker")
    # The page uses the build time to tell an older open tab of the same run that it is stale.
    run["built"] = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
    # Every "<" becomes <, so no data value can close or confuse the script tag.
    blob = json.dumps(run, ensure_ascii=False).replace("<", "\\u003c")
    with open(args.out, "w", encoding="utf-8") as f:
        f.write(page.replace(marker, blob, 1))
    items = sum(len(s.get("items", [])) for s in run["sections"])
    print(f"built {args.out}: {len(run['sections'])} sections, {items} items")


if __name__ == "__main__":
    main()
