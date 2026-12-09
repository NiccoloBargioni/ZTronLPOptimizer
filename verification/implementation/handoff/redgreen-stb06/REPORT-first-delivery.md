*The STB-06 author's report for its five kits, saved by the orchestrating session from its final message.*

---

# Group STB-06 — five kits, prepared in one go

All five kits are ready and rehearsed in order; the group is green on the final state except for two tests of my own that fail on purpose (findings). No release build was run. The kits also apply, build and pass on a snapshot of the checkout taken at 05:47, after STB-05's last fix had landed.

## Kits

- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.1/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.2/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.3/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.4/`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.5/`

Each holds `edit.py` (`check|tests|stub|final`), the test texts it installs, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt`, `baseline.txt` and `check.txt`. Kit 5 also has `targets.txt` (the seven targets against the baseline) and `default-comparison.txt` (old default against new).

There is no `REPORT.md` in the kits: the tool refuses report files from a sub-agent, so this message is the report, as your brief asked.

**How `check` was verified**
- Kit 1: `check` passes on the checkout itself (read-only, last run 05:50) and on the tree synced at the start.
- Kits 2 to 5: each `check` passes on a pristine copy of the tree the previous kit leaves (`kits/STB-06-work/tree1` … `tree4`).
- All five, in order, on a throw-away copy of the checkout's `Sources` and `Tests` as they were at 05:47: every `check` and every mode applied. Built with warnings as errors, `StartPerturbationTests` was 32 of 32 green there. `ZTronLPSimplexTests` (365 tests) failed only in `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests`, the checkout's new `PhaseOneStallFindingTests` and my `StartPerturbationFindingTests`; `ZTronLPBranchAndBoundTests` failed only in `RootPointLengthFindingTests`.

**How the rehearsals were run**
- The five kits were replayed from the pristine tree in one pass (`kits/STB-06-work/replay.sh`); the kit records come from that pass.
- Every test command carried `-Xswiftc -warnings-as-errors`, so that tests and the standing build share one build tree. The plain flag flip costs a full rebuild (178 s, measured once).
- Kits 3 and 5 have no stub: they declare nothing new, and their red run is on the previous kit's tree with the new tests.
- No mutation runs were made.

**Baseline (measured before the first edit)**
- `ZTronLPSimplexTests`: 319 tests, failing only in `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests` and `ResidualRefinementTests.demonstration_readAsASumTheRowsWordsHoldOnOrders6To14`.
- `ZTronLPBranchAndBoundTests`: 234 tests, failing only in `RootPointLengthFindingTests`.
- The other five targets pass.

## Decisions for you

These go beyond the rows or change a row's wording. Each is built and tested; say if you want another reading.

1. **STB-06.1 edits `SimplexEngine+Primal.swift`**, which is not in the group's file list. The third comparison with `.onStall` is there; without it the primal method under `.automatic` would never perturb. One line.
2. **STB-06.2, "once per run"**: the start is the first entry of `runDual` in a run that is not under the boxes of dual phase 1. The row read literally (every entry, as `.always`) would also perturb the clean-up after a bound perturbation and the second pass of a run with a face.
3. **STB-06.2, a run with a cutoff is not perturbed at its start.** This is my addition, not in the row. Under perturbed costs the dual loop does not test the cutoff. Without the rule, STB-05.5's `theDualMethodGoesOnWithTheRunsCutoff` failed under the new default (LPs 5, 15 and 19 of the family ended `.optimal`, not `.cutoff`). It was the only existing test in the seven targets that changed result.
4. **STB-06.2, the row's test is true only for costs of 0.** At the all-logical basis the reduced costs are the costs. The row's test uses the assignment LP with every cost 0; the reading with cost 1 is kept as a failing finding test.
5. **STB-06.3 edits `Simplex.solve` and `solveReduced`.** `solve` rewrote `.incremental` to `.basis` before the engine saw it, so a node start through the public solve was perturbed. It now stays `.incremental` with the changes moved into the problem.
6. **STB-06.4, a clean-up that reaches the run's iteration limit ends the run as `.iterationLimit`.** Before, a clean-up could run up to 500 iterations past the caller's limit. This also binds node LPs and probes with an iteration limit, and the refinement pass's budget.
7. **STB-06.4, the warning is given when the clean-up has returned**, with its count, not at the moment it passes the threshold. A clean-up that is stopped by the gate or fails does not warn.
8. **Two new files and one constant not in the specification**: `Tests/ZTronLPSimplexTests/StartPerturbationFindingTests.swift` (the findings, a suite of its own); `SimplexEngine.longCleanUpIterations = 500`, which §4.9 does not list.

## STB-06.1 — `Simplex.Perturbation.automatic`, `startPerturbationShare`

**Built** (22 lines, 14 of them comments, 3 changed)
- `Simplex.swift`: the public case `automatic` and an internal `var waitsForAStall: Bool` (`.onStall` or `.automatic`).
- `SimplexEngine+Dual.swift`: `static var startPerturbationShare: Double { 0.30 }`; the two stall rules of `runDual` read `waitsForAStall`.
- `SimplexEngine+Primal.swift`: the stall rule of `runPrimal`, the same change.
- The default is not touched.

**Doc text of the case, for Appendix A** (STB-06.5 appends "The default."):
> The dual method perturbs its costs before its first iteration when more than 30% of the nonbasic reduced costs of its start basis are zero within the dual tolerance, and otherwise does as `.onStall`; the primal method does as `.onStall` (specification v0.2 §4.6). A run that starts from `WarmStart.incremental`, a node of branch and bound, is not perturbed at its start, and neither is a run with a cutoff.

**Who reads `perturbation`.** Nothing in the package switches over the enumeration. There are five comparisons, all in `ZTronLPSimplex`:

| Place | Comparison | With `.automatic` |
|---|---|---|
| `runPrimal`, start | `== .always` | no perturbation, as `.onStall` |
| `runPrimal`, stall rule | now `waitsForAStall` | as `.onStall` |
| `runDual`, start | `== .always` | none in this step |
| `runDual`, stall rule on basics at a bound | now `waitsForAStall` | as `.onStall` |
| `runDual`, stall rule on the objective | now `waitsForAStall` | as `.onStall` |

The interior point (crossover and node strategy), branch and bound, `Tableau`, CP-SAT's relaxation, `Automatic` and the benchmarks build a `Simplex` without naming the parameter. `Hashable` is synthesised; nothing encodes the enum. README line 308 still lists three cases; no row asks for it.

**Tests** (new `StartPerturbationTests.swift`, 5 tests; stub: the case, `waitsForAStall` as `== .onStall`, the share as 0)

| Test | Against the stub |
|---|---|
| `theShareIsThirtyPercent` | red |
| `automaticAnswersAStallAsOnStallDoes` | red |
| `aDualStallIsAnsweredUnderAutomatic` | red (4,021 against 2,233) |
| `theDefaultIsStillOnStall` | guard; STB-06.5 replaces it |
| `thePrimalMethodRunsAsUnderOnStall` | guard |

- The dual test uses the planted LP of finding B2-03 (seed 1356, dense LU, equilibration). Its stall is inside dual phase 1: phase 1 takes 2,233 iterations under `.onStall` and `.automatic`, 4,021 under `.off`. It asserts phase-1 iterations, which no start perturbation can change, so it holds through the group.
- The primal test is degen2: 1,011 iterations to the same basis under both.

**What no test shows**
- The primal stall rule under `.automatic`. Of the 13 Netlib fixtures only degen2's primal run passes 1,000 iterations, and the rule does not fire on it (`.off` takes 1,011 too). No model in the package makes the primal method stall.
- Which of the two dual stall rules answers the planted LP's stall.

**Numbers**: red 84 s with the cold build, green 19 s. The row's check `swift test --filter SimplexTests` selects `ZTronLPSimplexTests`: 324 tests in 47 suites, the baseline's failures only.

## STB-06.2 — `zeroReducedCostShare()` and the perturbation at the start

**Built** (50 lines, 23 of them comments)
- `SimplexEngine.swift`: `package var startPerturbations = 0` and `var dualStartPending = false`.
- `SimplexEngine+Dual.swift`:
  - `static func share(of:among:) -> Double`, which returns 0 for 0 of 0 and does not divide.
  - `func zeroReducedCostShare() -> Double`: every nonbasic column and logical with `abs(d) ≤ tol.dualFeasibility`, fixed and free ones included, as the row words it.
  - In `runDual`, after the `.always` line: if `dualStartPending && !phaseOneBounds`, the flag goes down. Then, under `.automatic` with no cutoff, costs not perturbed, not suppressed and the share above 0.30, `perturbCosts()` is called and the counter goes up.
- `SimplexEngine+Driver.swift`: `run` resets the counter and raises the flag; the bound clean-up in `drive` lowers the flag before its `runDual`.

**Which entries perturb**
- The first entry of the run, when the start is dual feasible after flips: yes.
- An entry under the boxes of dual phase 1: no, and the wait goes on. The entry that follows, phase 2, is the start.
- The fallback inside the ±1e6 boxes (reached only through the hook): yes.
- The clean-up after a bound perturbation: no.
- An entry under `suppressPerturbation` (the refinement pass): no, and it ends the wait.
- The second pass of a run with a face: no.
- The dual method called as the second opinion after a primal run: yes; it is the dual method's first start in the run.
- An entry with a cutoff: no.

**What the doc comment says it rests on**: `perturbation_keeps_dual_feasibility`; and for a start feasible only within the tolerance, `perturbation_within_tolerance_start_true_form`, which needs `tol.dualFeasibility` ≤ half the 1e-6 of `perturbCosts`. The default 1e-7 meets it; a caller's tolerance above 5e-7 does not.

**Tests** (16 appended, 21 in the suite; stub: both functions return 0, counter and flag declared, nothing else)

Red against the stub (13):
- `aDegenerateStartIsPerturbedAtOnce` — the row's test. Assignment LP of order 8 with every cost 0: count 1 after a run of 0 iterations, count 1 and optimal for the whole run. Costs drawn from [1, 10]: count 0, and the run of `.onStall`.
- `theShareCountsNonbasicReducedCostsWithinTheTolerance` — 3 of 10 is exactly 0.3 and not above; 4 of 10 is. The basic logical is not counted.
- `theShareCountsFixedAndFreeColumnsAndLogicals`.
- `aboveTheShareIsTheIntegerRule` — 10·z > 3·N for every z of N up to 400 (`share_threshold_as_integers`, `share_is_a_fraction`).
- `threeOfTenDoNotPerturbAndFourOfTenDo` — the boundary through a run (`share_boundary_examples`).
- `theStartPerturbationKeepsTheStartDualFeasible` — multipliers unchanged, amounts in range, strict signs, free and fixed columns untouched.
- `aStartFeasibleWithinTheDefaultToleranceBecomesExactlyFeasible`.
- `demonstration_aDualToleranceOfOneMillionthLeavesANegativeReducedCost` — the other way: with a tolerance of 1e-6 a reduced cost of −1e-6 stays negative; the flips leave it, no cost is shifted, the run ends optimal within that tolerance. Nothing is repaired.
- `phaseOneIsNotPerturbedAndPhaseTwoIs`.
- `theFallbackInsideTheBigBoxesIsTheStart`.
- `aRunPerturbsItsStartOnce` — a run with a face.
- `aSecondOpinionOfTheDualMethodIsItsStart`.
- `aRunWithACutoffIsNotPerturbedAtItsStart` — on the family of STB-05.3.

Guards (3): `aProblemWithoutNonbasicColumnsHasTheShareZero` (a problem with no columns: share 0, not NaN; the run is not perturbed), `theCleanUpAfterABoundPerturbationIsNotAStart`, `onlyAutomaticCountsAStartPerturbation`.

The cutoff test is red against the stub only through its non-vacuity line. That the rule itself is needed is shown by the first pass over the kits, kept in `STB-06.5/targets.txt`.

**Findings** (`StartPerturbationFindingTests`, two tests failing on purpose, nothing repaired)

1. `anAssignmentLPWithEqualCostsOfOneIsPerturbedAtOnce` — the row's sentence read with costs that are not 0.
   - With every cost 1 the share is 0 of 64 and the rule does not perturb: 36 iterations, as under `.onStall`. Under `.always` the same LP takes 12.
   - The start is degenerate in ties, not in zeros; the zeros appear with the first pivot.
   - So at a cold start the rule of §4.6 measures the share of zero cost coefficients. A set-partitioning relaxation with positive costs is not perturbed at the start.
2. `aStopOfARunPerturbedAtItsStartCarriesABound` — a cost of the perturbation.
   - beaconfd stopped after 5, 20 and 50 iterations reports the bounds 0, 12,613.76 and 23,566.87 under `.onStall`.
   - Under `.automatic` the start is perturbed, the engine still calls each stop dual feasible, and none carries a bound.
   - It is the finding of `CheckedDualBoundFindingTests` (under `.always`), now reaching `.automatic`. Also seen on afiro at 20, kb2 at 5 and share2b at 50.
   - Node LPs and probes are not touched (`.incremental`). A root LP stopped by a limit is.

**Observation, tested by the green tests of STB-06.1 and STB-06.3**: the two stalls the package's tests know are both inside dual phase 1, where the start rule does not apply. The planted LP spends 2,233 of 2,244 iterations there; israel without presolve and scaling 1,325 of 1,499, the same under `.automatic`. Whether the subproblem should be perturbed at its start is a question for STB-05.

**Numbers**
- Zero-cost assignment LP of order 8: 12 iterations under `.automatic`, 36 under `.onStall`.
- Planted LP, sparse QR, unscaled: 89 iterations, against 187 under `.onStall`.
- Red 60 s, green 16 s. Target: 342 tests in 48 suites, the baseline's failures and the two findings.

## STB-06.3 — a node's start is not perturbed

**Built** (16 lines, 7 of them comments, 4 removed)
- `SimplexEngine+Driver.swift`, `prepare`, case `.incremental`: `dualStartPending = false`. The flag is set where the warm start is prepared; `run` raises it just before.
- `Simplex.swift`: `solve` keeps the start as `.incremental(parent:changes: [])` once the changes are in the problem. `solveReduced` maps it as it maps `.basis` (the reduced basis, or the same "does not fit" warning).

**What the other starts do**
- A hot start is `.incremental` on the engine that holds the parent's basis: not perturbed.
- `.none`, `.crash(.slack)`, `.crash(.triangular)`, `.basis` and `.primalPoint` are the dual method's start like a cold one.
- That includes two `.basis` starts inside the package: the second run of §4.2 (the unscaled re-solve from the first run's basis) and the node root of `InteriorPoint` (from the crossover's basis). From an optimal basis the perturbation costs one recomputation of the duals and is removed with no clean-up.

**Tests** (5 appended, 26 in the suite)

| Test | On the tree of STB-06.2 |
|---|---|
| `nodeStartsAreNotPerturbed` — the row's test, with every cost 0 and every cost 1, on a fresh engine and as a hot start | red |
| `aNodeStartFollowsOnStall` | red |
| `aNodeStartThroughSolveFollowsOnStall` — through `Simplex.solve`, with and without presolve and scaling | red |
| `everyOtherStartIsPerturbedLikeAColdStart` | guard |
| `aNodeStartWhoseBasisDoesNotFitIsIgnoredWithAWarning` | guard |

- In `aNodeStartFollowsOnStall` the node with every cost 0 takes the 2 iterations of `.onStall`; perturbed it took 1. The planted LP started as a node takes the 2,244 iterations of `.onStall` (`.off` takes 4,037); from a cold start it is perturbed once and takes 2,264.
- The root's basis is the one the run under `.automatic` ends on. From the basis of `.onStall` no node of this LP tells the two apart.

**One dependency to know**: `aDualStallIsAnsweredUnderAutomatic` and `aNodeStartFollowsOnStall` use the planted LP's stall inside phase 1 as their witness (`.off` differs from `.onStall`). If the repair of `PhaseOneStallFindingTests` removes that stall, their `!=` lines need a new witness.

**Numbers**: red 18 s, green 15 s. Target: 347 tests in 48 suites, the same failures.

## STB-06.4 — a clean-up without a cap of its own

**Built** (38 lines, 14 of them comments, 10 removed)
- `SimplexEngine.swift`: `SimplexFaultInjection.cleanupIterationLimit: Int? = nil`, with a new doc comment.
- `SimplexEngine+Driver.swift`:
  - `static func longCleanUp(rows:) -> Int` (max(500, rows / 10)) and `static var longCleanUpIterations: Int { 500 }`.
  - `mutating func warnIfLong(cleanUpAfter:iterations:) async`.
  - Both clean-up blocks of `drive`: with `nil` the limit is `cap`, the run's own; with a value it is `iterations + value`, and passing it throws the old message.

**The warning's text**: "the clean-up after cost perturbation took 590 iterations, more than the 500 past which it is reported" (or "after bound perturbation"). One per clean-up that passes the threshold.

**Who reads or sets the hook**: `drive` (two places) and the liveness test `L6SafeguardTests.perturbationCleanupIsBounded`, which sets 0 and then 500. It compiles unchanged and passes.

**Tests** (6 appended, 32 in the suite; stub: the hook as `Int?`, read as `?? 500` with the old lines, the two constants as 0)

| Test | Against the stub |
|---|---|
| `aLongCleanUpIsNotAFailure` — the row's test | red |
| `aCleanUpEndsAtTheRunsIterationLimit` — both clean-ups | red |
| `aCleanUpIsLongPastFiveHundredIterationsOrATenthOfTheRows` | red |
| `aCleanUpOfMoreThanTwentyIterationsEndsOptimal` | guard |
| `theCleanUpOfTheBoundsHasNoCapOfItsOwnEither` | guard |
| `theCleanUpFindsTheTrueOptimum` | guard |

- The row's test uses the assignment LP of order 80 with costs 1000 + 1e-5·u (near ties). Its clean-up takes 590 iterations after 169 of the dual method, more than the cap that failed seven runs of the sweep. With `nil` it ends optimal on the optimum of the unperturbed run and warns once; with 20 it fails with "the clean-up after cost perturbation exceeded 20 iterations". About 3 s.
- I used order 80 and not a clean-up of 21 to 500 iterations because only that is red against a stub that keeps the cap. The smaller case is the first guard: order 20, a clean-up of 72 after 33.
- The bound clean-up uses 30 blocks of the liveness test's bound case: a clean-up of 30 dual pivots.
- `theCleanUpFindsTheTrueOptimum` is the LP of `perturbed_optimum_need_not_be_true_optimum` with the theorem's amounts set by hand. The dual method ends on (0, 1); after removal the reduced cost of x1 is −ε/2; one clean-up pivot reaches (1, 0). It also cites `removal_restores_true_costs` and `perturbed_objective_differs_by_delta_dot_x`.

**What no test shows**
- A bound clean-up of more than 500 iterations; I found no model.
- The warning for the bound clean-up.
- A clean-up stopped by the gate.

**For the record steps**
- README line 173 ("The clean-up after a perturbation … may each add up to 500") is no longer true.
- §4.6 names `SimplexEngine.cleanupIterationLimit`; the hook is `SimplexFaultInjection.cleanupIterationLimit`.

**Numbers**: clean-up lengths on near ties are 72, 207, 368, 590 and 735 iterations at orders 20, 40, 60, 80 and 100. Red 32 s, green 26 s. Target: 353 tests in 48 suites, the same failures; `L6SafeguardTests` 3 of 3.

## STB-06.5 — the default becomes `.automatic`

**Built**: two lines in `Simplex.swift` (the default; "The default." in the case's doc). In the test file `theDefaultIsStillOnStall` is replaced by `theDefaultIsAutomatic`, red on the tree of STB-06.4.

**The seven targets on the final state, against the baseline**

| Target | Result | Differs from the baseline |
|---|---|---|
| `ZTronLPSimplexTests` | 353 tests in 48 suites | only the two findings of STB-06.2, on purpose |
| `ZTronLPBranchAndBoundTests` | 234 tests | nothing |
| `ZTronLPInteriorPointTests` | 86 tests, pass | nothing |
| `ZTronLPOptimizerTests` | 55 tests, pass | nothing |
| `ZTronLPIntegrationTests` | 23 tests, pass | nothing |
| `ZTronLPCPSATTests` | 115 tests, pass | nothing |
| `ZTronLPLivenessTests` | 26 tests | see below |

- No existing test pinned an iteration count or a bit pattern of the old default. Known-issue counts are unchanged in every target.
- `NetlibSimplexTests` passes in debug on the final state (4 tests of 13 instances each).
- **Liveness**: three runs on the final state.
  - The first failed two cancellation-latency tests (p99 of 228 ms and 703 ms against 200 ms).
  - The second failed a different one (timer lateness 104 ms against 50 ms). Other sessions were building; the load average was 406 when it began.
  - The third, at a load of 34, passed 26 of 26 in 116 s.
  - I read the failures as load, not as the change; please confirm with a run on a quiet machine.
- The determinism tests of branch and bound and CP-SAT pass. The perturbation draws from the engine's own generator, as the stall perturbation always did.

**Old default against new, dual method** (`STB-06.5/default-comparison.txt`)
- Netlib, 13 fixtures, with presolve and scaling and with neither: 6 of 26 runs change their iteration count. Objectives agree to 1.4e-16 relative; no new warning.

  | Fixture | Configuration | `.onStall` | `.automatic` |
  |---|---|---|---|
  | israel | presolve, scaling | 144 | 130 |
  | kb2 | presolve, scaling | 57 | 42 |
  | kb2 | neither | 67 | 58 |
  | share2b | presolve, scaling | 110 | 100 |
  | afiro | neither | 20 | 21 |
  | beaconfd | neither | 122 | 123 |

- Constructed suite, 120 LPs, seed 202: 12 are perturbed at the start (measured without presolve). With presolve and scaling 7 runs change (2 fewer, 5 more iterations); 6,828 iterations in all become 6,833. The worst relative error of an optimum is 1.8e-14.
- The primal method is unchanged by construction.

**Lint**: `Scripts/lint.sh` run from the checkout against the scratch tree gives the two complaints it gives on the pristine tree (`Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift:1632-1633`) and none from this group.

**Numbers**: red 15 s, green 63 s.

## Commands for you to run in the checkout

For each kit N = 1 … 5, in order:
```
python3 -I /private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06.N/edit.py /Users/admin/Documents/ZTronLPOptimizer check
python3 -I …/STB-06.N/edit.py /Users/admin/Documents/ZTronLPOptimizer tests
python3 -I …/STB-06.N/edit.py /Users/admin/Documents/ZTronLPOptimizer stub     # nothing to do for N = 3 and 5
python3 -I …/STB-06.N/edit.py /Users/admin/Documents/ZTronLPOptimizer final
```
Kit N's `check` passes only once kits 1 to N−1 are applied.

Row checks:
- STB-06.1: `swift test --filter SimplexTests`
- STB-06.2 to STB-06.4: `swift test --filter StartPerturbationTests`; for STB-06.4 also `swift test --filter L6SafeguardTests`
- STB-06.5: `swift test --filter ZTronLPSimplexTests` and `swift test --filter ZTronLPBranchAndBoundTests`
- The standing build after each: `swift build --build-tests -Xswiftc -warnings-as-errors`

What I could not run:
- `swift test -c release --filter NetlibSimplexTests` (the row of STB-06.5; not run, by your instruction).
- `swift test --filter ZTronLPLivenessTests` on a quiet machine.
- `Scripts/lint.sh` in the checkout itself, the standing condition of the group's last step.

## State left behind

- The scratch copy `/private/tmp/claude-501/s/550132051203/scratchpad/pkg5` is on the rehearsed final state.
- The work folder `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-06-work/` holds the trees per step, the replay outputs and the probes; it is not a kit.
- Wall time for the group: about 80 minutes, 04:30 to 05:50.
