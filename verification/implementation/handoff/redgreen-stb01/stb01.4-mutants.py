# The mutants of step STB-01.4, on the step's code and tests, in a clone of the package
# (never in the repository): python3 -I stb01.4-mutants.py <clone> <out.tsv> [name ...]
#
# Each mutant changes one place of the code the step wrote or was told to change (a few change
# two lines that belong together), runs the tests and is put back. "killed" means a test failed;
# a mutant that is expected to survive says why. The list holds the step's own mutants and,
# after the review, the ones the review named (C3, S10, T1, T2, U1, R6d; R7 was the step's) and
# those of the fixes (X1 to X3, H1 to H3). The run on the step's snapshot of the review's
# mutants is stb01.4-review-mutants.before.py.
import io, os, re, subprocess, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
D = "Sources/ZTronLPSimplex/SimplexEngine+Driver.swift"
S = "Sources/ZTronLPSimplex/Simplex.swift"
I = "Sources/ZTronLPInteriorPoint/InteriorPoint.swift"
CLAIM = "UnboundedClaimTests|InfeasibilityCertificateGateTests|UnverifiedRootClaimTests"
GATE = CLAIM
LIMIT = 300

CHECK = "                if status == .unbounded,\n                    !unboundedIsVerified(makeOutcome(.unbounded, dualFeasible: false, primalFeasible: true)) {\n"
ONCE = "                    guard !repeated else { throw EngineFailure.numerical(Simplex.unverifiedRay) }\n"
REPEAT = "                    status = try await repeatUnbounded(method: deciding, cutoff: cutoff, cap: cap, gate: &gate)\n"
RAISE = "        tol.pivot = Self.unverifiedRayPivotFactor * entry.pivot\n"
WARN = "                + \"afresh, with a pivot tolerance of \\(tol.pivot)\")\n"
TAIL = "        try refactorize()\n        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n"
HEALTHY = "nothing a healthy model shows: "

MUTANTS = [
    # The loop of `run`.
    ("R1", D, CLAIM, "an unbounded claim is not checked", CHECK, CHECK.replace("if status == .unbounded,", "if status == .unbounded, false,"), ""),
    ("R2", D, CLAIM, "a claim is repeated as often as its ray fails", ONCE, "", ""),
    ("R3", D, CLAIM, "the first failed ray ends the run", ONCE, ONCE.replace("guard !repeated", "guard repeated"), ""),
    ("R4", D, CLAIM, "the repetition is not remembered", "                    repeated = true\n", "                    repeated = false\n", ""),
    ("R5", D, CLAIM, "a second failed ray is returned all the same", ONCE, "                    guard !repeated else { break }\n", ""),
    ("R6", D, CLAIM, "the other method repeats the claim", REPEAT, REPEAT.replace("method: deciding,", "method: deciding == .primal ? .dual : .primal,"), ""),
    ("R7", D, GATE, "after a second opinion the first method repeats the claim",
     "                    deciding = method == .primal ? .dual : .primal\n", "                    deciding = method\n",
     ""),
    ("R8", D, CLAIM, "the outcome that is checked carries no ray", CHECK, CHECK.replace("makeOutcome(.unbounded,", "makeOutcome(.optimal,"), ""),
    ("R9", D, CLAIM, "every status is checked as a claim", CHECK, CHECK.replace("if status == .unbounded,\n                    !unbounded", "if !unbounded"), ""),
    ("R10", D, GATE, "an unproved infeasibility is consulted on without end",
     "                    guard !consulted else {\n                        await warn(Simplex.uncertifiedInfeasibility)\n                        throw EngineFailure.numerical(Simplex.uncertifiedInfeasibility)\n                    }\n", "", ""),
    ("R11", D, GATE, "an unproved infeasibility ends the run at once",
     "                    guard !consulted else {", "                    guard consulted else {", ""),
    ("R12", D, GATE, "the consultation is not remembered", "                    consulted = true\n", "                    consulted = false\n", ""),
    # The second pass.
    ("P1", D, CLAIM, "the second pass has the first one's pivot tolerance", RAISE, "        tol.pivot = entry.pivot\n", ""),
    ("P2", D, CLAIM, "the pivot tolerance is raised a hundredfold", "    static var unverifiedRayPivotFactor: Double { 10 }\n", "    static var unverifiedRayPivotFactor: Double { 100 }\n", ""),
    ("P3", D, CLAIM, "the raised tolerance stays", "        defer { tol = entry }\n", "", ""),
    ("P4", D, CLAIM, "no refactorization before the second pass", "        try refactorize()\n        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n", "        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n", ""),
    ("P5", D, CLAIM, "the second pass is not announced", "        await warn(\n            \"the \\(method) method concluded that the problem is unbounded with a ray", "        if false { await warn(\"\") }\n        _ = (\n            \"the \\(method) method concluded that the problem is unbounded with a ray", ""),
    ("P6", D, CLAIM, "the second pass starts from the all-logical basis", "        try refactorize()\n        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n", "        installSlackBasis()\n        try refactorize()\n        return try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n", ""),
    ("P7", D, CLAIM, "a perturbation stays in place for the second pass", "        restoreTrueData()\n        lastPrimalRay = nil\n        consecutiveResidualFailures = 0\n", "        lastPrimalRay = nil\n        consecutiveResidualFailures = 0\n",
     HEALTHY + "the bounds are perturbed only after a stall of 1,000 iterations or by a strategy that asks for it, and an outcome is reported on the true bounds either way"),
    ("P8", D, CLAIM, "the first pass's ray is left behind", "        restoreTrueData()\n        lastPrimalRay = nil\n        consecutiveResidualFailures = 0\n", "        restoreTrueData()\n        consecutiveResidualFailures = 0\n",
     "equivalent today: the primal method sets the ray whenever it returns unbounded, and no other status carries one"),
    ("P9", D, CLAIM, "the safeguards' counters are not started afresh", "        consecutiveResidualFailures = 0\n        blandRemaining = 0\n        fragilePivots = 0\n        clearTaboo()\n        let entry = tol\n", "        let entry = tol\n",
     HEALTHY + "the counters matter to a run that spent fragile pivots, failed residual checks, was cycling or had rejected entering columns when it made the claim"),
    # The reason of the failure.
    ("M1", S, CLAIM, "the failure has another reason", "    package static let unverifiedRay = \"an unbounded ray could not be verified\"\n", "    package static let unverifiedRay = \"an unbounded ray was not verified\"\n", ""),
    # The engines of a whole solve and of the crossover.
    ("S7", S, CLAIM, "solveReduced hands its first engine the scaled copy as given", "var engine = self.engine(on: scaled, given: reduced, context: context, sink: sink)", "var engine = self.engine(on: scaled, given: scaled, context: context, sink: sink)", ""),
    ("S8", S, CLAIM, "solveReduced hands its second engine its own copy as given", "var second = self.engine(on: unscaled, given: reduced, context: context, sink: sink)", "var second = self.engine(on: unscaled, given: unscaled, context: context, sink: sink)",
     "equivalent: that copy is made with no scaling, its factors are all 1, and a copy with factors of 1 is the problem itself (k5_unit_factors, aCopyWithFactorsOfOneIsTheProblemItself)"),
    ("S9", S, CLAIM, "the engine of a whole solve keeps no problem before scaling", "        engine.given = given.scaling == nil ? given : nil\n", "        engine.given = nil\n", ""),
    ("C1", I, CLAIM, "the crossover hands its engine the scaled copy as given", "var engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)", "var engine = strategy.engine(on: scaled, given: scaled, context: context, sink: sink)", ""),
    ("C2", I, CLAIM, "the crossover's engine is made without a problem before scaling, as before the step",
     "        var engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)\n",
     "        var engine = SimplexEngine(lp: scaled, strategy: strategy, factorization: strategy.makeFactorization(rows: scaled.m))\n        engine.metalPolicy = context.metal\n        engine.kernelProvider = context.candidateKernels\n        engine.threads = context.resolvedThreads\n        engine.budget = ConcurrencyBudget(threads: context.resolvedThreads)\n        engine.eventSink = sink\n", ""),
    ("C3", I, CLAIM, "the crossover hands its engine the original problem as given", "var engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)", "var engine = strategy.engine(on: scaled, given: original, context: context, sink: sink)", ""),
    # Named by the review.
    ("S10", S, CLAIM, "solveReduced hands its first engine the original problem as given", "var engine = self.engine(on: scaled, given: reduced, context: context, sink: sink)", "var engine = self.engine(on: scaled, given: original, context: context, sink: sink)", ""),
    ("T1", D, CLAIM, "the pivot tolerance is put back before the second pass runs", WARN, WARN + "        tol = entry\n",
     "the tolerance acts on a pass that pivots, and no outcome the specification promises depends on which pivots it takes: the second pass of a healthy model makes the claim again without one (theRetryStartsWhereTheClaimWasMadeWithTheSameMethod), and where it pivots (aClaimMadeOnPerturbedBoundsIsRepeatedToo) it ends on a ray that holds with either tolerance; the tolerance is read from the warning, which is written from the engine's own after it is raised"),
    ("T2", D, CLAIM, "the pivot tolerance is put back only when the second pass returns",
     [("        defer { tol = entry }\n", ""), (TAIL, "        try refactorize()\n        let status = try await drive(method: method, cutoff: cutoff, cap: cap, gate: &gate)\n        tol = entry\n        return status\n")], None, ""),
    ("U1", D, CLAIM, "an unbounded that follows a second opinion is not checked", CHECK, CHECK.replace("if status == .unbounded,\n", "if status == .unbounded, !consulted,\n"), ""),
    ("R6d", D, CLAIM, "a claim is always repeated by the primal method", REPEAT, REPEAT.replace("method: deciding,", "method: .primal,"), ""),
    # The fix of the review's finding 2 (presolve's own proof) and the two hooks.
    ("X1", S, CLAIM, "a withdrawn claim discards presolve's proof, as before the fix", "        if let column = pre.unboundedColumn, outcome.primalFeasible || outcome.isUnbounded || withdrawn {", "        if let column = pre.unboundedColumn, outcome.primalFeasible || outcome.isUnbounded {", ""),
    ("X2", S, CLAIM, "every numerical failure leaves presolve's proof standing", "        let withdrawn = outcome.status == .numericalFailure(Self.unverifiedRay)\n", "        let withdrawn = !outcome.hasPrimalPoint\n", ""),
    ("X3", S, CLAIM, "the answer along presolve's column has no point", "                primal = pre.expandPrimal(outcome.x)\n", "", ""),
    ("H1", D, CLAIM, "the hook that reads an unbounded as infeasible is not used up", "                    faults.unboundedReadAsInfeasible -= 1\n", "                    faults.unboundedReadAsInfeasible -= 0\n", ""),
    ("H2", D, CLAIM, "the stop hook stops every second pass but the planted one", "        if faults.stopInsideUnboundedRetry { throw StopSignal.cancelled }\n", "        if !faults.stopInsideUnboundedRetry { throw StopSignal.cancelled }\n", ""),
    ("H3", D, CLAIM, "the planted stop comes before the tolerance is raised",
     [("        if faults.stopInsideUnboundedRetry { throw StopSignal.cancelled }\n", ""), ("        let entry = tol\n        tol.pivot = Self.unverifiedRayPivotFactor * entry.pivot\n        defer { tol = entry }\n", "        if faults.stopInsideUnboundedRetry { throw StopSignal.cancelled }\n        let entry = tol\n        tol.pivot = Self.unverifiedRayPivotFactor * entry.pivot\n        defer { tol = entry }\n")], None, ""),
]

def pairs(old, new):
    return old if isinstance(old, list) else [(old, new)]

files = sorted({m[1] for m in MUTANTS})
originals = {f: io.open(os.path.join(ROOT, f), encoding="utf-8").read() for f in files}
for name, file, _, _, old, new, _ in MUTANTS:
    for a, b in pairs(old, new):
        assert originals[file].count(a) == 1, (name, originals[file].count(a))
        assert a != b, name
rows = []
try:
    for name, file, tests, what, old, new, why in MUTANTS:
        if ONLY and name not in ONLY:
            continue
        original = originals[file]
        mutated = original
        for a, b in pairs(old, new):
            mutated = mutated.replace(a, b)
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(mutated)
        try:
            run = subprocess.run(["swift", "test", "--filter", tests], cwd=ROOT, capture_output=True, text=True, timeout=LIMIT)
            text, code = run.stdout + run.stderr, run.returncode
        except subprocess.TimeoutExpired as stopped:
            def read(part):
                return part.decode("utf-8", "replace") if isinstance(part, bytes) else (part or "")
            text, code = read(stopped.stdout) + read(stopped.stderr), -1
        io.open(os.path.join(ROOT, file), "w", encoding="utf-8").write(original)
        built = re.search(r"\.swift:\d+:\d+: error:", text) is None
        failed = sorted(set(re.findall(r"✘ Test (\w+)\((?:_:)?\)", text)))
        if not built:
            verdict = "not built"
        elif code == -1:
            verdict = "killed (the tests did not end in %d s)" % LIMIT
        elif code == 0:
            verdict = "SURVIVED"
        else:
            verdict = "killed" if failed else "killed (the test process stopped)"
        rows.append((name, verdict, what, os.path.basename(file), " ".join(failed), why))
        print(name, verdict, " ".join(failed), flush=True)
finally:
    for f, text in originals.items():
        io.open(os.path.join(ROOT, f), "w", encoding="utf-8").write(text)
with io.open(OUT, "w", encoding="utf-8") as f:
    f.write("mutant\tverdict\twhat\tfile\ttests that failed\texpected to survive because\n")
    for row in rows:
        f.write("\t".join(row) + "\n")
print("restored; written", OUT)
