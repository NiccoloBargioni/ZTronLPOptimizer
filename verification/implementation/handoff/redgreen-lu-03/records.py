#!/usr/bin/env python3
"""records.py [--check]: the records of group LU-03 in the specification (rows 1 to 5,
§13.17 item 68). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-lu-03/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `theFourSparsestPositionsAreFound` on a 6 × 6 pattern with column counts 1 to 6",
 B + "`sparsestPositions(limit:floor:)`, one pass with an insertion buffer; the 4 is `sparseLUSearchPositions`. Tests: 2 (red, then green). The step took 8 min 29 s on the wall (§13.17 item 68 (f))."),
(" | `columnMaxIgnoresInactiveRowsAndDroppedEntries` on a 4 × 4 example",
 B + "`entry(row:position:)` and `columnMax(_:)` (kit `LU-03.2b`: item 68 (f)). Tests: 4 more."),
(" | `theSmallestMarkowitzCountWins` (4 × 4); `anEntryBelowATenthOfItsColumnIsNeverChosen`",
 B + "`choosePivot(pivotThreshold:singularityTolerance:)`, not mutating; the 0.1 is `sparseLUPivotThreshold`; the tolerance has no default (item 68 (e)). Tests: 4 more."),
(" | `tiesGoToTheLargerMagnitudeThenTheLowerRow`: two 6 × 6 patterns",
 B + "Larger magnitude, lower row, then lower position. Tests: 3 more (one green before the code)."),
(" | `noUsablePositionGivesNil`; `theChoiceDoesNotDependOnInsertionOrder`",
 B + "**The four sparsest USABLE positions** (item 68 (d)); an entry below the tolerance is no candidate. Tests: 5 more (48 in the suite; the Numerics target 144 with 1 issue before, 162 with the same 1 after). **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item68.md").read().rstrip("\n") + "\n"
if "\n68. **" in t: sys.exit("REFUSED: item 68 exists")
if "\n67. **" not in t: sys.exit("REFUSED: item 67 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
