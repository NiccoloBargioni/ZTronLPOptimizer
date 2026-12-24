/-
  ForcingSlack2.lean — when a forcing row may give up a slack (third pass of 2026-12-24 over finding 1 of the
  closing review of group PRE-08; SPECIFICATION-v0.2.md §7.2, rule P3; the first repair is §13.17 item 98,
  this one item 101).

  The setting is that of ForcingSlack.lean: a row `a·x ≤ u` has its least value over the box, `a·b`, with every
  column of the row at its bound `b_j`, and rule P3 removes the row and fixes its columns at b.  Where the row
  has a slack, u − a·b > 0, the first repair asked every other row whether what it loses is within a tolerance.
  That refused rows that are forcing as written (R7), and nine planted problems lost their optimum by it;
  and it did not hold behind the rows it asked (R4 of ForcingSlack.lean).  The rule now gives a slack up in two
  cases (`takesItsColumns` in PresolveRules+ForcingRows.swift): it is within what rounding leaves open of the
  row's own numbers and what the run itself moved the ends by (`openDistance`), or nothing else loses
  anything (`nothingElseLoses`).  The objective alone may lose a part in 1e10 of its value where that is
  known: what it loses at most is `the_other_way_round` of ForcingSlack.lean.

  A lower side `g ≤ r·x` of another row is what the theorems speak of.  An upper side is the lower side of the
  negated row, and a forcing row at its lower side is the negated row at its upper side.

  Map: theorem → what it backs.
  * T1 `a_side_that_no_column_leads_away_from_keeps_all`: where no column's way to b leads away from a side,
    r_j·a_j ≤ 0 for each that is not at b already, the side has at least what it had.  No slack is in it.
  * T2 `nothing_is_left_to_multiply`: where that is so for every side and for the cost, each point of the problem has
    one with the row's columns at b that holds every side it held, exactly, and costs no more.  This is for any
    number of rows at once, so for a chain of rows of any length; and since what is held is held exactly, the same
    can be said again of the problem that is left.
  * T3 `a_row_forcing_as_written_has_a_slack_of_rounding`: numbers that are each off by a relative u, in a row whose
    least value is its bound as written, leave a slack of at most (3u + u²)·Σ|a_j·b_j|: less than four units in the last
    place of that sum, for u = 2⁻⁵³.  (`perturbed_products` of EmptyRowCheck.lean and the rounding of the bound.)
  * T4 `an_equation_is_missed_by_its_slack`: with the lower side at the same number, the point at b misses it by
    the slack and no more: what limits the slack limits the miss.
  * T5 `what_moved_ends_put_into_the_slack`: where the run has moved the ends outward, from b to b', the row's least value
    falls by Σ a_j·(b_j − b'_j), each term |a_j| times the distance: so much of the slack is the run's own.
  * Refuted claims.
    R6 `a_slack_of_a_few_units_can_be_multiplied`: "a slack within the rounding of the row's numbers is nothing to any
       other row": `0.1·x + y ≤ 100.00000000000004` beside `v ≤ 5e14·y`, in doubles.  This is what the rule still gives
       up, and the test `aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt` stays red for it.
    R7 `the_rounding_of_a_healthy_row_is_not_within_the_tolerance_of_the_others`: "a row that is forcing as written
       takes no more than its tolerance from any other": `0.7·x + 1.3·y ≤ 8.8` beside one that has 1e15·y.

  Where the claims stop: exact arithmetic over Rat; T3 speaks of numbers that are each rounded once and not of a bound
  that was summed in doubles (m terms, m·u·Σ|a_j·b_j| to first order, is the standard bound of recursive summation:
  Higham, Accuracy and Stability of Numerical Algorithms, §4.2); nothing about which slack the model means, which is
  R6; nothing about duals; nothing about integer columns; not that the Swift code meets the hypotheses.

  Self-contained; core Lean only, no imports.  Section 0 copied from ForcingSlack.lean and EmptyRowCheck.lean.
  Written by the repair pass without a compiler at hand; compiled by the session on 2026-12-24, without a
  warning or an error, and no `sorry` in it.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean ForcingSlack2.lean
-/

namespace ForcingSlack2

/-! # 0. Sums and sizes (copied from ForcingSlack.lean and EmptyRowCheck.lean) -/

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

theorem sumN_neg (n : Nat) (f : Fin n → Rat) :
    sumN n (fun j => -(f j)) = -(sumN n f) := by
  have h := sumN_mul n (-1) f
  have e : (fun j => -(f j)) = (fun j => (-1) * f j) := by funext j; grind
  rw [e, h]; grind

theorem dot_neg_left {n : Nat} (a x : Fin n → Rat) : dot (fun j => -(a j)) x = -(dot a x) := by
  unfold dot
  have e : (fun j => -(a j) * x j) = (fun j => -(a j * x j)) := by funext j; grind
  rw [e, sumN_neg]

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

/-- `|x|`. -/
def absr (x : Rat) : Rat := if 0 ≤ x then x else -x

theorem absr_bounds (x : Rat) : x ≤ absr x ∧ -x ≤ absr x := by
  unfold absr; split <;> grind

theorem absr_le {x k : Rat} (h1 : x ≤ k) (h2 : -x ≤ k) : absr x ≤ k := by
  unfold absr; split <;> grind

/-- Triangle inequality for `sumN`. -/
theorem absr_sumN_le : ∀ (n : Nat) (f : Fin n → Rat),
    absr (sumN n f) ≤ sumN n (fun j => absr (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp [sumN, absr]
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := absr_bounds (sumN n (fun i => f i.castSucc))
    have h3 := absr_bounds (f (Fin.last n))
    apply absr_le <;> grind

/-- `|δ·ε| ≤ u·u` when `|δ|, |ε| ≤ u`. -/
theorem prod_bound {δ ε u : Rat} (hu : 0 ≤ u) (hd : -u ≤ δ ∧ δ ≤ u) (he : -u ≤ ε ∧ ε ≤ u) :
    δ * ε ≤ u * u ∧ -(u * u) ≤ δ * ε := by
  by_cases hδ : 0 ≤ δ
  · have a1 := mul_le_mul_of_nonneg hδ he.2
    have a2 := mul_le_mul_of_nonneg hδ he.1
    have a3 := mul_le_mul_of_nonneg hu (show δ ≤ u from hd.2)
    grind
  · have hδ' : 0 ≤ -δ := by grind
    have a1 := mul_le_mul_of_nonneg hδ' he.2
    have a2 := mul_le_mul_of_nonneg hδ' he.1
    have a3 := mul_le_mul_of_nonneg hu (show -δ ≤ u by grind)
    grind

/-- `|x·c| ≤ k·|x|` when `|c| ≤ k`. -/
theorem absr_mul_le {x c k : Rat} (h1 : c ≤ k) (h2 : -k ≤ c) : absr (x * c) ≤ k * absr x := by
  unfold absr
  by_cases hx : 0 ≤ x
  · have a1 := mul_le_mul_of_nonneg hx h1
    have a2 := mul_le_mul_of_nonneg hx h2
    simp only [hx, ite_true]
    split <;> grind
  · have hx' : 0 ≤ -x := by grind
    have a1 := mul_le_mul_of_nonneg hx' h1
    have a2 := mul_le_mul_of_nonneg hx' h2
    simp only [hx, ite_false]
    split <;> grind

theorem perturbed_products (n : Nat) (a v δ ε : Fin n → Rat) (u : Rat) (hu : 0 ≤ u)
    (hδ : ∀ j, -u ≤ δ j ∧ δ j ≤ u) (hε : ∀ j, -u ≤ ε j ∧ ε j ≤ u) :
    absr (sumN n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) - sumN n (fun j => a j * v j))
      ≤ (2 * u + u * u) * sumN n (fun j => absr (a j * v j)) := by
  have hdiff : sumN n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) - sumN n (fun j => a j * v j)
      = sumN n (fun j => (a j * v j) * (δ j + ε j + δ j * ε j)) := by
    have e1 := sumN_neg n (fun j => a j * v j)
    have e2 := sumN_add n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) (fun j => -(a j * v j))
    have e3 : (fun j => a j * (1 + δ j) * (v j * (1 + ε j)) + -(a j * v j)) =
        (fun j => (a j * v j) * (δ j + ε j + δ j * ε j)) := by funext j; grind
    rw [e3] at e2
    grind
  rw [hdiff, ← sumN_mul]
  apply Rat.le_trans (absr_sumN_le n _)
  apply sumN_le
  intro j
  have p := prod_bound hu (hδ j) (hε j)
  have d := hδ j
  have e := hε j
  exact absr_mul_le (by grind) (by grind)

/-! # 1. Nothing else loses anything -/

variable {n : Nat}

/-- `b` has the columns of the row `a` on the bounds where the row is least over the box, and `x` is a
point of the box: no term of the row is less at `x` than at `b`. -/
def LeastAt (a b x : Fin n → Rat) : Prop := ∀ j, 0 ≤ a j * (x j - b j)

/-- `x` with the columns of the row `a` put at `b`. -/
def putAt (a b x : Fin n → Rat) : Fin n → Rat := fun j => if a j = 0 then x j else b j

/-- One column whose way to its bound does not lower `r·x`: `d = x_j − b_j` is on the side that `a` gives it. -/
theorem term_spared {r a d : Rat} (ha : a ≠ 0) (hp : 0 ≤ a * d) (h : r * a ≤ 0) : r * d ≤ 0 := by
  have h1 : 0 ≤ -(r * a) * (a * d) := Rat.mul_nonneg (by grind) hp
  by_cases h2 : r * d ≤ 0
  · exact h2
  · have h3 : 0 < r * d := by grind
    have h4 : 0 < a * a := by
      by_cases hpos : 0 < a
      · exact Rat.mul_pos hpos hpos
      · have hneg : 0 < -a := by grind
        have h5 := Rat.mul_pos hneg hneg
        grind
    have h6 := Rat.mul_pos h4 h3
    have h7 : a * a * (r * d) = -(-(r * a) * (a * d)) := by grind
    rw [h7] at h6
    grind

/-- **T1.** No column of the row `a` that is not at `b` already leads away from the lower side of the row `r` on its
way there (`r_j·a_j ≤ 0`): `r·x` is no less with these columns at `b`. -/
theorem a_side_that_no_column_leads_away_from_keeps_all (a b x r : Fin n → Rat) (h : LeastAt a b x)
    (hr : ∀ j, a j ≠ 0 → x j ≠ b j → r j * a j ≤ 0) : dot r x ≤ dot r (putAt a b x) := by
  have hterm : ∀ j, r j * x j ≤ r j * putAt a b x j := by
    intro j
    by_cases hj : a j = 0
    · have e : putAt a b x j = x j := by unfold putAt; simp only [hj, ↓reduceIte]
      have e' : r j * putAt a b x j = r j * x j := by rw [e]
      grind
    · have e : putAt a b x j = b j := by unfold putAt; simp only [hj, ↓reduceIte]
      have e' : r j * putAt a b x j = r j * b j := by rw [e]
      by_cases hx : x j = b j
      · have e'' : r j * x j = r j * b j := by rw [hx]
        grind
      · have h1 := term_spared hj (h j) (hr j hj hx)
        grind
  exact sumN_le n _ _ hterm

/-- **T2.** Nothing else loses anything: no way of a column of the row `a` to `b` leads away from a side `rl_k ≤ A_k·x`, for any of
the `m` sides, nor from where the cost `c` leads. Then each point that holds the sides has one with the columns of the row at
`b` that holds every side as it did and costs no more. -/
theorem nothing_is_left_to_multiply {m : Nat} (A : Fin m → Fin n → Rat) (rl : Fin m → Rat)
    (a b c x : Fin n → Rat) (h : LeastAt a b x) (hx : ∀ k, rl k ≤ dot (A k) x)
    (hrow : ∀ k j, a j ≠ 0 → x j ≠ b j → A k j * a j ≤ 0)
    (hcost : ∀ j, a j ≠ 0 → x j ≠ b j → 0 ≤ c j * a j) :
    (∀ k, rl k ≤ dot (A k) (putAt a b x)) ∧ dot c (putAt a b x) ≤ dot c x := by
  constructor
  · intro k
    exact Rat.le_trans (hx k) (a_side_that_no_column_leads_away_from_keeps_all a b x (A k) h (hrow k))
  · have hneg : ∀ j, a j ≠ 0 → x j ≠ b j → -(c j) * a j ≤ 0 := by
      intro j hj hxj
      have h2 := hcost j hj hxj
      grind
    have h1 := a_side_that_no_column_leads_away_from_keeps_all a b x (fun j => -(c j)) h hneg
    rw [dot_neg_left, dot_neg_left] at h1
    grind

/-! # 2. The rounding of the row's own numbers -/

/-- **T3.** `a_j`, `v_j` and `g` are the numbers of a row as written, forcing: `g = Σ a_j·v_j`. Each is stored off by at most a
relative `u`. The slack that the stored numbers have is at most `(3u + u²)·Σ|a_j·v_j|`. -/
theorem a_row_forcing_as_written_has_a_slack_of_rounding (n : Nat) (a v δ ε : Fin n → Rat) (g γ u : Rat)
    (hu : 0 ≤ u) (hδ : ∀ j, -u ≤ δ j ∧ δ j ≤ u) (hε : ∀ j, -u ≤ ε j ∧ ε j ≤ u) (hγ : -u ≤ γ ∧ γ ≤ u)
    (hg : sumN n (fun j => a j * v j) = g) :
    g * (1 + γ) - sumN n (fun j => a j * (1 + δ j) * (v j * (1 + ε j)))
      ≤ (3 * u + u * u) * sumN n (fun j => absr (a j * v j)) := by
  have h1 := perturbed_products n a v δ ε u hu hδ hε
  have h2 : absr (sumN n (fun j => a j * v j)) ≤ sumN n (fun j => absr (a j * v j)) :=
    absr_sumN_le n (fun j => a j * v j)
  rw [hg] at h1 h2
  have h3 := absr_bounds (sumN n (fun j => a j * (1 + δ j) * (v j * (1 + ε j))) - g)
  have h4 : absr (g * γ) ≤ u * absr g := absr_mul_le hγ.2 hγ.1
  have h5 := absr_bounds (g * γ)
  have h6 := mul_le_mul_of_nonneg hu h2
  grind

/-- **T4.** An equation, `g ≤ a·x ≤ g`, whose least value is `g − s`: the point at `b` misses the lower side by `s`, so a limit on the
slack is a limit on the miss. -/
theorem an_equation_is_missed_by_its_slack (a b : Fin n → Rat) (g s limit : Rat) (h : dot a b = g - s)
    (hs : s ≤ limit) : g - limit ≤ dot a b ∧ g - dot a b = s := by
  constructor <;> grind

/-- **T5.** The ends of the columns moved from `b` to `b'`: the least value of the row changes by the sum of the entries times the
distances. With each `b'_j` on the outer side of `b_j` for `a_j` no term is negative, and so much of the row's slack is what the
moves have put there. -/
theorem what_moved_ends_put_into_the_slack (a b b' : Fin n → Rat) :
    dot a b - dot a b' = sumN n (fun j => a j * (b j - b' j)) := by
  have e : (fun j => a j * (b j - b' j)) = (fun j => a j * b j + -(a j * b' j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_neg]
  unfold dot; grind

/-! # 3. Refuted claims -/

/-- **R6, refuted: "a slack within the rounding of the row's numbers is nothing to any other row".** The doubles 0.1 and
100.00000000000004 in `0.1·x + y ≤ 100.00000000000004`, x ≥ 1000, y ≥ 0: y = 3.7e-14 holds the row at x = 1000, and
`v ≤ 5e14·y` has v = 18.5 there; with y = 0 no v above 0 holds. The slack is 2.6 units in the last place of 100. -/
theorem a_slack_of_a_few_units_can_be_multiplied :
    let c : Rat := 3602879701896397 / 2 ^ 55
    let u : Rat := 7036874417766403 / 2 ^ 46
    c * 1000 + 37 / 10 ^ 15 ≤ u ∧ u - c * 1000 ≤ 4 / 2 ^ 46 ∧ (37 : Rat) / 2 ≤ 5 * 10 ^ 14 * (37 / 10 ^ 15) ∧
      (∀ v : Rat, v ≤ 5 * 10 ^ 14 * 0 → v ≤ 0) := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel, ?_⟩
  intro v hv
  have h1 : (5 : Rat) * 10 ^ 14 * 0 = 0 := by decide +kernel
  rw [h1] at hv
  exact hv

/-- **R7, refuted: "a row that is forcing as written takes no more than its tolerance from any other".** `0.7·x + 1.3·y ≤ 8.8`
with x ≥ 7 and y ≥ 3 is met exactly in decimals. In doubles it has a slack, less than one unit in the last place of 8.8, of
which a row with 1e15·y makes more than 0.8. -/
theorem the_rounding_of_a_healthy_row_is_not_within_the_tolerance_of_the_others :
    let c : Rat := 3152519739159347 / 2 ^ 52
    let d : Rat := 5854679515581645 / 2 ^ 52
    let u : Rat := 4953959590107546 / 2 ^ 49
    (7 : Rat) / 10 * 7 + 13 / 10 * 3 = 88 / 10 ∧ 0 < u - (c * 7 + d * 3) ∧ u - (c * 7 + d * 3) < 1 / 2 ^ 49 ∧
      8 / 10 < 10 ^ 15 * (u - (c * 7 + d * 3)) := by
  decide +kernel

end ForcingSlack2

#print axioms ForcingSlack2.a_side_that_no_column_leads_away_from_keeps_all
#print axioms ForcingSlack2.nothing_is_left_to_multiply
#print axioms ForcingSlack2.perturbed_products
#print axioms ForcingSlack2.a_row_forcing_as_written_has_a_slack_of_rounding
#print axioms ForcingSlack2.an_equation_is_missed_by_its_slack
#print axioms ForcingSlack2.what_moved_ends_put_into_the_slack
#print axioms ForcingSlack2.a_slack_of_a_few_units_can_be_multiplied
#print axioms ForcingSlack2.the_rounding_of_a_healthy_row_is_not_within_the_tolerance_of_the_others
