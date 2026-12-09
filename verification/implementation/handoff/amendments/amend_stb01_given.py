# Amendment during STB-01.3 (2026-12-05), text only: no formula of §4.1 changes.
#
# The row said "`rayCheck` of `outcome.primalRay` on `given`, else on `lp`". Built so
# (handoff/redgreen-stb01/stb01.3-as-worded.swift.txt), it fails five tests written before it
# (stb01.3-red-run.txt, 11 issues):
# 1. An outcome's ray is unscaled, `lp` is the scaled copy. Read there as it stands, the true ray
#    (1, 1024) of min −x, y = 1024·x breaks the row by 0.999. The same direction in the engine's
#    space is the ray divided by the column factors (exactRay_unscale_iff in
#    verification/lean/RayCheck.lean): the "else" branch now says so.
# 2. The engine's problem is `given` under the bounds it holds. A branch-and-bound node changes
#    them (`applyBoundChanges`), and a ray of the root's problem is not one of the node's
#    (i2_ray_of_the_root_not_of_the_node): after x ≤ 5 the root's ray (1, 1) of
#    min −x − y, x − y ≤ 1, −x + y ≤ 2 was still verified, where the node's optimum is −12.
# 3. A `given` of another shape was read as the engine's problem.
# §4.1 gains the paragraph that says which problem "as given" is at the engine.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1 -------------------------------------------------------------------------------------------
rep("""rationals, checked by `lean verification/lean/RayCheck.lean`).

An `unbounded` outcome whose ray fails the check is not returned.""",
    """rationals, checked by `lean verification/lean/RayCheck.lean`).

At the engine the problem as given is the one before scaling (`SimplexEngine.given`) under the
bounds the engine holds, so that the bound changes of a branch-and-bound node are part of it: a
ray of the root's problem is not one of a node's (`i2_ray_of_the_root_not_of_the_node`). An
outcome's ray is unscaled, which is the space of that problem. An engine that was handed a
scaled copy alone asks the copy, of the ray divided by the column factors: an exact ray is
one in both spaces (`exactRay_unscale_iff`), but the tolerance is not the same in both
(`h7a_passes_scaled_fails_given`, `h7b_fails_scaled_passes_given`), which is why the problem
before scaling is asked wherever the engine has it.

An `unbounded` outcome whose ray fails the check is not returned.""")

# ---- STB-01.3 ---------------------------------------------------------------------------------------
rep("""| STB-01.3 | `SimplexEngine.given: CompiledLP?`, the problem before scaling, set in `makeEngine` and `solveReduced`. `unboundedIsVerified(_:) -> Bool`: `rayCheck` of `outcome.primalRay` on `given`, else on `lp`. Hook `faults.rejectedRays`. | `aTrueRayIsVerified`: 20 generated unbounded LPs: the outcome's ray passes; with `faults.rejectedRays = 1` the first check answers false. Filter: `UnboundedClaimTests`. |""",
    """| STB-01.3 | `SimplexEngine.given: CompiledLP?`, the problem before scaling, set in `makeEngine` and `solveReduced` (through `Simplex.engine(on:given:context:sink:)`). `unboundedIsVerified(_:) -> Bool`: `rayCheck` of `outcome.primalRay` on `given`, else of that ray divided by the column factors on `lp`; either one under the bounds the engine holds (`problemAsGiven()`). False without a ray and for a `given` of another shape. Hook `faults.rejectedRays`. | `aTrueRayIsVerified`: 20 generated unbounded LPs: the outcome's ray passes; with `faults.rejectedRays = 1` the first check answers false. `aNodesBoundsArePartOfTheProblem`: after `applyBoundChanges` with x ≤ 5 the root's ray of min −x − y, x − y ≤ 1, −x + y ≤ 2 is not verified. Filter: `UnboundedClaimTests`. |""")

io.open(P, "w", encoding="utf-8").write(src)

line = {"step": "STB-01.3", "event": "note",
        "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Amendment during the step (text only, no formula of §4.1 changes; "
                "handoff/amendments/amend_stb01_given.py; the orchestrator's, not put to the owner yet). The row "
                "said 'rayCheck of outcome.primalRay on given, else on lp'. Built so "
                "(handoff/redgreen-stb01/stb01.3-as-worded.swift.txt) it fails five tests written before it "
                "(stb01.3-red-run.txt, 11 issues). (1) An outcome's ray is unscaled and lp is the scaled copy: read "
                "there as it stands the true ray (1, 1024) of min −x, y = 1024·x breaks the row by 0.999; the "
                "'else' branch now takes the ray divided by the column factors (exactRay_unscale_iff). (2) The "
                "engine's problem is given under the bounds it holds: after applyBoundChanges with x ≤ 5 the "
                "root's ray of min −x − y, x − y ≤ 1, −x + y ≤ 2 was still verified, where the node's optimum is "
                "−12 (i2_ray_of_the_root_not_of_the_node); the check is now made on problemAsGiven(). (3) A given "
                "of another shape verifies nothing. §4.1 gains the paragraph that says which problem 'as given' is "
                "at the engine; the row names the second test. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
