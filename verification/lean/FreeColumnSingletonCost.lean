/-
  FreeColumnSingletonCost.lean — core Lean 4 (no Mathlib, no imports), everything over `Rat`.

  Setting. The free-column-singleton rule removes a free column j with one entry `a ≠ 0` in an
  equation and updates the cost of another column k of that row (entry `w`):
  * exact quotient `cj / a`, exact new cost `exact = ck - cj / a * w`;
  * in doubles `q ≈ cj / a`, `cost ≈ ck - q * w` (one fused operation);
  * `u` the unit roundoff; `Tr = u * |q * w|`; `Td ≈ Tr` (what the code computes).
  Reading A writes 0 when `|cost| ≤ Td`; reading B when `|cost| ≤ Td + F`, `F ≥ 0`.

  Rounding models (stated as explicit hypotheses on each theorem):
  * (E) `hq : |q - cj / a| ≤ u * |q|`, `hc : |cost - (ck - q * w)| ≤ u * |cost|`;
  * (R) `rnd` monotone and odd, `cost = rnd (ck - q * w)`, `Td = rnd Tr`.

  The hypothesis `a ≠ 0` is not needed by any theorem (division by 0 is 0 in `Rat`, and every
  argument only uses `cj / a` as a number), so it is left out.

  `absr x` is `|x|`, written with `if`.
-/

namespace FreeColumnSingletonCost

/-! ## Helpers -/

/-- `|x|`. -/
def absr (x : Rat) : Rat := if 0 ≤ x then x else -x

theorem absr_bounds (x : Rat) : x ≤ absr x ∧ -x ≤ absr x := by
  unfold absr; split <;> grind

theorem absr_le {x k : Rat} (h1 : x ≤ k) (h2 : -x ≤ k) : absr x ≤ k := by
  unfold absr; split <;> grind

theorem absr_nonneg (x : Rat) : 0 ≤ absr x := by
  unfold absr; split <;> grind

theorem absr_le_iff {x k : Rat} : absr x ≤ k ↔ (x ≤ k ∧ -x ≤ k) := by
  constructor
  · intro h; have := absr_bounds x; grind
  · intro ⟨h1, h2⟩; exact absr_le h1 h2

theorem absr_sub_comm (x y : Rat) : absr (x - y) = absr (y - x) := by
  unfold absr; split <;> split <;> grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem absr_mul (x y : Rat) : absr (x * y) = absr x * absr y := by
  unfold absr
  by_cases hx : 0 ≤ x <;> by_cases hy : 0 ≤ y
  · have := Rat.mul_nonneg hx hy
    simp only [hx, hy, this, ite_true]
  · have h := Rat.mul_nonneg hx (show 0 ≤ -y by grind)
    simp only [hx, hy, ite_true, ite_false]
    split <;> grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) hy
    simp only [hx, hy, ite_true, ite_false]
    split <;> grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) (show 0 ≤ -y by grind)
    simp only [hx, hy, ite_false]
    split <;> grind

/-- The core estimate: with `|q - qs| ≤ u * |q|`, `|(qs - q) * w| ≤ u * |q * w|`. -/
theorem quotient_error_times_w {q qs w u : Rat} (hq : absr (q - qs) ≤ u * absr q) :
    absr ((qs - q) * w) ≤ u * absr (q * w) := by
  rw [absr_mul, absr_sub_comm, absr_mul]
  have := mul_le_mul_of_nonneg (absr_nonneg w) hq
  grind

/-- `ck - q * w = exact + (cj / a - q) * w`. -/
theorem split_fused (ck q w qs : Rat) : ck - q * w = (ck - qs * w) + (qs - q) * w := by
  grind

/-! ## 1. Accounted rounding (E) -/

theorem accounted_rounding {cj a ck w q cost u : Rat}
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost) :
    absr (cost - (ck - cj / a * w)) ≤ u * absr (q * w) + u * absr cost := by
  have h1 := quotient_error_times_w (w := w) hq
  have b1 := absr_bounds ((cj / a - q) * w)
  have b2 := absr_bounds (cost - (ck - q * w))
  apply absr_le <;> grind

/-! ## 2. An exact zero is caught (R + hq) -/

theorem exact_zero_is_caught {cj a ck w q cost u Td : Rat} (rnd : Rat → Rat)
    (hmono : ∀ x y, x ≤ y → rnd x ≤ rnd y) (hodd : ∀ x, rnd (-x) = -rnd x)
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hcost : cost = rnd (ck - q * w)) (hTd : Td = rnd (u * absr (q * w))) :
    ck - cj / a * w = 0 → absr cost ≤ Td := by
  intro h0
  have h1 := quotient_error_times_w (w := w) hq
  have b1 := absr_bounds ((cj / a - q) * w)
  have e := split_fused ck q w (cj / a)
  have up := hmono _ _ (show ck - q * w ≤ u * absr (q * w) by grind)
  have lo := hmono _ _ (show -(u * absr (q * w)) ≤ ck - q * w by grind)
  rw [hodd] at lo
  apply absr_le <;> grind

/-! ## 3. An exact zero is caught, error-bound form (E) -/

theorem exact_zero_is_caught_by_bounds {cj a ck w q cost u : Rat}
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost) :
    ck - cj / a * w = 0 → absr cost * (1 - u) ≤ u * absr (q * w) := by
  intro h0
  have h1 := accounted_rounding (w := w) (ck := ck) hq hc
  have b1 := absr_bounds (cost - (ck - cj / a * w))
  have : absr cost ≤ u * absr (q * w) + u * absr cost := by
    apply absr_le <;> grind
  grind

/-! ## 4. A kept cost has the exact sign (R + hq) -/

theorem kept_cost_has_the_exact_sign {cj a ck w q cost u Td : Rat} (rnd : Rat → Rat)
    (hmono : ∀ x y, x ≤ y → rnd x ≤ rnd y) (hodd : ∀ x, rnd (-x) = -rnd x)
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hcost : cost = rnd (ck - q * w)) (hTd : Td = rnd (u * absr (q * w))) :
    (Td < cost → 0 < ck - cj / a * w) ∧ (cost < -Td → ck - cj / a * w < 0) := by
  have h1 := quotient_error_times_w (w := w) hq
  have b1 := absr_bounds ((cj / a - q) * w)
  have e := split_fused ck q w (cj / a)
  constructor
  · intro hk
    apply Classical.byContradiction
    intro hn
    have up := hmono _ _ (show ck - q * w ≤ u * absr (q * w) by grind)
    grind
  · intro hk
    apply Classical.byContradiction
    intro hn
    have lo := hmono _ _ (show -(u * absr (q * w)) ≤ ck - q * w by grind)
    rw [hodd] at lo
    grind

/-! ## 5. A written zero is near zero (E + hT) -/

theorem written_zero_is_near_zero {cj a ck w q cost u Td : Rat} (hu : 0 ≤ u)
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost)
    (hT : Td ≤ (1 + u) * (u * absr (q * w))) :
    absr cost ≤ Td →
      absr (ck - cj / a * w) ≤ ((1 + u) * (1 + u) + 1) * (u * absr (q * w)) := by
  intro hw
  have h1 := accounted_rounding (w := w) (ck := ck) hq hc
  have b1 := absr_bounds (cost - (ck - cj / a * w))
  have b2 := absr_bounds cost
  -- (1 + u) * |cost| ≤ (1 + u) * (1 + u) * Tr
  have m := mul_le_mul_of_nonneg (show 0 ≤ 1 + u by grind) (Rat.le_trans hw hT)
  apply absr_le <;> grind

/-! ## 6. What writing 0 costs in the objective -/

theorem objective_moves_within_the_rounding {cj a ck w q cost u Td : Rat} (hu : 0 ≤ u)
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost)
    (hT : Td ≤ (1 + u) * (u * absr (q * w))) (x : Rat) :
    absr cost ≤ Td →
      absr (0 * x - (ck - cj / a * w) * x)
        ≤ ((1 + u) * (1 + u) + 1) * (u * absr (q * w)) * absr x := by
  intro hw
  have h := written_zero_is_near_zero hu hq hc hT hw
  have e : 0 * x - (ck - cj / a * w) * x = (-(ck - cj / a * w)) * x := by grind
  have e2 : absr (-(ck - cj / a * w)) = absr (ck - cj / a * w) := by
    have := absr_sub_comm (ck - cj / a * w) 0
    have z1 : ck - cj / a * w - 0 = ck - cj / a * w := by grind
    have z2 : 0 - (ck - cj / a * w) = -(ck - cj / a * w) := by grind
    rw [z1, z2] at this; exact this.symm
  rw [e, absr_mul, e2]
  have := mul_le_mul_of_nonneg (absr_nonneg x) h
  grind

/-! ## 7. Reading B: a floor `F ≥ 0` -/

theorem floor_is_never_stricter {cost Td F : Rat} (hF : 0 ≤ F) :
    absr cost ≤ Td → absr cost ≤ Td + F := by
  intro h; grind

theorem floor_written_zero_is_near_zero {cj a ck w q cost u Td F : Rat} (hu : 0 ≤ u)
    (_hF : 0 ≤ F)
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost)
    (hT : Td ≤ (1 + u) * (u * absr (q * w))) :
    absr cost ≤ Td + F →
      absr (ck - cj / a * w) ≤ ((1 + u) * (1 + u) + 1) * (u * absr (q * w)) + (1 + u) * F := by
  intro hw
  have h1 := accounted_rounding (w := w) (ck := ck) hq hc
  have b1 := absr_bounds (cost - (ck - cj / a * w))
  have b2 := absr_bounds cost
  have m := mul_le_mul_of_nonneg (show 0 ≤ 1 + u by grind)
    (show absr cost ≤ (1 + u) * (u * absr (q * w)) + F by grind)
  apply absr_le <;> grind

theorem floor_catches_rounded_data {cj a ck chat delta D w q cost u : Rat}
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost)
    (hck : ck = chat + delta) (hD : absr delta ≤ D) (hpay : chat - cj / a * w = 0) :
    absr cost * (1 - u) ≤ D + u * absr (q * w) := by
  have h1 := quotient_error_times_w (w := w) hq
  have b1 := absr_bounds ((cj / a - q) * w)
  have e := split_fused ck q w (cj / a)
  have bd := absr_bounds delta
  have bc := absr_bounds (cost - (ck - q * w))
  have b := absr_bounds cost
  have : absr cost ≤ D + u * absr (q * w) + u * absr cost := by
    apply absr_le <;> grind
  grind

/-! ## 8. The review example -/

theorem the_review_example :
    let u : Rat := 1 / 2 ^ 53
    let cj : Rat := 1
    let a : Rat := 3
    let w : Rat := 3
    let ck : Rat := 1
    let q : Rat := 1 / 3 - 1 / (3 * 2 ^ 54)
    let cost : Rat := 1 / 2 ^ 54
    let Td : Rat := 1 / 2 ^ 53
    ck - cj / a * w = 0 ∧ ck - q * w = cost ∧ absr (q - cj / a) ≤ u * absr q ∧
      absr cost ≤ Td := by
  intro u cj a w ck q cost Td
  refine ⟨?_, ?_, ?_, ?_⟩
  · show (1 : Rat) - 1 / 3 * 3 = 0
    grind
  · show (1 : Rat) - (1 / 3 - 1 / (3 * 2 ^ 54)) * 3 = 1 / 2 ^ 54
    grind
  · show absr ((1 / 3 - 1 / (3 * 2 ^ 54) : Rat) - 1 / 3)
        ≤ (1 / 2 ^ 53 : Rat) * absr (1 / 3 - 1 / (3 * 2 ^ 54))
    unfold absr
    split <;> split <;> grind
  · show absr (1 / 2 ^ 54 : Rat) ≤ 1 / 2 ^ 53
    unfold absr
    split <;> grind

/-! ## 9. Absolute bound on the quotient's rounding (subnormal quotients)

  A subnormal quotient (or one that underflowed to 0) is off by up to `e = 2^-1075` whatever its
  size, so `hq` (relative) can fail; `hqa : |q - cj / a| ≤ e` replaces it, and the threshold is
  `Td = rnd (e * |w|)`.
-/

/-- With `|q - qs| ≤ e`, `|(qs - q) * w| ≤ e * |w|`. -/
theorem quotient_error_times_w_abs {q qs w e : Rat} (hqa : absr (q - qs) ≤ e) :
    absr ((qs - q) * w) ≤ e * absr w := by
  rw [absr_mul, absr_sub_comm]
  have := mul_le_mul_of_nonneg (absr_nonneg w) hqa
  grind

theorem accounted_rounding_abs {cj a ck w q cost u e : Rat}
    (hqa : absr (q - cj / a) ≤ e)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost) :
    absr (cost - (ck - cj / a * w)) ≤ e * absr w + u * absr cost := by
  have h1 := quotient_error_times_w_abs (w := w) hqa
  have b1 := absr_bounds ((cj / a - q) * w)
  have b2 := absr_bounds (cost - (ck - q * w))
  apply absr_le <;> grind

theorem exact_zero_is_caught_abs {cj a ck w q cost e Td : Rat} (rnd : Rat → Rat)
    (hmono : ∀ x y, x ≤ y → rnd x ≤ rnd y) (hodd : ∀ x, rnd (-x) = -rnd x)
    (hqa : absr (q - cj / a) ≤ e)
    (hcost : cost = rnd (ck - q * w)) (hTd : Td = rnd (e * absr w)) :
    ck - cj / a * w = 0 → absr cost ≤ Td := by
  intro h0
  have h1 := quotient_error_times_w_abs (w := w) hqa
  have b1 := absr_bounds ((cj / a - q) * w)
  have e' := split_fused ck q w (cj / a)
  have up := hmono _ _ (show ck - q * w ≤ e * absr w by grind)
  have lo := hmono _ _ (show -(e * absr w) ≤ ck - q * w by grind)
  rw [hodd] at lo
  apply absr_le <;> grind

theorem kept_cost_has_the_exact_sign_abs {cj a ck w q cost e Td : Rat} (rnd : Rat → Rat)
    (hmono : ∀ x y, x ≤ y → rnd x ≤ rnd y) (hodd : ∀ x, rnd (-x) = -rnd x)
    (hqa : absr (q - cj / a) ≤ e)
    (hcost : cost = rnd (ck - q * w)) (hTd : Td = rnd (e * absr w)) :
    (Td < cost → 0 < ck - cj / a * w) ∧ (cost < -Td → ck - cj / a * w < 0) := by
  have h1 := quotient_error_times_w_abs (w := w) hqa
  have b1 := absr_bounds ((cj / a - q) * w)
  have e' := split_fused ck q w (cj / a)
  constructor
  · intro hk
    apply Classical.byContradiction
    intro hn
    have up := hmono _ _ (show ck - q * w ≤ e * absr w by grind)
    grind
  · intro hk
    apply Classical.byContradiction
    intro hn
    have lo := hmono _ _ (show -(e * absr w) ≤ ck - q * w by grind)
    rw [hodd] at lo
    grind

theorem written_zero_is_near_zero_abs {cj a ck w q cost u e Td : Rat} (hu : 0 ≤ u)
    (hqa : absr (q - cj / a) ≤ e)
    (hc : absr (cost - (ck - q * w)) ≤ u * absr cost)
    (hT : Td ≤ (1 + u) * (e * absr w)) :
    absr cost ≤ Td →
      absr (ck - cj / a * w) ≤ ((1 + u) * (1 + u) + 1) * (e * absr w) := by
  intro hw
  have h1 := accounted_rounding_abs (w := w) (ck := ck) hqa hc
  have b1 := absr_bounds (cost - (ck - cj / a * w))
  have b2 := absr_bounds cost
  have m := mul_le_mul_of_nonneg (show 0 ≤ 1 + u by grind) (Rat.le_trans hw hT)
  apply absr_le <;> grind

/-- At `e = u * |q|` the absolute threshold is the relative one. -/
theorem relative_is_an_instance (u q w : Rat) : (u * absr q) * absr w = u * absr (q * w) := by
  rw [absr_mul]; grind

/-- Theorem 2 re-derived from its `_abs` form at `e = u * |q|`. -/
theorem exact_zero_is_caught_from_abs {cj a ck w q cost u Td : Rat} (rnd : Rat → Rat)
    (hmono : ∀ x y, x ≤ y → rnd x ≤ rnd y) (hodd : ∀ x, rnd (-x) = -rnd x)
    (hq : absr (q - cj / a) ≤ u * absr q)
    (hcost : cost = rnd (ck - q * w)) (hTd : Td = rnd (u * absr (q * w))) :
    ck - cj / a * w = 0 → absr cost ≤ Td :=
  exact_zero_is_caught_abs rnd hmono hodd hq hcost (by rw [relative_is_an_instance]; exact hTd)

/-- The subnormal example: the absolute forms hold (with equality), the relative forms fail. -/
theorem the_subnormal_example :
    let cj : Rat := 3 / 2 ^ 1074
    let a : Rat := 2
    let w : Rat := 2 ^ 1000
    let ck : Rat := 3 / 2 ^ 75
    let q : Rat := 1 / 2 ^ 1073
    let cost : Rat := -1 / 2 ^ 75
    let e : Rat := 1 / 2 ^ 1075
    let u : Rat := 1 / 2 ^ 53
    ck - cj / a * w = 0 ∧ ck - q * w = cost ∧ absr (q - cj / a) ≤ e ∧
      absr cost = e * absr w ∧
      ¬ (absr (q - cj / a) ≤ u * absr q) ∧ ¬ (absr cost ≤ u * absr (q * w)) := by
  intro cj a w ck q cost e u
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · show (3 / 2 ^ 75 : Rat) - 3 / 2 ^ 1074 / 2 * 2 ^ 1000 = 0
    grind
  · show (3 / 2 ^ 75 : Rat) - 1 / 2 ^ 1073 * 2 ^ 1000 = -1 / 2 ^ 75
    grind
  · show absr ((1 / 2 ^ 1073 : Rat) - 3 / 2 ^ 1074 / 2) ≤ 1 / 2 ^ 1075
    unfold absr; split <;> grind
  · show absr (-1 / 2 ^ 75 : Rat) = 1 / 2 ^ 1075 * absr (2 ^ 1000)
    unfold absr; split <;> split <;> grind
  · show ¬ (absr ((1 / 2 ^ 1073 : Rat) - 3 / 2 ^ 1074 / 2) ≤ 1 / 2 ^ 53 * absr (1 / 2 ^ 1073))
    unfold absr; split <;> split <;> grind
  · show ¬ (absr (-1 / 2 ^ 75 : Rat) ≤ 1 / 2 ^ 53 * absr (1 / 2 ^ 1073 * 2 ^ 1000))
    unfold absr; split <;> split <;> grind

end FreeColumnSingletonCost

#print axioms FreeColumnSingletonCost.accounted_rounding
#print axioms FreeColumnSingletonCost.exact_zero_is_caught
#print axioms FreeColumnSingletonCost.exact_zero_is_caught_by_bounds
#print axioms FreeColumnSingletonCost.kept_cost_has_the_exact_sign
#print axioms FreeColumnSingletonCost.written_zero_is_near_zero
#print axioms FreeColumnSingletonCost.objective_moves_within_the_rounding
#print axioms FreeColumnSingletonCost.floor_is_never_stricter
#print axioms FreeColumnSingletonCost.floor_written_zero_is_near_zero
#print axioms FreeColumnSingletonCost.floor_catches_rounded_data
#print axioms FreeColumnSingletonCost.the_review_example
#print axioms FreeColumnSingletonCost.accounted_rounding_abs
#print axioms FreeColumnSingletonCost.exact_zero_is_caught_abs
#print axioms FreeColumnSingletonCost.kept_cost_has_the_exact_sign_abs
#print axioms FreeColumnSingletonCost.written_zero_is_near_zero_abs
#print axioms FreeColumnSingletonCost.relative_is_an_instance
#print axioms FreeColumnSingletonCost.exact_zero_is_caught_from_abs
#print axioms FreeColumnSingletonCost.the_subnormal_example
