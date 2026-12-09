# Amendment of step STB-01.5 (2026-12-05), text only: no formula of §4.1 and no rule changes.
# The orchestrator's; to be put to the owner with the step.
#
# 1. §4.1 says what the caller's ray is and that it is not checked again. The engine checks
#    its ray on the presolved problem; the caller receives that ray put back into the problem
#    as given, 0 in every column presolve removed. In exact arithmetic it is a ray of the
#    problem as given (verification/lean/RayCheck.lean, section M: `exactRay_of_reduced`, and
#    one lemma for each rule of presolve). The verdict of the toleranced rule does not carry
#    over (`m5e_toleranced_rule_does_not_carry_over`), and through the engine, with scaling off,
#    a public "unbounded" has a ray that `rayCheck` refuses on the problem as given
#    (`m7e_instance_unbounded_claim`; finding F5, red in
#    handoff/redgreen-stb01/stb01.5-red-run-findings.txt, kept under a known issue). Whether the
#    returned ray is to be checked on the problem as given is the owner's to decide.
# 2. Row STB-01.5 names what was built with it: the family is the test support's, so that the
#    interior point and branch and bound answer the same 20 models, and the suite of the
#    node LPs.
# 3. The group's files gain the test files of branch and bound (one written by STB-01.4), the
#    two files of findings older than the group, and the test support's family.
# 4. Appendix A gains the two functions of the test support.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1 -------------------------------------------------------------------------------------------
rep("""factors, and its values come back in the space before all of them. The engine's check reads
the ray; the point the run ended on is not measured on the problem as given
(`j3_the_ray_alone_proves_nothing`).
""", """factors, and its values come back in the space before all of them. The engine's check reads
the ray; the point the run ended on is not measured on the problem as given
(`j3_the_ray_alone_proves_nothing`).

The ray a caller of a whole solve receives is the engine's put back into the problem that
was handed in: 0 in every column presolve removed. An exact ray of what presolve leaves is,
so completed, an exact ray of that problem, whichever rule made the reduction
(`exactRay_of_reduced`; a forcing row carries no ray, `forcing_upper_no_ray`). The verdict
of the toleranced rule does not carry over: a direction that crosses a bound within τ passes
on what presolve leaves and is refused, by a row presolve removed, on the problem that was
handed in (`m5e_toleranced_rule_does_not_carry_over`, `m7c_fails_given`). The returned ray
is not checked again.
""")

# ---- The group's files ------------------------------------------------------------------------------
rep("""`Tests/ZTronLPInteriorPointTests/CrossoverUnboundedClaimTests.swift` (new). · *Design:* §4.1 · *Needs:* nothing""",
    """`Tests/ZTronLPInteriorPointTests/CrossoverUnboundedClaimTests.swift` (new), `Tests/ZTronLPBranchAndBoundTests/UnverifiedRootClaimTests.swift` (new), `Tests/ZTronLPBranchAndBoundTests/UnverifiedNodeClaimTests.swift` (new), `Sources/ZTronLPTestSupport/UnboundedFamily.swift` (new), `Tests/ZTronLPSimplexTests/ScaledInputTests.swift` and `Tests/ZTronLPSimplexTests/UnenterableColumnTests.swift` (new; findings older than the group). · *Design:* §4.1 · *Needs:* nothing""")

# ---- STB-01.5 ---------------------------------------------------------------------------------------
rep("""a node LP ending in the new failure is `.limit` in `nodeResult`. | `publicUnboundedAnswersCarryACheckedRay` passes for both methods; `swift test --filter ZTronLPSimplexTests`""",
    """a node LP ending in the new failure is `.limit` in `nodeResult`. The family is the test support's (`InstanceGenerator.unboundedSuite(count:seed:maxSize:)`), so that `InteriorPoint` and `BranchAndBound` answer the same 20 models. | `publicUnboundedAnswersCarryACheckedRay` passes for both methods; `UnverifiedNodeClaimTests` passes (a root LP, a node LP and a probe that withdraw a claim, for both methods and for the interior point's node engine); `swift test --filter ZTronLPSimplexTests`""")

# ---- Appendix A -------------------------------------------------------------------------------------
rep("""`plantedUnbounded(_:seed:)`, `symmetric(_:seed:)`; `struct PlantedInstance`""",
    """`plantedUnbounded(_:seed:)`, `symmetric(_:seed:)`, `unbounded(from:)`, `unboundedSuite(count:seed:maxSize:)`; `struct PlantedInstance`""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
