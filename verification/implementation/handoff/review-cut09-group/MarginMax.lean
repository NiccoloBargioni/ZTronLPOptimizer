/-
  KnapsackTolerance.lean — cover cuts against the points the solver ADMITS, not only the
  points that satisfy the row exactly (the cuts lane, §6.6, the CUT-09 steps).

  The defect.  `Σ_C x̂ ≤ |C| − 1` is valid at the 0/1 points that satisfy the knapsack row
  exactly (KnapsackCover.lean, V1).  The solver admits a point when each row is met within a
  tolerance: `0.8x + 1.1y ≤ 1.9`, on the stored doubles, has `d(0.8) + d(1.1) = d(1.9) + 2⁻⁵²`,
  so `{x, y}` is a cover on the stored numbers and `x + y ≤ 1` comes out, while `(1, 1)` is
  admitted (T6).  The repair: certify a cover only against a capacity that no admitted point
  can pass.

  The model.  A row is a list of `Term`s: coefficient `a`, value `x`, and a kind — `binPos`
  (a binary with `a ≥ 0`), `binNeg` (a binary with `a ≤ 0`, complemented), `subPos β` (a column
  substituted by its tolerant lower bound `β`, `a ≥ 0`), `subNeg β` (by its tolerant upper bound,
  `a ≤ 0`).  `act = Σ a·x`, `mag = Σ |a·x|` (exact); `act′`, `mag′` the computed ones.

  The facts about doubles and about the two rules, as hypotheses:
  * (D1) the computed activity is within `γ·mag + η` of the exact one:
    `|act′ − act| ≤ γ·mag + η`, `η ≥ 0` (`η = 0` in T1a/T1b; with products that underflow, a
    computed product is `a·x·(1 + δ) + ε` with `|ε| ≤ 2⁻¹⁰⁷⁵`, and the code takes
    `η = n·2⁻¹⁰⁷⁴` for a row of `n` entries: T1e);
  * (D2) the computed magnitude is at most `(1 + γ)·(mag + η)` (and `0 ≤ mag′` for the
    oracle);
  * (S) the search admits a row when `act′ ≤ b + f·unit + r·mag′`, a column when
    `l − (f + r·|l|) ≤ x ≤ u + (f + r·|u|)`;
  * (O) the oracle admits a row when `act′ − b ≤ f₀·max(1, mag′, |b|)`, a column within
    `[l − f₀, u + f₀]`;
  * (B) an integer column is exactly integral: a binary is exactly 0 or 1.
  The tolerant bound `β` of a substituted column is the bound minus (plus) the column
  tolerance of the rule; for one `β` to serve both rules it must be below the lower bound
  (above the upper bound) by at least the larger of the two rules' column tolerances,
  `max(f + r·|l|, f₀)`.  Nothing else about doubles is assumed.

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  `lsum` and its helpers
  are copied from KnapsackRow.lean / KnapsackCover.lean; V1/V2 of KnapsackCover.lean are
  restated for any weight function (`V2g`).  Check with:  lean KnapsackTolerance.lean
-/

namespace KnapsackTolerance

/-! # Copied -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind
theorem le_qabs (x : Rat) : x ≤ qabs x := by unfold qabs; split <;> grind
theorem neg_le_qabs (x : Rat) : -x ≤ qabs x := by unfold qabs; split <;> grind
theorem qabs_of_nonneg {x : Rat} (h : 0 ≤ x) : qabs x = x := by unfold qabs; split <;> grind
theorem qabs_of_nonpos {x : Rat} (h : x ≤ 0) : qabs x = -x := by unfold qabs; split <;> grind
theorem qabs_le_elim {x V : Rat} (h : qabs x ≤ V) : -V ≤ x ∧ x ≤ V := by
  unfold qabs at h; split at h <;> grind
theorem qabs_neg (x : Rat) : qabs (-x) = qabs x := by
  unfold qabs; split <;> split <;> grind
theorem qabs_add_le (x y : Rat) : qabs (x + y) ≤ qabs x + qabs y := by
  unfold qabs; split <;> split <;> split <;> grind
theorem qabs_mul (x y : Rat) : qabs (x * y) = qabs x * qabs y := by
  by_cases hx : 0 ≤ x <;> by_cases hy : 0 ≤ y
  · rw [qabs_of_nonneg (Rat.mul_nonneg hx hy), qabs_of_nonneg hx, qabs_of_nonneg hy]
  · have h := Rat.mul_nonneg hx (show 0 ≤ -y by grind)
    rw [qabs_of_nonpos (show x * y ≤ 0 by grind), qabs_of_nonneg hx,
      qabs_of_nonpos (show y ≤ 0 by grind)]
    grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) hy
    rw [qabs_of_nonpos (show x * y ≤ 0 by grind), qabs_of_nonneg hy,
      qabs_of_nonpos (show x ≤ 0 by grind)]
    grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) (show 0 ≤ -y by grind)
    rw [qabs_of_nonneg (show 0 ≤ x * y by grind), qabs_of_nonpos (show x ≤ 0 by grind),
      qabs_of_nonpos (show y ≤ 0 by grind)]
    grind

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

theorem lsum_le {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x ≤ g x) → lsum xs f ≤ lsum xs g
  | [], _ => by simp only [lsum]; exact Rat.le_refl
  | x :: xs, h => by
    simp only [lsum]
    have h1 := h x (List.mem_cons_self ..)
    have h2 := lsum_le f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

theorem lsum_nonneg {α : Type} (f : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, 0 ≤ f x) → 0 ≤ lsum xs f
  | [], _ => by simp only [lsum]; exact Rat.le_refl
  | x :: xs, h => by
    simp only [lsum]
    have h1 := h x (List.mem_cons_self ..)
    have h2 := lsum_nonneg f xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

theorem lsum_append {α : Type} (f : α → Rat) :
    ∀ (xs ys : List α), lsum (xs ++ ys) f = lsum xs f + lsum ys f
  | [], ys => by simp only [lsum, List.nil_append]; grind
  | x :: xs, ys => by
    simp only [lsum, List.cons_append]
    rw [lsum_append f xs ys]; grind

theorem lsum_mul_left {α : Type} (k : Rat) (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => k * f x) = k * lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_mul_left k f xs]; grind

theorem lsum_lin2 {α : Type} (ρ : Rat) (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun t => f t - ρ * g t) = lsum xs f - ρ * lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_lin2 ρ f g xs]; grind

theorem lsum_lin3 {α : Type} (p q : Rat) (f g h : α → Rat) :
    ∀ (xs : List α), lsum xs (fun t => p * f t - q * g t + h t) =
      p * lsum xs f - q * lsum xs g + lsum xs h
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_lin3 p q f g h xs]; grind

theorem lsum_one {α : Type} : ∀ (xs : List α), lsum xs (fun _ => 1) = (xs.length : Rat)
  | [] => rfl
  | x :: xs => by
    simp only [lsum, List.length_cons]
    rw [lsum_one xs, Rat.natCast_add]
    have : ((1 : Nat) : Rat) = 1 := rfl
    grind

theorem binary_nat {α : Type} (v : α → Rat) :
    ∀ (xs : List α), (∀ j ∈ xs, v j = 0 ∨ v j = 1) → ∃ n : Nat, lsum xs v = (n : Rat)
  | [], _ => ⟨0, rfl⟩
  | x :: xs, h => by
    obtain ⟨n, hn⟩ := binary_nat v xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    simp only [lsum]
    rcases h x (List.mem_cons_self ..) with h0 | h1
    · exact ⟨n, by rw [h0, hn]; grind⟩
    · refine ⟨n + 1, ?_⟩
      rw [h1, hn, Rat.natCast_add]
      have : ((1 : Nat) : Rat) = 1 := rfl
      grind

theorem nat_above (n k : Nat) (h : (k : Rat) - 1 < (n : Rat)) : (k : Rat) ≤ (n : Rat) := by
  by_cases hk : k ≤ n
  · exact Rat.natCast_le_natCast.mpr hk
  · have h1 : n + 1 ≤ k := by omega
    have h2 := Rat.natCast_le_natCast.mpr h1
    rw [Rat.natCast_add] at h2
    have : ((1 : Nat) : Rat) = 1 := rfl
    grind

/-! ## V1, V2 of KnapsackCover.lean for any weight function -/

/-- The exchange behind the extension (`heavy` of KnapsackCover.lean, weights `W`). -/
theorem heavyg {α : Type} (C X : List α) (W v : α → Rat) (m : Rat) (hm0 : 0 ≤ m)
    (hC : ∀ j ∈ C, W j ≤ m ∧ v j ≤ 1) (hX : ∀ j ∈ X, m ≤ W j ∧ 0 ≤ v j)
    (hcount : (C.length : Rat) ≤ lsum C v + lsum X v) :
    lsum C W ≤ lsum C (fun j => W j * v j) + lsum X (fun j => W j * v j) := by
  have hA := lsum_le (fun j => m * v j) (fun j => W j * v j) X (fun j hj =>
    Rat.mul_le_mul_of_nonneg_right (hX j hj).1 (hX j hj).2)
  rw [lsum_mul_left] at hA
  have hB := lsum_le (fun j => W j * (1 - v j)) (fun j => m * (1 - v j)) C (fun j hj =>
    Rat.mul_le_mul_of_nonneg_right (hC j hj).1 (by have := (hC j hj).2; grind))
  rw [lsum_mul_left] at hB
  have h1 : lsum C (fun j => 1 - v j) = (C.length : Rat) - lsum C v := by
    have := lsum_lin2 1 (fun _ => (1 : Rat)) v C
    rw [lsum_one] at this
    have e : (fun j => (1 : Rat) - 1 * v j) = (fun j => 1 - v j) := by funext j; grind
    rw [e] at this; rw [this]; grind
  have hCm := Rat.mul_le_mul_of_nonneg_left
    (show lsum C (fun j => 1 - v j) ≤ lsum X v by rw [h1]; grind) hm0
  have hD : lsum C W = lsum C (fun j => W j * v j) + lsum C (fun j => W j * (1 - v j)) := by
    have := lsum_lin3 1 0 (fun j => W j * v j) (fun _ => 0) (fun j => W j * (1 - v j)) C
    have e : (fun j => 1 * (W j * v j) - 0 * (fun _ => (0 : Rat)) j + W j * (1 - v j)) = W := by
      funext j; grind
    rw [e] at this; rw [this]; grind
  grind

/-- **V2 for any weight function `W`** (KnapsackCover.lean `V2_extension`, with `0 ≤ W·v` on
the rest instead of `0 ≤ w ∧ 0 ≤ v`). -/
theorem V2g {α : Type} (C X R : List α) (W v : α → Rat) (cap m : Rat)
    (hbinC : ∀ j ∈ C, v j = 0 ∨ v j = 1) (hbinX : ∀ j ∈ X, v j = 0 ∨ v j = 1)
    (hR : ∀ j ∈ R, 0 ≤ W j * v j)
    (hmC : ∀ j ∈ C, W j ≤ m) (hmX : ∀ j ∈ X, m ≤ W j) (hm0 : 0 ≤ m)
    (hrow : lsum (C ++ X ++ R) (fun j => W j * v j) ≤ cap) (hcover : cap < lsum C W) :
    lsum (C ++ X) v ≤ (C.length : Rat) - 1 := by
  apply Classical.byContradiction
  intro hno
  obtain ⟨n, hn⟩ := binary_nat v (C ++ X) (fun j hj => by
    rcases List.mem_append.mp hj with h | h
    · exact hbinC j h
    · exact hbinX j h)
  have hk := nat_above n C.length (by rw [← hn]; grind)
  rw [← hn, lsum_append] at hk
  have hh := heavyg C X W v m hm0
    (fun j hj => ⟨hmC j hj, by rcases hbinC j hj with h | h <;> grind⟩)
    (fun j hj => ⟨hmX j hj, by rcases hbinX j hj with h | h <;> grind⟩) hk
  have hRn := lsum_nonneg (fun j => W j * v j) R hR
  rw [lsum_append, lsum_append] at hrow
  grind

/-- The largest of `W` over a list (0 for the empty list). -/
def lmaxg {α : Type} (W : α → Rat) : List α → Rat
  | [] => 0
  | j :: C => if W j ≤ lmaxg W C then lmaxg W C else W j

theorem lmaxg_bounds {α : Type} (W : α → Rat) :
    ∀ (C : List α), 0 ≤ lmaxg W C ∧ ∀ j ∈ C, W j ≤ lmaxg W C
  | [] => ⟨Rat.le_refl, fun _ h => by simp at h⟩
  | j :: C => by
    obtain ⟨h0, h1⟩ := lmaxg_bounds W C
    simp only [lmaxg]
    by_cases h : W j ≤ lmaxg W C
    · simp only [h, ↓reduceIte]
      refine ⟨h0, fun i hi => ?_⟩
      rcases List.mem_cons.mp hi with e | e
      · rw [e]; exact h
      · exact h1 i e
    · simp only [h, ↓reduceIte]
      refine ⟨by grind, fun i hi => ?_⟩
      rcases List.mem_cons.mp hi with e | e
      · rw [e]; exact Rat.le_refl
      · have := h1 i e; grind

/-! # The model -/

inductive Kind
  | binPos
  | binNeg
  | subPos (β : Rat)
  | subNeg (β : Rat)

structure Term where
  a : Rat
  x : Rat
  kind : Kind

/-- What a term of each kind satisfies at an admitted point: (B) a binary is 0 or 1; a
substituted column is within its tolerant bound. -/
def Term.OK (t : Term) : Prop :=
  match t.kind with
  | .binPos => 0 ≤ t.a ∧ (t.x = 0 ∨ t.x = 1)
  | .binNeg => t.a ≤ 0 ∧ (t.x = 0 ∨ t.x = 1)
  | .subPos β => 0 ≤ t.a ∧ β ≤ t.x
  | .subNeg β => t.a ≤ 0 ∧ t.x ≤ β

/-- The term is a binary. -/
def Term.IsBin (t : Term) : Prop :=
  match t.kind with
  | .binPos => True
  | .binNeg => True
  | _ => False

/-- The knapsack weight `w = |a|` of a binary (0 for a substituted column). -/
def knapW (t : Term) : Rat :=
  match t.kind with
  | .binPos => qabs t.a
  | .binNeg => qabs t.a
  | _ => 0

/-- `x̂`: `1 − x` for a binary with `a ≤ 0`, else `x`. -/
def xhat (t : Term) : Rat :=
  match t.kind with
  | .binNeg => 1 - t.x
  | _ => t.x

/-- The weight a complemented binary takes off: `w` for `binNeg`, else 0. -/
def negConst (t : Term) : Rat :=
  match t.kind with
  | .binNeg => qabs t.a
  | _ => 0

/-- `m = a·β − ρ·|a|·|β|` for a substituted column, else 0. -/
def subM (ρ : Rat) (t : Term) : Rat :=
  match t.kind with
  | .subPos β => t.a * β - ρ * qabs t.a * qabs β
  | .subNeg β => t.a * β - ρ * qabs t.a * qabs β
  | _ => 0

def act (ts : List Term) : Rat := lsum ts (fun t => t.a * t.x)
def mag (ts : List Term) : Rat := lsum ts (fun t => qabs (t.a * t.x))

/-- The admitted capacity: `b + α + (1 + ρ)·Σ_{binNeg} w − Σ_{substituted} m`. -/
def capAdm (ρ b α : Rat) (ts : List Term) : Rat :=
  b + α + (1 + ρ) * lsum ts negConst - lsum ts (subM ρ)

/-! # T1: both rules give one inequality -/

/-- **T1 (a) (the search's rule).** (S) `act′ ≤ b + f·unit + r·mag′`, (D1) `|act′ − act| ≤
γ·mag`, (D2) `mag′ ≤ (1 + γ)·mag`, `r ≥ 0`: `act − ρ·mag ≤ b + α` with
`ρ = γ + r·(1 + γ)`, `α = f·unit`.  (No sign needed on `f`, `unit`, `γ` or `mag`.) -/
theorem T1a_search (act act' mag mag' b f unit r γ : Rat) (hr : 0 ≤ r)
    (hS : act' ≤ b + f * unit + r * mag') (hD1 : qabs (act' - act) ≤ γ * mag)
    (hD2 : mag' ≤ (1 + γ) * mag) :
    act - (γ + r * (1 + γ)) * mag ≤ b + f * unit := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hD1
  have := Rat.mul_le_mul_of_nonneg_left hD2 hr
  grind

/-- `max(1, max(m, q)) ≤ max(1, q) + m` for `m ≥ 0`. -/
theorem max3_le (m q : Rat) (hm : 0 ≤ m) : max 1 (max m q) ≤ max 1 q + m := by
  rw [Rat.max_def, Rat.max_def, Rat.max_def]
  split <;> (try split) <;> (try split) <;> grind

/-- **T1 (b) (the oracle's rule).** (O) `act′ − b ≤ f₀·max(1, mag′, |b|)`, (D1), (D2),
`f₀ ≥ 0`, `mag′ ≥ 0`: `act − ρ·mag ≤ b + α` with `ρ = γ + f₀·(1 + γ)`,
`α = f₀·max(1, |b|)`. -/
theorem T1b_oracle (act act' mag mag' b f0 γ : Rat) (hf0 : 0 ≤ f0) (hm' : 0 ≤ mag')
    (hO : act' - b ≤ f0 * max 1 (max mag' (qabs b))) (hD1 : qabs (act' - act) ≤ γ * mag)
    (hD2 : mag' ≤ (1 + γ) * mag) :
    act - (γ + f0 * (1 + γ)) * mag ≤ b + f0 * max 1 (qabs b) := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hD1
  have h1 := Rat.mul_le_mul_of_nonneg_left (max3_le mag' (qabs b) hm') hf0
  have h2 := Rat.mul_le_mul_of_nonneg_left hD2 hf0
  grind

/-- **T1 (c) (one pair for both).** `mag ≥ 0`, `ρ ≤ ρ*`, `α ≤ α*`: the inequality with
`(ρ, α)` gives it with `(ρ*, α*)`. -/
theorem T1c_larger (act mag b ρ α ρs αs : Rat) (hm : 0 ≤ mag) (hρ : ρ ≤ ρs) (hα : α ≤ αs)
    (h : act - ρ * mag ≤ b + α) : act - ρs * mag ≤ b + αs := by
  have := Rat.mul_le_mul_of_nonneg_right hρ hm
  grind

/-- **T1 (d) (the exact row is admitted).** `act ≤ b`, `ρ, α, mag ≥ 0`:
`act − ρ·mag ≤ b + α`. -/
theorem T1d_exact (act mag b ρ α : Rat) (hm : 0 ≤ mag) (hρ : 0 ≤ ρ) (hα : 0 ≤ α)
    (h : act ≤ b) : act - ρ * mag ≤ b + α := by
  have := Rat.mul_nonneg hρ hm
  grind

/-! # T2: the term of one column -/

/-- **T2 (a).** A binary with `a ≥ 0` (any `x ≥ 0`): `a·x − ρ·|a·x| = (1 − ρ)·a·x`. -/
theorem T2a_binary_pos (a x ρ : Rat) (ha : 0 ≤ a) (hx : 0 ≤ x) :
    a * x - ρ * qabs (a * x) = (1 - ρ) * a * x := by
  rw [qabs_of_nonneg (Rat.mul_nonneg ha hx)]; grind

/-- **T2 (b).** A binary with `a ≤ 0`, `w = −a`, `x̂ = 1 − x`, `0 ≤ x ≤ 1`, `ρ ≥ 0`:
`a·x − ρ·|a·x| = −(1 + ρ)·w + (1 + ρ)·w·x̂ ≥ −(1 + ρ)·w + (1 − ρ)·w·x̂`. -/
theorem T2b_binary_neg (a x ρ : Rat) (ha : a ≤ 0) (hx0 : 0 ≤ x) (hx1 : x ≤ 1) (hρ : 0 ≤ ρ) :
    a * x - ρ * qabs (a * x) = -(1 + ρ) * (-a) + (1 + ρ) * (-a) * (1 - x) ∧
    -(1 + ρ) * (-a) + (1 - ρ) * (-a) * (1 - x) ≤ a * x - ρ * qabs (a * x) := by
  have hax : a * x ≤ 0 := by
    have := Rat.mul_nonneg (show 0 ≤ -a by grind) hx0; grind
  rw [qabs_of_nonpos hax]
  have := Rat.mul_nonneg (Rat.mul_nonneg hρ (show 0 ≤ -a by grind)) (show 0 ≤ 1 - x by grind)
  constructor <;> grind

/-- **T2 (c).** A substituted column with `a ≥ 0`, `x ≥ β`, `0 ≤ ρ ≤ 1`:
`a·x − ρ·|a·x| ≥ a·β − ρ·|a|·|β|` (nondecreasing in `x`). -/
theorem T2c_sub_pos (a x β ρ : Rat) (ha : 0 ≤ a) (hx : β ≤ x) (hρ0 : 0 ≤ ρ) (hρ1 : ρ ≤ 1) :
    a * β - ρ * qabs a * qabs β ≤ a * x - ρ * qabs (a * x) := by
  rw [qabs_mul, qabs_of_nonneg ha]
  have ht := qabs_add_le β (x - β)
  rw [show β + (x - β) = x by grind, qabs_of_nonneg (show 0 ≤ x - β by grind)] at ht
  have p1 := Rat.mul_nonneg (Rat.mul_nonneg hρ0 ha) (show 0 ≤ qabs β + (x - β) - qabs x by grind)
  have p2 := Rat.mul_nonneg (show 0 ≤ 1 - ρ by grind)
    (Rat.mul_nonneg ha (show 0 ≤ x - β by grind))
  grind

/-- **T2 (d).** A substituted column with `a ≤ 0`, `x ≤ β`, `0 ≤ ρ ≤ 1`:
`a·x − ρ·|a·x| ≥ a·β − ρ·|a|·|β|`. -/
theorem T2d_sub_neg (a x β ρ : Rat) (ha : a ≤ 0) (hx : x ≤ β) (hρ0 : 0 ≤ ρ) (hρ1 : ρ ≤ 1) :
    a * β - ρ * qabs a * qabs β ≤ a * x - ρ * qabs (a * x) := by
  rw [qabs_mul, qabs_of_nonpos ha]
  have ht := qabs_add_le β (x - β)
  rw [show β + (x - β) = x by grind, qabs_of_nonpos (show x - β ≤ 0 by grind)] at ht
  have p1 := Rat.mul_nonneg (Rat.mul_nonneg hρ0 (show 0 ≤ -a by grind))
    (show 0 ≤ qabs β + (β - x) - qabs x by grind)
  have p2 := Rat.mul_nonneg (show 0 ≤ 1 - ρ by grind)
    (Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ β - x by grind))
  grind

/-- One term: `(1 − ρ)·w·x̂ − (1 + ρ)·negConst + m ≤ a·x − ρ·|a·x|`. -/
theorem term_bound (ρ : Rat) (hρ0 : 0 ≤ ρ) (hρ1 : ρ ≤ 1) (t : Term) (h : t.OK) :
    (1 - ρ) * (knapW t * xhat t) - (1 + ρ) * negConst t + subM ρ t ≤
      t.a * t.x - ρ * qabs (t.a * t.x) := by
  rcases t with ⟨a, x, k⟩
  cases k with
  | binPos =>
    simp only [Term.OK] at h
    simp only [knapW, xhat, negConst, subM]
    obtain ⟨ha, hx⟩ := h
    rw [qabs_of_nonneg ha, T2a_binary_pos a x ρ ha (by rcases hx with h | h <;> grind)]
    grind
  | binNeg =>
    simp only [Term.OK] at h
    simp only [knapW, xhat, negConst, subM]
    obtain ⟨ha, hx⟩ := h
    have := (T2b_binary_neg a x ρ ha (by rcases hx with h | h <;> grind)
      (by rcases hx with h | h <;> grind) hρ0).2
    rw [qabs_of_nonpos ha]
    grind
  | subPos β =>
    simp only [Term.OK] at h
    simp only [knapW, xhat, negConst, subM]
    have := T2c_sub_pos a x β ρ h.1 h.2 hρ0 hρ1
    grind
  | subNeg β =>
    simp only [Term.OK] at h
    simp only [knapW, xhat, negConst, subM]
    have := T2d_sub_neg a x β ρ h.1 h.2 hρ0 hρ1
    grind

/-! # T3: the admitted knapsack row -/

/-- **T3 (the admitted knapsack row).** Terms of the four kinds, `0 ≤ ρ ≤ 1`; at a point with
`act − ρ·mag ≤ b + α` where every term is `OK` (binaries 0 or 1, substituted columns within
their tolerant bounds): `(1 − ρ)·Σ w·x̂ ≤ capAdm = b + α + (1 + ρ)·Σ_{binNeg} w − Σ_{subst} m`
(the sum `Σ w·x̂` runs over the binaries: `knapW` is 0 on a substituted column). -/
theorem T3_admitted_row (ts : List Term) (ρ b α : Rat) (hρ0 : 0 ≤ ρ) (hρ1 : ρ ≤ 1)
    (hok : ∀ t ∈ ts, t.OK) (hadm : act ts - ρ * mag ts ≤ b + α) :
    (1 - ρ) * lsum ts (fun t => knapW t * xhat t) ≤ capAdm ρ b α ts := by
  have h := lsum_le (fun t => (1 - ρ) * (knapW t * xhat t) - (1 + ρ) * negConst t + subM ρ t)
    (fun t => t.a * t.x - ρ * qabs (t.a * t.x)) ts (fun t ht => term_bound ρ hρ0 hρ1 t (hok t ht))
  rw [lsum_lin3, lsum_lin2] at h
  unfold capAdm
  unfold act mag at hadm
  grind

/-! # T4: the cover against the admitted capacity -/

theorem xhat_binary (t : Term) (hok : t.OK) (hb : t.IsBin) : xhat t = 0 ∨ xhat t = 1 := by
  rcases t with ⟨a, x, k⟩
  cases k with
  | binPos => simp only [Term.OK] at hok; simp only [xhat]; exact hok.2
  | binNeg =>
    simp only [Term.OK] at hok; simp only [xhat]
    rcases hok.2 with h | h <;> rw [h]
    · right; decide +kernel
    · left; decide +kernel
  | subPos β => simp [Term.IsBin] at hb
  | subNeg β => simp [Term.IsBin] at hb

theorem rest_nonneg (ρ : Rat) (hρ1 : ρ ≤ 1) (t : Term) (hok : t.OK) :
    0 ≤ (1 - ρ) * knapW t * xhat t := by
  rcases t with ⟨a, x, k⟩
  cases k with
  | binPos =>
    simp only [Term.OK] at hok; simp only [knapW, xhat]
    exact Rat.mul_nonneg (Rat.mul_nonneg (by grind) (qabs_nonneg a))
      (by rcases hok.2 with h | h <;> grind)
  | binNeg =>
    simp only [Term.OK] at hok; simp only [knapW, xhat]
    exact Rat.mul_nonneg (Rat.mul_nonneg (by grind) (qabs_nonneg a))
      (by rcases hok.2 with h | h <;> grind)
  | subPos β => simp only [knapW]; grind
  | subNeg β => simp only [knapW]; grind

/-- **T4 (the cover against the admitted capacity, with the extension).** The row is
`C ++ X ++ R` (`C`, `X` binaries; `R` anything), `0 ≤ ρ ≤ 1`, every term `OK`, the point
admitted (`act − ρ·mag ≤ b + α`); `m ≥ 0` is at least every weight of `C` and at most every
weight of `X`; `(1 − ρ)·Σ_C w > capAdm`.  Then `Σ_{C ++ X} x̂ ≤ |C| − 1`.  (V2 for the weights
`(1 − ρ)·w` and the capacity `capAdm`; `1 − ρ ≥ 0` keeps "at least the largest".) -/
theorem T4_cover_admitted (C X R : List Term) (ρ b α m : Rat) (hρ0 : 0 ≤ ρ) (hρ1 : ρ ≤ 1)
    (hok : ∀ t ∈ C ++ X ++ R, t.OK) (hbin : ∀ t ∈ C ++ X, t.IsBin)
    (hadm : act (C ++ X ++ R) - ρ * mag (C ++ X ++ R) ≤ b + α)
    (hmC : ∀ t ∈ C, knapW t ≤ m) (hmX : ∀ t ∈ X, m ≤ knapW t) (hm0 : 0 ≤ m)
    (hcov : capAdm ρ b α (C ++ X ++ R) < (1 - ρ) * lsum C knapW) :
    lsum (C ++ X) xhat ≤ (C.length : Rat) - 1 := by
  have h1ρ : 0 ≤ 1 - ρ := by grind
  have h3 := T3_admitted_row (C ++ X ++ R) ρ b α hρ0 hρ1 hok hadm
  have e : (fun t => (1 - ρ) * knapW t * xhat t) = (fun t => (1 - ρ) * (knapW t * xhat t)) := by
    funext t; grind
  apply V2g C X R (fun t => (1 - ρ) * knapW t) xhat (capAdm ρ b α (C ++ X ++ R)) ((1 - ρ) * m)
  · exact fun t ht => xhat_binary t (hok t (by simp [ht])) (hbin t (by simp [ht]))
  · exact fun t ht => xhat_binary t (hok t (by simp [ht])) (hbin t (by simp [ht]))
  · exact fun t ht => rest_nonneg ρ hρ1 t (hok t (by simp [ht]))
  · exact fun t ht => Rat.mul_le_mul_of_nonneg_left (hmC t ht) h1ρ
  · exact fun t ht => Rat.mul_le_mul_of_nonneg_left (hmX t ht) h1ρ
  · exact Rat.mul_nonneg h1ρ hm0
  · rw [e, lsum_mul_left]; exact h3
  · rw [lsum_mul_left]; exact hcov

/-- **T4 (the cover alone).** As `T4_cover_admitted` with no extension: `Σ_C x̂ ≤ |C| − 1`. -/
theorem T4_cover_admitted_C (C R : List Term) (ρ b α : Rat) (hρ0 : 0 ≤ ρ) (hρ1 : ρ ≤ 1)
    (hok : ∀ t ∈ C ++ R, t.OK) (hbin : ∀ t ∈ C, t.IsBin)
    (hadm : act (C ++ R) - ρ * mag (C ++ R) ≤ b + α)
    (hcov : capAdm ρ b α (C ++ R) < (1 - ρ) * lsum C knapW) :
    lsum C xhat ≤ (C.length : Rat) - 1 := by
  obtain ⟨h0, h1⟩ := lmaxg_bounds knapW C
  have h := T4_cover_admitted C [] R ρ b α (lmaxg knapW C) hρ0 hρ1
    (by rw [List.append_nil]; exact hok) (by rw [List.append_nil]; exact hbin)
    (by rw [List.append_nil]; exact hadm) h1 (fun _ h => by simp at h) h0
    (by rw [List.append_nil]; exact hcov)
  rw [List.append_nil] at h
  exact h

/-- **T4 (the form the code uses).** A downward sum `0 ≤ s ≤ Σ_C w`, an upward capacity
`capAdm ≤ c′`, any `ρ′ ≥ ρ` with `(1 − ρ′)·s > c′`: `capAdm < (1 − ρ)·Σ_C w`, so T4 applies.
(`ρ′ < 1` is not needed; `0 ≤ ρ ≤ 1` and `s ≥ 0` are.) -/
theorem T4_code_form (C : List Term) (ρ ρ' s c' cap : Rat) (hρ1 : ρ ≤ 1) (hρρ : ρ ≤ ρ')
    (hs0 : 0 ≤ s) (hs : s ≤ lsum C knapW) (hc : cap ≤ c') (hcert : c' < (1 - ρ') * s) :
    cap < (1 - ρ) * lsum C knapW := by
  have h1 := Rat.mul_le_mul_of_nonneg_right (show 1 - ρ' ≤ 1 - ρ by grind) hs0
  have h2 := Rat.mul_le_mul_of_nonneg_left hs (show 0 ≤ 1 - ρ by grind)
  grind

/-! # T5: the lower side -/

/-- **T5 (the lower side).** The lower side `act ≥ b_l` is the upper side of the negated row:
coefficients `−a_j` (so `act` becomes `−act`, `mag` stays), `−b_l` for `b`; the admitted lower
side `b_l − act′ ≤ slack` is `(−act′) − (−b_l) ≤ slack`; the rounding (D1) is the same,
`|(−act′) − (−act)| = |act′ − act|`; and `|−b_l| = |b_l|` (the oracle's `max(1, mag′, |b|)`).
So T1 to T4 apply to the negated row, its terms re-tagged by the sign of `−a_j` (a binary with
`a_j > 0` becomes complemented; a substituted column takes the bound that weakens the negated
row: its upper bound for `a_j > 0`, its lower bound for `a_j < 0`). -/
theorem T5_lower_side (ps : List (Rat × Rat)) (act' bl slack : Rat) :
    lsum ps (fun p => (-p.1) * p.2) = -lsum ps (fun p => p.1 * p.2) ∧
    lsum ps (fun p => qabs ((-p.1) * p.2)) = lsum ps (fun p => qabs (p.1 * p.2)) ∧
    (bl - act' ≤ slack ↔ (-act') - (-bl) ≤ slack) ∧
    qabs ((-act') - (-lsum ps (fun p => p.1 * p.2))) =
      qabs (act' - lsum ps (fun p => p.1 * p.2)) ∧
    qabs (-bl) = qabs bl := by
  refine ⟨?_, ?_, ⟨fun h => by grind, fun h => by grind⟩, ?_, qabs_neg bl⟩
  · have := lsum_mul_left (-1) (fun p : Rat × Rat => p.1 * p.2) ps
    have e : (fun p : Rat × Rat => (-1) * (p.1 * p.2)) = (fun p => (-p.1) * p.2) := by
      funext p; grind
    rw [e] at this; rw [this]; grind
  · have e : (fun p : Rat × Rat => qabs ((-p.1) * p.2)) = (fun p => qabs (p.1 * p.2)) := by
      funext p; rw [show (-p.1) * p.2 = -(p.1 * p.2) by grind, qabs_neg]
    rw [e]
  · rw [show -act' - -lsum ps (fun p => p.1 * p.2) = -(act' - lsum ps (fun p => p.1 * p.2)) by
      grind, qabs_neg]

/-! # T6, T7: examples -/

/-- **T6 (the defect and the repair, on the stored doubles).** `d(0.8) = 3602879701896397/2⁵²`,
`d(1.1) = 2476979795053773/2⁵¹`, `d(1.9) = 8556839292003942/2⁵²` (checked with Python's
`Fraction(0.8)` etc.), `ρ = α = 10⁻⁹`.
(a) `d(0.8) + d(1.1) − d(1.9) = 2⁻⁵²`: on the stored numbers `{x, y}` is a cover;
(b) `(1 − ρ)·(d(0.8) + d(1.1)) ≤ d(1.9) + α`: against the admitted capacity it is none;
(c) `(1, 1)` is admitted (`act − ρ·mag ≤ b + α`) and violates `x + y ≤ 1`;
(d) `3x + 4y + 5z ≤ 8`: `(1 − ρ)·(4 + 5) > 8 + α`, the cover `{y, z}` keeps its cut. -/
theorem T6_examples :
    let d08 : Rat := 3602879701896397 / 4503599627370496
    let d11 : Rat := 2476979795053773 / 2251799813685248
    let d19 : Rat := 8556839292003942 / 4503599627370496
    let ρ : Rat := 1 / 1000000000
    let α : Rat := 1 / 1000000000
    (d08 + d11 - d19 = 1 / 4503599627370496 ∧ d19 < d08 + d11) ∧
    (1 - ρ) * (d08 + d11) ≤ d19 + α ∧
    ((d08 * 1 + d11 * 1) - ρ * (d08 * 1 + d11 * 1) ≤ d19 + α ∧ ¬ ((1 : Rat) + 1 ≤ 1)) ∧
    8 + α < (1 - ρ) * (4 + 5) := by
  decide +kernel

/-- **T7 (what the margin costs).** With no complemented binary and nothing substituted,
`capAdm = b + α`, and a cover `C` is certified iff `Σ_C w − b > ρ·Σ_C w + α`: the excess over
the capacity must beat the tolerance of the rules. -/
theorem T7_when_lost (W b ρ α : Rat) : (1 - ρ) * W ≤ b + α ↔ W - b ≤ ρ * W + α := by
  constructor <;> intro h <;> grind

/-- **T7 (a cover on whole data lost).** Weights `10⁹`, `10⁹`, capacity `2·10⁹ − 1`, `ρ = α =
10⁻⁹`: the exact cover by one unit (`2·10⁹ > 2·10⁹ − 1`) is not certified:
`(1 − ρ)·2·10⁹ = 2·10⁹ − 2 ≤ 2·10⁹ − 1 + α`. -/
theorem T7_whole_data :
    let ρ : Rat := 1 / 1000000000
    let α : Rat := 1 / 1000000000
    (2000000000 - 1 : Rat) < 1000000000 + 1000000000 ∧
    (1 - ρ) * (1000000000 + 1000000000) = 2000000000 - 2 ∧
    (1 - ρ) * (1000000000 + 1000000000) ≤ (2000000000 - 1) + α := by
  decide +kernel

/-! # T1e, T8, T9: products that underflow, one pair, the stored capacity -/

/-- **T1e (search, products that underflow).** (D1η) `|act′ − act| ≤ γ·mag + η`,
(D2η) `mag′ ≤ (1 + γ)·(mag + η)`, `η ≥ 0`, (S) `act′ ≤ b + f·unit + r·mag′`, `0 ≤ r`,
`r·(1 + γ) ≤ 1`: `act − (γ + r·(1 + γ))·mag ≤ b + f·unit + 2·η`.  (The exact constant is
`(1 + r·(1 + γ))·η`, at most `2·η` by `r·(1 + γ) ≤ 1`.) -/
theorem T1e_search (act act' mag mag' b f unit r γ η : Rat) (hr : 0 ≤ r)
    (hr1 : r * (1 + γ) ≤ 1) (hη : 0 ≤ η)
    (hS : act' ≤ b + f * unit + r * mag') (hD1 : qabs (act' - act) ≤ γ * mag + η)
    (hD2 : mag' ≤ (1 + γ) * (mag + η)) :
    act - (γ + r * (1 + γ)) * mag ≤ b + f * unit + 2 * η := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hD1
  have h1 := Rat.mul_le_mul_of_nonneg_left hD2 hr
  have h2 := Rat.mul_le_mul_of_nonneg_right hr1 hη
  grind

/-- **T1e (oracle, products that underflow).** (D1η), (D2η), `η ≥ 0`,
(O) `act′ − b ≤ f₀·max(1, mag′, |b|)`, `0 ≤ f₀`, `f₀·(1 + γ) ≤ 1`, `0 ≤ mag′`:
`act − (γ + f₀·(1 + γ))·mag ≤ b + f₀·max(1, |b|) + 2·η`. -/
theorem T1e_oracle (act act' mag mag' b f0 γ η : Rat) (hf0 : 0 ≤ f0)
    (hf1 : f0 * (1 + γ) ≤ 1) (hη : 0 ≤ η) (hm' : 0 ≤ mag')
    (hO : act' - b ≤ f0 * max 1 (max mag' (qabs b))) (hD1 : qabs (act' - act) ≤ γ * mag + η)
    (hD2 : mag' ≤ (1 + γ) * (mag + η)) :
    act - (γ + f0 * (1 + γ)) * mag ≤ b + f0 * max 1 (qabs b) + 2 * η := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hD1
  have h1 := Rat.mul_le_mul_of_nonneg_left (max3_le mag' (qabs b) hm') hf0
  have h2 := Rat.mul_le_mul_of_nonneg_left hD2 hf0
  have h3 := Rat.mul_le_mul_of_nonneg_right hf1 hη
  grind

theorem le_max_l (p q : Rat) : p ≤ max p q := by rw [Rat.max_def]; split <;> grind
theorem le_max_r (p q : Rat) : q ≤ max p q := by rw [Rat.max_def]; split <;> grind

/-- **T8 (search).** With `ρs = γ + max(r, f₀)·(1 + γ)`, `αs = max(f·unit, f₀·max(1, |b|)) +
2·η`, `0 ≤ γ`, `0 ≤ mag`: the conclusion of `T1e_search` gives `act − ρs·mag ≤ b + αs`. -/
theorem T8_search (act mag b f unit r f0 γ η : Rat) (hγ : 0 ≤ γ) (hm : 0 ≤ mag)
    (h : act - (γ + r * (1 + γ)) * mag ≤ b + f * unit + 2 * η) :
    act - (γ + max r f0 * (1 + γ)) * mag ≤ b + (max (f * unit) (f0 * max 1 (qabs b)) + 2 * η) := by
  have h1 := Rat.mul_le_mul_of_nonneg_right (le_max_l r f0) (show 0 ≤ 1 + γ by grind)
  have h2 := le_max_l (f * unit) (f0 * max 1 (qabs b))
  have h3 := Rat.mul_le_mul_of_nonneg_right
    (show γ + r * (1 + γ) ≤ γ + max r f0 * (1 + γ) by grind) hm
  grind

/-- **T8 (oracle).** The same pair from the conclusion of `T1e_oracle`. -/
theorem T8_oracle (act mag b f unit r f0 γ η : Rat) (hγ : 0 ≤ γ) (hm : 0 ≤ mag)
    (h : act - (γ + f0 * (1 + γ)) * mag ≤ b + f0 * max 1 (qabs b) + 2 * η) :
    act - (γ + max r f0 * (1 + γ)) * mag ≤ b + (max (f * unit) (f0 * max 1 (qabs b)) + 2 * η) := by
  have h1 := Rat.mul_le_mul_of_nonneg_right (le_max_r r f0) (show 0 ≤ 1 + γ by grind)
  have h2 := le_max_r (f * unit) (f0 * max 1 (qabs b))
  have h3 := Rat.mul_le_mul_of_nonneg_right
    (show γ + f0 * (1 + γ) ≤ γ + max r f0 * (1 + γ) by grind) hm
  grind

/-- The knapsack side of an admitted point is `≥ 0`. -/
theorem knap_nonneg (ts : List Term) (hok : ∀ t ∈ ts, t.OK) :
    0 ≤ lsum ts (fun t => knapW t * xhat t) :=
  lsum_nonneg _ ts (fun t ht => by
    have := rest_nonneg 0 (by decide +kernel) t (hok t ht); grind)

/-- **T9 (a) (the row with the stored capacity).** Under T3's hypotheses (`0 ≤ ρ`, every term
`OK`, the point admitted), `ρ ≤ ρ′ < 1` and `capAdm ≤ (1 − ρ′)·K`: `Σ knapW·x̂ ≤ K`.  No sign
condition on `K` is needed; `ρ′ < 1` strictly is (with `ρ′ = 1` the hypothesis says nothing
about `K`). -/
theorem T9a_row_holds (ts : List Term) (ρ ρ' b α K : Rat) (hρ0 : 0 ≤ ρ) (hρρ : ρ ≤ ρ')
    (hρ'1 : ρ' < 1) (hok : ∀ t ∈ ts, t.OK) (hadm : act ts - ρ * mag ts ≤ b + α)
    (hK : capAdm ρ b α ts ≤ (1 - ρ') * K) :
    lsum ts (fun t => knapW t * xhat t) ≤ K := by
  have h3 := T3_admitted_row ts ρ b α hρ0 (by grind) hok hadm
  have hS := knap_nonneg ts hok
  have h1 := Rat.mul_le_mul_of_nonneg_right (show 1 - ρ' ≤ 1 - ρ by grind) hS
  apply Classical.byContradiction
  intro hno
  have := Rat.mul_lt_mul_of_pos_left (show K < lsum ts (fun t => knapW t * xhat t) by grind)
    (show 0 < 1 - ρ' by grind)
  grind

/-- **T9 (b) (the cover test against `K`).** `0 ≤ s ≤ Σ_C w` (a downward sum), `K < s`,
`capAdm ≤ (1 − ρ′)·K`, `ρ ≤ ρ′ < 1`: `capAdm < (1 − ρ)·Σ_C w`, T4's cover hypothesis
(`T4_code_form` with `c′ = (1 − ρ′)·K`). -/
theorem T9b_cover_hypothesis (C : List Term) (ρ ρ' s K cap : Rat) (hρρ : ρ ≤ ρ')
    (hρ'1 : ρ' < 1) (hs0 : 0 ≤ s) (hs : s ≤ lsum C knapW) (hK : cap ≤ (1 - ρ') * K)
    (hKs : K < s) : cap < (1 - ρ) * lsum C knapW :=
  T4_code_form C ρ ρ' s ((1 - ρ') * K) cap (by grind) hρρ hs0 hs hK
    (Rat.mul_lt_mul_of_pos_left hKs (show 0 < 1 - ρ' by grind))

/-- **T9 (the stored row handed to the cover functions unchanged).** The row is
`C ++ X ++ R` (`C`, `X` binaries), admitted, `0 ≤ ρ ≤ ρ′ < 1`, `capAdm ≤ (1 − ρ′)·K`; `K < s ≤
Σ_C w` (any `s`); `m ≥ 0` at least the weights of `C`, at most those of `X`: V2 with the
weights `w` and the capacity `K` gives `Σ_{C ++ X} x̂ ≤ |C| − 1` at the admitted point. -/
theorem T9_cover_with_K (C X R : List Term) (ρ ρ' b α K s m : Rat) (hρ0 : 0 ≤ ρ)
    (hρρ : ρ ≤ ρ') (hρ'1 : ρ' < 1)
    (hok : ∀ t ∈ C ++ X ++ R, t.OK) (hbin : ∀ t ∈ C ++ X, t.IsBin)
    (hadm : act (C ++ X ++ R) - ρ * mag (C ++ X ++ R) ≤ b + α)
    (hK : capAdm ρ b α (C ++ X ++ R) ≤ (1 - ρ') * K)
    (hs : s ≤ lsum C knapW) (hKs : K < s)
    (hmC : ∀ t ∈ C, knapW t ≤ m) (hmX : ∀ t ∈ X, m ≤ knapW t) (hm0 : 0 ≤ m) :
    lsum (C ++ X) xhat ≤ (C.length : Rat) - 1 := by
  have hrow := T9a_row_holds (C ++ X ++ R) ρ ρ' b α K hρ0 hρρ hρ'1 hok hadm hK
  apply V2g C X R knapW xhat K m
  · exact fun t ht => xhat_binary t (hok t (by simp [ht])) (hbin t (by simp [ht]))
  · exact fun t ht => xhat_binary t (hok t (by simp [ht])) (hbin t (by simp [ht]))
  · exact fun t ht => by have := rest_nonneg 0 (by decide +kernel) t (hok t (by simp [ht])); grind
  · exact hmC
  · exact hmX
  · exact hm0
  · exact hrow
  · grind

/-- **T9 (c) (the examples).** `0.8x + 1.1y ≤ 1.9` on the stored doubles, `ρ′ = 10⁻⁹`,
`α = 1.9·10⁻⁹`: `K = (d(1.9) + α)/(1 − ρ′)` has `d(0.8) + d(1.1) ≤ K`: no cover, whatever the
order of the sums.  `3x + 4y + 5z ≤ 8`, `ρ′ = 10⁻⁹`, `α = 8·10⁻⁹`: `K = (8 + α)/(1 − ρ′) < 9`,
so `{y, z}` (`4 + 5 = 9`) stays a cover. -/
theorem T9c_examples :
    let d08 : Rat := 3602879701896397 / 4503599627370496
    let d11 : Rat := 2476979795053773 / 2251799813685248
    let d19 : Rat := 8556839292003942 / 4503599627370496
    let ρ' : Rat := 1 / 1000000000
    let α1 : Rat := 19 / 10 / 1000000000
    let α2 : Rat := 8 / 1000000000
    d08 + d11 ≤ (d19 + α1) / (1 - ρ') ∧ (8 + α2) / (1 - ρ') < 9 := by
  decide +kernel

/-! # T10: the rules as they are computed

  (S) and (O) take each rule's tolerance as computed exactly; the code computes it in doubles,
  to nearest.  T10 proves what the computed rules imply, in the form of (S) and (O) with
  slightly larger constants, so that T1e, T8 and T9a apply unchanged.  `u` stands for `2⁻⁵³`,
  `eps` for `2⁻¹⁰⁷⁵`; both are variables, `0 ≤ u < 1`, `0 ≤ eps`.  The facts about doubles,
  taken as hypotheses (each theorem states exactly the instances it uses):
  * (N1) a sum or difference computed to nearest: `|res − exact| ≤ u·|exact|` (no underflow
    error for `+` and `−`);
  * (N2) a product computed to nearest: `|res − exact| ≤ u·|exact| + eps`;
  * (N3) the error of a computed sum is at most the size of either operand (each operand is a
    double): `|fl(x + y) − (x + y)| ≤ |y|`;
  * (N4) a double `≤` the exact value is `≤` the computed one, and one `≥` it is `≥` it
    (rounding is monotone and leaves a double alone);
  * (N5) `|act′| ≤ mag′` (the computed activity is at most the computed magnitude). -/

/-- `x ≤ y·c`, `c > 0`: `x / c ≤ y` (GomorySubstitution.lean). -/
theorem div_le_of_le_mul' {x y c : Rat} (hc : 0 < c) (h : x ≤ y * c) : x / c ≤ y := by
  have h1 : x / c * c = x := Rat.div_mul_cancel (by grind)
  apply Classical.byContradiction
  intro hy
  have := Rat.mul_lt_mul_of_pos_left (show y < x / c by grind) hc
  grind

/-- `q / (1 − u) · (1 − u) = q` for `u < 1`. -/
theorem div_one_sub_mul (q u : Rat) (hu1 : u < 1) : q / (1 - u) * (1 - u) = q :=
  Rat.div_mul_cancel (by grind)

theorem div_nonneg'' {a c : Rat} (ha : 0 ≤ a) (hc : 0 < c) : 0 ≤ a / c := by
  rw [Rat.div_def]; exact Rat.mul_nonneg ha (Rat.le_of_lt (Rat.inv_pos.mpr hc))

/-- The relative-error step: `|D − z| ≤ u·|z|`, `D ≤ A`, `0 ≤ u < 1`, `A ≤ c·(1 − u)`, `0 ≤ c`:
`z ≤ c`. -/
theorem rel_le (z D A c u : Rat) (_hu0 : 0 ≤ u) (hu1 : u < 1) (hD : qabs (D - z) ≤ u * qabs z)
    (hDA : D ≤ A) (hA : A ≤ c * (1 - u)) (hc : 0 ≤ c) : z ≤ c := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hD
  by_cases hz : z ≤ 0
  · grind
  · rw [qabs_of_nonneg (show 0 ≤ z by grind)] at e1
    apply Classical.byContradiction
    intro hno
    have := Rat.mul_lt_mul_of_pos_left (show c < z by grind) (show 0 < 1 - u by grind)
    grind

/-- **T10a (the search's row, with a general `ν`).** The instances used: (N2) for
`R = fl(r·mag′)`, (N3) for `slack = fl(F + R)`, (N1) for `rhs = fl(b + slack)`, (N5); the
point admitted, `act′ ≤ rhs`.  For any `ν` with `u ≤ ν·(1 − u)`:
`act′ ≤ b + (F + 2·eps) + (2·(1 + u)·r + ν)·mag′`. -/
theorem T10a_search_row_nu (b F R slack rhs act' mag' r u eps ν : Rat) (hu0 : 0 ≤ u)
    (hu1 : u < 1) (hm : 0 ≤ mag') (hnu : u ≤ ν * (1 - u))
    (hR : R ≤ (1 + u) * r * mag' + eps)
    (hslack : slack ≤ F + R + R)
    (hrhs : qabs (rhs - (b + slack)) ≤ u * qabs (b + slack))
    (hadm : act' ≤ rhs) (habs : qabs act' ≤ mag') :
    act' ≤ b + (F + 2 * eps) + (2 * (1 + u) * r + ν) * mag' := by
  have hnu0 : 0 ≤ ν := by
    apply Classical.byContradiction
    intro h
    have := Rat.mul_pos (show 0 < -ν by grind) (show 0 < 1 - u by grind)
    grind
  have hunu : u ≤ ν := by
    have := Rat.mul_nonneg hnu0 hu0
    grind
  obtain ⟨r1, r2⟩ := qabs_le_elim hrhs
  obtain ⟨a1, a2⟩ := qabs_le_elim habs
  -- act′ ≤ E + ν·mag′ with E = b + slack
  have key : act' ≤ (b + slack) + ν * mag' := by
    have hνm := Rat.mul_nonneg hnu0 hm
    by_cases hE : 0 ≤ b + slack
    · rw [qabs_of_nonneg hE] at r2
      by_cases h1 : act' ≤ b + slack
      · grind
      · have h2 := Rat.mul_le_mul_of_nonneg_left (show b + slack ≤ mag' by grind) hu0
        have h3 := Rat.mul_le_mul_of_nonneg_right hunu hm
        grind
    · rw [qabs_of_nonpos (show b + slack ≤ 0 by grind)] at r2
      have hE' : 0 ≤ -(b + slack) := by grind
      have p1 := Rat.mul_le_mul_of_nonneg_right hnu hE'
      have hmE : (1 - u) * (-(b + slack)) ≤ mag' := by
        have := Rat.mul_nonneg hu0 hE'
        grind
      have p2 := Rat.mul_le_mul_of_nonneg_left hmE hnu0
      grind
  grind

/-- **T10a (the search's row, as asked).** `ν = u/(1 − u)`:
`act′ ≤ b + (F + 2·eps) + (2·(1 + u)·r + u/(1 − u))·mag′`. -/
theorem T10a_search_row (b F R slack rhs act' mag' r u eps : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1)
    (_hr : 0 ≤ r) (hm : 0 ≤ mag') (_heps : 0 ≤ eps) (_hR0 : 0 ≤ R)
    (hR : R ≤ (1 + u) * r * mag' + eps)
    (hslack : slack ≤ F + R + R)
    (hrhs : qabs (rhs - (b + slack)) ≤ u * qabs (b + slack))
    (hadm : act' ≤ rhs) (habs : qabs act' ≤ mag') :
    act' ≤ b + (F + 2 * eps) + (2 * (1 + u) * r + u / (1 - u)) * mag' :=
  T10a_search_row_nu b F R slack rhs act' mag' r u eps (u / (1 - u)) hu0 hu1 hm
    (by rw [div_one_sub_mul u u hu1]; exact Rat.le_refl) hR hslack hrhs hadm habs

/-- **T10b (the oracle's row, with a general `f₀′`).** (N1) for `D = fl(act′ − b)`, (N2) for
`A = fl(f₀·M)` with `M ≥ 1` (no underflow), the point admitted `D ≤ A`; any `f₀′` with
`(1 + u)·f₀ ≤ f₀′·(1 − u)`: `act′ − b ≤ f₀′·M`. -/
theorem T10b_oracle_row_f0' (act' b D A M f0 f0' u : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1)
    (hf0 : 0 ≤ f0) (hM : 0 ≤ M)
    (hD : qabs (D - (act' - b)) ≤ u * qabs (act' - b))
    (hA : A ≤ (1 + u) * f0 * M) (hadm : D ≤ A) (hf0' : (1 + u) * f0 ≤ f0' * (1 - u)) :
    act' - b ≤ f0' * M := by
  have hf0'0 : 0 ≤ f0' := by
    apply Classical.byContradiction
    intro h
    have := Rat.mul_pos (show 0 < -f0' by grind) (show 0 < 1 - u by grind)
    have := Rat.mul_nonneg (show 0 ≤ 1 + u by grind) hf0
    grind
  have h1 := Rat.mul_le_mul_of_nonneg_right hf0' hM
  exact rel_le (act' - b) D A (f0' * M) u hu0 hu1 hD hadm (by grind)
    (Rat.mul_nonneg hf0'0 hM)

/-- **T10b (the oracle's row, as asked).** `act′ − b ≤ (f₀·(1 + u)/(1 − u))·M`. -/
theorem T10b_oracle_row (act' b D A M f0 u : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1)
    (hf0 : 0 ≤ f0) (hM : 0 ≤ M)
    (hD : qabs (D - (act' - b)) ≤ u * qabs (act' - b))
    (hA : A ≤ (1 + u) * f0 * M) (hadm : D ≤ A) :
    act' - b ≤ (f0 * (1 + u) / (1 - u)) * M :=
  T10b_oracle_row_f0' act' b D A M f0 (f0 * (1 + u) / (1 - u)) u hu0 hu1 hf0 hM hD hA hadm
    (by rw [div_one_sub_mul _ u hu1]; grind)

/-- **T10c (the search's column, lower bound).** `p = fl(r·|l|)`, `t = fl(f + p)`,
`thr = fl(l − t)`; `P ≥ r·|l|` and (N4) give `p ≤ P`; `T ≥ f + P` and (N4) give `t ≤ T`;
`β ≤ l − T` and (N4) give `β ≤ thr`; the column admitted, `thr ≤ v`: `β ≤ v`. -/
theorem T10c_search_lower (v l t T β thr p P f r : Rat)
    (hP : r * qabs l ≤ P) (hN4p : r * qabs l ≤ P → p ≤ P)
    (hT : f + P ≤ T) (hN4t : f + p ≤ T → t ≤ T)
    (hβ : β ≤ l - T) (hN4thr : β ≤ l - t → β ≤ thr) (hadm : thr ≤ v) : β ≤ v := by
  have h1 := hN4p hP
  have h2 := hN4t (by grind)
  have h3 := hN4thr (by grind)
  grind

/-- **T10c (the search's column, upper bound).** `thr = fl(ub + t)`, `β ≥ ub + T`, (N4) as
above, the column admitted `v ≤ thr`: `v ≤ β`. -/
theorem T10c_search_upper (v ub t T β thr p P f r : Rat)
    (hP : r * qabs ub ≤ P) (hN4p : r * qabs ub ≤ P → p ≤ P)
    (hT : f + P ≤ T) (hN4t : f + p ≤ T → t ≤ T)
    (hβ : ub + T ≤ β) (hN4thr : ub + t ≤ β → thr ≤ β) (hadm : v ≤ thr) : v ≤ β := by
  have h1 := hN4p hP
  have h2 := hN4t (by grind)
  have h3 := hN4thr (by grind)
  grind

/-- **T10c (the oracle's column, lower bound).** (N1) for `D = fl(l − v)`, admitted `D ≤ f₀`:
`l − v ≤ f₀′` for every `f₀′` with `f₀ ≤ f₀′·(1 − u)`, `0 ≤ f₀′`. -/
theorem T10c_oracle_lower_f0' (v l D f0 f0' u : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1)
    (hD : qabs (D - (l - v)) ≤ u * qabs (l - v)) (hadm : D ≤ f0)
    (hf0' : f0 ≤ f0' * (1 - u)) (hf0'0 : 0 ≤ f0') : l - v ≤ f0' :=
  rel_le (l - v) D f0 f0' u hu0 hu1 hD hadm hf0' hf0'0

/-- **T10c (the oracle's column, lower bound, as asked).** `0 ≤ f₀`: `l − v ≤ f₀/(1 − u)`. -/
theorem T10c_oracle_lower (v l D f0 u : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1) (hf0 : 0 ≤ f0)
    (hD : qabs (D - (l - v)) ≤ u * qabs (l - v)) (hadm : D ≤ f0) : l - v ≤ f0 / (1 - u) :=
  T10c_oracle_lower_f0' v l D f0 (f0 / (1 - u)) u hu0 hu1 hD hadm
    (by rw [div_one_sub_mul _ u hu1]; exact Rat.le_refl) (div_nonneg'' hf0 (by grind))

/-- **T10c (the oracle's column, upper bound).** (N1) for `D = fl(v − ub)`, admitted
`D ≤ f₀`, `0 ≤ f₀`: `v − ub ≤ f₀/(1 − u)`. -/
theorem T10c_oracle_upper (v ub D f0 u : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1) (hf0 : 0 ≤ f0)
    (hD : qabs (D - (v - ub)) ≤ u * qabs (v - ub)) (hadm : D ≤ f0) : v - ub ≤ f0 / (1 - u) :=
  rel_le (v - ub) D f0 (f0 / (1 - u)) u hu0 hu1 hD hadm
    (by rw [div_one_sub_mul _ u hu1]; exact Rat.le_refl) (div_nonneg'' hf0 (by grind))

/-- **T10d (the constants with `ulp = 2·u`).** For `0 ≤ u ≤ 1/2`, `r ≥ 0`, `f₀ ≥ 0`:
`u/(1 − u) ≤ 2·u`; `(1 + u)/(1 − u) ≤ 1 + 4·u`;
`2·(1 + u)·r + u/(1 − u) ≤ 2·r·(1 + 2·u) + 2·u`; `f₀·(1 + u)/(1 − u) ≤ f₀·(1 + 4·u)`;
and `2·eps + 2·η ≤ 3·η` when `2·eps ≤ η`. -/
theorem T10d_constants (u r f0 eps η : Rat) (hu0 : 0 ≤ u) (hu : u ≤ 1 / 2) (hr : 0 ≤ r)
    (hf0 : 0 ≤ f0) :
    u / (1 - u) ≤ 2 * u ∧ (1 + u) / (1 - u) ≤ 1 + 4 * u ∧
    2 * (1 + u) * r + u / (1 - u) ≤ 2 * r * (1 + 2 * u) + 2 * u ∧
    f0 * (1 + u) / (1 - u) ≤ f0 * (1 + 4 * u) ∧
    (2 * eps ≤ η → 2 * eps + 2 * η ≤ 3 * η) := by
  have hc : 0 < 1 - u := by grind
  have q1 : u / (1 - u) ≤ 2 * u := div_le_of_le_mul' hc (by
    have := Rat.mul_nonneg hu0 (show 0 ≤ 1 - 2 * u by grind); grind)
  have q2 : (1 + u) / (1 - u) ≤ 1 + 4 * u := div_le_of_le_mul' hc (by
    have := Rat.mul_nonneg hu0 (show 0 ≤ 1 - 2 * u by grind); grind)
  have q3 : f0 * (1 + u) / (1 - u) ≤ f0 * (1 + 4 * u) := div_le_of_le_mul' hc (by
    have := Rat.mul_nonneg hf0 (Rat.mul_nonneg hu0 (show 0 ≤ 1 - 2 * u by grind)); grind)
  have q4 := Rat.mul_nonneg hr hu0
  exact ⟨q1, q2, by grind, q3, fun h => by grind⟩

/-- **T10e (search, assembled).** The hypotheses of T10a, (D1) and (D2) as in `T1e_search`,
any `r′` with `2·(1 + u)·r + u/(1 − u) ≤ r′` and `r′·(1 + γ) ≤ 1`:
`act − (γ + r′·(1 + γ))·mag ≤ b + (F + 2·eps) + 2·η`. -/
theorem T10e_search (act act' mag mag' b F R slack rhs r r' u eps γ η : Rat) (hu0 : 0 ≤ u)
    (hu1 : u < 1) (hr : 0 ≤ r) (hm' : 0 ≤ mag') (heps : 0 ≤ eps) (hR0 : 0 ≤ R)
    (hR : R ≤ (1 + u) * r * mag' + eps) (hslack : slack ≤ F + R + R)
    (hrhs : qabs (rhs - (b + slack)) ≤ u * qabs (b + slack))
    (hadm : act' ≤ rhs) (habs : qabs act' ≤ mag')
    (hr' : 2 * (1 + u) * r + u / (1 - u) ≤ r') (hr'1 : r' * (1 + γ) ≤ 1) (hη : 0 ≤ η)
    (hD1 : qabs (act' - act) ≤ γ * mag + η) (hD2 : mag' ≤ (1 + γ) * (mag + η)) :
    act - (γ + r' * (1 + γ)) * mag ≤ b + (F + 2 * eps) + 2 * η := by
  have h1 := T10a_search_row b F R slack rhs act' mag' r u eps hu0 hu1 hr hm' heps hR0 hR
    hslack hrhs hadm habs
  have hq : 0 ≤ u / (1 - u) := div_nonneg'' hu0 (by grind)
  have hr'0 : 0 ≤ r' := by
    have := Rat.mul_nonneg (Rat.mul_nonneg (show (0 : Rat) ≤ 2 by decide +kernel)
      (show 0 ≤ 1 + u by grind)) hr
    grind
  have h2 := Rat.mul_le_mul_of_nonneg_right hr' hm'
  have h := T1e_search act act' mag mag' b (F + 2 * eps) 1 r' γ η hr'0 hr'1 hη
    (by grind) hD1 hD2
  simp only [Rat.mul_one] at h
  exact h

/-- **T10e (oracle, assembled).** The hypotheses of T10b with `M = max(1, mag′, |b|)`, (D1),
(D2), `0 ≤ mag′`, any `f₀′` with `f₀·(1 + u)/(1 − u) ≤ f₀′` and `f₀′·(1 + γ) ≤ 1`:
`act − (γ + f₀′·(1 + γ))·mag ≤ b + f₀′·max(1, |b|) + 2·η`. -/
theorem T10e_oracle (act act' mag mag' b D A f0 f0' u γ η : Rat) (hu0 : 0 ≤ u) (hu1 : u < 1)
    (hf0 : 0 ≤ f0) (hm' : 0 ≤ mag')
    (hD : qabs (D - (act' - b)) ≤ u * qabs (act' - b))
    (hA : A ≤ (1 + u) * f0 * max 1 (max mag' (qabs b))) (hadm : D ≤ A)
    (hf0' : f0 * (1 + u) / (1 - u) ≤ f0') (hf0'1 : f0' * (1 + γ) ≤ 1) (hη : 0 ≤ η)
    (hD1 : qabs (act' - act) ≤ γ * mag + η) (hD2 : mag' ≤ (1 + γ) * (mag + η)) :
    act - (γ + f0' * (1 + γ)) * mag ≤ b + f0' * max 1 (qabs b) + 2 * η := by
  have hM : 0 ≤ max 1 (max mag' (qabs b)) := by
    have := le_max_l 1 (max mag' (qabs b)); grind
  have h1 := T10b_oracle_row act' b D A (max 1 (max mag' (qabs b))) f0 u hu0 hu1 hf0 hM hD hA hadm
  have h2 := Rat.mul_le_mul_of_nonneg_right hf0' hM
  have hq : 0 ≤ f0 * (1 + u) / (1 - u) :=
    div_nonneg'' (Rat.mul_nonneg hf0 (by grind)) (by grind)
  exact T1e_oracle act act' mag mag' b f0' γ η (by grind) hf0'1 hη hm' (by grind) hD1 hD2

/-- **T10e (both, through T8).** Either conclusion of T10e (`0 ≤ γ`, `0 ≤ mag`) gives
`act − (γ + max(r′, f₀′)·(1 + γ))·mag ≤ b + (max(F + 2·eps, f₀′·max(1, |b|)) + 2·η)`, the
`hadm` of `T9a_row_holds` with `ρ = γ + max(r′, f₀′)·(1 + γ)` and `α` the bracket. -/
theorem T10e_both (act mag b F eps r' f0' γ η : Rat) (hγ : 0 ≤ γ) (hm : 0 ≤ mag)
    (h : act - (γ + r' * (1 + γ)) * mag ≤ b + (F + 2 * eps) + 2 * η ∨
      act - (γ + f0' * (1 + γ)) * mag ≤ b + f0' * max 1 (qabs b) + 2 * η) :
    act - (γ + max r' f0' * (1 + γ)) * mag ≤
      b + (max (F + 2 * eps) (f0' * max 1 (qabs b)) + 2 * η) := by
  rcases h with h | h
  · have h' := T8_search act mag b (F + 2 * eps) 1 r' f0' γ η hγ hm (by grind)
    simp only [Rat.mul_one] at h'
    exact h'
  · have h' := T8_oracle act mag b (F + 2 * eps) 1 r' f0' γ η hγ hm h
    simp only [Rat.mul_one] at h'
    exact h'

/-- **T10f (the examples).** `f₀` = the double nearest `10⁻⁹` = `0x1.12e0be826d695p-30` =
`4835703278458517/2⁸²` (checked with Python's `Fraction(1e-9)`), `u = 2⁻⁵³`.
(i) `f₀·(1 + u)/(1 − u) − f₀ > 2⁻⁸²`: the computed oracle rule can pass `f₀` by more than one
unit in the last place of `f₀`; (ii) with `r = 10000·2⁻⁵²`: `2·(1 + u)·r + u/(1 − u) < f₀`, so
`max(r′, f₀′)` is the oracle's term for these constants. -/
theorem T10f_examples :
    let f0 : Rat := 4835703278458517 / 4835703278458516698824704
    let u : Rat := 1 / 9007199254740992
    let r : Rat := 10000 / 4503599627370496
    f0 * (1 + u) / (1 - u) - f0 > 1 / 4835703278458516698824704 ∧
    2 * (1 + u) * r + u / (1 - u) < f0 := by
  decide +kernel

end KnapsackTolerance

#print axioms KnapsackTolerance.T1a_search
#print axioms KnapsackTolerance.T1b_oracle
#print axioms KnapsackTolerance.T1c_larger
#print axioms KnapsackTolerance.T1d_exact
#print axioms KnapsackTolerance.T2a_binary_pos
#print axioms KnapsackTolerance.T2b_binary_neg
#print axioms KnapsackTolerance.T2c_sub_pos
#print axioms KnapsackTolerance.T2d_sub_neg
#print axioms KnapsackTolerance.T3_admitted_row
#print axioms KnapsackTolerance.T4_cover_admitted
#print axioms KnapsackTolerance.T4_cover_admitted_C
#print axioms KnapsackTolerance.T4_code_form
#print axioms KnapsackTolerance.T5_lower_side
#print axioms KnapsackTolerance.T6_examples
#print axioms KnapsackTolerance.T7_when_lost
#print axioms KnapsackTolerance.T7_whole_data
#print axioms KnapsackTolerance.T1e_search
#print axioms KnapsackTolerance.T1e_oracle
#print axioms KnapsackTolerance.T8_search
#print axioms KnapsackTolerance.T8_oracle
#print axioms KnapsackTolerance.T9a_row_holds
#print axioms KnapsackTolerance.T9b_cover_hypothesis
#print axioms KnapsackTolerance.T9_cover_with_K
#print axioms KnapsackTolerance.T9c_examples
#print axioms KnapsackTolerance.T10a_search_row_nu
#print axioms KnapsackTolerance.T10a_search_row
#print axioms KnapsackTolerance.T10b_oracle_row_f0'
#print axioms KnapsackTolerance.T10b_oracle_row
#print axioms KnapsackTolerance.T10c_search_lower
#print axioms KnapsackTolerance.T10c_search_upper
#print axioms KnapsackTolerance.T10c_oracle_lower_f0'
#print axioms KnapsackTolerance.T10c_oracle_lower
#print axioms KnapsackTolerance.T10c_oracle_upper
#print axioms KnapsackTolerance.T10d_constants
#print axioms KnapsackTolerance.T10e_search
#print axioms KnapsackTolerance.T10e_oracle
#print axioms KnapsackTolerance.T10e_both
#print axioms KnapsackTolerance.T10f_examples

namespace KnapsackTolerance

theorem max3_cases (m q : Rat) : max 1 (max m q) = max 1 q ∨ max 1 (max m q) = m := by
  rw [Rat.max_def, Rat.max_def, Rat.max_def]
  split <;> (try split) <;> (try split) <;> grind

theorem S1_oracle_split (act act' mag mag' b f0' γ η : Rat) (hf0 : 0 ≤ f0') (hf1 : f0' * (1 + γ) ≤ 1)
    (hη : 0 ≤ η)
    (hO : act' - b ≤ f0' * max 1 (max mag' (qabs b)))
    (hD1 : qabs (act' - act) ≤ γ * mag + η) (hD2 : mag' ≤ (1 + γ) * (mag + η)) :
    act - γ * mag ≤ b + (f0' * max 1 (qabs b) + η) ∨
    act - (γ + f0' * (1 + γ)) * mag ≤ b + 2 * η := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hD1
  rcases max3_cases mag' (qabs b) with h | h
  · left; rw [h] at hO; grind
  · right
    rw [h] at hO
    have h2 := Rat.mul_le_mul_of_nonneg_left hD2 hf0
    have h3 := Rat.mul_le_mul_of_nonneg_right hf1 hη
    grind

theorem S2_row_holds (ts : List Term) (ρ1 ρ2 b α1 α2 K : Rat) (h1 : 0 ≤ ρ1) (h2 : 0 ≤ ρ2)
    (h1' : ρ1 < 1) (h2' : ρ2 < 1) (hok : ∀ t ∈ ts, t.OK)
    (hadm : act ts - ρ1 * mag ts ≤ b + α1 ∨ act ts - ρ2 * mag ts ≤ b + α2)
    (hK1 : capAdm ρ1 b α1 ts ≤ (1 - ρ1) * K) (hK2 : capAdm ρ2 b α2 ts ≤ (1 - ρ2) * K) :
    lsum ts (fun t => knapW t * xhat t) ≤ K := by
  rcases hadm with h | h
  · exact T9a_row_holds ts ρ1 ρ1 b α1 K h1 Rat.le_refl h1' hok h hK1
  · exact T9a_row_holds ts ρ2 ρ2 b α2 K h2 Rat.le_refl h2' hok h hK2

end KnapsackTolerance
#print axioms KnapsackTolerance.S1_oracle_split
#print axioms KnapsackTolerance.S2_row_holds
