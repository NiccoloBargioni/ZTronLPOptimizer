# The mutants of step STB-02.1 after the limit (`Simplex.resolved`, `Simplex.isNear`,
# `Simplex.nearMissFactor`; specification v0.2 §4.2), in a clone of the package (never in the
# repository):
#   python3 -I stb02.1-limit-mutants.py <clone> <out.tsv> [name ...]
#
# Each mutant changes one place: which answer comes back (T), what a failure made by the table
# still claims (F), the counters and the engines' warnings (C), what the warnings say (W), the
# limit itself (N). A mutant is applied, the three suites of the step are run, and it is put
# back. Nothing else calls the functions yet (STB-02.3 puts them into `solveReduced`), so no
# other test can see a mutant. The table before the limit had its own run: stb02.1-mutants.py.
import os, re, subprocess, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
S = "Sources/ZTronLPSimplex/Simplex.swift"
U = "Sources/ZTronLPSimplex/Simplex+UnscaledCheck.swift"
TESTS = "UnscaledResolveTests|NearMissTests|KeptAnswerTests"
LIMIT = 900

NO_ANSWER = '''            firstIsNear
                ? .first(unrepairedWarning(firstViolation, secondRunEnded: ending))
'''
CERTIFIED = "            if certified { return .second(nil) }\n"
CLAIM = "            return firstIsNear ? .first(text) : .failure(reason: reason, warning: text)\n"
VIOLATED_NEAR_FIRST = '''                if firstIsNear {
                    returned = .first(
                        unrepairedWarning(
                            firstViolation,
'''
SECOND_NEAR = "                } else if secondIsNear {\n"
BOTH_FAR = "                    returned = .failure(reason: noAnswerHolds, warning: noAnswerHoldsWarning(firstViolation, own))\n"
CLEAN = '''            } else {
                returned = .second(nil)
            }
'''
OWN_ENDING = '''                            secondRunEnded: "optimal, with a bound exceeded by \\(own.primal) and a reduced cost of the "
                                + "wrong sign by \\(own.dual) in its own answer"))
'''
FAILED = '            returned = withoutAnAnswer("in a numerical failure: \\(reason)")\n'
INFEASIBLE = '''                "infeasible", proof: "dual ray", check: "CompiledLP.farkasCheck", withdrawn: uncertifiedInfeasibility)
'''
UNBOUNDED = '''            returned = claimed("unbounded", proof: "primal ray", check: "CompiledLP.rayCheck", withdrawn: unverifiedRay)
'''
STATUS = "            outcome.status = .numericalFailure(reason)\n"
PRIMAL = "            outcome.primalFeasible = false\n"
DUAL = "            outcome.dualFeasible = false\n"
BOUND = "            outcome.dualBound = nil\n"
PRIMAL_RAY = "            outcome.primalRay = nil\n"
DUAL_RAY = "            outcome.dualRay = nil\n"
ITERATIONS = "        outcome.iterations = first.iterations + second.iterations\n"
PHASE1 = "        outcome.phase1Iterations = first.phase1Iterations + second.phase1Iterations\n"
REFACTORIZATIONS = "        outcome.refactorizations = first.refactorizations + second.refactorizations\n"
WARNINGS = "        outcome.warnings = first.warnings + second.warnings\n"
NAMED = '''        "a bound exceeded by \\(violation.primal), a reduced cost of the wrong sign by \\(violation.dual)"
'''
UNREPAIRED = '''            + "given that solving again without scaling could not remove (\\(named(remaining)); that run ended "
            + "\\(ending)): the problem is ill-conditioned or badly scaled"
'''
SECOND_KEPT = '''            + "the problem as given (\\(named(remaining))); the scaled run's answer misses by more than "
            + "\\(nearMissFactor) times the tolerances (\\(named(first))) and is not returned: the problem is "
            + "ill-conditioned or badly scaled"
'''
NOT_KEPT = '''            + "times the tolerances (\\(named(first))), and the run without scaling, which was to repair it, ended "
            + "\\(ending)"
'''
NEITHER = '''            + "\\(nearMissFactor) times the tolerances (\\(named(first))), and so does the one of the run without "
            + "scaling (\\(named(second))); the problem is ill-conditioned or badly scaled, and its status is not "
'''
CLAIM_NAMED = '''            "the run without scaling concluded \\"\\(claim)\\", but no \\(proof) proves it on the problem as given "
'''
CLAIM_KEPT = '''                + "\\(named(first)) on the problem as given"
'''
CLAIM_NOT_KEPT = '''            + "\\(nearMissFactor) times the tolerances (\\(named(first))); the status of the problem is not established"
'''
FACTOR = "    package static let nearMissFactor = 10.0\n"
RELAX_PRIMAL = "        relaxed.primalFeasibility *= nearMissFactor\n"
RELAX_DUAL = "        relaxed.dualFeasibility *= nearMissFactor\n"
MEASURE = "        return unscaledViolation(of: outcome, on: lp, tolerances: relaxed) == nil\n"

MUTANTS = [
    # Which answer comes back.
    ("T1", S, "a clean optimal second answer is not taken", CLEAN,
     '''            } else {
                returned = .first(unrepairedWarning(firstViolation, secondRunEnded: "optimal"))
            }
'''),
    ("T2", S, "a near first answer is not kept beside a violated second one", VIOLATED_NEAR_FIRST,
     VIOLATED_NEAR_FIRST.replace("if firstIsNear {", "if firstIsNear && false {")),
    ("T3", S, "a first answer beyond the limit is kept beside a violated second one", VIOLATED_NEAR_FIRST,
     VIOLATED_NEAR_FIRST.replace("if firstIsNear {", "if firstIsNear || true {")),
    ("T4", S, "a violated second answer beyond the limit is taken", SECOND_NEAR, "                } else if secondIsNear || true {\n"),
    ("T5", S, "a near second answer is not taken where the first is beyond the limit", SECOND_NEAR,
     "                } else if secondIsNear && false {\n"),
    ("T6", S, "a first answer beyond the limit is kept where the second run left none", NO_ANSWER,
     NO_ANSWER.replace("firstIsNear\n", "firstIsNear || true\n")),
    ("T7", S, "a near first answer is not kept where the second run left none", NO_ANSWER,
     NO_ANSWER.replace("firstIsNear\n", "firstIsNear && false\n")),
    ("T8", S, "an unproved claim is the answer", CERTIFIED, "            if certified || true { return .second(nil) }\n"),
    ("T9", S, "a proved claim is not taken", CERTIFIED, "            if certified && false { return .second(nil) }\n"),
    ("T10", S, "the certificate of a claim is read the wrong way round", CERTIFIED,
     "            if !certified { return .second(nil) }\n"),
    ("T11", S, "a first answer beyond the limit is kept beside an unproved claim", CLAIM,
     CLAIM.replace("return firstIsNear ?", "return firstIsNear || true ?")),
    ("T12", S, "a near first answer is not kept beside an unproved claim", CLAIM,
     CLAIM.replace("return firstIsNear ?", "return firstIsNear && false ?")),
    ("T13", S, "an unproved infeasibility fails as an unverified ray", INFEASIBLE,
     INFEASIBLE.replace("withdrawn: uncertifiedInfeasibility", "withdrawn: unverifiedRay")),
    ("T14", S, "an unproved unboundedness fails as an uncertified infeasibility", UNBOUNDED,
     UNBOUNDED.replace("withdrawn: unverifiedRay", "withdrawn: uncertifiedInfeasibility")),
    ("T15", S, "two answers beyond the limit fail as an unverified ray", BOTH_FAR,
     BOTH_FAR.replace("reason: noAnswerHolds", "reason: unverifiedRay")),
    # What a failure made by the table still claims.
    ("F1", S, "a failure made by the table keeps the second run's status", STATUS, ""),
    ("F2", S, "a failure made by the table keeps the second run's primal feasibility", PRIMAL, ""),
    ("F3", S, "a failure made by the table keeps the second run's dual feasibility", DUAL, ""),
    ("F4", S, "a failure made by the table keeps the second run's bound", BOUND, ""),
    ("F5", S, "a failure made by the table keeps the second run's primal ray", PRIMAL_RAY, ""),
    ("F6", S, "a failure made by the table keeps the second run's dual ray", DUAL_RAY, ""),
    # The counters and the engines' warnings.
    ("C1", S, "the iterations of the first run are lost", ITERATIONS, "        outcome.iterations = second.iterations\n"),
    ("C2", S, "the iterations of the second run are lost", ITERATIONS, "        outcome.iterations = first.iterations\n"),
    ("C3", S, "the phase 1 iterations are those of the answer returned", PHASE1, ""),
    ("C4", S, "the refactorizations are those of the answer returned", REFACTORIZATIONS, ""),
    ("C5", S, "the engines' warnings are those of the answer returned", WARNINGS, ""),
    ("C6", S, "the second run's warnings come first", WARNINGS, "        outcome.warnings = second.warnings + first.warnings\n"),
    # What the warnings say.
    ("W1", S, "beside a near first answer the violation named as remaining is the second run's", VIOLATED_NEAR_FIRST,
     VIOLATED_NEAR_FIRST.replace("                            firstViolation,\n", "                            own,\n")),
    ("W2", S, "the second run's own violation is not said", OWN_ENDING,
     '''                            secondRunEnded: "optimal, with a violation in its own answer"))
'''),
    ("W3", S, "the reason of the second run's failure is not said", FAILED,
     '            returned = withoutAnAnswer("in a numerical failure" + (reason.isEmpty ? "" : ""))\n'),
    ("W4", S, "a violation is named by its bound alone", NAMED, '        "a bound exceeded by \\(violation.primal)"\n'),
    ("W5", S, "a violation is named by its reduced cost alone", NAMED,
     '        "a reduced cost of the wrong sign by \\(violation.dual)"\n'),
    ("W6", S, "the violation left in a kept first answer is not named", UNREPAIRED,
     UNREPAIRED.replace("could not remove (\\(named(remaining)); that run ended ", "could not remove (that run ended ")),
    ("W7", S, "the warning of a kept first answer does not say ill-conditioned", UNREPAIRED,
     UNREPAIRED.replace("ill-conditioned or badly scaled", "badly scaled")),
    ("W8", S, "the violation left in a kept second answer is not named", SECOND_KEPT,
     SECOND_KEPT.replace("the problem as given (\\(named(remaining))); the scaled", "the problem as given; the scaled")),
    ("W9", S, "beside a kept second answer the scaled answer's miss is not named", SECOND_KEPT,
     SECOND_KEPT.replace("times the tolerances (\\(named(first))) and is", "times the tolerances and is")),
    ("W10", S, "the warning of a kept second answer does not say ill-conditioned", SECOND_KEPT,
     SECOND_KEPT.replace("ill-conditioned or badly scaled", "badly scaled")),
    ("W11", S, "what an answer that is not kept missed by is not named", NOT_KEPT,
     NOT_KEPT.replace("times the tolerances (\\(named(first))), and the run", "times the tolerances, and the run")),
    ("W12", S, "how the second run ended is not said beside an answer that is not kept", NOT_KEPT,
     NOT_KEPT.replace('ended "\n            + "\\(ending)"', 'ended"\n            + (ending.isEmpty ? "" : "")')),
    ("W13", S, "where neither answer holds the scaled answer's miss is not named", NEITHER,
     NEITHER.replace("times the tolerances (\\(named(first))), and so", "times the tolerances, and so")),
    ("W14", S, "where neither answer holds the second answer's miss is not named", NEITHER,
     NEITHER.replace("scaling (\\(named(second))); the problem", "scaling; the problem")),
    ("W15", S, "the unverified claim is not named", CLAIM_NAMED,
     '''            "the run without scaling made a claim\\(claim.isEmpty ? "" : ""), but no \\(proof) proves it on the problem as given "
'''),
    ("W16", S, "an unproved infeasibility is called unbounded", INFEASIBLE, INFEASIBLE.replace('"infeasible", proof', '"unbounded", proof')),
    ("W17", S, "an unproved unboundedness is called infeasible", UNBOUNDED, UNBOUNDED.replace('claimed("unbounded"', 'claimed("infeasible"')),
    ("W18", S, "the violation left beside an unverified claim, the answer kept, is not named", CLAIM_KEPT,
     '''                + "a violation on the problem as given"
'''),
    ("W19", S, "what the scaled answer missed by beside an unverified claim, not kept, is not named", CLAIM_NOT_KEPT,
     '''            + "\\(nearMissFactor) times the tolerances; the status of the problem is not established"
'''),
    # The limit itself.
    ("N1", U, "the limit is 100 times the tolerances", FACTOR, "    package static let nearMissFactor = 100.0\n"),
    ("N2", U, "the limit is the tolerances themselves", FACTOR, "    package static let nearMissFactor = 1.0\n"),
    ("N3", U, "the limit is 9 times the tolerances", FACTOR, "    package static let nearMissFactor = 9.0\n"),
    ("N8", U, "the limit is 11 times the tolerances", FACTOR, "    package static let nearMissFactor = 11.0\n"),
    ("N4", U, "the primal tolerance is not relaxed", RELAX_PRIMAL, ""),
    ("N5", U, "the dual tolerance is not relaxed", RELAX_DUAL, ""),
    ("N6", U, "near is read the wrong way round", MEASURE,
     "        return unscaledViolation(of: outcome, on: lp, tolerances: relaxed) != nil\n"),
    ("N7", U, "the answer is measured at the tolerances themselves", MEASURE,
     "        return unscaledViolation(of: outcome, on: lp, tolerances: tolerances) == nil\n"),
]


def run():
    result = subprocess.run(
        ["swift", "test", "--filter", TESTS], cwd=ROOT, capture_output=True, text=True, timeout=LIMIT)
    text = result.stdout + result.stderr
    failed = sorted(set(re.findall(r"✘ Test (\w+)\(", text)))
    built = "Test run" in text
    return result.returncode, failed, built


def main():
    originals = {f: open(os.path.join(ROOT, f), encoding="utf-8").read() for f in (S, U)}
    for name, file, what, old, new in MUTANTS:
        assert originals[file].count(old) == 1, (name, originals[file].count(old))
        assert old != new, name
    rows = []
    code, failed, built = run()
    rows.append(("baseline", "the functions as built", "GREEN" if code == 0 and not failed else "RED", ",".join(failed)))
    print(rows[-1], flush=True)
    if rows[-1][2] != "GREEN":
        sys.exit("the baseline is not green")
    try:
        for name, file, what, old, new in MUTANTS:
            if ONLY and name not in ONLY:
                continue
            path = os.path.join(ROOT, file)
            open(path, "w", encoding="utf-8").write(originals[file].replace(old, new))
            try:
                code, failed, built = run()
            finally:
                open(path, "w", encoding="utf-8").write(originals[file])
            if not built:
                verdict = "DOES NOT BUILD"
            elif code != 0 and failed:
                verdict = "KILLED"
            else:
                verdict = "SURVIVES"
            rows.append((name, what, verdict, ",".join(failed)))
            print(rows[-1], flush=True)
    finally:
        for file, text in originals.items():
            open(os.path.join(ROOT, file), "w", encoding="utf-8").write(text)
    with open(OUT, "w", encoding="utf-8") as out:
        out.write("mutant\twhat it changes\tverdict\ttests that fail\n")
        for row in rows:
            out.write("\t".join(row) + "\n")


main()
