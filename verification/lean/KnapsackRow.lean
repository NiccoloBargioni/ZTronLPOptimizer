/-
  KnapsackRow.lean — exact-arithmetic claims behind the knapsack rows of the cuts lane
  (SPECIFICATION-v0.2.md §6.6, the CUT-08 steps).

  The setting.  One side of a problem row is turned into a knapsack row `Σ w_j·x̂_j ≤ capacity`
  over binary columns with every weight above 0, from which cover cuts are taken later.  The
  upper side `Σ a_j·x_j ≤ b` is taken as it is, the lower side `r ≤ Σ a_j·x_j` negated.  A
  binary with `a_j > 0` keeps weight `a_j` on `x_j`; a binary with `a_j < 0` gets weight `−a_j`
  on its complement `x̂_j = 1 − x_j` and takes `a_j` off the capacity; a column that is not
  binary is replaced by the bound that weakens the row (`a_j·l_j` off the capacity when
  `a_j > 0`, `a_j·u_j` when `a_j < 0`); the capacity stored may be rounded upward.

  The row is modelled as four lists: `P` binaries with `a > 0`, `N` binaries with `a < 0`,
  `L` other columns with `a > 0` and a lower bound, `U` other columns with `a < 0` and an upper
  bound.  A column with `a = 0` is in no list.

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  `lsum`, `lsum_le` and
  `lsum_nonneg` are copied from GomorySubstitution.lean.  Check with:  lean KnapsackRow.lean
-/

namespace KnapsackRow

/-! # Copied from GomorySubstitution.lean -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

theorem lsum_le {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x ≤ g x) → lsum xs f ≤ lsum xs g
  | [], _ => by simp only [lsum]; exact Rat.le_refl
  | x :: xs, h => by
    simp only [lsum]
    have h1 := h x (List.mem_cons_self ..)
    have h2 := lsum_le f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

theorem lsum_nonneg {α : Type} (f : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, 0 ≤ f x) → 0 ≤ lsum xs f
  | [], _ => by simp only [lsum]; exact Rat.le_refl
  | x :: xs, h => by
    simp only [lsum]
    have h1 := h x (List.mem_cons_self ..)
    have h2 := lsum_nonneg f xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

/-! # New -/

/-- A binary column of the row: coefficient `a`, value `x`. -/
structure Bin where
  a : Rat
  x : Rat

/-- A column that is not binary: coefficient `a`, the bound used `bd` (`l` or `u`), value
`x`. -/
structure Oth where
  a : Rat
  bd : Rat
  x : Rat

/-- An item of a knapsack row: weight `w`, value `x̂`. -/
structure Item where
  w : Rat
  x : Rat

/-! ## Helpers -/

theorem lsum_neg {α : Type} (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => -f x) = -lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_neg f xs]; grind

/-- `Σ (−a)·(1 − x) = Σ a·x − Σ a`. -/
theorem lsum_compl_neg : ∀ (N : List Bin),
    lsum N (fun j => (-j.a) * (1 - j.x)) = lsum N (fun j => j.a * j.x) - lsum N (fun j => j.a)
  | [] => by simp only [lsum]; grind
  | j :: N => by simp only [lsum]; rw [lsum_compl_neg N]; grind

/-- `Σ a·(1 − x) = Σ a − Σ a·x`. -/
theorem lsum_compl_pos : ∀ (N : List Bin),
    lsum N (fun j => j.a * (1 - j.x)) = lsum N (fun j => j.a) - lsum N (fun j => j.a * j.x)
  | [] => by simp only [lsum]; grind
  | j :: N => by simp only [lsum]; rw [lsum_compl_pos N]; grind

/-- A sub-list of non-negative terms sums to at most the whole list. -/
theorem lsum_sublist_le {α : Type} (f : α → Rat) {S l : List α} (h : S.Sublist l) :
    (∀ x ∈ l, 0 ≤ f x) → lsum S f ≤ lsum l f := by
  induction h with
  | slnil => intro _; exact Rat.le_refl
  | cons a _ ih =>
    intro hf
    simp only [lsum]
    have h1 := ih (fun y hy => hf y (List.mem_cons_of_mem _ hy))
    have h2 := hf a (List.mem_cons_self ..)
    grind
  | cons_cons a _ ih =>
    intro hf
    simp only [lsum]
    have h1 := ih (fun y hy => hf y (List.mem_cons_of_mem _ hy))
    grind

/-! ## K1: the upper side -/

/-- **K1 (the upper side).** If `Σ_P a·x + Σ_N a·x + Σ_L a·x + Σ_U a·x ≤ b`, every column of
`L` has `a ≥ 0` and `l ≤ x`, every column of `U` has `a ≤ 0` and `x ≤ u`, then
`Σ_P a·x + Σ_N (−a)·(1 − x) ≤ b − Σ_N a − Σ_L a·l − Σ_U a·u`.
Hypotheses used: only the row and the bounds of the non-binary columns, with the signs of
their coefficients (`a ≥ 0` on `L`, `a ≤ 0` on `U`; the strict signs of the specification are
more than enough).  NOT used: the bounds `0 ≤ x ≤ 1` of the binaries, and the signs of the
binaries' coefficients — complementing is an identity, `(−a)·(1 − x) = a·x − a`. -/
theorem K1_upper_side (P N : List Bin) (L U : List Oth) (b : Rat)
    (hrow : lsum P (fun j => j.a * j.x) + lsum N (fun j => j.a * j.x) +
      lsum L (fun j => j.a * j.x) + lsum U (fun j => j.a * j.x) ≤ b)
    (hL : ∀ j ∈ L, 0 ≤ j.a ∧ j.bd ≤ j.x) (hU : ∀ j ∈ U, j.a ≤ 0 ∧ j.x ≤ j.bd) :
    lsum P (fun j => j.a * j.x) + lsum N (fun j => (-j.a) * (1 - j.x)) ≤
      b - lsum N (fun j => j.a) - lsum L (fun j => j.a * j.bd) - lsum U (fun j => j.a * j.bd) := by
  have h1 := lsum_le (fun j : Oth => j.a * j.bd) (fun j => j.a * j.x) L (fun j hj => by
    obtain ⟨ha, hx⟩ := hL j hj
    have := Rat.mul_nonneg ha (show 0 ≤ j.x - j.bd by grind)
    grind)
  have h2 := lsum_le (fun j : Oth => j.a * j.bd) (fun j => j.a * j.x) U (fun j hj => by
    obtain ⟨ha, hx⟩ := hU j hj
    have := Rat.mul_nonneg (show 0 ≤ -j.a by grind) (show 0 ≤ j.bd - j.x by grind)
    grind)
  rw [lsum_compl_neg]
  grind

/-! ## K2: the lower side -/

/-- **K2 (the lower side, negated).** `r ≤ Σ a·x` gives `Σ (−a)·x ≤ −r`: the lower side is an
upper side of the row with coefficients `−a`, so K1 applies to it. -/
theorem K2_lower_side_negated {α : Type} (cols : List α) (a x : α → Rat) (r : Rat)
    (h : r ≤ lsum cols (fun j => a j * x j)) :
    lsum cols (fun j => (-a j) * x j) ≤ -r := by
  have e : (fun j => (-a j) * x j) = (fun j => -(a j * x j)) := by funext j; grind
  rw [e, lsum_neg]
  grind

/-- **K2 (the lower side, composed with K1).** For the lower side `r ≤ Σ a·x` the lists are,
in the ORIGINAL coefficients: `Pn` binaries with `a < 0` (weight `−a` on `x`), `Nn` binaries
with `a > 0` (weight `a` on the complement `1 − x`), `Lc` other columns with `a < 0` and a lower
bound `l`, `Uc` other columns with `a > 0` and an upper bound `u` (for `−a` these are the
weakening bounds).  If `r ≤ Σ_Pn a·x + Σ_Nn a·x + Σ_Lc a·x + Σ_Uc a·x`, `a ≤ 0`, `l ≤ x` on
`Lc` and `a ≥ 0`, `x ≤ u` on `Uc`, the knapsack row of the lower side is
`Σ_Pn (−a)·x + Σ_Nn a·(1 − x) ≤ −r + Σ_Nn a + Σ_Lc a·l + Σ_Uc a·u`. -/
theorem K2_lower_side_knapsack (Pn Nn : List Bin) (Lc Uc : List Oth) (r : Rat)
    (hrow : r ≤ lsum Pn (fun j => j.a * j.x) + lsum Nn (fun j => j.a * j.x) +
      lsum Lc (fun j => j.a * j.x) + lsum Uc (fun j => j.a * j.x))
    (hL : ∀ j ∈ Lc, j.a ≤ 0 ∧ j.bd ≤ j.x) (hU : ∀ j ∈ Uc, 0 ≤ j.a ∧ j.x ≤ j.bd) :
    lsum Pn (fun j => (-j.a) * j.x) + lsum Nn (fun j => j.a * (1 - j.x)) ≤
      -r + lsum Nn (fun j => j.a) + lsum Lc (fun j => j.a * j.bd) +
        lsum Uc (fun j => j.a * j.bd) := by
  have h1 := lsum_le (fun j : Oth => j.a * j.x) (fun j => j.a * j.bd) Lc (fun j hj => by
    obtain ⟨ha, hx⟩ := hL j hj
    have := Rat.mul_nonneg (show 0 ≤ -j.a by grind) (show 0 ≤ j.x - j.bd by grind)
    grind)
  have h2 := lsum_le (fun j : Oth => j.a * j.x) (fun j => j.a * j.bd) Uc (fun j hj => by
    obtain ⟨ha, hx⟩ := hU j hj
    have := Rat.mul_nonneg ha (show 0 ≤ j.bd - j.x by grind)
    grind)
  have e : (fun j : Bin => (-j.a) * j.x) = (fun j => -(j.a * j.x)) := by funext j; grind
  rw [e, lsum_neg, lsum_compl_pos]
  grind

/-! ## K3 to K6: the knapsack row -/

/-- **K3 (a larger capacity is weaker).** A knapsack row that holds with capacity `c` holds
with every `c′ ≥ c` (the code rounds the capacity upward). -/
theorem K3_larger_capacity (items : List Item) (c c' : Rat)
    (h : lsum items (fun j => j.w * j.x) ≤ c) (hc : c ≤ c') :
    lsum items (fun j => j.w * j.x) ≤ c' := by
  grind

/-- **K4 (a complemented binary is in [0, 1]).** `0 ≤ x ≤ 1` gives `0 ≤ 1 − x ≤ 1`. -/
theorem K4_complement_in_box (x : Rat) (h0 : 0 ≤ x) (h1 : x ≤ 1) : 0 ≤ 1 - x ∧ 1 - x ≤ 1 := by
  grind

/-- **K4 (a complemented binary is binary).** `x = 0 ∨ x = 1` gives `1 − x = 0 ∨ 1 − x = 1`. -/
theorem K4_complement_binary (x : Rat) (h : x = 0 ∨ x = 1) : 1 - x = 0 ∨ 1 - x = 1 := by
  rcases h with h | h <;> subst h
  · right; decide +kernel
  · left; decide +kernel

/-- **K5 (the row holds when the weights fit).** If every weight is above 0 (`≥ 0` is
enough), every `x̂` is in `[0, 1]` (only `x̂ ≤ 1` is used) and `Σ w ≤ capacity`, then
`Σ w·x̂ ≤ capacity` at every such point. -/
theorem K5_weights_fit (items : List Item) (cap : Rat)
    (hw : ∀ j ∈ items, 0 < j.w ∧ 0 ≤ j.x ∧ j.x ≤ 1)
    (hsum : lsum items (fun j => j.w) ≤ cap) :
    lsum items (fun j => j.w * j.x) ≤ cap := by
  have h := lsum_le (fun j : Item => j.w * j.x) (fun j => j.w) items (fun j hj => by
    obtain ⟨h0, _, h2⟩ := hw j hj
    have := Rat.mul_nonneg (Rat.le_of_lt h0) (show 0 ≤ 1 - j.x by grind)
    grind)
  grind

/-- **K5 (no cover).** If every weight is above 0 and `Σ w ≤ capacity`, no sub-list of the
items has weights summing above the capacity: there is no cover. -/
theorem K5_no_cover (items : List Item) (cap : Rat) (hw : ∀ j ∈ items, 0 < j.w)
    (hsum : lsum items (fun j => j.w) ≤ cap) :
    ∀ S : List Item, S.Sublist items → lsum S (fun j => j.w) ≤ cap := by
  intro S hS
  have := lsum_sublist_le (fun j : Item => j.w) hS (fun j hj => Rat.le_of_lt (hw j hj))
  grind

/-- **K6 (a negative capacity).** If every weight is at least 0, every `x̂` at least 0 and
the capacity is below 0, no point satisfies the knapsack row. -/
theorem K6_negative_capacity (items : List Item) (cap : Rat)
    (hw : ∀ j ∈ items, 0 ≤ j.w ∧ 0 ≤ j.x) (hcap : cap < 0) :
    ¬ lsum items (fun j => j.w * j.x) ≤ cap := by
  have := lsum_nonneg (fun j : Item => j.w * j.x) items (fun j hj =>
    Rat.mul_nonneg (hw j hj).1 (hw j hj).2)
  grind

/-! ## K7: the examples -/

/-- **K7 (a).** `3x − 2y ≤ 2` over binaries: by K1 with `P = [3·x]`, `N = [−2·y]`, the
knapsack row is `3·x + 2·(1 − y) ≤ 4` (weights 3 and 2, `y` complemented, capacity
`2 − (−2) = 4`). -/
theorem K7a_complement (x y : Rat) (h : 3 * x - 2 * y ≤ 2) : 3 * x + 2 * (1 - y) ≤ 4 := by
  have := K1_upper_side [⟨3, x⟩] [⟨-2, y⟩] [] [] 2
    (by simp only [lsum]; grind) (by simp) (by simp)
  simp only [lsum] at this
  grind

/-- **K7 (b).** `3x + 4y + w ≤ 9` with `w ∈ [1, 5]` (not binary, `a = 1 > 0`, lower bound 1):
by K1 with `L = [1·w, l = 1]`, the knapsack row is `3x + 4y ≤ 8`. -/
theorem K7b_bound (x y w : Rat) (hw : 1 ≤ w) (h : 3 * x + 4 * y + w ≤ 9) :
    3 * x + 4 * y ≤ 8 := by
  have := K1_upper_side [⟨3, x⟩, ⟨4, y⟩] [] [⟨1, 1, w⟩] [] 9
    (by simp only [lsum]; grind)
    (by intro j hj; simp at hj; subst hj; exact ⟨show (0 : Rat) ≤ 1 by decide +kernel, hw⟩) (by simp)
  simp only [lsum] at this
  grind

/-- **K7 (c, negated).** The lower side of `2 ≤ x + y + z ≤ 5/2` is `−x − y − z ≤ −2` (K2). -/
theorem K7c_lower_negated (x y z : Rat) (h : 2 ≤ x + y + z) : -x - y - z ≤ -2 := by
  have := K2_lower_side_negated [x, y, z] (fun _ => 1) (fun t => t) 2
    (by simp only [lsum]; grind)
  simp only [lsum] at this
  grind

/-- **K7 (c, the knapsack row).** After complementing all three, the lower side of
`2 ≤ x + y + z` is weights 1, 1, 1 on `x̄, ȳ, z̄` with capacity `−2 + 3 = 1` (K2 composed,
`Nn` = the three binaries). -/
theorem K7c_lower_knapsack (x y z : Rat) (h : 2 ≤ x + y + z) :
    1 * (1 - x) + 1 * (1 - y) + 1 * (1 - z) ≤ 1 := by
  have := K2_lower_side_knapsack [] [⟨1, x⟩, ⟨1, y⟩, ⟨1, z⟩] [] [] 2
    (by simp only [lsum]; grind) (by simp) (by simp)
  simp only [lsum] at this
  grind

/-- **K7 (d).** `x + y ≤ 5` over binaries: the weights sum to `2 ≤ 5`, so (K5) the row holds
at every point of `[0, 1]²` and no sub-list of the items is a cover. -/
theorem K7d_no_cover (x y : Rat) (hx0 : 0 ≤ x) (hx1 : x ≤ 1) (hy0 : 0 ≤ y) (hy1 : y ≤ 1) :
    lsum [(⟨1, x⟩ : Item), ⟨1, y⟩] (fun j => j.w * j.x) ≤ 5 ∧
    ∀ S : List Item, S.Sublist [⟨1, x⟩, ⟨1, y⟩] → lsum S (fun j => j.w) ≤ 5 := by
  have hw : ∀ j ∈ [(⟨1, x⟩ : Item), ⟨1, y⟩], 0 < j.w := by
    intro j hj; simp at hj
    rcases hj with h | h <;> subst h <;> exact (show (0 : Rat) < 1 by decide +kernel)
  have hsum : lsum [(⟨1, x⟩ : Item), ⟨1, y⟩] (fun j => j.w) ≤ 5 := by
    simp only [lsum]; decide +kernel
  refine ⟨K5_weights_fit _ 5 (fun j hj => ?_) hsum, K5_no_cover _ 5 hw hsum⟩
  simp at hj
  rcases hj with h | h <;> subst h <;> exact ⟨show (0 : Rat) < 1 by decide +kernel, by assumption, by assumption⟩

/-! ## K8: the bound must be the weakening one -/

/-- **K8 (the other bound is wrong).** The row `3x + w ≤ 4`, `x` binary, `w ∈ [1, 5]` not
binary with `a = 1 > 0`.  The weakening bound `l = 1` gives `3x ≤ 3`; the other bound `u = 5`
gives `3x ≤ −1`.  The point `x = 1`, `w = 1` satisfies the row (`4 ≤ 4`) and its bounds, and
the knapsack row with `l` (`3 ≤ 3`), but violates the one with `u` (`3 > −1`). -/
theorem K8_other_bound_fails :
    let a : Rat := 1
    let l : Rat := 1
    let u : Rat := 5
    let x : Rat := 1
    let w : Rat := 1
    (x = 0 ∨ x = 1) ∧ l ≤ w ∧ w ≤ u ∧ 3 * x + a * w ≤ 4 ∧
    3 * x ≤ 4 - a * l ∧ 4 - a * l = 3 ∧
    4 - a * u = -1 ∧ ¬ (3 * x ≤ 4 - a * u) := by
  decide +kernel

end KnapsackRow

#print axioms KnapsackRow.K1_upper_side
#print axioms KnapsackRow.K2_lower_side_negated
#print axioms KnapsackRow.K2_lower_side_knapsack
#print axioms KnapsackRow.K3_larger_capacity
#print axioms KnapsackRow.K4_complement_in_box
#print axioms KnapsackRow.K4_complement_binary
#print axioms KnapsackRow.K5_weights_fit
#print axioms KnapsackRow.K5_no_cover
#print axioms KnapsackRow.K6_negative_capacity
#print axioms KnapsackRow.K7a_complement
#print axioms KnapsackRow.K7b_bound
#print axioms KnapsackRow.K7c_lower_negated
#print axioms KnapsackRow.K7c_lower_knapsack
#print axioms KnapsackRow.K7d_no_cover
#print axioms KnapsackRow.K8_other_bound_fails
