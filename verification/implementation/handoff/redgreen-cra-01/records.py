#!/usr/bin/env python3
"""records.py [--check]: the records of group CRA-01 in the specification (rows 1 to 7,
§13.17 item 66). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-cra-01/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `theStartPointIsInsideTheBox` (filter `PenaltyCrashTests`): on 20 random LPs",
 B + "`PenaltyCrash` in `Sources/ZTronLPSimplex/PenaltyCrash.swift`; the start is the bound nearer zero to the letter (§13.17 item 66 (a)). Tests: 3 (red, then green)."),
(" | `theResidualIsTheSignedDistance`: range [1, 3] gives −1, 0, 0, 2",
 B + "`residual`, `value()` summed with compensation; the objective constant is not in h. Tests: 2 more."),
(" | `theStepIsTheClippedNewtonStep`: one violated row gives `−g/H` to 1e-12",
 B + "`proposedStep`; a column with H = 0 whose preferred bound is infinite stays (item 66 (h)). Tests: 1 more."),
(" | `aMoveNeverRaisesH`: over 2,000 random moves on 20 random LPs",
 B + "`moveColumn` with a compensated running value and `resetRunningValue()`; the half step's factor is `penaltyCrashRetryFactor`; `work` counts the passes that write (item 66 (b)). Tests: 3 more; 45 of the 2,000 moves were undone (11 kept at half, 34 dropped)."),
(" | `aSweepVisitsEveryColumnOnce`: `value()` is not higher after a sweep",
 B + "`sweep(gate:)`: the gate is asked once per sweep (item 66 (d)). Tests: 2 more."),
(" | `theScheduleIsSixRoundsOfFiveSweeps`: the final `mu` is the first times 1e-6",
 B + "`run(gate:)`; the multiplier update is made after the last round too. Tests: 3 more (14 in the suite)."),
(" | `theCrashIsDeterministic`: two runs give identical `x`, bit for bit.",
 B + "Three tests (a third, eight runs at once, is the author's own): bit for bit on 50 of 50; **46 of 50 within the bound in release (the row asks 45), 10 of 10 in debug**; work over nonzeros 49.3. **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item66.md").read().rstrip("\n") + "\n"
if "\n66. **" in t: sys.exit("REFUSED: item 66 exists")
if "\n65. **" not in t: sys.exit("REFUSED: item 65 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
