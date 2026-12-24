/-
  WholeSides.lean — how a side of a row of whole numbers is read (repair of the findings
  automaticAnswersARowWithinTheFeasibilityToleranceAsBranchAndBoundDid and, for the two members of
  the integer portfolio, "one model, two answers"; SPECIFICATION-v0.2.md §13.17 item 62 (a)).

  The setting.  The columns of a row are integer and its coefficients, times a power of ten and
  divided by nothing, are whole: at a whole point the activity `A` is a whole number (IntegerRows.lean,
  `R1_multiple`; RowTolerance.lean, `T9_activity`).  The row asks `A ≤ u`; the lower side is the same
  statement of `−A ≤ −l`.  Everything is in the units of that row.

  * The rule for incumbents (`IncumbentRule.admits`) lets the point pass when `A ≤ u + (f + r·M)`:
    `f` is the feasibility tolerance in the row's units, `r = 10⁴·2⁻⁵²`, and `M ≥ |A|` the sum of the
    sizes of the row's terms at the point.
  * CP-SAT reads the side as one whole number `T`, the largest with `T ≤ u + e`: `reads u e T`.
    Until this repair `e = 10⁻⁹`; now `e` is what the rule allows at the activity `T` itself where that
    is less than the cap (10⁻⁶, less than one unit in any case).
  * `T9_upper`, `T9_lower` (RowTolerance.lean) and `R5a_keeps` (IntegerRows.lean) say what a reading
    with a fixed `e` keeps.  New here: the allowance depends on the point.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles, and not that the Swift code
  meets the hypotheses.  Self-contained; core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean WholeSides.lean
-/

namespace WholeSides

/-- The size of a number. -/
def size (q : Rat) : Rat := if 0 ≤ q then q else -q

theorem size_nonneg (q : Rat) : 0 ≤ size q := by unfold size; split <;> grind

/-- The rule for incumbents on the side `A ≤ u`, for a point whose terms have the sum of sizes `M`. -/
def admits (u f r A M : Rat) : Prop := A ≤ u + (f + r * M)

/-- `T` is the side `u` as CP-SAT reads it with the allowance `e`: the largest whole number `≤ u + e`. -/
def reads (u e : Rat) (T : Int) : Prop := (T : Rat) ≤ u + e ∧ u + e < (T : Rat) + 1

theorem lt_succ_of_cast {A T : Int} (h : (A : Rat) < (T : Rat) + 1) : A ≤ T := by
  have h1 : (A : Rat) < ((T + 1 : Int) : Rat) := by rw [Rat.intCast_add]; exact h
  have h2 : A < T + 1 := Rat.intCast_lt_intCast.mp h1
  omega

/-- **What CP-SAT answers is admitted.**  The allowance `e` is less than one unit and no more than the
rule allows at the activity `T` with the least size a point there can have, `|T|`.  Then every whole
point with `A ≤ T` passes the rule, whatever its size `M ≥ |A|`. -/
theorem a_point_of_the_reading_is_admitted {u f r e M : Rat} {A T : Int} (hf : 0 ≤ f) (hr : 0 ≤ r)
    (hT : reads u e T) (he : e < 1) (hrule : e ≤ f + r * size (T : Rat)) (hM : size (A : Rat) ≤ M)
    (h : A ≤ T) : admits u f r (A : Rat) M := by
  unfold admits
  have hM0 : 0 ≤ M := Rat.le_trans (size_nonneg _) hM
  have hrM : 0 ≤ r * M := Rat.mul_nonneg hr hM0
  by_cases hA : (A : Rat) ≤ u
  · grind
  · have h1 : (T : Rat) < (A : Rat) + 1 := by
      have := hT.1
      grind
    have h2 : A = T := by have := lt_succ_of_cast h1; omega
    subst h2
    have h3 : r * size (A : Rat) ≤ r * M := Rat.mul_le_mul_of_nonneg_left hM hr
    have := hT.1
    grind

/-- **What the rule admits is read.**  A whole point that the rule admits and whose allowance does not
reach the next whole number above `T` has `A ≤ T`.  With `f + r·M ≤ e` that is every one. -/
theorem an_admitted_point_is_in_the_reading {u f r M : Rat} {A T : Int}
    (hM : u + (f + r * M) < (T : Rat) + 1) (h : admits u f r (A : Rat) M) : A ≤ T := by
  unfold admits at h
  exact lt_succ_of_cast (by grind)

/-- The two together, where the point's allowance does not pass the reading's: no more and no less. -/
theorem admitted_iff_read {u f r e M : Rat} {A T : Int} (hf : 0 ≤ f) (hr : 0 ≤ r) (hT : reads u e T)
    (he : e < 1) (hrule : e ≤ f + r * size (T : Rat)) (hM : size (A : Rat) ≤ M) (hMe : f + r * M ≤ e) :
    admits u f r (A : Rat) M ↔ A ≤ T :=
  ⟨an_admitted_point_is_in_the_reading (by have := hT.2; grind),
   a_point_of_the_reading_is_admitted hf hr hT he hrule hM⟩

/-- **A whole side stays**, whatever its magnitude, for every allowance below one unit. -/
theorem a_whole_side_stays {e : Rat} {U T : Int} (he0 : 0 ≤ e) (he : e < 1) (hT : reads (U : Rat) e T) : T = U := by
  have h1 : T ≤ U := lt_succ_of_cast (by have := hT.1; grind)
  have h2 : U ≤ T := lt_succ_of_cast (by have := hT.2; grind)
  omega

/-- **"Infeasible" at load.**  The lower side is read as `L` (`reads (−l) e (−L)`), the upper as `T`,
and `T < L`: no whole activity lies between the sides moved outward by the allowance, so no whole
point whose own allowance is within `e` passes the rule on both. -/
theorem nothing_between_the_sides {l u e : Rat} {L T : Int} (hT : reads u e T) (hL : reads (-l) e (-L))
    (hgap : T < L) (A : Int) : ¬ (l - e ≤ (A : Rat) ∧ (A : Rat) ≤ u + e) := by
  intro h
  have h1 : A ≤ T := lt_succ_of_cast (by have := hT.2; grind)
  have h2 : -A ≤ -L := lt_succ_of_cast (by
    have := hL.2
    have c1 : ((-A : Int) : Rat) = -(A : Rat) := Rat.intCast_neg A
    rw [c1]
    grind)
  omega

/-- **One model for two members.**  Where the side is a whole number, every tolerance below one unit
admits the same whole activities: two solvers with different tolerances agree on it. -/
theorem a_whole_side_is_read_alike {t t' : Rat} {A T : Int} (h0 : 0 ≤ t) (h1 : t < 1) (h0' : 0 ≤ t') (h1' : t' < 1) :
    ((A : Rat) ≤ (T : Rat) + t) ↔ ((A : Rat) ≤ (T : Rat) + t') := by
  have key : ∀ s : Rat, 0 ≤ s → s < 1 → (((A : Rat) ≤ (T : Rat) + s) ↔ A ≤ T) := by
    intro s hs0 hs1
    constructor
    · intro h; exact lt_succ_of_cast (by grind)
    · intro h
      have : (A : Rat) ≤ (T : Rat) := Rat.intCast_le_intCast.mpr h
      grind
  rw [key t h0 h1, key t' h0' h1']

/-! # Refuted -/

/-- **REFUTED: the snap of 10⁻⁹ reads what the rule admits.**  `x + y = 5 − 4·10⁻⁹` at `A = 5`: the rule
admits it (`f = 10⁻⁷`), the reading with `e = 10⁻⁹` is 4 above and 5 below: "infeasible". -/
theorem the_snap_does_not_read_what_the_rule_admits :
    admits (5 - 4/1000000000) (1/10000000) 0 ((5 : Int) : Rat) 5 ∧
    reads (5 - 4/1000000000) (1/1000000000) 4 ∧ reads (-(5 - 4/1000000000)) (1/1000000000) (-5) := by
  unfold admits reads
  refine ⟨?_, ⟨?_, ?_⟩, ⟨?_, ?_⟩⟩ <;> decide +kernel

/-- **REFUTED: what the rule admits is a threshold of the activity.**  `x − y ≤ 1 − 3·10⁻⁷`: with
`r = 625/2⁴⁸` the point (1, 0) is refused and (1000000, 999999), of the same activity 1, is admitted.  So
no whole number `T` reads the rule exactly; `T` above is the largest whose points all pass. -/
theorem the_rule_is_not_a_threshold :
    ¬ admits (1 - 3/10000000) (1/10000000) (625/281474976710656) ((1 : Int) : Rat) 1 ∧
    admits (1 - 3/10000000) (1/10000000) (625/281474976710656) ((1 : Int) : Rat) 1999999 := by
  unfold admits
  refine ⟨?_, ?_⟩ <;> decide +kernel

/-- **REFUTED: the rule's allowance stays below one unit** (why the reading has a cap).  At the whole side
10¹² the rule admits 10¹² + 1; and at the side 10⁸ − 10⁻⁴ it admits 10⁸, a miss of 10⁻⁴ that no solver
reads as rounding. -/
theorem the_letter_of_the_rule_moves_whole_sides :
    admits 1000000000000 (1/10000000) (625/281474976710656) ((1000000000001 : Int) : Rat) 1000000000001 ∧
    admits (100000000 - 1/10000) (1/10000000) (625/281474976710656) ((100000000 : Int) : Rat) 100000000 := by
  unfold admits
  refine ⟨?_, ?_⟩ <;> decide +kernel

/-- **REFUTED: whole sides are enough for every row.**  `2y + 0.000001z ≤ 2` in its own units is
`2000000y + z ≤ 2000000`; the independent checker's limit there, 10⁻⁶ of the side, is two units, so it
accepts (1, 1), which misses the row by one: a tolerance of one unit or more reads a whole side
otherwise than an exact solver does (the condition `t < 1` of `a_whole_side_is_read_alike`). -/
theorem a_tolerance_of_a_unit_reads_otherwise :
    ((2000001 : Int) : Rat) ≤ ((2000000 : Int) : Rat) + 2 ∧ ¬ ((2000001 : Int) : Rat) ≤ ((2000000 : Int) : Rat) := by
  refine ⟨?_, ?_⟩ <;> decide +kernel

end WholeSides

#print axioms WholeSides.a_point_of_the_reading_is_admitted
#print axioms WholeSides.an_admitted_point_is_in_the_reading
#print axioms WholeSides.admitted_iff_read
#print axioms WholeSides.a_whole_side_stays
#print axioms WholeSides.nothing_between_the_sides
#print axioms WholeSides.a_whole_side_is_read_alike
#print axioms WholeSides.the_snap_does_not_read_what_the_rule_admits
#print axioms WholeSides.the_rule_is_not_a_threshold
#print axioms WholeSides.the_letter_of_the_rule_moves_whole_sides
#print axioms WholeSides.a_tolerance_of_a_unit_reads_otherwise
