# IO-02 Lean report: IndicatorRows.lean (compiles, exit 0, no sorry/axiom/native_decide)

**Refuted: I8 value 0 (the binary in its own row).** If z has a coefficient a_z in the row and M is taken
"over the row without the binary", value 1 is correct, but value 0 is wrong when a_z > 0.
`own_row_value_zero_refuted`: the row `x + z ≤ 4` with x in [0,10] gives M = 6. At x = 10, z = 1
(indicator off) the rewritten row reads 5 ≤ 4, so a feasible point is cut off.
True statement, `own_row_value_zero_corrected`: M' ≥ maxAct + a_z − b, i.e. M = max(maxAct + a_z − b, 0),
the row's max activity at z = 1. The worded M is enough when a_z ≤ 0
(`own_row_value_zero_nonpos_coefficient`). The `≥` mirror is the same: value 0 fails when a_z < 0
(`own_ge_row_value_zero_refuted`: `x − z ≥ 4`, M = 4, x = 0, z = 1 gives 3 ≥ 4). It is corrected with
M' ≥ b − minAct − a_z (`own_ge_row_value_zero_corrected`). Value 1 is proved (`own_ge_row_value_one`).
Code rule: compute M for value v with z fixed at 1 − v, or refuse or move a_z. IO-02.2 does not forbid
z from being in its own row.
Nothing else in I1–I9 was false.

Headline theorems (z ∈ {0,1}; InBox = lo ≤ x ≤ hi on columns with a_k ≠ 0; s = aᵀx):
- I1 `minAct_le_residual`, `residual_le_maxAct`: minAct ≤ s ≤ maxAct. A column with a_k = 0 needs no bound.
- I2 `le_row_value_one`: s + M·z ≤ b + M ↔ (z = 0 ∨ s ≤ b), where M = max(maxAct − b, 0).
- I3 `le_row_value_zero`: s − M·z ≤ b ↔ (z = 1 ∨ s ≤ b).
- I4 `ge_row_value_one`: s − M·z ≥ b − M ↔ (z = 0 ∨ s ≥ b). `ge_row_value_zero`: s + M·z ≥ b ↔ (z = 1 ∨ s ≥ b).
  Here M = max(b − minAct, 0). The mirror: `maxAct_neg` (maxAct(−a) = −minAct a) and `ge_rows_are_negated_le_rows`
  (same M; the `≤ −b` rows of −a are exactly these `≥` forms).
- I5 `eq_row_value_one`/`_zero`: both halves, each with its own M, hold ↔ (z ≠ v ∨ s = b).
- I6 `le_row_value_one_larger_M`, `le_row_value_zero_larger_M`: any M' ≥ max(maxAct − b, 0) gives the same equivalence.
  `smaller_M_cuts_off_value_one`/`_zero`: if lo ≤ hi and M' < maxAct − b, the vertex `maxVertex` (hi where a_k > 0,
  else lo) is in the box with the indicator off, and it is cut off. `smaller_M_example`: x+y ≤ 4, M' = 15, (10,10).
  So the code must round M UPWARD: take maxActivity rounded up and subtract b rounded toward −∞, or add a margin
  of a few ulps of max(|maxAct|, |b|). A double M below the exact one loses feasible points. A larger M only weakens
  the relaxation.
- I7 `example_le_row_M16` (x+y ≤ 4 on [0,10]² gives M = 16), `example_ge_row_M4` (≥ 4 gives M = 4),
  `example_slack_row_M0` (≤ 30 gives M = 0; both rewritten rows are the row and hold on the whole box for every z).
- I8 `own_row_value_one`: s + (a_z + M)·z ≤ b + M ↔ (z = 1 → s + a_z·z ≤ b). It is true with the worded M.
- I9 (a) `outside_box_fails`: the point (11,10) with z = 0 is cut off, so the equivalence holds on the box only.
  (b) `half_z_violates_row`: (10,2) with z = 1/2 meets the row and violates x+y ≤ 4. This is the big-M relaxation.
  (c) `unbounded_column_no_finite_M`: for x ≥ 0 with no upper bound and the row x ≤ 4, for every M the point
  x = max(M,0)+5 with z = 0 is cut off.
  (d) `z_two_value_one_cuts_box`: with z = 2 and value 1 the row is x+y ≤ −12, which no box point meets.
  `z_two_value_one_is_tighter`: in general the row becomes s ≤ b − M. `z_two_value_zero_is_looser`: at z = 2 the
  value-0 row holds on the whole box. The IO-02.2 check that z is binary on [0,1] is what makes the rewrite sound.

Not proved: floating-point rounding of M itself; only the exact consequence of a too-small M is proved.
The parsing and validation rows (IO-02.1, 02.2, 02.6) are not proved. Nothing about M4 tightening (§7.3) is proved.

Last 12 lines of compile.txt:
'IndicatorRows.own_row_value_zero_corrected' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.own_row_value_zero_nonpos_coefficient' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.own_ge_row_value_one' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.own_ge_row_value_zero_refuted' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.own_ge_row_value_zero_corrected' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.outside_box_fails' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.half_z_violates_row' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.unbounded_column_no_finite_M' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.z_two_value_one_cuts_box' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.z_two_value_one_is_tighter' depends on axioms: [propext, Classical.choice, Quot.sound]
'IndicatorRows.z_two_value_zero_is_looser' depends on axioms: [propext, Classical.choice, Quot.sound]
exit code: 0
Lines: IndicatorRows.lean 533; 31 `#print axioms`, all [propext, Classical.choice, Quot.sound]. Clock: 06:27–06:32, ~5 min; compile < 1 s.
