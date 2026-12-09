"""Row STB-04.8 of SPECIFICATION-v0.2.md, NOTES.md and the journal: what was built (2026-12-09).
Exact replacements and appended text; nothing is written unless each anchor is found once and
the notes do not hold the section yet.

usage: python3 -I amend_stb04_8_built.py check | write "<what the build with warnings as errors said>"
"""
import datetime, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[4]
SPEC = ROOT / "SPECIFICATION-v0.2.md"
NOTES = ROOT / "verification/implementation/NOTES.md"
JOURNAL = ROOT / "verification/implementation/STEPS.jsonl"

mode = sys.argv[1] if len(sys.argv) > 1 else "check"
BUILD = sys.argv[2] if len(sys.argv) > 2 else "(not given)"

WHAT_OLD = "before `InteriorPoint+AnswerCheck` measures it. | `theCrossoverVertexIsRefined` (`ZTronLPInteriorPointTests`)"
WHAT_BUILT = (
    " Built: no source line. `InteriorPoint.runCrossover` ends in `SimplexEngine.run` with no cutoff and no "
    "iteration limit, the call that ends in `refine` and, since STB-04.7, in `refineResidual`: the path does not "
    "leave the pass out, so no call was added. Measured before the step, in a scratch copy of the package, by a "
    "probe whose numbers are now the step's tests: on the Hilbert family (orders 6 to 10, four forms, 20 models) "
    "the interior point stalls on all 20 and the simplex finishes from its last iterate, so the answer of "
    "`InteriorPoint()` is the crossover's vertex; the vertex of `runCrossover` is bit for bit the one of an engine "
    "run by the same steps with the pass, and is not the one under `faults.skipRefinement` in 20 of 20. \"Before "
    "`InteriorPoint+AnswerCheck` measures it\" is read as \"before the answer is measured\": that file checks the "
    "answer of `crossover: .none`, which has no vertex and gets no correction; the vertex is measured by "
    "`Simplex.postsolved` (its `violation`). No fault hook leaves out the residual loop alone, so the tests see "
    "the pass (its pivots and the loop together), not the loop by itself."
)
TEST_OLD = "`InteriorIllConditionedTests` passes. | Fable 5.2 · xhigh | Fable 5.2 · xhigh, the whole group |"
TEST_BUILT = (
    " Built: `CrossoverRefinementTests` (`Tests/ZTronLPInteriorPointTests/CrossoverRefinementTests.swift`, new), "
    "4 tests written first. **The row's test passes before the step and against the stub** (a crossover whose "
    "engine skips the pass: the largest row violation of the family is then 1.4e-8, under 1e-6): it does not see "
    "the pass. Red against the stub, 28 expectations (`handoff/redgreen-stb04/stb04.8-red.txt`): "
    "`theCrossoverEndsInTheEnginesRefinementPass` (20: the vertex of `runCrossover` against the two engines, and "
    "the public solve's answer against it), "
    "`demonstration_withoutThePassTheCrossoverVertexMissesRowsTheAnswerMeets` (4: the equality forms of orders 7 "
    "to 10 miss a row by 9.0e-10 to 1.4e-8 without the pass and by at most 3.0e-13 with it), "
    "`demonstration_onSomeModelsTheAnswerStaysAboveTheFloorAndFarUnderTheThreshold` (4; with the pass, order 10 "
    "in the two equality forms stays at 3.0e-13 above a largest floor of 1.8e-15: a basic logical outside its "
    "bound inside the tolerance, the simplex's own case). Green 4 of 4 (`stb04.8-green.txt`); "
    "`ZTronLPInteriorPointTests` 83 tests in 23 suites, 8 known issues, none failed, `InteriorIllConditionedTests` "
    "among them (`stb04.8-interior-target.txt`). 39 s in the journal."
)

SECTION = "## The crossover vertex (STB-04.8) — for STB-08.3, the owner"
NOTES_TEXT = SECTION + """

- **Built** (39 s in the journal, tests first; asked for by the owner on 2026-12-09 with the
  steps up to STB-08.4: "Close STB 04.8 up to 08.4. Every math claim gets LEAN validated, every
  finding gets a red or green test, and every finding gets a 1 fix cycle on Opus 5.5 xhigh. I'm
  AFK so don't ask permissions."): **no source line.** `InteriorPoint.runCrossover` ends in
  `SimplexEngine.run` with no cutoff and no iteration limit; that call ends in `refine`, which
  ends in `refineResidual` (STB-04.7). The row's "call the engine's pass if the crossover path
  leaves it out" found nothing left out.
- **No new mathematics**: the correction and its loop are those of `ResidualCorrection.lean`
  and `ResidualRefinementLoop.lean`; the step adds no claim to them.
- **Measured** (a probe test in a scratch copy, removed; its numbers are the tests'): on the
  Hilbert family, orders 6 to 10 in the four forms, the interior point stalls on 20 of 20 and
  the simplex finishes, so the answer is the crossover's vertex. Row violations with the
  pass: 0 to 4.4e-16 on 18 models, 3.0e-13 on order 10 in the two equality forms (largest
  floor 1.8e-15). Under `faults.skipRefinement`: up to 1.4e-8 (order 7, equality), 9.0e-10,
  3.0e-9 and 6.1e-9 on the equality forms of orders 8 to 10. The pass moved the vertex in 20
  of 20.
- **Tests** (`CrossoverRefinementTests`, new file, 4): the row's
  `theCrossoverVertexIsRefined` (green before the step and against the stub: a guard);
  `theCrossoverEndsInTheEnginesRefinementPass` (the vertex of `runCrossover` equals, bit for
  bit, the one of an engine run by the same steps with the pass, differs from the one without
  it, and is the public solve's answer); the two demonstrations with the numbers above. The
  stub of the red run is one line in `runCrossover` that sets `faults.skipRefinement` on the
  crossover's engine (`handoff/redgreen-stb04/stb04.8-edit.py`); after the red run the file is
  byte for byte what it was (same sha256).
- **Shown by no test:** the residual loop alone on this path. No fault hook leaves the loop
  out while keeping the pass's pivots, so the comparison is "with the pass" against "without
  the pass". The answer of `crossover: .none` gets no correction (there is no vertex and no
  factorization); the root of branch and bound with the interior point is refined on two
  engines (the review of STB-04.7); neither is tested here.
- Runs (`handoff/redgreen-stb04/`): `stb04.8-red.txt` (28 expectations in 3 tests; the row's
  test passes), `stb04.8-green.txt` (4 of 4), `stb04.8-interior-target.txt` (83 tests, 8
  known issues, none failed), `stb04.8-lint.txt` (`Scripts/lint.sh` exits 1 on the class
  `Heard` of `UnscaledResolveTests.swift`, rules C3 and C6, as since STB-02.4; it names no
  file of the group), the build with warnings as errors in a scratch copy on the step's tree
  (`stb04.8-warnings-as-errors-scratch-copy.txt`).
- Another session ("STB-04.7 run reviews without AFK prompt") was working in the checkout
  until 01:16Z (the failing tests and the sentences of the review of STB-04.7); the step was
  started after its last journal line. The step's diff holds only the new test file.
- **Next:** the group's closing review (Fable 5.2 · xhigh, a fresh agent, on a frozen copy of
  `refs/steps/STB-04.8`), then one fix cycle for its findings (Opus 5.5 · xhigh), at the
  owner's word above.
"""

NOTE = (
    "Asked for by the owner (2026-12-09, 'Close STB 04.8 up to 08.4. Every math claim gets LEAN validated, every "
    "finding gets a red or green test, and every finding gets a 1 fix cycle on Opus 5.5 xhigh. I'm AFK so don't "
    "ask permissions.'). Built by this session, Fable 5.2. The session 'STB-04.7 run reviews without AFK prompt' "
    "was working in the checkout until its journal line of 01:16:27Z; this step started after it. No source "
    "line: runCrossover ends in SimplexEngine.run without a cutoff or an iteration limit, which ends in refine "
    "and refineResidual. No new mathematics (ResidualCorrection.lean, ResidualRefinementLoop.lean). Before "
    "start, in a scratch copy: a probe on the Hilbert family (20 models: the interior point stalls on all, the "
    "simplex finishes; the vertex of runCrossover is bit for bit an engine's with the pass and not the one "
    "without it; violations 0 to 4.4e-16, 3.0e-13 on order 10 with equality rows; without the pass up to "
    "1.4e-8), then the tests rehearsed red against a one-line stub (the crossover's engine skips the pass) and "
    "green. In the checkout: red 28 expectations in 3 of the 4 tests (the row's test passes against the stub: "
    "it does not see the pass), green 4 of 4, ZTronLPInteriorPointTests 83 tests with 8 known issues and none "
    "failed, InteriorPoint.swift byte for byte what it was. 39 s. Closed with --no-build; the build with "
    "warnings as errors was run in the scratch copy on the step's tree: " + BUILD + ". Scripts/lint.sh exits 1 "
    "on UnscaledResolveTests.swift (Heard, C3 and C6), as before the group; it names no file of the group. No "
    "mutation. The group's closing review (Fable 5.2 xhigh) was started on a frozen copy of refs/steps/STB-04.8."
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
NOTES.write_text(notes.rstrip("\n") + "\n\n" + NOTES_TEXT)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
with JOURNAL.open("a") as journal:
    journal.write(json.dumps({"step": "STB-04.8", "event": "note", "time": stamp, "text": NOTE},
                             ensure_ascii=False) + "\n")
print("row STB-04.8, NOTES.md and the journal amended")
