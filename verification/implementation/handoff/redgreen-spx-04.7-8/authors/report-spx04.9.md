# Report: SPX-04.9 (test only): the two conclusions against each other, and what moved

Model: claude-fable-5-2. Paths: S = `/private/tmp/claude-501/s/642156962994/scratchpad/spx47`,
PKG = `/private/tmp/claude-501/s/642156962994/scratchpad/spx/pkg`. Times are local (CET),
2026-12-22; the run began 12:50:38. The machine's load average was 350 to 870 throughout.

No source file is changed. The one scratch edit of the default's line (`Simplex.swift`, line
122, `conclusion: Conclusion = .onKeptFactors,`) was made at 13:02:53 and put back at 13:10,
content and modification time: `cmp` with `S/kits/SPX-04.8-findings/Sources/ZTronLPSimplex/Simplex.swift`
says the same. The old default was built into a second build folder
(`S/authors/scratch9/build-old`, seeded with the resolved dependencies of PKG's, no download),
so PKG's own build never saw the edit.

## 1. The row's test: `HotStartTests.theTwoConclusionsGiveTheSameAnswer`

In `Tests/ZTronLPSimplexTests/HotStartTests+KeptFactors.swift` (appended, with the helpers
`KeptAnswer`, `KeptComparison`, `keptComparisonModel`, `keptNetlibNames`, all private).
`.onKeptFactors` against `.afterRefactoring`, both named, `.dual` and `.primal`:

- **40 random LPs** of the suite's family (`randomMILP` relaxations, 6 to 14 rows, 10 to 22
  columns, seeds 400 to 439, half with data that is not whole), solved whole without
  presolve: 30 as generated (optimal), 5 without a point (every column held at half its upper
  bound or above), 5 unbounded (the first column free below with a positive cost). The test
  asserts the three endings are there: 60, 10 and 10 over the two methods.
- **the 30 nodes of step 3** (the seeds and the bound change of
  `aChildSolvedHotEqualsTheChildSolvedCold`), the root and the child started hot on an engine
  of each conclusion; the roots are compared too.
- **the plunge of step 5** (`keptPlunge`, 12 runs).
- **netlib**: the three smallest files in a debug build (afiro, sc50b, sc50a), all 13 in a
  release build, each with the default options and without presolve and scaling.
- The same status; at an optimum the objective to 1e-9 of max(1, |objective|), which is how
  `sameAnswer` of this suite compares (relative, with a floor of 1).

**Clock.** The test was written from 12:52:22 to 12:53:33 (71 s) beside the first build, put
into the file at 13:01:37 when that build no longer read the sources, and passed on its first
run (13:15:33, on the old-default build: the test names both conclusions itself). Nothing of
it was changed after that run.

**Red** (`S/logs/SPX-04.9-red.log`, 13:21): against the scratch expectation "both conclusions
build the same number of factorizations": 47 tests, 92 issues, all in this test. Restored
(`cmp` with the saved file). **Green** (`S/logs/SPX-04.9-green.log`, 13:23): 47 tests in
`HotStartTests` pass.

**Debug, per family** (factorizations and iterations: after refactoring / on kept factors):

| family | cases | status differences | largest objective difference | factorizations | iterations |
|---|---|---|---|---|---|
| random LPs | 80 | 0 | 0 | 169 / 150 | 879 / 879 |
| roots of the nodes | 60 | 0 | 0 | 123 / 123 | 569 / 569 |
| nodes | 60 | 0 | 4.1e-16 | 59 / 1 | 122 / 122 |
| plunge | 24 | 0 | 6.4e-16 | 28 / 10 | 179 / 179 |
| netlib (3 files, 12 solves) | 12 | 0 | 0 | 26 / 24 | 457 / 457 |

Debug netlib, per solve (status optimal in all; factorizations old / new; iterations equal):
afiro dual 3 / 2 (14 iterations), afiro dual plain 3 / 2 (21), every other 2 / 2 (sc50b 49
and 48, sc50a 49 and 49, afiro primal 16 and 16).

**Release**: see section 7.

**The author's finding (item 6 of the brief).** None of my 80 LP solves, 60 roots, 60 nodes,
24 plunge runs and 12 netlib solves (debug) shows a status that differs between the
conclusions: 0 of 236. The finding's two tests stay red in `KeptFactorsFindingTests.swift`
(not edited), and so do its older pins `theAnswersOnTheModelsRunOnHiGHS(.dual)` and
`everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude`.

## 2. `aPlungeBuildsOneFactorizationAndOnePerIntervalOfItsIterations`: does not pass, stays

Left where it is, red, in `HotStartFindingTests` (`Tests/ZTronLPSimplexTests/HotStartFindingTests.swift`).
Measured today over the root and its ten children, interval 100:

| | iterations | allowed (1 + iterations / 100) | after refactoring | on kept factors |
|---|---|---|---|---|
| dual | 64 | 1 | 12 | 3 |
| primal | 111 | 2 | 12 | 5 |

The row's "passes and leaves the findings suite" cannot hold of the test as written. What
the sentence would have to say to be true of the default: the root's run builds two (its
start, and the refinement pass, which rebuilds a factorization that carries updates), and
the ten children together build no more than the fill rule and the interval ask for, here
1 (dual) and 3 (primal): "at most 2 for the root and, over the children, 1 per interval of
their iterations and 1 per (rows + 1) updates the fill rule counts". That children's part is
what `aDualChildThatPivotsConcludesOnKeptFactors` and `aPrimalChildThatPivotsConcludesOnKeptFactors`
already assert. The session amends the row.

## 3. `NodeHotStartReviewTests.aHotNodeLPThatPivotsAndConcludesBuildsAFactorization`, restated

`Tests/ZTronLPBranchAndBoundTests/NodeHotStartReviewTests.swift`: the searches moved into
`costOfTheNodeLPs(_:label:)`, run once per conclusion (the node engine is
`Simplex(.dual, conclusion:)`); `perRun` added. With `.afterRefactoring` the test asserts
what it asserted, as recorded; with `.onKeptFactors`: more than 500 hot starts, more than 300
hot node LPs that pivot and conclude, more than nine in ten of them without a factorization,
both endings among those, more than 50 cut off with none, fewer factorizations per node LP
and per hot node LP than after refactoring; and that the default is `.onKeptFactors`. It
passes (`S/logs/bb-after-9.log`). The table of item 55 (j), debug (21 small models and
`p0033`, dual, no cuts, one worker):

| | node LPs | hot | factorizations per node LP | per hot one | per cold one |
|---|---|---|---|---|---|
| after refactoring | 2,378 | 52.2 % | 1.228 | 0.728 | 1.774 |
| on kept factors | 2,333 | 51.7 % | 0.490 | 0.012 | 1.001 |

Hot, pivoting, by ending and factorizations built: after refactoring optimal 1: 795,
infeasible 1: 109, cutoff 0: 224; on kept factors optimal 0: 759, optimal 1: 13, infeasible
0: 109, cutoff 0: 218, cutoff 1: 2. Cold pivoting optimal: 640 with 2 before, 644 with 1 and
1 with 2 now. (The release figures of item 55 (j), six MIPLIB 3 models, were not run.)

## 4. Before and after: the names that move with the default (today's repository)

Runs (each whole target, debug): kit tree with the new default `simplex-after-8b.log` (54
names; build 593 s, tests 303 s), `bb-after-8b.log` (241 names; 529 s); the old default
`simplex-old-default-8b.log` (53 names; 287 s), `bb-old-default-8b.log` (226 names; 391 s);
the build of the old default 440 s. Name lists beside them (`*-names-*.txt`), the
differences in `simplex-names-moved-with-the-default-8b.txt` and
`bb-names-moved-with-the-default-8b.txt`.

### ZTronLPSimplexTests: 7 names fail only with the new default, 6 only with the old

Only with the old default, the steps' own tests of the default, as they must:
`aConclusionOnKeptFactorsIsTakenOnRecomputedValues`, `aDualChildThatPivotsConcludesOnKeptFactors`,
`aPrimalChildThatPivotsConcludesOnKeptFactors`, `aFailingResidualCheckRefactorsBeforeAConclusionOnKeptFactors`,
`theDefaultConclusionIsOnKeptFactors`, `theUpdatesCarriedOverAPlungeStopAtTheInterval`.

Only with the new default:

| name | cause | what it got |
|---|---|---|
| `CrossedBoundsEngineNoteTests.theAnswersOnTheModelsRunOnHiGHS(.dual)` | a **status**: "infeasible" for "optimal" on 0.7·z ≥ 7e8, z ≤ 1e9 | not edited; the author's finding, its test is in `KeptFactorsFindingTests` |
| `RefinementTests.aStopInsideThePassKeepsTheAnswerAndRefactorsNothing(.dual)` | a count of factorizations and last bits: after a conclusion on kept factors the refinement pass builds the factorization it works on before the stop | `.afterRefactoring` named (helper `solve` takes `conclusion:`); the comment says what the default does |
| `RefinementTests.theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates` | a count of updates: the vertex of the premise now carries its own updates (1 expected) | `.afterRefactoring` named (helper `withVertex`) |
| `ResidualCorrectionTests.demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor` | residuals: on kept factors rows of the Hilbert family end above the rounding floor (8 issues) | `.afterRefactoring` named (helpers `withUnrefinedVertex`, `onTheHilbertFamily`) |
| `BoundShiftTests.largeDriftElsewhereEndsAtTheOptimumOrFails` | a count under the fault hook: 3 of 20 fail, 2 recorded | `.afterRefactoring` named (helper `primalRun` takes `conclusion:`); the new count in the comment |
| `BoundShiftTests.largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays` | the same: 13 of 40, 15 recorded | `.afterRefactoring` named; the new count in the comment |
| `BoundShiftTests.demonstration_aRealDriftIsSolvedAtTheCostOfALongCleanUp` | an iteration count and a status under a planted cap: 51 iterations for more than 396 (1,518), no long clean-up, the capped run optimal | `.afterRefactoring` named in the test's strategy; the new count in the comment |

Each of the six edits gives the old conclusion explicitly: none of the six tests is about
the default, and each record stays the record it was. The helpers' new parameter defaults to
`Simplex().conclusion`, so every other test of those files runs the default as before.
After: `simplex-after-9.log`, 610 tests, 48 names: the 54 less these six, nothing else moved.

### ZTronLPBranchAndBoundTests: today's difference

Only with the new default (17 names), by cause:

| name | cause | what it got |
|---|---|---|
| `everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude` | a **status** (z = 1e12: "infeasible" for "optimal") | not edited; the author's finding |
| `aHotNodeLPThatPivotsAndConcludesBuildsAFactorization` | the step's purpose (it fails in both of today's lists: the old-default build held the restated test, which asserts the default) | restated, section 3; passes |
| `aDeterministicReducedSearchIsTheSameInAnotherProcess` | last bits of two objectives (1 and 2 units in the last place); nodes and iterations as recorded | **read again** under the new default, as the test's own comment prescribes: `…606d` to `…606c`, `…3ec6` to `…3ec4`; passes in the after-9 run (another process) |
| `theDefaultSearchIsWhatItWasBeforeTheGroup` | last bits of two points | `.afterRefactoring` named (`engine: Simplex(.primal, conclusion: .afterRefactoring)`, the default engine); passes |
| `aSearchWithoutCutsIsWhatItWasBeforeTheLoop` | LP iteration counts: 3,236 for 3,241 (random 10x40, primal), 64 for 63 (model 21, dual) | `.afterRefactoring` named in the test's engine; passes |
| `theCostOfRaisingSmallTermsIsMeasured` | counts and sums read from the bases and points of 70 solved LPs | `.afterRefactoring` named (`solvedLPs`, `solvedRelaxations` take `conclusion:`, passed by `theSeventySolvedProblems`); passes |
| `theCostOfRaisingSmallTermsOnTheNetlibProblemsIsMeasured`, `theCutsOfTheNetlibProblemsEndToEnd`, `theRowsOfSolvedProblemsAreScaledToTheirOwnColumn` | the same on the 13 netlib LPs | `.afterRefactoring` named in `solvedNetlibProblems`; all three pass |
| `aStartThatIsNotDualFeasibleInTheNewScalingIsRepaired` | a seed chosen on the old conclusion (seed 8 "needs no phase 1: take another") | `.afterRefactoring` named in the solve of `loopWideCase`, whose point makes the rows; passes |
| `wideScaleResolvesSayWhatColdSolvesSay` | **a status of a re-solve** (10 optimal, 0 infeasible among 13 seeds) | still red after the edit of `loopWideCase`: see section 5 |
| `aSearchWithoutCliqueCutsIsWhatItWas` | last bits of a cut round's bound and of the point (16 keys) | `.afterRefactoring` named in the node engine: 14 keys are the record again; **2 keys still differ** (`k5|default`, `k5|all3`): see section 6 |
| `cliqueCutsCloseTheGapOnK5` | the same key `k5|default` | the same; **still red** |
| `cutRoundsReportBoundImprovements` | two solves of one vertex no longer give the same bits: a round returns −127.00000011075007 after −127.00000011075024 (1.7e-13 higher, model 7, both methods); the test counts five improvements, the search reports four | **not edited, still red**: it is no pin; section 6 |
| `twentyDeterministicRunsOverFourThreadCountsAreOneSearch(_:)` | determinism under load, older than the step (the author's probes: under either conclusion) | not edited |
| `aLooseGapStopsEarlyAndReportsIt(_:)`, `theSearchForAPointFindsThePointOfParityModels`, `theSearchWithGomoryAndMIREnds` | **not the default**: searches that are not deterministic or end at a time limit of 10 or 30 s, on a machine at load 600 (the first two failed under both defaults in the author's runs, the third under neither; in the after-9 run the last two pass again) | not edited |

Only with the old default (2): `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps`,
`aLimitOfTheCallerLeavesTheOldAnswer`: time limits under load, as in the author's runs.

Against the author's 16: `theObservedEngineIsTheSearchOfSimplexItself(_:)` did not fail today
(load); the three time-limit names are new today.

After (`bb-after-9.log`, 1,242 tests, 231 names; 489 s, beside the simplex target, 355 s, and the release build): gone from the 241 are
the nine settled above (and the two time-limit names); new is
`whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine` ("noSolution, stopped by the time
limit" at δ = 1e-8: this run shared the machine with the simplex target and the release
build). Still red of what moved with the default: the two clique tests, `cutRoundsReportBoundImprovements`,
`wideScaleResolvesSayWhatColdSolvesSay`, the finding's pin, the determinism test.

## 5. `wideScaleResolvesSayWhatColdSolvesSay` is not settled, and no finding is shown

The test asks that among the LPs of wide scale of 13 seeds a re-solve ends "infeasible";
under the new default it counts 10 optimal and none infeasible, also after the first solve
of `loopWideCase` was given `.afterRefactoring`. A status that moves is a finding by the
brief, so I wrote a bare test for it (`aResolveOfAnLPOfWideScaleEndsTheSameUnderBothConclusions`,
a suite of its own in the branch-and-bound tests) and ran it (`S/logs/SPX-04.9-finding-wide.log`):
on the 10 LPs that today's `loopWideCase` gives, the re-solve from the old basis ends
optimal under both conclusions and a cold solve says optimal under both, on every seed
(factorizations 2 or 3 after refactoring, 1 on kept factors on nine of ten; seed 8: 19
iterations and 3 factorizations against 20 and 1). **The test passes, so it is no finding
and it is not in the kit** (kept as `S/authors/scratch9/probe-wide-resolves.swift.txt`).
What is left: `loopWideCase` makes its rows from more than its first solve, so today's LPs
are not the ones the 13 seeds were chosen on, and none of today's is infeasible under
either conclusion. Whether the LP that ended "infeasible" before would end so under the
default was **not established**: that LP was not rebuilt. The test stays red and unedited
beyond the helper's one line; its own words ask for other seeds in such a case. The last
build of PKG held the probe's file; it was taken out afterwards without a rebuild (no
other file refers to it).

## 6. Open, for the session

- **A search with cuts cannot be given the old conclusion.** `CutLoop.resolve`
  (`Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, line 124) builds its own
  `Simplex(.dual, presolve: false)`: the re-solves of the cut loop conclude as the default
  says, whatever `conclusion` the search's engine names. So `.afterRefactoring` on the node
  engine is not the search before the steps when cuts are on, and the two clique records of
  `k5` with cuts cannot be kept by naming the old conclusion. Two ways: the loop takes the
  engine's conclusion (a source change, not this step's), or the three records
  (`k5|default`, `k5|all3`) are read again; today's fingerprint with the old node engine and
  the new re-solve is in `bb-after-9.log` (`b[…, "3ff000000101b2ba"]`).
- **`cutRoundsReportBoundImprovements`** assumes that a round which does not improve returns
  the bits of the round before. Under the default it returns a bound 1.7e-13 higher; the
  search's own rule (more than 1e-9) reports four improvements, the test's reading five.
  Either the test reads the rounds by the tree's rule, or its engines name
  `.afterRefactoring`; both change what the test says, so neither was made.
- **Row SPX-04.9's sentence on the plunge test** (section 2).
- The mutant `<` for `<=` of the author still has no test.

## 7. Release

**Not done: the release run is owed.** `swift test -c release --filter ZTronLPSimplexTests.HotStartTests`
was started at 13:23:45, when the debug runs were green. At 13:39, after 15 minutes, the
build stood at task 586 of 599, with three compiler processes of 10 to 12 minutes each on
test targets and no end in sight before the 60-minute stop. I stopped it (an interrupt to
my `swift test`, then its three compilers by their process ids, each checked to be of
PKG's build folder) so that the finding's test of section 5 could be built: one build at a
time. `S/logs/SPX-04.9-release.log` holds the build's output up to there and no test.
Owed: that command once, and its table in this report: 13 instances, both methods, with
the default options and without presolve and scaling, 52 solves under each conclusion. The
row's "all 13 instances in release" is therefore **not shown**; in debug the test passes on
the three smallest.

## 8. Lint, kit

Lint (`S/logs/lint-after-9.log`): 13 lines against 10 after step 8; nothing in this step's
edits: two lines of `ReviewUNB01GroupTests.swift` (another group's file, in the repository
since), the line of `NodeHotStartReviewTests.swift` that was at 634 and is at 681 (the same
line, below my 47 new ones), and the specification's own lint line.

Kit `S/kits/SPX-04.9` (13:48:54, 18 files): the 9 of kit `SPX-04.8-findings` (its six
source files unchanged, `Simplex.swift` compared once more), with `HotStartTests+KeptFactors.swift`
changed, and 9 test files more: `RefinementTests.swift`, `BoundShiftTests.swift`,
`NodeHotStartReviewTests.swift`, `BranchAndBoundTests+Cuts.swift`, `CliqueCutTests.swift`,
`CutTests.swift`, `CutTests+Loop.swift`, `ReducedSearchTests.swift`, `ReviewMPR02GroupTests.swift`.
**The tree is not green apart from the finding suites**: four regular tests that moved with
the default are still red (the two clique tests, `cutRoundsReportBoundImprovements`,
`wideScaleResolvesSayWhatColdSolvesSay`), beside the finding's two older pins and the
determinism test. Nothing of mine is left running; the second build folder
`S/authors/scratch9/build-old` (old default, 3 GB) can be deleted.

## 9. Not checked

- The release figures of the node test (six MIPLIB 3 models); the item 55 (j) table above
  is the debug one.
- Whether the re-recorded objectives of `aDeterministicReducedSearchIsTheSameInAnotherProcess`
  hold in a release build (they passed in one other debug process).
- The other test targets (`ZTronLPOptimizerTests`, `ZTronLPInteriorPointTests`,
  `ZTronLPCPSATTests`, Core, Integration) under the new default: not run before or after.
- The base itself (`S/base`) was not built: "before" is today's tree with the default set
  to `.afterRefactoring`, which also held this step's new tests (they name both conclusions).
- The three time-limit names were not run again alone on a quiet machine.
- No Lean file: the step is a comparison of runs, it rests on no claim.

## Finishing pass (2026-12-22, 13:55 to 14:36; model claude-fable-5-2)

Brief `S/authors/brief-spx04.9b.md`. No source file changed. Written: five test files of
`Tests/ZTronLPBranchAndBoundTests` (three edited, two new), logs `S/logs/9b-*`,
`build-9b-1.*`, `bb-after-9b.*`, scratch in `S/authors/scratch9b/`. The session's release run
held the build folder until 14:13, so the probes of points 1 and 4 were programs of their
own (`scratch9b/standalone/`: one file each, compiled with `swiftc` against the debug
products of PKG as they stood, no SwiftPM build), and the first SwiftPM build of this pass
began at 14:14 (`build-9b-1.log`, 287 s).

### Two things the brief had from section 4 and 5 above are not so

- **Clique records: 13 of 20 keys differ with `.afterRefactoring` in the node engine, not
  2.** `bb-after-9.log` already shows the 13 (lines 31449 to 32150), and a second run today
  (`9b-clique-run1.log`, the debug bundle of 13:41, run alone) gives the same bits: every
  search with cut rounds but `knapsack3|mir`. The sentence "14 keys are the record again;
  2 keys still differ" of section 4 is wrong: 3 keys came back (`packing1|none`,
  `packing1|mir`, `mixed7|none`), and the points of `mixed7`.
- **`wideScaleResolvesSayWhatColdSolvesSay` was not red for a re-solve.** With the kit's
  helper the LPs of seeds 0 to 8 and 11 are bit for bit those of before (same hash of the
  matrix and sides); seed 12, the one `.infeasible`, has NO LP under the default: the
  primal solves of `loopStep` no longer find it a step.

### Point 1: the wide-scale re-solves, and one finding (an objective, not a status)

(a) `loopWideCase(seed:rows:)` and `loopStep(from:using:conclusion:)` take the conclusion of
the solves that make the rows (default: the engine's default, so every other caller is as
in kit SPX-04.9). With `.afterRefactoring` in every solve the 13 seeds give 11 LPs (9 and
10 have none); re-solved after refactoring: 10 optimal, 1 infeasible (seed 12, 19 x 12, one
row, 3 iterations, with a ray), and a cold solve says the same on each: the test as it was
passes on them (`scratch9b/standalone/wide13.txt`, lines "WIDE old").

(b) On those 11 LPs the re-solve under `.onKeptFactors` (the loop's own `CutLoop.resolve`
and an engine run alike) ends as under `.afterRefactoring` on every seed: 10 optimal, seed
12 infeasible with a ray, cold solves infeasible under both conclusions. Largest difference
of an optimal objective between the two re-solves: seed 8, 5075452.559533182 against
5075452.559561992 (5.7e-12 relative; cold 5075452.559562231). Over seeds 13 to 199 with the
kit's helper (158 LPs: 138 optimal, 18 infeasible, 2 numerical failures; the files
`scan-kit-*.txt`) the loop's re-solve, the re-solve after refactoring and the one on kept
factors end alike on every seed, and the cold solves agree on every seed that is not
optimal. **No re-solve changes its status with the conclusion: 0 of 169 LPs** (the 11 old ones and
the 158; ten of the old ones are the kit's own of seeds 0 to 11). So there is no finding
of the kind the brief named (a re-solve's status), and the suite it named holds the
finding below instead.

**Finding (high): `KeptFactorsWideScaleFindingTests.thePrimalMethodGivesOneOptimumUnderBothConclusionsOnALPOfWideScale`**
(new file, red on purpose). Why seed 12 lost its LP: on the LPs that `loopStep` lays around
its optimum x* (same rows, columns within 10 of x*, random costs), the primal method
without presolve answers "optimal" under both conclusions with different objectives
(`scratch9b/standalone/steps/steps12.txt`):

| LP of the seed | primal, after refactoring | primal, on kept factors | dual (both conclusions) |
|---|---|---|---|
| 4th | −7.113652576525518, 56 iterations | −6.867995126408941, 50,019 iterations | −6.867994958512016, 50,017 |
| 6th | −3.975253061753838, 56 | −3.874352774240487, 50,019 | −3.874352310347537, 50,018 |
| 7th | −5.619967209933768, 56 | −5.591364870723432, 50,019 | −5.591364851252156, 291 |
| 9th | 1.5495716522840466, 56 | 1.6373024642720955, 50,019 | 1.6373028587134097, 50,018 |
| 10th | −7.491720886473364, 56 | −7.461701088331068, 2,297 | −7.461701067827341, 50,020 |

On the 4th (`scratch9b/standalone/feas/feas12.txt`) the point after refactoring misses a
bound by 1.1e-10 and a row by 2.4e-7 (1.2e-10 of the row's terms); the point on kept
factors misses a bound by 1.0e-6 and a row by 1.9e-9; the dual's a bound by 1.2e-6. So the
default now calls optimal a value 3.5 % above a point of the LP, after running to the
iteration cap; the dual method did so before the steps too (not this step's, and it has no
test here). The other five LPs of the seed are alike under all four. Not run: HiGHS on the
LP; a release build.

(c) Under the default the first seed whose re-solve ends `.infeasible` is 29 (then 48, 77,
82, 93, 97, 110, 111, 134, 142, 160, 170, 175, 178, 184, 188, 196, 199). The regular test
takes "other seeds": debug `0..<30` for `0..<13` (release `0..<150` as it was); nothing of
what it asserts is changed; its comment says why.

### Point 2: the clique records, and the finding of the cut loop

`CliqueCutTests.before`: **13 records read again** (the brief decided it for the two it
knew of; the other 11 are the same test, the same cause and the same kind of change, so I
read them with the two: say if they are to go back, the old value stands above each). In
each only the root bound after the rounds moved; status, nodes, iterations, point and
counts are the record's. Old → new (bits of `rootBoundAfter`):

| keys | old | new |
|---|---|---|
| `k5|default`, `k5|all3`, `k5|default-reduce` | 3ff000000101b2b9 | 3ff000000101b2ba |
| `packing1|default`, `|all3`, `|default-reduce` | 40410000001db500 | 40410000001db503 |
| `knapsack3|default`, `|default-reduce` | 4054c001aa2dcbb0 | 4054c001aa2dcbb4 |
| `knapsack3|all3` | 4054c000b37c4ad6 | 4054c000b37c4ada |
| `mixed7|default`, `|default-reduce` | 4075674261cf638b | 4075674261cf638c |
| `mixed7|all3` | 4075311fb4a76c84 | 4075311fb4a76c89 |
| `mixed7|mir` | 407548f263394bd1 | 407548f263394bd0 |

Two separate runs with the same bits: `bb-after-9.log` (13:22) and `9b-clique-run1.log`
(14:01). **Finding: `CutLoopConclusionFindingTests.aSearchWithCutsWhoseEngineConcludesAfterRefactoringIsTheSearchOfBeforeTheSteps`**
(new file, red on purpose): the old record of `k5|default` under
`Simplex(.dual, conclusion: .afterRefactoring)`; names `CutLoop.swift` line 124 (and
`BranchAndBound.swift` line 641, the same engine for a search whose engine has no basis).

### Point 3: `cutRoundsReportBoundImprovements`

The search has no named constant for "improved": it is the literal `1e-9` in
`SearchTree.boundEvent` (`SearchTree.swift`, line 686), so the test holds the literal once
(`reportedImprovement`, its comment names the function and the file). The test now reads
the rounds through `roundsTheSearchReports` (the search's rule: a round above the root's
bound and the rounds before it, and above the last one reported by more than 1e-9 of it,
floor 1); the old reading and why it went are in its comment. New green test beside it:
`aRoundTheSearchDoesNotReportMovesTheBoundInItsLastBitsOnly` (step ≤ 4e-14 of max(1,
|bound|), ten times the largest measured, 3.6e-15 on model 7 dual; at least two such rounds
move). It prints what it measures.

### Point 4: the mutant `<` for `<=`: no test, not a 5-minute thing here

It can be seen red without a source mutant (the solve error is seeded alike at every call,
so a second engine can be given the measured error as its tolerance, and the next number
below it), but `config` is a `let` of the engine: the tolerance cannot be set between a
root and its child, so a run with the measured error as tolerance may take another way
before its conclusion, and whether it does is only known after a build and a run of the
simplex target, which this pass had no time for. The draft is
`scratch9b/mutant-boundary-test.swift.txt` (never compiled, not in the kit).

### Point 5: release (`S/logs/SPX-04.9-release.log`, the session's run; build 1,146 s)

`theTwoConclusionsGiveTheSameAnswer` **passes in release**: 47 tests of `HotStartTests`
pass. Netlib: 13 instances, both methods, with the default options and without presolve and
scaling: 52 solves, all optimal under both conclusions, 0 status differences, 0 objective
differences, largest relative difference 5.2e-16. Factorizations after refactoring / on
kept factors: 168 / 159 (dual 86 / 77, primal 82 / 82); iterations 7,831 / 7,829 (dual
3,741 / 3,739, primal 4,090 / 4,090). The other families as in debug: random LPs 169 / 150,
roots 123 / 123, nodes 59 / 1, plunge 28 / 10, 0 differences. Per solve (factorizations,
iterations; old / new), where they differ:

| instance | method | factorizations | iterations |
|---|---|---|---|
| afiro (both option sets) | dual | 3 / 2 | 14, 21 (equal) |
| adlittle | dual | 3 / 2 | 82 / 81 |
| adlittle, no presolve, no scaling | dual | 3 / 3 | 113 / 105 |
| share2b | dual | 3 / 2 | 100 / 100 |
| share2b, no presolve, no scaling | dual | 3 / 3 | 164 / 168 |
| stocfor1 | dual | 3 / 2 | 90 / 90 |
| stocfor1, no presolve, no scaling | dual | 4 / 3 | 131 / 131 |
| scagr7 | dual | 4 / 3 | 151 / 151 |
| israel | dual | 4 / 3 | 129 / 131 |
| degen2 | dual | 8 / 7 | 591 / 560 |
| degen2, no presolve, no scaling | dual | 8 / 8 | 577 / 609 |

Every other solve (the 26 primal ones among them) has the same factorizations and
iterations under both. The whole table is in the log (lines "SPX-04.9 |").

### Runs before the kit

- The settled tests alone, from the bundle of the first build (`9b-targeted-build1.log`):
  the four pass, `aRoundTheSearchDoesNotReportMovesTheBoundInItsLastBitsOnly` passes and
  prints "rounds the search does not report: 4, moved: 2, largest step:
  3.580687799133092e-15", `aStartThatIsNotDualFeasibleInTheNewScalingIsRepaired` passes,
  the cut loop's finding is red with its one issue (`…b2ba` for `…b2b9`). The clique test
  passing is the third run with the same bits.
- The whole target (`bb-after-9b.log`, 14:19:10 to 14:27:03, 399 s of tests): 1,245 tests,
  232 names (`bb-names-after-9b.txt`) against the 231 of `bb-names-after-9.txt`.
  **Gone: exactly the four** (`aSearchWithoutCliqueCutsIsWhatItWas`,
  `cliqueCutsCloseTheGapOnK5`, `cutRoundsReportBoundImprovements`,
  `wideScaleResolvesSayWhatColdSolvesSay`). **New: the two findings**, each red with its
  one issue for its own reason (the wide one: "after refactoring -7.113652576525518 in 56
  iterations; on kept factors -6.867995126408941 in 50019"), **and three names that the
  load moves**, all in the first author's list: `theObservedEngineIsTheSearchOfSimplexItself(_:)`
  (determinism: two runs of one search with different events, `.dual`),
  `theSearchForAPointFindsThePointOfParityModels` ("parity, default: .undecided") and
  `theSearchWithGomoryAndMIREnds` ("feasible, stopped by the time limit after 1 nodes").
  Still red of the first author's load and finding list, unchanged: the finding's pin
  `everyEngineSolvesTheModelThatIsFeasibleInIntentAtALargeMagnitude`, the determinism test
  `twentyDeterministicRunsOverFourThreadCountsAreOneSearch(_:)`, and the time-limit names
  the names file holds. The three were not run again alone.
- Lint (`lint-after-9b.log`): 13 lines, the same 13 as after step 9 apart from line numbers.
- The simplex target was not run: no file of it was touched.

### Kit

`S/kits/SPX-04.9b` (14:27, 20 files): the 18 of kit `SPX-04.9` and the two new finding
files. Its six source files are byte for byte those of kit `SPX-04.9` (`cmp`, each). Test
files that differ from kit `SPX-04.9`: `BranchAndBoundTests+Cuts.swift`,
`CliqueCutTests.swift`, `CutTests+Loop.swift`. The tree is green apart from finding suites,
the finding's older pins and the names the load moves. Nothing of mine is left running.

### Costs and what was not checked

- `wideScaleResolvesSayWhatColdSolvesSay` is slower with 30 seeds: 196 s alone in a debug
  build at this load, 371 s inside the whole run (422 s and 500 s with 13 seeds in the two
  runs before, 34 s under the old default on a quieter machine). Seed 29 alone beside the
  13 would do; that needs the seeds as an array, which I did not build.
- The wide finding's test takes 281 s inside the whole run (two runs to the iteration cap
  in a debug build).
- The 13 clique records and the rounds test were read in debug only; no release run of the
  branch-and-bound target.
- Which answer on the LP of seed 12 HiGHS gives; whether the dual method's "optimal" at the
  iteration cap is known elsewhere in the findings (it is older than these steps).
- Seeds 13 to 199 were scanned with the kit's helper only (first solve after refactoring,
  steps by the default); cold solves there only where a re-solve was not optimal.
- The mutant's test (point 4). The simplex target. The other targets.
