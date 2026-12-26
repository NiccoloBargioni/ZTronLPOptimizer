#!/usr/bin/env python3
"""records.py [--check]: the records of group IO-02 in the specification (rows 1 to 7,
§13.17 item 64). Each edit refuses unless its anchor is there exactly once."""
import sys
p = "SPECIFICATION-v0.2.md"
t = open(p).read()
D = "verification/implementation/handoff/redgreen-io-02/"
B = " **Built and applied 2026-12-22.** "
ins = [
(" | `indicatorLinesAreParsed`: three lines give three records; a value of 2 gives a syntax error",
 B + "`Section.indicators`, `IndicatorLine`, `MPSFormat.indicatorLines(in:fixed:)`; the refusal of the section moved to the end of `parse`, word for word. `MPSFormatTests.sectionsOutsideLinearProgrammingAreUnsupported` edited (§13.17 item 64 (f)). Tests: 7 (5 red first, then green)."),
(" | `indicatorsAreValidated`: one test case per failure, each message contains the row's name.",
 B + "Validation at the end of the file, on the final bounds; errors are `.invalidModel` of kind `.syntax` at the indicator's line (item 64 (e)). **Against the letter, an integer column fixed at 0 or 1 passes (item 64 (a): 9 of the 39 corpus files need it).** Tests: 3 more (11 cases; red, then green)."),
(" | `bigMFromActivity`: `x + y ≤ 4` with x, y in [0, 10] gives 16; `x + y ≥ 4` gives 4",
 B + "New `Sources/ZTronLPCore/IO/IndicatorRows.swift`: `bigM` from `RowActivity`, rounded upward (item 64 (b)); the binary in its own row gets the proved M (item 64 (c); `IndicatorRows.lean` I8). Tests: 3 more (red, then green)."),
(" | `aLessRowHoldsExactlyWhenActive`: over z in {0, 1} and a grid of x in the bounds",
 B + "`rewrittenAtMost`; a grid of 882 points per value. Tests: 3 more (red, then green)."),
(" | `greaterAndEqualRowsAreRewritten`: the grid test of IO-02.4 for a `≥` row and an equality",
 B + "`rewrittenAtLeast` and `rows(…)`; a ranged row as an equality's two halves, the new row named `<name>_ge` (item 64 (d)). Tests: 6 more (red, then green)."),
(" | `unboundedIndicatorsStayUnsupported` (message contains the row name) and `lazyConstraintsAreStillRefused` pass.",
 B + "`convertingIndicators` in `parse`: rows are appended, no existing index moves, the objective is untouched. Repair kit 6b: fixed binaries and `binaryBounds` (item 64 (g)). **A finite activity bound above 1e15 is refused and called not finite (item 64 (i), medium, red).** Tests: 11 more (red, then green)."),
(" | `theGoldenIndicatorModelReads`: 2 rows, 3 columns, the binary's coefficient is the hand-computed M",
 B + "`Tests/ZTronLPCoreTests/Golden/indicator.mps` (M = 9, the row reads `x + 2y + 9z ≤ 15`); repair kit 7b (no negative zero). The Core target fails by the same 79 names as before. The corpus: 39 of 39 files read (item 64 (h)). **Group review (Opus 5.5 · high): @GROUPROW@**"),
]
for a, _ in ins:
    if t.count(a) != 1:
        sys.exit("REFUSED: %d of %r" % (t.count(a), a[:60]))
A = "\n## Appendix A — Public declarations added\n"
if t.count(A) != 1: sys.exit("REFUSED: appendix anchor")
item = open(D + "item64.md").read().rstrip("\n") + "\n"
if "\n64. **" in t: sys.exit("REFUSED: item 64 exists")
if "\n63. **" not in t: sys.exit("REFUSED: item 63 is not there")
grouprow = open(D + "grouprow.txt").read().strip()
if "--check" in sys.argv: sys.exit(0)
for a, text in ins:
    t = t.replace(a, text.replace("@GROUPROW@", grouprow) + a)
t = t.replace(A, "\n" + item + A)
open(p, "w").write(t)
print("applied")
