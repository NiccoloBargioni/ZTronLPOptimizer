# Amendment after the closing review of group STB-01 (2026-12-05, Fable 5.2 · xhigh: 9 findings),
# text only: no formula of §4.1 and no rule changes. Each point was shown by a test before it was
# written (handoff/redgreen-stb01/stb01.5-red-run-findings.txt, stb01.5-green-run.txt). The
# orchestrator's; to be put to the owner with the step.
#
# 1. Review finding 1: "a run that withdraws its claim made it, both times, from a primal
#    feasible vertex" is not true of every run. The vertex is the one the engine holds as
#    feasible; it is not measured on the problem as given (finding F4), and a claim made on
#    perturbed bounds can rest on a point outside it: on a problem with no feasible point the
#    answer with `perturbation: .always` is `unbounded` at a point 1.5e-6 outside a row
#    (verification/lean/RayCheck.lean, section M10; `findingF4AClaimMadeOnPerturbedBoundsHasNoFeasiblePoint`).
# 2. Review finding 5: presolve's own proof does not pass through `rayCheck`, and its exact ray
#    fails the objective test where the fall is within τ (section M11;
#    `findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees`).
# 3. Review finding 3 (not reproduced): what `InteriorPoint` does beside an "unbounded" of its
#    crossover where its own iterations converged; §4.1 did not say.
# 4. Review finding 4: what "as it treats any failed node LP" is, and that a node LP that ends
#    `unbounded` is still dropped (`UnverifiedNodeClaimTests`).
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

rep("""is not checked again.
""", """is not checked again. Nor does presolve's own proof pass through `rayCheck`: the ray along
an empty column is exact, and the objective test refuses it where the fall is within τ
(`thin_empty_column_is_refused`); `InteriorPoint` answers on that proof without a ray. Where
its own iterations converged and its point violates nothing on the problem as given,
`InteriorPoint` returns that point as `optimal` also beside an `unbounded` of its crossover;
no model is known that reaches this with a true claim.
""")

rep("""and which may move boxed columns before the primal method takes over. Branch and bound
treats the failure as it treats any failed node LP.
""", """and which may move boxed columns before the primal method takes over. Branch and bound
treats the failure as it treats any failed node LP: the node is tried again (rule L5), and a
third failure ends the search as a numerical failure. A node LP that ends `unbounded` beside
an optimal root, with a ray that passed the check or not, is dropped with a warning, as
before the check existed; that place is not this group's.
""")

rep("""point (`unbounded_of_empty_falling_column`), and a run that withdraws its claim made it,
both times, from a primal feasible vertex: `Simplex.postsolved` answers `unbounded` along
that column, from that vertex, as it does for a run that ends optimal or unbounded. A
numerical failure of any other kind shows no feasible point and stays the answer.
""", """point (`unbounded_of_empty_falling_column`), and a run that withdraws its claim made it,
both times, from a vertex its engine holds as primal feasible: `Simplex.postsolved` answers
`unbounded` along that column, from that vertex, as it does for a run that ends optimal or
unbounded. A numerical failure of any other kind shows no feasible point and stays the
answer. That vertex, like the point of any `unbounded` answer, is not measured on the
problem as given, and a claim made on perturbed bounds can rest on one outside it
(`m10c_the_point_is_outside`).
""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
