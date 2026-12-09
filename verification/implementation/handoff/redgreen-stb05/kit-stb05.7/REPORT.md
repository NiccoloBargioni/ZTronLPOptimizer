*Saved by the orchestrating session from the author's final message.*

---

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.7/`

It holds `edit.py`, `DualPhaseOneTests.append.swift`, `PhaseOneStallFindingTests.swift`, `baseline.txt`, `green.txt`, `red.txt` (the finding), `target.txt`, `warnings-as-errors.txt` and logs in `logs/`. There is no `REPORT.md` on disk; the text below is it.

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok` on the checkout as it is (05:17), and the checkout was not touched. The kit is test-only: `stub` and `final` change nothing.

# STB-05.7 — the corpus check

## Something fails; I stopped there and repaired nothing

The row's three commands do not see it; the netlib differential did.

**Model:** netlib `israel` (174 rows, 142 columns), dual method, no presolve, no scaling.

**What happens:** the dual method's run on the phase-1 subproblem stalls. Within its first 100 pivots the subproblem's objective is −1, and it stays there. The model has an optimum, so the subproblem's minimum is 0.

| Setting | Through phase 1 | The start before STB-05.5 (hook at 0) |
|---|---|---|
| `perturbation: .off`, cap 5,000 | `noSolution(stoppedBy: .iterationLimit)`, all 5,000 iterations in phase 1 | optimal, 228 iterations |
| `perturbation: .off`, phase 1 alone | still running after 20,000 iterations | — |
| `.onStall` (the default) | optimal, 1,499 iterations, 1,325 of them in phase 1 | optimal, 228 iterations |

- Under the default the stall ends only because the dual method perturbs its costs after 1,000 iterations without growth.
- Under `.off` nothing ends it: a configuration that was solved before STB-05.5 now ends at the iteration limit.
- The other 25 netlib runs with `.off` are optimal through phase 1 (`logs/netlib-perturbation-off.txt`).
- **Finding test:** `PhaseOneStallFindingTests.phaseOneEndsOnIsrael`, two cases (`.off`, `.onStall`), in a file of its own. With a cap of 600 the run should reach the optimum; it spends all 600 in phase 1. Its control, the fallback under the same cap, passes.

**It bears on two earlier decisions.** With the cap as phase 1's only limit (STB-05.5) and no fallback at a spent cap (STB-05.6), a stalled subproblem takes the whole run with it. A limit of phase 1's own, with the ±1e6 fallback behind it, would solve this case: the fallback needs 228 iterations.

## The three commands of the row

Run on the scratch copy synced at 05:03:50, which holds the fix cycle of STB-05.5's review, plus this kit.

| Command | Result |
|---|---|
| `swift test -c release --filter NetlibSimplexTests` | passed: 4 tests, 52 cases (the corpus is bundled with the test support target, so it is in the scratch copy) |
| `swift test --filter ZTronLPSimplexTests` | 328 tests, 112 issues (89 known). Failing: `LargeTermRowFindingTests`, `CheckedDualBoundFindingTests` (both in the baseline) and `PhaseOneStallFindingTests` (this step's finding) |
| `swift test --filter ZTronLPBranchAndBoundTests` | 234 tests, 29 issues (28 known). Failing: `RootPointLengthFindingTests`, which is in the baseline and not this group's |

Against the baselines on the same tree (325 and 234 tests) no line differs except this step's two new tests and its finding. `swift build --build-tests -Xswiftc -warnings-as-errors`: `Build complete!`, no warning.

An earlier release run on the sync of 04:44:17, before that fix cycle, also passed.

## The row's sentence in brackets, measured

**None of 2,273 node LPs enters phase 1 from its parent's basis.** None is dual infeasible after the flips, none has a phase-1 iteration, none installs the ±1e6 boxes.

- **Models (40):** 20 `InstanceGenerator.randomMILP` with the sizes, seeds and bounds the branch-and-bound tests use, and the 20 LPs of the STB-05.3 family with every column branched on, for node LPs with free and one-sided columns.
- **Nodes:** a depth-first branching on the first fractional column, at most 60 node LPs a model, each solved as branch and bound solves it (the dual method from `.incremental(parent:changes:)`). 1,809 are optimal and 464 infeasible.
- **"Enters phase 1"** is decided on the start itself, made as `runDualFromAnyStart` makes it, so an entry with no pivot would be counted too.
- **Where the test is:** in `DualPhaseOneTests`, the simplex target. A node LP is the engine call `Simplex.solveNode` makes, so the branch-and-bound target is not needed.
- **What the sentence should become:** "on the node LPs of the suite's models no `.incremental` start enters phase 1 (measured); the start does not look at the kind of warm start."

## The netlib differential

13 models, as `Simplex(.dual)` and without presolve and scaling: 26 runs each way.

- Both ways are optimal on every run. The largest relative error against the published optima is 1.3e-11 (the netlib tests allow 1e-6).
- 14 of the 26 runs reach phase 1.
- Iterations: 4,790 through phase 1 (2,075 of them in phase 1) against 3,357 through the fallback. Without `israel` unscaled it is 3,291 against 3,129.
- Phase 1 takes more iterations in 9 runs and fewer in 1.

These numbers were measured on the sync of 04:44:17 and again on that of 05:03:50; they are the same (`logs/measurements.txt`).

## Tests

The step has no code, so there is no stub to be red against.

| Test | State | Shows |
|---|---|---|
| `noNodeLPOfTheseModelsEntersPhaseOne` | green | the measurement above; named as a measurement |
| `netlibAgreesThroughPhaseOneAndThroughTheFallback` | green | status, optimum within 1e-6 both ways, 0 installs through phase 1, no box left after the fallback |
| `PhaseOneStallFindingTests.phaseOneEndsOnIsrael` | red on purpose, 2 issues | the stall on `israel` |

`swift test --filter DualPhaseOneTests`: 31 of 31.

## Trees

- First sync, 04:44:17: the checkout with STB-05.6 and its amendment. First release run, first measurements, the `.off` run over netlib.
- Final sync, 05:03:50: with the fix cycle of STB-05.5's review. Baselines, the three commands, the finding, the standing build, the measurements again.
- Since 05:03:50 the checkout changed in three files (the hook's doc comment in `SimplexEngine.swift`, `PhaseOneRunTests.swift`, `RefinementTests.swift`). I did not run again on that.

## Seconds

| Command (scratch copy, each with its build) | Seconds |
|---|---|
| `swift test -c release --filter NetlibSimplexTests` (cold release build) | 327.4 |
| the same on the final tree (release rebuild) | 292.2 |
| `swift test --filter ZTronLPSimplexTests`, baseline and final | 81.7, 52.4 |
| `swift test --filter ZTronLPBranchAndBoundTests`, baseline and final | 43.7, 64.6 |
| `swift test --filter DualPhaseOneTests` | 22.5 |
| `swift test --filter PhaseOneStallFindingTests` | 6.6 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 79.6 |

## What no test shows

- Why the subproblem stalls on `israel`: I measured the stall, not its cause.
- Node LPs of a real search: the walk branches without bounding, and with one engine.
- A node whose parent basis the factorization repairs: none occurred.
- Models beyond the 13 of netlib.
