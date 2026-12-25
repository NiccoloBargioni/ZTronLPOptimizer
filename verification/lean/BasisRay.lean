/-
  BasisRay.lean: the ray that a basis stands for (SPECIFICATION-v0.2.md §4.1, §13.4; `Simplex.hasRayWithNoTolerance`,
  `Simplex.isMultiple`). Repair of the finding `aModelWithAnOptimumIsNotCalledUnbounded`.

  A run that ends "unbounded" hands back a direction whose entries are rounded. The direction that its basis stands for is the
  solution of a square system: what is outside the basis moves by numbers that are chosen, or rests, and the basic columns
  and rows move as `[A −I]·d = 0` then has it, `B·v = b`. The solve gives v up to an error. Where an entry is larger than twice
  its error its sign is known. The others have to be 0, exactly, for the direction to be a ray, and no solve shows that. A count
  does.

  A1  `more_unknowns_than_equations`: k equations in k + 1 unknowns have a solution that is not 0 everywhere.
  A2  `what_rests_is_zero`: B is square and has no kernel. Its columns are in an order in which the k basic ones that move come
      first, and its rows in one in which the k rows come first that have to be solved. Where each of the r others has nothing
      that moves in it, or is a multiple of one of the k over what moves, on both sides of the equation, every solution of
      `B·v = b` has 0 in the r places that rest. Nothing is assumed of the k rows but their number.
  B1  `multiple_of_crosswise`: a row whose products crosswise with another are the same is a multiple of it.
  B2  `sign_is_known_above`, `sign_is_known_below`: an entry whose computed value is more than its error from 0 has the sign
      of that value.
  B3  `the_fall_is_known`: the objective falls along v where it falls along the computed entries by more than the errors
      can take, each weighed with the size of its cost.
  With these the direction meets the hypotheses of `unbounded_of_ray_rows` (RayCheck.lean): the problem is unbounded from any
  point that it has.
  REFUTED
  R1  "an entry that is smaller than its error is 0": `v0 = 1`, `v0 − v1 = 1 + 2⁻⁶⁰` has v1 = −2⁻⁶⁰. Two rows have something that
      moves in them and one basic column moves, so A2 does not apply (`a_small_entry_need_not_be_zero`).
  R2  "a row that is a multiple of a held row up to a rounding is held": `(1, −1)` is 0 along (1, 1) and `(1, −1 − 2⁻⁵²)` is
      not (`a_near_multiple_moves`). So the products of B1 are compared with nothing rounded.
  R3  "a row that is held is found to be": the sum of two rows that rest rests too, and is a multiple of neither
      (`a_sum_of_held_rows_is_held`). There the package says that nothing is proved.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles. That an error bounds what it is the error of is a
  hypothesis: the package takes it from the last corrections of a solve in twice the working precision and proves nothing of
  it. That B has no kernel is one too: the package has factored it, and its corrections shrank. Nothing about which
  entries are taken as moving, about how often such a ray is found, or about a point; not that the Swift code meets
  the hypotheses.
  Self-contained, core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean BasisRay.lean
-/

namespace BasisRay

/-! # 0. Sums, and what is used of numbers -/

theorem sum_zero {a b : Rat} (h1 : a = 0) (h2 : b = 0) : a + b = 0 := by grind

theorem gone {p q : Rat} (h : p = 0) : p * q = 0 := by grind

theorem scaled {p q l y : Rat} (h : p = l * q) : p * y = l * (q * y) := by
  subst h
  grind

/-- `sumTo n f` is `f 0 + f 1 + … + f (n-1)`. -/
def sumTo : Nat → (Nat → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumTo n f + f n

theorem sumTo_succ (n : Nat) (f : Nat → Rat) : sumTo (n + 1) f = sumTo n f + f n := rfl

theorem sumTo_congr (n : Nat) (f g : Nat → Rat) (h : ∀ j, j < n → f j = g j) : sumTo n f = sumTo n g := by
  induction n with
  | zero => rfl
  | succ n ih =>
    have h1 := ih (fun j hj => h j (by omega))
    have h2 := h n (by omega)
    simp only [sumTo]
    rw [h1, h2]

theorem sumTo_zero (n : Nat) (f : Nat → Rat) (h : ∀ j, j < n → f j = 0) : sumTo n f = 0 := by
  induction n with
  | zero => rfl
  | succ n ih =>
    show sumTo n f + f n = 0
    exact sum_zero (ih (fun j hj => h j (by omega))) (h n (by omega))

theorem sumTo_add (n : Nat) (f g : Nat → Rat) : sumTo n (fun j => f j + g j) = sumTo n f + sumTo n g := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_mul (n : Nat) (c : Rat) (f : Nat → Rat) : sumTo n (fun j => c * f j) = c * sumTo n f := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_le (n : Nat) (f g : Nat → Rat) (h : ∀ j, j < n → f j ≤ g j) : sumTo n f ≤ sumTo n g := by
  induction n with
  | zero => exact Rat.le_refl
  | succ n ih =>
    have h1 := ih (fun j hj => h j (by omega))
    have h2 := h n (by omega)
    simp only [sumTo]
    grind

theorem sumTo_split (k r : Nat) (f : Nat → Rat) :
    sumTo (k + r) f = sumTo k f + sumTo r (fun j => f (k + j)) := by
  induction r with
  | zero => show sumTo k f = sumTo k f + 0; grind
  | succ r ih =>
    have e1 : sumTo (k + (r + 1)) f = sumTo (k + r) f + f (k + r) := sumTo_succ (k + r) f
    have e2 : sumTo (r + 1) (fun j => f (k + j)) = sumTo r (fun j => f (k + j)) + f (k + r) :=
      sumTo_succ r (fun j => f (k + j))
    rw [e1, e2, ih]
    grind

/-! # A. The count -/

/-- `x` with `t` in place k. -/
def glue (k : Nat) (x : Nat → Rat) (t : Rat) : Nat → Rat := fun j => if j = k then t else x j

theorem glue_below {k j : Nat} {x : Nat → Rat} {t : Rat} (h : j < k) : glue k x t j = x j := by
  unfold glue
  exact ite_eq_right (by omega)

theorem glue_at (k : Nat) (x : Nat → Rat) (t : Rat) : glue k x t k = t := by
  unfold glue
  exact ite_eq_left rfl

theorem sumTo_glue (k : Nat) (f x : Nat → Rat) (t : Rat) :
    sumTo (k + 1) (fun j => f j * glue k x t j) = sumTo k (fun j => f j * x j) + f k * t := by
  have e : sumTo k (fun j => f j * glue k x t j) = sumTo k (fun j => f j * x j) := by
    apply sumTo_congr
    intro j hj
    show f j * glue k x t j = f j * x j
    rw [glue_below hj]
  show sumTo k (fun j => f j * glue k x t j) + f k * glue k x t k = sumTo k (fun j => f j * x j) + f k * t
  rw [e, glue_at]

theorem sumTo_glue_left (k : Nat) (f x : Nat → Rat) (t : Rat) :
    sumTo (k + 1) (fun j => glue k f t j * x j) = sumTo k (fun j => f j * x j) + t * x k := by
  have e : sumTo k (fun j => glue k f t j * x j) = sumTo k (fun j => f j * x j) := by
    apply sumTo_congr
    intro j hj
    show glue k f t j * x j = f j * x j
    rw [glue_below hj]
  show sumTo k (fun j => glue k f t j * x j) + glue k f t k * x k = sumTo k (fun j => f j * x j) + t * x k
  rw [e, glue_at]

/-- Row i of the rows without row p. -/
def rowPast (p i : Nat) : Nat := if i < p then i else i + 1

theorem rowPast_reaches {p i k : Nat} (hi : i < k + 1) (hp : p < k + 1) (hne : i ≠ p) :
    ∃ i', i' < k ∧ rowPast p i' = i := by
  by_cases h : i < p
  · refine ⟨i, by omega, ?_⟩
    unfold rowPast
    split <;> omega
  · refine ⟨i - 1, by omega, ?_⟩
    unfold rowPast
    split <;> omega

/-- A row that has nothing in the column whose unknown is free. -/
theorem free_unknown {S a : Rat} (h1 : S = 0) (h2 : a = 0) : S + a * 1 = 0 := by grind

/-- Row p itself, after its last unknown was chosen to be −c. -/
theorem eliminate_own {T c ap : Rat} (hc : c * ap = T) : T + ap * -c = 0 := by
  subst hc
  grind

/-- Another row, from which `l` times row p was taken. -/
theorem eliminate_other {S T l c ai ap : Rat} (h : S + -l * T = 0) (hl : l * ap = ai) (hc : c * ap = T) :
    S + ai * -c = 0 := by
  subst hl
  subst hc
  grind

/-- **A1.** k equations in k + 1 unknowns have a solution that is not 0 everywhere. -/
theorem more_unknowns_than_equations (k : Nat) : ∀ a : Nat → Nat → Rat,
    ∃ x : Nat → Rat, (∃ j, j < k + 1 ∧ x j ≠ 0) ∧
      ∀ i, i < k → sumTo (k + 1) (fun j => a i j * x j) = 0 := by
  induction k with
  | zero =>
    intro a
    refine ⟨fun _ => 1, ⟨0, by omega, ?_⟩, ?_⟩
    · show (1 : Rat) ≠ 0
      grind
    · intro i hi
      omega
  | succ k ih =>
    intro a
    by_cases h : ∀ i, i < k + 1 → a i (k + 1) = 0
    · -- Nothing is in the last column: that unknown is free.
      refine ⟨glue (k + 1) (fun _ => 0) 1, ⟨k + 1, by omega, ?_⟩, ?_⟩
      · rw [glue_at]
        grind
      · intro i hi
        have h1 : sumTo (k + 1) (fun j => a i j * (0 : Rat)) = 0 := by
          apply sumTo_zero
          intro j _
          show a i j * 0 = 0
          grind
        rw [sumTo_glue]
        exact free_unknown h1 (h i hi)
    · -- Row p has something there: the others are freed of it by row p.
      have hex : ∃ p, p < k + 1 ∧ a p (k + 1) ≠ 0 := by
        apply Classical.byContradiction
        intro hno
        apply h
        intro i hi
        apply Classical.byContradiction
        intro hne
        exact hno ⟨i, hi, hne⟩
      obtain ⟨p, hp, hap⟩ := hex
      obtain ⟨x, ⟨q, hq, hxq⟩, hx⟩ :=
        ih (fun i j => a (rowPast p i) j - a (rowPast p i) (k + 1) / a p (k + 1) * a p j)
      have hc : sumTo (k + 1) (fun j => a p j * x j) / a p (k + 1) * a p (k + 1)
          = sumTo (k + 1) (fun j => a p j * x j) := Rat.div_mul_cancel hap
      refine ⟨glue (k + 1) x (-(sumTo (k + 1) (fun j => a p j * x j) / a p (k + 1))), ⟨q, by omega, ?_⟩, ?_⟩
      · rw [glue_below hq]
        exact hxq
      · intro i hi
        rw [sumTo_glue]
        by_cases hip : i = p
        · subst hip
          exact eliminate_own hc
        · obtain ⟨i', hi', hs⟩ := rowPast_reaches hi hp hip
          subst hs
          have hl : a (rowPast p i') (k + 1) / a p (k + 1) * a p (k + 1) = a (rowPast p i') (k + 1) :=
            Rat.div_mul_cancel hap
          have hrow : sumTo (k + 1) (fun j =>
              (a (rowPast p i') j - a (rowPast p i') (k + 1) / a p (k + 1) * a p j) * x j) = 0 := hx i' hi'
          have e1 : sumTo (k + 1) (fun j =>
              (a (rowPast p i') j - a (rowPast p i') (k + 1) / a p (k + 1) * a p j) * x j)
              = sumTo (k + 1) (fun j => a (rowPast p i') j * x j
                + -(a (rowPast p i') (k + 1) / a p (k + 1)) * (a p j * x j)) := by
            apply sumTo_congr
            intro j _
            show (a (rowPast p i') j - a (rowPast p i') (k + 1) / a p (k + 1) * a p j) * x j
              = a (rowPast p i') j * x j + -(a (rowPast p i') (k + 1) / a p (k + 1)) * (a p j * x j)
            generalize a (rowPast p i') (k + 1) / a p (k + 1) = l
            grind
          have e2 : sumTo (k + 1) (fun j => a (rowPast p i') j * x j
                + -(a (rowPast p i') (k + 1) / a p (k + 1)) * (a p j * x j))
              = sumTo (k + 1) (fun j => a (rowPast p i') j * x j)
                + sumTo (k + 1) (fun j => -(a (rowPast p i') (k + 1) / a p (k + 1)) * (a p j * x j)) :=
            sumTo_add (k + 1) (fun j => a (rowPast p i') j * x j)
              (fun j => -(a (rowPast p i') (k + 1) / a p (k + 1)) * (a p j * x j))
          have e3 : sumTo (k + 1) (fun j => -(a (rowPast p i') (k + 1) / a p (k + 1)) * (a p j * x j))
              = -(a (rowPast p i') (k + 1) / a p (k + 1)) * sumTo (k + 1) (fun j => a p j * x j) :=
            sumTo_mul (k + 1) (-(a (rowPast p i') (k + 1) / a p (k + 1))) (fun j => a p j * x j)
          have h4 : sumTo (k + 1) (fun j => a (rowPast p i') j * x j)
              + -(a (rowPast p i') (k + 1) / a p (k + 1)) * sumTo (k + 1) (fun j => a p j * x j) = 0 := by
            rw [← e3, ← e2, ← e1]
            exact hrow
          exact eliminate_other h4 hl hc

/-- The basic values that a solution of the first k rows gives: `z` for what moves, `t·v` for what rests. -/
def join (k : Nat) (z v : Nat → Rat) (t : Rat) : Nat → Rat := fun j => if j < k then z j else t * v j

theorem join_below {k j : Nat} {z v : Nat → Rat} {t : Rat} (h : j < k) : join k z v t j = z j := by
  unfold join
  exact ite_eq_left h

theorem join_above (k j : Nat) (z v : Nat → Rat) (t : Rat) : join k z v t (k + j) = t * v (k + j) := by
  unfold join
  exact ite_eq_right (by omega)

theorem sumTo_join (k r : Nat) (f z v : Nat → Rat) (t : Rat) :
    sumTo (k + r) (fun j => f j * join k z v t j)
      = sumTo k (fun j => f j * z j) + t * sumTo r (fun j => f (k + j) * v (k + j)) := by
  have e1 : sumTo k (fun j => f j * join k z v t j) = sumTo k (fun j => f j * z j) := by
    apply sumTo_congr
    intro j hj
    show f j * join k z v t j = f j * z j
    rw [join_below hj]
  have e2 : sumTo r (fun j => f (k + j) * join k z v t (k + j))
      = sumTo r (fun j => t * (f (k + j) * v (k + j))) := by
    apply sumTo_congr
    intro j _
    show f (k + j) * join k z v t (k + j) = t * (f (k + j) * v (k + j))
    rw [join_above]
    grind
  have e3 : sumTo r (fun j => t * (f (k + j) * v (k + j))) = t * sumTo r (fun j => f (k + j) * v (k + j)) :=
    sumTo_mul r t (fun j => f (k + j) * v (k + j))
  have e4 : sumTo (k + r) (fun j => f j * join k z v t j)
      = sumTo k (fun j => f j * join k z v t j) + sumTo r (fun j => f (k + j) * join k z v t (k + j)) :=
    sumTo_split k r (fun j => f j * join k z v t j)
  rw [e4, e1, e2, e3]

theorem turned {S D t : Rat} (h : S + D * t = 0) : S + t * D = 0 := by grind

theorem nothing_moves {Z V D b t : Rat} (h1 : Z = 0) (h2 : V + D = b) (h3 : V = 0) (h4 : b = 0) : Z + t * D = 0 := by
  have h5 : D = 0 := by grind
  subst h1
  subst h5
  grind

/-- A row that is `l` times another over what moves asks for nothing. `Z`, `V` and `D` are the sums of that other row along z,
along v over what moves, and along v over what rests, and b its right-hand side; with a dash they are those of the row itself. -/
theorem a_multiple_asks_nothing {Z V D b Z' V' D' b' t l : Rat} (h1 : Z + D * t = 0) (h2 : V + D = b) (h3 : V' + D' = b')
    (h4 : V' = l * V) (h5 : b' = l * b) (h6 : Z' = l * Z) : Z' + t * D' = 0 := by
  subst h4
  subst h5
  subst h6
  subst h2
  have e1 : D' = l * D := by grind
  subst e1
  have e2 : l * Z + t * (l * D) = l * (Z + D * t) := by grind
  have e3 : l * (Z + D * t) = l * 0 := congrArg (fun s => l * s) h1
  exact e2.trans (e3.trans (Rat.mul_zero l))

/-- **A2.** B is square and has no kernel; its first k columns are the basic ones that move, and the other r rest. Of its rows the
first k have to be solved. Each of the other r has nothing that moves in it, or is a multiple of one of the first k over what moves
and on the right-hand side. Then every solution has 0 in each place that rests. -/
theorem what_rests_is_zero {k r : Nat} {B : Nat → Nat → Rat} {b v : Nat → Rat}
    (hB : ∀ w : Nat → Rat, (∀ i, i < k + r → sumTo (k + r) (fun j => B i j * w j) = 0) → ∀ j, j < k + r → w j = 0)
    (hrest : ∀ i, i < r → ((∀ j, j < k → B (k + i) j = 0) ∧ b (k + i) = 0) ∨
      ∃ h l, h < k ∧ (∀ j, j < k → B (k + i) j = l * B h j) ∧ b (k + i) = l * b h)
    (hv : ∀ i, i < k + r → sumTo (k + r) (fun j => B i j * v j) = b i) :
    ∀ j, j < r → v (k + j) = 0 := by
  obtain ⟨z, ⟨q, hq, hzq⟩, hz⟩ := more_unknowns_than_equations k
    (fun i => glue k (B i) (sumTo r (fun j => B i (k + j) * v (k + j))))
  -- The first k rows, along z and with what the resting ones add at v.
  have hz' : ∀ i, i < k → sumTo k (fun j => B i j * z j) + sumTo r (fun j => B i (k + j) * v (k + j)) * z k = 0 := by
    intro i hi
    have h1 : sumTo (k + 1) (fun j => glue k (B i) (sumTo r (fun j => B i (k + j) * v (k + j))) j * z j) = 0 := hz i hi
    rw [sumTo_glue_left] at h1
    exact h1
  have hv' : ∀ i, i < k + r →
      sumTo k (fun j => B i j * v j) + sumTo r (fun j => B i (k + j) * v (k + j)) = b i := by
    intro i hi
    exact (sumTo_split k r (fun j => B i j * v j)).symm.trans (hv i hi)
  have hw : ∀ i, i < k + r → sumTo (k + r) (fun j => B i j * join k z v (z k) j) = 0 := by
    intro i hi
    rw [sumTo_join]
    by_cases hik : i < k
    · exact turned (hz' i hik)
    · obtain ⟨i', hi', hs⟩ : ∃ i', i' < r ∧ k + i' = i := ⟨i - k, by omega, by omega⟩
      subst hs
      have h2 := hv' (k + i') hi
      rcases hrest i' hi' with ⟨h3, h4⟩ | ⟨h, l, hh, h3, h4⟩
      · have e1 : sumTo k (fun j => B (k + i') j * z j) = 0 := by
          apply sumTo_zero
          intro j hj
          exact gone (h3 j hj)
        have e2 : sumTo k (fun j => B (k + i') j * v j) = 0 := by
          apply sumTo_zero
          intro j hj
          exact gone (h3 j hj)
        exact nothing_moves e1 h2 e2 h4
      · have e1 : sumTo k (fun j => B (k + i') j * z j) = l * sumTo k (fun j => B h j * z j) := by
          rw [← sumTo_mul]
          apply sumTo_congr
          intro j hj
          exact scaled (h3 j hj)
        have e2 : sumTo k (fun j => B (k + i') j * v j) = l * sumTo k (fun j => B h j * v j) := by
          rw [← sumTo_mul]
          apply sumTo_congr
          intro j hj
          exact scaled (h3 j hj)
        exact a_multiple_asks_nothing (hz' h hh) (hv' h (by omega)) h2 e2 h4 e1
  have h0 := hB (join k z v (z k)) hw
  -- z is 0 over what moves, so its last entry is not.
  have ht : z k ≠ 0 := by
    intro hk
    by_cases hqk : q = k
    · rw [hqk] at hzq
      exact hzq hk
    · have hlt : q < k := by omega
      have h1 := h0 q (by omega)
      rw [join_below hlt] at h1
      exact hzq h1
  intro j hj
  have h1 := h0 (k + j) (by omega)
  rw [join_above] at h1
  rcases Rat.mul_eq_zero.mp h1 with h2 | h2
  · exact absurd h2 ht
  · exact h2

/-! # B. What is known of a row, a sign and the fall -/

theorem crosswise {p q a b l : Rat} (h1 : l * q = p) (h2 : p * b = a * q) : q * (a - l * b) = 0 := by
  subst h1
  grind

theorem same {a b : Rat} (h : a - b = 0) : a = b := by grind

/-- **B1.** A row whose products crosswise with another one are the same is a multiple of it: `row·first of the other = first of
the row·other`, entry by entry. -/
theorem multiple_of_crosswise {row other : Nat → Rat} {n : Nat} (h0 : other 0 ≠ 0)
    (h : ∀ j, j < n → row 0 * other j = row j * other 0) :
    ∀ j, j < n → row j = row 0 / other 0 * other j := by
  intro j hj
  have h1 : row 0 / other 0 * other 0 = row 0 := Rat.div_mul_cancel h0
  rcases Rat.mul_eq_zero.mp (crosswise h1 (h j hj)) with h2 | h2
  · exact absurd h2 h0
  · exact same h2

/-- **B2.** An entry v whose computed value c is within e of it, and more than 2e above 0, is positive. -/
theorem sign_is_known_above {v c e : Rat} (he : 0 ≤ e) (h1 : c - v ≤ e) (h2 : 2 * e < c) : 0 < v := by grind

theorem sign_is_known_below {v c e : Rat} (he : 0 ≤ e) (h1 : v - c ≤ e) (h2 : c < -(2 * e)) : v < 0 := by grind

/-- What stands for an entry that is not known, 0, is within 3e of it. -/
theorem an_unknown_entry_is_near_zero {v c e : Rat} (h1 : c - v ≤ e) (h2 : v - c ≤ e) (h3 : c ≤ 2 * e) (h4 : -(2 * e) ≤ c) :
    v - 0 ≤ 3 * e ∧ 0 - v ≤ 3 * e := by
  constructor <;> grind

/-- `|q|`. -/
def size (q : Rat) : Rat := if q < 0 then -q else q

theorem a_term_is_near {c v d e : Rat} (h1 : v - d ≤ e) (h2 : d - v ≤ e) : c * v ≤ c * d + size c * e := by
  unfold size
  by_cases hc : c < 0
  · rw [ite_eq_left hc]
    have h3 := Rat.mul_le_mul_of_nonneg_left h2 (show 0 ≤ -c by grind)
    grind
  · rw [ite_eq_right hc]
    have h3 := Rat.mul_le_mul_of_nonneg_left h1 (show 0 ≤ c by grind)
    grind

theorem below {s p q : Rat} (h1 : s ≤ p + q) (h2 : p + q < 0) : s < 0 := by grind

/-- **B3.** The objective falls along v where the entries d that stand for it fall by more than their errors can take. -/
theorem the_fall_is_known {n : Nat} {c v d e : Nat → Rat} (h1 : ∀ j, j < n → v j - d j ≤ e j)
    (h2 : ∀ j, j < n → d j - v j ≤ e j)
    (hf : sumTo n (fun j => c j * d j) + sumTo n (fun j => size (c j) * e j) < 0) :
    sumTo n (fun j => c j * v j) < 0 := by
  have h3 : sumTo n (fun j => c j * v j) ≤ sumTo n (fun j => c j * d j + size (c j) * e j) := by
    apply sumTo_le
    intro j hj
    exact a_term_is_near (h1 j hj) (h2 j hj)
  have h4 : sumTo n (fun j => c j * d j + size (c j) * e j)
      = sumTo n (fun j => c j * d j) + sumTo n (fun j => size (c j) * e j) :=
    sumTo_add n (fun j => c j * d j) (fun j => size (c j) * e j)
  rw [h4] at h3
  exact below h3 hf

/-! # Refuted -/

/-- The 2 × 2 matrix with these rows. -/
def two (a b c d : Rat) : Nat → Nat → Rat := fun i j =>
  if i = 0 then (if j = 0 then a else b) else (if j = 0 then c else d)

/-- The pair. -/
def pair (a b : Rat) : Nat → Rat := fun i => if i = 0 then a else b

/-- **R1, refuted: "an entry that is smaller than its error is 0".** `v0 = 1` and `v0 − v1 = 1 + 2⁻⁶⁰`: the numbers of the right-hand
side are the same up to a rounding, and v1 is −2⁻⁶⁰. Both rows have v0 in them, and v0 alone moves by more than an error. -/
theorem a_small_entry_need_not_be_zero :
    let B := two 1 0 1 (-1)
    let v := pair 1 (-(1 / 2 ^ 60))
    sumTo 2 (fun j => B 0 j * v j) = 1 ∧ sumTo 2 (fun j => B 1 j * v j) = 1 + 1 / 2 ^ 60 ∧ v 1 ≠ 0 := by
  decide +kernel

/-- **R2, refuted: "a row that is a multiple of a held row up to a rounding is held".** Along (1, 1) the row (1, −1) rests and
(1, −1 − 2⁻⁵²) goes down. -/
theorem a_near_multiple_moves :
    let d := pair 1 1
    sumTo 2 (fun j => pair 1 (-1) j * d j) = 0 ∧ sumTo 2 (fun j => pair 1 (-1 - 1 / 2 ^ 52) j * d j) < 0 := by
  decide +kernel

/-- **R3, refuted: "a row that is held is found to be".** A row that is the sum of two that rest rests, whether it is a multiple of
one of them or not. The count of A2 does not see it. -/
theorem a_sum_of_held_rows_is_held {n : Nat} {p q d : Nat → Rat} (hp : sumTo n (fun j => p j * d j) = 0)
    (hq : sumTo n (fun j => q j * d j) = 0) : sumTo n (fun j => (p j + q j) * d j) = 0 := by
  have e : sumTo n (fun j => (p j + q j) * d j) = sumTo n (fun j => p j * d j + q j * d j) := by
    apply sumTo_congr
    intro j _
    show (p j + q j) * d j = p j * d j + q j * d j
    grind
  exact (e.trans (sumTo_add n (fun j => p j * d j) (fun j => q j * d j))).trans (sum_zero hp hq)

end BasisRay

#print axioms BasisRay.more_unknowns_than_equations
#print axioms BasisRay.what_rests_is_zero
#print axioms BasisRay.multiple_of_crosswise
#print axioms BasisRay.sign_is_known_above
#print axioms BasisRay.sign_is_known_below
#print axioms BasisRay.the_fall_is_known
#print axioms BasisRay.a_small_entry_need_not_be_zero
#print axioms BasisRay.a_near_multiple_moves
#print axioms BasisRay.a_sum_of_held_rows_is_held
