/-
  DuplicateColumnsMerge.lean — rule P8, the merge of two duplicate columns z = xj + λ·xk and
  the split of the merged column back to a pair, over the rationals. Core Lean 4 only (no
  Mathlib, no imports). `λ` is written `lam`; |x| is core's `Rat.abs`. A bound that may be
  absent is handled by not assuming it (each statement carries only the bounds it uses).

  Map "statement → theorem names": see the report; each section below is headed by its number.
-/

namespace DuplicateColumnsMerge

/-! ## Helpers (copied from the model files or new) -/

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
  have := Rat.mul_nonneg (Rat.le_of_lt hd) (show 0 ≤ a - b by grind)
  grind

theorem lt_of_mul_lt_mul_neg {d a b : Rat} (hd : d < 0) (h : d * a < d * b) : b < a := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem my_if_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem my_if_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬c) :
    (if c then a else b) = b := by simp [h]

theorem mul_div_self' (w lam : Rat) (hl : lam ≠ 0) : lam * (w / lam) = w := by grind

theorem abs_le_iff {u c : Rat} : Rat.abs u ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs
  split <;> grind

theorem abs_mul (u v : Rat) : Rat.abs (u * v) = Rat.abs u * Rat.abs v := by
  by_cases hu : 0 ≤ u
  · by_cases hv : 0 ≤ v
    · have := Rat.mul_nonneg hu hv
      rw [Rat.abs_of_nonneg this, Rat.abs_of_nonneg hu, Rat.abs_of_nonneg hv]
    · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
      rw [Rat.abs_of_nonpos (show u * v ≤ 0 by grind), Rat.abs_of_nonneg hu,
        Rat.abs_of_nonpos (show v ≤ 0 by grind)]
      grind
  · by_cases hv : 0 ≤ v
    · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
      rw [Rat.abs_of_nonpos (show u * v ≤ 0 by grind), Rat.abs_of_nonpos (show u ≤ 0 by grind),
        Rat.abs_of_nonneg hv]
      grind
    · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
      rw [Rat.abs_of_nonneg (show 0 ≤ u * v by grind), Rat.abs_of_nonpos (show u ≤ 0 by grind),
        Rat.abs_of_nonpos (show v ≤ 0 by grind)]
      grind

theorem abs_pos_of_ne {u : Rat} (h : u ≠ 0) : 0 < Rat.abs u := by
  unfold Rat.abs; split <;> grind

theorem div_pos' (a c : Rat) (ha : 0 < a) (hc : 0 < c) : 0 < a / c := by
  apply Classical.byContradiction
  intro hn
  have e := mul_div_self' a c (by grind)
  have := Rat.mul_nonneg (Rat.le_of_lt hc) (show 0 ≤ -(a / c) by grind)
  grind

/-! ## 1. The merged bounds hold on the box; an absent end is no bound -/

theorem merged_lower_pos (lam lj lk xj xk : Rat) (hl : 0 < lam) (hj : lj ≤ xj) (hk : lk ≤ xk) :
    lj + lam * lk ≤ xj + lam * xk := by
  have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) hk; grind

theorem merged_upper_pos (lam uj uk xj xk : Rat) (hl : 0 < lam) (hj : xj ≤ uj) (hk : xk ≤ uk) :
    xj + lam * xk ≤ uj + lam * uk := by
  have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) hk; grind

theorem merged_lower_neg (lam lj uk xj xk : Rat) (hl : lam < 0) (hj : lj ≤ xj) (hk : xk ≤ uk) :
    lj + lam * uk ≤ xj + lam * xk := by
  have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) hk; grind

theorem merged_upper_neg (lam uj lk xj xk : Rat) (hl : lam < 0) (hj : xj ≤ uj) (hk : lk ≤ xk) :
    xj + lam * xk ≤ uj + lam * lk := by
  have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) hk; grind

/-- (iii) no upper end: k has no upper bound, λ > 0. -/
theorem no_upper_k_pos (lam xj xk M : Rat) (hl : 0 < lam) :
    ∃ yk, xk ≤ yk ∧ M ≤ xj + lam * yk := by
  have e := mul_div_self' (M - xj) lam (by grind)
  by_cases h : xk ≤ (M - xj) / lam
  · exact ⟨(M - xj) / lam, h, by grind⟩
  · have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show (M - xj) / lam ≤ xk by grind)
    exact ⟨xk, Rat.le_refl, by grind⟩

/-- (iii) no upper end: k has no lower bound, λ < 0. -/
theorem no_upper_k_neg (lam xj xk M : Rat) (hl : lam < 0) :
    ∃ yk, yk ≤ xk ∧ M ≤ xj + lam * yk := by
  have e := mul_div_self' (M - xj) lam (by grind)
  by_cases h : (M - xj) / lam ≤ xk
  · exact ⟨(M - xj) / lam, h, by grind⟩
  · have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show xk ≤ (M - xj) / lam by grind)
    exact ⟨xk, Rat.le_refl, by grind⟩

/-- (iii) no upper end: j has no upper bound, any λ. -/
theorem no_upper_j (lam xj xk M : Rat) : ∃ yj, xj ≤ yj ∧ M ≤ yj + lam * xk := by
  by_cases h : xj ≤ M - lam * xk
  · exact ⟨M - lam * xk, h, by grind⟩
  · exact ⟨xj, Rat.le_refl, by grind⟩

/-- Mirror: no lower end, k has no lower bound, λ > 0. -/
theorem no_lower_k_pos (lam xj xk M : Rat) (hl : 0 < lam) :
    ∃ yk, yk ≤ xk ∧ xj + lam * yk ≤ M := by
  have e := mul_div_self' (M - xj) lam (by grind)
  by_cases h : (M - xj) / lam ≤ xk
  · exact ⟨(M - xj) / lam, h, by grind⟩
  · have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show xk ≤ (M - xj) / lam by grind)
    exact ⟨xk, Rat.le_refl, by grind⟩

/-- Mirror: no lower end, k has no upper bound, λ < 0. -/
theorem no_lower_k_neg (lam xj xk M : Rat) (hl : lam < 0) :
    ∃ yk, xk ≤ yk ∧ xj + lam * yk ≤ M := by
  have e := mul_div_self' (M - xj) lam (by grind)
  by_cases h : xk ≤ (M - xj) / lam
  · exact ⟨(M - xj) / lam, h, by grind⟩
  · have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show (M - xj) / lam ≤ xk by grind)
    exact ⟨xk, Rat.le_refl, by grind⟩

/-- Mirror: no lower end, j has no lower bound, any λ. -/
theorem no_lower_j (lam xj xk M : Rat) : ∃ yj, yj ≤ xj ∧ yj + lam * xk ≤ M := by
  by_cases h : M - lam * xk ≤ xj
  · exact ⟨M - lam * xk, h, by grind⟩
  · exact ⟨xj, Rat.le_refl, by grind⟩

/-! ## 2. The split keeps z and stays in both boxes -/

theorem split_mid (lam b z : Rat) : (z - lam * b) + lam * b = z := by grind

theorem split_pos_low (lam lj lk b z : Rat) (hl : 0 < lam) (h : z - lam * b < lj) :
    lj + lam * ((z - lj) / lam) = z ∧ (z - lj) / lam < b ∧
      (lj + lam * lk ≤ z → lk ≤ (z - lj) / lam) := by
  have e := mul_div_self' (z - lj) lam (by grind)
  refine ⟨by grind, lt_of_mul_lt_mul_pos hl (by grind), fun h2 => le_of_mul_le_mul_pos hl (by grind)⟩

theorem split_pos_up (lam uj uk b z : Rat) (hl : 0 < lam) (h : uj < z - lam * b) :
    uj + lam * ((z - uj) / lam) = z ∧ b < (z - uj) / lam ∧
      (z ≤ uj + lam * uk → (z - uj) / lam ≤ uk) := by
  have e := mul_div_self' (z - uj) lam (by grind)
  refine ⟨by grind, lt_of_mul_lt_mul_pos hl (by grind), fun h2 => le_of_mul_le_mul_pos hl (by grind)⟩

theorem split_neg_low (lam lj uk b z : Rat) (hl : lam < 0) (h : z - lam * b < lj) :
    lj + lam * ((z - lj) / lam) = z ∧ b < (z - lj) / lam ∧
      (lj + lam * uk ≤ z → (z - lj) / lam ≤ uk) := by
  have e := mul_div_self' (z - lj) lam (by grind)
  refine ⟨by grind, lt_of_mul_lt_mul_neg hl (by grind), fun h2 => le_of_mul_le_mul_neg hl (by grind)⟩

theorem split_neg_up (lam uj lk b z : Rat) (hl : lam < 0) (h : uj < z - lam * b) :
    uj + lam * ((z - uj) / lam) = z ∧ (z - uj) / lam < b ∧
      (z ≤ uj + lam * lk → lk ≤ (z - uj) / lam) := by
  have e := mul_div_self' (z - uj) lam (by grind)
  refine ⟨by grind, lt_of_mul_lt_mul_neg hl (by grind), fun h2 => le_of_mul_le_mul_neg hl (by grind)⟩

/-! ## 3. At an end of the merged range the split is the pair of bounds that compose it -/

/-- The split, branches in the brief's order (middle, below lj, above uj). -/
def split (lj uj lam b z : Rat) : Rat × Rat :=
  if lj ≤ z - lam * b ∧ z - lam * b ≤ uj then (z - lam * b, b)
  else if z - lam * b < lj then (lj, (z - lj) / lam)
  else (uj, (z - uj) / lam)

/-- Statement 3 needs `lj ≤ uj`: without it the end `z = lj + λ·lk` with `b = lk` is split
    to `(uj, …)`. Counterexample lj = 1, uj = 0, λ = 1, lk = b = 0, z = 1. -/
theorem split_end_needs_box_j :
    split 1 0 1 0 (1 + 1 * 0) ≠ ((1 : Rat), (0 : Rat)) := by
  unfold split
  intro h
  split at h
  · rename_i hc; grind
  · split at h
    · rename_i _ hc; grind
    · simp only [Prod.mk.injEq] at h; grind

theorem split_end_pos_lower (lj uj lk lam b : Rat) (hl : 0 < lam) (hj : lj ≤ uj) (hb : lk ≤ b) :
    split lj uj lam b (lj + lam * lk) = (lj, lk) := by
  have hm := mul_le_mul_of_nonneg (Rat.le_of_lt hl) hb
  unfold split
  by_cases hbe : b = lk
  · subst hbe
    rw [my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind
  · have hp := Rat.mul_pos hl (show 0 < b - lk by grind)
    rw [my_if_neg (by grind), my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind

theorem split_end_pos_upper (lj uj uk lam b : Rat) (hl : 0 < lam) (hj : lj ≤ uj) (hb : b ≤ uk) :
    split lj uj lam b (uj + lam * uk) = (uj, uk) := by
  unfold split
  by_cases hbe : b = uk
  · subst hbe
    rw [my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind
  · have hp := Rat.mul_pos hl (show 0 < uk - b by grind)
    rw [my_if_neg (by grind), my_if_neg (by grind)]; simp only [Prod.mk.injEq]; grind

theorem split_end_neg_lower (lj uj uk lam b : Rat) (hl : lam < 0) (hj : lj ≤ uj) (hb : b ≤ uk) :
    split lj uj lam b (lj + lam * uk) = (lj, uk) := by
  unfold split
  by_cases hbe : b = uk
  · subst hbe
    rw [my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind
  · have hp := Rat.mul_pos (show 0 < -lam by grind) (show 0 < uk - b by grind)
    rw [my_if_neg (by grind), my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind

theorem split_end_neg_upper (lj uj lk lam b : Rat) (hl : lam < 0) (hj : lj ≤ uj) (hb : lk ≤ b) :
    split lj uj lam b (uj + lam * lk) = (uj, lk) := by
  unfold split
  by_cases hbe : b = lk
  · subst hbe
    rw [my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind
  · have hp := Rat.mul_pos (show 0 < -lam by grind) (show 0 < b - lk by grind)
    rw [my_if_neg (by grind), my_if_neg (by grind)]; simp only [Prod.mk.injEq]; grind

/-! ## 4. Rows and cost through z -/

theorem row_through_z (a e lam xj xk : Rat) :
    a * xj + e * xk = a * (xj + lam * xk) + (e - lam * a) * xk := by grind

theorem cost_through_z (cj ck lam xj xk : Rat) :
    cj * xj + ck * xk = cj * (xj + lam * xk) + (ck - lam * cj) * xk := by grind

theorem row_deviation (a e lam xj xk M : Rat) (hM : Rat.abs xk ≤ M) :
    Rat.abs (a * xj + e * xk - a * (xj + lam * xk)) ≤ Rat.abs (e - lam * a) * M := by
  have h : a * xj + e * xk - a * (xj + lam * xk) = (e - lam * a) * xk := by grind
  rw [h, abs_mul]
  exact mul_le_mul_of_nonneg Rat.abs_nonneg hM

/-! ## 5. An exact pair: feasibility and optimum through z -/

theorem exact_feasible_iff (R BoxJ BoxK Range : Rat → Prop) (lam : Rat)
    (hA : ∀ xj xk, BoxJ xj → BoxK xk → Range (xj + lam * xk))
    (hB : ∀ z, Range z → ∃ xj xk, BoxJ xj ∧ BoxK xk ∧ xj + lam * xk = z) :
    (∃ xj xk, BoxJ xj ∧ BoxK xk ∧ R (xj + lam * xk)) ↔ ∃ z, Range z ∧ R z := by
  constructor
  · rintro ⟨xj, xk, hj, hk, hr⟩
    exact ⟨_, hA xj xk hj hk, hr⟩
  · rintro ⟨z, hz, hr⟩
    obtain ⟨xj, xk, hj, hk, he⟩ := hB z hz
    exact ⟨xj, xk, hj, hk, he ▸ hr⟩

theorem exact_optimum (R BoxJ BoxK Range : Rat → Prop) (lam cj ck z₀ : Rat)
    (hA : ∀ xj xk, BoxJ xj → BoxK xk → Range (xj + lam * xk))
    (hδ : ck - lam * cj = 0) (h0 : Range z₀ ∧ R z₀)
    (hopt : ∀ z, Range z ∧ R z → cj * z₀ ≤ cj * z) :
    ∀ xj xk, BoxJ xj → BoxK xk → xj + lam * xk = z₀ →
      (BoxJ xj ∧ BoxK xk ∧ R (xj + lam * xk)) ∧
      ∀ yj yk, BoxJ yj → BoxK yk → R (yj + lam * yk) →
        cj * xj + ck * xk ≤ cj * yj + ck * yk := by
  intro xj xk hj hk he
  have ec : ∀ u v : Rat, cj * u + ck * v = cj * (u + lam * v) := by intro u v; grind
  refine ⟨⟨hj, hk, he ▸ h0.2⟩, ?_⟩
  intro yj yk hyj hyk hr
  rw [ec, ec, he]
  exact hopt _ ⟨hA yj yk hyj hyk, hr⟩

/-- (A) for λ > 0, all four bounds present. -/
theorem hA_pos (lam lj uj lk uk : Rat) (hl : 0 < lam) :
    ∀ xj xk, (lj ≤ xj ∧ xj ≤ uj) → (lk ≤ xk ∧ xk ≤ uk) →
      (lj + lam * lk ≤ xj + lam * xk ∧ xj + lam * xk ≤ uj + lam * uk) :=
  fun xj xk hj hk => ⟨merged_lower_pos lam lj lk xj xk hl hj.1 hk.1,
    merged_upper_pos lam uj uk xj xk hl hj.2 hk.2⟩

/-- (B) for λ > 0, with the split at `b = lk`. -/
theorem hB_pos (lam lj uj lk uk : Rat) (hl : 0 < lam) (hj : lj ≤ uj) (hk : lk ≤ uk) :
    ∀ z, (lj + lam * lk ≤ z ∧ z ≤ uj + lam * uk) →
      ∃ xj xk, (lj ≤ xj ∧ xj ≤ uj) ∧ (lk ≤ xk ∧ xk ≤ uk) ∧ xj + lam * xk = z := by
  intro z hz
  by_cases h : z - lam * lk ≤ uj
  · exact ⟨z - lam * lk, lk, ⟨by grind, h⟩, ⟨Rat.le_refl, hk⟩, by grind⟩
  · obtain ⟨e1, e2, e3⟩ := split_pos_up lam uj uk lk z hl (by grind)
    exact ⟨uj, (z - uj) / lam, ⟨hj, Rat.le_refl⟩, ⟨Rat.le_of_lt e2, e3 hz.2⟩, e1⟩

/-- (A) for λ < 0, all four bounds present. -/
theorem hA_neg (lam lj uj lk uk : Rat) (hl : lam < 0) :
    ∀ xj xk, (lj ≤ xj ∧ xj ≤ uj) → (lk ≤ xk ∧ xk ≤ uk) →
      (lj + lam * uk ≤ xj + lam * xk ∧ xj + lam * xk ≤ uj + lam * lk) :=
  fun xj xk hj hk => ⟨merged_lower_neg lam lj uk xj xk hl hj.1 hk.2,
    merged_upper_neg lam uj lk xj xk hl hj.2 hk.1⟩

/-- (B) for λ < 0, with the split at `b = lk`. -/
theorem hB_neg (lam lj uj lk uk : Rat) (hl : lam < 0) (hj : lj ≤ uj) (hk : lk ≤ uk) :
    ∀ z, (lj + lam * uk ≤ z ∧ z ≤ uj + lam * lk) →
      ∃ xj xk, (lj ≤ xj ∧ xj ≤ uj) ∧ (lk ≤ xk ∧ xk ≤ uk) ∧ xj + lam * xk = z := by
  intro z hz
  by_cases h : lj ≤ z - lam * lk
  · exact ⟨z - lam * lk, lk, ⟨h, by grind⟩, ⟨Rat.le_refl, hk⟩, by grind⟩
  · obtain ⟨e1, e2, e3⟩ := split_neg_low lam lj uk lk z hl (by grind)
    exact ⟨lj, (z - lj) / lam, ⟨Rat.le_refl, hj⟩, ⟨Rat.le_of_lt e2, e3 hz.1⟩, e1⟩

theorem exact_feasible_iff_pos (R : Rat → Prop) (lam lj uj lk uk : Rat) (hl : 0 < lam)
    (hj : lj ≤ uj) (hk : lk ≤ uk) :
    (∃ xj xk, (lj ≤ xj ∧ xj ≤ uj) ∧ (lk ≤ xk ∧ xk ≤ uk) ∧ R (xj + lam * xk)) ↔
      ∃ z, (lj + lam * lk ≤ z ∧ z ≤ uj + lam * uk) ∧ R z :=
  exact_feasible_iff R (fun x => lj ≤ x ∧ x ≤ uj) (fun x => lk ≤ x ∧ x ≤ uk)
    (fun z => lj + lam * lk ≤ z ∧ z ≤ uj + lam * uk) lam
    (hA_pos lam lj uj lk uk hl) (hB_pos lam lj uj lk uk hl hj hk)

theorem exact_feasible_iff_neg (R : Rat → Prop) (lam lj uj lk uk : Rat) (hl : lam < 0)
    (hj : lj ≤ uj) (hk : lk ≤ uk) :
    (∃ xj xk, (lj ≤ xj ∧ xj ≤ uj) ∧ (lk ≤ xk ∧ xk ≤ uk) ∧ R (xj + lam * xk)) ↔
      ∃ z, (lj + lam * uk ≤ z ∧ z ≤ uj + lam * lk) ∧ R z :=
  exact_feasible_iff R (fun x => lj ≤ x ∧ x ≤ uj) (fun x => lk ≤ x ∧ x ≤ uk)
    (fun z => lj + lam * uk ≤ z ∧ z ≤ uj + lam * lk) lam
    (hA_neg lam lj uj lk uk hl) (hB_neg lam lj uj lk uk hl hj hk)

/-! ## 6. Reduced costs -/

theorem rc_identity (lam cj ck Sa Se : Rat) :
    ck - Se = lam * (cj - Sa) + (ck - lam * cj) - (Se - lam * Sa) := by grind

theorem rc_exact_pos (lam dj dk : Rat) (hl : 0 < lam) (h : dk = lam * dj) :
    (0 ≤ dj → 0 ≤ dk) ∧ (dj ≤ 0 → dk ≤ 0) := by
  constructor
  · intro hd; have := Rat.mul_nonneg (Rat.le_of_lt hl) hd; grind
  · intro hd; have := Rat.mul_nonneg (Rat.le_of_lt hl) (show 0 ≤ -dj by grind); grind

theorem rc_exact_neg (lam dj dk : Rat) (hl : lam < 0) (h : dk = lam * dj) :
    (0 ≤ dj → dk ≤ 0) ∧ (dj ≤ 0 → 0 ≤ dk) := by
  constructor
  · intro hd; have := Rat.mul_nonneg (show 0 ≤ -lam by grind) hd; grind
  · intro hd; have := Rat.mul_nonneg (show 0 ≤ -lam by grind) (show 0 ≤ -dj by grind); grind

theorem rc_exact_zero (lam dj dk : Rat) (hl : lam ≠ 0) (h : dk = lam * dj) :
    dj = 0 ↔ dk = 0 := by
  constructor
  · intro h0; grind
  · intro h0; grind

/-- From the definitions (δ = 0, ρ = 0) to `dk = λ·dj`. -/
theorem rc_exact_of_defs (lam cj ck Sa Se : Rat) (hδ : ck - lam * cj = 0)
    (hρ : Se - lam * Sa = 0) : ck - Se = lam * (cj - Sa) := by grind

theorem rc_off_pos_nonneg (lam dj δ τ : Rat) (hl : 0 < lam) (hδ : Rat.abs δ ≤ τ) (hd : 0 ≤ dj) :
    -τ ≤ lam * dj + δ := by
  have := Rat.mul_nonneg (Rat.le_of_lt hl) hd; have := (abs_le_iff.1 hδ); grind

theorem rc_off_pos_nonpos (lam dj δ τ : Rat) (hl : 0 < lam) (hδ : Rat.abs δ ≤ τ) (hd : dj ≤ 0) :
    lam * dj + δ ≤ τ := by
  have := Rat.mul_nonneg (Rat.le_of_lt hl) (show 0 ≤ -dj by grind)
  have := (abs_le_iff.1 hδ); grind

theorem rc_off_neg_nonneg (lam dj δ τ : Rat) (hl : lam < 0) (hδ : Rat.abs δ ≤ τ) (hd : 0 ≤ dj) :
    lam * dj + δ ≤ τ := by
  have := Rat.mul_nonneg (show 0 ≤ -lam by grind) hd; have := (abs_le_iff.1 hδ); grind

theorem rc_off_neg_nonpos (lam dj δ τ : Rat) (hl : lam < 0) (hδ : Rat.abs δ ≤ τ) (hd : dj ≤ 0) :
    -τ ≤ lam * dj + δ := by
  have := Rat.mul_nonneg (show 0 ≤ -lam by grind) (show 0 ≤ -dj by grind)
  have := (abs_le_iff.1 hδ); grind

theorem rc_off_zero (lam dj δ τ : Rat) (hδ : Rat.abs δ ≤ τ) (hd : dj = 0) :
    Rat.abs (lam * dj + δ) ≤ τ := by
  subst hd
  have e : lam * 0 + δ = δ := by grind
  rw [e]; exact hδ

theorem rc_off_other (lam dj δ τ : Rat) (hl : lam ≠ 0) (hδ : Rat.abs δ ≤ τ * Rat.abs lam)
    (hk : lam * dj + δ = 0) : Rat.abs dj ≤ τ := by
  have hA := abs_pos_of_ne hl
  have e : δ = -(lam * dj) := by grind
  have e2 : Rat.abs δ = Rat.abs lam * Rat.abs dj := by
    rw [e, ← abs_mul]; unfold Rat.abs; split <;> split <;> grind
  exact le_of_mul_le_mul_pos hA (by grind)

/-! ## 7. Costs in the ratio only to 1e-10: the counterexample -/

def cj7 : Rat := 10000
def ck7 : Rat := 10000 - 9 / 10 ^ 7

theorem cx_in_band :
    Rat.abs (ck7 - 1 * cj7) ≤ (1 / 10 ^ 10) * max (Rat.abs ck7) (Rat.abs (1 * cj7)) := by
  unfold ck7 cj7
  rw [Rat.abs_of_nonneg (show (0 : Rat) ≤ 10000 - 9 / 10 ^ 7 by grind),
    Rat.abs_of_nonneg (show (0 : Rat) ≤ 1 * 10000 by grind),
    Rat.abs_of_nonpos (show (10000 - 9 / 10 ^ 7 : Rat) - 1 * 10000 ≤ 0 by grind)]
  have hm : max (10000 - 9 / 10 ^ 7 : Rat) (1 * 10000) = 10000 := by grind
  rw [hm]; grind

theorem cx_box_lower (xj xk : Rat) (hj : 0 ≤ xj) (_hk : 0 ≤ xk) (hr : 1 ≤ xj + xk) :
    ck7 ≤ cj7 * xj + ck7 * xk := by
  unfold cj7 ck7
  have h1 := mul_le_mul_of_nonneg hj (show (10000 - 9 / 10 ^ 7 : Rat) ≤ 10000 by grind)
  have h2 := mul_le_mul_of_nonneg (show (0 : Rat) ≤ 10000 - 9 / 10 ^ 7 by grind) hr
  grind

theorem cx_box_attained :
    (0 : Rat) ≤ 0 ∧ (0 : Rat) ≤ 10 ∧ (0 : Rat) ≤ 1 ∧ (1 : Rat) ≤ 10 ∧ (1 : Rat) ≤ 0 + 1 ∧
      cj7 * 0 + ck7 * 1 = ck7 := by
  refine ⟨by grind, by grind, by grind, by grind, by grind, by grind⟩

theorem cx_split_costs_more :
    split 0 10 1 0 1 = (1, 0) ∧ cj7 * 1 + ck7 * 0 = ck7 + 9 / 10 ^ 7 ∧
      ck7 - cj7 = -(9 / 10 ^ 7) ∧ ck7 - cj7 < -(1 / 10 ^ 7) := by
  refine ⟨?_, by unfold cj7 ck7; grind, by unfold cj7 ck7; grind, by unfold cj7 ck7; grind⟩
  unfold split
  rw [my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind

theorem cx_unbounded (M : Rat) :
    ∃ xj xk, xj ≤ 10 ∧ 0 ≤ xk ∧ 1 ≤ xj + xk ∧ cj7 * xj + ck7 * xk < M := by
  have ha : 0 ≤ Rat.abs (cj7 - M) := Rat.abs_nonneg
  have hl := (abs_le_iff.1 (Rat.le_refl (a := Rat.abs (cj7 - M))))
  generalize Rat.abs (cj7 - M) = A at ha hl
  have ht : (0 : Rat) ≤ (A + 1) * (10 ^ 7 / 9) := Rat.mul_nonneg (by grind) (by grind)
  refine ⟨1 - (A + 1) * (10 ^ 7 / 9), (A + 1) * (10 ^ 7 / 9), by grind, ht, by grind, ?_⟩
  have e : cj7 * (1 - (A + 1) * (10 ^ 7 / 9)) + ck7 * ((A + 1) * (10 ^ 7 / 9)) =
      cj7 - (A + 1) := by
    unfold ck7 cj7; grind
  rw [e]; grind

theorem cx_merged_optimum (z : Rat) (hz : 1 ≤ z) : cj7 * 1 ≤ cj7 * z := by
  unfold cj7; grind

/-! ## 8. Rays (exact pair) -/

theorem ray_j (lam a e cj ck dz : Rat) :
    dz + lam * 0 = dz ∧ a * dz + e * 0 = a * dz ∧ cj * dz + ck * 0 = cj * dz := by
  refine ⟨by grind, by grind, by grind⟩

theorem ray_k (lam a e cj ck dz : Rat) (hl : lam ≠ 0) (he : e = lam * a) (hc : ck = lam * cj) :
    0 + lam * (dz / lam) = dz ∧ a * 0 + e * (dz / lam) = a * dz ∧
      cj * 0 + ck * (dz / lam) = cj * dz := by
  have m := mul_div_self' dz lam hl
  subst he hc
  refine ⟨by grind, by grind, by grind⟩

theorem ray_sign_pos (lam dz : Rat) (hl : 0 < lam) :
    (0 < dz → 0 < dz / lam) ∧ (dz < 0 → dz / lam < 0) := by
  have m := mul_div_self' dz lam (by grind)
  exact ⟨fun h => lt_of_mul_lt_mul_pos hl (by grind),
    fun h => lt_of_mul_lt_mul_pos hl (by grind)⟩

theorem ray_sign_neg (lam dz : Rat) (hl : lam < 0) :
    (0 < dz → dz / lam < 0) ∧ (dz < 0 → 0 < dz / lam) := by
  have m := mul_div_self' dz lam (by grind)
  exact ⟨fun h => lt_of_mul_lt_mul_neg hl (by grind),
    fun h => lt_of_mul_lt_mul_neg hl (by grind)⟩

theorem ray_carried_pos (noUpperJ noUpperK : Prop) (lam dz : Rat) (hl : 0 < lam) (hdz : 0 < dz)
    (h : noUpperJ ∨ noUpperK) :
    ∃ dj dk, dj + lam * dk = dz ∧
      ((dk = 0 ∧ noUpperJ) ∨ (dj = 0 ∧ 0 < dk ∧ noUpperK)) := by
  cases h with
  | inl hj => exact ⟨dz, 0, by grind, Or.inl ⟨rfl, hj⟩⟩
  | inr hk =>
    exact ⟨0, dz / lam, (ray_k lam 0 0 0 0 dz (by grind) (by grind) (by grind)).1,
      Or.inr ⟨rfl, (ray_sign_pos lam dz hl).1 hdz, hk⟩⟩

theorem ray_carried_neg (noUpperJ noLowerK : Prop) (lam dz : Rat) (hl : lam < 0) (hdz : 0 < dz)
    (h : noUpperJ ∨ noLowerK) :
    ∃ dj dk, dj + lam * dk = dz ∧
      ((dk = 0 ∧ noUpperJ) ∨ (dj = 0 ∧ dk < 0 ∧ noLowerK)) := by
  cases h with
  | inl hj => exact ⟨dz, 0, by grind, Or.inl ⟨rfl, hj⟩⟩
  | inr hk =>
    exact ⟨0, dz / lam, (ray_k lam 0 0 0 0 dz (by grind) (by grind) (by grind)).1,
      Or.inr ⟨rfl, (ray_sign_neg lam dz hl).1 hdz, hk⟩⟩

/-! ## 9. A merged column that is free and nonbasic at 0 -/

/-- (i) the merged column has no bound: every z comes from a pair in the boxes. -/
theorem free_merged (M : Rat) : ∃ xj xk, 1 ≤ xj ∧ xk ≤ 5 ∧ xj + 1 * xk = M := by
  by_cases h : 1 ≤ M - 5
  · exact ⟨M - 5, 5, h, by grind, by grind⟩
  · exact ⟨1, M - 1, by grind, by grind, by grind⟩

theorem free_not_both_bounds (xj xk : Rat) (h : xj + xk = 0) :
    ¬(xj = 1 ∧ xk = 5) ∧ (xj = 1 → xk = -1) ∧ (xk = 5 → xj = -5 ∧ ¬ (1 ≤ xj)) := by
  refine ⟨by grind, by grind, by grind⟩

/-- (ii) λ = −1, `xj ≥ 0`, `xk ≥ 0`: the split of `z = 0` at `b = 0` is `(0, 0)`, both at a
    bound. Branch (i) needs no upper bound of j (`0 - (-1)·0 = 0 ≥ 0 = lj`); for the `split`
    function, which takes a finite `uj`, it holds for every `uj ≥ 0`. -/
theorem split_zero_neg (uj : Rat) (hu : 0 ≤ uj) :
    (0 : Rat) ≤ 0 - (-1) * 0 ∧ ((0 : Rat) - (-1) * 0, (0 : Rat)) = (0, 0) ∧
      split 0 uj (-1) 0 0 = (0, 0) := by
  refine ⟨by grind, by simp only [Prod.mk.injEq]; grind, ?_⟩
  unfold split
  rw [my_if_pos (by grind)]; simp only [Prod.mk.injEq]; grind

end DuplicateColumnsMerge

#print axioms DuplicateColumnsMerge.merged_lower_pos
#print axioms DuplicateColumnsMerge.merged_upper_pos
#print axioms DuplicateColumnsMerge.merged_lower_neg
#print axioms DuplicateColumnsMerge.merged_upper_neg
#print axioms DuplicateColumnsMerge.no_upper_k_pos
#print axioms DuplicateColumnsMerge.no_upper_k_neg
#print axioms DuplicateColumnsMerge.no_upper_j
#print axioms DuplicateColumnsMerge.no_lower_k_pos
#print axioms DuplicateColumnsMerge.no_lower_k_neg
#print axioms DuplicateColumnsMerge.no_lower_j
#print axioms DuplicateColumnsMerge.split_mid
#print axioms DuplicateColumnsMerge.split_pos_low
#print axioms DuplicateColumnsMerge.split_pos_up
#print axioms DuplicateColumnsMerge.split_neg_low
#print axioms DuplicateColumnsMerge.split_neg_up
#print axioms DuplicateColumnsMerge.split_end_needs_box_j
#print axioms DuplicateColumnsMerge.split_end_pos_lower
#print axioms DuplicateColumnsMerge.split_end_pos_upper
#print axioms DuplicateColumnsMerge.split_end_neg_lower
#print axioms DuplicateColumnsMerge.split_end_neg_upper
#print axioms DuplicateColumnsMerge.row_through_z
#print axioms DuplicateColumnsMerge.cost_through_z
#print axioms DuplicateColumnsMerge.row_deviation
#print axioms DuplicateColumnsMerge.exact_feasible_iff
#print axioms DuplicateColumnsMerge.exact_optimum
#print axioms DuplicateColumnsMerge.hA_pos
#print axioms DuplicateColumnsMerge.hB_pos
#print axioms DuplicateColumnsMerge.hA_neg
#print axioms DuplicateColumnsMerge.hB_neg
#print axioms DuplicateColumnsMerge.exact_feasible_iff_pos
#print axioms DuplicateColumnsMerge.exact_feasible_iff_neg
#print axioms DuplicateColumnsMerge.rc_identity
#print axioms DuplicateColumnsMerge.rc_exact_pos
#print axioms DuplicateColumnsMerge.rc_exact_neg
#print axioms DuplicateColumnsMerge.rc_exact_zero
#print axioms DuplicateColumnsMerge.rc_exact_of_defs
#print axioms DuplicateColumnsMerge.rc_off_pos_nonneg
#print axioms DuplicateColumnsMerge.rc_off_pos_nonpos
#print axioms DuplicateColumnsMerge.rc_off_neg_nonneg
#print axioms DuplicateColumnsMerge.rc_off_neg_nonpos
#print axioms DuplicateColumnsMerge.rc_off_zero
#print axioms DuplicateColumnsMerge.rc_off_other
#print axioms DuplicateColumnsMerge.cx_in_band
#print axioms DuplicateColumnsMerge.cx_box_lower
#print axioms DuplicateColumnsMerge.cx_box_attained
#print axioms DuplicateColumnsMerge.cx_split_costs_more
#print axioms DuplicateColumnsMerge.cx_unbounded
#print axioms DuplicateColumnsMerge.cx_merged_optimum
#print axioms DuplicateColumnsMerge.ray_j
#print axioms DuplicateColumnsMerge.ray_k
#print axioms DuplicateColumnsMerge.ray_sign_pos
#print axioms DuplicateColumnsMerge.ray_sign_neg
#print axioms DuplicateColumnsMerge.ray_carried_pos
#print axioms DuplicateColumnsMerge.ray_carried_neg
#print axioms DuplicateColumnsMerge.free_merged
#print axioms DuplicateColumnsMerge.free_not_both_bounds
#print axioms DuplicateColumnsMerge.split_zero_neg
