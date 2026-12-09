# Amendment during STB-01.2 (2026-12-05), text only: no formula of §4.1 changes.
#
# 1. The row's check said that with the row an equality "only multiples of (1,1) pass". Over the
#    rationals that is so with no tolerance (g3_equality_rays in verification/lean/RayCheck.lean);
#    with the tolerance the same row asks for, (1, 1 − 1e-8) passes (g5_near_diagonal_passes) and
#    what holds is a distance: scaled entries that differ by more than 2τ never pass
#    (g4_equality_within_tolerance). The check now says that.
# 2. §4.1 writes the row tests over exact numbers, where s_i is always finite. In doubles a row of
#    terms beyond 1.8e308 has s_i = +∞ and `(A·r)_i ≤ τ·s_i` would pass whatever the row does. Such
#    a row measures nothing and is refused; a row with no bound is not read at all.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1 -------------------------------------------------------------------------------------------
rep("""lower bound of +∞, an upper bound of −∞) counts as present, and a tolerance below 0 or not a
number is taken as 0. At τ = 0 the tests are the exact certificate: a feasible point and a
ray that passes them give, for every M, a feasible point with an objective below M
(`verification/lean/RayCheck.lean`: `unbounded_of_ray_rows`, `passes_zero_iff`; exact
arithmetic over the rationals, checked by `lean verification/lean/RayCheck.lean`).
""", """lower bound of +∞, an upper bound of −∞) counts as present, and a tolerance below 0 or not a
number is taken as 0. A row with no bound is not read. A row with a bound whose s_i is not
finite in doubles measures nothing: it fails, with the excess +∞, at every τ above 0. At
τ = 0 the tests are the exact certificate: a feasible point and a ray that passes them give,
for every M, a feasible point with an objective below M (`verification/lean/RayCheck.lean`:
`unbounded_of_ray_rows`, `passes_zero_iff`, `rowPasses_zero_iff`; exact arithmetic over the
rationals, checked by `lean verification/lean/RayCheck.lean`).
""")

# ---- STB-01.2 ---------------------------------------------------------------------------------------
rep("""`(A·r)_i ≥ −τ·s_i` where `rl_i` is finite, `(A·r)_i ≤ τ·s_i` where `ru_i` is finite. | `rowsBoundTheRay`: min −x − y with `x − y ≤ 1`, x, y ≥ 0: r = (1,1) gives `nil`, r = (1,0) an excess of 1; with the row an equality only multiples of (1,1) pass. |""",
    """`(A·r)_i ≥ −τ·s_i` where `rl_i` is finite, `(A·r)_i ≤ τ·s_i` where `ru_i` is finite. A row with no bound is not read; a row with one whose `s_i` is not finite fails with +∞ at every τ above 0. | `rowsBoundTheRay`: min −x − y with `x − y ≤ 1`, x, y ≥ 0: r = (1,1) gives `nil`, r = (1,0) an excess of 1; with the row an equality the multiples of (1,1) pass and no direction whose scaled entries differ by more than 2τ does (with τ = 0, none but the multiples). |""")

io.open(P, "w", encoding="utf-8").write(src)

line = {"step": "STB-01.2", "event": "note",
        "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Amendment during the step (text only, no formula of §4.1 changes; "
                "handoff/amendments/amend_stb01_rows.py; the orchestrator's, not put to the owner yet). (1) The "
                "row's check said 'with the row an equality only multiples of (1,1) pass': so over the rationals "
                "with no tolerance (g3_equality_rays), but with the tolerance the row asks for (1, 1 − 1e-8) passes "
                "(g5_near_diagonal_passes) and what holds is a distance, scaled entries more than 2τ apart never pass "
                "(g4_equality_within_tolerance). The check now says that. (2) §4.1 and the row now say what doubles "
                "need and exact numbers do not: a row with no bound is not read; a row with a bound whose s_i is not "
                "finite fails with +∞ at every τ above 0 (as written, ∞ ≤ τ·∞ would pass whatever the row does). Lint "
                "run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
