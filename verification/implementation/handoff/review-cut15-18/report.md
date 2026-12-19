# Group reviews of CUT-15 to CUT-18 (2026-12-18, Opus 5.5 · medium, read-only; none fixed except CUT-18 item 3)

## CUT-15 (7 findings, none critical or high)
1. medium (plausible): `.infeasible` from the engine's re-solve of the LP with the cuts is taken as proof of infeasibility (BranchAndBound.swift ~406), although the loop's own simplex found that LP feasible; the `default:` fallback is safer.
2. medium (confirmed): `aStubEngineSolvesWithCuts` records rows in `makeWorker`, before `solveRoot`; it passes on the fallback paths too. Nothing asserts `cuts.kept > 0`, the root bound, or a stop/infeasible/fallback path.
3. low: the fallback sets `kept = 0` but leaves `rootBound` below the loop's valid bound already reported as events.
4. low (plausible): the branch tests `loop.basis as? Engine.State`, not `rootResult.state is Basis` (an engine with `State == Any`).
5. low: iterations of a non-optimal own solve are lost; the engine's re-solve counts in `cuts.lpIterations`.
6. low: doc sentence on `rootBoundBefore` ("infinite where the engine gives no checked bound") is false on the own path.
7. low: CUT-15.3 compares live against `Simplex(.dual)`, not against numbers recorded before CUT-14; with `.none` the new block never runs.

## CUT-16 (6 findings)
1. medium (confirmed): after `separate` returns early on a stop, `nextRound` does not look at `gate.pendingStop`; pool, `augmented` and the re-solve go on, and a short re-solve can end optimal before its first gate check, so round k is applied (contradicts row CUT-16.2 "previous round"). Fix: `if gate.pendingStop != nil { return false }` after `separate`.
2. medium (plausible): propagation, `Tableau` LU, `CutPool.select`, `augmented`, `droppingSlackCuts` and the re-solve's setup are not gated; the CUT-16.3 case (14x70) cannot show L1 at risk on large roots.
3. medium (confirmed): `aDeadlineInsideTheCutLoopGivesASearchStatus` and `finishedIsDeliveredOnceWhenTheStopLandsInTheLoop` do not show that a stop fell inside the loop (both pass without the diff).
4. low: `aStoppedGateEndsTheLoopWithoutARound` repeats CUT-12.5's test; no test covers the skip of covers after a stop in `separate`.
5. low: `interrupted >= 60` not scaled for 240 solves.
6. low: the CUT-16.1 test uses only the stop flag.

## CUT-17 (5 findings)
1. high (plausible): the `#if DEBUG` exclusion of egout and the doc comment ("debug only") disagree with the records (release benchmark fails too); the tests use `deterministic: false`. Fix: `deterministic: true` in both, correct the comments.
2. medium (confirmed): `checkKeptCutsHold` can pass with zero cuts on every instance (only p0033 asserts non-empty).
3. medium (confirmed): `rootCuts` is only called with `Simplex(.primal)`; the dual root's cuts, the suspect for the egout failure, are never checked.
4. low: the 1e-6 threshold is absolute, not scaled by the cut's norm.
5. low: a missing corpus file passes with a known issue (existing convention).
`rootCuts` agrees with `search`; the sign of `Cut.violation` is right.

## CUT-18 (6 findings, 1 fixed)
1. medium (plausible): "optimal" is judged by status only; the objective is not compared with `optimalObjective`.
2. medium (plausible): the slowdown guard `max(off, 1e-3)` does not protect against timer noise on 0.01 s runs.
3. medium (confirmed, FIXED in HANDBOOK.md): wording on `control20-5-10-5` (`auto` without cuts fails too) and `a2c1s1` (`bbdual` too).
4. low (latent): the runner passes `.none` explicitly when `ZTRONLP_CUTS` is unset; wrong if the default ever becomes `.default`.
5. low: `cuts` is written into the records of strategies that take none.
6. low: `halved` also counts instances that did not end optimal.
Verdict logic, gap closed in both senses, runner scope, `Automatic(cuts:)` and the HANDBOOK table claims checked and correct.

## Tests for the findings (2026-12-18, on the owner's word "Write tests where it's due"; nothing repaired)

Red on purpose (suites of their own). The panel findings `MIPLIB2017CutFindingTests` (app3, control20) are red too; in the release run of this pass `app3` failed on one engine of two, so it depends on the run.
- CUT-15 #1 `CutSearchReviewFindingTests.anEngineThatCallsTheLPWithCutsInfeasibleDoesNotMakeTheModelInfeasible` (answers `.infeasible` on the knapsack, optimum 21).
- CUT-15 #3 `CutSearchReviewFindingTests.aFallbackAfterTheRoundsKeepsTheLoopsBound` (bound 21.857 after a fallback, the loop's 21).
- CUT-15 #4 `CutSearchReviewFindingTests.anEngineWhoseStateIsAnySendableIsHandedOnlyItsOwnStates` (19 of 229 parents were a `Basis`): confirmed.
- CUT-15 #6 `CutSearchReviewFindingTests.theBoundBeforeTheCutsIsInfiniteWithoutACheckedBound` (holds the doc's words; 22 measured).
- CUT-17 #1 `MIPLIBCutFindingTests.egoutWithTheDefaultCutsAndDualNodes`, corrected: the failure is of the parallel search, both builds (6 of 6 runs fail with several workers, 6 of 6 optimal with `deterministic: true`); egout left out of `miplib3WithCutsDualNodes` in both builds.
- CUT-18 #1 `CutsVerdictFindingTests.aRowCarriesTheObjectiveOfTheRunWithCuts`; #2 `timerNoiseOnAFastInstanceIsNotASlowdown`; #6 `aFailedRunIsNotCountedAsHalved` (new test target `ZTronLPBenchmarksTests`, `@testable import ZTronLPBenchmarks`).
- CUT-18 #4 `RunnerCutsFindingTests.anUnsetVariableLeavesTheInitializersDefault` (reads the source: latent, no behaviour shows it while the default is `.none`); #5 `RunnerCutsFindingTests.strategiesWithoutCutsCarryNoCutsField` (both need the release runner of `Scripts/miplib`).

Green (guards and confirmations):
- CUT-15 #2 `EngineStateTypeCutTests.theStubEnginesSearchKeepsTheCuts`; #7 `aStubEngineWithoutCutsGivesTheNumbersRecordedBeforeCUT14` (nodes 7 and optimum 21 as recorded; LP iterations 9, not 19: the stub has no `countedProbe`, and the row asks for nodes and optimum only).
- CUT-16 #1 **not reproduced**: `CutTests.aStopRaisedDuringSeparationEndsTheLoopWithThePreviousRound` (stop raised in round k + 1 by the separator, gate stride grown by 20,000 ticks first; k = 1…8 all end with k rounds). Kept as a guard.
- CUT-16 #3: the guard above is the test that a stop lands inside the loop; at the search level no hook exists, and none was added.
- CUT-16 #2 **not reproduced**: `MIPLIB2017CutLoopLatencyTests.theCutLoopsUncheckedWorkFitsTheLatencyBound` (release only): propagation 4.8 and 0.8 ms, factorization 5.0 and 7.4 ms on air04 and supportcase30, inside 50 ms.
- CUT-16 #4 `CutTests.aStopInTheGomorySeparatorSkipsTheCovers`; #6 `CutTests.aDeadlineOrACancellationStopsTheSeparatorToo`.
- CUT-16 #5: `interrupted >= 72` (30% of 240) in `cancellationLatencyAcrossEngines`; passes (debug, alone).
- CUT-17 #1 `MIPLIBCorpusTests.egoutWithCutsDeterministicIsOptimal`; #2 `theRootGivesCutsOnTheCorpus`; #3 `keptDualRootCutsHoldAtTheKnownOptimum` (6 of 6 in debug).
- CUT-18 `RunnerCutsTests.onIsRecordedForBranchAndBound`, `CutsVerdictFindingTests.tenRowsThatMeetEveryRulePass`.

No test: CUT-15 #5 (where iterations are counted is a choice, not a wrong answer; no test can fail on it without choosing), CUT-17 #4 (the tolerance of a test, no observed false red), CUT-17 #5 (the corpus convention, reported as a known issue).
