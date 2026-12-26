#!/usr/bin/env python3
"""records.py [--check]: the records of group LU-02 in the specification (rows 1 to 6,
§13.17 item 67). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-lu-02/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `aFreshWorkspaceHasEverythingActive`: every flag true and no pivot",
 B + "`Pivot`, `Eta`, `pivots`, `rowActive`, `positionActive`, `lEtas`, `uRows`. Tests: 2 (red, then green)."),
(" | `theQueuesHoldExactlyTheSingletons` on a hand-built 4 × 4 lower-triangular pattern",
 B + "The two queues and `seedSingletonQueues()`. Tests: 2 more."),
(" | `anUpperTriangularMatrixPivotsByPositions`: 4 × 4 upper triangular, 4 pivots",
 B + "`pivotPositionSingleton(_:floor:) -> Bool`; **a singleton whose entry is 0, NaN or below the floor is not a pivot (§13.17 item 67 (d))**; `uRows[t]` holds the pivot's own entry. Tests: 3 more."),
(" | `aLowerTriangularMatrixPivotsByRows`: 4 × 4 lower triangular, 4 pivots",
 B + "`pivotRowSingleton(_:floor:) -> Bool`; rows lose their entries at once (item 67 (a), (d)); no threshold on a row singleton. Tests: 4 more."),
(" | `aPermutedTriangularMatrixIsAllSingletons`: order 200, 200 pivots",
 B + "`runSingletons(singularityTolerance:)` with the new constant `sparseLUSingularityTolerance` = 1e-11; the queues are first in, first out, positions before rows (item 67 (b)); it does not seed (item 67 (c)). Tests: 6 more (29 in the suite; the Numerics target 117 passing before, 133 after)."),
(" | `aDenseBlockStopsTheSingletonPhase`: `runSingletons()` returns m − 3",
 B + "36 matrices (three kinds of border, m in 4, 5, 12, 60, three permutations each): green on the first run, no repair. **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item67.md").read().rstrip("\n") + "\n"
if "\n67. **" in t: sys.exit("REFUSED: item 67 exists")
if "\n66. **" not in t: sys.exit("REFUSED: item 66 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
