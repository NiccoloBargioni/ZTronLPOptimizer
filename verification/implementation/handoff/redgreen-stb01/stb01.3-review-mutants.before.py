# The mutants the review of STB-01.3 named, on the step's code and tests as snapshotted
# (refs/steps/STB-01.3), in a clone. Written once, to show that they survive.
import io, os, re, subprocess, sys
ROOT, OUT = sys.argv[1], sys.argv[2]
D = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
S = "Sources/ZTronLPSimplex/Simplex.swift"
HOOK = "        if faults.rejectedRays > 0 {\n            faults.rejectedRays -= 1\n            return false\n        }\n"
RAY = "        guard var ray = outcome.primalRay else { return false }\n"
SHAPE = "        let problem = problemAsGiven()\n        guard problem.n == n, problem.m == m else { return false }\n"
MUTANTS = [
    ("H1", D, "the ray is asked for before the hook", HOOK + RAY + SHAPE, RAY + HOOK + SHAPE),
    ("H2", D, "the shape is asked for before the hook", HOOK + RAY + SHAPE, SHAPE + HOOK + RAY),
    ("B1", S, "the engine of a whole solve has no budget", "        engine.budget = ConcurrencyBudget(threads: context.resolvedThreads)\n        engine.eventSink = sink\n        return engine\n", "        engine.eventSink = sink\n        return engine\n"),
    ("B2", S, "the engine of a whole solve has no event sink", "        engine.eventSink = sink\n        return engine\n", "        return engine\n"),
    ("B3", S, "the engine of a whole solve has one thread", "        engine.threads = context.resolvedThreads\n        engine.budget", "        engine.budget"),
    ("B4", S, "the engine of a whole solve has no kernel provider", "        engine.kernelProvider = context.candidateKernels\n        engine.threads = context.resolvedThreads\n        engine.budget", "        engine.threads = context.resolvedThreads\n        engine.budget"),
    ("B5", S, "the engine of a whole solve keeps Metal off", "        engine.given = given\n        engine.metalPolicy = context.metal\n", "        engine.given = given\n"),
]
originals = {f: io.open(os.path.join(ROOT, f), encoding="utf-8").read() for f in (D, S)}
rows = []
try:
    for name, file, what, old, new in MUTANTS:
        original = originals[file]
        assert original.count(old) == 1, (name, original.count(old))
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(original.replace(old, new))
        run = subprocess.run(["swift", "test", "--filter", "UnboundedClaimTests"], cwd=ROOT, capture_output=True, text=True)
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(original)
        text = run.stdout + run.stderr
        built = re.search(r"\.swift:\d+:\d+: error:", text) is None
        failed = sorted(set(re.findall(r"✘ Test (\w+)\((?:_:)?\)", text)))
        verdict = "not built" if not built else ("SURVIVED" if run.returncode == 0 else ("killed" if failed else "killed (the test process stopped)"))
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
