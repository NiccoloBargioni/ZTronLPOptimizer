# Review of STB-05.6 (the fallback of dual phase 1, its warning and its hook)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.6` (its paths under `tree/` are that snapshot's). Its script is in `models/` beside this file.*

---

STB-05.6 review: 0 defects, 0 unsound claims, 1 test gap, 1 wording issue. The step does what row STB-05.6 and §4.5 ask, with one departure: at a spent cap it does not install the boxes, although the row's literal words say to (decision 2). That departure is justified (see Found sound) and goes to the owner. I ran nothing in Swift. Arithmetic is redone exactly in `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-6/work/limit_paths.py`.

## Findings, most severe first

**1. Test gap: reading the hook as an absolute count passes all 29 tests.**
- **Where:** `SimplexEngine+Driver.swift:1161`.
- **Mutant:** `limit = Swift.max(budget, 0)` in place of `limit = iterations + Swift.max(budget, 0)`.
- **Why it passes (traced):**
  - `theFallbackStillSolves` and `theFallbackIsTheStartBeforePhaseOne` enter the start with 0 iterations, so both readings give the same limit.
  - In `aSpentCapDoesNotFallBack`, hooks 1 and 5 fail `budget < cap - iterations` (1 and 5 against 1), so the limit stays at the cap.
  - In `theWarningComesOncePerRun` (line 842), the second start uses hook 0 from k > 0 iterations. Limit 0 and limit k both stop phase 1 before a pivot.
- **What it gets wrong:** the hook's doc says "counted from the call". Under the mutant, a hook of 1 entered with 7 iterations behind it gives phase 1 no pivot.
- **Test that would show it:** `theHookIsCountedFromTheCall`.
  - Setup: `family[0]` engine, `engine.iterations = 7`, hook 1, `runDualFromAnyStart(cutoff: nil, cap: 10_000)`.
  - Assert: `phase1Iterations == 1 && artificialBoundInstalls == 1` and status `.optimal`.
  - The mutant gives `phase1Iterations == 0`. `aSpentCapDoesNotFallBack` already shows that phase 1 makes at least one pivot there.
- **Repair:** the test only. No cost.

**2. Wording: the hook's doc says more than the code does.**
- **Where:** `SimplexEngine.swift:38-40`.
- The doc says the hook is what phase 1 may spend "before it gives up and the ±1e6 boxes take over".
- A hook at or above what is left of the cap becomes the cap (`1160`), and then nothing takes over. The doc only says that about `nil`.
- **Repair:** "… the smaller of it and what is left of the run's cap; at the cap nothing takes over".

## Found sound

**A. The state at a spent cap (traced, `limit_paths.py`).**
- `runDualPhaseOne` returns `.iterationLimit` only after these, in order: the true costs back, the basis factored, d of the true costs, then `removePhaseOneBounds`. That puts true bounds in place, boxed columns by the sign of d, and recomputes x_B. So `phaseOneBounds`, `artificialBounds`, `boundsPerturbed` and `costsPerturbed` are all down, and x and d belong to that basis. `1169` returns that state untouched.
- `conclude` recomputes nothing. It sets `primalFeasible = hasFactor && primalInfeasibility == 0 && boundsRespected()` and measures `dualFeasible` on the current d.
- **The model:** `Simplex(.dual, presolve: false, scaling: .none, maxIterations: 1)`, min x + y, x + 2y = 1, x free, y ≥ 0.
  - Phase 1 makes one pivot: y flips to 1 in its box, x enters at −2.
  - After the removal: basis {x}, x = (1, 0), row dual 1, d_y = −1.
- **What this tree returns for it:**
  - status `.feasible(stoppedBy: .iterationLimit)`, objective 1.0, primal [1.0, 0.0], violation 0.0;
  - bound `nil` (`dualBound` refuses d_y = −1 on a column with no upper bound);
  - dual and reducedCosts `nil`, iterations 1, phase1Iterations 1, method `.dual`, no warning.
  - That is the right answer, the point phase 1 left. Finding 1 of the STB-05.5 review cannot occur here.
  - The model is unbounded: x = 1 − 2y gives an objective of 1 − y. The STB-05.5 review's "the optimum is 1" is a slip; 1 is just the value of a feasible point.
- **Decision 2 loses nothing.** The old lines plus the repair would put y back at 0 and x at 1: the same point, but with one install and a warning saying "continuing" on a run that stops.

**B. The limit arithmetic.**
- `cap - iterations` is evaluated only when the hook is set. No real run reaches it.
- `iterations + max(budget, 0)` is taken only when it is below the cap, so it cannot overflow. That holds at `cap == Int.max` too.
- A negative budget acts as 0. Dropping `max` would be an equivalent mutant, since phase 1 stops at once for any limit at or below `iterations`.
- **The start can be entered with `iterations > cap`.** `drive`'s two clean-ups run to `iterations + 500` without the cap. `secondOpinion` or `repeatUnbounded` can then enter the start with the cap passed. Phase 1 then returns at once and `1169` ends the start, so this is handled.
- The only overflow is `cap - iterations` when a negative `maxIterations` (unvalidated) is near `Int.min` and iterations > 0. That needs the hook, so only a test can reach it.

**C. Once per run.**
- `installArtificialBounds` is called only at `1174`, and `run` resets the counter (Driver:445). So `installs == 0` means "the run's first fallback".
- A `.dual` run can enter the start twice (main pass, then `repeatUnbounded`), and a `.primal` run likewise (`secondOpinion`, then `repeatUnbounded`). In both cases `warn` is called once, so a listener gets one `eventSink.warn` and the record's warnings hold the text once.
- The unscaled second run builds a fresh `SimplexFaultInjection()`, so its hook is `nil`.
- Under branch and bound it is one warning per node run, and only through the hook.

**D. Flags and the cutoff through the fallback.**
- `phaseOneBounds` is down before `installArtificialBounds` (taken off inside phase 1). The install reads a valid d of the true costs, and `runDual` recomputes x.
- `artificialBounds` is down after `removeArtificialBounds`. A throw inside the boxes goes to `conclude` → `restoreTrueData`.
- The cutoff is as it was before phase 1 existed: `cutoff: nil` inside the boxes and `runPrimal` without one.
- With the STB-05.5 repair, the fallback leaves a consistent point on every exit: `.optimal` and `.infeasible` go to `runPrimal`; `.iterationLimit` gets the recompute; stops and failures are thrown. The step makes the repair insufficient nowhere. Its test is another matter (see "For later steps").

**E. The rebuilt start and the mutants.**
- The test's rebuilt "before" (`DualPhaseOneTests.swift:815-838`) matches the old start at 4f2ca58 (Driver:918-946) with three differences:
  - it leaves out `phase1Pricing = false`, which `runDual` sets anyway;
  - it leaves out the early exits, which `installs == 1` proves each LP passes;
  - it leaves out the cost restoration between the removal and `runPrimal`. That is a no-op under `.onStall` without a shift, but the test would not see it if it mattered.
- Mutants that are killed:
  - the warning on every fallback (by `warnings == [fallbackWarning]`, line 842);
  - the warning also at a spent cap (by `warnings.isEmpty`, line 728);
  - `iterations > cap` in place of `>=` (by `installs == 0`, hook nil);
  - `1169` dropped, `>= limit` in place of `>= cap`, and the fallback skipped (by `theFallbackStillSolves`).
- "The hook ignored when it is larger than what is left" is the code's own reading (the minimum), not a mutant.
- The meaningful mutant is dropping the clamp (`if let budget … { limit = iterations + max(budget, 0) }`). It is killed by `aSpentCapDoesNotFallBack` with hook 5 only if `family[0]`'s phase 1 takes at least 2 pivots (*suspected*, not measured). Asserting `phase1Iterations == 1` at hook 5 would settle it.

**F. Can the subproblem hit its limit in a real run?**
- Yes, but its limit is the run's cap, and then nothing falls back. The ±1e6 fallback is reachable only through the hook.
- That is not worse than before. The ±1e6 run also had the whole cap and the same anti-stall machinery (stall perturbation, Bland), and a stall now ends on a consistent point instead of the stale one.
- What is lost is §3.2's "falls back" defense for a failure specific to phase 1.

## For later steps of the group
- **The STB-05.5 repair's test:** on this tree the review's model, run without the hook, never reaches the fallback (`1169` returns first). A test of the repair on it would be green with or without the repair.
  - Set hook 0 with `maxIterations: 1` (through `dualRun`).
  - Without the repair: (0, 500000.5), violation 1e6.
  - With it: (0, 0.5), objective 0.5, violation 0.
  - Assert the violation ≤ 1e-9 and `.feasible(stoppedBy: .iterationLimit)`. Do not assert `objective ≥ 1`: the LP is unbounded, and that assertion would be red on the correct point.
- **The repair's dual recompute after the cost restoration (`1177-1180`):** no test reaches it. It needs `perturbation: .always`, hook 0, and a cap that falls inside the boxes.
- The `installArtificialBounds` doc still begins "Dual phase 1:" (`SimplexEngine+Dual.swift:88`). This is STB-05.5 review finding 3, still in this tree.
- **STB-05.7:** a node probe with a small iteration limit that needs phase 1 now ends on the consistent phase-1 point with the checked bound of its multipliers. It does not end in the ±1e6 boxes.

## For the owner
- Accept decision 2 (no install and no warning at a spent cap), which departs from the row's "installs the ±1e6 boxes as today"?
- Should §4.5's last sentence get a phase-1 budget of its own (a named constant with a §4.9 entry), so that the fallback can fire in a real run as §3.2 asks? Or should the sentence say the boxes are a path only a test's hook reaches?
