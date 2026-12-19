#!/usr/bin/env python3
"""Apply a step of group CUT-22 to a tree, by exact replacements and appends.

    python3 -I apply.py <tree> <step> <mode>     step: 22.1 | 22.2    mode: tests | stub | final

`tests` adds the step's tests; `stub` the step's interface with bodies that do nothing (the
red run); `final` replaces the stub by the code. Every replacement must match exactly once.
"""
import os, sys

KIT = os.path.dirname(os.path.abspath(__file__))
tree, step, mode = sys.argv[1], sys.argv[2], sys.argv[3]
MIR = "Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift"
LOOP = "Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift"
CUTS = "Sources/ZTronLPBranchAndBound/Cuts/Cuts.swift"
TESTS = "Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift"
GAPS = "Tests/ZTronLPBranchAndBoundTests/MIRCutTests+ReviewGaps.swift"


def read(rel):
    with open(os.path.join(tree, rel), encoding="utf-8") as f:
        return f.read()


def write(rel, text):
    with open(os.path.join(tree, rel), "w", encoding="utf-8") as f:
        f.write(text)


def kit(name):
    with open(os.path.join(KIT, name), encoding="utf-8") as f:
        return f.read()


def replace(rel, old, new):
    text = read(rel)
    if text.count(old) != 1:
        sys.exit(f"{rel}: {text.count(old)} matches of {old[:70]!r}")
    write(rel, text.replace(old, new))


def append(rel, more):
    text = read(rel)
    if more.strip() in text:
        sys.exit(f"{rel}: already has the text to append")
    write(rel, text.rstrip("\n") + "\n" + more.rstrip("\n") + "\n")


STUB_MARK_1 = "\n// MARK: - CUT-22.1: the separator (stub)\n"
STUB_1 = STUB_MARK_1 + """
extension MIRCuts {
    static func mirCuts(lp: CompiledLP, x: [Double], limit: Int, minEfficacy: Double) -> [Cut] { [] }
    static func mirCuts(
        lp: CompiledLP, x: [Double], limit: Int, minEfficacy: Double, gate: inout WorkGate
    ) -> [Cut] { [] }
}
"""

if step == "22.1":
    if mode == "tests":
        replace(TESTS, "import ZTronLPCore\nimport ZTronLPSimplex\n", "import ZTronLPCore\nimport ZTronLPNumerics\nimport ZTronLPSimplex\n")
        replace(
            TESTS,
            "// Group CUT-21, from its own marks on: the aggregation of rows.\n",
            "// Group CUT-21, from its own marks on: the aggregation of rows. Group CUT-22, from its own\n"
            "// marks on: the separator and its place in the cut loop.\n")
        append(TESTS, kit("cut22.1-tests.swift"))
    elif mode == "stub":
        replace(MIR, "\nimport ZTronLPCore\n", "\nimport ZTronLPCore\nimport ZTronLPNumerics\n")
        append(MIR, STUB_1)
    elif mode == "final":
        text = read(MIR)
        if text.count(STUB_1) != 1:
            sys.exit("no stub of 22.1 to replace")
        write(MIR, text.replace(STUB_1, kit("cut22.1-source.swift").rstrip("\n") + "\n"))
        replace(
            MIR,
            "// row that cancels it, the aggregate and the cuts of an aggregation. Nothing here is called\n"
            "// from the search: the separator of the cut loop is CUT-22.\n",
            "// row that cancels it, the aggregate and the cuts of an aggregation; and last the separator\n"
            "// of the cut loop (CUT-22, `mirCuts`), which is what `CutLoop.separate` calls.\n")
    else:
        sys.exit("mode?")
elif step == "22.2":
    exec(kit("cut22.2-edits.py"))
else:
    sys.exit("step?")
print(f"{step} {mode}: applied to {tree}")
