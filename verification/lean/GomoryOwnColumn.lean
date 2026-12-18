/-
  GomoryOwnColumn.lean — exact-arithmetic claims behind the repair "scale the tableau row so
  that its own column has exactly 1": for a basic integer column `j`, the code uses the row of
  the multiplier `ρ′ = ρ / α_j` instead of the row of the computed `ρ`, whose own entry
  `α_j = Σ_i ρ_i·a_ij` is only near 1 (`1 − 2⁻⁵⁴` or the like).  An integer column without a
  bound can be left out of a Gomory cut only when its coefficient is exactly an integer; the
  own entry of the row of `ρ′` is exactly 1.

  Self-contained (Lean here compiles single files).  The section "Copied from
  GomoryWholeRow.lean" restates, VERBATIM (definitions and proofs), what is needed of that
  file: `qabs` and its lemmas, the division helpers, `sumN` and its lemmas, `act`, `alpha`,
  `rho_act`, `W1_row_identity`, `W1b_computed_entries`, `logical`.  Everything after it is new.
  Everything is over `Rat` (and `Int`/`Nat` where integrality is meant).  Core Lean only (no
  Mathlib).  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Check with:  lean GomoryOwnColumn.lean

  What is modelled.
  * The row of any multiplier, as in `GomoryWholeRow.lean`: `A : Fin m → Fin n → Rat`,
    `ρ : Fin m → Rat`, `alpha A ρ k = α_k = Σ_i ρ_i·a_ik`, `act A x i = s_i`, the logical of
    row `i` with coefficient `logical ρ i = −ρ_i`.  `scaleRho ρ c = fun i => ρ i / c`.
  * The code's data per column `k`: `A_k` (the rational value of a pair of doubles) with
    `|α_k − A_k| ≤ e_k`; a stored quotient `C_k` (ANY rational); a measured residual `R̂_k`
    with `|A_k − C_k·A_j − R̂_k| ≤ r_k`; a stated bound `E_k`.  Per row `i`: the logical's
    exact entry `−ρ_i` (so `e = 0`, `A = −ρ_i`), a stored quotient `B_i`, a bound `D_i`.  A
    certified `0 < L ≤ |A_j| − e_j`.  `n3Bound` is `(e_k + |A_k − C·A_j| + |C|·e_j) / L`,
    `n3Measured` is `(e_k + |R̂| + r + |C|·e_j) / L`.
  * N5: the red test's instance, one row `3·x0 + x1 = 15/2`, `x0` an integer without a bound,
    `0 ≤ x1 ≤ 10`, `ρ` = the double nearest 1/3 = `6004799503160661 / 2^54`.

  What is ASSUMED about doubles.  Nothing is proved about floating point: every rounded result
  (`A_k`, `C_k`, `R̂_k`, `B_i`, the bounds) is an arbitrary rational given as data and enters
  only through a stated bound (`|α_k − A_k| ≤ e_k`, `|A_k − C_k·A_j − R̂_k| ≤ r_k`,
  `L ≤ |A_j| − e_j`, `E_k ≥ …`).  That the Swift code's error-free operations and upward
  roundings deliver those bounds is assumed, not modelled.  That `6004799503160661 / 2^54` is
  the double nearest 1/3 (`0x1.5555555555555p-2`) is taken as given; Lean checks the rational
  facts stated about it.

  Downstream.  N4's conclusion — a multiplier `ρ′` whose row is an identity (W1 shape) and
  whose entries are known within errors, `|α_k(ρ′) − C_k| ≤ E_k`, `|logical ρ′ i − B_i| ≤ D_i`
  — is exactly the hypothesis shape of `GomoryWholeRow.lean`'s theorems about "the row of any
  ρ with entries known within an error": `W1b_computed_entries` (copied here and used in
  `N4_computed_row`), `W3b_entries` / `W3b_computed_quotient` (elimination steps from `ρ′`),
  `W7_rhs_error` (the right-hand side from the scaled entries), `W2`/`W2b` (the shift, with
  the own column `j` among the integer columns `z`: its coefficient 1 is an integer),
  `W5_whole_row_cut`, `W6c_computed_cut`, `W11_*`; and `GomoryBasicLogicals.lean` (B1–B5:
  N2 shows that a component zeroed before the scaling stays 0 after it, and a column with
  entry 0 keeps entry 0).  No downstream theorem needs a new proof.

  Outcome.
  * PROVED AS ASKED: N1_scaled_entries (no hypothesis on `c`: `c = 0` gives 0 = 0),
    N1_scaled_logical, N1_scaled_row_identity, N2_own_entry_is_one, N2_zero_stays_zero,
    N3_entry_bound, N3_measured, N3_weaker_bound_is_valid, N3_own_entry_nonzero,
    N3_unit_is_noop, N4_scaled_row_with_bounds, N5_own_entry, N5_scaled_multiplier,
    N5_cut_holds, N5_cut_is_tight, N5_no_double_has_an_integer_own_entry.
    None is false as stated; none was weakened.
  * ADDITIONS (each proved):
    - `N4_own_column_exempt` (a strengthening of N4): the N3 bound is needed only for
      `k ≠ j`; for the own column any `C_j` with `|1 − C_j| ≤ E_j` will do.  NOTE: N4 as
      asked demands `E_j ≥ n3Bound` at `k = j`, which is `(e_j + |A_j − C_j·A_j| + |C_j|·e_j)/L`
      = `2·e_j / L` for `C_j = 1` — NOT 0.  A code that stores `C_j = 1` with `E_j = 0` (as it
      should) is covered by `N4_own_column_exempt`, not by N4 as worded.
    - `N4_measured`: N4 with the measured residuals and the measured bounds (`n3Measured`).
    - `N4_computed_row`: from N4's conclusions, `|Σ_k C_k·x_k + Σ_i B_i·s_i| ≤
      Σ_k E_k·|x_k| + Σ_i D_i·|s_i|` (W1b with the logicals included).
    - `N2_zero_column_scaled`: a column with entry 0 has entry 0 in the scaled row.
    - `N3_unit_scaling_is_identity`: `α_j = 1` exactly ⇒ `ρ / α_j = ρ`.
    - `N3_note_denominator_must_be_L`: dividing by `|A_j|` instead of `L` is FALSE: `α_k =
      A_k = 1`, `e_k = 0`, `α_j = 1/2`, `A_j = 1`, `e_j = 1/2`, `C = 1`: the error is 1, the
      bound over `|A_j|` is 1/2; over `L = |A_j| − e_j = 1/2` it is 1 (tight).
    - `N5_scaled_row` (the scaled instance row is an identity), `N5_no_dyadic_third`
      (`3·(p / 2^k) ≠ 1` over `Rat`: no double `ρ` has own entry exactly 1 here).
  * NOTES for the code's author (no theorem is false; these are conditions of use):
    - `L` must come from `|A_j| − e_j` (a certified lower bound of `|α_j|`); it exists only
      when `e_j < |A_j|`.  Without it the scaling is not covered (N3_own_entry_nonzero is what
      makes `α_j ≠ 0`; N1 at `c = 0` gives the zero row, a trivial identity).
    - Every entry's error grows: `e_k` becomes `e_k / L` plus `(|R̂_k| + r_k + |C_k|·e_j) / L`;
      a column with exact entry 0 and `e_k > 0` keeps a bound `e_k / L`, not 0.
    - The logicals must be scaled too (`B_i ≈ −ρ_i / α_j`, bound `D_i`); keeping `−ρ_i` with
      the scaled structural entries is not the row of any multiplier.  The right-hand side must
      be taken from the scaled entries (W7 with `C_k`, `E_k`).
    - Only the own column becomes exactly 1; another integer column without a bound still
      cannot be left out unless its own coefficient is exactly an integer.

  Map: theorem → what it says.
  * N1 `N1_scaled_entries` — `α_k(ρ / c) = α_k(ρ) / c`; `N1_scaled_logical` — `−ρ_i / c`;
       `N1_scaled_row_identity` — `Σ_k (α_k / c)·x_k + Σ_i (−ρ_i / c)·s_i = 0`.
  * N2 `N2_own_entry_is_one` — `α_j ≠ 0` ⇒ `α_j(ρ / α_j) = 1`; `N2_zero_stays_zero` —
       `ρ_i = 0 ⇒ ρ_i / c = 0` and `α_k = 0 ⇒ α_k / c = 0`.
  * N3 `N3_own_entry_nonzero` — `α_j ≠ 0 ∧ L ≤ |α_j|`; `N3_entry_bound` — `|α_k/α_j − C| ≤
       n3Bound`; `N3_measured` — `≤ n3Measured`; `N3_weaker_bound_is_valid` — any `E ≥`
       it; `N3_unit_is_noop` — `A_j = 1, e_j = 0, C = A_k, L = 1` ⇒ the bound is `e_k`.
  * N4 `N4_scaled_row_with_bounds` — (i)–(v) for `ρ′ = ρ / α_j`.
  * N5 `N5_own_entry` — `3·ρ = 1 − 1/2^54`; `N5_scaled_multiplier` — `ρ/(3ρ) = 1/3`, scaled
       entries `1`, `1/3`, logical `−1/3`; `N5_cut_holds` — `(2/3)·x1 ≥ 1` on every feasible
       point with `x0` integer; `N5_cut_is_tight` — `(2, 3/2)` gives equality, the LP point
       `(5/2, 0)` violates by 1; `N5_no_double_has_an_integer_own_entry` — `3·p ≠ 2^k`.
-/

namespace GomoryOwnColumn

/-! # Copied from GomoryWholeRow.lean (verbatim) -/

-- Copied verbatim from GomoryWholeRow.lean, lines 90–169.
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

/-! ## Division -/

theorem div_nonneg' {a c : Rat} (ha : 0 ≤ a) (hc : 0 < c) : 0 ≤ a / c := by
  rw [Rat.div_def]; exact Rat.mul_nonneg ha (Rat.le_of_lt (Rat.inv_pos.mpr hc))

theorem div_mul_cancel' {a c : Rat} (hc : 0 < c) : a / c * c = a :=
  Rat.div_mul_cancel (by grind)

/-- `y·c ≤ x` and `c > 0` give `y ≤ x / c`. -/
theorem le_div_of_mul_le {x y c : Rat} (hc : 0 < c) (h : y * c ≤ x) : y ≤ x / c := by
  have h1 := div_mul_cancel' (a := x) hc
  by_cases hy : y ≤ x / c
  · exact hy
  · have := Rat.mul_lt_mul_of_pos_left (show x / c < y by grind) hc
    grind

/-- `x ≤ y·c` and `c > 0` give `x / c ≤ y`. -/
theorem div_le_of_le_mul {x y c : Rat} (hc : 0 < c) (h : x ≤ y * c) : x / c ≤ y := by
  have h1 := div_mul_cancel' (a := x) hc
  by_cases hy : x / c ≤ y
  · exact hy
  · have := Rat.mul_lt_mul_of_pos_left (show y < x / c by grind) hc
    grind

theorem div_le_div_right {a b c : Rat} (hc : 0 < c) (h : a ≤ b) : a / c ≤ b / c :=
  le_div_of_mul_le hc (by rw [div_mul_cancel' hc]; exact h)

/-- A larger denominator gives a smaller quotient of a nonnegative number. -/
theorem div_le_div_den {a m c : Rat} (ha : 0 ≤ a) (hm : 0 < m) (hmc : m ≤ c) :
    a / c ≤ a / m := by
  have hc : 0 < c := by grind
  apply le_div_of_mul_le hm
  have h1 := Rat.mul_le_mul_of_nonneg_left hmc (div_nonneg' ha hc)
  rw [div_mul_cancel' hc] at h1
  exact h1

theorem div_add' (a b c : Rat) : (a + b) / c = a / c + b / c := by
  simp only [Rat.div_def]; grind
theorem neg_div' (a c : Rat) : (-a) / c = -(a / c) := by
  simp only [Rat.div_def]; grind
theorem zero_div' (c : Rat) : 0 / c = 0 := by
  simp only [Rat.div_def]; grind
theorem div_mul_comm' (a t c : Rat) : a / c * t = (a * t) / c := by
  simp only [Rat.div_def]; grind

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

-- Copied verbatim from GomoryWholeRow.lean, lines 300–341.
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

/-- **W1b.** With `|α_j − α̂_j| ≤ e_j` for every `j`:
`|Σ_j α̂_j·x_j − Σ_i ρ_i·s_i| ≤ Σ_j e_j·|x_j|`. -/
theorem W1b_computed_entries {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (x ahat e : Fin n → Rat) (he : ∀ j, qabs (alpha A ρ j - ahat j) ≤ e j) :
    qabs (sumN n (fun j => ahat j * x j) - sumN m (fun i => ρ i * act A x i))
      ≤ sumN n (fun j => e j * qabs (x j)) := by
  rw [rho_act, ← sumN_sub]
  refine Rat.le_trans (qabs_sumN_le n _) (sumN_le n _ _ ?_)
  intro j
  have e1 : ahat j * x j - alpha A ρ j * x j = (ahat j - alpha A ρ j) * x j := by grind
  rw [e1, qabs_mul, qabs_sub_comm]
  exact Rat.mul_le_mul_of_nonneg_right (he j) (qabs_nonneg _)

-- Copied verbatim from GomoryWholeRow.lean, lines 349–350.
/-- The coefficient of the logical of row `i'` in the row of `ρ`: `−ρ_i'`. -/
def logical {m : Nat} (ρ : Fin m → Rat) (i' : Fin m) : Rat := -ρ i'

/-! # End of the copied section -/

/-! # New definitions and theorems -/

/-- The multiplier `ρ / c` (component-wise); `ρ′ = ρ / α_j` with `c = alpha A ρ j`. -/
def scaleRho {m : Nat} (ρ : Fin m → Rat) (c : Rat) : Fin m → Rat := fun i => ρ i / c

/-- The bound of N3 on `|α_k / α_j − C|`: `(e_k + |A_k − C·A_j| + |C|·e_j) / L`. -/
def n3Bound (Ak ek Aj ej C L : Rat) : Rat :=
  (ek + qabs (Ak - C * Aj) + qabs C * ej) / L

/-- The bound of N3 with the residual measured: `(e_k + |R̂| + r + |C|·e_j) / L`. -/
def n3Measured (ek Rhat r ej C L : Rat) : Rat :=
  (ek + qabs Rhat + r + qabs C * ej) / L

/-! ## N1: the row of `ρ / c` -/

/-- **N1 (entries).** `α_k(ρ / c) = α_k(ρ) / c`, for every `c` (also `c = 0`: both sides 0). -/
theorem N1_scaled_entries {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (c : Rat)
    (k : Fin n) : alpha A (fun i => ρ i / c) k = alpha A ρ k / c := by
  unfold alpha
  have e : (fun i => ρ i / c * A i k) = (fun i => c⁻¹ * (ρ i * A i k)) := by
    funext i; rw [Rat.div_def]; grind
  rw [e, sumN_mul, Rat.div_def]; grind

/-- **N1 (logicals).** The logical of row `i` in the row of `ρ / c` is `−ρ_i / c`. -/
theorem N1_scaled_logical {m : Nat} (ρ : Fin m → Rat) (c : Rat) (i : Fin m) :
    logical (fun i => ρ i / c) i = logical ρ i / c := by
  unfold logical; rw [neg_div']

/-- **N1 (identity).** The row of `ρ / c` is an identity:
`Σ_k (α_k / c)·x_k + Σ_i (−ρ_i / c)·s_i = 0`, for every `c` and `x`. -/
theorem N1_scaled_row_identity {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (c : Rat) (x : Fin n → Rat) :
    sumN n (fun k => (alpha A ρ k / c) * x k) + sumN m (fun i => (-(ρ i) / c) * act A x i)
      = 0 := by
  have h := W1_row_identity A (fun i => ρ i / c) x
  have e1 : (fun k => alpha A (fun i => ρ i / c) k * x k) = (fun k => (alpha A ρ k / c) * x k) := by
    funext k; rw [N1_scaled_entries]
  have e2 : (fun i => (-(fun i => ρ i / c) i) * act A x i) =
      (fun i => (-(ρ i) / c) * act A x i) := by
    funext i; simp only; rw [neg_div']
  rw [e1, e2] at h; exact h

/-! ## N2: the own entry is exactly 1; zeros stay zero -/

/-- **N2 (own entry).** With `c = α_j ≠ 0`: `α_j(ρ / c) = 1`. -/
theorem N2_own_entry_is_one {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (j : Fin n) (hc : alpha A ρ j ≠ 0) :
    alpha A (fun i => ρ i / alpha A ρ j) j = 1 := by
  rw [N1_scaled_entries, Rat.div_def]; exact Rat.mul_inv_cancel _ hc

/-- **N2 (zeros).** A multiplier set to 0 stays 0, and a column with entry 0 keeps entry 0
(for every `c`). -/
theorem N2_zero_stays_zero {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (c : Rat) :
    (∀ i, ρ i = 0 → ρ i / c = 0) ∧ (∀ k, alpha A ρ k = 0 → alpha A ρ k / c = 0) := by
  refine ⟨fun i h => ?_, fun k h => ?_⟩
  · rw [h, zero_div']
  · rw [h, zero_div']

/-- Addition: the scaled multiplier's column with entry 0 has entry 0 in the scaled row. -/
theorem N2_zero_column_scaled {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (c : Rat) (k : Fin n) (h : alpha A ρ k = 0) : alpha A (fun i => ρ i / c) k = 0 := by
  rw [N1_scaled_entries, h, zero_div']

/-! ## N3: the bound on a computed quotient -/

/-- **N3 (own entry).** `0 < L ≤ |A_j| − e_j` and `|α_j − A_j| ≤ e_j` give `L ≤ |α_j|`
and `α_j ≠ 0`. -/
theorem N3_own_entry_nonzero (αj Aj ej L : Rat) (hj : qabs (αj - Aj) ≤ ej) (hL : 0 < L)
    (hLj : L ≤ qabs Aj - ej) : αj ≠ 0 ∧ L ≤ qabs αj := by
  have h1 := qabs_add_le αj (Aj - αj)
  have e : αj + (Aj - αj) = Aj := by grind
  rw [e, qabs_sub_comm] at h1
  have h2 : L ≤ qabs αj := by grind
  refine ⟨?_, h2⟩
  intro h0
  rw [h0, qabs_of_nonneg Rat.le_refl] at h2
  grind

/-- **N3.** `|α_k − A_k| ≤ e_k`, `|α_j − A_j| ≤ e_j`, `0 < L ≤ |A_j| − e_j`, any `C`:
`|α_k / α_j − C| ≤ (e_k + |A_k − C·A_j| + |C|·e_j) / L`. -/
theorem N3_entry_bound (αk αj Ak Aj ek ej C L : Rat) (hk : qabs (αk - Ak) ≤ ek)
    (hj : qabs (αj - Aj) ≤ ej) (hL : 0 < L) (hLj : L ≤ qabs Aj - ej) :
    qabs (αk / αj - C) ≤ (ek + qabs (Ak - C * Aj) + qabs C * ej) / L := by
  obtain ⟨hne, hLa⟩ := N3_own_entry_nonzero αj Aj ej L hj hL hLj
  have hpos : 0 < qabs αj := qabs_pos_of_ne hne
  -- the numerator: |α_k − C·α_j| ≤ e_k + |A_k − C·A_j| + |C|·e_j
  have hnum : qabs (αk - C * αj) ≤ ek + qabs (Ak - C * Aj) + qabs C * ej := by
    have e : αk - C * αj = ((αk - Ak) + (Ak - C * Aj)) + -(C * (αj - Aj)) := by grind
    rw [e]
    have t1 := qabs_add_le ((αk - Ak) + (Ak - C * Aj)) (-(C * (αj - Aj)))
    have t2 := qabs_add_le (αk - Ak) (Ak - C * Aj)
    rw [qabs_neg, qabs_mul] at t1
    have t3 := Rat.mul_le_mul_of_nonneg_left hj (qabs_nonneg C)
    grind
  have hN0 : 0 ≤ ek + qabs (Ak - C * Aj) + qabs C * ej :=
    Rat.le_trans (qabs_nonneg _) hnum
  -- |α_k / α_j − C|·|α_j| = |α_k − C·α_j|
  have hq : qabs (αk / αj - C) ≤ (ek + qabs (Ak - C * Aj) + qabs C * ej) / qabs αj := by
    apply le_div_of_mul_le hpos
    rw [← qabs_mul]
    have e : (αk / αj - C) * αj = αk - C * αj := by
      have := Rat.div_mul_cancel (a := αk) hne
      grind
    rw [e]; exact hnum
  exact Rat.le_trans hq (div_le_div_den hN0 hL hLa)

/-- **N3 (measured).** As N3, and the residual measured: `|A_k − C·A_j − R̂| ≤ r` gives
`|α_k / α_j − C| ≤ (e_k + |R̂| + r + |C|·e_j) / L`. -/
theorem N3_measured (αk αj Ak Aj ek ej C L Rhat r : Rat) (hk : qabs (αk - Ak) ≤ ek)
    (hj : qabs (αj - Aj) ≤ ej) (hL : 0 < L) (hLj : L ≤ qabs Aj - ej)
    (hR : qabs (Ak - C * Aj - Rhat) ≤ r) :
    qabs (αk / αj - C) ≤ (ek + qabs Rhat + r + qabs C * ej) / L := by
  have h1 := N3_entry_bound αk αj Ak Aj ek ej C L hk hj hL hLj
  have h2 : qabs (Ak - C * Aj) ≤ qabs Rhat + r := by
    have t := qabs_add_le Rhat (Ak - C * Aj - Rhat)
    have e : Rhat + (Ak - C * Aj - Rhat) = Ak - C * Aj := by grind
    rw [e] at t; grind
  have h3 : ek + qabs (Ak - C * Aj) + qabs C * ej ≤ ek + qabs Rhat + r + qabs C * ej := by
    grind
  exact Rat.le_trans h1 (div_le_div_right hL h3)

/-- **N3 (rounded upward).** Any `E ≥ (e_k + |R̂| + r + |C|·e_j) / L` is a bound. -/
theorem N3_weaker_bound_is_valid (αk αj Ak Aj ek ej C L Rhat r E : Rat)
    (hk : qabs (αk - Ak) ≤ ek) (hj : qabs (αj - Aj) ≤ ej) (hL : 0 < L)
    (hLj : L ≤ qabs Aj - ej) (hR : qabs (Ak - C * Aj - Rhat) ≤ r)
    (hE : (ek + qabs Rhat + r + qabs C * ej) / L ≤ E) :
    qabs (αk / αj - C) ≤ E :=
  Rat.le_trans (N3_measured αk αj Ak Aj ek ej C L Rhat r hk hj hL hLj hR) hE

/-- **N3 (unit).** `A_j = 1`, `e_j = 0`, `C = A_k`, `L = 1`: the bound of N3 is exactly
`e_k`. -/
theorem N3_unit_is_noop (Ak ek : Rat) :
    (ek + qabs (Ak - Ak * 1) + qabs Ak * 0) / 1 = ek := by
  have e : Ak - Ak * 1 = 0 := by grind
  rw [e, qabs_of_nonneg Rat.le_refl, Rat.div_def]; grind

/-- Addition to N3 (unit): a row whose exact own entry is 1 is not changed by the scaling. -/
theorem N3_unit_scaling_is_identity {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (j : Fin n) (h : alpha A ρ j = 1) : (fun i => ρ i / alpha A ρ j) = ρ := by
  funext i; rw [h, Rat.div_def]; grind

/-- Addition (NOTE for the code): the denominator must be the certified lower bound `L` of
`|α_j|`, not `|A_j|`.  With `α_k = A_k = 1`, `e_k = 0`, `α_j = 1/2`, `A_j = 1`, `e_j = 1/2`,
`C = 1`: `|α_k / α_j − C| = 1`, but `(e_k + |A_k − C·A_j| + |C|·e_j) / |A_j| = 1/2`.  (Here
`L = |A_j| − e_j = 1/2` and the N3 bound is `1`, tight.) -/
theorem N3_note_denominator_must_be_L :
    qabs (1 - (1 : Rat) / 2) ≤ 1 / 2 ∧
    qabs ((1 : Rat) / (1 / 2) - 1) = 1 ∧
    ((0 : Rat) + qabs (1 - 1 * 1) + qabs 1 * (1 / 2)) / qabs 1 = 1 / 2 ∧
    ((0 : Rat) + qabs (1 - 1 * 1) + qabs 1 * (1 / 2)) / (qabs 1 - 1 / 2) = 1 := by
  decide +kernel

/-! ## N4: the scaled row with its bounds, in one piece -/

/-- **N4 (own column exempt; addition, a strengthening).**  As N4 below, but the N3 bound is
asked only for `k ≠ j`; for the own column any stored `C_j` with `|1 − C_j| ≤ E_j` will do
(the code stores `C_j = 1`, `E_j = 0`: the N3 bound at `j` is `2·e_j / L`, not 0). -/
theorem N4_own_column_exempt {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (j : Fin n) (Ak ek Ck Ek : Fin n → Rat) (Bi Di : Fin m → Rat) (L : Rat)
    (he : ∀ k, qabs (alpha A ρ k - Ak k) ≤ ek k)
    (hL : 0 < L) (hLj : L ≤ qabs (Ak j) - ek j)
    (hE : ∀ k, k ≠ j → n3Bound (Ak k) (ek k) (Ak j) (ek j) (Ck k) L ≤ Ek k)
    (hEj : qabs (1 - Ck j) ≤ Ek j)
    (hD : ∀ i, n3Bound (-ρ i) 0 (Ak j) (ek j) (Bi i) L ≤ Di i) :
    ∃ ρ' : Fin m → Rat, ρ' = scaleRho ρ (alpha A ρ j) ∧
      (∀ x : Fin n → Rat,
        sumN n (fun k => alpha A ρ' k * x k) + sumN m (fun i => (-ρ' i) * act A x i) = 0) ∧
      alpha A ρ' j = 1 ∧
      (∀ k, qabs (alpha A ρ' k - Ck k) ≤ Ek k) ∧
      (∀ i, qabs (logical ρ' i - Bi i) ≤ Di i) ∧
      (∀ i, ρ i = 0 → ρ' i = 0) := by
  have hne := (N3_own_entry_nonzero (alpha A ρ j) (Ak j) (ek j) L (he j) hL hLj).1
  have hone := N2_own_entry_is_one A ρ j hne
  refine ⟨scaleRho ρ (alpha A ρ j), rfl, fun x => W1_row_identity A _ x,
    hone, fun k => ?_, fun i => ?_, fun i h => ?_⟩
  · by_cases hk : k = j
    · subst hk; unfold scaleRho; rw [hone]; exact hEj
    · unfold scaleRho; rw [N1_scaled_entries]
      exact Rat.le_trans (N3_entry_bound _ _ _ _ _ _ _ _ (he k) (he j) hL hLj) (hE k hk)
  · unfold scaleRho; rw [N1_scaled_logical]
    have h0 : qabs (logical ρ i - -ρ i) ≤ 0 := by
      unfold logical; have : -ρ i - -ρ i = 0 := by grind
      rw [this, qabs_of_nonneg Rat.le_refl]; exact Rat.le_refl
    exact Rat.le_trans (N3_entry_bound _ _ _ _ _ _ _ _ h0 (he j) hL hLj) (hD i)
  · unfold scaleRho; rw [h, zero_div']

/-- **N4.** For `A`, `ρ`, an own column `j`, computed `A_k`, `e_k` (with
`|α_k − A_k| ≤ e_k` for every structural `k`), stored quotients `C_k` with bounds `E_k`
at least the N3 bound, and for the logical of row `i` (exact entry `−ρ_i`, so `e = 0`,
`A = −ρ_i`) a stored quotient `B_i` with a bound `D_i` at least the N3 bound; a certified
`0 < L ≤ |A_j| − e_j`.  Then `ρ′ = ρ / α_j` has: (i) its row is an identity, (ii)
`α_j(ρ′) = 1`, (iii) `|α_k(ρ′) − C_k| ≤ E_k`, (iv) `|logical ρ′ i − B_i| ≤ D_i`,
(v) `ρ′_i = 0` wherever `ρ_i = 0`.  (From `N4_own_column_exempt`.) -/
theorem N4_scaled_row_with_bounds {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (j : Fin n) (Ak ek Ck Ek : Fin n → Rat) (Bi Di : Fin m → Rat) (L : Rat)
    (he : ∀ k, qabs (alpha A ρ k - Ak k) ≤ ek k)
    (hL : 0 < L) (hLj : L ≤ qabs (Ak j) - ek j)
    (hE : ∀ k, n3Bound (Ak k) (ek k) (Ak j) (ek j) (Ck k) L ≤ Ek k)
    (hD : ∀ i, n3Bound (-ρ i) 0 (Ak j) (ek j) (Bi i) L ≤ Di i) :
    ∃ ρ' : Fin m → Rat, ρ' = scaleRho ρ (alpha A ρ j) ∧
      (∀ x : Fin n → Rat,
        sumN n (fun k => alpha A ρ' k * x k) + sumN m (fun i => (-ρ' i) * act A x i) = 0) ∧
      alpha A ρ' j = 1 ∧
      (∀ k, qabs (alpha A ρ' k - Ck k) ≤ Ek k) ∧
      (∀ i, qabs (logical ρ' i - Bi i) ≤ Di i) ∧
      (∀ i, ρ i = 0 → ρ' i = 0) := by
  have hne := (N3_own_entry_nonzero (alpha A ρ j) (Ak j) (ek j) L (he j) hL hLj).1
  have hj := N3_entry_bound _ _ _ _ _ _ (Ck j) _ (he j) (he j) hL hLj
  have e : alpha A ρ j / alpha A ρ j = 1 := by
    rw [Rat.div_def]; exact Rat.mul_inv_cancel _ hne
  rw [e] at hj
  exact N4_own_column_exempt A ρ j Ak ek Ck Ek Bi Di L he hL hLj (fun k _ => hE k)
    (Rat.le_trans hj (hE j)) hD

/-- **N4 (measured; addition).** The same with the bounds the code states: residuals measured,
`|A_k − C_k·A_j − R̂_k| ≤ r_k`, `|−ρ_i − B_i·A_j − Ŝ_i| ≤ s_i`, and `E_k`, `D_i` at least
the measured bounds (rounded upward). -/
theorem N4_measured {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (j : Fin n) (Ak ek Ck Ek Rk rk : Fin n → Rat) (Bi Di Si si : Fin m → Rat) (L : Rat)
    (he : ∀ k, qabs (alpha A ρ k - Ak k) ≤ ek k)
    (hL : 0 < L) (hLj : L ≤ qabs (Ak j) - ek j)
    (hR : ∀ k, qabs (Ak k - Ck k * Ak j - Rk k) ≤ rk k)
    (hS : ∀ i, qabs (-ρ i - Bi i * Ak j - Si i) ≤ si i)
    (hE : ∀ k, n3Measured (ek k) (Rk k) (rk k) (ek j) (Ck k) L ≤ Ek k)
    (hD : ∀ i, n3Measured 0 (Si i) (si i) (ek j) (Bi i) L ≤ Di i) :
    ∃ ρ' : Fin m → Rat, ρ' = scaleRho ρ (alpha A ρ j) ∧
      (∀ x : Fin n → Rat,
        sumN n (fun k => alpha A ρ' k * x k) + sumN m (fun i => (-ρ' i) * act A x i) = 0) ∧
      alpha A ρ' j = 1 ∧
      (∀ k, qabs (alpha A ρ' k - Ck k) ≤ Ek k) ∧
      (∀ i, qabs (logical ρ' i - Bi i) ≤ Di i) ∧
      (∀ i, ρ i = 0 → ρ' i = 0) := by
  have up : ∀ (Ak ek Aj ej C Rhat r E : Rat), qabs (Ak - C * Aj - Rhat) ≤ r →
      n3Measured ek Rhat r ej C L ≤ E → n3Bound Ak ek Aj ej C L ≤ E := by
    intro Ak ek Aj ej C Rhat r E hr hE
    unfold n3Measured at hE; unfold n3Bound
    have t := qabs_add_le Rhat (Ak - C * Aj - Rhat)
    have e : Rhat + (Ak - C * Aj - Rhat) = Ak - C * Aj := by grind
    rw [e] at t
    exact Rat.le_trans (div_le_div_right hL (by grind)) hE
  exact N4_scaled_row_with_bounds A ρ j Ak ek Ck Ek Bi Di L he hL hLj
    (fun k => up _ _ _ _ _ _ _ _ (hR k) (hE k)) (fun i => up _ _ _ _ _ _ _ _ (hS i) (hD i))

/-- **N4 → W1b (addition).** What the downstream theorems receive: with the conclusions of
N4, the computed row `Σ_k C_k·x_k + Σ_i B_i·s_i` is within `Σ_k E_k·|x_k| + Σ_i D_i·|s_i|`
of 0 (the logicals included; W1b is the structural half of this). -/
theorem N4_computed_row {m n : Nat} (A : Fin m → Fin n → Rat) (ρ' : Fin m → Rat)
    (Ck Ek : Fin n → Rat) (Bi Di : Fin m → Rat)
    (hE : ∀ k, qabs (alpha A ρ' k - Ck k) ≤ Ek k)
    (hD : ∀ i, qabs (logical ρ' i - Bi i) ≤ Di i) (x : Fin n → Rat) :
    qabs (sumN n (fun k => Ck k * x k) + sumN m (fun i => Bi i * act A x i))
      ≤ sumN n (fun k => Ek k * qabs (x k)) + sumN m (fun i => Di i * qabs (act A x i)) := by
  have h1 := W1b_computed_entries A ρ' x Ck Ek hE
  -- the logical half
  have h2 : qabs (sumN m (fun i => Bi i * act A x i) - sumN m (fun i => (-ρ' i) * act A x i))
      ≤ sumN m (fun i => Di i * qabs (act A x i)) := by
    rw [← sumN_sub]
    refine Rat.le_trans (qabs_sumN_le m _) (sumN_le m _ _ ?_)
    intro i
    have e1 : Bi i * act A x i - (-ρ' i) * act A x i = (Bi i - logical ρ' i) * act A x i := by
      unfold logical; grind
    rw [e1, qabs_mul, qabs_sub_comm]
    exact Rat.mul_le_mul_of_nonneg_right (hD i) (qabs_nonneg _)
  have hw := W1_row_identity A ρ' x
  have hr := rho_act A ρ' x
  have hn : sumN m (fun i => (-ρ' i) * act A x i) = -sumN m (fun i => ρ' i * act A x i) := by
    rw [← sumN_neg]
    have e : (fun i => (-ρ' i) * act A x i) = (fun i => -(ρ' i * act A x i)) := by
      funext i; grind
    rw [e]
  have e : sumN n (fun k => Ck k * x k) + sumN m (fun i => Bi i * act A x i) =
      (sumN n (fun k => Ck k * x k) - sumN m (fun i => ρ' i * act A x i)) +
      (sumN m (fun i => Bi i * act A x i) - sumN m (fun i => (-ρ' i) * act A x i)) := by
    rw [hn]; grind
  rw [e]
  have t := qabs_add_le (sumN n (fun k => Ck k * x k) - sumN m (fun i => ρ' i * act A x i))
    (sumN m (fun i => Bi i * act A x i) - sumN m (fun i => (-ρ' i) * act A x i))
  grind

/-! ## N5: a concrete instance -/

/-- One row: `3·x0 + x1`. -/
def exA : Fin 1 → Fin 2 → Rat
  | ⟨0, _⟩, ⟨0, _⟩ => 3
  | ⟨0, _⟩, ⟨1, _⟩ => 1

/-- The double nearest `1/3`: `0x1.5555555555555p-2 = 6004799503160661 / 2^54`. -/
def exRhoVal : Rat := 6004799503160661 / 18014398509481984

def exRho : Fin 1 → Rat := fun _ => exRhoVal

/-- **N5 (own entry).** `3·ρ = 1 − 1/2^54`: not 1, and not an integer. -/
theorem N5_own_entry :
    (18014398509481984 : Rat) = 2 ^ 54 ∧
    alpha exA exRho 0 = 3 * exRhoVal ∧
    3 * exRhoVal = 1 - 1 / 2 ^ 54 ∧ 3 * exRhoVal ≠ 1 ∧
    0 < 3 * exRhoVal ∧ 3 * exRhoVal < 1 := by
  decide +kernel

/-- **N5 (scaled multiplier).** `ρ / (3·ρ) = 1/3`; the scaled row has entries `1`, `1/3` and
the logical `−1/3`: `x0 + (1/3)·x1 − (1/3)·s = 0`. -/
theorem N5_scaled_multiplier :
    exRhoVal / (3 * exRhoVal) = 1 / 3 ∧
    alpha exA (scaleRho exRho (alpha exA exRho 0)) 0 = 1 ∧
    alpha exA (scaleRho exRho (alpha exA exRho 0)) 1 = 1 / 3 ∧
    logical (scaleRho exRho (alpha exA exRho 0)) 0 = -(1 / 3) := by
  decide +kernel

/-- The scaled row as an identity, for every `x` (N1 at the instance). -/
theorem N5_scaled_row (x : Fin 2 → Rat) :
    sumN 2 (fun k => alpha exA (scaleRho exRho (alpha exA exRho 0)) k * x k) +
      sumN 1 (fun i => (-(scaleRho exRho (alpha exA exRho 0)) i) * act exA x i) = 0 :=
  W1_row_identity exA _ x

/-- **N5 (the cut holds).** Every integer `x0` and rational `x1` with `3·x0 + x1 = 15/2` and
`0 ≤ x1 ≤ 10` satisfy `(2/3)·x1 ≥ 1`. -/
theorem N5_cut_holds (x0 : Int) (x1 : Rat) (hrow : 3 * (x0 : Rat) + x1 = 15 / 2)
    (h0 : 0 ≤ x1) (_h10 : x1 ≤ 10) : 1 ≤ (2 / 3) * x1 := by
  have hx0 : x0 ≤ 2 := by
    by_cases h : x0 ≤ 2
    · exact h
    · have h3 : (3 : Int) ≤ x0 := by omega
      have h3' : (3 : Rat) ≤ (x0 : Rat) := by
        have := Rat.intCast_le_intCast.mpr h3; simpa using this
      grind
  have hx0' : (x0 : Rat) ≤ 2 := by
    have := Rat.intCast_le_intCast.mpr hx0; simpa using this
  grind

/-- **N5 (tight).** `x0 = 2`, `x1 = 3/2` is such a point with equality; the LP point
`x0 = 5/2`, `x1 = 0` violates the cut by 1. -/
theorem N5_cut_is_tight :
    (3 * ((2 : Int) : Rat) + 3 / 2 = 15 / 2 ∧ (0 : Rat) ≤ 3 / 2 ∧ (3 / 2 : Rat) ≤ 10 ∧
      (2 / 3 : Rat) * (3 / 2) = 1) ∧
    (3 * (5 / 2 : Rat) + 0 = 15 / 2 ∧ 1 - (2 / 3 : Rat) * 0 = 1) := by
  decide +kernel

/-- `2^k` is never a multiple of 3 (in `Int`). -/
theorem two_pow_mod_three : ∀ k : Nat, (2 : Int) ^ k % 3 = 1 ∨ (2 : Int) ^ k % 3 = 2 := by
  intro k
  induction k with
  | zero => decide
  | succ k ih =>
    rw [Int.pow_succ]
    omega

/-- **N5 (no double has an integer own entry).** For every integer `p` and natural `k`:
`3·p ≠ 2^k`.  So no dyadic rational `ρ = p / 2^k` (every double is one) has `3·ρ = 1`. -/
theorem N5_no_double_has_an_integer_own_entry (p : Int) (k : Nat) : 3 * p ≠ (2 : Int) ^ k := by
  intro h
  have := two_pow_mod_three k
  omega

/-- The same over `Rat`: `3·(p / 2^k) ≠ 1`. -/
theorem N5_no_dyadic_third (p : Int) (k : Nat) : 3 * ((p : Rat) / 2 ^ k) ≠ 1 := by
  intro h
  have hpos : (0 : Rat) < 2 ^ k := Rat.pow_pos (by decide)
  have h1 : 3 * (p : Rat) = 2 ^ k := by
    have := Rat.div_mul_cancel (a := (p : Rat)) (b := 2 ^ k) (by grind)
    grind
  have h2 : ((3 * p : Int) : Rat) = (((2 : Int) ^ k : Int) : Rat) := by
    rw [Rat.intCast_mul, Rat.intCast_pow]; simpa using h1
  exact N5_no_double_has_an_integer_own_entry p k (Rat.intCast_inj.mp h2)

/-! ## Axioms used -/

#print axioms N1_scaled_entries
#print axioms N1_scaled_logical
#print axioms N1_scaled_row_identity
#print axioms N2_own_entry_is_one
#print axioms N2_zero_stays_zero
#print axioms N2_zero_column_scaled
#print axioms N3_own_entry_nonzero
#print axioms N3_entry_bound
#print axioms N3_measured
#print axioms N3_weaker_bound_is_valid
#print axioms N3_unit_is_noop
#print axioms N3_unit_scaling_is_identity
#print axioms N3_note_denominator_must_be_L
#print axioms N4_own_column_exempt
#print axioms N4_scaled_row_with_bounds
#print axioms N4_measured
#print axioms N4_computed_row
#print axioms N5_own_entry
#print axioms N5_scaled_multiplier
#print axioms N5_scaled_row
#print axioms N5_cut_holds
#print axioms N5_cut_is_tight
#print axioms N5_no_double_has_an_integer_own_entry
#print axioms N5_no_dyadic_third

end GomoryOwnColumn
