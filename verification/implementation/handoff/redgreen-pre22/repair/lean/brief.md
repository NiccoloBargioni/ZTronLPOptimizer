# Lean brief: the two repairs of group PRE-22 (bound rules in mode `.boundsOnly`)

You extend one Lean 4 file with two new sections of exact-arithmetic proofs. Nothing else.

## Rules (the owner's; not negotiable)
- Work only in `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/repair/lean`. Write nothing anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`.
- The file to extend is `BoundRulesAsBounds.lean` in that folder (a copy of the committed file, 1906 lines, namespace `BoundRulesAsBounds`, core Lean only). Append your sections before `end BoundRulesAsBounds`; change nothing that is there, reuse its definitions and lemmas (the problem, `MFeasible`-style predicates, `KeepsOpt`, the sums, sections A, B, B5, C, C5).
- Compile ONLY with the binary `~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean BoundRulesAsBounds.lean`. Never call `lean`, `lake` or `elan` from the PATH (the launcher downloads). No Mathlib, no imports beyond what the file has. No `sorry`, no `axiom`, no `native_decide`. Rationals, exact.
- A statement of mine that is false is a result: refute it with a concrete counterexample theorem, say so first in your report, and prove the nearest true statement. Do not bend a statement silently.
- End with: the file compiling with exit 0 and no warning about `sorry`; `compile.txt` (the command, its output, the exit code, and the output of `#print axioms` for each headline theorem: only `propext`, `Classical.choice`, `Quot.sound` are acceptable); `REPORT-repair.md`: each theorem by name with its statement in words, what was refuted, where each claim stops.

## Background
In mode `.boundsOnly` a presolve changes bounds and removes nothing. P2 frees a row side that no point of the working box can violate. P3: a row `Σ a_j x_j ≤ b` whose least activity L over the box equals b forces every column to the bound that attains L; the rule fixes the columns there. P4 fixes a column that no kept row holds back (locks are read on rows with a finite side only, so a freed row is no lock). A review found two defects; these sections prove the repairs.

## Section E. P3 within a slack: an integer column is forced only below one step
The code calls a row forcing when d = b − L is of rounding size, not only when it is 0. Notation for the upper side: β_j = l_j where a_j > 0 and u_j where a_j < 0, L = Σ a_j β_j, d = b − L. (Mirror for the lower side with the greatest activity U and d = U − rl; state the mirror too or derive it by negating the row, whichever is honest and short.)

- E1 `slack_below_step_forces_integer`: x in the box with `Σ a_j x_j ≤ b`; a column j with a_j ≠ 0, x_j an integer, β_j an integer; d < |a_j|. Then x_j = β_j. (No assumption d ≥ 0, no assumption on the other columns.)
- E2 `slack_bounds_distance`: under the same hypotheses without integrality, |a_j|·|x_j − β_j| ≤ d for every j; in particular d < 0 leaves no point (`negative_slack_no_point`).
- E3 `fixing_forced_integers_same_mfeasible`: a problem with any other rows and an integer set; fixing at β_j exactly those integer columns j of the row with d < |a_j| (integer β_j) leaves the set of mixed-integer feasible points unchanged, whatever d is. Hence the optimum is kept (use the file's `KeepsOpt` or its equivalent).
- E4 `seen_plus_unseen_bounds_slack`: the float guard. For rationals dHat, d, E, a: |dHat − d| ≤ E and |dHat| + E < |a| give |d| < |a|, hence d < |a|.
- E5 where it stops, sharp: `slack_equal_step_not_forced`: a concrete row with d = |a_j| and a mixed-integer feasible point with x_j = β_j + 1 (or − 1), which fixing x_j = β_j drops, and an objective under which the optimum is lost. (Section B5 has `forcing_within_slack_loses_optimum`; make this one sharp at d = |a_j|.)

## Section F. A row freed by P2, judged again over the final box
After P2 freed a side, a later rule can move a column out of the box the side was judged on (a crossing inside the tolerance gives the column a value outside its bound). The repair: at the end of the run every freed side is judged again over the final box; if one is no longer redundant, the whole run is repeated with that row kept. These are the claims it rests on.

- F1 `freed_sides_redundant_over_box_same_mfeasible`: a box B, rows R, a set F of row sides. If every side in F is redundant over B (no point of B violates it), the problem (B, R with the sides of F set to ±∞) has exactly the mixed-integer feasible points of (B, R). (Section A has the one-side form; this is the form for a set, any size, in one statement.)
- F2 `dominated_fix_holds_with_freed_rows`: the claim that makes the end check enough for P4. Minimisation, c_j ≤ 0, u_j finite (an integer where j is an integer column). The rows are K ∪ F. No row of K holds x_j back from rising: stated as, for every row of K, a point that satisfies it still satisfies it after x_j is raised (give the sign form too if the file's lock lemmas use it). Every row of F is satisfied by every point of B whose x_j equals u_j. Then for every mixed-integer feasible p of (B, K ∪ F), the point p with x_j := u_j is mixed-integer feasible for (B, K ∪ F) and costs no more. Conclude that fixing x_j at u_j keeps the optimum of the problem WITH the rows of F at their sides. Note what is NOT assumed: that the rows of F are redundant over all of B. State the mirror (c_j ≥ 0, fixing at l_j).
- F3 `restoring_alone_is_not_enough`: the plain repair "give the side back at the end" is refuted. Concrete, exact: M = 10^6, e = 5/10^8; columns x0, x1; the final box has x0 = 1 + e (moved there by another rule), x1 in [0, 1]; row R0: `M·x0 + x1 ≤ M + 1`; cost −x1. With R0 freed, P4 fixes x1 = 1. Show: (i) the problem (x0 = 1 + e, x1 = 1, R0) has no point; (ii) the problem (x0 = 1 + e, x1 in [0, 1], R0) has the optimum x1 = 1 − M·e = 19/20, cost −19/20; (iii) R0 was redundant over the box x0 in [0, 1], x1 in [0, 1] and is not over the final box. So the run must be repeated with R0 kept.
- F4 where it stops, `point_within_tolerance_of_box_misses_freed_row`: F1 speaks of points of B. A point outside B by t in one column (the incumbent rule admits such a point for t within the bound tolerance) can violate a freed side by |a|·t: concrete, with a = 10^6, t = 9/10^8. (This is a review finding that stays open; the theorem marks the edge of F1.)

## Hand back
The path of the file, the last lines of `compile.txt`, the theorem list, anything refuted. Minutes and what you did not prove.
