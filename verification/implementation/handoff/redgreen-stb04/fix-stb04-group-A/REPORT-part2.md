*The fix agent's second message, after the orchestrator's decisions on the three tests its repairs turned red; saved unchanged below the rule.*

---

All four decisions are applied in `pkg2` and the kit is re-cut. All three targets now fail only where you expected, the warnings-as-errors build is clean, and both dry runs against the checkout exit 0.

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb04-group-A/`.

## The three tests

**1. `RefinementBasisSwapTests.aBasisTheFactorizationAcceptsIsLookedAtAsBefore`** (`Tests/ZTronLPSimplexTests/RefinementBasisSwapTests.swift`)
- Old: `#expect(refined.calls == reference.calls + 1, "one refactorization, at the start of the pass")`
- New: `#expect(refined.calls == reference.calls + 2, "one refactorization at the start of the pass, one before the loop")`
- A new comment above it says why: the test double never reports a fresh factorization, so the loop factors the same basis once more before it solves (A2).
- Nothing else in the test changed. It passes.

**2. `ResidualRefinementTests`** (`Tests/ZTronLPSimplexTests/RefinementTests.swift`)
- (a) The demonstration is renamed `demonstration_onlyThePlainSumPutsTheRefinedViolationAboveTheUnrefinedOne`. With rows summed plainly (new helper `plainRowViolation`, reading `rowActivity` on the problem as given), the refined violation is above the unrefined one in 8 of 40 runs. The test asserts at least 1, and that each of those runs is under the largest floor. With `maxViolation` it is above in 0 runs, asserted as `== 0`. The comment states the 8.
- (b) New `onTheFamilyTheRefinedViolationIsNotAboveTheUnrefinedOne`: 40 runs, `violation.rows <= before` exactly, with no floor. It passes.
- `theResidualIsRefinedToTheFloor`: code unchanged. Its doc comment no longer cites the old demonstration; it now says the floor reading came from the plain sum and points to the new confirmation.
- The orders 6–14 finding test is untouched and still red.
- The new confirmation was never seen red. My earlier mutant (b) run turned the old demonstration green, which suggests it would catch that mutant, but I did not run a mutant against it.

**3. `NonConvergenceTests.theModelsAreFeasible`** (`Tests/ZTronLPInteriorPointTests/NonConvergenceTests.swift`)
- It now asserts `violation.bounds == 0 && violation.rows <= max(roundingFloors(at:))`, and for each row `|compensatedRowActivity[i] − b_i| <= roundingFloors[i]` with `rl == ru`.
- The comment says why: the generator's b is the plain column-order sum. Measured exactly, x = 1 misses a row by up to 3.1e-16 (4.4e-16 once the activity is rounded), against a floor of 1.8e-15, at orders 6 and 7.
- The generator is unchanged. The test passes.
- The fraction script is `records/hilbert-x1-exact-excess.py`; its output is `records/hilbert-x1-exact-excess.txt`.

**4. The two comments in `RoundingFloorWarningTests.swift`** that cited `RoundingFloorWarningFindingTests` as failing now name the moved tests:
- `anOptimumThatMissesARowByMoreThanTheThresholdCarriesAWarning`
- `aPointWithACoordinateOfPlusInfinityEarnsNoWarning`

The header and the moved-tests comment still name the old suite, correctly, in the past tense.

## Final runs

All with `swift test --skip-build --filter '<Target>\.'`; summary in `records/settled.txt`, full output in `records/settled-*.txt.full`.

| Target | Tests | Issues | Failing |
|---|---|---|---|
| `ZTronLPSimplexTests` | 260 in 43 suites | 111 (89 known) | `CheckedDualBoundFindingTests`, `LargeTermRowFindingTests` (3 tests), `ResidualRefinementFindingTests.aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` |
| `ZTronLPInteriorPointTests` | 84 in 23 suites | 8 known | none |
| `ZTronLPCoreTests` | 516 in 38 suites | 32 (18 known) | `DualBoundReviewFindingTests` only, the baseline's set |

`swift build --build-tests -Xswiftc -warnings-as-errors` exited 0 with no error or warning (`records/warnings-as-errors-2.txt`).

## Kit and dry runs

`tests.patch` and `sources.patch` are regenerated from the same base. `tests.patch` now covers 7 files: `RefinementBasisSwapTests.swift` and `NonConvergenceTests.swift` were added. `sources.patch` still covers 5 files.

Dry runs against the checkout (`records/dry-runs.txt`), both clean with no offsets or fuzz:
- `patch -p1 --dry-run < <kit>/tests.patch`: exit 0
- `patch -p1 --dry-run < <kit>/sources.patch`: exit 0

The checkout differs from the kit's base in `SimplexEngine.swift`, `SimplexEngine+Driver.swift`, `SimplexEngine+Dual.swift` and `SimplexEngine+Crossover.swift` (the `phaseOneBounds` lines), and it has three test files the base lacks. Because both dry runs passed, I did not re-sync. My runs were therefore on the old base for those files.

Two notes for applying:
- `tests.patch` alone now needs four declarations from `sources.patch`, not three: `SimplexFaultInjection.skipResidualRefinement`, `SimplexEngine.residualRefinementFall`, `CompiledLP.roundingFloorUnits`, and `CompiledLP.compensatedRowActivity(at:)`, which the interior-point test now reads.
- Apply with `patch -p1 -E` so that `RoundingFloorWarningFindingTests.swift` is removed rather than left empty.
