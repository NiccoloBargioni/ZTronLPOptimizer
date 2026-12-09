/-
  UnscaledResolve.lean — exact-arithmetic mathematics behind the rule that chooses which
  answer to return after the unscaled second run (the "near" limit, K = 10).

  The solver scales an LP, solves the scaled copy, and measures the answer on the problem as
  given.  Each measured quantity `i` (a bound, or a reduced-cost sign) has an excess
  `e_i ≥ 0` and an allowance `τ·w_i` (tolerance `τ > 0`, weight `w_i ≥ 1`).  It holds when
  `e_i ≤ τ·w_i`; an answer is clean when every quantity holds, and near when every excess is
  at most `K` times its allowance.  If the first answer is not clean the solver re-solves
  without scaling and a table chooses what to return.

  Everything here is over `Rat`; there is no floating point.
  Core Lean only (no Mathlib).  Check with:  lean verification/lean/UnscaledResolve.lean

  Encoding.
  * A measured quantity is a pair `(e, w) : Rat × Rat`: its excess `e` and its tolerance-free
    weight `w` (the allowance is `τ * w`).  An answer's measurement is a
    `List (Rat × Rat)`.  (The third component suggested in the task, "—", is unused and is
    dropped.)  No hypothesis `0 ≤ e` is needed by any theorem below.
  * `max` is core's `max` on `Rat`; `|q|` is the local definition `qabs q`.
  * The two tables are total functions on an inductive `SecondEnd`; the flags are `Bool`.
  * LP models are written out explicitly with scalar coordinates (one or two columns).

  Sections.
  * A — the limit: `holdsAt`, `clean`, `near`, and their monotonicity / rescaling (A1–A3).
  * B — the table: old and new tables and what the new one may return as optimal (B1–B5).
  * C — why the limit is a choice that can be wrong in both directions (C1–C11).
  * D — the inputs of the table: crossed bounds and the Farkas test prove infeasibility, and
    the table fed with measured flags (D1–D3).
-/

namespace UnscaledResolve

/-! ## Section A — the limit -/

/-- `holdsAt k τ m`: every measured quantity `(e, w)` of `m` has excess at most `k` times its
allowance, `e ≤ k·(τ·w)`. -/
def holdsAt (k τ : Rat) (m : List (Rat × Rat)) : Prop :=
  ∀ p ∈ m, p.1 ≤ k * (τ * p.2)

/-- `clean τ m`: every quantity holds within its allowance (`holdsAt 1`). -/
def clean (τ : Rat) (m : List (Rat × Rat)) : Prop := holdsAt 1 τ m

/-- `near K τ m`: every excess is at most `K` times its allowance (`holdsAt K`). -/
def near (K τ : Rat) (m : List (Rat × Rat)) : Prop := holdsAt K τ m

/-- The owner's limit, `K = 10`. -/
def Klimit : Rat := 10

/-- A1 (monotone). With `0 ≤ τ` and every weight `≥ 0`, holding at `k` implies holding at
any `k' ≥ k`. -/
theorem a1_holdsAt_mono {k k' τ : Rat} {m : List (Rat × Rat)} (hτ : 0 ≤ τ)
    (hw : ∀ p ∈ m, 0 ≤ p.2) (hk : k ≤ k') (h : holdsAt k τ m) : holdsAt k' τ m := by
  intro p hp
  have h1 := h p hp
  have hτw : 0 ≤ τ * p.2 := Rat.mul_nonneg hτ (hw p hp)
  have h2 : (τ * p.2) * k ≤ (τ * p.2) * k' := Rat.mul_le_mul_of_nonneg_left hk hτw
  grind

/-- A2. With `1 ≤ K`, `0 ≤ τ` and every weight `≥ 0`, a clean answer is near. -/
theorem a2_clean_near {K τ : Rat} {m : List (Rat × Rat)} (hK : 1 ≤ K) (hτ : 0 ≤ τ)
    (hw : ∀ p ∈ m, 0 ≤ p.2) (h : clean τ m) : near K τ m :=
  a1_holdsAt_mono hτ hw hK h

/-- A3 (how the code tests it). Holding at `K` with tolerance `τ` is exactly holding at `1`
with tolerance `K·τ`: "near at `τ`" is "clean at `K·τ`".  No hypotheses. -/
theorem a3_holdsAt_scale (K τ : Rat) (m : List (Rat × Rat)) :
    holdsAt K τ m ↔ holdsAt 1 (K * τ) m := by
  unfold holdsAt
  constructor
  · intro h p hp
    have := h p hp
    grind
  · intro h p hp
    have := h p hp
    grind

/-- A3 restated with the names of the rule: `near K τ m ↔ clean (K·τ) m`. -/
theorem a3_near_iff_clean_scaled (K τ : Rat) (m : List (Rat × Rat)) :
    near K τ m ↔ clean (K * τ) m :=
  a3_holdsAt_scale K τ m

/-! ## Section B — the table -/

/-- How the second (unscaled) run can end.  `optimalViolated secondNear`: optimal but not
clean, with the flag saying whether it is near; `claim certified`: an infeasible/unbounded
claim, with the flag saying whether it was certified. -/
inductive SecondEnd
  | optimalClean
  | optimalViolated (secondNear : Bool)
  | limit
  | failure
  | claim (certified : Bool)
  deriving DecidableEq, Repr

/-- What the table returns: the second run's answer as it is, the first run's answer
(optimal, with a warning), or a numerical failure made by the table itself. -/
inductive Returned
  | second
  | first
  | failure
  deriving DecidableEq, Repr

/-- The OLD table (before the limit). -/
def oldTable : SecondEnd → Returned
  | SecondEnd.optimalClean => .second
  | SecondEnd.optimalViolated _ => .first
  | SecondEnd.limit => .first
  | SecondEnd.failure => .first
  | SecondEnd.claim true => .second
  | SecondEnd.claim false => .first

/-- The NEW table; `firstNear` says whether the first run's answer is near. -/
def newTable (firstNear : Bool) : SecondEnd → Returned
  | SecondEnd.optimalClean => .second
  | SecondEnd.optimalViolated sn =>
      if firstNear then .first else if sn then .second else .failure
  | SecondEnd.limit => if firstNear then .first else .second
  | SecondEnd.failure => if firstNear then .first else .second
  | SecondEnd.claim true => .second
  | SecondEnd.claim false => if firstNear then .first else .failure

/-- Whether the answer the NEW table returns has the status "optimal": it returns `first`,
or it returns `second` and the second run ended `optimalClean` or `optimalViolated _`. -/
def returnedIsOptimal (firstNear : Bool) (s : SecondEnd) : Bool :=
  match newTable firstNear s, s with
  | .first, _ => true
  | .second, .optimalClean => true
  | .second, .optimalViolated _ => true
  | _, _ => false

/-- B1. With `firstNear = true` the new table equals the old table. -/
theorem b1_new_eq_old_when_first_near (s : SecondEnd) : newTable true s = oldTable s := by
  cases s with
  | optimalViolated sn => rfl
  | claim c => cases c <;> rfl
  | _ => rfl

/-- B2 (the decision). If the returned answer has status "optimal", it is clean or near:
the second run's clean answer, the first run's answer when it is near, or the second run's
answer when it is near. -/
theorem b2_optimal_is_clean_or_near (firstNear : Bool) (s : SecondEnd)
    (h : returnedIsOptimal firstNear s = true) :
    (s = .optimalClean ∧ newTable firstNear s = .second) ∨
    (firstNear = true ∧ newTable firstNear s = .first) ∨
    (firstNear = false ∧ s = .optimalViolated true ∧ newTable firstNear s = .second) := by
  cases firstNear <;> cases s <;>
    (try rename_i b; cases b) <;>
    simp_all [returnedIsOptimal, newTable]

/-- B2 read through Section A: if the flags are the measured facts (the first answer is near
exactly when `firstNear`; an `optimalClean` second run is clean; an `optimalViolated sn`
second run is near exactly when `sn`), then an answer returned as optimal is the second
run's, clean or near, or the first run's, near. -/
theorem b2_semantic {K τ : Rat} {m1 m2 : List (Rat × Rat)} (firstNear : Bool) (s : SecondEnd)
    (hf : firstNear = true ↔ near K τ m1)
    (hc : s = .optimalClean → clean τ m2)
    (hv : ∀ sn, s = .optimalViolated sn → (sn = true ↔ near K τ m2))
    (h : returnedIsOptimal firstNear s = true) :
    (newTable firstNear s = .second ∧ (clean τ m2 ∨ near K τ m2)) ∨
    (newTable firstNear s = .first ∧ near K τ m1) := by
  rcases b2_optimal_is_clean_or_near firstNear s h with ⟨h1, h2⟩ | ⟨h1, h2⟩ | ⟨h1, h2, h3⟩
  · exact Or.inl ⟨h2, Or.inl (hc h1)⟩
  · exact Or.inr ⟨h2, hf.mp h1⟩
  · exact Or.inl ⟨h3, Or.inr ((hv true h2).mp rfl)⟩

/-- B3. With `firstNear = false` the table never returns `first`. -/
theorem b3_far_first_never_returned (s : SecondEnd) : newTable false s ≠ .first := by
  cases s <;> (try rename_i b; cases b) <;> simp [newTable]

/-- B4 (healthy second runs are untouched). For `optimalClean` and `claim true` the table
returns `second` whatever `firstNear` is. -/
theorem b4_healthy_untouched (firstNear : Bool) :
    newTable firstNear .optimalClean = .second ∧
    newTable firstNear (.claim true) = .second := by
  constructor <;> rfl

/-- B5. The table returns `second` for a `claim c` only if `c = true`. -/
theorem b5_claim_second_only_if_certified (firstNear c : Bool)
    (h : newTable firstNear (.claim c) = .second) : c = true := by
  cases firstNear <;> cases c <;> simp_all [newTable]

/-! ## Section C — why the limit is a choice that can be wrong in both directions -/

/-! ### Helpers -/

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- For `0 < A` and `0 < ε`, the quotient `A / ε` is positive and `(A / ε)·ε = A`. -/
theorem div_pos_cancel {A ε : Rat} (hA : 0 < A) (hε : 0 < ε) :
    0 < A / ε ∧ A / ε * ε = A := by
  have hc : A / ε * ε = A := Rat.div_mul_cancel (by grind)
  refine ⟨?_, hc⟩
  apply Classical.byContradiction
  intro hU
  have := Rat.mul_nonneg (show 0 ≤ -(A / ε) by grind) (show 0 ≤ ε by grind)
  grind

/-- `holdsAt` on a one-element list is the single inequality. -/
theorem holdsAt_single (k τ e w : Rat) : holdsAt k τ [(e, w)] ↔ e ≤ k * (τ * w) := by
  unfold holdsAt
  constructor
  · intro h; exact h (e, w) (List.mem_singleton.mpr rfl)
  · intro h p hp
    rw [List.mem_singleton.mp hp]
    exact h

/-- `holdsAt` on a two-element list is the two inequalities. -/
theorem holdsAt_pair (k τ e0 w0 e1 w1 : Rat) :
    holdsAt k τ [(e0, w0), (e1, w1)] ↔ (e0 ≤ k * (τ * w0) ∧ e1 ≤ k * (τ * w1)) := by
  unfold holdsAt
  constructor
  · intro h
    exact ⟨h (e0, w0) (by simp), h (e1, w1) (by simp)⟩
  · intro h p hp
    simp only [List.mem_cons, List.not_mem_nil, or_false] at hp
    rcases hp with hp | hp <;> (rw [hp]; grind)

/-! ### The one-column LP(ε, U):  minimize −ε·x  subject to  0 ≤ x ≤ U -/

/-- Feasibility in LP(ε, U): `0 ≤ x ≤ U`. -/
def feas1 (U x : Rat) : Prop := 0 ≤ x ∧ x ≤ U

/-- Objective of LP(ε, U): `−ε·x`. -/
def obj1 (ε x : Rat) : Rat := -ε * x

/-- The gap of a point `x` of LP(ε, U): its objective minus the optimum `−ε·U`. -/
def gap1 (ε U x : Rat) : Rat := obj1 ε x - (-ε * U)

/-- C1. `x = 0` is feasible with objective `0`; every feasible `x` has `−ε·x ≥ −ε·U`; `x = U`
is feasible and attains it; so the gap of `x = 0` is `ε·U`.  (Uses `ε > 0`, `U > 0`; only
`0 ≤ ε` and `0 ≤ U` are needed.) -/
theorem c1_one_column_optimum {ε U : Rat} (hε : 0 < ε) (hU : 0 < U) :
    feas1 U 0 ∧ obj1 ε 0 = 0 ∧
    (∀ x, feas1 U x → -ε * U ≤ obj1 ε x) ∧
    feas1 U U ∧ obj1 ε U = -ε * U ∧
    gap1 ε U 0 = ε * U := by
  refine ⟨⟨by grind, by grind⟩, by simp [obj1], ?_, ⟨by grind, by grind⟩, rfl, ?_⟩
  · intro x hx
    unfold feas1 at hx
    unfold obj1
    have := Rat.mul_nonneg (show 0 ≤ ε by grind) (show 0 ≤ U - x by grind)
    grind
  · unfold gap1 obj1
    grind

/-- Reduced cost of a column when no row is involved (row duals `0`): its cost. -/
def reducedCost (cost : Rat) : Rat := cost

/-- Excess of the reduced-cost sign for a nonbasic column at its lower bound (needs `d ≥ 0`):
`max 0 (−d)`. -/
def excessAtLower (d : Rat) : Rat := max 0 (-d)

/-- Excess of the reduced-cost sign for a nonbasic column at its upper bound (needs `d ≤ 0`):
`max 0 d`. -/
def excessAtUpper (d : Rat) : Rat := max 0 d

/-- Weight of a reduced-cost quantity whose only nonzero term is the cost (row duals `0`):
`max 1 |cost|`. -/
def rcWeight (cost : Rat) : Rat := max 1 (qabs cost)

/-- What is measured at `x = 0` of LP(ε, U): the one reduced-cost sign of the column, at its
lower bound.  (The bounds `0 ≤ 0 ≤ U` hold exactly, excess `0`, and are not listed.) -/
def measure1 (ε : Rat) : List (Rat × Rat) :=
  [(excessAtLower (reducedCost (-ε)), rcWeight (-ε))]

/-- C2 (definitions). At `x = 0` the reduced cost is `−ε`, its wrong-sign excess is `ε`, and
for `0 < ε ≤ 1` its weight is `1`; so the measurement is `[(ε, 1)]`. -/
theorem c2_definitions {ε : Rat} (hε : 0 < ε) (hε1 : ε ≤ 1) :
    reducedCost (-ε) = -ε ∧ excessAtLower (reducedCost (-ε)) = ε ∧ rcWeight (-ε) = 1 ∧
    measure1 ε = [(ε, 1)] := by
  have he : excessAtLower (reducedCost (-ε)) = ε := by
    unfold excessAtLower reducedCost; grind
  have hw : rcWeight (-ε) = 1 := by
    unfold rcWeight qabs; grind
  exact ⟨rfl, he, hw, by unfold measure1; rw [he, hw]⟩

/-- C2. On `[(ε, 1)]`: not clean iff `ε > τ`.  No hypotheses. -/
theorem c2_not_clean_iff (ε τ : Rat) : ¬ clean τ [(ε, 1)] ↔ τ < ε := by
  unfold clean
  rw [holdsAt_single]
  grind

/-- C2. On `[(ε, 1)]`: near iff `ε ≤ K·τ`.  No hypotheses. -/
theorem c2_near_iff (ε τ K : Rat) : near K τ [(ε, 1)] ↔ ε ≤ K * τ := by
  unfold near
  rw [holdsAt_single]
  grind

/-- C2 on the measurement itself (`measure1`), for `0 < ε ≤ 1`. -/
theorem c2_measure1 {ε : Rat} (τ K : Rat) (hε : 0 < ε) (hε1 : ε ≤ 1) :
    (¬ clean τ (measure1 ε) ↔ τ < ε) ∧ (near K τ (measure1 ε) ↔ ε ≤ K * τ) := by
  rw [(c2_definitions hε hε1).2.2.2]
  exact ⟨c2_not_clean_iff ε τ, c2_near_iff ε τ K⟩

/-- C3 (a near miss can hide any gap). For every `τ > 0`, `K ≥ 2` and `G` there are `ε`, `U`
with `τ < ε ≤ K·τ`, `U > 0` and gap `ε·U > G`.  (Witness: `ε = 2τ`, `U = (max G 0 + 1)/ε`.) -/
theorem c3_near_miss_any_gap {τ K : Rat} (G : Rat) (hτ : 0 < τ) (hK : 2 ≤ K) :
    ∃ ε U, τ < ε ∧ ε ≤ K * τ ∧ 0 < U ∧ G < ε * U := by
  have hε : 0 < 2 * τ := by grind
  have hA : 0 < max G 0 + 1 := by grind
  obtain ⟨hU, hc⟩ := div_pos_cancel hA hε
  refine ⟨2 * τ, (max G 0 + 1) / (2 * τ), by grind, ?_, hU, ?_⟩
  · have := Rat.mul_le_mul_of_nonneg_left hK (show 0 ≤ τ by grind)
    grind
  · have : 2 * τ * ((max G 0 + 1) / (2 * τ)) = max G 0 + 1 := by
      rw [Rat.mul_comm]; exact hc
    grind

/-- C3 on the measurement, when also `2τ ≤ 1` (so the chosen `ε = 2τ` has weight `1`): the
point `x = 0` is not clean, is near, and its gap exceeds `G`.  (Additional to C3; for
`τ ≥ 1/2` the witness `ε = 2τ` is `≥ 1` and C2's weight-1 reading does not apply.) -/
theorem c3_near_miss_measured {τ K : Rat} (G : Rat) (hτ : 0 < τ) (hK : 2 ≤ K)
    (hτ2 : 2 * τ ≤ 1) :
    ∃ ε U, 0 < U ∧ ¬ clean τ (measure1 ε) ∧ near K τ (measure1 ε) ∧ G < gap1 ε U 0 := by
  have hε : 0 < 2 * τ := by grind
  have hA : 0 < max G 0 + 1 := by grind
  obtain ⟨hU, hc⟩ := div_pos_cancel hA hε
  have hm := c2_measure1 τ K hε hτ2
  have hKτ := Rat.mul_le_mul_of_nonneg_left hK (show 0 ≤ τ by grind)
  refine ⟨2 * τ, (max G 0 + 1) / (2 * τ), hU, hm.1.mpr (by grind), hm.2.mpr (by grind), ?_⟩
  rw [(c1_one_column_optimum hε hU).2.2.2.2.2]
  have : 2 * τ * ((max G 0 + 1) / (2 * τ)) = max G 0 + 1 := by
    rw [Rat.mul_comm]; exact hc
  grind

/-- C4 (a far miss can be as close to the optimum as one likes). For every `τ > 0`, `K ≥ 1`
with `(K+1)·τ ≤ 1` and `δ > 0` there are `ε`, `U` with `K·τ < ε ≤ 1`, `U > 0` and
`0 < ε·U < δ`.  (Witness: `ε = (K+1)·τ`, `U = (δ/2)/ε`.  `K ≥ 1` is not used.) -/
theorem c4_far_miss_tiny_gap {τ K δ : Rat} (hτ : 0 < τ) (_hK : 1 ≤ K)
    (hKτ : (K + 1) * τ ≤ 1) (hδ : 0 < δ) :
    ∃ ε U, K * τ < ε ∧ ε ≤ 1 ∧ 0 < U ∧ 0 < ε * U ∧ ε * U < δ := by
  have hε : 0 < (K + 1) * τ := by
    have := Rat.mul_lt_mul_of_pos_left (show 0 < K + 1 by grind) hτ
    grind
  obtain ⟨hU, hc⟩ := div_pos_cancel (show 0 < δ / 2 by grind) hε
  have hm : (K + 1) * τ * (δ / 2 / ((K + 1) * τ)) = δ / 2 := by
    rw [Rat.mul_comm]; exact hc
  refine ⟨(K + 1) * τ, δ / 2 / ((K + 1) * τ), by grind, hKτ, hU, by grind, by grind⟩

/-- C4 on the measurement (`ε ≤ 1`, weight `1`): the point `x = 0` is far (not near) and its
gap is in `(0, δ)`. -/
theorem c4_far_miss_measured {τ K δ : Rat} (hτ : 0 < τ) (hK : 1 ≤ K)
    (hKτ : (K + 1) * τ ≤ 1) (hδ : 0 < δ) :
    ∃ ε U, 0 < U ∧ ¬ near K τ (measure1 ε) ∧ 0 < gap1 ε U 0 ∧ gap1 ε U 0 < δ := by
  obtain ⟨ε, U, h1, h2, hU, h4, h5⟩ := c4_far_miss_tiny_gap hτ hK hKτ hδ
  have hε : 0 < ε := by
    have := Rat.mul_le_mul_of_nonneg_left (show 0 ≤ K by grind) (show 0 ≤ τ by grind)
    grind
  have hm := c2_measure1 τ K hε h2
  have hg := (c1_one_column_optimum hε hU).2.2.2.2.2
  exact ⟨ε, U, hU, fun hn => by have := hm.2.mp hn; grind, by rw [hg]; exact h4,
    by rw [hg]; exact h5⟩

/-! ### The two-column LP M(a, c) (`mixedRowLP`):
  minimize −x0 − c·x1  subject to  a·x0 + x1 ≤ 1,  0 ≤ x0 ≤ 10,  0 ≤ x1 ≤ 10 -/

/-- Feasibility in M(a, c). -/
def feasM (a x0 x1 : Rat) : Prop :=
  a * x0 + x1 ≤ 1 ∧ 0 ≤ x0 ∧ x0 ≤ 10 ∧ 0 ≤ x1 ∧ x1 ≤ 10

/-- Objective of M(a, c): `−x0 − c·x1`. -/
def objM (c x0 x1 : Rat) : Rat := -x0 - c * x1

/-- The optimum value of M(a, c) (proved in C6): `−10 − c·(1 − 10·a)`. -/
def optM (a c : Rat) : Rat := -10 - c * (1 - 10 * a)

/-- The gap of a point of M(a, c): its objective minus the optimum value. -/
def gapM (a c x0 x1 : Rat) : Rat := objM c x0 x1 - optM a c

/-- C5. `(10, 0)` is feasible with objective `−10` (uses `10·a < 1`). -/
theorem c5_point_feasible {a c : Rat} (_ha : 0 < a) (ha10 : 10 * a < 1) :
    feasM a 10 0 ∧ objM c 10 0 = -10 := by
  refine ⟨⟨by grind, by grind, by grind, by grind, by grind⟩, ?_⟩
  unfold objM; grind

/-- C6. `(10, 1 − 10·a)` is feasible with objective `−10 − c·(1 − 10·a)`, and it is optimal:
every feasible `(x0, x1)` has `−x0 − c·x1 ≥ −10 − c·(1 − 10·a)` (uses `c > 0` and
`c·a ≤ 1`). -/
theorem c6_optimum {a c : Rat} (ha : 0 < a) (ha10 : 10 * a < 1) (hc : 0 < c)
    (hca : c * a ≤ 1) :
    feasM a 10 (1 - 10 * a) ∧ objM c 10 (1 - 10 * a) = optM a c ∧
    ∀ x0 x1, feasM a x0 x1 → optM a c ≤ objM c x0 x1 := by
  refine ⟨⟨by grind, by grind, by grind, by grind, by grind⟩, by unfold objM optM; grind, ?_⟩
  intro x0 x1 hx
  unfold feasM at hx
  have h1 := Rat.mul_nonneg (show 0 ≤ c by grind) (show 0 ≤ 1 - a * x0 - x1 by grind)
  have h2 := Rat.mul_nonneg (show 0 ≤ 1 - c * a by grind) (show 0 ≤ 10 - x0 by grind)
  unfold optM objM
  grind

/-- C7. The gap of `(10, 0)` is `c·(1 − 10·a) > 0`; for `c = 1` and `a ≤ 1/1000` it is at
least `99/100`. -/
theorem c7_gap {a c : Rat} (_ha : 0 < a) (ha10 : 10 * a < 1) (hc : 0 < c) :
    gapM a c 10 0 = c * (1 - 10 * a) ∧ 0 < gapM a c 10 0 ∧
    (c = 1 → a ≤ 1 / 1000 → 99 / 100 ≤ gapM a c 10 0) := by
  have hg : gapM a c 10 0 = c * (1 - 10 * a) := by
    unfold gapM objM optM; grind
  refine ⟨hg, ?_, ?_⟩
  · rw [hg]
    have := Rat.mul_lt_mul_of_pos_left (show 0 < 1 - 10 * a by grind) hc
    grind
  · intro h1 ha
    rw [hg, h1]
    grind

/-- Reduced costs of `(x0, x1)` in M(a, c) for a row dual `y`: `(−1 − y·a, −c − y·1)`. -/
def reducedCostM (a c y : Rat) : Rat × Rat := (-1 - y * a, -c - y * 1)

/-- What is measured at `(10, 0)` with the row's slack basic (`y = 0`): the reduced-cost sign
of `x0` (nonbasic at its upper bound `10`) and of `x1` (nonbasic at its lower bound `0`), each
with weight `max 1 |cost|`.  (The bounds and the row hold exactly at `(10, 0)` when
`10·a ≤ 1`: excess `0`; they are not listed.) -/
def measureM (a c : Rat) : List (Rat × Rat) :=
  [(excessAtUpper (reducedCostM a c 0).1, rcWeight (-1)),
   (excessAtLower (reducedCostM a c 0).2, rcWeight (-c))]

/-- C8 (definitions). With `y = 0` the reduced cost of `x1` is its cost `−c` and of `x0` is
`−1`; at `(10, 0)` `x0` has the right sign (excess `0`), `x1` the wrong sign by `c`; for
`0 < c ≤ 1` both weights are `1`, so the measurement is `[(0, 1), (c, 1)]`. -/
theorem c8_definitions {a c : Rat} (hc : 0 < c) (hc1 : c ≤ 1) :
    reducedCostM a c 0 = (-1, -c) ∧ measureM a c = [(0, 1), (c, 1)] := by
  have hr : reducedCostM a c 0 = (-1, -c) := by
    unfold reducedCostM; rw [Prod.mk.injEq]; constructor <;> grind
  refine ⟨hr, ?_⟩
  unfold measureM
  rw [hr]
  have e0 : excessAtUpper (-1) = 0 := by unfold excessAtUpper; grind
  have e1 : excessAtLower (-c) = c := by unfold excessAtLower; grind
  have w0 : rcWeight (-1) = 1 := by unfold rcWeight qabs; grind
  have w1 : rcWeight (-c) = 1 := by unfold rcWeight qabs; grind
  simp only [e0, e1, w0, w1]

/-- C8 (i). For `c = 1` the point `(10, 0)` is far for every `K` with `K·τ < 1`. -/
theorem c8_far_when_c_one {a τ K : Rat} (hKτ : K * τ < 1) :
    ¬ near K τ (measureM a 1) := by
  rw [(c8_definitions (a := a) (show (0 : Rat) < 1 by decide) (by decide)).2]
  unfold near
  rw [holdsAt_pair]
  grind

/-- C8 (ii). For `c = 5·τ` with `τ > 0`, `5·τ ≤ 1` and `K ≥ 5`, the point `(10, 0)` is near
and not clean, and its gap is `< 5·τ` (uses `0 < a`; `10·a < 1` is a model hypothesis, not
needed here). -/
theorem c8_near_when_c_five_tau {a τ K : Rat} (ha : 0 < a) (_ha10 : 10 * a < 1)
    (hτ : 0 < τ) (h5 : 5 * τ ≤ 1) (hK : 5 ≤ K) :
    near K τ (measureM a (5 * τ)) ∧ ¬ clean τ (measureM a (5 * τ)) ∧
    gapM a (5 * τ) 10 0 < 5 * τ := by
  rw [(c8_definitions (a := a) (show 0 < 5 * τ by grind) h5).2]
  have hKτ := Rat.mul_le_mul_of_nonneg_left hK (show 0 ≤ τ by grind)
  have hK0 := Rat.mul_nonneg (show 0 ≤ K by grind) (show 0 ≤ τ by grind)
  refine ⟨?_, ?_, ?_⟩
  · unfold near; rw [holdsAt_pair]; grind
  · unfold clean; rw [holdsAt_pair]; grind
  · have hg : gapM a (5 * τ) 10 0 = 5 * τ * (1 - 10 * a) := by
      unfold gapM objM optM; grind
    rw [hg]
    have := Rat.mul_lt_mul_of_pos_left (show 0 < 10 * a by grind) (show 0 < 5 * τ by grind)
    grind

/-- C8 (ii) at the owner's limit `K = 10`. -/
theorem c8_near_at_Klimit {a τ : Rat} (ha : 0 < a) (ha10 : 10 * a < 1)
    (hτ : 0 < τ) (h5 : 5 * τ ≤ 1) :
    near Klimit τ (measureM a (5 * τ)) ∧ ¬ clean τ (measureM a (5 * τ)) ∧
    gapM a (5 * τ) 10 0 < 5 * τ :=
  c8_near_when_c_five_tau ha ha10 hτ h5 (by unfold Klimit; decide)

/-! ### The two-column LP N(a, c, R, U), a generalisation of M(a, c):
  minimize −x0 − c·x1  subject to  a·x0 + x1 ≤ R,  0 ≤ x0 ≤ 10,  0 ≤ x1 ≤ U
  Hypotheses (as needed): 0 < a, 10·a < R, R ≤ U, 0 < c, c·a ≤ 1. -/

/-- Feasibility in N(a, c, R, U). -/
def feasN (a R U x0 x1 : Rat) : Prop :=
  a * x0 + x1 ≤ R ∧ 0 ≤ x0 ∧ x0 ≤ 10 ∧ 0 ≤ x1 ∧ x1 ≤ U

/-- The optimum value of N(a, c, R, U) (proved in C9): `−10 − c·(R − 10·a)`. -/
def optN (a c R : Rat) : Rat := -10 - c * (R - 10 * a)

/-- The gap of a point of N(a, c, R, U): its objective (`objM`) minus the optimum value. -/
def gapN (a c R x0 x1 : Rat) : Rat := objM c x0 x1 - optN a c R

/-- C9. `(10, 0)` is feasible with objective `−10`; `(10, R − 10·a)` is feasible with
objective `−10 − c·(R − 10·a)` and is optimal; so the gap of `(10, 0)` is `c·(R − 10·a)`. -/
theorem c9_N_optimum {a c R U : Rat} (ha : 0 < a) (haR : 10 * a < R) (hRU : R ≤ U)
    (hc : 0 < c) (hca : c * a ≤ 1) :
    feasN a R U 10 0 ∧ objM c 10 0 = -10 ∧
    feasN a R U 10 (R - 10 * a) ∧ objM c 10 (R - 10 * a) = optN a c R ∧
    (∀ x0 x1, feasN a R U x0 x1 → optN a c R ≤ objM c x0 x1) ∧
    gapN a c R 10 0 = c * (R - 10 * a) := by
  refine ⟨⟨by grind, by grind, by grind, by grind, by grind⟩, by unfold objM; grind,
    ⟨by grind, by grind, by grind, by grind, by grind⟩, by unfold objM optN; grind, ?_,
    by unfold gapN objM optN; grind⟩
  intro x0 x1 hx
  unfold feasN at hx
  have h1 := Rat.mul_nonneg (show 0 ≤ c by grind) (show 0 ≤ R - a * x0 - x1 by grind)
  have h2 := Rat.mul_nonneg (show 0 ≤ 1 - c * a by grind) (show 0 ≤ 10 - x0 by grind)
  unfold optN objM
  grind

/-- With the row's slack basic (`y = 0`) the reduced costs of N(a, c, R, U) do not involve
`R` or `U`, so the point `(10, 0)` of N has the measurement `measureM a c` of C8. -/
def measureN (a c : Rat) : List (Rat × Rat) := measureM a c

/-- C10 (a near miss with a large gap, the solver's measured case). With `τ > 0`, `c = 5·τ`,
`5·τ ≤ 1`, `K ≥ 5`: the point `(10, 0)` is not clean and is near; its gap is
`5·τ·(R − 10·a)`. -/
theorem c10_near_miss_gap {a τ K R : Rat} (hτ : 0 < τ) (h5 : 5 * τ ≤ 1) (hK : 5 ≤ K) :
    ¬ clean τ (measureN a (5 * τ)) ∧ near K τ (measureN a (5 * τ)) ∧
    gapN a (5 * τ) R 10 0 = 5 * τ * (R - 10 * a) := by
  unfold measureN
  rw [(c8_definitions (a := a) (show 0 < 5 * τ by grind) h5).2]
  have hKτ := Rat.mul_le_mul_of_nonneg_left hK (show 0 ≤ τ by grind)
  have hK0 := Rat.mul_nonneg (show 0 ≤ K by grind) (show 0 ≤ τ by grind)
  refine ⟨?_, ?_, by unfold gapN objM optN; grind⟩
  · unfold clean; rw [holdsAt_pair]; grind
  · unfold near; rw [holdsAt_pair]; grind

/-- C10 (in particular). With `a`, `c = 5·τ`, `τ` fixed (`τ > 0`), for every `G` there is an
`R > 10·a` (take `U = R`) for which the gap of `(10, 0)` exceeds `G`.  (Witness:
`R = 10·a + (max G 0 + 1)/(5·τ)`.) -/
theorem c10_gap_unbounded {a τ : Rat} (G : Rat) (hτ : 0 < τ) :
    ∃ R, 10 * a < R ∧ R ≤ R ∧ G < gapN a (5 * τ) R 10 0 := by
  have hε : 0 < 5 * τ := by grind
  have hA : 0 < max G 0 + 1 := by grind
  obtain ⟨ht, hc⟩ := div_pos_cancel hA hε
  refine ⟨10 * a + (max G 0 + 1) / (5 * τ), by grind, Rat.le_refl, ?_⟩
  have : 5 * τ * ((max G 0 + 1) / (5 * τ)) = max G 0 + 1 := by
    rw [Rat.mul_comm]; exact hc
  unfold gapN objM optN
  grind

/-- C11 (a far miss with a small gap). With `τ > 0`, `K ≥ 1`, `c ≤ 1` and `c > K·τ`, the
point `(10, 0)` is far (not near); and for every `δ > 0` there is an `R` with `10·a < R` and
gap `c·(R − 10·a) < δ`.  (Witness: `R = 10·a + (δ/2)/c`.) -/
theorem c11_far_miss_small_gap {a c τ K : Rat} (hτ : 0 < τ) (hK : 1 ≤ K) (hc1 : c ≤ 1)
    (hcK : K * τ < c) :
    ¬ near K τ (measureN a c) ∧
    ∀ δ, 0 < δ → ∃ R, 10 * a < R ∧ c * (R - 10 * a) < δ := by
  have hKτ := Rat.mul_le_mul_of_nonneg_left hK (show 0 ≤ τ by grind)
  have hc : 0 < c := by grind
  refine ⟨?_, ?_⟩
  · unfold measureN
    rw [(c8_definitions (a := a) hc hc1).2]
    unfold near; rw [holdsAt_pair]; grind
  · intro δ hδ
    obtain ⟨ht, hq⟩ := div_pos_cancel (show 0 < δ / 2 by grind) hc
    refine ⟨10 * a + δ / 2 / c, by grind, ?_⟩
    have : c * (δ / 2 / c) = δ / 2 := by rw [Rat.mul_comm]; exact hq
    grind

/-! ## Section D — the inputs of the table: certificates and measured flags

  The LP: minimize `cᵀx` subject to `lo_j ≤ x_j ≤ hi_j` and `rl_i ≤ (A·x)_i ≤ ru_i`, a bound
  `none` being absent.  Encoding as in `RayCheck.lean`: vectors `Fin n → Rat`, bounds
  `Fin n → Option Rat`, `A : Fin m → Fin n → Rat` with row `i` equal to `A i`, and
  `(A·x)_i = dot (A i) x`.  The definitions copied from `RayCheck.lean` live in the
  sub-namespace `D`. -/

namespace D

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- `Within lo hi x`: every present column bound holds at `x`. -/
def Within {n : Nat} (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- `RowHolds a rl ru x`: the row `rl ≤ aᵀx ≤ ru` holds at `x` (a missing bound imposes
nothing). -/
def RowHolds {n : Nat} (a : Fin n → Rat) (rl ru : Option Rat) (x : Fin n → Rat) : Prop :=
  (∀ l, rl = some l → l ≤ dot a x) ∧ (∀ u, ru = some u → dot a x ≤ u)

/-- `Feasible A lo hi rl ru x`: columns within their present bounds and every row activity
within its present bounds. -/
def Feasible {n m : Nat} (A : Fin m → Fin n → Rat) (lo hi : Fin n → Option Rat)
    (rl ru : Fin m → Option Rat) (x : Fin n → Rat) : Prop :=
  Within lo hi x ∧ ∀ i, RowHolds (A i) (rl i) (ru i) x

/-- `colSum A r j` is `z_j = Σ_i A_ij · r_i`. -/
def colSum {m n : Nat} (A : Fin m → Fin n → Rat) (r : Fin m → Rat) (j : Fin n) : Rat :=
  sumN m (fun i => A i j * r i)

/-- The leaning of `farkasCheck`: a positive `r_i` leans on the row's lower bound, a negative
one on its upper bound; a positive `z_j` leans on the column's upper bound, a negative one on
its lower bound.  `rb i` / `cb j` is the bound leaned on; a zero multiplier leans on nothing
(no condition, and its term in `farkasValue` is `0 · _ = 0`). -/
def Leans {m n : Nat} (A : Fin m → Fin n → Rat) (lo hi : Fin n → Option Rat)
    (rl ru : Fin m → Option Rat) (r rb : Fin m → Rat) (cb : Fin n → Rat) : Prop :=
  (∀ i, 0 < r i → rl i = some (rb i)) ∧ (∀ i, r i < 0 → ru i = some (rb i)) ∧
  (∀ j, 0 < colSum A r j → hi j = some (cb j)) ∧ (∀ j, colSum A r j < 0 → lo j = some (cb j))

/-- The OPPOSITE leaning (used only to show that the convention matters, D2). -/
def LeansSwapped {m n : Nat} (A : Fin m → Fin n → Rat) (lo hi : Fin n → Option Rat)
    (rl ru : Fin m → Option Rat) (r rb : Fin m → Rat) (cb : Fin n → Rat) : Prop :=
  (∀ i, 0 < r i → ru i = some (rb i)) ∧ (∀ i, r i < 0 → rl i = some (rb i)) ∧
  (∀ j, 0 < colSum A r j → lo j = some (cb j)) ∧ (∀ j, colSum A r j < 0 → hi j = some (cb j))

/-- `value = Σ_i r_i · rb_i − Σ_j z_j · cb_j`. -/
def farkasValue {m n : Nat} (A : Fin m → Fin n → Rat) (r rb : Fin m → Rat) (cb : Fin n → Rat) :
    Rat :=
  sumN m (fun i => r i * rb i) - sumN n (fun j => colSum A r j * cb j)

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

/-- The exchange of sums: `Σ_i r_i·(Σ_j A_ij·x_j) = Σ_j (Σ_i A_ij·r_i)·x_j`. -/
theorem sumN_exchange : ∀ (m n : Nat) (A : Fin m → Fin n → Rat) (r : Fin m → Rat)
    (x : Fin n → Rat),
    sumN m (fun i => r i * sumN n (fun j => A i j * x j)) =
    sumN n (fun j => sumN m (fun i => A i j * r i) * x j) := by
  intro m
  induction m with
  | zero =>
    intro n A r x
    have h := sumN_mul n 0 x
    simp only [sumN]
    grind
  | succ m ih =>
    intro n A r x
    have h := ih n (fun i => A i.castSucc) (fun i => r i.castSucc) x
    simp only [sumN]
    rw [h]
    have e : (fun j => (sumN m (fun i => A i.castSucc j * r i.castSucc) +
        A (Fin.last m) j * r (Fin.last m)) * x j) =
        (fun j => sumN m (fun i => A i.castSucc j * r i.castSucc) * x j +
          r (Fin.last m) * (A (Fin.last m) j * x j)) := by
      funext j; grind
    rw [e, sumN_add, sumN_mul]

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

end D

open D

/-! ### D1 — a crossed bound proves infeasibility -/

/-- D1. A column whose bounds are crossed (`u < l`) admits no feasible point. -/
theorem d1_crossed_column {m n : Nat} (A : Fin m → Fin n → Rat) (lo hi : Fin n → Option Rat)
    (rl ru : Fin m → Option Rat) (j : Fin n) (l u : Rat)
    (hl : lo j = some l) (hu : hi j = some u) (h : u < l) :
    ¬ ∃ x, Feasible A lo hi rl ru x := by
  rintro ⟨x, hx, _⟩
  have h1 := (hx j).1 l hl
  have h2 := (hx j).2 u hu
  grind

/-- D1. A row whose bounds are crossed (`u < l`) admits no feasible point. -/
theorem d1_crossed_row {m n : Nat} (A : Fin m → Fin n → Rat) (lo hi : Fin n → Option Rat)
    (rl ru : Fin m → Option Rat) (i : Fin m) (l u : Rat)
    (hl : rl i = some l) (hu : ru i = some u) (h : u < l) :
    ¬ ∃ x, Feasible A lo hi rl ru x := by
  rintro ⟨x, _, hr⟩
  have h1 := (hr i).1 l hl
  have h2 := (hr i).2 u hu
  grind

/-- D1. The code's toleranced rule (crossed when `l − u > τ·(1 + |l|)`), for `0 ≤ τ`, implies
`u < l`: it never calls a feasible pair crossed. -/
theorem d1_toleranced_cross_is_exact {τ l u : Rat} (hτ : 0 ≤ τ)
    (h : l - u > τ * (1 + qabs l)) : u < l := by
  have hq : 0 ≤ qabs l := by unfold qabs; split <;> grind
  have := Rat.mul_nonneg hτ (show 0 ≤ 1 + qabs l by grind)
  grind

/-- D1 (proved: the toleranced rule is not complete). `τ = 1/10^7`, `l = 0`, `u = −1/10^8`:
the pair is exactly crossed (`u < l`, so infeasible by D1) but `l − u = 1/10^8` is not
`> τ·(1 + |0|) = 1/10^7`. -/
theorem d1_toleranced_cross_not_complete :
    ∃ τ l u : Rat, 0 < τ ∧ u < l ∧ ¬ (l - u > τ * (1 + qabs l)) := by
  refine ⟨1 / 10000000, 0, -1 / 100000000, by grind, by grind, ?_⟩
  have : qabs 0 = 0 := by unfold qabs; grind
  rw [this]
  grind

/-! ### D2 — the Farkas test, easy direction -/

/-- D2. With the leaning of `farkasCheck` and `0 < value`, no point is feasible.  (For a
feasible `x`: `r_i·rb_i ≤ r_i·(A·x)_i` and `z_j·x_j ≤ z_j·cb_j` termwise, so
`value ≤ Σ_i r_i·(A·x)_i − Σ_j z_j·x_j = 0` by the exchange of sums.) -/
theorem d2_farkas_proves_infeasible {m n : Nat} {A : Fin m → Fin n → Rat}
    {lo hi : Fin n → Option Rat} {rl ru : Fin m → Option Rat} {r rb : Fin m → Rat}
    {cb : Fin n → Rat} (h : Leans A lo hi rl ru r rb cb) (hv : 0 < farkasValue A r rb cb) :
    ¬ ∃ x, Feasible A lo hi rl ru x := by
  rintro ⟨x, hx, hrow⟩
  obtain ⟨hpos, hneg, hzpos, hzneg⟩ := h
  have hr : ∀ i, r i * rb i ≤ r i * dot (A i) x := by
    intro i
    by_cases h1 : 0 < r i
    · have hb := (hrow i).1 (rb i) (hpos i h1)
      exact Rat.mul_le_mul_of_nonneg_left hb (by grind)
    · by_cases h2 : r i < 0
      · have hb := (hrow i).2 (rb i) (hneg i h2)
        have := Rat.mul_le_mul_of_nonneg_left hb (show 0 ≤ -r i by grind)
        grind
      · have h0 : r i = 0 := by grind
        rw [h0]; grind
  have hc : ∀ j, colSum A r j * x j ≤ colSum A r j * cb j := by
    intro j
    by_cases h1 : 0 < colSum A r j
    · have hb := (hx j).2 (cb j) (hzpos j h1)
      exact Rat.mul_le_mul_of_nonneg_left hb (by grind)
    · by_cases h2 : colSum A r j < 0
      · have hb := (hx j).1 (cb j) (hzneg j h2)
        have := Rat.mul_le_mul_of_nonneg_left hb (show 0 ≤ -colSum A r j by grind)
        grind
      · have h0 : colSum A r j = 0 := by grind
        rw [h0]; grind
  have s1 := sumN_le m _ _ hr
  have s2 := sumN_le n _ _ hc
  have ex := sumN_exchange m n A r x
  unfold farkasValue at hv
  unfold dot at s1
  unfold colSum at s2 hv
  grind

/-- D2. The same when the hypotheses and `0 < value` hold for `−r` (the code accepts the
multipliers or their negation). -/
theorem d2_negated_farkas_proves_infeasible {m n : Nat} {A : Fin m → Fin n → Rat}
    {lo hi : Fin n → Option Rat} {rl ru : Fin m → Option Rat} {r rb : Fin m → Rat}
    {cb : Fin n → Rat} (h : Leans A lo hi rl ru (fun i => -r i) rb cb)
    (hv : 0 < farkasValue A (fun i => -r i) rb cb) :
    ¬ ∃ x, Feasible A lo hi rl ru x :=
  d2_farkas_proves_infeasible h hv

/-- D2 (proved: the sign convention matters).  One row, one column: `A = [1]`,
`0 ≤ x ≤ 1`, `0 ≤ x ≤ 1` as a row; `x = 0` is feasible.  With `r = 1` (so `z = 1`) and the
OPPOSITE leaning (`r > 0` on the row's upper bound `rb = 1`, `z > 0` on the column's lower
bound `cb = 0`), `value = 1·1 − 1·0 = 1 > 0`. -/
theorem d2_sign_matters :
    ∃ (A : Fin 1 → Fin 1 → Rat) (lo hi rl ru : Fin 1 → Option Rat) (x r rb cb : Fin 1 → Rat),
      Feasible A lo hi rl ru x ∧ LeansSwapped A lo hi rl ru r rb cb ∧
      0 < farkasValue A r rb cb := by
  have hz : colSum (fun (_ : Fin 1) (_ : Fin 1) => (1 : Rat)) (fun _ => 1) =
      fun (_ : Fin 1) => (1 : Rat) := by
    funext j; unfold colSum; rw [sumN_one]; grind
  have hd : ∀ i : Fin 1, dot ((fun (_ : Fin 1) (_ : Fin 1) => (1 : Rat)) i)
      (fun (_ : Fin 1) => (0 : Rat)) = 0 := by
    intro i; unfold dot; rw [sumN_one]; grind
  refine ⟨fun _ _ => 1, fun _ => some 0, fun _ => some 1, fun _ => some 0, fun _ => some 1,
    fun _ => 0, fun _ => 1, fun _ => 1, fun _ => 0, ⟨?_, ?_⟩, ?_, ?_⟩
  · intro j
    refine ⟨?_, ?_⟩ <;> intro b hb <;> simp only [Option.some.injEq] at hb <;> grind
  · intro i
    rw [RowHolds, hd i]
    refine ⟨?_, ?_⟩ <;> intro b hb <;> simp only [Option.some.injEq] at hb <;> grind
  · refine ⟨fun _ _ => rfl, fun _ h => by grind, ?_, ?_⟩
    · intro j _; rfl
    · intro j h; rw [hz] at h; grind
  · unfold farkasValue
    rw [hz, sumN_one, sumN_one]
    grind

/-! ### D3 — the table fed with measured flags -/

/-- How the second run ended. -/
inductive Ending
  | optimal
  | limit
  | failure
  | infeasible
  | unbounded
  deriving DecidableEq, Repr

/-- The `SecondEnd` the table is fed, from the ending and the measured flags. -/
def secondEnd (e : Ending) (cleanSecond nearSecond certI certU : Bool) : SecondEnd :=
  match e with
  | .optimal => if cleanSecond then .optimalClean else .optimalViolated nearSecond
  | .limit => .limit
  | .failure => .failure
  | .infeasible => .claim certI
  | .unbounded => .claim certU

/-- What is returned. -/
def chosen (firstNear : Bool) (e : Ending) (cleanSecond nearSecond certI certU : Bool) :
    Returned :=
  newTable firstNear (secondEnd e cleanSecond nearSecond certI certU)

/-- D3. With the flags being the measured facts, an answer returned as optimal is the second
run's, clean or near, or the first run's, near. -/
theorem d3_optimal_is_clean_or_near {K τ : Rat} {m1 m2 : List (Rat × Rat)}
    (firstNear : Bool) (e : Ending) (cleanSecond nearSecond certI certU : Bool)
    (hf : firstNear = true ↔ near K τ m1) (hc : cleanSecond = true ↔ clean τ m2)
    (hn : nearSecond = true ↔ near K τ m2)
    (h : returnedIsOptimal firstNear (secondEnd e cleanSecond nearSecond certI certU) = true) :
    (chosen firstNear e cleanSecond nearSecond certI certU = .second ∧
      (clean τ m2 ∨ near K τ m2)) ∨
    (chosen firstNear e cleanSecond nearSecond certI certU = .first ∧ near K τ m1) := by
  apply b2_semantic firstNear _ hf _ _ h
  · intro hs
    cases e <;> cases cleanSecond <;> simp [secondEnd] at hs ⊢
    exact hc.mp rfl
  · intro sn hs
    cases e <;> cases cleanSecond <;> simp [secondEnd] at hs ⊢
    rw [← hs]; exact hn

/-- D3. A claim is returned (`second`) only with its certificate. -/
theorem d3_claim_only_with_certificate (firstNear cs ns certI certU : Bool) :
    (chosen firstNear .infeasible cs ns certI certU = .second → certI = true) ∧
    (chosen firstNear .unbounded cs ns certI certU = .second → certU = true) :=
  ⟨b5_claim_second_only_if_certified firstNear certI,
   b5_claim_second_only_if_certified firstNear certU⟩

/-- D3. A certified claim is returned, for every value of the other flags. -/
theorem d3_certified_claim_is_returned (firstNear cs ns certI certU : Bool) :
    chosen firstNear .infeasible cs ns true certU = .second ∧
    chosen firstNear .unbounded cs ns certI true = .second :=
  ⟨(b4_healthy_untouched firstNear).2, (b4_healthy_untouched firstNear).2⟩

/-- D3 as stated (without a sign condition on the weights) is FALSE.  Counterexample:
`K = 2`, `τ = 1`, `m1 = [(−1, −1)]`: clean (`−1 ≤ 1·(1·(−1))`) but not near
(`−1 ≰ 2·(1·(−1)) = −2`), so `firstNear = false`, and an optimal second run that is neither
clean nor near gives `chosen false .optimal false false _ _ = .failure`. -/
theorem d3_clean_first_is_never_failed_refuted :
    ¬ ∀ (K τ : Rat) (m1 : List (Rat × Rat)) (firstNear : Bool),
      clean τ m1 → 1 ≤ K → 0 ≤ τ → (firstNear = true ↔ near K τ m1) →
      ∀ (e : Ending) (cs ns certI certU : Bool),
        chosen firstNear e cs ns certI certU ≠ .failure := by
  intro h
  have hcl : clean 1 [((-1 : Rat), (-1 : Rat))] := by
    unfold clean; rw [holdsAt_single]; grind
  have hfn : (false = true) ↔ near 2 1 [((-1 : Rat), (-1 : Rat))] := by
    unfold near; rw [holdsAt_single]; grind
  exact h 2 1 _ false hcl (by grind) (by grind) hfn .optimal false false false false rfl

/-- D3 with the model's sign condition on the weights (`0 ≤ w` for every measured quantity of
the first answer; the model has `w ≥ 1`): a clean first answer is never failed, and it is
returned unless the second run ended clean-optimal or with a certified claim, in which case
the second run's answer is returned. -/
theorem d3_clean_first_is_never_failed {K τ : Rat} {m1 : List (Rat × Rat)} (firstNear : Bool)
    (hw : ∀ p ∈ m1, 0 ≤ p.2) (hcl : clean τ m1) (hK : 1 ≤ K) (hτ : 0 ≤ τ)
    (hf : firstNear = true ↔ near K τ m1) (e : Ending) (cs ns certI certU : Bool) :
    chosen firstNear e cs ns certI certU ≠ .failure ∧
    ((e = .optimal ∧ cs = true) ∨ (e = .infeasible ∧ certI = true) ∨
      (e = .unbounded ∧ certU = true) → chosen firstNear e cs ns certI certU = .second) ∧
    (¬ ((e = .optimal ∧ cs = true) ∨ (e = .infeasible ∧ certI = true) ∨
      (e = .unbounded ∧ certU = true)) → chosen firstNear e cs ns certI certU = .first) := by
  have h1 : firstNear = true := hf.mpr (a2_clean_near hK hτ hw hcl)
  subst h1
  cases e <;> cases cs <;> cases certI <;> cases certU <;>
    simp [chosen, secondEnd, newTable]

/-- D3. A failed or limited second run: with a far first answer the second run's ending is
returned; with a near one the first answer is. -/
theorem d3_far_first_failed_second (cs ns certI certU : Bool) :
    chosen false .failure cs ns certI certU = .second ∧
    chosen false .limit cs ns certI certU = .second ∧
    chosen true .failure cs ns certI certU = .first ∧
    chosen true .limit cs ns certI certU = .first :=
  ⟨rfl, rfl, rfl, rfl⟩

/-- D3 + D1 + D2. If the "infeasible" certificate holds in any of its forms (Farkas for `r`,
Farkas for `−r`, a crossed column, a crossed row), no point is feasible. -/
theorem d3_certified_infeasible_has_no_point {m n : Nat} (A : Fin m → Fin n → Rat)
    (lo hi : Fin n → Option Rat) (rl ru : Fin m → Option Rat) (r : Fin m → Rat)
    (h : (∃ rb cb, Leans A lo hi rl ru r rb cb ∧ 0 < farkasValue A r rb cb) ∨
      (∃ rb cb, Leans A lo hi rl ru (fun i => -r i) rb cb ∧
        0 < farkasValue A (fun i => -r i) rb cb) ∨
      (∃ j l u, lo j = some l ∧ hi j = some u ∧ u < l) ∨
      (∃ i l u, rl i = some l ∧ ru i = some u ∧ u < l)) :
    ¬ ∃ x, Feasible A lo hi rl ru x := by
  rcases h with ⟨rb, cb, hl, hv⟩ | ⟨rb, cb, hl, hv⟩ | ⟨j, l, u, h1, h2, h3⟩ |
      ⟨i, l, u, h1, h2, h3⟩
  · exact d2_farkas_proves_infeasible hl hv
  · exact d2_negated_farkas_proves_infeasible hl hv
  · exact d1_crossed_column A lo hi rl ru j l u h1 h2 h3
  · exact d1_crossed_row A lo hi rl ru i l u h1 h2 h3

end UnscaledResolve

#print axioms UnscaledResolve.a1_holdsAt_mono
#print axioms UnscaledResolve.a2_clean_near
#print axioms UnscaledResolve.a3_holdsAt_scale
#print axioms UnscaledResolve.a3_near_iff_clean_scaled
#print axioms UnscaledResolve.b1_new_eq_old_when_first_near
#print axioms UnscaledResolve.b2_optimal_is_clean_or_near
#print axioms UnscaledResolve.b2_semantic
#print axioms UnscaledResolve.b3_far_first_never_returned
#print axioms UnscaledResolve.b4_healthy_untouched
#print axioms UnscaledResolve.b5_claim_second_only_if_certified
#print axioms UnscaledResolve.c1_one_column_optimum
#print axioms UnscaledResolve.c2_definitions
#print axioms UnscaledResolve.c2_not_clean_iff
#print axioms UnscaledResolve.c2_near_iff
#print axioms UnscaledResolve.c2_measure1
#print axioms UnscaledResolve.c3_near_miss_any_gap
#print axioms UnscaledResolve.c3_near_miss_measured
#print axioms UnscaledResolve.c4_far_miss_tiny_gap
#print axioms UnscaledResolve.c4_far_miss_measured
#print axioms UnscaledResolve.c5_point_feasible
#print axioms UnscaledResolve.c6_optimum
#print axioms UnscaledResolve.c7_gap
#print axioms UnscaledResolve.c8_definitions
#print axioms UnscaledResolve.c8_far_when_c_one
#print axioms UnscaledResolve.c8_near_when_c_five_tau
#print axioms UnscaledResolve.c8_near_at_Klimit
#print axioms UnscaledResolve.c9_N_optimum
#print axioms UnscaledResolve.c10_near_miss_gap
#print axioms UnscaledResolve.c10_gap_unbounded
#print axioms UnscaledResolve.c11_far_miss_small_gap
#print axioms UnscaledResolve.d1_crossed_column
#print axioms UnscaledResolve.d1_crossed_row
#print axioms UnscaledResolve.d1_toleranced_cross_is_exact
#print axioms UnscaledResolve.d1_toleranced_cross_not_complete
#print axioms UnscaledResolve.d2_farkas_proves_infeasible
#print axioms UnscaledResolve.d2_negated_farkas_proves_infeasible
#print axioms UnscaledResolve.d2_sign_matters
#print axioms UnscaledResolve.d3_optimal_is_clean_or_near
#print axioms UnscaledResolve.d3_claim_only_with_certificate
#print axioms UnscaledResolve.d3_certified_claim_is_returned
#print axioms UnscaledResolve.d3_clean_first_is_never_failed_refuted
#print axioms UnscaledResolve.d3_clean_first_is_never_failed
#print axioms UnscaledResolve.d3_far_first_failed_second
#print axioms UnscaledResolve.d3_certified_infeasible_has_no_point
