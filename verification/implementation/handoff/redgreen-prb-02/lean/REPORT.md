# PRB-02 (clique table) — Lean report: CliqueTable.lean, 973 lines, compiles clean (exit 0)
## Refuted as worded, and what is proved instead
1. C1 (d), second half: "a continuous column in [−1, 1] among the −1 entries: a counterexample
   to exclusivity" is FALSE. `continuous_neg_still_exclusive`: for x + y − w ≤ 0, x, y in [0, 1],
   w in [−1, 1] continuous, x, y, w̄ are pairwise exclusive; generally `row_le_exclusive` needs only
   y ≥ 0 on the +1 entries and y ≤ 1 on the −1 entries (lval w̄ = 1 − w ≥ 0). Nearest true:
   `continuous_pos_not_exclusive` (w in [−1, 1] among the +1 entries: x + y + w ≤ 1 at (1, 1, −1),
   x and y not exclusive, the clique sum still holds) and `wide_neg_not_exclusive` (−1 entry with
   bounds [−1, 2]: x + y − w ≤ 0 at (1, 1, 2)). In the [−1, 1]/−1 case "no continuous column"
   guards the merge: fractional values break C2 (`half_literals_counterexample`).
2. C4, first half, as worded ("C ⊆ D, D ∈ T") admits D = C and is then FALSE:
   `share_lost_when_C_is_D` (T = [{a, b}], C = D: a, b share a clique of T, none of T without C).
   Proved with D ≠ C (as lists; the table stores each sorted clique once): `share_without_contained`.
## Headline theorems
- C1 (a) `row_le_clique`: ru + |Neg| = 1, Σ_Pos y − Σ_Neg y ≤ ru ⇒ Σ_Pos y + Σ_Neg (1 − y) ≤ 1 (no
  bound, no integrality used). `row_le_exclusive`: the literals pairwise exclusive (List.Pairwise).
- C1 (b) `row_ge_clique`, `row_ge_exclusive`: |Pos| − rl = 1, row ≥ rl ⇒ x̄ on Pos, x on Neg.
- LP row: `act_pm_row` (±1 row: act = Σ_Pos y − Σ_Neg y), `lp_row_le_valid`, `lp_row_ge_valid`.
- C1 (c) `ex_packing`, `ex_x_minus_y`, `ex_cover`, `ex_partition_le`, `ex_partition_ge_test`,
  `ex_partition_ge_not_clique` (1,0,0), `ex_le_two_test`, `ex_le_two_not_clique` (1,1).
- C1 (d) `coef_two_clique` (2x + y ≤ 1, x ≥ 0 ⇒ clique {x, y}; the ±1 test misses it, nothing
  false), `coef_two_fixes`; sign-count test unsound off ±1: `sign_test_unsound_minus_two`
  (x + y − 2z ≤ 0 at (1,1,1)), `sign_test_unsound_half` (x/2 + y/2 ≤ 1 at (1,1)).
- C2 `sum_le_one_of_pairwise` (0/1 values pairwise ≤ 1 ⇒ sum ≤ 1); `clique_of_pairwise_exclusive`
  (nodup literals on 0/1 columns, distinct pairs exclusive ⇒ clique). (a) `half_values_counterexample`,
  `half_literals_counterexample`; (b) `repeated_literal_counterexample` ([x, x], y x = 1, sum 2);
  (c) `lval_compl` (= 1), `compl_exclusive`, `clique_with_both` (others at 0).
- C3 `self_not_exclusive` (lval a = 1 ⇒ ¬ Exclusive a a), `exists_self_not_exclusive`.
- C4 `share_without_contained` (filter out every copy of C; D ∈ T, D ≠ C, C ⊆ D);
  `grow_clique` (clique C at y, ℓ ∉ C exclusive to all, 0/1 ⇒ ℓ :: C clique and nodup, via C2);
  `adjacent_exclusive` (Adjacent ⇒ Exclusive); `merged_clique_sound`, `merged_valid` (nodup D,
  distinct pairs Adjacent in a Valid table, binary columns ⇒ D Valid).
- C5 `holds_in_reduced` (any property of the kept columns' values transfers through
  hE: MFeasible Q I' z → MFeasible P I (E z) ∧ ∀ k, E z (keep k) = z k), `litIneq_in_reduced`
  (Σ c·lval ≤ r), `clique_in_reduced`, `valid_in_reduced`; hE is cited from MILPReduction.lean
  (`Expands`, `p6_expands_free`, `p8_expands`, `expands_trans`). keep's injectivity not needed.
  Stops: `removed_edge_example` (x0 + x1 ≤ 1, x0 fixed at 1, removed: the edge needs E's value
  of x0 to fix x1 = 0; Q's row x1 ≤ 0 keeps it; dropping the edge claims nothing false).
## Not proved
The code (sorting, `cliquesOf`, merge walk, mergeLimit, order independence); the expansion
property of the real rules (cited); no general theorem for removed-column edges (example only).
## compile.txt, last 15 lines
```
'CliqueTable.clique_with_both' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.self_not_exclusive' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.exists_self_not_exclusive' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.share_without_contained' depends on axioms: [propext]
'CliqueTable.share_lost_when_C_is_D' depends on axioms: [propext, Quot.sound]
'CliqueTable.grow_clique' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.adjacent_exclusive' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.merged_clique_sound' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.merged_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.holds_in_reduced' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.litIneq_in_reduced' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.clique_in_reduced' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.valid_in_reduced' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueTable.removed_edge_example' depends on axioms: [propext, Classical.choice, Quot.sound]
exit code: 0
```
43 `#print axioms` lines; no sorry/axiom/native_decide/import. 973 lines. Clock 04:23–04:32 CET.
