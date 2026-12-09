*Saved by the orchestrating session from the author's final message.*

---

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.6/`

It holds `edit.py`, `DualPhaseOneTests.append.swift`, `DualPhaseOneTests.replaced.swift`, `DualPhaseOneTests.old.swift`, `baseline.txt`, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt` and logs in `logs/`. There is no `REPORT.md` on disk; the text below is it.

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok`, and the checkout was not touched. It has not changed since my sync of 04:20:23 (manifest in `logs/`). Replayed on pristine copies, the kit gives the same bytes as the scratch final state.

# STB-05.6 — the fallback, its warning, the hook

## Built

9 lines of code.
- **`SimplexEngine.swift` 38-41:** `package var phaseOneIterationLimit: Int? = nil` in `SimplexFaultInjection`, after `refinementIterationLimit`, so not the last property.
- **`SimplexEngine+Driver.swift`, `runDualFromAnyStart`:** the limit of phase 1 at 1157-1161, the fallback's condition and warning at 1166-1170, the doc at 1134-1140.
- **Tests:** three appended to `DualPhaseOneTests.swift` (lines 760-858), and one replaced in place (line 728).

**One test of STB-05.5 is replaced, not kept.** `theIterationLimitKeepsTheBigBoxes` asserted the interim behaviour at a spent cap (one install), which this step changes. `aSpentCapDoesNotFallBack` takes its place. Its anchor is the whole old test (`DualPhaseOneTests.old.swift`); if the STB-05.5 fix cycle touches that test, `check` will say so.

## Decisions

1. **The hook enters as `min(cap, iterations + hook)`.** `nil` is the run's cap, as STB-05.5 built it. A negative hook reads as 0, and the sum cannot overflow.
2. **A run whose cap is spent does not fall back and does not warn;** the start returns `.iterationLimit`.
   - *Other reading,* the row's literal words: always install and warn. The warning would then say "continuing" on a run that stops, after an install and a removal that make no pivot.
   - *What follows:* with the hook at `nil`, which is every real run, the ±1e6 boxes are never installed. The fallback and its warning are reachable only through the hook. §4.5's sentence about the fallback describes something only a test reaches, unless the subproblem gets a limit of its own (a named constant, as in my STB-05.5 report).
3. **The warning comes once per run,** however often the run falls back: it is given only before the run's first install.
4. **Order at the fallback.** The phase-1 boxes are off before `installArtificialBounds` (`runDualPhaseOne` removes them before it returns). After every fallback run the tests assert both flags down and the true bounds in place.
5. **The stub** is the hook declared and not read.

## Tests (`swift test --filter DualPhaseOneTests`: 29 tests, 1 suite)

All four are red against the stub (109 issues).

| Test | Against the stub | Shows |
|---|---|---|
| `theFallbackStillSolves` (the row's) | red, 80 | hook 0 and hook 1, as `Simplex(.dual)` and without presolve, on the family (80 runs): optimal, optimum to 1e-9, the warning exactly once, 1 install, no box left |
| `theFallbackIsTheStartBeforePhaseOne` | red, 25 | with the hook at 0, against the old start made from the engine's pieces (flips, ±1e6 boxes, dual, removal, primal): same status, same iterations, same basis, values within 1e-12, on all 20 LPs |
| `aSpentCapDoesNotFallBack` | red, 3 (one install each) | 7 iterations behind, cap 8, hook `nil`, 1 and 5: `.iterationLimit`, `iterations == 8`, one phase-1 iteration, 0 installs, no warning, true bounds |
| `theWarningComesOncePerRun` | red, 1 | two starts on one engine without a new run: 2 installs, 1 warning; the next run with the hook off has 0 installs and no warning |

## The differential check against the start before STB-05.5

I made a record on the tree with STB-05.5's wiring taken out: the family's 40 runs (20 LPs, with and without presolve) through `run`. With the hook at 0 on the final state, the 40 runs are the same line for line: status, iteration count, objective to the last digit, one install. Both files are in `logs/` (`start-before-stb05.5.txt`, `fallback-with-the-hook-at-0.txt`).

No iteration counts are written into the suite. The in-suite test rebuilds the old start from pieces, so both sides move together when pivoting rules change.

One measurement on the way: the old start takes 326 iterations in those 40 runs; the start through phase 1 takes 335.

## Numbers

| Target | Baseline | Final state |
|---|---|---|
| `ZTronLPSimplexTests` | 307 tests, 111 issues (89 known); failing: `LargeTermRowFindingTests`, `ResidualRefinementTests`, `CheckedDualBoundFindingTests` | 310 tests, the same issues line for line |
| `ZTronLPBranchAndBoundTests` | 232 tests, passed, 28 known issues | the same |
| `ZTronLPInteriorPointTests` | 84 tests, passed, 8 known issues | the same |
| `ZTronLPIntegrationTests` | 23 tests, passed, 14 known issues | the same |

No test changes its result in any of the four targets. `swift build --build-tests -Xswiftc -warnings-as-errors`: `Build complete!`, no warning.

| Command (scratch copy, each with its build) | Seconds |
|---|---|
| the four baselines | 176.4, 37.0, 33.6, 18.0 |
| `swift test --filter DualPhaseOneTests` after `tests` + `stub` (red) | 24.3 |
| the same after `final` (green, 29 of 29) | 7.6 |
| the four targets on the final state | 41.4, 34.3, 24.4, 13.9 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 100.8 |

## What no test shows

- A fallback in a real run: none can happen with the hook at `nil`.
- A hook limit that ends phase 1 after a stall's perturbation.
- Two fallbacks inside one `run`: the once-per-run test calls the start twice directly.
