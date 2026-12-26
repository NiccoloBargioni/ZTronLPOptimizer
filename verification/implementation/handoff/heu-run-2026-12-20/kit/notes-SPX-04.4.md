[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
SPX-04.4 — snapped, about 390 seconds of work (wall 494 s to the snap, of which 123 s were the suite, determinism and lint runs). Step folder: /private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/SPX-04.4

**Nothing in the engine changed.** Step 3's path already serves `.primal`. The only file that differs from the step-3 snap is `Tests/ZTronLPSimplexTests/HotStartTests.swift` (checked with `cmp` on all seven snapped files before the snap). `SimplexEngine+Crossover.swift` was not touched. `L5LimitRetryTests` was not touched.

**Order of work.** Tests first, run before anything else: all green at once (18 tests, 0 issues). So there is no red for this step. `red.log` in the step folder is that first run and it is green; I did not manufacture one. One addition was made to the test file after that first run (below), then `green.log`.

**Tests (all in `HotStartTests`, 18 pass, 0 warnings; 12 before)**

Changed in a test that was there: only the arguments of `aChildSolvedHotEqualsTheChildSolvedCold`, from `[.dual]` to `[.dual, .primal]`. Its body is unchanged, so its last check (the hot child's basis loaded on a fresh engine with limit 0) still runs with the dual method in the `.primal` case too.

New:
- `aPrimalChildAfterEachEndingOfItsParentEqualsTheChildSolvedCold`: a primal child after a refined root, an unrefined root (run under a limit), a parent stopped at limit 1, an infeasible parent (every column fixed at its upper bound, so its basis carries `.fixed` statuses the child's bounds no longer fix), and a parent cut off by the dual method. Each start hot, each answer equal to the cold one.
- `theCompositePhaseOneStartsFromTheKeptBasis`: parent listed in reverse order, limit 1: hot, 1 iteration, 1 phase-1 iteration, 0 refactorizations, exactly one position of `head` changed, factorization still fits the basis to 1e-8; the cold one refactors at least once.
- `aHotStartPreparesWhatAColdStartPrepares` (both methods): parent reversed and every boxed nonbasic column relabelled to its other bound; after `prepare` alone the hot engine equals a cold one in statuses, nonbasic values (bit patterns), working and true bounds, costs, primal weights, basis hash, `dualStartPending`; `head` is the engine's own, the cold one's is the parent's. Added after the first run: the child solved from that parent equals the cold one.
- `aDualChildAfterAPrimalChildBeginsItsWeightsFromOne`: after the primal child `dualWeightsStale` is up and `dse` is not all 1; the next `.incremental` start sets `dse` to 1; the dual child equals the cold one.
- `childrenOfBothMethodsInTurnEqualTheColdOnesAndRepeatToTheLastBit`: six children alternating dual and primal on one engine against fresh engines; two engines with the same history give the same trace bit for bit (objective and x bit patterns, basis, iterations, refactorizations, counters). Both hot and cold starts occur among the six.
- `theLimitAndTheCutoffOfAHotChildClaimNothingAboveItsOptimum` (both methods): limits 0 to 4 on a hot child: iterations never exceed the limit, any returned bound is at most the child's optimum; with a cutoff between root and child optimum the dual child is cut off, the primal child returns the optimum, hot as cold.

**Mutants (asked for, since everything was green at once).** Four, each put back from the step-3 snap and checked with `cmp`; logs and diffs are `mutant-N.log` / `mutant-N.diff` in the step folder.
- Mutant 1, the hot start keeps the engine's statuses instead of the parent's: killed by `aHotStartPreparesWhatAColdStartPrepares` only. Run before the full-solve lines were added to that test, not rerun after.
- Mutant 2, the primal loop does not raise `dualWeightsStale`: killed by `aDualChildAfterAPrimalChildBeginsItsWeightsFromOne` and step 3's `weightsLeftBehindByPrimalPivotsBeginAgainFromOne`.
- Mutant 3, the hot start drops the factorization: killed by `theCompositePhaseOneStartsFromTheKeptBasis`, `aHotStartPreparesWhatAColdStartPrepares` and three older tests.
- Mutant 4, the hot start does not apply the child's bounds: kills 15 tests, among them the row's test in both cases and every new test.

Weakness to hand the reviewer: the row's test `aChildSolvedHotEqualsTheChildSolvedCold` is killed by mutant 4 only. Mutants 1 and 3 pass it with both methods, because every parent in it is the engine's own last basis and it does not count refactorizations.

**Other checks**
- `swift test --filter ZTronLPSimplexTests`: 543 tests, 33 failing, 194 issues (69 known). Against step 3 (537 tests): every failure line is identical; the only difference is the test count. `HotStartFindingTests` is still red with its 1 issue, by design.
- `L5LimitRetryTests` 2 tests pass, `DeterminismAcrossThreadsTests` 2 tests pass.
- Lint in the copy: exit 1 with the same 18 lines as step 3, none in my files.

**The limit and cutoff paths, read with a kept basis in mind** (`SimplexEngine+Primal.swift` 710 to 929, `SimplexEngine+Driver.swift` 492 to 509 and 629 to 636)
- Start: `runPrimal` refactors only if `!hasFactor`, then recomputes the basic values from the kept factors and decides the phase from them; phase-1 duals are computed in the loop. No basic value of the earlier run is read.
- Limit: tested at the top of the loop before any refactorization, on `iterations`, which the run's preamble resets. Covered by the limits 0 to 4 test.
- Cutoff: `runPrimal` takes none; `drive` does not pass it. Covered by the cutoff test.
- Kept factors with updates: the primal method does not conclude optimal, infeasible or unbounded on them without a refactorization first (lines 793 and 844, the first 8 verifications). So a hot primal child may pay one refactorization at its end, never at its start. Read, not asserted as a count.
- Kept `iterationsSinceResidualCheck`: not reset by the run's preamble, only by a refactorization or a residual check. A hot child therefore checks its residual sooner than 50 iterations in, as a run in progress would. Read only, no test.
- Kept placements: `keepFactorization` re-places every nonbasic column from the parent's status; covered by the bit-pattern comparison. Where the parent's status does not fit the bounds (the `.fixed` case) hot reads the engine's earlier value and cold a fresh engine's, so the start vertices can differ; the answers are equal in the infeasible-parent case.
- Taboo marks, Bland countdown and fragile-pivot count are reset by the run's preamble for hot and cold alike.

No defect found, so no new test in `HotStartFindingTests`. No HiGHS reading was needed for this step.

**For the next authors**
- `theCompositePhaseOneStartsFromTheKeptBasis` uses `factorizationMisfit` from the reviewer's `HotStartTests+ReviewGaps.swift`.
- SPX-04.5: a plunge should include parents that are not the engine's last basis and count refactorizations, which the row's test does not.
- DEF-03: compare hot and cold on answers, not on paths; the start vertex can differ when a parent's status does not fit the child's bounds.
