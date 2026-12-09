# Review of STB-05.3 (the run of dual phase 1 and its verdict)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.3` (its paths under `tree/` are that snapshot's). Its two scripts are in `models/` beside this file.*

---

STB-05.3 review: 1 defect (low), 0 unsound claims, 2 test gaps, 1 wording. The step does what its row and §4.5 ask. The one exception is the row's sentence "no value above 1,000 during the run", which the author already holds in `PhaseOneValuesFindingTests` and which the Lean file refutes. I found no path that leaves the boxes on after a normal return, leaks a ray, or reads a stale factor.

Scripts I kept, both in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-3/work/`:
- `infeasible_end.py`: the ratio test on one-row LPs under the boxes, in doubles and exactly.
- `true_cost_run.py`: an exact trace of the finite example's subproblem run on its true costs.

Line numbers below are in `tree/Sources/ZTronLPSimplex/SimplexEngine+Dual.swift` ("Dual") and `tree/Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift` ("tests") unless another file is named.

## Findings

**1. Defect (low): the subproblem is solved on costs the caller perturbed; the verdict is then taken on the true costs.** Dual:237 and 241 price and run on `cost`. Only Dual:243-246 restores `trueCost`, after the run. The doc at Dual:219 names only "a stall inside the run".
- *Traced and computed* (`true_cost_run.py`), on the model `theVerdictIsTakenOnTheTrueCosts` itself plants (tests:513; finite example with `cost[0] = 1` and `costsPerturbed`):
  - The code makes 0 pivots and returns `.dualInfeasible`.
  - On the true costs the run makes one pivot: x enters and s leaves at its upper end; then d_s = −1 (at upper) and d_y = 1 (at lower). The result would be `.dualFeasible`.
- Reachable once STB-05.5 wires the function in: crossover's face pass can end non-optimal with perturbed costs, and `resetBoundsToProblem` does not restore costs (Driver:477-484). The main `drive` then calls `runDualFromAnyStart` with `costsPerturbed` up.
- Effect: a primal solve instead of phase 2. No wrong answer comes out.
- Test: `aCallersPerturbationIsTakenOffBeforeTheSubproblem` — the same model and plant; expect `.dualFeasible`, `iterations == 1`, `cost == trueCost`.
- Smallest repair: also do `if costsPerturbed { cost = trueCost; costsPerturbed = false }` before Dual:237, and keep the exit restoration for stalls. Cost to a healthy case: none. But `theVerdictIsTakenOnTheTrueCosts` then needs a seam that perturbs inside the run (e.g. a fault hook), because its entry plant would turn `.dualFeasible`.

**2. Test gap: reading an `.infeasible` end "like optimal" is untested.** Dual:227-229 and 250-253.
- This one-line mutant passes all 18 tests: line 253 → `return ended == .optimal && flips.remaining <= tol.dualFeasibility ? .dualFeasible : .dualInfeasible`.
- Why it survives: `anInfeasibleSubproblemIsNotAVerdict` asserts `.dualInfeasible`, which the mutant returns for any non-optimal end. Every other test ends `.optimal`.
- Test (*computed*, `infeasible_end.py`): `anInfeasibleEndOnADualFeasibleBasisIsDualFeasible`. Model: min 0, 1e8·b + 2e-3·f ≤ 1, b ∈ [0, 1], f free, all-logical basis.
  - Under the boxes f sits at −1000 (d = 0 ≥ 0), so s = −2, below its box [−1, 0].
  - The only candidate is f, with entry 2e-3. rowMax is 1e8, from b, which the boxes fix at [0, 0] and so cannot enter. pivotTol = 10, floor = 1e-2, so the run returns `.infeasible`.
  - After removal every d is 0, so the right result is `.dualFeasible`, with `lastDualRay == nil` and the boxes off.
- No code change needed.

**3. Test gap: the iteration count and the limit are only tested from 0.** Dual:239-241.
- Every test starts with `iterations == phase1Iterations == 0`, so three mutants pass all 18:
  - `defer { phase1Iterations += iterations }` (no `- start`);
  - `defer { phase1Iterations = iterations - start }`;
  - `runDual(iterationLimit: iterations + iterationLimit, …)` (the limit read as a budget).
- STB-05.5 will call the function with `iterations > 0` (after a face pass, `repeatUnbounded`, or `secondOpinion`).
- Test `phaseOneCountsOnlyItsOwnIterations`: on `fiveKinds`, preset `engine.iterations = 7` and `engine.phase1Iterations = 2`, then call with `iterationLimit: 8`. Expect `.iterationLimit`, `iterations == 8` and `phase1Iterations == 3`.

**4. Wording.** Dual:212 says ".iterationLimit: The basis is the one it stopped on". After an update the factorization refused, Dual:247 `refactorize` may repair the basis (`repairBasis` or `installSlackBasis`, SimplexEngine.swift:505-509), so the basis returned need not be that one. Also, neither doc says `iterationLimit` is compared with the engine's running `iterations`. Repair: say both.

## Found sound

**A. Every way out:**
- Normal returns:
  - `.optimal`, `.infeasible`, `.iterationLimit` each leave: true bounds; the flag down; `cost == trueCost` and `costsPerturbed` false; `hasFactor` true; x_B recomputed by the removal; d fresh on the true costs; the hash kept up by XOR; `lastDualRay` nil; `lastMethod = .dual`.
  - `.cutoff` cannot happen (cutoff nil). `.unbounded` cannot happen (`runDual` never returns it).
  - `.optimal` and `.infeasible` always come back with factors: the loop top refactors before Dual:378 and 436. Only `.iterationLimit` (Dual:313) can come back without factors.
- Throws:
  - The first `refactorize` (before the boxes and before the `defer`) leaves the boxes off and no count. It is effectively unreachable: the all-logical basis always factors.
  - `computeDualsAsync` does not throw.
  - A throw from `runDual` (stop or `EngineFailure`) leaves the boxes and flag up, maybe perturbed costs, the count kept by the `defer`, and no new ray. `run`'s catch → `conclude` → `restoreTrueData` copes; a branch-and-bound worker's next `run` resets the counters and calls `prepare`.
  - A throw from the second `refactorize` comes with true costs and no ray, and `conclude` copes the same way.
  - Between the second `refactorize` and the removal's `computePrimals` there is no throw point. This was the STB-05.2 review's trap.
- **B. The order:** the verdict is identical in the two orders. The removal of one-sided and free columns does not read d (`nonbasicStatus`), and the flips read the fresh d either way. Statuses and x can still differ for a true-boxed nonbasic whose fresh |d| ≤ 1e-7 and whose d in the run had the other sign: lower in the row's order, upper in the author's, and no flip in either; both are valid phase-2 starts. So the author's report sentence "the statuses after the flips are the same" holds only outside that band. The row's order would also break on `!hasFactor` after a refused update; the author's does not.
- `computePrimals` after a flip (Dual:252) is dead code: the removal places boxed columns by the same d the flips read. Confirmed: no input reaches it.
- **C.** A caller that has already used ≥ `iterationLimit` iterations gets `.iterationLimit` after zero pivots, with the boxes off, the basis factored and d fresh. That is sound.
- **D. State left for phase 2:**
  - The dual steepest-edge weights depend only on the basis, so they are right under the true bounds.
  - `runDual` clears the cycle history and resets the progress trackers. The taboo list is used only by the primal method.
  - `iterationsSinceResidualCheck` is reset by `refactorize`. The random stream is consumed only by a stall perturbation, so determinism holds.
  - `blandRemaining` and `fragilePivots` carry over into phase 2, as they do today within one `runDual`.
- **E.** `runDual` sets `lastDualRay` only just before it returns `.infeasible` (Dual:435), so Dual:242 is the only leak point and it is closed. `runDual` never sets a primal ray, and `makeOutcome` attaches one only to `.unbounded`.
- **F.** No cost shift can happen under the boxes: every nonbasic is boxed or fixed and never `.free`, so the flips repair first (Dual:325/330 shift nothing). Under `.always` nothing perturbs under the boxes; under `.onStall` a stall can (Dual:578, 593). The exit restoration is right for a perturbation made inside the run. For one the caller made, see finding 1.
- **G. Tolerances:**
  - `remaining` is either 0 or above the tolerance, so `<=` versus `<` is an equivalent mutant.
  - A lower-only column with d = −1e-9 after phase 1 gets `.dualFeasible`. Phase 2 then neither flips it nor shifts its cost (Dual:294, 615): an accepted start, with the same tolerance as Driver:1062.
  - The placement `d ≥ 0` with no tolerance matters only within ±1e-7.
- **H. The tests:**
  - Mutants that the tests kill:
    - the `defer` replaced by a count after the run (`aThrow…`, which expects a count of 1);
    - `.iterationLimit` returned before the removal (`phaseOneRecomputes…`, which checks the flag);
    - `lastDualRay = nil` dropped (`anInfeasible…`);
    - the cost restoration dropped (`theVerdict…`);
    - the second `refactorize` guard dropped (`phaseOneRecomputes…`);
    - the second `computeDualsAsync` dropped (`theVerdict…`, through its d);
    - `!phaseOneBounds` dropped from `runDual`'s start (`theSubproblemIsNotPerturbed…`).
  - The entry `refactorize` guard and the entry `computeDualsAsync` (Dual:236-237) also survive all 18 tests, but they are near-equivalent: `runDual`'s own start refactors, re-prices and flips every sign violation under the boxes, and DenseLU's `btran` on no factors returns. Only placement within ±tol changes.
  - Surviving mutants are in findings 2 and 3.
- **`anInfeasibleSubproblemIsNotAVerdict` numbers, redone** (`infeasible_end.py`):
  - The true optimum is −2e6 at x = 0, y = 2e6.
  - Under the boxes y = 1, s = 5e-7 > 1e-7 above its box [−1, 0].
  - The only candidate is y, with entry 5e-7. rowMax = 1e4 comes from x, which the boxes fix at [0, 0] and so cannot enter. pivotTol = max(1e-7·1e4, 1e-12) = 1e-3 and floor = 1e-6; 5e-7 ≤ 1e-6, so the list is empty and the run returns `.infeasible` with a ray.
  - The exact pivot, y in and s out, gives row dual −2e6, d_x = 2e10 and d_s = −2e6: the exact verdict would be `.dualFeasible`. The test pins the tolerance's answer, `.dualInfeasible`.

## For later steps of the group
- **STB-05.5:** pass an absolute limit, `min(cap, iterations + phase1Budget)`, as the clean-ups do (Driver:564, 576). Passing `cap` leaves the ±1e6 fallback (STB-05.6) zero iterations.
- **STB-05.5:** call it only with `artificialBounds` and `boundsPerturbed` down. `installPhaseOneBounds` overwrites working bounds from the true ones but leaves those flags up.
- **STB-05.5:** `.dualInfeasible` is no claim. After a stall perturbation or an `.infeasible` end it is usually perturbation residue or tolerance, so route it to the primal method only.
- **STB-05.5:** a NaN in d reads as dual feasible: every comparison in `restoreDualFeasibilityByFlipping` (Dual:58-76) is false on NaN.
- **STB-05.5/05.6:** phase-1 iterations are emitted as `phase: 2`, with the true objective of a box vertex (SimplexEngine.swift:779-784). A stopped outcome's `dualFeasible` after a throw under the boxes is read from the subproblem's d, which is not recomputed after `restoreTrueData` (Driver:1240-1257).
- **STB-05.6:** on `.iterationLimit` the engine holds true bounds, factors and fresh d, so `installArtificialBounds` can follow directly.

## For the owner
- Should the limit case return `.dualFeasible` when the flips leave nothing? That needs no optimum. Today a dual-feasible basis goes to the ±1e6 fallback, and the limit is tested before optimality (Dual:313 against 361-378), so a run that reaches the optimum on its last allowed pivot reports the limit.
- Should the ratio test's `rowMax` (Dual:403) count only columns that can enter? In phase 1 it includes every true-boxed column fixed at [0, 0], which makes "infeasible" of the subproblem more likely. That is the case in the step's own test.
- Should the event label be `phaseOneBounds ? 1 : 2`?
