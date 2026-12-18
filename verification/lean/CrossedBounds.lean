/-
  CrossedBounds.lean — crossed column bounds l > u in presolve, over the rationals.
  Core Lean 4 only (no Mathlib, no imports). `Rat.abs` is core's absolute value on `Rat`
  (`if 0 ≤ a then a else -a`), with `Rat.abs_nonneg`.

  Old rule ("relative"): read l, u as one value m = (l + u)/2 when l - u ≤ τ·(1 + |l|).
  New rule ("absolute", HiGHS): read them as one value when l - u ≤ τ.
-/

namespace CrossedBounds

/-- 1. Every crossing the absolute rule accepts, the relative rule accepts too. -/
theorem absolute_implies_relative (τ l u : Rat) :
    0 ≤ τ → l - u ≤ τ → l - u ≤ τ * (1 + l.abs) := by
  intro h0 h
  have := Rat.mul_nonneg h0 (Rat.abs_nonneg (x := l))
  grind

/-- 2. The midpoint misses each bound by half the crossing. -/
theorem midpoint_misses_half (l u : Rat) :
    l - (l + u) / 2 = (l - u) / 2 ∧ (l + u) / 2 - u = (l - u) / 2 := by
  constructor <;> grind

/-- 3. With crossed bounds the midpoint lies strictly between them. -/
theorem midpoint_between (l u : Rat) :
    u < l → u < (l + u) / 2 ∧ (l + u) / 2 < l := by
  intro h
  constructor <;> grind

/-- 4. Under the absolute rule the midpoint misses each bound by at most τ/2. -/
theorem absolute_miss_bounded (τ l u : Rat) :
    l - u ≤ τ → l - (l + u) / 2 ≤ τ / 2 ∧ (l + u) / 2 - u ≤ τ / 2 := by
  intro h
  constructor <;> grind

/-- Helper: d / τ ≥ 0 for d > 0, τ > 0. -/
theorem div_nonneg_of_pos (d τ : Rat) (hd : 0 < d) (hτ : 0 < τ) : 0 ≤ d / τ := by
  have hmul : τ * (d / τ) = d := by grind
  by_cases hq : 0 ≤ d / τ
  · exact hq
  · have hneg : 0 ≤ -(d / τ) := by grind
    have := Rat.mul_nonneg (Rat.le_of_lt hτ) hneg
    grind

/-- Helper: a square is nonnegative. -/
theorem sq_nonneg' (a : Rat) : 0 ≤ a * a := by
  by_cases h : 0 ≤ a
  · exact Rat.mul_nonneg h h
  · have hn : 0 ≤ -a := by grind
    have := Rat.mul_nonneg hn hn
    grind

/-- 5. Under the relative rule the miss (l - u)/2 has no bound.
    Witnesses: d = K*K + 2 (so d > 0 and d > 2K), l = d / τ, u = d / τ - d. -/
theorem relative_miss_unbounded (τ K : Rat) (hτ : 0 < τ) :
    ∃ l u : Rat, u < l ∧ l - u ≤ τ * (1 + l) ∧ 0 ≤ l ∧ (l - u) / 2 > K := by
  have h1 := sq_nonneg' K
  have h2 := sq_nonneg' (K - 1)
  have hd : 0 < K * K + 2 := by grind
  have hd2 : 2 * K < K * K + 2 := by grind
  have hl := div_nonneg_of_pos (K * K + 2) τ hd hτ
  have hmul : τ * ((K * K + 2) / τ) = K * K + 2 := by grind
  refine ⟨(K * K + 2) / τ, (K * K + 2) / τ - (K * K + 2), ?_, ?_, hl, ?_⟩
  · grind
  · grind
  · grind

/-- 6. Two singleton rows a·z = b1 (a > 0), a'·z = b2 (a' > 0) give l = b1/a, u = b2/a'.
    At the midpoint each row is missed by its coefficient times half the crossing.
    (`u < l` and the signs of a, a' are not needed for the identities; they are kept
    as hypotheses to match the setting.) -/
theorem singleton_rows_miss (a a' b1 b2 l u : Rat)
    (_ha : 0 < a) (_ha' : 0 < a') (hl : a * l = b1) (hu : a' * u = b2) (_hlu : u < l) :
    b1 - a * ((l + u) / 2) = a * (l - u) / 2 ∧
    a' * ((l + u) / 2) - b2 = a' * (l - u) / 2 := by
  subst hl hu
  constructor <;> grind

/-- Example for 6: a = 4, τ = 1, l - u = 1 (crossing at most τ), the row is missed by 2 > τ. -/
theorem singleton_rows_miss_example :
    (4 : Rat) * ((1 : Rat) - 0) / 2 = 2 ∧ (1 : Rat) - 0 ≤ 1 ∧ (2 : Rat) > 1 := by
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- 7a. Two rows x + y = B and x + y = B + δ have a common point only if δ = 0. -/
theorem two_columns_no_point (x y B δ : Rat) :
    x + y = B → x + y = B + δ → δ = 0 := by
  intro h1 h2
  grind

/-- 7b. The merged column z = x + y with upper bound B and lower bound B + δ (δ > 0):
    the bounds cross (lower > upper) by exactly δ. -/
theorem merged_bounds_cross_by_delta (B δ : Rat) (hδ : 0 < δ) :
    (B + δ) - B = δ ∧ B < B + δ := by
  constructor <;> grind

end CrossedBounds
