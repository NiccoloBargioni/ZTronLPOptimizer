#!/usr/bin/env python3
"""records.py [--check]: the records of group PRE-23 in the specification (rows 1 to 5,
§13.17 item 70). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-pre-23/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `integerScalesAreFound`: 1 for `2x + 4y`, 10 for `0.5x + 1.5y`",
 B + "`integerScale(row:)`; **integrality is exact in the reals** (0.1, 0.3, 0.07 give `nil`: they are not tenths in doubles; §13.17 item 70 (c)). Tests: 4 (red, then green; 90 in the suite)."),
(" | `divisorsAreFound`: 2 for `2x + 4y`, 5 for `0.5x + 1.5y` at scale 10",
 B + "`rowDivisor(row:scale:)`, Euclid on `Int64`; a scaled entry of 2⁵³ or more gives `nil`. Tests: 3 more."),
(" | `anIntegerRowIsRounded`: `2x + 4y ≤ 7` over integers becomes `≤ 6`.",
 B + "`integerRows()`, called from `PresolveWorkspace.runPasses` in `.boundsOnly` and `.reduceMILP`; the minimum and the maximum with the bound as given, as the proofs ask (`IntegerRows.lean`, R5b). **The snap is the larger of 1e-9 and the feasibility tolerance in the row's units, not 1e-9 alone (step 4b; item 70 (a))**; an end is written only if it moves by more than 1e-3 of g. Tests: 5 more."),
(" | `anIntegerRowThatCannotHoldIsInfeasible` (`2x + 4y = 7`)",
 B + "Tests: 2 more, one green before the code (a confirmation); then step 4b's 3 (103 in the suite)."),
(" | `integerRowsKeepEveryIntegerPoint`: `IntegerEnumeration.feasiblePoints` unchanged",
 B + "`.integerRows` is in `PresolveRules.all`; of the 200 models the rule changed 52 (40 enumerated in debug: no point lost); 105 tests in the suite. Step 5b: 12 tests of other groups given the rule set they were recorded with, or a model the rule does not decide (item 70 (d)). **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item70.md").read().rstrip("\n") + "\n"
if "\n70. **" in t: sys.exit("REFUSED: item 70 exists")
if "\n69. **" not in t: sys.exit("REFUSED: item 69 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
