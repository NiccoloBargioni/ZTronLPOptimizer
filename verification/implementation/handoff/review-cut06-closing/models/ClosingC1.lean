/-
  GomoryFreeColumn.lean — exact-arithmetic claims behind row CUT-06.4 of
  SPECIFICATION-v0.2.md: a column without bounds (a free column) in a substituted Gomory cut.

  The finding.  A cut was refused as unbounded because the coefficient computed for a free
  column differed from the exact one by a rounding of about 2⁻⁵⁵.  On a free column no stored
  coefficient other than the exact one keeps the cut valid (`F4e_free_column`,
  `F4e_every_repair_fails` of GomorySubstitution.lean), so the usual "move the coefficient to
  the weak side and lower the right-hand side" cannot pay for it.

  The idea.  The cut was obtained by substituting rows into a cut on non-negative slacks.  For
  a row `i` that holds the column (`a_k ≠ 0`), with side `σ ∈ {+1, −1}`, its slack
  `t(x) = σ·(Σ_j a_j·x_j − b) ≥ 0` at every feasible point, so `δ·t(x)` with `δ ≥ 0` may be
  added to the cut.  Choosing `δ = (c′ − c_k)/(σ·a_k)` with `c′` stored on the side
  `s = sign(σ·a_k)` of `ĉ_k`, at least `E_k` away, makes the exact coefficient on the free
  column equal to the stored `c′` (no error left there); every other column and the constant
  take an extra error at most `Δ·|a_j|`, `Δ·|b|`, with `Δ = (|c′ − ĉ_k| + E_k)/|a_k|`.

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  The `qabs` helpers,
  `le_div_of_mul_le` and `lsum` are copied from GomorySubstitution.lean.  Concrete numbers are
  checked by `decide +kernel`.  Check with:  lean GomoryFreeColumn.lean
-/

namespace GomoryFreeColumn

/-! # Copied from GomorySubstitution.lean -/

/-! ## Absolute value -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind
theorem le_qabs (x : Rat) : x ≤ qabs x := by unfold qabs; split <;> grind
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
theorem qabs_pos_of_ne {x : Rat} (h : x ≠ 0) : 0 < qabs x := by unfold qabs; split <;> grind

/-! ## Division -/

theorem div_mul_cancel' {a c : Rat} (hc : 0 < c) : a / c * c = a :=
  Rat.div_mul_cancel (by grind)

/-- `y·c ≤ x` and `c > 0` give `y ≤ x / c`. -/
theorem le_div_of_mul_le {x y c : Rat} (hc : 0 < c) (h : y * c ≤ x) : y ≤ x / c := by
  have h1 := div_mul_cancel' (a := x) hc
  by_cases hy : y ≤ x / c
  · exact hy
  · have := Rat.mul_lt_mul_of_pos_left (show x / c < y by grind) hc
    grind

/-! ## Sums over lists -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-! # New -/

/-! ## Helpers -/

theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

theorem lsum_mul_left {α : Type} (k : Rat) (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => k * f x) = k * lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_mul_left k f xs]; grind

/-- A side is `+1` or `−1`: its absolute value is `1`. -/
theorem qabs_side {σ : Rat} (hσ : σ = 1 ∨ σ = -1) : qabs σ = 1 := by
  rcases hσ with h | h <;> subst h <;> decide +kernel

/-- `σ·a_k ≠ 0` for a side `σ` and `a_k ≠ 0`. -/
theorem side_mul_ne {σ ak : Rat} (hσ : σ = 1 ∨ σ = -1) (hak : ak ≠ 0) : σ * ak ≠ 0 := by
  rcases hσ with h | h <;> subst h <;> grind

/-- `|σ·a| = |a|` for a side `σ`. -/
theorem qabs_side_mul {σ : Rat} (hσ : σ = 1 ∨ σ = -1) (a : Rat) : qabs (σ * a) = qabs a := by
  rw [qabs_mul, qabs_side hσ]; grind

/-- The multiplier of the row: `δ = (c′ − c_k)/(σ·a_k)`. -/
def delta (ck c' σ ak : Rat) : Rat := (c' - ck) / (σ * ak)

/-- The bound on it the computer can evaluate: `Δ = (|c′ − ĉ_k| + E_k)/|a_k|`. -/
def Delta (chat E c' ak : Rat) : Rat := (qabs (c' - chat) + E) / qabs ak

/-- `δ·(σ·a_k) = c′ − c_k`. -/
theorem delta_mul (ck c' σ ak : Rat) (hσ : σ = 1 ∨ σ = -1) (hak : ak ≠ 0) :
    delta ck c' σ ak * (σ * ak) = c' - ck := by
  unfold delta; exact Rat.div_mul_cancel (side_mul_ne hσ hak)

/-! ## R1 to R3: the multiplier -/

/-- **R1 (the multiplier is non-negative).** With `|c_k − ĉ_k| ≤ E_k` and `c′` on the side
`s = sign(σ·a_k)` of `ĉ_k`, at least `E_k` away (`σ·a_k > 0 → ĉ_k + E_k ≤ c′`,
`σ·a_k < 0 → c′ ≤ ĉ_k − E_k`): `δ = (c′ − c_k)/(σ·a_k) ≥ 0`, so adding `δ` times the row's
slack is allowed. -/
theorem R1_delta_nonneg (ck chat E c' σ ak : Rat) (hak : ak ≠ 0) (hσ : σ = 1 ∨ σ = -1)
    (hE : qabs (ck - chat) ≤ E)
    (hpos : 0 < σ * ak → chat + E ≤ c') (hneg : σ * ak < 0 → c' ≤ chat - E) :
    0 ≤ delta ck c' σ ak := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hE
  have hm := delta_mul ck c' σ ak hσ hak
  have hne := side_mul_ne hσ hak
  apply Classical.byContradiction
  intro hd
  by_cases hp : 0 < σ * ak
  · have := hpos hp
    have := Rat.mul_pos (show 0 < -delta ck c' σ ak by grind) hp
    grind
  · have hn : σ * ak < 0 := by grind
    have := hneg hn
    have := Rat.mul_pos (show 0 < -delta ck c' σ ak by grind) (show 0 < -(σ * ak) by grind)
    grind

/-- **R2 (the multiplier is bounded by a number the computer knows).**
`δ ≤ Δ = (|c′ − ĉ_k| + E_k)/|a_k|`.  (Holds for any `c′`; only `|c_k − ĉ_k| ≤ E_k`, `a_k ≠ 0`
and `σ = ±1` are used.) -/
theorem R2_delta_bound (ck chat E c' σ ak : Rat) (hak : ak ≠ 0) (hσ : σ = 1 ∨ σ = -1)
    (hE : qabs (ck - chat) ≤ E) :
    delta ck c' σ ak ≤ Delta chat E c' ak := by
  unfold Delta
  apply le_div_of_mul_le (qabs_pos_of_ne hak)
  have hm := delta_mul ck c' σ ak hσ hak
  have h1 := Rat.mul_le_mul_of_nonneg_right (le_qabs (delta ck c' σ ak)) (qabs_nonneg ak)
  have h2 : qabs (delta ck c' σ ak) * qabs ak = qabs (c' - ck) := by
    rw [← qabs_side_mul hσ ak, ← qabs_mul, hm]
  have h3 := qabs_add_le (c' - chat) (chat - ck)
  have h4 : qabs (chat - ck) = qabs (ck - chat) := by
    rw [show chat - ck = -(ck - chat) by grind, qabs_neg]
  rw [show c' - chat + (chat - ck) = c' - ck by grind] at h3
  grind

/-- **R3 (no error is left on the free column).** The exact coefficient of the new cut on
column `k`, `c_k + δ·σ·a_k`, IS the stored number `c′`. -/
theorem R3_exact_on_the_column (ck c' σ ak : Rat) (hak : ak ≠ 0) (hσ : σ = 1 ∨ σ = -1) :
    ck + delta ck c' σ ak * σ * ak = c' := by
  have hm := delta_mul ck c' σ ak hσ hak
  grind

/-! ## R4: the other columns and the constant -/

/-- **R4 (another column).** For any `0 ≤ δ ≤ Δ` and a side `σ = ±1`: from
`|c_j − ĉ_j| ≤ E_j`, the new exact coefficient `c_j + δ·σ·a_j` is within `E_j + Δ·|a_j|` of the
stored `ĉ_j`. -/
theorem R4_other_column (cj chat E aj σ δ Δ : Rat) (hσ : σ = 1 ∨ σ = -1)
    (hd0 : 0 ≤ δ) (hdΔ : δ ≤ Δ) (hE : qabs (cj - chat) ≤ E) :
    qabs ((cj + δ * σ * aj) - chat) ≤ E + Δ * qabs aj := by
  have h1 := qabs_add_le (cj - chat) (δ * σ * aj)
  have h2 : qabs (δ * σ * aj) = δ * qabs aj := by
    rw [show δ * σ * aj = δ * (σ * aj) by grind, qabs_mul, qabs_side_mul hσ,
      qabs_of_nonneg hd0]
  have h3 := Rat.mul_le_mul_of_nonneg_right hdΔ (qabs_nonneg aj)
  rw [show cj - chat + δ * σ * aj = cj + δ * σ * aj - chat by grind] at h1
  grind

/-- **R4 (the constant).** With the cut written `Σ c_j·x_j ≥ ρ + C`, `|C − Ĉ| ≤ E_C`: the new
constant `C + δ·σ·b` is within `E_C + Δ·|b|` of `Ĉ`. -/
theorem R4_constant (C Chat EC b σ δ Δ : Rat) (hσ : σ = 1 ∨ σ = -1)
    (hd0 : 0 ≤ δ) (hdΔ : δ ≤ Δ) (hE : qabs (C - Chat) ≤ EC) :
    qabs ((C + δ * σ * b) - Chat) ≤ EC + Δ * qabs b :=
  R4_other_column C Chat EC b σ δ Δ hσ hd0 hdΔ hE

/-! ## R5 to R7: the new cut at a point -/

/-- **R5 (slack, as an equation).** The slack of the new cut is the old slack plus `δ` times
the row's slack: `((R + δσA) + (c_k + δσa_k)·x) − (L + δσb) = (R + c_k·x − L) +
δ·σ·(A + a_k·x − b)`.  (`R`, `A`: the rest of the cut's left side and of the row's activity.) -/
theorem R5_slack (R A L ck ak b σ δ x : Rat) :
    ((R + δ * σ * A) + (ck + δ * σ * ak) * x) - (L + δ * σ * b) =
      (R + ck * x - L) + δ * (σ * (A + ak * x - b)) := by
  grind

/-- **R5 (the new cut holds).** Wherever the old cut `L ≤ R + c_k·x` and the row's side
`0 ≤ σ·(A + a_k·x − b)` hold, and `δ ≥ 0`: `L + δσb ≤ (R + δσA) + (c_k + δσa_k)·x`. -/
theorem R5_cut_holds (R A L ck ak b σ δ x : Rat) (hcut : L ≤ R + ck * x)
    (hrow : 0 ≤ σ * (A + ak * x - b)) (hd : 0 ≤ δ) :
    L + δ * σ * b ≤ (R + δ * σ * A) + (ck + δ * σ * ak) * x := by
  have h1 := R5_slack R A L ck ak b σ δ x
  have h2 := Rat.mul_nonneg hd hrow
  grind

/-- **R6 (no cost at the row's side).** At a point where the row is at its side
(`σ·(A + a_k·x − b) = 0`, as at the LP point when that row's logical is nonbasic at that bound),
the slack of the new cut equals the slack of the old one, for every `δ`: the repair costs no
violation there. -/
theorem R6_no_cost_at_the_side (R A L ck ak b σ δ x : Rat) (hside : σ * (A + ak * x - b) = 0) :
    ((R + δ * σ * A) + (ck + δ * σ * ak) * x) - (L + δ * σ * b) = R + ck * x - L := by
  rw [R5_slack, hside]; grind

/-- **R7 (a zero entry keeps a column).** A column `p` with `a_p = 0` in the row keeps its
exact coefficient: `c_p + δ·σ·0 = c_p`.  So a column made exact by an earlier repair stays
exact when a later repair uses a row with a zero on it. -/
theorem R7_zero_entry_keeps_a_column (cp σ δ : Rat) : cp + δ * σ * 0 = cp := by
  grind

/-! ## R8: the side matters -/

/-- **R8 (the right side, numbers).** `c_k = 1/4`, `ĉ_k = 1/4 + 1/1024`, `E_k = 1/512`,
`a_k = 2`, `σ = −1` (so `σ·a_k = −2 < 0`, `s = −1`), `b = 3`.  With `c′ = ĉ_k − E_k = 255/1024`
(the right side: `s·(c′ − ĉ_k) = E_k`): `δ = 1/2048 ≥ 0`, `Δ = 1/512`, `δ ≤ Δ`, and
`c_k + δ·σ·a_k = c′`.  With `c′ = ĉ_k + E_k = 259/1024` (the wrong side:
`s·(c′ − ĉ_k) = −E_k < 0`): `δ = −3/2048 < 0`. -/
theorem R8_right_side_example :
    let ck : Rat := 1/4
    let chat : Rat := 1/4 + 1/1024
    let E : Rat := 1/512
    let ak : Rat := 2
    let σ : Rat := -1
    let s : Rat := -1
    let right : Rat := chat - E
    let wrong : Rat := chat + E
    qabs (ck - chat) ≤ E ∧ σ * ak < 0 ∧
    right = 255/1024 ∧ s * (right - chat) = E ∧
    delta ck right σ ak = 1/2048 ∧ Delta chat E right ak = 1/512 ∧
    0 ≤ delta ck right σ ak ∧ delta ck right σ ak ≤ Delta chat E right ak ∧
    ck + delta ck right σ ak * σ * ak = right ∧
    wrong = 259/1024 ∧ s * (wrong - chat) < 0 ∧
    delta ck wrong σ ak = -3/2048 ∧ delta ck wrong σ ak < 0 := by
  decide +kernel

/-- **R8 (the wrong side fails).** The numbers of `R8_right_side_example` with a second
column `y`: the exact cut `(1/4)·x_k + 1·y ≥ 0` and the row `2·x_k + 1·y ≤ 3` (`σ = −1`,
`b = 3`, `a_y = 1`), at the point `x_k = 0`, `y = 0`, where the old cut (`0 ≥ 0`) and the
row's side (`0 ≤ 3`) hold.  The cut "repaired" with `c′ = ĉ_k + E_k` (wrong side,
`δ = −3/2048`), `(259/1024)·x_k + (2051/2048)·y ≥ 9/2048`, is violated there (`0 < 9/2048`);
the one repaired with `c′ = ĉ_k − E_k` (`δ = 1/2048`), `(255/1024)·x_k + (2047/2048)·y ≥
−3/2048`, holds. -/
theorem R8_wrong_side_fails :
    let ck : Rat := 1/4
    let chat : Rat := 1/4 + 1/1024
    let E : Rat := 1/512
    let ak : Rat := 2
    let σ : Rat := -1
    let b : Rat := 3
    let cy : Rat := 1
    let ay : Rat := 1
    let L : Rat := 0
    let xk : Rat := 0
    let y : Rat := 0
    let wrong : Rat := chat + E
    let right : Rat := chat - E
    let δw := delta ck wrong σ ak
    let δr := delta ck right σ ak
    -- the old cut and the row's side hold at the point
    L ≤ ck * xk + cy * y ∧ 0 ≤ σ * (ak * xk + ay * y - b) ∧
    -- the wrong-side cut: its coefficients, and it fails
    ck + δw * σ * ak = wrong ∧ cy + δw * σ * ay = 2051/2048 ∧ L + δw * σ * b = 9/2048 ∧
    ¬ (L + δw * σ * b ≤ (ck + δw * σ * ak) * xk + (cy + δw * σ * ay) * y) ∧
    -- the right-side cut: its coefficients, and it holds
    ck + δr * σ * ak = right ∧ cy + δr * σ * ay = 2047/2048 ∧ L + δr * σ * b = -3/2048 ∧
    L + δr * σ * b ≤ (ck + δr * σ * ak) * xk + (cy + δr * σ * ay) * y := by
  decide +kernel

/-! ## R9: any number of columns -/

/-- A column at a point: exact cut coefficient `c`, row coefficient `a`, value `x`. -/
structure Col where
  c : Rat
  a : Rat
  x : Rat

/-- **R9 (slack, list form).** For columns `cs`:
`Σ (c_j + δσa_j)·x_j − (L + δσb) = (Σ c_j·x_j − L) + δ·σ·(Σ a_j·x_j − b)`. -/
theorem R9_slack_list (cs : List Col) (σ b δ L : Rat) :
    lsum cs (fun j => (j.c + δ * σ * j.a) * j.x) - (L + δ * σ * b) =
      (lsum cs (fun j => j.c * j.x) - L) + δ * (σ * (lsum cs (fun j => j.a * j.x) - b)) := by
  have h1 : lsum cs (fun j => (j.c + δ * σ * j.a) * j.x) =
      lsum cs (fun j => j.c * j.x + (δ * σ) * (j.a * j.x)) := by
    have e : (fun j : Col => (j.c + δ * σ * j.a) * j.x) =
        (fun j : Col => j.c * j.x + (δ * σ) * (j.a * j.x)) := by
      funext j; grind
    rw [e]
  rw [h1, lsum_add (fun j : Col => j.c * j.x) (fun j : Col => (δ * σ) * (j.a * j.x)),
    lsum_mul_left (δ * σ) (fun j : Col => j.a * j.x)]
  grind

/-- **R9 (the new cut holds, list form).** If `L ≤ Σ c_j·x_j`, `0 ≤ σ·(Σ a_j·x_j − b)` and
`δ ≥ 0`, then `L + δσb ≤ Σ (c_j + δσa_j)·x_j`. -/
theorem R9_cut_holds_list (cs : List Col) (σ b δ L : Rat)
    (hcut : L ≤ lsum cs (fun j => j.c * j.x))
    (hrow : 0 ≤ σ * (lsum cs (fun j => j.a * j.x) - b)) (hd : 0 ≤ δ) :
    L + δ * σ * b ≤ lsum cs (fun j => (j.c + δ * σ * j.a) * j.x) := by
  have h1 := R9_slack_list cs σ b δ L
  have h2 := Rat.mul_nonneg hd hrow
  grind

/-! ## R10: the whole step -/

/-- **R10 (a free column paid by a row).** The free column `k` has exact coefficient `c_k`,
computed `ĉ_k` with `|c_k − ĉ_k| ≤ E_k`; a row holds it (`a_k ≠ 0`) with side `σ = ±1` and
right-hand side `b`; the stored `c′` lies on the side `sign(σ·a_k)` of `ĉ_k`, at least `E_k`
away.  Then there is ONE multiplier `δ = (c′ − c_k)/(σ·a_k)`, chosen before any point, with
`0 ≤ δ ≤ Δ = (|c′ − ĉ_k| + E_k)/|a_k|`, such that:
* at EVERY point — every value `x_k` of the free column, any other columns `others` (exact
  cut coefficient, row coefficient, value), any `L` — where the old cut
  `L ≤ Σ_{others} c_j·x_j + c_k·x_k` and the row's side `0 ≤ σ·(Σ_{others} a_j·x_j + a_k·x_k − b)`
  hold, the new cut with exactly `c′` on column `k` holds:
  `L + δσb ≤ Σ_{others} (c_j + δσa_j)·x_j + c′·x_k`;
* every other column with `|c_j − ĉ_j| ≤ E_j` has `|(c_j + δσa_j) − ĉ_j| ≤ E_j + Δ·|a_j|`;
* the constant with `|C − Ĉ| ≤ E_C` has `|(C + δσb) − Ĉ| ≤ E_C + Δ·|b|`. -/
theorem R10_free_column_paid_by_a_row (ck chat E c' σ ak b : Rat) (hak : ak ≠ 0)
    (hσ : σ = 1 ∨ σ = -1) (hE : qabs (ck - chat) ≤ E)
    (hpos : 0 < σ * ak → chat + E ≤ c') (hneg : σ * ak < 0 → c' ≤ chat - E) :
    ∃ δ : Rat, δ = (c' - ck) / (σ * ak) ∧
      0 ≤ δ ∧ δ ≤ (qabs (c' - chat) + E) / qabs ak ∧
      ck + δ * σ * ak = c' ∧
      (∀ (others : List Col) (xk L : Rat),
        L ≤ lsum others (fun j => j.c * j.x) + ck * xk →
        0 ≤ σ * (lsum others (fun j => j.a * j.x) + ak * xk - b) →
        L + δ * σ * b ≤ lsum others (fun j => (j.c + δ * σ * j.a) * j.x) + c' * xk) ∧
      (∀ cj chatj Ej aj : Rat, qabs (cj - chatj) ≤ Ej →
        qabs ((cj + δ * σ * aj) - chatj) ≤ Ej + (qabs (c' - chat) + E) / qabs ak * qabs aj) ∧
      (∀ C Chat EC : Rat, qabs (C - Chat) ≤ EC →
        qabs ((C + δ * σ * b) - Chat) ≤ EC + (qabs (c' - chat) + E) / qabs ak * qabs b) := by
  have h0 := R1_delta_nonneg ck chat E c' σ ak hak hσ hE hpos hneg
  have hΔ := R2_delta_bound ck chat E c' σ ak hak hσ hE
  have h3 := R3_exact_on_the_column ck c' σ ak hak hσ
  refine ⟨delta ck c' σ ak, rfl, h0, hΔ, h3, ?_, ?_, ?_⟩
  · intro others xk L hcut hrow
    have h := R5_cut_holds (lsum others (fun j => j.c * j.x)) (lsum others (fun j => j.a * j.x))
      L ck ak b σ (delta ck c' σ ak) xk hcut hrow h0
    have hs := R9_slack_list others σ b (delta ck c' σ ak) 0
    have e : lsum others (fun j => (j.c + delta ck c' σ ak * σ * j.a) * j.x) =
        lsum others (fun j => j.c * j.x) +
          delta ck c' σ ak * σ * lsum others (fun j => j.a * j.x) := by
      grind
    rw [e]
    rw [h3] at h
    exact h
  · intro cj chatj Ej aj hj
    exact R4_other_column cj chatj Ej aj σ _ _ hσ h0 hΔ hj
  · intro C Chat EC hC
    exact R4_constant C Chat EC b σ _ _ hσ h0 hΔ hC

/-! ## R11: one pay to zero when the sign is known -/

/-- `|0 − q| = |q|`. -/
theorem qabs_zero_sub (q : Rat) : qabs (0 - q) = qabs q := by
  rw [show (0 : Rat) - q = -q by grind, qabs_neg]

/-- **R11 (a known sign reaches zero).** R10 with the stored coefficient `c′ = 0`: when `0`
lies on the row's side of the whole interval `[ĉ − E, ĉ + E]` (`σ·a_k > 0 → ĉ + E ≤ 0`,
`σ·a_k < 0 → 0 ≤ ĉ − E`), there is `δ` with `0 ≤ δ ≤ Δ = (|ĉ| + E)/|a_k|` and
`c_k + δ·σ·a_k = 0`: the new cut has NO term on column `k`, and holds at every point (every
`x_k`) where the old cut and the row's side hold; every other column and the constant take the
errors `Δ·|a_j|`, `Δ·|b|`. -/
theorem R11_known_sign_reaches_zero (ck chat E σ ak b : Rat) (hak : ak ≠ 0)
    (hσ : σ = 1 ∨ σ = -1) (hE : qabs (ck - chat) ≤ E)
    (hpos : 0 < σ * ak → chat + E ≤ 0) (hneg : σ * ak < 0 → 0 ≤ chat - E) :
    ∃ δ : Rat, 0 ≤ δ ∧ δ ≤ (qabs chat + E) / qabs ak ∧
      ck + δ * σ * ak = 0 ∧
      (∀ (others : List Col) (xk L : Rat),
        L ≤ lsum others (fun j => j.c * j.x) + ck * xk →
        0 ≤ σ * (lsum others (fun j => j.a * j.x) + ak * xk - b) →
        L + δ * σ * b ≤ lsum others (fun j => (j.c + δ * σ * j.a) * j.x)) ∧
      (∀ cj chatj Ej aj : Rat, qabs (cj - chatj) ≤ Ej →
        qabs ((cj + δ * σ * aj) - chatj) ≤ Ej + (qabs chat + E) / qabs ak * qabs aj) ∧
      (∀ C Chat EC : Rat, qabs (C - Chat) ≤ EC →
        qabs ((C + δ * σ * b) - Chat) ≤ EC + (qabs chat + E) / qabs ak * qabs b) := by
  obtain ⟨δ, _, h0, hΔ, h3, hcut, hcol, hcon⟩ :=
    R10_free_column_paid_by_a_row ck chat E 0 σ ak b hak hσ hE hpos hneg
  rw [qabs_zero_sub] at hΔ hcol hcon
  refine ⟨δ, h0, hΔ, h3, ?_, hcol, hcon⟩
  intro others xk L hc hr
  have h := hcut others xk L hc hr
  grind

/-! ## R12: two pays when the sign is not known -/

/-- A column at a point, for a cut paid by two rows: exact cut coefficient `c`, coefficients
`a1`, `a2` in rows 1 and 2, value `x`. -/
structure Col2 where
  c : Rat
  a1 : Rat
  a2 : Rat
  x : Rat

/-- The left side of the cut after both pays, as the old left side plus the two rows'
activities: `Σ (c + δ₁σ₁a₁ + δ₂σ₂a₂)·x = Σ c·x + δ₁σ₁·Σ a₁·x + δ₂σ₂·Σ a₂·x`. -/
theorem two_rows_lsum (others : List Col2) (σ1 σ2 δ1 δ2 : Rat) :
    lsum others (fun j => (j.c + δ1 * σ1 * j.a1 + δ2 * σ2 * j.a2) * j.x) =
      lsum others (fun j => j.c * j.x) + δ1 * σ1 * lsum others (fun j => j.a1 * j.x) +
        δ2 * σ2 * lsum others (fun j => j.a2 * j.x) := by
  have e : (fun j : Col2 => (j.c + δ1 * σ1 * j.a1 + δ2 * σ2 * j.a2) * j.x) =
      (fun j : Col2 => (j.c * j.x + (δ1 * σ1) * (j.a1 * j.x)) + (δ2 * σ2) * (j.a2 * j.x)) := by
    funext j; grind
  rw [e, lsum_add (fun j : Col2 => j.c * j.x + (δ1 * σ1) * (j.a1 * j.x))
      (fun j : Col2 => (δ2 * σ2) * (j.a2 * j.x)),
    lsum_add (fun j : Col2 => j.c * j.x) (fun j : Col2 => (δ1 * σ1) * (j.a1 * j.x)),
    lsum_mul_left (δ1 * σ1) (fun j : Col2 => j.a1 * j.x),
    lsum_mul_left (δ2 * σ2) (fun j : Col2 => j.a2 * j.x)]

/-- Two rows added with `δ₁, δ₂ ≥ 0` that cancel column `k`
(`c_k + δ₁σ₁a₁ₖ + δ₂σ₂a₂ₖ = 0`): the new cut, with no term on column `k`, holds wherever the
old cut and both rows' sides hold. -/
theorem two_rows_cut (others : List Col2) (xk L ck a1k a2k σ1 σ2 b1 b2 δ1 δ2 : Rat)
    (h0 : ck + δ1 * σ1 * a1k + δ2 * σ2 * a2k = 0) (hd1 : 0 ≤ δ1) (hd2 : 0 ≤ δ2)
    (hcut : L ≤ lsum others (fun j => j.c * j.x) + ck * xk)
    (hrow1 : 0 ≤ σ1 * (lsum others (fun j => j.a1 * j.x) + a1k * xk - b1))
    (hrow2 : 0 ≤ σ2 * (lsum others (fun j => j.a2 * j.x) + a2k * xk - b2)) :
    L + δ1 * σ1 * b1 + δ2 * σ2 * b2 ≤
      lsum others (fun j => (j.c + δ1 * σ1 * j.a1 + δ2 * σ2 * j.a2) * j.x) := by
  rw [two_rows_lsum]
  have hk : (ck + δ1 * σ1 * a1k + δ2 * σ2 * a2k) * xk = 0 := by rw [h0]; grind
  have p1 := Rat.mul_nonneg hd1 hrow1
  have p2 := Rat.mul_nonneg hd2 hrow2
  grind

/-- The error of another column after two pays: R4 twice. -/
theorem two_rows_error (cj chatj Ej a1j a2j σ1 σ2 δ1 δ2 Δ1 Δ2 : Rat)
    (hσ1 : σ1 = 1 ∨ σ1 = -1) (hσ2 : σ2 = 1 ∨ σ2 = -1)
    (hd1 : 0 ≤ δ1) (hΔ1 : δ1 ≤ Δ1) (hd2 : 0 ≤ δ2) (hΔ2 : δ2 ≤ Δ2)
    (hE : qabs (cj - chatj) ≤ Ej) :
    qabs ((cj + δ1 * σ1 * a1j + δ2 * σ2 * a2j) - chatj) ≤
      Ej + Δ1 * qabs a1j + Δ2 * qabs a2j := by
  have h1 := R4_other_column cj chatj Ej a1j σ1 δ1 Δ1 hσ1 hd1 hΔ1 hE
  exact R4_other_column (cj + δ1 * σ1 * a1j) chatj (Ej + Δ1 * qabs a1j) a2j σ2 δ2 Δ2 hσ2
    hd2 hΔ2 h1

/-- The second pay, from a stored coefficient `H` made exact (error `0`) to `0`: a row with
`σ·a > 0` when `H ≤ 0`, or with `σ·a < 0` when `0 ≤ H`.  `δ ≥ 0`, `δ ≤ |H|/|a|`,
`H + δ·σ·a = 0`. -/
theorem pay_exact_to_zero (H σ a : Rat) (ha : a ≠ 0) (hσ : σ = 1 ∨ σ = -1)
    (hpos : 0 < σ * a → H ≤ 0) (hneg : σ * a < 0 → 0 ≤ H) :
    0 ≤ delta H 0 σ a ∧ delta H 0 σ a ≤ qabs H / qabs a ∧ H + delta H 0 σ a * σ * a = 0 := by
  have hE : qabs (H - H) ≤ 0 := by
    rw [show H - H = 0 by grind, qabs_of_nonneg (Rat.le_refl)]; exact Rat.le_refl
  have h0 := R1_delta_nonneg H H 0 0 σ a ha hσ hE (fun h => by have := hpos h; grind)
    (fun h => by have := hneg h; grind)
  have h2 := R2_delta_bound H H 0 0 σ a ha hσ hE
  unfold Delta at h2
  rw [qabs_zero_sub, show qabs H + 0 = qabs H by grind] at h2
  exact ⟨h0, h2, R3_exact_on_the_column H 0 σ a ha hσ⟩

/-- **R12 (two pays reach zero, the sign not known).** `0` may lie inside `[ĉ − E, ĉ + E]`.
Row 1 holds the column with `σ₁·a₁ₖ > 0` (it can only move the coefficient up), row 2 with
`σ₂·a₂ₖ < 0` (only down).  First pay with row 1 to a stored `H` with `ĉ + E ≤ H` and `0 ≤ H`
(R10; the coefficient is then exactly `H`), then with row 2 from `H`, now exact, to `0`.  There
are `0 ≤ δ₁ ≤ Δ₁ = (|H − ĉ| + E)/|a₁ₖ|` and `0 ≤ δ₂ ≤ Δ₂ = |H|/|a₂ₖ|` with
`c_k + δ₁σ₁a₁ₖ = H` and `c_k + δ₁σ₁a₁ₖ + δ₂σ₂a₂ₖ = 0`; at every point (every `x_k`) where
the old cut and both rows' sides hold, `L + δ₁σ₁b₁ + δ₂σ₂b₂ ≤ Σ (c_j + δ₁σ₁a₁ⱼ + δ₂σ₂a₂ⱼ)·x_j`
(no term on column `k`); another column's error grows by `Δ₁·|a₁ⱼ| + Δ₂·|a₂ⱼ|`, the
constant's by `Δ₁·|b₁| + Δ₂·|b₂|`.  (`a₁ₖ ≠ 0`, `a₂ₖ ≠ 0` follow from the signs.) -/
theorem R12_two_pays_reach_zero (ck chat E H σ1 σ2 a1k a2k b1 b2 : Rat)
    (hσ1 : σ1 = 1 ∨ σ1 = -1) (hσ2 : σ2 = 1 ∨ σ2 = -1) (hE : qabs (ck - chat) ≤ E)
    (h1 : 0 < σ1 * a1k) (h2 : σ2 * a2k < 0) (hH : chat + E ≤ H) (hH0 : 0 ≤ H) :
    ∃ δ1 δ2 : Rat, 0 ≤ δ1 ∧ δ1 ≤ (qabs (H - chat) + E) / qabs a1k ∧
      0 ≤ δ2 ∧ δ2 ≤ qabs H / qabs a2k ∧
      ck + δ1 * σ1 * a1k = H ∧ ck + δ1 * σ1 * a1k + δ2 * σ2 * a2k = 0 ∧
      (∀ (others : List Col2) (xk L : Rat),
        L ≤ lsum others (fun j => j.c * j.x) + ck * xk →
        0 ≤ σ1 * (lsum others (fun j => j.a1 * j.x) + a1k * xk - b1) →
        0 ≤ σ2 * (lsum others (fun j => j.a2 * j.x) + a2k * xk - b2) →
        L + δ1 * σ1 * b1 + δ2 * σ2 * b2 ≤
          lsum others (fun j => (j.c + δ1 * σ1 * j.a1 + δ2 * σ2 * j.a2) * j.x)) ∧
      (∀ cj chatj Ej a1j a2j : Rat, qabs (cj - chatj) ≤ Ej →
        qabs ((cj + δ1 * σ1 * a1j + δ2 * σ2 * a2j) - chatj) ≤
          Ej + (qabs (H - chat) + E) / qabs a1k * qabs a1j + qabs H / qabs a2k * qabs a2j) ∧
      (∀ C Chat EC : Rat, qabs (C - Chat) ≤ EC →
        qabs ((C + δ1 * σ1 * b1 + δ2 * σ2 * b2) - Chat) ≤
          EC + (qabs (H - chat) + E) / qabs a1k * qabs b1 + qabs H / qabs a2k * qabs b2) := by
  have ha1 : a1k ≠ 0 := fun h => by subst h; grind
  have ha2 : a2k ≠ 0 := fun h => by subst h; grind
  have d10 := R1_delta_nonneg ck chat E H σ1 a1k ha1 hσ1 hE (fun _ => hH)
    (fun h => by grind)
  have d1Δ := R2_delta_bound ck chat E H σ1 a1k ha1 hσ1 hE
  have d1e := R3_exact_on_the_column ck H σ1 a1k ha1 hσ1
  obtain ⟨d20, d2Δ, d2e⟩ := pay_exact_to_zero H σ2 a2k ha2 hσ2 (fun h => by grind)
    (fun _ => hH0)
  have hsum : ck + delta ck H σ1 a1k * σ1 * a1k + delta H 0 σ2 a2k * σ2 * a2k = 0 := by
    rw [d1e]; exact d2e
  refine ⟨delta ck H σ1 a1k, delta H 0 σ2 a2k, d10, d1Δ, d20, d2Δ, d1e, hsum, ?_, ?_, ?_⟩
  · intro others xk L hc hr1 hr2
    exact two_rows_cut others xk L ck a1k a2k σ1 σ2 b1 b2 _ _ hsum d10 d20 hc hr1 hr2
  · intro cj chatj Ej a1j a2j hj
    exact two_rows_error cj chatj Ej a1j a2j σ1 σ2 _ _ _ _ hσ1 hσ2 d10 d1Δ d20 d2Δ hj
  · intro C Chat EC hC
    exact two_rows_error C Chat EC b1 b2 σ1 σ2 _ _ _ _ hσ1 hσ2 d10 d1Δ d20 d2Δ hC

/-- **R12 (mirror: first down, then up).** The same rows, the other order: first pay with
row 2 (`σ₂·a₂ₖ < 0`) down to a stored `H` with `H ≤ ĉ − E` and `H ≤ 0`, then with row 1
(`σ₁·a₁ₖ > 0`) from `H`, now exact, up to `0`.  There are `0 ≤ δ₂ ≤ (|H − ĉ| + E)/|a₂ₖ|` and
`0 ≤ δ₁ ≤ |H|/|a₁ₖ|` with `c_k + δ₂σ₂a₂ₖ = H` and `c_k + δ₁σ₁a₁ₖ + δ₂σ₂a₂ₖ = 0`, the cut with
no term on column `k` at every point, and the error bounds with the two `Δ`s exchanged. -/
theorem R12_two_pays_reach_zero_mirror (ck chat E H σ1 σ2 a1k a2k b1 b2 : Rat)
    (hσ1 : σ1 = 1 ∨ σ1 = -1) (hσ2 : σ2 = 1 ∨ σ2 = -1) (hE : qabs (ck - chat) ≤ E)
    (h1 : 0 < σ1 * a1k) (h2 : σ2 * a2k < 0) (hH : H ≤ chat - E) (hH0 : H ≤ 0) :
    ∃ δ1 δ2 : Rat, 0 ≤ δ2 ∧ δ2 ≤ (qabs (H - chat) + E) / qabs a2k ∧
      0 ≤ δ1 ∧ δ1 ≤ qabs H / qabs a1k ∧
      ck + δ2 * σ2 * a2k = H ∧ ck + δ1 * σ1 * a1k + δ2 * σ2 * a2k = 0 ∧
      (∀ (others : List Col2) (xk L : Rat),
        L ≤ lsum others (fun j => j.c * j.x) + ck * xk →
        0 ≤ σ1 * (lsum others (fun j => j.a1 * j.x) + a1k * xk - b1) →
        0 ≤ σ2 * (lsum others (fun j => j.a2 * j.x) + a2k * xk - b2) →
        L + δ1 * σ1 * b1 + δ2 * σ2 * b2 ≤
          lsum others (fun j => (j.c + δ1 * σ1 * j.a1 + δ2 * σ2 * j.a2) * j.x)) ∧
      (∀ cj chatj Ej a1j a2j : Rat, qabs (cj - chatj) ≤ Ej →
        qabs ((cj + δ1 * σ1 * a1j + δ2 * σ2 * a2j) - chatj) ≤
          Ej + qabs H / qabs a1k * qabs a1j + (qabs (H - chat) + E) / qabs a2k * qabs a2j) ∧
      (∀ C Chat EC : Rat, qabs (C - Chat) ≤ EC →
        qabs ((C + δ1 * σ1 * b1 + δ2 * σ2 * b2) - Chat) ≤
          EC + qabs H / qabs a1k * qabs b1 + (qabs (H - chat) + E) / qabs a2k * qabs b2) := by
  have ha1 : a1k ≠ 0 := fun h => by subst h; grind
  have ha2 : a2k ≠ 0 := fun h => by subst h; grind
  have d20 := R1_delta_nonneg ck chat E H σ2 a2k ha2 hσ2 hE (fun h => by grind)
    (fun _ => hH)
  have d2Δ := R2_delta_bound ck chat E H σ2 a2k ha2 hσ2 hE
  have d2e := R3_exact_on_the_column ck H σ2 a2k ha2 hσ2
  obtain ⟨d10, d1Δ, d1e⟩ := pay_exact_to_zero H σ1 a1k ha1 hσ1 (fun _ => hH0)
    (fun h => by grind)
  have hsum : ck + delta H 0 σ1 a1k * σ1 * a1k + delta ck H σ2 a2k * σ2 * a2k = 0 := by
    grind
  refine ⟨delta H 0 σ1 a1k, delta ck H σ2 a2k, d20, d2Δ, d10, d1Δ, d2e, hsum, ?_, ?_, ?_⟩
  · intro others xk L hc hr1 hr2
    exact two_rows_cut others xk L ck a1k a2k σ1 σ2 b1 b2 _ _ hsum d10 d20 hc hr1 hr2
  · intro cj chatj Ej a1j a2j hj
    exact two_rows_error cj chatj Ej a1j a2j σ1 σ2 _ _ _ _ hσ1 hσ2 d10 d1Δ d20 d2Δ hj
  · intro C Chat EC hC
    exact two_rows_error C Chat EC b1 b2 σ1 σ2 _ _ _ _ hσ1 hσ2 d10 d1Δ d20 d2Δ hC

/-! ## R13: a column held twice by one row -/

/-- **R13 (repeated entries).** A row that holds the same column in two entries `a′`, `a″`
adds `δ·σ·(a′ + a″)` to it; charging `Δ·|a′|` and then `Δ·|a″|` is enough: from `0 ≤ δ ≤ Δ`,
`σ = ±1` and `|c_j − ĉ_j| ≤ E_j`, `|(c_j + δσ(a′ + a″)) − ĉ_j| ≤ E_j + Δ·|a′| + Δ·|a″|`. -/
theorem R13_repeated_entries (cj chatj Ej a1 a2 σ δ Δ : Rat) (hσ : σ = 1 ∨ σ = -1)
    (hd0 : 0 ≤ δ) (hdΔ : δ ≤ Δ) (hE : qabs (cj - chatj) ≤ Ej) :
    qabs ((cj + δ * σ * (a1 + a2)) - chatj) ≤ Ej + Δ * qabs a1 + Δ * qabs a2 := by
  have h := two_rows_error cj chatj Ej a1 a2 σ σ δ δ Δ Δ hσ hσ hd0 hdΔ hd0 hdΔ hE
  rw [show cj + δ * σ * (a1 + a2) = cj + δ * σ * a1 + δ * σ * a2 by grind]
  exact h

/-- **R13 (list form).** A row holding the column in any number of entries `es`: the column
gets `δ·σ·Σ es`, and charging `Δ·|e|` per entry is enough:
`|(c_j + δσ·Σ_{e ∈ es} e) − ĉ_j| ≤ E_j + Δ·Σ_{e ∈ es} |e|`. -/
theorem R13_repeated_entries_list (chatj σ δ Δ : Rat) (hσ : σ = 1 ∨ σ = -1)
    (hd0 : 0 ≤ δ) (hdΔ : δ ≤ Δ) :
    ∀ (es : List Rat) (cj Ej : Rat), qabs (cj - chatj) ≤ Ej →
      qabs ((cj + δ * σ * lsum es (fun e => e)) - chatj) ≤ Ej + Δ * lsum es qabs
  | [], cj, Ej, hE => by
    simp only [lsum]
    rw [show cj + δ * σ * 0 = cj by grind, show Ej + Δ * 0 = Ej by grind]
    exact hE
  | e :: es, cj, Ej, hE => by
    simp only [lsum]
    have h1 := R4_other_column cj chatj Ej e σ δ Δ hσ hd0 hdΔ hE
    have h2 := R13_repeated_entries_list chatj σ δ Δ hσ hd0 hdΔ es (cj + δ * σ * e)
      (Ej + Δ * qabs e) h1
    rw [show cj + δ * σ * (e + lsum es (fun e => e)) =
        cj + δ * σ * e + δ * σ * lsum es (fun e => e) by grind,
      show Ej + Δ * (qabs e + lsum es qabs) = Ej + Δ * qabs e + Δ * lsum es qabs by grind]
    exact h2

/-- Closing review of CUT-06 (finding 1): a coefficient that is EXACT (E = 0) on a free column
reaches 0 by one side of the direction toward 0, with the multiplier `|c_k| / |a_k|` known:
`R11_known_sign_reaches_zero` at `ĉ = c_k`, `E = 0`. This is the case `payFreeColumns` does
not take (it looks only at columns whose error is not 0). -/
theorem C1_exact_coefficient_reaches_zero (ck σ ak b : Rat) (hak : ak ≠ 0)
    (hσ : σ = 1 ∨ σ = -1) (hpos : 0 < σ * ak → ck ≤ 0) (hneg : σ * ak < 0 → 0 ≤ ck) :
    ∃ δ : Rat, 0 ≤ δ ∧ δ ≤ qabs ck / qabs ak ∧ ck + δ * σ * ak = 0 ∧
      (∀ (others : List Col) (xk L : Rat),
        L ≤ lsum others (fun j => j.c * j.x) + ck * xk →
        0 ≤ σ * (lsum others (fun j => j.a * j.x) + ak * xk - b) →
        L + δ * σ * b ≤ lsum others (fun j => (j.c + δ * σ * j.a) * j.x)) := by
  have hE : qabs (ck - ck) ≤ 0 := by
    have h0 : ck - ck = 0 := by grind
    rw [h0, qabs_of_nonneg (by grind : (0 : Rat) ≤ 0)]; grind
  obtain ⟨δ, h0, hΔ, h3, hcut, _, _⟩ :=
    R11_known_sign_reaches_zero ck ck 0 σ ak b hak hσ hE
      (fun h => by have := hpos h; grind) (fun h => by have := hneg h; grind)
  refine ⟨δ, h0, ?_, h3, hcut⟩
  have h1 : qabs ck + 0 = qabs ck := by grind
  rw [h1] at hΔ
  exact hΔ

end GomoryFreeColumn
#print axioms GomoryFreeColumn.C1_exact_coefficient_reaches_zero

#print axioms GomoryFreeColumn.R1_delta_nonneg
#print axioms GomoryFreeColumn.R2_delta_bound
#print axioms GomoryFreeColumn.R3_exact_on_the_column
#print axioms GomoryFreeColumn.R4_other_column
#print axioms GomoryFreeColumn.R4_constant
#print axioms GomoryFreeColumn.R5_cut_holds
#print axioms GomoryFreeColumn.R5_slack
#print axioms GomoryFreeColumn.R6_no_cost_at_the_side
#print axioms GomoryFreeColumn.R7_zero_entry_keeps_a_column
#print axioms GomoryFreeColumn.R8_right_side_example
#print axioms GomoryFreeColumn.R8_wrong_side_fails
#print axioms GomoryFreeColumn.R9_slack_list
#print axioms GomoryFreeColumn.R9_cut_holds_list
#print axioms GomoryFreeColumn.R10_free_column_paid_by_a_row
#print axioms GomoryFreeColumn.R11_known_sign_reaches_zero
#print axioms GomoryFreeColumn.R12_two_pays_reach_zero
#print axioms GomoryFreeColumn.R12_two_pays_reach_zero_mirror
#print axioms GomoryFreeColumn.R13_repeated_entries
#print axioms GomoryFreeColumn.R13_repeated_entries_list
