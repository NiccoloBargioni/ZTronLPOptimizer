# Fourth repair pass of the search (rep-search4), 2026-12-23

Model: `claude-opus-5-6`. Lane: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`; base: `S/base`.
Times are UTC. X = `S/authors/scratch`. Line numbers are of the lane's files at the end.

## Before (unrepaired code)

- `S/logs/red-before.log`, names in `S/logs/red-names-before.txt`: 12 names red.
- The search filter: `S/logs/ZTronLPBranchAndBoundTests-before.log`, 36 names in `…-names-before.txt`. The run
  passed 20 minutes and was stopped at 21:54 by its task id; still open then: the last cases of
  `noNodeIsCutOffBelowItsCutoff`; `thePrimalSearchHoldsNoIncumbentBelowTheOptimum` had not started.
  Against the 33 names of the hand-off: two more are of `ZTronLPSimplexTests` (`aRunIsTheSameEachTimeInOneProcess`,
  `theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies`: the filter's word `SimplexOlderFinding` reaches that
  target too), one is the new test of B, one reads the README (`theReadmeNamesTheFinalCheckAmongTheNumericalFailures`).
- `ZTronLPOptimizerTests`: `…-before.log`, 115 tests in 84 s, 11 names red.
- `ZTronLPSimplexTests`: `…-before.log` (run on build 5, whose simplex took the old steps).
- Probes: `X/before/` (roots, trace, c12, healthy 1,300 models, hostile 2,200 models; primal and dual).

## A. A finite bound for a model that has none

Cause. The root run is one run on the engine's scaled copy. It takes an LP for solved when every reduced cost is within
the dual tolerance, and the checked bound then reads a column without a bound as far out as `boundBox` (1000·max(|x|, 1)):
a number, where the objective falls for ever by less than the tolerance for each unit. The engine's own `solve` of the same
LP says `.unbounded` with a ray that holds in whole numbers (the DEF-01 repair); the search never asked it. And for an
integer model `unverifiedRootRay` asked `rayCheck` again, which refuses that ray.

Repair (`BranchAndBound.swift`, before the switch on the root's outcome): an integer model whose root ends `.optimal`,
unproven, with a checked bound that falls when the reach is doubled (`CompiledLP.boundRestsOnTheReach`,
`NodeLPStrategy.swift`) has its relaxation solved once, whole, as given; an "unbounded" of that solve whose ray holds
(`unverifiedRootRay`, now by `CompiledLP.provingRay`) is the root's answer and goes the way of group UNB-01. A pure LP had its
whole solve already; its "unbounded" is now read. The interior point keeps the ray of its presolve's record
(`InteriorPointAnalysis.presolveRay`, package). Proofs used, none new: `the_loop_is_unbounded` (ThinRays.lean),
`unbounded_of_exactRay` (RayCheck.lean), `mi_unbounded_of_point_and_ray` (UnboundedInteger.lean).

Red to green: `aModelThatFallsForEverIsNotGivenABound` 8 and 16, `aModelWhoseFallNoEngineSeesIsNotGivenABound`.
New, green: `aModelWhoseRelaxationFallsForEverIsUnbounded`, `withoutAProvedRayNothingIsCalledUnbounded`,
`aHealthySearchSolvesItsRootOnce`, `aRayProvedInWholeNumbersIsAProofForTheSearch`.

**Still red, on purpose: entry 1.** Its fall is 3·2^-26 = 4.47e-8 for each unit, below the dual tolerance 1e-7. No engine of
the package calls its relaxation unbounded, and HiGHS 1.16.1 does not either: `Optimal`, -4.47e-8, for the LP and for the
integer model, at its defaults; `Unbounded` at 1e-9 (`X/before/thin-highs.txt`; the same for entry 2). The brief's "HiGHS
calls these relaxations unbounded" holds for 8, 16 and the second model. This is the open point of §13.17 item 28 (a): a true
ray whose fall is below the tolerance. Were it to be "unbounded" too, one line does it: `Simplex.provenPresolveRay` asks
`provingRay` for a fall of any size; that takes the answer away from HiGHS's, so it is the owner's.

Cost: 0 whole solves on 2,600 healthy searches (below); 1 root in 160 searches of the test.

## B. `.optimal` on a point only the checker's rule admits

Cause, by the trace of cancel-34: the leaf's point (12.48) misses a row by more than the rule for incumbents allows and by
less than the checker does; the nodes that hold the better points of that kind (3.31, 4.81, 10.56, 11.78) were closed as
infeasible by the node engine, which reads the sides at 1e-7 of its scaled copy. The tree's proof is of the points of the
narrower rule.

Test first, red: `SearchRepair4FindingTests.anOptimalAnswerIsTheOptimumOfOneOfTheTwoRules` (cancel-34 and cancel-128, primal and
dual; the models are the review's, `grp/tre01/scratch/models/cancel.txt`).

Repair: the point stays, its bound stays, and the word is `.optimal` only where a second search shows it. That search runs on
the model with every side moved out by what the checker allows (`FinalCheck.widened`), with the answer's objective to beat
(`objectiveToBeat`, a package option), stops at its first point, and takes at most max(100, 4 × the nodes of the first).
Nothing found: `.optimal`. A better point the checker accepts, or no end: `.feasible(stoppedBy: .searchExhausted)` (or the
limit that ended it) with one warning ("the point is not called optimal"). Lean: `S/lean/WiderRule.lean`, compiled with
the 4.36.0 binary, axioms `propext`, `Classical.choice`, `Quot.sound` only: `accepted_iff_in_the_widened`,
`nothing_better_than_the_answer`, `a_better_point_is_a_proof_against`; refuted: `the_optimum_as_written_bounds_no_accepted_point`,
`an_empty_leaf_holds_an_accepted_point`, `an_incumbent_of_the_wide_rule_is_not_optimal`.

Measured on the 2,200 hostile models, primal and dual (`X/before/hostile.txt`, `X/after/hostile.txt`): 11 of 4,400 answers
moved, all from `.optimal` to `.feasible(stoppedBy: .searchExhausted)`, every point, objective and bound the same to the
bit; plantedmixed-52, 672, 891 (both engines), 745 (dual), cancel-34 (both), cancel-128 (primal), edgeinf-134 (dual). HiGHS on
the model widened by 0.95 of the checker's allowance has a better point for each: 11.99996 for 16.4213; -29.58163 for -29.57784;
-6.49078 for -6.48817; 5.97436 for 5.98145; 3.31 for 12.48; -8.07 for 8.93; -8.95927 for -7.25247. One of the seven is the
answer HiGHS gives at its defaults (672: -29.5778423; infeasible at 1e-9): there the word is weaker than HiGHS's.
The other 90 answers that carry the event and were `.optimal` (44 primal, 46 dual; 50 and 782 among them) still are: the
second search found nothing better.

## C. One model, two optima: the table

Planted mixed models of the review and 155, 778. HiGHS 1.16.1 at its defaults and at tolerances 1e-9 (exact gap); the package
with every default, node engine primal / dual (before this pass; "f" now `.feasible(stoppedBy: .searchExhausted)`); then the
package with ONE primal tolerance for its node LPs and its incumbents (`Tolerances.primalFeasibility`), 1e-6 and 1e-9, where
primal and dual agree on every line, with the presolve's rules and without (all as measured with the snap of rule 6, below, as it is now). "Own rule":
the optimum among the points the rule for incumbents admits, by HiGHS at 1e-9 on the model with every row side moved out by
1e-7 of the row's unit, the bounds of the continuous columns by 1e-7, and the bounds of the integer columns at the last whole
number within 1e-7 (`X/ownrule.py`).

| model | HiGHS default | HiGHS 1e-9 | own rule | package, primal / dual | at 1e-6 (both) | at 1e-9 (both) |
|---|---|---|---|---|---|---|
| 52 | 12.0 | 22.8158 | 12.0 | 16.4213 f / 16.4213 f | 12.0 | 22.8158 |
| 63 | infeasible | infeasible | 4.99999991 | 8.99999991 / 8.99999991 | 4.99999991 | infeasible |
| 67 | infeasible, with a point worth -52.119 | infeasible | -36.1192 | -44.1192 / -44.1192 | -52.1192 | infeasible |
| 85 | infeasible | infeasible | -16.7012 | -13.6985 / -16.7012 | -16.7012 | infeasible |
| 155 | 0.0708855 | 0.0708855 | -0.298806 | 0.0708855 / 0.0708855 | -0.298806 | 0.0708855 |
| 271 | 25.4488 | infeasible | 16.4156 | infeasible / infeasible | 16.4156 | infeasible |
| 406 | infeasible | infeasible | -25.0000016 | -21.4228 / -21.4228 | -25.0000007 | infeasible |
| 536 | 39.5265 | infeasible | 39.5265 | 39.5265 / 39.5265 | 39.5265 | 44.0281 |
| 772 | -11.4181 | infeasible | -11.4181 | infeasible / infeasible, now -7.91615 / -7.91615 | -11.4181 | infeasible |
| 778 | 4.69264 | 10.7202 | 4.69264 | 10.7202 / 4.69264 | 4.69264 | 10.7202 |
| 793 | -31.6196 | infeasible | -31.6196 | -25.9349 / -25.9349 | -31.6196 | -25.9349, `.feasible` |
| 980 | infeasible | infeasible | 10.9999999 | 16.4340 / 16.4340 | 11.0000008 | infeasible |

(155 is one of the review's two models without presolve rules: there the dual engine has -0.2988 and the primal 0.0709.)

What decides between the package's two values is which of three readings of a side is asked: the node engine's (1e-7 of its
scaled copy; its "infeasible" closes a node), the rule for incumbents (1e-7 of the row's own unit) and the checker's (1e-6
relative). HiGHS reads its node LPs and its incumbents at one number, `mip_feasibility_tolerance` = 1e-6.

**One tolerance for both was measured, and it does not decide it.** At 1e-6 the twelve lines agree with each other, and with
HiGHS's default on 52, 536, 772, 778, 793 (and with its point on 67) but not on the others. Over all 2,200 hostile models
(4,400 searches, both columns with every repair of this pass; `X/after/hostile.txt`, `X/after/hostile6.txt`, `X/agree.py`):

| | today | one tolerance of 1e-6 |
|---|---|---|
| models where primal and dual differ | 9, and one by its time limit | 10 (others) |
| `.optimal` or `.infeasible` that is HiGHS's at its defaults, at 1e-9 or at both | 4,237 | 4,155 |
| such an answer that is neither of HiGHS's | 144 | 213 |
| failures | 0 | 4 |
| the 1,300 healthy models (2,600 searches) | | every answer, node and iteration as today |

It moves the edge and does not remove it: the family is built 0.9e-7 off its sides, the change takes those models off the edge
and puts others on it. So no change of the search's tolerance was made; `oneModelHasOneOptimumWhicheverEngineSolvesItsNodes`
(155, 85, 778) and `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` (63, 67, 85, 406, 793, 980) stay red. What
would decide it is a mechanism: an "infeasible" of a node that says by how much (its ray's gap against the tolerances of the sides
it uses), and a node kept open where that is less than the rule for incumbents allows. That is the owner's to order, with the
question which reading `.optimal` promises.

**One decision was read at another tolerance than its neighbours, and is changed: rule 6 of the presolve**
(`PresolveWorkspace.integerSnap`). It rounds the bounds of an integer column inward, and it kept a whole value only within 1e-9
of the bound, where the rule for incumbents admits one that misses it by 1e-7, rule M1 keeps one within 1e-7
(`boundTighteningSnap`, made so on 2026-12-20 on the owner's word, for the same reason: §13.17 item 42 (a)), and HiGHS keeps one within its
feasibility tolerance (`ceil(lower - feastol)`). A lower bound of 9e-8 became 1 while a row could still be missed by 9e-8: hair-225
answered 6, the optimum of neither reading. Now the snap is the larger of the run's feasibility tolerance and the old one. No new
mathematics: `ceil_round_keeps_admitted_point`, `floor_round_keeps_admitted_point` (BoundTightening.lean, S8).

Measured on the whole hostile family (2,200 models, primal and dual, `X/after/hostile-build5.txt` against `X/after/hostile.txt`): 96
answers moved for it, of 48 models (plantedmixed 23, hair 23, edgeinf 2): 88 to the optimum by the package's own rule, 4 from
"infeasible" to a point that is not that optimum (772, hair-164), 4 within the gap; none away from it:

| of 4,400 searches | before | after |
|---|---|---|
| the answer is the optimum by the rule for incumbents ("own rule") | 3,415 | 3,503 |
| "infeasible" where that rule has a point | 792 | 714 |
| `.optimal` with another value than that optimum | 116 | 106 |
| equal to HiGHS's answer at its defaults | 3,719 | 3,793 |
| equal to HiGHS's answer at 1e-9 | 3,889 | 3,805 |
| equal to neither | 138 | 144 |

("Neither": three models left it, hair-35, hair-225 and plantedmixed-598, the last "infeasible" before where HiGHS has -9.84101 at
both tolerances, as the package now; six entered it, each "infeasible" before: hair-23, plantedmixed-201, 329 and 939 with the
optimum by the package's own rule, hair-164 and 772 with a worse point.) 772 shows the contradiction: the
row -0.0012·x = 1.08e-10 makes x = -9e-8, a whole number was read there to 1e-9, and the model was "infeasible" with the presolve
rules and -7.91615 without them; x = 0 misses that row by 1e-10. On the 58 hair models whose own bounds are such values, 16 of them
pure integer: the best whole point by enumeration in fractions is the answer of 14 of 32 searches before and of 32 after
(`X/hairagree.py`). The 1,300 healthy models: no answer, bound, point, node or iteration moved.

Red to green: `aBoundAndASideAHairOffWholeAreReadTwoWaysInOneAnswer` (both engines: 4, HiGHS's). New:
`IntegerBoundSnapTests` (`aWholeValueWithinTheToleranceIsKept`, `aBoundFurtherOffIsRoundedInwardAndAWholeOneStays`,
`aBoundIsReadAlikeWhereverItComesFrom`), `SearchRepair4Tests.aBoundAHairOffAWholeNumberKeepsTheOptimum`.
CP-SAT reads such a bound at 1e-9 still (`CPModel.swift`, `scaledFloor`), as it reads such a row: the open point of item 62.

## D. The root LP of wide-131

Cause (`X/after/d-0.log`, a trace of the engine on the old code). The entry the phase-2 ratio test leaves out as no pivot is left
out as no limit too. After the presolve column 3 has an interval of 5.7e-6. In the clean-up run of the primal method column 8
enters with a step of 673 (scaled); column 3 has the entry -5.9e-8 beside 1.14, below the pivot tolerance (1e-7 of the largest),
is not read, and lands at -3.9e-5. The next pass goes back to phase 1, repairs it, and phase 2 takes the same step again, 100 times:
"primal feasibility could not be maintained" after 400 iterations (600 in the engine's own solve), and the search says that the root
LP did not finish.

Repair, in `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift` alone (two lines of doc in `SimplexEngine.swift`): once a run has come
back from phase 2, a step that would carry the variable of such a left-out entry past its bound by more than the feasibility
tolerance (`carriesALeftOutVariableOut`) gets the look the engine already has for a step that nothing else limits: the ratio
test down to `fragilePivotFactor` of the pivot tolerance, with the refactorization and the count that go with such a pivot. A run
that never came back takes the steps it always took. Cost: O(rows) for each phase-2 iteration after a return.

After: the engine's own solves of wide-131 (primal method, with and without the presolve) end `.optimal` -3.8948422604825774 in 9
iterations, `.numericalFailure` after 600 before; the default search `.optimal` -2.9283112893997956 in one node, with either node engine
(HiGHS: the same). Red to green: `theRootLPOfASmallBadlyScaledModelFinishes`, and an open finding of the review of CUT-11,
`CutReviewFindingTests.aResolveEndsWhereAColdSolveTakesFewPivots` (with the look switched off red again, `X/small-0.log`).
New: `LeftOutEntryTests` (2). How often the look is asked for: 3 of 7,000 searches of the families (wide-131 with both node engines,
cancel-193 with the primal: 4,248 to 4,146 iterations, the same answer), and in none of 200 runs on the 100 smallest models
of MIPLIB 2017 (root and one node, 3 s, primal and dual; `X/after/real.txt`), so no iteration moved there.
The whole simplex target on the last build: 895 tests, the 89 red names of the checkout with REP-cutoff, none new and none gone.

One older test turned red by it, `CutTests.aResolveEndsAtTheBudgetOfTheLPWithTheRows`: its re-solve (seed 317), which it needs to run to
the budget, now ends `.optimal` after 37 iterations (4,440 with the look switched off). Its own comment says that another LP is needed
the day this run ends. Twin: `SearchRepair4Tests.aResolveEndsAtTheBudgetOfAnLPThatDoesNotEnd`, on seed 1590. The records of group CUT-11
have four such LPs, 317, 569, 1590 and 2660; 1590 is the only one of them that still runs to its limit. Of the seeds 1 to 600 (522 have a
re-solve) none runs to its limit now and one fails, 448, as in those records, where seven failed or ran to it (`X/after/scan1.log`; the
engine of now, so not this repair alone).

The pivot tolerance of phase 2 has one place now, `phase2PivotTolerance(factor:)`, read by the ratio test and by the look: the same
product in the same order, so no bit moves (lint D14 had counted a second raw 1e-12).

## E. The medium ones

| test | state | what |
|---|---|---|
| `aPureLPWhoseSecondSolveIsStoppedByTheClockAnswersWithTheStop` (F3) | green | A limit that ends the second whole solve of a pure LP ends the search: `.feasible(stoppedBy:)` with the point where the final check takes it, else `.noSolution(stoppedBy:)`; the bound is the root's checked one, or none. |
| `aSearchThatDroppedItsNodesIsNotInfeasible` | green | A node given up because its LP claimed to be unbounded is counted (`SearchTree.dropNode`); a tree that runs empty without a point after one ends `.numericalFailure` and says how many and where. |
| `theSearchsUnboundedAnswerToAnLPHasAPointToCheck` | green | `.unbounded` of a pure LP comes with a point the final check takes: the engine's, or that of one solve with every cost zero; no point in that solve: `.infeasible`; neither: `.infeasibleOrUnbounded`. |
| `aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched` | green | A search under `.reduce` that ends without a point after it dropped candidates runs once more with `.boundsOnly` in what is left of the time, as the root of a pure LP already did. |
| `theDefaultSolveKeepsTheOptimumBehindTwoSlackColumns` | red | Not repaired. Rule P5 moves a slack column's bound into the row and the postsolve divides by its entry: an error of 4e-12 beside 20,797, over 1e-6. HiGHS's own presolve stops at the same 0.0605. It takes an error carried with each bound, a mechanism. |
| `aSearchAtAWideGapEndsWithAProof` | repaired; the test itself is not in this tree | It is in group TRE-03's step 4 (`handoff/run-2026-12-23/tre03/step4/ReviewTRE03Step4Tests.swift:167`), not applied yet. Shown here through `BranchAndBound` by a test of the same models, red first (`S/logs/red-wide-gap.log`: model 17, dual node engine, -2 with the bound -3.0000000000000018): `SearchRepair4FindingTests.aSearchAtAWideGapThatClosedEveryNodeIsOptimal`. A node the engine ended at the cutoff hands over the cutoff where its checked bound misses it by no more than the objective of an answer may be off (`TreeSearch.reaches`, 1e-9 relative, only under a slack cutoff); it handed over the bound itself, and the tree that ran empty missed its gap by four units in the last place. The bound of such an answer can be above the checked one by at most that 1e-9. `SearchExhaustedTests`, which holds the edge of the tree's own test to the last unit (the owner's decision of 2026-12-08, §4.4), is not touched and green. |

**A finding of this pass, left red (medium, an option):** `SearchRepair4FindingTests.aModelWithAPointIsNotInfeasibleWithoutThePresolvesRules`. With
`presolveRules: []` both node engines call model 598 of the planted mixed family infeasible; with the rules the search has its optimum
-9.8410062902 (HiGHS: the same at both tolerances), and that point is one its own rule admits. It is one more case of C's three
readings of a side, not one that the snap decides. Red: `S/logs/red-wide-gap.log`, `S/logs/green-after.log`.

The first run of the wide-gap test (build 7) also listed nine models that have no point: my premise, "an odd seed has a
solution", was wrong. The test now takes the 41 of 50 that have one by enumeration; what it asks is unchanged, and the red one (17,
dual) is among them.

Older tests that hold the answers of before (each left unedited, red now), and their twins, all in `SearchRepair4Tests.swift`:

| older test, red now | what it asks | twin |
|---|---|---|
| `FinalCheckRootTests.aWholeSolveThatIsNoBetterLeavesTheFailure` | a failure for a whole solve that the clock stopped | `aWholeSolveThatIsStoppedIsAStopAndTheOthersAreFailures` |
| `SearchRepair3Tests.theSearchReturnsTheLeafThatTheCheckerAccepts`, seed 52 | `.optimal` 16.42; HiGHS on the widened model has 11.99996 | `theLeafThatTheCheckerAcceptsIsReturnedAndCalledOptimalWhereItIs` |
| `UnboundedClaimRootTwinTests.branchAndBoundKeepsATrueClaimOfItsRoot`; `UnverifiedRootClaimTests.findingF1BranchAndBoundWithdrawsATrueClaim` (its known issue is gone) | `.infeasibleOrUnbounded` for integer models whose ray is proved and that have the point 0 | `aRayProvedInWholeNumbersIsAProofForTheSearch` |
| `ReviewDEF04Step9ConfirmationTests.onlyAnAnswerWithAPointIsChecked`; `ReviewUNB01Step4ConfirmationTests.aLinearProgramKeepsItsUnboundedAnswer`; `ReviewMPR02GroupConfirmationTests.aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided` | no point with an LP's `.unbounded`: the opposite of the finding `theSearchsUnboundedAnswerToAnLPHasAPointToCheck` | `anUnboundedLPHasItsPointChecked` |
| `ReducedSearchTests.thePointOfTheKnownFindingIsNotReturned`; `ReviewMPR02Step3ConfirmationTests.theWarningCountsTheDroppedCandidates` and the mixed half of `theAdmissionIsAtTheSearchsFeasibilityTolerance` | a numerical failure where the model has an optimum (0.55, 0.50000015) | `aReducedSearchThatLostEveryCandidateReturnsTheOptimum` |

### Two more names, sent by the coordinator while the last build ran

`ReducedSearchTests.aPresolvedOptimumTheOriginalDoesNotAdmitIsNotReturned` and `ReviewMPR02Step3Tests.theAdmissionIsAtTheSearchsFeasibilityTolerance`
are red because they ask for `.numericalFailure` where the search now has the optimum. Both stand on
`ReviewPRE22Models.freedThenLoosened(big:)`: a row frees x1 to 1, another asks x0 >= 1 + 5e-8 of a column in [0, 1]. The presolve's
point misses the first row by big * 5e-8 and is dropped, as they say; the third pass (for an LP) and this one (for the mixed model)
then search the problem as given. **Today's answer is right in both**, 0.5 + big * 5e-8 (`X/freed.py`, `X/freed2.py`, HiGHS 1.16.1):

| model | package, `.reduce` | HiGHS, default tolerances | without its presolve | at 1e-9 |
|---|---|---|---|---|
| LP, big 1e6 (the first test) | 0.55 | 0.54999999993 | | infeasible |
| LP, big 3 (the second test) | 0.50000015 | 0.50000015 | | infeasible |
| mixed, big 3 (the second test) | 0.50000015 | infeasible | 0.50000015 | infeasible |
| mixed, big 1e6 | 0.55 | infeasible | 0.54999999993 | infeasible |

As written the model has no point (the two sides of x0 cross by 5e-8), so "infeasible" at 1e-9 is right too. At the default tolerance HiGHS's
presolve for mixed models reads the crossing without a tolerance; its own LP point, with x2 = 0 whole, is the optimum of the mixed model at
that tolerance, and with the bound written as 1 + 5e-8 all its answers are these. Nothing to repair: both tests are left as they are.
Twins, green: `SearchRepair3Tests.aPresolvedOptimumTheOriginalDoesNotAdmitIsSearchedAsGiven` (the LPs; of the third pass) and
`SearchRepair4Tests.aReducedSearchThatLostEveryCandidateReturnsTheOptimum` (the mixed models). The LP half of the second test was red before
this pass, its mixed half is red since.

## After

All of it on build 8 (8 of 8; builds 1, 3 and 4 ended on compile errors): the checkout of 00:23 UTC with this pass in it.

| target | log in `S/logs` | tests | red names | against |
|---|---|---|---|---|
| finding tests | `green-after.log` | 113 | 24 | 12 of the brief before, 8 of them green now |
| search, without two heavy suites | `ZTronLPBranchAndBoundTests-final-a.log` | 1,650 in 591 s | 295 | see below |
| the heavy suites | `…-final-b.log`, `…-final-c.log` | stopped at 00:58 on the coordinator's word | 3 known | see "Not checked" |
| optimizer | `ZTronLPOptimizerTests-final.log` | 115 in 45 s | 10 | 11 before; gone: `theSearchsUnboundedAnswerToAnLPHasAPointToCheck`; new: none |
| core | `ZTronLPCoreTests-final.log` | 1,552 in 166 s | 124 | the checkout with REP-row: the same 124 names |
| simplex | `ZTronLPSimplexTests-final.log` | 895 in 414 s | 89 | the checkout with REP-cutoff: the same 89 names |

**The search target.** No list of the whole target exists from just before this pass (the newest is of 12:29, before the third pass: 238 names), so each
name was looked up in every list of the run's folders and in my own. In none of them are 13:

- 9 by this pass, each with a green twin (table in E): `aWholeSolveThatIsNoBetterLeavesTheFailure`, `theSearchReturnsTheLeafThatTheCheckerAccepts`,
  `branchAndBoundKeepsATrueClaimOfItsRoot`, `onlyAnAnswerWithAPointIsChecked`, `aLinearProgramKeepsItsUnboundedAnswer`,
  `aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`, `thePointOfTheKnownFindingIsNotReturned`, `theWarningCountsTheDroppedCandidates`,
  `aResolveEndsAtTheBudgetOfTheLPWithTheRows`. (A tenth, `findingF1BranchAndBoundWithdrawsATrueClaim`, is in lists of the DEF-01 repair's trials: its
  known issue is gone. In `theAdmissionIsAtTheSearchsFeasibilityTolerance`, red before, the mixed half is red now too.)
- the finding of this pass, `aModelWithAPointIsNotInfeasibleWithoutThePresolvesRules`;
- not by this pass: `propagationChangesNoAnswerOnTheReviewsFamily` (a time limit, by its output; green alone on build 6, not run alone on build 8), and the two tests that hold a list
  (last section).

Against build 6, 13 names came and 6 went. Came: 9 open findings of the kit REP-pre2 (`PresolveGrowthRepairFindingSearchTests`), one of the
certified postsolve (`theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst`, open in the specification), the finding of this pass, and two that come and go:
`theObservedEngineIsTheSearchOfSimplexItself` (one bound of a cut round differs in its ninth digit between two equal runs in one process: §13.17
item 77 (i); it is in older lists) and `theSearchForAPointFindsThePointOfParityModels` (a limit of 10 s; green on build 6, not run alone on build 8). Went: four with the checkout's presolve
kits (`noBoundEventPassesTheModelsOptimum`, `theDefaultSearchAnswersAsWithoutM1AtALargeMagnitude`,
`theReducedSearchFindsTheOptimumOfAModelWithAFreeSingletonOfLargeCost`, `theReportedGapIsTheGapOfTheReportedObjectiveAndBound`), two readers of the clock.

**The brief's search filter** (336 tests started before, 36 names red). Green now: `anOptimalAnswerIsTheOptimumOfOneOfTheTwoRules`,
`aSearchThatDroppedItsNodesIsNotInfeasible`, `searchesWithAnUnresolvedLeafAgree` (by the order of the threads). Red now and not then: the three
of this pass above that it reaches (`aWholeSolveThatIsNoBetterLeavesTheFailure`, `onlyAnAnswerWithAPointIsChecked`,
`theSearchReturnsTheLeafThatTheCheckerAccepts`), and two with a time limit under a full machine: `theSearchForAPointFindsThePointOfParityModels` and
`theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers` (limit 30 s; also red in the list of 12:29, before this pass). That these two are the clock is read from their output, `.undecided`, and not shown by a run
alone: this pass did touch `feasibilitySearch` (a new option, off here).

## Families and real models

| what | models, searches | result |
|---|---|---|
| healthy (eqmixed 200, infeas 200, mixed 400, pureint 200, small 300), every default, primal and dual | 1,300, 2,600 | status, objective, bound, nodes, iterations and point equal to the unrepaired code to the bit; no whole solve more |
| hostile (plantedmixed 1,000; bigside, cancel, edgeinf, hair, wide 240 each) after A and B | 2,200, 4,400 | 11 answers weaker by the word (B), nothing else |
| the same after C's snap | | 96 answers moved, 88 of them to the optimum by the package's own rule, none away from it |
| MIPLIB 2017, the 100 smallest, root and one node, 3 s | 100, 200 | D's look not asked for once |

(`X/before`, `X/after`; `X/cmp.py`, `X/ownrule.py`, `X/agree.py`. **These runs are of build 6**, on the presolve of before the kit REP-pre2 and
without the wide-gap repair; the last build has the checkout's presolve under the same changes, and its families were not run again.)

## Kits and merge

`S/kits/REP-root` (3 files, the simplex) and `S/kits/REP-final5` (15 files, all the rest), made from the tree of build 8, on which every
number of "After" was measured.

The lane was brought to the checkout of 00:23 UTC before build 8 (kits REP-pre2, REP-cutoff and REP-row in it), each of my files merged
three ways against `S/base`: no conflict. Three of my files are changed there too (`Presolve.swift`, `PresolveRules+MILP.swift`,
`PresolveWorkspace.swift`): the kit holds the merged text, and `git merge-file -p <checkout> <base> <kit>` gives that text back. All other
files of the kits are as in `S/base` in the checkout, or new. The two simplex files merge without a conflict with the lane of `rep-spx2`
too, as it was at 00:37 UTC (nothing changed there yet). Group TRE-03's kits change the same `case .cutoff` of `TreeSearch.swift`: they
conflict there with the checkout already, without my change.

## Decisions taken alone

- A: entry 1 of `aModelThatFallsForEverIsNotGivenABound` stays red: HiGHS says `Optimal` at its defaults, and only at 1e-9 `Unbounded`.
- A: the whole solve is asked for only where the checked bound rests on the reach of a column without a bound.
- B: the second search may take 4 times the nodes of the first, at least 100; the reason of the weaker word is `.searchExhausted`.
- C: the search's tolerance is not changed; the snap of rule 6 is.
- D: the look comes only after a return from phase 2, so that a run without one takes the steps it took.
- E: a reduced search without a point after dropped candidates runs again with `.boundsOnly` (one of the two readings of §13.17 item 59 (a)).
- E: `.unbounded` of an LP comes with a point; without one it is `.infeasible` or `.infeasibleOrUnbounded`.
- E: P5's rounding is not repaired (a mechanism).
- `BranchAndBound.nodeLimit` is `public internal(set) var` (was `public let`): the second search is a copy of the strategy with its own limit.
- The whole search target was run in place of the filter alone; two kits in place of one for each finding.
- E: a node ended at a slack cutoff hands over the cutoff where its checked bound misses it by at most 1e-9 relative; the tree's own test
  (the owner's decision of 2026-12-08) is not touched.
- The lane was synced to the checkout of 00:23 UTC before the last build, so that what is measured is what will be merged.

## For the owner, or for the text of the specification

- §7.3 (line 2445), `integerSnap`: "1e-9 of the value" is now the larger of that and the feasibility tolerance.
- §9.5: an LP's `.unbounded` has a point, and says `.infeasible` where a solve with zero costs has none.
- §13.17 item 59 (a): built as "run again with `.boundsOnly`"; items 28 (a), 62 (CP-SAT's `scaledFloor`) stay open.
- Which reading of a side `.optimal` promises (C): open, with the numbers above.
- §4.4: "a node ended at the cutoff hands over its checked bound" has the exception above.
- Two lists in the tests of others no longer hold, and neither is of this pass: `NodePropagationTests.numericalFailuresMeasured` (red by
  `ReviewTRE01GroupTests.theModelsListedAsFailingWithTheOptionStillFail`, a finding of that review) and
  `BoundTighteningFixedNeighbourGapTests.withoutM1NotOptimal`, which should be [1, 3]: case 2 is `.optimal` 2.5 without rule M1 too, as in
  HiGHS (`X/fixed2.py`). Its point misses a row by 1e-6 beside 1,001, over the rule for incumbents and a thousandth of what the checker
  allows. By reading, not by a run, that is so since the search takes such a leaf as the checker does, a pass before this one.
- Comments of older tests that are no longer true, left as they are: `ReviewMPR02Step2Tests.swift:47`, `ReviewPRE23Tests.swift:493`,
  `ReviewPRE22FindingTests.swift:18`.

## Not checked

- No release build and no release-only case; no run of the MIPLIB sweep, of the panels or of the corpus suites.
- The other engines as node engines (`InteriorPoint`) only by the tests that name them; `Automatic()` only by the optimizer target.
- Parallel searches only by the tests of the targets: the families were run deterministic, one worker.
- The time a second search of B takes on a large model: on the hostile family it is small (at most 100 nodes or 4 times the first).
- The runs were stopped at 00:58 on the coordinator's word. Of the heavy suites (`ReviewSPX01GroupSearch`, `SimplexOlderFinding`) only the simplex half and
  three tests of the search half ended on the last build (3 red, all known: `aRunIsTheSameEachTimeInOneProcess`,
  `theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies`, `aDeterministicSearchIsTheSameEachTimeInOneProcess`). Not run to an end:
  `theSearchesOfTheSmallModelsAreThoseBeforeTheGroup`, `theLargerIllConditionedSearchesHoldNoFalseCutoff`,
  `theLargerIllConditionedSearchesAreThoseBeforeTheGroup` (red before), `thePrimalSearchHoldsNoIncumbentBelowTheOptimum` and
  `noNodeIsCutOffBelowItsCutoff` (red before; the kit REP-cutoff is to repair it). They pin whole searches, so they are the first to run after the merge.
- The readers of the clock were not run alone on the last build.
- The families were not run again on the last build (see above).
