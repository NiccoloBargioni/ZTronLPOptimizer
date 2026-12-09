*Saved by the orchestrating session from the author's final message.*

---

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.5/`

It holds `edit.py`, `DualPhaseOneTests.append.swift`, `baseline.txt`, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt` and logs in `logs/`. There is no `REPORT.md` on disk; the text below is it.

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok` on the checkout as it is now, and the checkout was not touched. Replayed on pristine copies, the kit gives the same bytes as the scratch final state.

# STB-05.5 — phase 1 in `runDualFromAnyStart`; `artificialBoundInstalls`

## Two tests of STB-04 change their result with this step

- `ResidualRefinementTests.demonstration_readAsASumTheRowsWordsHoldOnOrders6To14` now **fails** (`RefinementTests.swift:848`, `aboveTheMaximum > 0`).
- `ResidualRefinementFindingTests.aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` now **passes**.

Both rest on one run, Hilbert order 13 with free columns under the dual method, which was the finding's only witness:

| | Before (±1e6 boxes) | After (phase 1) |
|---|---|---|
| Iterations | 26 | 25, all in phase 1 |
| Objective | 17.531434988114512 | 17.531434988096994 |
| Row violation with the pass | 6.49147e-13 | 9.98246e-12 |
| Row violation without the pass | 6.49036e-13 | 9.98246e-12 |

The other 15 runs that keep their basis have the same iterations, objective and violations to the last digit (`logs/hilbert-old-wiring.txt`, `logs/hilbert-final.txt`). The file is STB-04's, so I did not touch it: the demonstration needs another witness or its last line dropped.

No other test differs in the four targets.

## The tree the numbers are on

The checkout changed three times while I worked (03:39, about 03:55, 04:05), and I synced again each time.
- The row's filter, the simplex target and the standing build are on the sync of 04:09:51, which is the checkout as it is now.
- The other three targets are on the sync of 03:57:42. Since then only `DualPhaseOneTests.swift` and `PhaseOneRunTests.swift` changed (manifests in `logs/`).
- The earlier runs, with the same two changes each time, are in `logs/snapshot-0346` and `logs/snapshot-0357`.

## Built

13 lines of code, no new file.
- **`SimplexEngine+Driver.swift`:** the call of phase 1 at 1151-1161, the doc of `runDualFromAnyStart` at 1127-1137, the counter set to 0 in `run` at 445.
- **`SimplexEngine.swift` 224-226:** `package var artificialBoundInstalls = 0`, among the counters, not the last property.
- **`SimplexEngine+Dual.swift`:** line 101 counts in `installArtificialBounds`; lines 14-17 are the file's header comment, which described the ±1e6 boxes as phase 1.
- **Tests:** five, appended at the end of `DualPhaseOneTests.swift` (lines 629-757, 86 lines of code).

## Decisions, by your points

1. **The limit is the run's `cap`, absolute.**
   - The rows give phase 1 no limit of its own: §4.9 names none and STB-05.6's hook is `Int?`.
   - Outside the hook the fallback is therefore worth nothing. `.iterationLimit` means the cap is spent, the ±1e6 run gets no iteration, and the start ends at the limit after an install and a removal (tested).
   - The other reading, `min(cap, iterations + budget)`, needs a named constant and a §4.9 entry; then a subproblem that stalls would hand over with iterations left.
2. **Flags at the call site.**
   - `artificialBounds` is always down there: every normal path of this function removes the boxes before it returns, and every thrown path ends in `restoreTrueData` before another pass.
   - `boundsPerturbed` was not guaranteed: a face pass that ends non-optimal in the primal method keeps its perturbation, and `drive` returns before removing it. One line now takes it off before the call (`if boundsPerturbed { removeBoundPerturbation() }`), tested.
3. **The three results.** `.dualFeasible` goes on with `runDual(cap, cutoff)`. `.dualInfeasible` goes to `runPrimal(cap)`. `.iterationLimit` is a `break` into the old lines, which are untouched: STB-05.6 replaces that case.
4. **What stays:** the flips first, and the hand-over of a primal feasible start to the primal method.
5. **The counter** is an instance property, counted inside `installArtificialBounds` and set to 0 with the run's other counters. No public record carries it, so the row's test runs an engine prepared as `Simplex.solve` prepares it (relaxed, presolved if asked, scaled, `given` set), the way `RefinementTests`' `solve` does.
6. **`removeArtificialBounds`, the cost restoration and the "infeasible inside the box" branch** all stay as they were, reachable only after `.iterationLimit`.
7. **The stub** is the counter in working order with the start unchanged, so "red" shows the old start installing the boxes.
8. **"To 1e-9"** is read relative to 1 + |optimum|. Measured: 9.1e-13 absolute, 9.9e-16 relative (`logs/optima.txt`).
9. **The row's sentence on the STB-05.4 LP** is asserted as worded, through `Simplex(.dual).solve`. It does not pass through phase 1; the hand-over is tested on two other models.

## Tests (`swift test --filter DualPhaseOneTests`: 26 tests, 1 suite)

All five are red against the stub (65 issues).

| Test | Against the stub | Shows |
|---|---|---|
| `phaseOneReplacesTheBigBoxes` (the row's) | red, 40: each of the 40 runs installs the boxes once | the family as `Simplex(.dual)` and without presolve: optimal, optimum to 1e-9, 0 installs; the STB-05.4 LP answers `.unbounded` |
| `anUnboundedLPGoesThroughPhaseOneToThePrimalMethod` | red, 2 (installs 1) | two unbounded LPs whose all-logical basis is neither primal feasible nor dual feasible after flips: x − y ≤ 1 with x + y ≥ 1 (basis handed on primal feasible), and with a column z and the row z ≥ 1 (handed on primal infeasible). Phase 1 says `.dualInfeasible`; the run answers `.unbounded` with 0 installs and phase-1 iterations; the ray passes `rayCheck` on the model |
| `theDualMethodGoesOnWithTheRunsCutoff` | red, 20 (`.optimal`) | on each family LP a cutoff 1 under the optimum ends the run as `.cutoff` |
| `theIterationLimitKeepsTheBigBoxes` | red, 2 | with 7 iterations behind it and a cap of 8: `.iterationLimit`, 1 install, `iterations == 8`, 1 phase-1 iteration, true bounds; the next run of the same engine has 0 installs and the optimum |
| `aBoundPerturbationIsTakenOffBeforePhaseOne` | red, 1 | after `perturbBounds`, `runDualFromAnyStart` ends optimal with the flag down, true bounds, 0 installs |

On the family, 99 of 163 iterations are phase-1 iterations with presolve and 107 of 172 without.

## Numbers

| Target | Baseline | Final state |
|---|---|---|
| `ZTronLPSimplexTests` | 302 tests, 111 issues (89 known); failing: `LargeTermRowFindingTests`, `ResidualRefinementFindingTests`, `CheckedDualBoundFindingTests` | 307 tests, 111 issues (89 known); failing: `LargeTermRowFindingTests`, `ResidualRefinementTests`, `CheckedDualBoundFindingTests` |
| `ZTronLPBranchAndBoundTests` | 232 tests, passed, 28 known issues | the same, issue for issue |
| `ZTronLPInteriorPointTests` | 84 tests, passed, 8 known issues | the same |
| `ZTronLPIntegrationTests` | 23 tests, passed, 14 known issues | the same |

`swift build --build-tests -Xswiftc -warnings-as-errors`: `Build complete!`, no warning.

| Command (scratch copy, each with its build) | Seconds |
|---|---|
| the four baselines | 85.6, 25.3, 24.5, 10.2 |
| `swift test --filter DualPhaseOneTests` after `tests` + `stub` (red) | 73.4 |
| the same after `final` (green, 26 of 26) | 41.9 |
| the four targets on the final state | 52.8, 35.1, 42.5, 25.6 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 133.6 |

## What no test shows

- A cap spent inside phase 1 in a whole `Simplex` solve: the test presets `iterations` and calls the start.
- A face pass that really leaves a bound perturbation: the state is planted.
- A stall inside phase 1.
- `.incremental` starts and the release corpus, which are STB-05.7's.

## For STB-05.6

The hook should enter as `min(cap, iterations + hook)`. With a spent cap the fallback installs the boxes for nothing, and the warning "continuing with artificial bounds" would sit on a run that cannot continue.
