/-
  DuplicateColumns.lean — fixing one of two duplicate columns (presolve rule P8, domination),
  over the rationals.  Core Lean 4 only (no Mathlib, nothing imported).
  Check with:  lean DuplicateColumns.lean

  `λ` is written `lam`.  |x| is core's `Rat.abs`.  Column j has entry `a`, column k entry `b`
  in a row, residual `r = b − lam·a`.  Cost `cost cj ck xj xk = cj·xj + ck·xk`.
  MoveJ(B): (xj, xk) ↦ (B, xk + (xj − B)/lam).  MoveK(B): (xj, xk) ↦ (xj + lam·(xk − B), B).
  A bound that may be absent is a closed predicate: `DownClosed Up` (an upper side or none),
  `UpClosed Lo` (a lower side or none).

  Map: statement → theorems.
  * 1  `z_moveJ`, `z_moveK`
  * 2  `row_moveJ`, `row_moveK`
  * 3  `cost_moveJ`, `cost_moveK`; consequences `cost_moveJ_le`, `cost_moveJ_lt_iff`,
       `cost_moveK_le_b`, `cost_moveK_lt_iff_b`, `cost_moveK_le_c`, `cost_moveK_lt_iff_c`
  * 4  `stay_aplus`, `stay_aminus`, `stay_b`, `stay_c`
  * 5  (a+) `fix_aplus_move`, `fix_aplus_exists`, `fix_aplus_optimum`;
       (a−) `fix_aminus_move`, `fix_aminus_exists`, `fix_aminus_optimum`;
       (b)  `fix_b_move`, `fix_b_exists`, `fix_b_optimum`;
       (c)  `fix_c_move`, `fix_c_exists`, `fix_c_optimum`
       (generic: `fixJ_exists`, `fixJ_optimum`, `fixK_exists`, `fixK_optimum`)
  * 6  `rc_aplus`, `rc_aminus`, `rc_b`, `rc_c`; exact multiples `rc_aplus_exact`,
       `rc_aminus_exact`, `rc_b_exact`, `rc_c_exact`
  * 7  (i) `classify_trichotomy`; (ii) `classify_pos`, `classify_neg`;
       (iii) `band`; (iv) `reverse_pos`, `reverse_neg`
  * 8  `exchange`, `exchange_moveJ`, `exchange_moveK_b`, `exchange_moveK_c`
  * 9  (i) `dev_moveK`, `dev_moveJ`; (ii) `act_moveK_lower`, `act_moveK_upper`,
       `act_moveJ_lower`, `act_moveJ_upper`; (iii) `rounded_moveK`, `rounded_moveJ`
  * 10 `near_i`, `near_ii`, `near_iii`, `near_iv_none`, `near_iv_miss`, `near_v`
  * 11 `forever_aplus`, `forever_aplus_below`, `forever_aplus_feasible`;
       one more case: `forever_b`, `forever_b_below`
-/

namespace DuplicateColumns

/-! ## Helpers (copied from model-DuplicateRowsMerge.lean / model-DominatedColumns.lean) -/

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

theorem abs_le_iff {u c : Rat} : Rat.abs u ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs
  split <;> grind

theorem le_abs_self (u : Rat) : u ≤ Rat.abs u := by
  unfold Rat.abs; split <;> grind

theorem neg_abs_le (u : Rat) : -Rat.abs u ≤ u := by
  unfold Rat.abs; split <;> grind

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

theorem div_nonneg' (a c : Rat) (ha : 0 ≤ a) (hc : 0 < c) : 0 ≤ a / c := by
  have : 0 ≤ a * c⁻¹ := Rat.mul_nonneg ha (Rat.le_of_lt (Rat.inv_pos.mpr hc))
  rw [Rat.div_def]; exact this

theorem div_nonpos_of_neg (a c : Rat) (ha : 0 ≤ a) (hc : c < 0) : a / c ≤ 0 := by
  have h := div_nonneg' a (-c) ha (by grind)
  have e : a / (-c) = -(a / c) := by grind
  grind

theorem abs_neg' (u : Rat) : Rat.abs (-u) = Rat.abs u := by
  unfold Rat.abs; split <;> split <;> grind

theorem abs_pos_of_ne {u : Rat} (h : u ≠ 0) : 0 < Rat.abs u := by
  unfold Rat.abs; split <;> grind

/-- `|u / l| = |u| / |l|` for `l ≠ 0`. -/
theorem abs_div' (u l : Rat) (hl : l ≠ 0) : Rat.abs (u / l) = Rat.abs u / Rat.abs l := by
  have hA := abs_pos_of_ne hl
  have e1 : Rat.abs (u / l) * Rat.abs l = Rat.abs u := by
    rw [← abs_mul]; congr 1; grind
  generalize Rat.abs l = A at e1 hA
  generalize Rat.abs (u / l) = Q at e1
  grind

def cost (cj ck xj xk : Rat) : Rat := cj * xj + ck * xk

/-! ## 1. z is kept -/

theorem z_moveJ (lam xj xk B : Rat) (hl : lam ≠ 0) :
    B + lam * (xk + (xj - B) / lam) = xj + lam * xk := by grind

theorem z_moveK (lam xj xk B : Rat) :
    (xj + lam * (xk - B)) + lam * B = xj + lam * xk := by grind

/-! ## 2. The rows -/

theorem row_moveJ (lam a b xj xk B : Rat) (hl : lam ≠ 0) :
    a * B + b * (xk + (xj - B) / lam) = a * xj + b * xk + (b - lam * a) * (xj - B) / lam := by
  grind

theorem row_moveK (lam a b xj xk B : Rat) :
    a * (xj + lam * (xk - B)) + b * B = a * xj + b * xk - (b - lam * a) * (xk - B) := by
  grind

/-! ## 3. The cost -/

theorem cost_moveJ (lam cj ck xj xk B : Rat) :
    cost cj ck B (xk + (xj - B) / lam) = cost cj ck xj xk - (xj - B) * (cj - ck / lam) := by
  unfold cost; grind

theorem cost_moveK (lam cj ck xj xk B : Rat) (hl : lam ≠ 0) :
    cost cj ck (xj + lam * (xk - B)) B = cost cj ck xj xk - lam * (xk - B) * (ck / lam - cj) := by
  unfold cost; grind

theorem cost_moveJ_le (lam cj ck xj xk B : Rat) (hc : ck / lam < cj) (hB : B ≤ xj) :
    cost cj ck B (xk + (xj - B) / lam) ≤ cost cj ck xj xk := by
  rw [cost_moveJ]
  have := Rat.mul_nonneg (show 0 ≤ xj - B by grind) (show 0 ≤ cj - ck / lam by grind)
  grind

theorem cost_moveJ_lt_iff (lam cj ck xj xk B : Rat) (hc : ck / lam < cj) (hB : B ≤ xj) :
    cost cj ck B (xk + (xj - B) / lam) < cost cj ck xj xk ↔ B < xj := by
  rw [cost_moveJ]
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have : xj - B = 0 := by grind
    rw [this] at h; grind
  · intro h
    have := Rat.mul_pos (show 0 < xj - B by grind) (show 0 < cj - ck / lam by grind)
    grind

theorem cost_moveK_le_b (lam cj ck xj xk B : Rat) (hl : 0 < lam) (hc : cj < ck / lam)
    (hB : B ≤ xk) : cost cj ck (xj + lam * (xk - B)) B ≤ cost cj ck xj xk := by
  rw [cost_moveK lam cj ck xj xk B (by grind)]
  have h1 := Rat.mul_nonneg (Rat.le_of_lt hl) (show 0 ≤ xk - B by grind)
  have := Rat.mul_nonneg h1 (show 0 ≤ ck / lam - cj by grind)
  grind

theorem cost_moveK_lt_iff_b (lam cj ck xj xk B : Rat) (hl : 0 < lam) (hc : cj < ck / lam)
    (hB : B ≤ xk) : cost cj ck (xj + lam * (xk - B)) B < cost cj ck xj xk ↔ B < xk := by
  rw [cost_moveK lam cj ck xj xk B (by grind)]
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have : xk - B = 0 := by grind
    rw [this] at h; grind
  · intro h
    have h1 := Rat.mul_pos hl (show 0 < xk - B by grind)
    have := Rat.mul_pos h1 (show 0 < ck / lam - cj by grind)
    grind

theorem cost_moveK_le_c (lam cj ck xj xk B : Rat) (hl : lam < 0) (hc : cj < ck / lam)
    (hB : xk ≤ B) : cost cj ck (xj + lam * (xk - B)) B ≤ cost cj ck xj xk := by
  rw [cost_moveK lam cj ck xj xk B (by grind)]
  have h1 := Rat.mul_nonneg (show 0 ≤ -lam by grind) (show 0 ≤ B - xk by grind)
  have := Rat.mul_nonneg h1 (show 0 ≤ ck / lam - cj by grind)
  grind

theorem cost_moveK_lt_iff_c (lam cj ck xj xk B : Rat) (hl : lam < 0) (hc : cj < ck / lam)
    (hB : xk ≤ B) : cost cj ck (xj + lam * (xk - B)) B < cost cj ck xj xk ↔ xk < B := by
  rw [cost_moveK lam cj ck xj xk B (by grind)]
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have : xk - B = 0 := by grind
    rw [this] at h; grind
  · intro h
    have h1 := Rat.mul_pos (show 0 < -lam by grind) (show 0 < B - xk by grind)
    have := Rat.mul_pos h1 (show 0 < ck / lam - cj by grind)
    grind

/-! ## 4. The staying column moves the way it is free -/

theorem stay_aplus (lam xj xk B : Rat) (hl : 0 < lam) (hB : B ≤ xj) :
    xk ≤ xk + (xj - B) / lam := by
  have := div_nonneg' (xj - B) lam (by grind) hl
  grind

theorem stay_aminus (lam xj xk B : Rat) (hl : lam < 0) (hB : B ≤ xj) :
    xk + (xj - B) / lam ≤ xk := by
  have := div_nonpos_of_neg (xj - B) lam (by grind) hl
  grind

theorem stay_b (lam xj xk B : Rat) (hl : 0 < lam) (hB : B ≤ xk) :
    xj ≤ xj + lam * (xk - B) := by
  have := Rat.mul_nonneg (Rat.le_of_lt hl) (show 0 ≤ xk - B by grind)
  grind

theorem stay_c (lam xj xk B : Rat) (hl : lam < 0) (hB : xk ≤ B) :
    xj ≤ xj + lam * (xk - B) := by
  have := Rat.mul_nonneg (show 0 ≤ -lam by grind) (show 0 ≤ B - xk by grind)
  grind

/-! ## 5. The fixing keeps the feasibility and an optimum (exact multiples) -/

def DownClosed (Up : Rat → Prop) : Prop := ∀ x y, y ≤ x → Up x → Up y
def UpClosed (Lo : Rat → Prop) : Prop := ∀ x y, x ≤ y → Lo x → Lo y

/-- Generic: a move onto `xj = B` that keeps feasibility and does not raise the cost. -/
theorem fixJ_exists (F : Rat → Rat → Prop) (B : Rat) (mv : Rat → Rat → Rat)
    (h : ∀ xj xk, F xj xk → F B (mv xj xk)) :
    (∃ xj xk, F xj xk) ↔ ∃ xk, F B xk := by
  constructor
  · rintro ⟨xj, xk, hf⟩; exact ⟨mv xj xk, h xj xk hf⟩
  · rintro ⟨xk, hf⟩; exact ⟨B, xk, hf⟩

theorem fixJ_optimum (F : Rat → Rat → Prop) (c : Rat → Rat → Rat) (B : Rat)
    (mv : Rat → Rat → Rat)
    (h : ∀ xj xk, F xj xk → F B (mv xj xk) ∧ c B (mv xj xk) ≤ c xj xk)
    (xs : Rat) (_hs : F B xs) (hmin : ∀ xk, F B xk → c B xs ≤ c B xk) :
    ∀ xj xk, F xj xk → c B xs ≤ c xj xk := by
  intro xj xk hf
  have ⟨h1, h2⟩ := h xj xk hf
  exact Rat.le_trans (hmin _ h1) h2

theorem fixK_exists (F : Rat → Rat → Prop) (B : Rat) (mv : Rat → Rat → Rat)
    (h : ∀ xj xk, F xj xk → F (mv xj xk) B) :
    (∃ xj xk, F xj xk) ↔ ∃ xj, F xj B := by
  constructor
  · rintro ⟨xj, xk, hf⟩; exact ⟨mv xj xk, h xj xk hf⟩
  · rintro ⟨xj, hf⟩; exact ⟨xj, B, hf⟩

theorem fixK_optimum (F : Rat → Rat → Prop) (c : Rat → Rat → Rat) (B : Rat)
    (mv : Rat → Rat → Rat)
    (h : ∀ xj xk, F xj xk → F (mv xj xk) B ∧ c (mv xj xk) B ≤ c xj xk)
    (xs : Rat) (_hs : F xs B) (hmin : ∀ xj, F xj B → c xs B ≤ c xj B) :
    ∀ xj xk, F xj xk → c xs B ≤ c xj xk := by
  intro xj xk hf
  have ⟨h1, h2⟩ := h xj xk hf
  exact Rat.le_trans (hmin _ h1) h2

/-! ### (a+) λ > 0, ck/λ < cj; j: lower B, upper side Up_j; k: lower side Lo_k, no upper -/

def FeasAplus (R Upj Lok : Rat → Prop) (lam B xj xk : Rat) : Prop :=
  R (xj + lam * xk) ∧ B ≤ xj ∧ Upj xj ∧ Lok xk

theorem fix_aplus_move (R Upj Lok : Rat → Prop) (lam cj ck B : Rat) (hl : 0 < lam)
    (hc : ck / lam < cj) (hUp : DownClosed Upj) (hLo : UpClosed Lok) (xj xk : Rat)
    (hf : FeasAplus R Upj Lok lam B xj xk) :
    FeasAplus R Upj Lok lam B B (xk + (xj - B) / lam) ∧
    cost cj ck B (xk + (xj - B) / lam) ≤ cost cj ck xj xk := by
  have ⟨hR, hB, hU, hL⟩ := hf
  refine ⟨⟨?_, Rat.le_refl, hUp xj B hB hU, hLo xk _ (stay_aplus lam xj xk B hl hB) hL⟩,
    cost_moveJ_le lam cj ck xj xk B hc hB⟩
  rw [z_moveJ lam xj xk B (by grind)]; exact hR

theorem fix_aplus_exists (R Upj Lok : Rat → Prop) (lam cj ck B : Rat) (hl : 0 < lam)
    (hc : ck / lam < cj) (hUp : DownClosed Upj) (hLo : UpClosed Lok) :
    (∃ xj xk, FeasAplus R Upj Lok lam B xj xk) ↔ ∃ xk, FeasAplus R Upj Lok lam B B xk :=
  fixJ_exists _ B (fun xj xk => xk + (xj - B) / lam)
    (fun xj xk hf => (fix_aplus_move R Upj Lok lam cj ck B hl hc hUp hLo xj xk hf).1)

theorem fix_aplus_optimum (R Upj Lok : Rat → Prop) (lam cj ck B : Rat) (hl : 0 < lam)
    (hc : ck / lam < cj) (hUp : DownClosed Upj) (hLo : UpClosed Lok) (xs : Rat)
    (hs : FeasAplus R Upj Lok lam B B xs)
    (hmin : ∀ xk, FeasAplus R Upj Lok lam B B xk → cost cj ck B xs ≤ cost cj ck B xk) :
    ∀ xj xk, FeasAplus R Upj Lok lam B xj xk → cost cj ck B xs ≤ cost cj ck xj xk :=
  fixJ_optimum _ (cost cj ck) B (fun xj xk => xk + (xj - B) / lam)
    (fun xj xk hf => fix_aplus_move R Upj Lok lam cj ck B hl hc hUp hLo xj xk hf) xs hs hmin

/-! ### (a−) λ < 0, ck/λ < cj; j: lower B, upper side Up_j; k: upper side Up_k, no lower -/

def FeasAminus (R Upj Upk : Rat → Prop) (lam B xj xk : Rat) : Prop :=
  R (xj + lam * xk) ∧ B ≤ xj ∧ Upj xj ∧ Upk xk

theorem fix_aminus_move (R Upj Upk : Rat → Prop) (lam cj ck B : Rat) (hl : lam < 0)
    (hc : ck / lam < cj) (hUp : DownClosed Upj) (hUk : DownClosed Upk) (xj xk : Rat)
    (hf : FeasAminus R Upj Upk lam B xj xk) :
    FeasAminus R Upj Upk lam B B (xk + (xj - B) / lam) ∧
    cost cj ck B (xk + (xj - B) / lam) ≤ cost cj ck xj xk := by
  have ⟨hR, hB, hU, hK⟩ := hf
  refine ⟨⟨?_, Rat.le_refl, hUp xj B hB hU, hUk xk _ (stay_aminus lam xj xk B hl hB) hK⟩,
    cost_moveJ_le lam cj ck xj xk B hc hB⟩
  rw [z_moveJ lam xj xk B (by grind)]; exact hR

theorem fix_aminus_exists (R Upj Upk : Rat → Prop) (lam cj ck B : Rat) (hl : lam < 0)
    (hc : ck / lam < cj) (hUp : DownClosed Upj) (hUk : DownClosed Upk) :
    (∃ xj xk, FeasAminus R Upj Upk lam B xj xk) ↔ ∃ xk, FeasAminus R Upj Upk lam B B xk :=
  fixJ_exists _ B (fun xj xk => xk + (xj - B) / lam)
    (fun xj xk hf => (fix_aminus_move R Upj Upk lam cj ck B hl hc hUp hUk xj xk hf).1)

theorem fix_aminus_optimum (R Upj Upk : Rat → Prop) (lam cj ck B : Rat) (hl : lam < 0)
    (hc : ck / lam < cj) (hUp : DownClosed Upj) (hUk : DownClosed Upk) (xs : Rat)
    (hs : FeasAminus R Upj Upk lam B B xs)
    (hmin : ∀ xk, FeasAminus R Upj Upk lam B B xk → cost cj ck B xs ≤ cost cj ck B xk) :
    ∀ xj xk, FeasAminus R Upj Upk lam B xj xk → cost cj ck B xs ≤ cost cj ck xj xk :=
  fixJ_optimum _ (cost cj ck) B (fun xj xk => xk + (xj - B) / lam)
    (fun xj xk hf => fix_aminus_move R Upj Upk lam cj ck B hl hc hUp hUk xj xk hf) xs hs hmin

/-! ### (b) λ > 0, cj < ck/λ; j: lower side Lo_j, no upper; k: lower B, upper side Up_k -/

def FeasB (R Loj Upk : Rat → Prop) (lam B xj xk : Rat) : Prop :=
  R (xj + lam * xk) ∧ Loj xj ∧ B ≤ xk ∧ Upk xk

theorem fix_b_move (R Loj Upk : Rat → Prop) (lam cj ck B : Rat) (hl : 0 < lam)
    (hc : cj < ck / lam) (hLj : UpClosed Loj) (hUk : DownClosed Upk) (xj xk : Rat)
    (hf : FeasB R Loj Upk lam B xj xk) :
    FeasB R Loj Upk lam B (xj + lam * (xk - B)) B ∧
    cost cj ck (xj + lam * (xk - B)) B ≤ cost cj ck xj xk := by
  have ⟨hR, hL, hB, hU⟩ := hf
  refine ⟨⟨?_, hLj xj _ (stay_b lam xj xk B hl hB) hL, Rat.le_refl, hUk xk B hB hU⟩,
    cost_moveK_le_b lam cj ck xj xk B hl hc hB⟩
  rw [z_moveK lam xj xk B]; exact hR

theorem fix_b_exists (R Loj Upk : Rat → Prop) (lam cj ck B : Rat) (hl : 0 < lam)
    (hc : cj < ck / lam) (hLj : UpClosed Loj) (hUk : DownClosed Upk) :
    (∃ xj xk, FeasB R Loj Upk lam B xj xk) ↔ ∃ xj, FeasB R Loj Upk lam B xj B :=
  fixK_exists _ B (fun xj xk => xj + lam * (xk - B))
    (fun xj xk hf => (fix_b_move R Loj Upk lam cj ck B hl hc hLj hUk xj xk hf).1)

theorem fix_b_optimum (R Loj Upk : Rat → Prop) (lam cj ck B : Rat) (hl : 0 < lam)
    (hc : cj < ck / lam) (hLj : UpClosed Loj) (hUk : DownClosed Upk) (xs : Rat)
    (hs : FeasB R Loj Upk lam B xs B)
    (hmin : ∀ xj, FeasB R Loj Upk lam B xj B → cost cj ck xs B ≤ cost cj ck xj B) :
    ∀ xj xk, FeasB R Loj Upk lam B xj xk → cost cj ck xs B ≤ cost cj ck xj xk :=
  fixK_optimum _ (cost cj ck) B (fun xj xk => xj + lam * (xk - B))
    (fun xj xk hf => fix_b_move R Loj Upk lam cj ck B hl hc hLj hUk xj xk hf) xs hs hmin

/-! ### (c) λ < 0, cj < ck/λ; j: lower side Lo_j, no upper; k: upper B, lower side Lo_k -/

def FeasC (R Loj Lok : Rat → Prop) (lam B xj xk : Rat) : Prop :=
  R (xj + lam * xk) ∧ Loj xj ∧ xk ≤ B ∧ Lok xk

theorem fix_c_move (R Loj Lok : Rat → Prop) (lam cj ck B : Rat) (hl : lam < 0)
    (hc : cj < ck / lam) (hLj : UpClosed Loj) (hLk : UpClosed Lok) (xj xk : Rat)
    (hf : FeasC R Loj Lok lam B xj xk) :
    FeasC R Loj Lok lam B (xj + lam * (xk - B)) B ∧
    cost cj ck (xj + lam * (xk - B)) B ≤ cost cj ck xj xk := by
  have ⟨hR, hL, hB, hK⟩ := hf
  refine ⟨⟨?_, hLj xj _ (stay_c lam xj xk B hl hB) hL, Rat.le_refl, hLk xk B hB hK⟩,
    cost_moveK_le_c lam cj ck xj xk B hl hc hB⟩
  rw [z_moveK lam xj xk B]; exact hR

theorem fix_c_exists (R Loj Lok : Rat → Prop) (lam cj ck B : Rat) (hl : lam < 0)
    (hc : cj < ck / lam) (hLj : UpClosed Loj) (hLk : UpClosed Lok) :
    (∃ xj xk, FeasC R Loj Lok lam B xj xk) ↔ ∃ xj, FeasC R Loj Lok lam B xj B :=
  fixK_exists _ B (fun xj xk => xj + lam * (xk - B))
    (fun xj xk hf => (fix_c_move R Loj Lok lam cj ck B hl hc hLj hLk xj xk hf).1)

theorem fix_c_optimum (R Loj Lok : Rat → Prop) (lam cj ck B : Rat) (hl : lam < 0)
    (hc : cj < ck / lam) (hLj : UpClosed Loj) (hLk : UpClosed Lok) (xs : Rat)
    (hs : FeasC R Loj Lok lam B xs B)
    (hmin : ∀ xj, FeasC R Loj Lok lam B xj B → cost cj ck xs B ≤ cost cj ck xj B) :
    ∀ xj xk, FeasC R Loj Lok lam B xj xk → cost cj ck xs B ≤ cost cj ck xj xk :=
  fixK_optimum _ (cost cj ck) B (fun xj xk => xj + lam * (xk - B))
    (fun xj xk hf => fix_c_move R Loj Lok lam cj ck B hl hc hLj hLk xj xk hf) xs hs hmin

/-! ## 6. The sign of the reduced cost of the fixed column -/

theorem rc_aplus (lam cj ck s e : Rat) (hl : 0 < lam) (hdk : 0 ≤ ck - lam * s - e) :
    (cj - ck / lam) + e / lam ≤ cj - s := by
  have h : s ≤ (ck - e) / lam := by
    apply le_of_mul_le_mul_pos hl
    have : lam * ((ck - e) / lam) = ck - e := by grind
    grind
  have : (ck - e) / lam = ck / lam - e / lam := by grind
  grind

theorem rc_aminus (lam cj ck s e : Rat) (hl : lam < 0) (hdk : ck - lam * s - e ≤ 0) :
    (cj - ck / lam) + e / lam ≤ cj - s := by
  have h : s ≤ (ck - e) / lam := by
    apply le_of_mul_le_mul_neg hl
    have : lam * ((ck - e) / lam) = ck - e := by grind
    grind
  have : (ck - e) / lam = ck / lam - e / lam := by grind
  grind

theorem rc_b (lam cj ck s e : Rat) (hl : 0 < lam) (hdj : 0 ≤ cj - s) :
    (ck - lam * cj) - e ≤ ck - lam * s - e := by
  have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show s ≤ cj by grind)
  grind

theorem rc_c (lam cj ck s e : Rat) (hl : lam < 0) (hdj : 0 ≤ cj - s) :
    ck - lam * s - e ≤ (ck - lam * cj) - e := by
  have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show s ≤ cj by grind)
  grind

theorem rc_aplus_exact (lam cj ck s : Rat) (hl : 0 < lam) (hc : ck / lam < cj)
    (hdk : 0 ≤ ck - lam * s - 0) : 0 < cj - s := by
  have := rc_aplus lam cj ck s 0 hl hdk
  have : (0 : Rat) / lam = 0 := by grind
  grind

theorem rc_aminus_exact (lam cj ck s : Rat) (hl : lam < 0) (hc : ck / lam < cj)
    (hdk : ck - lam * s - 0 ≤ 0) : 0 < cj - s := by
  have := rc_aminus lam cj ck s 0 hl hdk
  have : (0 : Rat) / lam = 0 := by grind
  grind

theorem rc_b_exact (lam cj ck s : Rat) (hl : 0 < lam) (hc : cj < ck / lam)
    (hdj : 0 ≤ cj - s) : 0 < ck - lam * s - 0 := by
  have := rc_b lam cj ck s 0 hl hdj
  have h1 := Rat.mul_pos hl (show 0 < ck / lam - cj by grind)
  have : lam * (ck / lam - cj) = ck - lam * cj := by grind
  grind

theorem rc_c_exact (lam cj ck s : Rat) (hl : lam < 0) (hc : cj < ck / lam)
    (hdj : 0 ≤ cj - s) : ck - lam * s - 0 < 0 := by
  have := rc_c lam cj ck s 0 hl hdj
  have h1 := Rat.mul_pos (show 0 < -lam by grind) (show 0 < ck / lam - cj by grind)
  have : (-lam) * (ck / lam - cj) = lam * cj - ck := by grind
  grind

/-! ## 7. The classification -/

theorem classify_trichotomy (lam cj ck : Rat) (hl : lam ≠ 0) :
    (ck = lam * cj ∧ ¬ ck / lam < cj ∧ ¬ cj < ck / lam) ∨
    (¬ ck = lam * cj ∧ ck / lam < cj ∧ ¬ cj < ck / lam) ∨
    (¬ ck = lam * cj ∧ ¬ ck / lam < cj ∧ cj < ck / lam) := by
  have e : ck = lam * cj ↔ ck / lam = cj := by
    constructor
    · intro h; rw [h]; grind
    · intro h; rw [← h]; grind
  have tri : ck / lam < cj ∨ ck / lam = cj ∨ cj < ck / lam := by
    by_cases h1 : ck / lam < cj
    · exact Or.inl h1
    · by_cases h2 : ck / lam = cj
      · exact Or.inr (Or.inl h2)
      · exact Or.inr (Or.inr (by grind))
  rcases tri with h | h | h
  · right; left; refine ⟨fun h' => ?_, h, ?_⟩
    · have := e.1 h'; grind
    · grind
  · left; exact ⟨e.2 h, by grind, by grind⟩
  · right; right; refine ⟨fun h' => ?_, ?_, h⟩
    · have := e.1 h'; grind
    · grind

theorem classify_pos (lam cj ck : Rat) (hl : 0 < lam) : ck / lam < cj ↔ ck < lam * cj := by
  have e : lam * (ck / lam) = ck := by grind
  constructor
  · intro h; have := Rat.mul_pos hl (show 0 < cj - ck / lam by grind); grind
  · intro h
    apply Classical.byContradiction; intro hn
    have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show cj ≤ ck / lam by grind)
    grind

theorem classify_neg (lam cj ck : Rat) (hl : lam < 0) : ck / lam < cj ↔ lam * cj < ck := by
  have e : lam * (ck / lam) = ck := by grind
  constructor
  · intro h; have := Rat.mul_pos (show 0 < -lam by grind) (show 0 < cj - ck / lam by grind)
    grind
  · intro h
    apply Classical.byContradiction; intro hn
    have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show cj ≤ ck / lam by grind)
    grind

theorem band (ck p p' eps : Rat) (_he : 0 ≤ eps) (h1 : Rat.abs (p' - p) ≤ eps * Rat.abs p')
    (h2 : eps * Rat.abs p' < Rat.abs (ck - p')) : ck ≠ p ∧ (ck < p ↔ ck < p') := by
  have a1 := abs_le_iff.1 (Rat.le_refl (a := Rat.abs (p' - p)))
  have b1 := le_abs_self (ck - p')
  have b2 := neg_abs_le (ck - p')
  generalize Rat.abs (p' - p) = D at a1 h1
  generalize eps * Rat.abs p' = E at h1 h2
  refine ⟨?_, ?_⟩
  · intro h; subst h
    unfold Rat.abs at h2; split at h2 <;> grind
  · unfold Rat.abs at h2; split at h2 <;> grind

theorem reverse_pos (lam cj ck : Rat) (hl : 0 < lam) :
    cj / (1 / lam) < ck ↔ cj < ck / lam := by
  have e : cj / (1 / lam) = lam * cj := by grind
  rw [e]
  have := classify_neg lam cj ck
  constructor
  · intro h
    apply Classical.byContradiction; intro hn
    have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show ck / lam ≤ cj by grind)
    have : lam * (ck / lam) = ck := by grind
    grind
  · intro h
    have := Rat.mul_pos hl (show 0 < ck / lam - cj by grind)
    have : lam * (ck / lam - cj) = ck - lam * cj := by grind
    grind

theorem reverse_neg (lam cj ck : Rat) (hl : lam < 0) :
    cj / (1 / lam) < ck ↔ ck / lam < cj := by
  have e : cj / (1 / lam) = lam * cj := by grind
  rw [e]
  exact (classify_neg lam cj ck hl).symm

/-! ## 8. The general exchange -/

theorem exchange (lam cj ck xj xk dj dk t : Rat) (hd : dj + lam * dk = 0)
    (hc : cj * dj + ck * dk < 0) (ht : 0 ≤ t) :
    (xj + t * dj) + lam * (xk + t * dk) = xj + lam * xk ∧
    cost cj ck (xj + t * dj) (xk + t * dk) = cost cj ck xj xk - t * (-(cj * dj + ck * dk)) ∧
    cost cj ck (xj + t * dj) (xk + t * dk) ≤ cost cj ck xj xk := by
  have e : (xj + t * dj) + lam * (xk + t * dk) = xj + lam * xk + t * (dj + lam * dk) := by grind
  have := Rat.mul_nonneg ht (show 0 ≤ -(cj * dj + ck * dk) by grind)
  refine ⟨by rw [e, hd]; grind, by unfold cost; grind, ?_⟩
  unfold cost; grind

theorem exchange_moveJ (lam cj ck xj xk B : Rat) (hl : lam ≠ 0) :
    (-1 : Rat) + lam * (1 / lam) = 0 ∧
    cj * (-1) + ck * (1 / lam) = -(cj - ck / lam) ∧
    (cj * (-1) + ck * (1 / lam) < 0 ↔ ck / lam < cj) ∧
    xj + (xj - B) * (-1) = B ∧ xk + (xj - B) * (1 / lam) = xk + (xj - B) / lam := by
  refine ⟨by grind, by grind, ⟨fun h => by grind, fun h => by grind⟩, by grind, by grind⟩

theorem exchange_moveK_b (lam cj ck xj xk B : Rat) (hl : 0 < lam) :
    lam + lam * (-1) = 0 ∧ (cj * lam + ck * (-1) < 0 ↔ cj < ck / lam) ∧
    xj + (xk - B) * lam = xj + lam * (xk - B) ∧ xk + (xk - B) * (-1) = B := by
  have := classify_pos lam cj ck hl
  have r := reverse_pos lam cj ck hl
  have e : cj / (1 / lam) = lam * cj := by grind
  rw [e] at r
  refine ⟨by grind, ⟨fun h => r.1 (by grind), fun h => by have := r.2 h; grind⟩, by grind,
    by grind⟩

theorem exchange_moveK_c (lam cj ck xj xk B : Rat) (hl : lam < 0) :
    -lam + lam * 1 = 0 ∧ (cj * (-lam) + ck * 1 < 0 ↔ cj < ck / lam) ∧
    xj + (B - xk) * (-lam) = xj + lam * (xk - B) ∧ xk + (B - xk) * 1 = B := by
  have e : lam * (ck / lam) = ck := by grind
  refine ⟨by grind, ⟨fun h => ?_, fun h => ?_⟩, by grind, by grind⟩
  · apply Classical.byContradiction; intro hn
    have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show ck / lam ≤ cj by grind)
    grind
  · have := Rat.mul_pos (show 0 < -lam by grind) (show 0 < ck / lam - cj by grind)
    grind

/-! ## 9. A pair that is not exact: what a row moves by -/

theorem dist_le (x B lo hi : Rat) (h1 : lo ≤ x) (h2 : x ≤ hi) (h3 : lo ≤ B) (h4 : B ≤ hi) :
    Rat.abs (x - B) ≤ hi - lo := abs_le_iff.2 ⟨by grind, by grind⟩

theorem dev_moveK (r xk B lo hi : Rat) (h1 : lo ≤ xk) (h2 : xk ≤ hi) (h3 : lo ≤ B)
    (h4 : B ≤ hi) : Rat.abs (r * (xk - B)) ≤ Rat.abs r * (hi - lo) := by
  rw [abs_mul]
  exact mul_le_mul_of_nonneg Rat.abs_nonneg (dist_le xk B lo hi h1 h2 h3 h4)

theorem dev_moveJ (lam r xj B lo hi : Rat) (hl : lam ≠ 0) (h1 : lo ≤ xj) (h2 : xj ≤ hi)
    (h3 : lo ≤ B) (h4 : B ≤ hi) :
    Rat.abs (r * (xj - B) / lam) ≤ Rat.abs r * (hi - lo) / Rat.abs lam := by
  rw [abs_div' _ _ hl]
  have h := dev_moveK r xj B lo hi h1 h2 h3 h4
  have hA := abs_pos_of_ne hl
  generalize Rat.abs lam = A at hA
  generalize Rat.abs (r * (xj - B)) = U at h
  apply le_of_mul_le_mul_pos hA
  have e1 : A * (U / A) = U := by grind
  have e2 : A * (Rat.abs r * (hi - lo) / A) = Rat.abs r * (hi - lo) := by grind
  rw [e1, e2]; exact h

theorem act_moveK_lower (lam a b w xj xk B lo hi tau L : Rat) (h1 : lo ≤ xk) (h2 : xk ≤ hi)
    (h3 : lo ≤ B) (h4 : B ≤ hi) (ht : Rat.abs (b - lam * a) * (hi - lo) ≤ tau)
    (hL : L ≤ a * xj + b * xk + w) : L - tau ≤ a * (xj + lam * (xk - B)) + b * B + w := by
  have d := dev_moveK (b - lam * a) xk B lo hi h1 h2 h3 h4
  have := le_abs_self ((b - lam * a) * (xk - B))
  have := row_moveK lam a b xj xk B
  grind

theorem act_moveK_upper (lam a b w xj xk B lo hi tau U : Rat) (h1 : lo ≤ xk) (h2 : xk ≤ hi)
    (h3 : lo ≤ B) (h4 : B ≤ hi) (ht : Rat.abs (b - lam * a) * (hi - lo) ≤ tau)
    (hU : a * xj + b * xk + w ≤ U) : a * (xj + lam * (xk - B)) + b * B + w ≤ U + tau := by
  have d := dev_moveK (b - lam * a) xk B lo hi h1 h2 h3 h4
  have := neg_abs_le ((b - lam * a) * (xk - B))
  have := row_moveK lam a b xj xk B
  grind

theorem act_moveJ_lower (lam a b w xj xk B lo hi tau L : Rat) (hl : lam ≠ 0) (h1 : lo ≤ xj)
    (h2 : xj ≤ hi) (h3 : lo ≤ B) (h4 : B ≤ hi)
    (ht : Rat.abs (b - lam * a) * (hi - lo) / Rat.abs lam ≤ tau)
    (hL : L ≤ a * xj + b * xk + w) : L - tau ≤ a * B + b * (xk + (xj - B) / lam) + w := by
  have d := dev_moveJ lam (b - lam * a) xj B lo hi hl h1 h2 h3 h4
  have := neg_abs_le ((b - lam * a) * (xj - B) / lam)
  have := row_moveJ lam a b xj xk B hl
  grind

theorem act_moveJ_upper (lam a b w xj xk B lo hi tau U : Rat) (hl : lam ≠ 0) (h1 : lo ≤ xj)
    (h2 : xj ≤ hi) (h3 : lo ≤ B) (h4 : B ≤ hi)
    (ht : Rat.abs (b - lam * a) * (hi - lo) / Rat.abs lam ≤ tau)
    (hU : a * xj + b * xk + w ≤ U) : a * B + b * (xk + (xj - B) / lam) + w ≤ U + tau := by
  have d := dev_moveJ lam (b - lam * a) xj B lo hi hl h1 h2 h3 h4
  have := le_abs_self ((b - lam * a) * (xj - B) / lam)
  have := row_moveJ lam a b xj xk B hl
  grind

theorem rounded_moveK (lam a b w xj xk B c : Rat) (_hc : 0 ≤ c)
    (hr : Rat.abs (b - lam * a) ≤ c * Rat.abs b) :
    Rat.abs ((a * (xj + lam * (xk - B)) + b * B + w) - (a * xj + b * xk + w)) ≤
      c * Rat.abs b * Rat.abs (xk - B) := by
  have e : (a * (xj + lam * (xk - B)) + b * B + w) - (a * xj + b * xk + w) =
      -((b - lam * a) * (xk - B)) := by grind
  rw [e, abs_neg', abs_mul]
  have m := mul_le_mul_of_nonneg (Rat.abs_nonneg (x := xk - B)) hr
  grind

theorem rounded_moveJ (lam a b w xj xk B c : Rat) (hl : lam ≠ 0) (_hc : 0 ≤ c)
    (hr : Rat.abs (b - lam * a) ≤ c * Rat.abs b) :
    Rat.abs ((a * B + b * (xk + (xj - B) / lam) + w) - (a * xj + b * xk + w)) ≤
      c * Rat.abs b * Rat.abs (xj - B) / Rat.abs lam := by
  have e : (a * B + b * (xk + (xj - B) / lam) + w) - (a * xj + b * xk + w) =
      (b - lam * a) * (xj - B) / lam := by grind
  rw [e, abs_div' _ _ hl, abs_mul]
  have hA := abs_pos_of_ne hl
  have m := mul_le_mul_of_nonneg (Rat.abs_nonneg (x := xj - B)) hr
  generalize Rat.abs lam = A at hA
  generalize Rat.abs (b - lam * a) = R at m
  generalize Rat.abs (xj - B) = X at m
  apply le_of_mul_le_mul_pos hA
  have e1 : A * (R * X / A) = R * X := by grind
  have e2 : A * (c * Rat.abs b * X / A) = c * Rat.abs b * X := by grind
  rw [e1, e2]; grind

/-! ## 10. A near multiple without the range test: the rule loses a feasible problem -/

theorem near_i : Rat.abs ((1 + 9 / 10 ^ 11) - 1 : Rat) ≤ (1 / 10 ^ 10) * 1 := by
  rw [Rat.abs_of_nonneg (by grind)]; grind

/-- λ = 1 > 0, cj = 0 < ck/λ = 1/1: case (b); j's upper bound absent, k's lower bound 0. -/
theorem near_ii : (0 : Rat) < 1 ∧ (0 : Rat) < 1 / 1 ∧
    (none : Option Rat) = none ∧ (some (0 : Rat)) ≠ none := by
  refine ⟨by grind, by grind, rfl, by simp⟩

theorem near_iii :
    let xk : Rat := (5 / 10 ^ 5) / (9 / 10 ^ 11)
    let xj : Rat := 1 - xk
    xj + xk = 1 ∧ 1 + 5 / 10 ^ 5 ≤ xj + (1 + 9 / 10 ^ 11) * xk ∧ 0 ≤ xk ∧ xk ≤ 10 ^ 6 := by
  intro xk xj
  refine ⟨by grind, by grind, by grind, by grind⟩

theorem near_iv_none :
    ¬ ∃ xj : Rat, xj + 0 = 1 ∧ 1 + 5 / 10 ^ 5 ≤ xj + (1 + 9 / 10 ^ 11) * 0 := by
  rintro ⟨xj, h1, h2⟩; grind

theorem near_iv_miss (xj : Rat) (h : xj + 0 = 1) :
    (1 + 5 / 10 ^ 5) - (xj + (1 + 9 / 10 ^ 11) * 0) = 5 / 10 ^ 5 := by grind

theorem near_v :
    Rat.abs ((1 + 9 / 10 ^ 11) - 1 * 1 : Rat) * (10 ^ 6 - 0) = 9 / 10 ^ 5 ∧
    (1 : Rat) / 10 ^ 7 < 9 / 10 ^ 5 ∧
    Rat.abs ((1 + 9 / 10 ^ 11) - 1 * 1 : Rat) * (100 - 0) = 9 / 10 ^ 9 ∧
    (9 : Rat) / 10 ^ 9 ≤ 1 / 10 ^ 7 := by
  have h : Rat.abs ((1 + 9 / 10 ^ 11) - 1 * 1 : Rat) = 9 / 10 ^ 11 := by
    rw [Rat.abs_of_nonneg (by grind)]; grind
  rw [h]; refine ⟨by grind, by grind, by grind, by grind⟩

/-! ## 11. Why "if finite": the pair improves forever -/

theorem forever_aplus (lam cj ck xj xk t : Rat) (hl : 0 < lam) (_hc : ck / lam < cj)
    (ht : 0 ≤ t) :
    (xj - t) + lam * (xk + t / lam) = xj + lam * xk ∧ xk ≤ xk + t / lam ∧
    cost cj ck (xj - t) (xk + t / lam) = cost cj ck xj xk - t * (cj - ck / lam) := by
  have := div_nonneg' t lam ht hl
  refine ⟨by grind, by grind, by unfold cost; grind⟩

theorem forever_aplus_below (lam cj ck xj xk M : Rat) (hl : 0 < lam) (hc : ck / lam < cj) :
    ∃ t, 0 ≤ t ∧ cost cj ck (xj - t) (xk + t / lam) < M := by
  have hg : 0 < cj - ck / lam := by grind
  let D := cost cj ck xj xk - M
  refine ⟨Rat.abs D / (cj - ck / lam) + 1, ?_, ?_⟩
  · have := div_nonneg' (Rat.abs D) _ Rat.abs_nonneg hg; grind
  · have h1 := (forever_aplus lam cj ck xj xk (Rat.abs D / (cj - ck / lam) + 1) hl hc
      (by have := div_nonneg' (Rat.abs D) _ Rat.abs_nonneg hg; grind)).2.2
    rw [h1]
    have hD := le_abs_self D
    generalize cj - ck / lam = g at hg h1 ⊢
    have e : (Rat.abs D / g + 1) * g = Rat.abs D + g := by grind
    grind

/-- The feasible form: j with no lower bound and an upper side, k with a lower side, any R. -/
theorem forever_aplus_feasible (R Upj Lok : Rat → Prop) (lam cj ck xj xk : Rat)
    (hl : 0 < lam) (hc : ck / lam < cj) (hUp : DownClosed Upj) (hLo : UpClosed Lok)
    (hf : R (xj + lam * xk) ∧ Upj xj ∧ Lok xk) (M : Rat) :
    ∃ yj yk, (R (yj + lam * yk) ∧ Upj yj ∧ Lok yk) ∧ cost cj ck yj yk < M := by
  have ⟨t, ht, hM⟩ := forever_aplus_below lam cj ck xj xk M hl hc
  have ⟨h1, h2, _⟩ := forever_aplus lam cj ck xj xk t hl hc ht
  refine ⟨xj - t, xk + t / lam, ⟨?_, hUp xj _ (by grind) hf.2.1, hLo xk _ h2 hf.2.2⟩, hM⟩
  rw [h1]; exact hf.1

/-- One more case, (b) with no lower bound on k: λ > 0, cj < ck/λ; along (λt, −t). -/
theorem forever_b (lam cj ck xj xk t : Rat) (hl : 0 < lam) (_hc : cj < ck / lam)
    (ht : 0 ≤ t) :
    (xj + lam * t) + lam * (xk - t) = xj + lam * xk ∧ xj ≤ xj + lam * t ∧
    cost cj ck (xj + lam * t) (xk - t) = cost cj ck xj xk - t * (ck - lam * cj) := by
  have := Rat.mul_nonneg (Rat.le_of_lt hl) ht
  refine ⟨by grind, by grind, by unfold cost; grind⟩

theorem forever_b_below (lam cj ck xj xk M : Rat) (hl : 0 < lam) (hc : cj < ck / lam) :
    ∃ t, 0 ≤ t ∧ cost cj ck (xj + lam * t) (xk - t) < M := by
  have hg : 0 < ck - lam * cj := by
    have := Rat.mul_pos hl (show 0 < ck / lam - cj by grind)
    have e : lam * (ck / lam - cj) = ck - lam * cj := by grind
    grind
  let D := cost cj ck xj xk - M
  have hn := div_nonneg' (Rat.abs D) _ Rat.abs_nonneg hg
  refine ⟨Rat.abs D / (ck - lam * cj) + 1, by grind, ?_⟩
  rw [(forever_b lam cj ck xj xk _ hl hc (by grind)).2.2]
  have hD := le_abs_self D
  generalize ck - lam * cj = g at hg hn ⊢
  have e : (Rat.abs D / g + 1) * g = Rat.abs D + g := by grind
  grind

end DuplicateColumns

open DuplicateColumns in
section
#print axioms z_moveJ
#print axioms z_moveK
#print axioms row_moveJ
#print axioms row_moveK
#print axioms cost_moveJ
#print axioms cost_moveK
#print axioms cost_moveJ_le
#print axioms cost_moveJ_lt_iff
#print axioms cost_moveK_le_b
#print axioms cost_moveK_lt_iff_b
#print axioms cost_moveK_le_c
#print axioms cost_moveK_lt_iff_c
#print axioms stay_aplus
#print axioms stay_aminus
#print axioms stay_b
#print axioms stay_c
#print axioms fix_aplus_move
#print axioms fix_aplus_exists
#print axioms fix_aplus_optimum
#print axioms fix_aminus_move
#print axioms fix_aminus_exists
#print axioms fix_aminus_optimum
#print axioms fix_b_move
#print axioms fix_b_exists
#print axioms fix_b_optimum
#print axioms fix_c_move
#print axioms fix_c_exists
#print axioms fix_c_optimum
#print axioms rc_aplus
#print axioms rc_aminus
#print axioms rc_b
#print axioms rc_c
#print axioms rc_aplus_exact
#print axioms rc_aminus_exact
#print axioms rc_b_exact
#print axioms rc_c_exact
#print axioms classify_trichotomy
#print axioms classify_pos
#print axioms classify_neg
#print axioms band
#print axioms reverse_pos
#print axioms reverse_neg
#print axioms exchange
#print axioms exchange_moveJ
#print axioms exchange_moveK_b
#print axioms exchange_moveK_c
#print axioms dev_moveK
#print axioms dev_moveJ
#print axioms act_moveK_lower
#print axioms act_moveK_upper
#print axioms act_moveJ_lower
#print axioms act_moveJ_upper
#print axioms rounded_moveK
#print axioms rounded_moveJ
#print axioms near_i
#print axioms near_ii
#print axioms near_iii
#print axioms near_iv_none
#print axioms near_iv_miss
#print axioms near_v
#print axioms forever_aplus
#print axioms forever_aplus_below
#print axioms forever_aplus_feasible
#print axioms forever_b
#print axioms forever_b_below
end
