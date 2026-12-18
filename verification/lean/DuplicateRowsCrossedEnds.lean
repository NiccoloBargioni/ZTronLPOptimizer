/-
  DuplicateRowsCrossedEnds.lean — a removed row b ≈ λ·a merged into the kept row a (presolve,
  duplicate rows) when the ends of the merged row cross, over the rationals. Core Lean 4 only
  (no Mathlib, no imports).

  `λ` is written `lam` (a keyword of Lean). |x| is core's `Rat.abs`. The kept row has activity
  `t`, the removed row has activity `s`, and the removed row is `lam` times the kept one up to
  a deviation: `hd : Rat.abs (lam * t - s) ≤ E`. The removed row asks `L ≤ s` and/or `s ≤ U`;
  the kept row asks `l ≤ t` and/or `t ≤ u`. An end `e` of the kept row that comes from the
  removed row is given in product form (no division), e.g. `lam * e = L - E`. `g` is the gap
  by which the ends cross, `D` what the end was moved out by before, `tauK`, `tauR` the
  tolerances of the kept and the removed row. No sign hypothesis on `E`, `D`, `tauK`, `tauR`
  is used anywhere.

  Map "statement → theorem name".
  * 1 end moved out by the deviation  → `relaxed_lower_pos`, `relaxed_upper_pos`,
                                         `relaxed_lower_neg`, `relaxed_upper_neg`
  * 2 merged point vs removed row     → `merged_point_lower_pos`, `merged_point_upper_pos`,
                                         `merged_point_lower_neg`, `merged_point_upper_neg`
  * 3 end moved onto the kept end     → `moved_lower_pos`, `moved_upper_pos`,
                                         `moved_lower_neg`, `moved_upper_neg`
  * 4 the verdict (a conjunction)     → `verdict_lower_pos`, `verdict_upper_pos`,
                                         `verdict_lower_neg`, `verdict_upper_neg`
  * 5 the rule as it was              → `kept_units_alone_not_enough`,
                                         `wide_move_breaks_the_removed_row`
  * 6 the chain                       → `chain_point_satisfies_every_row`,
                                         `chain_end_as_stored_crosses`,
                                         `chain_end_moved_out_does_not_cross`
  Helpers (copied from DuplicateRowsMerge.lean or new): `mul_le_mul_of_nonneg`,
  `mul_le_mul_of_nonpos`, `le_of_mul_le_mul_pos`, `le_of_mul_le_mul_neg`,
  `lt_of_mul_lt_mul_pos`, `lt_of_mul_lt_mul_neg`, `abs_le_iff`.
-/

namespace DuplicateRowsCrossedEnds

/-! ## Helpers -/

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem le_of_mul_le_mul_pos {d a b : Rat} (hd : 0 < d) (h : d * a ≤ d * b) : a ≤ b := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos hd (show 0 < a - b by grind)
  grind

theorem le_of_mul_le_mul_neg {d a b : Rat} (hd : d < 0) (h : d * a ≤ d * b) : b ≤ a := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos (show 0 < -d by grind) (show 0 < b - a by grind)
  grind

theorem lt_of_mul_lt_mul_pos {d a b : Rat} (hd : 0 < d) (h : d * a < d * b) : a < b := by
  apply Classical.byContradiction
  intro hn
  have := mul_le_mul_of_nonneg (Rat.le_of_lt hd) (show b ≤ a by grind)
  grind

theorem lt_of_mul_lt_mul_neg {d a b : Rat} (hd : d < 0) (h : d * a < d * b) : b < a := by
  apply Classical.byContradiction
  intro hn
  have := mul_le_mul_of_nonpos (Rat.le_of_lt hd) (show a ≤ b by grind)
  grind

theorem abs_le_iff {u c : Rat} : Rat.abs u ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs
  split <;> grind

/-! ## 1. The end moved out by the deviation is implied by the removed row -/

theorem relaxed_lower_pos (t s lam E L e : Rat) (hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (hs : L ≤ s) (he : lam * e = L - E) : e ≤ t := by
  have d := abs_le_iff.1 hd
  exact le_of_mul_le_mul_pos hl (by grind)

theorem relaxed_upper_pos (t s lam E U e : Rat) (hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (hs : s ≤ U) (he : lam * e = U + E) : t ≤ e := by
  have d := abs_le_iff.1 hd
  exact le_of_mul_le_mul_pos hl (by grind)

theorem relaxed_lower_neg (t s lam E U e : Rat) (hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (hs : s ≤ U) (he : lam * e = U + E) : e ≤ t := by
  have d := abs_le_iff.1 hd
  exact le_of_mul_le_mul_neg hl (by grind)

theorem relaxed_upper_neg (t s lam E L e : Rat) (hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (hs : L ≤ s) (he : lam * e = L - E) : t ≤ e := by
  have d := abs_le_iff.1 hd
  exact le_of_mul_le_mul_neg hl (by grind)

/-! ## 2. A point of the merged row is within twice the deviation of the removed row -/

theorem merged_point_lower_pos (t s lam E L e : Rat) (hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = L - E) (ht : e ≤ t) :
    L - 2 * E ≤ s := by
  have d := abs_le_iff.1 hd
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) ht
  grind

theorem merged_point_upper_pos (t s lam E U e : Rat) (hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = U + E) (ht : t ≤ e) :
    s ≤ U + 2 * E := by
  have d := abs_le_iff.1 hd
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) ht
  grind

theorem merged_point_lower_neg (t s lam E U e : Rat) (hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = U + E) (ht : e ≤ t) :
    s ≤ U + 2 * E := by
  have d := abs_le_iff.1 hd
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) ht
  grind

theorem merged_point_upper_neg (t s lam E L e : Rat) (hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = L - E) (ht : t ≤ e) :
    L - 2 * E ≤ s := by
  have d := abs_le_iff.1 hd
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) ht
  grind

/-! ## 3. The end moved onto the kept row's end where the ends cross by `g` -/

theorem moved_lower_pos (t s lam E L D e g u : Rat) (_hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = L - D) (hg : g = e - u) (ht : t = u) :
    L - (lam * g + D + E) ≤ s := by
  have d := abs_le_iff.1 hd
  have k : lam * t = lam * e - lam * g := by rw [ht, hg]; grind
  grind

theorem moved_upper_pos (t s lam E U D e g l : Rat) (_hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = U + D) (hg : g = l - e) (ht : t = l) :
    s ≤ U + (lam * g + D + E) := by
  have d := abs_le_iff.1 hd
  have k : lam * t = lam * e + lam * g := by rw [ht, hg]; grind
  grind

theorem moved_lower_neg (t s lam E U D e g u : Rat) (_hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = U + D) (hg : g = e - u) (ht : t = u) :
    s ≤ U + (-lam * g + D + E) := by
  have d := abs_le_iff.1 hd
  have k : lam * t = lam * e - lam * g := by rw [ht, hg]; grind
  grind

theorem moved_upper_neg (t s lam E L D e g l : Rat) (_hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = L - D) (hg : g = l - e) (ht : t = l) :
    L - (-lam * g + D + E) ≤ s := by
  have d := abs_le_iff.1 hd
  have k : lam * t = lam * e + lam * g := by rw [ht, hg]; grind
  grind

/-! ## 4. The verdict -/

theorem verdict_lower_pos (t s lam E L D e g u tauK tauR : Rat) (hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = L - D) (hg : g = e - u)
    (hK : lam * g > lam * tauK + (E - D)) (hR : lam * g > tauR + (E - D)) :
    (t ≤ u → s < L - tauR) ∧ (L ≤ s → u + tauK < t) := by
  have d := abs_le_iff.1 hd
  have k : lam * u = lam * e - lam * g := by rw [hg]; grind
  constructor
  · intro htu
    have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) htu
    grind
  · intro hs
    have k2 : lam * (u + tauK) = lam * u + lam * tauK := by grind
    exact lt_of_mul_lt_mul_pos hl (by grind)

theorem verdict_upper_pos (t s lam E U D e g l tauK tauR : Rat) (hl : 0 < lam)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = U + D) (hg : g = l - e)
    (hK : lam * g > lam * tauK + (E - D)) (hR : lam * g > tauR + (E - D)) :
    (l ≤ t → U + tauR < s) ∧ (s ≤ U → t < l - tauK) := by
  have d := abs_le_iff.1 hd
  have k : lam * l = lam * e + lam * g := by rw [hg]; grind
  constructor
  · intro hlt
    have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) hlt
    grind
  · intro hs
    have k2 : lam * (l - tauK) = lam * l - lam * tauK := by grind
    exact lt_of_mul_lt_mul_pos hl (by grind)

theorem verdict_lower_neg (t s lam E U D e g u tauK tauR : Rat) (hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = U + D) (hg : g = e - u)
    (hK : -lam * g > -lam * tauK + (E - D)) (hR : -lam * g > tauR + (E - D)) :
    (t ≤ u → U + tauR < s) ∧ (s ≤ U → u + tauK < t) := by
  have d := abs_le_iff.1 hd
  have k : lam * u = lam * e - lam * g := by rw [hg]; grind
  constructor
  · intro htu
    have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) htu
    grind
  · intro hs
    have k2 : lam * (u + tauK) = lam * u + lam * tauK := by grind
    exact lt_of_mul_lt_mul_neg hl (by grind)

theorem verdict_upper_neg (t s lam E L D e g l tauK tauR : Rat) (hl : lam < 0)
    (hd : Rat.abs (lam * t - s) ≤ E) (he : lam * e = L - D) (hg : g = l - e)
    (hK : -lam * g > -lam * tauK + (E - D)) (hR : -lam * g > tauR + (E - D)) :
    (l ≤ t → s < L - tauR) ∧ (L ≤ s → t < l - tauK) := by
  have d := abs_le_iff.1 hd
  have k : lam * l = lam * e + lam * g := by rw [hg]; grind
  constructor
  · intro hlt
    have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) hlt
    grind
  · intro hs
    have k2 : lam * (l - tauK) = lam * l - lam * tauK := by grind
    exact lt_of_mul_lt_mul_neg hl (by grind)

/-! ## 5. Two concrete statements about the rule as it was -/

/-- Witness `t = 9e-5`, `s = 9e-8`: the gap 9e-5 in the kept row's units is far beyond 1e-7,
and yet this point satisfies the kept row and is within `0 + 1e-7` of the removed row's end,
i.e. it breaks the removed row by 9e-8 only. -/
theorem kept_units_alone_not_enough :
    ∃ t s : Rat, 9 / 100000 ≤ t ∧ s = (1 / 1000) * t ∧ s ≤ 0 + 1 / 10000000 ∧
      (9 / 100000 : Rat) - 0 / (1 / 1000) > 1 / 10000000 :=
  ⟨9 / 100000, 9 / 100000000, by grind, by grind, by grind, by grind⟩

theorem wide_move_breaks_the_removed_row (t s : Rat) (ht : t = 0) (hs : s = 1 * t) :
    (9 / 100 : Rat) ≤ (1 / 10000000) * 1000000 ∧ 9 / 100 - s > 1 / 10000000 := by
  subst ht
  constructor <;> grind

/-! ## 6. The chain -/

theorem chain_point_satisfies_every_row :
    let c : Rat := 1 - 5 / 100000000000
    let x : Rat := 50003 / 100000000000 - 1
    let y : Rat := 1;
    -1 ≤ 1000000 * x + 1000000 * y ∧ 1000000 * x + 1000000 * y ≤ 1 ∧
      x + c * y ≤ 5 / 10000000 ∧ 1000002 / 1000000 ≤ 2000000 * x + 2000000 * y ∧
      -1 ≤ x ∧ x ≤ 1 ∧ 0 ≤ y ∧ y ≤ 1 := by
  intro c x y
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

theorem chain_end_as_stored_crosses :
    (5 / 10000000 : Rat) / (1 / 1000000) < (1000002 / 1000000) / 2 := by
  grind

theorem chain_end_moved_out_does_not_cross :
    (5 / 10000000 + 5 / 100000000000 : Rat) / (1 / 1000000) ≥ (1000002 / 1000000) / 2 := by
  grind

end DuplicateRowsCrossedEnds

#print axioms DuplicateRowsCrossedEnds.relaxed_lower_pos
#print axioms DuplicateRowsCrossedEnds.relaxed_upper_pos
#print axioms DuplicateRowsCrossedEnds.relaxed_lower_neg
#print axioms DuplicateRowsCrossedEnds.relaxed_upper_neg
#print axioms DuplicateRowsCrossedEnds.merged_point_lower_pos
#print axioms DuplicateRowsCrossedEnds.merged_point_upper_pos
#print axioms DuplicateRowsCrossedEnds.merged_point_lower_neg
#print axioms DuplicateRowsCrossedEnds.merged_point_upper_neg
#print axioms DuplicateRowsCrossedEnds.moved_lower_pos
#print axioms DuplicateRowsCrossedEnds.moved_upper_pos
#print axioms DuplicateRowsCrossedEnds.moved_lower_neg
#print axioms DuplicateRowsCrossedEnds.moved_upper_neg
#print axioms DuplicateRowsCrossedEnds.verdict_lower_pos
#print axioms DuplicateRowsCrossedEnds.verdict_upper_pos
#print axioms DuplicateRowsCrossedEnds.verdict_lower_neg
#print axioms DuplicateRowsCrossedEnds.verdict_upper_neg
#print axioms DuplicateRowsCrossedEnds.kept_units_alone_not_enough
#print axioms DuplicateRowsCrossedEnds.wide_move_breaks_the_removed_row
#print axioms DuplicateRowsCrossedEnds.chain_point_satisfies_every_row
#print axioms DuplicateRowsCrossedEnds.chain_end_as_stored_crosses
#print axioms DuplicateRowsCrossedEnds.chain_end_moved_out_does_not_cross
