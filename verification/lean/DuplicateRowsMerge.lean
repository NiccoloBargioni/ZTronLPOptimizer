/-
  DuplicateRowsMerge.lean — merging a removed row b ≈ λ·a into the kept row a (presolve,
  duplicate rows), over the rationals. Core Lean 4 only (no Mathlib, no imports).

  `λ` is written `lam` (a keyword of Lean). |x| is core's `Rat.abs`. Rows `a b : Fin n → Rat`,
  `dot a x = Σ_j a j * x j`, the residual of entry j is `r_j = lam * a j - b j`.
  "lo is the larger of p and q" is `p ≤ lo`, `q ≤ lo`, `lo = p ∨ lo = q`; "hi is the smaller"
  likewise.

  Map "statement → theorem name".
  * 1 one side at a time         → `side_pos_lower`, `side_pos_upper`, `side_neg_lower`,
                                    `side_neg_upper`
  * 2 merged range = intersection → `merge_pos`, `merge_neg`, `merge_three`
  * 3 deviation over a box       → `box_deviation`
  * 4 merged point vs removed row → `removed_lower_pos`, `removed_upper_pos`,
                                    `removed_lower_neg`, `removed_upper_neg`
  * 5 infeasibility              → `infeasible_pos_upper`, `infeasible_pos_lower`,
                                    `infeasible_neg_upper`, `infeasible_neg_lower`;
                                    the gap alone: `gap_alone_not_enough` (the brief's numbers),
                                    `gap_alone_not_enough_exists` (the ∃ form)
  * 6 rounded multiple           → `rounded_multiple` (constant 4, as written),
                                    `rounded_multiple_25_7` (constant 25/7, also holds),
                                    `rounded_multiple_25_7_tight` (no constant below 25/7 holds
                                    on all of 0 ≤ u ≤ 1/8), `rounded_multiple_sharp`
                                    ((1 − u)·|r_j| ≤ (3u + u²)·|b_j| for 0 ≤ u < 1),
                                    `rounded_multiple_needs_a1` (a_1 ≠ 0 cannot be dropped)
  * 7 small residuals, no box    → `residual_deviation`
  * 8 duals                      → `dual_reduced_cost`, `dual_objective`, `dual_sign_pos_pos`,
                                    `dual_sign_pos_neg`, `dual_sign_neg_pos`, `dual_sign_neg_neg`,
                                    `complementarity`
  Helpers (copied from model-DuplicateRows.lean or new): `sumN`, `dot`, `sumN_le`,
  `sumN_mul_left`, `sumN_sub`, `mul_le_mul_of_nonneg`, `mul_le_mul_of_nonpos`,
  `le_of_mul_le_mul_pos`, `le_of_mul_le_mul_neg`, `abs_le_iff`, `le_abs_self`, `neg_abs_le`,
  `abs_add_le`, `abs_mul`, `abs_sumN_le`.
-/

namespace DuplicateRowsMerge

/-! ## Sums, dot products, absolute values, order -/

def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

def dot {n : Nat} (a x : Fin n → Rat) : Rat := sumN n (fun j => a j * x j)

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

theorem sumN_mul_left : ∀ (n : Nat) (c : Rat) (f : Fin n → Rat),
    sumN n (fun j => c * f j) = c * sumN n f := by
  intro n
  induction n with
  | zero => intro c f; simp only [sumN]; grind
  | succ n ih =>
    intro c f
    simp only [sumN]
    rw [ih c (fun i => f i.castSucc)]
    grind

theorem sumN_sub : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  intro n
  induction n with
  | zero => intro f g; simp only [sumN]; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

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

theorem abs_add_le (u v : Rat) : Rat.abs (u + v) ≤ Rat.abs u + Rat.abs v := by
  have h1 := le_abs_self u
  have h2 := le_abs_self v
  have h3 := neg_abs_le u
  have h4 := neg_abs_le v
  exact abs_le_iff.2 ⟨by grind, by grind⟩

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

theorem abs_sumN_le : ∀ (n : Nat) (f : Fin n → Rat),
    Rat.abs (sumN n f) ≤ sumN n (fun j => Rat.abs (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp only [sumN]; rw [Rat.abs_zero]; exact Rat.le_refl
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := abs_add_le (sumN n (fun i => f i.castSucc)) (f (Fin.last n))
    grind

/-- `λ·(a·x) − b·x = Σ_j r_j·x_j`. -/
theorem dev_eq_sum {n : Nat} (a b x : Fin n → Rat) (lam : Rat) :
    lam * dot a x - dot b x = sumN n (fun j => (lam * a j - b j) * x j) := by
  unfold dot
  rw [← sumN_mul_left, ← sumN_sub]
  have e : (fun j => lam * (a j * x j) - b j * x j) = (fun j => (lam * a j - b j) * x j) := by
    funext j; grind
  rw [e]

/-! ## 1. One side at a time -/

theorem side_pos_lower (lam t B : Rat) (hl : 0 < lam) : B ≤ lam * t ↔ B / lam ≤ t := by
  have e : lam * (B / lam) = B := by grind
  constructor
  · intro h; apply le_of_mul_le_mul_pos hl; rw [e]; exact h
  · intro h; have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) h; rw [e] at this; exact this

theorem side_pos_upper (lam t B : Rat) (hl : 0 < lam) : lam * t ≤ B ↔ t ≤ B / lam := by
  have e : lam * (B / lam) = B := by grind
  constructor
  · intro h; apply le_of_mul_le_mul_pos hl; rw [e]; exact h
  · intro h; have := mul_le_mul_of_nonneg (Rat.le_of_lt hl) h; rw [e] at this; exact this

theorem side_neg_lower (lam t B : Rat) (hl : lam < 0) : B ≤ lam * t ↔ t ≤ B / lam := by
  have e : lam * (B / lam) = B := by grind
  constructor
  · intro h; apply le_of_mul_le_mul_neg hl; rw [e]; exact h
  · intro h; have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) h; rw [e] at this; exact this

theorem side_neg_upper (lam t B : Rat) (hl : lam < 0) : lam * t ≤ B ↔ B / lam ≤ t := by
  have e : lam * (B / lam) = B := by grind
  constructor
  · intro h; apply le_of_mul_le_mul_neg hl; rw [e]; exact h
  · intro h; have := mul_le_mul_of_nonpos (Rat.le_of_lt hl) h; rw [e] at this; exact this

/-! ## 2. The merged range is the intersection -/

theorem merge_pos (lam li ui L U lo hi t : Rat) (hl : 0 < lam)
    (hlo1 : li ≤ lo) (hlo2 : L / lam ≤ lo) (hlo3 : lo = li ∨ lo = L / lam)
    (hhi1 : hi ≤ ui) (hhi2 : hi ≤ U / lam) (hhi3 : hi = ui ∨ hi = U / lam) :
    (li ≤ t ∧ t ≤ ui ∧ L ≤ lam * t ∧ lam * t ≤ U) ↔ (lo ≤ t ∧ t ≤ hi) := by
  rw [side_pos_lower lam t L hl, side_pos_upper lam t U hl]
  grind

theorem merge_neg (lam li ui L U lo hi t : Rat) (hl : lam < 0)
    (hlo1 : li ≤ lo) (hlo2 : U / lam ≤ lo) (hlo3 : lo = li ∨ lo = U / lam)
    (hhi1 : hi ≤ ui) (hhi2 : hi ≤ L / lam) (hhi3 : hi = ui ∨ hi = L / lam) :
    (li ≤ t ∧ t ≤ ui ∧ L ≤ lam * t ∧ lam * t ≤ U) ↔ (lo ≤ t ∧ t ≤ hi) := by
  rw [side_neg_lower lam t L hl, side_neg_upper lam t U hl]
  grind

/-- Three rows: the kept row [li, ui], a first removed row (lam1 > 0, L1, U1) merged into it
giving [lo1, hi1], then a second removed row (lam2 < 0, L2, U2) merged into [lo1, hi1]
giving [lo2, hi2]. -/
theorem merge_three (li ui lam1 L1 U1 lam2 L2 U2 lo1 hi1 lo2 hi2 t : Rat)
    (hl1 : 0 < lam1) (hl2 : lam2 < 0)
    (a1 : li ≤ lo1) (a2 : L1 / lam1 ≤ lo1) (a3 : lo1 = li ∨ lo1 = L1 / lam1)
    (b1 : hi1 ≤ ui) (b2 : hi1 ≤ U1 / lam1) (b3 : hi1 = ui ∨ hi1 = U1 / lam1)
    (c1 : lo1 ≤ lo2) (c2 : U2 / lam2 ≤ lo2) (c3 : lo2 = lo1 ∨ lo2 = U2 / lam2)
    (d1 : hi2 ≤ hi1) (d2 : hi2 ≤ L2 / lam2) (d3 : hi2 = hi1 ∨ hi2 = L2 / lam2) :
    (lo2 ≤ t ∧ t ≤ hi2) ↔
      (li ≤ t ∧ t ≤ ui ∧ L1 ≤ lam1 * t ∧ lam1 * t ≤ U1 ∧ L2 ≤ lam2 * t ∧ lam2 * t ≤ U2) := by
  have A := merge_pos lam1 li ui L1 U1 lo1 hi1 t hl1 a1 a2 a3 b1 b2 b3
  have B := merge_neg lam2 lo1 hi1 L2 U2 lo2 hi2 t hl2 c1 c2 c3 d1 d2 d3
  rw [← B]
  constructor
  · intro ⟨h1, h2, h3, h4⟩
    have ⟨k1, k2, k3, k4⟩ := A.2 ⟨h1, h2⟩
    exact ⟨k1, k2, k3, k4, h3, h4⟩
  · intro ⟨k1, k2, k3, k4, h3, h4⟩
    have ⟨h1, h2⟩ := A.1 ⟨k1, k2, k3, k4⟩
    exact ⟨h1, h2, h3, h4⟩

/-! ## 3. The deviation of a pair that is not exact, over a box -/

theorem box_deviation {n : Nat} (a b x M : Fin n → Rat) (lam : Rat)
    (_hM : ∀ j, 0 ≤ M j)
    (h : ∀ j, lam * a j - b j = 0 ∨ Rat.abs (x j) ≤ M j) :
    Rat.abs (lam * dot a x - dot b x) ≤ sumN n (fun j => Rat.abs (lam * a j - b j) * M j) := by
  rw [dev_eq_sum]
  apply Rat.le_trans (abs_sumN_le n _)
  apply sumN_le
  intro j
  rw [abs_mul]
  cases h j with
  | inl h0 => rw [h0, Rat.abs_zero]; grind
  | inr h1 => exact mul_le_mul_of_nonneg Rat.abs_nonneg h1

/-! ## 4. What a point of the merged row means for the removed row -/

theorem removed_lower_pos (t s lam E tau L : Rat) (_hE : 0 ≤ E) (_htau : 0 ≤ tau)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : 0 < lam) (h : L / lam - tau ≤ t) :
    L - lam * tau - E ≤ s := by
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) h
  have e : lam * (L / lam - tau) = L - lam * tau := by grind
  have d := abs_le_iff.1 hd
  grind

theorem removed_upper_pos (t s lam E tau U : Rat) (_hE : 0 ≤ E) (_htau : 0 ≤ tau)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : 0 < lam) (h : t ≤ U / lam + tau) :
    s ≤ U + lam * tau + E := by
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) h
  have e : lam * (U / lam + tau) = U + lam * tau := by grind
  have d := abs_le_iff.1 hd
  grind

theorem removed_lower_neg (t s lam E tau L : Rat) (_hE : 0 ≤ E) (_htau : 0 ≤ tau)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : lam < 0) (h : t ≤ L / lam + tau) :
    L - (-lam) * tau - E ≤ s := by
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) h
  have e : lam * (L / lam + tau) = L + lam * tau := by grind
  have d := abs_le_iff.1 hd
  grind

theorem removed_upper_neg (t s lam E tau U : Rat) (_hE : 0 ≤ E) (_htau : 0 ≤ tau)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : lam < 0) (h : U / lam - tau ≤ t) :
    s ≤ U + (-lam) * tau + E := by
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) h
  have e : lam * (U / lam - tau) = U - lam * tau := by grind
  have d := abs_le_iff.1 hd
  grind

/-! ## 5. Infeasibility -/

theorem infeasible_pos_upper (t s lam E ui L : Rat) (_hE : 0 ≤ E)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : 0 < lam)
    (ht : t ≤ ui) (hs : L ≤ s) (hgap : L / lam - ui > E / lam) : False := by
  have m1 := mul_le_mul_of_nonneg (Rat.le_of_lt hl) ht
  have m2 := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (Rat.le_of_lt hgap)
  have e1 : lam * (E / lam) = E := by grind
  have e2 : lam * (L / lam - ui) = L - lam * ui := by grind
  have strict : lam * (L / lam - ui) ≠ lam * (E / lam) := by
    intro heq
    have : L / lam - ui = E / lam := by
      have := Rat.mul_eq_zero.1 (show lam * (L / lam - ui - E / lam) = 0 by grind)
      grind
    grind
  have d := abs_le_iff.1 hd
  grind

theorem infeasible_pos_lower (t s lam E li U : Rat) (_hE : 0 ≤ E)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : 0 < lam)
    (ht : li ≤ t) (hs : s ≤ U) (hgap : li - U / lam > E / lam) : False := by
  have m1 := mul_le_mul_of_nonneg (Rat.le_of_lt hl) ht
  have m2 := Rat.mul_pos hl (show 0 < li - U / lam - E / lam by grind)
  have e : lam * (li - U / lam - E / lam) = lam * li - U - E := by grind
  have d := abs_le_iff.1 hd
  grind

theorem infeasible_neg_upper (t s lam E ui U : Rat) (_hE : 0 ≤ E)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : lam < 0)
    (ht : t ≤ ui) (hs : s ≤ U) (hgap : U / lam - ui > E / (-lam)) : False := by
  have m1 := mul_le_mul_of_nonpos (Rat.le_of_lt hl) ht
  have m2 := Rat.mul_pos (show 0 < -lam by grind) (show 0 < U / lam - ui - E / (-lam) by grind)
  have e : (-lam) * (U / lam - ui - E / (-lam)) = -U + lam * ui - E := by grind
  have d := abs_le_iff.1 hd
  grind

theorem infeasible_neg_lower (t s lam E li L : Rat) (_hE : 0 ≤ E)
    (hd : Rat.abs (lam * t - s) ≤ E) (hl : lam < 0)
    (ht : li ≤ t) (hs : L ≤ s) (hgap : li - L / lam > E / (-lam)) : False := by
  have m1 := mul_le_mul_of_nonpos (Rat.le_of_lt hl) ht
  have m2 := Rat.mul_pos (show 0 < -lam by grind) (show 0 < li - L / lam - E / (-lam) by grind)
  have e : (-lam) * (li - L / lam - E / (-lam)) = -lam * li + L - E := by grind
  have d := abs_le_iff.1 hd
  grind

/-- The gap alone is not enough: τ = 1, E = 2, t = 0, ui = 0, s = 2, L = 2, λ = 1. In the
order of the brief: 0 < τ, λ = 1, |λ·t − s| ≤ E, t ≤ ui, L ≤ s, L/λ − ui > τ. -/
theorem gap_alone_not_enough :
    (0 : Rat) < 1 ∧ (1 : Rat) = 1 ∧ Rat.abs ((1 : Rat) * 0 - 2) ≤ 2 ∧ (0 : Rat) ≤ 0 ∧
      (2 : Rat) ≤ 2 ∧ (2 : Rat) / 1 - 0 > 1 := by
  have a : Rat.abs ((1 : Rat) * 0 - 2) = 2 := by
    rw [Rat.abs_of_nonpos (by grind)]; grind
  rw [a]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

theorem gap_alone_not_enough_exists :
    ∃ t s lam E tau ui L : Rat, 0 < tau ∧ lam = 1 ∧ Rat.abs (lam * t - s) ≤ E ∧
      t ≤ ui ∧ L ≤ s ∧ L / lam - ui > tau := by
  obtain ⟨h1, h2, h3, h4, h5, h6⟩ := gap_alone_not_enough
  exact ⟨0, 2, 1, 2, 1, 0, 2, h1, h2, h3, h4, h5, h6⟩

/-! ## 6. A rounded multiple has small residuals -/

/-- The common core: with p = λ0·a_j and q = δ1 + δ' + δ1·δ' − δj, the residual is p·q,
|q| ≤ 3u + u², b_j = p·(1 + δj) and |1 + δj| = 1 + δj ≥ 1 − u. -/
theorem rounded_core (u lam0 a1 aj d1 dj dp b1 bj lam : Rat)
    (hu0 : 0 ≤ u) (hu1 : u < 1) (ha1 : a1 ≠ 0)
    (hd1 : Rat.abs d1 ≤ u) (hdj : Rat.abs dj ≤ u) (hdp : Rat.abs dp ≤ u)
    (hb1 : b1 = lam0 * a1 * (1 + d1)) (hbj : bj = lam0 * aj * (1 + dj))
    (hlam : lam = (b1 / a1) * (1 + dp)) :
    Rat.abs (lam * aj - bj) = Rat.abs (lam0 * aj) * Rat.abs (d1 + dp + d1 * dp - dj) ∧
    Rat.abs (d1 + dp + d1 * dp - dj) ≤ 3 * u + u * u ∧
    Rat.abs bj = Rat.abs (lam0 * aj) * (1 + dj) ∧
    1 - u ≤ 1 + dj := by
  have el : lam = lam0 * (1 + d1) * (1 + dp) := by
    rw [hlam, hb1]
    have : lam0 * a1 * (1 + d1) / a1 = lam0 * (1 + d1) := by grind
    rw [this]
  have er : lam * aj - bj = (lam0 * aj) * (d1 + dp + d1 * dp - dj) := by
    rw [el, hbj]; grind
  have b1' := abs_le_iff.1 hd1
  have bj' := abs_le_iff.1 hdj
  have bp' := abs_le_iff.1 hdp
  have pp : Rat.abs (d1 * dp) ≤ u * u := by
    rw [abs_mul]
    have k1 := mul_le_mul_of_nonneg (Rat.abs_nonneg (x := d1)) hdp
    have k2 := mul_le_mul_of_nonneg hu0 hd1
    grind
  have pp' := abs_le_iff.1 pp
  have hq : Rat.abs (d1 + dp + d1 * dp - dj) ≤ 3 * u + u * u :=
    abs_le_iff.2 ⟨by grind, by grind⟩
  have hpos : 0 ≤ 1 + dj := by grind
  refine ⟨by rw [er, abs_mul], hq, ?_, by grind⟩
  rw [hbj, abs_mul, Rat.abs_of_nonneg hpos]

/-- Statement 6 as written: constant 4. (λ0 ≠ 0 is not used.) -/
theorem rounded_multiple (u lam0 a1 aj d1 dj dp b1 bj lam : Rat)
    (hu0 : 0 ≤ u) (hu1 : u ≤ 1 / 8) (ha1 : a1 ≠ 0) (_hl0 : lam0 ≠ 0)
    (hd1 : Rat.abs d1 ≤ u) (hdj : Rat.abs dj ≤ u) (hdp : Rat.abs dp ≤ u)
    (hb1 : b1 = lam0 * a1 * (1 + d1)) (hbj : bj = lam0 * aj * (1 + dj))
    (hlam : lam = (b1 / a1) * (1 + dp)) :
    Rat.abs (lam * aj - bj) ≤ 4 * u * Rat.abs bj := by
  obtain ⟨er, hq, eb, hdj1⟩ :=
    rounded_core u lam0 a1 aj d1 dj dp b1 bj lam hu0 (by grind) ha1 hd1 hdj hdp hb1 hbj hlam
  rw [er, eb]
  have hp := Rat.abs_nonneg (x := lam0 * aj)
  have k1 : u * u ≤ u * (1 / 8) := mul_le_mul_of_nonneg hu0 hu1
  have k2 : u * (1 - u) ≤ u * (1 + dj) := mul_le_mul_of_nonneg hu0 hdj1
  have k3 : 3 * u + u * u ≤ 4 * u * (1 + dj) := by grind
  have k4 := mul_le_mul_of_nonneg hp (Rat.le_trans hq k3)
  grind

/-- The constant 25/7 (< 4) also holds on 0 ≤ u ≤ 1/8. -/
theorem rounded_multiple_25_7 (u lam0 a1 aj d1 dj dp b1 bj lam : Rat)
    (hu0 : 0 ≤ u) (hu1 : u ≤ 1 / 8) (ha1 : a1 ≠ 0) (_hl0 : lam0 ≠ 0)
    (hd1 : Rat.abs d1 ≤ u) (hdj : Rat.abs dj ≤ u) (hdp : Rat.abs dp ≤ u)
    (hb1 : b1 = lam0 * a1 * (1 + d1)) (hbj : bj = lam0 * aj * (1 + dj))
    (hlam : lam = (b1 / a1) * (1 + dp)) :
    Rat.abs (lam * aj - bj) ≤ 25 / 7 * u * Rat.abs bj := by
  obtain ⟨er, hq, eb, hdj1⟩ :=
    rounded_core u lam0 a1 aj d1 dj dp b1 bj lam hu0 (by grind) ha1 hd1 hdj hdp hb1 hbj hlam
  rw [er, eb]
  have hp := Rat.abs_nonneg (x := lam0 * aj)
  have k1 : u * u ≤ u * (1 / 8) := mul_le_mul_of_nonneg hu0 hu1
  have k2 : u * (1 - u) ≤ u * (1 + dj) := mul_le_mul_of_nonneg hu0 hdj1
  have k3 : 3 * u + u * u ≤ 25 / 7 * u * (1 + dj) := by grind
  have k4 := mul_le_mul_of_nonneg hp (Rat.le_trans hq k3)
  grind

/-- 25/7 is the smallest constant on all of 0 ≤ u ≤ 1/8: at u = 1/8, λ0 = a_1 = a_j = 1,
δ1 = δ' = 1/8, δj = −1/8 every hypothesis of 6 holds and |r_j| = 25/7·u·|b_j|, so for every
c < 25/7 the bound c·u·|b_j| fails. -/
theorem rounded_multiple_25_7_tight :
    let u : Rat := 1 / 8
    let lam0 : Rat := 1
    let a1 : Rat := 1
    let aj : Rat := 1
    let d1 : Rat := 1 / 8
    let dj : Rat := -(1 / 8)
    let dp : Rat := 1 / 8
    let b1 := lam0 * a1 * (1 + d1)
    let bj := lam0 * aj * (1 + dj)
    let lam := (b1 / a1) * (1 + dp)
    (0 ≤ u ∧ u ≤ 1 / 8 ∧ a1 ≠ 0 ∧ lam0 ≠ 0 ∧
      Rat.abs d1 ≤ u ∧ Rat.abs dj ≤ u ∧ Rat.abs dp ≤ u) ∧
    Rat.abs (lam * aj - bj) = 25 / 7 * u * Rat.abs bj ∧
    ∀ c : Rat, c < 25 / 7 → ¬ (Rat.abs (lam * aj - bj) ≤ c * u * Rat.abs bj) := by
  intro u lam0 a1 aj d1 dj dp b1 bj lam
  have e1 : lam * aj - bj = 25 / 64 := by
    show (lam0 * a1 * (1 + d1) / a1) * (1 + dp) * aj - lam0 * aj * (1 + dj) = 25 / 64
    grind
  have e2 : bj = 7 / 8 := by
    show lam0 * aj * (1 + dj) = 7 / 8
    grind
  have a1' : Rat.abs d1 = 1 / 8 := Rat.abs_of_nonneg (by grind)
  have a2' : Rat.abs dj = 1 / 8 := by rw [Rat.abs_of_nonpos (by grind)]; grind
  have a3' : Rat.abs dp = 1 / 8 := Rat.abs_of_nonneg (by grind)
  rw [e1, e2, Rat.abs_of_nonneg (show (0 : Rat) ≤ 25 / 64 by grind),
    Rat.abs_of_nonneg (show (0 : Rat) ≤ 7 / 8 by grind), a1', a2']
  try rw [a3']
  refine ⟨⟨by grind, by grind, by grind, by grind, by grind, by grind, by grind⟩, by grind, ?_⟩
  intro c hc h
  have : c * u * (7 / 8) = c * (7 / 64) := by grind
  grind

/-- The sharp form for 0 ≤ u < 1: (1 − u)·|r_j| ≤ (3u + u²)·|b_j|, i.e.
|r_j| ≤ u·(3 + u)/(1 − u)·|b_j| (about 3u for small u). -/
theorem rounded_multiple_sharp (u lam0 a1 aj d1 dj dp b1 bj lam : Rat)
    (hu0 : 0 ≤ u) (hu1 : u < 1) (ha1 : a1 ≠ 0)
    (hd1 : Rat.abs d1 ≤ u) (hdj : Rat.abs dj ≤ u) (hdp : Rat.abs dp ≤ u)
    (hb1 : b1 = lam0 * a1 * (1 + d1)) (hbj : bj = lam0 * aj * (1 + dj))
    (hlam : lam = (b1 / a1) * (1 + dp)) :
    (1 - u) * Rat.abs (lam * aj - bj) ≤ (3 * u + u * u) * Rat.abs bj := by
  obtain ⟨er, hq, eb, hdj1⟩ :=
    rounded_core u lam0 a1 aj d1 dj dp b1 bj lam hu0 hu1 ha1 hd1 hdj hdp hb1 hbj hlam
  rw [er, eb]
  have hp := Rat.abs_nonneg (x := lam0 * aj)
  have hq0 := Rat.abs_nonneg (x := d1 + dp + d1 * dp - dj)
  have k1 := mul_le_mul_of_nonneg (show 0 ≤ 1 - u by grind) hq
  have k2 := mul_le_mul_of_nonneg (show 0 ≤ 3 * u + u * u by
    have := Rat.mul_nonneg hu0 hu0; grind) hdj1
  have k2' : (1 - u) * (3 * u + u * u) ≤ (3 * u + u * u) * (1 + dj) := by grind
  have k3 := mul_le_mul_of_nonneg hp (Rat.le_trans k1 k2')
  grind

/-- a_1 ≠ 0 cannot be dropped (Lean's x/0 = 0): u = 0, a_1 = 0, λ0 = a_j = 1, all δ = 0. -/
theorem rounded_multiple_needs_a1 :
    let u : Rat := 0
    let lam0 : Rat := 1
    let a1 : Rat := 0
    let aj : Rat := 1
    let b1 := lam0 * a1 * (1 + 0)
    let bj := lam0 * aj * (1 + 0)
    let lam := (b1 / a1) * (1 + 0)
    ¬ (Rat.abs (lam * aj - bj) ≤ 4 * u * Rat.abs bj) := by
  intro u lam0 a1 aj b1 bj lam
  have e1 : lam * aj - bj = -1 := by
    show (lam0 * a1 * (1 + 0) / a1) * (1 + 0) * aj - lam0 * aj * (1 + 0) = -1
    have : (1 : Rat) * 0 * (1 + 0) / 0 = 0 := by grind
    grind
  rw [e1, Rat.abs_of_nonpos (show (-1 : Rat) ≤ 0 by grind)]
  show ¬ (-(-1 : Rat) ≤ 4 * 0 * Rat.abs bj)
  grind

/-! ## 7. What small residuals mean without a box -/

theorem residual_deviation {n : Nat} (a b : Fin n → Rat) (lam c : Rat) (_hc : 0 ≤ c)
    (h : ∀ j, Rat.abs (lam * a j - b j) ≤ c * Rat.abs (b j)) :
    ∀ x : Fin n → Rat,
      Rat.abs (lam * dot a x - dot b x) ≤ c * sumN n (fun j => Rat.abs (b j) * Rat.abs (x j)) := by
  intro x
  rw [dev_eq_sum, ← sumN_mul_left]
  apply Rat.le_trans (abs_sumN_le n _)
  apply sumN_le
  intro j
  rw [abs_mul]
  have hx := Rat.abs_nonneg (x := x j)
  have := mul_le_mul_of_nonneg hx (h j)
  grind

/-! ## 8. The duals -/

theorem dual_reduced_cost (lam y aj bj : Rat) (hl : lam ≠ 0) :
    y * aj - (y / lam) * bj = (y / lam) * (lam * aj - bj) := by
  grind

theorem dual_objective (lam y B : Rat) (_hl : lam ≠ 0) : y * (B / lam) = (y / lam) * B := by
  grind

theorem dual_sign_pos_pos (lam y : Rat) (hl : 0 < lam) (hy : 0 < y) : 0 < y / lam := by
  apply Classical.byContradiction
  intro h
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show y / lam ≤ 0 by grind)
  have e : lam * (y / lam) = y := by grind
  grind

theorem dual_sign_pos_neg (lam y : Rat) (hl : 0 < lam) (hy : y < 0) : y / lam < 0 := by
  apply Classical.byContradiction
  intro h
  have m := mul_le_mul_of_nonneg (Rat.le_of_lt hl) (show 0 ≤ y / lam by grind)
  have e : lam * (y / lam) = y := by grind
  grind

theorem dual_sign_neg_pos (lam y : Rat) (hl : lam < 0) (hy : 0 < y) : y / lam < 0 := by
  apply Classical.byContradiction
  intro h
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show 0 ≤ y / lam by grind)
  have e : lam * (y / lam) = y := by grind
  grind

theorem dual_sign_neg_neg (lam y : Rat) (hl : lam < 0) (hy : y < 0) : 0 < y / lam := by
  apply Classical.byContradiction
  intro h
  have m := mul_le_mul_of_nonpos (Rat.le_of_lt hl) (show y / lam ≤ 0 by grind)
  have e : lam * (y / lam) = y := by grind
  grind

theorem complementarity (lam t s B : Rat) (hl : lam ≠ 0) (ht : t = B / lam)
    (hs : s = lam * t) : s = B := by
  rw [hs, ht]; grind

end DuplicateRowsMerge

#print axioms DuplicateRowsMerge.side_pos_lower
#print axioms DuplicateRowsMerge.side_pos_upper
#print axioms DuplicateRowsMerge.side_neg_lower
#print axioms DuplicateRowsMerge.side_neg_upper
#print axioms DuplicateRowsMerge.merge_pos
#print axioms DuplicateRowsMerge.merge_neg
#print axioms DuplicateRowsMerge.merge_three
#print axioms DuplicateRowsMerge.box_deviation
#print axioms DuplicateRowsMerge.removed_lower_pos
#print axioms DuplicateRowsMerge.removed_upper_pos
#print axioms DuplicateRowsMerge.removed_lower_neg
#print axioms DuplicateRowsMerge.removed_upper_neg
#print axioms DuplicateRowsMerge.infeasible_pos_upper
#print axioms DuplicateRowsMerge.infeasible_pos_lower
#print axioms DuplicateRowsMerge.infeasible_neg_upper
#print axioms DuplicateRowsMerge.infeasible_neg_lower
#print axioms DuplicateRowsMerge.gap_alone_not_enough
#print axioms DuplicateRowsMerge.gap_alone_not_enough_exists
#print axioms DuplicateRowsMerge.rounded_multiple
#print axioms DuplicateRowsMerge.rounded_multiple_25_7
#print axioms DuplicateRowsMerge.rounded_multiple_25_7_tight
#print axioms DuplicateRowsMerge.rounded_multiple_sharp
#print axioms DuplicateRowsMerge.rounded_multiple_needs_a1
#print axioms DuplicateRowsMerge.residual_deviation
#print axioms DuplicateRowsMerge.dual_reduced_cost
#print axioms DuplicateRowsMerge.dual_objective
#print axioms DuplicateRowsMerge.dual_sign_pos_pos
#print axioms DuplicateRowsMerge.dual_sign_pos_neg
#print axioms DuplicateRowsMerge.dual_sign_neg_pos
#print axioms DuplicateRowsMerge.dual_sign_neg_neg
#print axioms DuplicateRowsMerge.complementarity
