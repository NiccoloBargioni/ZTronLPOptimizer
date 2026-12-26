#!/usr/bin/env python3
"""records.py [--check]: the records of group AUT-01 in the specification (rows 1 to 5,
§13.17 item 62, Appendix A). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-aut-01/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `cpsatAcceptsItsModelClass` (filter `AutomaticPortfolioTests`): a binary knapsack is accepted",
 B + "`CPSAT.accepts`: true when the loader takes the model, false on any throw (every throw of the loader is `unsupported`); a model the loader finds infeasible is accepted. Tests: 3 (red with 5 issues, then green)."),
(" | `integerModelsChooseThePortfolio`: a pure-integer model gives `.integerPortfolio`",
 B + "`Automatic.Choice.integerPortfolio`; the type's comment brought up to date. **The choice loads the model as CP-SAT does, before the solve starts and outside its limit (§13.17 item 62 (e), (i): medium).** Tests: 3 more (red with 5 issues, then green)."),
(" | `automaticProvesWhatCPSATProves`: on `2·Σ x_i = 41` over 40 binaries",
 B + "**The row's model is proved by neither member (item 62 (b), kept red); the test stands on `2x − 2y = 1` over two integers in 0…100,000**, which CP-SAT proves in 0.07 s. Tests: 3 more (red, then green). **This step changes the default strategy; two findings in it are open: item 62 (a).**"),
(" | `oneThreadKeepsBranchAndBound`: with `context.threads = 1` on a 10-column knapsack",
 B + "The same branch-and-bound call plus the warning, to the letter (first of `warnings` and also an event: item 62 (c)). Tests: 3 more (red with 13 issues, then green)."),
(" | `swift test --filter ZTronLPOptimizerTests` passes; `Scripts/lint.sh` holds.",
 B + "(Sonnet 5.5 · high) `AutomaticTests.runsTheChosenEngineAndErasesItsAnalysis` sets `context.threads` and asserts both sides; `aMixedModelRunsBranchAndBoundAloneAtAnyThreadCount` added; lint as before. **The row is not met as worded: the target has failing names, all findings kept red (item 62 (a), (b), (h)).** **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item62.md").read().rstrip("\n") + "\n"
if "@" in item: sys.exit("REFUSED: item62.md still holds a placeholder")
if "\n62. **" in t: sys.exit("REFUSED: item 62 exists")
if "\n61. **" not in t: sys.exit("REFUSED: item 61 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
