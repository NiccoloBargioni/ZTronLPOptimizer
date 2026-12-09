"""STB-04.3, at its close: the row's "Built" text, and the review of STB-04.2 in that step's row.
Run once from the repository root: python3 -I <this file>."""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()


def once(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:70])
    s = s.replace(old, new)


# Row STB-04.3: what was built.
once(
    "has no point. From the review of STB-04.1, finding 1. | `everyEngineReportsItsViolation`",
    "has no point. From the review of STB-04.1, finding 1. Built: `Violation.init(of:on:)` (`package`, in "
    "`Violation.swift`) makes the value from `maxViolation`. It is in the four records `InteriorPoint` builds with a "
    "point (a model presolve solves completely, at its optimum and when it is unbounded; \"unbounded\" for an "
    "improving column that is in no row, beside rows the iterations solve; the interior optimum), measured on the "
    "relaxed copy of the problem as given; in the record of `BranchAndBound` when it has an incumbent, measured on "
    "the problem handed to `solve` and not on the copy with tightened bounds that the search works on; and in the "
    "record of `CPSAT` when it returns a point. `answer(forCrossover:)` sets `violation` to `nil` with the point. "
    "Not named by the row and left as they are: the analysis of the root LP in `BranchAndBoundAnalysis.root`, built "
    "by `SimplexEngine.analysis(from:seconds:)`, has a point and no violation; `Simplex.absoluteViolation(of:on:)` "
    "does the same as the new initializer and is not replaced by it. "
    "| `everyEngineReportsItsViolation`",
)
once(
    "a record of any other status keeps its violation. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
    "a record of any other status keeps its violation. Built, all written first: `ViolationRecordTests`, 3 tests: "
    "the row's, on five answers (the four strategies and `InteriorPoint(crossover: .none)`, whose record is the "
    "interior point's own; the value is also compared with `maxViolation` of the returned point); "
    "`theInteriorPointsOwnRecordsCarryTheirViolation` (three models presolve solves, with and without crossover, and "
    "an unbounded model whose rows the iterations solve); "
    "`demonstration_theRootAnalysisOfBranchAndBoundHasAPointAndNoViolation` (green before and after: what the row "
    "leaves). `aStoppedCrossoverHasNoViolation` in `StoppedCrossoverRecordTests`. Red before the step: 23 "
    "expectations in 3 tests (`handoff/redgreen-stb04/stb04.3-red.txt`): 3 for the stopped crossover, 6 in the row's "
    "test (the interior point without crossover, branch and bound, CP-SAT; `InteriorPoint()` was green before, its "
    "record being the simplex's), 14 for the interior point's own records. On the step 6 of 6 "
    "(`stb04.3-green.txt`); `ZTronLPInteriorPointTests` 78 tests, `ZTronLPOptimizerTests` 52, `ZTronLPCPSATTests` "
    "115, `ZTronLPBranchAndBoundTests` 232, all pass. Two gaps: every engine answer of these tests measures (0, 0) "
    "(printed once by a test that was not kept), so they tell a measured value from `nil` and not from a constant "
    "(0, 0): only the stopped crossover's test holds a non-zero value; and no test sees which of its two problems "
    "branch and bound measures on. Closed with `--no-build`: the build with warnings as errors was not run. "
    "| Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
)

# Row STB-04.2: its review.
once(
    "closed again with `--no-build`. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
    "closed again with `--no-build`. Review (Opus 5.5 · high, 2026-12-08): 9 findings, none in the logic of the "
    "step (`handoff/review-stb04-2/report.md`): one inherited from the known finding on a scaled input without "
    "presolve, four test gaps, two sentences, one about the red runs, one design question (which problem is \"as "
    "given\" under an incremental warm start). Recorded as 0 fixed: nothing repaired, put to the owner. "
    "| Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
)

p.write_text(s)
print("rows STB-04.2 and STB-04.3 amended")
