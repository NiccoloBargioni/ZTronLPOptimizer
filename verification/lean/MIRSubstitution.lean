/-
  MIRSubstitution.lean — exact-arithmetic claims behind the base inequality and the bound
  substitution of the MIR cuts (SPECIFICATION-v0.2.md §6.10, rows CUT-19.1 to CUT-19.6).

  The setting.  A base inequality `Σ_j a_j·x_j ≤ b` is one side of a problem row
  `rl ≤ Σ a_j·x_j ≤ ru` (the lower side negated).  Each continuous column is replaced by its
  distance `t ≥ 0` from a bound: `t = x − l` (lower bound), `t = u − x` (upper bound) or
  `t = U·y − x` (a variable upper bound `x ≤ U·y` read from a two-entry row, `y` an integer
  column whose coefficient gains `a·U`).  Each integer column is replaced by `x̄ ≥ 0`, an
  integer: `x̄ = x − L` (shift, `L = ⌊l⌋`) or `x̄ = U − x` (complement, `U = ⌈u⌉`).  The result
  `Σ a′_j·x̄_j + Σ c′_j·t_j ≤ b′` is the same inequality.  A test oracle checks cuts on small
  mixed models by listing the integer assignments and solving an LP over the continuous
  columns for each.

  Sections: B (the bases), V (variable upper bounds), C (one continuous term), I (one integer
  term), S (the whole row keeps its slack), O (the mixed oracle).
  Section W (a stored row that is implied by its base: rounded side up, binary coefficients down).

  Self-contained; core Lean only (no Mathlib); everything over `Rat` (and `Int` where
  integrality is meant).  `lsum` is copied from KnapsackRow.lean / GomorySubstitution.lean.
  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRSubstitution.lean
-/

namespace MIRSubstitution

/-! # Copied from GomorySubstitution.lean -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-! # Helpers -/

/-- A sum of pointwise sums is the sum of the sums. -/
theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

/-- Pointwise equal summands give equal sums. -/
theorem lsum_congr {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x = g x) → lsum xs f = lsum xs g
  | [], _ => rfl
  | x :: xs, h => by
    simp only [lsum]
    rw [h x (List.mem_cons_self ..), lsum_congr f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))]

/-- `Σ f = Σ g + Σ h` when `f = g + h` at every element. -/
theorem lsum_split {α : Type} (f g h : α → Rat) (xs : List α)
    (hf : ∀ x ∈ xs, f x = g x + h x) : lsum xs f = lsum xs g + lsum xs h := by
  rw [lsum_congr f (fun x => g x + h x) xs hf, lsum_add]

/-- `a·(−b/a) = −b` for `a ≠ 0`. -/
theorem mul_neg_div (a b : Rat) (ha : a ≠ 0) : a * (-b / a) = -b := by
  rw [Rat.div_def]; have := Rat.mul_inv_cancel a ha; grind

/-- `(n : Rat) − (L : Rat)` is the cast of the integer `n − L`. -/
theorem cast_sub (n L : Int) : (n : Rat) - (L : Rat) = ((n - L : Int) : Rat) := by
  rw [Rat.intCast_sub]

/-- For integers, `L − 1 < n` (in `Rat`) gives `L ≤ n` (in `Rat`). -/
theorem int_le_of_sub_one_lt (n L : Int) (h : (L : Rat) - 1 < (n : Rat)) : (L : Rat) ≤ (n : Rat) := by
  have e : ((L - 1 : Int) : Rat) = (L : Rat) - 1 := by rw [Rat.intCast_sub, Rat.intCast_one]
  rw [← e] at h
  have := Rat.intCast_lt_intCast.mp h
  exact Rat.intCast_le_intCast.mpr (by omega)

/-! # B: the bases (CUT-19.3) -/

/-- **B1.** The two bases of a ranged row hold where the row does. -/
theorem B1_bases_hold (rl ru S : Rat) (h1 : rl ≤ S) (h2 : S ≤ ru) : S ≤ ru ∧ -S ≤ -rl := by
  grind

/-- **B2.** Conversely, the two bases give the row. -/
theorem B2_bases_give_row (rl ru S : Rat) (h1 : S ≤ ru) (h2 : -S ≤ -rl) : rl ≤ S ∧ S ≤ ru := by
  grind

/-- **B3.** The row's example `1 ≤ x + 2y ≤ 4`. -/
theorem B3_example (x y : Rat) :
    (1 ≤ x + 2 * y ∧ x + 2 * y ≤ 4) ↔ (x + 2 * y ≤ 4 ∧ -x - 2 * y ≤ -1) := by
  grind

/-! # V: variable upper bounds read from a two-entry row (CUT-19.4) -/

/-- **V1.** `ax > 0`, `ax·x + ay·y ≤ 0` give `x ≤ (−ay/ax)·y`. -/
theorem V1_positive (ax ay x y : Rat) (h0 : 0 < ax) (h : ax * x + ay * y ≤ 0) :
    x ≤ (-ay / ax) * y := by
  have hq := mul_neg_div ax ay (by grind)
  apply Classical.byContradiction
  intro hn
  have h1 := Rat.mul_pos h0 (show 0 < x - (-ay / ax) * y by grind)
  have e : ax * (x - (-ay / ax) * y) = ax * x + ay * y := by
    have e2 : ax * ((-ay / ax) * y) = (ax * (-ay / ax)) * y := (Rat.mul_assoc _ _ _).symm
    rw [hq] at e2; grind
  rw [e] at h1
  grind

/-- **V2.** `ax < 0`, `0 ≤ ax·x + ay·y` give `x ≤ (−ay/ax)·y`. -/
theorem V2_negative (ax ay x y : Rat) (h0 : ax < 0) (h : 0 ≤ ax * x + ay * y) :
    x ≤ (-ay / ax) * y := by
  have hq := mul_neg_div ax ay (by grind)
  apply Classical.byContradiction
  intro hn
  have h1 := Rat.mul_pos (show 0 < -ax by grind) (show 0 < x - (-ay / ax) * y by grind)
  have e : (-ax) * (x - (-ay / ax) * y) = -(ax * x + ay * y) := by
    have e2 : ax * ((-ay / ax) * y) = (ax * (-ay / ax)) * y := (Rat.mul_assoc _ _ _).symm
    rw [hq] at e2; grind
  rw [e] at h1
  grind

/-- **V3.** A bound rounded upward is still a bound (for `y ≥ 0`). -/
theorem V3_round_up (u u' x y : Rat) (hu : u ≤ u') (hy : 0 ≤ y) (h : x ≤ u * y) : x ≤ u' * y := by
  have := Rat.mul_nonneg (show 0 ≤ u' - u by grind) hy
  grind

/-- **V4.** A bound rounded downward is not: `ax = 1`, `ay = −5`, `x = 5`, `y = 1`, `u' = 4`. -/
theorem V4_round_down_fails :
    ∃ ax ay x y u' : Rat, 0 < ax ∧ (y = 0 ∨ y = 1) ∧ u' < -ay / ax ∧
      ax * x + ay * y ≤ 0 ∧ u' * y < x :=
  ⟨1, -5, 5, 1, 4, by decide +kernel⟩

/-- **V5.** The examples `x − 5y ≤ 0 → x ≤ 5y` and `0 ≤ −2x + 8y → x ≤ 4y`. -/
theorem V5_examples (x y : Rat) :
    (x - 5 * y ≤ 0 → x ≤ 5 * y) ∧ (0 ≤ -2 * x + 8 * y → x ≤ 4 * y) := by
  constructor
  · intro h
    have := V1_positive 1 (-5) x y (by decide +kernel) (by grind)
    have e : (-(-5 : Rat) / 1) = 5 := by decide +kernel
    rw [e] at this; exact this
  · intro h
    have := V2_negative (-2) 8 x y (by decide +kernel) (by grind)
    have e : (-(8 : Rat) / (-2)) = 4 := by decide +kernel
    rw [e] at this; exact this

/-- **V6.** A side that is not 0 gives no such bound: `x = 1`, `y = 0`. -/
theorem V6_nonzero_side :
    ∃ x y : Rat, x - 5 * y ≤ 1 ∧ y = 0 ∧ ∀ u : Rat, ¬ (x ≤ u * y) := by
  refine ⟨1, 0, by decide +kernel, rfl, fun u h => ?_⟩
  rw [Rat.mul_zero] at h
  exact absurd h (by decide +kernel)

/-- **V7.** V3 needs `0 ≤ y`: `u = 0`, `u' = 1`, `y = −1`, `x = 0`. -/
theorem V7_needs_nonneg_y :
    ∃ u u' x y : Rat, u ≤ u' ∧ y < 0 ∧ x ≤ u * y ∧ u' * y < x :=
  ⟨0, 1, 0, -1, by decide +kernel⟩

/-! # C: one continuous term `a·x` (CUT-19.5) -/

/-- **C1.** Lower bound, `t = x − l`. -/
theorem C1_lower (a l x : Rat) :
    a * x = a * (x - l) + a * l ∧ (l ≤ x ↔ 0 ≤ x - l) := by
  grind

/-- **C2.** Upper bound, `t = u − x`. -/
theorem C2_upper (a u x : Rat) :
    a * x = (-a) * (u - x) + a * u ∧ (x ≤ u ↔ 0 ≤ u - x) := by
  grind

/-- **C3.** Variable upper bound, `t = U·y − x`. -/
theorem C3_vub (a U x y : Rat) :
    a * x = (a * U) * y + (-a) * (U * y - x) ∧ (x ≤ U * y ↔ 0 ≤ U * y - x) := by
  grind

/-- **C4.** A rounded-up bound `U' ≥ U` with `0 ≤ y`, `x ≤ U·y`: `t' = U'·y − x ≥ 0` and the
identity holds. -/
theorem C4_vub_rounded (a U U' x y : Rat) (hU : U ≤ U') (hy : 0 ≤ y) (h : x ≤ U * y) :
    0 ≤ U' * y - x ∧ a * x = (a * U') * y + (-a) * (U' * y - x) := by
  have := V3_round_up U U' x y hU hy h
  grind

/-! # I: one integer term `a·x` (CUT-19.6) -/

/-- **I1.** Shift, `x̄ = x − L`. -/
theorem I1_shift (a : Rat) (n L : Int) :
    a * (n : Rat) = a * ((n : Rat) - (L : Rat)) + a * (L : Rat) := by
  grind

/-- **I2.** Complement, `x̄ = U − x`. -/
theorem I2_complement (a : Rat) (n U : Int) :
    a * (n : Rat) = (-a) * ((U : Rat) - (n : Rat)) + a * (U : Rat) := by
  grind

/-- **I3.** `x̄` is an integer in both. -/
theorem I3_integer (n L U : Int) :
    (∃ m : Int, (n : Rat) - (L : Rat) = (m : Rat)) ∧
    (∃ m : Int, (U : Rat) - (n : Rat) = (m : Rat)) :=
  ⟨⟨n - L, cast_sub n L⟩, ⟨U - n, cast_sub U n⟩⟩

/-- **I4 (shift).** `x̄ = x − L ≥ 0` at every integer point within a tolerance `ε ∈ [0, 1)`
below the lower bound.  (`0 ≤ ε` is not used.) -/
theorem I4_shift_nonneg (ε l : Rat) (n L : Int) (_h0 : 0 ≤ ε) (h1 : ε < 1)
    (hL : (L : Rat) ≤ l) (hn : l - ε ≤ (n : Rat)) : 0 ≤ (n : Rat) - (L : Rat) := by
  have := int_le_of_sub_one_lt n L (by grind)
  grind

/-- **I4 (complement).** `x̄ = U − x ≥ 0` at every integer point within a tolerance
`ε ∈ [0, 1)` above the upper bound.  The brief's second half lists only `u ≤ U` and
`n ≤ u + ε`; it is stated here with the same `0 ≤ ε`, `ε < 1` of the first half (without
`ε < 1` it is false: `u = U = 0`, `ε = 1`, `n = 1`). `0 ≤ ε` is not used. -/
theorem I4_complement_nonneg (ε u : Rat) (n U : Int) (_h0 : 0 ≤ ε) (h1 : ε < 1)
    (hU : u ≤ (U : Rat)) (hn : (n : Rat) ≤ u + ε) : 0 ≤ (U : Rat) - (n : Rat) := by
  have := int_le_of_sub_one_lt U n (by grind)
  grind

/-- **I5.** The bound itself, when it is not an integer, does not give an integer:
`n = 0`, `l = −1/2`, `n − l = 1/2`. -/
theorem I5_fractional_bound :
    ∃ (n : Int) (l : Rat), l ≤ (n : Rat) ∧ ∀ m : Int, (n : Rat) - l ≠ (m : Rat) := by
  refine ⟨0, -1/2, by rw [Rat.intCast_zero]; decide +kernel, fun m h => ?_⟩
  rw [Rat.intCast_zero] at h
  have h' : (1/2 : Rat) = (m : Rat) := by rw [← h]; decide +kernel
  rcases (show m ≤ 0 ∨ 1 ≤ m by omega) with hm | hm
  · have := Rat.intCast_le_intCast.mpr hm
    rw [Rat.intCast_zero, ← h'] at this
    exact absurd this (by decide +kernel)
  · have := Rat.intCast_le_intCast.mpr hm
    rw [Rat.intCast_one, ← h'] at this
    exact absurd this (by decide +kernel)

/-- **I6.** Rounding the bound inward loses a point the tolerance admits:
`l = 3 + 1/10^10`, `ε = 1/10^9`, `n = 3`. -/
theorem I6_inward_rounding_loses :
    let l : Rat := 3 + 1 / 10 ^ 10
    let ε : Rat := 1 / 10 ^ 9
    let n : Rat := 3
    l - ε ≤ n ∧ l ≤ 4 ∧ 3 < l ∧ n - 4 < 0 := by
  decide +kernel

/-- **I7.** The range of `x̄`. -/
theorem I7_range (l u x L U : Rat) (h1 : l ≤ x) (h2 : x ≤ u) (h3 : L ≤ l) (h4 : u ≤ U) :
    0 ≤ x - L ∧ x - L ≤ U - L ∧ 0 ≤ U - x ∧ U - x ≤ U - L := by
  grind

/-- **I8.** The row's example `3x + 2y ≤ 25/2`, `x` complemented at 4, `y` shifted at 0. -/
theorem I8_example (x y : Rat) :
    3 * x + 2 * y - 25 / 2 = (-3) * (4 - x) + 2 * (y - 0) - 1 / 2 ∧
    (3 * x + 2 * y ≤ 25 / 2 ↔ (-3) * (4 - x) + 2 * (y - 0) ≤ 1 / 2) := by
  grind

/-! # S: the whole row keeps its slack (CUT-19.6, `substitutionPreservesTheSlack`) -/

/-- An integer term `(a, x)` before the integer substitution. -/
structure IntT where
  a : Rat
  x : Rat

/-- A continuous term at a bound (lower `l` or upper `u`): `(a, bd, x)`. -/
structure BdT where
  a : Rat
  bd : Rat
  x : Rat

/-- A continuous term at a variable upper bound `x ≤ U·y`: `(a, U, y, x)`. -/
structure VubT where
  a : Rat
  U : Rat
  y : Rat
  x : Rat

/-- An integer term at an integer bound (`L` for a shift, `U` for a complement):
`(a, bd, x)`. -/
structure IBdT where
  a : Rat
  bd : Int
  x : Rat

/-- **S1.** After the continuous substitution. -/
theorem S1_continuous (I : List IntT) (Lo Up : List BdT) (V : List VubT) (b : Rat) :
    lsum I (fun j => j.a * j.x) + lsum Lo (fun j => j.a * j.x) + lsum Up (fun j => j.a * j.x) +
      lsum V (fun j => j.a * j.x) - b =
    lsum I (fun j => j.a * j.x) + lsum Lo (fun j => j.a * (j.x - j.bd)) +
      lsum Up (fun j => (-j.a) * (j.bd - j.x)) +
      lsum V (fun j => (j.a * j.U) * j.y + (-j.a) * (j.U * j.y - j.x)) -
      (b - lsum Lo (fun j => j.a * j.bd) - lsum Up (fun j => j.a * j.bd)) := by
  have h1 := lsum_split (fun j : BdT => j.a * j.x) (fun j => j.a * (j.x - j.bd))
    (fun j => j.a * j.bd) Lo (fun j _ => by grind)
  have h2 := lsum_split (fun j : BdT => j.a * j.x) (fun j => (-j.a) * (j.bd - j.x))
    (fun j => j.a * j.bd) Up (fun j _ => by grind)
  have h3 := lsum_congr (fun j : VubT => j.a * j.x)
    (fun j => (j.a * j.U) * j.y + (-j.a) * (j.U * j.y - j.x)) V (fun j _ => by grind)
  rw [h1, h2, h3]
  grind

/-- **S2.** After the integer substitution of `Σ_shift a·x + Σ_compl a·x + R ≤ b₁`. -/
theorem S2_integer (Sh Co : List IBdT) (R b₁ : Rat) :
    lsum Sh (fun j => j.a * j.x) + lsum Co (fun j => j.a * j.x) + R - b₁ =
    lsum Sh (fun j => j.a * (j.x - (j.bd : Rat))) + lsum Co (fun j => (-j.a) * ((j.bd : Rat) - j.x)) +
      R - (b₁ - lsum Sh (fun j => j.a * (j.bd : Rat)) - lsum Co (fun j => j.a * (j.bd : Rat))) := by
  have h1 := lsum_split (fun j : IBdT => j.a * j.x) (fun j => j.a * (j.x - (j.bd : Rat)))
    (fun j => j.a * (j.bd : Rat)) Sh (fun j _ => by grind)
  have h2 := lsum_split (fun j : IBdT => j.a * j.x) (fun j => (-j.a) * ((j.bd : Rat) - j.x))
    (fun j => j.a * (j.bd : Rat)) Co (fun j _ => by grind)
  rw [h1, h2]
  grind

/-- **S3.** The whole substitution: the base holds exactly where the substituted row does,
and the two slacks are equal.  The model: the integer columns before the integer step carry
their original coefficients (list `I`) plus the `a·U` each variable upper bound adds to its
`y`; hypothesis `hmerge` says the shift list `Sh` and complement list `Co` list exactly these
integer columns with their merged coefficients (`Σ_I a·x + Σ_V (a·U)·y = Σ_Sh a·x + Σ_Co a·x`).
Then with `b′ = b − Σ_Lo a·l − Σ_Up a·u − Σ_Sh a·L − Σ_Co a·U` and the substituted left side
`Σ a′·x̄ + Σ c′·t = Σ_Sh a·(x − L) + Σ_Co (−a)·(U − x) + Σ_Lo a·(x − l) + Σ_Up (−a)·(u − x) +
Σ_V (−a)·(U·y − x)`. -/
theorem S3_slack_kept (I : List IntT) (Lo Up : List BdT) (V : List VubT) (Sh Co : List IBdT)
    (b : Rat)
    (hmerge : lsum I (fun j => j.a * j.x) + lsum V (fun j => (j.a * j.U) * j.y) =
      lsum Sh (fun j => j.a * j.x) + lsum Co (fun j => j.a * j.x)) :
    let base := lsum I (fun j => j.a * j.x) + lsum Lo (fun j => j.a * j.x) +
      lsum Up (fun j => j.a * j.x) + lsum V (fun j => j.a * j.x)
    let b' := b - lsum Lo (fun j => j.a * j.bd) - lsum Up (fun j => j.a * j.bd) -
      lsum Sh (fun j => j.a * (j.bd : Rat)) - lsum Co (fun j => j.a * (j.bd : Rat))
    let subst := lsum Sh (fun j => j.a * (j.x - (j.bd : Rat))) +
      lsum Co (fun j => (-j.a) * ((j.bd : Rat) - j.x)) +
      lsum Lo (fun j => j.a * (j.x - j.bd)) + lsum Up (fun j => (-j.a) * (j.bd - j.x)) +
      lsum V (fun j => (-j.a) * (j.U * j.y - j.x))
    (base ≤ b ↔ subst ≤ b') ∧ b - base = b' - subst := by
  intro base b' subst
  have s1 := S1_continuous I Lo Up V b
  have s2 := S2_integer Sh Co
    (lsum Lo (fun j => j.a * (j.x - j.bd)) + lsum Up (fun j => (-j.a) * (j.bd - j.x)) +
      lsum V (fun j => (-j.a) * (j.U * j.y - j.x)))
    (b - lsum Lo (fun j => j.a * j.bd) - lsum Up (fun j => j.a * j.bd))
  have hv := lsum_add (fun j : VubT => (j.a * j.U) * j.y) (fun j => (-j.a) * (j.U * j.y - j.x)) V
  have e : b - base = b' - subst := by
    simp only [base, b', subst]
    grind
  exact ⟨by grind, e⟩

/-! # W: a stored row that is implied by its base (CUT-19, the rounded substitution)

The code stores `b′` and the coefficient `g′` of each binary in doubles.  The repair keeps
`b ≤ b′` (stored right-hand side never below the exact one) and `g′ ≤ g` (stored coefficient of
a binary never above the exact one; the binary is at least 0).  The section states why that
keeps the stored row implied by the base, and the review's example where rounding to nearest
does not. -/

/-- **W1.** A larger right-hand side is weaker. -/
theorem W1_weaker_side (lhs b b' : Rat) (h : lhs ≤ b) (hb : b ≤ b') : lhs ≤ b' := by
  grind

/-- **W2.** A smaller coefficient on a variable that is at least 0 gives a smaller term. -/
theorem W2_coefficient_down (g g' y : Rat) (hg : g' ≤ g) (hy : 0 ≤ y) : g' * y ≤ g * y := by
  have := Rat.mul_nonneg (show 0 ≤ g - g' by grind) hy
  grind

/-- **W2 needs `0 ≤ y`:** `g′ = 0`, `g = 1`, `y = −1`. -/
theorem W2_needs_nonneg_y : ∃ g' g y : Rat, g' ≤ g ∧ y < 0 ∧ g * y < g' * y :=
  ⟨0, 1, -1, by decide +kernel⟩

/-- **W3 (side).** The second-order accounting `|S − (high + low)| ≤ err` and a stored
`r ≥ high + low + err` give `S ≤ r`. -/
theorem W3_side_from_accounting (S high low err r : Rat)
    (h1 : S - (high + low) ≤ err) (_h2 : (high + low) - S ≤ err) (hr : high + low + err ≤ r) :
    S ≤ r := by
  grind

/-- **W3 (coefficient).** The same accounting and a stored `r ≤ high + low − err` give
`r ≤ S`. -/
theorem W3_coefficient_from_accounting (S high low err r : Rat)
    (_h1 : S - (high + low) ≤ err) (h2 : (high + low) - S ≤ err) (hr : r ≤ high + low - err) :
    r ≤ S := by
  grind

/-- A binary term of the substituted row: the exact coefficient `g`, the stored one `g'`, the
value `y`. -/
structure BinT where
  g : Rat
  g' : Rat
  y : Rat

/-- **W4.** Every stored coefficient at most the exact one, every binary at least 0: the
stored sum is at most the exact one. -/
theorem W4_binaries_down :
    ∀ (ys : List BinT), (∀ k ∈ ys, k.g' ≤ k.g ∧ 0 ≤ k.y) →
      lsum ys (fun k => k.g' * k.y) ≤ lsum ys (fun k => k.g * k.y)
  | [], _ => by simp only [lsum]; grind
  | k :: ks, h => by
    simp only [lsum]
    have hk := h k (List.mem_cons_self ..)
    have t := W2_coefficient_down k.g k.g' k.y hk.1 hk.2
    have r := W4_binaries_down ks (fun j hj => h j (List.mem_cons_of_mem _ hj))
    grind

/-- **W5.** The stored row: `R` the part stored exactly, `ys` the binaries with stored
coefficients, `b ≤ b′`.  Where the exact substituted row holds (by S3, where the base holds),
the stored row holds. -/
theorem W5_stored_row_implied (R b b' : Rat) (ys : List BinT)
    (hys : ∀ k ∈ ys, k.g' ≤ k.g ∧ 0 ≤ k.y) (hb : b ≤ b')
    (h : R + lsum ys (fun k => k.g * k.y) ≤ b) :
    R + lsum ys (fun k => k.g' * k.y) ≤ b' := by
  have := W4_binaries_down ys hys
  grind

/-- **W6.** Complementing a binary after its coefficient was stored: the identity of
`I2_complement` for the stored `g′`, and the second step's row (from the stored row
`g′·y + R ≤ b`, with a stored `b₂′ ≥ b − g′·U`) holds where the stored row does.
Change from the brief: the brief's "for `b ≤ b′` chosen at the second step" is read as the
hypothesis `b − g′·U ≤ b₂′` alone; no further `b ≤ b′` is needed (here `b` is already the
first step's stored side). -/
theorem W6_complement_after (g' y U b R b2' : Rat) :
    g' * y - b = (-g') * (U - y) - (b - g' * U) ∧
    (b - g' * U ≤ b2' → g' * y + R ≤ b → (-g') * (U - y) + R ≤ b2') := by
  refine ⟨by grind, fun hb2 h => ?_⟩
  grind

/-- **W7.** The review's example in the exact values of the doubles:
`a` = the double 0.1, `b` = the double 0.30000000000000004, `L = 6·10^15`.
(o) the substitution `x₁ = L + x̄₁`, `x₂ = L + x̄₂` cancels the two products;
(i) `z = 3, x₁ = x₂ = L` satisfies the base; (ii) at `(z̄, x̄₁, x̄₂) = (3, 0, 0)` the row with
the right-hand side `1/4` (what rounding to nearest stored) fails; (iii) with `b` it holds;
and `1/4 < b`. -/
theorem W7_nearest_loses :
    let a : Rat := 3602879701896397 / 36028797018963968
    let b : Rat := 1351079888211149 / 4503599627370496
    let L : Rat := 6000000000000000
    (∀ zb x1 x2 : Rat, a * zb + a * (L + x1) - a * (L + x2) = a * zb + a * x1 - a * x2) ∧
    a * 3 + a * L - a * L ≤ b ∧
    ¬ (a * 3 + a * 0 - a * 0 ≤ 1 / 4) ∧
    a * 3 + a * 0 - a * 0 ≤ b ∧
    (1 / 4 : Rat) < b := by
  intro a b L
  refine ⟨fun zb x1 x2 => by grind, ?_⟩
  decide +kernel

/-- **W8.** The cut §6.10 step 3 builds from the wrong side, with `δ = a`: `β = (1/4)/a` has
floor 2 while `b/a` has floor 3; the cut `z̄ + x̄₁ − x̄₂ ≤ 2` fails at `(3, 0, 0)`, the point of
W7 (i), which the base admits. -/
theorem W8_cut_of_the_example :
    let a : Rat := 3602879701896397 / 36028797018963968
    let b : Rat := 1351079888211149 / 4503599627370496
    (2 ≤ (1 / 4) / a ∧ (1 / 4) / a < 3) ∧ (3 ≤ b / a ∧ b / a < 4) ∧
    ((1 / 4) / a).floor = 2 ∧ (b / a).floor = 3 ∧
    ¬ ((3 : Rat) + 0 - 0 ≤ 2) := by
  decide +kernel

/-! # O: the mixed oracle (CUT-19.1, CUT-19.2) -/

section Oracle

variable {Z W : Type} (F : Z → W → Prop) (g : Z → W → Rat)

/-- `m` is the minimum of `g z ·` over the feasible `w`. -/
def IsMin (z : Z) (m : Rat) : Prop := (∃ w, F z w ∧ g z w = m) ∧ (∀ w, F z w → m ≤ g z w)

/-- Each feasible assignment's LP has an optimum. -/
def Attains : Prop := ∀ z, (∃ w, F z w) → ∃ m, IsMin F g z m

/-- **O1.** With `Attains`, a cut `g ≥ β` is valid exactly when no assignment's violation
`β − minimum` is positive. -/
theorem O1_valid_iff (β : Rat) (hA : Attains F g) :
    (∀ z w, F z w → β ≤ g z w) ↔ (∀ z m, IsMin F g z m → β - m ≤ 0) := by
  constructor
  · intro h z m hm
    obtain ⟨⟨w, hw, hg⟩, _⟩ := hm
    have := h z w hw
    grind
  · intro h z w hw
    obtain ⟨m, hm⟩ := hA z ⟨w, hw⟩
    have h1 := h z m hm
    have h2 := hm.2 w hw
    grind

/-- **O3.** The optimum by assignments: a feasible point whose value is at most every
assignment's minimum is at most every feasible value.  (The hypothesis `F zs ws` of the
brief is kept but not used: the bound holds for any `(zs, ws)`; feasibility only makes it
the optimum.) -/
theorem O3_optimum (zs : Z) (ws : W) (hA : Attains F g) (_hs : F zs ws)
    (h : ∀ z m, IsMin F g z m → g zs ws ≤ m) : ∀ z w, F z w → g zs ws ≤ g z w := by
  intro z w hw
  obtain ⟨m, hm⟩ := hA z ⟨w, hw⟩
  have h1 := h z m hm
  have h2 := hm.2 w hw
  grind

end Oracle

/-- **O2.** Without `Attains` the right-to-left direction of O1 fails: `Z = Unit`, `W = Rat`,
every `w` feasible, `g z w = w` (unbounded below), `β = 0`.  No assignment has a minimum, so
the right side holds vacuously; the cut `w ≥ 0` is violated at `w = −1`. -/
theorem O2_needs_attains :
    ∃ (F : Unit → Rat → Prop) (g : Unit → Rat → Rat) (β : Rat),
      (∀ z m, IsMin F g z m → β - m ≤ 0) ∧ ¬ (∀ z w, F z w → β ≤ g z w) := by
  refine ⟨fun _ _ => True, fun _ w => w, 0, ?_, ?_⟩
  · intro z m hm
    have := hm.2 (m - 1) trivial
    exact absurd this (by grind)
  · intro h
    have := h () (-1) trivial
    exact absurd this (by decide +kernel)

/-- The feasible set of row CUT-19.2: `x ∈ {0, 1, 2, 3}`, `0 ≤ t ≤ 1`, `x + t ≤ 5/2`. -/
def Feas (x : Int) (t : Rat) : Prop :=
  0 ≤ x ∧ x ≤ 3 ∧ 0 ≤ t ∧ t ≤ 1 ∧ (x : Rat) + t ≤ 5 / 2

/-- **O4 (a).** Every feasible point has `−2 ≤ −x`, and `(2, 0)` is feasible with violation
`−2 − (−2) = 0`: the worst violation of `−x ≥ −2` is 0. -/
theorem O4a (x : Int) (t : Rat) :
    (Feas x t → (-2 : Rat) ≤ -(x : Rat)) ∧ Feas 2 0 ∧ (-2 : Rat) - (-((2 : Int) : Rat)) = 0 := by
  refine ⟨fun ⟨h0, h3, ht0, _, hs⟩ => ?_, ?_, ?_⟩
  · rcases (show x = 0 ∨ x = 1 ∨ x = 2 ∨ x = 3 by omega) with e | e | e | e <;> subst e <;>
      simp only [Rat.intCast_ofNat] at * <;> grind
  · refine ⟨by omega, by omega, ?_⟩
    simp only [Rat.intCast_ofNat]; decide +kernel
  · simp only [Rat.intCast_ofNat]; decide +kernel

/-- **O4 (b).** `(2, 1/2)` is feasible with violation `−12/5 − (−2 − 1/2) = 1/10`, and every
feasible point has `−12/5 − (−x − t) ≤ 1/10`: the worst violation of `−x − t ≥ −12/5` is 1/10. -/
theorem O4b (x : Int) (t : Rat) :
    Feas 2 (1 / 2) ∧ (-12 / 5 : Rat) - (-((2 : Int) : Rat) - 1 / 2) = 1 / 10 ∧
    (Feas x t → (-12 / 5 : Rat) - (-(x : Rat) - t) ≤ 1 / 10) := by
  refine ⟨⟨by omega, by omega, ?_⟩, ?_, fun ⟨_, _, _, _, _hs⟩ => by grind⟩
  · simp only [Rat.intCast_ofNat]; decide +kernel
  · simp only [Rat.intCast_ofNat]; decide +kernel

/-- **O4 (c).** No `t` is feasible with `x = 3`. -/
theorem O4c (t : Rat) : ¬ Feas 3 t := by
  intro ⟨_, _, ht0, _, hs⟩
  simp only [Rat.intCast_ofNat] at hs
  grind

end MIRSubstitution

#print axioms MIRSubstitution.B1_bases_hold
#print axioms MIRSubstitution.B2_bases_give_row
#print axioms MIRSubstitution.B3_example
#print axioms MIRSubstitution.V1_positive
#print axioms MIRSubstitution.V2_negative
#print axioms MIRSubstitution.V3_round_up
#print axioms MIRSubstitution.V4_round_down_fails
#print axioms MIRSubstitution.V5_examples
#print axioms MIRSubstitution.V6_nonzero_side
#print axioms MIRSubstitution.V7_needs_nonneg_y
#print axioms MIRSubstitution.C1_lower
#print axioms MIRSubstitution.C2_upper
#print axioms MIRSubstitution.C3_vub
#print axioms MIRSubstitution.C4_vub_rounded
#print axioms MIRSubstitution.I1_shift
#print axioms MIRSubstitution.I2_complement
#print axioms MIRSubstitution.I3_integer
#print axioms MIRSubstitution.I4_shift_nonneg
#print axioms MIRSubstitution.I4_complement_nonneg
#print axioms MIRSubstitution.I5_fractional_bound
#print axioms MIRSubstitution.I6_inward_rounding_loses
#print axioms MIRSubstitution.I7_range
#print axioms MIRSubstitution.I8_example
#print axioms MIRSubstitution.S1_continuous
#print axioms MIRSubstitution.S2_integer
#print axioms MIRSubstitution.S3_slack_kept
#print axioms MIRSubstitution.O1_valid_iff
#print axioms MIRSubstitution.O2_needs_attains
#print axioms MIRSubstitution.O3_optimum
#print axioms MIRSubstitution.O4a
#print axioms MIRSubstitution.O4b
#print axioms MIRSubstitution.O4c
#print axioms MIRSubstitution.W1_weaker_side
#print axioms MIRSubstitution.W2_coefficient_down
#print axioms MIRSubstitution.W2_needs_nonneg_y
#print axioms MIRSubstitution.W3_side_from_accounting
#print axioms MIRSubstitution.W3_coefficient_from_accounting
#print axioms MIRSubstitution.W4_binaries_down
#print axioms MIRSubstitution.W5_stored_row_implied
#print axioms MIRSubstitution.W6_complement_after
#print axioms MIRSubstitution.W7_nearest_loses
#print axioms MIRSubstitution.W8_cut_of_the_example
