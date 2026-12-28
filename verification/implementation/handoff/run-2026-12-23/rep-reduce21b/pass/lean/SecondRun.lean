/-
  SecondRun.lean: what is taken of the two runs of a search behind `presolve: .reduce` (`TakenOfTwoRuns.of` in
  `Sources/ZTronLPBranchAndBound/SecondReducedRun.swift`; repair of the findings `thePrimalNodesFindThePointBehindLargeSidesToo`,
  `theReducedSearchFindsThePointOfSeed78427` and `behindLargeSidesNoAnswerIsLost`, row 21 of the open high findings).

  The setting.  The first run worked with ends of columns that are known less well than the limit: its problem R has only points of
  the model P (every point is judged on P), and it need not have all of them.  The second run searched P and proved b: no point of
  P is worth less than b.  Everything is in the minimization form.

  Map: theorem → what it backs.
  * T1 `a_reduced_point_is_a_point`: what the first run has for a point is one of the model, so its value is one too: a point of the first
       run can be kept beside any second run.
    T2 `a_better_point_is_within_the_gap`: where the second run's point is within g of b, a better one of the first run is too: the line
       "the first point, optimal".
    T3 `no_point_beats_it_by_more`: where the first point is above b by e at most, no point of P is better than it by more than e.
    T4 `a_point_below_the_bound_contradicts_it`: a point of P is never below b.  So a first point further below b than two
       objectives of one answer may differ says that one of the two is wrong, and nothing is called optimal then.
  * Refuted claims.
    R1 `an_empty_reduced_problem_proves_nothing`: "a reduced problem without a point shows a model without one".  In small what the
       numbers of seed 94423 do (`an_end_as_computed_may_cut_off_the_only_point` in KnownEnds.lean): the one value 3/8, and an end
       below it.
    R2 `the_best_reduced_point_need_not_be_the_best`: "the optimum of the reduced problem is the model's".  This is why a first run
       that ends `.optimal` behind a coarse end is an answer by the word of its engine and by nothing here: what such an answer can be
       off by is its cost times what the end is known to (`the_end_as_computed_is_worth_what_it_is_known_to` in KnownEnds.lean).

  Where the claims stop: exact arithmetic over Rat, nothing about doubles; that the second run proved b is a hypothesis, and so is
  that a point which the rule for incumbents takes is one of P; nothing about when the presolve says that it worked with such an end
  (the limit is `a_point_misses_by_no_more_than_the_limit` and `the_limit_is_of_no_use_without_the_entry` in KnownEnds.lean); not that
  the Swift code meets the hypotheses.

  Self-contained; core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean SecondRun.lean
-/

namespace SecondRun

/-- **T1.** The reduced problem has points of the model only. -/
theorem a_reduced_point_is_a_point {X : Type} (P R : X → Prop) (f : X → Rat) (b : Rat) (sub : ∀ x, R x → P x)
    (bound : ∀ x, P x → b ≤ f x) (x : X) (h : R x) : P x ∧ b ≤ f x :=
  ⟨sub x h, bound x (sub x h)⟩

/-- **T2.** `v` is the first run's value, `q` the second's, `b` the second's bound and `g` the gap. -/
theorem a_better_point_is_within_the_gap (v q b g : Rat) (better : v ≤ q) (closed : q - b ≤ g) : v - b ≤ g := by grind

/-- **T3.** Above the bound by `e` at most. -/
theorem no_point_beats_it_by_more {X : Type} (P : X → Prop) (f : X → Rat) (b v e : Rat) (bound : ∀ x, P x → b ≤ f x)
    (near : v - b ≤ e) (x : X) (h : P x) : v - e ≤ f x := by
  have := bound x h
  grind

/-- **T4.** A value below a bound is not that of a point. -/
theorem a_point_below_the_bound_contradicts_it {X : Type} (P : X → Prop) (f : X → Rat) (b : Rat) (bound : ∀ x, P x → b ≤ f x)
    (x : X) (below : f x < b) : ¬ P x := by
  intro h
  have := bound x h
  grind

/-- **R1, refuted: "a reduced problem without a point shows a model without one".** -/
theorem an_empty_reduced_problem_proves_nothing :
    ∃ (P R : Rat → Prop), (∀ x, R x → P x) ∧ (∀ x, ¬ R x) ∧ P (3 / 8) := by
  refine ⟨fun x => x = 3 / 8, fun x => x = 3 / 8 ∧ x ≤ 3749974568684896 / 10 ^ 16, fun x h => h.1, ?_, rfl⟩
  rintro x ⟨h, hle⟩
  subst h
  exact absurd hle (by decide +kernel)

/-- **R2, refuted: "the optimum of the reduced problem is the model's".** min −x over x ≤ 3 beside an end written at 2. -/
theorem the_best_reduced_point_need_not_be_the_best :
    ∃ (P R : Rat → Prop) (f : Rat → Rat) (r p : Rat),
      (∀ x, R x → P x) ∧ R r ∧ (∀ x, R x → f r ≤ f x) ∧ P p ∧ f p < f r := by
  refine ⟨fun x => x ≤ 3, fun x => x ≤ 2, fun x => -x, 2, 3, ?_, ?_, ?_, ?_, ?_⟩
  · intro x h; grind
  · exact Rat.le_refl
  · intro x h; grind
  · exact Rat.le_refl
  · grind

end SecondRun

#print axioms SecondRun.a_reduced_point_is_a_point
#print axioms SecondRun.a_better_point_is_within_the_gap
#print axioms SecondRun.no_point_beats_it_by_more
#print axioms SecondRun.a_point_below_the_bound_contradicts_it
#print axioms SecondRun.an_empty_reduced_problem_proves_nothing
#print axioms SecondRun.the_best_reduced_point_need_not_be_the_best
