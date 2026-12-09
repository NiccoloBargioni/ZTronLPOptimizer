"""STB-04.2, at its close: the row's "Built" text, and item 15 of §13.17 (the point of an
"infeasible" answer). Run once from the repository root: python3 -I <this file>."""
import pathlib

p = pathlib.Path("SPECIFICATION-v0.2.md")
s = p.read_text()


def once(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:70])
    s = s.replace(old, new)


once(
    "which carries a point). From the review of STB-04.1, finding 2. | `simplexAnswersCarryTheirViolation`",
    "which carries a point). From the review of STB-04.1, finding 2. Built: `Simplex.absoluteViolation(of:on:)` "
    "makes the value from `maxViolation`; `postsolved` measures the point last, after the block that can replace "
    "it, and the two records of `case .solved` carry it. One departure, settled by the row's own test: the simplex "
    "returns a point with an answer of `.infeasible` too (where its run ended), so \"whenever a point is returned\" "
    "and \"an infeasible LP has `nil`\" disagree there; built as the test says, an answer of `.infeasible` has a "
    "point and no violation (open, §13.17 item 15). `SimplexEngine.analysis(from:seconds:)`, which builds a record "
    "on the problem the engine holds, is not named by the row and carries none. "
    "| `simplexAnswersCarryTheirViolation`",
)
once(
    "and when it is unbounded along a column that is in no row. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
    "and when it is unbounded along a column that is in no row. Built: `SimplexViolationTests` "
    "(`Tests/ZTronLPSimplexTests/SimplexViolationTests.swift`, new), 4 tests, each with the primal and the dual "
    "method: the two of the row (the value is also compared with `maxViolation` of the returned point; the three "
    "models of the second are checked to be `.solved` by presolve), `aPointThatIsNotAnOptimumCarriesItsViolationToo` "
    "(an unbounded answer of `postsolved`, a stop at an iteration limit) and "
    "`demonstration_anInfeasibleAnswerReturnsAPointAndNoViolation`. Red before the step: 10 expectations in the 3 "
    "tests written first (`handoff/redgreen-stb04/stb04.2-red.txt`; a `#require` ends a test at its first failure, "
    "so the infeasible part first ran on the step, where it failed until the exception was built); on the step 4 "
    "of 4. `ZTronLPSimplexTests` 200 tests, failing only in `CheckedDualBoundFindingTests` (13 issues, all on "
    "`dualBound` and `bound`); `ZTronLPInteriorPointTests` 77 tests pass. Closed with `--no-build`: the build with "
    "warnings as errors was not run. | Fable 5.2 · xhigh | Opus 5.5 · high, this step |",
)

lines = s.split("\n")
start = next(i for i, l in enumerate(lines) if l.startswith("14. **What a search reports when its bound does not confirm"))
end = next(i for i in range(start + 1, len(lines)) if lines[i].startswith("#") or lines[i].startswith("---"))
while lines[end - 1].strip() == "":
    end -= 1
item = """
15. **Whether the point of an "infeasible" answer carries its violation** (§4.3; STB-04.2,
    built). The simplex returns a point with an answer of `.infeasible`: the one its run ended
    on (`SimplexOutcome.hasPrimalPoint` is true except after a numerical failure). Row STB-04.2
    says both "set `violation` … whenever a point is returned" and "an infeasible LP has
    `nil`". Built as the row's test says: such an answer has `primal` and no `violation`
    (`demonstration_anInfeasibleAnswerReturnsAPointAndNoViolation`, `SimplexViolationTests`).
    The other choice: measure it like every other returned point (the iterate of a stopped
    run, which may exceed its bounds as much, has its violation:
    `aPointThatIsNotAnOptimumCarriesItsViolationToo`); the row's test and the protocol's
    sentence "`nil` without a primal solution" would then change. Not decided.""".split("\n")
print("inserting after:", repr(lines[end - 1][:90]))
print("before:", repr(lines[end + 1][:90]) if end + 1 < len(lines) else None)
lines[end:end] = item
p.write_text("\n".join(lines))
