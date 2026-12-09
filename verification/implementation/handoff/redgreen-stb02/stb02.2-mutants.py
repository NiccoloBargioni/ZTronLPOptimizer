# The mutants of step STB-02.2 (`Simplex.secondRun` and its call in `Simplex.solveReduced`;
# specification v0.2 §4.2), in a clone of the package (never in the repository):
#   python3 -I stb02.2-mutants.py <clone> <out.tsv> [name ...]
#
# The step moves the run without scaling out of `solveReduced` and changes no answer, so the
# mutants are the ways the move could have changed one. Each changes one place: the function
# (R: which engine, from which basis, under which gate, with which hook; C: the counters and
# the engines' warnings) or the call (P: what the solve hands in). A mutant is applied, the
# suites of the group are run, and it is put back. A mutant those suites do not see is run
# again against the whole simplex target.
#
# P4 (the solve hands in a gate of its own) survived the first two runs of this table and was
# reported as seen by no test. The owner asked for a test case of that; the test,
# `theTimeLimitOfASolveHoldsForItsSecondRun`, kills it (stb02.2-deadline-red-run.txt). P7 was
# added with it: a new gate made with the solve's deadline, which is equivalent.
import os, re, subprocess, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
S = "Sources/ZTronLPSimplex/Simplex.swift"
TESTS = "SecondRunTests|ScalingOptimalityTests|UnscaledResolveTests|NearMissTests|KeptAnswerTests"
TARGET = "ZTronLPSimplexTests"
LIMIT = 1200

UNSCALED = "        let unscaled = Scaler.scale(reduced, mode: .none)\n"
ENGINE = "        var engine = self.engine(on: unscaled, given: reduced, context: context, sink: sink)\n"
HOOK = "        engine.faults = faults\n"
RUN = '''        var second = try await engine.run(
            method: method, warmStart: .basis(first.basis), cutoff: nil, iterationLimit: nil, gate: &gate)
'''
ITERATIONS = "        second.iterations += first.iterations\n"
PHASE1 = "        second.phase1Iterations += first.phase1Iterations\n"
REFACTORIZATIONS = "        second.refactorizations += first.refactorizations\n"
WARNINGS = "        second.warnings = first.warnings + second.warnings\n"
RETURN = "        return second\n"
CALL = '''            outcome = try await secondRun(
                first: outcome, on: reduced, context: context, sink: sink, gate: &gate,
                faults: SimplexFaultInjection())
'''

MUTANTS = [
    # The function: which engine, from which basis, under which gate, with which hook.
    ("R1", "the hook is not set on the engine", HOOK, ""),
    ("R2", "the hook is set after the run", HOOK + RUN, RUN + HOOK),
    ("R3", "what comes back is the first answer", RETURN, "        return first\n"),
    ("R4", "the run starts from scratch, not from the basis reached", RUN,
     RUN.replace("warmStart: .basis(first.basis)", "warmStart: .none")),
    ("R5", "the engine is made on a scaled copy", UNSCALED,
     "        let unscaled = Scaler.scale(reduced, mode: scaling)\n"),
    ("R6", "the run uses the other method", RUN,
     RUN.replace("method: method,", "method: method == .dual ? .primal : .dual,")),
    ("R7", "the run has a gate of its own", RUN,
     "        var own = WorkGate(deadline: .none)\n" + RUN.replace("gate: &gate", "gate: &own")),
    ("R8", "the engine has no sink", ENGINE, ENGINE.replace("sink: sink", "sink: nil")),
    ("R9", "the engine has a context of its own", ENGINE, ENGINE.replace("context: context", "context: SolveContext()")),
    ("R10", "the engine's problem before scaling is its own copy (S8 of STB-01.3, equivalent)", ENGINE,
     ENGINE.replace("given: reduced", "given: unscaled")),
    # The counters and the engines' warnings.
    ("C1", "the iterations of the first run are lost", ITERATIONS, ""),
    ("C2", "the phase 1 iterations of the first run are lost", PHASE1, ""),
    ("C3", "the refactorizations of the first run are lost", REFACTORIZATIONS, ""),
    ("C4", "the iterations of the first run are counted twice", ITERATIONS,
     "        second.iterations += 2 * first.iterations\n"),
    ("C5", "the warnings of the first engine are lost", WARNINGS, ""),
    ("C6", "the warnings of the second engine come first", WARNINGS,
     "        second.warnings = second.warnings + first.warnings\n"),
    ("C7", "the warnings of the second engine are lost", WARNINGS, "        second.warnings = first.warnings\n"),
    # The call: what the solve hands in.
    ("P1", "the solve makes no second run", CALL, ""),
    ("P2", "the solve hands in its scaled copy", CALL, CALL.replace("on: reduced", "on: scaled")),
    ("P3", "the solve hands in a fault", CALL,
     CALL.replace(
         "faults: SimplexFaultInjection())",
         "faults: { var f = SimplexFaultInjection(); f.failingResidualChecks = 3; return f }())")),
    ("P4", "the solve hands in a gate of its own", CALL,
     "            var own = WorkGate(deadline: .none)\n" + CALL.replace("gate: &gate", "gate: &own")),
    ("P7", "the solve hands in a new gate made with the solve's deadline (equivalent: the deadline is what the run needs of it)", CALL,
     "            var own = WorkGate(deadline: deadline)\n" + CALL.replace("gate: &gate", "gate: &own")),
    ("P5", "the solve hands in no sink", CALL, CALL.replace("sink: sink", "sink: nil")),
    ("P6", "the solve hands in a context of its own", CALL, CALL.replace("context: context", "context: SolveContext()")),
]


def run(tests):
    result = subprocess.run(
        ["swift", "test", "--filter", tests], cwd=ROOT, capture_output=True, text=True, timeout=LIMIT)
    text = result.stdout + result.stderr
    failed = sorted(set(re.findall(r"✘ Test (\w+)\(", text)))
    built = "Test run" in text
    return result.returncode, failed, built


def verdict(code, failed, built):
    if not built:
        return "DOES NOT BUILD"
    return "KILLED" if code != 0 and failed else "SURVIVES"


def main():
    path = os.path.join(ROOT, S)
    original = open(path, encoding="utf-8").read()
    for name, what, old, new in MUTANTS:
        assert original.count(old) == 1, (name, original.count(old))
        assert old != new, name
    rows = []
    for tests, label in ((TESTS, "the suites of the group"), (TARGET, "the whole simplex target")):
        code, failed, built = run(tests)
        rows.append(("baseline", "the code as built, " + label, "GREEN" if code == 0 and not failed else "RED",
                     ",".join(failed), ""))
        print(rows[-1], flush=True)
        if rows[-1][2] != "GREEN":
            sys.exit("the baseline is not green")
    try:
        for name, what, old, new in MUTANTS:
            if ONLY and name not in ONLY:
                continue
            open(path, "w", encoding="utf-8").write(original.replace(old, new))
            try:
                code, failed, built = run(TESTS)
                first = verdict(code, failed, built)
                whole = ""
                if first == "SURVIVES":
                    code, seen, built = run(TARGET)
                    whole = verdict(code, seen, built) + (": " + ",".join(seen) if seen else "")
            finally:
                open(path, "w", encoding="utf-8").write(original)
            rows.append((name, what, first, ",".join(failed), whole))
            print(rows[-1], flush=True)
    finally:
        open(path, "w", encoding="utf-8").write(original)
    with open(OUT, "w", encoding="utf-8") as out:
        out.write("mutant\twhat it changes\tverdict\ttests of the group that fail\tthe whole simplex target\n")
        for row in rows:
            out.write("\t".join(row) + "\n")


main()
