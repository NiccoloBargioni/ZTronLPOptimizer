/-
  PenaltyCrash.lean — exact-arithmetic mathematics behind the penalty crash of group CRA-01
  (SPECIFICATION-v0.2.md §5.15): coordinate sweeps on an augmented Lagrangian.

  Core Lean only (no Mathlib, no import).  Everything is over `Rat`.

  Encoding.
  * A row end is `Option Rat`; `none` is an infinite end.
  * `resid rl ru act` is the row residual r(act): act − ru above ru, act − rl below rl, else 0.
  * One row's term is `phi λ μ rl ru act = λ·r + r·r/(2μ)`.
  * A sweep moves ONE column j by t.  A row is a `Row` record: the column's coefficient
    `a = a_ij`, the row activity `act = a_iᵀx` at the start, the ends, the multiplier.  Along
    the move its activity is `act + a·t`.  The change of h is
    `c_j·t + hRows μ ws t − hRows μ ws 0`, where `hRows` sums the row terms; rows without
    column j are `Row`s with `a = 0` (or are left out: they do not change).
  * `gOf c μ ws = c + Σ_{r≠0} a·(λ + r/μ)`, `HOf μ ws = (1/μ)·Σ_{r≠0} a²` (the sweep's g, H).

  Map "statement → theorem".
  * P1  `resid_zero_iff`, `resid_pos_iff`, `resid_above`, `resid_neg_iff`, `resid_below`,
        `resid_example`
  * P2  `phi_above`, `phi_below`, `phi_inside`, `model_exact`
  * P3  `newton_value`, `newton_value_nonpos`, `newton_is_min`, `between_nonpos`,
        `half_step_nonpos`, `g_without_violated_rows`, `zero_H_against_cost`
  * P4  `clip_in_box`, `clip_sign_up`, `clip_sign_down`, `clip_between`, `clip_abs_le`,
        `clipped_newton_nonpos`, `clipped_half_newton_nonpos`
  * P5  `phi_not_convex`, `example_a_raises`, `example_b_half_raises`, `example_b_rule_stays`,
        `example_c_crossing_raises`, `example_c_leaving_raises`, `run_le_start`,
        `run_prefix_noninc`, `runTol_bound`
  * P6  `g_is_lagrangian_reduced_cost`, `inside_keeps_multiplier`, `g_not_full_reduced_cost`,
        `shrink_six`, `shrink_pow`
  * P7  `start_in_box`, `start_interior_is_a_bound`, `start_examples`
  * P8  `passes_bounds`, `passes_all_kept`, `passes_thirty`, `passes_with_reads`
-/

namespace PenaltyCrash

/-! ## Basics -/

/-- `qabs q` is `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem sq_nonneg (a : Rat) : 0 ≤ a * a := by
  by_cases h : 0 ≤ a
  · exact Rat.mul_nonneg h h
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -a by grind); grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

/-! ## P1. The residual -/

/-- The part below the lower end. -/
def lowR (rl : Option Rat) (act : Rat) : Rat :=
  match rl with
  | some l => if act < l then act - l else 0
  | none => 0

/-- `r(act)`: `act − ru` if `act > ru`; `act − rl` if `act < rl`; `0` otherwise. -/
def resid (rl ru : Option Rat) (act : Rat) : Rat :=
  match ru with
  | some u => if u < act then act - u else lowR rl act
  | none => lowR rl act

/-- `rl ≤ act ≤ ru` (an infinite end imposes nothing). -/
def InRange (rl ru : Option Rat) (act : Rat) : Prop :=
  (∀ l, rl = some l → l ≤ act) ∧ (∀ u, ru = some u → act ≤ u)

/-- `rl ≤ ru` where both are finite. -/
def Ordered (rl ru : Option Rat) : Prop := ∀ l u, rl = some l → ru = some u → l ≤ u

/-- P1: r = 0 exactly inside the range (true even without `rl ≤ ru`). -/
theorem resid_zero_iff (rl ru : Option Rat) (act : Rat) :
    resid rl ru act = 0 ↔ InRange rl ru act := by
  unfold resid lowR InRange
  cases rl <;> cases ru <;> simp <;> (try split) <;> (try split) <;> grind

/-- P1: r > 0 exactly above a finite upper end. -/
theorem resid_pos_iff (rl ru : Option Rat) (act : Rat) :
    0 < resid rl ru act ↔ ∃ u, ru = some u ∧ u < act := by
  unfold resid lowR
  cases rl <;> cases ru <;> simp <;> (try split) <;> (try split) <;> grind

/-- P1: above `ru` the residual is `act − ru`. -/
theorem resid_above (rl : Option Rat) (u act : Rat) (h : u < act) :
    resid rl (some u) act = act - u := by
  simp [resid, h]

/-- P1: r < 0 exactly below a finite lower end (here `rl ≤ ru` is needed). -/
theorem resid_neg_iff (rl ru : Option Rat) (act : Rat) (ho : Ordered rl ru) :
    resid rl ru act < 0 ↔ ∃ l, rl = some l ∧ act < l := by
  unfold resid lowR
  unfold Ordered at ho
  cases rl <;> cases ru <;> simp at * <;> (try split) <;> (try split) <;> grind

/-- P1: below `rl` the residual is `act − rl` (for `rl ≤ ru`). -/
theorem resid_below (ru : Option Rat) (l act : Rat) (ho : Ordered (some l) ru)
    (h : act < l) : resid (some l) ru act = act - l := by
  unfold resid lowR
  unfold Ordered at ho
  cases ru <;> simp at * <;> (try split) <;> (try split) <;> grind

/-- P1: the row's example, range [1, 3], activities 0, 1, 3, 5 give −1, 0, 0, 2. -/
theorem resid_example :
    resid (some 1) (some 3) 0 = -1 ∧ resid (some 1) (some 3) 1 = 0 ∧
    resid (some 1) (some 3) 3 = 0 ∧ resid (some 1) (some 3) 5 = 2 := by
  simp [resid, lowR]; grind

/-! ## P2. The model is exact while no row changes side -/

/-- One row's term `λ·r + r²/(2μ)`. -/
def phi (lam mu : Rat) (rl ru : Option Rat) (act : Rat) : Rat :=
  lam * resid rl ru act + resid rl ru act * resid rl ru act / (2 * mu)

/-- P2: both points above `ru`. -/
theorem phi_above (lam mu a t u act : Rat) (rl : Option Rat) (hmu : 0 < mu)
    (h1 : u < act) (h2 : u < act + a * t) :
    phi lam mu rl (some u) (act + a * t) - phi lam mu rl (some u) act =
      (lam + resid rl (some u) act / mu) * a * t + a * a * t * t / (2 * mu) := by
  unfold phi
  rw [resid_above rl u act h1, resid_above rl u _ h2]
  grind

/-- P2: both points below `rl` (with `rl ≤ ru`). -/
theorem phi_below (lam mu a t l act : Rat) (ru : Option Rat) (hmu : 0 < mu)
    (ho : Ordered (some l) ru) (h1 : act < l) (h2 : act + a * t < l) :
    phi lam mu (some l) ru (act + a * t) - phi lam mu (some l) ru act =
      (lam + resid (some l) ru act / mu) * a * t + a * a * t * t / (2 * mu) := by
  unfold phi
  rw [resid_below ru l act ho h1, resid_below ru l _ ho h2]
  grind

/-- P2: both points inside: the term does not change. -/
theorem phi_inside (lam mu a t act : Rat) (rl ru : Option Rat)
    (h1 : InRange rl ru act) (h2 : InRange rl ru (act + a * t)) :
    phi lam mu rl ru (act + a * t) - phi lam mu rl ru act = 0 := by
  unfold phi
  rw [(resid_zero_iff rl ru act).2 h1, (resid_zero_iff rl ru _).2 h2]
  grind

/-- A row as seen from the moving column. -/
structure Row where
  a : Rat
  act : Rat
  rl : Option Rat
  ru : Option Rat
  lam : Rat

def Row.r (w : Row) : Rat := resid w.rl w.ru w.act

/-- The row's term after the column moved by `t`. -/
def Row.phiAt (mu : Rat) (w : Row) (t : Rat) : Rat := phi w.lam mu w.rl w.ru (w.act + w.a * t)

/-- The row stays on its side: above `ru` at both points, below `rl` at both, or inside at both. -/
def StaysOnSide (w : Row) (t : Rat) : Prop :=
  (∃ u, w.ru = some u ∧ u < w.act ∧ u < w.act + w.a * t) ∨
  (∃ l, w.rl = some l ∧ w.act < l ∧ w.act + w.a * t < l) ∨
  (InRange w.rl w.ru w.act ∧ InRange w.rl w.ru (w.act + w.a * t))

/-- Sum of the row terms after a move by `t`. -/
def hRows (mu : Rat) : List Row → Rat → Rat
  | [], _ => 0
  | w :: ws, t => w.phiAt mu t + hRows mu ws t

/-- The sweep's `g = c_j + Σ_{r_i ≠ 0} a_ij·(λ_i + r_i/μ)`. -/
def gOf (c mu : Rat) : List Row → Rat
  | [] => c
  | w :: ws => (if w.r ≠ 0 then w.a * (w.lam + w.r / mu) else 0) + gOf c mu ws

/-- `Σ_{r_i ≠ 0} a_ij²`. -/
def sqSum : List Row → Rat
  | [] => 0
  | w :: ws => (if w.r ≠ 0 then w.a * w.a else 0) + sqSum ws

/-- The sweep's `H = (1/μ)·Σ_{r_i ≠ 0} a_ij²`. -/
def HOf (mu : Rat) (ws : List Row) : Rat := (1 / mu) * sqSum ws

/-- One row's exact change. -/
theorem row_exact (mu t : Rat) (w : Row) (hmu : 0 < mu) (ho : Ordered w.rl w.ru)
    (hs : StaysOnSide w t) :
    w.phiAt mu t - w.phiAt mu 0 =
      (if w.r ≠ 0 then w.a * (w.lam + w.r / mu) else 0) * t +
      (if w.r ≠ 0 then w.a * w.a else 0) / mu * t * t / 2 := by
  have h0 : w.phiAt mu 0 = phi w.lam mu w.rl w.ru w.act := by
    unfold Row.phiAt; congr 1; grind
  rw [h0]
  unfold Row.phiAt
  rcases hs with ⟨u, hu, h1, h2⟩ | ⟨l, hl, h1, h2⟩ | ⟨h1, h2⟩
  · have hr : w.r = w.act - u := by unfold Row.r; rw [hu]; exact resid_above _ u _ h1
    have hne : w.r ≠ 0 := by grind
    simp only [hne, ne_eq, not_false_eq_true, ite_true]
    have := phi_above w.lam mu w.a t u w.act w.rl hmu h1 h2
    rw [← hu] at this
    rw [this]; unfold Row.r; grind
  · have ho' : Ordered (some l) w.ru := by rw [← hl]; exact ho
    have hr : w.r = w.act - l := by unfold Row.r; rw [hl]; exact resid_below _ l _ ho' h1
    have hne : w.r ≠ 0 := by grind
    simp only [hne, ne_eq, not_false_eq_true, ite_true]
    have := phi_below w.lam mu w.a t l w.act w.ru hmu ho' h1 h2
    rw [← hl] at this
    rw [this]; unfold Row.r; grind
  · have hr : w.r = 0 := (resid_zero_iff _ _ _).2 h1
    have hne : ¬ (w.r ≠ 0) := by grind
    simp only [hne, ite_false]
    rw [phi_inside w.lam mu w.a t w.act w.rl w.ru h1 h2]
    grind

/-- P2 (headline): when every row of the list stays on its side, the change of h along the
move of column j by t is exactly `g·t + H·t²/2`. -/
theorem model_exact (c mu t : Rat) (ws : List Row) (hmu : 0 < mu)
    (ho : ∀ w ∈ ws, Ordered w.rl w.ru) (hs : ∀ w ∈ ws, StaysOnSide w t) :
    c * t + hRows mu ws t - hRows mu ws 0 = gOf c mu ws * t + HOf mu ws * t * t / 2 := by
  induction ws with
  | nil => simp only [hRows, gOf, HOf, sqSum]; grind
  | cons w ws ih =>
    have hw := row_exact mu t w hmu (ho w (by simp)) (hs w (by simp))
    have ih' := ih (fun v hv => ho v (by simp [hv])) (fun v hv => hs v (by simp [hv]))
    simp only [hRows, gOf, HOf, sqSum] at *
    generalize (if w.r ≠ 0 then w.a * (w.lam + w.r / mu) else 0) = G at *
    generalize (if w.r ≠ 0 then w.a * w.a else 0) = S at *
    grind

/-! ## P3. The Newton step lowers the model -/

/-- The model `g·t + H·t²/2`. -/
def model (g H t : Rat) : Rat := g * t + H * t * t / 2

/-- `t` lies between `a` and `b` (either order). -/
def Between (a b t : Rat) : Prop := (a ≤ t ∧ t ≤ b) ∨ (b ≤ t ∧ t ≤ a)

/-- P3: the model at `t* = −g/H` is `−g²/(2H)`. -/
theorem newton_value (g H : Rat) (hH : 0 < H) : model g H (-g / H) = -(g * g) / (2 * H) := by
  unfold model; grind

theorem newton_value_nonpos (g H : Rat) (hH : 0 < H) : -(g * g) / (2 * H) ≤ 0 := by
  have h1 := sq_nonneg g
  have hk : 0 ≤ H⁻¹ := Rat.le_of_lt (Rat.inv_pos.mpr hH)
  have := Rat.mul_nonneg hk h1
  have e : -(g * g) / (2 * H) = -(H⁻¹ * (g * g)) / 2 := by grind
  rw [e]; generalize H⁻¹ * (g * g) = q at *; grind

/-- P3: no `t` gives less than `t*`. -/
theorem newton_is_min (g H t : Rat) (hH : 0 < H) : model g H (-g / H) ≤ model g H t := by
  rw [newton_value g H hH]
  unfold model
  have h1 := sq_nonneg (H * t + g)
  have hk : 0 ≤ H⁻¹ := Rat.le_of_lt (Rat.inv_pos.mpr hH)
  have := Rat.mul_nonneg hk h1
  have e : g*t + H*t*t/2 - (-(g*g)/(2*H)) = H⁻¹ * ((H*t+g)*(H*t+g)) / 2 := by grind
  generalize H⁻¹ * ((H*t+g)*(H*t+g)) = q at *
  grind

/-- P3: every `t` between `0` and `t*` gives a model value `≤ 0`. -/
theorem between_nonpos (g H t : Rat) (hH : 0 < H) (ht : Between 0 (-g / H) t) :
    model g H t ≤ 0 := by
  unfold model
  have hq : H * (-g / H) = -g := by grind
  rcases ht with ⟨h0, h1⟩ | ⟨h1, h0⟩
  · -- 0 ≤ t ≤ −g/H: H·t ≤ −g and g ≤ 0
    have hHt := mul_le_mul_of_nonneg (Rat.le_of_lt hH) h1
    have hg := Rat.mul_nonneg (Rat.le_of_lt hH) (show 0 ≤ -g / H by grind)
    rw [hq] at hHt hg
    have := Rat.mul_nonneg h0 (show 0 ≤ -(g + H * t / 2) by grind)
    have e : g * t + H * t * t / 2 = -(t * -(g + H * t / 2)) := by grind
    rw [e]; generalize t * -(g + H * t / 2) = q at *; grind
  · -- −g/H ≤ t ≤ 0: −g ≤ H·t and 0 ≤ g
    have hHt := mul_le_mul_of_nonneg (Rat.le_of_lt hH) h1
    have hg := mul_le_mul_of_nonneg (Rat.le_of_lt hH) h0
    rw [hq] at hHt
    have := Rat.mul_nonneg (show 0 ≤ -t by grind) (show 0 ≤ g + H * t / 2 by grind)
    have e : g * t + H * t * t / 2 = -(-t * (g + H * t / 2)) := by grind
    rw [e]; generalize -t * (g + H * t / 2) = q at *; grind

/-- P3: the half step does not raise the model. -/
theorem half_step_nonpos (g H : Rat) (hH : 0 < H) : model g H ((-g / H) / 2) ≤ 0 := by
  apply between_nonpos g H _ hH
  unfold Between
  by_cases h : 0 ≤ -g / H
  · left; constructor <;> grind
  · right; constructor <;> grind

/-- P3: with no violated row, `g = c_j`, and `H = 0`. -/
theorem g_without_violated_rows (c mu : Rat) (ws : List Row) (h : ∀ w ∈ ws, w.r = 0) :
    gOf c mu ws = c ∧ HOf mu ws = 0 := by
  induction ws with
  | nil => simp [gOf, HOf, sqSum]
  | cons w ws ih =>
    have hw : w.r = 0 := h w (by simp)
    have ih' := ih (fun v hv => h v (by simp [hv]))
    simp only [gOf, HOf, sqSum, hw] at *
    simp only [ne_eq, not_true_eq_false, ite_false]
    grind

/-- P3: for `H = 0` the model is `g·t`, and a move against the sign of `c_j` does not raise
it (when no row of the column is violated, so `g = c_j`). -/
theorem zero_H_against_cost (c t : Rat) (h : (0 < c ∧ t ≤ 0) ∨ (c < 0 ∧ 0 ≤ t)) :
    model c 0 t ≤ 0 := by
  unfold model
  rcases h with ⟨h1, h2⟩ | ⟨h1, h2⟩
  · have := Rat.mul_nonneg (Rat.le_of_lt h1) (show 0 ≤ -t by grind)
    have e : c * t + 0 * t * t / 2 = -(c * -t) := by grind
    rw [e]; generalize c * -t = q at *; grind
  · have := Rat.mul_nonneg (show 0 ≤ -c by grind) h2
    have e : c * t + 0 * t * t / 2 = -(-c * t) := by grind
    rw [e]; generalize -c * t = q at *; grind

/-! ## P4. Clipping -/

/-- `clip(v, l, u)`: `min` with a finite upper end, then `max` with a finite lower end. -/
def clip (lo hi : Option Rat) (v : Rat) : Rat :=
  let v1 := match hi with | some u => min v u | none => v
  match lo with | some l => max v1 l | none => v1

/-- P4: the clipped point lies in the box (when the start does). -/
theorem clip_in_box (lo hi : Option Rat) (x t : Rat) (hx : InRange lo hi x) :
    InRange lo hi (clip lo hi (x + t)) := by
  unfold InRange at *
  cases lo <;> cases hi <;> simp [clip] at * <;> grind

/-- P4: a move up is clipped to `[0, t]`. -/
theorem clip_sign_up (lo hi : Option Rat) (x t : Rat) (hx : InRange lo hi x) (ht : 0 ≤ t) :
    0 ≤ clip lo hi (x + t) - x ∧ clip lo hi (x + t) - x ≤ t := by
  unfold InRange at *
  cases lo <;> cases hi <;> simp [clip] at * <;> grind

/-- P4: a move down is clipped to `[t, 0]`. -/
theorem clip_sign_down (lo hi : Option Rat) (x t : Rat) (hx : InRange lo hi x) (ht : t ≤ 0) :
    t ≤ clip lo hi (x + t) - x ∧ clip lo hi (x + t) - x ≤ 0 := by
  unfold InRange at *
  cases lo <;> cases hi <;> simp [clip] at * <;> grind

/-- P4: the clipped move lies between `0` and `t` (the sign of `t`, or 0). -/
theorem clip_between (lo hi : Option Rat) (x t : Rat) (hx : InRange lo hi x) :
    Between 0 t (clip lo hi (x + t) - x) := by
  unfold Between
  by_cases h : 0 ≤ t
  · left; exact clip_sign_up lo hi x t hx h
  · right; have := clip_sign_down lo hi x t hx (by grind); grind

/-- P4: `|t'| ≤ |t|`. -/
theorem clip_abs_le (lo hi : Option Rat) (x t : Rat) (hx : InRange lo hi x) :
    qabs (clip lo hi (x + t) - x) ≤ qabs t := by
  have := clip_between lo hi x t hx
  unfold Between at this
  unfold qabs
  generalize clip lo hi (x + t) - x = s at *
  split <;> split <;> grind

/-- P4 with P3: the clipped Newton step does not raise the model. -/
theorem clipped_newton_nonpos (lo hi : Option Rat) (x g H : Rat) (hH : 0 < H)
    (hx : InRange lo hi x) : model g H (clip lo hi (x + -g / H) - x) ≤ 0 := by
  apply between_nonpos g H _ hH
  exact clip_between lo hi x _ hx

/-- P4 with P3: the clipped half step does not raise the model either. -/
theorem clipped_half_newton_nonpos (lo hi : Option Rat) (x g H : Rat) (hH : 0 < H)
    (hx : InRange lo hi x) : model g H (clip lo hi (x + (-g / H) / 2) - x) ≤ 0 := by
  apply between_nonpos g H _ hH
  have := clip_between lo hi x ((-g / H) / 2) hx
  unfold Between at *
  generalize clip lo hi (x + (-g / H) / 2) - x = s at *
  generalize -g / H = q at *
  grind

/-! ## P5. Where P2 stops -/

/-- P5: φ is not convex when λ ≠ 0: λ = 1, μ = 1, range [0, 1]; φ(−1) = −1/2, φ(0) = 0,
φ(1) = 0, and the midpoint value 0 exceeds the mean −1/4. -/
theorem phi_not_convex :
    phi 1 1 (some 0) (some 1) (-1) = -1/2 ∧ phi 1 1 (some 0) (some 1) 0 = 0 ∧
    phi 1 1 (some 0) (some 1) 1 = 0 ∧
    (phi 1 1 (some 0) (some 1) (-1) + phi 1 1 (some 0) (some 1) 1) / 2 <
      phi 1 1 (some 0) (some 1) 0 := by
  simp (config := { decide := true }) [phi, resid, lowR] <;> grind

/-- The model of examples (a), (b): x ∈ [0, 10] at 0, row `x ≤ 1`, λ = 0. -/
def rowA : Row := ⟨1, 0, none, some 1, 0⟩

/-- h relative to the start, as a function of the move: `c·t + Σφ(act + a·t)`, μ = 1, c = −1. -/
def hA (t : Rat) : Rat := (-1) * t + hRows 1 [rowA] t

/-- P5 (a): no violated row (g = c = −1 < 0, H = 0), the rule moves to the upper bound 10,
and h rises from 0 to −10 + 81/2. -/
theorem example_a_raises :
    gOf (-1) 1 [rowA] = -1 ∧ HOf 1 [rowA] = 0 ∧
    hA 0 = 0 ∧ hA 10 = -10 + 81/2 ∧ hA 0 < hA 10 := by
  simp (config := { decide := true }) [gOf, HOf, sqSum, hA, hRows, Row.phiAt, rowA, phi, resid, lowR] <;> grind

/-- P5 (b): the half step raises h too (to 3), the step to x = 1 would lower it to −1. -/
theorem example_b_half_raises : hA 5 = 3 ∧ hA 0 < hA 5 ∧ hA 1 = -1 ∧ hA 1 < hA 0 := by
  simp (config := { decide := true }) [hA, hRows, Row.phiAt, rowA, phi, resid, lowR,
    Rat.zero_add, Rat.add_zero] <;> grind

/-- The rule: accept the move if h does not rise, else try the half step once, else drop. -/
def tryMove (hv : Rat → Rat) (t : Rat) : Rat :=
  if hv t ≤ hv 0 then t else if hv (t / 2) ≤ hv 0 then t / 2 else 0

/-- P5 (b): "half once, then drop" leaves the column at 0 although x = 1 is better. -/
theorem example_b_rule_stays : tryMove hA 10 = 0 ∧ hA 1 < hA (tryMove hA 10) := by
  have h := example_a_raises
  have hb := example_b_half_raises
  have e : (10 : Rat) / 2 = 5 := by grind
  unfold tryMove
  rw [e]
  have h1 : ¬ (hA 10 ≤ hA 0) := by grind
  have h2 : ¬ (hA 5 ≤ hA 0) := by grind
  simp only [h1, h2, ite_false]
  grind

/-- Example (c1): a violated row crosses to the other side: row 0 ≤ x ≤ 1, x = 2 (r = 1),
λ = 10, μ = 1, c = −8: g = 3, H = 1, t* = −3 lands at x = −1 (r = −1). -/
def rowC : Row := ⟨1, 2, some 0, some 1, 10⟩

def hC (t : Rat) : Rat := (-8) * t + hRows 1 [rowC] t

/-- P5 (c): H > 0, the Newton step crosses the range and h rises from 21/2 to 29/2 (the
model predicted a fall by 9/2). -/
theorem example_c_crossing_raises :
    gOf (-8) 1 [rowC] = 3 ∧ HOf 1 [rowC] = 1 ∧ -gOf (-8) 1 [rowC] / HOf 1 [rowC] = -3 ∧
    hC 0 = 21/2 ∧ hC (-3) = 29/2 ∧ hC 0 < hC (-3) ∧ model 3 1 (-3) = -9/2 := by
  simp (config := { decide := true }) [gOf, HOf, sqSum, hC, hRows, Row.phiAt, Row.r, rowC, phi, resid, lowR, model] <;> grind

/-- Example (c2): another row leaves its range: rows x ≥ 0 (violated at x = −1) and
2x ≤ −2 (holding at x = −1), λ = 0, μ = 1, c = 0: g = −1, H = 1, t* = 1. -/
def rowC2a : Row := ⟨1, -1, some 0, none, 0⟩
def rowC2b : Row := ⟨2, -2, none, some (-2), 0⟩

def hC2 (t : Rat) : Rat := 0 * t + hRows 1 [rowC2a, rowC2b] t

/-- P5 (c): h rises from 1/2 to 2. -/
theorem example_c_leaving_raises :
    gOf 0 1 [rowC2a, rowC2b] = -1 ∧ HOf 1 [rowC2a, rowC2b] = 1 ∧
    hC2 0 = 1/2 ∧ hC2 1 = 2 ∧ hC2 0 < hC2 1 := by
  simp (config := { decide := true }) [gOf, HOf, sqSum, hC2, hRows, Row.phiAt, Row.r, rowC2a,
    rowC2b, phi, resid, lowR, Rat.zero_add, Rat.add_zero,
    show (-1 : Rat) + 1 = 0 by grind, show (-2 : Rat) + 2 = 0 by grind,
    show (2 : Rat) * 1 = 2 by grind] <;> grind

/-- Acceptance with no allowance. -/
def accept (cur new : Rat) : Rat := if new ≤ cur then new else cur

/-- The value of h after a list of tried moves (each given by the h it would reach). -/
def run (h0 : Rat) (ps : List Rat) : Rat := ps.foldl accept h0

/-- P5: the measured rule never raises h. -/
theorem run_le_start (h0 : Rat) (ps : List Rat) : run h0 ps ≤ h0 := by
  induction ps generalizing h0 with
  | nil => simp [run]
  | cons p ps ih =>
    simp only [run, List.foldl] at *
    have := ih (accept h0 p)
    unfold accept at *
    split at this <;> grind

/-- P5: the sequence is non-increasing: a longer run ends no higher than its prefix. -/
theorem run_prefix_noninc (h0 : Rat) (ps qs : List Rat) : run h0 (ps ++ qs) ≤ run h0 ps := by
  simp only [run, List.foldl_append]
  exact run_le_start _ qs

/-- With the allowance: accept when `new ≤ cur + ε·(1 + |cur|)`; returns the final value and
the number of accepted moves. -/
def runTol (ε : Rat) : Rat → List Rat → Rat × Nat
  | h, [] => (h, 0)
  | h, p :: ps =>
    if p ≤ h + ε * (1 + qabs h) then ((runTol ε p ps).1, (runTol ε p ps).2 + 1)
    else runTol ε h ps

/-- P5: with `|h| ≤ B` at the start and at every tried value, k accepted moves raise h by
at most `k·ε·(1 + B)`. -/
theorem runTol_bound (ε B h0 : Rat) (ps : List Rat) (hε : 0 ≤ ε) (h0B : qabs h0 ≤ B)
    (hpB : ∀ p ∈ ps, qabs p ≤ B) :
    (runTol ε h0 ps).1 ≤ h0 + ((runTol ε h0 ps).2 : Rat) * (ε * (1 + B)) := by
  induction ps generalizing h0 with
  | nil => simp [runTol]; grind
  | cons p ps ih =>
    have hp : qabs p ≤ B := hpB p (by simp)
    have hrest : ∀ q ∈ ps, qabs q ≤ B := fun q hq => hpB q (by simp [hq])
    simp only [runTol]
    split
    · rename_i hacc
      have ih' := ih p hp hrest
      have hstep := mul_le_mul_of_nonneg hε (show 1 + qabs h0 ≤ 1 + B by grind)
      have hc : (((runTol ε p ps).2 + 1 : Nat) : Rat) = ((runTol ε p ps).2 : Rat) + 1 := by
        simp
      simp only
      rw [hc]
      generalize (runTol ε p ps).1 = v at *
      generalize ((runTol ε p ps).2 : Rat) = k at *
      grind
    · exact ih h0 h0B hrest

/-! ## P6. The multiplier update -/

/-- `λ' = λ + r/μ`. -/
def Row.lamNew (mu : Rat) (w : Row) : Rat := w.lam + w.r / mu

/-- `c_j + Σ_{r ≠ 0} a·λ'`. -/
def gLag (c mu : Rat) : List Row → Rat
  | [] => c
  | w :: ws => (if w.r ≠ 0 then w.a * w.lamNew mu else 0) + gLag c mu ws

/-- P6: the sweep's g at (λ, μ) is the Lagrangian reduced cost at λ' over the violated rows. -/
theorem g_is_lagrangian_reduced_cost (c mu : Rat) (ws : List Row) :
    gOf c mu ws = gLag c mu ws := by
  induction ws with
  | nil => rfl
  | cons w ws ih => simp only [gOf, gLag, Row.lamNew, ih]

/-- P6: a row inside its range keeps its multiplier. -/
theorem inside_keeps_multiplier (mu : Rat) (w : Row) (h : InRange w.rl w.ru w.act) :
    w.lamNew mu = w.lam := by
  unfold Row.lamNew
  rw [show w.r = 0 from (resid_zero_iff _ _ _).2 h]
  grind

/-- `c_j + Σ_all a·λ'` (all rows, as a full reduced cost would read). -/
def gFull (c mu : Rat) : List Row → Rat
  | [] => c
  | w :: ws => w.a * w.lamNew mu + gFull c mu ws

/-- P6, as a caution: g is NOT the reduced cost over all rows: an inside row with λ = 1. -/
theorem g_not_full_reduced_cost :
    gOf 0 1 [⟨1, 0, some 0, some 1, 1⟩] = 0 ∧ gFull 0 1 [⟨1, 0, some 0, some 1, 1⟩] = 1 := by
  simp (config := { decide := true }) [gOf, gFull, Row.lamNew, Row.r, resid, lowR] <;> grind

/-- `k` divisions by 10. -/
def shrink : Nat → Rat → Rat
  | 0, m => m
  | k + 1, m => shrink k (m / 10)

/-- P6: after 6 divisions by 10, μ is exactly `μ·10⁻⁶` in rationals. -/
theorem shrink_six (mu : Rat) : shrink 6 mu = mu * (1 / 1000000) := by
  simp only [shrink]; grind

theorem shrink_pow (k : Nat) : ∀ mu : Rat, shrink k mu = mu / (10 ^ k : Rat) := by
  induction k with
  | zero => intro mu; simp only [shrink]; grind
  | succ k ih =>
    intro mu
    simp only [shrink, ih]
    rw [Rat.pow_succ]
    grind

/-! ## P7. The start -/

/-- The bound nearer to zero (lower on a tie), the finite one when one end is infinite, 0 when
both are infinite. -/
def start (lo hi : Option Rat) : Rat :=
  match lo, hi with
  | none, none => 0
  | some l, none => l
  | none, some u => u
  | some l, some u => if qabs l ≤ qabs u then l else u

/-- P7: the start lies in the box whenever `l ≤ u`. -/
theorem start_in_box (lo hi : Option Rat) (ho : Ordered lo hi) : InRange lo hi (start lo hi) := by
  unfold InRange start
  unfold Ordered at ho
  cases lo <;> cases hi <;> simp at * <;> (try split) <;> grind

/-- P7: with `l < 0 < u` both finite, "nearer to zero" gives a bound, not 0, still in the box. -/
theorem start_interior_is_a_bound (l u : Rat) (hl : l < 0) (hu : 0 < u) :
    (start (some l) (some u) = l ∨ start (some l) (some u) = u) ∧
    start (some l) (some u) ≠ 0 ∧ InRange (some l) (some u) (start (some l) (some u)) := by
  have hb := start_in_box (some l) (some u) (by intro a b ha hb; simp at ha hb; grind)
  refine ⟨?_, ?_, hb⟩
  · simp only [start]; split <;> simp
  · simp only [start]; split <;> grind

theorem start_examples :
    start (some (-2)) (some 3) = -2 ∧ start (some (-3)) (some 2) = 2 ∧
    start (some (-2)) (some 2) = -2 ∧ start (some (-5)) none = -5 ∧ start none none = 0 := by
  simp [start, qabs]; grind

/-! ## P8. The work count -/

/-- Passes of one move over the column's entries that change activities: 1 (kept), 3 (apply,
undo, half kept), 4 (apply, undo, apply half, undo). -/
def ValidPasses (p : Nat) : Prop := p = 1 ∨ p = 3 ∨ p = 4

def total : List Nat → Nat
  | [] => 0
  | p :: ps => p + total ps

/-- P8: `len ≤ total ≤ 4·len`. -/
theorem passes_bounds (ps : List Nat) (h : ∀ p ∈ ps, ValidPasses p) :
    ps.length ≤ total ps ∧ total ps ≤ 4 * ps.length := by
  induction ps with
  | nil => simp [total]
  | cons p ps ih =>
    have hp := h p (by simp)
    have ih' := ih (fun q hq => h q (by simp [hq]))
    unfold ValidPasses at hp
    simp only [total, List.length_cons]
    omega

/-- P8: exactly one pass per move when every first try is kept. -/
theorem passes_all_kept (ps : List Nat) (h : ∀ p ∈ ps, p = 1) : total ps = ps.length := by
  induction ps with
  | nil => simp [total]
  | cons p ps ih =>
    have hp := h p (by simp)
    have ih' := ih (fun q hq => h q (by simp [hq]))
    simp only [total, List.length_cons]
    omega

/-- P8: 30 sweeps: at most 120 passes per entry, exactly 30 when no move is undone. -/
theorem passes_thirty (ps : List Nat) (hl : ps.length = 30) (h : ∀ p ∈ ps, ValidPasses p) :
    30 ≤ total ps ∧ total ps ≤ 120 ∧ ((∀ p ∈ ps, p = 1) → total ps = 30) := by
  have := passes_bounds ps h
  refine ⟨by omega, by omega, fun h1 => ?_⟩
  have := passes_all_kept ps h1
  omega

/-- P8: counting also the read pass (for g and H), a move costs 2 to 5 passes. -/
theorem passes_with_reads (ps : List Nat) (h : ∀ p ∈ ps, ValidPasses p) :
    2 * ps.length ≤ total (ps.map (· + 1)) ∧ total (ps.map (· + 1)) ≤ 5 * ps.length := by
  induction ps with
  | nil => simp [total]
  | cons p ps ih =>
    have hp := h p (by simp)
    have ih' := ih (fun q hq => h q (by simp [hq]))
    unfold ValidPasses at hp
    simp only [total, List.map_cons, List.length_cons]
    omega

end PenaltyCrash

#print axioms PenaltyCrash.resid_zero_iff
#print axioms PenaltyCrash.resid_pos_iff
#print axioms PenaltyCrash.resid_neg_iff
#print axioms PenaltyCrash.resid_below
#print axioms PenaltyCrash.resid_example
#print axioms PenaltyCrash.model_exact
#print axioms PenaltyCrash.newton_value
#print axioms PenaltyCrash.newton_value_nonpos
#print axioms PenaltyCrash.newton_is_min
#print axioms PenaltyCrash.between_nonpos
#print axioms PenaltyCrash.half_step_nonpos
#print axioms PenaltyCrash.g_without_violated_rows
#print axioms PenaltyCrash.zero_H_against_cost
#print axioms PenaltyCrash.clip_in_box
#print axioms PenaltyCrash.clip_between
#print axioms PenaltyCrash.clip_abs_le
#print axioms PenaltyCrash.clipped_newton_nonpos
#print axioms PenaltyCrash.clipped_half_newton_nonpos
#print axioms PenaltyCrash.phi_not_convex
#print axioms PenaltyCrash.example_a_raises
#print axioms PenaltyCrash.example_b_half_raises
#print axioms PenaltyCrash.example_b_rule_stays
#print axioms PenaltyCrash.example_c_crossing_raises
#print axioms PenaltyCrash.example_c_leaving_raises
#print axioms PenaltyCrash.run_le_start
#print axioms PenaltyCrash.run_prefix_noninc
#print axioms PenaltyCrash.runTol_bound
#print axioms PenaltyCrash.g_is_lagrangian_reduced_cost
#print axioms PenaltyCrash.inside_keeps_multiplier
#print axioms PenaltyCrash.g_not_full_reduced_cost
#print axioms PenaltyCrash.shrink_six
#print axioms PenaltyCrash.shrink_pow
#print axioms PenaltyCrash.start_in_box
#print axioms PenaltyCrash.start_interior_is_a_bound
#print axioms PenaltyCrash.start_examples
#print axioms PenaltyCrash.passes_bounds
#print axioms PenaltyCrash.passes_all_kept
#print axioms PenaltyCrash.passes_thirty
#print axioms PenaltyCrash.passes_with_reads
