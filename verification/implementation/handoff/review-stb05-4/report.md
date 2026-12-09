# Review of STB-05.4 (the dual-infeasible result on an unbounded problem; a test-only step)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-05.4` (its paths under `tree/` are that snapshot's). Its script is in `models/` beside this file.*

---

**Review of STB-05.4 (test-only step).** 0 defects, 0 unsound claims, 2 test gaps, 1 wording. The step does what its row and §4.5 ask. `anUnboundedLPIsDualInfeasible` asserts the row's sentence on the row's model, and the two other tests add the evidence behind it. I redid every number exactly, and they all match `numbers.txt`. Script: `/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-05-4/work/exact.py` (Fractions, the engine's convention: `A·x − s = 0`, logical column −e_i, d_{n+i} = c + y_i, as at `SimplexEngine.swift:557-566`).

## Findings, most severe first

**1. Test gap: no test pins the verdict threshold from above.**
- **Where:** the threshold is `SimplexEngine+Dual.swift:253`; the row's test is `DualPhaseOneTests.swift:558-568`.
- **Scenario (traced):** every `.dualInfeasible` case in the 21 tests has a remaining dual infeasibility of at least 1 (`restoreDualFeasibilityByFlipping` returns a max):
  - row's model: 1; scaled case: 4;
  - `anInfeasibleSubproblemIsNotAVerdict`: d_y = −1, so 1;
  - `theVerdictIsTakenOnTheTrueCosts`: d_x = −1, so 1.
  - Every `.dualFeasible` case is ≤ 1e-7.
- **Mutant that passes all 21 tests:** `return flips.remaining < 1 ? .dualFeasible : .dualInfeasible`.
  - On min −1e-5·x, x − y ≤ 1, x, y ≥ 0 it returns `.dualFeasible` on a basis that is dual infeasible by 1e-5, which is 100× the tolerance 1e-7 (`Strategy.swift:12`).
  - Once wired, the dual method would then run phase 2 from a dual-infeasible basis.
- **Test that would show it:** `aSmallDualInfeasibilityIsAVerdict`. Model: `denseLP(c: [-1e-5, 0], rows: [[1, -1]], rl: [-inf], ru: [1])`. Assert `runDualPhaseOne(...) == .dualInfeasible`. The subproblem optimum is −1e-5 at (1, 1, 0), one pivot.
- **Repair cost:** none to a healthy case (test only).

**2. Test gap: the "scaled" case never asserts that the engine scaled.**
- **Where:** `DualPhaseOneTests.swift:547-548`, `:554`, `:560`.
- **Scenario (computed):** the case rests on the default scaling turning [1, −16] into [1, −1]. The factors are geometric-mean row 1/4 and columns (4, 1/4), as the author measured.
- **Mutant:** if the default scaling changes and leaves the matrix alone (e.g. `Scaler.scale` returns `lp` for `.default`), all three tests still pass. The scaled case quietly becomes a second unscaled one, and the doc comment "for an engine that scales" stays unguarded.
- **Test that would show it:** in `anUnboundedLPIsDualInfeasible`, for `scaled`, assert that the working matrix entries are (1, −1) and that `engine.lp.ru == [0.25]`.
- **Cheap extra in the same spirit:** `theResultRestsOnTheSubproblemsOptimum` checks the end point and objective only when unscaled (`:586-589`). The scaled end point is (1, 1, 0) in scaled space with objective −4, and could be asserted too.
- **Repair cost:** none.

**3. Wording: the doc of `theResultRestsOnTheSubproblemsOptimum` says more than the test shows.**
- **Where:** `DualPhaseOneTests.swift:574-575` says "The run inside `runDualPhaseOne` is that run: it has its number of pivots."
- **What the test actually links:** an equal pivot count (1 = 1, `:594`). Equal counts do not make two runs the same run. The inference also needs:
  - the same start (the helper factors and computes d; the function recomputes d on the same basis);
  - a deterministic engine;
  - the function's result not being `.iterationLimit`, which test 3 asserts but this test does not.
- **Repair:** say "the function's run made as many pivots from the same start". Or strengthen the test as in C below.

## Answers to the brief's questions

**A. Numbers, redone exactly (`exact.py`). All confirmed.**
- **Row's model, no scaling:**
  - Boxes: x [0, 1], y [0, 1], s [−1, 0].
  - Subproblem minimum: −1 at (1, 1, 0), the unique point.
  - The dual ratio test forces y to enter: s leaves at 1 > 0, ratios d_y/|α| = 0 against d_x/|α| = 1. So `basis == [1]` is a necessity of the method, not a tie-break.
  - Handed on: x = 0, y = −1, s = 1 (primal infeasible by 1); d = (−1, 0, 0); remaining 1.
  - Ray from {y} with x entering: (1, 1, 0); cost along it −1.
- **Sixteenths, scaled:**
  - Scaled matrix [1, −1], costs (−4, 0), row upper 1/4.
  - Subproblem minimum: −4 at (1, 1, 0) in scaled space.
  - Handed on: (0, −1/4, 1/4); d = (−4, 0, 0).
  - Scaled ray (1, 1) unscales to (4, 1/4). Check: x − 16y = 0, cost −4.

**B. One-line mutants, per test.**
- **`anUnboundedLPIsDualInfeasible`:**
  - `let ended = SimplexOutcome.Status.optimal` in place of the `runDual` call (`:241`) passes this test, but tests 2 and 3 and `aFiniteLPGetsADualFeasibleBasis` catch it.
  - The threshold mutant of finding 1 passes all 21.
  - Lines 565-566 are guards only against the stub. Against real code they catch dropping `lower[j] = trueLower[j]` from `removePhaseOneBounds` (`:184`).
- **`theResultRestsOnTheSubproblemsOptimum`:**
  - Its lines 579-589 never call the function, so they pass whatever it does (the author says so).
  - The count link is blind to the start offset: `defer { phase1Iterations += iterations }` (dropping `- start`, `:240`) and `phase1Iterations = iterations - start` both pass all 21, because every engine in the suite starts at 0 iterations and 0 phase-1 iterations.
  - Test that would show it: call `runDualPhaseOne` on an engine that has already pivoted, e.g. after `runDual(iterationLimit: 1, ...)` on `finiteExample`, and assert the counted difference.
- **`thePrimalMethodDecidesFromTheBasisHandedOn`:**
  - Lines 610-613 are guards: from the all-logical basis the primal method is unbounded too (the stub hands on [2] and they still pass).
  - I found no one-line mutant of the three functions that changes the handed-on head or statuses on this model and still passes all 21. A stale x_B (dropping `computePrimals` at `:196`) is caught by `phaseOneRecomputesDualsOnAFactoredBasis`.

**C. Is the pivot-count link strong enough?** It is sound on this model only by an argument the test does not state:
- The function did not return `.iterationLimit` (test 3, not test 2), there is no cutoff, and it did not throw. So its run ended `.optimal` or `.infeasible`, after the same first pivot from the same start in a deterministic engine.

What would be stronger, without touching source:
- Assert the result in test 2 (`== .dualInfeasible`).
- Take the second engine through what the function does after its run: `computeDuals()`, then `removePhaseOneBounds()`. Then assert `head`, `status`, `x` and `d` equal the function's engine's.

What would be strongest needs a seam: a package-visible end status of the subproblem's run, e.g. a `lastPhaseOneEnd` property.

A trap to avoid: re-installing the boxes after the function and expecting `.optimal` at once fails on correct code.
- s has d = 0, so `installPhaseOneBounds` puts it at −1, not at 0 where the run left it. Then y = 2 lies outside [0, 1].
- Also, `runDual` checks the iteration limit before optimality (`SimplexEngine+Dual.swift:313`), so a limit of the current count returns `.iterationLimit` without looking.

**D. The note for STB-05.5: confirmed.**
- **The current path skips phase 1 (traced):** `runDualFromAnyStart` (`SimplexEngine+Driver.swift:1060-1067`) sends a primal-feasible start to `runPrimal` before `installArtificialBounds` (`:1068`).
  - The row's model starts at x = y = s = 0 with s ≤ 1: primal infeasibility 0, dual infeasibility after flips 1.
  - `Simplex(.dual)` with no warm start uses the slack basis (`prepare`, `:409-411`).
  - So it answers `.unbounded` without reaching the line STB-05.5 replaces. Row STB-05.5's "the LP of STB-05.4 answers `.unbounded`" would pass even with the wiring broken.
- **The author's variant works (computed):** min −x, x − y ≤ 1, x + y ≥ 1, x, y ≥ 0.
  - All-logical basis: primal infeasible by 1 (s₂ = 0 < 1) and dual infeasible after flips by 1 (d_x = −1), so it reaches the install line.
  - Subproblem minimum: −1/2 at (x, y, s₁, s₂) = (1/2, 1/2, 0, 1). The point is unique and nondegenerate, so the basis is {x, y}.
  - Handed on: (1, 0, 1, 1), primal feasible. d = (0, 0, −1/2, −1/2); s₂ is lower-only at its lower bound, so it is dual infeasible by 1/2 and the result is `.dualInfeasible`.
  - Primal: s₂ enters upward with ray (1/2, 1/2, 0, 1), cost −1/2 per unit. Unbounded, and a feasible point (1, 0) exists.

## Found sound
- `anUnboundedLPIsDualInfeasible` asserts the row's sentence, flag down and bounds true, in both spaces (`:564-566`).
- `basis == [1]` follows from the dual ratio test (ratios 0 vs 1), so it does not depend on a tie-break.
- Test 3 sets `given = lp` (unscaled), so `unboundedIsVerified` checks the unscaled ray (4, 1/4) against x − 16y ≤ 1.
- `iterationLimit` is absolute in `runDual` (`:313`), and `runDualPhaseOne` passes it as given, consistent with `runDualFromAnyStart`'s `cap`.
- Red against the stub: each test fails for the reason its report names (`red.txt` lines `:564`, `:594`, `:609`). Green 21 of 21. The target fails only in the five finding suites.

## For later steps of the group
- STB-05.5's test must use the x + y ≥ 1 model, not the row's. It must assert that phase 1 ran (`phase1Iterations > 0`) and `artificialBoundInstalls == 0`; otherwise the unbounded answer proves nothing about the wiring.
- `Simplex(.dual)` defaults to presolve, and presolve has an unbounded-column path (`Presolve.swift:268-269`). Run STB-05.5's test with `presolve: false`, or assert that phase 1 ran (suspected, not traced).
- `phase1Iterations` (`- start`) and the absolute limit matter once wired. The unverified-ray repeat goes through `runDualFromAnyStart` again with `iterations > 0` (`SimplexEngine+Driver.swift:1123-1125`). If phase 1 spends the whole `cap`, any fallback `runDual(iterationLimit: cap)` returns `.iterationLimit` at once.
- The two models hand on different kinds of basis: primal infeasible (row's model) versus primal feasible (x + y ≥ 1). STB-05.5 can cover both `runPrimal` entries.

## For the owner
- §4.5 keeps the ±1e6 boxes as the fallback, with a warning, when the subproblem hits its iteration limit. Row STB-05.5 says nothing about `.iterationLimit`: should the fallback get its own row, or come under STB-05.5?
