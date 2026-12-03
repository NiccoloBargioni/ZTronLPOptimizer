import subprocess, sys, pathlib
P = pathlib.Path("/private/tmp/claude-501/-Users-admin--claude-spares-spare-ly6HcU/52b60b27-4c21-4eac-9d79-ec4ade6f342a/scratchpad/review-prp01/6/probe")
SRC = P / "Sources/ZTronLPCore/Model/Propagation.swift"
ORIG = pathlib.Path("/private/tmp/claude-501/-Users-admin--claude-spares-spare-ly6HcU/52b60b27-4c21-4eac-9d79-ec4ade6f342a/scratchpad/review-prp01/6/new/Propagation.swift").read_text()
M = {
 "lowerOutwardRequeues": ("return (taken, lowerSide ? taken > implied : taken < implied)", "return (taken, lowerSide ? taken != implied : taken < implied)"),
 "M12c_noPassesOther": ("if passesOther\n                && Self.crossesByRounding(", "if Self.crossesByRounding("),
 "initRowUnits1": ("upper[j], replacing: .infinity, other: lower[j], lowerSide: false, rowCoefficient: nil,", "upper[j], replacing: .infinity, other: lower[j], lowerSide: false, rowCoefficient: 1,"),
 "setBoundsGE": ("if offeredLower > oldLower {", "if offeredLower >= oldLower {"),
 "givenNoFiniteGuard": ("guard bound.isFinite, let rounded = roundedInward(bound", "guard let rounded = roundedInward(bound"),
 "contradict2tau": ("rl - ru > tolerance || ru == -.infinity", "rl - ru > 2 * tolerance || ru == -.infinity"),
 "contradictNoRuMinusInf": ("rl - ru > tolerance || ru == -.infinity || rl == .infinity", "rl - ru > tolerance || rl == .infinity"),
 "rowTest2tau": ("activity.minActivityBelow(row) > lp.ru[row] + tolerance", "activity.minActivityBelow(row) > lp.ru[row] + 2 * tolerance"),
 "setBoundsUpperOtherOldLower": ("offeredUpper, replacing: oldUpper, other: newLower,", "offeredUpper, replacing: oldUpper, other: oldLower,"),
}
names = sys.argv[1:] or list(M)
for name in names:
    old, new = M[name]
    assert ORIG.count(old) == 1, (name, ORIG.count(old))
    SRC.write_text(ORIG.replace(old, new))
    r = subprocess.run(["swift", "test", "--filter", "PropagationTests"], cwd=P, capture_output=True, text=True)
    out = r.stdout + r.stderr
    failed = [l for l in out.splitlines() if "failed" in l and "Test " in l and "recorded" not in l]
    print(name, "KILLED" if r.returncode != 0 else "SURVIVED", "|", "; ".join(sorted(set(l.split("Test ")[1].split("(")[0] for l in failed)))[:300], flush=True)
SRC.write_text(ORIG)
