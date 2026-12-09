"""The two hash lines of `removePhaseOneBounds`, each dropped alone, against the new hash test
(`swift test --filter PhaseOneBoundsTests`); the file is restored byte for byte."""
import hashlib, pathlib, subprocess, sys
pkg, records = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
path = pkg / "Sources" / "ZTronLPSimplex" / "SimplexEngine+Dual.swift"
CTX = "            if before == .atUpper { basisHash ^= upperToken(j) }\n            status[j] = after\n            if after == .atUpper { basisHash ^= upperToken(j) }\n            placeNonbasic(j)\n        }\n        phaseOneBounds = false\n"
for mid, line, what, old in [("H1", 184, "hash: the token of a `.atUpper` before not removed", "            if before == .atUpper { basisHash ^= upperToken(j) }\n"),
                              ("H2", 186, "hash: the token of a `.atUpper` after not added", "            if after == .atUpper { basisHash ^= upperToken(j) }\n")]:
    original = path.read_bytes(); before = hashlib.sha256(original).hexdigest(); text = original.decode()
    assert text.count(CTX) == 1
    path.write_text(text.replace(CTX, CTX.replace(old, "")))
    try:
        run = subprocess.run(["swift", "test", "--filter", "PhaseOneBoundsTests"], cwd=pkg, capture_output=True, text=True)
    finally:
        path.write_bytes(original)
    after = hashlib.sha256(path.read_bytes()).hexdigest()
    lines = [l for l in (run.stdout + run.stderr).splitlines() if l.startswith("✘") or "Test run with" in l or "error:" in l]
    report = [f"# {mid} SimplexEngine+Dual.swift:{line} (base lines) {what}", f"# exit {run.returncode}; sha256 {'SAME' if before == after else 'DIFFERENT'}"] + lines
    (records / f"mutant-{mid}.txt").write_text("\n".join(report) + "\n")
    print("\n".join(report)); assert before == after
