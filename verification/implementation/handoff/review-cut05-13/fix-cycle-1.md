# Fix cycle 1 of finding 1 of the review of CUT-05.13 (the small terms on a column with one infinite bound)

Opus 5.5 at max effort, in a scratch copy of the package, tests first; 568,540 tokens, 150 tool
calls, 39.0 minutes. Saved by the orchestrating session on 2026-12-12 from the agent's final
message (a sub-agent cannot write its report file). The brief it worked from is
`fix-cycle-1-brief.md`. What the session checked and did is at the end.

## What was repaired
The finding (the author's and the reviewer's, graded high by both and by the session): a term
below the floor on a basic column with one infinite bound cannot be dropped and was raised to the
floor, at floor × distance. On the 13 bundled netlib LPs 63 of 620 cuts lost their whole violation
at the LP point to it and 385 lost more than 1%; 87% of the loss was on basic logicals.

Two changes, both decided by the session from measurements before the build
(NOTES.md, "The small terms on real problems"), Lean first
(`verification/lean/GomoryBasicLogicals.lean`, B1 to B6):

1. **`Tableau.wholeRow(ofBasicColumn: j)`** sets `rho[i] = 0` for every row whose logical is
   basic and is not the row's own column, before any entry is computed. `Tableau.swift` +39 −16,
   one line of code and the docs of `wholeRow` and `Row`, which cite `B2_logical_in`,
   `B2_entries`, `B3_row_identity`, `B4_basic_logical_multiplier`, `B4_own_logical_is_not_zero`,
   `B5_entries_move`, `B5_untouched_column`. `rho(position:)` is unchanged.
2. **`GomoryCuts.settleSmallTerms(_:structuralColumns:)`** keeps the γ of a term below the floor
   whose range is exactly +∞ and whose column is structural (`column < n`); `gomoryRow` passes
   `lp.n`. A logical without a range is raised as before; a range that is NaN or −∞ (hand-built
   terms only) is raised as before. `GomoryCuts.swift` +66 −35 (docs of `termFloor`,
   `settleSmallTerms`, `GomoryRow.terms`, `gomoryRow`, one sentence of `bounds(of:)`);
   `Constants.swift` +8 −4 (the doc of `termFloor`). Validity: a kept term is a term of the cut
   with the coefficient of `coefficients(of:)` (`G4_coefficient`, `W11_dropped_terms`).

## Tests first
- The two red tests failed as stated before any change (`../redgreen-cut05/cut05.13-fix1-red-findings.log`:
  63 lost and 385 weakened of 620; left side 4.0 against 1.0).
- Four new tests, red before the changes against the code with only the new parameter added and
  unused (4 tests, 25 issues, `cut05.13-fix1-red-new-tests.log`), green after:
  `aBasicLogicalHasNoEntryInTheRowOfAnotherBasicColumn` (a hand model through the test seam),
  `noRowOfTheNetlibProblemsHasAnEntryOnTheBasicLogicalOfAnotherRow` (1,538 rows; 40,017
  multipliers set to 0 that the solve had left nonzero, moving 179,600 structural entries; the row
  of a basic logical keeps its own entry −ρ_i, which is +1 to 1.2e-14; each row is an identity at
  the LP point), `aSmallTermWithoutARangeKeepsItsCoefficientOnAStructuralColumnAndIsRaisedOnALogical`,
  `aSmallTermOnAStructuralColumnWithoutARangeKeepsItsCoefficientWhateverItsDistance`.
- After the changes both red tests pass unchanged (netlib: 620 cuts, 0 lost, 0 weakened, the
  largest loss of a cut's violation 3.4e-9) and were moved, bodies identical, to
  `CutTests+ReviewGaps.swift`.

## Tests rewritten for the rule (old → new)
- `aSmallTermIsDroppedOrRaisedByItsCost`: x₁ in [0, +∞) basic at 0, γ list [floor, 0.5, 2] →
  [2⁻⁵³, 0.5, 2]; x₁ basic at 30, γ = floor and left side 1.2e-4 → its own γ and left side
  30·γ = 3.33e-15; a nonbasic column in [0, +∞), [floor, 0.5, 2, floor] → [2⁻⁵³, 0.5, 2, 2⁻⁵³].
- `theSmallTermsAreSettledAgainstTheLargestCoefficient`: "a range that is infinite is raised
  whatever the distance" → a structural column keeps 2⁻⁴⁰, a logical is raised to the floor; two
  logicals added so that "a raised term keeps its place" is still tested.
- `aRowMadeTrivialByWhatItDroppedIsRefused`: [2, termFloor·2] → [2, 2⁻²⁰] (x₂ in [0, +∞) is
  structural and keeps its term).
- `theWholeRowIsAnIdentity`: compared against the solve's ρ → against the ρ with those
  multipliers at 0; no basic logical appears but the row's own; 39 multipliers set to 0; 307
  entries on other basic structural columns (was 347), 425 columns left out (was 414).
- `afterTheSmallTermsTheLargestIsAtMostHalfAMillionTimesTheSmallest` (finding 4 of the review,
  wording) → `…IsALittleMoreThanHalfAMillionTimesTheSmallest`: the docs no longer say "at most
  5e5 … leaves a factor of 2"; they say every term is at the floor or above but those of
  structural columns without a range, and that over the others the largest is a little more
  than 5e5 times the smallest (500000.00000000002 beside a largest of 1; below
  500000.0000000001 wherever the floor is a normal double; worst found 5e5 + 7.8e-11 at a
  largest of 0x1.e8bd6668c271cp+0). The test asserts that bound exactly as a pair, that 5e5 and
  5e5 plus one double are not bounds, and that a structural term without a range is the
  exception. Green, moved to `CutTests+ReviewGaps.swift`: finding 4 is settled by it.

## Left alone on purpose
`theCostOfRaisingSmallTermsIsMeasured` (15 of 50 expectations fail, 19 issues) and
`theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured` (18 of 55, 42 issues) are records of
the rule before the repair; their numbers were not touched. The author re-records them.

## Found on the way (one finding, not repaired)
`aMultiplierSetToZeroDoesNotGiveAColumnWithoutABoundAnEntry` (`CutReviewFindingTests`): change 1
can refuse a row that had a cut. Where the multiplier of the solve made the entry of a column
exactly 0 by cancelling the component of a basic logical against another, setting that component
to 0 gives the column an entry; if the column has no bound and no row eliminates it, the row is
`.unbounded`. Built by hand through the test seam (a factorization of another matrix: ρ = (1, ε,
ε), two free nonbasic columns with (1, −1) in rows 1 and 2). Green against the code before the
change (`cut05.13-fix1-finding-before-change.log`), red after. Not seen on the data: on netlib
and on the 70 generated problems no row's refusal changed (620 cuts and 425 refused, 416 for the
fraction and 9 for no term; 36 refused, all for the fraction). Only `.unbounded` was built and
tested. Change 2 cannot add a refusal.

Also noted, no defect: on netlib 54,269 kept terms sit in 592 of the 620 cuts, most at 1e-18 to
1e-14 of the largest γ, 4,637 below 1e-20, the smallest 1.1e-120 (scagr7).

## State the agent delivered
`swift build` without warnings; `CutTests` 119 tests, green but the two record tests;
`CutReviewFindingTests` 23 tests, the 22 it did not write failing as before (29 issues) and the
new finding; `Scripts/lint.sh` the three known lines of `Cuts/Cuts.swift`. Not run: the whole
test suite.

## What the session checked and did (2026-12-12)
- Read the code lines of the two changes: one line in `wholeRow`, one condition in
  `settleSmallTerms`, the parameter passed by `gomoryRow`.
- Eight mutants in the scratch copy, 119 tests each (`../redgreen-cut05/cut05.13-fix1-mutants.tsv`):
  nothing set to 0; the row's own logical set to 0 as well; every other logical's multiplier set
  to 0; a logical without a range kept as well; every small structural term kept; nothing kept;
  the first logical counted as structural; `gomoryRow` saying every column is structural. Each
  fails at least one test besides the two record tests (the last one exactly one,
  `aSmallTermWithoutARangeKeepsItsCoefficientOnAStructuralColumnAndIsRaisedOnALogical`). With
  either change taken out alone the netlib red test fails: both are needed.
- The new finding is graded **low** by the session: it takes two roundings of a solve that
  cancel exactly (with the rounding on the other row alone the row is refused before the change
  as well), and no row of the 1,538 of netlib or of the 70 problems is in that case. It stays
  open with its failing test.
- What the cycle does not reach is in NOTES.md, "The small terms on real problems": the two red
  tests measure the cut of `gomoryRow`; end to end, by a probe, 46 of the 620 netlib cuts are
  still lost to §6.7's own raise, which is the owner's choice and CUT-05.14's finding.
