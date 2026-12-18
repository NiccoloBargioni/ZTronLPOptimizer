/-
  FreeColumnSingletons.lean — the algebra of presolve rule P6, "free column singletons in
  equality rows", over the rationals. Core Lean 4 only (no Mathlib, no imports).

  Setting. A free column x_j (no bounds) has a single entry `a ≠ 0`, in one row, and that row
  is the equation  Σ_k aRow k · x k + a · x_j = b  over the other columns `k : Fin n`.
  The other rows `r : Fin m` have entries `A r k` on the other columns and 0 on x_j.
  The rule removes the row and the column.

  Definitions (what each encodes).
  * `sumN n f`            the finite sum f 0 + … + f (n-1)  (0 for n = 0).
  * `redCost c cj aRow a k`  the reduced problem's cost of column k:  c k − cj · aRow k / a.
  * `redConst c0 cj b a`  the reduced problem's objective constant:  c0 + cj · b / a.
  * `expand aRow a b x`   the value x_j gets back from the other columns:
                          (b − Σ_k aRow k · x k) / a.
  * `yRow cj a`           the removed row's dual multiplier: cj / a.
  * `obj c cj c0 x xj`    the original objective  Σ_k c k · x k + cj · xj + c0.
  * `redObj … x`          the reduced objective   Σ_k redCost k · x k + redConst.
  * `RowHolds aRow a b x xj`  the removed row holds:  Σ_k aRow k · x k + a · xj = b.
  * `dOrig A aRow c y cj a k`  the original reduced cost of column k under the duals
                          (y, yRow):  c k − (Σ_r A r k · y r + aRow k · yRow).
  * `dRed A c y cj aRow a k`  the reduced problem's reduced cost of column k under y:
                          redCost k − Σ_r A r k · y r.
  * `rayOf aRow a d`      the x_j-component forced on a direction d of the other columns:
                          −(Σ_k aRow k · d k) / a.
  * In P8 the reduced basis is `B : Fin m → Fin q → Rat` (other rows) with entries
    `g : Fin q → Rat` in the removed row; the expanded basis adds x_j (a in the removed row,
    0 in the other rows).
  * In P10 a second free singleton x_l (cost cl) has entry a2 in a second equation
    Σ_k aRow2 k · x k + a2 · x_l = b2; `ajl` is x_l's entry in the first row and `alj` is
    x_j's entry in the second row, both assumed 0.

  Map "statement → theorem name".
  * P1  expanded value satisfies the row            → `expand_satisfies_row`
  * P2  the row determines x_j                      → `row_defines_column`
  * P3  objective preserved under expansion         → `objective_preserved`
  * P4  optimum transfers reduced → original        → `optimum_transfers`
        optimum transfers original → reduced        → `optimum_transfers_back`
  * P5  x_j's own reduced cost is zero              → `own_reduced_cost_zero`
  * P6  the other reduced costs agree               → `reduced_costs_agree`
  * P7  the dual objectives agree                   → `dual_objective_agrees`
  * P8  expanded basis injective                    → `expanded_basis_injective`
        expanded basis surjective                   → `expanded_basis_surjective`
        a = 0 breaks injectivity                    → `expanded_basis_needs_a_nonzero_entry`
  * P9  ray keeps the row                           → `ray_keeps_row`
        ray component is forced                     → `ray_is_forced`
        ray objective                               → `ray_objective`
        ray improves iff reduced ray improves       → `ray_improves_iff`
  * P10 two removals commute (costs)                → `two_in_a_row_costs`
        two removals commute (constant)             → `two_in_a_row_const`
        x_l's cost survives the first removal       → `second_cost_unchanged`
        both of the above together                  → `two_in_a_row`
  Helpers: `sumN_add`, `sumN_mul`, `sumN_zero`, `sumN_congr`, `sumN_lin`, `sumN_redCost`,
  `sumN_zero_mul`.
-/

namespace FreeColumnSingletons

/-! ## Sums (copied from SlackColumns.reference.lean) -/

def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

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

theorem sumN_congr {n : Nat} {f g : Fin n → Rat} (h : ∀ j, f j = g j) : sumN n f = sumN n g := by
  have : f = g := funext h
  rw [this]

/-- A linear combination of two rows of costs, summed against `x`. -/
theorem sumN_lin (n : Nat) (c e x : Fin n → Rat) (t : Rat) :
    sumN n (fun k => (c k + t * e k) * x k) =
      sumN n (fun k => c k * x k) + t * sumN n (fun k => e k * x k) := by
  have h : (fun k => (c k + t * e k) * x k) = (fun k => c k * x k + t * (e k * x k)) := by
    funext k; grind
  rw [h, sumN_add, sumN_mul]

/-- A sum against the zero vector is zero. -/
theorem sumN_zero_mul (n : Nat) (g z : Fin n → Rat) (hz : ∀ t, z t = 0) :
    sumN n (fun t => g t * z t) = 0 := by
  rw [sumN_congr (g := fun _ => 0) (fun t => by rw [hz t]; grind), sumN_zero]

/-! ## The rule -/

def redCost {n : Nat} (c : Fin n → Rat) (cj : Rat) (aRow : Fin n → Rat) (a : Rat) (k : Fin n) :
    Rat := c k - cj * aRow k / a

def redConst (c0 cj b a : Rat) : Rat := c0 + cj * b / a

def expand {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat) : Rat :=
  (b - sumN n (fun k => aRow k * x k)) / a

def yRow (cj a : Rat) : Rat := cj / a

def obj {n : Nat} (c : Fin n → Rat) (cj c0 : Rat) (x : Fin n → Rat) (xj : Rat) : Rat :=
  sumN n (fun k => c k * x k) + cj * xj + c0

def redObj {n : Nat} (c : Fin n → Rat) (cj c0 : Rat) (aRow : Fin n → Rat) (a b : Rat)
    (x : Fin n → Rat) : Rat :=
  sumN n (fun k => redCost c cj aRow a k * x k) + redConst c0 cj b a

def RowHolds {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (x : Fin n → Rat) (xj : Rat) : Prop :=
  sumN n (fun k => aRow k * x k) + a * xj = b

/-- The reduced costs summed against `x`: Σ c x − (cj / a) · Σ aRow x. -/
theorem sumN_redCost {n : Nat} (c : Fin n → Rat) (cj : Rat) (aRow : Fin n → Rat) (a : Rat)
    (x : Fin n → Rat) :
    sumN n (fun k => redCost c cj aRow a k * x k) =
      sumN n (fun k => c k * x k) + (-(cj / a)) * sumN n (fun k => aRow k * x k) := by
  rw [← sumN_lin]
  apply sumN_congr
  intro k
  unfold redCost
  grind

/-! ## P1, P2 -/

theorem expand_satisfies_row {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (ha : a ≠ 0)
    (x : Fin n → Rat) :
    sumN n (fun k => aRow k * x k) + a * expand aRow a b x = b := by
  unfold expand
  grind

theorem row_defines_column {n : Nat} (aRow : Fin n → Rat) (a b : Rat) (ha : a ≠ 0)
    (x : Fin n → Rat) (xj : Rat) :
    sumN n (fun k => aRow k * x k) + a * xj = b → xj = expand aRow a b x := by
  intro h
  unfold expand
  grind

/-! ## P3, P4 -/

theorem objective_preserved {n : Nat} (c : Fin n → Rat) (cj c0 : Rat) (aRow : Fin n → Rat)
    (a b : Rat) (_ha : a ≠ 0) (x : Fin n → Rat) :
    sumN n (fun k => c k * x k) + cj * expand aRow a b x + c0 =
      sumN n (fun k => redCost c cj aRow a k * x k) + redConst c0 cj b a := by
  rw [sumN_redCost]
  unfold expand redConst
  grind

theorem obj_expand {n : Nat} (c : Fin n → Rat) (cj c0 : Rat) (aRow : Fin n → Rat)
    (a b : Rat) (ha : a ≠ 0) (x : Fin n → Rat) :
    obj c cj c0 x (expand aRow a b x) = redObj c cj c0 aRow a b x :=
  objective_preserved c cj c0 aRow a b ha x

theorem optimum_transfers {n : Nat} (c : Fin n → Rat) (cj c0 : Rat) (aRow : Fin n → Rat)
    (a b : Rat) (ha : a ≠ 0) (P : (Fin n → Rat) → Prop) (x : Fin n → Rat)
    (_hx : P x) (hmin : ∀ x', P x' → redObj c cj c0 aRow a b x ≤ redObj c cj c0 aRow a b x') :
    ∀ x' xj', P x' → sumN n (fun k => aRow k * x' k) + a * xj' = b →
      obj c cj c0 x (expand aRow a b x) ≤ obj c cj c0 x' xj' := by
  intro x' xj' hP hrow
  have e := row_defines_column aRow a b ha x' xj' hrow
  rw [e, obj_expand c cj c0 aRow a b ha x, obj_expand c cj c0 aRow a b ha x']
  exact hmin x' hP

theorem optimum_transfers_back {n : Nat} (c : Fin n → Rat) (cj c0 : Rat) (aRow : Fin n → Rat)
    (a b : Rat) (ha : a ≠ 0) (P : (Fin n → Rat) → Prop) (x : Fin n → Rat) (xj : Rat)
    (hrow : sumN n (fun k => aRow k * x k) + a * xj = b) (_hx : P x)
    (hmin : ∀ x' xj', P x' → sumN n (fun k => aRow k * x' k) + a * xj' = b →
      obj c cj c0 x xj ≤ obj c cj c0 x' xj') :
    ∀ x', P x' → redObj c cj c0 aRow a b x ≤ redObj c cj c0 aRow a b x' := by
  intro x' hP
  have e := row_defines_column aRow a b ha x xj hrow
  have h := hmin x' (expand aRow a b x') hP (expand_satisfies_row aRow a b ha x')
  rw [e, obj_expand c cj c0 aRow a b ha x, obj_expand c cj c0 aRow a b ha x'] at h
  exact h

/-! ## P5, P6, P7 (duals) -/

theorem own_reduced_cost_zero (cj a : Rat) (ha : a ≠ 0) : cj - a * yRow cj a = 0 := by
  unfold yRow
  grind

theorem reduced_costs_agree {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (cj : Rat)
    (aRow : Fin n → Rat) (a : Rat) (y : Fin m → Rat) (k : Fin n) :
    c k - (sumN m (fun r => A r k * y r) + aRow k * yRow cj a) =
      redCost c cj aRow a k - sumN m (fun r => A r k * y r) := by
  unfold redCost yRow
  grind

def dOrig {m n : Nat} (A : Fin m → Fin n → Rat) (aRow c : Fin n → Rat) (y : Fin m → Rat)
    (cj a : Rat) (k : Fin n) : Rat :=
  c k - (sumN m (fun r => A r k * y r) + aRow k * yRow cj a)

def dRed {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (cj : Rat) (aRow : Fin n → Rat) (a : Rat) (k : Fin n) : Rat :=
  redCost c cj aRow a k - sumN m (fun r => A r k * y r)

theorem dual_objective_agrees {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat)
    (cj c0 : Rat) (aRow : Fin n → Rat) (a b : Rat) (y : Fin m → Rat)
    (rb : Fin m → Rat) (xb : Fin n → Rat) :
    sumN m (fun r => rb r * y r) + b * yRow cj a +
        sumN n (fun k => xb k * dOrig A aRow c y cj a k) + c0 =
      sumN m (fun r => rb r * y r) + sumN n (fun k => xb k * dRed A c y cj aRow a k) +
        redConst c0 cj b a := by
  have e : sumN n (fun k => xb k * dOrig A aRow c y cj a k) =
      sumN n (fun k => xb k * dRed A c y cj aRow a k) := by
    apply sumN_congr
    intro k
    unfold dOrig dRed
    rw [reduced_costs_agree]
  rw [e]
  unfold yRow redConst
  grind

/-! ## P8 (the basis) -/

theorem expanded_basis_injective {m q : Nat} (B : Fin m → Fin q → Rat) (g : Fin q → Rat)
    (a : Rat) (ha : a ≠ 0)
    (hB : ∀ z : Fin q → Rat, (∀ r, sumN q (fun t => B r t * z t) = 0) → ∀ t, z t = 0) :
    ∀ (z : Fin q → Rat) (zj : Rat), (∀ r, sumN q (fun t => B r t * z t) + 0 * zj = 0) →
      sumN q (fun t => g t * z t) + a * zj = 0 → (∀ t, z t = 0) ∧ zj = 0 := by
  intro z zj hr hi
  have hz : ∀ t, z t = 0 := hB z (fun r => by have := hr r; grind)
  refine ⟨hz, ?_⟩
  rw [sumN_zero_mul q g z hz] at hi
  have h : a * zj = 0 := by grind
  rcases Rat.mul_eq_zero.mp h with h1 | h1
  · exact absurd h1 ha
  · exact h1

theorem expanded_basis_surjective {m q : Nat} (B : Fin m → Fin q → Rat) (g : Fin q → Rat)
    (a : Rat) (ha : a ≠ 0)
    (hB : ∀ w : Fin m → Rat, ∃ z : Fin q → Rat, ∀ r, sumN q (fun t => B r t * z t) = w r) :
    ∀ (w : Fin m → Rat) (wi : Rat), ∃ (z : Fin q → Rat) (zj : Rat),
      (∀ r, sumN q (fun t => B r t * z t) + 0 * zj = w r) ∧
      sumN q (fun t => g t * z t) + a * zj = wi := by
  intro w wi
  obtain ⟨z, hz⟩ := hB w
  refine ⟨z, (wi - sumN q (fun t => g t * z t)) / a, fun r => ?_, ?_⟩
  · rw [hz r]; grind
  · grind

theorem expanded_basis_needs_a_nonzero_entry {m q : Nat} (B : Fin m → Fin q → Rat)
    (g : Fin q → Rat) (a : Rat) (ha : a = 0) :
    ¬ (∀ (z : Fin q → Rat) (zj : Rat), (∀ r, sumN q (fun t => B r t * z t) + 0 * zj = 0) →
      sumN q (fun t => g t * z t) + a * zj = 0 → (∀ t, z t = 0) ∧ zj = 0) := by
  intro h
  have hz : ∀ t : Fin q, (fun _ => (0 : Rat)) t = 0 := fun _ => rfl
  have h1 := h (fun _ => 0) 1
    (fun r => by rw [sumN_zero_mul q (B r) _ hz]; grind)
    (by rw [sumN_zero_mul q g _ hz, ha]; grind)
  have := h1.2
  grind

/-! ## P9 (rays) -/

def rayOf {n : Nat} (aRow : Fin n → Rat) (a : Rat) (d : Fin n → Rat) : Rat :=
  -(sumN n (fun k => aRow k * d k)) / a

theorem ray_keeps_row {n : Nat} (aRow : Fin n → Rat) (a : Rat) (ha : a ≠ 0) (d : Fin n → Rat) :
    sumN n (fun k => aRow k * d k) + a * rayOf aRow a d = 0 := by
  unfold rayOf
  grind

theorem ray_is_forced {n : Nat} (aRow : Fin n → Rat) (a : Rat) (ha : a ≠ 0) (d : Fin n → Rat)
    (dj : Rat) : sumN n (fun k => aRow k * d k) + a * dj = 0 → dj = rayOf aRow a d := by
  intro h
  unfold rayOf
  grind

theorem ray_objective {n : Nat} (c : Fin n → Rat) (cj : Rat) (aRow : Fin n → Rat) (a : Rat)
    (_ha : a ≠ 0) (d : Fin n → Rat) :
    sumN n (fun k => c k * d k) + cj * rayOf aRow a d =
      sumN n (fun k => redCost c cj aRow a k * d k) := by
  rw [sumN_redCost]
  unfold rayOf
  grind

theorem ray_improves_iff {n : Nat} (c : Fin n → Rat) (cj : Rat) (aRow : Fin n → Rat) (a : Rat)
    (ha : a ≠ 0) (d : Fin n → Rat) :
    sumN n (fun k => c k * d k) + cj * rayOf aRow a d < 0 ↔
      sumN n (fun k => redCost c cj aRow a k * d k) < 0 := by
  rw [ray_objective c cj aRow a ha d]

/-! ## P10 (the rule applied twice) -/

/-- After removing x_j (row 1), x_l's cost is `cl − cj · ajl / a`; with `ajl = 0` it is `cl`. -/
theorem second_cost_unchanged (cl cj ajl a : Rat) (h : ajl = 0) : cl - cj * ajl / a = cl := by
  rw [h]; grind

theorem two_in_a_row_costs {n : Nat} (c : Fin n → Rat) (cj cl : Rat)
    (aRow aRow2 : Fin n → Rat) (a a2 ajl alj : Rat) (hjl : ajl = 0) (hlj : alj = 0) (k : Fin n) :
    redCost (redCost c cj aRow a) (cl - cj * ajl / a) aRow2 a2 k =
      redCost (redCost c cl aRow2 a2) (cj - cl * alj / a2) aRow a k := by
  unfold redCost
  rw [hjl, hlj]
  grind

theorem two_in_a_row_const (c0 cj cl b b2 a a2 ajl alj : Rat) (hjl : ajl = 0) (hlj : alj = 0) :
    redConst (redConst c0 cj b a) (cl - cj * ajl / a) b2 a2 =
      redConst (redConst c0 cl b2 a2) (cj - cl * alj / a2) b a := by
  unfold redConst
  rw [hjl, hlj]
  grind

/-- P10: both orders give the same reduced costs (and the closed form
    c k − cj · aRow k / a − cl · aRow2 k / a2) and the same constant. -/
theorem two_in_a_row {n : Nat} (c : Fin n → Rat) (cj cl c0 b b2 : Rat)
    (aRow aRow2 : Fin n → Rat) (a a2 ajl alj : Rat) (hjl : ajl = 0) (hlj : alj = 0) :
    (∀ k, redCost (redCost c cj aRow a) (cl - cj * ajl / a) aRow2 a2 k =
        redCost (redCost c cl aRow2 a2) (cj - cl * alj / a2) aRow a k) ∧
    (∀ k, redCost (redCost c cj aRow a) (cl - cj * ajl / a) aRow2 a2 k =
        c k - cj * aRow k / a - cl * aRow2 k / a2) ∧
    redConst (redConst c0 cj b a) (cl - cj * ajl / a) b2 a2 =
      redConst (redConst c0 cl b2 a2) (cj - cl * alj / a2) b a := by
  refine ⟨fun k => two_in_a_row_costs c cj cl aRow aRow2 a a2 ajl alj hjl hlj k,
    fun k => ?_, two_in_a_row_const c0 cj cl b b2 a a2 ajl alj hjl hlj⟩
  unfold redCost
  rw [hjl]
  grind

end FreeColumnSingletons

#print axioms FreeColumnSingletons.expand_satisfies_row
#print axioms FreeColumnSingletons.row_defines_column
#print axioms FreeColumnSingletons.objective_preserved
#print axioms FreeColumnSingletons.optimum_transfers
#print axioms FreeColumnSingletons.optimum_transfers_back
#print axioms FreeColumnSingletons.own_reduced_cost_zero
#print axioms FreeColumnSingletons.reduced_costs_agree
#print axioms FreeColumnSingletons.dual_objective_agrees
#print axioms FreeColumnSingletons.expanded_basis_injective
#print axioms FreeColumnSingletons.expanded_basis_surjective
#print axioms FreeColumnSingletons.expanded_basis_needs_a_nonzero_entry
#print axioms FreeColumnSingletons.ray_keeps_row
#print axioms FreeColumnSingletons.ray_is_forced
#print axioms FreeColumnSingletons.ray_objective
#print axioms FreeColumnSingletons.ray_improves_iff
#print axioms FreeColumnSingletons.second_cost_unchanged
#print axioms FreeColumnSingletons.two_in_a_row_costs
#print axioms FreeColumnSingletons.two_in_a_row_const
#print axioms FreeColumnSingletons.two_in_a_row
