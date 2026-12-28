/-
  ProofBesideAnAnswer.lean: when a proved optimum takes the place of an answer that nothing proves (SPECIFICATION-v0.2.md §4.2,
  §13.17; `Simplex.unlessAProofContradicts`, `Simplex.contradicts`, `Simplex.shutsOut`). Repair of the findings
  `aHealthyProgramIsNotCalledInfeasible` and `anAnswerOfTheRunWithoutScalingIsNotOffByMoreThanTheCheckAllows` (rows 23 and 24 of
  the open high findings).

  A run ends at the point `xs` with duals that put the floor `f` under the cost of every point, and `cost xs - f ≤ ε`: the
  optimum is proved to ε (`a_floor_close_to_the_objective_proves_it` in CarriedMiss.lean). Beside it stands an answer of another
  run, worth `z`, that nothing proves. It is replaced where `z` is more than ε away from `cost xs`, and stays otherwise.

  P1  `a_replaced_value_is_no_optimum`: a value that is replaced is below every point's, so that no point has it, or a point is
      better than it by more than ε.
  P2  `the_optimum_is_never_replaced`: the value of an optimal point stays, whatever was proved beside it.
  P3  `what_is_returned_instead_is_within`: what comes in its place is within ε of the optimum.
  P4  `a_value_below_the_floor_is_no_optimum`: a value below a floor that any duals put under the points is the value of none of
      them, however near the point that has it is to the problem. So a proved point is held against the floors of both answers.
  P5  `a_claim_that_stands_shuts_the_point_out`: a combination of the rows whose least value over sides moved out by e is above
      its greatest value over a box that holds the point leaves the point with a row that it misses by more than e. (One row
      and its negative here; the general form is `no_point_within_the_reach` of LeftOutColumns.lean, with the moved sides for its
      sides.)
  REFUTED
  R1  "a proved optimum beside an answer is the better of the two": the optimum itself, 0, beside a point worth 1/2 that a
      floor proves to 1 (`the_proved_one_can_be_the_worse_one`). So a proof beside an answer is no reason to replace it.
  R2  "a point within the tolerances with duals that prove what it is worth shows that the problem has a point": min x with
      x ≥ 1 and x ≤ 1 - 1/10^7 has none, and x = 1 misses it by a tenth of what the checker allows, with the floor 1 of the first
      row under every point (`a_problem_without_a_point_has_a_proved_one_within_the_tolerance`). So an "infeasible" is asked for
      its certificate, which shuts x = 1 out by 1/10^7, far beyond the rounding of the sides.

  R3  "a point that the checker accepts, with a floor at most ε below its value, is worth what a point is worth": min 10^6 x - 10^6
      with x ≥ 1 is 0, and x = 1 - 9/10^7 is within 1/10^6 of the side with the value -9/10, far below the floor 0 of the row
      (`a_point_within_the_tolerance_can_be_worth_less_than_any`). `isProved` says yes of it: this is why P4 is asked besides.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles; that the point and the floor are what the checker's
  rule says they are is `holdsByTheCheck`'s to answer for, and the point is one within the checker's tolerance, not one of the
  problem: P1 to P4 are about the points that `feasible` names, whichever they are, `xs` among them; not that a further run
  finds a proof where there is one; not that the Swift code meets the hypotheses.
  Self-contained, core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean ProofBesideAnAnswer.lean
-/

namespace ProofBesideAnAnswer

/-- An answer worth `z` is replaced by a proved one worth `p` where they are more than `ε` apart. -/
def replaced (z p ε : Rat) : Prop := z < p - ε ∨ p + ε < z

/-- **P1.** -/
theorem a_replaced_value_is_no_optimum {α : Type} (feasible : α → Prop) (cost : α → Rat) (xs : α) (hx : feasible xs)
    (f ε z : Rat) (hf : ∀ x, feasible x → f ≤ cost x) (hε : cost xs - f ≤ ε) (h : replaced z (cost xs) ε) :
    (∀ x, feasible x → z < cost x) ∨ (∃ x, feasible x ∧ cost x + ε < z) := by
  rcases h with h | h
  · left
    intro x hfx
    have := hf x hfx
    grind
  · right
    exact ⟨xs, hx, h⟩

/-- **P2.** -/
theorem the_optimum_is_never_replaced {α : Type} (feasible : α → Prop) (cost : α → Rat) (xs x0 : α) (hx : feasible xs)
    (f ε : Rat) (hf : ∀ x, feasible x → f ≤ cost x) (hε : cost xs - f ≤ ε) (h0 : feasible x0)
    (hopt : ∀ x, feasible x → cost x0 ≤ cost x) : ¬ replaced (cost x0) (cost xs) ε := by
  intro h
  have h1 := hf x0 h0
  have h2 := hopt xs hx
  have h3 := hf xs hx
  rcases h with h | h <;> grind

/-- **P3.** -/
theorem what_is_returned_instead_is_within {α : Type} (feasible : α → Prop) (cost : α → Rat) (xs x0 : α) (hx : feasible xs)
    (f ε : Rat) (hf : ∀ x, feasible x → f ≤ cost x) (hε : cost xs - f ≤ ε) (h0 : feasible x0)
    (hopt : ∀ x, feasible x → cost x0 ≤ cost x) : cost x0 ≤ cost xs ∧ cost xs ≤ cost x0 + ε := by
  have h1 := hf x0 h0
  have h2 := hopt xs hx
  exact ⟨h2, by grind⟩

/-- **P5.** `r` is the value of the combined row at the point, `ρ` the least that the sides allow for it, `e` what they are moved
out by, `s` the most that the columns allow within the box that holds the point. -/
theorem a_claim_that_stands_shuts_the_point_out (r ρ e s : Rat) (hbox : r ≤ s) (hstands : s < ρ - e) : ¬ ρ - e ≤ r := by
  intro h
  grind

/-- **P4.** -/
theorem a_value_below_the_floor_is_no_optimum {α : Type} (feasible : α → Prop) (cost : α → Rat) (f v : Rat)
    (hf : ∀ x, feasible x → f ≤ cost x) (h : v < f) : ∀ x, feasible x → cost x ≠ v := by
  intro x hx
  have := hf x hx
  grind

/-- **R1.** Points worth 0 and 1/2, the floor -1/2 under both, ε = 1: the second one is proved, and the first is the optimum. -/
theorem the_proved_one_can_be_the_worse_one :
    ¬ ∀ (cost : Bool → Rat) (f ε : Rat), (∀ x, f ≤ cost x) → cost true - f ≤ ε → cost true ≤ cost false := by
  intro h
  have h1 := h (fun b => if b = true then 1 / 2 else 0) (-1 / 2) 1
    (by intro x; cases x <;> simp <;> grind) (by simp; grind)
  simp at h1
  grind

/-- **R2.** min t with t ≥ lo and t ≤ hi: no point holds both, x misses the second by no more than τ = 1/10^6 and is worth the
floor lo that the first puts under every point; the sum of the two sides excludes every t with room for a rounding of 2⁻⁵⁰. -/
theorem a_problem_without_a_point_has_a_proved_one_within_the_tolerance :
    ∃ lo hi x : Rat, (∀ t : Rat, ¬ (lo ≤ t ∧ t ≤ hi)) ∧ lo ≤ x ∧ x ≤ hi + 1 / 1000000 ∧ x - lo ≤ 0 ∧
      (∀ t : Rat, ¬ (lo - 1 / 2 ^ 50 ≤ t ∧ t ≤ hi + 1 / 2 ^ 50)) := by
  refine ⟨1, 1 - 1 / 10000000, 1, ?_, by grind, by grind, by grind, ?_⟩
  · intro t h
    have h1 := h.1
    have h2 := h.2
    grind
  · intro t h
    have h1 := h.1
    have h2 := h.2
    grind

/-- **R3.** The row x ≥ 1 with the multiplier 10^6 puts the floor 0 under every point, and the point x misses the row by less
than 1/10^6; its value is at most ε above the floor, and 9/10 below what every point costs. -/
theorem a_point_within_the_tolerance_can_be_worth_less_than_any :
    ∃ x : Rat, 1 - 1 / 1000000 ≤ x ∧ (1000000 * x - 1000000) - 0 ≤ 1 / 1000000 ∧
      ∀ t : Rat, 1 ≤ t → 1000000 * x - 1000000 + 9 / 10 ≤ 1000000 * t - 1000000 := by
  refine ⟨1 - 9 / 10000000, by grind, by grind, ?_⟩
  intro t h
  grind

#print axioms a_replaced_value_is_no_optimum
#print axioms the_optimum_is_never_replaced
#print axioms what_is_returned_instead_is_within
#print axioms a_claim_that_stands_shuts_the_point_out
#print axioms a_value_below_the_floor_is_no_optimum
#print axioms the_proved_one_can_be_the_worse_one
#print axioms a_problem_without_a_point_has_a_proved_one_within_the_tolerance
#print axioms a_point_within_the_tolerance_can_be_worth_less_than_any

end ProofBesideAnAnswer
