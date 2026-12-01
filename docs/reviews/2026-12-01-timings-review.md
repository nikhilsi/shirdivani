# Timings review: December 1, 2026

**Reviewer:** an independent agent (Claude Opus), given step 4's commit (eb53ad5), the spec, the timing and audio scripts, Avani Pandya's copies, transcripts and timing files. AmritBani's timing pipeline was there for comparison. It cut audio at 92 lit starts across 46 chapters and transcribed each cut. It edited nothing.

**Result:** 8 findings: 2 blockers, 3 should-fix, 3 nits. All 8 accepted; 7 changed the code, one (the stereo copy) is answered without a change. The timings were remade the same day.

**Checked before accepting:** the two blockers were re-checked by the author in the timing files.

- E.49 was lit from 459.06 s to 549.30 s, about 90 s, across the aarti Avani sings before the Epilogue's closing line.
- 37.39 had zero length (start and end both 287.34 s) while 37.38 ran 22.5 s to the next lit start.

**After the fixes:** 5,928 of 6,024 units lit (98.4%, was 98.0%). Every title and closing line lights. No lit unit runs 3 s or more past its last good word (was 87). E.49 ends at 467.76 s, 32.74 at 554.10 s (was lit 95.7 s), 43-44.34 at 257.34 s (was 74 s). Starts, checked by cutting 3.5 s of audio and transcribing it: all 12 of the reviewer's early and late units start right (three on wording Avani's edition has, such as "Meanwhile" without "In the"). Of a fresh random 40, 39 start right and one starts a word early (35.94). 21 timing tests and the whole Python suite (44 tests) pass.

---

## Blockers

**1. A lit unit ran on to the next lit start. Dark units got no time. The sentence before them stayed lit.**  
*Answer:* Accepted. A lit unit now runs to the next unit's start only when that unit is lit and starts within 3 s of its last good word. Otherwise it ends 0.3 s after its last good word. Dark units then get a span of their own: from their own first good word where it falls inside the gap in order, otherwise shared by word count. A tap on one plays its own audio. 37.38 now ends at 273.00 s and 37.39 runs 273.18 to 287.34 s; 25.109 to 25.111 and 42.96 to 42.99 have spans of their own. Five dark units still have no span: four sentences Avani doesn't read, where the lit sentences either side run straight on. The fifth is a chapter 7 note. Each shares its start with the next lit unit. A lookup by time breaks the tie in favor of the lit unit.  
*Fixed in:* time_readings.py (the ends and dark-unit steps); test `test_a_paraphrased_dark_unit_gets_its_own_span`.

**2. Passages Avani adds kept the sentence before them lit, including the Epilogue's aarti.**  
*Answer:* Accepted. Two changes. A unit's good words must sit together: good words cut off from the unit's main cluster by more than 8 s are dropped. The text's "Amen" no longer anchors to the aarti's last "Amen" a minute later. And the end rule in finding 1 caps a lit unit at its last good word whenever a long unmatched stretch follows. E.49 ends at 467.76 s and nothing lights during the aarti. 32.74 and 43-44.34 end within seconds of their last words.  
*Fixed in:* time_readings.py (the cluster step and the ends); test `test_an_added_passage_before_the_closing_stays_dark`.

## Should fix

**3. Some starts landed early on the previous sentence's last word.**  
*Answer:* Accepted. The one-word step back is gone. When a unit's first words go unmatched, it starts after a long pause between the previous unit's last good word and its own first good word. The pauses considered are those at least 40% as long as the longest; of those, the one nearest where its head should begin by word count wins. On a tie, the later one wins. A heard word that sounds more like a dark unit just before (20.18's heading "Ishavasya Upanishad", heard as "ishagnation") than like this unit's head isn't taken as its start. All ten of the reviewer's early starts (2.60, 6.55, 20.19, 25.20, 36.96, 37.26, 39.114, 39.123, 50.80, E.22) now begin on their unit's own words, as does 40.32.  
*Fixed in:* time_readings.py (the starts step); test `test_a_start_after_unmatched_head_words_follows_the_longest_pause`.

**4. The pass rule was too tight.**  
*Answer:* Accepted.
- Sentences pass with 40% of their words good (was 50%).
- A unit of one or two words passes with one good word, kept only if its start falls in order between its lit neighbors.
- The closing line passes with 30%, since it's often heard garbled ("powders resign peace to all").
- Ordinals become cardinals on both sides, for every ordinal: "chapter 25th" and "chapter second" match "Chapter XXV" and "Chapter II". "(1)" read as "first" matches too.

Now all 48 titles and all 48 closings light. 8 of 252 headings stay dark (was 18): 2.99, 3.3, 13.16, 20.4, 20.18, 27.92, 33.128, 43-44.96, mostly names the recognizer mishears. 4 of 62 summaries stay dark: 2.2, 3.2, 4.3, 6.3.  
*Fixed in:* time_readings.py (MIN_MATCHED, MIN_CLOSING, words()); tests `test_ordinal_chapter_lines_light`, `test_a_two_word_unit_lights_with_one_good_word`, `test_a_garbled_closing_passes_at_its_lower_bar`, `test_numbers_and_ordinals`.

**5. The calibration couldn't support the bar it reported.**  
*Answer:* Accepted. Chapter 6, the lowest-lit chapter, is added to the whisper comparison. Over 301 units both recognizers lit in chapters 1, 11 and 6: median start difference 0.2 s, 78.7% within 0.5 s, 93.0% within 1 s (chapter 6 alone: 77.9% and 94.6%). Bars from 0.4 to 0.7 agree with whisper within a second at 93.0 to 93.8%. The bar is set by the lit share and the cut checks, not by this comparison. The reviewer's deeper point stands: both recognizers go through the same alignment. A shared alignment bug wouldn't show here. The cut checks in this review are the independent check.  
*Fixed in:* data/timings/calibration.json (rerun of calibrate_timings.py with chapters 1, 11 and 6).

## Nits

**6. One heard word could make three text words good.**  
*Answer:* Accepted. In the matched share, a heard word (or merged group) now counts once, however many text words it matched. 35.86 ("Stick quietly to one place.") is now dark. Avani skips it. One read sentence also went dark: 21.89, where Avani's edition drops "taken to task, i.e. he was", leaves it just under 40%. It keeps a span from its own first good word. A tap still plays it.  
*Fixed in:* time_readings.py (the check); test `test_one_heard_word_counts_once`.

**7. The 18-19 copy is stereo.**  
*Answer:* No change. The two channels are the same signal. AAC codes identical channels mostly as one. Little of the 128 kbps goes to the second channel. The copy is already on R2 under a key cached for a year; a changed copy would need a new key. If 18-19 is ever remade for another reason, it goes mono then.  
*Fixed in:* nothing.

**8. Dark units shared their start with the next lit unit (117 ties).**  
*Answer:* Accepted, resolved by finding 1: 4 ties remain, all on dark units with no span. A lookup by time favors the lit unit.  
*Fixed in:* time_readings.py (the ends and dark-unit steps).
