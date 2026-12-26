# Repair of group SPX-01's review findings (item 77 (b), (h), (i)) — author's record

Model: claude-opus-5-6. PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg`,
S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-spx`. Logs named here are in `S/logs`.

## Baseline (before any change of mine; every target exits 0)

| target | tests / suites | issues (known) | failing names |
|---|---|---|---|
| ZTronLPSimplexTests | 642 / 101 | 233 (69) | 52 |
| ZTronLPBranchAndBoundTests | 1,305 / 146 | 365 (28) | 236 |
| ZTronLPOptimizerTests | 82 / 22 | 13 | 9 |

The review's eight test files compiled in PKG with no edit. `red-before.log`: 14 names, those the
brief expects, except that `aRatioTestAllocatesNoScratchForItsBreakpoints` is green already
(step SPX-01.5 took the sort out, as step 3's report foresaw).

## Part 1. Four owed tests (kit `REP-77i-tests`), all seen red before any repair

1. **A deterministic run is not the same each time in one process** (77 (i) 1).
   `ZTronLPSimplexTests/SimplexOlderFindingTests`: `aRunIsTheSameEachTimeInOneProcess` (one healthy
   LP, 76 × 123: 164 iterations or 168), `theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies`
   (one system, 512 solves, 2 or 3 solutions by address). `ZTronLPBranchAndBoundTests/`
   `SimplexOlderFindingTests`: `aDeterministicSearchIsTheSameEachTimeInOneProcess` (2 fingerprints
   in 16 runs). Red in 20 of 20 runs, all three (`part1-twenty.log`).
   Cause, confirmed in the engine: `dgetrs` of the system library gives other last bits for another
   alignment of the right-hand side. With two `dtrsv` in its place 0 of 400 runs vary (4 to 6 as
   built). Site: `DenseLU.solve`, `ZTronLPNumerics/Dense.swift`. NOT MY FILE: not repaired. It breaks
   rule C9. Medium. Proposed repair: row interchanges, then `dtrsv` twice, always. Measured time of a
   solve, µs: n 40: 0.77 → 1.38; 75: 12.6 → 3.86; 150: 51 → 3.3; 444: 382 → 143; 1,500: 5,230 → 2,490.
2. **`.cutoff` above the optimum with nothing planted** (77 (i) 2). The brief says "part 1's test (2)
   is the same thing without a planted error": **it is not**. At every one of these answers the
   residual is good (at most 1.3e-14, also on a fresh factorization). What is wrong is the sign of a
   reduced cost, by 0.66 to 1,502: the ratio test set an entry below the pivot tolerance aside and
   another column entered. `theDualMethodDoesNotAnswerCutoffAboveTheOptimum` (LP of two rows,
   optimum 25.2, `.cutoff` with 31), `noNodeIsCutOffBelowItsCutoff` (nine searches, all 33 cases of
   the review), `aSearchWithTheDualEngineKeepsItsOptimum`.
3. **Which engine is right on both8Parallel 28** (77 (i) 3): settled. The dual search is right. Exact
   optimum (branch and bound in rationals) 73.618141, HiGHS 73.618139. The primal incumbent 61.654168
   breaks one row by 7.0e-9 of its side, inside `IncumbentRule`'s 1e-7 of the largest coefficient.
   `thePrimalSearchHoldsNoIncumbentBelowTheOptimum` stays red: it is the row tolerance, not the
   simplex loop.
4. **Ten searches of small mixed models end in a numerical failure with the default cuts** (77 (i)
   4): `aSmallMixedModelIsSolvedWithTheDefaultCuts`. It is item 48 of §13.17, which the owner left
   for the sweep. Stays red.

**Correction to my own test, found after the kit was taken.** The header of the search file said that
all optima quoted are exact. For both8Parallel 5 that is false: the exact optimum is 82.121812
(`exact-moved.log`), not 80.978746. HiGHS answers 80.9787464922 at its default tolerance and
82.1218122409 at 1e-9. The point both our engines end on has the integers of the exact optimum and
misses one row by 1.8e-10 of its side, which is worth 1.14. The expectation of
`aSearchWithTheDualEngineKeepsItsOptimum` is left as it is, its wording is corrected, and the twin
`aSearchWithTheDualEngineEndsOnTheIntegersOfTheExactOptimum` stands beside it.

## Part 2, first repair (kit `REP-77b-optimal`): `.optimal` and `.cutoff` of the dual loop

**What changed** (`SimplexEngine+Dual.swift`, `runDual`; one doc comment in `SimplexEngine.swift`):
- before `.optimal` on updated factors, and before `.cutoff` on updated factors, the values must have
  been seen by a residual check at this iteration (`checkedAt`); if not, one is made due and the loop
  comes back. This is the condition the reviewer named. The check by need stays: no periodic check.
- **one condition more than the reviewer asked, on `.cutoff`**: every reduced cost on its right side
  within the dual tolerance (`dualInfeasibility() <= tol.dualFeasibility`). Where that fails the run
  simply goes on, as a run without a cutoff does. No refusal, no failure, no refactorization.

**Why the second condition.** The residual condition alone (measured as variant 1) removes none of the
33 false cutoffs of the review's searches: their residuals are good. Proof that both are needed, and
that both together suffice in exact arithmetic: `S/lean/CutoffSigns.lean`, compiled clean with 4.36.0:
`objective_is_a_bound`, `cutoff_is_right`; refuted: `zero_residual_is_not_enough` (on the two-row LP of
part 1), `right_signs_are_not_enough`; `bound_within_tolerances` says what the tolerances leave.

**Effect**

| | before | after |
|---|---|---|
| 840 larger searches of the review: `.cutoff` answers / false | 14,624 / 33 | 14,710 / 0 |
| nodes, LP iterations of them | 66,946, 479,312 | 67,251, 483,858 (+0.95 %) |
| searches moved | | 15: 9 held a false cutoff; in 6 a `.cutoff` was right without a reason for it (a wrong sign), and the run goes on |
| 2,640 small searches of the review | | line for line the same |
| dual method on plain LPs with a cutoff above the optimum: false `.cutoff` | 133 of 8,410 | 0 |
| planted error in every solve: false `.cutoff` | 417 of 3,060 | 113 (signs right, residual inside its tolerance) |

**Cost of the two checks.** Residual checks, with a solve that does not depend on memory placement:

| family | runs | before | after |
|---|---|---|---|
| netlib, dual | 13 | 31 | 31 |
| netlib, primal | 13 | 30 | 30 |
| ill-conditioned, dual, scaled / unscaled | 175 / 175 | 811 / 3,923 | 813 / 3,930 |
| ill-conditioned, primal, scaled / unscaled | 175 / 175 | 1,304 / 2,354 | 1,308 / 2,356 |

No LP run of the 726 differs in anything but that count. In the 840 searches: 14,925 checks before `.cutoff`
(14,710 were answered; 307 times the run went on because a sign was wrong) and 92 before `.optimal`, 0.22 a
node; processor time of the 840 11.8 s before and 11.7 s after, so no cost that can be measured. In the 2,640
small searches: 1,718 checks for 1,786 cutoffs. On healthy LPs with a reached cutoff: 40 of 40 answered after
the same 1,332 iterations and 45 factorizations (`aCutoffBelowTheOptimumIsAnsweredAfterTheSameIterations`).

**Rejected variants.** Signs also at `.optimal` (v2 to v4): the test fires 10,374 to 13,304 times, 31 or
32 searches move and the searches that end at a limit rise from 19 to 44–52. Recomputing or
refactorizing when the signs are wrong (v6, v7): the same 15 searches move, more code.

**The 15 moved searches against the truth.** Exact: branch and bound in rationals (`exact-moved.log`); where
that gave nothing in 900 s, HiGHS 1.16 on a rescaled copy at 1e-9 (H).

| search (dual engine) | before | after | exact optimum |
|---|---|---|---|
| both8Parallel 5, and with cuts | search exhausted 82.2174, 82.2903 | optimal 80.978746 | 82.121812 (HiGHS at 1e-6: 80.978746) |
| parallel 9 | search exhausted 180.720974 | optimal 180.720974 | 180.720974 |
| bigM 23, cuts | search exhausted 150.190722 | optimal 150.190722 | 150.190722 (H) |
| bigM 38, cuts | optimal 121.334894 | the same, 4 iterations more | 121.334894 |
| both8Parallel 9, cuts | failure, 219.503 | node limit, 217.897, bound 182.241 | 214.286 (H) |
| both8Parallel 10, and with cuts | search exhausted 127.7616, no bound | failure, 133.697, bound 129.003 | 131.227 |
| both8Parallel 21, and with cuts | search exhausted 198.174 | failure, 198.255, bound 195.935 | 196.962 |
| parallel 21, and with cuts | search exhausted 73.1656 | failure, 73.1656, bound 67.801 | 71.679 |
| both8Parallel 20, and with cuts | node limit | the same, 1 and 27 iterations more | 179.753 (H) |
| parallel 15 | failure | the same, 2 iterations more | 171.879 |

No claim is wrong after the repair: each optimum is the reference's, each interval holds it. **Six searches
that ended "feasible, search exhausted" now end in a numerical failure**, incumbent and bound kept. It is
the failure of item 48 (a node integral within the tolerance whose integral point violates the problem);
the false cutoffs had hidden those nodes, and the primal engine fails on the same models with the same
message before any repair.

## Part 2, second repair (kit `REP-77b-limit`): a stopped run and the word "feasible"

**What changed** (`SimplexEngine+Driver.swift`, `conclude` and the new internal `holdsAFeasiblePoint`): the
point of a run ended by an iteration limit, a stop signal or a cutoff is called feasible only when its
values satisfy the rows by the residual check's own measure. When they do not, they are computed again,
once and on the factors the engine holds, and judged anew. No factorization. A due check stays due.

**The finding is wider than its title.** It needs no small pivot: with an ordinary pivot, no check due and
one wrong solve, the outcome says feasible with two rows violated by 1
(`aStoppedRunCallsNoPointFeasibleThatBreaksARow`, red before). So the point is measured, and the flag is
not asked.

**Red to green**: `aPointIsNotCalledFeasibleWhileAResidualCheckIsDue` (the review's), and mine:
`aStoppedRunCallsNoPointFeasibleThatBreaksARow`, `aStoppedRunWithAWrongValueEndsOnThePointOfItsBasis` (the
wrong value is computed again and the claim stands: not refused).
**Healthy cases**: `aStoppedPrimalRunIsCalledFeasibleAsBefore` (76 of 120, same points before and after),
`aHealthyPointAfterASmallPivotIsStillCalledFeasible`.

**Cost**: 2,178 stopped runs (netlib and the ill-conditioned families, both methods, scaled and not):
the same 551 are called feasible, at the same points to the bit; none refused. One measure of O(nonzeros)
for each of the 551, nothing for the others.
With both repairs in, the 840 larger and the 2,640 small searches and the 726 LP runs of the first repair's
comparison are line for line what they were with the first alone (`hard-both.txt`, `small-both.txt`,
`checks-both-trsv.txt`).

## Part 3. Two author tests that could not fail (kit `REP-77h-tests`, no source file)

`DualLoopTests.swift`:
- `thePrimalBreakpointBufferIsReused` now also watches the storage of the buffer through a second run
  (`StorageWatch`, a weak reference: it is gone the moment the buffer is given up). Capacity cannot tell a
  kept buffer from one made anew, and neither can the address: the allocator hands the same block back.
- `theKernelScanFillsTheEnginesBuffers` now also reads what the last scan was handed: the code of every
  column for the basis the run ends on, the costs and weights of phase 2, costs of 0 in a run stopped in
  phase 1; and watches the three storages through a second run.
- new: `theStorageWatchTellsAKeptBufferFromOneMadeAnew`, the control of the watch itself.

No expectation was taken out of either test. Under the group review's mutants (planted in the primal loop
behind a switch, one build, then the file put back and compared byte for byte):

| plant | what it breaks | result |
|---|---|---|
| none | | 3 of 3 pass |
| 2 | codes written for nonbasic columns only | `theKernelScan…` fails (3 issues) |
| 3 | costs of phase 2 in phase 1 | `theKernelScan…` fails (4 issues) |
| 5 | breakpoint buffer made anew at every ratio test | `thePrimalBreakpointBuffer…` fails |
| 6 | the three scan arrays made anew at every scan | `theKernelScan…` fails |

`ReviewSPX01GroupTests.swift`: the suite `ReviewSPX01GroupFindingTests` with its two red stand-ins is out:
`whatTheBreakpointTestReadsTellsABufferThatIsKeptFromOneMadeAnewAtEveryRatioTest` and
`whatTheKernelScanTestReadsTellsArraysWrittenInPlaceFromArraysMadeAnewOrLeftStale`; the file's header says so.

## The whole targets after the last change

| target | tests / suites | issues (known) | failing names before → after |
|---|---|---|---|
| ZTronLPSimplexTests | 724 / 117 | 249 (69) | 52 → 63 |
| ZTronLPBranchAndBoundTests | 1,316 / 148 | 380 (28) | 236 → 240 |
| ZTronLPOptimizerTests | 82 / 22 | 15 | 9 → 10 |

**Pins.** All hold and none was re-read: the 26 netlib sequences (`thePivotSequenceOnNetlibIsPinned`), the
twelve degenerate LPs (`theDualSequencesOfTwelveDegenerateLPsArePinned`), the 300 degenerate runs.

**Gone, Simplex:** `anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen` (repaired).
**New, Simplex, 12.** From the review's files, copied in and left red: 77 (c)
`theMultipliersOfADefaultOptimalAnswerHaveTheRightSigns`; 77 (d)
`anIterationOfTheDualLoopAllocatesNoArrayOfMNumbers`,
`theFactorizationADualRunStartsWithIsFollowedByAResidualCheck`; 77 (e) `everyRunPinnedAsDualEntersTheDualLoop`;
step 6's finding 4 `aSmallPivotOfTheCrossoverPushMakesACheckDue`; false sentences
`theStrategyOfThePinsNamesEveryOptionThatChoosesAPivot`, `theDocOfThePinsSaysThatTheyAreOneMachinesRounding`,
`theDocOfTheTieOrderDoesNotDenyThatTheSortIsStable`, `theDocOfTheHookTestGivesTheCountOfTheRunItDescribes`.
A confirmation of the review whose expectation the repair makes false, with its twin:
`theCheckedBoundOfAWrongCutoffStaysBelowTheOptimum`. Mine, 77 (i) 1: `aRunIsTheSameEachTimeInOneProcess`,
`theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies`.

**New, branch and bound.** The same kind: `theLargerIllConditionedSearchesAreThoseBeforeTheGroup` (a
confirmation, with its twin); mine: `aDeterministicSearchIsTheSameEachTimeInOneProcess`,
`aSmallMixedModelIsSolvedWithTheDefaultCuts` (item 48), `thePrimalSearchHoldsNoIncumbentBelowTheOptimum`.
**Not of the repair:** `theObservedEngineIsTheSearchOfSimplexItself` new, `aLimitOfTheCallerLeavesTheOldAnswer`
gone. **New, Optimizer, not of the repair:** `anOptimalPointStaysInsideLargeIntegerBounds`. See below.

**The names that come and go, repeated alone on both bundles** (the sources before the repair and after it,
`older3.log`):

| test | before the repair | after | why it comes and goes |
|---|---|---|---|
| `anOptimalPointStaysInsideLargeIntegerBounds` | 31 of 60 fail | 32 of 60 fail | item 62 (a2): the member of `Automatic()` that answers first |
| `theObservedEngineIsTheSearchOfSimplexItself` | 7 of 10 fail | 7 of 10 fail | item 77 (i) 1: the dense solve of part 1 |
| `whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine` | 0 of 5 | 0 of 5 | time limit under load (2 issues before, 4 after, in the whole runs) |
| `aLimitOfTheCallerLeavesTheOldAnswer` | 0 of 3 | 0 of 3 | reads a clock (11.2 s for a limit of 10 under load) |

(A first run of this comparison recorded no result at all, the pattern for the mark did not match in a shell
without a locale; it was stopped, the script repaired and run again. The figures are the second run's.)

## The finding files after the last change

`green-after.log` (the eight review files and `DualLoopFindingTests`), against `red-before.log`:
- green: `anOptimalAnswerOfTheDualLoopSatisfiesTheRowsAfterItsVerificationsAreSpent`,
  `anAnswerOfCutoffRestsOnValuesAResidualCheckHasSeen`, `aPointIsNotCalledFeasibleWhileAResidualCheckIsDue`;
- out: the two stand-ins of part 3;
- red now, a confirmation whose expectation is the wrong answer: `theCheckedBoundOfAWrongCutoffStaysBelowTheOptimum`,
  `theLargerIllConditionedSearchesAreThoseBeforeTheGroup`; their twins are green;
- still red, nine: 77 (c), 77 (d) twice, 77 (e), step 6's finding 4, four false sentences.

`own-after.log`: 5 of my tests are red, all of part 1 (three on determinism, item 48, the row tolerance).

**Closing kit `REP-77-final`** (14 files; kits are cumulative, this one alone is the final state). Against
`REP-77h-tests` it changes the two `SimplexOlderFindingTests.swift` only: comments that said in the present
what the repair ended, one that said the search "closes a node on the checked bound only" (it hands that bound
over and does not go on in the node), and one line that would have crashed on a search without a point.
**The Lean file** `S/lean/CutoffSigns.lean` is in no kit (the tool copies Sources and Tests): the comment in
`runDual` and one test cite it as `verification/lean/CutoffSigns.lean`.

## Not checked

MIPLIB; release builds of the test targets (the probes are release builds); several threads; the sparse
factorization beyond the target's own tests; the merge with `Simplex.swift` of the other lane.
