"""Row STB-04.7 of SPECIFICATION-v0.2.md, NOTES.md and the journal: what was built (2026-12-09).
Exact replacements and appended text; nothing is written unless each anchor is found once and
the notes do not hold the section yet.

usage: python3 -I amend_stb04_7_built.py check | write "<what the build with warnings as errors said>"
"""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

mode = sys.argv[1] if len(sys.argv) > 1 else "check"
BUILD = sys.argv[2] if len(sys.argv) > 2 else "(not given)"

WHAT_OLD = "before the answer is measured; skipped under `faults.skipRefinement`. | `theResidualIsRefinedToTheFloor`"
WHAT_BUILT = (
    " Built: `SimplexEngine.residualRefinementPasses` (3) and `refineResidual()`, in `SimplexEngine+Driver.swift` "
    "before `refine`. The loop is the row's sentence over the function of STB-04.6, which returns the residual as "
    "it was before its own correction: a first call; unless that residual was not finite, a second; a third when "
    "the second returned at most a quarter of what the first returned. Every call that is made corrects, so the "
    "correction of the last call is applied and never measured, and a second correction follows the first whatever "
    "the first left. No call is made without a factorization of the basis. \"Before the answer is measured\" is "
    "read as: on the answer `refine` leaves, before the run measures it (as row STB-04.8 says of the crossover "
    "vertex), not before the pass looks at the vertex. `refine` calls the loop at three of its exits: where "
    "rounding leaves the pass nothing to refine and the vertex stands; where the basis is optimal at the tighter "
    "tolerances too, the usual case; and at its end, on the vertex the pass was accepted on or on the one the run "
    "returned to after the pass gave up. Not called: where the answer stands on the method's own iterates "
    "(`standOnUpdatedAnswer`: the vertex of the fresh factorization was judged not optimal there); after a stop "
    "signal (nothing is factored, and `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing` compares bit for bit); "
    "for a run whose tolerances are already at the target, which leaves `refine` at its first line. Under "
    "`faults.skipRefinement` `refine` is not called at all (`run`), so nothing was added for it. Lean before the "
    "code (`verification/lean/ResidualRefinementLoop.lean`, core Lean, compiled by the session too: clean; one "
    "Opus 5.5 · high round, 91k tokens, 4 minutes; 26 theorems): the loop makes 1 to 3 calls; three if and only if "
    "the first two residuals are finite and the second is at most a quarter of the first; with an exact correction "
    "it ends on the basic solution; with a correction that divides the residual by 4 each time it ends at a 64th "
    "or less; **it can end above its start** (the wrong-factor step of STB-04.6's file: from 1 it leaves 4); "
    "**what it leaves is not determined by what the calls returned**; the variant that keeps a point only once a "
    "later call has measured it, which is not built, never ends above its start. Two statements of the brief were "
    "false as worded and are proved in their true form (the result can equal the point after the first call when "
    "corrections change nothing; the kept point can equal the third when points coincide). Not built, the owner's "
    "decision since the review of STB-04.6 (finding 2): undoing a correction that no later call measured as a fall."
)
TEST_OLD = "and never above the value under `skipRefinement`; `RefinementTests` passes. | Fable 5.2 · xhigh"
TEST_BUILT = (
    " Built: `ResidualRefinementTests` (in `RefinementTests.swift`), 10 tests written first, and "
    "`ResidualRefinementFindingTests`, 1 test that fails on purpose. **Measured before the step, in a scratch copy "
    "of the package (`handoff/redgreen-stb04/stb04.7-probe-*.txt`): the row's second half is false of the code "
    "without any loop.** On the family (orders 6 to 10, four forms, both methods, 40 runs) the pass pivots in 28 "
    "runs, and the violation it ends on is above the unrefined one in 8 runs, each at 6.7e-16 or less, under the "
    "largest rounding floor (1.8e-15); with the loop it is above in 8 runs as well (4.4e-16 or less). So \"never "
    "above\" is read to the floor: the violation is at most the largest floor, or at most the unrefined value. "
    "Read so, **the row's test passes before the step and does not see the loop** (green against the stub, "
    "`stb04.7-red.txt`). `demonstration_underTheFloorTheRefinedViolationIsSometimesAboveTheUnrefinedOne` holds the "
    "8 runs. In 7 runs (orders 9 and 10 with equality rows) the violation stays above the floor after the pass, "
    "2.9e-13 to 9.4e-12, while every row of the engine's residual is under its floor: it is a basic value outside "
    "a bound by less than the tolerance, which no correction of the residual reaches "
    "(`demonstration_whereTheViolationStaysAboveTheFloorTheResidualIsUnderIt`). The loop itself is tested on the "
    "engine: `theCorrectionIsRepeatedWhileTheResidualFallsByFour` (the row's sentence written out as two or three "
    "calls leaves the same iterates, bit for bit, on the 40 vertices as the runs leave them, 25 with two calls and "
    "15 with three, and moved off the vertex, all with three); `aDisturbedVertexIsRefinedByTheLoop` (to a "
    "millionth or less; only basic values move); "
    "`onTheFamilyTheLastCorrectionLeavesNoMoreThanTheLastResidualReturned` (80 runs; true there, not in general: "
    "the Lean file); `whereACallCorrectsNothingTheLoopChangesNothing`. That `refine` calls it: "
    "`aRunThatKeepsItsBasisEndsOnTheRefinedVertex` (the 12 runs that keep their basis end on the unrefined run's "
    "iterates after the loop, bit for bit, and the loop moved them in all 12) and "
    "`aPassThatGivesUpEndsOnTheRefinedVertex` (`faults.refinementIterationLimit = 0`, 40 runs, the same on a fresh "
    "factorization). **One model shows the loop in a record**, `aLargeTermRowIsMetAfterThePass`: x in [0, 1], y in "
    "[1, 2], 1e12·x − 1e12·y ≥ 1e-3; without the pass x is 4 units in the last place above its bound and the row "
    "is missed by 1.5e-4; with it x is 5 units above and the row is met (`violation` goes from (8.9e-16, 1.5e-4) "
    "to (1.1e-15, 0)). The step changes that answer, so the last two expectations and the comment of "
    "`demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` (`RoundingFloorWarningTests.swift`, of STB-04.4) "
    "were brought up to date with it: a second test file, beside the row's one. The finding, failing on purpose: "
    "`aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun` (Hilbert orders 6 to 14): at order 13, "
    "free columns, dual method, the run with the pass reports 6.4926e-13 where the run without it reports "
    "6.4904e-13, the floor being 1.8e-15, and the two runs differ by the loop alone. Red against a compile stub "
    "(the loop empty, `refine` unchanged): 133 expectations, 125 in 6 of the 10 tests and 8 in the demonstration "
    "brought up to date (`stb04.7-red.txt`); green 10 of 10 and the demonstration (`stb04.7-green.txt`); "
    "`ZTronLPSimplexTests` 243 tests, failing only in `RoundingFloorWarningFindingTests` (3), "
    "`LargeTermRowFindingTests` (8), `CheckedDualBoundFindingTests` (13) and the new finding (1); "
    "`ReadmeHilbertTableTests` passes (`stb04.7-simplex-target.txt`). The whole suite ran once in the scratch copy "
    "on the step's sources, before the last test was added: nothing else fails "
    "(`stb04.7-full-suite-scratch-copy.txt`; its two other failures are the README file, which the copy did not "
    "have, and the demonstration before it was brought up to date). 72 s in the journal. Closed with `--no-build`; "
    "the build with warnings as errors ran afterwards in the scratch copy, on the step's files: " + BUILD + ". No "
    "mutation."
)

SECTION = "## The residual refinement loop (STB-04.7) — for STB-04.8, STB-08, the owner"
NOTES_TEXT = f"""
{SECTION}

- **Built** (72 s in the journal, tests first; asked for by the owner by id, with "Run reviews
  without asking I'm afk"): `SimplexEngine.residualRefinementPasses` (3) and
  `SimplexEngine.refineResidual()`, internal and mutating, in `SimplexEngine+Driver.swift`
  between `residualCorrection` and `refine`; three calls of it in `refine`; a paragraph in
  `refine`'s doc comment.
  - The loop is the row's letter. `residualCorrection` is called; unless the residual it
    returns is not finite, it is called again; it is called a third time when the second
    call returned at most a quarter of what the first returned. No call without `hasFactor`.
  - **What the letter means with the function as STB-04.6 built it** (it returns the residual
    before its own correction): every call corrects; the correction of the last call is
    never measured; the second correction is applied whatever the first one left. So the
    number of corrections is 2 or 3, not "1, and another while it fell by 4" as §4.3 reads.
    This is finding 2 of the review of STB-04.6, which the notes there give to the owner. The
    row was built; the other loop (keep a point only once a later call has measured it as a
    fall by 4, so at most 2 of the 3 calls' corrections stay and the start is put back
    otherwise) is proved in the Lean file and not built.
  - **Where `refine` calls it**, and how "before the answer is measured" was read: on the
    answer `refine` leaves, before the run measures it (`conclude`, then the record's
    violation on the problem as given), as row STB-04.8 says of the crossover vertex. Not
    before the pass looks at the vertex: a correction there is thrown away by every pass that
    pivots, and survives a stop, where `aStopInsideThePassKeepsTheAnswerAndRefactorsNothing`
    compares bit for bit (trap 5 of the review of STB-04.6). The three exits: rounding at the
    level of the tolerances with the vertex standing; optimal at the tighter tolerances (the
    usual case); the end (the pass accepted, or given up and the basis refactored).
  - **Where it is not called**: after `standOnUpdatedAnswer` (three exits; the answer is the
    method's iterates because the fresh vertex was judged not optimal); after a stop signal
    (`hasFactor` is false); for tolerances already at `refinedTolerance` (the first guard);
    under `faults.skipRefinement`, a cutoff or an iteration limit (`run` does not call
    `refine`: node LPs, probes and CP-SAT's looks are not refined).
- **Lean before the code** (`verification/lean/ResidualRefinementLoop.lean`, core Lean, 486
  lines, compiled by the session too: exit 0, 26 theorems, axioms `propext`,
  `Classical.choice`, `Quot.sound`; one Opus 5.5 · high round, 91k tokens, 4 minutes). The
  model: points, a correction c, a residual ρ, a flag for "finite"; one call returns ρ of
  the point and moves it by c, or returns infinity and moves nothing.
  `three_passes_make_one_to_three_calls`; `three_passes_unrolled`; `three_calls_iff`;
  `second_correction_is_applied`; `exact_correction_loop` (ends on c p0, residual 0);
  `contracting_correction_loop` (ρ ≤ ρ0 / 64); `loop_can_end_above_its_start` (c p = 2p, the
  wrong-factor step of `ResidualCorrection.lean`: from 1, two calls, it leaves 4);
  `result_residual_not_determined_by_measurements` (two systems whose calls return 16, 1,
  1/8 and that end on 0 and on 100); and for the loop that is not built, `keepRun`:
  `keep_result_residual_bound` (the result is the point after k ≤ 2 corrections with
  ρ ≤ ρ0 / 4^k), `keep_result_not_above_start`, `keep_on_the_doubling_system` (it returns the
  start), `keep_exact_correction` (residual 0). Two sentences of the brief were false as
  worded, and the file says so: "the result is never p1" (`result_can_equal_p1`: a correction
  that sends everything to one point) and "never p3" for the kept loop (points can coincide).
- **Measured before the step, in a copy of the package in the scratchpad** (the checkout was
  not touched; `handoff/redgreen-stb04/stb04.7-probe-placements.txt`,
  `stb04.7-probe-orders-6-to-14.txt`, `stb04.7-probe-counts.txt`, with the patches that
  made them):
  - On the family (40 runs) `refine` leaves through "optimal at the tighter tolerances" in
    12 runs and through an accepted pass in 28. In all 40 the factorization at the exit has
    no update since its refactor.
  - **The row's "never above the value under `skipRefinement`" is false before the step**: in
    8 of the 40 runs the violation with the pass (no loop) is above the one without it, by
    rounding (0 against 1.1e-16, 4.4e-16 against 6.7e-16, …), every one under the largest
    floor of 1.8e-15. With the loop it is 8 runs too (not the same eight; 4.4e-16 at most).
  - **Where the violation is above the floor it is not a residual.** In 7 runs (order 9:
    equality primal and dual, free columns primal; order 10: equality primal and dual, free
    columns primal and dual) the record reports 2.9e-13 to 9.4e-12 after the pass (3.4e-10 to
    3.6e-9 without it, except order 10 free dual, which keeps its basis). The engine's
    residual is under its floor in every row there; a basic value is outside a bound by that
    amount, inside the tolerance. The loop moves such a value by about κ·‖r‖ in either
    direction: on orders 6 to 14 the reported violation of these runs changes by a factor
    of 1 ± 3e-3 at most.
  - The loop moved the iterates by up to 3.3e-6 (relative) on the family and 7.4e-6 on orders
    11 to 14. The engine's residual went from 2.3e-16–2.5e-15 to 5.6e-17–7.7e-16 on the family
    and from 1.2e-15–5.9e-15 to 2.1e-16–1.2e-15 on orders 11 to 14; it rose in none of the 72
    runs. No basic value left its bounds by more than the tolerance in any of them.
  - A placement before the vertex is measured (not built) and two loops that keep only
    measured points (not built) were measured beside the built one: none changes a reported
    violation that is above the floor by more than that factor either.
- **The one model where the loop shows in a record** (found by the whole suite in the scratch
  copy: an older demonstration turned red): x in [0, 1], y in [1, 2], the row
  1e12·x − 1e12·y ≥ 1e-3, the large-term row of STB-04.4's notes with bounds that are not
  fixed. One unit in the last place of x is 2.2e-4 in the row. Without the pass:
  x = 1 + 4 ulp, `violation` (8.9e-16, 1.5e-4). With it: x = 1 + 5 ulp, (1.1e-15, 0), and the
  rounding floor warning is gone. The row's violation moved into the column's, 1.5e-4 into
  one more unit in the last place. `aLargeTermRowIsMetAfterThePass`; the demonstration
  `demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound` of `RoundingFloorWarningTests`
  now says so (two expectations and its comment changed: the only change outside the row's
  test file). The model is infeasible in exact arithmetic, as before.
- **The finding, a failing test** (`ResidualRefinementFindingTests`, kept bare):
  `aRunThatKeepsItsBasisReportsNoLargerViolationThanTheUnrefinedRun`, Hilbert orders 6 to 14.
  Order 13, free columns, dual method: 6.4904e-13 without the pass, 6.4926e-13 with it, floor
  1.8e-15. The run keeps its basis, so the loop is the only difference. It is the effect of
  the third bullet above, in the direction the row's sentence forbids. Neither loop that
  keeps only measured points avoids it (measured: 6.4915e-13): the engine's residual did
  fall by 4. Only a test of the basic values' bounds would, and the row has none.
- **For STB-04.8**: `runCrossover` ends in `engine.run` (`InteriorPoint.swift`, the notes of
  the review of STB-04.6, finding 8), which calls `refine`, which now ends in the loop. The
  crossover vertex is refined by this step already; check that before adding a call.
- **For STB-08.3** (`acceptedPointsAreAtTheFloor`): on the family the loop does not lower a
  violation that is above the floor; the one model where it lowers a row's violation has a
  row whose terms are 1e12. What the four instances of §4.3 show is to be measured, not
  assumed.
- **Tests** (`ResidualRefinementTests`, 10, appended to `RefinementTests.swift`, with private
  helpers `withVertex`, `onHilbertRuns`, `unrefined`, `refined`, `abandoned`, `largestFloor`):
  the row's `theResidualIsRefinedToTheFloor` (read to the floor);
  `demonstration_underTheFloorTheRefinedViolationIsSometimesAboveTheUnrefinedOne`;
  `demonstration_whereTheViolationStaysAboveTheFloorTheResidualIsUnderIt`;
  `theCorrectionIsRepeatedWhileTheResidualFallsByFour` (25 runs with two calls, 15 with three;
  all 40 disturbed ones with three); `aDisturbedVertexIsRefinedByTheLoop`;
  `onTheFamilyTheLastCorrectionLeavesNoMoreThanTheLastResidualReturned` (drafted as a
  finding; it passes on 80 runs, and on orders 6 to 14 too, so it is a confirmation);
  `aRunThatKeepsItsBasisEndsOnTheRefinedVertex` (12 runs, the loop moved all 12);
  `aPassThatGivesUpEndsOnTheRefinedVertex` (40 runs, moved in all 40);
  `aLargeTermRowIsMetAfterThePass` (both methods); `whereACallCorrectsNothingTheLoopChangesNothing`.
- **Shown by no test:** the call at the exit "rounding at the level of the tolerances" (no
  run of these tests leaves there: removing that call passes every test); that no call is
  made without a factorization or after a residual that is not finite (a call there
  corrects nothing, so the iterates cannot tell); the constant's value except through the
  bit-for-bit comparisons (a fourth call would show only where the third returned a quarter
  of the second); cost; a factorization with updates at an exit. Never red, because they
  pass against the stub: the row's test, the two demonstrations,
  `whereACallCorrectsNothingTheLoopChangesNothing`, and of the two tests of `refine`'s calls
  the bit-for-bit lines (their red line is "the loop moved them"). No mutation was run.
- **Cost, not measured**: on every run without a cutoff or an iteration limit, two or three
  passes over the nonzeros in compensated sums (a call into `ZTronLPNumerics` per nonzero),
  as many solves, and an array of m sums per call.
- Runs (`handoff/redgreen-stb04/`): `stb04.7-red.txt` (133 expectations: 125 in 6 of the 10
  tests, 8 in the demonstration brought up to date; the finding passes there, the two runs
  being the same without the loop), `stb04.7-green.txt` (10 of 10, the demonstration, the
  finding red), `stb04.7-simplex-target.txt` (243 tests, failing only in
  `RoundingFloorWarningFindingTests` (3), `LargeTermRowFindingTests` (8),
  `CheckedDualBoundFindingTests` (13), `ResidualRefinementFindingTests` (1);
  `ReadmeHilbertTableTests` passes), `stb04.7-full-suite-scratch-copy.txt` (every target, in
  the scratch copy, on the step's sources and the tests as they were before the last test
  and the demonstration's update: beside the known finding suites only the README test,
  whose file the copy did not have, and that demonstration). The build with warnings as
  errors, in the scratch copy on the step's files: {BUILD}. `Scripts/lint.sh` names none of
  the step's three files. The step's diff is `SimplexEngine+Driver.swift`,
  `RefinementTests.swift` and `RoundingFloorWarningTests.swift`; the Lean file was written
  before `start`.
- No other session was working in the checkout (`list_sessions`, before `start`).
- **Open, for the owner** (none started): which loop stays, the row's or the one that keeps
  only measured points (both proved; a switch as for STB-04.2 would hold both); whether an
  answer may trade a row's violation for a column's, as the large-term row now does; the
  finding above (a test of the basic values' bounds before a correction is kept); the row's
  second half, which no loop makes true as written.
"""

NOTE = (
    "Asked for by the owner by id (2026-12-09 local, 'From Specification-v0.2, implement STB-04.7. Run reviews "
    "without asking I'm afk'; the same message was first sent to the session of STB-04.6 and interrupted there). "
    "Built by this session, Fable 5.2. No other session was working in the checkout (list_sessions). The owner had "
    "not decided finding 2 of the review of STB-04.6 (whether a correction that does not help is undone): the row "
    "was built as written, the other loop is proved in Lean and not built. Before start, nothing in the checkout "
    "changed except the Lean file: one Opus 5.5 high agent wrote verification/lean/ResidualRefinementLoop.lean "
    "(91k tokens, 4 minutes; 26 theorems; two statements of the brief refuted as worded and proved in their true "
    "form), compiled again by the session, clean. Measurements in a copy of the package in the scratchpad (82 s "
    "cold build): on the Hilbert family the row's second half ('never above the value under skipRefinement') is "
    "false without any loop in 8 of 40 runs, at rounding level under the floor, so it is read to the floor and "
    "the row's test then passes before the step: it does not see the loop. Where the reported violation is above "
    "the floor (7 runs) it is a basic value outside a bound inside the tolerance, not a residual. Tests first, "
    "rehearsed red and green in the copy: ResidualRefinementTests (10) and ResidualRefinementFindingTests (1, "
    "failing on purpose: order 13, free columns, dual: 6.4926e-13 with the pass against 6.4904e-13 without). The "
    "whole suite in the copy turned one older demonstration red (the large-term row with bounds [0,1] and [1,2]: "
    "the loop moves x from 4 to 5 ulps above its bound and the row's violation from 1.5e-4 to 0); its two "
    "expectations and comment were brought up to date, and aLargeTermRowIsMetAfterThePass added: the one model "
    "where the loop shows in a record. In the checkout: red against a stub 133 expectations (stb04.7-red.txt), "
    "green (stb04.7-green.txt), ZTronLPSimplexTests 243 tests failing only in the three known finding suites and "
    "the new finding, ReadmeHilbertTableTests passes. 72 s. Closed with --no-build; the build with warnings as "
    "errors was run in the scratch copy afterwards: " + BUILD + ". No mutation. The step's diff has a second "
    "test file (RoundingFloorWarningTests.swift), beside the row's."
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
if mode != "write":
    sys.exit("check: anchors found once, no separator in a cell, nothing written")
if len(sys.argv) < 3:
    sys.exit("write needs the result of the build with warnings as errors")
head, tail = WHAT_OLD.split(" | ", 1)
spec = spec.replace(WHAT_OLD, head + WHAT_BUILT + " | " + tail)
cell, rest = TEST_OLD.split(" | ", 1)
spec = spec.replace(TEST_OLD, cell + TEST_BUILT + " | " + rest)
SPEC.write_text(spec)
NOTES.write_text(notes.rstrip("\n") + "\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.7", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.7, NOTES.md and the journal amended")
