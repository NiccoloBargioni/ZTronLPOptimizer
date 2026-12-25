/-
  NearTwins.lean — exact-arithmetic mathematics behind the repair of the closing review of group
  PRE-15 (rule P8, duplicate columns: findings A and B) and of its finding C on rule P6 (free
  column singletons; specification v0.2 §7.2, §13.17 items 28 (c) and 35).

  A column `a_k` that is `λ·a_j + r` with `|r_i| ≤ 1e-10·|a_ik|` and more than rounding is a *near
  multiple* of column j, its *twin*. Rule P8 fixes such a column at a bound where `|r_i|` times the
  column's range is within the tolerance of every row. The review found that several of them move
  a row past its tolerance together (a problem with a point was called infeasible), and that the
  reduced cost of the fixed column can have the sign its bound forbids. Finding C: rule P6 leaves a
  cost that is meant to be 0 off 0 by what was rounded in the numbers of the problem, and the
  presolve recorded its column as improving forever.

  What of it is in the package (the session, 2026-12-24, §13.17 item 104): part C alone, the
  code of `costDataRounding(column:)` and `dropRoundedCost(column:)`. The repairs that parts A
  and B were written for are not: the account of A lost answers that held, through the engines
  (the pass's own count), and the exchange of B moves the duals without the point, so that the
  twin keeps its value beside a reduced cost, and moves them as well where the fixed column's
  own range ends the pivot and the duals as they were are the optimal ones
  (`NearMultipleExchangeNoteTests`). The code that the map below names for A and B
  (`nearMultipleMoves`, `movesTaken(with:)`, `mergeMoves`, `exchangedDuals(ofStep:y:)`) is in the
  pass's kits and not in the package. The theorems hold as they stand, and the next repair of
  A and B may cite them.

  Everything is over `Rat`; there is no floating point.

  Map: theorem → what it backs.
  * A1 `the_account_bounds_the_row`, A2 `within_the_tolerance`: moves that are each between `−down` and
    `up` are between the sums of those together, however many there are and in any order: the
    account per row of `PresolveWorkspace.nearMultipleMoves` and the test of `movesTaken(with:)`.
    A3 `a_merged_column_moves_the_row` and `a_merged_column_moves_the_row_neg`: the two numbers of a near
    multiple that is merged (`mergeMoves`).
  * A4 `each_alone_is_refuted` — REFUTED: "near multiples that each keep a row within its tolerance
    keep it there together": 9.9e-8 three times is 2.97e-7.
  * B1 `the_reduced_cost_of_a_near_multiple`: `d_k = (c_k − λ·c_j) + λ·d_j − Σ r_i·y_i`. (`rc_identity` of
    DuplicateColumnsMerge.lean is the same on the sums; here with the residuals.)
  * B2 `the_exchange_moves_a_reduced_cost`, B3 `the_exchange_zeroes_the_fixed_column`, B4
    `the_exchange_leaves_the_others`: duals moved by `d_k·ρ`, with ρ worth 1 over the fixed column and 0
    over a column without a reduced cost. B5 `the_twin_leans_on_its_bound`: the twin's reduced cost,
    0 before, then has the sign of its lower bound where the fixed column was at its lower
    bound with a negative one (λ > 0) or at its upper bound with a positive one (λ < 0), as long as
    `Σ r_i·ρ_i < 1`. These are `Presolve.exchangedDuals(ofStep:y:)`.
  * B6 `a_dearer_multiple_can_have_a_reduced_cost_below_zero` — REFUTED: "the dearer of the two at its
    lower bound has a reduced cost that is not negative": the numbers of the finding, −9.0e-3.
  * C1 `a_sum_in_any_order`, C2 `no_partial_sum_is_larger`: a sum whose additions are each rounded by at
    most `h` is off by at most as many times `h` as there are additions, and no partial sum is
    larger than the sum of the sizes: `costSumRounding`, whatever the order.
  * C3 `a_meant_zero_is_caught`: the cost that is left of one that is meant to be 0 is no more than the
    roundings of its terms, of its sum and of the updates together; C4
    `a_kept_cost_has_the_meant_sign`: a cost that is left with more than that has the sign of the one
    that was meant. These are `costDataRounding(column:)` and `dropRoundedCost(column:)`.
  * C5 `the_doubles_can_fall_where_the_decimals_do_not` — REFUTED: "a cost that exact arithmetic on the
    problem's doubles leaves below 0 is a cost that was meant to be below 0": 0.3 − 0.1 − 0.2.

  What is NOT claimed: anything about doubles, their sums or their products: that the numbers the
  code adds up are bounds of the roundings they stand for is the documentation of `costTermRounding`
  and `costSumRounding`, not a theorem; that a ρ as in B exists or that the code finds it (it checks
  what it found on the problem as given); that the other reduced costs keep their signs where a
  column without a reduced cost is not among those ρ is 0 over (the code checks that too); that the
  point stays optimal after the exchange (it does not move, and the twin has a reduced cost beside
  its value: `|d_k/λ|` times its distance from its bound is what the two objectives are then
  apart); anything about a near multiple that is merged, whose sign the postsolve does not put
  right; that the Swift code meets the hypotheses.

  Written by the repair pass without a compiler and compiled by the session with Lean 4.36.0
  without a warning or an error; the paragraph "What of it is in the package" is the session's,
  and nothing below this header was changed.  Core Lean only (no Mathlib).
  Check with:  lean NearTwins.lean
-/

namespace NearTwins

/-! ## Sums (copied from CutSearch.lean) -/

/-- `sumN n f` is `f 0 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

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

theorem sumN_sub (n : Nat) (f g : Fin n → Rat) :
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  have h := sumN_add n f (fun j => (-1) * g j)
  have e : (fun j => f j + (-1) * g j) = (fun j => f j - g j) := by funext j; grind
  rw [e] at h; rw [h, sumN_mul]; grind

/-! ## A. The account of a row -/

/-- **A1.** Moves that are each between `−down` and `up` are together between the sums of those: two
numbers per row are the account, and moves in opposite directions are not added up. -/
theorem the_account_bounds_the_row : ∀ (n : Nat) (move up down : Fin n → Rat),
    (∀ i, -(down i) ≤ move i ∧ move i ≤ up i) →
    -(sumN n down) ≤ sumN n move ∧ sumN n move ≤ sumN n up := by
  intro n
  induction n with
  | zero =>
    intro move up down _
    refine ⟨?_, ?_⟩
    · show -(0 : Rat) ≤ 0
      grind
    · show (0 : Rat) ≤ 0
      grind
  | succ n ih =>
    intro move up down h
    simp only [sumN]
    have h1 := ih (fun i => move i.castSucc) (fun i => up i.castSucc) (fun i => down i.castSucc)
      (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    refine ⟨?_, ?_⟩ <;> grind

/-- **A2.** So a row whose two sums stay within `t` is moved by no more than `t`, either way. -/
theorem within_the_tolerance (n : Nat) (move up down : Fin n → Rat) (t : Rat)
    (h : ∀ i, -(down i) ≤ move i ∧ move i ≤ up i) (hu : sumN n up ≤ t) (hd : sumN n down ≤ t) :
    -t ≤ sumN n move ∧ sumN n move ≤ t := by
  have h1 := the_account_bounds_the_row n move up down h
  refine ⟨?_, ?_⟩ <;> grind

/-- **A3.** A merged near multiple with the value `x` leaves its row off by `−r·x`. With `x` between
`−below` and `above` that is between `−r·above` and `r·below` for `r ≥ 0`. -/
theorem a_merged_column_moves_the_row (r x above below : Rat) (hr : 0 ≤ r) (h1 : -below ≤ x)
    (h2 : x ≤ above) : -(r * above) ≤ -(r * x) ∧ -(r * x) ≤ r * below := by
  have h3 := Rat.mul_nonneg hr (show 0 ≤ above - x by grind)
  have h4 := Rat.mul_nonneg hr (show 0 ≤ x + below by grind)
  refine ⟨?_, ?_⟩ <;> grind

/-- **A3**, for `r ≤ 0`: the two change places. -/
theorem a_merged_column_moves_the_row_neg (r x above below : Rat) (hr : r ≤ 0) (h1 : -below ≤ x)
    (h2 : x ≤ above) : -(-r * below) ≤ -(r * x) ∧ -(r * x) ≤ -r * above := by
  have h3 := Rat.mul_nonneg (show 0 ≤ -r by grind) (show 0 ≤ above - x by grind)
  have h4 := Rat.mul_nonneg (show 0 ≤ -r by grind) (show 0 ≤ x + below by grind)
  refine ⟨?_, ?_⟩ <;> grind

/-- **A4, refuted: "near multiples that each keep a row within its tolerance keep it there
together".** The model of the review: residual 9e-11, range 1100, tolerance 1e-7, three columns. -/
theorem each_alone_is_refuted :
    let move : Rat := 9 / 10 ^ 11 * 1100
    let t : Rat := 1 / 10 ^ 7
    move ≤ t ∧ t < move + move + move ∧ move + move + move = 297 / 10 ^ 9 := by
  decide +kernel

/-! ## B. The reduced cost of a near multiple -/

variable {m : Nat}

/-- The reduced cost of a column `a` with the cost `c` under the duals `y`. -/
def reducedCost (c : Rat) (a y : Fin m → Rat) : Rat := c - sumN m (fun i => a i * y i)

/-- **B1.** The reduced cost of `a_k = λ·a_j + r`: the advantage in cost, λ times the twin's reduced
cost, and the duals times the residuals. A bound of the presolve on the first two says nothing of
the third. -/
theorem the_reduced_cost_of_a_near_multiple (cj ck lam : Rat) (aj ak r y : Fin m → Rat)
    (h : ∀ i, ak i = lam * aj i + r i) :
    reducedCost ck ak y =
      (ck - lam * cj) + lam * reducedCost cj aj y - sumN m (fun i => r i * y i) := by
  have e : (fun i => ak i * y i) = (fun i => lam * (aj i * y i) + r i * y i) := by
    funext i; rw [h i]; grind
  have s : sumN m (fun i => ak i * y i) =
      lam * sumN m (fun i => aj i * y i) + sumN m (fun i => r i * y i) := by
    rw [e, sumN_add, sumN_mul]
  show ck - sumN m (fun i => ak i * y i) =
    (ck - lam * cj) + lam * (cj - sumN m (fun i => aj i * y i)) - sumN m (fun i => r i * y i)
  rw [s]; grind

/-- **B2.** Duals moved by `d·ρ` move the reduced cost of a column by `−d` times what ρ is worth over
it. -/
theorem the_exchange_moves_a_reduced_cost (c d : Rat) (a y rho : Fin m → Rat) :
    reducedCost c a (fun i => y i + d * rho i) =
      reducedCost c a y - d * sumN m (fun i => a i * rho i) := by
  have e : (fun i => a i * (y i + d * rho i)) = (fun i => a i * y i + d * (a i * rho i)) := by
    funext i; grind
  have s : sumN m (fun i => a i * (y i + d * rho i)) =
      sumN m (fun i => a i * y i) + d * sumN m (fun i => a i * rho i) := by
    rw [e, sumN_add, sumN_mul]
  show c - sumN m (fun i => a i * (y i + d * rho i)) =
    (c - sumN m (fun i => a i * y i)) - d * sumN m (fun i => a i * rho i)
  rw [s]; grind

/-- **B3.** With ρ worth 1 over the fixed column and `d` its reduced cost, that reduced cost becomes
0. -/
theorem the_exchange_zeroes_the_fixed_column (c : Rat) (a y rho : Fin m → Rat)
    (h : sumN m (fun i => a i * rho i) = 1) :
    reducedCost c a (fun i => y i + reducedCost c a y * rho i) = 0 := by
  have e := the_exchange_moves_a_reduced_cost c (reducedCost c a y) a y rho
  rw [e, h]; grind

/-- **B4.** A column over which ρ is worth 0 keeps its reduced cost. -/
theorem the_exchange_leaves_the_others (c d : Rat) (a y rho : Fin m → Rat)
    (h : sumN m (fun i => a i * rho i) = 0) :
    reducedCost c a (fun i => y i + d * rho i) = reducedCost c a y := by
  have e := the_exchange_moves_a_reduced_cost c d a y rho
  rw [e, h]; grind

/-- What `λ·d = −(d_k·s)` with `s > 0` says of the sign of `d`. -/
theorem the_sign_of_the_twin (lam d dk s : Rat) (h : lam * d = -(dk * s)) (hs : 0 < s) :
    (0 < lam → dk < 0 → 0 < d) ∧ (lam < 0 → 0 < dk → 0 < d) := by
  refine ⟨?_, ?_⟩
  · intro hl hd
    have h1 := Rat.mul_pos (show 0 < -dk by grind) hs
    by_cases h0 : 0 < d
    · exact h0
    · have h2 := Rat.mul_nonneg (Rat.le_of_lt hl) (show 0 ≤ -d by grind)
      exfalso
      grind
  · intro hl hd
    have h1 := Rat.mul_pos hd hs
    by_cases h0 : 0 < d
    · exact h0
    · have h2 := Rat.mul_nonneg (show 0 ≤ -lam by grind) (show 0 ≤ -d by grind)
      exfalso
      grind

/-- **B5.** The twin, whose reduced cost was 0, after the exchange: λ times its reduced cost is
`−d_k·(1 − Σ r_i·ρ_i)`, so where the residuals are worth less than 1 under ρ it is positive in both
cases in which rule P8 fixes a column that ends with the wrong sign: at its lower bound (λ > 0,
`d_k < 0`) and at its upper bound (λ < 0, `d_k > 0`). -/
theorem the_twin_leans_on_its_bound (cj lam dk : Rat) (aj ak r y rho : Fin m → Rat)
    (h : ∀ i, ak i = lam * aj i + r i) (hk : sumN m (fun i => ak i * rho i) = 1)
    (hr : sumN m (fun i => r i * rho i) < 1) (hj : reducedCost cj aj y = 0) :
    lam * reducedCost cj aj (fun i => y i + dk * rho i) =
        -(dk * (1 - sumN m (fun i => r i * rho i))) ∧
      (0 < lam → dk < 0 → 0 < reducedCost cj aj (fun i => y i + dk * rho i)) ∧
      (lam < 0 → 0 < dk → 0 < reducedCost cj aj (fun i => y i + dk * rho i)) := by
  have e := the_exchange_moves_a_reduced_cost cj dk aj y rho
  have e2 : (fun i => ak i * rho i) = (fun i => lam * (aj i * rho i) + r i * rho i) := by
    funext i; rw [h i]; grind
  have s : sumN m (fun i => ak i * rho i) =
      lam * sumN m (fun i => aj i * rho i) + sumN m (fun i => r i * rho i) := by
    rw [e2, sumN_add, sumN_mul]
  have p : lam * sumN m (fun i => aj i * rho i) = 1 - sumN m (fun i => r i * rho i) := by grind
  have q : lam * reducedCost cj aj (fun i => y i + dk * rho i) =
      -(dk * (1 - sumN m (fun i => r i * rho i))) := by
    rw [e, hj, ← p]; grind
  exact ⟨q, the_sign_of_the_twin lam _ dk _ q (by grind)⟩

/-- **B6, refuted: "the dearer of the two, at its lower bound, has a reduced cost that is not
negative".** The model of the review: `a_j = (1, 1)`, `a_k = (1, 1 + 9e-11)`, costs 1 and 1 + 1e-9, duals
−1e8 and 1e8 + 1. The twin's reduced cost is 0 and the column's is below −8e-3. -/
theorem a_dearer_multiple_can_have_a_reduced_cost_below_zero :
    let r : Rat := 9 / 10 ^ 11
    let y1 : Rat := -(10 ^ 8)
    let y2 : Rat := 10 ^ 8 + 1
    1 - (y1 + y2) = 0 ∧ 0 < (1 + 1 / 10 ^ 9 : Rat) - 1 ∧
      (1 + 1 / 10 ^ 9 : Rat) - (y1 + (1 + r) * y2) < -(8 / 10 ^ 3) := by
  decide +kernel

/-! ## C. A cost that is meant to be 0 -/

/-- The sum `t 0 + … + t n`, each addition off by `e`. -/
def rounded (t e : Nat → Rat) : Nat → Rat
  | 0 => t 0
  | n + 1 => rounded t e n + t (n + 1) + e (n + 1)

/-- The sum `t 0 + … + t n`. -/
def whole (t : Nat → Rat) : Nat → Rat
  | 0 => t 0
  | n + 1 => whole t n + t (n + 1)

/-- `n` times `h`. -/
def times : Nat → Rat → Rat
  | 0, _ => 0
  | n + 1, h => times n h + h

/-- **C1.** A sum of `n + 1` terms, taken in whatever order, whose `n` additions are each rounded by
at most `h` is within `n` times `h` of the exact one. -/
theorem a_sum_in_any_order (t e : Nat → Rat) (h : Rat) (he : ∀ k, -h ≤ e k ∧ e k ≤ h) :
    ∀ n : Nat, -(times n h) ≤ rounded t e n - whole t n ∧ rounded t e n - whole t n ≤ times n h := by
  intro n
  induction n with
  | zero =>
    simp only [rounded, whole, times]
    refine ⟨?_, ?_⟩ <;> grind
  | succ n ih =>
    have h1 := he (n + 1)
    simp only [rounded, whole, times]
    refine ⟨?_, ?_⟩ <;> grind

/-- **C2.** No partial sum is larger than the sum of the sizes so far, and that one only grows: half
a unit in the last place of the sum of all sizes is no less than that of any partial sum. -/
theorem no_partial_sum_is_larger (t s : Nat → Rat) (hs : ∀ k, -(s k) ≤ t k ∧ t k ≤ s k) :
    ∀ n : Nat, (-(whole s n) ≤ whole t n ∧ whole t n ≤ whole s n) ∧ whole s n ≤ whole s (n + 1) := by
  intro n
  induction n with
  | zero =>
    have h0 := hs 0
    have h1 := hs (0 + 1)
    simp only [whole]
    refine ⟨⟨?_, ?_⟩, ?_⟩ <;> grind
  | succ n ih =>
    have h1 := hs (n + 1)
    have h2 := hs (n + 1 + 1)
    simp only [whole] at ih ⊢
    refine ⟨⟨?_, ?_⟩, ?_⟩ <;> grind

/-- **C3.** A cost `c` that is meant to be paid back in full: it is the sum of the terms that were
meant, off by at most `sum`; the terms that the numbers of the problem give are each off the meant
ones by at most `size i`; and what the updates leave is off `c` less those terms by at most `error`.
Then what is left is no more than the three together. -/
theorem a_meant_zero_is_caught (n : Nat) (meant term size : Fin n → Rat) (c left sum error : Rat)
    (hc : -sum ≤ c - sumN n meant ∧ c - sumN n meant ≤ sum)
    (ht : ∀ i, -(size i) ≤ term i - meant i ∧ term i - meant i ≤ size i)
    (he : -error ≤ left - (c - sumN n term) ∧ left - (c - sumN n term) ≤ error) :
    -(sumN n size + sum + error) ≤ left ∧ left ≤ sumN n size + sum + error := by
  have h1 := the_account_bounds_the_row n (fun i => term i - meant i) size size ht
  rw [sumN_sub n term meant] at h1
  refine ⟨?_, ?_⟩ <;> grind

/-- **C4.** A cost that is left with more than what is known of its distance from the one that was
meant has that one's sign: a column that is recorded for it improves by it. -/
theorem a_kept_cost_has_the_meant_sign (left meant known : Rat)
    (h : -known ≤ left - meant ∧ left - meant ≤ known) :
    (known < left → 0 < meant) ∧ (left < -known → meant < 0) := by
  refine ⟨?_, ?_⟩
  · intro h1; grind
  · intro h1; grind

/-- **C5, refuted: "a cost that exact arithmetic on the problem's doubles leaves below 0 was meant to
be below 0".** The decimals 0.3 − 0.1 − 0.2 are 0; the doubles next to them leave −2⁻⁵⁵. -/
theorem the_doubles_can_fall_where_the_decimals_do_not :
    let c : Rat := 5404319552844595 / 2 ^ 54
    let t1 : Rat := 3602879701896397 / 2 ^ 55
    let t2 : Rat := 3602879701896397 / 2 ^ 54
    (3 : Rat) / 10 - 1 / 10 - 2 / 10 = 0 ∧ c - t1 - t2 = -(1 / 2 ^ 55) := by
  decide +kernel

end NearTwins

#print axioms NearTwins.the_account_bounds_the_row
#print axioms NearTwins.within_the_tolerance
#print axioms NearTwins.a_merged_column_moves_the_row
#print axioms NearTwins.a_merged_column_moves_the_row_neg
#print axioms NearTwins.each_alone_is_refuted
#print axioms NearTwins.the_reduced_cost_of_a_near_multiple
#print axioms NearTwins.the_exchange_moves_a_reduced_cost
#print axioms NearTwins.the_exchange_zeroes_the_fixed_column
#print axioms NearTwins.the_exchange_leaves_the_others
#print axioms NearTwins.the_sign_of_the_twin
#print axioms NearTwins.the_twin_leans_on_its_bound
#print axioms NearTwins.a_dearer_multiple_can_have_a_reduced_cost_below_zero
#print axioms NearTwins.a_sum_in_any_order
#print axioms NearTwins.no_partial_sum_is_larger
#print axioms NearTwins.a_meant_zero_is_caught
#print axioms NearTwins.a_kept_cost_has_the_meant_sign
#print axioms NearTwins.the_doubles_can_fall_where_the_decimals_do_not
