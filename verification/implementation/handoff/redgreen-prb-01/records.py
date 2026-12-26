#!/usr/bin/env python3
"""records.py [--check]: the records of group PRB-01 in the specification (rows 1 to 7,
§13.17 item 60, Appendix A). Each edit refuses unless its anchor is there exactly once, and
the whole refuses while item60.md still holds a placeholder."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `probingIsOffByDefault`; `theProbingOrderIsByColumnLength` (filter `ProbingTests",
 B + "`Rules.probing = 1 << 16`, `struct Literal` (in `PresolveRules+Probing.swift`), `probingOrder()` over the active entries of the working problem. A hash test pins every run without the bit, green before the code. Tests: 4 (red with 9 issues, then green)."),
(" | `aProbeLeavesThePropagatorAsItWas`: bounds and activities equal their saved copi",
 B + "`ProbeOutcome`, `Probing.probe`: the changed columns from the trail, each once, ascending. Tests: 4 more (red with 21 issues, then green)."),
(" | `aColumnInfeasibleAtOneIsFixedAtZero`: `x + y ≤ 1` with `x − y ≤ 0` fixes x at 0",
 B + "`ProbeConclusion`, `Probing.conclude` (`Probing.lean` H2, H3): one probe infeasible fixes the column whatever the other probe's end (a work limit too); only an integer column with bounds exactly 0 and 1 is concluded on (H7). Tests: 8 more (red with 26 issues, then green)."),
(" | `theHullOfTwoBranchesTightensAThirdColumn`: `z − 2x ≤ 3` with z in [0, 10] gives",
 B + "**The row's example is not the hull's** (§13.17 item 60 (b)): z ≤ 5 there comes from the base propagation the Note requires; the test says so and adds a model where the hull gives 4 against the base's 5. A hull side is written only where `accepted` takes it (`Probing.lean` H4 was refuted as worded: a looser side loses points). Tests: 6 more (red with 14 issues, then green)."),
(" | `implicationsBecomeEdges`: `x + y ≤ 1` gives (x, y); `x − y ≤ 0` gives (x, ȳ); `",
 B + "Edges (H5) to binary partners only, in the workspace's `probingEdges`, in the column indices of the problem as given. Tests: 5 more (red with 9 issues, then green)."),
(" | `aPlantedImpliedFixingIsFound`: the column of PRB-01.3 leaves the reduced proble",
 B + "`probeAll()` stands on the working problem after the pass loop (`assemble().reduced`), not on the problem as given (item 60 (a)); `CoreConstants.probingWorkFactor = 50`; exactly one more pass, and only when probing replaced a bound (item 60 (g)); the gate of P1's activity test was changed so that the bit alone does not switch it on (item 60 (e)). Tests: 9 more (red with 58 issues, then green); one finding of the author's own kept red (item 60 (k))."),
(" | `probingKeepsEveryFeasiblePoint`: with `[.fixedColumns, .probing]` every enumera",
 B + "(Sonnet 5.5 · high) 200 of 200 in release (40 in debug), no model failed; probing fired on 181 models; 12,841 points and 876 edges checked (item 60 (l)). **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
C = "| `ZTronLPCore` | `Presolve.Mode.reduceMILP`, `Presolve.Options.Rules.milp`, `Presolve.hasDualPostsolve` (MPR-01);"
if t.count(C) != 1: sys.exit("REFUSED: core row anchor")
item = open("verification/implementation/handoff/redgreen-prb-01/item60.md").read().rstrip("\n") + "\n"
if "@" in item.replace("`@testable`", ""): sys.exit("REFUSED: item60.md still holds a placeholder")
if "\n60. **" in t: sys.exit("REFUSED: item 60 exists")
grouprow = open("verification/implementation/handoff/redgreen-prb-01/grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
t = t.replace(C, C + " `Presolve.Options.Rules.probing`, `struct Literal` (PRB-01);")
open(p, "w").write(t)
print("applied")
