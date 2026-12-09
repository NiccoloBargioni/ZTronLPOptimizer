# Mutation run for STB-01.3 (2026-12-05): each mutant of the engine's check and of the places
# that set `given` must be killed by `swift test --filter UnboundedClaimTests`, except those
# marked as expected to survive, with the reason. The sources are restored whatever happens.
# Brought to the code as it is after the step's review: the mutants the review named (H, B) and
# those of its fixes (P, U) are at the end; stb01.3-mutants.before.tsv is the run before the
# review, stb01.3-review-mutants.before.tsv the review's mutants on the tests of that time.
# Run: python3 -I verification/implementation/handoff/redgreen-stb01/stb01.3-mutants.py [package root [output [names]]]
# (a clone of the package may be given, so that the checkout stays free for other runs; `names`
# is a comma-separated list of mutants to run alone). A mutant that stops the test process with
# "Fatal error: Index out of range" is killed, not unbuilt: only a compiler's error line counts.
import io, os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(HERE))))
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "stb01.3-mutants.tsv")
ONLY = set(sys.argv[3].split(",")) if len(sys.argv) > 3 else None
D = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
S = "Sources/ZTronLPSimplex/Simplex.swift"
E = "Sources/ZTronLPSimplex/SimplexEngine.swift"
HOOK = "        if faults.rejectedRays > 0 {\n            faults.rejectedRays -= 1\n            return false\n        }\n"
RAY = "        guard outcome.isUnbounded, var ray = outcome.primalRay else { return false }\n"
SHAPE = "        let problem = problemAsGiven()\n        guard problem.n == n, problem.m == m else { return false }\n"
CHECK = "return problem.rayCheck(ray, tolerance: config.tolerances.dualFeasibility) == nil"
MUTANTS = [
    # --- problemAsGiven
    ("G1", D, "the problem is always the engine's own copy", "let base = before ?? lp", "let base = lp", ""),
    ("G2", D, "the bounds the engine holds are not carried",
     "guard !modifiedColumns.isEmpty, base.n == n, base.m == m else { return base }", "if base.n >= 0 { return base }", ""),
    ("G3", D, "the bounds are carried onto a problem of another shape",
     "guard !modifiedColumns.isEmpty, base.n == n, base.m == m else { return base }",
     "guard !modifiedColumns.isEmpty else { return base }", ""),
    ("G4", D, "the bounds are carried without the scale factors",
     "let scaling = before == nil ? nil : lp.scaling", "let scaling: Scaling? = nil", ""),
    ("G5", D, "the scale factors are applied in the engine's own space too",
     "let scaling = before == nil ? nil : lp.scaling", "let scaling = lp.scaling", ""),
    ("G6", D, "a column's lower bound divided by its factor", "xl[j] = trueLower[j] * factor", "xl[j] = trueLower[j] / factor", ""),
    ("G7", D, "a column's upper bound divided by its factor", "xu[j] = trueUpper[j] * factor", "xu[j] = trueUpper[j] / factor", ""),
    ("G8", D, "a row's lower bound multiplied by its factor", "rl[j - n] = trueLower[j] / factor", "rl[j - n] = trueLower[j] * factor", ""),
    ("G9", D, "a row's upper bound multiplied by its factor", "ru[j - n] = trueUpper[j] / factor", "ru[j - n] = trueUpper[j] * factor", ""),
    ("G10", D, "a row's bounds are not carried", "rowsChanged = true", "rowsChanged = false", ""),
    ("G11", D, "a column's lower bound is its upper one", "xl[j] = trueLower[j] * factor", "xl[j] = trueUpper[j] * factor", ""),
    ("G12", D, "a row's lower bound stays the problem's", "rl[j - n] = trueLower[j] / factor", "rl[j - n] = base.rl[j - n]", ""),
    ("G13", D, "a column's upper bound stays the problem's", "xu[j] = trueUpper[j] * factor", "xu[j] = base.xu[j]", ""),
    ("G14", D, "the first row's logical is read as a column", "            if j < n {\n                let factor = scaling?.columns[j] ?? 1",
     "            if j <= n {\n                let factor = scaling?.columns[j] ?? 1", ""),
    # --- unboundedIsVerified
    ("V1", D, "one rejection asked for rejects nothing", "if faults.rejectedRays > 0 {", "if faults.rejectedRays > 1 {", ""),
    ("V2", D, "a rejection is not used up", "faults.rejectedRays -= 1", "faults.rejectedRays -= 0", ""),
    ("V3", D, "a rejected check answers true", "faults.rejectedRays -= 1\n            return false", "faults.rejectedRays -= 1\n            return true", ""),
    ("V4", D, "an outcome with no ray is verified", "guard outcome.isUnbounded, var ray = outcome.primalRay else { return false }",
     "guard outcome.isUnbounded, var ray = outcome.primalRay else { return true }", ""),
    ("V5", D, "the rows of the problem are not counted", "guard problem.n == n, problem.m == m else { return false }",
     "guard problem.n == n else { return false }", ""),
    ("V6", D, "the columns of the problem are not counted", "guard problem.n == n, problem.m == m else { return false }",
     "guard problem.m == m else { return false }", ""),
    ("V7", D, "the ray is multiplied by the factors, not divided", "ray = scaling.scalePrimal(ray)", "ray = scaling.unscalePrimal(ray)", ""),
    ("V8", D, "the ray is never taken into the engine's space", "ray = scaling.scalePrimal(ray)", "_ = scaling", ""),
    ("V9", D, "the ray is taken into the engine's space with a given too", "if problemBeforeScaling == nil, let scaling = lp.scaling {", "if let scaling = lp.scaling {", ""),
    ("V10", D, "the ray is taken into the engine's space only with a given", "if problemBeforeScaling == nil, let scaling = lp.scaling {", "if problemBeforeScaling != nil, let scaling = lp.scaling {", ""),
    ("V11", D, "the primal tolerance is used", CHECK, CHECK.replace("dualFeasibility", "primalFeasibility"), ""),
    ("V12", D, "the default tolerance is used", CHECK, "return problem.rayCheck(ray) == nil", ""),
    ("V13", D, "no tolerance is used", CHECK, CHECK.replace("config.tolerances.dualFeasibility", "0"), ""),
    ("V14", D, "the verdict is inverted", CHECK, CHECK.replace("== nil", "!= nil"), ""),
    ("V15", D, "any excess of 0 passes", CHECK, CHECK.replace("== nil", "?? 0 <= 0").replace("return problem", "return (problem").replace("dualFeasibility)", "dualFeasibility))"), ""),
    # --- where `given` is set
    ("S1", S, "makeEngine keeps no problem before scaling", "if lp.scaling == nil { engine.given = relaxed }", "if lp.scaling != nil { engine.given = nil }", ""),
    ("S2", S, "makeEngine keeps a problem that arrived scaled", "if lp.scaling == nil { engine.given = relaxed }", "engine.given = relaxed", ""),
    ("S3", S, "makeEngine keeps the scaled copy", "if lp.scaling == nil { engine.given = relaxed }", "if lp.scaling == nil { engine.given = working }", ""),
    ("S4", S, "makeEngine keeps the integer columns", "if lp.scaling == nil { engine.given = relaxed }", "if lp.scaling == nil { engine.given = lp }", ""),
    ("S5", S, "the engine of a whole solve keeps nothing", "        engine.given = given.scaling == nil ? given : nil\n", "        engine.given = nil\n", ""),
    ("S6", S, "the engine of a whole solve keeps the scaled copy", "        engine.given = given.scaling == nil ? given : nil\n", "        engine.given = working\n", ""),
    ("S7", S, "solveReduced hands its first engine the scaled copy as given",
     "var engine = self.engine(on: scaled, given: reduced, context: context, sink: sink)",
     "var engine = self.engine(on: scaled, given: scaled, context: context, sink: sink)",
     "not observable in this step: the engine is local to solveReduced and nothing asks its check before STB-01.4 calls it in run"),
    ("S8", S, "solveReduced hands its second engine the scaled copy as given",
     "var second = self.engine(on: unscaled, given: reduced, context: context, sink: sink)",
     "var second = self.engine(on: unscaled, given: unscaled, context: context, sink: sink)",
     "not observable in this step, as S7"),
    # --- named by the review of the step (findings 4 and 5)
    ("H1", D, "the ray is asked for before the hook", HOOK + RAY + SHAPE, RAY + HOOK + SHAPE, ""),
    ("H2", D, "the shape is asked for before the hook", HOOK + RAY + SHAPE, SHAPE + HOOK + RAY, ""),
    ("B1", S, "the engine of a whole solve has no budget",
     "        engine.budget = ConcurrencyBudget(threads: context.resolvedThreads)\n        engine.eventSink = sink\n        return engine\n",
     "        engine.eventSink = sink\n        return engine\n", ""),
    ("B2", S, "the engine of a whole solve has no event sink", "        engine.eventSink = sink\n        return engine\n", "        return engine\n", ""),
    ("B3", S, "the engine of a whole solve has one thread", "        engine.threads = context.resolvedThreads\n        engine.budget", "        engine.budget", ""),
    ("B4", S, "the engine of a whole solve has no kernel provider",
     "        engine.kernelProvider = context.candidateKernels\n        engine.threads = context.resolvedThreads\n        engine.budget",
     "        engine.threads = context.resolvedThreads\n        engine.budget", ""),
    ("B5", S, "the engine of a whole solve keeps Metal off",
     "        engine.given = given.scaling == nil ? given : nil\n        engine.metalPolicy = context.metal\n",
     "        engine.given = given.scaling == nil ? given : nil\n", ""),
    # --- the fixes of the review (findings 1 and 6)
    ("P1", D, "a given with scale factors of its own is read", "guard let given, given.scaling == nil else { return nil }", "guard let given else { return nil }", ""),
    ("P2", S, "the engine of a whole solve keeps a problem that arrived scaled",
     "        engine.given = given.scaling == nil ? given : nil\n", "        engine.given = given\n", ""),
    ("P3", D, "only a given with scale factors of its own is read", "guard let given, given.scaling == nil else { return nil }",
     "guard let given, given.scaling != nil else { return nil }", ""),
    ("U1", D, "the status of the outcome is not asked", RAY, "        guard var ray = outcome.primalRay else { return false }\n", ""),
    ("U2", E, "an outcome that is not unbounded keeps the ray left behind", "var primalRay = status == .unbounded ? lastPrimalRay : nil", "var primalRay = lastPrimalRay", ""),
    ("U3", E, "an unbounded outcome has no ray", "var primalRay = status == .unbounded ? lastPrimalRay : nil", "var primalRay = status != .unbounded ? lastPrimalRay : nil", ""),
]
originals = {f: io.open(os.path.join(ROOT, f), encoding="utf-8").read() for f in (D, S, E)}
rows = []
try:
    for name, file, what, old, new, expected in MUTANTS:
        if ONLY and name not in ONLY: continue
        original = originals[file]
        assert original.count(old) == 1, (name, original.count(old))
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(original.replace(old, new))
        run = subprocess.run(["swift", "test", "--filter", "UnboundedClaimTests"], cwd=ROOT, capture_output=True, text=True)
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(original)
        text = run.stdout + run.stderr
        built = re.search(r"\.swift:\d+:\d+: error:", text) is None
        failed = sorted(set(re.findall(r"✘ Test (\w+)\((?:_:)?\)", text)))
        if not built: verdict = "not built"
        elif run.returncode == 0: verdict = "SURVIVED"
        elif failed: verdict = "killed"
        else: verdict = "killed (the test process stopped)"
        rows.append((name, verdict, what, os.path.basename(file), old.replace("\n", "\\n"), new.replace("\n", "\\n"), " ".join(failed), expected))
        print(name, verdict, " ".join(failed), ("| expected to survive: " + expected) if expected else "", flush=True)
finally:
    for f, text in originals.items():
        io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(text)
with io.open(OUT, "w", encoding="utf-8") as f:
    f.write("mutant\tverdict\twhat\tfile\tcode\tmutated to\ttests that failed\texpected to survive because\n")
    for row in rows:
        f.write("\t".join(row) + "\n")
print("restored; written", OUT)
