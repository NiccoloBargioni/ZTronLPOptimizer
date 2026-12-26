#!/usr/bin/env python3
"""records.py [--check]: the records of group CUT-23 in the specification (rows 1 to 6,
§13.17 item 63). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-cut-23/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `literalsAreOrderedByValue` (filter `CliqueCutTests`): values 0.5, 0.9, 0.04, 0.9 give",
 B + "`CutFamily.clique`, `Cuts.clique` (off), `enum CliqueCuts` with `orderedLiterals`: the fractional literals x_j and x̄_j by value, ties to the lower index. Three existing tests edited for the new family (§13.17 item 63 (f)). Tests: 5 (red, then green)."),
(" | `theGreedyCliqueIsAClique`: on 100 random tables every pair of the result is adjacent",
 B + "`greedyClique(from:in:)`: a clique grown from a seed literal by adjacency in the table, in the order of step 1. Tests: 2 more (red, then green)."),
(" | `complementedLiteralsMoveToTheRightHandSide`: {x, ȳ} gives `x − y ≤ 0`",
 B + "`cut(for:)`: the sum over the literals ≤ 1 with complemented literals moved to the right-hand side (`CliqueCuts.lean`); a literal is read only on an integer column with bounds 0 and 1 (item 63 (b)). Tests: 3 more (red, then green)."),
(" | `theOddCycleWithChordsIsCutOff`: on K5 given as ten rows `x_i + x_j ≤ 1`",
 B + "`cliqueCuts(at:lp:table:)`: violated cuts only, a clique contained in one seen is skipped, at most `maxCutsPerRound`; the cuts go through `Cut.clean` in the round (item 63 (a)). **The separator takes no gate and its cost grows with the square of the literals (item 63 (g), red).** Tests: 6 more (red, then green)."),
(" | `cliqueCutsCloseTheGapOnK5`: with only `clique` on, the reported root bound after the loop is 1",
 B + "The loop separates the family when it is on; the table is the presolve's under `.reduce` and otherwise built once per loop from the problem's rows (item 63 (c)); the runner accepts `clique`. A search without the family is unchanged to the bit (a fingerprint test). Tests: 4 more (red, then green)."),
(" | `cliqueCutsAreValidByEnumeration`: every cut holds to 1e-7 at every point of `IntegerEnumeration.feasiblePoint",
 B + "(Sonnet 5.5 · high) @STEP6ROW@ **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item63.md").read().rstrip("\n") + "\n"
if "\n63. **" in t: sys.exit("REFUSED: item 63 exists")
if "\n62. **" not in t: sys.exit("REFUSED: item 62 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
step6row = open(D + "step6row.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow).replace("@STEP6ROW@", step6row) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
