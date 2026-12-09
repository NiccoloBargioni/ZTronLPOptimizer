*Saved by the orchestrating session from the fix agent's final message.*

---

All items B1 to B9 are done; B1 and B2 are repaired, and the only red test in the kit is the B3 finding test, red on purpose. Both dry runs are clean on the checkout, and the checkout was not written to.

Writing `REPORT.md` into the kit was refused ("Subagents should return findings as text"), so this message is the report. Two things to know before applying:
- **The checkout moved after my base.** STB-05's changes landed. On the checkout as it is now plus this kit, every new test passes. But the old test `ResidualRefinementTests/demonstration_readAsASumTheRowsWordsHoldOnOrders6To14` fails at `RefinementTests.swift:856`, and the finding test `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` no longer fails. The cause is STB-05's change: none of this kit's code touches an engine run (by reading).
- **The BranchAndBound target now exits 1** where it passed before, because of the B3 finding test.

Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb04-group-B/` (`tests.patch`, `sources.patch`, `records/`, `tools/`). Scratch: `/private/tmp/claude-501/s/550132051203/scratchpad/pkg2`, which equals the kit's `new/`.

| finding | kind | what was done | tests (name, file) | red record | green record | Lean |
|---|---|---|---|---|---|---|
| B1 | defect | `InteriorPoint.runCrossover` now passes `relativeRule: tolerances` | `aCrossoverVertexAboveTheThresholdCarriesTheWarning`, Tests/ZTronLPInteriorPointTests/CrossoverRoundingFloorWarningTests.swift (new) | records/B1-red.txt (4 issues) | records/B1-green.txt | none (plumbing) |
| B2 | defect | New `Simplex.postsolvedWithRoundingFloorWarning` returns the record and the warning; `postsolved` wraps it, signature kept. `solveReduced` sends the warning once (`await sink.warn`), `runCrossover` once (`await sink?.warn`). No lock, no `@unchecked` | `aListenerHearsTheRoundingFloorWarningOnce(_:)` (both methods, presolve on and off), RoundingFloorWarningTests.swift; `aListenerHearsTheCrossoversRoundingFloorWarningOnce`, CrossoverRoundingFloorWarningTests.swift | records/B2-red.txt; records/B2-red-after-B1.txt | records/B2-green.txt | none |
| B3 | defect, the owner's (NOTES) | Finding test only, left red; options below | `RootPointLengthFindingTests/aRootPointOfTheWrongLengthIsAFailureOfThatLPAndNotACrash` (exit test), Tests/ZTronLPBranchAndBoundTests/IncumbentViolationTests.swift | records/B3-red.txt (SIGTRAP) | none | none |
| B4, STB-04.1 f8 | evidence | Mutants M1–M4 run | The 4 old tests in ViolationTests.swift | each killed by its named test | — | none |
| B4, STB-04.2 f2 | gap | New test | `theWithdrawnClaimsPointCarriesItsViolation`, SimplexViolationTests.swift | M5 survives the old tests | M5 killed | none |
| B4, STB-04.2 f3 | gap | New test | `aRecordWithoutAPointHasNoViolation`, SimplexViolationTests.swift | M6 and M7 survive the old tests | both killed | none |
| B4, STB-04.2 f5 | gap | New test | `theSwitchLeavesAStoppedAnswerAlone`, SimplexViolationTests.swift | M8 survives | M8 killed | none |
| B4, STB-04.2 f8 | evidence | Mutant M9 (bounds + 1 in `absoluteViolation`) | old `simplexAnswersCarryTheirViolation` 20 issues (10 instances × 2), `aModelPresolveSolvesCarriesItsViolation` 6 (bounded, alone, beside), `onRequest…` 4 (presolve on and off) | records/mutants/M9-* | — | none |
| B5, STB-04.6 f4(b)(c)(d) | gap | One new test: a row 1e12·x + 500·0.1 + 1e31·z, all fixed. A plain sum there gives 0, and the residual is more than 10 floors | `ResidualCorrectionTests/aRowWhosePlainSumMissesByMoreThanItsFloorIsUnderItAfterOneCall`, RefinementTests.swift | M10, M11, M12 | all killed | none |
| B5, STB-04.6 f11 | gap | Existing test changed. Old: `#expect(before > 1000 * floor, …)`. New: `#expect(before > 1e7 * floor, …)`, with a comment | `aDisturbedVertexIsCorrectedInOneCall`, RefinementTests.swift | — | records/final-ZTronLPSimplexTests.full | none |
| B6 | gap | New test: `FixedAnswerEngine(x: [1.6])`; presolve tightens the bound to 1.5 | `IncumbentViolationTests/theAnswerIsMeasuredOnTheProblemAsGivenNotOnTheTightenedCopy` | M13 (`on: lp`) survives the old BnB and Optimizer tests | M13 killed | none |
| B7 | mutant only | M14: put-back made unconditional | old `onTheHilbertFamilyEveryCorrectionIsKept` | killed, 80 issues | — | none |
| B8, STB-04.2 f6 | wording | Analysis.swift `violation` doc: `nil` where `primal` is nil; an unbounded answer or a stopped iterate carries its violation; "not measured" and default "infeasible" carry none | already tested: `aPointThatIsNotAnOptimumCarriesItsViolationToo`, `aRecordWithoutAPointHasNoViolation`, `anAnalysisThatDeclaresNoViolationHasNone`, `demonstration_anInfeasibleAnswerReturnsAPointAndNoViolation`, `onRequest…`, `theSwitchLeavesAStoppedAnswerAlone` | — | — | none |
| B8, STB-04.2 f7 | wording | `InfeasiblePointViolation` doc: "has no feasible point" dropped; the answer is a certified infeasibility and says nothing of the point; a crossed bound returns no point | `aRecordWithoutAPointHasNoViolation` | — | — | none |
| B8, STB-04.6 f9 and f12 | wording | `residualCorrection` doc, SimplexEngine+Driver.swift (doc only; details below) | "plain sum gives 0": a new `#expect` in the B5 test; "not exact": existing DoubleDoubleTests.swift:131 | — | final run | cites ResidualCorrection.lean |
| B8, STB-04.6 f10 | wording (tests) | `sumRoundedAtTheEnd` doc: msum, not fsum; "within 1 ulp" is measured, not proved. Disturbance docs: 1e-6·(1 + magnitude) | — | — | — | none |
| B9, STB-04.2 f1 | owner's | New `demonstration_aScaledInputWithoutPresolveIsMeasuredAcrossTwoSpaces`; existing `ScaledInputTests/findingAScaledInputWithoutPresolve…` (2 tests) | SimplexViolationTests.swift | — | green | none |
| B9, STB-04.2 f9 | owner's | New `demonstration_underAnIncrementalWarmStartTheChangedProblemIsMeasured` | SimplexViolationTests.swift | — | green | none |
| B9, STB-04.3 f2 | owner's | Already held: `demonstration_withTheInteriorPointEngineTheRootAnalysisCarriesAViolation`, ViolationRecordTests.swift:139 | — | — | — | none |
| B9, STB-04.6 f1 | owner's | New `demonstration_onABasisTheFactorizationAcceptsOneCallCanFailToLowerTheResidual` (orders 56–60, after/before 2.69, 2.74, 1.86, 1.11, 4.52); existing `demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor` | RefinementTests.swift | — | green | Lean `loop_can_end_above_its_start`, `a_wrong_factor_can_raise_the_residual` |
| B9, STB-04.6 f2 | owner's | Already held: `oneCorrectionReducesTheResidual`, `aSecondCallReturnsWhatTheFirstLeft`, `onTheFamilyTheLastCorrectionLeavesNoMoreThanTheLastResidualReturned`, finding `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` | — | — | — | Lean `second_correction_is_applied`, `result_residual_not_determined_by_measurements` |
| B9, STB-04.7 f2 | owner's | Already held: `aLargeTermRowIsMetAfterThePass` (RefinementTests.swift:754), `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` (RoundingFloorWarningTests.swift:543) | — | — | — | none |
| B9, STB-04.7 f8 | owner's | New `demonstration_atTheRefinedToleranceTheAnswerGetsNoResidualCorrection` (Hilbert 8, dual: at 1e-10 the x bits match with and without the correction; at the defaults they differ) | RefinementTests.swift | — | green | none |
| B9, STB-04.4 f12 | owner's (cost) | Named only: `roundingFloors(at:)` recomputes `rowTermMagnitudes` to read one entry; `names.row` builds every name; warning path only | — | — | — | — |

The f9 and f12 doc changes in `residualCorrection`:
- `CompensatedSum` is not exact: its second sum rounds, and a product under 2⁻⁹⁶⁹ can lose part of its error.
- A plain sum can be off by as much as the residual itself, or return 0.
- The exact-arithmetic claim now names its conditions: an injective B, an exact δ, and the nonbasic values as they stand.
- The non-finite cases are completed, and "every basic column" became "need not be every one".
- f12: the doc now says what the Lean file takes as given: that δ exists, the `head[k]` mapping, and the logical's term added outside T7.

B3 options for the owner:
- **(a) Refuse:** on the pure-LP path, a root point whose count is not `lp.n`, or that is not finite, gives `.numericalFailure` without a point, as `IncumbentRule` does on the tree path. Costs one comparison, and the finding test passes.
- **(b) Pass it through unmeasured:** `violation` is nil when the count is wrong.
- **(c) Keep the trap** and document it in `NodeLPStrategy`.

**Files changed** (all paths under the scratch copy):
- `Sources/ZTronLPInteriorPoint/InteriorPoint.swift`: B1 and B2, the end of `runCrossover`.
- `Sources/ZTronLPSimplex/Simplex.swift`: B2 (`postsolvedWithRoundingFloorWarning`, `postsolved` wraps it, `solveReduced` warns the listener) and the f7 doc.
- `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`: `residualCorrection` doc only, no code.
- `Sources/ZTronLPCore/Solve/Analysis.swift`: f6 doc only.
- `Tests/ZTronLPInteriorPointTests/CrossoverRoundingFloorWarningTests.swift` (new): B1 and B2.
- `Tests/ZTronLPBranchAndBoundTests/IncumbentViolationTests.swift` (new): B6 and the B3 finding suite.
- `Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift`: B2 test added.
- `Tests/ZTronLPSimplexTests/SimplexViolationTests.swift`: B4 tests and the f1 and f9 demonstrations added.
- `Tests/ZTronLPSimplexTests/RefinementTests.swift`: B5 test, the 04.6 f1 and 04.7 f8 demonstrations, the f11 guard and the f10 comments.

**Commands and counts:**
- `swift test --skip-build --filter '<Target>\.'`, baseline → final:

| target | baseline | final |
|---|---|---|
| Core | 516 tests, 32 issues (18 known) | the same |
| Simplex | 293 tests, 112 issues (89 known) | 302 tests, 112 issues (89 known); the same 4 finding suites fail |
| InteriorPoint | 84 passed (8 known) | 86 passed (8 known) |
| BranchAndBound | 232 passed (28 known) | 234 tests, 1 issue: RootPointLengthFindingTests, on purpose |
| Optimizer | 55 passed | the same |
| Integration | 23 passed (14 known) | the same |
| CPSAT | 115 passed (4 known) | the same |

- The new-tests filter (`'ZTronLPInteriorPointTests\.CrossoverRoundingFloorWarningTests|ZTronLPSimplexTests\.(RoundingFloorWarningTests|SimplexViolationTests|ResidualCorrectionTests)|ZTronLPSimplexTests\.ResidualRefinementTests/demonstration_atTheRefined|ZTronLPBranchAndBoundTests\.(IncumbentViolationTests|RootPointLengthFindingTests)'`):
  - Simplex: 45 tests passed.
  - InteriorPoint: 2 passed.
  - BranchAndBound: 2 tests, 1 issue (the finding).
- Tests-only red run (base sources plus `tests.patch`): only B1, B2 and B3 were red; every gap test was green there, so `tests.patch` compiles against the base.
- Combined state (the checkout now plus the kit):
  - Simplex: 316 tests, 111 issues (89 known).
  - InteriorPoint: 86 passed.
  - BranchAndBound: 234 tests, 1 issue (the finding).
- Mutants: 14 runs plus 2 reruns.
  - M6 did not compile at first and was fixed; M9 first crashed the test process and was replaced (bounds + 1 instead of rows + 1).
  - Every mutated file's sha256 is the same before and after.
  - One line each in `records/mutants.tsv`.
- `swift build --build-tests -Xswiftc -warnings-as-errors`: exit 0, 0 warnings.
- `Scripts/lint.sh <scratch>`: only `UnscaledResolveTests.swift:1632` (C3) and `:1633` (C6), as before.
- `patch -p1 --dry-run` on the checkout: exit 0 for both patches, no offsets.

**Lean:** none written; there is no new math claim. Both cited files compile read-only with Lean 4.36.0, exit 0, using only the axioms propext, Classical.choice and Quot.sound:
- `ResidualCorrection.lean`, 3.6 s.
- `ResidualRefinementLoop.lean`, 1.6 s.

**What a healthy case pays:**
- B1: one comparison, because the guard returns early when the row violation is at most 1e-6. The warning path costs O(nnz).
- B2: a tuple and an optional per solve; the await runs on the warning path only.
- B3 and the tests: nothing.

**Noticed beyond the brief (no repair):**
1. The checkout moved under STB-05: SimplexEngine+Driver/+Dual/SimplexEngine.swift and DualPhaseOneTests.swift changed, PhaseOneRunTests.swift added, PhaseOneValuesFindingTests.swift removed. The demonstration failure this causes is described at the top. Afterwards I put the scratch copy back to `new/` (diff -r clean).
2. `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift.orig` was in the base and is gone from the checkout now. SwiftPM reports it as an unhandled file, which is an error under warnings-as-errors. I set it aside for that one build; the kit does not touch it.
3. With presolve on, the interior point answers the large-term row from presolve (`case .solved`), and that record gets no floor warning. Not tested whether it should.
4. `postsolved`'s other warnings (the withdrawn claims) still reach the record only, not the listener.
5. The listener hears the crossover's floor warning even when the interior point then returns its own solution. The crossover engine's own warnings behave the same way.
6. `Simplex.roundingFloorWarning` traps (index out of range) on a model with no rows if handed `violation.rows` above the threshold. Only an inconsistent violation can do that; the first M9 mutant (rows + 1) found it.
7. Measured, not as the STB-04.6 review read it:
   - M11 is killed by the old `aResidualUnderTheFloorStaysUnderIt`; the review read it as surviving.
   - M10 survives the old ResidualCorrectionTests but is killed by STB-04.7's loop tests.

**What no test shows:**
- That a sparse solve carries a NaN to only some basic values; read, not run.
- B2 for answers other than an optimum above the threshold.
- That 1e7 is the right bound for f11: the tests only show every run is above it (the review measured at least 1.4e8).
- That `sumRoundedAtTheEnd` is within 1 ulp; that comes from the review's fuzzing, not a proof.
