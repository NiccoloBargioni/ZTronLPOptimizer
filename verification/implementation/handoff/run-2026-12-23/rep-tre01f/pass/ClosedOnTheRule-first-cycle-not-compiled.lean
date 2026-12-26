/-
  ClosedOnTheRule.lean: where a point can be that the rule for incumbents takes and that is better than the answer of a search
  (SPECIFICATION-v0.2.md §13.17, item 75; `RuleReading`, `AdmittedPoints`, `TreeSearch.offerFromInside`). Repair of the findings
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
  REFUTED
  R1  "a part that is empty as written is empty for the rule": min 10·x₀ + x₁ with x₀ + x₁ ≥ 1 + 5e-8, 0 ≤ x₁ ≤ 1 and
      x₀ ∈ {0, 1}. As written the part x₀ = 0 has no point and the part x₀ = 1 none below 10; (0, 1) misses the row by 5e-8, half
      of what the rule allows, and is worth 1 (`closed_as_written_is_not_enough`).
  R2  "a point of the rule that is better than the optimum as written shows a flaw of the answer": min 1e5·s with s ≥ 0 has the
      optimum 0, and s = −1e-7 is a point of the rule worth −0.01 (`what_a_side_is_worth_is_no_flaw`). The package does not go
      after such points.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles, and what the rule allows for rounding is not in the
  sides moved out; that the closed parts cover the model is a hypothesis: it holds for the parts of a tree that branches on whole
  numbers, and the package asks nothing of what is closed without a certificate, by crossed bounds, by the propagation of an
  option or by an engine that shows none; nothing about an engine's tolerance, which T3 takes as given; not that the Swift code
  meets the hypotheses.
  Self-contained, core Lean only, no imports. `sumN`, `dot`, `sumN_mul` copied from SideRounding.lean, `le_of_mul_le_mul_pos`
  from DuplicateColumns.lean.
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

end ClosedOnTheRule

#print axioms ClosedOnTheRule.a_better_point_lies_in_a_part_closed_by_its_bound
#print axioms ClosedOnTheRule.a_miss_in_finer_units
#print axioms ClosedOnTheRule.from_inside_is_admitted
#print axioms ClosedOnTheRule.the_first_share_leaves_room
#print axioms ClosedOnTheRule.closed_as_written_is_not_enough
#print axioms ClosedOnTheRule.what_a_side_is_worth_is_no_flaw
