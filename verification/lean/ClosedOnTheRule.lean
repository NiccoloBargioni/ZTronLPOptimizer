/-
  ClosedOnTheRule.lean: where a point can be that the rule for incumbents takes and that is better than the answer of a search
  (SPECIFICATION-v0.2.md §13.17, item 75; `RuleReading`, `AdmittedPoints`, `TreeSearch.offerFromInside`), and which of those points
  `.optimal` speaks of (`RootEnds`; items 92 and 100). Repair of the findings
  `anOptimalAnswerIsNoWorseThanAPointItsOwnRuleAdmits` and `oneModelHasOneOptimumWhicheverEngineSolvesItsNodes`.

  The rule takes a point that misses a side by a little. The node engines and the root presolve close a part of the model by the
  sides as they are written: as empty, or by a bound.

  T1  `a_better_point_lies_in_a_part_closed_by_its_bound`: the closed parts cover the points within the sides as the rule reads
      them. Where a part that was called empty is empty there too, or has been searched there with nothing found below the
      cutoff, a point of the rule below the cutoff lies in a part that was closed by its bound, and is below the cutoff by no
      more than the moved sides are worth to that bound. That the rule's points are the points within the moved sides is
      `accepted_iff_in_the_widened` of WiderRule.lean; that a certificate which holds with the sides moved out shows a part
      empty is `moved_certificate_proves`, and what moved sides take from the value of a vector of multipliers is
      `moved_certificate_value`, both of SideRounding.lean.
  T2  `a_miss_in_finer_units`: with every bound and every side k times as large the points are k times as large, and a point there
      that misses a side by k·δ is one here that misses it by δ.
  T3  `from_inside_is_admitted`, `the_first_share_leaves_room`: a point that misses sides moved by the share s of what the rule
      allows by at most δ is one that the rule takes, where s·r + δ ≤ r; with s = 0.95 and an engine's tolerance worth 1/128 of r
      it is.
  T4  `no_point_beyond_the_ends`: the ends that a run of rule M1 over the rows gets, from the bounds, in any order and however
      long, each no further in than its row leaves it: every point of the problem as written lies within all of them. So a line
      that is drawn beyond the ends leaves out no point that the problem has as written. And where two ends of a column cross
      there is no such point (`ends_that_cross_show_no_point`), so what the package's run does with a column whose ends cross
      changes nothing for a problem that has one: the two meet where they cross by at most 1e-9, and a row reads the column 1e-6
      beyond both where they cross by more.
  T5  `nothing_better_within_the_line`: T1 with the line. Where every part that was called empty has no point of the rule within
      the line, or has been searched there with nothing found below the cutoff, a point of the rule within the line that is below
      the cutoff lies in a part that was closed by its bound, with the same worth as in T1. Nothing is said of a point of the rule
      beyond the line.
  T6  `how_far_beyond_the_end_of_a_row`: a point that misses a row by p, and in whose other terms bounds missed are worth m, lies
      at most (p + m)/a beyond the end that the row leaves a column with the entry a. With p = 1e-7 and a = 1e-4 that is 1e-3.
  REFUTED
  R1  "a part that is empty as written is empty for the rule": min 10·x₀ + x₁ with x₀ + x₁ ≥ 1 + 5e-8, 0 ≤ x₁ ≤ 1 and
      x₀ ∈ {0, 1}. As written the part x₀ = 0 has no point and the part x₀ = 1 none below 10; (0, 1) misses the row by 5e-8, half
      of what the rule allows, and is worth 1 (`closed_as_written_is_not_enough`).
  R2  "a point of the rule that is better than the optimum as written shows a flaw of the answer": min 1e5·s with s ≥ 0 has the
      optimum 0, and s = −1e-7 is a point of the rule worth −0.01 (`what_a_side_is_worth_is_no_flaw`). The package does not go
      after such points.
  R3  "a point of the rule lies near the ends": 3000·x₄ − x₂/10⁴ = −12000.000399 with x₄ ≥ −4 leaves x₂ ≥ 3.99; x₂ = 3.98 with an x₄
      3.4e-10 below its bound meets the row exactly, and lies 0.01 beyond the end (`an_admitted_point_can_lie_far_beyond`).
  R4  "a point within the line is one of the problem as written": x₀/20 + x₁ ≤ 1/20 − 2e-8 with x₁ ≥ 0 leaves x₀ ≤ 1 − 4e-7; (1, 0) lies
      4e-7 beyond that end and misses the row by 2e-8, a fifth of what the rule allows
      (`a_point_within_the_line_can_be_none_as_written`).

  Where the claims stop: exact arithmetic over Rat; nothing about doubles, and what the rule allows for rounding is not in the
  sides moved out; that an end is rounded outward is a hypothesis of T4; bounds that are infinite are not in T4 (a row with one such
  term gives an end to that term alone); nothing about where the line should be drawn, 1e-6 is chosen from measurements; nothing
  about the ends of the other columns behind a column whose ends cross; that the closed parts cover the model is a hypothesis: it
  holds for the parts of a tree that branches on whole numbers, and the package asks nothing of what is closed without a
  certificate, by crossed bounds, by the propagation of an option or by an engine that shows none; nothing about an engine's
  tolerance, which T3 takes as given; not that the Swift code meets the hypotheses.
  Self-contained, core Lean only, no imports. `sumN`, `dot`, `sumN_mul`, `sumN_le` copied from SideRounding.lean,
  `le_of_mul_le_mul_pos` and `le_of_mul_le_mul_neg` from DuplicateColumns.lean, `mul_le_mul_of_nonneg` and `mul_le_mul_of_nonpos`
  from CoefficientTightening.lean, `fin_cases_last`, `ite_pos`, `ite_neg` and `sumN_le_slack` from
  FractionalFixing.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean ClosedOnTheRule.lean
-/

namespace ClosedOnTheRule

/-! # Copied -/

variable {n : Nat}

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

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

theorem le_of_mul_le_mul_pos {d a b : Rat} (hd : 0 < d) (h : d * a ≤ d * b) : a ≤ b := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos hd (show 0 < a - b by grind)
  grind

theorem le_of_mul_le_mul_neg {d a b : Rat} (hd : d < 0) (h : d * a ≤ d * b) : b ≤ a := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos (show 0 < -d by grind) (show 0 < b - a by grind)
  grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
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

/-- Every `j : Fin (n+1)` is a `castSucc` or the last index. -/
theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

/-- Local `if` reduction lemmas (core's `if_pos`/`if_neg` are deprecated in this version). -/
theorem ite_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem ite_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬ c) :
    (if c then a else b) = b := by simp [h]

/-- Termwise `≤` keeps the slack of one term. -/
theorem sumN_le_slack : ∀ (n : Nat) (f g : Fin n → Rat) (j : Fin n), (∀ k, f k ≤ g k) →
    sumN n f + (g j - f j) ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g j _; exact j.elim0
  | succ n ih =>
    intro f g j h
    simp only [sumN]
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · have h1 := ih (fun i => f i.castSucc) (fun i => g i.castSucc) k (fun i => h i.castSucc)
      have h2 := h (Fin.last n)
      grind
    · have h1 := sumN_le n (fun i => f i.castSucc) (fun i => g i.castSucc)
        (fun i => h i.castSucc)
      grind

/-! # T1. The parts of a search -/

/-- **T1.** `Wide` are the points of the problem with its sides moved out as far as the rule reads them, `inPart p` the points
of part p, `worth p` what the moved sides take from the bound that closed p. -/
theorem a_better_point_lies_in_a_part_closed_by_its_bound {Point Part : Type} (Wide : Point → Prop) (cost : Point → Rat)
    (inPart : Part → Point → Prop) (closed byBound : Part → Prop) (worth : Part → Rat) (cut : Rat)
    (cover : ∀ x, Wide x → ∃ p, closed p ∧ inPart p x)
    (shown : ∀ p, closed p → (∀ x, Wide x → ¬ inPart p x) ∨ (∀ x, Wide x → inPart p x → cut ≤ cost x) ∨
      (byBound p ∧ ∀ x, Wide x → inPart p x → cut - worth p ≤ cost x)) :
    ∀ x, Wide x → cost x < cut → ∃ p, byBound p ∧ inPart p x ∧ cut - worth p ≤ cost x := by
  intro x hx hlt
  obtain ⟨p, hp, hin⟩ := cover x hx
  cases shown p hp with
  | inl h => exact absurd hin (h x hx)
  | inr h =>
    cases h with
    | inl h =>
      have := h x hx hin
      grind
    | inr h => exact ⟨p, h.1, hin, h.2 x hx hin⟩

/-! # T2, T3. The leaf in finer units, from inside -/

/-- A row at a point `k` times as large. -/
theorem dot_finer (a x : Fin n → Rat) (k : Rat) : dot a (fun j => k * x j) = k * dot a x := by
  unfold dot
  rw [← sumN_mul]
  congr 1
  funext j
  grind

/-- **T2.** A point of the LP with its sides `k` times as large that misses one by `k·δ`: a `k`-th of it misses the side as it
is by `δ`. -/
theorem a_miss_in_finer_units (a x : Fin n → Rat) (k l δ : Rat) (hk : 0 < k)
    (h : k * l - k * δ ≤ dot a (fun j => k * x j)) : l - δ ≤ dot a x := by
  rw [dot_finer] at h
  exact le_of_mul_le_mul_pos hk (by grind)

/-- **T3.** `r` is what the rule allows at the side `l`, `s` the share of it that the side is moved by, `δ` what the engine misses
the moved side by. -/
theorem from_inside_is_admitted (l r s δ v : Rat) (room : s * r + δ ≤ r) (h : l - s * r - δ ≤ v) : l - r ≤ v := by
  grind

/-- **T3**, the numbers of `BranchAndBoundConstants.insideShares` and `insideUnits`, in units of `r`. -/
theorem the_first_share_leaves_room : (95 / 100 : Rat) * 1 + 1 / 128 ≤ 1 := by decide +kernel

/-! # T4. The ends at the root -/

/-- The least value of the term `a·x` where `lo ≤ x ≤ hi`. -/
def least (a lo hi : Rat) : Rat := if 0 < a then a * lo else a * hi

theorem least_le {a lo hi x : Rat} (h1 : lo ≤ x) (h2 : x ≤ hi) : least a lo hi ≤ a * x := by
  unfold least
  split
  · exact mul_le_mul_of_nonneg (by grind) h1
  · exact mul_le_mul_of_nonpos (by grind) h2

/-- What a row `a·x ≤ r` leaves the term of column `j`: the side less the least values of all the others. -/
def leftFor (a lo hi : Fin n → Rat) (r : Rat) (j : Fin n) : Rat :=
  r - (sumN n (fun k => least (a k) (lo k) (hi k)) - least (a j) (lo j) (hi j))

theorem the_term_is_at_most (a lo hi x : Fin n → Rat) (r : Rat) (j : Fin n) (row : dot a x ≤ r)
    (inside : ∀ k, lo k ≤ x k ∧ x k ≤ hi k) : a j * x j ≤ leftFor a lo hi r j := by
  have h : sumN n (fun k => least (a k) (lo k) (hi k)) + (a j * x j - least (a j) (lo j) (hi j)) ≤
      sumN n (fun k => a k * x k) :=
    sumN_le_slack n (fun k => least (a k) (lo k) (hi k)) (fun k => a k * x k) j
      (fun k => least_le (inside k).1 (inside k).2)
  unfold dot at row
  unfold leftFor
  grind

/-- The ends that a run over the rows can reach from the bounds `l`, `u`. `Row a r` is the row `a·x ≤ r`; one with a lower side is
here with its signs changed. `e` is the new end, no further in than the row leaves it: that is what rounding it outward
gives. -/
inductive Reached (Row : (Fin n → Rat) → Rat → Prop) (l u : Fin n → Rat) : (Fin n → Rat) → (Fin n → Rat) → Prop where
  | start : Reached Row l u l u
  | upper (lo hi a : Fin n → Rat) (r : Rat) (j : Fin n) (e : Rat) :
      Reached Row l u lo hi → Row a r → 0 < a j → leftFor a lo hi r j ≤ a j * e →
      Reached Row l u lo (fun k => if k = j then e else hi k)
  | lower (lo hi a : Fin n → Rat) (r : Rat) (j : Fin n) (e : Rat) :
      Reached Row l u lo hi → Row a r → a j < 0 → leftFor a lo hi r j ≤ a j * e →
      Reached Row l u (fun k => if k = j then e else lo k) hi

/-- **T4.** Every point of the problem as written lies within the ends that a run reaches. -/
theorem no_point_beyond_the_ends (Row : (Fin n → Rat) → Rat → Prop) (l u lo hi x : Fin n → Rat)
    (rows : ∀ a r, Row a r → dot a x ≤ r) (bounds : ∀ k, l k ≤ x k ∧ x k ≤ u k) (run : Reached Row l u lo hi) :
    ∀ k, lo k ≤ x k ∧ x k ≤ hi k := by
  induction run with
  | start => exact bounds
  | upper lo hi a r j e _ row pos leaves ih =>
    intro k
    have h := the_term_is_at_most a lo hi x r j (rows a r row) ih
    have hj : x j ≤ e := le_of_mul_le_mul_pos pos (by grind)
    refine ⟨(ih k).1, ?_⟩
    show x k ≤ if k = j then e else hi k
    by_cases hk : k = j
    · rw [ite_pos hk, hk]; exact hj
    · rw [ite_neg hk]; exact (ih k).2
  | lower lo hi a r j e _ row neg leaves ih =>
    intro k
    have h := the_term_is_at_most a lo hi x r j (rows a r row) ih
    have hj : e ≤ x j := le_of_mul_le_mul_neg neg (by grind)
    refine ⟨?_, (ih k).2⟩
    show (if k = j then e else lo k) ≤ x k
    by_cases hk : k = j
    · rw [ite_pos hk, hk]; exact hj
    · rw [ite_neg hk]; exact (ih k).1

/-- **T4**, the other way round: where two ends of a column cross, the problem has no point as written. -/
theorem ends_that_cross_show_no_point (Row : (Fin n → Rat) → Rat → Prop) (l u lo hi : Fin n → Rat)
    (run : Reached Row l u lo hi) (k : Fin n) (cross : hi k < lo k) :
    ¬ ∃ x : Fin n → Rat, (∀ a r, Row a r → dot a x ≤ r) ∧ ∀ k, l k ≤ x k ∧ x k ≤ u k := by
  intro ⟨x, rows, bounds⟩
  have h := no_point_beyond_the_ends Row l u lo hi x rows bounds run k
  grind

/-! # T5, T6. The line -/

/-- **T5.** `Rule` are the points that the rule takes, `Line` those that lie within the line. -/
theorem nothing_better_within_the_line {Point Part : Type} (Rule Line : Point → Prop) (cost : Point → Rat)
    (inPart : Part → Point → Prop) (closed byBound : Part → Prop) (worth : Part → Rat) (cut : Rat)
    (cover : ∀ x, Rule x → ∃ p, closed p ∧ inPart p x)
    (shown : ∀ p, closed p → (∀ x, Rule x → Line x → ¬ inPart p x) ∨
      (∀ x, Rule x → Line x → inPart p x → cut ≤ cost x) ∨
      (byBound p ∧ ∀ x, Rule x → inPart p x → cut - worth p ≤ cost x)) :
    ∀ x, Rule x → Line x → cost x < cut → ∃ p, byBound p ∧ inPart p x ∧ cut - worth p ≤ cost x := by
  intro x hr hl hlt
  obtain ⟨p, hp, hin⟩ := cover x hr
  cases shown p hp with
  | inl h => exact absurd hin (h x hr hl)
  | inr h =>
    cases h with
    | inl h =>
      have := h x hr hl hin
      grind
    | inr h => exact ⟨p, h.1, hin, h.2 x hr hin⟩

/-- **T6.** `e` is the end that the row leaves the column with the entry `a`, `rest` the least value of the other terms and
`others` what they are at the point; the row is missed by `p`, and the bounds missed are worth `m` in the other terms. -/
theorem how_far_beyond_the_end_of_a_row (a x e rest others r p m : Rat) (ends : a * e = r - rest)
    (row : a * x + others ≤ r + p) (moved : rest - m ≤ others) : a * (x - e) ≤ p + m := by
  grind

/-! # The refuted claims -/

/-- The points of min 10·x₀ + x₁, x₀ + x₁ ≥ 1 + 5e-8, 0 ≤ x₁ ≤ 1, x₀ ∈ {0, 1}, with the sides of x₁ and of the row moved out
by `t`. -/
def Has (t x₀ x₁ : Rat) : Prop :=
  1 + 1 / 20000000 - t ≤ x₀ + x₁ ∧ 0 - t ≤ x₁ ∧ x₁ ≤ 1 + t ∧ (x₀ = 0 ∨ x₀ = 1)

/-- **R1, refuted: "a part that is empty as written is empty for the rule".** -/
theorem closed_as_written_is_not_enough :
    (∀ x₀ x₁, Has 0 x₀ x₁ → ¬ x₀ = 0) ∧ (∀ x₀ x₁, Has 0 x₀ x₁ → x₀ = 1 → 10 ≤ 10 * x₀ + x₁) ∧
    Has (1 / 10000000) 0 1 ∧ 10 * (0 : Rat) + 1 < 10 := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro x₀ x₁ h h0
    unfold Has at h
    obtain ⟨h1, _, h3, _⟩ := h
    grind
  · intro x₀ x₁ h h1
    unfold Has at h
    obtain ⟨_, h2, _, _⟩ := h
    grind
  · unfold Has
    exact ⟨by decide +kernel, by decide +kernel, by decide +kernel, Or.inl rfl⟩
  · decide +kernel

/-- **R2, refuted: "a point of the rule that is better than the optimum as written shows a flaw of the answer".** min 1e5·s with
s ≥ 0: the rule takes s = −1e-7. -/
theorem what_a_side_is_worth_is_no_flaw :
    (∀ s : Rat, 0 ≤ s → 0 ≤ 100000 * s) ∧ (0 : Rat) - 1 / 10000000 ≤ -(1 / 10000000) ∧
    100000 * (-(1 / 10000000) : Rat) < 0 := by
  refine ⟨?_, by decide +kernel, by decide +kernel⟩
  intro s hs
  exact Rat.mul_nonneg (by decide +kernel) hs

/-- **R3, refuted: "a point of the rule lies near the ends".** The row 3000·x₄ − x₂/10⁴ = −12000.000399, here times 10⁴, with
x₄ ≥ −4. -/
theorem an_admitted_point_can_lie_far_beyond :
    (∀ x₂ x₄ : Rat, 30000000 * x₄ - x₂ = -(120000000 + 399 / 100) → -4 ≤ x₄ → 399 / 100 ≤ x₂) ∧
    30000000 * (-4 - 1 / 3000000000 : Rat) - 398 / 100 = -(120000000 + 399 / 100) ∧
    (-4 : Rat) - 1 / 10000000 ≤ -4 - 1 / 3000000000 ∧ (398 / 100 : Rat) < 399 / 100 - 1 / 1000000 := by
  refine ⟨?_, by decide +kernel, by decide +kernel, by decide +kernel⟩
  intro x₂ x₄ h h4
  grind

/-- **R4, refuted: "a point within the line is one of the problem as written".** x₀/20 + x₁ ≤ 1/20 − 2e-8, here times 20, with
x₁ ≥ 0, and the point (1, 0). -/
theorem a_point_within_the_line_can_be_none_as_written :
    (∀ x₀ x₁ : Rat, x₀ + 20 * x₁ ≤ 1 - 4 / 10000000 → 0 ≤ x₁ → x₀ ≤ 1 - 4 / 10000000) ∧
    (1 : Rat) ≤ (1 - 4 / 10000000) + 1 / 1000000 ∧ ¬ ((1 : Rat) + 20 * 0 ≤ 1 - 4 / 10000000) ∧
    (1 / 20 : Rat) + 0 ≤ (1 / 20 - 2 / 100000000) + 1 / 10000000 := by
  refine ⟨?_, by decide +kernel, by decide +kernel, by decide +kernel⟩
  intro x₀ x₁ h h1
  grind

end ClosedOnTheRule

#print axioms ClosedOnTheRule.a_better_point_lies_in_a_part_closed_by_its_bound
#print axioms ClosedOnTheRule.a_miss_in_finer_units
#print axioms ClosedOnTheRule.from_inside_is_admitted
#print axioms ClosedOnTheRule.the_first_share_leaves_room
#print axioms ClosedOnTheRule.closed_as_written_is_not_enough
#print axioms ClosedOnTheRule.what_a_side_is_worth_is_no_flaw
#print axioms ClosedOnTheRule.no_point_beyond_the_ends
#print axioms ClosedOnTheRule.ends_that_cross_show_no_point
#print axioms ClosedOnTheRule.nothing_better_within_the_line
#print axioms ClosedOnTheRule.how_far_beyond_the_end_of_a_row
#print axioms ClosedOnTheRule.an_admitted_point_can_lie_far_beyond
#print axioms ClosedOnTheRule.a_point_within_the_line_can_be_none_as_written
