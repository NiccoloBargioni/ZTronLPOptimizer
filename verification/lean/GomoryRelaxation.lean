import Mathlib

/-!
# A Gomory mixed-integer cut relaxed by the error of its tableau row

Exact arithmetic over the reals: no floating point and no tolerances.

* `core`, `gomory_relaxed`, `gomory_relaxed_by_rowError`: the general statement. When the
  equation of a tableau row misses by `eps` at a point and `|eps| ≤ V`, the cut holds at that
  point once its right-hand side is lowered by `V / min f0 (1 - f0)`, whatever the size of `V`.
* `miss_le_rowError`: the miss is at most the row error measured over the columns' bounds.
* `Defect`: a model whose solve is off by `1e-12`. The cut as the formula gives it is violated
  by `1e-6` at a feasible integer point; the relaxed cut holds at every feasible point.
* `Healthy`: a correctly factored basis (its only error is `1/3` rounded to a double) with
  bounds of `1e9`. Its row error is above `1e-9`; its relaxed cut holds at every feasible
  point and still cuts off the vertex by more than `0.99`.
-/

namespace GomoryRelaxation

/-- Cut coefficient of an integer column with tableau entry `a`, in a row of fraction `f0`. -/
noncomputable def gammaInt (a f0 : ℝ) : ℝ :=
  if Int.fract a ≤ f0 then Int.fract a / f0 else (1 - Int.fract a) / (1 - f0)

/-- Cut coefficient of a continuous column with tableau entry `a`. -/
noncomputable def gammaCont (a f0 : ℝ) : ℝ :=
  if 0 ≤ a then a / f0 else -a / (1 - f0)

/-- Weight of a basic column measured at the vertex only (the former measure). -/
noncomputable def weightAtPoint (x : ℝ) : ℝ := max 1 |x|

/-- Weight of a basic column over its bounds. -/
noncomputable def weightOverBounds (x lo hi : ℝ) : ℝ := max (max 1 |x|) (max |lo| |hi|)

/-- `if c then t else e` is `t` when `c` holds (stated here so that the file does not depend
on the library's name for it). -/
theorem ifPos {c : Prop} [Decidable c] {α : Type*} {t e : α} (hc : c) :
    (if c then t else e) = t := by simp [hc]

/-- `if c then t else e` is `e` when `c` does not hold. -/
theorem ifNeg {c : Prop} [Decidable c] {α : Type*} {t e : α} (hc : ¬c) :
    (if c then t else e) = e := by simp [hc]

/-! ## The general statement -/

/-- The disjunction behind the cut, with an error `eps` in the row: `k` is the integer part,
`P` and `N` the nonnegative parts that the cut weighs by `1 / f0` and `1 / (1 - f0)`. -/
theorem core (k : ℤ) (P N eps V f0 : ℝ) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hP : 0 ≤ P) (hN : 0 ≤ N) (hV : |eps| ≤ V) (h : (k : ℝ) + P - N = f0 + eps) :
    1 - V / min f0 (1 - f0) ≤ P / f0 + N / (1 - f0) := by
  have hg : 0 < 1 - f0 := by linarith
  have hm : 0 < min f0 (1 - f0) := lt_min hf0 hg
  have hmf : min f0 (1 - f0) ≤ f0 := min_le_left _ _
  have hmg : min f0 (1 - f0) ≤ 1 - f0 := min_le_right _ _
  obtain ⟨he1, he2⟩ := abs_le.mp hV
  have hV0 : 0 ≤ V := le_trans (abs_nonneg eps) hV
  have hf0' : f0 ≠ 0 := hf0.ne'
  have hg' : 1 - f0 ≠ 0 := hg.ne'
  have hm' : min f0 (1 - f0) ≠ 0 := hm.ne'
  have he : 0 ≤ V / min f0 (1 - f0) := div_nonneg hV0 hm.le
  have ha : 0 ≤ P / f0 := div_nonneg hP hf0.le
  have hb : 0 ≤ N / (1 - f0) := div_nonneg hN hg.le
  have hVe : V / min f0 (1 - f0) * min f0 (1 - f0) = V := by field_simp
  have hPa : P / f0 * f0 = P := by field_simp
  have hNb : N / (1 - f0) * (1 - f0) = N := by field_simp
  by_cases hk : k ≤ 0
  · have hk' : (k : ℝ) ≤ 0 := by exact_mod_cast hk
    have h1 : V / min f0 (1 - f0) * min f0 (1 - f0) ≤ V / min f0 (1 - f0) * f0 :=
      mul_le_mul_of_nonneg_left hmf he
    have h2 : (1 - V / min f0 (1 - f0)) * f0 ≤ P / f0 * f0 := by linarith
    have h3 : 1 - V / min f0 (1 - f0) ≤ P / f0 := le_of_mul_le_mul_right h2 hf0
    linarith
  · have hk1 : 1 ≤ k := by omega
    have hk' : (1 : ℝ) ≤ k := by exact_mod_cast hk1
    have h1 : V / min f0 (1 - f0) * min f0 (1 - f0) ≤ V / min f0 (1 - f0) * (1 - f0) :=
      mul_le_mul_of_nonneg_left hmg he
    have h2 : (1 - V / min f0 (1 - f0)) * (1 - f0) ≤ N / (1 - f0) * (1 - f0) := by linarith
    have h3 : 1 - V / min f0 (1 - f0) ≤ N / (1 - f0) := le_of_mul_le_mul_right h2 hg
    linarith

/-- A tableau row `xB + ∑ a j * t j = b + eps` over nonnegative `t`, with `xB` an integer and
`t j` an integer on the integer columns, and `|eps| ≤ V`: the Gomory mixed-integer cut of the
row holds with its right-hand side lowered by `V / min f0 (1 - f0)`. No bound on `V`. -/
theorem gomory_relaxed {ι : Type*} (s : Finset ι) (isInt : ι → Prop) [DecidablePred isInt]
    (a t : ι → ℝ) (tz : ι → ℤ) (xB : ℤ) (b eps V : ℝ)
    (ht : ∀ j ∈ s, 0 ≤ t j)
    (hint : ∀ j ∈ s, isInt j → t j = tz j)
    (hf : 0 < Int.fract b)
    (hV : |eps| ≤ V)
    (hrow : (xB : ℝ) + ∑ j ∈ s, a j * t j = b + eps) :
    1 - V / min (Int.fract b) (1 - Int.fract b) ≤
      ∑ j ∈ s, (if isInt j then gammaInt (a j) (Int.fract b)
        else gammaCont (a j) (Int.fract b)) * t j := by
  have hf1 : Int.fract b < 1 := Int.fract_lt_one b
  have key : ∀ j ∈ s, ∃ (m : ℤ) (p q : ℝ), 0 ≤ p ∧ 0 ≤ q ∧
      a j * t j = (m : ℝ) + p - q ∧
      (if isInt j then gammaInt (a j) (Int.fract b) else gammaCont (a j) (Int.fract b)) * t j
        = p / Int.fract b + q / (1 - Int.fract b) := by
    intro j hj
    have htj := ht j hj
    have hfr0 : 0 ≤ Int.fract (a j) := Int.fract_nonneg (a j)
    have hfr1 : Int.fract (a j) < 1 := Int.fract_lt_one (a j)
    have hfl : (⌊a j⌋ : ℝ) + Int.fract (a j) = a j := Int.floor_add_fract (a j)
    by_cases hI : isInt j
    · have htz : t j = (tz j : ℝ) := hint j hj hI
      by_cases hc : Int.fract (a j) ≤ Int.fract b
      · refine ⟨⌊a j⌋ * tz j, Int.fract (a j) * t j, 0, mul_nonneg hfr0 htj, le_refl _, ?_, ?_⟩
        · push_cast
          linear_combination (-(t j)) * hfl + (⌊a j⌋ : ℝ) * htz
        · rw [ifPos hI]; unfold gammaInt; rw [ifPos hc]; ring
      · refine ⟨(⌊a j⌋ + 1) * tz j, 0, (1 - Int.fract (a j)) * t j, le_refl _,
          mul_nonneg (by linarith) htj, ?_, ?_⟩
        · push_cast
          linear_combination (-(t j)) * hfl + ((⌊a j⌋ : ℝ) + 1) * htz
        · rw [ifPos hI]; unfold gammaInt; rw [ifNeg hc]; ring
    · by_cases h0 : 0 ≤ a j
      · refine ⟨0, a j * t j, 0, mul_nonneg h0 htj, le_refl _, ?_, ?_⟩
        · push_cast; ring
        · rw [ifNeg hI]; unfold gammaCont; rw [ifPos h0]; ring
      · refine ⟨0, 0, -(a j) * t j, le_refl _, mul_nonneg (by linarith) htj, ?_, ?_⟩
        · push_cast; ring
        · rw [ifNeg hI]; unfold gammaCont; rw [ifNeg h0]; ring
  choose! m p q hp hq hsplit hcoef using key
  have hsum : ∑ j ∈ s, a j * t j = ∑ j ∈ s, (m j : ℝ) + ∑ j ∈ s, p j - ∑ j ∈ s, q j := by
    rw [Finset.sum_congr rfl hsplit, Finset.sum_sub_distrib, Finset.sum_add_distrib]
  have hcut : ∑ j ∈ s, (if isInt j then gammaInt (a j) (Int.fract b)
        else gammaCont (a j) (Int.fract b)) * t j
      = (∑ j ∈ s, p j) / Int.fract b + (∑ j ∈ s, q j) / (1 - Int.fract b) := by
    rw [Finset.sum_congr rfl hcoef, Finset.sum_add_distrib, Finset.sum_div, Finset.sum_div]
  have hfloor : (⌊b⌋ : ℝ) + Int.fract b = b := Int.floor_add_fract b
  rw [hcut]
  refine core (xB + ∑ j ∈ s, m j - ⌊b⌋) _ _ eps V _ hf hf1
    (Finset.sum_nonneg hp) (Finset.sum_nonneg hq) hV ?_
  push_cast
  linarith

/-- What a row misses, `∑ d k * x k` over the basic columns (`d k` the error of the solve on
column `k`), is at most the row error measured over the columns' bounds, at every point
within the bounds. -/
theorem miss_le_rowError {κ : Type*} (sB : Finset κ) (d x xLP lo hi : κ → ℝ)
    (hb : ∀ k ∈ sB, lo k ≤ x k ∧ x k ≤ hi k) :
    |∑ k ∈ sB, d k * x k| ≤ ∑ k ∈ sB, |d k| * weightOverBounds (xLP k) (lo k) (hi k) := by
  unfold weightOverBounds
  refine (Finset.abs_sum_le_sum_abs _ _).trans (Finset.sum_le_sum fun k hk => ?_)
  rw [abs_mul]
  have hx : |x k| ≤ max |lo k| |hi k| :=
    abs_le.mpr ⟨by linarith [neg_abs_le (lo k), le_max_left |lo k| |hi k|, (hb k hk).1],
      by linarith [le_abs_self (hi k), le_max_right |lo k| |hi k|, (hb k hk).2]⟩
  exact mul_le_mul_of_nonneg_left (hx.trans (le_max_right _ _)) (abs_nonneg _)

/-- The two together. A row computed with an inexact solve satisfies
`xB + ∑ d k * x k + ∑ a j * t j = b` exactly; its cut, lowered by the row error over the
bounds divided by `min f0 (1 - f0)`, holds at every point within the bounds. -/
theorem gomory_relaxed_by_rowError {ι κ : Type*} (s : Finset ι) (sB : Finset κ)
    (isInt : ι → Prop) [DecidablePred isInt]
    (a t : ι → ℝ) (tz : ι → ℤ) (xB : ℤ) (b : ℝ) (d x xLP lo hi : κ → ℝ)
    (ht : ∀ j ∈ s, 0 ≤ t j)
    (hint : ∀ j ∈ s, isInt j → t j = tz j)
    (hf : 0 < Int.fract b)
    (hb : ∀ k ∈ sB, lo k ≤ x k ∧ x k ≤ hi k)
    (hrow : (xB : ℝ) + ∑ k ∈ sB, d k * x k + ∑ j ∈ s, a j * t j = b) :
    1 - (∑ k ∈ sB, |d k| * weightOverBounds (xLP k) (lo k) (hi k))
          / min (Int.fract b) (1 - Int.fract b) ≤
      ∑ j ∈ s, (if isInt j then gammaInt (a j) (Int.fract b)
        else gammaCont (a j) (Int.fract b)) * t j := by
  refine gomory_relaxed s isInt a t tz xB b (-(∑ k ∈ sB, d k * x k)) _ ht hint hf ?_ ?_
  · rw [abs_neg]
    exact miss_le_rowError sB d x xLP lo hi hb
  · linarith

/-! ## The defect: a solve that is off by `1e-12`

Columns: `x0` integer in `[0, 10]` and `x1` in `[-1e6, 1e6]`, basic; `x2` integer in `[0, 10]`
and `x3` in `[0, 10]`, at their lower bounds. Rows: `x0 + x2/4 + x3 = 5/2` and
`x1 + 1e6 * x3 = 0`. The basis matrix is the identity; the row of `x0` is computed with
`(1, -dl)` in place of `(1, 0)`. -/

namespace Defect

/-- The solve is off by this much. -/
noncomputable def off : ℝ := 1 / 1000000000000

/-- Tableau entry of `x2`. -/
noncomputable def a2 (dl : ℝ) : ℝ := 1 * (1 / 4) + (-dl) * 0
/-- Tableau entry of `x3`. -/
noncomputable def a3 (dl : ℝ) : ℝ := 1 * 1 + (-dl) * 1000000
/-- Value of the row. -/
noncomputable def beta (dl : ℝ) : ℝ := 1 * (5 / 2) + (-dl) * 0
/-- Error of the solve on the basic column `x0`. -/
noncomputable def d0 (dl : ℝ) : ℝ := 1 * 1 + (-dl) * 0 - 1
/-- Error of the solve on the basic column `x1`. -/
noncomputable def d1 (dl : ℝ) : ℝ := 1 * 0 + (-dl) * 1 - 0

/-- Row error measured at the vertex `(5/2, 0, 0, 0)` only. -/
noncomputable def rowErrorAtPoint (dl : ℝ) : ℝ :=
  |d0 dl| * weightAtPoint (5 / 2) + |d1 dl| * weightAtPoint 0

/-- Row error measured over the bounds of the basic columns. -/
noncomputable def rowErrorOverBounds (dl : ℝ) : ℝ :=
  |d0 dl| * weightOverBounds (5 / 2) 0 10 + |d1 dl| * weightOverBounds 0 (-1000000) 1000000

/-- A feasible point: both rows, all bounds, `x0` and `x2` integers. -/
structure Feasible (x0 x2 : ℤ) (x1 x3 : ℝ) : Prop where
  row0 : (x0 : ℝ) + 1 / 4 * (x2 : ℝ) + x3 = 5 / 2
  row1 : x1 + 1000000 * x3 = 0
  x0_lo : 0 ≤ x0
  x0_hi : x0 ≤ 10
  x1_lo : -1000000 ≤ x1
  x1_hi : x1 ≤ 1000000
  x2_lo : 0 ≤ x2
  x2_hi : x2 ≤ 10
  x3_lo : 0 ≤ x3
  x3_hi : x3 ≤ 10

variable {x0 x2 : ℤ} {x1 x3 : ℝ}

theorem fract_beta (dl : ℝ) : Int.fract (beta dl) = 1 / 2 := by
  rw [Int.fract_eq_iff]
  refine ⟨by norm_num, by norm_num, 2, ?_⟩
  unfold beta
  norm_num

theorem fract_a2 (dl : ℝ) : Int.fract (a2 dl) = 1 / 4 := by
  rw [Int.fract_eq_iff]
  refine ⟨by norm_num, by norm_num, 0, ?_⟩
  unfold a2
  norm_num

theorem gamma2_eq (dl : ℝ) : gammaInt (a2 dl) (Int.fract (beta dl)) = 1 / 2 := by
  unfold gammaInt
  rw [fract_a2, fract_beta, ifPos (show (1 / 4 : ℝ) ≤ 1 / 2 by norm_num)]
  norm_num

theorem gamma3_exact : gammaCont (a3 0) (Int.fract (beta 0)) = 2 := by
  have h : a3 0 = 1 := by unfold a3; norm_num
  unfold gammaCont
  rw [h, fract_beta, ifPos (show (0 : ℝ) ≤ 1 by norm_num)]
  norm_num

theorem gamma3_off : gammaCont (a3 off) (Int.fract (beta off)) = 1999998 / 1000000 := by
  have h : a3 off = 999999 / 1000000 := by unfold a3 off; norm_num
  unfold gammaCont
  rw [h, fract_beta, ifPos (show (0 : ℝ) ≤ 999999 / 1000000 by norm_num)]
  norm_num

theorem rowErrorOverBounds_exact : rowErrorOverBounds 0 = 0 := by
  unfold rowErrorOverBounds d0 d1
  norm_num

theorem rowErrorAtPoint_off : rowErrorAtPoint off = 1 / 1000000000000 := by
  unfold rowErrorAtPoint weightAtPoint d0 d1 off
  norm_num [abs_eq_max_neg, max_def]

theorem rowErrorOverBounds_off : rowErrorOverBounds off = 1 / 1000000 := by
  unfold rowErrorOverBounds weightOverBounds d0 d1 off
  norm_num [abs_eq_max_neg, max_def]

/-- The far point `(2, -500000, 0, 1/2)` is feasible. -/
theorem far_feasible : Feasible 2 0 (-500000) (1 / 2) := by
  constructor <;> norm_num

theorem x0_le_two (h : Feasible x0 x2 x1 x3) : (x0 : ℝ) ≤ 2 := by
  obtain ⟨r0, _, _, _, _, _, l2, _, l3, _⟩ := h
  have hx2 : (0 : ℝ) ≤ (x2 : ℝ) := by exact_mod_cast l2
  have h3 : (x0 : ℝ) < 3 := by linarith
  have h3' : x0 < 3 := by exact_mod_cast h3
  have h2' : x0 ≤ 2 := by omega
  exact_mod_cast h2'

theorem x3_le_one (h : Feasible x0 x2 x1 x3) : x3 ≤ 1 := by
  obtain ⟨_, r1, _, _, l1, _, _, _, _, _⟩ := h
  linarith

/-- With the right solve the cut of the formula, `x2/2 + 2*x3 ≥ 1`, holds at every feasible
point, and the row has no error. -/
theorem exact_cut_valid (h : Feasible x0 x2 x1 x3) :
    1 ≤ gammaInt (a2 0) (Int.fract (beta 0)) * (x2 : ℝ)
      + gammaCont (a3 0) (Int.fract (beta 0)) * x3 := by
  have hx0 := x0_le_two h
  obtain ⟨r0, _, _, _, _, _, _, _, _, _⟩ := h
  rw [gamma2_eq, gamma3_exact]
  linarith

/-- The equation of the row computed with the solve that is off misses, at a feasible point,
by the error of the solve times the basic columns. -/
theorem miss_eq (h : Feasible x0 x2 x1 x3) :
    (x0 : ℝ) + a2 off * (x2 : ℝ) + a3 off * x3 - beta off = -(d0 off * (x0 : ℝ) + d1 off * x1) := by
  obtain ⟨r0, r1, _, _, _, _, _, _, _, _⟩ := h
  unfold a2 a3 beta d0 d1 off
  linear_combination r0 - (1 / 1000000000000 : ℝ) * r1

/-- At the far point the row's equation misses by `5e-7`. -/
theorem miss_at_far :
    beta off - ((2 : ℝ) + a2 off * 0 + a3 off * (1 / 2)) = 5 / 10000000 := by
  unfold a2 a3 beta off
  norm_num

/-- The row error over the bounds covers the miss at every feasible point. -/
theorem miss_covered (h : Feasible x0 x2 x1 x3) :
    |(x0 : ℝ) + a2 off * (x2 : ℝ) + a3 off * x3 - beta off| ≤ rowErrorOverBounds off := by
  have hd0 : d0 off = 0 := by unfold d0 off; norm_num
  have hd1 : d1 off = -(1 / 1000000000000) := by unfold d1 off; norm_num
  rw [miss_eq h, rowErrorOverBounds_off, hd0, hd1, abs_le]
  obtain ⟨_, _, _, _, l1, u1, _, _, _, _⟩ := h
  constructor <;> linarith

/-- The former measure, at the vertex only, is below the miss at the far point, and below the
`1e-9` at which the former filter refused a row: the row was kept and nothing was covered. -/
theorem former_measure_covers_nothing :
    rowErrorAtPoint off < 5 / 10000000 ∧ rowErrorAtPoint off < 1 / 1000000000 := by
  rw [rowErrorAtPoint_off]
  norm_num

/-- **The defect.** At the feasible integer point `(2, -500000, 0, 1/2)` the cut as the formula
gives it, `γ2*x2 + γ3*x3 ≥ 1`, fails by more than the fixed `2e-9` that was allowed for. -/
theorem formula_cut_violated_at_far :
    gammaInt (a2 off) (Int.fract (beta off)) * ((0 : ℤ) : ℝ)
      + gammaCont (a3 off) (Int.fract (beta off)) * (1 / 2) < 1 - 2 / 1000000000 := by
  rw [gamma2_eq, gamma3_off]
  norm_num

/-- **The repair.** The cut lowered by `rowError / min f0 (1 - f0)` holds at every feasible
point: all of them, not a grid. -/
theorem relaxed_cut_valid (h : Feasible x0 x2 x1 x3) :
    1 - rowErrorOverBounds off / min (Int.fract (beta off)) (1 - Int.fract (beta off))
      ≤ gammaInt (a2 off) (Int.fract (beta off)) * (x2 : ℝ)
        + gammaCont (a3 off) (Int.fract (beta off)) * x3 := by
  have hx0 := x0_le_two h
  have hx3 := x3_le_one h
  obtain ⟨r0, _, _, _, _, _, _, _, _, _⟩ := h
  rw [gamma2_eq, gamma3_off, fract_beta, rowErrorOverBounds_off]
  have key : (1 : ℝ) - 1 / 1000000 / min (1 / 2) (1 - 1 / 2) = 1 - 2 / 1000000 := by norm_num
  rw [key]
  linarith

end Defect

/-! ## Healthy input: a correctly factored basis with bounds of `1e9`

Columns: `x0` integer in `[0, 10]` and `x1` in `[-1e9, 1e9]`, basic; `x2` integer in `[0, 10]`,
`x3` in `[0, 1e9]` and `x4` in `[0, 10]`, at their lower bounds. Rows:
`x0 + x1 + x2/4 + x4 = 5/2` and `3*x1 - x3 = 0`. The row of `x0` of the inverse is `(1, -1/3)`;
it is computed with `(1, -r)`, `r` the double nearest to `1/3`. -/

namespace Healthy

/-- The double nearest to `1/3`: `6004799503160661 / 2^54`. -/
noncomputable def third : ℝ := 6004799503160661 / 18014398509481984

noncomputable def a2 (r : ℝ) : ℝ := 1 * (1 / 4) + (-r) * 0
noncomputable def a3 (r : ℝ) : ℝ := 1 * 0 + (-r) * (-1)
noncomputable def a4 (r : ℝ) : ℝ := 1 * 1 + (-r) * 0
noncomputable def beta (r : ℝ) : ℝ := 1 * (5 / 2) + (-r) * 0
noncomputable def d0 (r : ℝ) : ℝ := 1 * 1 + (-r) * 0 - 1
noncomputable def d1 (r : ℝ) : ℝ := 1 * 1 + (-r) * 3 - 0

/-- Row error measured over the bounds of the basic columns. -/
noncomputable def rowErrorOverBounds (r : ℝ) : ℝ :=
  |d0 r| * weightOverBounds (5 / 2) 0 10
    + |d1 r| * weightOverBounds 0 (-1000000000) 1000000000

structure Feasible (x0 x2 : ℤ) (x1 x3 x4 : ℝ) : Prop where
  row0 : (x0 : ℝ) + x1 + 1 / 4 * (x2 : ℝ) + x4 = 5 / 2
  row1 : 3 * x1 - x3 = 0
  x0_lo : 0 ≤ x0
  x0_hi : x0 ≤ 10
  x1_lo : -1000000000 ≤ x1
  x1_hi : x1 ≤ 1000000000
  x2_lo : 0 ≤ x2
  x2_hi : x2 ≤ 10
  x3_lo : 0 ≤ x3
  x3_hi : x3 ≤ 1000000000
  x4_lo : 0 ≤ x4
  x4_hi : x4 ≤ 10

variable {x0 x2 : ℤ} {x1 x3 x4 : ℝ}

/-- `third` is `1/3` to `1 / (3 * 2^54)`, about `1.85e-17`. -/
theorem third_is_close : 1 / 3 - third = 1 / 54043195528445952 := by
  unfold third
  norm_num

theorem fract_beta (r : ℝ) : Int.fract (beta r) = 1 / 2 := by
  rw [Int.fract_eq_iff]
  refine ⟨by norm_num, by norm_num, 2, ?_⟩
  unfold beta
  norm_num

theorem fract_a2 (r : ℝ) : Int.fract (a2 r) = 1 / 4 := by
  rw [Int.fract_eq_iff]
  refine ⟨by norm_num, by norm_num, 0, ?_⟩
  unfold a2
  norm_num

theorem gamma2_eq (r : ℝ) : gammaInt (a2 r) (Int.fract (beta r)) = 1 / 2 := by
  unfold gammaInt
  rw [fract_a2, fract_beta, ifPos (show (1 / 4 : ℝ) ≤ 1 / 2 by norm_num)]
  norm_num

theorem gamma3_eq : gammaCont (a3 third) (Int.fract (beta third)) = 2 * third := by
  have h : a3 third = third := by unfold a3; ring
  have h0 : (0 : ℝ) ≤ third := by unfold third; norm_num
  unfold gammaCont
  rw [h, fract_beta, ifPos h0]
  ring

theorem gamma4_eq (r : ℝ) : gammaCont (a4 r) (Int.fract (beta r)) = 2 := by
  have h : a4 r = 1 := by unfold a4; ring
  unfold gammaCont
  rw [h, fract_beta, ifPos (show (0 : ℝ) ≤ 1 by norm_num)]
  norm_num

theorem rowErrorOverBounds_eq :
    rowErrorOverBounds third = 1000000000 / 18014398509481984 := by
  unfold rowErrorOverBounds weightOverBounds d0 d1 third
  norm_num [abs_eq_max_neg, max_def]

/-- The row error of this healthy basis, about `5.6e-8`, is above the `1e-9` at which the
former filter refused a row. -/
theorem former_filter_refused_it : 1 / 1000000000 < rowErrorOverBounds third := by
  rw [rowErrorOverBounds_eq]
  norm_num

/-- **Healthy input keeps a valid cut.** Lowered by `rowError / min f0 (1 - f0)`, the cut
holds at every feasible point. -/
theorem relaxed_cut_valid (h : Feasible x0 x2 x1 x3 x4) :
    1 - rowErrorOverBounds third / min (Int.fract (beta third)) (1 - Int.fract (beta third))
      ≤ gammaInt (a2 third) (Int.fract (beta third)) * (x2 : ℝ)
        + gammaCont (a3 third) (Int.fract (beta third)) * x3
        + gammaCont (a4 third) (Int.fract (beta third)) * x4 := by
  obtain ⟨r0, r1, _, _, _, u1, l2, _, l3, _, l4, _⟩ := h
  have hx1 : 0 ≤ x1 := by linarith
  have hx2 : (0 : ℝ) ≤ (x2 : ℝ) := by exact_mod_cast l2
  have h3 : (x0 : ℝ) < 3 := by linarith
  have h3' : x0 < 3 := by exact_mod_cast h3
  have h2' : x0 ≤ 2 := by omega
  have hx0 : (x0 : ℝ) ≤ 2 := by exact_mod_cast h2'
  rw [gamma2_eq, gamma3_eq, gamma4_eq, fract_beta, rowErrorOverBounds_eq]
  have key : (1 : ℝ) - 1000000000 / 18014398509481984 / min (1 / 2) (1 - 1 / 2)
      = 1 - 2000000000 / 18014398509481984 := by norm_num
  rw [key]
  unfold third
  linarith

/-- **And the cut is still worth having.** At the vertex `(5/2, 0, 0, 0, 0)` the relaxed cut
is violated by more than `0.99` (the cut of the formula by `1`). -/
theorem relaxed_cut_still_cuts_off_the_vertex :
    gammaInt (a2 third) (Int.fract (beta third)) * ((0 : ℤ) : ℝ)
        + gammaCont (a3 third) (Int.fract (beta third)) * 0
        + gammaCont (a4 third) (Int.fract (beta third)) * 0 + 99 / 100
      < 1 - rowErrorOverBounds third
          / min (Int.fract (beta third)) (1 - Int.fract (beta third)) := by
  rw [gamma2_eq, gamma3_eq, gamma4_eq, fract_beta, rowErrorOverBounds_eq]
  norm_num

/-- Even here the cut as the formula gives it is not exact: at the feasible integer point
`(2, 1/4, 0, 3/4, 1/4)` it fails (by `2^-55`). A margin is needed on healthy input too. -/
theorem formula_cut_is_not_exact :
    ∃ (x0 x2 : ℤ) (x1 x3 x4 : ℝ), Feasible x0 x2 x1 x3 x4 ∧
      gammaInt (a2 third) (Int.fract (beta third)) * (x2 : ℝ)
        + gammaCont (a3 third) (Int.fract (beta third)) * x3
        + gammaCont (a4 third) (Int.fract (beta third)) * x4 < 1 := by
  refine ⟨2, 0, 1 / 4, 3 / 4, 1 / 4, by constructor <;> norm_num, ?_⟩
  rw [gamma2_eq, gamma3_eq, gamma4_eq]
  unfold third
  norm_num

end Healthy

end GomoryRelaxation

#print axioms GomoryRelaxation.gomory_relaxed_by_rowError
#print axioms GomoryRelaxation.Defect.exact_cut_valid
#print axioms GomoryRelaxation.Defect.miss_covered
#print axioms GomoryRelaxation.Defect.former_measure_covers_nothing
#print axioms GomoryRelaxation.Defect.formula_cut_violated_at_far
#print axioms GomoryRelaxation.Defect.relaxed_cut_valid
#print axioms GomoryRelaxation.Healthy.former_filter_refused_it
#print axioms GomoryRelaxation.Healthy.relaxed_cut_valid
#print axioms GomoryRelaxation.Healthy.relaxed_cut_still_cuts_off_the_vertex
#print axioms GomoryRelaxation.Healthy.formula_cut_is_not_exact
