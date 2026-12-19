# Review of PRE-14.2 (Opus 5.5 at high effort, 2026-12-13): the reviewer's report, then what the session ran

By the harness: 144,269 tokens, 26 tool uses, 9.3 minutes. Brief: `../brief.md`.

**Findings: 1 critical, 0 high, 0 medium, 0 low. 2 test gaps, each with a mutant that
survives and a test that kills it. The step cannot stand as it is because of the critical
finding.** The rest of the step reads right and runs green.

## Finding 1 (critical): moving a crossed end uses the verdict tolerance, so an infeasible problem comes back reduced

Where: `duplicateRows()`, "The verdict", in `PresolveRules+DuplicateRows.swift`.

Ends that cross by up to `rowMagnitudeTolerance(row: kept)` are moved onto the kept row's
end. That tolerance is the wide one meant for a verdict: τ times the largest magnitude of
either bound of the kept row, the far side included. The comment on that function says it
is wrong for a rule that removes. After the move the removed row is broken by |λ|·gap at
every point of the reduced problem.

Two examples, both measured (`Presolve.run` with `.duplicateRows`, `expandPrimal` at the
reduced point (0, 0), `maxViolation`):

- **A range row with a far end:** `−1e6 ≤ x + y ≤ 0` and `x + y ≥ 0.09`, x, y in [−1, 1].
  The tolerance is 1e-7·1e6 = 0.1 and the gap 0.09, so the merged row becomes
  `x + y = 0`. Row 2 is then violated by **0.09** at every reduced point. The two rows
  have no common point within 1e-7: the problem is infeasible, and a solve would return
  "optimal".
- **A ratio of 1000:** `x + y ≤ 0` and `1000x + 1000y ≥ 9e-5`. The gap is 9e-8, inside
  the kept row's 1e-7, so the merged row becomes `x + y = 0`; the removed row is violated
  by **9e-5** (900·τ). Here the problem is feasible within τ (at x + y = 9e-8), and the
  reduction forces a point that is not.

Context: the specification says "the row's verdict tolerance", so the defect is in the
row's wording as well as in the code; the author's report names part of it ("does not
read the removed row's own magnitude"); no Lean statement covers the move; the rule is
not in `.all`.

What should hold: a point that satisfies the reduced problem exactly satisfies every
original row within the feasibility tolerance. Tests:
`findings/PRE142ReviewFindingTests.swift`,
`aMoveOntoTheKeptEndStaysWithinTheRemovedRowsTolerance` and
`aMoveOntoTheKeptEndIsJudgedInTheRemovedRowsUnits` (both red).

**The session adds: the sentence that asks for this is the session's own.** It wrote
"where the two ends cross by no more than the tolerance of step 2 … the removed row's
end is moved" into §7.2 and row PRE-14.1, and "the verdict tolerance is the wide one"
into the author's brief, before the build. The wide tolerance is right for the verdict
and wrong for the move.

## Test gaps (tests in `mutants/PRE142ReviewGapTests.swift`)

1. `M1-deviation-times-ratio.diff`: the verdict's `E/|λ|` written as `E·|λ|`. All 223
   tests pass on it (the only near pair with a gap has λ = 1). Killing test:
   `aNearPairWithARatioBelowOneAndAGapInsideEOverLambdaIsNotInfeasible`
   (`2x1 + 2x2 ≤ 2000` and `x1 + (1 + 9e-11)x2 ≥ 1000 + 1.0005e-4` over [0, 1000]²; the
   point (0.9998e-4, 1000) is asserted to satisfy both rows within the verdict tolerance).
2. `M2-drop-record.diff`: `mergedEndRounding` without the removed row's own rounding
   number. Unnoticed because the step's tests only merge rows with exact bounds. Killing
   test: `theRemovedRowsRoundingNumberFollowsItsEndIntoTheKeptRow` (`x + y ≤ 10` and
   `3x + 3y + z ≥ 1` with z fixed at 0.1; the record is 2.8e-17 and must arrive over 3).

## Confirmations (the reviewer's)

- Run: the suite is green; the Lean file compiles with the standard axioms; the
  rounded-multiple path is needed (271 of the planted pairs need it; read against the
  test).
- Read, not run: the fused residual is λa − b; `4·2⁻⁵³·|b|` is exact for |b| ≥ 2⁻⁹⁶⁹; E
  skips residuals of 0 (`0·∞` is never formed) and is compared with
  `removalTolerance(row: removed)`; the verdict requires a finite E; the preconditions of
  `tighten` hold on the moved range; −0.0 ties keep the kept row's end; a pair is skipped
  when a row is crossed in itself, holds a NaN, or has a quotient that overflowed; the
  removal matches how `columnCount` counts (stored zeros included); the new case is in
  every switch; the plain postsolve branch keeps one basic column per returning row; the
  call sits after the fixed columns and before P2/P3; `.boundsOnly` stays the identity;
  the comments are true apart from finding 1.
- Not finding-worthy: a pair that fails the merge test and is provably infeasible is left
  alone (a missed verdict, and the doc says so); E and `tolerance + E/|λ|` are summed with
  round-to-nearest (measured, not proved).

## Not checked by the reviewer

That a merged end from the removed row, with the simplex solving to τ, breaks the removed
row by up to |λ|·τ (the specification's Lean statement allows it); the verdict when the
removed row carries a large `rowShift`; NaN in the matrix; P2/P3 on merged rows beyond
the planted family; cost per pass; any engine solve.
