#!/usr/bin/env python3
"""records.py [--check]: the records of group LU-01 in the specification (rows 1 to 5,
§13.17 item 65). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-lu-01/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `aFreshWorkspaceIsEmpty`: `Workspace(m: 4)` has 4 empty rows and 4 empty position lists.",
 B + "`struct SparseLU: Sendable` (`let m`), `SparseLU.Workspace` with `Entry`, `rows`, `positionRows`, `init(m:)` (nested: §13.17 item 65 (b)). Tests: 1 (red, then green)."),
(" | `structuralColumnsFillTheWorkspace`: for an all-structural basis of `matrixLP`",
 B + "`init(basic:lp:)` for structural columns; **a stored zero is not an entry (item 65 (a): the review's finding is this row's wording, kept red)**; a column named twice is copied twice. Tests: 3 more (red, then green)."),
(" | `logicalColumnsAreMinusUnit`: the all-logical basis gives m rows of one entry −1",
 B + "The −1 entry of a logical column; the 36 bases of `BasisFactorizationTests`' family. Tests: 2 more (red, then green)."),
(" | `countsMatchTheBasisMatrix`: on the `mixedBasis` cases the counts equal the nonzeros",
 B + "`rowCount`, `colCount`, `largest` (item 65 (d)). Tests: 4 more (3 red first; 1 green before the code)."),
(" | `anEmptyBasisBuildsAnEmptyWorkspace` (m = 0: no rows, `largest == 0`) and `denseMatrixEqualsBasisMatrix`",
 B + "`denseMatrix()` (item 65 (e)); m = 0 needed no code of its own. The Numerics target: 104 tests passing before, 117 after. **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item65.md").read().rstrip("\n") + "\n"
if "\n65. **" in t: sys.exit("REFUSED: item 65 exists")
if "\n64. **" not in t: sys.exit("REFUSED: item 64 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
