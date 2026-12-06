# Family timing review: December 6, 2026

**Reviewer:** an independent agent (Claude Opus), given commit 42b5095 cold (#694 part 1: FamilyTiming.swift and Difflib.swift, the Swift port of `scripts/time_readings.py`, the word step of `scripts/word_timings.py` and the parts of Python's difflib they use, with FamilyTimingTests and its fixtures). It read the port against the Python and CPython 3.12's difflib, and built its own cross-check: the commit's five Models files compiled with `swiftc -O` into a command-line harness, compared exactly (every number, sign included) with the pipeline's own functions pointed at a temporary folder. It ran the Swift and Python tests, measured speed and memory, and edited nothing in the repo.

**Result:** no blockers, 2 should-fix, 5 nits. No input the phone can produce gave a different answer from the Python's. Fixed: findings 1, 3, 5 and 6, and most of 7, then finding 2, in both the pipeline and the port. Finding 4 is comments: the behavior stays as it is.

**The reviewer's cross-check:** about 32,000 timings and 150,000 checks of the parts, none different from the Python:
- 4,020 real chapters with their transcripts mutated: words dropped, garbled, repeated, swapped, run together or split, odd tokens, words at the same time, jitter, pauses, prayers up to 108 times, cut short, scaled, numbers, Unicode, another chapter's reading, times to 2 or 3 decimals or in full. 169 raised in the Python, and the Swift threw at the same unit each time.
- 28,000 made-up chapters (Roman numerals, numbers, brackets, empty and punctuation-only units, 1 to 62 units); 146 raised on both sides.
- 600 checks of the recognizer's runs path against a Python transcript written with Python's `%.2f` (times with extra decimals and halves, padded, empty and spaced runs).
- difflib's blocks and ratio 22,000, words 27,500, cost and fold 22,000, read_heard 22,000 random, round 52,000, longest_rising 7,000. Of 11 picked read_heard inputs, 4 differ (finding 4).

**Checked and fine (reviewer):**
- Difflib: find_longest_match against CPython's source (the first longest block, earliest in a then in b; the growth over popular elements; no junk loops without a junk function; the popular rule needs 200 or more elements and more than n // 100 + 1 of one), get_matching_blocks' order, sort and joining, and ratio's order of operations. The dense byte matcher and the cleared arrays of the word matcher do what Python's dictionaries do.
- read_heard: the scan and where findall starts again, the giving back to the last "@", and that no later start in the same piece can match. The whitespace table equals Python's `isspace` on every code point. 400-digit times are infinity on both sides. The sort is stable.
- words: ordinal endings, leading zeros, Roman numerals (the `isupper` shortcut holds; a value is always 1 or more). fold's lookbehind and its runs of one letter.
- The dynamic program's step order, strict comparisons, order of float operations and backtrack; the anchor filter (no index past the end on the last, empty block); the clusters split; the start rule's ties, the dark-unit look-back and the book name; the check, longest_rising, the ends and min's ties, dark units' spans.
- round2 against Python's round for halves, -0.0, 1e16, infinity and NaN.
- The word step: the window, the matching, the placing, the spreading and the rounding.
- No crash: every force unwrap holds by an invariant, no index can go out of range, and the backtrack ends because every cell of the dynamic program can be reached.
- 182 Swift tests ("288 of 288 committed timing files made again exactly") and 74 Python tests passed.

**After the fixes:** 184 Swift tests pass (2 new), still 288 of 288, and a clean build of the package has no warnings. 75 Python tests pass (1 new). The app builds for the Simulator with no warnings from these files. Outputs are unchanged. On the fixed code, run on new seeds, everything gave the Python's answers:
- the reviewer's harness: 800 mutated real chapters, 4,000 made-up chapters, 6,000 costs, 4,000 difflib checks and 3,750 words checks, with 54 raising on both sides;
- 300 more of the builder's perturbed transcripts, with 11 raising on both sides.

---

## Should fix

**1. On a bad recording the timing was slow, and its memory grew without limit.** `Lexicon` kept the cost of every pair of word groups for the whole chapter, though nearly all of the three-word ones never come again, and each cost made about 30 allocations (fold's passes, a set of vowels on every call, the byte matcher's arrays). Measured on this M5 Pro, optimized: chapters XVIII and XIX read in another language (made-up words, a name every 25 words), 4.3 s and 276 MB; six stretches of 615 words with nothing in common, 29 s and 1.09 GB, about 180 MB more per stretch, enough for iOS to stop the app on a 4 GB iPhone. A debug build took 99 s on the first. The commit message's "the worst case takes up to 0.6 s" was measured on another chapter's reading and is wrong for these.

*Answer:* Accepted. Measured again here first: 5.02 s and 280 MB, 25.4 s and 1.09 GB.
- No cost is kept now. Python keeps every one (`lru_cache`), which changes no answer, so the port keeps none and its memory doesn't grow with a stretch nobody matched.
- A cost allocates nothing once warm: fold works in place (every step keeps the word's length or shortens it), and the byte matcher keeps its rows, queue and popular marks from call to call, moved into local arrays for each search. Arrays held by a class cost an exclusivity and a uniqueness check on every element: about two fifths of the samples in a profile of the first input.
- The timing checks for cancellation once per row of the dynamic program and throws CancellationError, so part 2 can stop a timing nobody wants any more.

| Input (optimized build) | Before | After |
|---|---|---|
| XVIII-XIX read in another language | 5.02 s, 280 MB | 1.19 s, 13 MB |
| Six 615-word stretches with nothing in common | 25.4 s, 1.09 GB | 5.26 s, 12 MB |
| XVIII-XIX's units against chapter V's reading | 0.50 s | 0.13 s |
| Chapter XI, Avani Pandya's reading | 11 ms | 8 ms |
| XVIII-XIX, Avani Pandya's reading | 31 ms | 24 ms |

A debug build is about 9 times slower on a good reading (XI 74 ms, XVIII-XIX 230 ms) and about 47 times on a bad one (56 s in another language), so speed on the phone should be judged with a Release build, which TestFlight ships. fold's passes could be merged for perhaps a quarter more; they stay one per Python replacement, so the port reads against the Python line for line. Timing a bad recording on Nikhil's iPhone belongs to part 2, which records on the phone.

*Fixed in:* FamilyTiming.swift (`CostMemory`, `Lexicon`, `fold`, `gap`), Difflib.swift (`ByteMemory`), FamilyTimingTests (`testACancelledTimingStops`; it fails with the check taken out).

**2. Where the Python raises, the port throws, and the chapter loses its whole timing.** `TimingError.noPauseToStartAt` matches the Python: every ValueError matched a throw at the same unit (unit compared in 7,500 runs). It never happens on the committed transcripts, but it can when heard words overlap: 0.18% of the 616,867 real tokens become several words at one time ("25", "a.m.", "self-realization"). Spec F3 says a recording's timing "is tried again at the next launch", and this throw would come back every launch. A better fix is in both the pipeline and the port, `... or [j]`, as the dark-unit branch already does, which also keeps Nikhil's own recordings (F7) from stopping the pipeline.

*Answer:* Accepted, and fixed in both (Dec 6). At first it was left for part 2: the throw was the port's honest answer, since the Python had none to copy, and changing the rule changes the six voices' pipeline. It was then fixed as a bug, with the reviewer's fix, once re-timing all six voices showed no committed timing changes. Where no pause reaches 40% of the longest (every pause before the unit's first good word is negative), the unit starts at that first good word, as the dark-unit look-back already does: `... or [j]` in time_readings.py, and the same right after the filter in the port. Such a chapter now lights everything it can, on the Mac and on the phone, so part 2 has no TimingError to treat as final. `TimingError.noPauseToStartAt` stays, unreachable, so a later change that could leave no candidate throws instead of crashing.

This was also the one place the first commit's message said the port couldn't give the Python's answer, because the Python had none. The Python has one now, and the port gives the same.
- The committed timings don't change. Every voice timed again with the changed script into a scratch folder gives all 288 chapter files and the six summaries as committed, the words field aside; with word_timings.py's word step run on them, all 288 equal data/timings byte for byte. `word_timings.py --check` passes.
- The fixture that raised (raises/overlapping-words) is now an ordinary made-up chapter, cases/overlapping-words, with the Python's timings: 5.3 starts at 3.2 s, its first good word ("zero", the last of the three words heard for "25,000"). The raises/ fixtures and their code are gone.
- The test that expected the throw now expects the timing and that start. With the port's fallback taken out, it and the made-up chapters' test fail on `noPauseToStartAt("5.3")`.
- 184 Swift tests pass (one rewritten), still 288 of 288, and 75 Python tests and the validator pass.

*Fixed in:* time_readings.py (`time_units`, and step 4 of its notes), FamilyTiming.swift (the starts, and `TimingError`'s comments), make_fixtures.py, Fixtures/FamilyTiming/cases/overlapping-words (new; raises/ removed), FamilyTimingTests (`testOverlappingHeardWordsStartTheUnitAtItsFirstGoodWord`).

## Nits

**3. `time(units:heard:)` took heard words in any order.** heard_in's lookup and the dark units' last end assume the words are sorted by start, which read_heard always does in the Python.

*Answer:* Accepted. It sorts them by start first, stably, as read_heard does. Words that start together (one heard "25" is "twenty five") keep the order given, as in the Python. The test shuffles chapter XI's heard words in groups of equal start and gets the same timings; a shuffle inside those groups changes the answer, as it would in the Python.

*Fixed in:* FamilyTiming.swift (`time(units:heard:)`, `sortedByStart`), FamilyTimingTests (`testHeardWordsInAnotherOrderGiveTheSameTimings`).

**4. The Unicode tables are the system's, not Python 3.12's (Unicode 15.0).** `readHeard("w@\u{16130}-2")` gives a word in Swift and none in Python, as do U+1E5F1 and U+1CCF5 (digits added in Unicode 16), and `"w@1-2\u{16130}"` ends at 20.0 against 2.0. The app's word split and `display_words` disagree on unusual text (1,119 of 2,000 random strings: "a\u{1C}b" splits only in Python, "Ⓐ" is a word only in Swift, a combining mark after a space). None of it can happen today: the runs' times are written as ASCII, and the book's text is ASCII apart from curly quotes. The split agrees on all 6,023 units.

*Answer:* Accepted as comments. `decimalDigit` and `letters` say they use the system's tables, which can be newer than Python's, and the word step says the split agrees with the Python's on the book's text, which the pipeline's validator checks, not on every Unicode text. No behavior changed.

*Fixed in:* FamilyTiming.swift (comments).

**5. The fixtures could go stale without a test failing.** If time_readings.py or word_timings.py changed and make_fixtures.py wasn't run again, a clean checkout would still pass. Today they're current: the reviewer's copy of the generator, run outside the repo, made the same bytes.

*Answer:* Accepted. `make_fixtures.py check` writes everything to a temporary folder and lists what differs from the committed fixtures (chapter XI only when data/raw is here), and `scripts/tests/test_family_timing_fixtures.py` runs it, so a pipeline change without new fixtures fails the pipeline's tests. Checked: an edited expected.json fails it, and running the generator again puts the bytes back. It adds 0.1 s to the Python tests. docs/testing/test-plan.md still says 74 Python tests; that file has another change in progress, so its count is left to that change.

*Fixed in:* make_fixtures.py (`write_all`, `stale`, `check`), scripts/tests/test_family_timing_fixtures.py (new).

**6. The new test file brought the package's only warnings:** a captured var `chapters` and `self` in the concurrent closure.

*Answer:* Accepted. `chapters` is a let, and `textHash` and `firstDifference` are static. A clean build of the package has no warnings.

*Fixed in:* FamilyTimingTests.swift.

**7. Smaller points about the tests and the claims.**
- No test bounds time or memory, so finding 1 could come back unnoticed.
- The commit says every reachable line runs in the fixtures, but word_timings.py:118 (no heard word inside a lit sentence's window) didn't, and it's reachable with overlapping or very long words.
- The word matcher's popular-element path (autojunk on for word ids) is used only by tests.

*Answer:*
- Memory now can't grow with the input, since nothing is kept. A time limit inside a debug XCTest would fail on a slower Mac, so it isn't added: the numbers are above, and the phone's are part 2's to measure.
- Accepted: a new made-up chapter, long-heard-word, runs that line (a sentence heard as one 12-second word overlapping the next). With it, every reachable line of time_units and the word step runs in the fixtures. The lines that don't are the Python's unreachable branches (`if d == INF`, the anchor skips, `hi = lo`), its `info` output and word_timings' file-safety stop, which the port has no files for.
- Kept: it's SequenceMatcher's own behavior in three lines, the difflib fixture checks it against Python, and the port's callers pass autojunk off as the Python does.

*Fixed in:* make_fixtures.py and Fixtures/FamilyTiming/cases/long-heard-word (new); otherwise not changed.

## Not checked

- Speed and memory on an iPhone: part 2 runs the recognizer on the phone and should time a bad recording there, in a Release build.
- A real family recording (a phone's microphone in a room, a reader who isn't a podcast's): the trial's open question, for part 2.
