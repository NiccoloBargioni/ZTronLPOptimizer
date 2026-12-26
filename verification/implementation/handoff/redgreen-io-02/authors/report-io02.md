# Report: group IO-02 (indicator constraints as big-M rows), steps 1 to 7

Author: Fable 5.2. Scratch copy `S/pkg` (S = /private/tmp/claude-501/s/642156962994/scratchpad/io02).
Clock times are UTC, 2026-12-22. Logs in `S/logs`, kits in `S/kits/IO-02.k`.

## Open choices (each built one way; the other reading named)

1. **A binary fixed by its bounds carries an indicator** (against row IO-02.2's letter, "bounds [0, 1]"). Found
   by the corpus scan after step 6: 9 of the 39 MIPLIB files have indicators on integer columns that BOUNDS fix
   at 0 or 1 (10,078 indicators on columns with an FX line), and the letter refused all 9 as invalid models. Built (kit IO-02.6b): an
   integer column whose bounds are each 0 or 1 passes ([0, 1], [0, 0], [1, 1]). The Lean theorems ask `z = 0 ∨
   z = 1` of the point, which a fixed binary meets, so nothing unproved is built on; the binary's own
   contribution is taken out of the activity with its real bounds. Other reading: the letter (9 files not read).
2. **The M is rounded upward** (I6: it must not be below the exact one). Built: the activity from
   `RowActivity.maxActivityAbove` / `minActivityBelow` (outward by the structure's promise), then each sum by
   an error-free two-sum with `nextUp` when the rounding error is positive. Cost: exact when the sums are
   doubles (16 and 4 on the row's examples; all 145,563 indicators of the 25 corpus files compared came out
   exact); otherwise above the exact M by what `RowActivity` moves outward (one double, or two and the row's
   allowance) plus less than one spacing per sum, at most two sums. Test: `bigMIsNeverBelowTheExactValue`.
3. **`b + M` is rounded upward, the binary's coefficient downward** (mirrored for `≥`). With the indicator off
   nothing of the box is cut off. With it on, value 0 reads the row exactly; value 1 reads `aᵀx ≤ fl↑(b + M) − M`,
   never below b and above it by less than ulp(b + M) (0 when the sum is a double): a point of the row is never
   cut off; a point missing the row by less than that passes (1.2e-7 at b + M ≈ 1e9). Other readings: to nearest
   (cuts off half the time); or raise M until `b + M` is a double sum (not built: the rows do not ask for it).
4. **The binary in its own row gets the proved M** (I8 as corrected): for value 0 the binary's coefficient is
   added to the activity without the binary. Other reading: refuse such a row as unsupported. None of the
   corpus rows compared has its binary in it.
5. **A ranged row is read as an equality is**: `≤` half in place, `≥` half as `<name>_ge`, own M each. Other
   reading: unsupported. No file of the 39 has RANGES.
6. **The new row's name**: `<name>_ge`, with `_` added while a row of the file (or the objective, or a dropped
   N row, or an earlier new row) has that name. Other reading: an invalid model error naming both.
7. **A model error of the section is `.invalidModel` with the kind `.syntax(line:message:)`** at the
   indicator's line, the message naming the row. Other reading: a new diagnostic kind (a public enum case).
8. **A row of type N under an indicator is refused**, kept or dropped alike; an L or G row whose right-hand
   side is 1e20 or more (no finite side) is left as it is, since it has nothing to switch.
9. **`$` comments in the section**: at position 4 (after a complete line) and position 2 (field 3), where a
   declared column named `$…` is kept, as in BOUNDS. `IF` in any case; the value is read as a number (`1.0`
   passes). A section without lines reads as no section.
10. **A contribution above 1e15 counts as infinite** (`RowActivity`'s rule), so such a row is "unsupported".
11. **`MPSFormatTests.sectionsOutsideLinearProgrammingAreUnsupported` changed in step 1, not step 6**: its
    INDICATORS line `x x 1` is a syntax error by row 1. Through step 5 the refusal came at the end of the file,
    after its syntax errors, not at the header.
12. **Two repairs after a step's kit, each test-first with its own kit**: IO-02.6b (choice 1) and IO-02.7b (a
    side that comes out as 0 was −0).

## Before step 1

- `swift test --filter ZTronLPCoreTests` on the copy as given: `S/logs/core-before.log` (1140 tests, 128 issues,
  2:28 with the build); 79 failing names in `S/logs/core-names-before.txt`.
- Baseline of "a file without the section reads as before": the test `aFileWithoutTheSectionReadsAsBefore`
  holds six fingerprints (FNV-1a over every field of the read problem, doubles by their bits) taken with the
  reader byte-identical to `S/base` (`S/logs/IO-02.0-baseline-take.log` shows the values, `IO-02.0-baseline.log`
  the green run; 05:43:58 to 05:44:41): a written model with OBJSENSE MAX, a second N row, markers, a `$` comment,
  an objective constant, RANGES on the three row types, a negative upper bound (default options and
  `keepFreeRows`); a fixed-format model with blanks in names (fallback and `fixedColumns`); the two golden
  files `facility-location.mps` and `.lp`. The test is in the suite's filter at every kit.

## IO-02.1 — the section's lines (05:45:38 to 05:48:17, 2:39)

- Red `S/logs/IO-02.1-red.log` against a stub `indicatorLines(in:)` returning no line: `indicatorLinesAreParsed`,
  `aMalformedIndicatorLineIsASyntaxErrorNamingItsLine` (7 cases), `indicatorLinesAreSplitAsInTheOtherSections`,
  `indicatorLinesAreReadByColumnPosition`, `aMalformedLineIsRefusedBeforeTheSection` red.
  **Green before the code (a confirmation):** `theSectionIsStillRefusedWordForWord` (the refusal of before, with
  a line and for an empty section) and `aFileWithoutTheSectionReadsAsBefore`.
- Green `S/logs/IO-02.1-green.log`: 7 tests. `MPSFormatTests` 33 tests green (`IO-02.1-mpsformat.log`).
- Built in `MPSFormat.swift`: `Section.indicators`; `typealias IndicatorLine = (row:column:value:line:)`; the
  internal `MPSFormat.indicatorLines(in:fixed:)` (the test's entry: the same `parse` with `linesOnly`, which
  returns when the whole text is read); a line must have exactly four fields, `IF` in any case (as the types of
  ROWS and BOUNDS), a value read by the reader's `number` and equal to 0 or 1 (`1.0`, `+1` pass; `2`, `0.5`,
  `-1`, `one` are syntax errors with the line). `$` comments: position 4 (after a complete line) and position 2
  (field 3), where a declared column whose name starts with `$` is kept as the name (the BOUNDS rule).
  The refusal moved from the header to the end of `parse` (after ENDATA, crossed bounds and the size guard),
  word for word, also for a section without lines.
- **An existing test changed in this step, not in step 6:** `MPSFormatTests.sectionsOutsideLinearProgrammingAreUnsupported`
  fed `INDICATORS` the line `    x x 1`, which row 1 makes a syntax error. `INDICATORS` left its list; the
  refusal is tested in `MPSIndicatorTests`.
- What changes for a file with the section through step 5: a syntax error anywhere in the file (or a missing
  ENDATA, or crossed bounds) is now reported before the refusal, which used to come at the header.

## IO-02.2 — validation (05:49:12 to 05:49:52, 0:40)

- Red `S/logs/IO-02.2-red.log` (no stub needed: the tests go through `MPSFormat.read`): `indicatorsAreValidated`
  (11 cases) and `theSecondIndicatorOfARowIsNamedByItsLine` red. **Green before the code (a confirmation):**
  `indicatorsInOrderPassTheValidation` (it accepts the refusal of the section and only forbids an invalid model).
- Green `S/logs/IO-02.2-green.log`: 10 tests.
- Built: at the end of `parse`, after the integer default, the 1e20 mapping and the crossed-bounds check, so on the
  file's final bounds (the section may stand before the BOUNDS that decide; two cases give the bounds after the
  section). Each failure is `SolverError.invalidModel` with the diagnostic `.syntax(line:message:)` at the
  indicator's line (the reader has no other kind for a model error of a file; none was added) and the message
  "the indicator on row 'R' …": the objective; a row of type N; an unknown row; an unknown column; a column that
  is not integer or whose bounds are not exactly 0 and 1 (continuous in [0, 1], integer in [0, 3], [-1, 1],
  fixed at 1); a second indicator on one row (named at the second's line, with the first's line in the message).
- **What a row of type N other than the objective is to the reader:** dropped by default (its name is kept in
  `ignoredRows` so that COLUMNS, RHS and RANGES entries on it are skipped), kept as a free row with
  `ReadOptions.keepFreeRows`. An indicator on it is refused both ways (two cases).
- Refused here by the row's letter: a binary fixed by its bounds (case "an integer column fixed at 1"). **This
  was repaired after the corpus scan (kit IO-02.6b below):** the corpus has 9 such files.

## IO-02.3 — the M (05:50:54 to 05:53:38, 2:44, of which 1:49 the red build: a new file in the Core target)

- Red `S/logs/IO-02.3-red.log` against a stub `bigM` returning `nil`: `bigMFromActivity` (6 of its 8 expectations;
  the two `nil` ones hold on the stub), `bigMIsNeverBelowTheExactValue`, `theBinaryInItsOwnRowGetsTheProvedM` red.
- Green `S/logs/IO-02.3-green.log`: 13 tests.
- Built: `Sources/ZTronLPCore/IO/IndicatorRows.swift`, `IndicatorRows.bigM(activity:row:side:bound:binaryCoefficient:value:) -> Double?`
  with `Side` `.atMost` / `.atLeast`, and `sumUp`, `sumDown`.
- **How the M is kept from falling below the exact one.** The activity is `RowActivity.maxActivityAbove(row,
  withoutEntry: a_z, lower: 0, upper: 1)` (`minActivityBelow` for `≥`), which the structure promises is not below
  (above) the exact sum of the exact products and is exact when its error allowance is 0 and the sum is a double.
  The sums after it (`U − b`, and `U + a_z` before it for the binary in its own row with value 0) are rounded
  upward by an error-free two-sum (the sum to nearest, the exact rounding error, `nextUp` when it is positive):
  the smallest double not below the exact sum. Cost: the M is the exact one when the sums are doubles (16 and 4
  on the row's examples); otherwise larger by what `RowActivity` moved outward (one double for the rounding of
  its double-double, one more plus the allowance when the allowance is not 0) and by less than one spacing of
  the doubles per sum (at most two sums). A larger M is as good (I6). Test on rows whose sum is not exact:
  `bigMIsNeverBelowTheExactValue` (1 + 2⁻⁶⁰ as a maximum, as a difference, and the two mirrors: the nearest
  double is below the exact M in each, the result is the next one up).
- **The binary in its own row:** the proved M (I8 as corrected): for value 0 the binary's coefficient is added
  to the activity without the binary before b is subtracted (`x + z ≤ 4`, x in [0, 10]: 7, not 6; `x − z ≥ 4`:
  5, not 4). For value 1 it is the M over the row without the binary.
- `nil`: an infinite bound on a column the side needs, and a contribution above 1e15 in magnitude, which
  `RowActivity` counts like an infinite one (`largestSummedContribution`). Not tested here: the 1e15 case.

## IO-02.4 — a `≤` row (05:54:18 to 05:55:00, 0:42)

- Red `S/logs/IO-02.4-red.log` against a stub that returns the coefficient and the bound unchanged:
  `aLessRowHoldsExactlyWhenActive` (values 0 and 1), `aLessRowWithItsBinaryHoldsExactlyWhenActive` (values 0
  and 1), `theNewLessRowIsRoundedToTheSideThatCutsNothingOff` red. Green `S/logs/IO-02.4-green.log`: 16 tests.
- Built: `IndicatorRows.rewrittenAtMost(bound:binaryCoefficient:value:bigM:) -> (binaryCoefficient:, bound:)`.
  Value 1: coefficient `a_z + M`, right-hand side `b + M`; value 0: coefficient `a_z − M`, b kept.
- **The rounding of `b + M`.** The right-hand side is rounded upward and the coefficient downward (two-sums, as
  the M). With the indicator off the row then holds on the whole box, as in exact arithmetic. With it on:
  value 0 reads `aᵀx ≤ b` exactly; value 1 reads `aᵀx ≤ fl↑(b + M) − M` when the binary is not in the row, which
  is never below b and above it by less than one spacing of the doubles at `b + M` (plus one at `a_z + M` when
  the binary is in the row); equal to b when the sums are doubles (20 − 16 = 4 on the row's example). So no
  point of the row is cut off, and a point that misses the row by less than ulp(b + M) can pass at z = 1: with
  b + M near 1e9 that is 1.2e-7, near 1e15 it is 0.125. Rounding to nearest would halve that and cut points
  off half the time. Tested on b = 2⁻⁶⁰, M = 1.
- The grid: x, y in steps of 0.5 over [0, 10]², z in {0, 1}, 882 points per value; all sums exact.

## IO-02.5 — `≥` rows and equalities (05:55:57 to 05:57:01, 1:04)

- Red `S/logs/IO-02.5-red.log` against stubs (`rewrittenAtLeast` unchanged, `rows` empty):
  `greaterAndEqualRowsAreRewritten` (values 0, 1), `aLessRowStaysOneRow`, `aRangedRowIsRewrittenAsItsTwoHalves`
  (0, 1), `aGreaterRowWithItsBinaryHoldsExactlyWhenActive` (0, 1), `aHalfWithoutAFiniteActivityGivesNoRows`,
  `theNewGreaterRowIsRoundedToTheSideThatCutsNothingOff` red. Green `S/logs/IO-02.5-green.log`: 22 tests.
- Built: `IndicatorRows.rewrittenAtLeast(…)` (value 1: coefficient `a_z − M`, right-hand side `b − M`; value 0:
  `a_z + M`, b kept; rounded the other way round: right-hand side downward, coefficient upward) and
  `IndicatorRows.rows(name:lower:upper:binaryCoefficient:value:activity:row:) -> [Row]?`, `Row = (name:,
  binaryCoefficient:, lower:, upper:)`: a row with one finite side gives one row in place; a row with two finite
  sides gives its `≤` half in place and its `≥` half as `<name>_ge`, each with its own M; `nil` when a half that
  has to be switched has no finite activity; a row without a finite side (an L row with a right-hand side of
  1e20 or more) comes back as it is.
- **Ranged rows** take the equality's reading (two halves, own M each; I5 is I2 to I4 per half): tested on
  2 ≤ x + y ≤ 4 over the grid.
- Whether `<name>_ge` is free as a name is step 6's (the names are the file's).

## IO-02.6 — the reader converts (05:58:24 to 05:59:51, 1:27)

- Red `S/logs/IO-02.6-red.log` (no stub: the tests go through `MPSFormat.read`, which still refused):
  `anIndicatorFileReadsAsBigMRows`, `theConversionUsesTheBoundsOfTheWholeFile`, `unboundedIndicatorsStayUnsupported`,
  `aRangedRowOfAFileReadsAsTwoRows`, `theNewRowTakesANameThatIsFree`, `theBinaryInItsOwnRowReadsWithTheProvedM`,
  `anEmptySectionReadsAsNoSection`, and `indicatorsInOrderPassTheValidation` (made strict in this step: it must
  read) red. **Green before the code (a confirmation):** `lazyConstraintsAreStillRefused` (10 sections, each
  alone and after a section INDICATORS that reads; the message word for word).
- Green `S/logs/IO-02.6-green.log`: 29 tests.
- Tests of mine brought up to date in this step: `theSectionIsStillRefusedWordForWord` is gone (the section
  reads), `aMalformedLineIsRefusedBeforeTheSection` is now `aMalformedLineIsASyntaxErrorOfTheDocument`,
  `indicatorsInOrderPassTheValidation` no longer accepts a refusal.
- Built in `MPSFormat.swift`: the refusal is gone; the validation loop collects (row, column, value) by index;
  after the matrix is built and `refuseUnusableReadValues` has passed on the file as written,
  `convertingIndicators` runs when there is at least one indicator. It measures the rows with one `RowActivity`
  over the problem as read and the final bounds (after the reader's integer default: an integer column declared
  by a marker and given no bound is [0, 1]; one given a bound keeps 0 or what BOUNDS say, upper +∞ unless
  given; magnitudes of 1e20 and more are infinite), asks `IndicatorRows.rows` per indicator, replaces the
  binary's entry and the row's sides in place, and appends the `≥` half of an equality or a range after the
  file's last row, in the order of the indicators. A `nil` throws
  `unsupported("indicator row R needs a finite activity bound")`, R the row's name as written.
- **Row indices:** when the conversion runs, the tables the parser fills by row index that are still read are
  `rl`, `ru` and `rowNames`; all three are appended to together. `rhs`, `range`, `rowType`, `rowIndex`,
  `rhsGiven`, `rangeGiven` are not read after it. No existing row or column index moves; the matrix is rebuilt
  from the read one (entries already merged), so no position is summed twice and the rounded coefficients
  arrive as computed. The size guard (Int32) is repeated for the grown problem.
- **The new row's name:** `<name>_ge`, and while that is the name of a row of the file (a constraint, the
  objective, a dropped N row) or of a row appended before, an underscore is added (`r_ge_`). No file is refused
  for a name. Tested: `theNewRowTakesANameThatIsFree`.
- **The objective is left alone:** costs, the objective's RHS (the constant), OBJSENSE and the N rows are not
  touched; a binary's objective coefficient is as written (`anIndicatorFileReadsAsBigMRows`,
  `theBinaryInItsOwnRowReadsWithTheProvedM`: c = [1, 5], c0 = 3).
- A section without lines reads as no section (`anEmptySectionReadsAsNoSection`).
- Other refused sections: the same case of the header switch as before, word for word.

## The corpus after step 6 (06:00:23 to 06:02:04; again after 6b and 7b)

- The 39 files with the section are the 39 the first sweep refused for it (`.corpora/miplib2017/sweep/results-current.jsonl`);
  extracted from `collection.zip` by `unzip -p | gunzip` into `S/authors/scratch/corpus` (851 MB, removed at the
  end). Read by a scratch test (`S/authors/scratch/ScratchCorpusProbe.swift`, copied into the test target for
  the run and removed; in no kit), debug build, no solve. 682,631 indicators: 410,965 on L rows, 264,131 on E
  rows, 7,535 on G rows; 267,104 with value 1, 415,527 with value 0; no RANGES in any file.
- **After step 6** (`S/logs/IO-02.6-corpus.tsv`, 88 s): 30 read, 0 unsupported for an infinite activity bound,
  **9 refused as invalid models**: an indicator on an integer column fixed at 1 (8 files) or 0 (1 file) —
  fillomino7x7-0i line 49725, elitserienhandball14i 141639, elitserienhandball11i 141999, elitserienhandball3i
  142402, elitserienhandball13i 142399, gfd-schedulen25f5d20m10k3i 169765, amaze22012-03-15i 237374,
  mario-t-hard5i 426112, gfd-schedulen55f2d50m30k3i 467429. Hence kit IO-02.6b.
- **After IO-02.6b and again on the final state** (`IO-02.6b-corpus.tsv`, `IO-02.7b-corpus.tsv`, 87 to 124 s):
  **39 read, 0 unsupported, 0 errors.**
- **An exact check of the rewrite** (`S/authors/scratch/check_rewrite.py`, `S/logs/IO-02.7b-corpus-check.log`): for
  the 25 files under 11 MB the read problem was written back by `MPSFormat.write` and compared with the rows
  computed from the original file in rational arithmetic by a script of mine (row order and names, types, sides,
  every entry, column bounds and integrality): 145,563 indicators, 144 of them on fixed binaries, 8,572 halves
  with M = 0, **0 differences, and every number equal exactly**. The 14 larger files were read but not compared.

## IO-02.6b — a binary fixed by its bounds (06:03:02 to 06:05:38, 2:36, of which 1:31 the red build)

- Red `S/logs/IO-02.6b-red.log` against the parameter `binaryBounds` added and ignored:
  `aBinaryFixedByItsBoundsCarriesAnIndicator`, `aFixedBinaryInItsOwnRowGetsTheMOfTheOtherColumns` (0, 1) red.
  Green `S/logs/IO-02.6b-green.log`: 31 tests.
- Built: the validation accepts an integer column whose two bounds are each 0 or 1; `bigM` and `rows` take
  `binaryBounds` (default 0 and 1) and take the binary's contribution out of the activity with them, which
  is what `RowActivity`'s precondition asks (with 0 and 1 taken for granted, `x − z ≤ 4`, z fixed at 1, gave
  M = 5 where 6 is needed). The case "an integer column fixed at 1" of `indicatorsAreValidated` became "fixed
  at 2"; [0, 3] and [-1, 1] stay refused.

## IO-02.7 — the golden file (06:10:18 to 06:11:34, 1:16)

- Red `S/logs/IO-02.7-red.log`: `theGoldenIndicatorModelReads` red without the file. Green
  `S/logs/IO-02.7-green.log`: 32 tests.
- Built: `Tests/ZTronLPCoreTests/Golden/indicator.mps`, written by hand in the fixed columns: cap: x + 2y ≤ 6
  under `IF cap z 1`, need: x + y ≥ 2, x and y in [0, 5], z binary by a marker and BV. The M by hand, in the
  file's comment lines and beside the test: 5 + 2·5 = 15, M = 15 − 6 = 9, so cap reads x + 2y + 9z ≤ 15. The test
  checks 2 rows, 3 columns, the entry 9, the side 15, the other entries, bounds, integrality and costs, that
  the file reads the same by column position, and the row over a grid.

## IO-02.7b — no negative zero (06:12:50 to 06:13:29, 0:39)

- Noticed after step 7 in my own code: `sumDown` negated a sum, so a side `b − M = 0` came out as −0 (x ≥ 4
  with M = 4: `rl = −0.0`). Equal as a number; a writer would print `-0.0`. Red `S/logs/IO-02.7b-red.log`
  (`aSideThatComesOutAsZeroIsPlusZero`), green `IO-02.7b-green.log`: 33 tests. `sumDown` now subtracts from 0.

## The Core target after step 7 and on the final state

- `S/logs/core-after-02.7.log` (1172 tests) and `S/logs/core-after-02.7b.log` (1173 tests, 128 issues as before):
  the failing names are the 79 of before, name for name (`core-names-after-02.7b.txt` against
  `core-names-before.txt`: no difference); none is in `MPSIndicatorTests` or `MPSFormatTests`.
- Lint: no line names `MPSFormat.swift`, `IndicatorRows.swift` or `MPSIndicatorTests.swift` (`S/logs/lint-after.txt`,
  10 lines, all in other files; every one is also in the lint of `S/base`).
- The final state of the package is kit `IO-02.7b` (5 files: `Sources/ZTronLPCore/IO/IndicatorRows.swift` new,
  `Sources/ZTronLPCore/IO/MPSFormat.swift`, `Tests/ZTronLPCoreTests/MPSIndicatorTests.swift` new,
  `Tests/ZTronLPCoreTests/Golden/indicator.mps` new, `Tests/ZTronLPCoreTests/MPSFormatTests.swift`).

## Findings in code that is not this group's

- None that a test could hold: no `MPSIndicatorFindingTests.swift` was written.
- Outside what I may write: `README.md` lines 236 and 566 still say that the MPS reader refuses indicators.

## Not checked

- No solve of any indicator model, golden or corpus: nothing here says how the big-M rows behave in the
  simplex, in presolve or in branch and bound, nor what M4 (§7.3) makes of the M.
- The 14 corpus files above 11 MB were read, not compared with the exact rewrite. The exact check is a script
  by the same author as the code; it is a second implementation, not a second reader of the mathematics.
- A row with a contribution above 1e15 (choice 10) has no test. No release build was run; no timing beyond the
  debug reads above (splice1k1i, 127 MB: 12 s).
- No Lean was run or written; the floating-point rounding of the M and of `b + M` is argued in doc comments
  from the two-sum's exactness and `RowActivity`'s stated promise, not proved in Lean.
- The Bundle copy of the golden file is not what the test reads (it reads by `#filePath`).
- No review, no mutation run, as the brief says.
