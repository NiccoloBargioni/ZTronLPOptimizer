*Saved by the orchestrating session from the author's final message.*

---

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.4/`

It holds `edit.py`, `DualPhaseOneTests.append.swift`, `baseline.txt`, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt` and logs in `logs/` (among them `numbers.txt`, the values behind the tests for both engines). There is no `REPORT.md` on disk; the text below is it.

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok`, and the checkout was not touched. Replayed on pristine copies, the kit gives the same bytes as the scratch final state.

# STB-05.4 — the `.dualInfeasible` result on a primal-unbounded LP

## Built

- **No source code.** `edit.py stub` and `final` change nothing.
- **Tests:** three, appended at the end of `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift` as `extension DualPhaseOneTests` (lines 542-616, 51 lines of code).
- **Two cases in every test:** the row's model on an engine without scaling, and the same model with y in sixteenths (x − 16·y ≤ 1) on an engine with the default scaling. That engine does scale: column factors (4, 0.25), row factor 0.25.

## Decisions

1. **The scaled case uses a rewritten model, not the row's.** The row's own coefficients are ±1, and the default scaling leaves them as they are (all factors 1).
2. **"The subproblem solved to optimality" is shown on the engine's pieces.** `installPhaseOneBounds` and `runDual` are run on a second engine, since `runDualPhaseOne` returns with the boxes off. The link to the function is the number of pivots (1 and 1).
3. **The primal hand-over is two calls on the engine after `runDualPhaseOne`:** `runPrimal`, then `unboundedIsVerified` on the outcome, with `given` set to the model as `Simplex` sets it. Nothing goes through `Simplex` or `run`.

## Tests (`swift test --filter DualPhaseOneTests`: 21 tests, 1 suite)

The red run is the rehearsal you asked for: I put the body of STB-05.3's stub (`.iterationLimit`) back into `runDualPhaseOne` in the scratch copy, ran the filter, and restored the file byte for byte (`cmp` against the checkout).

| Test | Against STB-05.3's stub | Shows |
|---|---|---|
| `anUnboundedLPIsDualInfeasible` (the row's) | red, 2 (the result, once per case; the bound lines are guards) | `.dualInfeasible`, flag down, working bounds equal to the true ones and to the problem's |
| `theResultRestsOnTheSubproblemsOptimum` | red, 2 (the pivot count; the lines on the subproblem do not call the function and are guards) | the dual method under the boxes ends `.optimal` on a point inside every box with a negative objective; on the row's model that is (1, 1, 0) with −1 (`spec_example_subproblem_minimum`); the function's run has the same number of pivots |
| `thePrimalMethodDecidesFromTheBasisHandedOn` | red, 2 (result and basis; the primal lines are guards, since the all-logical basis is unbounded too) | the basis handed on has y basic; `runPrimal` says `.unbounded`; the ray passes `unboundedIsVerified` |

Under the stub, the five tests of STB-05.3 that call the function are red as well (53 issues in all).

## The numbers (`logs/numbers.txt`)

| | Row's model, no scaling | Sixteenths, scaled |
|---|---|---|
| Subproblem's end | `.optimal`, 1 pivot, (1, 1, 0), objective −1 | `.optimal`, 1 pivot, (1, 1, 0) in scaled space, objective −4 |
| Basis handed on | y basic at −1, x at 0, the row at 1; d = (−1, 0, 0) | y basic at −0.25; d = (−4, 0, 0) |
| Primal method | `.unbounded` after 1 more iteration | `.unbounded` after 1 more iteration |
| Ray (unscaled) | (1, 1), verified | (4, 0.25), verified |

The basis handed on is primal infeasible in both cases (by 1 and by 0.25), so the primal method starts in its own phase 1.

## Findings

None in the code.

**A note for STB-05.5:** on the row's model the all-logical basis is primal feasible (infeasibility 0, dual infeasibility 1). `runDualFromAnyStart` as it stands hands such a start to the primal method at `SimplexEngine+Driver.swift:1065-1066`, before the line where the boxes go on. Through `Simplex(.dual)` this LP therefore answers `.unbounded` without passing through `runDualPhaseOne`, unless STB-05.5 changes that order. A start that is primal infeasible would be needed to exercise the hand-over there; the same model with the extra row x + y ≥ 1 should do it, but I have not built or run that variant.

## Numbers

- **Baseline** (checkout with STB-05.3): 277 tests, 47 suites, 121 issues (89 known); the four suites that fail on purpose and `PhaseOneValuesFindingTests`.
- **Final state:** 280 tests, 47 suites, 121 issues (89 known); the same five suites, with the same recorded issues line for line.
- **A console artifact:** two per-test summary lines of `LargeTermRowFindingTests` are in the target log and absent from the baseline log, although the baseline has their issues. Both logs print fewer result lines than they have tests.
- **`swift build --build-tests -Xswiftc -warnings-as-errors`:** `Build complete!`, no warning.

| Command (scratch copy, each with its build) | Seconds |
|---|---|
| `swift test --filter ZTronLPSimplexTests` (baseline) | 31.4 |
| `swift test --filter DualPhaseOneTests` with the stub's body back (red) | 10.4 |
| `swift test --filter DualPhaseOneTests` on the restored source (green, 21 of 21) | 7.1 |
| `swift test --filter ZTronLPSimplexTests` (final state) | 53.7 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 58.1 |

## What no test shows

- The wired path: nothing in `Sources` calls `runDualPhaseOne` yet.
- An unbounded LP whose all-logical basis is primal infeasible.
- Only `ZTronLPSimplexTests` was run.
