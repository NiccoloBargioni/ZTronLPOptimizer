# Review of CUT-06.4 (Opus 5.5 · high, 2026-12-12, frozen copies)

The reviewer's final report, as handed back (187,523 tokens, 32 tool calls, 8.8 minutes).

CUT-06.4 review: `weakenedCut`, and `gomoryCut` composed with `Cut.clean`

**Verdict.** I found no invalid cut. Every line of `weakenedCut` matches the hypotheses of `F4a_lower_rounded`, `F4b_upper_rounded`, `F4c_all_columns_rounded` and `G4_relaxed_rhs`, and every rounding goes the weak way. An exact-fraction check of my transcription, with `Cut.clean` composed after it, found 0 violations in 420,000 adversarial cases. The open points are about strength and tests: a coefficient that is error only (or tiny) is turned by `clean` into a term at floor·largest, which can kill a healthy cut; your item (d), the lower-bound-first rule, also wastes cost when `clean` later drops the coefficient; and five reroundings and two pass-throughs in the new code are held by no test in my copy. The docs are mostly right; there is one contract contradiction about node bounds.

**Findings** (most severe first)

1. **medium · the code (composition) · new/GomoryCuts.swift:1608–1626 with new/Cut.swift:309–325**
   - **What is wrong:** a column whose coefficient cancelled to 0 (or is tiny) but carries an error E > 0 now becomes a term ±E. Before this step `Cut.init` left it out. On a one-sided column `clean` cannot drop it and must raise it to `floorRatio`·largest. The true price of the error is E·x*_k, about 1e-11. The price of the raise is 2e-6·largest·x*_k. Basic columns touched by a logical's row get such errors (that is the mechanism of (b)), so this hits columns in [0, ∞) with large LP values.
   - **Input on the seam:** two columns.
     - Column 0: c = 1, E = 0, bounds [0, 10].
     - Column 1: c = 0, E = 2⁻⁵⁵, bounds [0, +∞).
     - C = 0, E_C = 0, relaxation 0, x = [0, 1e6], minEfficacy 0.
   - **Obtained:** `weakenedCut` gives `x0 + 2⁻⁵⁵·x1 ≥ 1`, violation about 1. `clean` raises x1 to 2e-6, the violation becomes −1, `clean` returns nil, and the result is `.cleaned`. At x1* = 1e5 the cut survives with violation 0.8.
   - **How established:** ran on my transcription.
   - **Suggested measure:** of the 357 netlib cuts counted as "a raise", how many raises are on columns with c == 0 && E > 0, and how many cuts on the generated set are lost this way.

2. **medium · the code / the row (your item d) · new/GomoryCuts.swift:1612**
   - **What is wrong:** where both bounds are finite, the lower bound is always taken.
   - **Input:** c = 0.5, E = 2⁻³⁰, column in [−1e9, 0]. `lower` is 1 − 1.8626 = −0.86, and `clean` gives nil. Moving down instead would cost 0 and leave `lower` = 1. Ran it.
   - **It also double-charges with `clean`:** c = 1e-8, E = 1e-12, column in [−1e9, 0], next to a coefficient 1 on a column in [0, 10]. `weakenedCut` charges 2e-3 (`lower` 0.998), then `clean` drops the term at u = 0 for nothing; the final `lower` is 0.99799999800. Moving down would have cost 0. Ran it.
   - **A "cheaper side" rule would compare:**
     - cost_l = (c′_up − ĉ + E)·max(0, −l), with c′_up = sumUpward(ĉ, E);
     - cost_u = (ĉ + E − c′_down)·max(0, u), with c′_down = −sumUpward(−ĉ, E);
     - each computed upward as now; take the smaller, and the lower bound on a tie.
   - **Validity:** it is valid by the same theorems. In `F4c_all_columns_rounded` the `Move` (`up l` / `down u`) is chosen per column, each with its own `OK` condition, and D ≥ 0 absorbs rounding. Folding in the activity at x* (up: +(c′−ĉ)·x*_k, down: −(ĉ−c′)·x*_k) is also valid; the point then decides strength, not validity.

3. **medium · test gap: reroundings and wrong-side moves no test holds (line numbers in new/GomoryCuts.swift).** All of these weaken validity by an ulp or more. No test in my copy holds them, because every case is exact except the `1 + 2⁻⁶⁰` case on the lower branch.
   - Line 1615: `Tableau.productUpward(step, max(0, -lower))` → `step * max(0, -lower)`
   - Line 1619: `Tableau.productUpward(step, max(0, upper))` → `step * max(0, upper)`
   - Line 1617: `moved = -Tableau.sumUpward(-c, error)` → `moved = c - error`
   - Line 1618: `let step = Tableau.sumUpward(Tableau.sumUpward(c, -moved), error)` → `let step = Tableau.sumUpward(error, error)`. This is the row's first design; there is no mirror of the `rounded` case for the upper branch.
   - Lines 1602, 1615 and 1619: `off = Tableau.sumUpward(off, …)` → `off = off + …`
   - Line 1615: `max(0, -lower)` → `abs(lower)`. Strength only: no test has E > 0 with l > 0.
   - Line 1623: delete `guard moved.isFinite …`. `clean` catches it, so only the `weakenedCut` contract changes.
   - **Inputs that would catch the reroundings:**
     - Upper branch: c = 1, E = 2⁻⁶⁰, column in (−∞, 5]. c′ = 1.nextDown; step = 2⁻⁵³ + 2⁻⁶⁰ upward; `lower` = 1 − (5·2⁻⁵³ + 5·2⁻⁶⁰) downward.
     - Rounding products: E = 2⁻³⁰ on a column with l = −0.1.

4. **medium · test gap: what `gomoryCut` hands to `clean`.** Every `gomoryCut` call in new/CutTests.swift passes `minEfficacy: 0`, and none passes `bounds` that differ from the problem's. I did not read CutTests+ReviewGaps.swift: it is outside the frozen copies. If it holds neither, these mutants survive:
   - Line 1556: `minEfficacy: minEfficacy` → `minEfficacy: 0`
   - Lines 1556–1557: `lower: Array(bounds.lower[..<lp.n]), upper: Array(bounds.upper[..<lp.n])` → `lower: nil, upper: nil`
   - **Catching model:** handed-in bounds that make `clean` drop rather than raise a small coefficient, or a positive minEfficacy above the cut's efficacy.

5. **low · wording / contract.**
   - **Node bounds:** new/GomoryCuts.swift:1516–1517 says the cut of a node's bounds holds in the node only, which implies node bounds are allowed. But the `shifted` assumption (line 738, "global bounds, not a node's") and `bounds(of:)` (line 194) forbid them. The mathematics holds within whatever bounds are handed in, so the assumptions are stronger than needed and contradict the new sentence. CUT-07.2 needs one reading.
   - **`Refusal.unbounded`:** its doc (lines 585–592) still describes only the row's case (`W10`). It now has a second source, an error on a free column (`F4e`), and a separator counting refusals conflates the two.

6. **low · the code · new/GomoryCuts.swift:1599.**
   - **What is wrong:** only the sum `relaxation` is tested for ≥ 0, so a negative `dropped` hidden by a larger `valueError` passes.
   - **Input:** fraction 0.25, valueError 9e-9, dropped −1e-9. Relaxation is about 3.5e-8 and is accepted, although it is 1e-9 too small. Reasoned.
   - **Reach:** unreachable through `gomoryRow`, which guarantees `dropped` ≥ 0. The doc's "the relaxation is below 0" is true as worded.

7. **low · the code / wording.**
   - A weakened cut with no column and `lower` > 0 is infeasibility within the bounds; it is reported as `.cleaned`. With `lower` ≤ 0 it is trivial.
   - The refusal order across columns is "first offending column ascending": a free column 2 gives `.unbounded` before a NaN on column 5. The doc's "before `.unbounded`" is true only within one column.

**A. Validity of `weakenedCut`.**
- **Claim:** if the exact cut is Σc̃x ≥ ρ + C̃ with ρ ≥ 1 − relaxation, |c̃ − ĉ| ≤ E, |C̃ − Ĉ| ≤ E_C, then for every x in the box Σc′x ≥ `lower`. Equivalently, Σ_k inf over x_k and c̃_k of (c′_k − c̃_k)·x_k ≥ `lower` − (1 − rel + Ĉ − E_C).
- **Line by line:**
  - Lower branch: c′ = sumUpward(ĉ, E) ≥ ĉ + E. step ≥ (c′ − ĉ) + E, both sums upward. productUpward has both factors ≥ 0. `off` is summed upward. This is exactly F4a_lower_rounded's cost.
  - Upper branch: c′ = −sumUpward(−ĉ, E) ≤ ĉ − E, with step ≥ ĉ − c′ + E (F4b_upper_rounded).
  - base ≤ 1 + Ĉ and `lower` ≤ base − off, which gives F4c's R′ ≤ L̂ − E_c − Σcost − D, with L̂ = 1 − S + Ĉ and S = relaxation from G4.
- **Two-sum test `< 0 ? nextDown`:** right in both places. It needs no ordering of the operands, so it is right when `off` > `base`. Subnormal results are exact. −0 cannot arise: 1 + C and base − off give +0. `max(0, -0.0)` gives a zero product.
- **NaN remainder:** I found no NaN from a finite sum in 3,000,000 probes near overflow. A NaN arises only with an infinite sum, which the final `lower.isFinite` refuses, and base is never infinite. So (c) does not get worse here.
- **Numbers:** 9 seeds, 420,000 cases of 1 to 4 columns. Magnitudes from 5e-324 to 1.7e308, errors from subnormal to 1e300, bounds one-sided, free, [−0, 0], degenerate, ±1e15 and ±1e300; constants near −1 and ±1e308. Results:
  - 365,502 cuts returned, 0 violations (exact vertex check over x and c̃);
  - 33,033 `.notFinite`;
  - 21,465 `.unbounded`, all correct (free column with E > 0).
- **A coefficient moved to exactly 0** and left out by `Cut.init`: valid, 0·x = 0 (`F4c` keeps the column with c′ = 0, which `OK` admits for up/down when 0 ≥ ĉ + E or 0 ≤ ĉ − E).

**B. Composition with `Cut.clean`.**
- **Validity:** valid in sequence, with no gap. Both steps use the same structural bounds. `clean`'s drop and raise are moves of A4d about those bounds, and implication is transitive.
- **Numbers:** 105,304 cleaned cuts were checked against the exact cut with the combined vertex condition, with 0 violations.
- **No double counting for validity, but wasted strength:** a coefficient moved about l and then dropped at u has paid for a move it did not need (finding 2).
- **Edge cases:** a very negative `lower` is refused by the efficacy test. With no column, `clean` returns nil. With crossed bounds the result is vacuously valid. With both bounds infinite, or NaN bounds, and a small coefficient, `clean` returns nil.

**C. Node bounds.** One `bounds` value is used throughout: `gomoryRow`, `weakenedCut` and `clean` all get the same one. The flags come from the problem and do not depend on bounds. Nothing mixes node bounds with the problem's own, except the docs (finding 5). The "What is guaranteed" paragraph says "within `bounds`", which is correct.

**D. Refusals.**
- The order is `.notFinite` (constant, constant error, relaxation), then per column ascending (`.notFinite` or `.unbounded`), then `.notFinite` for `lower`, then `.cleaned`. All three are reachable:
  - `.unbounded`: (b);
  - `.notFinite`: bounds around 1e300, or (c);
  - `.cleaned`: 232 netlib rows.
- A negative error or relaxation cannot come from healthy inputs: every term is summed upward from magnitudes, and −0.0 passes `>= 0`.
- Healthy rows lost besides (b): finding 1, and finding 2 (`.cleaned`, not refused by `weakenedCut`). Pseudo-infinite finite bounds (1e20 and up) on a column with E of about 1e-17 cost about 2000 and lose the cut to `clean`. This is the finite-bound shadow of (b); the repair being proved should consider it.

**E. The row, claim by claim.** Every claim is asserted as worded, and the grids' points are feasible and integer.
- Hand checks, exact:
  - [−5, ∞): step = 2⁻²⁹, cost 5·2⁻²⁹ = 10E, and `lower` = 1 − 10E, exact.
  - valueError 9e-9 at f₀ = 0.25: M = 0.25 exactly, the quotient is exact (4·fl(9e-9)), and `lower` = 1 − q rounded down. The test holds it to one double.
  - The `rounded` case: 1 − 1285·2⁻⁶⁰ goes down to 1 − 11·2⁻⁵³, which is right.
  - Textbook: 1e-9·(1 + 110/21) = 6.238e-9.
  - Large-bounds model: f₀ = 0.5 + 2⁻⁵⁴·b; 2.22e-7 at b = 1e9, 0.19986 at b = 1e15; coefficients 0.45004…
- Grids: x1 = x3/3 and x0 are exact in doubles, and `violation ≤ 0` is the right direction.
- Netlib record: accepted sums to 620, returned to 388, cleaned to 232, dense to 219, drop to 204, raise to 357. Per problem, accepted = returned + cleaned throughout; 1,045 = 620 + 416 + 9; 232 − 219 = 13.
- Gaps: findings 3 and 4.

**F. Docs and Lean.**
- Every cited name exists and says what the doc says: F3a, F3b, F4a_lower_rounded, F4a_rounded_coefficient_needs_its_own_cost, F4b_upper_rounded, F4c_all_columns_rounded (all columns, per-column move, any R′ ≤ L̂ − E_c − Σcost − D), F4e_free_column, F4e_every_repair_fails, F4e_no_error, F5_*, G4_relaxed_rhs, G4_relaxed_rhs_general, A4d_cleaned.
- "What is guaranteed" is true as worded. It should also name the assumption that the bounds and flags are those `gomoryRow` assumes, and resolve the node contradiction (finding 5).
- The "6.2e-9 in all" figure is right.

**G. Cost.** Per call with `bounds` and `integer` handed in: Θ(n) for the dense `Substitution` (two arrays), the `columns` filter and the two `Array(bounds…[..<n])` copies, plus O(Σ length of the rows of the terms). Without them, add `bounds(of:)` (a RowActivity pass, O(nnz), eight arrays of m) and `integerFlags` (O(n + m + nnz)) for every row. A round of R rows therefore costs R·Θ(n) at least, and R·Θ(nnz) if nothing is handed in. `gomoryCut`'s doc has no Cost line and does not tell the caller to build `bounds` and `integer` once per round; the docs of `gomoryRow`, `integerFlags` and `bounds(of:)` do.

**H. Anything else.**
- Nothing else that can make a cut invalid.
- Cuts lost or weakened beyond the measured errors: findings 1 and 2, and the pseudo-infinite bounds under D.

**What I did not check**
- I did not run the package or its tests, did not run mutants, and did not read CutTests+ReviewGaps.swift or CutReviewFindingTests.swift.
- I did not recompute the netlib record or the generated-problem measurements.
- I did not check `gomoryRow` or the `Substitution` steps beyond the values they hand to this step.
- My Swift transcription of `Cut.init` skips the merge of duplicate columns, which `weakenedCut` never produces.

My scripts are in /private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06.4/work/: seam.swift (the transcription) and check.py (the exact checker, `python3 -I check.py <seed> <count>`).
