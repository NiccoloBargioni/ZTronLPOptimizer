# Report: group AUT-01, steps 1 to 4 (author: Fable 5.2)

Scratch copy: `/private/tmp/claude-501/s/642156962994/scratchpad/aut01/pkg`. Logs:
`/private/tmp/claude-501/s/642156962994/scratchpad/aut01/logs`. Kits:
`/private/tmp/claude-501/s/642156962994/scratchpad/aut01/kits/AUT-01.k`.

## Open choices (first)

1. **Row AUT-01.3's test model is not provable by either member.** `2·Σ xᵢ = 41` over 40
   binaries: `Automatic()` as the portfolio, `CPSAT()` alone and branch and bound alone all
   end `.noSolution(stoppedBy: .timeLimit)` at 2 s (numbers in the section of step 3). Built:
   the row's test with the row's expectations on `2x − 2y = 1` over two integers in
   0...100,000, which CP-SAT proves in 0.07 s and branch and bound does not prove in 2 s.
   Other reading: keep the row's model and teach CP-SAT's loader that a row whose two
   rounded sides cross (Σ ≤ 20 and Σ ≥ 21) is infeasible; that file is not this group's. The
   row's model is kept as a red test:
   `AutomaticPortfolioFindingTests.cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`.
2. **The one-thread warning is both in `warnings` and an event.** The row says "with the
   warning"; a warning of this package is a `.warning` event and an entry of the analysis's
   `warnings`. Built: both (first in `warnings`; the event directly after the search's
   `.started`). Other reading: `warnings` only (the listener then never hears it; the
   wrapper of `progress` and 8 lines go away).
3. **The bound "two threads" is written as the portfolio's member count**
   (`context.resolvedThreads >= portfolio.strategies.count`), not as a literal: no numeric
   tuning literal outside `Constants.swift` (D14), and it is §9.4's reason. Other reading: a
   named constant `integerPortfolioThreads = 2` in `Sources/ZTronLPOptimizer/Constants.swift`.
4. **`choice(for:)` now loads the model as CP-SAT does, before the solve starts**: outside
   the time limit, before `.started`, not cancellable, and `CPSAT().solve` loads it again
   inside the portfolio; with one thread the load is paid only to decide that the warning
   is due. That is the row's letter (`choice(for:)` calls `CPSAT.accepts`, whatever the
   thread count). Measured cost: section "The loader's cost". Other reading: `Automatic`
   keeps the loaded model and hands it to CP-SAT, or counts the load in the limit; both
   need changes in `CPSAT`/`Portfolio` that the rows do not ask for. Not built.
5. **Row 3's test sets `context.threads` (2 and 8)** where the row says only "`Automatic()`
   ... within a 2 s limit": with the default context the test would depend on the
   machine's core count (on one core step 4 keeps branch and bound alone).

## Before step 1

- `swift test --filter ZTronLPOptimizerTests` (`logs/opt-before.log`): 55 tests in 16 suites,
  all passed; `logs/opt-names-before.txt` is empty (no name fails on purpose in this target).
  The first build took 180 s (the whole package, in debug).
- Lint before (`logs/lint-before.txt`): 9 lines, none in a file of this group.
- No `switch` over `Automatic.Choice` exists outside `Automatic.swift` (`Sources`, `Tests`,
  `Scripts/miplib/Sources`): the runner only builds `Automatic(cuts:)`.

## AUT-01.1 — `CPSAT.accepts`

- Clock: 2026-12-22 05:25:56Z (first file) to 05:26:32Z (kit): 36 s.
- Built: `public static func CPSAT.accepts(_ problem: CompiledLP) -> Bool` in
  `Sources/ZTronLPCPSAT/CPSAT.swift`: `true` when `CPModel(problem)` returns, `false` when it
  throws. Every `throw` of the loader is `SolverError.unsupported` (9 sites: a continuous
  column, an infinite bound, a bound of 2^53 or more, a row's coefficients without a scale, a
  coefficient too large, a row's activity outside Int64, the same three for the objective);
  the initializer is an untyped `throws`, so `accepts` answers `false` for any error (the safe
  reading: branch and bound then runs alone).
- A model the loader finds infeasible (an empty integer domain, a row the bounds cannot meet)
  is accepted: the loader does not throw for it, and `solve` answers `.infeasible`.
- Tests (suite `AutomaticPortfolioTests`), red against a stub that answers `false`
  (`logs/AUT-01.1-red.log`: 3 tests, 5 issues), green with the code (`-green.log`: 3 of 3):
  - `cpsatAcceptsItsModelClass` (the row's): red by the knapsack alone. **Its three refusals
    were green against the stub** (a stub that says `false` refuses everything): they are
    confirmations at red, and they are what a stub answering `true` would have failed.
  - `aModelTheLoaderFindsInfeasibleIsAccepted`: red (accepted, and `CPSAT().solve` answers
    `.infeasible`).
  - `acceptsSaysWhatSolveDoes`: on 8 models `accepts` is `false` exactly where `CPSAT().solve`
    throws `unsupported`; red on the 3 accepted ones, green at red on the 5 refused ones.
- Kit: `Sources/ZTronLPCPSAT/CPSAT.swift`, `Tests/ZTronLPOptimizerTests/AutomaticPortfolioTests.swift`.

## AUT-01.2 — `Automatic.Choice.integerPortfolio` and `choice(for:)`

- Clock: 05:27:14Z to 05:27:53Z (kit): 39 s.
- Built (`Sources/ZTronLPOptimizer/Automatic.swift`): the case `.integerPortfolio`;
  `choice(for:)` returns it when `problem.integerMask()` is all true and
  `CPSAT.accepts(problem)`, `.branchAndBound` for any other model with integer columns; the
  target now imports `ZTronLPCPSAT`. The type's comment, the two cases' comments and the
  comment of `choice(for:)` say so. The choice does not look at the thread count.
- In this kit `solve` runs `.integerPortfolio` exactly as `.branchAndBound` (one `case` for
  both): the step changes what `choice(for:)` answers and nothing a solve does.
- Tests, red against a stub (the case added, `choice(for:)` as before;
  `logs/AUT-01.2-red.log`: 5 issues in 2 tests), green with the code (6 of 6):
  - `integerModelsChooseThePortfolio` (the row's): red on the knapsack; its second
    expectation (one continuous column gives `.branchAndBound`) is green at red.
  - `everyAcceptedIntegerModelChoosesThePortfolio`: red, 4 issues (a 40-column knapsack, a
    model with an empty integer domain, two random pure-integer models, one with bounds 0...7).
  - `everyOtherModelKeepsItsChoice`: **green before the code, a confirmation on purpose** (the
    brief's point 1): 12 expectations, each the choice as it was before the group: 4 models
    with an integer and a continuous column, 3 pure-integer models CP-SAT refuses (an infinite
    bound, a coefficient 0.1234567, random fractional data), 5 LPs.
  - `AutomaticTests.choiceFollowsTheShapeOfTheProblem` (existing, not edited) is unchanged and
    green: its integer shells have one integer column among continuous ones.
- After the kit: `swift build --build-tests` exit 0 (`logs/build-tests-after-01.2.log`). No
  `switch` over `Automatic.Choice` exists outside `Automatic.swift`; the runner
  (`Scripts/miplib/Sources/Runner/main.swift`) only builds `Automatic(cuts:)` and needs no
  change. The runner was read, not built (its build directory is outside what I may write).
- Kit: `CPSAT.swift`, `Automatic.swift`, `AutomaticPortfolioTests.swift`.

## AUT-01.3 — `solve` for `.integerPortfolio` with at least two threads

- Clock: 05:29:06Z to 05:32:17Z (kit): 3 min 11 s, of which one probe run (14 s) and a
  second red and green pair for the changed test.
- **The row's letter does not hold: neither CP-SAT nor branch and bound proves
  `2·Σ xᵢ = 41` over 40 binaries infeasible within 2 s.** Measured (debug build, this
  machine, 8 cores): `Automatic()` as the portfolio, 2 and 8 threads:
  `.noSolution(stoppedBy: .timeLimit)` (`logs/AUT-01.3-green.log`, the first run with the
  code); `CPSAT()` alone, 1 thread: the same after 11,284 conflicts; 8 threads: the same after
  32,548 conflicts; branch and bound alone: the same after 4,874 nodes
  (`authors/scratch/probe-01.3.log`). Cause, by reading `CPModel.init`: the loader divides the
  row by its common divisor 2 and rounds each side inward, to `Σ xᵢ ≤ 20` and `Σ xᵢ ≥ 21`,
  stores the two as separate constraints and never compares them; neither is infeasible
  alone over the bounds, so the proof is left to the search, which is a pigeonhole count.
  - **What I built (open choice 1):** the row's test with the row's expectations
    (`.infeasible` within a 2 s limit, `engine` names the portfolio) on a model of the same
    kind that CP-SAT does prove: `2x − 2y = 1` over two integers in 0...100,000 (an even
    number equal to an odd one). Measured alone, 1 thread, 2 s: CP-SAT `.infeasible` in
    0.07 s (1 conflict: propagation empties the domains); branch and bound
    `.noSolution(.timeLimit)` after 18,229 nodes. With a width of 1,000 branch and bound
    proves it too (2,000 nodes, 0.24 s); with 1,000,000 CP-SAT takes 0.67 s in debug.
  - **The other reading:** keep the row's model and repair CP-SAT's loader (a row whose two
    rounded sides cross is infeasible at load: one comparison), which is not this group's
    file. The finding is kept red:
    `AutomaticPortfolioFindingTests.cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`
    (`logs/AUT-01-finding-cpsat-red.log`). No repair made.
- Built (`Automatic.swift`): `package var branchAndBound` (the `BranchAndBound(engine:
  Simplex(.primal), cuts: cuts)` the old case built, now built in one place and used by both
  cases) and `package var integerPortfolio` (`Portfolio([branchAndBound, CPSAT()])`). `solve`
  for `.integerPortfolio`: with `context.resolvedThreads >= portfolio.strategies.count` (two)
  the portfolio runs and its `PortfolioAnalysis` is returned as `AnySolutionAnalysis` with
  `portfolio.engineName` (`Portfolio(BranchAndBound<Simplex(.primal)>, CPSAT)`), as the other
  cases erase theirs; with fewer threads branch and bound runs alone as before (the warning is
  step 4). The context is the one every case gets (`attachingMetal()`); `Portfolio.swift` is
  untouched. The comments of the type, of the case and of `cuts` say what runs.
  - The bound is written as the member count, not as a literal 2 (rule D14: no tuning
    literal outside `Constants.swift`; and it is the reason §9.4 gives: a thread for each
    member).
- Tests, red against the stub (`integerPortfolio` empty, `solve` as in step 2):
  `logs/AUT-01.3-red.log` (the row's model: 18 issues in 3 tests) and, after the model of the
  row's test was changed, `logs/AUT-01.3-red2.log` (10 issues in 2 tests; the stub there is
  the code with its guard forced to branch and bound alone). Green: `logs/AUT-01.3-green2.log`
  (9 of 9).
  - `automaticProvesWhatCPSATProves` (the row's name, the model changed as said): red in
    full at both thread counts (status, engine, the unwrap); green at 2 and 8 threads.
  - `thePortfolioHoldsTheBranchAndBoundOfTheOldChoiceAndCPSAT`: red (8 issues against the
    empty stub); the first member equals `BranchAndBound(engine: Simplex(.primal), cuts:)` in
    every public setting, for `cuts` `.none` and `.default`; the second equals `CPSAT()`.
  - `thePortfolioAnswersSmallModelsAsBranchAndBoundDoes`: red by the engine name only; **the
    status and objective expectations were green at red** (they compare with branch and
    bound, which is what the stub ran): confirmations that the portfolio gives the same
    status and objective on 4 small models at 2 threads.
- What the old path had and the portfolio does not keep, for an accepted pure-integer model
  with two threads or more (by reading `Portfolio.swift`, `CPSAT.swift`; nothing repaired):
  1. `unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self)` is now `nil`; the analysis is
     a `PortfolioAnalysis`, and the search's analysis is `base.unwrap(...)` only when branch
     and bound won. With CP-SAT as the winner there is no root analysis, no node count, no
     gap, no cut summary.
  2. `finalBasis` is `nil` when CP-SAT wins (it was the root's basis).
  3. Branch and bound gets half the threads and half the memory budget (`Portfolio` splits
     both evenly); with 2 threads it has 1.
  4. Which member concludes first is a race: where a model has several optimal points the
     point reported can differ from run to run, and so can `engine`'s winner, the counts and
     the events. `Automatic` has no `deterministic` setting (before or after), so there is
     no deterministic run to compare; with one thread the run is the old one (step 4).
  5. `.optimal` from CP-SAT is within the relative gap 1e-4 only (no absolute gap, exact
     arithmetic); from branch and bound within `Gap(relative: 1e-4, absolute: 1e-6)`.
  6. Events: one `.started` with the portfolio's name instead of the search's; the members'
     events pass through the portfolio's relay, interleaved; `.newIncumbent` now comes from
     both members (sources `cpsat[w]` and the search's), so incumbent objectives seen by a
     listener are no longer monotone as a sequence of one search.
  7. A warm start is given to both: `.primalPoint` steers CP-SAT too; the other kinds only
     the search. The time limit is each member's (they run at the same time). Cancellation
     reaches both.
  8. An error: when branch and bound throws and CP-SAT answers, the answer is CP-SAT's (the
     old path threw).

## AUT-01.4 — one thread keeps branch and bound, with the warning

- Clock: 05:34:08Z to 05:34:43Z (kit): 35 s.
- Built (`Automatic.swift`): in the case `.integerPortfolio`, with
  `context.resolvedThreads` below the member count (two), `branchAndBound.solve` is called
  as the case `.branchAndBound` calls it (the same strategy value, the same context), and
  the warning "one thread: the integer portfolio was not used" (`Automatic.oneThreadWarning`,
  internal) is added in two places:
  - **in the analysis**: the search's `BranchAndBoundAnalysis` is rebuilt through its public
    initializer with the warning first in `base.warnings`, everything else copied. The
    erased analysis still unwraps to `BranchAndBoundAnalysis<SimplexAnalysis>`.
  - **as an event** (open choice 2): the context's `progress` is wrapped so that the listener
    gets `.warning(text)` directly after the search's `.started`, in the same call. Without a
    listener the context is passed untouched.
- Tests, red against step 3's code (no stub was needed: `logs/AUT-01.4-red.log`, 13 issues in
  2 tests), green with the code (`-green.log`, 12 of 12):
  - `oneThreadKeepsBranchAndBound` (the row's): red by the warning alone; **`.optimal` and
    the engine prefix were green at red**, because step 3 already kept branch and bound
    alone below two threads (row 3 says "with at least two threads"; I did not let a kit
    run the portfolio on one thread).
  - `oneThreadGivesTheAnswerOfBranchAndBoundAlone`: 4 small models, `threads = 1`: status and
    objective equal to `BranchAndBound(engine: Simplex(.primal))` and to the same with
    `deterministic: true`; the analysis unwraps to the search's; `warnings` are the new one
    followed by the search's own; the events start with the search's `.started`, hold the
    warning once, second, and end with one `.finished`. Red by the warning expectations (3
    per model); the status, objective and unwrap expectations were green at red.
  - `nothingElseWarnsOrChanges`: **green before the code, a confirmation**: an LP, a model
    with a continuous column and two integer models CP-SAT refuses, at 1 and at 2 threads:
    the engine as before, no such warning in `warnings` or in the events, and status,
    objective and warnings equal to the strategy the choice names run directly; the
    portfolio at 2 threads does not warn.
- `Automatic` has no `deterministic` parameter, so "deterministic: true" of the brief's point
  1 cannot be passed to it; the comparison above is with the deterministic search as a
  second reference.
- Kit: `CPSAT.swift`, `Automatic.swift`, `AutomaticPortfolioTests.swift`,
  `AutomaticPortfolioFindingTests.swift` (the finding of step 3, written after kit 3).
- After the kit: `swift build --build-tests` exit 0, no warning
  (`logs/build-tests-after-01.4.log`); lint: the 9 lines of before, nothing new
  (`logs/lint-before.txt`, `logs/lint-after.txt`).

## After step 4: the whole target, and the other targets

- `swift test --filter ZTronLPOptimizerTests` (`logs/opt-after-01.4.log`): 68 tests in 18
  suites (55 before, 12 new in `AutomaticPortfolioTests`, 1 in
  `AutomaticPortfolioFindingTests`), 3 issues. Failing names
  (`logs/opt-names-after-01.4.txt`) against before (none):
  - `cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`: the finding, red on purpose.
  - `runsTheChosenEngineAndErasesItsAnalysis` (`AutomaticTests`, `FacadeTests.swift`): step
    5's, see the list below.
- The new suite alone, 8 more runs after the kit: 12 of 12 each time
  (`logs/AUT-01.4-repeat8.log`).
- Liveness (`logs/after-01.4-liveness.log`), the three tests that run `Automatic()`:
  `cancelThenSolveAgainWithTheSameStrategyValue`, `everyExitPathOfEveryEngine`,
  `aModelThatDoesNotCompileFinishesOnceWithEveryStrategy`: 3 of 3 passed (15 s).
- Integration (`logs/after-01.4-integration.log`), the suites whose files name `Automatic`
  (`NetlibCorpusTests`, `CutsDefaultTests`, `IllConditionedTests`,
  `IllConditionedGenericObjectiveTests`, `RunnerBoundTighteningToleranceTests`,
  `RunnerCutsTests`, `RunnerCutsFindingTests`): 21 tests, 10 s. Failing names:
  `anUnsetVariableLeavesTheInitializersDefault` and `strategiesWithoutCutsCarryNoCutsField`,
  both in `RunnerCutsFindingTests` (a finding suite). Neither can come from this group: the
  first reads the text of the runner's `main.swift`, the second the records of the runner
  binary `Scripts/miplib/.build/release/Runner`, built on 20 December and not rebuilt. **I
  have no before-run of these two in this copy**; that they were red before is by reading.

## The list for step 5

Existing tests whose expectation the steps change (not edited):

1. `AutomaticTests.runsTheChosenEngineAndErasesItsAnalysis`
   (`Tests/ZTronLPOptimizerTests/FacadeTests.swift`, lines 178 to 182), on
   `InstanceGenerator.randomMILP(rows: 5, columns: 15, seed: 3)` (15 binaries, whole data)
   with the default context (8 threads here):
   - line 180 expected `second.engine == "BranchAndBound<Simplex(.primal)>"`; gets
     `"Portfolio(BranchAndBound<Simplex(.primal)>, CPSAT)"` (`.optimal` still holds);
   - line 181 expected `second.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self) != nil`;
     gets `nil`: the analysis is a `PortfolioAnalysis` (the search's is its `base` only when
     the search won);
   - line 182 `second.dual == nil` still holds.
   On a machine with one core the old expectations would hold again (plus the warning), so
   the updated test should set `context.threads`.

Existing tests that still pass and now run another path (their expectations hold; step 5
may want to say so in their comments):

2. `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds` and
   `.ordinaryIntegerBoundsAreUnaffected` (`wrongAnswers`): one integer column in
   [low, low + 100], no row: now `.integerPortfolio`; the "Automatic" answer may be CP-SAT's.
3. `L2ReuseAfterStoppingTests.cancelThenSolveAgainWithTheSameStrategyValue` and
   `L10EventOrderTests.everyExitPathOfEveryEngine` ("Automatic MIP",
   `cancelled(Conditioned(Automatic()), mip, …)`) in `Tests/ZTronLPLivenessTests`:
   `LivenessProblems.smallMIP()` is 30 binaries with whole data: now the portfolio. Passed.
4. The runner tests (`RunnerCutsTests.onIsRecordedForBranchAndBound`,
   `RunnerCutsFindingTests.theRootBoundsAreRecorded`,
   `RunnerBoundTighteningToleranceTests.aStrategyThatDoesNotTakeTheReadingDoesNotClaimIt`)
   run `Automatic()` through the runner at 1 thread: once the runner is rebuilt, a
   pure-integer model CP-SAT accepts is still run by branch and bound alone there and gets
   one warning more. Not rebuilt here, so not seen; whether their model files are such
   models I did not read (`afiro`, the default, is an LP).

Unchanged, checked by reading the model: `ReadmeExampleTests.theIntegerPlanIsSolvedToOptimality`
(its comment "`Automatic` picks branch and bound" stays true: the plan's integer columns
have no upper bound, CP-SAT refuses the model); `WorkedExampleTests.theStrategiesOfSection11Compose`
and `LargeIntegerBoundsTests.aStartTimeIsNotMovedBeforeItsBound` (continuous columns);
`AutomaticTests.choiceFollowsTheShapeOfTheProblem` (one integer column among continuous
ones); the LP uses (`CrossedBoundsAcrossEnginesTests`, `BoundContractTests`,
`NetlibCorpusTests`, `IllConditioned…`).

## Sentences elsewhere that say what `Automatic` runs (group X-03's files, not edited)

- `README.md:47`: "`Automatic` chooses one, `Portfolio` races several": for an accepted
  pure-integer model `Automatic` now races two.
- `README.md:327` (the table row of `Automatic`): "integer columns → `BranchAndBound`"; the
  list of `Automatic.Choice` cases lacks `.integerPortfolio`; "O(n) to choose" is now one
  CP-SAT load for a model whose columns are all integer.
- `HANDBOOK.md:84`: "`BranchAndBound` when integer columns exist".
- In `Sources`: no other sentence (`Portfolio`'s and `CPSAT`'s comments do not speak of
  `Automatic`; `Analysis.swift:107` is neutral).
- For the sweep: `Scripts/miplib/sweep.py` and `run-panel.py` run the runner with 2 threads
  by default, so `Automatic()` there is the portfolio with one thread a member; the runner
  tests use 1 thread, where it is branch and bound alone with the warning.

## The loader's cost (brief, point 2)

Measured with a probe test (removed afterwards; `authors/scratch/probe-loader-debug.log`),
**debug build**, models extracted from `.corpora/miplib2017/collection.zip` into
`authors/scratch/` (removed after the run: 213 MB), chosen as the largest pure-integer models by nonzeros among the 893
instances the first sweep read:

| Model | rows × columns, nonzeros | `MPSFormat.read` | `CPSAT.accepts`, 3 runs | answer |
|---|---|---|---|---|
| `k1mushroom` | 16,419 × 8,211, 1,697,946 | 6.9 s | 2.45, 2.48, 2.44 s | accepted |
| `neos-4754521-awarau` | 255,386 × 41,680, 1,237,481 | 5.4 s | 2.77, 2.77, 2.77 s | accepted |
| `8div-n59k11` (the largest) | 4,114 × 12,287, 2,126,864 | 9.8 s | 0.0009, 0.0008, 0.0007 s | refused (integer column `s27` unbounded) |

`Automatic.choice(for:)` took 2.43 s and 2.88 s on the first two: the load is all of it. So
in a debug build a solve of such a model pays about 2.5 s before it starts and the same
again inside CP-SAT. A release build was not measured; a bound from the first sweep's own
records (release): `CPSAT(lpPropagator: false)` solved `neos-4754521-awarau` in 0.16 s in
all, so one load there is below 0.16 s. No repair.

## Findings

1. **CP-SAT does not prove `2·Σ xᵢ = 41` over 40 binaries** (the row's model; open choice
   1). Red test `AutomaticPortfolioFindingTests.cpsatProvesAnEvenSumEqualToAnOddNumberInfeasible`,
   output `logs/AUT-01-finding-cpsat-red.log` (`.noSolution(stoppedBy: .timeLimit)` after
   32,548 conflicts, 8 workers, 2 s). Where: `CPModel.init`, the two `addLessEqual` calls of
   a row: the rounded sides are never compared. No repair.
2. **The load of `choice(for:)` is outside the solve's time limit and events** (open choice
   4): by reading (`Self.choice(for:)` runs before any `Deadline` or `.started`) and by the
   measurement above. No test written: it needs a model of that size in the test target and
   a wall-clock bound; say if you want one.
3. No deterministic run stopped being identical: `Automatic` has no `deterministic`
   setting, and with one thread the run is the old call. What differs from run to run on
   the portfolio path is listed in step 3's section (the race).

## What I did not check

- Nothing in a release build (the suite, the 2 s test, the loader's cost).
- The runner (`Scripts/miplib/Sources/Runner/main.swift`) was read, not built: it needs no
  change to compile (no `switch` over `Automatic.Choice`), and its tests ran the old binary.
- No before-run of the Liveness and Integration tests in this copy; the two red runner
  finding tests are judged unchanged by reading.
- The MIPLIB corpus tests and every other suite of `ZTronLPIntegrationTests`,
  `ZTronLPLivenessTests`, and all other targets beyond the filters named above.
- The portfolio path on a large model (threads halved for branch and bound, memory halved,
  the events under a slow listener, cancellation latency with the second load): by reading
  `Portfolio.swift` only.
- `thePortfolioAnswersSmallModelsAsBranchAndBoundDoes` and
  `oneThreadGivesTheAnswerOfBranchAndBoundAlone` compare objectives with `==`; they held in
  9 runs of 9, but I did not read whether branch and bound snaps its incumbent to whole
  values, so an objective one unit in the last place apart is not ruled out.
- The M0 milestone (what `Automatic()` now proves on the sweep): not run.
- No review, no mutation run (as the brief says).
