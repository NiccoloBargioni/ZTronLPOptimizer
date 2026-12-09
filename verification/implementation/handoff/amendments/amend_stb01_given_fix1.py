# Amendment after the review of STB-01.3 (2026-12-05, Opus 5.5 · high: 8 findings), text only: no
# formula of §4.1 changes. Each point was shown by a test or a mutant before it was taken
# (handoff/redgreen-stb01/stb01.3-review-red-run.txt, stb01.3-review-mutants.before.tsv).
#
# 1. A problem that carries scale factors of its own is not one before scaling (finding 1): the
#    engine's copy composes the factors, and the outcome's ray is in the space before all of them.
#    Such a `given` counts as none. The paragraph of §4.1 and the row say so.
# 2. The check is of a claim (finding 6): an outcome that is not `.unbounded` is not verified, and
#    only an `.unbounded` outcome carries a primal ray.
# 3. Wording (finding 7): "need not be one of a node's" (the theorem is one instance); in a whole
#    solve the problem before scaling is the presolved one; the check reads the ray's half of the
#    certificate alone.
# 4. What the step could not test goes to STB-01.4 by name (finding 2, and mutants S7 and S8): the
#    crossover engine of `InteriorPoint.runCrossover` is made by the public initializer and has no
#    `given`; the engines of `solveReduced` are local. Nothing reads their check before `run` calls
#    it. The group's files gain the two files the rows name.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1 -------------------------------------------------------------------------------------------
rep("""At the engine the problem as given is the one before scaling (`SimplexEngine.given`) under the
bounds the engine holds, so that the bound changes of a branch-and-bound node are part of it: a
ray of the root's problem is not one of a node's (`i2_ray_of_the_root_not_of_the_node`). An
outcome's ray is unscaled, which is the space of that problem. An engine that was handed a
scaled copy alone asks the copy, of the ray divided by the column factors: an exact ray is
one in both spaces (`exactRay_unscale_iff`), but the tolerance is not the same in both
(`h7a_passes_scaled_fails_given`, `h7b_fails_scaled_passes_given`), which is why the problem
before scaling is asked wherever the engine has it.
""", """At the engine the problem as given is the one before scaling (`SimplexEngine.given`; in a
whole solve, the presolved problem) under the bounds the engine holds, so that the bound
changes of a branch-and-bound node are part of it: a ray of the root's problem need not be
one of a node's (`i2_ray_of_the_root_not_of_the_node`). An outcome's ray is unscaled, which
is the space of that problem. An engine that was handed a scaled copy alone asks the copy, of
the ray divided by the column factors: an exact ray is one in both spaces
(`exactRay_unscale_iff`), but the tolerance is not the same in both
(`h7a_passes_scaled_fails_given`, `h7b_fails_scaled_passes_given`), which is why the problem
before scaling is asked wherever the engine has it. A problem that carries scale factors of
its own is not one before scaling and counts as none: the engine's copy composes the
factors, and its values come back in the space before all of them. The engine's check reads
the ray; the point the run ended on is not measured on the problem as given
(`j3_the_ray_alone_proves_nothing`).
""")

# ---- the group's files ------------------------------------------------------------------------------
rep("""*Files:* `Sources/ZTronLPCore/Model/RayCheck.swift` (new), `Tests/ZTronLPCoreTests/RayCheckTests.swift` (new), `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift` (new). · *Design:* §4.1 · *Needs:* nothing""",
    """*Files:* `Sources/ZTronLPCore/Model/RayCheck.swift` (new), `Tests/ZTronLPCoreTests/RayCheckTests.swift` (new), `Sources/ZTronLPSimplex/SimplexEngine.swift`, `Sources/ZTronLPSimplex/SimplexEngine+Driver.swift`, `Sources/ZTronLPSimplex/Simplex.swift` (`makeEngine`, `engine(on:given:context:sink:)`, the engines of `solveReduced`), `Sources/ZTronLPInteriorPoint/InteriorPoint.swift` (the engine of `runCrossover`), `Tests/ZTronLPSimplexTests/UnboundedClaimTests.swift` (new). · *Design:* §4.1 · *Needs:* nothing""")

# ---- STB-01.3 ---------------------------------------------------------------------------------------
rep("""`unboundedIsVerified(_:) -> Bool`: `rayCheck` of `outcome.primalRay` on `given`, else of that ray divided by the column factors on `lp`; either one under the bounds the engine holds (`problemAsGiven()`). False without a ray and for a `given` of another shape. Hook `faults.rejectedRays`. |""",
    """`unboundedIsVerified(_:) -> Bool`: `rayCheck` of `outcome.primalRay` on `given`, else of that ray divided by the column factors on `lp`; either one under the bounds the engine holds (`problemAsGiven()`). A `given` with scale factors of its own counts as none. False for an outcome that is not `.unbounded` or has no ray (only an `.unbounded` outcome carries one), and for a `given` of another shape. Hook `faults.rejectedRays`, used up before anything is read. |""")

# ---- STB-01.4 ---------------------------------------------------------------------------------------
rep("""A second failure is `.numericalFailure("an unbounded ray could not be verified")`. | `anUnverifiedRayIsRetriedOnce`: with `rejectedRays = 1` the 20 LPs still end `.unbounded`; with `rejectedRays = 2` they end with that numerical failure and no ray. |""",
    """A second failure is `.numericalFailure("an unbounded ray could not be verified")`. `InteriorPoint.runCrossover` makes its engine with `Simplex.engine(on:given:context:sink:)`, `given` the presolved problem. | `anUnverifiedRayIsRetriedOnce`: with `rejectedRays = 1` the 20 LPs still end `.unbounded`; with `rejectedRays = 2` they end with that numerical failure and no ray. `theEnginesOfAWholeSolveCheckOnThePresolvedProblem`: a test through `Simplex.solve` and one through the crossover that fail when the engine is handed its scaled copy as `given`, or none (mutants S7 and S8 of STB-01.3, and the crossover's). |""")

io.open(P, "w", encoding="utf-8").write(src)

line = {"step": "STB-01.3", "event": "note",
        "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Amendment after the review of the step (text only, no formula of §4.1 changes; "
                "handoff/amendments/amend_stb01_given_fix1.py; the orchestrator's, not put to the owner yet). §4.1's "
                "paragraph on the engine: a ray of the root's problem 'need not be' one of a node's; in a whole solve the "
                "problem before scaling is the presolved one; a problem that carries scale factors of its own counts as "
                "none; the check reads the ray and not the point (j3_the_ray_alone_proves_nothing). Row STB-01.3: a given "
                "with scale factors of its own counts as none; false for an outcome that is not .unbounded; the hook is "
                "used up before anything is read. Row STB-01.4 gains what this step could not test: "
                "InteriorPoint.runCrossover makes its engine with Simplex.engine(on:given:context:sink:), and a test "
                "theEnginesOfAWholeSolveCheckOnThePresolvedProblem that kills mutants S7 and S8 and the crossover's. The "
                "group's files gain Simplex.swift and InteriorPoint.swift. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
