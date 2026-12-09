/-
  RayCheck.lean — exact-arithmetic mathematics behind `CompiledLP.rayCheck`
  (SPECIFICATION-v0.2.md §4.1, steps STB-01.1 and STB-01.2).

  The program is `min cᵀx` subject to `xl ≤ x ≤ xu` (columns) and `rl ≤ A·x ≤ ru` (rows).
  Everything here is over `Rat`; there is no floating point.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/RayCheck.lean

  Encoding.
  * A vector with `n` entries is a function `Fin n → Rat`; the length is part of the type,
    so no equal-length hypotheses are needed.
  * A bound vector is `Fin n → Option Rat`; `none` is a missing (infinite) bound.
  * "Bound present" is written `lo j = some l` (for some `l`); in `clamp` it is
    `(lo j).isSome`, which is the same thing (`Option.isSome_iff_exists`).
  * `|q|` is the local definition `qabs q` (core Lean has no `abs` on `Rat` here);
    `max` is core's `max` on `Rat`.
  * Rows: a matrix is `A : Fin m → Fin n → Rat` (row `i` is `A i`) with row bound vectors
    `rl ru : Fin m → Option Rat`.
-/

namespace RayCheck

/-! ## Definitions -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- `absdot c r` is `Σ_j |c_j · r_j|`. -/
def absdot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => qabs (c j * r j))

/-- `Within lo hi x`: every present lower bound `l` of column `j` has `l ≤ x_j`, and every
present upper bound `u` has `x_j ≤ u`. -/
def Within {n : Nat} (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- `Recedes lo hi r`, the exact column conditions on a ray: where column `j` has a lower
bound, `0 ≤ r_j`; where it has an upper bound, `r_j ≤ 0`. -/
def Recedes {n : Nat} (lo hi : Fin n → Option Rat) (r : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → 0 ≤ r j) ∧ (∀ u, hi j = some u → r j ≤ 0)

/-- `along x t r` is the point `x + t·r`. -/
def along {n : Nat} (x : Fin n → Rat) (t : Rat) (r : Fin n → Rat) : Fin n → Rat :=
  fun j => x j + t * r j

/-- `scale k r` is the vector `k·r`. -/
def scale {n : Nat} (k : Rat) (r : Fin n → Rat) : Fin n → Rat := fun j => k * r j

/-- `RowHolds a rl ru x`: the row `rl ≤ aᵀx ≤ ru` holds at `x` (a missing bound imposes
nothing). -/
def RowHolds {n : Nat} (a : Fin n → Rat) (rl ru : Option Rat) (x : Fin n → Rat) : Prop :=
  (∀ l, rl = some l → l ≤ dot a x) ∧ (∀ u, ru = some u → dot a x ≤ u)

/-- `RowRecedes a rl ru r`, the exact row conditions on a ray: a present lower bound needs
`0 ≤ aᵀr`, a present upper bound needs `aᵀr ≤ 0`. -/
def RowRecedes {n : Nat} (a : Fin n → Rat) (rl ru : Option Rat) (r : Fin n → Rat) : Prop :=
  (∀ l, rl = some l → 0 ≤ dot a r) ∧ (∀ u, ru = some u → dot a r ≤ 0)

/-- `Feasible lo hi A rl ru x`: `x` meets every column bound and every row of `A`. -/
def Feasible {n m : Nat} (lo hi : Fin n → Option Rat) (A : Fin m → Fin n → Rat)
    (rl ru : Fin m → Option Rat) (x : Fin n → Rat) : Prop :=
  Within lo hi x ∧ ∀ i, RowHolds (A i) (rl i) (ru i) x

/-- `Passes τ lo hi c r`, the toleranced column and objective test of §4.1 (for a ray already
scaled to max-norm 1): `r_j ≥ −τ` where a lower bound is present, `r_j ≤ τ` where an upper
bound is present, and `cᵀr < −τ·max(1, Σ_j |c_j·r_j|)`. -/
def Passes {n : Nat} (τ : Rat) (lo hi : Fin n → Option Rat) (c r : Fin n → Rat) : Prop :=
  (∀ j, ∀ l, lo j = some l → -τ ≤ r j) ∧
  (∀ j, ∀ u, hi j = some u → r j ≤ τ) ∧
  dot c r < -τ * max 1 (absdot c r)

/-- `Normalized r`: `‖r‖∞ = 1`, i.e. every `|r_j| ≤ 1` and some `|r_j| = 1`. -/
def Normalized {n : Nat} (r : Fin n → Rat) : Prop :=
  (∀ j, qabs (r j) ≤ 1) ∧ (∃ j, qabs (r j) = 1)

/-- `clampAt l u v`: `0` when (`l` is present and `v < 0`) or (`u` is present and `0 < v`),
else `v`. -/
def clampAt (l u : Option Rat) (v : Rat) : Rat :=
  if (l.isSome = true ∧ v < 0) ∨ (u.isSome = true ∧ 0 < v) then 0 else v

/-- `clamp lo hi r`: component `j` is `0` when (a lower bound is present and `r_j < 0`) or
(an upper bound is present and `0 < r_j`), else `r_j`. -/
def clamp {n : Nat} (lo hi : Fin n → Option Rat) (r : Fin n → Rat) : Fin n → Rat :=
  fun j => clampAt (lo j) (hi j) (r j)

/-! ## Helper lemmas -/

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j + g j) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 + 0; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

theorem sumN_mul : ∀ (n : Nat) (k : Rat) (f : Fin n → Rat),
    sumN n (fun j => k * f j) = k * sumN n f := by
  intro n
  induction n with
  | zero => intro k f; simp [sumN]
  | succ n ih =>
    intro k f
    simp only [sumN]
    rw [ih k (fun i => f i.castSucc)]
    grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide

theorem mul_nonneg_iff_of_pos {k a : Rat} (hk : 0 < k) : 0 ≤ k * a ↔ 0 ≤ a := by
  constructor
  · intro h
    apply Classical.byContradiction
    intro ha
    have := Rat.mul_lt_mul_of_pos_left (show a < 0 by grind) hk
    grind
  · intro ha; exact Rat.mul_nonneg (by grind) ha

theorem mul_nonpos_iff_of_pos {k a : Rat} (hk : 0 < k) : k * a ≤ 0 ↔ a ≤ 0 := by
  constructor
  · intro h
    apply Classical.byContradiction
    intro ha
    have := Rat.mul_lt_mul_of_pos_left (show 0 < a by grind) hk
    grind
  · intro ha
    have := Rat.mul_nonneg (show 0 ≤ k by grind) (show 0 ≤ -a by grind)
    grind

theorem mul_neg_iff_of_pos {k a : Rat} (hk : 0 < k) : k * a < 0 ↔ a < 0 := by
  constructor
  · intro h
    apply Classical.byContradiction
    intro ha
    have := Rat.mul_nonneg (show 0 ≤ k by grind) (show 0 ≤ a by grind)
    grind
  · intro ha
    have := Rat.mul_lt_mul_of_pos_left ha hk
    grind

/-- For `k ≥ 1`, `0 ≤ 1/k ≤ 1`. -/
theorem recip_bounds {k : Rat} (hk : 1 ≤ k) : 0 ≤ 1 / k ∧ 1 / k ≤ 1 := by
  have hc : 1 / k * k = 1 := Rat.div_mul_cancel (by grind)
  constructor
  · apply Classical.byContradiction; intro h
    have := Rat.mul_lt_mul_of_pos_right (show 1 / k < 0 by grind) (show 0 < k by grind)
    grind
  · apply Classical.byContradiction; intro h
    have := Rat.mul_lt_mul_of_pos_right (show 1 < 1 / k by grind) (show 0 < k by grind)
    grind

/-- For `d < 0` and `A ≥ 0` there is a step `t ≥ 0` with `t·d = −A`. -/
theorem exists_step {d : Rat} (hd : d < 0) (A : Rat) (hA : 0 ≤ A) :
    ∃ t, 0 ≤ t ∧ t * d = -A := by
  have hne : -d ≠ 0 := by grind
  have hc : A / (-d) * (-d) = A := Rat.div_mul_cancel hne
  refine ⟨A / (-d), ?_, by grind⟩
  apply Classical.byContradiction
  intro ht
  have := Rat.mul_lt_mul_of_pos_right (show A / (-d) < 0 by grind) (show 0 < -d by grind)
  grind

theorem dot_add {n : Nat} (c x y : Fin n → Rat) :
    dot c (fun j => x j + y j) = dot c x + dot c y := by
  unfold dot
  rw [← sumN_add]
  congr 1
  funext j
  grind

/-! ## A. The exact certificate -/

/-- A1. Moving from a point inside the column bounds along a receding direction, by any
`t ≥ 0`, stays inside the column bounds. -/
theorem keeps_bounds {n : Nat} {lo hi : Fin n → Option Rat} {x r : Fin n → Rat} {t : Rat}
    (hx : Within lo hi x) (hr : Recedes lo hi r) (ht : 0 ≤ t) :
    Within lo hi (along x t r) := by
  intro j
  obtain ⟨hxl, hxu⟩ := hx j
  obtain ⟨hrl, hru⟩ := hr j
  constructor
  · intro l hl
    have h1 := hxl l hl
    have h2 := Rat.mul_nonneg ht (hrl l hl)
    simp only [along]
    grind
  · intro u hu
    have h1 := hxu u hu
    have h2 := Rat.mul_nonneg ht (show 0 ≤ -r j by have := hru u hu; grind)
    simp only [along]
    grind

/-- A2. The objective is affine along a ray: `cᵀ(x + t·r) = cᵀx + t·cᵀr`. -/
theorem dot_along {n : Nat} (c x r : Fin n → Rat) (t : Rat) :
    dot c (along x t r) = dot c x + t * dot c r := by
  unfold dot along
  rw [← sumN_mul, ← sumN_add]
  congr 1
  funext j
  grind

/-- A3. A point inside the column bounds and a receding direction with `cᵀr < 0` give, for
every level `M`, a point inside the column bounds (on the ray) with objective below `M`. -/
theorem unbounded_of_ray {n : Nat} {lo hi : Fin n → Option Rat} {c x r : Fin n → Rat}
    (hx : Within lo hi x) (hr : Recedes lo hi r) (hc : dot c r < 0) :
    ∀ M : Rat, ∃ t, 0 ≤ t ∧ Within lo hi (along x t r) ∧ dot c (along x t r) < M := by
  intro M
  by_cases hM : dot c x < M
  · refine ⟨0, by grind, keeps_bounds hx hr (by grind), ?_⟩
    rw [dot_along]; grind
  · obtain ⟨t, ht, htd⟩ := exists_step hc (dot c x - M + 1) (by grind)
    refine ⟨t, ht, keeps_bounds hx hr ht, ?_⟩
    rw [dot_along]; grind

/-- A4 (one row). If a row holds at `x` and the ray meets that row's exact conditions, the row
holds at `x + t·r` for every `t ≥ 0`. -/
theorem row_keeps {n : Nat} {a x r : Fin n → Rat} {rl ru : Option Rat} {t : Rat}
    (hx : RowHolds a rl ru x) (hr : RowRecedes a rl ru r) (ht : 0 ≤ t) :
    RowHolds a rl ru (along x t r) := by
  obtain ⟨hxl, hxu⟩ := hx
  obtain ⟨hrl, hru⟩ := hr
  constructor
  · intro l hl
    have h1 := hxl l hl
    have h2 := Rat.mul_nonneg ht (hrl l hl)
    rw [dot_along]; grind
  · intro u hu
    have h1 := hxu u hu
    have h2 := Rat.mul_nonneg ht (show 0 ≤ -dot a r by have := hru u hu; grind)
    rw [dot_along]; grind

/-- A4 (combined). A feasible point (columns and all rows) and a ray meeting the exact column
conditions, the exact conditions of every row, and `cᵀr < 0` give, for every level `M`, a
feasible point (on the ray) with objective below `M`: the program is unbounded. -/
theorem unbounded_of_ray_rows {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c x r : Fin n → Rat}
    (hx : Feasible lo hi A rl ru x) (hr : Recedes lo hi r)
    (hrows : ∀ i, RowRecedes (A i) (rl i) (ru i) r) (hc : dot c r < 0) :
    ∀ M : Rat, ∃ t, 0 ≤ t ∧ Feasible lo hi A rl ru (along x t r) ∧
      dot c (along x t r) < M := by
  intro M
  obtain ⟨t, ht, hw, hlt⟩ := unbounded_of_ray hx.1 hr hc M
  exact ⟨t, ht, ⟨hw, fun i => row_keeps (hx.2 i) (hrows i) ht⟩, hlt⟩

/-- A5 (columns). Scaling by `k > 0` does not change whether a direction recedes. -/
theorem recedes_scale_iff {n : Nat} {lo hi : Fin n → Option Rat} {r : Fin n → Rat} {k : Rat}
    (hk : 0 < k) : Recedes lo hi (scale k r) ↔ Recedes lo hi r := by
  constructor
  · intro h j
    obtain ⟨h1, h2⟩ := h j
    exact ⟨fun l hl => (mul_nonneg_iff_of_pos hk).1 (h1 l hl),
           fun u hu => (mul_nonpos_iff_of_pos hk).1 (h2 u hu)⟩
  · intro h j
    obtain ⟨h1, h2⟩ := h j
    exact ⟨fun l hl => (mul_nonneg_iff_of_pos hk).2 (h1 l hl),
           fun u hu => (mul_nonpos_iff_of_pos hk).2 (h2 u hu)⟩

/-- A5 (objective). `cᵀ(k·r) = k·cᵀr`. -/
theorem dot_scale {n : Nat} (c r : Fin n → Rat) (k : Rat) :
    dot c (scale k r) = k * dot c r := by
  unfold dot scale
  rw [← sumN_mul]
  congr 1
  funext j
  grind

/-- A5 (sign). For `k > 0`, `cᵀ(k·r) < 0` exactly when `cᵀr < 0`. -/
theorem dot_scale_neg_iff {n : Nat} (c r : Fin n → Rat) {k : Rat} (hk : 0 < k) :
    dot c (scale k r) < 0 ↔ dot c r < 0 := by
  rw [dot_scale]
  exact mul_neg_iff_of_pos hk

/-- A6 (i), lower bound. If column `j` has a lower bound, `x` is inside the column bounds and
`r_j < 0`, some step `t ≥ 0` along `r` leaves the column bounds. -/
theorem leaves_of_lower {n : Nat} {lo hi : Fin n → Option Rat} {x r : Fin n → Rat}
    {j : Fin n} {l : Rat} (hl : lo j = some l) (hx : Within lo hi x) (hr : r j < 0) :
    ∃ t, 0 ≤ t ∧ ¬ Within lo hi (along x t r) := by
  have hxl := (hx j).1 l hl
  obtain ⟨t, ht, htr⟩ := exists_step hr (x j - l + 1) (by grind)
  refine ⟨t, ht, fun hw => ?_⟩
  have := (hw j).1 l hl
  simp only [along] at this
  grind

/-- A6 (i), upper bound. If column `j` has an upper bound, `x` is inside the column bounds and
`r_j > 0`, some step `t ≥ 0` along `r` leaves the column bounds. -/
theorem leaves_of_upper {n : Nat} {lo hi : Fin n → Option Rat} {x r : Fin n → Rat}
    {j : Fin n} {u : Rat} (hu : hi j = some u) (hx : Within lo hi x) (hr : 0 < r j) :
    ∃ t, 0 ≤ t ∧ ¬ Within lo hi (along x t r) := by
  have hxu := (hx j).2 u hu
  obtain ⟨t, ht, htr⟩ := exists_step (show -r j < 0 by grind) (u - x j + 1) (by grind)
  refine ⟨t, ht, fun hw => ?_⟩
  have := (hw j).2 u hu
  simp only [along] at this
  grind

/-- A6 (ii). If `cᵀr ≥ 0`, no step `t ≥ 0` along `r` lowers the objective. -/
theorem no_descent_of_nonneg {n : Nat} (c x r : Fin n → Rat) (hc : 0 ≤ dot c r) :
    ∀ t, 0 ≤ t → dot c x ≤ dot c (along x t r) := by
  intro t ht
  have := Rat.mul_nonneg ht hc
  rw [dot_along]; grind

/-! ## B. The three cases of the step's test: `min −x, x ≥ 0` (one column) -/

/-- Column bounds of `min −x, x ≥ 0`: lower bound 0, no upper bound. -/
def bLo : Fin 1 → Option Rat := fun _ => some 0
/-- No upper bound. -/
def bHi : Fin 1 → Option Rat := fun _ => none

theorem dot_one (c r : Fin 1 → Rat) : dot c r = c 0 * r 0 := by
  unfold dot; rw [sumN_one]

/-- The one-column vector `(a)`. -/
def v1 (a : Rat) : Fin 1 → Rat := fun _ => a

/-- B1. With `c = (−1)` and `r = (1)`: `r` recedes, `cᵀr < 0`, and for every level `M` there
is a feasible point with objective below `M`. -/
theorem b1_improving_ray :
    Recedes bLo bHi (v1 1) ∧ dot (v1 (-1)) (v1 1) < 0 ∧
    ∀ M : Rat, ∃ x, Within bLo bHi x ∧ dot (v1 (-1)) x < M := by
  have hrec : Recedes bLo bHi (v1 1) := by
    intro j
    exact ⟨fun _ _ => by simp only [v1]; grind, fun u hu => by simp [bHi] at hu⟩
  have hneg : dot (v1 (-1)) (v1 1) < 0 := by rw [dot_one]; simp only [v1]; grind
  have hx0 : Within bLo bHi (v1 0) := by
    intro j
    exact ⟨fun l hl => by simp [bLo] at hl; subst hl; simp only [v1]; grind,
           fun u hu => by simp [bHi] at hu⟩
  refine ⟨hrec, hneg, fun M => ?_⟩
  obtain ⟨t, _, hw, hlt⟩ := unbounded_of_ray hx0 hrec hneg M
  exact ⟨_, hw, hlt⟩

/-- B2. With `c = (−1)` and `r = (−1)`: `r` does not recede, and `cᵀr = 1`. -/
theorem b2_wrong_sign :
    ¬ Recedes bLo bHi (v1 (-1)) ∧ dot (v1 (-1)) (v1 (-1)) = 1 := by
  refine ⟨fun h => ?_, by rw [dot_one]; simp only [v1]; grind⟩
  have := (h 0).1 0 rfl
  simp only [v1] at this
  grind

/-- B3. With `c = (0)`: `cᵀr = 0` for every one-column `r` (no ray improves), and the
objective is `0` at every `x`. -/
theorem b3_zero_cost :
    (∀ r : Fin 1 → Rat, dot (v1 0) r = 0) ∧
    (∀ x : Fin 1 → Rat, dot (v1 0) x = 0) := by
  refine ⟨fun r => ?_, fun x => ?_⟩
  · rw [dot_one]; simp only [v1]; grind
  · rw [dot_one]; simp only [v1]; grind

/-! ## C. The toleranced rule of §4.1 -/

/-- C1. With tolerance `0`, the toleranced rule is exactly the exact certificate:
`Passes 0` holds iff `r` recedes and `cᵀr < 0`. -/
theorem passes_zero_iff {n : Nat} (lo hi : Fin n → Option Rat) (c r : Fin n → Rat) :
    Passes 0 lo hi c r ↔ (Recedes lo hi r ∧ dot c r < 0) := by
  have hz : -(0 : Rat) * max 1 (absdot c r) = 0 := by grind
  unfold Passes Recedes
  rw [hz]
  constructor
  · rintro ⟨h1, h2, h3⟩
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => h2 j u hu⟩, h3⟩
    have := h1 j l hl; grind
  · rintro ⟨h, h3⟩
    refine ⟨fun j l hl => ?_, fun j u hu => (h j).2 u hu, h3⟩
    have := (h j).1 l hl; grind

/-- A two-entry rational vector `(a, b)`. -/
def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j.val = 0 then a else b
/-- A two-entry bound vector `(a, b)`. -/
def ob2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j.val = 0 then a else b

theorem v2_zero (a b : Rat) : v2 a b 0 = a := rfl
theorem v2_one (a b : Rat) : v2 a b 1 = b := rfl
theorem ob2_zero (a b : Option Rat) : ob2 a b 0 = a := rfl
theorem ob2_one (a b : Option Rat) : ob2 a b 1 = b := rfl

theorem dot_v2 (a b c d : Rat) : dot (v2 a b) (v2 c d) = a * c + b * d := by
  unfold dot; rw [sumN_two]; rfl

theorem absdot_v2 (a b c d : Rat) :
    absdot (v2 a b) (v2 c d) = qabs (a * c) + qabs (b * d) := by
  unfold absdot; rw [sumN_two]; rfl

/-- The tolerance of C2 and C3: `τ = 10⁻⁷`. -/
def tau : Rat := 1 / 10 ^ 7

/-- C2 data: column 0 free, column 1 with lower bound 0. -/
def c2lo : Fin 2 → Option Rat := ob2 none (some 0)
/-- C2 data: no upper bounds. -/
def c2hi : Fin 2 → Option Rat := ob2 none none
/-- C2 data: `c = (0, 10⁸)`. -/
def c2c : Fin 2 → Rat := v2 0 (10 ^ 8)
/-- C2 data: `r = (1, −10⁻⁷)`. -/
def c2r : Fin 2 → Rat := v2 1 (-1 / 10 ^ 7)

/-- C2, a counterexample to the soundness of the toleranced rule (it holds): the direction
`r` has max-norm 1 and passes the toleranced rule, yet it does not recede, and the objective
is bounded below by 0 on the feasible set (with value 0 at `x = (0, 0)`), so the program is
not unbounded. -/
theorem c2_unsound :
    Normalized c2r ∧ Passes tau c2lo c2hi c2c c2r ∧ ¬ Recedes c2lo c2hi c2r ∧
    (∀ x, Within c2lo c2hi x → 0 ≤ dot c2c x) ∧
    Within c2lo c2hi (v2 0 0) ∧ dot c2c (v2 0 0) = 0 := by
  have hτ : (0 : Rat) ≤ 1 / 10 ^ 7 ∧ (1 : Rat) / 10 ^ 7 ≤ 1 := recip_bounds (show (1 : Rat) ≤ 10 ^ 7 by grind)
  refine ⟨⟨?_, ?_⟩, ⟨?_, ?_, ?_⟩, ?_, ?_, ?_, ?_⟩
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [c2r, v2_zero]; unfold qabs; grind
    · rw [c2r, v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [c2r, v2_zero]; unfold qabs; grind⟩
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [c2lo, ob2_zero] at hl; cases hl
    · rw [c2r, v2_one, tau]; grind
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [c2hi, ob2_zero] at hu; cases hu
    · rw [c2hi, ob2_one] at hu; cases hu
  · unfold c2c c2r tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  · intro h
    have := (h 1).1 0 (by rw [c2lo, ob2_one])
    rw [c2r, v2_one] at this
    grind
  · intro x hx
    have h1 := (hx 1).1 0 (by rw [c2lo, ob2_one])
    have h2 := Rat.mul_nonneg (show (0 : Rat) ≤ 10 ^ 8 by grind) h1
    unfold dot c2c; rw [sumN_two, v2_zero, v2_one]; grind
  · intro j
    rcases fin2 j with rfl | rfl
    · exact ⟨fun l hl => (by rw [c2lo, ob2_zero] at hl; cases hl),
             fun u hu => (by rw [c2hi, ob2_zero] at hu; cases hu)⟩
    · exact ⟨fun l hl => (by rw [c2lo, ob2_one] at hl; cases hl; rw [v2_one]; grind),
             fun u hu => (by rw [c2hi, ob2_one] at hu; cases hu)⟩
  · unfold c2c; rw [dot_v2]; grind

/-- C3 data: both columns have lower bound 0. -/
def c3lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- C3 data: no upper bounds. -/
def c3hi : Fin 2 → Option Rat := ob2 none none
/-- C3 data: `c = (−10⁻⁵, 0)`. -/
def c3c : Fin 2 → Rat := v2 (-1 / 10 ^ 5) 0
/-- C3 data: `r = (1, 1000)`. -/
def c3r : Fin 2 → Rat := v2 1 1000
/-- C3 data: `r̂ = (1/1000, 1)`, the max-norm-1 scaling of `r`. -/
def c3rhat : Fin 2 → Rat := v2 (1 / 1000) 1

/-- C3, a counterexample to the completeness of the toleranced rule (it holds): `r̂` is `r`
scaled to max-norm 1, both recede, `cᵀr < 0` so the program is unbounded from `x = (0, 0)`,
yet `r̂` fails the toleranced rule. -/
theorem c3_incomplete :
    c3rhat = scale (1 / 1000) c3r ∧ Normalized c3rhat ∧
    Recedes c3lo c3hi c3r ∧ Recedes c3lo c3hi c3rhat ∧ dot c3c c3r < 0 ∧
    (∀ M : Rat, ∃ t, 0 ≤ t ∧ Within c3lo c3hi (along (v2 0 0) t c3r) ∧
      dot c3c (along (v2 0 0) t c3r) < M) ∧
    ¬ Passes tau c3lo c3hi c3c c3rhat := by
  have hk : (0 : Rat) ≤ 1 / 1000 ∧ (1 : Rat) / 1000 ≤ 1 := recip_bounds (show (1 : Rat) ≤ 1000 by grind)
  have hrec : ∀ a b : Rat, 0 ≤ a → 0 ≤ b → Recedes c3lo c3hi (v2 a b) := by
    intro a b ha hb j
    rcases fin2 j with rfl | rfl
    · exact ⟨fun _ _ => by rw [v2_zero]; exact ha,
             fun u hu => by rw [c3hi, ob2_zero] at hu; cases hu⟩
    · exact ⟨fun _ _ => by rw [v2_one]; exact hb,
             fun u hu => by rw [c3hi, ob2_one] at hu; cases hu⟩
  have hr : Recedes c3lo c3hi c3r := hrec 1 1000 (by grind) (by grind)
  have hneg : dot c3c c3r < 0 := by unfold c3c c3r; rw [dot_v2]; grind
  have hx0 : Within c3lo c3hi (v2 0 0) := by
    intro j
    rcases fin2 j with rfl | rfl
    · exact ⟨fun l hl => by rw [c3lo, ob2_zero] at hl; cases hl; rw [v2_zero]; grind,
             fun u hu => by rw [c3hi, ob2_zero] at hu; cases hu⟩
    · exact ⟨fun l hl => by rw [c3lo, ob2_one] at hl; cases hl; rw [v2_one]; grind,
             fun u hu => by rw [c3hi, ob2_one] at hu; cases hu⟩
  refine ⟨?_, ⟨?_, ?_⟩, hr, hrec _ _ hk.1 (by grind), hneg,
    unbounded_of_ray hx0 hr hneg, ?_⟩
  · funext j
    rcases fin2 j with rfl | rfl
    · rw [c3rhat, c3r, v2_zero]; simp only [scale]; rw [v2_zero]; grind
    · rw [c3rhat, c3r, v2_one]; simp only [scale]; rw [v2_one]; grind
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [c3rhat, v2_zero]; unfold qabs; grind
    · rw [c3rhat, v2_one]; unfold qabs; grind
  · exact ⟨1, by rw [c3rhat, v2_one]; unfold qabs; grind⟩
  · rintro ⟨_, _, h⟩
    unfold c3c c3rhat tau at h
    rw [dot_v2, absdot_v2, Rat.max_def] at h
    unfold qabs at h
    grind

/-! ## D. The repaired rule: clamping -/

theorem clampAt_recedes (l u : Option Rat) (v : Rat) :
    (l.isSome = true → 0 ≤ clampAt l u v) ∧ (u.isSome = true → clampAt l u v ≤ 0) := by
  cases l <;> cases u <;> simp [clampAt] <;> split <;> grind

theorem clampAt_close (l u : Option Rat) (v τ : Rat) (hτ : 0 ≤ τ)
    (hl : l.isSome = true → -τ ≤ v) (hu : u.isSome = true → v ≤ τ) :
    qabs (clampAt l u v - v) ≤ τ := by
  cases l <;> cases u <;> simp at hl hu <;> unfold clampAt qabs <;> grind

/-- D1. The clamped direction always meets the exact column conditions. -/
theorem clamp_recedes {n : Nat} (lo hi : Fin n → Option Rat) (r : Fin n → Rat) :
    Recedes lo hi (clamp lo hi r) := by
  intro j
  have h := clampAt_recedes (lo j) (hi j) (r j)
  exact ⟨fun l hl => h.1 (by simp [hl]), fun u hu => h.2 (by simp [hu])⟩

/-- D2. A point inside the column bounds and a clamped direction with `cᵀ(clamp r) < 0` give,
for every level `M`, a point inside the column bounds with objective below `M`. -/
theorem unbounded_of_clamp {n : Nat} {lo hi : Fin n → Option Rat} {c x r : Fin n → Rat}
    (hx : Within lo hi x) (hc : dot c (clamp lo hi r) < 0) :
    ∀ M : Rat, ∃ t, 0 ≤ t ∧ Within lo hi (along x t (clamp lo hi r)) ∧
      dot c (along x t (clamp lo hi r)) < M :=
  unbounded_of_ray hx (clamp_recedes lo hi r) hc

/-- D3. If `r` meets the two toleranced column tests of `Passes τ` (with `τ ≥ 0`), clamping
moves each component by at most `τ`. -/
theorem clamp_close {n : Nat} {lo hi : Fin n → Option Rat} {r : Fin n → Rat} {τ : Rat}
    (hτ : 0 ≤ τ)
    (hlo : ∀ j, ∀ l, lo j = some l → -τ ≤ r j)
    (hhi : ∀ j, ∀ u, hi j = some u → r j ≤ τ) :
    ∀ j, qabs (clamp lo hi r j - r j) ≤ τ := by
  intro j
  apply clampAt_close (lo j) (hi j) (r j) τ hτ
  · intro h
    obtain ⟨l, hl⟩ := Option.isSome_iff_exists.1 h
    exact hlo j l hl
  · intro h
    obtain ⟨u, hu⟩ := Option.isSome_iff_exists.1 h
    exact hhi j u hu

/-- D4. Clamping leaves a receding direction unchanged. -/
theorem clamp_of_recedes {n : Nat} {lo hi : Fin n → Option Rat} {r : Fin n → Rat}
    (hr : Recedes lo hi r) : clamp lo hi r = r := by
  funext j
  obtain ⟨h1, h2⟩ := hr j
  simp only [clamp, clampAt]
  cases hlj : lo j <;> cases huj : hi j <;> simp [hlj, huj] at h1 h2 ⊢ <;> grind

/-- D5. The repaired rule refuses C2 (`cᵀ(clamp r) = 0`) and accepts C3
(`clamp r̂ = r̂` and `cᵀr̂ < 0`). -/
theorem d5_examples :
    dot c2c (clamp c2lo c2hi c2r) = 0 ∧
    clamp c3lo c3hi c3rhat = c3rhat ∧ dot c3c c3rhat < 0 := by
  have hc2 : clamp c2lo c2hi c2r = v2 1 0 := by
    have hτ : (0 : Rat) ≤ 1 / 10 ^ 7 ∧ (1 : Rat) / 10 ^ 7 ≤ 1 :=
      recip_bounds (show (1 : Rat) ≤ 10 ^ 7 by grind)
    funext j
    rcases fin2 j with rfl | rfl
    · simp only [clamp]
      rw [c2lo, c2hi, c2r, ob2_zero, ob2_zero, v2_zero, v2_zero]
      unfold clampAt; simp
    · simp only [clamp]
      rw [c2lo, c2hi, c2r, ob2_one, ob2_one, v2_one, v2_one]
      unfold clampAt; simp only [Option.isSome_some, Option.isSome_none]
      grind
  have hrec : Recedes c3lo c3hi c3rhat := (c3_incomplete).2.2.2.1
  refine ⟨?_, clamp_of_recedes hrec, ?_⟩
  · rw [hc2]; unfold c2c; rw [dot_v2]; grind
  · unfold c3c c3rhat; rw [dot_v2]; grind

/-! ## E. The row test of §4.1 -/

/-- `RowPasses τ a rl ru r`, the toleranced row test of §4.1, with
`s = max(1, Σ_j |a_j·r_j|)`: where the row has a lower bound, `aᵀr ≥ −τ·s`; where it has an
upper bound, `aᵀr ≤ τ·s`. -/
def RowPasses {n : Nat} (τ : Rat) (a : Fin n → Rat) (rl ru : Option Rat) (r : Fin n → Rat) :
    Prop :=
  (∀ l, rl = some l → -τ * max 1 (absdot a r) ≤ dot a r) ∧
  (∀ u, ru = some u → dot a r ≤ τ * max 1 (absdot a r))

/-- `PassesAll τ lo hi A rl ru c r`, the whole rule of §4.1: the column and objective tests
(`Passes`) and the row test for every row of `A`. -/
def PassesAll {n m : Nat} (τ : Rat) (lo hi : Fin n → Option Rat) (A : Fin m → Fin n → Rat)
    (rl ru : Fin m → Option Rat) (c r : Fin n → Rat) : Prop :=
  Passes τ lo hi c r ∧ ∀ i, RowPasses τ (A i) (rl i) (ru i) r

/-- E0. With tolerance `0`, the toleranced row test is exactly the exact row condition. -/
theorem rowPasses_zero_iff {n : Nat} (a : Fin n → Rat) (rl ru : Option Rat)
    (r : Fin n → Rat) : RowPasses 0 a rl ru r ↔ RowRecedes a rl ru r := by
  have h1 : -(0 : Rat) * max 1 (absdot a r) = 0 := by grind
  have h2 : (0 : Rat) * max 1 (absdot a r) = 0 := by grind
  unfold RowPasses RowRecedes
  rw [h1, h2]

/-- E1 data: both columns have lower bound 0. -/
def e1lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- E1 data: no upper bounds. -/
def e1hi : Fin 2 → Option Rat := ob2 none none
/-- E1 data: the row coefficients `a = (−5·10⁻⁸, 1)`. -/
def e1a : Fin 2 → Rat := v2 (-5 / 10 ^ 8) 1
/-- E1 data: the one-row matrix `(a)`. -/
def e1A : Fin 1 → Fin 2 → Rat := fun _ => e1a
/-- E1 data: the row's lower bound 0 (the row reads `y ≥ 5·10⁻⁸·x`). -/
def e1rl : Fin 1 → Option Rat := fun _ => some 0
/-- E1 data: the row has no upper bound. -/
def e1ru : Fin 1 → Option Rat := fun _ => none
/-- E1 data: `c = (−1, 10⁸)`. -/
def e1c : Fin 2 → Rat := v2 (-1) (10 ^ 8)
/-- E1 data: `r = (1, 0)`. -/
def e1r : Fin 2 → Rat := v2 1 0

/-- E1, a counterexample to the soundness of the whole rule of §4.1 through the row tolerance
(it holds): `r` has max-norm 1, meets the column conditions exactly (so clamping leaves it
unchanged), passes every test of §4.1, yet violates the row's exact condition; and the
objective is bounded below by 0 on the feasible set (value 0 at `(0, 0)`), so the program is
not unbounded. -/
theorem e1_row_unsound :
    Normalized e1r ∧ Recedes e1lo e1hi e1r ∧ clamp e1lo e1hi e1r = e1r ∧
    PassesAll tau e1lo e1hi e1A e1rl e1ru e1c e1r ∧
    ¬ RowRecedes e1a (some 0) none e1r ∧
    (∀ x, Feasible e1lo e1hi e1A e1rl e1ru x → 0 ≤ dot e1c x) ∧
    Feasible e1lo e1hi e1A e1rl e1ru (v2 0 0) ∧ dot e1c (v2 0 0) = 0 := by
  have hτ : (0 : Rat) ≤ 1 / 10 ^ 7 ∧ (1 : Rat) / 10 ^ 7 ≤ 1 :=
    recip_bounds (show (1 : Rat) ≤ 10 ^ 7 by grind)
  have h8 : (0 : Rat) ≤ 1 / 10 ^ 8 ∧ (1 : Rat) / 10 ^ 8 ≤ 1 :=
    recip_bounds (show (1 : Rat) ≤ 10 ^ 8 by grind)
  have hcols : ∀ x : Fin 2 → Rat, 0 ≤ x 0 → 0 ≤ x 1 → Within e1lo e1hi x := by
    intro x h0 h1 j
    rcases fin2 j with rfl | rfl
    · exact ⟨fun l hl => (by rw [e1lo, ob2_zero] at hl; cases hl; exact h0),
             fun u hu => (by rw [e1hi, ob2_zero] at hu; cases hu)⟩
    · exact ⟨fun l hl => (by rw [e1lo, ob2_one] at hl; cases hl; exact h1),
             fun u hu => (by rw [e1hi, ob2_one] at hu; cases hu)⟩
  have hrec : Recedes e1lo e1hi e1r := by
    intro j
    rcases fin2 j with rfl | rfl
    · exact ⟨fun _ _ => (by rw [e1r, v2_zero]; grind),
             fun u hu => (by rw [e1hi, ob2_zero] at hu; cases hu)⟩
    · exact ⟨fun _ _ => (by rw [e1r, v2_one]; grind),
             fun u hu => (by rw [e1hi, ob2_one] at hu; cases hu)⟩
  refine ⟨⟨?_, ?_⟩, hrec, clamp_of_recedes hrec, ⟨⟨?_, ?_, ?_⟩, ?_⟩, ?_, ?_, ?_, ?_⟩
  -- Normalized
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [e1r, v2_zero]; unfold qabs; grind
    · rw [e1r, v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [e1r, v2_zero]; unfold qabs; grind⟩
  -- Passes: lower-bound columns
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [e1r, v2_zero, tau]; grind
    · rw [e1r, v2_one, tau]; grind
  -- Passes: upper-bound columns (none)
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [e1hi, ob2_zero] at hu; cases hu
    · rw [e1hi, ob2_one] at hu; cases hu
  -- Passes: objective
  · unfold e1c e1r tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- every row passes
  · intro i
    refine ⟨fun l _ => ?_, fun u hu => by simp [e1ru] at hu⟩
    show -tau * max 1 (absdot e1a e1r) ≤ dot e1a e1r
    unfold e1a e1r tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row's exact condition fails
  · intro h
    have := h.1 0 rfl
    unfold e1a e1r at this
    rw [dot_v2] at this
    grind
  -- bounded below on the feasible set
  · intro x hx
    have h0 := (hx.1 0).1 0 (by rw [e1lo, ob2_zero])
    have hrow := (hx.2 0).1 0 rfl
    have hrow' : 0 ≤ -5 / 10 ^ 8 * x 0 + 1 * x 1 := by
      have : dot (e1A 0) x = -5 / 10 ^ 8 * x 0 + 1 * x 1 := by
        unfold e1A e1a dot; rw [sumN_two, v2_zero, v2_one]
      rw [← this]; exact hrow
    have hm := Rat.mul_nonneg (show (0 : Rat) ≤ 10 ^ 8 by grind) hrow'
    unfold dot e1c; rw [sumN_two, v2_zero, v2_one]
    grind
  -- (0, 0) is feasible
  · refine ⟨hcols _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩
    refine ⟨fun l hl => ?_, fun u hu => by simp [e1ru] at hu⟩
    simp only [e1rl] at hl; cases hl
    show (0 : Rat) ≤ dot e1a (v2 0 0)
    unfold e1a; rw [dot_v2]; grind
  -- objective 0 at (0, 0)
  · unfold e1c; rw [dot_v2]; grind

/-! ## F. Rows: what the row test of §4.1 does in general -/

/-- Helper: the scale `max(1, s)` of the toleranced tests is at least `1`. -/
theorem one_le_max_one (s : Rat) : 1 ≤ max 1 s := by
  rw [Rat.max_def]; split <;> grind

/-- F1. Scaling by `k > 0` does not change whether a direction meets a row's exact
conditions. -/
theorem rowRecedes_scale_iff {n : Nat} {a r : Fin n → Rat} {rl ru : Option Rat} {k : Rat}
    (hk : 0 < k) : RowRecedes a rl ru (scale k r) ↔ RowRecedes a rl ru r := by
  unfold RowRecedes
  rw [dot_scale]
  constructor
  · rintro ⟨h1, h2⟩
    exact ⟨fun l hl => (mul_nonneg_iff_of_pos hk).1 (h1 l hl),
           fun u hu => (mul_nonpos_iff_of_pos hk).1 (h2 u hu)⟩
  · rintro ⟨h1, h2⟩
    exact ⟨fun l hl => (mul_nonneg_iff_of_pos hk).2 (h1 l hl),
           fun u hu => (mul_nonpos_iff_of_pos hk).2 (h2 u hu)⟩

/-- F2a. If the row has a lower bound, holds at `x`, and `aᵀr < 0`, some step `t ≥ 0`
along `r` breaks the row. -/
theorem row_leaves_of_lower {n : Nat} {a x r : Fin n → Rat} {rl ru : Option Rat} {l : Rat}
    (hl : rl = some l) (hx : RowHolds a rl ru x) (hr : dot a r < 0) :
    ∃ t, 0 ≤ t ∧ ¬ RowHolds a rl ru (along x t r) := by
  have hxl := hx.1 l hl
  obtain ⟨t, ht, htr⟩ := exists_step hr (dot a x - l + 1) (by grind)
  refine ⟨t, ht, fun hw => ?_⟩
  have := hw.1 l hl
  rw [dot_along] at this
  grind

/-- F2b. If the row has an upper bound, holds at `x`, and `aᵀr > 0`, some step `t ≥ 0`
along `r` breaks the row. -/
theorem row_leaves_of_upper {n : Nat} {a x r : Fin n → Rat} {rl ru : Option Rat} {u : Rat}
    (hu : ru = some u) (hx : RowHolds a rl ru x) (hr : 0 < dot a r) :
    ∃ t, 0 ≤ t ∧ ¬ RowHolds a rl ru (along x t r) := by
  have hxu := hx.2 u hu
  obtain ⟨t, ht, htr⟩ := exists_step (show -dot a r < 0 by grind) (u - dot a x + 1) (by grind)
  refine ⟨t, ht, fun hw => ?_⟩
  have := hw.2 u hu
  rw [dot_along] at this
  grind

/-- F3. For `τ ≥ 0`, the toleranced row test never refuses a direction that meets the row's
exact conditions. -/
theorem rowPasses_of_rowRecedes {n : Nat} {τ : Rat} {a r : Fin n → Rat} {rl ru : Option Rat}
    (hτ : 0 ≤ τ) (h : RowRecedes a rl ru r) : RowPasses τ a rl ru r := by
  have hm := one_le_max_one (absdot a r)
  have hp := Rat.mul_nonneg hτ (show 0 ≤ max 1 (absdot a r) by grind)
  exact ⟨fun l hl => by have := h.1 l hl; grind, fun u hu => by have := h.2 u hu; grind⟩

/-- F4a. For `τ ≥ 0`, if the lower-bound row test fails (`aᵀr < −τ·max(1, Σ|a_j r_j|)`),
then `aᵀr < −τ`: the excess is beyond the tolerance. -/
theorem row_excess_lower {n : Nat} {τ : Rat} {a r : Fin n → Rat} (hτ : 0 ≤ τ)
    (h : dot a r < -τ * max 1 (absdot a r)) : τ < -(dot a r) := by
  have hm := one_le_max_one (absdot a r)
  have hp := Rat.mul_nonneg hτ (show 0 ≤ max 1 (absdot a r) - 1 by grind)
  grind

/-- F4b. For `τ ≥ 0`, if the upper-bound row test fails (`τ·max(1, Σ|a_j r_j|) < aᵀr`),
then `τ < aᵀr`: the excess is beyond the tolerance. -/
theorem row_excess_upper {n : Nat} {τ : Rat} {a r : Fin n → Rat} (hτ : 0 ≤ τ)
    (h : τ * max 1 (absdot a r) < dot a r) : τ < dot a r := by
  have hm := one_le_max_one (absdot a r)
  have hp := Rat.mul_nonneg hτ (show 0 ≤ max 1 (absdot a r) - 1 by grind)
  grind

/-! ## G. The test of step STB-01.2: min −x − y, x − y ≤ 1, x, y ≥ 0 -/

/-- G data: both columns have lower bound 0. -/
def glo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- G data: no upper bounds. -/
def ghi : Fin 2 → Option Rat := ob2 none none
/-- G data: the row `x − y`. -/
def ga : Fin 2 → Rat := v2 1 (-1)
/-- G data: the one-row matrix `(x − y)`. -/
def gA : Fin 1 → Fin 2 → Rat := fun _ => ga
/-- G data, inequality form `x − y ≤ 1`: no lower row bound. -/
def grl : Fin 1 → Option Rat := fun _ => none
/-- G data, inequality form `x − y ≤ 1`: upper row bound 1. -/
def gru : Fin 1 → Option Rat := fun _ => some 1
/-- G data, equality form `x − y = 1`: lower row bound 1. -/
def gel : Fin 1 → Option Rat := fun _ => some 1
/-- G data, equality form `x − y = 1`: upper row bound 1. -/
def geu : Fin 1 → Option Rat := fun _ => some 1
/-- G data: the objective `min −x − y`. -/
def gc : Fin 2 → Rat := v2 (-1) (-1)

/-- Helper: `(a, b)ᵀr = a·r₀ + b·r₁` for any two-entry `r`. -/
theorem dot_v2_left (a b : Rat) (r : Fin 2 → Rat) : dot (v2 a b) r = a * r 0 + b * r 1 := by
  unfold dot; rw [sumN_two]; rfl

/-- Helper: `Σ_j |(a, b)_j·r_j| = |a·r₀| + |b·r₁|` for any two-entry `r`. -/
theorem absdot_v2_left (a b : Rat) (r : Fin 2 → Rat) :
    absdot (v2 a b) r = qabs (a * r 0) + qabs (b * r 1) := by
  unfold absdot; rw [sumN_two]; rfl

/-- Helper: a two-entry direction with both entries `≥ 0` meets the column conditions of G. -/
theorem g_recedes (r : Fin 2 → Rat) (h0 : 0 ≤ r 0) (h1 : 0 ≤ r 1) : Recedes glo ghi r := by
  intro j
  rcases fin2 j with rfl | rfl
  · exact ⟨fun _ _ => h0, fun u hu => by rw [ghi, ob2_zero] at hu; cases hu⟩
  · exact ⟨fun _ _ => h1, fun u hu => by rw [ghi, ob2_one] at hu; cases hu⟩

/-- Helper: a two-entry point with both entries `≥ 0` is inside the column bounds of G. -/
theorem g_within (x : Fin 2 → Rat) (h0 : 0 ≤ x 0) (h1 : 0 ≤ x 1) : Within glo ghi x := by
  intro j
  rcases fin2 j with rfl | rfl
  · exact ⟨fun l hl => by rw [glo, ob2_zero] at hl; cases hl; exact h0,
           fun u hu => by rw [ghi, ob2_zero] at hu; cases hu⟩
  · exact ⟨fun l hl => by rw [glo, ob2_one] at hl; cases hl; exact h1,
           fun u hu => by rw [ghi, ob2_one] at hu; cases hu⟩

/-- G1. The diagonal `r = (1, 1)` meets the exact column and row conditions (`aᵀr = 0`), has
`cᵀr = −2`, passes the whole toleranced rule, and the program is unbounded: for every level
`M` there is a feasible point with objective below `M`. -/
theorem g1_diagonal_ray :
    Recedes glo ghi (v2 1 1) ∧ RowRecedes ga none (some 1) (v2 1 1) ∧
    dot ga (v2 1 1) = 0 ∧ dot gc (v2 1 1) = -2 ∧
    PassesAll tau glo ghi gA grl gru gc (v2 1 1) ∧
    ∀ M : Rat, ∃ x, Feasible glo ghi gA grl gru x ∧ dot gc x < M := by
  have hτ : (0 : Rat) ≤ 1 / 10 ^ 7 ∧ (1 : Rat) / 10 ^ 7 ≤ 1 :=
    recip_bounds (show (1 : Rat) ≤ 10 ^ 7 by grind)
  have htau : 0 ≤ tau := hτ.1
  have hrec : Recedes glo ghi (v2 1 1) :=
    g_recedes _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind)
  have hdot : dot ga (v2 1 1) = 0 := by unfold ga; rw [dot_v2]; grind
  have hrr : RowRecedes ga none (some 1) (v2 1 1) :=
    ⟨fun l hl => (by cases hl), fun u _ => (by rw [hdot]; grind)⟩
  have hc : dot gc (v2 1 1) = -2 := by unfold gc; rw [dot_v2]; grind
  have hx0 : Feasible glo ghi gA grl gru (v2 0 0) := by
    refine ⟨g_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩
    refine ⟨fun l hl => by simp [grl] at hl, fun u hu => ?_⟩
    simp only [gru] at hu; cases hu
    show dot ga (v2 0 0) ≤ 1
    unfold ga; rw [dot_v2]; grind
  refine ⟨hrec, hrr, hdot, hc, ⟨⟨?_, ?_, ?_⟩, fun _ => rowPasses_of_rowRecedes htau hrr⟩,
    fun M => ?_⟩
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [ghi, ob2_zero] at hu; cases hu
    · rw [ghi, ob2_one] at hu; cases hu
  · unfold gc tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  · obtain ⟨t, _, hf, hlt⟩ := unbounded_of_ray_rows hx0 hrec (fun _ => hrr)
      (show dot gc (v2 1 1) < 0 by rw [hc]; grind) M
    exact ⟨_, hf, hlt⟩

/-- G2. The direction `r = (1, 0)` has max-norm 1, meets the column conditions, has
`cᵀr = −1` and passes the column and objective tests; but `aᵀr = 1`, so it fails the row's
exact condition and the toleranced row test, and from every feasible point some step
`t ≥ 0` along it leaves the feasible set. -/
theorem g2_row_stops :
    Normalized (v2 1 0) ∧ Recedes glo ghi (v2 1 0) ∧ dot gc (v2 1 0) = -1 ∧
    Passes tau glo ghi gc (v2 1 0) ∧
    dot ga (v2 1 0) = 1 ∧ ¬ RowRecedes ga none (some 1) (v2 1 0) ∧
    ¬ RowPasses tau ga none (some 1) (v2 1 0) ∧
    ∀ x, Feasible glo ghi gA grl gru x →
      ∃ t, 0 ≤ t ∧ ¬ Feasible glo ghi gA grl gru (along x t (v2 1 0)) := by
  have hτ : (0 : Rat) ≤ 1 / 10 ^ 7 ∧ (1 : Rat) / 10 ^ 7 ≤ 1 :=
    recip_bounds (show (1 : Rat) ≤ 10 ^ 7 by grind)
  have hdot : dot ga (v2 1 0) = 1 := by unfold ga; rw [dot_v2]; grind
  refine ⟨⟨?_, ?_⟩, g_recedes _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), ?_,
    ⟨?_, ?_, ?_⟩, hdot, ?_, ?_, ?_⟩
  -- Normalized
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [v2_zero]; unfold qabs; grind⟩
  -- objective value
  · unfold gc; rw [dot_v2]; grind
  -- Passes: lower-bound columns
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  -- Passes: upper-bound columns (none)
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [ghi, ob2_zero] at hu; cases hu
    · rw [ghi, ob2_one] at hu; cases hu
  -- Passes: objective
  · unfold gc tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row's exact condition fails
  · intro h
    have := h.2 1 rfl
    grind
  -- the toleranced row test fails
  · intro h
    have := h.2 1 rfl
    unfold ga tau at this
    rw [dot_v2, absdot_v2, Rat.max_def] at this
    unfold qabs at this
    grind
  -- every feasible point leaves the feasible set along r
  · intro x hx
    obtain ⟨t, ht, hnot⟩ := row_leaves_of_upper (a := gA 0) (rl := grl 0) (ru := gru 0)
      (u := 1) rfl (hx.2 0) (show 0 < dot ga (v2 1 0) by rw [hdot]; grind)
    exact ⟨t, ht, fun hf => hnot (hf.2 0)⟩

/-- G3. With the row as the equality `x − y = 1`, the directions that meet the exact column
and row conditions and have `cᵀr < 0` are exactly the positive multiples of `(1, 1)`. -/
theorem g3_equality_rays :
    ∀ r : Fin 2 → Rat,
      (Recedes glo ghi r ∧ RowRecedes ga (some 1) (some 1) r ∧ dot gc r < 0) ↔
      ∃ k : Rat, 0 < k ∧ r = scale k (v2 1 1) := by
  intro r
  constructor
  · rintro ⟨hrec, hrow, hc⟩
    have h0 := (hrec 0).1 0 (by rw [glo, ob2_zero])
    have h1 := (hrec 1).1 0 (by rw [glo, ob2_one])
    have hl := hrow.1 1 rfl
    have hu := hrow.2 1 rfl
    unfold ga at hl hu
    rw [dot_v2_left] at hl hu
    unfold gc at hc
    rw [dot_v2_left] at hc
    refine ⟨r 0, by grind, ?_⟩
    funext j
    rcases fin2 j with rfl | rfl
    · simp only [scale]; rw [v2_zero]; grind
    · simp only [scale]; rw [v2_one]; grind
  · rintro ⟨k, hk, rfl⟩
    have e0 : scale k (v2 1 1) 0 = k := by simp only [scale]; rw [v2_zero]; grind
    have e1 : scale k (v2 1 1) 1 = k := by simp only [scale]; rw [v2_one]; grind
    refine ⟨g_recedes _ (by rw [e0]; grind) (by rw [e1]; grind),
      ⟨fun l _ => ?_, fun u _ => ?_⟩, ?_⟩
    · unfold ga; rw [dot_v2_left, e0, e1]; grind
    · unfold ga; rw [dot_v2_left, e0, e1]; grind
    · unfold gc; rw [dot_v2_left, e0, e1]; grind

/-- G4. For `τ ≥ 0` and a max-norm-1 direction `r`, if `r` passes the toleranced row test of
the equality `x − y = 1`, then `|r₀ − r₁| ≤ 2τ`: the tolerance lets through only directions
within `2τ` of the diagonal. -/
theorem g4_equality_within_tolerance :
    ∀ (τ : Rat) (r : Fin 2 → Rat), 0 ≤ τ → Normalized r →
      RowPasses τ ga (some 1) (some 1) r → qabs (r 0 - r 1) ≤ 2 * τ := by
  intro τ r hτ hn hp
  have h0 := hn.1 0
  have h1 := hn.1 1
  have hl := hp.1 1 rfl
  have hu := hp.2 1 rfl
  have hs : max 1 (absdot ga r) ≤ 2 := by
    unfold ga; rw [absdot_v2_left, Rat.max_def]
    unfold qabs at *
    split <;> grind
  generalize max 1 (absdot ga r) = s at hl hu hs
  have hm := Rat.mul_nonneg hτ (show 0 ≤ 2 - s by grind)
  unfold ga at hl hu
  rw [dot_v2_left] at hl hu
  unfold qabs
  grind

/-- G5. With the row as the equality `x − y = 1`, the direction `r = (1, 1 − 10⁻⁸)` has
max-norm 1 and passes the whole toleranced rule, yet it violates the row's exact condition
and is not a multiple of `(1, 1)`. -/
theorem g5_near_diagonal_passes :
    Normalized (v2 1 (1 - 1 / 10 ^ 8)) ∧
    PassesAll tau glo ghi gA gel geu gc (v2 1 (1 - 1 / 10 ^ 8)) ∧
    ¬ RowRecedes ga (some 1) (some 1) (v2 1 (1 - 1 / 10 ^ 8)) ∧
    ¬ ∃ k : Rat, v2 1 (1 - 1 / 10 ^ 8) = scale k (v2 1 1) := by
  have h8 : (0 : Rat) ≤ 1 / 10 ^ 8 ∧ (1 : Rat) / 10 ^ 8 ≤ 1 :=
    recip_bounds (show (1 : Rat) ≤ 10 ^ 8 by grind)
  have h8pos : (0 : Rat) < 1 / 10 ^ 8 := by
    apply Classical.byContradiction; intro h
    have hc : 1 / (10 : Rat) ^ 8 * 10 ^ 8 = 1 := Rat.div_mul_cancel (by grind)
    have : (1 : Rat) / 10 ^ 8 = 0 := by grind
    rw [this] at hc; grind
  refine ⟨⟨?_, ?_⟩, ⟨⟨?_, ?_, ?_⟩, fun _ => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩, ?_, ?_⟩
  -- Normalized
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [v2_zero]; unfold qabs; grind⟩
  -- Passes: lower-bound columns
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  -- Passes: upper-bound columns (none)
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [ghi, ob2_zero] at hu; cases hu
    · rw [ghi, ob2_one] at hu; cases hu
  -- Passes: objective
  · unfold gc tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row test, lower bound
  · show -tau * max 1 (absdot ga (v2 1 (1 - 1 / 10 ^ 8))) ≤ dot ga (v2 1 (1 - 1 / 10 ^ 8))
    unfold ga tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row test, upper bound
  · show dot ga (v2 1 (1 - 1 / 10 ^ 8)) ≤ tau * max 1 (absdot ga (v2 1 (1 - 1 / 10 ^ 8)))
    unfold ga tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row's exact condition fails
  · intro h
    have := h.2 1 rfl
    unfold ga at this
    rw [dot_v2] at this
    grind
  -- not a multiple of (1, 1)
  · rintro ⟨k, hk⟩
    have a0 := congrFun hk 0
    have a1 := congrFun hk 1
    simp only [scale] at a0 a1
    rw [v2_zero, v2_zero] at a0
    rw [v2_one, v2_one] at a1
    grind

/-! ## H. Scaling: the exact certificate is the same in both spaces, the toleranced rule is not

The engine solves a scaled copy: positive column factors `s_j`, positive row factors `ρ_i`,
`x' = x / s`, `a'_ij = ρ_i · a_ij · s_j`, `c'_j = c_j · s_j`, column bounds `b_j / s_j`, row
bounds `ρ_i · b_i`.  A direction `r'` of the scaled problem stands for `r = s · r'` (entrywise)
in the given problem. -/

/-- `unscale s r'`: the direction of the given problem that `r'` of the scaled one stands for,
`r_j = s_j · r'_j`. -/
def unscale {n : Nat} (s r' : Fin n → Rat) : Fin n → Rat := fun j => s j * r' j

/-- Column bounds of the scaled problem: `b_j / s_j` where a bound is present. -/
def scaleBounds {n : Nat} (s : Fin n → Rat) (b : Fin n → Option Rat) : Fin n → Option Rat :=
  fun j => (b j).map (fun v => v / s j)

/-- Costs of the scaled problem: `c'_j = c_j · s_j`. -/
def scaleCost {n : Nat} (s c : Fin n → Rat) : Fin n → Rat := fun j => c j * s j

/-- A row of the scaled problem: `a'_j = ρ · a_j · s_j`. -/
def scaleRow {n : Nat} (ρ : Rat) (s a : Fin n → Rat) : Fin n → Rat := fun j => ρ * a j * s j

/-- A row bound of the scaled problem: `ρ · b` where present. -/
def scaleRowBound (ρ : Rat) (b : Option Rat) : Option Rat := b.map (fun v => ρ * v)

/-- `ExactRay lo hi A rl ru c r`: the exact certificate's conditions on a direction: the column
conditions, every row's conditions, and a falling objective. -/
def ExactRay {n m : Nat} (lo hi : Fin n → Option Rat) (A : Fin m → Fin n → Rat)
    (rl ru : Fin m → Option Rat) (c r : Fin n → Rat) : Prop :=
  Recedes lo hi r ∧ (∀ i, RowRecedes (A i) (rl i) (ru i) r) ∧ dot c r < 0

/-- Helper: for `s > 0`, `l / s ≤ x ↔ l ≤ s·x`. -/
theorem div_le_iff_of_pos {s l x : Rat} (hs : 0 < s) : l / s ≤ x ↔ l ≤ s * x := by
  have hc : l / s * s = l := Rat.div_mul_cancel (by grind)
  have key := mul_nonneg_iff_of_pos (a := x - l / s) hs
  have e : s * (x - l / s) = s * x - l := by grind
  rw [e] at key
  constructor
  · intro h; have := key.2 (by grind); grind
  · intro h; have := key.1 (by grind); grind

/-- Helper: for `s > 0`, `x ≤ u / s ↔ s·x ≤ u`. -/
theorem le_div_iff_of_pos {s u x : Rat} (hs : 0 < s) : x ≤ u / s ↔ s * x ≤ u := by
  have hc : u / s * s = u := Rat.div_mul_cancel (by grind)
  have key := mul_nonneg_iff_of_pos (a := u / s - x) hs
  have e : s * (u / s - x) = u - s * x := by grind
  rw [e] at key
  constructor
  · intro h; have := key.2 (by grind); grind
  · intro h; have := key.1 (by grind); grind

/-- H1. The column conditions of the scaled problem hold for `r'` exactly when the column
conditions of the given problem hold for `s · r'`. -/
theorem recedes_unscale_iff {n : Nat} {lo hi : Fin n → Option Rat} {s r' : Fin n → Rat}
    (hs : ∀ j, 0 < s j) :
    Recedes (scaleBounds s lo) (scaleBounds s hi) r' ↔ Recedes lo hi (unscale s r') := by
  constructor
  · intro h j
    obtain ⟨h1, h2⟩ := h j
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · exact (mul_nonneg_iff_of_pos (hs j)).2 (h1 (l / s j) (by simp [scaleBounds, hl]))
    · exact (mul_nonpos_iff_of_pos (hs j)).2 (h2 (u / s j) (by simp [scaleBounds, hu]))
  · intro h j
    obtain ⟨h1, h2⟩ := h j
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · cases hlj : lo j with
      | none => simp [scaleBounds, hlj] at hl
      | some l0 => exact (mul_nonneg_iff_of_pos (hs j)).1 (h1 l0 hlj)
    · cases huj : hi j with
      | none => simp [scaleBounds, huj] at hu
      | some u0 => exact (mul_nonpos_iff_of_pos (hs j)).1 (h2 u0 huj)

/-- H2. The scaled objective at `r'` is the given objective at `s · r'`. -/
theorem dot_scaleCost {n : Nat} (s c r' : Fin n → Rat) :
    dot (scaleCost s c) r' = dot c (unscale s r') := by
  unfold dot scaleCost unscale
  congr 1
  funext j
  grind

/-- H3. A scaled row at `r'` is `ρ` times the given row at `s · r'`. -/
theorem dot_scaleRow {n : Nat} (ρ : Rat) (s a r' : Fin n → Rat) :
    dot (scaleRow ρ s a) r' = ρ * dot a (unscale s r') := by
  unfold dot scaleRow unscale
  rw [← sumN_mul]
  congr 1
  funext j
  grind

/-- H4. A scaled row's exact conditions hold for `r'` exactly when the given row's exact
conditions hold for `s · r'` (`ρ > 0`). -/
theorem rowRecedes_unscale_iff {n : Nat} {ρ : Rat} {s a r' : Fin n → Rat} {rl ru : Option Rat}
    (hρ : 0 < ρ) :
    RowRecedes (scaleRow ρ s a) (scaleRowBound ρ rl) (scaleRowBound ρ ru) r' ↔
      RowRecedes a rl ru (unscale s r') := by
  unfold RowRecedes
  rw [dot_scaleRow]
  constructor
  · rintro ⟨h1, h2⟩
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · exact (mul_nonneg_iff_of_pos hρ).1 (h1 (ρ * l) (by simp [scaleRowBound, hl]))
    · exact (mul_nonpos_iff_of_pos hρ).1 (h2 (ρ * u) (by simp [scaleRowBound, hu]))
  · rintro ⟨h1, h2⟩
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · cases hrl : rl with
      | none => simp [scaleRowBound, hrl] at hl
      | some l0 => exact (mul_nonneg_iff_of_pos hρ).2 (h1 l0 hrl)
    · cases hru : ru with
      | none => simp [scaleRowBound, hru] at hu
      | some u0 => exact (mul_nonpos_iff_of_pos hρ).2 (h2 u0 hru)

/-- H5. The exact certificate is the same in both spaces: `r'` is an exact ray of the scaled
problem exactly when `s · r'` is an exact ray of the given problem. -/
theorem exactRay_unscale_iff {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c s r' : Fin n → Rat}
    {ρ : Fin m → Rat} (hs : ∀ j, 0 < s j) (hρ : ∀ i, 0 < ρ i) :
    ExactRay (scaleBounds s lo) (scaleBounds s hi) (fun i => scaleRow (ρ i) s (A i))
      (fun i => scaleRowBound (ρ i) (rl i)) (fun i => scaleRowBound (ρ i) (ru i))
      (scaleCost s c) r'
    ↔ ExactRay lo hi A rl ru c (unscale s r') := by
  unfold ExactRay
  rw [recedes_unscale_iff hs, dot_scaleCost]
  constructor
  · rintro ⟨h1, h2, h3⟩
    exact ⟨h1, fun i => (rowRecedes_unscale_iff (hρ i)).1 (h2 i), h3⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨h1, fun i => (rowRecedes_unscale_iff (hρ i)).2 (h2 i), h3⟩

/-- H6. The feasible point transfers as well: `x'` is inside the scaled column bounds exactly
when `s · x'` is inside the given ones. -/
theorem within_unscale_iff {n : Nat} {lo hi : Fin n → Option Rat} {s x' : Fin n → Rat}
    (hs : ∀ j, 0 < s j) :
    Within (scaleBounds s lo) (scaleBounds s hi) x' ↔ Within lo hi (unscale s x') := by
  constructor
  · intro h j
    obtain ⟨h1, h2⟩ := h j
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · exact (div_le_iff_of_pos (hs j)).1 (h1 (l / s j) (by simp [scaleBounds, hl]))
    · exact (le_div_iff_of_pos (hs j)).1 (h2 (u / s j) (by simp [scaleBounds, hu]))
  · intro h j
    obtain ⟨h1, h2⟩ := h j
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · cases hlj : lo j with
      | none => simp [scaleBounds, hlj] at hl
      | some l0 =>
        simp [scaleBounds, hlj] at hl
        subst hl
        exact (div_le_iff_of_pos (hs j)).2 (h1 l0 hlj)
    · cases huj : hi j with
      | none => simp [scaleBounds, huj] at hu
      | some u0 =>
        simp [scaleBounds, huj] at hu
        subst hu
        exact (le_div_iff_of_pos (hs j)).2 (h2 u0 huj)

/-- Helper: `unscale` on two entries. -/
theorem unscale_v2 (a b c d : Rat) : unscale (v2 a b) (v2 c d) = v2 (a * c) (b * d) := by
  funext j; rcases fin2 j with rfl | rfl <;> rfl

/-- Helper: `scaleCost` on two entries. -/
theorem scaleCost_v2 (a b c d : Rat) : scaleCost (v2 a b) (v2 c d) = v2 (c * a) (d * b) := by
  funext j; rcases fin2 j with rfl | rfl <;> rfl

/-- Helper: `scale` on two entries. -/
theorem scale_v2 (k a b : Rat) : scale k (v2 a b) = v2 (k * a) (k * b) := by
  funext j; rcases fin2 j with rfl | rfl <;> rfl

/-- Helper: `scaleBounds` on two entries. -/
theorem scaleBounds_v2 (a b : Rat) (x y : Option Rat) :
    scaleBounds (v2 a b) (ob2 x y) = ob2 (x.map (fun v => v / a)) (y.map (fun v => v / b)) := by
  funext j; rcases fin2 j with rfl | rfl <;> rfl

/-- H7 data: column 0 with lower bound 0, column 1 free. -/
def h7lo : Fin 2 → Option Rat := ob2 (some 0) none
/-- H7 data: no upper bounds. -/
def h7hi : Fin 2 → Option Rat := ob2 none none
/-- H7 data: `c = (0, −1)`. -/
def h7c : Fin 2 → Rat := v2 0 (-1)

/-- H7 (a). With `s = (10⁹, 1)`, the max-norm-1 direction `r' = (−10⁻⁸, 1)` passes the
toleranced rule in the scaled space, but its unscaled direction `(−10, 1)`, rescaled to
max-norm 1 as `(−1, 1/10)`, fails it on the given problem. -/
theorem h7a_passes_scaled_fails_given :
    (∀ j, 0 < v2 (10 ^ 9) 1 j) ∧ Normalized (v2 (-1 / 10 ^ 8) 1) ∧
    Passes tau (scaleBounds (v2 (10 ^ 9) 1) h7lo) (scaleBounds (v2 (10 ^ 9) 1) h7hi)
      (scaleCost (v2 (10 ^ 9) 1) h7c) (v2 (-1 / 10 ^ 8) 1) ∧
    unscale (v2 (10 ^ 9) 1) (v2 (-1 / 10 ^ 8) 1) = v2 (-10) 1 ∧
    scale (1 / 10) (unscale (v2 (10 ^ 9) 1) (v2 (-1 / 10 ^ 8) 1)) = v2 (-1) (1 / 10) ∧
    Normalized (v2 (-1) (1 / 10)) ∧
    ¬ Passes tau h7lo h7hi h7c (v2 (-1) (1 / 10)) := by
  refine ⟨?_, ⟨?_, ?_⟩, ⟨?_, ?_, ?_⟩, ?_, ?_, ⟨?_, ?_⟩, ?_⟩
  -- s > 0
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; grind
    · rw [v2_one]; grind
  -- Normalized r'
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨1, by rw [v2_one]; unfold qabs; grind⟩
  -- Passes (scaled): lower-bound columns
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [h7lo, scaleBounds_v2, ob2_one] at hl; cases hl
  -- Passes (scaled): upper-bound columns (none)
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [h7hi, scaleBounds_v2, ob2_zero] at hu; cases hu
    · rw [h7hi, scaleBounds_v2, ob2_one] at hu; cases hu
  -- Passes (scaled): objective
  · unfold h7c tau
    rw [scaleCost_v2, dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- unscale
  · rw [unscale_v2]; congr 1 <;> grind
  -- rescaled to max-norm 1
  · rw [unscale_v2, scale_v2]; congr 1 <;> grind
  -- Normalized (−1, 1/10)
  · intro j
    have h10 := recip_bounds (show (1 : Rat) ≤ 10 by grind)
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [v2_zero]; unfold qabs; grind⟩
  -- fails on the given problem
  · rintro ⟨h1, _, _⟩
    have := h1 0 0 rfl
    rw [v2_zero, tau] at this
    grind

/-- H7 (b). With `s = (10⁻⁹, 1)`, the reverse: the unscaled direction `(−10⁻⁸, 1)` passes the
toleranced rule on the given problem, but `r' = (−10, 1)`, rescaled to max-norm 1 as
`(−1, 1/10)`, fails it in the scaled space. -/
theorem h7b_fails_scaled_passes_given :
    (∀ j, 0 < v2 (1 / 10 ^ 9) 1 j) ∧
    unscale (v2 (1 / 10 ^ 9) 1) (v2 (-10) 1) = v2 (-1 / 10 ^ 8) 1 ∧
    Normalized (v2 (-1 / 10 ^ 8) 1) ∧
    Passes tau h7lo h7hi h7c (v2 (-1 / 10 ^ 8) 1) ∧
    scale (1 / 10) (v2 (-10) 1) = v2 (-1) (1 / 10) ∧ Normalized (v2 (-1) (1 / 10)) ∧
    ¬ Passes tau (scaleBounds (v2 (1 / 10 ^ 9) 1) h7lo) (scaleBounds (v2 (1 / 10 ^ 9) 1) h7hi)
      (scaleCost (v2 (1 / 10 ^ 9) 1) h7c) (v2 (-1) (1 / 10)) := by
  refine ⟨?_, ?_, ⟨?_, ?_⟩, ⟨?_, ?_, ?_⟩, ?_, ⟨?_, ?_⟩, ?_⟩
  -- s > 0
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; grind
    · rw [v2_one]; grind
  -- unscale
  · rw [unscale_v2]; congr 1 <;> grind
  -- Normalized (−10⁻⁸, 1)
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨1, by rw [v2_one]; unfold qabs; grind⟩
  -- Passes (given): lower-bound columns
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [h7lo, ob2_one] at hl; cases hl
  -- Passes (given): upper-bound columns (none)
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [h7hi, ob2_zero] at hu; cases hu
    · rw [h7hi, ob2_one] at hu; cases hu
  -- Passes (given): objective
  · unfold h7c tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- rescaled to max-norm 1
  · rw [scale_v2]; congr 1 <;> grind
  -- Normalized (−1, 1/10)
  · intro j
    have h10 := recip_bounds (show (1 : Rat) ≤ 10 by grind)
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [v2_zero]; unfold qabs; grind⟩
  -- fails in the scaled space
  · rintro ⟨h1, _, _⟩
    have := h1 0 (0 / (1 / 10 ^ 9)) (by rw [h7lo, scaleBounds_v2, ob2_zero]; rfl)
    rw [v2_zero, tau] at this
    grind

/-- H7 (c). The true ray `c3r = (1, 1000)` of finding F1, refused on the given problem
(`c3_incomplete`), is accepted in the scaled space with `s = (1, 1000)`, where it is `(1, 1)`. -/
theorem h7c_true_ray_passes_scaled :
    (∀ j, 0 < v2 1 1000 j) ∧ unscale (v2 1 1000) (v2 1 1) = c3r ∧ Normalized (v2 1 1) ∧
    Passes tau (scaleBounds (v2 1 1000) c3lo) (scaleBounds (v2 1 1000) c3hi)
      (scaleCost (v2 1 1000) c3c) (v2 1 1) := by
  refine ⟨?_, ?_, ⟨?_, ?_⟩, ⟨?_, ?_, ?_⟩⟩
  -- s > 0
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; grind
    · rw [v2_one]; grind
  -- unscale
  · rw [unscale_v2, c3r]; congr 1 <;> grind
  -- Normalized (1, 1)
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · exact ⟨0, by rw [v2_zero]; unfold qabs; grind⟩
  -- Passes (scaled): lower-bound columns
  · intro j l hl
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  -- Passes (scaled): upper-bound columns (none)
  · intro j u hu
    rcases fin2 j with rfl | rfl
    · rw [c3hi, scaleBounds_v2, ob2_zero] at hu; cases hu
    · rw [c3hi, scaleBounds_v2, ob2_one] at hu; cases hu
  -- Passes (scaled): objective
  · unfold c3c tau
    rw [scaleCost_v2, dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind

/-! ## I. A problem whose bounds were tightened later (a branch-and-bound node) -/

/-- I1. A direction meeting the column conditions of a problem with more bounds meets the
column conditions of the problem with fewer. -/
theorem recedes_of_more_bounds {n : Nat} {lo hi lo2 hi2 : Fin n → Option Rat} {r : Fin n → Rat}
    (hlo : ∀ j l, lo j = some l → ∃ l2, lo2 j = some l2)
    (hhi : ∀ j u, hi j = some u → ∃ u2, hi2 j = some u2)
    (h : Recedes lo2 hi2 r) : Recedes lo hi r := by
  intro j
  refine ⟨fun l hl => ?_, fun u hu => ?_⟩
  · obtain ⟨l2, hl2⟩ := hlo j l hl
    exact (h j).1 l2 hl2
  · obtain ⟨u2, hu2⟩ := hhi j u hu
    exact (h j).2 u2 hu2

/-- I2 data: the node's upper bound 5. -/
def iHi : Fin 1 → Option Rat := fun _ => some 5
/-- I2 data: `c = (−1)`. -/
def ic : Fin 1 → Rat := v1 (-1)

/-- I2. `r = (1)` is an exact ray of the root (`x ≥ 0`, `min −x`), but not of the node
(`0 ≤ x ≤ 5`), whose objective is bounded below by `−5` on its feasible points. -/
theorem i2_ray_of_the_root_not_of_the_node :
    Recedes bLo bHi (v1 1) ∧ dot ic (v1 1) < 0 ∧
    ¬ Recedes bLo iHi (v1 1) ∧
    (∀ x : Fin 1 → Rat, Within bLo iHi x → -5 ≤ dot ic x) := by
  refine ⟨(b1_improving_ray).1, ?_, ?_, ?_⟩
  · unfold ic; rw [dot_one]; simp only [v1]; grind
  · intro h
    have := (h 0).2 5 rfl
    simp only [v1] at this
    grind
  · intro x hx
    have := (hx 0).2 5 rfl
    unfold ic; rw [dot_one]; simp only [v1]; grind


/-! ## J. A ray without a feasible point proves nothing -/

/-- J data: x free, z ≥ 0. -/
def jlo : Fin 2 → Option Rat := ob2 none (some 0)
/-- J data: no upper bounds. -/
def jhi : Fin 2 → Option Rat := ob2 none none
/-- J data: both rows read `x`. -/
def jA : Fin 2 → Fin 2 → Rat := fun _ => v2 1 0
/-- J data: row 0 has the lower bound 1, row 1 none. -/
def jrl : Fin 2 → Option Rat := ob2 (some 1) none
/-- J data: row 0 has no upper bound, row 1 the upper bound 1/2. -/
def jru : Fin 2 → Option Rat := ob2 none (some (1 / 2))
/-- J data: minimize −z. -/
def jc : Fin 2 → Rat := v2 0 (-1)

/-- J1. `(0, 1)` is an exact ray of the J problem (columns, both rows, falling objective), yet
the J problem has no feasible point: row 0 asks `x ≥ 1`, row 1 asks `x ≤ 1/2`. -/
theorem j1_exact_ray_of_an_infeasible_problem :
    ExactRay jlo jhi jA jrl jru jc (v2 0 1) ∧ (∀ x : Fin 2 → Rat, ¬ Feasible jlo jhi jA jrl jru x) := by
  refine ⟨⟨?_, ?_, ?_⟩, ?_⟩
  -- column conditions
  · intro j
    rcases fin2 j with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [jlo, ob2_zero] at hl; cases hl
      · rw [jhi, ob2_zero] at hu; cases hu
    · refine ⟨fun l _ => ?_, fun u hu => ?_⟩
      · rw [v2_one]; grind
      · rw [jhi, ob2_one] at hu; cases hu
  -- row conditions
  · intro i
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l _ => ?_, fun u hu => ?_⟩
      · unfold jA; rw [dot_v2]; grind
      · rw [jru, ob2_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u _ => ?_⟩
      · rw [jrl, ob2_one] at hl; cases hl
      · unfold jA; rw [dot_v2]; grind
  -- falling objective
  · unfold jc; rw [dot_v2]; grind
  -- no feasible point
  · intro x hx
    have h0 := (hx.2 0).1 1 rfl
    have h1 := (hx.2 1).2 (1 / 2) rfl
    unfold jA at h0 h1
    rw [dot_v2_left] at h0 h1
    grind

/-- J2. With no feasible point, the objective is not unbounded below on the feasible set: there
is no feasible point at all to go below any level. -/
theorem j2_no_point_no_unboundedness {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} (c : Fin n → Rat)
    (h : ∀ x : Fin n → Rat, ¬ Feasible lo hi A rl ru x) :
    ¬ (∀ M : Rat, ∃ x : Fin n → Rat, Feasible lo hi A rl ru x ∧ dot c x < M) := by
  intro hM
  obtain ⟨x, hx, _⟩ := hM 0
  exact h x hx

/-- J3. The ray alone proves nothing: the J problem has the exact ray `(0, 1)`, and it is not
unbounded. -/
theorem j3_the_ray_alone_proves_nothing :
    ExactRay jlo jhi jA jrl jru jc (v2 0 1) ∧
    ¬ (∀ M : Rat, ∃ x : Fin 2 → Rat, Feasible jlo jhi jA jrl jru x ∧ dot jc x < M) :=
  ⟨j1_exact_ray_of_an_infeasible_problem.1,
   j2_no_point_no_unboundedness jc j1_exact_ray_of_an_infeasible_problem.2⟩

/-! ## K. Scaling moves the toleranced rule's verdict both ways, on problems with rows

Four problems with rows (K1–K4), each with a scaled copy in the convention of section H:
positive column factors `s_j`, positive row factors `ρ_i`; the copy's data are
`scaleBounds s lo`, `scaleBounds s hi`, rows `scaleRow ρ_i s (A i)`, row bounds
`scaleRowBound ρ_i (rl i)` / `scaleRowBound ρ_i (ru i)` and cost `scaleCost s c`; a direction
`r'` of the copy stands for `unscale s r'` in the given problem.  K5: the copy with all factors
`1` is the problem itself. -/

/-- A three-entry rational vector `(a, b, c)`. -/
def v3 (a b c : Rat) : Fin 3 → Rat := fun j => if j.val = 0 then a else if j.val = 1 then b else c
/-- A three-entry bound vector `(a, b, c)`. -/
def ob3 (a b c : Option Rat) : Fin 3 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else c
/-- A two-row matrix with rows `a` and `b`. -/
def rows2 {n : Nat} (a b : Fin n → Rat) : Fin 2 → Fin n → Rat :=
  fun i => if i.val = 0 then a else b

theorem v3_zero (a b c : Rat) : v3 a b c 0 = a := rfl
theorem v3_one (a b c : Rat) : v3 a b c 1 = b := rfl
theorem v3_two (a b c : Rat) : v3 a b c 2 = c := rfl
theorem ob3_zero (a b c : Option Rat) : ob3 a b c 0 = a := rfl
theorem ob3_one (a b c : Option Rat) : ob3 a b c 1 = b := rfl
theorem ob3_two (a b c : Option Rat) : ob3 a b c 2 = c := rfl
theorem rows2_zero {n : Nat} (a b : Fin n → Rat) : rows2 a b 0 = a := rfl
theorem rows2_one {n : Nat} (a b : Fin n → Rat) : rows2 a b 1 = b := rfl

theorem fin3 : ∀ j : Fin 3, j = 0 ∨ j = 1 ∨ j = 2 := by decide

theorem sumN_three (f : Fin 3 → Rat) : sumN 3 f = f 0 + f 1 + f 2 := by
  simp [sumN]; grind

theorem dot_v3 (a b c d e f : Rat) :
    dot (v3 a b c) (v3 d e f) = a * d + b * e + c * f := by
  unfold dot; rw [sumN_three]; rfl

theorem absdot_v3 (a b c d e f : Rat) :
    absdot (v3 a b c) (v3 d e f) = qabs (a * d) + qabs (b * e) + qabs (c * f) := by
  unfold absdot; rw [sumN_three]; rfl

/-- Helper: `(a, b, c)ᵀx = a·x₀ + b·x₁ + c·x₂` for any three-entry `x`. -/
theorem dot_v3_left (a b c : Rat) (x : Fin 3 → Rat) :
    dot (v3 a b c) x = a * x 0 + b * x 1 + c * x 2 := by
  unfold dot; rw [sumN_three]; rfl

theorem unscale_v3 (a b c d e f : Rat) :
    unscale (v3 a b c) (v3 d e f) = v3 (a * d) (b * e) (c * f) := by
  funext j; rcases fin3 j with rfl | rfl | rfl <;> rfl

theorem scaleCost_v3 (a b c d e f : Rat) :
    scaleCost (v3 a b c) (v3 d e f) = v3 (d * a) (e * b) (f * c) := by
  funext j; rcases fin3 j with rfl | rfl | rfl <;> rfl

theorem scaleRow_v2 (ρ a b c d : Rat) :
    scaleRow ρ (v2 a b) (v2 c d) = v2 (ρ * c * a) (ρ * d * b) := by
  funext j; rcases fin2 j with rfl | rfl <;> rfl

theorem scaleRow_v3 (ρ a b c d e f : Rat) :
    scaleRow ρ (v3 a b c) (v3 d e f) = v3 (ρ * d * a) (ρ * e * b) (ρ * f * c) := by
  funext j; rcases fin3 j with rfl | rfl | rfl <;> rfl

/-- Helper: a feasible point and an exact ray give unboundedness (the form used in K). -/
theorem unbounded_of_exactRay {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c x r : Fin n → Rat}
    (hx : Feasible lo hi A rl ru x) (hr : ExactRay lo hi A rl ru c r) :
    ∀ M : Rat, ∃ y, Feasible lo hi A rl ru y ∧ dot c y < M := by
  intro M
  obtain ⟨t, _, hf, hlt⟩ := unbounded_of_ray_rows hx hr.1 hr.2.1 hr.2.2 M
  exact ⟨_, hf, hlt⟩

/-- Helper: an objective bounded below by `L` on the feasible set is not unbounded. -/
theorem not_unbounded_of_lower {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c : Fin n → Rat} {L : Rat}
    (h : ∀ x, Feasible lo hi A rl ru x → L ≤ dot c x) :
    ¬ (∀ M : Rat, ∃ x, Feasible lo hi A rl ru x ∧ dot c x < M) := by
  intro hM
  obtain ⟨x, hx, hlt⟩ := hM L
  have := h x hx
  grind

/-- Helper: the bound vector `(none, none)` has no entry. -/
theorem ob2_none_none (j : Fin 2) : ob2 (none : Option Rat) none j = none := by
  rcases fin2 j with rfl | rfl <;> rfl

/-- Helper: the bound vector `(none, none, none)` has no entry. -/
theorem ob3_none_none (j : Fin 3) : ob3 (none : Option Rat) none none j = none := by
  rcases fin3 j with rfl | rfl | rfl <;> rfl

/-- Helper: scaling keeps a missing bound missing. -/
theorem scaleBounds_none {n : Nat} {s : Fin n → Rat} {b : Fin n → Option Rat} {j : Fin n}
    (h : b j = none) : scaleBounds s b j = none := by
  simp [scaleBounds, h]

/-- Helper: the lower-bound column test of `Passes` holds when every entry is `≥ −τ`,
whatever the lower bounds are. -/
theorem cols_lower_of_ge {n : Nat} {τ : Rat} {lo : Fin n → Option Rat} {r : Fin n → Rat}
    (h : ∀ j, -τ ≤ r j) : ∀ j, ∀ l, lo j = some l → -τ ≤ r j :=
  fun j _ _ => h j

/-- Helper: the upper-bound column test of `Passes` holds when there are no upper bounds. -/
theorem cols_upper_of_none {n : Nat} {τ : Rat} {hi : Fin n → Option Rat} {r : Fin n → Rat}
    (h : ∀ j, hi j = none) : ∀ j, ∀ u, hi j = some u → r j ≤ τ := by
  intro j u hu
  rw [h j] at hu
  cases hu

/-- Helper: a two-entry point with both entries `≥ 0` is inside `x, y ≥ 0`. -/
theorem pos2_within (x : Fin 2 → Rat) (h0 : 0 ≤ x 0) (h1 : 0 ≤ x 1) :
    Within (ob2 (some 0) (some 0)) (ob2 none none) x := by
  intro j
  refine ⟨fun l hl => ?_, fun u hu => by rw [ob2_none_none] at hu; cases hu⟩
  rcases fin2 j with rfl | rfl
  · rw [ob2_zero] at hl; cases hl; exact h0
  · rw [ob2_one] at hl; cases hl; exact h1

/-- Helper: a two-entry direction with both entries `≥ 0` meets the column conditions of
`x, y ≥ 0`. -/
theorem pos2_recedes (r : Fin 2 → Rat) (h0 : 0 ≤ r 0) (h1 : 0 ≤ r 1) :
    Recedes (ob2 (some 0) (some 0)) (ob2 none none) r := by
  intro j
  refine ⟨fun l _ => ?_, fun u hu => by rw [ob2_none_none] at hu; cases hu⟩
  rcases fin2 j with rfl | rfl
  · exact h0
  · exact h1

/-- Helper: `τ = 10⁻⁷` is nonnegative. -/
theorem tau_nonneg : 0 ≤ tau := (recip_bounds (show (1 : Rat) ≤ 10 ^ 7 by grind)).1

/-- Helper: for `τ ≥ 0`, a row sum `aᵀr ≥ 0` meets the lower-bound row test. -/
theorem rowLower_of_nonneg {n : Nat} {τ : Rat} {a r : Fin n → Rat} (hτ : 0 ≤ τ)
    (h : 0 ≤ dot a r) : -τ * max 1 (absdot a r) ≤ dot a r := by
  have hm := one_le_max_one (absdot a r)
  have hp := Rat.mul_nonneg hτ (show 0 ≤ max 1 (absdot a r) by grind)
  grind

/-- Helper: for `τ ≥ 0`, a row sum `aᵀr ≤ 0` meets the upper-bound row test. -/
theorem rowUpper_of_nonpos {n : Nat} {τ : Rat} {a r : Fin n → Rat} (hτ : 0 ≤ τ)
    (h : dot a r ≤ 0) : dot a r ≤ τ * max 1 (absdot a r) := by
  have hm := one_le_max_one (absdot a r)
  have hp := Rat.mul_nonneg hτ (show 0 ≤ max 1 (absdot a r) by grind)
  grind

/-! ### K1. A true ray that passes as given and fails on the scaled copy -/

/-- K1 data: `x, y ≥ 0`. -/
def k1lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- K1 data: no upper bounds. -/
def k1hi : Fin 2 → Option Rat := ob2 none none
/-- K1 data: `c = (−10⁻⁴, 0)`. -/
def k1c : Fin 2 → Rat := v2 (-1 / 10 ^ 4) 0
/-- K1 data: row 0 is `(−1, 1)`, row 1 is `(10⁻⁸, 10⁸)`. -/
def k1A : Fin 2 → Fin 2 → Rat := rows2 (v2 (-1) 1) (v2 (1 / 10 ^ 8) (10 ^ 8))
/-- K1 data: both rows have the lower bound 0. -/
def k1rl : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- K1 data: row 0 has the upper bound 0 (so it is the equality `−x + y = 0`), row 1 none. -/
def k1ru : Fin 2 → Option Rat := ob2 (some 0) none
/-- K1 copy: column factors `s = (2¹³, 2⁻¹³)`. -/
def k1s : Fin 2 → Rat := v2 (2 ^ 13) (1 / 2 ^ 13)
/-- K1 copy: row factors `ρ = (2⁻¹³, 2⁻¹³)`. -/
def k1rho : Fin 2 → Rat := v2 (1 / 2 ^ 13) (1 / 2 ^ 13)

/-- K1 (a). `(0, 0)` is feasible, `(1, 1)` is an exact ray, and P1 is unbounded. -/
theorem k1a_unbounded :
    Feasible k1lo k1hi k1A k1rl k1ru (v2 0 0) ∧
    ExactRay k1lo k1hi k1A k1rl k1ru k1c (v2 1 1) ∧
    ∀ M : Rat, ∃ x, Feasible k1lo k1hi k1A k1rl k1ru x ∧ dot k1c x < M := by
  have hx : Feasible k1lo k1hi k1A k1rl k1ru (v2 0 0) := by
    refine ⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [k1rl, ob2_zero] at hl; cases hl
        unfold k1A; rw [rows2_zero, dot_v2]; grind
      · rw [k1ru, ob2_zero] at hu; cases hu
        unfold k1A; rw [rows2_zero, dot_v2]; grind
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [k1rl, ob2_one] at hl; cases hl
        unfold k1A; rw [rows2_one, dot_v2]; grind
      · rw [k1ru, ob2_one] at hu; cases hu
  have hr : ExactRay k1lo k1hi k1A k1rl k1ru k1c (v2 1 1) := by
    refine ⟨pos2_recedes _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_, ?_⟩
    · rcases fin2 i with rfl | rfl
      · refine ⟨fun l _ => ?_, fun u _ => ?_⟩
        · unfold k1A; rw [rows2_zero, dot_v2]; grind
        · unfold k1A; rw [rows2_zero, dot_v2]; grind
      · refine ⟨fun l _ => ?_, fun u hu => ?_⟩
        · unfold k1A; rw [rows2_one, dot_v2]; grind
        · rw [k1ru, ob2_one] at hu; cases hu
    · unfold k1c; rw [dot_v2]; grind
  exact ⟨hx, hr, unbounded_of_exactRay hx hr⟩

/-- K1 (b). `(1, 1)` has max-norm 1 and passes the whole toleranced rule on P1. -/
theorem k1b_passes_given :
    Normalized (v2 1 1) ∧ PassesAll tau k1lo k1hi k1A k1rl k1ru k1c (v2 1 1) := by
  refine ⟨⟨?_, ⟨0, by rw [v2_zero]; unfold qabs; grind⟩⟩,
    ⟨⟨cols_lower_of_ge ?_, cols_upper_of_none ob2_none_none, ?_⟩, fun i => ?_⟩⟩
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  · unfold k1c tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l _ => ?_, fun u _ => ?_⟩
      · unfold k1A tau; rw [rows2_zero, dot_v2, absdot_v2, Rat.max_def]; unfold qabs; grind
      · unfold k1A tau; rw [rows2_zero, dot_v2, absdot_v2, Rat.max_def]; unfold qabs; grind
    · refine ⟨fun l _ => ?_, fun u hu => ?_⟩
      · unfold k1A tau; rw [rows2_one, dot_v2, absdot_v2, Rat.max_def]; unfold qabs; grind
      · rw [k1ru, ob2_one] at hu; cases hu

/-- K1 (c). On the copy with `s = (2¹³, 2⁻¹³)` and `ρ = (2⁻¹³, 2⁻¹³)`, the true ray `(1, 1)` is
`r' = (2⁻¹³, 2¹³)`, of max-norm-1 form `(2⁻²⁶, 1)`; that direction fails the toleranced rule on
the copy.  The failing test is the objective's; the column tests and both row tests hold. -/
theorem k1c_fails_scaled :
    (∀ j, 0 < k1s j) ∧ (∀ i, 0 < k1rho i) ∧
    unscale k1s (v2 (1 / 2 ^ 13) (2 ^ 13)) = v2 1 1 ∧
    scale (1 / 2 ^ 13) (v2 (1 / 2 ^ 13) (2 ^ 13)) = v2 (1 / 2 ^ 26) 1 ∧
    Normalized (v2 (1 / 2 ^ 26) 1) ∧
    ¬ PassesAll tau (scaleBounds k1s k1lo) (scaleBounds k1s k1hi)
        (fun i => scaleRow (k1rho i) k1s (k1A i))
        (fun i => scaleRowBound (k1rho i) (k1rl i)) (fun i => scaleRowBound (k1rho i) (k1ru i))
        (scaleCost k1s k1c) (v2 (1 / 2 ^ 26) 1) ∧
    -- the failing test: the objective's
    ¬ (dot (scaleCost k1s k1c) (v2 (1 / 2 ^ 26) 1) <
        -tau * max 1 (absdot (scaleCost k1s k1c) (v2 (1 / 2 ^ 26) 1))) ∧
    -- the column tests hold
    (∀ j, ∀ l, scaleBounds k1s k1lo j = some l → -tau ≤ v2 (1 / 2 ^ 26) 1 j) ∧
    (∀ j, ∀ u, scaleBounds k1s k1hi j = some u → v2 (1 / 2 ^ 26) 1 j ≤ tau) ∧
    -- both row tests hold
    (∀ i, RowPasses tau (scaleRow (k1rho i) k1s (k1A i)) (scaleRowBound (k1rho i) (k1rl i))
        (scaleRowBound (k1rho i) (k1ru i)) (v2 (1 / 2 ^ 26) 1)) := by
  have hobj : ¬ (dot (scaleCost k1s k1c) (v2 (1 / 2 ^ 26) 1) <
      -tau * max 1 (absdot (scaleCost k1s k1c) (v2 (1 / 2 ^ 26) 1))) := by
    intro h
    unfold k1s k1c tau at h
    rw [scaleCost_v2, dot_v2, absdot_v2, Rat.max_def] at h
    unfold qabs at h
    grind
  refine ⟨?_, ?_, ?_, ?_, ⟨?_, ⟨1, ?_⟩⟩, fun h => hobj h.1.2.2, hobj,
    cols_lower_of_ge ?_, cols_upper_of_none (fun j => scaleBounds_none (ob2_none_none j)),
    fun i => ?_⟩
  -- s > 0
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold k1s; rw [v2_zero]; grind
    · unfold k1s; rw [v2_one]; grind
  -- ρ > 0
  · intro i
    rcases fin2 i with rfl | rfl
    · unfold k1rho; rw [v2_zero]; grind
    · unfold k1rho; rw [v2_one]; grind
  -- unscale
  · unfold k1s; rw [unscale_v2]; congr 1 <;> grind
  -- rescaled to max-norm 1
  · rw [scale_v2]; congr 1 <;> grind
  -- Normalized (2⁻²⁶, 1)
  · intro j
    have h26 := recip_bounds (show (1 : Rat) ≤ 2 ^ 26 by grind)
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · rw [v2_one]; unfold qabs; grind
  -- column tests, lower bounds
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  -- row tests
  · rcases fin2 i with rfl | rfl
    · unfold k1rho k1s k1A k1rl k1ru
      simp only [v2_zero, rows2_zero, ob2_zero, scaleRow_v2]
      refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
        fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
      · rw [dot_v2]; grind
      · rw [dot_v2]; grind
    · unfold k1rho k1s k1A k1rl k1ru
      simp only [v2_one, rows2_one, ob2_one, scaleRow_v2]
      refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_, fun u hu => ?_⟩
      · rw [dot_v2]; grind
      · simp [scaleRowBound] at hu

/-! ### K2. A direction along which a bounded problem is not left, refused as given and passed
on the scaled copy -/

/-- Helper: for `τ ≥ 0`, a row sum `aᵀr ≤ τ` meets the upper-bound row test. -/
theorem rowUpper_of_le {n : Nat} {τ : Rat} {a r : Fin n → Rat} (hτ : 0 ≤ τ)
    (h : dot a r ≤ τ) : dot a r ≤ τ * max 1 (absdot a r) := by
  have hm := one_le_max_one (absdot a r)
  have hp := Rat.mul_nonneg hτ (show 0 ≤ max 1 (absdot a r) - 1 by grind)
  grind

/-- Helper: a three-entry point with all entries `≥ 0` is inside `x, y, w ≥ 0`. -/
theorem pos3_within (x : Fin 3 → Rat) (h0 : 0 ≤ x 0) (h1 : 0 ≤ x 1) (h2 : 0 ≤ x 2) :
    Within (ob3 (some 0) (some 0) (some 0)) (ob3 none none none) x := by
  intro j
  refine ⟨fun l hl => ?_, fun u hu => by rw [ob3_none_none] at hu; cases hu⟩
  rcases fin3 j with rfl | rfl | rfl
  · rw [ob3_zero] at hl; cases hl; exact h0
  · rw [ob3_one] at hl; cases hl; exact h1
  · rw [ob3_two] at hl; cases hl; exact h2

/-- K2 data: `x, y, w ≥ 0`. -/
def k2lo : Fin 3 → Option Rat := ob3 (some 0) (some 0) (some 0)
/-- K2 data: no upper bounds. -/
def k2hi : Fin 3 → Option Rat := ob3 none none none
/-- K2 data: `c = (0, −1, 0)`. -/
def k2c : Fin 3 → Rat := v3 0 (-1) 0
/-- K2 data: row 0 is `(1, 1/1000, 2⁴⁰)`, row 1 is `(0, 1, 0)`. -/
def k2A : Fin 2 → Fin 3 → Rat := rows2 (v3 1 (1 / 1000) (2 ^ 40)) (v3 0 1 0)
/-- K2 data: row 0 has the lower bound 1, row 1 the lower bound −5. -/
def k2rl : Fin 2 → Option Rat := ob2 (some 1) (some (-5))
/-- K2 data: row 0 has the upper bound 1 (so it is an equality), row 1 none. -/
def k2ru : Fin 2 → Option Rat := ob2 (some 1) none
/-- K2 copy: column factors `s = (2⁴⁰, 1, 1)`. -/
def k2s : Fin 3 → Rat := v3 (2 ^ 40) 1 1
/-- K2 copy: row factors `ρ = (2⁻⁴⁰, 1)`. -/
def k2rho : Fin 2 → Rat := v2 (1 / 2 ^ 40) 1

/-- K2 (a). Every feasible point of P2 has objective `≥ −1000`; `(0, 1000, 0)` is feasible with
objective `−1000`; so P2 is not unbounded. -/
theorem k2a_bounded :
    (∀ x, Feasible k2lo k2hi k2A k2rl k2ru x → dot k2c x ≥ -1000) ∧
    Feasible k2lo k2hi k2A k2rl k2ru (v3 0 1000 0) ∧ dot k2c (v3 0 1000 0) = -1000 ∧
    ¬ (∀ M : Rat, ∃ x, Feasible k2lo k2hi k2A k2rl k2ru x ∧ dot k2c x < M) := by
  have hb : ∀ x, Feasible k2lo k2hi k2A k2rl k2ru x → dot k2c x ≥ -1000 := by
    intro x hx
    have h0 := (hx.1 0).1 0 rfl
    have h2 := (hx.1 2).1 0 rfl
    have hrow := (hx.2 0).2 1 rfl
    unfold k2A at hrow
    rw [rows2_zero, dot_v3_left] at hrow
    unfold k2c; rw [dot_v3_left]
    grind
  refine ⟨hb, ⟨pos3_within _ (by rw [v3_zero]; grind) (by rw [v3_one]; grind)
    (by rw [v3_two]; grind), fun i => ?_⟩, ?_, not_unbounded_of_lower hb⟩
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [k2rl, ob2_zero] at hl; cases hl
        unfold k2A; rw [rows2_zero, dot_v3]; grind
      · rw [k2ru, ob2_zero] at hu; cases hu
        unfold k2A; rw [rows2_zero, dot_v3]; grind
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [k2rl, ob2_one] at hl; cases hl
        unfold k2A; rw [rows2_one, dot_v3]; grind
      · rw [k2ru, ob2_one] at hu; cases hu
  · unfold k2c; rw [dot_v3]; grind

/-- K2 (b). `d = (0, 1, 0)` has max-norm 1, is not an exact ray of P2, and fails the toleranced
rule on P2.  The failing test is row 0's: its sum along `d` is `1/1000`, above
`τ·max(1, Σ_j |a_j d_j|)`; the column and objective tests and row 1's test hold. -/
theorem k2b_fails_given :
    Normalized (v3 0 1 0) ∧ ¬ ExactRay k2lo k2hi k2A k2rl k2ru k2c (v3 0 1 0) ∧
    ¬ PassesAll tau k2lo k2hi k2A k2rl k2ru k2c (v3 0 1 0) ∧
    -- the failing test: row 0's
    dot (k2A 0) (v3 0 1 0) = 1 / 1000 ∧
    tau * max 1 (absdot (k2A 0) (v3 0 1 0)) < dot (k2A 0) (v3 0 1 0) ∧
    ¬ RowPasses tau (k2A 0) (k2rl 0) (k2ru 0) (v3 0 1 0) ∧
    -- the other tests hold
    Passes tau k2lo k2hi k2c (v3 0 1 0) ∧
    RowPasses tau (k2A 1) (k2rl 1) (k2ru 1) (v3 0 1 0) := by
  have hd : dot (k2A 0) (v3 0 1 0) = 1 / 1000 := by
    unfold k2A; rw [rows2_zero, dot_v3]; grind
  have e1 : (1 : Rat) / 10 ^ 7 < 1 / 1000 := by grind
  have e2 : (0 : Rat) < 1 / 1000 := by grind
  have e3 : (1 : Rat) / 1000 ≤ 1 := by grind
  have hgt : tau * max 1 (absdot (k2A 0) (v3 0 1 0)) < dot (k2A 0) (v3 0 1 0) := by
    unfold k2A tau
    rw [rows2_zero, dot_v3, absdot_v3, Rat.max_def]
    unfold qabs
    grind
  have hrow : ¬ RowPasses tau (k2A 0) (k2rl 0) (k2ru 0) (v3 0 1 0) := by
    intro h
    have := h.2 1 rfl
    grind
  refine ⟨⟨?_, ⟨1, ?_⟩⟩, ?_, fun h => hrow (h.2 0), hd, hgt, hrow,
    ⟨cols_lower_of_ge ?_, cols_upper_of_none ob3_none_none, ?_⟩, ?_⟩
  -- Normalized
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero]; unfold qabs; grind
    · rw [v3_one]; unfold qabs; grind
    · rw [v3_two]; unfold qabs; grind
  · rw [v3_one]; unfold qabs; grind
  -- not an exact ray: row 0 is an equality and its sum along d is 1/1000
  · intro h
    have := (h.2.1 0).2 1 rfl
    grind
  -- column tests, lower bounds
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero, tau]; grind
    · rw [v3_one, tau]; grind
    · rw [v3_two, tau]; grind
  -- objective test
  · unfold k2c tau
    rw [dot_v3, absdot_v3, Rat.max_def]
    unfold qabs
    grind
  -- row 1's test
  · refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_, fun u hu => ?_⟩
    · unfold k2A; rw [rows2_one, dot_v3]; grind
    · rw [k2ru, ob2_one] at hu; cases hu

/-- K2 (c). On the copy with `s = (2⁴⁰, 1, 1)` and `ρ = (2⁻⁴⁰, 1)`, `d` stands for itself and
passes the whole toleranced rule. -/
theorem k2c_passes_scaled :
    (∀ j, 0 < k2s j) ∧ (∀ i, 0 < k2rho i) ∧
    unscale k2s (v3 0 1 0) = v3 0 1 0 ∧
    PassesAll tau (scaleBounds k2s k2lo) (scaleBounds k2s k2hi)
        (fun i => scaleRow (k2rho i) k2s (k2A i))
        (fun i => scaleRowBound (k2rho i) (k2rl i)) (fun i => scaleRowBound (k2rho i) (k2ru i))
        (scaleCost k2s k2c) (v3 0 1 0) := by
  refine ⟨?_, ?_, ?_, ⟨cols_lower_of_ge ?_,
    cols_upper_of_none (fun j => scaleBounds_none (ob3_none_none j)), ?_⟩, fun i => ?_⟩
  -- s > 0
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · unfold k2s; rw [v3_zero]; grind
    · unfold k2s; rw [v3_one]; grind
    · unfold k2s; rw [v3_two]; grind
  -- ρ > 0
  · intro i
    have h40 := recip_bounds (show (1 : Rat) ≤ 2 ^ 40 by grind)
    rcases fin2 i with rfl | rfl
    · unfold k2rho; rw [v2_zero]
      apply Classical.byContradiction; intro h
      have hc : 1 / (2 : Rat) ^ 40 * 2 ^ 40 = 1 := Rat.div_mul_cancel (by grind)
      have : (1 : Rat) / 2 ^ 40 = 0 := by grind
      rw [this] at hc; grind
    · unfold k2rho; rw [v2_one]; grind
  -- unscale
  · unfold k2s; rw [unscale_v3]; congr 1 <;> grind
  -- column tests, lower bounds
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero, tau]; grind
    · rw [v3_one, tau]; grind
    · rw [v3_two, tau]; grind
  -- objective test
  · unfold k2s k2c tau
    rw [scaleCost_v3, dot_v3, absdot_v3, Rat.max_def]
    unfold qabs
    grind
  -- row tests
  · have h40 := recip_bounds (show (1 : Rat) ≤ 2 ^ 40 by grind)
    rcases fin2 i with rfl | rfl
    · unfold k2rho k2s k2A k2rl k2ru
      simp only [v2_zero, rows2_zero, ob2_zero, scaleRow_v3]
      refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
        fun u _ => rowUpper_of_le tau_nonneg ?_⟩
      · rw [dot_v3]; grind
      · rw [dot_v3, tau]; grind
    · unfold k2rho k2s k2A k2rl k2ru
      simp only [v2_one, rows2_one, ob2_one, scaleRow_v3]
      refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_, fun u hu => ?_⟩
      · rw [dot_v3]; grind
      · simp [scaleRowBound] at hu

/-! ### K3. A true ray that passes as given and fails on a copy whose second column is scaled
by `2⁻³⁰` -/

/-- K3 data: `x, y ≥ 0`. -/
def k3lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- K3 data: no upper bounds. -/
def k3hi : Fin 2 → Option Rat := ob2 none none
/-- K3 data: `c = (−1, 0)`. -/
def k3c : Fin 2 → Rat := v2 (-1) 0
/-- K3 data: the one row `(−1, 1)`. -/
def k3A : Fin 1 → Fin 2 → Rat := fun _ => v2 (-1) 1
/-- K3 data: the row's lower bound 0. -/
def k3rl : Fin 1 → Option Rat := fun _ => some 0
/-- K3 data: the row's upper bound 0 (so it is the equality `−x + y = 0`). -/
def k3ru : Fin 1 → Option Rat := fun _ => some 0
/-- K3 copy: column factors `s = (1, 2⁻³⁰)`. -/
def k3s : Fin 2 → Rat := v2 1 (1 / 2 ^ 30)
/-- K3 copy: row factor `ρ = 1`. -/
def k3rho : Fin 1 → Rat := fun _ => 1

/-- K3 (a). `(0, 0)` is feasible, `(1, 1)` is an exact ray, and P3 is unbounded. -/
theorem k3a_unbounded :
    Feasible k3lo k3hi k3A k3rl k3ru (v2 0 0) ∧
    ExactRay k3lo k3hi k3A k3rl k3ru k3c (v2 1 1) ∧
    ∀ M : Rat, ∃ x, Feasible k3lo k3hi k3A k3rl k3ru x ∧ dot k3c x < M := by
  have hx : Feasible k3lo k3hi k3A k3rl k3ru (v2 0 0) := by
    refine ⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · simp only [k3rl] at hl; cases hl
      unfold k3A; rw [dot_v2]; grind
    · simp only [k3ru] at hu; cases hu
      unfold k3A; rw [dot_v2]; grind
  have hr : ExactRay k3lo k3hi k3A k3rl k3ru k3c (v2 1 1) := by
    refine ⟨pos2_recedes _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_, ?_⟩
    · refine ⟨fun l _ => ?_, fun u _ => ?_⟩
      · unfold k3A; rw [dot_v2]; grind
      · unfold k3A; rw [dot_v2]; grind
    · unfold k3c; rw [dot_v2]; grind
  exact ⟨hx, hr, unbounded_of_exactRay hx hr⟩

/-- K3 (b). `(1, 1)` has max-norm 1 and passes the whole toleranced rule on P3. -/
theorem k3b_passes_given :
    Normalized (v2 1 1) ∧ PassesAll tau k3lo k3hi k3A k3rl k3ru k3c (v2 1 1) := by
  refine ⟨⟨?_, ⟨0, by rw [v2_zero]; unfold qabs; grind⟩⟩,
    ⟨⟨cols_lower_of_ge ?_, cols_upper_of_none ob2_none_none, ?_⟩, fun i => ?_⟩⟩
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  · unfold k3c tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  · refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
      fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
    · unfold k3A; rw [dot_v2]; grind
    · unfold k3A; rw [dot_v2]; grind

/-- K3 (c). On the copy with `s = (1, 2⁻³⁰)` and `ρ = 1`, the true ray `(1, 1)` is
`r' = (1, 2³⁰)`, of max-norm-1 form `(2⁻³⁰, 1)`; that direction fails the toleranced rule on the
copy.  The failing test is the objective's; the column tests and the row test hold. -/
theorem k3c_fails_scaled :
    (∀ j, 0 < k3s j) ∧ (∀ i, 0 < k3rho i) ∧
    unscale k3s (v2 1 (2 ^ 30)) = v2 1 1 ∧
    scale (1 / 2 ^ 30) (v2 1 (2 ^ 30)) = v2 (1 / 2 ^ 30) 1 ∧
    Normalized (v2 (1 / 2 ^ 30) 1) ∧
    ¬ PassesAll tau (scaleBounds k3s k3lo) (scaleBounds k3s k3hi)
        (fun i => scaleRow (k3rho i) k3s (k3A i))
        (fun i => scaleRowBound (k3rho i) (k3rl i)) (fun i => scaleRowBound (k3rho i) (k3ru i))
        (scaleCost k3s k3c) (v2 (1 / 2 ^ 30) 1) ∧
    -- the failing test: the objective's
    ¬ (dot (scaleCost k3s k3c) (v2 (1 / 2 ^ 30) 1) <
        -tau * max 1 (absdot (scaleCost k3s k3c) (v2 (1 / 2 ^ 30) 1))) ∧
    -- the column tests hold
    (∀ j, ∀ l, scaleBounds k3s k3lo j = some l → -tau ≤ v2 (1 / 2 ^ 30) 1 j) ∧
    (∀ j, ∀ u, scaleBounds k3s k3hi j = some u → v2 (1 / 2 ^ 30) 1 j ≤ tau) ∧
    -- the row test holds
    (∀ i, RowPasses tau (scaleRow (k3rho i) k3s (k3A i)) (scaleRowBound (k3rho i) (k3rl i))
        (scaleRowBound (k3rho i) (k3ru i)) (v2 (1 / 2 ^ 30) 1)) := by
  have e0 : (0 : Rat) < 1 / 2 ^ 30 := by grind
  have e1 : (1 : Rat) / 2 ^ 30 ≤ 1 := by grind
  have e2 : (1 : Rat) / 2 ^ 30 < 1 / 10 ^ 7 := by grind
  have hobj : ¬ (dot (scaleCost k3s k3c) (v2 (1 / 2 ^ 30) 1) <
      -tau * max 1 (absdot (scaleCost k3s k3c) (v2 (1 / 2 ^ 30) 1))) := by
    intro h
    unfold k3s k3c tau at h
    rw [scaleCost_v2, dot_v2, absdot_v2, Rat.max_def] at h
    unfold qabs at h
    grind
  refine ⟨?_, fun i => ?_, ?_, ?_, ⟨?_, ⟨1, ?_⟩⟩, fun h => hobj h.1.2.2, hobj,
    cols_lower_of_ge ?_, cols_upper_of_none (fun j => scaleBounds_none (ob2_none_none j)),
    fun i => ?_⟩
  -- s > 0
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold k3s; rw [v2_zero]; grind
    · unfold k3s; rw [v2_one]; grind
  -- ρ > 0
  · unfold k3rho; grind
  -- unscale
  · unfold k3s; rw [unscale_v2]; congr 1 <;> grind
  -- rescaled to max-norm 1
  · rw [scale_v2]; congr 1 <;> grind
  -- Normalized (2⁻³⁰, 1)
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · rw [v2_one]; unfold qabs; grind
  -- column tests, lower bounds
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  -- the row test
  · unfold k3rho k3s k3A
    simp only [scaleRow_v2]
    refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
      fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
    · rw [dot_v2]; grind
    · rw [dot_v2]; grind

/-! ### K4. A direction of a bounded problem, refused as given and passed on a copy scaled by
`2⁴⁴` -/

/-- K4 data: `x, y ≥ 0`. -/
def k4lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- K4 data: no upper bounds. -/
def k4hi : Fin 2 → Option Rat := ob2 none none
/-- K4 data: `c = (0, −1)`. -/
def k4c : Fin 2 → Rat := v2 0 (-1)
/-- K4 data: the one row `(1, 10)`. -/
def k4A : Fin 1 → Fin 2 → Rat := fun _ => v2 1 10
/-- K4 data: the row's lower bound `5·2⁴⁴`. -/
def k4rl : Fin 1 → Option Rat := fun _ => some (5 * 2 ^ 44)
/-- K4 data: the row's upper bound `5·2⁴⁴` (so it is the equality `x + 10y = 5·2⁴⁴`). -/
def k4ru : Fin 1 → Option Rat := fun _ => some (5 * 2 ^ 44)
/-- K4 copy: column factors `s = (2⁴⁴, 1)`. -/
def k4s : Fin 2 → Rat := v2 (2 ^ 44) 1
/-- K4 copy: row factor `ρ = 2⁻⁴⁴`. -/
def k4rho : Fin 1 → Rat := fun _ => 1 / 2 ^ 44

/-- K4 (a). Every feasible point of P4 has objective `≥ −2⁴³`; `(0, 2⁴³)` is feasible with
objective `−2⁴³`; so P4 is not unbounded. -/
theorem k4a_bounded :
    (∀ x, Feasible k4lo k4hi k4A k4rl k4ru x → dot k4c x ≥ -2 ^ 43) ∧
    Feasible k4lo k4hi k4A k4rl k4ru (v2 0 (2 ^ 43)) ∧ dot k4c (v2 0 (2 ^ 43)) = -2 ^ 43 ∧
    ¬ (∀ M : Rat, ∃ x, Feasible k4lo k4hi k4A k4rl k4ru x ∧ dot k4c x < M) := by
  have hb : ∀ x, Feasible k4lo k4hi k4A k4rl k4ru x → dot k4c x ≥ -2 ^ 43 := by
    intro x hx
    have h0 := (hx.1 0).1 0 rfl
    have hrow := (hx.2 0).2 (5 * 2 ^ 44) rfl
    unfold k4A at hrow
    rw [dot_v2_left] at hrow
    unfold k4c; rw [dot_v2_left]
    grind
  refine ⟨hb, ⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩,
    ?_, not_unbounded_of_lower hb⟩
  · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · simp only [k4rl] at hl; cases hl
      unfold k4A; rw [dot_v2]; grind
    · simp only [k4ru] at hu; cases hu
      unfold k4A; rw [dot_v2]; grind
  · unfold k4c; rw [dot_v2]; grind

/-- K4 (b). The direction `(−10, 1)`, rescaled to max-norm 1 as `(−1, 1/10)`, fails the
toleranced rule on P4: column 0 (lower bound 0) is crossed by `−1 < −τ`; the other tests hold.
Neither `(−10, 1)` nor `(−1, 1/10)` is an exact ray of P4. -/
theorem k4b_fails_given :
    scale (1 / 10) (v2 (-10) 1) = v2 (-1) (1 / 10) ∧ Normalized (v2 (-1) (1 / 10)) ∧
    ¬ PassesAll tau k4lo k4hi k4A k4rl k4ru k4c (v2 (-1) (1 / 10)) ∧
    -- the failing test: column 0 crosses its lower bound
    k4lo 0 = some 0 ∧ ¬ (-tau ≤ v2 (-1) (1 / 10) 0) ∧
    -- the other tests hold
    (-tau ≤ v2 (-1) (1 / 10) 1) ∧
    (∀ j, ∀ u, k4hi j = some u → v2 (-1) (1 / 10) j ≤ tau) ∧
    dot k4c (v2 (-1) (1 / 10)) < -tau * max 1 (absdot k4c (v2 (-1) (1 / 10))) ∧
    (∀ i, RowPasses tau (k4A i) (k4rl i) (k4ru i) (v2 (-1) (1 / 10))) ∧
    -- not an exact ray
    ¬ ExactRay k4lo k4hi k4A k4rl k4ru k4c (v2 (-10) 1) ∧
    ¬ ExactRay k4lo k4hi k4A k4rl k4ru k4c (v2 (-1) (1 / 10)) := by
  have h10 := recip_bounds (show (1 : Rat) ≤ 10 by grind)
  have e0 : (0 : Rat) < 1 / 10 := by grind
  have e1 : (1 : Rat) / 10 ^ 7 < 1 / 10 := by grind
  have hcol : ¬ (-tau ≤ v2 (-1) (1 / 10) 0) := by
    rw [v2_zero, tau]; grind
  refine ⟨?_, ⟨?_, ⟨0, ?_⟩⟩, fun h => hcol (h.1.1 0 0 rfl), rfl, hcol, ?_,
    cols_upper_of_none ob2_none_none, ?_, fun i => ?_, ?_, ?_⟩
  -- rescaled to max-norm 1
  · rw [scale_v2]; congr 1 <;> grind
  -- Normalized (−1, 1/10)
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · rw [v2_zero]; unfold qabs; grind
  -- column 1
  · rw [v2_one, tau]; grind
  -- objective test
  · unfold k4c tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row test
  · refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
      fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
    · unfold k4A; rw [dot_v2]; grind
    · unfold k4A; rw [dot_v2]; grind
  -- (−10, 1) is not an exact ray
  · intro h
    have := (h.1 0).1 0 rfl
    rw [v2_zero] at this
    grind
  -- (−1, 1/10) is not an exact ray
  · intro h
    have := (h.1 0).1 0 rfl
    rw [v2_zero] at this
    grind

/-- K4 (c). On the copy with `s = (2⁴⁴, 1)` and `ρ = 2⁻⁴⁴`, `r' = (−10/2⁴⁴, 1)` has max-norm 1,
stands for `(−10, 1)`, and passes the whole toleranced rule. -/
theorem k4c_passes_scaled :
    (∀ j, 0 < k4s j) ∧ (∀ i, 0 < k4rho i) ∧
    Normalized (v2 (-10 / 2 ^ 44) 1) ∧
    unscale k4s (v2 (-10 / 2 ^ 44) 1) = v2 (-10) 1 ∧
    PassesAll tau (scaleBounds k4s k4lo) (scaleBounds k4s k4hi)
        (fun i => scaleRow (k4rho i) k4s (k4A i))
        (fun i => scaleRowBound (k4rho i) (k4rl i)) (fun i => scaleRowBound (k4rho i) (k4ru i))
        (scaleCost k4s k4c) (v2 (-10 / 2 ^ 44) 1) := by
  have e0 : (-10 : Rat) / 2 ^ 44 < 0 := by grind
  have e1 : -(1 / 10 ^ 7) ≤ (-10 : Rat) / 2 ^ 44 := by grind
  have e2 : (0 : Rat) < 1 / 2 ^ 44 := by grind
  refine ⟨?_, fun i => ?_, ⟨?_, ⟨1, ?_⟩⟩, ?_, ⟨cols_lower_of_ge ?_,
    cols_upper_of_none (fun j => scaleBounds_none (ob2_none_none j)), ?_⟩, fun i => ?_⟩
  -- s > 0
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold k4s; rw [v2_zero]; grind
    · unfold k4s; rw [v2_one]; grind
  -- ρ > 0
  · unfold k4rho; exact e2
  -- Normalized (−10/2⁴⁴, 1)
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · rw [v2_one]; unfold qabs; grind
  -- unscale
  · unfold k4s; rw [unscale_v2]; congr 1 <;> grind
  -- column tests, lower bounds
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  -- objective test
  · unfold k4s k4c tau
    rw [scaleCost_v2, dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind
  -- the row test
  · unfold k4rho k4s k4A
    simp only [scaleRow_v2]
    refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
      fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
    · rw [dot_v2]; grind
    · rw [dot_v2]; grind

/-! ### K5. A copy with factors of 1 is the problem itself -/

/-- K5. With column factors `s = 1` and row factors `ρ = 1` (for any `n`, `m`): `unscale`,
`scaleCost`, `scaleBounds`, `scaleRow 1 s` and `scaleRowBound 1` change nothing, and therefore,
for every `τ`, a direction passes the toleranced rule on the copy exactly when the direction it
stands for passes it on the problem itself. -/
theorem k5_unit_factors {n m : Nat} (s : Fin n → Rat) (ρ : Fin m → Rat)
    (hs : s = fun _ => 1) (hρ : ρ = fun _ => 1) :
    (∀ r : Fin n → Rat, unscale s r = r) ∧
    (∀ c : Fin n → Rat, scaleCost s c = c) ∧
    (∀ b : Fin n → Option Rat, scaleBounds s b = b) ∧
    (∀ a : Fin n → Rat, scaleRow 1 s a = a) ∧
    (∀ b : Option Rat, scaleRowBound 1 b = b) ∧
    (∀ (τ : Rat) (lo hi : Fin n → Option Rat) (A : Fin m → Fin n → Rat)
        (rl ru : Fin m → Option Rat) (c r : Fin n → Rat),
      PassesAll τ (scaleBounds s lo) (scaleBounds s hi) (fun i => scaleRow (ρ i) s (A i))
          (fun i => scaleRowBound (ρ i) (rl i)) (fun i => scaleRowBound (ρ i) (ru i))
          (scaleCost s c) r ↔
        PassesAll τ lo hi A rl ru c (unscale s r)) := by
  subst hs hρ
  have hu : ∀ r : Fin n → Rat, unscale (fun _ => 1) r = r := by
    intro r; funext j; simp only [unscale]; grind
  have hc : ∀ c : Fin n → Rat, scaleCost (fun _ => 1) c = c := by
    intro c; funext j; simp only [scaleCost]; grind
  have hb : ∀ b : Fin n → Option Rat, scaleBounds (fun _ => 1) b = b := by
    intro b; funext j; simp only [scaleBounds]
    cases b j with
    | none => rfl
    | some v => simp only [Option.map_some, Option.some.injEq]; grind
  have ha : ∀ a : Fin n → Rat, scaleRow 1 (fun _ => 1) a = a := by
    intro a; funext j; simp only [scaleRow]; grind
  have hrb : ∀ b : Option Rat, scaleRowBound 1 b = b := by
    intro b
    cases b with
    | none => rfl
    | some v => simp [scaleRowBound]
  refine ⟨hu, hc, hb, ha, hrb, fun τ lo hi A rl ru c r => ?_⟩
  simp only [hu, hc, hb, ha, hrb]

/-! ## L. An empty column that improves the objective forever

A presolve removes a column that has no entry in any row.  If that column improves the
objective without limit (no upper bound and `c_j < 0`, or no lower bound and `c_j > 0`), then
any feasible point of the problem stays feasible along that column alone, and the problem is
unbounded. -/

/-- Helper: a sum whose terms vanish away from `j` is its term at `j`. -/
theorem sumN_single : ∀ (n : Nat) (f : Fin n → Rat) (j : Fin n),
    (∀ k, k ≠ j → f k = 0) → sumN n f = f j := by
  intro n
  induction n with
  | zero => intro f j; exact j.elim0
  | succ n ih =>
    intro f j h
    simp only [sumN]
    by_cases hj : j.val < n
    · have e := ih (fun i => f i.castSucc) ⟨j.val, hj⟩ (by
        intro k hk
        apply h
        intro hkj
        apply hk
        apply Fin.ext
        have := congrArg Fin.val hkj
        simp at this
        exact this)
      have hl : f (Fin.last n) = 0 := h _ (by
        intro hlj
        have := congrArg Fin.val hlj
        simp at this
        omega)
      have hjc : (⟨j.val, hj⟩ : Fin n).castSucc = j := Fin.ext rfl
      rw [e, hl, hjc]
      grind
    · have hjl : j = Fin.last n := Fin.ext (by have := j.isLt; simp; omega)
      have hz : (fun i : Fin n => f i.castSucc) = fun _ => 0 := by
        funext i
        apply h
        intro hij
        have := congrArg Fin.val hij
        have := i.isLt
        simp at *
        omega
      rw [hz, sumN_zero, hjl]
      grind

/-- Helper: the row sum along `t` times the unit direction of column `j` is `a_j · t`. -/
theorem dot_unit {n : Nat} (a : Fin n → Rat) (j : Fin n) (t : Rat) :
    dot a (fun k => if k = j then t else 0) = a j * t := by
  unfold dot
  rw [sumN_single n _ j (fun k hk => by simp [hk])]
  simp

/-- L1 (falling). An empty column (`A i j = 0` in every row) without an upper bound and with
`c_j < 0`: from a feasible point, the unit direction of column `j` is an exact ray, and the
problem is unbounded. -/
theorem unbounded_of_empty_falling_column {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c x : Fin n → Rat} {j : Fin n}
    (hx : Feasible lo hi A rl ru x) (hA : ∀ i, A i j = 0) (hhi : hi j = none) (hc : c j < 0) :
    ExactRay lo hi A rl ru c (fun k => if k = j then 1 else 0) ∧
    ∀ M : Rat, ∃ y, Feasible lo hi A rl ru y ∧ dot c y < M := by
  have hr : ExactRay lo hi A rl ru c (fun k => if k = j then 1 else 0) := by
    refine ⟨fun k => ⟨fun l _ => ?_, fun u hu => ?_⟩, fun i => ⟨fun l _ => ?_, fun u _ => ?_⟩, ?_⟩
    · by_cases hk : k = j
      · simp only [hk]; grind
      · simp [hk]
    · by_cases hk : k = j
      · subst hk; rw [hhi] at hu; cases hu
      · simp [hk]
    · rw [dot_unit, hA i]; grind
    · rw [dot_unit, hA i]; grind
    · rw [dot_unit]; grind
  exact ⟨hr, unbounded_of_exactRay hx hr⟩

/-- L1 (rising). The mirror image: an empty column without a lower bound and with `c_j > 0`:
the negative unit direction of column `j` is an exact ray, and the problem is unbounded. -/
theorem unbounded_of_empty_rising_column {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c x : Fin n → Rat} {j : Fin n}
    (hx : Feasible lo hi A rl ru x) (hA : ∀ i, A i j = 0) (hlo : lo j = none) (hc : 0 < c j) :
    ExactRay lo hi A rl ru c (fun k => if k = j then -1 else 0) ∧
    ∀ M : Rat, ∃ y, Feasible lo hi A rl ru y ∧ dot c y < M := by
  have hr : ExactRay lo hi A rl ru c (fun k => if k = j then -1 else 0) := by
    refine ⟨fun k => ⟨fun l hl => ?_, fun u _ => ?_⟩, fun i => ⟨fun l _ => ?_, fun u _ => ?_⟩, ?_⟩
    · by_cases hk : k = j
      · subst hk; rw [hlo] at hl; cases hl
      · simp [hk]
    · by_cases hk : k = j
      · simp only [hk]; grind
      · simp [hk]
    · rw [dot_unit, hA i]; grind
    · rw [dot_unit, hA i]; grind
    · rw [dot_unit]; grind
  exact ⟨hr, unbounded_of_exactRay hx hr⟩

/-! ### L2. The instance of the test: `min −10⁻⁵·x − z`, `−1000x + y = 0`, `x, y, z ≥ 0` -/

/-- Helper: a three-entry direction with all entries `≥ 0` meets the column conditions of
`x, y, z ≥ 0`. -/
theorem pos3_recedes (r : Fin 3 → Rat) (h0 : 0 ≤ r 0) (h1 : 0 ≤ r 1) (h2 : 0 ≤ r 2) :
    Recedes (ob3 (some 0) (some 0) (some 0)) (ob3 none none none) r := by
  intro j
  refine ⟨fun l _ => ?_, fun u hu => by rw [ob3_none_none] at hu; cases hu⟩
  rcases fin3 j with rfl | rfl | rfl
  · exact h0
  · exact h1
  · exact h2

/-- L2 data: `x, y, z ≥ 0`. -/
def l5lo : Fin 3 → Option Rat := ob3 (some 0) (some 0) (some 0)
/-- L2 data: no upper bounds. -/
def l5hi : Fin 3 → Option Rat := ob3 none none none
/-- L2 data: `c = (−10⁻⁵, 0, −1)`. -/
def l5c : Fin 3 → Rat := v3 (-1 / 10 ^ 5) 0 (-1)
/-- L2 data: the one row `(−1000, 1, 0)`; column `z` is empty. -/
def l5A : Fin 1 → Fin 3 → Rat := fun _ => v3 (-1000) 1 0
/-- L2 data: the row's lower bound 0. -/
def l5rl : Fin 1 → Option Rat := fun _ => some 0
/-- L2 data: the row's upper bound 0 (so it is the equality `−1000x + y = 0`). -/
def l5ru : Fin 1 → Option Rat := fun _ => some 0

/-- L2 (a). `(0, 0, 0)` is feasible, `(0, 0, 1)` (along the empty column `z`) is an exact ray,
and P5 is unbounded. -/
theorem l2a_unbounded_along_the_empty_column :
    Feasible l5lo l5hi l5A l5rl l5ru (v3 0 0 0) ∧
    ExactRay l5lo l5hi l5A l5rl l5ru l5c (v3 0 0 1) ∧
    ∀ M : Rat, ∃ x, Feasible l5lo l5hi l5A l5rl l5ru x ∧ dot l5c x < M := by
  have hx : Feasible l5lo l5hi l5A l5rl l5ru (v3 0 0 0) := by
    refine ⟨pos3_within _ (by rw [v3_zero]; grind) (by rw [v3_one]; grind)
      (by rw [v3_two]; grind), fun i => ?_⟩
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · simp only [l5rl] at hl; cases hl
      unfold l5A; rw [dot_v3]; grind
    · simp only [l5ru] at hu; cases hu
      unfold l5A; rw [dot_v3]; grind
  have hr : ExactRay l5lo l5hi l5A l5rl l5ru l5c (v3 0 0 1) := by
    refine ⟨pos3_recedes _ (by rw [v3_zero]; grind) (by rw [v3_one]; grind)
      (by rw [v3_two]; grind), fun i => ⟨fun l _ => ?_, fun u _ => ?_⟩, ?_⟩
    · unfold l5A; rw [dot_v3]; grind
    · unfold l5A; rw [dot_v3]; grind
    · unfold l5c; rw [dot_v3]; grind
  exact ⟨hx, hr, unbounded_of_exactRay hx hr⟩

/-- L2 (b). `(0, 0, 1)` has max-norm 1 and passes the whole toleranced rule on P5. -/
theorem l2b_the_empty_column_passes :
    Normalized (v3 0 0 1) ∧ PassesAll tau l5lo l5hi l5A l5rl l5ru l5c (v3 0 0 1) := by
  refine ⟨⟨?_, ⟨2, by rw [v3_two]; unfold qabs; grind⟩⟩,
    ⟨⟨cols_lower_of_ge ?_, cols_upper_of_none ob3_none_none, ?_⟩, fun i => ?_⟩⟩
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero]; unfold qabs; grind
    · rw [v3_one]; unfold qabs; grind
    · rw [v3_two]; unfold qabs; grind
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero, tau]; grind
    · rw [v3_one, tau]; grind
    · rw [v3_two, tau]; grind
  · unfold l5c tau
    rw [dot_v3, absdot_v3, Rat.max_def]
    unfold qabs
    grind
  · refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
      fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
    · unfold l5A; rw [dot_v3]; grind
    · unfold l5A; rw [dot_v3]; grind

/-- L2 (c). `(1, 1000, 0)` is also an exact ray of P5, but its max-norm-1 form
`(1/1000, 1, 0)` fails the toleranced rule on P5.  The failing test is the objective's
(`cᵀr = −10⁻⁸` is not below `−τ·max(1, Σ_j |c_j r_j|) = −10⁻⁷`); the column tests and the row
test hold. -/
theorem l2c_the_other_ray_fails :
    ExactRay l5lo l5hi l5A l5rl l5ru l5c (v3 1 1000 0) ∧
    scale (1 / 1000) (v3 1 1000 0) = v3 (1 / 1000) 1 0 ∧
    Normalized (v3 (1 / 1000) 1 0) ∧
    ¬ PassesAll tau l5lo l5hi l5A l5rl l5ru l5c (v3 (1 / 1000) 1 0) ∧
    -- the failing test: the objective's
    ¬ (dot l5c (v3 (1 / 1000) 1 0) < -tau * max 1 (absdot l5c (v3 (1 / 1000) 1 0))) ∧
    -- the column tests hold
    (∀ j, ∀ l, l5lo j = some l → -tau ≤ v3 (1 / 1000) 1 0 j) ∧
    (∀ j, ∀ u, l5hi j = some u → v3 (1 / 1000) 1 0 j ≤ tau) ∧
    -- the row test holds
    (∀ i, RowPasses tau (l5A i) (l5rl i) (l5ru i) (v3 (1 / 1000) 1 0)) := by
  have e0 : (0 : Rat) < 1 / 1000 := by grind
  have e1 : (1 : Rat) / 1000 ≤ 1 := by grind
  have e2 : (1 : Rat) / 10 ^ 5 * (1 / 1000) < 1 / 10 ^ 7 := by grind
  have e3 : (0 : Rat) < 1 / 10 ^ 5 * (1 / 1000) := by grind
  have e4 : (1 : Rat) / 10 ^ 5 * (1 / 1000) ≤ 1 := by grind
  have hobj : ¬ (dot l5c (v3 (1 / 1000) 1 0) <
      -tau * max 1 (absdot l5c (v3 (1 / 1000) 1 0))) := by
    intro h
    unfold l5c tau at h
    rw [dot_v3, absdot_v3, Rat.max_def] at h
    unfold qabs at h
    grind
  refine ⟨⟨pos3_recedes _ (by rw [v3_zero]; grind) (by rw [v3_one]; grind)
      (by rw [v3_two]; grind), fun i => ⟨fun l _ => ?_, fun u _ => ?_⟩, ?_⟩,
    ?_, ⟨?_, ⟨1, ?_⟩⟩, fun h => hobj h.1.2.2, hobj, cols_lower_of_ge ?_,
    cols_upper_of_none ob3_none_none, fun i => ?_⟩
  -- (1, 1000, 0) is an exact ray
  · unfold l5A; rw [dot_v3]; grind
  · unfold l5A; rw [dot_v3]; grind
  · unfold l5c; rw [dot_v3]; grind
  -- rescaled to max-norm 1
  · funext j
    rcases fin3 j with rfl | rfl | rfl
    · simp only [scale]; rw [v3_zero, v3_zero]; grind
    · simp only [scale]; rw [v3_one, v3_one]; grind
    · simp only [scale]; rw [v3_two, v3_two]; grind
  -- Normalized (1/1000, 1, 0)
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero]; unfold qabs; grind
    · rw [v3_one]; unfold qabs; grind
    · rw [v3_two]; unfold qabs; grind
  · rw [v3_one]; unfold qabs; grind
  -- column tests, lower bounds
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero, tau]; grind
    · rw [v3_one, tau]; grind
    · rw [v3_two, tau]; grind
  -- the row test
  · refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
      fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
    · unfold l5A; rw [dot_v3]; grind
    · unfold l5A; rw [dot_v3]; grind

/-! ## M. Presolve and postsolve: what a ray of the reduced problem says about the problem as given

The reduced problem is written in the index space of the problem as given: same matrix `A` and
costs `c`, column bounds `lo2 hi2` (the bounds at the end of presolve), row bounds `rl2 ru2`
(`none` on a removed row or a relaxed side), and a direction `r` with `r j = 0` on every removed
column. -/

/-! ### M0. Helpers -/

/-- M0. A sum of nonnegative terms is nonnegative. -/
theorem sumN_nonneg : ∀ (n : Nat) (f : Fin n → Rat), (∀ j, 0 ≤ f j) → 0 ≤ sumN n f := by
  intro n
  induction n with
  | zero => intro f _; show (0 : Rat) ≤ 0; grind
  | succ n ih =>
    intro f h
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    grind

/-- M0. A sum of nonnegative terms that is `≤ 0` has every term `0`. -/
theorem sumN_eq_zero_terms : ∀ (n : Nat) (f : Fin n → Rat), (∀ j, 0 ≤ f j) → sumN n f ≤ 0 →
    ∀ j, f j = 0 := by
  intro n
  induction n with
  | zero => intro f _ _ j; exact j.elim0
  | succ n ih =>
    intro f h hs j
    simp only [sumN] at hs
    have h1 := sumN_nonneg n (fun i => f i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    have hl : f (Fin.last n) = 0 := by grind
    have hc := ih (fun i => f i.castSucc) (fun i => h i.castSucc) (by grind)
    by_cases hj : j.val < n
    · have e : (⟨j.val, hj⟩ : Fin n).castSucc = j := Fin.ext rfl
      have := hc ⟨j.val, hj⟩
      rw [e] at this
      exact this
    · have hjl : j = Fin.last n := Fin.ext (by have := j.isLt; simp; omega)
      rw [hjl]; exact hl

/-- Helper: a product whose factors have matching signs (`r ≥ 0` where `a > 0`, `r ≤ 0` where
`a < 0`) is nonnegative. -/
theorem mul_nonneg_of_signs {a r : Rat} (hp : 0 < a → 0 ≤ r) (hn : a < 0 → r ≤ 0) :
    0 ≤ a * r := by
  by_cases h : a < 0
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -r by have := hn h; grind)
    grind
  · by_cases h' : 0 < a
    · exact Rat.mul_nonneg (by grind) (hp h')
    · have : a = 0 := by grind
      subst this; grind

/-- Helper: a product whose factors have opposite signs (`r ≤ 0` where `a > 0`, `r ≥ 0` where
`a < 0`) is nonpositive. -/
theorem mul_nonpos_of_signs {a r : Rat} (hp : 0 < a → r ≤ 0) (hn : a < 0 → 0 ≤ r) :
    a * r ≤ 0 := by
  have := mul_nonneg_of_signs (a := a) (r := -r) (fun h => by have := hp h; grind)
    (fun h => by have := hn h; grind)
  grind

/-- Helper: a sum of nonpositive terms is nonpositive. -/
theorem sumN_nonpos (n : Nat) (f : Fin n → Rat) (h : ∀ j, f j ≤ 0) : sumN n f ≤ 0 := by
  have hm := sumN_mul n (-1) f
  have hn := sumN_nonneg n (fun j => -1 * f j) (fun j => by have := h j; grind)
  grind

/-! ### M1. A row side that the column bounds imply -/

/-- The lower side of row `a` is implied, for directions, by the presence of column bounds:
every column with a positive entry is removed (`r j = 0`) or has a lower bound, every column
with a negative entry is removed or has an upper bound. -/
def ImpliedLower {n : Nat} (lo2 hi2 : Fin n → Option Rat) (a r : Fin n → Rat) : Prop :=
  (∀ j, 0 < a j → r j = 0 ∨ ∃ l, lo2 j = some l) ∧
  (∀ j, a j < 0 → r j = 0 ∨ ∃ u, hi2 j = some u)

/-- The upper side of row `a` is implied, for directions, by the presence of column bounds:
every column with a positive entry is removed or has an upper bound, every column with a
negative entry is removed or has a lower bound. -/
def ImpliedUpper {n : Nat} (lo2 hi2 : Fin n → Option Rat) (a r : Fin n → Rat) : Prop :=
  (∀ j, 0 < a j → r j = 0 ∨ ∃ u, hi2 j = some u) ∧
  (∀ j, a j < 0 → r j = 0 ∨ ∃ l, lo2 j = some l)

/-- M1 (lower). Along a direction that meets the column conditions, an implied lower side
holds exactly: `aᵀr ≥ 0`. -/
theorem dot_nonneg_of_implied_lower {n : Nat} {lo2 hi2 : Fin n → Option Rat} {a r : Fin n → Rat}
    (hr : Recedes lo2 hi2 r) (h : ImpliedLower lo2 hi2 a r) : 0 ≤ dot a r := by
  unfold dot
  apply sumN_nonneg
  intro j
  apply mul_nonneg_of_signs
  · intro hp
    rcases h.1 j hp with h0 | ⟨l, hl⟩
    · rw [h0]; grind
    · exact (hr j).1 l hl
  · intro hn
    rcases h.2 j hn with h0 | ⟨u, hu⟩
    · rw [h0]; grind
    · exact (hr j).2 u hu

/-- M1 (upper). Along a direction that meets the column conditions, an implied upper side
holds exactly: `aᵀr ≤ 0`. -/
theorem dot_nonpos_of_implied_upper {n : Nat} {lo2 hi2 : Fin n → Option Rat} {a r : Fin n → Rat}
    (hr : Recedes lo2 hi2 r) (h : ImpliedUpper lo2 hi2 a r) : dot a r ≤ 0 := by
  unfold dot
  apply sumN_nonpos
  intro j
  apply mul_nonpos_of_signs
  · intro hp
    rcases h.1 j hp with h0 | ⟨u, hu⟩
    · rw [h0]; grind
    · exact (hr j).2 u hu
  · intro hn
    rcases h.2 j hn with h0 | ⟨l, hl⟩
    · rw [h0]; grind
    · exact (hr j).1 l hl

/-! ### M2. The postsolve theorem -/

/-- M2. An exact ray of the reduced problem (with `0` in every removed column) is an exact ray
of the problem as given, when every column bound of the problem as given is still present in
the reduced one or its column is removed, and every row side of the problem as given is still
present in the reduced one or implied by the reduced column bounds. -/
theorem exactRay_of_reduced {n m : Nat} {lo hi lo2 hi2 : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru rl2 ru2 : Fin m → Option Rat} {c r : Fin n → Rat}
    (hlo : ∀ j l, lo j = some l → r j = 0 ∨ ∃ l2, lo2 j = some l2)
    (hhi : ∀ j u, hi j = some u → r j = 0 ∨ ∃ u2, hi2 j = some u2)
    (hrl : ∀ i l, rl i = some l → (∃ l2, rl2 i = some l2) ∨ ImpliedLower lo2 hi2 (A i) r)
    (hru : ∀ i u, ru i = some u → (∃ u2, ru2 i = some u2) ∨ ImpliedUpper lo2 hi2 (A i) r)
    (h : ExactRay lo2 hi2 A rl2 ru2 c r) :
    ExactRay lo hi A rl ru c r := by
  obtain ⟨hr, hrows, hc⟩ := h
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩, hc⟩
  · rcases hlo j l hl with h0 | ⟨l2, hl2⟩
    · rw [h0]; grind
    · exact (hr j).1 l2 hl2
  · rcases hhi j u hu with h0 | ⟨u2, hu2⟩
    · rw [h0]; grind
    · exact (hr j).2 u2 hu2
  · rcases hrl i l hl with ⟨l2, hl2⟩ | hi
    · exact (hrows i).1 l2 hl2
    · exact dot_nonneg_of_implied_lower hr hi
  · rcases hru i u hu with ⟨u2, hu2⟩ | hi
    · exact (hrows i).2 u2 hu2
    · exact dot_nonpos_of_implied_upper hr hi

/-! ### M3. Each presolve rule gives the hypothesis of M2 -/

/-- M3 (empty row). Both sides of an empty row are implied. -/
theorem implied_of_empty_row {n : Nat} (lo2 hi2 : Fin n → Option Rat) {a : Fin n → Rat}
    (r : Fin n → Rat) (ha : ∀ j, a j = 0) :
    ImpliedLower lo2 hi2 a r ∧ ImpliedUpper lo2 hi2 a r := by
  refine ⟨⟨fun j hj => ?_, fun j hj => ?_⟩, ⟨fun j hj => ?_, fun j hj => ?_⟩⟩ <;>
    (rw [ha j] at hj; grind)

/-- M3 (singleton row, lower side). A row whose only column that is not removed is `k`: its
lower side is implied when the bound it gives column `k` is present. -/
theorem impliedLower_of_singleton_row {n : Nat} {lo2 hi2 : Fin n → Option Rat} {a r : Fin n → Rat}
    {k : Fin n} (hk : ∀ j, j ≠ k → a j = 0 ∨ r j = 0)
    (hpos : 0 < a k → ∃ l, lo2 k = some l) (hneg : a k < 0 → ∃ u, hi2 k = some u) :
    ImpliedLower lo2 hi2 a r := by
  refine ⟨fun j hj => ?_, fun j hj => ?_⟩
  · by_cases hjk : j = k
    · subst hjk; exact Or.inr (hpos hj)
    · rcases hk j hjk with h0 | h0
      · rw [h0] at hj; grind
      · exact Or.inl h0
  · by_cases hjk : j = k
    · subst hjk; exact Or.inr (hneg hj)
    · rcases hk j hjk with h0 | h0
      · rw [h0] at hj; grind
      · exact Or.inl h0

/-- M3 (singleton row, upper side). -/
theorem impliedUpper_of_singleton_row {n : Nat} {lo2 hi2 : Fin n → Option Rat} {a r : Fin n → Rat}
    {k : Fin n} (hk : ∀ j, j ≠ k → a j = 0 ∨ r j = 0)
    (hpos : 0 < a k → ∃ u, hi2 k = some u) (hneg : a k < 0 → ∃ l, lo2 k = some l) :
    ImpliedUpper lo2 hi2 a r := by
  refine ⟨fun j hj => ?_, fun j hj => ?_⟩
  · by_cases hjk : j = k
    · subst hjk; exact Or.inr (hpos hj)
    · rcases hk j hjk with h0 | h0
      · rw [h0] at hj; grind
      · exact Or.inl h0
  · by_cases hjk : j = k
    · subst hjk; exact Or.inr (hneg hj)
    · rcases hk j hjk with h0 | h0
      · rw [h0] at hj; grind
      · exact Or.inl h0

/-- M3 (what is left of a forcing row). A row all of whose columns were removed has both sides
implied. -/
theorem implied_of_removed_columns {n : Nat} (lo2 hi2 : Fin n → Option Rat) {a r : Fin n → Rat}
    (h : ∀ j, a j = 0 ∨ r j = 0) :
    ImpliedLower lo2 hi2 a r ∧ ImpliedUpper lo2 hi2 a r := by
  refine ⟨⟨fun j hj => ?_, fun j hj => ?_⟩, ⟨fun j hj => ?_, fun j hj => ?_⟩⟩ <;>
    (rcases h j with h0 | h0
     · rw [h0] at hj; grind
     · exact Or.inl h0)

/-! ### M4. A forcing row carries no ray -/

/-- M4 (upper side). In the problem as given, a row with an upper side and a finite minimum
activity lets no exact ray move any of its columns. -/
theorem forcing_upper_no_ray {n : Nat} {lo hi : Fin n → Option Rat} {a r : Fin n → Rat}
    (hr : Recedes lo hi r)
    (hpos : ∀ j, 0 < a j → ∃ l, lo j = some l) (hneg : ∀ j, a j < 0 → ∃ u, hi j = some u)
    (hrow : dot a r ≤ 0) :
    ∀ j, a j ≠ 0 → r j = 0 := by
  have hterm : ∀ j, 0 ≤ a j * r j := by
    intro j
    apply mul_nonneg_of_signs
    · intro hp; obtain ⟨l, hl⟩ := hpos j hp; exact (hr j).1 l hl
    · intro hn; obtain ⟨u, hu⟩ := hneg j hn; exact (hr j).2 u hu
  have hz := sumN_eq_zero_terms n (fun j => a j * r j) hterm hrow
  intro j hj
  have h0 : a j * r j = 0 := hz j
  rcases Rat.mul_eq_zero.mp h0 with h | h
  · exact absurd h hj
  · exact h

/-- M4 (lower side). In the problem as given, a row with a lower side and a finite maximum
activity lets no exact ray move any of its columns. -/
theorem forcing_lower_no_ray {n : Nat} {lo hi : Fin n → Option Rat} {a r : Fin n → Rat}
    (hr : Recedes lo hi r)
    (hpos : ∀ j, 0 < a j → ∃ u, hi j = some u) (hneg : ∀ j, a j < 0 → ∃ l, lo j = some l)
    (hrow : 0 ≤ dot a r) :
    ∀ j, a j ≠ 0 → r j = 0 := by
  have hterm : ∀ j, 0 ≤ -1 * (a j * r j) := by
    intro j
    have := mul_nonpos_of_signs (a := a j) (r := r j)
      (fun hp => by obtain ⟨u, hu⟩ := hpos j hp; exact (hr j).2 u hu)
      (fun hn => by obtain ⟨l, hl⟩ := hneg j hn; exact (hr j).1 l hl)
    grind
  have hm := sumN_mul n (-1) (fun j => a j * r j)
  have hz := sumN_eq_zero_terms n (fun j => -1 * (a j * r j)) hterm (by unfold dot at hrow; grind)
  intro j hj
  have h0 : a j * r j = 0 := by have := hz j; grind
  rcases Rat.mul_eq_zero.mp h0 with h | h
  · exact absurd h hj
  · exact h

/-! ### M5. The toleranced rule does not carry over from the reduced problem

P6: `min −x`, `x, y ≥ 0`, row 0: `10⁴·y ≥ 0` (a singleton row, removed by presolve), row 1:
`(5/10⁸)·x + y = 1`. -/

/-- M5 data: `x, y ≥ 0`. -/
def m5lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- M5 data: no upper bounds. -/
def m5hi : Fin 2 → Option Rat := ob2 none none
/-- M5 data: `c = (−1, 0)`. -/
def m5c : Fin 2 → Rat := v2 (-1) 0
/-- M5 data: row 0 is `(0, 10⁴)`, row 1 is `(5/10⁸, 1)`. -/
def m5A : Fin 2 → Fin 2 → Rat := rows2 (v2 0 (10 ^ 4)) (v2 (5 / 10 ^ 8) 1)
/-- M5 data, as given: row 0 has the lower bound 0, row 1 the lower bound 1. -/
def m5rl : Fin 2 → Option Rat := ob2 (some 0) (some 1)
/-- M5 data, as given: row 1 has the upper bound 1 (so it is an equality). -/
def m5ru : Fin 2 → Option Rat := ob2 none (some 1)
/-- M5 data, reduced: row 0 removed. -/
def m5rl2 : Fin 2 → Option Rat := ob2 none (some 1)
/-- M5 data, reduced: row 0 removed. -/
def m5ru2 : Fin 2 → Option Rat := ob2 none (some 1)
/-- M5 direction: `r = (1, −5/10⁸)`. -/
def m5r : Fin 2 → Rat := v2 1 (-5 / 10 ^ 8)

/-- Helper: row 1's bound `x ≤ 2·10⁷` on every point that meets row 1 and `y ≥ 0`, giving
objective `≥ −2·10⁷`. -/
theorem m5_lower_of_row1 (x : Fin 2 → Rat) (hy : 0 ≤ x 1)
    (hrow : dot (v2 (5 / 10 ^ 8) 1) x ≤ 1) : -(2 * 10 ^ 7) ≤ dot m5c x := by
  rw [dot_v2_left] at hrow
  unfold m5c; rw [dot_v2_left]
  grind

/-- M5 (a). P6 has a feasible point, `(0, 1)`, and its objective is `≥ −2·10⁷` on every
feasible point, both as given and reduced. -/
theorem m5a_bounded :
    Feasible m5lo m5hi m5A m5rl m5ru (v2 0 1) ∧
    (∀ x, Feasible m5lo m5hi m5A m5rl m5ru x → -(2 * 10 ^ 7) ≤ dot m5c x) ∧
    (∀ x, Feasible m5lo m5hi m5A m5rl2 m5ru2 x → -(2 * 10 ^ 7) ≤ dot m5c x) := by
  refine ⟨⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩,
    fun x hx => ?_, fun x hx => ?_⟩
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m5rl, ob2_zero] at hl; cases hl
        unfold m5A; rw [rows2_zero, dot_v2]; grind
      · rw [m5ru, ob2_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m5rl, ob2_one] at hl; cases hl
        unfold m5A; rw [rows2_one, dot_v2]; grind
      · rw [m5ru, ob2_one] at hu; cases hu
        unfold m5A; rw [rows2_one, dot_v2]; grind
  · exact m5_lower_of_row1 x ((hx.1 1).1 0 rfl) ((hx.2 1).2 1 rfl)
  · exact m5_lower_of_row1 x ((hx.1 1).1 0 rfl) ((hx.2 1).2 1 rfl)

/-- Helper: the column and objective tests of the toleranced rule hold for `m5r` on P6 (the
column bounds are the same as given and reduced). -/
theorem m5_passes : Passes tau m5lo m5hi m5c m5r := by
  refine ⟨cols_lower_of_ge ?_, cols_upper_of_none ob2_none_none, ?_⟩
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold m5r; rw [v2_zero, tau]; grind
    · unfold m5r; rw [v2_one, tau]; grind
  · unfold m5c m5r tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind

/-- Helper: row 1's test holds for `m5r` (its sum along `m5r` is `0`). -/
theorem m5_row1 (rl ru : Option Rat) : RowPasses tau (m5A 1) rl ru m5r := by
  have hd : dot (m5A 1) m5r = 0 := by
    unfold m5A m5r; rw [rows2_one, dot_v2]; grind
  refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_, fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
  · rw [hd]; grind
  · rw [hd]; grind

/-- M5 (b). `m5r` has max-norm 1 and passes the whole toleranced rule on the reduced P6. -/
theorem m5b_passes_reduced :
    Normalized m5r ∧ PassesAll tau m5lo m5hi m5A m5rl2 m5ru2 m5c m5r := by
  refine ⟨⟨?_, ⟨0, ?_⟩⟩, m5_passes, fun i => ?_⟩
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold m5r; rw [v2_zero]; unfold qabs; grind
    · unfold m5r; rw [v2_one]; unfold qabs; grind
  · unfold m5r; rw [v2_zero]; unfold qabs; grind
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m5rl2, ob2_zero] at hl; cases hl
      · rw [m5ru2, ob2_zero] at hu; cases hu
    · exact m5_row1 _ _

/-- M5 (c). `m5r` fails the toleranced rule on P6 as given.  The failing test is the lower side
of row 0 alone: its sum along `m5r` is `−5/10⁴`, below `−τ·max(1, Σ_j |a_j r_j|) = −10⁻⁷`; the
column and objective tests and row 1's test hold. -/
theorem m5c_fails_given :
    ¬ PassesAll tau m5lo m5hi m5A m5rl m5ru m5c m5r ∧
    dot (m5A 0) m5r = -5 / 10 ^ 4 ∧
    ¬ (-tau * max 1 (absdot (m5A 0) m5r) ≤ dot (m5A 0) m5r) ∧
    Passes tau m5lo m5hi m5c m5r ∧
    RowPasses tau (m5A 1) (m5rl 1) (m5ru 1) m5r := by
  have hd : dot (m5A 0) m5r = -5 / 10 ^ 4 := by
    unfold m5A m5r; rw [rows2_zero, dot_v2]; grind
  have hlt : ¬ (-tau * max 1 (absdot (m5A 0) m5r) ≤ dot (m5A 0) m5r) := by
    intro h
    unfold m5A m5r tau at h
    rw [rows2_zero, dot_v2, absdot_v2, Rat.max_def] at h
    unfold qabs at h
    grind
  refine ⟨fun h => hlt ((h.2 0).1 0 rfl), hd, hlt, m5_passes, m5_row1 _ _⟩

/-- M5 (d). The four structural hypotheses of M2 hold for P6 as given and reduced, with this
direction (and `lo2 = m5lo`, `hi2 = m5hi`), and the direction is not an exact ray (it meets
the column condition `y ≥ 0` with `r_y = −5/10⁸ < 0`), so M2 says nothing about it. -/
theorem m5d_hypotheses_of_m2 :
    (∀ j l, m5lo j = some l → m5r j = 0 ∨ ∃ l2, m5lo j = some l2) ∧
    (∀ j u, m5hi j = some u → m5r j = 0 ∨ ∃ u2, m5hi j = some u2) ∧
    (∀ i l, m5rl i = some l → (∃ l2, m5rl2 i = some l2) ∨ ImpliedLower m5lo m5hi (m5A i) m5r) ∧
    (∀ i u, m5ru i = some u → (∃ u2, m5ru2 i = some u2) ∨ ImpliedUpper m5lo m5hi (m5A i) m5r) ∧
    ¬ Recedes m5lo m5hi m5r := by
  refine ⟨fun j l hl => Or.inr ⟨l, hl⟩, fun j u hu => Or.inr ⟨u, hu⟩, fun i l hl => ?_,
    fun i u hu => ?_, fun h => ?_⟩
  · rcases fin2 i with rfl | rfl
    · -- row 0, `(0, 10⁴)`: its one positive entry is in column 1, which has a lower bound
      refine Or.inr ⟨fun j hj => ?_, fun j hj => ?_⟩
      · rcases fin2 j with rfl | rfl
        · unfold m5A at hj; rw [rows2_zero, v2_zero] at hj; grind
        · exact Or.inr ⟨0, rfl⟩
      · rcases fin2 j with rfl | rfl
        · unfold m5A at hj; rw [rows2_zero, v2_zero] at hj; grind
        · unfold m5A at hj; rw [rows2_zero, v2_one] at hj; grind
    · exact Or.inl ⟨1, rfl⟩
  · rcases fin2 i with rfl | rfl
    · rw [m5ru, ob2_zero] at hu; cases hu
    · exact Or.inl ⟨1, rfl⟩
  · have := (h 1).1 0 rfl
    unfold m5r at this; rw [v2_one] at this
    grind

/-- M5 (e). The refutation: "a direction that passes the toleranced rule on the reduced
problem passes it on the problem as given" is false, even under the structural hypotheses
of M2 (with `lo2 = lo`, `hi2 = hi`). -/
theorem m5e_toleranced_rule_does_not_carry_over :
    ¬ (∀ (lo hi : Fin 2 → Option Rat) (A : Fin 2 → Fin 2 → Rat)
        (rl ru rl2 ru2 : Fin 2 → Option Rat) (c r : Fin 2 → Rat),
        (∀ j l, lo j = some l → r j = 0 ∨ ∃ l2, lo j = some l2) →
        (∀ j u, hi j = some u → r j = 0 ∨ ∃ u2, hi j = some u2) →
        (∀ i l, rl i = some l → (∃ l2, rl2 i = some l2) ∨ ImpliedLower lo hi (A i) r) →
        (∀ i u, ru i = some u → (∃ u2, ru2 i = some u2) ∨ ImpliedUpper lo hi (A i) r) →
        PassesAll tau lo hi A rl2 ru2 c r → PassesAll tau lo hi A rl ru c r) := by
  intro h
  obtain ⟨h1, h2, h3, h4, _⟩ := m5d_hypotheses_of_m2
  exact m5c_fails_given.1
    (h m5lo m5hi m5A m5rl m5ru m5rl2 m5ru2 m5c m5r h1 h2 h3 h4 m5b_passes_reduced.2)

/-! ### M6. A family of unbounded test models: one appended falling column -/

/-- `snoc v a`: the vector `v` with `a` appended as the last entry. -/
def snoc {α : Type} {n : Nat} (v : Fin n → α) (a : α) : Fin (n + 1) → α :=
  fun j => if h : j.val < n then v ⟨j.val, h⟩ else a

theorem snoc_castSucc {α : Type} {n : Nat} (v : Fin n → α) (a : α) (k : Fin n) :
    snoc v a k.castSucc = v k := by
  simp [snoc]

theorem snoc_last {α : Type} {n : Nat} (v : Fin n → α) (a : α) :
    snoc v a (Fin.last n) = a := by
  simp [snoc]

/-- Helper: every index of `Fin (n+1)` is a `castSucc` or the last one. -/
theorem fin_castSucc_or_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by have := j.isLt; simp; omega))

/-- Helper: `(a, b)ᵀ(x, y) = aᵀx + b·y`. -/
theorem dot_snoc {n : Nat} (a x : Fin n → Rat) (b y : Rat) :
    dot (snoc a b) (snoc x y) = dot a x + b * y := by
  unfold dot
  simp only [sumN, snoc_castSucc, snoc_last]

/-- M6. Append to a problem with a feasible point `x` one column `z` with lower bound `0`, no
upper bound, cost `cz < 0`, and entries `e i` with `0 ≤ e i` where row `i` has a lower bound
and `e i ≤ 0` where it has an upper bound.  Then `(x, 0)` is feasible, the unit vector of `z`
is an exact ray, and the new problem is unbounded. -/
theorem unbounded_of_appended_column {n m : Nat} {lo hi : Fin n → Option Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {c x : Fin n → Rat}
    (e : Fin m → Rat) (cz : Rat)
    (hx : Feasible lo hi A rl ru x)
    (hel : ∀ i l, rl i = some l → 0 ≤ e i) (heu : ∀ i u, ru i = some u → e i ≤ 0) (hcz : cz < 0) :
    Feasible (snoc lo (some 0)) (snoc hi none) (fun i => snoc (A i) (e i)) rl ru (snoc x 0) ∧
    ExactRay (snoc lo (some 0)) (snoc hi none) (fun i => snoc (A i) (e i)) rl ru (snoc c cz)
      (snoc (fun _ => (0 : Rat)) 1) ∧
    ∀ M : Rat, ∃ y, Feasible (snoc lo (some 0)) (snoc hi none) (fun i => snoc (A i) (e i)) rl ru y ∧
      dot (snoc c cz) y < M := by
  have hf : Feasible (snoc lo (some 0)) (snoc hi none) (fun i => snoc (A i) (e i)) rl ru
      (snoc x 0) := by
    refine ⟨fun j => ?_, fun i => ?_⟩
    · rcases fin_castSucc_or_last j with ⟨k, rfl⟩ | rfl
      · simp only [snoc_castSucc]; exact hx.1 k
      · simp only [snoc_last]
        refine ⟨fun l hl => ?_, fun u hu => ?_⟩
        · cases hl; grind
        · cases hu
    · have hd : dot (snoc (A i) (e i)) (snoc x 0) = dot (A i) x := by rw [dot_snoc]; grind
      refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [hd]; exact (hx.2 i).1 l hl
      · rw [hd]; exact (hx.2 i).2 u hu
  have hz : ∀ a : Fin n → Rat, dot a (fun _ => (0 : Rat)) = 0 := by
    intro a
    unfold dot
    have := sumN_zero n
    simp only [Rat.mul_zero]; exact this
  have hr : ExactRay (snoc lo (some 0)) (snoc hi none) (fun i => snoc (A i) (e i)) rl ru
      (snoc c cz) (snoc (fun _ => (0 : Rat)) 1) := by
    refine ⟨fun j => ?_, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩, ?_⟩
    · rcases fin_castSucc_or_last j with ⟨k, rfl⟩ | rfl
      · simp only [snoc_castSucc]
        exact ⟨fun _ _ => by grind, fun _ _ => by grind⟩
      · simp only [snoc_last]
        exact ⟨fun _ _ => by grind, fun u hu => by cases hu⟩
    · show 0 ≤ dot (snoc (A i) (e i)) (snoc (fun _ => (0 : Rat)) 1)
      rw [dot_snoc, hz]
      have := hel i l hl
      grind
    · show dot (snoc (A i) (e i)) (snoc (fun _ => (0 : Rat)) 1) ≤ 0
      rw [dot_snoc, hz]
      have := heu i u hu
      grind
    · rw [dot_snoc, hz]
      grind
  exact ⟨hf, hr, unbounded_of_exactRay hf hr⟩

/-- The entry of the appended column that the test generator uses: `+1` in a row with a lower
bound only, `−1` in a row with an upper bound only, `0` in any other row. -/
def familyEntry (l u : Option Rat) : Rat :=
  if l.isSome = true ∧ u.isSome = false then 1 else if l.isSome = false ∧ u.isSome = true then -1 else 0

/-- M6. The generator's entries meet the sign conditions of `unbounded_of_appended_column`. -/
theorem familyEntry_fits {m : Nat} (rl ru : Fin m → Option Rat) :
    (∀ i l, rl i = some l → 0 ≤ familyEntry (rl i) (ru i)) ∧
    (∀ i u, ru i = some u → familyEntry (rl i) (ru i) ≤ 0) := by
  refine ⟨fun i l hl => ?_, fun i u hu => ?_⟩
  · rw [hl]
    unfold familyEntry
    cases ru i <;> simp <;> grind
  · rw [hu]
    unfold familyEntry
    cases rl i <;> simp <;> grind


/-! ### M7. The model behind a singleton row, for any coefficients

P7(ε, K), for rationals `ε > 0` and `K > 0`: `min −x`, `x, y ≥ 0`, row 0: `K·y ≥ 0` (a singleton
row: presolve removes it, the bound `y ≥ 0` is there already), row 1: `ε·x + y = 1`. -/

/-- M7 data: `x, y ≥ 0`. -/
def m7lo : Fin 2 → Option Rat := ob2 (some 0) (some 0)
/-- M7 data: no upper bounds. -/
def m7hi : Fin 2 → Option Rat := ob2 none none
/-- M7 data: `c = (−1, 0)`. -/
def m7c : Fin 2 → Rat := v2 (-1) 0
/-- M7 data: row 0 is `(0, K)`, row 1 is `(ε, 1)`. -/
def m7A (ε K : Rat) : Fin 2 → Fin 2 → Rat := rows2 (v2 0 K) (v2 ε 1)
/-- M7 data, as given: row 0 has the lower bound 0, row 1 the lower bound 1. -/
def m7rl : Fin 2 → Option Rat := ob2 (some 0) (some 1)
/-- M7 data, as given: row 1 has the upper bound 1 (so it is an equality). -/
def m7ru : Fin 2 → Option Rat := ob2 none (some 1)
/-- M7 data, reduced: row 0 removed. -/
def m7rl2 : Fin 2 → Option Rat := ob2 none (some 1)
/-- M7 data, reduced: row 0 removed. -/
def m7ru2 : Fin 2 → Option Rat := ob2 none (some 1)
/-- M7 direction: `r = (1, −ε)`. -/
def m7r (ε : Rat) : Fin 2 → Rat := v2 1 (-ε)

/-- Helper: `1/ε > 0` for `ε > 0`. -/
theorem one_div_pos_of_pos {ε : Rat} (hε : 0 < ε) : 0 < 1 / ε := by
  have hc : 1 / ε * ε = 1 := Rat.div_mul_cancel (by grind)
  apply Classical.byContradiction
  intro h
  have := Rat.mul_nonneg (show 0 ≤ -(1 / ε) by grind) (show 0 ≤ ε by grind)
  grind

/-- Helper: on every point that meets row 1 (`ε·x + y ≤ 1`) and `y ≥ 0`, the objective is
`≥ −1/ε`. -/
theorem m7_lower_of_row1 {ε : Rat} (hε : 0 < ε) (x : Fin 2 → Rat) (hy : 0 ≤ x 1)
    (hrow : dot (v2 ε 1) x ≤ 1) : -(1 / ε) ≤ dot m7c x := by
  rw [dot_v2_left] at hrow
  have hx : x 0 ≤ 1 / ε := (le_div_iff_of_pos hε).2 (by grind)
  unfold m7c; rw [dot_v2_left]
  grind

/-- M7 (a). For `ε > 0`, `K > 0`: the objective of P7 is `≥ −1/ε` on every feasible point, as
given and reduced; the value `−1/ε` is attained at `(1/ε, 0)` as given (the reduced half is
`m7g_reduced_optimum`); `(0, 1)` is feasible and not optimal. -/
theorem m7a_optimum {ε K : Rat} (hε : 0 < ε) (_hK : 0 < K) :
    Feasible m7lo m7hi (m7A ε K) m7rl m7ru (v2 (1 / ε) 0) ∧ dot m7c (v2 (1 / ε) 0) = -(1 / ε) ∧
    (∀ x, Feasible m7lo m7hi (m7A ε K) m7rl m7ru x → -(1 / ε) ≤ dot m7c x) ∧
    (∀ x, Feasible m7lo m7hi (m7A ε K) m7rl2 m7ru2 x → -(1 / ε) ≤ dot m7c x) ∧
    Feasible m7lo m7hi (m7A ε K) m7rl m7ru (v2 0 1) ∧ dot m7c (v2 0 1) = 0 ∧
    -(1 / ε) < dot m7c (v2 0 1) := by
  have hp := one_div_pos_of_pos hε
  have hc : 1 / ε * ε = 1 := Rat.div_mul_cancel (by grind)
  have h00 : dot m7c (v2 0 1) = 0 := by unfold m7c; rw [dot_v2]; grind
  refine ⟨⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩,
    by unfold m7c; rw [dot_v2]; grind, fun x hx => ?_, fun x hx => ?_,
    ⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩, h00,
    by rw [h00]; grind⟩
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl, ob2_zero] at hl; cases hl
        unfold m7A; rw [rows2_zero, dot_v2]; grind
      · rw [m7ru, ob2_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl, ob2_one] at hl; cases hl
        unfold m7A; rw [rows2_one, dot_v2]; grind
      · rw [m7ru, ob2_one] at hu; cases hu
        unfold m7A; rw [rows2_one, dot_v2]; grind
  · exact m7_lower_of_row1 hε x ((hx.1 1).1 0 rfl) ((hx.2 1).2 1 rfl)
  · exact m7_lower_of_row1 hε x ((hx.1 1).1 0 rfl) ((hx.2 1).2 1 rfl)
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl, ob2_zero] at hl; cases hl
        unfold m7A; rw [rows2_zero, dot_v2]; grind
      · rw [m7ru, ob2_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl, ob2_one] at hl; cases hl
        unfold m7A; rw [rows2_one, dot_v2]; grind
      · rw [m7ru, ob2_one] at hu; cases hu
        unfold m7A; rw [rows2_one, dot_v2]; grind

/-- M7 (b). For `0 < ε ≤ τ` and `K > 0`: `(1, −ε)` has max-norm 1 and passes the whole
toleranced rule on the reduced P7. -/
theorem m7b_passes_reduced {ε K : Rat} (hε : 0 < ε) (hετ : ε ≤ tau) (_hK : 0 < K) :
    Normalized (m7r ε) ∧ PassesAll tau m7lo m7hi (m7A ε K) m7rl2 m7ru2 m7c (m7r ε) := by
  have ht : tau = 1 / 10 ^ 7 := rfl
  have ht1 : tau ≤ 1 := by rw [ht]; grind
  refine ⟨⟨?_, ⟨0, ?_⟩⟩, ⟨cols_lower_of_ge ?_, cols_upper_of_none ob2_none_none, ?_⟩,
    fun i => ?_⟩
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold m7r; rw [v2_zero]; unfold qabs; grind
    · unfold m7r; rw [v2_one]; unfold qabs; grind
  · unfold m7r; rw [v2_zero]; unfold qabs; grind
  · intro j
    rcases fin2 j with rfl | rfl
    · unfold m7r; rw [v2_zero]; grind
    · unfold m7r; rw [v2_one]; grind
  · unfold m7c m7r
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    rw [ht]
    grind
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl2, ob2_zero] at hl; cases hl
      · rw [m7ru2, ob2_zero] at hu; cases hu
    · have hd : dot (m7A ε K 1) (m7r ε) = 0 := by
        unfold m7A m7r; rw [rows2_one, dot_v2]; grind
      refine ⟨fun l _ => rowLower_of_nonneg tau_nonneg ?_,
        fun u _ => rowUpper_of_nonpos tau_nonneg ?_⟩
      · rw [hd]; grind
      · rw [hd]; grind

/-- M7 (c). For `ε > 0`, `K > 0` and `τ < K·ε`: the lower side of row 0 fails the toleranced
row test along `(1, −ε)` (its sum is `−K·ε`; when `K·ε ≤ 1` the test needs `K·ε ≤ τ`, when
`K·ε > 1` it needs `K·ε ≤ τ·K·ε`, i.e. `τ ≥ 1`), so the direction fails the rule as given. -/
theorem m7c_fails_given {ε K : Rat} (_hε : 0 < ε) (_hK : 0 < K) (hKε : tau < K * ε) :
    dot (m7A ε K 0) (m7r ε) = -(K * ε) ∧
    ¬ (-tau * max 1 (absdot (m7A ε K 0) (m7r ε)) ≤ dot (m7A ε K 0) (m7r ε)) ∧
    ¬ PassesAll tau m7lo m7hi (m7A ε K) m7rl m7ru m7c (m7r ε) := by
  have ht : tau = 1 / 10 ^ 7 := rfl
  have hd : dot (m7A ε K 0) (m7r ε) = -(K * ε) := by
    unfold m7A m7r; rw [rows2_zero, dot_v2]; grind
  have ha : absdot (m7A ε K 0) (m7r ε) = K * ε := by
    unfold m7A m7r; rw [rows2_zero, absdot_v2]
    unfold qabs
    have : 0 < K * ε := by rw [ht] at hKε; grind
    grind
  have hlt : ¬ (-tau * max 1 (absdot (m7A ε K 0) (m7r ε)) ≤ dot (m7A ε K 0) (m7r ε)) := by
    intro h
    rw [hd, ha, Rat.max_def, ht] at h
    rw [ht] at hKε
    grind
  exact ⟨hd, hlt, fun h => hlt ((h.2 0).1 0 rfl)⟩

/-- M7 (d). For `ε > 0`, `(1, −ε)` does not meet the column condition of `y ≥ 0`. -/
theorem m7d_not_a_ray {ε : Rat} (hε : 0 < ε) : ¬ Recedes m7lo m7hi (m7r ε) := by
  intro h
  have := (h 1).1 0 rfl
  unfold m7r at this; rw [v2_one] at this
  grind

/-- M7 (e). The instance `ε = 10⁻¹², K = 10⁸`: the optimum is `−10¹²` (as given and reduced),
`(1, −10⁻¹²)` passes the toleranced rule on the reduced problem and fails it as given, where
row 0's sum along it is `−10⁻⁴`. -/
theorem m7e_instance_unbounded_claim :
    Feasible m7lo m7hi (m7A (1 / 10 ^ 12) (10 ^ 8)) m7rl m7ru (v2 (10 ^ 12) 0) ∧
    dot m7c (v2 (10 ^ 12) 0) = -(10 ^ 12) ∧
    (∀ x, Feasible m7lo m7hi (m7A (1 / 10 ^ 12) (10 ^ 8)) m7rl m7ru x →
      -(10 ^ 12) ≤ dot m7c x) ∧
    (∀ x, Feasible m7lo m7hi (m7A (1 / 10 ^ 12) (10 ^ 8)) m7rl2 m7ru2 x →
      -(10 ^ 12) ≤ dot m7c x) ∧
    Feasible m7lo m7hi (m7A (1 / 10 ^ 12) (10 ^ 8)) m7rl m7ru (v2 0 1) ∧
    dot m7c (v2 0 1) = 0 ∧ -(10 ^ 12) < dot m7c (v2 0 1) ∧
    Normalized (m7r (1 / 10 ^ 12)) ∧
    PassesAll tau m7lo m7hi (m7A (1 / 10 ^ 12) (10 ^ 8)) m7rl2 m7ru2 m7c (m7r (1 / 10 ^ 12)) ∧
    dot (m7A (1 / 10 ^ 12) (10 ^ 8) 0) (m7r (1 / 10 ^ 12)) = -(1 / 10 ^ 4) ∧
    ¬ (-tau * max 1 (absdot (m7A (1 / 10 ^ 12) (10 ^ 8) 0) (m7r (1 / 10 ^ 12))) ≤
      dot (m7A (1 / 10 ^ 12) (10 ^ 8) 0) (m7r (1 / 10 ^ 12))) ∧
    ¬ PassesAll tau m7lo m7hi (m7A (1 / 10 ^ 12) (10 ^ 8)) m7rl m7ru m7c (m7r (1 / 10 ^ 12)) := by
  have hε : (0 : Rat) < 1 / 10 ^ 12 := by grind
  have hK : (0 : Rat) < 10 ^ 8 := by grind
  have hinv : (1 : Rat) / (1 / 10 ^ 12) = 10 ^ 12 := by grind
  have hετ : (1 : Rat) / 10 ^ 12 ≤ tau := by unfold tau; grind
  have hKε : tau < 10 ^ 8 * (1 / 10 ^ 12) := by unfold tau; grind
  obtain ⟨a1, a2, a3, a4, a5, a6, a7⟩ := m7a_optimum hε hK
  obtain ⟨b1, b2⟩ := m7b_passes_reduced hε hετ hK
  obtain ⟨c1, c2, c3⟩ := m7c_fails_given hε hK hKε
  rw [hinv] at a1 a2 a3 a4 a7
  refine ⟨a1, a2, a3, a4, a5, a6, a7, b1, b2, ?_, c2, c3⟩
  rw [c1]; grind

/-- M7 (f). The instance `ε = 5·10⁻¹²` (with `K = 10⁸`): every feasible point has objective
`≥ −2·10¹¹`, `(2·10¹¹, 0)` is feasible with objective `−2·10¹¹`, and `(0, 1)` is feasible with
objective `0`. -/
theorem m7f_instance_optimum :
    (∀ x, Feasible m7lo m7hi (m7A (5 / 10 ^ 12) (10 ^ 8)) m7rl m7ru x →
      -(2 * 10 ^ 11) ≤ dot m7c x) ∧
    Feasible m7lo m7hi (m7A (5 / 10 ^ 12) (10 ^ 8)) m7rl m7ru (v2 (2 * 10 ^ 11) 0) ∧
    dot m7c (v2 (2 * 10 ^ 11) 0) = -(2 * 10 ^ 11) ∧
    Feasible m7lo m7hi (m7A (5 / 10 ^ 12) (10 ^ 8)) m7rl m7ru (v2 0 1) ∧
    dot m7c (v2 0 1) = 0 := by
  have hε : (0 : Rat) < 5 / 10 ^ 12 := by grind
  have hK : (0 : Rat) < 10 ^ 8 := by grind
  have hinv : (1 : Rat) / (5 / 10 ^ 12) = 2 * 10 ^ 11 := by grind
  obtain ⟨a1, a2, a3, _, a5, a6, _⟩ := m7a_optimum hε hK
  rw [hinv] at a1 a2 a3
  exact ⟨a3, a1, a2, a5, a6⟩


/-! ### M8. A redundant row or side (presolve's rule P2) gives the hypothesis of M2 -/

/-- M8 (lower). A lower side whose least activity over the column bounds is finite (every
column with a positive entry has a lower bound, every column with a negative entry an upper
bound) is implied, for any direction. -/
theorem impliedLower_of_finite_least_activity {n : Nat} {lo2 hi2 : Fin n → Option Rat}
    {a : Fin n → Rat} (r : Fin n → Rat)
    (hpos : ∀ j, 0 < a j → ∃ l, lo2 j = some l) (hneg : ∀ j, a j < 0 → ∃ u, hi2 j = some u) :
    ImpliedLower lo2 hi2 a r :=
  ⟨fun j hj => Or.inr (hpos j hj), fun j hj => Or.inr (hneg j hj)⟩

/-- M8 (upper). An upper side whose greatest activity over the column bounds is finite is
implied, for any direction. -/
theorem impliedUpper_of_finite_greatest_activity {n : Nat} {lo2 hi2 : Fin n → Option Rat}
    {a : Fin n → Rat} (r : Fin n → Rat)
    (hpos : ∀ j, 0 < a j → ∃ u, hi2 j = some u) (hneg : ∀ j, a j < 0 → ∃ l, lo2 j = some l) :
    ImpliedUpper lo2 hi2 a r :=
  ⟨fun j hj => Or.inr (hpos j hj), fun j hj => Or.inr (hneg j hj)⟩

/-! ### M9. P7: the reduced problem attains its optimum too, and one more instance -/

/-- M9 (g). For `ε > 0` (any `K`): `(1/ε, 0)` and `(0, 1)` are feasible points of the reduced
P7, with objectives `−1/ε` and `0`. -/
theorem m7g_reduced_optimum {ε K : Rat} (hε : 0 < ε) :
    Feasible m7lo m7hi (m7A ε K) m7rl2 m7ru2 (v2 (1 / ε) 0) ∧
    dot m7c (v2 (1 / ε) 0) = -(1 / ε) ∧
    Feasible m7lo m7hi (m7A ε K) m7rl2 m7ru2 (v2 0 1) ∧ dot m7c (v2 0 1) = 0 := by
  have hp := one_div_pos_of_pos hε
  have hc : 1 / ε * ε = 1 := Rat.div_mul_cancel (by grind)
  refine ⟨⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩,
    by unfold m7c; rw [dot_v2]; grind,
    ⟨pos2_within _ (by rw [v2_zero]; grind) (by rw [v2_one]; grind), fun i => ?_⟩,
    by unfold m7c; rw [dot_v2]; grind⟩
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl2, ob2_zero] at hl; cases hl
      · rw [m7ru2, ob2_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl2, ob2_one] at hl; cases hl
        unfold m7A; rw [rows2_one, dot_v2]; grind
      · rw [m7ru2, ob2_one] at hu; cases hu
        unfold m7A; rw [rows2_one, dot_v2]; grind
  · rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl2, ob2_zero] at hl; cases hl
      · rw [m7ru2, ob2_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · rw [m7rl2, ob2_one] at hl; cases hl
        unfold m7A; rw [rows2_one, dot_v2]; grind
      · rw [m7ru2, ob2_one] at hu; cases hu
        unfold m7A; rw [rows2_one, dot_v2]; grind

/-- M9 (h). The instance `ε = 5·10⁻¹³`, `K = 10⁸`: the optimum is `−2·10¹²`, attained at
`(2·10¹², 0)`, as given and reduced; `(1, −5·10⁻¹³)` passes the toleranced rule on the reduced
problem and fails it as given, where row 0's sum along it is `−5·10⁻⁵` (below the floor 1 of
`max(1, Σ_j |a_j r_j|)`). -/
theorem m7h_instance_below_the_floor :
    Feasible m7lo m7hi (m7A (5 / 10 ^ 13) (10 ^ 8)) m7rl m7ru (v2 (2 * 10 ^ 12) 0) ∧
    dot m7c (v2 (2 * 10 ^ 12) 0) = -(2 * 10 ^ 12) ∧
    (∀ x, Feasible m7lo m7hi (m7A (5 / 10 ^ 13) (10 ^ 8)) m7rl m7ru x →
      -(2 * 10 ^ 12) ≤ dot m7c x) ∧
    (∀ x, Feasible m7lo m7hi (m7A (5 / 10 ^ 13) (10 ^ 8)) m7rl2 m7ru2 x →
      -(2 * 10 ^ 12) ≤ dot m7c x) ∧
    Normalized (m7r (5 / 10 ^ 13)) ∧
    PassesAll tau m7lo m7hi (m7A (5 / 10 ^ 13) (10 ^ 8)) m7rl2 m7ru2 m7c (m7r (5 / 10 ^ 13)) ∧
    dot (m7A (5 / 10 ^ 13) (10 ^ 8) 0) (m7r (5 / 10 ^ 13)) = -(5 / 10 ^ 5) ∧
    ¬ PassesAll tau m7lo m7hi (m7A (5 / 10 ^ 13) (10 ^ 8)) m7rl m7ru m7c (m7r (5 / 10 ^ 13)) := by
  have hε : (0 : Rat) < 5 / 10 ^ 13 := by grind
  have hK : (0 : Rat) < 10 ^ 8 := by grind
  have hinv : (1 : Rat) / (5 / 10 ^ 13) = 2 * 10 ^ 12 := by grind
  have hετ : (5 : Rat) / 10 ^ 13 ≤ tau := by unfold tau; grind
  have hKε : tau < 10 ^ 8 * (5 / 10 ^ 13) := by unfold tau; grind
  obtain ⟨a1, a2, a3, a4, _, _, _⟩ := m7a_optimum hε hK
  obtain ⟨b1, b2⟩ := m7b_passes_reduced hε hετ hK
  obtain ⟨c1, _, c3⟩ := m7c_fails_given hε hK hKε
  rw [hinv] at a1 a2 a3 a4
  refine ⟨a1, a2, a3, a4, b1, b2, ?_, c3⟩
  rw [c1]; grind

/-! ### M10. A problem with no feasible point, a point `3/(2·10⁶)` outside it, and a ray the
rule passes

P8: columns `x` (no bounds) and `z ≥ 0`; `min −z`; rows `x ≥ 1`, `x ≤ 1 − 3/(2·10⁶)`,
`z ≥ 0`. -/

/-- A three-row matrix with rows `a`, `b` and `c`. -/
def rows3 {n : Nat} (a b c : Fin n → Rat) : Fin 3 → Fin n → Rat :=
  fun i => if i.val = 0 then a else if i.val = 1 then b else c

theorem rows3_zero {n : Nat} (a b c : Fin n → Rat) : rows3 a b c 0 = a := rfl
theorem rows3_one {n : Nat} (a b c : Fin n → Rat) : rows3 a b c 1 = b := rfl
theorem rows3_two {n : Nat} (a b c : Fin n → Rat) : rows3 a b c 2 = c := rfl

/-- M10 data: `x` has no bound, `z ≥ 0`. -/
def m10lo : Fin 2 → Option Rat := ob2 none (some 0)
/-- M10 data: no upper bounds. -/
def m10hi : Fin 2 → Option Rat := ob2 none none
/-- M10 data: `c = (0, −1)`. -/
def m10c : Fin 2 → Rat := v2 0 (-1)
/-- M10 data: rows `(1, 0)`, `(1, 0)`, `(0, 1)`. -/
def m10A : Fin 3 → Fin 2 → Rat := rows3 (v2 1 0) (v2 1 0) (v2 0 1)
/-- M10 data: row lower bounds `(1, none, 0)`. -/
def m10rl : Fin 3 → Option Rat := ob3 (some 1) none (some 0)
/-- M10 data: row upper bounds `(none, 1 − 3/(2·10⁶), none)`. -/
def m10ru : Fin 3 → Option Rat := ob3 none (some (1 - 3 / (2 * 10 ^ 6))) none

/-- M10 (a). P8 has no feasible point: rows 0 and 1 need `1 ≤ x ≤ 1 − 3/(2·10⁶)`. -/
theorem m10a_no_feasible_point : ∀ x, ¬ Feasible m10lo m10hi m10A m10rl m10ru x := by
  intro x hx
  have h0 := (hx.2 0).1 1 rfl
  have h1 := (hx.2 1).2 (1 - 3 / (2 * 10 ^ 6)) rfl
  unfold m10A at h0 h1
  rw [rows3_zero, dot_v2_left] at h0
  rw [rows3_one, dot_v2_left] at h1
  grind

/-- M10 (b). `(0, 1)` is an exact ray of P8, has max-norm 1 and passes the whole toleranced
rule. -/
theorem m10b_the_ray_holds :
    ExactRay m10lo m10hi m10A m10rl m10ru m10c (v2 0 1) ∧ Normalized (v2 0 1) ∧
    PassesAll tau m10lo m10hi m10A m10rl m10ru m10c (v2 0 1) := by
  have hrows : ∀ i, RowRecedes (m10A i) (m10rl i) (m10ru i) (v2 0 1) := by
    intro i
    rcases fin3 i with rfl | rfl | rfl
    · refine ⟨fun l _ => ?_, fun u hu => ?_⟩
      · unfold m10A; rw [rows3_zero, dot_v2]; grind
      · rw [m10ru, ob3_zero] at hu; cases hu
    · refine ⟨fun l hl => ?_, fun u _ => ?_⟩
      · rw [m10rl, ob3_one] at hl; cases hl
      · unfold m10A; rw [rows3_one, dot_v2]; grind
    · refine ⟨fun l _ => ?_, fun u hu => ?_⟩
      · unfold m10A; rw [rows3_two, dot_v2]; grind
      · rw [m10ru, ob3_two] at hu; cases hu
  have hcols : ∀ j, -tau ≤ v2 (0 : Rat) 1 j := by
    intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero, tau]; grind
    · rw [v2_one, tau]; grind
  refine ⟨⟨fun j => ⟨fun l _ => ?_, fun u hu => by rw [m10hi, ob2_none_none] at hu; cases hu⟩,
      hrows, ?_⟩, ⟨?_, ⟨1, ?_⟩⟩,
    ⟨⟨cols_lower_of_ge hcols, cols_upper_of_none ob2_none_none, ?_⟩,
      fun i => rowPasses_of_rowRecedes tau_nonneg (hrows i)⟩⟩
  · rcases fin2 j with rfl | rfl
    · rw [v2_zero]; grind
    · rw [v2_one]; grind
  · unfold m10c; rw [dot_v2]; grind
  · intro j
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; unfold qabs; grind
    · rw [v2_one]; unfold qabs; grind
  · rw [v2_one]; unfold qabs; grind
  · unfold m10c tau
    rw [dot_v2, absdot_v2, Rat.max_def]
    unfold qabs
    grind

/-- M10 (c). The point `(1, 0)` is within the column bounds and rows 0 and 2, and leaves row 1
by exactly `3/(2·10⁶)`. -/
theorem m10c_the_point_is_outside :
    Within m10lo m10hi (v2 1 0) ∧ RowHolds (m10A 0) (m10rl 0) (m10ru 0) (v2 1 0) ∧
    RowHolds (m10A 2) (m10rl 2) (m10ru 2) (v2 1 0) ∧
    ¬ RowHolds (m10A 1) (m10rl 1) (m10ru 1) (v2 1 0) ∧
    dot (m10A 1) (v2 1 0) - (1 - 3 / (2 * 10 ^ 6)) = 3 / (2 * 10 ^ 6) := by
  have hd1 : dot (m10A 1) (v2 1 0) = 1 := by unfold m10A; rw [rows3_one, dot_v2]; grind
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => by rw [m10hi, ob2_none_none] at hu; cases hu⟩,
    ⟨fun l hl => ?_, fun u hu => ?_⟩, ⟨fun l hl => ?_, fun u hu => ?_⟩, fun h => ?_, ?_⟩
  · rcases fin2 j with rfl | rfl
    · rw [m10lo, ob2_zero] at hl; cases hl
    · rw [m10lo, ob2_one] at hl; cases hl; rw [v2_one]; grind
  · rw [m10rl, ob3_zero] at hl; cases hl
    unfold m10A; rw [rows3_zero, dot_v2]; grind
  · rw [m10ru, ob3_zero] at hu; cases hu
  · rw [m10rl, ob3_two] at hl; cases hl
    unfold m10A; rw [rows3_two, dot_v2]; grind
  · rw [m10ru, ob3_two] at hu; cases hu
  · have := h.2 (1 - 3 / (2 * 10 ^ 6)) rfl
    rw [hd1] at this
    grind
  · rw [hd1]; grind

/-- M10 (d). A problem with no feasible point is not unbounded, whatever its rays. -/
theorem m10d_not_unbounded :
    ¬ ∀ M : Rat, ∃ x, Feasible m10lo m10hi m10A m10rl m10ru x ∧ dot m10c x < M := by
  intro h
  obtain ⟨x, hx, _⟩ := h 0
  exact m10a_no_feasible_point x hx

/-! ### M11. An empty column whose cost is within the tolerance: an exact ray that the rule
refuses -/

/-- M11. The unit direction of a column with `−τ ≤ c_j < 0` fails the objective test of the
toleranced rule (`c_j` is not below `−τ·max(1, …) ≤ −τ`), whatever the bounds and rows. -/
theorem thin_empty_column_is_refused {n : Nat} {τ : Rat} (lo hi : Fin n → Option Rat)
    {c : Fin n → Rat} {j : Fin n}
    (hτ : 0 ≤ τ) (_hc : c j < 0) (hthin : -τ ≤ c j) :
    ¬ Passes τ lo hi c (fun k => if k = j then 1 else 0) := by
  intro h
  have h3 := h.2.2
  rw [dot_unit] at h3
  have hm := one_le_max_one (absdot c (fun k => if k = j then 1 else 0))
  have hp := Rat.mul_nonneg hτ
    (show 0 ≤ max 1 (absdot c (fun k => if k = j then 1 else 0)) - 1 by grind)
  grind

/-- M11 data: `x, y, z ≥ 0`. -/
def m11lo : Fin 3 → Option Rat := ob3 (some 0) (some 0) (some 0)
/-- M11 data: no upper bounds. -/
def m11hi : Fin 3 → Option Rat := ob3 none none none
/-- M11 data: `c = (1, 0, −10⁻⁹)`. -/
def m11c : Fin 3 → Rat := v3 1 0 (-1 / 10 ^ 9)
/-- M11 data: the one row `(1, 1, 0)`; column `z` is empty. -/
def m11A : Fin 1 → Fin 3 → Rat := fun _ => v3 1 1 0
/-- M11 data: the row's lower bound 1. -/
def m11rl : Fin 1 → Option Rat := fun _ => some 1
/-- M11 data: no row upper bound. -/
def m11ru : Fin 1 → Option Rat := fun _ => none

/-- M11 (instance). P9: `min x − z/10⁹`, `x + y ≥ 1`, `x, y, z ≥ 0`.  `(0, 1, 0)` is feasible,
`(0, 0, 1)` is an exact ray, P9 is unbounded, and yet `(0, 0, 1)` (max-norm 1, objective slope
`−10⁻⁹`, within `τ = 10⁻⁷`) fails the toleranced rule. -/
theorem m11_thin_empty_column :
    Feasible m11lo m11hi m11A m11rl m11ru (v3 0 1 0) ∧
    ExactRay m11lo m11hi m11A m11rl m11ru m11c (v3 0 0 1) ∧
    (∀ M : Rat, ∃ x, Feasible m11lo m11hi m11A m11rl m11ru x ∧ dot m11c x < M) ∧
    Normalized (v3 0 0 1) ∧ dot m11c (v3 0 0 1) = -(1 / 10 ^ 9) ∧
    ¬ PassesAll tau m11lo m11hi m11A m11rl m11ru m11c (v3 0 0 1) := by
  have hx : Feasible m11lo m11hi m11A m11rl m11ru (v3 0 1 0) := by
    refine ⟨pos3_within _ (by rw [v3_zero]; grind) (by rw [v3_one]; grind)
      (by rw [v3_two]; grind), fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp only [m11rl] at hl; cases hl
      unfold m11A; rw [dot_v3]; grind
    · simp only [m11ru] at hu; cases hu
  have hr : ExactRay m11lo m11hi m11A m11rl m11ru m11c (v3 0 0 1) := by
    refine ⟨pos3_recedes _ (by rw [v3_zero]; grind) (by rw [v3_one]; grind)
      (by rw [v3_two]; grind), fun i => ⟨fun l _ => ?_, fun u hu => ?_⟩, ?_⟩
    · unfold m11A; rw [dot_v3]; grind
    · simp only [m11ru] at hu; cases hu
    · unfold m11c; rw [dot_v3]; grind
  have he : v3 (0 : Rat) 0 1 = fun k => if k = 2 then 1 else 0 := by
    funext k
    rcases fin3 k with rfl | rfl | rfl <;> rfl
  refine ⟨hx, hr, unbounded_of_exactRay hx hr, ⟨?_, ⟨2, ?_⟩⟩, ?_, fun h => ?_⟩
  · intro j
    rcases fin3 j with rfl | rfl | rfl
    · rw [v3_zero]; unfold qabs; grind
    · rw [v3_one]; unfold qabs; grind
    · rw [v3_two]; unfold qabs; grind
  · rw [v3_two]; unfold qabs; grind
  · unfold m11c; rw [dot_v3]; grind
  · have hp := h.1
    rw [he] at hp
    exact thin_empty_column_is_refused m11lo m11hi tau_nonneg
      (by unfold m11c; rw [v3_two]; grind) (by unfold m11c tau; rw [v3_two]; grind) hp

/-! ### M12. A four-column model that is unbounded with a ray the rule passes

P10, columns `(w, v, x, y)`: `w ∈ [1, 2]`, `v ∈ [0, 1]`, `x, y ≥ 0`; `min 10⁸·w − x/10³`;
rows `x − y = 0` and `w + v = 3/2`. -/

/-- A four-entry rational vector `(a, b, c, d)`. -/
def v4 (a b c d : Rat) : Fin 4 → Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else if j.val = 2 then c else d
/-- A four-entry bound vector `(a, b, c, d)`. -/
def ob4 (a b c d : Option Rat) : Fin 4 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else if j.val = 2 then c else d

theorem v4_zero (a b c d : Rat) : v4 a b c d 0 = a := rfl
theorem v4_one (a b c d : Rat) : v4 a b c d 1 = b := rfl
theorem v4_two (a b c d : Rat) : v4 a b c d 2 = c := rfl
theorem v4_three (a b c d : Rat) : v4 a b c d 3 = d := rfl
theorem ob4_zero (a b c d : Option Rat) : ob4 a b c d 0 = a := rfl
theorem ob4_one (a b c d : Option Rat) : ob4 a b c d 1 = b := rfl
theorem ob4_two (a b c d : Option Rat) : ob4 a b c d 2 = c := rfl
theorem ob4_three (a b c d : Option Rat) : ob4 a b c d 3 = d := rfl

theorem fin4 : ∀ j : Fin 4, j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 := by decide

theorem sumN_four (f : Fin 4 → Rat) : sumN 4 f = f 0 + f 1 + f 2 + f 3 := by
  simp [sumN]; grind

theorem dot_v4 (a b c d e f g h : Rat) :
    dot (v4 a b c d) (v4 e f g h) = a * e + b * f + c * g + d * h := by
  unfold dot; rw [sumN_four]; rfl

theorem absdot_v4 (a b c d e f g h : Rat) :
    absdot (v4 a b c d) (v4 e f g h) = qabs (a * e) + qabs (b * f) + qabs (c * g) + qabs (d * h) := by
  unfold absdot; rw [sumN_four]; rfl

/-- M12 data: lower bounds `w ≥ 1`, `v ≥ 0`, `x ≥ 0`, `y ≥ 0`. -/
def m12lo : Fin 4 → Option Rat := ob4 (some 1) (some 0) (some 0) (some 0)
/-- M12 data: upper bounds `w ≤ 2`, `v ≤ 1`. -/
def m12hi : Fin 4 → Option Rat := ob4 (some 2) (some 1) none none
/-- M12 data: `c = (10⁸, 0, −10⁻³, 0)`. -/
def m12c : Fin 4 → Rat := v4 (10 ^ 8) 0 (-1 / 10 ^ 3) 0
/-- M12 data: rows `(0, 0, 1, −1)` and `(1, 1, 0, 0)`. -/
def m12A : Fin 2 → Fin 4 → Rat := rows2 (v4 0 0 1 (-1)) (v4 1 1 0 0)
/-- M12 data: row lower bounds `(0, 3/2)`. -/
def m12rl : Fin 2 → Option Rat := ob2 (some 0) (some (3 / 2))
/-- M12 data: row upper bounds `(0, 3/2)` (both rows are equalities). -/
def m12ru : Fin 2 → Option Rat := ob2 (some 0) (some (3 / 2))

/-- M12. `(1, 1/2, 0, 0)` is feasible for P10, `(0, 0, 1, 1)` is an exact ray, P10 is
unbounded, and `(0, 0, 1, 1)` has max-norm 1 and passes the whole toleranced rule. -/
theorem m12_unbounded_and_verified :
    Feasible m12lo m12hi m12A m12rl m12ru (v4 1 (1 / 2) 0 0) ∧
    ExactRay m12lo m12hi m12A m12rl m12ru m12c (v4 0 0 1 1) ∧
    (∀ M : Rat, ∃ x, Feasible m12lo m12hi m12A m12rl m12ru x ∧ dot m12c x < M) ∧
    Normalized (v4 0 0 1 1) ∧
    PassesAll tau m12lo m12hi m12A m12rl m12ru m12c (v4 0 0 1 1) := by
  have hx : Feasible m12lo m12hi m12A m12rl m12ru (v4 1 (1 / 2) 0 0) := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · rw [m12lo, ob4_zero] at hl; cases hl; rw [v4_zero]; grind
      · rw [m12lo, ob4_one] at hl; cases hl; rw [v4_one]; grind
      · rw [m12lo, ob4_two] at hl; cases hl; rw [v4_two]; grind
      · rw [m12lo, ob4_three] at hl; cases hl; rw [v4_three]; grind
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · rw [m12hi, ob4_zero] at hu; cases hu; rw [v4_zero]; grind
      · rw [m12hi, ob4_one] at hu; cases hu; rw [v4_one]; grind
      · rw [m12hi, ob4_two] at hu; cases hu
      · rw [m12hi, ob4_three] at hu; cases hu
    · rcases fin2 i with rfl | rfl
      · rw [m12rl, ob2_zero] at hl; cases hl
        unfold m12A; rw [rows2_zero, dot_v4]; grind
      · rw [m12rl, ob2_one] at hl; cases hl
        unfold m12A; rw [rows2_one, dot_v4]; grind
    · rcases fin2 i with rfl | rfl
      · rw [m12ru, ob2_zero] at hu; cases hu
        unfold m12A; rw [rows2_zero, dot_v4]; grind
      · rw [m12ru, ob2_one] at hu; cases hu
        unfold m12A; rw [rows2_one, dot_v4]; grind
  have hrows : ∀ i, RowRecedes (m12A i) (m12rl i) (m12ru i) (v4 0 0 1 1) := by
    intro i
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l _ => ?_, fun u _ => ?_⟩
      · unfold m12A; rw [rows2_zero, dot_v4]; grind
      · unfold m12A; rw [rows2_zero, dot_v4]; grind
    · refine ⟨fun l _ => ?_, fun u _ => ?_⟩
      · unfold m12A; rw [rows2_one, dot_v4]; grind
      · unfold m12A; rw [rows2_one, dot_v4]; grind
  have hcols : Recedes m12lo m12hi (v4 0 0 1 1) := by
    intro j
    refine ⟨fun l _ => ?_, fun u hu => ?_⟩
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · rw [v4_zero]; grind
      · rw [v4_one]; grind
      · rw [v4_two]; grind
      · rw [v4_three]; grind
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · rw [v4_zero]; grind
      · rw [v4_one]; grind
      · rw [m12hi, ob4_two] at hu; cases hu
      · rw [m12hi, ob4_three] at hu; cases hu
  have hr : ExactRay m12lo m12hi m12A m12rl m12ru m12c (v4 0 0 1 1) :=
    ⟨hcols, hrows, by unfold m12c; rw [dot_v4]; grind⟩
  refine ⟨hx, hr, unbounded_of_exactRay hx hr, ⟨?_, ⟨2, ?_⟩⟩,
    ⟨⟨fun j l hl => ?_, fun j u hu => ?_, ?_⟩,
      fun i => rowPasses_of_rowRecedes tau_nonneg (hrows i)⟩⟩
  · intro j
    rcases fin4 j with rfl | rfl | rfl | rfl
    · rw [v4_zero]; unfold qabs; grind
    · rw [v4_one]; unfold qabs; grind
    · rw [v4_two]; unfold qabs; grind
    · rw [v4_three]; unfold qabs; grind
  · rw [v4_two]; unfold qabs; grind
  · have := (hcols j).1 l hl
    have := tau_nonneg
    grind
  · have := (hcols j).2 u hu
    have := tau_nonneg
    grind
  · unfold m12c tau
    rw [dot_v4, absdot_v4, Rat.max_def]
    unfold qabs
    grind

end RayCheck

#print axioms RayCheck.keeps_bounds
#print axioms RayCheck.dot_along
#print axioms RayCheck.unbounded_of_ray
#print axioms RayCheck.row_keeps
#print axioms RayCheck.unbounded_of_ray_rows
#print axioms RayCheck.recedes_scale_iff
#print axioms RayCheck.dot_scale
#print axioms RayCheck.dot_scale_neg_iff
#print axioms RayCheck.leaves_of_lower
#print axioms RayCheck.leaves_of_upper
#print axioms RayCheck.no_descent_of_nonneg
#print axioms RayCheck.b1_improving_ray
#print axioms RayCheck.b2_wrong_sign
#print axioms RayCheck.b3_zero_cost
#print axioms RayCheck.passes_zero_iff
#print axioms RayCheck.c2_unsound
#print axioms RayCheck.c3_incomplete
#print axioms RayCheck.clamp_recedes
#print axioms RayCheck.unbounded_of_clamp
#print axioms RayCheck.clamp_close
#print axioms RayCheck.clamp_of_recedes
#print axioms RayCheck.d5_examples
#print axioms RayCheck.rowPasses_zero_iff
#print axioms RayCheck.e1_row_unsound
#print axioms RayCheck.one_le_max_one
#print axioms RayCheck.rowRecedes_scale_iff
#print axioms RayCheck.row_leaves_of_lower
#print axioms RayCheck.row_leaves_of_upper
#print axioms RayCheck.rowPasses_of_rowRecedes
#print axioms RayCheck.row_excess_lower
#print axioms RayCheck.row_excess_upper
#print axioms RayCheck.dot_v2_left
#print axioms RayCheck.absdot_v2_left
#print axioms RayCheck.g_recedes
#print axioms RayCheck.g_within
#print axioms RayCheck.g1_diagonal_ray
#print axioms RayCheck.g2_row_stops
#print axioms RayCheck.g3_equality_rays
#print axioms RayCheck.g4_equality_within_tolerance
#print axioms RayCheck.g5_near_diagonal_passes
#print axioms RayCheck.div_le_iff_of_pos
#print axioms RayCheck.le_div_iff_of_pos
#print axioms RayCheck.recedes_unscale_iff
#print axioms RayCheck.dot_scaleCost
#print axioms RayCheck.dot_scaleRow
#print axioms RayCheck.rowRecedes_unscale_iff
#print axioms RayCheck.exactRay_unscale_iff
#print axioms RayCheck.within_unscale_iff
#print axioms RayCheck.unscale_v2
#print axioms RayCheck.scaleCost_v2
#print axioms RayCheck.scale_v2
#print axioms RayCheck.scaleBounds_v2
#print axioms RayCheck.h7a_passes_scaled_fails_given
#print axioms RayCheck.h7b_fails_scaled_passes_given
#print axioms RayCheck.h7c_true_ray_passes_scaled
#print axioms RayCheck.recedes_of_more_bounds
#print axioms RayCheck.i2_ray_of_the_root_not_of_the_node
#print axioms RayCheck.j1_exact_ray_of_an_infeasible_problem
#print axioms RayCheck.j2_no_point_no_unboundedness
#print axioms RayCheck.j3_the_ray_alone_proves_nothing
#print axioms RayCheck.v3_zero
#print axioms RayCheck.v3_one
#print axioms RayCheck.v3_two
#print axioms RayCheck.ob3_zero
#print axioms RayCheck.ob3_one
#print axioms RayCheck.ob3_two
#print axioms RayCheck.rows2_zero
#print axioms RayCheck.rows2_one
#print axioms RayCheck.fin3
#print axioms RayCheck.sumN_three
#print axioms RayCheck.dot_v3
#print axioms RayCheck.absdot_v3
#print axioms RayCheck.dot_v3_left
#print axioms RayCheck.unscale_v3
#print axioms RayCheck.scaleCost_v3
#print axioms RayCheck.scaleRow_v2
#print axioms RayCheck.scaleRow_v3
#print axioms RayCheck.unbounded_of_exactRay
#print axioms RayCheck.not_unbounded_of_lower
#print axioms RayCheck.ob2_none_none
#print axioms RayCheck.ob3_none_none
#print axioms RayCheck.scaleBounds_none
#print axioms RayCheck.cols_lower_of_ge
#print axioms RayCheck.cols_upper_of_none
#print axioms RayCheck.pos2_within
#print axioms RayCheck.pos2_recedes
#print axioms RayCheck.tau_nonneg
#print axioms RayCheck.rowLower_of_nonneg
#print axioms RayCheck.rowUpper_of_nonpos
#print axioms RayCheck.k1a_unbounded
#print axioms RayCheck.k1b_passes_given
#print axioms RayCheck.k1c_fails_scaled
#print axioms RayCheck.rowUpper_of_le
#print axioms RayCheck.pos3_within
#print axioms RayCheck.k2a_bounded
#print axioms RayCheck.k2b_fails_given
#print axioms RayCheck.k2c_passes_scaled
#print axioms RayCheck.k3a_unbounded
#print axioms RayCheck.k3b_passes_given
#print axioms RayCheck.k3c_fails_scaled
#print axioms RayCheck.k4a_bounded
#print axioms RayCheck.k4b_fails_given
#print axioms RayCheck.k4c_passes_scaled
#print axioms RayCheck.k5_unit_factors
#print axioms RayCheck.sumN_single
#print axioms RayCheck.dot_unit
#print axioms RayCheck.unbounded_of_empty_falling_column
#print axioms RayCheck.unbounded_of_empty_rising_column
#print axioms RayCheck.pos3_recedes
#print axioms RayCheck.l2a_unbounded_along_the_empty_column
#print axioms RayCheck.l2b_the_empty_column_passes
#print axioms RayCheck.l2c_the_other_ray_fails
#print axioms RayCheck.sumN_nonneg
#print axioms RayCheck.sumN_eq_zero_terms
#print axioms RayCheck.mul_nonneg_of_signs
#print axioms RayCheck.mul_nonpos_of_signs
#print axioms RayCheck.sumN_nonpos
#print axioms RayCheck.dot_nonneg_of_implied_lower
#print axioms RayCheck.dot_nonpos_of_implied_upper
#print axioms RayCheck.exactRay_of_reduced
#print axioms RayCheck.implied_of_empty_row
#print axioms RayCheck.impliedLower_of_singleton_row
#print axioms RayCheck.impliedUpper_of_singleton_row
#print axioms RayCheck.implied_of_removed_columns
#print axioms RayCheck.forcing_upper_no_ray
#print axioms RayCheck.forcing_lower_no_ray
#print axioms RayCheck.m5_lower_of_row1
#print axioms RayCheck.m5a_bounded
#print axioms RayCheck.m5_passes
#print axioms RayCheck.m5_row1
#print axioms RayCheck.m5b_passes_reduced
#print axioms RayCheck.m5c_fails_given
#print axioms RayCheck.m5d_hypotheses_of_m2
#print axioms RayCheck.m5e_toleranced_rule_does_not_carry_over
#print axioms RayCheck.snoc_castSucc
#print axioms RayCheck.snoc_last
#print axioms RayCheck.fin_castSucc_or_last
#print axioms RayCheck.dot_snoc
#print axioms RayCheck.unbounded_of_appended_column
#print axioms RayCheck.familyEntry_fits
#print axioms RayCheck.one_div_pos_of_pos
#print axioms RayCheck.m7_lower_of_row1
#print axioms RayCheck.m7a_optimum
#print axioms RayCheck.m7b_passes_reduced
#print axioms RayCheck.m7c_fails_given
#print axioms RayCheck.m7d_not_a_ray
#print axioms RayCheck.m7e_instance_unbounded_claim
#print axioms RayCheck.m7f_instance_optimum
#print axioms RayCheck.impliedLower_of_finite_least_activity
#print axioms RayCheck.impliedUpper_of_finite_greatest_activity
#print axioms RayCheck.m7g_reduced_optimum
#print axioms RayCheck.m7h_instance_below_the_floor
#print axioms RayCheck.rows3_zero
#print axioms RayCheck.rows3_one
#print axioms RayCheck.rows3_two
#print axioms RayCheck.m10a_no_feasible_point
#print axioms RayCheck.m10b_the_ray_holds
#print axioms RayCheck.m10c_the_point_is_outside
#print axioms RayCheck.m10d_not_unbounded
#print axioms RayCheck.thin_empty_column_is_refused
#print axioms RayCheck.m11_thin_empty_column
#print axioms RayCheck.v4_zero
#print axioms RayCheck.v4_one
#print axioms RayCheck.v4_two
#print axioms RayCheck.v4_three
#print axioms RayCheck.ob4_zero
#print axioms RayCheck.ob4_one
#print axioms RayCheck.ob4_two
#print axioms RayCheck.ob4_three
#print axioms RayCheck.fin4
#print axioms RayCheck.sumN_four
#print axioms RayCheck.dot_v4
#print axioms RayCheck.absdot_v4
#print axioms RayCheck.m12_unbounded_and_verified
