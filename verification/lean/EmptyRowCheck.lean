/-
  EmptyRowCheck.lean — core Lean 4 (no Mathlib, no imports), everything over `Rat`.

  Setting. A presolve removes every column of a row by moving its terms into the row
  bounds; the empty row then says `rl ≤ 0 ≤ ru`. One side at a time.

  Definitions
  * `rmin x y`          : `min x y`, written with `if`.
  * `tol old f E`       : the new tolerance `min old (f + E)`; `old` is today's (relative)
                          tolerance, `f ≥ 0` the base tolerance (max of feasibility tolerance
                          and the data's rounding floor), `E ≥ 0` the bound on rounding.
  * Lower side: `s` is the exact lower bound, `r` the stored one, `r - s ≤ E ∧ s - r ≤ E`.
      holds exactly  ⇔ `s ≤ 0`;  missed by more than g ⇔ `s > g`;  refused ⇔ `r > tol old f E`.
  * Upper side: `s` exact upper bound, `r` stored, same `E`.
      holds exactly  ⇔ `0 ≤ s`;  refused ⇔ `r < -(tol old f E)`.
  * `sumN n f`          : `f 0 + … + f (n-1)` (copied from SlackColumns.reference.lean).
  * `absr x`            : `|x|`, written with `if`.

  Map statement → theorem name
  * T1  exact side not refused by the new term : `exact_side_not_refused_by_the_new_term`
  * T1' exact side passes if it passed before  : `exact_side_passes_if_it_passed_before`
  * T2  refused by the new term ⇒ missed by > f: `refused_by_the_new_term_is_missed`
  * T3  passed ⇒ s ≤ f + 2E, and s ≤ old + E    : `passed_side_is_missed_by_at_most`,
                                                  `passed_side_is_missed_by_at_most_old`
  * T4  never laxer than today                  : `never_laxer`, `stricter_or_equal`
  * T5  refused ⇔ refused today or by new term  : `refused_iff`
  * T1–T5 upper side                            : same names with suffix `_upper`
  * T6  the review example (φ, t, f = 2⁻¹⁷, r = s = 200, E = 0) : `the_review_example`
  * T7  perturbed products                      : `perturbed_products`
-/

namespace EmptyRowCheck

/-! ## Tolerance -/

/-- `min x y`. -/
def rmin (x y : Rat) : Rat := if x ≤ y then x else y

/-- The new tolerance `min old (f + E)`. -/
def tol (old f E : Rat) : Rat := rmin old (f + E)

theorem tol_le_old (old f E : Rat) : tol old f E ≤ old := by
  unfold tol rmin; split <;> grind

theorem tol_le_fE (old f E : Rat) : tol old f E ≤ f + E := by
  unfold tol rmin; split <;> grind

theorem tol_cases (old f E : Rat) : tol old f E = old ∨ tol old f E = f + E := by
  unfold tol rmin; split <;> grind

/-! ## Lower side -/

theorem exact_side_not_refused_by_the_new_term {s r E f : Rat}
    (hf : 0 ≤ f) (_hE : 0 ≤ E) (hr : r - s ≤ E ∧ s - r ≤ E) :
    s ≤ 0 → r ≤ f + E := by
  intro hs; grind

theorem exact_side_passes_if_it_passed_before {s r E f old : Rat}
    (hf : 0 ≤ f) (hE : 0 ≤ E) (hr : r - s ≤ E ∧ s - r ≤ E) :
    s ≤ 0 → r ≤ old → ¬ (r > tol old f E) := by
  intro hs ho
  have h1 := exact_side_not_refused_by_the_new_term hf hE hr hs
  rcases tol_cases old f E with h | h <;> grind

theorem refused_by_the_new_term_is_missed {s r E f : Rat}
    (hr : r - s ≤ E ∧ s - r ≤ E) :
    r > f + E → s > f := by
  intro h; grind

theorem passed_side_is_missed_by_at_most {s r E f old : Rat}
    (hr : r - s ≤ E ∧ s - r ≤ E) :
    r ≤ tol old f E → s ≤ f + 2 * E := by
  intro h
  have := tol_le_fE old f E
  grind

theorem passed_side_is_missed_by_at_most_old {s r E f old : Rat}
    (hr : r - s ≤ E ∧ s - r ≤ E) :
    r ≤ tol old f E → s ≤ old + E := by
  intro h
  have := tol_le_old old f E
  grind

theorem never_laxer {r E f old : Rat} : r ≤ tol old f E → r ≤ old := by
  intro h
  have := tol_le_old old f E
  grind

theorem stricter_or_equal (old f E : Rat) : tol old f E ≤ old := tol_le_old old f E

theorem refused_iff (r old f E : Rat) : r > tol old f E ↔ (r > old ∨ r > f + E) := by
  have h1 := tol_le_old old f E
  have h2 := tol_le_fE old f E
  rcases tol_cases old f E with h | h <;> grind

/-! ## Upper side (by negation: `-s`, `-r`) -/

theorem exact_side_not_refused_by_the_new_term_upper {s r E f : Rat}
    (hf : 0 ≤ f) (hE : 0 ≤ E) (hr : r - s ≤ E ∧ s - r ≤ E) :
    0 ≤ s → -(f + E) ≤ r := by
  intro hs
  have := exact_side_not_refused_by_the_new_term (s := -s) (r := -r) hf hE
    ⟨by grind, by grind⟩ (by grind)
  grind

theorem exact_side_passes_if_it_passed_before_upper {s r E f old : Rat}
    (hf : 0 ≤ f) (hE : 0 ≤ E) (hr : r - s ≤ E ∧ s - r ≤ E) :
    0 ≤ s → -old ≤ r → ¬ (r < -(tol old f E)) := by
  intro hs ho
  have := exact_side_passes_if_it_passed_before (s := -s) (r := -r) (old := old) hf hE
    ⟨by grind, by grind⟩ (by grind) (by grind)
  grind

theorem refused_by_the_new_term_is_missed_upper {s r E f : Rat}
    (hr : r - s ≤ E ∧ s - r ≤ E) :
    r < -(f + E) → s < -f := by
  intro h
  have := refused_by_the_new_term_is_missed (s := -s) (r := -r) (E := E) (f := f)
    ⟨by grind, by grind⟩ (by grind)
  grind

theorem passed_side_is_missed_by_at_most_upper {s r E f old : Rat}
    (hr : r - s ≤ E ∧ s - r ≤ E) :
    -(tol old f E) ≤ r → -(f + 2 * E) ≤ s := by
  intro h
  have := passed_side_is_missed_by_at_most (s := -s) (r := -r) (E := E) (old := old) (f := f)
    ⟨by grind, by grind⟩ (by grind)
  grind

theorem passed_side_is_missed_by_at_most_old_upper {s r E f old : Rat}
    (hr : r - s ≤ E ∧ s - r ≤ E) :
    -(tol old f E) ≤ r → -(old + E) ≤ s := by
  intro h
  have := passed_side_is_missed_by_at_most_old (s := -s) (r := -r) (E := E) (old := old) (f := f)
    ⟨by grind, by grind⟩ (by grind)
  grind

theorem never_laxer_upper {r E f old : Rat} : -(tol old f E) ≤ r → -old ≤ r := by
  intro h
  have := never_laxer (r := -r) (E := E) (f := f) (old := old) (by grind)
  grind

theorem stricter_or_equal_upper (old f E : Rat) : -old ≤ -(tol old f E) := by
  have := tol_le_old old f E
  grind

theorem refused_iff_upper (r old f E : Rat) :
    r < -(tol old f E) ↔ (r < -old ∨ r < -(f + E)) := by
  have := refused_iff (-r) old f E
  grind

/-! ## T6: the review example -/

theorem the_review_example :
    let φ : Rat := 1 / 10000000
    let t : Rat := 10100000104
    let old : Rat := φ * (1 + t)
    let f : Rat := 1 / 131072
    let E : Rat := 0
    let r : Rat := 200
    let s : Rat := 200
    r ≤ old ∧ r > tol old f E ∧ s > f := by
  intro φ t old f E r s
  have hold : old = 10100000105 / 10000000 := by
    show (1 / 10000000 : Rat) * (1 + 10100000104) = 10100000105 / 10000000
    grind
  have htol : tol old f E = 1 / 131072 := by
    rw [hold]
    show rmin (10100000105 / 10000000) (1 / 131072 + 0) = 1 / 131072
    have hn : ¬ ((10100000105 / 10000000 : Rat) ≤ 1 / 131072 + 0) := by grind
    unfold rmin; simp only [hn, ite_false]; grind
  refine ⟨?_, ?_, ?_⟩
  · rw [hold]; show (200 : Rat) ≤ 10100000105 / 10000000; grind
  · rw [htol]; show (1 / 131072 : Rat) < 200; grind
  · show (1 / 131072 : Rat) < 200; grind

/-! ## T7: perturbed products -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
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

theorem sumN_neg (n : Nat) (f : Fin n → Rat) :
    sumN n (fun j => -(f j)) = -(sumN n f) := by
  have h := sumN_mul n (-1) f
  have e : (fun j => -(f j)) = (fun j => (-1) * f j) := by funext j; grind
  rw [e, h]; grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

/-- `|x|`. -/
def absr (x : Rat) : Rat := if 0 ≤ x then x else -x

theorem absr_bounds (x : Rat) : x ≤ absr x ∧ -x ≤ absr x := by
  unfold absr; split <;> grind

theorem absr_le {x k : Rat} (h1 : x ≤ k) (h2 : -x ≤ k) : absr x ≤ k := by
  unfold absr; split <;> grind

/-- Triangle inequality for `sumN`. -/
theorem absr_sumN_le : ∀ (n : Nat) (f : Fin n → Rat),
    absr (sumN n f) ≤ sumN n (fun j => absr (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp [sumN, absr]
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := absr_bounds (sumN n (fun i => f i.castSucc))
    have h3 := absr_bounds (f (Fin.last n))
    apply absr_le <;> grind

/-- `|δ·ε| ≤ u·u` when `|δ|, |ε| ≤ u`. -/
theorem prod_bound {δ ε u : Rat} (hu : 0 ≤ u) (hd : -u ≤ δ ∧ δ ≤ u) (he : -u ≤ ε ∧ ε ≤ u) :
    δ * ε ≤ u * u ∧ -(u * u) ≤ δ * ε := by
  by_cases hδ : 0 ≤ δ
  · have a1 := mul_le_mul_of_nonneg hδ he.2
    have a2 := mul_le_mul_of_nonneg hδ he.1
    have a3 := mul_le_mul_of_nonneg hu (show δ ≤ u from hd.2)
    grind
  · have hδ' : 0 ≤ -δ := by grind
    have a1 := mul_le_mul_of_nonneg hδ' he.2
    have a2 := mul_le_mul_of_nonneg hδ' he.1
    have a3 := mul_le_mul_of_nonneg hu (show -δ ≤ u by grind)
    grind

/-- `|x·c| ≤ k·|x|` when `|c| ≤ k`. -/
theorem absr_mul_le {x c k : Rat} (h1 : c ≤ k) (h2 : -k ≤ c) : absr (x * c) ≤ k * absr x := by
  unfold absr
  by_cases hx : 0 ≤ x
  · have a1 := mul_le_mul_of_nonneg hx h1
    have a2 := mul_le_mul_of_nonneg hx h2
    simp only [hx, ite_true]
    split <;> grind
  · have hx' : 0 ≤ -x := by grind
    have a1 := mul_le_mul_of_nonneg hx' h1
    have a2 := mul_le_mul_of_nonneg hx' h2
    simp only [hx, ite_false]
    split <;> grind

theorem perturbed_products (n : Nat) (a v δ ε : Fin n → Rat) (u : Rat) (hu : 0 ≤ u)
    (hδ : ∀ j, -u ≤ δ j ∧ δ j ≤ u) (hε : ∀ j, -u ≤ ε j ∧ ε j ≤ u) :
    absr (sumN n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) - sumN n (fun j => a j * v j))
      ≤ (2 * u + u * u) * sumN n (fun j => absr (a j * v j)) := by
  have hdiff : sumN n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) - sumN n (fun j => a j * v j)
      = sumN n (fun j => (a j * v j) * (δ j + ε j + δ j * ε j)) := by
    have e1 := sumN_neg n (fun j => a j * v j)
    have e2 := sumN_add n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) (fun j => -(a j * v j))
    have e3 : (fun j => a j * (1 + δ j) * (v j * (1 + ε j)) + -(a j * v j)) =
        (fun j => (a j * v j) * (δ j + ε j + δ j * ε j)) := by funext j; grind
    rw [e3] at e2
    grind
  rw [hdiff, ← sumN_mul]
  apply Rat.le_trans (absr_sumN_le n _)
  apply sumN_le
  intro j
  have p := prod_bound hu (hδ j) (hε j)
  have d := hδ j
  have e := hε j
  exact absr_mul_le (by grind) (by grind)

end EmptyRowCheck

#print axioms EmptyRowCheck.exact_side_not_refused_by_the_new_term
#print axioms EmptyRowCheck.exact_side_passes_if_it_passed_before
#print axioms EmptyRowCheck.refused_by_the_new_term_is_missed
#print axioms EmptyRowCheck.passed_side_is_missed_by_at_most
#print axioms EmptyRowCheck.passed_side_is_missed_by_at_most_old
#print axioms EmptyRowCheck.never_laxer
#print axioms EmptyRowCheck.stricter_or_equal
#print axioms EmptyRowCheck.refused_iff
#print axioms EmptyRowCheck.exact_side_not_refused_by_the_new_term_upper
#print axioms EmptyRowCheck.exact_side_passes_if_it_passed_before_upper
#print axioms EmptyRowCheck.refused_by_the_new_term_is_missed_upper
#print axioms EmptyRowCheck.passed_side_is_missed_by_at_most_upper
#print axioms EmptyRowCheck.passed_side_is_missed_by_at_most_old_upper
#print axioms EmptyRowCheck.never_laxer_upper
#print axioms EmptyRowCheck.stricter_or_equal_upper
#print axioms EmptyRowCheck.refused_iff_upper
#print axioms EmptyRowCheck.the_review_example
#print axioms EmptyRowCheck.perturbed_products
