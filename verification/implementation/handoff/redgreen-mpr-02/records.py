#!/usr/bin/env python3
"""records.py [--check]: the records of group MPR-02 in the specification (rows 1 to 8,
§13.17 item 59, Appendix A). Each edit refuses unless its anchor is there exactly once, and
the whole refuses while item59.md still holds the placeholder of the group review."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `thePresolveModeDefaultsToBoundsOnly` passes; every existing call site compiles unchanged.",
 B + "`enum MILPPresolve`, `presolve:` after `cuts:` in both initializers. A test of four models pins the default search to the bit (point, nodes, iterations), with numbers taken before the group. Tests: 2 (red with 4 issues, then green). Review (Opus 5.5 · high, this step): 1 finding (two comments still say the engine gets the original column space), open."),
(" | `reduceAndBoundsOnlyAgree`: on 50 small MILPs both modes give the same status and objectiv",
 B + "`rootPresolve`; the reducing run uses the engine's tolerances and `Rules.milp` less what the caller removed from `presolveRules` (§13.17 item 59 (f)). On the 50 models something is removed on all 50 and the presolve solves 16. Tests: 2 more (red with 152 issues, then green). Review: 4 findings (three doc comments; a dormant rule bit), open."),
(" | `everyIncumbentIsAdmittedOnTheOriginal`: on the 50 MILPs every point of `incumbentHistory`",
 B + "Admission in `TreeSearch.offer`; a dropped candidate is counted, one warning, its node hands its bound up; a search left without a point after a drop answers `.numericalFailure` (§13.17 item 59 (a)). Three tests red with 10 issues (before the step the point 0.05 outside a row came back as `.optimal`), then green; the row's test was green before the code (nothing is dropped on the 50), a confirmation. The model of item 57 (b) ends in `.numericalFailure` under `.reduce` where `.boundsOnly` finds 0.55: one test red on purpose (`ReducedSearchFindingTests`). Review: 2 findings (wording), open; its mutants of the two admission tolerances pass the group's tests and are killed by its own."),
(" | `eventsCarryTheOriginalObjective`: on a model with a fixed column of cost 5 at value 2, ev",
 B + "Reported objectives are computed on the problem as given at the expanded point; the reported bound is lowered to the objective where rounding left it above (item 59 (e)). The row's test was green from step 2 (the reduced constant carries the removed columns); the step's own test, exact bits, red with 5 issues (4.4 against 4.3999999999999995), then green. Review: 5 findings, **one high** (a free column singleton of cost 1e14: `.reduce` answers \"optimal\" 0.30 for 0.29; item 59 (i)), open."),
(" | `theRootAnalysisDescribesThePresolvedRelaxation`: `root.primal` has `problem.n` values, `r",
 B + "`enum ReducedRoot`; `finalBasis` through `expandBasis` is a start for an engine, not an optimal basis; the rays are `nil` (item 59 (c)). Tests red with 758 issues, then green. Review: 2 findings (a `SolveRecord` engine's root stays in the reduced shape; a stale sentence), open."),
(" | `presolveOutcomesBecomeStatuses` on three hand-built models, one per outcome.",
 B + "With one thing the row does not name: the unbounded column's ray is checked on the problem as given before it is believed, and where the check fails the search runs with the `.boundsOnly` presolve and a warning (item 59 (b)). Red with 9 issues (the step before answered `.optimal` 1.0 for an unbounded model), then green. Review: 1 finding (the row's \"`.solved` answers `.optimal`\" and two doc comments do not say that the record of an unbounded column comes first; the code does read it first), open."),
(" | `reducedSearchIsDeterministic`: twenty runs with `deterministic: true` and `presolve: .red",
 B + "Six models, twenty runs each, identical; green at once (a test-only row, not seen red; the largest tree has 15 nodes)."),
(" | `miplib3OptimaHoldOnTheReducedProblem`: the ten MIPLIB 3 instances reach their published o",
 B + "Release: 20 of 20 runs (ten instances, both engines) optimal at the published optimum, no candidate dropped; debug 12 of 12. Beside `.boundsOnly`, one run each: §13.17 item 59 (h) (egout faster, the rest as before or a few nodes more). **Group review (Fable 5.2 · xhigh): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
C = "| `ZTronLPBranchAndBound` | `struct Cuts` (with `mir`, `clique` beside `gomory`, `knapsackCover`)"
if t.count(C) != 1: sys.exit("REFUSED: BB row anchor")
item = open("verification/implementation/handoff/redgreen-mpr-02/item59.md").read().rstrip("\n") + "\n"
grouprow = open("verification/implementation/handoff/redgreen-mpr-02/grouprow.txt").read().strip() if "--check" not in sys.argv or True else ""
if "@GROUP@" in item: sys.exit("REFUSED: item59.md still holds @GROUP@")
if "\n59. **" in t: sys.exit("REFUSED: item 59 exists")
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
t = t.replace(C, "| `ZTronLPBranchAndBound` | `enum MILPPresolve { boundsOnly, reduce }`, `BranchAndBound.presolve` and the `presolve:` parameter of both initializers (MPR-02); `struct Cuts` (with `mir`, `clique` beside `gomory`, `knapsackCover`)")
open(p, "w").write(t)
print("applied")
