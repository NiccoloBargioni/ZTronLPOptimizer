# The mutants of step STB-02.3 (the table of §4.2 inside `Simplex.secondRun`, through
# `Simplex.resolved(first:second:on:tolerances:)`; specification v0.2 §4.2), in a clone of the
# package (never in the repository):
#   python3 -I stb02.3-mutants.py <clone> <out.tsv> [name ...]
#
# The step measures both answers on the problem before scaling, checks the certificate of a
# claim there, asks the table and appends its warning. Each mutant changes one place: what is
# measured and at which tolerances (M), what certifies a claim (C), the problem that carries
# scale factors of its own (G), what `secondRun` does with the table's choice (R), and the
# run itself, which STB-02.2 moved and this step left (K: the mutants of that step's table
# that are lines of `secondRun`, run again on the code as it now is). A mutant is applied, the
# suites of the group are run, and it is put back. A mutant those suites do not see is run
# again against the whole simplex target.
import os, re, subprocess, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
S = "Sources/ZTronLPSimplex/Simplex.swift"
TESTS = ("ChosenAnswerTests|SecondRunTests|ScalingOptimalityTests|UnscaledResolveTests|NearMissTests"
         "|KeptAnswerTests|ScaledInputTests")
TARGET = "ZTronLPSimplexTests"
LIMIT = 1200

# --- the run (lines of STB-02.2 that this step left) ---
UNSCALED = "        let unscaled = Scaler.scale(reduced, mode: .none)\n"
ENGINE = "        var engine = self.engine(on: unscaled, given: reduced, context: context, sink: sink)\n"
HOOK = "        engine.faults = faults\n"
RUN = '''        let second = try await engine.run(
            method: method, warmStart: .basis(first.basis), cutoff: nil, iterationLimit: nil, gate: &gate)
'''
# --- what `secondRun` does with the choice ---
CHOICE = ("        var (outcome, warning) = Self.resolved(first: first, second: second, on: reduced, "
          "tolerances: tolerances)\n")
APPEND = "            outcome.warnings.append(warning)\n"
SEND = "            await sink?.warn(warning)\n"
# --- the problem that carries factors ---
GUARD = '''        guard reduced.scaling == nil else {
            var outcome = second
            outcome.iterations += first.iterations
            outcome.phase1Iterations += first.phase1Iterations
            outcome.refactorizations += first.refactorizations
            outcome.warnings = first.warnings + second.warnings
            return (outcome, nil)
        }
'''
# --- the measures ---
FIRST = "        let measured = unscaledViolation(of: first, on: reduced, tolerances: tolerances)\n"
FIRST_NEAR = "        let firstIsNear = measured == nil || isNear(first, on: reduced, tolerances: tolerances)\n"
SECOND = "            secondViolation = unscaledViolation(of: second, on: reduced, tolerances: tolerances)\n"
SECOND_NEAR = ("            secondIsNear = secondViolation != nil && isNear(second, on: reduced, "
               "tolerances: tolerances)\n")
HANDED = "firstViolation: measured ?? UnscaledViolation(primal: 0, dual: 0), firstIsNear: firstIsNear,"
# --- the certificates ---
FARKAS = "                if reduced.farkasCheck(ray).certifies {\n"
NEGATED = "                } else if reduced.farkasCheck(negated).certifies {\n"
WRITTEN = "                    second.dualRay = negated\n"
CROSSED = "                certified = reduced.firstCrossedBound(tolerance: tolerances.primalFeasibility) != nil\n"
RAY = "                certified = reduced.rayCheck(ray, tolerance: tolerances.dualFeasibility) == nil\n"

MUTANTS = [
    # What is measured, and at which tolerances.
    ("M1", "the first answer's violation is not handed on: the warning names zero", HANDED,
     "firstViolation: UnscaledViolation(primal: 0, dual: 0), firstIsNear: firstIsNear,"),
    ("M2", "the first answer is always near: no limit", FIRST_NEAR, "        let firstIsNear = true\n"),
    ("M3", "a first answer with a violation is never near", FIRST_NEAR, "        let firstIsNear = measured == nil\n"),
    ("M4", "the first answer's nearness is asked also where nothing is violated (equivalent: a clean answer is near, a2_clean_near)",
     FIRST_NEAR, "        let firstIsNear = isNear(first, on: reduced, tolerances: tolerances)\n"),
    ("M5", "the first answer is measured at the default tolerances", FIRST,
     FIRST.replace("tolerances: tolerances", "tolerances: .default")),
    ("M6", "the first answer's nearness is asked at the default tolerances", FIRST_NEAR,
     FIRST_NEAR.replace("tolerances: tolerances", "tolerances: .default")),
    ("M7", "the second answer is measured at the default tolerances", SECOND,
     SECOND.replace("tolerances: tolerances", "tolerances: .default")),
    ("M8", "the second answer's nearness is asked at the default tolerances", SECOND_NEAR,
     SECOND_NEAR.replace("tolerances: tolerances", "tolerances: .default")),
    ("M9", "the second answer is not measured: every optimum of the second run holds", SECOND, ""),
    ("M10", "the second answer's violation is the first answer's", SECOND, SECOND.replace("of: second", "of: first")),
    ("M11", "a second answer with a violation is always near", SECOND_NEAR,
     "            secondIsNear = secondViolation != nil\n"),
    ("M12", "a second answer with a violation is never near", SECOND_NEAR, ""),
    ("M13", "the second answer's nearness is the first answer's", SECOND_NEAR,
     SECOND_NEAR.replace("isNear(second", "isNear(first")),
    ("M14", "the first answer's nearness is the second answer's", FIRST_NEAR,
     FIRST_NEAR.replace("isNear(first", "isNear(second")),
    # What certifies a claim.
    ("C1", "an infeasible claim with a ray is certified whatever the ray", FARKAS, "                if true {\n"),
    ("C2", "the ray as given never certifies", FARKAS, "                if false {\n"),
    ("C3", "the negative of the ray is not tried", NEGATED, "                } else if false {\n"),
    ("C4", "the ray that certifies is not the one that comes back", WRITTEN, ""),
    ("C5", "the negative of the ray certifies unchecked", NEGATED, "                } else if true {\n"),
    ("C6", "a claim without a ray is never certified: the crossed bound is not read", CROSSED,
     "                certified = false\n"),
    ("C7", "a claim without a ray is always certified", CROSSED, "                certified = true\n"),
    ("C8", "the crossed bound is judged at the default tolerance", CROSSED,
     "                certified = reduced.firstCrossedBound() != nil\n"),
    ("C9", "an unbounded claim with a ray is certified whatever the ray", RAY, "                certified = true\n"),
    ("C10", "an unbounded claim is never certified", RAY, "                certified = false\n"),
    ("C11", "the ray is checked at the default tolerance", RAY,
     "                certified = reduced.rayCheck(ray) == nil\n"),
    ("C12", "the ray's check is read the wrong way round", RAY, RAY.replace("== nil", "!= nil")),
    ("C13", "the ray is checked at the primal feasibility tolerance", RAY,
     RAY.replace("tolerances.dualFeasibility", "tolerances.primalFeasibility")),
    # The problem that carries scale factors of its own.
    ("G1", "a problem that carries factors is measured like any other", GUARD, ""),
    ("G2", "only a problem that carries factors is measured", GUARD, GUARD.replace("== nil", "!= nil")),
    ("G3", "on a problem that carries factors the first answer comes back", GUARD,
     GUARD.replace("var outcome = second", "var outcome = first")),
    ("G4", "there, the iterations of the first run are lost", GUARD,
     GUARD.replace("            outcome.iterations += first.iterations\n", "")),
    ("G5", "there, the phase 1 iterations of the first run are lost", GUARD,
     GUARD.replace("            outcome.phase1Iterations += first.phase1Iterations\n", "")),
    ("G6", "there, the refactorizations of the first run are lost", GUARD,
     GUARD.replace("            outcome.refactorizations += first.refactorizations\n", "")),
    ("G7", "there, the warnings of the first engine are lost", GUARD,
     GUARD.replace("            outcome.warnings = first.warnings + second.warnings\n", "")),
    # What `secondRun` does with the choice.
    ("R1", "the table's warning is not in the outcome", APPEND, ""),
    ("R2", "the table's warning is not sent to the sink", SEND, ""),
    ("R3", "the table's warning comes before the engines'", APPEND,
     "            outcome.warnings.insert(warning, at: 0)\n"),
    ("R4", "the table is asked at the default tolerances", CHOICE,
     CHOICE.replace("tolerances: tolerances", "tolerances: .default")),
    ("R5", "the table is not asked: the second run's outcome comes back", CHOICE,
     "        var (outcome, warning): (SimplexOutcome, String?) = (second, nil)\n"),
    ("R6", "the two answers are handed in the wrong way round", CHOICE,
     CHOICE.replace("first: first, second: second", "first: second, second: first")),
    ("R7", "the answers are measured on the engine's copy", CHOICE, CHOICE.replace("on: reduced", "on: unscaled")),
    ("R8", "the iterations of the first run are counted twice", CHOICE,
     CHOICE + "        outcome.iterations += first.iterations\n"),
    ("R9", "the sink is sent every warning of the outcome again", SEND,
     "            for text in outcome.warnings { await sink?.warn(text) }\n"),
    ("R10", "the warnings of the first engine are added again", CHOICE,
     CHOICE + "        outcome.warnings = first.warnings + outcome.warnings\n"),
    # The run, as STB-02.2 left it.
    ("K1", "the hook is not set on the engine", HOOK, ""),
    ("K2", "the hook is set after the run", HOOK + RUN, RUN + HOOK),
    ("K4", "the run starts from scratch, not from the basis reached", RUN,
     RUN.replace("warmStart: .basis(first.basis)", "warmStart: .none")),
    ("K5", "the engine is made on a scaled copy", UNSCALED,
     "        let unscaled = Scaler.scale(reduced, mode: scaling)\n"),
    ("K6", "the run uses the other method", RUN,
     RUN.replace("method: method,", "method: method == .dual ? .primal : .dual,")),
    ("K7", "the run has a gate of its own", RUN,
     "        var own = WorkGate(deadline: .none)\n" + RUN.replace("gate: &gate", "gate: &own")),
    ("K8", "the engine has no sink", ENGINE, ENGINE.replace("sink: sink", "sink: nil")),
    ("K9", "the engine has a context of its own", ENGINE, ENGINE.replace("context: context", "context: SolveContext()")),
    ("K10", "the engine's problem before scaling is its own copy (S8 of STB-01.3, equivalent)", ENGINE,
     ENGINE.replace("given: reduced", "given: unscaled")),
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
