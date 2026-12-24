/-
  MixedRows.lean — what a search may take on a row that has continuous columns beside its integer columns
  (repair of 2026-12-24 of the finding `onSeededMixedRowsTheSearchFindsTheOptimum`, "`.optimal` at a point
  whole units beyond a side of a row that has a continuous column", SPECIFICATION-v0.2.md §13.17 item 91; the
  repair is item 97).

  The setting.  The row is `Σ a_j·x_j + Σ w_c·s_c ≤ b`: `x` has whole values, `s` the values of the continuous
  columns.  `act` is the first sum, `rest` the second.  A whole value carries no error of an LP solve, so `act`
  is known (WholeRows.lean, W6 and W7).  What an engine did not solve is `s`, and all that `s` can do for the row
  is known too: inside its bounds `rest` is at least `leastOf`, its value at the corner where each column has the
  bound that takes from the activity.  A completion of `x` is an `s` inside these bounds with which the row holds.

  Everything is over `Rat`; there is no floating point.  A lower side `b ≤ …` is the upper side of the row times −1
  (WholeRows.lean, `act_neg`; here `most_is_most`), so only upper sides are written, but in M6.

  Map: theorem → what it backs.
  * M1 `least_is_least`, `no_completion_no_point`: no `s` inside the bounds adds less than `leastOf`, so where the
    whole values are beyond the side by more even then, no `s` makes a point of them.  Only the bounds on the helping
    side are asked for (`Helps`); a column without one has no `leastOf`, and nothing is claimed.  Backs
    `IntegerRow.side`, `IncumbentRule.refusingIntegerRows`.
  * M2 `a_mixed_row_is_a_row_of_its_integer_columns`: the row has a completion at `x` exactly where
    `act x ≤ b - leastOf`: it is a row of integer columns alone with a moved side, and what WholeRows.lean says of
    those holds of it.  So a point that has a completion is never refused (the healthy half).
  * M3 `no_point_of_the_box_has_a_completion`: W3 of WholeRows.lean for such a row.  `R` is how a side is read, at the
    activity with the continuous columns at their corner; all that is used of it is `Slow`, which SideReading.lean
    proves of the reading (`reading_grows`, `reading_grows_slowly`) and `the_reading_without_a_step_is_slow` here of
    the form it has in a mixed row, `max(t, r·|A|)`.  Backs `IntegerRow.refusesEveryPoint` and
    `TreeSearch.integerRowRefusal`: a leaf closed as empty, a column's bounds drawn in.
  * M4 `a_fixed_integer_part_empties_the_box`: a node that fixes the integer columns of the row at values without a
    completion has no point.  Backs the same in a search on a reduced problem.
  * M5 `moved_bounds_give`: bounds read `t_c` further out give the row Σ |w_c|·t_c more, and nothing else.
    `less_than_the_miss_completes_nothing`: whole values that are beyond the side by `e` with the continuous columns at
    their corner stay beyond it where the bounds give less than `e`.  With `e` half a step of the row it backs
    `ContinuousPart.given`, which cuts that sum at 0.49 of a step; R4 is why the cut is there.
  * M6 `no_multiple_in_the_window_no_point`: where the coefficients of the integer columns are whole multiples of `g` and
    no multiple of `g` lies between the sides moved by what the continuous columns can add, there is no point, whatever
    bounds the integer columns have.  Backs `IntegerRow.refusesEveryActivity`: 2x − 2y + s = 1, s in 0…1/2
    (`the_twin_of_pre23_has_no_point`).
  * M7 `terms_taken_into_the_side`: with the columns `js` fixed, the row with their terms in it and the row without
    them, its side moved by their sum, have the same points.  Backs `CompiledLP.withWholeTermsInTheSides`, on which
    `TreeSearch.solveWhole` solves for the continuous columns: there the row is scaled by their coefficients and not by
    those of the integer columns.
  * M8 `what_a_split_leaves`: a node without its points at the whole value `p` of a column and with the best of those
    known loses nothing by a split at `p`.  (That the splits end: WholeRows.lean W5, BranchSplit.lean S4.)
  * Refuted claims, on the numbers of three wrong models of the family (`MixedRowModel.seeded` 43, 68, 28).
    R1 `the_engines_tolerance_is_no_account_of_whole_values` (43): 31 units beyond the side, of which the continuous
       column can take 5; on the row divided by its largest coefficient that is 3.5e-10.
    R2 `each_row_has_a_completion_and_the_point_has_none`: two rows, one continuous column.  So a point whose every row
       has a completion may have none, and only an LP in the continuous columns says so.  Backs `TreeSearch.completion`,
       and why a point whose integer columns the presolve decided is no answer where it leaves a row open
       (`IncumbentRule.openRows` in `BranchAndBound.solve`).
    R3 `a_miss_that_rounding_is_said_to_explain_is_worth_something` (68): a completion exists, at s = 2; the point at
       s = 0 misses the side by 2, which 1e4 units of 2⁻⁵² of the terms allow, and is worth 26 where the best completion is
       worth 25.98.
    R4 `a_bound_read_by_an_absolute_tolerance_makes_a_unit` (28 and 145): s in 0…5e-8 with the coefficient −1e7 gives half a
       unit, and 1e-7 more on the bound gives another whole one; s in 0…1/2 with 1e7 takes one back at −1e-7: completions of
       points that have none.

  Where the claims stop: exact arithmetic over Rat, nothing about doubles (what the sums round by is an allowance that
  the code adds, `IntegerRow.rounding`; nothing here says that it is enough), nothing about
  an LP solve or its tolerances, nothing about a point whose rows have completions but no common one (R2) except that it
  exists, nothing about continuous columns without a bound on the helping side, and not that the Swift code meets the
  hypotheses.  That the tolerance on the bounds should give the row less than half a step, and all it is worth in a row
  whose whole values have no common step, is a choice, not a claim: what stands between is less than half a unit, and the
  point is one of the row as every engine reads it.

  Self-contained; core Lean only, no imports.  The first two sections are copies from WholeRows.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MixedRows.lean
-/

namespace MixedRows

/-! # Sums and sizes, the box of whole values, its corner (copied from WholeRows.lean) -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

theorem lsum_congr {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x = g x) → lsum xs f = lsum xs g
  | [], _ => rfl
  | x :: xs, h => by
    simp only [lsum]
    rw [h x (List.mem_cons_self ..), lsum_congr f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))]

theorem lsum_le {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x ≤ g x) → lsum xs f ≤ lsum xs g
  | [], _ => by simp only [lsum]; grind
  | x :: xs, h => by
    simp only [lsum]
    have hx := h x (List.mem_cons_self ..)
    have r := lsum_le f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

theorem lsum_neg {α : Type} (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => -f x) = -lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_neg f xs]; grind

theorem lsum_nonneg {α : Type} (f : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, 0 ≤ f x) → 0 ≤ lsum xs f
  | [], _ => by simp only [lsum]; grind
  | x :: xs, h => by
    simp only [lsum]
    have hx := h x (List.mem_cons_self ..)
    have r := lsum_nonneg f xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

/-- `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; grind

theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q := by unfold qabs; grind

theorem qabs_le {q b : Rat} (h1 : q ≤ b) (h2 : -q ≤ b) : qabs q ≤ b := by unfold qabs; grind

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs
  have h' : ¬ q < 0 := by grind
  simp only [h', ↓reduceIte]

theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · simp only [h1, ↓reduceIte]
  · simp only [h1, ↓reduceIte]; grind

/-- The activity `Σ a_j·x_j` at a point with whole values. -/
def act (js : List Nat) (a : Nat → Rat) (x : Nat → Int) : Rat :=
  lsum js (fun j => a j * (x j : Rat))

/-- The size of its terms, `Σ |a_j·x_j|`. -/
def size (js : List Nat) (a : Nat → Rat) (x : Nat → Int) : Rat :=
  lsum js (fun j => qabs (a j * (x j : Rat)))

/-- A box of whole values. -/
def In (lo hi x : Nat → Int) : Prop := ∀ j, lo j ≤ x j ∧ x j ≤ hi j

/-- The corner of the box where the row's activity is least. -/
def corner (a : Nat → Rat) (lo hi : Nat → Int) (j : Nat) : Int := if 0 ≤ a j then lo j else hi j

/-- What the term of column `j` has more at `x` than at the corner. -/
def more (a : Nat → Rat) (lo hi x : Nat → Int) (j : Nat) : Rat :=
  a j * (x j : Rat) - a j * ((corner a lo hi j : Int) : Rat)

theorem more_nonneg (a : Nat → Rat) {lo hi x : Nat → Int} (hx : In lo hi x) (j : Nat) :
    0 ≤ more a lo hi x j := by
  have h1 : (lo j : Rat) ≤ (x j : Rat) := Rat.intCast_le_intCast.mpr (hx j).1
  have h2 : (x j : Rat) ≤ (hi j : Rat) := Rat.intCast_le_intCast.mpr (hx j).2
  unfold more
  by_cases c : 0 ≤ a j
  · have e : corner a lo hi j = lo j := by unfold corner; simp only [c, ↓reduceIte]
    have p := Rat.mul_nonneg c (show 0 ≤ (x j : Rat) - (lo j : Rat) by grind)
    rw [e]
    grind
  · have e : corner a lo hi j = hi j := by unfold corner; simp only [c, ↓reduceIte]
    have p := Rat.mul_nonneg (show 0 ≤ -a j by grind) (show 0 ≤ (hi j : Rat) - (x j : Rat) by grind)
    rw [e]
    grind

/-- A number that grows has a size that grows by no more. -/
theorem size_grows_no_faster {p q : Rat} (h : p ≤ q) : qabs q ≤ qabs p + (q - p) := by
  have h1 := (le_qabs p).1
  have h2 := (le_qabs p).2
  exact qabs_le (by grind) (by grind)

theorem act_from_the_corner (js : List Nat) (a : Nat → Rat) (lo hi x : Nat → Int) :
    act js a x = act js a (corner a lo hi) + lsum js (more a lo hi x) := by
  unfold act
  rw [← lsum_add]
  refine lsum_congr _ _ js (fun j _ => ?_)
  show a j * (x j : Rat) = a j * ((corner a lo hi j : Int) : Rat) + more a lo hi x j
  unfold more
  grind

theorem size_from_the_corner (js : List Nat) (a : Nat → Rat) {lo hi x : Nat → Int} (hx : In lo hi x) :
    size js a x ≤ size js a (corner a lo hi) + lsum js (more a lo hi x) := by
  unfold size
  rw [← lsum_add]
  refine lsum_le _ _ js (fun j _ => ?_)
  show qabs (a j * (x j : Rat)) ≤ qabs (a j * ((corner a lo hi j : Int) : Rat)) + more a lo hi x j
  have h := more_nonneg a hx j
  unfold more at h ⊢
  exact size_grows_no_faster (by grind)

theorem size_nonneg (js : List Nat) (a : Nat → Rat) (x : Nat → Int) : 0 ≤ size js a x := by
  unfold size
  exact lsum_nonneg _ js (fun j _ => qabs_nonneg _)

/-- **W4.** A box in which every column of the row has one value gives the row one activity and its terms one
size. -/
theorem a_fixed_row_has_one_activity {js : List Nat} (a : Nat → Rat) {lo hi x y : Nat → Int}
    (hf : ∀ j ∈ js, lo j = hi j) (hx : In lo hi x) (hy : In lo hi y) :
    act js a x = act js a y ∧ size js a x = size js a y := by
  have e : ∀ j ∈ js, x j = y j := by
    intro j hj
    have h := hf j hj
    have h1 := hx j
    have h2 := hy j
    omega
  constructor
  · unfold act
    refine lsum_congr _ _ js (fun j hj => ?_)
    show a j * (x j : Rat) = a j * (y j : Rat)
    rw [e j hj]
  · unfold size
    refine lsum_congr _ _ js (fun j hj => ?_)
    show qabs (a j * (x j : Rat)) = qabs (a j * (y j : Rat))
    rw [e j hj]

/-! # What the continuous columns can add -/

theorem lsum_append {α : Type} (f : α → Rat) :
    ∀ (xs ys : List α), lsum (xs ++ ys) f = lsum xs f + lsum ys f
  | [], ys => by
    show lsum ys f = 0 + lsum ys f
    grind
  | x :: xs, ys => by
    show f x + lsum (xs ++ ys) f = (f x + lsum xs f) + lsum ys f
    rw [lsum_append f xs ys]
    grind

/-- What the continuous columns `cs` add to the activity at the values `s`. -/
def rest (cs : List Nat) (w s : Nat → Rat) : Rat := lsum cs (fun c => w c * s c)

/-- The bound of column `c` that takes from the activity: the lower one under a coefficient ≥ 0, else the upper. -/
def helping (w l h : Nat → Rat) (c : Nat) : Rat := if 0 ≤ w c then l c else h c

/-- What the continuous columns add at their corner. -/
def leastOf (cs : List Nat) (w l h : Nat → Rat) : Rat := rest cs w (helping w l h)

/-- `s` keeps the bounds on the helping side.  The other ones are not asked for. -/
def Helps (cs : List Nat) (w l h s : Nat → Rat) : Prop :=
  ∀ c ∈ cs, (0 ≤ w c → l c ≤ s c) ∧ (¬ 0 ≤ w c → s c ≤ h c)

theorem helping_pos {w l h : Nat → Rat} {c : Nat} (d : 0 ≤ w c) : helping w l h c = l c := by
  unfold helping; simp only [d, ↓reduceIte]

theorem helping_neg {w l h : Nat → Rat} {c : Nat} (d : ¬ 0 ≤ w c) : helping w l h c = h c := by
  unfold helping; simp only [d, ↓reduceIte]

/-! # M1, M2: no completion, no point -/

/-- **M1.** Inside their bounds the continuous columns add at least what they add at their corner. -/
theorem least_is_least {cs : List Nat} {w l h s : Nat → Rat} (hs : Helps cs w l h s) :
    leastOf cs w l h ≤ rest cs w s := by
  unfold leastOf rest
  refine lsum_le _ _ cs (fun c hc => ?_)
  show w c * helping w l h c ≤ w c * s c
  have k := hs c hc
  by_cases d : 0 ≤ w c
  · have h1 := k.1 d
    have p := Rat.mul_nonneg d (show 0 ≤ s c - l c by grind)
    rw [helping_pos d]
    grind
  · have h2 := k.2 d
    have p := Rat.mul_nonneg (show 0 ≤ -w c by grind) (show 0 ≤ h c - s c by grind)
    rw [helping_neg d]
    grind

/-- **M1.** Where the whole values are beyond the side `b` (as it is read) even with the continuous columns at their
corner, no values of these inside their bounds hold the row. -/
theorem no_completion_no_point {js cs : List Nat} {a w l h : Nat → Rat} {x : Nat → Int} {b : Rat}
    (hb : b < act js a x + leastOf cs w l h) :
    ∀ s, Helps cs w l h s → ¬ act js a x + rest cs w s ≤ b := by
  intro s hs ht
  have k := least_is_least hs
  grind

/-- **M2.** The row has a completion at `x` exactly where `x` holds the row of its integer columns with the side moved by
what the continuous columns add at their corner; the corner is one. -/
theorem a_mixed_row_is_a_row_of_its_integer_columns {js cs : List Nat} {a w l h : Nat → Rat} {x : Nat → Int} {b : Rat} :
    (∃ s, Helps cs w l h s ∧ act js a x + rest cs w s ≤ b) ↔ act js a x ≤ b - leastOf cs w l h := by
  constructor
  · intro he
    obtain ⟨s, hs, ht⟩ := he
    have k := least_is_least hs
    grind
  · intro ht
    refine ⟨helping w l h, ?_, ?_⟩
    · intro c _
      refine ⟨fun d => ?_, fun d => ?_⟩
      · have e := helping_pos (l := l) (h := h) d
        grind
      · have e := helping_neg (l := l) (h := h) d
        grind
    · show act js a x + leastOf cs w l h ≤ b
      grind

/-! # M3, M4: a box without a completion -/

/-- All that is used of how a side is read: it does not fall where the activity grows, and grows by at most `r` times
what the activity grows by. -/
structure Slow (R : Rat → Rat) (r : Rat) : Prop where
  up : ∀ p q, qabs p ≤ qabs q → R p ≤ R q
  slow : ∀ p q, qabs p ≤ qabs q → R q ≤ R p + r * (qabs q - qabs p)

/-- How a side is read where the row has no step: a fixed part `t`, or `r` times the activity where that is more. -/
def reach (t r a : Rat) : Rat := if t ≤ r * qabs a then r * qabs a else t

theorem the_reading_without_a_step_is_slow {t r : Rat} (hr : 0 ≤ r) : Slow (reach t r) r := by
  constructor
  · intro p q h
    have k := Rat.mul_nonneg hr (show 0 ≤ qabs q - qabs p by grind)
    unfold reach
    grind
  · intro p q h
    have k := Rat.mul_nonneg hr (show 0 ≤ qabs q - qabs p by grind)
    unfold reach
    grind

/-- `beyond_the_reading_stays_beyond` of WholeRows.lean for every slow reading. -/
theorem beyond_a_slow_reading_stays_beyond {R : Rat → Rat} {r u b A M A' M' D : Rat} (hR : Slow R r) (hr : 0 ≤ r)
    (hu : 0 ≤ u) (hru : r + u ≤ 1) (hM : 0 ≤ M) (hD : 0 ≤ D) (hA : A' = A + D) (hM' : M' ≤ M + D)
    (h : b + (R A + u * (2 * M)) < A) : b + (R A' + u * M') < A' := by
  have q : qabs A' ≤ qabs A + D := by unfold qabs; grind
  have h1 : R A' ≤ R A + r * D := by
    by_cases c : qabs A ≤ qabs A'
    · have h2 := hR.slow A A' c
      have p := Rat.mul_nonneg hr (show 0 ≤ qabs A + D - qabs A' by grind)
      grind
    · have h2 := hR.up A' A (show qabs A' ≤ qabs A by grind)
      have p := Rat.mul_nonneg hr hD
      grind
  have p1 := Rat.mul_nonneg hu (show 0 ≤ M + D - M' by grind)
  have p2 := Rat.mul_nonneg hu hM
  have p3 := Rat.mul_nonneg (show 0 ≤ 1 - (r + u) by grind) hD
  grind

/-- **M3.** `u` is what the sum of the integer columns may round by, for a unit of the size of its terms.  Where the corner
of the box, with the continuous columns at theirs, is beyond the side by more than the reading there and `u` times twice
the size, no whole values of the box have a completion within what the rule allows them.  No bound on the far side of any
column is used. -/
theorem no_point_of_the_box_has_a_completion {R : Rat → Rat} {r u b : Rat} (hR : Slow R r) (hr : 0 ≤ r) (hu : 0 ≤ u)
    (hru : r + u ≤ 1) {js cs : List Nat} {a w l h : Nat → Rat} {lo hi : Nat → Int}
    (hb : b + (R (act js a (corner a lo hi) + leastOf cs w l h) + u * (2 * size js a (corner a lo hi))) <
      act js a (corner a lo hi) + leastOf cs w l h) :
    ∀ x, In lo hi x → ∀ s, Helps cs w l h s →
      ¬ act js a x + rest cs w s ≤ b + (R (act js a x + leastOf cs w l h) + u * size js a x) := by
  intro x hx s hs ht
  have hM := size_nonneg js a (corner a lo hi)
  have hD := lsum_nonneg (more a lo hi x) js (fun j _ => more_nonneg a hx j)
  have hA := act_from_the_corner js a lo hi x
  have hZ := size_from_the_corner js a hx
  have k := beyond_a_slow_reading_stays_beyond (b := b) (D := lsum js (more a lo hi x))
    (A := act js a (corner a lo hi) + leastOf cs w l h) (A' := act js a x + leastOf cs w l h)
    (M := size js a (corner a lo hi)) (M' := size js a x) hR hr hu hru hM hD (by grind) (by grind) hb
  have m := least_is_least hs
  grind

/-- **M4.** A box that fixes the integer columns of the row at values without a completion has no point. -/
theorem a_fixed_integer_part_empties_the_box {js cs : List Nat} {a w l h : Nat → Rat} {lo hi p : Nat → Int} {b : Rat}
    (hf : ∀ j ∈ js, lo j = hi j) (hp : In lo hi p) (hb : b < act js a p + leastOf cs w l h) :
    ∀ x, In lo hi x → ∀ s, Helps cs w l h s → ¬ act js a x + rest cs w s ≤ b := by
  intro x hx
  have e := (a_fixed_row_has_one_activity a hf hx hp).1
  have hb' : b < act js a x + leastOf cs w l h := by rw [e]; exact hb
  exact no_completion_no_point hb'

/-! # M5: how a bound is read -/

/-- **M5.** Bounds read `t` further out give the row Σ |w|·t. -/
theorem moved_bounds_give (cs : List Nat) (w l h t : Nat → Rat) :
    leastOf cs w (fun c => l c - t c) (fun c => h c + t c) =
      leastOf cs w l h + -lsum cs (fun c => qabs (w c) * t c) := by
  unfold leastOf rest
  rw [← lsum_neg, ← lsum_add]
  refine lsum_congr _ _ cs (fun c _ => ?_)
  show w c * helping w (fun c => l c - t c) (fun c => h c + t c) c = w c * helping w l h c + -(qabs (w c) * t c)
  by_cases d : 0 ≤ w c
  · have e1 : helping w (fun c => l c - t c) (fun c => h c + t c) c = l c - t c := helping_pos d
    have e2 : helping w l h c = l c := helping_pos d
    rw [e1, e2, qabs_of_nonneg d]
    grind
  · have e1 : helping w (fun c => l c - t c) (fun c => h c + t c) c = h c + t c := helping_neg d
    have e2 : helping w l h c = h c := helping_neg d
    rw [e1, e2, qabs_of_nonpos (show w c ≤ 0 by grind)]
    grind

/-- **M5.** Beyond the side by `e` or more at the corner of the continuous columns, and still beyond it where the tolerance on
their bounds gives the row `d < e`.  In use `e` is half a step of the row and `d` at most 0.49 of one. -/
theorem less_than_the_miss_completes_nothing {js cs : List Nat} {a w l h : Nat → Rat} {x : Nat → Int} {b e d : Rat}
    (hb : b + e ≤ act js a x + leastOf cs w l h) (hd : d < e) :
    b < act js a x + (leastOf cs w l h + -d) := by
  grind

/-! # M6: whole multiples between moved sides -/

/-- What the continuous columns add at most. -/
def mostOf (cs : List Nat) (w l h : Nat → Rat) : Rat := -leastOf cs (fun c => -w c) l h

theorem most_is_most {cs : List Nat} {w l h s : Nat → Rat} (hs : Helps cs (fun c => -w c) l h s) :
    rest cs w s ≤ mostOf cs w l h := by
  have k := least_is_least hs
  have e : rest cs (fun c => -w c) s = -rest cs w s := by
    unfold rest
    rw [← lsum_neg]
    refine lsum_congr _ _ cs (fun c _ => ?_)
    show -w c * s c = -(w c * s c)
    grind
  unfold mostOf
  grind

theorem act_is_a_multiple {g : Rat} {a : Nat → Rat} {k : Nat → Int} (x : Nat → Int) :
    ∀ (js : List Nat), (∀ j ∈ js, a j = g * (k j : Rat)) → ∃ K : Int, act js a x = g * (K : Rat)
  | [], _ => by
    have z : ((0 : Int) : Rat) = 0 := rfl
    refine ⟨0, ?_⟩
    show (0 : Rat) = g * ((0 : Int) : Rat)
    rw [z]
    grind
  | j :: js, h => by
    obtain ⟨K, e⟩ := act_is_a_multiple x js (fun i hi => h i (List.mem_cons_of_mem _ hi))
    have e1 := h j (List.mem_cons_self ..)
    have e2 : ((k j * x j + K : Int) : Rat) = (k j : Rat) * (x j : Rat) + (K : Rat) := by
      rw [Rat.intCast_add, Rat.intCast_mul]
    refine ⟨k j * x j + K, ?_⟩
    show a j * (x j : Rat) + act js a x = g * ((k j * x j + K : Int) : Rat)
    rw [e2, e, e1]
    grind

/-- **M6.** `W` is what the rule allows at the two sides.  Where no whole multiple of `g` lies in the window that the sides
and the continuous columns leave, the row has no point, whatever the whole values are. -/
theorem no_multiple_in_the_window_no_point {g W bl bu : Rat} {js cs : List Nat} {a w l h : Nat → Rat} {k : Nat → Int}
    (hk : ∀ j ∈ js, a j = g * (k j : Rat))
    (none : ∀ K : Int, bl - W - mostOf cs w l h ≤ g * (K : Rat) → ¬ g * (K : Rat) ≤ bu + W - leastOf cs w l h) :
    ∀ (x : Nat → Int) (s : Nat → Rat), Helps cs w l h s → Helps cs (fun c => -w c) l h s →
      bl - W ≤ act js a x + rest cs w s → ¬ act js a x + rest cs w s ≤ bu + W := by
  intro x s h1 h2 h3 h4
  obtain ⟨K, e⟩ := act_is_a_multiple x js hk
  have m1 := least_is_least h1
  have m2 := most_is_most h2
  exact none K (by grind) (by grind)

/-- 2x − 2y + s = 1 with s in 0…1/2, whatever x and y are: `ReviewPRE23SearchTwinFindingTests`. -/
theorem the_twin_of_pre23_has_no_point (x y : Int) (s : Rat) (h1 : 0 ≤ s) (h2 : s ≤ 1 / 2) :
    ¬ ((2 * x - 2 * y : Int) : Rat) + s = 1 := by
  intro e
  have z0 : ((0 : Int) : Rat) = 0 := rfl
  have z2 : ((2 : Int) : Rat) = 2 := by first | rfl | decide +kernel | simp
  have p : ((0 : Int) : Rat) < ((2 * x - 2 * y : Int) : Rat) := by rw [z0]; grind
  have q : ((2 * x - 2 * y : Int) : Rat) < ((2 : Int) : Rat) := by rw [z2]; grind
  have p' : (0 : Int) < 2 * x - 2 * y := Rat.intCast_lt_intCast.mp p
  have q' : 2 * x - 2 * y < 2 := Rat.intCast_lt_intCast.mp q
  omega

/-! # M7: the terms of fixed columns in the side -/

/-- **M7.** With the columns `js` at the values `v`, the row and the row without their terms, its side less their sum, have
the same points. -/
theorem terms_taken_into_the_side {js ks cs : List Nat} {a w : Nat → Rat} {v x : Nat → Int} {s : Nat → Rat} {b : Rat}
    (hf : ∀ j ∈ js, x j = v j) :
    act (js ++ ks) a x + rest cs w s ≤ b ↔ act ks a x + rest cs w s ≤ b - act js a v := by
  have e1 : act (js ++ ks) a x = act js a x + act ks a x := lsum_append _ js ks
  have e2 : act js a x = act js a v := by
    unfold act
    refine lsum_congr _ _ js (fun j hj => ?_)
    show a j * (x j : Rat) = a j * (v j : Rat)
    rw [hf j hj]
  rw [e1, e2]
  constructor
  · intro k
    grind
  · intro k
    grind

/-! # M8: a split at a value whose best completion is known -/

/-- **M8.** `z` is at most what every point of the node with the value `p` in column `k` costs.  Then a bound of the two parts
beside `p` that is at most `z` is one of the node: the part at `p` itself may be searched again or not. -/
theorem what_a_split_leaves {Rest : Type} {P : (Nat → Int) → Rest → Prop} {cost : (Nat → Int) → Rest → Rat} {k : Nat}
    {p : Int} {z B : Rat} (hB : B ≤ z) (at_p : ∀ x r, P x r → x k = p → z ≤ cost x r)
    (below : ∀ x r, P x r → x k ≤ p - 1 → B ≤ cost x r) (above : ∀ x r, P x r → p + 1 ≤ x k → B ≤ cost x r) :
    ∀ x r, P x r → B ≤ cost x r := by
  intro x r hx
  rcases (show x k = p ∨ x k ≤ p - 1 ∨ p + 1 ≤ x k by omega) with c | c | c
  · have h1 := at_p x r hx c
    grind
  · exact below x r hx c
  · exact above x r hx c

/-! # Refuted -/

/-- **R1, refuted: what an engine lets the scaled row miss is an account of the point.**  Model 43 of the family,
50000000007·x + 10000000004·y + 90000000003·z − 10000000·s ≤ 420000000019, s in 0…5e-7, at (4, 4, 2): 31 units beyond the
side, the continuous column takes 5 at most, and 31 of the row's largest coefficient is less than 1e-9. -/
theorem the_engines_tolerance_is_no_account_of_whole_values :
    (50000000007 * 4 + 10000000004 * 4 + 90000000003 * 2 : Rat) = 420000000019 + 31 ∧
      (10000000 * (1 / 2000000) : Rat) = 5 ∧ (31 : Rat) < 1 / 1000000000 * 90000000003 ∧
      (420000000050 : Rat) < 9007199254740992 := by
  decide +kernel

/-- **R2, refuted: a point whose every row has a completion has one.**  One integer column at 1 and s in 0…1 under
x + s ≤ 1 and 2x − s ≤ 1. -/
theorem each_row_has_a_completion_and_the_point_has_none :
    (∃ s : Rat, 0 ≤ s ∧ s ≤ 1 ∧ 1 + s ≤ 1) ∧ (∃ s : Rat, 0 ≤ s ∧ s ≤ 1 ∧ 2 - s ≤ 1) ∧
      ¬ ∃ s : Rat, 0 ≤ s ∧ s ≤ 1 ∧ 1 + s ≤ 1 ∧ 2 - s ≤ 1 := by
  refine ⟨⟨0, by decide +kernel⟩, ⟨1, by decide +kernel⟩, ?_⟩
  intro he
  obtain ⟨s, h1, h2, h3, h4⟩ := he
  grind

/-- **R3, refuted: a miss that 1e4 units in the last place of the terms allow is worth nothing.**  Model 68 of the family,
4000000000004·x + 5000000000005·y + 2000000000002·z − s ≤ 26000000000024, s in 0…3, a unit of s costs 0.01: at (2, 2, 4) the
row asks for s ≥ 2.  At s = 0 the miss, 2, is within 1e4·2⁻⁵² of the terms (57), and the point is worth 26 where the best
completion is worth 26 − 0.02. -/
theorem a_miss_that_rounding_is_said_to_explain_is_worth_something :
    (4000000000004 * 2 + 5000000000005 * 2 + 2000000000002 * 4 : Rat) = 26000000000024 + 2 ∧
      (57 : Rat) < 625 / 281474976710656 * 26000000000026 ∧ (26000000000026 : Rat) < 9007199254740992 ∧
      (3 * 2 + 4 * 2 + 3 * 4 : Rat) = 26 ∧ (26 - 1 / 100 * 2 : Rat) = 2598 / 100 := by
  decide +kernel

/-- **R4, refuted: a bound may be read by an absolute tolerance whatever its column does to a row.**  Model 28 of the family,
200000004·x + 600000006·y + 300000005·z − 10000000·s ≤ 3000000043, s in 0…5e-8, at (3, 2, 4): one unit beyond the side.  The
whole range of s gives half a unit; with 1e-7 more on its bound it gives one and a half.  Model 145,
600000004·x + 900000006·y + 600000005·z + 10000000·s ≤ 4200000027, s in 0…1/2, at (1, 4, 0): one unit beyond the side with s at
its bound 0, and s = −1e-7 takes that unit back.  Cut at 0.49 of the step, which is 1, what the bounds give leaves both points
beyond. -/
theorem a_bound_read_by_an_absolute_tolerance_makes_a_unit :
    (200000004 * 3 + 600000006 * 2 + 300000005 * 4 : Rat) = 3000000043 + 1 ∧
      (10000000 * (1 / 20000000) : Rat) = 1 / 2 ∧ (1 : Rat) ≤ 10000000 * (1 / 20000000 + 1 / 10000000) ∧
      (600000004 * 1 + 900000006 * 4 : Rat) = 4200000027 + 1 ∧ (10000000 * (1 / 10000000) : Rat) = 1 ∧
      (1 / 2 + 49 / 100 : Rat) < 1 := by
  decide +kernel

end MixedRows

#print axioms MixedRows.least_is_least
#print axioms MixedRows.no_completion_no_point
#print axioms MixedRows.a_mixed_row_is_a_row_of_its_integer_columns
#print axioms MixedRows.the_reading_without_a_step_is_slow
#print axioms MixedRows.beyond_a_slow_reading_stays_beyond
#print axioms MixedRows.no_point_of_the_box_has_a_completion
#print axioms MixedRows.a_fixed_integer_part_empties_the_box
#print axioms MixedRows.moved_bounds_give
#print axioms MixedRows.less_than_the_miss_completes_nothing
#print axioms MixedRows.most_is_most
#print axioms MixedRows.act_is_a_multiple
#print axioms MixedRows.no_multiple_in_the_window_no_point
#print axioms MixedRows.the_twin_of_pre23_has_no_point
#print axioms MixedRows.terms_taken_into_the_side
#print axioms MixedRows.what_a_split_leaves
#print axioms MixedRows.the_engines_tolerance_is_no_account_of_whole_values
#print axioms MixedRows.each_row_has_a_completion_and_the_point_has_none
#print axioms MixedRows.a_miss_that_rounding_is_said_to_explain_is_worth_something
#print axioms MixedRows.a_bound_read_by_an_absolute_tolerance_makes_a_unit
