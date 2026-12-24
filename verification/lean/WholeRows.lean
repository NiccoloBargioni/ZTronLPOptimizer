/-
  WholeRows.lean — what a search may take on a row all of whose columns are integer columns
  (repair of 2026-12-24 of the finding "`.optimal` at a point whole units beyond a side of a row",
  SPECIFICATION-v0.2.md §13.17 item 91).

  The setting.  The columns of a row are integer columns, a point of the search has whole values
  there, and its activity is `act = Σ a_j·x_j`.  The rule for incumbents (`IncumbentRule.admits`)
  lets it pass the side `act ≤ b` when `act ≤ b + s(size)`, `size = Σ |a_j·x_j|`, with an allowance
  `s` that does not fall where the size grows: a tolerance, and for rounding what a sum of terms of
  that size can round by.  Until this repair a leaf's point that the rule refused was taken by the
  checker's rule, which allows `1e-6·|b|`.  Now it is taken on no such row beyond the rule.

  Everything is over `Rat`; there is no floating point.  A lower side `b ≤ act` is the upper side
  `-act ≤ -b` (`act_neg`, `size_neg`), so only upper sides are written.

  Map: theorem → what it backs.
  * W1 `taken_is_in_the_moved_row`: a point that the rule takes on the row is a point of the row with
    its side moved out by the allowance at the largest size the terms have over the box.  Backs
    `IntegerRow.mostAllowed` and `FinalCheck.widened`.
  * W2 `the_bound_of_the_moved_problem_holds`: so a bound of the problem with every such side moved
    out so (and everything else moved out as `WiderRule.lean`, `accepted_iff_in_the_widened`, has it)
    holds for every point that is taken.  Backs `BranchAndBound.nothingBetterPassesTheFinalCheck`
    and `FinalCheck.provesNoAcceptedPoint`.
  * W3 `no_point_of_the_box_is_taken`: where the activity at the corner of a box where it is least is
    beyond the side by more than the allowance at twice the size of its terms there, the rule takes no
    point of the box, whatever bounds the columns have on their far sides (`beyond_stays_beyond`).
    `no_point_of_the_part_is_taken`: the same for the part of the box where one column stands so
    many steps from the corner (`steps_from_the_corner`).
    Back `IntegerRow.refusesEveryPoint` and `TreeSearch.integerRowRefusal`: a leaf closed as empty, a
    column's bounds drawn in.  `the_second_half_covers_the_rounding`: the computed activities, at the
    corner and at the point, may be off by the bound of their sums, and the claim holds of them.
  * W4 `a_fixed_row_has_one_activity`, `a_refused_fixed_row_empties_the_box`: a box in which every
    column of the row has one value has one activity, and where the rule refuses one of its points it
    takes none.  Backs the same where the reduced problem of a presolve is searched.
  * W5 `a_split_at_the_value_splits`: a column whose bounds differ is split at the point's own value
    into two parts that both have a value and have lost one.  That is `Splits` of `BranchSplit.lean`,
    whose `S4_search_ends` bounds the number of nodes by the widths of the columns.  It says nothing of
    a column without a bound on one side: there the splits need not end, and the search counts them
    (`TreeSearch.goesOn(with:)`).
  * W6 `a_whole_sum_is_exact`: with whole terms whose sizes add up to at most 2⁵³ the sum as computed
    is the sum: nothing is allowed for rounding there.
  * W7 `the_units_cover`: elsewhere, with `t ≤ 2²⁵` terms, `(t + 2)` units of 2⁻⁵² of the computed size
    cover what the sum rounds by, and beside it the rounding of the coefficients and of the side, a
    side that was itself computed as such a sum included: no point of the model is refused for
    rounding.
  * W8 `no_multiple_no_point`: where every coefficient is within `e` of its own size of a whole multiple
    of one number `g`, every activity is within `e` times the size of a multiple of `g`
    (`act_near_a_multiple`), and where no multiple of `g` lies between the sides moved out by what the
    rule allows and what the two roundings make, the rule takes no point of the box.  Backs
    `IntegerRow.refusesEveryActivity`: 100x + 100y = 10^8 - 5e-6 has no whole point, and 10^6 near ones.
    `no_whole_number_between`: the code asks that by a floor and a ceiling.
  * W9 `reading_grows`, `reading_grows_slowly`, `a_whole_side_is_not_moved`: how far beyond a side an
    activity may lie and count as on it, `max(f, min(f + r·|A|, cap))`, the formula of
    `CPModel.sideAllowance` (WholeSides.lean).  It grows with the activity, so what W1 moves a side by
    at the largest size of the box covers it (`|A| ≤ size`); by no more than `r` times what the activity
    grows by, so a corner beyond the side by more than it stays so
    (`beyond_the_reading_stays_beyond`, W3 for this allowance); and it is less than one, so a
    whole side of a row of whole numbers is where it was.  Backs `IntegerRow.reading`.
    `a_computed_side_keeps_its_points`: 0.57·10^10 as a double.
  * Refuted claims, on the numbers of the finding.
    R1 `the_checkers_allowance_is_no_account_of_a_whole_point`: at (4, 0, 1) every number is whole and
       the activity is one unit beyond the side; the checker allows 330 units there.
    R2 `the_point_it_lets_through_beats_the_optimum`: that point is worth 35, and no whole point of the
       row is worth more than 32.
    R3 `ten_thousand_units_are_no_rounding`: the old allowance, 1e4 units of 2⁻⁵² of the size, is 7
       units at terms of 3.3e12, where the sum is exact.

  Where the claims stop: exact arithmetic over Rat, nothing about doubles but what stands in the
  hypotheses of W6 (a rounding keeps the whole numbers up to N), W7 and the last claim of W3 ((M) and
  (S) of `FinalCheckAcceptance.lean`; in the last claim of W3 the sizes and the limits are taken as
  exact), nothing about the tolerance within which a node LP reads its rows, nothing about rows with
  a continuous column, whose value an LP solve computed, and not that the Swift code meets the
  hypotheses.  That a whole point misses a side of the model as typed by less
  than HiGHS's 1e-6 and more than the rule's tolerance is no error of the point either; which of the
  two tolerances such a row should have is not decided here.

  Self-contained; core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean WholeRows.lean
-/

namespace WholeRows

/-! # Sums and sizes (`lsum` from IntegerRows.lean, `qabs` from SideRounding.lean) -/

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

/-- One summand is at most the sum of all, where none is negative. -/
theorem one_le_lsum {α : Type} (f : α → Rat) :
    ∀ (xs : List α) (k : α), k ∈ xs → (∀ x ∈ xs, 0 ≤ f x) → f k ≤ lsum xs f
  | [], _, hk, _ => by simp at hk
  | x :: xs, k, hk, h => by
    simp only [lsum]
    have hx := h x (List.mem_cons_self ..)
    have hr : ∀ y ∈ xs, 0 ≤ f y := fun y hy => h y (List.mem_cons_of_mem _ hy)
    rcases List.mem_cons.mp hk with e | e
    · have h0 := lsum_nonneg f xs hr
      rw [e]
      grind
    · have ih := one_le_lsum f xs k e hr
      grind

/-- `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; grind

theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q := by unfold qabs; grind

theorem qabs_le {q b : Rat} (h1 : q ≤ b) (h2 : -q ≤ b) : qabs q ≤ b := by unfold qabs; grind

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; exact if_neg (by grind)

theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · exact if_pos h1
  · rw [if_neg h1]; grind

theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by
  rcases (show 0 ≤ q ∨ q ≤ 0 by grind) with h | h
  · rw [qabs_of_nonneg h, qabs_of_nonpos (show -q ≤ 0 by grind)]; grind
  · rw [qabs_of_nonpos h, qabs_of_nonneg (show 0 ≤ -q by grind)]

theorem qabs_mul (a b : Rat) : qabs (a * b) = qabs a * qabs b := by
  rcases (show 0 ≤ a ∨ a ≤ 0 by grind) with ha | ha <;>
    rcases (show 0 ≤ b ∨ b ≤ 0 by grind) with hb | hb
  · rw [qabs_of_nonneg ha, qabs_of_nonneg hb, qabs_of_nonneg (Rat.mul_nonneg ha hb)]
  · have := Rat.mul_nonneg ha (show 0 ≤ -b by grind)
    rw [qabs_of_nonneg ha, qabs_of_nonpos hb, qabs_of_nonpos (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) hb
    rw [qabs_of_nonpos ha, qabs_of_nonneg hb, qabs_of_nonpos (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -b by grind)
    rw [qabs_of_nonpos ha, qabs_of_nonpos hb, qabs_of_nonneg (by grind)]; grind

/-! # The row, the box, the rule -/

/-- The activity `Σ a_j·x_j` at a point with whole values. -/
def act (js : List Nat) (a : Nat → Rat) (x : Nat → Int) : Rat :=
  lsum js (fun j => a j * (x j : Rat))

/-- The size of its terms, `Σ |a_j·x_j|`. -/
def size (js : List Nat) (a : Nat → Rat) (x : Nat → Int) : Rat :=
  lsum js (fun j => qabs (a j * (x j : Rat)))

/-- A box of whole values. -/
def In (lo hi x : Nat → Int) : Prop := ∀ j, lo j ≤ x j ∧ x j ≤ hi j

/-- All that is used of the rule's allowance: it does not fall where the size grows. -/
def Grows (s : Rat → Rat) : Prop := ∀ p q, p ≤ q → s p ≤ s q

/-- The rule for incumbents lets the point pass the upper side `b`. -/
def Takes (s : Rat → Rat) (js : List Nat) (a : Nat → Rat) (b : Rat) (x : Nat → Int) : Prop :=
  act js a x ≤ b + s (size js a x)

/-- The allowance as the code has it: the tolerance `f`, for rounding nothing below the size `N` (2⁵³, the
row whole) and `r` times the size from there on.  A row that is not whole has `N = 0`. -/
def allowance (f r N M : Rat) : Rat := if M < N then f else f + r * M

theorem allowance_grows {f r N : Rat} (hr : 0 ≤ r) (hN : 0 ≤ N) : Grows (allowance f r N) := by
  intro p q h
  have h1 := Rat.mul_nonneg hr (show 0 ≤ q - p by grind)
  unfold allowance
  by_cases d : 0 ≤ q
  · have h2 := Rat.mul_nonneg hr d
    grind
  · grind

/-- A lower side is the upper side of the row times −1. -/
theorem act_neg (js : List Nat) (a : Nat → Rat) (x : Nat → Int) :
    act js (fun j => -a j) x = -act js a x := by
  unfold act
  rw [← lsum_neg]
  refine lsum_congr _ _ js (fun j _ => ?_)
  show -a j * (x j : Rat) = -(a j * (x j : Rat))
  grind

theorem size_neg (js : List Nat) (a : Nat → Rat) (x : Nat → Int) :
    size js (fun j => -a j) x = size js a x := by
  unfold size
  refine lsum_congr _ _ js (fun j _ => ?_)
  show qabs (-a j * (x j : Rat)) = qabs (a j * (x j : Rat))
  rw [show -a j * (x j : Rat) = -(a j * (x j : Rat)) by grind, qabs_neg]

/-! # W1, W2: what is taken is a point of the problem with the sides moved out -/

/-- The larger of the sizes of two bounds. -/
def far (l h : Rat) : Rat := if qabs l ≤ qabs h then qabs h else qabs l

theorem far_covers {l h x : Rat} (h1 : l ≤ x) (h2 : x ≤ h) : qabs x ≤ far l h := by
  have p := le_qabs l
  have q := le_qabs h
  unfold far
  exact qabs_le (by grind) (by grind)

/-- The largest size the terms of the row have over the box. -/
def most (js : List Nat) (a : Nat → Rat) (lo hi : Nat → Int) : Rat :=
  lsum js (fun j => qabs (a j) * far (lo j : Rat) (hi j : Rat))

theorem size_le_most (js : List Nat) (a : Nat → Rat) {lo hi x : Nat → Int} (hx : In lo hi x) :
    size js a x ≤ most js a lo hi := by
  unfold size most
  refine lsum_le _ _ js (fun j _ => ?_)
  show qabs (a j * (x j : Rat)) ≤ qabs (a j) * far (lo j : Rat) (hi j : Rat)
  have h1 : (lo j : Rat) ≤ (x j : Rat) := Rat.intCast_le_intCast.mpr (hx j).1
  have h2 : (x j : Rat) ≤ (hi j : Rat) := Rat.intCast_le_intCast.mpr (hx j).2
  rw [qabs_mul]
  exact Rat.mul_le_mul_of_nonneg_left (far_covers h1 h2) (qabs_nonneg _)

/-- **W1.** What the rule takes on the row is a point of the row with its side moved out by the allowance
at the largest size of the terms over the box. -/
theorem taken_is_in_the_moved_row {s : Rat → Rat} (hs : Grows s) {js : List Nat} {a : Nat → Rat}
    {b : Rat} {lo hi x : Nat → Int} (hx : In lo hi x) (h : Takes s js a b x) :
    act js a x ≤ b + s (most js a lo hi) := by
  have h1 := hs _ _ (size_le_most js a hx)
  unfold Takes at h
  grind

/-- **W2.** The points are pairs of whole values `x` and the rest `r`.  A point is taken where the rule
passes it on every row of whole-valued columns and `other` holds, everything else it is judged by;
`moved` is `other` with its sides moved out.  Where no point of the box that holds the moved rows and
`moved` costs less than `O - e`, no point that is taken does. -/
theorem the_bound_of_the_moved_problem_holds {Row Rest : Type} (js : Row → List Nat)
    (a : Row → Nat → Rat) (b : Row → Rat) (s : Row → Rat → Rat) (hs : ∀ i, Grows (s i))
    (lo hi : Nat → Int) (other moved : (Nat → Int) → Rest → Prop)
    (hm : ∀ x r, other x r → moved x r) (cost : (Nat → Int) → Rest → Rat) (O e : Rat)
    (empty : ∀ x r, In lo hi x → (∀ i, act (js i) (a i) x ≤ b i + s i (most (js i) (a i) lo hi)) →
      moved x r → ¬ cost x r < O - e) :
    ∀ x r, In lo hi x → (∀ i, Takes (s i) (js i) (a i) (b i) x) → other x r → O - e ≤ cost x r := by
  intro x r hx ht ho
  have h := empty x r hx (fun i => taken_is_in_the_moved_row (hs i) hx (ht i)) (hm x r ho)
  grind

/-! # W3: a box beyond the side -/

/-- `A` and `M` are the activity and the size of the terms at one place, `A'` and `M'` at another, where
the activity is larger by `D` and the size by no more than that.  Where the first is beyond the side by
more than the allowance at twice its size, the second is beyond it by more than its own. -/
theorem beyond_stays_beyond {f r N A M A' M' D b : Rat} (hr : 0 ≤ r) (hr' : r ≤ 1 / 2) (hM : 0 ≤ M)
    (hD : 0 ≤ D) (hA : A + D ≤ A') (hM' : M' ≤ M + D) (h : b + allowance f r N (2 * M) < A) :
    b + allowance f r N M' < A' := by
  have p1 := Rat.mul_nonneg hr hM
  have p2 := Rat.mul_nonneg hr hD
  have p3 := Rat.mul_nonneg hr (show 0 ≤ M + D - M' by grind)
  have p4 := Rat.mul_nonneg (show 0 ≤ 1 - 2 * r by grind) hD
  unfold allowance at h ⊢
  by_cases c1 : M' < N
  · rw [if_pos c1]
    by_cases c2 : 2 * M < N
    · rw [if_pos c2] at h
      grind
    · rw [if_neg c2] at h
      grind
  · rw [if_neg c1]
    by_cases c2 : 2 * M < N
    · rw [if_pos c2] at h
      have p5 := Rat.mul_nonneg hr (show 0 ≤ D - M by grind)
      grind
    · rw [if_neg c2] at h
      grind

/-- The same of the activities as computed.  `A1` is the first as computed, `A2` the second, each off by
at most `g` times the size of its terms, and `r`, the units allowed, is at least twice `g` (`(2·t + 4)·u`
against `γ_t`, W7). -/
theorem the_second_half_covers_the_rounding {f r g A M A' M' D A1 A2 b : Rat} (hg : 0 ≤ g)
    (hr : 2 * g ≤ r) (hr' : r + g ≤ 1) (hM : 0 ≤ M) (hD : 0 ≤ D) (hA : A + D ≤ A') (hM' : M' ≤ M + D)
    (h1 : A1 ≤ A + g * M) (h2 : A' - g * M' ≤ A2) (h : b + (f + r * (2 * M)) < A1) :
    b + (f + r * M') < A2 := by
  have p1 := Rat.mul_nonneg (show 0 ≤ r - 2 * g by grind) hM
  have p2 := Rat.mul_nonneg (show 0 ≤ 1 - (r + g) by grind) hD
  have p3 := Rat.mul_nonneg (show 0 ≤ r + g by grind) (show 0 ≤ M + D - M' by grind)
  grind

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
  · have e : corner a lo hi j = lo j := by unfold corner; exact if_pos c
    have p := Rat.mul_nonneg c (show 0 ≤ (x j : Rat) - (lo j : Rat) by grind)
    rw [e]
    grind
  · have e : corner a lo hi j = hi j := by unfold corner; exact if_neg c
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

theorem corner_is_least (js : List Nat) (a : Nat → Rat) {lo hi x : Nat → Int} (hx : In lo hi x) :
    act js a (corner a lo hi) ≤ act js a x := by
  have h1 := act_from_the_corner js a lo hi x
  have h2 := lsum_nonneg (more a lo hi x) js (fun j _ => more_nonneg a hx j)
  grind

/-- **W3, the part of a box where one column stands away from the corner.**  `S` is by how much the
column's term is larger there at least; `S = 0` is the whole box. -/
theorem no_point_of_the_part_is_taken {f r N b S : Rat} (hr : 0 ≤ r) (hr' : r ≤ 1 / 2) {js : List Nat}
    {a : Nat → Rat} {lo hi : Nat → Int} (hS : 0 ≤ S)
    (h : b + allowance f r N (2 * (size js a (corner a lo hi) + S)) < act js a (corner a lo hi) + S) :
    ∀ x, In lo hi x → S ≤ lsum js (more a lo hi x) → ¬ Takes (allowance f r N) js a b x := by
  intro x hx hs ht
  have hM := size_nonneg js a (corner a lo hi)
  have hA := act_from_the_corner js a lo hi x
  have hZ := size_from_the_corner js a hx
  have k := beyond_stays_beyond (D := lsum js (more a lo hi x) - S) (A' := act js a x) (M' := size js a x)
    hr hr' (show 0 ≤ size js a (corner a lo hi) + S by grind) (by grind) (by grind) (by grind) h
  unfold Takes at ht
  grind

/-- **W3.** Where the activity at the corner is beyond the side by more than the allowance at twice the size
of the terms there, the rule takes no point of the box. -/
theorem no_point_of_the_box_is_taken {f r N b : Rat} (hr : 0 ≤ r) (hr' : r ≤ 1 / 2) {js : List Nat}
    {a : Nat → Rat} {lo hi : Nat → Int}
    (h : b + allowance f r N (2 * size js a (corner a lo hi)) < act js a (corner a lo hi)) :
    ∀ x, In lo hi x → ¬ Takes (allowance f r N) js a b x := by
  intro x hx ht
  have hM := size_nonneg js a (corner a lo hi)
  have hD := lsum_nonneg (more a lo hi x) js (fun j _ => more_nonneg a hx j)
  have hA := act_from_the_corner js a lo hi x
  have hZ := size_from_the_corner js a hx
  have k := beyond_stays_beyond (D := lsum js (more a lo hi x)) (A' := act js a x) (M' := size js a x)
    hr hr' hM hD (by grind) (by grind) h
  unfold Takes at ht
  grind

/-- A column `k` of the row that stands `d` steps from the corner or further has a term larger by `|a_k|·d`
at least, and so has the row: the `S` of the claim above. -/
theorem steps_from_the_corner {js : List Nat} {a : Nat → Rat} {lo hi x : Nat → Int} {k : Nat} {d : Rat}
    (hk : k ∈ js) (hx : In lo hi x) (h1 : 0 ≤ a k → (lo k : Rat) + d ≤ (x k : Rat))
    (h2 : ¬ 0 ≤ a k → (x k : Rat) ≤ (hi k : Rat) - d) : qabs (a k) * d ≤ lsum js (more a lo hi x) := by
  have own : qabs (a k) * d ≤ more a lo hi x k := by
    unfold more
    by_cases c : 0 ≤ a k
    · have e : corner a lo hi k = lo k := by unfold corner; exact if_pos c
      have h3 := h1 c
      have p := Rat.mul_nonneg c (show 0 ≤ (x k : Rat) - ((lo k : Rat) + d) by grind)
      rw [e, qabs_of_nonneg c]
      grind
    · have e : corner a lo hi k = hi k := by unfold corner; exact if_neg c
      have h3 := h2 c
      have p := Rat.mul_nonneg (show 0 ≤ -a k by grind) (show 0 ≤ (hi k : Rat) - d - (x k : Rat) by grind)
      rw [e, qabs_of_nonpos (show a k ≤ 0 by grind)]
      grind
  have all := one_le_lsum (more a lo hi x) js k hk (fun j _ => more_nonneg a hx j)
  grind

/-! # W4: a row whose columns are all fixed -/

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

/-- **W4.** Where the rule refuses one point of such a box it takes none: the leaf is empty. -/
theorem a_refused_fixed_row_empties_the_box {s : Rat → Rat} {js : List Nat} {a : Nat → Rat} {b : Rat}
    {lo hi p : Nat → Int} (hf : ∀ j ∈ js, lo j = hi j) (hp : In lo hi p) (h : ¬ Takes s js a b p) :
    ∀ x, In lo hi x → ¬ Takes s js a b x := by
  intro x hx ht
  have ⟨h1, h2⟩ := a_fixed_row_has_one_activity a hf hx hp
  apply h
  unfold Takes at *
  rw [← h1, ← h2]
  exact ht

/-! # W5: a split at the point's value -/

/-- **W5.** The column has the bounds `l < h` and the point the value `p` between them.  `x ≤ p` and
`x ≥ p + 1` where a value lies above `p`, `x ≤ p - 1` and `x ≥ p` where none does: both parts have a value,
and both have fewer values than the column. -/
theorem a_split_at_the_value_splits {l h p : Int} (h1 : l ≤ p) (h2 : p ≤ h) (h3 : l < h) :
    (p < h → l ≤ p ∧ p + 1 ≤ h ∧ p - l < h - l ∧ h - (p + 1) < h - l) ∧
      (¬ p < h → l ≤ p - 1 ∧ p ≤ h ∧ (p - 1) - l < h - l ∧ h - p < h - l) := by
  refine ⟨fun c => ⟨h1, ?_, ?_, ?_⟩, fun c => ⟨?_, h2, ?_, ?_⟩⟩ <;> omega

/-! # W6, W7: what the sum rounds by -/

/-- The sum as the rule computes it: the exact terms `t.1` one after the other, each product and each
addition rounded by `fl`.  `t.2` bounds the size of the term. -/
def run (fl : Rat → Rat) : List (Int × Int) → Rat → Rat
  | [], acc => acc
  | t :: ts, acc => run fl ts (fl (acc + fl (t.1 : Rat)))

def value : List (Int × Int) → Int
  | [] => 0
  | t :: ts => t.1 + value ts

def total : List (Int × Int) → Int
  | [] => 0
  | t :: ts => t.2 + total ts

theorem total_nonneg : ∀ (ts : List (Int × Int)), (∀ t ∈ ts, -t.2 ≤ t.1 ∧ t.1 ≤ t.2) → 0 ≤ total ts
  | [], _ => by simp [total]
  | t :: ts, h => by
    have h1 := h t (List.mem_cons_self ..)
    have h2 := total_nonneg ts (fun r hr => h r (List.mem_cons_of_mem _ hr))
    have e : total (t :: ts) = t.2 + total ts := rfl
    omega

/-- **W6.** A rounding that keeps the whole numbers of a size up to `N` (2⁵³ for doubles) keeps the sum of
whole terms whose sizes add up to at most `N`: every partial sum is such a number. -/
theorem a_whole_sum_is_exact (fl : Rat → Rat) (N : Int)
    (hfl : ∀ n : Int, -N ≤ n → n ≤ N → fl (n : Rat) = (n : Rat)) :
    ∀ (ts : List (Int × Int)) (acc m : Int), (∀ t ∈ ts, -t.2 ≤ t.1 ∧ t.1 ≤ t.2) → -m ≤ acc → acc ≤ m →
      m + total ts ≤ N → run fl ts (acc : Rat) = ((acc + value ts : Int) : Rat)
  | [], acc, m, _, _, _, _ => by simp [run, value]
  | t :: ts, acc, m, h, h1, h2, h3 => by
    have ht := h t (List.mem_cons_self ..)
    have hr : ∀ r ∈ ts, -r.2 ≤ r.1 ∧ r.1 ≤ r.2 := fun r hr => h r (List.mem_cons_of_mem _ hr)
    have h0 := total_nonneg ts hr
    have h4 : m + (t.2 + total ts) ≤ N := h3
    have e1 : fl (t.1 : Rat) = (t.1 : Rat) := hfl t.1 (by omega) (by omega)
    have e2 : fl ((acc : Rat) + (t.1 : Rat)) = ((acc + t.1 : Int) : Rat) := by
      rw [← Rat.intCast_add]
      exact hfl (acc + t.1) (by omega) (by omega)
    have ih := a_whole_sum_is_exact fl N hfl ts (acc + t.1) (m + t.2) hr (by omega) (by omega) (by omega)
    show run fl ts (fl ((acc : Rat) + fl (t.1 : Rat))) = ((acc + (t.1 + value ts) : Int) : Rat)
    rw [e1, e2, ih, Int.add_assoc]

/-- The unit of rounding of a double, `u = 2⁻⁵³`. -/
def u : Rat := 1 / 9007199254740992

/-- `γ = x/(1 - x)` is at most `2·x` where `x` is at most one half (as in FinalCheckAcceptance.lean). -/
theorem gamma_le (x g : Rat) (hx : 0 ≤ x) (hx' : x ≤ 1 / 2) (hg : g * (1 - x) = x) :
    0 ≤ g ∧ g ≤ 2 * x := by
  have hg0 : 0 ≤ g := by
    by_cases h : 0 ≤ g
    · exact h
    · have h1 : 0 ≤ (-g) * ((1 - x) - 1 / 2) := Rat.mul_nonneg (by grind) (by grind)
      grind
  have h2 : 0 ≤ g * (1 / 2 - x) := Rat.mul_nonneg hg0 (by grind)
  grind

/-- **W7.** A row of `t` entries, `x = t·u ≤ 2⁻²⁸` (`t ≤ 2²⁵`).  `A` is the exact activity of the stored
numbers at the point, `M` the exact size of its terms, `A'` and `M'` the two as computed, off by at most
`γ_t ≤ g` times `M` ((S) of FinalCheckAcceptance.lean).  The point meets the side `b` up to what the
numbers themselves were rounded by: `g·M` for a side that is itself such a computed sum, `2·u·M` for
coefficients and a side as typed (`SideRounding.lean`, `typed_point_is_near`).  Then the computed test
with `(t + 2)` units of `2·u` of the computed size, that product rounded too, does not refuse it. -/
theorem the_units_cover (x g A M A' M' b limit : Rat)
    (hx : u ≤ x) (hx' : x ≤ 1 / 268435456) (hg : g * (1 - x) = x) (hM : 0 ≤ M)
    (hside : A ≤ b + (g + 2 * u) * M) (hA : A' ≤ A + g * M) (hM' : (1 - g) * M ≤ M')
    (hlimit : (2 * x + 4 * u) * M' * (1 - 2 * u) ≤ limit) : A' ≤ b + limit := by
  have x0 : 0 ≤ x := by unfold u at hx; grind
  have ⟨g0, g1⟩ := gamma_le x g x0 (by grind) hg
  have xx : x * x ≤ 1 / 72057594037927936 := by
    have a : 0 ≤ x * (1 / 268435456 - x) := Rat.mul_nonneg x0 (by grind)
    grind
  have xg : x * g ≤ 2 / 72057594037927936 := by
    have a : 0 ≤ x * (2 * x - g) := Rat.mul_nonneg x0 (by grind)
    grind
  have gx : g = x + x * g := by grind
  have low : (2 * x + 4 * u) * ((1 - g) * M) * (1 - 2 * u) ≤ limit := by
    have a : 0 ≤ (2 * x + 4 * u) * (1 - 2 * u) * (M' - (1 - g) * M) :=
      Rat.mul_nonneg (Rat.mul_nonneg (by unfold u; grind) (by unfold u; grind)) (by grind)
    grind
  have coef : 2 * g + 2 * u ≤ (2 * x + 4 * u) * (1 - g) * (1 - 2 * u) := by
    unfold u at *
    grind
  have fin : 0 ≤ ((2 * x + 4 * u) * (1 - g) * (1 - 2 * u) - (2 * g + 2 * u)) * M :=
    Rat.mul_nonneg (by grind) hM
  grind

/-! # Refuted -/

/-- **R1, refuted: the checker's allowance stands for an error the point carries.**  The row of the finding,
70000005·x + 80000002·y + 50000005·z ≤ 330000024, at (4, 0, 1): every term and every partial sum is a whole
number below 2⁵³, so the activity is known exactly, 330000025.  It is one unit beyond the side; the rule's
tolerance of 1e-7 refuses it, and `1e-6·|side|` is 330 units. -/
theorem the_checkers_allowance_is_no_account_of_a_whole_point :
    (70000005 * 4 + 80000002 * 0 + 50000005 * 1 : Rat) = 330000025 ∧ (330000025 : Rat) < 9007199254740992 ∧
      ¬ (330000025 : Rat) ≤ 330000024 + 1 / 10000000 ∧
      (330000025 : Rat) ≤ 330000024 + 1 / 1000000 * 330000024 ∧ (330 : Rat) ≤ 1 / 1000000 * 330000024 := by
  decide +kernel

/-- **R2, refuted: a point the checker accepts is as good as a point of the model.**  Over 0…4 no whole point
that holds the row is worth more than 32 under 8·x + 2·y + 3·z, (4, 0, 0) is worth 32, and the point of R1 is
worth 35: "optimal 35". -/
theorem the_point_it_lets_through_beats_the_optimum :
    (∀ x y z : Fin 5, 70000005 * x.val + 80000002 * y.val + 50000005 * z.val ≤ 330000024 →
      8 * x.val + 2 * y.val + 3 * z.val ≤ 32) ∧
      70000005 * 4 + 80000002 * 0 + 50000005 * 0 ≤ 330000024 ∧ 8 * 4 + 2 * 0 + 3 * 0 = 32 ∧
      8 * 4 + 2 * 0 + 3 * 1 = 35 := by
  decide +kernel

/-- **R3, refuted: ten thousand units in the last place are what a sum rounds by.**  The row of the finding with
coefficients of 1e11 to 1e12 at (4, 0, 1): the activity is 3300000000025, whole and below 2⁵³, one unit
beyond the side, and `1e4·2⁻⁵²` of the terms is more than 7 units.  (`WholeSides.lean`,
`the_letter_of_the_rule_moves_whole_sides`, says the same of a side of 1e12.) -/
theorem ten_thousand_units_are_no_rounding :
    (700000000005 * 4 + 800000000002 * 0 + 500000000005 * 1 : Rat) = 3300000000025 ∧
      (3300000000025 : Rat) < 9007199254740992 ∧ ¬ (3300000000025 : Rat) ≤ 3300000000024 + 1 / 10000000 ∧
      (7 : Rat) < 625 / 281474976710656 * 3300000000025 := by
  decide +kernel

/-! # W8: a row whose coefficients are whole multiples of one number -/

/-- The activity is as near to a whole multiple of `g` as the coefficients are, each by its own size. -/
theorem act_near_a_multiple {g e : Rat} {a : Nat → Rat} {k : Nat → Int} (x : Nat → Int) :
    ∀ (js : List Nat), (∀ j ∈ js, qabs (a j - g * (k j : Rat)) ≤ e * qabs (a j)) →
      ∃ K : Int, act js a x ≤ g * (K : Rat) + e * size js a x ∧
        g * (K : Rat) - e * size js a x ≤ act js a x
  | [], _ => by
    have z : ((0 : Int) : Rat) = 0 := rfl
    refine ⟨0, ?_, ?_⟩
    · show (0 : Rat) ≤ g * ((0 : Int) : Rat) + e * 0
      rw [z]; grind
    · show g * ((0 : Int) : Rat) - e * 0 ≤ (0 : Rat)
      rw [z]; grind
  | j :: js, h => by
    obtain ⟨K, h1, h2⟩ := act_near_a_multiple x js (fun i hi => h i (List.mem_cons_of_mem _ hi))
    have h3 := Rat.mul_le_mul_of_nonneg_right (h j (List.mem_cons_self ..)) (qabs_nonneg (x j : Rat))
    have h4 : qabs ((a j - g * (k j : Rat)) * (x j : Rat)) ≤ e * qabs (a j * (x j : Rat)) := by
      rw [qabs_mul (a j - g * (k j : Rat)), qabs_mul (a j)]
      grind
    have h5 := le_qabs ((a j - g * (k j : Rat)) * (x j : Rat))
    have h6 : ((k j * x j + K : Int) : Rat) = (k j : Rat) * (x j : Rat) + (K : Rat) := by
      rw [Rat.intCast_add, Rat.intCast_mul]
    refine ⟨k j * x j + K, ?_, ?_⟩
    · show a j * (x j : Rat) + act js a x ≤
        g * ((k j * x j + K : Int) : Rat) + e * (qabs (a j * (x j : Rat)) + size js a x)
      rw [h6]; grind
    · show g * ((k j * x j + K : Int) : Rat) - e * (qabs (a j * (x j : Rat)) + size js a x) ≤
        a j * (x j : Rat) + act js a x
      rw [h6]; grind

/-- **W8.** `A` is the activity as computed, off by `r` times the size of its terms at most, `S` the largest
size over the box, `bl` and `bu` are the sides.  Where no whole multiple of `g` lies between the sides
moved out by `W`, the rule takes no point of the box. -/
theorem no_multiple_no_point {g e r W S bl bu : Rat} {s : Rat → Rat} (hs : Grows s) (he : 0 ≤ e)
    (hr : 0 ≤ r) {js : List Nat} {a : Nat → Rat} {k : Nat → Int}
    (h : ∀ j ∈ js, qabs (a j - g * (k j : Rat)) ≤ e * qabs (a j)) (hW : s S + r * S + e * S ≤ W)
    (none : ∀ K : Int, bl - W ≤ g * (K : Rat) → ¬ g * (K : Rat) ≤ bu + W) :
    ∀ (x : Nat → Int) (A : Rat), size js a x ≤ S → qabs (A - act js a x) ≤ r * size js a x →
      bl - s (size js a x) ≤ A → ¬ A ≤ bu + s (size js a x) := by
  intro x A hS hA h1 h2
  obtain ⟨K, k1, k2⟩ := act_near_a_multiple x js h
  have p := le_qabs (A - act js a x)
  have q1 := hs _ _ hS
  have q2 := Rat.mul_le_mul_of_nonneg_left hS hr
  have q3 := Rat.mul_le_mul_of_nonneg_left hS he
  exact none K (by grind) (by grind)

/-- How the code asks for it: `n` is a whole number below which no other lies from `q` on, and `p` lies
below `n`: there is none from `q` to `p`. -/
theorem no_whole_number_between {p q : Rat} {n : Int} (hq : ∀ K : Int, q ≤ (K : Rat) → n ≤ K)
    (hp : p < (n : Rat)) : ∀ K : Int, q ≤ (K : Rat) → ¬ (K : Rat) ≤ p := by
  intro K h1 h2
  have h3 : (n : Rat) ≤ (K : Rat) := Rat.intCast_le_intCast.mpr (hq K h1)
  grind

/-! # W9: how a side is read -/

/-- How far beyond a side the activity `a` may lie and count as on it: `f` is the absolute part, `r` ten
thousand units of 2⁻⁵², `cap` the most, 10⁻⁶ of a unit of the row.  `max(f, min(f + r·|a|, cap))`. -/
def reading (f r cap a : Rat) : Rat :=
  if cap ≤ f then f else if f + r * qabs a ≤ cap then f + r * qabs a else cap

theorem reading_grows {f r cap a b : Rat} (hr : 0 ≤ r) (h : qabs a ≤ qabs b) :
    reading f r cap a ≤ reading f r cap b := by
  have p := Rat.mul_nonneg hr (show 0 ≤ qabs b - qabs a by grind)
  unfold reading
  grind

theorem reading_grows_slowly {f r cap a b : Rat} (hr : 0 ≤ r) (h : qabs a ≤ qabs b) :
    reading f r cap b ≤ reading f r cap a + r * (qabs b - qabs a) := by
  have p := Rat.mul_nonneg hr (show 0 ≤ qabs b - qabs a by grind)
  unfold reading
  grind

/-- W3 for this allowance: `A` and `M` are the activity and the size at the corner, `A'` and `M'` at a point
of the box, `u` the units that the sum may round by. -/
theorem beyond_the_reading_stays_beyond {f r cap u b A M A' M' D : Rat} (hr : 0 ≤ r) (hu : 0 ≤ u)
    (hru : r + u ≤ 1) (hM : 0 ≤ M) (hD : 0 ≤ D) (hA : A' = A + D) (hM' : M' ≤ M + D)
    (h : b + (reading f r cap A + u * (2 * M)) < A) : b + (reading f r cap A' + u * M') < A' := by
  have q : qabs A' ≤ qabs A + D := by unfold qabs; grind
  have h1 : reading f r cap A' ≤ reading f r cap A + r * D := by
    by_cases c : qabs A ≤ qabs A'
    · have h2 := reading_grows_slowly (f := f) (cap := cap) hr c
      have p := Rat.mul_nonneg hr (show 0 ≤ qabs A + D - qabs A' by grind)
      grind
    · have h2 := reading_grows (f := f) (cap := cap) hr (show qabs A' ≤ qabs A by grind)
      have p := Rat.mul_nonneg hr hD
      grind
  have p1 := Rat.mul_nonneg hu (show 0 ≤ M + D - M' by grind)
  have p2 := Rat.mul_nonneg hu hM
  have p3 := Rat.mul_nonneg (show 0 ≤ 1 - (r + u) by grind) hD
  grind

/-- A whole activity within the reading of a whole side is within the side. -/
theorem a_whole_side_is_not_moved {f r cap a : Rat} {A S : Int} (hf : f < 1) (hc : cap < 1)
    (h : (A : Rat) ≤ (S : Rat) + reading f r cap a) : A ≤ S := by
  have h1 : reading f r cap a < 1 := by unfold reading; grind
  have h2 : (A : Rat) < (S : Rat) + 1 := by grind
  have h3 : (A : Rat) < ((S + 1 : Int) : Rat) := by rw [Rat.intCast_add]; exact h2
  have h4 : A < S + 1 := Rat.intCast_lt_intCast.mp h3
  omega

/-- 0.57 · 10¹⁰ as doubles multiply is 2⁻²⁰ less than 5.7 · 10⁹.  The reading takes the activity 5.7 · 10⁹ of the points
with x + y = 5700 under 10⁶·x + 10⁶·y, and the absolute part alone does not. -/
theorem a_computed_side_keeps_its_points :
    (5700000000 : Rat) ≤ 5700000000 - 1 / 1048576 +
        reading (1 / 10000000) (625 / 281474976710656) (1 / 1000000) 5700000000 ∧
      ¬ (5700000000 : Rat) ≤ 5700000000 - 1 / 1048576 + 1 / 10000000 := by
  decide +kernel

end WholeRows

#print axioms WholeRows.reading_grows
#print axioms WholeRows.reading_grows_slowly
#print axioms WholeRows.beyond_the_reading_stays_beyond
#print axioms WholeRows.a_whole_side_is_not_moved
#print axioms WholeRows.a_computed_side_keeps_its_points
#print axioms WholeRows.allowance_grows
#print axioms WholeRows.act_neg
#print axioms WholeRows.size_neg
#print axioms WholeRows.taken_is_in_the_moved_row
#print axioms WholeRows.the_bound_of_the_moved_problem_holds
#print axioms WholeRows.beyond_stays_beyond
#print axioms WholeRows.the_second_half_covers_the_rounding
#print axioms WholeRows.corner_is_least
#print axioms WholeRows.no_point_of_the_part_is_taken
#print axioms WholeRows.no_point_of_the_box_is_taken
#print axioms WholeRows.steps_from_the_corner
#print axioms WholeRows.a_fixed_row_has_one_activity
#print axioms WholeRows.a_refused_fixed_row_empties_the_box
#print axioms WholeRows.a_split_at_the_value_splits
#print axioms WholeRows.a_whole_sum_is_exact
#print axioms WholeRows.the_units_cover
#print axioms WholeRows.act_near_a_multiple
#print axioms WholeRows.no_multiple_no_point
#print axioms WholeRows.no_whole_number_between
#print axioms WholeRows.the_checkers_allowance_is_no_account_of_a_whole_point
#print axioms WholeRows.the_point_it_lets_through_beats_the_optimum
#print axioms WholeRows.ten_thousand_units_are_no_rounding
