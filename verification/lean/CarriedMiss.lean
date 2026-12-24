/-
  CarriedMiss.lean — exact-arithmetic mathematics behind the repair of the group review of
  DEF-01, the certified postsolve (SPECIFICATION-v0.2.md §13.1, defense D1; §4.2), findings "a
  healthy answer is lost to the second solve" (default LP solve and interior point).

  An answer of the reduced problem that is expanded by the postsolve is measured on the problem as
  given. The review found 45 of 800 healthy programs solved a second time, 17 of them without an
  answer after it. In 45 of the 46 answers that missed, the reduced answer had missed by the same
  amount already, at the place itself or at the one place that the postsolve makes this one's
  reduced cost of; the engine's own reduced costs, which the old gate read, did not show it. So the
  gate asks place by place, with the sign, what the postsolve added.

  Everything is over `Rat`; there is no floating point.

  Map: theorem → what it backs.
  * C1 `an_addition_is_seen_whatever_was_carried`: a place whose reduced cost is the carried one
    plus more than the allowance is not excused, however large the carried one is; C2
    `what_was_carried_starts_nothing`: one with no more than the allowance added is; C3
    `a_turned_dual_is_seen`: the carried value with its sign turned is not excused if twice its size is
    beyond the allowance.
  * C4 `an_excess_beyond_the_carried_one`: the same of a value beyond a bound.
  * C5 `with_nothing_carried_it_is_the_measure`: beside an answer that carries nothing the gate
    is the measure. C6 `what_passes_is_no_larger_than_what_was_carried`: what the gate lets through.
  * C7 `the_largest_miss_says_nothing_of_the_place` — REFUTED: "an answer whose largest miss is no
    larger than the reduced answer's got none from its postsolve": 1/10 carried at one place, 1/20
    added at another. This is why the gate goes by place.
  * F1 `a_slack_has_its_rows_dual`, F2 `a_merged_column_has_its_partners`, F3
    `a_claimed_dual_is_a_quotient`, F4 `a_duplicate_row_takes_the_dual`, F5
    `the_equation_does_not_move_it` and `a_doubleton_moves_the_reduced_cost`: the reduced cost of a
    place that the reduced problem does not have is another place's times a factor (`−a`, `ratio`,
    `1/a`, `1/ratio`, `−1/q` in `Presolve.carriedMisses`).
  * F6 `a_wrong_sign_grows_at_a_dominated_column` — REFUTED: "a wrong sign within the tolerance
    leaves a dominated column within the tolerance": 7.41e-10 on the dual of a row in which the
    column has 3.58e12 (seed 171 of the review). Such a column carries nothing: it is solved again.
  * S1 `the_split_moves_a_row_by_what_it_cuts_off`: with every column moved by at most `e_j`, a
    row moves by at most `Σ |a_j|·e_j`. S2 `a_row_holds_but_for_what_was_cut`, S3
    `at_its_bound_but_for_what_was_cut`: so its side holds, and the value is at the bound its dual
    names, but for that amount.
  * D1 `a_floor_close_to_the_objective_proves_it`: where the objective of a point is within `ε` of a
    floor under the objective of every point, no point is better than it by more than `ε`. The floor
    is the one `weak_duality` of DualBound.lean gives. This is the line of decision D: a far answer
    beside a second solve without one is returned only on this proof.
  * D2 `some_turned_duals_prove_the_objective` — REFUTED: "duals with a sign turned prove no
    objective": where the dual is worth less than `ε`, both signs do (23 of 425 planted faults).

  What is NOT claimed: anything about doubles; that a reduced answer the engine calls optimal
  misses by no more than some amount; that an answer the gate lets through is optimal (it misses what the
  reduced one missed: what §4.2 took there it takes here); that the Swift code meets the hypotheses.

  Core Lean only (no Mathlib).  Check with:  lean CarriedMiss.lean
-/

namespace CarriedMiss

/-! ## Sizes and sums (copied from PostsolveQuotients.lean and DualBound.lean) -/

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

theorem sumN_mul : ∀ (n : Nat) (k : Rat) (f : Fin n → Rat),
    sumN n (fun j => k * f j) = k * sumN n f := by
  intro n
  induction n with
  | zero => intro k f; simp [sumN]
  | succ n ih =>
    intro k f
    simp only [sumN]
    rw [ih k (fun i => f i.castSucc)]
    grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

/-- Two families that differ in one entry have sums that differ by that entry's difference. -/
theorem sumN_one_changed : ∀ (n : Nat) (f g : Fin n → Rat) (i : Fin n),
    (∀ k, k ≠ i → f k = g k) → sumN n f - sumN n g = f i - g i := by
  intro n
  induction n with
  | zero => intro f g i _; exact i.elim0
  | succ n ih =>
    intro f g i h
    simp only [sumN]
    by_cases hi : i = Fin.last n
    · subst hi
      have e : sumN n (fun k => f k.castSucc) = sumN n (fun k => g k.castSucc) :=
        sumN_congr n _ _ (fun k => h k.castSucc (by
          intro hk
          have := congrArg Fin.val hk
          simp at this
          omega))
      rw [e]; grind
    · have hlt : i.val < n := by
        have h1 := i.isLt
        have h2 : i.val ≠ n := fun hv => hi (Fin.ext (by simp [hv]))
        omega
      have hi' : i = (⟨i.val, hlt⟩ : Fin n).castSucc := by
        apply Fin.ext; simp
      have h1 := ih (fun k => f k.castSucc) (fun k => g k.castSucc) ⟨i.val, hlt⟩ (fun k hk => h k.castSucc (by
        intro hc
        apply hk
        apply Fin.ext
        have := congrArg Fin.val hc
        simpa using this))
      have h2 : f (Fin.last n) = g (Fin.last n) := h (Fin.last n) (fun hc => hi hc.symm)
      have h3 : f i = f (⟨i.val, hlt⟩ : Fin n).castSucc := by rw [← hi']
      have h4 : g i = g (⟨i.val, hlt⟩ : Fin n).castSucc := by rw [← hi']
      rw [h3, h4, ← h1, h2]
      grind

/-! ## C. The gate at one place -/

/-- What the gate excuses at a place: the reduced cost `d` of the expanded answer is the carried
one, `d0`, within the allowance `τ`. -/
def excused (d d0 τ : Rat) : Prop := qabs (d - d0) ≤ τ

/-- **C1.** -/
theorem an_addition_is_seen_whatever_was_carried (d0 added τ : Rat) (h : τ < qabs added) :
    ¬ excused (d0 + added) d0 τ := by
  unfold excused
  have e : d0 + added - d0 = added := by grind
  rw [e]
  intro h1
  grind

/-- **C2.** -/
theorem what_was_carried_starts_nothing (d0 added τ : Rat) (h : qabs added ≤ τ) :
    excused (d0 + added) d0 τ := by
  unfold excused
  have e : d0 + added - d0 = added := by grind
  rw [e]
  exact h

/-- **C3.** -/
theorem a_turned_dual_is_seen (d0 τ : Rat) (h : τ < 2 * qabs d0) : ¬ excused (-d0) d0 τ := by
  unfold excused
  intro h1
  have h2 := qabs_bounds h1
  unfold qabs at h
  grind

/-- **C4.** A value `e + added` beyond a bound, `e` of it carried, is within the room `e + τ` exactly
where `added` is within `τ`. -/
theorem an_excess_beyond_the_carried_one (e added τ : Rat) : e + added ≤ e + τ ↔ added ≤ τ := by
  constructor <;> intro h <;> grind

/-- **C5.** -/
theorem with_nothing_carried_it_is_the_measure (d τ : Rat) : excused d 0 τ ↔ qabs d ≤ τ := by
  unfold excused
  have e : d - 0 = d := by grind
  rw [e]

/-- **C6.** -/
theorem what_passes_is_no_larger_than_what_was_carried (d d0 τ : Rat) (h : excused d d0 τ) :
    qabs d ≤ qabs d0 + τ := by
  unfold excused at h
  have h1 := qabs_bounds h
  unfold qabs
  grind

/-- The larger of two numbers. -/
def larger (p q : Rat) : Rat := if p ≤ q then q else p

/-- **C7 (REFUTED: "an answer whose largest miss is no larger than the reduced answer's got none
from its postsolve").** 1/10 carried at the first place, 1/20 added at the second. -/
theorem the_largest_miss_says_nothing_of_the_place :
    ¬ ∀ (a b a' b' τ : Rat), 0 < τ → larger (qabs a') (qabs b') ≤ larger (qabs a) (qabs b) →
        excused a' a τ ∧ excused b' b τ := by
  intro h
  have h1 := h (1 / 10) 0 (1 / 10) (1 / 20) (1 / 10000000) (by decide +kernel) (by decide +kernel)
  have h2 := h1.2
  unfold excused at h2
  have h3 := qabs_bounds h2
  grind

/-! ## F. Places that the reduced problem does not have -/

/-- The reduced cost `d_j = c_j − Σ_i a_ij·y_i`. -/
def rc {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) (j : Fin n) : Rat :=
  c j - sumN m (fun i => A i j * y i)

/-- **F1.** A slack column, no cost and an entry in row `i` alone, has the reduced cost `−a·y_i`. -/
theorem a_slack_has_its_rows_dual {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (i : Fin m) (s : Fin n) (hc : c s = 0) (h0 : ∀ k, k ≠ i → A k s = 0) :
    rc A c y s = -(A i s * y i) := by
  have h : sumN m (fun k => A k s * y k) - sumN m (fun _ => (0 : Rat)) = A i s * y i - 0 :=
    sumN_one_changed m (fun k => A k s * y k) (fun _ => (0 : Rat)) i (fun k hk => by
      show A k s * y k = 0
      rw [h0 k hk]
      grind)
  rw [sumN_zero] at h
  unfold rc
  rw [hc]
  grind

/-- **F2.** A column that is `ρ` times another, cost and entries, has `ρ` times its reduced cost. -/
theorem a_merged_column_has_its_partners {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat)
    (y : Fin m → Rat) (k r : Fin n) (ρ : Rat) (hc : c r = ρ * c k) (hA : ∀ i, A i r = ρ * A i k) :
    rc A c y r = ρ * rc A c y k := by
  have h1 : sumN m (fun i => A i r * y i) = sumN m (fun i => ρ * (A i k * y i)) :=
    sumN_congr m _ _ (fun i => by
      show A i r * y i = ρ * (A i k * y i)
      rw [hA i]
      grind)
  have h2 : sumN m (fun i => ρ * (A i k * y i)) = ρ * sumN m (fun i => A i k * y i) :=
    sumN_mul m ρ (fun i => A i k * y i)
  unfold rc
  rw [h1, h2, hc]
  grind

/-- **F3.** The dual of a singleton row with the entry `a` is its column's reduced cost over `a`, so
what was carried there is carried here over `a`. -/
theorem a_claimed_dual_is_a_quotient (δ δ0 a : Rat) : δ / a - δ0 / a = (δ - δ0) / a := by
  rw [Rat.div_def, Rat.div_def, Rat.div_def]
  grind

/-- **F4.** A row that is `ρ` times another, given that one's dual over `ρ` in its place, leaves each
column the reduced cost it had. -/
theorem a_duplicate_row_takes_the_dual (a ρ y : Rat) (hρ : ρ ≠ 0) : ρ * a * (y / ρ) = a * y := by
  have e : ρ * ρ⁻¹ = 1 := Rat.mul_inv_cancel ρ hρ
  have h : ρ * a * (y * ρ⁻¹) = ρ * ρ⁻¹ * (a * y) := by grind
  rw [Rat.div_def, h, e]
  grind

/-- **F5, first half.** The equation `a_r·x_r + a_k·x_k = b` with `a_k = q·a_r`: whatever its dual `y`
is, `d_k − q·d_r` is the same number (`g_k`, `g_r` the two reduced costs without it). It is the reduced
cost of the kept column in the problem without the equation. -/
theorem the_equation_does_not_move_it (gk gr ak ar y q : Rat) (hq : ak = q * ar) :
    (gk - ak * y) - q * (gr - ar * y) = gk - q * gr := by
  subst hq
  grind

/-- **F5, second half.** Where the equation's dual leaves the kept column 0, the other has `−d/q`. -/
theorem a_doubleton_moves_the_reduced_cost (dk dr q d : Rat) (hq : q ≠ 0) (h : dk - q * dr = d)
    (h0 : dk = 0) : dr = -(d / q) := by
  have e : q * q⁻¹ = 1 := Rat.mul_inv_cancel q hq
  have h1 : q * dr = -d := by grind
  have h2 : q * q⁻¹ * dr = q * dr * q⁻¹ := by grind
  rw [e, h1] at h2
  rw [Rat.div_def]
  grind

/-- **F6 (REFUTED: "a wrong sign within the tolerance leaves a dominated column within it").** The
numbers of seed 171 of the review: the dual −7.41e-10 of a row in which the column has 3.58e12. -/
theorem a_wrong_sign_grows_at_a_dominated_column :
    ¬ ∀ (a y τ : Rat), 0 < τ → qabs y ≤ τ → qabs (a * y) ≤ τ := by
  intro h
  have h1 := h 3576375218917 (-741 / 1000000000000) (1 / 10000000) (by grind) (by unfold qabs; grind)
  have h2 := qabs_bounds h1
  grind

/-! ## S. What the split of a merged column cuts off -/

theorem mul_bound {a t e : Rat} (h : qabs t ≤ e) : qabs (a * t) ≤ qabs a * e := by
  have hb := qabs_bounds h
  by_cases ha : a < 0
  · have e1 : qabs a = -a := by unfold qabs; grind
    have h1 : 0 ≤ (-a) * (e - t) := Rat.mul_nonneg (by grind) (by grind)
    have h2 : 0 ≤ (-a) * (e + t) := Rat.mul_nonneg (by grind) (by grind)
    rw [e1]
    apply qabs_le <;> grind
  · have e1 : qabs a = a := by unfold qabs; grind
    have h1 : 0 ≤ a * (e - t) := Rat.mul_nonneg (by grind) (by grind)
    have h2 : 0 ≤ a * (e + t) := Rat.mul_nonneg (by grind) (by grind)
    rw [e1]
    apply qabs_le <;> grind

/-- **S1.** The row `a` at the point `z'`, whose columns are each within `e_j` of those of `z`. -/
theorem the_split_moves_a_row_by_what_it_cuts_off : ∀ (n : Nat) (a z z' e : Fin n → Rat),
    (∀ j, qabs (z' j - z j) ≤ e j) →
      qabs (sumN n (fun j => a j * z' j) - sumN n (fun j => a j * z j)) ≤ sumN n (fun j => qabs (a j) * e j) := by
  intro n
  induction n with
  | zero =>
    intro a z z' e _
    show qabs ((0 : Rat) - 0) ≤ 0
    unfold qabs
    grind
  | succ n ih =>
    intro a z z' e h
    simp only [sumN]
    have h1 := ih (fun i => a i.castSucc) (fun i => z i.castSucc) (fun i => z' i.castSucc) (fun i => e i.castSucc)
      (fun i => h i.castSucc)
    have h2 := mul_bound (a := a (Fin.last n)) (h (Fin.last n))
    have h3 := qabs_bounds h1
    have h4 := qabs_bounds h2
    apply qabs_le <;> grind

/-- **S2.** A row with the side `u`, met but for `e0` before the split, is met but for `e0` and what
the split cut off. -/
theorem a_row_holds_but_for_what_was_cut (n : Nat) (a z z' e : Fin n → Rat) (u e0 : Rat)
    (h : ∀ j, qabs (z' j - z j) ≤ e j) (h0 : sumN n (fun j => a j * z j) ≤ u + e0) :
    sumN n (fun j => a j * z' j) ≤ u + (e0 + sumN n (fun j => qabs (a j) * e j)) := by
  have h1 := qabs_bounds (the_split_moves_a_row_by_what_it_cuts_off n a z z' e h)
  grind

/-- **S3.** A value within `τ` of a bound, moved by at most `s`, is within `s + τ` of it. -/
theorem at_its_bound_but_for_what_was_cut (v v' b τ s : Rat) (h : qabs (v - b) ≤ τ) (h' : qabs (v' - v) ≤ s) :
    qabs (v' - b) ≤ s + τ := by
  have h1 := qabs_bounds h
  have h2 := qabs_bounds h'
  apply qabs_le <;> grind

/-! ## D. A far answer that is returned -/

/-- **D1.** `floor` is under the cost of every feasible point (`weak_duality`), and the point's
objective `O` is within `ε` of it: no feasible point is cheaper by more than `ε`. -/
theorem a_floor_close_to_the_objective_proves_it {α : Type} (feasible : α → Prop) (cost : α → Rat)
    (floor O ε : Rat) (hf : ∀ z, feasible z → floor ≤ cost z) (h : O - floor ≤ ε) :
    ∀ z, feasible z → O ≤ cost z + ε := by
  intro z hz
  have h1 := hf z hz
  grind

/-- The floor that the dual `y` of the row `0 ≤ x ≤ 1` puts under the cost 0 over `0 ≤ x ≤ 1`: the row
pays with the side its sign names, and the column's reduced cost `−y` with the bound its own does. -/
def boxFloor (y : Rat) : Rat := (if 0 < y then y * 0 else y * 1) + (if 0 < y then -y * 1 else -y * 0)

/-- `boxFloor` is a floor: the cost of every point is 0. -/
theorem boxFloor_is_a_floor (y : Rat) : boxFloor y ≤ 0 := by
  unfold boxFloor
  by_cases h : 0 < y
  · simp only [h, ↓reduceIte]; grind
  · simp only [h, ↓reduceIte]; grind

/-- **D2 (REFUTED: "duals with a sign turned prove no objective").** With the dual 1/10000000 on that
row, and with it turned, the floor is within 1/1000000 of the optimum 0. -/
theorem some_turned_duals_prove_the_objective :
    ¬ ∀ (y ε : Rat), 0 < ε → y ≠ 0 → 0 - boxFloor y ≤ ε → ¬ 0 - boxFloor (-y) ≤ ε := by
  intro h
  have h1 : (0 : Rat) - boxFloor (1 / 10000000) ≤ 1 / 1000000 := by unfold boxFloor; grind
  have h2 : (0 : Rat) - boxFloor (-(1 / 10000000)) ≤ 1 / 1000000 := by unfold boxFloor; grind
  exact h (1 / 10000000) (1 / 1000000) (by grind) (by grind) h1 h2

end CarriedMiss

#print axioms CarriedMiss.an_addition_is_seen_whatever_was_carried
#print axioms CarriedMiss.what_was_carried_starts_nothing
#print axioms CarriedMiss.a_turned_dual_is_seen
#print axioms CarriedMiss.an_excess_beyond_the_carried_one
#print axioms CarriedMiss.with_nothing_carried_it_is_the_measure
#print axioms CarriedMiss.what_passes_is_no_larger_than_what_was_carried
#print axioms CarriedMiss.the_largest_miss_says_nothing_of_the_place
#print axioms CarriedMiss.a_slack_has_its_rows_dual
#print axioms CarriedMiss.a_merged_column_has_its_partners
#print axioms CarriedMiss.a_claimed_dual_is_a_quotient
#print axioms CarriedMiss.a_duplicate_row_takes_the_dual
#print axioms CarriedMiss.the_equation_does_not_move_it
#print axioms CarriedMiss.a_doubleton_moves_the_reduced_cost
#print axioms CarriedMiss.a_wrong_sign_grows_at_a_dominated_column
#print axioms CarriedMiss.the_split_moves_a_row_by_what_it_cuts_off
#print axioms CarriedMiss.a_row_holds_but_for_what_was_cut
#print axioms CarriedMiss.at_its_bound_but_for_what_was_cut
#print axioms CarriedMiss.a_floor_close_to_the_objective_proves_it
#print axioms CarriedMiss.boxFloor_is_a_floor
#print axioms CarriedMiss.some_turned_duals_prove_the_objective
