*Saved by the orchestrating session from the fix agent's final message.*

---

# STB-06 review: fix cycle report

All six items are done, and both patches pass their dry runs (`patch -p1 -E --no-backup-if-mismatch --dry-run`, exit 0). The harness refused to write `REPORT.md` into the kit ("Subagents should return findings as text"), so this message is the report; please save it as `REPORT.md` if you want it there.

- **Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb06-group/`
- **Scratch copy:** `/private/tmp/claude-501/s/550132051203/scratchpad/pkg5`
- **Base:** the checkout at 07:11 on 2026-12-09, with STB-07 already in it. A drift check at 07:21 found no change.

## Findings

All tests below are in `Tests/ZTronLPSimplexTests/StartPerturbationTests.swift`, at the line given, unless another file is named. Record names are files in `<kit>/records/`.

| Brief item | Kind | What I did | Tests | Red record | Green record | Lean |
|---|---|---|---|---|---|---|
| 1. Finding 2 | defect, low | **Repaired.** `conclude` now recomputes `y` and `d` on the true costs when the costs were left perturbed and factors exist. Without factors, the stop is not called dual feasible.<br>**Refuted in part:** the reviewer said the flag is false at beaconfd 20. At all six stops (beaconfd 5/20/50, afiro 20, kb2 5, share2b 50) the flag was true and correct: each stop is dual feasible for the true costs too (largest infeasibility 4.4e-16). The real defect was that `y` and `d` still belonged to the perturbed costs, so the checked bound refused them. A wrong flag shows only on a hand-built case. | `aStopOfAPerturbedRunIsConcludedOnTheTrueCosts` (835)<br>`aStopOnPerturbedCostsIsJudgedOnTheTrueCosts` (864)<br>`aStopOfARunPerturbedAtItsStartCarriesABoundAtMostTheOptimum` (952)<br>`aStopOfARunPerturbedAtItsStartCarriesABound` (933): moved from `StartPerturbationFindingTests`, body unchanged | `finding2-red.txt`, `red-tests-only.full.txt` | `green-brief-filter.full.txt` | none new; rests on `perturbed_optimum_need_not_be_true_optimum` and `removal_restores_true_costs` (`StartPerturbation.lean`), and `weak_duality` (`DualBound.lean`) |
| 2. Finding 4 | wording with repair | **Repaired.** A solve started `.incremental` now starts its second run as `.incremental(parent: first.basis, changes: [])`. Doc of `secondRun` added. | `theSecondRunOfANodesSolveIsNotPerturbedAtItsStart` (894) | `finding4-red.txt`, `red-tests-only.full.txt` | `green-brief-filter.full.txt` | none |
| 3. Finding 1 | test gap | **Gap closed.** 7 mutants, all killed; 6 of them survived the old tests. | `aLongCleanUpIsNotAFailure` (678; count assertion added at 691)<br>`theLongCleanUpThresholdReadsTheEnginesRows` (975)<br>`aLongBoundCleanUpWarns` (999) | `mutant-*.txt` | `mutants.tsv` | none |
| 4. Finding 5 | test gap | **Gap closed.** 4 mutants, all killed; 3 of them survived the old tests. The window rule (Dual:686, now 708) was already killed by `aDualStallIsAnsweredUnderAutomatic` and `aNodeStartFollowsOnStall`. Stall scan (`hard: true`, unscaled):<br>• seeds 354 and 478 (qr-none): `.off` hits the 8,000-iteration limit; `.onStall` and `.automatic` both end at 1,259 and 1,260<br>• seed 1356 (dense-eq): `.off` 8,000; `.onStall` and `.automatic` both 1,749<br>• seeds 702 and 1226 do not stall<br>These seeds were not made into tests, because cheaper witnesses were found. | `theRefinementPassOfAPrimalRunIsNotTheDualMethodsStart` (1018)<br>`theFirstDualStallRuleAnswersUnderAutomatic` (1061)<br>`thePrimalStallRuleAnswersUnderAutomatic` (1084) | `mutant-*.before-witness.txt` | `mutant-*.txt`, `mutants.tsv` | none |
| 5. Wording | sentences | **Corrected.**<br>• `Simplex.swift`, `.always` doc: not under the boxes of dual phase 1.<br>• `Simplex.swift`, `.automatic` doc: the start is the entry of phase 2, or the ±1e6 fallback "from the basis the start was entered with"; the second run of a node's solve is not perturbed at its start.<br>• `SimplexEngine.swift`, `dualStartPending` doc: `prepare(.incremental)` lowers it.<br>The README sentences are yours. | doc only | – | – | none |
| 6. The share's population | left to the owner | **Not repaired.** Two green demonstration tests added. `anAssignmentLPWithEqualCostsOfOneIsPerturbedAtOnce` stays red at `StartPerturbationFindingTests.swift:25`. | `demonstration_fixedColumnsOfCostZeroMakeTheStartPerturbedForNothing` (1111): share 0.4, start perturbed, same iterations and basis as `.onStall`<br>`demonstration_movableColumnsOfCostZeroAmongFixedOnesLeaveTheStartUnperturbed` (1129): share 0.3, not perturbed | – | `green-brief-filter.full.txt` | none |

**The moved test's premise.** In the doc of `aStopOfARunPerturbedAtItsStartCarriesABound`:
- Old: "each of the three stops is still called dual feasible, and none carries a bound: the multipliers held are those of the perturbed costs".
- New: "each of the three stops is dual feasible for the true costs too …, and now that the run is concluded on the multipliers of the true costs each carries a bound: 0, 12,739.30 and 23,566.87".

**Each of the six stops now carries a bound at most the optimum:**

| Stop | Bound | Optimum |
|---|---|---|
| beaconfd 5 | 0 | 33,592.49 |
| beaconfd 20 | 12,739.30 | 33,592.49 |
| beaconfd 50 | 23,566.87 | 33,592.49 |
| afiro 20 | −468.07 | −464.75 |
| kb2 5 | −3,300 | −1,749.90 |
| share2b 50 | −589.07 | −415.73 |

## Files changed
- `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`: `conclude` recomputes the duals on the true costs; `dualFeasible` is false when they could not be recomputed. Doc added.
- `Sources/ZTronLPSimplex/Simplex.swift`: the `secondRun` start for node solves and its doc; the `.always` and `.automatic` docs.
- `Sources/ZTronLPSimplex/SimplexEngine.swift`: one doc line on `dualStartPending`, away from STB-07's hunks.
- `Tests/ZTronLPSimplexTests/StartPerturbationTests.swift`: 11 new tests, 1 moved in, 1 extended, and helpers (`trueReducedCosts`, `shares`, `withEmptyRows`). The suite goes from 32 to 44 tests.
- `Tests/ZTronLPSimplexTests/StartPerturbationFindingTests.swift`: the moved test removed.

**Kit contents:**
- Deliverables: `tests.patch`, `sources.patch`, `records/` (with `mutants.tsv`).
- Work files: `mutants.py`, `run-mutants.sh`, `rebase.sh`, `edits-sources.patch`, `edits-tests.patch`, `base/`, `new/`.
- `records/ZZExploreSTB06.swift.txt`: the measurement tests. They are deleted from the scratch and are not in the patches.
- No `lean/` folder.

## Commands and counts

**Red run on the tests-only state.** The scratch sources were reverted to the base for this run (`records/sources-swapped-out-for-base-runs.patch`), then restored and checked. The run also proves that `tests.patch` alone compiles against the base.
- Command: `swift test --filter 'StartPerturbationTests|StartPerturbationFindingTests|SecondRunTests'`
- Result: 56 tests in 3 suites, 14 issues, 0 known.
- `StartPerturbationTests`, 13 issues:
  - `aStopOfAPerturbedRunIsConcludedOnTheTrueCosts`: lines 845 and 852.
  - `aStopOnPerturbedCostsIsJudgedOnTheTrueCosts`: line 876 twice, 879, 881.
  - `theSecondRunOfANodesSolveIsNotPerturbedAtItsStart`: lines 914, 915, 916 ("13, 12 + 2"; "13, 14").
  - `aStopOfARunPerturbedAtItsStartCarriesABound`: line 942 three times.
  - `aStopOfARunPerturbedAtItsStartCarriesABoundAtMostTheOptimum`: line 961.
- `StartPerturbationFindingTests`, 1 issue: the baseline's `anAssignment…`.
- `SecondRunTests`: passed.
- Record: `red-tests-only.full.txt`.

**Green run of the brief's filter.**
- Command: `swift test --filter 'StartPerturbationTests|StartPerturbationFindingTests|PhaseOneRunTests|DualPhaseOneTests|CheckedDualBound|UnscaledResolveTests|SecondRunTests'`
- Result: 172 tests in 12 suites, 16 issues of which 3 are known.
- Failures: `CheckedDualBoundFindingTests` 12 (13 in the baseline) and `StartPerturbationFindingTests` 1 (4 in the baseline).
- Every other suite passes, `PhaseOneRunTests` and `DualPhaseOneTests` included.

**`CheckedDualBoundFindingTests` against the baseline** (the suite was not edited). There is one change:
- `aDualFeasibleStopCarriesABoundUnderPerturbedCosts` now passes. Under `.always`, 29 stops are dual feasible and 0 lack a bound; the baseline had 25 of 29 without one.
- The `.always` line printed by `aStoppedDualRunReportsACheckedBound` (in `CheckedDualBoundTests`) now reads "68 of 90 runs stopped, 29 with a bound" (it was 4). Its assertion that each bound is at most the optimum passes.
- `.onStall` is unchanged: 30 dual feasible stops, 0 without a bound; 69 of 90 stopped, 30 with a bound.
- The other 12 issues are the baseline's (unbounded, failure, infeasible, kept answer).

**Targets against the baseline.** Records are in `target-<name>.full.txt`.

| Target | Result | Against the baseline |
|---|---|---|
| `ZTronLPSimplexTests` | 420 tests in 49 suites, 112 issues of which 89 known | Baseline 373 tests in 47 suites, 114 issues of which 89 known. Failing: `StartPerturbationFindingTests` 1 (was 4), `LargeTermRowFindingTests` 8 (same), `CheckedDualBoundFindingTests` 12 (was 13), and `BoundShiftFindingTests` 2. The last is new from STB-07 and shows the same 2 issues on the base sources (`base-sources-BoundShift.full.txt`). |
| `ZTronLPBranchAndBoundTests` | 234 tests in 52 suites, 29 issues of which 28 known | Same: only `RootPointLengthFindingTests` fails (SIGTRAP at `IncumbentViolationTests.swift:56`). |
| `ZTronLPInteriorPointTests` | 86 tests in 24 suites, passed, 8 known issues | No difference. |
| `ZTronLPOptimizerTests` | 55 tests in 16 suites, passed | No difference. |
| `ZTronLPCPSATTests` | 115 tests in 16 suites, passed, 4 known issues | No difference. |
| `ZTronLPIntegrationTests` | 23 tests in 7 suites, passed, 14 known issues, 3 slow tests skipped | No difference. The MIPLIB 2017 suites that landed at 07:07 did not run, because the scratch has no `.corpora`. |

**Warnings-as-errors build.**
- `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0, "Build complete! (132.24 s)" (`build-warnings-as-errors.full.txt`).
- The integration target ran after this build; no source changed in between.

**Mutants.** 11 mutants were run on the 06:38 base, with the sha checked before the mutation, after it, and after the restore.
- `mutants.tsv` gives for each one its file:line, the test that kills it, and its result with the old and the new tests.
- With the old tests, 9 survive and 2 are killed. With the new tests, all 11 are killed.

## Lean
No new file. The repair rests on existing theorems:
- `perturbed_optimum_need_not_be_true_optimum` (`StartPerturbation.lean:462`)
- `removal_restores_true_costs` (`StartPerturbation.lean:528`)
- `weak_duality` (`DualBound.lean:410`): a bound made from any `y` is valid.

## What a healthy case pays
- **Finding 2:**
  - One `computeDuals()` (one BTRAN and one pricing pass over the nonbasic columns) per run concluded with costs still perturbed and factors held. Each of the six measured stops pays exactly one.
  - Nothing for a run that ends optimal, at a cutoff, or after its perturbation was taken off.
  - No iteration count changes, because the work comes after the last iteration.
  - Counted, not timed.
- **Finding 4:**
  - Nothing for a solve not started `.incremental`; its start is still `.basis(first.basis)`.
  - A node solve that takes a second run is no longer perturbed at that start, as §4.6 says. On the test's node this costs one iteration: 14 in all against 13 with the perturbation.
- **New test times:**
  - `theFirstDualStallRuleAnswersUnderAutomatic`: 15.5 to 28.7 s, with the load average at 188.
  - `aLongBoundCleanUpWarns`: about 12 s.
  - `thePrimalStallRuleAnswersUnderAutomatic`: about 2.5 s.

## Beyond the brief (list only, no repair)
- **Both stall rules ignore progress (NaN).** Their progress tests never record any progress, because the best value starts at ±∞:
  - Primal:893 tests `progress < bestProgressValue − 1e-9·(1+|best|)` with best = +∞, which is NaN.
  - Dual:689 has the same NaN with best = −∞.
  - So both rules (Primal:896, Dual:693) fire 1,000 iterations into a phase or run whenever more than 0.3 of the basics sit on a bound, whatever the progress.
  - The two new witnesses show this: the dual objective grows throughout, and the primal objective falls at every iteration.
  - The dual half is already described in the `phaseOneBudgetFactor` doc (Dual.swift:56–76). I saw the primal half described nowhere.
  - Both witnesses rely on this behaviour. A repair would turn them red at their "the rule fired" guards. On a true dual stall, rules 693 and 708 would then fire at the same check, so the 693 mutant would likely become equivalent.
- **`.always` ignores `suppressPerturbation`** at the dual method's start (Dual.swift:389), so `refine`'s dual pass is perturbed under `.always`.
- **The clean-up's limit ignores `cap` when the test hook is set.** This is from the review; I did not measure it again.
- **`CheckedDualBoundFindingTests.aDualFeasibleStopCarriesABoundUnderPerturbedCosts` now passes.** I left it unmoved, as the brief says. Its doc ("24 of the 25 stops … the cause is not looked into") is now stale; moving it is yours to do.
- **`BoundShiftFindingTests` (STB-07)** fails with the same 2 issues with and without this kit.

## What no test shows
- `conclude` with costs perturbed and no factors on a real run. It is shown only on hand-built pieces with `hasFactor = false`.
- `conclude` with costs perturbed under phase-1 pricing. No test of this cycle reaches the `!phase1Pricing` guard on the recomputation.
- The `.stopped` (stop signal) path of `conclude`. Only `.iterationLimit` is tested.
- Finding 4 through a full branch-and-bound solve. The test calls `secondRun` directly, with `context.warmStart = .incremental(...)`.
- **Rule 693 (the first dual rule) on a true stall without growth:** no test.
- **Rule 896 (primal) on a true stall:** none was found.
  - `.off` and `.onStall` take the same iterations on planted LPs, random assignments of order 30 and 50, near ties of order 30 and 50, and integer costs.
  - Random assignment of order 100: 711 iterations under both.
  - Random assignment of order 140: 1,324 under `.off` against 1,293 under `.onStall`. The difference appears only past iteration 1,000, where the NaN firing acts; it is not shown to be a true stall.
- Which dual rule answers seeds 354, 478 and 1356. Not measured.
- The time the finding 2 repair costs. It was counted, not timed.
- The new sentences of the `.always` doc (item 5). No test from this cycle.
