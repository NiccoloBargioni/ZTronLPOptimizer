*Saved by the orchestrating session from the fix agent's messages: its full report first, then its two addenda.*

---

# STB-07 fix cycle report (bound shifting in the primal method)

**State at handback:** the kit is cut and both dry runs pass. Two things from the brief are **not done**:
- The final runs of the six test targets were started (`run-targets.sh final`) and had not finished when the report was due. The logs will be at `records/logs/final-*.log` and the summary at `records/logs/final-summary.txt`. No target-level comparison against the baseline is in this report.
- The warnings-as-errors build (`swift build --build-tests -Xswiftc -warnings-as-errors`) was not run.

**There is no `REPORT.md` file in the kit.** The harness refused to let a sub-agent write report `.md` files, so this message is the report.

**Kit:** `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb07-group/`
- `tests.patch`, `sources.patch`
- `lean/BoundShiftUnbounded.lean`
- `records/`
- `base/` = the checkout's `Sources/` and `Tests/`, re-synced. The other cycles' changes had landed: the STB-06 `conclude`, the stall rule, `PhaseOneRunTests`, `StallRuleTests`, `StartPerturbation*`. All my work was redone on this base; old-base records are in `records/oldbase/`.
- Drift re-checked just before the cut: none.
- Dry runs in the checkout, both passed: `patch -p1 -E --no-backup-if-mismatch --dry-run < tests.patch`, then the same for `sources.patch`.
- `tests.patch` alone compiles against the base sources (that is the red run).

**Scratch tree:** `/private/tmp/claude-501/s/550132051203/scratchpad/pkg4`

## Findings

| # | finding · kind | what was done | tests (all in `Tests/ZTronLPSimplexTests/BoundShiftTests.swift` unless named) | red | green | Lean |
|---|---|---|---|---|---|---|
| 1 | "unbounded" concluded under shifted bounds, on a point outside the true bounds · unsound claim | In `drive`, when the status is `.unbounded` and `boundsPerturbed` is set: `removeBoundPerturbation()`. If `primalInfeasibility().max > 0`: `lastPrimalRay = nil`, then `runPrimalCleanup` decides on the true bounds. It honours `faults.cleanupIterationLimit` and calls `warnIfLong`. An `.infeasible` from it still needs `certifyInfeasibility` in `conclude`. | `anUnboundedEndUnderAShiftHoldsOnTheTrueBounds` (goes through `drive` + `conclude` as `run` does; `prepare` would undo a planted shift)<br>`anUnboundedEndUnderAShiftOnAPointOutsideIsDecidedAgainOnTheTrueBounds`<br>`anUnboundedEndUnderAShiftThatLeavesAFeasiblePointStandsAsItIs` (confirmation: same iterations, same ray)<br>`aWholeRunOnTheModelOfFindingOneAnswersInfeasible`<br>`aRunThatEndsOtherwiseAlsoGetsItsTrueBoundsBack` (existing) | `records/finding1-red.txt` | `records/finding1-green.txt` | all 16 theorems of `BoundShiftUnbounded.lean`. The repair rests on `shift_keeps_rays`, `shifted_ray_proves_unbounded_iff_feasible`, `shifted_ray_with_a_true_point`, `an_unbounded_relaxation_proves_nothing`. |
| 1′ | STB-01 finding F4's test stopped recording its known issue · baseline finding test turned green by the repair of finding 1 | `withKnownIssue` wrapper removed. Assertion `Self.theAnswerIsNotUnbounded(answer.status, …)` unchanged; name unchanged; doc extended. | `findingF4AClaimMadeOnPerturbedBoundsHasNoFeasiblePoint` (`UnboundedClaimTests.swift`) | `finding1-red.txt` (4× `status != .unbounded`) | `finding1-green.txt` | as row 1 |
| 2 | the primal loop trusts "optimal"/"unbounded" on updated factors once the 8 verifications are spent · defect | Optimal exit: `factor.updatesSinceRefactor > 0 && (verifications < 8 \|\| (phase == 2 && !residualIsAcceptable()))`.<br>Unbounded exit: `… && (verifications < 8 \|\| !residualIsAcceptable())`.<br>Termination: `refactorize()` empties the eta file, so a further pass needs a pivot. Each pivot counts an iteration (bounded by the iteration limit), the gate ticks, and `checkResidual` throws after 3 failures in a row. | `anOptimalReachedUnderLargeDriftHoldsOnTheProblem`: green with its body unchanged, moved from `BoundShiftFindingTests.swift` (file deleted)<br>`largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays` (row 2′)<br>`aLargeExcessGoesBackToPhaseOneMoreThanTwentyFiveTimesIfItMust` (doc number 30 → 42 only) | `finding2-red.txt` | `finding2-green.txt` | none |
| 2′ | **an existing test turned red through the repair of finding 2** · finding of this cycle | `largeDriftOnTheFamilyEndsAtTheOptimumOrProvesWhatItSays`: 15 of its 40 whole runs under `(every: 1, amount: 1e-3)` now end `numericalFailure("primal feasibility could not be maintained")` after exactly 100 returns.<br>Every one of the 15 had ended "optimal" only through the defective exit (measured: one exit on updated factors with the residual refused); the refinement pass of a whole run then repaired the vertex.<br>Changed as asserting the defect's outcome.<br>Old: `default: Issue.record(…)` for any status other than optimal or infeasible.<br>New: `case .numericalFailure(let message): failures += 1; #expect(message == Self.notMaintained && run.returns == 100)`, plus `#expect(failures == 15)`. `infeasible >= 1 && infeasible <= 4` kept. | same test | `records/oldbase/finding2-existing-test-red.txt` | `finding2-green.txt` | none |
| 2″ | departure from the brief · choice | The residual condition at the optimal exit is limited to phase 2. With the brief's literal condition, `largeDriftElsewhereEndsAtTheOptimumOrFails` went from 2 to 14 failures of 20, and the family test to 17 failures and 0 infeasible. Phase 1's exit claims nothing unchecked: `.infeasible` goes through `certifyInfeasibility`, and "feasible" leads to phase 2, whose exit is checked. | mutant m2p | `mutants.tsv` | — | none |
| 3 | `removeBoundPerturbation` leaves a shifted fixed variable at a bound, with a stale basis hash · defect | For each nonbasic `j`, `status[j] = nonbasicStatus(j, preferred: status[j])` before `placeNonbasic(j)`, then `rebuildHash()`. Doc corrected. | `aShiftedFixedVariableIsNotFixedUntilTheTrueBoundsAreBack`: assertion added. Old: only a comment saying its status "stays that of a bound". New: `#expect(kept == .fixed, …)`.<br>`aFixedVariableShiftedUpwardIsFixedAgainWithTheHashOfItsBasis`<br>`removingTheOlderBoundPerturbationKeepsEveryStatus` (a `perturbBounds` removal keeps every status) | `finding3-red.txt` | `finding3-green.txt` | none |
| 4 | test gap: absorbed shifts must not count against the return limit | `assignment(size: 35, seed: 1)`: 172 pushes, 2 returns | `manyAbsorbedShiftsDoNotEndTheRun` | — | `gaps-and-demonstrations-green.txt` | none |
| 5 | test gap: in the old set-up "last" and "largest" excess were the same | Set-up changed. Old: `lowerOnly = 1 − 1e-3`, `boxed = 8 + 2e-3`. New: `lowerOnly = 1 − 2e-3`, `boxed = 8 + 1e-3`. Expectation unchanged (2e-3). | `eachExcessIsJudgedOnItsOwnAndTheLargestLeftIsReturned` | — | same | none |
| 6 | wording · doc of `shiftLimitFactor` | Now reads "An excess beyond it is not absorbed; phase 1 repairs it." | `demonstration_anExcessBeyondTheLimitIsNotAbsorbedAndPhaseOneRepairsIt` | — | same | none |
| 7a | measurement: returns to phase 1 of instance 5069 before shifting | **Shifting off** (temporary `true \|\|`, scratch only): 14 returns, all in the main loop (iterations 44…387); 396 iterations; optimal.<br>**Shifting on:** 3 returns in the main loop + 15 in a suppressed pass; 1518 iterations.<br>"Shift only after N returns" leaves 5069 unchanged for N ≥ 14. N in 14…24 also lets the ten sweep runs with 25 returns shift. | none possible without a switch | — | `records/item7a-5069-returns.txt` | none |
| 7b | demonstration: after one shift the bounds count as perturbed for the rest of the loop | Green test; `perturbBounds` raises the same flag | `demonstration_afterOneShiftTheBoundsCountAsPerturbedForTheRestOfTheLoop` | — | `gaps-and-demonstrations-green.txt` | none |

**What `run` returns on the review's model** (`unboundedOnlyUnderTheShift`): `.infeasible`, with a dual ray that passes `farkasCheck`. This holds for both methods, presolve on and off, before and after the repair (the test is green on the red state too). A whole run makes no shift on this model; the shifted state is only reached by planting it.

## Mutants (`records/mutants.tsv`)

The file `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift` had sha256 `deaaa78892a4adbedfbd0b579e7cbdb72dba32bda48d51f12bb926f5b59900f8` before every mutant and the same value after it was undone.

| mutant | line(s) | killing test | old tests | new tests |
|---|---|---|---|---|
| m4: `phaseReturns += 1` and its throw moved above the `if` | 757–761 | `manyAbsorbedShiftsDoNotEndTheRun` | survived | killed (3 issues) |
| m5: `unabsorbed = below` / `unabsorbed = above` | 667, 674 | `eachExcessIsJudgedOnItsOwnAndTheLargestLeftIsReturned` | survived | killed (1 issue) |
| m3h: `rebuildHash()` removed | 627 | `aFixedVariableShiftedUpwardIsFixedAgainWithTheHashOfItsBasis` | survived | killed (1 issue) |
| m2p: residual check also in phase 1 | 793 | `largeDriftElsewhereEndsAtTheOptimumOrFails` and the family test | killed | killed |

"Survived" means the same failing set as the reference run of the old tests on the repaired sources: the family test, 15 issues, as in row 2′.

## Files changed or created

- `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`: `drive` only (doc + the block before `guard status == .optimal`).
- `Sources/ZTronLPSimplex/SimplexEngine+Primal.swift`: `removeBoundPerturbation` (statuses, `rebuildHash`, doc), and the optimal and unbounded exits of `runPrimal` (conditions + comments).
- `Sources/ZTronLPSimplex/SimplexEngine.swift`: doc of `shiftLimitFactor` only.
- `Tests/ZTronLPSimplexTests/BoundShiftTests.swift`: rows 2′, 3, 5 and the doc of `aLargeExcess…` changed; a new extension with `unboundedOnlyUnderTheShift`, 9 new tests and the moved one. The suite goes from 26 to 36 tests.
- `Tests/ZTronLPSimplexTests/BoundShiftFindingTests.swift`: deleted.
- `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift`: the F4 test unwrapped.
- `lean/BoundShiftUnbounded.lean`: new, and not in the patches. The code and tests cite it as `verification/lean/BoundShiftUnbounded.lean`, so it should be placed there.

## Commands and counts

- **Baseline** on the re-synced base (`records/baseline.txt`):

| target | tests | suites | result |
|---|---|---|---|
| Simplex | 424 | 50 | 114 issues (89 known) |
| Branch and bound | 234 | 52 | 29 issues (28 known) |
| Interior point | 86 | 24 | passed, 8 known |
| Integration | 23 | 7 | passed, 14 known |
| Optimizer | 55 | 16 | passed |
| CP-SAT | 115 | 16 | passed, 4 known |

- **Red**, base sources + tests: `swift test --filter 'BoundShift|UnboundedClaimTests'` → 81 tests in 2 suites, 82 issues (68 known). The failures are exactly the red tests of findings 1, 1′, 2 and 3, plus the changed family test (`failures == 15`, 0 measured). Log: `records/logs/red-boundshift.log`.
- **Green:** `swift test --filter 'BoundShift|RefinementBasisSwapTests|UnboundedClaimTests|UnboundedObjectiveTests'` → 90 tests in 5 suites passed, 68 known issues; second line "7 tests in 1 suite passed with 8 known issues". Log: `records/logs/green-filter.log`.
- **Six targets with the repair:** still running at handback.
- **Warnings-as-errors build:** not run.

## Lean

`cd <kit>/lean && /opt/homebrew/bin/lean BoundShiftUnbounded.lean` with Lean 4.36.0: exit 0, `sorry` count 0. All 16 `#print axioms` lines are within {propext, Classical.choice, Quot.sound} (`recedes_of_same_bounds_exist`: propext and Quot.sound only). Record: `records/lean-BoundShiftUnbounded.txt`; file sha256 `b282d332bc25212092a831a649c56e5fcbdd755b4c1b99a21fea2c03ecb16dba`.

## What a healthy case pays

Measured on the old base, with base and repair compared on the same base; tables in `records/measurements-before-after.txt` (42 of 233 runs changed, all under the hook `(1, 1e-3)`).

- **Repair 2:**
  - Netlib, 26 primal runs: identical iterations and refactorizations; 0 extra residual passes.
  - Family with no hook and with the small hook (80 runs): identical.
  - Instance 5069: 1 extra residual pass (accepted); 1518 iterations and 65 refactorizations unchanged.
  - Branch and bound, 6 searches: identical nodes and LP iterations.
  - Unbounded exit: 0 extra passes everywhere measured.
  - Under the hook `(1, 1e-3)` with an iteration budget (node-LP-like), 40 runs:
    - before: 21 "optimal" answers that violate the problem;
    - after: none. 6 become correct optima, at higher iteration counts (92→124, 49→80, 182→504, 188→400, 293→694, 87→192), and 15 become `numericalFailure`.
  - Whole runs under `(1, 1e-3)` (family): optimal / infeasible / failed went from 37/3/0 to 22/3/15.
  - Assignment problems under `(1, 1e-3)`: unchanged.
- **Repair 1:** the 20 unbounded family runs keep the same status, iterations, refactorizations and ray hashes. 10 of them end with the bounds perturbed; none needs the clean-up (infeasibility 0 after removal). The cost is one `removeBoundPerturbation` and one `primalInfeasibility()` per such end.
- **Repair 3:** one `nonbasicStatus` per nonbasic column and one `rebuildHash` per removal. Not timed separately; netlib iteration counts are identical.

## Noticed beyond the brief

- The dual loop's "no infeasible row → optimal" exit (`SimplexEngine+Dual.swift`, about lines 473–489) has the same shape as finding 2. There is no dual-side drift hook, so no test can show it.
- The §4.1 sentence and `m10c_the_point_is_outside` now describe less than the code does: an unbounded claim made on perturbed bounds is decided again on the true bounds.
- Reduced-cost fixing reads the unchecked node objective (`TreeSearch.swift:387`), from the review.
- An open choice, offered and not built: a switch to keep the 15 hooked whole runs that now fail, for example by handing a refused optimal exit with a small primal violation to refinement instead of phase 1.

## What no test shows

- 7a's count with shifting off (it needs a source edit or a switch).
- The dual-side counterpart of finding 2.
- The time cost of repair 3.
- The healthy-case measurements on the re-synced base (they were taken on the old base).
- The six-target comparison and the warnings-as-errors build (still pending, see the top).

---

# STB-07 fix cycle: the full report was delivered once; this adds the Simplex target result

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb07-group/`. The findings table, mutants, Lean record, costs and file list are in the report already delivered.

## Simplex target compared with the baseline

Command: `swift test --filter ZTronLPSimplexTests`.

| | tests | suites | issues | known issues |
|---|---|---|---|---|
| Baseline (re-synced base) | 424 | 50 | 114 | 89 |
| With the repair | 433 | 49 | 108 | 85 |

- **No new failure.**
- **No longer failing:**
  - the `BoundShiftFindingTests` suite, which was deleted after its only test moved;
  - `anOptimalReachedUnderLargeDriftHoldsOnTheProblem`, now in `BoundShiftTests` and green.
- **Known issues 89 → 85:** STB-01 finding F4's 4 known issues are gone. That test now runs without its `withKnownIssue` wrapper and is green.
- **9 more tests, one suite fewer:** the new tests of this cycle, and the removed `BoundShiftFindingTests` suite.
- **Still failing, as in the baseline:**
  - CheckedDualBound, LargeTermRow and StartPerturbation finding suites;
  - `StartPerturbationTests`, including `theFirstDualStallRuleAnswersUnderAutomatic` and `thePrimalStallRuleAnswersUnderAutomatic`;
  - the other baseline tests.

Logs: `records/logs/final-ZTronLPSimplexTests.log` and `records/logs/baseline-ZTronLPSimplexTests.log`.

## Still not done

- The other five targets (branch and bound, interior point, integration, optimizer, CP-SAT) were still running. Their results will be in `records/logs/final-summary.txt`.
- The warnings-as-errors build was not run.
- There is no `REPORT.md` file in the kit: the harness does not let a sub-agent write report files, so the report is the message.

---

# STB-07 fix cycle: addendum, branch-and-bound result (the full report and the Simplex result were delivered earlier)

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb07-group/`.

**Branch-and-bound target:** no change from the baseline. `swift test --filter ZTronLPBranchAndBoundTests` gives 234 tests in 52 suites, 29 issues (28 known). The failing set is identical to the baseline's, which is only `RootPointLengthFindingTests`. Logs: `records/logs/final-ZTronLPBranchAndBoundTests.log` and `records/logs/baseline-ZTronLPBranchAndBoundTests.log`.

**Simplex target:** as already reported. 424 tests / 50 suites / 114 issues (89 known) before, 433 / 49 / 108 (85 known) after. There is no new failure. The only tests that stopped failing are the moved `anOptimalReachedUnderLargeDriftHoldsOnTheProblem` and the deleted `BoundShiftFindingTests` suite. STB-01 F4's 4 known issues are gone; that test now runs unwrapped.

**Still not done:**
- Interior point, integration, optimizer and CP-SAT were still running at handback. I stopped watching them, but the runs go on and write to `records/logs/final-summary.txt` and `records/logs/final-<target>.log`. Compare each against `records/logs/baseline-<target>.log` with `failset.sh`.
- The warnings-as-errors build (`swift build --build-tests -Xswiftc -warnings-as-errors`) was not run.
- There is no `REPORT.md` file in the kit; the report is the earlier message.
