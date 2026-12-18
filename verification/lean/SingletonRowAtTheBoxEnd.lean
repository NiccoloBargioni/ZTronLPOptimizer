/-
  SingletonRowAtTheBoxEnd.lean — a singleton row rl ≤ a·x ≤ ru against the column's box
  xl ≤ x ≤ xu, over the rationals. Core Lean 4 only (no Mathlib, no imports).

  When the row asks for a value outside the box, the presolve judges the row at the box end
  nearest to it. These statements say that end is the best point of the box for the row, so
  the verdict at the end is the verdict for the whole box.
-/

namespace SingletonRowAtTheBoxEnd

/-- Helper: a·(u − v) ≥ 0 for a > 0, v ≤ u. -/
theorem mul_sub_nonneg_pos (a u v : Rat) (ha : 0 < a) (h : v ≤ u) : 0 ≤ a * (u - v) := by
  have hd : 0 ≤ u - v := by grind
  exact Rat.mul_nonneg (Rat.le_of_lt ha) hd

/-- Helper: (−a)·(u − v) ≥ 0 for a < 0, v ≤ u. -/
theorem mul_sub_nonneg_neg (a u v : Rat) (ha : a < 0) (h : v ≤ u) : 0 ≤ (-a) * (u - v) := by
  have hd : 0 ≤ u - v := by grind
  have hn : 0 ≤ -a := by grind
  exact Rat.mul_nonneg hn hd

/-- 1. a > 0, the row's lower side: no point of the box misses it by less than the upper end. -/
theorem lower_side_pos (a x xu rl : Rat) :
    0 < a → x ≤ xu → rl - a * xu ≤ rl - a * x := by
  intro ha h
  have := mul_sub_nonneg_pos a xu x ha h
  grind

/-- 2. a < 0, the row's lower side: the nearest end is the lower end. -/
theorem lower_side_neg (a x xl rl : Rat) :
    a < 0 → xl ≤ x → rl - a * xl ≤ rl - a * x := by
  intro ha h
  have := mul_sub_nonneg_neg a x xl ha h
  grind

/-- 3. a > 0, the row's upper side: the nearest end is the lower end. -/
theorem upper_side_pos (a x xl ru : Rat) :
    0 < a → xl ≤ x → a * xl - ru ≤ a * x - ru := by
  intro ha h
  have := mul_sub_nonneg_pos a x xl ha h
  grind

/-- 4. a < 0, the row's upper side: the nearest end is the upper end. -/
theorem upper_side_neg (a x xu ru : Rat) :
    a < 0 → x ≤ xu → a * xu - ru ≤ a * x - ru := by
  intro ha h
  have := mul_sub_nonneg_neg a xu x ha h
  grind

/-- 5. Refused at the end (a > 0): every point of the box misses the row by more than t. -/
theorem refused_at_the_end_is_refused_in_the_box (a xl xu rl t : Rat) :
    0 < a → t < rl - a * xu → ∀ x, xl ≤ x → x ≤ xu → t < rl - a * x := by
  intro ha ht x _ hxu
  have := lower_side_pos a x xu rl ha hxu
  grind

/-- 6. Refused at the end (a < 0): every point of the box misses the row by more than t. -/
theorem refused_at_the_end_is_refused_in_the_box_neg (a xl xu rl t : Rat) :
    a < 0 → t < rl - a * xl → ∀ x, xl ≤ x → x ≤ xu → t < rl - a * x := by
  intro ha ht x hxl _
  have := lower_side_neg a x xl rl ha hxl
  grind

/-- 7. Accepted at the end: a point of the box misses the row by at most t (the end itself). -/
theorem accepted_at_the_end (a xl xu rl t : Rat) :
    xl ≤ xu → rl - a * xu ≤ t → ∃ x, xl ≤ x ∧ x ≤ xu ∧ rl - a * x ≤ t := by
  intro h ht
  exact ⟨xu, h, Rat.le_refl, ht⟩

/-- 8. The situation itself: no point of the box satisfies the row exactly. -/
theorem outside_the_box_means_no_exact_point (a xu rl : Rat) :
    0 < a → a * xu < rl → ∀ x, x ≤ xu → a * x < rl := by
  intro ha h x hx
  have := mul_sub_nonneg_pos a xu x ha hx
  grind

/-- 9. The second row is missed by its coefficient times the distance of the two values. -/
theorem two_rows_at_the_first_value (a' b2 l z : Rat) :
    a' * l = b2 → b2 - a' * z = a' * (l - z) := by
  intro h
  grind

/-- 10a. Large coefficient: a distance of 5e-8 (within 1e-7) is a miss of 0.05 (above it). -/
theorem own_units_example :
    (1000000 : Rat) * (1 / 20000000) = 1 / 20 ∧ (1 : Rat) / 20000000 ≤ 1 / 10000000 ∧
      (1 : Rat) / 10000000 < 1 / 20 := by
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- 10b. Small coefficient: a distance of 5e-5 (above 1e-7) is a miss of 5e-8 (within it). -/
theorem own_units_example_small :
    ((1 : Rat) / 1000) * (1 / 20000) = 1 / 20000000 ∧ (1 : Rat) / 10000000 < 1 / 20000 ∧
      (1 : Rat) / 20000000 ≤ 1 / 10000000 := by
  refine ⟨?_, ?_, ?_⟩ <;> grind

end SingletonRowAtTheBoxEnd
