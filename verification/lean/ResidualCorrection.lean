/-
  ResidualCorrection.lean — exact-arithmetic mathematics behind one step of iterative
  refinement in the simplex engine (SPECIFICATION-v0.2.md §4.3, step STB-04.6).

  The engine keeps every row as an equality in the logical form `[A −I]·(x, s) = 0`.  The
  columns are split into `m` basic ones (matrix `B`, values `x_B`) and the rest (matrix `N`,
  values `x_N`).  The step computes the residual `r = B·x_B + N·x_N`, solves `B·δ = −r` with
  the basis factorization and sets `x_B ← x_B + δ`.  §4.3 writes the same step with the other
  sign: `r' = b − B·x_B − N·x_N`, solve `B·δ = r'` (here `b = 0`).
  Everything here is over `Rat`; there is no floating point.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/ResidualCorrection.lean

  Encoding.
  * A vector with `n` entries is a function `Fin n → Rat`.
  * A matrix with `m` rows and `k` columns is `M : Fin m → Fin k → Rat` (row `i` is `M i`);
    `mulVec M v i = Σ_j M i j · v j`.
  * `B : Fin m → Fin m → Rat`, `N : Fin m → Fin k → Rat`, `xB δ : Fin m → Rat`,
    `xN : Fin k → Rat`; `residual B N xB xN i = (B·xB)_i + (N·xN)_i`.
  * "B is injective" (`Injective B`): `B·v = 0` implies `v = 0`.
  * `|q|` is the local definition `qabs q`.

  Map: theorem → what it says about the step.
  * T1 `correction_is_exact` — in exact arithmetic one correction zeroes the residual.
  * T2 `spec_form_is_the_same_step`, `spec_form_at_zero` — the §4.3 sign convention is the
    same step.
  * T3 `corrected_point_is_the_basic_solution`, `corrected_point_does_not_depend_on_the_start`
    — the corrected point is the unique basic solution for the given `x_N`.
  * T4 `second_correction_is_zero` — a second correction changes nothing.
  * T5 `without_injectivity_the_correction_is_not_unique` — a refutation: with a singular
    `B` the correction is not determined.
  * T6 `inexact_solve_leaves_the_difference_of_the_matrices`,
    `a_wrong_factor_can_raise_the_residual` — a solve with the factorization of another
    matrix `B'` leaves `(B − B')·δ`, which can be larger than the residual it started from.
  * T7 `residual_sums_every_column` — summing all columns in one loop equals the basic sum plus
    the nonbasic sum, whatever the split.

  Nothing here is weakened.  T5 and the T6 corollary are counterexamples by design (stated so
  by the task); T7 is stated without the slack vector `s`, which does not occur in its equation.
-/

namespace ResidualCorrection

/-! ## Definitions -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `mulVec M v i` is `(M·v)_i = Σ_j M i j · v j`. -/
def mulVec {m k : Nat} (M : Fin m → Fin k → Rat) (v : Fin k → Rat) (i : Fin m) : Rat :=
  sumN k (fun j => M i j * v j)

/-- `residual B N xB xN i` is row `i` of `B·x_B + N·x_N`. -/
def residual {m k : Nat} (B : Fin m → Fin m → Rat) (N : Fin m → Fin k → Rat)
    (xB : Fin m → Rat) (xN : Fin k → Rat) (i : Fin m) : Rat :=
  mulVec B xB i + mulVec N xN i

/-- `B` is injective: `B·v = 0` implies `v = 0`. -/
def Injective {m : Nat} (B : Fin m → Fin m → Rat) : Prop :=
  ∀ v : Fin m → Rat, (∀ i, mulVec B v i = 0) → ∀ j, v j = 0

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-! ## Helper lemmas -/

theorem sumN_congr : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j = g j) →
    sumN n f = sumN n g := by
  intro n f g h
  have : f = g := funext h
  rw [this]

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

theorem sumN_neg : ∀ (n : Nat) (f : Fin n → Rat),
    sumN n (fun j => - f j) = - sumN n f := by
  intro n
  induction n with
  | zero => intro f; show (0 : Rat) = -0; grind
  | succ n ih =>
    intro f
    simp only [sumN]
    rw [ih (fun i => f i.castSucc)]
    grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem mulVec_add {m k : Nat} (M : Fin m → Fin k → Rat) (u v : Fin k → Rat) (i : Fin m) :
    mulVec M (fun j => u j + v j) i = mulVec M u i + mulVec M v i := by
  unfold mulVec
  rw [← sumN_add]
  apply sumN_congr
  intro j
  exact Rat.mul_add _ _ _

theorem mulVec_neg {m k : Nat} (M : Fin m → Fin k → Rat) (v : Fin k → Rat) (i : Fin m) :
    mulVec M (fun j => - v j) i = - mulVec M v i := by
  unfold mulVec
  rw [← sumN_neg]
  apply sumN_congr
  intro j
  exact Rat.mul_neg _ _

theorem mulVec_sub {m k : Nat} (M : Fin m → Fin k → Rat) (u v : Fin k → Rat) (i : Fin m) :
    mulVec M (fun j => u j - v j) i = mulVec M u i - mulVec M v i := by
  have h1 : mulVec M (fun j => u j - v j) i = mulVec M (fun j => u j + (fun j => - v j) j) i := by
    unfold mulVec
    apply sumN_congr
    intro j
    simp only [Rat.sub_eq_add_neg]
  rw [h1, mulVec_add, mulVec_neg, Rat.sub_eq_add_neg]

/-! ## T1: the correction is exact -/

/-- T1: if `δ` solves `B·δ = −r` exactly, the residual at the corrected point `x_B + δ` is
zero in every row: one exact correction removes the whole residual. -/
theorem correction_is_exact {m k : Nat} (B : Fin m → Fin m → Rat) (N : Fin m → Fin k → Rat)
    (xB δ : Fin m → Rat) (xN : Fin k → Rat)
    (hδ : ∀ i, mulVec B δ i = - residual B N xB xN i) :
    ∀ i, residual B N (fun j => xB j + δ j) xN i = 0 := by
  intro i
  have h := hδ i
  unfold residual at h ⊢
  rw [mulVec_add]
  grind

/-! ## T2: the spec's sign convention is the same step -/

/-- T2: with §4.3's sign, `r' = b − B·x_B − N·x_N` and `B·δ = r'`, the corrected point meets
`B·(x_B + δ) + N·x_N = b` in every row. -/
theorem spec_form_is_the_same_step {m k : Nat} (B : Fin m → Fin m → Rat)
    (N : Fin m → Fin k → Rat) (xB δ b : Fin m → Rat) (xN : Fin k → Rat)
    (hδ : ∀ i, mulVec B δ i = b i - mulVec B xB i - mulVec N xN i) :
    ∀ i, mulVec B (fun j => xB j + δ j) i + mulVec N xN i = b i := by
  intro i
  have h := hδ i
  rw [mulVec_add]
  grind

/-- T2: with `b = 0` the spec's equation `B·δ = r'` and the row's equation `B·δ = −r` are the
same equation, so they have the same solutions. -/
theorem spec_form_at_zero {m k : Nat} (B : Fin m → Fin m → Rat) (N : Fin m → Fin k → Rat)
    (xB δ : Fin m → Rat) (xN : Fin k → Rat) :
    (∀ i, mulVec B δ i = (0 : Rat) - mulVec B xB i - mulVec N xN i) ↔
      (∀ i, mulVec B δ i = - residual B N xB xN i) := by
  unfold residual
  constructor
  · intro h i; have := h i; grind
  · intro h i; have := h i; grind

/-! ## T3: the corrected point is the basic solution -/

/-- T3: when `B` is injective, the corrected point `x_B + δ` is the one and only `z` with
`B·z + N·x_N = 0`: the step lands on the basic solution for the given nonbasic values. -/
theorem corrected_point_is_the_basic_solution {m k : Nat} (B : Fin m → Fin m → Rat)
    (N : Fin m → Fin k → Rat) (xB δ z : Fin m → Rat) (xN : Fin k → Rat)
    (hB : Injective B)
    (hδ : ∀ i, mulVec B δ i = - residual B N xB xN i)
    (hz : ∀ i, mulVec B z i + mulVec N xN i = 0) :
    ∀ j, z j = xB j + δ j := by
  have h0 : ∀ i, mulVec B (fun j => z j - (xB j + δ j)) i = 0 := by
    intro i
    rw [mulVec_sub]
    have h1 := correction_is_exact B N xB δ xN hδ i
    have h2 := hz i
    unfold residual at h1
    grind
  intro j
  have := hB _ h0 j
  grind

/-- T3 corollary: with `B` injective, two starting points `x_B`, `x_B'`, each corrected by its
own exact `δ`, `δ'`, end at the same point: the corrected point does not depend on where the
basic values started. -/
theorem corrected_point_does_not_depend_on_the_start {m k : Nat} (B : Fin m → Fin m → Rat)
    (N : Fin m → Fin k → Rat) (xB δ xB' δ' : Fin m → Rat) (xN : Fin k → Rat)
    (hB : Injective B)
    (hδ : ∀ i, mulVec B δ i = - residual B N xB xN i)
    (hδ' : ∀ i, mulVec B δ' i = - residual B N xB' xN i) :
    ∀ j, xB j + δ j = xB' j + δ' j := by
  have hz : ∀ i, mulVec B (fun j => xB' j + δ' j) i + mulVec N xN i = 0 := by
    intro i
    have := correction_is_exact B N xB' δ' xN hδ' i
    unfold residual at this
    exact this
  intro j
  have := corrected_point_is_the_basic_solution B N xB δ (fun j => xB' j + δ' j) xN hB hδ hz j
  exact this.symm

/-! ## T4: a second correction is zero -/

/-- T4: with `B` injective, a second exact correction computed at the corrected point is zero:
in exact arithmetic refinement stops after one step. -/
theorem second_correction_is_zero {m k : Nat} (B : Fin m → Fin m → Rat)
    (N : Fin m → Fin k → Rat) (xB δ δ₂ : Fin m → Rat) (xN : Fin k → Rat)
    (hB : Injective B)
    (hδ : ∀ i, mulVec B δ i = - residual B N xB xN i)
    (hδ₂ : ∀ i, mulVec B δ₂ i = - residual B N (fun j => xB j + δ j) xN i) :
    ∀ j, δ₂ j = 0 := by
  apply hB
  intro i
  rw [hδ₂ i, correction_is_exact B N xB δ xN hδ i]
  grind

/-! ## T5: without injectivity the correction is not unique -/

/-- T5 (refutation): "the correction `δ` is determined by `B`, `N`, `x_B`, `x_N`" is false in
general.  With `m = k = 1`, `B = 0`, `N = 0`, `x_B = 0`, `x_N = 0` the residual is `0`, and both
`δ = 0` and `δ = 1` solve `B·δ = −r`.  So the step needs a nonsingular basis to be well
defined. -/
theorem without_injectivity_the_correction_is_not_unique :
    ¬ (∀ (m k : Nat) (B : Fin m → Fin m → Rat) (N : Fin m → Fin k → Rat)
        (xB δ δ' : Fin m → Rat) (xN : Fin k → Rat),
        (∀ i, mulVec B δ i = - residual B N xB xN i) →
        (∀ i, mulVec B δ' i = - residual B N xB xN i) →
        ∀ j, δ j = δ' j) := by
  intro h
  have := h 1 1 (fun _ _ => 0) (fun _ _ => 0) (fun _ => 0) (fun _ => 0) (fun _ => 1)
    (fun _ => 0)
    (by intro i; simp [mulVec, residual, sumN_one] <;> grind)
    (by intro i; simp [mulVec, residual, sumN_one] <;> grind)
    0
  grind

/-! ## T6: a solve with another matrix -/

/-- T6: if `δ` solves `B'·δ = −r` for another matrix `B'` (the factorization at hand is of `B'`,
not of `B`), the residual after the update is exactly `(B − B')·δ`, not zero. -/
theorem inexact_solve_leaves_the_difference_of_the_matrices {m k : Nat}
    (B B' : Fin m → Fin m → Rat) (N : Fin m → Fin k → Rat) (xB δ : Fin m → Rat)
    (xN : Fin k → Rat)
    (hδ : ∀ i, mulVec B' δ i = - residual B N xB xN i) :
    ∀ i, residual B N (fun j => xB j + δ j) xN i = mulVec B δ i - mulVec B' δ i := by
  intro i
  have h := hδ i
  unfold residual at h ⊢
  rw [mulVec_add]
  grind

/-- T6 corollary: a concrete `1 × 1` case (`B = 1`, `B' = −1`, `N = 0`, `x_N = 0`, `x_B = 1`):
the residual before is `1`; the solve with `B'` gives `δ = 1`, and the residual after is `2`,
strictly larger in absolute value.  A correction made with the factorization of another basis
is not safe. -/
theorem a_wrong_factor_can_raise_the_residual :
    let B : Fin 1 → Fin 1 → Rat := fun _ _ => 1
    let B' : Fin 1 → Fin 1 → Rat := fun _ _ => -1
    let N : Fin 1 → Fin 1 → Rat := fun _ _ => 0
    let xN : Fin 1 → Rat := fun _ => 0
    let xB : Fin 1 → Rat := fun _ => 1
    let δ : Fin 1 → Rat := fun _ => 1
    B' 0 0 ≠ B 0 0 ∧
    residual B N xB xN 0 = 1 ∧
    (∀ i, mulVec B' δ i = - residual B N xB xN i) ∧
    residual B N (fun j => xB j + δ j) xN 0 = 2 ∧
    qabs (residual B N xB xN 0) < qabs (residual B N (fun j => xB j + δ j) xN 0) := by
  intro B B' N xN xB δ
  have hr : residual B N xB xN 0 = 1 := by
    simp [B, N, xN, xB, residual, mulVec, sumN_one] <;> grind
  have hr2 : residual B N (fun j => xB j + δ j) xN 0 = 2 := by
    simp [B, N, xN, xB, δ, residual, mulVec, sumN_one] <;> grind
  refine ⟨by simp [B, B']; grind, hr, ?_, hr2, ?_⟩
  · intro i
    simp [B, B', N, xN, xB, δ, residual, mulVec, sumN_one] <;> grind
  · rw [hr, hr2]; simp [qabs]; grind

/-! ## T7: the residual sums every column -/

/-- T7: the row sum over all structural columns equals the sum over the basic ones plus the sum
over the nonbasic ones, for any split `basic`: summing every column in one loop computes the
same residual as `B·x_B + N·x_N`. -/
theorem residual_sums_every_column {m n : Nat} (A : Fin m → Fin n → Rat) (x : Fin n → Rat)
    (basic : Fin n → Bool) (i : Fin m) :
    sumN n (fun j => A i j * x j) =
      sumN n (fun j => if basic j then A i j * x j else 0) +
      sumN n (fun j => if basic j then 0 else A i j * x j) := by
  rw [← sumN_add]
  apply sumN_congr
  intro j
  cases basic j <;> simp <;> grind

end ResidualCorrection

#print axioms ResidualCorrection.correction_is_exact
#print axioms ResidualCorrection.spec_form_is_the_same_step
#print axioms ResidualCorrection.spec_form_at_zero
#print axioms ResidualCorrection.corrected_point_is_the_basic_solution
#print axioms ResidualCorrection.corrected_point_does_not_depend_on_the_start
#print axioms ResidualCorrection.second_correction_is_zero
#print axioms ResidualCorrection.without_injectivity_the_correction_is_not_unique
#print axioms ResidualCorrection.inexact_solve_leaves_the_difference_of_the_matrices
#print axioms ResidualCorrection.a_wrong_factor_can_raise_the_residual
#print axioms ResidualCorrection.residual_sums_every_column
