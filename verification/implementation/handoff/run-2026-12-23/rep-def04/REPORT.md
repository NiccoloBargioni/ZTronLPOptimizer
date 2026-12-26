# REP-DEF04: repair of the reviewers' findings in the benchmark scripts (author: claude-opus-5-6)

Runs: `python3 -I <file>` for every test file. Baseline before any change: `logs/red-before.log`
(names in `.names`): 71 finding tests, 70 red; 107 confirmations, 106 green, 1 skipped. Selftests:
18 OK; exit 1 "STANDS"; 12 of 12.
- The finding that is green in place (step 2, `test_a_script_of_the_package_compares_the_dump_with_m2_expected`)
  is so only because the copied review files hold the text `.expected`: with `DEF04_SCRIPTS=S/base/Scripts/miplib` it is red.
- The skipped confirmation (step 2, `test_real_files_read_as_their_text_says`) looks for the corpus beside its old place. The
  reviewer's original, run from `authors/scratch/origin/` (with `authors/scratch/pkg` a link to PKG), is green.
- Edits in the 16 copied files: the one default of `DEF04_SCRIPTS` each (`logs/review-test-edits.diff`).

## Kit REP-verdict (step 7: critical 1 and 2, high 3)

### Finding 1 (critical): a point that cannot be read, or is gone, was a ✓
- `verdict.py`: `judge(checker)` says who judges the point: the checker; the runner's own measures when the checker was never
  asked; the runner's again, marked `(model not read)`, when the checker does not read this MODEL (INDICATORS and the like);
  nobody in every other case (point's file unreadable or gone, not written by the runner (`solutionError`), checker crashed,
  timed out, printed no answer, printed one that does not go with its exit code, model's file gone).
- Nobody: a ✗ stays ✗; everything else is `<value> ? (point not checked)`, category `unchecked`.
- `check` marks its error with `"unread": "point"` or `"model"`, read from the checker's line on stderr, which now says
  `the point <path> line N: ...` / `the model ...` / `cannot open the point ...`; file names without folders.
- `run-panel.py`: class counts have such a run apart (`..., ✗ 0, not checked 1`, printed only when there is one) and no longer
  as `solved`; a legend line for each mark that a cell has. A healthy summary is byte for byte as before.
- Green by themselves: medium 4 (the cell says which tick the checker did not give), medium 8 (no absolute path in the
  checker's error), low 12 (`accepted: false` without a reason).

### Finding 2 (critical): the record's objective was not compared with the point's
- `point_reasons` compares `checker.objective` with `record.objective` exactly (`fractions`), 1e-6 * max(1, |record|), the
  checker's own limit, plus a billionth of it for the rounding of the two doubles.
- Healthy: 20,000 random values, a quarter of them exactly at the checker's limit: none refused that the checker accepts
  (`test_noPointTheCheckerAcceptsIsRefusedForTheRoundingOfItsObjective`). On the 66 real points the largest distance is
  2.7e-16 relative.

### Finding 3 (high): a point claimed on a model proved infeasible was `?`
- `against_reference` tests `=inf=` and `=unbd=` before it asks for a value. `=inf=`: `optimal` or `feasible` is ✗, except an LP
  engine on an integer model (its relaxation may have points). `=unbd=`: `optimal` is ✗ (also an LP engine's: the relaxation of an
  unbounded model is unbounded), a stopped `feasible` stays `?`.
- Healthy: 172 real answers of LP engines on `=inf=` models in the first sweep keep their `?`.

### Verdicts that move (`logs/verdict-moves.log`, script `authors/scratch/verdict_moves.py`)
- The 66 real points: none. The 14,586 real records of the repository (21 files): none.
- The reviewer's 400,000 random records without an answer: 44,274; 1,601 are the rule of finding 3 (`?` to ✗), 42,673 are
  on `=inf=` or `=unbd=` lines with a value, which no .solu file has.
- 400,000 random records with an answer or an error: no record moved whose checker answered, whose objective agrees and whose
  reference has a value.

### Tried and taken back
- First version: a record that names a point's file and has no `checker` was "not checked" too. It cost one real verdict (label
  `d4`, a run of today's step 6, before there was a checker: `21166 ✓`). Taken out: a checker never asked changes nothing.

### Tests
- `selftest/test_rep_def04_verdict.py`: 20 tests: 13 red before the repair (`logs/own-verdict-before.log`), 7 healthy cases green before and after.

## Kit REP-store (step 8: critical F1 and F2, high F4, medium F3, F5 and F7)

- **F1.** `reference_from_store`: the checker is asked about the stored file before a strategy gets it as `--reference`, once per
  instance and stored file (`_stored`, by inode, size and time); only `accepted: true` is passed on. Otherwise the strategy runs without one, and
  one line says why (`reference none: the checker refuses the stored point (row)`, `... could not be checked (...)`).
- **F2.** Choice: the store belongs to the **default collection only** (`store_is_of`: the same file by any path). A run with another
  `--collection` neither reads nor writes it. Not keyed by collection: DEF-05 and DEF-16.7/16.8 read `solutions/<instance>.sol`.
- **F4.** Follows from F1. What the checker reads and the runner does not (`2D0`, a file that is not UTF-8): a runner that was given a reference
  and ended by itself before its first record is started once more without it, and the line says so. Never after a
  time-out, a memory kill or a first record.
- **F3.** A stored file the checker cannot read or open gives way to an accepted point; one whose check failed for another reason
  (time-out, crash, model not read) is left as it is, as before.
- **F5.** Whatever goes wrong in `offer_to_store` is one line, the half copy `.new` is removed, the record and the run go on.
- **F7.** The error records of a strategy whose runner took the reference carry `referenceObjective` too.
- F6 is left red (the owner's choice). Seen live: `22433` stored 21477.000000000004, then 21476.999999999985.
- Cost: one run of the checker per instance and stored file (0.07 s of processor time on `gt2` and `22433`, 0.6 to 0.7 s by the clock at load 600 to 900).
  No case refused that was taken before: live, 6 of 6 strategies of `gt2` and `22433` had their reference.
- Tests: `selftest/test_rep_def04_store.py`, 13 tests, 11 red before (`logs/own-store-before.log`), 2 healthy cases green before and after.

## Kit REP-reader (step 2, critical): fields on a section line were dropped

- `read_model`: a section line is the section's name and at most a `$` comment (NAME takes its words, OBJSENSE one sense). Any
  other field is exit 2 with the line: `RHS g 5`, `RANGES g 2`, `BOUNDS y 4`, `ENDATA g 5`. A `$` field that names a row or a column is
  data. A NAME line after ROWS or a later section is refused too (`NAME g 5` for a set named NAME was dropped the same way).
- Healthy: `authors/scratch/scan_collection.py` over the text of the collection (`logs/scan-collection.jsonl`): no section line with a
  field, no late NAME, no OBJSENSE line. The dumps of the 34 panel models (93 MB) and the 10 of `.corpora/miplib3` are byte for byte as before
  (`logs/dump-same-kit3.log`), 7.7 s of processor time before and after.
- Difference to the package: `MPSFormat.swift` still drops such fields (not touched, as the brief says).
- Tests: `selftest/test_rep_def04_checker.py`, `SectionLineTests`: 3 red before (12 sub-cases), 1 healthy case green before and after.

## Kit REP-selftest (step 5 high 1 and medium 1 to 3, step 3 high F1 and medium F3, step 1 medium 2, step 2 medium on floats, step 4 medium 6)

- `selftest-check.sh` rewritten: a case is one run of the checker, compared whole with a file written by hand. **40 cases** (12 before):
  15 points in two layouts against `<point>.json` (exit code and the whole JSON line), 6 dumps against `m1.expected` (new, the whole dump),
  `m2.expected`, `m3.expected`, 4 files that are not read (`m3-sc.mps`, `m1-section.mps`, `m1-cut.sol`, one that is not there): exit 2 and one line.
- New points just inside and outside the limits: a lower bound (`lo`), a lower side (`e2`), an integer value 9e-7 from 1, a header above
  the point's objective on the maximization. `m2`: e1 has 2.6 and 0.7 (`[13/5, 33/10]`, no double holds them; the other five intervals as they were).
  `m3`: `UP fr 8` before `FR fr` and `UP pl 9` before `PL pl` (the nine intervals as they were).
- The 15 answers were worked out by hand before the checker was asked; it agreed with all 15.
- `python3` is asked once for the interpreter: through the pyenv shim a start took 0.74 s, directly 0.03 s (whole script 50 s to 4.6 s at the same load).
- **A confirmation turned red by the new count**: step 5, `test_theSelftestPrints12Of12FromAnotherFolder` (it pinned the twelve cases that
  missed the mutants). Corrected twin: `test_theSelftestPrints40Of40FromAnotherFolder` in `selftest/test_rep_def04_selftest.py`. Row DEF-04.5 of the
  specification still says `12 of 12`.
- Tests: `test_rep_def04_selftest.py`, 3 tests; 19 checkers that lost one thing each, all red now; the old twelve cases missed 16 of the 18 that apply to them (`logs/own-selftest-before.log`).

## Kit REP-numbers (steps 1 to 5: a number too long or an exponent too large)

- `number()` looks at the size of the text before it computes anything: more than **500 characters**, or an exponent beyond **500** up or down, is
  exit 2 with the file's line and the first 40 characters of the number. The same function reads the models, the points and the headers.
- Why 500: a printed number is at most a sum of products of two, below 4,010 digits, under the 4,300 at which Python stops converting. The test builds that
  extreme (a number of more than 3,900 digits is printed and read back).
- One handler for everything else: an error nobody expected is exit 2 with one line `check_solution: internal error, <Type>: ...`; exit 1 only means "rejected".
- Green: step 1 `test_aNumberOfMoreThan4300DigitsIsReadOrEndsWithExit2`, `test_aHugeExponentIsRefusedAndNotExpanded`; step 2
  `test_a_value_with_five_thousand_digits_ends_with_exit_2_or_0_and_no_traceback`, `test_a_huge_exponent_ends_within_ten_seconds`; step 3
  `test_aBoundOfMoreDigitsThanPythonPrintsIsNoTraceback`; step 4 `test_aVeryLongDecimalEndsInTheJSONLineOrInExitTwoWithALine`, `test_aHugeExponentEndsTheCheckerInTime`;
  step 5 `test_anUncaughtErrorDoesNotExitWithTheCodeOfARejectedPoint`, `test_anAbsurdExponentIsAnsweredWithinFiveSeconds`.
- Own tests (`NumberTests`): defect `test_aNumberTooLongOrTooLargeEndsWithExit2InUnderASecond` (15 numbers in 5 places, each under a second of processor time),
  `test_anErrorNobodyExpectedIsOneLineAndExit2`, `test_theMessageShowsTheBeginningOfALongNumberOnly`; healthy `test_everyNumberInsideTheBoundsIsReadExactlyAndPrinted`.
- Cost: 194 real models (miplib3, the panel, the 150 smallest of the collection; 115 MB) give the same dump and exit code; 10.7 s of processor time before, 11.0 s after.
- `test_watchdog.py`: one of six runs on this tree had 1 failure of 18, while my dump comparison ran beside it; I had kept only the end of its output, so which
  test it was is not known. Eight more runs (four here, four on the base) were 18 OK. It loads `watchdog.py` and `sweep.py`, both unchanged.

## Kit REP-objective-line (steps 4 and 5)

- A line whose first field is `#` and whose next is `objective` (or `objective:`, `objective=`) must be `# objective <value>` and nothing else: anything else is
  exit 2 with its line. Every other comment stays one, also Gurobi's `# Objective value = 3` (then `reported` is null and the objective is not tested, as before).
- Green: step 4 `test_anObjectiveLineThatCannotBeReadIsNotTakenForAComment`, step 5 `test_anObjectiveLineThatIsNotReadIsNotAcceptedUntested`.
- Own tests (`ObjectiveLineTests`): defect `test_anObjectiveLineThatCannotBeReadIsRefusedWithItsLine` (10 headers, all accepted untested before),
  healthy `test_everyOtherCommentIsStillAComment` (11 headers, green before and after).
- Cost: the runner writes the line in this form only (`main.swift` line 247); the 21 stored real points I found all have it.
- A column named `#` stays out of scope (low, red).

## Kit REP-bounds-set (step 3 F2; step 2's medium on right-hand sides; step 3 F4)

- One rule for RHS, RANGES and BOUNDS: the first set name a section gives is its only one; a line with another name is exit 2 with its line
  (`a second set in BOUNDS: B2 after B1`), whatever row or column it names. Lines without a set name belong to the set. A row given twice keeps its own message.
- The brief said "as RHS does": RHS refused a second set only where it named the same row again; two sets with different rows were merged. That was step 2's medium
  `test_a_second_set_is_refused_also_when_it_names_other_rows`, so the same function closes both.
- **The package reads such a file differently**: `MPSFormat` reads a second bound set over the first and merges right-hand sides. Not touched.
- Header corrected (step 3 F4): only a UP bound below zero removes the lower bound 0, a UI bound does not; the package's reader does the same.
- Green: step 3 `test_aSecondSetOfBoundsIsNotReadOverTheFirst`, `test_theHeadersSentenceOnUpperBoundsBelowZeroHoldsForUI`; step 2 `test_a_second_set_is_refused_also_when_it_names_other_rows`.
- Own tests (`SetNameTests`): defect `test_aSecondSetIsRefusedInEverySectionWithItsLine` (15 files), `test_aDummyNumberThatIsTheNameOfAColumnIsNotReadOverAnotherColumn`
  (`BV x 1` with a column named `1` was read as a bound of column `1`); healthy `test_oneSetIsReadHoweverItsLinesAreWritten` (13 spellings of one model),
  `test_aRowGivenTwiceIsStillSaidToBe`, `test_anUpperBoundBelowZeroRemovesTheLowerBoundForUPOnly`.
- Cost: 344 real models (miplib3, the panel, the 300 smallest of the collection; 224 MB) give the same dump and exit code as before all kits
  (2 of them are not read before and after); 22.0 s of processor time before, 22.7 s after.

## The final state (kit `REP-final-2`; `REP-final` is the same without the last change of one of my tests)

- Rehearsed: base + the final kit gives my tree; the owner's `Scripts/miplib` (9 scripts, `selftest/`, `main.swift`) is still byte for byte the base, so it applies.
  The rehearsal found one of my own tests red where no runner is built (`test_aPointTheRunnerDoesNotTakeIsDroppedAndTheStrategyIsRun`): its second half
  is now `test_theBuiltRunnerDoesNotTakeThatPointAndItsStrategyIsRun`, skipped with its reason where there is no runner. The kits before `REP-final-2` hold the old form.
- Reviewers' tests: 71 finding tests, 70 red before, 30 red now (40 turned green). 107 confirmations: 105 green, 1 skipped in place (green from its original folder),
  1 red (step 5's "12 of 12", corrected twin beside it). `logs/green-after.log`.
- Selftests: `test_watchdog.py` 18 OK before and after; `runner-findings-selftest.sh` exit 1, STANDS, before and after; `selftest-check.sh` 12 of 12 before, 40 of 40 now.
- My tests: `test_rep_def04_{verdict,store,checker,selftest}.py`: 20 + 14 + 15 + 3 = 52, all green.
- Verdicts with the final checker (`logs/verdict-moves-final.log`): 66 real points, none moved; 14,586 real records, none moved.
- Live (`logs/final-live.log`, gt2 and 22433, three strategies, 10 s): 6 of 6 had their stored reference, 4 integer answers accepted and ✓, 2 bounds ✓.
- The scan of the collection was stopped by me at 1,049 of 1,065 files (37.3 GB of text; the 16 largest left out): no file has a field on a section line, a late NAME line
  or two set names in a section; the longest number has 21 digits, the largest exponent is 308. (`logs/scan-collection.jsonl`)
- `test_watchdog.py` failed once (1 of 18) in the 10 runs on this tree since kit 4, its detail not kept; the 8 runs here after it and 4 on the base were 18 OK.
