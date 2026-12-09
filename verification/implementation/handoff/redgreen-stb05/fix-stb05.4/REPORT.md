*Saved by the orchestrating session from the fix agent's final message.*

---

# Fix cycle for the review of STB-05.4 (the `.dualInfeasible` result): REPORT

Both test gaps are closed, the doc comment is corrected, and no source change was needed. The phase-1 suites pass 42 of 42, and the simplex target fails only in the three suites kept red on purpose.

**Where things are**
- Kit: `/private/tmp/claude-501/s/550132051203/scratchpad/fixkits/stb05.4/`. `tests.patch` has 3 hunks; `sources.patch` is empty.
- Scratch copy: `/private/tmp/claude-501/s/550132051203/scratchpad/pkg3`, synced from the checkout before I started. The checkout did not change during the cycle, and I did not touch it.

| # | Finding | Kind | What I did | Test(s) | Mutant record | Green record |
|---|---|---|---|---|---|---|
| 1 | Nothing pins the verdict's threshold from above | test gap | **Gap closed.** One test, both directions. With c = −1e-5 the result is `.dualInfeasible` after 1 pivot, with 1e-5 left. With c = −1e-8 it is `.dualFeasible`, nothing left. The mutant `return flips.remaining < 1 ? …` (T1) passes all 39 old tests and fails this one. | `PhaseOneRunTests.aSmallDualInfeasibilityIsAVerdict` | `records/mutant-T1.txt` | `records/green.txt` |
| 2 | The "scaled" case never asserts that the engine scaled | test gap | **Gap closed.** New test on x − 16·y ≤ 1 with the default scaling, details below the table. | `PhaseOneRunTests.theSixteenthsAreWorkedOnScaled` | `records/mutant-G1.txt`, `records/mutant-G3.txt` | `records/green.txt` |
| 3 | The doc of `theResultRestsOnTheSubproblemsOptimum` says more than the test shows | wording | **Sentence corrected** (one middle hunk in `DualPhaseOneTests.swift`) and the reviewer's stronger link added as a new test, details below. | `PhaseOneRunTests.theFunctionHandsOnWhereTheSubproblemsRunEnded` | none | `records/green.txt` |
| 4 | Answer B: two count mutants pass all 21 `DualPhaseOneTests` | found sound, traced only | **No new run.** `PhaseOneRunTests.phaseOneCountsOnlyItsOwnIterations` already kills both: X4 (`+= iterations`) and X5 (`= iterations - start`) of the STB-05.3 cycle. | existing test | STB-05.3 kit, `records/mutant-X4.txt`, `records/mutant-X5.txt` | none |

**Item 2, what the new test asserts** (all exact equalities):
- The working matrix entries are (1, −1), `ru` is [0.25] and the costs are (−4, 0).
- The subproblem under the boxes ends `.optimal` at (1, 1, 0) in the scaled space, with objective −4.
- Phase 1 returns `.dualInfeasible`, then the primal method returns `.unbounded` with the unscaled ray (4, 0.25).

**Item 2, the mutants:**
- **G1** plants an unscaled strategy in the new test's set-up: the new test fails with 3 issues.
- **G3** is the review's mutant, planted in the shared helper: `DualPhaseOneTests.strategy(scaled:)` never scales.
  - All 21 `DualPhaseOneTests` still pass. That is the gap.
  - The new test fails with 3 issues.
- **G2** (the case marked unscaled) is not the review's mutant: the flag also switches on the unscaled-only assertions. It is recorded only for completeness.

**Item 3, the corrected sentence:** "The run inside `runDualPhaseOne` makes as many pivots from the same start; that it ends where this run ends is `PhaseOneRunTests.theFunctionHandsOnWhereTheSubproblemsRunEnded`."

**Item 3, the new test:**
- A second engine runs `runDual` under the boxes until it ends `.optimal`.
- It then goes through what the function does after its run: `refactorize` if it has no factors, `computeDualsAsync`, then `removePhaseOneBounds`.
- On both the plain and the sixteenths case it asserts that the function returned `.dualInfeasible`, the same pivot count (> 0), and the same `head`, statuses, x and d, exactly.
- It avoids the reviewer's trap: it never installs the boxes again after the function.

## Files
- `Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift`:
  - the private `engine(on:_:)` helper now takes an optional strategy, defaulting to no scaling, so the existing calls are unchanged;
  - 3 tests appended in a new extension.
- `Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift`: the one doc comment of item 3 (2 lines become 3). This hunk is in the middle of the file; the end is untouched.
- Sources: none. The `sources.patch` is empty.
- Kit only: `records/mutate.py`, `records/mutants.tsv` and the run records.

## Counts
- **Baseline, before any edit:** `swift test --filter ZTronLPSimplexTests` gave 299 tests in 46 suites, 111 issues including 89 known. Failing: LargeTermRowFinding (8), ResidualRefinementFinding (1), CheckedDualBoundFinding (13).
- **Green:** `swift test --filter 'DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests'` gave 42 of 42 passing, with no warnings.
- **Mutants:** each one run alone on the same three-suite filter, and every file restored byte for byte (sha256 checked).
- **Target:** `swift test --filter ZTronLPSimplexTests` gave 302 tests in 46 suites, 111 issues including 89 known. It fails only in the same three suites, with the same counts.
- **Warnings-as-errors build:** `swift build --build-tests -Xswiftc -warnings-as-errors` exits 0 with no warning or error lines.
- **Dry runs:** `patch -p1 -E --no-backup-if-mismatch --dry-run` exits 0 for `tests.patch` and for the empty `sources.patch`.

## Beyond the brief (list only)
- Under G3 (no scaling anywhere), my STB-05.3 demonstration `demonstration_basicValuesPassTheFreeBoxDuringTheRun` fails: 19 of 20 runs pass 1,000 and the largest value is 323,384. Its 1e5 ceiling holds only because the family's spread-out LPs run on an engine that scales; the test's comment should say so.
