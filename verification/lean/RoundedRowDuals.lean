/-
  RoundedRowDuals.lean — exact-arithmetic mathematics behind the third thing the measure of a
  solve's answer takes back (`MeasuredAnswer.takeBack`, 3; SPECIFICATION-v0.2.md §13.1, defense
  D1): the dual that the solve for the multipliers leaves on a basic row.

  The multipliers `y` of a basis solve `Bᵀ·y = c_B`. For a basic row that system says `y_i = 0`. In
  doubles something else stands there, and its size is that of the largest multipliers: on the
  node LPs of the finding (nearly parallel rows, multipliers up to 5·10¹¹, 2026-12-23) up to
  1.6·10⁻⁴, 1,600 times the allowance of a row's dual, in answers right to 3·10⁻⁹. The measure
  called them wrong. It may set such a dual to 0 and give each column of the row its part of
  the reduced cost back, and then ask again; here is what that does, and why it is asked of the
  columns first.

  Everything is over `Rat`; there is no floating point.

  Map: theorem → what it backs.
  * R1 `a_basic_row_has_no_dual`: a row whose logical (entry `e ≠ 0` in that row alone, no cost)
    has the reduced cost 0, as a basic one has, has the dual 0. So 0 is what the solve was for,
    and what is taken off is an error of the answer and not a part of it.
  * R2 `duals_taken_off_their_rows`: the duals of any set of rows set to 0 move the reduced cost
    of column `j` by the sum of its parts `a_ij·y_i` and nothing else; the point is not touched.
    So what is measured afterwards is an answer of the same problem at the same point, with
    multipliers of its own, and whatever such an answer proves it proves. (For one row it is
    `dual_taken_off_its_row` of PostsolveQuotients.lean.)
  * R3 `what_is_left_on_a_column`: with every part at most `t`, the column's allowance, a set of
    `k` rows moves its reduced cost by at most `k·t`. R4 `one_row_within_the_allowance`: one row
    by at most `t`.
  * R5 `a_rounded_dual_is_within_the_tolerance` — REFUTED: "an error of one rounding of the
    largest multiplier is within the tolerance of a row's dual": `2⁻⁵³` of `2³⁹` is `2⁻¹⁴`, which is
    more than `10⁻⁷`.
  * R6 `not_every_dual_can_be_taken_off` — REFUTED: "the dual of a row may be set to 0 and the
    columns hold as before": `c = a·y = 1`, where the column had the reduced cost 0 and has 1. So the
    measure asks the columns first, and a dual that one of them would notice stays where it is.

  What is NOT claimed: how large the rounding is (measured: at most 1.1·10⁻¹² of the largest
  multiplier in 71 cases, and at most 0.28 of the allowance of a column of the row); that the
  multipliers as they are returned, with the rounding on the row, prove anything: the side of
  the row that the sign names can be missing, and then they prove no bound at all. The proof is
  the other multipliers'.

  Core Lean only (no Mathlib).  Check with:  lean RoundedRowDuals.lean
-/

namespace RoundedRowDuals

/-! ## Sizes and sums (the first four as in PostsolveQuotients.lean) -/

/-- `qabs q` is `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

theorem sumN_congr : ∀ (n : Nat) (f g : Fin n → Rat), (∀ k, f k = g k) → sumN n f = sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; rfl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc), h (Fin.last n)]

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat), sumN n (fun k => f k + g k) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; simp only [sumN]; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]; grind

theorem sumN_zero (n : Nat) : sumN n (fun _ => 0) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

/-- A sum with one entry that is not 0 is that entry. -/
theorem sumN_single : ∀ (n : Nat) (f : Fin n → Rat) (i : Fin n), (∀ k, k ≠ i → f k = 0) → sumN n f = f i := by
  intro n
  induction n with
  | zero => intro f i _; exact i.elim0
  | succ n ih =>
    intro f i h
    simp only [sumN]
    by_cases hi : i = Fin.last n
    · subst hi
      have e : sumN n (fun k => f k.castSucc) = sumN n (fun _ => 0) :=
        sumN_congr n _ _ (fun k => h k.castSucc (by
          intro hk
          have := congrArg Fin.val hk
          simp at this
          omega))
      rw [e, sumN_zero]; grind
    · have hlt : i.val < n := by
        have h1 := i.isLt
        have h2 : i.val ≠ n := fun hv => hi (Fin.ext (by simp [hv]))
        omega
      have hi' : i = (⟨i.val, hlt⟩ : Fin n).castSucc := by
        apply Fin.ext; simp
      have h1 := ih (fun k => f k.castSucc) ⟨i.val, hlt⟩ (fun k hk => h k.castSucc (by
        intro hc
        apply hk
        apply Fin.ext
        have := congrArg Fin.val hc
        simpa using this))
      have h2 : f (Fin.last n) = 0 := h (Fin.last n) (fun hc => hi hc.symm)
      have h3 : f i = f (⟨i.val, hlt⟩ : Fin n).castSucc := by rw [← hi']
      rw [h1, h2, h3]; grind

/-- The size of a sum is at most `t` for each of its entries that is not 0. -/
theorem sumN_size (t : Rat) (ht : 0 ≤ t) : ∀ (n : Nat) (f : Fin n → Rat) (R : Fin n → Bool),
    (∀ k, R k = false → f k = 0) → (∀ k, R k = true → qabs (f k) ≤ t) →
      qabs (sumN n f) ≤ sumN n (fun k => if R k then 1 else 0) * t := by
  intro n
  induction n with
  | zero => intro f R _ _; simp only [sumN]; unfold qabs; grind
  | succ n ih =>
    intro f R h0 h1
    simp only [sumN]
    have a := ih (fun k => f k.castSucc) (fun k => R k.castSucc) (fun k hk => h0 k.castSucc hk)
      (fun k hk => h1 k.castSucc hk)
    have b0 := h0 (Fin.last n)
    have b1 := h1 (Fin.last n)
    generalize sumN n (fun k => f k.castSucc) = s at a ⊢
    generalize sumN n (fun k => if R k.castSucc then (1 : Rat) else 0) = c at a ⊢
    generalize f (Fin.last n) = l at b0 b1 ⊢
    cases hR : R (Fin.last n) with
    | false =>
      have hl := b0 hR
      subst hl
      have e : (c + if false = true then (1 : Rat) else 0) * t = c * t := by simp; grind
      rw [e]
      unfold qabs at a ⊢; grind
    | true =>
      have hl := b1 hR
      have e : (c + if true = true then (1 : Rat) else 0) * t = c * t + t := by simp; grind
      rw [e]
      unfold qabs at a hl ⊢; grind

/-! ## R. A dual on a basic row -/

/-- The reduced cost `d_j = c_j − Σ_i a_ij·y_i`. -/
def rc {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) (j : Fin n) : Rat :=
  c j - sumN m (fun i => A i j * y i)

/-- `y` with 0 on the rows of `R`. -/
def off {m : Nat} (y : Fin m → Rat) (R : Fin m → Bool) : Fin m → Rat := fun i => if R i then 0 else y i

/-- **R1.** Column `s` is the logical of row `i`: the entry `e` there, no other, no cost. Where its
reduced cost is 0, as that of a basic column is, the row has the dual 0. -/
theorem a_basic_row_has_no_dual {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (i : Fin m) (s : Fin n) (e : Rat) (he : e ≠ 0) (hi : A i s = e) (hk : ∀ k, k ≠ i → A k s = 0)
    (hc : c s = 0) (h : rc A c y s = 0) : y i = 0 := by
  unfold rc at h
  rw [sumN_single m (fun k => A k s * y k) i (fun k hki => by rw [hk k hki]; grind), hc, hi] at h
  have h1 : e * y i = 0 := by grind
  rcases Rat.mul_eq_zero.mp h1 with h2 | h2
  · exact absurd h2 he
  · exact h2

/-- **R2.** The duals of the rows of `R` set to 0 move the reduced cost of every column by the sum of its
parts, and the other rows keep their duals. -/
theorem duals_taken_off_their_rows {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (R : Fin m → Bool) :
    (∀ j, rc A c (off y R) j = rc A c y j + sumN m (fun i => if R i then A i j * y i else 0)) ∧
      (∀ i, R i = true → off y R i = 0) ∧ ∀ i, R i = false → off y R i = y i := by
  refine ⟨?_, fun i hi => by simp [off, hi], fun i hi => by simp [off, hi]⟩
  intro j
  have e : sumN m (fun i => A i j * y i)
      = sumN m (fun i => A i j * off y R i) + sumN m (fun i => if R i then A i j * y i else 0) := by
    rw [← sumN_add]
    apply sumN_congr
    intro i
    cases hR : R i <;> simp [off, hR] <;> grind
  unfold rc
  rw [e]; grind

/-- **R3.** With every part at most `t`, the rows of `R` move the reduced cost of the column by at most `t`
for each of them. -/
theorem what_is_left_on_a_column {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (R : Fin m → Bool) (j : Fin n) (t : Rat) (ht : 0 ≤ t) (h : ∀ i, R i = true → qabs (A i j * y i) ≤ t) :
    qabs (rc A c (off y R) j - rc A c y j) ≤ sumN m (fun i => if R i then 1 else 0) * t := by
  have e : rc A c (off y R) j - rc A c y j = sumN m (fun i => if R i then A i j * y i else 0) := by
    rw [(duals_taken_off_their_rows A c y R).1 j]; grind
  rw [e]
  apply sumN_size t ht m _ R
  · intro k hk; simp [hk]
  · intro k hk; simp only [hk, ite_true]; exact h k hk

/-- **R4.** One row, taken off by itself. -/
theorem one_row_within_the_allowance (d part t : Rat) (h : qabs part ≤ t) :
    qabs (d + part) ≤ qabs d + t := by
  unfold qabs at h ⊢; grind

/-- **R5 (REFUTED: "an error of one rounding of the largest multiplier is within the tolerance of a row's
dual").** `2⁻⁵³·2³⁹ = 2⁻¹⁴`. -/
theorem a_rounded_dual_is_within_the_tolerance :
    ¬ ∀ (y Y : Rat), qabs y ≤ Y / 9007199254740992 → qabs y ≤ 1 / 10000000 := by
  intro h
  have h1 := h (1 / 16384) 549755813888 (by decide +kernel)
  exact absurd h1 (by decide +kernel)

/-- **R6 (REFUTED: "the dual of a row may be set to 0 and its columns hold as before").** -/
theorem not_every_dual_can_be_taken_off :
    ¬ ∀ (c a y t : Rat), 0 < t → qabs (c - a * y) ≤ t → qabs (c - a * 0) ≤ t := by
  intro h
  have h1 := h 1 1 1 (1 / 10000000) (by grind) (by unfold qabs; grind)
  unfold qabs at h1
  grind

end RoundedRowDuals

#print axioms RoundedRowDuals.a_basic_row_has_no_dual
#print axioms RoundedRowDuals.duals_taken_off_their_rows
#print axioms RoundedRowDuals.what_is_left_on_a_column
#print axioms RoundedRowDuals.one_row_within_the_allowance
#print axioms RoundedRowDuals.a_rounded_dual_is_within_the_tolerance
#print axioms RoundedRowDuals.not_every_dual_can_be_taken_off
