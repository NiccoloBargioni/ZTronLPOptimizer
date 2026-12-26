# PRB-01 (probing) — Lean report

Probing.lean: self-contained; 4.36.0 binary, exit 0; no sorry/axiom/native_decide; 29
`#print axioms` lines, only propext, Classical.choice, Quot.sound.
## Refuted, and the true statement proved instead
H4 as worded (z's upper bound replaced by max u0 u1 keeps exactly P's points) is false: a probe
guarantee z ≤ u holds for any u above the true bound, so the replacement can loosen.
`hull_loosening_counterexample`: x binary, z in [0,5], no rows, both probes leave z ≤ 100; the
bound 100 admits (0, 50). Proved instead (the code's rule): `hull_upper_same` / `hull_lower_same`
given `∀ b, P.xu z = some b → hmax u0 u1 ≤ b` (resp. xl, hmin); `hull_*_valid` need no condition.

## Headline theorems
- H1 `split_point`: Binary x, MFeasible P y ⇒ y x ∈ {0,1} ∧ MFeasible (fixCol P x (y x)) y;
  `split_back`: the converse for v ∈ {0,1}, with y x = v.
- H2 `both_probes_infeasible`: no point at x = 0 nor at x = 1 ⇒ no point of P.
- H3 `one_probe_infeasible_at_one(_keeps)`: probe at 1 has no point ⇒ SameMF P (fixCol P x 0),
  hence same MOptimal points, MUnbounded iff, KeepsOpt, KeepsFeas. Mirror `..._at_zero(_keeps)`.
  Nothing is assumed of the other probe: it may have ended at its work limit.
- H4 `hull_upper_valid` / `hull_lower_valid`: every MFeasible point has
  hmin l0 l1 ≤ y z ≤ hmax u0 u1; `hull_upper_keeps` / `hull_lower_keeps` (one side, no-looser
  condition): same points, optima, unboundedness. Degenerate: `hull_repeating_bound_not_tighter_upper`
  ¬(hmax b u1 < b), `..._lower` ¬(b < hmin b l1).
- H5 `edge_one_zero` (a) (x,y), `edge_one_one` (b) (x,ȳ), `edge_zero_zero` (c) (x̄,y),
  `edge_zero_one` (d) (x̄,ȳ): Binary x, y with bounds 0 and 1. y's integrality is NOT used
  (only y ≤ 1 in (a),(c), y ≥ 0 in (b),(d)). PRB-01.5 examples, hypothesis proved on each:
  `example_pack_edge` (x+y≤1), `example_imply_edge` (x−y≤0), `example_cover_edge` (x+y≥1).
- H6 `same_trans`, `edge_of_same`; `applyAll`/`AllSound` over a list of conclusions; `chain_same`
  (one line per case), `chain_edge`, `chain_keeps` (cost unchanged: `setUpper_c`, `setLower_c`),
  `chain_step_fix` (an H3 step drawn on the tightened Q).
- H7 (a) `relaxation_point_lost`: x+y≤1, x−y≤0 binaries; H3 fixes x at 0, SameMF holds, yet
  (1/2,1/2) is feasible for P's relaxation and not for the reduced one. The relaxations differ,
  so no dual postsolve can exist for this conclusion (primal-only, as MPR-01).
  (b) `continuous_column_counterexample`: 2x = 1, x continuous in [0,1]: both probes empty, x = 1/2.
  (c) `wide_integer_column_counterexample`: x ≥ 2, integer in [0,2]: both probes empty, x = 2.
  (d) `eps_row_no_exact_point` (x+y ≥ 1+ε, y ≤ 0: no exact point at x = 1), `eps_point_miss`
  ((1,0) misses by ε), `eps_bound_cost` (y ≥ ε, z ≥ M·y ⇒ z ≥ M·ε: (y,z) = 0 misses it by M·ε),
  `witness_eps_point_within_tolerance` (10⁻⁹ ≤ 10⁻⁷), `witness_eps_cost_beyond_tolerance` (10⁻³).

## Not proved
Propagator guarantees (cited: BoundTightening, FixPropagateCovering); Option sides (two statements
used); `.limit` and work counting; the clique table (PRB-02).

## compile.txt, last 15 lines
'Probing.example_imply_edge' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.example_cover_edge' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.chain_same' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.chain_edge' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.chain_keeps' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.chain_step_fix' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.relaxation_point_lost' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.continuous_column_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.wide_integer_column_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.eps_row_no_exact_point' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.eps_point_miss' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.eps_bound_cost' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.witness_eps_point_within_tolerance' depends on axioms: [propext, Classical.choice, Quot.sound]
'Probing.witness_eps_cost_beyond_tolerance' depends on axioms: [propext, Classical.choice, Quot.sound]
exit code: 0

Lines: 778. Clock: 04:23 to 04:29 CET, about 6 minutes.
