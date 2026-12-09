*The STB-07 author's report for its five kits, saved by the orchestrating session from its final message.*

---

# STB-07 "Bound shifting in the primal method": five kits, with three things to decide before applying kits 3 to 5

All five kits are prepared, each on top of the one before. Applied in order to a pristine copy of the synced tree, they reproduce the trees I rehearsed. The row's filter `BoundShiftTests` is green at every step (25 tests at the end).

Kit paths:
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.1`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.2`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.3`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.4`
- `/private/tmp/claude-501/s/550132051203/scratchpad/kits/STB-07.5`

Each holds `edit.py`, the test text, `red.txt`, `green.txt`, `target.txt`, `baseline.txt`, `warnings-as-errors.txt` and `logs/`. There is no `REPORT.md` in the kits: my harness refuses report files, so this message is the report.

## Decide first

1. **Kit 3 turns one existing test red while the clean-up cap of 500 stands.**
   - The test is `RefinementBasisSwapTests.theFindingsProblemsAreNotAnsweredAtTheirStartingPoint` (index 1: instance 5069 of the hard family, 52 × 17, unscaled, sparse QR, `perturbation: .off`).
   - Before STB-07.3 the run ends `optimal` after 396 iterations.
   - With STB-07.3 it ends `numericalFailure("the clean-up after bound perturbation exceeded 500 iterations")`, with no warning. The primal loop shifts 10 bounds (3 returns), the removal leaves an infeasibility of 9.6e-6, and the dual clean-up does not finish in 500 iterations on that basis.
   - With `faults.cleanupIterationLimit = 5_000` the run is `optimal` at the planted optimum after 1,518 iterations (rows hold to 3e-9).
   - So the header's "Needs: nothing" is false as measured: **STB-07.3 needs STB-06.4**. Either land STB-06.4 first or accept this red test until it lands.
   - Even without the cap, shifting costs this run 3.8 times the iterations.

2. **One condition beyond the row's letter in STB-07.3.** The block reads `if suppressPerturbation || shiftBoundsToValues().unabsorbed > 0`, so no shift starts inside a clean-up pass.
   - Reason: `runPrimalCleanup` (after a cost perturbation) calls `removeBoundPerturbation()` and returns what the loop said, with no clean-up of its own. A bound shifted inside it would leave an "optimal" that the true bounds were never checked against; a node LP has no refinement pass to catch it.
   - Inside such a pass (and inside the refinement pass) every excess goes back to phase 1 as today.
   - Test `insideACleanUpPassNothingIsShifted`, red first without the condition (`red-cleanup.txt` in kit 3).
   - If you want the row verbatim, drop those 24 characters and that test fails.

3. **Kit 5 adds a suite that fails on purpose**, `BoundShiftFindingTests` (own file, not matched by the row's filter), with two tests:
   - `aRunSolvedBeforeBoundShiftingIsStillSolved`: item 1 above; it goes green once the cap is lifted.
   - `anOptimalReachedUnderLargeDriftHoldsOnTheProblem`: outside my rows, described under STB-07.5.

## Verification

| State | `ZTronLPSimplexTests` | New failures against the baseline |
|---|---|---|
| Baseline (synced tree) | 299 tests, 46 suites, 111 issues | the three suites that fail on purpose |
| After kit 1 | 306, 47 suites, 111 | none |
| After kit 2 | 309, 47 suites, 111 | none |
| After kit 3 | 316, 47 suites, 112 | `RefinementBasisSwapTests` index 1 |
| After kit 4 | 320, 47 suites, 112 | the same |
| After kit 5 | 326, 48 suites, 115 | the same, plus the two finding tests |

- **Standing build:** `swift build --build-tests -Xswiftc -warnings-as-errors` completes on the final state of all five steps.
- **Other targets, final state:** `ZTronLPBranchAndBoundTests` passes (232 tests) and `ZTronLPInteriorPointTests` passes (84 tests). I measured no baseline for these two; you said both pass today.
- **`check`:** kit 1 passes on the checkout (read-only) and on the pristine copy; kits 2 to 5 each pass on the pristine tree the kit before leaves.
- **Today's checkout:** other groups' work landed after my sync. I applied the five kits to a fresh copy of the checkout taken at 05:15 and ran the target there with warnings as errors: every anchor is found, it builds, `BoundShiftTests` passes, and the only reds beyond that tree's own are the three above (355 tests, 114 issues). Details in `kits/STB-07.5/today.txt`.
- **`Scripts/lint.sh`** exits 1, with identical output on the synced tree and on the final tree: rule C3 and rule C6 at `Tests/ZTronLPSimplexTests/UnscaledResolveTests.swift:1632-1633`. Not this group's file.
- **Not run:** the liveness and integration targets, the release corpus, Thread Sanitizer.

## STB-07.1: constants and `shiftBoundsToValues()`

**Built.**
- `SimplexEngine.swift`, after `fragilePivotLimit`: `static var shiftLimitFactor: Double { 100 }` and `static var phaseReturnLimit: Int { 100 }`, computed, each with what it protects.
- `SimplexEngine+Primal.swift`, before the mark of the primal loop: `shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double)`, 28 lines, one loop over the m basis positions, no literal tolerance.
- Two source files, as the group's header places them (§3.4 says one per step).

**Decisions.**
- An excess is a violation above the feasibility tolerance, which is what `primalInfeasibility` counts. The other reading (any value outside a bound) would shift under values the engine calls feasible.
- The limit is inclusive and relative to the working bound of the moment, as the row words it.
- `unabsorbed` is the largest excess left, 0 when none.
- Each variable is judged on its own: one within its limit is absorbed even when another is not.
- `boundsPerturbed` goes up only when a bound moved.
- A NaN value is no excess; an infinite value beside a finite bound returns `+∞`; an infinite bound has no excess. "Outside both bounds" cannot happen.
- Fixed variables are shifted like the others.

**Tests** (7; the stub returns `(0, 0)`):
- Red against the stub: `smallExcessesAreAbsorbed` (the row's), `theLimitIsInclusiveAndRelativeToTheBound`, `whatTheMeasureDoesNotCountIsNotShifted`, `eachExcessIsJudgedOnItsOwnAndTheLargestLeftIsReturned`, `demonstration_repeatedShiftsOfOneBoundAddUp`, `aShiftedFixedVariableIsNotFixedUntilTheTrueBoundsAreBack`.
- Green against the stub (a guard): `noExcessWithoutAFiniteBoundAFiniteValueAndABasicVariable`.

**The two refuted claims, shown by green tests.**
- Repeated shifts add up: five shifts, each at the limit of 1.19e-5, leave the working bound of a true bound of 1 at 1 − 5.96e-5; `removeBoundPerturbation` puts 1 back.
- A shifted fixed variable is not fixed. What reads `lower == upper` on the working bounds in the primal loop is `exchange`: the variable leaves as `.atLower`, not `.fixed`. With the true bounds back its value is right; its status inside the engine stays `.atLower`, and the reported basis says `.fixed` (`cleanedStatuses`).

## STB-07.2: the hook `phaseTwoDrift`

**Built.**
- `SimplexFaultInjection.phaseTwoDrift: (every: Int, amount: Double)?`, inserted after `skipRefinement`.
- `package var injectedDrifts`, inserted after `bestProgressValue`.
- `injectDrift(_:)` and its call at the top of the primal loop, with a local `lastDrift`.

**Decisions.**
- Which variable: the lowest basis position that sits on a finite working bound within the feasibility tolerance, lower bound first. No clock, and nothing drawn from `nextRandom()`, whose later draws size the perturbations.
- With no basic variable on a bound, nothing is pushed and the push stays due.
- "Every": at least that many iterations since the last push; a value below 1 counts as 1.
- The counter lives for the engine's life. Resetting it belongs in `run`, in `SimplexEngine+Driver.swift`, which is outside the group's files.
- I tried exempting passes on a fresh factorization and dropped it: in the one real-drift run I traced, the excess appeared on a fresh pass, when values were recomputed.

**Tests** (3):
- Red against the stub: `theDriftHookMovesABasicVariable` (the row's), `thePushGoesToTheLowestBasicVariableOnABound`.
- A guard: `nothingIsPushedWithoutABasicVariableOnABoundOrOutsidePhaseTwo`.

**Measured before STB-07.3.** On the first family member, phase-1 iterations go from 6 to 9 as given and from 7 to 12 scaled, and the run ends optimal. That is the "by returning to phase 1" of the row.

## STB-07.3: the block

**Built.**
- The block of `runPrimal`: shift, stay in phase 2 with nothing unabsorbed, otherwise return; the limit is `Self.phaseReturnLimit`.
- `infeasibility` is recomputed after the shift.
- `package var phaseOneReturns` counts actual returns: 100 at the failure, and the 101st excess throws.

**What is stale after a shift:** nothing. Values, duals, reduced costs, weights, statuses, basis and the rejected-column list are untouched (`aShiftMovesBoundsAndNothingElse`). A run shifted at every iteration is bounded by its iteration limit, as the block's comment says (`aRunPushedAtEveryIterationStillEnds`).

**Tests** (7):
- Red against the stub (which counts returns, does not shift, limit 25): `smallDriftStaysInPhaseTwo`, `aRunPushedAtEveryIterationStillEnds`, `aLargeExcessGoesBackToPhaseOneMoreThanTwentyFiveTimesIfItMust` (30 returns, optimal), `aRecomputationCanLeaveAnExcessBeyondTheLimit`, `insideACleanUpPassNothingIsShifted`, `demonstration_inARunShiftsOfOneBoundAddUpPastOneLimit`.
- A guard: `aShiftMovesBoundsAndNothingElse`.

**The row's test.** 20 LPs from `InstanceGenerator.constructedOptimum` (degenerate; 10 to 29 rows), each as given and scaled: 40 runs, all optimal to 1e-6, zero returns, every run pushed.

**"Zero returns" is true of the family, not of every LP.**
- I chose the seeds, among ten per size, so that runs are pushed.
- I replaced two first-chosen instances (seeds 1307 and 1907) because each returns once: after shifts, a recomputation on a fresh factorization leaves an excess of 2.8e-5 and 1.0e-4.
- Those two are kept as their own test, `aRecomputationCanLeaveAnExcessBeyondTheLimit`.

**The capped variant (not built).**
- In the row's runs, 8 of the 20 members as given end the primal loop with a working bound more than one limit from its true bound; the farthest is at 2.0 limits.
- Two pushes of the row's own 5e-6 on a bound of size up to 1 already cross it: their sum is the limit exactly and one rounding above it in `Double`.
- Under the capped rule those runs would refuse a shift and return, so "zero returns" would not hold on that family.
- The tests of STB-07.1, 07.4 and 07.5 would stand, except `demonstration_repeatedShiftsOfOneBoundAddUp`.

## STB-07.4: the end of the run (tests only)

**Tests** (4):
- `shiftsAreRemovedAtTheEnd` (the row's): the loop alone leaves shifted bounds on all 40 runs; after the whole run every working bound is the true one, the flag is down, and `Simplex.unscaledViolation` is `nil`.
- `whatAShiftLeavesOutsideTheTrueBoundsIsCleanedUpByTheDualMethod`: a 2 × 3 LP where a basic variable ends between its shifted and its true bound. The dual method repairs it, and with `cleanupIterationLimit = 0` the run fails with today's message.
- `demonstration_theFamilyNeedsNoCleanUpIteration`: measured, the family needs **0** clean-up iterations in its 40 runs.
- `aRunThatEndsOtherwiseAlsoGetsItsTrueBoundsBack`: an iteration-limit stop, and the 20 unbounded versions of the family (ray passes, point inside the true bounds).

The step has no code, so its tests are green on arrival. As evidence they can fail, three of them are red on the tree with STB-07.3's stub (`red.txt`); the dual clean-up test is a guard.

## STB-07.5: large drift (tests only)

**Tests.**
- `largeDriftStillFails` (the row's): assignment problems 5 × 5 (seed 4) and 6 × 6 (seed 2) under `(every: 1, amount: 1e-3)` end `numericalFailure("primal feasibility could not be maintained")` after exactly 100 returns and 101 pushes. Red on the tree with STB-07.3's stub (25 returns).
- `largeDriftElsewhereEndsAtTheOptimumOrFails`: not every run under that hook fails. Of 20 assignment problems, 2 fail as above, 3 end optimal by the primal method, and 15 end optimal through the dual method's second opinion. All optimal answers are at the optimum.
- `largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays`: 37 of the 40 family runs end optimal at the optimum. 3 end `infeasible` with a ray that passes `farkasCheck` (values 4e-19 and 7e-17): those generated instances are out of reach by one rounding of their own row bounds.
- `aRealDriftIsSolvedOnceTheCleanUpHasRoom`: the green companion of item 1, with the cap at 5,000.

**Finding outside my rows** (`anOptimalReachedUnderLargeDriftHoldsOnTheProblem`, red).
- Under `(1, 1e-3)`, a run with an iteration budget (as a node LP, so no refinement pass) ends `optimal` and "primal feasible" on a point that violates a row by 3.3e-3, 1.6e-3 from the optimum. 21 of the 40 family runs do the like.
- Cause, traced on one run: the loop returns `.optimal` on updated factors once its 8 verifications are spent, and the residual check, which fails on those values, is not due.
- A whole solve is right, because its refinement pass recomputes the vertex.
- The loop did this before bound shifting: the test's run has 14 returns.
- Raising 25 to 100 lets more runs get that far: the first family member failed at 25 and now ends "optimal" after 30.

## What no test shows

- **The stall perturbation after a shift.** The flag that says "bounds are shifted" is the one `runPrimal` reads as "do not perturb on a stall" (`!boundsPerturbed`). After one shift, `.onStall` no longer perturbs for the rest of that loop. I built no LP on which the primal method stalls for 1,000 iterations.
- **Real drift** beyond instance 5069; the rest is the hook.
- **A run that ends `unbounded` under shifted bounds** gets no clean-up (`conclude` restores and recomputes). The 20 unbounded runs are fine, but none leaves a basic variable between a shifted and a true bound.

## Offered, not built

- A switch for the capped rule.
- A switch for "shift only once the old path has returned N times". Every run the old code solved would then run as before, but the row's "zero returns" test could not hold under it.

## Housekeeping

- `pkg4` now holds the copy of today's checkout with the five kits applied, not the synced tree.
- The pristine trees per step are in `/private/tmp/claude-501/s/550132051203/scratchpad/stb07-trees` (42 MB) and can be deleted.
- After restoring an older tree into the scratch copy with `rsync -a`, `swift` did not rebuild; touch the restored files. Applying a kit with `edit.py` is not affected.
