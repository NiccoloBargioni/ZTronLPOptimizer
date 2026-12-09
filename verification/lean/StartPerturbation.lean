/-
  StartPerturbation.lean — exact-arithmetic mathematics behind "cost perturbation from the
  start" of SPECIFICATION-v0.2.md §4.6 (steps STB-06.1 to STB-06.5).

  The new code calls the existing perturbation before the first dual iteration when more than
  30% of the nonbasic reduced costs of the start basis are zero (within the dual tolerance):

      mutating func perturbCosts() {
          for j in 0..<total where pos[j] < 0 {            // nonbasic columns only
              let amount = 1e-6 * (1 + Swift.abs(cost[j])) * (0.5 + 0.5 * nextRandom())
              switch status[j] {
              case .atLower: cost[j] += amount; d[j] += amount
              case .atUpper: cost[j] -= amount; d[j] -= amount
              default: break                                 // free and fixed: not perturbed
              }
          }
      }

  Everything here is over `Rat`; there is no floating point and there are no tolerances
  except the explicit `τ` of STB-06.3.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/StartPerturbation.lean

  Encoding.
  * `n` columns (structural and logical), `k` rows, the system `M·x = 0` as in
    DualPhaseOne.lean; costs `c`, multipliers `y`, reduced costs
    `rc M c y j = c_j − Σ_i M_ij·y_i` (`d_j`).
  * `Status`: `basic`, `atLower`, `atUpper`, `free`, `fixed`.
  * `ε > 0` stands for 1e-6.  `AmountOK ε c st a`: every perturbed column (at lower or at
    upper) has `ε·(1 + |c_j|)/2 ≤ a_j ≤ ε·(1 + |c_j|)` (the code's factor 0.5 + 0.5·r with
    r ∈ [0, 1) lies in [1/2, 1); the closed range is used).
  * `delta st a j` = `+a_j` at lower, `−a_j` at upper, `0` for basic, free and fixed columns;
    `pc c st a = c + delta st a` are the perturbed costs (`c'`).
  * `|q|` is the local `qabs q`.

  Map: theorem → status.
  * STB-06.1 `share_threshold_as_integers` — proved as worded (the hypotheses 0 ≤ z ≤ N are
    not needed; only N > 0).  `share_is_a_fraction` — proved as worded.
    `share_boundary_examples` — z = 3, N = 10 is not above 30%; z = 4, N = 10 is.
    NOTE: the count N of nonbasic columns can be 0 (every column basic, e.g. a model whose
    columns are all logicals in the basis with no structural column, or n = m).  Then there
    is no share; the code must test N > 0 (or use the integer form 10·z > 3·N, which is false
    for z = N = 0) and must not divide.  In Lean `0 / 0 = 0`, which hides the problem; in
    Swift `0.0 / 0.0` is NaN and every comparison with NaN is false.
  * STB-06.2 `perturbation_leaves_multipliers_alone` — proved as worded (for any δ with
    δ_j = 0 on basic columns; `delta_zero_on_basic` shows the code's δ is such).
  * STB-06.2 `perturbation_keeps_dual_feasibility` — proved as worded.
  * STB-06.3 `perturbation_within_tolerance_start` — REFUTED as worded (as expected): one row,
    one column at lower with c = 0, y = ε (so d = −ε), τ = ε, a = ε/2, ε = 1/1000000: the start
    is dual feasible within τ but d' = −ε/2 < 0.  The theorem of that name proves the negation
    of the claim.  True form `perturbation_within_tolerance_start_true_form`: holds whenever
    τ ≤ ε/2 (since a_j ≥ ε·(1 + |c_j|)/2 ≥ ε/2).  The code's constants: τ = 1e-7 (dual
    feasibility tolerance) and ε = 1e-6, so ε/2 = 5e-7 ≥ τ (`code_constants_meet_the_hypothesis`)
    — in exact arithmetic; floating-point rounding of d + a is not modelled.
  * STB-06.4 `perturbed_objective_differs_by_delta_dot_x` — proved as worded (needs ε ≥ 0 for
    the unperturbed columns; ε > 0 assumed).
  * STB-06.5 `perturbed_optimum_need_not_be_true_optimum` — proved, with the LP of the task:
    minimize x₁ + (1 + ε/2)·x₂ subject to x₁ + x₂ − s = 0, x₁, x₂ ≥ 0, s ≥ 1, ε = 1/1000000,
    from the slack basis (s basic, x₁ and x₂ at lower; dual feasible for the true costs), with
    amounts a₁ = 7ε/4 (factor 0.875) and a₂ = ε·(1 + (1 + ε/2))/2 (the lowest allowed, factor
    0.5, i.e. nextRandom() = 0), both within the allowed range.  The second cost needed no
    adjustment.  (a₁ = 3ε/2 would NOT do: a₁ must exceed 3ε/2 + ε²/4.)  The unique perturbed
    optimum is (0, 1), the unique true optimum is (1, 0), and at the basis {x₂} the true
    reduced cost of x₁ is −ε/2 < 0 for the only multiplier the basis allows.
  * STB-06.5 `removal_restores_true_costs` — proved (trivial).
-/

namespace StartPerturbation

/-! ## Sums (copied from DualPhaseOne.lean) -/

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

theorem sumN_congr {n : Nat} {f g : Fin n → Rat} (h : ∀ j, f j = g j) : sumN n f = sumN n g := by
  have : f = g := funext h
  rw [this]

/-- The triangle inequality for finite sums. -/
theorem sumN_abs_le : ∀ (n : Nat) (f : Fin n → Rat), qabs (sumN n f) ≤ sumN n (fun j => qabs (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp only [sumN, qabs]; grind
  | succ n ih =>
    intro f
    simp only [sumN]
    have h := ih (fun i => f i.castSucc)
    unfold qabs at h ⊢
    grind

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_three (f : Fin 3 → Rat) : sumN 3 f = f 0 + f 1 + f 2 := by
  simp [sumN]; grind

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

theorem fin3 : ∀ j : Fin 3, j = 0 ∨ j = 1 ∨ j = 2 := by decide

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; grind

/-- `|d·x| ≤ E·|x|` when `|d| ≤ E`. -/
theorem abs_mul_le {d x E : Rat} (hd : qabs d ≤ E) : qabs (d * x) ≤ E * qabs x := by
  have h1 : d ≤ E := by unfold qabs at hd; split at hd <;> grind
  have h2 : -d ≤ E := by unfold qabs at hd; split at hd <;> grind
  by_cases hx : x < 0
  · have a1 := Rat.mul_le_mul_of_nonneg_right h1 (show 0 ≤ -x by grind)
    have a2 := Rat.mul_le_mul_of_nonneg_right h2 (show 0 ≤ -x by grind)
    unfold qabs
    split <;> grind
  · have a1 := Rat.mul_le_mul_of_nonneg_right h1 (show 0 ≤ x by grind)
    have a2 := Rat.mul_le_mul_of_nonneg_right h2 (show 0 ≤ x by grind)
    unfold qabs
    split <;> grind

/-! ## Definitions -/

/-- The status of a column at the start basis. -/
inductive Status where
  | basic
  | atLower
  | atUpper
  | free
  | fixed
  deriving DecidableEq

/-- Reduced costs `d_j = c_j − Σ_i M_ij·y_i`. -/
def rc {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat)
    (j : Fin n) : Rat :=
  c j - sumN k (fun i => M i j * y i)

/-- The perturbation: `+a_j` at lower, `−a_j` at upper, `0` otherwise. -/
def delta {n : Nat} (st : Fin n → Status) (a : Fin n → Rat) (j : Fin n) : Rat :=
  match st j with
  | .atLower => a j
  | .atUpper => -(a j)
  | _ => 0

/-- The perturbed costs `c' = c + δ`. -/
def pc {n : Nat} (c : Fin n → Rat) (st : Fin n → Status) (a : Fin n → Rat) : Fin n → Rat :=
  fun j => c j + delta st a j

/-- Every perturbed column's amount lies in `[ε·(1 + |c_j|)/2, ε·(1 + |c_j|)]`. -/
def AmountOK {n : Nat} (ε : Rat) (c : Fin n → Rat) (st : Fin n → Status) (a : Fin n → Rat) :
    Prop :=
  ∀ j, (st j = .atLower ∨ st j = .atUpper) →
    ε * (1 + qabs (c j)) / 2 ≤ a j ∧ a j ≤ ε * (1 + qabs (c j))

theorem delta_lower {n : Nat} {st : Fin n → Status} {a : Fin n → Rat} {j : Fin n}
    (h : st j = .atLower) : delta st a j = a j := by simp [delta, h]

theorem delta_upper {n : Nat} {st : Fin n → Status} {a : Fin n → Rat} {j : Fin n}
    (h : st j = .atUpper) : delta st a j = -(a j) := by simp [delta, h]

theorem delta_other {n : Nat} {st : Fin n → Status} {a : Fin n → Rat} {j : Fin n}
    (h : st j = .basic ∨ st j = .free ∨ st j = .fixed) : delta st a j = 0 := by
  rcases h with h | h | h <;> simp [delta, h]

theorem delta_zero_on_basic {n : Nat} (st : Fin n → Status) (a : Fin n → Rat) :
    ∀ j, st j = .basic → delta st a j = 0 :=
  fun _ h => delta_other (Or.inl h)

/-- A perturbed amount is positive. -/
theorem amount_pos {n : Nat} {ε : Rat} {c : Fin n → Rat} {st : Fin n → Status}
    {a : Fin n → Rat} (hε : 0 < ε) (ha : AmountOK ε c st a) {j : Fin n}
    (hj : st j = .atLower ∨ st j = .atUpper) : ε / 2 ≤ a j ∧ 0 < a j := by
  have h := (ha j hj).1
  have hq := qabs_nonneg (c j)
  have := Rat.mul_le_mul_of_nonneg_left (show 1 ≤ 1 + qabs (c j) by grind) (Rat.le_of_lt hε)
  grind

/-! ## STB-06.1: the share of zero reduced costs -/

/-- STB-06.1: for integers `0 ≤ z ≤ N` with `N > 0`, `z/N > 3/10 ↔ 10·z > 3·N`. -/
theorem share_threshold_as_integers (z N : Int) (_hz : 0 ≤ z) (_hzN : z ≤ N) (hN : 0 < N) :
    (z : Rat) / (N : Rat) > 3 / 10 ↔ 10 * z > 3 * N := by
  have hN' : (0 : Rat) < (N : Rat) := by exact_mod_cast hN
  have e : (z : Rat) / (N : Rat) * (N : Rat) = (z : Rat) := Rat.div_mul_cancel (by grind)
  have c : (10 * z > 3 * N) ↔ (10 * (z : Rat) > 3 * (N : Rat)) := by
    constructor
    · intro h; exact_mod_cast h
    · intro h; exact_mod_cast h
  rw [c]
  constructor
  · intro hz
    have := Rat.mul_lt_mul_of_pos_right hz hN'
    grind
  · intro hz
    apply Classical.byContradiction
    intro hn
    have : (z : Rat) / (N : Rat) ≤ 3 / 10 := by grind
    have := Rat.mul_le_mul_of_nonneg_right this (by grind : (0 : Rat) ≤ N)
    grind

/-- STB-06.1: the share is a fraction, `0 ≤ z/N ≤ 1`. -/
theorem share_is_a_fraction (z N : Int) (hz : 0 ≤ z) (hzN : z ≤ N) (hN : 0 < N) :
    0 ≤ (z : Rat) / (N : Rat) ∧ (z : Rat) / (N : Rat) ≤ 1 := by
  have hN' : (0 : Rat) < (N : Rat) := by exact_mod_cast hN
  have hz' : (0 : Rat) ≤ (z : Rat) := by exact_mod_cast hz
  have hzN' : (z : Rat) ≤ (N : Rat) := by exact_mod_cast hzN
  have e : (z : Rat) / (N : Rat) * (N : Rat) = (z : Rat) := Rat.div_mul_cancel (by grind)
  constructor
  · apply Classical.byContradiction
    intro hn
    have := Rat.mul_lt_mul_of_pos_right (show (z : Rat) / (N : Rat) < 0 by grind) hN'
    grind
  · apply Classical.byContradiction
    intro hn
    have := Rat.mul_lt_mul_of_pos_right (show 1 < (z : Rat) / (N : Rat) by grind) hN'
    grind

/-- STB-06.1 at the boundary: "more than 30%" is strict; 3 of 10 is not above, 4 of 10 is. -/
theorem share_boundary_examples :
    ¬ (((3 : Int) : Rat) / ((10 : Int) : Rat) > 3 / 10) ∧ ¬ ((10 : Int) * 3 > 3 * 10) ∧
    (((4 : Int) : Rat) / ((10 : Int) : Rat) > 3 / 10) ∧ ((10 : Int) * 4 > 3 * 10) := by
  refine ⟨?_, by decide, ?_, by decide⟩
  · rw [share_threshold_as_integers 3 10 (by decide) (by decide) (by decide)]; decide
  · rw [share_threshold_as_integers 4 10 (by decide) (by decide) (by decide)]; decide

/-! ## STB-06.2: the perturbation at the start basis -/

/-- STB-06.2: if `δ_j = 0` for every basic column then the same `y` gives
`d'_j = d_j + δ_j` for every `j`; in particular every basic column keeps `d'_j = d_j` (so a
`y` that solves the basic columns' equations `d_j = 0` for `c` still solves them for
`c + δ`: the multipliers are unchanged). -/
theorem perturbation_leaves_multipliers_alone {k n : Nat} (M : Fin k → Fin n → Rat)
    (c δ : Fin n → Rat) (y : Fin k → Rat) (st : Fin n → Status)
    (hB : ∀ j, st j = .basic → δ j = 0) :
    (∀ j, rc M (fun i => c i + δ i) y j = rc M c y j + δ j) ∧
    (∀ j, st j = .basic → rc M c y j = 0 → rc M (fun i => c i + δ i) y j = 0) := by
  have h1 : ∀ j, rc M (fun i => c i + δ i) y j = rc M c y j + δ j := by
    intro j; simp only [rc]; grind
  refine ⟨h1, ?_⟩
  intro j hj h0
  rw [h1 j, hB j hj, h0]; grind

/-- STB-06.2: if the start is dual feasible (`d_j ≥ 0` at lower, `d_j ≤ 0` at upper) then
after the perturbation `d'_j ≥ a_j > 0` at lower and `d'_j ≤ −a_j < 0` at upper, and free,
fixed (and basic) columns keep their `d`. -/
theorem perturbation_keeps_dual_feasibility {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (y : Fin k → Rat) (st : Fin n → Status) (a : Fin n → Rat) (ε : Rat)
    (hε : 0 < ε) (ha : AmountOK ε c st a)
    (hl : ∀ j, st j = .atLower → 0 ≤ rc M c y j)
    (hu : ∀ j, st j = .atUpper → rc M c y j ≤ 0) :
    (∀ j, st j = .atLower → a j ≤ rc M (pc c st a) y j ∧ 0 < a j) ∧
    (∀ j, st j = .atUpper → rc M (pc c st a) y j ≤ -(a j) ∧ -(a j) < 0) ∧
    (∀ j, (st j = .free ∨ st j = .fixed ∨ st j = .basic) →
      rc M (pc c st a) y j = rc M c y j) := by
  have e := (perturbation_leaves_multipliers_alone M c (delta st a) y st
    (delta_zero_on_basic st a)).1
  refine ⟨?_, ?_, ?_⟩
  · intro j hj
    have := (amount_pos hε ha (Or.inl hj)).2
    have := hl j hj
    show a j ≤ rc M (fun i => c i + delta st a i) y j ∧ 0 < a j
    rw [e j, delta_lower hj]; grind
  · intro j hj
    have := (amount_pos hε ha (Or.inr hj)).2
    have := hu j hj
    show rc M (fun i => c i + delta st a i) y j ≤ -(a j) ∧ -(a j) < 0
    rw [e j, delta_upper hj]; grind
  · intro j hj
    show rc M (fun i => c i + delta st a i) y j = rc M c y j
    have : st j = .basic ∨ st j = .free ∨ st j = .fixed := by
      rcases hj with h | h | h
      · exact Or.inr (Or.inl h)
      · exact Or.inr (Or.inr h)
      · exact Or.inl h
    rw [e j, delta_other this]; grind

/-! ## STB-06.3: a start dual feasible only within a tolerance -/

/-- The claim of STB-06.3 as worded: if the start is dual feasible within `τ`
(`d_j ≥ −τ` at lower, `d_j ≤ τ` at upper) then after the perturbation it is exactly dual
feasible. -/
def ToleranceClaim : Prop :=
  ∀ (k n : Nat) (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat)
    (st : Fin n → Status) (a : Fin n → Rat) (ε τ : Rat),
    0 < ε → 0 ≤ τ → AmountOK ε c st a →
    (∀ j, st j = .atLower → -τ ≤ rc M c y j) → (∀ j, st j = .atUpper → rc M c y j ≤ τ) →
    (∀ j, st j = .atLower → 0 ≤ rc M (pc c st a) y j) ∧
    (∀ j, st j = .atUpper → rc M (pc c st a) y j ≤ 0)

/-- STB-06.3, REFUTED: one row `M = [1]`, one column at lower with `c = 0`, `y = ε` (so
`d = −ε`), `τ = ε`, `a = ε/2` (the lowest allowed amount), `ε = 1/1000000`: within the
tolerance at the start, but `d' = −ε/2 < 0`. -/
theorem perturbation_within_tolerance_start : ¬ ToleranceClaim := by
  intro h
  let ε : Rat := 1 / 1000000
  have hok : AmountOK ε (fun _ : Fin 1 => (0 : Rat)) (fun _ => .atLower) (fun _ => ε / 2) := by
    intro j _; simp only [qabs]; grind
  have hrc : ∀ (c : Fin 1 → Rat),
      rc (k := 1) (n := 1) (fun _ _ => (1 : Rat)) c (fun _ => ε) 0 = c 0 - ε := by
    intro c; simp only [rc, sumN_one]; grind
  have := (h 1 1 (fun _ _ => 1) (fun _ => 0) (fun _ => ε) (fun _ => .atLower) (fun _ => ε / 2) ε ε
    (by grind) (by grind) hok
    (by intro j _; rw [fin1 j, hrc]; grind)
    (by intro j hj; cases hj)).1 0 rfl
  rw [hrc] at this
  simp only [pc, delta] at this
  grind

/-- STB-06.3, true form: with `τ ≤ ε/2` a start dual feasible within `τ` is exactly dual
feasible after the perturbation (`a_j ≥ ε·(1 + |c_j|)/2 ≥ ε/2 ≥ τ`). -/
theorem perturbation_within_tolerance_start_true_form {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (y : Fin k → Rat) (st : Fin n → Status) (a : Fin n → Rat) (ε τ : Rat)
    (hε : 0 < ε) (hτ : τ ≤ ε / 2) (ha : AmountOK ε c st a)
    (hl : ∀ j, st j = .atLower → -τ ≤ rc M c y j)
    (hu : ∀ j, st j = .atUpper → rc M c y j ≤ τ) :
    (∀ j, st j = .atLower → 0 ≤ rc M (pc c st a) y j) ∧
    (∀ j, st j = .atUpper → rc M (pc c st a) y j ≤ 0) := by
  have e := (perturbation_leaves_multipliers_alone M c (delta st a) y st
    (delta_zero_on_basic st a)).1
  refine ⟨?_, ?_⟩
  · intro j hj
    have := (amount_pos hε ha (Or.inl hj)).1
    have := hl j hj
    show 0 ≤ rc M (fun i => c i + delta st a i) y j
    rw [e j, delta_lower hj]; grind
  · intro j hj
    have := (amount_pos hε ha (Or.inr hj)).1
    have := hu j hj
    show rc M (fun i => c i + delta st a i) y j ≤ 0
    rw [e j, delta_upper hj]; grind

/-- The code's constants meet the hypothesis of the true form: `τ = 1e-7 ≤ 1e-6 / 2`. -/
theorem code_constants_meet_the_hypothesis : (1 / 10000000 : Rat) ≤ (1 / 1000000) / 2 := by
  grind

/-! ## STB-06.4: how far the perturbed objective is from the true one -/

/-- `|δ_j| ≤ ε·(1 + |c_j|)` for every column. -/
theorem delta_abs_le {n : Nat} {ε : Rat} {c : Fin n → Rat} {st : Fin n → Status}
    {a : Fin n → Rat} (hε : 0 < ε) (ha : AmountOK ε c st a) (j : Fin n) :
    qabs (delta st a j) ≤ ε * (1 + qabs (c j)) := by
  have hq := qabs_nonneg (c j)
  have hp : 0 ≤ ε * (1 + qabs (c j)) := Rat.mul_nonneg (Rat.le_of_lt hε) (by grind)
  cases h : st j with
  | atLower =>
    rw [delta_lower h]
    have h1 := (ha j (Or.inl h)).2
    have h2 := (amount_pos hε ha (Or.inl h)).2
    have e : qabs (a j) = a j := by unfold qabs; split <;> grind
    rw [e]; exact h1
  | atUpper =>
    rw [delta_upper h]
    have h1 := (ha j (Or.inr h)).2
    have h2 := (amount_pos hε ha (Or.inr h)).2
    have e : qabs (-(a j)) = a j := by unfold qabs; split <;> grind
    rw [e]; exact h1
  | basic => rw [delta_other (Or.inl h)]; have e : qabs 0 = 0 := rfl; rw [e]; exact hp
  | free => rw [delta_other (Or.inr (Or.inl h))]; have e : qabs 0 = 0 := rfl; rw [e]; exact hp
  | fixed => rw [delta_other (Or.inr (Or.inr h))]; have e : qabs 0 = 0 := rfl; rw [e]; exact hp

/-- STB-06.4: for every `x`, `Σ c'_j x_j − Σ c_j x_j = Σ δ_j x_j`, and
`|Σ δ_j x_j| ≤ Σ ε·(1 + |c_j|)·|x_j|`. -/
theorem perturbed_objective_differs_by_delta_dot_x {n : Nat} (c : Fin n → Rat)
    (st : Fin n → Status) (a : Fin n → Rat) (ε : Rat) (hε : 0 < ε) (ha : AmountOK ε c st a)
    (x : Fin n → Rat) :
    dot (pc c st a) x - dot c x = dot (delta st a) x ∧
    qabs (dot (delta st a) x) ≤ sumN n (fun j => ε * (1 + qabs (c j)) * qabs (x j)) := by
  constructor
  · have : dot (pc c st a) x = dot c x + dot (delta st a) x := by
      unfold dot
      rw [← sumN_add]
      apply sumN_congr
      intro j; simp only [pc]; grind
    rw [this]; grind
  · have h1 := sumN_abs_le n (fun j => delta st a j * x j)
    have h2 := sumN_le n (fun j => qabs (delta st a j * x j))
      (fun j => ε * (1 + qabs (c j)) * qabs (x j))
      (fun j => abs_mul_le (delta_abs_le hε ha j))
    unfold dot
    grind

/-! ## STB-06.5: the perturbed optimum need not be the true optimum -/

/-- A vector with three entries. -/
def v3 (a b e : Rat) : Fin 3 → Rat := fun j => if j.val = 0 then a else if j.val = 1 then b else e

theorem dot_v3 (a b e p q r : Rat) : dot (v3 a b e) (v3 p q r) = a * p + b * q + e * r := by
  simp [dot, sumN_three, v3]

theorem v3_eta (p : Fin 3 → Rat) : p = v3 (p 0) (p 1) (p 2) := by
  funext j; rcases fin3 j with rfl | rfl | rfl <;> rfl

/-- `ε = 1e-6`. -/
def eps : Rat := 1 / 1000000

/-- The row `x₁ + x₂ − s = 0` (variables `x₁, x₂, s`). -/
def exM : Fin 1 → Fin 3 → Rat := fun _ => v3 1 1 (-1)

/-- True costs `(1, 1 + ε/2, 0)`. -/
def exC : Fin 3 → Rat := v3 1 (1 + eps / 2) 0

/-- The slack basis: `s` basic, `x₁`, `x₂` nonbasic at lower. -/
def exSt : Fin 3 → Status := fun j => if j.val = 2 then .basic else .atLower

/-- Amounts: `a₁ = 7ε/4`, `a₂ = ε·(1 + (1 + ε/2))/2` (the lowest allowed). -/
def exA : Fin 3 → Rat := v3 (7 * eps / 4) (eps * (1 + (1 + eps / 2)) / 2) 0

/-- Feasibility for the true bounds `x₁ ≥ 0`, `x₂ ≥ 0`, `s ≥ 1`. -/
def Feas (p : Fin 3 → Rat) : Prop :=
  (∀ i, dot (exM i) p = 0) ∧ 0 ≤ p 0 ∧ 0 ≤ p 1 ∧ 1 ≤ p 2

theorem ex_row (p : Fin 3 → Rat) : dot (exM 0) p = p 0 + p 1 - p 2 := by
  rw [v3_eta p]; simp only [exM, dot_v3]; simp [v3]; grind

theorem ex_pc : pc exC exSt exA = v3 (1 + 7 * eps / 4) (1 + eps / 2 + eps * (1 + (1 + eps / 2)) / 2) 0 := by
  funext j
  rcases fin3 j with rfl | rfl | rfl <;> simp [pc, delta, exC, exSt, exA, v3] <;> grind

theorem ex_rc (c : Fin 3 → Rat) (y : Fin 1 → Rat) :
    rc exM c y 0 = c 0 - y 0 ∧ rc exM c y 1 = c 1 - y 0 ∧ rc exM c y 2 = c 2 + y 0 := by
  simp [rc, sumN_one, exM, v3]; grind

theorem ex_obj (c0 c1 c2 : Rat) (p : Fin 3 → Rat) :
    dot (v3 c0 c1 c2) p = c0 * p 0 + c1 * p 1 + c2 * p 2 := by
  rw [v3_eta p, dot_v3]; simp [v3]

theorem ex_eq (p : Fin 3 → Rat) (a b e : Rat) (h0 : p 0 = a) (h1 : p 1 = b) (h2 : p 2 = e) :
    p = v3 a b e := by
  rw [v3_eta p, h0, h1, h2]

/-- STB-06.5: the perturbation is within the allowed range; the slack basis is dual feasible
for the true costs; the unique true optimum is `(1, 0)` (s = 1), the unique perturbed
optimum is `(0, 1)` (s = 1); at the basis `{x₂}` the only multiplier is `y = c₂`, which with
the perturbed costs gives a dual feasible basis (d'₁ > 0, d'_s > 0) and with the true costs
gives `d₁ = −ε/2 < 0` (not dual feasible once the perturbation is removed). -/
theorem perturbed_optimum_need_not_be_true_optimum :
    AmountOK eps exC exSt exA ∧
    -- the start (slack) basis: `s` basic forces `y = 0`; `d = c ≥ 0` on the columns at lower
    (∀ y : Fin 1 → Rat, rc exM exC y 2 = 0 → y 0 = 0) ∧
    0 ≤ rc exM exC (fun _ => 0) 0 ∧ 0 ≤ rc exM exC (fun _ => 0) 1 ∧
    -- the true costs: unique optimum (1, 0, 1)
    (Feas (v3 1 0 1) ∧ dot exC (v3 1 0 1) = 1 ∧
      ∀ p, Feas p → 1 ≤ dot exC p ∧ (dot exC p = 1 → p = v3 1 0 1)) ∧
    -- the perturbed costs: unique optimum (0, 1, 1)
    (Feas (v3 0 1 1) ∧ dot (pc exC exSt exA) (v3 0 1 1) = pc exC exSt exA 1 ∧
      ∀ p, Feas p → pc exC exSt exA 1 ≤ dot (pc exC exSt exA) p ∧
        (dot (pc exC exSt exA) p = pc exC exSt exA 1 → p = v3 0 1 1)) ∧
    -- the basis {x₂} at (0, 1, 1): its multiplier, dual feasible for c', not for c
    (∀ c : Fin 3 → Rat, ∀ y : Fin 1 → Rat, rc exM c y 1 = 0 → y 0 = c 1) ∧
    (∀ y : Fin 1 → Rat, rc exM (pc exC exSt exA) y 1 = 0 →
      0 < rc exM (pc exC exSt exA) y 0 ∧ 0 < rc exM (pc exC exSt exA) y 2) ∧
    (∀ y : Fin 1 → Rat, rc exM exC y 1 = 0 → rc exM exC y 0 = -(eps / 2) ∧ rc exM exC y 0 < 0) := by
  have rowF : ∀ p, Feas p → p 0 + p 1 - p 2 = 0 ∧ 0 ≤ p 0 ∧ 0 ≤ p 1 ∧ 1 ≤ p 2 := by
    intro p hp; have := hp.1 0; rw [ex_row] at this; exact ⟨this, hp.2⟩
  have feasI : ∀ p, p 0 + p 1 - p 2 = 0 → 0 ≤ p 0 → 0 ≤ p 1 → 1 ≤ p 2 → Feas p := by
    intro p h a b e; refine ⟨?_, a, b, e⟩; intro i; rw [fin1 i, ex_row]; exact h
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro j hj
    rcases fin3 j with rfl | rfl | rfl
    · simp [exA, exC, v3, qabs, eps]; grind
    · simp [exA, exC, v3, qabs, eps]; grind
    · simp [exSt] at hj
  · intro y hy; rw [(ex_rc exC y).2.2] at hy; simp [exC, v3] at hy; grind
  · rw [(ex_rc exC _).1]; simp [exC, v3] <;> grind
  · rw [(ex_rc exC _).2.1]; simp [exC, v3, eps]; grind
  · refine ⟨feasI _ (by simp [v3] <;> grind) (by simp [v3] <;> grind) (by simp [v3] <;> grind)
    (by simp [v3] <;> grind), ?_, ?_⟩
    · rw [exC, ex_obj]; simp [v3] <;> grind
    · intro p hp
      obtain ⟨h, a, b, e⟩ := rowF p hp
      rw [exC, ex_obj]
      constructor
      · simp [eps]; grind
      · intro ho
        apply ex_eq <;> simp [eps] at ho <;> grind
  · refine ⟨feasI _ (by simp [v3] <;> grind) (by simp [v3] <;> grind) (by simp [v3] <;> grind)
    (by simp [v3] <;> grind), ?_, ?_⟩
    · rw [ex_pc, ex_obj]; simp [v3] <;> grind
    · intro p hp
      obtain ⟨h, a, b, e⟩ := rowF p hp
      rw [ex_pc, ex_obj]
      simp only [v3]
      constructor
      · simp [eps]; grind
      · intro ho
        apply ex_eq <;> simp [eps] at ho <;> grind
  · intro c y hy; rw [(ex_rc c y).2.1] at hy; grind
  · intro y hy
    obtain ⟨e0, e1, e2⟩ := ex_rc (pc exC exSt exA) y
    rw [e1, ex_pc] at hy
    rw [e0, e2, ex_pc]
    simp [v3, eps] at hy ⊢
    grind
  · intro y hy
    obtain ⟨e0, e1, _⟩ := ex_rc exC y
    rw [e1] at hy
    rw [e0]
    simp [exC, v3, eps] at hy ⊢
    grind

/-- STB-06.5: removing the perturbation restores the true costs: `c' − δ = c`. -/
theorem removal_restores_true_costs {n : Nat} (c : Fin n → Rat) (st : Fin n → Status)
    (a : Fin n → Rat) : (fun j => pc c st a j - delta st a j) = c := by
  funext j; simp only [pc]; grind

end StartPerturbation

#print axioms StartPerturbation.sumN_add
#print axioms StartPerturbation.sumN_le
#print axioms StartPerturbation.sumN_congr
#print axioms StartPerturbation.sumN_abs_le
#print axioms StartPerturbation.sumN_one
#print axioms StartPerturbation.sumN_three
#print axioms StartPerturbation.fin1
#print axioms StartPerturbation.fin3
#print axioms StartPerturbation.qabs_nonneg
#print axioms StartPerturbation.abs_mul_le
#print axioms StartPerturbation.delta_lower
#print axioms StartPerturbation.delta_upper
#print axioms StartPerturbation.delta_other
#print axioms StartPerturbation.delta_zero_on_basic
#print axioms StartPerturbation.amount_pos
#print axioms StartPerturbation.share_threshold_as_integers
#print axioms StartPerturbation.share_is_a_fraction
#print axioms StartPerturbation.share_boundary_examples
#print axioms StartPerturbation.perturbation_leaves_multipliers_alone
#print axioms StartPerturbation.perturbation_keeps_dual_feasibility
#print axioms StartPerturbation.perturbation_within_tolerance_start
#print axioms StartPerturbation.perturbation_within_tolerance_start_true_form
#print axioms StartPerturbation.code_constants_meet_the_hypothesis
#print axioms StartPerturbation.delta_abs_le
#print axioms StartPerturbation.perturbed_objective_differs_by_delta_dot_x
#print axioms StartPerturbation.dot_v3
#print axioms StartPerturbation.v3_eta
#print axioms StartPerturbation.ex_row
#print axioms StartPerturbation.ex_pc
#print axioms StartPerturbation.ex_rc
#print axioms StartPerturbation.ex_obj
#print axioms StartPerturbation.ex_eq
#print axioms StartPerturbation.perturbed_optimum_need_not_be_true_optimum
#print axioms StartPerturbation.removal_restores_true_costs
