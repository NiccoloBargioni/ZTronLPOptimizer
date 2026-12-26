# CUT-23 Lean report: CliqueCuts.lean

## Refuted, and what was proved instead
- K5 (b), read as ONE non-binary column beside binaries: REFUTED. With x, y binary, w continuous in [0, 1] and rows x+w, y+w, x+y ≤ 1, the cut x+y+w ≤ 1 holds at every feasible point (`one_continuous_cut_valid`); two continuous beside one binary are safe too (`two_continuous_cut_valid`).
  True statement: with all three columns not binary, (1/2, 1/2, 1/2) is feasible and violates the cut by 1/2 (`three_continuous_cut_off`). General reason, `one_fractional_clique`: no repetition, pairwise exclusive, every value 0 or 1 except one literal of value ≤ 1, then the clique holds. It takes three non-binary columns to break the cut.
- Nothing else was refuted. Added limit for K4: without "C without repetition", [x, x] ⊆ {x} fails (`contained_repeated_counterexample`).

## Headline theorems
- K1 `lsum_eq_cut`: Σ lval = Σ_Plain y − Σ_Compl y + |Compl|. `clique_iff_cut`: CliqueAt y C ↔ the cut Σ_Plain − Σ_Compl ≤ 1 − |Compl|. `ex_cut_x_ybar`, `ex_cut_xyz`, `ex_cut_xbar_ybar`: the examples of row CUT-23.3.
- K2 `binary_zeroOne`: integer with bounds 0 and 1 gives 0 or 1 at every mixed-integer feasible point. `greedy_step`: appending a literal the code admits (adjacent to every member, the complement of none) keeps no repetition and pairwise adjacency.
- K2 `growFrom_inv`, `growClique_inv`: the invariant holds through a walk in any order. `cut_valid`, `growClique_cut_valid`: valid table, binary columns and the invariant give a cut that holds at every mixed-integer feasible point.
- K2, the complement test is not needed for validity (`greedy_step_adj`, `noCompl_cut_valid`). A clique with x and x̄ has the cut x − x + z ≤ 0, i.e. z ≤ 0 (`cut_with_both`): a valid fixing, not a sum cut, so leaving it out loses no validity.
- K3 `k5_table_holds`: each table clique holds where the ten rows hold. `k5_greedy`: all pairs are adjacent and growClique from x0 takes all five (`decide`). `k5_cut_form`: the cut is Σx ≤ 1.
- K3 `k5_half_cut_off`: (1/2, …, 1/2) satisfies the rows and violates the cut by 3/2. `k5_binary_satisfies`: no 0/1 point satisfying the rows violates it. `k5_max_is_one`: the 0/1 maximum of Σx is 1, attained at e0.
- K4 `lsum_le_of_sub`: Σ_C ≤ Σ_R for C without repetition, C ⊆ R, R's literals ≥ 0. `contained_adds_nothing`: so C's cut holds wherever R holds, and the skip loses no violated cut. `contained_negative_counterexample`: R = {x, y}, C = {x} at (3/2, −1/2).
- K5 (a) `wrong_edge_cuts_off_feasible`: x, y, z binary, row x+y ≤ 1. Edge {x, y} is valid; the wrong edge {y, z} gives y+z ≤ 1, violated at the feasible point (0, 1, 1). K5 (b): `triT_valid`, `triD_greedy`, and the theorems above.

## Not proved
- The 0.05 threshold and ordering, the 1e-6 test, `limit`, floating point. These change which cuts are kept, not whether a cut is valid.
- K3's 2.5 as the relaxation's optimum: only the point and its value are proved. K3 uses a point predicate (`K5Rows`), not an `LP`; K5 (a) and (b) use `LP`.

## compile.txt (last 12 lines)
'CliqueCuts.lsum_le_of_sub' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.contained_adds_nothing' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.contained_negative_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.contained_repeated_counterexample' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.wrong_edge_cuts_off_feasible' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.triT_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.triD_greedy' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.three_continuous_cut_off' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.one_continuous_cut_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.two_continuous_cut_valid' depends on axioms: [propext, Classical.choice, Quot.sound]
'CliqueCuts.one_fractional_clique' depends on axioms: [propext, Classical.choice, Quot.sound]
exit code: 0

931 lines; no error or warning, exit 0; no sorry, axiom or native_decide; 31 `#print axioms`, only propext, Classical.choice, Quot.sound. Clock: 04:48 to 04:55, about 7 minutes.
