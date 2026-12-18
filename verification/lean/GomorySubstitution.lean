/-
  GomorySubstitution.lean — exact-arithmetic claims behind the next steps of the Gomory cut
  (SPECIFICATION-v0.2.md §6.5 steps 2 and 4, §6.7; rows CUT-05.10, CUT-05.11, CUT-06.1 to
  CUT-06.5): the fraction taken from a pair, the elimination quotient with an inexact
  remainder, the back-substitution, the rounding of the substitution, and the numbers of the
  textbook example.

  Self-contained (Lean here compiles single files).  The section "Copied from
  GomoryWholeRow.lean" restates, VERBATIM (definitions and proofs), what is needed of that
  file: `qabs`, the division helpers, `sumN`, `act`, `alpha`, `rhoStep`, `logical`,
  `W3_entries`, `W3_logical_row/other`, `W3_eliminates`, `W3b_entries`, `W3b_logical`, `lsum`,
  `IsInt`, `fract`, `mu`, `gammaInt`, `gammaCont`, `gamma`, `W4`, `Term`, `W5`, `W5b`, `W6`,
  `W6b`, `CTerm`, `W6c`, `W10b`.  Everything after it is new.
  Everything is over `Rat` (and `Int`/`Nat` where integrality is meant).  Core Lean only (no
  Mathlib).  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Check with:  lean verification/lean/GomorySubstitution.lean

  What is modelled.
  * F1: the right-hand side as a pair `(high, low)`, `β₀ = high + low`; the three operations
    that take its fraction (`d = fl(high − ⌊high⌋)`, `f = fl(d + low)`, `f′ = fl(f − k)`) are
    given by their results `d`, `f`, `f′` (ANY rationals) and their exact remainders `r1`,
    `r2`, `r3`, DEFINED by `d + r1 = high − ⌊high⌋`, `f + r2 = d + low`, `f′ + r3 = f − k`.
  * F2: as `W3b`, with the remainder `rem` of the quotient known only within `u`.
  * F3: a cut over a list of terms (`BTerm`: a structural column or the logical of a row,
    a side, a bound `b`, a coefficient `γ`) and the substituted cut over `Fin n`.
  * F4: a cut over a list of columns (`SCol`: exact `c`, computed `ĉ`, error bound `E`, stored
    `c′`, value `x`, and how `c′` was moved: `keep`, `up l`, `down u`).
  * F5: the model of `textbookExample()` in `Tests/ZTronLPBranchAndBoundTests/CutTests.swift`
    (rows `−x₀ + x₁ ≤ 2`, `8x₀ + 2x₁ ≤ 17`, `x₀, x₁` integer in `[0, 10]`, both basic, both
    logicals at upper), derived from ρ.

  What is ASSUMED about doubles.  Nothing is proved about floating point: every rounded result
  is an arbitrary rational given as data, and enters only through an exact remainder or a
  stated bound.  The concrete instances of `F1c_one_remainder_not_enough`,
  `F1d_task_sign_plus_is_false` and `F2_u_is_needed` are ALSO what IEEE binary64 round-to-
  nearest-even computes; that was checked outside Lean (Python floats and fractions), and Lean
  checks only the rational facts stated.

  Outcome (details in the map).
  * PROVED AS ASKED: F1b, F1c (identity, bound, and the instance where one remainder is not
    enough: it exists), F2, F2b, F3a, F3b, F4a, F4b, F4c, F4d, F4e, F5 (the three numbers of
    CUT-06.3 come out as the row states; 8 feasible integer points; the cut holds at each).
  * PROVED WITH A CHANGE: F1a holds for `0 ≤ f < 1` (weaker hypothesis, stronger theorem).
  * F1d: the sign depends on the convention for `r3`.  With `f′ + r3 = f − k` (the convention
    of `r1`, `r2`) the gap is `r1 + r2 + r3` (`F1d_bring_into_range`).  With the task's
    wording `f′ = f − k + r3` it is `r1 + r2 − r3`, and `r1 + r2 + r3` is REFUTED
    (`F1d_task_sign_plus_is_false`).  The bound `|r1| + |r2| + |r3|` holds either way.
  * FINDINGS beyond the items (each proved):
    - `F1c_one_remainder_not_enough`: the gap `2⁻⁵⁴ + 2⁻⁵⁸` (both operations round, same sign,
      a real double computation) exceeds a single `2⁻⁵⁴` (row CUT-05.11 charges
      "2⁻⁵⁴ where taking the fraction rounds").
    - `F2_u_is_needed`: the ε of row CUT-05.10 and §6.5 step 2 (remainder, low, error, over
      |a|) has no `u`; when the FMA's remainder is not exact (subnormal range) that ε is
      FALSE: here it is 0 and the quotient is off by `2⁻¹¹²⁸ / fl(1/3)`.
    - `F4a_rounded_coefficient_needs_its_own_cost`: if `ĉ + E` is itself rounded upward to
      `c′ > ĉ + E`, the cost `2·E·max(0, −l)` is NOT enough; the true cost is
      `(c′ − ĉ + E)·max(0, −l)` (`F4a_lower_rounded`, `F4c_all_columns_rounded`).
    - `F5_violation_at_lp_point`: the violation at x* is exactly `1 = 1 − Σ γ·t*`; the
      substitution is an identity and scales nothing.

  Map: theorem → what it says.
  * F1a `F1a_fract_of_int_add` — `n ∈ ℤ`, `0 ≤ f < 1` ⇒ `fract (n + f) = f`.
  * F1b `F1b_distance` — `|β* − β₀| ≤ δ₀`, `|β₀ − β̂| ≤ ρ` ⇒ `|β* − β̂| ≤ δ₀ + ρ`.
        `F1b_cut_any_fraction` — W6c with `β̂ = n + f`, any `n ∈ ℤ`, `0 < f < 1`,
        `|β₀ − (n + f)| ≤ ρ`: `Σ g_j·t_j ≥ 1 − (δ₀ + ρ) / mu f` for
        `g_j ≥ γ(â_j, f) + e_j / mu f`.
  * F1c `F1c_two_remainders` — `β₀ − (⌊high⌋ + f) = r1 + r2`; `F1c_bound` — `≤ |r1| + |r2|`;
        `F1c_one_remainder_not_enough` — the instance above (`|gap| > |r1|`, `> |r2|`,
        `> 2⁻⁵⁴`, with `0 < f < 1`); `F1c_exists_instance` — its existence form.
  * F1d `F1d_bring_into_range` — `f′ + r3 = f − k` ⇒ `β₀ − ((⌊high⌋ + k) + f′) = r1 + r2 + r3`;
        `F1d_task_convention` — `f′ = f − k + r3` ⇒ the gap is `r1 + r2 − r3`;
        `F1d_task_sign_plus_is_false` — under that convention `≠ r1 + r2 + r3` (and the
        fraction "brought into [0, 1)" is there exactly 1);
        `F1d_bound` — `|gap| ≤ |r1| + |r2| + |r3|`.
  * F1  `F1_pipeline` — the whole of F1: from `(high, low)` within `δ₀` of `β*`, the three
        remainders, `0 < f′ < 1` and `ρ ≥ |r1| + |r2| + |r3|`, the cut on the fraction `f′`
        with right-hand side `1 − (δ₀ + ρ) / mu f′`.
  * F2  `F2_quotient` — `|α_k / a − q̂| ≤ (|rem| + u + |low| + err) / |a|`;
        `F2_computed_quotient` — in the row, for any `ε′ ≥ ε`: `|q − q̂| ≤ ε′`, each entry
        within `e_j + ε′·|a_ij|`, the logical within `ε′`, and `α_k(ρ − q·e_i) = 0`;
        `F2_stored_entry` (addition) — the stored pair `(v′, low′)` within `λ` adds `λ`;
        `F2_u_is_needed` — the instance above.
  * F2b `F2b_pair` — `q̂ = q1 + q2`, `rem1 = entry − q1·a`, `rem2 = rem1 + low − q2·a` ⇒
        `α_k / a − q̂ = (rem2 + θ) / a` and `|·| ≤ (|rem2| + err) / |a|`;
        `F2b_computed_quotient` — the consequences of W3b with that ε.
  * F3a `F3a_substitution_identity` — `Σ_j γ_j·t_j = Σ_k c_k·x_k − C` at every `x`.
  * F3b `F3b_cut_equivalent` — `Σ γ·t ≥ r` ⇔ `Σ c_k·x_k ≥ r + C`.
        `F3_test_CUT_06_1`, `F3_test_CUT_06_2` (additions) — the numbers of the two tests.
        `F3_tenth_is_the_nearest_double`, `F3_test_CUT_06_1_remainder`, `F3_test_CUT_06_2_remainder` (additions) — fl(0.1), and fl(0.1 × 3) leaves 2⁻⁵⁵.
  * F4a `F4a_lower` — `x ≥ l`, `c′ = ĉ + E`: right-hand side falls by `2·E·max(0, −l)`;
        `F4a_lower_rounded` — any `c′ ≥ ĉ + E`: falls by `(c′ − ĉ + E)·max(0, −l)`;
        `F4a_rounded_coefficient_needs_its_own_cost` — `2·E·max(0, −l)` fails for `c′ > ĉ + E`.
  * F4b `F4b_upper`, `F4b_upper_rounded` — the mirror about `x ≤ u`, `max(0, u)`.
  * F4c `F4c_all_columns` — all columns (kept with `E = 0`, or `ĉ ± E`), the constant's `E_c`,
        any `D ≥ 0`, any right-hand side below; `F4c_all_columns_rounded` — the same with any
        stored `c′` on the weak side and the cost of its actual move.
  * F4d `F4d_factor_two_needed` (lower), `F4d_factor_two_needed_upper` — `E·max(…)` alone is
        violated at a feasible point; `2·E·max(…)` is attained with equality.
  * F4e `F4e_free_column` — `E > 0` ⇒ no `c′`, `R` with `c′·x ≥ c·x − R` for all `x` and all
        `|c − ĉ| ≤ E` (via `W10b`); `F4e_every_repair_fails` — the same as ∀∃;
        `F4e_no_error` — with `E = 0`, `c′ = ĉ`, `R = 0` works.
  * F5  `F5_rho`, `F5_rho_unique` — ρ of the rows of x₀, x₁ (rows of `B⁻¹`), unique;
        `F5_lp_point` — x* = (13/10, 33/10) makes both rows tight;
        `F5_beta_gammas` — β = 13/10 and 33/10, f₀ = 3/10, a′ = (1, 0, −1/5, 1/10) and
        (0, 1, 4/5, 1/10), γ = (0, 0, 2/7, 1/3) for both rows;
        `F5_cut_coefficients` — CUT-06.3: `c₀ = −50/21`, `c₁ = −20/21`, `1 + C = −110/21`, for
        both rows; `F5_cut_scaled` — ⇔ `5x₀ + 2x₁ ≤ 11`;
        `F5_violation_at_lp_point` — `Σ γ·t* = 0`, violation exactly 1;
        `F5_points`, `F5_count` — CUT-06.5: the feasible integer points are these 8;
        `F5_cut_holds_enumerated` — the cut holds at each, tight only at (1, 3);
        `F5_cut_holds_everywhere` — every integer point in the bounds with both rows is one
        of the 8, and the cut holds; `F5_cut_by_theory` — the same through W5b and F3b.
-/

namespace GomorySubstitution

/-! # Copied from GomoryWholeRow.lean (verbatim; see the header) -/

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

/-- **W3 (elimination).** With `a_ik ≠ 0` and `q = α_k(ρ) / a_ik`: `α_k(ρ′) = 0`. -/
theorem W3_eliminates {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (i : Fin m)
    (k : Fin n) (hpiv : A i k ≠ 0) :
    alpha A (rhoStep ρ i (alpha A ρ k / A i k)) k = 0 := by
  rw [W3_entries, Rat.div_mul_cancel hpiv]; grind

/-- **W3b (the entries after the step).** With `|α_j(ρ) − α̂_j| ≤ e_j` and `|q − q̂| ≤ ε`:
`|α_j(ρ′) − (α̂_j − q̂·a_ij)| ≤ e_j + ε·|a_ij|`. -/
theorem W3b_entries {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (i : Fin m)
    (q qhat ε : Rat) (hq : qabs (q - qhat) ≤ ε) (j : Fin n) (ahat ej : Rat)
    (hj : qabs (alpha A ρ j - ahat) ≤ ej) :
    qabs (alpha A (rhoStep ρ i q) j - (ahat - qhat * A i j)) ≤ ej + ε * qabs (A i j) := by
  rw [W3_entries]
  have e : alpha A ρ j - q * A i j - (ahat - qhat * A i j)
      = (alpha A ρ j - ahat) + -((q - qhat) * A i j) := by grind
  rw [e]
  have h1 := qabs_add_le (alpha A ρ j - ahat) (-((q - qhat) * A i j))
  rw [qabs_neg, qabs_mul] at h1
  have h2 := Rat.mul_le_mul_of_nonneg_right hq (qabs_nonneg (A i j))
  grind

/-- **W3b (the logical of row `i`).** `|(−ρ_i + q) − (−ρ_i + q̂)| ≤ ε`. -/
theorem W3b_logical (ρi q qhat ε : Rat) (hq : qabs (q - qhat) ≤ ε) :
    qabs ((-ρi + q) - (-ρi + qhat)) ≤ ε := by
  have e : (-ρi + q) - (-ρi + qhat) = q - qhat := by grind
  rw [e]; exact hq


/-- `if c then t else e` is `t` when `c` holds. -/
theorem ifPos {c : Prop} [Decidable c] {α : Type} {t e : α} (hc : c) :
    (if c then t else e) = t := by simp [hc]

/-- `if c then t else e` is `e` when `c` does not hold. -/
theorem ifNeg {c : Prop} [Decidable c] {α : Type} {t e : α} (hc : ¬c) :
    (if c then t else e) = e := by simp [hc]

/-! ## Sums over lists -/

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

theorem lsum_map {α β : Type} (g : α → β) (f : β → Rat) :
    ∀ (xs : List α), lsum (xs.map g) f = lsum xs (fun x => f (g x))
  | [] => rfl
  | x :: xs => by simp only [List.map_cons, lsum]; rw [lsum_map g f xs]

/-- `x` is an integer. -/
def IsInt (q : Rat) : Prop := ∃ z : Int, q = (z : Rat)

/-- `Σ a_k·z_k` over a list of integer pairs, in `Int`. -/
def isum : List (Int × Int) → Int
  | [] => 0
  | p :: ps => p.1 * p.2 + isum ps

theorem isum_cast : ∀ (zs : List (Int × Int)),
    lsum zs (fun p => (p.1 : Rat) * (p.2 : Rat)) = ((isum zs : Int) : Rat)
  | [] => rfl
  | p :: ps => by
    simp only [lsum, isum]
    rw [isum_cast ps, Rat.intCast_add, Rat.intCast_mul]


/-! ## The coefficients -/

/-- `⌊x⌋` is `Rat.floor x`; `fract x = x − ⌊x⌋`. -/
def fract (x : Rat) : Rat := x - (Rat.floor x : Rat)

/-- `mu f0 = min f0 (1 − f0)`. -/
def mu (f0 : Rat) : Rat := min f0 (1 - f0)

/-- The coefficient of an integer `t` with entry `a`, in a row of fraction `f0`. -/
def gammaInt (a f0 : Rat) : Rat :=
  let f := a - (Rat.floor a : Rat)
  if f ≤ f0 then f / f0 else (1 - f) / (1 - f0)

/-- The coefficient of a continuous `t` with entry `a`. -/
def gammaCont (a f0 : Rat) : Rat :=
  if 0 ≤ a then a / f0 else (-a) / (1 - f0)

/-- The coefficient of a term by its flag (`true`: `t` is an integer). -/
def gamma (flag : Bool) (a f0 : Rat) : Rat :=
  if flag then gammaInt a f0 else gammaCont a f0

theorem gammaInt_eq (a f0 : Rat) :
    gammaInt a f0 = if fract a ≤ f0 then fract a / f0 else (1 - fract a) / (1 - f0) := rfl

theorem fract_nonneg (x : Rat) : 0 ≤ fract x := by
  have := Rat.floor_le x; unfold fract; grind

theorem fract_lt_one (x : Rat) : fract x < 1 := by
  have := Rat.lt_floor_add_one x
  rw [Rat.intCast_add] at this
  unfold fract; grind

/-- `⌊x⌋ = n` when `n ≤ x < n + 1`. -/
theorem floor_eq {x : Rat} {n : Int} (h1 : (n : Rat) ≤ x) (h2 : x < (n : Rat) + 1) :
    Rat.floor x = n := by
  have a1 := Rat.floor_le x
  have a2 := Rat.lt_floor_add_one x
  rw [Rat.intCast_add] at a2
  have b1 : ((Rat.floor x : Int) : Rat) < ((n + 1 : Int) : Rat) := by
    rw [Rat.intCast_add]; grind
  have b2 : ((n : Int) : Rat) < ((Rat.floor x + 1 : Int) : Rat) := by
    rw [Rat.intCast_add]; grind
  have c1 := Rat.intCast_lt_intCast.mp b1
  have c2 := Rat.intCast_lt_intCast.mp b2
  omega

theorem mu_pos {f0 : Rat} (hf0 : 0 < f0) (hf1 : f0 < 1) : 0 < mu f0 := by
  unfold mu; rw [Rat.min_def]; split <;> grind

theorem mu_le_left (f0 : Rat) : mu f0 ≤ f0 := by
  unfold mu; rw [Rat.min_def]; split <;> grind

theorem mu_le_right (f0 : Rat) : mu f0 ≤ 1 - f0 := by
  unfold mu; rw [Rat.min_def]; split <;> grind

/-! ## W4: the disjunction with an error -/

/-- **W4.** `k` an integer, `P, N ≥ 0`, `0 < f0 < 1`, `|eps| ≤ V`, `k + P − N = f0 + eps`:
`1 − V / mu f0 ≤ P / f0 + N / (1 − f0)`, for any size of `V`. -/
theorem W4_disjunction (k : Int) (P N f0 eps V : Rat) (hP : 0 ≤ P) (hN : 0 ≤ N)
    (hf0 : 0 < f0) (hf1 : f0 < 1) (hV : qabs eps ≤ V) (h : (k : Rat) + P - N = f0 + eps) :
    1 - V / mu f0 ≤ P / f0 + N / (1 - f0) := by
  have hg : 0 < 1 - f0 := by grind
  have hm := mu_pos hf0 hf1
  have hV0 : 0 ≤ V := Rat.le_trans (qabs_nonneg eps) hV
  obtain ⟨he1, he2⟩ := qabs_le_elim hV
  have hA : V / f0 ≤ V / mu f0 := div_le_div_den hV0 hm (mu_le_left f0)
  have hB : V / (1 - f0) ≤ V / mu f0 := div_le_div_den hV0 hm (mu_le_right f0)
  have hPn : 0 ≤ P / f0 := div_nonneg' hP hf0
  have hNn : 0 ≤ N / (1 - f0) := div_nonneg' hN hg
  have cf := div_mul_cancel' (a := V) hf0
  have cg := div_mul_cancel' (a := V) hg
  by_cases hk : k ≤ 0
  · have hk' : (k : Rat) ≤ 0 := by
      have := Rat.intCast_le_intCast.mpr hk; simpa using this
    have h1 : 1 - V / f0 ≤ P / f0 := le_div_of_mul_le hf0 (by grind)
    grind
  · have hk1 : (1 : Int) ≤ k := by omega
    have hk' : (1 : Rat) ≤ (k : Rat) := by
      have := Rat.intCast_le_intCast.mpr hk1; simpa using this
    have h1 : 1 - V / (1 - f0) ≤ N / (1 - f0) := le_div_of_mul_le hg (by grind)
    grind

/-! ## W5, W5b: the cut of a whole row -/

/-- A term of the shifted row: coefficient `a′`, value `t`, and the flag (`true`: `t` is an
integer). -/
structure Term where
  a : Rat
  t : Rat
  flag : Bool

/-- One term splits into an integer, a part weighed by `1/f0` and one by `1/(1 − f0)`. -/
theorem split_term (τ : Term) (f0 : Rat) (ht : 0 ≤ τ.t)
    (hint : τ.flag = true → IsInt τ.t) :
    ∃ (M : Int) (P N : Rat), 0 ≤ P ∧ 0 ≤ N ∧ τ.a * τ.t = (M : Rat) + P - N ∧
      gamma τ.flag τ.a f0 * τ.t = P / f0 + N / (1 - f0) := by
  rcases τ with ⟨a, t, flag⟩
  cases flag with
  | false =>
    simp only [gamma, Bool.false_eq_true, ite_false, gammaCont]
    by_cases h0 : 0 ≤ a
    · refine ⟨0, a * t, 0, Rat.mul_nonneg h0 ht, Rat.le_refl, by simp; grind, ?_⟩
      rw [ifPos h0, div_mul_comm', zero_div']; grind
    · refine ⟨0, 0, (-a) * t, Rat.le_refl, Rat.mul_nonneg (by grind) ht, by simp; grind, ?_⟩
      rw [ifNeg h0, div_mul_comm', zero_div']; grind
  | true =>
    obtain ⟨z, hz⟩ := hint rfl
    simp only at hz
    simp only [gamma, ite_true]
    rw [gammaInt_eq]
    have f1 := fract_nonneg a
    have f2 := fract_lt_one a
    have fa : a = (Rat.floor a : Rat) + fract a := by unfold fract; grind
    by_cases hc : fract a ≤ f0
    · refine ⟨Rat.floor a * z, fract a * t, 0, Rat.mul_nonneg f1 ht, Rat.le_refl, ?_, ?_⟩
      · rw [Rat.intCast_mul, ← hz]; grind
      · rw [ifPos hc, div_mul_comm', zero_div']; grind
    · refine ⟨(Rat.floor a + 1) * z, 0, (1 - fract a) * t, Rat.le_refl,
        Rat.mul_nonneg (by grind) ht, ?_, ?_⟩
      · rw [Rat.intCast_mul, Rat.intCast_add, ← hz]; grind
      · rw [ifNeg hc, div_mul_comm', zero_div']; grind

/-- The split of a whole list of terms. -/
theorem split_list (f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    ∀ (ts : List Term), (∀ τ ∈ ts, 0 ≤ τ.t) → (∀ τ ∈ ts, τ.flag = true → IsInt τ.t) →
    ∃ (M : Int) (P N : Rat), 0 ≤ P ∧ 0 ≤ N ∧
      lsum ts (fun τ => τ.a * τ.t) = (M : Rat) + P - N ∧
      lsum ts (fun τ => gamma τ.flag τ.a f0 * τ.t) = P / f0 + N / (1 - f0)
  | [], _, _ => ⟨0, 0, 0, Rat.le_refl, Rat.le_refl, by simp [lsum]; grind,
      by simp only [lsum]; rw [zero_div', zero_div']; grind⟩
  | τ :: ts, ht, hint => by
    obtain ⟨M1, P1, N1, p1, n1, e1, g1⟩ :=
      split_term τ f0 (ht τ (List.mem_cons_self ..)) (hint τ (List.mem_cons_self ..))
    obtain ⟨M2, P2, N2, p2, n2, e2, g2⟩ := split_list f0 hf0 hf1 ts
      (fun x hx => ht x (List.mem_cons_of_mem _ hx))
      (fun x hx => hint x (List.mem_cons_of_mem _ hx))
    refine ⟨M1 + M2, P1 + P2, N1 + N2, by grind, by grind, ?_, ?_⟩
    · simp only [lsum]; rw [e1, e2, Rat.intCast_add]; grind
    · simp only [lsum]; rw [g1, g2, div_add', div_add']; grind

/-- **W5.** The terms have `t_j ≥ 0`, a flagged `t_j` is an integer, `z` is an integer, and
`Σ_j a′_j·t_j + z = β*` exactly. `β̂` is computed with `|β* − β̂| ≤ δ`, `f0 = β̂ − ⌊β̂⌋ > 0`
(`f0 < 1` always holds). Then `Σ_j γ_j·t_j ≥ 1 − δ / mu f0`. -/
theorem W5_whole_row_cut (ts : List Term) (z : Int) (βstar βhat δ : Rat)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) :
    1 - δ / mu (fract βhat) ≤ lsum ts (fun τ => gamma τ.flag τ.a (fract βhat) * τ.t) := by
  have hf1 := fract_lt_one βhat
  obtain ⟨M, P, N, hP, hN, e1, g1⟩ := split_list (fract βhat) hf0 hf1 ts ht hint
  rw [g1]
  refine W4_disjunction (M + z - Rat.floor βhat) P N (fract βhat) (βstar - βhat) δ hP hN
    hf0 hf1 hδ ?_
  rw [Rat.intCast_sub, Rat.intCast_add]
  unfold fract
  grind

/-- **W5b.** With `δ = 0` and `z = 0`: the textbook cut `Σ_j γ_j·t_j ≥ 1`. -/
theorem W5b_textbook_cut (ts : List Term) (βhat : Rat)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (hrow : lsum ts (fun τ => τ.a * τ.t) = βhat) (hf0 : 0 < fract βhat) :
    1 ≤ lsum ts (fun τ => gamma τ.flag τ.a (fract βhat) * τ.t) := by
  have h := W5_whole_row_cut ts 0 βhat βhat 0 ht hint (by rw [hrow]; simp; grind)
    (by rw [qabs_of_nonneg (by grind)]; grind) hf0
  rw [zero_div'] at h
  grind

/-! ## W6, W6b: γ is nonnegative and Lipschitz -/

/-- The inverses: `u = 1/f0`, `w = 1/(1 − f0)`, `mi = 1/mu f0`. -/
theorem inv_facts {f0 : Rat} (hf0 : 0 < f0) (hf1 : f0 < 1) :
    f0 * f0⁻¹ = 1 ∧ (1 - f0) * (1 - f0)⁻¹ = 1 ∧ 0 < f0⁻¹ ∧ 0 < (1 - f0)⁻¹ ∧
    f0⁻¹ ≤ (mu f0)⁻¹ ∧ (1 - f0)⁻¹ ≤ (mu f0)⁻¹ := by
  have hg : 0 < 1 - f0 := by grind
  have hm := mu_pos hf0 hf1
  have a1 := div_le_div_den (a := 1) (by grind) hm (mu_le_left f0)
  have a2 := div_le_div_den (a := 1) (by grind) hm (mu_le_right f0)
  simp only [Rat.div_def, Rat.one_mul] at a1 a2
  exact ⟨Rat.mul_inv_cancel _ (by grind), Rat.mul_inv_cancel _ (by grind),
    Rat.inv_pos.mpr hf0, Rat.inv_pos.mpr hg, a1, a2⟩

/-- `x·u` lies within `±|x|·mi` when `0 < u ≤ mi`. -/
theorem lin_bound (x u mi : Rat) (hu : 0 < u) (hum : u ≤ mi) :
    -(qabs x * mi) ≤ x * u ∧ x * u ≤ qabs x * mi := by
  by_cases hx : 0 ≤ x
  · rw [qabs_of_nonneg hx]
    have a1 := Rat.mul_le_mul_of_nonneg_left hum hx
    have a2 := Rat.mul_nonneg hx (Rat.le_of_lt hu)
    grind
  · rw [qabs_of_nonpos (by grind)]
    have a1 := Rat.mul_le_mul_of_nonneg_left hum (show 0 ≤ -x by grind)
    have a2 := Rat.mul_nonneg (show 0 ≤ -x by grind) (Rat.le_of_lt hu)
    grind

/-- **W6 (continuous).** `|gammaCont a f0 − gammaCont b f0| ≤ |a − b| / mu f0`. -/
theorem W6_gammaCont_lipschitz (a b f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    qabs (gammaCont a f0 - gammaCont b f0) ≤ qabs (a - b) / mu f0 := by
  obtain ⟨i1, i2, i3, i4, i5, i6⟩ := inv_facts hf0 hf1
  have hm : 0 ≤ (mu f0)⁻¹ := by grind
  unfold gammaCont
  simp only [Rat.div_def]
  by_cases ha : 0 ≤ a <;> by_cases hb : 0 ≤ b
  · rw [ifPos ha, ifPos hb]
    have := lin_bound (a - b) _ _ i3 i5
    apply qabs_le_of <;> grind
  · rw [ifPos ha, ifNeg hb, qabs_of_nonneg (show 0 ≤ a - b by grind)]
    have := Rat.mul_le_mul_of_nonneg_left i5 ha
    have := Rat.mul_le_mul_of_nonneg_left i6 (show 0 ≤ -b by grind)
    have := Rat.mul_nonneg ha (Rat.le_of_lt i3)
    have := Rat.mul_nonneg ha hm
    have := Rat.mul_nonneg (show 0 ≤ -b by grind) (Rat.le_of_lt i4)
    have := Rat.mul_nonneg (show 0 ≤ -b by grind) hm
    apply qabs_le_of <;> grind
  · rw [ifNeg ha, ifPos hb, qabs_of_nonpos (show a - b ≤ 0 by grind)]
    have := Rat.mul_le_mul_of_nonneg_left i5 hb
    have := Rat.mul_le_mul_of_nonneg_left i6 (show 0 ≤ -a by grind)
    have := Rat.mul_nonneg hb (Rat.le_of_lt i3)
    have := Rat.mul_nonneg hb hm
    have := Rat.mul_nonneg (show 0 ≤ -a by grind) (Rat.le_of_lt i4)
    have := Rat.mul_nonneg (show 0 ≤ -a by grind) hm
    apply qabs_le_of <;> grind
  · rw [ifNeg ha, ifNeg hb, qabs_sub_comm a b]
    have := lin_bound (b - a) _ _ i4 i6
    apply qabs_le_of <;> grind

/-- The tent `T(f) = f/f0` for `f ≤ f0`, `(1 − f)/(1 − f0)` above, written with inverses. -/
def tent (f0 f : Rat) : Rat := if f ≤ f0 then f * f0⁻¹ else (1 - f) * (1 - f0)⁻¹

theorem gammaInt_tent (a f0 : Rat) : gammaInt a f0 = tent f0 (fract a) := by
  rw [gammaInt_eq]; unfold tent; simp only [Rat.div_def]

/-- On `[0, 1]`: `0 ≤ T f ≤ f·mi` and `T f ≤ (1 − f)·mi`. -/
theorem tent_facts {f0 : Rat} (hf0 : 0 < f0) (hf1 : f0 < 1) (f : Rat) (h0 : 0 ≤ f)
    (h1 : f ≤ 1) :
    0 ≤ tent f0 f ∧ tent f0 f ≤ f * (mu f0)⁻¹ ∧ tent f0 f ≤ (1 - f) * (mu f0)⁻¹ := by
  obtain ⟨i1, i2, i3, i4, i5, i6⟩ := inv_facts hf0 hf1
  have hm : 0 ≤ (mu f0)⁻¹ := by grind
  unfold tent
  by_cases hc : f ≤ f0
  · rw [ifPos hc]
    have := Rat.mul_nonneg h0 (Rat.le_of_lt i3)
    have := Rat.mul_le_mul_of_nonneg_left i5 h0
    have := Rat.mul_le_mul_of_nonneg_right hc (Rat.le_of_lt i3)
    have := Rat.mul_le_mul_of_nonneg_left i6 (show 0 ≤ 1 - f0 by grind)
    have := Rat.mul_le_mul_of_nonneg_right (show 1 - f0 ≤ 1 - f by grind) hm
    grind
  · rw [ifNeg hc]
    have := Rat.mul_nonneg (show 0 ≤ 1 - f by grind) (Rat.le_of_lt i4)
    have := Rat.mul_le_mul_of_nonneg_left i6 (show 0 ≤ 1 - f by grind)
    have := Rat.mul_le_mul_of_nonneg_right (show 1 - f ≤ 1 - f0 by grind) (Rat.le_of_lt i4)
    have := Rat.mul_le_mul_of_nonneg_left i5 (Rat.le_of_lt hf0)
    have := Rat.mul_le_mul_of_nonneg_right (show f0 ≤ f by grind) hm
    grind

/-- Within one unit interval the tent is `mi`-Lipschitz. -/
theorem tent_lip_same {f0 : Rat} (hf0 : 0 < f0) (hf1 : f0 < 1) (fa fb : Rat)
    (hab : fa ≤ fb) :
    qabs (tent f0 fa - tent f0 fb) ≤ (fb - fa) * (mu f0)⁻¹ := by
  obtain ⟨i1, i2, i3, i4, i5, i6⟩ := inv_facts hf0 hf1
  have hm : 0 ≤ (mu f0)⁻¹ := by grind
  unfold tent
  by_cases hb : fb ≤ f0
  · rw [ifPos (show fa ≤ f0 by grind), ifPos hb]
    have := lin_bound (fa - fb) _ _ i3 i5
    rw [qabs_of_nonpos (show fa - fb ≤ 0 by grind)] at this
    apply qabs_le_of <;> grind
  · by_cases ha : fa ≤ f0
    · rw [ifPos ha, ifNeg hb]
      have := Rat.mul_le_mul_of_nonneg_left i5 (show 0 ≤ f0 - fa by grind)
      have := Rat.mul_nonneg (show 0 ≤ f0 - fa by grind) (Rat.le_of_lt i3)
      have := Rat.mul_le_mul_of_nonneg_left i6 (show 0 ≤ fb - f0 by grind)
      have := Rat.mul_nonneg (show 0 ≤ fb - f0 by grind) (Rat.le_of_lt i4)
      have := Rat.mul_nonneg (show 0 ≤ f0 - fa by grind) hm
      have := Rat.mul_nonneg (show 0 ≤ fb - f0 by grind) hm
      apply qabs_le_of <;> grind
    · rw [ifNeg ha, ifNeg hb]
      have := lin_bound (fb - fa) _ _ i4 i6
      rw [qabs_of_nonneg (show 0 ≤ fb - fa by grind)] at this
      apply qabs_le_of <;> grind

/-- Across integers: with `⌊a⌋ < ⌊b⌋`, `|T(fract a) − T(fract b)| ≤ (b − a)·mi`. -/
theorem tent_lip_cross {f0 : Rat} (hf0 : 0 < f0) (hf1 : f0 < 1) (a b : Rat)
    (h : Rat.floor a < Rat.floor b) :
    qabs (tent f0 (fract a) - tent f0 (fract b)) ≤ (b - a) * (mu f0)⁻¹ := by
  obtain ⟨_, _, i3, _, i5, _⟩ := inv_facts hf0 hf1
  have hm : 0 ≤ (mu f0)⁻¹ := by grind
  have fa0 := fract_nonneg a
  have fa1 := fract_lt_one a
  have fb0 := fract_nonneg b
  have fb1 := fract_lt_one b
  obtain ⟨ta0, _, ta2⟩ := tent_facts hf0 hf1 (fract a) fa0 (Rat.le_of_lt fa1)
  obtain ⟨tb0, tb1, _⟩ := tent_facts hf0 hf1 (fract b) fb0 (Rat.le_of_lt fb1)
  have hn : ((Rat.floor a + 1 : Int) : Rat) ≤ ((Rat.floor b : Int) : Rat) :=
    Rat.intCast_le_intCast.mpr (by omega)
  rw [Rat.intCast_add] at hn
  have hd : 1 + fract b - fract a ≤ b - a := by unfold fract at *; grind
  have := Rat.mul_le_mul_of_nonneg_right hd hm
  have := Rat.mul_nonneg fb0 hm
  have := Rat.mul_nonneg (show 0 ≤ 1 - fract a by grind) hm
  apply qabs_le_of <;> grind

/-- **W6 (integer).** `|gammaInt a f0 − gammaInt b f0| ≤ |a − b| / mu f0`, also across
integers. -/
theorem W6_gammaInt_lipschitz (a b f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    qabs (gammaInt a f0 - gammaInt b f0) ≤ qabs (a - b) / mu f0 := by
  rw [gammaInt_tent, gammaInt_tent, Rat.div_def]
  have fa0 := fract_nonneg a
  have fa1 := fract_lt_one a
  have fb0 := fract_nonneg b
  have fb1 := fract_lt_one b
  have ha : a = (Rat.floor a : Rat) + fract a := by unfold fract; grind
  have hb : b = (Rat.floor b : Rat) + fract b := by unfold fract; grind
  by_cases hlt : Rat.floor a < Rat.floor b
  · have hn : ((Rat.floor a + 1 : Int) : Rat) ≤ ((Rat.floor b : Int) : Rat) :=
      Rat.intCast_le_intCast.mpr (by omega)
    rw [Rat.intCast_add] at hn
    rw [qabs_of_nonpos (show a - b ≤ 0 by grind)]
    have := tent_lip_cross hf0 hf1 a b hlt
    grind
  · by_cases hgt : Rat.floor b < Rat.floor a
    · have hn : ((Rat.floor b + 1 : Int) : Rat) ≤ ((Rat.floor a : Int) : Rat) :=
        Rat.intCast_le_intCast.mpr (by omega)
      rw [Rat.intCast_add] at hn
      rw [qabs_of_nonneg (show 0 ≤ a - b by grind), qabs_sub_comm]
      have := tent_lip_cross hf0 hf1 b a hgt
      grind
    · have heq : Rat.floor a = Rat.floor b := by omega
      have hd : a - b = fract a - fract b := by unfold fract; rw [heq]; grind
      rw [hd]
      by_cases hab : fract a ≤ fract b
      · rw [qabs_of_nonpos (show fract a - fract b ≤ 0 by grind)]
        have := tent_lip_same hf0 hf1 (fract a) (fract b) hab
        grind
      · rw [qabs_of_nonneg (show 0 ≤ fract a - fract b by grind), qabs_sub_comm]
        have := tent_lip_same hf0 hf1 (fract b) (fract a) (by grind)
        grind

/-- **W6** by the term's flag. -/
theorem W6_gamma_lipschitz (flag : Bool) (a b f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    qabs (gamma flag a f0 - gamma flag b f0) ≤ qabs (a - b) / mu f0 := by
  cases flag
  · exact W6_gammaCont_lipschitz a b f0 hf0 hf1
  · exact W6_gammaInt_lipschitz a b f0 hf0 hf1

/-- **W6b (integer).** `gammaInt a f0 ≥ 0`. -/
theorem W6b_gammaInt_nonneg (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    0 ≤ gammaInt a f0 := by
  rw [gammaInt_tent]
  exact (tent_facts hf0 hf1 (fract a) (fract_nonneg a) (Rat.le_of_lt (fract_lt_one a))).1

/-- **W6b (continuous).** `gammaCont a f0 ≥ 0`. -/
theorem W6b_gammaCont_nonneg (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    0 ≤ gammaCont a f0 := by
  unfold gammaCont
  by_cases ha : 0 ≤ a
  · rw [ifPos ha]; exact div_nonneg' ha hf0
  · rw [ifNeg ha]; exact div_nonneg' (by grind) (by grind)

/-- **W6b** by the term's flag. -/
theorem W6b_gamma_nonneg (flag : Bool) (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    0 ≤ gamma flag a f0 := by
  cases flag
  · exact W6b_gammaCont_nonneg a f0 hf0 hf1
  · exact W6b_gammaInt_nonneg a f0 hf0 hf1

/-! ## W6c: the cut as computed -/

/-- A term as the code sees it: the exact `a′` (unknown to the code), the computed `â` with
`|a′ − â| ≤ e`, the cut's coefficient `g`, the value `t` and the flag. -/
structure CTerm where
  a : Rat
  ahat : Rat
  e : Rat
  g : Rat
  t : Rat
  flag : Bool

/-- The exact term behind a computed one. -/
def CTerm.exact (τ : CTerm) : Term := ⟨τ.a, τ.t, τ.flag⟩

/-- A coefficient raised by `e / mu f0` above the γ of the computed entry is at least the γ of
the exact entry. -/
theorem raised_covers (flag : Bool) (a ahat e g f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (he : qabs (a - ahat) ≤ e) (hg : gamma flag ahat f0 + e / mu f0 ≤ g) :
    gamma flag a f0 ≤ g := by
  have h1 := W6_gamma_lipschitz flag a ahat f0 hf0 hf1
  have h2 := le_qabs (gamma flag a f0 - gamma flag ahat f0)
  have h3 := div_le_div_right (mu_pos hf0 hf1) he
  grind

/-- **W6c.** As W5, with computed `â_j`, `|a′_j − â_j| ≤ e_j`, and any coefficients
`g_j ≥ γ(â_j, f0) + e_j / mu f0` (γ by the term's flag): `Σ_j g_j·t_j ≥ 1 − δ / mu f0`. -/
theorem W6c_computed_cut (ts : List CTerm) (z : Int) (βstar βhat δ : Rat)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ ts, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hg : ∀ τ ∈ ts, gamma τ.flag τ.ahat (fract βhat) + τ.e / mu (fract βhat) ≤ τ.g)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) :
    1 - δ / mu (fract βhat) ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have hf1 := fract_lt_one βhat
  have h5 := W5_whole_row_cut (ts.map CTerm.exact) z βstar βhat δ
    (by intro x hx; rw [List.mem_map] at hx; obtain ⟨τ, hτ, rfl⟩ := hx; exact ht τ hτ)
    (by intro x hx; rw [List.mem_map] at hx; obtain ⟨τ, hτ, rfl⟩ := hx; exact hint τ hτ)
    (by rw [lsum_map]; exact hrow) hδ hf0
  rw [lsum_map] at h5
  have hle := lsum_le (fun τ : CTerm => gamma τ.exact.flag τ.exact.a (fract βhat) * τ.exact.t)
    (fun τ => τ.g * τ.t) ts (by
      intro τ hτ
      have := raised_covers τ.flag τ.a τ.ahat τ.e τ.g (fract βhat) hf0 hf1 (he τ hτ) (hg τ hτ)
      exact Rat.mul_le_mul_of_nonneg_right this (ht τ hτ))
  exact Rat.le_trans h5 hle

/-- **W10, with an intercept** (an addition, stronger than asked): no `g`, `c` with
`g·x + c ≥ e·|x|` for all rational `x`. -/
theorem W10b_no_line_with_intercept (e : Rat) (he : 0 < e) :
    ¬ ∃ g c : Rat, ∀ x : Rat, e * qabs x ≤ g * x + c := by
  intro ⟨g, c, hg⟩
  have hX0 : 0 ≤ (qabs c + 1) / e := div_nonneg' (by have := qabs_nonneg c; grind) he
  have hX : e * ((qabs c + 1) / e) = qabs c + 1 := by
    have := div_mul_cancel' (a := qabs c + 1) he; grind
  have h1 := hg ((qabs c + 1) / e)
  have h2 := hg (-((qabs c + 1) / e))
  rw [qabs_of_nonneg hX0] at h1
  rw [qabs_of_nonpos (by grind), show -(-((qabs c + 1) / e)) = (qabs c + 1) / e by grind] at h2
  have := le_qabs c
  grind

/-! # New in this file -/

/-! ## Helpers added for this file -/

theorem lsum_sub {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x - g x) = lsum xs f - lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_sub f g xs]; grind

theorem qabs_add3_le (a b c : Rat) : qabs (a + b + c) ≤ qabs a + qabs b + qabs c := by
  have h1 := qabs_add_le (a + b) c
  have h2 := qabs_add_le a b
  grind

/-! ## F1: the fraction, and the rounding of taking it (row CUT-05.11) -/

/-- **F1a.** For an integer `n` and `0 ≤ f < 1`: `fract (n + f) = f`. (Asked with `0 < f`;
`0 ≤ f` suffices.) -/
theorem F1a_fract_of_int_add (n : Int) (f : Rat) (h0 : 0 ≤ f) (h1 : f < 1) :
    fract ((n : Rat) + f) = f := by
  have h := floor_eq (x := (n : Rat) + f) (n := n) (by grind) (by grind)
  unfold fract; rw [h]; grind

/-- **F1b (the distance).** `|β* − β₀| ≤ δ₀` and `|β₀ − β̂| ≤ ρ` give `|β* − β̂| ≤ δ₀ + ρ`. -/
theorem F1b_distance (βstar β0 βhat δ0 ρ : Rat) (h0 : qabs (βstar - β0) ≤ δ0)
    (h1 : qabs (β0 - βhat) ≤ ρ) : qabs (βstar - βhat) ≤ δ0 + ρ := by
  have h := qabs_add_le (βstar - β0) (β0 - βhat)
  have e : βstar - β0 + (β0 - βhat) = βstar - βhat := by grind
  rw [e] at h; grind

/-- **F1b (the cut).** W6c with `β̂ := n + f`: any integer `n`, any `0 < f < 1` with
`|β₀ − (n + f)| ≤ ρ`, and `|β* − β₀| ≤ δ₀`; coefficients `g_j ≥ γ(â_j, f) + e_j / mu f`.
Then `Σ g_j·t_j ≥ 1 − (δ₀ + ρ) / mu f`. -/
theorem F1b_cut_any_fraction (ts : List CTerm) (z n : Int) (βstar β0 δ0 ρ f : Rat)
    (hf0 : 0 < f) (hf1 : f < 1)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ ts, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hg : ∀ τ ∈ ts, gamma τ.flag τ.ahat f + τ.e / mu f ≤ τ.g)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - β0) ≤ δ0) (hρ : qabs (β0 - ((n : Rat) + f)) ≤ ρ) :
    1 - (δ0 + ρ) / mu f ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have hfr := F1a_fract_of_int_add n f (Rat.le_of_lt hf0) hf1
  have h := W6c_computed_cut ts z βstar ((n : Rat) + f) (δ0 + ρ) ht hint he
    (by rw [hfr]; exact hg) hrow (F1b_distance _ _ _ _ _ hδ hρ) (by rw [hfr]; exact hf0)
  rw [hfr] at h
  exact h

/-- **F1c (the identity).** `d + r1 = high − ⌊high⌋` and `f + r2 = d + low` (exact remainders
of the two rounded operations) give `β₀ − (⌊high⌋ + f) = r1 + r2`, `β₀ = high + low`. -/
theorem F1c_two_remainders (high low d f r1 r2 : Rat)
    (h1 : d + r1 = high - (Rat.floor high : Rat)) (h2 : f + r2 = d + low) :
    (high + low) - ((Rat.floor high : Rat) + f) = r1 + r2 := by grind

/-- **F1c (the bound).** Hence `ρ = |r1| + |r2|` is enough. -/
theorem F1c_bound (high low d f r1 r2 : Rat)
    (h1 : d + r1 = high - (Rat.floor high : Rat)) (h2 : f + r2 = d + low) :
    qabs ((high + low) - ((Rat.floor high : Rat) + f)) ≤ qabs r1 + qabs r2 := by
  rw [F1c_two_remainders high low d f r1 r2 h1 h2]; exact qabs_add_le r1 r2

/-- **F1c (one remainder is not enough).** A concrete instance, which is also what IEEE
doubles compute (round to nearest even; checked outside Lean): `high = −(1/8 + 2⁻⁵⁴)`,
`low = −2⁻⁵⁸` (`high = fl(high + low)`), `⌊high⌋ = −1`, `d = fl(7/8 − 2⁻⁵⁴) = 7/8` (a tie,
to even), `r1 = −2⁻⁵⁴`, `f = fl(7/8 − 2⁻⁵⁸) = 7/8`, `r2 = −2⁻⁵⁸`: the gap is
`−(2⁻⁵⁴ + 2⁻⁵⁸)`, larger in magnitude than `|r1|`, than `|r2|`, and than `2⁻⁵⁴`. -/
theorem F1c_one_remainder_not_enough :
    let high : Rat := -(1 / 8 + 1 / 2 ^ 54)
    let low : Rat := -(1 / 2 ^ 58)
    let d : Rat := 7 / 8
    let f : Rat := 7 / 8
    let r1 : Rat := -(1 / 2 ^ 54)
    let r2 : Rat := -(1 / 2 ^ 58)
    Rat.floor high = -1 ∧ d + r1 = high - (Rat.floor high : Rat) ∧ f + r2 = d + low ∧
    0 < f ∧ f < 1 ∧
    (high + low) - ((Rat.floor high : Rat) + f) = -(1 / 2 ^ 54 + 1 / 2 ^ 58) ∧
    qabs r1 < qabs ((high + low) - ((Rat.floor high : Rat) + f)) ∧
    qabs r2 < qabs ((high + low) - ((Rat.floor high : Rat) + f)) ∧
    1 / 2 ^ 54 < qabs ((high + low) - ((Rat.floor high : Rat) + f)) := by
  decide +kernel

/-- **F1c (existence form).** There are rationals with both exact remainders and a gap
strictly larger in magnitude than each remainder alone. -/
theorem F1c_exists_instance :
    ∃ high low d f r1 r2 : Rat,
      d + r1 = high - (Rat.floor high : Rat) ∧ f + r2 = d + low ∧
      qabs r1 < qabs ((high + low) - ((Rat.floor high : Rat) + f)) ∧
      qabs r2 < qabs ((high + low) - ((Rat.floor high : Rat) + f)) := by
  obtain ⟨_, h1, h2, _, _, _, h3, h4, _⟩ := F1c_one_remainder_not_enough
  exact ⟨_, _, _, _, _, _, h1, h2, h3, h4⟩

/-- **F1d (bringing into range), with the remainder of the third operation defined like the
first two:** `f′ + r3 = f − k` (`f′ = fl(f − k)`). Then
`β₀ − ((⌊high⌋ + k) + f′) = r1 + r2 + r3`. -/
theorem F1d_bring_into_range (high low d f f' r1 r2 r3 : Rat) (k : Int)
    (h1 : d + r1 = high - (Rat.floor high : Rat)) (h2 : f + r2 = d + low)
    (h3 : f' + r3 = f - (k : Rat)) :
    (high + low) - (((Rat.floor high + k : Int) : Rat) + f') = r1 + r2 + r3 := by
  rw [Rat.intCast_add]; grind

/-- **F1d, with the sign convention of the task** (`f′ = f − k + r3`): the gap is
`r1 + r2 − r3`, NOT `r1 + r2 + r3` (see `F1d_task_sign_plus_is_false`). -/
theorem F1d_task_convention (high low d f f' r1 r2 r3 : Rat) (k : Int)
    (h1 : d + r1 = high - (Rat.floor high : Rat)) (h2 : f + r2 = d + low)
    (h3 : f' = f - (k : Rat) + r3) :
    (high + low) - (((Rat.floor high + k : Int) : Rat) + f') = r1 + r2 - r3 := by
  rw [Rat.intCast_add]; grind

/-- **F1d (refutation of the `+ r3` reading under the task's convention).** `high = 0`,
`low = −2⁻⁶⁰`, `d = 0`, `f = −2⁻⁶⁰` (both exact), `k = −1`, `f′ = fl(1 − 2⁻⁶⁰) = 1`, so
`f′ = f − k + r3` with `r3 = 2⁻⁶⁰`: the gap is `−2⁻⁶⁰ = r1 + r2 − r3 ≠ r1 + r2 + r3`.
(Note: the fraction "brought into [0, 1)" is here exactly 1.) -/
theorem F1d_task_sign_plus_is_false :
    let high : Rat := 0
    let low : Rat := -(1 / 2 ^ 60)
    let d : Rat := 0
    let f : Rat := -(1 / 2 ^ 60)
    let f' : Rat := 1
    let k : Int := -1
    let r1 : Rat := 0
    let r2 : Rat := 0
    let r3 : Rat := 1 / 2 ^ 60
    d + r1 = high - (Rat.floor high : Rat) ∧ f + r2 = d + low ∧ f' = f - (k : Rat) + r3 ∧
    (high + low) - (((Rat.floor high + k : Int) : Rat) + f') = r1 + r2 - r3 ∧
    (high + low) - (((Rat.floor high + k : Int) : Rat) + f') ≠ r1 + r2 + r3 := by
  decide +kernel

/-- **F1d (the bound).** Either convention: `|β₀ − ((⌊high⌋ + k) + f′)| ≤ |r1| + |r2| + |r3|`. -/
theorem F1d_bound (high low d f f' r1 r2 r3 : Rat) (k : Int)
    (h1 : d + r1 = high - (Rat.floor high : Rat)) (h2 : f + r2 = d + low)
    (h3 : f' + r3 = f - (k : Rat)) :
    qabs ((high + low) - (((Rat.floor high + k : Int) : Rat) + f'))
      ≤ qabs r1 + qabs r2 + qabs r3 := by
  rw [F1d_bring_into_range high low d f f' r1 r2 r3 k h1 h2 h3]
  exact qabs_add3_le r1 r2 r3

/-- **F1 (the whole computation of the fraction, and the cut on it).** The pair
`(high, low)` with `|β* − (high + low)| ≤ δ₀`; `d`, `f`, `f′` with their exact remainders
`r1`, `r2`, `r3` (`f′ + r3 = f − k`, `k` any integer); `0 < f′ < 1`; any
`ρ ≥ |r1| + |r2| + |r3|`. Then the cut with fraction `f′` and the right-hand side
`1 − (δ₀ + ρ) / mu f′` holds for coefficients `g_j ≥ γ(â_j, f′) + e_j / mu f′`. -/
theorem F1_pipeline (ts : List CTerm) (z k : Int) (βstar high low d f f' r1 r2 r3 δ0 ρ : Rat)
    (h1 : d + r1 = high - (Rat.floor high : Rat)) (h2 : f + r2 = d + low)
    (h3 : f' + r3 = f - (k : Rat)) (hρ : qabs r1 + qabs r2 + qabs r3 ≤ ρ)
    (hf0 : 0 < f') (hf1 : f' < 1)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ ts, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hg : ∀ τ ∈ ts, gamma τ.flag τ.ahat f' + τ.e / mu f' ≤ τ.g)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - (high + low)) ≤ δ0) :
    1 - (δ0 + ρ) / mu f' ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have hb := F1d_bound high low d f f' r1 r2 r3 k h1 h2 h3
  exact F1b_cut_any_fraction ts z (Rat.floor high + k) βstar (high + low) δ0 ρ f' hf0 hf1
    ht hint he hg hrow hδ (by grind)

/-! ## F2: the quotient of an elimination when its remainder is not exact (row CUT-05.10) -/

/-- **F2 (the quotient).** `α_k = entry + low + θ`, `|θ| ≤ err`, `a ≠ 0`, any `q̂`, and a
computed `rem` with `|entry − q̂·a − rem| ≤ u`:
`|α_k / a − q̂| ≤ (|rem| + u + |low| + err) / |a|`. -/
theorem F2_quotient (αk entry low θ err a qhat rem u : Rat) (hα : αk = entry + low + θ)
    (hθ : qabs θ ≤ err) (ha : a ≠ 0) (hrem : qabs (entry - qhat * a - rem) ≤ u) :
    qabs (αk / a - qhat) ≤ (qabs rem + u + qabs low + err) / qabs a := by
  have hp := qabs_pos_of_ne ha
  apply le_div_of_mul_le hp
  rw [← qabs_mul]
  have e : (αk / a - qhat) * a = rem + (entry - qhat * a - rem) + (low + θ) := by
    have := Rat.div_mul_cancel (a := αk) ha
    grind
  rw [e]
  have h1 := qabs_add3_le rem (entry - qhat * a - rem) (low + θ)
  have h2 := qabs_add_le low θ
  grind

/-- **F2 (in the row; all consequences of W3b, with any `ε′ ≥ ε`).** With
`ε = (|rem| + u + |low| + err) / |a_ik|` and the exact `q = α_k / a_ik`, for every `ε′ ≥ ε`:
`|q − q̂| ≤ ε′`; every entry `|α_j(ρ − q·e_i) − (α̂_j − q̂·a_ij)| ≤ e_j + ε′·|a_ij|`; the
logical of row `i`: `|(−ρ_i + q) − (−ρ_i + q̂)| ≤ ε′`; and `α_k(ρ − q·e_i) = 0`. -/
theorem F2_computed_quotient {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (i : Fin m) (k : Fin n) (entry low θ err qhat rem u ε' : Rat)
    (hα : alpha A ρ k = entry + low + θ) (hθ : qabs θ ≤ err) (hpiv : A i k ≠ 0)
    (hrem : qabs (entry - qhat * A i k - rem) ≤ u)
    (hε' : (qabs rem + u + qabs low + err) / qabs (A i k) ≤ ε') :
    let q := alpha A ρ k / A i k
    qabs (q - qhat) ≤ ε' ∧
    (∀ (j : Fin n) (ahat ej : Rat), qabs (alpha A ρ j - ahat) ≤ ej →
      qabs (alpha A (rhoStep ρ i q) j - (ahat - qhat * A i j)) ≤ ej + ε' * qabs (A i j)) ∧
    qabs ((logical ρ i + q) - (logical ρ i + qhat)) ≤ ε' ∧
    alpha A (rhoStep ρ i q) k = 0 := by
  intro q
  have hq : qabs (q - qhat) ≤ ε' :=
    Rat.le_trans (F2_quotient _ entry low θ err _ qhat rem u hα hθ hpiv hrem) hε'
  exact ⟨hq, fun j ahat ej hj => W3b_entries A ρ i q qhat ε' hq j ahat ej hj,
    W3b_logical (ρ i) q qhat ε' hq, W3_eliminates A ρ i k hpiv⟩

/-- **F2 (addition: the stored entry).** If the code stores the moved entry as a pair
`(v′, low′)` within `λ` of `α̂_j − q̂·a_ij` (its product and sum remainders, what the low part
loses), the exact entry of the new row is within `e_j + ε′·|a_ij| + λ` of `v′ + low′`. -/
theorem F2_stored_entry (αnew ahat qhat aij ej ε' v' low' lam : Rat)
    (h : qabs (αnew - (ahat - qhat * aij)) ≤ ej + ε' * qabs aij)
    (hs : qabs ((ahat - qhat * aij) - (v' + low')) ≤ lam) :
    qabs (αnew - (v' + low')) ≤ ej + ε' * qabs aij + lam := by
  have e : αnew - (v' + low') = (αnew - (ahat - qhat * aij)) + ((ahat - qhat * aij) - (v' + low')) := by
    grind
  rw [e]
  have := qabs_add_le (αnew - (ahat - qhat * aij)) ((ahat - qhat * aij) - (v' + low'))
  grind

/-- **F2 (the `u` term is needed; the row's ε omits it).** `a = fl(1/3)`,
`entry = 2⁻¹⁰⁷⁴`, `q̂ = fl(entry / a) = 3·2⁻¹⁰⁷⁴`, and the FMA's `rem = fl(entry − q̂·a) = 0`
(the exact remainder is `2⁻¹¹²⁸`, below the least subnormal), `low = err = θ = 0`,
`u = 2⁻¹⁰⁷⁴` (the product `q̂·a` is below `2⁻⁹⁶⁸`). The hypothesis of F2 holds, and
`|α_k / a − q̂| > 0 = (|rem| + |low| + err) / |a|`: without `u` the bound is false. -/
theorem F2_u_is_needed :
    let a : Rat := 6004799503160661 / 2 ^ 54
    let entry : Rat := 1 / 2 ^ 1074
    let qhat : Rat := 3 / 2 ^ 1074
    let rem : Rat := 0
    let u : Rat := 1 / 2 ^ 1074
    a ≠ 0 ∧ qabs (entry - qhat * a - rem) ≤ u ∧
    entry - qhat * a = 1 / 2 ^ 1128 ∧
    ¬ qabs (entry / a - qhat) ≤ (qabs rem + qabs 0 + 0) / qabs a ∧
    qabs (entry / a - qhat) ≤ (qabs rem + u + qabs 0 + 0) / qabs a := by
  decide +kernel

/-- **F2b (the quotient as a pair).** `q̂ = q1 + q2` with `rem1 = entry − q1·a` and
`rem2 = rem1 + low − q2·a` exactly: `α_k / a − q̂ = (rem2 + θ) / a`, so
`ε = (|rem2| + err) / |a|` suffices. -/
theorem F2b_pair (αk entry low θ err a q1 q2 rem1 rem2 : Rat) (hα : αk = entry + low + θ)
    (hθ : qabs θ ≤ err) (ha : a ≠ 0) (h1 : rem1 = entry - q1 * a)
    (h2 : rem2 = rem1 + low - q2 * a) :
    αk / a - (q1 + q2) = (rem2 + θ) / a ∧
    qabs (αk / a - (q1 + q2)) ≤ (qabs rem2 + err) / qabs a := by
  have hinv := Rat.mul_inv_cancel a ha
  have e : αk / a - (q1 + q2) = (rem2 + θ) / a := by
    simp only [Rat.div_def]
    have : αk * a⁻¹ - (q1 + q2) * (a * a⁻¹) = (rem2 + θ) * a⁻¹ := by
      rw [show αk = rem2 + θ + (q1 + q2) * a by grind]; grind
    grind
  refine ⟨e, ?_⟩
  have hp := qabs_pos_of_ne ha
  apply le_div_of_mul_le hp
  rw [← qabs_mul]
  have e2 : (αk / a - (q1 + q2)) * a = rem2 + θ := by
    have := Rat.div_mul_cancel (a := αk) ha
    grind
  rw [e2]
  have := qabs_add_le rem2 θ
  grind

/-- **F2b in the row.** The consequences of W3b with `ε′ ≥ (|rem2| + err) / |a_ik|`. -/
theorem F2b_computed_quotient {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (i : Fin m) (k : Fin n) (entry low θ err q1 q2 rem1 rem2 ε' : Rat)
    (hα : alpha A ρ k = entry + low + θ) (hθ : qabs θ ≤ err) (hpiv : A i k ≠ 0)
    (h1 : rem1 = entry - q1 * A i k) (h2 : rem2 = rem1 + low - q2 * A i k)
    (hε' : (qabs rem2 + err) / qabs (A i k) ≤ ε') :
    let q := alpha A ρ k / A i k
    qabs (q - (q1 + q2)) ≤ ε' ∧
    (∀ (j : Fin n) (ahat ej : Rat), qabs (alpha A ρ j - ahat) ≤ ej →
      qabs (alpha A (rhoStep ρ i q) j - (ahat - (q1 + q2) * A i j))
        ≤ ej + ε' * qabs (A i j)) ∧
    qabs ((logical ρ i + q) - (logical ρ i + (q1 + q2))) ≤ ε' ∧
    alpha A (rhoStep ρ i q) k = 0 := by
  intro q
  have hq : qabs (q - (q1 + q2)) ≤ ε' :=
    Rat.le_trans (F2b_pair _ entry low θ err _ q1 q2 rem1 rem2 hα hθ hpiv h1 h2).2 hε'
  exact ⟨hq, fun j ahat ej hj => W3b_entries A ρ i q (q1 + q2) ε' hq j ahat ej hj,
    W3b_logical (ρ i) q (q1 + q2) ε' hq, W3_eliminates A ρ i k hpiv⟩

/-! ## F3: back-substitution is an identity (rows CUT-06.1, CUT-06.2; §6.5 step 4) -/

/-- What a term is measured on: structural column `k` or the logical of row `i`. -/
inductive Var (n m : Nat)
  | str (k : Fin n)
  | log (i : Fin m)

/-- A term of the shifted cut: its variable, the side (`atUpper`), the bound `b`, and `γ`. -/
structure BTerm (n m : Nat) where
  var : Var n m
  atUpper : Bool
  b : Rat
  g : Rat

/-- `σ = +1` at lower, `−1` at upper. -/
def sgn (up : Bool) : Rat := if up then -1 else 1

/-- The value `v` of a variable: `x_k`, or `s_i = Σ_k a_ik·x_k`. -/
def value {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat) : Var n m → Rat
  | .str k => x k
  | .log i => act A x i

/-- `t = v − b` at lower, `b − v` at upper. -/
def BTerm.t {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat) (τ : BTerm n m) : Rat :=
  if τ.atUpper then τ.b - value A x τ.var else value A x τ.var - τ.b

/-- What a term gives to structural column `k`: `σ·γ` on its own column, `σ·γ·a_ik` through a
logical. -/
def contrib {m n : Nat} (A : Fin m → Fin n → Rat) (τ : BTerm n m) (k : Fin n) : Rat :=
  match τ.var with
  | .str k0 => if k = k0 then sgn τ.atUpper * τ.g else 0
  | .log i => sgn τ.atUpper * τ.g * A i k

/-- `c_k = Σ_{structural terms on k} σ_j·γ_j + Σ_{logical terms on i} σ_j·γ_j·a_ik`. -/
def coef {m n : Nat} (A : Fin m → Fin n → Rat) (ts : List (BTerm n m)) (k : Fin n) : Rat :=
  lsum ts (fun τ => contrib A τ k)

/-- `C = Σ_j σ_j·γ_j·b_j`. -/
def const {n m : Nat} (ts : List (BTerm n m)) : Rat :=
  lsum ts (fun τ => sgn τ.atUpper * τ.g * τ.b)

theorem contrib_sum {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat) (τ : BTerm n m) :
    sumN n (fun k => contrib A τ k * x k) = sgn τ.atUpper * τ.g * value A x τ.var := by
  rcases τ with ⟨var, up, b, g⟩
  cases var with
  | str k0 =>
    simp only [contrib, value]
    have e : (fun k => (if k = k0 then sgn up * g else 0) * x k) =
        (fun k => if k = k0 then sgn up * g * x k else 0) := by
      funext k; by_cases h : k = k0 <;> simp [h]
    rw [e, sumN_single n k0 (fun k => sgn up * g * x k)]
  | log i =>
    simp only [contrib, value, act]
    have e : (fun k => sgn up * g * A i k * x k) = (fun k => (sgn up * g) * (A i k * x k)) := by
      funext k; grind
    rw [e, sumN_mul]

theorem coef_sum {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat) :
    ∀ (ts : List (BTerm n m)),
    sumN n (fun k => coef A ts k * x k) = lsum ts (fun τ => sgn τ.atUpper * τ.g * value A x τ.var)
  | [] => by
    simp only [coef, lsum]
    have e : (fun _ : Fin n => (0 : Rat) * 0) = (fun _ => 0) := by funext k; grind
    have e2 : (fun k : Fin n => (0 : Rat) * x k) = (fun _ => 0) := by funext k; grind
    rw [e2, sumN_zero]
  | τ :: ts => by
    simp only [coef, lsum]
    have e : (fun k => (contrib A τ k + lsum ts (fun τ => contrib A τ k)) * x k) =
        (fun k => contrib A τ k * x k + coef A ts k * x k) := by
      funext k; simp only [coef]; grind
    rw [e, sumN_add, contrib_sum, coef_sum A x ts]

theorem term_t {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat) (τ : BTerm n m) :
    τ.g * τ.t A x = sgn τ.atUpper * τ.g * value A x τ.var - sgn τ.atUpper * τ.g * τ.b := by
  unfold BTerm.t sgn
  cases τ.atUpper <;> simp <;> grind

/-- **F3a.** `Σ_j γ_j·t_j = Σ_k c_k·x_k − C` at every `x` (an identity; no feasibility). -/
theorem F3a_substitution_identity {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat)
    (ts : List (BTerm n m)) :
    lsum ts (fun τ => τ.g * τ.t A x) = sumN n (fun k => coef A ts k * x k) - const ts := by
  rw [coef_sum]
  unfold const
  rw [← lsum_sub]
  have e : (fun τ : BTerm n m => τ.g * τ.t A x) =
      (fun τ => sgn τ.atUpper * τ.g * value A x τ.var - sgn τ.atUpper * τ.g * τ.b) := by
    funext τ; exact term_t A x τ
  rw [e]

/-- **F3b.** Hence `Σ_j γ_j·t_j ≥ r` iff `Σ_k c_k·x_k ≥ r + C`, at every `x`. -/
theorem F3b_cut_equivalent {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat)
    (ts : List (BTerm n m)) (r : Rat) :
    r ≤ lsum ts (fun τ => τ.g * τ.t A x) ↔ r + const ts ≤ sumN n (fun k => coef A ts k * x k) := by
  rw [F3a_substitution_identity]
  constructor <;> intro h <;> grind

/-- **F3 (addition: the test numbers of CUT-06.1).** `2·t₁ + 3·t₂ ≥ 1`, `x₁` at lower 1, `x₂`
at upper 4: coefficients `2`, `−3`, right-hand side `1 + C = −9`. -/
theorem F3_test_CUT_06_1 :
    let A : Fin 0 → Fin 2 → Rat := fun i _ => i.elim0
    let ts : List (BTerm 2 0) := [⟨.str 0, false, 1, 2⟩, ⟨.str 1, true, 4, 3⟩]
    coef A ts 0 = 2 ∧ coef A ts 1 = -3 ∧ 1 + const ts = -9 := by
  decide +kernel

/-- **F3 (addition: the test numbers of CUT-06.2).** The logical of `x + y ≤ 4` at upper with
`γ = 2`: `−2x − 2y ≥ 1 + C = −7`. -/
theorem F3_test_CUT_06_2 :
    let A : Fin 1 → Fin 2 → Rat := fun _ _ => 1
    let ts : List (BTerm 2 1) := [⟨.log 0, true, 4, 2⟩]
    coef A ts 0 = -2 ∧ coef A ts 1 = -2 ∧ 1 + const ts = -7 := by
  decide +kernel

/-- **F3 (addition: the double nearest to 1/10, for CUT-06.1 and CUT-06.2).**
`g = 3602879701896397 / 2⁵⁵` lies, like `1/10`, in the binade `[1/16, 1/8)`, where the doubles
are `m / 2⁵⁶` with `2⁵² ≤ m < 2⁵³`; written so, `g = 7205759403792794 / 2⁵⁶` (the numerator
over `2⁵⁵` is below `2⁵²`: it is not a mantissa there).  `g − 1/10 = 1 / (5·2⁵⁵)` (0.4 of a
spacing), and both neighbours `(7205759403792794 ± 1) / 2⁵⁶` are farther from `1/10`. -/
theorem F3_tenth_is_the_nearest_double :
    let g : Rat := 3602879701896397 / 2 ^ 55
    g = 7205759403792794 / 2 ^ 56 ∧
    (1 / 16 : Rat) ≤ g ∧ g < 1 / 8 ∧ (1 / 16 : Rat) ≤ 1 / 10 ∧ (1 / 10 : Rat) < 1 / 8 ∧
    2 ^ 52 ≤ 7205759403792794 ∧ 7205759403792794 < 2 ^ 53 ∧
    g - 1 / 10 = 1 / (5 * 2 ^ 55) ∧
    qabs (g - 1 / 10) < qabs ((7205759403792794 - 1) / 2 ^ 56 - 1 / 10) ∧
    qabs (g - 1 / 10) < qabs ((7205759403792794 + 1) / 2 ^ 56 - 1 / 10) := by
  decide +kernel

/-- **F3 (addition: the remainder of CUT-06.1).**  With `g` the double nearest to `1/10`,
`3·g = 10808639105689191 / 2⁵⁵` lies in `[1/4, 1/2)`, where the doubles are `m / 2⁵⁴` with
`2⁵² ≤ m < 2⁵³`; it is exactly the midpoint of `5404319552844595 / 2⁵⁴` (odd mantissa) and
`5404319552844596 / 2⁵⁴` (even), so nearest-even rounds to the upper one
(`0x1.3333333333334p-2`), and the remainder `3·g − fl(3·g)` is `−2⁻⁵⁵`, of magnitude `2⁻⁵⁵`. -/
theorem F3_test_CUT_06_1_remainder :
    let g : Rat := 3602879701896397 / 2 ^ 55
    let lo : Rat := 5404319552844595 / 2 ^ 54
    let hi : Rat := 5404319552844596 / 2 ^ 54
    3 * g = 10808639105689191 / 2 ^ 55 ∧
    (1 / 4 : Rat) ≤ 3 * g ∧ 3 * g < 1 / 2 ∧
    2 ^ 52 ≤ 5404319552844595 ∧ 5404319552844596 < 2 ^ 53 ∧
    lo < 3 * g ∧ 3 * g < hi ∧ 3 * g = (lo + hi) / 2 ∧
    5404319552844596 % 2 = 0 ∧ 5404319552844595 % 2 = 1 ∧
    3 * g - hi = -1 / 2 ^ 55 ∧ qabs (3 * g - hi) = 1 / 2 ^ 55 := by
  decide +kernel

/-- **F3 (addition: the remainder of CUT-06.2).**  The same number read as the row's
`coefficientError` of `x` for the logical of `3x + y ≤ 4`: `γ·a` with `γ = g`, `a = 3`, rounded
to nearest-even (`F3_test_CUT_06_1_remainder`), leaves a remainder of magnitude `2⁻⁵⁵`. -/
theorem F3_test_CUT_06_2_remainder :
    let γ : Rat := 3602879701896397 / 2 ^ 55
    let a : Rat := 3
    qabs (γ * a - 5404319552844596 / 2 ^ 54) = 1 / 2 ^ 55 := by
  have h := F3_test_CUT_06_1_remainder
  simp only at h ⊢
  rw [Rat.mul_comm]
  exact h.2.2.2.2.2.2.2.2.2.2.2

/-! ## F4: the rounding of the substitution goes to the weak side (row CUT-06.4) -/

/-- The cost of a coefficient moved up by `d ≥ 0` about `x ≥ l`: `d·x ≥ −d·max(0, −l)`. -/
theorem moved_up (d x l : Rat) (hd : 0 ≤ d) (hx : l ≤ x) : -(d * max 0 (-l)) ≤ d * x := by
  have h1 := Rat.mul_nonneg hd (show 0 ≤ x - l by grind)
  rw [Rat.max_def]
  split
  · have h2 := Rat.mul_nonneg hd (show 0 ≤ -l by grind); grind
  · have h2 := Rat.mul_nonneg hd (show 0 ≤ l by grind); grind

/-- The cost of a coefficient moved down by `d ≥ 0` about `x ≤ u`: `−d·x ≥ −d·max(0, u)`. -/
theorem moved_down (d x u : Rat) (hd : 0 ≤ d) (hx : x ≤ u) : -(d * max 0 u) ≤ -(d * x) := by
  have h1 := Rat.mul_nonneg hd (show 0 ≤ u - x by grind)
  rw [Rat.max_def]
  split
  · grind
  · have h2 := Rat.mul_nonneg hd (show 0 ≤ -u by grind); grind

/-- **F4a, general form (any `c′ ≥ ĉ + E`, e.g. `ĉ + E` rounded upward).** With `x ≥ l` and
the exact cut `R + c·x ≥ L` (`R` the rest of the left side):
`R + c′·x ≥ L − (c′ − ĉ + E)·max(0, −l)`. -/
theorem F4a_lower_rounded (R c chat E c' x l L : Rat) (hE : qabs (c - chat) ≤ E)
    (hc' : chat + E ≤ c') (hx : l ≤ x) (hcut : L ≤ R + c * x) :
    L - (c' - chat + E) * max 0 (-l) ≤ R + c' * x := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hE
  have hm : 0 ≤ max 0 (-l) := by rw [Rat.max_def]; split <;> grind
  have h1 := moved_up (c' - c) x l (by grind) hx
  have h2 := Rat.mul_le_mul_of_nonneg_right (show c' - c ≤ c' - chat + E by grind) hm
  have h3 : (c' - c) * x = c' * x - c * x := by grind
  grind

/-- **F4a (as asked).** `c′ = ĉ + E`: the cut holds once its right-hand side falls by
`2·E·max(0, −l)`. -/
theorem F4a_lower (R c chat E x l L : Rat) (hE : qabs (c - chat) ≤ E) (hx : l ≤ x)
    (hcut : L ≤ R + c * x) :
    L - 2 * E * max 0 (-l) ≤ R + (chat + E) * x := by
  have h := F4a_lower_rounded R c chat E (chat + E) x l L hE Rat.le_refl hx hcut
  have e : (chat + E - chat + E) * max 0 (-l) = 2 * E * max 0 (-l) := by grind
  rw [e] at h; exact h

/-- **F4b, general form (any `c′ ≤ ĉ − E`).** With `x ≤ u`:
`R + c′·x ≥ L − (ĉ + E − c′)·max(0, u)`. -/
theorem F4b_upper_rounded (R c chat E c' x u L : Rat) (hE : qabs (c - chat) ≤ E)
    (hc' : c' ≤ chat - E) (hx : x ≤ u) (hcut : L ≤ R + c * x) :
    L - (chat + E - c') * max 0 u ≤ R + c' * x := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hE
  have hm : 0 ≤ max 0 u := by rw [Rat.max_def]; split <;> grind
  have h1 := moved_down (c - c') x u (by grind) hx
  have h2 := Rat.mul_le_mul_of_nonneg_right (show c - c' ≤ chat + E - c' by grind) hm
  have h3 : (c - c') * x = c * x - c' * x := by grind
  grind

/-- **F4b (as asked).** `c′ = ĉ − E`: the right-hand side falls by `2·E·max(0, u)`. -/
theorem F4b_upper (R c chat E x u L : Rat) (hE : qabs (c - chat) ≤ E) (hx : x ≤ u)
    (hcut : L ≤ R + c * x) :
    L - 2 * E * max 0 u ≤ R + (chat - E) * x := by
  have h := F4b_upper_rounded R c chat E (chat - E) x u L hE Rat.le_refl hx hcut
  have e : (chat + E - (chat - E)) * max 0 u = 2 * E * max 0 u := by grind
  rw [e] at h; exact h

/-- **F4a with the coefficient rounded upward: `2·E·max(0, −l)` is then NOT enough.** `c = 0`,
`ĉ = 1`, `E = 1`, `c′ = 3 > ĉ + E`, `l = x = −1`, `R = L = 0`: the exact cut holds
(`0 ≥ 0`), and `0 − 2·1·1 = −2 > −3 = c′·x`. The general form charges `(c′ − ĉ + E)·1 = 3`. -/
theorem F4a_rounded_coefficient_needs_its_own_cost :
    let c : Rat := 0
    let chat : Rat := 1
    let E : Rat := 1
    let c' : Rat := 3
    let l : Rat := -1
    let x : Rat := -1
    qabs (c - chat) ≤ E ∧ chat + E ≤ c' ∧ l ≤ x ∧ (0 : Rat) ≤ 0 + c * x ∧
    ¬ ((0 : Rat) - 2 * E * max 0 (-l) ≤ 0 + c' * x) ∧
    (0 : Rat) - (c' - chat + E) * max 0 (-l) ≤ 0 + c' * x := by
  decide +kernel

/-- A column of the substituted cut: how its coefficient is moved. -/
inductive Move
  | keep
  | up (l : Rat)
  | down (u : Rat)

/-- A column: exact `c`, computed `ĉ`, error bound `E`, stored coefficient `c′`, value `x`. -/
structure SCol where
  c : Rat
  chat : Rat
  E : Rat
  c' : Rat
  x : Rat
  move : Move

/-- What the move asks for. `keep`: `E = 0` and `c′ = ĉ`. `up l`: `c′ ≥ ĉ + E`, `x ≥ l`.
`down u`: `c′ ≤ ĉ − E`, `x ≤ u`. Always `|c − ĉ| ≤ E`. -/
def SCol.OK (s : SCol) : Prop :=
  qabs (s.c - s.chat) ≤ s.E ∧
  match s.move with
  | .keep => s.E = 0 ∧ s.c' = s.chat
  | .up l => s.chat + s.E ≤ s.c' ∧ l ≤ s.x
  | .down u => s.c' ≤ s.chat - s.E ∧ s.x ≤ u

/-- The right-hand side a move costs (general: with the stored coefficient). -/
def SCol.cost (s : SCol) : Rat :=
  match s.move with
  | .keep => 0
  | .up l => (s.c' - s.chat + s.E) * max 0 (-l)
  | .down u => (s.chat + s.E - s.c') * max 0 u

/-- The cost as asked (`2·E·max(0, −l)`, `2·E·max(0, u)`): equal to `cost` when
`c′ = ĉ ± E` exactly. -/
def SCol.cost2 (s : SCol) : Rat :=
  match s.move with
  | .keep => 0
  | .up l => 2 * s.E * max 0 (-l)
  | .down u => 2 * s.E * max 0 u

/-- `c′` is exactly `ĉ`, `ĉ + E` or `ĉ − E`, by the move. -/
def SCol.Exact (s : SCol) : Prop :=
  match s.move with
  | .keep => True
  | .up _ => s.c' = s.chat + s.E
  | .down _ => s.c' = s.chat - s.E

theorem col_move (s : SCol) (h : s.OK) : s.c * s.x - s.cost ≤ s.c' * s.x := by
  obtain ⟨hE, hm⟩ := h
  rcases s with ⟨c, chat, E, c', x, mv⟩
  cases mv with
  | keep =>
    simp only [SCol.cost]
    simp only at hm hE
    obtain ⟨h0, h1⟩ := hm
    obtain ⟨e1, e2⟩ := qabs_le_elim hE
    have : c = c' := by grind
    rw [this]; grind
  | up l =>
    simp only [SCol.cost]
    simp only at hm hE
    have := F4a_lower_rounded 0 c chat E c' x l (c * x) hE hm.1 hm.2 (by grind)
    grind
  | down u =>
    simp only [SCol.cost]
    simp only at hm hE
    have := F4b_upper_rounded 0 c chat E c' x u (c * x) hE hm.1 hm.2 (by grind)
    grind

theorem cost_exact (s : SCol) (h : s.Exact) : s.cost = s.cost2 := by
  rcases s with ⟨c, chat, E, c', x, mv⟩
  cases mv with
  | keep => rfl
  | up l => simp only [SCol.Exact] at h; simp only [SCol.cost, SCol.cost2]; rw [h]; grind
  | down u => simp only [SCol.Exact] at h; simp only [SCol.cost, SCol.cost2]; rw [h]; grind

/-- **F4c, general form (any stored coefficients on the weak side).** The exact cut
`Σ_k c_k·x_k ≥ L`, `|L − L̂| ≤ E_c`, every column moved as `OK` says: for any `D ≥ 0` and any
`R′ ≤ L̂ − E_c − Σ_k cost_k − D`: `Σ_k c′_k·x_k ≥ R′`. -/
theorem F4c_all_columns_rounded (cs : List SCol) (L Lhat Ec D R' : Rat)
    (hok : ∀ s ∈ cs, s.OK) (hcut : L ≤ lsum cs (fun s => s.c * s.x))
    (hL : qabs (L - Lhat) ≤ Ec) (hD : 0 ≤ D)
    (hR : R' ≤ Lhat - Ec - lsum cs (fun s => s.cost) - D) :
    R' ≤ lsum cs (fun s => s.c' * s.x) := by
  have h1 := lsum_le (fun s : SCol => s.c * s.x - s.cost) (fun s => s.c' * s.x) cs
    (fun s hs => col_move s (hok s hs))
  rw [lsum_sub] at h1
  obtain ⟨e1, e2⟩ := qabs_le_elim hL
  grind

/-- **F4c (as asked).** Every column kept (`E = 0`), or moved to exactly `ĉ + E` (F4a) or
`ĉ − E` (F4b): `Σ_k c′_k·x_k ≥ L̂ − E_c − Σ_{F4a} 2·E_k·max(0, −l_k) − Σ_{F4b} 2·E_k·max(0, u_k)`,
and so is every `R′` at most that less any `D ≥ 0`. -/
theorem F4c_all_columns (cs : List SCol) (L Lhat Ec D R' : Rat)
    (hok : ∀ s ∈ cs, s.OK) (hex : ∀ s ∈ cs, s.Exact)
    (hcut : L ≤ lsum cs (fun s => s.c * s.x)) (hL : qabs (L - Lhat) ≤ Ec) (hD : 0 ≤ D)
    (hR : R' ≤ Lhat - Ec - lsum cs (fun s => s.cost2) - D) :
    R' ≤ lsum cs (fun s => s.c' * s.x) := by
  have e : lsum cs (fun s => s.cost) = lsum cs (fun s => s.cost2) := by
    have h1 := lsum_le (fun s : SCol => s.cost) (fun s => s.cost2) cs
      (fun s hs => by rw [cost_exact s (hex s hs)]; exact Rat.le_refl)
    have h2 := lsum_le (fun s : SCol => s.cost2) (fun s => s.cost) cs
      (fun s hs => by rw [cost_exact s (hex s hs)]; exact Rat.le_refl)
    grind
  exact F4c_all_columns_rounded cs L Lhat Ec D R' hok hcut hL hD (by rw [e]; exact hR)

/-- **F4d (the factor 2 is needed, and it is attained).** One column with `l = −1`, the
point `x = −1`; the exact `c = 0` and the cut `0·x ≥ 0` (valid at every point); `ĉ = 1`,
`E = 1`, `c′ = ĉ + E = 2`. Lowered by `E·max(0, −l) = 1` only, the right-hand side is `−1`,
and `c′·x = −2` violates it; lowered by `2·E·max(0, −l) = 2` it holds with equality. -/
theorem F4d_factor_two_needed :
    let c : Rat := 0
    let chat : Rat := 1
    let E : Rat := 1
    let l : Rat := -1
    let x : Rat := -1
    let L : Rat := 0
    qabs (c - chat) ≤ E ∧ l ≤ x ∧ L ≤ c * x ∧
    ¬ (L - E * max 0 (-l) ≤ (chat + E) * x) ∧
    L - 2 * E * max 0 (-l) = (chat + E) * x := by
  decide +kernel

/-- **F4d (mirrored, about an upper bound).** `u = 1`, `x = 1`, `c = 0`, `ĉ = −1`, `E = 1`,
`c′ = ĉ − E = −2`: lowered by `E·max(0, u) = 1` the cut fails; by `2·E·max(0, u)` it holds
with equality. -/
theorem F4d_factor_two_needed_upper :
    let c : Rat := 0
    let chat : Rat := -1
    let E : Rat := 1
    let u : Rat := 1
    let x : Rat := 1
    let L : Rat := 0
    qabs (c - chat) ≤ E ∧ x ≤ u ∧ L ≤ c * x ∧
    ¬ (L - E * max 0 u ≤ (chat - E) * x) ∧
    L - 2 * E * max 0 u = (chat - E) * x := by
  decide +kernel

/-- **F4e (a rounded coefficient on a free column cannot be repaired).** For `E > 0` there
are no `c′`, `R` with `c′·x ≥ c·x − R` for every rational `x` and every `c` with
`|c − ĉ| ≤ E` (already the two ends `c = ĉ ± E` defeat every choice). Through `W10b`. -/
theorem F4e_free_column (chat E : Rat) (hE : 0 < E) :
    ¬ ∃ c' R : Rat, ∀ c x : Rat, qabs (c - chat) ≤ E → c * x - R ≤ c' * x := by
  intro ⟨c', R, h⟩
  apply W10b_no_line_with_intercept E hE
  refine ⟨c' - chat, R, fun x => ?_⟩
  by_cases hx : 0 ≤ x
  · have := h (chat + E) x (by rw [show chat + E - chat = E by grind,
      qabs_of_nonneg (Rat.le_of_lt hE)]; exact Rat.le_refl)
    rw [qabs_of_nonneg hx]; grind
  · have := h (chat - E) x (by rw [show chat - E - chat = -E by grind, qabs_neg,
      qabs_of_nonneg (Rat.le_of_lt hE)]; exact Rat.le_refl)
    rw [qabs_of_nonpos (by grind)]; grind

/-- **F4e (the same, as "for every repair there is a failing point").** For every `c′`, `R`
there are `c` with `|c − ĉ| ≤ E` and `x` with `c′·x < c·x − R`. -/
theorem F4e_every_repair_fails (chat E : Rat) (hE : 0 < E) (c' R : Rat) :
    ∃ c x : Rat, qabs (c - chat) ≤ E ∧ c' * x < c * x - R := by
  apply Classical.byContradiction
  intro hno
  apply F4e_free_column chat E hE
  refine ⟨c', R, fun c x hc => ?_⟩
  apply Classical.byContradiction
  intro hlt
  exact hno ⟨c, x, hc, by grind⟩

/-- **F4e (contrast).** With `E = 0` nothing needs repair: `c′ = ĉ`, `R = 0`. -/
theorem F4e_no_error (chat : Rat) :
    ∃ c' R : Rat, ∀ c x : Rat, qabs (c - chat) ≤ 0 → c * x - R ≤ c' * x := by
  refine ⟨chat, 0, fun c x hc => ?_⟩
  obtain ⟨e1, e2⟩ := qabs_le_elim hc
  have : c = chat := by grind
  rw [this]; grind

/-! ## F5: the numbers of the textbook example (rows CUT-06.3, CUT-06.5) -/

/-- The rows of `textbookExample()`: `−x₀ + x₁ ≤ 2`, `8x₀ + 2x₁ ≤ 17`. -/
def tbA : Fin 2 → Fin 2 → Rat := fun i j =>
  if i.val = 0 then (if j.val = 0 then -1 else 1) else (if j.val = 0 then 8 else 2)

/-- The upper sides `ru = (2, 17)` (the lower sides are −∞). -/
def tbRu : Fin 2 → Rat := fun i => if i.val = 0 then 2 else 17

/-- The multiplier of the row of x₀: row 0 of `B⁻¹`, `B` = the columns of x₀, x₁. -/
def tbRho0 : Fin 2 → Rat := fun i => if i.val = 0 then -1 / 5 else 1 / 10

/-- The multiplier of the row of x₁: row 1 of `B⁻¹`. -/
def tbRho1 : Fin 2 → Rat := fun i => if i.val = 0 then 4 / 5 else 1 / 10

/-- The LP point `x* = (1.3, 3.3)` (`ru = (2, 17)`). -/
def tbX : Fin 2 → Rat := fun j => if j.val = 0 then 13 / 10 else 33 / 10

/-- β of §6.5 step 2: both basic columns measured from their lower bound 0 (`1.3` and `3.3`
are nearer 0 than 10), both logicals from their upper side: `β = −(Σ_j α_j·0 + Σ_i (−ρ_i)·ru_i)`. -/
def tbBeta (ρ : Fin 2 → Rat) : Rat :=
  -(alpha tbA ρ 0 * 0 + alpha tbA ρ 1 * 0 + logical ρ 0 * tbRu 0 + logical ρ 1 * tbRu 1)

def tbF0 (ρ : Fin 2 → Rat) : Rat := fract (tbBeta ρ)

/-- The shifted entries: `a′ = α` at lower for x₀, x₁; `a′ = −(−ρ_i) = ρ_i` at upper for the
logicals. -/
def tbShifted (ρ : Fin 2 → Rat) : List Rat :=
  [alpha tbA ρ 0, alpha tbA ρ 1, -(logical ρ 0), -(logical ρ 1)]

/-- The terms of the cut, every `t` integer (integer columns at the integral bound 0; rows
with integer coefficients on integer columns at the integral sides 2 and 17), γ by
`gammaInt` on the exact entries and the exact fraction. (A term whose entry is exactly 0
gets γ = 0; the code leaves it out; it changes nothing.) -/
def tbTerms (ρ : Fin 2 → Rat) : List (BTerm 2 2) :=
  [⟨.str 0, false, 0, gammaInt (alpha tbA ρ 0) (tbF0 ρ)⟩,
   ⟨.str 1, false, 0, gammaInt (alpha tbA ρ 1) (tbF0 ρ)⟩,
   ⟨.log 0, true, tbRu 0, gammaInt (-(logical ρ 0)) (tbF0 ρ)⟩,
   ⟨.log 1, true, tbRu 1, gammaInt (-(logical ρ 1)) (tbF0 ρ)⟩]

/-- **F5 (ρ).** `ρ₀ᵀ·B = e₀ᵀ`, `ρ₁ᵀ·B = e₁ᵀ`: the entries of the basic columns are the unit
vectors, and the logicals' entries are `−ρ`. -/
theorem F5_rho :
    alpha tbA tbRho0 0 = 1 ∧ alpha tbA tbRho0 1 = 0 ∧
    alpha tbA tbRho1 0 = 0 ∧ alpha tbA tbRho1 1 = 1 ∧
    logical tbRho0 0 = 1 / 5 ∧ logical tbRho0 1 = -1 / 10 ∧
    logical tbRho1 0 = -4 / 5 ∧ logical tbRho1 1 = -1 / 10 := by
  decide +kernel

/-- **F5 (ρ is unique).** Any `ρ` with `α₀ = 1`, `α₁ = 0` is `tbRho0`; with `α₀ = 0`,
`α₁ = 1` it is `tbRho1` (B is nonsingular). -/
theorem F5_rho_unique (r0 r1 : Rat) :
    ((-1) * r0 + 8 * r1 = 1 ∧ 1 * r0 + 2 * r1 = 0 → r0 = -1 / 5 ∧ r1 = 1 / 10) ∧
    ((-1) * r0 + 8 * r1 = 0 ∧ 1 * r0 + 2 * r1 = 1 → r0 = 4 / 5 ∧ r1 = 1 / 10) := by
  constructor <;> intro ⟨h1, h2⟩ <;> constructor <;> grind

/-- **F5 (the LP point).** `x*` is in its bounds and both rows are tight there. -/
theorem F5_lp_point :
    act tbA tbX 0 = 2 ∧ act tbA tbX 1 = 17 := by decide +kernel

/-- **F5 (β, f₀, the shifted entries, the γ's)** for the rows of x₀ and x₁. -/
theorem F5_beta_gammas :
    tbBeta tbRho0 = 13 / 10 ∧ tbF0 tbRho0 = 3 / 10 ∧
    tbBeta tbRho1 = 33 / 10 ∧ tbF0 tbRho1 = 3 / 10 ∧
    tbShifted tbRho0 = [1, 0, -1 / 5, 1 / 10] ∧ tbShifted tbRho1 = [0, 1, 4 / 5, 1 / 10] ∧
    (tbTerms tbRho0).map BTerm.g = [0, 0, 2 / 7, 1 / 3] ∧
    (tbTerms tbRho1).map BTerm.g = [0, 0, 2 / 7, 1 / 3] := by
  decide +kernel

/-- **F5 (CUT-06.3: the three numbers).** For the row of x₀ and for that of x₁, the
substitution F3 gives `c₀ = −50/21`, `c₁ = −20/21` and the right-hand side
`1 + C = −110/21`. -/
theorem F5_cut_coefficients :
    coef tbA (tbTerms tbRho0) 0 = -50 / 21 ∧ coef tbA (tbTerms tbRho0) 1 = -20 / 21 ∧
    1 + const (tbTerms tbRho0) = -110 / 21 ∧
    coef tbA (tbTerms tbRho1) 0 = -50 / 21 ∧ coef tbA (tbTerms tbRho1) 1 = -20 / 21 ∧
    1 + const (tbTerms tbRho1) = -110 / 21 := by
  decide +kernel

/-- **F5 (the same cut, scaled).** `−(50/21)·x₀ − (20/21)·x₁ ≥ −110/21` iff `5x₀ + 2x₁ ≤ 11`. -/
theorem F5_cut_scaled (x0 x1 : Rat) :
    -110 / 21 ≤ -50 / 21 * x0 + -20 / 21 * x1 ↔ 5 * x0 + 2 * x1 ≤ 11 := by
  constructor <;> intro h <;> grind

/-- **F5 (the LP point; CUT-06.4's first test).** At `x*` every `t` with a nonzero γ is 0
(`Σ γ·t* = 0`), and the structural cut is violated by exactly `1 = 1 − Σ γ·t*`: the
substitution is an identity (F3a), it scales nothing. -/
theorem F5_violation_at_lp_point :
    lsum (tbTerms tbRho0) (fun τ => τ.g * τ.t tbA tbX) = 0 ∧
    (-110 / 21 : Rat) - (-50 / 21 * tbX 0 + -20 / 21 * tbX 1) = 1 := by
  decide +kernel

/-! ### CUT-06.5: every integer point of the example -/

/-- The 11 × 11 grid of `(x₀, x₁)` in the bounds `[0, 10]²`. -/
def tbGrid : List (Nat × Nat) :=
  (List.range 11).flatMap (fun a => (List.range 11).map (fun b => (a, b)))

theorem mem_tbGrid (a b : Nat) : (a, b) ∈ tbGrid ↔ a < 11 ∧ b < 11 := by
  simp [tbGrid]

/-- Both rows hold at `(a, b)`. -/
def tbRows (a b : Nat) : Prop := -(a : Rat) + b ≤ 2 ∧ 8 * (a : Rat) + 2 * b ≤ 17

instance (a b : Nat) : Decidable (tbRows a b) := by unfold tbRows; exact inferInstance

/-- The feasible integer points. -/
def tbPoints : List (Nat × Nat) := tbGrid.filter (fun p => decide (tbRows p.1 p.2))

/-- **F5 (CUT-06.5: the points).** Exactly these 8. -/
theorem F5_points :
    tbPoints = [(0, 0), (0, 1), (0, 2), (1, 0), (1, 1), (1, 2), (1, 3), (2, 0)] := by
  decide +kernel

theorem F5_count : tbPoints.length = 8 := by decide +kernel

/-- **F5 (CUT-06.5: the cut at each, by enumeration).** At every feasible integer point the
cut holds; it is tight at `(1, 3)` only. -/
theorem F5_cut_holds_enumerated :
    tbPoints.all (fun p => decide ((-110 / 21 : Rat) ≤ -50 / 21 * (p.1 : Rat) + -20 / 21 * (p.2 : Rat))) = true ∧
    tbPoints.filter (fun p => decide ((-110 / 21 : Rat) = -50 / 21 * (p.1 : Rat) + -20 / 21 * (p.2 : Rat)))
      = [(1, 3)] := by
  decide +kernel

/-- **F5 (CUT-06.5, for every integer point).** Any integers `x₀, x₁ ∈ [0, 10]` that satisfy both
rows are one of the 8 points, and the cut holds there. -/
theorem F5_cut_holds_everywhere (x0 x1 : Int) (h0 : 0 ≤ x0) (h0' : x0 ≤ 10) (h1 : 0 ≤ x1)
    (h1' : x1 ≤ 10) (r0 : -(x0 : Rat) + x1 ≤ 2) (r1 : 8 * (x0 : Rat) + 2 * x1 ≤ 17) :
    (x0.toNat, x1.toNat) ∈ tbPoints ∧ (-110 / 21 : Rat) ≤ -50 / 21 * (x0 : Rat) + -20 / 21 * x1 := by
  have c0 : ((x0.toNat : Nat) : Rat) = (x0 : Rat) := by
    rw [← Rat.intCast_natCast, Int.toNat_of_nonneg h0]
  have c1 : ((x1.toNat : Nat) : Rat) = (x1 : Rat) := by
    rw [← Rat.intCast_natCast, Int.toNat_of_nonneg h1]
  have hm : (x0.toNat, x1.toNat) ∈ tbPoints := by
    simp only [tbPoints, List.mem_filter, mem_tbGrid, decide_eq_true_eq]
    refine ⟨⟨by omega, by omega⟩, ?_⟩
    unfold tbRows; rw [c0, c1]; exact ⟨r0, r1⟩
  refine ⟨hm, ?_⟩
  have hall := F5_cut_holds_enumerated.1
  rw [List.all_eq_true] at hall
  have := hall _ hm
  simp only [decide_eq_true_eq] at this
  rw [c0, c1] at this
  exact this

/-- **F5 (CUT-06.5, by the theory instead of the enumeration).** At every integer point with
both rows (in fact: with both slacks `≥ 0`, any bounds), the row of x₀ in shifted form,
`x₀ − (1/5)·t₀ + (1/10)·t₁ = 13/10` with integer `t ≥ 0`, gives through W5b
`Σ γ·t ≥ 1`, and through F3b the structural cut. -/
theorem F5_cut_by_theory (x0 x1 : Int) (h0 : 0 ≤ x0) (h1 : 0 ≤ x1)
    (r0 : -(x0 : Rat) + x1 ≤ 2) (r1 : 8 * (x0 : Rat) + 2 * x1 ≤ 17) :
    (-110 / 21 : Rat) ≤ -50 / 21 * (x0 : Rat) + -20 / 21 * x1 := by
  let x : Fin 2 → Rat := fun j => if j.val = 0 then (x0 : Rat) else (x1 : Rat)
  have hs0 : act tbA x 0 = -(x0 : Rat) + x1 := by
    simp [act, sumN, tbA, x]; grind
  have hs1 : act tbA x 1 = 8 * (x0 : Rat) + 2 * x1 := by
    simp [act, sumN, tbA, x]; grind
  -- the shifted row of x₀ as `Term`s (a′, t, integer)
  let ts : List Term := [⟨1, x0, true⟩, ⟨0, x1, true⟩, ⟨-1 / 5, 2 - act tbA x 0, true⟩,
    ⟨1 / 10, 17 - act tbA x 1, true⟩]
  have hx0 : (0 : Rat) ≤ x0 := by exact_mod_cast h0
  have hx1 : (0 : Rat) ≤ x1 := by exact_mod_cast h1
  have hf : 0 < fract (13 / 10 : Rat) := by decide +kernel
  have hw := W5b_textbook_cut ts (13 / 10)
    (by
      intro τ hτ
      simp only [ts, List.mem_cons, List.not_mem_nil, or_false] at hτ
      rcases hτ with rfl | rfl | rfl | rfl <;> simp only <;> grind)
    (by
      intro τ hτ _
      simp only [ts, List.mem_cons, List.not_mem_nil, or_false] at hτ
      rcases hτ with rfl | rfl | rfl | rfl
      · exact ⟨x0, rfl⟩
      · exact ⟨x1, rfl⟩
      · exact ⟨2 + x0 - x1, by simp only; rw [hs0]; push_cast; grind⟩
      · exact ⟨17 - 8 * x0 - 2 * x1, by simp only; rw [hs1]; push_cast; grind⟩)
    (by simp only [ts, lsum]; rw [hs0, hs1]; grind) hf
  have hg : fract (13 / 10 : Rat) = 3 / 10 := by decide +kernel
  have g1 : gammaInt 1 (3 / 10) = 0 := by decide +kernel
  have g2 : gammaInt 0 (3 / 10) = 0 := by decide +kernel
  have g3 : gammaInt (-1 / 5) (3 / 10) = 2 / 7 := by decide +kernel
  have g4 : gammaInt (1 / 10) (3 / 10) = 1 / 3 := by decide +kernel
  simp only [ts, lsum, gamma, ite_true, hg, g1, g2, g3, g4] at hw
  rw [hs0, hs1] at hw
  grind

end GomorySubstitution

#print axioms GomorySubstitution.W3_entries
#print axioms GomorySubstitution.W3_eliminates
#print axioms GomorySubstitution.W3b_entries
#print axioms GomorySubstitution.W3b_logical
#print axioms GomorySubstitution.W4_disjunction
#print axioms GomorySubstitution.W5_whole_row_cut
#print axioms GomorySubstitution.W5b_textbook_cut
#print axioms GomorySubstitution.W6c_computed_cut
#print axioms GomorySubstitution.W10b_no_line_with_intercept
#print axioms GomorySubstitution.F1a_fract_of_int_add
#print axioms GomorySubstitution.F1b_distance
#print axioms GomorySubstitution.F1b_cut_any_fraction
#print axioms GomorySubstitution.F1c_two_remainders
#print axioms GomorySubstitution.F1c_bound
#print axioms GomorySubstitution.F1c_one_remainder_not_enough
#print axioms GomorySubstitution.F1c_exists_instance
#print axioms GomorySubstitution.F1d_bring_into_range
#print axioms GomorySubstitution.F1d_task_convention
#print axioms GomorySubstitution.F1d_task_sign_plus_is_false
#print axioms GomorySubstitution.F1d_bound
#print axioms GomorySubstitution.F1_pipeline
#print axioms GomorySubstitution.F2_quotient
#print axioms GomorySubstitution.F2_computed_quotient
#print axioms GomorySubstitution.F2_stored_entry
#print axioms GomorySubstitution.F2_u_is_needed
#print axioms GomorySubstitution.F2b_pair
#print axioms GomorySubstitution.F2b_computed_quotient
#print axioms GomorySubstitution.F3a_substitution_identity
#print axioms GomorySubstitution.F3b_cut_equivalent
#print axioms GomorySubstitution.F3_test_CUT_06_1
#print axioms GomorySubstitution.F3_test_CUT_06_2
#print axioms GomorySubstitution.F3_tenth_is_the_nearest_double
#print axioms GomorySubstitution.F3_test_CUT_06_1_remainder
#print axioms GomorySubstitution.F3_test_CUT_06_2_remainder
#print axioms GomorySubstitution.F4a_lower_rounded
#print axioms GomorySubstitution.F4a_lower
#print axioms GomorySubstitution.F4b_upper_rounded
#print axioms GomorySubstitution.F4b_upper
#print axioms GomorySubstitution.F4a_rounded_coefficient_needs_its_own_cost
#print axioms GomorySubstitution.F4c_all_columns_rounded
#print axioms GomorySubstitution.F4c_all_columns
#print axioms GomorySubstitution.F4d_factor_two_needed
#print axioms GomorySubstitution.F4d_factor_two_needed_upper
#print axioms GomorySubstitution.F4e_free_column
#print axioms GomorySubstitution.F4e_every_repair_fails
#print axioms GomorySubstitution.F4e_no_error
#print axioms GomorySubstitution.F5_rho
#print axioms GomorySubstitution.F5_rho_unique
#print axioms GomorySubstitution.F5_lp_point
#print axioms GomorySubstitution.F5_beta_gammas
#print axioms GomorySubstitution.F5_cut_coefficients
#print axioms GomorySubstitution.F5_cut_scaled
#print axioms GomorySubstitution.F5_violation_at_lp_point
#print axioms GomorySubstitution.F5_points
#print axioms GomorySubstitution.F5_count
#print axioms GomorySubstitution.F5_cut_holds_enumerated
#print axioms GomorySubstitution.F5_cut_holds_everywhere
#print axioms GomorySubstitution.F5_cut_by_theory
