# SparseLUElimination.lean — report (LU-02 to LU-04, E1 to E8)

**Refuted (E8 d, as worded).** "With a pivot of 0 the formulas of E1 do not recover the row" is false: the
recovery `a k p = a' k p + ℓ·a i p` is an identity of the update and holds for EVERY ℓ; on rows (0,1),(1,1),
pivot (0,0), Lean's `1/0 = 0` gives ℓ = 0, a' = a, row 1 recovered exactly (`e8d_zero_pivot_recovery_holds`).
True statement proved instead (`e8d_zero_pivot_no_elimination`): with a i j = 0 and a k j ≠ 0, no ℓ makes
a k j − ℓ·a i j zero, so E1 (a) fails (entry (1,0) stays 1): the step does not eliminate, U gets a zero pivot.
Nothing else was false. Weaker hypotheses than asked: E1 (b), E2 need no a i j ≠ 0; E6 (c) needs only u ≤ 1.

Model: matrix `Nat → Nat → Rat`, active rows `act : Nat → Bool`; `elim act a i j` updates active rows k ≠ i,
`mult a i j k = a k j / a i j`; sums `sumTo n` over p < n; counts `cnt`; `|q|` = `qabs`.

Headline theorems (all compile, axioms only propext, Classical.choice, Quot.sound):
- E1 `e1_pivot_column_zero`: a i j ≠ 0, k active ≠ i → a' k j = 0. `e1_recover_row`: a k p = a' k p + ℓ_k·a i p.
  `e1_schur_entry`: a' k p = a k p − a k j·a i p / a i j (every p).
- E2 `e2_step_keeps_solutions`: i < m → (Bx = b ⇔ stepped system with rhs b k − ℓ_k b i), any act.
  `e2_step_keeps_solutions_rows`: the brief's wording (row i's equation ∧ reduced rows k ≠ i), all rows active.
  `e2_steps_keep_solutions`: induction over a list of pivots (row i leaves act each step) — PROVED.
- E3 `e3_position_singleton_mult_zero`, `e3_position_singleton_no_change`: a k j = 0 on other active rows →
  all ℓ_k = 0 and a' = a everywhere (no fill, empty eta).
- E4 `e4_row_singleton_keeps_others` (a' k p = a k p for p ≠ j), `e4_row_singleton_column_zero` (a' k j = 0,
  ℓ_k = a k j / a i j), `e4_row_singleton_u_row` (U row = pivot alone).
- E5 `e5_change_needs_both`: a' k p ≠ a k p → k active, k ≠ i, a k j ≠ 0, a i p ≠ 0. `e5_fill_needs_both`:
  fill (a k p = 0, a' k p ≠ 0) also has p ≠ j. `e5_fill_count` — PROVED: Σ_{k<m} #{p<n : fill} ≤
  (#{active k<m : a k j ≠ 0} − 1)·(#{p<n : a i p ≠ 0} − 1), for i < m, j < n, i active, a i j ≠ 0.
- E6 `e6_threshold_mult`: u > 0, u·|a k j| ≤ |a i j| → |ℓ_k| ≤ 1/u; `e6_threshold_tenth` (u = 1/10 → 10);
  `e6_threshold_growth`: |a' k p| ≤ |a k p| + (1/u)|a i p|; `e6_largest_passes`: |a k j| ≤ |a i j|, u ≤ 1 →
  passes; `e6_candidate_exists`: a nonzero active entry in column j ⇒ some active i with a i j ≠ 0 passing
  against every active row (finite argmax).
- E7 by `decide +kernel`: `e7a_dense_schur` rows (2,1,1),(4,3,3),(8,7,9), ℓ = 2, 4, Schur [[1,1],[3,5]];
  `e7b_cancel_row_singleton` row 1 → (0,0,1), ℓ = (2, 0); `e7c_lower_triangular` L = (2;1,3;4,5,6;7,8,9,10):
  row singletons each step, etas (1/2,2,7/2),(5/3,8/3),(3/2), ends at diag(2,3,6,10);
  `e7c_upper_triangular`: position singletons, all ℓ = 0, runSteps leaves U unchanged.
- E8 `e8a_singular_example` (1,2),(2,4): a'=0 in the active block, (2,−1) in the null space;
  `e8a_singular_one_step` (general, first step): a' k q = 0 for all k ≠ i, q ≠ j ⇒ x = e_q − (a i q/a i j)e_j
  is nonzero with Bx = 0; `e8b_tolerance_refuses_invertible` (1,0),(0,10⁻¹²): inverse given, B·B⁻¹ = I,
  second pivot 10⁻¹² < 10⁻¹¹·1; `e8c_drop_error`: after dropping a' k0 p0 the recovered row differs from B's
  by exactly a' k0 p0 at p0 and 0 elsewhere; `e8e_unbounded_multiplier`: ℓ = 1/ε, ε = 1/1000 → ℓ = 1000,
  a'(1,1) = −999, and ∀ M ∃ ε > 0, ℓ > M.

Not proved: E8 (a) in general after several steps (only one step from B, all rows active, and the 2×2);
the product of etas and U rows as a matrix identity (not asked; E1 (b) is its entrywise basis); growth over
several steps. E5's colCount counts the pivot row over all positions p < n (no active-position set).

compile.txt, last 12 lines:
  'SparseLUElimination.e7a_dense_schur' … through 'e8e_unbounded_multiplier' (11 lines), each
  "depends on axioms: [propext, Classical.choice, Quot.sound]"; then `exit 0`. No warnings, no errors.

File: SparseLUElimination.lean, 734 lines, 30 `#print axioms`. Clock: about 7 minutes (07:23–07:30).
