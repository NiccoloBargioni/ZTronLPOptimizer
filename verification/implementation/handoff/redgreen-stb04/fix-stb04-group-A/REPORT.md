*Saved by the orchestrating session from the fix agent's final message (first report; a short second one follows the three decisions on tests its repairs turned red).*

---

# Fix cycle of the closing review of group STB-04, group A (2026-12-09)

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb04-group-A/` (holds `tests.patch`, `sources.patch`, `lean/`, `records/`). Scratch copy: `/private/tmp/claude-501/s/550132051203/scratchpad/pkg2`. The checkout was not touched.

REPORT.md is not in the kit: the harness refused to let me write a report file. This message is its content.

## Findings

| Finding | Kind | Done | Tests | Red record | Green record | Lean |
|---|---|---|---|---|---|---|
| A1 (closing finding 1) | defect | `refineResidual` keeps the basic values it started from and puts them back unless both hold: every basic value is finite, and the largest excess over the working bounds is ≤ max(`tol.primalFeasibility`, the start's largest excess). New `SimplexEngine.basicExcess()` tests finiteness explicitly. The row's loop is unchanged | Moved unchanged into `ResidualRefinementTests`: `afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds` (×2), `aFiniteResidualLeavesEveryValueFinite`. New: `onTheHilbertFamilyEveryCorrectionIsKept` (80 runs), `aCorrectionThatLeavesABoundIsPutBackBitForBit` (×2), `aCorrectionThatIsNotFiniteIsPutBackBitForBit` | records/A1-red.txt | records/A1-green.txt | ResidualRefinementGuard.lean, 17 theorems: guarded_is_loop_or_start, guarded_keeps_an_acceptable_correction, guarded_keeps_a_correction_within_tolerance, guarded_puts_back_the_start, guarded_excess_bound, guarded_stays_within_tolerance, guarded_finite, guarded_never_above_the_unguarded_bound, excess_bound_is_not_the_tolerance, unguarded_loop_can_leave_the_tolerance, finiteness_must_be_tested, coordExcess_nonneg, excess_nonneg, coordExcess_le_iff, excess_le_iff, guarded_every_coordinate_within, guarded_every_coordinate_within_tolerance |
| A2 (STB-04.7 finding 4) | defect | Built the preferred option: when `factor.updatesSinceRefactor > 0`, `refineResidual` factors the same basis afresh with `factor.refactor(basic: head, lp:)`. It does not use `refactorize()`, which can swap columns. If the refactorization throws, `hasFactor = false`, nothing is corrected, and the answer stands | `theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates`, moved unchanged into `ResidualRefinementTests` | records/A2-red.txt | records/A2-green.txt; cost: records/A2-cost.txt | Cites the existing `inexact_solve_leaves_the_difference_of_the_matrices` (verification/lean/ResidualCorrection.lean) |
| A3 (closing finding 2) | unsound claim | New `CompiledLP.compensatedRowActivity(at:)` (package). It reuses Core's `CompensatedSum` from FarkasCertificate (`private` → internal; no third copy) and returns the plain `high` where the value is not finite. `maxViolation(at:)` and `Simplex.roundingFloorWarning` both read it. `rowActivity` is unchanged | `ViolationTests.theRowMeasureIsRightToTheRowsRoundingFloor` (row that holds; mirror row; pair = 5e-4). `ViolationTests.theRowMeasureIsTheExactExcessToHalfTheFloor` (400 seeded rows against `ExactSum`; also asserts the plain sum is off on at least one row). `RoundingFloorWarningTests.theRecordAndTheWarningMeasureRowsRightToTheirFloor` (end to end through `Simplex().solve`, both methods, presolve on and off) | records/A3-red.txt | records/A3-green.txt; timing: records/A3-timing-debug.txt, records/A3-timing-optimized.txt | CompensatedRowActivity.lean, 9 theorems: addProduct_value, accumulate_is_exact, row_value_is_exact, high_is_the_plain_sum, rowExcess_nonneg, violation_lipschitz, holding_row_measured_within_error, missed_row_measured_within_error, plain_sum_can_miss_the_exact_value. The final rounding is an assumption, measured by the 400-row test |
| A4 (closing finding 3) | defect, low | `refine` calls `refineResidual()` first, then computes the "moved the solution by up to" and "a violation of … remains" warnings. In "remains", the primal part is the answer's `basicExcess()` (∞ if a value is not finite) and the dual part is the start's (the loop moves no duals) | `theViolationTheWarningNamesIsTheAnswers` (×2, the reviewer's model; red before, green by A1 alone). `onTheFamilyTheViolationTheWarningNamesIsTheAnswers` and `theMoveTheWarningNamesIsTheAnswers` (both still red after A1 and A2, green after A4) | records/A4-red.txt | records/A4-green.txt | none |
| A5 (closing finding 4) | test gap + hook | `SimplexFaultInjection.skipResidualRefinement` (package, default false), read first in `refineResidual`, which then does nothing, not even the refactorization | `CrossoverRefinementTests.aCrossoverThatKeepsItsBasisEndsOnTheRefinedVertex`. `ResidualRefinementTests.whereRoundingLeavesNothingToRefineTheAnswerEndsOnTheLoop` (×2; Hilbert order 6, free columns, size 1e6; the exit condition asserted). `ResidualRefinementTests.anAcceptedPassEndsOnTheLoop` | records/A5-red.txt (hook declared, not read) | records/A5-green.txt; records/mutants.tsv | none |
| A6 (closing finding 6) | named constants | `SimplexEngine.residualRefinementFall` (internal `static var … { 4 }`, the same form as `residualRefinementPasses`), read by the loop. `CompiledLP.roundingFloorUnits` (package `static let` 4.0), read by `roundingFloors`. Each has a comment saying what it protects. Neither is public | `theFallTheLoopAsksForIsTheNamedFactor`, `theRoundingFloorIsTheNamedNumberOfUnits` | None possible (the tests read the new names): records/A6-tests-only.txt | records/A6-green.txt | none |
| A7 (STB-04.4 findings 1 and 8) | defect | In `roundingFloorWarning`: `guard x[j].isFinite` for every column, the same on both sides (finding 8). New parameter `presolve: Presolve? = nil`: rows presolve removed (not in `rowOrigin`) are not judged again by the engine's rule, but can still be named as the worst row. Passed at `case .solved` and in `postsolved` (finding 1, on both paths) | Moved unchanged into `RoundingFloorWarningTests`: `anOptimumThatMissesARowByMoreThanTheThresholdCarriesAWarning` (×2), `aPointWithACoordinateOfPlusInfinityEarnsNoWarning`. New: `anOptimumWhoseRowPresolveAcceptedEarnsTheWarningAfterAReducingPresolve` (×2, through `postsolved`), `withoutPresolveThatModelIsNotAnOptimum` (×2, green throughout). File `RoundingFloorWarningFindingTests.swift` removed | records/A7-red.txt, records/A7-red-postsolved.txt | records/A7-green.txt | none |
| A7, `LargeTermRowFindingTests` (3 tests) | not what §4.3 says | Left red, unchanged; options below | — | records/A7-red.txt | still red (records/A7-green.txt) | — |

Constant names for §4.9: `SimplexEngine.residualRefinementFall` (4) and `CompiledLP.roundingFloorUnits` (4).

## Existing tests the repairs turned red (left unchanged)

| Test | Turned red by | Cause | Options |
|---|---|---|---|
| `RefinementBasisSwapTests.aBasisTheFactorizationAcceptsIsLookedAtAsBefore` (RefinementBasisSwapTests.swift:148) | A2 | `refined.calls == reference.calls + 1` is now +2. The test double `StagedBasis` never reports a fresh factorization (`updatesSinceRefactor ≥ 1`), so `refineResidual` factors once more. Status, basis, x and the absence of warnings are unchanged | (1) Expect +2 and say why (one line). (2) Make `StagedBasis` report fresh after a refactor; this changes the premise the suite's other tests rely on. An engine-side flag would not help: `theLoopDoesNotSolve…` updates through `engine.factor` directly |
| `ResidualRefinementTests.demonstration_underTheFloorTheRefinedViolationIsSometimesAboveTheUnrefinedOne` (RefinementTests.swift:504) | A3 | With the exact measure, the refined violation is above the unrefined one in 0 of 40 runs, where there were 8. Those 8 were the plain sum's rounding. Under mutant (b) the test passes again | (1) Retire it, and decide whether `theResidualIsRefinedToTheFloor` can read "not above" without the floor. (2) Turn it into a demonstration of the change: plain `rowActivity` against `maxViolation` |
| `NonConvergenceTests.theModelsAreFeasible` (ZTronLPInteriorPointTests, NonConvergenceTests.swift:26) | A3 | The test's oracle says x = 1 meets H·x = b exactly. That is true only of the plain sum: the generator's b is the plain column-order sum. Computed exactly (with fractions, orders 6 and 7), x = 1 misses a row by up to 4.44e-16; the floor is 1.78e-15 | (1) Compare with the rows' rounding floors. (2) Build b with a compensated sum in `InstanceGenerator.hilbert`. Not advised: it moves the right-hand side of every Hilbert model by up to an ulp, which affects the bit-for-bit tests and the README tables |

## LargeTermRowFindingTests: options and cost (left red)

**`theStatusOfAModelDoesNotDependOnPresolve`** asks for a change of status. With presolve the answer is "optimal" under presolve's rule, tol × (1 + t); without presolve it is "infeasible", with the engine's certificate. Options:
- (a) Presolve's empty-row and redundant-row acceptance uses the engine's tol × max(1, t). Cost: models between the two rules change status, and PresolveTests need review.
- (b) An answer presolve accepted outside the engine's rule is solved again without presolve, as the `.infeasible` path already does. Cost: a second solve on those models only.
- (c) Keep the dependence and document it. The two rules differ by a factor (1 + t)/max(1, t) ≤ 2.

**`aViolationThatNothingCanMoveIsNotBlamedOnConditioning`** asks for different wording in a public warning. Options:
- (a) A separate wording when the condition estimate is 1 or no structural column is basic. Cost: one branch.
- (b) Drop the clause "the problem is ill-conditioned".

**`aBasisWithAConditionEstimateOfOneIsNotCalledIllConditioned`**: `warnIfIllConditioned` warns when κ·ε·10 > tol, which holds even for κ = 1 once tol < 2.2e-15. Options:
- (a) Compare against max(tol, a named multiple of ε).
- (b) Require κ above a named floor.
- Neither costs anything at run time, but either changes a warning's rule that §4.3 does not cover.

## Where I would have chosen otherwise

- **A7:** I built "rows presolve removed are not judged again" rather than "no rule check for any optimal answer". The second would also give the warning to kept near misses outside the rule, which §4.3 does not say.
- **A1:** I kept the brief's design. The put-back looks at bounds only, so a correction that stays within bounds but raises the residual is kept. `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` therefore stays red; that is the owner's choice of loop.
- **A2 to A6:** none.

## Files changed

- `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`: A1 put-back and `basicExcess()`; A2 fresh factorization; A4 warnings after the loop; A5 hook read; A6 `residualRefinementFall`; doc comments of `refineResidual` and `refine`.
- `Sources/ZTronLPSimplex/SimplexEngine.swift`: `SimplexFaultInjection.skipResidualRefinement` (A5).
- `Sources/ZTronLPCore/Model/CompiledLP.swift`: `compensatedRowActivity(at:)`, read by `maxViolation` (A3); `roundingFloorUnits`, read by `roundingFloors` (A6).
- `Sources/ZTronLPCore/Model/FarkasCertificate.swift`: `CompensatedSum` changed from private to internal, with its doc comment (A3).
- `Sources/ZTronLPSimplex/Simplex.swift`: the warning reads the compensated activities (A3); finiteness guard, `presolve:` parameter, both call sites and docs (A7).
- `Tests/ZTronLPCoreTests/ViolationTests.swift`: 3 tests (A3 ×2, A6), helper `wide`, `import ZTronLPTestSupport`.
- `Tests/ZTronLPSimplexTests/RefinementTests.swift`: 3 finding tests moved into `ResidualRefinementTests` with bodies unchanged; 9 new tests (A1 ×3, A4 ×3, A5 ×2, A6) and their helpers.
- `Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift`: 3 new tests (A3 end to end, A7 ×2); 2 finding tests moved in unchanged; the header sentence about the finding suite.
- `Tests/ZTronLPSimplexTests/RoundingFloorWarningFindingTests.swift`: removed. Apply the patch with `patch -p1 -E`; plain `patch -p1` leaves an empty file.
- `Tests/ZTronLPInteriorPointTests/CrossoverRefinementTests.swift`: 1 new test (A5(i)), helper `crossoverEngine`.

`tests.patch` alone does not compile against the base sources. It needs three declarations, which the tests-only state had and did not read: `SimplexFaultInjection.skipResidualRefinement`, `SimplexEngine.residualRefinementFall`, `CompiledLP.roundingFloorUnits`.

Dry runs (records/dry-runs.txt): `cd /Users/admin/Documents/ZTronLPOptimizer && patch -p1 --dry-run < <kit>/tests.patch` exits 0 (5 files); the same with `sources.patch` exits 0 (5 files).

## Filter commands and counts

All runs are `swift test --skip-build --filter …` in the scratch copy.

| State | Filter | Count |
|---|---|---|
| baseline | `'ZTronLPSimplexTests\.'` | 247 tests, 120 issues (89 known) |
| baseline | `'ZTronLPCoreTests\.'` | 513 tests, 32 issues (18 known) |
| baseline | `'ZTronLPInteriorPointTests\.'` | 83 passed, 8 known |
| baseline | `'ZTronLPBranchAndBoundTests\.'` | 232 passed, 28 known |
| baseline | `'ZTronLPOptimizerTests\.'` | 55 passed |
| baseline | `'ZTronLPIntegrationTests\.'` | 23 passed, 14 known |
| baseline | `'ZTronLPCPSATTests\.'` | 115 passed, 4 known |
| baseline | `'ZTronLPTestSupportTests\.'` | 37 passed |
| baseline | `'ZTronLPConditioningTests\.'` | 37 passed |
| tests only | `'ZTronLPSimplexTests\.'` | 257 tests, 170 issues (89 known) |
| tests only | `'ZTronLPCoreTests\.'` | 516 tests, 43 issues (18 known) |
| tests only | `'ZTronLPInteriorPointTests\.'` | 84 tests, 9 issues (8 known) |
| A1 | `'ZTronLPSimplexTests\.(ResidualRefinementTests\|ResidualRefinementFindingTests\|ResidualCorrectionTests\|RefinementTests)'` | 37 tests, 23 issues |
| A2 | same filter | 37 tests, 22 issues |
| A3 | `'ZTronLPCoreTests\.(ViolationTests\|maxViolation\|MaxViolationTests)'` | 18 passed |
| A3 | `'ZTronLPSimplexTests\.RoundingFloorWarning'` | 21 tests, 3 issues (A7's) |
| A4 | refinement filter | 37 tests, 5 issues |
| A5 | refinement filter | 37 tests, 2 issues |
| A5 | `'ZTronLPInteriorPointTests\.CrossoverRefinementTests'` | 5 passed |
| mutant (a) | refinement filter | 37 tests, 4 issues |
| mutant (a) | crossover filter | 5 passed |
| mutant (b) | refinement filter | 37 tests, 29 issues |
| mutant (b) | crossover filter | 5 tests, 10 issues |
| A6 | `'ZTronLPSimplexTests\.(ResidualRefinementTests\|RoundingFloorWarningTests)'` | 39 tests, 1 issue |
| A6 | Core Violation filter | 18 passed |
| A7 red | `'ZTronLPSimplexTests\.RoundingFloorWarning'` | 23 tests, 5 issues |
| A7 green | `'ZTronLPSimplexTests\.(RoundingFloorWarning\|LargeTermRow)'` | 26 tests, 8 issues (LargeTermRowFindingTests) |
| final | `'ZTronLPCoreTests\.'` | 516 tests, 32 issues (18 known); same failing set as baseline |
| final | `'ZTronLPSimplexTests\.'` | 259 tests, 113 issues (89 known) |
| final | `'ZTronLPInteriorPointTests\.'` | 84 tests, 11 issues (8 known); new red: `theModelsAreFeasible` |
| final | `'ZTronLPBranchAndBoundTests\.'` | 232 passed, 28 known |
| final | `'ZTronLPOptimizerTests\.'` | 55 passed |
| final | `'ZTronLPIntegrationTests\.'` | 23 passed, 14 known |
| final | `'ZTronLPCPSATTests\.'` | 115 passed, 4 known |
| final | `'ZTronLPTestSupportTests\.'` | 37 passed |
| final | `'ZTronLPConditioningTests\.'` | 37 passed |

Final Simplex target compared with baseline:
- **No longer failing (5):** the 3 STB-04.7 finding tests and the 2 STB-04.4 finding tests.
- **Newly failing (2):** `aBasisTheFactorizationAcceptsIsLookedAtAsBefore` and `demonstration_underTheFloor…`.
- **Still failing:** `CheckedDualBound*`, `LargeTermRowFindingTests`, `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun`.

Not run, because nothing in them was touched: `ZTronLPNumericsTests`, `ZTronLPLivenessTests`, `ZTronLPMetalTests`.

Last build: `swift build --build-tests -Xswiftc -warnings-as-errors` ended "Build complete!" with no error and no warning (records/warnings-as-errors.txt). The exit status was not captured, because the shell is zsh.

Mutants (records/mutants.tsv; sha256 `cc057e00…f16c` before and after restore, for both):
- (a) the call at the exit "rounding at the level of the tolerances" removed: killed by `whereRoundingLeavesNothingToRefineTheAnswerEndsOnTheLoop`.
- (b) `if !accepted { refineResidual() }`: killed by `anAcceptedPassEndsOnTheLoop` (28 issues) and `aCrossoverThatKeepsItsBasisEndsOnTheRefinedVertex` (10 issues).

## Lean

- `lean/ResidualRefinementGuard.lean`: `/opt/homebrew/bin/lean ResidualRefinementGuard.lean`, Lean 4.36.0, exit 0, no `sorry` (records/lean-ResidualRefinementGuard.txt). Axioms: at most `propext`, `Classical.choice`, `Quot.sound`; some theorems use only `propext` and `Quot.sound`.
- `lean/CompensatedRowActivity.lean`: `/opt/homebrew/bin/lean CompensatedRowActivity.lean`, Lean 4.36.0, exit 0, no `sorry` (records/lean-CompensatedRowActivity.txt). Axioms: `propext`, `Classical.choice`, `Quot.sound`.
- The source doc comments cite `verification/lean/ResidualRefinementGuard.lean` and `verification/lean/CompensatedRowActivity.lean`; the kit's files belong at those paths.

## What a healthy case pays

**A1:** per `refineResidual` call, one array of m doubles and two O(m) passes, with no solve. The put-back fired in 0 of 80 Hilbert runs (orders 6 to 10, at the vertex and disturbed).

**A2:** one factorization, only where the loop is reached on updated factors. With real factorizations that happens only after an accepted pass. On the Hilbert family (orders 6 to 14, 4 forms, both methods, 72 runs) no run reaches it and no refactorization is added (records/A2-cost.txt).

**A3:** m × 16 bytes instead of m × 8, and per nonzero one FMA plus a two-sum. Timing of `maxViolation`, before → after:

| Build | Shape | Before | After | Ratio |
|---|---|---|---|---|
| debug, median of 5 | 1M nonzeros, sparse | 0.482 s | 0.557 s | 1.16× |
| debug, median of 5 | 4M nonzeros, dense | 1.098 s | 1.344 s | 1.22× |
| `swiftc -O` copy of both loops, median of 7 | 1M nonzeros, sparse | 2.42 ms | 2.28 ms | 0.94× |
| `swiftc -O` copy of both loops, median of 7 | 4M nonzeros, dense | 2.48 ms | 5.74 ms | 2.32× |

The warning path reads the same activities.

**A4:** nothing on the accepted branch; one O(m) pass on the branch where the pass gives up.

**A5:** one Bool read per call.

**A6:** nothing.

**A7:** only on the warning path (`violation.rows > 1e-6`): one Bool per row and one `isFinite` per column.

## Noticed beyond the brief (no repair)

- Comments in `RoundingFloorWarningTests.swift` near lines 495 and 513 still name `RoundingFloorWarningFindingTests`, which this cycle removes.
- Core does not depend on Numerics, so there are three compensated sums in the tree: Numerics' `CompensatedSum`, Core's `CompensatedSum`, and `DualBound`'s `NeumaierSum`. This cycle added none.
- `basicExcess()` and `primalInfeasibility()` now measure the same excess twice. The second filters by the tolerance and lets a NaN pass.
- Finding 12 of STB-04.4 (cost) still stands: the warning computes `rowTermMagnitudes` and then `roundingFloors`, which computes them again.
- The `.solved` path's unbounded record reuses the warning text computed once for the optimal record.

## What no test shows

- That the code reads `residualRefinementFall` and `roundingFloorUnits` rather than a literal 4; the tests pass either way.
- `onTheHilbertFamilyEveryCorrectionIsKept` was never red, since there was no put-back before. No mutant that refuses healthy corrections was run.
- A2's failure branch, where the fresh factorization throws.
- A2 through `Simplex.solve`: no Hilbert run reaches it. Only the hand-made state of `theLoopDoesNotSolve…` does.
- `theMoveTheWarningNamesIsTheAnswers` covers only runs whose unrefined run ends on fresh factors.
- A3: the claim that the final rounding stays within half the floor is measured on 400 seeded rows, not proved.
- A3: no new test of the fallback to the plain sum when the value is not finite; the existing `MaxViolationTests` pass.
- A1's Lean model compares excesses exactly; the engine compares rounded excesses (`lower − v`).
- A7: a presolve that keeps rows but changes them (coefficient tightening, duplicate rows); kept rows are judged on the original.
- A7: a removed row that is not the worst row.
- A7: a non-finite coordinate on the `.solved` path.
- Mutant (a) is not seen by the crossover test, and mutant (b) not by the exit-1 test; each exit has its own test.
