#!/usr/bin/env python3
"""The review of group CUT-08, findings 1, 4 and 5: its three surviving mutants that change
what `knapsackRow` answers, run against the tests that close the gaps (one textual
replacement in KnapsackCoverCuts.swift of a scratch copy; the source is restored after each)."""
import pathlib, re, subprocess, sys
PKG = "/private/tmp/claude-501/s/496794050816/scratchpad/pkgclosing"
SRC = pathlib.Path(PKG + "/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift")
M = [
 ("M14 product: the clause for tiny products dropped",
  "return ((-p).addingProduct(x, y) > 0 || p.magnitude < Tableau.smallestCertifiedProduct) ? p.nextUp : p",
  "return ((-p).addingProduct(x, y) > 0) ? p.nextUp : p"),
 ("M17 a NaN bound not refused", "guard a.isFinite, !l.isNaN, !u.isNaN else { return nil }", "guard a.isFinite else { return nil }"),
 ("M21 an infinite coefficient accepted", "guard a.isFinite, !l.isNaN, !u.isNaN else { return nil }", "guard !a.isNaN, !l.isNaN, !u.isNaN else { return nil }"),
]
TESTS = ["aProductThatUnderflowsIsSteppedUp", "aNaNBoundThatIsNotReadGivesNoRow", "anEntryThatIsNotFiniteGivesNoRow"]
FILTER = "ZTronLPBranchAndBoundTests.CutTests/(" + "|".join(TESTS) + ")"
pristine = SRC.read_text(); out = []
def run():
    p = subprocess.run(["swift", "test", "--filter", FILTER], cwd=PKG, capture_output=True, text=True, timeout=900)
    log = p.stdout + p.stderr
    return sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", log))), [l for l in log.splitlines() if "Test run with" in l or "error:" in l][:2]
try:
    failed, summary = run(); out.append("no mutant: " + (", ".join(failed) or "all pass") + "  " + " ".join(summary))
    for name, old, new in M:
        assert pristine.count(old) == 1, name
        SRC.write_text(pristine.replace(old, new))
        failed, summary = run()
        out.append(name + ": " + ("KILLED by " + ", ".join(failed) if failed else "SURVIVES") + "  " + " ".join(summary)[:100])
finally:
    SRC.write_text(pristine)
out.append("scratch source restored" if SRC.read_text() == pristine else "SCRATCH SOURCE NOT RESTORED")
pathlib.Path(sys.argv[1]).write_text("\n".join(out) + "\n"); print("\n".join(out))
