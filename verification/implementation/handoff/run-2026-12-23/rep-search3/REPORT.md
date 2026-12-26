# REP-SEARCH3: the leaf the checker accepts, the root nothing proves, the row whose terms cancel

Model: claude-opus-5-6. Work of 2026-12-23. Brief `briefs/rep-search3.md`, addendum `briefs/rep-search3-addendum.md`,
rules `briefs/RULES-repair.md`. PKG = `…/894850763072/scratchpad/pre22/pkg`; S = this folder's parent.

## First: what needs a decision or a hand, and where I bent the brief

1. **The panel runner does not compile with these kits until one line is added** (`R/Scripts/miplib/Sources/Runner/main.swift`, `kindName`, a switch
   over every kind of defense event): `case .pointRulesDisagreed: return "pointRulesDisagreed"`. Type-checked both ways
   (`logs/runner-typecheck.txt`). That file is not mine to write.
2. **One new public declaration**, `DefenseEvent.Kind.pointRulesDisagreed` (14 kinds now): G asks for an event, and none of the 13
   kinds says "a point was taken that only one of the two rules passes". Specification v0.2 lists the kinds (row DEF-00.2 and its note). The
   two pins of the count in the core tests are re-read (13 → 14).
3. **B went further than its finding**: the same false optimum left the default of a pure LP as `.optimal`, without a warning (critical by the
   letter). Repaired with it.
4. **G is not repaired where the gap is caused**, although the addendum asks for that: measured, it moves the point of 23 to 39 % of two healthy families. The
   second solve comes only where the checker rejects the point. Section G has the numbers.
5. **G's mixed models are left out**, as the addendum allows. Section G says why.
6. **D is not what the brief says** ("takes what the final check accepts"): built so, it returned a wrong optimum on a model of two older
   tests. It is a second search now, and took three versions, one more than the two cycles a finding has: the finding's own test was green in each.
7. **I wrote two files into R by mistake** (last section).
8. The kits `REP-cancel` and `REP-small` hold the same sources: G and D are the same block of `runSearch`, and C is one argument.

## State before

- `S/base` = PKG = the repository before this pass (compared file by file). Build 400 s, exit 0 (`logs/build-0-before.log`).
- The finding tests before any change: `logs/red-before.log`, names `logs/red-before-names.txt`: 16 tests, 9 red names
  (the seven of the findings, and `aLeafRefusedAfterItsWholeSolveIsStillAFailure`,
  `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure`, red by decision).
- The filter: 213 tests in 39 suites, 31 red names (`logs/ZTronLPBranchAndBoundTests-names-before.txt`). The Optimizer
  target: 91 tests, 11 red names. 27 of the 31 are those recorded in the repository
  (`run-2026-12-23/filter-rep-tre1b-names.txt`); the other four are known reds as well:
  `aDeterministicSearchIsTheSameEachTimeInOneProcess`, `theLargerIllConditionedSearchesAreThoseBeforeTheGroup`,
  `thePrimalSearchHoldsNoIncumbentBelowTheOptimum`, `theReadmeNamesTheFinalCheckAmongTheNumericalFailures`.
- `logs/A-1.log` is the first run after the repair of A alone: the three tests of finding G
  (`ReviewDEF04GroupTests.swift`, copied unchanged) are red there, before anything was done for G.

## A. A leaf the checker accepts is not a failure of the search (kit `REP-accept-leaf`)

**What it does.** `TreeSearch.leftUnresolved` is the one place where the tree gives up on a leaf. Before it does, and
after the cutoff test that was there, it asks `takenAsTheFinalCheckDoes`: the leaf's point (rounded; expanded where the
problem was reduced) is taken as an incumbent if `FinalCheck.isAcceptedByTheChecker` accepts it on the problem **as
given** (`TreeSearch.given`, new) and every integer column of that problem is exactly whole. A point `IncumbentRule.admits`
takes never comes here. The record of defenses gets one event per incumbent taken so, kind `.pointRulesDisagreed`:
"the LP point of node 0 is an incumbent by the final check's rule: row c5 is missed by 2.48e-07; the rule for incumbents
allows 1.75e-07 there, the checker of §13.4 0.0334".

**The bound the tree gets**: min(the leaf's bound, the objective of the point), never more than the leaf claimed.
- It is a valid bound of the leaf: the leaf's bound is one (`verification/lean/NodeBound.lean`, `node_bound_rule`), and a
  smaller number is one too. No new mathematics, no new Lean file.
- It is never above the incumbent it comes with. A point that misses a row within a tolerance can be worth less than
  every exact point of the leaf; the larger number would then stand above the incumbent, and `SearchTree.acceptedBound`
  would call the two a contradiction and refuse the bound for the rest of the search.
- `.optimal` is said by the ordinary test alone: the smallest bound of all parts is within the gap of the incumbent. So the
  proof is one over the exact problem (no point that meets the rows is worth less than the answer by more than the gap), and the
  answer's point is one the specification's own judge accepts. A leaf whose point the checker does not accept is unresolved
  as before, with its bound in the answer.

**Defect test** `theSearchTakesALeafTheFinalCheckAccepts`; the finding's `aLeafTheCheckerAcceptsIsNotAFailureOfTheSearch`
red → green (models 50 and 782, both engines). **Healthy tests** `noHealthySearchTakesAPointByTheFinalChecksRuleAlone` (160
searches, no event) and `aLeafTheFinalCheckRefusesIsNotTaken` (misses of 1.1e-6, 3e-6, 1e-3: unresolved as before).
`theBoundOfATakenLeafIsAtMostItsPointsObjective`: the bound, with and without an objective step, down to a gap of 1e-9.

**Measured** (`logs/mipwide-before.txt`, `mipwide-A.txt`): 2,000 searches (1,000 random mixed models, both engines): 6 moved,
4 of them failures that are `.optimal` now (50 and 782, both engines: HiGHS's value to 1e-9), 2 took such a point on the way
to the same optimum (136 dual: 7 → 4 nodes; 489 primal: same counts). The 1,200 searches of the 400 reduced chains: none moved.

**Tests of the older rule, now red**: their planted leaf misses its row by 3e-7, which the checker of §13.4 accepts (0.3 of its
limit; judged by `check_solution.py`'s own `evaluate` in fractions, `logs/leaves-A-exact.txt`). They are left as they are; the
twins have a miss of 3e-6, which the checker rejects (3 times its limit), and the old expectation:

| older test (unchanged, red) | twin (green) |
|---|---|
| `aLeafRefusedAfterItsWholeSolveIsClosedWithItsBoundKept` | `aLeafBothRulesRefuseIsClosedWithItsBoundKept` |
| `anUnresolvedLeafBelowTheIncumbentLeavesTheAnswerUnproven` | `aLeafBothRulesRefuseLeavesTheAnswerUnproven` |
| `aSearchWithAnUnresolvedLeafAndNoPointIsAFailure` | `aSearchWithALeafBothRulesRefuseAndNoPointIsAFailure` |
| `aWholeSolveWithoutAnAnswerKeepsTheBoundOfTheNode` | `aWholeSolveWithoutAnAnswerLeavesTheNodesPointToTheFinalCheck` |
| `anUnresolvedLeafTheIncumbentCoversLeavesTheProof` | `aLeafBothRulesRefuseThatTheIncumbentCoversLeavesTheProof` |
| `searchesWithAnUnresolvedLeafAgree` (by the order of the threads) | `searchesWithALeafBothRulesRefuseAgree` |
| `aLeafRefusedAfterItsWholeSolveIsStillAFailure` (red by decision before) | `aLeafBothRulesRefuseIsClosedWithItsBoundKept` |
| `theSearchGoesOnPastARefusedLeaf`, `oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure` (red by decision before) | `theSearchReturnsTheLeafThatTheCheckerAccepts` |
| `ReviewPRE23SearchTests.theHiGHSModelsThroughTheSearch` (its model b2: see "Neighbours") | `theIntegerRowsCallAModelInfeasibleThatTheCheckerTakesAPointOf` |

**The two tests that were red by decision, per seed** (`logs/A-1.log`, `authors/scratch/seeds.swift`, HiGHS 1.16.1 by
`authors/scratch/seeds.py`):

| seed | search | returns now | the leaf's point | HiGHS default / exact gap | HiGHS at 1e-9 = exact optimum |
|---|---|---|---|---|---|
| 52 | both engines, with and without presolve rules | `.optimal` 16.4212698648 | accepted, 0.068 of the limit | 12 | 22.8158422254 |
| 183 | the same | `.optimal` −9.3241845876 | accepted, 0.024 | −9.3241859342 | −5.8038220084 |
| 155 | dual without presolve rules | `.optimal` −0.2988060888 | accepted, 0.032 | 0.0708854761 | 0.0708854761 |
| 155 | the other three | `.optimal` 0.0708854761 | (an ordinary leaf) | 0.0708854761 | 0.0708854761 |


**Every search that met no unresolved leaf is what it was.** Of the 9,730 searches of the pass before (`logs/searches-A.txt`),
exactly the 109 that had an unresolved leaf moved (27 models, all of the family `plantedmixed`): 22 that ended
`.feasible(.searchExhausted)` and 87 that ended as a failure are `.optimal`; the other 9,621 are the same bit for bit. The
27 models against HiGHS 1.16.1 with an exact gap: 64 searches have its value, 37 are of eleven models for which HiGHS finds no
point (8, 46, 63, 64, 74, 75, 85, 120, 153, 159, 232), 8 have another value (52: five, 155: three). At tolerances of 1e-9 HiGHS
calls all but 52, 155, 183 and 186 infeasible: these are models built on the edge of a tolerance. Model 63 is `.optimal` 9.0
in two configurations and 5.0 in three: two points that the checker accepts, of a model that has none exactly.

## B. The model of three rows (kit `REP-three-rows`)

**Cause.** The engine's dual tolerance on its scaled copy. The columns of the model have costs that are zero to that copy:
reduced costs of −1 and −0.3 of the problem as given are within 1e-7 after scaling. The root LP says `.optimal` 0.0; its own
multipliers prove only −4.1857142866098656 (the checked bound); the engine's second run, without scaling, which is part of
`Simplex.solve` and not of a node LP, finds −2.471428571443472. It is not A's case: the point is admitted, it is not optimal.
The search met the wrong claim at three places:
1. *A leaf.* Its point became the incumbent and the leaf was closed with the bound −4.19: the finding, `.feasible(.searchExhausted)`.
2. *The root of a pure LP* (**critical**, not in the brief): the point was returned as `.optimal`, without a warning. Test
   `thePureLPOfThreeRowsIsAnsweredWithItsOptimum`, red before (`logs/A-1.log`), green now. 38 of 3,200 LPs behind the
   chains had a root like this.
3. *A cutoff of the dual simplex* (chain 40): `.cutoff` at −2.1859 while the engine's checked bound is −2.55.

**Repair.** `NodeLPResult.isUnproven`: the checked bound is below the objective by more than the 1e-6 (relative) that the checker
of §13.4 allows an objective. At the three places the engine then solves that LP once more, whole (`expandSolvedWhole` in the
tree, the block of a pure LP in `runSearch`), and its answer is judged like the first. Only the point and the checked bound of the
whole solve are used, so a wrong `.optimal` of `Simplex.solve` cannot raise a bound. Where the whole solve proves nothing, the leaf
keeps its bound as before, and a pure LP is `.feasible` with the root's point, the checked bound and a warning
(`unprovenRootWarning`), not `.optimal`.

**Tests.** `aModelOfThreeRowsIsSolvedToTheEnd` red → green in its three settings. Defect tests: `anUnprovenLeafIsSolvedOnceMoreWhole`,
`aBetterOptimumOfAnUnprovenRootIsTheAnswer`, `aNodeIsNotCutOffAgainstTheEnginesOwnMultipliers`, `aNodeCutOffWithoutAProofIsSolvedWhole`.
Healthy: `noHealthyPureLPIsSolvedTwice` (212 LPs, both methods, both presolves: no second solve), `aRootThatIsConfirmedOrProvenKeepsItsAnswer`.
Beside them `anUnprovenRootWithoutABetterAnswerIsFeasibleAndNotOptimal`, `anUnprovenLeafWithoutABetterAnswerKeepsItsBound`,
`anUnprovenRootOfAReducedProblemIsSolvedOnceMoreToo`, `anUnprovenRootBehindADecidedIntegerColumnIsSolvedReduced`.

**Measured.** The 1,200 searches of the 400 chains: `.feasible(.searchExhausted)` 65 → 10; the ten are all at the exact gap of 1e-9 with
the dual engine, value and bound within 1e-6 of each other. Against HiGHS at tolerances of 1e-9 (`logs/chains-G4-highs.txt`): of the
1,190 `.optimal` answers 1,148 agree to 1e-6 relative, 14 are of the five models for which HiGHS writes no answer, 26 on 9 models are
better than HiGHS's (its presolve stops early on them), 2 (chain 122) are 3e-6 worse, within the gap. No second solve on 2,000 `mipwide` searches, 2,640 small ones, 2,000 reduced ones, the
9,730. Of the 16,800 searches of the DEF-04 families, against the state with A: `tiny` 368 was `.optimal` 44.89967307818156 and is
44.211726481281545 (HiGHS 44.2117264812815 at both tolerances: a wrong optimum in the default, gone); `lpwide` 1750 −26.6254342249035 →
−27.42320570498178 (HiGHS −27.4232057049818); `cancelmip` 66, dual, `.feasible` → `.optimal` 6.484966 (HiGHS infeasible at 1e-9, 11.259 at its
default); `cancel` 272, 294, 498 and `cancelmip` 294 have the same answer with a second solve.

## G. The row whose terms cancel (kit `REP-cancel`, which holds D and C too: D is in the same block of `runSearch`)

**Cause of the gap.** A bound that rule M1 of the root presolve takes from a row is a second face beside that row. On `cancel` 12
the root of the dual engine rested x0 on x0 ≤ 108.0990518, taken from row c3 (coefficients 5.8e10 and 7.1e10), and left the row
itself to its tolerance on the scaled copy: missed by 5.740200159513698. On the problem as given there is no such bound, the
engine rests on the row and misses it by 2.85e-5. The package names this cause for M1's other reading, `.row`
(`PresolveRules+MILP.swift`: "a second face next to the row's"). The gap between the two rules is the relative term of
`IncumbentRule.admits` (2.2e-12 of the sum of the terms' sizes), which the owner's rule wants as wide as it is.

**Where it is repaired, and what I did not take.** *I bent the addendum here: it asks for the repair where the gap is caused "and
not by a second solve that hides the cause".* I measured the repair at the cause first (`logs/gm1-before.txt`, `gstart.txt`):
leaving M1 out for a pure LP, or reading it by row, moves the point of 139 (primal) and 166 (dual) of 600 healthy LPs of `lpwide`,
128 and 154 of 400 of `tiny`, the iterations of a third to a half of them, and model 3 of `cancel` then misses its row by 356,656 times
the limit (127 before). It would have broken "every healthy search stays bit for bit". So the root stays, and the problem as given is
solved once more, whole, only where the checker rejects the returned point; of the two points the closer one is the answer. The
finding's test compares the search with the engine alone and is green because the search returns what its engine gives.

**What it does** (`runSearch`, the block of a pure LP). The point passes the final check by `IncumbentRule.admits` alone →
`engine.solve(problem)`, cold, in the time left. Its point is taken if it passes the final check, is closer in units of the
checker's limits, and its objective is not worse than all the root has (its objective and its checked bound: `most`). Its objective is
reported. A start from the root's own basis was measured too: 118/117 rejected of 500 (primal/dual) as from a cold start, but model
303 stays at a miss of 2.17 with the dual method, and it saves no time (137 solves in 7 ms either way). Whatever the answer, one that
the checker rejects now carries the event `.pointRulesDisagreed` and its warning: "defense: a point was taken that only one of the
two rules for points passes (the returned point passes by the rule for incumbents alone: row c3 is missed by …; the rule for
incumbents allows … there, the checker of §13.4 …)".

**Measured** (`logs/fam-before.txt`, `fam-G4.txt`; the checker in fractions: `fam-before-exact.txt`, `fam-G4-exact.txt`):

| family, search | answers | rejected by the checker | largest miss | iterations | answers with the event |
|---|---|---|---|---|---|
| cancel, primal | 492 → 492 | 122 → 118 | 1.603 → 1.603 (302) | 5,528 → 6,763 | 118 |
| cancel, dual | 493 → 493 | 121 → 117 | 5.740 → 1.603 | 1,644 → 2,107 | 117 |
| cancel, primal, `.reduce` | 482 → 490 | 121 → 120 | 2.170 → 2.170 (303) | 4,137 → 6,828 | 120 |
| cancel, dual, `.reduce` | 482 → 491 | 119 → 119 | 5.740 → 1.603 | 1,480 → 2,105 | 119 |
| cancelmip, primal | 293 → 293 | 67 → 67 | 1.015 → 1.015 (187) | 5,800 → 6,298 | 67 |
| cancelmip, dual | 293 → 293 | 68 → 68 | 1.015 → 1.015 | 1,532 → 1,644 | 68 |
| cancelmip, primal, `.reduce` | 287 → 292 | 66 → 66 | 0.0795 → 0.0795 (151) | 5,303 → 6,028 | 66 |
| cancelmip, dual, `.reduce` | 287 → 292 | 66 → 67 | 0.707 → 0.707 | 1,475 → 1,669 | 67 |

750 of 3,109 answers were rejected, 742 of 3,136 are, each of them with the event; the 27 new answers were failures of `.reduce`
(D). In the default search the second solves cost 24 % more iterations on `cancel` and 8 % on `cancelmip`. **Most of the rejected points stay rejected:
the engine alone misses those rows too** (`logs/galone-G4.txt`): of 1,966 pure-LP answers none is further from its worst row than
the engine alone now, and 21 are closer. One unit in the last place of x moves such a row by 1e-4 to 1e-3.

*Mixed models: left out, and why.* With the integer columns fixed at the answer's, the engine alone is closer on 4, 4, 5 and 5 of
the answers, would leave 64, 63, 64 and 63 rejected, and the largest miss stays 1.015. Some of those points have a worse
objective, and the incumbent, its history, the bound and the gap would have to be made again. It is more than the same few lines.

**The two tests that stay red**, as the addendum expected: `anOptimumOfAnLPWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`: the
returned point of `cancel` 12 missed row c3 by 5.74 and misses it by 2.85e-5 now, 4.2 times the limit of 6.7e-6; the best point I
found is that one (the engine alone; HiGHS 1.16.1's misses it by 0.00202, 300 times).
`anOptimumOfAMixedModelWhoseTermsCancelIsWithinTheCheckersLimitOnEveryRow`: `cancelmip` 187 misses by 1.015166 as before, which is what
the engine alone gives with the integer columns fixed (condition 4.5e10: the engine's own error, not M1's); the best point found
has the value 57.828730375766916 and misses by 1.36e-4, 27 times the limit (`.reduce`); HiGHS calls the model infeasible at both
tolerances, and the point it writes all the same misses by 0.00122.

**Tests.** `theSearchOfAPureLPReturnsAPointAboutAsCloseAsItsEngineAlone` red → green. Defect: `theCloserOfTwoPointsIsTheAnswerAndSaysWhatItMisses`
(scripted: closer, further, closer but not the optimum, no answer), `anAnswerTheCheckerRejectsCarriesTheMiss` (both models, both methods, both
presolves). Healthy: `aPointTheCheckerAcceptsIsNotSolvedAgainAndSaysNothing`, `noHealthyPureLPIsSolvedTwice` (no event on 212 LPs).
Of the nine other families no answer of the default search, no count and no warning moved for G.

## D. A pure LP searched reduced (medium)

`aPureLPSearchedReducedIsNotRefusedByTheOlderGuard` red → green. **The brief's repair ("takes what the final check accepts") was built
first and gave a wrong answer:** on the model of §13.17 item 57 (b) as an LP the presolve's optimum misses a row of side 1e6 by 0.05,
which the checker allows, and `.reduce` returned `.optimal` 0.5 where the optimum is 0.55 (HiGHS without presolve 0.55; two older tests
saw it). A whole solve does not help there, `Simplex.solve` presolves into the same error. What is built: where `IncumbentRule` refuses
the expanded optimum of a reduced problem without integer columns, the point is dropped with the warning of a dropped candidate, and
the search runs once more as with `.boundsOnly`, in the time left (`runSearch(…, dropped:)`, the way the package already takes for an
unbounded column whose ray fails). Its answer is the answer; where it has no point, the dropped one is returned if the final check takes it.
It covers the mixed models that the presolve leaves without an integer column too.

**Measured.** The 2,000 reduced LPs of the final check's repair: 14 failures → 0 (`logs/reduce-G4.txt`). The 8,400 searches with `.reduce` of the
eleven families: failures 49 → 14 (primal) and 71 → 13 (dual), the default search's own numbers; of 93 answers that were such a
failure 92 are the default search's to the bit (`mipbig` 28 differs by 3e-7 of 243,617). Cost: a second presolve and root on those only;
no other search with `.reduce` moved for D.

**Tests.** Defect: `aPresolvedOptimumTheOriginalDoesNotAdmitIsSearchedAsGiven` (real, four sizes), `theOptimumOfAReducedProblemIsJudgedAndSearchedOnceMore`
(scripted, pure and mixed; its first two cases are the healthy ones: one root run, no warning). Older tests now red, both because they
ask for a failure where the answer is now right: `aPresolvedOptimumTheOriginalDoesNotAdmitIsNotReturned` and, for its LP,
`theAdmissionIsAtTheSearchsFeasibilityTolerance`; twin: the first of the two above.
**For whoever repairs MPR-02's findings:** `aDroppedRootLeavesTheAdmissiblePointsOfTheReducedProblemUnsearched` (high) and
`theSearchOnTheReducedProblemAnswersTheModelOfItem57b` ask for this same second search where a *tree* on the reduced problem dropped its
candidates and ended without a point. `runSearch(…, dropped:)` is there for it; I did not do it (not in the brief).

## C. A node dropped as unbounded (medium)

`aNodeDroppedAsUnboundedLeavesTheAnswerUnproven` red → green: the node hands over `node.bound` (`TreeSearch.solveAndExpand`, one argument). Twin of
the older `findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn`, which asks for no bound and is red now: `aNodeDroppedAsUnboundedHandsItsBoundOver`
(the root's bound −0.5 is a bound of every point, whatever its nodes claim). No node of any recorded search claims to be unbounded: nothing moved.

## E. The stop reason (low)

`theStopReasonNamesTheUnresolvedLeaf` red → green: a sentence in the doc of `StopReason.searchExhausted` (`Status.swift`).

## F. The two pins (kit `REP-pins`)

Both moved before this pass, by the whole solve of a refused leaf (§13.17 item 75 (c), pass REP-TRE1); nothing of mine moved them again
(`logs/small-before-rel.txt` = `small-G4.txt`; the 48 searches of the second pin are in `hard-before-rel.txt`).

`theSearchesOfTheSmallModelsAreThoseBeforeTheGroup`: ten of 2,640 searches differ, the ten that were `knownFailures`; all left the list, none
joined. Each had one or three leaves that the rule for incumbents refused and the whole solve settled (`logs/ten-before.txt`), and each
ends on the optimum found by listing every integer assignment (`aSmallMixedModelIsSolvedWithTheDefaultCuts`, ten cases green; HiGHS with an
exact gap agrees to 1e-13):

| search (with cuts) | was | is |
|---|---|---|
| mixed 22, dual and primal | failure | optimal 116.02936804976937 |
| mixed 23, dual and primal | failure | optimal 109.86864379990641 |
| mixed 45, dual and primal | failure | optimal 131.70173679686317 |
| mixed 51, dual and primal | failure | optimal 128.08979750032057 |
| fixedCharge 35, dual | failure | optimal 86.19911806003269 |
| fixedCharge 47, dual | failure (incumbent 116.95) | optimal 105.95216318611287 |

Re-read: nodes 15,826 → 15,840, iterations 125,047 → 125,181, digest 0x2865cb534d5275e4 → 0x8cf903581c794641, `knownFailures` empty.
`theSearchesOfTheSmallModelsEndOnTheListedOptimum` reads the same list and now asks all 720 of its searches for the optimum: green.

`theLargerIllConditionedSearchesHoldNoFalseCutoff`: four of the 47 differ:

| search | was | is | HiGHS 1.16.1, gap 0, default / 1e-9 |
|---|---|---|---|
| both8Parallel 2, primal | failure | optimal 95.75884192048557 | 95.7588419204856 / 95.7588419204856 |
| parallel 3, dual | failure (149.92) | optimal 144.76295299127995 | 144.76295299128 / 144.7629529912781 |
| nearContradictory 0, dual | failure | optimal 71.4733400576113 | 71.473339643036 / 71.4733400576113 |
| parallel 2, primal | optimal 101.7821474782447, 182 iterations | the same bits and nodes, 184 iterations | (not moved) |

No false cutoff and nothing wrongly infeasible, as pinned. Re-read: digest of the others 0xe08f54ce4059158a → 0x739efcb0f0f7b8ff. What gave
parallel 2 its two iterations I did not find (no whole solve is in it).

## Neighbours: every older test that turned red

| test | why | twin |
|---|---|---|
| the eight of section A and `searchesWithAnUnresolvedLeafAgree` | their planted leaf is one the checker accepts | section A |
| `findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn` | C: the bound −0.5 stands now | `aNodeDroppedAsUnboundedHandsItsBoundOver` |
| `aPresolvedOptimumTheOriginalDoesNotAdmitIsNotReturned`, `theAdmissionIsAtTheSearchsFeasibilityTolerance` (LP half) | D: they ask for a failure, the answer is the optimum now | `aPresolvedOptimumTheOriginalDoesNotAdmitIsSearchedAsGiven` |
| `theHiGHSModelsThroughTheSearch` (PRE-23) | A: it compares the default search with one without the rule for integer rows and wants no `.optimal` turned into `.infeasible`. On 100x + 200y = 300.000005 the search without the rule takes a point now that misses by 5e-6 (the checker allows 3e-4). The default answers `.infeasible` as before, and so does HiGHS at 1e-6 and 1e-9; no whole numbers solve it | `theIntegerRowsCallAModelInfeasibleThatTheCheckerTakesAPointOf` |

## The runs after the last change, against before

| run | before | after | names |
|---|---|---|---|
| finding tests (`red-before`, `green-after`) | 16 tests, 9 red | 53 tests, 13 red | below |
| the brief's filter (`ZTronLPBranchAndBoundTests-before`, `-after`) | 213 tests, 31 red | 250 tests, 35 red | 7 gone, 11 new, 24 the same |
| `ZTronLPOptimizerTests` | 91 tests, 11 red | 91 tests, 9 red | 2 gone, 0 new |
| neighbours (`neigh-after`, no run before) | | 331 tests, 74 red | 70 recorded red by others, 4 with twins |
| core, the two suites of event kinds (`core-after`) | | 10 tests, 0 red | |

- *Gone from the filter*: the four findings A to D, E, and the two pins.
- *New in the filter*: seven older tests of an unresolved leaf (table of section A), the two tests of G that the addendum lets stay red, my two
  new findings.
- *Gone from the Optimizer target*: `ordinaryIntegerBoundsAreUnaffected`, `anOptimalPointStaysInsideLargeIntegerBounds`. Not mine: they read which
  member of `Automatic()` answers first (REP-TRE1 and REP-DEF04b say so too). Alone, with my sources, six runs:
  the first is red in three, the second in all six (`alone-races.log`).
- *Neighbours*: with an earlier version of D 73 names were red; the one more now is `aLooseGapStopsEarlyAndReportsIt`, red in the repository's own
  record as well: it asks that a search of several workers at a wide gap does not chance upon the optimum. Alone it is green in
  three runs of three.
- `Scripts/lint.sh` says the same of `S/base` and of PKG.

**The records of the final sources** (`*-G4.txt`; release, one worker) against the state before: `mipwide` 2,000 searches (1,000 models, both
engines): 1,990 optimal, 6 infeasible, 4 failures → 1,994, 6, 0. Six lines moved, those of section A; the four new answers are HiGHS's to
1e-9, and none that was `.optimal` has another value. Models built to be hard (840 searches): optimal 675 → 680, `.feasible(.searchExhausted)` 11 → 20,
`.noSolution` 20 → 14, failures 3 → 3; none that was `.optimal` has another value. `both8Parallel` 29 is `.optimal` 190.8153453705485 now, 0.9 % better than
HiGHS's 192.4774509: its point is at 0.003 of the checker's limit (such models have many points within a tolerance). The 2,640 small searches: bit for bit
the same. The 9,730: section A.

## Line ranges of the hunks (lines of PKG; in brackets those of `S/base` they replace)

- `TreeSearch.swift`: 15–19 (15–19), 38–39 (38–39), 130–133 (new), 177–201 (173–182), 320–339 (302–308), 369 (338), 567–576 (536–542), 586 (552–553),
  610–622 (577–582), 639–640 (599–600), 693–730 (653–679), 944–966 (893–910), 978–1015 (922–923), 1058–1059 (966).
- `SearchTree.swift`: 379–382 (379–381), a comment.
- `BranchAndBound.swift`: 41–42 (41), 57–58 (56), 463–472 (461–466), 487 (481), 497 (491), 534–550 (528–537), 601 (588), 695–795 (682–733), 943 (881),
  957–959 (895), 1211–1218 (new), 1244 (1172).

## New findings, not repaired (`SearchRepair3FindingTests.swift`)

- **Medium, the default of `Simplex()`**: `theDefaultSolveKeepsTheOptimumBehindTwoSlackColumns` (`logs/red-simplex-presolve.log`). Two rows, three
  columns: `.optimal` 0.06053010933101176 where the optimum is 0 (fractions; HiGHS without presolve; with it HiGHS stops at 0.0605 too and
  says "unknown"). The presolve rule P5, `.slackColumns`, alone does it. I had graded it critical; the model does not bear that: one unit
  in the last place of a bound moves its optimum by 0.28 and one of a side by 0.36, so the answer is the optimum of data that near. REP-PRE2
  met the same climb of P5 and calls it no finding (its `report.md`, "Checked and not a finding"). Whoever grades it can drop the test.
- **Medium, scripted engine only**: `aSearchThatDroppedItsNodesIsNotInfeasible` (`logs/red-dropped-nodes.log`). A search whose nodes were all dropped
  as unbounded, without a point, answers `.infeasible` for a model that has one. An unresolved leaf gives a failure there.

## Written outside my folders, by mistake

- `R/Highs.log` (untracked, there since 2026-12-14): HiGHS writes that file into the current directory, which was R when my scripts ran. 1,542 of
  its 1,621 runs are mine: everything from byte 262,468 on, where the last line of another pass ends; it is 13,063,772 bytes long
  (`truncate -s 262468` gives the file as it was). My script now runs HiGHS in its own folder.
- `R/Scripts/miplib/__pycache__/check_solution.cpython-310.pyc` (untracked): Python's cache of the checker, written at 15:41:26 UTC when my script
  imported it. I run Python with `-B` since.
I left both as they are: undoing them is a write in R too.

## What I did not check

- The whole test target of the search (filters only, by the brief), and the targets of the simplex, the interior point, CP-SAT and the numerics:
  no source of theirs changed. Of the core target only the suites that read the list of event kinds ran.
- No real instance (MIPLIB, netlib) was solved with the new sources.
- `InteriorPoint()` as the node engine of a whole search. Measured is only how far its root's checked bound is from its objective (`logs/roots-B.txt`).
- A clock that ends inside the second solve or the second search: with scripted engines only.
- The records are of searches with one worker. More than one runs in the tests alone (`searchesWithALeafBothRulesRefuseAgree` and the defaults).
- The merge with TRE-03's kits.
- What gave parallel 2 of the second pin its two iterations (F).
