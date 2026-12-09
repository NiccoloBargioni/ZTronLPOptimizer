/-
  NodeBound.lean — exact-arithmetic mathematics behind a node's bound in branch and bound
  (SPECIFICATION-v0.2.md §4.4, step STB-03.5), written for the fix pass of the closing review
  of group STB-03 (verification/implementation/handoff/review-stb03-group/report.md,
  findings 3 and 9).

  Everything here is over `Rat`; there is no floating point.  Core Lean only (no Mathlib).
  Check with:  lean verification/lean/NodeBound.lean

  The model.
  * Points are of any type `α`; the objective is `f : α → Rat`.
  * A box is a predicate `B : α → Prop` (the points that meet the node's bounds and the rows).
    `Sub B' B`: every point of `B'` is a point of `B` (a child's box, or the node's box as
    reduced-cost fixing tightened it, inside the node's box).
  * `IsBound f B b`: `b` is a lower bound of the objective on `B`.

  Map: theorem → finding → code it backs.
  * L4 `max_of_bounds`, `bound_of_sub_box`, `weaker_is_a_bound` — the larger of two valid lower
    bounds of a box is one, and a bound of a box is a bound of every box inside it.
  * L4 `node_bound_rule` — finding 3: the node's bound `max(inherited, min(objective, checked))`
    is a bound of the node's (tightened) box and is never below the bound the node came with
    (`NodeLPResult.nodeBound(objective:parent:)`).
  * L4 `cutoff_hand_over_rule` — finding 3 at a `.cutoff` answer:
    `min(cut, max(inherited, checked))` is a bound of the node's box, and it is at least the
    inherited bound when that is below the cutoff (`TreeSearch.solveAndExpand`, `.cutoff`).
  * L4 `child_bound_rule` — the children's `max(nodeBound, probe)` (`TreeSearch.expand`).
  * Finding 9 `child_minimum_not_below_parent_minimum`, `probe_below_objective_fits_every_gain`
    — a child's minimum is at least its parent's (its box is inside), so its gain over the
    parent's objective is never negative; and a probe's bound at or below the parent's
    objective is a valid bound for every gain whatever: it measures none
    (`TreeSearch.chooseBranch`: no pseudocost observation from such a probe).

  Nothing here is weakened.
-/

namespace NodeBound

/-- `B'` lies inside `B`. -/
def Sub {α : Type} (B' B : α → Prop) : Prop := ∀ x, B' x → B x

/-- `b` is a lower bound of `f` on the box `B`. -/
def IsBound {α : Type} (f : α → Rat) (B : α → Prop) (b : Rat) : Prop := ∀ x, B x → b ≤ f x

/-- L4: the larger of two lower bounds of a box is one. -/
theorem max_of_bounds {α : Type} (f : α → Rat) (B : α → Prop) (b₁ b₂ : Rat)
    (h₁ : IsBound f B b₁) (h₂ : IsBound f B b₂) : IsBound f B (max b₁ b₂) := by
  intro x hx
  have := h₁ x hx
  have := h₂ x hx
  grind

/-- L4: a bound of a box is a bound of every box inside it. -/
theorem bound_of_sub_box {α : Type} (f : α → Rat) (B B' : α → Prop) (b : Rat)
    (hsub : Sub B' B) (h : IsBound f B b) : IsBound f B' b := by
  intro x hx
  exact h x (hsub x hx)

/-- Anything below a lower bound is a lower bound. -/
theorem weaker_is_a_bound {α : Type} (f : α → Rat) (B : α → Prop) (b c : Rat)
    (h : IsBound f B b) (hc : c ≤ b) : IsBound f B c := by
  intro x hx
  have := h x hx
  grind

/-- L4, finding 3: the node's box `N` carries the inherited bound; the LP is solved over the
tightened box `T` inside it, and its checked bound is a bound of `T`.  Then
`max(inherited, min(objective, checked))` is a bound of `T`, and it is never below the
inherited bound. -/
theorem node_bound_rule {α : Type} (f : α → Rat) (N T : α → Prop)
    (inherited objective checked : Rat)
    (hsub : Sub T N) (hinh : IsBound f N inherited) (hchk : IsBound f T checked) :
    IsBound f T (max inherited (min objective checked)) ∧
      inherited ≤ max inherited (min objective checked) := by
  refine ⟨?_, by grind⟩
  apply max_of_bounds
  · exact bound_of_sub_box f N T inherited hsub hinh
  · exact weaker_is_a_bound f T checked _ hchk (by grind)

/-- L4, finding 3 at a `.cutoff` answer: `min(cut, max(inherited, checked))` is a bound of the
node's tightened box, and it is at least the inherited bound when that is below the cutoff
(the node was solved only because it was). -/
theorem cutoff_hand_over_rule {α : Type} (f : α → Rat) (N T : α → Prop)
    (inherited checked cut : Rat)
    (hsub : Sub T N) (hinh : IsBound f N inherited) (hchk : IsBound f T checked)
    (hbelow : inherited < cut) :
    IsBound f T (min cut (max inherited checked)) ∧
      inherited ≤ min cut (max inherited checked) := by
  refine ⟨?_, by grind⟩
  apply weaker_is_a_bound f T (max inherited checked) _ _ (by grind)
  exact max_of_bounds f T inherited checked (bound_of_sub_box f N T inherited hsub hinh) hchk

/-- L4: a child's box `C` inside the node's box `T` carries `max(nodeBound, probe)` when the
probe's bound is a bound of `C`. -/
theorem child_bound_rule {α : Type} (f : α → Rat) (T C : α → Prop) (nodeBound probe : Rat)
    (hsub : Sub C T) (hnode : IsBound f T nodeBound) (hprobe : IsBound f C probe) :
    IsBound f C (max nodeBound probe) :=
  max_of_bounds f C nodeBound probe (bound_of_sub_box f T C nodeBound hsub hnode) hprobe

/-- Finding 9: the parent's LP minimum `objective` (a bound of its box `T`) is a bound of every
child's box `C` inside `T`: a child's gain over its parent's objective is never negative. -/
theorem child_minimum_not_below_parent_minimum {α : Type} (f : α → Rat) (T C : α → Prop)
    (objective : Rat) (hsub : Sub C T) (hmin : IsBound f T objective) :
    IsBound f C objective :=
  bound_of_sub_box f T C objective hsub hmin

/-- Finding 9: a probe's bound `p` at or below the parent's objective is a valid bound of the
child whatever the child's gain `g ≥ 0` is (`p ≤ objective + g`), and its clamped gain
`max(0, p − objective)` is `0` for every one of them: such a probe measured no gain. -/
theorem probe_below_objective_fits_every_gain (objective p : Rat) (hp : p ≤ objective) :
    (∀ g : Rat, 0 ≤ g → p ≤ objective + g) ∧ max 0 (p - objective) = 0 := by
  constructor
  · intro g hg; grind
  · grind

/-- Finding 9, the other side: a probe's bound above the parent's objective is a measurement,
a lower estimate of the gain of every child minimum it bounds. -/
theorem probe_above_objective_bounds_the_gain (objective p m : Rat) (hp : objective < p)
    (hm : p ≤ m) : 0 < p - objective ∧ p - objective ≤ m - objective := by
  constructor <;> grind

end NodeBound

#print axioms NodeBound.max_of_bounds
#print axioms NodeBound.bound_of_sub_box
#print axioms NodeBound.weaker_is_a_bound
#print axioms NodeBound.node_bound_rule
#print axioms NodeBound.cutoff_hand_over_rule
#print axioms NodeBound.child_bound_rule
#print axioms NodeBound.child_minimum_not_below_parent_minimum
#print axioms NodeBound.probe_below_objective_fits_every_gain
#print axioms NodeBound.probe_above_objective_bounds_the_gain
