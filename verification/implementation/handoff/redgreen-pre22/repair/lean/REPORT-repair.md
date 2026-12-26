# REPORT — PRE-22 repair, Lean sections E and F

File: `BoundRulesAsBounds.lean` in this folder, 2817 lines (baseline 1906, unchanged; sections E and
F inserted before `end BoundRulesAsBounds`, 53 `#print axioms` lines appended). Compiled with
`~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean BoundRulesAsBounds.lean`: exit 0, no
warning, no `sorry`, no `axiom`, no `native_decide`, no import. Every new theorem depends only on
propext, Classical.choice, Quot.sound (or a subset). Output and axioms: `compile.txt`.
Restart 2026-12-22 00:07 UTC, file compiling 00:15 UTC, report 00:16 UTC.

## Refuted (statements of the brief that are false as worded)

1. **E3 is false without a consistency hypothesis** — `fixing_forced_needs_consistent_bounds`.
   The file's `badForcingLP`: the row x ≤ 1, bounds xl = 1 > xu = 0, x is an integer. β = 1 gives
   the least activity L = 1, so d = 1 − 1 = 0 < |1|. β is an integer, so the column is
   slack-forced, but β = 1 is outside the column's own bounds (1 > xu = 0). P has no
   mixed-integer feasible point. The problem fixed at β = 1 has the optimum x = 1. So the
   feasible sets differ and the optimum is not kept. This is the same defect as B2.
   Nearest true statement: add "β_j lies within column j's own bounds, for every fixed column j"
   (`fixing_forced_integers_same_mfeasible` and the theorems after it).
2. **F2's conclusion "fixing x_j at u_j keeps the optimum" is false without xl_j ≤ u_j** —
   `dominated_fix_needs_l_le_u`. The file's `badBoxLP` has no rows, so K and F are empty and
   their hypotheses hold. It has xl = 1 > xu = u = 0, cost 0, and an integer column. Every
   other hypothesis holds. P has no point. The problem fixed at u = 0 has the optimum x = 0.
   The per-point claim of F2 holds as worded, because a point p of the box already gives
   xl_j ≤ p_j ≤ u. Only "keeps the optimum" needs the extra hypothesis, the same one as C2's
   `hxl` (`dominated_fix_keeps_opt_with_freed_rows`).

The hand-off's two hand findings are confirmed in Lean, and so is its third point:
`end_check_keeps_opt` is proved.

## Changed against the brief, not refuted

- E1: the brief's hypothesis a_j ≠ 0 is kept in the statement but is not used. It follows from
  the others: d ≥ 0 always (`core_slack_nonneg`), so d < |a_j| gives |a_j| > 0.
- F2: "no row of K holds x_j back from rising" is stated as `MoveSafe P i j u`. For every point
  of the box that satisfies row i, the point with x_j moved to u still satisfies it. This is the
  weakest form the proof needs (box points only, moved to u only). The sign form (no up-lock on
  each row of K: A_ij > 0 ⇒ no upper side, A_ij < 0 ⇒ no lower side) implies it
  (`move_up_safe_of_signs`).
- F3: x1 is continuous (no integer column, `noInt`). The optimum 19/20 of (ii) needs that.
  The brief says nothing about integrality.
- The lower-side mirrors of E come from negating the row (`down_as_up`, `dot_neg_left`). They
  are stated as theorems.

## Theorems, section E (P3 within a slack)

Notation: for the upper side `act ≤ b` of row i, `LeastAt P i β` means β_j = xl_j where
A_ij > 0 and β_j = xu_j where A_ij < 0 (the second half of `ForcingUp`). L = Σ A_ij β_j and
d = b − L. For the lower side `r ≤ act`, `GreatestAt` is the mirror, U = Σ A_ij β_j, d = U − r.
`qabs` is |·| on Rat.

- `slack_below_step_forces_integer` (E1): take x in P's box with act_i(x) ≤ b, and a column j
  with x_j and β_j integers and d < |A_ij|. Then x_j = β_j. There is no assumption on the sign
  of d or on the other columns. Mirror: `slack_below_step_forces_integer_down`.
- `slack_bounds_distance` (E2): under the same hypotheses without integrality,
  |A_ij|·|x_j − β_j| ≤ d for every j. Mirror: `slack_bounds_distance_down`.
- `negative_slack_no_point` (E2): if d < 0, no box point satisfies the side, and P has no
  feasible point when ru_i = b. Mirror: `negative_slack_no_point_down`.
- `fixing_forced_integers_same_mfeasible` (E3, corrected): P has the upper side ru_i = b, any
  other rows and any integer set, and d may have either sign. Fix at β_j any set S of
  slack-forced columns (I j, A_ij ≠ 0, β_j an integer, d < |A_ij|), with β_j within column j's
  own bounds for j ∈ S. Then P and the fixed problem have the same mixed-integer feasible
  points.
- `fixing_forced_integers_exactly_same_mfeasible`: the same, with S equal to the set of
  slack-forced columns.
- `fixing_forced_integers_keeps_opt`: hence KeepsOpt and KeepsFeas.
- Mirrors: `fixing_forced_integers_down_same_mfeasible`, `fixing_forced_integers_down_keeps_opt`.
- `fixing_forced_needs_consistent_bounds`: refutation 1 above.
- `seen_plus_unseen_bounds_slack` (E4): |dHat − d| ≤ E and |dHat| + E < |a| give |d| < |a|, and
  so d < |a|.
- `slack_equal_step_not_forced` (E5, sharp): for any a > 0, take the row a·x ≤ a with x ∈ [0, 1]
  integer and cost −x. Then β = 0 and d = a = |A| exactly, and every other hypothesis of E3
  holds. x = 1 = β + 1 is mixed-integer optimal with cost −1, and the fixed problem drops it. The
  fixed optimum is x = 0 at cost 0, and ¬KeepsOpt.
- Helpers: `qabs_nonneg`, `le_qabs`, `neg_le_qabs`, `qabs_neg`, `qabs_lt_of`,
  `qabs_mul_of_nonneg`, `one_le_qabs_int`, `qabs_one`, `core_term_le_slack`,
  `core_slack_nonneg`, `core_distance`, `core_forced_integer`, `least_terms`, `greatest_terms`,
  `down_as_up`, `fix_set_same_mfeasible`, `stepLP_act`, `stepLP_obj`.

## Theorems, section F (a freed row judged again over the final box)

- `freed_sides_redundant_over_box_same_mfeasible` (F1): if every side in the Bool sets FL
  (lower) and FU (upper) is redundant over P's box, then P and `freeSides P FL FU` (those sides
  at ±∞) have the same mixed-integer feasible points. This is one statement, for a set of any
  size. `freed_sides_keeps_opt` gives KeepsOpt both ways.
- `end_check_keeps_opt`: suppose a run keeps P's optimum in `freeSides Q FL FU`, where Q is the
  final box with the original sides, and every freed side is redundant over Q's box (the end
  check). Then Q keeps P's optimum.
- `dominated_fix_holds_with_freed_rows` (F2, per point, as worded): assume minimisation,
  c_j ≤ 0, xu_j = u (an integer if j is an integer column), rows split into K (F i = false)
  and F (F i = true), `MoveSafe` on every row of K, and every row of F holding at every box
  point with x_j = u (F is not assumed redundant over the box). Then for every mixed-integer
  feasible p, p with x_j := u is mixed-integer feasible for P (rows of F at their sides), costs
  no more, and lies in the box with x_j fixed at u.
- `dominated_fix_holds_with_freed_rows_signs`: the same with the sign form for K.
- `dominated_fix_keeps_opt_with_freed_rows`: with xl_j ≤ u added, KeepsOpt I P (setLower P j u).
- Mirrors (c_j ≥ 0, fix at l): `dominated_fix_down_holds_with_freed_rows`, `_signs`,
  `dominated_fix_down_keeps_opt_with_freed_rows` (this one with l ≤ xu_j).
- `dominated_fix_needs_l_le_u`: refutation 2 above.
- `move_up_safe_of_signs`, `move_down_safe_of_signs`: the lock sign form implies `MoveSafe`.
- `restoring_alone_is_not_enough` (F3): M = 10^6, e = 5/10^8, the row R0: M·x0 + x1 ≤ M + 1,
  cost −x1, the final box x0 = 1 + e, x1 ∈ [0, 1].
  - (o) With R0 freed, P4's hypotheses hold for x1 (c = −1, no up-lock, xu = 1). The freed
    problem with x1 fixed at 1 has the optimum (1 + e, 1) at cost −1, and that point breaks R0.
  - (i) With R0 given back and x1 fixed at 1, there is no point.
  - (ii) With R0 kept, the optimum is x1 = 1 − M·e = 19/20 at cost −19/20.
  - (iii) R0 is redundant over x0 ∈ [0, 1], x1 ∈ [0, 1] and not over the final box.
  - (iv) Over that original box the optimum is (1, 1) at cost −1.
- `point_within_tolerance_of_box_misses_freed_row` (F4): the side 10^6·x ≤ 10^6 is redundant
  over [0, 1]. x = 1 + t with t = 9/10^8 lies outside the box, but inside the box widened by t,
  where it is feasible for the problem with the side freed. It breaks the side by
  10^6·t = 9/100.
- Helpers and examples: `relax_rows_free_sides`, `f3LP_act`, `f3LP_obj`, `pt2_0`, `pt2_1`,
  `f3LP_inbox`, `tolLP_act`. Definitions: `freeSides`, `MoveSafe`, `f3LP`, `noInt`, `pt2`,
  `tolLP`; in section E: `qabs`, `LeastAt`, `GreatestAt`, `fixSet`, `SlackForced`,
  `SlackForcedDown`, `stepLP`.

## Where each claim stops

- E1 and E3 stop exactly at d = |a_j| (E5). E1 needs both x_j and β_j to be integers. Without
  integrality, E2 bounds only the distance.
- E3 needs β_j within column j's own bounds for the fixed columns (refutation 1). E3 fixes only
  columns of one row's side, judged against that one side.
- E4 is a pure inequality on rationals. It says nothing about how dHat and E are computed in
  floating point.
- F1 speaks only of points of the box. F4 shows a point outside it by t breaks a freed side by
  |a|·t (the review finding stays open).
- F2's hypothesis on F is read over P's box at the time of P4. The end check reads the final
  box. `end_check_keeps_opt` is what links the two for an exact run. "Keeps the optimum" needs
  xl_j ≤ u (refutation 2).
- F3 shows that giving the side back without repeating the run turns a problem with an
  optimum (19/20) into one with no point. The run must be repeated with R0 kept.

## Not proved

Nothing of the brief is left unproved. Not attempted, because the brief did not ask: a
general (non-concrete) form of F4; E with a fractional β_j (section B3 covers d = 0 only); a statement about
repeating the whole run (the "repeat" loop itself is not modelled).
