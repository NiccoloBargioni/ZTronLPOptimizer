# Review of DEF-04.5 (claude-opus-5-6)

The acceptance rule in `check_solution.py` is right at every edge I tried. No critical finding: no
well-formed point was wrongly accepted or refused. The weak part is the selftest, which judges
violations in one direction only. `check_solution.py` and `selftest-check.sh` are byte for byte the
same in kits 5 to 10, so all of this still stands in kit 10.

Tests: `findings/test_review_def04_step5_findings.py` (8 tests, all red),
`findings/test_review_def04_step5_confirmations.py` (10 tests, all green); output in `review.log`
(9 s and 12 s). `python3 -I -m unittest <file>`, the brief's form, cannot import either file (`-I`
takes the folder off the path). Use, from this folder:
`python3 -I -m unittest discover -s findings -p <file>`, or `python3 -I <file>`.

## Findings

### Critical: none

### High
**H1. The selftest stays green for a checker that judges no lower bound and no lower side of a row.** RAN.
`selftest-check.sh` 48-61 (the six cases); the rule is `beyond`, `check_solution.py` 419-423.
Test `test_theSelftestTurnsRedWhenNoLowerBoundAndNoLowerSideIsJudged`.
All bound and row violations in the spoiled points are above an upper end (`up` over -4, `l2` over
20). With the lower half of `beyond` removed the script prints `12 of 12`, exit 0; that checker
accepts x = -1000 for x >= 0 and 0 in a row >= 5. The code itself is right today; this script is
the only committed test of the rule. The row's words (one point per reason) are met, so this is a
gap of the row as much as of the build.
Smallest repair: a bound point below `lo` >= 1.5 and a row point below `g2` >= 4 (or `e1`), as
further cases or in place of one layout's repeat. The count then changes or the cases are swapped.

### Medium
**M1. A header above the point's objective is not tested.** RAN. `selftest-check.sh`, objective case.
Test `test_theSelftestTurnsRedWhenAReportedObjectiveAboveThePointsIsAccepted`.
m2 is a maximization; its spoiled header lies below the point's value. A checker without the `abs`
accepts any flattering header and gets `12 of 12`. Repair: a spoiled header on the other side.

**M2. Exit code 2 is in no case.** RAN. Test `test_theSelftestTurnsRedWhenAnUnreadableFileExitsZero`.
Mutants that end an unreadable file with 0 or with 1 both get `12 of 12`. `m3-sc.mps` is there for
it, but no committed script reads it, nor `m2.expected` and `m3.expected`: the tests of rows 2 and 3
exist only in the author's logs. (verdict.py reads the JSON, not the code, so it is not misled.)
Repair: run `m3-sc.mps` and the two `--dump` comparisons in this script.

**M3. The script's header is false for integrality: the accepted point does not lie "just inside" the limit.** RAN.
`selftest-check.sh` 13-14. Test `test_theAcceptedPointOfTheIntegralityCaseLiesJustInsideTheLimit`.
The accepted x2 is 1 exactly. A checker with integrality tolerance 0, which would refuse healthy
answers, gets `12 of 12`. Repair: an accepted point with x2 = 0.9999995, or correct the sentence.

**M4. A `# objective` line that is not exactly one number is accepted with the objective untested.** RAN.
`read_point`, `check_solution.py` 396-403 (step 4), made an acceptance by 457 (step 5).
Test `test_anObjectiveLineThatIsNotReadIsNotAcceptedUntested`.
Objective 1 with `# objective = 5`, `# objective 5 (best)` or `# objective`: exit 0,
`"accepted": true`, `"reported": null`. Not graded critical because the runner's `writePoint`
(read, kit 10) never writes such a line and the JSON shows `reported` null. It concerns points
written by hand or by another tool. Repair: a line whose second field is `objective` and that is
not one number exits 2.

**M5. An uncaught error exits 1, the code for "rejected".** RAN.
`number` 178, `decimal` 486, `main` 498-513. Test `test_anUncaughtErrorDoesNotExitWithTheCodeOfARejectedPoint`.
A number of more than 4300 digits, read (`x 0.111...`, 5000 digits) or written (`x 1`, `y 1e-5000`),
ends in a ValueError traceback, exit 1, no JSON. Promised: 2 and one line. A closed stdout does the
same (AttributeError in line 517; no test). verdict.py is safe: it wants the JSON.
Repair: lift the digit limit where Python has one, and catch every other exception in `main` with exit 2.

### Low
**L1. `x 1e999999999` does not end** (stopped after 15 s; the callers wait 900 s). RAN. `number` 178, seen in step 1.
Test `test_anAbsurdExponentIsAnsweredWithinFiveSeconds`. Repair: refuse exponents beyond a few thousand.

**L2. "A spoiled point differs from the accepted one in one value, one header or one line" is false for four of six.** RAN.
`selftest-check.sh` 12-13. Test `test_aSpoiledPointDiffersFromTheAcceptedOneInOneLine`.
`m3-bound`, `m2-row`, `m1-integrality` and `m3-missing-column` also change the header, as they must.
A false sentence is medium by the brief's scale; put here because nothing follows from it.

## The row, clause by clause
| Clause | |
|---|---|
| bounds and rows to 1e-6 max(1, abs(bound)) | met; exact at the edge, both sides, L, G, E and ranges |
| integrality 1e-6 | met; exact at the edge, negative values too |
| objective to 1e-6 relative | met differently: 1e-6 max(1, abs(reported)), absolute below 1. Header 0 needs it. Five nonzero reference values of the .solu file are under 0.01, the smallest 1.2e-7; for that one any header within 1e-6 passes. The verdict's own rule is wider (1e-4 + 1e-6), so nothing is lost |
| unknown name, missing column reject | met |
| exit 0, 1, 2 | met, except uncaught errors (M5) |
| selftest: one accepted point and one per reason on m1 to m3, both layouts | met; each reason on one model, in both layouts |
| prints `12 of 12` | met differently: the row's words give 14 runs; built as 6 reasons x 2 layouts, 24 runs. A fair reading |

Command: `bash Scripts/miplib/selftest-check.sh` -> `12 of 12`, exit 0 (also from `/`, from a folder
with a blank in its name, and with Python 3.9.6).

## Sound
- Independence: imports json, re, sys, fractions only; no `float(`, no `math.`; the one `round` is on a Fraction.
- All six reasons at once are listed in the documented order; a maximization keeps its sign.
- The fixed copies `--dump` the same as the free models, and every field stands in its fixed columns.
  The selftest itself does not compare the dumps.
- Real models: HiGHS 8 s on 48 (38 of MIPLIB 2017, 10 of MIPLIB 3, the latter not checked for their
  layout); it gave a point on 42; the checker accepted all 42 with HiGHS's objective
  (`scratch/real.log`). b-ball and pk1 sit at HiGHS's own limit of 1e-6 and pass.
- `read_model` on the 505 smallest files of the collection (packed size to 430 kB): 489 read, 16
  refused with exit-2 errors, 14 for INDICATORS and 2 for LAZYCONS; none crashed (`scratch/scan.log`).
  19 use the [0, 1] default, 7 have RANGES, 4 a negative upper bound; none a negative range, a
  constant or MAX. The package now reads INDICATORS, so those points go unchecked: seen in step 1.

## Mutants (`scratch/mut.log`, `scratch/mut2.log`)
39 valid ones, 16 killed, 23 survive. In the logs, `lower bounds never beyond` is a broken mutant (a
syntax error; repeated properly in mut2) and `max sense negates objective` changes nothing.
Killed: no upper end; upper tolerance absolute or without the floor of 1; tolerance 1.4e-6 and
0.7e-6; integrality only above an integer; objective untested, absolute, only above the header,
without its constant; unknown name; missing column (never, or only when all are missing); always
exit 0; E ranges ignored; marker columns continuous.
Survive: no lower end (bounds, rows, both), lower tolerance x1000, absolute, without the floor (H1);
objective only below the header (M1); unreadable exits 0 or 1 (M2); integrality tolerance 0 (M3) or
1.9e-6, measured from the floor, only below an integer, not on BV/LI/UI columns; E rows or G rows
never judged; bounds of integer columns not judged; objective without the floor of 1; tolerance as a
float; exactly one missing column only; and three of the reader: L ranges ignored, BV/LI/UI not
integer, no [0, 1] default. My confirmation tests hold the rule's edges against the main ones.

## Not checked
- Names with a blank in the fixed layout (refused, by the author's choice); files over 430 kB packed;
  that the refused files' package reading agrees.
- The dumps of the 489 files were not compared with a second reader, only the 42 HiGHS points.
- Time and memory on a large instance. How the runner, verdict.py and the store use the checker,
  beyond reading `verdict.py` and `writePoint`. The repairs named above were not built.
