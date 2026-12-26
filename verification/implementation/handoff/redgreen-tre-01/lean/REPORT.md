Model: claude-opus-5-6. `NodePropagation.lean`: 1465 lines, exit 0, no error or warning, no sorry/axiom/native_decide/import; 57 `#print axioms`, only the three allowed.

**Refuted as worded, and what is true instead**
1. N5, the rule with the REPORTED objective: `N5_reported_rule_cuts_the_optimum`. min x − w/10⁷, one reduced cost −1e-7, w up to 3·10⁷: z_reported 0, safe −3; incumbent 1 = cutoff; the rule says x ≤ 1 and cuts off the optimum (x = 2, value −1). The inequality fails by exactly ε(u−l) = 3. True: `N5_safe_rule` (z ≤ dualBound(y), any y), `N5_inequality_with_error` (fails by at most the error of z), `N5_reported_not_below_safe` (reported z of a feasible point is never below the safe one).
   Trap: z and d must come from the SAME y. `N5_bound_of_other_multipliers_cuts_the_optimum`: a better valid bound of another y cuts the optimum. So `rootBound`/`node.bound` (maxima over LPs) are NOT a z; use min(objective, dualBound) of the LP that gave d.
2. N4, old z and new bounds. Bound moved UP (l' ≥ l): VALID, only looser (`N4_old_z_tighter_bound`; at the upper bound u' ≤ u, `N4_rule_upper`). Bound LOOSER than the LP's (l' < l): INVALID, `N4_looser_bound_cuts_a_point`. The code's test |value − current lower| ≤ 1e-6 rejects that case when the LP value sits at l (integer bounds differ by ≥ 1).
3. N4, other columns: every point worth having must lie in the box of the LP that gave z, else `N4_point_outside_lp_box_is_cut`. It holds when that box is valid below the cutoff used (`N4_rule_lower_below`, `N4_rule_upper_below`).
4. N4, a fractional l_j: l + floor(room) cuts a good point (`N4_fractional_bound_cuts_a_point`); true: floor of the sum (`N4_rule_fractional_bound`). I found no general inward rounding of integer columns' bounds in the sources (grep, not a full read): round first, or skip such a column.
5. N6(c), "+∞" for a node closed with G valid only below c, or a cutoff older than G's: `N6c_infinity_overclaims`. True: claim c (`N6c_closed_node`), at most the smallest cutoff G was tightened with (`N6c_claim_smaller_cutoff`).
6. N2/N8(d), G as a feasibility test: `N2_global_bounds_are_no_feasibility_test`; with inexact z even a BETTER point can be outside G (`N8d_better_point_outside_G`). Admit by the problem as given, never by G.
7. N7, a node's bound written into G: `N7_node_bound_is_not_global`.

**What the code must do (my reading of the sources, not Lean)**
- The EXISTING node rule has gap 1: `applyReducedCostFixing` uses `cutoff − parent.objective`. The state built for the root also holds `rootObjective`. `fixedAway` then claims "at least the cutoff" for the removed points, which is unproved too. Its 1e-9 covers an error of z up to 1e-9·d only (`N4_rule_lower`). `NodeState` has no checked bound: one is needed.
- Any node LP run on G ∩ changes proves only min(LP bound, c) (`N6_node_bound_with_G`), also when `.infeasible`. Today `.infeasible` hands over nothing (+∞), and `fixedAway` is set only when the node's own changes differ. Simplest repair: when the fixing rule writes into G, record `handedOver(cutoff)` in the tree's pruned bound once (`N6c_final_claim`). Under an objective step `handedOver` is +∞ by its own argument, not covered here.

**Proved**
- N1 `N1_validFor_same_set`, `N1a_points_below_kept`, `N1b_incumbent_optimal`, `N1_minimum` (= min(c, min over F∧T), attained); `N1_cutoff_below_incumbent`: with a cutoff below the incumbent's value, optimal only within the difference.
- N2 `N2_both_validFor`, `N2_both_validBelow`, `N2_later_cutoff`, `N2_two_cutoffs` (valid below the smaller), `N2_looser`, `N2_looser_below`, `N2_mixed`.
- N3 `N3_implied_is_valid` (`_below`), `N3_row_upper` (one row, a > 0, with the floor and ε ≥ 0), `N3_example` (bounds 3 and 2, both attained).
- N4 `N4_inequality_lower/upper`, `N4_strict_room`, `N4_rule_exact`: valid below the cutoff AND for f ≤ cutoff; `N4_edge_point_kept`; `N4_rule_lower/upper`: general form (l' ≥ l, a reduced cost at most the true one, z too large by ≤ t·d); `N4_tolerance_only_loosens`; cuts: `N4_cut_keeps_points`, `N4_rule_with_cuts`.
- N5 `N5_wrong_sign_term`: the error is ε(u−l).
- N6 `N6a_derived_on_node`, `N6b_merge_same_points`, `N6b_merge_below`, `N6b_children`, `N6c_crossed_is_empty`, `N6c_hand_over` (through `cutoff_hand_over_rule`), `N6d_tightened_lp`, `N6e_children_without_continuous`.
- N8 (a) `N8a_stopped_anywhere`; (d) `N8d_outside_G`: with exact z, a point outside G has value ≥ c.

**Not proved**: floating point; that the propagator computes implied bounds correctly (a hypothesis; N3 has one row form, not the lower or negative ones, which are in `ImpliedFreeColumns.lean`); that reported reduced costs equal c − Aᵀy (a larger one is not covered); `dualBound` with a missing column side (no number: skip the rule; a bound from a reach box holds only inside it). N8(b) is cited from `BoundTightening.lean`: `floor_round_valid`, refuted beyond ε by `floor_round_invalid_beyond_eps`. N8(c), the 5%, is a measurement.

**compile.txt, last 12 lines** (each `N…` line: only propext, Classical.choice, Quot.sound, or no axiom)
N6c_hand_over: [propext, Classical.choice, Quot.sound]
N6c_claim_smaller_cutoff: [propext, Classical.choice, Quot.sound]
N6_node_bound_with_G: [propext, Classical.choice, Quot.sound]
N6c_final_claim: [propext, Classical.choice, Quot.sound]
N6d_tightened_lp: none
N6e_children_without_continuous: none
N8a_stopped_anywhere: none
N8d_outside_G: [propext, Classical.choice, Quot.sound]
N6c_infinity_overclaims: [propext, Classical.choice, Quot.sound]
N7_node_bound_is_not_global: [propext, Classical.choice, Quot.sound]
N8d_better_point_outside_G: [propext, Classical.choice, Quot.sound]
exit 0
Clock: 12:27 to 12:34.
