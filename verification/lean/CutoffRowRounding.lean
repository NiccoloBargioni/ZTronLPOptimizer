/-
  CutoffRowRounding.lean: what a row of the cutoff may drop, and at what price, in a column that
  has no bound of its own (SPECIFICATION-v0.2.md §8.9; `DualProofRow.fromCutoff`, the repair of
  finding A of the reviews of group TRE-03). Exact `Rat`, core Lean only (no import).

  The setting. The program is `min cᵀx + c0`, `rl ≤ A·x ≤ ru`, `xl ≤ x ≤ xu`, a missing bound is
  `none`. For ANY multipliers `y` whose constant `ρ = c0 + Σ (y⁺·rl − y⁻·ru)` exists and
  `d = c − Aᵀy`, `ρ + d·x ≤ f x` at every point of the rows (`R6_weak_duality` of
  DualProofs.lean, copied here). The search reads it as `d·x ≤ U − ρ` at its cutoff U.
  A basic column has `d_j = 0`; in doubles it has 1e-17, and where that leans on a bound the
  column has not, the row has no least value over any box and proves nothing. The questions are
  which bound may be read there and what is to be paid.

  `Leasts P lo hi g`: `g k` is the least value of `c_k·x_k` on the box `lo ≤ x ≤ hi`, for every k
  (so no cost leans on a missing side). `floorOf P g = c0 + Σ g`, the least value of the
  objective there. The box is any box the point lies in: the column bounds with their room for
  the tolerance, and for a missing one a bound the rows imply.

  * K1, a bound the ROWS imply: dropped and paid for there, the row holds at every feasible
    point, whatever the cutoff (`K1_implied`). With a bound of a NODE it does not
    (`K1_a_bound_of_a_node_is_not_one`).
  * K2, a bound the CUTOFF implies: `c_j·x_j ≤ U − c0 − Σ_{k≠j} g_k` at every point worth at most U
    (`K2_term`), so `x_j` is bounded above where `c_j > 0` (`K2_upper`), below where `c_j < 0`
    (`K2_lower`), and one term paid for at that bound leaves a row that holds at every point worth
    at most U (`K2_drop_one`).
    REFUTED: "a column of cost 0 has a bound" (`K2_cost_zero_gets_nothing`: no payment at all
    makes the row without the term valid) and "one cost that leans on a missing side does not
    matter" (`K2_needs_every_least_value`).
  * K3, all columns at once: the terms share ONE amount `f x − floorOf`, so what is paid is the
    largest ratio `W_j/|c_j|` times that amount and not the sum of the ratios
    (`K3_one`, `K3_share`).
  * K4, the row as it is stored: `C + d'·x ≤ (1 + Θ)·f x` with
    `C = ρ − a − Σ W_j·|e_j| + Θ·floorOf` (`K4_stored_row`), no cutoff in it; read at ANY U it is
    `d'·x ≤ (1 + Θ)·U − C` at every point worth at most U (`K4_read_at_any_cutoff`), and the
    constants of the code, rounded to the safe side, are weaker (`K4_safe_side`).
    REFUTED: "the payment may be fixed at the cutoff of the day the row is made"
    (`K4_a_payment_of_an_older_cutoff_cuts_a_point`: at a larger U it cuts off a point).
  * K5, the objective as it is computed: where the computed value is at most U and the exact one
    lies above it by at most `ε·(|c0| + Σ|c_j·x_j|)`, `(1 − ε)·(f x − floorOf) ≤ U − floorOf + ε·M` with
    `M = |c0| + Σ|g_j|` (`K5_rounded_objective`): a second-order term for a payment that is
    itself Θ times this.

  How the code uses it. `lo`, `hi`: the column's own bound with the room `τ + r·|bound|` the
  incumbent rule gives it, else the implied one. `W_j`: what the cancelling of the column's terms
  can cost per unit of `|x_j|` (T8 of RowTolerance.lean), and `|d_j|` where the term leaves. `Θ`:
  `cutoffShare`, twice the largest `W_j/|c_j|` (K4 holds for any larger Θ), for K5 and for the
  roundings. `C`: `constant − allowance`.

  NOT proved: anything about doubles; that `impliedColumnBounds` returns implied bounds (the
  hypothesis `Implied`); that a term that leaves was a rounding error and not a coefficient (the
  row is valid either way, and only weaker for it).

  Compile with the 4.36.0 binary by its full path.
-/

namespace CutoffRowRounding

/-! # 0. Copied from DualProofs.lean and RowTolerance.lean -/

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

/-- Every `j : Fin (n+1)` is a `castSucc` or the last index. -/
theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

/-- Local `if` reduction lemmas (core's `if_pos`/`if_neg` are deprecated in this version). -/
theorem ite_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem ite_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬ c) :
    (if c then a else b) = b := by simp [h]

theorem mul_div_cancel_of_ne {a y : Rat} (ha : a ≠ 0) : a * (y / a) = y := by
  grind

/-- A quotient bound: `a·w ≤ q` with `a > 0` gives `w ≤ q / a`. -/
theorem le_div_of_mul_le {a w q : Rat} (ha : 0 < a) (h : a * w ≤ q) : w ≤ q / a := by
  have e := mul_div_cancel_of_ne (y := q) (show a ≠ 0 by grind)
  by_cases hw : w ≤ q / a
  · exact hw
  · have := Rat.mul_pos ha (show 0 < w - q / a by grind)
    grind

/-- A linear program `min cᵀx + c0`, `xl ≤ x ≤ xu`, `rl ≤ A·x ≤ ru`. -/
structure LP (m n : Nat) where
  c : Fin n → Rat
  c0 : Rat
  A : Fin m → Fin n → Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat

variable {m n : Nat}

/-- The objective `cᵀx + c0`. -/
def obj (P : LP m n) (x : Fin n → Rat) : Rat := dot P.c x + P.c0

/-- Reduced costs `d y j = c_j − Σ_i A_ij · y_i`. -/
def d (P : LP m n) (y : Fin m → Rat) (j : Fin n) : Rat :=
  P.c j - sumN m (fun i => P.A i j * y i)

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

/-- A present term never exceeds `t · s` for `s` within the present bounds. -/
theorem term_le {t s v : Rat} {lo hi : Option Rat} (h : term t lo hi = some v)
    (hlo : ∀ l, lo = some l → l ≤ s) (hhi : ∀ u, hi = some u → s ≤ u) : v ≤ t * s := by
  unfold term at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases hl : lo with
    | none => rw [hl] at h; cases h
    | some l =>
      rw [hl] at h
      have hv : t * l = v := Option.some.inj h
      rw [← hv]
      exact Rat.mul_le_mul_of_nonneg_left (hlo l hl) (by grind)
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases hu : hi with
      | none => rw [hu] at h; cases h
      | some u =>
        rw [hu] at h
        have hv : t * u = v := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hhi u hu) (show 0 ≤ -t by grind)
        rw [← hv]
        grind
    · rw [ite_neg h2] at h
      have hv : (0 : Rat) = v := Option.some.inj h
      have : t = 0 := by grind
      rw [← hv, this]; grind

/-- For every `y` and every `x`, `cᵀx = Σ_i y_i·(A·x)_i + Σ_j d_j(y)·x_j`. -/
theorem gap_identity (P : LP m n) (y : Fin m → Rat) (x : Fin n → Rat) :
    dot P.c x = sumN m (fun i => y i * dot (P.A i) x) + sumN n (fun j => d P y j * x j) := by
  have ex := sumN_exchange m n P.A y x
  have e : (fun j => d P y j * x j) =
      (fun j => P.c j * x j + (-1) * (sumN m (fun i => P.A i j * y i) * x j)) := by
    funext j; unfold d; grind
  rw [e, sumN_add, sumN_mul]
  unfold dot
  rw [ex]
  grind

/-- One row `lo ≤ a·x ≤ hi` holds at `x` (a missing bound asks for nothing). -/
def RowHolds (a : Fin n → Rat) (lo hi : Option Rat) (x : Fin n → Rat) : Prop :=
  (∀ l, lo = some l → l ≤ dot a x) ∧ (∀ u, hi = some u → dot a x ≤ u)

/-- Every row holds at `x`. The box and integrality are NOT part of it. -/
def RowsHold (A : Fin m → Fin n → Rat) (rl ru : Fin m → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ i, RowHolds (A i) (rl i) (ru i) x

/-- `x` lies in the box `lo ≤ x ≤ hi`. -/
def InBox (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- `ρ = c0 + Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)`; `none` as soon as a multiplier leans on a missing
bound. No bound of a column is in it. -/
def rhoC (P : LP m n) (y : Fin m → Rat) : Option Rat :=
  optAdd (some P.c0) (optSum m (fun i => term (y i) (P.rl i) (P.ru i)))

/-- Weak duality without the box (`R6_weak_duality` of DualProofs.lean): for ANY `y` whose `ρ`
exists, `ρ + d·x ≤ f x` at every `x` that satisfies the rows. -/
theorem R6_weak_duality {P : LP m n} {y : Fin m → Rat} {ρ : Rat} {x : Fin n → Rat}
    (h : rhoC P y = some ρ) (hx : RowsHold P.A P.rl P.ru x) : ρ + dot (d P y) x ≤ obj P x := by
  obtain ⟨a, b, ha, hb, hs⟩ := optAdd_eq_some.mp h
  have ha' := Option.some.inj ha
  obtain ⟨g, hg, rfl⟩ := optSum_some hb
  have h1 := sumN_le m _ _ (fun i => term_le (hg i) (hx i).1 (hx i).2)
  have h2 := gap_identity P y x
  unfold obj
  rw [h2, hs, ← ha']
  unfold dot at h1 ⊢
  grind

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind
theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; rw [ite_neg (by grind)]
theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · rw [ite_pos h1]
  · rw [ite_neg h1]; grind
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

/-- `p` without the columns of `S`. -/
def dropped (S : Fin n → Bool) (p : Fin n → Rat) : Fin n → Rat :=
  fun j => if S j then 0 else p j

/-! ### Small concrete data -/

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j = 0 then a else b
def o2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j = 0 then a else b
theorem fin1 (j : Fin 1) : j = 0 := by omega
theorem fin2 (j : Fin 2) : j = 0 ∨ j = 1 := by omega
@[simp] theorem v2_0 (a b : Rat) : v2 a b 0 = a := rfl
@[simp] theorem v2_1 (a b : Rat) : v2 a b 1 = b := rfl
@[simp] theorem o2_0 (a b : Option Rat) : o2 a b 0 = a := rfl
@[simp] theorem o2_1 (a b : Option Rat) : o2 a b 1 = b := rfl
theorem dot_two (p x : Fin 2 → Rat) : dot p x = p 0 * x 0 + p 1 * x 1 := by
  unfold dot; rw [sumN_two]

/-- One program for every example: two columns, one row `a·x ≥ r`, the multiplier 1. -/
def ex (c0 c1 a0 a1 r : Rat) (lo hi : Fin 2 → Option Rat) : LP 1 2 :=
  { c := v2 c0 c1, c0 := 0, A := fun _ => v2 a0 a1, xl := lo, xu := hi
    rl := fun _ => some r, ru := fun _ => none }

theorem ex_d (c0 c1 a0 a1 r : Rat) (lo hi : Fin 2 → Option Rat) :
    d (ex c0 c1 a0 a1 r lo hi) (fun _ => 1) = v2 (c0 - a0) (c1 - a1) := by
  funext j; unfold d; rw [sumN_one]
  rcases fin2 j with rfl | rfl <;> simp [ex] <;> try grind
theorem ex_rho (c0 c1 a0 a1 r : Rat) (lo hi : Fin 2 → Option Rat) :
    rhoC (ex c0 c1 a0 a1 r lo hi) (fun _ => 1) = some r := by
  unfold rhoC
  rw [optSum_of_all 1 _ (fun _ => r) (by
    intro i; unfold term; rw [ite_pos (by grind)]; simp [ex]; try grind), sumN_one]
  simp [ex, optAdd]; try grind
theorem ex_obj (c0 c1 a0 a1 r : Rat) (lo hi : Fin 2 → Option Rat) (s t : Rat) :
    obj (ex c0 c1 a0 a1 r lo hi) (v2 s t) = c0 * s + c1 * t := by
  unfold obj; rw [dot_two]; simp [ex]; try grind
theorem ex_rows {c0 c1 a0 a1 r : Rat} {lo hi : Fin 2 → Option Rat} {s t : Rat}
    (h : r ≤ a0 * s + a1 * t) : RowsHold (ex c0 c1 a0 a1 r lo hi).A
      (ex c0 c1 a0 a1 r lo hi).rl (ex c0 c1 a0 a1 r lo hi).ru (v2 s t) := by
  intro i
  refine ⟨fun l hl => ?_, fun u hu => by simp [ex] at hu⟩
  have h1 : r = l := by simpa [ex] using hl
  show l ≤ dot (v2 a0 a1) (v2 s t)
  rw [dot_two, ← h1]; simpa using h

/-! # K1. A bound the rows imply -/

/-- `lo`, `hi` hold at every point that satisfies the rows and the column bounds of `P`. -/
def Implied (P : LP m n) (lo hi : Fin n → Option Rat) : Prop :=
  ∀ x, RowsHold P.A P.rl P.ru x → InBox P.xl P.xu x → InBox lo hi x

/-- The terms of `S`, each at the least value it takes on the box, leave `d·x` like this. -/
theorem drop_at_least {S : Fin n → Bool} {p v x : Fin n → Rat} {lo hi : Fin n → Option Rat}
    (hv : ∀ j, S j = true → term (p j) (lo j) (hi j) = some (v j)) (h0 : ∀ j, S j = false → v j = 0)
    (hb : InBox lo hi x) : sumN n v + dot (dropped S p) x ≤ dot p x := by
  unfold dot
  rw [← sumN_add]
  apply sumN_le
  intro j
  unfold dropped
  cases h : S j with
  | true =>
    have := term_le (hv j h) (hb j).1 (hb j).2
    rw [ite_pos rfl]; grind
  | false =>
    rw [h0 j h, ite_neg (by simp)]; grind

/-- **K1.** Terms dropped at bounds the rows imply: `v j` is the least value of `d_j·x_j` there.
The row without them holds at every feasible point; no cutoff is read. (A bound of the column
itself is an implied one.) -/
theorem K1_implied {P : LP m n} {y : Fin m → Rat} {ρ : Rat} {S : Fin n → Bool} {v x : Fin n → Rat}
    {lo hi : Fin n → Option Rat} (h : rhoC P y = some ρ) (hI : Implied P lo hi)
    (hv : ∀ j, S j = true → term (d P y j) (lo j) (hi j) = some (v j)) (h0 : ∀ j, S j = false → v j = 0)
    (hx : RowsHold P.A P.rl P.ru x) (hb : InBox P.xl P.xu x) :
    (ρ + sumN n v) + dot (dropped S (d P y)) x ≤ obj P x := by
  have h1 := R6_weak_duality h hx
  have h2 := drop_at_least hv h0 (hI x hx hb)
  grind

/-- **K1, REFUTED for a bound of a node.** `min x0` with `x0 ≥ −10`, `x1 ≥ 0`, `x0 + e·x1 ≥ 0` for
`e = 1/1000`, multiplier 1: `d = (0, −e)`, `ρ = 0`. In the node `x1 ≤ 1` the term is worth at least
`−e`, and the row without it is `0 ≤ U + e`: at `U = −1` it closes every box. The point `(−1, 1000)`
of the other subtree is feasible and worth −1. -/
theorem K1_a_bound_of_a_node_is_not_one :
    let P := ex 1 0 1 (1/1000) 0 (o2 (some (-10)) (some 0)) (o2 none none)
    rhoC P (fun _ => 1) = some 0 ∧ d P (fun _ => 1) = v2 0 (-1/1000) ∧
    term (-1/1000) (some 0) (some 1) = some (-1/1000) ∧
    RowsHold P.A P.rl P.ru (v2 (-1) 1000) ∧ InBox P.xl P.xu (v2 (-1) 1000) ∧
    obj P (v2 (-1) 1000) = -1 ∧
    ¬ ((0 + -1/1000) + dot (dropped (fun j => j == 1) (v2 0 (-1/1000))) (v2 (-1) 1000) ≤ -1) := by
  intro P
  refine ⟨ex_rho _ _ _ _ _ _ _, ?_, ?_, ex_rows (by grind), ?_, ?_, ?_⟩
  · rw [ex_d]; congr 1 <;> grind
  · unfold term; rw [ite_neg (by grind), ite_pos (by grind)]; congr 1; grind
  · intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp [P, ex] at hl <;> simp <;> grind
  · show obj (ex 1 0 1 (1/1000) 0 _ _) _ = _
    rw [ex_obj]; grind
  · rw [dot_two]; simp [dropped]; grind

/-! # K2. A bound the cutoff implies -/

/-- `g k` is the least value of `c_k·x_k` on the box `lo ≤ x ≤ hi`, for every column. It exists
exactly where every cost leans on a side its column has. -/
def Leasts (P : LP m n) (lo hi : Fin n → Option Rat) (g : Fin n → Rat) : Prop :=
  ∀ k, term (P.c k) (lo k) (hi k) = some (g k)

/-- The least value of the objective on that box. -/
def floorOf (P : LP m n) (g : Fin n → Rat) : Rat := P.c0 + sumN n g

theorem le_sumN_of_nonneg : ∀ (n : Nat) (f : Fin n → Rat) (j : Fin n), (∀ k, 0 ≤ f k) → f j ≤ sumN n f := by
  intro n
  induction n with
  | zero => intro f j _; exact j.elim0
  | succ n ih =>
    intro f j h
    simp only [sumN]
    have h0 : 0 ≤ sumN n (fun i => f i.castSucc) := by
      have h1 := sumN_le n (fun _ => 0) (fun i => f i.castSucc) (fun i => h i.castSucc)
      rw [sumN_zero] at h1; exact h1
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · have h1 : f k.castSucc ≤ sumN n (fun i => f i.castSucc) :=
        ih (fun i => f i.castSucc) k (fun i => h i.castSucc)
      have h2 := h (Fin.last n)
      grind
    · grind

/-- What the columns have above their least values is what the objective has above its own. -/
theorem excess_sum (P : LP m n) (g x : Fin n → Rat) :
    sumN n (fun k => P.c k * x k - g k) = obj P x - floorOf P g := by
  have e : (fun k => P.c k * x k - g k) = (fun k => P.c k * x k + -1 * g k) := by funext k; grind
  rw [e, sumN_add, sumN_mul]
  unfold obj floorOf dot
  grind

theorem excess_nonneg {P : LP m n} {lo hi : Fin n → Option Rat} {g x : Fin n → Rat}
    (hg : Leasts P lo hi g) (hb : InBox lo hi x) (k : Fin n) : 0 ≤ P.c k * x k - g k := by
  have := term_le (hg k) (hb k).1 (hb k).2
  grind

/-- **K2.** At a point of the box worth at most `U`, `c_j·x_j ≤ U − c0 − Σ_{k≠j} g_k`. -/
theorem K2_term {P : LP m n} {lo hi : Fin n → Option Rat} {g x : Fin n → Rat} {U : Rat}
    (hg : Leasts P lo hi g) (hb : InBox lo hi x) (hU : obj P x ≤ U) (j : Fin n) :
    P.c j * x j ≤ U - (floorOf P g - g j) := by
  have h1 := le_sumN_of_nonneg n _ j (excess_nonneg hg hb)
  rw [excess_sum] at h1
  grind

/-- K2, a positive cost: an upper bound of the column. -/
theorem K2_upper {P : LP m n} {lo hi : Fin n → Option Rat} {g x : Fin n → Rat} {U : Rat}
    (hg : Leasts P lo hi g) (hb : InBox lo hi x) (hU : obj P x ≤ U) {j : Fin n} (hc : 0 < P.c j) :
    x j ≤ (U - (floorOf P g - g j)) / P.c j :=
  le_div_of_mul_le hc (K2_term hg hb hU j)

/-- K2, a negative cost: a lower bound of the column. -/
theorem K2_lower {P : LP m n} {lo hi : Fin n → Option Rat} {g x : Fin n → Rat} {U : Rat}
    (hg : Leasts P lo hi g) (hb : InBox lo hi x) (hU : obj P x ≤ U) {j : Fin n} (hc : P.c j < 0) :
    -((U - (floorOf P g - g j)) / -(P.c j)) ≤ x j := by
  have h1 := K2_term hg hb hU j
  have h2 := le_div_of_mul_le (a := -(P.c j)) (w := -(x j)) (q := U - (floorOf P g - g j))
    (by grind) (by grind)
  grind

/-- **K2, one term.** `t = −d_j/c_j ≥ 0`: the term leans on the side on which the cost has no
least value (`d_j < 0 < c_j` with no upper bound, `c_j < 0 < d_j` with no lower one). Dropped and
paid for at the cutoff's bound, the row holds at every point worth at most `U`. -/
theorem K2_drop_one {P : LP m n} {y : Fin m → Rat} {ρ U t : Rat} {lo hi : Fin n → Option Rat}
    {g x : Fin n → Rat} {j : Fin n} (h : rhoC P y = some ρ) (hx : RowsHold P.A P.rl P.ru x)
    (hg : Leasts P lo hi g) (hb : InBox lo hi x) (hU : obj P x ≤ U) (ht : 0 ≤ t)
    (hd : d P y j = -(t * P.c j)) :
    dot (d P y) x - d P y j * x j ≤ U - ρ + t * (U - (floorOf P g - g j)) := by
  have h1 := R6_weak_duality h hx
  have h2 := Rat.mul_le_mul_of_nonneg_left (K2_term hg hb hU j) ht
  have h3 : -(d P y j * x j) = t * (P.c j * x j) := by rw [hd]; grind
  grind

/-- **K2, REFUTED for a cost of 0.** No costs at all, `x0, x1 ≥ 0`, the row `x1 − x0 ≥ 0` with the
multiplier 1: `d = (1, −1)`, `ρ = 0`, the row `x0 − x1 ≤ U`. Whatever `π` is paid for the term
`−x1`, the row `x0 ≤ U + π` cuts off a feasible point worth 0 at `U = 0`. -/
theorem K2_cost_zero_gets_nothing (π : Rat) :
    let P := ex 0 0 (-1) 1 0 (o2 (some 0) (some 0)) (o2 none none)
    rhoC P (fun _ => 1) = some 0 ∧ d P (fun _ => 1) = v2 1 (-1) ∧
    ∃ x, RowsHold P.A P.rl P.ru x ∧ InBox P.xl P.xu x ∧ obj P x ≤ 0 ∧
      ¬ (dot (dropped (fun j => j == 1) (v2 1 (-1))) x ≤ 0 - 0 + π) := by
  intro P
  refine ⟨ex_rho _ _ _ _ _ _ _, ?_, v2 (qabs π + 1) (qabs π + 1), ex_rows (by grind), ?_, ?_, ?_⟩
  · rw [ex_d]; congr 1 <;> grind
  · have := qabs_nonneg π
    intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp [P, ex] at hl <;> simp <;> grind
  · show obj (ex 0 0 (-1) 1 0 _ _) _ ≤ _
    rw [ex_obj]; grind
  · have := (le_qabs π).1
    rw [dot_two]; simp [dropped]; grind

/-- **K2, REFUTED where one least value is missing.** `min x0 − x1`, `x0, x1 ≥ 0`: the cost −1
leans on the upper bound `x1` has not, and `x0`, whose cost is 1, has no bound at the points
worth at most 0. -/
theorem K2_needs_every_least_value (B : Rat) :
    let P := ex 1 (-1) 0 0 0 (o2 (some 0) (some 0)) (o2 none none)
    term (P.c 1) (P.xl 1) (P.xu 1) = none ∧
    ∃ x, RowsHold P.A P.rl P.ru x ∧ InBox P.xl P.xu x ∧ obj P x ≤ 0 ∧ B < x 0 := by
  intro P
  refine ⟨?_, v2 (qabs B + 1) (qabs B + 1), ex_rows (by grind), ?_, ?_, ?_⟩
  · unfold term
    rw [ite_neg (by simp [P, ex]; try grind), ite_pos (by simp [P, ex]; try grind)]
    simp [P, ex]
  · have := qabs_nonneg B
    intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp [P, ex] at hl <;> simp <;> grind
  · show obj (ex 1 (-1) 0 0 0 _ _) _ ≤ _
    rw [ex_obj]; grind
  · have := (le_qabs B).1
    simp; grind

/-! # K3. All columns at once -/

/-- **K3, one column.** `g` is the least value of `c·v`, taken at the end `e`; `W·|v|` is to be paid
for, and `W ≤ Θ·|c|` (so `W = 0` for a cost of 0). -/
theorem K3_one {c g e v W Θ : Rat} (he : g = c * e) (hv : g ≤ c * v) (hW : 0 ≤ W)
    (hΘ : W ≤ Θ * qabs c) : W * qabs v ≤ W * qabs e + Θ * (c * v - g) := by
  have h1 : qabs v ≤ qabs e + qabs (v - e) := by
    have := qabs_add_le e (v - e)
    rw [show e + (v - e) = v by grind] at this
    exact this
  have h2 := Rat.mul_le_mul_of_nonneg_left h1 hW
  have h3 := Rat.mul_le_mul_of_nonneg_right hΘ (qabs_nonneg (v - e))
  have h4 := qabs_mul c (v - e)
  have h5 : qabs (c * (v - e)) = c * v - g := by
    rw [qabs_of_nonneg (by grind)]; grind
  have h6 : Θ * qabs c * qabs (v - e) = Θ * (c * v - g) := by rw [← h5, h4]; grind
  rw [h6] at h3
  grind

/-- **K3.** Whatever is to be paid per unit of `|x_j|`, together it is at most
`Σ W_j·|e_j| + Θ·(f x − floorOf)`, with `Θ` the largest ratio `W_j/|c_j|` and not their sum. -/
theorem K3_share {P : LP m n} {lo hi : Fin n → Option Rat} {g e W x : Fin n → Rat} {Θ : Rat}
    (hg : Leasts P lo hi g) (he : ∀ j, g j = P.c j * e j) (hb : InBox lo hi x) (hW : ∀ j, 0 ≤ W j)
    (hΘ : ∀ j, W j ≤ Θ * qabs (P.c j)) :
    sumN n (fun j => W j * qabs (x j)) ≤
      sumN n (fun j => W j * qabs (e j)) + Θ * (obj P x - floorOf P g) := by
  have h1 := sumN_le n _ _ (fun j => K3_one (he j)
    (term_le (hg j) (hb j).1 (hb j).2) (hW j) (hΘ j))
  rw [sumN_add, sumN_mul, excess_sum] at h1
  exact h1

/-! # K4. The row as it is stored, and read -/

/-- **K4, the stored row.** At a point `x` that misses the row by at most `a + Σ V_j·|x_j|` (the
tolerance of the rows it is a sum of, by columns: T8 of RowTolerance.lean), the columns of `S`
leave and `W_j ≥ V_j + |d_j|` for them, `W_j ≥ V_j` for the others. No cutoff appears. -/
theorem K4_stored_row {P : LP m n} {p V W e g x : Fin n → Rat} {ρ a Θ : Rat} {S : Fin n → Bool}
    {lo hi : Fin n → Option Rat} (hrow : ρ + dot p x ≤ obj P x + (a + sumN n (fun j => V j * qabs (x j))))
    (hg : Leasts P lo hi g) (he : ∀ j, g j = P.c j * e j) (hb : InBox lo hi x)
    (hW : ∀ j, V j + (if S j then qabs (p j) else 0) ≤ W j) (h0 : ∀ j, 0 ≤ W j)
    (hΘ : ∀ j, W j ≤ Θ * qabs (P.c j)) :
    (ρ - a - sumN n (fun j => W j * qabs (e j)) + Θ * floorOf P g) + dot (dropped S p) x ≤
      (1 + Θ) * obj P x := by
  have h1 := K3_share hg he hb h0 hΘ
  have h2 : dot (dropped S p) x + sumN n (fun j => V j * qabs (x j)) ≤
      dot p x + sumN n (fun j => W j * qabs (x j)) := by
    unfold dot
    rw [← sumN_add, ← sumN_add]
    apply sumN_le
    intro j
    have h3 := Rat.mul_le_mul_of_nonneg_right (hW j) (qabs_nonneg (x j))
    unfold dropped
    cases h : S j with
    | true =>
      rw [h, ite_pos rfl] at h3
      rw [ite_pos rfl]
      have h4 := (le_qabs (p j * x j)).2
      rw [qabs_mul] at h4
      grind
    | false =>
      rw [h, ite_neg (by simp)] at h3
      rw [ite_neg (by simp)]
      grind
  grind

/-- **K4, read at a cutoff.** At any `U`, today's or a later one, smaller or larger: the row
holds at every point worth at most `U`. -/
theorem K4_read_at_any_cutoff {P : LP m n} {q x : Fin n → Rat} {C Θ U : Rat}
    (h : C + dot q x ≤ (1 + Θ) * obj P x) (h0 : 0 ≤ Θ) (hU : obj P x ≤ U) :
    dot q x ≤ (1 + Θ) * U - C := by
  have := Rat.mul_le_mul_of_nonneg_left hU (show 0 ≤ 1 + Θ by grind)
  grind

/-- **K4, the safe side.** A smaller constant, a floor that is too low or taken as 0 where it is
positive, all give a weaker row. (A larger `Θ` is another `Θ` of `K4_stored_row`.) With
`F⁻ = min F 0` in place of the floor `F`, `C' = ρ' + Θ·F⁻` for any `ρ' ≤ ρ`. -/
theorem K4_safe_side {ρ ρ' F F' Θ q v : Rat} (h : ρ + Θ * F + q ≤ v) (h0 : 0 ≤ Θ) (h1 : ρ' ≤ ρ)
    (h2 : F' ≤ F) : ρ' + Θ * min F' 0 + q ≤ v := by
  have h3 : min F' 0 ≤ F := Rat.le_trans (by grind) h2
  have h4 := Rat.mul_le_mul_of_nonneg_left h3 h0
  grind

/-- **K4, from the multipliers to the reading**, for a point that satisfies the rows exactly. -/
theorem K4_from_multipliers {P : LP m n} {y : Fin m → Rat} {W e g x : Fin n → Rat} {ρ Θ U : Rat}
    {S : Fin n → Bool} {lo hi : Fin n → Option Rat} (h : rhoC P y = some ρ)
    (hx : RowsHold P.A P.rl P.ru x) (hg : Leasts P lo hi g) (he : ∀ j, g j = P.c j * e j)
    (hb : InBox lo hi x) (hW : ∀ j, (if S j then qabs (d P y j) else 0) ≤ W j)
    (hΘ : ∀ j, W j ≤ Θ * qabs (P.c j)) (hΘ0 : 0 ≤ Θ) (hU : obj P x ≤ U) :
    dot (dropped S (d P y)) x ≤
      (1 + Θ) * U - (ρ - sumN n (fun j => W j * qabs (e j)) + Θ * floorOf P g) := by
  have h1 := R6_weak_duality h hx
  have hz : sumN n (fun j => (0 : Rat) * qabs (x j)) = 0 := by rw [sumN_mul]; grind
  have h2 := K4_stored_row (ρ := ρ) (V := fun _ => 0) (a := 0) (W := W) (S := S) (Θ := Θ) (p := d P y)
    (by rw [hz]; grind) hg he hb (fun j => by have := hW j; grind)
    (fun j => by
      have h3 := hW j
      have h4 : (0 : Rat) ≤ (if S j then qabs (d P y j) else 0) := by
        cases S j with
        | true => rw [ite_pos rfl]; exact qabs_nonneg _
        | false => rw [ite_neg (by simp)]; grind
      grind) hΘ
  have h3 := K4_read_at_any_cutoff h2 hΘ0 hU
  grind

/-- **K4, REFUTED: the payment fixed at the cutoff of the day the row is made.** `min x1` with
`x0 ≥ −1000`, `x1 ≥ 0` and the row `x0 + 2·x1 ≥ 0`, multiplier 1: `d = (−1, −1)`, `ρ = 0`, the row
`−x0 − x1 ≤ U`. The term `−x1` is worth at least `−U`: at `U = 1` the payment is 1 and the row
`−x0 ≤ 1 + 1`. Read at `U = 5` with the payment of the day `U` was 1, `−x0 ≤ 5 + 1` cuts off the
feasible point (−10, 5), worth 5; with the payment of the reading, `−x0 ≤ 5 + 5` keeps it. -/
theorem K4_a_payment_of_an_older_cutoff_cuts_a_point :
    let P := ex 0 1 1 2 0 (o2 (some (-1000)) (some 0)) (o2 none none)
    rhoC P (fun _ => 1) = some 0 ∧ d P (fun _ => 1) = v2 (-1) (-1) ∧
    RowsHold P.A P.rl P.ru (v2 (-10) 5) ∧ InBox P.xl P.xu (v2 (-10) 5) ∧ obj P (v2 (-10) 5) = 5 ∧
    ¬ (dot (dropped (fun j => j == 1) (v2 (-1) (-1))) (v2 (-10) 5) ≤ 5 - 0 + 1 * 1) ∧
    dot (dropped (fun j => j == 1) (v2 (-1) (-1))) (v2 (-10) 5) ≤ 5 - 0 + 1 * 5 := by
  intro P
  refine ⟨ex_rho _ _ _ _ _ _ _, ?_, ex_rows (by grind), ?_, ?_, ?_, ?_⟩
  · rw [ex_d]; congr 1 <;> grind
  · intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp [P, ex] at hl <;> simp <;> grind
  · show obj (ex 0 1 1 2 0 _ _) _ = _
    rw [ex_obj]; grind
  · rw [dot_two]; simp [dropped]; grind
  · rw [dot_two]; simp [dropped]; grind

/-! # K5. The objective as it is computed -/

theorem abs_terms {P : LP m n} {lo hi : Fin n → Option Rat} {g x : Fin n → Rat}
    (hg : Leasts P lo hi g) (hb : InBox lo hi x) :
    sumN n (fun j => qabs (P.c j * x j)) ≤ (obj P x - floorOf P g) + sumN n (fun j => qabs (g j)) := by
  rw [← excess_sum, ← sumN_add]
  apply sumN_le
  intro j
  have h1 := excess_nonneg hg hb j
  have h2 := qabs_add_le (P.c j * x j - g j) (g j)
  rw [show P.c j * x j - g j + g j = P.c j * x j by grind, qabs_of_nonneg h1] at h2
  exact h2

/-- **K5.** `v` is the value of the point as it was computed, within `ε` of the size of its terms;
`v ≤ U`. Then what the objective has above its floor is `U − floorOf` up to terms of the order ε. -/
theorem K5_rounded_objective {P : LP m n} {lo hi : Fin n → Option Rat} {g x : Fin n → Rat}
    {v U ε : Rat} (hg : Leasts P lo hi g) (hb : InBox lo hi x) (hε : 0 ≤ ε)
    (hv : obj P x ≤ v + ε * (qabs P.c0 + sumN n (fun j => qabs (P.c j * x j)))) (hU : v ≤ U) :
    (1 - ε) * (obj P x - floorOf P g) ≤
      U - floorOf P g + ε * (qabs P.c0 + sumN n (fun j => qabs (g j))) := by
  have h1 := Rat.mul_le_mul_of_nonneg_left (abs_terms hg hb) hε
  grind

end CutoffRowRounding

#print axioms CutoffRowRounding.K1_implied
#print axioms CutoffRowRounding.K1_a_bound_of_a_node_is_not_one
#print axioms CutoffRowRounding.K2_term
#print axioms CutoffRowRounding.K2_upper
#print axioms CutoffRowRounding.K2_lower
#print axioms CutoffRowRounding.K2_drop_one
#print axioms CutoffRowRounding.K2_cost_zero_gets_nothing
#print axioms CutoffRowRounding.K2_needs_every_least_value
#print axioms CutoffRowRounding.K3_one
#print axioms CutoffRowRounding.K3_share
#print axioms CutoffRowRounding.K4_stored_row
#print axioms CutoffRowRounding.K4_read_at_any_cutoff
#print axioms CutoffRowRounding.K4_safe_side
#print axioms CutoffRowRounding.K4_from_multipliers
#print axioms CutoffRowRounding.K4_a_payment_of_an_older_cutoff_cuts_a_point
#print axioms CutoffRowRounding.K5_rounded_objective
