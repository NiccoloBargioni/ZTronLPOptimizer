"""Rows STB-04.1 to STB-04.4 after the review of STB-04.1 (2026-12-08, owner: "Yes, do both"):
findings 2, 1 and 4 written into rows STB-04.2, 04.3 and 04.4; row STB-04.1 says what was
corrected. Run from the repository root:
python3 -I verification/implementation/handoff/amendments/amend_stb04_rows_review1.py"""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()


def once(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:70])
    s = s.replace(old, new)


# STB-04.2, finding 2: two answers with a point never reach `postsolved`.
once(
    "set `violation` from `original.maxViolation(at: x)` whenever a point is returned. | "
    "`simplexAnswersCarryTheirViolation` (`ZTronLPSimplexTests`): on 10 constructed LPs `violation` "
    "is not `nil` and `rows ≤ 1e-7`; an infeasible LP has `nil`. |",
    "set `violation` from `original.maxViolation(at: x)` whenever a point is returned; the same at "
    "the two records `solve` builds without `postsolved` when presolve solves the model completely "
    "(`case .solved`: the optimum, and the unbounded answer, which carries a point). From the "
    "review of STB-04.1, finding 2. | "
    "`simplexAnswersCarryTheirViolation` (`ZTronLPSimplexTests`): on 10 constructed LPs `violation` "
    "is not `nil` and `rows ≤ 1e-7`; an infeasible LP has `nil`. "
    "`aModelPresolveSolvesCarriesItsViolation`: an LP that presolve solves completely has a non-nil "
    "`violation`, at its optimum and when it is unbounded along a column that is in no row. |",
)

# STB-04.3, finding 1: a stopped crossover loses its point and must lose the violation with it.
once(
    "The same in `InteriorPoint`, `BranchAndBound` (the incumbent on the original problem) and "
    "`CPSAT`. | `everyEngineReportsItsViolation` (`Tests/ZTronLPOptimizerTests/ViolationRecordTests.swift`, "
    "new): the four strategies' answers on a small feasible model all have a non-nil `violation`. |",
    "The same in `InteriorPoint`, `BranchAndBound` (the incumbent on the original problem) and "
    "`CPSAT`. `InteriorPoint.answer(forCrossover:)` removes the violation with the point: the "
    "record it copies is the simplex's, which carries one since STB-04.2, and its answer of "
    "`.noSolution` has no point. From the review of STB-04.1, finding 1. | "
    "`everyEngineReportsItsViolation` (`Tests/ZTronLPOptimizerTests/ViolationRecordTests.swift`, "
    "new): the four strategies' answers on a small feasible model all have a non-nil `violation`. "
    "`aStoppedCrossoverHasNoViolation` (`StoppedCrossoverRecordTests`), written first and red "
    "before the step: handed a `.feasible` record with a violation, `answer(forCrossover:)` "
    "returns `.noSolution` with `violation == nil`; a record of any other status keeps its "
    "violation. |",
)

# STB-04.4, finding 4: the warning reads the constant.
once(
    "a point inside the relative rule whose absolute row violation exceeds 1e-6 adds one warning: "
    "the row's name, the violation, the row's floor. |",
    "a point inside the relative rule whose absolute row violation exceeds "
    "`Violation.reportThreshold` (1e-6; the constant is read, no literal: from the review of "
    "STB-04.1, finding 4) adds one warning: the row's name, the violation, the row's floor. |",
)

# STB-04.1: what became of its review.
once(
    "Review (Opus 5.5 · high, 2026-12-08): 9 findings, none in the code of the step, none fixed: "
    "`handoff/review-stb04-1/report.md`; findings 1, 2 and 4 are about rows STB-04.2 to 04.4 as "
    "they are written. |",
    "Review (Opus 5.5 · high, 2026-12-08): 9 findings, none in the code of the step "
    "(`handoff/review-stb04-1/report.md`). At the owner's word (\"Yes, do both\"): the comments of "
    "findings 3 to 7 corrected, no line of code changed, with two demonstration tests of what the "
    "corrected sentences say about `maxViolation` (`ViolationTests` now 11 tests); rows STB-04.2, "
    "04.3 and 04.4 amended for findings 2, 1 and 4, which stay open until those steps are built. "
    "Open as well: 8 (four of the tests were never seen red) and 9 (the build with warnings as "
    "errors). |",
)
p.write_text(s)
