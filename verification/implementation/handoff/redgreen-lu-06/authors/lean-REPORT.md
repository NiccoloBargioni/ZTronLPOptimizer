# SparseLUSolves.lean — report (LU-05 to LU-07)
Refuted: nothing. Every statement S1–S8 holds as worded. Two precisions: S8 (d) the dropped entry's residual is U[t0][p0]·x[p0] in the pivot row of t0, but ℓ_{k,t0}·U[t0][p0]·x[p0] in every other row k (the error spreads over the eta of t0, it is not confined to row i_t); S3 converse proved for the FIRST zero pivot (earlier pivots nonzero).
Headline theorems (all compile; axioms only propext, Classical.choice, Quot.sound):
- s1_lsweep_forward: the column sweep's y has y_t + Σ_{s<t} ℓ_{t,s} y_s = b_t; s1_lsweep_solves_L: L·y = b (L unit lower).
- s2_back_substitution: u_t ≠ 0 ⇒ Σ_{p≥t} U_t[p] x_p = y_t; s2_back_substitution_U: U·x = y (U upper).
- s3_ftran_solves: B = L·U entrywise ⇒ Σ_p B k p·ftran p = b k; s3_ftran_unique: two solutions agree.
- s3_zero_pivot_singular: first zero pivot u_t = 0 ⇒ ∃ x, x_t = 1, B x = 0 (so B invertible ⇔ all pivots ≠ 0).
- s4_usweep_solves_Ut: first loop gives Uᵀv = c; s4_ltsweep_solves_Lt: second loop Lᵀw = v; s4_btran_solves: Bᵀw = c.
- s5a_example: 4×4, rows 2,0,3,1 / positions 1,3,0,2; B = L·U checked; ftran(1,2,3,4) = (−2, 29/2, 12, −24), btran(1,−1,2,0) = (−7/6, −2/3, 2, 1), both solve.
- s5b_all_logical_ftran / _btran: general m, injective pivot maps: x[j_t] = −b[i_t], w[i_t] = −c[j_t]; plus examples (3×3, two 4×4).
- s5c_empty: m = 0, both solves return the start vector, no equation.
- s6a_counts_pair: r distinct rows / positions in 0..m−1 ⇒ m − r active rows and m − r unpivoted positions.
- s6b_repair_one_step: pivot (i,j), j ≠ q, i ≠ r: same multipliers, a′ i q = 0, column q stays the logical of r, all else as on B.
- s6b_repair_steps: same over any pivot list avoiding position q and row r (runSteps of the first file).
- s6b_repeated_column, s6b_zero_column: 3×3, factorization stops at 2 pivots, repair gives third pivot −1, inverse checked.
- s7_ftran_eta_after: α_p ≠ 0 ⇒ x_p = x⁰_p/α_p, x_j = x⁰_j − θα_j solves B′x = b.
- s7_btran_eta_before: Bᵀw = c′ (c′_p = (c_p − Σ_{j≠p} α_j c_j)/α_p) ⇒ B′ᵀw = c.
- s7_zero_alpha_singular: α_p = 0 ⇒ α with −1 at p is a nonzero null vector of B′; s7_zero_alpha_example: the 2×2.
- s8a_zero_pivot_skipped: U = [[1,1],[0,0]], b = (1,1): skip gives x = (1,0), B x ≠ b, and no x solves.
- s8b_tolerance_refuses_logical: diag(10¹², −1) invertible, |−1| < 10⁻¹¹·10¹².
- s8c_repair_needs_pairing: B = [[1,0],[0,0]]: logical of pivoted row 0 ⇒ singular (null (1,1)); of active row 1 ⇒ invertible.
- s8d_dropped_entry_residual (row k: ℓ_{k,t0}·U[t0][p0]·x[p0]), s8d_dropped_entry_pivot_row (row t0: U[t0][p0]·x[p0]).
Not proved: S1–S4 are in the IDENTITY pivot order (pivot t = row t, position t; the code's permutations are a relabelling); the general order is only run by computation (s5a) and, for the all-logical basis, proved in general. S6 (b) general for ONE replaced position (one step and any run); several replaced positions and "the active part is then −1 at the paired places and 0 elsewhere" in the pivoted columns are shown only on the two 3×3 examples (the pivot-column zeros are E1 (a) of the first file, not re-run here). btran's first loop keeps v_t in c[t] (one vector; identity order makes it equivalent).
Last 12 lines of compile.txt:
'SparseLUSolves.s6b_repeated_column' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s6b_zero_column' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s7_ftran_eta_after' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s7_btran_eta_before' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s7_zero_alpha_singular' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s7_zero_alpha_example' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s8a_zero_pivot_skipped' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s8b_tolerance_refuses_logical' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s8c_repair_needs_pairing' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s8d_dropped_entry_residual' depends on axioms: [propext, Classical.choice, Quot.sound]
'SparseLUSolves.s8d_dropped_entry_pivot_row' depends on axioms: [propext, Classical.choice, Quot.sound]
exit 0
Lines: 1173 (no sorry, no axiom, no native_decide, no import; 0 warnings, 0 errors; 30 #print axioms). Clock: 08:21–08:31, about 10 minutes; compile about 1 s.
Files: /private/tmp/claude-501/s/642156962994/scratchpad/lu05/lean/SparseLUSolves.lean, compile.txt, PROGRESS.md, REPORT.md
