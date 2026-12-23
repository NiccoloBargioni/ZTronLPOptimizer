/-
  Restarts.lean: the exact mathematics behind restarts of the branch-and-bound search
  (SPECIFICATION-v0.2.md §8.11, group TRE-04): a restart keeps the optimum, the chain of
  presolves, the incumbent, removed cut rows, the fixed share. Exact `Rat`, core Lean only
  (no import). It continues NodePropagation.lean, whose names are kept.

  The model. The search minimises `f` over `F` (rows, box, integrality; a predicate on points
  of any type). `G` = global bounds, `c` = the cutoff, `xs` = the incumbent. A presolve step
  from `(F, f)` to `(F', f')` has `e` (`expandPrimal`, from the new points to the old) and `r`
  (`reducePrimal`, from the old to the new). `f'` includes the new problem's constant.

  REFUTED as worded, with the nearest true statement:
  * `e (r x) = x` for every feasible x, and "the same objective" (rows TRE-04.2, R3 (i)):
    `R3_dominated_round_trip_refuted`, `R3_merged_round_trip_refuted`
    → `R3_reduces_round_trip` (feasible and no worse), `R3_section_round_trip` (for sections),
    `R3_expand_then_reduce` (the other order);
  * `r x` is feasible for every feasible x (row TRE-04.4, R3 (ii)):
    `R3_reduced_point_infeasible`, `R3_optimal_point_reduced_infeasible`; and its value as a
    cutoff loses the optimum: `R3_rebased_incumbent_is_a_false_cutoff`;
  * the incumbent lies in `F ∧ G` (R3 (iii)): `R3_incumbent_outside_G`
    → `R3_incumbent_in_G_up_to`, `R3_search_rests_on` (incumbent kept in the original space);
  * `F ∧ G` alone decides the optimum: `R1_restarted_problem_can_be_empty`,
    `R1_restarted_minimum_can_be_worse` → `R1_*` with `(xs, c)` carried;
  * "the share does not fall when bounds only tighten": `R5_share_falls_when_bounds_cross`
    → `R5_share_monotone` (bounds that do not cross);
  * bounds from a cut valid only below a cutoff, or in a subtree, are valid for F:
    `R4_cutoff_cut_is_not_valid`, `R4_local_cut_loses_the_optimum`;
  * an old row read in the new columns is valid: `R6_shifted_row_cuts_the_optimum`,
    `R6_dropped_term_cuts_the_optimum` → `R6_row_carried`.

  Map of the rest: R1 `R1_points_below_kept`, `R1_incumbent_optimal`, `R1_new_point_optimal`,
  `R1_bound`, `R1_step_cutoff`. R2 `R2_same_bounds`, `R2_same_optimum`, `R2_optimal_expands`,
  `R2_infeasible_iff`, `R2_compose`, `R2_compose_below`, `R2_restart_step`, `R2_two_restarts`,
  `R2_chain`, `R2_restart_chain`, `R2_chain_claims`. R4 `R4_removing_cuts`,
  `R4_derived_bound`, `R4_derived_bound_below`, `R4_restart_without_cuts`. R5 `R5_range`,
  `R5_row_count`, `R5_example`, `R5_no_free_column`. R7 `R7_drop_open_nodes`, `R7_bound`,
  `R7_bound_from_nodes`, `R7_through_presolve`.

  NOT proved: floating point (everything is exact); that a given Swift rule is sound (the files
  of the rules do that; soundness is a hypothesis here); that restarts end or pay; anything
  about pseudocosts (a heuristic).

  Compile with the 4.36.0 binary by its full path.
-/

namespace Restarts

/-! # Copied from NodePropagation.lean -/

/-- `B'` lies inside `B`. -/
def Sub {α : Type} (B' B : α → Prop) : Prop := ∀ x, B' x → B x

/-- `b` is a lower bound of `f` on `B`. -/
def IsBound {α : Type} (f : α → Rat) (B : α → Prop) (b : Rat) : Prop := ∀ x, B x → b ≤ f x

/-- Intersection of two sets of points. -/
def Both {α : Type} (A B : α → Prop) : α → Prop := fun x => A x ∧ B x

/-- `T` is valid for `F`: every point of `F` is in `T`. -/
def ValidFor {α : Type} (F T : α → Prop) : Prop := ∀ x, F x → T x

/-- `T` is valid below `c`: every point of `F` with value below `c` is in `T`. -/
def ValidBelow {α : Type} (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) : Prop :=
  ∀ x, F x → f x < c → T x

/-- `T` is valid up to `c`: the same with `f x ≤ c`. -/
def ValidUpTo {α : Type} (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) : Prop :=
  ∀ x, F x → f x ≤ c → T x

/-- `x` minimises `f` over `F`. -/
def IsOptimal {α : Type} (f : α → Rat) (F : α → Prop) (x : α) : Prop := F x ∧ IsBound f F (f x)

/-! # R1. A restart keeps the optimum -/

section R1
variable {α : Type} {f : α → Rat} {F G : α → Prop} {c : Rat}

/-- **R1.** Every point of `F` with value below `c` is in `F ∧ G` (N1a). -/
theorem R1_points_below_kept (h : ValidBelow f F c G) : ∀ x, F x → f x < c → Both F G x :=
  fun x hx hc => ⟨hx, h x hx hc⟩

/-- **R1.** `F ∧ G` has no point below `c` (it may be empty): the carried incumbent is optimal
for `F`. It need not be in `G`. -/
theorem R1_incumbent_optimal {xs : α} (h : ValidBelow f F c G) (hF : F xs) (hc : f xs = c)
    (hnone : ∀ x, Both F G x → ¬ f x < c) : IsOptimal f F xs := by
  refine ⟨hF, fun x hx => ?_⟩
  by_cases hb : f x < c
  · exact absurd hb (hnone x ⟨hx, h x hx hb⟩)
  · grind

/-- **R1.** A minimiser of `F ∧ G` with value below `c` is optimal for `F`. -/
theorem R1_new_point_optimal {y : α} (h : ValidBelow f F c G) (hy : IsOptimal f (Both F G) y)
    (hc : f y < c) : IsOptimal f F y := by
  refine ⟨hy.1.1, fun x hx => ?_⟩
  by_cases hb : f x < c
  · exact hy.2 x ⟨hx, h x hx hb⟩
  · grind

/-- **R1, stopped early or with a cutoff below the incumbent's value.** A bound `b` proved for
`F ∧ G` is a bound for `F` only as `min c b`. -/
theorem R1_bound {b : Rat} (h : ValidBelow f F c G) (hb : IsBound f (Both F G) b) :
    IsBound f F (min c b) := by
  intro x hx
  by_cases hc : f x < c
  · have := hb x ⟨hx, h x hx hc⟩
    grind
  · grind

/-- **R1, the code's cutoff `c` below the incumbent's value (the step cutoff).** When no point of
`F` has a value in `[c, f xs)`, an empty search still proves `xs` optimal. -/
theorem R1_step_cutoff {xs : α} (h : ValidBelow f F c G) (hF : F xs)
    (hgap : ∀ x, F x → c ≤ f x → f xs ≤ f x) (hnone : ∀ x, Both F G x → ¬ f x < c) :
    IsOptimal f F xs := by
  refine ⟨hF, fun x hx => ?_⟩
  by_cases hb : f x < c
  · exact absurd hb (hnone x ⟨hx, h x hx hb⟩)
  · exact hgap x hx (by grind)

end R1

/-- The integers 0, 1, 2 as rationals: the feasible set of the small examples. -/
def UpTo2 (x : Rat) : Prop := x = 0 ∨ x = 1 ∨ x = 2
def Bin (x : Rat) : Prop := x = 0 ∨ x = 1

/-- **R1, where it stops.** `F = {0, 1, 2}`, `f x = x`, incumbent 0, `c = 0`, and the box
`G = [5, 5]`, valid below 0: `F ∧ G` is empty though `F` has the optimum 0. A restarted search
that does not carry the incumbent answers "infeasible". -/
theorem R1_restarted_problem_can_be_empty :
    ∃ (f : Rat → Rat) (F G : Rat → Prop) (c xs : Rat),
      G = (fun x => 5 ≤ x ∧ x ≤ 5) ∧ ValidBelow f F c G ∧ IsOptimal f F xs ∧ f xs = c ∧
      ¬ ∃ x, Both F G x := by
  refine ⟨fun x => x, UpTo2, _, 0, 0, rfl, ?_, ⟨?_, ?_⟩, rfl, ?_⟩
  · intro x hx hc; simp only [UpTo2] at hx; grind
  · simp [UpTo2]
  · intro x hx; simp only [UpTo2] at hx; grind
  · rintro ⟨x, hx, h1, h2⟩; simp only [UpTo2] at hx; grind

/-- **R1, where it stops.** The same with `G = [1, 2]`: `F ∧ G` has the optimum 1, above the
true optimum 0. -/
theorem R1_restarted_minimum_can_be_worse :
    ∃ (f : Rat → Rat) (F G : Rat → Prop) (c xs y : Rat),
      G = (fun x => 1 ≤ x ∧ x ≤ 2) ∧ ValidBelow f F c G ∧ IsOptimal f F xs ∧ f xs = c ∧
      IsOptimal f (Both F G) y ∧ c < f y := by
  refine ⟨fun x => x, UpTo2, _, 0, 0, 1, rfl, ?_, ⟨?_, ?_⟩, rfl, ⟨⟨?_, ?_⟩, ?_⟩, by grind⟩
  · intro x hx hc; simp only [UpTo2] at hx; grind
  · simp [UpTo2]
  · intro x hx; simp only [UpTo2] at hx; grind
  · simp [UpTo2]
  · constructor <;> grind
  · intro x hx; exact hx.2.1

/-! # R2. A presolve as a pair of facts, and the chain -/

/-- A sound presolve step from `(F, f)` to `(F', f')`: (a) every point of `F'` expands to a point
of `F` with the same value; (b) every point of `F` is matched by one of `F'` that is no worse. -/
def Sound {α β : Type} (f : α → Rat) (F : α → Prop) (f' : β → Rat) (F' : β → Prop)
    (e : β → α) : Prop :=
  (∀ y, F' y → F (e y) ∧ f (e y) = f' y) ∧ (∀ x, F x → ∃ y, F' y ∧ f' y ≤ f x)

/-- Sound below `c`: (b) only for the points of value below `c`. -/
def SoundBelow {α β : Type} (c : Rat) (f : α → Rat) (F : α → Prop) (f' : β → Rat)
    (F' : β → Prop) (e : β → α) : Prop :=
  (∀ y, F' y → F (e y) ∧ f (e y) = f' y) ∧ (∀ x, F x → f x < c → ∃ y, F' y ∧ f' y ≤ f x)

section R2
variable {α β γ : Type} {f : α → Rat} {F : α → Prop} {f' : β → Rat} {F' : β → Prop}
  {f'' : γ → Rat} {F'' : γ → Prop} {e : β → α} {e' : γ → β}

theorem soundBelow_of_sound (c : Rat) (h : Sound f F f' F' e) : SoundBelow c f F f' F' e :=
  ⟨h.1, fun x hx _ => h.2 x hx⟩

theorem soundBelow_smaller {c c' : Rat} (h : SoundBelow c f F f' F' e) (hc : c' ≤ c) :
    SoundBelow c' f F f' F' e := ⟨h.1, fun x hx hx' => h.2 x hx (by grind)⟩

/-- **R2.** The two problems have the same lower bounds. -/
theorem R2_same_bounds (h : Sound f F f' F' e) (b : Rat) : IsBound f F b ↔ IsBound f' F' b := by
  constructor
  · intro hb y hy
    have := hb _ (h.1 y hy).1
    have := (h.1 y hy).2
    grind
  · intro hb x hx
    obtain ⟨y, hy, hle⟩ := h.2 x hx
    have := hb y hy
    grind

/-- **R2.** An optimal point of the new problem expands to an optimal point of the old. -/
theorem R2_optimal_expands (h : Sound f F f' F' e) {y : β} (hy : IsOptimal f' F' y) :
    IsOptimal f F (e y) := by
  refine ⟨(h.1 y hy.1).1, ?_⟩
  rw [(h.1 y hy.1).2]
  exact (R2_same_bounds h _).mpr hy.2

/-- **R2.** The optimum value is the same (attained in one when attained in the other). -/
theorem R2_same_optimum (h : Sound f F f' F' e) (v : Rat) :
    (∃ x, IsOptimal f F x ∧ f x = v) ↔ (∃ y, IsOptimal f' F' y ∧ f' y = v) := by
  constructor
  · rintro ⟨x, hx, rfl⟩
    obtain ⟨y, hy, hle⟩ := h.2 x hx.1
    have hb := (R2_same_bounds h _).mp hx.2
    have hv : f' y = f x := by have := hb y hy; grind
    exact ⟨y, ⟨hy, by rw [hv]; exact hb⟩, hv⟩
  · rintro ⟨y, hy, rfl⟩
    exact ⟨e y, R2_optimal_expands h hy, (h.1 y hy.1).2⟩

/-- **R2.** Infeasibility goes both ways. -/
theorem R2_infeasible_iff (h : Sound f F f' F' e) : (¬ ∃ x, F x) ↔ (¬ ∃ y, F' y) := by
  constructor
  · rintro hn ⟨y, hy⟩; exact hn ⟨e y, (h.1 y hy).1⟩
  · rintro hn ⟨x, hx⟩; obtain ⟨y, hy, _⟩ := h.2 x hx; exact hn ⟨y, hy⟩

/-- **R2.** Two sound steps compose; the expansion runs the LAST step first. -/
theorem R2_compose (h₁ : Sound f F f' F' e) (h₂ : Sound f' F' f'' F'' e') :
    Sound f F f'' F'' (e ∘ e') := by
  constructor
  · intro z hz
    obtain ⟨h3, h4⟩ := h₂.1 z hz
    obtain ⟨h5, h6⟩ := h₁.1 _ h3
    exact ⟨h5, by simp only [Function.comp]; rw [h6, h4]⟩
  · intro x hx
    obtain ⟨y, hy, h3⟩ := h₁.2 x hx
    obtain ⟨z, hz, h4⟩ := h₂.2 y hy
    exact ⟨z, hz, by grind⟩

/-- **R2.** Steps sound below `c₁` and below `c₂` compose to one sound below the smaller. -/
theorem R2_compose_below {c₁ c₂ : Rat} (h₁ : SoundBelow c₁ f F f' F' e)
    (h₂ : SoundBelow c₂ f' F' f'' F'' e') : SoundBelow (min c₁ c₂) f F f'' F'' (e ∘ e') := by
  constructor
  · intro z hz
    obtain ⟨h3, h4⟩ := h₂.1 z hz
    obtain ⟨h5, h6⟩ := h₁.1 _ h3
    exact ⟨h5, by simp only [Function.comp]; rw [h6, h4]⟩
  · intro x hx hc
    obtain ⟨y, hy, h3⟩ := h₁.2 x hx (by grind)
    obtain ⟨z, hz, h4⟩ := h₂.2 y hy (by grind)
    exact ⟨z, hz, by grind⟩

/-- **R2 with R1: one restart.** `G` valid below `c`, and the new problem a presolve of
`F ∧ G` (sound, or sound below `c`): as a step from `F` itself it is sound below `c`. -/
theorem R2_restart_step {G : α → Prop} {c : Rat} (hG : ValidBelow f F c G)
    (h : SoundBelow c f (Both F G) f' F' e) : SoundBelow c f F f' F' e :=
  ⟨fun y hy => ⟨(h.1 y hy).1.1, (h.1 y hy).2⟩, fun x hx hc => h.2 x ⟨hx, hG x hx hc⟩ hc⟩

/-- **R2, the chain P0 → P1 → P2.** P1 is the presolve of `P0 ∧ G1` (`G1` valid below `c₁`),
P2 that of `P1 ∧ G2` (`G2` valid below `c₂ ≤ c₁` in P1's own space). -/
theorem R2_two_restarts {G₁ : α → Prop} {G₂ : β → Prop} {c₁ c₂ : Rat} (hc : c₂ ≤ c₁)
    (hG₁ : ValidBelow f F c₁ G₁) (h₁ : Sound f (Both F G₁) f' F' e)
    (hG₂ : ValidBelow f' F' c₂ G₂) (h₂ : Sound f' (Both F' G₂) f'' F'' e') :
    (∀ x, F x → f x < c₂ → ∃ z, F'' z ∧ f'' z ≤ f x) ∧
    (∀ z, F'' z → F (e (e' z)) ∧ f (e (e' z)) = f'' z) := by
  have h := R2_compose_below (R2_restart_step hG₁ (soundBelow_of_sound c₁ h₁))
    (R2_restart_step hG₂ (soundBelow_of_sound c₂ h₂))
  exact ⟨fun x hx hx' => h.2 x hx (by grind), h.1⟩

end R2

/-! ## The chain of n steps: spaces `S 0, S 1, …`, `e i` from `S (i+1)` to `S i` -/

/-- The chain's `expandPrimal`: the step recorded last is undone first. -/
def expandChain {S : Nat → Type} (e : ∀ i, S (i + 1) → S i) : ∀ n, S n → S 0
  | 0, y => y
  | n + 1, y => expandChain e n (e n y)

/-- The chain's `reducePrimal`: the steps in the order applied. -/
def reduceChain {S : Nat → Type} (r : ∀ i, S i → S (i + 1)) : ∀ n, S 0 → S n
  | 0, x => x
  | n + 1, x => r n (reduceChain r n x)

section Chain
variable {S : Nat → Type} {f : ∀ i, S i → Rat} {F : ∀ i, S i → Prop}
  {e : ∀ i, S (i + 1) → S i} {r : ∀ i, S i → S (i + 1)}

/-- **R2.** `n` sound steps are one sound step. -/
theorem R2_chain (n : Nat) (h : ∀ i, i < n → Sound (f i) (F i) (f (i+1)) (F (i+1)) (e i)) :
    Sound (f 0) (F 0) (f n) (F n) (expandChain e n) := by
  induction n with
  | zero => exact ⟨fun y hy => ⟨hy, rfl⟩, fun x hx => ⟨x, hx, Rat.le_refl⟩⟩
  | succ n ih => exact R2_compose (ih fun i hi => h i (by omega)) (h n (by omega))

/-- **R2 with cutoffs.** `n` restarts, the i-th a presolve of `F i ∧ G i` with `G i` valid below
`cut i` in the space of problem i: one step, sound below any `c` that is at most every cutoff
(with cutoffs that only fall: the last one). -/
theorem R2_restart_chain {G : ∀ i, S i → Prop} {cut : Nat → Rat} {c : Rat} (n : Nat)
    (hcut : ∀ i, i < n → c ≤ cut i)
    (hG : ∀ i, i < n → ValidBelow (f i) (F i) (cut i) (G i))
    (h : ∀ i, i < n →
      SoundBelow (cut i) (f i) (Both (F i) (G i)) (f (i+1)) (F (i+1)) (e i)) :
    SoundBelow c (f 0) (F 0) (f n) (F n) (expandChain e n) := by
  induction n with
  | zero => exact ⟨fun y hy => ⟨hy, rfl⟩, fun x hx _ => ⟨x, hx, Rat.le_refl⟩⟩
  | succ n ih =>
    have h1 := ih (fun i hi => hcut i (by omega)) (fun i hi => hG i (by omega))
      (fun i hi => h i (by omega))
    have h2 := soundBelow_smaller (R2_restart_step (hG n (by omega)) (h n (by omega)))
      (hcut n (by omega))
    have h3 := R2_compose_below h1 h2
    exact soundBelow_smaller h3 (by grind)

end Chain

/-- **R2, what the last search may claim for the problem as given**, `e` the whole chain, sound
below `c`: no point below `c` found → the incumbent of value `c` is optimal; an optimal `y` below
`c` expands to an optimal point; a bound `b` holds as `min c b`. -/
theorem R2_chain_claims {α β : Type} {f : α → Rat} {F : α → Prop} {f' : β → Rat} {F' : β → Prop}
    {e : β → α} {c : Rat} (h : SoundBelow c f F f' F' e) :
    (∀ xs, F xs → f xs = c → (∀ y, F' y → ¬ f' y < c) → IsOptimal f F xs) ∧
    (∀ y, IsOptimal f' F' y → f' y < c → IsOptimal f F (e y) ∧ f (e y) = f' y) ∧
    (∀ b, IsBound f' F' b → IsBound f F (min c b)) := by
  have hb : ∀ b, IsBound f' F' b → IsBound f F (min c b) := by
    intro b hb x hx
    by_cases hc : f x < c
    · obtain ⟨y, hy, hle⟩ := h.2 x hx hc
      have := hb y hy
      grind
    · grind
  refine ⟨?_, ?_, hb⟩
  · intro xs hF hc hn
    have := hb c (fun y hy => by have := hn y hy; grind)
    exact ⟨hF, fun x hx => by have := this x hx; grind⟩
  · intro y hy hc
    have := hb _ hy.2
    have h2 := (h.1 y hy.1).2
    exact ⟨⟨(h.1 y hy.1).1, fun x hx => by have := this x hx; grind⟩, h2⟩

/-! # R3. The incumbent and `reducePrimal` -/

/-- `r` is a **section**: it maps `F` into `F'`, and `e ∘ r` is the identity on `F`. -/
def IsSection {α β : Type} (F : α → Prop) (F' : β → Prop) (e : β → α) (r : α → β) : Prop :=
  ∀ x, F x → F' (r x) ∧ e (r x) = x

/-- `r` **reduces**: it maps `F` into `F'` and the value does not rise. Weaker than a section. -/
def Reduces {α β : Type} (f : α → Rat) (F : α → Prop) (f' : β → Rat) (F' : β → Prop)
    (r : α → β) : Prop := ∀ x, F x → F' (r x) ∧ f' (r x) ≤ f x

/-- Fact (a) of a sound step alone. -/
def Expands {α β : Type} (f : α → Rat) (F : α → Prop) (f' : β → Rat) (F' : β → Prop)
    (e : β → α) : Prop := ∀ y, F' y → F (e y) ∧ f (e y) = f' y

section R3
variable {α β γ : Type} {f : α → Rat} {F : α → Prop} {f' : β → Rat} {F' : β → Prop}
  {f'' : γ → Rat} {F'' : γ → Prop} {e : β → α} {e' : γ → β} {r : α → β} {r' : β → γ}

/-- **R3, sections.** With (a), a section keeps the value, and the step is sound. -/
theorem R3_section_round_trip (ha : Expands f F f' F' e) (h : IsSection F F' e r) :
    (∀ x, F x → F' (r x) ∧ e (r x) = x ∧ f' (r x) = f x) ∧ Sound f F f' F' e := by
  have h1 : ∀ x, F x → F' (r x) ∧ e (r x) = x ∧ f' (r x) = f x := by
    intro x hx
    obtain ⟨h2, h3⟩ := h x hx
    have := (ha _ h2).2
    rw [h3] at this
    exact ⟨h2, h3, this.symm⟩
  exact ⟨h1, ha, fun x hx => ⟨r x, (h1 x hx).1, by rw [(h1 x hx).2.2]; exact Rat.le_refl⟩⟩

/-- Sections compose. -/
theorem R3_section_compose (h : IsSection F F' e r) (h' : IsSection F' F'' e' r') :
    IsSection F F'' (e ∘ e') (r' ∘ r) := by
  intro x hx
  obtain ⟨h1, h2⟩ := h x hx
  obtain ⟨h3, h4⟩ := h' _ h1
  exact ⟨h3, by simp only [Function.comp]; rw [h4, h2]⟩

/-- **R3, the kinds of step that are sections.** A step removes one column whose value on every
feasible point is a function `g` of the others (a fixed column: `g` constant; a doubleton
equation: `g y = p − q·y_k`; a free column singleton: `g` closes its row), and drops it. -/
theorem R3_determined_column_is_section {F : β × Rat → Prop} {f : β × Rat → Rat} (g : β → Rat)
    (hg : ∀ y t, F (y, t) → t = g y) :
    IsSection F (fun y => F (y, g y)) (fun y => (y, g y)) (fun x => x.1) ∧
    Sound f F (fun y => f (y, g y)) (fun y => F (y, g y)) (fun y => (y, g y)) := by
  have hs : IsSection F (fun y => F (y, g y)) (fun y => (y, g y)) (fun x => x.1) := by
    rintro ⟨y, t⟩ hx
    have := hg y t hx
    subst this
    exact ⟨hx, rfl⟩
  have ha : Expands f F (fun y => f (y, g y)) (fun y => F (y, g y)) (fun y => (y, g y)) :=
    fun y hy => ⟨hy, rfl⟩
  exact ⟨hs, (R3_section_round_trip ha hs).2⟩

/-- **R3, and only those.** When a removed column is restored as `g` of the others, the round
trip is the identity on `F` exactly when every feasible point already has that value. -/
theorem R3_round_trip_iff_determined {F : β × Rat → Prop} (g : β → Rat) :
    (∀ x, F x → ((x.1, g x.1) : β × Rat) = x) ↔ (∀ y t, F (y, t) → t = g y) := by
  constructor
  · intro h y t hx
    exact (congrArg Prod.snd (h (y, t) hx)).symm
  · rintro h ⟨y, t⟩ hx
    rw [← h y t hx]

/-- A step that keeps the columns and the feasible points (bound and coefficient tightening,
redundant and duplicate rows removed) is a section, with `e = r = id`. -/
theorem R3_same_points_is_section {F F' : α → Prop} (h : ∀ x, F x ↔ F' x) :
    IsSection F F' (fun x => x) (fun x => x) := fun x hx => ⟨(h x).mp hx, rfl⟩

/-- **R3, the test row TRE-04.2 can ask of every step that `Reduces`:** reduced, then
expanded, a feasible point is feasible and its value has not risen. -/
theorem R3_reduces_round_trip (ha : Expands f F f' F' e) (h : Reduces f F f' F' r) :
    (∀ x, F x → F (e (r x)) ∧ f (e (r x)) ≤ f x) ∧ Sound f F f' F' e := by
  refine ⟨fun x hx => ?_, ha, fun x hx => ⟨r x, h x hx⟩⟩
  obtain ⟨h1, h2⟩ := h x hx
  obtain ⟨h3, h4⟩ := ha _ h1
  exact ⟨h3, by grind⟩

theorem R3_reduces_compose (h : Reduces f F f' F' r) (h' : Reduces f' F' f'' F'' r') :
    Reduces f F f'' F'' (r' ∘ r) := by
  intro x hx
  obtain ⟨h1, h2⟩ := h x hx
  obtain ⟨h3, h4⟩ := h' _ h1
  exact ⟨h3, by simp only [Function.comp]; grind⟩

/-- **R3, a dominated column** (dual fixing at `l`): moving the column to `l` keeps feasibility
and does not raise the cost. Dropping it `Reduces`; a point comes back as it was exactly when
its column was at `l`. -/
theorem R3_dominated_column_reduces {F : β × Rat → Prop} {f : β × Rat → Rat} (l : Rat)
    (hmove : ∀ y t, F (y, t) → F (y, l) ∧ f (y, l) ≤ f (y, t)) :
    Reduces f F (fun y => f (y, l)) (fun y => F (y, l)) (fun x => x.1) ∧
    Sound f F (fun y => f (y, l)) (fun y => F (y, l)) (fun y => (y, l)) ∧
    (∀ y t, ((y, l) : β × Rat) = (y, t) ↔ t = l) := by
  have hr : Reduces f F (fun y => f (y, l)) (fun y => F (y, l)) (fun x => x.1) := by
    rintro ⟨y, t⟩ hx
    exact hmove y t hx
  have ha : Expands f F (fun y => f (y, l)) (fun y => F (y, l)) (fun y => (y, l)) :=
    fun y hy => ⟨hy, rfl⟩
  refine ⟨hr, (R3_reduces_round_trip ha hr).2, fun y t => ?_⟩
  constructor
  · intro h; exact (congrArg Prod.snd h).symm
  · rintro rfl; rfl

/-- **R3, the round trip in the other order,** which holds for every step that drops columns
and writes them back, dominated ones included: reduce after expand is the identity. -/
theorem R3_expand_then_reduce (g : β → Rat) (y : β) :
    (fun x : β × Rat => x.1) ((fun y => (y, g y)) y) = y := rfl

/-- … and it composes. -/
theorem R3_expand_then_reduce_compose (h : ∀ y, r (e y) = y) (h' : ∀ z, r' (e' z) = z) :
    ∀ z, (r' ∘ r) ((e ∘ e') z) = z := by
  intro z; simp only [Function.comp]; rw [h, h']

/-- **R3 (iii), the nearest true statement for `x*` in `G`:** a `G` valid up to `c` (points of
value exactly `c` kept as well) contains the incumbent. -/
theorem R3_incumbent_in_G_up_to {G : α → Prop} {c : Rat} {xs : α} (h : ValidUpTo f F c G)
    (hF : F xs) (hc : f xs = c) : Both F G xs := ⟨hF, h xs hF (by grind)⟩

/-- **R3, what the search can rest on.** The incumbent `xs` stays in the ORIGINAL space, its
value `c` is the new search's cutoff, and nothing is asked of `r`: (1) if the new problem has no
point below `c`, `xs` is optimal; (2) any point found below `c` expands to a better feasible
point of the original; (3) an optimal one expands to an optimal one. -/
theorem R3_search_rests_on {G : α → Prop} {c : Rat} {xs : α} (hG : ValidBelow f F c G)
    (h : SoundBelow c f (Both F G) f' F' e) (hF : F xs) (hc : f xs = c) :
    ((∀ y, F' y → ¬ f' y < c) → IsOptimal f F xs) ∧
    (∀ y, F' y → f' y < c → F (e y) ∧ f (e y) < f xs) ∧
    (∀ y, IsOptimal f' F' y → f' y < c → IsOptimal f F (e y)) := by
  have hs := R2_restart_step hG h
  obtain ⟨h1, h2, _⟩ := R2_chain_claims hs
  refine ⟨h1 xs hF hc, fun y hy hy' => ?_, fun y hy hy' => (h2 y hy hy').1⟩
  obtain ⟨h3, h4⟩ := hs.1 y hy
  exact ⟨h3, by grind⟩

end R3

/-- `n` sections are a section. -/
theorem R3_section_chain {S : Nat → Type} {F : ∀ i, S i → Prop} {e : ∀ i, S (i + 1) → S i}
    {r : ∀ i, S i → S (i + 1)} (n : Nat)
    (h : ∀ i, i < n → IsSection (F i) (F (i+1)) (e i) (r i)) :
    IsSection (F 0) (F n) (expandChain e n) (reduceChain r n) := by
  induction n with
  | zero => exact fun x hx => ⟨hx, rfl⟩
  | succ n ih => exact R3_section_compose (ih fun i hi => h i (by omega)) (h n (by omega))

/-- `n` steps that `Reduces` do so together. -/
theorem R3_reduces_chain {S : Nat → Type} {f : ∀ i, S i → Rat} {F : ∀ i, S i → Prop}
    {r : ∀ i, S i → S (i + 1)} (n : Nat)
    (h : ∀ i, i < n → Reduces (f i) (F i) (f (i+1)) (F (i+1)) (r i)) :
    Reduces (f 0) (F 0) (f n) (F n) (reduceChain r n) := by
  induction n with
  | zero => exact fun x hx => ⟨hx, Rat.le_refl⟩
  | succ n ih => exact R3_reduces_compose (ih fun i hi => h i (by omega)) (h n (by omega))

/-- **R3 (i) refuted, a dominated column (rule P4).** Binaries x, t with `t ≤ x`, cost `t − x`:
t has cost ≥ 0 and no row keeps it from falling, so it is fixed at 0. The step is sound. The
feasible point (1, 1) of value 0 comes back as (1, 0) of value −1: neither the same point nor
the same objective. -/
theorem R3_dominated_round_trip_refuted :
    ∃ (f : Rat × Rat → Rat) (F : Rat × Rat → Prop) (f' : Rat → Rat) (F' : Rat → Prop)
      (e : Rat → Rat × Rat) (r : Rat × Rat → Rat) (x : Rat × Rat),
      F = (fun p => Bin p.1 ∧ Bin p.2 ∧ p.2 ≤ p.1) ∧ e = (fun y => (y, 0)) ∧
      r = (fun p => p.1) ∧ Sound f F f' F' e ∧ Reduces f F f' F' r ∧
      F x ∧ e (r x) ≠ x ∧ f x = 0 ∧ f (e (r x)) = -1 := by
  have h := R3_dominated_column_reduces (F := fun p : Rat × Rat => Bin p.1 ∧ Bin p.2 ∧ p.2 ≤ p.1)
    (f := fun p => p.2 - p.1) 0 (by
      intro y t h
      simp only [Bin] at h ⊢
      refine ⟨⟨h.1, by grind, ?_⟩, ?_⟩ <;> grind)
  refine ⟨_, _, _, _, _, _, (1, 1), rfl, rfl, rfl, h.2.1, h.1, ?_, ?_, ?_, ?_⟩
  · exact ⟨Or.inr rfl, Or.inr rfl, Rat.le_refl⟩
  · intro h; have := congrArg Prod.snd h; revert this; decide +kernel
  · decide +kernel
  · decide +kernel

/-- **R3 (i) refuted, merged columns (rule P8, `z = x + t`).** x, t in [0, 1], cost `x + t`,
z in [0, 2], z split with x first. Sound, `r` keeps feasibility and the value, but (0, 1) comes
back as (1, 0). -/
theorem R3_merged_round_trip_refuted :
    ∃ (f : Rat × Rat → Rat) (F : Rat × Rat → Prop) (f' : Rat → Rat) (F' : Rat → Prop)
      (e : Rat → Rat × Rat) (r : Rat × Rat → Rat) (x : Rat × Rat),
      Sound f F f' F' e ∧ (∀ x, F x → F' (r x) ∧ f' (r x) = f x) ∧
      F x ∧ e (r x) = (1, 0) ∧ x = (0, 1) := by
  refine ⟨fun p => p.1 + p.2, fun p => (0 ≤ p.1 ∧ p.1 ≤ 1) ∧ 0 ≤ p.2 ∧ p.2 ≤ 1, fun z => z,
    fun z => 0 ≤ z ∧ z ≤ 2, fun z => (min z 1, z - min z 1), fun p => p.1 + p.2, (0, 1),
    ⟨?_, ?_⟩, ?_, ?_, ?_, rfl⟩
  · intro z hz
    dsimp only
    refine ⟨⟨⟨?_, ?_⟩, ?_, ?_⟩, ?_⟩ <;> grind
  · intro x hx
    exact ⟨x.1 + x.2, by constructor <;> grind, Rat.le_refl⟩
  · intro x hx
    exact ⟨by constructor <;> grind, rfl⟩
  · dsimp only; refine ⟨⟨?_, ?_⟩, ?_, ?_⟩ <;> decide +kernel
  · decide +kernel

/-- The step of the next three theorems (rule P8, the domination case): x ≥ 0 without upper
bound, 0 ≤ t ≤ 1, row `x + t ≥ 1`; t is no cheaper than x and has the same column, so it is
fixed at 0. -/
def coverF (p : Rat × Rat) : Prop := 0 ≤ p.1 ∧ (0 ≤ p.2 ∧ p.2 ≤ 1) ∧ 1 ≤ p.1 + p.2
def coverF' (x : Rat) : Prop := 0 ≤ x ∧ 1 ≤ x

theorem cover_sound (k : Rat) (hk : 1 ≤ k) :
    Sound (fun p => p.1 + k * p.2) coverF (fun x => x) coverF' (fun x => (x, 0)) := by
  constructor
  · intro x hx
    simp only [coverF, coverF'] at *
    refine ⟨⟨hx.1, ⟨by grind, by grind⟩, by grind⟩, by grind⟩
  · rintro ⟨x, t⟩ hx
    simp only [coverF, coverF'] at *
    refine ⟨x + t, ⟨by grind, hx.2.2⟩, ?_⟩
    have := Rat.mul_nonneg (show 0 ≤ k - 1 by grind) hx.2.1.1
    grind

/-- **R3 (ii) refuted.** Cost `x + 2t`. The step is sound; the feasible incumbent (0, 1) of
value 2 reduces to 0, which is NOT feasible in the new problem, and expands to (0, 0), which is
not feasible in the old. -/
theorem R3_reduced_point_infeasible :
    Sound (fun p : Rat × Rat => p.1 + 2 * p.2) coverF (fun x => x) coverF' (fun x => (x, 0)) ∧
    coverF (0, 1) ∧ ¬ coverF' ((0, 1) : Rat × Rat).1 ∧
    ¬ coverF (((0, 1) : Rat × Rat).1, 0) := by
  refine ⟨cover_sound 2 (by grind), ?_, ?_, ?_⟩ <;> simp only [coverF, coverF'] <;>
    decide +kernel

/-- **R3 (ii) refuted for an optimal incumbent too** (equal costs, cost `x + t`). -/
theorem R3_optimal_point_reduced_infeasible :
    Sound (fun p : Rat × Rat => p.1 + 1 * p.2) coverF (fun x => x) coverF' (fun x => (x, 0)) ∧
    IsOptimal (fun p : Rat × Rat => p.1 + 1 * p.2) coverF (0, 1) ∧
    ¬ coverF' ((0, 1) : Rat × Rat).1 := by
  refine ⟨cover_sound 1 (by grind), ⟨?_, ?_⟩, ?_⟩
  · simp only [coverF]; decide +kernel
  · rintro ⟨x, t⟩ hx; simp only [coverF] at *; grind
  · simp only [coverF']; decide +kernel

/-- **R3, why it matters.** In the same step (cost `x + 2t`) the reduced incumbent has the value
0 in the new problem. Taken as the cutoff, it closes the new problem at once, though the
incumbent's true value is 2 and the optimum is 1. -/
theorem R3_rebased_incumbent_is_a_false_cutoff :
    let f := fun p : Rat × Rat => p.1 + 2 * p.2
    let f' := fun x : Rat => x
    f' ((0, 1) : Rat × Rat).1 = 0 ∧ (∀ x, coverF' x → ¬ f' x < 0) ∧
    f (0, 1) = 2 ∧ IsOptimal f coverF (1, 0) ∧ f (1, 0) = 1 := by
  refine ⟨rfl, ?_, by decide +kernel, ⟨?_, ?_⟩, by decide +kernel⟩
  · intro x hx; simp only [coverF'] at hx; grind
  · simp only [coverF]; decide +kernel
  · rintro ⟨x, t⟩ hx; simp only [coverF] at *; grind

/-- **R3 (iii) refuted.** `F = {0, 1, 2}`, `f x = x`, incumbent 1 (`c = 1`), `G = [0, 0]` valid
below 1. The incumbent is not in `F ∧ G`, so for a presolve of `F ∧ G` even a section says
nothing about it: with the fixed column removed, the incumbent comes back as the point 0. -/
theorem R3_incumbent_outside_G :
    ∃ (f : Rat → Rat) (F G : Rat → Prop) (c xs : Rat) (e : Unit → Rat) (r : Rat → Unit),
      ValidBelow f F c G ∧ F xs ∧ f xs = c ∧ ¬ Both F G xs ∧
      Sound f (Both F G) (fun _ => 0) (fun _ => True) e ∧
      IsSection (Both F G) (fun _ => True) e r ∧ e (r xs) ≠ xs := by
  refine ⟨fun x => x, UpTo2, fun x => 0 ≤ x ∧ x ≤ 0, 1, 1, fun _ => 0, fun _ => (), ?_, ?_, rfl,
    ?_, ⟨?_, ?_⟩, ?_, by decide +kernel⟩
  · intro x hx hc; simp only [UpTo2] at hx; constructor <;> grind
  · simp [UpTo2]
  · rintro ⟨_, _, h⟩; revert h; decide +kernel
  · intro _ _; exact ⟨⟨Or.inl rfl, Rat.le_refl, Rat.le_refl⟩, rfl⟩
  · rintro x ⟨_, h, _⟩; exact ⟨(), trivial, h⟩
  · rintro x ⟨_, h1, h2⟩; exact ⟨trivial, by grind⟩

/-! # R4. Cut rows removed -/

section R4
variable {α : Type} {f : α → Rat} {R I C T : α → Prop} {c : Rat}

/-- **R4.** `R` the rows and box, `I` integrality, `C` cut rows valid for `R ∧ I`: with or
without the cut rows the feasible set is the same. -/
theorem R4_removing_cuts (hC : ValidFor (Both R I) C) : Both (Both R C) I = Both R I := by
  funext x
  exact propext ⟨fun h => ⟨h.1.1, h.2⟩, fun h => ⟨⟨h.1, hC x h⟩, h.2⟩⟩

/-- **R4.** A bound valid for the points of rows and cuts is valid for `F = R ∧ I`. -/
theorem R4_derived_bound (hC : ValidFor (Both R I) C) (hT : ValidFor (Both R C) T) :
    ValidFor (Both R I) T := fun x hx => hT x ⟨hx.1, hC x hx⟩

/-- **R4, below c.** The cut itself may be valid below `c` only; so is then the bound. -/
theorem R4_derived_bound_below (hC : ValidBelow f (Both R I) c C)
    (hT : ValidBelow f (Both R C) c T) : ValidBelow f (Both R I) c T :=
  fun x hx hc => hT x ⟨hx.1, hC x hx hc⟩ hc

/-- **R4 with R1.** Bounds `G` derived with the cut rows, the rows then removed: the restarted
problem `R ∧ I ∧ G` has every point of `F` below `c`, and only points of `F`. -/
theorem R4_restart_without_cuts {G : α → Prop} (hC : ValidFor (Both R I) C)
    (hG : ValidBelow f (Both R C) c G) :
    (∀ x, Both R I x → f x < c → Both (Both R I) G x) ∧ Sub (Both (Both R I) G) (Both R I) :=
  ⟨R1_points_below_kept (R4_derived_bound_below (fun x hx _ => hC x hx) hG), fun _ h => h.1⟩

end R4

/-- **R4, where it stops: a cut valid only below a cutoff.** `F = {0, 1, 2}`, `f x = x`,
cut `x ≤ 0` valid below 1: the bound it gives is not valid for `F`. -/
theorem R4_cutoff_cut_is_not_valid :
    ∃ (f : Rat → Rat) (F C : Rat → Prop) (c : Rat),
      ValidBelow f F c C ∧ ¬ ValidFor F C := by
  refine ⟨fun x => x, UpTo2, fun x => x ≤ 0, 1, ?_, ?_⟩
  · intro x hx hc; simp only [UpTo2] at hx; grind
  · intro h; have := h 1 (by simp [UpTo2]); revert this; decide +kernel

/-- **R4, where it stops: a local cut.** `F = {0, 1}`, `f x = −x`, incumbent 0 of value 0, node
`x ≤ 0`: the row `x ≤ 0` is valid in the node, not for `F`, not even below the cutoff 0, and
with it as a global bound the optimum 1 is lost and the incumbent 0 looks optimal. -/
theorem R4_local_cut_loses_the_optimum :
    ∃ (f : Rat → Rat) (F N C : Rat → Prop) (c xs xo : Rat),
      ValidFor (Both F N) C ∧ ¬ ValidFor F C ∧ F xs ∧ f xs = c ∧ ¬ ValidBelow f F c C ∧
      IsOptimal f F xo ∧ f xo < c ∧ (∀ x, Both F C x → ¬ f x < c) := by
  have hn : ¬ ((1 : Rat) ≤ 0) := by decide +kernel
  refine ⟨fun x => -x, Bin, fun x => x ≤ 0, fun x => x ≤ 0, 0, 0, 1, fun x hx => hx.2,
    fun h => hn (h 1 (Or.inr rfl)), Or.inl rfl, by decide +kernel,
    fun h => hn (h 1 (Or.inr rfl) (by decide +kernel)), ⟨Or.inr rfl, ?_⟩, by decide +kernel, ?_⟩
  · intro x hx; simp only [Bin] at hx; grind
  · rintro x ⟨_, hx⟩; grind

/-! # R5. The fixed share -/

section R5
variable {ι : Type}

/-- The test of the row: `globalLower == globalUpper`. -/
def fixedIn (lo hi : ι → Rat) (j : ι) : Bool := decide (lo j = hi j)

/-- The integer columns (the list `L`) that were free when the problem was set. -/
def freeAtStart (L : List ι) (lo₀ hi₀ : ι → Rat) : List ι := L.filter fun j => !fixedIn lo₀ hi₀ j

/-- Of those, the columns fixed now. -/
def newlyFixed (L : List ι) (lo₀ hi₀ lo hi : ι → Rat) : List ι :=
  (freeAtStart L lo₀ hi₀).filter (fixedIn lo hi)

/-- The fixed share `k / n0`, and 0 when `n0 = 0`. -/
def fixedShare (L : List ι) (lo₀ hi₀ lo hi : ι → Rat) : Rat :=
  if (freeAtStart L lo₀ hi₀).length = 0 then 0
  else ((newlyFixed L lo₀ hi₀ lo hi).length : Rat) / ((freeAtStart L lo₀ hi₀).length : Rat)

theorem div_mul_cancel' (a p : Rat) (hp : p ≠ 0) : a / p * p = a := by
  rw [Rat.div_def]; have := Rat.mul_inv_cancel p hp; grind

/-- A quotient with the same positive denominator keeps the order. -/
theorem div_le_div_same {a b p : Rat} (hp : 0 < p) (h : a ≤ b) : a / p ≤ b / p := by
  have h1 := div_mul_cancel' a p (by grind)
  have h2 := div_mul_cancel' b p (by grind)
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos (show 0 < a / p - b / p by grind) hp
  grind

theorem natCast_pos {n : Nat} (h : n ≠ 0) : (0 : Rat) < (n : Rat) := by
  have : (0 : Nat) < n := by omega
  exact_mod_cast this

/-- **R5.** The share is in [0, 1]. -/
theorem R5_range (L : List ι) (lo₀ hi₀ lo hi : ι → Rat) :
    0 ≤ fixedShare L lo₀ hi₀ lo hi ∧ fixedShare L lo₀ hi₀ lo hi ≤ 1 := by
  unfold fixedShare
  split
  · constructor <;> decide +kernel
  · rename_i h
    have hp := natCast_pos h
    have h1 : (newlyFixed L lo₀ hi₀ lo hi).length ≤ (freeAtStart L lo₀ hi₀).length :=
      List.length_filter_le _ _
    have h1' : ((newlyFixed L lo₀ hi₀ lo hi).length : Rat) ≤ ((freeAtStart L lo₀ hi₀).length : Rat) := by
      exact_mod_cast h1
    have h0 : (0 : Rat) ≤ ((newlyFixed L lo₀ hi₀ lo hi).length : Rat) := by
      exact_mod_cast Nat.zero_le _
    have h2 := div_le_div_same hp h1'
    have h3 := div_le_div_same hp h0
    have h4 := div_mul_cancel' ((freeAtStart L lo₀ hi₀).length : Rat) _ (show ((freeAtStart L lo₀ hi₀).length : Rat) ≠ 0 by grind)
    have h5 : ((freeAtStart L lo₀ hi₀).length : Rat) / ((freeAtStart L lo₀ hi₀).length : Rat) = 1 := by
      rw [Rat.div_def]; exact Rat.mul_inv_cancel _ (by grind)
    have h6 : (0 : Rat) / ((freeAtStart L lo₀ hi₀).length : Rat) = 0 := by
      rw [Rat.div_def]; grind
    constructor <;> grind

/-- `(lo', hi')` is tighter than `(lo, hi)` and its bounds do not cross. -/
def TighterUncrossed (lo hi lo' hi' : ι → Rat) : Prop :=
  ∀ j, lo j ≤ lo' j ∧ hi' j ≤ hi j ∧ lo' j ≤ hi' j

theorem fixed_stays_fixed {lo hi lo' hi' : ι → Rat} (h : TighterUncrossed lo hi lo' hi') (j : ι)
    (hj : fixedIn lo hi j = true) : fixedIn lo' hi' j = true := by
  simp only [fixedIn, decide_eq_true_eq] at *
  have := h j
  grind

theorem length_filter_mono {p q : ι → Bool} (h : ∀ j, p j = true → q j = true) (L : List ι) :
    (L.filter p).length ≤ (L.filter q).length := by
  induction L with
  | nil => simp
  | cons a L ih =>
    simp only [List.filter_cons]
    have := h a
    cases hp : p a <;> cases hq : q a <;> simp_all <;> omega

/-- **R5.** The share does not fall when the bounds tighten without crossing. -/
theorem R5_share_monotone (L : List ι) {lo₀ hi₀ lo hi lo' hi' : ι → Rat}
    (h : TighterUncrossed lo hi lo' hi') :
    fixedShare L lo₀ hi₀ lo hi ≤ fixedShare L lo₀ hi₀ lo' hi' := by
  unfold fixedShare
  split
  · exact Rat.le_refl
  · rename_i hn
    apply div_le_div_same (natCast_pos hn)
    have := length_filter_mono (fixed_stays_fixed h) (freeAtStart L lo₀ hi₀)
    exact_mod_cast this

/-- **R5, the row's way to count** ("fixed now, less those fixed at the start"): the same number
while no bound crosses, `k + (fixed at the start) = (fixed now)`. -/
theorem R5_row_count (L : List ι) {lo₀ hi₀ lo hi : ι → Rat} (h : TighterUncrossed lo₀ hi₀ lo hi) :
    (newlyFixed L lo₀ hi₀ lo hi).length + (L.filter (fixedIn lo₀ hi₀)).length =
      (L.filter (fixedIn lo hi)).length := by
  unfold newlyFixed freeAtStart
  induction L with
  | nil => simp
  | cons a L ih =>
    have := fixed_stays_fixed h a
    simp only [List.filter_cons]
    cases hp : fixedIn lo₀ hi₀ a <;> cases hq : fixedIn lo hi a <;> simp_all <;> omega

/-- **R5.** No free integer column at the start: the share is 0. -/
theorem R5_no_free_column (L : List ι) (lo₀ hi₀ lo hi : ι → Rat)
    (h : ∀ j, j ∈ L → lo₀ j = hi₀ j) : fixedShare L lo₀ hi₀ lo hi = 0 := by
  have : freeAtStart L lo₀ hi₀ = [] := by
    simp only [freeAtStart, List.filter_eq_nil_iff]
    intro j hj
    simp [fixedIn, h j hj]
  simp [fixedShare, this]

end R5

/-- **R5, the row's numbers.** Ten binaries, columns 0 and 1 fixed at the start, 2 to 5 fixed
later: `n0 = 8`, `k = 4`, share `4 / 8 = 1/2`. (Over all ten columns it would be 6/10 or 4/10.) -/
theorem R5_example :
    let L : List Nat := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
    let lo : Nat → Rat := fun _ => 0
    let hi₀ : Nat → Rat := fun j => if j < 2 then 0 else 1
    let hi : Nat → Rat := fun j => if j < 6 then 0 else 1
    (freeAtStart L lo hi₀).length = 8 ∧ (newlyFixed L lo hi₀ lo hi).length = 4 ∧
    fixedShare L lo hi₀ lo hi = 1 / 2 := by
  decide +kernel

/-- **R5, monotony refuted when bounds cross.** One column [0, 1]: fixed at [1, 1] the share is
1; tightened again to [1, 0] (first line: lower 1 ≤ 1, upper 0 ≤ 1; crossed: no point left below the cutoff) the test `lo == hi` fails
and the share is 0. And with a column fixed at the start that crosses, "fixed now less fixed at
the start" is −1. -/
theorem R5_share_falls_when_bounds_cross :
    ((1 : Rat) ≤ 1 ∧ (0 : Rat) ≤ 1) ∧
    fixedShare [()] (fun _ => 0) (fun _ => 1) (fun _ => 1) (fun _ => 1) = 1 ∧
    fixedShare [()] (fun _ => 0) (fun _ => 1) (fun _ => 1) (fun _ => 0) = 0 ∧
    (([()].filter (fixedIn (fun _ => 1) (fun _ => 0))).length : Int) -
      ([()].filter (fixedIn (fun _ => 1) (fun _ => 1))).length = -1 := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> decide +kernel

/-! # R6. What is emptied -/

/-- **R6, the true form.** A row `ρ ≤ p x` valid for `F` holds on the new problem when it is read
THROUGH `e`; a row valid below `c` only is, carried, valid below `c`. -/
theorem R6_row_carried {α β : Type} {f : α → Rat} {F : α → Prop} {f' : β → Rat} {F' : β → Prop}
    {e : β → α} (p : α → Rat) (ρ : Rat) (ha : Expands f F f' F' e) :
    (ValidFor F (fun x => ρ ≤ p x) → ValidFor F' (fun y => ρ ≤ p (e y))) ∧
    (∀ c, ValidBelow f F c (fun x => ρ ≤ p x) →
      ValidBelow f' F' c (fun y => ρ ≤ p (e y))) := by
  constructor
  · intro h y hy
    exact h _ (ha y hy).1
  · intro c h y hy hc
    obtain ⟨h1, h2⟩ := ha y hy
    exact h _ h1 (by grind)

/-- The problem of the two examples: x0 fixed at 1, x1 binary, cost x1; x0 is removed. -/
def fixF (p : Rat × Rat) : Prop := p.1 = 1 ∧ Bin p.2

theorem fix_sound : Sound (fun p => p.2) fixF (fun y => y) Bin (fun y => ((1 : Rat), y)) :=
  ⟨fun _ hy => ⟨⟨rfl, hy⟩, rfl⟩, fun p hp => ⟨p.2, hp.2, Rat.le_refl⟩⟩

/-- **R6, column numbers have moved.** The old row `1·x0 + 0·x1 ≥ 1` is valid for `F`. In the
new problem the column number 0 is the old x1: the row read there, `1·y ≥ 1`, cuts the optimal
point `y = 0`. -/
theorem R6_shifted_row_cuts_the_optimum :
    Sound (fun p => p.2) fixF (fun y => y) Bin (fun y => ((1 : Rat), y)) ∧
    ValidFor fixF (fun p => 1 ≤ 1 * p.1 + 0 * p.2) ∧
    IsOptimal (fun y : Rat => y) Bin 0 ∧ ¬ ((1 : Rat) ≤ 1 * 0) := by
  refine ⟨fix_sound, ?_, ⟨Or.inl rfl, ?_⟩, by decide +kernel⟩
  · rintro ⟨a, b⟩ ⟨h, _⟩; dsimp only at *; grind
  · intro y hy; simp only [Bin] at hy; grind

/-- **R6, columns renumbered but the constant not moved.** The old row `x0 + x1 ≥ 1`, read as
`y ≥ 1` on the right column, cuts the optimum too: the removed column's share `1·1` belongs in
the constant, and the carried row is `y ≥ 0`. -/
theorem R6_dropped_term_cuts_the_optimum :
    Sound (fun p => p.2) fixF (fun y => y) Bin (fun y => ((1 : Rat), y)) ∧
    ValidFor fixF (fun p => 1 ≤ p.1 + p.2) ∧
    IsOptimal (fun y : Rat => y) Bin 0 ∧ ¬ ((1 : Rat) ≤ 0) ∧ (1 : Rat) ≤ 1 + 0 := by
  refine ⟨fix_sound, ?_, ⟨Or.inl rfl, ?_⟩, by decide +kernel, by decide +kernel⟩
  · rintro ⟨a, b⟩ ⟨h, hb⟩; simp only [Bin] at *; grind
  · intro y hy; simp only [Bin] at hy; grind

/-! # R7. The restart in the tree -/

section R7
variable {α ι : Type} {f : α → Rat} {F G : α → Prop} {c : Rat} {N : ι → α → Prop}

/-- **R7 (R1, with the open nodes as arbitrary boxes in `G`).** Drop every open node and search
`F ∧ G` from a new root with `(xs, c)`: (1) every feasible point of a dropped node is in the new
problem; (2) no point below `c` there: `xs` is optimal; (3) an optimal point below `c` there is
optimal for `F`. That the nodes cover anything is not used. -/
theorem R7_drop_open_nodes {xs : α} (hG : ValidBelow f F c G) (hN : ∀ i, Sub (N i) G)
    (hF : F xs) (hc : f xs = c) :
    (∀ i x, F x → N i x → Both F G x) ∧
    ((∀ x, Both F G x → ¬ f x < c) → IsOptimal f F xs) ∧
    (∀ y, IsOptimal f (Both F G) y → f y < c → IsOptimal f F y) :=
  ⟨fun i x hx hn => ⟨hx, hN i x hn⟩, R1_incumbent_optimal hG hF hc,
    fun _ hy hy' => R1_new_point_optimal hG hy hy'⟩

/-- **R7, the proven bound survives.** `L` proved by the old tree, `b` by the new one on
`F ∧ G`: the answer's bound is `max L (min c b)`, never below `L`. -/
theorem R7_bound {L b : Rat} (hG : ValidBelow f F c G) (hL : IsBound f F L)
    (hb : IsBound f (Both F G) b) : IsBound f F (max L (min c b)) := by
  intro x hx
  have := hL x hx
  have := R1_bound hG hb x hx
  grind

/-- **R7, where `L` comes from.** At the moment the tree closes, every point of `F` below `c` is
in an open node, and every open node has a bound ≥ `L`: then `min c L` is a bound for `F`. For
this one, unlike `R7_drop_open_nodes`, the cover is needed. -/
theorem R7_bound_from_nodes {L : Rat} (hcover : ∀ x, F x → f x < c → ∃ i, N i x)
    (hb : ∀ i, IsBound f (Both F (N i)) L) : IsBound f F (min c L) := by
  intro x hx
  by_cases hc : f x < c
  · obtain ⟨i, hi⟩ := hcover x hx hc
    have := hb i x ⟨hx, hi⟩
    grind
  · grind

/-- **R7 through the presolve.** The same with the new root in the columns of the presolve of
`F ∧ G`. -/
theorem R7_through_presolve {β : Type} {f' : β → Rat} {F' : β → Prop} {e : β → α} {xs : α}
    (hG : ValidBelow f F c G) (h : Sound f (Both F G) f' F' e) (hF : F xs) (hc : f xs = c) :
    ((∀ y, F' y → ¬ f' y < c) → IsOptimal f F xs) ∧
    (∀ y, IsOptimal f' F' y → f' y < c → IsOptimal f F (e y)) :=
  have h1 := R3_search_rests_on hG (soundBelow_of_sound c h) hF hc
  ⟨h1.1, h1.2.2⟩

end R7

end Restarts

#print axioms Restarts.R1_points_below_kept
#print axioms Restarts.R1_incumbent_optimal
#print axioms Restarts.R1_new_point_optimal
#print axioms Restarts.R1_bound
#print axioms Restarts.R1_step_cutoff
#print axioms Restarts.R1_restarted_problem_can_be_empty
#print axioms Restarts.R1_restarted_minimum_can_be_worse
#print axioms Restarts.R2_same_bounds
#print axioms Restarts.R2_optimal_expands
#print axioms Restarts.R2_same_optimum
#print axioms Restarts.R2_infeasible_iff
#print axioms Restarts.R2_compose
#print axioms Restarts.R2_compose_below
#print axioms Restarts.R2_restart_step
#print axioms Restarts.R2_two_restarts
#print axioms Restarts.R2_chain
#print axioms Restarts.R2_restart_chain
#print axioms Restarts.R2_chain_claims
#print axioms Restarts.R3_section_round_trip
#print axioms Restarts.R3_section_compose
#print axioms Restarts.R3_determined_column_is_section
#print axioms Restarts.R3_round_trip_iff_determined
#print axioms Restarts.R3_same_points_is_section
#print axioms Restarts.R3_reduces_round_trip
#print axioms Restarts.R3_reduces_compose
#print axioms Restarts.R3_dominated_column_reduces
#print axioms Restarts.R3_expand_then_reduce
#print axioms Restarts.R3_expand_then_reduce_compose
#print axioms Restarts.R3_incumbent_in_G_up_to
#print axioms Restarts.R3_search_rests_on
#print axioms Restarts.R3_section_chain
#print axioms Restarts.R3_reduces_chain
#print axioms Restarts.R3_dominated_round_trip_refuted
#print axioms Restarts.R3_merged_round_trip_refuted
#print axioms Restarts.R3_reduced_point_infeasible
#print axioms Restarts.R3_optimal_point_reduced_infeasible
#print axioms Restarts.R3_rebased_incumbent_is_a_false_cutoff
#print axioms Restarts.R3_incumbent_outside_G
#print axioms Restarts.R4_removing_cuts
#print axioms Restarts.R4_derived_bound
#print axioms Restarts.R4_derived_bound_below
#print axioms Restarts.R4_restart_without_cuts
#print axioms Restarts.R4_cutoff_cut_is_not_valid
#print axioms Restarts.R4_local_cut_loses_the_optimum
#print axioms Restarts.R5_range
#print axioms Restarts.R5_share_monotone
#print axioms Restarts.R5_row_count
#print axioms Restarts.R5_no_free_column
#print axioms Restarts.R5_example
#print axioms Restarts.R5_share_falls_when_bounds_cross
#print axioms Restarts.R6_row_carried
#print axioms Restarts.R6_shifted_row_cuts_the_optimum
#print axioms Restarts.R6_dropped_term_cuts_the_optimum
#print axioms Restarts.R7_drop_open_nodes
#print axioms Restarts.R7_bound
#print axioms Restarts.R7_bound_from_nodes
#print axioms Restarts.R7_through_presolve
