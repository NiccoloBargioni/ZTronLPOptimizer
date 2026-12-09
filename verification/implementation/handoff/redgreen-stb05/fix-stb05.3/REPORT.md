*Saved by the orchestrating session from the fix agent's final message.*

---

# Fix cycle for the review of STB-05.3 (the run of dual phase 1 and its verdict): REPORT

The defect is repaired, both test gaps are closed, and the wording is corrected. The value finding is now a demonstration in the new suite. Final state: `ZTronLPSimplexTests` runs 286 tests and fails only in the four older finding suites.

Two things to know before applying:
- **`tests.patch` does not compile on its own.** The rewritten `theVerdictIsTakenOnTheTrueCosts` uses the new fault hook `faults.costPerturbationAfter`, so apply both patches before the red run. My red record from the scratch copy is the evidence of red.
- **The checkout changed under me.** Another kit is landing (details under "Beyond the brief"). Both patches still dry-run cleanly with `patch -p1 -E --dry-run`. I did not build or test the combined state.

**Where things are**
- Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.3/` (`tests.patch`, `sources.patch`, `base/`, `records/`).
- Scratch copy: `/private/tmp/claude-501/s/550132051203/scratchpad/pkg3`, synced from the checkout before I started.
- The checkout was not touched.

## Findings

| # | Finding | Kind | What I did | Test(s), file | Red record | Green record | Lean |
|---|---|---|---|---|---|---|---|
| 1 | The subproblem is solved on costs the caller perturbed; the verdict is taken on the true costs | defect (low) | **Repaired** with the reviewer's change: `if costsPerturbed { cost = trueCost; costsPerturbed = false }` now runs at entry too, before the first duals. The exit restoration stays. **Fault hook added**: `SimplexFaultInjection.costPerturbationAfter: Int? = nil`. **One existing test rewritten**, because it asserted the defect (old and new forms below). | new `PhaseOneRunTests.aCallersPerturbationIsTakenOffBeforeTheSubproblem` (`PhaseOneRunTests.swift`); rewritten `DualPhaseOneTests.theVerdictIsTakenOnTheTrueCosts` | `records/item1-callers-perturbation-red.txt`: `.dualInfeasible after 0 iterations`, d = (−1, 2, 0) | `records/green.txt`; `records/hook-before-repair.txt` (rewritten test green with the hook, before the repair) | none needed |
| 2 | An `.infeasible` end read "like optimal" is untested | test gap | **Gap closed.** The mutant `return ended == .optimal && …` passes the old tests and fails the new one. | `PhaseOneRunTests.anInfeasibleEndOnADualFeasibleBasisIsDualFeasible` | mutant X3: `records/mutant-X3.txt` | `records/green.txt` | none |
| 3 | The count and the limit are tested only from 0 | test gap | **Gap closed.** All three of the review's mutants pass the old tests and fail the new ones (X4, X5, X6). | `PhaseOneRunTests.phaseOneCountsOnlyItsOwnIterations` | `records/mutant-X4.txt` to `records/mutant-X6.txt` | `records/green.txt` | none |
| 4 | Doc of `.iterationLimit`, of the parameter, and of the function head | wording | **Three sentences corrected** (texts below the table) | covered by the gap tests and 6a | none | none | none |
| 5 | "No value above 1,000 during the run" | the step's own finding, settled | **Moved and renamed** to `demonstration_basicValuesPassTheFreeBoxDuringTheRun`; `PhaseOneValuesFindingTests.swift` deleted. It asserts `above >= 1 && largest < 1e5`. My baseline run measured 18 of 20 runs above 1,000, largest 9219.048 (`records/baseline.txt`). | `PhaseOneRunTests.demonstration_basicValuesPassTheFreeBoxDuringTheRun` | none (now green) | `records/green.txt` | none |
| 6a | A caller already at or past the limit gets `.iterationLimit` after zero pivots | found sound, no test | **Green test** with 5 and 9 iterations made before the call and limit 5. It expects `.iterationLimit`, iterations unchanged, nothing counted, the same `head`, the boxes off and `hasFactor`. The planted 7s in d are replaced by fresh d (within 1e-12 of a new factorization). | `PhaseOneRunTests.aCallerAtTheLimitGetsTheLimitAfterNoPivot` | none | `records/green.txt` | none |
| 6b | `<` instead of `<=` in the verdict | equivalent mutant | **Run; survives** all 39 tests (X7) | none | `records/mutant-X7.txt` | none | none |
| 6c | The entry `refactorize` guard and the entry `computeDualsAsync` | near-equivalent mutants | **Run; both survive** all 39 tests (X8, X9). No test calls the function on an engine without factors. | none | `records/mutant-X8.txt`, `records/mutant-X9.txt` | none | none |
| 7a | For the owner: a dual-feasible basis reached on the last allowed pivot is reported as the limit | demonstration only | On the finite example, limit 1 gives `.iterationLimit` after 1 iteration, and the flips then leave nothing. The control with limit 2 gives `.dualFeasible` after 1. No repair. | `PhaseOneRunTests.demonstration_aDualFeasibleBasisOnTheLastAllowedPivotIsReportedAsTheLimit` | none | `records/green.txt` | none |
| 7b | For the owner: the subproblem's iterations are reported to a listener as phase 2 | demonstration only | It could be observed in a few lines: an `EventSink` on an `AsyncStream`, with `iterations = 100` preset, because the engine reports every 100th iteration. Exactly one event comes out, `.simplexIteration(iteration: 100, …, phase: 2)`, while `phase1Iterations` counts 1. No repair. | `PhaseOneRunTests.demonstration_theSubproblemsIterationsAreReportedAsPhaseTwo` | none | `records/green.txt` | none |

**Item 1, the fault hook.** I found no real model that stalls cheaply: a stall needs 1,000 iterations without progress under `.onStall`. So I used the authorized hook, kept to 5 code lines in `runDual`: `let started = iterations`, and after `iterations += 1`: `if faults.costPerturbationAfter == iterations - started { faults.costPerturbationAfter = nil; perturbCosts() }`. It fires once and is off by default.

**Item 1, the rewritten `theVerdictIsTakenOnTheTrueCosts`:**
- *Old form:* the finite example with `cost[0] = 1` and `costsPerturbed = true` planted at entry. It expected `.dualInfeasible`, `!costsPerturbed`, `cost == trueCost` and `d == [-1, 2, 0]`. With the repair, that same plant now gives `.dualFeasible` after one pivot, which is exactly what the new red test checks.
- *New form:* the finite example plus a free column f with cost 0 and no entries, with `faults.costPerturbationAfter = 1`.
  - Control: `runDual` under the boxes ends `.optimal` with `costsPerturbed` set and d_f > 1e-7.
  - Phase 1: `.dualFeasible`, 1 iteration, `!costsPerturbed`, `cost == trueCost`, `d == [0, 1, 0, -1]`.
- It fails when the exit restoration is dropped (mutant X1): `.dualInfeasible after 1`, with d_f = 6.68e-7 (`records/mutant-X1.txt`). It passes with the restoration in place.

**Item 4, the corrected sentences:**
- `.iterationLimit`: the engine's running `iterations`, those made before the call included, reached the limit, after no pivot if it was already there. The basis is the one the run stopped on, unless a refused update was followed by a refactorization that repaired the basis (`repairBasis` or the slack basis).
- Parameter: `iterationLimit` is compared with the running `iterations`. It is the count at which the run stops, not a budget for this call.
- Function head: a perturbation or shift of the costs that the caller left is taken off first, so the subproblem is solved on the true costs, the costs its verdict is taken on.

## Files changed or created
- `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`:
  - in `runDualPhaseOne`, the 4-line entry restoration (the repair);
  - the doc of `.iterationLimit` and of the function head, plus a new paragraph on `iterationLimit`;
  - in `runDual`, the hook (1 + 4 lines).
- `Sources/ZTronLPSimplex/SimplexEngine.swift`: `SimplexFaultInjection.costPerturbationAfter` (3 doc lines and 1 declaration).
- `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`: only `theVerdictIsTakenOnTheTrueCosts`, a hunk in the middle of the file. The end of the file is untouched.
- `Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift`: new suite `PhaseOneRunTests` with 7 tests and private copies of `fiveKinds`, `finiteExample` and `engine(on:)`. It calls `DualPhaseOneTests.family`, `strategy(scaled:)` and `steppedSubproblem` as the finding test did.
- `Tests/ZTronLPSimplexTests/PhaseOneValuesFindingTests.swift`: deleted. **Apply with `patch -p1 -E`.** Both patches applied this way to a copy of base give exactly the scratch tree.
- Kit only: `records/mutate.py` and the records.

## Commands and counts (scratch copy)
- **Baseline, before any edit:** `swift test --filter ZTronLPSimplexTests` gave 280 tests in 47 suites, 121 issues including 89 known.
  - Failing suites (issues): CheckedDualBoundFinding (13), LargeTermRowFinding (8), ResidualRefinementFinding (7), RoundingFloorWarningFinding (3), PhaseOneValuesFinding (1: "18 of the 20 runs pass 1,000; the largest value is 9219.048452715735").
  - Record: `records/baseline.txt`.
- **Red, tests only** (base sources, new file added, finding file deleted, `DualPhaseOneTests.swift` not yet changed): `swift test --filter PhaseOneRunTests` gave 7 tests, 1 failing: `aCallersPerturbationIsTakenOffBeforeTheSubproblem`, 2 issues at lines 56 and 58.
- **Hook in, test rewritten, repair not yet in:** `swift test --filter 'DualPhaseOneTests|PhaseOneRunTests'` gave 28 tests; only the item-1 red test fails, and the rewritten test passes.
- **Green, final:** `swift test --filter 'DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests'` gave 39 of 39 passing, with no warnings.
- **Mutants:** `python3 -I records/mutate.py <pkg3> <records>`: 9 runs of the same three-suite filter, each restored byte for byte (sha256 checked).
  - X1 (exit restoration dropped): killed only by the rewritten `theVerdictIsTakenOnTheTrueCosts`.
  - X2 (the repair dropped): killed only by `aCallersPerturbationIsTakenOffBeforeTheSubproblem`.
  - X3 to X6: killed only by the new tests.
  - X7, X8, X9: survive.
  - Details in `records/mutants.tsv`.
- **Target:** `swift test --filter ZTronLPSimplexTests` gave 286 tests in 47 suites, 120 issues including 89 known. It fails only in CheckedDualBoundFinding (13), LargeTermRowFinding (8), ResidualRefinementFinding (7) and RoundingFloorWarningFinding (3). Record: `records/target-simplex.txt`.
- **Warnings-as-errors build, run last:** `swift build --build-tests -Xswiftc -warnings-as-errors` exits 0 with no warning or error lines. Record: `records/werror.txt`.
- **Dry runs in the checkout:** `patch -p1 -E --dry-run < tests.patch` and the same for `sources.patch` both exit 0.

## Lean
None. The repair needs no claim beyond `phase_one_objective_zero_iff_dual_feasible`: the subproblem is now solved on the costs the verdict is taken on.

## What a healthy case pays
- **Repair:** one Bool read at entry when the costs are not perturbed. Nothing is refused.
- **Hook:** one subtraction and one `Int?` comparison per dual pivot, and nothing else while it is off.
- Nothing in `Sources` calls `runDualPhaseOne` yet, and the hook is off by default, so the behaviour of the dependent targets is unchanged. For that reason I ran only `ZTronLPSimplexTests`.

## Beyond the brief (list only, no repair)
- **The checkout drifted during the cycle; another kit appears to be landing.**
  - Changed since my sync: `CompiledLP.swift`, `FarkasCertificate.swift`, `Simplex.swift`, `SimplexEngine+Driver.swift`, `SimplexEngine.swift`, and the tests `ViolationTests`, `CrossoverRefinementTests`, `NonConvergenceTests`, `RefinementBasisSwapTests`, `RefinementTests` and `RoundingFloorWarningTests`.
  - `RoundingFloorWarningFindingTests.swift` was deleted.
  - A stray `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift.orig` now sits in the checkout.
  - The only file both kits touch is `SimplexEngine.swift`. Each adds a different property to `SimplexFaultInjection`, in different hunks.
- The mutant X4 also fails `demonstration_theSubproblemsIterationsAreReportedAsPhaseTwo`, through its count.
- The 7b demonstration depends on the engine reporting every 100th iteration.
- With the hook on, `perturbCosts` draws from the engine's random stream. That stays deterministic per engine.

## What no test shows
- A real stall's perturbation inside phase 1; the hook plants one after a single pivot.
- A caller's perturbation reaching the function through a real path. That needs STB-05.5, which wires the function in.
- The tail `refactorize` repairing the basis after a refused update, the case the new `.iterationLimit` doc names.
- That X8 and X9 are only near-equivalent: no test reaches the function with `!hasFactor`, or where the entry d decides a placement within ±1e-7.
- The values inside `runDualPhaseOne`'s own run. The demonstration reads them through the one-pivot-at-a-time seam.
- The dependent targets (interior point, branch and bound, optimizer, integration) with this kit.
- The combined state of this kit with the other kit now landing in the checkout.
