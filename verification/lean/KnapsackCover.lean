/-
  KnapsackCover.lean — exact-arithmetic claims behind the cover cuts of the cuts lane
  (SPECIFICATION-v0.2.md §6.6, the CUT-09 steps).

  The setting.  A knapsack row `Σ w_j·x̂_j ≤ capacity` (KnapsackRow.lean, K1 to K4): every
  weight above 0, every `x̂_j` a binary `x_j` or the complement `1 − x_j` of one, the stored
  capacity a double not below the exact one.  §6.6: (1) take items until the weights exceed the
  capacity, then drop items while the sum stays above it (a minimal cover `C`); (2) extend `C`
  by every item with weight at least the largest of `C`; (3) the cut `Σ_{E(C)} x̂_j ≤ |C| − 1`,
  mapped back through the complementation and stored in `≥` form.

  The model.  An item is a record `Item` (its column `col`, its weight `w`, whether it is
  complemented `comp`); a point is `x : Nat → Rat` (a value per column), and the knapsack
  value of an item is `xhat x j` (`x_col` or `1 − x_col`).  The general theorems (V1, V2) take
  any value function `v : Item → Rat`.  A selection is a LIST of items: the knapsack row is over
  `C ++ X ++ R` (the cover, the items added by the extension, the rest), so a selection is a
  split of the row's items, in any order (sums do not depend on it).

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  `lsum` and its helpers
  are copied from GomorySubstitution.lean / KnapsackRow.lean.  Concrete numbers are checked
  by `decide +kernel`.  Check with:  lean KnapsackCover.lean
-/

namespace KnapsackCover

/-! # Copied -/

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

theorem lsum_append {α : Type} (f : α → Rat) :
    ∀ (xs ys : List α), lsum (xs ++ ys) f = lsum xs f + lsum ys f
  | [], ys => by simp only [lsum, List.nil_append]; grind
  | x :: xs, ys => by
    simp only [lsum, List.cons_append]
    rw [lsum_append f xs ys]; grind

theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

theorem lsum_sub {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x - g x) = lsum xs f - lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_sub f g xs]; grind

theorem lsum_mul_left {α : Type} (k : Rat) (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => k * f x) = k * lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_mul_left k f xs]; grind

/-- A sub-list of non-negative terms sums to at most the whole list (KnapsackRow.lean). -/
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

/-! # The model -/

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

/-! # Helpers -/

theorem lsum_one {α : Type} : ∀ (xs : List α), lsum xs (fun _ => 1) = (xs.length : Rat)
  | [] => rfl
  | x :: xs => by
    simp only [lsum, List.length_cons]
    rw [lsum_one xs, Rat.natCast_add]
    have : ((1 : Nat) : Rat) = 1 := rfl
    grind

/-- Values that are 0 or 1 sum to a natural number. -/
theorem binary_nat {α : Type} (v : α → Rat) :
    ∀ (xs : List α), (∀ j ∈ xs, v j = 0 ∨ v j = 1) → ∃ n : Nat, lsum xs v = (n : Rat)
  | [], _ => ⟨0, rfl⟩
  | x :: xs, h => by
    obtain ⟨n, hn⟩ := binary_nat v xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    simp only [lsum]
    rcases h x (List.mem_cons_self ..) with h0 | h1
    · exact ⟨n, by rw [h0, hn]; grind⟩
    · refine ⟨n + 1, ?_⟩
      rw [h1, hn, Rat.natCast_add]
      have : ((1 : Nat) : Rat) = 1 := rfl
      grind

/-- A natural number above `k − 1` is at least `k`. -/
theorem nat_above (n k : Nat) (h : (k : Rat) - 1 < (n : Rat)) : (k : Rat) ≤ (n : Rat) := by
  by_cases hk : k ≤ n
  · exact Rat.natCast_le_natCast.mpr hk
  · have h1 : n + 1 ≤ k := by omega
    have h2 := Rat.natCast_le_natCast.mpr h1
    rw [Rat.natCast_add] at h2
    have : ((1 : Nat) : Rat) = 1 := rfl
    grind

/-- The largest weight of a list (0 for the empty list). -/
def lmaxw : List Item → Rat
  | [] => 0
  | j :: C => if j.w ≤ lmaxw C then lmaxw C else j.w

theorem lmaxw_bounds : ∀ (C : List Item), 0 ≤ lmaxw C ∧ ∀ j ∈ C, j.w ≤ lmaxw C
  | [] => ⟨Rat.le_refl, fun _ h => by simp at h⟩
  | j :: C => by
    obtain ⟨h0, h1⟩ := lmaxw_bounds C
    simp only [lmaxw]
    by_cases h : j.w ≤ lmaxw C
    · simp only [h, ↓reduceIte]
      refine ⟨h0, fun i hi => ?_⟩
      rcases List.mem_cons.mp hi with e | e
      · rw [e]; exact h
      · exact h1 i e
    · simp only [h, ↓reduceIte]
      refine ⟨by grind, fun i hi => ?_⟩
      rcases List.mem_cons.mp hi with e | e
      · rw [e]; exact Rat.le_refl
      · have := h1 i e; grind

/-- The exchange behind the extension: if the items of `X` weigh at least `m ≥ 0`, those of
`C` at most `m`, and as many values are 1 among `C ++ X` as `C` has items, then the weight
taken is at least the whole weight of `C`. -/
theorem heavy (C X : List Item) (v : Item → Rat) (m : Rat) (hm0 : 0 ≤ m)
    (hC : ∀ j ∈ C, j.w ≤ m ∧ v j ≤ 1) (hX : ∀ j ∈ X, m ≤ j.w ∧ 0 ≤ v j)
    (hcount : (C.length : Rat) ≤ lsum C v + lsum X v) :
    wsum C ≤ lsum C (fun j => j.w * v j) + lsum X (fun j => j.w * v j) := by
  have hA := lsum_le (fun j => m * v j) (fun j => j.w * v j) X (fun j hj =>
    Rat.mul_le_mul_of_nonneg_right (hX j hj).1 (hX j hj).2)
  rw [lsum_mul_left] at hA
  have hB := lsum_le (fun j => j.w * (1 - v j)) (fun j => m * (1 - v j)) C (fun j hj =>
    Rat.mul_le_mul_of_nonneg_right (hC j hj).1 (by have := (hC j hj).2; grind))
  rw [lsum_mul_left] at hB
  have h1 : lsum C (fun j => 1 - v j) = (C.length : Rat) - lsum C v := by
    rw [lsum_sub (fun _ => 1) v, lsum_one]
  have hCm := Rat.mul_le_mul_of_nonneg_left
    (show lsum C (fun j => 1 - v j) ≤ lsum X v by rw [h1]; grind) hm0
  have hD : wsum C = lsum C (fun j => j.w * v j) + lsum C (fun j => j.w * (1 - v j)) := by
    rw [← lsum_add]
    simp only [wsum]
    have e : (fun j : Item => j.w * v j + j.w * (1 - v j)) = (fun j => j.w) := by
      funext j; grind
    rw [e]
  grind

/-! # V1, V2: the cover inequality and its extension -/

/-- **V2 (the extension).** The knapsack row holds over `C ++ X ++ R`; the cover `C` has
`Σ_C w > cap`; `m ≥ 0` is at least every weight of `C` (e.g. the largest, `lmaxw C`) and
every item of `X` weighs at least `m` (e.g. `X` = every other item with weight at least the
largest of `C`); the values on `C` and `X` are 0 or 1; on the rest `R`, weight and value are
`≥ 0`.  Then `Σ_{C ++ X} x̂ ≤ |C| − 1`.  Minimality of `C` is NOT needed.  Beyond V1's
hypotheses it uses only `0 ≤ m` (true when `C` is not empty and its weights are `≥ 0`) and the
two weight comparisons that define the extension; the weights of `C` need no sign. -/
theorem V2_extension (C X R : List Item) (v : Item → Rat) (cap m : Rat)
    (hbinC : ∀ j ∈ C, v j = 0 ∨ v j = 1) (hbinX : ∀ j ∈ X, v j = 0 ∨ v j = 1)
    (hR : ∀ j ∈ R, 0 ≤ j.w ∧ 0 ≤ v j)
    (hmC : ∀ j ∈ C, j.w ≤ m) (hmX : ∀ j ∈ X, m ≤ j.w) (hm0 : 0 ≤ m)
    (hrow : lsum (C ++ X ++ R) (fun j => j.w * v j) ≤ cap) (hcover : cap < wsum C) :
    lsum (C ++ X) v ≤ (C.length : Rat) - 1 := by
  apply Classical.byContradiction
  intro hno
  obtain ⟨n, hn⟩ := binary_nat v (C ++ X) (fun j hj => by
    rcases List.mem_append.mp hj with h | h
    · exact hbinC j h
    · exact hbinX j h)
  have hk := nat_above n C.length (by rw [← hn]; grind)
  rw [← hn, lsum_append] at hk
  have hh := heavy C X v m hm0
    (fun j hj => ⟨hmC j hj, by rcases hbinC j hj with h | h <;> grind⟩)
    (fun j hj => ⟨hmX j hj, by rcases hbinX j hj with h | h <;> grind⟩) hk
  have hRn := lsum_nonneg (fun j => j.w * v j) R (fun j hj =>
    Rat.mul_nonneg (hR j hj).1 (hR j hj).2)
  rw [lsum_append, lsum_append] at hrow
  grind

/-- **V1 (the cover inequality).** The knapsack row holds over `C ++ R`, the values on `C` are
0 or 1, and `Σ_C w > cap`: `Σ_C x̂ ≤ |C| − 1`.  Used: the weights AND the values of the items
outside `C` are `≥ 0` (so that the row bounds the sum over `C`); the weights of `C` need no
sign.  (V2 with `X = []` and `m` the largest weight of `C`.) -/
theorem V1_cover (C R : List Item) (v : Item → Rat) (cap : Rat)
    (hbinC : ∀ j ∈ C, v j = 0 ∨ v j = 1) (hR : ∀ j ∈ R, 0 ≤ j.w ∧ 0 ≤ v j)
    (hrow : lsum (C ++ R) (fun j => j.w * v j) ≤ cap) (hcover : cap < wsum C) :
    lsum C v ≤ (C.length : Rat) - 1 := by
  obtain ⟨h0, h1⟩ := lmaxw_bounds C
  have h := V2_extension C [] R v cap (lmaxw C) hbinC (fun _ h => by simp at h) hR h1
    (fun _ h => by simp at h) h0 (by rw [List.append_nil]; exact hrow) hcover
  rw [List.append_nil] at h
  exact h

/-! # V3: not at fractional points -/

/-- **V3 (not at fractional points).** `3x + 4y ≤ 5`, the cover `{x, y}` (`7 > 5`), the cut
`x + y ≤ 1`.  At `x = 1`, `y = 1/2` the row holds (`3 + 2 = 5`) and the cut does not
(`3/2 > 1`): the cover cut holds at the 0/1 points only. -/
theorem V3_fractional_point :
    let x : Rat := 1
    let y : Rat := 1/2
    (5 : Rat) < 3 + 4 ∧ 3 * x + 4 * y ≤ 5 ∧ ¬ (x + y ≤ 1) := by
  decide +kernel

/-! # V4: a cover certified in doubles -/

/-- **V4 (a cover certified in doubles).** A computed `s ≤ Σ_C w` (every addition rounded
downward, or any lower bound) with `s > cap′` and a stored `cap′ ≥ cap`: `Σ_C w > cap`. -/
theorem V4_certified_cover (C : List Item) (s cap cap' : Rat) (hs : s ≤ wsum C)
    (hs' : cap' < s) (hcap : cap ≤ cap') : cap < wsum C := by
  grind

/-- **V4 (rounding to nearest certifies a non-cover).** Weights `1 + 2⁻⁵²`, `2⁻⁵³`, `3·2⁻⁵³`
(doubles) and capacity `cap′ = 1 + 3·2⁻⁵²` (a double): the exact sum equals the capacity
(no cover), yet IEEE binary64 round-to-nearest-even, left to right, computes `1 + 2⁻⁵¹` (a tie,
up to even) and then `1 + 2⁻⁵⁰` (a tie, up to even), above the capacity.  The rounded sums
were checked outside Lean (Python floats); Lean checks the rational facts. -/
theorem V4_nearest_is_not_enough :
    let w1 : Rat := 1 + 1 / 4503599627370496
    let w2 : Rat := 1 / 9007199254740992
    let w3 : Rat := 3 / 9007199254740992
    let cap : Rat := 1 + 3 / 4503599627370496
    let s1 : Rat := 1 + 1 / 2251799813685248
    let s : Rat := 1 + 1 / 1125899906842624
    w1 + w2 + w3 = cap ∧ s1 - (w1 + w2) = w2 ∧
    s - (s1 + w3) = 1 / 9007199254740992 ∧ cap < s := by
  decide +kernel

/-- **V4 (rounding upward certifies a non-cover).** Weights `1`, `2⁻⁵³`, `2⁻⁵³` and capacity
`1 + 2⁻⁵²`: the exact sum equals the capacity, and the sum rounded upward is `1 + 2⁻⁵²`
(`1 + 2⁻⁵³` is no double) and then `1 + 2⁻⁵¹`, above it.  (Checked outside Lean with
`math.nextafter`.) -/
theorem V4_upward_is_not_enough :
    let w1 : Rat := 1
    let w2 : Rat := 1 / 9007199254740992
    let w3 : Rat := 1 / 9007199254740992
    let cap : Rat := 1 + 1 / 4503599627370496
    let s : Rat := 1 + 1 / 2251799813685248
    w1 + w2 + w3 = cap ∧ w1 + w2 + w3 ≤ cap ∧ cap < s := by
  decide +kernel

/-! # V5: one pass gives a minimal cover -/

/-- One pass over `rest` in the given order: an item is dropped when the weights of what is
kept so far and of what is still to come, without it, exceed `cap`. -/
def pass (cap : Rat) : List Item → List Item → List Item
  | kept, [] => kept
  | kept, j :: rest =>
    if cap < wsum kept + wsum rest then pass cap kept rest else pass cap (kept ++ [j]) rest

theorem pass_inv (cap : Rat) : ∀ (rest kept : List Item), (∀ j ∈ rest, 0 ≤ j.w) →
    cap < wsum kept + wsum rest → (∀ j ∈ kept, wsum kept - j.w + wsum rest ≤ cap) →
    cap < wsum (pass cap kept rest) ∧ ∀ j ∈ pass cap kept rest, wsum (pass cap kept rest) - j.w ≤ cap
  | [], kept, _, hc, hm => by
    simp only [pass]
    have e : wsum [] = 0 := rfl
    rw [e] at hc hm
    exact ⟨by grind, fun j hj => by have := hm j hj; grind⟩
  | r :: rest, kept, hw, hc, hm => by
    have hr := hw r (List.mem_cons_self ..)
    have hw' : ∀ j ∈ rest, 0 ≤ j.w := fun j hj => hw j (List.mem_cons_of_mem _ hj)
    have e : wsum (r :: rest) = r.w + wsum rest := rfl
    rw [e] at hc hm
    by_cases h : cap < wsum kept + wsum rest
    · simp only [pass, h, ↓reduceIte]
      exact pass_inv cap rest kept hw' h (fun j hj => by have := hm j hj; grind)
    · simp only [pass, h, ↓reduceIte]
      apply pass_inv cap rest (kept ++ [r]) hw'
      · rw [wsum_append, wsum_single]; grind
      · intro j hj
        rw [wsum_append, wsum_single]
        rcases List.mem_append.mp hj with hj | hj
        · have := hm j hj; grind
        · simp at hj; rw [hj]; grind

theorem pass_sub (cap : Rat) : ∀ (rest kept : List Item) (j : Item),
    j ∈ pass cap kept rest → j ∈ kept ∨ j ∈ rest
  | [], kept, j, h => by simp only [pass] at h; exact Or.inl h
  | r :: rest, kept, j, h => by
    by_cases hc : cap < wsum kept + wsum rest
    · simp only [pass, hc, ↓reduceIte] at h
      rcases pass_sub cap rest kept j h with h | h
      · exact Or.inl h
      · exact Or.inr (List.mem_cons_of_mem _ h)
    · simp only [pass, hc, ↓reduceIte] at h
      rcases pass_sub cap rest (kept ++ [r]) j h with h | h
      · rcases List.mem_append.mp h with h | h
        · exact Or.inl h
        · simp at h; rw [h]; exact Or.inr (List.mem_cons_self ..)
      · exact Or.inr (List.mem_cons_of_mem _ h)

/-- **V5 (one pass gives a minimal cover).** Start from a cover `C` (`Σ_C w > cap`, weights
`≥ 0`), go through its items once in the order of the list (any order: reorder the list),
dropping an item when the weights left without it still exceed `cap`.  The result `F`:
(a) is a cover; (b) is minimal: removing any one of its items leaves weight `≤ cap`;
(c) is made of items of `C`. -/
theorem V5_one_pass_minimal (C : List Item) (cap : Rat) (hw : ∀ j ∈ C, 0 ≤ j.w)
    (hcov : cap < wsum C) :
    cap < wsum (pass cap [] C) ∧ (∀ j ∈ pass cap [] C, wsum (pass cap [] C) - j.w ≤ cap) ∧
    (∀ j ∈ pass cap [] C, j ∈ C) := by
  have e : wsum [] = 0 := rfl
  obtain ⟨h1, h2⟩ := pass_inv cap C [] hw (by rw [e]; grind) (fun _ h => by simp at h)
  refine ⟨h1, h2, fun j hj => ?_⟩
  rcases pass_sub cap C [] j hj with h | h
  · simp at h
  · exact h

/-- The reading "drop while the sum stays above `cap`" that STOPS at the first item that
cannot be dropped. -/
def passStop (cap : Rat) : List Item → List Item → List Item
  | kept, [] => kept
  | kept, j :: rest =>
    if cap < wsum kept + wsum rest then passStop cap kept rest else kept ++ j :: rest

/-- **V5 (stopping early gives a cover that is not minimal).** Weights `5, 1, 1` (columns
0, 1, 2), capacity 5: the first item cannot be dropped (`1 + 1 ≤ 5`), so the stopping pass
keeps all three, weight 7, and removing column 1 leaves `6 > 5`: not minimal.  The full pass
drops column 1 (`5 + 1 > 5`) and keeps column 2 (`5 ≤ 5`): `{0, 2}`, weight 6, minimal. -/
theorem V5_stopping_is_not_minimal :
    let C : List Item := [⟨0, 5, false⟩, ⟨1, 1, false⟩, ⟨2, 1, false⟩]
    (5 : Rat) < wsum C ∧
    (passStop 5 [] C).map (·.col) = [0, 1, 2] ∧ wsum (passStop 5 [] C) - 1 = 6 ∧
    (5 : Rat) < wsum (passStop 5 [] C) - 1 ∧
    (pass 5 [] C).map (·.col) = [0, 2] ∧ wsum (pass 5 [] C) = 6 := by
  decide +kernel

/-! # V6: growing until the sum exceeds the capacity -/

/-- Take the items of `rest` in order, stopping as soon as the weights taken exceed `cap`. -/
def grow (cap : Rat) : List Item → List Item → List Item
  | taken, [] => taken
  | taken, j :: rest => if cap < wsum taken then taken else grow cap (taken ++ [j]) rest

theorem grow_cover (cap : Rat) : ∀ (rest taken : List Item),
    cap < wsum taken + wsum rest → cap < wsum (grow cap taken rest)
  | [], taken, h => by simp only [grow]; have e : wsum [] = 0 := rfl; rw [e] at h; grind
  | j :: rest, taken, h => by
    by_cases hc : cap < wsum taken
    · simp only [grow, hc, ↓reduceIte]
    · simp only [grow, hc, ↓reduceIte]
      apply grow_cover cap rest (taken ++ [j])
      have e : wsum (j :: rest) = j.w + wsum rest := rfl
      rw [wsum_append, wsum_single]; rw [e] at h; grind

/-- **V6 (growing gives a cover).** Taking the items in any order (the order of the list) and
stopping as soon as the weights taken exceed `cap` gives a cover when all the weights together
exceed `cap`. -/
theorem V6_grow_is_cover (items : List Item) (cap : Rat) (h : cap < wsum items) :
    cap < wsum (grow cap [] items) :=
  grow_cover cap items [] (by have e : wsum [] = 0 := rfl; rw [e]; grind)

/-- **V6 (no cover when everything fits; K5 of KnapsackRow.lean restated).** If every weight
is `≥ 0` and all the weights together are at most `cap`, no selection (sub-list) is a cover. -/
theorem V6_no_cover (items : List Item) (cap : Rat) (hw : ∀ j ∈ items, 0 ≤ j.w)
    (h : wsum items ≤ cap) : ∀ S : List Item, S.Sublist items → wsum S ≤ cap := by
  intro S hS
  have := lsum_sublist_le (fun j : Item => j.w) hS hw
  simp only [wsum] at h ⊢
  grind

/-! # V7: mapping back -/

/-- The number of complemented items. -/
def ncomp : List Item → Nat
  | [] => 0
  | j :: E => (if j.comp then 1 else 0) + ncomp E

/-- `Σ_E x̂ = Σ_{E, not complemented} x − Σ_{E, complemented} x + (number complemented)`. -/
theorem map_back_identity (x : Nat → Rat) : ∀ (E : List Item),
    lsum E (xhat x) = lsum E (fun j => if j.comp then 0 else x j.col) -
      lsum E (fun j => if j.comp then x j.col else 0) + (ncomp E : Rat)
  | [] => by simp only [lsum, ncomp]; grind
  | j :: E => by
    simp only [lsum, ncomp, xhat]
    rw [Rat.natCast_add, map_back_identity x E]
    cases j.comp
    · simp only [Bool.false_eq_true, ↓reduceIte]
      have : ((0 : Nat) : Rat) = 0 := rfl
      grind
    · simp only [↓reduceIte]
      have : ((1 : Nat) : Rat) = 1 := rfl
      grind

/-- **V7 (mapping back).** With `x̂ = x` for an item not complemented and `x̂ = 1 − x` for a
complemented one, `Σ_E x̂ ≤ r` is the same as
`Σ_{E, not compl} x − Σ_{E, compl} x ≤ r − ncomp E` and as
`−Σ_{E, not compl} x + Σ_{E, compl} x ≥ ncomp E − r` (the `≥` form); and with `r = |C| − 1`
the right-hand side `ncomp E − (|C| − 1)` is the integer `ncomp E − |C| + 1`. -/
theorem V7_map_back (E : List Item) (x : Nat → Rat) (r : Rat) :
    (lsum E (xhat x) ≤ r ↔
      lsum E (fun j => if j.comp then 0 else x j.col) -
        lsum E (fun j => if j.comp then x j.col else 0) ≤ r - (ncomp E : Rat)) ∧
    (lsum E (xhat x) ≤ r ↔
      (ncomp E : Rat) - r ≤ -lsum E (fun j => if j.comp then 0 else x j.col) +
        lsum E (fun j => if j.comp then x j.col else 0)) ∧
    (∀ C : List Item, (ncomp E : Rat) - ((C.length : Rat) - 1) =
      (((ncomp E : Int) - (C.length : Int) + 1 : Int) : Rat)) := by
  rw [map_back_identity x E]
  refine ⟨by constructor <;> intro h <;> grind, by constructor <;> intro h <;> grind, ?_⟩
  intro C
  push_cast
  grind

/-! # V8: the chain to the problem row -/

/-- **V8 (the chain to the problem row).** The items of the knapsack row are `C ++ X ++ R`
(the cover, the extension, the rest), every weight of `R` `≥ 0`, the extension's weights
`≥ m ≥` the cover's, `m ≥ 0`.
* `hK1`: K1 of KnapsackRow.lean (with K2 for a lower side) as a hypothesis — at every point
  `x` of the problem row within the bounds (`InRow x`), the knapsack row holds with the EXACT
  capacity `cap`;
* the stored capacity `cap′ ≥ cap` (K3) and a computed `s ≤ Σ_C w` with `s > cap′` (V4).
Then at every such point whose binaries are 0 or 1, the mapped-back cut holds in `≥` form:
`−Σ_{E, not compl} x + Σ_{E, compl} x ≥ ncomp E − (|C| − 1)` with `E = C ++ X`. -/
theorem V8_chain (C X R : List Item) (InRow : (Nat → Rat) → Prop) (cap cap' s m : Rat)
    (hK1 : ∀ x, InRow x → lsum (C ++ X ++ R) (fun j => j.w * xhat x j) ≤ cap)
    (hcap : cap ≤ cap') (hs : s ≤ wsum C) (hs' : cap' < s)
    (hR : ∀ j ∈ R, 0 ≤ j.w) (hmC : ∀ j ∈ C, j.w ≤ m) (hmX : ∀ j ∈ X, m ≤ j.w) (hm0 : 0 ≤ m) :
    ∀ x, InRow x → (∀ j ∈ C ++ X ++ R, x j.col = 0 ∨ x j.col = 1) →
      (ncomp (C ++ X) : Rat) - ((C.length : Rat) - 1) ≤
        -lsum (C ++ X) (fun j => if j.comp then 0 else x j.col) +
          lsum (C ++ X) (fun j => if j.comp then x j.col else 0) := by
  intro x hx hbin
  have hb : ∀ j ∈ C ++ X ++ R, xhat x j = 0 ∨ xhat x j = 1 := by
    intro j hj
    unfold xhat
    rcases hbin j hj with h | h <;> cases j.comp <;> simp [h] <;> grind
  have hcov := V4_certified_cover C s cap cap' hs hs' hcap
  have h2 := V2_extension C X R (xhat x) cap m
    (fun j hj => hb j (by simp [hj])) (fun j hj => hb j (by simp [hj]))
    (fun j hj => ⟨hR j hj, by rcases hb j (by simp [hj]) with h | h <;> grind⟩)
    hmC hmX hm0 (hK1 x hx) hcov
  exact ((V7_map_back (C ++ X) x ((C.length : Rat) - 1)).2.1).mp h2

/-! # V9: the rows' examples -/

/-- **V9 (a).** `3x + 4y + 5z ≤ 8` at `x* = (1, 1, 1/5)`: the ratios `(1 − x*)/w` are
`0, 0, 4/25`; growing in that order (ties the lower column) gives `{x, y, z}` (`7 ≤ 8`,
`12 > 8`); the one pass in the order `z, x, y` keeps `z` (`3 + 4 ≤ 8`), drops `x` (`5 + 4 > 8`),
keeps `y` (`5 ≤ 8`): the minimal cover `{z, y}`, the cut `y + z ≤ 1`, violated at `x*`
(`1 + 1/5 > 1`), and valid at all 8 binary points of the row. -/
theorem V9a_example :
    let xI : Item := ⟨0, 3, false⟩
    let yI : Item := ⟨1, 4, false⟩
    let zI : Item := ⟨2, 5, false⟩
    (1 - 1) / (3 : Rat) = 0 ∧ (1 - 1) / (4 : Rat) = 0 ∧ (1 - 1/5) / (5 : Rat) = 4/25 ∧
    (grow 8 [] [xI, yI, zI]).map (·.col) = [0, 1, 2] ∧ (8 : Rat) < wsum [xI, yI, zI] ∧
    (pass 8 [] [zI, xI, yI]).map (·.col) = [2, 1] ∧ (8 : Rat) < wsum [zI, yI] ∧
    ¬ ((1 : Rat) + 1/5 ≤ 1) ∧
    (∀ x ∈ ([0, 1] : List Rat), ∀ y ∈ ([0, 1] : List Rat), ∀ z ∈ ([0, 1] : List Rat),
      3 * x + 4 * y + 5 * z ≤ 8 → y + z ≤ 1) := by
  decide +kernel

/-- **V9 (b).** `5a + 5b + 6c + 9d ≤ 10` with the cover `{a, c}` (`11 > 10`): the largest
weight of the cover is 6, so the extension adds `d` (`9 ≥ 6`) and not `b` (`5 < 6`).
`a + c + d ≤ 1` holds at all 16 binary points of the row; `a + b + c + d ≤ 1` does not, at
`(1, 1, 0, 0)` (`10 ≤ 10`, `2 > 1`). -/
theorem V9b_example :
    (10 : Rat) < 5 + 6 ∧ lmaxw [⟨0, 5, false⟩, ⟨2, 6, false⟩] = 6 ∧ (6 : Rat) ≤ 9 ∧
    ¬ ((6 : Rat) ≤ 5) ∧
    (∀ a ∈ ([0, 1] : List Rat), ∀ b ∈ ([0, 1] : List Rat), ∀ c ∈ ([0, 1] : List Rat),
      ∀ d ∈ ([0, 1] : List Rat), 5 * a + 5 * b + 6 * c + 9 * d ≤ 10 → a + c + d ≤ 1) ∧
    (5 * 1 + 5 * 1 + 6 * 0 + 9 * 0 ≤ (10 : Rat) ∧ ¬ ((1 : Rat) + 1 + 0 + 0 ≤ 1)) := by
  decide +kernel

/-- **V9 (c).** `3x − 2y ≤ 2` over binaries, as `3x + 2ȳ ≤ 4` with `ȳ = 1 − y`: the cover
`{x, ȳ}` (`5 > 4`) gives `x + ȳ ≤ 1`; mapped back (V7, one complemented item, `r = 1`):
`x − y ≤ 0`; valid at the 4 binary points of the row. -/
theorem V9c_example :
    (4 : Rat) < 3 + 2 ∧ ncomp [⟨0, 3, false⟩, ⟨1, 2, true⟩] = 1 ∧
    (∀ x ∈ ([0, 1] : List Rat), ∀ y ∈ ([0, 1] : List Rat),
      3 * x - 2 * y ≤ 2 → (x + (1 - y) ≤ 1 ↔ x - y ≤ 1 - 1) ∧ x - y ≤ 0) := by
  decide +kernel

end KnapsackCover

#print axioms KnapsackCover.V1_cover
#print axioms KnapsackCover.V2_extension
#print axioms KnapsackCover.V3_fractional_point
#print axioms KnapsackCover.V4_certified_cover
#print axioms KnapsackCover.V4_nearest_is_not_enough
#print axioms KnapsackCover.V4_upward_is_not_enough
#print axioms KnapsackCover.V5_one_pass_minimal
#print axioms KnapsackCover.V5_stopping_is_not_minimal
#print axioms KnapsackCover.V6_grow_is_cover
#print axioms KnapsackCover.V6_no_cover
#print axioms KnapsackCover.V7_map_back
#print axioms KnapsackCover.V8_chain
#print axioms KnapsackCover.V9a_example
#print axioms KnapsackCover.V9b_example
#print axioms KnapsackCover.V9c_example
