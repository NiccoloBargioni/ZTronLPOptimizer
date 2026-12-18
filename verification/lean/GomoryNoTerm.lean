/-
  GomoryNoTerm.lean — the exact-arithmetic claim behind step CUT-07.2 (the cuts lane of
  SPECIFICATION-v0.2.md): the row step's `.noTerm` refusal.

  The setting.  After the shift, every term left in a tableau row has an exact integer
  coefficient `a_j` on an integer-valued `t_j` (or an exact `0` coefficient on any `t`), with no
  error, and the row's right-hand side is known only to within `e` of a number `v` whose
  fraction `f = v − ⌊v⌋` lies strictly between 0 and 1.  The step already refused, as
  `.trivial`, every row with `e ≥ min(f, 1 − f)`.  The claim: with `e < f` and `e < 1 − f`, no
  integer point satisfies the row (the left side is an integer; no integer lies within `e` of
  `v`), so `.noTerm` refuses only rows that cut off every integer point.

  Self-contained; core Lean only (no Mathlib); everything over `Rat` and `Int`.  `qabs` and its
  helpers, `lsum`, `isum` and `isum_cast` are copied from GomorySubstitution.lean.  Concrete
  numbers are checked by `decide +kernel`.  Check with:  lean GomoryNoTerm.lean
-/

namespace GomoryNoTerm

/-! # Copied from GomorySubstitution.lean -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem le_qabs (x : Rat) : x ≤ qabs x := by unfold qabs; split <;> grind
theorem neg_le_qabs (x : Rat) : -x ≤ qabs x := by unfold qabs; split <;> grind

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-- `isum zs = Σ a·t` over integer pairs, in `Int`. -/
def isum : List (Int × Int) → Int
  | [] => 0
  | p :: ps => p.1 * p.2 + isum ps

theorem isum_cast : ∀ (zs : List (Int × Int)),
    lsum zs (fun p => (p.1 : Rat) * (p.2 : Rat)) = ((isum zs : Int) : Rat)
  | [] => rfl
  | p :: ps => by
    simp only [lsum, isum]
    rw [isum_cast ps, Rat.intCast_add, Rat.intCast_mul]

/-! # New -/

/-- Terms with an exact `0` coefficient add nothing, whatever their `t`. -/
theorem lsum_zero_terms : ∀ (zs : List Rat), lsum zs (fun t => 0 * t) = 0
  | [] => rfl
  | t :: ts => by simp only [lsum]; rw [lsum_zero_terms ts]; grind

/-- **N1 (the gap).** For integers `z`, `k` and rationals `v`, `e` with `0 < v − k < 1`,
`0 ≤ e`, `e < v − k` and `e < 1 − (v − k)`: `|z − v| ≤ e` is false.  No integer lies within
`e` of `v`.  (Only `e < v − k` and `e < 1 − (v − k)` are used; the other three
hypotheses are kept as the row step states them.) -/
theorem N1_gap (z k : Int) (v e : Rat) (_hf0 : 0 < v - k) (_hf1 : v - k < 1) (_he0 : 0 ≤ e)
    (he1 : e < v - k) (he2 : e < 1 - (v - k)) : ¬ qabs ((z : Rat) - v) ≤ e := by
  intro h
  have h1 := le_qabs ((z : Rat) - v)
  have h2 := neg_le_qabs ((z : Rat) - v)
  by_cases hz : z ≤ k
  · have := Rat.intCast_le_intCast.mpr hz
    grind
  · have hz' : k + 1 ≤ z := by omega
    have h3 := Rat.intCast_le_intCast.mpr hz'
    rw [Rat.intCast_add] at h3
    have h4 : ((1 : Int) : Rat) = 1 := rfl
    grind

/-- **N2 (the row).** A row whose terms are integer coefficients `a_j` on integer values
`t_j`, `β = Σ a_j·t_j` (in `Rat`), with right-hand side within `e` of `v`, `|β − v| ≤ e`, under
N1's hypotheses on `v`, `k`, `e`: impossible. -/
theorem N2_row (ts : List (Int × Int)) (β v e : Rat) (k : Int)
    (hβ : β = lsum ts (fun p => (p.1 : Rat) * (p.2 : Rat))) (hrow : qabs (β - v) ≤ e)
    (hf0 : 0 < v - k) (hf1 : v - k < 1) (he0 : 0 ≤ e)
    (he1 : e < v - k) (he2 : e < 1 - (v - k)) : False := by
  rw [hβ, isum_cast] at hrow
  exact N1_gap (isum ts) k v e hf0 hf1 he0 he1 he2 hrow

/-- **N2 (with zero terms).** The same with extra terms whose coefficient is an exact `0` and
whose `t` is any rational: `β = Σ a_j·t_j + Σ 0·t`, still impossible. -/
theorem N2_row_with_zero_terms (ts : List (Int × Int)) (zs : List Rat) (β v e : Rat) (k : Int)
    (hβ : β = lsum ts (fun p => (p.1 : Rat) * (p.2 : Rat)) + lsum zs (fun t => 0 * t))
    (hrow : qabs (β - v) ≤ e)
    (hf0 : 0 < v - k) (hf1 : v - k < 1) (he0 : 0 ≤ e)
    (he1 : e < v - k) (he2 : e < 1 - (v - k)) : False := by
  rw [lsum_zero_terms, show ∀ q : Rat, q + 0 = q from fun q => by grind] at hβ
  exact N2_row ts β v e k hβ hrow hf0 hf1 he0 he1 he2

/-- **N3 (as the code decides it).** With `f = v − k` and `M = min(f, 1 − f)`, the test
`e < M` gives both `e < f` and `e < 1 − f`. -/
theorem N3_min_test (f e : Rat) (h : e < min f (1 - f)) : e < f ∧ e < 1 - f := by
  rw [Rat.min_def] at h; split at h <;> grind

/-- **N3 (the row, as the code decides it).** `0 < f = v − k < 1`, `0 ≤ e < min(f, 1 − f)`,
integer terms (and exact-zero terms) with `|β − v| ≤ e`: impossible. -/
theorem N3_row_by_min (ts : List (Int × Int)) (zs : List Rat) (β v e : Rat) (k : Int)
    (hβ : β = lsum ts (fun p => (p.1 : Rat) * (p.2 : Rat)) + lsum zs (fun t => 0 * t))
    (hrow : qabs (β - v) ≤ e) (hf0 : 0 < v - k) (hf1 : v - k < 1) (he0 : 0 ≤ e)
    (hM : e < min (v - k) (1 - (v - k))) : False := by
  obtain ⟨he1, he2⟩ := N3_min_test (v - k) e hM
  exact N2_row_with_zero_terms ts zs β v e k hβ hrow hf0 hf1 he0 he1 he2

/-- **N4 (the test's numbers, directly).** `2·x = 5` has no integer solution. -/
theorem N4_direct : ∀ x : Int, 2 * x ≠ 5 := by
  intro x; omega

/-- **N4 (the test's numbers, as a row).** The row `2·x = 5` divided by 2: one term with
coefficient `1` on the integer `x`, right-hand side `v = 5/2` exact (`e = 0`), `k = 2`
(`f = 1/2`).  By N2, no integer `x` has `x = 5/2`; and so no integer has `2·x = 5` in `Rat`. -/
theorem N4_as_a_row (x : Int) : ¬ ((x : Rat) = 5 / 2) := by
  intro h
  apply N2_row [(1, x)] (x : Rat) (5 / 2) 0 2
  · simp only [lsum]
    have : ((1 : Int) : Rat) = 1 := rfl
    rw [this]; grind
  · rw [h]; decide +kernel
  all_goals decide +kernel

/-- **N4 (the unscaled row in `Rat`).** For every integer `x`, `2·x ≠ 5` in `Rat`. -/
theorem N4_unscaled (x : Int) : 2 * (x : Rat) ≠ 5 := by
  intro h
  exact N4_as_a_row x (by grind)

/-- **N5 (the hypothesis is needed: `e = f`).** `v = 1/4`, `k = 0` (`f = 1/4`), `e = 1/4 = f`:
every hypothesis of N1 holds but `e < f`, and the integer `z = 0` is exactly `e` away
(`|0 − 1/4| = 1/4 ≤ e`).  So the earlier `.trivial` refusal (of `e ≥ min(f, 1 − f)`) is what
makes the claim true. -/
theorem N5_e_equal_f :
    let v : Rat := 1/4
    let k : Int := 0
    let e : Rat := 1/4
    let z : Int := 0
    0 < v - k ∧ v - k < 1 ∧ 0 ≤ e ∧ e = v - k ∧ e < 1 - (v - k) ∧
    qabs ((z : Rat) - v) ≤ e := by
  decide +kernel

/-- **N5 (mirror: `e = 1 − f`).** `v = 3/4`, `k = 0` (`f = 3/4`), `e = 1/4 = 1 − f`: every
hypothesis of N1 holds but `e < 1 − f`, and the integer `z = 1` is exactly `e` away. -/
theorem N5_e_equal_one_minus_f :
    let v : Rat := 3/4
    let k : Int := 0
    let e : Rat := 1/4
    let z : Int := 1
    0 < v - k ∧ v - k < 1 ∧ 0 ≤ e ∧ e < v - k ∧ e = 1 - (v - k) ∧
    qabs ((z : Rat) - v) ≤ e := by
  decide +kernel

end GomoryNoTerm

#print axioms GomoryNoTerm.N1_gap
#print axioms GomoryNoTerm.N2_row
#print axioms GomoryNoTerm.N2_row_with_zero_terms
#print axioms GomoryNoTerm.N3_min_test
#print axioms GomoryNoTerm.N3_row_by_min
#print axioms GomoryNoTerm.N4_direct
#print axioms GomoryNoTerm.N4_as_a_row
#print axioms GomoryNoTerm.N4_unscaled
#print axioms GomoryNoTerm.N5_e_equal_f
#print axioms GomoryNoTerm.N5_e_equal_one_minus_f
