# The mutants of step STB-01.5 (caller tests), in a clone of the package (never in the
# repository): python3 -I stb01.5-mutants.py <clone> <out.tsv> [name ...]
#
# The step wrote tests and no engine code, so each mutant changes one place a caller of the
# engine reads an "unbounded" claim or its withdrawal: `nodeResult` and the probe of branch and
# bound, the ray and the point of `Simplex`'s public answer, the postsolve of a ray. A mutant is
# applied, the three test targets that can see it are run, and it is put back. The verdict says
# whether a test failed, and whether one that is older than the step did: "KILLED, by the step
# alone" is what the step's tests add.
import os, re, subprocess, sys

ROOT, OUT = sys.argv[1], sys.argv[2]
ONLY = set(sys.argv[3:])
N = "Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift"
S = "Sources/ZTronLPSimplex/Simplex.swift"
P = "Sources/ZTronLPCore/Model/Presolve.swift"
I = "Sources/ZTronLPInteriorPoint/InteriorPoint.swift"
B = "Sources/ZTronLPBranchAndBound/BranchAndBound.swift"
T = "Sources/ZTronLPBranchAndBound/TreeSearch.swift"
TESTS = "ZTronLPSimplexTests|ZTronLPBranchAndBoundTests|ZTronLPInteriorPointTests|PresolveTests|L5LimitRetryTests"
LIMIT = 900

# The tests the step wrote.
NEW = {
    "publicUnboundedAnswersCarryACheckedRay", "presolveChangesSomeOfTheFamily",
    "aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven", "aForcingRowCarriesNoRay",
    "theRuleDoesNotCarryOverFromWhatPresolveLeaves", "findingF5APublicRayIsNotCheckedOnTheProblemAsGiven",
    "findingF2AToleratedCrossingIsAnEnginesOwnClaim", "aPivotTheEngineTakesGivesTheOptimum",
    "findingAColumnThatMayNotEnterIsReadAsOptimality", "aNodeLPThatWithdrawsItsClaimIsALimit",
    "nodeResultReadsAWithdrawnClaimAsALimit", "theInteriorPointsNodeEngineHandsOverALimitToo",
    "aProbeOfAWithdrawnClaimGivesNoBound", "aTrueClaimOfTheRootStands",
    "theInteriorPointAnswersTheUnboundedFamily",
    # After the closing review of the group.
    "theTestsOwnMeasuresRefuseWhatIsNoNumber", "aPresolveThatRunsHandsOnAProblemWithoutFactors",
    "findingF4AClaimMadeOnPerturbedBoundsHasNoFeasiblePoint", "withAPerturbationTheFamilysAnswersKeepTheirPoint",
    "findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees",
    "findingAScaledInputWithoutPresolveReturnsARayOfAnotherSpace", "theBranchingModelHasItsOptimum",
    "aNodeLPThatKeepsWithdrawingItsClaimEndsTheSearchAsAFailure",
    "findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn",
    "onTheReviewsModelTheInteriorPointAnswersUnbounded",
}

LIMIT_CASE = "    case .iterationLimit, .numericalFailure: result = .limit\n"
PROBE_CASE = "    case .unbounded, .numericalFailure: bound = nil\n"
MAPPED = "        var primalRay: [Double]? = outcome.primalRay.map { pre.expandPrimalRay($0) }\n"
SOLVED_RAY = "                ray[column] = pre.unboundedDirection\n"
POSTSOLVED_RAY = "            ray[column] = pre.unboundedDirection\n            primalRay = ray\n"
SOLVED_POINT = "                    base: SolveRecord(status: .unbounded, primal: x, seconds: secondsSince(started), warnings: warnings),\n"
POINT = "        if outcome.hasPrimalPoint, !uncertified {\n"
EXPAND = "        var full = [Double](repeating: 0, count: original.n)\n        for (k, origin) in columnOrigin.enumerated() { full[Int(origin)] = ray[k] }\n"

MUTANTS = [
    # Branch and bound.
    ("N1", N, "a node LP's numerical failure is read as the claim it withdrew", LIMIT_CASE,
     "    case .iterationLimit: result = .limit\n    case .numericalFailure: result = .unbounded\n"),
    ("N2", N, "a node LP's numerical failure is read as infeasible", LIMIT_CASE,
     "    case .iterationLimit: result = .limit\n    case .numericalFailure: result = .infeasible\n"),
    ("N3", N, "a probe whose LP fails numerically calls the child infeasible", PROBE_CASE,
     "    case .unbounded: bound = nil\n    case .numericalFailure: bound = .infinity\n"),
    ("N4", N, "a probe whose LP is unbounded calls the child infeasible", PROBE_CASE,
     "    case .numericalFailure: bound = nil\n    case .unbounded: bound = .infinity\n"),
    # The public answer of Simplex.
    ("S11", S, "the engine's ray is not mapped back to the problem as given", MAPPED,
     "        var primalRay: [Double]? = outcome.primalRay\n"),
    ("S12", S, "presolve's own ray points the other way (nothing left for an engine)", SOLVED_RAY,
     "                ray[column] = -pre.unboundedDirection\n"),
    ("S13", S, "presolve's own ray points the other way (after an engine's run)", POSTSOLVED_RAY,
     "            ray[column] = -pre.unboundedDirection\n            primalRay = ray\n"),
    ("S14", S, "presolve's own unbounded answer carries no point", SOLVED_POINT,
     SOLVED_POINT.replace("primal: x,", "primal: nil,")),
    ("S15", S, "an engine's unbounded answer carries no point", POINT,
     "        if outcome.hasPrimalPoint, !uncertified, !outcome.isUnbounded {\n"),
    # The postsolve of a ray.
    ("P1", P, "a removed column takes its value in a ray, as in a point", EXPAND,
     EXPAND.replace("[Double](repeating: 0, count: original.n)", "removedValue")),
    ("P2", P, "a ray's entries are not put back in their own columns", EXPAND,
     EXPAND.replace("full[Int(origin)] = ray[k]", "full[k] = ray[k]")),
    # The other callers (closing review of the group, finding 7e).
    ("I1", I, "presolve's own unbounded answer at the interior point is another status",
     "                    base: SolveRecord(status: .unbounded, primal: x, seconds: secondsSince(started), warnings: warnings),\n                    iterations: 0, finalMu: 0,",
     "                    base: SolveRecord(status: .infeasibleOrUnbounded, primal: x, seconds: secondsSince(started), warnings: warnings),\n                    iterations: 0, finalMu: 0,"),
    ("I2", I, "what the simplex decided after the interior point did not converge is not the answer",
     "            let (answer, note) = InteriorPoint.answer(forCrossover: finished.base)\n            var base = answer\n",
     "            let (answer, note) = InteriorPoint.answer(forCrossover: finished.base)\n            var base = answer\n            if base.status == .unbounded { base = SolveRecord(status: .infeasibleOrUnbounded) }\n"),
    ("B1", B, "an unbounded root is unbounded with integer columns and undecided without", "            if lp.hasIntegerColumns {\n                warnings.append(\"the LP relaxation is unbounded\")",
     "            if !lp.hasIntegerColumns {\n                warnings.append(\"the LP relaxation is unbounded\")"),
    ("B2", B, "a root LP that fails is called infeasible",
     "            return finished(.numericalFailure(\"the root LP did not finish within its iteration limit\"), root: rootAnalysis)\n",
     "            return finished(.infeasible, root: rootAnalysis)\n"),
    ("T1", T, "a node LP that fails three times is dropped",
     "                throw SearchFailure.iterationLimit(path: describe(node.changes))\n",
     "                return Expansion(children: [], iterations: result.iterations)\n"),
]


def run(command):
    try:
        done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=LIMIT)
        return done.returncode, done.stdout + done.stderr
    except subprocess.TimeoutExpired as late:
        return 124, (late.stdout or "") + (late.stderr or "")


def failed_tests(text):
    names = set()
    for line in text.splitlines():
        found = re.match(r"^✘ Test (\w+)\(", line)
        if found:
            names.add(found.group(1))
    return names


rows = []
for name, path, what, old, new in MUTANTS:
    if ONLY and name not in ONLY:
        continue
    full = os.path.join(ROOT, path)
    with open(full, encoding="utf-8") as handle:
        source = handle.read()
    if source.count(old) != 1:
        rows.append((name, f"NOT APPLIED ({source.count(old)} places)", what, os.path.basename(path), ""))
        continue
    with open(full, "w", encoding="utf-8") as handle:
        handle.write(source.replace(old, new))
    try:
        code, text = run(["swift", "build", "--build-tests"])
        if code != 0:
            verdict, names = "DID NOT BUILD", set()
        else:
            code, text = run(["swift", "test", "--skip-build", "--filter", TESTS])
            names = failed_tests(text)
            older = sorted(names - NEW)
            newer = sorted(names & NEW)
            if code == 124:
                verdict = "KILLED (the tests did not end)"
            elif not names and code == 0:
                verdict = "SURVIVED"
            elif not names:
                verdict = f"KILLED (exit {code}, no test named)"
            elif older:
                verdict = "KILLED, also by tests older than the step"
            else:
                verdict = "KILLED, by the step alone"
            crashed = "Fatal error" in text or "unexpected signal" in text
            names = [f"new: {', '.join(newer)}" if newer else "", f"older: {', '.join(older)}" if older else "",
                     "a test process crashed: its other tests did not report" if crashed else ""]
            names = [part for part in names if part]
        rows.append((name, verdict, what, os.path.basename(path), "; ".join(names)))
    finally:
        with open(full, "w", encoding="utf-8") as handle:
            handle.write(source)
    print(rows[-1][0], rows[-1][1], flush=True)

with open(OUT, "w", encoding="utf-8") as handle:
    handle.write("mutant\tverdict\twhat\tfile\ttests that failed\n")
    for row in rows:
        handle.write("\t".join(row) + "\n")
