# PROGRESS (MILPReduction.lean)

Started 2026-12-22 01:48 CET.

- 01:50 compiles: preamble (copied from BoundRulesAsBounds.lean), G1 (`g1_same_relaxation`,
  `g1_relax_rows`), workhorse `expands_of_back_and_forth`, G5 (`expands_refl`,
  `expands_trans`, `opt_exists_trans`, `expansion_integral`, `set_continuous`).
- next: G2 (P6), G4, G3.
- 01:52 compiles: G2 (a) `p6_back_free` (core `p6_back`), (b) `p6_fwd`, (c) `p6_expands_free`,
  (d) `p6_expands_of_implied`, `p6_expands_implied_feasible`, `p6_expands_implied_box`.
- next: G2 (e) counterexample, G4, G3.
- 01:53 compiles: G2 (e) `p6_integer_counterexample`; G4 (a) `fixed_fractional_no_mfeasible`,
  (b) `snap_act_bound`, `snap_obj_bound`, (c) `snap_row_miss`.
- next: G3 (P8) and its two counterexamples.
- 01:55 compiles: G3 `p8_back`, `p8_fwd`, `p8_expands`, `p8_expands_pos`,
  `p8_both_integer_counterexample`, `p8_mixed_counterexample`.
- 01:56 whole file compiles, exit 0, 26 `#print axioms` lines (propext, Classical.choice,
  Quot.sound only); compile.txt written. Next: REPORT.md. DONE after that.
- 01:56 REPORT.md written. Done.
