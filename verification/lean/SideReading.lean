/-
  SideReading.lean — one reading of a side for the search, for CP-SAT and for presolve rule M3
  (repair of 2026-12-24 of the findings aSideThatWasComputedAtALargerSizeKeepsItsPoints and
  aBoundOffAMultipleByLessThanTheSearchAdmitsIsNotInfeasible, and of SPECIFICATION-v0.2.md §13.17
  item 62 (l)).

  The setting.  All columns of a row are integer columns and its coefficients are whole multiples of
  one number g > 0, the step of the row (IntegerRows.lean, `R1_multiple`; WholeRows.lean, W8): a whole
  point has the activity g·K for a whole K.  The row asks g·K ≤ b.  The side b was typed with decimals or
  computed, so it can stand a little below the multiple it is meant for.  The activity A counts as on
  the side where A ≤ b + reading A, with

      reading A = max(f, min(max(min(e, s·max(1, |A| − 1)), r·|A|) + d·|A|, c)),

  in the units of the row: `f` the feasibility tolerance and `e` = 10⁻⁶, both times min(1, the largest
  coefficient); `s` = 0.99999·10⁻⁶ times the same, for sides of the size of 1; `r` = 2·2⁻⁵², two units
  in the last place; `d` = 0 in a row of whole numbers and r in one with decimals, whose side and whose
  multiple are rounded themselves; `c` = 0.49·g, less than half a step.  In a run whose feasibility
  tolerance is below the default 10⁻⁷, `e` and `s` are smaller in the same proportion; every hypothesis
  below asks for them to be small enough or not negative, and holds the more.  A lower side b ≤ A is the
  upper side −A ≤ −b, and `reading` looks at the size of A alone.

  Map: theorem → what it backs (`SideReading.reach` in ZTronLPCore, which `IntegerRow.reading`,
  `CPModel.sideAllowance` and `PresolveWorkspace.integerRows` ask).
  * S1 `reading_grows`, `reading_grows_slowly`: the reading does not fall where the activity grows, and
    grows by at most t < 1 times what the activity grows by, for every t ≥ s + d, r + d.  These are the
    two properties that W1, W3 and W8 of WholeRows.lean ask of an allowance: `Grows` for
    `IntegerRow.mostAllowed` and `IntegerRow.refusesEveryActivity`, and slow growth for
    `IntegerRow.refusesEveryPoint` (`beyond_the_reading_stays_beyond`, W3 for this reading; its
    hypothesis is t + u ≤ 1, with u the units that the sum rounds by).
  * S2 `a_multiple_stays`: with c < g and f < g a side on a whole multiple of the step is that multiple,
    whatever its size (WholeSides.lean, `a_whole_side_stays`, with g for the unit).  So the finding of
    item 91, a point one unit beyond a whole side, stays repaired.
  * S3 `a_computed_side_is_read_as_its_multiple`: a side within (r + d)·|A| of the multiple A, two units in
    the last place, four in a row with decimals, and within c, is read as A.
  * S4 `taken_iff_read`: the whole activities that count as on a side are those up to one multiple g·K:
    the K next to the side, or the one below.  This is what CP-SAT does (it reads the side as K and
    looks at whole numbers only) and what M3 does (a floor), and it says that both take the points that the
    rule for incumbents takes, no more and no less (WholeSides.lean, `admitted_iff_read`).
  * S5 `a_moved_side_takes_the_same`, `a_moved_side_is_read_alike`: a side that is replaced by the multiple
    it is read as takes the same whole activities, by this reading and by every tolerance below a step.
    Backs the replacement in `BranchAndBound.runSearch`: the presolve and the node LPs hold a row to
    10⁻⁷, and would cut off a point that misses it by 5·10⁻⁷.
  * S6 `nothing_is_taken_between`: where the multiple read for the upper side lies below the one read for
    the lower side, no whole point is taken: the "infeasible" of M3 and of CP-SAT's loading.
  * S7 `the_reading_is_known_at_the_side`: what is allowed for an activity beyond the side b is at most the
    reading at |b| + h + ρ, with ρ what its sum rounds by and h no less than f and c
    (`IntegerRow.refusesEveryActivity`, h = max(1, g/2)).
  * S8 `what_is_read_passes_the_final_check`: an activity within the reading misses the side by at most
    q·max(1, |b|), q = 0.999999·10⁻⁶, the limit of `FinalCheck.isAcceptedByTheChecker`.  So no point that
    the search takes by this reading is refused at the end.  This is what `s` and the `|A| − 1` are for.
  * N1 `the_finding`, N2 `the_table_of_HiGHS`: the numbers of the finding and the eleven sides of item 62 (l).
    N3 `the_double_nearest_to_a_multiple`: the side of finding A5-01 (d), (2⁴⁰ + 1)·x ≤ 989560464999299968,
    which CP-SAT read as 899999 steps until this repair and reads as 900000 now.
  * Refuted claims.
    R1 `the_old_reading_lost_the_point`: max(f, min(f + 10⁴·2⁻⁵²·|A|, 10⁻⁶)) keeps a computed side.
    R2 `a_tenth_of_a_millionth_is_not_what_HiGHS_reads`: 10⁻⁷ reads 3.9999995 as HiGHS does.
    R3 `two_units_alone_move_a_whole_side`: r·|A| needs no cap.
    R4 `half_a_step_reads_a_side_that_stands_between`: the cap may be half a step.
    R5 `a_whole_millionth_is_refused_at_a_side_of_one`: e alone passes the final check at small sides.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles (that a computed side is within
  two units in the last place of what it was meant to be is a hypothesis of S3, and the comparison of the
  code is a difference of two near doubles, which is exact); nothing about rows with a continuous column,
  or about rows without a step, which keep the feasibility tolerance; not that HiGHS's 10⁻⁶ is the right
  number, which is the owner's choice; not that the Swift code meets the hypotheses.

  Self-contained; core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean SideReading.lean
-/

namespace SideReading

/-! # The reading -/

/-- The size of a number. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; grind

/-- max(1, |a| − 1): no more than what the final check measures a miss by at a side near `a`. -/
def extent (a : Rat) : Rat := if qabs a ≤ 2 then 1 else qabs a - 1

/-- The part that does not know rounding: min(e, s·extent a). -/
def millionth (e s a : Rat) : Rat := if e ≤ s * extent a then e else s * extent a

/-- What a side forgives before the step is looked at: max(millionth, r·|a|) + d·|a|. -/
def uncapped (e s r d a : Rat) : Rat :=
  (if r * qabs a ≤ millionth e s a then millionth e s a else r * qabs a) + d * qabs a

/-- How far beyond a side the activity `a` may lie and count as on it: max(f, min(uncapped, c)). -/
def reading (f e s r d c a : Rat) : Rat :=
  if uncapped e s r d a ≤ c then (if uncapped e s r d a ≤ f then f else uncapped e s r d a)
  else (if c ≤ f then f else c)

/-! # S1: it grows, and slowly -/

theorem extent_grows {a b : Rat} (h : qabs a ≤ qabs b) : extent a ≤ extent b := by
  unfold extent; grind

theorem extent_grows_slowly {a b : Rat} (h : qabs a ≤ qabs b) : extent b ≤ extent a + (qabs b - qabs a) := by
  unfold extent; grind

theorem millionth_grows {e s a b : Rat} (hs : 0 ≤ s) (h : qabs a ≤ qabs b) : millionth e s a ≤ millionth e s b := by
  have p := Rat.mul_le_mul_of_nonneg_left (extent_grows h) hs
  unfold millionth
  grind

theorem millionth_grows_slowly {e s a b : Rat} (hs : 0 ≤ s) (h : qabs a ≤ qabs b) :
    millionth e s b ≤ millionth e s a + s * (qabs b - qabs a) := by
  have p := Rat.mul_le_mul_of_nonneg_left (extent_grows_slowly h) hs
  have p' : s * (extent a + (qabs b - qabs a)) = s * extent a + s * (qabs b - qabs a) := by grind
  have q := Rat.mul_nonneg hs (show 0 ≤ qabs b - qabs a by grind)
  unfold millionth
  grind

theorem uncapped_grows {e s r d a b : Rat} (hs : 0 ≤ s) (hr : 0 ≤ r) (hd : 0 ≤ d) (h : qabs a ≤ qabs b) :
    uncapped e s r d a ≤ uncapped e s r d b := by
  have p := millionth_grows (e := e) hs h
  have q := Rat.mul_le_mul_of_nonneg_left h hr
  have k := Rat.mul_le_mul_of_nonneg_left h hd
  unfold uncapped
  grind

theorem uncapped_grows_slowly {e s r d t a b : Rat} (hs : 0 ≤ s) (hst : s + d ≤ t) (hr : 0 ≤ r) (hrt : r + d ≤ t)
    (h : qabs a ≤ qabs b) : uncapped e s r d b ≤ uncapped e s r d a + t * (qabs b - qabs a) := by
  have hx : 0 ≤ qabs b - qabs a := by grind
  have p := millionth_grows_slowly (e := e) hs h
  have p1 := Rat.mul_le_mul_of_nonneg_right hst hx
  have p2 := Rat.mul_le_mul_of_nonneg_right hrt hx
  have e1 : (s + d) * (qabs b - qabs a) = s * (qabs b - qabs a) + d * (qabs b - qabs a) := by grind
  have e2 : (r + d) * (qabs b - qabs a) = r * (qabs b - qabs a) + d * (qabs b - qabs a) := by grind
  have e3 : r * qabs b = r * qabs a + r * (qabs b - qabs a) := by grind
  have e4 : d * qabs b = d * qabs a + d * (qabs b - qabs a) := by grind
  have p3 := Rat.mul_nonneg hs hx
  have p4 := Rat.mul_nonneg hr hx
  unfold uncapped
  grind

/-- **S1.** The reading does not fall where the activity grows. -/
theorem reading_grows {f e s r d c a b : Rat} (hs : 0 ≤ s) (hr : 0 ≤ r) (hd : 0 ≤ d) (h : qabs a ≤ qabs b) :
    reading f e s r d c a ≤ reading f e s r d c b := by
  have p := uncapped_grows (e := e) hs hr hd h
  unfold reading
  grind

/-- **S1.** It grows by at most `t` times what the activity grows by. -/
theorem reading_grows_slowly {f e s r d c t a b : Rat} (hs : 0 ≤ s) (hst : s + d ≤ t) (hr : 0 ≤ r) (hrt : r + d ≤ t)
    (ht : 0 ≤ t) (h : qabs a ≤ qabs b) :
    reading f e s r d c b ≤ reading f e s r d c a + t * (qabs b - qabs a) := by
  have p := uncapped_grows_slowly (e := e) hs hst hr hrt h
  have q := Rat.mul_nonneg ht (show 0 ≤ qabs b - qabs a by grind)
  unfold reading
  grind

theorem reading_nonneg {f e s r d c a : Rat} (hf : 0 ≤ f) : 0 ≤ reading f e s r d c a := by
  unfold reading
  grind

/-- It is no more than any number that `f` and the cap are no more than. -/
theorem reading_le {f c x : Rat} (hf : f ≤ x) (hc : c ≤ x) (e s r d a : Rat) : reading f e s r d c a ≤ x := by
  unfold reading
  grind

/-- It is no less than the uncapped number where the cap allows that. -/
theorem le_reading {f e s r d c a x : Rat} (hx : x ≤ uncapped e s r d a) (hc : x ≤ c) : x ≤ reading f e s r d c a := by
  unfold reading
  grind

/-- W3 of WholeRows.lean for this reading: `A` and `M` are the activity and the size of the terms at the corner of
a box, `A'` and `M'` at a point of it, `u` the units that the sum may round by.  Where the corner is beyond the
side by more than the allowance at twice its size, so is the point by more than its own. -/
theorem beyond_the_reading_stays_beyond {f e s r d c t u b A M A' M' D : Rat} (hs : 0 ≤ s) (hst : s + d ≤ t)
    (hr : 0 ≤ r) (hrt : r + d ≤ t) (hd : 0 ≤ d) (hu : 0 ≤ u) (htu : t + u ≤ 1) (hM : 0 ≤ M) (hD : 0 ≤ D)
    (hA : A' = A + D) (hM' : M' ≤ M + D) (h : b + (reading f e s r d c A + u * (2 * M)) < A) :
    b + (reading f e s r d c A' + u * M') < A' := by
  have ht : 0 ≤ t := by grind
  have q : qabs A' ≤ qabs A + D := by unfold qabs; grind
  have h1 : reading f e s r d c A' ≤ reading f e s r d c A + t * D := by
    by_cases c1 : qabs A ≤ qabs A'
    · have h2 := reading_grows_slowly (f := f) (e := e) (c := c) hs hst hr hrt ht c1
      have p := Rat.mul_nonneg ht (show 0 ≤ qabs A + D - qabs A' by grind)
      grind
    · have h2 := reading_grows (f := f) (e := e) (c := c) hs hr hd (show qabs A' ≤ qabs A by grind)
      have p := Rat.mul_nonneg ht hD
      grind
  have p1 := Rat.mul_nonneg hu (show 0 ≤ M + D - M' by grind)
  have p2 := Rat.mul_nonneg hu hM
  have p3 := Rat.mul_nonneg (show 0 ≤ 1 - (t + u) by grind) hD
  grind

/-- The same without the rounding of a sum. -/
theorem stays_beyond {f e s r d c t b A A' : Rat} (hs : 0 ≤ s) (hst : s + d ≤ t) (hr : 0 ≤ r) (hrt : r + d ≤ t)
    (hd : 0 ≤ d) (ht1 : t ≤ 1) (hA : A ≤ A') (h : b + reading f e s r d c A < A) : b + reading f e s r d c A' < A' := by
  have k := beyond_the_reading_stays_beyond (f := f) (e := e) (c := c) (u := 0) (b := b) (A := A) (M := 0)
    (A' := A') (M' := 0) (D := A' - A) hs hst hr hrt hd (by grind) (by grind) (by grind) (by grind) (by grind)
    (by grind) (by grind)
  grind

/-! # S2, S3: multiples of the step -/

theorem lt_succ_of_cast {A T : Int} (h : (A : Rat) < (T : Rat) + 1) : A ≤ T := by
  have h1 : (A : Rat) < ((T + 1 : Int) : Rat) := by rw [Rat.intCast_add]; exact h
  have h2 : A < T + 1 := Rat.intCast_lt_intCast.mp h1
  omega

theorem cast_succ (T : Int) : ((T + 1 : Int) : Rat) = (T : Rat) + 1 := by
  rw [Rat.intCast_add]; rfl

theorem multiples_grow {g : Rat} (hg : 0 ≤ g) {T K : Int} (h : T ≤ K) : g * (T : Rat) ≤ g * (K : Rat) :=
  Rat.mul_le_mul_of_nonneg_left (Rat.intCast_le_intCast.mpr h) hg

/-- A multiple that is less than a step beyond another is not beyond it. -/
theorem less_than_a_step {g x : Rat} {T K : Int} (hg : 0 < g) (hx : x < g) (h : g * (T : Rat) ≤ g * (K : Rat) + x) :
    T ≤ K := by
  by_cases c1 : T ≤ K
  · exact c1
  · exfalso
    have m := multiples_grow (show 0 ≤ g by grind) (show K + 1 ≤ T by omega)
    rw [cast_succ] at m
    have p : g * ((K : Rat) + 1) = g * (K : Rat) + g := by grind
    grind

/-- **S2.** A side on a whole multiple of the step stays there, whatever its size. -/
theorem a_multiple_stays {g f e s r d c : Rat} {S T : Int} (hg : 0 < g) (hf : f < g) (hc : c < g)
    (h : g * (T : Rat) ≤ g * (S : Rat) + reading f e s r d c (g * (T : Rat))) : T ≤ S := by
  by_cases k : f ≤ c
  · have p := reading_le (f := f) (c := c) (x := c) k (by grind) e s r d (g * (T : Rat))
    exact less_than_a_step hg hc (by grind)
  · have p := reading_le (f := f) (c := c) (x := f) (by grind) (by grind) e s r d (g * (T : Rat))
    exact less_than_a_step hg hf (by grind)

/-- **S3.** A side that is short of the multiple `A` by no more than two units in the last place, four in a row with
decimals, and by no more than the cap, is read as `A`. -/
theorem a_computed_side_is_read_as_its_multiple {f e s r d c b A : Rat} (h : A - b ≤ (r + d) * qabs A)
    (hc : A - b ≤ c) : A ≤ b + reading f e s r d c A := by
  have p : (r + d) * qabs A = r * qabs A + d * qabs A := by grind
  have k : A - b ≤ uncapped e s r d A := by unfold uncapped; grind
  have q := le_reading (f := f) k hc
  grind

/-! # S4: the activities on a side are those up to one multiple -/

/-- **S4.** `g·K` counts as on the side `b` and the next multiple does not.  Then a whole activity counts as on
it exactly where it is no more than `g·K`. -/
theorem taken_iff_read {g f e s r d c t b : Rat} {K : Int} (hg : 0 < g) (hf0 : 0 ≤ f) (hf : f ≤ g) (hc : c ≤ g)
    (hs : 0 ≤ s) (hst : s + d ≤ t) (hr : 0 ≤ r) (hrt : r + d ≤ t) (hd : 0 ≤ d) (ht1 : t ≤ 1)
    (hK : g * (K : Rat) ≤ b + reading f e s r d c (g * (K : Rat)))
    (hnext : b + reading f e s r d c (g * ((K + 1 : Int) : Rat)) < g * ((K + 1 : Int) : Rat)) (T : Int) :
    g * (T : Rat) ≤ b + reading f e s r d c (g * (T : Rat)) ↔ T ≤ K := by
  have hg0 : 0 ≤ g := by grind
  constructor
  · intro h
    by_cases c1 : T ≤ K
    · exact c1
    · exfalso
      have m := multiples_grow hg0 (show K + 1 ≤ T by omega)
      have k := stays_beyond hs hst hr hrt hd ht1 m hnext
      grind
  · intro h
    by_cases c1 : T = K
    · rw [c1]; exact hK
    · have m := multiples_grow hg0 (show T + 1 ≤ K by omega)
      rw [cast_succ] at m
      have p : g * ((T : Rat) + 1) = g * (T : Rat) + g := by grind
      have p1 := reading_le (x := g) hf hc e s r d (g * (K : Rat))
      have p2 := reading_nonneg (e := e) (s := s) (r := r) (d := d) (c := c) (a := g * (T : Rat)) hf0
      grind

/-! # S5: a side that is replaced by the multiple it is read as -/

/-- **S5.** The side `b` lies at `g·K` or below it by no more than the reading.  As it stands and moved to `g·K` it
takes the same whole activities, those up to `K`.  (`x` is the larger of `f` and `c`.) -/
theorem a_moved_side_takes_the_same {g f e s r d c t b x : Rat} {K : Int} (hg : 0 < g) (hf0 : 0 ≤ f) (hf : f ≤ x)
    (hc : c ≤ x) (hx : x < g) (hs : 0 ≤ s) (hst : s + d ≤ t) (hr : 0 ≤ r) (hrt : r + d ≤ t) (hd : 0 ≤ d) (ht1 : t ≤ 1)
    (hb : b ≤ g * (K : Rat)) (hK : g * (K : Rat) ≤ b + reading f e s r d c (g * (K : Rat))) (T : Int) :
    (g * (T : Rat) ≤ b + reading f e s r d c (g * (T : Rat)) ↔ T ≤ K) ∧
      (g * (T : Rat) ≤ g * (K : Rat) + reading f e s r d c (g * (T : Rat)) ↔ T ≤ K) := by
  have z : g * ((K + 1 : Int) : Rat) = g * (K : Rat) + g := by rw [cast_succ]; grind
  have p := reading_le hf hc e s r d (g * ((K + 1 : Int) : Rat))
  have p0 := reading_nonneg (e := e) (s := s) (r := r) (d := d) (c := c) (a := g * (K : Rat)) hf0
  refine ⟨?_, ?_⟩
  · exact taken_iff_read hg hf0 (by grind) (by grind) hs hst hr hrt hd ht1 hK (by grind) T
  · exact taken_iff_read hg hf0 (by grind) (by grind) hs hst hr hrt hd ht1 (by grind) (by grind) T

/-- **S5.** And so does every tolerance below a step: the one of the node LPs, of the presolve, of any engine. -/
theorem a_moved_side_is_read_alike {g x : Rat} (hg : 0 < g) (h0 : 0 ≤ x) (hx : x < g) (K T : Int) :
    g * (T : Rat) ≤ g * (K : Rat) + x ↔ T ≤ K := by
  constructor
  · exact less_than_a_step hg hx
  · intro h
    have m := multiples_grow (show 0 ≤ g by grind) h
    grind

/-! # S6: two sides without a multiple between them -/

/-- **S6.** `K` is what the upper side is read as and `L` what the lower one is; `K < L`: no whole activity counts as
on both. -/
theorem nothing_is_taken_between {upper lower : Int → Prop} {K L : Int} (hu : ∀ T, upper T ↔ T ≤ K)
    (hl : ∀ T, lower T ↔ L ≤ T) (h : K < L) (T : Int) : ¬ (upper T ∧ lower T) := by
  intro k
  have h1 := (hu T).mp k.1
  have h2 := (hl T).mp k.2
  omega

/-! # S7: where a side is read without knowing the activity -/

/-- **S7.** An activity `A` that is taken beyond the side `b`, with what its sum rounds by, `ρ`: its reading is no more
than the reading at |b| + h + ρ. -/
theorem the_reading_is_known_at_the_side {f e s r d c h b A ρ : Rat} (hs : 0 ≤ s) (hr : 0 ≤ r) (hd : 0 ≤ d)
    (hf : f ≤ h) (hc : c ≤ h) (hh : 0 ≤ h) (hρ : 0 ≤ ρ) (h1 : b ≤ A) (h2 : A ≤ b + (reading f e s r d c A + ρ)) :
    reading f e s r d c A ≤ reading f e s r d c (qabs b + h + ρ) := by
  have p := reading_le hf hc e s r d A
  have q : qabs A ≤ qabs (qabs b + h + ρ) := by unfold qabs; grind
  exact reading_grows hs hr hd q

/-! # S8: the final check -/

/-- What the final check measures a miss of the side `b` by. -/
def weight (b : Rat) : Rat := if qabs b ≤ 1 then 1 else qabs b

/-- **S8.** An activity within the reading misses the side by no more than the final check accepts. -/
theorem what_is_read_passes_the_final_check {f e s r d c q b A : Rat} (hfq : f ≤ q) (he : 2 * e ≤ 1) (hs : 0 ≤ s)
    (hsq : s + 2 * d ≤ q) (hd : 0 ≤ d) (hdr : d ≤ r) (hrq : 2 * (r + d) ≤ q) (hq1 : q ≤ 1) (h1 : b ≤ A)
    (h2 : A ≤ b + reading f e s r d c A) : A - b ≤ q * weight b := by
  have hq0 : 0 ≤ q := by grind
  have w1 : 1 ≤ weight b := by unfold weight; grind
  have w2 : qabs b ≤ weight b := by unfold weight; grind
  have a0 := qabs_nonneg A
  have b0 := qabs_nonneg b
  have near : qabs A ≤ qabs b + (A - b) := by unfold qabs; grind
  have m1 := Rat.mul_le_mul_of_nonneg_left w1 hq0
  have m2 := Rat.mul_le_mul_of_nonneg_left w2 hq0
  have k0 : reading f e s r d c A ≤ f ∨ reading f e s r d c A ≤ uncapped e s r d A := by unfold reading; grind
  rcases k0 with k | k
  · grind
  · by_cases j : r * qabs A ≤ millionth e s A
    · -- The millionth and d·|A|, which is no more than r·|A|: together at most 2·e ≤ 1, so |A| ≤ |b| + 1.
      have u1 : uncapped e s r d A = millionth e s A + d * qabs A := by unfold uncapped; grind
      have u2 : millionth e s A ≤ e := by unfold millionth; grind
      have u3 : millionth e s A ≤ s * extent A := by unfold millionth; grind
      have v := Rat.mul_le_mul_of_nonneg_right hdr a0
      have one : A - b ≤ 1 := by grind
      have x1 : extent A ≤ weight b := by unfold extent; grind
      have x2 : qabs A ≤ 2 * weight b := by grind
      have y1 := Rat.mul_le_mul_of_nonneg_left x1 hs
      have y2 := Rat.mul_le_mul_of_nonneg_left x2 hd
      have y3 := Rat.mul_le_mul_of_nonneg_right hsq (show 0 ≤ weight b by grind)
      have y4 : (s + 2 * d) * weight b = s * weight b + d * (2 * weight b) := by grind
      grind
    · -- Two units in the last place of A, and d·|A|: at most half of it, so |A| ≤ 2·|b|.
      have u1 : uncapped e s r d A = (r + d) * qabs A := by unfold uncapped; grind
      have half : r + d ≤ 1 / 2 := by grind
      have m3 := Rat.mul_le_mul_of_nonneg_right half a0
      have x1 : qabs A ≤ 2 * qabs b := by grind
      have m4 := Rat.mul_le_mul_of_nonneg_left x1 (show 0 ≤ r + d by grind)
      have m5 := Rat.mul_le_mul_of_nonneg_right hrq b0
      have m6 : (r + d) * (2 * qabs b) = 2 * (r + d) * qabs b := by grind
      grind

/-! # The numbers -/

/-- The reading with the numbers of the code, for a largest coefficient of 1 or more (so that min(1, largest) = 1), the
step `g` and a row of whole numbers: f = 10⁻⁷, e = 10⁻⁶, s = 0.99999·10⁻⁶, r = 2⁻⁵¹, d = 0, c = 0.49·g. -/
def ofTheCode (g a : Rat) : Rat :=
  reading (1 / 10000000) (1 / 1000000) (99999 / 100000000000) (1 / 2251799813685248) 0 (49 / 100 * g) a

/-- The same in a row with decimals: d = 2⁻⁵¹. -/
def inDecimals (g a : Rat) : Rat :=
  reading (1 / 10000000) (1 / 1000000) (99999 / 100000000000) (1 / 2251799813685248) (1 / 2251799813685248)
    (49 / 100 * g) a

/-- The hypotheses of the theorems above hold of these numbers, with t = 10⁻⁶, q = 0.999999·10⁻⁶ and, for W3, u up to
2²⁵ + 2 units of 2⁻⁵².  (f < g holds because a step is 10⁻⁶ or more: no power of ten above 10⁶ is tried.) -/
theorem the_numbers_meet_the_hypotheses :
    (99999 / 100000000000 : Rat) + 1 / 2251799813685248 ≤ 1 / 1000000 ∧
    (1 / 2251799813685248 : Rat) + 1 / 2251799813685248 ≤ 1 / 1000000 ∧
    (1 / 1000000 : Rat) + 33554434 / 4503599627370496 ≤ 1 ∧
    (1 / 10000000 : Rat) ≤ 999999 / 1000000000000 ∧ 2 * (1 / 1000000 : Rat) ≤ 1 ∧
    (99999 / 100000000000 : Rat) + 2 * (1 / 2251799813685248) ≤ 999999 / 1000000000000 ∧
    2 * ((1 / 2251799813685248 : Rat) + 1 / 2251799813685248) ≤ 999999 / 1000000000000 ∧
    (1 / 10000000 : Rat) < 1 / 1000000 ∧ (49 / 100 : Rat) < 1 := by
  decide +kernel

/-- **N1, the finding.** 0.57·10¹¹ as doubles multiply is 2⁻¹⁷ less than 5.7·10¹⁰: under 10⁷·x + 10⁷·y the points with
x + y = 5700 are taken, and those with x + y = 5701 are not. -/
theorem the_finding :
    (57000000000 : Rat) ≤ 57000000000 - 1 / 131072 + ofTheCode 10000000 57000000000 ∧
      ¬ (57010000000 : Rat) ≤ 57000000000 - 1 / 131072 + ofTheCode 10000000 57010000000 := by
  decide +kernel

/-- **N2, the eleven sides of item 62 (l)** as typed: four steps are taken where HiGHS answers 4, and are not where it
answers 3. -/
theorem the_table_of_HiGHS :
    (4 : Rat) ≤ 39999995 / 10000000 + ofTheCode 1 4 ∧
    ¬ (4 : Rat) ≤ 3999998 / 1000000 + ofTheCode 1 4 ∧
    ¬ (4 : Rat) ≤ 399999 / 100000 + ofTheCode 1 4 ∧
    (4000 : Rat) ≤ 39999999995 / 10000000 + ofTheCode 1000 4000 ∧
    ¬ (4000 : Rat) ≤ 399999992 / 100000 + ofTheCode 1000 4000 ∧
    ¬ (4000000 : Rat) ≤ 39999995 / 10 + ofTheCode 1000000 4000000 ∧
    (1492 / 10 : Rat) ≤ 149199999 / 1000000 + inDecimals (373 / 10) (1492 / 10) ∧
    ¬ (1492 / 10 : Rat) ≤ 14919999 / 100000 + inDecimals (373 / 10) (1492 / 10) ∧
    (200000020 : Rat) ≤ 2000000199999995 / 10000000 + ofTheCode 50000005 200000020 ∧
    ¬ (200000020 : Rat) ≤ 20000001999999 / 100000 + ofTheCode 50000005 200000020 ∧
    ¬ (200000020 : Rat) ≤ 200000019 + ofTheCode 50000005 200000020 := by
  decide +kernel

/-- **N3.** 900000·(2⁴⁰ + 1) is 32 more than the double nearest to it, a quarter of the distance between two doubles
there: such a side is read as the multiple.  One 1056 below the multiple is not. -/
theorem the_double_nearest_to_a_multiple :
    (989560464999300000 : Rat) ≤ 989560464999299968 + ofTheCode 1099511627777 989560464999300000 ∧
      ¬ (989560464999300000 : Rat) ≤ 989560464999298944 + ofTheCode 1099511627777 989560464999300000 := by
  decide +kernel

/-! # Refuted -/

/-- The reading before this repair: max(f, min(f + 10⁴·2⁻⁵²·|a|, 10⁻⁶)). -/
def before (a : Rat) : Rat :=
  if 1 / 10000000 + 625 / 281474976710656 * qabs a ≤ 1 / 1000000 then 1 / 10000000 + 625 / 281474976710656 * qabs a
  else 1 / 1000000

/-- **R1, REFUTED: the old reading keeps the points of a computed side.** From 2³³ on one unit in the last place is
more than 10⁻⁶. -/
theorem the_old_reading_lost_the_point :
    ¬ (57000000000 : Rat) ≤ 57000000000 - 1 / 131072 + before 57000000000 := by
  decide +kernel

/-- **R2, REFUTED: 10⁻⁷ reads 3.9999995 as HiGHS does.** -/
theorem a_tenth_of_a_millionth_is_not_what_HiGHS_reads :
    ¬ (4 : Rat) ≤ 39999995 / 10000000 + before 4 ∧ (4 : Rat) ≤ 39999995 / 10000000 + ofTheCode 1 4 := by
  decide +kernel

/-- **R3, REFUTED: two units in the last place need no cap.** At the whole side 2⁵² they are two whole units: a row
of step 1 would take the activity 2⁵² + 1.  With the cap it does not. -/
theorem two_units_alone_move_a_whole_side :
    (4503599627370497 : Rat) ≤ 4503599627370496 + 1 / 2251799813685248 * 4503599627370497 ∧
      ¬ (4503599627370497 : Rat) ≤ 4503599627370496 + ofTheCode 1 4503599627370497 := by
  decide +kernel

/-- **R4, REFUTED: the cap may be half a step.** The side 2⁵¹ + 1/2 is a double, and stands for "less than 2⁵¹ + 1";
with half a step it is read as 2⁵¹ + 1. -/
theorem half_a_step_reads_a_side_that_stands_between :
    (2251799813685249 : Rat) ≤ 2251799813685248 + 1 / 2 +
        reading (1 / 10000000) (1 / 1000000) (99999 / 100000000000) (1 / 2251799813685248) 0 (1 / 2) 2251799813685249 ∧
      ¬ (2251799813685249 : Rat) ≤ 2251799813685248 + 1 / 2 + ofTheCode 1 2251799813685249 := by
  decide +kernel

/-- **R5, REFUTED: 10⁻⁶ alone passes the final check at small sides.** At the side 1 − 10⁻⁶ the activity 1 misses it by
more than 0.999999·10⁻⁶, and an answer there would be refused at the end.  The reading of the code does not take
it. -/
theorem a_whole_millionth_is_refused_at_a_side_of_one :
    ¬ (1 : Rat) - (1 - 1 / 1000000) ≤ 999999 / 1000000000000 * weight (1 - 1 / 1000000) ∧
      ¬ (1 : Rat) ≤ 1 - 1 / 1000000 + ofTheCode 1 1 := by
  decide +kernel

end SideReading

#print axioms SideReading.reading_grows
#print axioms SideReading.reading_grows_slowly
#print axioms SideReading.beyond_the_reading_stays_beyond
#print axioms SideReading.a_multiple_stays
#print axioms SideReading.a_computed_side_is_read_as_its_multiple
#print axioms SideReading.taken_iff_read
#print axioms SideReading.a_moved_side_takes_the_same
#print axioms SideReading.a_moved_side_is_read_alike
#print axioms SideReading.nothing_is_taken_between
#print axioms SideReading.the_reading_is_known_at_the_side
#print axioms SideReading.what_is_read_passes_the_final_check
#print axioms SideReading.the_numbers_meet_the_hypotheses
#print axioms SideReading.the_finding
#print axioms SideReading.the_table_of_HiGHS
#print axioms SideReading.the_double_nearest_to_a_multiple
#print axioms SideReading.the_old_reading_lost_the_point
#print axioms SideReading.a_tenth_of_a_millionth_is_not_what_HiGHS_reads
#print axioms SideReading.two_units_alone_move_a_whole_side
#print axioms SideReading.half_a_step_reads_a_side_that_stands_between
#print axioms SideReading.a_whole_millionth_is_refused_at_a_side_of_one
