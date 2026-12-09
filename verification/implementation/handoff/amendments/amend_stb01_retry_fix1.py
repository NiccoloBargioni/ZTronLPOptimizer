# Amendment after the review of STB-01.4 (2026-12-05, Opus 5.5 · high: 6 findings, none blocking),
# text only: no formula of §4.1 changes. Each point was shown by a test or a mutant before it
# was taken (handoff/redgreen-stb01/stb01.4-review-red-run.txt,
# stb01.4-review-mutants.before.tsv). The orchestrator's; to be put to the owner with the step.
#
# 1. Finding 6: "from the same basis" is where the method starts. Every "unbounded" is concluded
#    by the primal method; a run of the dual method reaches it through that method's own start,
#    which the second pass goes through again and which may move boxed columns first. §4.1 says so.
# 2. Finding 2: a withdrawn claim does not discard a proof presolve holds by itself. An empty
#    column that improves forever makes a problem unbounded as soon as the rest has a feasible
#    point (verification/lean/RayCheck.lean, `unbounded_of_empty_falling_column`), and a run that
#    withdraws its claim made it, twice, from a feasible vertex. Before the step the answer was
#    `unbounded` along the column; the step as first built made it the numerical failure
#    (`aWithdrawnClaimLeavesPresolvesOwnProof`, red before the fix). §4.1 and the row say what
#    `Simplex.postsolved` does now.
# 3. Findings 3 and 5: the row names the two hooks the tests of the second pass need.
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1 -------------------------------------------------------------------------------------------
rep("""both); a second unverified ray ends the run as
`numericalFailure("an unbounded ray could not be verified")`, with no ray. A run makes one
such pass, whichever of its methods made the claim. Branch and bound treats that as it
treats any failed node LP.
""", """both); a second unverified ray ends the run as
`numericalFailure("an unbounded ray could not be verified")`, with no ray. A run makes one
such pass, whichever of its methods made the claim. "From the same basis" is where the
method starts: every "unbounded" is concluded by the primal method, and a run of the dual
method reaches it through that method's own start, which the second pass goes through again
and which may move boxed columns before the primal method takes over. Branch and bound
treats the failure as it treats any failed node LP.

A withdrawn claim does not discard a proof that presolve holds by itself. An empty column
that improves forever makes a problem unbounded as soon as the rest of it has a feasible
point (`unbounded_of_empty_falling_column`), and a run that withdraws its claim made it,
both times, from a primal feasible vertex: `Simplex.postsolved` answers `unbounded` along
that column, from that vertex, as it does for a run that ends optimal or unbounded. A
numerical failure of any other kind shows no feasible point and stays the answer.
""")

# ---- STB-01.4 ---------------------------------------------------------------------------------------
rep("""`InteriorPoint.runCrossover` makes its engine with `Simplex.engine(on:given:context:sink:)`, `given` the presolved problem. | `anUnverifiedRayIsRetriedOnce`:""",
    """`InteriorPoint.runCrossover` makes its engine with `Simplex.engine(on:given:context:sink:)`, `given` the presolved problem. `Simplex.postsolved` lets an improving empty column of presolve stand for a run that withdrew its claim. Hooks `faults.unboundedReadAsInfeasible` (a pass's "unbounded" read as an unproved "infeasible", so that the other method's claim is reached) and `faults.stopInsideUnboundedRetry` (a cancellation at the start of the second pass). | `anUnverifiedRayIsRetriedOnce`:""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
