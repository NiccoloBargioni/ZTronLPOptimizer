"""Runs the cycle's one-line mutants, each alone, in the scratch copy, and restores each file.

usage: python3 -I mutate.py <scratch package> <records dir>
For each mutant: shasum of the file, the one replacement (must match exactly once), one
`swift test --filter 'DualPhaseOneTests|PhaseOneBoundsTests'`, the original bytes written back,
shasum compared. The ✘/✔ lines of each run go to <records>/mutant-<id>.txt.
"""
import hashlib
import pathlib
import subprocess
import sys

pkg = pathlib.Path(sys.argv[1])
records = pathlib.Path(sys.argv[2])
src = pkg / "Sources" / "ZTronLPSimplex"
MUTANTS = [
    ("M1", "SimplexEngine+Driver.swift", 14, "restoreTrueData: `|| phaseOneBounds` out of the condition",
     "        if boundsPerturbed || artificialBounds || phaseOneBounds {\n",
     "        if boundsPerturbed || artificialBounds {\n"),
    ("M2", "SimplexEngine+Driver.swift", 25, "restoreTrueData: `phaseOneBounds = false` out",
     "            artificialBounds = false\n            phaseOneBounds = false\n",
     "            artificialBounds = false\n"),
    ("M3", "SimplexEngine+Driver.swift", 1240, "conclude: `|| phaseOneBounds` out of the condition",
     "        if boundsPerturbed || artificialBounds || phaseOneBounds || costsPerturbed {\n",
     "        if boundsPerturbed || artificialBounds || costsPerturbed {\n"),
    ("M4", "SimplexEngine+Dual.swift", 234, "runDual cutoff: `!phaseOneBounds,` out",
     "!costsPerturbed, !artificialBounds, !phaseOneBounds, objectiveValue() >= cutoff {",
     "!costsPerturbed, !artificialBounds, objectiveValue() >= cutoff {"),
    ("M5", "SimplexEngine+Crossover.swift", 58, "pushDuals (the repair of item 1): `|| phaseOneBounds` out",
     "if costsPerturbed || boundsPerturbed || artificialBounds || phaseOneBounds { restoreTrueData() }",
     "if costsPerturbed || boundsPerturbed || artificialBounds { restoreTrueData() }"),
]
only = set(sys.argv[3:])
for mid, name, line, what, old, new in MUTANTS:
    if only and mid not in only:
        continue
    path = src / name
    original = path.read_bytes()
    before = hashlib.sha256(original).hexdigest()
    text = original.decode()
    assert text.count(old) == 1, (mid, text.count(old))
    path.write_text(text.replace(old, new))
    try:
        run = subprocess.run(
            ["swift", "test", "--filter", "DualPhaseOneTests|PhaseOneBoundsTests"],
            cwd=pkg, capture_output=True, text=True)
    finally:
        path.write_bytes(original)
    after = hashlib.sha256(path.read_bytes()).hexdigest()
    out = run.stdout + run.stderr
    lines = [l for l in out.splitlines() if l.startswith(("✘", "✔", "􀢄", "error:")) or "Test run with" in l or ": error:" in l]
    report = [f"# {mid} {name}:{line} {what}", f"# exit {run.returncode}; sha256 before {before} after {after} {'SAME' if before == after else 'DIFFERENT'}"] + lines
    (records / f"mutant-{mid}.txt").write_text("\n".join(report) + "\n")
    print("\n".join(l for l in report if l.startswith("#") or "Suite" in l or "Test run" in l or "failed after" in l))
    assert before == after, mid
