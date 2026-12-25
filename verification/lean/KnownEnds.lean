/-
  KnownEnds.lean — what an end that the presolve computed is known to, and which of two numbers the LP engine gets for it
  (repair of the finding `aReducedSearchHasNoValueThatNoPointHas`; SPECIFICATION-v0.2.md §13.17 item 100 (g)).

  The setting.  PlainEnds.lean has the default search: ends written moved outward by the rounding of the run, and handed
  to the engine as the numbers give them.  Its hypothesis is that each of them is within ε of an end that holds; rule M1
  sees to it there by noting no end that is known less well.  Mode `.reduceMILP` (`presolve: .reduce`) notes every end, so
  ε is computed there, end by end (`PlainEnd.known`), and the engine gets
      the end as computed          where (the largest entry of its column) · known ≤ the limit,
      that end moved out by known  elsewhere, and no further than the end the run worked with (`handedOnEnd`).
  (Where the run kept the bound that a column had, since the end computed is better by less than it is known to, the engine
  gets that bound: `PlainEnd.isKept`. It is the end the run worked with, so H1 holds for it as it stands. The end as computed
  is put into the working box first, `placed(column:atUpper:)`, since the two roundings can differ by a unit in the last
  place: that is the p ≤ w of section 2.)
  All of it is in PresolveWorkspace.swift, PresolveRules+MILP.swift and PresolveRules+Doubleton.swift
  (Sources/ZTronLPCore/Model).  Upper ends below; lower ones are their mirror images.

  In the names: T is the end that the numbers of the model give, p the one computed, k what p is known to, g the largest
  entry of the column, t the limit, w the end the run worked with.

  Map: theorem → what it backs.
  * S1 `the_next_end_is_known_to_the_sum`: an end computed from a side known to σ and from ends known to k_i, behind the
       entries b_i, over the entry a, is known to (σ + Σ|b_i|·k_i)/|a|: what `nearDoubt`, `PlainShift.minimumDoubt` and
       `doubletonBounds` add up.
  * H1 `never_outside_the_working_end`: so a side that rule P2 freed stays implied, and PlainEnds.lean's
       `handing_on_changes_no_point` asks for no more.  H2 `never_inside_the_end_as_computed`.
    H3 `a_point_misses_by_no_more_than_the_limit`: a value of the column that the model has is inside the end handed on, or
       is beyond it by so little that no row of the column misses by more than the limit, or the end is the one the run
       worked with, and nothing has changed.
    H4 `one_limit_for_each_column`: a row whose columns are all moved by H3 misses by at most one limit for each of them;
       PlainEnds.lean's `a_box_as_computed_holds_every_point_within_its_rounding` is the sum itself.
    H5 `the_end_as_computed_is_worth_what_it_is_known_to`: |c|·k of the objective, whatever the run had moved the end by.
  * Refuted claims.
    R1 `an_end_as_computed_may_cut_off_the_only_point`: "an end as computed can be handed on whatever it is known to".
       The numbers are those of seed 94423: 0.3749974568684896 for 0.375, known to 5e-5.  The run worked with this very
       number, and section 2 leaves it there (the last case of H3): it is not repaired.
    R2 `the_limit_is_of_no_use_without_the_entry`: "a limit in the units of the column will do": 1e-9 behind an entry of
       10000 is 1e-5 of the row.
    R3 `the_limit_does_not_bound_the_objective`: "an end within the limit is worth nothing in the objective": 1e-9 behind a
       cost of 7e13 is 70000.  The limit is there for the rows.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles: that a side is known to σ is a hypothesis (the
  package takes four units in the last place of the terms whose numbers were rounded to doubles, and what the run
  rounded), and so is that the working end is where the run left it; H3 says nothing for an end that is known less well
  than the limit and is handed on as the run worked with it, which can be inside the model's by as much as before; nothing
  about how large the limit has to be, which is measured; nothing about an LP engine or its tolerance; nothing about
  integer columns; not that the Swift code meets the hypotheses.

  Self-contained; core Lean only, no imports.  Section 0 is copied from PlainEnds.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean KnownEnds.lean
-/

namespace KnownEnds

/-! # 0. Sums and sizes (copied from PlainEnds.lean) -/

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

theorem dot_sub_terms {n : Nat} (a x b : Fin n → Rat) :
    sumN n (fun j => a j * (x j - b j)) = dot a x - dot a b := by
  have e : (fun j => a j * (x j - b j)) = (fun j => a j * x j + -(a j * b j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_neg]
  unfold dot; grind

theorem abs_le_iff {u c : Rat} : u.abs ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs; split <;> grind

theorem abs_nonneg' (u : Rat) : 0 ≤ u.abs := by unfold Rat.abs; split <;> grind

theorem abs_of_nonneg' {u : Rat} (h : 0 ≤ u) : u.abs = u := by unfold Rat.abs; split <;> grind

theorem abs_of_nonpos' {u : Rat} (h : u ≤ 0) : u.abs = -u := by unfold Rat.abs; split <;> grind

theorem abs_mul' (u v : Rat) : (u * v).abs = u.abs * v.abs := by
  rcases Rat.le_total (a := 0) (b := u) with hu | hu <;>
    rcases Rat.le_total (a := 0) (b := v) with hv | hv
  · rw [abs_of_nonneg' hu, abs_of_nonneg' hv, abs_of_nonneg' (Rat.mul_nonneg hu hv)]
  · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
    rw [abs_of_nonneg' hu, abs_of_nonpos' hv, abs_of_nonpos' (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
    rw [abs_of_nonpos' hu, abs_of_nonneg' hv, abs_of_nonpos' (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
    rw [abs_of_nonpos' hu, abs_of_nonpos' hv, abs_of_nonneg' (by grind)]; grind

theorem le_div_of_pos {a x y : Rat} (ha : 0 < a) (h : a * x ≤ y) : x ≤ y / a := by
  have e : a * (y / a) = y := by grind
  exact Rat.le_of_mul_le_mul_left (show a * x ≤ a * (y / a) by grind) ha

theorem a_row_moves_by_at_most {n : Nat} (a x y e : Fin n → Rat) (h : ∀ j, (y j - x j).abs ≤ e j) :
    (dot a y - dot a x).abs ≤ sumN n (fun j => (a j).abs * e j) := by
  have hj : ∀ j, (a j * (y j - x j)).abs ≤ (a j).abs * e j := fun j => by
    rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_left (h j) (abs_nonneg' _)
  have h1 := sumN_le n (fun j => a j * (y j - x j)) _ (fun j => (abs_le_iff.1 (hj j)).2)
  have h2 := sumN_le n (fun j => -((a j).abs * e j)) _ (fun j => (abs_le_iff.1 (hj j)).1)
  rw [dot_sub_terms] at h1 h2
  rw [sumN_neg] at h2
  exact abs_le_iff.2 ⟨h2, h1⟩

theorem abs_pos_of_ne {a : Rat} (ha : a ≠ 0) : 0 < a.abs := by
  unfold Rat.abs; split <;> grind

/-! # 1. What the next end is known to -/

/-- **S1.** The end `(s − Σ b_i·p_i)/a` against the one of the exact numbers, `(S − Σ b_i·T_i)/a`: with the side known to σ and
each end p_i to k_i it is known to `(σ + Σ |b_i|·k_i)/|a|`. -/
theorem the_next_end_is_known_to_the_sum {n : Nat} (b p T k : Fin n → Rat) (s S σ a : Rat) (ha : a ≠ 0)
    (hs : (s - S).abs ≤ σ) (hk : ∀ i, (p i - T i).abs ≤ k i) :
    ((s - dot b p) / a - (S - dot b T) / a).abs ≤ (σ + sumN n (fun i => (b i).abs * k i)) / a.abs := by
  apply le_div_of_pos (abs_pos_of_ne ha)
  rw [← abs_mul']
  have e : a * ((s - dot b p) / a - (S - dot b T) / a) = (s - S) - (dot b p - dot b T) := by grind
  rw [e]
  have h1 := abs_le_iff.1 hs
  have h2 := abs_le_iff.1 (a_row_moves_by_at_most b T p k hk)
  exact abs_le_iff.2 ⟨by grind, by grind⟩

/-! # 2. The end that is handed on -/

/-- The upper end that the engine gets: `p` as computed where `g·k` is within the limit `t`, else `p` moved out by `k`, and no
further than the end `w` that the run worked with. -/
def handedOn (p k g t w : Rat) : Rat :=
  if g * k ≤ t then p else if p + k ≤ w then p + k else w

theorem handedOn_computed {p k g t w : Rat} (h : g * k ≤ t) : handedOn p k g t w = p := by
  unfold handedOn; simp [h]

theorem handedOn_moved {p k g t w : Rat} (h : ¬ g * k ≤ t) (h' : p + k ≤ w) : handedOn p k g t w = p + k := by
  unfold handedOn; simp [h, h']

theorem handedOn_working {p k g t w : Rat} (h : ¬ g * k ≤ t) (h' : ¬ p + k ≤ w) : handedOn p k g t w = w := by
  unfold handedOn; simp [h, h']

/-- **H1.** Never outside the end that the run worked with. -/
theorem never_outside_the_working_end (p k g t w : Rat) (hp : p ≤ w) : handedOn p k g t w ≤ w := by
  by_cases h : g * k ≤ t
  · rw [handedOn_computed h]; exact hp
  · by_cases h' : p + k ≤ w
    · rw [handedOn_moved h h']; exact h'
    · rw [handedOn_working h h']; exact Rat.le_refl

/-- **H2.** Never inside the end as computed. -/
theorem never_inside_the_end_as_computed (p k g t w : Rat) (hp : p ≤ w) (hk : 0 ≤ k) : p ≤ handedOn p k g t w := by
  by_cases h : g * k ≤ t
  · rw [handedOn_computed h]; exact Rat.le_refl
  · by_cases h' : p + k ≤ w
    · rw [handedOn_moved h h']; grind
    · rw [handedOn_working h h']; exact hp

/-- **H3.** A value `x` of the column at a point of the model (`x ≤ T`), a row with the entry `a`, `|a| ≤ g`: `x` is within the end
that is handed on, or beyond it by no more than `t` in the units of the row, or that end is the one the run worked with. -/
theorem a_point_misses_by_no_more_than_the_limit (x T p k g t w a : Rat) (hk : (p - T).abs ≤ k) (hx : x ≤ T)
    (ha : a.abs ≤ g) :
    x ≤ handedOn p k g t w ∨ a.abs * (x - handedOn p k g t w) ≤ t ∨ handedOn p k g t w = w := by
  have h1 := abs_le_iff.1 hk
  have hk0 : 0 ≤ k := Rat.le_trans (abs_nonneg' _) hk
  by_cases h : g * k ≤ t
  · rw [handedOn_computed h]
    rcases Rat.le_total (a := x) (b := p) with hxp | hxp
    · exact Or.inl hxp
    · right; left
      have h2 : x - p ≤ k := by grind
      have h3 := Rat.mul_le_mul_of_nonneg_left h2 (abs_nonneg' a)
      have h4 := Rat.mul_le_mul_of_nonneg_right ha hk0
      exact Rat.le_trans h3 (Rat.le_trans h4 h)
  · by_cases h' : p + k ≤ w
    · rw [handedOn_moved h h']; left; grind
    · rw [handedOn_working h h']; exact Or.inr (Or.inr rfl)

/-- **H4.** A point moved by e_j in column j, each no more than the limit in the units of the row, misses the row by at most one
limit for each column. -/
theorem one_limit_for_each_column {n : Nat} (a x y e : Fin n → Rat) (t : Rat) (h : ∀ j, (y j - x j).abs ≤ e j)
    (ht : ∀ j, (a j).abs * e j ≤ t) : (dot a y - dot a x).abs ≤ sumN n (fun _ => t) :=
  Rat.le_trans (a_row_moves_by_at_most a x y e h) (sumN_le n _ _ ht)

/-- **H5.** What the end as computed is off by in the objective: the cost times what it is known to. -/
theorem the_end_as_computed_is_worth_what_it_is_known_to (c p T k : Rat) (hk : (p - T).abs ≤ k) :
    (c * p - c * T).abs ≤ c.abs * k := by
  rw [show c * p - c * T = c * (p - T) by grind, abs_mul']
  exact Rat.mul_le_mul_of_nonneg_left hk (abs_nonneg' c)

/-! # 3. Refuted claims -/

/-- **R1, refuted: "an end as computed can be handed on whatever it is known to".** Seed 94423: the typed rows leave x₃ the value
3/8, the row computed the upper end 0.3749974568684896 from sides of 2.3e10, and it is known to 5e-5. No value lies between
the two, and the row `15·x₃` misses by 3.8e-5 at the nearest one. -/
theorem an_end_as_computed_may_cut_off_the_only_point :
    let p : Rat := 3749974568684896 / 10 ^ 16
    (p - 3 / 8).abs ≤ 5 / 10 ^ 5 ∧ (¬ ∃ x : Rat, 3 / 8 ≤ x ∧ x ≤ p) ∧ 1 / 10 ^ 7 < 15 * (3 / 8 - p) := by
  refine ⟨by decide +kernel, ?_, by decide +kernel⟩
  intro ⟨x, h1, h2⟩
  have h3 : (3749974568684896 : Rat) / 10 ^ 16 < 3 / 8 := by decide +kernel
  exact absurd (Rat.le_trans h1 h2) (Rat.not_le.2 h3)

/-- **R2, refuted: "a limit in the units of the column will do".** An end known to 1e-9 behind an entry of 10000 moves the row by
1e-5, a hundred tolerances. -/
theorem the_limit_is_of_no_use_without_the_entry :
    ∃ a k : Rat, k ≤ 1 / 10 ^ 9 ∧ 1 / 10 ^ 7 < a.abs * k := by
  refine ⟨10000, 1 / 10 ^ 9, by decide +kernel, by decide +kernel⟩

/-- **R3, refuted: "an end within the limit is worth nothing in the objective".** Known to 1e-9 behind a cost of 7e13 it is worth
70000: the limit is there for the rows, and what is left in the objective is H5. -/
theorem the_limit_does_not_bound_the_objective :
    ∃ c k : Rat, k ≤ 1 / 10 ^ 9 ∧ c.abs * k = 70000 := by
  refine ⟨7 * 10 ^ 13, 1 / 10 ^ 9, by decide +kernel, by decide +kernel⟩

end KnownEnds

#print axioms KnownEnds.the_next_end_is_known_to_the_sum
#print axioms KnownEnds.never_outside_the_working_end
#print axioms KnownEnds.never_inside_the_end_as_computed
#print axioms KnownEnds.a_point_misses_by_no_more_than_the_limit
#print axioms KnownEnds.one_limit_for_each_column
#print axioms KnownEnds.the_end_as_computed_is_worth_what_it_is_known_to
#print axioms KnownEnds.an_end_as_computed_may_cut_off_the_only_point
#print axioms KnownEnds.the_limit_is_of_no_use_without_the_entry
#print axioms KnownEnds.the_limit_does_not_bound_the_objective
