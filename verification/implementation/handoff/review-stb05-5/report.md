# Review of STB-05.5 (dual phase 1 wired into the dual start)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.5` (its paths under `tree/` are that snapshot's). Its script is in `models/` beside this file.*

---

STB-05.5 review: 1 defect, 0 unsound claims, 1 test gap, 1 wording. The step does what its row and §4.5 ask. Phase 1 is called where the ±1e6 install was, `.dualFeasible` goes on with `runDual(cap, cutoff)`, `.dualInfeasible` goes to `runPrimal`, and the package counter is there. The defect sits in old lines that the step's `.iterationLimit` → `break` now always reaches, with no iterations left to spend.

## Findings, most severe first

**1. Defect: at the iteration limit, the fallback leaves the basic values stale. The run then reports a "feasible" point that violates its row by 2e6, with an objective below the optimum.**
- **Where:** `SimplexEngine+Driver.swift:1159-1164` and `1175`; `SimplexEngine+Dual.swift:107-121`; `conclude` at `SimplexEngine+Driver.swift:1334-1342`.
- **What the code does:** `runDualPhaseOne` returns `.iterationLimit` in a consistent state (`removePhaseOneBounds` recomputes x_B, and d is on the true costs). Then `installArtificialBounds` moves free and wrong-signed one-sided nonbasics to ±1e6. `runDual` recomputes x_B under those boxes and returns `.iterationLimit` at the loop top. `removeArtificialBounds` moves the nonbasics back but does not recompute x_B. Lines 1165-1168 restore `cost` without recomputing d. `conclude` recomputes nothing because every flag is down by then.
- **Scenario (traced; arithmetic in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-5/work/stale_limit.py`):**
  - Input: `Simplex(.dual, presolve: false, scaling: .none, maxIterations: 1)` on min x + y, x + 2y = 1, x free, y ≥ 0.
  - Phase 1: one pivot (y flips to 1 in its box, x enters, x = −2), then the limit. On the true data: basis {x}, x = 1, d_y = −1.
  - Fallback: y goes to 1e6 (d_y < 0), so x = 1 − 2e6 = −1999999. Then y goes back to 0 and x stays −1999999.
  - Result: x is basic and free, so `primalInfeasibility() == 0` and `boundsRespected()` is true. The answer is `.feasible(stoppedBy: .iterationLimit)` with objective −1999999 (the optimum is 1) and a row violation of 2,000,000.
  - Should return: `.feasible(stoppedBy: .iterationLimit)` at x = (1, 0), objective 1, which is the point phase 1 left.
  - Before the step, the same input was also wrong: stale y = 500000.5, objective 500000.5, violation 1e6. The step's `break` now discards a consistent state for zero iterations.
  - Under `.always`, d and y are also those of the perturbed costs.
- **Test that would show it:** `aLimitInsidePhaseOneReturnsAConsistentPoint`, on the model and strategy above: `analysis.violation ≤ 1e-9` and `analysis.objectiveValue ≥ 1 − 1e-9`. At engine level, `theIterationLimitKeepsTheBigBoxes` (DualPhaseOneTests.swift:728) could add that B·x_B + N·x_N = 0 to 1e-9; today it checks bounds and counts only.
- **Smallest repair:** end `removeArtificialBounds` with `if hasFactor { computePrimals() }`, and recompute the duals after the cost restore at 1165-1168. This also fixes the pre-existing cap-inside-the-boxes case and STB-05.6's fallback. Cost on a healthy case: one FTRAN and one BTRAN per removal, after which `runPrimal` recomputes anyway.

**2. Test gap: the mutant `case .dualInfeasible: return try await runDual(iterationLimit: cap, cutoff: cutoff, gate: &gate)` (Driver.swift:1158) very likely passes all 26 + 10 tests (*suspected*, traced by hand, not run).**
- **Model 1** (handed on primal feasible): `runDual` finds no infeasible row, refactors, shifts the wrong-signed cost, and says `.optimal`. `drive` then removes the cost perturbation and `runPrimalCleanup` reaches `.unbounded` from the same basis. That is the same answer as the correct path.
- **Model 2:** `runDual` pivots x (or s0) and z in, ends `.optimal` after a shift, and the clean-up again says `.unbounded`. Installs stay 0, `phase1Iterations > 0`, and the ray passes.
- The other tests call `runDualPhaseOne` directly, or only see `.dualFeasible`.
- **Test that would show it:** in `anUnboundedLPGoesThroughPhaseOneToThePrimalMethod`, for model 2 (`handsOnAFeasibleBasis == false`), assert `run.analysis.phase1Iterations > start.phase1Iterations`. The correct path adds the primal method's own phase-1 pivots, because y = −1 and s1 = 0 < 1 are handed on. The mutant's dual pivots and phase-2 clean-up add none.
- No repair to the code.

**3. Wording: the doc says more than the code does.**
- `runDualFromAnyStart`'s doc (Driver.swift:1133-1137) and the file header (Dual.swift:14-17) say that at the limit "the dual method runs inside them, they are removed, and the primal method cleans up".
- In this tree `.iterationLimit` means the cap is spent: `runDual` returns it only at `iterations >= iterationLimit`. So the ±1e6 run makes no iteration and `default: return boxed` returns `.iterationLimit` with no clean-up.
- `installArtificialBounds`' doc (Dual.swift:86) still begins "Dual phase 1:".

## Found sound
- **A, paths.**
  - `runDualFromAnyStart`'s only caller is `drive`. Phase 1 is reached through it from:
    - `run`'s main pass, after `prepare` → `restoreTrueData`, with every flag down and 0 iterations: cold `.none`, `.crash`, `.basis` (the unscaled second run, the interior-point node root), `.incremental`, `.primalPoint`;
    - `secondOpinion(after: .primal)` and `repeatUnbounded(.dual)`, both after `restoreTrueData`, with iterations already used under the same cap;
    - a dual face pass, which no source caller makes: the crossover runs `.primal`.
  - `refine`'s `drive(.dual)` does not reach phase 1. It picks `.dual` only when the dual violation is at most the strict tolerance, measured on the same d.
  - `suppressPerturbation` is never up at the call. `artificialBounds` and `phaseOneBounds` are never up at the call.
- **A, `.incremental` (STB-05.7's sentence).** It is not a property of the code; the start does not check the warm start's kind. An `.incremental` node can enter phase 1 if:
  - `refactorize` repairs a singular parent basis and leaves a free or one-sided column with a wrong-signed d; or
  - a fresh factorization pushes a d that was within 1e-7 at the parent just past it, while the branching has made x_B infeasible.
  - Retries at attempt ≥ 2 restart from the root's optimal basis, which stays dual feasible under tightened bounds.
- **A, cutoff.** It is right. Phase 1 has none, and `runDual`'s check also excludes `phaseOneBounds`. Phase 2's check reads the true-cost objective of a basis that is dual feasible within tolerance, as any dual run does, and B&B hands on the checked bound anyway. `.dualInfeasible` → `runPrimal` honours no cutoff, which is sound.
- **B.** Nothing of the subproblem reaches the claim checks:
  - `runDualPhaseOne` sets `lastDualRay = nil`, puts the true costs back, and takes the boxes off; `boundsPerturbed` was cleared at 1153; `runDual` never sets `lastPrimalRay`.
  - Every `.unbounded` and `.infeasible` from `runPrimal` goes through `unboundedIsVerified` on `problemAsGiven()` and `certifyInfeasibility` on `trueLower`/`trueUpper`, then `farkasCheck` in `postsolved`.
- **C.** `runDual` recomputes x and d, flips, and under `.always` now perturbs (the boxes are down), which turns its cutoff off exactly as on any dual-feasible start. Phase-1 iterations count against the same cap, as the ±1e6 run's did. The report gives no old-versus-new totals for the family, only Hilbert order 13 (26 → 25), so I cannot give a measured difference.
- **D.** The run returns `.iterationLimit` on the true bounds and statuses with `artificialBoundInstalls == 1` and no ±1e6 iteration, but with a stale x (finding 1).
- **E.** `removeBoundPerturbation` (Primal.swift:614) needs a factor, which line 1139 ensures, and recomputes x. Phase 1 recomputes d itself, so nothing is stale. No source path arrives with `boundsPerturbed` up (only `run(method: .dual, face:)`, which nothing calls), so the line is defensive and only the planted test exercises it.
- **F.** The counter is reset in `run` (Driver.swift:445), which every solve, node and probe goes through. It is counted only in `installArtificialBounds` and read only by tests.
- **G, the second unbounded model, checked exactly.**
  - All-logical start: s1 = 0 < 1 (primal infeasible); d_x = −1 on a lower-only column (no flip repairs it).
  - Subproblem: x starts at 1 (d < 0) and s0 = 1 sits above its [−1, 0] box. One pivot: y enters at ratio 0 (before x's 1), s0 leaves at 0, y = 1. Objective −1 = −1·1.
  - Handed on: {y, s1} with y = −1 and s1 = 0, d_x = −1, so `.dualInfeasible`.
  - The model is feasible at (0, 0, 1) and unbounded along (1, 1, 0).
- **G, mutants that are killed:**
  - `.dualFeasible` → `runPrimal`, `cutoff: nil`, and replacing the phase-1 call by `runPrimal`: by `theDualMethodGoesOnWithTheRunsCutoff`.
  - The 1153 line dropped: by `!perturbed`.
  - `.iterationLimit` returned at once: by `first == 1`.
  - The counter not reset: by `second == 0`.
  - `.dualInfeasible` → `break`: by `installs == 0`.
- **G, "to 1e-9".** The spec writes "to 1e-9 relative" where it means relative, so the row's bare phrase reads as absolute. The measured 9.1e-13 absolute passes both readings, so the test could assert the absolute one at no cost.
- **H, answers and warnings.**
  - Claims still end checked on both old and new paths.
  - An infeasible model can now be concluded by the dual method in phase 2. Its `dualRay` and `method` then differ from before, and a ray that fails adds `secondOpinion`'s warning, which the old path (box "infeasible" straight to `runPrimal`) never showed.
  - Phase 1 itself adds no warning.
- **H, `phase1Iterations`.** For `.dual` it now counts the subproblem's iterations plus the primal method's own phase 1. That is undocumented at `Simplex.swift:871`; only §4.5 says it. Listeners still see these pivots as phase 2. No test or README number depends on it: README:309 lists the field only, WarmStartTests:143 is `.primal`, and UnscaledResolveTests uses sums or synthetic values.

## For later steps of the group
- **STB-05.6:** enter the hook as `min(cap, iterations + hook)`. Repair `removeArtificialBounds`' missing x_B and d recompute (finding 1) before the fallback can solve anything. The warning should not sit on a run that has no iterations left.
- **STB-05.6:** `theIterationLimitKeepsTheBigBoxes` asserts `installs == 1` with a spent cap. A repair that returns at once would turn it red, so decide which behaviour the row wants.
- **STB-05.7:** count `phase1Iterations > 0` per node LP rather than assuming none. The repaired-parent and tolerance-edge inputs above are the candidates, and from a near-optimal basis the subproblem has to move every boxed basic into [0, 0].

## For the owner
- Should a `.feasible(stoppedBy:)` answer have its point checked on the problem as given (§4.1), the way `.optimal`, `.unbounded` and `.infeasible` are?
- Should "to 1e-9" in the row be absolute or relative to 1 + |optimum|?
