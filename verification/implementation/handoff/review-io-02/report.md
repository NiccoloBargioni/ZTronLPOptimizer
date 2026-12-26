# Review of group IO-02 (indicator constraints as big-M rows), the whole group

Reviewer: Opus 5.5 · high (row IO-02.7). Tree: `REVIEW/tree`, the state after kit IO-02.7b.
Test file: `tree/Tests/ZTronLPCoreTests/ReviewIO02Tests.swift` — `ReviewIO02FindingTests` 3 tests
(red, 4 issues), `ReviewIO02ConfirmationTests` 12 tests (green). Run with the group's
`MPSIndicatorTests` (33, green) and `MPSFormatTests` (green): 81 tests, 12.4 s with the
incremental debug build, 0.9 s of tests (`review.log`).

**No high or critical finding.** On 2,792 generated indicator rows compared in exact arithmetic
nothing the indicator allows is cut off, and a file without the section reads bit for bit as
before the group (14 MPS files of the tree, fingerprints taken with the pre-group reader).

## Findings

### 1. Medium — a finite activity bound is refused and called "not finite"

- Where: `Sources/ZTronLPCore/IO/IndicatorRows.swift:57` and `:63` (`guard rest < .infinity …
  return nil`), `Sources/ZTronLPCore/IO/MPSFormat.swift:671` (the message), doc comment of
  `read` at `MPSFormat.swift:46` ("a row whose M would need the bound of an unbounded column is
  refused").
- What happens: a contribution above 1e15 (`RowActivity.largestSummedContribution`) is counted
  like an infinite one (the author's open choice 10), so `bigM` returns `nil` and the reader
  throws `unsupported("indicator row r needs a finite activity bound")`. The row `x + z ≤ 4`
  with x in [0, 2e15] has the finite maximum 2e15 and the exact M = 2e15 − 4 =
  1,999,999,999,999,996, which a double holds; the file is refused and the message says the
  row's activity bound is not finite, which is false. Row IO-02.3 asks `nil` "when the activity
  needed is infinite". A healthy file refused, with a false message: medium. (The author's
  corpus run met no such row: 39 of 39 files read.)
- How I know: ran it (`REVIEW-IO02 F1` in `review.log`).
- Smallest repair: keep the refusal (an M above 1e15 makes a row no simplex can use) but say
  what it is: when every bound the side needs is finite, the message names the 1e15 limit
  ("indicator row r has a term above 1e15 in magnitude"); amend the doc comment of `read`, the
  doc comment of `bigM` (already right) and row IO-02.3's wording. The other reading, computing
  M from an exact sum when only large finite terms are counted, reads such files at the cost
  of a second summation path.
- Test: `ReviewIO02FindingTests/aFiniteActivityBoundAboveTheSummedLimitIsNotCalledInfinite`
  (green under either repair: the file reads, or the message no longer says "needs a finite
  activity bound").

### 2. Medium (wording) — README says the MPS reader refuses indicators

- Where: `README.md:236` ("quadratic terms, SOS sets, indicators, general constraints, … throw
  `.unsupported`") and `README.md:566` ("No … indicator constraints or semi-continuous
  variables; the MPS reader rejects those sections"). Both are in the tree, as the author said.
- What happens: after the group the section INDICATORS reads; only a row without a finite
  activity bound is unsupported. Both sentences are false.
- How I know: read it.
- Smallest repair: line 236, "indicators are read as big-M rows (a row without a finite
  activity bound throws `.unsupported`)"; line 566, drop "indicator constraints" from the list
  and add "indicator constraints are read as big-M rows".
- Test: `ReviewIO02FindingTests/theReadmeNoLongerSaysTheReaderRefusesIndicators` (reads
  README.md; fails while either sentence stands, 2 issues).

### 3. Low — in a fixed-format file the indicator's own error is replaced by a wrong one

- Where: `Sources/ZTronLPCore/IO/MPSFormat.swift:64`, `if let retried = try? parse(text, fixed:
  true, …)`.
- What happens: a fixed-format file whose names hold blanks, with `IF LIM 1 Z 1` on a row that
  needs the bound of an unbounded column. Read by position it throws `unsupported("indicator
  row LIM 1 needs a finite activity bound")`. With the default options the free reading fails
  first, on the blank (`invalid model: line 6: a COLUMNS line needs a column and one or two
  (row, value) pairs`), the reading by position throws the indicator's error, `try?` drops it,
  and the user gets the syntax error of line 6, a line that is fine, and nothing names the
  row. By reading: the same for an invalid indicator (its error names the row; it is replaced
  by line 6's). The `try?` is older than the group (an SC bound or a refused section of such a
  file was already reported this way); the group adds the indicator errors to what it hides.
- How I know: ran it (`REVIEW-IO02 F3`).
- Smallest repair: in the fallback, when the reading by position throws `unsupported`, throw
  that error instead of the first (it means the whole file was read by position).
- Test: `ReviewIO02FindingTests/anIndicatorErrorOfAFixedFormatFileNamesTheRow`.

## The judge-first points

1. **Cut off or let through.** Nothing cut off. 40 files of 80 generated rows (seed
   0x1002_2026_1222; 2,792 indicators, 4,196 rewritten halves, 34,658 vertex cases): L, G, E,
   ranges on all three (negative on E), both values, the binary in its own row with
   coefficients of both signs and of 3e15 (a contribution `RowActivity` counts), fixed at 0 or
   1 by BOUNDS, coefficients 0.1, 1/3, 1e15, 1e15/3, 2^49 + 1, sides 2^60, −2^60, 1e19,
   2^53 + 2, 1e15 + 1, integer and continuous columns, bounds of 0 width, a column of
   coefficient 0 with no bounds. Each file was read with and without its section and every
   row compared in exact arithmetic (`ExactSum`): with z off, each half holds on the whole box
   (exact maximum and minimum); with z on, the half's threshold is never inside the row's; at
   every vertex, every point the indicator allows is kept. Let through: at most 0.99999998
   times (ulp of the new side + ulp of the new coefficient) beyond the row, never at a vertex,
   only for value 1; value 0 keeps b exactly. Rows without an indicator, columns, costs,
   bounds and integrality are bit for bit as without the section. The default path
   (`MPSFormat.read`, used by the facade and `Fixtures`) is the one tested. Also: HiGHS 1.16.1
   on the golden file as read and written out: optimum −1 at (x, y, z) = (2, 0, 1), the hand
   optimum of the indicator model.
2. **The rounding.** Sound. By reading: M = max(fl↑(fl↑(U⁺ + a_z) − b), 0) with U⁺ =
   `maxActivityAbove` (≥ the exact residual by its double-double low part and its allowance,
   which includes underflowed products); `sumUp` is an exact two-sum with `nextUp` on a
   positive error, so each step is ≥ the exact value; no overflow is possible (each summed term
   ≤ 1e15, |b| < 1e20; an `a_z` near 1.8e308 makes M infinite, hence unsupported). Side and
   coefficient are rounded to opposite sides for both types and values, so the on-threshold
   `b′ − a′_z` is ≥ the row's and the off row holds on the box. Ran: the fuzz above, b and M
   2^53 and more apart with opposite signs through `IndicatorRows.rows`
   (`bPlusMAcrossFiftyThreeBinadesIsRoundedToTheSafeSide`), a product that underflows (M =
   2e-323 > 0, `aProductThatUnderflowsStillGivesAnMAboveZero`). A contribution counted as
   infinite: finding 1.
3. **The binary in its own row.** Sound, all four cases (≤/≥ × value 0/1), coefficients ±1,
   ±3, 0.5, free and fixed at 0 and at 1: exact equivalence on a grid
   (`theBinaryInItsOwnRowInAllFourCasesAndFixed`); kit 6b's case `x − z ≤ 4`, z fixed at 1,
   reads with M = 6 (coefficient 5, side 10). The group tests 6b only on `IndicatorRows`
   directly: the reader's handing over of `binaryBounds` was untested (mutant M9).
4. **Fixed binaries (open choice 1).** Sound: the theorems ask z ∈ {0, 1} of the point, which a
   fixed binary meets. Fixed at the off value, the row is kept (not dropped) and holds on the
   whole box (`x + y + 16z ≤ 20` with z = 0); fixed at the on value, it reads as the row
   (`x + y ≤ 4`) (`aFixedBinaryOffKeepsARowThatHoldsOnTheBoxAndOnReadsTheRow`). Row IO-02.2's
   letter ([0, 1]) is not met; known, not reported again; the row's wording should follow.
5. **The other open choices.** 4 (proved M for the binary in its row): sound, point 3; refusing
   costs nothing on the corpus. 5 (a range as two halves): sound (I5 per half), tested in the
   fuzz with ranges on L, G, E; refusing costs nothing (no RANGES in the 39 files). 6 (names):
   sound; two new names can never collide even without `taken.insert` (a name `X_ge` followed by
   k underscores determines X and k), so mutant M8b is equivalent; a new name may equal a
   column's, which MPS keeps apart and the writer writes back
   (`newRowNamesNeverCollideAndTheProblemWritesBack`). 7 (`.syntax` kind for a model error):
   sound, a new public case would be the cleaner reading. 8 (N rows refused; a row with no
   finite side left as is): sound, an indicator on a free row switches nothing; tested
   (`aRowWithoutAFiniteSideIsLeftAsItIs`). 9 (`$` comments, `IF` in any case, the value read as
   a number): sound; `0x1` and `1D0` also read as 1 (Swift's `Double(_:)` and the Fortran
   exponent), harmless. 10: finding 1. 11 (MPSFormatTests changed in step 1): sound, its line
   `x x 1` is a syntax error under row IO-02.1.
6. **Unchanged without the section.** Read the diff: on a file without INDICATORS the only
   lines that run are the header switch (one case moved), the `$` predicate (`|| section ==
   .indicators`, false), the wrapper `parse` (`linesOnly` false), an empty validation loop and
   `if !switched.isEmpty`. Ran: the group's fingerprint test green; mine over the 14 MPS files
   of the tree (13 netlib fixtures, facility-location; default and `keepFreeRows`) equals the
   fingerprints taken with `MPSFormat.swift` put back to its pre-group state
   (`everyMPSFileOfTheTreeReadsAsBeforeTheGroup`; facility-location's value equals the group's
   own baseline). Appended rows: `rl`, `ru`, `rowNames` grow together; RHS and RANGES given
   after the section, a negative RHS on the objective and on a dropped N row, the error names
   and the writer (free and fixed) are right after the append
   (`theAppendedRowsKeepEveryTableByRowIndexRight`).
7. **Errors.** 3,000 mutated sections (seed 0xE770_7202): fields missing and added, unknown
   row and column, the objective, an N row, a continuous or a free column, values 2, 0.5,
   1e400, NaN, inf, `$`, keyword changes, tabs, the section twice, before ROWS, before COLUMNS,
   after ENDATA. No crash; 709 read, 2,225 syntax errors (172 invalid indicators, each naming
   the row of its line), 66 unsupported, each naming the row; a section after ENDATA changes
   nothing (`everyMutatedSectionReadsOrGivesAnErrorThatNamesTheLineOrTheRow`). Exception:
   finding 3 (fixed-format fallback).

## Checked and found sound (tests in `ReviewIO02ConfirmationTests`)

| Test | What it pins |
|---|---|
| `everyRewrittenRowKeepsWhatTheIndicatorAllowsInExactArithmetic` | judge 1 and 2, the exact fuzz |
| `theBinaryInItsOwnRowInAllFourCasesAndFixed` | judge 3; kills M9 |
| `aFixedBinaryOffKeepsARowThatHoldsOnTheBoxAndOnReadsTheRow` | judge 4 |
| `aProductThatUnderflowsStillGivesAnMAboveZero` | judge 2, underflow |
| `bPlusMAcrossFiftyThreeBinadesIsRoundedToTheSafeSide` | judge 2, b and M far apart |
| `newRowNamesNeverCollideAndTheProblemWritesBack` | choice 6, writer round trip |
| `theAppendedRowsKeepEveryTableByRowIndexRight` | judge 6, tables by row index |
| `aRowWithoutAFiniteSideIsLeftAsItIs` | choice 8; a coefficient-0 free column |
| `anIndicatorOnTheObjectiveIsRefusedAsTheObjective` | kills M19 |
| `theGoldenModelWritesOutAndReadsBack` | the file given to HiGHS |
| `everyMPSFileOfTheTreeReadsAsBeforeTheGroup` | judge 6, 14 files against the pre-group reader |
| `everyMutatedSectionReadsOrGivesAnErrorThatNamesTheLineOrTheRow` | judge 7 |

## Mutants (scratch/mutants/run.py; each source put back and compared with `cmp`)

| Mutant | Group's tests | This review's |
|---|---|---|
| M1/M1b no max with 0 (≤, ≥) | killed (`bigMFromActivity`) | — (harmless: a negative M = U − b is still valid) |
| M2 ≥ row with the ≤ row's signs | killed (10 tests) | killed |
| M3/M3b value 0 with value 1's side | killed | killed |
| M4 the equality's halves with one M | killed | killed |
| M5/M5b binary's own coefficient ignored | killed | killed |
| M6/M6b `sumUp` downward / to nearest | killed | killed |
| M6c M's last sum to nearest | killed (`bigMIsNeverBelowTheExactValue`) | killed |
| M7/M7b validation skips bounds / integrality | killed | — |
| M7c the letter [0, 1] only | killed | killed |
| M8 new row with the row's own name | killed | killed |
| M8b `taken.insert` removed | survives | survives: equivalent (point 5, choice 6) |
| **M9 reader does not hand `binaryBounds` over** | **survives (66 tests pass)** | killed (`theBinaryInItsOwnRowInAllFourCasesAndFixed`; the full run traps, signal 5) |
| M10/M10b nearest activity, not outward | killed | killed |
| M11 appended row without its other entries | killed | killed |
| M12 N row (kept) not refused | killed | — |
| M13 second indicator not refused | killed | — |
| M14 −0 repair reverted | killed | killed |
| M15 no `$` at field 3 | killed | — |
| M16 in-place lower side not written | killed | killed |
| M17 binary's old entry kept beside the new | killed | killed |
| M18 any finite value accepted | killed | — |
| **M19 "names the objective" check removed** | **survives** (still refused, as "a row the model does not have") | killed (`anIndicatorOnTheObjectiveIsRefusedAsTheObjective`) |

M9 is a real defect when it happens: with z fixed at 0, value 1 and a_z > 0 in its own row the
M comes out a_z too small and the off row cuts off the box (the own-row test fails on that case).

## Not checked

- No solve of an indicator model in this package (simplex, presolve, branch and bound, M4);
  HiGHS solved only the golden file.
- The MIPLIB corpus (not in the folder); the author's exact comparison of 25 files is not
  repeated. Row sizes in the fuzz: at most 4 other columns per row.
- The fixed-format fallback with indicator lines that read differently by position than by
  whitespace (finding 3 only for errors).
- No release build; no timing of large files.
- The Lean file `IndicatorRows.lean` was read in its report, not recompiled; the floating-point
  argument above is by reading and by the exact fuzz, not proved.
- Sources put back: `IndicatorRows.swift` and `MPSFormat.swift` compared byte for byte with
  `scratch/orig/` after every mutant and at the end (`cmp`, `shasum -c`: `review.log`);
  `MPSIndicatorTests.swift`, set aside for the pre-group build, equals the group's diff.
