/-
  ThinRays.lean — what an exact ray proves beside an answer that is optimal within tolerances.
  (SPECIFICATION-v0.2.md §4.1, §4.2; repair DEF-01, finding I: MIPLIB 2017 `supportcase35`.)

  The LP relaxation of `supportcase35` has the ray (1, 1, 1, 1, 1) on five of its columns, with
  the costs -19.5, three times 6.49999976158142, and 0: it falls by 7.15e-7 a unit, with terms
  of 39. This file has that loop in small, with the cost 6.5 - 2^-26 and a slack of entry 16, and
  the general statements around it. Exact arithmetic over `Rat` only: nothing about doubles.

  Core Lean only (no Mathlib). Check with the 4.36.0 binary: lean ThinRays.lean

  Programs here are `min c·x`, `A x = b`, `x ≥ 0` (every row an equation, every column with the
  lower bound 0 alone), which is the shape of the loop. The certificate for bounds and rows of
  every kind is `unbounded_of_exactRay` in RayCheck.lean.
-/

namespace ThinRays

/-- `sumN n f` is `f 0 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j + g j) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 + 0; grind
  | succ n ih =>
    intro f g; simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]; grind

theorem sumN_mul : ∀ (n : Nat) (k : Rat) (f : Fin n → Rat),
    sumN n (fun j => k * f j) = k * sumN n f := by
  intro n
  induction n with
  | zero => intro k f; simp [sumN]
  | succ n ih => intro k f; simp only [sumN]; rw [ih k (fun i => f i.castSucc)]; grind

theorem sumN_le : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) → sumN n f ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; simp [sumN]
  | succ n ih =>
    intro f g h; simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

theorem sumN_exchange : ∀ (m n : Nat) (A : Fin m → Fin n → Rat) (y : Fin m → Rat) (r : Fin n → Rat),
    sumN n (fun j => sumN m (fun i => A i j * y i) * r j) = sumN m (fun i => y i * dot (A i) r) := by
  intro m n A y r
  induction m with
  | zero =>
    simp only [sumN]
    have : (fun j : Fin n => (0 : Rat) * r j) = fun _ => 0 := by funext j; grind
    rw [this]; exact sumN_zero n
  | succ m ih =>
    have h := ih (fun i => A i.castSucc) (fun i => y i.castSucc)
    simp only [sumN]
    rw [← h]
    have e : (fun j : Fin n => (sumN m (fun i => A i.castSucc j * y i.castSucc) + A (Fin.last m) j * y (Fin.last m)) * r j)
        = fun j => sumN m (fun i => A i.castSucc j * y i.castSucc) * r j + y (Fin.last m) * (A (Fin.last m) j * r j) := by
      funext j; grind
    rw [e, sumN_add, sumN_mul]; rfl

/-! ## A. What a ray says of every choice of multipliers -/

/-- The reduced costs of `y`: `d_j = c_j - Σ_i a_ij y_i`. -/
def reduced {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => c j - sumN m (fun i => A i j * y i)

/-- A1. Along a direction that no row notices, the reduced costs add up to the fall of the
objective, whatever the multipliers. -/
theorem reduced_costs_along_a_ray {m n : Nat} {A : Fin m → Fin n → Rat} {c r : Fin n → Rat}
    (hA : ∀ i, dot (A i) r = 0) (y : Fin m → Rat) : dot (reduced A c y) r = dot c r := by
  have h := sumN_exchange m n A y r
  have hz : sumN m (fun i => y i * dot (A i) r) = 0 := by
    have : (fun i => y i * dot (A i) r) = fun _ => 0 := by funext i; rw [hA i]; grind
    rw [this]; exact sumN_zero m
  rw [hz] at h
  have e : (fun j => reduced A c y j * r j)
      = fun j => c j * r j + (-1) * (sumN m (fun i => A i j * y i) * r j) := by
    funext j; simp only [reduced]; grind
  unfold dot
  rw [e, sumN_add, sumN_mul, h]; grind

/-- A2. So no multipliers are better than the ray allows: if every reduced cost is at least
`-t·w_j`, then `t·Σ w_j r_j` is at least the fall. With `w = 1` this is the absolute reading of
the dual tolerance, with `w_j = max(1, terms_j)` the relative one. -/
theorem a_ray_bounds_the_multipliers {m n : Nat} {A : Fin m → Fin n → Rat} {c r w : Fin n → Rat} {t : Rat}
    (hA : ∀ i, dot (A i) r = 0) (hr : ∀ j, 0 ≤ r j) (y : Fin m → Rat)
    (hd : ∀ j, -(t * w j) ≤ reduced A c y j) : -(dot c r) ≤ t * dot w r := by
  have h1 := reduced_costs_along_a_ray (c := c) hA y
  have h2 : sumN n (fun j => (-t) * (w j * r j)) ≤ dot (reduced A c y) r := by
    apply sumN_le; intro j
    have := Rat.mul_le_mul_of_nonneg_right (hd j) (hr j)
    grind
  rw [sumN_mul] at h2
  unfold dot at *
  grind

/-! ## B. The loop in small: K = 16, a fall of 3·2^-26 a unit -/

/-- The cost of the three columns: `6.5 - 2^-26`. -/
def q : Rat := 13 / 2 - 1 / 2 ^ 26

/-- A point of the loop: `x1 = x2 = x3 = x4 = v`, `x5 = s`. The rows are `x1 - x4 = 0`,
`x2 - 16 x5 = 1`, `x3 - x2 = 0`, `x4 - x3 = 0`. -/
def Feasible (x1 x2 x3 x4 x5 : Rat) : Prop :=
  x1 - x4 = 0 ∧ x2 - 16 * x5 = 1 ∧ x3 - x2 = 0 ∧ x4 - x3 = 0 ∧
  0 ≤ x1 ∧ 0 ≤ x2 ∧ 0 ≤ x3 ∧ 0 ≤ x4 ∧ 0 ≤ x5

def cost (x1 x2 x3 x4 : Rat) : Rat := -(39 / 2) * x1 + q * x2 + q * x3 + q * x4

/-- B1. The loop is unbounded: below every level there is a feasible point. -/
theorem the_loop_is_unbounded : ∀ M : Rat, ∃ x1 x2 x3 x4 x5, Feasible x1 x2 x3 x4 x5 ∧ cost x1 x2 x3 x4 < M := by
  intro M
  -- the step 2^26·|M| + 1 along the ray (16, 16, 16, 16, 1)
  have key : ∀ t : Rat, 0 ≤ t → Feasible (1 + 16 * t) (1 + 16 * t) (1 + 16 * t) (1 + 16 * t) t ∧
      cost (1 + 16 * t) (1 + 16 * t) (1 + 16 * t) (1 + 16 * t) = -(3 / 2 ^ 26) * (1 + 16 * t) := by
    intro t ht
    refine ⟨⟨by grind, by grind, by grind, by grind, by grind, by grind, by grind, by grind, ht⟩, ?_⟩
    unfold cost q; grind
  by_cases hM : 0 ≤ M
  · obtain ⟨hf, hc⟩ := key 0 (by grind)
    exact ⟨_, _, _, _, _, hf, by rw [hc]; grind⟩
  · obtain ⟨hf, hc⟩ := key (2 ^ 26 * (-M)) (by grind)
    exact ⟨_, _, _, _, _, hf, by rw [hc]; grind⟩

/-- B2. The answer that §4.2 keeps on it, `x = (1, 1, 1, 1, 0)` with the slack's reduced cost
alone off: with `y = (-39/2, y2, …)` chosen so that the four columns of the loop have the reduced
cost 0, the slack's is `-16·3·2^-26`, which is 7.15 tolerances of 1e-7: near, and not clean. -/
theorem the_kept_answer_misses_by_seven_tolerances :
    (∀ y1 y2 y3 y4 : Rat, -(39 / 2) - y1 = 0 → q - (y2 - y3) = 0 → q - (y3 - y4) = 0 → q - (y4 - y1) = 0 →
      0 - (-16) * y2 = -(48 / 2 ^ 26)) ∧
    (1 : Rat) / 10 ^ 7 < 48 / 2 ^ 26 ∧ (48 : Rat) / 2 ^ 26 ≤ 10 * (1 / 10 ^ 7) := by
  refine ⟨?_, by grind, by grind⟩
  intro y1 y2 y3 y4 h1 h2 h3 h4
  unfold q at *; grind

/-! ## C. Refuted: an answer that the measure passes proves that there is an optimum -/

/-- C1. The statement that a repair could have rested on is false: "if a feasible point and
multipliers miss nothing by more than a tolerance, the program has an optimum". On `min -x/2^27`,
`x ≥ 0`, with no row, the point 0 is feasible and complementary and its reduced cost `-2^-27` is
within `10^-7`, and the program is unbounded. So a measure within tolerances cannot tell the two
apart, at any tolerance above 0; an exact ray can. -/
theorem a_clean_measure_does_not_prove_an_optimum :
    ¬ (∀ c : Rat, -(1 / 10 ^ 7) ≤ c → ∃ L : Rat, ∀ x : Rat, 0 ≤ x → L ≤ c * x) := by
  intro h
  obtain ⟨L, hL⟩ := h (-(1 / 2 ^ 27)) (by grind)
  by_cases h0 : 0 ≤ L
  · have := hL 1 (by grind); grind
  · have := hL (2 ^ 27 * (-L) + 2 ^ 27) (by grind); grind

/-- C2. The same at every tolerance above 0. -/
theorem no_tolerance_proves_an_optimum (τ : Rat) (hτ : 0 < τ) :
    ¬ (∀ c : Rat, -τ ≤ c → ∃ L : Rat, ∀ x : Rat, 0 ≤ x → L ≤ c * x) := by
  intro h
  obtain ⟨L, hL⟩ := h (-τ) (by grind)
  have hc : (1 - L) / τ * τ = 1 - L := Rat.div_mul_cancel (by grind)
  by_cases h0 : 0 < L
  · have := hL 0 (by grind); grind
  · have hpos : 0 ≤ (1 - L) / τ := by
      apply Classical.byContradiction; intro hn
      have := Rat.mul_lt_mul_of_pos_right (show (1 - L) / τ < 0 by grind) hτ
      grind
    have := hL ((1 - L) / τ) hpos
    grind

/-! ## D. A ray that is wrong by a little proves nothing: the loop held at 10^12 -/

/-- D1. The loop with one more row, `x1/10^12 ≤ 1`: the direction misses that row by `10^-12` a
unit, far within every tolerance, and the objective has a floor. So an exact check refuses it, and
has to. -/
theorem the_held_loop_has_an_optimum : ∀ x1 x2 x3 x4 x5, Feasible x1 x2 x3 x4 x5 → 1 / 10 ^ 12 * x1 ≤ 1 →
    -(3 / 2 ^ 26) * 10 ^ 12 ≤ cost x1 x2 x3 x4 := by
  intro x1 x2 x3 x4 x5 h hrow
  obtain ⟨h1, _, h3, h4, _, _, _, _, _⟩ := h
  unfold cost q; grind

/-- D2. And that floor is far below the answer that is kept, whose objective is `-3/2^26`: more
than 44,000 below. -/
theorem the_kept_answer_is_far_from_it : -(3 / 2 ^ 26) * 10 ^ 12 < -(3 / 2 ^ 26 : Rat) - 44000 := by grind

/-! ## E. A fall that is more than the rounding of the costs

The costs of a problem as given are doubles, and a cost typed in decimals is within `u = 2^-53`
of its double, relatively. A direction that is flat for the costs that were meant can fall for
their doubles in the last place. So the exact check asks for more than a fall: for one that no
rounding of the costs explains. -/

/-- The magnitude of a rational. -/
def mag (x : Rat) : Rat := max x (-x)

theorem mag_mul_of_nonneg {c r : Rat} (hr : 0 ≤ r) : mag (c * r) = mag c * r := by
  unfold mag
  by_cases hc : 0 ≤ c
  · have := Rat.mul_nonneg hc hr
    have e1 : max c (-c) = c := by grind
    have e2 : max (c * r) (-(c * r)) = c * r := by grind
    rw [e1, e2]
  · have := Rat.mul_nonneg (show 0 ≤ -c by grind) hr
    have e1 : max c (-c) = -c := by grind
    have e2 : max (c * r) (-(c * r)) = -(c * r) := by grind
    rw [e1, e2]; grind

theorem mag_neg (x : Rat) : mag (-x) = mag x := by unfold mag; grind

/-- What moving a cost by at most `u` of its magnitude adds to its term. -/
theorem moved_term {c c' r u : Rat} (h1 : c' - c ≤ u * mag c) (h2 : c - c' ≤ u * mag c) :
    c' * r ≤ c * r + u * mag (c * r) := by
  by_cases hr : 0 ≤ r
  · rw [mag_mul_of_nonneg hr]
    have := Rat.mul_le_mul_of_nonneg_right h1 hr
    grind
  · have hr' : 0 ≤ -r := by grind
    have e : mag (c * r) = mag c * (-r) := by
      rw [← mag_mul_of_nonneg hr', ← mag_neg (c * -r)]; congr 1; grind
    rw [e]
    have := Rat.mul_le_mul_of_nonneg_right h2 hr'
    grind

/-- E1. Where the terms of the fall, each enlarged by `u` of its magnitude, still add up to less
than zero, the direction falls for every cost vector within `u` of the given one. -/
theorem the_fall_survives_the_rounding_of_the_costs {n : Nat} {c c' r : Fin n → Rat} {u : Rat}
    (h1 : ∀ j, c' j - c j ≤ u * mag (c j)) (h2 : ∀ j, c j - c' j ≤ u * mag (c j))
    (hf : dot c r + u * sumN n (fun j => mag (c j * r j)) < 0) : dot c' r < 0 := by
  have h : dot c' r ≤ sumN n (fun j => c j * r j + u * mag (c j * r j)) :=
    sumN_le n _ _ (fun j => moved_term (h1 j) (h2 j))
  rw [sumN_add, sumN_mul] at h
  unfold dot at *
  grind

/-- E2. Refuted: a fall in exact arithmetic is enough. With `c = 1/10 + 7/10 - 8/10` meant, which is
flat, costs moved by less than `2^-53` of their size fall. -/
theorem an_exact_fall_is_not_enough : ¬ (∀ a b d : Rat,
    mag (a - 1 / 10) ≤ 1 / 2 ^ 53 * (1 / 10) → mag (b - 7 / 10) ≤ 1 / 2 ^ 53 * (7 / 10) →
    mag (d + 8 / 10) ≤ 1 / 2 ^ 53 * (8 / 10) → a + b + d < 0 → (1 : Rat) / 10 + 7 / 10 + -(8 / 10) < 0) := by
  intro h
  have := h (1 / 10) (7 / 10 - 1 / 2 ^ 60) (-(8 / 10)) (by unfold mag; grind) (by unfold mag; grind)
    (by unfold mag; grind) (by grind)
  grind

end ThinRays

#print axioms ThinRays.reduced_costs_along_a_ray
#print axioms ThinRays.a_ray_bounds_the_multipliers
#print axioms ThinRays.the_loop_is_unbounded
#print axioms ThinRays.the_kept_answer_misses_by_seven_tolerances
#print axioms ThinRays.a_clean_measure_does_not_prove_an_optimum
#print axioms ThinRays.no_tolerance_proves_an_optimum
#print axioms ThinRays.the_held_loop_has_an_optimum
#print axioms ThinRays.the_kept_answer_is_far_from_it
#print axioms ThinRays.the_fall_survives_the_rounding_of_the_costs
#print axioms ThinRays.an_exact_fall_is_not_enough
