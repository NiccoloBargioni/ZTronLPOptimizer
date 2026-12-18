/-
  GomoryBasicLogicals.lean — exact-arithmetic proof of the claims behind zeroing, in the
  multiplier ρ of a tableau row, the components of rows whose logical is basic (and is not
  the row's own basic column).

  What it proves (core Lean 4 only, no Mathlib, no `sorry`):
  * B1 — zeroing one component ρ_i is the elimination step `rhoStep ρ i (ρ i)` (q = ρ_i):
         component i becomes 0, the others stay, the logical of row i gets coefficient 0,
         and every structural entry moves by −ρ_i·a_ij.
  * B2 — zeroing a set S of components (`zeroOn ρ S`): the logicals in S get 0, the others
         keep their coefficient, the entries become α_j(ρ) − Σ_{i∈S} ρ_i·a_ij; with S a single
         row, `zeroOn` is `rhoStep ρ i (ρ i)`.
  * B3 — the row of the zeroed multiplier is an identity (W1 at `zeroOn ρ S`), also written
         with the logical sum over the rows outside S only.
  * B4 — in an exact tableau row (ρᵀB = e_rᵀ), every row whose logical is basic at a position
         p ≠ r already has ρ_i = 0, so zeroing changes nothing; the row's own basic logical
         has ρ_i = −1 (hence p ≠ r is needed).
  * B5 — the entries move by at most Σ_{i∈S} |ρ_i|·|a_ij|; a column with no entry in the
         zeroed rows keeps its entry exactly.
  * B6 — a concrete 2×2 instance, so the statements are not vacuous.

  The section "Copied from GomoryWholeRow.lean" is copied verbatim from
  `verification/lean/GomoryWholeRow.lean` (the source line ranges are given at each block).
-/

namespace GomoryBasicLogicals

/-! # Copied from GomoryWholeRow.lean (verbatim) -/

-- Copied verbatim from GomoryWholeRow.lean, lines 90–124.
/-! ## Absolute value -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind
theorem le_qabs (x : Rat) : x ≤ qabs x := by unfold qabs; split <;> grind
theorem neg_le_qabs (x : Rat) : -x ≤ qabs x := by unfold qabs; split <;> grind
theorem qabs_of_nonneg {x : Rat} (h : 0 ≤ x) : qabs x = x := by unfold qabs; split <;> grind
theorem qabs_of_nonpos {x : Rat} (h : x ≤ 0) : qabs x = -x := by unfold qabs; split <;> grind
theorem qabs_le_of {x V : Rat} (h1 : -V ≤ x) (h2 : x ≤ V) : qabs x ≤ V := by
  unfold qabs; split <;> grind
theorem qabs_le_elim {x V : Rat} (h : qabs x ≤ V) : -V ≤ x ∧ x ≤ V := by
  unfold qabs at h; split at h <;> grind
theorem qabs_sub_comm (x y : Rat) : qabs (x - y) = qabs (y - x) := by
  unfold qabs; split <;> split <;> grind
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
theorem qabs_pos_of_ne {x : Rat} (h : x ≠ 0) : 0 < qabs x := by unfold qabs; split <;> grind

-- Copied verbatim from GomoryWholeRow.lean, lines 171–298.
/-! ## Finite sums over `Fin n` (helpers copied from `DualPhaseOne.lean`) -/

/-- `sumN n f` is `f 0 + … + f (n-1)`. -/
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

theorem sumN_neg (n : Nat) (f : Fin n → Rat) : sumN n (fun j => -f j) = -sumN n f := by
  have h := sumN_mul n (-1) f
  have e : (fun j => (-1) * f j) = (fun j => -f j) := by funext j; grind
  rw [e] at h; rw [h]; grind

theorem sumN_sub (n : Nat) (f g : Fin n → Rat) :
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  have h := sumN_add n f (fun j => -g j)
  have e : (fun j => f j + -g j) = (fun j => f j - g j) := by funext j; grind
  rw [e] at h; rw [h, sumN_neg]; grind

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

theorem qabs_sumN_le : ∀ (n : Nat) (f : Fin n → Rat),
    qabs (sumN n f) ≤ sumN n (fun j => qabs (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp only [sumN]; unfold qabs; grind
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := qabs_add_le (sumN n (fun i => f i.castSucc)) (f (Fin.last n))
    grind

/-- The exchange of sums: `Σ_i r_i·(Σ_j A_ij·x_j) = Σ_j (Σ_i A_ij·r_i)·x_j`. -/
theorem sumN_exchange : ∀ (m n : Nat) (A : Fin m → Fin n → Rat) (r : Fin m → Rat)
    (x : Fin n → Rat),
    sumN m (fun i => r i * sumN n (fun j => A i j * x j)) =
    sumN n (fun j => sumN m (fun i => A i j * r i) * x j) := by
  intro m
  induction m with
  | zero =>
    intro n A r x
    have h := sumN_mul n 0 x
    simp only [sumN]
    grind
  | succ m ih =>
    intro n A r x
    have h := ih n (fun i => A i.castSucc) (fun i => r i.castSucc) x
    simp only [sumN]
    rw [h]
    have e : (fun j => (sumN m (fun i => A i.castSucc j * r i.castSucc) +
        A (Fin.last m) j * r (Fin.last m)) * x j) =
        (fun j => sumN m (fun i => A i.castSucc j * r i.castSucc) * x j +
          r (Fin.last m) * (A (Fin.last m) j * x j)) := by
      funext j; grind
    rw [e, sumN_add, sumN_mul]

/-- A sum with one nonzero term. -/
theorem sumN_single : ∀ (m : Nat) (i0 : Fin m) (g : Fin m → Rat),
    sumN m (fun i => if i = i0 then g i else 0) = g i0 := by
  intro m
  induction m with
  | zero => intro i0; exact i0.elim0
  | succ m ih =>
    intro i0 g
    simp only [sumN]
    by_cases hl : i0 = Fin.last m
    · subst hl
      have e : (fun i : Fin m => if i.castSucc = Fin.last m then g i.castSucc else 0) =
          (fun _ => 0) := by
        funext i
        have : i.castSucc ≠ Fin.last m := by
          intro h; have := congrArg Fin.val h; simp at this; omega
        simp [this]
      rw [e, sumN_zero]; simp; grind
    · have hlt : i0.val < m := by
        have := i0.isLt
        have : i0.val ≠ m := fun h => hl (Fin.ext (by simp [h]))
        omega
      let j0 : Fin m := ⟨i0.val, hlt⟩
      have hj : i0 = j0.castSucc := Fin.ext rfl
      have e : (fun i : Fin m => if i.castSucc = i0 then g i.castSucc else 0) =
          (fun i => if i = j0 then g j0.castSucc else 0) := by
        funext i
        by_cases h : i = j0
        · subst h; simp [hj]
        · have : i.castSucc ≠ i0 := by
            rw [hj]; intro h'; exact h (Fin.castSucc_inj.mp h')
          simp [this, h]
      rw [e, ih j0 (fun _ => g j0.castSucc)]
      have : ¬ Fin.last m = i0 := fun h => hl h.symm
      grind

-- Copied verbatim from GomoryWholeRow.lean, lines 300–329.
/-! ## W1, W1b: the row of any multiplier -/

/-- `act A x i = s_i = Σ_j a_ij·x_j`, the activity of row `i`. -/
def act {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat) (i : Fin m) : Rat :=
  sumN n (fun j => A i j * x j)

/-- `alpha A ρ j = α_j = Σ_i ρ_i·a_ij`, the entry of structural column `j`. -/
def alpha {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (j : Fin n) : Rat :=
  sumN m (fun i => ρ i * A i j)

theorem rho_act {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (x : Fin n → Rat) :
    sumN m (fun i => ρ i * act A x i) = sumN n (fun j => alpha A ρ j * x j) := by
  unfold act alpha
  rw [sumN_exchange]
  have e : (fun j => sumN m (fun i => A i j * ρ i) * x j) =
      (fun j => sumN m (fun i => ρ i * A i j) * x j) := by
    funext j
    have e2 : (fun i => A i j * ρ i) = (fun i => ρ i * A i j) := by funext i; grind
    rw [e2]
  rw [e]

/-- **W1.** For any `ρ` and any `x`: `Σ_j α_j·x_j + Σ_i (−ρ_i)·s_i = 0`. -/
theorem W1_row_identity {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (x : Fin n → Rat) :
    sumN n (fun j => alpha A ρ j * x j) + sumN m (fun i => (-ρ i) * act A x i) = 0 := by
  have h := rho_act A ρ x
  have e : (fun i => (-ρ i) * act A x i) = (fun i => -(ρ i * act A x i)) := by
    funext i; grind
  rw [e, sumN_neg, h]; grind


-- Copied verbatim from GomoryWholeRow.lean, lines 343–369.
/-! ## W3, W3b: elimination of a column -/

/-- `ρ′ = ρ − q·e_i`: only component `i` changes. -/
def rhoStep {m : Nat} (ρ : Fin m → Rat) (i : Fin m) (q : Rat) : Fin m → Rat :=
  fun i' => if i' = i then ρ i' - q else ρ i'

/-- The coefficient of the logical of row `i'` in the row of `ρ`: `−ρ_i'`. -/
def logical {m : Nat} (ρ : Fin m → Rat) (i' : Fin m) : Rat := -ρ i'

/-- **W3 (entries).** `α_j(ρ′) = α_j(ρ) − q·a_ij` for every `j`. -/
theorem W3_entries {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (i : Fin m)
    (q : Rat) (j : Fin n) : alpha A (rhoStep ρ i q) j = alpha A ρ j - q * A i j := by
  unfold alpha rhoStep
  have e : (fun i' => (if i' = i then ρ i' - q else ρ i') * A i' j) =
      (fun i' => ρ i' * A i' j - (if i' = i then q * A i' j else 0)) := by
    funext i'; by_cases h : i' = i <;> simp [h] <;> grind
  rw [e, sumN_sub, sumN_single]

/-- **W3 (logical of row `i`).** Its coefficient becomes `−ρ_i + q`. -/
theorem W3_logical_row {m : Nat} (ρ : Fin m → Rat) (i : Fin m) (q : Rat) :
    logical (rhoStep ρ i q) i = -ρ i + q := by
  unfold logical rhoStep; simp; grind

/-- **W3 (other logicals).** No other logical changes. -/
theorem W3_logical_other {m : Nat} (ρ : Fin m → Rat) (i i' : Fin m) (q : Rat) (h : i' ≠ i) :
    logical (rhoStep ρ i q) i' = logical ρ i' := by
  unfold logical rhoStep; simp [h]

/-! # End of the copied section -/

/-! # New definitions and theorems -/

/-- Zero the components of `ρ` on the rows in `S`. -/
def zeroOn {m : Nat} (ρ : Fin m → Rat) (S : Fin m → Bool) : Fin m → Rat :=
  fun i => if S i then 0 else ρ i

/-- The entry of a column of `[A −I]` in the row of `ρ`: `inl j` structural, `inr i` the
logical of row `i`. -/
def entry {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) :
    Sum (Fin n) (Fin m) → Rat
  | Sum.inl j => alpha A ρ j
  | Sum.inr i => logical ρ i

/-! ## B1: zeroing one component is an elimination step with `q = ρ_i` -/

theorem B1_component {m : Nat} (ρ : Fin m → Rat) (i : Fin m) :
    rhoStep ρ i (ρ i) i = 0 := by
  unfold rhoStep; simp; grind

theorem B1_component_other {m : Nat} (ρ : Fin m → Rat) (i i' : Fin m) (h : i' ≠ i) :
    rhoStep ρ i (ρ i) i' = ρ i' := by
  unfold rhoStep; simp [h]

theorem B1_logical {m : Nat} (ρ : Fin m → Rat) (i : Fin m) :
    logical (rhoStep ρ i (ρ i)) i = 0 := by
  rw [W3_logical_row]; grind

theorem B1_entries {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (i : Fin m)
    (j : Fin n) : alpha A (rhoStep ρ i (ρ i)) j = alpha A ρ j - ρ i * A i j :=
  W3_entries A ρ i (ρ i) j

/-! ## B2: zeroing a set of components -/

theorem B2_logical_in {m : Nat} (ρ : Fin m → Rat) (S : Fin m → Bool) (i : Fin m)
    (h : S i = true) : logical (zeroOn ρ S) i = 0 := by
  unfold logical zeroOn; simp [h]

theorem B2_logical_out {m : Nat} (ρ : Fin m → Rat) (S : Fin m → Bool) (i : Fin m)
    (h : S i = false) : logical (zeroOn ρ S) i = logical ρ i := by
  unfold logical zeroOn; simp [h]

theorem B2_entries {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (S : Fin m → Bool) (j : Fin n) :
    alpha A (zeroOn ρ S) j =
      alpha A ρ j - sumN m (fun i => if S i then ρ i * A i j else 0) := by
  unfold alpha zeroOn
  have e : (fun i => (if S i then 0 else ρ i) * A i j) =
      (fun i => ρ i * A i j - (if S i then ρ i * A i j else 0)) := by
    funext i; cases S i <;> simp <;> grind
  rw [e, sumN_sub]

theorem B2_single {m : Nat} (ρ : Fin m → Rat) (i : Fin m) :
    zeroOn ρ (fun i' => decide (i' = i)) = rhoStep ρ i (ρ i) := by
  funext i'
  unfold zeroOn rhoStep
  by_cases h : i' = i
  · subst h; simp; grind
  · simp [h]

/-! ## B3: the zeroed multiplier's row is an identity -/

theorem B3_row_identity {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (S : Fin m → Bool) (x : Fin n → Rat) :
    sumN n (fun j => alpha A (zeroOn ρ S) j * x j) +
      sumN m (fun i => (-(zeroOn ρ S) i) * act A x i) = 0 :=
  W1_row_identity A (zeroOn ρ S) x

theorem B3_without_the_zeroed_logicals {m n : Nat} (A : Fin m → Fin n → Rat)
    (ρ : Fin m → Rat) (S : Fin m → Bool) (x : Fin n → Rat) :
    sumN n (fun j => alpha A (zeroOn ρ S) j * x j) +
      sumN m (fun i => if S i then 0 else (-ρ i) * act A x i) = 0 := by
  have e : (fun i => if S i then 0 else (-ρ i) * act A x i) =
      (fun i => (-(zeroOn ρ S) i) * act A x i) := by
    funext i; unfold zeroOn; cases S i <;> simp
  rw [e]
  exact B3_row_identity A ρ S x

/-! ## B4: in an exact tableau row nothing is zeroed -/

theorem B4_basic_logical_multiplier {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (col : Fin m → Sum (Fin n) (Fin m)) (r : Fin m)
    (hexact : ∀ p, entry A ρ (col p) = if p = r then 1 else 0)
    (p i : Fin m) (hp : p ≠ r) (hcol : col p = Sum.inr i) : ρ i = 0 := by
  have h := hexact p
  rw [hcol] at h
  simp [entry, logical, hp] at h
  grind

theorem B4_zeroing_changes_nothing {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (col : Fin m → Sum (Fin n) (Fin m)) (r : Fin m)
    (hexact : ∀ p, entry A ρ (col p) = if p = r then 1 else 0)
    (S : Fin m → Bool) (hS : ∀ i, S i = true → ∃ p, p ≠ r ∧ col p = Sum.inr i) :
    zeroOn ρ S = ρ := by
  funext i
  unfold zeroOn
  cases h : S i
  · simp
  · obtain ⟨p, hp, hc⟩ := hS i h
    simp
    exact (B4_basic_logical_multiplier A ρ col r hexact p i hp hc).symm

theorem B4_own_logical_is_not_zero {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (col : Fin m → Sum (Fin n) (Fin m)) (r : Fin m)
    (hexact : ∀ p, entry A ρ (col p) = if p = r then 1 else 0)
    (i : Fin m) (hcol : col r = Sum.inr i) : ρ i = -1 := by
  have h := hexact r
  rw [hcol] at h
  simp [entry, logical] at h
  grind

/-! ## B5: how far the entries move -/

theorem B5_entries_move {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (S : Fin m → Bool) (j : Fin n) :
    qabs (alpha A (zeroOn ρ S) j - alpha A ρ j) ≤
      sumN m (fun i => if S i then qabs (ρ i) * qabs (A i j) else 0) := by
  rw [B2_entries]
  have e : alpha A ρ j - sumN m (fun i => if S i then ρ i * A i j else 0) - alpha A ρ j =
      -sumN m (fun i => if S i then ρ i * A i j else 0) := by grind
  rw [e, qabs_neg]
  refine Rat.le_trans (qabs_sumN_le m _) (sumN_le m _ _ ?_)
  intro i
  cases S i
  · simp only [Bool.false_eq_true, ite_false]
    rw [qabs_of_nonneg (Rat.le_refl)]; exact Rat.le_refl
  · simp only [ite_true]
    rw [qabs_mul]; exact Rat.le_refl

theorem B5_untouched_column {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (S : Fin m → Bool) (j : Fin n) (h : ∀ i, S i = true → A i j = 0) :
    alpha A (zeroOn ρ S) j = alpha A ρ j := by
  rw [B2_entries]
  have e : (fun i => if S i then ρ i * A i j else 0) = (fun _ => 0) := by
    funext i
    cases hs : S i
    · simp
    · simp [h i hs]
  rw [e, sumN_zero]; grind

/-! ## B6: a concrete 2×2 instance -/

/-- `A = [[1, 2], [3, 4]]`. -/
def exA : Fin 2 → Fin 2 → Rat
  | ⟨0, _⟩, ⟨0, _⟩ => 1
  | ⟨0, _⟩, ⟨1, _⟩ => 2
  | ⟨1, _⟩, ⟨0, _⟩ => 3
  | ⟨1, _⟩, ⟨1, _⟩ => 4

/-- `ρ = (5, 1/7)`. -/
def exRho : Fin 2 → Rat
  | ⟨0, _⟩ => 5
  | ⟨1, _⟩ => 1 / 7

/-- `S = {row 1}`. -/
def exS : Fin 2 → Bool := fun i => decide (i = 1)

theorem B6_entry0 : alpha exA (zeroOn exRho exS) 0 = 5 := by
  simp [alpha, sumN, zeroOn, exS, exA, exRho, Fin.last, Fin.castSucc]; grind
theorem B6_entry1 : alpha exA (zeroOn exRho exS) 1 = 10 := by
  simp [alpha, sumN, zeroOn, exS, exA, exRho, Fin.last, Fin.castSucc]; grind
theorem B6_logical1 : logical (zeroOn exRho exS) 1 = 0 := by
  simp [logical, zeroOn, exS]

/-! ## Axioms used -/

#print axioms B1_component
#print axioms B1_component_other
#print axioms B1_logical
#print axioms B1_entries
#print axioms B2_logical_in
#print axioms B2_logical_out
#print axioms B2_entries
#print axioms B2_single
#print axioms B3_row_identity
#print axioms B3_without_the_zeroed_logicals
#print axioms B4_basic_logical_multiplier
#print axioms B4_zeroing_changes_nothing
#print axioms B4_own_logical_is_not_zero
#print axioms B5_entries_move
#print axioms B5_untouched_column
#print axioms B6_entry0
#print axioms B6_entry1
#print axioms B6_logical1

end GomoryBasicLogicals
