"""Row STB-04.6 of SPECIFICATION-v0.2.md, NOTES.md and the journal: the row's review (2026-12-08).
Exact replacement and appended text; nothing is written unless the anchor is found once and the
notes do not hold the section yet. The review event itself is written by `step.py review`."""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

TEST_OLD = "the build with warnings as errors was not run; no mutation. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |\n| STB-04.7 |"
REVIEW = (
    " Review (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-6/report.md`; 219k tokens, 15.1 minutes; started "
    "without asking, at the owner's word): 12 findings, recorded as 0 fixed; nothing repaired, no test added. 1, "
    "the row's claim is false in general for doubles: a 2 × 2 basis where one call lowers the residual by a factor "
    "of 3.5 and nothing was under a floor (a basis the factorization's singularity test refuses); a basis it "
    "accepts, unit triangular with −1 above the diagonal, where one call raises the residual from order 57 on; "
    "and, under this row's per-row reading only, B = diag(3, 1), where the norm stays at 5.55e-17 while a row above "
    "its floor is corrected (redone by the session in exact fractions). On the family the condition number keeps "
    "the claim true. 2, the function returns the residual before its correction, so the loop of STB-04.7 always "
    "applies a correction it never measures and cannot undo one that hurts. 3, a δ that is not finite, from a "
    "finite residual, is written into x_B (not guarded, as the Built text says; the reviewer counts it a defect in "
    "a step that must do no harm). 4, test gaps: five mutants pass all 7 tests (read, not run): the nonbasic "
    "structural columns skipped (every one is 0 on the family); a plain sum for δ with the compensated one kept "
    "for the returned value; corrections under 1e-12 relative left out; the skip of x_j = 0 widened to small "
    "values; a guard on updates since the refactor. And the row's own expectation, lowered or already under, can "
    "never fail on the family. 5 to 8, traps for STB-04.7 and 04.8: "
    "`aStopInsideThePassKeepsTheAnswerAndRefactorsNothing` compares the points bit for bit; two infinities pass a "
    "test of falling by 4; a factorization with updates passes `hasFactor`; the crossover already ends in "
    "`engine.run` and so in `refine`. 9 and 10, sentences of the doc comment and of the test comments that are too "
    "wide (the basic solution needs an injective B and a δ that solves; a single product can overflow; a NaN "
    "reaches every basic column only through a dense solve; the tests' sum is the partials with a plain last sum, "
    "not `math.fsum`; a basic value at 0 moves by 1e-6, not by a millionth of its size). 11, `before > 1000 * "
    "floor` does not by itself make the test's factor of a million attainable. 12, the Lean file takes δ as given "
    "and does not model which column `head[k]` is."
)

SECTION = "## The review of STB-04.6 — for STB-04.7, STB-04.8, the owner"
NOTES_TEXT = f"""
{SECTION}

- **The review** (Opus 5.5 · high, 2026-12-08, `handoff/review-stb04-6/report.md`, saved by the
  session from the reviewer's last message; its Python models are under
  `handoff/review-stb04-6/models/`; 219k tokens, 50 tool calls, 15.1 minutes; started without
  asking, at the owner's word "Run reviews without asking I'm afk"; no other session was
  running it). Read-only, no Swift. 12 findings, **recorded as 0 fixed: nothing repaired, no
  test added, no sentence corrected.** `Sources/` and the test file are as in
  `refs/steps/STB-04.6`.
- **1, the row's claim is false in general for doubles** ("one call lowers the residual by a
  factor of 4 or more, or it was already under the floor"), and the loop of STB-04.7 rests
  on it:
  - (a) B = [[1, 1], [1, 1 + 2⁻⁵²]], x_B = 0, logicals (1, 3.5): the residual goes from
    (−1, −3.5) to (−1, −1), a factor of 3.5, and nothing was under a floor. Reproduced by the
    session with the reviewer's `models/claimE2.py`. `DenseLU`'s singularity tolerance
    (1e-11) refuses this basis.
  - (b) A basis the factorization accepts: unit upper triangular with −1 above the diagonal
    (every pivot 1, condition about 2^m). In the reviewer's model of the solve the ratio of
    the residual after to before is 0.18 at order 53, 0.83 at 54, and 2.5 to 27 at 57 to 60:
    **the correction raises the residual**. From the computed vertex at order 60 every row is
    under its floor and one call still raises the norm from 0.587 to 0.631. Not rerun by the
    session (`models/tri.py` takes a seed).
  - (c) Under this step's per-row reading only: B = diag(3, 1), logicals (1, 2⁻²⁰⁰),
    x = (the double of 1/3, 2⁻²⁰⁰·(1 + 2⁻⁴⁰)). Row 1 is under its floor and too small to move
    x₁; row 2 is above its floor and is corrected to 0; the norm stays at 5.55e-17. Redone by
    the session in exact fractions, independently: the same numbers. Under the readings
    "the row that attains the norm" and "the largest floor" this case counts as already
    under: **the strictest reading, which the step built, is the one under which the row's
    sentence is false at a condition number of 3.** The built test is not wrong by it (the
    family is under the floor in every row); the choice of reading is open again.
  - What the claim needs, in the reviewer's words: roughly c·m·ρ·κ(B)·ε < 1/4. On the family
    κ ≤ 1.6e13.
- **2, the interface.** Call k measures r_k and then applies δ_k: a loop "while it falls by a
  factor of 4, at most 3 times" always applies a correction it never measures, and when it
  learns that the last one raised the residual it has already applied the next. Measured in
  the probe files: a second call raised the residual in 3 of the 40 family runs and in 25 of
  the 39 readable disturbed runs (counted again by the session), at rounding level there;
  with 1 (b) the raise can be large. `refine`'s rule "the pass can only replace an optimal
  answer by a better one" is not kept by this interface alone. The reviewer's ways out, none
  built: STB-04.7 keeps a copy of x_B and the best measured residual and restores it (it
  needs a measurement without a correction, which does not exist); or the function is split
  into a norm and a correction; or it returns the residual before and after. **The owner's
  decision, before STB-04.7.**
- **3, a δ that is not finite, from a finite residual, is written into x_B**
  (`SimplexEngine+Driver.swift`, the last three lines of the function). The step left it
  unguarded on purpose, as `computePrimals` is, and says so; the reviewer counts it a defect
  here, because the function's own comment gives that reason for the guard on r. Its
  example, by reasoning and not run: the triangular basis of 1 (b) at order 1075 or more. A
  guard is one loop over δ; its test needs a basis with a solve that overflows.
- **4, test gaps. Five mutants pass all 7 tests** (read by the reviewer, none run):
  - (a) the nonbasic structural columns left out of the sum: on the family every one of them
    is exactly 0 (bounds 0 or infinite, free columns placed at 0), and the disturbance moves
    basic values only. "Basic or not" is exercised by no test. Needs a vertex with a nonbasic
    structural column at a bound that is not 0.
  - (b) δ built from a plain sum, the compensated one kept for the returned value: on the
    family and on the disturbed vertex a plain-sum correction already lands under the floor
    (`plainAfter` in the probe file). **No test shows what the compensated sum buys the
    correction; only the returned value shows it.**
  - (c) corrections under 1e-12 relative left out: the family's residuals are near 1e-16 and
    the disturbed ones near 1e-6; nothing is tested between. Needs a disturbance near 1e-12.
  - (d) the skip of x_j = 0 widened to magnitudes under 1e-30.
  - (e) a guard on `factor.updatesSinceRefactor == 0` added: no run ends on updated factors.
  - **The row's own expectation ("lowered or already under", `RefinementTests.swift:306`)
    cannot fail on the family**, whatever the function does to x: "already under" is
    computed before the call and is true in all 40 runs. The step said so of a function that
    corrects nothing; it holds of one that wrecks x too.
  - Killed, by the reviewer's reading: a plain sum everywhere, the logical term left out or
    with the other sign, δ with the other sign or written by position, the norm returned
    after, either guard removed, the last row left out, the high part alone.
  - The tolerance `1e-9 * before` is tight on the family (about 1e-24) and loose on the
    disturbed and no-factor tests (about 1e-15): there a plain sum passes.
- **5 to 8, for STB-04.7 and 04.8** (checked by the session by reading):
  - 5: `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing` (`RefinementTests.swift:82`)
    expects `stopped.primal == plain.primal` bit for bit. A correction made in `refine`
    before the copy `start` is taken survives the stop and breaks it; one made after is
    thrown away by every pass that is rejected or stopped. On two of the three paths that
    end in `standOnUpdatedAnswer` (a basis the fresh factorization refuses; a pass that
    leaves without an optimal basis) `hasFactor` is false: a call there corrects nothing
    and its return does not say so.
  - 6: a return of `.infinity` passes `r <= previous / 4` against an infinite start. The
    loop should test `isFinite`, and stop at the floor, which the function does not know.
  - 7: a factorization with updates since its refactor passes `hasFactor`. The eta file
    drops entries at or under 1e-14 (`BasisFactorization.swift:135`), so the solve is with
    another matrix (`inexact_solve_leaves_the_difference_of_the_matrices`); the reviewer
    estimates that what is left fails the factor of 4 near a condition number of 2.5e13
    (order 10 has 1.6e13). After `refine`'s own pass is accepted the factors have updates.
    The reviewer found no healthy case that the `hasFactor` guard refuses; the guard on
    values that are not finite refuses a residual whose exact value is finite only near
    1e307.
  - 8: `runCrossover` ends in `engine.run` (`InteriorPoint.swift:411`), which calls `refine`:
    what STB-04.7 adds there already reaches the crossover vertex, so STB-04.8 may have
    nothing to add or would correct twice. The function is internal; another module needs
    `package`.
- **9 and 10, sentences that are too wide** (the step's doc comment and test comments; not
  corrected):
  - "keeps what the products and the additions round away": the low part's own additions
    round (`DoubleDouble.swift` says so of itself).
  - "a plain sum returns its own rounding": it returns the residual with an error of its
    size or more, and can return 0.
  - "In exact arithmetic one step lands on the basic solution wherever x_B started": the
    Lean theorem needs an injective B and a δ that solves, for the nonbasic values at hand.
  - "(an iterate that is not, or a row sum that overflows)": one product that overflows does
    it too; in the reviewer's model of the scaling 17 of the 64 entries of the scaled order-8
    matrix are above 1, so the test's fourth value overflows in the products of some rows
    and in the sums of others. The test's comment "whose products are finite" is false of
    those rows. Not run.
  - "would put a value that is not a number into every basic column": through a dense
    solve; a sparse one spreads it along its nonzeros only (the reviewer's belief, not run).
  - The tests' sum is the partials with a plain last sum, not `math.fsum`, which rounds the
    last sum correctly; "right to a unit in the last place" held in 1.6 million cases of the
    reviewer's model (worst 0.72) and is not proved. `largest` drops a NaN.
  - "by a millionth of its size": 1e-6·(1 + the magnitude); a basic value at 0 moves by 1e-6.
  - "has little to add" (`aSecondCallReturnsWhatTheFirstLeft`): nothing checks it, and the
    second call raises the residual in 25 of 39 disturbed runs.
  - The 40 runs are 31 distinct states (the two methods end alike on the packing form).
- **11**: `before > 1000 * floor` is sound as "above rounding" and does not by itself make
  `after <= 1e-6 * before` attainable; it holds because the measured ratio is 1.4e8 or more.
- **12, the Lean file**: its statements say what they are cited for, apart from the
  hypothesis the doc comment leaves out; it takes δ as given (existence is not proved), does
  not model which column `head[k]` is, and its `residual_sums_every_column` is over the
  structural columns only.
- **Found sound by the reviewer, by reading:** the signs and the position of `head[k]`
  (against `computePrimals`, `ftranColumn` and `DenseLU.refactor`); the scratch `work` (every
  reader writes it whole first); nothing the engine keeps goes stale; the step's finding
  about the family; the reading of the row as defensible.
- **Open, for the owner** (none started): the decision of 2 and 1 before STB-04.7 (what the
  loop may rely on, and whether a correction that does not help is undone); the guard of 3
  with its red test first; the tests for 4 (a) to (c), which need new models; the sentences
  of 9 and 10; the reading of the row, now that 1 (c) speaks against the strictest one.
"""

NOTE = (
    "The row's review, started without asking at the owner's word ('Run reviews without asking I'm afk'). No "
    "other session was running it. One Opus 5.5 high agent, read-only, on scratchpad copies of refs/steps/STB-04.6: "
    "219k tokens, 50 tool calls, 15.1 minutes. It ran no Swift: exact models in Python (the tests' sum, "
    "CompensatedSum, one correction on small systems, the scaling of the order-8 matrix), kept under "
    "handoff/review-stb04-6/models. 12 findings, recorded as 0 fixed; nothing repaired, no test added, no sentence "
    "corrected: 1 the row's claim (one call lowers the residual by 4 or it was under the floor) is false in "
    "general for doubles: a 2 x 2 basis with a factor of 3.5 (reproduced by the session with the reviewer's "
    "script), an accepted triangular basis where one call raises the residual from order 57 on (not rerun), and "
    "under the step's per-row reading B = diag(3, 1), where the norm does not move (redone by the session in exact "
    "fractions); 2 the function returns the residual before its correction, so the loop of STB-04.7 applies a "
    "correction it never measures and cannot undo one that hurts; 3 a delta that is not finite, from a finite "
    "residual, is written into x_B; 4 five mutants pass all 7 tests (read, not run): nonbasic structural columns "
    "skipped, a plain sum for delta, small corrections left out, the zero skip widened, a guard on updates; and "
    "the row's own expectation cannot fail on the family; 5 to 8 traps for STB-04.7 and 04.8 (a bit-for-bit test "
    "of refine, two infinities, updated factors pass hasFactor, the crossover already ends in refine); 9 and 10 "
    "sentences of the doc comment and the test comments that are too wide; 11 a guard of the disturbed test; 12 "
    "what the Lean file leaves out. Report saved by the session from the reviewer's last message "
    "(handoff/review-stb04-6/report.md). Row, NOTES.md and this note by "
    "handoff/amendments/amend_stb04_6_review.py. Put to the owner: the decisions of 1 to 3 before STB-04.7, and "
    "whether the gaps and sentences are closed."
)

spec = SPEC.read_text()
notes = NOTES.read_text()
if spec.count(TEST_OLD) != 1:
    sys.exit(f"{spec.count(TEST_OLD)} matches, nothing written")
if SECTION in notes:
    sys.exit("the notes already hold the section, nothing written")
if "|" in REVIEW:
    sys.exit("the cell text holds a column separator, nothing written")
if len(sys.argv) > 1 and sys.argv[1] == "check":
    sys.exit("check: anchor found once, no separator in the cell, nothing written")
cell, rest = TEST_OLD.split(" | ", 1)
spec = spec.replace(TEST_OLD, cell + REVIEW + " | " + rest)
SPEC.write_text(spec)
NOTES.write_text(notes.rstrip("\n") + "\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.6", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.6, NOTES.md and the journal amended")
