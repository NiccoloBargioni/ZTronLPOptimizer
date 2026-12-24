/-
  CancellingEnds.lean: what the end of a column is known to that rule M1 computes from a row of large numbers
  (SPECIFICATION-v0.2.md §7.3; `PresolveWorkspace.tighten`, `PresolveRules+EndDoubt.swift`). Repair of the findings
  `theDefaultSearchFindsTheOptimumBehindASideOfEightyMillion` and `theDefaultSearchFindsThePointBehindSidesOfBillions`.
  "The code" below is the rule in mode `.boundsOnly`, the one of the default search. In mode `.reduceMILP` the rule still
  writes the plain ends that R1 to R3 refute (`LargeSidesRepairFindingTests.theOptimumIsKeptWhereColumnsLeave`).

  A row `a·v + Σ_j w_j·x_j ≥ b` gives v the end `(b − Σ_j T_j)/a`, T_j the largest that term j can be over the bounds of the
  run. The row was typed in decimals and is stored in doubles: every stored number is within `u = 2⁻⁵³` of the typed one,
  relatively (`Near`, as in SideRounding.lean). A bound that the run computed itself lies inside the true one by at most e_j.

  S1  `term_of_a_typed_bound`, `term_of_a_computed_bound`: a typed term is above the stored T_j by at most `(2u + u²)·|T_j|`,
      or `u·|T_j| + (1 + u)·|w_j|·e_j` behind a computed bound.
  S2  `end_moved_out_is_not_inside`: with D the sum of those and of the side's rounding, the end moved out until
      `a·o ≤ N − D − 2u(|N| + D)`, N the computed numerator, cuts off no point of the TYPED row. The same for a negative
      entry and for an upper side (`…_of_a_negative_entry`, `end_of_an_upper_side`).
  S3  `four_units_cover`: that is at most `4u·S + I`, S the sizes of the terms that were rounded, with the side and the own
      term, and I = Σ|w_j|·e_j; so at most 4 units in the last place of S (`last_place`), and I: what the code takes.
  S4  `whole_value_kept`: an integer column's end, moved out by its doubt and THEN rounded inward with the snap s, keeps every
      whole value that misses the typed row by no more than the snap is for. The tolerance and the rounding add up.
  S5  `inside_ends_add_up`: an end handed on as it was computed, inside by e, asks the next row for `|w|·e` more.
      `handed_on_moves_no_row_by_more`: inside by e ≤ t/r, r the column's largest entry, it moves no row by more than t.
      `moved_end_lies_outside_by_both`, `outside_ends_fade`: an end moved out by the e it may be inside by lies outside by at
      most e and what the plain one may be outside by; behind an entry w it is worth `|w|` times that to the next end, so down
      a chain of entries below 1 the ends are known well enough again.
  S6  `exact_numbers_ask_for_nothing`: where nothing was rounded the plain end is the right one, at any size.
      `six_places_are_told_apart`: the code reads a stored number as exact when it is a multiple of 8192 of its units; a
      number below 2³⁴ typed with at most six decimal places that was rounded is never one.
  S7  `the_row_alone_leaves_the_column_open`: an engine that holds bounds to ε reads the end of a column from its row to
      ε·|g|/|a| and no better, a its entry and g the largest of the row. In `3000·y − 0.0001·x = −12000.000399` that is 3 on a
      column of [0, 4]: x ≥ 3.99 is gone behind a y that misses −4 by 1.2·10⁻¹⁰ (`the_model_beside_seed_1305`).
      `a_stop_moves_a_bound_by_no_more_than_the_tolerance`: the end moved out handed on, at most ε·|g|/|a| from the true one: a
      point that stops on it holds the row, with the column of the entry g at most ε over its bound.
  S8  `a_stop_beyond_a_better_known_end_misses_its_row`: where another row gives the column an end t, and the end that stands
      lies g beyond t as far out as that row's numbers leave it, a point that stops there misses that row by a·g at least,
      whatever its other columns do. The code takes an end that was handed on moved out back to the bound of the model where
      a·g is more than a point may miss that row by (`takeBackEnds`). Seed 20 032: 2025 · 1.5e-9 = 3.0e-6 against the 2.33e-6
      that the rule for incumbents allows there (`the_stop_of_seed_20032_misses_row_3`).
  REFUTED
  R1  "the end nearest to the quotient": seed 43507, `0.1·x − 0.001·z = 77699999.998`. x ≥ 777000000 as doubles give it lies
      inside the end over the stored numbers, and the next row over it gives z ≥ 2.00000405, rounded to 3. The point
      (777000000, 2) holds the row exactly (`nearest_end_cuts_off_the_point`).
  R2  "exact arithmetic on the stored numbers is enough": with x ≥ 777000000 typed, the stored row gives z ≥ 2.0000084
      without any rounding, and 3 again (`outward_on_the_stored_numbers_is_not_enough`).
  R3  "a larger snap is enough": 1e-6, the largest there is, gives 3 too (`the_largest_snap_is_not_enough`).
      With the doubt of S3 the same end is 1.99994 and the value 2 stays (`the_doubt_keeps_the_point`).
  R4  "the end moved out may always be handed to the engine as a bound": with the other columns at their bounds a stop on it
      misses the row by D and gains c·D/a, whatever c is (`a_stop_on_the_moved_end`). What holds is that it misses the row by
      no more than |a| times what the end was moved by (`a_stop_misses_the_row_by_no_more_than_its_distance`).
      So the code keeps such an end to itself, and hands on the column's old bound, where the row shows it to the engine as well
      (ε·|g|/|a| at most a thousandth) or where |a| times what the end was moved by is more than ε in the units of the row,
      ε·min(1, |g|); elsewhere it hands on the end moved out (S7), until another row holds the column more exactly (S8). ε is
      the feasibility tolerance of the search, 1e-7: the rule for incumbents (`IncumbentRule.admits`) lets a point miss a row
      by that much in the row's units, so a point that stopped on the end is still taken. The checker's 1e-6 of a side is not
      leaned on. What a stop on such an end costs in the OTHER rows of the column is not bounded here (seed 20 206, an
      objective 2.9e-6 off: `LargeSidesRepairSearchFindingTests`).

  Where the claims stop: exact arithmetic over Rat. That a stored number is within u of the typed one is a hypothesis (a number
  that the caller computed in doubles is taken as typed). S3 asks for `4·I ≤ S`; where the ends that are read are known worse
  than to a quarter of the terms the code's doubt is short by a few u of itself. Nothing about doubles: that the code's
  numerator is within a unit of the exact one, and its quotient, are not here. Not that the Swift code meets the hypotheses.
  Self-contained, core Lean only, no imports; numbers by `decide +kernel`. Section 0 is copied from SideRounding.lean and
  BoundTightening.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean CancellingEnds.lean
-/

namespace CancellingEnds

/-! # 0. Copied from SideRounding.lean and BoundTightening.lean -/

variable {n : Nat}

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j + g j) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 + 0; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

theorem sumN_mul : ∀ (n : Nat) (k : Rat) (f : Fin n → Rat),
    sumN n (fun j => k * f j) = k * sumN n f := by
  intro n
  induction n with
  | zero => intro k f; simp [sumN]
  | succ n ih =>
    intro k f
    simp only [sumN]
    rw [ih k (fun i => f i.castSucc)]
    grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

/-- Termwise `≤` gives `≤` of the sums. -/
theorem sumN_le : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) → sumN n f ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; exact Rat.le_refl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    grind

theorem sumN_nonneg {f : Fin n → Rat} (h : ∀ j, 0 ≤ f j) : 0 ≤ sumN n f := by
  have h1 := sumN_le n (fun _ => 0) f h
  rw [sumN_zero] at h1
  exact h1

theorem ite_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem ite_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬ c) :
    (if c then a else b) = b := by simp [h]

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; exact ite_neg (by grind)

theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · exact ite_pos h1
  · rw [ite_neg h1]; grind

theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by
  rcases (show 0 ≤ q ∨ q ≤ 0 by grind) with h | h
  · rw [qabs_of_nonneg h, qabs_of_nonpos (show -q ≤ 0 by grind)]; grind
  · rw [qabs_of_nonpos h, qabs_of_nonneg (show 0 ≤ -q by grind)]

theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

theorem qabs_le {q b : Rat} (h1 : q ≤ b) (h2 : -q ≤ b) : qabs q ≤ b := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

theorem qabs_add_le (a b : Rat) : qabs (a + b) ≤ qabs a + qabs b := by
  have h1 := le_qabs a
  have h2 := le_qabs b
  exact qabs_le (by grind) (by grind)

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

/-- The stored number `p` is within `u` of the typed number `q`, relatively. -/
def Near (u p q : Rat) : Prop := qabs (p - q) ≤ u * qabs p

instance (u p q : Rat) : Decidable (Near u p q) := by unfold Near; infer_instance

/-- The coefficient within `u` and the value moved by at most `u` of itself: the term moves by at most `2u + u²` of itself. -/
theorem typed_term {a a' x z u : Rat} (hu : 0 ≤ u) (ha : Near u a a') (hx : qabs (x - z) ≤ u * qabs z) :
    qabs (a * z - a' * x) ≤ (2 * u + u * u) * qabs (a * z) := by
  unfold Near at ha
  have e : a * z - a' * x = a * (z - x) + (a - a') * x := by grind
  have h1 := qabs_add_le (a * (z - x)) ((a - a') * x)
  rw [qabs_mul, qabs_mul] at h1
  have h2 : qabs (z - x) = qabs (x - z) := by rw [← qabs_neg]; congr 1; grind
  have h3 : qabs x ≤ (1 + u) * qabs z := by
    have := qabs_add_le z (x - z)
    have e2 : z + (x - z) = x := by grind
    rw [e2] at this; grind
  have h4 := Rat.mul_le_mul_of_nonneg_left hx (qabs_nonneg a)
  have h5 := Rat.mul_le_mul_of_nonneg_left h3 (qabs_nonneg (a - a'))
  have h6 := Rat.mul_le_mul_of_nonneg_left ha (show 0 ≤ (1 + u) * qabs z from
    Rat.mul_nonneg (by grind) (qabs_nonneg z))
  rw [e, qabs_mul a z]
  rw [h2] at h1
  grind

/-- `T` is below `2⁵³` of its units in the last place, so `4u·T` with `u = 2⁻⁵³` is at most 4 units. -/
theorem last_place {T w : Rat} (h : T ≤ 2 ^ 53 * w) : 4 * (1 / 2 ^ 53) * T ≤ 4 * w := by
  have := Rat.mul_le_mul_of_nonneg_left h (show (0 : Rat) ≤ 4 * (1 / 2 ^ 53) by decide +kernel)
  have e : (4 * (1 / 2 ^ 53) : Rat) * (2 ^ 53 * w) = 4 * w := by
    have : (4 * (1 / 2 ^ 53) : Rat) * 2 ^ 53 = 4 := by decide +kernel
    grind
  grind

/-- c is the ceiling of q. -/
def IsCeil (c : Int) (q : Rat) : Prop := q ≤ (c : Rat) ∧ (c : Rat) - 1 < q

instance (c : Int) (q : Rat) : Decidable (IsCeil c q) := by unfold IsCeil; infer_instance

theorem int_le_of_sub_one_lt {c z : Int} (h : (c : Rat) - 1 < (z : Rat)) : c ≤ z := by
  have h1 : ((c - 1 : Int) : Rat) < ((z : Int) : Rat) := by
    rw [Rat.intCast_sub]; exact h
  have := Rat.intCast_lt_intCast.mp h1
  omega

/-! # S1. What one term of a row is known to -/

/-- The other way round: `Near` measures from the stored number. -/
theorem near_flip {u p q : Rat} (h : Near u p q) : qabs (q - p) ≤ u * qabs p := by
  unfold Near at h
  have e := qabs_neg (p - q)
  have e2 : -(p - q) = q - p := by grind
  rw [e2] at e
  rw [e]
  exact h

/-- A row and the same row with every sign turned are known equally well. -/
theorem near_neg {u p q : Rat} (h : Near u p q) : Near u (-p) (-q) := by
  unfold Near at h ⊢
  have e := qabs_neg (p - q)
  have e2 : -(p - q) = -p - -q := by grind
  have e3 := qabs_neg p
  rw [e2] at e
  rw [e, e3]
  exact h

/-- The bound `h` on the side where the term is largest: the upper one for an entry `w ≥ 0`, the lower one for `w ≤ 0`. -/
theorem term_at_its_bound {w h x : Rat} (hx : (0 ≤ w ∧ x ≤ h) ∨ (w ≤ 0 ∧ h ≤ x)) : w * x ≤ w * h := by
  rcases hx with ⟨h1, h2⟩ | ⟨h1, h2⟩
  · exact Rat.mul_le_mul_of_nonneg_left h2 h1
  · have h3 := Rat.mul_le_mul_of_nonneg_left h2 (show 0 ≤ -w by grind)
    grind

/-- **S1, behind a typed bound.** Entry and bound each within `u` of the typed ones: the typed term is above the stored one at
its bound by at most `(2u + u²)` of its size. -/
theorem term_of_a_typed_bound {w w' h h' x u : Rat} (hu : 0 ≤ u) (hw : Near u w w') (hh : Near u h h')
    (hx : (0 ≤ w' ∧ x ≤ h') ∨ (w' ≤ 0 ∧ h' ≤ x)) : w' * x ≤ w * h + (2 * u + u * u) * qabs (w * h) := by
  have h1 := term_at_its_bound hx
  have h2 := typed_term hu hw (near_flip hh)
  have h3 := le_qabs (w * h - w' * h')
  grind

/-- **S1, behind a computed bound.** The bound `h` lies inside the true one by at most `e`: that asks for `|w|·e` more. -/
theorem term_of_a_computed_bound {w w' h x e u : Rat} (hw : Near u w w') (he : 0 ≤ e)
    (hx : (0 ≤ w' ∧ x ≤ h + e) ∨ (w' ≤ 0 ∧ h - e ≤ x)) :
    w' * x ≤ w * h + u * qabs (w * h) + (1 + u) * (qabs w * e) := by
  have h1 : w' * x ≤ w' * h + qabs w' * e := by
    rcases hx with ⟨h1, h2⟩ | ⟨h1, h2⟩
    · have h3 := Rat.mul_le_mul_of_nonneg_left h2 h1
      rw [qabs_of_nonneg h1]; grind
    · have h3 := Rat.mul_le_mul_of_nonneg_left h2 (show 0 ≤ -w' by grind)
      rw [qabs_of_nonpos h1]; grind
  have hf := near_flip hw
  have h2 : qabs w' ≤ (1 + u) * qabs w := by
    have a := qabs_add_le w (w' - w)
    have b : w + (w' - w) = w' := by grind
    rw [b] at a
    grind
  have h3 := Rat.mul_le_mul_of_nonneg_left h2 he
  have h4 := Rat.mul_le_mul_of_nonneg_left hf (qabs_nonneg h)
  have h5 := le_qabs ((w' - w) * h)
  rw [qabs_mul (w' - w) h] at h5
  rw [qabs_mul w h]
  grind

/-! # S2. The end that the row gives -/

/-- **S2, the own entry.** `a·x` is known from `a'·x` to `2u` of what stands on the other side, whatever `x` is. -/
theorem own_term {a a' x u N D : Rat} (hu0 : 0 ≤ u) (hu : 2 * u ≤ 1) (ha : Near u a a') (hD : 0 ≤ D)
    (h : N - D ≤ a' * x) : N - D - 2 * u * (qabs N + D) ≤ a * x := by
  have hf := near_flip ha
  have h1 := le_qabs ((a' - a) * x)
  rw [qabs_mul (a' - a) x] at h1
  have h2 := Rat.mul_le_mul_of_nonneg_left hf (qabs_nonneg x)
  have h3 := qabs_mul a x
  have h4 := le_qabs N
  have h5 : N - D ≤ a * x + u * qabs (a * x) := by rw [h3]; grind
  have hQ : 0 ≤ qabs N + D := by have := qabs_nonneg N; grind
  rcases (show 0 ≤ a * x ∨ a * x ≤ 0 by grind) with hs | hs
  · rw [qabs_of_nonneg hs] at h5
    apply Classical.byContradiction
    intro hc
    have h6 := Rat.mul_nonneg hu0 hQ
    have h7 := Rat.mul_nonneg hu0 (show 0 ≤ (qabs N + D) - a * x by grind)
    grind
  · rw [qabs_of_nonpos hs] at h5
    have h6 := Rat.mul_nonneg (show 0 ≤ 1 / 2 - u by grind) (show 0 ≤ -(a * x) by grind)
    have h7 := Rat.mul_nonneg hu0 (show 0 ≤ 2 * (qabs N + D) + a * x by grind)
    grind

/-- What a lower side leaves for the own term: `T_j` the stored terms at their bounds, `d_j` and `db` what they and the side
are known to. -/
theorem numerator {w' x T d : Fin n → Rat} {a' b b' db v : Rat} (hrow : b' ≤ a' * v + dot w' x) (hb : b ≤ b' + db)
    (ht : ∀ j, w' j * x j ≤ T j + d j) : (b - sumN n T) - (db + sumN n d) ≤ a' * v := by
  have h1 := sumN_le n (fun j => w' j * x j) (fun j => T j + d j) ht
  have h2 := sumN_add n T d
  rw [h2] at h1
  unfold dot at hrow
  grind

/-- **S2.** `v` any value the typed row `b' ≤ a'·v + w'·x` admits, `o` the end moved out: `o ≤ v`. -/
theorem end_moved_out_is_not_inside {w' x T d : Fin n → Rat} {a a' b b' db v o u : Rat} (hu0 : 0 ≤ u) (hu : 2 * u ≤ 1)
    (ha : Near u a a') (hpos : 0 < a) (hrow : b' ≤ a' * v + dot w' x) (hb : b ≤ b' + db)
    (ht : ∀ j, w' j * x j ≤ T j + d j) (hD : 0 ≤ db + sumN n d)
    (ho : a * o ≤ (b - sumN n T) - (db + sumN n d) - 2 * u * (qabs (b - sumN n T) + (db + sumN n d))) : o ≤ v := by
  have h1 := own_term hu0 hu ha hD (numerator hrow hb ht)
  apply Classical.byContradiction
  intro hc
  have h2 := Rat.mul_pos hpos (show 0 < o - v by grind)
  grind

/-- **S2, a negative entry.** The same side bounds `v` from above. -/
theorem end_moved_out_is_not_inside_of_a_negative_entry {w' x T d : Fin n → Rat} {a a' b b' db v o u : Rat} (hu0 : 0 ≤ u)
    (hu : 2 * u ≤ 1) (ha : Near u a a') (hneg : a < 0) (hrow : b' ≤ a' * v + dot w' x) (hb : b ≤ b' + db)
    (ht : ∀ j, w' j * x j ≤ T j + d j) (hD : 0 ≤ db + sumN n d)
    (ho : a * o ≤ (b - sumN n T) - (db + sumN n d) - 2 * u * (qabs (b - sumN n T) + (db + sumN n d))) : v ≤ o := by
  have h1 := own_term hu0 hu ha hD (numerator hrow hb ht)
  apply Classical.byContradiction
  intro hc
  have h2 := Rat.mul_pos (show 0 < -a by grind) (show 0 < v - o by grind)
  grind

/-- **S2, an upper side.** `T_j` are then the least values of the terms. -/
theorem end_of_an_upper_side {w' x T d : Fin n → Rat} {a a' b b' db v o u : Rat} (hu0 : 0 ≤ u) (hu : 2 * u ≤ 1)
    (ha : Near u a a') (hpos : 0 < a) (hrow : a' * v + dot w' x ≤ b') (hb : b' ≤ b + db)
    (ht : ∀ j, T j ≤ w' j * x j + d j) (hD : 0 ≤ db + sumN n d)
    (ho : (b - sumN n T) + (db + sumN n d) + 2 * u * (qabs (b - sumN n T) + (db + sumN n d)) ≤ a * o) : v ≤ o := by
  have h1 := sumN_le n T (fun j => w' j * x j + d j) ht
  have h2 := sumN_add n (fun j => w' j * x j) d
  rw [h2] at h1
  unfold dot at hrow
  have h3 : -(b - sumN n T) - (db + sumN n d) ≤ -a' * v := by grind
  have h4 := own_term hu0 hu (near_neg ha) hD h3
  rw [qabs_neg (b - sumN n T)] at h4
  apply Classical.byContradiction
  intro hc
  have h5 := Rat.mul_pos hpos (show 0 < v - o by grind)
  grind

/-! # S3. What the code takes covers it -/

/-- **S3.** `s_j` the size of term j where something in it was rounded, `i_j = |w_j|·e_j`, `N` the numerator. The whole doubt of
S2 is at most `4u·S + I`. -/
theorem four_units_cover {s i d : Fin n → Rat} {u b N db S I : Rat} (hu0 : 0 ≤ u) (hu : 16 * u ≤ 1) (hs : ∀ j, 0 ≤ s j)
    (hi : ∀ j, 0 ≤ i j) (hd : ∀ j, d j ≤ (2 * u + u * u) * s j + (1 + u) * i j) (hdb : db ≤ u * qabs b)
    (hS : S = qabs b + sumN n s + qabs N) (hI : I = sumN n i) (hsmall : 4 * I ≤ S) :
    (db + sumN n d) + 2 * u * (qabs N + (db + sumN n d)) ≤ 4 * u * S + I := by
  have h1 := sumN_le n d (fun j => (2 * u + u * u) * s j + (1 + u) * i j) hd
  have h2 : sumN n (fun j => (2 * u + u * u) * s j + (1 + u) * i j) = (2 * u + u * u) * sumN n s + (1 + u) * sumN n i := by
    rw [sumN_add, sumN_mul, sumN_mul]
  rw [h2] at h1
  have hB := qabs_nonneg b
  have hN := qabs_nonneg N
  have hs' := sumN_nonneg hs
  have hi' := sumN_nonneg hi
  have k1 := Rat.mul_nonneg hu0 hB
  have k2 := Rat.mul_nonneg hu0 hs'
  have k3 := Rat.mul_nonneg hu0 hi'
  have k4 := Rat.mul_nonneg hu0 hN
  have l1 := Rat.mul_nonneg (show 0 ≤ 1 - 16 * u by grind) k1
  have l2 := Rat.mul_nonneg (show 0 ≤ 1 - 16 * u by grind) k2
  have l3 := Rat.mul_nonneg (show 0 ≤ 1 - 16 * u by grind) k3
  have l4 := Rat.mul_nonneg hu0 l2
  have l5 := Rat.mul_nonneg hu0 (show 0 ≤ S - 4 * I by grind)
  have h3 : db + sumN n d ≤ u * qabs b + ((2 * u + u * u) * sumN n s + (1 + u) * sumN n i) := by grind
  have h4 := Rat.mul_le_mul_of_nonneg_left h3 (show 0 ≤ 1 + 2 * u by grind)
  subst hS
  subst hI
  grind

/-! # S4. A whole value -/

/-- **S4.** The whole value `z` misses the typed row by at most `t`, and the snap is worth `t` in the row. The end moved out by
its doubt first and rounded inward with the snap then leaves `z` in. -/
theorem whole_value_kept {w' x T d : Fin n → Rat} {a a' b b' db o s t u : Rat} {z c : Int} (hu0 : 0 ≤ u) (hu : 2 * u ≤ 1)
    (ha : Near u a a') (hpos : 0 < a) (ht0 : 0 ≤ t) (hrow : b' - t ≤ a' * (z : Rat) + dot w' x) (hb : b ≤ b' + db)
    (ht : ∀ j, w' j * x j ≤ T j + d j) (hD : 0 ≤ db + sumN n d)
    (ho : a * o ≤ (b - sumN n T) - (db + sumN n d) - 2 * u * (qabs (b - sumN n T) + (db + sumN n d)))
    (hs : (1 + 2 * u) * t ≤ a * s) (hc : IsCeil c (o - s)) : c ≤ z := by
  have hb2 : b ≤ (b' - t) + (db + t) := by grind
  have hD2 : 0 ≤ (db + t) + sumN n d := by grind
  have ho2 : a * (o - s) ≤ (b - sumN n T) - ((db + t) + sumN n d)
      - 2 * u * (qabs (b - sumN n T) + ((db + t) + sumN n d)) := by grind
  have h := end_moved_out_is_not_inside hu0 hu ha hpos hrow hb2 ht hD2 ho2
  apply int_le_of_sub_one_lt
  have h2 := hc.2
  grind

/-! # S5. An end that is handed on as it was computed -/

/-- **S5.** `o ≤ v` the end moved out, `p` the plain one, inside it by at most `e`. The next row reads `p` as the bound of a
column with entry `w`, and asks for `|w|·e` more. -/
theorem inside_ends_add_up {w w' p o v e u : Rat} (hw : Near u w w') (he : 0 ≤ e) (hneg : w' ≤ 0) (h : o ≤ v)
    (hp : p - e ≤ o) : w' * v ≤ w * p + u * qabs (w * p) + (1 + u) * (qabs w * e) :=
  term_of_a_computed_bound hw he (Or.inr ⟨hneg, by grind⟩)

/-- **S5.** No entry of the column is larger than `r` and the end is inside by `e` with `r·e ≤ t`: no row moves by more than
`t`. -/
theorem handed_on_moves_no_row_by_more {w e r t : Rat} (hw : qabs w ≤ r) (he : 0 ≤ e) (h : r * e ≤ t) : qabs w * e ≤ t := by
  have h1 := Rat.mul_nonneg he (show 0 ≤ r - qabs w by grind)
  grind

/-- **S5.** `t` the true lower end, `p` the plain one, inside by at most `i` and outside by at most `o`, `w` the one moved out:
it cuts nothing off and lies outside by at most `i + o`. -/
theorem moved_end_lies_outside_by_both {p t i o w : Rat} (h1 : p - t ≤ i) (h2 : t - p ≤ o) (hw : w = p - i) :
    w ≤ t ∧ t - w ≤ i + o := by
  subst hw
  constructor <;> grind

/-- **S5.** The next row reads an end that is out by at most `o` behind the entry `c`, with its own entry 1: what it gives is
out by at most `|c|·o`. -/
theorem outside_ends_fade {c p t o : Rat} (h1 : p ≤ t) (h2 : t - p ≤ o) : qabs (c * t - c * p) ≤ qabs c * o := by
  have h3 : c * t - c * p = c * (t - p) := by grind
  rw [h3, qabs_mul, qabs_of_nonneg (show 0 ≤ t - p by grind)]
  exact Rat.mul_le_mul_of_nonneg_left h2 (qabs_nonneg c)

/-! # S6. Exact numbers -/

/-- **S6.** Nothing in the row was rounded: the plain end is the right one, at any size. -/
theorem exact_numbers_ask_for_nothing {w x T : Fin n → Rat} {a b v o : Rat} (hpos : 0 < a) (hrow : b ≤ a * v + dot w x)
    (ht : ∀ j, w j * x j ≤ T j) (ho : a * o = b - sumN n T) : o ≤ v := by
  have h1 := sumN_le n (fun j => w j * x j) T ht
  unfold dot at hrow
  apply Classical.byContradiction
  intro hc
  have h2 := Rat.mul_pos hpos (show 0 < o - v by grind)
  grind

/-- **S6.** A number typed as `m/10⁶` and a multiple `k/(64·P)`, P a power of two, of 8192 units in the last place, so with a
unit of `1/(64·P·8192)` (a number below 2³⁴ has such a unit). If the second is the first rounded they are half a unit apart at
most, which times `2·8192·64·15625·P` is `2·8192·|m·P − 15625·k| ≤ 15625`; so `q = m·P − 15625·k` is 0 and the two are one
number. -/
theorem six_places_are_told_apart {q : Int} (h1 : 2 * 8192 * q ≤ 15625) (h2 : -15625 ≤ 2 * 8192 * q) : q = 0 := by
  omega

/-! # S7. An end that its row does not show to an engine -/

/-- **S7.** The row `a·x + g·y + s = m`, `s` what its other terms give. The bound `k` of `y` gives `x` the end `v`. With `y` over
its bound by `ε` the row holds at `x = v − δ` as well, `a·δ = g·ε`. -/
theorem the_row_alone_leaves_the_column_open {a g v k s m δ ε : Rat} (hv : a * v + g * k + s = m) (hd : a * δ = g * ε) :
    a * (v - δ) + g * (k + ε) + s = m := by
  have h1 : a * (v - δ) = a * v - a * δ := by grind
  have h2 : g * (k + ε) = g * k + g * ε := by grind
  rw [h1, h2]
  grind

/-- **S7.** `o` the end that is handed on, no further than `d` from `v`, with `|a|·d ≤ ε·|g|`. A point that stops on it and holds
the row has `y` no more than `ε` over its bound. -/
theorem a_stop_moves_a_bound_by_no_more_than_the_tolerance {a g v o k y s m d ε : Rat} (hg : 0 < qabs g)
    (hv : a * v + g * k + s = m) (ho : a * o + g * y + s = m) (hd : qabs (v - o) ≤ d) (hr : qabs a * d ≤ ε * qabs g) :
    qabs (y - k) ≤ ε := by
  have h1 : g * (y - k) = a * (v - o) := by grind
  have h2 : qabs g * qabs (y - k) = qabs a * qabs (v - o) := by rw [← qabs_mul, ← qabs_mul, h1]
  have h3 : qabs a * qabs (v - o) ≤ qabs a * d := Rat.mul_le_mul_of_nonneg_left hd (qabs_nonneg a)
  apply Classical.byContradiction
  intro hc
  have h4 := Rat.mul_pos hg (show 0 < qabs (y - k) - ε by grind)
  have h5 : qabs g * (qabs (y - k) - ε) = qabs g * qabs (y - k) - ε * qabs g := by grind
  rw [h5, h2] at h4
  grind

/-- **S7, the model beside seed 1305.** With `y ≥ −4` the row `3000·y − x/10000 = −12000.000399` leaves `x ≥ 3.99`. At `x = 299/75`,
3.98667, it holds with y below −4 by 1/(9·10⁹), which is 1.2 thousandths of the tolerance 10⁻⁷ at most. -/
theorem the_model_beside_seed_1305 :
    (3000 * (-4) - 1 / 10000 * (399 / 100) : Rat) = -(12000 + 399 / 1000000) ∧
      (3000 * (-4 - 1 / 9000000000) - 1 / 10000 * (299 / 75) : Rat) = -(12000 + 399 / 1000000) ∧
      (1 / 9000000000 : Rat) < 12 / 100000000000 := by
  decide +kernel

/-! # REFUTED. Seed 43507 of the family of ReviewMPR03Group -/

/-- 0.1 as it is stored. -/
def A : Rat := 3602879701896397 / 36028797018963968
/-- 0.001 as it is stored. -/
def W : Rat := 1152921504606847 / 1152921504606846976
/-- 77699999.998 as it is stored. -/
def B : Rat := 2607179366332891 / 33554432

/-- The three are what they are taken for. -/
theorem the_stored_numbers_are_near :
    Near (1 / 2 ^ 53) A (1 / 10) ∧ Near (1 / 2 ^ 53) W (1 / 1000) ∧ Near (1 / 2 ^ 53) B (77699999998 / 1000) := by
  decide +kernel

/-- **R1.** `(x, z) = (777000000, 2)` holds `0.1·x − 0.001·z = 77699999.998` exactly. Over `z ≥ 2` the stored row gives x an end
below the double 777000000 that the run wrote; over that end the numerator in doubles is `77700000 − B`, and z, whose value is
2, gets 3. -/
theorem nearest_end_cuts_off_the_point :
    (1 / 10 * 777000000 - 1 / 1000 * 2 : Rat) = 77699999998 / 1000 ∧ B + W * 2 < A * 777000000 ∧
      IsCeil 3 ((77700000 - B) / W - 1 / 10000000) := by
  decide +kernel

/-- **R2.** Stored numbers within 2⁻⁵³ of the typed ones, a bound `x ≥ X` that a double holds, exact arithmetic: the stored row
gives the whole column one more than the typed row allows. -/
theorem outward_on_the_stored_numbers_is_not_enough :
    ∃ (a a' w w' b b' : Rat) (X z : Int), Near (1 / 2 ^ 53) a a' ∧ Near (1 / 2 ^ 53) w w' ∧ Near (1 / 2 ^ 53) b b' ∧
      a' * (X : Rat) - w' * (z : Rat) = b' ∧ IsCeil (z + 1) ((a * (X : Rat) - b) / w - 1 / 10000000) :=
  ⟨A, 1 / 10, W, 1 / 1000, B, 77699999998 / 1000, 777000000, 2, by decide +kernel⟩

/-- **R3.** The largest snap the rule has, 1e-6, does no better. -/
theorem the_largest_snap_is_not_enough : IsCeil 3 ((A * 777000000 - B) / W - 1 / 1000000) := by
  decide +kernel

/-- **R3, repaired.** The same end moved out by `4u·S` over the entry, S the side, the term and the numerator: 2 stays. -/
theorem the_doubt_keeps_the_point :
    IsCeil 2 ((A * 777000000 - B) / W
      - 4 * (1 / 2 ^ 53) * (B + A * 777000000 + (A * 777000000 - B)) / W - 1 / 10000000) := by
  decide +kernel

/-- **R4.** `v` the row's end, `o` the end moved out by the doubt `D`: a point that stops on `o` misses the row by `D`, and an
objective `c·v` is off by `c·D/a`. An engine whose tolerance is above `D` may stop there. -/
theorem a_stop_on_the_moved_end {a c v o N D : Rat} (hv : a * v = N) (ho : a * o = N - D) :
    N - a * o = D ∧ a * (c * v - c * o) = c * D := by
  constructor
  · grind
  · have h1 : a * (c * v - c * o) = c * (a * v) - c * (a * o) := by grind
    rw [h1, hv, ho]
    grind

/-- **R4, what holds.** `v` the row's end with the other columns at their bounds: a point that stops on `o`, no further than `d`
from it, misses the row by at most `|a|·d`. -/
theorem a_stop_misses_the_row_by_no_more_than_its_distance {a v o N d : Rat} (hv : a * v = N) (hd : qabs (v - o) ≤ d) :
    qabs (N - a * o) ≤ qabs a * d := by
  have h1 : N - a * o = a * (v - o) := by grind
  rw [h1, qabs_mul]
  exact Rat.mul_le_mul_of_nonneg_left hd (qabs_nonneg a)

/-! # S8. An end that another row holds more exactly -/

/-- **S8.** The row `a·x + s ≤ U`, `a > 0`, where `s`, what its other terms give, is `m` at least: its end for `x` is `t`,
`a·t + m = U`. The end as computed is `v`, and `t` is no further out than `v + i` (`i` what `v` may lie inside by). A point
with `x = o`, where `o` is `g` beyond `v + i`, misses the row by `a·g` at least, whatever the other columns do. So an end that
stands `g` beyond what this row gives, as far out as its numbers leave it, is one on which a stop is certain to miss the row
by `a·g`: where that is more than a point may miss the row by, the end is taken back (`takeBackEnds`). -/
theorem a_stop_beyond_a_better_known_end_misses_its_row {a m U t v i o s g : Rat} (ha : 0 < a) (ht : a * t + m = U)
    (hs : m ≤ s) (hv : t ≤ v + i) (hg : g ≤ o - v - i) : a * g ≤ a * o + s - U := by
  have h1 : g ≤ o - t := by grind
  have h2 : a * g ≤ a * (o - t) := Rat.mul_le_mul_of_nonneg_left h1 (Rat.le_of_lt ha)
  have h3 : a * (o - t) = a * o - a * t := by grind
  grind

/-- **S8, measured.** Seed 20 032: row 3 holds x3 behind the entry 2025, and the end that stood was 1.5e-9 beyond what row 3
gives. A stop on it misses row 3 by 2025 · 1.5e-9 = 3.0375e-6 at least, more than the 2.33e-6 that the rule for incumbents
allows there. -/
theorem the_stop_of_seed_20032_misses_row_3 :
    (233 : Rat) / 100000000 < 2025 * (15 / 10000000000) := by
  decide +kernel

end CancellingEnds

#print axioms CancellingEnds.term_of_a_typed_bound
#print axioms CancellingEnds.term_of_a_computed_bound
#print axioms CancellingEnds.end_moved_out_is_not_inside
#print axioms CancellingEnds.end_moved_out_is_not_inside_of_a_negative_entry
#print axioms CancellingEnds.end_of_an_upper_side
#print axioms CancellingEnds.four_units_cover
#print axioms CancellingEnds.whole_value_kept
#print axioms CancellingEnds.inside_ends_add_up
#print axioms CancellingEnds.handed_on_moves_no_row_by_more
#print axioms CancellingEnds.moved_end_lies_outside_by_both
#print axioms CancellingEnds.outside_ends_fade
#print axioms CancellingEnds.exact_numbers_ask_for_nothing
#print axioms CancellingEnds.six_places_are_told_apart
#print axioms CancellingEnds.the_stored_numbers_are_near
#print axioms CancellingEnds.nearest_end_cuts_off_the_point
#print axioms CancellingEnds.outward_on_the_stored_numbers_is_not_enough
#print axioms CancellingEnds.the_largest_snap_is_not_enough
#print axioms CancellingEnds.the_doubt_keeps_the_point
#print axioms CancellingEnds.a_stop_on_the_moved_end
#print axioms CancellingEnds.the_row_alone_leaves_the_column_open
#print axioms CancellingEnds.a_stop_moves_a_bound_by_no_more_than_the_tolerance
#print axioms CancellingEnds.the_model_beside_seed_1305
#print axioms CancellingEnds.a_stop_misses_the_row_by_no_more_than_its_distance
#print axioms CancellingEnds.a_stop_beyond_a_better_known_end_misses_its_row
#print axioms CancellingEnds.the_stop_of_seed_20032_misses_row_3
