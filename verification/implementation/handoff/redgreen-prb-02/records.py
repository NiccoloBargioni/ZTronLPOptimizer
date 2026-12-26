#!/usr/bin/env python3
"""records.py [--check]: the records of group PRB-02 in the specification (rows 1 to 6,
§13.17 item 61, Appendix A). Each edit refuses unless its anchor is there exactly once, and
the whole refuses while item61.md still holds a placeholder."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-prb-02/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `cliquesAreStoredSortedAndOnce` (filter `CliqueTableTests`): adding {z",
 B + "`CliqueTable` with `Origin`, sorted `cliques`, `origins`, `add`; `cliquesOf(_:)` is a function over a private array, not a stored public list (§13.17 item 61 (a)); a repeated literal is taken once (61 (b)). Tests: 4 (red with 21 issues, then green)."),
(" | `adjacencyFollowsTheCliques`: in {x, y, z} every pair is adjacent; x a",
 B + "A literal and its complement are adjacent, a literal and itself are not (`CliqueTable.lean` C3), else one merge walk over the two id lists. Tests: 3 more (red with 19 issues, then green)."),
(" | `packingRowsBecomeCliques`: `x + y + z ≤ 1` gives {x, y, z}; `x − y ≤ ",
 B + "Entries exactly +1 and −1, every column binary, each side by itself (an equality row can give two cliques); the count test is an exact comparison of doubles (61 (c)). Tests: 5 more (red with 27 issues, then green)."),
(" | `aTriangleOfEdgesBecomesOneClique`: edges (a, b), (b, c), (a, c) leave",
 B + "`CoreConstants.cliqueMergeLimit = 32`; what counts as \"tried\" and which contained cliques go are readings (61 (d), (f)); the triangle is one clique in all 6 orders; on 60 seeded graphs the adjacent pairs are the same before and after. Tests: 7 more (red, then green). **One finding of the author's own, kept red: quadratic time in the cliques that share their lowest literal (61 (i)).**"),
(" | `theTableUsesReducedColumnIndices`: when presolve removes column 0, th",
 B + "Built in `assemble(withCliqueTable: true)`, asked by `Presolve.run` alone; an edge is dropped when a column of it has left or is no longer binary in the reduced problem; an infeasible run carries the empty table (61 (g), (h)). A hash over 1600 runs pins everything but the new property. Tests: 5 more (red, then green)."),
(" | `theTableIsSoundByEnumeration`: for every pair the table calls adjacen",
 B + "(Sonnet 5.5 · high) @STEP6ROW@ **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
C = " `Presolve.Options.Rules.probing`, `struct Literal` (PRB-01);"
if t.count(C) != 1: sys.exit("REFUSED: core row anchor")
item = open(D + "item61.md").read().rstrip("\n") + "\n"
if "@" in item: sys.exit("REFUSED: item61.md still holds a placeholder")
if "\n61. **" in t: sys.exit("REFUSED: item 61 exists")
if "\n60. **" not in t: sys.exit("REFUSED: item 60 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
step6row = open(D + "step6row.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow).replace("@STEP6ROW@", step6row) + a)
t = t.replace(A, "\n" + item + A)
t = t.replace(C, C + " `struct CliqueTable`, `Presolve.cliqueTable` (PRB-02);")
open(p, "w").write(t)
print("applied")
