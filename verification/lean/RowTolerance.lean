/-
  RowTolerance.lean: what the slack of a row that is a SUM OF ROWS has to cover
  (SPECIFICATION-v0.2.md §8.9 and §13.17 item 79 (a): `DualProofRow.fromRay`,
  `DualProofRow.cleaned`, `LinearPropagator.tightenExtra`). Exact `Rat`, core Lean only (no
  import).

  The setting. `y` are any multipliers whose constant `ρ` exists, `p = Aᵀy`. A point `x` is
  ADMITTED (the incumbent rule) when row `i` holds within `e_i = τ·u_i + r·Σ_j |a_ij·x_j|`, `u_i`
  the unit of the row, and column `j` lies within `t_j` of its bounds, `t_j = τ + r·|bound|` for
  a continuous column and 0 for an integer one, whose value is whole. DualProofs.lean proves
  the row `p·x ≥ ρ` at the points that satisfy the rows EXACTLY (`R1_row`), and says that nothing
  is proved about the tolerances. This file is that part, and nothing of it is new to anyone
  who writes the sums down.

  * T1, the rows: `ρ − Σ|y_i|·e_i ≤ p·x` when row `i` holds within `e_i` on the side its
    multiplier leans on (`T1_sum_of_rows`; one tolerance in the rows' units: `T1_one_tolerance`,
    `T1_units_at_most_one`), and no smaller number that depends on `y` and `e` alone does it
    (`T1_attained`).
    REFUTED: "one tolerance of the summed row is enough" (`T1_one_tolerance_is_not_enough`).
  * T2, the box: over a box with room `t` the activity reaches `max + Σ|p_j|·t_j`
    (`T2_activity`, `T2_closes`).
    REFUTED: "the row's own tolerance covers the columns' room" (`T2_the_room_is_needed`).
  * T3, the rule's part for the size of the terms: it is measured at the point, and the
    bounds the largest activity reads are enough to pay for it (`T3_term`, `T3_closes`,
    `T3_propagators_allowance`).
  * T4, the bound of one column: the others' rooms, and its own term by a widening of the
    numerator (`T4_own_term`, `T4_lower`, `T4_upper`).
  * T5, stored coefficients with an error: `Σ error_j·M_j` for values `|x_j| ≤ M_j`
    (`T5_stored_coefficients`, `T5_relative`).
    REFUTED: "a relaxation relative to the constant covers it"
    (`T5_the_constant_does_not_bound_it`).
  * T6, the larger of two reserves pays for both when each is twice its own part.
  * T7, the size of a column BEFORE its terms cancel, `w_j = Σ_i |y_i·a_ij|`: the rule's part
    of the rows is `r·Σ w_j·|x_j|` (`T7_rows_by_columns`), that is the part of a row `p` and
    `r·Σ (w_j − |p_j|)·|x_j|` (`T7_split`).
    REFUTED: "the size of the summed row's own terms is enough"
    (`T7_the_terms_after_cancelling_are_not_enough`).
  * T8, the whole way from the rows to the stored row, column by column (`T8_stored_row`,
    `T8_kept`, `T8_dropped`), and its use: a box that is closed holds no admitted point
    (`T8_closed_box_holds_no_admitted_point`), a bound that is set keeps each one
    (`T8_bound_keeps_every_admitted_point`). What a row may be missed by is there a number
    `d_i` of its own and a share `s_i` of the size of its terms.
  * T9, a row of whole multiples of one number at a whole point: what it can be missed by is
    what the farthest multiple within the tolerance misses, often 0 (`T9_lower`, `T9_upper`,
    and as the `d_i` of T8 with `s_i = 0`: `T9_row_lower`, `T9_row_upper`).
    REFUTED: "such a row needs no tolerance" (`T9_a_whole_row_can_be_missed`) and "a row with a
    continuous column beside whole ones is such a row" (`T9_every_column_has_to_be_whole`).
  * T10, a row that can do nothing, seen without its allowance: `U ≥ b` and no term that falls by
    more than `U − b` over its column's range (`T10_closes_nothing`, `T10_lower_is_no_better`,
    `T10_upper_is_no_better`).
    REFUTED: "`U ≥ b` is enough" (`T10_reaching_the_constant_is_not_enough`).

  How the code uses it. `fromRay`: `allowance = Σ|y_i|·d_i + Σ h_j·M_j`, `h_j = 2r·(w_j − |p_j|)`
  over the rows with a share, `M_j` the larger absolute value of the column's bounds, at most
  10⁶ (so for a column with larger values the hypothesis `|x_j| ≤ M_j` of `T8_kept` is not met
  and nothing is claimed). `cleaned`: `C = ρ − allowance − max(1e-9·(1 + |C|), …)`, and the drops of
  `T8_dropped`. `tightenExtra`: the factors of `T8_the_factors_of_the_code`, and T10 before them.

  NOT proved: anything about doubles (that the sums of the code are rounded the right way,
  that a stored coefficient is within 2⁻⁵³ of the exact one, that the roundings of the rule's
  own sums are at most `r` more); anything for a value beyond `M_j`; that a cut row holds at an
  admitted point within its own tolerance (a hypothesis here, as for any other row).

  Compile with the 4.36.0 binary by its full path.
-/

namespace RowTolerance

/-! # 0. Copied from DualProofs.lean -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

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

/-- Termwise `≤` gives `≤` of the sums. -/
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

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

theorem sumN_three (f : Fin 3 → Rat) : sumN 3 f = f 0 + f 1 + f 2 := by
  simp [sumN]; grind

/-- Every `j : Fin (n+1)` is a `castSucc` or the last index. -/
theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

theorem ite_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem ite_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬ c) :
    (if c then a else b) = b := by simp [h]

theorem mul_div_cancel_of_ne {a y : Rat} (ha : a ≠ 0) : a * (y / a) = y := by
  grind

variable {m n : Nat}

/-- One term: a positive multiplier leans on the lower bound, a negative one on the upper
bound, a zero multiplier needs no bound; a needed bound that is missing gives no term. -/
def term (t : Rat) (lo hi : Option Rat) : Option Rat :=
  if 0 < t then (match lo with | some l => some (t * l) | none => none)
  else if t < 0 then (match hi with | some u => some (t * u) | none => none)
  else some 0

/-- Sum of two optional numbers, `none` if either is `none`. -/
def optAdd : Option Rat → Option Rat → Option Rat
  | some a, some b => some (a + b)
  | _, _ => none

/-- Sum of `n` optional terms, `none` as soon as one term is `none`. -/
def optSum : (n : Nat) → (Fin n → Option Rat) → Option Rat
  | 0, _ => some 0
  | n + 1, f => optAdd (optSum n (fun i => f i.castSucc)) (f (Fin.last n))

theorem optAdd_eq_some {a b : Option Rat} {s : Rat} :
    optAdd a b = some s ↔ ∃ x z, a = some x ∧ b = some z ∧ s = x + z := by
  cases a <;> cases b <;> simp [optAdd] <;> grind

theorem optSum_of_all : ∀ (n : Nat) (f : Fin n → Option Rat) (g : Fin n → Rat),
    (∀ j, f j = some (g j)) → optSum n f = some (sumN n g) := by
  intro n
  induction n with
  | zero => intro f g _; rfl
  | succ n ih =>
    intro f g h
    simp only [optSum, sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc),
      h (Fin.last n)]
    rfl

theorem optSum_isSome : ∀ (n : Nat) (f : Fin n → Option Rat) (s : Rat),
    optSum n f = some s → ∀ j, ∃ v, f j = some v := by
  intro n
  induction n with
  | zero => intro f s _ j; exact j.elim0
  | succ n ih =>
    intro f s h j
    simp only [optSum] at h
    obtain ⟨a, b, ha, hb, _⟩ := optAdd_eq_some.mp h
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · exact ih (fun i => f i.castSucc) a ha k
    · exact ⟨b, hb⟩

/-- `optSum n f = some s` exactly when every term is present and `s` is their sum. -/
theorem optSum_some {n : Nat} {f : Fin n → Option Rat} {s : Rat} (h : optSum n f = some s) :
    ∃ g : Fin n → Rat, (∀ j, f j = some (g j)) ∧ s = sumN n g := by
  have hall := optSum_isSome n f s h
  have hg : ∀ j, f j = some ((f j).getD 0) := by
    intro j
    obtain ⟨v, hv⟩ := hall j
    rw [hv]; rfl
  refine ⟨fun j => (f j).getD 0, hg, ?_⟩
  have := optSum_of_all n f _ hg
  rw [h] at this
  exact Option.some.inj this

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

/-- `p = Aᵀy`. -/
def agg (A : Fin m → Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => sumN m (fun i => A i j * y i)

/-- `ρ = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)`; `none` as soon as a multiplier that is not zero leans on
a bound that is missing. -/
def rho (y : Fin m → Rat) (rl ru : Fin m → Option Rat) : Option Rat :=
  optSum m (fun i => term (y i) (rl i) (ru i))

/-- The largest value of `t·s` for `s` within the bounds; `none` is +∞. -/
def top (t : Rat) (lo hi : Option Rat) : Option Rat :=
  if 0 < t then (match hi with | some u => some (t * u) | none => none)
  else if t < 0 then (match lo with | some l => some (t * l) | none => none)
  else some 0

/-- The largest activity of `p·x` over a box; `none` is +∞. -/
def maxAct (p : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  optSum n (fun j => top (p j) (lo j) (hi j))

theorem term_zero (lo hi : Option Rat) : term 0 lo hi = some 0 := by
  unfold term; rw [ite_neg (by grind), ite_neg (by grind)]
theorem term_pos {t : Rat} (l : Rat) (hi : Option Rat) (h : 0 < t) :
    term t (some l) hi = some (t * l) := by unfold term; rw [ite_pos h]
theorem term_neg {t : Rat} (u : Rat) (lo : Option Rat) (h : t < 0) :
    term t lo (some u) = some (t * u) := by
  unfold term; rw [ite_neg (by grind), ite_pos h]
theorem top_pos {t : Rat} (u : Rat) (lo : Option Rat) (h : 0 < t) :
    top t lo (some u) = some (t * u) := by unfold top; rw [ite_pos h]

theorem sumN_single : ∀ (n : Nat) (k : Fin n) (v : Rat),
    sumN n (fun j => if j = k then v else 0) = v := by
  intro n
  induction n with
  | zero => intro k; exact k.elim0
  | succ n ih =>
    intro k v
    simp only [sumN]
    rcases fin_cases_last k with ⟨i, rfl⟩ | rfl
    · have e : (fun j : Fin n => if j.castSucc = i.castSucc then v else 0) =
          (fun j => if j = i then v else 0) := by
        funext j; simp [Fin.ext_iff]
      have h2 : ¬ Fin.last n = i.castSucc := by
        intro h; have := congrArg Fin.val h; simp at this; omega
      rw [e, ih, ite_neg h2]; grind
    · have e : (fun j : Fin n => if j.castSucc = Fin.last n then v else 0) = (fun _ => 0) := by
        funext j
        have : ¬ j.castSucc = Fin.last n := by
          intro h; have := congrArg Fin.val h; simp at this; omega
        rw [ite_neg this]
      rw [e, sumN_zero, ite_pos rfl]; grind

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j = 0 then a else b
def o2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j = 0 then a else b
def r2 (a b : Fin n → Rat) : Fin 2 → Fin n → Rat := fun i => if i = 0 then a else b
def v3 (a b c : Rat) : Fin 3 → Rat := fun j => if j = 0 then a else if j = 1 then b else c

theorem fin2 (j : Fin 2) : j = 0 ∨ j = 1 := by omega
theorem fin3 (j : Fin 3) : j = 0 ∨ j = 1 ∨ j = 2 := by omega
@[simp] theorem v2_0 (a b : Rat) : v2 a b 0 = a := rfl
@[simp] theorem v2_1 (a b : Rat) : v2 a b 1 = b := rfl
@[simp] theorem o2_0 (a b : Option Rat) : o2 a b 0 = a := rfl
@[simp] theorem o2_1 (a b : Option Rat) : o2 a b 1 = b := rfl
@[simp] theorem r2_0 (a b : Fin n → Rat) : r2 a b 0 = a := rfl
@[simp] theorem r2_1 (a b : Fin n → Rat) : r2 a b 1 = b := rfl
@[simp] theorem v3_0 (a b c : Rat) : v3 a b c 0 = a := rfl
@[simp] theorem v3_1 (a b c : Rat) : v3 a b c 1 = b := rfl
@[simp] theorem v3_2 (a b c : Rat) : v3 a b c 2 = c := rfl

theorem dot_two (p x : Fin 2 → Rat) : dot p x = p 0 * x 0 + p 1 * x 1 := by
  unfold dot; rw [sumN_two]
theorem dot_three (p x : Fin 3 → Rat) : dot p x = p 0 * x 0 + p 1 * x 1 + p 2 * x 2 := by
  unfold dot; rw [sumN_three]
theorem agg_two (A : Fin 2 → Fin n → Rat) (y : Fin 2 → Rat) (j : Fin n) :
    agg A y j = A 0 j * y 0 + A 1 j * y 1 := by unfold agg; rw [sumN_two]
theorem optSum_two' {f : Fin 2 → Option Rat} {a b s : Rat} (h0 : f 0 = some a)
    (h1 : f 1 = some b) (hs : a + b = s) : optSum 2 f = some s := by
  rw [optSum_of_all 2 f (v2 a b)
    (by intro j; rcases fin2 j with rfl | rfl <;> simp [h0, h1]), sumN_two]
  simp [hs]

/-! # 1. Within a tolerance -/

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; exact ite_neg (by grind)
theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · exact ite_pos h1
  · rw [ite_neg h1]; grind
theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by
  rcases (show 0 ≤ q ∨ q ≤ 0 by grind) with h | h
  · rw [qabs_of_nonneg h, qabs_of_nonpos (show -q ≤ 0 by grind)]; grind
  · rw [qabs_of_nonpos h, qabs_of_nonneg (show 0 ≤ -q by grind)]
theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind
theorem qabs_le {q b : Rat} (h1 : q ≤ b) (h2 : -q ≤ b) : qabs q ≤ b := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind
theorem qabs_add_le (a b : Rat) : qabs (a + b) ≤ qabs a + qabs b := by
  have h1 := le_qabs a
  have h2 := le_qabs b
  exact qabs_le (by grind) (by grind)
theorem qabs_mul (a b : Rat) : qabs (a * b) = qabs a * qabs b := by
  rcases (show 0 ≤ a ∨ a ≤ 0 by grind) with ha | ha <;>
    rcases (show 0 ≤ b ∨ b ≤ 0 by grind) with hb | hb
  · rw [qabs_of_nonneg ha, qabs_of_nonneg hb, qabs_of_nonneg (Rat.mul_nonneg ha hb)]
  · have := Rat.mul_nonneg ha (show 0 ≤ -b by grind)
    rw [qabs_of_nonneg ha, qabs_of_nonpos hb, qabs_of_nonpos (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) hb
    rw [qabs_of_nonpos ha, qabs_of_nonneg hb, qabs_of_nonpos (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -b by grind)
    rw [qabs_of_nonpos ha, qabs_of_nonpos hb, qabs_of_nonneg (by grind)]; grind
theorem qabs_sumN_le : ∀ (n : Nat) (f : Fin n → Rat), qabs (sumN n f) ≤ sumN n (fun j => qabs (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp only [sumN]; rw [qabs_of_nonneg (by grind)]; grind
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := qabs_add_le (sumN n (fun i => f i.castSucc)) (f (Fin.last n))
    grind

/-- One row `lo ≤ a·x ≤ hi` holds at `x` within `e` (a missing bound asks for nothing). -/
def RowWithin (a : Fin n → Rat) (lo hi : Option Rat) (e : Rat) (x : Fin n → Rat) : Prop :=
  (∀ l, lo = some l → l - e ≤ dot a x) ∧ (∀ u, hi = some u → dot a x ≤ u + e)

/-- Every row holds at `x`, row `i` within `e i`. -/
def RowsWithin (A : Fin m → Fin n → Rat) (rl ru : Fin m → Option Rat) (e : Fin m → Rat)
    (x : Fin n → Rat) : Prop := ∀ i, RowWithin (A i) (rl i) (ru i) (e i) x

/-- Row `i` holds at `x` within `e i` on the side its multiplier leans on: the lower bound for a
positive `y i`, the upper one for a negative. Of the other side nothing is asked. -/
def RowsLean (y : Fin m → Rat) (A : Fin m → Fin n → Rat) (rl ru : Fin m → Option Rat) (e : Fin m → Rat)
    (x : Fin n → Rat) : Prop :=
  ∀ i, (0 < y i → ∀ l, rl i = some l → l - e i ≤ dot (A i) x) ∧
    (y i < 0 → ∀ u, ru i = some u → dot (A i) x ≤ u + e i)

theorem RowsWithin.lean {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {e : Fin m → Rat}
    {x : Fin n → Rat} (h : RowsWithin A rl ru e x) (y : Fin m → Rat) : RowsLean y A rl ru e x :=
  fun i => ⟨fun _ => (h i).1, fun _ => (h i).2⟩

/-- `x` lies in the box, column `j` within `t j` of its bounds. -/
def BoxWithin (lo hi : Fin n → Option Rat) (t : Fin n → Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l - t j ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u + t j)

/-- `Σ_j |p_j|·w_j`. -/
def weigh (p w : Fin n → Rat) : Rat := sumN n (fun j => qabs (p j) * w j)

/-- All others at most `c`: a sum is at most the sum of the `c`, with the term `k` its own. -/
theorem sumN_le_but (k : Fin n) (f c : Fin n → Rat) (h : ∀ j, j ≠ k → f j ≤ c j) :
    sumN n f + c k ≤ sumN n c + f k := by
  have h1 := sumN_le n (fun j => f j + (if j = k then c k - f k else 0)) c (by
    intro j
    by_cases hj : j = k
    · subst hj; simp; grind
    · have := h j hj; simp [hj]; grind)
  rw [sumN_add, sumN_single] at h1
  grind

/-! # T1. The rows -/

/-- One row that holds within `e` on the side its multiplier `t` leans on, times `t`: within
`|t|·e` of its term. -/
theorem term_within {t s e v : Rat} {lo hi : Option Rat} (h : term t lo hi = some v)
    (hlo : 0 < t → ∀ l, lo = some l → l - e ≤ s) (hhi : t < 0 → ∀ u, hi = some u → s ≤ u + e) :
    v - qabs t * e ≤ t * s := by
  unfold term at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases hl : lo with
    | none => rw [hl] at h; cases h
    | some l =>
      rw [hl] at h
      have hv : t * l = v := Option.some.inj h
      have := Rat.mul_le_mul_of_nonneg_left (hlo h1 l hl) (show 0 ≤ t by grind)
      rw [qabs_of_nonneg (show 0 ≤ t by grind)]
      grind
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases hu : hi with
      | none => rw [hu] at h; cases h
      | some u =>
        rw [hu] at h
        have hv : t * u = v := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hhi h2 u hu) (show 0 ≤ -t by grind)
        rw [qabs_of_nonpos (show t ≤ 0 by grind)]
        grind
    · rw [ite_neg h2] at h
      have hv : (0 : Rat) = v := Option.some.inj h
      have h3 : t = 0 := by grind
      subst h3
      rw [qabs_of_nonneg (by grind)]
      grind

/-- **T1.** Every row holds within its own `e i` on the side its multiplier leans on: the sum of
the rows with the multipliers `y` holds within `Σ_i |y_i|·e_i`. Any `y` whose `ρ` exists; no
box, no certificate. The two-row case with one side is `MIRAggregation.lean`, `A6_tight`. -/
theorem T1_sum_of_rows {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat}
    {y e : Fin m → Rat} {ρ : Rat} {x : Fin n → Rat} (h : rho y rl ru = some ρ)
    (hx : RowsLean y A rl ru e x) : ρ - weigh y e ≤ dot (agg A y) x := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  have h1 : ∀ i, g i + (-1) * (qabs (y i) * e i) ≤ y i * dot (A i) x := by
    intro i
    have := term_within (hg i) (hx i).1 (hx i).2
    grind
  have h2 := sumN_le m _ _ h1
  rw [sumN_add, sumN_mul] at h2
  have h3 := sumN_exchange m n A y x
  unfold weigh
  unfold dot at h2 ⊢
  unfold agg
  grind

/-- **T1, one tolerance `τ` in the unit `u i` of each row:** `ρ − τ·Σ|y_i|·u_i`. -/
theorem T1_one_tolerance {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat}
    {y u : Fin m → Rat} {ρ τ : Rat} {x : Fin n → Rat} (h : rho y rl ru = some ρ)
    (hx : RowsWithin A rl ru (fun i => τ * u i) x) : ρ - τ * weigh y u ≤ dot (agg A y) x := by
  have h1 := T1_sum_of_rows h (hx.lean y)
  have e : weigh y (fun i => τ * u i) = τ * weigh y u := by
    unfold weigh
    rw [← sumN_mul]
    congr 1; funext i; grind
  rw [e] at h1
  exact h1

/-- **T1, every row within `τ`** (a unit is at most 1): `ρ − τ·Σ|y_i|`. -/
theorem T1_units_at_most_one {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat}
    {y u : Fin m → Rat} {ρ τ : Rat} {x : Fin n → Rat} (hτ : 0 ≤ τ) (hu : ∀ i, u i ≤ 1)
    (h : rho y rl ru = some ρ) (hx : RowsWithin A rl ru (fun i => τ * u i) x) :
    ρ - τ * sumN m (fun i => qabs (y i)) ≤ dot (agg A y) x := by
  have h1 := T1_one_tolerance h hx
  have h2 : weigh y u ≤ sumN m (fun i => qabs (y i)) := by
    apply sumN_le
    intro i
    have := Rat.mul_le_mul_of_nonneg_left (hu i) (qabs_nonneg (y i))
    grind
  have := Rat.mul_le_mul_of_nonneg_left h2 hτ
  grind

/-- Row `i` of the unit matrix. -/
def unit (i : Fin m) : Fin m → Rat := fun j => if j = i then 1 else 0

theorem dot_unit (i : Fin m) (x : Fin m → Rat) : dot (unit i) x = x i := by
  unfold dot unit
  rw [← sumN_single m i (x i)]
  congr 1; funext j
  by_cases h : j = i
  · subst h; simp
  · simp [h]

theorem agg_unit (y : Fin m → Rat) : agg unit y = y := by
  funext j
  unfold agg unit
  rw [← sumN_single m j (y j)]
  congr 1; funext i
  by_cases h : i = j
  · subst h; simp
  · have : ¬ j = i := fun e => h e.symm
    simp [h, this]

/-- **T1 is attained:** for every `y`, every `e ≥ 0` and every right-hand side `b` there are
rows and a point that holds each within `e i` and misses the sum by `Σ|y_i|·e_i`. So no
smaller number that depends on `y` and `e` alone pays for the rows. -/
theorem T1_attained (y b e : Fin m → Rat) (he : ∀ i, 0 ≤ e i) :
    ∃ x : Fin m → Rat,
      RowsWithin unit (fun i => some (b i)) (fun i => some (b i)) e x ∧
      rho y (fun i => some (b i)) (fun i => some (b i)) = some (dot y b) ∧
      dot (agg unit y) x = dot y b - weigh y e := by
  refine ⟨fun i => if 0 < y i then b i - e i else b i + e i, ?_, ?_, ?_⟩
  · intro i
    have h0 := he i
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · have := Option.some.inj hl
      rw [dot_unit]
      by_cases h : 0 < y i <;> simp only [h, ite_true, ite_false] <;> grind
    · have := Option.some.inj hu
      rw [dot_unit]
      by_cases h : 0 < y i <;> simp only [h, ite_true, ite_false] <;> grind
  · apply optSum_of_all
    intro i
    by_cases h1 : 0 < y i
    · exact term_pos _ _ h1
    · by_cases h2 : y i < 0
      · exact term_neg _ _ h2
      · rw [show y i = 0 by grind, term_zero]; congr 1; grind
  · rw [agg_unit]
    have e1 : (fun i => y i * (if 0 < y i then b i - e i else b i + e i)) =
        (fun i => y i * b i + (-1) * (qabs (y i) * e i)) := by
      funext i
      by_cases h : 0 < y i
      · rw [ite_pos h, qabs_of_nonneg (by grind)]; grind
      · rw [ite_neg h, qabs_of_nonpos (by grind)]; grind
    unfold dot weigh
    rw [e1, sumN_add, sumN_mul]
    grind

/-- **REFUTED: one tolerance for the summed row is enough.** The rows
`z − 0.002x ≥ −0.001` and `−z − 0.002x ≥ −0.001` (unit 1), the multipliers (1, 1): the sum is
`−0.004x ≥ −0.002`. At `x = 0.50004`, `z = 0` each row is missed by 8e-8, inside 1e-7; the sum
is missed by 1.6e-7, more than 1e-7 (and 400 times 1e-7 in the unit of the sum, 0.004),
and holds within Σ|y_i|·1e-7. -/
theorem T1_one_tolerance_is_not_enough :
    RowsWithin (r2 (v2 (-2/1000) 1) (v2 (-2/1000) (-1))) (o2 (some (-1/1000)) (some (-1/1000)))
      (o2 none none) (fun _ => 1/10000000) (v2 (50004/100000) 0) ∧
    agg (r2 (v2 (-2/1000) 1) (v2 (-2/1000) (-1))) (v2 1 1) = v2 (-4/1000) 0 ∧
    rho (v2 1 1) (o2 (some (-1/1000)) (some (-1/1000))) (o2 none none) = some (-2/1000) ∧
    ¬ ((-2/1000 : Rat) - 1/10000000 ≤ dot (v2 (-4/1000) 0) (v2 (50004/100000) 0)) ∧
    (-2/1000 : Rat) - 2 * (1/10000000) ≤ dot (v2 (-4/1000) 0) (v2 (50004/100000) 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro i
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => by simp at hu⟩
      simp only [o2_0, Option.some.injEq] at hl
      rw [dot_two]; simp only [r2_0, v2_0, v2_1]; grind
    · refine ⟨fun l hl => ?_, fun u hu => by simp at hu⟩
      simp only [o2_1, Option.some.injEq] at hl
      rw [dot_two]; simp only [r2_1, v2_0, v2_1]; grind
  · funext j
    rw [agg_two]
    rcases fin2 j with rfl | rfl <;> simp only [r2_0, r2_1, v2_0, v2_1] <;> grind
  · exact optSum_two' (term_pos _ _ (by simp only [v2_0]; grind)) (term_pos _ _ (by simp only [v2_1]; grind))
      (by simp only [v2_0, v2_1]; grind)
  · rw [dot_two]; simp only [v2_0, v2_1]; grind
  · rw [dot_two]; simp only [v2_0, v2_1]; grind

/-! # T2. The box -/

/-- One term over a box with room `w`. -/
theorem top_within {t s w v : Rat} {lo hi : Option Rat} (h : top t lo hi = some v)
    (hlo : ∀ l, lo = some l → l - w ≤ s) (hhi : ∀ u, hi = some u → s ≤ u + w) :
    t * s ≤ v + qabs t * w := by
  unfold top at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases hu : hi with
    | none => rw [hu] at h; cases h
    | some u =>
      rw [hu] at h
      have hv : t * u = v := Option.some.inj h
      have := Rat.mul_le_mul_of_nonneg_left (hhi u hu) (show 0 ≤ t by grind)
      rw [qabs_of_nonneg (show 0 ≤ t by grind)]
      grind
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases hl : lo with
      | none => rw [hl] at h; cases h
      | some l =>
        rw [hl] at h
        have hv : t * l = v := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hlo l hl) (show 0 ≤ -t by grind)
        rw [qabs_of_nonpos (show t ≤ 0 by grind)]
        grind
    · rw [ite_neg h2] at h
      have hv : (0 : Rat) = v := Option.some.inj h
      have h3 : t = 0 := by grind
      subst h3
      rw [qabs_of_nonneg (by grind)]
      grind

/-- **T2.** Column `j` within `t j` of its bounds: the activity is at most the largest activity
over the box and `Σ_j |p_j|·t_j`. -/
theorem T2_activity {p x t : Fin n → Rat} {lo hi : Fin n → Option Rat} {s : Rat}
    (h : maxAct p lo hi = some s) (hx : BoxWithin lo hi t x) : dot p x ≤ s + weigh p t := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  have h1 : ∀ j, p j * x j ≤ g j + qabs (p j) * t j :=
    fun j => top_within (hg j) (hx j).1 (hx j).2
  have h2 := sumN_le n _ _ h1
  rw [sumN_add] at h2
  exact h2

/-- **T2.** The largest activity, the columns' room and the row's own tolerance `e` stay below
the constant: no point within the room of the box satisfies the row within `e`. -/
theorem T2_closes {p t : Fin n → Rat} {lo hi : Fin n → Option Rat} {a e s : Rat}
    (hs : maxAct p lo hi = some s) (hlt : s + weigh p t + e < a) :
    ∀ x, BoxWithin lo hi t x → ¬ (a - e ≤ dot p x) := by
  intro x hb hr
  have := T2_activity hs hb
  grind

/-- **REFUTED: the row's own tolerance covers the columns' room.** `x + y ≥ 2.0000002` over
[0, 1]²: the largest activity 2 and the row's own 1e-7 stay below the constant, and the point
(1.00000009, 1.00000009), each column within 1e-7 of its bound, satisfies the row within
1e-7. -/
theorem T2_the_room_is_needed :
    maxAct (v2 1 1) (o2 (some 0) (some 0)) (o2 (some 1) (some 1)) = some 2 ∧
    (2 : Rat) + 1/10000000 < 2 + 2/10000000 ∧
    BoxWithin (o2 (some 0) (some 0)) (o2 (some 1) (some 1)) (fun _ => 1/10000000)
      (v2 (1 + 9/100000000) (1 + 9/100000000)) ∧
    (2 + 2/10000000 : Rat) - 1/10000000 ≤
      dot (v2 1 1) (v2 (1 + 9/100000000) (1 + 9/100000000)) := by
  refine ⟨?_, by grind, ?_, ?_⟩
  · exact optSum_two' (top_pos (t := 1) 1 (some 0) (by grind)) (top_pos (t := 1) 1 (some 0) (by grind)) (by grind)
  · intro j
    rcases fin2 j with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · simp only [o2_0, Option.some.injEq] at hl; simp only [v2_0]; grind
      · simp only [o2_0, Option.some.injEq] at hu; simp only [v2_0]; grind
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · simp only [o2_1, Option.some.injEq] at hl; simp only [v2_1]; grind
      · simp only [o2_1, Option.some.injEq] at hu; simp only [v2_1]; grind
  · rw [dot_two]; simp only [v2_0, v2_1]; grind

/-! # T3. The part for the size of the terms

The rule's `r·Σ|p_j·x_j|` is measured at the point, and the point may lie anywhere in the
box: a term may be far larger there than at the bound `b_j` the largest activity reads. It
costs nothing more: where `x_j` is far from `b_j` the activity is lower by more than the part
grows. -/

/-- One term `P = p_j·x_j`, at most its largest value `Q = p_j·b_j` and a room `W ≥ 0`: with a
share `r ≤ 1` of its own size it is at most `Q + r·|Q| + (1 + r)·W`. -/
theorem T3_term {P Q W r : Rat} (hr0 : 0 ≤ r) (hr1 : r ≤ 1) (hW : 0 ≤ W) (h : P ≤ Q + W) :
    P + r * qabs P ≤ Q + r * qabs Q + (1 + r) * W := by
  have hQ := le_qabs Q
  rcases (show 0 ≤ P ∨ P ≤ 0 by grind) with hP | hP
  · rw [qabs_of_nonneg hP]
    have h1 := Rat.mul_le_mul_of_nonneg_left (show P ≤ qabs Q + W by grind) hr0
    grind
  · rw [qabs_of_nonpos hP]
    have h1 := Rat.mul_le_mul_of_nonneg_left h (show 0 ≤ 1 - r by grind)
    have h2 := Rat.mul_le_mul_of_nonneg_left (show -Q ≤ qabs Q by grind) hr0
    have h3 := Rat.mul_nonneg hr0 hW
    grind

/-- What the largest activity reads: `b j` is the bound of the sign of `p j`, and `x j` lies
within `t j` of it on that side. -/
def ReadsWithin (p b t x : Fin n → Rat) : Prop := ∀ j, p j * x j ≤ p j * b j + qabs (p j) * t j

/-- **T3.** A row `a ≤ p·x + r·Σ|p_j·x_j| + e` at a point within the room `t` of the bounds
read: `a` is at most the largest activity and `r·Σ|p_j·b_j| + (1 + r)·Σ|p_j|·t_j + e`. So the box is
closed when that is below `a`. -/
theorem T3_closes {p b t x : Fin n → Rat} {a e r : Rat} (hr0 : 0 ≤ r) (hr1 : r ≤ 1)
    (ht : ∀ j, 0 ≤ t j) (hx : ReadsWithin p b t x)
    (h : a ≤ dot p x + r * sumN n (fun j => qabs (p j * x j)) + e) :
    a ≤ dot p b + r * sumN n (fun j => qabs (p j * b j)) + (1 + r) * weigh p t + e := by
  have h1 := sumN_le n (fun j => p j * x j + r * qabs (p j * x j))
    (fun j => (p j * b j + r * qabs (p j * b j)) + (1 + r) * (qabs (p j) * t j))
    (fun j => T3_term hr0 hr1 (Rat.mul_nonneg (qabs_nonneg _) (ht j)) (hx j))
  rw [sumN_add, sumN_mul, sumN_add, sumN_add, sumN_mul, sumN_mul] at h1
  unfold dot at h ⊢
  unfold weigh
  grind

/-- **T3, the propagator's allowance.** With the columns' room `τ·k_j + q·|b_j|` (`k_j` 1 for a
continuous column and 0 for an integer one) and the row's own `τ·u`: the allowance
`(1 + r)·τ·(u + Σ|p_j|·k_j) + (r + q + r·q)·Σ|p_j·b_j|` is enough. For `r = q` at most 1 that is at
most `(1 + 3r)·τ·S + 3r·Σ|p_j·b_j|`, the form of `LinearPropagator.rowAllowance` without the
terms for doubles; for the share `2r` of the rows and `r` of the columns it is
`(3r + 2r²)·Σ|p_j·b_j|`. -/
theorem T3_propagators_allowance {p b k x : Fin n → Rat} {a u r q τ : Rat} (hr0 : 0 ≤ r)
    (hr1 : r ≤ 1) (hq : 0 ≤ q) (hτ : 0 ≤ τ) (hu : 0 ≤ u) (hk : ∀ j, 0 ≤ k j)
    (hx : ReadsWithin p b (fun j => τ * k j + q * qabs (b j)) x)
    (h : a ≤ dot p x + r * sumN n (fun j => qabs (p j * x j)) + τ * u) :
    a ≤ dot p b + (1 + r) * (τ * (u + weigh p k)) + (r + q + r * q) * sumN n (fun j => qabs (p j * b j)) := by
  have h1 := T3_closes hr0 hr1
    (fun j => by
      have := Rat.mul_nonneg hτ (hk j)
      have := Rat.mul_nonneg hq (qabs_nonneg (b j))
      grind) hx h
  have e : weigh p (fun j => τ * k j + q * qabs (b j)) =
      τ * weigh p k + q * sumN n (fun j => qabs (p j * b j)) := by
    unfold weigh
    rw [← sumN_mul, ← sumN_mul, ← sumN_add]
    congr 1; funext j
    rw [qabs_mul]; grind
  rw [e] at h1
  have h2 := Rat.mul_nonneg hr0 (Rat.mul_nonneg hτ hu)
  grind

/-! # T4. The bound of one column -/

/-- **T4, the own term.** `N ≤ w + r·|w|` for a share `r < 1` of its own size: `w` is at least
`N − s·|N|` for every widening `s` with `r ≤ s·(1 − r)`, that is `s ≥ r/(1 − r)`, which is `r` up to
its square. -/
theorem T4_own_term {w r s N : Rat} (hr0 : 0 ≤ r) (hr1 : r < 1) (hs : r ≤ s * (1 - r))
    (h : N ≤ w + r * qabs w) : N - s * qabs N ≤ w := by
  have hs0 : 0 ≤ s := by
    by_cases hc : 0 ≤ s
    · exact hc
    · have := Rat.mul_pos (show 0 < -s by grind) (show 0 < 1 - r by grind)
      grind
  have hsr := Rat.mul_nonneg hs0 hr0
  rcases (show 0 ≤ w ∨ w ≤ 0 by grind) with hw | hw
  · rw [qabs_of_nonneg hw] at h
    rcases (show 0 ≤ N ∨ N ≤ 0 by grind) with hN | hN
    · rw [qabs_of_nonneg hN]
      by_cases hc : N - s * N ≤ w
      · exact hc
      · have h1 := Rat.mul_pos (show 0 < 1 + r by grind) (show 0 < N - s * N - w by grind)
        have h2 := Rat.mul_nonneg hN (show 0 ≤ s + s * r - r by grind)
        grind
    · have := Rat.mul_nonneg hs0 (qabs_nonneg N)
      grind
  · rw [qabs_of_nonpos hw] at h
    have hN : N ≤ 0 := by
      have := Rat.mul_nonneg (show 0 ≤ 1 - r by grind) (show 0 ≤ -w by grind)
      grind
    rw [qabs_of_nonpos hN]
    by_cases hc : N - s * -N ≤ w
    · exact hc
    · have h1 := Rat.mul_pos (show 0 < 1 - r by grind) (show 0 < N - s * -N - w by grind)
      have h2 := Rat.mul_nonneg (show 0 ≤ -N by grind) (show 0 ≤ s - s * r - r by grind)
      grind

/-- What the other columns can reach at most, with their rooms and their shares. -/
def reachOfOthers (p b t : Fin n → Rat) (r : Rat) (k : Fin n) : Rat :=
  sumN n (fun j => (p j * b j + r * qabs (p j * b j)) + (1 + r) * (qabs (p j) * t j)) -
    ((p k * b k + r * qabs (p k * b k)) + (1 + r) * (qabs (p k) * t k))

/-- **T4.** The term of column `k` is at least the numerator `N = a − e − (reach of the
others)`, less `s·|N|`. Its own room and its own bound do not enter: only the others lie
within theirs. -/
theorem T4_term {p b t x : Fin n → Rat} {a e r s : Rat} (k : Fin n) (hr0 : 0 ≤ r) (hr1 : r < 1)
    (hs : r ≤ s * (1 - r)) (ht : ∀ j, 0 ≤ t j)
    (hx : ∀ j, j ≠ k → p j * x j ≤ p j * b j + qabs (p j) * t j)
    (h : a ≤ dot p x + r * sumN n (fun j => qabs (p j * x j)) + e) :
    (a - e - reachOfOthers p b t r k) - s * qabs (a - e - reachOfOthers p b t r k) ≤ p k * x k := by
  apply T4_own_term hr0 hr1 hs
  have h1 := sumN_le_but k (fun j => p j * x j + r * qabs (p j * x j))
    (fun j => (p j * b j + r * qabs (p j * b j)) + (1 + r) * (qabs (p j) * t j))
    (fun j hj => T3_term hr0 (by grind) (Rat.mul_nonneg (qabs_nonneg _) (ht j)) (hx j hj))
  rw [sumN_add, sumN_mul] at h1
  unfold reachOfOthers
  unfold dot at h
  grind

/-- **T4, `p k > 0`:** the quotient is a lower bound. -/
theorem T4_lower {p b t x : Fin n → Rat} {a e r s N : Rat} {k : Fin n} (hp : 0 < p k)
    (hr0 : 0 ≤ r) (hr1 : r < 1) (hs : r ≤ s * (1 - r)) (ht : ∀ j, 0 ≤ t j)
    (hx : ∀ j, j ≠ k → p j * x j ≤ p j * b j + qabs (p j) * t j)
    (h : a ≤ dot p x + r * sumN n (fun j => qabs (p j * x j)) + e)
    (hN : N = a - e - reachOfOthers p b t r k) : (N - s * qabs N) / p k ≤ x k := by
  subst hN
  have h1 := T4_term k hr0 hr1 hs ht hx h
  generalize (a - e - reachOfOthers p b t r k) - s * qabs (a - e - reachOfOthers p b t r k) = q at h1
  have e1 := mul_div_cancel_of_ne (y := q) (show p k ≠ 0 by grind)
  by_cases hc : q / p k ≤ x k
  · exact hc
  · have := Rat.mul_pos hp (show 0 < q / p k - x k by grind)
    grind

/-- **T4, `p k < 0`:** the same quotient is an upper bound. -/
theorem T4_upper {p b t x : Fin n → Rat} {a e r s N : Rat} {k : Fin n} (hp : p k < 0)
    (hr0 : 0 ≤ r) (hr1 : r < 1) (hs : r ≤ s * (1 - r)) (ht : ∀ j, 0 ≤ t j)
    (hx : ∀ j, j ≠ k → p j * x j ≤ p j * b j + qabs (p j) * t j)
    (h : a ≤ dot p x + r * sumN n (fun j => qabs (p j * x j)) + e)
    (hN : N = a - e - reachOfOthers p b t r k) : x k ≤ (N - s * qabs N) / p k := by
  subst hN
  have h1 := T4_term k hr0 hr1 hs ht hx h
  generalize (a - e - reachOfOthers p b t r k) - s * qabs (a - e - reachOfOthers p b t r k) = q at h1
  have e1 := mul_div_cancel_of_ne (y := q) (show p k ≠ 0 by grind)
  by_cases hc : x k ≤ q / p k
  · exact hc
  · have := Rat.mul_pos (show 0 < -(p k) by grind) (show 0 < x k - q / p k by grind)
    grind

/-- **A column given twice.** After the first of its two terms has moved the bound the second
reads, from `b` to `b'`, the second may take its own term out at `b'`, of the activity and of
the sizes alike, although both were summed at `b`: for a share `s ≤ 1` what is left over is not
below 0, so the reach of the others is not made smaller. (`p·b' ≤ p·b`: a tightened bound
lowers the largest activity.) -/
theorem T4_term_taken_out_at_the_new_bound {p b b' s : Rat} (hs0 : 0 ≤ s) (hs1 : s ≤ 1)
    (h : p * b' ≤ p * b) :
    0 ≤ (p * b + s * qabs (p * b)) - (p * b' + s * qabs (p * b')) := by
  have h1 := qabs_add_le (p * b) (p * b' - p * b)
  rw [show p * b + (p * b' - p * b) = p * b' by grind, qabs_of_nonpos (q := p * b' - p * b) (by grind)] at h1
  have h2 := Rat.mul_le_mul_of_nonneg_left h1 hs0
  have h3 := Rat.mul_nonneg (show 0 ≤ 1 - s by grind) (show 0 ≤ p * b - p * b' by grind)
  grind

/-! # T5. Stored coefficients -/

/-- **T5.** Coefficients stored within `w j` of the exact ones, values within `M j`: the stored
row holds with the constant lowered by `Σ_j w_j·M_j`. -/
theorem T5_stored_coefficients {p p' w M x : Fin n → Rat} {a : Rat} (hw : ∀ j, 0 ≤ w j)
    (hp : ∀ j, qabs (p j - p' j) ≤ w j) (hM : ∀ j, qabs (x j) ≤ M j) (h : a ≤ dot p x) :
    a - dot w M ≤ dot p' x := by
  have h1 := sumN_le n (fun j => p j * x j) (fun j => p' j * x j + w j * M j) (by
    intro j
    have h2 := (le_qabs ((p j - p' j) * x j)).1
    rw [qabs_mul] at h2
    have h3 := Rat.mul_le_mul_of_nonneg_left (hM j) (hw j)
    have h4 := Rat.mul_nonneg (show 0 ≤ w j - qabs (p j - p' j) by have := hp j; grind) (qabs_nonneg (x j))
    grind)
  rw [sumN_add] at h1
  unfold dot at h ⊢
  grind

/-- **T5, a relative error `ε`:** `ε·Σ|p'_j|·M_j`. -/
theorem T5_relative {p p' M x : Fin n → Rat} {a ε : Rat} (hε : 0 ≤ ε)
    (hp : ∀ j, qabs (p j - p' j) ≤ ε * qabs (p' j)) (hM : ∀ j, qabs (x j) ≤ M j) (h : a ≤ dot p x) :
    a - ε * weigh p' M ≤ dot p' x := by
  have h1 := T5_stored_coefficients (fun j => Rat.mul_nonneg hε (qabs_nonneg (p' j))) hp hM h
  have e : dot (fun j => ε * qabs (p' j)) M = ε * weigh p' M := by
    unfold dot weigh
    rw [← sumN_mul]
    congr 1; funext j; grind
  rw [e] at h1
  exact h1

/-- **REFUTED: a relaxation relative to the constant covers the rounding of the
coefficients.** The row `x − y ≥ 0`, stored as `x − (1 + 1e-16)·y ≥ 0`; the point (1e10, 1e10)
satisfies the first exactly and misses the second by 1e-6. The constant is 0 and its
relaxation `1e-9·(1 + 0)`. -/
theorem T5_the_constant_does_not_bound_it :
    (0 : Rat) ≤ dot (v2 1 (-1)) (v2 10000000000 10000000000) ∧
    qabs ((-1 : Rat) - (-(1 + 1/10000000000000000))) ≤ 1/10000000000000000 ∧
    ¬ ((0 : Rat) - 1/1000000000 * (1 + qabs 0) ≤
      dot (v2 1 (-(1 + 1/10000000000000000))) (v2 10000000000 10000000000)) := by
  refine ⟨?_, ?_, ?_⟩
  · rw [dot_two]; simp only [v2_0, v2_1]; grind
  · rw [qabs_of_nonneg (by grind)]; grind
  · rw [dot_two, qabs_of_nonneg (by grind)]; simp only [v2_0, v2_1]; grind

/-! # T6. The larger of two reserves -/

/-- **T6.** Two reserves, each at least twice its own part: the larger pays for both. -/
theorem T6_larger_pays_for_both {α β A B : Rat} (h1 : 2 * α ≤ A) (h2 : 2 * β ≤ B) :
    α + β ≤ max A B := by
  rcases (show A ≤ B ∨ B ≤ A by grind) with h | h
  · rw [show max A B = B by grind]; grind
  · rw [show max A B = A by grind]; grind

/-! # T7. The size of a column before its terms cancel -/

/-- `w_j = Σ_i |a_ij|·|y_i|`. -/
def size (A : Fin m → Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => sumN m (fun i => qabs (A i j) * qabs (y i))

/-- What is left of a column after its terms cancelled is not larger than its size. -/
theorem T7_size_ge (A : Fin m → Fin n → Rat) (y : Fin m → Rat) (j : Fin n) :
    qabs (agg A y j) ≤ size A y j := by
  have h := qabs_sumN_le m (fun i => A i j * y i)
  have e : (fun i => qabs (A i j * y i)) = (fun i => qabs (A i j) * qabs (y i)) := by
    funext i; exact qabs_mul _ _
  rw [e] at h
  exact h

/-- **T7.** The rule's part of the rows, weighed with the multipliers, by columns:
`Σ_i |y_i|·Σ_j |a_ij|·|x_j| = Σ_j w_j·|x_j|`. -/
theorem T7_rows_by_columns (A : Fin m → Fin n → Rat) (y : Fin m → Rat) (x : Fin n → Rat) :
    weigh y (fun i => sumN n (fun j => qabs (A i j) * qabs (x j))) =
      sumN n (fun j => size A y j * qabs (x j)) := by
  have h := sumN_exchange m n (fun i j => qabs (A i j)) (fun i => qabs (y i)) (fun j => qabs (x j))
  unfold weigh size
  exact h

/-- **T7, the split.** `W·|x_j|` with `W ≤ r·|p_j| + h`: the part `r·|p_j·x_j|` of a row `p`, and
`h·M_j` for `|x_j| ≤ M_j`, which no number of the row `p` shows. With `W = r·w_j` that is
`h = r·(w_j − |p_j|)`: 0 where nothing cancels. -/
theorem T7_split {p v M W r h : Rat} (hh : 0 ≤ h) (hM : qabs v ≤ M) (hW : W ≤ r * qabs p + h) :
    W * qabs v ≤ r * qabs (p * v) + h * M := by
  have h1 := Rat.mul_le_mul_of_nonneg_right hW (qabs_nonneg v)
  have h2 := Rat.mul_le_mul_of_nonneg_left hM hh
  rw [qabs_mul]
  grind

/-- **REFUTED: the part of the summed row's own terms is enough.** The rows
`z − w − 0.002x ≥ −0.001` and `w − z − 0.002x ≥ −0.001`, `r = 2e-12`, at `x = 0.501`,
`z = w = 1e6`: each row is missed by 2e-6 and held within `r·Σ|a_ij·x_j|`, about 4e-6. In the sum
`−0.004x ≥ −0.002` z and w are gone; it is missed by 4e-6, and `r·Σ|p_j·x_j|` is 4e-15. -/
theorem T7_the_terms_after_cancelling_are_not_enough :
    RowsWithin (r2 (v3 (-2/1000) 1 (-1)) (v3 (-2/1000) (-1) 1)) (o2 (some (-1/1000)) (some (-1/1000)))
      (o2 none none)
      (fun i => 2/1000000000000 * sumN 3 (fun j => qabs (r2 (v3 (-2/1000) 1 (-1)) (v3 (-2/1000) (-1) 1) i j) *
        qabs (v3 (501/1000) 1000000 1000000 j)))
      (v3 (501/1000) 1000000 1000000) ∧
    agg (r2 (v3 (-2/1000) 1 (-1)) (v3 (-2/1000) (-1) 1)) (v2 1 1) = v3 (-4/1000) 0 0 ∧
    rho (v2 1 1) (o2 (some (-1/1000)) (some (-1/1000))) (o2 none none) = some (-2/1000) ∧
    ¬ ((-2/1000 : Rat) - 2/1000000000000 * sumN 3 (fun j => qabs (v3 (-4/1000) 0 0 j * v3 (501/1000) 1000000 1000000 j)) ≤
      dot (v3 (-4/1000) 0 0) (v3 (501/1000) 1000000 1000000)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro i
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => by simp at hu⟩
      simp only [o2_0, Option.some.injEq] at hl
      rw [dot_three]
      show l - 2/1000000000000 * sumN 3 (fun j => qabs (r2 (v3 (-2/1000) 1 (-1)) (v3 (-2/1000) (-1) 1) 0 j) *
        qabs (v3 (501/1000) 1000000 1000000 j)) ≤ _
      rw [sumN_three]
      simp only [r2_0, v3_0, v3_1, v3_2]
      rw [qabs_of_nonpos (q := -2/1000) (by grind), qabs_of_nonneg (q := 501/1000) (by grind),
        qabs_of_nonneg (q := 1) (by grind), qabs_of_nonneg (q := 1000000) (by grind),
        qabs_of_nonpos (q := -1) (by grind)]
      grind
    · refine ⟨fun l hl => ?_, fun u hu => by simp at hu⟩
      simp only [o2_1, Option.some.injEq] at hl
      rw [dot_three]
      show l - 2/1000000000000 * sumN 3 (fun j => qabs (r2 (v3 (-2/1000) 1 (-1)) (v3 (-2/1000) (-1) 1) 1 j) *
        qabs (v3 (501/1000) 1000000 1000000 j)) ≤ _
      rw [sumN_three]
      simp only [r2_1, v3_0, v3_1, v3_2]
      rw [qabs_of_nonpos (q := -2/1000) (by grind), qabs_of_nonneg (q := 501/1000) (by grind),
        qabs_of_nonneg (q := 1) (by grind), qabs_of_nonneg (q := 1000000) (by grind),
        qabs_of_nonpos (q := -1) (by grind)]
      grind
  · funext j
    rw [agg_two]
    rcases fin3 j with rfl | rfl | rfl <;> simp only [r2_0, r2_1, v2_0, v2_1, v3_0, v3_1, v3_2] <;> grind
  · exact optSum_two' (term_pos _ _ (by simp only [v2_0]; grind)) (term_pos _ _ (by simp only [v2_1]; grind))
      (by simp only [v2_0, v2_1]; grind)
  · rw [dot_three, sumN_three]
    simp only [v3_0, v3_1, v3_2]
    rw [qabs_of_nonpos (q := -4/1000 * (501/1000)) (by grind), qabs_of_nonneg (q := 0 * 1000000) (by grind)]
    grind

/-! # T8. From the rows to the stored row, and its use -/

/-- What row `i` may be missed by at `x`: a part `d i` that does not depend on the point, and a
share `s i` of the size of its terms there. The incumbent rule: `d i = τ·u_i`, `s i = r`. A row
of whole numbers (T9): `d i` the number of `T9_lower`, `s i = 0`. -/
def missOfRow (A : Fin m → Fin n → Rat) (d s : Fin m → Rat) (x : Fin n → Rat) : Fin m → Rat :=
  fun i => d i + s i * sumN n (fun j => qabs (A i j) * qabs (x j))

/-- `W_j = Σ_i |a_ij|·s_i·|y_i|`: the shares of the rows, by columns. -/
def share (A : Fin m → Fin n → Rat) (y s : Fin m → Rat) : Fin n → Rat := size A (fun i => s i * y i)

/-- With one share for all rows it is `r·w_j`. -/
theorem T8_one_share (A : Fin m → Fin n → Rat) (y : Fin m → Rat) {r : Rat} (hr : 0 ≤ r) (j : Fin n) :
    share A y (fun _ => r) j = r * size A y j := by
  unfold share size
  rw [← sumN_mul]
  congr 1; funext i
  rw [qabs_mul, qabs_of_nonneg hr]
  grind

/-- A row without a share (`s i = 0`) adds nothing to `W`; the others add no more than `r·|y_i|·|a_ij|`. -/
theorem T8_share_le {A : Fin m → Fin n → Rat} {y s : Fin m → Rat} {r : Rat} (hs : ∀ i, 0 ≤ s i ∧ s i ≤ r)
    (j : Fin n) : share A y s j ≤ r * size A y j := by
  unfold share size
  rw [← sumN_mul]
  apply sumN_le
  intro i
  rw [qabs_mul, qabs_of_nonneg (hs i).1]
  have := Rat.mul_le_mul_of_nonneg_right (hs i).2 (Rat.mul_nonneg (qabs_nonneg (A i j)) (qabs_nonneg (y i)))
  grind

/-- **T8, the rows at an admitted point, by columns.** -/
theorem T8_rows {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {y d s : Fin m → Rat}
    {ρ : Rat} {x : Fin n → Rat} (hs : ∀ i, 0 ≤ s i) (h : rho y rl ru = some ρ)
    (hx : RowsLean y A rl ru (missOfRow A d s x) x) :
    ρ - weigh y d ≤ sumN n (fun j => agg A y j * x j + share A y s j * qabs (x j)) := by
  have h1 := T1_sum_of_rows h hx
  have h2 := T7_rows_by_columns A (fun i => s i * y i) x
  have e : weigh y (missOfRow A d s x) =
      weigh y d + weigh (fun i => s i * y i) (fun i => sumN n (fun j => qabs (A i j) * qabs (x j))) := by
    unfold weigh missOfRow
    rw [← sumN_add]
    congr 1; funext i
    rw [qabs_mul, qabs_of_nonneg (hs i)]
    grind
  rw [e, h2] at h1
  rw [sumN_add]
  unfold dot at h1
  unfold share
  grind

/-- **T8, the stored row.** `q` are the stored coefficients, `r'` the share the stored row is
read with, and `g j` pays for column `j`: `p_j·x_j + W_j·|x_j| ≤ q_j·x_j + r'·|q_j·x_j| + g_j`. Then
the stored row with the constant `ρ − Σ|y_i|·d_i − Σ g_j` holds at every admitted point the way
T3 and T4 read a row, with no tolerance of its own (`e = 0`). -/
theorem T8_stored_row {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {y d s : Fin m → Rat}
    {ρ r' : Rat} {x q g : Fin n → Rat} (hs : ∀ i, 0 ≤ s i) (h : rho y rl ru = some ρ)
    (hx : RowsLean y A rl ru (missOfRow A d s x) x)
    (hg : ∀ j, agg A y j * x j + share A y s j * qabs (x j) ≤ q j * x j + r' * qabs (q j * x j) + g j) :
    ρ - weigh y d - sumN n g ≤ dot q x + r' * sumN n (fun j => qabs (q j * x j)) := by
  have h1 := T8_rows hs h hx
  have h2 := sumN_le n _ _ hg
  have e : sumN n (fun j => q j * x j + r' * qabs (q j * x j) + g j) =
      sumN n (fun j => q j * x j) + r' * sumN n (fun j => qabs (q j * x j)) + sumN n g := by
    rw [sumN_add, sumN_add, sumN_mul]
  rw [e] at h2
  have h3 := Rat.le_trans h1 h2
  unfold dot
  generalize sumN n (fun j => q j * x j) = s1 at h3 ⊢
  generalize sumN n (fun j => qabs (q j * x j)) = s2 at h3 ⊢
  grind

/-- **T8, a kept column:** stored within `ε·|q|`, `|v| ≤ M`, the rows' share `W ≤ r·|p| + h`. The
rounding of the coefficient is a share of the term like the rule's own, `r' = r + ε + r·ε`,
and asks for no bound of the column; `h·M` is the part of the rows the cancelling hides, and
`h` is 0 where nothing cancels. -/
theorem T8_kept {p q v M W h ε r : Rat} (hr : 0 ≤ r) (hh : 0 ≤ h) (hM : qabs v ≤ M)
    (hW : W ≤ r * qabs p + h) (hq : qabs (p - q) ≤ ε * qabs q) :
    p * v + W * qabs v ≤ q * v + (r + ε + r * ε) * qabs (q * v) + h * M := by
  have h1 := T7_split hh hM hW
  have h3 := (le_qabs ((p - q) * v)).1
  have h4 := qabs_mul (p - q) v
  have h5 := Rat.mul_nonneg (show 0 ≤ ε * qabs q - qabs (p - q) by grind) (qabs_nonneg v)
  have h6 := qabs_mul q v
  have h7 : qabs ((p - q) * v) ≤ ε * qabs (q * v) := by
    rw [h4, h6]
    have h10 : (ε * qabs q - qabs (p - q)) * qabs v = ε * (qabs q * qabs v) - qabs (p - q) * qabs v := by grind
    rw [h10] at h5
    grind
  have h8 := qabs_add_le (q * v) ((p - q) * v)
  rw [show q * v + (p - q) * v = p * v by grind] at h8
  have h9 := Rat.mul_le_mul_of_nonneg_left (show qabs (p * v) ≤ qabs (q * v) + ε * qabs (q * v) by grind) hr
  grind

/-- **T8, a dropped column** (`q = 0`): the largest value its term takes, `p·b` at the bound of
its sign, its share there, the column's room `w`, and the cancelled part. Only the bound that
is read has to exist for the first three. -/
theorem T8_dropped {p v b w M W h r r' : Rat} (hr0 : 0 ≤ r) (hr1 : r ≤ 1) (hh : 0 ≤ h) (hw : 0 ≤ w)
    (hM : qabs v ≤ M) (hW : W ≤ r * qabs p + h) (hb : p * v ≤ p * b + qabs p * w) :
    p * v + W * qabs v ≤
      0 * v + r' * qabs (0 * v) + ((p * b + r * qabs (p * b) + (1 + r) * (qabs p * w)) + h * M) := by
  have h1 := T7_split hh hM hW
  have h2 := T3_term hr0 hr1 (Rat.mul_nonneg (qabs_nonneg p) hw) hb
  rw [show (0 : Rat) * v = 0 by grind, qabs_of_nonneg (q := 0) (by grind)]
  grind

/-- **T8, a closed box.** The stored constant `C` is at most `ρ − Σ|y_i|·d_i − Σ g_j + e`; the
largest activity of the stored row over the node's box, its share `r'·Σ|q_j·b_j|`, the
columns' room and `e` stay below `C`: the box holds no admitted point. `e` is the tolerance the
propagator gives any row in the row's own unit; a sum of rows has none of its own, so it is
there to pay for a part of `g` that the constant leaves out. -/
theorem T8_closed_box_holds_no_admitted_point {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat}
    {y d s : Fin m → Rat} {ρ r' C e : Rat} {q g b t : Fin n → Rat} (hr0 : 0 ≤ r') (hr1 : r' ≤ 1)
    (hs : ∀ i, 0 ≤ s i) (ht : ∀ j, 0 ≤ t j) (h : rho y rl ru = some ρ)
    (hC : C ≤ ρ - weigh y d - sumN n g + e)
    (hlt : dot q b + r' * sumN n (fun j => qabs (q j * b j)) + (1 + r') * weigh q t + e < C) :
    ∀ x, RowsLean y A rl ru (missOfRow A d s x) x → ReadsWithin q b t x →
      (∀ j, agg A y j * x j + share A y s j * qabs (x j) ≤ q j * x j + r' * qabs (q j * x j) + g j) →
      False := by
  intro x hx hb hg
  have h1 := T8_stored_row hs h hx hg
  have h2 := T3_closes (e := e) hr0 hr1 ht hb (show C ≤ _ by grind)
  grind

/-- **T8, a bound.** The bound the stored row gives column `k` over the node's box holds at
every admitted point of the box, for either sign of `q k`. -/
theorem T8_bound_keeps_every_admitted_point {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat}
    {y d s : Fin m → Rat} {ρ r' σ C e N : Rat} {q g b t x : Fin n → Rat} (k : Fin n) (hr0 : 0 ≤ r')
    (hr1 : r' < 1) (hσ : r' ≤ σ * (1 - r')) (hs : ∀ i, 0 ≤ s i) (ht : ∀ j, 0 ≤ t j)
    (h : rho y rl ru = some ρ) (hC : C ≤ ρ - weigh y d - sumN n g + e)
    (hx : RowsLean y A rl ru (missOfRow A d s x) x)
    (hb : ∀ j, j ≠ k → q j * x j ≤ q j * b j + qabs (q j) * t j)
    (hg : ∀ j, agg A y j * x j + share A y s j * qabs (x j) ≤ q j * x j + r' * qabs (q j * x j) + g j)
    (hN : N = C - e - reachOfOthers q b t r' k) :
    (0 < q k → (N - σ * qabs N) / q k ≤ x k) ∧ (q k < 0 → x k ≤ (N - σ * qabs N) / q k) := by
  have h1 := T8_stored_row hs h hx hg
  have h2 : C ≤ dot q x + r' * sumN n (fun j => qabs (q j * x j)) + e := by grind
  exact ⟨fun hp => T4_lower hp hr0 hr1 hσ ht hb h2 hN, fun hp => T4_upper hp hr0 hr1 hσ ht hb h2 hN⟩

/-- **T8, the numbers of the code.** `r = 625·2⁻⁴⁸` is `roundoff`. The rows' share is at most `2r`
(the rule's `r` and the roundings of its sums, at most `r` more), a stored coefficient is within
`2⁻⁵²` of itself, so the stored row's share is `r' = 2r + 2⁻⁵² + 2r·2⁻⁵²`, and a column's room has
`r·|b|`. The factors of `LinearPropagator`, `3r + g` for the sizes, `1 + 3r + g` for the
tolerance and `2r + g` for the widening, `g ≥ 4·2⁻⁵³` its allowance for the sums of the row it
reads, cover them. -/
theorem T8_the_factors_of_the_code {r ε g r' : Rat} (hr : r = 625 / 281474976710656)
    (hε : ε = 1 / 4503599627370496) (hg : 4 / 9007199254740992 ≤ g)
    (hr' : r' = 2 * r + ε + 2 * r * ε) :
    r' + r + r' * r ≤ 3 * r + g ∧ 1 + r' ≤ 1 + 3 * r + g ∧ r' ≤ (2 * r + g) * (1 - r') := by
  subst hr hε
  have e : r' = 2 * (625 / 281474976710656) + 1 / 4503599627370496 +
      2 * (625 / 281474976710656) * (1 / 4503599627370496) := hr'
  refine ⟨?_, ?_, ?_⟩
  · subst e; grind
  · subst e; grind
  · have h1 := Rat.mul_nonneg (show 0 ≤ g - 4 / 9007199254740992 by grind) (show 0 ≤ 1 - r' by subst e; grind)
    subst e
    grind

/-! # T9. A row of whole numbers at a whole point

The row's coefficients are whole multiples of one number `g > 0` and its columns are integer:
its activity is a multiple of `g` (`IntegerRows.lean`, `R1_multiple`), and of the multiples of
`g` the tolerance `e` lets in, the one farthest outside the bound says by how much the row can
be missed. That is often nothing, whatever `e` is. -/

/-- The activity is `g·N` with a whole `N`. -/
theorem T9_activity {a x : Fin n → Rat} {g : Rat} {k X : Fin n → Int} (ha : ∀ j, a j = g * (k j : Rat))
    (hx : ∀ j, x j = (X j : Rat)) : ∃ N : Int, dot a x = g * (N : Rat) := by
  have aux : ∀ (n : Nat) (f : Fin n → Int), ∃ N : Int, sumN n (fun j => ((f j : Int) : Rat)) = (N : Rat) := by
    intro n
    induction n with
    | zero => intro f; exact ⟨0, rfl⟩
    | succ n ih =>
      intro f
      obtain ⟨N, hN⟩ := ih (fun j => f j.castSucc)
      refine ⟨N + f (Fin.last n), ?_⟩
      simp only [sumN]
      rw [hN, Rat.intCast_add]
  obtain ⟨N, hN⟩ := aux n (fun j => k j * X j)
  refine ⟨N, ?_⟩
  unfold dot
  rw [← hN, ← sumN_mul]
  congr 1; funext j
  rw [ha j, hx j, Rat.intCast_mul]
  grind

/-- **T9, the lower side.** `c` is a whole number with `g·(c − 1) < l − e` (the code's:
`⌈(l − e)/g⌉` or less). A multiple of `g` that is at least `l − e` is at least `g·c`, so it
misses `l` by `l − g·c` at most, and not at all when `l ≤ g·c`. -/
theorem T9_lower {g l e : Rat} {c N : Int} (hg : 0 < g) (hc : g * ((c : Rat) - 1) < l - e)
    (h : l - e ≤ g * (N : Rat)) : l - max 0 (l - g * (c : Rat)) ≤ g * (N : Rat) := by
  have h1 : c ≤ N := by
    apply Classical.byContradiction
    intro hn
    have h2 : N ≤ c - 1 := by omega
    have h3 : (N : Rat) ≤ ((c - 1 : Int) : Rat) := Rat.intCast_le_intCast.mpr h2
    have h4 := Rat.mul_le_mul_of_nonneg_left h3 (Rat.le_of_lt hg)
    rw [Rat.intCast_sub, show ((1 : Int) : Rat) = 1 from rfl] at h4
    grind
  have h5 := Rat.mul_le_mul_of_nonneg_left (Rat.intCast_le_intCast.mpr h1) (Rat.le_of_lt hg)
  grind

/-- **T9, the upper side**, the mirror. -/
theorem T9_upper {g u e : Rat} {c N : Int} (hg : 0 < g) (hc : u + e < g * ((c : Rat) + 1))
    (h : g * (N : Rat) ≤ u + e) : g * (N : Rat) ≤ u + max 0 (g * (c : Rat) - u) := by
  have h1 : N ≤ c := by
    apply Classical.byContradiction
    intro hn
    have h2 : c + 1 ≤ N := by omega
    have h3 : ((c + 1 : Int) : Rat) ≤ (N : Rat) := Rat.intCast_le_intCast.mpr h2
    have h4 := Rat.mul_le_mul_of_nonneg_left h3 (Rat.le_of_lt hg)
    rw [Rat.intCast_add, show ((1 : Int) : Rat) = 1 from rfl] at h4
    grind
  have h5 := Rat.mul_le_mul_of_nonneg_left (Rat.intCast_le_intCast.mpr h1) (Rat.le_of_lt hg)
  grind

/-- **T9, never more than the tolerance:** with the ceiling itself, `l − e ≤ g·c`, the number is
at most `e`. -/
theorem T9_at_most_the_tolerance {g l e : Rat} {c : Int} (he : 0 ≤ e) (hc : l - e ≤ g * (c : Rat)) :
    max 0 (l - g * (c : Rat)) ≤ e := by grind

/-- **REFUTED: a row of whole numbers needs no tolerance at a whole point.** `x ≥ 3.00000005`
at `x = 3`: within 1e-7, and missed by 5e-8. The number of `T9_lower` is that 5e-8 (`c = 3`). -/
theorem T9_a_whole_row_can_be_missed :
    (300000005/100000000 : Rat) - 1/10000000 ≤ 1 * ((3 : Int) : Rat) ∧
    ¬ ((300000005/100000000 : Rat) ≤ 1 * ((3 : Int) : Rat)) ∧
    (1 : Rat) * (((3 : Int) : Rat) - 1) < 300000005/100000000 - 1/10000000 ∧
    max 0 ((300000005/100000000 : Rat) - 1 * ((3 : Int) : Rat)) = 5/100000000 := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> decide +kernel

/-- **REFUTED: the same with a continuous column beside whole ones.** `x + 0.0000001·v ≥ 3` at
`x = 3`, `v = −1/2`: the activity is no multiple of 1, and the row is missed by 5e-8 although
`g·⌈(3 − 1e-7)/g⌉ = 3` promises 0. (A coefficient that is a multiple of `g` only nearly:
`IntegerRows.lean`, `R7a_near_integral_coefficient`.) -/
theorem T9_every_column_has_to_be_whole :
    dot (v2 1 (1/10000000)) (v2 3 (-1/2)) = 3 - 5/100000000 ∧
    (3 : Rat) - 1/10000000 ≤ dot (v2 1 (1/10000000)) (v2 3 (-1/2)) ∧
    (1 : Rat) * (((3 : Int) : Rat) - 1) < 3 - 1/10000000 ∧ max 0 ((3 : Rat) - 1 * ((3 : Int) : Rat)) = 0 := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · rw [dot_two]; simp only [v2_0, v2_1]; grind
  · rw [dot_two]; simp only [v2_0, v2_1]; grind
  · decide +kernel
  · decide +kernel

/-- **T9 in the sum.** Row `i` has a positive multiplier, whole columns and the step `g`: at an
admitted point it leans within `max 0 (l − g·c)`, which is what `missOfRow` takes as `d i` with
`s i = 0`. -/
theorem T9_row_lower {a x : Fin n → Rat} {g l e : Rat} {k X : Fin n → Int} {c : Int} (hg : 0 < g)
    (ha : ∀ j, a j = g * (k j : Rat)) (hx : ∀ j, x j = (X j : Rat))
    (hc : g * ((c : Rat) - 1) < l - e) (h : l - e ≤ dot a x) :
    l - (max 0 (l - g * (c : Rat)) + 0 * sumN n (fun j => qabs (a j) * qabs (x j))) ≤ dot a x := by
  obtain ⟨N, hN⟩ := T9_activity ha hx
  rw [hN] at h ⊢
  have := T9_lower hg hc h
  grind

/-- **T9 in the sum**, a negative multiplier. -/
theorem T9_row_upper {a x : Fin n → Rat} {g u e : Rat} {k X : Fin n → Int} {c : Int} (hg : 0 < g)
    (ha : ∀ j, a j = g * (k j : Rat)) (hx : ∀ j, x j = (X j : Rat))
    (hc : u + e < g * ((c : Rat) + 1)) (h : dot a x ≤ u + e) :
    dot a x ≤ u + (max 0 (g * (c : Rat) - u) + 0 * sumN n (fun j => qabs (a j) * qabs (x j))) := by
  obtain ⟨N, hN⟩ := T9_activity ha hx
  rw [hN] at h ⊢
  have := T9_upper hg hc h
  grind

/-! # T10. A row that can do nothing

One term `p·x` over the bounds `l`, `u` of its column, `R` the largest activity of the other
terms, `U` that of the row, `b` the row's constant, `e ≥ 0` the allowance: the row closes the box
when `U < b − e`, and gives the column a bound `v` with `p·v ≤ b − e − R` (at most the quotient of
T4, whose numerator is only lowered by its widening, and rounded outward). Nothing of `e` has to
be known to see that neither does anything. -/

/-- **T10, the box:** a row whose largest activity reaches its constant closes nothing. -/
theorem T10_closes_nothing {U b e : Rat} (he : 0 ≤ e) (h : b ≤ U) : ¬ U < b - e := by grind

/-- **T10, `p > 0`,** `U = R + p·u`: when the term falls by no more than `U − b` from `u` to `l`, no
lower bound the row gives is better than `l`. -/
theorem T10_lower_is_no_better {p l u R b e v : Rat} (hp : 0 < p) (he : 0 ≤ e)
    (hv : p * v ≤ b - e - R) (h : p * (u - l) ≤ R + p * u - b) : v ≤ l := by
  by_cases hc : v ≤ l
  · exact hc
  · have := Rat.mul_pos hp (show 0 < v - l by grind)
    grind

/-- **T10, `p < 0`,** `U = R + p·l`: the same for an upper bound. -/
theorem T10_upper_is_no_better {p l u R b e v : Rat} (hp : p < 0) (he : 0 ≤ e)
    (hv : p * v ≤ b - e - R) (h : -p * (u - l) ≤ R + p * l - b) : u ≤ v := by
  by_cases hc : u ≤ v
  · exact hc
  · have := Rat.mul_pos (show 0 < -p by grind) (show 0 < u - v by grind)
    grind

/-- **REFUTED: a row that reaches its constant can be left.** `x + y ≥ 3/2` over the unit square:
`U = 2` is above the constant by 1/2, and the row gives `x ≥ 1/2`. -/
theorem T10_reaching_the_constant_is_not_enough :
    ¬ ∀ p l u R b v : Rat, 0 < p → l ≤ u → b ≤ R + p * u → p * v ≤ b - R → v ≤ l := by
  intro h
  exact absurd (h 1 0 1 1 (3 / 2) (1 / 2) (by grind) (by grind) (by grind) (by grind)) (by grind)

#print axioms T1_sum_of_rows
#print axioms T1_attained
#print axioms T1_one_tolerance_is_not_enough
#print axioms T2_closes
#print axioms T2_the_room_is_needed
#print axioms T3_propagators_allowance
#print axioms T4_lower
#print axioms T4_upper
#print axioms T4_term_taken_out_at_the_new_bound
#print axioms T5_relative
#print axioms T5_the_constant_does_not_bound_it
#print axioms T6_larger_pays_for_both
#print axioms T7_the_terms_after_cancelling_are_not_enough
#print axioms T8_kept
#print axioms T8_dropped
#print axioms T8_closed_box_holds_no_admitted_point
#print axioms T8_bound_keeps_every_admitted_point
#print axioms T8_the_factors_of_the_code
#print axioms T9_row_lower
#print axioms T9_row_upper
#print axioms T9_a_whole_row_can_be_missed
#print axioms T9_every_column_has_to_be_whole
#print axioms T10_closes_nothing
#print axioms T10_lower_is_no_better
#print axioms T10_upper_is_no_better
#print axioms T10_reaching_the_constant_is_not_enough

end RowTolerance
