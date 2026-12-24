/-
  RemovedRows.lean — a row that left the problem because the bounds of its columns imply it (presolve rule P2, redundant
  rows and relaxed sides; rule 2, rows of one column; SPECIFICATION-v0.2.md §7.2), read over where those columns come back.
  Repair of the finding `aRowThatHeldOverABoundStillHoldsWhereRuleP6LeavesTheBound`.

  Rule P6 removes a column `x_j` with its equation `a·x_j + Σ w_k·x_k = b` when the equation implies its bounds to within τ,
  and the postsolve gives `x_j = (b − Σ w_k·x_k)/a`, which can be outside of its bounds by that much.  SingletonReach.lean
  (`held_hull`) says that every COLUMN comes back within its τ.  It says nothing about a row that was removed before x_j
  because x_j's bound implied it.

  R1  "every column within its tolerance is enough" is refuted: `x_0 − x_1 = 9.9e-8`, x_1 ≤ 1, and the row
      `1000·x_0 + 1000·x_2 ≤ 0.5` removed over x_0 ≤ 1, x_2 ≤ −0.9995.  x_0 comes back 9.9e-8 above its bound, the row is
      missed by 9.9e-5 (`columns_within_tolerance_are_not_enough`).
  R2  what it can be: a side that holds over the box within t holds over the box moved out by e_k in column k within
      `t + Σ |w_k|·e_k` (`moved_out`), attained by R1 (`moved_out_attained`).
  R3  the check that is enough.  Undo the steps from the last to the first and read every removed side at its place in the
      list, over the hulls (the bounds of a column that stayed; for one that left later its bounds, moved out to what its own
      step can give): where it holds within t there, it holds within t at the point put back (`removed_rows_hold`), whatever
      the number of steps.  A column that left before the row did is not in the row as it is read, and does not move it
      (`rest_undo`).  A column that left later at one value (fixed, forced, dominated, empty) is that value and not its box:
      `lo k = hi k = v`.  With the box in its place a run is refused in which nothing is missed: the finding's steps where
      x_1 left at 0 pass (`the_value_it_left_with`), over x_1 in [0, 1] they do not (`finding_is_refused`).
  R4  what is not given up.  Where the columns behind the rows are implied exactly, the hull is the box, and the
      check is P2's own test over the final box (`exact_steps_keep_their_rows`), which holds when it held over a box at least
      as large (`smaller_box`).
  R5  a row that stands for others.  Rule P7 removes a row that is c times a kept one and moves its sides into that; a miss
      of t of the kept row is |c|·t of the removed one.  With t/|c| for the kept row the copy is within t (`copy_holds`,
      `copy_holds_neg`), and through a copy of a copy the factors multiply (`copy_of_a_copy`).  The kept row's own tolerance
      is not enough (`the_kept_rows_tolerance_is_not_enough`).

  One side at a time: `Σ w_k·x_k ≤ side`; a lower side is the same of the row times −1 (`lower_side`).
  Where the claims stop: rational arithmetic, nothing about doubles, finite boxes, and nothing says that the Swift code meets
  the hypotheses.  A check that fails does not prove that a row is missed: two columns tied by an equation are read as if
  each moved by itself.
  Self-contained, core Lean only, no imports; numbers by `decide +kernel` (no `native_decide`).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean RemovedRows.lean
-/

namespace RemovedRows

/-! # Helpers (copied from SingletonReach.lean) -/

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem inv_pos' {a : Rat} (h : 0 < a) : 0 < a⁻¹ := Rat.inv_pos.mpr h

theorem div_le_div_pos {a u v : Rat} (ha : 0 < a) (h : u ≤ v) : u / a ≤ v / a := by
  rw [Rat.div_def, Rat.div_def]
  have := Rat.mul_nonneg (show 0 ≤ v - u by grind) (Rat.le_of_lt (inv_pos' ha))
  grind

theorem div_le_div_neg {a u v : Rat} (ha : a < 0) (h : u ≤ v) : v / a ≤ u / a := by
  have hi : a⁻¹ ≤ 0 := by
    apply Classical.byContradiction
    intro hn
    have h1 := Rat.mul_inv_cancel a (show a ≠ 0 by grind)
    have h2 := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ a⁻¹ by grind)
    grind
  rw [Rat.div_def, Rat.div_def]
  have := Rat.mul_nonneg (show 0 ≤ v - u by grind) (show 0 ≤ -a⁻¹ by grind)
  grind

/-! # Rows, boxes, steps -/

/-- The entries of a row as a rule read it: column and coefficient, the columns still in the problem then. -/
abbrev Row := List (Nat × Rat)

/-- `Σ w_k·x_k`. -/
def rest : Row → (Nat → Rat) → Rat
  | [], _ => 0
  | (k, w) :: r, x => w * x k + rest r x

/-- The least `Σ w_k·x_k` over the box `lo ≤ x ≤ hi`. -/
def least : Row → (Nat → Rat) → (Nat → Rat) → Rat
  | [], _, _ => 0
  | (k, w) :: r, lo, hi => (if 0 ≤ w then w * lo k else w * hi k) + least r lo hi

/-- The largest. -/
def most (r : Row) (lo hi : Nat → Rat) : Rat := least r hi lo

theorem least_le (r : Row) (lo hi x : Nat → Rat) (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) :
    least r lo hi ≤ rest r x := by
  induction r with
  | nil => simp only [least, rest]; exact Rat.le_refl
  | cons e r ih =>
    obtain ⟨k, w⟩ := e
    simp only [least, rest]
    have hk := h k
    split
    · have := mul_le_mul_of_nonneg (by assumption) hk.1
      grind
    · have := mul_le_mul_of_nonpos (show w ≤ 0 by grind) hk.2
      grind

theorem le_most (r : Row) (lo hi x : Nat → Rat) (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) :
    rest r x ≤ most r lo hi := by
  unfold most
  induction r with
  | nil => simp only [least, rest]; exact Rat.le_refl
  | cons e r ih =>
    obtain ⟨k, w⟩ := e
    simp only [least, rest]
    have hk := h k
    split
    · have := mul_le_mul_of_nonneg (by assumption) hk.2
      grind
    · have := mul_le_mul_of_nonpos (show w ≤ 0 by grind) hk.1
      grind

/-- One step of a run. -/
inductive Step where
  /-- Rule P6: `x_j` leaves with `a·x_j + Σ row = b` and the bounds l, u. -/
  | column (j : Nat) (a b : Rat) (row : Row) (l u : Rat)
  /-- A side `Σ row ≤ side` leaves because the bounds of the row's columns imply it; t is what it may be missed by. -/
  | removed (row : Row) (side t : Rat)

/-- The column a step puts back. -/
def puts : Step → Option Nat
  | .column j _ _ _ _ _ => some j
  | .removed _ _ _ => none

/-- A step can be undone: the entry of the column is not 0. -/
def Sound : Step → Prop
  | .column _ a _ _ _ _ => a ≠ 0
  | .removed _ _ _ => True

def reachLower (a b : Rat) (row : Row) (lo hi : Nat → Rat) : Rat :=
  if 0 < a then (b - most row lo hi) / a else (b - least row lo hi) / a

def reachUpper (a b : Rat) (row : Row) (lo hi : Nat → Rat) : Rat :=
  if 0 < a then (b - least row lo hi) / a else (b - most row lo hi) / a

theorem value_in_reach (a b : Rat) (row : Row) (ha : a ≠ 0) (lo hi x : Nat → Rat)
    (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) :
    reachLower a b row lo hi ≤ (b - rest row x) / a ∧ (b - rest row x) / a ≤ reachUpper a b row lo hi := by
  have h1 := least_le row lo hi x h
  have h2 := le_most row lo hi x h
  unfold reachLower reachUpper
  split
  · exact ⟨div_le_div_pos (by assumption) (by grind), div_le_div_pos (by assumption) (by grind)⟩
  · have hn : a < 0 := by grind
    exact ⟨div_le_div_neg hn (by grind), div_le_div_neg hn (by grind)⟩

def set (x : Nat → Rat) (j : Nat) (v : Rat) : Nat → Rat := fun k => if k = j then v else x k

/-- The point with the removed columns put back; the first of the list is the step recorded last. -/
def undo : List Step → (Nat → Rat) → (Nat → Rat)
  | [], x => x
  | .column j a b row _ _ :: earlier, x => undo earlier (set x j ((b - rest row x) / a))
  | .removed _ _ _ :: earlier, x => undo earlier x

/-! # R1. Every column within its tolerance is not enough -/

/-- The finding: the row is removed over x_0 ≤ 1, then x_0 leaves with `x_0 − x_1 = 9.9e-8`. -/
def finding : List Step :=
  [.column 0 1 (99 / 10 ^ 9) [(1, -1)] 0 1, .removed [(0, 1000), (2, 1000)] (1 / 2) (1 / 10 ^ 7)]

/-- The upper bounds: x_0 ≤ 1, x_1 ≤ 1, x_2 ≤ −0.9995. -/
def top : Nat → Rat
  | 2 => -9995 / 10000
  | _ => 1

/-- The lower ones. -/
def bottom : Nat → Rat
  | 2 => -5
  | _ => 0

/-- **R1, refuted.** The row holds over the box with nothing to spare and nothing missed, x_0 comes back within 1e-7 of its
bounds from every point of the box, and at x_1 = 1, x_2 = −0.9995 the row is missed by 9.9e-5. -/
theorem columns_within_tolerance_are_not_enough :
    most [(0, 1000), (2, 1000)] bottom top = 1 / 2 ∧
      (0 - 1 / 10 ^ 7 ≤ reachLower 1 (99 / 10 ^ 9) [(1, -1)] bottom top ∧
        reachUpper 1 (99 / 10 ^ 9) [(1, -1)] bottom top ≤ 1 + 1 / 10 ^ 7) ∧
      rest [(0, 1000), (2, 1000)] (undo finding top) - 1 / 2 = 99 / 10 ^ 6 := by decide +kernel

/-! # R2. What a column out of its box is worth -/

/-- `Σ |w_k|·e_k`. -/
def weight : Row → (Nat → Rat) → Rat
  | [], _ => 0
  | (k, w) :: r, e => (if 0 ≤ w then w else -w) * e k + weight r e

/-- **R2.** A side that holds over the box within t holds over a box moved out by at most e_k in column k within
`t + Σ |w_k|·e_k`. -/
theorem moved_out (r : Row) (lo hi lo' hi' e : Nat → Rat) (h : ∀ k, lo k - e k ≤ lo' k ∧ hi' k ≤ hi k + e k)
    (side t : Rat) (hs : most r lo hi ≤ side + t) : most r lo' hi' ≤ side + (t + weight r e) := by
  have key : most r lo' hi' ≤ most r lo hi + weight r e := by
    unfold most
    clear hs
    induction r with
    | nil => simp only [least, weight]; grind
    | cons en r ih =>
      obtain ⟨k, w⟩ := en
      simp only [least, weight]
      have hk := h k
      split
      · have := mul_le_mul_of_nonneg (by assumption) hk.2
        grind
      · have := mul_le_mul_of_nonpos (show w ≤ 0 by grind) hk.1
        grind
  grind

/-- **R2, attained** by the numbers of R1: x_0 moved out by 9.9e-8. -/
theorem moved_out_attained :
    most [(0, 1000), (2, 1000)] bottom (set top 0 (1 + 99 / 10 ^ 9)) =
      1 / 2 + (0 + weight [(0, 1000), (2, 1000)] (set (fun _ => 0) 0 (99 / 10 ^ 9))) := by decide +kernel

/-! # R3. The check over the hulls -/

/-- The check at the end of a run, from the last step to the first: a column within τ of its bounds, a removed side within
its t, each read over the hulls as they are at its place in the list. -/
def Checked (τ : Rat) : List Step → (Nat → Rat) → (Nat → Rat) → Prop
  | [], _, _ => True
  | .column j a b row l u :: earlier, lo, hi =>
    (l - τ ≤ reachLower a b row lo hi ∧ reachUpper a b row lo hi ≤ u + τ) ∧
      Checked τ earlier (set lo j (min l (reachLower a b row lo hi))) (set hi j (max u (reachUpper a b row lo hi)))
  | .removed row side t :: earlier, lo, hi => most row lo hi ≤ side + t ∧ Checked τ earlier lo hi

/-- A row is read without the columns that left before it did. -/
def Fresh : List Step → Prop
  | [] => True
  | .column _ _ _ _ _ _ :: earlier => Fresh earlier
  | .removed row _ _ :: earlier => (∀ s ∈ earlier, ∀ e ∈ row, puts s ≠ some e.1) ∧ Fresh earlier

theorem rest_set (row : Row) (x : Nat → Rat) (j : Nat) (v : Rat) (h : ∀ e ∈ row, e.1 ≠ j) :
    rest row (set x j v) = rest row x := by
  induction row with
  | nil => rfl
  | cons e r ih =>
    obtain ⟨k, w⟩ := e
    have hk : k ≠ j := h (k, w) List.mem_cons_self
    have := ih (fun e he => h e (List.mem_cons_of_mem _ he))
    simp [rest, this, set, hk]

/-- What is put back after the row does not move it. -/
theorem rest_undo (steps : List Step) (row : Row) (x : Nat → Rat) (h : ∀ s ∈ steps, ∀ e ∈ row, puts s ≠ some e.1) :
    rest row (undo steps x) = rest row x := by
  induction steps generalizing x with
  | nil => rfl
  | cons s earlier ih =>
    have he : ∀ t ∈ earlier, ∀ e ∈ row, puts t ≠ some e.1 := fun t ht => h t (List.mem_cons_of_mem _ ht)
    cases s with
    | column j a b r l u =>
      simp only [undo]
      rw [ih _ he]
      apply rest_set
      intro e hm hj
      exact h _ List.mem_cons_self e hm (by simp only [puts, hj])
    | removed r side t =>
      simp only [undo]
      exact ih _ he

/-- **R3.** Where the check over the hulls holds, every removed side holds within its own t at the point put back, for every
point of the box of the columns that stayed and whatever the number of steps. -/
theorem removed_rows_hold (τ : Rat) (steps : List Step) (ha : ∀ s ∈ steps, Sound s) (hf : Fresh steps)
    (lo hi x : Nat → Rat) (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) (hc : Checked τ steps lo hi) (row : Row) (side t : Rat)
    (hm : Step.removed row side t ∈ steps) : rest row (undo steps x) ≤ side + t := by
  induction steps generalizing lo hi x with
  | nil => cases hm
  | cons s earlier ih =>
    have ha' : ∀ s ∈ earlier, Sound s := fun s hs => ha s (List.mem_cons_of_mem _ hs)
    cases s with
    | column j a b r l u =>
      have hn : Step.removed row side t ∈ earlier := by
        cases hm with
        | tail _ hm => exact hm
      have hv := value_in_reach a b r (ha _ List.mem_cons_self) lo hi x h
      simp only [undo]
      apply ih ha' hf _ _ _ _ hc.2 hn
      intro m
      unfold set
      split
      · exact ⟨by grind, by grind⟩
      · exact h m
    | removed r side' t' =>
      simp only [undo]
      cases hm with
      | head =>
        rw [rest_undo earlier row x hf.1]
        have := le_most row lo hi x h
        have := hc.1
        grind
      | tail _ hm => exact ih ha' hf.2 _ _ _ h hc.2 hm

/-- The finding does not pass it. -/
theorem finding_is_refused : ¬ Checked (1 / 10 ^ 7) finding bottom top := by
  intro h
  have h1 := h.2.1
  revert h1
  decide +kernel

/-- The same steps where x_1 left at 0, its value and not its box: x_0 comes back at 9.9e-8, inside its bounds, and the row
holds. -/
theorem the_value_it_left_with : Checked (1 / 10 ^ 7) finding (set bottom 1 0) (set top 1 0) := by
  refine ⟨⟨?_, ?_⟩, ?_, trivial⟩ <;> decide +kernel

/-- **A lower side** is an upper side of the row times −1. -/
theorem lower_side (r : Row) (x : Nat → Rat) (side t : Rat) :
    rest (r.map fun e => (e.1, -e.2)) x ≤ -side + t ↔ side - t ≤ rest r x := by
  have : rest (r.map fun e => (e.1, -e.2)) x = -rest r x := by
    induction r with
    | nil => simp only [List.map, rest]; grind
    | cons e r ih => simp only [List.map, rest, ih]; grind
  rw [this]
  constructor <;> intro h <;> grind

/-! # R4. No sound removal is given up -/

/-- What the rules tested, over the final box: a column implied exactly, a removed side within its t (P2's own test). -/
def Tested : List Step → (Nat → Rat) → (Nat → Rat) → Prop
  | [], _, _ => True
  | .column j a b row l u :: earlier, lo, hi =>
    (l ≤ reachLower a b row lo hi ∧ reachUpper a b row lo hi ≤ u) ∧ Tested earlier (set lo j l) (set hi j u)
  | .removed row side t :: earlier, lo, hi => most row lo hi ≤ side + t ∧ Tested earlier lo hi

/-- **R4.** Where the columns are implied exactly the hulls are the bounds, and every row that P2's test lets go over the
final box passes the check, with any τ ≥ 0 for the columns. -/
theorem exact_steps_keep_their_rows (τ : Rat) (hτ : 0 ≤ τ) (steps : List Step) (lo hi : Nat → Rat)
    (hp : Tested steps lo hi) : Checked τ steps lo hi := by
  induction steps generalizing lo hi with
  | nil => trivial
  | cons s earlier ih =>
    cases s with
    | column j a b row l u =>
      have h1 := hp.1.1
      have h2 := hp.1.2
      refine ⟨⟨by grind, by grind⟩, ?_⟩
      have e1 : min l (reachLower a b row lo hi) = l := by grind
      have e2 : max u (reachUpper a b row lo hi) = u := by grind
      rw [e1, e2]
      exact ih _ _ hp.2
    | removed row side t => exact ⟨hp.1, ih _ _ hp.2⟩

/-- **R4, the box P2 read** was at least as large as the final one: the side holds over the final one too. -/
theorem smaller_box (r : Row) (lo hi lo' hi' : Nat → Rat) (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k) (side t : Rat)
    (hs : most r lo' hi' ≤ side + t) : most r lo hi ≤ side + t := by
  have key : most r lo hi ≤ most r lo' hi' := by
    unfold most
    clear hs
    induction r with
    | nil => simp only [least]; exact Rat.le_refl
    | cons e r ih =>
      obtain ⟨k, w⟩ := e
      simp only [least]
      have hk := h k
      split
      · have := mul_le_mul_of_nonneg (by assumption) hk.2
        grind
      · have := mul_le_mul_of_nonpos (show w ≤ 0 by grind) hk.1
        grind
  grind

/-! # R5. A row that stands for others -/

def scaled (c : Rat) (r : Row) : Row := r.map fun e => (e.1, c * e.2)

theorem rest_scaled (c : Rat) (r : Row) (x : Nat → Rat) : rest (scaled c r) x = c * rest r x := by
  unfold scaled
  induction r with
  | nil => simp only [List.map, rest]; grind
  | cons e r ih => simp only [List.map, rest, ih]; grind

/-- **R5, c > 0.** The kept row has the side U with `c·U ≤ side`, side being the removed row's: within t/c of U, the removed
row, c times the kept one, is within t of its own side. -/
theorem copy_holds (c : Rat) (hc : 0 < c) (r : Row) (x : Nat → Rat) (U side t : Rat) (hU : c * U ≤ side)
    (h : rest r x ≤ U + t / c) : rest (scaled c r) x ≤ side + t := by
  rw [rest_scaled]
  have h1 := mul_le_mul_of_nonneg (Rat.le_of_lt hc) h
  have h2 : c * (t / c) = t := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel c (show c ≠ 0 by grind); grind
  grind

/-- **R5, c < 0:** the removed row's upper side comes from the kept row's lower one. -/
theorem copy_holds_neg (c : Rat) (hc : c < 0) (r : Row) (x : Nat → Rat) (L side t : Rat) (hL : c * L ≤ side)
    (h : L - t / -c ≤ rest r x) : rest (scaled c r) x ≤ side + t := by
  rw [rest_scaled]
  have h1 := mul_le_mul_of_nonpos (Rat.le_of_lt hc) h
  have h2 : -c * (t / -c) = t := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel (-c) (show -c ≠ 0 by grind); grind
  grind

/-- **R5, a copy of a copy.** -/
theorem copy_of_a_copy (c d : Rat) (r : Row) (x : Nat → Rat) :
    rest (scaled c (scaled d r)) x = c * d * rest r x := by
  rw [rest_scaled, rest_scaled]; grind

/-- **R5, refuted without the factor.** `x_0 + x_1 ≤ 1.999999901`, over x ≤ 1 out by 9.9e-8 and so within 1e-7, stands for
`1000·x_0 + 1000·x_1 ≤ 1999.999901`, which is then out by 9.9e-5. -/
theorem the_kept_rows_tolerance_is_not_enough :
    most [(0, 1), (1, 1)] (fun _ => 0) (fun _ => 1) ≤ 1999999901 / 10 ^ 9 + 1 / 10 ^ 7 ∧
      rest (scaled 1000 [(0, 1), (1, 1)]) (fun _ => 1) - 1999999901 / 10 ^ 6 = 99 / 10 ^ 6 := by decide +kernel

end RemovedRows

#print axioms RemovedRows.columns_within_tolerance_are_not_enough
#print axioms RemovedRows.moved_out
#print axioms RemovedRows.moved_out_attained
#print axioms RemovedRows.rest_undo
#print axioms RemovedRows.removed_rows_hold
#print axioms RemovedRows.finding_is_refused
#print axioms RemovedRows.the_value_it_left_with
#print axioms RemovedRows.lower_side
#print axioms RemovedRows.exact_steps_keep_their_rows
#print axioms RemovedRows.smaller_box
#print axioms RemovedRows.copy_holds
#print axioms RemovedRows.copy_holds_neg
#print axioms RemovedRows.copy_of_a_copy
#print axioms RemovedRows.the_kept_rows_tolerance_is_not_enough
