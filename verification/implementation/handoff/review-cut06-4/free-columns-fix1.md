# Fix cycle 1 of the free columns (Opus 5.5, max effort): the agent's report

Recovered from the agent's hand-back, 2026-12-12. 415,303 tokens, 89 tool calls, 35.6 minutes.
The brief is `free-column-fix1-brief.md` beside this file.

CUT-06.4 free-column fix, cycle 1: built and done as the brief decided. Tests first, then the step. No finding (no defect turned up), so there is no "MARK: findings" section. Nothing committed, nothing downloaded, no agents started. I wrote only in the scratch copy and in the delivery folder. It took about 35 minutes (10:27 to 11:02).

Before anything else, two things you need when merging:
1. The repository's test files changed during my run. CutReviewFindingTests.swift (10:32), CutTests+ReviewGaps.swift (10:29) and CutTests.swift (10:41) were edited by other sessions. My diffs are against the copy as handed over; GomoryCuts.swift in the repo is unchanged since the copy was made. I ran the repo's current versions of those three files against my change once, then restored the scratch copy:
   - CutTests: 173 green.
   - Findings suite: 53 tests, 79 issues before my change and 77 after. The red test now passes. The other issue that went away is in the new test `theDocsOnANodesBoundsOnTheTwoSourcesOfUnboundedAndOnAnEmptyCut`, line 1293 ("the doc of `.unbounded` names the row's case only"). My doc of `Refusal.unbounded` now names the second source, so that expectation passes. The test still fails on its other expectations. I did not edit it.
   - Logs: /private/tmp/claude-501/s/496794050816/scratchpad/repo-base-findings.log and /private/tmp/claude-501/s/496794050816/scratchpad/repo-tests-findings.log
2. I ran the lint with the repository's allowlist, copied into the scratch copy's Scripts/ folder (the copy had no Scripts/). The output shows only the two known UnscaledResolveTests items (C3, C6). The three Cuts.swift lines the brief expected do not appear, because the repo's allowlist now lists Cuts.swift 1e-5 ×2. Nothing from my files appears.

Changes, per file:
- Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift: 1636 → 1880 lines (diff +256 −15).
  - New: `private struct RowSide` inside Substitution, `payFreeColumns`, and `private mutating func pay(column:by:to:lp:)`.
  - In `gomoryCut`: the call after `substituteLogicals` and before `weakenedCut`. A refusal from the step is returned as the result. The flatMap closure now needs the explicit type `-> Result<Cut, Refusal>`, and I named gomoryRow's result `cutOfTheRow` to keep the line length.
  - Docs, all in plain sentences with Lean names that exist in GomoryFreeColumn.lean / GomorySubstitution.lean:
    - the new step, with why, sides, one pay, the order, guarantees, assumptions, a Cost: line and the precondition;
    - `Refusal.unbounded`, now listing its two sources;
    - a paragraph on the Substitution type;
    - gomoryCut: a new paragraph "The free columns are paid first", "What is guaranteed" (F3a, then R10 with R11/R12 and R6, then F4c, then A4d), and the refusals;
    - weakenedCut step 1's sentence on a column without a bound.
  - `weakenedCut`, `Cut.clean`, the two substitutions and `gomoryRow` are unchanged in code. I kept gomoryCut's doc free of "Cost:" and kept "integer, before any work", so the two source-reading finding tests that check those still fail as before.
- Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift: new, 641 lines, `extension CutTests`. It has 10 tests and private helpers prefixed `free…`, including a builder for a matrix that stores zeros and repeated entries as given. I did not touch any other test file.

The step's signature, in GomoryCuts.Substitution:
`mutating func payFreeColumns(of gomory: GomoryRow, lp: CompiledLP, bounds: Bounds) -> Refusal?`

The new tests, with their hand values. All inputs are dyadic, so the expected doubles are exact. "Error" means coefficientError.
1. anOrdinaryCoefficientOnAFreeColumnIsPaidByASideOfTheCut
   - Setup: ĉ = 0.75, E = 2⁻²⁰, one row 3x₀ + a·x₁ with one side, for (σ, a) ∈ (+1, 2), (−1, 2), (+1, −2), (−1, −2).
   - c′ = 0.75 + s·2⁻²⁰ with s = sign(σa), so s·(c′ − ĉ) = E.
   - Δ = 2E/2 = 2⁻²⁰. x₀'s error becomes 3·2⁻²⁰; the constant's becomes b·2⁻²⁰ (b = 1 for the lower side, 5 for the upper).
   - Also R8's own numbers: ĉ = 257/1024, E = 1/512, row 2x_k + y ≤ 3. Then c′ = 255/1024 (the right side), Δ = 1/512, y's error 1/512, the constant's 3/512.
2. theMultiplierAndWhatItSpreadsAreRoundedUpward
   - Setup: x₀ + 3x₁ + 3x₂ ≤ 3.
   - Δ = 2⁻¹⁹/3. Upward it is 0x1.5555555555556p-21; to nearest it would be …555p-21. x₀'s error is Δ.
   - x₂ and the constant get Δ·3 = 2⁻¹⁹ + 2⁻⁷². Upward that is 0x1.0000000000001p-19; to nearest the tie goes to 2⁻¹⁹. Rounding to nearest in either place fails the test.
3. aSmallCoefficientOfKnownSignIsBroughtToExactlyZero
   - Setup: ĉ = ±2⁻³⁰, E = 2⁻⁴⁰, which is below the floor of about 2e-6.
   - With the side whose direction leads toward 0: c′ = 0 and Δ = 2⁻³¹ + 2⁻⁴¹. x₀ gets Δ, the constant 2⁻²⁹ + 2⁻³⁹, and x₁ leaves `columns`.
   - With only the other side: the ordinary pay, c′ = ±(2⁻³⁰ + 2⁻⁴⁰), Δ = 2⁻⁴⁰. x₀ gets 2⁻⁴⁰, the constant 2⁻³⁸.
4. aSmallCoefficientOfUnknownSignIsBroughtToExactlyZeroByTwoRows
   - Setup: ĉ = 2⁻⁴⁰, E = 2⁻³⁰, rows x₀ + 2x₁ ≤ 4 and 4x₁ + x₂ ≥ 1.
   - First pay up to H = 2⁻³⁰ + 2⁻⁴⁰: Δ₁ = 2⁻³¹, x₂ gets 2⁻³¹.
   - Second pay down to 0: Δ₂ = 2⁻³¹ + 2⁻⁴¹, x₀ gets Δ₂. The constant's error ends at 2⁻²⁹ + 2⁻³¹ + 2⁻³⁹.
   - With the downward row only: c′ = 2⁻⁴⁰ − 2⁻³⁰, Δ = 2⁻³⁰, x₀ gets 2⁻³⁰, the constant 2⁻²⁸.
5. whichRowsHoldAFreeColumn
   - An equality row x₀ + 2x₁ = 3 with the small ĉ: two pays on the one row. x₀'s error ends at 3·2⁻³¹ + 2⁻⁴¹, the constant's at 9·2⁻³¹ + 3·2⁻⁴¹.
   - A stored matrix: one row holds x₁ twice (not used), one stores only a 0 on x₁ (does not hold it), one stores a 0 on x₀ (x₀ is not charged). Only 0·x₀ + 2x₁ + x₂ ≤ 8 pays: c′ = 0.75 − 2⁻²⁰, x₂ gets 2⁻²⁰, the constant 2⁻¹⁷.
   - Without that row: `.unbounded(column: 1)`.
   - A stored 0 next to the one real entry is not counted as an entry: the result is the same bit for bit.
6. theSideOfTheCutComesFirstThenTheLargerEntryThenTheLowerRowThenTheLowerSide
   - Rows x₀ + 2x₁ ≤ 4 and 4x₁ + x₂ ≤ 8. If row 0 pays, x₀ gets 2⁻²⁰; if row 1 pays, x₂ gets 2⁻²¹. The constant gets 2⁻¹⁸ either way.
   - Neither side of the cut → row 1. Row 0's upper side of the cut → row 0. A term on row 0 at lower → row 1. Both of the cut → row 1. Equal |a| → row 0.
   - Equality row: c′ = ĉ + E from the lower side, or ĉ − E when the upper side is the cut's.
7. aSecondFreeColumnIsPaidByARowWithoutTheFirst
   - Setup: x₁ (0.75, 2⁻²⁰), x₂ (0.5, error 0), rows 2x₁ + 4x₂ ≤ 4 and x₀ + 2x₂ ≤ 8.
   - x₁ is paid to 0.75 − 2⁻²⁰. x₂ picks up 2⁻¹⁸, then is paid by row 1 to 0.5 − 2⁻¹⁸. x₀ gets 2⁻¹⁸ and the constant 9·2⁻¹⁸.
   - Mirror (the second column has the lower index): the same numbers, with the columns exchanged.
   - Without row 1: `.unbounded(column: 2)`.
8. whatTheStepRefusesAndWhatItLeavesAlone
   - No row holds the column, or the row has no finite side: `.unbounded(column: 1)`.
   - ĉ NaN or ±∞, or E NaN, ∞ or −2⁻²⁰: `.notFinite`.
   - No free column with an error: nothing changes, bit for bit.
   - A free x₂ with error 0, in a row that is not used, keeps its numbers.
9. aColumnWithABoundIsNeverPaidHere
   - Columns [0, ∞), (−∞, 5] and [−1, 1] with errors: nothing changes, bit for bit.
   - This one passes on a do-nothing stub by its nature. The other 9 were red on the stub: 84 issues in red-new-tests.log.
10. theRowsOfAFamilyThatTouchesFreeColumnsKeepTheirCuts: the cut-level test below.

The cut-level models: 23 in all, the red test's model plus 22 more.
- What each asserts:
  - `gomoryRow` accepts the row: f₀ is the fraction of the basic column's value at the vertex, inside [0.01, 0.99].
  - Without the step, `weakenedCut` refuses `.unbounded` on a free column.
  - With the step, a cut comes back.
  - Its violation at the vertex is at least that model's measured floor.
  - It holds to 1e-9 at every feasible point of the grid: 9 to 279 points per model. The 10 models whose rows let the free column reach ±1e6 have 11 such far-out points each. In the others the rows bound the free column, so there are no far-out points.
- Basis and vertex:
  - Cancellation and ordinary models: x₀ and x₁ are basic, and both logicals sit at the side their status names. The vertex is (r/3, 0).
  - Own-column models: x₀ is at lower 0 and x₁ (free, integer) is basic. The vertex is x₁ = r/b.
- Violations at the vertex:
  - Cancellation (row of x₀; x₁ cancels; the cut is x₀ ≤ ⌊r/3⌋):
    - 3x₀ + 0.1x₁ ≤ 7, −0.7x₁ ≤ 0 (the red test's model): 0.999999993
    - 3x₀ + 0.3x₁ ≤ 7, −0.7x₁ ≤ 0: 0.999999993
    - 3x₀ + 0.1x₁ ≤ 8, −0.3x₁ ≤ 0: 0.999999996
    - 3x₀ + 0.7x₁ ≤ 10, −0.1x₁ ≤ 0: 0.99999999
    - 3x₀ + 0.2x₁ ≤ 11, −0.6x₁ ≤ 0: 0.9999999945
    - 3x₀ + 0.3x₁ ≤ 5, −0.1x₁ ≤ 0: 0.9999999975
    - 3x₀ + 0.1x₁ ≤ 7 with 0.7x₁ ≥ 0: 0.999999993
    - −3x₀ − 0.1x₁ ≥ −7 with −0.7x₁ ≤ 0: 0.999999993
    - −3x₀ − 0.3x₁ ≥ −8 with 0.7x₁ ≥ 0: 0.999999996
  - Ordinary (x₁ keeps a coefficient, e.g. −3x₀ + 0.15x₁ ≥ −6.000000007; x₁ reaches +1e6):
    - 3x₀ − 0.1x₁ ≤ 7, −0.7x₁ ≤ 0: 0.999999993
    - 3x₀ − 0.3x₁ ≤ 8, −0.7x₁ ≤ 0: 0.999999996
    - 3x₀ − 0.7x₁ ≤ 10, −0.1x₁ ≤ 0: 0.99999999
    - 3x₀ − 0.2x₁ ≤ 11, −0.6x₁ ≤ 0: 0.9999999945
    - 3x₀ − 0.1x₁ ≤ 7 with 0.7x₁ ≥ 0: 0.999999993
  - Own integer free column (row of x₁):
    - 0.7x₁ + 0.3x₀ ≤ 2: 0.9999999967
    - 0.3x₁ + 0.1x₀ ≤ 1: 0.99999999
    - 3x₁ + 0.7x₀ ≤ 7: 0.999999993
    - −0.7x₁ + 0.3x₀ ≤ 2: 0.9999999967
    - 0.7x₁ + 0.3x₀ ≥ 2: 0.999999978
    - with a second row x₀ − 0.2x₁ ≤ 1.3 (x₀ basic): 0.9999999772
  - Two free columns, with a row on x₂ whose logical is basic:
    - 3x₀ + 0.1x₁ + 0.2x₂ ≤ 7, −0.7x₁ ≤ 0, −0.3x₂ ≤ 0, 0.5x₂ ≤ 50: 0.999899993
    - the same with −0.5x₂ ≥ −50: 0.999899993
    - 3x₀ + 0.3x₁ + 0.1x₂ ≤ 8, −0.1x₁ ≤ 0, −0.7x₂ ≤ 0, 0.25x₂ ≤ 10: 0.999999996. This one needs the row outside the cut; without it the test asserts `.cleaned`.
- The 1e-4 lost in the first two two-free-column models is `gomoryRow`'s, not the step's. The row of x₀ carries x₂ with −2.2e-18. `shifted` eliminates it through the row outside the cut, and `settleSmallTerms` raises that logical's term to 2e-6 with bound 50. The step's own charges there come to about 1e-15. In those two models the outside row is not needed; I say so in the test's doc.

What moved: nothing that existed.
- CutTests: 170 green (160 + 10). `theCutsOfTheNetlibProblemsEndToEnd` passes with its counts unchanged.
- CutReviewFindingTests: 47 tests, 46 failing, `aRowThatTouchesAFreeColumnKeepsItsCut` passing unchanged; 69 → 68 issues. Every other issue has the same location and expression as the baseline run of the original code. The only message differences are in the source-reading finding tests, which echo the source of GomoryCuts.swift (now including the new code and docs).
- I ran findings.log with --no-parallel. Run in parallel, the large echoed messages interleave and lose lines.

Notes, not findings, so no tests written:
- A column with a NaN bound is not "free" under the brief's definition, so this step does not pay it. If it carries an error, `weakenedCut` still refuses it as `.unbounded`, as today. That is a refusal, not an invalid cut; it is noted in weakenedCut's doc.
- By the decided design, a pay to 0 charges Δ = (|ĉ| + E)/|a| to the other columns and the constant, even though only E/|a| of the multiplier is unknown. For rounding noise this costs nothing; for a real coefficient just below the floor it weakens the cut a little. None of my models showed a cost from it.

Not done: nothing from the brief is left. Housekeeping:
- Copies of lint.sh and tolerance-allowlist.txt remain in /private/tmp/claude-501/s/496794050816/scratchpad/pkgfix/Scripts/.
- The scratch copy is restored to the state delivered and rebuilt.

Files are in /private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-06-free-fix1/:
- files/Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift
- files/Tests/ZTronLPBranchAndBoundTests/CutTests+FreeColumns.swift
- GomoryCuts.swift.diff
- CutTests+FreeColumns.swift.diff
- red-finding.log (fails with `.unbounded(column: 1)`)
- red-stub.diff
- red-new-tests.log
- green.log
- findings.log
- findings-baseline.log (the original code, 69 issues)
- lint.log
- build.log
