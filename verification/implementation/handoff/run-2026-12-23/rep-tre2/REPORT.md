# Repair of §13.17 item 79 (a), the tolerance of a row that is a sum of rows

Author: claude-opus-5-6, 2026-12-23. PKG = `scratchpad/lanes/t2/pkg`, S = `scratchpad/rep-tre2`.
The numbers are from the logs named beside them.

## First: two things for the coordinator

1. **One expectation of a review is wrong and stays red**:
   `ReviewTRE02Step5ConfirmationTests.theTolerancesAreThoseOfTheDocumentation`, the last lines
   (line 298, `beyond`, 3 issues). It asks that a·x ≥ a + 1.1e-7·u closes x in [0, 1], x
   continuous. Proof that `false` is wrong there, in exact arithmetic: x = 1 + 1e-7 is inside
   the incumbent rule's room for a bound, and with a = 1000 it satisfies the row with no
   tolerance at all, 1000.0001 ≥ 1000.00000011. It is finding (ii) itself, asked for in a
   confirmation. The row of the matrix keeps that box too. The corrected twin is
   `ExtraRowToleranceTests.theToleranceOfAContinuousColumnIsTheRowsAndTheColumns` (green);
   Lean: `RowTolerance.lean`, `T2_the_room_is_needed`.
2. **One argument is needed in `TreeSearch.swift`, which is not mine**:
   `S/authors/needed-in-search.diff`. `keepProof` calls `DualProofRow.fromRay(ray, lp: lp)`; it has
   to hand over the search's tolerance, `feasibility: feasibility`. Without it a row is made
   for 1e-7, which is right for the defaults and too strict when the engine's
   `primalFeasibility` is larger. Its red test:
   `DualProofRepairFindingTests.theSearchMakesItsRowsWithItsOwnTolerance`. The diff also puts the
   real theorem names into that function's comment, which turns the review's
   `theCommentOfKeepProofNamesTheoremsThatExist` (step 6) green. Checked in a
   scratch copy (`S/logs/needed-tests.log`): with the diff both are green and nothing else in the
   two suites changes. It applies to `R`'s file as well (dry run at 12:21, after another repair had
   changed that file).

`S/lean/RowTolerance.lean` has to go to `R/verification/lean/` with the code: the comments name it.

## The claim and its proof (before the code)

`S/lean/RowTolerance.lean`, core Lean 4.36.0, compiles clean, 26 headline theorems on `propext`,
`Classical.choice`, `Quot.sound` only (`S/logs/lean-RowTolerance.log`). What was already in
`DualProofs.lean` (`R1_row`, `R5b_lower`, `R5b_upper`, `R4b_relaxation`) and `IntegerRows.lean`
(`R1_multiple`) is cited and not proved again.

- **T1** A point that holds row i within e_i holds the sum within Σ|y_i|·e_i, and no smaller
  number that depends on y and e alone does (`T1_sum_of_rows`, `T1_attained`). Refuted: one
  tolerance for the sum (`T1_one_tolerance_is_not_enough`).
- **T2 to T4** what `tightenExtra` gives a row: τ·Σ|p_j| over the continuous columns and the
  shares of the size of the terms, for the answer `false` and for each bound
  (`T3_propagators_allowance`, `T4_lower`, `T4_upper`). Refuted: the row's own tolerance covers the
  columns' room (`T2_the_room_is_needed`).
- **T5, T6** the coefficients' rounding, a share ε of each: Σ|p_j|·ε·M_j (`T5_relative`). Refuted: a relaxation
  relative to the constant covers it (`T5_the_constant_does_not_bound_it`).
- **T7** a column that cancels in the sum: the rows allow for its size, the sum does not show it.
  Refuted: the size of the terms that are left is enough
  (`T7_the_terms_after_cancelling_are_not_enough`).
- **T8** the whole way to the stored row; a closed box holds no admitted point, a bound that is
  set keeps each one (`T8_closed_box_holds_no_admitted_point`,
  `T8_bound_keeps_every_admitted_point`).
- **T9** a row of whole multiples of one number at a whole point can only be missed by what the
  next multiple outside the bound misses, mostly nothing (`T9_row_lower`, `T9_row_upper`).
  Refuted: it needs no tolerance (`T9_a_whole_row_can_be_missed`), and the same with a continuous
  column in the row (`T9_every_column_has_to_be_whole`).
- **T10** a row that can do nothing, seen without its allowance (`T10_closes_nothing`,
  `T10_lower_is_no_better`, `T10_upper_is_no_better`). Refuted: reaching the constant is enough
  (`T10_reaching_the_constant_is_not_enough`). T1 to T9 were proved before the code of the
  repair, T10 after the code of the early exit.

Not proved: anything about doubles. The rounding terms are argued in the comments of
`fromRay`, `misses` and `cleaned` with the measured worst cases below.

## (i) and (ii): `LinearPropagator.tightenExtra` (critical, high): repaired

One repair for both, in `Sources/ZTronLPCore/Model/Propagation.swift`: an extra row gets the
allowance of a row of the matrix, by the same code (`AllowanceSums`; the row's factors now stand
in one function, `emptySums`, used by both): τ·(u + Σ|a| over continuous columns), 3r·Σ|a·b|, and
the numerator of a bound widened by 2r.

That made a pass over the pool 3.3 times as long (36 → 120 ns a term), so a row that can do
nothing is now left before the allowance is summed: U ≥ atLeast and no term whose coefficient
times its range is more than U − atLeast. It changes no answer:
`aRowThatCanDoNothingIsLeftEarlyAndNothingElseMoves` hashes 20,000 passes bit for bit, and its
number was read before the early exit was written.

- Red → green (`S/logs/red-before.log` → `green-after.log`):
  (i) `anExtraRowKeepsAnExactlyFeasiblePointWithLargeValues`,
  (ii) `anExtraRowKeepsThePointsTheSameRowOfTheMatrixKeeps`, and with them the low finding F3
  `aPartialSumThatOverflowsDownwardProvesNothing`.
- **The rows of the matrix did not move by one bit**: `theRowsOfTheMatrixDidNotMoveByOneBit`, a
  fingerprint of propagations taken before the first change and unchanged since.
- Tests added (`Tests/ZTronLPCoreTests/ExtraRowToleranceTests.swift`): the defect
  `aPointTheRuleAdmitsStaysAtEverySize`; healthy input `aRowBeyondItsAllowanceStillClosesItsBox`
  (1 % beyond the allowance closes); `anExtraRowSaysWhatTheSameRowOfTheMatrixSays`; the twin.
- Pin re-read: `PropagationTests.anExtraRowTightensAndDetectsInfeasibility`, the bound of a
  continuous column ≥ 1 − 2τ is now ≥ 1 − 2τ − 2e-11 (read: 0.9999997999822344; the 2r of the
  numerator), old value in a comment.

## (iii) `DualProofRow.cleaned` (high): repaired

The constant falls by the larger of 1e-9·(1 + |constant|) and 2⁻⁵²·Σ|p_j|·M_j over the terms kept
(M_j the larger absolute value of the column's bounds, up to 1/r = 4.5e11) with 8r·|a·b| for each
term dropped at its bound b (the second part is a defect of the same kind, found on the way:
`aDroppedTermIsPaidForAtItsBound`).

- Red → green: `theCleanedRowKeepsAnExactlyFeasiblePointOfLargeValues` (missed by 4.9e-7 and
  4.9e-6 in its two cases).
- Tests added (`Tests/ZTronLPBranchAndBoundTests/DualProofRepairTests.swift`): the defect
  `theCleanedRowHoldsWhereverTheRowsDo` (3,000 problems of whole numbers up to 2e11: 0 missed with
  no tolerance at all; with the old relaxation more than 500), `aDroppedTermIsPaidForAtItsBound`;
  healthy input `aVeryLargeBoundDoesNotCostTheRowItsStrength` (bounds 1e6, 1e12, 1e18).

## (iv) `DualProofRow.fromRay` (high): repaired

A new stored field, `allowance` (internal, not compared by `==`): Σ|y_i| times what an admitted
point can miss row i by, which `cleaned` takes from the constant. **What a row can be missed by is
measured, not the plain τ·u_i**: a row whose columns are all integer and whose coefficients are
whole multiples of one number is at a whole point missed by a multiple of that number or not at
all. So the rows of pure integer models are, to the bit, what they were
(`theRowsOfAPureIntegerModelLoseNothing`, 400 models), and the review's confirmation
`theRelaxationLeavesTheRowItsStrengthInOtherUnits`, which the plain rule turns red (checked with a
mutant), stays green.
With it goes the part of a column that cancels in the sum, for values up to 1e6
(`dualProofCancelledReach`).

- Red → green: `aSearchWithDualProofsKeepsTheOptimumItFindsWithout`,
  `aPooledRowKeepsEveryPointTheIncumbentRuleAdmits` (the author's), and
  `theCommentOfFromRayNamesTheoremsThatExist` (I edited that comment).
- Tests added: `theAllowanceIsTheSumOfWhatTheRowsAreGiven` (by hand),
  `aRowOfWholeNumbersIsMissedByTheNextMultipleOrNotAtAll` (15 cases by hand), the defect
  `theRowKeepsEveryPointTheRuleAdmits` (6,000 points at the edge of the rule: 0 lost, more than
  300 with the old constant) and `aColumnThatCancelsIsPaidForUpToItsReach`; healthy input
  `aRowWithAnAllowanceStillClosesItsNode`, `theRowsOfAPureIntegerModelLoseNothing`.

## Do the added tests bite?

In a scratch copy with switchable mutants (`S/logs/mutants/summary*.txt`): 18 of the repair, 16
killed at the first run; the two that lived (no part for a column that cancels; no share for a
dropped term) got a test each and are killed. Of the early exit 4 mutants, all killed; three
more that only take it out or drop a condition that cannot matter live, as they should: they give
the same answers to the bit.

## What it costs

Rows that no longer close a node, counted in release builds of the two states
(`S/logs/search-*-models.log`, `reviews-*.log`, `instances-*.log`; the probes are
`S/authors/scratch/ZZ*Tests.swift`):

| models, `dualProofs` alone | before | after |
|---|---|---|
| the reviews' 300 mixed models, two node engines | 627 nodes closed | 627 |
| the same with `nodePropagation` too | 534 | 534 |
| the author's 100 integer models | 116 rows on 54 models, 114 closed | the same |
| the same with `nodePropagation` too | 7 rows on 6 models, 135 closed | the same |
| 600 models of six families, three settings | nodes, closed, iterations, values | equal in every number |
| 33 small MIPLIB 2017 instances, 600 nodes each | 18,405 nodes, 1,380 closed | the same |
| 1,500 models at the edge of the tolerance, default search | 2 worse than without the option | **0** |
| the same, most-fractional, no heuristics, dual / primal engine | 6 / 7 worse, 8 / 9 better | **0 / 0 worse, 0 / 0 better** |

Only the family built at the edge pays: 2,474 → 2,252 and 2,498 → 2,269 nodes closed before their
LP (9 %), and 14 and 16 of its searches run into the 400-node limit that did not before. They are
searches that do not end without the option either (85 and 84, the same with and without it now:
79 (h)); before, the rows that were too strict had ended them.

The forms of the slack compared on one set of rays (`S/logs/probe-before-*.log`: the brief's
plain Σ|y_i|·τ·u_i, the measured miss, the cancelled part paid for up to 0, 1e5, 1e6 or in full):
all equal on every family and on 36 instances (1,793 rows close their own node's box, 1,336 nodes
are closed by an earlier row); on the edge family 1,210 → 1,087 with the plain form and 1,085 with
the one built.

Time, release, the smaller of many runs on a loaded machine (`S/logs/passtime-both.log`):

- a pass over 1,000 rows of 50 terms that can do nothing: 34 to 37 ns a term before, 8 to 9 now
  (without the early exit it was 116 to 124);
- rows at their constant, which need their allowance summed: 9 to 13 ns a term before, 43 to 47
  now. A node has few of them: the pass ends at the first row that closes it;
- making a row (`fromRay` and `cleaned`), 24 instances with rays: 2.4 times as long in the median,
  0.3 to 21 µs more a ray, at most 0.1 % of the search.

## Whole targets before and after

`S/logs/<target>-before.log`, `-after.log`, `-names-before.txt`, `-names-after.txt` (the final state;
`first-round/` holds the runs before the early exit was added, with the same result; after the
branch-and-bound run one comment line got the names of T10, and the group's tests and the core
target were run again on that). The review
files were not in the baseline, so their red names appear as new.

| target | tests | red names before | after | gone | new |
|---|---|---|---|---|---|
| `ZTronLPCoreTests` | 1306 → 1322 | 90 | 92 | none | `aVeryLargeBoundCostsItsColumnNoTightening` (step 5, F4), `theTolerancesAreThoseOfTheDocumentation` (the wrong expectation) |
| `ZTronLPBranchAndBoundTests` | 1305 → 1394 | 237 | 254 | `aPooledRowKeepsEveryPointTheIncumbentRuleAdmits` (repaired), `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` (clock) | the 16 names of the reviews listed below, my two findings, `theSearchWithGomoryAndMIREnds` (clock) |

"Clock": `theSearchWithGomoryAndMIREnds` has a limit of 2 s and got no node solved in it (load
average 900); in the first round it was `aLimitOfTheCallerLeavesTheOldAnswer` and
`noTableIsBuiltWithTheFamilyOffOrAfterTheDeadline` instead, which compare seconds. Run alone all
four pass (`S/logs/clock-*.log`). No test that was green and holds a pin, an objective or a
status went red, but the one bound of `PropagationTests` named above. The tests that were red
before record the same issues line by line (`S/authors/scratch/issues-check.py`), except for two that a
time limit stops once more or once less: `theSearchForAPointFindsThePointOfParityModels` and
`whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine`; run alone three times, both pass
(`S/logs/clock-parity-*.log`). `aSearchOnThreeBinariesEnds` counts one issue more because the review's
step 7 brings a second test of that name. In a release build the group's tests give the same names, red and green,
and the same two fingerprints (`S/logs/green-after-release.log`).

## New findings (bare failing tests, `DualProofRepairFindingTests.swift`)

1. `theSearchMakesItsRowsWithItsOwnTolerance`: high behind the option and only with an engine
   tolerance above 1e-7 (a point the search admits is lost); needs the diff above.
2. `aColumnThatCancelsIsPaidForWhateverItsValues`: medium to low. z = 1e8 in a column that
   cancels and x = 0.7: the rule admits the point by its allowance for rounding only (each row is
   missed by 4e-4), the pooled row puts x ≤ 0.505. In exact arithmetic the point is not
   feasible. Paying in full would cost 4.4e-12 of the largest bound for each unit that
   cancels; a column without a bound cannot be paid for at all.

## What stays red on purpose (not in the brief)

All were red before me and are not of 79 (a), or are medium or low:

- step 1: `interiorPointReportsTheRayItsNodeEngineHas`,
  `everyRayPassesTheCheckOnRowsOfVeryDifferentScales`,
  `theRayIsInTheUnitsOfTheProblemHandedOver` (79 (c));
- step 2: `theRowOfAnyMultipliersHoldsAtAFeasiblePointWhateverTheirSpan` (79 (f): terms that
  cancel over 32 decades);
- step 3: `theTheoremsTheCommentsOfCleanedNameExist`. **The comments are true now**: my script
  (`S/authors/scratch/names-check.py`, the test's own pattern) finds every name in `R`'s
  `DualProofs.lean`. The test opens `verification/lean/DualProofs.lean` beside the package, which
  the lane copy does not have, so here it cannot pass; I did not run it in `R`;
- step 4: `oneRayAtDifferentScalesIsHeldOnce`, `aRowThatClosesABoxIsNotRefusedForOneThatDoesNot`,
  `aRowIsEqualToItselfWhateverItsNumbers`;
- step 5: `aVeryLargeBoundCostsItsColumnNoTightening` (F4, low), and the wrong expectation above;
- step 6: `aRayThatPassedTheCheckIsNotLostToARoundingErrorOnAColumnWithoutABound` (79 (c)),
  `aRowThatIsRefusedLeavesATraceInTheSummary`, `theCommentOfKeepProofNamesTheoremsThatExist` (green
  with the diff), and the confirmation `onMixedModelsTheOptionChangesNothingAndTheRowsHold` (red
  before me too);
- step 7: `aModelNodePropagationSolvesIsSolvedWithDualProofsBesideIt`, `aSearchOnThreeBinariesEnds`
  (79 (h)), `theTheoremsNamedForThePoolPassExist`, `theCommentsSayThatDualProofsCloseNodesToo`,
  `theRowOfUseAtTheLastNodeIsNotTheFirstToLeave`;
- the author's: `withBothOptionsOnTheModelsOfTheRowsTestLeaveRowsToCheck`,
  `theCommentOnTheDualProofsFlagSaysWhatTheFlagDoes`,
  `aRowCleanedAtTheTreesGlobalBoundsHoldsAtEveryFeasiblePoint` (79 (b): not what the code does).

## Not checked

- The rounding of the rule's own sums for rows of more than 2·10⁴ terms (argued up to there).
- A column that cancels with values above 1e6 or without a bound (finding 2 above).
- The effect of a tolerance other than 1e-7 on a whole search (the diff is not mine to apply).
- Rows that carry the cutoff (`usesCutoff`, TRE-03): `fromRay` builds none. Whoever builds them
  has to set `allowance` for the objective row as well.
- Several workers with a full pool, `presolve: .reduce`, whole MIPLIB runs.

## Files and kits

Sources: `Sources/ZTronLPCore/Model/Propagation.swift` (`emptySums`, `allowanceSums` calling it,
`tightenExtra`, `reach`), `Sources/ZTronLPBranchAndBound/DualProofPool.swift` (`allowance`, `==`,
`fromRay`, `misses`, `commonStep`, `cleaned`), `Sources/ZTronLPBranchAndBound/Constants.swift` (one
comment, `dualProofCoefficientRounding`, `dualProofCancelledReach`). No public declaration is new.
The four files the kits change were the same in `R` as in `S/base` when I compared them (12:21).

- `S/kits/REP-79a-i` and `REP-79a-ii` hold the same four files: one repair settles both. Built and
  tested on a tree of its own (`S/logs/kit-i-ii-tests3.log`): the author's (iv) test is still red
  there, as it should be.
- `S/kits/REP-79a-iii` and `REP-79a-iv` hold everything, 14 files: `cleaned` and `fromRay` were
  repaired together. **`REP-79a-iv` is the one to apply.**
- The author's `DualProofFindingTests.swift` is in the lane copy and not in `R`; the kits do not hold
  it because I did not change it.
