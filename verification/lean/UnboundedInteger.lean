/-
  UnboundedInteger.lean — exact-arithmetic mathematics behind group UNB-01
  (SPECIFICATION-v0.2.md §9.5, rows UNB-01.1 to UNB-01.5): a mixed-integer feasible point
  and an exact ray of the relaxation prove that a mixed-integer problem is unbounded.

  Core Lean only (no Mathlib, no import), exact arithmetic over `Rat`.  Definitions and
  lemmas marked "(RayCheck)" are copied, with their names, from verification/lean/RayCheck.lean
  (and `v3`, `ob3`, `fin3`, `sumN_three` from DualBound.lean); they are restated here, not new.

  A mixed-integer problem (`MIP n m`): columns with optional bounds `lo`, `hi`, rows
  `rl ≤ A·x ≤ ru` with optional sides, a cost `c` (minimized), integer columns `I`.
-/

namespace UnboundedInteger

/-! ## Copied from RayCheck.lean -/

/-- (RayCheck) `sumN n f = f 0 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- (RayCheck) `dot c r = Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- (RayCheck) `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- (RayCheck) `Σ_j |c_j · r_j|`. -/
def absdot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => qabs (c j * r j))

/-- (RayCheck) `x` meets every present column bound. -/
def Within {n : Nat} (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- (RayCheck) exact column conditions on a ray. -/
def Recedes {n : Nat} (lo hi : Fin n → Option Rat) (r : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → 0 ≤ r j) ∧ (∀ u, hi j = some u → r j ≤ 0)

/-- (RayCheck) `x + t·r`. -/
def along {n : Nat} (x : Fin n → Rat) (t : Rat) (r : Fin n → Rat) : Fin n → Rat :=
  fun j => x j + t * r j

/-- (RayCheck) `k·r`. -/
def scale {n : Nat} (k : Rat) (r : Fin n → Rat) : Fin n → Rat := fun j => k * r j

/-- (RayCheck) the row `rl ≤ aᵀx ≤ ru` holds at `x`. -/
def RowHolds {n : Nat} (a : Fin n → Rat) (rl ru : Option Rat) (x : Fin n → Rat) : Prop :=
  (∀ l, rl = some l → l ≤ dot a x) ∧ (∀ u, ru = some u → dot a x ≤ u)

/-- (RayCheck) exact row conditions on a ray. -/
def RowRecedes {n : Nat} (a : Fin n → Rat) (rl ru : Option Rat) (r : Fin n → Rat) : Prop :=
  (∀ l, rl = some l → 0 ≤ dot a r) ∧ (∀ u, ru = some u → dot a r ≤ 0)

/-- (RayCheck) `x` meets every column bound and every row. -/
def Feasible {n m : Nat} (lo hi : Fin n → Option Rat) (A : Fin m → Fin n → Rat)
    (rl ru : Fin m → Option Rat) (x : Fin n → Rat) : Prop :=
  Within lo hi x ∧ ∀ i, RowHolds (A i) (rl i) (ru i) x

/-- (RayCheck) the toleranced column and objective test of §4.1. -/
def Passes {n : Nat} (τ : Rat) (lo hi : Fin n → Option Rat) (c r : Fin n → Rat) : Prop :=
  (∀ j, ∀ l, lo j = some l → -τ ≤ r j) ∧
  (∀ j, ∀ u, hi j = some u → r j ≤ τ) ∧
  dot c r < -τ * max 1 (absdot c r)

/-- (RayCheck) `‖r‖∞ = 1`. -/
def Normalized {n : Nat} (r : Fin n → Rat) : Prop :=
  (∀ j, qabs (r j) ≤ 1) ∧ (∃ j, qabs (r j) = 1)

/-- (RayCheck) the toleranced row test of §4.1. -/
def RowPasses {n : Nat} (τ : Rat) (a : Fin n → Rat) (rl ru : Option Rat) (r : Fin n → Rat) :
    Prop :=
  (∀ l, rl = some l → -τ * max 1 (absdot a r) ≤ dot a r) ∧
  (∀ u, ru = some u → dot a r ≤ τ * max 1 (absdot a r))

/-- (RayCheck) the whole toleranced rule of §4.1. -/
def PassesAll {n m : Nat} (τ : Rat) (lo hi : Fin n → Option Rat) (A : Fin m → Fin n → Rat)
    (rl ru : Fin m → Option Rat) (c r : Fin n → Rat) : Prop :=
  Passes τ lo hi c r ∧ ∀ i, RowPasses τ (A i) (rl i) (ru i) r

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

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

/-- (DualBound) -/
theorem sumN_three (f : Fin 3 → Rat) : sumN 3 f = f 0 + f 1 + f 2 := by
  simp [sumN]; grind

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide
theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide
/-- (DualBound) -/
theorem fin3 : ∀ j : Fin 3, j = 0 ∨ j = 1 ∨ j = 2 := by decide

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

/-- (RayCheck) For `d < 0` and `A ≥ 0` there is a step `t ≥ 0` with `t·d = −A`. -/
theorem exists_step {d : Rat} (hd : d < 0) (A : Rat) (hA : 0 ≤ A) :
    ∃ t, 0 ≤ t ∧ t * d = -A := by
  have hne : -d ≠ 0 := by grind
  have hc : A / (-d) * (-d) = A := Rat.div_mul_cancel hne
  refine ⟨A / (-d), ?_, by grind⟩
  apply Classical.byContradiction
  intro ht
  have := Rat.mul_lt_mul_of_pos_right (show A / (-d) < 0 by grind) (show 0 < -d by grind)
  grind

/-- (RayCheck A1) -/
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

/-- (RayCheck A2) -/
theorem dot_along {n : Nat} (c x r : Fin n → Rat) (t : Rat) :
    dot c (along x t r) = dot c x + t * dot c r := by
  unfold dot along
  rw [← sumN_mul, ← sumN_add]
  congr 1
  funext j
  grind

/-- (RayCheck A4, one row) -/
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

/-- (RayCheck A5, columns) -/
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

/-- (RayCheck A5, objective) -/
theorem dot_scale {n : Nat} (c r : Fin n → Rat) (k : Rat) :
    dot c (scale k r) = k * dot c r := by
  unfold dot scale
  rw [← sumN_mul]
  congr 1
  funext j
  grind

/-- (RayCheck A5, sign) -/
theorem dot_scale_neg_iff {n : Nat} (c r : Fin n → Rat) {k : Rat} (hk : 0 < k) :
    dot c (scale k r) < 0 ↔ dot c r < 0 := by
  rw [dot_scale]
  exact mul_neg_iff_of_pos hk

/-- (RayCheck) `(a)`, `(a, b)`; (DualBound) `(a, b, e)`. -/
def v1 (a : Rat) : Fin 1 → Rat := fun _ => a
def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j.val = 0 then a else b
def ob2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j.val = 0 then a else b
def v3 (a b e : Rat) : Fin 3 → Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else e
def ob3 (a b e : Option Rat) : Fin 3 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else e

theorem dot_v1 (a b : Rat) : dot (v1 a) (v1 b) = a * b := by
  unfold dot; rw [sumN_one]; rfl
theorem dot_v2 (a b : Rat) (y : Fin 2 → Rat) : dot (v2 a b) y = a * y 0 + b * y 1 := by
  unfold dot; rw [sumN_two]; rfl
theorem dot_v3 (a b e : Rat) (y : Fin 3 → Rat) :
    dot (v3 a b e) y = a * y 0 + b * y 1 + e * y 2 := by
  unfold dot; rw [sumN_three]; rfl

/-! ## The mixed-integer problem -/

/-- `q` is an integer. -/
def IsInt (q : Rat) : Prop := ∃ z : Int, q = z

/-- A mixed-integer problem: column bounds, rows, cost (minimized), integer columns. -/
structure MIP (n m : Nat) where
  lo : Fin n → Option Rat
  hi : Fin n → Option Rat
  A : Fin m → Fin n → Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  c : Fin n → Rat
  I : Fin n → Prop

variable {n m : Nat}

/-- The same problem with the cost replaced by `c'` (`lp.withObjective(c')`). -/
def MIP.withCost (P : MIP n m) (c' : Fin n → Rat) : MIP n m := { P with c := c' }

/-- `x` is feasible for the relaxation (RayCheck's `Feasible`). -/
def RelaxFeasible (P : MIP n m) (x : Fin n → Rat) : Prop :=
  Feasible P.lo P.hi P.A P.rl P.ru x

/-- `x` is mixed-integer feasible. -/
def MIFeasible (P : MIP n m) (x : Fin n → Rat) : Prop :=
  RelaxFeasible P x ∧ ∀ j, P.I j → IsInt (x j)

/-- `r` is an exact ray of the relaxation: `Recedes` on the columns, `RowRecedes` on every
row, `cᵀr < 0` (what the ray check accepts with tolerance 0). -/
def ExactRay (P : MIP n m) (r : Fin n → Rat) : Prop :=
  Recedes P.lo P.hi r ∧ (∀ i, RowRecedes (P.A i) (P.rl i) (P.ru i) r) ∧ dot P.c r < 0

/-- The integer problem is unbounded: mixed-integer feasible points of arbitrarily low cost. -/
def MIUnbounded (P : MIP n m) : Prop :=
  ∀ M : Rat, ∃ x, MIFeasible P x ∧ dot P.c x < M

/-- The relaxation is unbounded. -/
def RelaxUnbounded (P : MIP n m) : Prop :=
  ∀ M : Rat, ∃ x, RelaxFeasible P x ∧ dot P.c x < M

/-! ## Arithmetic helpers -/

theorem isInt_add {a b : Rat} (ha : IsInt a) (hb : IsInt b) : IsInt (a + b) := by
  obtain ⟨z, rfl⟩ := ha; obtain ⟨w, rfl⟩ := hb
  exact ⟨z + w, by rw [Rat.intCast_add]⟩

theorem isInt_mul {a b : Rat} (ha : IsInt a) (hb : IsInt b) : IsInt (a * b) := by
  obtain ⟨z, rfl⟩ := ha; obtain ⟨w, rfl⟩ := hb
  exact ⟨z * w, by rw [Rat.intCast_mul]⟩

theorem isInt_nat (k : Nat) : IsInt (k : Rat) := ⟨k, by rw [Rat.intCast_natCast]⟩

/-- `1/2` is not an integer. -/
theorem not_isInt_half : ¬ IsInt (1 / 2 : Rat) := by
  rintro ⟨z, hz⟩
  have h : ((z * 2 : Int) : Rat) = ((1 : Int) : Rat) := by
    rw [Rat.intCast_mul, ← hz]; push_cast; grind
  have := Rat.intCast_inj.mp h
  omega

/-- `den(q)·q = num(q)`. -/
theorem den_mul_self (q : Rat) : (q.den : Rat) * q = q.num := by
  have h := Rat.num_divInt_den q
  rw [Rat.divInt_eq_div, Rat.intCast_natCast] at h
  have hd : (q.den : Rat) ≠ 0 := by
    have := Rat.natCast_pos.mpr q.den_pos; grind
  have := Rat.div_mul_cancel (a := (q.num : Rat)) hd
  rw [h] at this; grind

/-- Archimedes over `Rat`: every rational is below some natural number. -/
theorem exists_nat_ge (t : Rat) : ∃ k : Nat, t ≤ (k : Rat) := by
  refine ⟨(Rat.ceil t).toNat, ?_⟩
  have h1 := Rat.le_ceil (x := t)
  have h2 : Rat.ceil t ≤ ((Rat.ceil t).toNat : Int) := Int.self_le_toNat _
  have h3 := Rat.intCast_le_intCast.mpr h2
  rw [Rat.intCast_natCast] at h3
  grind

/-- Scaling by `k > 0` does not change the exact row conditions. -/
theorem rowRecedes_scale_iff {a r : Fin n → Rat} {rl ru : Option Rat} {k : Rat} (hk : 0 < k) :
    RowRecedes a rl ru (scale k r) ↔ RowRecedes a rl ru r := by
  unfold RowRecedes
  rw [dot_scale, mul_nonneg_iff_of_pos hk, mul_nonpos_iff_of_pos hk]

/-- Scaling by `k > 0` keeps an exact ray an exact ray (and back). -/
theorem exactRay_scale_iff {P : MIP n m} {r : Fin n → Rat} {k : Rat} (hk : 0 < k) :
    ExactRay P (scale k r) ↔ ExactRay P r := by
  unfold ExactRay
  rw [recedes_scale_iff hk, dot_scale_neg_iff _ _ hk]
  constructor
  · rintro ⟨h1, h2, h3⟩; exact ⟨h1, fun i => (rowRecedes_scale_iff hk).1 (h2 i), h3⟩
  · rintro ⟨h1, h2, h3⟩; exact ⟨h1, fun i => (rowRecedes_scale_iff hk).2 (h2 i), h3⟩

/-! ## U1. A feasible integer point and an exact ray with integer entries on `I` -/

/-- U1 (steps). Every natural step `x + k·r` is mixed-integer feasible. -/
theorem u1_steps_feasible {P : MIP n m} {x r : Fin n → Rat} (hx : MIFeasible P x)
    (hr : ExactRay P r) (hint : ∀ j, P.I j → IsInt (r j)) (k : Nat) :
    MIFeasible P (along x k r) := by
  have hk : (0 : Rat) ≤ k := Rat.natCast_nonneg
  refine ⟨⟨keeps_bounds hx.1.1 hr.1 hk, fun i => row_keeps (hx.1.2 i) (hr.2.1 i) hk⟩,
    fun j hj => ?_⟩
  exact isInt_add (hx.2 j hj) (isInt_mul (isInt_nat k) (hint j hj))

/-- U1 (cost). For `cᵀr < 0` and every level `M` some natural step has cost below `M`. -/
theorem u1_cost_below {n : Nat} (c x r : Fin n → Rat) (hc : dot c r < 0) :
    ∀ M : Rat, ∃ k : Nat, dot c (along x k r) < M := by
  intro M
  by_cases hM : dot c x < M
  · refine ⟨0, ?_⟩; rw [dot_along]; grind
  · obtain ⟨t, ht, htd⟩ := exists_step hc (dot c x - M + 1) (by grind)
    obtain ⟨k, hk⟩ := exists_nat_ge t
    refine ⟨k, ?_⟩
    have := Rat.mul_nonneg (show 0 ≤ (k : Rat) - t by grind) (show 0 ≤ -dot c r by grind)
    rw [dot_along]; grind

/-- **U1.** A mixed-integer feasible point and an exact ray whose entries on the integer
columns are integers make the integer problem unbounded, along natural steps. -/
theorem u1_unbounded {P : MIP n m} {x r : Fin n → Rat} (hx : MIFeasible P x)
    (hr : ExactRay P r) (hint : ∀ j, P.I j → IsInt (r j)) : MIUnbounded P := by
  intro M
  obtain ⟨k, hk⟩ := u1_cost_below P.c x r hr.2.2 M
  exact ⟨_, u1_steps_feasible hx hr hint k, hk⟩

/-! ## U2. A rational ray is enough -/

/-- **U2 (common denominator).** Every `f : Fin n → Rat` has a natural `q > 0` with every
`q·f_j` an integer. -/
theorem common_denominator : ∀ (n : Nat) (f : Fin n → Rat),
    ∃ q : Nat, 0 < q ∧ ∀ j, IsInt ((q : Rat) * f j) := by
  intro n
  induction n with
  | zero => intro f; exact ⟨1, by decide, fun j => j.elim0⟩
  | succ n ih =>
    intro f
    obtain ⟨q, hq, hint⟩ := ih (fun i => f i.castSucc)
    refine ⟨q * (f (Fin.last n)).den, Nat.mul_pos hq (f (Fin.last n)).den_pos, fun j => ?_⟩
    induction j using Fin.lastCases with
    | last =>
      have h := den_mul_self (f (Fin.last n))
      have e : ((q * (f (Fin.last n)).den : Nat) : Rat) * f (Fin.last n)
          = (q : Rat) * ((f (Fin.last n)).den * f (Fin.last n)) := by push_cast; grind
      rw [e, h]
      exact isInt_mul (isInt_nat q) ⟨_, rfl⟩
    | cast i =>
      have e : ((q * (f (Fin.last n)).den : Nat) : Rat) * f i.castSucc
          = ((f (Fin.last n)).den : Rat) * ((q : Rat) * f i.castSucc) := by push_cast; grind
      rw [e]
      exact isInt_mul (isInt_nat _) (hint i)

/-- **U2 (scaled ray).** Every exact ray `r` over `Rat` has a natural `q > 0` such that
`q·r` is an exact ray with integer entries on every column. -/
theorem u2_integer_ray {P : MIP n m} {r : Fin n → Rat} (hr : ExactRay P r) :
    ∃ q : Nat, 0 < q ∧ ExactRay P (scale q r) ∧ (∀ j, IsInt (scale q r j)) ∧
      dot P.c (scale q r) < 0 := by
  obtain ⟨q, hq, hint⟩ := common_denominator n r
  have hq' : (0 : Rat) < q := Rat.natCast_pos.mpr hq
  have hs := (exactRay_scale_iff (P := P) hq').2 hr
  exact ⟨q, hq, hs, hint, hs.2.2⟩

/-- **U2 (steps).** With that `q`, every point `x + (k·q)·r`, `k` natural, is mixed-integer
feasible, and its cost goes below every level. -/
theorem u2_steps {P : MIP n m} {x r : Fin n → Rat} (hx : MIFeasible P x)
    (hr : ExactRay P r) :
    ∃ q : Nat, 0 < q ∧ (∀ k : Nat, MIFeasible P (along x ((k : Rat) * q) r)) ∧
      ∀ M : Rat, ∃ k : Nat, dot P.c (along x ((k : Rat) * q) r) < M := by
  obtain ⟨q, hq, hs, hint, hc⟩ := u2_integer_ray hr
  have e : ∀ k : Nat, along x ((k : Rat) * q) r = along x k (scale q r) := by
    intro k; funext j; simp only [along, scale]; grind
  refine ⟨q, hq, fun k => ?_, fun M => ?_⟩
  · rw [e]; exact u1_steps_feasible hx hs (fun j _ => hint j) k
  · obtain ⟨k, hk⟩ := u1_cost_below P.c x (scale q r) hc M
    exact ⟨k, by rw [e]; exact hk⟩

/-- **U2 (headline).** A mixed-integer feasible point and an exact rational ray of the
relaxation make the integer problem unbounded, whatever the ray's entries on `I`. -/
theorem mi_unbounded_of_point_and_ray {P : MIP n m} {x r : Fin n → Rat}
    (hx : MIFeasible P x) (hr : ExactRay P r) : MIUnbounded P := by
  obtain ⟨q, _, hs, hint, _⟩ := u2_integer_ray hr
  exact u1_unbounded hx hs (fun j _ => hint j)

/-! ## U3. The feasibility search looks at the right set -/

/-- **U3 (same set).** The mixed-integer feasible points of the problem with any cost `c'`
(in particular `0`) are those of the problem. -/
theorem u3_same_set (P : MIP n m) (c' : Fin n → Rat) (x : Fin n → Rat) :
    MIFeasible (P.withCost c') x ↔ MIFeasible P x := Iff.rfl

/-- **U3 (no point).** Without a mixed-integer feasible point the integer problem is not
unbounded, whatever the relaxation does: the answer `infeasible` is the true one. -/
theorem u3_infeasible_not_unbounded {P : MIP n m} (h : ∀ x, ¬ MIFeasible P x) :
    ¬ MIUnbounded P := by
  intro hu
  obtain ⟨x, hx, _⟩ := hu 0
  exact h x hx

/-- **U3 (the table of §9.5).** With an exact ray: a point found by the zero-cost search makes
the answer `unbounded` true; "no point" from the zero-cost search makes `infeasible` true. -/
theorem u3_answer_table {P : MIP n m} {r : Fin n → Rat} (hr : ExactRay P r) :
    (∀ x, MIFeasible (P.withCost (fun _ => 0)) x → MIUnbounded P) ∧
    ((∀ x, ¬ MIFeasible (P.withCost (fun _ => 0)) x) →
      (∀ x, ¬ MIFeasible P x) ∧ ¬ MIUnbounded P) := by
  refine ⟨fun x hx => mi_unbounded_of_point_and_ray ((u3_same_set P _ x).1 hx) hr,
    fun h => ⟨fun x hx => h x hx, u3_infeasible_not_unbounded (fun x hx => h x hx)⟩⟩

/-! ## U4. The two models of the group's Note -/

/-- The Note's models: `x, y` binary, `z ≥ 0` integer and in no row, the row
`a·x + a·y = 1`, minimize `−z`.  `a = 1` is model (a), `a = 2` is model (b). -/
def noteMIP (a : Rat) : MIP 3 1 where
  lo := fun _ => some 0
  hi := ob3 (some 1) (some 1) none
  A := fun _ => v3 a a 0
  rl := fun _ => some 1
  ru := fun _ => some 1
  c := v3 0 0 (-1)
  I := fun _ => True

/-- A point inside `[0,1]² × [0,∞)` on the row is feasible for the relaxation. -/
theorem note_relax_of (a : Rat) (x : Fin 3 → Rat) (h0 : 0 ≤ x 0) (h0' : x 0 ≤ 1)
    (h1 : 0 ≤ x 1) (h1' : x 1 ≤ 1) (h2 : 0 ≤ x 2) (hrow : a * x 0 + a * x 1 = 1) :
    RelaxFeasible (noteMIP a) x := by
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
  · simp [noteMIP] at hl; subst hl
    rcases fin3 j with rfl | rfl | rfl <;> assumption
  · rcases fin3 j with rfl | rfl | rfl <;> simp [noteMIP, ob3] at hu <;> subst hu <;> assumption
  · simp [noteMIP] at hl; subst hl; simp only [noteMIP]; rw [dot_v3]; grind
  · simp [noteMIP] at hu; subst hu; simp only [noteMIP]; rw [dot_v3]; grind

/-- The ray `(0, 0, 1)` is exact on both models, with cost `−1`. -/
theorem note_ray (a : Rat) :
    ExactRay (noteMIP a) (v3 0 0 1) ∧ dot (noteMIP a).c (v3 0 0 1) = -1 := by
  have hc : dot (noteMIP a).c (v3 0 0 1) = -1 := by
    simp only [noteMIP]; rw [dot_v3]; simp [v3]; grind
  refine ⟨⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩,
    fun i => ⟨fun l _ => ?_, fun u _ => ?_⟩, by rw [hc]; grind⟩, hc⟩
  · rcases fin3 j with rfl | rfl | rfl <;> simp [v3] <;> grind
  · rcases fin3 j with rfl | rfl | rfl <;> simp [noteMIP, ob3] at hu <;> simp [v3]
  · simp only [noteMIP]; rw [dot_v3]; simp [v3]; grind
  · simp only [noteMIP]; rw [dot_v3]; simp [v3]; grind

/-- **U4 (a).** With the row `x + y = 1`: `(1, 0, 0)` is mixed-integer feasible, `(0, 0, 1)` is
an exact ray with cost `−1`, and the integer problem is unbounded. -/
theorem u4a_unbounded :
    MIFeasible (noteMIP 1) (v3 1 0 0) ∧ ExactRay (noteMIP 1) (v3 0 0 1) ∧
      dot (noteMIP 1).c (v3 0 0 1) = -1 ∧ MIUnbounded (noteMIP 1) := by
  have hx : MIFeasible (noteMIP 1) (v3 1 0 0) := by
    refine ⟨note_relax_of 1 _ ?_ ?_ ?_ ?_ ?_ ?_, ?_⟩
    any_goals (simp [v3] <;> grind)
    intro j _
    · rcases fin3 j with rfl | rfl | rfl
      · exact ⟨1, by simp [v3]⟩
      · exact ⟨0, by simp [v3]⟩
      · exact ⟨0, by simp [v3]⟩
  obtain ⟨hr, hc⟩ := note_ray 1
  exact ⟨hx, hr, hc, mi_unbounded_of_point_and_ray hx hr⟩

/-- In model (b) no point has integer `x` and `y`: `2x + 2y = 1` has no integer solution. -/
theorem note_b_no_point : ∀ x, ¬ MIFeasible (noteMIP 2) x := by
  intro x hx
  have hrow := (hx.1.2 0).1 1 rfl
  have hrow' := (hx.1.2 0).2 1 rfl
  simp only [noteMIP] at hrow hrow'
  rw [dot_v3] at hrow hrow'
  obtain ⟨z, hz⟩ := hx.2 0 trivial
  obtain ⟨w, hw⟩ := hx.2 1 trivial
  rw [hz, hw] at hrow hrow'
  have h : ((2 * z + 2 * w : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; grind
  have := Rat.intCast_inj.mp h
  omega

/-- **U4 (b).** With the row `2x + 2y = 1`: `(0, 0, 1)` is still an exact ray, the relaxation
has the feasible point `(1/2, 0, 0)` and is unbounded, and there is no mixed-integer
feasible point. -/
theorem u4b_infeasible :
    ExactRay (noteMIP 2) (v3 0 0 1) ∧ RelaxFeasible (noteMIP 2) (v3 (1 / 2) 0 0) ∧
      RelaxUnbounded (noteMIP 2) ∧ (∀ x, ¬ MIFeasible (noteMIP 2) x) := by
  obtain ⟨hr, _⟩ := note_ray 2
  have hx : RelaxFeasible (noteMIP 2) (v3 (1 / 2) 0 0) := by
    refine note_relax_of 2 _ ?_ ?_ ?_ ?_ ?_ ?_ <;> simp [v3] <;> grind
  refine ⟨hr, hx, fun M => ?_, note_b_no_point⟩
  obtain ⟨k, hk⟩ := u1_cost_below (noteMIP 2).c (v3 (1 / 2) 0 0) (v3 0 0 1) hr.2.2 M
  have hk0 : (0 : Rat) ≤ k := Rat.natCast_nonneg
  exact ⟨_, ⟨keeps_bounds hx.1 hr.1 hk0, fun i => row_keeps (hx.2 i) (hr.2.1 i) hk0⟩, hk⟩

/-! ## U5. Where the claims stop -/

theorem absdot_v2 (a b : Rat) (y : Fin 2 → Rat) :
    absdot (v2 a b) y = qabs (a * y 0) + qabs (b * y 1) := by
  unfold absdot; rw [sumN_two]; rfl

theorem v2_zero (a b : Rat) : v2 a b 0 = a := rfl
theorem v2_one (a b : Rat) : v2 a b 1 = b := rfl

theorem one_le_max (X : Rat) : 1 ≤ max 1 X := by
  rw [Rat.max_def]; split <;> grind

/-- U5 (a) data: `x ≥ 0` integer, `y ∈ [0, 1]`, the row `x − 1000000·y ≤ 0`, minimize `−x`. -/
def tolMIP : MIP 2 1 where
  lo := fun _ => some 0
  hi := ob2 none (some 1)
  A := fun _ => v2 1 (-1000000)
  rl := fun _ => none
  ru := fun _ => some 0
  c := v2 (-1) 0
  I := fun j => j = 0

/-- The direction `(1, 1/1000000)`. -/
def tolDir : Fin 2 → Rat := v2 1 (1 / 1000000)

/-- The column tolerance `1/1000000`. -/
def tau : Rat := 1 / 1000000

/-- Every relaxation point of `tolMIP` has cost `≥ −1000000`. -/
theorem tol_bounded (x : Fin 2 → Rat) (hx : RelaxFeasible tolMIP x) :
    -1000000 ≤ dot tolMIP.c x := by
  have hrow := (hx.2 0).2 0 rfl
  have hy := (hx.1 1).2 1 rfl
  simp only [tolMIP] at hrow ⊢
  rw [dot_v2] at hrow ⊢
  grind

/-- **U5 (a).** A direction that is a ray only within a tolerance proves nothing: `tolDir`
meets the row exactly, misses `y`'s upper bound by `1/1000000` (so it is not an exact ray),
has max-norm 1 and passes the whole toleranced rule of §4.1 with `τ = 1/1000000`; `(0, 0)` is
mixed-integer feasible; and the problem is bounded (cost `≥ −1000000` on every relaxation
point), so neither the relaxation nor the integer problem is unbounded. -/
theorem u5a_tolerance_proves_nothing :
    dot (tolMIP.A 0) tolDir = 0 ∧ tolDir 1 = 1 / 1000000 ∧ tolMIP.hi 1 = some 1 ∧
      ¬ Recedes tolMIP.lo tolMIP.hi tolDir ∧ ¬ ExactRay tolMIP tolDir ∧
      Normalized tolDir ∧
      PassesAll tau tolMIP.lo tolMIP.hi tolMIP.A tolMIP.rl tolMIP.ru tolMIP.c tolDir ∧
      MIFeasible tolMIP (v2 0 0) ∧
      (∀ x, RelaxFeasible tolMIP x → -1000000 ≤ dot tolMIP.c x) ∧
      ¬ RelaxUnbounded tolMIP ∧ ¬ MIUnbounded tolMIP := by
  have hrow : dot (tolMIP.A 0) tolDir = 0 := by
    simp only [tolMIP, tolDir]; rw [dot_v2, v2_zero, v2_one]; grind
  have hnr : ¬ Recedes tolMIP.lo tolMIP.hi tolDir := by
    intro h
    have := (h 1).2 1 rfl
    unfold tolDir at this; rw [v2_one] at this; grind
  have hcost : dot tolMIP.c tolDir = -1 := by
    simp only [tolMIP, tolDir]; rw [dot_v2, v2_zero, v2_one]; grind
  have habs : absdot tolMIP.c tolDir = 1 := by
    simp only [tolMIP, tolDir]; rw [absdot_v2, v2_zero, v2_one]; unfold qabs; grind
  refine ⟨hrow, by unfold tolDir; rw [v2_one], rfl, hnr, fun h => hnr h.1,
    ⟨fun j => ?_, ⟨0, ?_⟩⟩,
    ⟨⟨fun j l _ => ?_, fun j u hu => ?_, ?_⟩, fun i => ⟨fun l hl => ?_, fun u _ => ?_⟩⟩,
    ⟨⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩,
      fun j _ => ?_⟩, tol_bounded, fun hu => ?_, fun hu => ?_⟩
  · unfold tolDir qabs
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; grind
    · rw [v2_one]; have h1 : (0 : Rat) < 1 / 1000000 := by grind
      have h2 : (1 / 1000000 : Rat) ≤ 1 := by grind
      split <;> grind
  · unfold tolDir qabs; rw [v2_zero]; grind
  · unfold tolDir tau
    rcases fin2 j with rfl | rfl
    · rw [v2_zero]; grind
    · rw [v2_one]; grind
  · rcases fin2 j with rfl | rfl
    · simp [tolMIP, ob2] at hu
    · unfold tolDir tau; rw [v2_one]; grind
  · rw [hcost, habs, tau, Rat.max_def]; grind
  · simp [tolMIP] at hl
  · have := one_le_max (absdot (tolMIP.A i) tolDir)
    have := Rat.mul_nonneg (show (0 : Rat) ≤ tau by unfold tau; grind)
      (show (0 : Rat) ≤ max 1 (absdot (tolMIP.A i) tolDir) by grind)
    rw [fin1 i, hrow]; exact this
  · simp [tolMIP] at hl; subst hl; rcases fin2 j with rfl | rfl <;> simp [v2] <;> grind
  · rcases fin2 j with rfl | rfl <;> simp [tolMIP, ob2] at hu <;> subst hu <;> simp [v2] <;> grind
  · simp [tolMIP] at hl
  · simp [tolMIP] at hu; subst hu; simp only [tolMIP]; rw [dot_v2]; simp [v2] <;> grind
  · exact ⟨0, by rcases fin2 j with rfl | rfl <;> simp [v2]⟩
  · obtain ⟨x, hx, hlt⟩ := hu (-1000000); have := tol_bounded x hx; grind
  · obtain ⟨x, hx, hlt⟩ := hu (-1000000); have := tol_bounded x hx.1; grind

/-- U5 (b) data: `x, y ≥ 0` integer, rows `x − y ≤ 0` and `y ≤ 1`, minimize `−x`. -/
def fullMIP : MIP 2 2 where
  lo := fun _ => some 0
  hi := fun _ => none
  A := fun i => if i.val = 0 then v2 1 (-1) else v2 0 1
  rl := fun _ => none
  ru := ob2 (some 0) (some 1)
  c := v2 (-1) 0
  I := fun _ => True

/-- The same problem with the row `y ≤ 1` dropped. -/
def droppedMIP : MIP 2 1 where
  lo := fun _ => some 0
  hi := fun _ => none
  A := fun _ => v2 1 (-1)
  rl := fun _ => none
  ru := fun _ => some 0
  c := v2 (-1) 0
  I := fun _ => True

/-- **U5 (b).** The ray must be a ray of the problem the point is feasible for: `(1, 1)` is an
exact ray of the problem with the row `y ≤ 1` dropped (which is unbounded), `(0, 0)` is a
mixed-integer feasible point of the full problem, `(1, 1)` breaks the dropped row's exact
condition, and the full problem is bounded (cost `≥ −1`), so not unbounded. -/
theorem u5b_ray_of_the_wrong_problem :
    ExactRay droppedMIP (v2 1 1) ∧ MIFeasible fullMIP (v2 0 0) ∧ MIUnbounded droppedMIP ∧
      ¬ RowRecedes (fullMIP.A 1) (fullMIP.rl 1) (fullMIP.ru 1) (v2 1 1) ∧
      ¬ ExactRay fullMIP (v2 1 1) ∧
      (∀ x, RelaxFeasible fullMIP x → -1 ≤ dot fullMIP.c x) ∧ ¬ MIUnbounded fullMIP := by
  have hr : ExactRay droppedMIP (v2 1 1) := by
    refine ⟨fun j => ⟨fun l _ => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u _ => ?_⟩,
      ?_⟩
    · rcases fin2 j with rfl | rfl <;> simp [v2] <;> grind
    · simp [droppedMIP] at hu
    · simp [droppedMIP] at hl
    · simp only [droppedMIP]; rw [dot_v2]; simp [v2] <;> grind
    · simp only [droppedMIP]; rw [dot_v2]; simp [v2] <;> grind
  have hd : MIFeasible droppedMIP (v2 0 0) := by
    refine ⟨⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩,
      fun j _ => ⟨0, by rcases fin2 j with rfl | rfl <;> simp [v2] <;> grind⟩⟩
    · simp [droppedMIP] at hl; subst hl; rcases fin2 j with rfl | rfl <;> simp [v2] <;> grind
    · simp [droppedMIP] at hu
    · simp [droppedMIP] at hl
    · simp [droppedMIP] at hu; subst hu; simp only [droppedMIP]; rw [dot_v2]; simp [v2] <;> grind
  have hf : MIFeasible fullMIP (v2 0 0) := by
    refine ⟨⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩,
      fun j _ => ⟨0, by rcases fin2 j with rfl | rfl <;> simp [v2] <;> grind⟩⟩
    · simp [fullMIP] at hl; subst hl; rcases fin2 j with rfl | rfl <;> simp [v2] <;> grind
    · simp [fullMIP] at hu
    · simp [fullMIP] at hl
    · rcases fin2 i with rfl | rfl <;> simp [fullMIP, ob2] at hu <;> subst hu <;>
        simp [fullMIP, dot_v2, v2] <;> grind
  have hnot : ¬ RowRecedes (fullMIP.A 1) (fullMIP.rl 1) (fullMIP.ru 1) (v2 1 1) := by
    intro h
    have := h.2 1 rfl
    simp only [fullMIP] at this; simp at this; rw [dot_v2] at this; simp [v2] at this
    grind
  have hb : ∀ x, RelaxFeasible fullMIP x → -1 ≤ dot fullMIP.c x := by
    intro x hx
    have h0 := (hx.2 0).2 0 rfl
    have h1 := (hx.2 1).2 1 rfl
    simp only [fullMIP] at h0 h1 ⊢
    simp at h0 h1
    rw [dot_v2] at h0 h1 ⊢
    grind
  refine ⟨hr, hf, mi_unbounded_of_point_and_ray hd hr, hnot, fun h => hnot (h.2.1 1), hb,
    fun hu => ?_⟩
  obtain ⟨x, hx, hlt⟩ := hu (-1); have := hb x hx.1; grind

/-- **U5 (c).** The point must be integer: model (b) of U4 has a relaxation point and an exact
ray, and its integer problem is not unbounded (it has no mixed-integer point). -/
theorem u5c_point_must_be_integer :
    RelaxFeasible (noteMIP 2) (v3 (1 / 2) 0 0) ∧ ExactRay (noteMIP 2) (v3 0 0 1) ∧
      ¬ MIUnbounded (noteMIP 2) := by
  obtain ⟨hr, hx, _, hno⟩ := u4b_infeasible
  exact ⟨hx, hr, u3_infeasible_not_unbounded hno⟩

/-- U5 (d) data: one column `x ≥ 0` integer, no row, minimize `−x`. -/
def halfMIP : MIP 1 0 where
  lo := fun _ => some 0
  hi := fun _ => none
  A := fun i => i.elim0
  rl := fun i => i.elim0
  ru := fun i => i.elim0
  c := v1 (-1)
  I := fun _ => True

/-- **U5 (d).** U1 needs the integer entries: `(1/2)` is an exact ray on an integer column and
`(0)` is mixed-integer feasible, but `0 + 1·(1/2)` is not; the step `2·r` (U2's `q·r`) is. -/
theorem u5d_half_step :
    MIFeasible halfMIP (v1 0) ∧ ExactRay halfMIP (v1 (1 / 2)) ∧
      ¬ MIFeasible halfMIP (along (v1 0) 1 (v1 (1 / 2))) ∧
      MIFeasible halfMIP (along (v1 0) 1 (scale 2 (v1 (1 / 2)))) := by
  refine ⟨⟨⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => i.elim0⟩,
      fun _ _ => ⟨0, by simp [v1] <;> grind⟩⟩,
    ⟨fun j => ⟨fun l _ => ?_, fun u hu => ?_⟩, fun i => i.elim0, ?_⟩, fun h => ?_,
    ⟨⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => i.elim0⟩,
      fun _ _ => ⟨1, ?_⟩⟩⟩
  · simp [halfMIP] at hl; subst hl; simp [v1] <;> grind
  · simp [halfMIP] at hu
  · simp [v1] <;> grind
  · simp [halfMIP] at hu
  · simp only [halfMIP]; rw [dot_v1]; grind
  · apply not_isInt_half
    have := h.2 0 trivial
    simp only [along, v1] at this
    have e : (0 : Rat) + 1 * (1 / 2) = 1 / 2 := by grind
    rw [e] at this; exact this
  · simp [halfMIP] at hl; subst hl; simp [along, scale, v1]; grind
  · simp [halfMIP] at hu
  · simp [along, scale, v1]; grind

end UnboundedInteger

#print axioms UnboundedInteger.u1_steps_feasible
#print axioms UnboundedInteger.u1_cost_below
#print axioms UnboundedInteger.u1_unbounded
#print axioms UnboundedInteger.common_denominator
#print axioms UnboundedInteger.u2_integer_ray
#print axioms UnboundedInteger.u2_steps
#print axioms UnboundedInteger.mi_unbounded_of_point_and_ray
#print axioms UnboundedInteger.u3_same_set
#print axioms UnboundedInteger.u3_infeasible_not_unbounded
#print axioms UnboundedInteger.u3_answer_table
#print axioms UnboundedInteger.u4a_unbounded
#print axioms UnboundedInteger.u4b_infeasible
#print axioms UnboundedInteger.u5a_tolerance_proves_nothing
#print axioms UnboundedInteger.u5b_ray_of_the_wrong_problem
#print axioms UnboundedInteger.u5c_point_must_be_integer
#print axioms UnboundedInteger.u5d_half_step
