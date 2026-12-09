"""Row STB-04.4 of SPECIFICATION-v0.2.md: what was built (2026-12-08), and the new public name in
Appendix A. Exact replacements; nothing is written unless each anchor is found once."""
import pathlib, sys

SPEC = pathlib.Path(__file__).resolve().parents[4] / "SPECIFICATION-v0.2.md"

WHAT_OLD = "adds one warning: the row's name, the violation, the row's floor. | `aLargeTermRowEarnsTheWarning`"
WHAT_BUILT = (
    " Built: `CompiledLP.roundingFloors(at:)` (public) is `4·ulp` of `rowTermMagnitudes(at:)` (`package`, new: the sum "
    "of the magnitudes of each row's terms, which the relative rule reads too); a row with no term, or whose terms are "
    "all 0, has four times the smallest positive double. `Simplex.roundingFloorWarning(for:violation:on:tolerances:)` "
    "makes the warning for a record that carries a violation, on the problem as given: the point is inside the relative "
    "rule when no column bound and no row bound is exceeded by more than `tolerances.primalFeasibility` times max(1, t), "
    "the primal measure of `unscaledViolation`; the largest row excess must be above `Violation.reportThreshold` (read, "
    "no literal; exceeded, not reached); the warning names the row with the largest excess (the first, at a tie), the "
    "excess, which is the record's `violation.rows`, and that row's floor. It is added at the three places where "
    "`Simplex.solve` builds a record with a point: the two records of `case .solved` (through `warn`) and `postsolved`, "
    "which takes a new last parameter `relativeRule: Tolerances? = nil` and, handed tolerances, adds the warning last; "
    "`solveReduced` hands its own. How the row was read, and what it leaves: (1) \"inside the relative rule\" is the "
    "whole point's primal side on the problem as given, column bounds included: a point outside the rule at any bound "
    "gets no warning whatever its violation (the point of a stopped run; a kept near miss, which has its own warning); "
    "(2) a record without a violation gets none (an answer of \"infeasible\", by default); (3) the interior point's "
    "crossover calls `postsolved` without `relativeRule`, so its record, which is the simplex's, has the violation and "
    "no warning: open with the other engines, for the owner (notes of STB-04.1); (4) the warning `postsolved` adds goes "
    "to the record and not to the progress listener, as its two other warnings do; the one of `case .solved` goes to "
    "both."
)
TEST_OLD = "a well-scaled LP gives none. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |\n| STB-04.5 |"
TEST_BUILT = (
    " Built, all written first: `RoundingFloorWarningTests` (`Tests/ZTronLPSimplexTests/RoundingFloorWarningTests.swift`, "
    "new), 5 tests: the row's, with both methods, on x and y fixed at 1 and the row `balance`, 1e12·x − 1e12·y ≥ 1e-3 "
    "(the answer is optimal at (1, 1), `violation.rows` is exactly 1e-3, the floor 2⁻¹⁰ = 0.0009765625), with presolve "
    "(a record of `case .solved`) and without (`postsolved`): one warning with the name, the violation and the floor, "
    "and none on the 10 constructed LPs; `theWarningNamesTheRowTheViolationAndTheFloor`; "
    "`aPointEarnsItAboveTheThresholdAndInsideTheRule` (the threshold reached and exceeded; an excess inside and outside "
    "the rule; the tolerances handed in; a column bound and another row outside the rule; no violation); "
    "`ofSeveralRowsTheWarningNamesTheOneMissedByMost`; `postsolvedAddsTheWarningWhenHandedTheRule`. In `ViolationTests` "
    "(12 tests now) `theRoundingFloorOfARowIsFourUlpsOfTheSumOfItsTermsMagnitudes`. Red against a compile stub with the "
    "step's interface (floors of 0, no warning): 29 expectations in the 5 tests and 8 in the Core test "
    "(`handoff/redgreen-stb04/stb04.4-red.txt`); the expectations of \"no warning\" pass against the stub too and were "
    "never seen red. On the step 5 of 5 and 12 of 12 (`stb04.4-green.txt`); `ZTronLPSimplexTests` 207 tests, failing "
    "only in `CheckedDualBoundFindingTests` (13 issues), `ZTronLPCoreTests` 512, failing only in "
    "`DualBoundReviewFindingTests` (14 issues), the suites the earlier steps of the group record as failing; "
    "`ZTronLPInteriorPointTests` 79 pass (`stb04.4-simplex-core-interior-targets.txt`). 124 s in the journal. Closed "
    "with `--no-build`: the build with warnings as errors was not run; no lint, no mutation; no Lean (a definition and "
    "a comparison, no new claim). Shown by no test: which of the two warnings reaches a progress listener; that the "
    "source reads the constant and not a literal 1e-6 (the tests pass either way); the unbounded record of "
    "`case .solved` with the warning; an interior point answer end to end."
)
NAMES_OLD = "`CompiledLP.lockCounts()`; `struct Violation`, `SolveRecord.violation`;"
NAMES_NEW = "`CompiledLP.lockCounts()`, `CompiledLP.roundingFloors(at:)` (STB-04.4); `struct Violation`, `SolveRecord.violation`;"

text = SPEC.read_text()
for old in (WHAT_OLD, TEST_OLD, NAMES_OLD):
    if text.count(old) != 1:
        sys.exit(f"{text.count(old)} matches, nothing written: {old[:60]}")
head, tail = WHAT_OLD.split(" | ", 1)
text = text.replace(WHAT_OLD, head + WHAT_BUILT + " | " + tail)
cell, rest = TEST_OLD.split(" | ", 1)
text = text.replace(TEST_OLD, cell + TEST_BUILT + " | " + rest)
text = text.replace(NAMES_OLD, NAMES_NEW)
SPEC.write_text(text)
print("row STB-04.4 and Appendix A amended")
