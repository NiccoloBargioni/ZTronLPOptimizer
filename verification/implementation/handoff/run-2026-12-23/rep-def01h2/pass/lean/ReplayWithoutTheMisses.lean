/-
  ReplayWithoutTheMisses.lean — exact-arithmetic mathematics behind the repair of finding H2 of the
  group review of DEF-01, the certified postsolve (SPECIFICATION-v0.2.md §13.1, defense D1, step
  DEF-01.8): under the `.presolve` audit a healthy solve ended as a failure that named an innocent
  step of the postsolve.

  The replay undoes the steps one more at a time and measures the answer on the problem before each.
  An engine's answer of the reduced problem misses that problem by a little with the reduced costs its
  duals give, and every step hands that on. So where the answer violates, the replay asks two more
  questions (`Presolve.auditedExpand`, `MissesOfTheReducedAnswer`):

    1. does the answer violate without what the reduced answer missed? The duals that miss are left
       out, what the reduced costs then miss is taken off the costs, and the steps are undone on the
       problem with those costs;
    2. has the answer a column with a wrong reduced cost that is another than the one the step was
       handed? A column that the step itself puts on a bound has to be on one.

  Everything is over `Rat`; there is no floating point.

  Map: theorem → what it backs.
  * M1 `the_costs_take_the_miss_with_them`: a number taken off a column's cost comes off its reduced
    cost. M2 `without_its_miss_a_reduced_cost_is_right`: so with the wrong
    ones taken off, none is wrong. M3 `what_a_wrong_sign_is_worth`: a dual vector that is off by `w`
    is worth `Σ a_i·w_i` in a column's reduced cost, whatever the column (a dominated column behind
    a wrong sign of 7.2e-10 with an entry of 3.0e9: 2.18, seed 6666).
  * M4 `a_fault_is_as_large_without_the_misses`: what a step gets wrong in the duals moves every
    reduced cost by the same amount with the misses and without them. This is why question 1 gives the
    reduced costs no room.
  * M5 `the_costs_of_a_merged_pair_stay_in_the_ratio`: what is taken off the kept column's cost comes off
    the removed one's times the ratio (rule P8).
  * Q1 `a_right_claim_leaves_nothing`, Q2 `a_turned_claim_doubles_the_reduced_cost`: a singleton row that
    takes the reduced cost `d` of its column as `d/a` leaves it 0, and with that dual turned `2·d`.
    Q3 `a_dual_made_of_a_miss_is_not_seen_without_it`: where `d` is the miss alone the dual is 0
    without it, turned or not. Q4 `question_one_does_not_see_every_turned_dual` — REFUTED: "question 1
    sees every turned dual": this is why there is a second question. (Seeds 7124 and 2596: a turned
    dual that question 1 alone lost.)
  * Q5 `a_turned_claim_is_another_than_the_one_handed`: the second question sees it: the reduced cost
    after the step is `d` away from the one handed.
  * Q6 `a_step_that_moves_no_dual_hands_the_reduced_cost_on`, Q7
    `a_dual_that_changes_rows_moves_no_reduced_cost` (rule P7), Q8 `a_forcing_dual_worsens_no_sign`
    (rule P3): a right step gives question 2 nothing to see.
  * Q9 `a_step_that_hands_on_can_have_left_out_its_work` — REFUTED: "a step that hands on the reduced
    cost it was handed did its work": a singleton row that takes nothing hands on `d` where 0 was due.
    The replay does not name such a step where `d` is the reduced answer's own miss (1 of the 8,458
    steps recorded wrong that show): a limit of it.
  * V1 `off_both_bounds_no_reduced_cost_is_explained`: a value strictly between its bounds is not the
    best one for any reduced cost but 0. So a column that a step puts on neither bound carries nothing.
  * P1 `a_closing_column_moves_by_the_rest_over_its_entry`: a free column singleton closes its row
    (rule P6); with the rest of the row off by at most `e` its value is off by at most `e/|a|`. P2
    `an_end_moved_out_misses_the_side_by_as_much`: a singleton row that gives its column an end moved
    out by `E` for the side's rounding is missed there by `E`.

  What is NOT claimed: anything about doubles; what the roundings of a side are (`roundings` bounds them by
  a count of units, which is measured and not proved); that a healthy solve is never named (0 of
  4,328 measured); that every fault is named; that the Swift code meets the hypotheses. That a dominated
  column has the right sign under duals that have theirs is `rc_ge_cost_of_no_down_lock` in
  DominatedColumns.lean, and what a value beyond a bound does to a row is
  `the_split_moves_a_row_by_what_it_cuts_off` and `a_row_holds_but_for_what_was_cut` in CarriedMiss.lean.

  Core Lean only (no Mathlib).  Check with:  lean ReplayWithoutTheMisses.lean
-/

namespace ReplayWithoutTheMisses

/-! ## Sizes and sums (copied from CarriedMiss.lean and BoundRulesAsBounds.lean) -/

/-- `qabs q` is `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_bounds {q r : Rat} (h : qabs q ≤ r) : -r ≤ q ∧ q ≤ r := by
  unfold qabs at h; grind

theorem qabs_le {q r : Rat} (h1 : -r ≤ q) (h2 : q ≤ r) : qabs q ≤ r := by
  unfold qabs; grind

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

theorem sumN_congr : ∀ (n : Nat) (f g : Fin n → Rat), (∀ k, f k = g k) → sumN n f = sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; rfl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc), h (Fin.last n)]

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j + g j) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 + 0; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

/-- The reduced cost of a column with the cost `c` and the entries `a`, under the duals `y`. -/
def rc {m : Nat} (a : Fin m → Rat) (c : Rat) (y : Fin m → Rat) : Rat :=
  c - sumN m (fun i => a i * y i)

/-- The product of an entry and the quotient by it. -/
theorem entry_times_quotient (d a : Rat) (ha : a ≠ 0) : a * (d / a) = d := by
  have e : a * a⁻¹ = 1 := Rat.mul_inv_cancel a ha
  have h : a * (d * a⁻¹) = a * a⁻¹ * d := by grind
  rw [Rat.div_def, h, e]
  grind

/-! ## M. The misses, taken out of the duals and the costs -/

/-- **M1.** -/
theorem the_costs_take_the_miss_with_them {m : Nat} (a : Fin m → Rat) (c v : Rat) (y : Fin m → Rat) :
    rc a (c - v) y = rc a c y - v := by
  unfold rc
  grind

/-- **M2.** `right` is any rule for a reduced cost at its place that 0 meets (the sign at a bound, 0 on a
basic column). With `v` the reduced cost where it is not right, and 0 where it is, the cost `c − v`
leaves one that is right. -/
theorem without_its_miss_a_reduced_cost_is_right {m : Nat} (a : Fin m → Rat) (c v : Rat) (y : Fin m → Rat)
    (right : Rat → Prop) (h0 : right 0)
    (hv : (right (rc a c y) ∧ v = 0) ∨ v = rc a c y) : right (rc a (c - v) y) := by
  rw [the_costs_take_the_miss_with_them]
  cases hv with
  | inl h =>
    have e : rc a c y - v = rc a c y := by
      have h1 := h.2
      grind
    rw [e]
    exact h.1
  | inr h =>
    have e : rc a c y - v = 0 := by grind
    rw [e]
    exact h0

/-- **M3.** -/
theorem what_a_wrong_sign_is_worth {m : Nat} (a : Fin m → Rat) (c : Rat) (y w : Fin m → Rat) :
    rc a c (fun i => y i + w i) = rc a c y - sumN m (fun i => a i * w i) := by
  have h1 : sumN m (fun i => a i * (y i + w i)) = sumN m (fun i => a i * y i + a i * w i) :=
    sumN_congr m _ _ (fun i => by
      show a i * (y i + w i) = a i * y i + a i * w i
      grind)
  have h2 : sumN m (fun i => a i * y i + a i * w i) = sumN m (fun i => a i * y i) + sumN m (fun i => a i * w i) :=
    sumN_add m (fun i => a i * y i) (fun i => a i * w i)
  have h3 : ∀ (s t : Rat), c - (s + t) = c - s - t := by
    intro s t
    grind
  show c - sumN m (fun i => a i * (y i + w i)) = c - sumN m (fun i => a i * y i) - sumN m (fun i => a i * w i)
  rw [h1, h2]
  exact h3 _ _

/-- **M4.** `y` the duals without the misses, `e` the misses, `f` what a step got wrong; `c` the
cost, `v` what was taken off it. -/
theorem a_fault_is_as_large_without_the_misses {m : Nat} (a : Fin m → Rat) (c v : Rat) (y e f : Fin m → Rat) :
    rc a c (fun i => (y i + e i) + f i) - rc a c (fun i => y i + e i)
      = rc a (c - v) (fun i => y i + f i) - rc a (c - v) y := by
  have h1 : rc a c (fun i => (y i + e i) + f i)
      = rc a c (fun i => y i + e i) - sumN m (fun i => a i * f i) :=
    what_a_wrong_sign_is_worth a c (fun i => y i + e i) f
  have h2 : rc a (c - v) (fun i => y i + f i) = rc a (c - v) y - sumN m (fun i => a i * f i) :=
    what_a_wrong_sign_is_worth a (c - v) y f
  have h3 : ∀ (p q s : Rat), p - s - p = q - s - q := by
    intro p q s
    grind
  rw [h1, h2]
  exact h3 _ _ _

/-- **M5.** -/
theorem the_costs_of_a_merged_pair_stay_in_the_ratio (kept removed ratio v : Rat) (h : removed = ratio * kept) :
    removed + ratio * v = ratio * (kept + v) := by
  subst h
  grind

/-! ## Q. What a step was handed, and what it adds -/

/-- **Q1.** -/
theorem a_right_claim_leaves_nothing (d a : Rat) (ha : a ≠ 0) : d - a * (d / a) = 0 := by
  rw [entry_times_quotient d a ha]
  grind

/-- **Q2.** -/
theorem a_turned_claim_doubles_the_reduced_cost (d a : Rat) (ha : a ≠ 0) : d - a * (-(d / a)) = 2 * d := by
  have h := entry_times_quotient d a ha
  have e : a * (-(d / a)) = -(a * (d / a)) := by grind
  rw [e, h]
  grind

/-- **Q3.** Where the reduced cost `d` is the miss alone, nothing is left of it without the miss, and the
dual that the row takes is 0, turned or not: the two answers are the same. -/
theorem a_dual_made_of_a_miss_is_not_seen_without_it (d a : Rat) :
    -((d - d) / a) = (d - d) / a := by
  have e : d - d = 0 := by grind
  rw [e, Rat.div_def]
  grind

/-- **Q4 (REFUTED: "a turned dual that leaves its column a wrong reduced cost leaves it one without the
misses too").** The reduced cost 1, all of it a miss, and the entry 1. -/
theorem question_one_does_not_see_every_turned_dual :
    ¬ ∀ (d miss a : Rat), a ≠ 0 → d - a * (-(d / a)) ≠ 0 →
        (d - miss) - a * (-((d - miss) / a)) ≠ 0 := by
  intro h
  have h1 := h 1 1 1 (by decide +kernel) (by decide +kernel)
  apply h1
  decide +kernel

/-- **Q5.** The reduced cost after a turned claim is as far from the one that the step was handed as that one
is from 0. -/
theorem a_turned_claim_is_another_than_the_one_handed (d a : Rat) (ha : a ≠ 0) :
    (d - a * (-(d / a))) - d = d := by
  rw [a_turned_claim_doubles_the_reduced_cost d a ha]
  grind

/-- **Q6.** The column a step brings back, or any other, under duals that the step did not touch. -/
theorem a_step_that_moves_no_dual_hands_the_reduced_cost_on {m : Nat} (a : Fin m → Rat) (c : Rat)
    (y y' : Fin m → Rat) (h : ∀ i, y' i = y i) : rc a c y' = rc a c y := by
  have e : sumN m (fun i => a i * y' i) = sumN m (fun i => a i * y i) :=
    sumN_congr m _ _ (fun i => by
      show a i * y' i = a i * y i
      rw [h i])
  unfold rc
  rw [e]

/-- **Q7.** Row `removed` is `ratio` times row `kept` (rule P7), and takes its dual over the ratio: what the
two rows take off a reduced cost is what the one had taken. -/
theorem a_dual_that_changes_rows_moves_no_reduced_cost (a ratio y : Rat) (h : ratio ≠ 0) :
    a * 0 + ratio * a * (y / ratio) = a * y := by
  have e := entry_times_quotient y ratio h
  have h1 : ratio * a * (y / ratio) = a * (ratio * (y / ratio)) := by grind
  rw [h1, e]
  grind

/-- **Q8.** The dual `y` of a forcing row has the sign with which `a·y ≤ 0` in every column that the row
holds at its lower bound, where the reduced cost has to be at least 0: it takes none of them down.
(`a·y ≥ 0` at an upper bound: the same with the signs turned.) -/
theorem a_forcing_dual_worsens_no_sign (d a y : Rat) (h : a * y ≤ 0) : d ≤ d - a * y := by
  grind

/-- **Q9 (REFUTED: "a step that hands on the reduced cost it was handed did its work").** A singleton
row that takes nothing hands on 1 where its claim would have left 0. -/
theorem a_step_that_hands_on_can_have_left_out_its_work :
    ¬ ∀ (d after a : Rat), a ≠ 0 → after = d → after = d - a * (d / a) := by
  intro h
  have h1 := h 1 1 1 (by decide +kernel) rfl
  have h2 : ¬ ((1 : Rat) = 1 - 1 * (1 / 1)) := by decide +kernel
  exact h2 h1

/-! ## V. The value of a column that a step puts on a bound -/

/-- **V1.** Between the bounds `l < x < u` a reduced cost `d ≠ 0` has a better value beside `x`. -/
theorem off_both_bounds_no_reduced_cost_is_explained (l x u d : Rat) (hl : l < x) (hu : x < u) (hd : d ≠ 0) :
    ∃ x', l ≤ x' ∧ x' ≤ u ∧ d * x' < d * x := by
  by_cases h : 0 < d
  · refine ⟨l, by grind, by grind, ?_⟩
    have h1 := Rat.mul_pos h (show 0 < x - l by grind)
    grind
  · refine ⟨u, by grind, by grind, ?_⟩
    have h1 := Rat.mul_pos (show 0 < -d by grind) (show 0 < u - x by grind)
    grind

/-! ## P. The point -/

/-- **P1.** `x = (b − r)/a` closes the row `r + a·x = b`. With the rest `r + δ`, `|δ| ≤ e`, for `r`, the value that
closes it is off by `t` with `|a|·|t| ≤ e`. -/
theorem a_closing_column_moves_by_the_rest_over_its_entry (a b r δ e x t : Rat)
    (h : r + a * x = b) (h' : (r + δ) + a * (x + t) = b) (hδ : qabs δ ≤ e) : qabs (a * t) ≤ e := by
  have h1 : a * t = -δ := by grind
  have h2 := qabs_bounds hδ
  rw [h1]
  apply qabs_le <;> grind

/-- **P2.** The end `(b − E)/a` in place of `b/a`. -/
theorem an_end_moved_out_misses_the_side_by_as_much (a b E : Rat) (ha : a ≠ 0) :
    b - a * ((b - E) / a) = E := by
  rw [entry_times_quotient (b - E) a ha]
  grind

end ReplayWithoutTheMisses

#print axioms ReplayWithoutTheMisses.the_costs_take_the_miss_with_them
#print axioms ReplayWithoutTheMisses.without_its_miss_a_reduced_cost_is_right
#print axioms ReplayWithoutTheMisses.what_a_wrong_sign_is_worth
#print axioms ReplayWithoutTheMisses.a_fault_is_as_large_without_the_misses
#print axioms ReplayWithoutTheMisses.the_costs_of_a_merged_pair_stay_in_the_ratio
#print axioms ReplayWithoutTheMisses.a_right_claim_leaves_nothing
#print axioms ReplayWithoutTheMisses.a_turned_claim_doubles_the_reduced_cost
#print axioms ReplayWithoutTheMisses.a_dual_made_of_a_miss_is_not_seen_without_it
#print axioms ReplayWithoutTheMisses.question_one_does_not_see_every_turned_dual
#print axioms ReplayWithoutTheMisses.a_turned_claim_is_another_than_the_one_handed
#print axioms ReplayWithoutTheMisses.a_step_that_moves_no_dual_hands_the_reduced_cost_on
#print axioms ReplayWithoutTheMisses.a_dual_that_changes_rows_moves_no_reduced_cost
#print axioms ReplayWithoutTheMisses.a_forcing_dual_worsens_no_sign
#print axioms ReplayWithoutTheMisses.a_step_that_hands_on_can_have_left_out_its_work
#print axioms ReplayWithoutTheMisses.off_both_bounds_no_reduced_cost_is_explained
#print axioms ReplayWithoutTheMisses.a_closing_column_moves_by_the_rest_over_its_entry
#print axioms ReplayWithoutTheMisses.an_end_moved_out_misses_the_side_by_as_much
