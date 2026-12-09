/-
  BoundShift.lean — exact-arithmetic mathematics behind "bound shifting in the primal method"
  of SPECIFICATION-v0.2.md §4.7 (steps STB-07.1 to STB-07.5).

  The code to be built: in phase 2 of the primal simplex a basic variable found outside a
  working bound by a small excess has that working bound moved to its value ("shift"); at the
  end of the run the true bounds are put back and the dual method cleans up.  The row:
  `shiftBoundsToValues() -> (shifted: Int, unabsorbed: Double)`: an excess up to
  `100·tol.primalFeasibility·max(1, abs(bound))` moves the working bound to the value.

  Everything here is over `Rat`; there is no floating point and there are no tolerances.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/BoundShift.lean

  Encoding.
  * `L` is the limit (it stands for 100·tol.primalFeasibility); `room L b = L·max(1, |b|)`.
  * A bound is `Option Rat` (`none` = infinite), as `Within` in DualPhaseOne.lean.
  * Shift of a lower bound `l` by the value `v`: `shiftLower L l v = v` if `v < l` and
    `l − v ≤ room L l`, else `l` (the bound stays; the excess, if any, is "unabsorbed").
    Upper bound `u`: `shiftUpper L u v = v` if `v > u` and `v − u ≤ room L u`, else `u`.
    `shiftLo`, `shiftHi` lift these to `Option Rat` (`none` stays `none`).
  * One variable: `shift1 L (lo, hi) v` shifts both sides with the same value (at most one
    side can move when `l ≤ u`); `shifts1 L b vs` applies a list of shifts one after another.
  * `n` variables: `step L b (j, v)` shifts the bounds of variable `j` only; `run L b s` applies
    a list of such shifts (any interleaving of variables).  `WithinN b x`: every present lower
    bound ≤ x_j ≤ every present upper bound.
  * Lower bound alone, repeated: `lowerShifts L l vs` (fold of `shiftLower`); `AllApply` says
    every shift of the list applies; `Bounded B L l vs` says every working bound at which a
    shift of the list is evaluated has `|bound| ≤ B`.
  * `|q|` is the local `qabs q`; `max` is core's `max` on `Rat`.

  Map: theorem → status.
  * STB-07.1 `shift_makes_value_feasible` — proved as worded (needs only l ≤ u when both
    bounds exist; no sign of L).
  * STB-07.1 `shift_only_widens` — proved as worded (for any L, shift or not).
  * STB-07.2 `shifted_bounds_relax` — proved as worded (one shift, and by induction a list of
    shifts of one variable); n-variable corollaries `true_bounds_inside_working_bounds` and
    `relaxed_minimum_bounds_true_minimum` — proved.
  * STB-07.3 `one_shift_moves_a_bound_by_at_most_the_limit` — proved as worded (needs L ≥ 0;
    the model's L > 0 is assumed).
  * STB-07.3 `repeated_shifts_stay_within_the_limit_of_the_true_bound` — REFUTED (as
    expected): true bound 1, L = 1/10, values 9/10 then 8/10; both shifts are allowed and the
    working bound ends at 8/10, at distance 2/10 > 1/10 = L·max(1, |1|).  The theorem of that
    name proves the negation of the claim.  True forms:
    (a) `repeated_shifts_accumulate_at_most_linearly`: |final − true| ≤ k·L·max(1, B) after k
        shifts whose working bounds all have |bound| ≤ B; tight:
        `repeated_shifts_reach_k_times_the_limit` (from any true bound l0, the values
        l0 − L, l0 − 2L, …, l0 − kL are all allowed and the bound drifts by exactly k·L, for
        every k; with l0 = 1, B = 1 and k·L ≤ 2 this is exactly the bound of (a)).
    (b) `shifts_measured_from_the_true_bound_stay_within_the_limit`: the variant that allows a
        shift only while the new working bound stays within L·max(1, |true bound|) of the
        true bound keeps the working bound in [l0 − L·max(1, |l0|), l0] after any number of
        shifts.  (The proof does not use the row's own test `l − v ≤ room L l`; the cap alone
        suffices.)
  * STB-07.4 `status_rule_does_not_read_the_bound` — proved as worded (it is true by the
    shape of the definitions: neither the status rule nor the reduced costs take bounds as
    arguments); `shift_keeps_which_bounds_exist` — proved as worded;
    `status_names_a_true_bound` — the "so" part, over any sequence of shifts.
  * STB-07.5 `fixed_variable_shift` — REFUTED (as expected): l = u = 1, L = 1/10, v = 9/10
    gives the working interval [9/10, 1], not fixed.  True form
    `fixed_variable_shift_true_form`: the working interval contains the true value l, at most
    one side moved, and with the true bounds put back the only feasible value is l again.

  Mirror: the repeated-shift statements are about one lower bound; the upper bound is the
  mirror image (u ↦ −u) and is not restated.
-/

namespace BoundShift

/-! ## Sums (copied from DualPhaseOne.lean) -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-! ## Definitions -/

/-- `room L b = L·max(1, |b|)`: the largest excess a shift of the bound `b` may absorb. -/
def room (L b : Rat) : Rat := L * max 1 (qabs b)

/-- Shift of a lower bound `l` by the value `v`. -/
def shiftLower (L l v : Rat) : Rat := if v < l ∧ l - v ≤ room L l then v else l

/-- Shift of an upper bound `u` by the value `v`. -/
def shiftUpper (L u v : Rat) : Rat := if u < v ∧ v - u ≤ room L u then v else u

/-- Shift of an optional lower bound (`none` = −∞ stays `none`). -/
def shiftLo (L : Rat) (lo : Option Rat) (v : Rat) : Option Rat := lo.map (fun l => shiftLower L l v)

/-- Shift of an optional upper bound (`none` = +∞ stays `none`). -/
def shiftHi (L : Rat) (hi : Option Rat) (v : Rat) : Option Rat := hi.map (fun u => shiftUpper L u v)

/-- `t` lies within the (optional) bounds `lo`, `hi`. -/
def Within1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (∀ l, lo = some l → l ≤ t) ∧ (∀ u, hi = some u → t ≤ u)

/-- One shift of one variable's working interval by the value `v`. -/
def shift1 (L : Rat) (b : Option Rat × Option Rat) (v : Rat) : Option Rat × Option Rat :=
  (shiftLo L b.1 v, shiftHi L b.2 v)

/-- A list of shifts of one variable, applied one after another. -/
def shifts1 (L : Rat) (b : Option Rat × Option Rat) (vs : List Rat) : Option Rat × Option Rat :=
  vs.foldl (shift1 L) b

/-- Working bounds of `n` variables. -/
abbrev Bounds (n : Nat) := (Fin n → Option Rat) × (Fin n → Option Rat)

/-- One shift of the variable `jv.1` by the value `jv.2`; the other variables keep theirs. -/
def step {n : Nat} (L : Rat) (b : Bounds n) (jv : Fin n × Rat) : Bounds n :=
  (fun i => if i = jv.1 then shiftLo L (b.1 i) jv.2 else b.1 i,
   fun i => if i = jv.1 then shiftHi L (b.2 i) jv.2 else b.2 i)

/-- Any sequence of shifts (any variables, any order). -/
def run {n : Nat} (L : Rat) (b : Bounds n) (s : List (Fin n × Rat)) : Bounds n :=
  s.foldl (step L) b

/-- `x` lies within the bounds `b` of every variable. -/
def WithinN {n : Nat} (b : Bounds n) (x : Fin n → Rat) : Prop :=
  ∀ j, Within1 (b.1 j) (b.2 j) (x j)

/-! ## Facts about one shift -/

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; grind

theorem room_nonneg {L : Rat} (hL : 0 ≤ L) (b : Rat) : 0 ≤ room L b := by
  unfold room
  exact Rat.mul_nonneg hL (by grind)

theorem shiftLower_le (L l v : Rat) : shiftLower L l v ≤ l := by
  unfold shiftLower; split <;> grind

theorem le_shiftUpper (L u v : Rat) : u ≤ shiftUpper L u v := by
  unfold shiftUpper; split <;> grind

/-- STB-07.1: with `l ≤ u` (when both exist), after a shift that applies (on either side) the
value lies within the new working interval. -/
theorem shift_makes_value_feasible (L : Rat) (lo hi : Option Rat) (v : Rat)
    (hlu : ∀ l u, lo = some l → hi = some u → l ≤ u)
    (happ : (∃ l, lo = some l ∧ v < l ∧ l - v ≤ room L l) ∨
            (∃ u, hi = some u ∧ u < v ∧ v - u ≤ room L u)) :
    Within1 (shiftLo L lo v) (shiftHi L hi v) v := by
  rcases happ with ⟨l, rfl, h1, h2⟩ | ⟨u, rfl, h1, h2⟩
  · constructor
    · intro l' hl'
      simp only [shiftLo, Option.map_some, Option.some.injEq] at hl'
      subst hl'
      unfold shiftLower; split <;> grind
    · intro u' hu'
      cases hhi : hi with
      | none => rw [hhi] at hu'; simp [shiftHi] at hu'
      | some u =>
        rw [hhi] at hu'
        have := hlu l u rfl hhi
        simp only [shiftHi, Option.map_some, Option.some.injEq] at hu'
        subst hu'
        unfold shiftUpper; split <;> grind
  · constructor
    · intro l' hl'
      cases hlo : lo with
      | none => rw [hlo] at hl'; simp [shiftLo] at hl'
      | some l =>
        rw [hlo] at hl'
        have := hlu l u hlo rfl
        simp only [shiftLo, Option.map_some, Option.some.injEq] at hl'
        subst hl'
        unfold shiftLower; split <;> grind
    · intro u' hu'
      simp only [shiftHi, Option.map_some, Option.some.injEq] at hu'
      subst hu'
      unfold shiftUpper; split <;> grind

/-- STB-07.1: the new interval contains the old one (new lower ≤ old lower, new upper ≥ old
upper), whether or not the shift applies. -/
theorem shift_only_widens (L : Rat) (lo hi : Option Rat) (v : Rat) :
    (∀ l, lo = some l → ∃ l', shiftLo L lo v = some l' ∧ l' ≤ l) ∧
    (∀ u, hi = some u → ∃ u', shiftHi L hi v = some u' ∧ u ≤ u') := by
  constructor
  · intro l hl; subst hl
    exact ⟨shiftLower L l v, rfl, shiftLower_le L l v⟩
  · intro u hu; subst hu
    exact ⟨shiftUpper L u v, rfl, le_shiftUpper L u v⟩

theorem within_shift1 (L : Rat) (lo hi : Option Rat) (v t : Rat) (h : Within1 lo hi t) :
    Within1 (shiftLo L lo v) (shiftHi L hi v) t := by
  obtain ⟨h1, h2⟩ := h
  constructor
  · intro l' hl'
    cases hlo : lo with
    | none => rw [hlo] at hl'; simp [shiftLo] at hl'
    | some l =>
      rw [hlo] at hl'
      simp only [shiftLo, Option.map_some, Option.some.injEq] at hl'
      have := h1 l hlo
      have := shiftLower_le L l v
      grind
  · intro u' hu'
    cases hhi : hi with
    | none => rw [hhi] at hu'; simp [shiftHi] at hu'
    | some u =>
      rw [hhi] at hu'
      simp only [shiftHi, Option.map_some, Option.some.injEq] at hu'
      have := h2 u hhi
      have := le_shiftUpper L u v
      grind

/-- STB-07.2: any `t` within the old interval is within the new one; and every `t` within the
first interval is within the last after any list of shifts (each with its own value). -/
theorem shifted_bounds_relax (L : Rat) :
    (∀ (lo hi : Option Rat) (v t : Rat), Within1 lo hi t →
      Within1 (shiftLo L lo v) (shiftHi L hi v) t) ∧
    (∀ (vs : List Rat) (b : Option Rat × Option Rat) (t : Rat), Within1 b.1 b.2 t →
      Within1 (shifts1 L b vs).1 (shifts1 L b vs).2 t) := by
  refine ⟨fun lo hi v t h => within_shift1 L lo hi v t h, ?_⟩
  intro vs
  induction vs with
  | nil => intro b t h; exact h
  | cons v vs ih =>
    intro b t h
    exact ih (shift1 L b v) t (within_shift1 L b.1 b.2 v t h)

/-- STB-07.2, n variables: every point within the true bounds is within the working bounds
after any sequence of shifts. -/
theorem true_bounds_inside_working_bounds {n : Nat} (L : Rat) :
    ∀ (s : List (Fin n × Rat)) (b : Bounds n) (x : Fin n → Rat),
      WithinN b x → WithinN (run L b s) x := by
  intro s
  induction s with
  | nil => intro b x h; exact h
  | cons jv s ih =>
    intro b x h
    apply ih (step L b jv) x
    intro i
    by_cases hi : i = jv.1
    · simp only [step, hi, ite_true]
      exact within_shift1 L (b.1 jv.1) (b.2 jv.1) jv.2 (x jv.1) (hi ▸ h i)
    · simp only [step, hi, ite_false]
      exact h i

/-- STB-07.2: any lower bound `z` on `Σ c_j x_j` over the working-feasible set of `M·x = 0`
(working bounds after any sequence of shifts) is ≤ `Σ c_j x*_j` for every `x*` feasible for
the true bounds. -/
theorem relaxed_minimum_bounds_true_minimum {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (L : Rat) (b : Bounds n) (s : List (Fin n × Rat)) (z : Rat)
    (hz : ∀ x : Fin n → Rat, (∀ i, dot (M i) x = 0) → WithinN (run L b s) x → z ≤ dot c x) :
    ∀ xs : Fin n → Rat, (∀ i, dot (M i) xs = 0) → WithinN b xs → z ≤ dot c xs := by
  intro xs hM hw
  exact hz xs hM (true_bounds_inside_working_bounds L s b xs hw)

/-! ## STB-07.3: how far a bound moves -/

/-- STB-07.3: one shift moves a bound by at most the limit: |new − old| ≤ L·max(1, |old|). -/
theorem one_shift_moves_a_bound_by_at_most_the_limit (L l u v : Rat) (hL : 0 < L) :
    qabs (shiftLower L l v - l) ≤ room L l ∧ qabs (shiftUpper L u v - u) ≤ room L u := by
  have r1 := room_nonneg (Rat.le_of_lt hL) l
  have r2 := room_nonneg (Rat.le_of_lt hL) u
  constructor
  · unfold shiftLower; split <;> unfold qabs <;> grind
  · unfold shiftUpper; split <;> unfold qabs <;> grind

/-- Repeated shifts of one lower bound. -/
def lowerShifts (L l : Rat) (vs : List Rat) : Rat := vs.foldl (shiftLower L) l

/-- Every shift of the list applies (its excess over the working bound of that moment is at
most `room L` of that working bound). -/
def AllApply (L : Rat) : Rat → List Rat → Prop
  | _, [] => True
  | l, v :: vs => (v < l ∧ l - v ≤ room L l) ∧ AllApply L (shiftLower L l v) vs

/-- The claim of STB-07.3 as worded: after any number of allowed shifts of the same lower
bound, the working bound is within `L·max(1, |true bound|)` of the true bound `l0`. -/
def RepeatedClaim : Prop :=
  ∀ (L l0 : Rat) (vs : List Rat), 0 < L → AllApply L l0 vs →
    qabs (lowerShifts L l0 vs - l0) ≤ room L l0

/-- STB-07.3, REFUTED: the claim is false.  True bound 1, L = 1/10, values 9/10 then 8/10:
both shifts are allowed (excess 1/10 ≤ 1/10·max(1, 1) and 1/10 ≤ 1/10·max(1, 9/10)), and the
working bound ends at 8/10, at distance 1/5 > 1/10. -/
theorem repeated_shifts_stay_within_the_limit_of_the_true_bound : ¬ RepeatedClaim := by
  intro h
  have happ : AllApply (1/10) 1 [9/10, 8/10] := by
    simp only [AllApply, shiftLower, room, qabs]
    grind
  have := h (1/10) 1 [9/10, 8/10] (by grind) happ
  simp only [lowerShifts, List.foldl, shiftLower, room, qabs] at this
  grind

/-- Every working bound at which a shift of the list is evaluated has `|bound| ≤ B`. -/
def Bounded (B L : Rat) : Rat → List Rat → Prop
  | _, [] => True
  | l, v :: vs => qabs l ≤ B ∧ Bounded B L (shiftLower L l v) vs

/-- STB-07.3 true form (a): after `k` shifts whose working bounds all have `|bound| ≤ B`, the
distance from the true bound is at most `k·L·max(1, B)`. -/
theorem repeated_shifts_accumulate_at_most_linearly (L B : Rat) (hL : 0 < L) :
    ∀ (vs : List Rat) (l0 : Rat), Bounded B L l0 vs →
      qabs (lowerShifts L l0 vs - l0) ≤ (vs.length : Rat) * (L * max 1 B) := by
  intro vs
  induction vs with
  | nil =>
    intro l0 _
    simp only [lowerShifts, List.foldl, List.length_nil, qabs]; grind
  | cons v vs ih =>
    intro l0 hb
    obtain ⟨hl0, hrest⟩ := hb
    have h1 := ih (shiftLower L l0 v) hrest
    have h2 := (one_shift_moves_a_bound_by_at_most_the_limit L l0 l0 v hL).1
    have h3 : room L l0 ≤ L * max 1 B := by
      unfold room
      have : max 1 (qabs l0) ≤ max 1 B := by grind
      have := Rat.mul_nonneg (Rat.le_of_lt hL) (show 0 ≤ max 1 B - max 1 (qabs l0) by grind)
      grind
    have e : lowerShifts L l0 (v :: vs) = lowerShifts L (shiftLower L l0 v) vs := rfl
    rw [e]
    have hlen : ((v :: vs).length : Rat) = (vs.length : Rat) + 1 := by simp
    rw [hlen]
    unfold qabs at h1 h2 ⊢
    grind

/-- The family of values `l − L, l − 2L, …, l − kL`. -/
def downFrom (L : Rat) : Rat → Nat → List Rat
  | _, 0 => []
  | l, k + 1 => (l - L) :: downFrom L (l - L) k

theorem downFrom_facts (L : Rat) (hL : 0 < L) :
    ∀ (k : Nat) (l : Rat), AllApply L l (downFrom L l k) ∧ (downFrom L l k).length = k ∧
      lowerShifts L l (downFrom L l k) = l - (k : Rat) * L := by
  intro k
  induction k with
  | zero =>
    intro l
    refine ⟨trivial, rfl, ?_⟩
    show l = l - ((0 : Nat) : Rat) * L
    grind
  | succ k ih =>
    intro l
    obtain ⟨a, b, c⟩ := ih (l - L)
    have hap : l - L < l ∧ l - (l - L) ≤ room L l := by
      unfold room
      have := Rat.mul_le_mul_of_nonneg_left (show 1 ≤ max 1 (qabs l) by grind) (Rat.le_of_lt hL)
      grind
    have hs : shiftLower L l (l - L) = l - L := by unfold shiftLower; split <;> grind
    refine ⟨⟨hap, ?_⟩, ?_, ?_⟩
    · rw [hs]; exact a
    · simp [downFrom, b]
    · have e : lowerShifts L l (downFrom L l (k + 1)) =
          lowerShifts L (shiftLower L l (l - L)) (downFrom L (l - L) k) := rfl
      rw [e, hs, c]
      have : ((k + 1 : Nat) : Rat) = (k : Rat) + 1 := by simp
      rw [this]; grind

theorem downFrom_bounded (L B : Rat) (hL : 0 < L) :
    ∀ (k : Nat) (l : Rat), l ≤ B → -B ≤ l - (k : Rat) * L → Bounded B L l (downFrom L l k) := by
  intro k
  induction k with
  | zero => intro l _ _; simp [downFrom, Bounded]
  | succ k ih =>
    intro l h1 h2
    have hc : ((k + 1 : Nat) : Rat) = (k : Rat) + 1 := by simp
    rw [hc] at h2
    have hk : (0 : Rat) ≤ (k : Rat) * L := Rat.mul_nonneg (by grind) (Rat.le_of_lt hL)
    have hap : l - L < l ∧ l - (l - L) ≤ room L l := by
      unfold room
      have := Rat.mul_le_mul_of_nonneg_left (show 1 ≤ max 1 (qabs l) by grind) (Rat.le_of_lt hL)
      grind
    have hs : shiftLower L l (l - L) = l - L := by unfold shiftLower; split <;> grind
    refine ⟨?_, ?_⟩
    · unfold qabs; grind
    · show Bounded B L (shiftLower L l (l - L)) (downFrom L (l - L) k)
      rw [hs]
      exact ih (l - L) (by grind) (by grind)

/-- STB-07.3, tightness of (a): for every `k` and every true bound `l0`, the values
`l0 − L, …, l0 − kL` are all allowed shifts and move the bound by exactly `k·L`; with
`l0 = 1`, `B = 1` and `k·L ≤ 2` every working bound has `|bound| ≤ 1`, so the distance equals
the bound `k·L·max(1, B)` of (a). -/
theorem repeated_shifts_reach_k_times_the_limit (L : Rat) (hL : 0 < L) (k : Nat) :
    (∀ l0 : Rat, AllApply L l0 (downFrom L l0 k) ∧ (downFrom L l0 k).length = k ∧
      qabs (lowerShifts L l0 (downFrom L l0 k) - l0) = (k : Rat) * L) ∧
    ((k : Rat) * L ≤ 2 → Bounded 1 L 1 (downFrom L 1 k) ∧
      qabs (lowerShifts L 1 (downFrom L 1 k) - 1) = (k : Rat) * (L * max 1 1)) := by
  have hk : (0 : Rat) ≤ (k : Rat) * L := Rat.mul_nonneg (by grind) (Rat.le_of_lt hL)
  refine ⟨?_, ?_⟩
  · intro l0
    obtain ⟨a, b, c⟩ := downFrom_facts L hL k l0
    refine ⟨a, b, ?_⟩
    rw [c]; unfold qabs; grind
  · intro h2
    refine ⟨downFrom_bounded L 1 hL k 1 (by grind) (by grind), ?_⟩
    rw [(downFrom_facts L hL k 1).2.2]
    unfold qabs; grind

/-- The variant: a shift is allowed only while the new working bound stays within
`L·max(1, |l0|)` of the true bound `l0` (in addition to the row's own test). -/
def shiftLowerCapped (L l0 l v : Rat) : Rat :=
  if v < l ∧ l - v ≤ room L l ∧ l0 - v ≤ room L l0 then v else l

def cappedShifts (L l0 l : Rat) (vs : List Rat) : Rat := vs.foldl (shiftLowerCapped L l0) l

theorem capped_invariant (L l0 : Rat) :
    ∀ (vs : List Rat) (l : Rat), l ≤ l0 → l0 - l ≤ room L l0 →
      cappedShifts L l0 l vs ≤ l0 ∧ l0 - cappedShifts L l0 l vs ≤ room L l0 := by
  intro vs
  induction vs with
  | nil => intro l h1 h2; exact ⟨h1, h2⟩
  | cons v vs ih =>
    intro l h1 h2
    apply ih (shiftLowerCapped L l0 l v)
    · unfold shiftLowerCapped; split <;> grind
    · unfold shiftLowerCapped; split <;> grind

/-- STB-07.3 true form (b): with shifts measured from the true bound, the working bound stays
in `[l0 − L·max(1, |l0|), l0]` after any number of shifts. -/
theorem shifts_measured_from_the_true_bound_stay_within_the_limit (L l0 : Rat) (hL : 0 < L)
    (vs : List Rat) :
    cappedShifts L l0 l0 vs ≤ l0 ∧ qabs (cappedShifts L l0 l0 vs - l0) ≤ room L l0 := by
  have hr := room_nonneg (Rat.le_of_lt hL) l0
  obtain ⟨h1, h2⟩ := capped_invariant L l0 vs l0 (by grind) (by grind)
  refine ⟨h1, ?_⟩
  unfold qabs; grind

/-! ## STB-07.4: statuses after the true bounds are put back -/

/-- The status of a nonbasic variable. -/
inductive Status where
  | atLower
  | atUpper
  | free
  | fixed
  deriving DecidableEq

/-- The dual-feasibility rule of a nonbasic variable: at lower needs `d ≥ 0`, at upper needs
`d ≤ 0`, free needs `d = 0`, fixed needs nothing.  It takes the status and `d` only. -/
def StatusRule : Status → Rat → Prop
  | .atLower, d => 0 ≤ d
  | .atUpper, d => d ≤ 0
  | .free, d => d = 0
  | .fixed, _ => True

/-- Reduced costs `d_j = c_j − Σ_i M_ij·y_i` (as in DualPhaseOne.lean): no bounds enter. -/
def rc {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat)
    (j : Fin n) : Rat :=
  c j - sumN k (fun i => M i j * y i)

/-- Dual feasibility of the nonbasic variables (`nb j = true`) "under the bounds `b`" with
statuses `st` and reduced costs `d`.  The bounds are an argument only to make the point of
STB-07.4: the rule does not read them. -/
def DualFeasibleUnder {n : Nat} (_b : Bounds n) (nb : Fin n → Bool) (st : Fin n → Status)
    (d : Fin n → Rat) : Prop :=
  ∀ j, nb j = true → StatusRule (st j) (d j)

/-- STB-07.4: the status rule is a function of the status and `d` only; hence a basis whose
nonbasic variables satisfy it under shifted bounds satisfies it under the true bounds with the
same statuses (and the same multipliers `y`, since the reduced costs do not read the bounds
either). -/
theorem status_rule_does_not_read_the_bound {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (y : Fin k → Rat) (L : Rat) (b : Bounds n) (s : List (Fin n × Rat))
    (nb : Fin n → Bool) (st : Fin n → Status) :
    (∀ (b1 b2 : Bounds n) (d : Fin n → Rat),
      DualFeasibleUnder b1 nb st d ↔ DualFeasibleUnder b2 nb st d) ∧
    (DualFeasibleUnder (run L b s) nb st (rc M c y) → DualFeasibleUnder b nb st (rc M c y)) :=
  ⟨fun _ _ _ => Iff.rfl, fun h => h⟩

/-- STB-07.4: a shift never creates or removes a bound: a `some` stays `some`, a `none` stays
`none`. -/
theorem shift_keeps_which_bounds_exist (L : Rat) (lo hi : Option Rat) (v : Rat) :
    (shiftLo L lo v).isSome = lo.isSome ∧ (shiftHi L hi v).isSome = hi.isSome ∧
    (shiftLo L lo v = none ↔ lo = none) ∧ (shiftHi L hi v = none ↔ hi = none) := by
  cases lo <;> cases hi <;> simp [shiftLo, shiftHi]

theorem run_keeps_which_bounds_exist {n : Nat} (L : Rat) :
    ∀ (s : List (Fin n × Rat)) (b : Bounds n) (j : Fin n),
      ((run L b s).1 j).isSome = (b.1 j).isSome ∧ ((run L b s).2 j).isSome = (b.2 j).isSome := by
  intro s
  induction s with
  | nil => intro b j; exact ⟨rfl, rfl⟩
  | cons jv s ih =>
    intro b j
    obtain ⟨h1, h2⟩ := ih (step L b jv) j
    have e : run L b (jv :: s) = run L (step L b jv) s := rfl
    rw [e, h1, h2]
    by_cases hj : j = jv.1
    · subst hj
      simp only [step, ite_true]
      exact ⟨(shift_keeps_which_bounds_exist L (b.1 jv.1) (b.2 jv.1) jv.2).1,
        (shift_keeps_which_bounds_exist L (b.1 jv.1) (b.2 jv.1) jv.2).2.1⟩
    · simp [step, hj]

/-- Which bounds a status names: at lower a lower bound, at upper an upper bound, fixed both,
free none. -/
def Names : Status → Option Rat → Option Rat → Prop
  | .atLower, lo, _ => lo.isSome = true
  | .atUpper, _, hi => hi.isSome = true
  | .free, lo, hi => lo.isSome = false ∧ hi.isSome = false
  | .fixed, lo, hi => lo.isSome = true ∧ hi.isSome = true

/-- STB-07.4, the "so" part: after any sequence of shifts, a status names existing working
bounds exactly when it names existing true bounds; so a status that names a bound still names
an existing one after the true bounds are put back. -/
theorem status_names_a_true_bound {n : Nat} (L : Rat) (s : List (Fin n × Rat)) (b : Bounds n)
    (st : Fin n → Status) (j : Fin n) :
    Names (st j) ((run L b s).1 j) ((run L b s).2 j) ↔ Names (st j) (b.1 j) (b.2 j) := by
  obtain ⟨h1, h2⟩ := run_keeps_which_bounds_exist L s b j
  cases st j <;> simp only [Names, h1, h2]

/-! ## STB-07.5: fixed variables -/

/-- The claim of STB-07.5 as worded: a shift of one side of a fixed variable (`l = u`) leaves
it fixed (the two working bounds stay equal). -/
def FixedClaim : Prop :=
  ∀ (L l u v : Rat), 0 < L → l = u → shiftLo L (some l) v = shiftHi L (some u) v

/-- STB-07.5, REFUTED: `l = u = 1`, `L = 1/10`, `v = 9/10` gives the working interval
`[9/10, 1]`. -/
theorem fixed_variable_shift : ¬ FixedClaim := by
  intro h
  have := h (1/10) 1 1 (9/10) (by grind) rfl
  simp only [shiftLo, shiftHi, Option.map_some, Option.some.injEq, shiftLower, shiftUpper,
    room, qabs] at this
  grind

/-- STB-07.5, true form: for a fixed variable (`l = u`) the working interval after a shift
contains the true value `l`; at most one side moved; and with the true bounds put back the
only value within them is `l` (the variable is fixed again). -/
theorem fixed_variable_shift_true_form (L l u v : Rat) (h : l = u) :
    Within1 (shiftLo L (some l) v) (shiftHi L (some u) v) l ∧
    (shiftLo L (some l) v = some l ∨ shiftHi L (some u) v = some u) ∧
    (∀ t, Within1 (some l) (some u) t ↔ t = l) := by
  subst h
  refine ⟨?_, ?_, ?_⟩
  · exact within_shift1 L (some l) (some l) v l
      ⟨fun l' hl' => by cases hl'; exact Rat.le_refl, fun u' hu' => by cases hu'; exact Rat.le_refl⟩
  · simp only [shiftLo, shiftHi, Option.map_some, Option.some.injEq, shiftLower, shiftUpper]
    by_cases hv : v < l
    · right; split <;> grind
    · left; split <;> grind
  · intro t
    constructor
    · intro ht
      have := ht.1 l rfl
      have := ht.2 l rfl
      grind
    · intro ht; subst ht
      exact ⟨fun l' hl' => by cases hl'; exact Rat.le_refl, fun u' hu' => by cases hu'; exact Rat.le_refl⟩

end BoundShift

#print axioms BoundShift.qabs_nonneg
#print axioms BoundShift.room_nonneg
#print axioms BoundShift.shiftLower_le
#print axioms BoundShift.le_shiftUpper
#print axioms BoundShift.shift_makes_value_feasible
#print axioms BoundShift.shift_only_widens
#print axioms BoundShift.within_shift1
#print axioms BoundShift.shifted_bounds_relax
#print axioms BoundShift.true_bounds_inside_working_bounds
#print axioms BoundShift.relaxed_minimum_bounds_true_minimum
#print axioms BoundShift.one_shift_moves_a_bound_by_at_most_the_limit
#print axioms BoundShift.repeated_shifts_stay_within_the_limit_of_the_true_bound
#print axioms BoundShift.repeated_shifts_accumulate_at_most_linearly
#print axioms BoundShift.downFrom_facts
#print axioms BoundShift.downFrom_bounded
#print axioms BoundShift.repeated_shifts_reach_k_times_the_limit
#print axioms BoundShift.capped_invariant
#print axioms BoundShift.shifts_measured_from_the_true_bound_stay_within_the_limit
#print axioms BoundShift.status_rule_does_not_read_the_bound
#print axioms BoundShift.shift_keeps_which_bounds_exist
#print axioms BoundShift.run_keeps_which_bounds_exist
#print axioms BoundShift.status_names_a_true_bound
#print axioms BoundShift.fixed_variable_shift
#print axioms BoundShift.fixed_variable_shift_true_form
