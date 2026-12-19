#!/usr/bin/env python3
"""The review of group CUT-07, findings 4 and 5: its two surviving mutants that change what
the round does, run against the tests that close the gaps (one textual replacement in
GomorySeparation.swift of a scratch copy; the source is restored after each)."""
import pathlib, re, subprocess, sys
PKG = "/private/tmp/claude-501/s/496794050816/scratchpad/pkgclosing"
SRC = pathlib.Path(PKG + "/Sources/ZTronLPBranchAndBound/Cuts/GomorySeparation.swift")
M = [
 ("M02 logical value index reversed", "let value = j < n ? x[j] : activity[j - n]", "let value = j < n ? x[j] : activity[lp.m - 1 - (j - n)]"),
 ("M24 duplicates first candidate", "let tried = gomoryCandidates(lp: lp, basis: basis, x: x, integer: flags).prefix(max(limit, 0))",
  "let tried0 = gomoryCandidates(lp: lp, basis: basis, x: x, integer: flags); let tried = (tried0.count > 3 ? [tried0[0]] + tried0 : tried0).prefix(max(limit, 0))"),
]
TESTS = ["theValueOfABasicLogicalIsTheActivityOfItsOwnRow", "everyCandidateIsTriedOnce", "theRoundOnGeneratedProblemsTriesEveryCandidateOnceAndGivesEachRowItsCut"]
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
pathlib.Path(sys.argv[1]).write_text("\n".join(out) + "\n"); print("\n".join(out))
