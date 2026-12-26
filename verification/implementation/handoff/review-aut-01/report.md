# Review of group AUT-01 (`Automatic` as a portfolio on integer models), the whole group

Reviewer: Opus 5.5 · high. Tree: `REVIEW/tree` (frozen after step 5), debug build.
`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/aut01/review`.
Tests: `REVIEW/tree/Tests/ZTronLPOptimizerTests/ReviewAUT01Tests.swift`, suites
`ReviewAUT01FindingTests` (5 tests, all red) and `ReviewAUT01ConfirmationTests` (6 tests, all
green); run: `REVIEW/review.log` (11 tests, 8 issues, all in the finding suite; 21 s wall with the
build, the slowest test 11 s). Probes and their logs: `REVIEW/scratch/` (`probes.swift.txt` is
the probe code, removed from the tree; `probe-*.log`, `repeat20.log`, `mutant-*.log`,
`target-run2.log`).

Sources: only `Sources/ZTronLPOptimizer/Automatic.swift` was edited, for two mutants; it and
`CPSAT.swift`, `Portfolio.swift` were compared with `cmp` against the copies in `scratch/orig`
after the last run: identical byte for byte. No background job is left.

## Findings (most serious first)

### 1. Critical — `Automatic` now answers `.infeasible` (or a worse `.optimal`) on models that are feasible within the package's tolerance, which the old default solved

- **Where:** `Sources/ZTronLPOptimizer/Automatic.swift:121-124` sends the model to the portfolio;
  the cause is CP-SAT's exact reading, `Sources/ZTronLPCPSAT/CPModel.swift:183-192`
  (`scaledFloor`: a fractional side rounds inward unless it is within `boundSnap` = 1e-9,
  absolute, of the next integer) and `:395-400` (both sides of a row rounded so).
- **What happens:** `x + y = 5 − 4e-9`, x, y integer in 0...5, max x + 2y. The point (0, 5) misses
  the row by 4e-9. The oracle `IntegerEnumeration` (allowance 1e-9·5) and `BranchAndBound` (the old
  default; primal tolerance 1e-7) answer `.optimal` 10. CP-SAT rounds to x + y ≤ 4 and x + y ≥ 5
  and proves `.infeasible` at load. `Automatic()` (repeated test, 20 runs of 10 solves each,
  `scratch/repeat20.log`): 2 threads `.infeasible` in 84 of 100 equality solves, 8 threads 93 of
  100. The same row as `≤`: CP-SAT `.optimal` 8; `Automatic()` 8 threads gave 8 in 92 of 100. In a
  serial probe (`scratch/probe-hand.log`): 20 of 20 `.infeasible` at 2 and at 8 threads; at one
  thread `.optimal` 10 (branch and bound alone). The answer for one model changes from run to run
  between `.infeasible` and `.optimal` (side 5 − 2e-9 at 8 threads: 17 `.infeasible`, 3
  `.optimal`). On 200 random rows whose side is 1e-10 to 9e-10 (relative) off a whole activity
  (`scratch/probe-near.log`): CP-SAT `.infeasible` on 24 models that branch and bound solved and
  the oracle finds feasible, and on 49 more on which branch and bound ended `.numericalFailure`
  (see "outside the group"); `Automatic` followed CP-SAT on most of them.
- **Why critical:** by the package's own definition of a point it admits (the tolerances of
  every other engine, the oracle the brief names) these are feasible models; `Automatic` says
  infeasible, and before the group it answered `.optimal` deterministically. In exact arithmetic
  CP-SAT is right; the package's contract is not exact arithmetic.
- **How I know:** ran it (probes above; the test).
- **Smallest repair:** in `Automatic.choice(for:)`, keep `.branchAndBound` for a model with a row
  side or column bound that CP-SAT would round inward although it lies within the primal
  tolerance (relative, as the oracle's 1e-9·max(1, |side|) or the engines' 1e-7) of a whole value
  at the row's scale; one pass over the sides, beside `CPSAT.accepts`. The other way is a relative
  snap in `CPModel.scaledFloor` (CP-SAT's file and contract).
- **Test:** `ReviewAUT01FindingTests.automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid`
  (red in 20 of 20 runs; it also asserts CP-SAT alone, deterministic, so it is red every run).

### 2. High — the exact optimum the old default gave is lost on large objective values (the step-5 finding, pinned)

- **Where:** CP-SAT's stop, `Sources/ZTronLPCPSAT/Portfolio.swift:110-120` (`IncumbentStore.checkGap`:
  stop when incumbent − bound ≤ 1e-4·|incumbent|, no floor, no absolute part), reached through
  `Automatic.swift:151-156`; the portfolio takes the first conclusive answer by arrival
  (`Sources/ZTronLPOptimizer/Portfolio.swift:148-156`).
- **What happens:** max x over one integer column in [1e10, 1e10 + 100]: CP-SAT stops at its second
  incumbent 1e10 + 1, 99 below, `.optimal` with `bound` = 1e10 + 100 (honest); branch and bound
  answers the bound. Which member: CP-SAT (the portfolio's `winner`). Magnitude
  (`scratch/probe1.log`, 20 runs per cell): maximizing with no row, CP-SAT alone off from 1e5
  (by 7, allowance 10) and by 99 from 1e6 on; `Automatic` 2 threads off by 99 in 20 of 20 runs
  at every magnitude from 1e6 to 1e12, 8 threads 19 or 20 of 20; minimizing: exact everywhere
  (the first incumbent is the bound); with a row (x + y ≤ 2·low + 150): 2 threads exact (CP-SAT
  on one worker is exact here), 8 threads off by 50 in 19-20 of 20 from 1e6. In the test harness
  (`scratch/repeat20.log`): 2 threads 182 of 200 solves at 1e10 + 1, 8 threads 38 of 200.
- **Before the group:** `CPSAT()` alone gave it (deterministic: 1e10 + 1), and so did
  `Portfolio([BranchAndBound(…), CPSAT()])` alone (2 threads 20 of 20, 8 threads 17-20 of 20).
  The defect is older; the group brought it into the default.
- **The contract allows it:** `.optimal` is "proven (within the gap, for MILP)"
  (`Sources/ZTronLPCore/Solve/Status.swift:5`), `Tolerances.mipRelativeGap` 1e-4, README risk 10
  ("CP-SAT's gap cannot be changed … use `BranchAndBound`"); 99 ≤ 1e-4·1e10. `SolveContext` has
  no gap option and `Automatic` no gap parameter, so a caller of the default cannot follow README
  risk 10's advice; `FacadeTests.swift` has no gap test (`BoundContractTests` pins branch and
  bound's). Graded high, not critical: the answer is within the documented gap, but the exact
  optimum the old default gave is lost, `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds`
  is red, and so row AUT-01.5's "`swift test --filter ZTronLPOptimizerTests` passes" is not met
  (`scratch/target-run2.log`: 80 tests; red: that test, the author's finding, and this file's 5).
- **Smallest repair:** the CP-SAT member of `Automatic`'s portfolio closes the gap exactly (an
  internal CP-SAT setting, relative gap 0: its steps are exact; cost: linear search one step per
  incumbent, 99 steps here, possibly many more on wide objectives), or measures the gap against
  the objective's range over the box instead of |incumbent|. Either way README risk 10 and the
  `Automatic` comment ("Which of the two concludes first can differ … the optimal point reported
  where a model has several", `Automatic.swift:24-26`) should say that the objective and, with
  finding 1, the status can differ too.
- **Test:** `ReviewAUT01FindingTests.automaticGivesTheOptimumOfALargeIntegerBoxAsBranchAndBoundDid`
  (red in 20 of 20 runs: its CP-SAT-alone expectation always, its `Automatic` part at 2 threads in
  20 of 20 runs, at 8 threads in 13 of 20).

### 3. Medium — the choice's load is outside the time limit, before `.started`, not cancellable, and paid at one thread too (rule L1)

- **Where:** `Automatic.swift:121-124` (`choice(for:)` → `CPSAT.accepts` → `CPModel.init`, no gate),
  called at the top of `solve` before any deadline.
- **What happens** (debug): 600,000 nonzeros, limit 0.1 s, one thread: `Automatic` 4.01 s against
  2.03 s for branch and bound alone; first event after 2.14 s; cancelled 0.05 s in: returned after
  3.57 s. Earlier probe (`scratch/probe-load.log`): choice 1.41 s; one thread 3.66 s vs 2.45 s; two
  threads 4.17 s (CP-SAT loads again inside); cancellation 3.80 s vs 2.46 s. At one thread the
  load buys only the decision to warn. Release not measured (the author's bound from the sweep:
  one load below 0.16 s on 1.2 M nonzeros).
- **Memory, two loads at once:** no, by reading: `accepts` drops its `CPModel` before `solve`
  starts (`CPSAT.swift:159-165`), so at most one CP-SAT model is alive; peak RSS not measured.
- **Smallest repair:** in `Automatic.solve`, decide the thread count first (below two threads,
  skip `accepts` and run branch and bound with the warning when every column is integer), take
  the deadline before the choice and hand the rest of the limit on, and check cancellation after
  the load. (Branch and bound alone overrunning 0.1 s by 2 s on this model is older and not this
  finding; the test only asks that `Automatic` add no more than the latency bound.)
- **Test:** `ReviewAUT01FindingTests.theLoadOfTheChoiceIsInsideTheLimitAndCancellable` (red in
  every run, by about 1.2 s over the 0.8 s debug bound).

### 4. Medium — the MIPLIB runner loses `Automatic`'s counters and cannot say which member answered

- **Where:** `Scripts/miplib/Sources/Runner/main.swift:117-127` (`addCounters` unwraps only
  `BranchAndBoundAnalysis`, `SimplexAnalysis`, `InteriorPointAnalysis`; comment: "the wrapper says
  which engine ran (`engine`)").
- **What happens** (by reading): the sweep runs with 2 threads (`sweep.py`, `run-panel.py`), so an
  accepted pure-integer model is the portfolio; the analysis is a `PortfolioAnalysis`, `engine` is
  the portfolio's name, and the record of `Automatic()` loses `nodes`, `lpIterations`,
  `rootBoundBefore/After`, `incumbentsBySource` even when branch and bound won, and nothing
  records `PortfolioAnalysis.winner`. The sweep is what decides the open findings. The runner tests
  run at one thread and are not affected.
- **Repair:** in `addCounters`, unwrap `PortfolioAnalysis`, record `winner`, and read the counters
  from its `base`.
- **Test:** `ReviewAUT01FindingTests.theRunnerRecordsWhatThePortfolioRan` (reads the source).

### 5. Low — the design's sentence on how the portfolio picks is false

- **Where:** `SPECIFICATION-v0.2.md:3192-3193` (§9.4): "`Portfolio` … picks its answer without
  regard to which finished first". `Portfolio` returns the first conclusive result by arrival
  (`Portfolio.swift:148-155` and its type comment); only among inconclusive results is the order
  ignored. That race is what makes findings 1 and 2 depend on the run. `Automatic`'s own comment
  ("the first to conclude gives the answer") is right.
- **Repair:** "takes the first conclusive answer to arrive; the order matters only there".
- **Test:** `ReviewAUT01FindingTests.theDesignSaysThatThePortfolioTakesTheFirstConclusion`.

## Judge-first points

1. **Wrong answers.** On ordinary integer data none: 4,150 seeded models (sizes 2-5 columns, 1-3
   rows; integer, large, quarter, two-decimal, even, big-M-with-a-half coefficients; ties; large
   costs; constant 1e9; equality rows; 1,231 infeasible), each by branch and bound, `CPSAT()` at 4
   threads, `Automatic()` at 2 and at 8 threads, against `IntegerEnumeration`: no `.optimal`
   outside the gap, no `.infeasible` on a feasible model, no point not admitted, no limit where
   branch and bound alone was `.optimal` (`scratch/probe-oracle2.log`). Within-gap answers: 86,
   all with the constant 1e9 (finding 2's kind; one of them branch and bound's). CP-SAT's rounding
   **can** make it claim `.infeasible` or a worse `.optimal` wrongly by the package's tolerance:
   finding 1. A limit only one member meets: `2x − 2y = 1` (CP-SAT only): `Automatic` answers
   `.infeasible`, CP-SAT the winner (confirmation 6); the reverse (branch and bound only) was not
   constructed.
2. **What must not change:** by the diff, the LP cases are untouched and `.branchAndBound` runs the
   same strategy value (now the `branchAndBound` property). By runs: mixed, refused and LP models
   at 1, 2, 8 threads give the old engine name, analysis type, status and objective and no warning
   (confirmation 2); at one thread an accepted model gives the old search field by field (nodes,
   LP iterations, incumbents, cut summary, gap, point) plus the warning (confirmation 3). What does
   change at one thread: the CP-SAT load before the solve (finding 3).
3. **Limits and the loader:** finding 3. Cancellation during the load is not seen; two loads are
   never alive at once (by reading).
4. **What the portfolio path loses:** the runner relied on the unwrap (finding 4). The liveness
   tests that run `Automatic()` on `smallMIP` compare the objective to 1e-6 and passed for the
   author; their objective is small enough for an exact CP-SAT proof (not re-run here).
   `Conditioned` reads a basis only "when the wrapped analysis has a basis": still true. The
   `Automatic` comment on what is kept (the winner's analysis as `base`, `finalBasis` nil when
   CP-SAT wins) is right (confirmation 4 reaches the search's analysis and basis through `base`);
   its sentence on run-to-run differences understates (finding 2's repair). No caller relied on
   run-to-run identity (`Automatic` has no `deterministic`).
5. **Open choices.** (1) Sound. The replacing model is a fair test: within the row's 2 s branch
   and bound alone does not prove it, CP-SAT does, `Automatic` does with CP-SAT the winner. The
   row's model fails for the author's reason and one more: the LP propagator relaxes the row as
   given (`LPRelaxation.swift:116-117`), where `2·Σx = 41` has the point x = 41/80; the two rounded
   rows written out separately are proved infeasible at once (confirmation 6). The other reading
   (compare the rounded sides at load) is cheap, but it extends finding 1's exact reading: sound
   only once the rounding agrees with the package's tolerance. (2) Sound: a warning of this package
   is both; the event passes `nested()` when `Automatic` is itself a portfolio member. Other
   reading: the listener never hears it. (3) Sound: equal to 2 today; a third member would raise
   the bound silently, which the comment covers ("a thread for each member"). (4) Not sound as
   built: finding 3. (5) Sound: without it row 3's test depends on the core count.
6. **Events:** with the portfolio at 2 and 8 threads a listener sees one `.started` first (the
   portfolio's name), one `.finished` last with the analysis's status, and no incumbent better
   than the optimum (confirmation 5). One thread: the group's
   `oneThreadGivesTheAnswerOfBranchAndBoundAlone` pins `.started`, the warning second, one
   `.finished`.

## Checked and found sound (confirmation suite, all green)

| Test | What it pins |
|---|---|
| `theDefaultAgreesWithTheOracleOnOrdinaryIntegerData` | 560 seeded models (7 kinds), `Automatic` at 2 and 8 threads within the gap of the oracle, admitted points, no `.infeasible` on a feasible model, no limit where branch and bound alone was optimal |
| `whatMustNotChangeDoesNot` | 18 mixed, refused and LP models at 1, 2, 8 threads: old engine, type, status, objective, no warning |
| `oneThreadIsTheOldSearchFieldByField` | one thread, 7 accepted models, cuts `.default`: the search field by field; kills mutant M11 |
| `theCutsReachTheSearchOfThePortfolioThatRuns` | 1 KB budget stops CP-SAT, branch and bound wins, its cut rounds follow `Automatic(cuts:)`; `finalBasis` present; kills mutant M6 |
| `thePortfolioReportsOneStartOneFinishAndAdmittedIncumbents` | judge-first 6 at 2 and 8 threads on 5 models |
| `theRowThreeModelsAreWhatTheAuthorSays` | open choice 1, both halves |

## Mutants

| Mutant | Group's tests | This file |
|---|---|---|
| M1 `accepts` always true | killed: `cpsatAcceptsItsModelClass` (refusals), `acceptsSaysWhatSolveDoes` (read) | — |
| M2 the choice without `accepts` | killed: `everyOtherModelKeepsItsChoice` (refused models) (read) | — |
| M3 the portfolio with one thread too | killed: `oneThreadKeepsBranchAndBound` (engine prefix) (read) | — |
| M4 members in the other order (property or in `solve`) | killed: `thePortfolioHoldsTheBranchAndBound…`, engine name in `automaticProvesWhatCPSATProves` (read) | — |
| M5 the warning missing (analysis or event) | killed: `oneThreadKeepsBranchAndBound`, `oneThreadGivesTheAnswerOfBranchAndBoundAlone` (read; the author's red log of step 4) | — |
| M6 `solve` builds `Portfolio([BranchAndBound(engine: Simplex(.primal)), CPSAT()])` without `cuts` | **survives** (ran: 21 of 21 pass, `scratch/mutant-M6.log`) | killed by `theCutsReachTheSearchOfThePortfolioThatRuns` (ran) |
| M6b `cuts` dropped in the `branchAndBound` property | killed: `thePortfolioHoldsTheBranchAndBound…` (`search.cuts == cuts`) (read) | — |
| M7 a mixed model sent to the portfolio (drop `everyColumnIsInteger`) | equivalent: the loader throws on a continuous column (`CPModel.swift`, first loop), so `accepts` is false (read) | — |
| M8 the bound `>` instead of `>=` | killed: `automaticProvesWhatCPSATProves` at 2 threads (read) | — |
| M9 the warning event before `.started` | killed: `oneThreadGivesTheAnswerOfBranchAndBoundAlone` (read) | — |
| M11 `Automatic.adding` rebuilds the analysis with `cuts: .empty` | **survives** (ran: 21 of 21 pass, `scratch/mutant-M11.log`) | killed by `oneThreadIsTheOldSearchFieldByField` (ran, 15 issues) |

## Outside the group (seen, not filed)

- `BranchAndBound` alone ends `.numericalFailure` ("a node LP solution is integral within the
  integrality tolerance, but its integral point violates the problem as given …") on 55 of 200
  random rows whose side is 1e-10 to 9e-10 relative off a whole activity, magnitudes 1e3 to 1e6,
  all feasible for the oracle (`scratch/probe-near.log`), and on 2 of 4,150 ordinary models
  (`scratch/probe-oracle2.log`). Older than the group; with the portfolio CP-SAT's `.infeasible`
  or `.optimal` now answers those instead.
- `BranchAndBound` and `CPSAT` alone overrun a limit of 0.1 s by about 2 s on a model of 600,000
  nonzeros in debug.

## Not checked

- Nothing in a release build (findings 1-3 measured in debug; finding 3's size in release).
- The runner was read, not built or run; the sweep (M0) not run.
- Peak memory not measured (two loads at once ruled out by reading only).
- The `ZTronLPLivenessTests` and `ZTronLPIntegrationTests` targets not run; only
  `ZTronLPOptimizerTests` (`scratch/target-run2.log`).
- Models wider than 5 columns against the oracle; a limit that only branch and bound meets;
  CP-SAT's second load inside the portfolio timed on its own.
- M1-M5, M6b, M7-M9 judged by reading, not run.
