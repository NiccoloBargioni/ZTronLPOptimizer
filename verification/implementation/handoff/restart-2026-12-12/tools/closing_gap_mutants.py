#!/usr/bin/env python3
"""The closing review of CUT-06, findings 4 to 6: each surviving mutant that changes what the
code does, run against the five tests that close the gaps. One textual replacement in
GomoryCuts.swift of a scratch copy; the source is restored after each."""
import pathlib, re, subprocess, sys
PKG = "/private/tmp/claude-501/s/496794050816/scratchpad/pkgclosing"
SRC = pathlib.Path(PKG + "/Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift")
text = pathlib.Path("/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/review-cut06-closing/models/mutants.py").read_text()
M = eval(text[text.index("M = [") + 4:text.index("\n]\n") + 2])
WANT = ["M03", "M19", "M20", "M21", "M22", "M23", "M34", "M35", "M41", "M43", "M44"]
TESTS = ["aSmallCoefficientOfKnownSignGoesToZeroByTheSideThatLowersIt", "theFloorOfThePayIsTheCleaningsOverAllCoefficientsWithTheErrorCounted",
         "theTargetsOfAPayAreRoundedOutward", "aCoefficientWhoseErrorReachesExactlyToZeroHasAKnownSign",
         "theBoundsHandedInAreTheOnesOfThePayOfTheWeakeningAndOfTheCleaning"]
FILTER = "ZTronLPBranchAndBoundTests.CutTests/(" + "|".join(TESTS) + ")"
pristine = SRC.read_text()
out = []
def run():
    p = subprocess.run(["swift", "test", "--filter", FILTER], cwd=PKG, capture_output=True, text=True, timeout=900)
    log = p.stdout + p.stderr
    failed = sorted(set(re.findall(r"✘ Test (\w+)\(\) failed", log)))
    summary = [l for l in log.splitlines() if "Test run with" in l or "error:" in l][:2]
    return failed, summary
try:
    failed, summary = run()
    out.append("no mutant: " + (", ".join(failed) or "all pass") + "  " + " ".join(summary))
    for name, old, new in M:
        if name[:3] not in WANT: continue
        assert pristine.count(old) == 1, name
        SRC.write_text(pristine.replace(old, new))
        failed, summary = run()
        out.append(name + ": " + ("KILLED by " + ", ".join(failed) if failed else "SURVIVES") + "  " + " ".join(summary)[:90])
        print(out[-1], flush=True)
finally:
    SRC.write_text(pristine)
pathlib.Path(sys.argv[1]).write_text("\n".join(out) + "\n")
