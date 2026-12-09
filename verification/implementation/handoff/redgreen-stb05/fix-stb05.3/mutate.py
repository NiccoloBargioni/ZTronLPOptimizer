"""Runs the cycle's one-line mutants of `runDualPhaseOne` (review of STB-05.3), each alone, in the
scratch copy (final state), and restores the file byte for byte.

usage: python3 -I mutate.py <scratch package> <records dir> [mutant ids]
For each mutant: sha256 of the file, the one replacement (must match exactly once), one
`swift test --filter 'DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests'` (39 tests), the
original bytes written back, sha256 compared. Lines are those of the final file.
"""
import hashlib
import pathlib
import subprocess
import sys

pkg = pathlib.Path(sys.argv[1])
records = pathlib.Path(sys.argv[2])
path = pkg / "Sources" / "ZTronLPSimplex" / "SimplexEngine+Dual.swift"
ENTRY = ("        if !hasFactor { try refactorize() }\n        if costsPerturbed {\n            cost = trueCost\n"
         "            costsPerturbed = false\n        }\n        await computeDualsAsync()\n        installPhaseOneBounds()\n")
EXIT = ("        lastDualRay = nil\n        if costsPerturbed {\n            cost = trueCost\n"
        "            costsPerturbed = false\n        }\n")
VERDICT = "return flips.remaining <= tol.dualFeasibility ? .dualFeasible : .dualInfeasible"
COUNT = "defer { phase1Iterations += iterations - start }"
RUN = "let ended = try await runDual(iterationLimit: iterationLimit, cutoff: nil, gate: &gate)"
MUTANTS = [
    ("X1", "257-260", "item 1: the exit restoration of the true costs dropped", EXIT, "        lastDualRay = nil\n"),
    ("X2", "247-250", "item 1: the repair (true costs back at entry) dropped", ENTRY,
     ENTRY.replace("        if costsPerturbed {\n            cost = trueCost\n            costsPerturbed = false\n        }\n", "")),
    ("X3", 267, "item 2: an end that is not optimal read as dual infeasible", VERDICT,
     "return ended == .optimal && flips.remaining <= tol.dualFeasibility ? .dualFeasible : .dualInfeasible"),
    ("X4", 254, "item 3: `phase1Iterations += iterations` (no `- start`)", COUNT, "defer { phase1Iterations += iterations }"),
    ("X5", 254, "item 3: `phase1Iterations = iterations - start`", COUNT, "defer { phase1Iterations = iterations - start }"),
    ("X6", 255, "item 3: the limit read as a budget, `iterations + iterationLimit`", RUN,
     "let ended = try await runDual(iterationLimit: iterations + iterationLimit, cutoff: nil, gate: &gate)"),
    ("X7", 267, "item 6b: `<` for `<=` in the verdict (equivalent)", VERDICT,
     "return flips.remaining < tol.dualFeasibility ? .dualFeasible : .dualInfeasible"),
    ("X8", 246, "item 6c: the entry `refactorize` guard dropped", ENTRY, ENTRY.replace("        if !hasFactor { try refactorize() }\n", "", 1)),
    ("X9", 251, "item 6c: the entry `computeDualsAsync` dropped", ENTRY, ENTRY.replace("        await computeDualsAsync()\n", "")),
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
            ["swift", "test", "--filter", "DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests"],
            cwd=pkg, capture_output=True, text=True)
    finally:
        path.write_bytes(original)
    after = hashlib.sha256(path.read_bytes()).hexdigest()
    out = run.stdout + run.stderr
    lines = [l for l in out.splitlines() if l.startswith(("✘", "✔ Suite")) or "Test run with" in l or "error:" in l]
    report = [f"# {mid} SimplexEngine+Dual.swift:{line} {what}",
              f"# exit {run.returncode}; sha256 before {before} after {after} {'SAME' if before == after else 'DIFFERENT'}"] + lines
    (records / f"mutant-{mid}.txt").write_text("\n".join(report) + "\n")
    failed = sorted({l.split("Test ")[1].split("(")[0] for l in lines
                     if l.startswith("✘ Test ") and "failed after" in l and not l.startswith("✘ Test run")})
    summary = next((l for l in lines if "Test run with" in l), "")
    print(f"{mid} exit {run.returncode} {'SAME' if before == after else 'DIFFERENT'} | {what} | failed: {', '.join(failed) or '-'} | {summary[:90]}")
    assert before == after, mid
