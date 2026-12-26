# rep-tre1: repairs in the search (§13.17 items 75 (a) to (d), 79 (h)) — running report

Model: claude-opus-5-6. PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg`,
S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre1`.

## State before (nothing changed)

- PKG equal to `S/base` (diff -rq).
- `--filter ZTronLPBranchAndBoundTests`: 1,305 tests, 237 red names, 28 known issues, 723 s
  (`S/logs/ZTronLPBranchAndBoundTests-before.log`, `…-names-before.txt`).
- `--filter ZTronLPOptimizerTests`: 82 tests, 9 red names, 59 s (`S/logs/ZTronLPOptimizerTests-before.log`).
- The six review files brought in: **no edit needed**, byte-equal to the originals, they compile.
- Red before (`S/logs/red-before.log`, `red-before-names.txt`): 19 names of 63 tests. Review files
  3 + 1 + 2 + 4 + 2 + 3 = 15 (as the brief expects), older finding files 4
  (`theSearchWithTheUnscaledPrimalEngineFindsTheOptimum`, `aSearchOnThreeBinariesEnds`,
  `noMixedModelEndsInANumericalFailureWithPropagation`, `propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays`).
- Test bundles of the state before and of the finished code are in `S/authors/scratch/bundle-{before,after}` (64 MB each;
  `run-bundle.sh <bundle> <target> <filter>` from PKG's folder), so both can be run again in seconds.
- Independent reference for the probe's 1,399 models: HiGHS 1.16.1 (`S/logs/highs-reference.txt`).

## Lean

- 75 (a), (b): no new claim. `NodePropagation.lean`: `N4_rule_lower`, `N4_rule_upper` (rule valid from any
  multipliers, with d and the bound of the same y), `N4_rule_with_cuts`, `N5_reported_rule_cuts_the_optimum`,
  `N5_bound_of_other_multipliers_cuts_the_optimum`, `N6d_tightened_lp`, `N6b_children`, `N6e_children_without_continuous`.
- 79 (h): new, `S/lean/BranchSplit.lean`, compiled clean (`S/logs/lean-BranchSplit.log`; axioms `propext`,
  `Classical.choice`, `Quot.sound`). Whole bounds: `S1_cover`, `S2_both_smaller`, `S2_value_left`, `S3_no_split_no_progress`,
  `S4_search_ends`, `S4_three_binaries`; the loose rule: `S5_loose_search_is_unbounded`, `S5_the_branch_of_the_finding`; any
  bounds: `S6_progress_iff`, `S6_whole_bounds`, `S6_no_progress`, `S6_cover`, `S6_search_ends`, and the stricter test
  refuted, `S6_the_whole_test_refuses_a_healthy_branch`. To be copied to `verification/lean/` (the code cites it there).
- Every theorem name cited in the four source files, the finding tests and this report was looked up in its file. One is
  missing and was missing before: `N8_work_limit_stop` (the open point of item 75 (e)).

## Before the repairs, measured (probe `S/authors/scratch/RepairProbe.swift`, records `S/logs/probe-before-all.txt`)

1,390 models in 7 configurations, deterministic, limit 3,000 nodes, against HiGHS 1.16.1 (tight gaps):

| family (models) | configuration | wrong optimum | numerical failure |
|---|---|---|---|
| wrongsign (200) | unscaled primal, option off / on | 70 / 70 | 2 / 2 |
| mixed (300) | option on: primal / dual / unscaled primal | 0 | 14 / 23 / 7 |
| wide (200) | unscaled primal | 0 | 11 |
| wide (200) | option on: primal / dual / unscaled primal | 0 | 4 / 10 / 15 |
| cuts (40) | default cuts: primal / dual / unscaled / most fractional | 0 | 1 / 2 / 2 / 1 |
| integer (150), and every configuration not named above | | 0 | 0 |

`planted` (250) and `plantedmixed` (250) are built at 0.9 of the feasibility tolerance (HiGHS at 1e-9 and at 1e-6
disagree on them) and are not in the table. Failures before → after: planted 18 → 18 (the unscaled primal engine only),
plantedmixed 234 → 125. Their reference is exact rational arithmetic (`exact.py`), see 75 (c).

After the repairs (`S/logs/probe-after-all.txt`): wrong optima 140 → 0; failures in mixed 44 → 0, cuts 13 → 0, wide 40 → 22,
wrongsign 4 → 4. What is left in wide and wrongsign is the unscaled primal engine alone, the same models as before (cause
looked at for wrongsign 56 and 161 only). Totals of the 9,730 searches: nodes 149,054 → 150,861, simplex iterations 757,379
→ 764,626, node LPs 169,307 → 170,983, whole solves 0 → 369.

## 75 (a), critical: repaired — kit REP-75a

- `CompiledLP.checkedReducedCosts` (new, internal, `NodeLPStrategy.swift`): bound and reduced costs of ONE vector of
  multipliers: the logicals' entries of the reported reduced costs, those that lean on a missing row side set to 0;
  d = c − Aᵀy rebuilt for the integer columns less its rounding allowance, never larger than the reported one;
  bound = min(objective, dualBound of the same y, one double down). `runSearch` makes the root's state of it.
- Test red → green: `theGlobalFixingReadsTheReducedCostsOfTheCheckedBound`. No other name moved.
- Guard tests: healthy `healthyModelsKeepEveryFixingOfTheReportedNumbers`; defect
  `thePairHasTheReducedCostsOfTheMultipliersBehindItsBound` (2.97e-7 reported, 7.75e-8 in the pair).

## 75 (b), high: repaired — kit REP-75b

- `applyReducedCostFixing` measures from `NodeState.checkedBound` (min with the objective) and fixes nothing without
  one; `expand` makes the children's state of `checkedReducedCosts` on the bounds of the LP that was solved
  (`lpChanges`, a new defaulted parameter); `rootFixings` calls the rule with the root's state as it is.
- Tests red → green: `theSearchWithTheUnscaledPrimalEngineFindsTheOptimum`, `theFixingAtTheNodesKeepsTheOptimumWithTheOptionOff`,
  and the older `reducedCostFixingKeepsAPointBelowTheCutoff` (§13.17 item 45 (c), deferred on 2026-12-17: the same defect).
- **Three older fixtures got one argument, no expectation changed** (a hand-made parent state now says its checked
  bound): `EngineStubTests.fixingTightensOnlyWhatTheBoundAllows` (`checkedBound: 10`),
  `GroupReviewSoundTests.reducedCostFixingHandsOverTheCutoffForWhatItFixedAway` (1.5),
  `SlackPrunedBoundTests.ClosedAtTheCutoffTests.makeSearch` (1.5).
- Cost (records `S/logs/probe-b-all.txt` against before): of 9,730 searches only 241 moved, all of the wrongsign family
  with the unscaled primal engine: 140 wrong optima right, nodes 799 → 844. On the other 8,330 + 1,159 searches no node,
  iteration, bound or objective moved: no healthy fixing is lost.
- Guard tests: healthy `healthyModelsKeepEveryFixingOfTheReportedNumbers` (1,440 comparisons, three engines); defect
  `noModelWithAMultiplierOfTheWrongSignLosesItsOptimum`, `theChildrensStateMeasuresFromTheCheckedBound`.
- New finding (medium, behind an option, older than this run): `Simplex(.primal, scaling: .none)` does not finish one node LP
  of 4 rows and 7 columns on 2 of 200 models: `theUnscaledPrimalSimplexFinishesTheNodesOfTheseModels` (red, S/logs/kit-b.log).

## 75 (c), high: repaired — kit REP-75c

- A leaf whose LP point the incumbent rule refuses is solved once more as a problem of its own (`TreeSearch.solveWhole`,
  `expandSolvedWhole`; new, internal): `Engine.solve` of the searched problem's relaxation under the node's bounds, cold, one
  thread, silent, inside what is left of the time. Infeasible closes the node, optimal is judged as the node LP was, anything
  else and a second refused point is `unresolvedPoint` as before. No guard is stricter: nothing is refused that was not.
- Tests red → green: `aBoundWrittenWithSevenDecimalsDoesNotEndTheDefaultSearchInAFailure`; both F1 tests of the author
  (`noMixedModelEndsInANumericalFailureWithPropagation`, `propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays`; models 27
  and 57 end `.optimal`).
- Cost, 300 mixed models (seeds 21–320), option on: primal 18 whole solves beside 5,782 node LPs, in 14 models; dual 32
  beside 5,764, in 23 models. They are exactly the 14 and 23 models that ended in a failure before; the other 286 and 277
  take the same number of nodes as before. Option off: 0 whole solves on the 300 mixed, 150 integer and 200 wide models.
- **Pin re-read** in `DualProofFingerprint.swift` (`withDualProofsOffNothingChangesByOneBit`), 1 line of 84: `nodePropagation,
  small 27` was `numericalFailure`, 3 nodes; it is `.optimal`, 4 nodes, with the objective of the search without the option
  to the bit. The old line is kept in a comment.
- Older findings that are green now, by this repair (red on the bundles before and after (b), green on the one after (c),
  `S/logs/older-findings-bundle-*.log`): `cutsLoseNoAnswerOnAMixedModel(seed:)` (item 48, high, kept for the sweep),
  `theSearchWithMIRAloneLosesNoAnswer(_:)`, `theSearchWithMIRAloneLosesNoAnswerOnALotSizingModel`, `mirCutsAreValidInTheLoop`,
  `theBranchAndBoundAnswersTheChainModel`. In `ZTronLPIntegrationTests` (not asked for; run whole on both bundles, 11 red names
  before, 10 after, none new): `egoutWithCutsDeterministicIsOptimal`, meant as a green guard, ended in a failure at 603.75 on
  the state before me and is green; `egoutWithTheDefaultCutsAndDualNodes` (several workers, so repeated) 7 of 10 runs red
  before, 10 of 10 green after. The comments of these tests still call them open: not my files.
- MIPLIB 3, 9 models, option on, before → after: `flugpl` failure → `.optimal` 1201500 (both engines), `egout` with the dual
  engine failure at 680.35 → 568.1007 when the time ends. HiGHS: 1201500 and 568.1007, both optimal.
- `.infeasible` from a whole solve closes the leaf. On the 250 models built at 0.9 of the tolerance (`plantedmixed`) 37 of
  1,750 searches went from a failure to `.infeasible` (13 models): none of the 13 has a point in exact rational arithmetic
  (`S/authors/scratch/exact.py`, integers enumerated). Over all 1,750, before and after: no `.infeasible` on a model with an
  exact point, no `.optimal` worse than the exact optimum.
- **What it leaves** (high by the scale, on that edge family only): a leaf refused again after its whole solve still ends the
  whole search. With an exact point elsewhere in the tree: 2 of 250 with the default engine (seeds 52, 183), 3 with the dual
  one (155 too); 5 each before. Test `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure(seed:optimum:)`, red. Repair seen, not
  built: close such a leaf with its bound kept, and fail only if no incumbent covers that bound at the end.
- **Pin re-read** (`ReviewTRE01Step6Tests.theContinuousHalfBuysNoNode`, the only edit in the six review files):
  `nodes.without == nodes.built` → `nodes.built == nodes.without + 1`, old relation in a comment. Seeds 27, 35, 37, 57 were
  skipped as failures; they are counted now, and seed 57 takes 22 nodes with the continuous bounds, 21 without.
- For the owner's open choice (continuous half of row TRE-01.6): over 300 models it still buys nothing: 4,557 nodes with it,
  4,546 without (primal), 4,532 / 4,518 (dual), iterations +1.2 % / +0.8 %, and all 50 whole solves are due to it.

## 75 (d), high: repaired by 75 (c), nothing added — kit REP-75d (= REP-75c)

- `anUnboundedModelStaysUnboundedWithPropagation(seed:)` is green.

## 79 (h), high: repaired, in the third version of the code — kit REP-79h

- `offIntegerColumns` gives the integer columns off their integers by more than a tolerance that the node's bounds can be
  branched on: neither x ≤ d nor x ≥ d + 1 is the node's whole range (`lower < d + 1 && d < upper`); `expand` takes its
  candidates from it. A point off its integers only in columns that cannot be split: the heuristics run as before, then the
  leaf has one whole solve instead of a branch, and that point is judged by its rounding.
- Test red → green: `aSearchOnThreeBinariesEnds`.
- Lean: new file `S/lean/BranchSplit.lean` (clean, `S/logs/lean-BranchSplit.log`; axioms propext, Classical.choice,
  Quot.sound): `S6_progress_iff`, `S6_whole_bounds`, `S6_no_progress`, `S6_search_ends`, `S4_three_binaries`; refuted:
  `S5_loose_search_is_unbounded`, `S6_the_whole_test_refuses_a_healthy_branch`. **To be copied to `verification/lean/`:
  the code cites it there.**
- **Three versions, the finding's own test green on each.** Counted strictly that is one more than the two cycles of the
  rules: the third was written because the whole-target run after the second moved an older test. The two before were wrong
  elsewhere: (1) A whole value asked for on both sides (`lower <= d && d + 1 <= upper`, the
  test the refused leaf had before) is too strict where presolve does not round integer bounds (x ≥ 0.5, value 0.7): a
  failure on one model, 1.4 for 0.4 on another; my guard is red on it (`S/logs/kit-h-strict.log`), no kit was taken. (2) The
  second treated such a point as an integral one and skipped the heuristics: the older `aRefusedBoundReachesTheAnswer`
  moved from `.cancelled` to `.searchExhausted`. The third changes the branching step only. Between (2) and (3) none of the
  9,730 searches moved by a node, an iteration or a bit (`S/logs/first-cycle/` against `S/logs/`).
- Guard tests: healthy `everyFractionalColumnInsideItsBoundsIsStillACandidate` (2,000 points), `aBoundThatIsNotWholeIsStillBranchedOn`;
  defect `aColumnTheNodeFixesIsNotBranchedOnAgain`, `everySearchOnThreeBinariesEnds` (40 variants, 2 engines, at most 15 nodes).
- Not touched: `dive` can fix again a column that is fixed; its depth limit ends that.

## Found beside the brief: bare failing tests, no repair

1. `theNodeRuleDoesNotFixFromABoundThatIsNotWhole(method:)`: high (a wrong answer behind an option), older code: `.optimal`
   1.2 for an optimum of 1.1625, both engines, with presolve rules that leave out `.integerRounding`.
   Repair seen, not built: the floor of the sum (`N4_rule_fractional_bound`), or skip such a bound as `rootFixings` does.
2. `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure(seed:optimum:)`: see 75 (c).
3. `theUnscaledPrimalSimplexFinishesTheNodesOfTheseModels(seed:)`: medium, see 75 (b).
4. `aModelWithAnAdmittedPointIsNotInfeasibleWithPropagation(seed:)`: item 75 (h), asked for by the brief; seeds 76, 124, 188.
   **Not a wrong answer in exact arithmetic**: none of the three models has a point, the best assignment misses a row by
   9.0e-8 (`S/logs/exact-planted.txt`, `exact-planted-188.txt`). `.optimal` holds within the tolerance, `.infeasible` holds
   exactly; what is red is that the option changes which is said. Low; no repair proposed.

## Closing record (the finished tree, kit REP-final)

- Finding tests `S/logs/green-after.log`: 19 red names → 11; the 8 of the five findings are green, none is new. The 11 left are
  the medium and low points of item 75 (e), none in a function I edited:
  `aRaisedStopEndsTheRunOfNodesClosedByPropagation`, `handingBackTheTightenedColumnsIsLinearInThem`,
  `theCostOfTheGlobalFixingGrowsWithItsColumns`, `theCutLoopStillNamesTheRenamedMethod`,
  `theDocOfNodePropagationPromisesAFixingAtEveryIncumbent`, `theLengthOfANodesChangesIsDescribedAsItIs`,
  `theOneColumnCallAsksForBoundsThatHoldForEveryPoint`, `theOptionSaysThatCutsSwitchTheGlobalFixingOff`,
  `thePropagationAtTheRootEndsAtTheDeadline`, `theTheoremNamedForTheWorkLimitExists`, `theWarningBlamesNoRowThatHoldsEverywhere`.
- `ZTronLPBranchAndBoundTests`: 1,305 tests, 237 red names → 1,380 tests, 242 (`S/logs/…-names-{before,after}.txt`).
  Gone, 11: `aSearchOnThreeBinariesEnds` (h); `theSearchWithTheUnscaledPrimalEngineFindsTheOptimum`,
  `reducedCostFixingKeepsAPointBelowTheCutoff` (b); `noMixedModelEndsInANumericalFailureWithPropagation`,
  `propagationKeepsTheOptimumOnTheWholeFamilyAsTheRowSays` and the five older ones named under 75 (c) (c); the clock:
  `aLimitOfTheCallerLeavesTheOldAnswer` (alone green in both states, 4 of 4).
  New, 16: the 11 review points above, my 4 open findings, the clock: `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`
  (feasibility jump; alone green in both states, 3 and 2 runs of 4, the others passed my own limit of 60 s).
- `ZTronLPOptimizerTests`: 9 → 8. Gone: `anOptimalPointStaysInsideLargeIntegerBounds`. Not mine: this and
  `ordinaryIntegerBoundsAreUnaffected` (red in 2 of 6 runs alone and in one whole run of mine) read which member of `Automatic()`
  answers first. Without these repairs the SPX-01 report has the first red now and then, and three MPR-03 logs the second.
- `ZTronLPIntegrationTests`: what is red in both states on MIPLIB ends at its own limit of 240 s (load 600 to 780): those tests
  compare nothing between the two states.
- **CPU time**, finished code against the state before, 150 pure integer models in 7 configurations, both states side by side,
  three pairs, debug build, loaded machine; nodes, iterations and node LPs identical (`S/logs/cost-*.txt`): all seven +3.7,
  +4.6, +4.2 % (55.8 → 57.8, 54.6 → 57.1, 55.4 → 57.7 s); the default configuration +5.0, +4.1, +4.5 %; the dual engine +4.4,
  +6.2, +2.7 %; most-fractional branching without heuristics +6.9, +7.8, +7.9 %. The likely part is (b): `checkedReducedCosts`
  goes over the matrix at every branched node; the parts were not measured apart. Not measured in release.
- Statuses that moved in the 9,730 searches: 184, all from `.numericalFailure` to an answer (147 `.optimal`, 37 `.infeasible`).
- Exact reference, 500 models: 151 have a point, 349 have none and miss by at most 9.04e-8. No `.infeasible` on a model with a
  point and no `.optimal` worse than the exact optimum, before or after.
- Lint: the same 14 lines (`S/logs/lint-{before,after}.log`), two of them one line further down in `EngineStubTests.swift`.
- `SearchTree.swift` (shared): doc comments only, lines 18–20, 24–28, 30–31 (`NodeState.reducedCosts`, `NodeState.checkedBound`).
- Not touched and not checked: `Cuts`: after a finished cut round the global fixing stays off, although the pair of the last
  re-solve would be valid (`N4_rule_with_cuts`); release builds; MIPLIB 2017 beyond the integration target's own tests;
  `InteriorPoint` as the node engine beyond the target's own tests.

