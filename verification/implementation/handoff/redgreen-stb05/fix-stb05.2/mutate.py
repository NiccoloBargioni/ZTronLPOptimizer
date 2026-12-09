"""Runs the one-line mutants of `removePhaseOneBounds` (review of STB-05.2, table F, and the
equivalent one), each alone, in the scratch copy, and restores the file byte for byte.

usage: python3 -I mutate.py <scratch package> <records dir> [mutant ids]
For each mutant: sha256 of the file, the one replacement (must match exactly once), one
`swift test --filter 'DualPhaseOneTests|PhaseOneBoundsTests'`, the original bytes written back,
sha256 compared. Lines are those of the checkout's file before the fix kit (base).
"""
import hashlib
import pathlib
import subprocess
import sys

pkg = pathlib.Path(sys.argv[1])
records = pathlib.Path(sys.argv[2])
path = pkg / "Sources" / "ZTronLPSimplex" / "SimplexEngine+Dual.swift"
BOXED = "let boxed = lower[j] > -.infinity && upper[j] < .infinity && lower[j] != upper[j]"
AFTER = "let after = boxed ? (d[j] >= 0 ? BasisStatus.atLower : .atUpper) : nonbasicStatus(j, preferred: before)"
TAIL = "            placeNonbasic(j)\n        }\n        phaseOneBounds = false\n        if hasFactor { computePrimals() }\n"
MUTANTS = [
    ("F01", 183, "`>` for `>=`", AFTER, AFTER.replace("d[j] >= 0", "d[j] > 0")),
    ("F02", 183, "a tolerance: `>= -tol.dualFeasibility`", AFTER, AFTER.replace("d[j] >= 0", "d[j] >= -tol.dualFeasibility")),
    ("F03", 182, "`lower != upper` dropped from `boxed`", BOXED, BOXED.replace(" && lower[j] != upper[j]", "")),
    ("F04", "178-180", "bounds restored only for nonbasics (the `pos` guard first)",
     "            lower[j] = trueLower[j]\n            upper[j] = trueUpper[j]\n            guard pos[j] < 0 else { continue }\n            let before = status[j]\n            let boxed",
     "            guard pos[j] < 0 else { continue }\n            lower[j] = trueLower[j]\n            upper[j] = trueUpper[j]\n            let before = status[j]\n            let boxed"),
    ("F05", 187, "`placeNonbasic` dropped", TAIL, TAIL.replace("            placeNonbasic(j)\n", "")),
    ("F06", 189, "flag left up (`phaseOneBounds = false` dropped)", TAIL, TAIL.replace("        phaseOneBounds = false\n", "")),
    ("F07", 190, "`computePrimals` dropped", TAIL, TAIL.replace("        if hasFactor { computePrimals() }\n", "")),
    ("F08", 190, "`computePrimals` unconditional", TAIL, TAIL.replace("if hasFactor { computePrimals() }", "computePrimals()")),
    ("F09", 176, "`guard phaseOneBounds` dropped",
     "        guard phaseOneBounds else { return }\n        for j in 0..<total {\n            lower[j] = trueLower[j]",
     "        for j in 0..<total {\n            lower[j] = trueLower[j]"),
    ("F10", 183, "boxed rule taken from `nonbasicStatus` (nearest to 0)", AFTER, "let after = nonbasicStatus(j, preferred: before)"),
    ("F11", 182, "`||` for the first `&&` in `boxed`", BOXED, BOXED.replace("-.infinity && upper", "-.infinity || upper")),
    ("F12", 182, "upper-bound term dropped from `boxed`", BOXED, BOXED.replace(" && upper[j] < .infinity", "")),
    ("F13", 183, "equivalent: `preferred: .atLower` for `preferred: before`", AFTER, AFTER.replace("preferred: before", "preferred: .atLower")),
]
only = set(sys.argv[3:])
for mid, line, what, old, new in MUTANTS:
    if only and mid not in only:
        continue
    original = path.read_bytes()
    before = hashlib.sha256(original).hexdigest()
    text = original.decode()
    assert text.count(old) == 1, (mid, text.count(old))
    assert old != new, mid
    path.write_text(text.replace(old, new))
    try:
        run = subprocess.run(
            ["swift", "test", "--filter", "DualPhaseOneTests|PhaseOneBoundsTests"],
            cwd=pkg, capture_output=True, text=True)
    finally:
        path.write_bytes(original)
    after = hashlib.sha256(path.read_bytes()).hexdigest()
    out = run.stdout + run.stderr
    lines = [l for l in out.splitlines() if l.startswith(("✘", "✔ Suite")) or "Test run with" in l or "error:" in l]
    report = [f"# {mid} SimplexEngine+Dual.swift:{line} (base lines) {what}",
              f"# exit {run.returncode}; sha256 before {before} after {after} {'SAME' if before == after else 'DIFFERENT'}"] + lines
    (records / f"mutant-{mid}.txt").write_text("\n".join(report) + "\n")
    failed = sorted({l.split("Test ")[1].split("(")[0] for l in lines if l.startswith("✘ Test") and "failed after" in l})
    print(f"{mid} exit {run.returncode} {'SAME' if before == after else 'DIFFERENT'} | {what} | failed: {', '.join(failed) or '-'}")
    for l in lines:
        if "Test run with" in l or "error:" in l:
            print("   ", l[:200])
    assert before == after, mid
