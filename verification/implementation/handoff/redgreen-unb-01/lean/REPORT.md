# UNB-01 Lean report — UnboundedInteger.lean
**Refuted:** nothing. U1 to U5 are all true as worded and proved as worded. Nothing was weakened.
Terms: MIFeasible = RayCheck's `Feasible` plus integer values on I. ExactRay = `Recedes`,
`RowRecedes` on every row, and cᵀr < 0. MIUnbounded = for every M, a MIFeasible x with cᵀx < M.
- `u1_steps_feasible`, `u1_cost_below`, `u1_unbounded`: a MIFeasible x and an ExactRay r with
  integer r_j on I make x + k·r MIFeasible for every natural k, at costs below every M.
- `common_denominator`: every f : Fin n → Rat has a natural q > 0 with every q·f_j an integer.
- `u2_integer_ray`, `u2_steps`: for an ExactRay r, q·r is an ExactRay with integer entries
  everywhere, and x + (k·q)·r is MIFeasible with cost below every M.
- **`mi_unbounded_of_point_and_ray`**: a MIFeasible x and an ExactRay r give MIUnbounded. This
  is the final theorem; it takes only x and r.
- `u3_same_set`: MIFeasible (P.withCost c') x ↔ MIFeasible P x (by definition, `Iff.rfl`).
- `u3_infeasible_not_unbounded`: with no MIFeasible point, the problem is not MIUnbounded.
- `u3_answer_table`: given an ExactRay, a point from the zero-cost search proves `unbounded`,
  and "no point" from that search proves no point and not unbounded.
- `u4a_unbounded`: row x+y=1: (1,0,0) MIFeasible, (0,0,1) ExactRay of cost −1, MIUnbounded.
- `u4b_infeasible`: row 2x+2y=1: (0,0,1) ExactRay, (1/2,0,0) relaxation-feasible, the
  relaxation is unbounded, and no point is MIFeasible (a parity argument over Int).
- `u5a_tolerance_proves_nothing`: (1, 1/1000000) meets the row exactly but misses y ≤ 1 by
  1/1000000, so it is not an ExactRay. It is `Normalized` and passes RayCheck's `PassesAll`
  with τ = 1/1000000. (0,0) is MIFeasible. Every relaxation point costs at least −1000000, so
  neither the relaxation nor the integer problem is unbounded.
- `u5b_ray_of_the_wrong_problem`: x, y ≥ 0 with rows x − y ≤ 0 and y ≤ 1. (1,1) is an ExactRay
  once y ≤ 1 is dropped, and the dropped problem is MIUnbounded. (0,0) is MIFeasible in the
  full problem, (1,1) fails y ≤ 1's condition, and the full problem costs at least −1.
- `u5c_point_must_be_integer`: U4 (b): a relaxation point, an ExactRay, not MIUnbounded.
- `u5d_half_step`: one integer column x ≥ 0. (0) is MIFeasible and (1/2) is an ExactRay, but
  0 + 1·(1/2) is not MIFeasible; 0 + 1·(2·(1/2)) is.
**Not proved.** The design's sentence speaks of "rational data" and of an unbounded relaxation
with no ray in hand. That is Meyer's theorem, and this file does not prove it. The file proves
the form with an exact ray in hand, which is what the code has (`rayCheck` at tolerance 0). It
says nothing about irrational data, which `Rat` cannot state. U5 (a) shows that `unbounded` is
only as good as the ray check is exact. Taken from RayCheck.lean under the same names, not
proved again: the definitions, `keeps_bounds`, `dot_along`, `row_keeps`, `exists_step`,
`recedes_scale_iff` and `dot_scale`. `v3`, `ob3`, `fin3` and `sumN_three` come from DualBound.lean.
compile.txt, last 12 lines (each axiom line reads `depends on axioms: [propext, Classical.choice, Quot.sound]`):
'UnboundedInteger.u2_steps' depends on axioms: [propext, Classical.choice, Quot.sound]
'UnboundedInteger.mi_unbounded_of_point_and_ray' depends on axioms: [...same three]
'UnboundedInteger.u3_same_set' depends on axioms: [...same three]
'UnboundedInteger.u3_infeasible_not_unbounded' depends on axioms: [...same three]
'UnboundedInteger.u3_answer_table' depends on axioms: [...same three]
'UnboundedInteger.u4a_unbounded' depends on axioms: [...same three]
'UnboundedInteger.u4b_infeasible' depends on axioms: [...same three]
'UnboundedInteger.u5a_tolerance_proves_nothing' depends on axioms: [...same three]
'UnboundedInteger.u5b_ray_of_the_wrong_problem' depends on axioms: [...same three]
'UnboundedInteger.u5c_point_must_be_integer' depends on axioms: [...same three]
'UnboundedInteger.u5d_half_step' depends on axioms: [...same three]
exit code: 0
757 lines. No sorry, axiom, native_decide, import or warning; built with the 4.36.0 binary. Clock: ~7 min.
