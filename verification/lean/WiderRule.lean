/-
  WiderRule.lean — exact-arithmetic mathematics behind
  `BranchAndBound.nothingBetterPassesTheFinalCheck` (specification v0.2 §4.4, §13.4; the repair of
  2026-12-23 of the finding "optimal on a leaf point that only the checker's rule admits").

  Two rules judge a point.  The narrow one asks that every value meets its sides (up to a tolerance
  that does not grow with the side); the wide one, that of the final check and of the independent
  checker, lets a value miss a side `b` by `t·max(1, |b|)`, `t = 1e-6`.  A search closes a node whose
  sides leave no point and cuts one off by a bound of its sides: what it proves is of the points of the
  narrow rule.  Here is what that says of an incumbent of the wide rule (nothing), and what a second
  search has to be about so that it does.

  Everything is over `Rat`; there is no floating point.  A condition of the problem is a value
  (a column, or the activity of a row) with a lower and an upper side, each of them missing or not; the
  points are of any type, with one value for every condition and one cost.

  Map: theorem → what it backs.
  * W1 `accepted_iff_in_the_widened`: the wide rule accepts a value exactly where the value meets the
    sides moved outward by what the rule lets it miss.  Backs `FinalCheck.widened`.
  * W2 `wider_sides_keep`: sides that lie still further out keep every such value: a side of the
    widened problem that is rounded, or read within a tolerance, only has to err outward.
  * W3 `nothing_better_than_the_answer`: where no point of the widened problem costs less than `O - s`,
    no point of the wide rule does: an answer worth `O` is within `s` of all of them.  Backs the word
    "optimal" after a second search that ran empty.
  * W4 `a_better_point_is_a_proof_against`: where that search finds a point of the wide rule that
    costs less than `O - s`, the answer worth `O` is not within `s` of the best of its rule.
  * Refuted claims, on one model: min 10·y, 1e9·x + 250·y ≥ 1e9 + 500, 0 ≤ x ≤ 1, y in {0, 1, 2}.
    R1 `the_optimum_as_written_bounds_no_accepted_point`: the optimum as written is 20 (y = 2), and
       the wide rule accepts a point worth 0.
    R2 `an_empty_leaf_holds_an_accepted_point`: the leaf y = 0 has no point as written and one that
       the wide rule accepts: to close it proves nothing about that rule.
    R3 `an_incumbent_of_the_wide_rule_is_not_optimal`: the point (1, 1), worth 10, is accepted and no
       point as written is better, and it is the optimum of neither rule.  This is the finding: 12.48
       between 21.46 as written and 3.31.

  Where the claims stop: nothing is said of doubles, of the tolerance within which a node LP reads
  its sides, or of points whose integer columns are not whole: the search compares points with whole
  integers.

  Core Lean only (no Mathlib).  Check with:  lean WiderRule.lean
-/

namespace WiderRule

/-- `qabs q` is `|q|` (as in RayCheck.lean). -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- `big b` is `max(1, |b|)`. -/
def big (b : Rat) : Rat := if qabs b ≤ 1 then 1 else qabs b

theorem big_pos (b : Rat) : 0 < big b := by
  unfold big; grind

/-- The value `v` meets the sides `lo` and `hi`; a side that is missing asks nothing. -/
def Meets (lo hi : Option Rat) (v : Rat) : Prop :=
  (∀ b, lo = some b → b ≤ v) ∧ (∀ b, hi = some b → v ≤ b)

/-- The wide rule at the tolerance `t`: `v` misses each side `b` by at most `t·max(1, |b|)`. -/
def Accepts (t : Rat) (lo hi : Option Rat) (v : Rat) : Prop :=
  (∀ b, lo = some b → b - v ≤ t * big b) ∧ (∀ b, hi = some b → v - b ≤ t * big b)

/-- A lower side moved outward by what the wide rule lets a value miss it. -/
def outLo (t : Rat) (lo : Option Rat) : Option Rat := lo.map fun b => b - t * big b

/-- An upper side moved outward. -/
def outHi (t : Rat) (hi : Option Rat) : Option Rat := hi.map fun b => b + t * big b

/-- **W1.** The wide rule accepts a value exactly where it meets the sides moved outward. -/
theorem accepted_iff_in_the_widened (t : Rat) (lo hi : Option Rat) (v : Rat) :
    Accepts t lo hi v ↔ Meets (outLo t lo) (outHi t hi) v := by
  unfold Accepts Meets outLo outHi
  constructor
  · intro ⟨hl, hh⟩
    refine ⟨?_, ?_⟩
    · intro b hb
      cases lo with
      | none => simp at hb
      | some a =>
        simp at hb
        have := hl a rfl
        grind
    · intro b hb
      cases hi with
      | none => simp at hb
      | some a =>
        simp at hb
        have := hh a rfl
        grind
  · intro ⟨hl, hh⟩
    refine ⟨?_, ?_⟩
    · intro b hb
      subst hb
      have := hl (b - t * big b) (by simp)
      grind
    · intro b hb
      subst hb
      have := hh (b + t * big b) (by simp)
      grind

/-- The narrow rule is inside the wide one. -/
theorem met_is_accepted (t : Rat) (ht : 0 ≤ t) (lo hi : Option Rat) (v : Rat) (h : Meets lo hi v) :
    Accepts t lo hi v := by
  obtain ⟨hl, hh⟩ := h
  refine ⟨?_, ?_⟩
  · intro b hb
    have h1 := hl b hb
    have h2 : 0 ≤ t * big b := Rat.mul_nonneg ht (by have := big_pos b; grind)
    grind
  · intro b hb
    have h1 := hh b hb
    have h2 : 0 ≤ t * big b := Rat.mul_nonneg ht (by have := big_pos b; grind)
    grind

/-- **W2.** Sides that lie further out keep every value: `lo'` is missing or at most `lo`, `hi'` is
missing or at least `hi`. -/
theorem wider_sides_keep (lo hi lo' hi' : Option Rat) (v : Rat)
    (hlo : ∀ b', lo' = some b' → ∃ b, lo = some b ∧ b' ≤ b)
    (hhi : ∀ b', hi' = some b' → ∃ b, hi = some b ∧ b ≤ b')
    (h : Meets lo hi v) : Meets lo' hi' v := by
  obtain ⟨hl, hh⟩ := h
  refine ⟨?_, ?_⟩
  · intro b' hb'
    obtain ⟨b, hb, hbb⟩ := hlo b' hb'
    have := hl b hb
    grind
  · intro b' hb'
    obtain ⟨b, hb, hbb⟩ := hhi b' hb'
    have := hh b hb
    grind

/-- A problem: a value for every condition and point, its two sides, a cost. -/
structure Problem (Point Condition : Type) where
  value : Condition → Point → Rat
  lo : Condition → Option Rat
  hi : Condition → Option Rat
  cost : Point → Rat

variable {Point Condition : Type}

/-- The points as written. -/
def Problem.has (P : Problem Point Condition) (x : Point) : Prop :=
  ∀ i, Meets (P.lo i) (P.hi i) (P.value i x)

/-- The points of the wide rule. -/
def Problem.accepts (P : Problem Point Condition) (t : Rat) (x : Point) : Prop :=
  ∀ i, Accepts t (P.lo i) (P.hi i) (P.value i x)

/-- The problem with every side moved outward (`FinalCheck.widened`); values and costs are the same. -/
def Problem.widened (P : Problem Point Condition) (t : Rat) : Problem Point Condition :=
  { P with lo := fun i => outLo t (P.lo i), hi := fun i => outHi t (P.hi i) }

theorem accepted_iff_a_point_of_the_widened (P : Problem Point Condition) (t : Rat) (x : Point) :
    P.accepts t x ↔ (P.widened t).has x := by
  constructor
  · intro h i
    exact (accepted_iff_in_the_widened t _ _ _).mp (h i)
  · intro h i
    exact (accepted_iff_in_the_widened t _ _ _).mpr (h i)

/-- **W3.** A search of the widened problem that finds nothing below `O - s` shows that the answer
worth `O` is within `s` of every point of the wide rule. -/
theorem nothing_better_than_the_answer (P : Problem Point Condition) (t O s : Rat)
    (empty : ∀ x, (P.widened t).has x → ¬ (P.widened t).cost x < O - s) :
    ∀ x, P.accepts t x → O - s ≤ P.cost x := by
  intro x hx
  have h := empty x ((accepted_iff_a_point_of_the_widened P t x).mp hx)
  have : (P.widened t).cost x = P.cost x := rfl
  grind

/-- **W4.** A point of the wide rule below `O - s` shows the contrary. -/
theorem a_better_point_is_a_proof_against (P : Problem Point Condition) (t O s : Rat) (x : Point)
    (hx : P.accepts t x) (hc : P.cost x < O - s) : ¬ ∀ x, P.accepts t x → O - s ≤ P.cost x := by
  intro h
  have := h x hx
  grind

/-! ## The refuted claims -/

/-- min 10·y with 1e9·x + 250·y ≥ 1e9 + 500 and 0 ≤ x ≤ 1; the three conditions are the row, the
column x and the column y, whose sides are the integers `a` to `b` of a node. -/
def model (a b : Rat) : Problem (Rat × Rat) (Fin 3) where
  value i p := match i with
    | 0 => 1000000000 * p.1 + 250 * p.2
    | 1 => p.1
    | 2 => p.2
  lo i := match i with
    | 0 => some 1000000500
    | 1 => some 0
    | 2 => some a
  hi i := match i with
    | 0 => none
    | 1 => some 1
    | 2 => some b
  cost p := 10 * p.2

/-- The tolerance of the checker. -/
def t : Rat := 1 / 1000000

theorem accepted_of (a b x y : Rat) (h0 : 1000000500 - (1000000000 * x + 250 * y) ≤ 1000)
    (h1 : 0 ≤ x) (h2 : x ≤ 1) (h3 : a ≤ y) (h4 : y ≤ b) : (model a b).accepts t (x, y) := by
  have pos : ∀ c : Rat, 0 ≤ t * big c := fun c =>
    Rat.mul_nonneg (by unfold t; grind) (by have := big_pos c; grind)
  have side : (1000 : Rat) ≤ t * big 1000000500 := by decide +kernel
  intro i
  match i with
  | 0 =>
    refine ⟨?_, ?_⟩
    · intro c hc
      simp only [model, Option.some.injEq] at hc
      subst hc
      simp only [model]
      grind
    · intro c hc
      simp [model] at hc
  | 1 =>
    refine ⟨?_, ?_⟩
    · intro c hc
      simp only [model, Option.some.injEq] at hc
      have := pos c
      simp only [model]
      grind
    · intro c hc
      simp only [model, Option.some.injEq] at hc
      have := pos c
      simp only [model]
      grind
  | 2 =>
    refine ⟨?_, ?_⟩
    · intro c hc
      simp only [model, Option.some.injEq] at hc
      have := pos c
      simp only [model]
      grind
    · intro c hc
      simp only [model, Option.some.injEq] at hc
      have := pos c
      simp only [model]
      grind

/-- As written, y is at least 2: the row asks for 500 that x cannot give. -/
theorem as_written (a b x y : Rat) (h : (model a b).has (x, y)) : 2 ≤ y := by
  have h0 := (h 0).1 1000000500 (by simp [model])
  have h1 := (h 1).2 1 (by simp [model])
  simp only [model] at h0 h1
  grind

/-- **R1 (refuted: the optimum as written is a bound for the points of the wide rule).** -/
theorem the_optimum_as_written_bounds_no_accepted_point :
    (∀ p, (model 0 2).has p → 20 ≤ (model 0 2).cost p) ∧ (model 0 2).has (1, 2) ∧
    (model 0 2).cost (1, 2) = 20 ∧ (model 0 2).accepts t (1, 0) ∧ (model 0 2).cost (1, 0) = 0 := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro ⟨x, y⟩ h
    have := as_written 0 2 x y h
    simp only [model]
    grind
  · intro i
    match i with
    | 0 => refine ⟨?_, ?_⟩ <;> intro c hc <;> simp [model] at hc ⊢ <;> grind
    | 1 => refine ⟨?_, ?_⟩ <;> intro c hc <;> simp [model] at hc ⊢ <;> grind
    | 2 => refine ⟨?_, ?_⟩ <;> intro c hc <;> simp [model] at hc ⊢ <;> grind
  · simp only [model]; grind
  · exact accepted_of 0 2 1 0 (by grind) (by grind) (by grind) (by grind) (by grind)
  · simp only [model]; grind

/-- **R2 (refuted: a node that has no point has none of the wide rule).**  The leaf y = 0. -/
theorem an_empty_leaf_holds_an_accepted_point :
    (∀ p, ¬ (model 0 0).has p) ∧ (model 0 0).accepts t (1, 0) := by
  refine ⟨?_, accepted_of 0 0 1 0 (by grind) (by grind) (by grind) (by grind) (by grind)⟩
  intro ⟨x, y⟩ h
  have h2 := as_written 0 0 x y h
  have h3 := (h 2).2 0 (by simp [model])
  simp only [model] at h3
  grind

/-- **R3 (refuted: an incumbent of the wide rule that no point as written beats is optimal).** -/
theorem an_incumbent_of_the_wide_rule_is_not_optimal :
    (model 0 2).accepts t (1, 1) ∧ (∀ p, (model 0 2).has p → (model 0 2).cost (1, 1) ≤ (model 0 2).cost p) ∧
    ¬ (model 0 2).has (1, 1) ∧
    ∃ q, (model 0 2).accepts t q ∧ (model 0 2).cost q < (model 0 2).cost (1, 1) := by
  refine ⟨accepted_of 0 2 1 1 (by grind) (by grind) (by grind) (by grind) (by grind), ?_, ?_, ?_⟩
  · intro ⟨x, y⟩ h
    have := as_written 0 2 x y h
    simp only [model]
    grind
  · intro h
    have := as_written 0 2 1 1 h
    grind
  · refine ⟨(1, 0), accepted_of 0 2 1 0 (by grind) (by grind) (by grind) (by grind) (by grind), ?_⟩
    simp only [model]
    grind

end WiderRule

#print axioms WiderRule.accepted_iff_in_the_widened
#print axioms WiderRule.met_is_accepted
#print axioms WiderRule.wider_sides_keep
#print axioms WiderRule.accepted_iff_a_point_of_the_widened
#print axioms WiderRule.nothing_better_than_the_answer
#print axioms WiderRule.a_better_point_is_a_proof_against
#print axioms WiderRule.the_optimum_as_written_bounds_no_accepted_point
#print axioms WiderRule.an_empty_leaf_holds_an_accepted_point
#print axioms WiderRule.an_incumbent_of_the_wide_rule_is_not_optimal
