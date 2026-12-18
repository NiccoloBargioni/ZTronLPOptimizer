/-
  GomoryUpward.lean — exact-arithmetic claims behind one step of the Gomory mixed-integer cut
  of a whole row: the coefficient of a term computed with every floating-point operation
  rounded toward the weaker cut (upward; `1 − f0` downward), and the right-hand side relaxed
  the same way.  Backs the replacement of the first recipe (γ to nearest, then one step up),
  which G7 refutes on doubles.

  Self-contained (Lean here compiles single files).  The section "Copied from
  GomoryWholeRow.lean" restates, VERBATIM (definitions and proofs), what is needed of that
  file: `qabs` and its lemmas, the division helpers, `ifPos`/`ifNeg`, `lsum` and its lemmas,
  `IsInt`, `fract` and its lemmas (`fract_nonneg`, `fract_lt_one`, `floor_eq`), `mu`,
  `mu_pos`, `mu_le_left/right`, `gammaInt`, `gammaCont`, `gamma`, `W4`, `Term`, `split_term`,
  `split_list`, `W5_whole_row_cut`, the `W6` family (`inv_facts`, `lin_bound`, `tent` and its
  lemmas, `W6_*_lipschitz`), the `W6b` family, `CTerm`, `raised_covers`, `W6c_computed_cut`,
  `W11_code_shape`, `W11_dropped_terms`.  Everything after it is new.
  Everything is over `Rat` (and `Int` where integrality is meant).  Core Lean only (no
  Mathlib).  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Check with:  lean GomoryUpward.lean

  What is modelled.
  * A term: the exact `a′` (unknown to the code), the computed `â`, an error bound `e` with
    `|a′ − â| ≤ e`, the flag (`true`: its `t` is an integer), the value `t`.  `f0` is the
    fraction of the right-hand side, `0 < f0 < 1`.
  * The code's computation, every operation given by its DIRECTION only (a computed quantity
    is ANY rational on the stated side of the exact result of its operands):
      `D` ≤ `1 − f0`, `D > 0` (downward);  `M = min f0 D`;
      continuous, `â ≥ 0`:  `â / f0 ≤ Q`;   continuous, `â < 0`:  `(−â) / D ≤ Q`;
      integer:  `fract â ≤ F`; if `F ≤ f0` (the COMPUTED `F`): `F / f0 ≤ Q`; otherwise
        `⌈â⌉ − â ≤ U` and `U / D ≤ Q`;
      `e / M ≤ R`;  `Q + R ≤ G`;  right-hand side: `δ / M ≤ S`; refused as trivial if `δ ≥ M`.
    This is the predicate `CodeCoef` (one coefficient) and `Computed` (a term `UTerm`).
    The ceiling is core's `Rat.ceil` (core proves `Rat.ceil_eq_neg_floor_neg : ⌈a⌉ = −⌊−a⌋`).

  What is ASSUMED about doubles.  Nothing is proved about floating point: that the Swift code's
  rounding modes give results on the stated sides is assumed, not modelled.  The concrete
  instances of G7 (the values the first recipe computes, and that the stepped value is the
  next double) were checked outside Lean (Python floats, `float.hex`, `fractions.Fraction`);
  Lean checks the rational facts stated about those exact values.

  Outcome.  Every statement G1–G7 is PROVED.  None is refuted.  Changes (strengthenings,
  flagged): hypotheses that are not needed were DROPPED: `0 < f0` from `G1_cont_nonneg`,
  `f0 < 1` from `G1_cont_neg` (it follows from `0 < D ≤ 1 − f0`), `0 < f0` and `f0 < 1`
  from `G3_raise`.  In `G4_relaxed_rhs` the hypotheses `0 ≤ δ` and `0 < M ≤ mu f0` are
  derived (from `|β* − β̂| ≤ δ` and `M = min f0 D`, `0 < D ≤ 1 − f0`); the form with them as
  hypotheses is `G4_relaxed_rhs_general`.  Additions are marked "addition".

  Map: theorem → what it says.
  * G1 `G1_cont_nonneg` — `0 ≤ a`, `a / f0 ≤ Q` ⇒ `gammaCont a f0 ≤ Q`;
       `G1_cont_neg` — `a < 0`, `0 < D ≤ 1 − f0`, `(−a) / D ≤ Q` ⇒ `gammaCont a f0 ≤ Q`.
  * G2 `G2_gammaInt_le_low` — `gammaInt a f0 ≤ fract a / f0`;
       `G2_gammaInt_le_high` — `gammaInt a f0 ≤ (1 − fract a) / (1 − f0)`;
       `G2_int_low_branch` — `fract a ≤ F`, `F / f0 ≤ Q` ⇒ `gammaInt a f0 ≤ Q` (no `F ≤ f0`);
       `G2_int_high_branch` — `0 < D ≤ 1 − f0`, `⌈a⌉ − a ≤ U`, `U / D ≤ Q` ⇒
       `gammaInt a f0 ≤ Q`, whatever the exact fraction (also `fract a = 0`, `⌈a⌉ − a = 0`).
  * G3 `G3_raise` — `0 < M ≤ mu f0`, `0 ≤ e`, `γ ≤ Q`, `e / M ≤ R`, `Q + R ≤ G` ⇒
       `γ + e / mu f0 ≤ G`;  `G3_M` — `D ≤ 1 − f0` ⇒ `min f0 D ≤ mu f0`;
       `G3_M_pos` (addition) — `0 < f0`, `0 < D` ⇒ `0 < min f0 D`.
  * G4 per branch: `G4_cont_nonneg`, `G4_cont_neg`, `G4_int_low`, `G4_int_high` — each:
       the branch's hypotheses ⇒ `gamma flag â f0 + e / mu f0 ≤ G` (W6c's `hg`);
       `G4_coefficient_anyM` — `CodeCoef …` with any `0 < M ≤ mu f0` ⇒ the same;
       `G4_coefficient` — `CodeCoef …` with `M = min f0 D` ⇒ the same;
       `G4_upward_cut` — W6c/W11 with `hg` replaced by `Computed (fract β̂) D M τ` for every
       term: `1 − δ / mu f0 − Dr ≤ Σ g·t`, any `Dr ≥ 0`;
       `G4_relaxed_rhs` — the same with the code's `S ≥ δ / M`: `1 − S − Dr ≤ Σ g·t`;
       `G4_relaxed_rhs_general` — `0 < M ≤ mu f0`, `0 ≤ δ`, `δ / M ≤ S` turn any
       `1 − δ / mu f0 − Dr ≤ L` into `1 − S − Dr ≤ L`  (`relaxed_le` its core).
  * G5 `G5_zero_is_zero` — `γ ≤ Q`, `Q = 0` ⇒ `γ = 0`;
       `G5_zero_term` — `|a − â| ≤ 0`, `γ(â) = 0` ⇒ `γ(a) = 0`;
       `G5_cont_zero` — `gammaCont a f0 = 0 ↔ a = 0`;
       `G5_int_zero` — `gammaInt a f0 = 0 ↔ fract a = 0`;
       `G5_drop_zero_terms` (addition) — terms with computed `g = 0` left out:
       `1 − S − Dr ≤ Σ_keep g·t`.
  * G6 `G6_not_trivial` — `0 < M ≤ mu f0`, `0 ≤ δ < M` ⇒ `0 < 1 − δ / mu f0`.
  * G7 (the first recipe refuted; each also `g = gNear + 1 ulp` and the failure of the cut's
       hypothesis `¬ (γ(a) + 0 / mu f0 ≤ g)`):
       `G7_cont` — `a = −1`, `f0 = 0x1.d70a3d70a3d71p-2`, `g = 0x1.da12f684bda13p+0`:
       `g < gammaCont (−1) f0` and `g·(1 − f0) < 1`;
       `G7_int` — `a = 0x1.3333333333333p-2`, `f0 = 0x1.999999999999ap-3`, `g = 7/8`:
       `g < gammaInt a f0`;
       `G7_int_near_half` — `a = 0x1.f68a626c0fd67p-2`, `f0 = 0x1.ee6af41a144b1p-2`,
       `g = 0x1.f8259b4351217p-1`: `g < gammaInt a f0`.
-/

namespace GomoryUpward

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
/-! # New in this file -/

/-! ## Helpers added for this file -/

/-- A positive number over a positive one is positive. -/
theorem div_pos' {a c : Rat} (ha : 0 < a) (hc : 0 < c) : 0 < a / c := by
  have h1 := div_mul_cancel' (a := a) hc
  by_cases h : 0 < a / c
  · exact h
  · have := Rat.mul_nonneg (show 0 ≤ -(a / c) by grind) (Rat.le_of_lt hc)
    grind

/-- Over a positive denominator, a quotient is 0 exactly when its numerator is. -/
theorem div_eq_zero_iff' {a c : Rat} (hc : 0 < c) : a / c = 0 ↔ a = 0 := by
  have h1 := div_mul_cancel' (a := a) hc
  constructor
  · intro h; rw [h] at h1; grind
  · intro h; rw [h, zero_div']

/-- `y < c` with `0 ≤ y`, `c > 0`: `y / c < 1`. -/
theorem div_lt_one' {y c : Rat} (hc : 0 < c) (h : y < c) : y / c < 1 :=
  (Rat.div_lt_iff hc).mpr (by grind)

/-- `x = ⌊x⌋ + fract x`. -/
theorem floor_add_fract (x : Rat) : x = (Rat.floor x : Rat) + fract x := by
  unfold fract; grind

/-- The ceiling of an integer-valued `x` (`fract x = 0`) is `x`: `⌈x⌉ − x = 0`. Core Lean has
`Rat.ceil` (`Rat.ceil_eq_neg_floor_neg : ⌈a⌉ = −⌊−a⌋`), used as it is. -/
theorem ceil_sub_of_fract_zero {x : Rat} (h : fract x = 0) :
    ((Rat.ceil x : Int) : Rat) - x = 0 := by
  have hx : x = ((Rat.floor x : Int) : Rat) := by unfold fract at h; grind
  generalize hn : Rat.floor x = n at hx
  rw [hx, Rat.ceil_intCast]; grind

/-- Otherwise `⌈x⌉ = ⌊x⌋ + 1`: `⌈x⌉ − x = 1 − fract x`. -/
theorem ceil_sub_of_fract_pos {x : Rat} (h : 0 < fract x) :
    ((Rat.ceil x : Int) : Rat) - x = 1 - fract x := by
  have f1 := fract_lt_one x
  have a1 := floor_add_fract x
  have hf : Rat.floor (-x) = -Rat.floor x - 1 := by
    apply floor_eq
    · rw [Rat.intCast_sub, Rat.intCast_neg]; simp; grind
    · rw [Rat.intCast_sub, Rat.intCast_neg]; simp; grind
  rw [Rat.ceil_eq_neg_floor_neg, hf]
  have e : -(-Rat.floor x - 1) = Rat.floor x + 1 := by omega
  rw [e, Rat.intCast_add]; simp; grind

/-- A sum of zeros is 0. -/
theorem lsum_zero {α : Type} : ∀ (xs : List α), lsum xs (fun _ => (0 : Rat)) = 0
  | [] => rfl
  | _ :: xs => by simp only [lsum]; rw [lsum_zero xs]; grind

/-! ## G1: the continuous coefficient, rounded upward -/

/-- **G1 (continuous, `a ≥ 0`).** `a / f0 ≤ Q` ⇒ `gammaCont a f0 ≤ Q`. -/
theorem G1_cont_nonneg (a f0 Q : Rat) (ha : 0 ≤ a) (hQ : a / f0 ≤ Q) :
    gammaCont a f0 ≤ Q := by
  unfold gammaCont; rw [ifPos ha]; exact hQ

/-- **G1 (continuous, `a < 0`).** `0 < D ≤ 1 − f0`, `(−a) / D ≤ Q` ⇒ `gammaCont a f0 ≤ Q`:
dividing by the downward-rounded `D` only raises the quotient. -/
theorem G1_cont_neg (a f0 D Q : Rat) (ha : a < 0) (hD0 : 0 < D)
    (hD : D ≤ 1 - f0) (hQ : (-a) / D ≤ Q) : gammaCont a f0 ≤ Q := by
  unfold gammaCont; rw [ifNeg (show ¬ 0 ≤ a by grind)]
  have := div_le_div_den (a := -a) (by grind) hD0 hD
  grind

/-! ## G2: the integer coefficient, rounded upward -/

/-- **G2.** `gammaInt a f0 ≤ fract a / f0`. -/
theorem G2_gammaInt_le_low (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    gammaInt a f0 ≤ fract a / f0 := by
  rw [gammaInt_eq]
  have f2 := fract_lt_one a
  by_cases hc : fract a ≤ f0
  · rw [ifPos hc]; exact Rat.le_refl
  · rw [ifNeg hc]
    have g1 : (1 - fract a) / (1 - f0) ≤ 1 := div_le_of_le_mul (by grind) (by grind)
    have g2 : 1 ≤ fract a / f0 := le_div_of_mul_le hf0 (by grind)
    grind

/-- **G2.** `gammaInt a f0 ≤ (1 − fract a) / (1 − f0)`. -/
theorem G2_gammaInt_le_high (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    gammaInt a f0 ≤ (1 - fract a) / (1 - f0) := by
  rw [gammaInt_eq]
  have f2 := fract_lt_one a
  by_cases hc : fract a ≤ f0
  · rw [ifPos hc]
    have g1 : fract a / f0 ≤ 1 := div_le_of_le_mul hf0 (by grind)
    have g2 : 1 ≤ (1 - fract a) / (1 - f0) := le_div_of_mul_le (by grind) (by grind)
    grind
  · rw [ifNeg hc]; exact Rat.le_refl

/-- **G2 (low branch).** `fract a ≤ F`, `F / f0 ≤ Q` ⇒ `gammaInt a f0 ≤ Q`. `F ≤ f0` is NOT
assumed: the bound holds whichever branch the exact fraction lies in. -/
theorem G2_int_low_branch (a f0 F Q : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) (hF : fract a ≤ F)
    (hQ : F / f0 ≤ Q) : gammaInt a f0 ≤ Q := by
  have h1 := G2_gammaInt_le_low a f0 hf0 hf1
  have h2 := div_le_div_right hf0 hF
  grind

/-- **G2 (high branch).** `0 < D ≤ 1 − f0`, `⌈a⌉ − a ≤ U`, `U / D ≤ Q` ⇒ `gammaInt a f0 ≤ Q`,
whatever the exact fraction is: below `f0`, above it, or 0 (an integer `a`, where
`⌈a⌉ − a = 0`, not `1 − fract a = 1`). -/
theorem G2_int_high_branch (a f0 D U Q : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) (hD0 : 0 < D)
    (hD : D ≤ 1 - f0) (hU : ((Rat.ceil a : Int) : Rat) - a ≤ U) (hQ : U / D ≤ Q) :
    gammaInt a f0 ≤ Q := by
  have hUD := div_le_div_right hD0 hU
  have f1 := fract_nonneg a
  have f2 := fract_lt_one a
  by_cases hz : fract a = 0
  · have hg : gammaInt a f0 = 0 := by
      rw [gammaInt_eq, ifPos (by grind), hz, zero_div']
    have hc := ceil_sub_of_fract_zero hz
    have hn := div_nonneg' (show 0 ≤ ((Rat.ceil a : Int) : Rat) - a by grind) hD0
    grind
  · have hc := ceil_sub_of_fract_pos (show 0 < fract a by grind)
    rw [hc] at hUD
    have h1 := G2_gammaInt_le_high a f0 hf0 hf1
    have h2 := div_le_div_den (a := 1 - fract a) (by grind) hD0 hD
    grind

/-! ## G3: the raise -/

/-- **G3.** `0 < M ≤ mu f0`, `e ≥ 0`, `γ ≤ Q`, `e / M ≤ R`, `Q + R ≤ G` ⇒ `γ + e / mu f0 ≤ G`. -/
theorem G3_raise (γ e f0 M Q R G : Rat) (hM0 : 0 < M)
    (hM : M ≤ mu f0) (he : 0 ≤ e) (hγ : γ ≤ Q) (hR : e / M ≤ R) (hG : Q + R ≤ G) :
    γ + e / mu f0 ≤ G := by
  have := div_le_div_den he hM0 hM
  grind

/-- **G3.** `D ≤ 1 − f0` ⇒ `min f0 D ≤ mu f0`. -/
theorem G3_M (f0 D : Rat) (hD : D ≤ 1 - f0) : min f0 D ≤ mu f0 := by
  unfold mu; rw [Rat.min_def, Rat.min_def]; split <;> split <;> grind

/-- (addition) `0 < f0`, `0 < D` ⇒ `0 < min f0 D`. -/
theorem G3_M_pos (f0 D : Rat) (hf0 : 0 < f0) (hD0 : 0 < D) : 0 < min f0 D := by
  rw [Rat.min_def]; split <;> grind

/-! ## G4: the coefficient as the code computes it, and the cut -/

/-- **G4 (continuous, `â ≥ 0`).** -/
theorem G4_cont_nonneg (ahat e f0 M Q R G : Rat)
    (hM0 : 0 < M) (hM : M ≤ mu f0) (he : 0 ≤ e) (ha : 0 ≤ ahat) (hQ : ahat / f0 ≤ Q)
    (hR : e / M ≤ R) (hG : Q + R ≤ G) : gamma false ahat f0 + e / mu f0 ≤ G :=
  G3_raise _ e f0 M Q R G hM0 hM he (G1_cont_nonneg ahat f0 Q ha hQ) hR hG

/-- **G4 (continuous, `â < 0`).** -/
theorem G4_cont_neg (ahat e f0 D M Q R G : Rat)
    (hD0 : 0 < D) (hD : D ≤ 1 - f0) (hM0 : 0 < M) (hM : M ≤ mu f0) (he : 0 ≤ e)
    (ha : ahat < 0) (hQ : (-ahat) / D ≤ Q) (hR : e / M ≤ R) (hG : Q + R ≤ G) :
    gamma false ahat f0 + e / mu f0 ≤ G :=
  G3_raise _ e f0 M Q R G hM0 hM he (G1_cont_neg ahat f0 D Q ha hD0 hD hQ) hR hG

/-- **G4 (integer, low branch).** `F ≤ f0` is not needed. -/
theorem G4_int_low (ahat e f0 M F Q R G : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hM0 : 0 < M) (hM : M ≤ mu f0) (he : 0 ≤ e) (hF : fract ahat ≤ F) (hQ : F / f0 ≤ Q)
    (hR : e / M ≤ R) (hG : Q + R ≤ G) : gamma true ahat f0 + e / mu f0 ≤ G :=
  G3_raise _ e f0 M Q R G hM0 hM he (G2_int_low_branch ahat f0 F Q hf0 hf1 hF hQ) hR hG

/-- **G4 (integer, high branch).** Whatever the exact fraction of `â` is. -/
theorem G4_int_high (ahat e f0 D M U Q R G : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hD0 : 0 < D) (hD : D ≤ 1 - f0) (hM0 : 0 < M) (hM : M ≤ mu f0) (he : 0 ≤ e)
    (hU : ((Rat.ceil ahat : Int) : Rat) - ahat ≤ U) (hQ : U / D ≤ Q)
    (hR : e / M ≤ R) (hG : Q + R ≤ G) : gamma true ahat f0 + e / mu f0 ≤ G :=
  G3_raise _ e f0 M Q R G hM0 hM he
    (G2_int_high_branch ahat f0 D U Q hf0 hf1 hD0 hD hU hQ) hR hG

/-- The code's computation of one coefficient `G`, each operation by the direction it is
rounded in. The branch of an integer term is chosen by the COMPUTED `F`; the quotient `Q` is
whatever that branch computes. `D` and `M` belong to the row. -/
def CodeCoef (flag : Bool) (ahat e f0 D M F U Q R G : Rat) : Prop :=
  (flag = false → (0 ≤ ahat → ahat / f0 ≤ Q) ∧ (ahat < 0 → (-ahat) / D ≤ Q)) ∧
  (flag = true → fract ahat ≤ F ∧ (F ≤ f0 → F / f0 ≤ Q) ∧
      (¬ F ≤ f0 → ((Rat.ceil ahat : Int) : Rat) - ahat ≤ U ∧ U / D ≤ Q)) ∧
  e / M ≤ R ∧ Q + R ≤ G

/-- **G4.** The coefficient as computed, with `0 < M ≤ mu f0`, is at least
`γ(â) + e / mu f0`: the hypothesis `hg` of `W6c_computed_cut`. -/
theorem G4_coefficient_anyM (flag : Bool) (ahat e f0 D M F U Q R G : Rat) (hf0 : 0 < f0)
    (hf1 : f0 < 1) (hD0 : 0 < D) (hD : D ≤ 1 - f0) (hM0 : 0 < M) (hM : M ≤ mu f0)
    (he : 0 ≤ e) (hc : CodeCoef flag ahat e f0 D M F U Q R G) :
    gamma flag ahat f0 + e / mu f0 ≤ G := by
  obtain ⟨hcont, hint, hR, hG⟩ := hc
  cases flag with
  | false =>
    obtain ⟨h1, h2⟩ := hcont rfl
    by_cases ha : 0 ≤ ahat
    · exact G4_cont_nonneg ahat e f0 M Q R G hM0 hM he ha (h1 ha) hR hG
    · exact G4_cont_neg ahat e f0 D M Q R G hD0 hD hM0 hM he (by grind)
        (h2 (by grind)) hR hG
  | true =>
    obtain ⟨hF, hlow, hhigh⟩ := hint rfl
    by_cases hb : F ≤ f0
    · exact G4_int_low ahat e f0 M F Q R G hf0 hf1 hM0 hM he hF (hlow hb) hR hG
    · obtain ⟨hU, hQ⟩ := hhigh hb
      exact G4_int_high ahat e f0 D M U Q R G hf0 hf1 hD0 hD hM0 hM he hU hQ hR hG

/-- **G4.** The same with `M = min f0 D`, as the code takes it. -/
theorem G4_coefficient (flag : Bool) (ahat e f0 D M F U Q R G : Rat) (hf0 : 0 < f0)
    (hf1 : f0 < 1) (hD0 : 0 < D) (hD : D ≤ 1 - f0) (hMdef : M = min f0 D) (he : 0 ≤ e)
    (hc : CodeCoef flag ahat e f0 D M F U Q R G) :
    gamma flag ahat f0 + e / mu f0 ≤ G := by
  subst hMdef
  exact G4_coefficient_anyM flag ahat e f0 D _ F U Q R G hf0 hf1 hD0 hD
    (G3_M_pos f0 D hf0 hD0) (G3_M f0 D hD) he hc

/-- A term as the code computes it: the exact `a′` (unknown to the code), the computed `â`,
the error bound `e`, the value `t`, the flag, the intermediate results `F`, `U`, `Q`, `R` and
the coefficient `g`. -/
structure UTerm where
  a : Rat
  ahat : Rat
  e : Rat
  t : Rat
  flag : Bool
  F : Rat
  U : Rat
  Q : Rat
  R : Rat
  g : Rat

/-- The `CTerm` of W6c behind a computed term. -/
def UTerm.toC (τ : UTerm) : CTerm := ⟨τ.a, τ.ahat, τ.e, τ.g, τ.t, τ.flag⟩

/-- `τ.g` was computed as the code does, in a row with fraction `f0`, `D`, `M`. -/
def Computed (f0 D M : Rat) (τ : UTerm) : Prop :=
  CodeCoef τ.flag τ.ahat τ.e f0 D M τ.F τ.U τ.Q τ.R τ.g

/-- **G4, the cut.** W6c / W11 with `hg` replaced by "every coefficient was computed as the
code does, every operation rounded upward (`D` downward), `M = min f0 D`":
`Σ_j g_j·t_j ≥ 1 − δ / mu f0 − Dr` for any `Dr ≥ 0`. -/
theorem G4_upward_cut (ts : List UTerm) (z : Int) (βstar βhat δ D M Dr : Rat)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ ts, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hD0 : 0 < D) (hD : D ≤ 1 - fract βhat) (hMdef : M = min (fract βhat) D)
    (hc : ∀ τ ∈ ts, Computed (fract βhat) D M τ)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) (hDr : 0 ≤ Dr) :
    1 - δ / mu (fract βhat) - Dr ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have hf1 := fract_lt_one βhat
  have h := W11_code_shape (ts.map UTerm.toC) z βstar βhat δ Dr
    (by intro x hx; rw [List.mem_map] at hx; obtain ⟨τ, hτ, rfl⟩ := hx; exact ht τ hτ)
    (by intro x hx; rw [List.mem_map] at hx; obtain ⟨τ, hτ, rfl⟩ := hx; exact hint τ hτ)
    (by intro x hx; rw [List.mem_map] at hx; obtain ⟨τ, hτ, rfl⟩ := hx; exact he τ hτ)
    (by
      intro x hx; rw [List.mem_map] at hx; obtain ⟨τ, hτ, rfl⟩ := hx
      exact G4_coefficient τ.flag τ.ahat τ.e (fract βhat) D M τ.F τ.U τ.Q τ.R τ.g hf0 hf1
        hD0 hD hMdef (Rat.le_trans (qabs_nonneg _) (he τ hτ)) (hc τ hτ))
    (by rw [lsum_map]; exact hrow) hδ hf0 hDr
  rw [lsum_map] at h
  exact h

/-- The right-hand side relaxed by the computed `S ≥ δ / M` is not above the proven one. -/
theorem relaxed_le (f0 M δ S Dr : Rat) (hM0 : 0 < M) (hM : M ≤ mu f0) (hδ0 : 0 ≤ δ)
    (hS : δ / M ≤ S) : 1 - S - Dr ≤ 1 - δ / mu f0 - Dr := by
  have := div_le_div_den hδ0 hM0 hM
  grind

/-- **G4, the right-hand side the code hands out.** As `G4_upward_cut`, with the relaxation
`S ≥ δ / M` the code computes: `Σ_j g_j·t_j ≥ 1 − S − Dr`. (`0 ≤ δ` and `0 < M ≤ mu f0`
follow from the other hypotheses.) -/
theorem G4_relaxed_rhs (ts : List UTerm) (z : Int) (βstar βhat δ D M S Dr : Rat)
    (ht : ∀ τ ∈ ts, 0 ≤ τ.t) (hint : ∀ τ ∈ ts, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ ts, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hD0 : 0 < D) (hD : D ≤ 1 - fract βhat) (hMdef : M = min (fract βhat) D)
    (hc : ∀ τ ∈ ts, Computed (fract βhat) D M τ)
    (hrow : lsum ts (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) (hS : δ / M ≤ S) (hDr : 0 ≤ Dr) :
    1 - S - Dr ≤ lsum ts (fun τ => τ.g * τ.t) := by
  have h := G4_upward_cut ts z βstar βhat δ D M Dr ht hint he hD0 hD hMdef hc hrow hδ hf0 hDr
  have hM0 : 0 < M := by rw [hMdef]; exact G3_M_pos _ D hf0 hD0
  have hM : M ≤ mu (fract βhat) := by rw [hMdef]; exact G3_M _ D hD
  have hδ0 : 0 ≤ δ := Rat.le_trans (qabs_nonneg _) hδ
  have := relaxed_le (fract βhat) M δ S Dr hM0 hM hδ0 hS
  exact Rat.le_trans this h

/-- **G4, in the general form asked** (`0 < M ≤ mu f0`, `0 ≤ δ`, `δ / M ≤ S`): any cut
`1 − δ / mu f0 − Dr ≤ Σ g·t` stays valid with the right-hand side `1 − S − Dr`. -/
theorem G4_relaxed_rhs_general (f0 M δ S Dr lhs : Rat) (hM0 : 0 < M) (hM : M ≤ mu f0)
    (hδ0 : 0 ≤ δ) (hS : δ / M ≤ S) (hcut : 1 - δ / mu f0 - Dr ≤ lhs) : 1 - S - Dr ≤ lhs :=
  Rat.le_trans (relaxed_le f0 M δ S Dr hM0 hM hδ0 hS) hcut

/-! ## G5: zero coefficients -/

/-- **G5.** A coefficient computed upward as exactly 0 means γ is exactly 0. -/
theorem G5_zero_is_zero (flag : Bool) (ahat f0 Q : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1)
    (hQ : gamma flag ahat f0 ≤ Q) (h0 : Q = 0) : gamma flag ahat f0 = 0 := by
  have := W6b_gamma_nonneg flag ahat f0 hf0 hf1
  grind

/-- **G5.** With no error (`|a − â| ≤ 0`) and `γ(â) = 0`: `γ(a) = 0`; the term contributes
nothing and may be left out. -/
theorem G5_zero_term (flag : Bool) (a ahat f0 : Rat) (he : qabs (a - ahat) ≤ 0)
    (h0 : gamma flag ahat f0 = 0) : gamma flag a f0 = 0 := by
  obtain ⟨h1, h2⟩ := qabs_le_elim he
  have : a = ahat := by grind
  rw [this]; exact h0

/-- **G5.** `gammaCont a f0 = 0 ↔ a = 0`. -/
theorem G5_cont_zero (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    gammaCont a f0 = 0 ↔ a = 0 := by
  unfold gammaCont
  by_cases ha : 0 ≤ a
  · rw [ifPos ha]; exact div_eq_zero_iff' hf0
  · rw [ifNeg ha]
    have := div_pos' (a := -a) (c := 1 - f0) (by grind) (by grind)
    constructor <;> intro h <;> grind

/-- **G5.** `gammaInt a f0 = 0 ↔ fract a = 0`. -/
theorem G5_int_zero (a f0 : Rat) (hf0 : 0 < f0) (hf1 : f0 < 1) :
    gammaInt a f0 = 0 ↔ fract a = 0 := by
  rw [gammaInt_eq]
  have f2 := fract_lt_one a
  by_cases hc : fract a ≤ f0
  · rw [ifPos hc]; exact div_eq_zero_iff' hf0
  · rw [ifNeg hc]
    have := div_pos' (a := 1 - fract a) (c := 1 - f0) (by grind) (by grind)
    constructor <;> intro h <;> grind

/-- (addition) Terms whose computed coefficient is exactly 0 may be left out of a computed
cut: `Σ_keep g·t ≥ 1 − S − Dr`. -/
theorem G5_drop_zero_terms (keep drop : List UTerm) (z : Int) (βstar βhat δ D M S Dr : Rat)
    (ht : ∀ τ ∈ keep ++ drop, 0 ≤ τ.t)
    (hint : ∀ τ ∈ keep ++ drop, τ.flag = true → IsInt τ.t)
    (he : ∀ τ ∈ keep ++ drop, qabs (τ.a - τ.ahat) ≤ τ.e)
    (hD0 : 0 < D) (hD : D ≤ 1 - fract βhat) (hMdef : M = min (fract βhat) D)
    (hc : ∀ τ ∈ keep ++ drop, Computed (fract βhat) D M τ)
    (hzero : ∀ τ ∈ drop, τ.g = 0)
    (hrow : lsum (keep ++ drop) (fun τ => τ.a * τ.t) + (z : Rat) = βstar)
    (hδ : qabs (βstar - βhat) ≤ δ) (hf0 : 0 < fract βhat) (hS : δ / M ≤ S) (hDr : 0 ≤ Dr) :
    1 - S - Dr ≤ lsum keep (fun τ => τ.g * τ.t) := by
  have h := G4_relaxed_rhs (keep ++ drop) z βstar βhat δ D M S Dr ht hint he hD0 hD hMdef hc
    hrow hδ hf0 hS hDr
  rw [lsum_append] at h
  have h1 := lsum_le (fun τ : UTerm => τ.g * τ.t) (fun _ => 0) drop
    (fun τ hτ => by rw [hzero τ hτ]; grind)
  rw [lsum_zero] at h1
  grind

/-! ## G6: a row that passes the code's test -/

/-- **G6.** `0 < M ≤ mu f0`, `0 ≤ δ < M` ⇒ `0 < 1 − δ / mu f0`. -/
theorem G6_not_trivial (f0 M δ : Rat) (hM0 : 0 < M) (hM : M ≤ mu f0) (hδ0 : 0 ≤ δ)
    (hδ : δ < M) : 0 < 1 - δ / mu f0 := by
  have h1 := div_le_div_den hδ0 hM0 hM
  have h2 := div_lt_one' hM0 hδ
  grind

/-! ## G7: the recipe this replaces (to nearest, then one step up), refuted on doubles

Each instance: the doubles as exact rationals `mantissa / 2^k` (from Python `float.hex` and
`fractions.Fraction`), `gNear` the double the first recipe computed to nearest, `g` the next
double above it. In each, `g` is still BELOW the exact γ of the same two doubles, so the cut's
hypothesis `γ(a) + 0 / mu f0 ≤ g` fails (with error 0). That `gNear` is what binary64
round-to-nearest gives and that `g` is the next double were checked outside Lean (Python);
Lean checks the rational facts stated (and that `g − gNear` is one ulp of the binade). -/

/-- f0 = 0x1.d70a3d70a3d71p-2 (the double 0.46). -/
def c1f0 : Rat := 8286623314361713 / 2 ^ 54
/-- computed to nearest: 0x1.da12f684bda12p+0. -/
def c1gNear : Rat := 8339999309945362 / 2 ^ 52
/-- stepped: 0x1.da12f684bda13p+0. -/
def c1g : Rat := 8339999309945363 / 2 ^ 52

/-- **G7 (continuous).** `a = −1`, `f0` = the double 0.46: `g < gammaCont (−1) f0`, that is
`g·(1 − f0) < 1`; the cut's hypothesis fails. -/
theorem G7_cont :
    c1g = c1gNear + 1 / 2 ^ 52 ∧ 0 < c1f0 ∧ c1f0 < 1 ∧
    c1g < gammaCont (-1) c1f0 ∧ c1g * (1 - c1f0) < 1 ∧
    ¬ (gamma false (-1) c1f0 + 0 / mu c1f0 ≤ c1g) := by
  decide +kernel

/-- a = 0x1.3333333333333p-2 (the double 0.3). -/
def c2a : Rat := 5404319552844595 / 2 ^ 54
/-- f0 = 0x1.999999999999ap-3 (the double 0.2). -/
def c2f0 : Rat := 7205759403792794 / 2 ^ 55
/-- computed to nearest: 0x1.bffffffffffffp-1. -/
def c2gNear : Rat := 7881299347898367 / 2 ^ 53
/-- stepped: 0x1.c000000000000p-1 = 0.875. -/
def c2g : Rat := 7881299347898368 / 2 ^ 53

/-- **G7 (integer).** `a` = the double 0.3, `f0` = the double 0.2: `fract a = a > f0`,
`g = 7/8 < gammaInt a f0`; the cut's hypothesis fails. -/
theorem G7_int :
    c2g = c2gNear + 1 / 2 ^ 53 ∧ c2g = 7 / 8 ∧ 0 < c2f0 ∧ c2f0 < 1 ∧
    fract c2a = c2a ∧ c2f0 < fract c2a ∧
    c2g < gammaInt c2a c2f0 ∧ c2g * (1 - c2f0) < 1 - c2a ∧
    ¬ (gamma true c2a c2f0 + 0 / mu c2f0 ≤ c2g) := by
  decide +kernel

/-- a = 0x1.f68a626c0fd67p-2. -/
def c3a : Rat := 8840787102072167 / 2 ^ 54
/-- f0 = 0x1.ee6af41a144b1p-2. -/
def c3f0 : Rat := 8697889696072881 / 2 ^ 54
/-- computed to nearest: 0x1.f8259b4351216p-1. -/
def c3gNear : Rat := 8869046065107478 / 2 ^ 53
/-- stepped: 0x1.f8259b4351217p-1. -/
def c3g : Rat := 8869046065107479 / 2 ^ 53

/-- **G7 (integer, near one half).** `fract a = a > f0`: `g < gammaInt a f0`; the cut's
hypothesis fails. -/
theorem G7_int_near_half :
    c3g = c3gNear + 1 / 2 ^ 53 ∧ 0 < c3f0 ∧ c3f0 < 1 ∧
    fract c3a = c3a ∧ c3f0 < fract c3a ∧
    c3g < gammaInt c3a c3f0 ∧ c3g * (1 - c3f0) < 1 - c3a ∧
    ¬ (gamma true c3a c3f0 + 0 / mu c3f0 ≤ c3g) := by
  decide +kernel

end GomoryUpward

#print axioms GomoryUpward.div_pos'
#print axioms GomoryUpward.div_eq_zero_iff'
#print axioms GomoryUpward.div_lt_one'
#print axioms GomoryUpward.floor_add_fract
#print axioms GomoryUpward.ceil_sub_of_fract_zero
#print axioms GomoryUpward.ceil_sub_of_fract_pos
#print axioms GomoryUpward.lsum_zero
#print axioms GomoryUpward.G1_cont_nonneg
#print axioms GomoryUpward.G1_cont_neg
#print axioms GomoryUpward.G2_gammaInt_le_low
#print axioms GomoryUpward.G2_gammaInt_le_high
#print axioms GomoryUpward.G2_int_low_branch
#print axioms GomoryUpward.G2_int_high_branch
#print axioms GomoryUpward.G3_raise
#print axioms GomoryUpward.G3_M
#print axioms GomoryUpward.G3_M_pos
#print axioms GomoryUpward.G4_cont_nonneg
#print axioms GomoryUpward.G4_cont_neg
#print axioms GomoryUpward.G4_int_low
#print axioms GomoryUpward.G4_int_high
#print axioms GomoryUpward.G4_coefficient_anyM
#print axioms GomoryUpward.G4_coefficient
#print axioms GomoryUpward.G4_upward_cut
#print axioms GomoryUpward.relaxed_le
#print axioms GomoryUpward.G4_relaxed_rhs
#print axioms GomoryUpward.G4_relaxed_rhs_general
#print axioms GomoryUpward.G5_zero_is_zero
#print axioms GomoryUpward.G5_zero_term
#print axioms GomoryUpward.G5_cont_zero
#print axioms GomoryUpward.G5_int_zero
#print axioms GomoryUpward.G5_drop_zero_terms
#print axioms GomoryUpward.G6_not_trivial
#print axioms GomoryUpward.G7_cont
#print axioms GomoryUpward.G7_int
#print axioms GomoryUpward.G7_int_near_half
