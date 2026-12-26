# CRA-01 PenaltyCrash.lean — report

Refuted: nothing. Every statement holds as worded; three are sharpened, not bent:
- P1 `r < 0` exactly below rl needs rl ≤ ru (`Ordered`); `r = 0` iff inside and `r > 0` iff above hold without it.
- P5 allowance: proved for |h| ≤ B at the start and at every tried value (covers 0 ≤ h ≤ B): final h ≤ h0 + k·ε·(1+B), k = accepted moves.
- P6 caution (proved): g is the reduced cost at λ' over the VIOLATED rows only; over all rows it differs by Σ_inside a·λ (`g_not_full_reduced_cost`: 0 vs 1).

Headline theorems (all over Rat, Option ends, μ > 0 where it matters):
- P1 `resid_zero_iff` r=0 ↔ rl≤act≤ru; `resid_pos_iff` r>0 ↔ act>ru (and `resid_above` r=act−ru); `resid_neg_iff`/`resid_below` (rl≤ru); `resid_example` [1,3]: 0,1,3,5 ↦ −1,0,0,2.
- P2 `phi_above`, `phi_below`: Δφ = (λ+r/μ)·a·t + a²t²/(2μ) on one side; `phi_inside`: Δφ = 0.
  `model_exact`: rows each on their side ⇒ c·t + Σφ(act+a·t) − Σφ(act) = g·t + H·t²/2, g = c+Σ_{r≠0} a(λ+r/μ), H = (1/μ)Σ_{r≠0} a².
- P3 `newton_value` model(−g/H) = −g²/(2H); `newton_value_nonpos`; `newton_is_min` (≤ model(t) ∀t); `between_nonpos` (t between 0 and t* ⇒ ≤ 0); `half_step_nonpos`;
  `g_without_violated_rows` (g = c, H = 0); `zero_H_against_cost` (c>0,t≤0 or c<0,t≥0 ⇒ c·t ≤ 0).
- P4 `clip_in_box`; `clip_sign_up`/`clip_sign_down`/`clip_between` (t' between 0 and t); `clip_abs_le` |t'| ≤ |t|; `clipped_newton_nonpos`, `clipped_half_newton_nonpos`.
- P5 `phi_not_convex` (λ=1, μ=1, [0,1]: φ(−1)=−1/2, φ(0)=0, φ(1)=0, midpoint above mean);
  `example_a_raises` (g=−1, H=0, h: 0 → −10+81/2); `example_b_half_raises` (h(5)=3, h(1)=−1); `example_b_rule_stays` (rule "half once, then drop" returns 0 though x=1 is lower);
  `example_c_crossing_raises` (row 0≤x≤1, x=2, λ=10, μ=1, c=−8: g=3, H=1, t*=−3, h 21/2 → 29/2, model said −9/2);
  `example_c_leaving_raises` (rows x≥0 at x=−1 and 2x≤−2: g=−1, H=1, t*=1, h 1/2 → 2);
  `run_le_start`, `run_prefix_noninc` (accept iff h(new) ≤ h(old): non-increasing fold); `runTol_bound` (above).
- P6 `g_is_lagrangian_reduced_cost` g = c + Σ_{r≠0} a·λ', λ' = λ + r/μ; `inside_keeps_multiplier`; `shrink_six` μ after 6 divisions = μ·10⁻⁶; `shrink_pow` = μ/10^k.
  In doubles μ/10 six times is NOT exactly μ·1e-6 (1/10 is not representable): a test must compare within a relative tolerance.
- P7 `start_in_box` (l ≤ u ⇒ start in [l,u]); `start_interior_is_a_bound` (l<0<u: start is l or u, ≠ 0, in box); `start_examples` ([−2,3]↦−2, [−3,2]↦2, tie [−2,2]↦−2, [−5,∞)↦−5, free↦0).
  Note: as worded, with one infinite end the finite one is taken even when 0 is inside (e.g. [−5,∞) starts at −5).
- P8 `passes_bounds` (counts in {1,3,4}: len ≤ total ≤ 4·len); `passes_all_kept` (all 1 ⇒ total = len); `passes_thirty` (30 moves: 30..120, exactly 30 when none undone);
  `passes_with_reads` (adding the read pass for g, H: 2·len..5·len). The read pass is NOT in the 1..4 count.

Not proved: the model over an actual vector x and matrix A (rows are modelled along the one moving column, act + a·t; rows without the column are a = 0); nothing about rounding in doubles; no convergence claim.

Last 12 lines of compile.txt:
'PenaltyCrash.inside_keeps_multiplier' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.g_not_full_reduced_cost' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.shrink_six' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.shrink_pow' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.start_in_box' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.start_interior_is_a_bound' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.start_examples' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.passes_bounds' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.passes_all_kept' depends on axioms: [propext, Quot.sound]
'PenaltyCrash.passes_thirty' depends on axioms: [propext, Classical.choice, Quot.sound]
'PenaltyCrash.passes_with_reads' depends on axioms: [propext, Classical.choice, Quot.sound]
exit 0

667 lines; 39 `#print axioms`; no error, no warning, no sorry/axiom/native_decide/import. Clock: 07:23 → 07:31 (about 8 minutes).
