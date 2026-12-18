-- Reviewer: the "sums do not depend on the order" of KnapsackCover.lean's header, which the
-- application of V2 to positions (cover ++ extension ++ rest, against the row in position order) uses.
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

theorem lsum_perm {α : Type} (f : α → Rat) {l l' : List α} (h : l.Perm l') :
    lsum l f = lsum l' f := by
  induction h with
  | nil => rfl
  | cons x _ ih => simp only [lsum]; rw [ih]
  | swap x y l => simp only [lsum]; grind
  | trans _ _ ih1 ih2 => rw [ih1, ih2]

#print axioms lsum_perm
