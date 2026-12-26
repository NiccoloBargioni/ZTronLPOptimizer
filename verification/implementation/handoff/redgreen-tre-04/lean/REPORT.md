# TRE-04, Restarts.lean

Model: claude-opus-5-6. `Restarts.lean` compiles with the 4.36.0 binary, exit 0, no `sorry`,
no `axiom`, no `native_decide`; axioms used: propext, Classical.choice, Quot.sound at most.

## Refuted as worded, and the nearest true statement

1. R3 (i), row TRE-04.2 ("reduced then expanded: the same objective").
   - A dominated column (P4, dual fixing) changes the point AND the objective:
     `R3_dominated_round_trip_refuted` (value 0 comes back as −1).
   - A merged column (P8) changes the point, not the objective: `R3_merged_round_trip_refuted`.
   - True: `R3_reduces_round_trip` (feasible, value not higher, for steps that `Reduces`),
     `R3_section_round_trip` (same point, same value, for sections),
     `R3_expand_then_reduce` (start from the reduced side).
2. R3 (ii), row TRE-04.4 ("the incumbent through reducePrimal").
   - `R3_reduced_point_infeasible`: P8's domination case, x + t >= 1 with t fixed at 0. The
     incumbent (0, 1) reduces to an infeasible point and expands to an infeasible one.
     `R3_optimal_point_reduced_infeasible`: the same for an optimal incumbent.
   - `R3_rebased_incumbent_is_a_false_cutoff`: its value in the new problem is 0, the optimum is
     1; used as a cutoff it closes the new problem at once.
3. R3 (iii). `R3_incumbent_outside_G`: x* need not be in F ∧ G when G is valid below c only.
   True when G is valid UP TO c: `R3_incumbent_in_G_up_to`.
   What the search can rest on: `R3_search_rests_on`.
4. R5 "does not fall when bounds only tighten": `R5_share_falls_when_bounds_cross` (crossed
   bounds are not `==`: the share goes from 1 to 0, the row's difference to −1).
   True for bounds that do not cross: `R5_share_monotone`, `R5_row_count`.

Where the claims stop, as the brief expected: `R1_restarted_problem_can_be_empty`,
`R1_restarted_minimum_can_be_worse`, `R4_cutoff_cut_is_not_valid`,
`R4_local_cut_loses_the_optimum`, `R6_shifted_row_cuts_the_optimum`,
`R6_dropped_term_cuts_the_optimum`.

## Which steps are sections (e ∘ r = id on F, r maps F into F')

| Step | r x feasible | same value | same point | Theorem |
|---|---|---|---|---|
| bounds, coefficients, redundant or duplicate rows | yes | yes | yes | `R3_same_points_is_section` |
| fixed column, forced column, free singleton, doubleton (value determined by the others) | yes | yes | yes | `R3_determined_column_is_section`, `R3_round_trip_iff_determined` |
| merged columns (P8) | yes | yes | no | `R3_merged_round_trip_refuted` (one example) |
| dominated column (P4) | yes | no, not higher | only if it was at the bound | `R3_dominated_column_reduces` |
| duplicate columns, domination case (P8) | NO | no | no | `R3_reduced_point_infeasible` |

The table's rule names are my reading of the Swift comments and of
`DuplicateColumns.lean`; the Lean theorems are about the abstract steps. Slack columns (P5)
are not in the file: `Presolve.reducePrimal`'s comment says the slack need not come back with
the value it had.

## Proved as stated

- R1: `R1_points_below_kept`, `R1_incumbent_optimal`, `R1_new_point_optimal`; added `R1_bound`
  (a bound b of F ∧ G is min(c, b) for F) and `R1_step_cutoff` (cutoff below the incumbent).
- R2: `R2_same_optimum`, `R2_optimal_expands`, `R2_infeasible_iff`, `R2_compose`, `R2_chain`
  (n steps), `R2_two_restarts` (P0 → P1 → P2), `R2_restart_chain` (n restarts with cutoffs),
  `R2_chain_claims`.
- R4: `R4_removing_cuts`, `R4_derived_bound`, `R4_derived_bound_below`, `R4_restart_without_cuts`.
- R5: `R5_range`, `R5_example` (n0 = 8, k = 4, 1/2), `R5_no_free_column`.
- R6: `R6_row_carried` (a row is valid in the new space when read through e).
- R7: `R7_drop_open_nodes`, `R7_through_presolve`; added `R7_bound`, `R7_bound_from_nodes`.

Not proved: floating point; that each Swift rule is sound (a hypothesis here); that restarts end
or pay; pseudocosts.

## What the Swift author must do differently from the rows

1. **TRE-04.4: do not carry the incumbent through `reducePrimal`.** Keep its point in the
   ORIGINAL columns, with its value c as the cutoff of the new search. A new point below c is
   expanded through the whole chain and admitted on the original. If the reduced point is wanted
   as a hint, test it as any candidate; its reduced value must never become a cutoff.
2. **The search may start with a cutoff and no point of its own.** "Infeasible" or "no point
   found" in the restarted problem means "the carried incumbent is optimal" (within the gap when
   the cutoff is below its value), never "infeasible".
3. **The dual bound after a restart is `max(L, min(c, b))`**: L the bound proved before, b the new
   search's. Not b alone: it can lie above the optimum (`R1_restarted_minimum_can_be_worse`).
4. **TRE-04.2's test is false as written** for P4 and P8 steps. Test instead: (a) a feasible point
   of the LAST problem, expanded, is feasible on the original with the same objective, and
   reducing it gives it back; (b) an original point, reduced then expanded, has the same objective
   only when every step is a section or a merge; with dominated columns: feasible and not worse;
   with P8's domination case nothing is owed.
5. **Objective values must be in the original's units in every problem of the chain** (constant
   included), or c must be shifted at each step.
6. **Each G belongs to its own problem's columns.** Intersect G2 with P1, not with P0; cutoffs may
   only fall along the chain.
7. **TRE-04.3: only global cuts may have fed G.** A bound from a local cut must not be in it. A
   bound from a cutoff cut is allowed, valid below that cutoff.
8. **TRE-04.1: return before asking the share when some bound pair has crossed** (the tree is then
   closed below the cutoff), or count over the columns free at the start, which cannot go negative.
9. **TRE-04.4: empty the dual-proof pool and any stored row**, or carry each row through e with
   the removed columns' share moved into the constant. Renumbering alone is wrong.
