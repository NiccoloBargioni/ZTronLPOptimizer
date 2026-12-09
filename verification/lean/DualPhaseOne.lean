/-
  DualPhaseOne.lean — exact-arithmetic mathematics behind the "dual phase 1 by a boxed
  subproblem" of SPECIFICATION-v0.2.md §4.5 (Koberstein 2005; the HiGHS construction).

  Everything here is over `Rat`; there is no floating point and there are no tolerances.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/DualPhaseOne.lean

  Encoding.
  * `n` variables (structural columns and row logicals together), `k` rows.  The system is
    the homogeneous logical form `M·x = 0`, written `∀ i, dot (M i) x = 0`.  Every theorem is
    proved for an arbitrary `M : Fin k → Fin n → Rat`; the solver's `M = [A  −I]` is a special
    case (the examples at the end use `M = [1 −1 −1]`).
  * Costs `c : Fin n → Rat`; row multipliers `y : Fin k → Rat`; reduced costs
    `rc M c y j = c_j − Σ_i M_ij·y_i` (`d_j` in the comments).
  * `Kind`: `free`, `lowerOnly`, `upperOnly`, `boxed` (a fixed variable is boxed).
  * Phase-1 box `[boxLo F k, boxHi F k]`: free ↦ [−F, F], lowerOnly ↦ [0, 1],
    upperOnly ↦ [−1, 0], boxed ↦ [0, 0].  `InBox F k t`.
  * Recession cone `InCone k t`: lowerOnly t ≥ 0, upperOnly t ≤ 0, boxed t = 0, free anything.
  * `DualOK k d` (dual feasible for the true bounds): lowerOnly d ≥ 0, upperOnly d ≤ 0,
    free d = 0, boxed nothing.
  * `infeas k d` (true dual infeasibility): lowerOnly max(−d, 0), upperOnly max(d, 0),
    free |d|, boxed 0.  `weight F k`: F for free, 1 otherwise (boxed: weight 1, infeas 0).
  * `place F k d` (the code's placement rule, literally): on a [0, 0] box 0; otherwise the
    box's lower end if d ≥ 0, its upper end if d < 0.
  * True bounds: `lo hi : Fin n → Option Rat` (`none` = infinite), `Consistent kind lo hi`
    says the present bounds match the kind.  `Within lo hi x`, `along x0 t x = x0 + t·x`.
  * `|q|` is the local `qabs q`; `max` is core's `max` on `Rat`.

  Map: theorem → status.
  * S1  `objective_is_reduced_cost_sum` — proved as worded (any M, any y).
  * S2  `placement_value` — proved as worded (per kind); `placement_value_weighted` is the
        uniform form `d·place = −weight·infeas`.  F > 0 is not needed.
  * S2b `placement_minimizes_over_box` — proved as worded (any F).
  * S3a `phase_one_objective_formula` — proved as worded (any F).
  * S3b `phase_one_objective_nonpositive` (needs F ≥ 0, assumed as F > 0) and
        `phase_one_objective_zero_iff_dual_feasible` (needs F > 0) — proved as worded.
  * S4  `placement_is_dual_feasible_in_the_box` — proved as worded (any F).
  * S6  `box_inside_recession_cone` — proved as worded (any F).
  * S5  `negative_value_refutes_dual_feasibility` — proved as worded (boxes or K).
  * S7  `improving_recession_direction` — proved as worded.
  * S8  `removal_keeps_dual_feasibility` — proved as worded with "the true rule" = the rule
        `DualOK` by kind (which ignores the status).  Read instead as the sign rule of the
        status (at lower ⇒ d ≥ 0, at upper ⇒ d ≤ 0, free at 0 ⇒ d = 0) it holds for
        lowerOnly, upperOnly and free (`removal_keeps_status_rule_unless_boxed`) but is FALSE
        for boxed: `removal_status_rule_boxed_counterexample`; true form
        `removal_boxed_status_by_sign` (a boxed variable must be given the bound that
        matches the sign of d, i.e. flipped; that choice always exists).
  * S9  `values_are_bounded_by_the_free_box` as worded is FALSE: refuted by
        `values_are_bounded_by_the_free_box_false` (F = 1000, M = [2000 −1], x nonbasic at 1
        in [0, 1], the free logical s = 2000 basic).  True forms:
        `nonbasic_values_are_bounded_by_the_free_box` (a value in its phase-1 box has
        |t| ≤ max(F, 1)) and `box_feasible_values_are_bounded` (a point inside every box has
        every |x_j| ≤ max(F, 1)).
  * `spec_example_*` (STB-05.4's model) and `finite_example_*` — proved.

  Sign convention (check of the finite example).  With the row written x − y − s = 0, the
  logical s has column −1, so d_s = 0 − y_1·(−1) = y_1.  A `≤` row (s upperOnly) needs
  d_s = y_1 ≤ 0; a `≥` row (s lowerOnly) needs y_1 ≥ 0.  With y_1 = −1:
  d = (−1 − 1·(−1), 2 − (−1)·(−1), 0 − (−1)·(−1)) = (0, 1, −1), dual feasible.
-/

namespace DualPhaseOne

/-! ## Sums (copied from DualBound.lean / RayCheck.lean) -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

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

/-- Every `j : Fin (n+1)` is a `castSucc` or the last index. -/
theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

/-- Termwise `≤` and equal sums give termwise equality. -/
theorem sumN_le_eq : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) →
    sumN n f = sumN n g → ∀ j, f j = g j := by
  intro n
  induction n with
  | zero => intro f g _ _ j; exact j.elim0
  | succ n ih =>
    intro f g h he j
    simp only [sumN] at he
    have h1 := sumN_le n (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    have e1 : sumN n (fun i => f i.castSucc) = sumN n (fun i => g i.castSucc) := by grind
    have e2 : f (Fin.last n) = g (Fin.last n) := by grind
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · exact ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc) e1 k
    · exact e2

theorem sumN_congr {n : Nat} {f g : Fin n → Rat} (h : ∀ j, f j = g j) : sumN n f = sumN n g := by
  have : f = g := funext h
  rw [this]

theorem sumN_neg (n : Nat) (f : Fin n → Rat) :
    sumN n (fun j => -(f j)) = -(sumN n f) := by
  have h := sumN_mul n (-1) f
  have e : (fun j => -(f j)) = (fun j => (-1) * f j) := by funext j; grind
  rw [e, h]; grind

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

theorem sumN_three (f : Fin 3 → Rat) : sumN 3 f = f 0 + f 1 + f 2 := by
  simp [sumN]; grind

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide

theorem fin3 : ∀ j : Fin 3, j = 0 ∨ j = 1 ∨ j = 2 := by decide

/-- `d·a ≤ d·b` for `d ≥ 0`, `a ≤ b`. -/
theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

/-- `d·b ≤ d·a` for `d ≤ 0`, `a ≤ b`. -/
theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem mul_nonneg_of_nonpos {a b : Rat} (ha : a ≤ 0) (hb : b ≤ 0) : 0 ≤ a * b := by
  have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -b by grind)
  grind

/-! ## Definitions -/

/-- The kind of a variable, given by its true bounds (a fixed variable is `boxed`). -/
inductive Kind where
  | free
  | lowerOnly
  | upperOnly
  | boxed
  deriving DecidableEq

/-- Lower end of the phase-1 box (free-box size `F`). -/
def boxLo (F : Rat) : Kind → Rat
  | .free => -F
  | .lowerOnly => 0
  | .upperOnly => -1
  | .boxed => 0

/-- Upper end of the phase-1 box (free-box size `F`). -/
def boxHi (F : Rat) : Kind → Rat
  | .free => F
  | .lowerOnly => 1
  | .upperOnly => 0
  | .boxed => 0

/-- `t` lies in the phase-1 box of kind `k`. -/
def InBox (F : Rat) (k : Kind) (t : Rat) : Prop := boxLo F k ≤ t ∧ t ≤ boxHi F k

/-- `t` lies in the recession cone of the true bounds of kind `k`. -/
def InCone : Kind → Rat → Prop
  | .free, _ => True
  | .lowerOnly, t => 0 ≤ t
  | .upperOnly, t => t ≤ 0
  | .boxed, t => t = 0

/-- Dual feasibility of a reduced cost `d` for the true bounds of kind `k`. -/
def DualOK : Kind → Rat → Prop
  | .free, d => d = 0
  | .lowerOnly, d => 0 ≤ d
  | .upperOnly, d => d ≤ 0
  | .boxed, _ => True

/-- The true dual infeasibility of a column of kind `k` with reduced cost `d`. -/
def infeas : Kind → Rat → Rat
  | .free, d => qabs d
  | .lowerOnly, d => max (-d) 0
  | .upperOnly, d => max d 0
  | .boxed, _ => 0

/-- The weight of a column in the phase-1 objective: `F` for free, `1` otherwise. -/
def weight (F : Rat) : Kind → Rat
  | .free => F
  | .lowerOnly => 1
  | .upperOnly => 1
  | .boxed => 1

/-- The code's placement rule: on a [0, 0] box at 0; otherwise at the box's lower end if
`d ≥ 0` and at its upper end if `d < 0`. -/
def place (F : Rat) (k : Kind) (d : Rat) : Rat :=
  if boxLo F k = 0 ∧ boxHi F k = 0 then 0
  else if 0 ≤ d then boxLo F k else boxHi F k

/-- Reduced costs `d_j = c_j − Σ_i M_ij·y_i`. -/
def rc {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat)
    (j : Fin n) : Rat :=
  c j - sumN k (fun i => M i j * y i)

/-- The boxed dual-feasibility rule for a nonbasic variable at `x` in the box `[l, u]`: a
[0, 0] box needs nothing; at the lower end needs `d ≥ 0`; at the upper end needs `d ≤ 0`. -/
def BoxDualOK (l u x d : Rat) : Prop :=
  (l = 0 ∧ u = 0) ∨ (x = l ∧ 0 ≤ d) ∨ (x = u ∧ d ≤ 0)

/-- `Within lo hi x`: every present lower bound `l` of `j` has `l ≤ x_j`, every present upper
bound `u` has `x_j ≤ u`. -/
def Within {n : Nat} (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- The true bounds match the kinds: free has none, lowerOnly only a lower bound, upperOnly
only an upper bound, boxed both. -/
def Consistent {n : Nat} (kind : Fin n → Kind) (lo hi : Fin n → Option Rat) : Prop :=
  ∀ j, match kind j with
    | .free => lo j = none ∧ hi j = none
    | .lowerOnly => (lo j).isSome = true ∧ hi j = none
    | .upperOnly => lo j = none ∧ (hi j).isSome = true
    | .boxed => (lo j).isSome = true ∧ (hi j).isSome = true

/-- `along x0 t x` is the point `x0 + t·x`. -/
def along {n : Nat} (x0 : Fin n → Rat) (t : Rat) (x : Fin n → Rat) : Fin n → Rat :=
  fun j => x0 j + t * x j

/-! ## Facts about one column -/

theorem infeas_zero_at_zero (k : Kind) : infeas k 0 = 0 := by
  cases k <;> simp only [infeas, qabs] <;> grind

theorem infeas_nonneg (k : Kind) (d : Rat) : 0 ≤ infeas k d := by
  cases k <;> simp only [infeas, qabs] <;> grind

theorem infeas_zero_iff (k : Kind) (d : Rat) : infeas k d = 0 ↔ DualOK k d := by
  cases k <;> simp only [infeas, DualOK, qabs] <;> grind

theorem weight_pos {F : Rat} (hF : 0 < F) (k : Kind) : 0 < weight F k := by
  cases k <;> simp only [weight] <;> grind

theorem place_in_box_of_nonneg {F : Rat} (hF : 0 ≤ F) (k : Kind) (d : Rat) :
    InBox F k (place F k d) := by
  cases k <;> simp only [InBox, place, boxLo, boxHi] <;> grind

/-! ## S1 -/

/-- S1: for every `y` and every `x` with `M·x = 0`, `Σ_j c_j·x_j = Σ_j d_j·x_j`. -/
theorem objective_is_reduced_cost_sum {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat)
    (y : Fin k → Rat) (x : Fin n → Rat) (hx : ∀ i, dot (M i) x = 0) :
    dot c x = sumN n (fun j => rc M c y j * x j) := by
  have ex := sumN_exchange k n M y x
  have e : (fun j => rc M c y j * x j) =
      (fun j => c j * x j + (-1) * (sumN k (fun i => M i j * y i) * x j)) := by
    funext j; unfold rc; grind
  rw [e, sumN_add, sumN_mul]
  have hz : sumN k (fun i => y i * sumN n (fun j => M i j * x j)) = 0 := by
    have : (fun i => y i * sumN n (fun j => M i j * x j)) = (fun _ => (0 : Rat)) := by
      funext i; have := hx i; unfold dot at this; rw [this]; grind
    rw [this, sumN_zero]
  rw [← ex, hz]
  unfold dot
  grind

/-! ## S2, S2b -/

/-- S2, uniform form: `d·place = −weight·infeas` for every kind and every `d` (any `F`). -/
theorem placement_value_weighted (F : Rat) (k : Kind) (d : Rat) :
    d * place F k d = -(weight F k * infeas k d) := by
  cases k <;> simp only [place, boxLo, boxHi, weight, infeas, qabs] <;> grind

/-- S2: the placement value `x_j` satisfies `d_j·x_j = −w·infeas_j`, with `w = 1` for
lowerOnly and upperOnly, `w = F` for free, and value `0` for boxed. -/
theorem placement_value (F d : Rat) :
    d * place F .lowerOnly d = -(1 * infeas .lowerOnly d) ∧
    d * place F .upperOnly d = -(1 * infeas .upperOnly d) ∧
    d * place F .free d = -(F * infeas .free d) ∧
    d * place F .boxed d = 0 := by
  refine ⟨placement_value_weighted F .lowerOnly d, placement_value_weighted F .upperOnly d,
    placement_value_weighted F .free d, ?_⟩
  simp [place, boxLo, boxHi]

/-- S2b: the placement value minimizes `d·t` over `t` in the phase-1 box (any `F`). -/
theorem placement_minimizes_over_box (F : Rat) (k : Kind) (d t : Rat) (ht : InBox F k t) :
    d * place F k d ≤ d * t := by
  unfold InBox at ht
  unfold place
  split
  · rename_i h0
    have : t = 0 := by grind
    rw [this]; grind
  · split
    · exact mul_le_mul_of_nonneg (by assumption) ht.1
    · exact mul_le_mul_of_nonpos (by grind) ht.2

/-! ## S3 -/

/-- One term of the phase-1 objective: `d_j·x_j = −w_j·infeas_j` when `x_j` is the placement
or `d_j = 0`. -/
theorem term_formula (F : Rat) (k : Kind) (d t : Rat) (h : d ≠ 0 → t = place F k d) :
    d * t = -(weight F k * infeas k d) := by
  by_cases hd : d = 0
  · rw [hd, infeas_zero_at_zero]; grind
  · rw [h hd]; exact placement_value_weighted F k d

/-- S3a: if `M·x = 0` and every variable with `d_j ≠ 0` sits at its placement value, then
`Σ_j c_j·x_j = −Σ_j w_j·infeas_j` (any `F`). -/
theorem phase_one_objective_formula {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat)
    (kind : Fin n → Kind) (F : Rat) (y : Fin k → Rat) (x : Fin n → Rat)
    (hx : ∀ i, dot (M i) x = 0)
    (hp : ∀ j, rc M c y j ≠ 0 → x j = place F (kind j) (rc M c y j)) :
    dot c x = -(sumN n (fun j => weight F (kind j) * infeas (kind j) (rc M c y j))) := by
  rw [objective_is_reduced_cost_sum M c y x hx, ← sumN_neg]
  exact sumN_congr (fun j => term_formula F (kind j) (rc M c y j) (x j) (hp j))

theorem weighted_infeas_nonneg {F : Rat} (hF : 0 < F) (k : Kind) (d : Rat) :
    0 ≤ weight F k * infeas k d :=
  Rat.mul_nonneg (by have := weight_pos hF k; grind) (infeas_nonneg k d)

/-- S3b: under S3a's hypotheses (and `F > 0`) the objective is `≤ 0`. -/
theorem phase_one_objective_nonpositive {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (kind : Fin n → Kind) (F : Rat) (hF : 0 < F) (y : Fin k → Rat)
    (x : Fin n → Rat) (hx : ∀ i, dot (M i) x = 0)
    (hp : ∀ j, rc M c y j ≠ 0 → x j = place F (kind j) (rc M c y j)) :
    dot c x ≤ 0 := by
  rw [phase_one_objective_formula M c kind F y x hx hp]
  have h := sumN_le n (fun _ => 0) _ (fun j => weighted_infeas_nonneg hF (kind j) (rc M c y j))
  rw [sumN_zero] at h
  grind

/-- S3b: under S3a's hypotheses (and `F > 0`) the objective is `0` exactly when `d` is dual
feasible for the true bounds. -/
theorem phase_one_objective_zero_iff_dual_feasible {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (kind : Fin n → Kind) (F : Rat) (hF : 0 < F) (y : Fin k → Rat)
    (x : Fin n → Rat) (hx : ∀ i, dot (M i) x = 0)
    (hp : ∀ j, rc M c y j ≠ 0 → x j = place F (kind j) (rc M c y j)) :
    dot c x = 0 ↔ ∀ j, DualOK (kind j) (rc M c y j) := by
  rw [phase_one_objective_formula M c kind F y x hx hp]
  constructor
  · intro h0 j
    have hs : sumN n (fun _ => (0 : Rat)) =
        sumN n (fun j => weight F (kind j) * infeas (kind j) (rc M c y j)) := by
      rw [sumN_zero]; grind
    have hj := sumN_le_eq n (fun _ => 0) _
      (fun j => weighted_infeas_nonneg hF (kind j) (rc M c y j)) hs j
    have hw := weight_pos hF (kind j)
    have hz : infeas (kind j) (rc M c y j) = 0 := by
      rcases Rat.mul_eq_zero.mp hj.symm with h | h
      · grind
      · exact h
    exact (infeas_zero_iff _ _).mp hz
  · intro hd
    have : (fun j => weight F (kind j) * infeas (kind j) (rc M c y j)) = (fun _ => (0 : Rat)) := by
      funext j; rw [(infeas_zero_iff _ _).mpr (hd j)]; grind
    rw [this, sumN_zero]; grind

/-! ## S4, S6 -/

/-- S4: a nonbasic variable at its placement value satisfies the boxed dual-feasibility rule
of its phase-1 box (any `F`). -/
theorem placement_is_dual_feasible_in_the_box (F : Rat) (k : Kind) (d : Rat) :
    BoxDualOK (boxLo F k) (boxHi F k) (place F k d) d := by
  unfold BoxDualOK place
  split
  · exact Or.inl (by assumption)
  · split
    · exact Or.inr (Or.inl ⟨rfl, by assumption⟩)
    · exact Or.inr (Or.inr ⟨rfl, by grind⟩)

/-- S6: every point of the phase-1 box lies in the recession cone `K` (any `F`). -/
theorem box_inside_recession_cone (F : Rat) (k : Kind) (t : Rat) (h : InBox F k t) :
    InCone k t := by
  cases k <;> simp only [InBox, InCone, boxLo, boxHi] at h ⊢ <;> grind

/-! ## S5 -/

/-- A dual feasible `d` and a point of the cone give a nonnegative product. -/
theorem cone_dual_term_nonneg (k : Kind) (d t : Rat) (hd : DualOK k d) (ht : InCone k t) :
    0 ≤ d * t := by
  cases k <;> simp only [DualOK, InCone] at hd ht
  · rw [hd]; grind
  · exact Rat.mul_nonneg hd ht
  · exact mul_nonneg_of_nonpos hd ht
  · rw [ht]; grind

/-- S5: if some `x` has `M·x = 0`, lies in the phase-1 boxes or merely in `K`, and has
`Σ c_j·x_j < 0`, then no `y` is dual feasible for the true bounds. -/
theorem negative_value_refutes_dual_feasibility {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (kind : Fin n → Kind) (F : Rat) (x : Fin n → Rat)
    (hx : ∀ i, dot (M i) x = 0)
    (hin : (∀ j, InBox F (kind j) (x j)) ∨ (∀ j, InCone (kind j) (x j)))
    (hneg : dot c x < 0) :
    ¬ ∃ y : Fin k → Rat, ∀ j, DualOK (kind j) (rc M c y j) := by
  intro ⟨y, hy⟩
  have hK : ∀ j, InCone (kind j) (x j) := by
    rcases hin with h | h
    · exact fun j => box_inside_recession_cone F (kind j) (x j) (h j)
    · exact h
  have hs := sumN_le n (fun _ => 0) _ (fun j => cone_dual_term_nonneg _ _ _ (hy j) (hK j))
  rw [sumN_zero, ← objective_is_reduced_cost_sum M c y x hx] at hs
  grind

/-! ## S7 -/

theorem dot_along {n : Nat} (a x0 x : Fin n → Rat) (t : Rat) :
    dot a (along x0 t x) = dot a x0 + t * dot a x := by
  unfold dot along
  have e : (fun j => a j * (x0 j + t * x j)) = (fun j => a j * x0 j + t * (a j * x j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_mul]

/-- S7: if `x0` satisfies `M·x0 = 0` and the true bounds, and `x ∈ K` with `M·x = 0` and
`Σ c·x < 0`, then for every `t ≥ 0` the point `x0 + t·x` satisfies `M·(x0 + t·x) = 0` and the
true bounds, its objective is `Σ c·x0 + t·Σ c·x`, and for every `β` some `t ≥ 0` gives an
objective `< β`. -/
theorem improving_recession_direction {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat)
    (kind : Fin n → Kind) (lo hi : Fin n → Option Rat) (hcons : Consistent kind lo hi)
    (x0 x : Fin n → Rat) (hx0 : ∀ i, dot (M i) x0 = 0) (hw : Within lo hi x0)
    (hK : ∀ j, InCone (kind j) (x j)) (hx : ∀ i, dot (M i) x = 0) (hneg : dot c x < 0) :
    (∀ t, 0 ≤ t →
      (∀ i, dot (M i) (along x0 t x) = 0) ∧ Within lo hi (along x0 t x) ∧
      dot c (along x0 t x) = dot c x0 + t * dot c x) ∧
    (∀ β : Rat, ∃ t, 0 ≤ t ∧ dot c (along x0 t x) < β) := by
  refine ⟨fun t ht => ⟨?_, ?_, dot_along c x0 x t⟩, ?_⟩
  · intro i; rw [dot_along, hx0 i, hx i]; grind
  · intro j
    have hc := hcons j
    have hkj := hK j
    have hwj := hw j
    unfold along
    constructor
    · intro l hl
      have h1 := hwj.1 l hl
      cases e : kind j <;> rw [e] at hc hkj <;> simp only [InCone] at hkj
      · rw [hc.1] at hl; cases hl
      · have := Rat.mul_nonneg ht hkj; grind
      · rw [hc.1] at hl; cases hl
      · rw [hkj]; grind
    · intro u hu
      have h1 := hwj.2 u hu
      cases e : kind j <;> rw [e] at hc hkj <;> simp only [InCone] at hkj
      · rw [hc.2] at hu; cases hu
      · rw [hc.2] at hu; cases hu
      · have := Rat.mul_nonneg ht (show 0 ≤ -x j by grind); grind
      · rw [hkj]; grind
  · intro β
    refine ⟨qabs (dot c x0 - β) / (-dot c x) + 1, ?_, ?_⟩
    · have hq : 0 ≤ qabs (dot c x0 - β) := by unfold qabs; grind
      have hd : qabs (dot c x0 - β) / (-dot c x) * (-dot c x) = qabs (dot c x0 - β) :=
        Rat.div_mul_cancel (by grind)
      have : 0 ≤ qabs (dot c x0 - β) / (-dot c x) := by
        apply Classical.byContradiction
        intro hn
        have := Rat.mul_lt_mul_of_pos_left (show qabs (dot c x0 - β) / (-dot c x) < 0 by grind)
          (show 0 < -dot c x by grind)
        grind
      grind
    · rw [dot_along]
      have hd : qabs (dot c x0 - β) / (-dot c x) * (-dot c x) = qabs (dot c x0 - β) :=
        Rat.div_mul_cancel (by grind)
      have ha : dot c x0 - β ≤ qabs (dot c x0 - β) := by unfold qabs; grind
      grind

/-! ## S8 -/

/-- The true-bound status a nonbasic variable is given when the phase-1 boxes are removed. -/
inductive Status where
  | atLower
  | atUpper
  | freeAtZero
  deriving DecidableEq

/-- The statuses the kind allows: lowerOnly → at lower; upperOnly → at upper; free → free at
0; boxed → either bound. -/
def Allowed : Kind → Status → Prop
  | .lowerOnly, s => s = .atLower
  | .upperOnly, s => s = .atUpper
  | .free, s => s = .freeAtZero
  | .boxed, s => s = .atLower ∨ s = .atUpper

/-- The sign rule of a status (the alternative reading of "the true rule"): at lower needs
`d ≥ 0`, at upper needs `d ≤ 0`, free at 0 needs `d = 0`. -/
def StatusRule : Status → Rat → Prop
  | .atLower, d => 0 ≤ d
  | .atUpper, d => d ≤ 0
  | .freeAtZero, d => d = 0

/-- S8, as worded with "the true rule" = `DualOK` (dual feasibility for the true bounds, which
depends on `d` and the kind only): if the phase-1 objective at a placement is 0 then, with the
same `y`, every variable satisfies the true rule whatever allowed status it is given. -/
theorem removal_keeps_dual_feasibility {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (kind : Fin n → Kind) (F : Rat) (hF : 0 < F) (y : Fin k → Rat)
    (x : Fin n → Rat) (hx : ∀ i, dot (M i) x = 0)
    (hp : ∀ j, rc M c y j ≠ 0 → x j = place F (kind j) (rc M c y j))
    (h0 : dot c x = 0) :
    ∀ j (s : Status), Allowed (kind j) s → DualOK (kind j) (rc M c y j) :=
  fun j _ _ => (phase_one_objective_zero_iff_dual_feasible M c kind F hF y x hx hp).mp h0 j

/-- S8, status reading, the kinds where it holds: for lowerOnly, upperOnly and free, the one
allowed status also satisfies its sign rule. -/
theorem removal_keeps_status_rule_unless_boxed {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (kind : Fin n → Kind) (F : Rat) (hF : 0 < F) (y : Fin k → Rat)
    (x : Fin n → Rat) (hx : ∀ i, dot (M i) x = 0)
    (hp : ∀ j, rc M c y j ≠ 0 → x j = place F (kind j) (rc M c y j))
    (h0 : dot c x = 0) :
    ∀ j (s : Status), kind j ≠ .boxed → Allowed (kind j) s → StatusRule s (rc M c y j) := by
  intro j s hb hs
  have hd := removal_keeps_dual_feasibility M c kind F hF y x hx hp h0 j s hs
  cases e : kind j <;> rw [e] at hd hs hb <;> simp only [Allowed, DualOK] at hs hd
  · rw [hs]; exact hd
  · rw [hs]; exact hd
  · rw [hs]; exact hd
  · exact absurd rfl hb

/-- S8, status reading, REFUTED for boxed: one boxed variable, no rows, `c = (−1)`, placed at
0; the phase-1 objective is 0, `at lower` is allowed, and its sign rule `d ≥ 0` fails
(`d = −1`). -/
theorem removal_status_rule_boxed_counterexample :
    let M : Fin 0 → Fin 1 → Rat := fun i => i.elim0
    let c : Fin 1 → Rat := fun _ => -1
    let kind : Fin 1 → Kind := fun _ => .boxed
    let y : Fin 0 → Rat := fun i => i.elim0
    let x : Fin 1 → Rat := fun _ => 0
    (∀ i, dot (M i) x = 0) ∧
    (∀ j, rc M c y j ≠ 0 → x j = place 1000 (kind j) (rc M c y j)) ∧
    dot c x = 0 ∧ Allowed (kind 0) .atLower ∧ ¬ StatusRule .atLower (rc M c y 0) := by
  intro M c kind y x
  refine ⟨fun i => i.elim0, ?_, ?_, ?_, ?_⟩
  · intro j _; simp [x, place, kind, boxLo, boxHi]
  · simp [dot, sumN, c, x] <;> grind
  · simp [Allowed, kind]
  · simp [StatusRule, rc, sumN, c] <;> grind

/-- S8, true form for boxed: the status chosen by the sign of `d` (at lower if `d ≥ 0`, at
upper otherwise — a flip) is allowed and satisfies its sign rule, whatever `d`. -/
theorem removal_boxed_status_by_sign (d : Rat) :
    Allowed .boxed (if 0 ≤ d then .atLower else .atUpper) ∧
    StatusRule (if 0 ≤ d then .atLower else .atUpper) d := by
  by_cases h : 0 ≤ d
  · simp [Allowed, StatusRule, h]
  · simp only [Allowed, StatusRule, h]; simp; grind

/-! ## S9 -/

/-- The claim of S9 as worded, for free-box size `F`: every solution of `M·x = 0` whose
nonbasic variables sit in their phase-1 boxes has `|x_j| ≤ max(F, 1)` for every `j`. -/
def BoundedClaim (F : Rat) : Prop :=
  ∀ (k n : Nat) (M : Fin k → Fin n → Rat) (kind : Fin n → Kind) (nonbasic : Fin n → Prop)
    (x : Fin n → Rat), (∀ i, dot (M i) x = 0) →
    (∀ j, nonbasic j → InBox F (kind j) (x j)) → ∀ j, qabs (x j) ≤ max F 1

/-- S9 REFUTED (F = 1000): variables `(x, s)`, one row `2000·x − s = 0` (`M = [A −I]` with
`A = [2000]`), `x` lowerOnly nonbasic at 1 (box [0, 1]), `s` free and basic: `s = 2000` and
`|s| = 2000 > 1000 = max(1000, 1)`. -/
theorem values_are_bounded_by_the_free_box_false : ¬ BoundedClaim 1000 := by
  intro h
  let M : Fin 1 → Fin 2 → Rat := fun _ j => if j.val = 0 then 2000 else -1
  let kind : Fin 2 → Kind := fun j => if j.val = 0 then .lowerOnly else .free
  let nonbasic : Fin 2 → Prop := fun j => j.val = 0
  let x : Fin 2 → Rat := fun j => if j.val = 0 then 1 else 2000
  have hM : ∀ i, dot (M i) x = 0 := by
    intro i; simp [dot, sumN_two, M, x]; grind
  have hb : ∀ j, nonbasic j → InBox 1000 (kind j) (x j) := by
    intro j hj
    rcases fin2 j with rfl | rfl
    · simp [InBox, kind, x, boxLo, boxHi] <;> grind
    · simp [nonbasic] at hj
  have := h 1 2 M kind nonbasic x hM hb 1
  simp [x, qabs, Rat.max_def] at this
  grind

/-- S9, true form for one value: a value in its phase-1 box has `|t| ≤ max(F, 1)` (so the
nonbasic values are bounded). -/
theorem nonbasic_values_are_bounded_by_the_free_box (F : Rat) (k : Kind) (t : Rat)
    (h : InBox F k t) : qabs t ≤ max F 1 := by
  have m1 : F ≤ max F 1 := by rw [Rat.max_def]; split <;> grind
  have m2 : (1 : Rat) ≤ max F 1 := by rw [Rat.max_def]; split <;> grind
  cases k <;> simp only [InBox, boxLo, boxHi] at h <;> unfold qabs <;> split <;> grind

/-- S9, true form at a point feasible for the boxes: every `|x_j| ≤ max(F, 1)`. -/
theorem box_feasible_values_are_bounded {n : Nat} (F : Rat) (kind : Fin n → Kind)
    (x : Fin n → Rat) (h : ∀ j, InBox F (kind j) (x j)) : ∀ j, qabs (x j) ≤ max F 1 :=
  fun j => nonbasic_values_are_bounded_by_the_free_box F (kind j) (x j) (h j)

/-! ## The examples: variables (x, y, s), one row x − y − s = 0 -/

/-- A vector with three entries. -/
def v3 (a b e : Rat) : Fin 3 → Rat := fun j => if j.val = 0 then a else if j.val = 1 then b else e

/-- Three optional bounds. -/
def ob3 (a b e : Option Rat) : Fin 3 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else e

/-- The row `x − y − s = 0`. -/
def exM : Fin 1 → Fin 3 → Rat := fun _ => v3 1 (-1) (-1)

/-- Kinds: `x`, `y` lowerOnly (≥ 0), `s` upperOnly (`s ≤ 1`). -/
def exKind : Fin 3 → Kind :=
  fun j => if j.val = 0 then .lowerOnly else if j.val = 1 then .lowerOnly else .upperOnly

/-- True bounds: `x ≥ 0`, `y ≥ 0`, `s ≤ 1`. -/
def exLo : Fin 3 → Option Rat := ob3 (some 0) (some 0) none
def exHi : Fin 3 → Option Rat := ob3 none none (some 1)

theorem dot_v3 (a b e p q r : Rat) : dot (v3 a b e) (v3 p q r) = a * p + b * q + e * r := by
  simp [dot, sumN_three, v3]

theorem v3_eta (p : Fin 3 → Rat) : p = v3 (p 0) (p 1) (p 2) := by
  funext j; rcases fin3 j with rfl | rfl | rfl <;> rfl

theorem ex_row (p : Fin 3 → Rat) : dot (exM 0) p = p 0 - p 1 - p 2 := by
  rw [v3_eta p]; simp only [exM, dot_v3]; simp [v3]; grind

theorem ex_consistent : Consistent exKind exLo exHi := by
  intro j; rcases fin3 j with rfl | rfl | rfl <;> simp [exKind, exLo, exHi, ob3]

/-- The boxes of the examples, unpacked. -/
theorem ex_boxes (F : Rat) (p : Fin 3 → Rat) (h : ∀ j, InBox F (exKind j) (p j)) :
    0 ≤ p 0 ∧ p 0 ≤ 1 ∧ 0 ≤ p 1 ∧ p 1 ≤ 1 ∧ -1 ≤ p 2 ∧ p 2 ≤ 0 := by
  have h0 := h 0; have h1 := h 1; have h2 := h 2
  simp [InBox, exKind, boxLo, boxHi] at h0 h1 h2
  grind

/-- The true bounds of the examples, unpacked. -/
theorem ex_within (p : Fin 3 → Rat) (h : Within exLo exHi p) :
    0 ≤ p 0 ∧ 0 ≤ p 1 ∧ p 2 ≤ 1 := by
  have h0 := (h 0).1 0 (by simp [exLo, ob3])
  have h1 := (h 1).1 0 (by simp [exLo, ob3])
  have h2 := (h 2).2 1 (by simp [exHi, ob3])
  exact ⟨h0, h1, h2⟩

theorem ex_rc (c : Fin 3 → Rat) (y : Fin 1 → Rat) :
    rc exM c y 0 = c 0 - y 0 ∧ rc exM c y 1 = c 1 + y 0 ∧ rc exM c y 2 = c 2 + y 0 := by
  simp [rc, sumN_one, exM, v3]; grind

/-! ### spec_example: minimize −x subject to x − y ≤ 1, x ≥ 0, y ≥ 0 -/

def specC : Fin 3 → Rat := v3 (-1) 0 0

theorem spec_obj (p : Fin 3 → Rat) : dot specC p = -(p 0) := by
  rw [v3_eta p]; simp only [specC, dot_v3]; simp [v3] <;> grind

/-- (a) The subproblem's minimum over the phase-1 boxes with `x − y − s = 0` is exactly −1:
`(1, 1, 0)` is feasible with value −1, and no feasible point has a smaller value (any `F`). -/
theorem spec_example_subproblem_minimum (F : Rat) :
    ((∀ i, dot (exM i) (v3 1 1 0) = 0) ∧ (∀ j, InBox F (exKind j) (v3 1 1 0 j)) ∧
      dot specC (v3 1 1 0) = -1) ∧
    (∀ p : Fin 3 → Rat, (∀ i, dot (exM i) p = 0) → (∀ j, InBox F (exKind j) (p j)) →
      -1 ≤ dot specC p) := by
  refine ⟨⟨?_, ?_, ?_⟩, ?_⟩
  · intro i; rw [fin1 i, ex_row]; simp [v3] <;> grind
  · intro j; rcases fin3 j with rfl | rfl | rfl <;> simp [InBox, exKind, boxLo, boxHi, v3] <;> grind
  · rw [spec_obj]; simp [v3]
  · intro p _ hb
    have := ex_boxes F p hb
    rw [spec_obj]; grind

/-- (b) By S5: the true problem has no dual feasible `y`. -/
theorem spec_example_no_dual_feasible :
    ¬ ∃ y : Fin 1 → Rat, ∀ j, DualOK (exKind j) (rc exM specC y j) := by
  have ha := (spec_example_subproblem_minimum 1000).1
  exact negative_value_refutes_dual_feasibility exM specC exKind 1000 (v3 1 1 0) ha.1
    (Or.inl ha.2.1) (by rw [ha.2.2]; grind)

/-- (b) Directly: `d_x = −1 − y_1 ≥ 0` and `d_y = y_1 ≥ 0` cannot both hold. -/
theorem spec_example_no_dual_feasible_direct :
    ¬ ∃ y : Fin 1 → Rat, ∀ j, DualOK (exKind j) (rc exM specC y j) := by
  intro ⟨y, hy⟩
  have h0 := hy 0
  have h1 := hy 1
  obtain ⟨e0, e1, _⟩ := ex_rc specC y
  simp only [exKind, DualOK] at h0 h1
  simp at h0 h1
  rw [e0] at h0; rw [e1] at h1
  simp [specC, v3] at h0 h1
  grind

/-- (c) The true problem is unbounded: `(0, 0, 0)` is feasible, `(1, 1, 0)` is in `K`, solves
the row and has `c·(1, 1, 0) = −1 < 0`; so every `β` is beaten along the ray. -/
theorem spec_example_unbounded :
    (∀ i, dot (exM i) (v3 0 0 0) = 0) ∧ Within exLo exHi (v3 0 0 0) ∧
    (∀ j, InCone (exKind j) (v3 1 1 0 j)) ∧ (∀ i, dot (exM i) (v3 1 1 0) = 0) ∧
    dot specC (v3 1 1 0) < 0 ∧
    (∀ β : Rat, ∃ t, 0 ≤ t ∧ (∀ i, dot (exM i) (along (v3 0 0 0) t (v3 1 1 0)) = 0) ∧
      Within exLo exHi (along (v3 0 0 0) t (v3 1 1 0)) ∧
      dot specC (along (v3 0 0 0) t (v3 1 1 0)) < β) := by
  have hx0 : ∀ i, dot (exM i) (v3 0 0 0) = 0 := by
    intro i; rw [fin1 i, ex_row]; simp [v3] <;> grind
  have hw : Within exLo exHi (v3 0 0 0) := by
    intro j
    rcases fin3 j with rfl | rfl | rfl <;> simp [exLo, exHi, ob3, v3] <;> grind
  have hK : ∀ j, InCone (exKind j) (v3 1 1 0 j) := by
    intro j; rcases fin3 j with rfl | rfl | rfl <;> simp [InCone, exKind, v3] <;> grind
  have hx : ∀ i, dot (exM i) (v3 1 1 0) = 0 := (spec_example_subproblem_minimum 1000).1.1
  have hneg : dot specC (v3 1 1 0) < 0 := by rw [spec_obj]; simp [v3] <;> grind
  have h := improving_recession_direction exM specC exKind exLo exHi ex_consistent
    (v3 0 0 0) (v3 1 1 0) hx0 hw hK hx hneg
  refine ⟨hx0, hw, hK, hx, hneg, ?_⟩
  intro β
  obtain ⟨t, ht, hlt⟩ := h.2 β
  exact ⟨t, ht, (h.1 t ht).1, (h.1 t ht).2.1, hlt⟩

/-! ### finite_example: minimize −x + 2y subject to x − y ≤ 1, x ≥ 0, y ≥ 0 -/

def finC : Fin 3 → Rat := v3 (-1) 2 0

theorem fin_obj (p : Fin 3 → Rat) : dot finC p = -(p 0) + 2 * p 1 := by
  rw [v3_eta p]; simp only [finC, dot_v3]; simp [v3] <;> grind

/-- The true optimum is −1, at `(x, y) = (1, 0)` (`s = 1`). -/
theorem finite_example_optimum :
    ((∀ i, dot (exM i) (v3 1 0 1) = 0) ∧ Within exLo exHi (v3 1 0 1) ∧
      dot finC (v3 1 0 1) = -1) ∧
    (∀ p : Fin 3 → Rat, (∀ i, dot (exM i) p = 0) → Within exLo exHi p → -1 ≤ dot finC p) := by
  refine ⟨⟨?_, ?_, ?_⟩, ?_⟩
  · intro i; rw [fin1 i, ex_row]; simp [v3] <;> grind
  · intro j
    rcases fin3 j with rfl | rfl | rfl <;> simp [exLo, exHi, ob3, v3] <;> grind
  · rw [fin_obj]; simp [v3]; grind
  · intro p hM hw
    have hr := hM 0
    rw [ex_row] at hr
    have := ex_within p hw
    rw [fin_obj]; grind

/-- The all-logical (slack) basis: `s` basic forces `d_s = y_1 = 0`, so `y = 0` and
`d = (−1, 2, 0)`, which is not dual feasible for the true bounds (`x` lowerOnly, `d_x < 0`). -/
theorem finite_example_slack_basis :
    (∀ y : Fin 1 → Rat, rc exM finC y 2 = 0 → y 0 = 0) ∧
    rc exM finC (fun _ => 0) 0 = -1 ∧ rc exM finC (fun _ => 0) 1 = 2 ∧
    rc exM finC (fun _ => 0) 2 = 0 ∧
    ¬ (∀ j, DualOK (exKind j) (rc exM finC (fun _ => 0) j)) := by
  obtain ⟨e0, e1, e2⟩ := ex_rc finC (fun _ => 0)
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro y hy
    have := (ex_rc finC y).2.2
    rw [this] at hy; simp [finC, v3] at hy; grind
  · rw [e0]; simp [finC, v3] <;> grind
  · rw [e1]; simp [finC, v3] <;> grind
  · rw [e2]; simp [finC, v3] <;> grind
  · intro h
    have h0 := h 0
    simp only [exKind, DualOK] at h0; simp at h0
    rw [e0] at h0; simp [finC, v3] at h0
    grind

/-- The subproblem's minimum is 0, attained at `(0, 0, 0)` (any `F`). -/
theorem finite_example_subproblem_minimum (F : Rat) :
    ((∀ i, dot (exM i) (v3 0 0 0) = 0) ∧ (∀ j, InBox F (exKind j) (v3 0 0 0 j)) ∧
      dot finC (v3 0 0 0) = 0) ∧
    (∀ p : Fin 3 → Rat, (∀ i, dot (exM i) p = 0) → (∀ j, InBox F (exKind j) (p j)) →
      0 ≤ dot finC p) := by
  refine ⟨⟨?_, ?_, ?_⟩, ?_⟩
  · intro i; rw [fin1 i, ex_row]; simp [v3] <;> grind
  · intro j; rcases fin3 j with rfl | rfl | rfl <;> simp [InBox, exKind, boxLo, boxHi, v3] <;> grind
  · rw [fin_obj]; simp [v3] <;> grind
  · intro p hM hb
    have hr := hM 0
    rw [ex_row] at hr
    have := ex_boxes F p hb
    rw [fin_obj]; grind

/-- The multipliers `y_1 = −1` give `d = (0, 1, −1)`, dual feasible for the true bounds
(`d_s = y_1 = −1 ≤ 0` for the upperOnly logical of the `≤` row). -/
theorem finite_example_dual_feasible_multipliers :
    rc exM finC (fun _ => -1) 0 = 0 ∧ rc exM finC (fun _ => -1) 1 = 1 ∧
    rc exM finC (fun _ => -1) 2 = -1 ∧
    ∀ j, DualOK (exKind j) (rc exM finC (fun _ => -1) j) := by
  obtain ⟨e0, e1, e2⟩ := ex_rc finC (fun _ => -1)
  have f0 : rc exM finC (fun _ => -1) 0 = 0 := by rw [e0]; simp [finC, v3] <;> grind
  have f1 : rc exM finC (fun _ => -1) 1 = 1 := by rw [e1]; simp [finC, v3]; grind
  have f2 : rc exM finC (fun _ => -1) 2 = -1 := by rw [e2]; simp [finC, v3] <;> grind
  refine ⟨f0, f1, f2, ?_⟩
  intro j
  rcases fin3 j with rfl | rfl | rfl
  · rw [f0]; simp [exKind, DualOK] <;> grind
  · rw [f1]; simp [exKind, DualOK] <;> grind
  · rw [f2]; simp [exKind, DualOK] <;> grind

end DualPhaseOne

#print axioms DualPhaseOne.sumN_add
#print axioms DualPhaseOne.sumN_mul
#print axioms DualPhaseOne.sumN_zero
#print axioms DualPhaseOne.sumN_le
#print axioms DualPhaseOne.sumN_exchange
#print axioms DualPhaseOne.fin_cases_last
#print axioms DualPhaseOne.sumN_le_eq
#print axioms DualPhaseOne.sumN_congr
#print axioms DualPhaseOne.sumN_neg
#print axioms DualPhaseOne.sumN_one
#print axioms DualPhaseOne.sumN_two
#print axioms DualPhaseOne.sumN_three
#print axioms DualPhaseOne.fin1
#print axioms DualPhaseOne.fin2
#print axioms DualPhaseOne.fin3
#print axioms DualPhaseOne.mul_le_mul_of_nonneg
#print axioms DualPhaseOne.mul_le_mul_of_nonpos
#print axioms DualPhaseOne.mul_nonneg_of_nonpos
#print axioms DualPhaseOne.infeas_zero_at_zero
#print axioms DualPhaseOne.infeas_nonneg
#print axioms DualPhaseOne.infeas_zero_iff
#print axioms DualPhaseOne.weight_pos
#print axioms DualPhaseOne.place_in_box_of_nonneg
#print axioms DualPhaseOne.objective_is_reduced_cost_sum
#print axioms DualPhaseOne.placement_value_weighted
#print axioms DualPhaseOne.placement_value
#print axioms DualPhaseOne.placement_minimizes_over_box
#print axioms DualPhaseOne.term_formula
#print axioms DualPhaseOne.phase_one_objective_formula
#print axioms DualPhaseOne.weighted_infeas_nonneg
#print axioms DualPhaseOne.phase_one_objective_nonpositive
#print axioms DualPhaseOne.phase_one_objective_zero_iff_dual_feasible
#print axioms DualPhaseOne.placement_is_dual_feasible_in_the_box
#print axioms DualPhaseOne.box_inside_recession_cone
#print axioms DualPhaseOne.cone_dual_term_nonneg
#print axioms DualPhaseOne.negative_value_refutes_dual_feasibility
#print axioms DualPhaseOne.dot_along
#print axioms DualPhaseOne.improving_recession_direction
#print axioms DualPhaseOne.removal_keeps_dual_feasibility
#print axioms DualPhaseOne.removal_keeps_status_rule_unless_boxed
#print axioms DualPhaseOne.removal_status_rule_boxed_counterexample
#print axioms DualPhaseOne.removal_boxed_status_by_sign
#print axioms DualPhaseOne.values_are_bounded_by_the_free_box_false
#print axioms DualPhaseOne.nonbasic_values_are_bounded_by_the_free_box
#print axioms DualPhaseOne.box_feasible_values_are_bounded
#print axioms DualPhaseOne.dot_v3
#print axioms DualPhaseOne.v3_eta
#print axioms DualPhaseOne.ex_row
#print axioms DualPhaseOne.ex_consistent
#print axioms DualPhaseOne.ex_boxes
#print axioms DualPhaseOne.ex_within
#print axioms DualPhaseOne.ex_rc
#print axioms DualPhaseOne.spec_obj
#print axioms DualPhaseOne.spec_example_subproblem_minimum
#print axioms DualPhaseOne.spec_example_no_dual_feasible
#print axioms DualPhaseOne.spec_example_no_dual_feasible_direct
#print axioms DualPhaseOne.spec_example_unbounded
#print axioms DualPhaseOne.fin_obj
#print axioms DualPhaseOne.finite_example_optimum
#print axioms DualPhaseOne.finite_example_slack_basis
#print axioms DualPhaseOne.finite_example_subproblem_minimum
#print axioms DualPhaseOne.finite_example_dual_feasible_multipliers
