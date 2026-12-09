# Amendment before STB-01.1 is started (2026-12-05): §4.1 and the row say "the worst excess" and
# do not define it; a row that cannot be done from its text is fixed first (§3.4). No rule of the
# check changes: the formulas of §4.1 stay as they are. Text only.
#
# What the excess is follows from the row's own check ("r = (−1) gives an excess of 1", "for cost
# 0 the result is not nil") and from `Simplex.unscaledViolation`, which records the amount itself
# when it is beyond its limit, not the amount net of the limit.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §4.1: what the excess is, what is no ray, and what the tests prove at τ = 0 ----------------
rep("""finite, with s_i = max(1, Σ_j |a_ij·r_j|), and `cᵀr < −τ·max(1, Σ_j |c_j·r_j|)`. It returns the
worst excess, or `nil` when the ray holds.
""", """finite, with s_i = max(1, Σ_j |a_ij·r_j|), and `cᵀr < −τ·max(1, Σ_j |c_j·r_j|)`. It returns the
worst excess, or `nil` when the ray holds.

The excess of a test that fails is the quantity an exact ray keeps at zero or below, on the
scaled r and as `Simplex.unscaledViolation` counts one, not net of the tolerance: −r_j, r_j,
−(A·r)_i, (A·r)_i, and cᵀr taken as 0 where it is negative. The worst is the largest over
the tests that fail, +∞ when one is not a number; a ray that fails the objective test alone
with cᵀr ≤ 0 has the excess 0, which is not `nil`. A ray that is zero, not finite or of the
wrong length is no ray: +∞. A bound that is neither finite nor the missing one (a NaN, a
lower bound of +∞, an upper bound of −∞) counts as present, and a tolerance below 0 or not a
number is taken as 0. At τ = 0 the tests are the exact certificate: a feasible point and a
ray that passes them give, for every M, a feasible point with an objective below M
(`verification/lean/RayCheck.lean`: `unbounded_of_ray_rows`, `passes_zero_iff`; exact
arithmetic over the rationals, checked by `lean verification/lean/RayCheck.lean`).
""")

# ---- STB-01.1: the same, in the row ---------------------------------------------------------------
rep("""part 1: scale r to `‖r‖∞ = 1` (zero or non-finite: return `.infinity`); the column tests on r; the objective test `cᵀr < −τ·max(1, Σ abs(c_j·r_j))`. Returns the worst excess, or `nil`. |""",
    """part 1: scale r to `‖r‖∞ = 1` (zero, non-finite or of the wrong length: return `.infinity`); the column tests on r; the objective test `cᵀr < −τ·max(1, Σ abs(c_j·r_j))`. Returns the worst excess as §4.1 defines it (a column's −r_j or r_j, the objective's cᵀr and never below 0, the largest over the failed tests), or `nil`. `tolerance` defaults to `Tolerances.default.dualFeasibility`; below 0 or NaN it is taken as 0. |""")

io.open(P, "w", encoding="utf-8").write(src)

line = {"step": "STB-01.1", "event": "note",
        "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Amendment before the start (text only, no rule of the check changes): §4.1 and the row said 'the worst "
                "excess' without defining it. Now: the excess of a failed test is the quantity an exact ray keeps at "
                "zero or below, on the scaled r, not net of the tolerance (as Simplex.unscaledViolation counts one): "
                "−r_j, r_j, ∓(A·r)_i, and cᵀr never below 0; the worst is the largest over the failed tests, +∞ for one "
                "that is not a number; a ray failing only the objective test with cᵀr ≤ 0 gives 0, not nil (the row's "
                "'for cost 0 the result is not nil'). A ray that is zero, not finite or of the wrong length gives +∞; a "
                "bound other than the missing one counts as present; a tolerance below 0 or NaN is taken as 0. The "
                "exact mathematics is proved first, at the owner's rule of 2026-12-05, in "
                "verification/lean/RayCheck.lean (core Lean 4.36, no Mathlib, compiled on this machine: exit 0, axioms "
                "propext, Classical.choice, Quot.sound): at τ = 0 the tests are the exact certificate "
                "(unbounded_of_ray_rows, passes_zero_iff). Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
