/-
  CoefficientTightening.lean — exact-arithmetic mathematics behind group PRE-24, the
  presolve rule M4 "coefficient tightening" (SPECIFICATION-v0.2.md §7.3, rows PRE-24).
  Core Lean 4 only (no Mathlib, no imports), over `Rat`.

  Setting. A row with one finite side `rest(x) + a·z ≤ b` over a box, z binary (integer,
  bounds 0 and 1), a > 0, U the row's largest activity over the box and R = U − a the
  largest value of `rest`. If `U − a < b`, then with `δ = b − (U − a)` the rule sets
  `a ← a − δ`, `b ← b − δ`.

  Definitions (names kept from IndicatorRows.lean / RayCheck.lean).
  * `sumN n f`, `dot c x`               finite sum, inner product.
  * `minAct c lo hi`, `maxAct c lo hi`  least / greatest activity over the box.
  * `InBox c lo hi x`                   lo_k ≤ x_k ≤ hi_k for every column with c_k ≠ 0.
  * `snoc f v`                          the row (or point) with one more column, the binary.
  * `delta U a b = b − (U − a)`         the rule's δ for a ≤ row, a > 0.
  * `deltaNeg R a b = b − a − R`        δ for a ≤ row and a < 0 (through z̄ = 1 − z).
  * `deltaGePos L a b = L + a − b`      δ for a ≥ row, a > 0.
  * `deltaGeNeg L a b = L − a − b`      δ for a ≥ row, a < 0.

  Map "statement → theorem".
  * U      `maxAct_snoc_pos`, `maxAct_snoc_neg`, `dot_snoc` (U = R + a for a > 0, U = R for
           a < 0, the row's value is rest + a·z)
  * T1     `t1_core`, `t1_box`
  * T2     `t2_core`, `t2_box`, `t2_strict_example`
  * T3     `t3_example`, `t3_nil_example`
  * T4 (a) `t4a_t1`, `t4a_t2`, `t4a_through_complement`, `t4a_example`
  * T4 (b) `t4b_pos_t1`, `t4b_pos_t2`, `t4b_pos_through_negation`, `t4b_example`,
           `t4b_neg_t1`, `t4b_neg_t2`, `t4b_neg_through_negation`
  * T5     `t5_orders_commute` (true), `t5_U_drops_refuted` (FALSE as worded when U < b),
           `t5_two_binaries_refuted` (the final row loses a point when U < b),
           `t5_U_drops` (true when b ≤ U), `t5_same_integer_points` (true when b ≤ U)
  * T6     `t6_new_coefficient`, `t6_signs`, `t6_redundant`, `t6_redundant_box`
  * T7     (a) `t7a_continuous` (b) `t7b_no_point_lost`, `t7b_point_gained` (the brief's
           "point lost" is FALSE: no point is lost, one is gained) (c) `t7c_range_row`
           (d) `t7d_R_too_small`, `t7d_example` (e) `t7e_no_finite_R`
           (f) `t7f_delta_too_large`, `t7f_smaller_delta_safe`
-/

namespace CoefficientTightening

/-! ## Sums (copied from IndicatorRows.lean) -/

def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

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

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

/-! ## Definitions -/

def minAct {n : Nat} (c lo hi : Fin n → Rat) : Rat :=
  sumN n (fun k => if 0 < c k then c k * lo k else c k * hi k)

def maxAct {n : Nat} (c lo hi : Fin n → Rat) : Rat :=
  sumN n (fun k => if 0 < c k then c k * hi k else c k * lo k)

def InBox {n : Nat} (c lo hi x : Fin n → Rat) : Prop :=
  ∀ k, c k ≠ 0 → lo k ≤ x k ∧ x k ≤ hi k

/-- The row (or point, or bound vector) with one more column at the end: the binary. -/
def snoc {n : Nat} (f : Fin n → Rat) (v : Rat) : Fin (n + 1) → Rat :=
  fun k => if h : k.val < n then f ⟨k.val, h⟩ else v

/-- δ of the rule for a `≤` row and a > 0: `b − (U − a)`. -/
def delta (U a b : Rat) : Rat := b - (U - a)

/-- δ for a `≤` row and a < 0, through z̄ = 1 − z: `b + |a| − R`. -/
def deltaNeg (R a b : Rat) : Rat := b - a - R

/-- δ for a `≥` row and a > 0, L the row's smallest activity: `L + a − b`. -/
def deltaGePos (L a b : Rat) : Rat := L + a - b

/-- δ for a `≥` row and a < 0, L the row's smallest activity: `L − a − b`. -/
def deltaGeNeg (L a b : Rat) : Rat := L - a - b

/-! ## The activity bounds over the box, and U = R + a -/

theorem residual_le_maxAct {n : Nat} (c lo hi x : Fin n → Rat) (hx : InBox c lo hi x) :
    dot c x ≤ maxAct c lo hi := by
  unfold maxAct dot
  apply sumN_le
  intro k
  by_cases h0 : c k = 0
  · rw [h0]; grind
  · have hb := hx k h0
    by_cases hk : 0 < c k
    · simp only [hk, ite_true]; exact mul_le_mul_of_nonneg (Rat.le_of_lt hk) hb.2
    · simp only [hk, ite_false]; exact mul_le_mul_of_nonpos (by grind) hb.1

theorem minAct_le_residual {n : Nat} (c lo hi x : Fin n → Rat) (hx : InBox c lo hi x) :
    minAct c lo hi ≤ dot c x := by
  unfold minAct dot
  apply sumN_le
  intro k
  by_cases h0 : c k = 0
  · rw [h0]; grind
  · have hb := hx k h0
    by_cases hk : 0 < c k
    · simp only [hk, ite_true]; exact mul_le_mul_of_nonneg (Rat.le_of_lt hk) hb.1
    · simp only [hk, ite_false]; exact mul_le_mul_of_nonpos (by grind) hb.2

theorem sumN_snoc {n : Nat} (g : Fin (n + 1) → Rat) :
    sumN (n + 1) g = sumN n (fun i => g i.castSucc) + g (Fin.last n) := rfl

theorem snoc_castSucc {n : Nat} (f : Fin n → Rat) (v : Rat) (i : Fin n) :
    snoc f v i.castSucc = f i := by
  simp [snoc]

theorem snoc_last {n : Nat} (f : Fin n → Rat) (v : Rat) : snoc f v (Fin.last n) = v := by
  simp [snoc]

/-- The row's value is `rest + a·z`. -/
theorem dot_snoc {n : Nat} (c x : Fin n → Rat) (a z : Rat) :
    dot (snoc c a) (snoc x z) = dot c x + a * z := by
  unfold dot
  rw [sumN_snoc]
  simp only [snoc_castSucc, snoc_last]

/-- U for a > 0, z in [0, 1]: `U = R + a` with R = maxAct of `rest`. -/
theorem maxAct_snoc_pos {n : Nat} (c lo hi : Fin n → Rat) (a : Rat) (ha : 0 < a) :
    maxAct (snoc c a) (snoc lo 0) (snoc hi 1) = maxAct c lo hi + a := by
  unfold maxAct
  rw [sumN_snoc]
  simp only [snoc_castSucc, snoc_last, ha, ite_true]
  grind

/-- U for a < 0, z in [0, 1]: `U = R`. -/
theorem maxAct_snoc_neg {n : Nat} (c lo hi : Fin n → Rat) (a : Rat) (ha : a < 0) :
    maxAct (snoc c a) (snoc lo 0) (snoc hi 1) = maxAct c lo hi := by
  unfold maxAct
  rw [sumN_snoc]
  have hn : ¬ (0 < a) := by grind
  simp only [snoc_castSucc, snoc_last, hn, ite_false]
  grind

/-- L for a > 0, z in [0, 1]: `L = Lr` (the smallest of `rest`). -/
theorem minAct_snoc_pos {n : Nat} (c lo hi : Fin n → Rat) (a : Rat) (ha : 0 < a) :
    minAct (snoc c a) (snoc lo 0) (snoc hi 1) = minAct c lo hi := by
  unfold minAct
  rw [sumN_snoc]
  simp only [snoc_castSucc, snoc_last, ha, ite_true]
  grind

/-- L for a < 0, z in [0, 1]: `L = Lr + a`. -/
theorem minAct_snoc_neg {n : Nat} (c lo hi : Fin n → Rat) (a : Rat) (ha : a < 0) :
    minAct (snoc c a) (snoc lo 0) (snoc hi 1) = minAct c lo hi + a := by
  unfold minAct
  rw [sumN_snoc]
  have hn : ¬ (0 < a) := by grind
  simp only [snoc_castSucc, snoc_last, hn, ite_false]
  grind

/-! ## T1. The same integer points -/

/-- T1, scalar core: from `rest ≤ R = U − a` alone (however R is computed), the rule
firing (`U − a < b`) and z ∈ {0, 1}, the row and the tightened row agree. -/
theorem t1_core {r U a b z : Rat} (hr : r ≤ U - a) (hfire : U - a < b)
    (hz : z = 0 ∨ z = 1) :
    r + a * z ≤ b ↔ r + (a - delta U a b) * z ≤ b - delta U a b := by
  unfold delta
  rcases hz with rfl | rfl <;> grind

/-- T1 over a box: `rest = dot c x`, R = maxAct c lo hi, U = R + a (a > 0, see
`maxAct_snoc_pos`). Any column of `rest` integer or continuous: only its bounds are used. -/
theorem t1_box {n : Nat} (c lo hi x : Fin n → Rat) (a b z : Rat) (hx : InBox c lo hi x)
    (hfire : maxAct c lo hi < b) (hz : z = 0 ∨ z = 1) :
    dot c x + a * z ≤ b ↔
      dot c x + (a - delta (maxAct c lo hi + a) a b) * z ≤ b - delta (maxAct c lo hi + a) a b := by
  have hs := residual_le_maxAct c lo hi x hx
  exact t1_core (by grind) (by grind) hz

/-! ## T2. The relaxation does not get weaker -/

/-- T2, scalar core: for 0 ≤ z ≤ 1 and δ ≥ 0 the tightened row implies the row,
through `rest + a·z ≤ b − δ·(1 − z) ≤ b`. -/
theorem t2_core {r a b δ z : Rat} (hδ : 0 ≤ δ) (hz1 : z ≤ 1)
    (h : r + (a - δ) * z ≤ b - δ) :
    r + a * z ≤ b - δ * (1 - z) ∧ b - δ * (1 - z) ≤ b := by
  have hm := Rat.mul_nonneg hδ (show 0 ≤ 1 - z by grind)
  constructor <;> grind

/-- T2 over a box with the rule's δ (δ > 0 when the rule fires). -/
theorem t2_box {n : Nat} (c lo hi x : Fin n → Rat) (a b z : Rat)
    (hfire : maxAct c lo hi < b) (hz1 : z ≤ 1)
    (h : dot c x + (a - delta (maxAct c lo hi + a) a b) * z ≤
      b - delta (maxAct c lo hi + a) a b) :
    dot c x + a * z ≤ b := by
  have hδ : 0 ≤ delta (maxAct c lo hi + a) a b := by unfold delta; grind
  have := t2_core hδ hz1 h
  grind

/-- T2, strictly tighter: on `x + 100·z ≤ 100`, x in [0, 10] (δ = 90, new row
`x + 10·z ≤ 10`), the point (10, 1/2) meets the old row (60 ≤ 100), not the new one
(15 ≤ 10). -/
theorem t2_strict_example :
    (10 : Rat) + 100 * (1 / 2) ≤ 100 ∧ ¬ ((10 : Rat) + 10 * (1 / 2) ≤ 10) := by
  constructor <;> grind

/-! ## T3. The example of the rows -/

def v1 (a : Rat) : Fin 1 → Rat := fun _ => a

theorem maxAct_v1 (c l h : Rat) (hc : 0 < c) : maxAct (v1 c) (v1 l) (v1 h) = c * h := by
  unfold maxAct; rw [sumN_one]; simp [v1, hc]

theorem minAct_v1_neg (c l h : Rat) (hc : c < 0) : minAct (v1 c) (v1 l) (v1 h) = c * h := by
  have hn : ¬ (0 < c) := by grind
  unfold minAct; rw [sumN_one]; simp [v1, hn]

theorem dot_v1 (c x : Rat) : dot (v1 c) (v1 x) = c * x := by
  unfold dot; rw [sumN_one]; rfl

/-- T3. `x + 100·z ≤ 100`, x in [0, 10]: U = 110, R = 10, δ = 90, the row becomes
`x + 10·z ≤ 10`. U is computed on the whole row (x and z) by `maxAct`. -/
theorem t3_example :
    maxAct (snoc (v1 1) 100) (snoc (v1 0) 0) (snoc (v1 10) 1) = 110 ∧
    maxAct (v1 1) (v1 0) (v1 10) = 10 ∧
    delta 110 100 100 = 90 ∧ 100 - delta 110 100 100 = 10 ∧ 100 - delta 110 100 100 = 10 := by
  rw [maxAct_snoc_pos _ _ _ _ (by decide), maxAct_v1 _ _ _ (by decide)]
  unfold delta
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- T3, `nil`: `x + 100·z ≤ 5`, x in [0, 10]: U − a = 10 ≥ 5, the rule does not fire. -/
theorem t3_nil_example :
    ¬ (maxAct (snoc (v1 1) 100) (snoc (v1 0) 0) (snoc (v1 10) 1) - 100 < 5) := by
  rw [maxAct_snoc_pos _ _ _ _ (by decide), maxAct_v1 _ _ _ (by decide)]
  grind

/-! ## T4 (a). A binary with a negative coefficient -/

/-- T4 (a), T1: a < 0, R the largest of `rest`, condition `R < b + |a|`,
`δ = b + |a| − R`; the result is `a ← a + δ` with b unchanged. (The sign of a is not
needed for this equivalence; the rule applies it only when a < 0.) -/
theorem t4a_t1 {r R a b z : Rat} (hr : r ≤ R) (hfire : R < b - a)
    (hz : z = 0 ∨ z = 1) :
    r + a * z ≤ b ↔ r + (a + deltaNeg R a b) * z ≤ b := by
  unfold deltaNeg
  rcases hz with rfl | rfl <;> grind

/-- T4 (a), T2: for z in [0, 1] the tightened row implies the row. -/
theorem t4a_t2 {r R a b z : Rat} (hfire : R < b - a) (hz0 : 0 ≤ z)
    (h : r + (a + deltaNeg R a b) * z ≤ b) : r + a * z ≤ b := by
  have hm := Rat.mul_nonneg (show 0 ≤ deltaNeg R a b by unfold deltaNeg; grind) hz0
  grind

/-- T4 (a), the derivation: with z̄ = 1 − z the row is `rest + |a|·z̄ ≤ b + |a|`; that row
has a positive coefficient, U' = R + |a|, and the rule of T1 on it uses exactly
`deltaNeg`; its result, written back in z, is `rest + (a + δ)·z ≤ b`. -/
theorem t4a_through_complement (r R a b z : Rat) :
    (r + a * z ≤ b ↔ r + (-a) * (1 - z) ≤ b + -a) ∧
    delta (R + -a) (-a) (b + -a) = deltaNeg R a b ∧
    (r + (-a - deltaNeg R a b) * (1 - z) ≤ (b + -a) - deltaNeg R a b ↔
      r + (a + deltaNeg R a b) * z ≤ b) := by
  unfold delta deltaNeg
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T4 (a), the rows' example: `x − 100·y ≤ 0`, x in [0, 10]: U = R = 10, δ = 90, the
row becomes `x − 10·y ≤ 0`, i.e. `x ≤ 10·y`. -/
theorem t4a_example :
    maxAct (snoc (v1 1) (-100)) (snoc (v1 0) 0) (snoc (v1 10) 1) = 10 ∧
    deltaNeg 10 (-100) 0 = 90 ∧ (-100 : Rat) + deltaNeg 10 (-100) 0 = -10 := by
  rw [maxAct_snoc_neg _ _ _ _ (by decide), maxAct_v1 _ _ _ (by decide)]
  unfold deltaNeg
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-! ## T4 (b). A `≥` row -/

/-- T4 (b), a > 0, T1: `rest + a·z ≥ b`, L the row's smallest activity (= the smallest of
`rest`, `minAct_snoc_pos`), condition `b < L + a`, `δ = L + a − b`; result `a ← a − δ`
(= b − L), b unchanged. -/
theorem t4b_pos_t1 {r L a b z : Rat} (hr : L ≤ r) (hfire : b < L + a)
    (hz : z = 0 ∨ z = 1) :
    b ≤ r + a * z ↔ b ≤ r + (a - deltaGePos L a b) * z := by
  unfold deltaGePos
  rcases hz with rfl | rfl <;> grind

/-- T4 (b), a > 0, T2. -/
theorem t4b_pos_t2 {r L a b z : Rat} (hfire : b < L + a) (hz0 : 0 ≤ z)
    (h : b ≤ r + (a - deltaGePos L a b) * z) : b ≤ r + a * z := by
  have hm := Rat.mul_nonneg (show 0 ≤ deltaGePos L a b by unfold deltaGePos; grind) hz0
  grind

/-- T4 (b), a > 0, through the negation: `−rest + (−a)·z ≤ −b` is case (a) with R = −L;
its δ is `deltaGePos`, its condition is `b < L + a`, and its result is the ≥ row above. -/
theorem t4b_pos_through_negation (r L a b z : Rat) :
    (b ≤ r + a * z ↔ -r + (-a) * z ≤ -b) ∧
    deltaNeg (-L) (-a) (-b) = deltaGePos L a b ∧
    (-L < -b - -a ↔ b < L + a) ∧
    (-r + (-a + deltaNeg (-L) (-a) (-b)) * z ≤ -b ↔ b ≤ r + (a - deltaGePos L a b) * z) := by
  unfold deltaNeg deltaGePos
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- T4 (b), the rows' example: `100·y − x ≥ 0`, x in [0, 10]: L = −10, δ = 90, the row
becomes `10·y − x ≥ 0`. -/
theorem t4b_example :
    minAct (snoc (v1 (-1)) 100) (snoc (v1 0) 0) (snoc (v1 10) 1) = -10 ∧
    deltaGePos (-10) 100 0 = 90 ∧ (100 : Rat) - deltaGePos (-10) 100 0 = 10 := by
  rw [minAct_snoc_pos _ _ _ _ (by decide), minAct_v1_neg _ _ _ (by decide)]
  unfold deltaGePos
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T4 (b), a < 0, T1: L = Lr + a (`minAct_snoc_neg`), the hypothesis `L − a ≤ rest`,
condition `b < L − a`, `δ = L − a − b`; result `a ← a + δ`, `b ← b + δ`. -/
theorem t4b_neg_t1 {r L a b z : Rat} (hr : L - a ≤ r) (hfire : b < L - a)
    (hz : z = 0 ∨ z = 1) :
    b ≤ r + a * z ↔ b + deltaGeNeg L a b ≤ r + (a + deltaGeNeg L a b) * z := by
  unfold deltaGeNeg
  rcases hz with rfl | rfl <;> grind

/-- T4 (b), a < 0, T2. -/
theorem t4b_neg_t2 {r L a b z : Rat} (hfire : b < L - a) (hz1 : z ≤ 1)
    (h : b + deltaGeNeg L a b ≤ r + (a + deltaGeNeg L a b) * z) : b ≤ r + a * z := by
  have hm := Rat.mul_nonneg (show 0 ≤ deltaGeNeg L a b by unfold deltaGeNeg; grind)
    (show 0 ≤ 1 - z by grind)
  grind

/-- T4 (b), a < 0, through the negation: the negated row has coefficient −a > 0 and
U' = −L; the rule of T1 there gives `deltaGeNeg` and the result above. -/
theorem t4b_neg_through_negation (r L a b z : Rat) :
    delta (-L) (-a) (-b) = deltaGeNeg L a b ∧
    (-L - -a < -b ↔ b < L - a) ∧
    (-r + (-a - delta (-L) (-a) (-b)) * z ≤ -b - delta (-L) (-a) (-b) ↔
      b + deltaGeNeg L a b ≤ r + (a + deltaGeNeg L a b) * z) := by
  unfold delta deltaGeNeg
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-! ## T5. Two binaries in one row -/

/-- T5, the bookkeeping (true): after z the recorded U and b both drop by δ_z; then the
condition for w and δ_w are what they were, and both orders give the same final row
(coefficients a − δ_z, c − δ_w and right-hand side b − δ_z − δ_w). -/
theorem t5_orders_commute (U a c b : Rat) :
    ((U - delta U a b) - c < b - delta U a b ↔ U - c < b) ∧
    delta (U - delta U a b) c (b - delta U a b) = delta U c b ∧
    ((U - delta U c b) - a < b - delta U c b ↔ U - a < b) ∧
    delta (U - delta U c b) a (b - delta U c b) = delta U a b ∧
    (b - delta U a b) - delta (U - delta U a b) c (b - delta U a b) =
      (b - delta U c b) - delta (U - delta U c b) a (b - delta U c b) := by
  unfold delta
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- T5 refuted as worded: "after tightening z, U has dropped by δ_z" is false when U < b.
`x + z + w ≤ 100`, x in [0, 10], z, w binary: U = 12, δ_z = 89, the row becomes
`x − 88·z + w ≤ 11`, whose largest activity is 11 (at x = 10, z = 0, w = 1), not
U − δ_z = −77. (A negative coefficient's largest term is at z = 0.) -/
theorem t5_U_drops_refuted :
    delta 12 1 100 = 89 ∧ (1 : Rat) - delta 12 1 100 = -88 ∧
    (10 : Rat) + (1 - delta 12 1 100) * 0 + 1 * 1 = 11 ∧
    (12 : Rat) - delta 12 1 100 = -77 := by
  unfold delta
  refine ⟨?_, ?_, ?_, ?_⟩ <;> grind

/-- T5 refuted, the consequence: with the recorded U (−77) the second step uses δ_w = 89
and the final row `x − 88·z − 88·w ≤ −78` loses the point (0, 0, 0), which meets the row
as given (0 ≤ 100). -/
theorem t5_two_binaries_refuted :
    let dz := delta 12 1 100
    let dw := delta (12 - dz) 1 (100 - dz)
    dw = 89 ∧ (0 : Rat) + 1 * 0 + 1 * 0 ≤ 100 ∧
    ¬ ((0 : Rat) + (1 - dz) * 0 + (1 - dw) * 0 ≤ 100 - dz - dw) := by
  simp only [delta]
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T5, the nearest true statement (1): when `b ≤ U` the new coefficient `a − δ_z = U − b`
is ≥ 0, and the largest activity of the new row is U − δ_z: every point of the box is at
most U − δ_z, and the point (rest = R0, z = 1, w = 1) reaches it. -/
theorem t5_U_drops {r R0 a c b z w : Rat} (hr : r ≤ R0) (hc : 0 < c) (hbU : b ≤ R0 + a + c)
    (hz : z = 0 ∨ z = 1) (hw : w = 0 ∨ w = 1) :
    0 ≤ a - delta (R0 + a + c) a b ∧
    r + (a - delta (R0 + a + c) a b) * z + c * w ≤ (R0 + a + c) - delta (R0 + a + c) a b ∧
    R0 + (a - delta (R0 + a + c) a b) * 1 + c * 1 = (R0 + a + c) - delta (R0 + a + c) a b := by
  unfold delta
  rcases hz with rfl | rfl <;> rcases hw with rfl | rfl <;>
    refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T5, the nearest true statement (2): `rest + a·z + c·w ≤ b`, rest ≤ R0, U = R0 + a + c,
both rules firing and `b ≤ U` (the row is not redundant): the final row (either order,
`t5_orders_commute`) has exactly the integer points of the row. -/
theorem t5_same_integer_points {r R0 a c b z w : Rat} (hr : r ≤ R0)
    (hfz : (R0 + a + c) - a < b) (hfw : (R0 + a + c) - c < b) (hbU : b ≤ R0 + a + c)
    (hz : z = 0 ∨ z = 1) (hw : w = 0 ∨ w = 1) :
    r + a * z + c * w ≤ b ↔
      r + (a - delta (R0 + a + c) a b) * z + (c - delta (R0 + a + c) c b) * w ≤
        b - delta (R0 + a + c) a b - delta (R0 + a + c) c b := by
  unfold delta
  rcases hz with rfl | rfl <;> rcases hw with rfl | rfl <;> grind

/-! ## T6. What the new coefficient is -/

/-- T6: `a − δ = U − b`. -/
theorem t6_new_coefficient (U a b : Rat) : a - delta U a b = U - b := by
  unfold delta; grind

theorem t6_signs (U a b : Rat) :
    (0 < a - delta U a b ↔ b < U) ∧ (a - delta U a b = 0 ↔ U = b) ∧
    (a - delta U a b < 0 ↔ U < b) := by
  unfold delta
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T6: U ≤ b (with U = R + a, a ≥ 0) makes the row hold for every rest ≤ R and
0 ≤ z ≤ 1, and the tightened row too. -/
theorem t6_redundant {r R a b z : Rat} (hr : r ≤ R) (ha : 0 ≤ a) (hU : R + a ≤ b)
    (hz0 : 0 ≤ z) (hz1 : z ≤ 1) :
    r + a * z ≤ b ∧ r + (a - delta (R + a) a b) * z ≤ b - delta (R + a) a b := by
  have h1 := Rat.mul_nonneg ha (show 0 ≤ 1 - z by grind)
  have h2 := Rat.mul_nonneg (show 0 ≤ b - (R + a) by grind) hz0
  unfold delta
  constructor <;> grind

/-- T6 over a box. -/
theorem t6_redundant_box {n : Nat} (c lo hi x : Fin n → Rat) (a b z : Rat)
    (hx : InBox c lo hi x) (ha : 0 ≤ a) (hU : maxAct c lo hi + a ≤ b)
    (hz0 : 0 ≤ z) (hz1 : z ≤ 1) :
    dot c x + a * z ≤ b ∧
    dot c x + (a - delta (maxAct c lo hi + a) a b) * z ≤ b - delta (maxAct c lo hi + a) a b :=
  t6_redundant (residual_le_maxAct c lo hi x hx) ha hU hz0 hz1

/-! ## T7. Where the claims stop -/

/-- T7 (a): z continuous in [0, 1]: T1 fails; (10, 1/2) meets `x + 100·z ≤ 100` and not
`x + 10·z ≤ 10`. -/
theorem t7a_continuous :
    (0 : Rat) ≤ 10 ∧ (10 : Rat) ≤ 10 ∧ (0 : Rat) ≤ 1 / 2 ∧ (1 / 2 : Rat) ≤ 1 ∧
    (10 : Rat) + 100 * (1 / 2) ≤ 100 ∧
    ¬ ((10 : Rat) + (100 - delta 110 100 100) * (1 / 2) ≤ 100 - delta 110 100 100) := by
  unfold delta
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- T7 (b), the brief's "point lost" refuted in general: for z = 0 or any z ≥ 1 (an
integer column with bounds 0 and 2 included), with rest ≤ R and the rule firing, the row
implies the tightened row: no point is lost. -/
theorem t7b_no_point_lost {r R a b z : Rat} (hr : r ≤ R) (hfire : R < b)
    (hz : z = 0 ∨ 1 ≤ z) (h : r + a * z ≤ b) :
    r + (a - delta (R + a) a b) * z ≤ b - delta (R + a) a b := by
  unfold delta
  rcases hz with rfl | hz
  · grind
  · have hm := Rat.mul_nonneg (show 0 ≤ b - R by grind) (show 0 ≤ z - 1 by grind)
    grind

/-- T7 (b), the nearest true statement: a point is GAINED. `x + 10·z ≤ 25`, x in [0, 10],
z integer in [0, 2], the binary rule with R = 10: δ = 15, the row becomes `x − 5·z ≤ 10`;
the point (10, 2) meets it (0 ≤ 10) and not the row (30 ≤ 25). With U from z's real
bound 2 (U = 30, U − a = 20 < 25, δ = 5, row `x + 5·z ≤ 20`) the same point is gained
(20 ≤ 20). -/
theorem t7b_point_gained :
    (10 : Rat) + (10 - delta (10 + 10) 10 25) * 2 ≤ 25 - delta (10 + 10) 10 25 ∧
    (10 : Rat) + (10 - delta 30 10 25) * 2 ≤ 25 - delta 30 10 25 ∧
    ¬ ((10 : Rat) + 10 * 2 ≤ 25) := by
  unfold delta
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T7 (c): a row with two finite sides. `1 ≤ x + 100·z ≤ 100`, x in [−100, 10]: R = 10,
δ = 90; lowering a and b gives `1 ≤ x + 10·z ≤ 10`, which loses (−50, 1): 1 ≤ 50 ≤ 100
holds, 1 ≤ −40 does not. -/
theorem t7c_range_row :
    delta (10 + 100) 100 100 = 90 ∧
    ((1 : Rat) ≤ -50 + 100 * 1 ∧ (-50 : Rat) + 100 * 1 ≤ 100) ∧
    ¬ ((1 : Rat) ≤ -50 + (100 - delta (10 + 100) 100 100) * 1) := by
  unfold delta
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T7 (d): R below the true largest of `rest`: at z = 0 the tightened row reads
`rest ≤ R`, so every point with `R < rest ≤ b` is lost. -/
theorem t7d_R_too_small {r R a b : Rat} (hR : R < r) (hrb : r ≤ b) :
    r + a * 0 ≤ b ∧ ¬ (r + (a - delta (R + a) a b) * 0 ≤ b - delta (R + a) a b) := by
  unfold delta
  constructor <;> grind

/-- T7 (d), the example: `x + 100·z ≤ 100`, x in [0, 10], R taken as 5 (x's bound read as
5): the row becomes `x + 5·z ≤ 5` and loses (10, 0). -/
theorem t7d_example :
    delta (5 + 100) 100 100 = 95 ∧ (10 : Rat) + 100 * 0 ≤ 100 ∧
    ¬ ((10 : Rat) + (100 - delta (5 + 100) 100 100) * 0 ≤ 100 - delta (5 + 100) 100 100) := by
  unfold delta
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T7 (e): U infinite. `x + 100·z ≤ 100`, x ≥ 0 with no upper bound: whatever finite R
the rule fires with (R < 100), the point (100, 0) meets the row and not the result. -/
theorem t7e_no_finite_R :
    ∀ R : Rat, R < 100 →
      (0 : Rat) ≤ 100 ∧ (100 : Rat) + 100 * 0 ≤ 100 ∧
      ¬ ((100 : Rat) + (100 - delta (R + 100) 100 100) * 0 ≤ 100 - delta (R + 100) 100 100) := by
  intro R hR
  unfold delta
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- T7 (f): δ computed too large by ε: at z = 0 the result reads exactly `rest ≤ R − ε`;
the points lost are those of the box with z = 0 and `R − ε < rest ≤ R`. -/
theorem t7f_delta_too_large (r R a b ε : Rat) :
    (r + (a - (delta (R + a) a b + ε)) * 0 ≤ b - (delta (R + a) a b + ε) ↔ r ≤ R - ε) := by
  unfold delta; grind

/-- T7 (f), which way to err: any δ' with 0 ≤ δ' ≤ δ keeps T1 exactly (the same integer
points) and T2 (no weaker relaxation). -/
theorem t7f_smaller_delta_safe {r R a b δ' z : Rat} (hr : r ≤ R) (h0 : 0 ≤ δ')
    (hle : δ' ≤ delta (R + a) a b) (hz : z = 0 ∨ z = 1) :
    (r + a * z ≤ b ↔ r + (a - δ') * z ≤ b - δ') ∧
    (∀ y s : Rat, y ≤ 1 → s + (a - δ') * y ≤ b - δ' → s + a * y ≤ b) := by
  unfold delta at hle
  constructor
  · rcases hz with rfl | rfl <;> grind
  · intro y s hy h
    have := t2_core h0 hy h
    grind

end CoefficientTightening

#print axioms CoefficientTightening.maxAct_snoc_pos
#print axioms CoefficientTightening.maxAct_snoc_neg
#print axioms CoefficientTightening.dot_snoc
#print axioms CoefficientTightening.t1_core
#print axioms CoefficientTightening.t1_box
#print axioms CoefficientTightening.t2_core
#print axioms CoefficientTightening.t2_box
#print axioms CoefficientTightening.t2_strict_example
#print axioms CoefficientTightening.t3_example
#print axioms CoefficientTightening.t3_nil_example
#print axioms CoefficientTightening.t4a_t1
#print axioms CoefficientTightening.t4a_t2
#print axioms CoefficientTightening.t4a_through_complement
#print axioms CoefficientTightening.t4a_example
#print axioms CoefficientTightening.t4b_pos_t1
#print axioms CoefficientTightening.t4b_pos_t2
#print axioms CoefficientTightening.t4b_pos_through_negation
#print axioms CoefficientTightening.t4b_example
#print axioms CoefficientTightening.t4b_neg_t1
#print axioms CoefficientTightening.t4b_neg_t2
#print axioms CoefficientTightening.t4b_neg_through_negation
#print axioms CoefficientTightening.t5_orders_commute
#print axioms CoefficientTightening.t5_U_drops_refuted
#print axioms CoefficientTightening.t5_two_binaries_refuted
#print axioms CoefficientTightening.t5_U_drops
#print axioms CoefficientTightening.t5_same_integer_points
#print axioms CoefficientTightening.t6_new_coefficient
#print axioms CoefficientTightening.t6_signs
#print axioms CoefficientTightening.t6_redundant
#print axioms CoefficientTightening.t6_redundant_box
#print axioms CoefficientTightening.t7a_continuous
#print axioms CoefficientTightening.t7b_no_point_lost
#print axioms CoefficientTightening.t7b_point_gained
#print axioms CoefficientTightening.t7c_range_row
#print axioms CoefficientTightening.t7d_R_too_small
#print axioms CoefficientTightening.t7d_example
#print axioms CoefficientTightening.t7e_no_finite_R
#print axioms CoefficientTightening.t7f_delta_too_large
#print axioms CoefficientTightening.t7f_smaller_delta_safe
