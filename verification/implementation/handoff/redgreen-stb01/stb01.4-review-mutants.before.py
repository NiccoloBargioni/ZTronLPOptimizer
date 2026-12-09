# The mutants the review of STB-01.4 named, on the step's code and tests as snapshotted
# (refs/steps/STB-01.4), in a clone. Written once, to show that they survive the step's tests:
# python3 -I stb01.4-review-mutants.before.py <clone> <out.tsv>
import io, os, re, subprocess, sys
ROOT, OUT = sys.argv[1], sys.argv[2]
D = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
S = "Sources/ZTronLPSimplex/Simplex.swift"
I = "Sources/ZTronLPInteriorPoint/InteriorPoint.swift"
TESTS = "UnboundedClaimTests|InfeasibilityCertificateGateTests"
WARN = "                + \"afresh, with a pivot tolerance of \\(tol.pivot)\")\n"
TAIL = "        try refactorize()\n        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n"
MUTANTS = [
    ("C3", I, "finding 1: the crossover hands its engine the original problem as given",
     [("var engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)", "var engine = strategy.engine(on: scaled, given: original, context: context, sink: sink)")]),
    ("S10", S, "finding 1: solveReduced hands its first engine the original problem as given",
     [("var engine = self.engine(on: scaled, given: reduced, context: context, sink: sink)", "var engine = self.engine(on: scaled, given: original, context: context, sink: sink)")]),
    ("T1", D, "finding 3a: the pivot tolerance is put back before the second pass runs",
     [(WARN, WARN + "        tol = entry\n")]),
    ("T2", D, "finding 3b: the pivot tolerance is put back only when the second pass returns",
     [("        defer { tol = entry }\n", ""), (TAIL, "        try refactorize()\n        let status = try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n        tol = entry\n        return status\n")]),
    ("U1", D, "finding 5: an unbounded that follows a second opinion is not checked",
     [("                if status == .unbounded,\n                    !unboundedIsVerified(", "                if status == .unbounded, !consulted,\n                    !unboundedIsVerified(")]),
    ("R7", D, "finding 5: after a second opinion the first method repeats the claim",
     [("                    deciding = method == .primal ? .dual : .primal\n", "                    deciding = method\n")]),
    ("R6d", D, "finding 5: a dual run's claim is repeated by the primal method",
     [("                    status = try await repeatUnbounded(method: deciding, cutoff: cutoff, cap: cap, gate: &gate)\n", "                    status = try await repeatUnbounded(method: .primal, cutoff: cutoff, cap: cap, gate: &gate)\n")]),
]
files = sorted({m[1] for m in MUTANTS})
originals = {f: io.open(os.path.join(ROOT, f), encoding="utf-8").read() for f in files}
for name, file, _, pairs in MUTANTS:
    for old, new in pairs:
        assert originals[file].count(old) == 1, (name, originals[file].count(old))
rows = []
try:
    for name, file, what, pairs in MUTANTS:
        text = originals[file]
        for old, new in pairs:
            text = text.replace(old, new)
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(text)
        try:
            run = subprocess.run(["swift", "test", "--filter", TESTS], cwd=ROOT, capture_output=True, text=True, timeout=400)
            out, code = run.stdout + run.stderr, run.returncode
        except subprocess.TimeoutExpired:
            out, code = "", -1
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(originals[file])
        built = re.search(r"\.swift:\d+:\d+: error:", out) is None
        failed = sorted(set(re.findall(r"✘ Test (\w+)\((?:_:)?\)", out)))
        verdict = "not built" if not built else ("killed (the tests did not end in 400 s)" if code == -1 else ("SURVIVED" if code == 0 else ("killed" if failed else "killed (the test process stopped)")))
        rows.append((name, verdict, what, os.path.basename(file), " ".join(failed)))
        print(name, verdict, " ".join(failed), flush=True)
finally:
    for f, text in originals.items():
        io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(text)
with io.open(OUT, "w", encoding="utf-8") as f:
    f.write("mutant\tverdict\twhat\tfile\ttests that failed\n")
    for row in rows:
        f.write("\t".join(row) + "\n")
print("restored; written", OUT)
