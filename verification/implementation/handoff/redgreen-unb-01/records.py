#!/usr/bin/env python3
"""records.py [--check]: the records of group UNB-01 in the specification (rows 1 to 5,
§13.17 item 69). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-unb-01/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `theSearchCanStopAtItsFirstIncumbent` (filter `UnboundedRelaxationTests`)",
 B + "The option is `package`. Step review (Opus 5.5 · high): 1 finding, medium, a doc sentence (§13.17 item 69 (g))."),
(" | `theFeasibilitySearchDecidesSmallModels`: `.feasible` with an admitted point",
 B + "Step review: **1 high finding: with the zero objective the search can miss a point that exists (item 69 (b))**."),
(" | `anUnboundedIntegerModelIsAnsweredUnbounded` on the first model",
 B + "Step review: 3 findings, **1 high: no limit of its own (item 69 (a))**, 1 medium (two doc places), 1 low. Checked in the checkout without one old test, which keeps the old expectation until step 5 (item 69 (i))."),
(" | `theUnboundedAnswerCarriesAPointAndARay`: the point passes `admits`",
 B + "Step review: 3 findings, 1 medium (two doc sentences), 2 low (item 69 (g))."),
(" | `aLimitLeavesTheOldAnswer`: with the override at `.undecided`",
 B + "18 tests in the suite; step 5b brought eight tests of other files up to date. **Group review (Fable 5.2 · xhigh): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item69.md").read().rstrip("\n") + "\n"
if "\n69. **" in t: sys.exit("REFUSED: item 69 exists")
if "\n68. **" not in t: sys.exit("REFUSED: item 68 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
