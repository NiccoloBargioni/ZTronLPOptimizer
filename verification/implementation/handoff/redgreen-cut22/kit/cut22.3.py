#!/usr/bin/env python3
"""Step CUT-22.3 applied to a tree: python3 -I cut22.3.py <tree> tests | findings"""
import os, sys
KIT = os.path.dirname(os.path.abspath(__file__))
tree, mode = sys.argv[1], sys.argv[2]
TESTS = "Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift"
FINDINGS = "Tests/ZTronLPBranchAndBoundTests/MIRCutReviewFindingTests.swift"
def read(rel): return open(os.path.join(tree, rel), encoding="utf-8").read()
def write(rel, text): open(os.path.join(tree, rel), "w", encoding="utf-8").write(text)
def kit(name): return open(os.path.join(KIT, name), encoding="utf-8").read()
if mode == "tests":
    more = kit("cut22.3-tests.swift")
    text = read(TESTS)
    if "CUT-22.3" in text: sys.exit("already there")
    write(TESTS, text.rstrip("\n") + "\n\n" + more.strip("\n") + "\n")
elif mode == "findings":
    text = read(FINDINGS)
    if "Group CUT-22" in text: sys.exit("already there")
    if not text.endswith("    }\n}\n"): sys.exit("the suite does not end as expected")
    old = "// Open findings of the reviews of groups CUT-19, CUT-20 and CUT-21 (specification v0.2 §6.10:\n"
    if text.count(old) != 1: sys.exit("header")
    text = text.replace(old, "// Open findings of the reviews of groups CUT-19, CUT-20 and CUT-21, and of group CUT-22 from its\n// own mark on (the separator in the cut loop) (specification v0.2 §6.10:\n")
    write(FINDINGS, text[:-2] + kit("cut22.3-findings.swift").rstrip("\n") + "\n}\n")
else:
    sys.exit("mode?")
print(f"22.3 {mode}: applied to {tree}")
