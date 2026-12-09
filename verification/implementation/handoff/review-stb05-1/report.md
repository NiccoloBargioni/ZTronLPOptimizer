# Review of STB-05.1 (the boxes of dual phase 1)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.1` (its paths under `tree/` are that snapshot's). Its script is in `models/` beside this file.*

---

**Counts: 0 defects, 0 unsound claims, 0 test gaps, 1 wording item. The step does what row STB-05.1 and §4.5 ask.** I found no one-line mutant of `installPhaseOneBounds` or of the three flag readers that passes all 8 tests, except two that change nothing (listed under D). Work script: `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-1/work/objective_check.py`.

## Findings

1. **Wording.** The doc comment on the working bounds no longer describes every state they can be in. It is at `tree/Sources/ZTronLPSimplex/SimplexEngine.swift:154` and reads "the true bounds, possibly perturbed or made artificially finite".
   - *Traced:* after `installPhaseOneBounds` on `fiveKinds`, column 1 has true bounds [2, ∞) and working bounds [0, 1]. Its finite lower bound 2 is replaced by 0, which is neither a perturbation nor a bound made finite. Columns 3 and 4 get [0, 0] in place of [−4, 6] and [5, 5].
   - **Test:** none; this is wording only.
   - **Repair:** add "or replaced by the boxes of dual phase 1 (`phaseOneBounds`)". It costs nothing.

## Found sound

- **Lean match.** The switch at `SimplexEngine+Dual.swift:138-143` is `boxLo`/`boxHi`, with the kind read from `trueLower`/`trueUpper`; boxed and fixed both get [0, 0]. Line 146 is `place`: `.fixed` exactly on the [0, 0] box (`lower == upper` after the box is set, not the kind), otherwise `d ≥ 0` gives the lower end and `d < 0` the upper end, with no tolerance.
- **Sign conventions.** A logical's kind comes from `rl`/`ru` (a ≤ row gives upperOnly and the box [−1, 0]). `computeDuals` (`SimplexEngine.swift:563`) gives `d[n+i] = y_i`, which is `rc` with column −e_i. Both agree with the Lean header (lines 57-60).
- **Basic variables (row's "every column and logical").** They get their box (the `guard` comes after the switch, line 144), and their status and `x_B` are not touched; `x_B` is left stale, as the doc says.
- **B, the hash.** Lines 147/149 XOR the upper token out when the status before was `.atUpper` and in when the status after is `.atUpper`. That is right for all four statuses a nonbasic can have before the call: `.atLower`, `.fixed` and `.free` carry no token, and `.atUpper` carries one. The test exercises all four: on the slack basis, columns 0-4 are `.free/.atLower/.atUpper/.atLower/.fixed`, and the logicals have the same pattern on the structural basis. After `restoreTrueData`, `rebuildHash()` runs (`Driver.swift:26`).
- **C, edge values.**
  - A NaN `d` goes `.atUpper` (harmless, because `runDual` recomputes the duals and flips).
  - `−0.0 >= 0` is true, so −0.0 goes `.atLower`, like the Lean `d = 0`.
  - A true bound of `±greatestFiniteMagnitude` counts as finite, so a one-sided column with such a bound is treated as boxed and gets [0, 0]. The existing flipping (`Dual.swift:59,68`) and `installArtificialBounds` (lines 90-91) treat it the same way. The MPS reader maps |bound| ≥ 1e20 to infinity; the DSL does not.
  - Crossed true bounds get [0, 0], or [0, 1]/[−1, 0] when a side is ±∞. That cannot be reached, because `run` returns at `Driver.swift:460-462` before any method runs.
  - With `total == 0` the loop is empty and only the flag is set.
- **E, exact recomputation of the objective test.**
  - Slack basis: y = 0, d = c. The weighted infeasibility is 1000·3 + 2 + 5 = 3007, and the vertex x = (−1000, 1, −1, 0, 0 | −999, −1, −1, 0, 0) has cᵀx = −3007.
  - Structural basis: solving Aᵀy = c gives y = (3, −5, 15, 16, −17). The weighted infeasibility is 1000·3 + 5 + 15 = 3020, and the logicals at (−1000, 1, −1, 0, 0) give x = (−1003, 3, −1, 0, 0), so cᵀx = −3020.
  - Both are exact (Fraction) and match the test's −3007 and −3020 (`DualPhaseOneTests.swift:118`).
- **The other tests' preconditions.** The `remaining` values 5 and 15 (line 65) hold, and the objective is −1 ≥ −100 at the first vertex of the cutoff test (line 198), so that test is discriminating.
- **D, mutants of `installPhaseOneBounds` (each caught by the test named).**
  - Loop over `0..<n` instead of `0..<total`; guard moved before the switch: test 1, which checks logical and basic boxes.
  - Guard removed: test 2, line 101.
  - `lower`/`upper` in place of `trueLower`/`trueUpper`, on either side: test 4, column 0 at ±1e6.
  - `>` in place of `>=`: test 2, d = 0. A tolerance in the comparison: test 2, d = −1e-9.
  - `.fixed` decided by `trueLower == trueUpper`: test 2, kind 3.
  - `placeNonbasic` dropped, or "place, then set the bounds": test 2's x check.
  - Either hash line dropped or changed: test 2's rebuilt hash, through the d ≥ 0 cases with `.atUpper` before and the d < 0 cases with `.free` before.
  - Flag not set: test 1, line 68.
  - Survivors that change nothing: `!(d[j] < 0)`, which differs only on NaN, and setting the flag first.
- **D, the three readers, each removed alone** (traced, beyond `red-readers.txt`, which removed all four edits at once):
  - `restoreTrueData`'s condition: test 6, and test 8.
  - Its lowering of the flag: tests 6 and 7 (`!flag`).
  - `conclude`'s condition: test 7.
  - `!phaseOneBounds` in the cutoff test: test 5.
- **Interrupted runs.** `conclude` (`Driver.swift:1240`) catches every stop and `EngineFailure` of `run`. `refine`'s fallback (838), `reinstate` (880), `secondOpinion` (1096), `repeatUnbounded` (1130) and `prepare` (407) all go through `restoreTrueData`. After a stop under the boxes, `conclude` reports `dualFeasible` against the true bounds conservatively, never too high.
- **A, the inventory of everything that reads or writes `lower`/`upper`/`status`/`x` or tests the flags.**
  - The only reader that names the flags itself and misses the new one is `pushDuals` (`SimplexEngine+Crossover.swift:58`), which the author found. Its lines 61 and 90-92 then read the boxes.
  - Handled by the step: `restoreTrueData`, `conclude`, the cutoff in `runDual` (234), and through them `prepare`, `refine`, `reinstate`, `secondOpinion` and `repeatUnbounded`.
  - Need not be changed:
    - They run after `prepare` has restored the true bounds: the hot path and full path of `loadBasis` (76-125), `crashFromPoint`, `triangularCrash`, and `applyFace` (Crossover:24).
    - They read only the true bounds or the outcome: `analysis(from:)` (`SimplexEngine.swift:336`), `makeOutcome`'s bound (via `problemAsGiven`), `unboundedIsVerified` (1226), `farkasValue` (Primal:562-581), `certifyInfeasibility` (1152), `answerCheck`, `boundsRespected`, `crossedTrueBound` and `cleanedStatuses`.
    - They read the working bounds by design: `primalInfeasibility` (callers at `Driver.swift:563`, 773, 784 and 1248 run with the true bounds back; 1065 runs before any install), `objectiveValue` (the stall reference inside `runDual`, which is the subproblem's by design), and `leaveFace`/`resetBoundsToProblem` (always followed by `conclude`, or called after `restoreTrueData`).
    - `applyBoundChanges`/`setTrueBounds` (`SimplexEngine.swift:320, 458`) run only between runs, and the next `prepare` restores.
  - Writers that overwrite the boxes without lowering the flag, none reachable today: `removeBoundPerturbation` (Primal:614-621), `removeArtificialBounds` (Dual:105-120, guarded) and `installArtificialBounds` (Dual:87-100). They matter for later rows; see below.

## For later steps of the group

- **STB-05.2:** `restoreTrueData` is not a dual-feasible removal. A boxed column that was `.fixed` on [0, 0] goes to the bound nearest 0 (`nonbasicStatus`, `SimplexEngine.swift:406`), not to the one the sign of d asks for. `removePhaseOneBounds` has to keep the hash (XOR pattern or `rebuildHash`) and recompute `x_B`.
- **STB-05.3, perturbation:** `runDual` still perturbs costs on `.always` (Dual:194) and on a stall (Dual:477), and shifts costs at 223/228, which raises `costsPerturbed`. The formula then holds for the shifted costs, while `objectiveValue` uses `trueCost`.
  - Decide `.dualFeasible` by flips after recomputing the duals on the true costs, as the row says, not by the sign of the objective.
  - Any test on the objective needs a tolerance scaled by `phase1FreeBox`: a free column with d = 1e-9 contributes −1e-6.
- **STB-05.3, verdicts:** the subproblem always has the feasible point 0, which lies in every box, and it is bounded. An `.infeasible` or `.unbounded` from the phase-1 `runDual` is therefore a numerical failure, not a verdict, and its Farkas ray would be judged against the true bounds (Primal:569-577).
- **STB-05.3, counting:** `report(phase: 2, …)` (Dual:258) labels phase-1 iterations as phase 2, and `runDual` does not count `phase1Iterations`.
- **STB-05.3, every exit:** the boxes must come off before every normal return. Otherwise `pushDuals` (Crossover:58), `run`'s `makeOutcome(.unbounded…)` (497) and `drive`'s clean-ups (561-583) see the boxes.
- **STB-05.6:** calling `installArtificialBounds` while the phase-1 boxes are on changes no bound (it tests `lower[j] == -.infinity`, Dual:90-91), yet it raises `artificialBounds`. `removeArtificialBounds` then restores the true bounds but leaves `phaseOneBounds` up, which keeps the cutoff off for the rest of the run. Remove the phase-1 boxes first.
- **Scaled engines:** the boxes are in the scaled space, and no test covers it yet. STB-05.3's family should include a scaled engine.

## For the owner

- `pushDuals:58`: I confirm it is the only reader of this kind that misses the flag. The repair is one token (`|| phaseOneBounds`), or the call without its condition. It is your decision, because the file is outside the group's header.
- Should a finite but huge true bound (for example ≥ 1e20, the MPS convention for infinity; the DSL accepts 1e300) count as infinite for the kind in §4.5? Today such a column gets the [0, 0] box, so phase 1 ignores its dual infeasibility, and the later removal can put it at 1e300.
- Should `installPhaseOneBounds` state, or enforce, that `boundsPerturbed` and `artificialBounds` are down when it is called? Nothing reaches it with either up today.
