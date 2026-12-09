*Saved by the orchestrating session from the author's final message.*

---

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-05.3/`

It holds `edit.py`, `DualPhaseOneTests.append.swift`, `PhaseOneValuesFindingTests.swift`, `baseline.txt`, `red.txt`, `green.txt`, `target.txt`, `warnings-as-errors.txt` and logs in `logs/` (among them `stepped-beside-the-run.txt`, the measurement per LP). There is no `REPORT.md` on disk; the text below is it.

`python3 -I edit.py /Users/admin/Documents/ZTronLPOptimizer check` says `check: ok`, and the checkout was not touched. Replayed on pristine copies, the kit gives the same bytes as the scratch final state.

The fix cycle of STB-05.1 landed in the checkout while I measured the first baseline. I synced again and measured it anew; everything below is on that tree. The doc lines 165-172 of STB-05.2 are not an anchor.

# STB-05.3 — `runDualPhaseOne(iterationLimit:gate:)`

## Built

All source edits are in `Sources/ZTronLPSimplex/SimplexEngine+Dual.swift`, 26 lines of code. It fits one step; no split.

- **`enum PhaseOneResult`** (`.dualFeasible`, `.dualInfeasible`, `.iterationLimit`), nested in the engine, lines 193-208.
- **`runDualPhaseOne`**, lines 210-248.
- **`runDual`, lines 289-290:** `.always` does not perturb at the start when `phaseOneBounds` is up.
- **Tests:** six, appended at the end of `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift` (lines 313-540, 164 lines of code), plus the finding's suite in a file of its own, `Tests/ZTronLPSimplexTests/PhaseOneValuesFindingTests.swift`.

## Decisions

1. **Order after the subproblem's run.** True costs back (if `costsPerturbed`); `refactorize` if the run left no factors; reduced costs of the true costs; boxes off; flips; x_B again if one flipped.
   - Costs and duals come before the verdict: otherwise a basis that is dual feasible only for perturbed costs is called `.dualFeasible` (`theVerdictIsTakenOnTheTrueCosts`).
   - The factor comes before the duals: `runDual` can return at the limit with a new basis and the old factors (`phaseOneRecomputesDualsOnAFactoredBasis`, the reviewer's test).
   - Duals come before the removal, not after as the row words it. The removal then places each boxed nonbasic by the sign of the d the verdict is measured with, and x_B is computed once.
   - I could not build a test that tells the row's order from this one: the only difference is a boxed nonbasic on the other bound, which the flips repair, so the verdict and the statuses after the flips are the same.
   - In this order no flip can be made, because the removal and the flips read the same d. The `computePrimals` after a flip is kept for the reviewer's trap and no test reaches it.
2. **What each end of the subproblem's `runDual` maps to.**

   | End | Result | Boxes |
   |---|---|---|
   | `.optimal` | by the flips on the true data: `.dualFeasible` if none is left, else `.dualInfeasible` | off |
   | `.infeasible` (an artifact: 0 lies in every box) | the same; `lastDualRay` is dropped | off |
   | `.iterationLimit` | `.iterationLimit`, even if the basis happens to be dual feasible | off |
   | a thrown stop or failure | thrown on | left on, for `conclude`/`restoreTrueData` |

   The engine is on true costs, true bounds, a factored basis and its own x and d on every normal return.
3. **The verdict is the flips test, not the objective.** `.dualInfeasible` says only that this basis is not dual feasible. The doc says what follows in exact arithmetic when the run ended at the subproblem's optimum (`negative_value_refutes_dual_feasibility`, `improving_recession_direction`) and that nothing here concludes it.
4. **`phase1Iterations`** is counted in a `defer`, so a run that is stopped or fails keeps its count.
5. **Perturbation.** Only the start is suppressed (one condition in `runDual`). A stall may still perturb under `.onStall`; the true costs are back before the duals are recomputed. Cost shifts cannot occur under the boxes according to the STB-05.2 review; I did not test that.
6. **The function computes the duals itself at entry** (and factors if needed), so it does not depend on what the caller left in `d`. That costs one extra pricing per phase 1.
7. **Not built: the event label.** `runDual` still reports the subproblem's iterations as `phase: 2`, as the ±1e6 run does today. The other reading is `phaseOneBounds ? 1 : 2`, one token; the row names the counter only.
8. **The measuring seam is the iteration limit of `runDual`; no production code.** A second engine installs the boxes and calls `runDual` one pivot at a time, and every value of every vertex is read.
   - Each call recomputes x and d, so it is a run of the same subproblem from the same start, not pivot for pivot the one inside `runDualPhaseOne`.
   - On 19 of the 20 LPs it has the same number of pivots and the same last basis. On one (seed 519, scaled) it takes 14 pivots where the function takes 12.

## The family and the measurement

- **Family:** `InstanceGenerator.constructedOptimum`, seeds 500 to 520 without 517 (its LP has no free column), 6-10 rows, 10-16 columns, free columns on, every fourth with ranged rows. The 9 LPs with odd index have a spread of four decades and run on an engine with the default scaling.
- **Result:** all 20 end `.dualFeasible` after 2 to 12 iterations, from all-logical bases with a dual infeasibility between 3.0 and 93.6.
- **Largest value during the stepped runs:** 9219.05 (seed 501, scaled engine); on the unscaled engines 6493.4 (seed 520). **18 of the 20 runs pass 1,000.**
- **What holds, and what the row's test asserts:** a nonbasic value is at most 1,000 at every vertex, and every value at the subproblem's optimum is too (measured: at most 1.28).

## Tests (`swift test --filter DualPhaseOneTests`: 18 tests, 1 suite)

All six new tests are red against the stub (48 issues); none is a guard.

| Test | Against the stub | Shows |
|---|---|---|
| `aFiniteLPGetsADualFeasibleBasis` (the row's) | red, 40 | each LP has a free and a lower-only column and a slack basis no flip repairs; `.dualFeasible`, `phase1Iterations > 0` and equal to `iterations`, boxes off, true costs; dual infeasibility ≤ 1e-7 on a fresh factorization; the two bounds of "what holds" above |
| `phaseOneRecomputesDualsOnAFactoredBasis` | red, 1 | a basis that refuses its first update, limit 1: `.iterationLimit`, one iteration counted, boxes off, `hasFactor`; d and x equal those of a fresh factorization to 1e-9 |
| `anInfeasibleSubproblemIsNotAVerdict` | red, 1 | min −y, 1e4·x + 5e-7·y ≤ 1, 0 ≤ x ≤ 1, y ≥ 0 (optimum −2e6): `runDual` under the boxes says `.infeasible` and leaves a ray (control); phase 1 says `.dualInfeasible`, no ray, boxes off |
| `aThrowLeavesTheBoxesToTheConclusion` | red, 4 | a raised stop flag, and three failed residual checks planted after the first pivot: the error is thrown on, the flag is up, the count is 0 and 1; `conclude` then restores the true bounds |
| `theVerdictIsTakenOnTheTrueCosts` | red, 1 | finite example with working costs (1, 2) and `costsPerturbed`: `.dualInfeasible`, costs true, d = (−1, 2, 0) |
| `theSubproblemIsNotPerturbedAtItsStart` | red, 1 | `.always`: a plain dual run perturbs (control); the run under the boxes does not |

## Finding

**The row's "no value above 1,000 in magnitude during the run" is false on its family.** `PhaseOneValuesFindingTests.noValueIsAbove1000DuringTheRun` fails with "18 of the 20 runs pass 1,000; the largest value is 9219.048452715735". The Lean file already refutes it as a theorem (`values_are_bounded_by_the_free_box_false`); a free column at ±1,000 times coefficients of 0.5 to 4 puts basic logicals in the thousands. The row needs amending to what holds; the test goes green once it does.

## Numbers

- **Baseline** (after the fix cycle): 264 tests, 46 suites, 120 issues (89 known); the four suites that fail on purpose.
- **Final state:** 271 tests, 47 suites, 121 issues (89 known); the same four and `PhaseOneValuesFindingTests` (1 issue). No other failing line differs.
- **`swift build --build-tests -Xswiftc -warnings-as-errors`:** `Build complete!`, no warning.

| Command (scratch copy, each with its build) | Seconds |
|---|---|
| `swift test --filter ZTronLPSimplexTests` (baseline) | 34.8 |
| `swift test --filter DualPhaseOneTests` after `tests` + `stub` (red) | 14.8 |
| `swift test --filter DualPhaseOneTests` after `final` (green, 18 of 18) | 9.4 |
| `swift test --filter ZTronLPSimplexTests` (final state) | 26.7 |
| `swift build --build-tests -Xswiftc -warnings-as-errors` | 86.3 |

## What no test shows

- Nothing in `Sources` calls the function yet.
- A stall's perturbation in a real run: the perturbed costs are planted at entry.
- `.iterationLimit` on a basis that is dual feasible, and a `refactorize` in the tail that repairs the basis.
- The values inside `runDualPhaseOne`'s own run on the one LP where the stepped run differs.
- Only `ZTronLPSimplexTests` was run.
