"""Row STB-04.6 of SPECIFICATION-v0.2.md, NOTES.md and the journal: what was built (2026-12-08).
Exact replacements and appended text; nothing is written unless each anchor is found once and
the notes do not hold the section yet."""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

WHAT_OLD = "return `‖r‖∞` as it was before the correction. | `oneCorrectionReducesTheResidual`"
WHAT_BUILT = (
    " Built: internal, in `SimplexEngine+Driver.swift` before `refine`; nothing calls it yet (STB-04.7 does). Row i "
    "is the sum of a_ij·x_j over every structural column, basic or not, less `x[n + i]`, in one `CompensatedSum` per "
    "row (a column with x_j = 0 is skipped); `work` takes −r, `factor.ftran` solves, and `x[head[k]] += work[k]`: "
    "only basic values move. Two cases the row does not name, each with its test: without a factorization of the "
    "current basis (`hasFactor` false) nothing is corrected and the residual is still returned; a residual that is "
    "not finite (an iterate that is not, or a row sum that overflows, where `CompensatedSum` has no number) is "
    "returned as infinity and nothing is corrected. Not guarded: a δ that is not finite, as in `computePrimals`. "
    "Lean before the code (`verification/lean/ResidualCorrection.lean`, core Lean, compiles clean; one Opus 5.5 · "
    "high round, 73k tokens): one exact step leaves a residual of zero; it is the step of §4.3, which writes r with "
    "the other sign; with an injective B the corrected point is the basic solution wherever x_B started and a "
    "second step is zero; with a singular B the step is not determined; a solve with the factors of another matrix "
    "B′ leaves exactly (B − B′)·δ, which can be more than was there (a 1 × 1 example); a row summed over every "
    "column is its basic part plus its nonbasic part."
)
TEST_OLD = "or it was already under `4·ulp` of the row's terms. | Fable 5.2 · xhigh"
TEST_BUILT = (
    " Built: `ResidualCorrectionTests` (in `RefinementTests.swift`), 7 tests, written first. The family is orders 6 "
    "to 10, the four forms, both methods: 40 runs, each prepared as `Simplex.solve` prepares it, the function called "
    "on the engine as the run left it. The residual is measured by the tests' own sum (each product with what its "
    "rounding left out, the row by Shewchuk's partials; no code shared with `CompensatedSum`). The row's \"or\" is "
    "read as: every row was under its own floor, `4·ulp` of the sum of the magnitudes of its structural terms "
    "(`CompiledLP.roundingFloors(at:)`), the strictest of three readings (the others: the row that attains the "
    "norm; the largest floor). **Measured before the step: on the whole family every row is already under its floor "
    "before any call** (residuals 3.2e-16 to 2.6e-15, floors 1.8e-15 to 7.1e-15, every run ending on a fresh "
    "factorization), so the row's test holds through the second half of its \"or\" in all 40 runs and cannot tell a "
    "correction from none: against a stub that corrects nothing its only failing expectation is the returned "
    "value. One call lowers the residual by a factor of 4 or more in 15 of the 40 (factors 1.03 to 12.7, by the "
    "probe's compensated sum). `demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor` holds the first "
    "and, of the second, that it is not all 40. The correction itself is tested on a disturbed vertex "
    "(`aDisturbedVertexIsCorrectedInOneCall`: every basic value moved by a millionth of its size; one call returns "
    "the residual as it was, 7.3e-7 to 1.4e-5 by the probe, lowers it by a factor of a million or more, to at most "
    "9.2e-16 by the probe (39 of its 40 lines: one was cut short by the runner's output), and leaves the nonbasic "
    "values and the basis as they were). The others: "
    "`aResidualUnderTheFloorStaysUnderIt`, `aSecondCallReturnsWhatTheFirstLeft`, "
    "`withoutAFactorizationOfTheBasisNothingIsCorrected`, `aResidualThatIsNotFiniteCorrectsNothing` (four values). "
    "Red against a compile stub that returns 0 and corrects nothing: 205 expectations in 5 of the 7 "
    "(`handoff/redgreen-stb04/stb04.6-red.txt`; the demonstration and `aResidualUnderTheFloorStaysUnderIt` pass "
    "there); green 7 of 7 (`stb04.6-green.txt`); `ZTronLPSimplexTests` 232 tests, failing only in "
    "`RoundingFloorWarningFindingTests` (3), `LargeTermRowFindingTests` (8) and `CheckedDualBoundFindingTests` (13), "
    "the three suites of known findings (`stb04.6-simplex-target.txt`). 68 s in the journal. Closed with "
    "`--no-build`: the build with warnings as errors was not run; no mutation."
)

SECTION = "## The residual correction (STB-04.6) — for STB-04.7, STB-04.8, the owner"
NOTES_TEXT = f"""
{SECTION}

- **Built** (68 s in the journal, tests first; asked for by the owner by id, with "Run reviews
  without asking I'm afk"): `SimplexEngine.residualCorrection() -> Double`, internal and
  mutating, in `SimplexEngine+Driver.swift` before `refine`. Nothing calls it yet.
  - Row i of the residual is the sum of a_ij·x_j over every structural column, basic or not,
    less `x[n + i]`, in one `CompensatedSum` per row; a column with x_j = 0 is skipped.
    `work` (the engine's scratch) takes −r, `factor.ftran(&work)` solves, and
    `x[head[k]] += work[k]`. Returns the largest magnitude of r as it was before.
  - Only basic values move. `y`, `d`, the statuses, `head` and the factorization are not
    touched.
  - Without a factorization of the current basis (`hasFactor` false): nothing is corrected,
    the residual is still returned.
  - A residual that is not finite (an iterate that is not, or a row sum that overflows:
    `CompensatedSum` has no number there, the trap the notes of STB-04.5 name): returns
    `.infinity`, nothing is corrected.
  - Not guarded: a δ that is not finite (as `computePrimals` is not).
  - Cost, not measured: one pass over the nonzeros with a call into `ZTronLPNumerics` per
    nonzero (nothing there is `@inlinable`), an array of m `CompensatedSum` per call, one
    `ftran`.
- **Lean before the code** (`verification/lean/ResidualCorrection.lean`, core Lean, compiled
  by the session too: clean, axioms `propext`, `Classical.choice`, `Quot.sound`; one Opus 5.5 ·
  high round, 73k tokens, 95 s, no statement weakened): `correction_is_exact`;
  `spec_form_is_the_same_step` and `spec_form_at_zero` (§4.3 writes r = b − B·x_B − N·x_N and
  B·δ = r; the row writes the other sign; with b = 0 the two equations are the same);
  `corrected_point_is_the_basic_solution`, `corrected_point_does_not_depend_on_the_start`,
  `second_correction_is_zero` (each needs an injective B);
  `without_injectivity_the_correction_is_not_unique`;
  `inexact_solve_leaves_the_difference_of_the_matrices` and
  `a_wrong_factor_can_raise_the_residual` (B = 1, B′ = −1: a residual of 1 becomes 2), which
  is why nothing is corrected without `hasFactor`; `residual_sums_every_column`.
- **Measured before the step, by a probe removed before `start`** (`handoff/redgreen-stb04/
  stb04.6-probe-family.txt`, `stb04.6-probe-disturbed.txt`; the first by a compensated sum):
  - On the Hilbert family (orders 6 to 10, four forms, both methods, 40 runs, each prepared
    as `Simplex.solve` prepares it, `faults.skipRefinement`) **every row of the engine's
    residual is already under its floor before any call**: 3.2e-16 to 2.6e-15 against floors
    of 1.8e-15 to 7.1e-15. Every run ends on a fresh factorization (`updatesSinceRefactor`
    0), and `refactorize` with `computePrimals` leaves the same numbers.
  - One call lowers the residual by a factor of 4 or more in 15 of the 40 runs (1.03 to 12.7).
    The first call raised it in none. A second call raised it in 3 (1.19e-16 to 1.60e-16,
    1.61e-16 to 3.56e-16, 2.66e-16 to 3.25e-16), all far under the floor.
  - A plain sum in place of the compensated one returns another number in all 40 runs (in
    35 by more than a tenth; once 0 against 6.7e-16).
  - On a vertex whose basic values are moved by a millionth of their size: 7.3e-7 to 1.4e-5
    before, at most 9.2e-16 after one call (a factor of 4.4e9 or more, at most 0.13 of the
    largest floor). These are 39 of the probe's 40 lines: the line of order 9, packing, primal
    was cut short by the runner's own output. The test holds all 40 to a factor of a million.
- **What follows for the row's test, and for STB-04.7's**: on this family the row's "or"
  holds through its second half in all 40 runs, so `oneCorrectionReducesTheResidual` passes
  on a function that corrects nothing as long as it returns the residual (against the stub
  its only failing line is the returned value). The correction is tested on the disturbed
  vertex. STB-04.7's row test ("on the Hilbert family `violation.rows ≤ max(1e-6, the
  largest rounding floor)` and never above the value under `skipRefinement`") reads the same
  family: its first half will hold without the correction too, and its second half
  compares two numbers at rounding level, where a call can move the residual either way
  (the three runs above). For that step to decide, not built here.
- **Traps for STB-04.7:**
  - The function returns the residual as it was **before** its correction. A loop learns
    what a call achieved only from the next call, which has corrected again; what the last
    call left is never measured by the function.
  - `.infinity` is returned for a residual that is not finite: `next <= previous / 4` is true
    of two infinities, so a loop written that way goes on to its third call (each corrects
    nothing).
  - `refine` has paths that end with `hasFactor = false` (after `reinstate`, after a stop
    inside the pass): a call there corrects nothing.
  - The function works on the engine's scaled problem; the record's `violation.rows` is
    measured on the problem as given, after unscaling and postsolve. "Under the floor" here
    is not that number.
- **For STB-04.8**: the function is internal; `ZTronLPInteriorPoint` reaches it through
  `refine`, as its row says ("call the engine's pass").
- **How the row was read** (in the row too): "under `4·ulp` of the row's terms" is every row
  under its own floor, the floor of §4.3 over the structural terms
  (`CompiledLP.roundingFloors(at:)` on the engine's problem and iterates), the strictest of
  three readings; the logical's value is not among the terms.
- **Tests** (`ResidualCorrectionTests`, 7, in `Tests/ZTronLPSimplexTests/RefinementTests.swift`,
  with private helpers there that STB-04.7 can read: `withUnrefinedVertex`,
  `onTheHilbertFamily`, `residual(of:)`, `floors(of:)`, `sumRoundedAtTheEnd`,
  `disturbBasicValues(of:)`): the row's `oneCorrectionReducesTheResidual`;
  `demonstration_onTheHilbertFamilyEveryRowIsAlreadyUnderItsFloor`;
  `aResidualUnderTheFloorStaysUnderIt`; `aDisturbedVertexIsCorrectedInOneCall`;
  `aSecondCallReturnsWhatTheFirstLeft`; `withoutAFactorizationOfTheBasisNothingIsCorrected`;
  `aResidualThatIsNotFiniteCorrectsNothing` (infinity, −infinity, NaN in one basic value;
  every structural value the largest double).
- **Shown by no test:** the counts 15 of 40 and 3 of 40 (the demonstration asks only that
  not all 40 runs fall by 4); that the sums are compensated, except through the returned
  value held against the tests' own sum; a factorization with updates since its refactor (no
  run of the family ends on one); cost. No mutation was run. Never red,
  because they pass against the stub: the demonstration, `aResidualUnderTheFloorStaysUnderIt`,
  the "lowered or already under" line of the row's test, the status line, the lines on the
  nonbasic values, the basis and the unchanged iterates, `before > 1000 * floor`.
- Runs (`handoff/redgreen-stb04/`): `stb04.6-red.txt` (205 expectations in 5 of 7 tests),
  `stb04.6-green.txt` (7 of 7), `stb04.6-simplex-target.txt` (232 tests, failing only in
  `RoundingFloorWarningFindingTests`, `LargeTermRowFindingTests` and
  `CheckedDualBoundFindingTests`).
- Not run: the build with warnings as errors, the other targets (nothing calls the
  function), any mutation. `Scripts/lint.sh` names neither file of the step.
- The session "STB-04.5 implementation" was working in the checkout while this step was
  prepared (the review gaps of STB-04.5). Its two files have the same sha256 before this
  step's `start` and after its `done`; the step's diff is `SimplexEngine+Driver.swift` and
  `RefinementTests.swift` alone.
"""

NOTE = (
    "Asked for by the owner by id (2026-12-08, 'From Specification-v0.2, implement STB-04.6. Run reviews without "
    "asking I'm afk'). Built by this session, Fable 5.2. Before start: list_sessions showed the session 'STB-04.5 "
    "implementation' working in the checkout (the review gaps of STB-04.5; its two files have the same sha256 "
    "before this step's start and after its done). Lean first, per the owner's rule: one Opus 5.5 high agent wrote "
    "verification/lean/ResidualCorrection.lean (73k tokens, 95 s; 10 theorems, none weakened); compiled again by "
    "the session, clean. A throwaway probe test in the checkout, removed before start "
    "(handoff/redgreen-stb04/stb04.6-probe-family.txt, stb04.6-probe-disturbed.txt), measured that on the Hilbert "
    "family (orders 6 to 10, four forms, both methods, 40 runs, faults.skipRefinement) every row of the residual is "
    "already under its rounding floor before any call, on a fresh factorization, and that one call lowers the "
    "residual by a factor of 4 in 15 of the 40: the row's test holds through the second half of its 'or' in every "
    "run and cannot tell a correction from none. Tests first: ResidualCorrectionTests (RefinementTests.swift, 7 "
    "tests), with the correction itself tested on a disturbed vertex. Red against a compile stub that returns 0 "
    "and corrects nothing: 205 expectations in 5 of 7 tests (stb04.6-red.txt; the row's test fails only on the "
    "returned value). Source: SimplexEngine.residualCorrection() in SimplexEngine+Driver.swift, internal; no "
    "correction without hasFactor; a residual that is not finite returns infinity and corrects nothing. Green 7 of "
    "7 (stb04.6-green.txt); ZTronLPSimplexTests 232 tests, failing only in the three suites of known findings "
    "(stb04.6-simplex-target.txt). Closed with --no-build: the build with warnings as errors was not run. "
    "Scripts/lint.sh names neither file. No mutation. The row's Built text and NOTES.md written after done "
    "(handoff/amendments/amend_stb04_6_built.py). The row's review (Opus 5.5 high, this step) was started without "
    "asking, at the owner's word."
)

spec = SPEC.read_text()
notes = NOTES.read_text()
for old in (WHAT_OLD, TEST_OLD):
    if spec.count(old) != 1:
        sys.exit(f"{spec.count(old)} matches, nothing written: {old[:60]}")
if SECTION in notes:
    sys.exit("the notes already hold the section, nothing written")
for built in (WHAT_BUILT, TEST_BUILT):
    if "|" in built:
        sys.exit("a cell text holds a column separator, nothing written")
if len(sys.argv) > 1 and sys.argv[1] == "check":
    sys.exit("check: anchors found once, no separator in a cell, nothing written")
head, tail = WHAT_OLD.split(" | ", 1)
spec = spec.replace(WHAT_OLD, head + WHAT_BUILT + " | " + tail)
cell, rest = TEST_OLD.split(" | ", 1)
spec = spec.replace(TEST_OLD, cell + TEST_BUILT + " | " + rest)
SPEC.write_text(spec)
NOTES.write_text(notes.rstrip("\n") + "\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.6", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.6, NOTES.md and the journal amended")
