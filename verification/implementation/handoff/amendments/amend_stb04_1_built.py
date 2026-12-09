"""Row STB-04.1: what was built, and its review (2026-12-08). Run from the repository root:
python3 -I verification/implementation/handoff/amendments/amend_stb04_1_built.py"""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()


def once(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:60])
    s = s.replace(old, new)


once(
    "`SolutionAnalysis.violation` defaults to `nil`; `AnalysisDecorator` forwards it. | "
    "`theRecordCarriesAViolation`: default `nil`; a value set on a record is read back through a "
    "decorator. Existing call sites compile unchanged. Filter: `ViolationTests`. |",
    "`SolutionAnalysis.violation` defaults to `nil`; `AnalysisDecorator` forwards it. Built: "
    "`Violation.reportThreshold` is a static constant, as the table of constants names it, not a "
    "field of each value; `violation` is a requirement of `SolutionAnalysis` with its default in "
    "an extension, so that a decorator's forwarding is reached through a generic parameter and an "
    "existential too; `AnySolutionAnalysis`, which the row does not name, forwards it as well "
    "(without that line an answer of `Automatic` or `Portfolio` reports `nil`). | "
    "`theRecordCarriesAViolation`: default `nil`; a value set on a record is read back through a "
    "decorator. Existing call sites compile unchanged. Filter: `ViolationTests`. Built: "
    "`ViolationTests` (`Tests/ZTronLPCoreTests/ViolationTests.swift`, new), 9 tests; against a "
    "compile stub that carries nothing 13 expectations fail in 5 of them "
    "(`handoff/redgreen-stb04/stb04.1-red.txt`), on the step 9 of 9 pass; the package rebuilt "
    "with no error and no warning in the log, under plain flags (the build with warnings as "
    "errors was not run: the step was closed with `--no-build`); `ZTronLPCoreTests` 509 tests, "
    "failing only in `DualBoundReviewFindingTests`, as before the step. Review (Opus 5.5 · high, "
    "2026-12-08): 9 findings, none in the code of the step, none fixed: "
    "`handoff/review-stb04-1/report.md`; findings 1, 2 and 4 are about rows STB-04.2 to 04.4 as "
    "they are written. |",
)
p.write_text(s)
