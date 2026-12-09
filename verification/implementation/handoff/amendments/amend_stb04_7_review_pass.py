"""Row STB-04.7 of SPECIFICATION-v0.2.md, NOTES.md and the journal: after the review, at the
owner's word (2026-12-09): failing tests for findings 1, 4 and 6, the sentences of finding 7.
Exact replacement and appended text; nothing is written unless the anchor is found once and the
notes do not hold the section yet.

usage: python3 -I amend_stb04_7_review_pass.py check | write "<what the build with warnings as errors said>"
"""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

mode = sys.argv[1] if len(sys.argv) > 1 else "check"
BUILD = sys.argv[2] if len(sys.argv) > 2 else "(not given)"

ROW_OLD = "the crossover's last run already reaches the loop; the Lean file models the loop. | Fable 5.2 · xhigh"
ROW_PASS = (
    " At the owner's word (asked \"Should I write the failing tests for findings 1, 4 and 6 and correct the "
    "sentences of finding 7 myself, with no agent (about 25 minutes)?\": \"Yes, do both\"), by the session, no "
    "agent, nothing repaired, no line of code changed. Three tests that fail on purpose, in "
    "`ResidualRefinementFindingTests` (4 now): `afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds` "
    "(finding 1, **in the engine**: two equations with a condition number of 2.7e10, started on the basis of both "
    "columns; with the second column's bound on the value the run without the pass computes, that run is optimal "
    "with nothing outside a bound and the rows met to 1e-12, and the run with the pass is \"optimal\" with that column 2.55e-6 outside its "
    "bound, at a tolerance of 1e-7; both methods); `theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates` "
    "(finding 4: the state is made by hand, an update that changes no column; the loop moves the iterates there; "
    "it does not raise the residual in that state); `aFiniteResidualLeavesEveryValueFinite` (finding 6: the "
    "logical of a row at 1e305, a residual that is finite; after the loop 7 of the 16 values are not finite). One "
    "demonstration in `ResidualRefinementTests` (11 now) for finding 3, "
    "`demonstration_readAsASumTheRowsWordsHoldOnOrders6To14`. The sentences of finding 7 corrected: the two doc "
    "comments of the step and the older sentence in `SimplexEngine+Driver.swift` (doc comment lines only against "
    "`refs/steps/STB-04.7`), five test comments, and the demonstration's comment in "
    "`RoundingFloorWarningTests.swift`. `ZTronLPSimplexTests` 247 tests, failing only in the three known finding "
    "suites and in `ResidualRefinementFindingTests` (7 expectations in 4 tests); `ReadmeHilbertTableTests` passes "
    "(`stb04.7-review-simplex-target.txt`, `stb04.7-review-findings-red.txt`). The build with warnings as errors, "
    "in the scratch copy: " + BUILD + ". Recorded as 3 fixed of 9: 3 (said by the test's comment and the "
    "demonstration), 7, 9. Open: 1, 4 and 6 (failing tests, no repair), 2, 5 and 8."
)

SECTION = "## After the review of STB-04.7: failing tests for 1, 4 and 6, the sentences of 7"
NOTES_TEXT = f"""
{SECTION}

- **At the owner's word** (2026-12-09; asked "Should I write the failing tests for findings 1, 4
  and 6 and correct the sentences of finding 7 myself, with no agent (about 25 minutes)?": "Yes,
  do both"). By the session, no agent. Nothing repaired. In `Sources/` only doc comment lines
  of `SimplexEngine+Driver.swift` differ from `refs/steps/STB-04.7` (compared with the comment
  lines taken out). The step was not reopened in the journal.
- **Finding 1 is reproduced in the engine**:
  `afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds`
  (`ResidualRefinementFindingTests`, both methods, no presolve, no scaling).
  - The model: the rows (1.3113825612459489, 0.7653535352582266) and (1.3162673499331454,
    0.7682044123410995), both equal to their right-hand sides 4.153472193008351 and
    4.16894352454849, costs (1, 1), columns in [0, 10]. Condition number 2.7e10, second pivot
    1.5e-10 (computed in exact fractions): the factorization accepts the basis of both columns.
  - The run starts on that basis (`WarmStart.basis`) and is optimal on it. On the wide
    bounds the pass moves the second column by more than twice the tolerance (the test
    asserts it, and takes the side from the sign). With that column's bound set on the value
    the run without the pass computes: without the pass "optimal", nothing outside a bound and
    the rows met to 1e-12; with the pass "optimal", **the column 2.5544e-6 outside its bound** at a tolerance of 1e-7,
    `violation` (2.55e-6, 0), `primalInfeasibility().max` 2.55e-6. The LP with that bound has
    no feasible point in exact arithmetic: the computed vertex is a point that meets every row
    and bound within the tolerances, and the loop moves the answer off it onto the basis's
    exact vertex, which does not.
  - What was tried first, in the scratch copy (`stb04.7-review-probe.txt`): from a cold start
    the engine does not reach the basis of both columns on the reviewer's models: it ends on
    one column and one logical, a point that meets both rows to 1.9e-12, and the pass has
    nothing to do. Started on the basis of both columns, the run does not keep the reviewer's
    second basis (condition number 9e12, second pivot 3.7e-12): it ends on one column and one
    logical after one pivot; that the factorization's singularity test refuses it is the
    session's reading, not checked. Its first (9.2e8) gives 1.097e-7 in the
    engine, where its Python model has 1.283e-7: outside the tolerance by a tenth of it, which
    another machine's arithmetic could turn; hence the basis above, 30 times worse.
  - So the defect needs a run that ends, or starts, on a badly conditioned basis with a basic
    value on its bound; a caller's warm start is one way to get there.
- **Finding 4**, `theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates`: no run of the tests
  ends an accepted pass on updated factors, so the state is made by hand on the vertex of
  order 8: the column of position 0 enters in its own place (its transformed column is exactly
  the unit vector), which leaves one update and the same basis. The loop moves the iterates
  there. What should hold is written so that either repair passes: the iterates are left as
  they are, or the factorization is made afresh first. **In this state the loop does not raise
  the residual** (5.3e-16 to 3.9e-16 in the probe): the test shows that the loop solves on
  updated factors, not a harm; a harm needs an update that drops entries.
- **Finding 6**, `aFiniteResidualLeavesEveryValueFinite`: on the vertex of order 8 the logical
  of the first row whose logical is nonbasic is moved to 1e305. The residual is then 1e305,
  finite; after the loop the values of 7 of the 16 columns are not finite (0, 2, 3, 4, 6, 7
  and 13 in the run recorded).
- **Finding 3**, a demonstration in `ResidualRefinementTests`:
  `demonstration_readAsASumTheRowsWordsHoldOnOrders6To14` (every run that keeps its basis is at
  most the unrefined violation plus the largest floor; at least one is above their maximum).
  The failing test of the step stays, with its comment saying that it is one unit in the last
  place and which reading it takes.
- **The sentences of finding 7, corrected** (each old sentence is in
  `handoff/redgreen-stb04/stb04.7-review-edit.py`):
  - `refineResidual`: a call whose residual is not finite corrects nothing and ends the loop;
    each call that returns a finite residual corrects, the last one too.
  - `refine`: "The pivots of the pass can only replace an optimal answer by a better one",
    with a sentence that the refinement which comes last is not held to that; the step's
    paragraph now says "a basis that the engine holds a factorization of", "before the outcome
    is made and `Simplex` measures the answer", that the factorization is fresh except after
    an accepted pass, that the values the refinement moves are not compared with their bounds
    again, and that the first guard leaves when both feasibility tolerances are at
    `refinedTolerance` or under or the problem has no row.
  - Tests: under the floor a difference is rounding, of another vertex or of values the loop
    moved (the row's test); "the runs without the pass" (two tests); "to a millionth of it";
    that `theCorrectionIsRepeatedWhileTheResidualFallsByFour` holds the loop to the step's
    reading of the row and not to §4.3's count; that the large-term model has no feasible
    point, that x ends 5 units in the last place above its bound where it was 4, and that
    the loop's part is seen in the run against the stub; the finding test's reading (a
    maximum) and when "the loop alone" holds; in `RoundingFloorWarningTests.swift`, that the
    model is answered "optimal" with no rounding floor warning.
  - Not changed: no comment says more about findings 2 and 8 than before; they are choices.
- **Recorded as 3 fixed of 9**: 3, 7, 9 (9 needed nothing: the target's run holds
  `RefinementTests`, passing). Open: 1, 4, 6 (each a failing test now), 2, 5, 8.
- Runs (`handoff/redgreen-stb04/`): `stb04.7-review-simplex-target.txt` (247 tests, failing
  only in `RoundingFloorWarningFindingTests` (3), `LargeTermRowFindingTests` (8),
  `CheckedDualBoundFindingTests` (13) and `ResidualRefinementFindingTests` (7 expectations in 4
  tests); `ReadmeHilbertTableTests` passes), `stb04.7-review-findings-red.txt` (the failing
  lines of the four finding tests), `stb04.7-review-probe.txt` (the reviewer's two models in
  the engine), `stb04.7-review-edit.py` with `stb04.7-review-tests.swift.txt`. The build with
  warnings as errors, in the scratch copy on these files: {BUILD}. Not run: the other
  targets (no line of code changed), any mutation. `Scripts/lint.sh` names none of the three
  files.
- **Open, for the owner**: the repair of finding 1 (the placement before the vertex is judged,
  or a measurement of the bounds after the loop with the iterates put back; the Lean file
  has the loop that keeps only measured points, which by itself does not see a bound); then
  4 and 6, which either a guard or a refactorization closes; 5 (three mutants that pass,
  not run); 2 and 8 as choices.
"""

NOTE = (
    "After the review, at the owner's word (2026-12-09, asked 'Should I write the failing tests for findings 1, 4 "
    "and 6 and correct the sentences of finding 7 myself, with no agent (about 25 minutes)?': 'Yes, do both'). By "
    "this session, no agent, nothing repaired; in Sources only doc comment lines of SimplexEngine+Driver.swift "
    "differ from refs/steps/STB-04.7. Three tests that fail on purpose in ResidualRefinementFindingTests: "
    "afterThePassEveryBasicValueIsWithinTheToleranceOfItsBounds (finding 1 reproduced in the engine: two "
    "equations with a condition number of 2.7e10, started on the basis of both columns; with the second column's "
    "bound on the value the run without the pass computes, the run with the pass is 'optimal' with that column "
    "2.55e-6 outside its bound at a tolerance of 1e-7, where the run without it has nothing outside a bound; "
    "from a cold start the engine does not reach that basis, and started on the reviewer's second basis the run "
    "does not keep it), "
    "theLoopDoesNotSolveOnAFactorizationThatCarriesUpdates (finding 4; the state made by hand; no rise of the "
    "residual in it), aFiniteResidualLeavesEveryValueFinite (finding 6: 7 of 16 values not finite after the "
    "loop). One demonstration for finding 3 (read as a sum the row's words hold on orders 6 to 14). The sentences "
    "of finding 7 corrected in the step's two doc comments, the older sentence of refine, five test comments and "
    "the demonstration of RoundingFloorWarningTests. ZTronLPSimplexTests 247 tests, failing only in the three "
    "known finding suites and ResidualRefinementFindingTests (7 expectations in 4 tests); ReadmeHilbertTableTests "
    "passes. The build with warnings as errors in the scratch copy: " + BUILD + ". Recorded as 3 fixed of 9 "
    "(3, 7, 9); open 1, 4, 6 (failing tests), 2, 5, 8."
)

spec = SPEC.read_text()
notes = NOTES.read_text()
if spec.count(ROW_OLD) != 1:
    sys.exit(f"{spec.count(ROW_OLD)} matches, nothing written")
if SECTION in notes:
    sys.exit("the notes already hold the section, nothing written")
if "|" in ROW_PASS:
    sys.exit("the cell text holds a column separator, nothing written")
if mode != "write":
    sys.exit("check: anchor found once, no separator in the cell, nothing written")
if len(sys.argv) < 3:
    sys.exit("write needs the result of the build with warnings as errors")
cell, rest = ROW_OLD.split(" | ", 1)
spec = spec.replace(ROW_OLD, cell + ROW_PASS + " | " + rest)
SPEC.write_text(spec)
NOTES.write_text(notes.rstrip("\n") + "\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.7", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.7, NOTES.md and the journal amended with the pass after the review")
