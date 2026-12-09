# Amendment of step STB-03.1 (2026-12-06), made with the step. The author's (Fable 5.2, as the
# row names); to be put to the owner with the step. The formula of §4.4 does not change, and
# neither does what the function returns for a problem and a y in exact arithmetic: the
# amendment says how the sums are added, and what the function answers where §4.4 was silent.
#
# The finding behind it. Row STB-03.1 and §4.4 said "by Neumaier summation": the additions are
# compensated. A reduced cost c_j − Σ a_ij·y_i is a sum of products, and Neumaier's summation
# keeps what the additions round away, not what each product rounded away before it was added.
# The reduced cost is then off by a rounding of its terms, and its term in the bound by that
# times the bound of its column.
#   - Exact arithmetic first (owner's rule): `verification/lean/DualBound.lean`,
#     `e4_rounded_product`: min c1·x0 + 3·x1, a1·x0 + x1 = 0, both columns in [−2^60, 2^60],
#     a1 the double nearest 0.1 and c1 the double `0.1 * 3` evaluates to. At y = 3 the bound
#     is −32, the minimum; with the reduced cost a rounded product yields, 0.
#   - Red: `handoff/redgreen-stb03/stb03.1-red-run.txt`, the function as the row worded it
#     (`stb03.1-as-worded.swift.txt`): 3 tests, 4 issues (0 for −32; 0 for −2^-55, twice; 1
#     for 0). The row's own check, `weakDualityHolds`, passes on it.
#   - Measured (`handoff/evidence-stb03/stb03.1-exact-prototype.py`, against the bound summed
#     over the rationals, 200 problems per line, bounds of size 10): above the exact bound by up
#     to 5.9e-9 where the columns with a zero reduced cost have bounds of 1e6, 9.6e-6 at 1e9,
#     5.0e-3 at 1e12, 4.65 at 1e15. The function as built, run on the same 1,400 problems
#     (`stb03.1-differential.py`, `.txt`): within half a unit of the last place of the exact
#     bound up to bounds of 1e12 (the nearest double), 0.62 units at 1e15, 42 units (2.3e-12)
#     at 1e18, where the terms of the second order show.
# What is built: the sums also carry what each product rounds away (a fused multiply-add gives
# it exactly), and a reduced cost meets its bound with both parts of its sum
# (`e5_low_part`: 0, the minimum, where the reduced cost rounded to a double gives 1).
# Green: `handoff/redgreen-stb03/stb03.1-green-run.txt`.
#
# Where §4.4 was silent, the function answers `nil`: a y that has not one entry per row, an
# entry of it that is not finite, sums that are not finite (never +∞, which would read as "no
# feasible point"). A multiplier of zero needs no bound. A needed bound that is not a finite
# number counts as missing, a NaN included.
#
# Not changed, and written into §4.4 as a limit: the result is rounded to the nearest double,
# not downwards, and can be half a unit in its last place above the exact bound
# (`e8_last_place`, `theBoundIsRoundedOnceInItsLastPlace`).
import io
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()
def rep(old, new):
    global src
    assert src.count(old) == 1, (old[:70], src.count(old))
    src = src.replace(old, new)

# §4.4: where the claim is proved.
rep("""is a lower bound on the minimum, whatever y is (weak duality; Neumaier and Shcherbina 2004).
A term whose bound is infinite: if its multiplier is at most""",
    """is a lower bound on the minimum, whatever y is (weak duality; Neumaier and Shcherbina 2004;
`verification/lean/DualBound.lean`, over the rationals: `weak_duality`, and `tight_of_cs` for a
y that is optimal). A multiplier of zero needs no bound.
A term whose bound is infinite: if its multiplier is at most""")

# §4.4: how the sums are added, and the answers where the section was silent.
rep("""the function returns `nil`. The sums are compensated (Neumaier summation). Cost O(z + m + n).""",
    """the function returns `nil`. The sums are compensated (Neumaier summation), and they carry
what each product rounds away as well (a fused multiply-add gives it exactly); a reduced cost
meets its bound with both parts of its sum. Compensating the additions alone is not enough: a
reduced cost summed from rounded products is off by a rounding of its terms, and its term by
that times the bound of its column. Measured against the bound summed over the rationals, on
problems whose bound is of size 10: summed from rounded products the bound is above it by
9.6e-6 where such columns have bounds of 1e9 and by 4.65 at 1e15; as built it is within half
a unit of its last place up to bounds of 1e12, 0.62 units at 1e15 and 42 units (2.3e-12) at
1e18 (`verification/implementation/handoff/evidence-stb03/`; `e4_rounded_product`: 0 where
the minimum is −32). The result is the double nearest to the bound of the problem's numbers,
but for terms of the second order: it is not rounded downwards, and can be half a unit in its
last place above it. A y that has not one entry per row or has an entry that is not finite,
and sums that are not finite, give `nil`; a needed bound that is not a finite number counts
as infinite. Cost O(z + m + n).""")

# The row: what is built, and the tests beside the one it named.
rep("""(§4.4, minimization form): d = c − Aᵀy, the row and column terms, plus c0, by Neumaier summation. In this step a needed infinite bound returns `nil`. | `weakDualityHolds`: 50 constructed LPs with finite bounds: for 20 random y the bound is at most the optimum + 1e-9·(1 + abs(optimum)); at the optimal y it equals the optimum to 1e-9. Filter: `DualBoundTests`. |""",
    """(§4.4, minimization form): d = c − Aᵀy, the row and column terms, plus c0, by Neumaier summation that also carries what each product rounds away; a reduced cost meets its bound with both parts of its sum. A multiplier of zero needs no bound. In this step a needed bound that is not finite returns `nil` and `tolerance` is not read; a y of the wrong length and sums that are not finite return `nil` as well. | `weakDualityHolds`: 50 constructed LPs with finite bounds (the missing ones closed around the known point): for 20 random y, ten of them ever closer to the optimal one, the bound is at most the optimum + 1e-9·(1 + abs(optimum)); at the optimal y it equals the optimum to 1e-9. `onWholeNumbersTheBoundIsTheFormula`: 400 problems in whole numbers, with and without missing bounds, against the formula of §4.4 written over a dense matrix. `aRoundedProductInAReducedCostDoesNotMoveTheBound`, `aRoundedProductInATermDoesNotMoveTheBound`, `aReducedCostIsUsedWithAllItCarries`: on the numbers of `e4_rounded_product` to `e7_row_term_product` the bound is −32, −2^-55 and 0, where sums of rounded products give 0, 0 and 1. Filter: `DualBoundTests`. |""")

# The group's files: the proof.
rep("""*Files:* `Sources/ZTronLPCore/Model/DualBound.swift` (new), `Tests/ZTronLPCoreTests/DualBoundTests.swift` (new), `Sources/ZTronLPSimplex/SimplexEngine.swift` (`makeOutcome`),""",
    """*Files:* `Sources/ZTronLPCore/Model/DualBound.swift` (new), `Tests/ZTronLPCoreTests/DualBoundTests.swift` (new), `verification/lean/DualBound.lean` (new), `Sources/ZTronLPSimplex/SimplexEngine.swift` (`makeOutcome`),""")

io.open(P, "w", encoding="utf-8").write(src)
print("amended")
