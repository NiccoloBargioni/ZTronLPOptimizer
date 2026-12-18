/-
  GomoryWholeRow.lean — exact-arithmetic model of the Gomory mixed-integer cut of a whole row
  (SPECIFICATION-v0.2.md §6.5 steps 1–3: "the row keeps the terms of its basic columns").
  Replaces the first design, proved in `GomoryRelaxation.lean` (Mathlib, never compiled here);
  its `core` and `gomory_relaxed` are ported here to core Lean as W4 and W5.

  What is modelled.
  * The row: a rational matrix `A : Fin m → Fin n → Rat`, any multiplier `ρ : Fin m → Rat`,
    the entries `α_j = Σ_i ρ_i·a_ij` (`alpha`), the activities `s_i = Σ_j a_ij·x_j` (`act`),
    the logical of row `i` with coefficient `−ρ_i` (`logical`).
  * The shift: a list of columns `Col` (kind `lower`/`upper`/`fixed`, entry, value, bound);
    `t` and `a′` as §6.5 step 2 defines them; "Σ over the columns that are not fixed" is the
    sum over `cs.filter notFixed`.
  * The cut: a list of `Term`s (`a′`, `t`, flag: `true` = `t` is an integer); the cut as the
    code computes it: a list of `CTerm`s (exact `a′`, computed `â`, error bound `e`,
    coefficient `g`, `t`, flag).  `γ` is `gammaInt` / `gammaCont` exactly as the task defines
    them, chosen by the flag (`gamma`); `fract x = x − ⌊x⌋` with core's `Rat.floor`;
    `mu f0 = min f0 (1 − f0)`; `qabs` is `|·|`.
  * Finite sums: `sumN` over `Fin n` (helpers copied from `DualPhaseOne.lean`), `lsum` over
    lists.  "An integer" is `IsInt q := ∃ z : Int, q = z`.

  What is assumed.  Nothing about floating point: every number is an exact rational, and a
  computed quantity enters only through a stated bound on its distance to the exact one
  (`|α_j − α̂_j| ≤ e_j`, `|β* − β̂| ≤ δ`, …).  How the Swift code obtains those bounds (the
  second-order sums, the rounding directions) is NOT modelled here.

  Everything is over `Rat` (and `Int`).  Core Lean only (no Mathlib).
  Check with:  lean verification/lean/GomoryWholeRow.lean

  Outcome: every statement W1–W11 is PROVED AS ASKED.  None is refuted; none was weakened.
  Two hypotheses were DROPPED because they always hold (a strengthening, flagged here):
  `f0 < 1` in W5, W5b, W6c, W11 (`fract x < 1` is proved, `fract_lt_one`).  Additions beyond
  the task are marked "addition".  One premise of the TEXT of §6.5 step 2 is FALSE (not one of
  W1–W11): see W8 note.

  Map: theorem → what it says.
  * W1  `W1_row_identity` — for any `ρ` and `x`: `Σ_j α_j·x_j + Σ_i (−ρ_i)·s_i = 0`.
  * W1b `W1b_computed_entries` — `|α_j − α̂_j| ≤ e_j` for all `j` ⇒
        `|Σ_j α̂_j·x_j − Σ_i ρ_i·s_i| ≤ Σ_j e_j·|x_j|`.
  * W2  `W2_shift` — `Σ_all α_j·v_j = 0` (and `v_j = b_j` on fixed columns) ⇒
        `Σ_{not fixed} a′_j·t_j = −Σ_all α_j·b_j`.
  * W2b `W2b_shift_with_integer_columns` — `Σ_all α_j·v_j + Σ_k c_k·z_k = 0` with `c_k`, `z_k`
        integers ⇒ `Σ_{not fixed} a′_j·t_j = −Σ_all α_j·b_j + n`, `n = −Σ_k c_k·z_k ∈ ℤ`.
  * W3  `W3_entries` — `α_j(ρ − q·e_i) = α_j(ρ) − q·a_ij` for every `j`;
        `W3_logical_row` — the logical of row `i` becomes `−ρ_i + q`;
        `W3_logical_other` — no other logical changes;
        `W3_eliminates` — `a_ik ≠ 0`, `q = α_k(ρ) / a_ik` ⇒ `α_k(ρ − q·e_i) = 0`.
  * W3b `W3b_computed_quotient` (all three parts; also `W3b_quotient`, `W3b_entries`,
        `W3b_logical`) — `α_k = entry + low + θ`, `|θ| ≤ err`, `a_ik ≠ 0`, any `q̂`,
        `rem = entry − q̂·a_ik`, `ε = (|rem| + |low| + err) / |a_ik|`, `q = α_k / a_ik`:
        `|q − q̂| ≤ ε`; `|α_j(ρ′) − (α̂_j − q̂·a_ij)| ≤ e_j + ε·|a_ij|` whenever
        `|α_j(ρ) − α̂_j| ≤ e_j`; `|(−ρ_i + q) − (−ρ_i + q̂)| ≤ ε`.
  * W4  `W4_disjunction` — `k ∈ ℤ`, `P, N ≥ 0`, `0 < f0 < 1`, `|eps| ≤ V`,
        `k + P − N = f0 + eps` ⇒ `1 − V / mu f0 ≤ P / f0 + N / (1 − f0)`, any size of `V`.
  * W5  `W5_whole_row_cut` — `t_j ≥ 0`, flagged `t_j ∈ ℤ`, `z ∈ ℤ`, `Σ_j a′_j·t_j + z = β*`,
        `|β* − β̂| ≤ δ`, `f0 = fract β̂ > 0` ⇒ `Σ_j γ_j·t_j ≥ 1 − δ / mu f0`.
        (W2b supplies the exact row: `z = −n`, `β* = −Σ_all α_j·b_j`.)
  * W5b `W5b_textbook_cut` — `δ = 0`, `z = 0`: `Σ_j γ_j·t_j ≥ 1`.
  * W6  `W6_gammaInt_lipschitz`, `W6_gammaCont_lipschitz` (and `W6_gamma_lipschitz` by flag) —
        `|γ(a) − γ(b)| ≤ |a − b| / mu f0` for all `a`, `b`, also across integers.
  * W6b `W6b_gammaInt_nonneg`, `W6b_gammaCont_nonneg` (and `W6b_gamma_nonneg`) — `γ ≥ 0`.
  * W6c `W6c_computed_cut` — as W5 with computed `â_j`, `|a′_j − â_j| ≤ e_j`, and any
        `g_j ≥ γ(â_j, f0) + e_j / mu f0`: `Σ_j g_j·t_j ≥ 1 − δ / mu f0`.
  * W7  `W7_rhs_error` — `β* = −Σ_j α_j·b_j`, `β̂ = −Σ_j α̂_j·b_j + λ`, `|λ| ≤ L`,
        `|α_j − α̂_j| ≤ e_j` ⇒ `|β* − β̂| ≤ L + Σ_j e_j·|b_j|`.
  * W8  `W8_gammaInt_scaling`, `W8_gammaCont_scaling` — PROVED (true as worded): for
        `0 < f0, f* < 1`, `|f* − f0| ≤ δ`: `γ(a, f0) ≥ (1 − δ / mu f0)·γ(a, f*)`, every `a`.
        NOTE `W8_note_fraction_can_wrap` (addition): the premise `|f* − f0| ≤ δ` that §6.5
        step 2 asserts ("a feasible integer point has its own fraction within δ of f₀") is
        FALSE in general: `β̂ = 201/100`, `β* = 199/100`, `δ = 1/50` give the fractions `1/100`
        and `99/100`.  And when `β*` is an integer, `f* = 0` and there is no cut of `f*` to
        compare with.  The step's conclusion is nevertheless TRUE: it is W5, which goes
        through W4 and needs neither premise.
  * W9  `W9_shift_from_lower`, `W9_shift_from_upper` — `x`, bound integers ⇒ `x − l`, `u − x`
        integers; `W9_row_activity_integer` — integer coefficients on integer values ⇒
        `s ∈ ℤ`; `W9_logical_lower`, `W9_logical_upper` — `s ∈ ℤ` ⇒ (`s − r ∈ ℤ` ⇔ `r ∈ ℤ`)
        and (`r − s ∈ ℤ` ⇔ `r ∈ ℤ`).
  * W10 `W10_no_line_above_a_V` — `e > 0` ⇒ no `g` with `g·x ≥ e·|x|` for all rational `x`.
        `W10b_no_line_with_intercept` (addition, stronger): no `g`, `c` with
        `g·x + c ≥ e·|x|` for all `x`: no right-hand side rescues it either.
  * W11 `W11_code_shape` — W6c's hypotheses and `D ≥ 0` ⇒ `Σ_j g_j·t_j ≥ 1 − δ / mu f0 − D`;
        `W11_trivial` — a right-hand side `≤ 0` holds for every `t ≥ 0` when `g ≥ 0`;
        `W11_dropped_terms` (addition: §6.5 step 3 "small terms") — terms left out of the
        cut with `t_j ≤ R_j`: `Σ_keep g_j·t_j ≥ 1 − δ / mu f0 − Σ_drop g_j·R_j`.  A raised
        term needs no theorem of its own: W6c allows any `g_j ≥ γ(â_j) + e_j / mu f0`.
-/

namespace GomoryWholeRow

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

/-- **W3b (the computed quotient).** The exact entry is `α_k = entry + low + θ` with
`|θ| ≤ err`; `q̂` is any rational and `rem = entry − q̂·a_ik`;
`ε = (|rem| + |low| + err) / |a_ik|`; `q = α_k / a_ik`. Then `|q − q̂| ≤ ε`. -/
theorem W3b_quotient {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat) (i : Fin m)
    (k : Fin n) (entry low θ err qhat : Rat) (hα : alpha A ρ k = entry + low + θ)
    (hθ : qabs θ ≤ err) (hpiv : A i k ≠ 0) :
    qabs (alpha A ρ k / A i k - qhat)
      ≤ (qabs (entry - qhat * A i k) + qabs low + err) / qabs (A i k) := by
  have hp := qabs_pos_of_ne hpiv
  apply le_div_of_mul_le hp
  rw [← qabs_mul]
  have e : (alpha A ρ k / A i k - qhat) * A i k = (entry - qhat * A i k) + low + θ := by
    have := Rat.div_mul_cancel (a := alpha A ρ k) hpiv
    grind
  rw [e]
  have h1 := qabs_add_le (entry - qhat * A i k + low) θ
  have h2 := qabs_add_le (entry - qhat * A i k) low
  grind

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

/-- **W3b** in one statement, with `ε` and `q` as the item defines them. -/
theorem W3b_computed_quotient {m n : Nat} (A : Fin m → Fin n → Rat) (ρ : Fin m → Rat)
    (i : Fin m) (k : Fin n) (entry low θ err qhat : Rat) (hα : alpha A ρ k = entry + low + θ)
    (hθ : qabs θ ≤ err) (hpiv : A i k ≠ 0) :
    let ε := (qabs (entry - qhat * A i k) + qabs low + err) / qabs (A i k)
    let q := alpha A ρ k / A i k
    qabs (q - qhat) ≤ ε ∧
    (∀ (j : Fin n) (ahat ej : Rat), qabs (alpha A ρ j - ahat) ≤ ej →
      qabs (alpha A (rhoStep ρ i q) j - (ahat - qhat * A i j)) ≤ ej + ε * qabs (A i j)) ∧
    qabs ((logical ρ i + q) - (logical ρ i + qhat)) ≤ ε := by
  intro ε q
  have hq : qabs (q - qhat) ≤ ε := W3b_quotient A ρ i k entry low θ err qhat hα hθ hpiv
  exact ⟨hq, fun j ahat ej hj => W3b_entries A ρ i q qhat ε hq j ahat ej hj,
    W3b_logical (ρ i) q qhat ε hq⟩

/-! ## W7: the error of the right-hand side -/

/-- **W7.** `β* = −Σ_j α_j·b_j`, `β̂ = −Σ_j α̂_j·b_j + λ`, `|λ| ≤ L`, `|α_j − α̂_j| ≤ e_j`:
`|β* − β̂| ≤ L + Σ_j e_j·|b_j|`. -/
theorem W7_rhs_error (n : Nat) (α ahat b e : Fin n → Rat) (lam L : Rat)
    (hlam : qabs lam ≤ L) (he : ∀ j, qabs (α j - ahat j) ≤ e j) :
    qabs (-sumN n (fun j => α j * b j) - (-sumN n (fun j => ahat j * b j) + lam))
      ≤ L + sumN n (fun j => e j * qabs (b j)) := by
  have e1 : -sumN n (fun j => α j * b j) - (-sumN n (fun j => ahat j * b j) + lam)
      = sumN n (fun j => (ahat j - α j) * b j) + -lam := by
    have := sumN_sub n (fun j => ahat j * b j) (fun j => α j * b j)
    have e2 : (fun j => ahat j * b j - α j * b j) = (fun j => (ahat j - α j) * b j) := by
      funext j; grind
    rw [e2] at this; rw [this]; grind
  rw [e1]
  have h1 := qabs_add_le (sumN n (fun j => (ahat j - α j) * b j)) (-lam)
  rw [qabs_neg] at h1
  have h2 := qabs_sumN_le n (fun j => (ahat j - α j) * b j)
  have h3 : sumN n (fun j => qabs ((ahat j - α j) * b j)) ≤ sumN n (fun j => e j * qabs (b j)) := by
    apply sumN_le; intro j
    rw [qabs_mul, qabs_sub_comm]
    exact Rat.mul_le_mul_of_nonneg_right (he j) (qabs_nonneg _)
  grind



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

/-! ## W2, W2b: the shift -/

/-- What a column is measured from: `lower` (`t = v − b`), `upper` (`t = b − v`), or `fixed`
(`v = b`, no `t`). -/
inductive Kind
  | lower
  | upper
  | fixed
  deriving DecidableEq

/-- A column of the row: kind, entry `α`, value `v` and bound `b`. -/
structure Col where
  kind : Kind
  alpha : Rat
  v : Rat
  b : Rat

/-- The shifted variable `t_j` (0 for a fixed column, which has none). -/
def Col.t (c : Col) : Rat :=
  match c.kind with
  | .lower => c.v - c.b
  | .upper => c.b - c.v
  | .fixed => 0

/-- The shifted coefficient `a′_j` (0 for a fixed column, which has none). -/
def Col.a' (c : Col) : Rat :=
  match c.kind with
  | .lower => c.alpha
  | .upper => -c.alpha
  | .fixed => 0

/-- The columns that are not fixed. -/
def notFixed (c : Col) : Bool := c.kind != .fixed

theorem shift_sum : ∀ (cs : List Col), (∀ c ∈ cs, c.kind = .fixed → c.v = c.b) →
    lsum (cs.filter notFixed) (fun c => c.a' * c.t)
      = lsum cs (fun c => c.alpha * c.v) - lsum cs (fun c => c.alpha * c.b)
  | [], _ => by simp only [List.filter_nil, lsum]; grind
  | c :: cs, hfix => by
    have ih := shift_sum cs (fun d hd => hfix d (List.mem_cons_of_mem _ hd))
    have hc := hfix c (List.mem_cons_self ..)
    rcases c with ⟨kind, alpha, v, b⟩
    cases kind with
    | lower =>
      simp only [List.filter_cons, notFixed]
      simp only [bne_iff_ne, ne_eq, reduceCtorEq, not_false_eq_true, ite_true, lsum]
      rw [ih]; simp only [Col.a', Col.t]; grind
    | upper =>
      simp only [List.filter_cons, notFixed]
      simp only [bne_iff_ne, ne_eq, reduceCtorEq, not_false_eq_true, ite_true, lsum]
      rw [ih]; simp only [Col.a', Col.t]; grind
    | fixed =>
      simp only [List.filter_cons, notFixed, lsum]
      simp only [bne_self_eq_false, Bool.false_eq_true, ite_false]
      rw [ih]
      have : v = b := hc rfl
      grind

/-- **W2.** If `Σ_all α_j·v_j = 0` (and `v_j = b_j` on fixed columns), then
`Σ_{not fixed} a′_j·t_j = −Σ_all α_j·b_j`. -/
theorem W2_shift (cs : List Col) (hfix : ∀ c ∈ cs, c.kind = .fixed → c.v = c.b)
    (h : lsum cs (fun c => c.alpha * c.v) = 0) :
    lsum (cs.filter notFixed) (fun c => c.a' * c.t) = -lsum cs (fun c => c.alpha * c.b) := by
  rw [shift_sum cs hfix, h]; grind

/-- **W2b.** If `Σ_all α_j·v_j + Σ_k c_k·z_k = 0` with every `c_k`, `z_k` an integer, then
`Σ_{not fixed} a′_j·t_j = −Σ_all α_j·b_j + n` with `n = −Σ_k c_k·z_k` an integer. -/
theorem W2b_shift_with_integer_columns (cs : List Col) (zs : List (Int × Int))
    (hfix : ∀ c ∈ cs, c.kind = .fixed → c.v = c.b)
    (h : lsum cs (fun c => c.alpha * c.v) + lsum zs (fun p => (p.1 : Rat) * (p.2 : Rat)) = 0) :
    lsum (cs.filter notFixed) (fun c => c.a' * c.t)
      = -lsum cs (fun c => c.alpha * c.b) + ((-(isum zs) : Int) : Rat) := by
  rw [shift_sum cs hfix, Rat.intCast_neg, ← isum_cast zs]; grind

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

/-! ## W8: the scaling claim of §6.5 step 2 -/

/-- `c·p ≤ r` gives `c·(x/r) ≤ x/p` for `x ≥ 0`, `p, r > 0`. -/
theorem scale_le (c x p r : Rat) (hx : 0 ≤ x) (hp : 0 < p) (hr : 0 < r) (h : c * p ≤ r) :
    c * (x / r) ≤ x / p := by
  apply le_div_of_mul_le hp
  have h1 := Rat.mul_le_mul_of_nonneg_left h (div_nonneg' hx hr)
  have h2 := div_mul_cancel' (a := x) hr
  grind

/-- The two facts behind W8: `c·f0 ≤ f*` and `c·(1 − f0) ≤ 1 − f*`, `c = 1 − δ / mu f0`. -/
theorem scale_facts (f0 fstar δ : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hδ : qabs (fstar - f0) ≤ δ) :
    (1 - δ / mu f0) * f0 ≤ fstar ∧ (1 - δ / mu f0) * (1 - f0) ≤ 1 - fstar := by
  have hm := mu_pos hf0 hf1
  have hδ0 : 0 ≤ δ := Rat.le_trans (qabs_nonneg _) hδ
  obtain ⟨e1, e2⟩ := qabs_le_elim hδ
  have q0 := div_nonneg' hδ0 hm
  have c1 := div_mul_cancel' (a := δ) hm
  have a1 := Rat.mul_le_mul_of_nonneg_left (mu_le_left f0) q0
  have a2 := Rat.mul_le_mul_of_nonneg_left (mu_le_right f0) q0
  constructor <;> grind

/-- **W8 (integer).** For `0 < f0, f* < 1` and `|f* − f0| ≤ δ`:
`gammaInt a f0 ≥ (1 − δ / mu f0)·gammaInt a f*`, for every `a`. -/
theorem W8_gammaInt_scaling (a f0 fstar δ : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hs0 : 0 < fstar) (hs1 : fstar < 1) (hδ : qabs (fstar - f0) ≤ δ) :
    (1 - δ / mu f0) * gammaInt a fstar ≤ gammaInt a f0 := by
  obtain ⟨k1, k2⟩ := scale_facts f0 fstar δ hf0 hf1 hδ
  have hg : 0 < 1 - f0 := by grind
  have hgs : 0 < 1 - fstar := by grind
  have f1 := fract_nonneg a
  have f2 := fract_lt_one a
  rw [gammaInt_eq, gammaInt_eq]
  by_cases h0 : fract a ≤ f0 <;> by_cases hs : fract a ≤ fstar
  · rw [ifPos h0, ifPos hs]; exact scale_le _ _ _ _ f1 hf0 hs0 k1
  · rw [ifPos h0, ifNeg hs]
    have g1 : (1 - fract a) / (1 - fstar) ≤ 1 := div_le_of_le_mul hgs (by grind)
    have g0 : 0 ≤ (1 - fract a) / (1 - fstar) := div_nonneg' (by grind) hgs
    have c1 : 1 - δ / mu f0 ≤ fract a / f0 := le_div_of_mul_le hf0 (by grind)
    have d0 : 0 ≤ fract a / f0 := div_nonneg' f1 hf0
    by_cases hc : 0 ≤ 1 - δ / mu f0
    · have := Rat.mul_le_mul_of_nonneg_left g1 hc; grind
    · have := Rat.mul_nonneg (show 0 ≤ -(1 - δ / mu f0) by grind) g0; grind
  · rw [ifNeg h0, ifPos hs]
    have g1 : fract a / fstar ≤ 1 := div_le_of_le_mul hs0 (by grind)
    have g0 : 0 ≤ fract a / fstar := div_nonneg' f1 hs0
    have c1 : 1 - δ / mu f0 ≤ (1 - fract a) / (1 - f0) := le_div_of_mul_le hg (by grind)
    have d0 : 0 ≤ (1 - fract a) / (1 - f0) := div_nonneg' (by grind) hg
    by_cases hc : 0 ≤ 1 - δ / mu f0
    · have := Rat.mul_le_mul_of_nonneg_left g1 hc; grind
    · have := Rat.mul_nonneg (show 0 ≤ -(1 - δ / mu f0) by grind) g0; grind
  · rw [ifNeg h0, ifNeg hs]; exact scale_le _ _ _ _ (by grind) hg hgs k2

/-- **W8 (continuous).** `gammaCont a f0 ≥ (1 − δ / mu f0)·gammaCont a f*`, for every `a`. -/
theorem W8_gammaCont_scaling (a f0 fstar δ : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hs0 : 0 < fstar) (hs1 : fstar < 1) (hδ : qabs (fstar - f0) ≤ δ) :
    (1 - δ / mu f0) * gammaCont a fstar ≤ gammaCont a f0 := by
  obtain ⟨k1, k2⟩ := scale_facts f0 fstar δ hf0 hf1 hδ
  unfold gammaCont
  by_cases ha : 0 ≤ a
  · rw [ifPos ha, ifPos ha]; exact scale_le _ _ _ _ ha hf0 hs0 k1
  · rw [ifNeg ha, ifNeg ha]; exact scale_le _ _ _ _ (by grind) (by grind) (by grind) k2

/-- **W8, note.** The premise that §6.5 step 2 chains W8 with is not always available: a
computed `β̂` within `δ` of `β*` can have its fraction far from `β*`'s, when the two lie on
either side of an integer. `β̂ = 201/100`, `β* = 199/100`, `δ = 1/50`: the fractions are
`1/100` and `99/100`. (W5 does not need the premise.) -/
theorem W8_note_fraction_can_wrap :
    qabs ((199 / 100 : Rat) - 201 / 100) ≤ 1 / 50 ∧
    fract (201 / 100 : Rat) = 1 / 100 ∧ fract (199 / 100 : Rat) = 99 / 100 ∧
    ¬ qabs (fract (199 / 100 : Rat) - fract (201 / 100)) ≤ 1 / 50 := by
  have h2 : Rat.floor (201 / 100 : Rat) = 2 := floor_eq (by simp; grind) (by simp; grind)
  have h1 : Rat.floor (199 / 100 : Rat) = 1 := floor_eq (by simp; grind) (by simp; grind)
  have fa : fract (201 / 100 : Rat) = 1 / 100 := by unfold fract; rw [h2]; simp; grind
  have fb : fract (199 / 100 : Rat) = 99 / 100 := by unfold fract; rw [h1]; simp; grind
  refine ⟨?_, fa, fb, ?_⟩
  · rw [qabs_of_nonpos (by grind)]; grind
  · rw [fa, fb, qabs_of_nonneg (by grind)]; grind

/-! ## W9: integrality of what is shifted -/

/-- **W9 (lower shift).** `x`, `l` integers ⇒ `t = x − l` is an integer. -/
theorem W9_shift_from_lower (x l : Rat) (hx : IsInt x) (hl : IsInt l) : IsInt (x - l) := by
  obtain ⟨a, ha⟩ := hx; obtain ⟨b, hb⟩ := hl
  exact ⟨a - b, by rw [Rat.intCast_sub, ha, hb]⟩

/-- **W9 (upper shift).** `x`, `u` integers ⇒ `t = u − x` is an integer. -/
theorem W9_shift_from_upper (x u : Rat) (hx : IsInt x) (hu : IsInt u) : IsInt (u - x) :=
  W9_shift_from_lower u x hu hx

/-- **W9 (activity).** A row with integer coefficients on integer-valued columns:
`s = Σ a_j·x_j` is an integer. -/
theorem W9_row_activity_integer (row : List (Int × Int)) :
    IsInt (lsum row (fun p => (p.1 : Rat) * (p.2 : Rat))) :=
  ⟨isum row, isum_cast row⟩

/-- **W9 (logical, lower side).** With `s` an integer: `s − r` is an integer iff `r` is. -/
theorem W9_logical_lower (s r : Rat) (hs : IsInt s) : IsInt (s - r) ↔ IsInt r := by
  obtain ⟨a, ha⟩ := hs
  constructor
  · intro ⟨b, hb⟩; exact ⟨a - b, by rw [Rat.intCast_sub, ← ha, ← hb]; grind⟩
  · intro ⟨b, hb⟩; exact ⟨a - b, by rw [Rat.intCast_sub, ← ha, ← hb]⟩

/-- **W9 (logical, upper side).** With `s` an integer: `r − s` is an integer iff `r` is. -/
theorem W9_logical_upper (s r : Rat) (hs : IsInt s) : IsInt (r - s) ↔ IsInt r := by
  obtain ⟨a, ha⟩ := hs
  constructor
  · intro ⟨b, hb⟩; exact ⟨b + a, by rw [Rat.intCast_add, ← ha, ← hb]; grind⟩
  · intro ⟨b, hb⟩; exact ⟨b - a, by rw [Rat.intCast_sub, ← ha, ← hb]⟩

/-! ## W10: no line lies above a V -/

/-- **W10.** For every `e > 0` there is no `g` with `g·x ≥ e·|x|` for all rational `x`. -/
theorem W10_no_line_above_a_V (e : Rat) (he : 0 < e) :
    ¬ ∃ g : Rat, ∀ x : Rat, e * qabs x ≤ g * x := by
  intro ⟨g, hg⟩
  have h1 := hg 1
  have h2 := hg (-1)
  rw [qabs_of_nonneg (by grind)] at h1
  rw [qabs_of_nonpos (by grind)] at h2
  grind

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

/-! ## W11: the shape the code uses -/

/-- **W11 (a).** The cut with `D ≥ 0` taken off: `Σ_j g_j·t_j ≥ 1 − δ / mu f0 − D`. -/
theorem W11_code_shape (ts : List CTerm) (z : Int) (βstar βhat δ D : Rat)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ ts, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hg : ∀ τ ∈ ts, gamma τ.flag τ.ahat (fract βhat) + τ.e / mu (fract βhat) ≤ τ.g)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) (hD : 0 ≤ D) :
    1 - δ / mu (fract βhat) - D ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have := W6c_computed_cut ts z βstar βhat δ ht hint he hg hrow hδ hf0
  grind

/-- **W11 (b).** A right-hand side `≤ 0` is met by every `t ≥ 0` when `g ≥ 0`: the cut says
nothing (the code's `trivial` refusal). -/
theorem W11_trivial (ts : List CTerm) (R : Rat) (hR : R ≤ 0)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hg : ∀ τ ∈ ts, 0 ≤ τ.g) :
    R ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have := lsum_nonneg (fun τ : CTerm => τ.g * τ.t) ts
    (fun τ hτ => Rat.mul_nonneg (hg τ hτ) (ht τ hτ))
  grind

/-- **W11 (c)** (an addition: the small terms of §6.5 step 3). Terms `drop` left out of the
cut, each with `t_j ≤ R_j`: `Σ_keep g_j·t_j ≥ 1 − δ / mu f0 − Σ_drop g_j·R_j`. A raised term
needs nothing more: any `g_j` at least `γ(â_j) + e_j / mu f0` is covered by W6c. -/
theorem W11_dropped_terms (keep drop : List CTerm) (R : CTerm → Rat) (z : Int)
    (βstar βhat δ : Rat)
    (ht : ∀ τ ∈ keep ++ drop, 0 ≤ τ.t) (hint : ∀ τ ∈ keep ++ drop, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ keep ++ drop, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hg : ∀ τ ∈ keep ++ drop,
      gamma τ.flag τ.ahat (fract βhat) + τ.e / mu (fract βhat) ≤ τ.g)
    (hR : ∀ τ ∈ drop, τ.t ≤ R τ)
    (hrow : lsum (keep ++ drop) (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) :
    1 - δ / mu (fract βhat) - lsum drop (fun τ => τ.g * R τ)
      ≤ lsum keep (fun τ => τ.g * τ.t) := by
  have hf1 := fract_lt_one βhat
  have hm := mu_pos hf0 hf1
  have h := W6c_computed_cut (keep ++ drop) z βstar βhat δ ht hint he hg hrow hδ hf0
  rw [lsum_append] at h
  have hd := lsum_le (fun τ : CTerm => τ.g * τ.t) (fun τ => τ.g * R τ) drop (by
    intro τ hτ
    have hm' : τ ∈ keep ++ drop := List.mem_append_right _ hτ
    have g0 := W6b_gamma_nonneg τ.flag τ.ahat (fract βhat) hf0 hf1
    have e0 : 0 ≤ τ.e := Rat.le_trans (qabs_nonneg _) (he τ hm')
    have q0 := div_nonneg' e0 hm
    have gg := hg τ hm'
    exact Rat.mul_le_mul_of_nonneg_left (hR τ hτ) (by grind))
  grind

end GomoryWholeRow

#print axioms GomoryWholeRow.W1_row_identity
#print axioms GomoryWholeRow.W1b_computed_entries
#print axioms GomoryWholeRow.W2_shift
#print axioms GomoryWholeRow.W2b_shift_with_integer_columns
#print axioms GomoryWholeRow.W3_entries
#print axioms GomoryWholeRow.W3_logical_row
#print axioms GomoryWholeRow.W3_logical_other
#print axioms GomoryWholeRow.W3_eliminates
#print axioms GomoryWholeRow.W3b_quotient
#print axioms GomoryWholeRow.W3b_entries
#print axioms GomoryWholeRow.W3b_logical
#print axioms GomoryWholeRow.W3b_computed_quotient
#print axioms GomoryWholeRow.W4_disjunction
#print axioms GomoryWholeRow.W5_whole_row_cut
#print axioms GomoryWholeRow.W5b_textbook_cut
#print axioms GomoryWholeRow.W6_gammaInt_lipschitz
#print axioms GomoryWholeRow.W6_gammaCont_lipschitz
#print axioms GomoryWholeRow.W6_gamma_lipschitz
#print axioms GomoryWholeRow.W6b_gammaInt_nonneg
#print axioms GomoryWholeRow.W6b_gammaCont_nonneg
#print axioms GomoryWholeRow.W6b_gamma_nonneg
#print axioms GomoryWholeRow.W6c_computed_cut
#print axioms GomoryWholeRow.W7_rhs_error
#print axioms GomoryWholeRow.W8_gammaInt_scaling
#print axioms GomoryWholeRow.W8_gammaCont_scaling
#print axioms GomoryWholeRow.W8_note_fraction_can_wrap
#print axioms GomoryWholeRow.W9_shift_from_lower
#print axioms GomoryWholeRow.W9_shift_from_upper
#print axioms GomoryWholeRow.W9_row_activity_integer
#print axioms GomoryWholeRow.W9_logical_lower
#print axioms GomoryWholeRow.W9_logical_upper
#print axioms GomoryWholeRow.W10_no_line_above_a_V
#print axioms GomoryWholeRow.W10b_no_line_with_intercept
#print axioms GomoryWholeRow.W11_code_shape
#print axioms GomoryWholeRow.W11_trivial
#print axioms GomoryWholeRow.W11_dropped_terms
