/-
  ResidualRefinementGuard.lean — exact-arithmetic model of the put-back that ends the simplex
  engine's `refineResidual()` (closing review of group STB-04, finding 1; review of STB-04.7,
  findings 1 and 6).

  The loop of `refineResidual()` moves the basic values of an answer after `refine` has judged
  the vertex.  The repair keeps the basic values the loop started from and, after the loop,
  puts them back when the point the loop left is not acceptable (Swift):

      let started = basic values;  let before = basicExcess()      // before the loop
      ... the loop ...
      let after = basicExcess()
      if !(after.finite && after.largest <= max(tol.primalFeasibility, before.largest)) {
          put `started` back
      }

  `basicExcess()` is, over the basic values v_k with working bounds lo_k ≤ hi_k (either may be
  infinite), `finite`: every v_k is finite, and `largest`: max over k of
  max(lo_k − v_k, v_k − hi_k, 0).

  Everything here is over `Rat`; there is no floating point.  Core Lean only (no Mathlib).
  Check with:  lean ResidualRefinementGuard.lean

  Encoding.
  * Points are any type `P`.  `exc : P → Rat` is the largest excess of a point's basic values
    over their bounds, `fin : P → Bool` says that every basic value is finite (in `Rat`
    everything is; the flag stands for the test the doubles need).  `loop : P → P` is any
    loop: the theorems of sections A and B hold for every loop, so for the row's loop (`run`
    of `ResidualRefinementLoop.lean`) and for the one that keeps only measured points
    (`keepRun`) alike.  Which of the two stays is not decided here.
  * `acceptable tol p0 q` = `fin q ∧ exc q ≤ max tol (exc p0)`.
  * `guarded tol loop p0` = `loop p0` when that is acceptable, `p0` otherwise.
  * Section C makes `exc` concrete: a point is a list of values, `bounds` a list of
    (lower, upper) with `none` for an infinite bound, and `excess bounds q` is the largest
    coordinate excess (0 for the empty list).  `excess_le_iff`: for `0 ≤ t`, the largest
    excess is at most `t` exactly when every coordinate is within `t` of its bounds.

  Map: theorem → what it says about `refineResidual()`.
  * A1 `guarded_is_loop_or_start` — what is returned is the corrected point or the start: a
    vertex keeps either its corrected or its unrefined values, nothing else.
  * A2 `guarded_keeps_an_acceptable_correction` — a correction that is acceptable is kept: the
    put-back never refuses one.  `guarded_keeps_a_correction_within_tolerance`: one that is
    finite and within the tolerance is kept whatever the start was.
  * A3 `guarded_puts_back_the_start` — a correction that is not acceptable leaves the start,
    unchanged (in the doubles: bit for bit, since the values are copied back).
  * A4 `guarded_excess_bound` — the largest excess of what is returned is at most
    `max tol (exc p0)`.
  * A5 `guarded_stays_within_tolerance` — a start within the tolerance stays within it.
  * A6 `guarded_finite` — a finite start gives a finite result.
  * A7 `guarded_never_above_the_unguarded_bound` — the guarded result's excess is at most the
    excess of the unguarded loop's result or of the start: the guard never makes the answer
    worse than both.
  * B1 `excess_bound_is_not_the_tolerance` — "the result is within the tolerance" is FALSE in
    general (a start outside the tolerance whose correction is not acceptable is returned as
    it was): the bound of A4 is `max tol (exc p0)`, not `tol`.  Refutes the stronger reading.
  * B2 `unguarded_loop_can_leave_the_tolerance` — without the guard a start within the
    tolerance can end outside it (the defect: a loop that moves a value off its bound).
  * B3 `finiteness_must_be_tested` — an excess that compares as small does not make a point
    acceptable: with `fin q = false` the correction is put back even at `exc q = 0` (the
    doubles' NaN, for which `max(lo − NaN, NaN − hi, 0) > tol` is false).
  * C1 `excess_le_iff` — the concrete largest excess is at most `t` iff every coordinate is
    within `t` of its bounds (`0 ≤ t`).
  * C2 `guarded_every_coordinate_within` — with the concrete excess: every basic value of what
    `guarded` returns is within `max tol (excess bounds p0)` of its bounds.

  What is not modelled: the rounding of `lo − v` and `v − hi` in doubles.  The Swift compares
  the same computed function on the start and on the result, and returns one of the two, so
  A1 to A6 hold of the computed excess as they stand; that the computed excess is the exact one
  is not claimed.
-/

namespace ResidualRefinementGuard

/-! ## A: the guard, for every loop -/

/-- The put-back's test: every basic value finite, and the largest excess at most the larger
of the tolerance and the start's largest excess. -/
def acceptable {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat) (p0 q : P) : Prop :=
  fin q = true ∧ exc q ≤ max tol (exc p0)

instance {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat) (p0 q : P) :
    Decidable (acceptable exc fin tol p0 q) := by
  unfold acceptable; exact inferInstance

/-- The loop followed by the put-back. -/
def guarded {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat) (loop : P → P) (p0 : P) : P :=
  if acceptable exc fin tol p0 (loop p0) then loop p0 else p0

/-- A1: the result is the corrected point or the start. -/
theorem guarded_is_loop_or_start {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat)
    (loop : P → P) (p0 : P) :
    guarded exc fin tol loop p0 = loop p0 ∨ guarded exc fin tol loop p0 = p0 := by
  unfold guarded
  split
  · exact Or.inl rfl
  · exact Or.inr rfl

/-- A2: an acceptable correction is kept. -/
theorem guarded_keeps_an_acceptable_correction {P : Type} (exc : P → Rat) (fin : P → Bool)
    (tol : Rat) (loop : P → P) (p0 : P) (h : acceptable exc fin tol p0 (loop p0)) :
    guarded exc fin tol loop p0 = loop p0 := by
  unfold guarded
  simp [h]

/-- A2': a correction that is finite and within the tolerance is kept, whatever the start. -/
theorem guarded_keeps_a_correction_within_tolerance {P : Type} (exc : P → Rat) (fin : P → Bool)
    (tol : Rat) (loop : P → P) (p0 : P) (hf : fin (loop p0) = true) (he : exc (loop p0) ≤ tol) :
    guarded exc fin tol loop p0 = loop p0 := by
  apply guarded_keeps_an_acceptable_correction
  exact ⟨hf, by grind⟩

/-- A3: a correction that is not acceptable leaves the start as it was. -/
theorem guarded_puts_back_the_start {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat)
    (loop : P → P) (p0 : P) (h : ¬ acceptable exc fin tol p0 (loop p0)) :
    guarded exc fin tol loop p0 = p0 := by
  unfold guarded
  simp [h]

/-- A4: the largest excess of the result is at most `max tol (exc p0)`. -/
theorem guarded_excess_bound {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat)
    (loop : P → P) (p0 : P) :
    exc (guarded exc fin tol loop p0) ≤ max tol (exc p0) := by
  unfold guarded
  split
  · rename_i h
    exact h.2
  · grind

/-- A5: a start within the tolerance stays within it. -/
theorem guarded_stays_within_tolerance {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat)
    (loop : P → P) (p0 : P) (h : exc p0 ≤ tol) :
    exc (guarded exc fin tol loop p0) ≤ tol := by
  have := guarded_excess_bound exc fin tol loop p0
  grind

/-- A6: a finite start gives a finite result. -/
theorem guarded_finite {P : Type} (exc : P → Rat) (fin : P → Bool) (tol : Rat) (loop : P → P)
    (p0 : P) (h : fin p0 = true) :
    fin (guarded exc fin tol loop p0) = true := by
  unfold guarded
  split
  · rename_i hacc
    exact hacc.1
  · exact h

/-- A7: the guard never leaves more than both the unguarded result and the start. -/
theorem guarded_never_above_the_unguarded_bound {P : Type} (exc : P → Rat) (fin : P → Bool)
    (tol : Rat) (loop : P → P) (p0 : P) :
    exc (guarded exc fin tol loop p0) ≤ max (exc (loop p0)) (exc p0) := by
  rcases guarded_is_loop_or_start exc fin tol loop p0 with h | h <;> rw [h] <;> grind

/-! ## B: what does not hold -/

/-- B1: "the result is within the tolerance" is false in general.  Points are rationals,
`exc` is the identity, every point is finite, the tolerance is 1, the start has excess 2 and
the loop sends everything to 3 (not acceptable): the result is the start, at 2 > 1. -/
theorem excess_bound_is_not_the_tolerance :
    ∃ (exc : Rat → Rat) (fin : Rat → Bool) (tol : Rat) (loop : Rat → Rat) (p0 : Rat),
      0 ≤ tol ∧ tol < exc (guarded exc fin tol loop p0) := by
  refine ⟨fun q => q, fun _ => true, 1, fun _ => 3, 2, by decide, ?_⟩
  have h : ¬ acceptable (fun q : Rat => q) (fun _ => true) 1 2 ((fun _ : Rat => (3 : Rat)) 2) := by
    unfold acceptable; decide
  rw [guarded_puts_back_the_start _ _ _ _ _ h]
  decide

/-- B2: without the guard a start within the tolerance can end outside it. -/
theorem unguarded_loop_can_leave_the_tolerance :
    ∃ (exc : Rat → Rat) (tol : Rat) (loop : Rat → Rat) (p0 : Rat),
      exc p0 ≤ tol ∧ tol < exc (loop p0) := by
  exact ⟨fun q => q, 1, fun _ => 3, 0, by decide, by decide⟩

/-- B3: the finiteness test is needed.  A point whose excess compares as 0 but which is not
finite is not acceptable, and the start is put back. -/
theorem finiteness_must_be_tested :
    ∃ (exc : Rat → Rat) (fin : Rat → Bool) (tol : Rat) (loop : Rat → Rat) (p0 : Rat),
      exc (loop p0) ≤ tol ∧ guarded exc fin tol loop p0 = p0 ∧ loop p0 ≠ p0 := by
  refine ⟨fun _ => 0, fun q => decide (q = 0), 1, fun _ => 5, 0, by decide, ?_, by decide⟩
  apply guarded_puts_back_the_start
  unfold acceptable
  decide

/-! ## C: the concrete largest excess -/

/-- The excess of one value over its bounds (`none` is an infinite bound). -/
def coordExcess : Option Rat × Option Rat → Rat → Rat
  | (lo, hi), v =>
    let below := match lo with
      | none => 0
      | some l => max (l - v) 0
    let above := match hi with
      | none => 0
      | some h => max (v - h) 0
    max below above

/-- The largest coordinate excess of the values `q` over `bounds` (pairs taken in order; the
shorter list decides the length). -/
def excess : List (Option Rat × Option Rat) → List Rat → Rat
  | b :: bs, v :: vs => max (coordExcess b v) (excess bs vs)
  | _, _ => 0

theorem coordExcess_nonneg (b : Option Rat × Option Rat) (v : Rat) : 0 ≤ coordExcess b v := by
  obtain ⟨lo, hi⟩ := b
  unfold coordExcess
  cases lo <;> cases hi <;> simp <;> grind

theorem excess_nonneg : ∀ (bs : List (Option Rat × Option Rat)) (q : List Rat), 0 ≤ excess bs q
  | [], _ => by simp [excess]
  | _ :: _, [] => by simp [excess]
  | b :: bs, v :: vs => by
    have := excess_nonneg bs vs
    simp only [excess]
    grind

/-- Within `t` of the bounds: at most `t` under the lower bound and over the upper one. -/
def within (t : Rat) : Option Rat × Option Rat → Rat → Prop
  | (lo, hi), v => (∀ l, lo = some l → l - v ≤ t) ∧ (∀ h, hi = some h → v - h ≤ t)

theorem coordExcess_le_iff (t : Rat) (ht : 0 ≤ t) (b : Option Rat × Option Rat) (v : Rat) :
    coordExcess b v ≤ t ↔ within t b v := by
  obtain ⟨lo, hi⟩ := b
  unfold coordExcess within
  cases lo <;> cases hi <;> simp <;> grind

/-- C1: the largest excess is at most `t` exactly when every coordinate is within `t`. -/
theorem excess_le_iff (t : Rat) (ht : 0 ≤ t) :
    ∀ (bs : List (Option Rat × Option Rat)) (q : List Rat),
      excess bs q ≤ t ↔ ∀ p ∈ List.zip bs q, within t p.1 p.2
  | [], q => by simp [excess, ht]
  | _ :: _, [] => by simp [excess, ht]
  | b :: bs, v :: vs => by
    have ih := excess_le_iff t ht bs vs
    have hc := coordExcess_le_iff t ht b v
    simp only [excess, List.zip_cons_cons, List.mem_cons, forall_eq_or_imp]
    constructor
    · intro h
      exact ⟨hc.mp (by grind), ih.mp (by grind)⟩
    · intro h
      have h1 := hc.mpr h.1
      have h2 := ih.mpr h.2
      grind

/-- C2: every basic value of what the guarded loop returns is within
`max tol (excess bounds p0)` of its bounds, whatever the loop does. -/
theorem guarded_every_coordinate_within (bounds : List (Option Rat × Option Rat))
    (fin : List Rat → Bool) (tol : Rat) (htol : 0 ≤ tol) (loop : List Rat → List Rat)
    (p0 : List Rat) :
    ∀ p ∈ List.zip bounds (guarded (excess bounds) fin tol loop p0),
      within (max tol (excess bounds p0)) p.1 p.2 := by
  have hbound := guarded_excess_bound (excess bounds) fin tol loop p0
  have ht : 0 ≤ max tol (excess bounds p0) := by grind
  exact (excess_le_iff _ ht bounds _).mp hbound

/-- C2 at a start within the tolerance: every basic value stays within `tol` of its bounds. -/
theorem guarded_every_coordinate_within_tolerance (bounds : List (Option Rat × Option Rat))
    (fin : List Rat → Bool) (tol : Rat) (htol : 0 ≤ tol) (loop : List Rat → List Rat)
    (p0 : List Rat) (h0 : excess bounds p0 ≤ tol) :
    ∀ p ∈ List.zip bounds (guarded (excess bounds) fin tol loop p0), within tol p.1 p.2 := by
  have hbound := guarded_stays_within_tolerance (excess bounds) fin tol loop p0 h0
  exact (excess_le_iff _ htol bounds _).mp hbound

end ResidualRefinementGuard

#print axioms ResidualRefinementGuard.guarded_is_loop_or_start
#print axioms ResidualRefinementGuard.guarded_keeps_an_acceptable_correction
#print axioms ResidualRefinementGuard.guarded_keeps_a_correction_within_tolerance
#print axioms ResidualRefinementGuard.guarded_puts_back_the_start
#print axioms ResidualRefinementGuard.guarded_excess_bound
#print axioms ResidualRefinementGuard.guarded_stays_within_tolerance
#print axioms ResidualRefinementGuard.guarded_finite
#print axioms ResidualRefinementGuard.guarded_never_above_the_unguarded_bound
#print axioms ResidualRefinementGuard.excess_bound_is_not_the_tolerance
#print axioms ResidualRefinementGuard.unguarded_loop_can_leave_the_tolerance
#print axioms ResidualRefinementGuard.finiteness_must_be_tested
#print axioms ResidualRefinementGuard.coordExcess_nonneg
#print axioms ResidualRefinementGuard.excess_nonneg
#print axioms ResidualRefinementGuard.coordExcess_le_iff
#print axioms ResidualRefinementGuard.excess_le_iff
#print axioms ResidualRefinementGuard.guarded_every_coordinate_within
#print axioms ResidualRefinementGuard.guarded_every_coordinate_within_tolerance
