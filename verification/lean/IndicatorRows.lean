/-
  IndicatorRows.lean — exact-arithmetic mathematics behind group IO-02, "indicator
  constraints as big-M rows" (SPECIFICATION-v0.2.md §9.3, rows IO-02.1 to IO-02.7).
  Core Lean 4 only (no Mathlib, no imports), over `Rat`.

  Setting. An MPS line `IF row z value` says: when the binary column z has that value, the
  row must hold. The reader rewrites the row with a big M taken from the row's activity
  bounds over the box of the other columns (the row "without the binary"):
  * `≤ b`, M = max(maxActivity − b, 0); value 1: aᵀx + M·z ≤ b + M; value 0: aᵀx − M·z ≤ b.
  * `≥ b`, M = max(b − minActivity, 0); value 1: aᵀx − M·z ≥ b − M; value 0: aᵀx + M·z ≥ b.
  * `= b`, the `≤` half and the `≥` half, each with its own M.

  Definitions (names kept from RayCheck.lean and ImpliedFreeColumns.lean).
  * `sumN n f`, `dot c x`               finite sum, inner product.
  * `minAct a lo hi`, `maxAct a lo hi`  least / greatest activity over the box.
  * `InBox a lo hi x`                   lo_k ≤ x_k ≤ hi_k for every column of the row
                                        (a_k ≠ 0); a column with a_k = 0 needs no bound.
  * `bigMLe U b = max (U − b) 0`, `bigMGe L b = max (b − L) 0`.
  * `maxVertex a lo hi`                 the box vertex where the activity is maxAct.
  * z is a rational with `z = 0 ∨ z = 1` (binary) unless stated otherwise.

  Map "statement → theorem".
  * I1  `minAct_le_residual`, `residual_le_maxAct`
  * I2  `le_row_value_one`            I3  `le_row_value_zero`
  * I4  `ge_row_value_one`, `ge_row_value_zero`, the mirror `maxAct_neg`,
        `ge_rows_are_negated_le_rows`
  * I5  `eq_row_value_one`, `eq_row_value_zero`
  * I6  `le_row_value_one_larger_M`, `le_row_value_zero_larger_M`,
        `smaller_M_cuts_off_value_one`, `smaller_M_cuts_off_value_zero`,
        `smaller_M_example`
  * I7  `example_le_row_M16`, `example_ge_row_M4`, `example_slack_row_M0`
  * I8  `own_row_value_one` (true), `own_row_value_zero_refuted` (false as worded),
        `own_row_value_zero_corrected` (true with M ≥ U + a_z − b),
        `own_row_value_zero_nonpos_coefficient` (the worded M is enough when a_z ≤ 0);
        the `≥` mirror: `own_ge_row_value_one`, `own_ge_row_value_zero_refuted`,
        `own_ge_row_value_zero_corrected`
  * I9  `outside_box_fails`, `half_z_violates_row`, `unbounded_column_no_finite_M`,
        `z_two_value_one_cuts_box`, `z_two_value_one_is_tighter`,
        `z_two_value_zero_is_looser`
-/

namespace IndicatorRows

/-! ## Sums (copied from RayCheck.lean / ImpliedFreeColumns.lean) -/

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

theorem sumN_neg : ∀ (n : Nat) (f : Fin n → Rat), sumN n (fun j => -f j) = -sumN n f := by
  intro n
  induction n with
  | zero => intro f; show (0 : Rat) = -0; grind
  | succ n ih =>
    intro f
    simp only [sumN]
    rw [ih (fun i => f i.castSucc)]
    grind

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem qle_max_left (a b : Rat) : a ≤ max a b := by grind

theorem qle_max_right (a b : Rat) : b ≤ max a b := by grind

/-! ## Definitions -/

def minAct {n : Nat} (aRow lo hi : Fin n → Rat) : Rat :=
  sumN n (fun k => if 0 < aRow k then aRow k * lo k else aRow k * hi k)

def maxAct {n : Nat} (aRow lo hi : Fin n → Rat) : Rat :=
  sumN n (fun k => if 0 < aRow k then aRow k * hi k else aRow k * lo k)

/-- `InBox a lo hi x`: every column of the row (coefficient ≠ 0) lies in its bounds. -/
def InBox {n : Nat} (a lo hi x : Fin n → Rat) : Prop :=
  ∀ k, a k ≠ 0 → lo k ≤ x k ∧ x k ≤ hi k

def bigMLe (U b : Rat) : Rat := max (U - b) 0

def bigMGe (L b : Rat) : Rat := max (b - L) 0

/-- The vertex of the box where the activity reaches `maxAct`. -/
def maxVertex {n : Nat} (a lo hi : Fin n → Rat) : Fin n → Rat :=
  fun k => if 0 < a k then hi k else lo k

theorem le_bigMLe (U b : Rat) : U - b ≤ bigMLe U b ∧ 0 ≤ bigMLe U b := by
  unfold bigMLe; constructor
  · exact qle_max_left _ _
  · exact qle_max_right _ _

theorem le_bigMGe (L b : Rat) : b - L ≤ bigMGe L b ∧ 0 ≤ bigMGe L b := by
  unfold bigMGe; constructor
  · exact qle_max_left _ _
  · exact qle_max_right _ _

/-! ## I1. The activity bounds -/

theorem minAct_le_residual {n : Nat} (a lo hi x : Fin n → Rat) (hx : InBox a lo hi x) :
    minAct a lo hi ≤ dot a x := by
  unfold minAct dot
  apply sumN_le
  intro k
  by_cases h0 : a k = 0
  · rw [h0]; grind
  · have hb := hx k h0
    by_cases hk : 0 < a k
    · simp only [hk, ite_true]; exact mul_le_mul_of_nonneg (Rat.le_of_lt hk) hb.1
    · simp only [hk, ite_false]; exact mul_le_mul_of_nonpos (by grind) hb.2

theorem residual_le_maxAct {n : Nat} (a lo hi x : Fin n → Rat) (hx : InBox a lo hi x) :
    dot a x ≤ maxAct a lo hi := by
  unfold maxAct dot
  apply sumN_le
  intro k
  by_cases h0 : a k = 0
  · rw [h0]; grind
  · have hb := hx k h0
    by_cases hk : 0 < a k
    · simp only [hk, ite_true]; exact mul_le_mul_of_nonneg (Rat.le_of_lt hk) hb.2
    · simp only [hk, ite_false]; exact mul_le_mul_of_nonpos (by grind) hb.1

/-! ## The scalar core: s is the activity, U ≥ s (or L ≤ s), any M past the needed bound -/

theorem core_le_one {s U b M z : Rat} (hs : s ≤ U) (hM : U - b ≤ M) (hz : z = 0 ∨ z = 1) :
    s + M * z ≤ b + M ↔ (z = 0 ∨ s ≤ b) := by
  rcases hz with rfl | rfl <;> grind

theorem core_le_zero {s U b M z : Rat} (hs : s ≤ U) (hM : U - b ≤ M) (hz : z = 0 ∨ z = 1) :
    s - M * z ≤ b ↔ (z = 1 ∨ s ≤ b) := by
  rcases hz with rfl | rfl <;> grind

theorem core_ge_one {s L b M z : Rat} (hs : L ≤ s) (hM : b - L ≤ M) (hz : z = 0 ∨ z = 1) :
    b - M ≤ s - M * z ↔ (z = 0 ∨ b ≤ s) := by
  rcases hz with rfl | rfl <;> grind

theorem core_ge_zero {s L b M z : Rat} (hs : L ≤ s) (hM : b - L ≤ M) (hz : z = 0 ∨ z = 1) :
    b ≤ s + M * z ↔ (z = 1 ∨ b ≤ s) := by
  rcases hz with rfl | rfl <;> grind

/-! ## I2, I3. A `≤` row -/

/-- I2. Value 1: `aᵀx + M·z ≤ b + M` holds exactly when z = 0 or `aᵀx ≤ b`. -/
theorem le_row_value_one {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    dot a x + bigMLe (maxAct a lo hi) b * z ≤ b + bigMLe (maxAct a lo hi) b ↔
      (z = 0 ∨ dot a x ≤ b) :=
  core_le_one (residual_le_maxAct a lo hi x hx) (le_bigMLe _ _).1 hz

/-- I3. Value 0: `aᵀx − M·z ≤ b` holds exactly when z = 1 or `aᵀx ≤ b`. -/
theorem le_row_value_zero {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    dot a x - bigMLe (maxAct a lo hi) b * z ≤ b ↔ (z = 1 ∨ dot a x ≤ b) :=
  core_le_zero (residual_le_maxAct a lo hi x hx) (le_bigMLe _ _).1 hz

/-! ## I4. A `≥` row, and the mirror -/

/-- I4, value 1: `aᵀx − M·z ≥ b − M` holds exactly when z = 0 or `aᵀx ≥ b`. -/
theorem ge_row_value_one {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    b - bigMGe (minAct a lo hi) b ≤ dot a x - bigMGe (minAct a lo hi) b * z ↔
      (z = 0 ∨ b ≤ dot a x) :=
  core_ge_one (minAct_le_residual a lo hi x hx) (le_bigMGe _ _).1 hz

/-- I4, value 0: `aᵀx + M·z ≥ b` holds exactly when z = 1 or `aᵀx ≥ b`. -/
theorem ge_row_value_zero {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    b ≤ dot a x + bigMGe (minAct a lo hi) b * z ↔ (z = 1 ∨ b ≤ dot a x) :=
  core_ge_zero (minAct_le_residual a lo hi x hx) (le_bigMGe _ _).1 hz

/-- The mirror: the greatest activity of `−a` is minus the least activity of `a`. -/
theorem maxAct_neg {n : Nat} (a lo hi : Fin n → Rat) :
    maxAct (fun k => -a k) lo hi = -minAct a lo hi := by
  unfold maxAct minAct
  rw [← sumN_neg]
  congr 1
  funext k
  by_cases hp : 0 < a k
  · have hn : ¬ (0 < -a k) := by grind
    simp only [hp, hn, ite_true, ite_false]; grind
  · by_cases hz : a k = 0
    · rw [hz]; grind
    · have hn : 0 < -a k := by grind
      simp only [hp, hn, ite_true, ite_false]; grind

theorem dot_neg {n : Nat} (a x : Fin n → Rat) : dot (fun k => -a k) x = -dot a x := by
  unfold dot; rw [← sumN_neg]; congr 1; funext k; grind

/-- I4, the mirror the rows mean: the `≥ b` row of `a` is the `≤ −b` row of `−a`; its M is
the same number, and the rewritten `≤` rows of `−a` are exactly the `≥` forms above. -/
theorem ge_rows_are_negated_le_rows {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat) :
    bigMLe (maxAct (fun k => -a k) lo hi) (-b) = bigMGe (minAct a lo hi) b ∧
    (dot (fun k => -a k) x + bigMGe (minAct a lo hi) b * z ≤ -b + bigMGe (minAct a lo hi) b ↔
      b - bigMGe (minAct a lo hi) b ≤ dot a x - bigMGe (minAct a lo hi) b * z) ∧
    (dot (fun k => -a k) x - bigMGe (minAct a lo hi) b * z ≤ -b ↔
      b ≤ dot a x + bigMGe (minAct a lo hi) b * z) := by
  rw [maxAct_neg, dot_neg]
  refine ⟨?_, ?_, ?_⟩
  · unfold bigMLe bigMGe; congr 1; grind
  · grind
  · grind

/-! ## I5. An equality as its two halves -/

/-- I5, value 1: both rewritten halves hold ↔ z ≠ 1 or `aᵀx = b`. -/
theorem eq_row_value_one {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    (dot a x + bigMLe (maxAct a lo hi) b * z ≤ b + bigMLe (maxAct a lo hi) b ∧
     b - bigMGe (minAct a lo hi) b ≤ dot a x - bigMGe (minAct a lo hi) b * z) ↔
      (z ≠ 1 ∨ dot a x = b) := by
  rw [le_row_value_one a lo hi x b z hx hz, ge_row_value_one a lo hi x b z hx hz]
  rcases hz with rfl | rfl <;> grind

/-- I5, value 0: both rewritten halves hold ↔ z ≠ 0 or `aᵀx = b`. -/
theorem eq_row_value_zero {n : Nat} (a lo hi x : Fin n → Rat) (b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    (dot a x - bigMLe (maxAct a lo hi) b * z ≤ b ∧
     b ≤ dot a x + bigMGe (minAct a lo hi) b * z) ↔
      (z ≠ 0 ∨ dot a x = b) := by
  rw [le_row_value_zero a lo hi x b z hx hz, ge_row_value_zero a lo hi x b z hx hz]
  rcases hz with rfl | rfl <;> grind

/-! ## I6. A larger M is as good; a smaller one is not -/

/-- I6 (a), value 1: any `M' ≥ max(maxActivity − b, 0)` works as well. -/
theorem le_row_value_one_larger_M {n : Nat} (a lo hi x : Fin n → Rat) (b z M' : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) (hM : bigMLe (maxAct a lo hi) b ≤ M') :
    dot a x + M' * z ≤ b + M' ↔ (z = 0 ∨ dot a x ≤ b) :=
  core_le_one (residual_le_maxAct a lo hi x hx)
    (Rat.le_trans (le_bigMLe _ _).1 hM) hz

/-- I6 (a), value 0: any `M' ≥ max(maxActivity − b, 0)` works as well. -/
theorem le_row_value_zero_larger_M {n : Nat} (a lo hi x : Fin n → Rat) (b z M' : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) (hM : bigMLe (maxAct a lo hi) b ≤ M') :
    dot a x - M' * z ≤ b ↔ (z = 1 ∨ dot a x ≤ b) :=
  core_le_zero (residual_le_maxAct a lo hi x hx)
    (Rat.le_trans (le_bigMLe _ _).1 hM) hz

theorem maxVertex_inBox {n : Nat} (a lo hi : Fin n → Rat) (hlh : ∀ k, lo k ≤ hi k) :
    InBox a lo hi (maxVertex a lo hi) := by
  intro k _
  unfold maxVertex
  by_cases hk : 0 < a k
  · simp only [hk, ite_true]; exact ⟨hlh k, Rat.le_refl⟩
  · simp only [hk, ite_false]; exact ⟨Rat.le_refl, hlh k⟩

theorem dot_maxVertex {n : Nat} (a lo hi : Fin n → Rat) :
    dot a (maxVertex a lo hi) = maxAct a lo hi := by
  unfold dot maxAct maxVertex
  congr 1
  funext k
  by_cases hk : 0 < a k
  · simp only [hk, ite_true]
  · simp only [hk, ite_false]

/-- I6 (b), value 1: with `M' < maxActivity − b`, the box vertex where the activity is
greatest, with z = 0 (the indicator off, so it imposes nothing), is cut off. -/
theorem smaller_M_cuts_off_value_one {n : Nat} (a lo hi : Fin n → Rat) (b M' : Rat)
    (hlh : ∀ k, lo k ≤ hi k) (hM : M' < maxAct a lo hi - b) :
    InBox a lo hi (maxVertex a lo hi) ∧ ((0 : Rat) = 1 → dot a (maxVertex a lo hi) ≤ b) ∧
    ¬ (dot a (maxVertex a lo hi) + M' * 0 ≤ b + M') := by
  refine ⟨maxVertex_inBox a lo hi hlh, by grind, ?_⟩
  rw [dot_maxVertex]; grind

/-- I6 (b), value 0: the same vertex with z = 1 (indicator off) is cut off. -/
theorem smaller_M_cuts_off_value_zero {n : Nat} (a lo hi : Fin n → Rat) (b M' : Rat)
    (hlh : ∀ k, lo k ≤ hi k) (hM : M' < maxAct a lo hi - b) :
    InBox a lo hi (maxVertex a lo hi) ∧ ((1 : Rat) = 0 → dot a (maxVertex a lo hi) ≤ b) ∧
    ¬ (dot a (maxVertex a lo hi) - M' * 1 ≤ b) := by
  refine ⟨maxVertex_inBox a lo hi hlh, by grind, ?_⟩
  rw [dot_maxVertex]; grind

/-! ## I7. The rows' examples -/

def v1 (a : Rat) : Fin 1 → Rat := fun _ => a

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j.val = 0 then a else b

theorem dot_v2 (a b c d : Rat) : dot (v2 a b) (v2 c d) = a * c + b * d := by
  unfold dot; rw [sumN_two]; rfl

theorem dot_v1 (a c : Rat) : dot (v1 a) (v1 c) = a * c := by
  unfold dot; rw [sumN_one]; rfl

/-- `x + y`, x, y in [0, 10]. -/
def ones : Fin 2 → Rat := v2 1 1
def lo0 : Fin 2 → Rat := v2 0 0
def hi10 : Fin 2 → Rat := v2 10 10

theorem maxAct_example : maxAct ones lo0 hi10 = 20 := by
  unfold maxAct; rw [sumN_two]; simp [ones, lo0, hi10, v2]; grind

theorem minAct_example : minAct ones lo0 hi10 = 0 := by
  unfold minAct; rw [sumN_two]; simp [ones, lo0, hi10, v2]; grind

theorem box_example (x : Fin 2 → Rat) :
    InBox ones lo0 hi10 x ↔ (0 ≤ x 0 ∧ x 0 ≤ 10 ∧ 0 ≤ x 1 ∧ x 1 ≤ 10) := by
  constructor
  · intro h
    have h0 := h 0 (by simp [ones, v2])
    have h1 := h 1 (by simp [ones, v2])
    simp [lo0, hi10, v2] at h0 h1
    grind
  · intro h k _
    rcases fin2 k with rfl | rfl <;> simp [lo0, hi10, v2] <;> grind

theorem dot_ones (x : Fin 2 → Rat) : dot ones x = x 0 + x 1 := by
  unfold dot; rw [sumN_two]; simp [ones, v2]

/-- I7. `x + y ≤ 4` with x, y in [0, 10] gives M = 16. -/
theorem example_le_row_M16 : bigMLe (maxAct ones lo0 hi10) 4 = 16 := by
  rw [maxAct_example]; unfold bigMLe; grind

/-- I7. `x + y ≥ 4` gives M = 4. -/
theorem example_ge_row_M4 : bigMGe (minAct ones lo0 hi10) 4 = 4 := by
  rw [minAct_example]; unfold bigMGe; grind

/-- I7. `x + y ≤ 30` (the box already satisfies it): M = 0, the rewritten rows (value 1
and value 0) are the row itself, and they hold on the whole box for every z. -/
theorem example_slack_row_M0 :
    bigMLe (maxAct ones lo0 hi10) 30 = 0 ∧
    ∀ x z, InBox ones lo0 hi10 x →
      (dot ones x + bigMLe (maxAct ones lo0 hi10) 30 * z ≤
          30 + bigMLe (maxAct ones lo0 hi10) 30) ∧
      dot ones x - bigMLe (maxAct ones lo0 hi10) 30 * z ≤ 30 := by
  have hM : bigMLe (maxAct ones lo0 hi10) 30 = 0 := by
    rw [maxAct_example]; unfold bigMLe; grind
  refine ⟨hM, fun x z hx => ?_⟩
  rw [hM]
  have := residual_le_maxAct ones lo0 hi10 x hx
  rw [maxAct_example] at this
  constructor <;> grind

/-- I6 (b), concrete: `x + y ≤ 4` on [0, 10]², M rounded down to 15 (exact 16): the point
(10, 10) with z = 0 (value 1, indicator off) is cut off: 20 + 15·0 > 4 + 15. -/
theorem smaller_M_example :
    InBox ones lo0 hi10 (v2 10 10) ∧ ¬ (dot ones (v2 10 10) + 15 * 0 ≤ 4 + 15) := by
  refine ⟨(box_example _).2 (by simp [v2]; grind), ?_⟩
  rw [dot_ones]; simp [v2]; grind

/-! ## I8. The binary in its own row -/

/-- I8, value 1 (true): `aᵀx + (a_z + M)·z ≤ b + M`, with M over the row without the
binary, holds exactly when `z = 1 → aᵀx + a_z·z ≤ b`. -/
theorem own_row_value_one {n : Nat} (a lo hi x : Fin n → Rat) (az b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    dot a x + (az + bigMLe (maxAct a lo hi) b) * z ≤ b + bigMLe (maxAct a lo hi) b ↔
      (z = 1 → dot a x + az * z ≤ b) := by
  have hs := residual_le_maxAct a lo hi x hx
  have hM := (le_bigMLe (maxAct a lo hi) b).1
  rcases hz with rfl | rfl <;> grind

/-- I8, value 0 (FALSE as worded): row `x + z ≤ 4`, x in [0, 10], a_z = 1. M over the row
without the binary is max(10 − 4, 0) = 6. At x = 10, z = 1 the indicator is off (z ≠ 0) so
it imposes nothing, yet the rewritten row `x + (1 − 6)·z ≤ 4` reads 5 ≤ 4: cut off. -/
theorem own_row_value_zero_refuted :
    bigMLe (maxAct (v1 1) (v1 0) (v1 10)) 4 = 6 ∧
    InBox (v1 1) (v1 0) (v1 10) (v1 10) ∧
    ((1 : Rat) = 0 → dot (v1 1) (v1 10) + 1 * 1 ≤ 4) ∧
    ¬ (dot (v1 1) (v1 10) + (1 - bigMLe (maxAct (v1 1) (v1 0) (v1 10)) 4) * 1 ≤ 4) := by
  have hU : maxAct (v1 1) (v1 0) (v1 10) = 10 := by
    unfold maxAct; rw [sumN_one]; simp [v1]; grind
  have hM : bigMLe (maxAct (v1 1) (v1 0) (v1 10)) 4 = 6 := by
    rw [hU]; unfold bigMLe; grind
  refine ⟨hM, ?_, by grind, ?_⟩
  · intro k _; simp [v1]; grind
  · rw [hM, dot_v1]; grind

/-- I8, value 0, the nearest true statement: with `M' ≥ maxActivity + a_z − b` (the whole
row's greatest activity at z = 1, minus b), `aᵀx + (a_z − M')·z ≤ b` holds exactly when
`z = 0 → aᵀx + a_z·z ≤ b`. The M of the code is `max(maxActivity + a_z − b, 0)`. -/
theorem own_row_value_zero_corrected {n : Nat} (a lo hi x : Fin n → Rat) (az b z M' : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) (hM : maxAct a lo hi + az - b ≤ M') :
    dot a x + (az - M') * z ≤ b ↔ (z = 0 → dot a x + az * z ≤ b) := by
  have hs := residual_le_maxAct a lo hi x hx
  rcases hz with rfl | rfl <;> grind

/-- I8, value 0: when `a_z ≤ 0` the worded M (over the row without the binary) is enough. -/
theorem own_row_value_zero_nonpos_coefficient {n : Nat} (a lo hi x : Fin n → Rat)
    (az b z : Rat) (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) (haz : az ≤ 0) :
    dot a x + (az - bigMLe (maxAct a lo hi) b) * z ≤ b ↔ (z = 0 → dot a x + az * z ≤ b) :=
  own_row_value_zero_corrected a lo hi x az b z _ hx hz
    (by have := (le_bigMLe (maxAct a lo hi) b).1; grind)

/-- I8, the `≥` mirror, value 1 (true): `aᵀx + (a_z − M)·z ≥ b − M` with M = max(b − minActivity, 0)
over the row without the binary holds exactly when `z = 1 → aᵀx + a_z·z ≥ b`. -/
theorem own_ge_row_value_one {n : Nat} (a lo hi x : Fin n → Rat) (az b z : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) :
    b - bigMGe (minAct a lo hi) b ≤ dot a x + (az - bigMGe (minAct a lo hi) b) * z ↔
      (z = 1 → b ≤ dot a x + az * z) := by
  have hs := minAct_le_residual a lo hi x hx
  have hM := (le_bigMGe (minAct a lo hi) b).1
  rcases hz with rfl | rfl <;> grind

/-- I8, the `≥` mirror, value 0 (FALSE as worded): row `x − z ≥ 4`, x in [0, 10], a_z = −1;
M = max(4 − 0, 0) = 4; at x = 0, z = 1 (indicator off) the row `x + (−1 + 4)·z ≥ 4` reads
3 ≥ 4: cut off. -/
theorem own_ge_row_value_zero_refuted :
    bigMGe (minAct (v1 1) (v1 0) (v1 10)) 4 = 4 ∧
    InBox (v1 1) (v1 0) (v1 10) (v1 0) ∧
    ¬ (4 ≤ dot (v1 1) (v1 0) + (-1 + bigMGe (minAct (v1 1) (v1 0) (v1 10)) 4) * 1) := by
  have hL : minAct (v1 1) (v1 0) (v1 10) = 0 := by
    unfold minAct; rw [sumN_one]; simp [v1]; grind
  have hM : bigMGe (minAct (v1 1) (v1 0) (v1 10)) 4 = 4 := by
    rw [hL]; unfold bigMGe; grind
  refine ⟨hM, ?_, ?_⟩
  · intro k _; simp [v1]; grind
  · rw [hM, dot_v1]; grind

/-- I8, the `≥` mirror, value 0, corrected: with `M' ≥ b − minActivity − a_z`,
`aᵀx + (a_z + M')·z ≥ b` holds exactly when `z = 0 → aᵀx + a_z·z ≥ b`. -/
theorem own_ge_row_value_zero_corrected {n : Nat} (a lo hi x : Fin n → Rat) (az b z M' : Rat)
    (hx : InBox a lo hi x) (hz : z = 0 ∨ z = 1) (hM : b - minAct a lo hi - az ≤ M') :
    b ≤ dot a x + (az + M') * z ↔ (z = 0 → b ≤ dot a x + az * z) := by
  have hs := minAct_le_residual a lo hi x hx
  rcases hz with rfl | rfl <;> grind

/-! ## I9. Where the claims stop -/

/-- I9 (a): outside the box. `x + y ≤ 4`, M = 16, the point (11, 10) is outside [0, 10]²;
with z = 0 (indicator off) the rewritten row `21 + 0 ≤ 20` fails. -/
theorem outside_box_fails :
    ¬ InBox ones lo0 hi10 (v2 11 10) ∧
    ¬ (dot ones (v2 11 10) + bigMLe (maxAct ones lo0 hi10) 4 * 0 ≤
        4 + bigMLe (maxAct ones lo0 hi10) 4) := by
  constructor
  · intro h
    have := ((box_example _).1 h).2.1
    simp [v2] at this; grind
  · rw [example_le_row_M16, dot_ones]; simp [v2]; grind

/-- I9 (b): the relaxation. With z = 1/2 the point (10, 2) of the box meets the rewritten
row (12 + 16/2 ≤ 20) and violates `x + y ≤ 4`. -/
theorem half_z_violates_row :
    InBox ones lo0 hi10 (v2 10 2) ∧
    dot ones (v2 10 2) + bigMLe (maxAct ones lo0 hi10) 4 * (1 / 2) ≤
      4 + bigMLe (maxAct ones lo0 hi10) 4 ∧
    ¬ (dot ones (v2 10 2) ≤ 4) := by
  refine ⟨(box_example _).2 (by simp [v2]; grind), ?_, ?_⟩
  · rw [example_le_row_M16, dot_ones]; simp [v2]; grind
  · rw [dot_ones]; simp [v2]; grind

/-- I9 (c): an infinite activity bound. Row `x ≤ 4`, x ≥ 0 with no upper bound, value 1:
for every M the point x = max(M, 0) + 5 ≥ 0 with z = 0 (indicator off) is cut off. -/
theorem unbounded_column_no_finite_M :
    ∀ M : Rat, ∃ x : Rat, 0 ≤ x ∧ ¬ (x + M * 0 ≤ 4 + M) := by
  intro M
  refine ⟨max M 0 + 5, ?_, ?_⟩
  · have := qle_max_right M 0; grind
  · have := qle_max_left M 0; grind

/-- I9 (d), concrete: z = 2 with value 1 on `x + y ≤ 4`, M = 16: the rewritten row reads
`x + y ≤ −12` and no point of the box meets it. -/
theorem z_two_value_one_cuts_box :
    ∀ x, InBox ones lo0 hi10 x →
      ¬ (dot ones x + bigMLe (maxAct ones lo0 hi10) 4 * 2 ≤
          4 + bigMLe (maxAct ones lo0 hi10) 4) := by
  intro x hx
  have := minAct_le_residual ones lo0 hi10 x hx
  rw [minAct_example] at this
  rw [example_le_row_M16]; grind

/-- I9 (d), general: at z = 2 the value-1 row is `aᵀx ≤ b − M`, tighter than the row. -/
theorem z_two_value_one_is_tighter (s b M : Rat) (hM : 0 ≤ M) :
    (s + M * 2 ≤ b + M ↔ s ≤ b - M) ∧ (s + M * 2 ≤ b + M → s ≤ b) := by
  constructor <;> grind

/-- I9 (d), general: at z = 2 the value-0 row `aᵀx − 2M ≤ b` holds on the whole box. -/
theorem z_two_value_zero_is_looser (s U b M : Rat) (hs : s ≤ U) (hM : U - b ≤ M)
    (hM0 : 0 ≤ M) : s - M * 2 ≤ b := by
  grind

end IndicatorRows

#print axioms IndicatorRows.minAct_le_residual
#print axioms IndicatorRows.residual_le_maxAct
#print axioms IndicatorRows.le_row_value_one
#print axioms IndicatorRows.le_row_value_zero
#print axioms IndicatorRows.ge_row_value_one
#print axioms IndicatorRows.ge_row_value_zero
#print axioms IndicatorRows.maxAct_neg
#print axioms IndicatorRows.ge_rows_are_negated_le_rows
#print axioms IndicatorRows.eq_row_value_one
#print axioms IndicatorRows.eq_row_value_zero
#print axioms IndicatorRows.le_row_value_one_larger_M
#print axioms IndicatorRows.le_row_value_zero_larger_M
#print axioms IndicatorRows.smaller_M_cuts_off_value_one
#print axioms IndicatorRows.smaller_M_cuts_off_value_zero
#print axioms IndicatorRows.smaller_M_example
#print axioms IndicatorRows.example_le_row_M16
#print axioms IndicatorRows.example_ge_row_M4
#print axioms IndicatorRows.example_slack_row_M0
#print axioms IndicatorRows.own_row_value_one
#print axioms IndicatorRows.own_row_value_zero_refuted
#print axioms IndicatorRows.own_row_value_zero_corrected
#print axioms IndicatorRows.own_row_value_zero_nonpos_coefficient
#print axioms IndicatorRows.own_ge_row_value_one
#print axioms IndicatorRows.own_ge_row_value_zero_refuted
#print axioms IndicatorRows.own_ge_row_value_zero_corrected
#print axioms IndicatorRows.outside_box_fails
#print axioms IndicatorRows.half_z_violates_row
#print axioms IndicatorRows.unbounded_column_no_finite_M
#print axioms IndicatorRows.z_two_value_one_cuts_box
#print axioms IndicatorRows.z_two_value_one_is_tighter
#print axioms IndicatorRows.z_two_value_zero_is_looser
