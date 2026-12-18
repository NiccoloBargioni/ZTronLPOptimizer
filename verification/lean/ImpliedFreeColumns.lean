/-
  ImpliedFreeColumns.lean — the algebra of presolve group PRE-12, "implied free columns",
  over the rationals. Core Lean 4 only (no Mathlib, no imports).

  Setting. Presolve rule P6 removes a column x_j that stands in one row, the equation
      Σ_k aRow k · x k + a · x_j = b          (other columns `k : Fin n`),
  when x_j is free. PRE-12 lets it also take a column with bounds [l, u] that the row
  implies. The residual `R = Σ_k aRow k · x k` of the other columns lies in [L, U] over
  their box; a general row `rl ≤ a · x_j + R ≤ ru` then gives
      a > 0:  (rl − U)/a ≤ x_j ≤ (ru − L)/a        a < 0:  (ru − L)/a ≤ x_j ≤ (rl − U)/a.
  The code reads the residual range rounded outward, `L' ≤ L` and `U' ≥ U`. The test
  `isImpliedFree` accepts when each finite bound lies at or beyond the implied bound within
  a tolerance τ ≥ 0 (upper: implied upper ≤ u + τ; lower: l − τ ≤ implied lower).
  For the equation (S4) `rl = ru = b`.

  Definitions (what each encodes).
  * `sumN n f`             the finite sum f 0 + … + f (n-1)  (0 for n = 0).
  * `minAct aRow lo hi`    the least residual over the box lo ≤ x ≤ hi:
                           Σ_k (aRow k · lo k if aRow k > 0, else aRow k · hi k).
  * `maxAct aRow lo hi`    the greatest residual over the box:
                           Σ_k (aRow k · hi k if aRow k > 0, else aRow k · lo k).
  * `expand aRow a b x`    the value postsolve gives x_j back (as in FreeColumnSingletons):
                           (b − Σ_k aRow k · x k) / a.
  * In S1, S2 the residual is an abstract rational `R` (the row's other part), `L' ≤ R`
    and `R ≤ U'` its outward-rounded range; in S4 it is Σ_k aRow k · x k.
  * In S5 `F` is the feasible set of the problem with the bounds of x_j, `F'` that of the
    problem without them, `f` the objective; in the third theorem `P` is "the rest of the
    constraints" and `Q` "x_j's bounds".

  Map "statement → theorem name".
  * S1 a row bounds a column               → `implied_upper_pos`, `implied_lower_pos`,
                                             `implied_lower_neg`, `implied_upper_neg`
  * S2 outward residuals never claim more  → `outward_upper_pos`, `outward_lower_pos`,
                                             `outward_lower_neg`, `outward_upper_neg`
  * S3 the residual range of a box         → `minAct_le_residual`, `residual_le_maxAct`
  * S4 the postsolved value is in bounds   → `expanded_le_upper_pos`, `lower_le_expanded_pos`,
                                             `expanded_le_upper_neg`, `lower_le_expanded_neg`,
                                             `expanded_within_bounds_of_box_pos`,
                                             `expanded_within_bounds_of_box_neg`
  * S5 dropping implied bounds             → `relaxed_optimum_is_optimal`,
                                             `relaxed_optimum_is_a_bound`,
                                             `implied_bounds_change_no_feasible_set`
  * S6 no multiplier for the bounds        → `zero_reduced_cost_is_complementary`,
                                             `own_reduced_cost_zero`
  Helpers: `sumN_le`, `mul_le_mul_of_nonneg`, `mul_le_mul_of_nonpos`, `scale_pos`,
  `scale_neg`, `mul_div_cancel_of_ne`, `expand_mul`.
-/

namespace ImpliedFreeColumns

/-! ## Sums and order (copied from SlackColumns.lean) -/

def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

theorem sumN_le : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) → sumN n f ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; exact Rat.le_refl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem scale_pos {a x y : Rat} (ha : 0 < a) : x ≤ y ↔ a * x ≤ a * y := by
  constructor
  · intro h; exact mul_le_mul_of_nonneg (Rat.le_of_lt ha) h
  · intro h
    by_cases hxy : x ≤ y
    · exact hxy
    · have := Rat.mul_pos ha (show 0 < x - y by grind)
      grind

theorem scale_neg {a x y : Rat} (ha : a < 0) : x ≤ y ↔ a * y ≤ a * x := by
  constructor
  · intro h; exact mul_le_mul_of_nonpos (Rat.le_of_lt ha) h
  · intro h
    by_cases hxy : x ≤ y
    · exact hxy
    · have := Rat.mul_pos (show 0 < -a by grind) (show 0 < x - y by grind)
      grind

theorem mul_div_cancel_of_ne {a y : Rat} (ha : a ≠ 0) : a * (y / a) = y := by
  grind

/-! ## S1. A row bounds a column -/

theorem implied_upper_pos {a x R ru L' : Rat} (ha : 0 < a) (hrow : a * x + R ≤ ru)
    (hL : L' ≤ R) : x ≤ (ru - L') / a := by
  have e := mul_div_cancel_of_ne (y := ru - L') (show a ≠ 0 by grind)
  exact (scale_pos ha).2 (by rw [e]; grind)

theorem implied_lower_pos {a x R rl U' : Rat} (ha : 0 < a) (hrow : rl ≤ a * x + R)
    (hU : R ≤ U') : (rl - U') / a ≤ x := by
  have e := mul_div_cancel_of_ne (y := rl - U') (show a ≠ 0 by grind)
  exact (scale_pos ha).2 (by rw [e]; grind)

theorem implied_lower_neg {a x R ru L' : Rat} (ha : a < 0) (hrow : a * x + R ≤ ru)
    (hL : L' ≤ R) : (ru - L') / a ≤ x := by
  have e := mul_div_cancel_of_ne (y := ru - L') (show a ≠ 0 by grind)
  exact (scale_neg ha).2 (by rw [e]; grind)

theorem implied_upper_neg {a x R rl U' : Rat} (ha : a < 0) (hrow : rl ≤ a * x + R)
    (hU : R ≤ U') : x ≤ (rl - U') / a := by
  have e := mul_div_cancel_of_ne (y := rl - U') (show a ≠ 0 by grind)
  exact (scale_neg ha).2 (by rw [e]; grind)

/-! ## S2. Outward residuals never claim more -/

theorem outward_upper_pos {a ru L L' : Rat} (ha : 0 < a) (hL : L' ≤ L) :
    (ru - L) / a ≤ (ru - L') / a := by
  have e1 := mul_div_cancel_of_ne (y := ru - L) (show a ≠ 0 by grind)
  have e2 := mul_div_cancel_of_ne (y := ru - L') (show a ≠ 0 by grind)
  exact (scale_pos ha).2 (by rw [e1, e2]; grind)

theorem outward_lower_pos {a rl U U' : Rat} (ha : 0 < a) (hU : U ≤ U') :
    (rl - U') / a ≤ (rl - U) / a := by
  have e1 := mul_div_cancel_of_ne (y := rl - U') (show a ≠ 0 by grind)
  have e2 := mul_div_cancel_of_ne (y := rl - U) (show a ≠ 0 by grind)
  exact (scale_pos ha).2 (by rw [e1, e2]; grind)

theorem outward_lower_neg {a ru L L' : Rat} (ha : a < 0) (hL : L' ≤ L) :
    (ru - L') / a ≤ (ru - L) / a := by
  have e1 := mul_div_cancel_of_ne (y := ru - L') (show a ≠ 0 by grind)
  have e2 := mul_div_cancel_of_ne (y := ru - L) (show a ≠ 0 by grind)
  exact (scale_neg ha).2 (by rw [e1, e2]; grind)

theorem outward_upper_neg {a rl U U' : Rat} (ha : a < 0) (hU : U ≤ U') :
    (rl - U) / a ≤ (rl - U') / a := by
  have e1 := mul_div_cancel_of_ne (y := rl - U) (show a ≠ 0 by grind)
  have e2 := mul_div_cancel_of_ne (y := rl - U') (show a ≠ 0 by grind)
  exact (scale_neg ha).2 (by rw [e1, e2]; grind)

/-! ## S3. The residual range of a box -/

def minAct {n : Nat} (aRow lo hi : Fin n → Rat) : Rat :=
  sumN n (fun k => if 0 < aRow k then aRow k * lo k else aRow k * hi k)

def maxAct {n : Nat} (aRow lo hi : Fin n → Rat) : Rat :=
  sumN n (fun k => if 0 < aRow k then aRow k * hi k else aRow k * lo k)

theorem minAct_le_residual {n : Nat} (aRow lo hi x : Fin n → Rat)
    (hlo : ∀ k, lo k ≤ x k) (hhi : ∀ k, x k ≤ hi k) :
    minAct aRow lo hi ≤ sumN n (fun k => aRow k * x k) := by
  unfold minAct
  apply sumN_le
  intro k
  by_cases hk : 0 < aRow k
  · simp only [hk, ite_true]; exact mul_le_mul_of_nonneg (Rat.le_of_lt hk) (hlo k)
  · simp only [hk, ite_false]; exact mul_le_mul_of_nonpos (by grind) (hhi k)

theorem residual_le_maxAct {n : Nat} (aRow lo hi x : Fin n → Rat)
    (hlo : ∀ k, lo k ≤ x k) (hhi : ∀ k, x k ≤ hi k) :
    sumN n (fun k => aRow k * x k) ≤ maxAct aRow lo hi := by
  unfold maxAct
  apply sumN_le
  intro k
  by_cases hk : 0 < aRow k
  · simp only [hk, ite_true]; exact mul_le_mul_of_nonneg (Rat.le_of_lt hk) (hhi k)
  · simp only [hk, ite_false]; exact mul_le_mul_of_nonpos (by grind) (hlo k)

/-! ## S4. The postsolved value lies within the bounds -/

def expand {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat) : Rat :=
  (b - sumN n (fun k => aRow k * x k)) / a

/-- The expanded value satisfies the equation: a · expand = b − Σ aRow · x. -/
theorem expand_mul {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat) (ha : a ≠ 0) :
    a * expand aRow a b x = b - sumN n (fun k => aRow k * x k) := by
  unfold expand
  exact mul_div_cancel_of_ne ha

theorem expanded_le_upper_pos {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat)
    (L' u τ : Rat) (ha : 0 < a) (hL : L' ≤ sumN n (fun k => aRow k * x k))
    (htest : (b - L') / a ≤ u + τ) : expand aRow a b x ≤ u + τ := by
  have h := implied_upper_pos (x := expand aRow a b x) (R := sumN n (fun k => aRow k * x k))
    (ru := b) ha (by rw [expand_mul aRow a b x (by grind)]; grind) hL
  grind

theorem lower_le_expanded_pos {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat)
    (U' l τ : Rat) (ha : 0 < a) (hU : sumN n (fun k => aRow k * x k) ≤ U')
    (htest : l - τ ≤ (b - U') / a) : l - τ ≤ expand aRow a b x := by
  have h := implied_lower_pos (x := expand aRow a b x) (R := sumN n (fun k => aRow k * x k))
    (rl := b) ha (by rw [expand_mul aRow a b x (by grind)]; grind) hU
  grind

theorem expanded_le_upper_neg {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat)
    (U' u τ : Rat) (ha : a < 0) (hU : sumN n (fun k => aRow k * x k) ≤ U')
    (htest : (b - U') / a ≤ u + τ) : expand aRow a b x ≤ u + τ := by
  have h := implied_upper_neg (x := expand aRow a b x) (R := sumN n (fun k => aRow k * x k))
    (rl := b) ha (by rw [expand_mul aRow a b x (by grind)]; grind) hU
  grind

theorem lower_le_expanded_neg {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat)
    (L' l τ : Rat) (ha : a < 0) (hL : L' ≤ sumN n (fun k => aRow k * x k))
    (htest : l - τ ≤ (b - L') / a) : l - τ ≤ expand aRow a b x := by
  have h := implied_lower_neg (x := expand aRow a b x) (R := sumN n (fun k => aRow k * x k))
    (ru := b) ha (by rw [expand_mul aRow a b x (by grind)]; grind) hL
  grind

/-- S4 with S3, `a > 0`: the other columns in their box, the residual range read outward
from the box activities, and the two tests of `isImpliedFree`. -/
theorem expanded_within_bounds_of_box_pos {n : Nat} (aRow lo hi x : Fin n → Rat)
    (a b L' U' l u τ : Rat) (ha : 0 < a) (_hτ : 0 ≤ τ)
    (hlo : ∀ k, lo k ≤ x k) (hhi : ∀ k, x k ≤ hi k)
    (hL : L' ≤ minAct aRow lo hi) (hU : maxAct aRow lo hi ≤ U')
    (htestU : (b - L') / a ≤ u + τ) (htestL : l - τ ≤ (b - U') / a) :
    l - τ ≤ expand aRow a b x ∧ expand aRow a b x ≤ u + τ := by
  have h1 := minAct_le_residual aRow lo hi x hlo hhi
  have h2 := residual_le_maxAct aRow lo hi x hlo hhi
  exact ⟨lower_le_expanded_pos aRow a b x U' l τ ha (by grind) htestL,
    expanded_le_upper_pos aRow a b x L' u τ ha (by grind) htestU⟩

/-- S4 with S3, `a < 0`. -/
theorem expanded_within_bounds_of_box_neg {n : Nat} (aRow lo hi x : Fin n → Rat)
    (a b L' U' l u τ : Rat) (ha : a < 0) (_hτ : 0 ≤ τ)
    (hlo : ∀ k, lo k ≤ x k) (hhi : ∀ k, x k ≤ hi k)
    (hL : L' ≤ minAct aRow lo hi) (hU : maxAct aRow lo hi ≤ U')
    (htestU : (b - U') / a ≤ u + τ) (htestL : l - τ ≤ (b - L') / a) :
    l - τ ≤ expand aRow a b x ∧ expand aRow a b x ≤ u + τ := by
  have h1 := minAct_le_residual aRow lo hi x hlo hhi
  have h2 := residual_le_maxAct aRow lo hi x hlo hhi
  exact ⟨lower_le_expanded_neg aRow a b x L' l τ ha (by grind) htestL,
    expanded_le_upper_neg aRow a b x U' u τ ha (by grind) htestU⟩

/-! ## S5. Dropping implied bounds changes nothing -/

theorem relaxed_optimum_is_optimal {α : Type} (f : α → Rat) (F F' : α → Prop)
    (hsub : ∀ z, F z → F' z) (x : α) (_hx : F x) (hopt : ∀ z, F' z → f x ≤ f z) :
    ∀ z, F z → f x ≤ f z :=
  fun z hz => hopt z (hsub z hz)

theorem relaxed_optimum_is_a_bound {α : Type} (f : α → Rat) (F F' : α → Prop)
    (hsub : ∀ z, F z → F' z) (x : α) (hopt : ∀ z, F' z → f x ≤ f z) :
    ∀ z, F z → f x ≤ f z :=
  fun z hz => hopt z (hsub z hz)

theorem implied_bounds_change_no_feasible_set {α : Type} (P Q : α → Prop)
    (h : ∀ z, P z → Q z) : ∀ z, (P z ∧ Q z) ↔ P z :=
  fun z => ⟨fun hpq => hpq.1, fun hp => ⟨hp, h z hp⟩⟩

/-! ## S6. No multiplier is needed for the bounds -/

theorem own_reduced_cost_zero (cj a : Rat) (ha : a ≠ 0) : cj - a * (cj / a) = 0 := by
  rw [mul_div_cancel_of_ne ha]; grind

theorem zero_reduced_cost_is_complementary (d x l u : Rat) (hd : d = 0) :
    d * (x - l) = 0 ∧ d * (u - x) = 0 := by
  rw [hd]; grind

end ImpliedFreeColumns

#print axioms ImpliedFreeColumns.implied_upper_pos
#print axioms ImpliedFreeColumns.implied_lower_pos
#print axioms ImpliedFreeColumns.implied_lower_neg
#print axioms ImpliedFreeColumns.implied_upper_neg
#print axioms ImpliedFreeColumns.outward_upper_pos
#print axioms ImpliedFreeColumns.outward_lower_pos
#print axioms ImpliedFreeColumns.outward_lower_neg
#print axioms ImpliedFreeColumns.outward_upper_neg
#print axioms ImpliedFreeColumns.minAct_le_residual
#print axioms ImpliedFreeColumns.residual_le_maxAct
#print axioms ImpliedFreeColumns.expanded_le_upper_pos
#print axioms ImpliedFreeColumns.lower_le_expanded_pos
#print axioms ImpliedFreeColumns.expanded_le_upper_neg
#print axioms ImpliedFreeColumns.lower_le_expanded_neg
#print axioms ImpliedFreeColumns.expanded_within_bounds_of_box_pos
#print axioms ImpliedFreeColumns.expanded_within_bounds_of_box_neg
#print axioms ImpliedFreeColumns.relaxed_optimum_is_optimal
#print axioms ImpliedFreeColumns.relaxed_optimum_is_a_bound
#print axioms ImpliedFreeColumns.implied_bounds_change_no_feasible_set
#print axioms ImpliedFreeColumns.zero_reduced_cost_is_complementary
#print axioms ImpliedFreeColumns.own_reduced_cost_zero
