# Amendment during STB-01.4 (2026-12-05), text only: no formula of §4.1 changes, and the retry is
# the row's ("refactorize(), pivot tolerance × 10, same method"). The orchestrator's; to be put to
# the owner with the step.
#
# 1. §4.1 said the second pass runs "with `Tolerances.refined` (pivot tolerance × 10)".
#    `Tolerances.refined` only lowers a tolerance, and `Tolerances.consistent`, which it ends with,
#    keeps the pivot tolerance at or below the feasibility tolerances: asked for ten times the
#    pivot tolerance it returns the one it was given
#    (`UnboundedClaimTests.tolerancesRefinedCannotRaiseThePivotTolerance`, a demonstration that
#    passes before and after the step). The sentence now says what the row says and what is
#    built: ten times the pivot tolerance, for that pass alone, set beside both functions. It
#    also says what the row's check asks for (no ray) and what the code does where the spec was
#    silent: a run makes one such pass, whichever of its methods made the claim.
# 2. Row STB-01.4 named mutants S7 and S8 of STB-01.3 for its second check. S8 (the second
#    engine of `solveReduced` handed its own copy as `given`) cannot be seen by any test: that
#    copy is made with no scaling, its factors are all 1, and a copy with factors of 1 is the
#    problem itself (`k5_unit_factors` in verification/lean/RayCheck.lean;
#    `aCopyWithFactorsOfOneIsTheProblemItself`). The row now names the two tests (one in each
#    test target; the filter `UnboundedClaimTests` runs both suites) and says so.
# 3. The group's files gain the test file of the crossover, and §4.1's paragraph on the engine
#    names the crossover beside the whole solve.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1 -------------------------------------------------------------------------------------------
rep("""At the engine the problem as given is the one before scaling (`SimplexEngine.given`; in a
whole solve, the presolved problem) under the bounds the engine holds,""",
    """At the engine the problem as given is the one before scaling (`SimplexEngine.given`; in a
whole solve and in the interior point's crossover, the presolved problem) under the bounds
the engine holds,""")

rep("""An `unbounded` outcome whose ray fails the check is not returned. The engine refactors and
runs the same method once more from the same basis with `Tolerances.refined` (pivot tolerance
× 10); a second unverified ray ends the run as
`numericalFailure("an unbounded ray could not be verified")`. Branch and bound treats that as
it treats any failed node LP.
""", """An `unbounded` outcome whose ray fails the check is not returned. The engine refactors and
runs the same method once more from the same basis with ten times the pivot tolerance, for
that pass alone (`Tolerances.refined` only lowers a tolerance and `Tolerances.consistent`
keeps the pivot tolerance at or below the feasibility tolerances: the pass sets it beside
both); a second unverified ray ends the run as
`numericalFailure("an unbounded ray could not be verified")`, with no ray. A run makes one
such pass, whichever of its methods made the claim. Branch and bound treats that as it
treats any failed node LP.
""")

# ---- the group's files ------------------------------------------------------------------------------
rep("""`Sources/ZTronLPInteriorPoint/InteriorPoint.swift` (the engine of `runCrossover`), `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift` (new). · *Design:* §4.1 · *Needs:* nothing""",
    """`Sources/ZTronLPInteriorPoint/InteriorPoint.swift` (the engine of `runCrossover`), `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift` (new), `Tests/ZTronLPInteriorPointTests/CrossoverUnboundedClaimTests.swift` (new). · *Design:* §4.1 · *Needs:* nothing""")

# ---- STB-01.4 ---------------------------------------------------------------------------------------
rep("""is retried once from the same basis: `refactorize()`, pivot tolerance × 10, same method. A second failure is""",
    """is retried once from the same basis: `refactorize()`, pivot tolerance × 10 for that pass alone (set beside `Tolerances.consistent`), same method. A second failure is""")
rep("""`theEnginesOfAWholeSolveCheckOnThePresolvedProblem`: a test through `Simplex.solve` and one through the crossover that fail when the engine is handed its scaled copy as `given`, or none (mutants S7 and S8 of STB-01.3, and the crossover's). |""",
    """`theEnginesOfAWholeSolveCheckOnThePresolvedProblem`, through `Simplex.solve`, and `theEngineOfACrossoverChecksOnThePresolvedProblem`, through the crossover (`CrossoverUnboundedClaimTests` in the interior point's tests; the filter `UnboundedClaimTests` runs both suites): each fails when the engine is handed its scaled copy as `given`, or none (mutant S7 of STB-01.3 and the crossover's; mutant S8 is equivalent, the second engine's copy having factors of 1: `aCopyWithFactorsOfOneIsTheProblemItself`). |""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
