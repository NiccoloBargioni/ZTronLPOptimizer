/-
  SingletonReach.lean — columns that leave through their equation one after the other (presolve rule P6, free and implied
  free column singletons, SPECIFICATION-v0.2.md §7.2), and a bound that rule M1 took from a row (§7.3).  Repair of the
  finding `aChainOfFreeColumnSingletonsKeepsTheOptimum`.

  Rule P6 removes `x_j` with its equation `a·x_j + Σ w_k·x_k = b`; the postsolve gives `x_j = (b − Σ w_k·x_k)/a`.  One
  step alone is in ImpliedFreeColumns.lean (`expanded_within_bounds_of_box_pos`, `_neg`): the value is within τ of the
  bounds while the other columns of the row are in the box the test read.  A column that leaves AFTER it is one of those
  columns, and it too comes back outside its box by up to its own τ.

  S1  the reach.  Undo the steps from the last to the first, and read each row over what its columns can reach: the box for
      a column that stayed, the reach computed before for one that left later.  Every column comes back inside its reach
      (`reached`), whatever the number of steps; so where every reach is within τ of the column's bounds, every column is
      (`held`).
  S2  "each step judged over the bounds of its columns" is refuted: eight links `x_i = 10·x_{i+1} − 9`, every step within
      1e-7, and the first column is outside its bound by more than 0.99 (`each_step_alone_refuted`).
  S3  the same, forwards.  The columns behind x_j miss their bounds by at most E while x_j is in its box and move by at
      most G per unit of it; x_j outside of its box by at most e, they miss by at most E + G·e (`carried`).  Attained
      (`carried_attained`).
  S4  a wider box reaches further (`reach_mono`).  So a column whose bounds the row implies over a wider box has them
      implied over the box itself; and an end that a row gave a column over a box is implied by that row over every smaller
      box: it can go when the row's other columns stay in theirs.
  S5  an end taken from a row says nothing through that row: with it and without it the same points of the other columns
      remain (`idle_end`, with `upper_of_row`, `lower_of_row` for the four cases of sign and side).  This is why a slack
      may leave with the end it had of its own.
  S6  handed back it does harm in numbers that round: an end known to ρ moves the reach by up to Σ |w_k/a|·ρ_k
      (`reach_moves`), and along a chain that is multiplied by the ratios (E3_product in DoubletonErrors.lean).  The numbers
      of the finding: the end of x_16 is 1.78e-14 too high, sixteen links of ratio 10, x_0 at least 177 for 0
      (`finding_numbers`).

  S7  handed back it does no harm where it was rounded outward.  An end taken from an equation and moved out by any amount
      gives, through the same equation, a side that the box of the other columns implies already, over that box and over
      every smaller one (`back_upper_pos` and its three siblings, `back_stays_idle`).  With the numbers of S6 rounded the
      other way nothing climbs (`finding_numbers_outward`).
  S8  a row of one column whose side is known to E: where the column's own end is within E of what the side says, the end
      may stay, and the row is then missed by at most E (`own_end_kept`, `own_end_kept_upper`).

  S9  the check as it is built.  A removed column is read with the hull of its bounds and its reach, every column has a
      tolerance of its own: every column comes back within it (`held_hull`), and steps whose bounds are implied exactly are
      never given up, whatever their ratios multiply to (`exact_steps_are_kept`).  Forwards the two sides are kept apart:
      which end of x_j pushes which bound of a column behind it depends on the sign of the ratio (`carried_above_pos` and its
      three siblings).  Forwards one number per column takes the larger of two misses where they add up
      (`two_partners_add_up`): the check over the hulls is what holds.

  Where the claims stop: rational arithmetic; nothing about doubles, only what an error of a given size is worth.  Finite
  boxes: an infinite end gives no reach on its side and the rule takes no such column.
  Self-contained, core Lean only, no imports; numbers by `decide +kernel` (no `native_decide`).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean SingletonReach.lean
-/

namespace SingletonReach

/-! # Helpers (copied from ImpliedFreeColumns.lean and DoubletonErrors.lean) -/

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem inv_pos' {a : Rat} (h : 0 < a) : 0 < a⁻¹ := Rat.inv_pos.mpr h

/-- Dividing by `a > 0` keeps the order. -/
theorem div_le_div_pos {a u v : Rat} (ha : 0 < a) (h : u ≤ v) : u / a ≤ v / a := by
  rw [Rat.div_def, Rat.div_def]
  have := Rat.mul_nonneg (show 0 ≤ v - u by grind) (Rat.le_of_lt (inv_pos' ha))
  grind

/-- Dividing by `a < 0` turns it round. -/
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

theorem abs_le_iff {u c : Rat} : u.abs ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs; split <;> grind

theorem abs_nonneg' (u : Rat) : 0 ≤ u.abs := by unfold Rat.abs; split <;> grind

theorem abs_neg' (u : Rat) : (-u).abs = u.abs := by unfold Rat.abs; split <;> split <;> grind

theorem abs_mul' (u v : Rat) : (u * v).abs = u.abs * v.abs := by
  have hn : ∀ w : Rat, 0 ≤ w → w.abs = w := fun w h => by unfold Rat.abs; split <;> grind
  have hm : ∀ w : Rat, w ≤ 0 → w.abs = -w := fun w h => by unfold Rat.abs; split <;> grind
  rcases Rat.le_total (a := 0) (b := u) with hu | hu <;>
    rcases Rat.le_total (a := 0) (b := v) with hv | hv
  · rw [hn u hu, hn v hv, hn _ (Rat.mul_nonneg hu hv)]
  · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
    rw [hn u hu, hm v hv, hm _ (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
    rw [hm u hu, hn v hv, hm _ (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
    rw [hm u hu, hm v hv, hn _ (by grind)]; grind

theorem abs_add_le' (u v : Rat) : (u + v).abs ≤ u.abs + v.abs := by
  have h1 := abs_le_iff.mp (Rat.le_refl (a := u.abs))
  have h2 := abs_le_iff.mp (Rat.le_refl (a := v.abs))
  exact abs_le_iff.mpr ⟨by grind, by grind⟩

/-! # Rows, boxes, steps -/

/-- The other entries of a row: column and coefficient. -/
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

/-- One removal: `a·x_j + Σ row = b`, and the bounds x_j left with. -/
structure Step where
  j : Nat
  a : Rat
  b : Rat
  row : Row
  l : Rat
  u : Rat

/-- What the postsolve gives x_j. -/
def value (s : Step) (x : Nat → Rat) : Rat := (s.b - rest s.row x) / s.a

/-- The lower end of what x_j can reach over a box of the others. -/
def reachLower (s : Step) (lo hi : Nat → Rat) : Rat :=
  if 0 < s.a then (s.b - most s.row lo hi) / s.a else (s.b - least s.row lo hi) / s.a

/-- The upper end. -/
def reachUpper (s : Step) (lo hi : Nat → Rat) : Rat :=
  if 0 < s.a then (s.b - least s.row lo hi) / s.a else (s.b - most s.row lo hi) / s.a

def set (x : Nat → Rat) (j : Nat) (v : Rat) : Nat → Rat := fun k => if k = j then v else x k

/-! # S1. The reach -/

/-- One step: the value lies in the reach. -/
theorem value_in_reach (s : Step) (ha : s.a ≠ 0) (lo hi x : Nat → Rat)
    (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) :
    reachLower s lo hi ≤ value s x ∧ value s x ≤ reachUpper s lo hi := by
  have h1 := least_le s.row lo hi x h
  have h2 := le_most s.row lo hi x h
  unfold reachLower reachUpper value
  split
  · exact ⟨div_le_div_pos (by assumption) (by grind), div_le_div_pos (by assumption) (by grind)⟩
  · have hn : s.a < 0 := by grind
    exact ⟨div_le_div_neg hn (by grind), div_le_div_neg hn (by grind)⟩

/-- The point with the removed columns put back; the first of the list is the one removed last. -/
def undo : List Step → (Nat → Rat) → (Nat → Rat)
  | [], x => x
  | s :: earlier, x => undo earlier (set x s.j (value s x))

/-- The ends the columns can reach, over the steps in the same order. -/
def reach : List Step → (Nat → Rat) → (Nat → Rat) → (Nat → Rat) × (Nat → Rat)
  | [], lo, hi => (lo, hi)
  | s :: earlier, lo, hi =>
    reach earlier (set lo s.j (reachLower s lo hi)) (set hi s.j (reachUpper s lo hi))

/-- **S1.** For every point of the box of the columns that stayed, every column comes back inside its reach. -/
theorem reached (steps : List Step) (ha : ∀ s ∈ steps, s.a ≠ 0) (lo hi x : Nat → Rat)
    (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) (k : Nat) :
    (reach steps lo hi).1 k ≤ undo steps x k ∧ undo steps x k ≤ (reach steps lo hi).2 k := by
  induction steps generalizing lo hi x with
  | nil => simp only [reach, undo]; exact h k
  | cons s earlier ih =>
    simp only [reach, undo]
    apply ih (fun t ht => ha t (List.mem_cons_of_mem _ ht))
    intro m
    have hv := value_in_reach s (ha s List.mem_cons_self) lo hi x h
    unfold set
    split
    · exact hv
    · exact h m

/-- What the check at the end of a run asks: at every step, the reach within τ of the bounds. -/
def Promised (τ : Rat) : List Step → (Nat → Rat) → (Nat → Rat) → Prop
  | [], _, _ => True
  | s :: earlier, lo, hi =>
    (s.l - τ ≤ reachLower s lo hi ∧ reachUpper s lo hi ≤ s.u + τ) ∧
      Promised τ earlier (set lo s.j (reachLower s lo hi)) (set hi s.j (reachUpper s lo hi))

/-- Every column within τ of its bounds when it is put back. -/
def Held (τ : Rat) : List Step → (Nat → Rat) → Prop
  | [], _ => True
  | s :: earlier, x =>
    (s.l - τ ≤ value s x ∧ value s x ≤ s.u + τ) ∧ Held τ earlier (set x s.j (value s x))

/-- **S1, the promise.** One τ for every column, whatever the number of steps between it and the columns that stayed. -/
theorem held (τ : Rat) (steps : List Step) (ha : ∀ s ∈ steps, s.a ≠ 0) (lo hi x : Nat → Rat)
    (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) (hp : Promised τ steps lo hi) : Held τ steps x := by
  induction steps generalizing lo hi x with
  | nil => trivial
  | cons s earlier ih =>
    have hv := value_in_reach s (ha s List.mem_cons_self) lo hi x h
    refine ⟨⟨by have := hp.1.1; grind, by have := hp.1.2; grind⟩, ?_⟩
    apply ih (fun t ht => ha t (List.mem_cons_of_mem _ ht)) _ _ _ _ hp.2
    intro m
    unfold set
    split
    · exact hv
    · exact h m

/-! # S2. Each step alone -/

/-- The check as it was: every step over the bounds of its columns, those of a column that left later too. -/
def PromisedAlone (τ : Rat) : List Step → (Nat → Rat) → (Nat → Rat) → Prop
  | [], _, _ => True
  | s :: earlier, lo, hi =>
    (s.l - τ ≤ reachLower s lo hi ∧ reachUpper s lo hi ≤ s.u + τ) ∧
      PromisedAlone τ earlier (set lo s.j s.l) (set hi s.j s.u)

/-- `x_i = 10·x_{i+1} − 9`, column i, with the lower bound 9e-8 above what the bound below implies. -/
def link (i : Nat) (l : Rat) (u : Rat) : Step := ⟨i, 1, -9, [(i + 1, -10)], l, u⟩

/-- The lower bound of the column i links above the last one, which is at least 1. -/
def low : Nat → Rat
  | 0 => 1
  | i + 1 => 10 * low i - 9 + 9 / 10 ^ 8

def high : Nat → Rat
  | 0 => 2
  | i + 1 => 10 * high i - 9

/-- x_7, …, x_0 over x_8 in [1, 2]. -/
def chain : List Step := (List.range 8).map fun t => link (7 - t) (low (t + 1)) (high (t + 1))

instance decidablePromisedAlone (τ : Rat) : (steps : List Step) → (lo hi : Nat → Rat) →
    Decidable (PromisedAlone τ steps lo hi)
  | [], _, _ => isTrue trivial
  | s :: earlier, lo, hi =>
    have := decidablePromisedAlone τ earlier (set lo s.j s.l) (set hi s.j s.u)
    inferInstanceAs (Decidable (_ ∧ _))

/-- **S2, refuted.** Every step of the chain is within 1e-7 of its bounds when it is judged over the bounds of the next
column, and the point x_8 = 1 brings x_0 back at 1, where its lower bound is above 1.99. -/
theorem each_step_alone_refuted :
    PromisedAlone (1 / 10 ^ 7) chain (fun _ => 1) (fun _ => 2) ∧
      undo chain (fun _ => 1) 0 = 1 ∧ (199 / 100 : Rat) < low 8 := by decide +kernel

/-! # S3. Forwards -/

/-- **S3.** A column `s + t·x_j` that stands behind x_j, with `|t| ≤ G`, misses its bounds by at most E while x_j is in
its box [l, u]; where x_j is outside of it by at most e, the column misses them by at most `E + G·e`. -/
theorem carried (s t G E e l u L U x : Rat) (hlu : l ≤ u) (ht : t.abs ≤ G)
    (hbox : ∀ y, l ≤ y → y ≤ u → L - E ≤ s + t * y ∧ s + t * y ≤ U + E)
    (h1 : l - e ≤ x) (h2 : x ≤ u + e) (he : 0 ≤ e) :
    L - (E + G * e) ≤ s + t * x ∧ s + t * x ≤ U + (E + G * e) := by
  -- the point of the box nearest to x
  have near : ∃ y, l ≤ y ∧ y ≤ u ∧ (x - y).abs ≤ e := by
    by_cases ha : x < l
    · exact ⟨l, by grind, hlu, abs_le_iff.mpr ⟨by grind, by grind⟩⟩
    · by_cases hb : u < x
      · exact ⟨u, hlu, by grind, abs_le_iff.mpr ⟨by grind, by grind⟩⟩
      · exact ⟨x, by grind, by grind, abs_le_iff.mpr ⟨by grind, by grind⟩⟩
  obtain ⟨y, hy1, hy2, hy⟩ := near
  have hb := hbox y hy1 hy2
  have hm : (t * (x - y)).abs ≤ G * e := by
    rw [abs_mul']
    have h3 := Rat.mul_nonneg (show 0 ≤ G - t.abs by grind) he
    have h4 := Rat.mul_nonneg (abs_nonneg' t) (show 0 ≤ e - (x - y).abs by grind)
    grind
  have hm' := abs_le_iff.mp hm
  have : s + t * x = (s + t * y) + t * (x - y) := by grind
  rw [this]
  exact ⟨by grind, by grind⟩

/-- **S3, attained:** `10·x_j − 9` over [1, 2] with its bound 9e-8 above 1, and x_j out by 9e-8. -/
theorem carried_attained :
    let E : Rat := 9 / 10 ^ 8
    (1 + E) - (E + 10 * E) = 10 * (1 - E) - 9 := by decide +kernel

/-! # S4. A wider box reaches further -/

theorem least_mono (r : Row) (lo hi lo' hi' : Nat → Rat) (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k) :
    least r lo' hi' ≤ least r lo hi := by
  induction r with
  | nil => simp only [least]; exact Rat.le_refl
  | cons e r ih =>
    obtain ⟨k, w⟩ := e
    simp only [least]
    have hk := h k
    split
    · have := mul_le_mul_of_nonneg (by assumption) hk.1
      grind
    · have := mul_le_mul_of_nonpos (show w ≤ 0 by grind) hk.2
      grind

theorem most_mono (r : Row) (lo hi lo' hi' : Nat → Rat) (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k) :
    most r lo hi ≤ most r lo' hi' := by
  unfold most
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

/-- **S4.** Over a wider box of the others the reach is wider. -/
theorem reach_mono (s : Step) (ha : s.a ≠ 0) (lo hi lo' hi' : Nat → Rat)
    (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k) :
    reachLower s lo' hi' ≤ reachLower s lo hi ∧ reachUpper s lo hi ≤ reachUpper s lo' hi' := by
  have h1 := least_mono s.row lo hi lo' hi' h
  have h2 := most_mono s.row lo hi lo' hi' h
  unfold reachLower reachUpper
  split
  · exact ⟨div_le_div_pos (by assumption) (by grind), div_le_div_pos (by assumption) (by grind)⟩
  · have hn : s.a < 0 := by grind
    exact ⟨div_le_div_neg hn (by grind), div_le_div_neg hn (by grind)⟩

/-- **S4, for the test of P6.** Implied within τ over a wider box (ends of the others as they were before a row gave them
new ones), implied within τ over the box itself. -/
theorem implied_over_the_wider_box (s : Step) (ha : s.a ≠ 0) (τ : Rat) (lo hi lo' hi' : Nat → Rat)
    (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k)
    (hi1 : s.l - τ ≤ reachLower s lo' hi') (hi2 : reachUpper s lo' hi' ≤ s.u + τ) :
    s.l - τ ≤ reachLower s lo hi ∧ reachUpper s lo hi ≤ s.u + τ := by
  have := reach_mono s ha lo hi lo' hi' h
  exact ⟨by grind, by grind⟩

/-- **S4, for an end taken from a row.** The end the row gave x_j over the wider box still holds, by the row alone, at every
point of the smaller one. -/
theorem derived_end_stays_implied (s : Step) (ha : s.a ≠ 0) (lo hi lo' hi' x : Nat → Rat)
    (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k) (hx : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) :
    reachLower s lo' hi' ≤ value s x ∧ value s x ≤ reachUpper s lo' hi' := by
  have h1 := value_in_reach s ha lo hi x hx
  have h2 := reach_mono s ha lo hi lo' hi' h
  exact ⟨by grind, by grind⟩

/-! # S5. An end taken from a row says nothing through that row -/

/-- The row's upper side and the least the others can sum to give `a·y ≤ ru − r0`: an upper end for a > 0, a lower one
for a < 0. -/
theorem upper_of_row (a y r r0 ru : Rat) (hrow : a * y + r ≤ ru) (hr : r0 ≤ r) :
    (0 < a → y ≤ (ru - r0) / a) ∧ (a < 0 → (ru - r0) / a ≤ y) := by
  have e : a ≠ 0 → a * y / a = y := fun h => by rw [Rat.div_def]; have := Rat.mul_inv_cancel a h; grind
  constructor
  · intro ha
    have := div_le_div_pos ha (show a * y ≤ ru - r0 by grind)
    rw [e (by grind)] at this; exact this
  · intro ha
    have := div_le_div_neg ha (show a * y ≤ ru - r0 by grind)
    rw [e (by grind)] at this; exact this

/-- The row's lower side and the largest the others can sum to. -/
theorem lower_of_row (a y r r1 rl : Rat) (hrow : rl ≤ a * y + r) (hr : r ≤ r1) :
    (0 < a → (rl - r1) / a ≤ y) ∧ (a < 0 → y ≤ (rl - r1) / a) := by
  have e : a ≠ 0 → a * y / a = y := fun h => by rw [Rat.div_def]; have := Rat.mul_inv_cancel a h; grind
  constructor
  · intro ha
    have := div_le_div_pos ha (show rl - r1 ≤ a * y by grind)
    rw [e (by grind)] at this; exact this
  · intro ha
    have := div_le_div_neg ha (show rl - r1 ≤ a * y by grind)
    rw [e (by grind)] at this; exact this

/-- **S5.** What the row says of y anyway (`D`) can be asked of y or not: the values r of the others for which some y in
its own bounds (`P`) satisfies the row are the same. -/
theorem idle_end {R P D : Rat → Prop} (h : ∀ y, R y → D y) : (∃ y, P y ∧ D y ∧ R y) ↔ (∃ y, P y ∧ R y) :=
  ⟨fun ⟨y, hp, _, hr⟩ => ⟨y, hp, hr⟩, fun ⟨y, hp, hr⟩ => ⟨y, hp, h y hr, hr⟩⟩

/-- **S5, spelled out for one case:** y in [l, u] with a > 0, the end u' = (ru − r0)/a taken from the row's upper side over
r ≥ r0. For every r the others can sum to, a y in [l, min u u'] that satisfies the row exists exactly when one in [l, u]
does. -/
theorem idle_upper_end (a l u r r0 rl ru : Rat) (ha : 0 < a) (hr : r0 ≤ r) :
    (∃ y, (l ≤ y ∧ y ≤ u) ∧ y ≤ (ru - r0) / a ∧ (rl ≤ a * y + r ∧ a * y + r ≤ ru)) ↔
      (∃ y, (l ≤ y ∧ y ≤ u) ∧ (rl ≤ a * y + r ∧ a * y + r ≤ ru)) :=
  idle_end (P := fun y => l ≤ y ∧ y ≤ u) (D := fun y => y ≤ (ru - r0) / a)
    (R := fun y => rl ≤ a * y + r ∧ a * y + r ≤ ru) (fun y h => (upper_of_row a y r r0 ru h.2 hr).1 ha)

/-! # S6. What an end off by ρ is worth -/

/-- `Σ |w_k|·ρ_k`. -/
def weight : Row → (Nat → Rat) → Rat
  | [], _ => 0
  | (k, w) :: r, ρ => w.abs * ρ k + weight r ρ

theorem least_moves (r : Row) (lo hi lo' hi' ρ : Nat → Rat)
    (h : ∀ k, (lo' k - lo k).abs ≤ ρ k ∧ (hi' k - hi k).abs ≤ ρ k) :
    (least r lo' hi' - least r lo hi).abs ≤ weight r ρ := by
  induction r with
  | nil => simp only [least, weight]; decide +kernel
  | cons e r ih =>
    obtain ⟨k, w⟩ := e
    simp only [least, weight]
    have hk := h k
    have step : ∀ v v' : Rat, (v' - v).abs ≤ ρ k → (w * v' - w * v).abs ≤ w.abs * ρ k := fun v v' hv => by
      rw [show w * v' - w * v = w * (v' - v) by grind, abs_mul']
      have := Rat.mul_nonneg (abs_nonneg' w) (show 0 ≤ ρ k - (v' - v).abs by grind)
      grind
    split
    · have h1 := step (lo k) (lo' k) hk.1
      have h2 := abs_add_le' (w * lo' k - w * lo k) (least r lo' hi' - least r lo hi)
      rw [show w * lo' k + least r lo' hi' - (w * lo k + least r lo hi)
        = (w * lo' k - w * lo k) + (least r lo' hi' - least r lo hi) by grind]
      grind
    · have h1 := step (hi k) (hi' k) hk.2
      have h2 := abs_add_le' (w * hi' k - w * hi k) (least r lo' hi' - least r lo hi)
      rw [show w * hi' k + least r lo' hi' - (w * hi k + least r lo hi)
        = (w * hi' k - w * hi k) + (least r lo' hi' - least r lo hi) by grind]
      grind

/-- **S6.** With every end of the box known to ρ_k, the reach is known to `Σ |w_k|·ρ_k / |a|`. -/
theorem reach_moves (s : Step) (lo hi lo' hi' ρ : Nat → Rat)
    (h : ∀ k, (lo' k - lo k).abs ≤ ρ k ∧ (hi' k - hi k).abs ≤ ρ k) :
    (reachLower s lo' hi' - reachLower s lo hi).abs ≤ weight s.row ρ * (s.a⁻¹).abs ∧
      (reachUpper s lo' hi' - reachUpper s lo hi).abs ≤ weight s.row ρ * (s.a⁻¹).abs := by
  have h1 := least_moves s.row lo hi lo' hi' ρ h
  have h2 : (most s.row lo' hi' - most s.row lo hi).abs ≤ weight s.row ρ :=
    least_moves s.row hi lo hi' lo' ρ (fun k => ⟨(h k).2, (h k).1⟩)
  have key : ∀ v v' : Rat, (v' - v).abs ≤ weight s.row ρ →
      ((s.b - v') / s.a - (s.b - v) / s.a).abs ≤ weight s.row ρ * (s.a⁻¹).abs := fun v v' hv => by
    rw [Rat.div_def, Rat.div_def, show (s.b - v') * s.a⁻¹ - (s.b - v) * s.a⁻¹ = -((v' - v) * s.a⁻¹) by grind,
      abs_neg', abs_mul']
    have := Rat.mul_nonneg (abs_nonneg' s.a⁻¹) (show 0 ≤ weight s.row ρ - (v' - v).abs by grind)
    grind
  unfold reachLower reachUpper
  split
  · exact ⟨key _ _ h2, key _ _ h1⟩
  · exact ⟨key _ _ h1, key _ _ h2⟩

/-- x_0 from x_16 through sixteen links `x_i = 10·x_{i+1} + d_i`: only the difference matters. -/
def climb : List Rat → Rat → Rat
  | [], v => v
  | d :: ds, v => 10 * climb ds v + d

/-- **S6, the numbers of the finding.** The end that x_0 ≥ 0 gives x_16, 1.78e-14 too high in doubles, is x_0 ≥ 178 when
it is handed back, whatever the constants of the rows. -/
theorem finding_numbers (ds : List Rat) (h : ds.length = 16) (e : Rat) :
    climb ds (e + 178 / 10 ^ 16) = climb ds e + 178 := by
  have gen : ∀ (ds : List Rat) (e δ : Rat), climb ds (e + δ) = climb ds e + 10 ^ ds.length * δ := by
    intro ds
    induction ds with
    | nil => intro e δ; simp only [climb, List.length_nil]; grind
    | cons d ds ih =>
      intro e δ
      simp only [climb, List.length_cons]
      rw [ih, Rat.pow_succ]; grind
  rw [gen, h]
  have : (10 : Rat) ^ 16 * (178 / 10 ^ 16) = 178 := by decide +kernel
  rw [this]

/-! # S7. An end rounded outward, handed back -/

/-- `a > 0`: the upper end `(b − r0)/a` that `a·y + r = b` gives y over `r ≥ r0`, moved up to `e`.  With y gone the
equation says `r ≥ b − a·e`, which is no more than `r ≥ r0`. -/
theorem back_upper_pos (a b r0 e : Rat) (ha : 0 < a) (he : (b - r0) / a ≤ e) : b - a * e ≤ r0 := by
  have h := mul_le_mul_of_nonneg (Rat.le_of_lt ha) he
  have h2 : a * ((b - r0) / a) = b - r0 := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel a (show a ≠ 0 by grind); grind
  grind

/-- `a > 0`, the lower end over `r ≤ r1`, moved down: the equation says `r ≤ b − a·e`, no less than `r1`. -/
theorem back_lower_pos (a b r1 e : Rat) (ha : 0 < a) (he : e ≤ (b - r1) / a) : r1 ≤ b - a * e := by
  have h := mul_le_mul_of_nonneg (Rat.le_of_lt ha) he
  have h2 : a * ((b - r1) / a) = b - r1 := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel a (show a ≠ 0 by grind); grind
  grind

/-- `a < 0`, the lower end `(b − r0)/a` over `r ≥ r0`, moved down. -/
theorem back_lower_neg (a b r0 e : Rat) (ha : a < 0) (he : e ≤ (b - r0) / a) : b - a * e ≤ r0 := by
  have h := mul_le_mul_of_nonpos (Rat.le_of_lt ha) he
  have h2 : a * ((b - r0) / a) = b - r0 := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel a (show a ≠ 0 by grind); grind
  grind

/-- `a < 0`, the upper end over `r ≤ r1`, moved up. -/
theorem back_upper_neg (a b r1 e : Rat) (ha : a < 0) (he : (b - r1) / a ≤ e) : r1 ≤ b - a * e := by
  have h := mul_le_mul_of_nonpos (Rat.le_of_lt ha) he
  have h2 : a * ((b - r1) / a) = b - r1 := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel a (show a ≠ 0 by grind); grind
  grind

/-- **S7.** What the equation says once y has left with such an end is implied by the box the end was taken over, and by
every smaller box: `side ≤ least` stays true when the least grows. -/
theorem back_stays_idle (r : Row) (lo hi lo' hi' x : Nat → Rat) (side : Rat)
    (h : ∀ k, lo' k ≤ lo k ∧ hi k ≤ hi' k) (hx : ∀ k, lo k ≤ x k ∧ x k ≤ hi k)
    (hs : side ≤ least r lo' hi') : side ≤ rest r x := by
  have h1 := least_mono r lo hi lo' hi' h
  have h2 := least_le r lo hi x hx
  grind

/-- **S7, the numbers of S6 rounded outward:** the end that x_0 ≥ 0 gives x_16, too LOW by any δ ≥ 0, comes back as an end
of x_0 at or below the one it was taken from. -/
theorem finding_numbers_outward (ds : List Rat) (e δ : Rat) (hδ : 0 ≤ δ) : climb ds (e - δ) ≤ climb ds e := by
  induction ds with
  | nil => simp only [climb]; grind
  | cons d ds ih => simp only [climb]; grind

/-! # S8. A row of one column whose side is known to E -/

/-- `rl ≤ a·y` with `rl` known to E, a > 0: y's own end l is at least `(rl − E)/a`, and stays.  Every y ≥ l misses the row
by at most E. -/
theorem own_end_kept (a rl E l y : Rat) (ha : 0 < a) (hl : (rl - E) / a ≤ l) (hy : l ≤ y) : rl - E ≤ a * y := by
  have h := mul_le_mul_of_nonneg (Rat.le_of_lt ha) (show (rl - E) / a ≤ y by grind)
  have h2 : a * ((rl - E) / a) = rl - E := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel a (show a ≠ 0 by grind); grind
  grind

/-- The same for the upper side. -/
theorem own_end_kept_upper (a ru E u y : Rat) (ha : 0 < a) (hu : u ≤ (ru + E) / a) (hy : y ≤ u) : a * y ≤ ru + E := by
  have h := mul_le_mul_of_nonneg (Rat.le_of_lt ha) (show y ≤ (ru + E) / a by grind)
  have h2 : a * ((ru + E) / a) = ru + E := by
    rw [Rat.div_def]; have := Rat.mul_inv_cancel a (show a ≠ 0 by grind); grind
  grind

/-! # S9. The check as it is built: a tolerance of its own for every column, the hull, the two sides apart -/

/-- A removed column is read by the steps recorded before it with the hull of the bounds it left with and of its reach:
its bounds, moved out by what its own step may miss them by.  τ is the column's own tolerance. -/
def PromisedHull (τ : Step → Rat) : List Step → (Nat → Rat) → (Nat → Rat) → Prop
  | [], _, _ => True
  | s :: earlier, lo, hi =>
    (s.l - τ s ≤ reachLower s lo hi ∧ reachUpper s lo hi ≤ s.u + τ s) ∧
      PromisedHull τ earlier (set lo s.j (min s.l (reachLower s lo hi))) (set hi s.j (max s.u (reachUpper s lo hi)))

def HeldEach (τ : Step → Rat) : List Step → (Nat → Rat) → Prop
  | [], _ => True
  | s :: earlier, x =>
    (s.l - τ s ≤ value s x ∧ value s x ≤ s.u + τ s) ∧ HeldEach τ earlier (set x s.j (value s x))

/-- **S9.** Where the check over the hulls holds, every column comes back within its own τ, whatever the number of steps and
whatever the ratios multiply to. -/
theorem held_hull (τ : Step → Rat) (steps : List Step) (ha : ∀ s ∈ steps, s.a ≠ 0) (lo hi x : Nat → Rat)
    (h : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) (hp : PromisedHull τ steps lo hi) : HeldEach τ steps x := by
  induction steps generalizing lo hi x with
  | nil => trivial
  | cons s earlier ih =>
    have hv := value_in_reach s (ha s List.mem_cons_self) lo hi x h
    refine ⟨⟨by have := hp.1.1; grind, by have := hp.1.2; grind⟩, ?_⟩
    apply ih (fun t ht => ha t (List.mem_cons_of_mem _ ht)) _ _ _ _ hp.2
    intro m
    unfold set
    split
    · exact ⟨by grind, by grind⟩
    · exact h m

/-- **S9, no sound step is given up.** Steps whose bounds are implied exactly, each over the bounds of its columns, pass the
check over the hulls with any τ ≥ 0: the hull is then the column's bounds, and the growth of the chain is multiplied by 0. -/
theorem exact_steps_are_kept (τ : Step → Rat) (hτ : ∀ s, 0 ≤ τ s) (steps : List Step) (lo hi : Nat → Rat)
    (hp : PromisedAlone 0 steps lo hi) : PromisedHull τ steps lo hi := by
  induction steps generalizing lo hi with
  | nil => trivial
  | cons s earlier ih =>
    have h1 := hp.1.1
    have h2 := hp.1.2
    have h3 := hτ s
    refine ⟨⟨by grind, by grind⟩, ?_⟩
    have e1 : min s.l (reachLower s lo hi) = s.l := by grind
    have e2 : max s.u (reachUpper s lo hi) = s.u := by grind
    rw [e1, e2]
    exact ih _ _ hp.2

/-- **S9, forwards, one side at a time.**  A column `s + t·x_j` behind x_j that is at most E above its upper bound U while
x_j ≤ u is at most `E + t·e` above it where x_j ≤ u + e (t ≥ 0) … -/
theorem carried_above_pos (s t E e u U x : Rat) (ht : 0 ≤ t) (hbox : ∀ y, y ≤ u → s + t * y ≤ U + E)
    (hx : x ≤ u + e) : s + t * x ≤ U + (E + t * e) := by
  have h1 := hbox u Rat.le_refl
  have h2 := mul_le_mul_of_nonneg ht hx
  grind

/-- … and for t ≤ 0 it is x_j BELOW its lower bound that pushes the column above. -/
theorem carried_above_neg (s t E e l U x : Rat) (ht : t ≤ 0) (hbox : ∀ y, l ≤ y → s + t * y ≤ U + E)
    (hx : l - e ≤ x) : s + t * x ≤ U + (E + -t * e) := by
  have h1 := hbox l Rat.le_refl
  have h2 := mul_le_mul_of_nonpos ht hx
  grind

theorem carried_below_pos (s t E e l L x : Rat) (ht : 0 ≤ t) (hbox : ∀ y, l ≤ y → L - E ≤ s + t * y)
    (hx : l - e ≤ x) : L - (E + t * e) ≤ s + t * x := by
  have h1 := hbox l Rat.le_refl
  have h2 := mul_le_mul_of_nonneg ht hx
  grind

theorem carried_below_neg (s t E e u L x : Rat) (ht : t ≤ 0) (hbox : ∀ y, y ≤ u → L - E ≤ s + t * y)
    (hx : x ≤ u + e) : L - (E + -t * e) ≤ s + t * x := by
  have h1 := hbox u Rat.le_refl
  have h2 := mul_le_mul_of_nonpos ht hx
  grind

/-- **S9, what one number per column forgets.**  x_0 = x_1 + x_2 with x_0 ≥ 2·e, x_1 ≥ e, x_2 ≥ e; both partners leave, each
within e of its bound, and come back at 0: x_0 is 2·e below its bound, not e.  The forward account keeps the larger of two
misses, not their sum, so the check over the hulls stands behind it. -/
theorem two_partners_add_up :
    let e : Rat := 1 / 10 ^ 7
    let x := undo [⟨2, 1, 0, [(4, -1)], e, 1⟩, ⟨1, 1, 0, [(3, -1)], e, 1⟩, ⟨0, 1, 0, [(1, -1), (2, -1)], 2 * e, 2⟩]
      (fun _ => 0)
    x 1 = e - e ∧ x 2 = e - e ∧ x 0 = 2 * e - 2 * e := by decide +kernel

end SingletonReach

#print axioms SingletonReach.reached
#print axioms SingletonReach.held
#print axioms SingletonReach.each_step_alone_refuted
#print axioms SingletonReach.carried
#print axioms SingletonReach.implied_over_the_wider_box
#print axioms SingletonReach.derived_end_stays_implied
#print axioms SingletonReach.idle_upper_end
#print axioms SingletonReach.reach_moves
#print axioms SingletonReach.finding_numbers
#print axioms SingletonReach.back_upper_pos
#print axioms SingletonReach.back_lower_pos
#print axioms SingletonReach.back_lower_neg
#print axioms SingletonReach.back_upper_neg
#print axioms SingletonReach.back_stays_idle
#print axioms SingletonReach.finding_numbers_outward
#print axioms SingletonReach.own_end_kept
#print axioms SingletonReach.own_end_kept_upper
#print axioms SingletonReach.held_hull
#print axioms SingletonReach.exact_steps_are_kept
#print axioms SingletonReach.carried_above_pos
#print axioms SingletonReach.carried_above_neg
#print axioms SingletonReach.carried_below_pos
#print axioms SingletonReach.carried_below_neg
#print axioms SingletonReach.two_partners_add_up
