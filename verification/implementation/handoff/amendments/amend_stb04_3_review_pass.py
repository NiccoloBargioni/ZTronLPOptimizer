"""STB-04.3, after its review, at the owner's word ("Yes, do both", 2026-12-08): the row's
sentence about `BranchAndBoundAnalysis.root` corrected (finding 2), its account of
`theInteriorPointsOwnRecordsCarryTheirViolation` corrected (finding 3), and the pass written
into the row. Run once from the repository root: python3 -I <this file>."""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()


def once(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:70])
    s = s.replace(old, new)


once(
    "the analysis of the root LP in `BranchAndBoundAnalysis.root`, built by "
    "`SimplexEngine.analysis(from:seconds:)`, has a point and no violation; ",
    "the analysis of the root LP in `BranchAndBoundAnalysis.root` is the node engine's: with the simplex engine it "
    "is built by `SimplexEngine.analysis(from:seconds:)` and has a point and no violation; with the interior point "
    "as node engine and a root that engine solves, it is the interior point's own analysis of the copy with "
    "tightened bounds and carries a violation measured on that copy (corrected after the review, finding 2: this "
    "sentence said \"a point and no violation\" of every root); ",
)
once(
    "`theInteriorPointsOwnRecordsCarryTheirViolation` (three models presolve solves, with and without crossover, and "
    "an unbounded model whose rows the iterations solve); ",
    "`theInteriorPointsOwnRecordsCarryTheirViolation` (three models presolve solves, and an unbounded model whose "
    "rows the iterations solve; at the step it ran the first three with and without crossover, which take the same "
    "lines: review finding 3); ",
)
once(
    "is 161 characters long. Recorded as 0 fixed: nothing repaired, put to the owner. ",
    "is 161 characters long. Recorded as 0 fixed: nothing repaired, put to the owner. At the owner's word (asked "
    "\"Should I correct the three sentences (2, 5, 6) and close the test gaps (1, 2, 3) with an Opus 5.5 · xhigh "
    "sub-agent?\": \"Yes, do both\"): the sentences corrected by the session, no line of code changed (the sentence "
    "above about `root` and the notes' one, the three rows of `README.md` that named eight fields, the comment's "
    "wrapping); the gaps closed by one Opus 5.5 · xhigh sub-agent, tests only: in `ViolationRecordTests` (6 tests "
    "now) `anAnswerWithoutAPointHasNoViolation` (branch and bound, CP-SAT and the interior point: infeasible models, "
    "a time limit of 0, an iteration limit), `demonstration_withTheInteriorPointEngineTheRootAnalysisCarriesAViolation` "
    "and `theInteriorSolutionKeptAfterAStoppedCrossoverCarriesItsViolation` (a cancellation raised at the event of "
    "the iteration that converges, no clock; its point measures a non-zero value), and the loop over crossover "
    "settings dropped; in `StoppedCrossoverTests` `aCrossoverStoppedAtAFeasibleVertexIsAnsweredWithoutAPointOrViolation` "
    "(a cancellation at the first event of the simplex's phase 2, no clock) and, in the scan of time limits, \"no "
    "point, no violation\" for every answer. Four mutants, run in a copy of the package "
    "(`handoff/redgreen-stb04/stb04.3-review-mutants.tsv`): three pass the step's tests and are killed by the new "
    "ones; the fourth (`answer.violation = nil` removed) was killed by the step's unit test and is now killed end to "
    "end without a clock too. `ZTronLPOptimizerTests` 55 tests, `ZTronLPInteriorPointTests` 79, pass. Recorded as 4 "
    "fixed of 6. Open: 2 (whether a root analysis carries a violation, and measured on which problem, is the owner's "
    "decision; no test shows on which problem the interior engine's root is measured: both measures are (0, 0) on "
    "the test's model) and 4 (a root point of the wrong length: crash or refuse, the owner's decision). ",
)
p.write_text(s)
print("row STB-04.3 amended")
