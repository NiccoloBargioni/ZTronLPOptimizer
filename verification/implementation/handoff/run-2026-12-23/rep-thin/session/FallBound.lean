/-
  FallBound.lean: the most that the objective can fall by along a ray, read off the reduced costs of an answer
  (SPECIFICATION-v0.2.md §4.1, §4.2, §9.5; `Simplex.mayFall(byMoreThan:on:reducedCosts:)`, `Simplex.unlessItFallsForEver`).
  Repair of the findings `withoutPresolveAFallNoEngineSeesIsNoOptimum` and `aModelThatFallsForEverIsNotGivenABound`.

  An answer is called optimal where no reduced cost has the wrong sign by more than a tolerance. A model whose objective falls
  for ever by less than that for each unit has such an answer too (`a_clean_measure_does_not_prove_an_optimum` in
  ThinRays.lean). A ray decides it, and looking for one costs a run. This file says when no run is needed.

  A direction r moves the columns by r and the rows by A·r. With any row multipliers y and `d = c − Aᵀy`:

  A1  `the_cost_along_a_direction`: `c·r = Σ d_j·r_j + Σ y_i·(A·r)_i`, for every r.
  A2  `the_fall_is_at_most`: so what the objective falls by along r is at most the sum of what each term can take off.
  B1  `term_le`: a column that goes at most u up and v down takes off at most `max (−d·u) (d·v)`; a row likewise. A column with
      no upper bound and no lower one has u = v = 1 along a ray whose largest entry is 1, and one with a bound has 0 on that
      side. So only the wrong signs count: a reduced cost below 0 on a column that nothing stops upwards, or above 0 on one
      that nothing stops downwards.
  B2  `the_reach_of_a_row`: a row goes at most as far as its columns can move it.
  B3  `the_most_a_ray_falls_by`: the sum of both.
  C1  `a_right_sign_holds_its_column`: along a ray that falls, what a right sign adds is at most that sum too.
  C2  `how_far_a_column_goes_against_its_cost`: so a column whose reduced cost d > 0 stands against its way goes at most M/d,
      where M is the sum. With these reaches the sum is taken again, and it is smaller.
  D1  `nothing_is_lost_within_the_floor`: where the sum is within the floor, no ray falls by more than the floor.

  REFUTED
  R1  "a reduced cost of the wrong sign shows a ray": `min −x/2²⁷` with 0 ≤ x ≤ 10 (the 10 a row) has an optimum
      (`a_wrong_sign_need_not_fall_for_ever`). So the sum past the floor is a reason to look, and no answer.
  R2  "a falling ray shows in one column outside the basis": in `min −2e·x1 + e·x2` with `b = x2 − x1` and all three at least 0,
      with b in the basis, x1 alone is stopped by b, x2 alone rises, and both together fall for ever
      (`no_single_column_shows_the_ray`). So the look goes on by pivots.
  R3  "a floor loses nothing": `min −x/2²⁷` with x ≥ 0 falls for ever by less than 10⁻⁷ for each unit
      (`the_floor_leaves_a_ray_out`). A solve keeps such an answer, as HiGHS does; a search gives no bound beside it.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles: here `d` is `c − Aᵀy`, and the package's `d` is that
  up to a rounding, so its sum is within the floor where the exact one is up to a rounding of its own; nothing about the second
  sum that the package takes, without what 8 units of roundoff on a column's terms can be: a ray that falls by no more than
  that is not looked for, and nothing here says that there is none; nothing about whether the run finds a ray that is there,
  which is measured (126 of 141 on 200 seeded models); that what it finds is a ray is decided in whole numbers (`unbounded_of_exactRay` in
  RayCheck.lean) and not here; not that the Swift code meets the hypotheses.
  Self-contained, core Lean only, no imports. Section 0 copied from ThinRays.lean and CutoffRowRounding.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean FallBound.lean
-/

namespace FallBound

variable {m n : Nat}

/-! # 0. Sums, copied -/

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

theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

theorem le_sumN_of_nonneg : ∀ (n : Nat) (f : Fin n → Rat) (j : Fin n), (∀ k, 0 ≤ f k) → f j ≤ sumN n f := by
  intro n
  induction n with
  | zero => intro f j _; exact j.elim0
  | succ n ih =>
    intro f j h
    simp only [sumN]
    have h0 : 0 ≤ sumN n (fun i => f i.castSucc) := by
      have h1 := sumN_le n (fun _ => 0) (fun i => f i.castSucc) (fun i => h i.castSucc)
      rw [sumN_zero] at h1; exact h1
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · have h1 : f k.castSucc ≤ sumN n (fun i => f i.castSucc) :=
        ih (fun i => f i.castSucc) k (fun i => h i.castSucc)
      have h2 := h (Fin.last n)
      grind
    · grind

/-! # A. The cost of a direction, by the reduced costs -/

/-- The reduced costs of the row multipliers `y`: `d_j = c_j − Σ_i a_ij·y_i`. -/
def reduced (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => c j - sumN m (fun i => A i j * y i)

/-- **A1.** Whatever the multipliers, the cost of a direction is what its columns have by the reduced costs and its rows by
the multipliers. -/
theorem the_cost_along_a_direction (A : Fin m → Fin n → Rat) (c r : Fin n → Rat) (y : Fin m → Rat) :
    dot c r = sumN n (fun j => reduced A c y j * r j) + sumN m (fun i => y i * dot (A i) r) := by
  have h := sumN_exchange m n A y r
  have e : (fun j => reduced A c y j * r j)
      = fun j => c j * r j + (-1) * (sumN m (fun i => A i j * y i) * r j) := by
    funext j; simp only [reduced]; grind
  have g : sumN n (fun j => reduced A c y j * r j) + sumN m (fun i => y i * dot (A i) r)
      = sumN n (fun j => c j * r j) := by
    rw [e, sumN_add, sumN_mul, h]; grind
  exact g.symm

/-- **A2.** The objective falls along `r` by at most the sum of what each term can take off. -/
theorem the_fall_is_at_most (A : Fin m → Fin n → Rat) (c r p : Fin n → Rat) (y q : Fin m → Rat)
    (hp : ∀ j, -(reduced A c y j * r j) ≤ p j) (hq : ∀ i, -(y i * dot (A i) r) ≤ q i) :
    -(dot c r) ≤ sumN n p + sumN m q := by
  have h1 := the_cost_along_a_direction A c r y
  have h2 : sumN n (fun j => (-1) * (reduced A c y j * r j)) ≤ sumN n p := by
    apply sumN_le; intro j
    have := hp j
    grind
  have h3 : sumN m (fun i => (-1) * (y i * dot (A i) r)) ≤ sumN m q := by
    apply sumN_le; intro i
    have := hq i
    grind
  rw [sumN_mul] at h2
  rw [sumN_mul] at h3
  grind

/-! # B. What a term can take off -/

theorem left_le_max (a b : Rat) : a ≤ max a b := by rw [Rat.max_def]; split <;> grind

theorem right_le_max (a b : Rat) : b ≤ max a b := by rw [Rat.max_def]; split <;> grind

/-- **B1.** A column, or a row, that goes at most `u` up and `v` down. -/
theorem term_le {d r u v : Rat} (h1 : r ≤ u) (h2 : -v ≤ r) : -(d * r) ≤ max (-d * u) (d * v) := by
  by_cases hd : 0 ≤ d
  · have h := Rat.mul_nonneg hd (show 0 ≤ r + v by grind)
    have e : d * (r + v) = d * r + d * v := by grind
    have h' : -(d * r) ≤ d * v := by grind
    exact Rat.le_trans h' (right_le_max _ _)
  · have h := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ u - r by grind)
    have e : -d * (u - r) = -d * u + d * r := by grind
    have h' : -(d * r) ≤ -d * u := by grind
    exact Rat.le_trans h' (left_le_max _ _)

/-- **B2.** How far up a row goes, where column `j` goes at most `u j` up and `v j` down. (Down: the same with `−a`.) -/
theorem the_reach_of_a_row {a r u v : Fin n → Rat} (hu : ∀ j, r j ≤ u j) (hv : ∀ j, -(v j) ≤ r j) :
    dot a r ≤ sumN n (fun j => max (a j * u j) (-(a j) * v j)) := by
  have h : ∀ j, a j * r j ≤ max (a j * u j) (-(a j) * v j) := by
    intro j
    have h1 := term_le (d := -(a j)) (hu j) (hv j)
    have e1 : -(-(a j) * r j) = a j * r j := by grind
    have e2 : -(-(a j)) * u j = a j * u j := by grind
    rw [e1, e2] at h1
    exact h1
  exact sumN_le n _ _ h

/-- **B3.** The most that the objective falls by along a direction whose columns go at most `u` up and `v` down and whose rows
go at most `U` up and `V` down. -/
theorem the_most_a_ray_falls_by (A : Fin m → Fin n → Rat) (c r u v : Fin n → Rat) (y U V : Fin m → Rat)
    (hu : ∀ j, r j ≤ u j) (hv : ∀ j, -(v j) ≤ r j) (hU : ∀ i, dot (A i) r ≤ U i) (hV : ∀ i, -(V i) ≤ dot (A i) r) :
    -(dot c r) ≤ sumN n (fun j => max (-(reduced A c y j) * u j) (reduced A c y j * v j))
      + sumN m (fun i => max (-(y i) * U i) (y i * V i)) :=
  the_fall_is_at_most A c r _ y _ (fun j => term_le (hu j) (hv j)) (fun i => term_le (hU i) (hV i))

/-! # C. The same sum holds the columns whose reduced cost has the right sign -/

/-- **C1.** Along a direction that does not rise, no column adds more than the whole of what the terms can take off. -/
theorem a_right_sign_holds_its_column (A : Fin m → Fin n → Rat) (c r p : Fin n → Rat) (y q : Fin m → Rat)
    (hp : ∀ j, -(reduced A c y j * r j) ≤ p j) (hq : ∀ i, -(y i * dot (A i) r) ≤ q i) (hp0 : ∀ j, 0 ≤ p j)
    (hfall : dot c r ≤ 0) (j : Fin n) : reduced A c y j * r j ≤ sumN n p + sumN m q := by
  have h1 := the_cost_along_a_direction A c r y
  have g : ∀ k, 0 ≤ p k + reduced A c y k * r k := by
    intro k
    have := hp k
    grind
  have h2 : p j + reduced A c y j * r j ≤ sumN n (fun k => p k + reduced A c y k * r k) :=
    le_sumN_of_nonneg n (fun k => p k + reduced A c y k * r k) j g
  rw [sumN_add] at h2
  have h3 : sumN m (fun i => (-1) * (y i * dot (A i) r)) ≤ sumN m q := by
    apply sumN_le; intro i
    have := hq i
    grind
  rw [sumN_mul] at h3
  have h4 := hp0 j
  grind

/-- **C2.** So a column whose reduced cost `d > 0` stands against its way goes at most `M/d` that way. -/
theorem how_far_a_column_goes_against_its_cost {d r M : Rat} (hd : 0 < d) (h : d * r ≤ M) : r ≤ M / d := by
  have e : M / d * d = M := Rat.div_mul_cancel (show d ≠ 0 by grind)
  by_cases hr : r ≤ M / d
  · exact hr
  · have h1 := Rat.mul_pos hd (show 0 < r - M / d by grind)
    have e1 : d * (r - M / d) = d * r - M / d * d := by grind
    grind

/-! # D. What a floor needs -/

/-- **D1.** Where the sum is at most the floor `τ`, no direction within those reaches falls by more than `τ`: the look at the
sum has found out all that a run could. -/
theorem nothing_is_lost_within_the_floor {fall sum τ : Rat} (h : fall ≤ sum) (hs : sum ≤ τ) : ¬ τ < fall := by
  grind

/-! # R. Refuted -/

/-- **R1, refuted: "a reduced cost of the wrong sign shows a ray".** `min −x/2²⁷` with `x ≥ 0` and the row `x ≤ 10`: with the
multiplier 0 the reduced cost is `−2⁻²⁷` on a column without an upper bound, and no point is below `−10/2²⁷`. -/
theorem a_wrong_sign_need_not_fall_for_ever :
    -(1 / 2 ^ 27 : Rat) < 0 ∧ ∀ x : Rat, 0 ≤ x → x ≤ 10 → -(10 / 2 ^ 27) ≤ -(1 / 2 ^ 27) * x := by
  refine ⟨by decide +kernel, ?_⟩
  intro x _ h
  have h1 := Rat.mul_nonneg (show (0 : Rat) ≤ 1 / 2 ^ 27 by decide +kernel) (show 0 ≤ 10 - x by grind)
  have e1 : (10 : Rat) / 2 ^ 27 = 1 / 2 ^ 27 * 10 := by decide +kernel
  rw [e1]
  generalize (1 : Rat) / 2 ^ 27 = q at h1 ⊢
  grind

/-- **R2, refuted: "a falling ray shows in one column outside the basis".** `min −2e·x1 + e·x2` with `b = x2 − x1`, all three at
least 0, and b in the basis: x1 alone takes b below 0, x2 alone makes the objective rise, and both together leave b at 0 and
fall by e for each unit. -/
theorem no_single_column_shows_the_ray (e : Rat) (he : 0 < e) :
    (∀ t : Rat, 0 < t → ¬ 0 ≤ 0 - t) ∧ (∀ t : Rat, 0 < t → 0 < -(2 * e) * 0 + e * t) ∧
    (∀ t : Rat, 0 < t → 0 ≤ t - t ∧ -(2 * e) * t + e * t < 0) := by
  refine ⟨?_, ?_, ?_⟩
  · intro t ht; grind
  · intro t ht
    have := Rat.mul_pos he ht
    grind
  · intro t ht
    have := Rat.mul_pos he ht
    refine ⟨by grind, by grind⟩

/-- **R3, refuted: "a floor loses nothing".** `min −x/2²⁷` with `x ≥ 0` is below every level somewhere, and falls by less than
`10⁻⁷` for each unit. -/
theorem the_floor_leaves_a_ray_out :
    (1 : Rat) / 2 ^ 27 < 1 / 10 ^ 7 ∧ ∀ M : Rat, ∃ x : Rat, 0 ≤ x ∧ -(1 / 2 ^ 27) * x < M := by
  refine ⟨by decide +kernel, ?_⟩
  intro M
  have e : (1 : Rat) / 2 ^ 27 * 2 ^ 27 = 1 := by decide +kernel
  have p : (0 : Rat) < 2 ^ 27 := by decide +kernel
  have q0 : (0 : Rat) < 1 / 2 ^ 27 := by decide +kernel
  generalize (2 : Rat) ^ 27 = k at e p q0 ⊢
  generalize (1 : Rat) / k = q at e q0 ⊢
  by_cases h0 : 0 ≤ M
  · exact ⟨1, by decide +kernel, by grind⟩
  · have h1 := Rat.mul_pos p (show 0 < -M + 1 by grind)
    refine ⟨k * (-M + 1), Rat.le_of_lt h1, ?_⟩
    have e2 : -q * (k * (-M + 1)) = -(q * k * (-M + 1)) := by grind
    rw [e2, e]
    grind

end FallBound

#print axioms FallBound.the_cost_along_a_direction
#print axioms FallBound.the_fall_is_at_most
#print axioms FallBound.term_le
#print axioms FallBound.the_reach_of_a_row
#print axioms FallBound.the_most_a_ray_falls_by
#print axioms FallBound.a_right_sign_holds_its_column
#print axioms FallBound.how_far_a_column_goes_against_its_cost
#print axioms FallBound.nothing_is_lost_within_the_floor
#print axioms FallBound.a_wrong_sign_need_not_fall_for_ever
#print axioms FallBound.no_single_column_shows_the_ray
#print axioms FallBound.the_floor_leaves_a_ray_out
