# The mutants of step STB-02.1 (`Simplex.resolved`, the table of specification v0.2 §4.2), in a
# clone of the package (never in the repository):
#   python3 -I stb02.1-mutants.py <clone> <out.tsv> [name ...]
#
# Each mutant changes one place of the function: a row of the table that returns the other
# answer, a counter that is not summed, a warning that does not say what the table asks of it.
# A mutant is applied, `UnscaledResolveTests` is run, and it is put back. Nothing else calls the
# function yet (STB-02.3 puts it into `solveReduced`), so no other test can see a mutant.
import os, re, subprocess, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
S = "Sources/ZTronLPSimplex/Simplex.swift"
TESTS = "UnscaledResolveTests"
LIMIT = 900

OPTIMAL = '''        case .optimal:
            warning = secondViolation.map {
                unrepairedWarning(
                    firstViolation,
                    secondRunEnded: "optimal, with a bound exceeded by \\($0.primal) and a reduced cost of the wrong "
                        + "sign by \\($0.dual) in its own answer")
            }
'''
LIMIT_CASE = '''        case .iterationLimit:
            warning = unrepairedWarning(firstViolation, secondRunEnded: "at its iteration limit")
'''
CUTOFF = '''        case .cutoff:
            warning = unrepairedWarning(firstViolation, secondRunEnded: "at its cutoff")
'''
CANCELLED = '''        case .stopped(.cancelled):
            warning = unrepairedWarning(firstViolation, secondRunEnded: "on a cancellation")
'''
DEADLINE = '''        case .stopped(.deadline):
            warning = unrepairedWarning(firstViolation, secondRunEnded: "at the deadline")
'''
FAILURE = '''        case .numericalFailure(let reason):
            warning = unrepairedWarning(firstViolation, secondRunEnded: "in a numerical failure: \\(reason)")
'''
INFEASIBLE = '''        case .infeasible:
            warning =
                certified
                ? nil
                : unverifiedClaimWarning(
                    firstViolation, claim: "infeasible", proof: "dual ray", check: "CompiledLP.farkasCheck")
'''
UNBOUNDED = '''        case .unbounded:
            warning =
                certified
                ? nil
                : unverifiedClaimWarning(
                    firstViolation, claim: "unbounded", proof: "primal ray", check: "CompiledLP.rayCheck")
'''
CHOICE = "        var outcome = warning == nil ? second : first\n"
ITERATIONS = "        outcome.iterations = first.iterations + second.iterations\n"
PHASE1 = "        outcome.phase1Iterations = first.phase1Iterations + second.phase1Iterations\n"
REFACTORIZATIONS = "        outcome.refactorizations = first.refactorizations + second.refactorizations\n"
WARNINGS = "        outcome.warnings = first.warnings + second.warnings\n"
UNREPAIRED_NUMBERS = '''(a bound exceeded by \\(remaining.primal), a "
            + "reduced cost of the wrong sign by \\(remaining.dual); that run ended \\(ending)): the problem is "
            + "ill-conditioned or badly scaled"
'''
UNVERIFIED_CLAIM = '''        "the run without scaling concluded \\"\\(claim)\\", but no \\(proof) proves it'''
UNVERIFIED_NUMBERS = '''            + "problem, with a bound exceeded by \\(remaining.primal) and a reduced cost of the wrong sign by "
            + "\\(remaining.dual) on the problem as given"
'''


def taken(case):
    """The case with its warning gone: the second answer is returned."""
    return case.split("\n", 1)[0] + "\n            warning = nil\n"


MUTANTS = [
    # Which answer comes back.
    ("R1", "an optimal second answer with a violation of its own is taken", OPTIMAL, taken(OPTIMAL)),
    ("R2", "a clean optimal second answer is not taken", OPTIMAL,
     '''        case .optimal:
            warning = unrepairedWarning(firstViolation, secondRunEnded: "optimal")
'''),
    ("R3", "a second run at its iteration limit is the answer", LIMIT_CASE, taken(LIMIT_CASE)),
    ("R4", "a second run at a cutoff is the answer", CUTOFF, taken(CUTOFF)),
    ("R5", "a cancelled second run is the answer", CANCELLED, taken(CANCELLED)),
    ("R6", "a second run stopped by the deadline is the answer", DEADLINE, taken(DEADLINE)),
    ("R7", "a second run that failed is the answer", FAILURE, taken(FAILURE)),
    ("R8", "an unproved infeasibility is the answer", INFEASIBLE, taken(INFEASIBLE)),
    ("R9", "a proved infeasibility is not taken", INFEASIBLE, INFEASIBLE.replace("certified\n                ? nil", "false\n                ? nil")),
    ("R10", "an unproved unboundedness is the answer", UNBOUNDED, taken(UNBOUNDED)),
    ("R11", "a proved unboundedness is not taken", UNBOUNDED, UNBOUNDED.replace("certified\n                ? nil", "false\n                ? nil")),
    ("R12", "the certificate of a claim is read the wrong way round", INFEASIBLE, INFEASIBLE.replace("certified\n", "!certified\n")),
    ("R13", "the two answers are swapped", CHOICE, "        var outcome = warning == nil ? first : second\n"),
    # The counters and the engines' warnings.
    ("C1", "the iterations of the first run are lost", ITERATIONS, "        outcome.iterations = second.iterations\n"),
    ("C2", "the iterations of the second run are lost", ITERATIONS, "        outcome.iterations = first.iterations\n"),
    ("C3", "the phase 1 iterations are those of the answer returned", PHASE1, ""),
    ("C4", "the refactorizations are those of the answer returned", REFACTORIZATIONS, ""),
    ("C5", "the engines' warnings are those of the answer returned", WARNINGS, ""),
    ("C6", "the second run's warnings come first", WARNINGS, "        outcome.warnings = second.warnings + first.warnings\n"),
    # What the warnings say.
    ("W1", "the violation named beside a violated second answer is the second run's", OPTIMAL,
     OPTIMAL.replace("                    firstViolation,\n", "                    $0,\n")),
    ("W2", "the second run's own violation is not said", OPTIMAL,
     '''        case .optimal:
            warning = secondViolation.map { _ in
                unrepairedWarning(firstViolation, secondRunEnded: "optimal, with a violation in its own answer")
            }
'''),
    ("W3", "the reason of the second run's failure is not said", FAILURE,
     FAILURE.replace('"in a numerical failure: \\(reason)"', '"in a numerical failure"').replace("(let reason)", "")),
    ("W4", "the bound violation that remains is not named", UNREPAIRED_NUMBERS,
     UNREPAIRED_NUMBERS.replace("(a bound exceeded by \\(remaining.primal), a ", "(a bound exceeded, a ")),
    ("W5", "the reduced cost that remains is not named", UNREPAIRED_NUMBERS,
     UNREPAIRED_NUMBERS.replace("wrong sign by \\(remaining.dual); that", "wrong sign; that")),
    ("W6", "the warning of a kept answer does not say ill-conditioned", UNREPAIRED_NUMBERS,
     UNREPAIRED_NUMBERS.replace("ill-conditioned or badly scaled", "badly scaled")),
    ("W7", "the unverified claim is not named", UNVERIFIED_CLAIM,
     '''        "the run without scaling made a claim, but no \\(proof) proves it'''),
    ("W8", "an unproved infeasibility is called unbounded", INFEASIBLE,
     INFEASIBLE.replace('claim: "infeasible"', 'claim: "unbounded"')),
    ("W9", "an unproved unboundedness is called infeasible", UNBOUNDED,
     UNBOUNDED.replace('claim: "unbounded"', 'claim: "infeasible"')),
    ("W10", "the violation left beside an unverified claim is not named", UNVERIFIED_NUMBERS,
     '''            + "problem, with a violation on the problem as given"
'''),
]


def run():
    result = subprocess.run(
        ["swift", "test", "--filter", TESTS], cwd=ROOT, capture_output=True, text=True, timeout=LIMIT)
    text = result.stdout + result.stderr
    failed = sorted(set(re.findall(r"✘ Test (\w+)\(", text)))
    built = "error:" not in text or "Test run" in text
    return result.returncode, failed, built


def main():
    path = os.path.join(ROOT, S)
    original = open(path, encoding="utf-8").read()
    rows = []
    code, failed, built = run()
    rows.append(("baseline", "the function as built", "GREEN" if code == 0 and not failed else "RED", ",".join(failed)))
    print(rows[-1], flush=True)
    if rows[-1][2] != "GREEN":
        sys.exit("the baseline is not green")
    try:
        for name, what, old, new in MUTANTS:
            if ONLY and name not in ONLY:
                continue
            assert original.count(old) == 1, (name, original.count(old))
            assert old != new, name
            open(path, "w", encoding="utf-8").write(original.replace(old, new))
            code, failed, built = run()
            if not built:
                verdict = "DOES NOT BUILD"
            elif code != 0 and failed:
                verdict = "KILLED"
            else:
                verdict = "SURVIVES"
            rows.append((name, what, verdict, ",".join(failed)))
            print(rows[-1], flush=True)
    finally:
        open(path, "w", encoding="utf-8").write(original)
    with open(OUT, "w", encoding="utf-8") as out:
        out.write("mutant\twhat it changes\tverdict\ttests that fail\n")
        for row in rows:
            out.write("\t".join(row) + "\n")


main()
