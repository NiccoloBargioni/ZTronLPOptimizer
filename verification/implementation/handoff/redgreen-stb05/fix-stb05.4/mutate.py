"""The cycle's one-line mutants (review of STB-05.4), each alone, in the scratch copy; every
file restored byte for byte. usage: python3 -I mutate.py <scratch package> <records dir>
Each runs `swift test --filter 'DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests'`."""
import hashlib, pathlib, subprocess, sys
pkg, records = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
MUTANTS = [
    ("T1", "Sources/ZTronLPSimplex/SimplexEngine+Dual.swift", "finding 1: the verdict's threshold read as 1",
     "return flips.remaining <= tol.dualFeasibility ? .dualFeasible : .dualInfeasible",
     "return flips.remaining < 1 ? .dualFeasible : .dualInfeasible"),
    ("G1", "Tests/ZTronLPSimplexTests/PhaseOneRunTests.swift", "finding 2, planted in the new test's set-up: a strategy without scaling for the scaled case",
     "let strategy = DualPhaseOneTests.strategy(scaled: true)", "let strategy = DualPhaseOneTests.strategy(scaled: false)"),
    ("G2", "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift", "finding 2, planted in the old tests' set-up: the sixteenths case on an engine that does not scale (flag kept)",
     "(unboundedExample(yUnit: 16), true)]", "(unboundedExample(yUnit: 16), false)]"),
    ("G3", "Tests/ZTronLPSimplexTests/DualPhaseOneTests.swift", "finding 2, the review's mutant planted in the shared set-up: `strategy(scaled:)` never scales (the scaled cases stay marked scaled)",
     "scaled ? Simplex(.dual, presolve: false) : Simplex(.dual, presolve: false, scaling: .none)",
     "Simplex(.dual, presolve: false, scaling: .none)"),
]
only = set(sys.argv[3:])
for mid, rel, what, old, new in MUTANTS:
    if only and mid not in only:
        continue
    path = pkg / rel
    original = path.read_bytes(); before = hashlib.sha256(original).hexdigest(); text = original.decode()
    assert text.count(old) == 1, (mid, text.count(old))
    path.write_text(text.replace(old, new))
    try:
        run = subprocess.run(["swift", "test", "--filter", "DualPhaseOneTests|PhaseOneBoundsTests|PhaseOneRunTests"],
                             cwd=pkg, capture_output=True, text=True)
    finally:
        path.write_bytes(original)
    after = hashlib.sha256(path.read_bytes()).hexdigest()
    lines = [l for l in (run.stdout + run.stderr).splitlines()
             if l.startswith(("✘", "✔ Suite")) or "Test run with" in l or "error:" in l]
    report = [f"# {mid} {rel} {what}", f"# exit {run.returncode}; sha256 {'SAME' if before == after else 'DIFFERENT'}"] + lines
    (records / f"mutant-{mid}.txt").write_text("\n".join(report) + "\n")
    print("\n".join(l[:200] for l in report if not l.startswith("✔ Suite")))
    assert before == after, mid
