# Report: SPX-04.7 closed, SPX-04.8 (appended after each kit)

Paths: S = `/private/tmp/claude-501/s/642156962994/scratchpad/spx47`,
PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg`. Times are UTC, 2026-12-22.

## Before step 7

- First build (`S/logs/build-first.log`): complete in 120 s, exit 0. The merge of
  `Constants.swift` compiles; nothing was repaired. The 2,011 warnings are "Stale file …
  outside of the allowed root paths" of the build folder copied from another lane, none of
  the compiler.
- First run of `ZTronLPSimplexTests.HotStartTests` (`S/logs/SPX-04.7-first.log`, also kept as
  `SPX-04.7-red.log`): 44 tests, 1 issue, `aPlungeOfDepth10RefactorsNothingAtNodeStarts`,
  `.dual`, `HotStartTests.swift:861`, depth 7, 1 > 1. Exactly what the notes expect.

## Step SPX-04.7, closed (kit `S/kits/SPX-04.7`, 7 files, 08:14:47)

**Line 861, before:**

    // The same child from a cold start pays the factorization of its start as well.
    #expect(cold.outcome.refactorizations > child.outcome.refactorizations, "depth \(depth)")

**after** (lines 860 to 865):

    // The same child from a cold start pays the factorization of its start: it builds at
    // least as many as the hot child, and more where the hot child built none.
    #expect(cold.outcome.refactorizations >= child.outcome.refactorizations, "depth \(depth)")
    #expect(
        child.outcome.refactorizations > 0 || cold.outcome.refactorizations > child.outcome.refactorizations,
        "depth \(depth)")

Green: 44 tests in `HotStartTests` pass (`S/logs/SPX-04.7-green.log`).

**The sources are the saved step, byte for byte** (`cmp` of `Simplex.swift`,
`SimplexEngine.swift`, `SimplexEngine+Dual.swift` with `HH/steps/SPX-04.7-open/files` after
the mutants): no declaration changed from `HH/kit/notes-SPX-04.7-open.md`.

**Clock.** First write 07:50:38 (the mutant tool, then line 861); green 07:51:40; last mutant
put back 07:54:36: 238 s. After that only long runs and the finding below: the whole target
(220 s), the same with the old default (228 s), lint (same 10 lines as before the edit, none
in the step's files; `S/logs/lint-before-7.log`, `lint-after-7.log`), a probe of the model
that moved (about 10 minutes, nearly all of it a build while the machine's load was 40 to
58), the kit.

**Mutants** (`S/authors/scratch/mutant.py`, each against `ZTronLPSimplexTests.HotStartTests`,
each put back and compared with `cmp`; logs `S/logs/SPX-04.7-mutant-*.log`):

- (a) `keepsFactorsToConclude()` ignores the solve error: killed by
  `aSolveErrorAboveTheToleranceRefactors` (1 issue).
- (b) `<` in place of `<=` (a tolerance equal to the error refactors): **survives**, 44 pass.
  No test sets the tolerance to a measured error. The code is as the row says ("at or
  below", and HiGHS: `refactor = solution_error > error_tolerance`), so there is no test
  that fails on the code as it is for a true reason; named here.
- (b2) the comparison turned round (`>=`): killed by `aDualChildThatPivotsConcludesOnKeptFactors`,
  `aSolveErrorAboveTheToleranceRefactors`, `aConclusionOnKeptFactorsIsTakenOnRecomputedValues`,
  `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors`,
  `theUpdatesCarriedOverAPlungeStopAtTheInterval` (19 issues).
- (c) `.afterRefactoring` takes the kept-factors path (the switch not read): killed by
  `afterRefactoringIsTheEngineBeforeTheStep` and `aDualChildThatPivotsConcludesOnKeptFactors`
  (22 issues).
- (d) the dual recomputation skips `checkResidual()`: killed by
  `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors` (2 issues) and
  `aHotChildAfterEveryEndingEqualsTheChildSolvedCold` (1: its planted numerical failure does
  not come).

**The whole `ZTronLPSimplexTests`** (`S/logs/simplex-after-7.log`, names in
`simplex-names-after-7.txt`): 605 tests in 95 suites, 49 failing names. The base has no
build, so the base's list was taken through the switch: the same run with the default of
`Simplex.init` set to `.afterRefactoring` for the run and put back (`cmp`)
(`S/logs/simplex-old-default-after-7.log`, 50 names). The two lists differ in nine names.
Five are this step's tests of the default, which fail with the old default, as they must.
**Four fail only with the new default:**

1. **`CrossedBoundsEngineNoteTests.theAnswersOnTheModelsRunOnHiGHS(.dual)`: an answer moved,
   from "optimal" to "infeasible". Not repaired, not edited; the session decides.**
   Model "0.7·z ≥ 7e8, z ≤ 1e9" (`against(0.7, 7e8, upper: 1e9)`), without presolve; HiGHS
   says optimal. Measured (`S/authors/scratch/probe-crossed.log`): after one dual pivot z is
   basic; through a factorization built afresh z = 1e9 exactly and the run is optimal (2
   factorizations); through the kept factors (one update) z = 1000000000.0000001, one unit
   in the last place above its bound, 1.19e-7 against a tolerance of 1e-7; the row has no
   usable entry and the loop says "infeasible" (1 factorization), and the certificate check
   accepts it (in exact arithmetic the stored 0.7 times 1e9 is 4.4e-8 short of 7e8). **The
   solve error measured there is exactly 0.0**: HiGHS's measure does not see one unit in the
   last place at 1e9. The primal method answers "optimal" under both values.
2. `RefinementTests.aStopInsideThePassKeepsTheAnswerAndRefactorsNothing(.dual)` (lines 81 to
   84): pins that a stop inside the refinement pass costs no factorization and returns the
   bits of the run without the pass. That held because the method ended on a fresh
   factorization; now it ends on updates, `refine` builds the factorization at its start
   (`SimplexEngine+Driver.swift` 951 to 968, code older than the step) and the stop comes
   after it.
3. `RefinementTests.theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates` (line 928, the
   test's own premise): pins that a vertex reached without the pass has 0 updates, so that
   one update made by hand gives 1.
4. `ResidualCorrectionTests.demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor`
   (line 327, 8 issues): pins that a run without the pass ends on values whose residual is
   under the rounding floor in every row. Through factors with updates, on the Hilbert
   family, it is not.

Not compared: whether the 45 other names fail in the base for the base's reasons. They fail
alike under both values of the switch, 5 of them are the hot-start names of `HH/HANDOFF.md`
(`HotStartFindingTests` 3, `HotStartReviewFindingTests3` 1, `…4` 1); the base itself was not
run.

**For row SPX-04.9:** `HotStartFindingTests.aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations`
still fails for `.dual` after this step: 3 factorizations over the root and its children in
64 iterations (was 12), against 1 + 64 / 100. The root builds 2 (its start, and the
refinement pass, which rebuilds a factorization that carries updates), the children 1 (the
fill rule). The row's "passes and leaves the findings suite" cannot hold of the test as
written.

**A sentence left as it is:** the doc comment of `aPlungeOfDepth10RefactorsNothingAtNodeStarts`
(`HotStartTests.swift` 820 to 823) still says that the one factorization of a child's run is
the one "a run that has pivoted builds before it concludes". With the default that is the
one the fill rule asks for. Only line 861 was ordered.

## Between the steps: one finding, one failing test

`Tests/ZTronLPSimplexTests/KeptFactorsFindingTests.swift` (new, suite `KeptFactorsFindingTests`,
in kit `SPX-04.8`): `theTwoConclusionsGiveTheSameAnswerOnACrossingWithinTheTolerance`, bare,
red (`S/logs/SPX-04.7-finding-crossing.log`: "on kept factors: .infeasible; after
refactoring: .optimal"). It is point 1 of the four names above.

## Step SPX-04.8, built (kit `S/kits/SPX-04.8`, 9 files, 08:27:11)

**Clock.** First write 08:17:30 (the tests); red 08:17:51; green 08:18:40; last mutant put
back 08:22:13 (283 s); the whole target 08:22:51 to 08:25:24; kit 08:27:11. From the first
write to the kit 9 min 41 s, 2 min 33 s of it the whole target: 7 min 8 s counted.

**Red** (`S/logs/SPX-04.8-red.log`, before any change of the loop): 46 tests, 20 issues in 5
tests: `aPrimalChildThatPivotsConcludesOnKeptFactors` 12,
`thePrimalLoopConcludesUnboundedAndInfeasibleOnKeptFactors` 2 ([2, 2] factorizations for
both ends), and the `.primal` cases of `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors` 2,
`aConclusionOnKeptFactorsIsTakenOnRecomputedValues` 2, `theUpdatesCarriedOverAPlungeStopAtTheInterval` 2.
The `.primal` cases of `afterRefactoringIsTheEngineBeforeTheStep` and
`aSolveErrorAboveTheToleranceRefactors` were green at once, by their nature (the loop was
the old one); they are held by mutants (c) and (a).
**Green** (`S/logs/SPX-04.8-green.log`): 46 tests in `HotStartTests` pass. The primal
records taken before step 7 hold bit for bit under `.afterRefactoring` and under a
tolerance of −1.

**Built, in `runPrimal` only** (`Sources/ZTronLPSimplex/SimplexEngine+Primal.swift`; no
declaration is new, public or internal):

- locals `var recomputeOnKeptFactors = false`, `var keptAt = -1`;
- at the loop top the refactor branch clears `recomputeOnKeptFactors`, and a new branch
  `else if recomputeOnKeptFactors`: `computePrimals()`, `_ = try checkResidual()`,
  `if phase == 2 { await computeDualsAsync() }`, `keptAt = iterations`;
- site "nothing prices out" (both phases: "optimal", and "infeasible" at the end of phase 1):
  `let verify = verifications < 8 && keptAt != iterations`; the condition is
  `factor.updatesSinceRefactor > 0 && (verify || (phase == 2 && !residualIsAcceptable()))`;
  then `verifications += 1` and `if verify && keepsFactorsToConclude() { recomputeOnKeptFactors = true } else { forceRefactor = true }`;
- site "unbounded": the same with `(verify || !residualIsAcceptable())`.

So the residual rule of §6.3 stands as it stood: a conclusion in phase 2 on an iterate
computed through kept factors needs `residualIsAcceptable()`, as one on updated iterates
does after the eighth verification; without it the factorization is built afresh. With
`.afterRefactoring` `keptAt` stays −1, `verify` is `verifications < 8`, nothing is measured.
The passage from phase 1 to phase 2 never built a factorization and is not touched; the
taboo reset is not touched. The loop ends: one recomputation on kept factors per iteration
count (a pivot and a flip both move the count), any other verification there is a
factorization, the cap of 8 is shared.

**HiGHS, read for the primal:** `HEkkPrimal::solvePhase1` and `solvePhase2`
(`highs/simplex/HEkkPrimal.cpp` 441 to 479 and 537 to 575: `finished = status.has_fresh_rebuild
&& num_flip_since_rebuild == 0 && !ekk_instance_.rebuildRefactor(rebuild_reason)`),
`HEkkPrimal::rebuild` (716 to 805: `rebuildRefactor` decides, then primals, `correctPrimal`
in phase 2, the infeasibilities, phase-1 or phase-2 duals by what was found), the reasons in
`iterate` (836 possibly optimal, 916 possibly phase 1 feasible, 1388 possibly primal
unbounded), `HEkk::rebuildRefactor` (`HEkk.cpp` 1991 to 2019). Differences: one measure per
conclusion, not two; a flip is an iteration here, so `keptAt` stands for HiGHS's flag and
its flip count; the tolerance is compared as given; phase 2 also asks for the residual of
§6.3; "phase 1 feasible" has no rebuild in this engine.

**Tests** (`Tests/ZTronLPSimplexTests/HotStartTests+KeptFactors.swift`):

- `aPrimalChildThatPivotsConcludesOnKeptFactors` (new). The helper has a branch for the
  primal method: an iteration there is a pivot or a flip and a flip is no update, so "the
  run ended with fewer updates than it began with plus its iterations" does not show a
  rebuild. It asserts: at most 1 factorization per hot child; with 0, the updates grow by at
  most the iterations; with 1, the run had more than 20 updates and iterations together
  (the fill rule cannot ask before); over the ten children at most (their iterations) / 21;
  1 with `.afterRefactoring`. The dual branch is as it was.
- `thePrimalLoopConcludesUnboundedAndInfeasibleOnKeptFactors` (new, beside the row's three):
  two small LPs, cold, that pivot and end "unbounded" and "infeasible" in phase 1: [1, 2]
  factorizations under the two values, the same status.
- `.primal` added to `afterRefactoringIsTheEngineBeforeTheStep`,
  `aSolveErrorAboveTheToleranceRefactors`, `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors`,
  `aConclusionOnKeptFactorsIsTakenOnRecomputedValues`, `theUpdatesCarriedOverAPlungeStopAtTheInterval`.

**Mutants** (logs `S/logs/SPX-04.8-mutant-*.log`; each put back, `cmp`):

- (a) the rule ignores the solve error: killed by `aSolveErrorAboveTheToleranceRefactors`
  (`.dual` and `.primal`); the same at the two primal sites alone (pa): killed by its
  `.primal` case.
- (b) `<` in place of `<=`: **survives** again, 46 pass.
- (c) the rule does not read the switch: killed by `afterRefactoringIsTheEngineBeforeTheStep`,
  `aDualChildThatPivotsConcludesOnKeptFactors`, `aPrimalChildThatPivotsConcludesOnKeptFactors`,
  `thePrimalLoopConcludesUnboundedAndInfeasibleOnKeptFactors` (44 issues); the same at the
  two primal sites alone (pc): killed by the last two and the `.primal` case of the first
  (22 issues).
- (d) the primal recomputation skips `checkResidual()` (pd): killed by the `.primal` cases
  of `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors` (2 issues) and
  `aHotChildAfterEveryEndingEqualsTheChildSolvedCold` (1).

**Factorizations over the root and the ten children of step 5's plunge** (from
`HotStartFindingTests.aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations`, which
prints them): dual 12 before, 3 now, in 64 iterations; primal 12 before, 5 now, in 111. The
root builds 2 under either value (its start; then the conclusion, or now the refinement
pass, which rebuilds a factorization with updates): a whole solve saves nothing, a run
without the pass does.

**Lint:** the same 10 lines as before step 7, none in the step's files
(`S/logs/lint-after-8.log`).

**The whole `ZTronLPSimplexTests` after step 8** (`S/logs/simplex-after-8.log`,
`simplex-names-after-8.txt`): 608 tests in 96 suites, 53 names. Against the list after step
7, four are new and none is gone: the finding's test above, and three of `BoundShiftTests`
that moved with the primal loop. None is edited.

5. `largeDriftElsewhereEndsAtTheOptimumOrFails` (line 815): pins that 2 of 20 runs under the
   fault hook (a push of 1e-3 at every iteration) end as the failure "not maintained"; now 3.
   Every run still ends at the optimum with an answer that holds, or as that failure after
   100 returns: the expectations inside the loop pass.
6. `largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays` (line 859): pins 15 failures of
   40 under the same hook; now 13. The expectations inside the loop pass.
7. `demonstration_aRealDriftIsSolvedAtTheCostOfALongCleanUp` (lines 896 to 904): pins what the
   old conclusion cost on instance 5069 (more than 396 iterations, the warning of a long
   clean-up, the failure under a clean-up budget of 500). Now the run ends optimal after 51
   iterations, at the planted optimum to 1e-6 with a violation under 1e-6 (lines 893 to 895
   pass). Under both values the run carries the warning "the optimal basis could not be
   factored afresh": measured, 1,518 iterations with `.afterRefactoring`
   (`S/logs/SPX-04.8-withdrawn-finding.log`; a second finding's test I wrote on the belief
   that the warning was new was wrong and is withdrawn; the file is the kit's).

## After kit SPX-04.8: one more failing test (kit `S/kits/SPX-04.8-findings`, 08:53:45)

The kit equals `SPX-04.8` but for `Tests/ZTronLPSimplexTests/KeptFactorsFindingTests.swift`,
which has a second bare test, `theTwoConclusionsGiveTheSameAnswerOnTheCrossingAtALargeMagnitude(_:)`,
for `.dual` and `.primal` (`S/logs/SPX-04.8-findings.log`: 2 tests, 3 issues). The six
source files were compared with kit `SPX-04.8` before it: the same. Lint: the same 10 lines.

It came from the branch-and-bound run below. On 0.7·z ≥ 7e11 with 0 ≤ z ≤ 1e12, without
presolve:

| | on kept factors (default) | after refactoring |
|---|---|---|
| dual | infeasible, z = 1000000000000.0001, 1 factorization in 1 iteration | optimal, z = 1e12, 2 in 1 |
| primal | infeasible, z = 1000000000000.0001, 1 factorization in 2 iterations | optimal, z = 1e12, 2 in 2 |

So the finding of point 1 is in the primal loop as well, the loop of step 8: at 1e9 the
primal method was optimal under both values, at 1e12 it is not. The value through the kept
factors is one unit in the last place above the bound (1.2e-4 at this magnitude, against a
tolerance of 1e-7); through a fresh factorization it is the bound. Not repaired: no small,
clear repair is known to me. HiGHS 1.16.1 on this model, by the note of the test that
pins it: "infeasible" with its presolve, "unknown" without; on the model at 1e9: "optimal".

## After step 8: `ZTronLPBranchAndBoundTests`, once (outside the clock)

`S/logs/bb-after-8.log` (08:28:07 to 08:30:38): 1,221 tests in 129 suites, 432 issues, 228
failing names (`S/logs/bb-names-after-8.txt`). Against
`/private/tmp/claude-501/s/642156962994/scratchpad/unb01/logs/bb-names-after-5b.txt` (200
names): 30 names only now, 2 only then (`aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`,
`aLimitOfTheCallerLeavesTheOldAnswer`: time limits under load).

To tell the step's from the rest I ran the target a second time with `.afterRefactoring` as
the default of `Simplex.init` (`S/logs/bb-old-default-after-8.log`, 214 names,
`bb-names-old-default-after-8.txt`; `Simplex.swift` put back, the same as the kit's). Of the
30:

**14 fail alike with the old conclusion: not the step's.** 13 are in review suites of other
groups that the list of two hours ago did not have (`ReviewUNB01Step1Tests` to `Step4Tests`:
11; `ReviewCUT23Tests`: 2), and `aLooseGapStopsEarlyAndReportsIt(_:)`
(`BranchAndBoundTests.swift:299`, the same issue in both runs). List:
`S/authors/scratch/bb-new-both-defaults.txt`.

**16 fail only with the new default** (`S/logs/bb-names-moved-with-the-default.txt`). None is
edited. By what each pins:

*An answer:*

1. `everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude`
   (`RowAgainstABoundEngineTests.swift:219`, 3 issues): pins "optimal" at z = 1e12 from all
   seven solves. Now "infeasible" from simplex dual, simplex primal and interior point, each
   without presolve. The finding above, with its test.

*The step's own purpose:*

2. `aHotNodeLPThatPivotsAndConcludesBuildsAFactorization` (`NodeHotStartReviewTests.swift:499`,
   506): pins that no hot node LP that pivots concludes without a factorization of its own.
   Now: hot, pivoting, optimal with 0 factorizations 809 times (with 1: 13); infeasible with
   0: 121; cutoff with 0: 227. The specification expects this one to be restated in step 9.

*Records of bits and counts, read under the old conclusion (status, nodes and iterations
the same where they are in the record, unless said):*

3. `aDeterministicReducedSearchIsTheSameInAnotherProcess` (`ReviewMPR02GroupTests.swift:526`):
   the objective's bits of two searches, now 1 and 2 units in the last place away; nodes
   and iterations as recorded.
4. `aSearchWithoutCliqueCutsIsWhatItWas` (`CliqueCutTests.swift:214`, 16 issues) and
5. `cliqueCutsCloseTheGapOnK5` (`CliqueCutTests.swift:533`): the fingerprints of searches
   before the clique cuts; the last bits of a bound of a cut round and the hash of the point
   moved, nothing else of the 16 fields.
6. `theDefaultSearchIsWhatItWasBeforeTheGroup` (`ReducedSearchTests.swift:154`, 4 issues):
   the bits of the point of two models, now different in the last two digits.
7. `aSearchWithoutCutsIsWhatItWasBeforeTheLoop` (`BranchAndBoundTests+Cuts.swift:484`, 4
   issues): LP iteration counts (3,236 now for 3,241 recorded on "random 10x40, primal").
8. `theCostOfRaisingSmallTermsIsMeasured` (`CutTests.swift:6069` on, 10 issues),
9. `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured` (`CutTests.swift:6181` on, 40),
10. `theCutsOfTheNetlibProblemsEndToEnd` (`CutTests.swift:7733` on, 6) and
11. `theRowsOfSolvedProblemsAreScaledToTheirOwnColumn` (`CutTests.swift:6824`, 6825):
    counts of rows, cuts and terms read from the bases and values of solved LPs (for
    example the rows whose scale is not one, per netlib problem: 36, 82 and 328 now where
    34, 79 and 335 are recorded). Not looked at one by one.

*Seeds and a mix chosen under the old conclusion:*

12. `aStartThatIsNotDualFeasibleInTheNewScalingIsRepaired` (`CutTests+Loop.swift:398`): pins
    that the re-solve of seed 8 needs a phase 1; now it needs none ("take another").
13. `wideScaleResolvesSayWhatColdSolvesSay` (`CutTests+Loop.swift:471`): pins that among 13
    seeds at least one re-solve ends infeasible; now 10 optimal, 0 infeasible. The
    expectations per seed (the re-solve says what the cold solve says) pass. Not checked:
    which seed was infeasible before and what it is now (its LP is built from a root solved
    with the default, so it is another LP).

*That two solves of one vertex give the same bits:*

14. `cutRoundsReportBoundImprovements` (`BranchAndBoundTests+Cuts.swift:254`, 282; model 7,
    both methods): pins that every round of the loop that raises the bound raises it by
    more than the tree's 1e-9. Now a round returns −127.00000011075007 after
    −127.00000011075024, 1.7e-13 higher; the test counts it as a fifth improvement, the
    search reports four.

*Determinism, and this is older than the step:*

15. `twentyDeterministicRunsOverFourThreadCountsAreOneSearch(_:)`
    (`NodeHotStartReviewTests.swift:437`; "unit vertex cover 22/60 #1", dual, cuts on, both
    branching rules) and
16. `theObservedEngineIsTheSearchOfSimplexItself(_:)` (`NodeHotStartReviewTests.swift:350`,
    `.dual`, the same model): pin that deterministic searches of one model are one search,
    event for event. In this run searches with one thread differed from the first with one
    thread, in the events line only.

    Three probes (`S/authors/scratch/probe-determinism*.log`, sources beside them as
    `.swift.txt`; the probe file is out of the package): alone, 0 of 15 one-thread searches
    differ, under either conclusion. With ten searches of other models beside them, of 24
    one-thread searches in a row, each on a strategy of its own, 10 and 14 differ from the
    run alone on kept factors, and 7 and 12 after refactoring. What differs is the fourth
    `boundImproved` of the root's cut rounds: 13.499992095424904 against 13.499992089779331;
    status, objective, nodes, iterations and the point are the same. So the search of this
    model with cuts is not one search when other searches run in the process, with the old
    conclusion as with the new: the two tests passed in the old-default run by the load of
    that run. The cause is not found (the cut code reads the clock only for its summary).
    No test written: it would belong to the branch-and-bound target, another group's.

## Open choices, each built as the nearest reading

- **"Infeasible" on kept factors (the finding, both loops).** Built: every conclusion goes by
  one rule, as in HiGHS. A way to offer, not built and not measured: conclude "infeasible"
  and "unbounded" only on a factorization built afresh, "optimal" and the cutoff on kept
  factors. It leaves HiGHS's rule and costs a factorization per infeasible child (121 of the
  1,287 hot node LPs counted above).
- **Line 861** restated as the hand-off decided; the doc comment of that test (lines 820 to
  823, "the one is the factorization a run that has pivoted builds before it concludes") is
  now untrue under the default and was left.
- **Row SPX-04.9** says `aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations`
  "passes and leaves the findings suite". It cannot as written: 3 factorizations (dual) and 5
  (primal) against 1 and 2, because the root still builds two and the fill rule asks after
  22 updates on 20 rows.
- **The `<` mutant** survives in both steps: no input was found on which the measured error
  equals the tolerance.
- **The primal child's "rebuilt"** is asserted by necessary conditions, since an iteration
  there is a pivot or a flip.
- **A whole solve** now builds its second factorization in the refinement pass instead of at
  its conclusion; only a run without the pass (a node LP) saves it.

## Not checked

- The base's own list of `ZTronLPSimplexTests` and of `ZTronLPBranchAndBoundTests`: both
  were taken through the switch (the default set to `.afterRefactoring`), not from a build
  of the base. No second old-default run of the Simplex target after step 8.
- Release builds, the corpora (netlib beyond what the two targets run, MIPLIB), the other
  test targets (`ZTronLPOptimizerTests`, `ZTronLPInteriorPointTests`, Core).
- The records of names 8 to 11 one by one; the seed of name 13.
- The cause of the determinism finding, and whether the new default makes it more frequent.
- Whether the three `BoundShiftTests` counts hide more than counts (their checks per run
  pass).
- No Lean file was needed: nothing here is built on a claim beyond what the notes of step
  SPX-04.6 and 04.7 cite; mirroring `HEkkPrimal` is a design choice, read at the lines given.
