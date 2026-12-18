/-
  DuplicateRowsMovedEnd.lean — the end a duplicate row gives after a move (presolve rule P7),
  over the rationals. Core Lean 4 only (no Mathlib, no imports).

  All numbers are in the units of the kept row. `Estar` is the exact end of the removed row,
  `q` that end as stored (a rounded quotient), `r` bounds the rounding: `|q − Estar| ≤ r`.
  A lower end `q` above the kept row's upper end `u` is moved onto `u` (gap `g = q − u`) and
  keeps `r` as its rounding number; a later rule reads "at least `u − r`". An upper end `q`
  below the kept row's lower end `l` is moved onto `l` (gap `g = l − q`); a later rule reads
  "at most `l + r`". `λ` is written `lam`; |x| is core's `Rat.abs`.

  Map "statement → theorem name".
  * 1 the moved end is implied        → `moved_lower_end_is_implied`,
                                         `moved_upper_end_is_implied`
  * 2 an allowed point is near        → `moved_lower_end_point_is_near`,
                                         `moved_upper_end_point_is_near`
  * 3 the same in the removed units   → `moved_lower_end_point_is_near_pos`,
                                         `moved_lower_end_point_is_near_neg`
  * 4 the rule as it was              → `the_move_as_a_rounding_number_doubles_the_gap`,
                                         `without_the_move_the_point_is_not_allowed`
  Helpers (copied from DuplicateRowsCrossedEnds.lean): `mul_le_mul_of_nonneg`,
  `mul_le_mul_of_nonpos`, `abs_le_iff`.
-/

namespace DuplicateRowsMovedEnd

/-! ## Helpers -/

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem abs_le_iff {u c : Rat} : Rat.abs u ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs
  split <;> grind

/-! ## 1. The moved end is implied by the removed row -/

/-- A lower end moved onto the kept row's upper end `u`, read with the rounding number `r`
of the removed row's own end and no more, is implied by the removed row. -/
theorem moved_lower_end_is_implied (u q Estar r s : Rat)
    (hgap : u < q) (hr : Rat.abs (q - Estar) ≤ r) (hs : Estar ≤ s) : u - r ≤ s := by
  have d := abs_le_iff.1 hr
  grind

theorem moved_upper_end_is_implied (l q Estar r s : Rat)
    (hgap : q < l) (hr : Rat.abs (q - Estar) ≤ r) (hs : s ≤ Estar) : s ≤ l + r := by
  have d := abs_le_iff.1 hr
  grind

/-! ## 2. A point the moved end allows is near the removed row -/

/-- A point that the moved end allows misses the removed row by at most the gap and twice
the rounding. -/
theorem moved_lower_end_point_is_near (u q Estar r g t : Rat)
    (hg : g = q - u) (hr : Rat.abs (q - Estar) ≤ r) (ht : u - r ≤ t) :
    Estar - (g + 2 * r) ≤ t := by
  have d := abs_le_iff.1 hr
  grind

theorem moved_upper_end_point_is_near (l q Estar r g t : Rat)
    (hg : g = l - q) (hr : Rat.abs (q - Estar) ≤ r) (ht : t ≤ l + r) :
    t ≤ Estar + (g + 2 * r) := by
  have d := abs_le_iff.1 hr
  grind

/-! ## 3. The same in the removed row's own units -/

/-- The same in the removed row's own units, for a factor `lam` of either sign: with
`s = lam * t` the removed row's value and `L = lam * Estar` its end. -/
theorem moved_lower_end_point_is_near_pos (lam u q Estar r g t : Rat) (hl : 0 < lam)
    (hg : g = q - u) (hr : Rat.abs (q - Estar) ≤ r) (ht : u - r ≤ t) :
    lam * Estar - lam * (g + 2 * r) ≤ lam * t := by
  have n := moved_lower_end_point_is_near u q Estar r g t hg hr ht
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) n
  grind

theorem moved_lower_end_point_is_near_neg (lam u q Estar r g t : Rat) (hl : lam < 0)
    (hg : g = q - u) (hr : Rat.abs (q - Estar) ≤ r) (ht : u - r ≤ t) :
    lam * t ≤ lam * Estar - lam * (g + 2 * r) := by
  have n := moved_lower_end_point_is_near u q Estar r g t hg hr ht
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) n
  grind

/-! ## 4. The rule as it was -/

/-- What the rule did before: the amount of the move was added to the rounding number, so a
later rule read "at least `u − (r + g)`". With `r = 0` and a gap of 9e-8 the point
`u − g` is allowed and misses the removed row by twice the gap, more than 1e-7. -/
theorem the_move_as_a_rounding_number_doubles_the_gap :
    let u : Rat := 1
    let g : Rat := 9 / 100000000
    let q : Rat := u + g
    let Estar : Rat := q
    let r : Rat := 0
    let t : Rat := u - g
    u - (r + g) ≤ t ∧ Estar - t = 2 * g ∧ (1 : Rat) / 10000000 < Estar - t := by
  intro u g q Estar r t
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- With the rounding number `r` alone the point `u − g` of that example is not allowed. -/
theorem without_the_move_the_point_is_not_allowed :
    let u : Rat := 1
    let g : Rat := 9 / 100000000
    let r : Rat := 0
    let t : Rat := u - g
    ¬ (u - r ≤ t) := by
  intro u g r t
  grind

end DuplicateRowsMovedEnd

#print axioms DuplicateRowsMovedEnd.moved_lower_end_is_implied
#print axioms DuplicateRowsMovedEnd.moved_upper_end_is_implied
#print axioms DuplicateRowsMovedEnd.moved_lower_end_point_is_near
#print axioms DuplicateRowsMovedEnd.moved_upper_end_point_is_near
#print axioms DuplicateRowsMovedEnd.moved_lower_end_point_is_near_pos
#print axioms DuplicateRowsMovedEnd.moved_lower_end_point_is_near_neg
#print axioms DuplicateRowsMovedEnd.the_move_as_a_rounding_number_doubles_the_gap
#print axioms DuplicateRowsMovedEnd.without_the_move_the_point_is_not_allowed
