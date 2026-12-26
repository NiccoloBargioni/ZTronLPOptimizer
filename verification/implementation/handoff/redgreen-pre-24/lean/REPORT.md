CoefficientTightening.lean (PRE-24, rule M4): compiles with exit 0 and no warnings; 570 lines, 53 theorems, 39 `#print axioms` lines. No sorry, no axiom, no native_decide.

REFUTED, as worded:
1. T5, "after tightening z, both U and b have dropped by δ_z" is false when U < b. Then the new coefficient a − δ_z = U − b is negative, so the row's true maximum drops by a, not by δ_z.
   - `t5_U_drops_refuted`: on `x + z + w ≤ 100` with x in [0, 10], the recorded U is −77 but the true maximum is 11.
   - `t5_two_binaries_refuted`: with that recorded U, the next step takes δ_w = 89. The final row `x − 88z − 88w ≤ −78` loses (0, 0, 0), a point of the row as given.
   - True instead, when b ≤ U: `t5_U_drops` (U drops by exactly δ_z: an upper bound, reached at a point) and `t5_same_integer_points` (both binaries, all 4 corners).
   - True in every case: `t5_orders_commute`. The δ arithmetic is the same and both orders give the same final row.
   - For the code: skip the row (or stop tightening it) once U ≤ b, or recompute U from the new coefficients.
2. T7 (b), "give the point lost" is false. No point is ever lost: `t7b_no_point_lost` (z = 0 or z ≥ 1, rest ≤ R, the rule firing). The failure is a point GAINED, `t7b_point_gained`: `x + 10z ≤ 25` with x in [0, 10] and z in {0, 1, 2} admits (10, 2) after tightening. This holds both with the binary R (row `x − 5z ≤ 10`) and with U taken from z's bound 2 (row `x + 5z ≤ 20`).

Headline theorems (namespace CoefficientTightening):
- U: `maxAct_snoc_pos`/`_neg` give U = R + a for a > 0 and U = R for a < 0; `minAct_snoc_pos`/`_neg` give L the same way; `dot_snoc` gives row value = rest + a·z.
- T1 `t1_core`: from r ≤ U − a, U − a < b and z ∈ {0, 1}, the row holds iff the tightened row holds. `t1_box` is the same over a box (rest = dot c x, R = maxAct).
- T2 `t2_core`: for δ ≥ 0 and z ≤ 1, the tightened row gives rest + a·z ≤ b − δ(1 − z) ≤ b. `t2_box` is the box form. `t2_strict_example`: (10, 1/2) is cut off by the new row only.
- T3 `t3_example`: U = 110, R = 10, δ = 90, new row x + 10z ≤ 10. `t3_nil_example`: for `x + 100z ≤ 5`, U − a = 10 ≥ 5, so nil.
- T4 (a) `t4a_t1`, `t4a_t2`: condition R < b − a, δ = b − a − R, a ← a + δ, b unchanged. `t4a_through_complement`: the z̄ row's own δ equals this δ, and its result written back is this row. `t4a_example`: x − 100y ≤ 0 becomes x − 10y ≤ 0.
- T4 (b), a > 0 `t4b_pos_t1`, `_t2`, `_through_negation`: condition b < L + a, δ = L + a − b, a ← a − δ, b unchanged. `t4b_example`: 100y − x ≥ 0 becomes 10y − x ≥ 0.
- T4 (b), a < 0 `t4b_neg_t1`, `_t2`, `_through_negation`: L = Lr + a, condition b < L − a, δ = L − a − b, a ← a + δ, b ← b + δ.
- T6 `t6_new_coefficient`: a − δ = U − b. `t6_signs`: positive, zero or negative exactly as U > b, U = b, U < b. `t6_redundant`, `t6_redundant_box`: U ≤ b makes the row and the tightened row hold for every rest ≤ R and 0 ≤ z ≤ 1.
  - For the writer: when U = b the stored coefficient is 0, and when U < b its sign flips. Such a row is redundant and should be dropped, not rewritten. Rewriting it is what breaks T5.
- T7 (a) `t7a_continuous`: (10, 1/2) breaks T1 when z is continuous.
- T7 (c) `t7c_range_row`: `1 ≤ x + 100z ≤ 100` with x in [−100, 10] loses (−50, 1).
- T7 (d) `t7d_R_too_small`: at z = 0 the result reads rest ≤ R, so every point with R < rest ≤ b is lost. `t7d_example`: with R taken as 5, (10, 0) is lost.
- T7 (e) `t7e_no_finite_R`: x has no upper bound. Every finite R < 100 loses (100, 0).
- T7 (f) `t7f_delta_too_large`: δ + ε at z = 0 reads rest ≤ R − ε, so exactly the points with R − ε < rest ≤ R are lost. `t7f_smaller_delta_safe`: any δ' in [0, δ] keeps T1 and T2, so err toward a smaller δ.

Not proved:
- T7 (e) is only the concrete family; the "U infinite" model has no infinite values.
- T1/T2 for a whole row are stated split, as rest = dot c x plus a·z (`dot_snoc` links the two). They are not stated once over a single `Fin (n+1)` InBox.
- T5 covers 2 binaries, not k.

compile.txt, last 12 lines:
'CoefficientTightening.t6_redundant' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t6_redundant_box' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7a_continuous' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7b_no_point_lost' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7b_point_gained' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7c_range_row' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7d_R_too_small' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7d_example' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7e_no_finite_R' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7f_delta_too_large' depends on axioms: [propext, Classical.choice, Quot.sound]
'CoefficientTightening.t7f_smaller_delta_safe' depends on axioms: [propext, Classical.choice, Quot.sound]
exit 0
Lines: 570. Clock: 08:25 to 08:30 CET, about 5 minutes; the compile takes about 4 s.
