/-
  NearestPoint.lean — exact-arithmetic mathematics behind the second search for a point behind an
  unbounded root LP (SPECIFICATION-v0.2.md §9.5; §13.17, item 69, repaired by item 105): the search
  that minimizes how far the integer columns without bounds are from zero, and the rows that a point
  has to be read in before it proves a model unbounded.

  Written by the repair pass of group UNB-01 without a compiler, and compiled by the session with
  Lean 4.36.0 without a warning or an error. In the package: part A is the second run of
  `BranchAndBound.searchForAPoint` (`CompiledLP.withDistanceAsCost`), part B is why the run with
  zero costs has a limit of its own where an integer column has no end, part C is
  `IncumbentRule.canBeRead`. (This paragraph is the session's.)

  Core Lean only (no Mathlib, no import), exact arithmetic over `Nat`, `Int` and `Rat`.

  What is proven here:
  - Part A, the distance as a cost.  The column `d` with `x - d ≤ 0` and `-x - d ≤ 0` is at least
    `|x|` and can be `|x|`; the two rows take no point of the model away and add none.  Where a
    model has a point it has a nearest one.  A part of the search whose bound is above the distance
    of a point in hand holds no nearer point.  In a part whose bound is at most `D` the LP's point has no
    value further from zero than `D`, so no split is made further out than that.
  - Part B, why zero costs do not do: on `2x - 2y + s = 1`, `0 ≤ s ≤ 1/2`, every part `x ≥ k` has a
    point of the relaxation, however large `k` is, and the model has no point.
  - Part C, reading a row.  Where a row's activity is a whole multiple of `g` and is computed within
    `r` of its value with `2r < g`, one multiple is near it, and it is the activity.

  Refuted:
  - with `2r ≥ g` the sum as computed still says which multiple the activity is (`half_a_step_says_nothing`);
  - a sum within the rule's allowance of a side is a point's (`the_point_of_the_finding`: no point has that side).

  Where the claims stop: nothing about doubles but what stands in the hypotheses (that a sum is
  within `r` of its value is assumed), nothing about an LP engine or its tolerances, nothing about how
  many parts a search needs, not that a search takes its parts in the order of their bounds (it dives
  between two of them), nothing about the limits, which are measured, not that the Swift code meets
  the hypotheses.
  That a point and a ray prove a model unbounded, and that costs change no point, is in
  `UnboundedInteger.lean` (`mi_unbounded_of_point_and_ray`, `u3_same_set`, `u3_answer_table`).
-/

namespace NearestPoint

/-! ## Part A: the distance as a cost -/

/-- `|q|`, as in `UnboundedInteger.lean`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs
  split
  · grind
  · grind

/-- The two rows of the extra column say that it is at least the distance from zero. -/
theorem the_extra_column_is_at_least_the_distance (x d : Rat) :
    (x - d ≤ 0 ∧ -x - d ≤ 0) ↔ qabs x ≤ d := by
  unfold qabs
  constructor
  · intro h
    obtain ⟨h1, h2⟩ := h
    split
    · grind
    · grind
  · intro h
    split at h
    · constructor
      · grind
      · grind
    · constructor
      · grind
      · grind

/-- A column with a lower bound of 0 is its own distance, and needs no extra column. -/
theorem a_column_from_zero_is_its_distance (x : Rat) (h : 0 ≤ x) : qabs x = x := by
  unfold qabs
  split
  · grind
  · rfl

/-- The extra columns and their rows take no point of the model away, and add none: whatever the model asks
    of its own columns (`P`), its points are the points of the larger problem without the extra
    columns. So "no point" of the larger problem is "no point" of the model. -/
theorem the_extra_columns_keep_the_points {n : Nat} (P : (Fin n → Rat) → Prop) (x : Fin n → Rat) :
    (∃ d : Fin n → Rat, P x ∧ ∀ j, x j - d j ≤ 0 ∧ -(x j) - d j ≤ 0) ↔ P x := by
  constructor
  · intro h
    obtain ⟨_, hx, _⟩ := h
    exact hx
  · intro hx
    refine ⟨fun j => qabs (x j), hx, fun j => ?_⟩
    exact (the_extra_column_is_at_least_the_distance (x j) (qabs (x j))).mpr (by grind)

/-- Where there is a point there is a nearest one: distances of whole values are whole numbers, and do not
    fall for ever. `d` is the distance, `P` says what a point is. -/
theorem a_nearest_point_exists {α : Type} (P : α → Prop) (d : α → Nat) (h : ∃ x, P x) :
    ∃ x, P x ∧ ∀ y, P y → d x ≤ d y := by
  have key : ∀ n : Nat, ∀ x, P x → d x ≤ n → ∃ z, P z ∧ ∀ y, P y → d z ≤ d y := by
    intro n
    induction n with
    | zero =>
      intro x hx h0
      exact ⟨x, hx, fun y _ => by omega⟩
    | succ n ih =>
      intro x hx hn
      rcases Classical.em (∃ y, P y ∧ d y < d x) with hs | hs
      · obtain ⟨y, hy, hlt⟩ := hs
        exact ih y hy (by omega)
      · refine ⟨x, hx, fun y hy => ?_⟩
        rcases Nat.lt_or_ge (d y) (d x) with hlt | hge
        · exact False.elim (hs ⟨y, hy, hlt⟩)
        · exact hge
  obtain ⟨x, hx⟩ := h
  exact key (d x) x hx (Nat.le_refl (d x))

/-- A part of the search (`inside`) whose bound is above the distance of a point in hand holds no
    point that is as near. -/
theorem a_part_above_the_distance_holds_no_nearer_point {α : Type} (inside : α → Prop) (d : α → Rat)
    (bound D : Rat) (hbound : ∀ y, inside y → bound ≤ d y) (hD : D < bound) :
    ∀ y, inside y → ¬ d y ≤ D := by
  intro y hy hle
  have h := hbound y hy
  grind

/-- The distance of a list of values: the sum of their sizes. -/
def far : List Rat → Rat
  | [] => 0
  | a :: rest => qabs a + far rest

theorem far_nonneg : ∀ xs : List Rat, 0 ≤ far xs := by
  intro xs
  induction xs with
  | nil =>
    show (0 : Rat) ≤ 0
    grind
  | cons a rest ih =>
    have h := qabs_nonneg a
    simp only [far]
    grind

/-- No value is further from zero than the distance of them all. The bound of a part is the least distance that
    the relaxation has there, so in a part whose bound is at most `D` the LP's point has every
    column within `D` of zero, and a split at one of its values is no further out. -/
theorem each_value_is_within_the_distance :
    ∀ (xs : List Rat) (a : Rat), a ∈ xs → qabs a ≤ far xs := by
  intro xs
  induction xs with
  | nil =>
    intro a h
    simp at h
  | cons b rest ih =>
    intro a h
    have hrest := far_nonneg rest
    have hb := qabs_nonneg b
    simp only [far]
    rcases List.mem_cons.mp h with he | ht
    · subst he
      grind
    · have := ih a ht
      grind

theorem no_split_is_further_out (xs : List Rat) (a D : Rat) (h : a ∈ xs) (hD : far xs ≤ D) :
    qabs a ≤ D := by
  have := each_value_is_within_the_distance xs a h
  grind

/-! ## Part B: with zero costs nothing keeps a search near -/

/-- On `2x - 2y + s = 1` with `0 ≤ s ≤ 1/2` every part `x ≥ k` has a point of the relaxation: with all
    costs zero its bound is that of every other part, and no LP closes it. -/
theorem every_part_further_out_has_a_relaxed_point (k : Int) :
    ∃ x y s : Rat, (k : Rat) ≤ x ∧ (k : Rat) ≤ y ∧ 0 ≤ s ∧ s ≤ 1 / 2 ∧ 2 * x - 2 * y + s = 1 := by
  refine ⟨(k : Rat) + 1 / 2, (k : Rat), 0, ?_, ?_, ?_, ?_, ?_⟩
  · grind
  · grind
  · grind
  · grind
  · grind

/-- And the model has no point: twice a whole number is not between 1/2 and 1. With `t = 2s`, the row times
    two: `4x - 4y + t = 2`, `0 ≤ t ≤ 1`; for whole `x`, `y` such a `t` is whole. -/
theorem the_model_has_no_point (x y t : Int) (h0 : 0 ≤ t) (h1 : t ≤ 1) : 4 * x - 4 * y + t ≠ 2 := by
  omega

/-- With the distance as the cost the parts further out are worse: `x ≥ k` has no point nearer than `k`. -/
theorem parts_further_out_cost_more (x y : Int) (k : Nat) (hx : (k : Int) ≤ x) :
    k ≤ x.natAbs + y.natAbs := by
  omega

/-! ## Part C: which multiple a sum as computed stands for

All numbers are whole here, in a unit that is small enough for each of them. -/

/-- Within `r` of a number, with `2r < g`, lies one multiple of `g` at most: where a row's activity is a
    multiple of `g` and the sum as computed is within `r` of it, the multiple nearest to the sum is the
    activity, and the row can be judged without its rounding. -/
theorem one_multiple_is_near {g r s k k' : Int} (hg : 0 < g) (hr : 2 * r < g)
    (h1 : g * k - s ≤ r) (h2 : s - g * k ≤ r) (h3 : g * k' - s ≤ r) (h4 : s - g * k' ≤ r) :
    k = k' := by
  have up : ∀ a b : Int, a < b → g * a + g ≤ g * b := by
    intro a b hab
    have h : g * (a + 1) ≤ g * b := Int.mul_le_mul_of_nonneg_left (by omega) (by omega)
    rw [Int.mul_add, Int.mul_one] at h
    exact h
  rcases Int.lt_trichotomy k k' with h | h | h
  · have hu := up k k' h
    omega
  · exact h
  · have hu := up k' k h
    omega

/-- Refuted: that this holds from half a step on. The sum 0 with `r = g = 1` is as near to 0 as to 1. -/
theorem half_a_step_says_nothing :
    ∃ g r s k k' : Int, 0 < g ∧ g ≤ 2 * r ∧ (g * k - s ≤ r ∧ s - g * k ≤ r) ∧
      (g * k' - s ≤ r ∧ s - g * k' ≤ r) ∧ k ≠ k' :=
  ⟨1, 1, 0, 0, 1, by decide, by decide, by decide, by decide, by decide⟩

/-- A sum that is inside a side by at least what it can be off by is inside it: no step is asked for. -/
theorem well_inside_is_inside {activity sum side r : Rat} (h : activity ≤ sum + r) (hs : sum + r ≤ side) :
    activity ≤ side := by
  grind

/-- The numbers of the finding, in units of 1e-4: a row with the step 0.1 (1000) and the side -1.15 (-11500), and
    terms whose sizes add up to 4.5e14, so that the rule allows its sum 0.5042 (5042) for rounding. The sum as
    computed misses the side by 0.025 (250), which is within that; the rounding is not less than half a
    step, so the sum does not say which multiple the activity is; and no multiple is the side. -/
theorem the_point_of_the_finding :
    ¬ (2 * 5042 < (1000 : Int)) ∧ (250 : Int) ≤ 5042 ∧ ∀ k : Int, 1000 * k ≠ -11500 := by
  refine ⟨by decide, by decide, ?_⟩
  intro k
  omega

end NearestPoint

#print axioms NearestPoint.the_extra_column_is_at_least_the_distance
#print axioms NearestPoint.the_extra_columns_keep_the_points
#print axioms NearestPoint.a_nearest_point_exists
#print axioms NearestPoint.a_part_above_the_distance_holds_no_nearer_point
#print axioms NearestPoint.each_value_is_within_the_distance
#print axioms NearestPoint.no_split_is_further_out
#print axioms NearestPoint.every_part_further_out_has_a_relaxed_point
#print axioms NearestPoint.the_model_has_no_point
#print axioms NearestPoint.parts_further_out_cost_more
#print axioms NearestPoint.one_multiple_is_near
#print axioms NearestPoint.half_a_step_says_nothing
#print axioms NearestPoint.well_inside_is_inside
#print axioms NearestPoint.the_point_of_the_finding
