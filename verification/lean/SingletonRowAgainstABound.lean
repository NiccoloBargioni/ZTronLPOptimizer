/-
  SingletonRowAgainstABound.lean — a column l ≤ z ≤ u (l < u) and a singleton row that,
  with its coefficient divided out, allows exactly p ≤ z ≤ q, over the rationals.
  Core Lean 4 only (no Mathlib, no imports).

  The row asks for a value beyond one bound of the column. These statements compare the
  two readings of "within tolerance" (the gap in the column's units, and the miss in the
  row's own units) and say what moving the column onto the row's value costs elsewhere.
-/

namespace SingletonRowAgainstABound

/-- Helper: a positive factor keeps a strict order. -/
theorem mul_lt_mul_pos (a x y : Rat) (ha : 0 < a) (h : x < y) : a * x < a * y := by
  have hd : 0 < y - x := by grind
  have := Rat.mul_pos ha hd
  grind

/-- Helper: a nonnegative factor keeps a weak order. -/
theorem mul_le_mul_nonneg (a x y : Rat) (ha : 0 ≤ a) (h : x ≤ y) : a * x ≤ a * y :=
  Rat.mul_le_mul_of_nonneg_left h ha

/-- Helper: a nonpositive factor reverses a weak order. -/
theorem mul_le_mul_nonpos (b x y : Rat) (hb : b ≤ 0) (h : x ≤ y) : b * y ≤ b * x := by
  have hn : 0 ≤ -b := by grind
  have := Rat.mul_le_mul_of_nonneg_left h hn
  grind

/-- Helper: dividing by a nonzero coefficient and multiplying back gives the value. -/
theorem mul_div_self (a L : Rat) (ha : a ≠ 0) : a * (L / a) = L := by
  grind

/-- 1. A row above the upper bound has no point in common with the column's box. -/
theorem no_point_of_the_box (l u p q : Rat) :
    u < p → ¬ ∃ z, l ≤ z ∧ z ≤ u ∧ p ≤ z ∧ z ≤ q := by
  intro h ⟨z, _, hzu, hpz, _⟩
  grind

/-- 2. A point of the widened box meets the row exactly when the gap is at most the tolerance. -/
theorem point_within_tolerance_iff (l u p q t : Rat) :
    0 ≤ t → l < u → u < p → p ≤ q →
    ((∃ z, l - t ≤ z ∧ z ≤ u + t ∧ p ≤ z ∧ z ≤ q) ↔ p - u ≤ t) := by
  intro ht hlu hup hpq
  constructor
  · intro ⟨z, _, hzu, hpz, _⟩
    grind
  · intro hg
    exact ⟨p, by grind, by grind, Rat.le_refl, hpq⟩

/-- 3. When the gap is within tolerance, the row's own value p is such a point. -/
theorem rows_value_is_such_a_point (l u p q t : Rat) :
    l < u → u < p → p ≤ q → p - u ≤ t →
    (l ≤ p ∧ p ≤ u + t ∧ p ≤ p ∧ p ≤ q) := by
  intro hlu hup hpq hg
  exact ⟨by grind, by grind, Rat.le_refl, hpq⟩

/-- 4. Of all values the row allows, p is the one nearest the upper bound. -/
theorem rows_value_misses_the_bound_least (u p z : Rat) :
    u < p → p ≤ z → p - u ≤ z - u := by
  intro _ h
  grind

/-- 5a. Mirror image below the lower bound: a point exists exactly when l − q is within tolerance. -/
theorem point_within_tolerance_iff_below (l u p q t : Rat) :
    0 ≤ t → l < u → q < l → p ≤ q →
    ((∃ z, l - t ≤ z ∧ z ≤ u + t ∧ p ≤ z ∧ z ≤ q) ↔ l - q ≤ t) := by
  intro ht hlu hql hpq
  constructor
  · intro ⟨z, hlz, _, _, hzq⟩
    grind
  · intro hg
    exact ⟨q, by grind, by grind, hpq, Rat.le_refl⟩

/-- 5b. Mirror image below the lower bound: the row's value q is such a point. -/
theorem rows_value_is_such_a_point_below (l u p q t : Rat) :
    l < u → q < l → p ≤ q → l - q ≤ t →
    (l - t ≤ q ∧ q ≤ u ∧ p ≤ q ∧ q ≤ q) := by
  intro hlu hql hpq hg
  exact ⟨by grind, by grind, hpq, Rat.le_refl⟩

/-- 6a. With a positive coefficient the row L ≤ a·z reads as the value bound L/a ≤ z. -/
theorem row_as_a_value_pos (a L z : Rat) :
    0 < a → (L ≤ a * z ↔ L / a ≤ z) := by
  intro ha
  have hne : a ≠ 0 := by grind
  have hm := mul_div_self a L hne
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have hlt : z < L / a := by grind
    have := mul_lt_mul_pos a z (L / a) ha hlt
    grind
  · intro h
    have := mul_le_mul_nonneg a (L / a) z (Rat.le_of_lt ha) h
    grind

/-- 6b. With a negative coefficient the row L ≤ a·z reads as the value bound z ≤ L/a. -/
theorem row_as_a_value_neg (a L z : Rat) :
    a < 0 → (L ≤ a * z ↔ z ≤ L / a) := by
  intro ha
  have hne : a ≠ 0 := by grind
  have hm := mul_div_self a L hne
  have hna : 0 < -a := by grind
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have hlt : L / a < z := by grind
    have := mul_lt_mul_pos (-a) (L / a) z hna hlt
    grind
  · intro h
    have := mul_le_mul_nonpos a z (L / a) (Rat.le_of_lt ha) h
    grind

/-- 6c. The row's miss at the bound u, in its own units, is the coefficient times the gap. -/
theorem miss_in_row_units (a L u : Rat) :
    a ≠ 0 → L - a * u = a * (L / a - u) := by
  intro ha
  have hm := mul_div_self a L ha
  grind

/-- 7a. A large coefficient: the gap is within tolerance, but the miss in row units is not. -/
theorem strict_reading_refuses_a_point_within_tolerance :
    let a : Rat := 1000
    let L : Rat := 1000 + 1 / 1000000
    let u : Rat := 1
    let t : Rat := 1 / 10000000
    0 < a ∧ u < L / a ∧ L / a - u ≤ t ∧ t < L - a * u := by
  intro a L u t
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- 7b. A small coefficient: the miss in row units is within tolerance, but the gap is not. -/
theorem column_reading_refuses_where_the_end_is_within_tolerance :
    let a : Rat := 1 / 1000
    let L : Rat := 1 / 1000 + 12 / 100000000000
    let u : Rat := 1
    let t : Rat := 1 / 10000000
    0 < a ∧ u < L / a ∧ L - a * u ≤ t ∧ t < L / a - u := by
  intro a L u t
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- 8a. For a coefficient at most 1, a gap within tolerance gives a row miss within tolerance. -/
theorem column_reading_implies_row_reading_small (a g t : Rat) :
    0 < a → a ≤ 1 → 0 ≤ g → g ≤ t → a * g ≤ t := by
  intro _ ha1 hg hgt
  have := Rat.mul_le_mul_of_nonneg_left ha1 hg
  grind

/-- 8b. For a coefficient at least 1, a row miss within tolerance gives a gap within tolerance. -/
theorem row_reading_implies_column_reading_large (a g t : Rat) :
    1 ≤ a → 0 ≤ g → a * g ≤ t → g ≤ t := by
  intro ha1 hg hag
  have := Rat.mul_le_mul_of_nonneg_left ha1 hg
  grind

/-- 9a. Another row with a nonnegative coefficient still holds when the column moves up to p. -/
theorem other_row_gains_or_keeps (b s lo u p : Rat) :
    0 ≤ b → u ≤ p → lo ≤ b * u + s → lo ≤ b * p + s := by
  intro hb hup h
  have := mul_le_mul_nonneg b u p hb hup
  grind

/-- 9b. Another row with a nonpositive coefficient loses at most |b|·t when the column moves to p. -/
theorem other_row_loses_at_most (b s lo u p t : Rat) :
    b ≤ 0 → u ≤ p → p - u ≤ t → lo ≤ b * u + s → lo + b * t ≤ b * p + s := by
  intro hb _ hg h
  have := mul_le_mul_nonpos b (p - u) t hb hg
  grind

/-- 10a. A nonnegative reduced cost is taken over by the row with a nonnegative dual value. -/
theorem row_takes_a_nonnegative_reduced_cost (a d : Rat) :
    0 < a → 0 ≤ d → (0 ≤ d / a ∧ d - a * (d / a) = 0) := by
  intro ha hd
  have hne : a ≠ 0 := by grind
  have hm := mul_div_self a d hne
  constructor
  · apply Classical.byContradiction
    intro hn
    have hlt : d / a < 0 := by grind
    have := mul_lt_mul_pos a (d / a) 0 ha hlt
    grind
  · grind

/-- 10b. A negative reduced cost times the distance to the missed bound is at most |d|·t in size. -/
theorem complementarity_at_the_missed_bound (d u p t : Rat) :
    d < 0 → u ≤ p → p - u ≤ t → (d * t ≤ d * (p - u) ∧ d * (p - u) ≤ 0) := by
  intro hd hup hg
  have h1 := mul_le_mul_nonpos d (p - u) t (Rat.le_of_lt hd) hg
  have h0 : 0 ≤ p - u := by grind
  have h2 := mul_le_mul_nonpos d 0 (p - u) (Rat.le_of_lt hd) h0
  constructor
  · exact h1
  · grind

end SingletonRowAgainstABound

#print axioms SingletonRowAgainstABound.no_point_of_the_box
#print axioms SingletonRowAgainstABound.point_within_tolerance_iff
#print axioms SingletonRowAgainstABound.rows_value_is_such_a_point
#print axioms SingletonRowAgainstABound.rows_value_misses_the_bound_least
#print axioms SingletonRowAgainstABound.point_within_tolerance_iff_below
#print axioms SingletonRowAgainstABound.rows_value_is_such_a_point_below
#print axioms SingletonRowAgainstABound.row_as_a_value_pos
#print axioms SingletonRowAgainstABound.row_as_a_value_neg
#print axioms SingletonRowAgainstABound.miss_in_row_units
#print axioms SingletonRowAgainstABound.strict_reading_refuses_a_point_within_tolerance
#print axioms SingletonRowAgainstABound.column_reading_refuses_where_the_end_is_within_tolerance
#print axioms SingletonRowAgainstABound.column_reading_implies_row_reading_small
#print axioms SingletonRowAgainstABound.row_reading_implies_column_reading_large
#print axioms SingletonRowAgainstABound.other_row_gains_or_keeps
#print axioms SingletonRowAgainstABound.other_row_loses_at_most
#print axioms SingletonRowAgainstABound.row_takes_a_nonnegative_reduced_cost
#print axioms SingletonRowAgainstABound.complementarity_at_the_missed_bound
