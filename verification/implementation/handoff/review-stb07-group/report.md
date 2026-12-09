# Review of group STB-07 (bound shifting in the primal method, STB-07.1 to STB-07.5)

*Saved by the orchestrating session from the reviewer's final message, unchanged below the rule. Opus 5.5 · high, as the row of STB-07.5 names; 2026-12-09; read-only, on a frozen copy of `refs/steps/STB-07.5` (its paths are that snapshot's) and the group's diff. Its script is in `models/` beside this file.*

---

**Counts: 1 unsound claim, 2 defects (one pre-existing that this group makes easier to reach), 2 test gaps, 1 wording.** The group does what rows STB-07.1 to 07.5 and §4.7 ask. It adds one condition beyond the row's letter (`suppressPerturbation ||`), and that condition is justified. Row 07.5's "`--filter ZTronLPSimplexTests` passes" holds only if you set aside the finding suites that fail on purpose under the owner's rule.

## Findings, most severe first

1. **Unsound claim: a run that ends `unbounded` with shifted bounds gets no clean-up. It says "primal feasible" of a point outside the true bounds, and it can call an infeasible problem unbounded.**
   - Where: `drive` only removes the perturbation after `.optimal` (`SimplexEngine+Driver.swift:585`). `conclude` restores the bounds and recomputes, then sets `primalFeasible = true` for `.unbounded` without measuring the point (`Driver.swift:1422-1428`). `rayCheck` reads only the ray (`Driver.swift:1408-1418`).
   - Scenario (*traced*, on a state set by hand the way the author's `shiftLowerBoundOfY` does):
     - LP: minimize −w subject to x + y = 1, x ≥ 1 + 2.5e-6, y ≥ 0, w ≥ 0, with w only in a free row. The true problem is infeasible by 2.5e-6 (25 tolerances).
     - Set y's working lower bound to −5e-6, y nonbasic on it, `boundsPerturbed = true`.
     - `drive(.primal)`: phase 1 makes y basic at −2.5e-6 (feasible for the working bounds). Phase 2 lets w enter with no blocking row, so the status is `.unbounded`. The ray (w = 1) passes `rayCheck`.
     - `conclude(.unbounded)` puts y back at −2.5e-6 and reports `primalFeasible == true`.
     - What should happen: the true bounds come back and the claim is decided on them.
   - Reachability without the hand-set state is *suspected*. A recomputation that shows an excess between the tolerance and the limit is now absorbed instead of going to phase 1. Repeated shifts add up without limit (in the family: 2.0 limits). §4.1 already accepts an unbounded point outside the true bounds; what is new is the size, 100 tolerances per shift and adding up.
   - Test: `anUnboundedEndUnderAShiftHoldsOnTheTrueBounds`, on the model above via `drive` then `conclude`. Assert `outcome.status != .unbounded || lp.maxViolation(at: outcome.x).bounds <= 1e-7`. It is red now.
   - Repair: in `drive`, when the status is `.unbounded` and `boundsPerturbed` is set, call `removeBoundPerturbation()`. If `primalInfeasibility().max > 0`, rerun with `runPrimalCleanup`: no shift is allowed there, phase 1 runs on the true bounds, and any infeasible result is checked by `farkasCheck`.
   - Cost to a healthy case: none. It only runs on an unbounded result under a perturbation that leaves an infeasibility.

2. **Defect, pre-existing; the limit of 100 widens it (the author's red test `anOptimalReachedUnderLargeDriftHoldsOnTheProblem`): the primal loop returns `.optimal` on updated factors once its 8 verifications are spent, without a residual check.**
   - Where: `SimplexEngine+Primal.swift:778-789`. The unbounded branch has the same pattern at 827-833.
   - Scenario (*traced* in the code; the numbers are the author's): under `(1, 1e-3)` each push moves x_B but not x_N. Phase 1 then pivots real columns against displacements that are not real. After 14 returns the "nothing prices out" check trusts updated values, and the run returns rows violated by 3.3e-3. The residual check (`residualIsAcceptable`, 1e-6·(1+‖rhs‖)) would refuse those values, but it is not due.
   - Not reached through shifting: the 1e-3 pushes are never absorbed, so no removal recomputes x_B. The limit only lets more runs get that far (the first family member used to fail at 25 returns and now ends "optimal" after 30).
   - Without the hook (*suspected*): real drift does the same, but only up to what one residual check accepts plus fewer than 50 iterations of update error, so the violation is of order 1e-6 relative, not 1e-3.
   - What branch and bound does with such a node answer:
     - The incumbent is refused by `IncumbentRule.admits` on the problem as given.
     - The node's bound is checked: `nodeBound` takes min(objective, dualBound).
     - However, reduced-cost fixing reads the node's unchecked `objective` (`TreeSearch.swift:387`, slack = cutoff − objective). If that objective lies above the dual objective, the fixing is too tight (*suspected*; not this group's file).
   - Test: the existing red test.
   - Repair: at lines 778 and 827, use `factor.updatesSinceRefactor > 0 && (verifications < 8 || !residualIsAcceptable())`. A refactorization resets the update count, so this ends.
   - Cost to a healthy node LP: one residual pass, O(nnz + m), only when a run ends on updated factors after 8 verifications.

3. **Defect, low: a shifted fixed column keeps a bound status after `removeBoundPerturbation`.**
   - Where: `exchange` gives a shifted fixed column `.atLower` (`Primal.swift:534`). `removeBoundPerturbation` (`Primal.swift:614-621`) does not reset statuses, unlike `restoreTrueData` (`Driver.swift:19-21`, which uses `nonbasicStatus`, giving `.fixed`).
   - Who then reads the wrong status (*traced*):
     - The dual clean-up's ratio test makes the fixed column an entering candidate (`Dual.swift:493-497`; `.fixed` is excluded there).
     - `dualInfeasibility` (`SimplexEngine.swift:772-786`) and `answerCheck`/`signViolation` (`Driver.swift:1103-1109`) impose a sign on its reduced cost. At strict tolerances this can start a needless refinement pass (`Driver.swift:905`).
   - No answer is wrong, but there are extra pivots, and fixed columns enter the basis.
   - Test: in `aShiftedFixedVariableIsNotFixedUntilTheTrueBoundsAreBack`, after `removeBoundPerturbation()` assert `engine.status[fixed] == .fixed`. It is red now; the test's doc comment says the opposite and needs rewording.
   - Repair: in `removeBoundPerturbation`, set `status[j] = nonbasicStatus(j, preferred: status[j])` before `placeNonbasic`, then call `rebuildHash()`.
   - Cost: O(total) per removal; nothing on a run without a perturbation.

4. **Test gap: no test sees absorbed shifts counted toward `phaseReturnLimit`, which is the failure mode of the ten sweep runs.**
   - *Suspected* surviving mutant: move `phaseReturns += 1` (with or without its `throw`) above the `if suppressPerturbation || …` at `Primal.swift:748`, and keep `phaseOneReturns` where it is.
   - Why no test kills it: the family's runs have fewer than about 100 phase-2 pushes, and in the large-drift tests every push is a return anyway.
   - Test: `manyAbsorbedShiftsDoNotEndTheRun`. Use an assignment problem large enough (for example 20 × 20) that under `(every: 1, amount: 5e-6)` it has more than 101 pushes. Assert `.optimal` at the optimum and `drifts > phaseReturnLimit + 1`.

5. **Test gap: `unabsorbed` as the last excess instead of the largest survives every test (*traced*).**
   - Mutant: at `Primal.swift:658` and `665`, `unabsorbed = below` / `unabsorbed = above`.
   - Why it passes: in `eachExcessIsJudgedOnItsOwnAndTheLargestLeftIsReturned` the largest excess (2e-3) sits at the last basis position.
   - Effect: none on behaviour, because the block reads only `> 0`. The doc comment promises "largest".
   - Repair the test: put 2e-3 below the lower-only column and 1e-3 above the boxed one, and expect 2e-3.

6. **Wording: `shiftLimitFactor`'s doc comment (`SimplexEngine.swift:536`) says more than the code shows.** It says an excess beyond the limit "is not the rounding of a basis that is still feasible but a basis that lost feasibility". The group's own `aRecomputationCanLeaveAnExcessBeyondTheLimit` shows excesses of 2.8e-5 and 1.0e-4 on runs that end optimal. Say "is not absorbed; phase 1 repairs it".

## Found sound
- `shiftBoundsToValues` (`Primal.swift:644-671`):
  - It only widens bounds, only of basic variables, judges each variable on its own, and raises the flag only when a bound moved.
  - It treats NaN as no excess and an infinite value as unabsorbed, consistent with `primalInfeasibility`.
  - It matches the Lean `shiftLower`/`shiftUpper`, restricted to excesses above the tolerance.
- Readers of the shifted state:
  - The ratio tests (`Primal.swift:290-449`), `weakPhase1Entering` and `computePhase1Duals` read the working bounds consistently, so the loop simply works on the relaxation.
  - Duals, reduced costs, weights and `primalRay` do not read bounds at all, so recomputing nothing after a shift is right.
- `.infeasible` under shifts is sound: `farkasValue`/`certifyInfeasibility` read the true bounds (`Primal.swift:569-576`, `Driver.swift:1340`), and an infeasible relaxation means an infeasible problem.
- `.iterationLimit`, a stop and a failure all go through `conclude`, which restores the true bounds; `primalFeasible` is measured on them (`Driver.swift:1422-1431`).
- `drive` cleans up after every `.optimal`, including the `runPrimal` calls inside `runDualFromAnyStart` (1205/1225/1261) and node LPs that have an iteration budget and no refinement pass.
- `pushDuals` (`Crossover.swift:58`), dual phase 1 (`Driver.swift:1209`), `refine`/`reinstate` and a hot start (`prepare`, then `loadBasis` from `cleanedStatuses`) all start from the true bounds.
- The extra condition: `suppressPerturbation` is set only at `Driver.swift:919` (refinement) and `1170` (`runPrimalCleanup`), so it covers every pass nested inside them. The reason given for it is right: `runPrimalCleanup` removes the perturbation and runs no clean-up.
- C, the accumulation: nothing in the loop relies on a shifted bound being near the true one. The unbounded test reads only whether a bound is finite, the tolerance tests are absolute, and the progress measure uses the true costs. Only the unbounded exit (finding 1) exposes the distance.
- The recomputation at `Primal.swift:756`: dropping it changes only the infeasibility number in the listener event (`report`). It is an equivalent mutant.
- The hook (F):
  - It is deterministic: no clock and no draw from `rng`, which the test checks.
  - It pushes at most once per iteration within each primal-loop call.
  - It picks the lowest basis position on a finite working bound, lower bound first.
  - `injectedDrifts` and `phaseOneReturns` are read only by tests, each on a fresh engine.
- Liveness: the group adds no path that spins without an iteration, and `gate.tick` runs on every pass.
- The demonstration, redone exactly (`/private/tmp/claude-501/s/550132051203/scratchpad/review-stb-07-5-group/work/demo_shifts.py`):
  - L = 100·2⁻²³ = 1.1920928955078125e-5. Each 1 − k·L is exact, each excess equals L exactly (inclusive limit), and the working bound ends 5L = 5.9604644775390625e-5 below the true bound of 1.
  - Removing `max(1, ·)` is killed at k = 2.
- Mutants of G that I am sure are killed, by trace:
  - `<=` against `<`: killed by `theLimitIsInclusive…` and `demonstration_repeatedShifts…`.
  - An absolute limit, or no `max(1, ·)`: killed by bounds −4, 8 and 5, and by the demonstration.
  - `boundsPerturbed` not set: killed by `smallExcessesAreAbsorbed`.
  - `unabsorbed` as the first excess: killed by `eachExcess…`.
  - The return counted in `phaseOneReturns` when everything was absorbed: killed by `smallDriftStaysInPhaseTwo`.
  - `phaseReturnLimit` 99 or 101, or `>=` in place of `>`: killed by the `== 100` checks and by `returns == 100 && drifts == 101`.
  - The `suppressPerturbation` condition dropped or evaluated second: killed by `insideACleanUpPassNothingIsShifted` (seen red).
- Mutants that only suspect killed: none beyond finding 4.

## For later steps of the group
- Any later row that touches `removeBoundPerturbation`, the stall rule or the `.unbounded` exit will meet findings 1 and 3.
- Reduced-cost fixing reads the unchecked node objective (`TreeSearch.swift:387`), not the checked bound.
- If `run` ever resets `injectedDrifts`/`phaseOneReturns`, `largeDriftStillFails` stays valid: its exact counts assume a single primal pass.

## For the owner
- Stall perturbation (A): after one shift, `.onStall`/`.automatic` no longer perturb on a stall for the rest of that primal loop (`Primal.swift:896-897`, via `!boundsPerturbed`). This is untested. Keep it, or give shifts a flag of their own?
- Instance 5069 (E): the 3.8× cost is not inherent to shifting; the family needs 0 clean-up iterations. It comes from removing the shifts on a basis that a fresh factorization calls singular: about 1e-6 of bound moves becomes 9.6e-6 of infeasibility, then 873 dual pivots.
  - A "shift only after N returns" switch keeps 5069 unchanged exactly when its old path returned fewer than N times. That count was never measured; one run of 5069 on the base tree with the counter decides it.
  - Any N ≤ 24 still lets the ten sweep runs shift, but whether they then finish is unmeasured.
  - Under your rule the switch is offered, not built. Your choice.
- Capped variant (C): bounding shifts from the true bound gives up "zero returns" on 8 of the 20 family members. It would bound finding 1's error, but finding 1's repair does that at no cost to healthy runs.
