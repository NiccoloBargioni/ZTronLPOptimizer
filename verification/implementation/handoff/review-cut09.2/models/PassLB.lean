namespace KnapsackCover

/-! # Copied -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

theorem lsum_append {α : Type} (f : α → Rat) :
    ∀ (xs ys : List α), lsum (xs ++ ys) f = lsum xs f + lsum ys f
  | [], ys => by simp only [lsum, List.nil_append]; grind
  | x :: xs, ys => by
    simp only [lsum, List.cons_append]
    rw [lsum_append f xs ys]; grind

/-- An item of a knapsack row: its column, its weight, whether it is complemented. -/
structure Item where
  col : Nat
  w : Rat
  comp : Bool
  deriving DecidableEq

/-- The knapsack value of an item at the point `x`: `x_col`, or `1 − x_col` if complemented. -/
def xhat (x : Nat → Rat) (j : Item) : Rat := if j.comp then 1 - x j.col else x j.col

/-- The weight of a selection. -/
def wsum (xs : List Item) : Rat := lsum xs (fun j => j.w)

theorem wsum_append (xs ys : List Item) : wsum (xs ++ ys) = wsum xs + wsum ys :=
  lsum_append _ xs ys

theorem wsum_single (j : Item) : wsum [j] = j.w := by simp only [wsum, lsum]; grind

/-! # Review CUT-09.2: the pass with any sound test (the code's lower bounds) -/

/-- One pass whose drop test is any predicate `t kept rest` (the code: the downward sum of the
weights kept, in the order kept, plus the downward suffix sum of `rest`, above the capacity). -/
def passT (t : List Item → List Item → Bool) : List Item → List Item → List Item
  | kept, [] => kept
  | kept, j :: rest => if t kept rest then passT t kept rest else passT t (kept ++ [j]) rest

/-- If every "yes" of the test is true of the exact weights, the pass keeps a cover: no
positivity of the weights, no minimality, needed. -/
theorem passT_cover (cap : Rat) (t : List Item → List Item → Bool)
    (ht : ∀ k r, t k r = true → cap < wsum k + wsum r) :
    ∀ (rest kept : List Item), cap < wsum kept + wsum rest → cap < wsum (passT t kept rest)
  | [], kept, h => by
    simp only [passT]; have e : wsum [] = 0 := rfl; rw [e] at h; grind
  | r :: rest, kept, h => by
    by_cases hc : t kept rest = true
    · simp only [passT, hc, ↓reduceIte]
      exact passT_cover cap t ht rest kept (ht kept rest hc)
    · simp only [passT, hc]
      apply passT_cover cap t ht rest (kept ++ [r])
      have e : wsum (r :: rest) = r.w + wsum rest := rfl
      rw [wsum_append, wsum_single]; rw [e] at h; grind

theorem passT_from_cover (C : List Item) (cap : Rat) (t : List Item → List Item → Bool)
    (ht : ∀ k r, t k r = true → cap < wsum k + wsum r) (hcov : cap < wsum C) :
    cap < wsum (passT t [] C) :=
  passT_cover cap t ht C [] (by have e : wsum [] = 0 := rfl; rw [e]; grind)

/-- A sound test that is not the exact one gives a cover that need not be minimal: weights
1, 1, ε, ε (ε = 2⁻⁵³), capacity 1, a test that says "no" whenever the exact margin is below
2⁻⁵² (as the downward sums do here) keeps [1, ε, ε], and without one ε it is 1 + ε > 1. -/
theorem passT_not_minimal :
    let e : Rat := 1 / 9007199254740992
    let C : List Item := [⟨0, 1, false⟩, ⟨1, 1, false⟩, ⟨2, e, false⟩, ⟨3, e, false⟩]
    let t : List Item → List Item → Bool := fun k r => decide (1 + 2 * e ≤ wsum k + wsum r)
    (passT t [] C).map (·.col) = [1, 2, 3] ∧ (1 : Rat) < wsum [⟨1, 1, false⟩, ⟨2, e, false⟩] := by
  decide +kernel

end KnapsackCover
#print axioms KnapsackCover.passT_from_cover
#print axioms KnapsackCover.passT_not_minimal
