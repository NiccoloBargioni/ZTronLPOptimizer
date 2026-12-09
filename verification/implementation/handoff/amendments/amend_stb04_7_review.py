"""Row STB-04.7 of SPECIFICATION-v0.2.md, NOTES.md and the journal: the row's review (2026-12-09).
Exact replacement and appended text; nothing is written unless the anchor is found once and the
notes do not hold the section yet.

usage: python3 -I amend_stb04_7_review.py check | write
"""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

mode = sys.argv[1] if len(sys.argv) > 1 else "check"

ROW_OLD = "(`stb04.7-warnings-as-errors-scratch-copy.txt`). No mutation. | Fable 5.2 · xhigh"
ROW_REVIEW = (
    " Review (Opus 5.5 · high, 2026-12-09, `handoff/review-stb04-7/report.md`; 226k tokens, 47 tool calls, 11.0 "
    "minutes; started without asking, at the owner's word): 9 findings, recorded as 0 fixed: nothing repaired, no "
    "test added, no sentence corrected. 1, **the loop moves basic values after `refine` has measured the vertex, "
    "and nothing measures them again**: a basic value that sits on a bound can leave the answer outside it by more "
    "than the tolerance. Shown on a 2 × 2 basis with a condition number of 9.2e8, in a Python model of the solve "
    "and not in the engine: the calls return 5.7e-16 and 1.8e-16, and the degenerate value ends 1.28e-7 under its "
    "bound at a tolerance of 1e-7 (rerun by the session with the reviewer's script; a second basis moves by "
    "4.8e-4). `unscaledViolation` allows 1.9e-7 there, so the answer stays \"optimal\", with `violation.bounds` at "
    "1.28e-7 where it was 0. On the 72 probe runs the loop moved a value by more than 1e-7 in 40, and none crossed "
    "a bound. The ways out are the owner's: the placement before the vertex is measured, or a measurement of the "
    "bounds after the loop. 2, on the step's own large-term row the record trades the row's 1.5e-4 for one more "
    "unit in the last place outside the column's bound, and the model, which has no feasible point, loses its only "
    "warning. 3, the failing test of the step shows a change of one unit in the last place (2.2e-16, an eighth of "
    "the floor) and would pass if \"the floor apart\" were read as a sum and not as a maximum; what is real behind "
    "it is 1. 4, after an accepted pass the factorization can carry updates (the methods stop refactoring to "
    "verify after their eighth check: `SimplexEngine+Dual.swift:214`, `SimplexEngine+Primal.swift:686`, read by "
    "the session) and the loop asks only for `hasFactor`. 5, test gaps: three mutants pass every test (the call at "
    "the exit where rounding leaves nothing to refine removed; the end call kept only where the pass gave up; the "
    "loop moved before the pass's own warning of how far it moved the solution), four more are equivalent on the "
    "iterates; `theCorrectionIsRepeatedWhileTheResidualFallsByFour` repeats the code's own logic. 6, a correction "
    "that is not finite, from a finite residual, is written into x (finding 3 of the review of STB-04.6, now "
    "reached by every run without a limit). 7, sentences that are too wide, in the step's two doc comments and six "
    "test comments, and one older sentence the step makes false (\"The pass can only replace an optimal answer by "
    "a better one\"). 8, a run whose tolerances are both at 1e-10 or under gets no correction. 9, the green run "
    "handed to the reviewer did not hold `RefinementTests`; the whole-target run does, and the suite passes there. "
    "Found sound: the loop against the row; no call where the answer stands on the method's own iterates or after "
    "a stop; the factorization at the three sites is the current basis's; `conclude` cannot undo the correction; "
    "the duals stay consistent; nodes, probes and CP-SAT are untouched; the crossover's last run already reaches "
    "the loop; the Lean file models the loop."
)

SECTION = "## The review of STB-04.7 — for STB-04.8, the owner"
NOTES_TEXT = f"""
{SECTION}

- **The review** (Opus 5.5 · high, 2026-12-09, `handoff/review-stb04-7/report.md`, saved by the
  session from the reviewer's last message; its two Python models are under
  `handoff/review-stb04-7/models/`; 226k tokens, 47 tool calls, 11.0 minutes; started without
  asking, at the owner's word "Run reviews without asking I'm afk"; no other session was
  running it). Read-only, no Swift. 9 findings, **recorded as 0 fixed: nothing repaired, no
  test added, no sentence corrected.** `Sources/` and the test files are as in
  `refs/steps/STB-04.7`.
- **1, the loop moves basic values after `refine` has measured the vertex, and nothing
  measures them again.** At the exit "optimal at the tighter tolerances" the vertex is judged,
  then the loop runs, and what follows (`warnIfIllConditioned`, `conclude`, `makeOutcome`)
  reads no value against a bound; `conclude` takes "optimal" as primal feasible. A basic
  value that sits on a bound (a degenerate vertex) can so leave the answer outside it by more
  than the tolerance.
  - The reviewer's example, in a Python model of a 2 × 2 solve with partial pivoting, not in
    the engine: B = [[1.3113825612459489, 0.7653535352582266], [1.3162673499331454,
    0.7682044167338918]], condition number 9.2e8, right-hand side (4.023735783078056,
    4.0387238659979525). The computed solution has a residual of 5.7e-16 and its second
    value is 1.283e-7 above the exact one. With that value's lower bound set to the computed
    value, the calls return 5.7e-16 and 1.8e-16 (two calls) and the value ends 1.283e-7 under
    its bound: outside a tolerance of 1e-7. **Rerun by the session** (`models/c_kappa.py`: the
    same numbers; `models/c_example.py`, a worse basis: 4.8e-4).
  - What the caller would get: `unscaledViolation` allows 1e-7·max(1, the value) = 1.9e-7, so
    the answer stays "optimal" with `violation.bounds` 1.28e-7 where it was 0, and no warning
    names a column bound. With the larger move the unscaled second run starts, which ends in
    the loop again (the reviewer's reading of `Simplex.swift:318`; not run).
  - On the probe's 72 runs the loop moved a value by more than 1e-7 in 40 (counted by the
    reviewer from the probe file); none crossed a bound.
  - When it cannot happen, in the reviewer's words: a value crosses only if its correction
    exceeds the room it has, and the correction is at most a row of B⁻¹ times ‖r‖∞; roughly a
    condition number under 4.5e8 at unit scale.
  - **Not built as an engine test**: the bound has to equal the value the engine's own solve
    computes, which a first run must find, and the method may then end on another basis. Not
    attempted.
  - The session had measured this risk before the step (the probe's `pinf` and `boundExcess`
    columns: nothing on 72 runs) and built no guard: the choice between the row's loop and
    one that measures was the owner's since the review of STB-04.6. The reviewer's two ways
    out: the placement before the vertex is measured (`p1m0` in the probe files: the pass
    then judges the corrected vertex; a correction survives a stop there and
    `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing` compares bit for bit), or a
    measurement of the bounds after the loop with the iterates put back when it fails.
- **2, the large-term row.** `violation` goes from (8.9e-16, 1.5e-4) to (1.1e-15, 0): better by
  the larger number, one unit in the last place worse on the column's bound; and the model,
  which no point satisfies, was "optimal" with one warning and is "optimal" with none. The
  step's notes say the first; the second is the reviewer's.
- **3, the step's failing test is one unit in the last place.** 6.492584248007915e-13 −
  6.490363801958665e-13 = 2⁻⁵², an eighth of the floor (checked by the session). The test
  reads the floor as the row's test does, `max(unrefined, floor)`; read as
  `unrefined + floor` it passes. It stays as it is. Its comment "the two runs differ by the
  loop alone" holds for the run measured (no refactorization at the entry of `refine`), not
  by construction.
- **4, a factorization with updates.** After an accepted pass the factorization is fresh only
  while the method's count of verifications is under 8 (`SimplexEngine+Dual.swift:214`,
  `SimplexEngine+Primal.swift:686`: read by the session, as said); after that "optimal" can
  come back on updated factors, and the loop asks only for `hasFactor` where
  `warnIfIllConditioned` asks for no update too. The other two exits are always fresh.
  Reached by no test; it is trap 7 of the review of STB-04.6.
- **5, mutants, read and not run.** Killed, by the bit-for-bit line of
  `theCorrectionIsRepeatedWhileTheResidualFallsByFour`: 2 passes, 4 passes, the factor 2
  (order 6, equality, primal has a ratio of 3.55), the factor 8 (order 8, equality, primal:
  4.32), `previous` never updated, 1 pass; the two calls of `refine` removed, by their tests.
  **Pass every test**: (a) the call at the exit "rounding at the level of the tolerances"
  removed; (b) the end call kept only where the pass gave up (the accepted branch has no
  test: its tests would need a run without the loop to compare with); (c) the loop moved
  before the pass's warning of how far it moved the solution (the number in the warning
  changes, and can cross its 1e-6). Equivalent on the iterates: `<=` to `<`, the `isFinite`
  guard removed, the `hasFactor` guard removed, the loop before `tol = entry`. And
  `theCorrectionIsRepeatedWhileTheResidualFallsByFour` writes out the code's own logic: it
  holds the code to the row's sentence as the author read it, not to §4.3.
- **6, a correction that is not finite, from a finite residual**, is written into x; the next
  call returns infinity and the loop ends. Finding 3 of the review of STB-04.6, which every
  run without a limit now reaches. With scaling off the answer would be "optimal" with an
  infinite violation (the reviewer's reading; not run).
- **7, sentences** (not corrected). In `refineResidual`'s comment: "The first call corrects"
  and "Every call that is made corrects" (not a call that returns infinity). In `refine`'s:
  "The pass can only replace an optimal answer by a better one" (older; true of the pivots,
  not of the loop); "whose factorization the engine holds" (it may carry updates, 4);
  "before the run measures the answer" (`run` measures nothing; `Simplex.solve` and
  `postsolved` do); "already at `refinedTolerance`" (both tolerances at 1e-10 or under, or no
  row). In the tests: "the rounding of different sums" (in the failing run a basic value
  moved by one unit in the last place); "the rounding floor apart" (a maximum, not a sum);
  "as the runs leave them" (the runs without the pass); "no more than" (to 1e-6 relative);
  "x is moved until the row is met" and the demonstration's "moves x until the row is met"
  (at most three calls aimed at the residual: the row being met is what follows), and
  neither says that the model has no feasible point and now no warning.
- **8, tolerances at the target**: a run whose two tolerances are 1e-10 or under gets no
  correction (the first guard of `refine`). The step's notes say so; whether it should is the
  owner's.
- **9**: the reviewer had the green run of three suites, not the target's.
  `stb04.7-simplex-target.txt` has `RefinementTests`, `ResidualCorrectionTests`,
  `ResidualRefinementTests` and `RoundingFloorWarningTests` passing (checked again).
- **For STB-04.8, traced by the reviewer**: the callers of `engine.run` without a cutoff or
  an iteration limit, which now end in the loop, are `Simplex.solve`, the unscaled second
  run, the last pass of `runCrossover` (`InteriorPoint.swift:411`), and the root of branch
  and bound with either engine (with the interior point the root is refined twice, on two
  engines). Nodes, probes and CP-SAT's LP have a limit and are not. A later warm or hot start
  of the same engine recomputes the basic values. `conclude` does not recompute them at the
  three sites: no perturbation flag is set there.
- **Found sound by the reviewer:** the loop against the row (two calls unless the first
  residual is not finite, three when the second is at most a quarter of the first, a
  residual of 0 takes three); no call at the exits that stand on the method's iterates or
  after a stop; the duals and the checked dual bound do not depend on the basic values; the
  red and green runs match the step's counts; the Lean file's definitions are the Swift
  loop, and its theorems say what the comments cite them for.
- **Open, for the owner** (none started): 1, which of the two ways out, with the 2 × 2 as a
  failing test in the engine first; the tests for 4 and 5 (b), which need a run that ends an
  accepted pass on updated factors, or a switch that leaves the loop out; the guard of 6;
  the sentences of 7; 2 and 8 as choices; and the three items the step's notes already give.
"""

NOTE = (
    "The row's review, started without asking at the owner's word ('Run reviews without asking I'm afk'). No "
    "other session was running it. One Opus 5.5 high agent, read-only, on scratchpad copies of refs/steps/STB-04.7 "
    "and of the start snapshot: 226k tokens, 47 tool calls, 11.0 minutes. It ran no Swift; two Python models, "
    "kept under handoff/review-stb04-7/models. 9 findings, recorded as 0 fixed; nothing repaired, no test added, "
    "no sentence corrected: 1 the loop moves basic values after refine has measured the vertex and nothing "
    "measures them again: on a 2 x 2 basis with a condition number of 9.2e8, in a Python model and not in the "
    "engine, a value on its bound ends 1.28e-7 outside it at a tolerance of 1e-7 (rerun by the session: the same "
    "numbers); unscaledViolation allows 1.9e-7 there; on the 72 probe runs none crossed; 2 on the large-term row "
    "the record trades 1.5e-4 on the row for one more ulp on the column's bound and the infeasible model loses "
    "its only warning; 3 the step's failing test is a change of one ulp, an eighth of the floor, and would pass "
    "with the floor read as a sum; 4 after an accepted pass the factorization can carry updates (after the "
    "methods' eighth verification; lines read by the session) and the loop asks only for hasFactor; 5 three "
    "mutants pass every test (the call at the exit where rounding leaves nothing to refine; the end call on the "
    "accepted branch; the loop before the pass's warning), read and not run; 6 a correction that is not finite "
    "from a finite residual is written into x; 7 sentences too wide in two doc comments and six test comments, "
    "and one older sentence the step makes false; 8 no correction when both tolerances are at 1e-10 or under; 9 "
    "the green run given to the reviewer lacked RefinementTests (the target's run has it, passing). Found sound: "
    "the loop against the row, the sites, conclude, the duals, the other callers, the Lean file. Report saved by "
    "the session at handoff/review-stb04-7/report.md."
)

spec = SPEC.read_text()
notes = NOTES.read_text()
if spec.count(ROW_OLD) != 1:
    sys.exit(f"{spec.count(ROW_OLD)} matches, nothing written")
if SECTION in notes:
    sys.exit("the notes already hold the section, nothing written")
if "|" in ROW_REVIEW:
    sys.exit("the cell text holds a column separator, nothing written")
if mode != "write":
    sys.exit("check: anchor found once, no separator in the cell, nothing written")
cell, rest = ROW_OLD.split(" | ", 1)
spec = spec.replace(ROW_OLD, cell + ROW_REVIEW + " | " + rest)
SPEC.write_text(spec)
NOTES.write_text(notes.rstrip("\n") + "\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.7", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.7, NOTES.md and the journal amended with the review")
