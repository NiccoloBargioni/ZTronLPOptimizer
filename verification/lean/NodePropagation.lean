/-
  NodePropagation.lean: the exact mathematics behind propagation at the nodes of branch and
  bound (SPECIFICATION-v0.2.md §8.8, group TRE-01): global bounds G, reduced-cost fixing at
  the root with a cutoff, node propagation. Exact `Rat` / `Int`, core Lean only (no import).

  The model. The search minimises `f` over `F` (rows, box, integrality). Boxes are predicates.
  `ValidFor F T`: F ⊆ T. `ValidBelow f F c T`: every point of F with `f x < c` is in T.
  `ValidUpTo f F c T`: the same with `f x ≤ c`. `Both A B`: intersection. G = global bounds,
  D = a node's own bound changes, the node's box is `Both G D`.
  The LP, `d` and `dualBound` are those of DualBound.lean / LoopBound.lean / NodeReach.lean.

  REFUTED as worded, with the nearest true statement:
  * the fixing rule with the LP's REPORTED objective (N5): `N5_reported_rule_cuts_the_optimum`
    (a reduced cost wrong by 1e-7 cuts off the optimum) → `N5_safe_rule`, `N5_inequality_with_error`;
  * a proven bound of OTHER multipliers as `z` (the root's or node's bound, a maximum over
    LPs): `N5_bound_of_other_multipliers_cuts_the_optimum`;
  * the rule with a LOOSER current bound than the LP's: `N4_looser_bound_cuts_a_point`
    → `N4_old_z_tighter_bound`, `N4_rule_lower` (needs l ≤ l');
  * the rule at a bound that is not an integer: `N4_fractional_bound_cuts_a_point`
    → `N4_rule_fractional_bound` (floor of the sum);
  * the rule for a point outside the LP's box in another column: `N4_point_outside_lp_box_is_cut`;
  * "+∞" for a node closed with a G valid only below c, and a cutoff older than G's:
    `N6c_infinity_overclaims` → `N6c_closed_node`, `N6c_claim_smaller_cutoff`,
    `N6_node_bound_with_G`;
  * G as a feasibility test: `N2_global_bounds_are_no_feasibility_test`, `N8d_better_point_outside_G`;
  * a node's derived bound written into G: `N7_node_bound_is_not_global`.

  Map of the rest.
  N1 `N1_validFor_same_set`, `N1a_points_below_kept`, `N1b_incumbent_optimal`, `N1_minimum`,
     `N1_cutoff_below_incumbent`.
  N2 `N2_both_validFor`, `N2_both_validBelow`, `N2_later_cutoff`, `N2_two_cutoffs`, `N2_looser`,
     `N2_looser_below`, `N2_mixed`.
  N3 `N3_implied_is_valid`, `N3_implied_is_valid_below`, `N3_row_upper`, `N3_example`.
  N4 `N4_inequality_lower`, `N4_inequality_upper`, `N4_strict_room`, `N4_rule_lower`,
     `N4_rule_upper`, their `_below` forms, `N4_rule_exact`, `N4_edge_point_kept`,
     `N4_tolerance_only_loosens`, `N4_cut_keeps_points`, `N4_rule_with_cuts`.
  N5 `N5_reported_not_below_safe`, `N5_wrong_sign_term`.
  N6 `N6a_derived_on_node`, `N6b_merge_same_points`, `N6b_merge_below`, `N6b_children`,
     `N6c_crossed_is_empty`, `N6c_hand_over`, `N6c_final_claim`, `N6d_tightened_lp`,
     `N6e_children_without_continuous`.
  N8 (a) `N8a_stopped_anywhere`; (d) `N8d_outside_G`.
     (b) The rounding tolerance ε: BoundTightening.lean proves `floor_round_valid` (the computed
     value within ε of the true one) and `floor_round_keeps_admitted_point` (δ + e ≤ s), and
     refutes the claim beyond ε (`floor_round_invalid_beyond_eps`,
     `snap_fails_when_tolerance_and_error_add_up`). Not redone here.
     (c) "The node LPs rise by at most 5%" (row TRE-01.7) is a measurement, not a theorem.

  NOT proved: floating point (everything is exact); that the propagator computes the implied
  bounds (hypotheses here); that the reported reduced costs equal `d P y` (`N4_rule_lower`
  allows a smaller one, not a larger one); termination of the propagation.

  Compile with the 4.36.0 binary by its full path.
-/

namespace NodePropagation

/-! # 1. Points, boxes, validity (names of `NodeBound.lean` kept) -/

section Boxes
variable {α : Type}

/-- `B'` lies inside `B` (NodeBound.lean). -/
def Sub (B' B : α → Prop) : Prop := ∀ x, B' x → B x

/-- `b` is a lower bound of `f` on the box `B` (NodeBound.lean). -/
def IsBound (f : α → Rat) (B : α → Prop) (b : Rat) : Prop := ∀ x, B x → b ≤ f x

/-- Intersection of two sets of points. -/
def Both (A B : α → Prop) : α → Prop := fun x => A x ∧ B x

/-- `T` is valid for `F`: every point of `F` is in `T`. -/
def ValidFor (F T : α → Prop) : Prop := ∀ x, F x → T x

/-- `T` is valid below `c`: every point of `F` with value below `c` is in `T`. -/
def ValidBelow (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) : Prop :=
  ∀ x, F x → f x < c → T x

/-- `T` is valid up to `c`: the same with `f x ≤ c` (stronger than `ValidBelow`). -/
def ValidUpTo (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) : Prop :=
  ∀ x, F x → f x ≤ c → T x

/-- "Valid below c" is "valid for the points of F below c": every theorem on `ValidFor`
with any `F` is also one on `ValidBelow`. -/
theorem validBelow_iff (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) :
    ValidBelow f F c T ↔ ValidFor (fun x => F x ∧ f x < c) T :=
  ⟨fun h x hx => h x hx.1 hx.2, fun h x h1 h2 => h x ⟨h1, h2⟩⟩

theorem validBelow_of_validFor {f : α → Rat} {F : α → Prop} {T : α → Prop} (c : Rat)
    (h : ValidFor F T) : ValidBelow f F c T := fun x hx _ => h x hx

theorem validBelow_of_validUpTo {f : α → Rat} {F : α → Prop} {c : Rat} {T : α → Prop}
    (h : ValidUpTo f F c T) : ValidBelow f F c T := fun x hx hc => h x hx (Rat.le_of_lt hc)

/-- NodeBound.lean, copied. -/
theorem max_of_bounds (f : α → Rat) (B : α → Prop) (b₁ b₂ : Rat)
    (h₁ : IsBound f B b₁) (h₂ : IsBound f B b₂) : IsBound f B (max b₁ b₂) := by
  intro x hx
  have := h₁ x hx
  have := h₂ x hx
  grind

/-- NodeBound.lean, copied. -/
theorem bound_of_sub_box (f : α → Rat) (B B' : α → Prop) (b : Rat)
    (hsub : Sub B' B) (h : IsBound f B b) : IsBound f B' b := by
  intro x hx
  exact h x (hsub x hx)

/-- NodeBound.lean, copied. -/
theorem weaker_is_a_bound (f : α → Rat) (B : α → Prop) (b c : Rat)
    (h : IsBound f B b) (hc : c ≤ b) : IsBound f B c := by
  intro x hx
  have := h x hx
  grind

/-- NodeBound.lean, copied. -/
theorem cutoff_hand_over_rule (f : α → Rat) (N T : α → Prop)
    (inherited checked cut : Rat)
    (hsub : Sub T N) (hinh : IsBound f N inherited) (hchk : IsBound f T checked)
    (hbelow : inherited < cut) :
    IsBound f T (min cut (max inherited checked)) ∧
      inherited ≤ min cut (max inherited checked) := by
  refine ⟨?_, by grind⟩
  apply weaker_is_a_bound f T (max inherited checked) _ _ (by grind)
  exact max_of_bounds f T inherited checked (bound_of_sub_box f N T inherited hsub hinh) hchk

/-! ## N1. A valid tightening keeps the optimum -/

/-- N1, `T` valid for `F`: `F ∧ T = F`. -/
theorem N1_validFor_same_set {F T : α → Prop} (h : ValidFor F T) : Both F T = F := by
  funext x
  exact propext ⟨fun hx => hx.1, fun hx => ⟨hx, h x hx⟩⟩

/-- N1 (a): every point of `F` below `c` is in `F ∧ T`. -/
theorem N1a_points_below_kept {f : α → Rat} {F T : α → Prop} {c : Rat}
    (h : ValidBelow f F c T) : ∀ x, F x → f x < c → Both F T x :=
  fun x hx hc => ⟨hx, h x hx hc⟩

/-- N1 (b): the incumbent `xs` has value `c`, and `F ∧ T` has no point below `c`:
then `xs` is optimal for `F`. (`xs` itself need not be in `T`.) -/
theorem N1b_incumbent_optimal {f : α → Rat} {F T : α → Prop} {c : Rat} {xs : α}
    (h : ValidBelow f F c T) (_hF : F xs) (hc : f xs = c)
    (hnone : ∀ x, Both F T x → ¬ f x < c) : IsBound f F (f xs) := by
  intro x hx
  by_cases hb : f x < c
  · exact absurd hb (hnone x ⟨hx, h x hx hb⟩)
  · grind

/-- N1: with `x0` a minimiser over `F ∧ T`, the minimum over `F` is `min(c, f x0)`: it is a
lower bound on `F` and a point of `F` has that value. -/
theorem N1_minimum {f : α → Rat} {F T : α → Prop} {c : Rat} {xs x0 : α}
    (h : ValidBelow f F c T) (hF : F xs) (hc : f xs = c)
    (h0 : Both F T x0) (hmin : IsBound f (Both F T) (f x0)) :
    IsBound f F (min c (f x0)) ∧ ∃ x, F x ∧ f x = min c (f x0) := by
  constructor
  · intro x hx
    by_cases hb : f x < c
    · have := hmin x ⟨hx, h x hx hb⟩
      grind
    · grind
  · by_cases hb : f x0 < c
    · exact ⟨x0, h0.1, by grind⟩
    · exact ⟨xs, hF, by grind⟩

/-- N1, the code's cutoff `c` may lie BELOW the incumbent's value (gap or step cutoff): what
is proved is then only "no point of `F` below `c`": the incumbent is optimal within
`f xs − c`. -/
theorem N1_cutoff_below_incumbent {f : α → Rat} {F T : α → Prop} {c : Rat} {xs : α}
    (h : ValidBelow f F c T) (hnone : ∀ x, Both F T x → ¬ f x < c) :
    IsBound f F c ∧ IsBound f F (f xs - (f xs - c)) := by
  have hb : IsBound f F c := by
    intro x hx
    by_cases hb : f x < c
    · exact absurd hb (hnone x ⟨hx, h x hx hb⟩)
    · grind
  exact ⟨hb, weaker_is_a_bound f F c _ hb (by grind)⟩

/-! ## N2. Intersections, later cutoffs, stale snapshots -/

theorem N2_both_validFor {F T₁ T₂ : α → Prop} (h₁ : ValidFor F T₁) (h₂ : ValidFor F T₂) :
    ValidFor F (Both T₁ T₂) := fun x hx => ⟨h₁ x hx, h₂ x hx⟩

theorem N2_both_validBelow {f : α → Rat} {F T₁ T₂ : α → Prop} {c : Rat}
    (h₁ : ValidBelow f F c T₁) (h₂ : ValidBelow f F c T₂) :
    ValidBelow f F c (Both T₁ T₂) := fun x hx hc => ⟨h₁ x hx hc, h₂ x hx hc⟩

/-- N2: a later, better cutoff `c' ≤ c` keeps the earlier tightenings. -/
theorem N2_later_cutoff {f : α → Rat} {F T : α → Prop} {c c' : Rat}
    (h : ValidBelow f F c T) (hc : c' ≤ c) : ValidBelow f F c' T :=
  fun x hx hx' => h x hx (by grind)

/-- N2: two tightenings made with different cutoffs are together valid below the smaller. -/
theorem N2_two_cutoffs {f : α → Rat} {F T₁ T₂ : α → Prop} {c₁ c₂ : Rat}
    (h₁ : ValidBelow f F c₁ T₁) (h₂ : ValidBelow f F c₂ T₂) :
    ValidBelow f F (min c₁ c₂) (Both T₁ T₂) :=
  N2_both_validBelow (N2_later_cutoff h₁ (by grind)) (N2_later_cutoff h₂ (by grind))

/-- N2: a looser box is valid (an older snapshot of G). -/
theorem N2_looser {F T T' : α → Prop} (h : ValidFor F T) (hs : Sub T T') : ValidFor F T' :=
  fun x hx => hs x (h x hx)

theorem N2_looser_below {f : α → Rat} {F T T' : α → Prop} {c : Rat}
    (h : ValidBelow f F c T) (hs : Sub T T') : ValidBelow f F c T' :=
  fun x hx hc => hs x (h x hx hc)

/-- N2, mixed: `T₁` valid for `F`, `T₂` valid below `c`: the intersection is valid below `c`. -/
theorem N2_mixed {f : α → Rat} {F T₁ T₂ : α → Prop} {c : Rat}
    (h₁ : ValidFor F T₁) (h₂ : ValidBelow f F c T₂) : ValidBelow f F c (Both T₁ T₂) :=
  N2_both_validBelow (validBelow_of_validFor c h₁) h₂

end Boxes

/-- N2, the counterexample: points 0, 1, 2 with `f x = x`, `c = 1`, `T₁` everything,
`T₂ = {x ≤ 0}` (valid below 1). The feasible points 1 (value exactly `c`) and 2 (value above
`c`) are outside `T₁ ∧ T₂`: the global bounds must not judge whether a point is feasible. -/
theorem N2_global_bounds_are_no_feasibility_test :
    ∃ (f : Int → Rat) (F T₁ T₂ : Int → Prop) (c : Rat),
      ValidFor F T₁ ∧ ValidBelow f F c T₂ ∧ ValidBelow f F c (Both T₁ T₂) ∧
      ¬ ValidFor F (Both T₁ T₂) ∧
      (∃ x, F x ∧ f x = c ∧ ¬ Both T₁ T₂ x) ∧ (∃ x, F x ∧ c < f x ∧ ¬ Both T₁ T₂ x) := by
  have h1 : ValidFor (fun x : Int => 0 ≤ x ∧ x ≤ 2) (fun _ => True) := fun _ _ => trivial
  have h2 : ValidBelow (fun x : Int => (x : Rat)) (fun x : Int => 0 ≤ x ∧ x ≤ 2) 1
      (fun x => x ≤ 0) := by
    intro x _ hc
    have hc' : (x : Rat) < ((1 : Int) : Rat) := by simpa using hc
    have := Rat.intCast_lt_intCast.mp hc'
    omega
  refine ⟨fun x => (x : Rat), fun x => 0 ≤ x ∧ x ≤ 2, fun _ => True, fun x => x ≤ 0, 1,
    h1, h2, N2_mixed h1 h2, ?_, ⟨1, by omega, by simp, ?_⟩, ⟨2, by omega, by grind, ?_⟩⟩
  · intro h
    have := (h 1 (by omega)).2
    omega
  · intro h; have := h.2; omega
  · intro h; have := h.2; omega

/-! ## Floors (copied from BoundTightening.lean) -/

/-- f is the floor of q. -/
def IsFloor (f : Int) (q : Rat) : Prop := (f : Rat) ≤ q ∧ q < (f : Rat) + 1

theorem int_le_of_lt_add_one {z f : Int} (h : (z : Rat) < (f : Rat) + 1) : z ≤ f := by
  have h1 : ((z : Int) : Rat) < ((f + 1 : Int) : Rat) := by
    rw [Rat.intCast_add]; exact h
  have := Rat.intCast_lt_intCast.mp h1
  omega

theorem floor_round_valid (z f : Int) (v v' ε : Rat)
    (hz : (z : Rat) ≤ v) (hv : v - ε ≤ v') (hf : IsFloor f (v' + ε)) : z ≤ f := by
  apply int_le_of_lt_add_one
  have := hf.2
  grind

theorem mul_div_cancel_of_ne {a y : Rat} (ha : a ≠ 0) : a * (y / a) = y := by
  grind

/-- A quotient bound: `a·w ≤ q` with `a > 0` gives `w ≤ q / a`. -/
theorem le_div_of_mul_le {a w q : Rat} (ha : 0 < a) (h : a * w ≤ q) : w ≤ q / a := by
  have e := mul_div_cancel_of_ne (y := q) (show a ≠ 0 by grind)
  by_cases hw : w ≤ q / a
  · exact hw
  · have := Rat.mul_pos ha (show 0 < w - q / a by grind)
    grind

/-- ImpliedFreeColumns.lean, `implied_upper_pos` (statement copied). -/
theorem implied_upper_pos {a x R ru L' : Rat} (ha : 0 < a) (hrow : a * x + R ≤ ru)
    (hL : L' ≤ R) : x ≤ (ru - L') / a :=
  le_div_of_mul_le ha (by grind)

/-! ## N3. Root propagation -/

/-- N3: whatever the rows (a set `R` containing `F`) imply on a box `B` valid for `F` is valid
for `F`. With `F ∧ {f < c}` in place of `F` (`validBelow_iff`) the same holds below `c`. -/
theorem N3_implied_is_valid {α : Type} {F R B T : α → Prop} (hR : Sub F R)
    (hB : ValidFor F B) (himp : ∀ x, R x → B x → T x) : ValidFor F T :=
  fun x hx => himp x (hR x hx) (hB x hx)

/-- N3 on a box valid only below `c`: the derived bound is valid below `c` (not for `F`). -/
theorem N3_implied_is_valid_below {α : Type} {f : α → Rat} {F R B T : α → Prop} {c : Rat}
    (hR : Sub F R) (hB : ValidBelow f F c B) (himp : ∀ x, R x → B x → T x) :
    ValidBelow f F c T :=
  fun x hx hc => himp x (hR x hx) (hB x hx hc)

/-- N3 for one row `a·x_j + rest ≤ ru`, `a > 0`, `rest ≥ L` on the box: the bound
`(ru − L)/a` is valid, and for an integer column so is its floor, with any tolerance
`ε ≥ 0` added before the floor. -/
theorem N3_row_upper {α : Type} {F B : α → Prop} (col rest : α → Rat) (a ru L ε : Rat)
    (v : Int) (ha : 0 < a) (hrow : ∀ x, F x → a * col x + rest x ≤ ru)
    (hB : ValidFor F B) (hL : ∀ x, B x → L ≤ rest x) (hε : 0 ≤ ε)
    (hint : ∀ x, F x → ∃ k : Int, col x = (k : Rat)) (hv : IsFloor v ((ru - L) / a + ε)) :
    ValidFor F (fun x => col x ≤ (ru - L) / a) ∧ ValidFor F (fun x => col x ≤ (v : Rat)) := by
  have h1 : ValidFor F (fun x => col x ≤ (ru - L) / a) :=
    fun x hx => implied_upper_pos ha (hrow x hx) (hL x (hB x hx))
  refine ⟨h1, fun x hx => ?_⟩
  obtain ⟨k, hk⟩ := hint x hx
  have h2 := h1 x hx
  simp only [hk] at h2 ⊢
  exact Rat.intCast_le_intCast.mpr
    (floor_round_valid k v ((ru - L) / a) ((ru - L) / a) ε h2 (by grind) hv)

/-- N3, the example of row TRE-01.3: `2x + 3y ≤ 6` on [0, 10]²: the implied bounds are
`(6 − 3·0)/2 = 3` and `(6 − 2·0)/3 = 2`, they hold at every rational point, their floors are
3 and 2, every integer point of the row in the box is inside, and both are attained. -/
theorem N3_example :
    ((6 - 3 * 0 : Rat) / 2 = 3 ∧ (6 - 2 * 0 : Rat) / 3 = 2) ∧
    IsFloor 3 ((6 - 3 * 0 : Rat) / 2) ∧ IsFloor 2 ((6 - 2 * 0 : Rat) / 3) ∧
    (∀ x y : Rat, 0 ≤ x → 0 ≤ y → 2 * x + 3 * y ≤ 6 → x ≤ 3 ∧ y ≤ 2) ∧
    (∀ x y : Int, 0 ≤ x → x ≤ 10 → 0 ≤ y → y ≤ 10 → 2 * x + 3 * y ≤ 6 → x ≤ 3 ∧ y ≤ 2) ∧
    (2 * (3 : Int) + 3 * 0 ≤ 6 ∧ 2 * (0 : Int) + 3 * 2 ≤ 6) := by
  refine ⟨⟨by grind, by grind⟩, ⟨by grind, by grind⟩, ⟨by grind, by grind⟩, ?_, ?_, by decide⟩
  · intro x y hx hy h
    constructor <;> grind
  · intro x y _ _ _ _ h
    omega

/-! # 2. The program and weak duality: copied verbatim from `NodeReach.lean`
(itself from `LoopBound.lean` / `DualBound.lean`) -/

/-! ## Sums and vectors (copied helpers) -/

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

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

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

/-- The exchange of sums: `Σ_i r_i·(Σ_j A_ij·x_j) = Σ_j (Σ_i A_ij·r_i)·x_j`. -/
theorem sumN_exchange : ∀ (m n : Nat) (A : Fin m → Fin n → Rat) (r : Fin m → Rat)
    (x : Fin n → Rat),
    sumN m (fun i => r i * sumN n (fun j => A i j * x j)) =
    sumN n (fun j => sumN m (fun i => A i j * r i) * x j) := by
  intro m
  induction m with
  | zero =>
    intro n A r x
    have h := sumN_mul n 0 x
    simp only [sumN]
    grind
  | succ m ih =>
    intro n A r x
    have h := ih n (fun i => A i.castSucc) (fun i => r i.castSucc) x
    simp only [sumN]
    rw [h]
    have e : (fun j => (sumN m (fun i => A i.castSucc j * r i.castSucc) +
        A (Fin.last m) j * r (Fin.last m)) * x j) =
        (fun j => sumN m (fun i => A i.castSucc j * r i.castSucc) * x j +
          r (Fin.last m) * (A (Fin.last m) j * x j)) := by
      funext j; grind
    rw [e, sumN_add, sumN_mul]

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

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


/-! ## The program and the function under study -/

/-- A linear program `min cᵀx + c0`, `xl ≤ x ≤ xu`, `rl ≤ A·x ≤ ru`. -/
structure LP (m n : Nat) where
  c : Fin n → Rat
  c0 : Rat
  A : Fin m → Fin n → Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat

variable {m n : Nat}

/-- `Feasible P x`: every present column bound and every present row bound holds at `x`. -/
def Feasible (P : LP m n) (x : Fin n → Rat) : Prop :=
  (∀ j, (∀ l, P.xl j = some l → l ≤ x j) ∧ (∀ u, P.xu j = some u → x j ≤ u)) ∧
  (∀ i, (∀ l, P.rl i = some l → l ≤ dot (P.A i) x) ∧ (∀ u, P.ru i = some u → dot (P.A i) x ≤ u))

/-- The objective `cᵀx + c0`. -/
def obj (P : LP m n) (x : Fin n → Rat) : Rat := dot P.c x + P.c0

/-- Reduced costs `d y j = c_j − Σ_i A_ij · y_i`. -/
def d (P : LP m n) (y : Fin m → Rat) (j : Fin n) : Rat :=
  P.c j - sumN m (fun i => P.A i j * y i)

/-- One term: a positive multiplier leans on the lower bound, a negative one on the upper
bound, a zero multiplier needs no bound; a needed bound that is missing gives no term. -/
def term (t : Rat) (lo hi : Option Rat) : Option Rat :=
  if 0 < t then (match lo with | some l => some (t * l) | none => none)
  else if t < 0 then (match hi with | some u => some (t * u) | none => none)
  else some 0

/-- Sum of two optional numbers, `none` if either is `none`. -/
def optAdd : Option Rat → Option Rat → Option Rat
  | some a, some b => some (a + b)
  | _, _ => none

/-- Sum of `n` optional terms, `none` as soon as one term is `none`. -/
def optSum : (n : Nat) → (Fin n → Option Rat) → Option Rat
  | 0, _ => some 0
  | n + 1, f => optAdd (optSum n (fun i => f i.castSucc)) (f (Fin.last n))

/-- The bound with column multipliers `e` in place of the reduced costs. -/
def boundWith (P : LP m n) (y : Fin m → Rat) (e : Fin n → Rat) : Option Rat :=
  optAdd (optAdd (some P.c0) (optSum m (fun i => term (y i) (P.rl i) (P.ru i))))
    (optSum n (fun j => term (e j) (P.xl j) (P.xu j)))

/-- The dual bound: `c0 + Σ_i term (y i) (rl i) (ru i) + Σ_j term (d y j) (xl j) (xu j)`. -/
def dualBound (P : LP m n) (y : Fin m → Rat) : Option Rat :=
  optAdd (optAdd (some P.c0) (optSum m (fun i => term (y i) (P.rl i) (P.ru i))))
    (optSum n (fun j => term (d P y j) (P.xl j) (P.xu j)))

theorem boundWith_d (P : LP m n) (y : Fin m → Rat) : boundWith P y (d P y) = dualBound P y :=
  rfl

/-! ## Lemmas on the optional sums -/

theorem optAdd_eq_some {a b : Option Rat} {s : Rat} :
    optAdd a b = some s ↔ ∃ x z, a = some x ∧ b = some z ∧ s = x + z := by
  cases a <;> cases b <;> simp [optAdd] <;> grind

theorem optAdd_eq_none {a b : Option Rat} : optAdd a b = none ↔ a = none ∨ b = none := by
  cases a <;> cases b <;> simp [optAdd]

theorem optSum_of_all : ∀ (n : Nat) (f : Fin n → Option Rat) (g : Fin n → Rat),
    (∀ j, f j = some (g j)) → optSum n f = some (sumN n g) := by
  intro n
  induction n with
  | zero => intro f g _; rfl
  | succ n ih =>
    intro f g h
    simp only [optSum, sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc),
      h (Fin.last n)]
    rfl

theorem optSum_isSome : ∀ (n : Nat) (f : Fin n → Option Rat) (s : Rat),
    optSum n f = some s → ∀ j, ∃ v, f j = some v := by
  intro n
  induction n with
  | zero => intro f s _ j; exact j.elim0
  | succ n ih =>
    intro f s h j
    simp only [optSum] at h
    obtain ⟨a, b, ha, hb, _⟩ := optAdd_eq_some.mp h
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · exact ih (fun i => f i.castSucc) a ha k
    · exact ⟨b, hb⟩

/-- `optSum n f = some s` exactly when every term is present and `s` is their sum. -/
theorem optSum_some {n : Nat} {f : Fin n → Option Rat} {s : Rat} (h : optSum n f = some s) :
    ∃ g : Fin n → Rat, (∀ j, f j = some (g j)) ∧ s = sumN n g := by
  have hall := optSum_isSome n f s h
  have hg : ∀ j, f j = some ((f j).getD 0) := by
    intro j
    obtain ⟨v, hv⟩ := hall j
    rw [hv]; rfl
  refine ⟨fun j => (f j).getD 0, hg, ?_⟩
  have := optSum_of_all n f _ hg
  rw [h] at this
  exact Option.some.inj this

theorem optSum_none_iff {n : Nat} {f : Fin n → Option Rat} :
    optSum n f = none ↔ ∃ j, f j = none := by
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have hg : ∀ j, f j = some ((f j).getD 0) := by
      intro j
      cases hj : f j with
      | none => exact absurd ⟨j, hj⟩ hn
      | some v => rfl
    rw [optSum_of_all n f _ hg] at h
    cases h
  · rintro ⟨j, hj⟩
    cases hs : optSum n f with
    | none => rfl
    | some s =>
      obtain ⟨v, hv⟩ := optSum_isSome n f s hs j
      rw [hj] at hv
      cases hv

/-- `boundWith` is `some b` exactly when every term is present, and then `b` is the sum. -/
theorem boundWith_some {P : LP m n} {y : Fin m → Rat} {e : Fin n → Rat} {b : Rat}
    (h : boundWith P y e = some b) :
    ∃ (gr : Fin m → Rat) (gc : Fin n → Rat),
      (∀ i, term (y i) (P.rl i) (P.ru i) = some (gr i)) ∧
      (∀ j, term (e j) (P.xl j) (P.xu j) = some (gc j)) ∧
      b = P.c0 + sumN m gr + sumN n gc := by
  unfold boundWith at h
  obtain ⟨a, z, ha, hz, hb⟩ := optAdd_eq_some.mp h
  obtain ⟨a1, a2, h1, h2, ha'⟩ := optAdd_eq_some.mp ha
  obtain ⟨gr, hgr, hs1⟩ := optSum_some h2
  obtain ⟨gc, hgc, hs2⟩ := optSum_some hz
  cases h1
  exact ⟨gr, gc, hgr, hgc, by rw [hb, ha', hs1, hs2]⟩

theorem boundWith_of_all {P : LP m n} {y : Fin m → Rat} {e : Fin n → Rat}
    (gr : Fin m → Rat) (gc : Fin n → Rat)
    (hr : ∀ i, term (y i) (P.rl i) (P.ru i) = some (gr i))
    (hc : ∀ j, term (e j) (P.xl j) (P.xu j) = some (gc j)) :
    boundWith P y e = some (P.c0 + sumN m gr + sumN n gc) := by
  unfold boundWith
  rw [optSum_of_all m _ gr hr, optSum_of_all n _ gc hc]
  rfl

theorem dualBound_some {P : LP m n} {y : Fin m → Rat} {b : Rat}
    (h : dualBound P y = some b) :
    ∃ (gr : Fin m → Rat) (gc : Fin n → Rat),
      (∀ i, term (y i) (P.rl i) (P.ru i) = some (gr i)) ∧
      (∀ j, term (d P y j) (P.xl j) (P.xu j) = some (gc j)) ∧
      b = P.c0 + sumN m gr + sumN n gc :=
  boundWith_some (e := d P y) h

theorem dualBound_of_all {P : LP m n} {y : Fin m → Rat}
    (gr : Fin m → Rat) (gc : Fin n → Rat)
    (hr : ∀ i, term (y i) (P.rl i) (P.ru i) = some (gr i))
    (hc : ∀ j, term (d P y j) (P.xl j) (P.xu j) = some (gc j)) :
    dualBound P y = some (P.c0 + sumN m gr + sumN n gc) :=
  boundWith_of_all (e := d P y) gr gc hr hc

/-! ## Lemmas on one term -/

theorem term_eq_none_iff (t : Rat) (lo hi : Option Rat) :
    term t lo hi = none ↔ (0 < t ∧ lo = none) ∨ (t < 0 ∧ hi = none) := by
  unfold term
  by_cases h1 : 0 < t
  · rw [ite_pos h1]
    cases lo <;> simp <;> grind
  · rw [ite_neg h1]
    by_cases h2 : t < 0
    · rw [ite_pos h2]
      cases hi <;> simp <;> grind
    · rw [ite_neg h2]; simp; grind

/-! ## A. Weak duality -/

/-- A. `term_le`: a present term never exceeds `t · s` for `s` within the present bounds. -/
theorem term_le {t s v : Rat} {lo hi : Option Rat} (h : term t lo hi = some v)
    (hlo : ∀ l, lo = some l → l ≤ s) (hhi : ∀ u, hi = some u → s ≤ u) : v ≤ t * s := by
  unfold term at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases hl : lo with
    | none => rw [hl] at h; cases h
    | some l =>
      rw [hl] at h
      have hv : t * l = v := Option.some.inj h
      rw [← hv]
      exact Rat.mul_le_mul_of_nonneg_left (hlo l hl) (by grind)
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases hu : hi with
      | none => rw [hu] at h; cases h
      | some u =>
        rw [hu] at h
        have hv : t * u = v := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hhi u hu) (show 0 ≤ -t by grind)
        rw [← hv]
        grind
    · rw [ite_neg h2] at h
      have hv : (0 : Rat) = v := Option.some.inj h
      have : t = 0 := by grind
      rw [← hv, this]; grind

/-- A. `gap_identity`: for every `y` and every `x`,
`cᵀx = Σ_i y_i·(A·x)_i + Σ_j d_j(y)·x_j`. -/
theorem gap_identity (P : LP m n) (y : Fin m → Rat) (x : Fin n → Rat) :
    dot P.c x = sumN m (fun i => y i * dot (P.A i) x) + sumN n (fun j => d P y j * x j) := by
  have ex := sumN_exchange m n P.A y x
  have e : (fun j => d P y j * x j) =
      (fun j => P.c j * x j + (-1) * (sumN m (fun i => P.A i j * y i) * x j)) := by
    funext j; unfold d; grind
  rw [e, sumN_add, sumN_mul]
  unfold dot
  rw [ex]
  grind

/-- D (stated here because weak duality is its special case). `boundWith_le`: if
`boundWith y e = some b` and `x` is feasible, then
`b ≤ cᵀx + c0 + Σ_j (e_j − d_j(y))·x_j`. -/
theorem boundWith_le {P : LP m n} {y : Fin m → Rat} {e : Fin n → Rat} {b : Rat}
    {x : Fin n → Rat} (h : boundWith P y e = some b) (hx : Feasible P x) :
    b ≤ dot P.c x + P.c0 + sumN n (fun j => (e j - d P y j) * x j) := by
  obtain ⟨gr, gc, hgr, hgc, hb⟩ := boundWith_some h
  have hr : ∀ i, gr i ≤ y i * dot (P.A i) x := fun i =>
    term_le (hgr i) (hx.2 i).1 (hx.2 i).2
  have hc : ∀ j, gc j ≤ e j * x j := fun j =>
    term_le (hgc j) (hx.1 j).1 (hx.1 j).2
  have s1 := sumN_le m _ _ hr
  have s2 := sumN_le n _ _ hc
  have gap := gap_identity P y x
  have split : sumN n (fun j => e j * x j) =
      sumN n (fun j => d P y j * x j) + sumN n (fun j => (e j - d P y j) * x j) := by
    rw [← sumN_add]; congr 1; funext j; grind
  grind

/-- A. `weak_duality`: for every `y`, a present dual bound is at most the objective of every
feasible point. -/
theorem weak_duality {P : LP m n} {y : Fin m → Rat} {b : Rat} {x : Fin n → Rat}
    (h : dualBound P y = some b) (hx : Feasible P x) : b ≤ dot P.c x + P.c0 := by
  have := boundWith_le (e := d P y) h hx
  have hz : (fun j => (d P y j - d P y j) * x j) = (fun _ => (0 : Rat)) := by
    funext j; grind
  rw [hz, sumN_zero] at this
  grind


/-! # 3. N4: reduced-cost fixing with a cutoff -/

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

/-- Weak duality, sharpened by one column: what column `j` adds above its own term. -/
theorem weak_duality_column {P : LP m n} {y : Fin m → Rat} {z g : Rat} {x : Fin n → Rat}
    (h : dualBound P y = some z) (hx : Feasible P x) (j : Fin n)
    (hg : term (d P y j) (P.xl j) (P.xu j) = some g) :
    z + (d P y j * x j - g) ≤ obj P x := by
  obtain ⟨gr, gc, hgr, hgc, hb⟩ := dualBound_some h
  have hr : ∀ i, gr i ≤ y i * dot (P.A i) x := fun i =>
    term_le (hgr i) (hx.2 i).1 (hx.2 i).2
  have hc : ∀ k, gc k ≤ d P y k * x k := fun k =>
    term_le (hgc k) (hx.1 k).1 (hx.1 k).2
  have s1 := sumN_le m _ _ hr
  have s2 := sumN_le_slack n _ _ j hc
  have gap := gap_identity P y x
  have e : gc j = g := by
    have := hgc j
    rw [hg] at this
    exact (Option.some.inj this).symm
  unfold obj
  grind

/-- N4, the inequality at the lower bound: ANY multipliers `y`, `z = dualBound P y`,
`d_j > 0`, `l` the lower bound column `j` had in `P` (the bound its term in `z` was taken
at): `z + d_j·(x_j − l) ≤ f x` at every point of the box that satisfies the rows. -/
theorem N4_inequality_lower {P : LP m n} {y : Fin m → Rat} {z l : Rat} {x : Fin n → Rat}
    (h : dualBound P y = some z) (hx : Feasible P x) (j : Fin n) (hd : 0 < d P y j)
    (hl : P.xl j = some l) : z + d P y j * (x j - l) ≤ obj P x := by
  have hg : term (d P y j) (P.xl j) (P.xu j) = some (d P y j * l) := by
    unfold term; rw [ite_pos hd, hl]
  have := weak_duality_column h hx j hg
  grind

/-- N4, the mirror at the upper bound: `z + (−d_j)·(u − x_j) ≤ f x` for `d_j < 0`. -/
theorem N4_inequality_upper {P : LP m n} {y : Fin m → Rat} {z u : Rat} {x : Fin n → Rat}
    (h : dualBound P y = some z) (hx : Feasible P x) (j : Fin n) (hd : d P y j < 0)
    (hu : P.xu j = some u) : z + -(d P y j) * (u - x j) ≤ obj P x := by
  have hg : term (d P y j) (P.xl j) (P.xu j) = some (d P y j * u) := by
    unfold term; rw [ite_neg (by grind), ite_pos hd, hu]
  have := weak_duality_column h hx j hg
  grind

/-- N4: a point below the cutoff has `x_j − l < (cutoff − z)/d_j`. -/
theorem N4_strict_room {P : LP m n} {y : Fin m → Rat} {z l c : Rat} {x : Fin n → Rat}
    (h : dualBound P y = some z) (hx : Feasible P x) (j : Fin n) (hd : 0 < d P y j)
    (hl : P.xl j = some l) (hc : obj P x < c) : x j - l < (c - z) / d P y j := by
  have h1 := N4_inequality_lower h hx j hd hl
  have e := mul_div_cancel_of_ne (y := c - z) (show d P y j ≠ 0 by grind)
  by_cases hw : x j - l < (c - z) / d P y j
  · exact hw
  · have := Rat.mul_nonneg (Rat.le_of_lt hd) (show 0 ≤ (x j - l) - (c - z) / d P y j by grind)
    grind

/-- The arithmetic of the room: `D` the reduced cost used (at most the true one `dj`), `zu` the
bound used (at most `t·D` above the true `z`), `t` the number added before the floor. -/
theorem room_arith {z zu dj D t w v c : Rat} {room : Int} (hD : 0 < D) (hDd : D ≤ dj)
    (hw : 0 ≤ w) (hineq : z + dj * w ≤ v) (hv : v ≤ c) (hz : zu ≤ z + t * D)
    (hf : IsFloor room ((c - zu) / D + t)) : w < (room : Rat) + 1 := by
  have h1 := Rat.mul_nonneg (show 0 ≤ dj - D by grind) hw
  have h2 : D * (w - t) ≤ c - zu := by grind
  have h3 := le_div_of_mul_le hD h2
  have := hf.2
  grind

/-- N4, the rule at the lower bound, in the generality the code needs. The rule
`x_j ≤ l' + floor((c − zu)/D + t)` is valid for every point of `F` with `f x ≤ c` (so also
below `c`) when
* `z = dualBound P y` for some multipliers `y`, and every point of `F` worth having
  (`f x ≤ c`) lies in the LP `P` that gave `z` (rows and ALL column bounds of `P`);
* the current bound `l'` is NOT below the bound `l` the LP had;
* the reduced cost used, `D`, is positive and at most the true `d_j`;
* the bound used, `zu`, exceeds `z` by at most `t·D` (`t = 1e-9` in the code). -/
theorem N4_rule_lower {P : LP m n} {y : Fin m → Rat} {z zu D t c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {l l' room : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → obj P x ≤ c → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some (l : Rat)) (hll : l ≤ l') (hD : 0 < D) (hDd : D ≤ d P y j)
    (hz : zu ≤ z + t * D) (hf : IsFloor room ((c - zu) / D + t)) :
    ValidUpTo (obj P) F c (fun x => x j ≤ ((l' + room : Int) : Rat)) := by
  intro x hx hc
  have hP := hF x hx hc
  have h1 := N4_inequality_lower h hP j (by grind) hl
  have h2 := (hP.1 j).1 _ hl
  have h3 := room_arith hD hDd (show 0 ≤ x j - (l : Rat) by grind) h1 hc hz hf
  obtain ⟨k, hk⟩ := hint x hx
  show x j ≤ ((l' + room : Int) : Rat)
  rw [hk] at h3 ⊢
  apply Rat.intCast_le_intCast.mpr
  have h4 : ((k - l : Int) : Rat) < (room : Rat) + 1 := by rw [Rat.intCast_sub]; exact h3
  have := int_le_of_lt_add_one h4
  omega

/-- N4, the mirror at the upper bound: `x_j ≥ u' − floor((c − zu)/D + t)`, `u' ≤ u`,
`0 < D ≤ −d_j`. -/
theorem N4_rule_upper {P : LP m n} {y : Fin m → Rat} {z zu D t c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {u u' room : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → obj P x ≤ c → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hu : P.xu j = some (u : Rat)) (huu : u' ≤ u) (hD : 0 < D) (hDd : D ≤ -(d P y j))
    (hz : zu ≤ z + t * D) (hf : IsFloor room ((c - zu) / D + t)) :
    ValidUpTo (obj P) F c (fun x => ((u' - room : Int) : Rat) ≤ x j) := by
  intro x hx hc
  have hP := hF x hx hc
  have h1 := N4_inequality_upper h hP j (by grind) hu
  have h2 := (hP.1 j).2 _ hu
  have h3 := room_arith hD hDd (show 0 ≤ (u : Rat) - x j by grind) h1 hc hz hf
  obtain ⟨k, hk⟩ := hint x hx
  show ((u' - room : Int) : Rat) ≤ x j
  rw [hk] at h3 ⊢
  apply Rat.intCast_le_intCast.mpr
  have h4 : ((u - k : Int) : Rat) < (room : Rat) + 1 := by rw [Rat.intCast_sub]; exact h3
  have := int_le_of_lt_add_one h4
  omega

/-- N4, the same when the LP's box is only known to hold the points STRICTLY below `c` (it
contains global bounds that are themselves valid below `c`): valid below `c`. -/
theorem N4_rule_lower_below {P : LP m n} {y : Fin m → Rat} {z zu D t c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {l l' room : Int}
    (h : dualBound P y = some z) (hF : ValidBelow (obj P) F c (Feasible P))
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some (l : Rat)) (hll : l ≤ l') (hD : 0 < D) (hDd : D ≤ d P y j)
    (hz : zu ≤ z + t * D) (hf : IsFloor room ((c - zu) / D + t)) :
    ValidBelow (obj P) F c (fun x => x j ≤ ((l' + room : Int) : Rat)) :=
  fun x hx hc => N4_rule_lower (F := fun x => F x ∧ obj P x < c) h
    (fun x hx _ => hF x hx.1 hx.2) (fun x hx => hint x hx.1) hl hll hD hDd hz hf x ⟨hx, hc⟩
    (Rat.le_of_lt hc)

theorem N4_rule_upper_below {P : LP m n} {y : Fin m → Rat} {z zu D t c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {u u' room : Int}
    (h : dualBound P y = some z) (hF : ValidBelow (obj P) F c (Feasible P))
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hu : P.xu j = some (u : Rat)) (huu : u' ≤ u) (hD : 0 < D) (hDd : D ≤ -(d P y j))
    (hz : zu ≤ z + t * D) (hf : IsFloor room ((c - zu) / D + t)) :
    ValidBelow (obj P) F c (fun x => ((u' - room : Int) : Rat) ≤ x j) :=
  fun x hx hc => N4_rule_upper (F := fun x => F x ∧ obj P x < c) h
    (fun x hx _ => hF x hx.1 hx.2) (fun x hx => hint x hx.1) hu huu hD hDd hz hf x ⟨hx, hc⟩
    (Rat.le_of_lt hc)

/-- N4 as the brief words it: exact `z`, exact `d_j`, the LP's own bound, no tolerance:
valid below the cutoff AND for `f x ≤ cutoff`. -/
theorem N4_rule_exact {P : LP m n} {y : Fin m → Rat} {z c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {l room : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some (l : Rat)) (hd : 0 < d P y j)
    (hf : IsFloor room ((c - z) / d P y j)) :
    ValidBelow (obj P) F c (fun x => x j ≤ ((l + room : Int) : Rat)) ∧
    ValidUpTo (obj P) F c (fun x => x j ≤ ((l + room : Int) : Rat)) := by
  have hU := N4_rule_lower (zu := z) (t := 0) (D := d P y j) (l' := l) (c := c) h
    (fun x hx _ => hF x hx) hint hl (Int.le_refl l) hd Rat.le_refl (by grind)
    (by rw [Rat.add_zero]; exact hf)
  exact ⟨validBelow_of_validUpTo hU, hU⟩

/-- N4, the tolerance: with `t ≥ 0` added before the floor the room is not smaller, so the box
is looser, so it stays valid (N2). -/
theorem N4_tolerance_only_loosens {α : Type} {f : α → Rat} {F : α → Prop} {c q t : Rat}
    {col : α → Rat} {l r₀ r₁ : Int} (ht : 0 ≤ t) (h₀ : IsFloor r₀ q) (h₁ : IsFloor r₁ (q + t))
    (hv : ValidBelow f F c (fun x => col x ≤ ((l + r₀ : Int) : Rat))) :
    r₀ ≤ r₁ ∧ ValidBelow f F c (fun x => col x ≤ ((l + r₁ : Int) : Rat)) := by
  have hr : r₀ ≤ r₁ := int_le_of_lt_add_one (by have := h₀.1; have := h₁.2; grind)
  refine ⟨hr, N2_looser_below hv ?_⟩
  intro x hx
  have : ((l + r₀ : Int) : Rat) ≤ ((l + r₁ : Int) : Rat) :=
    Rat.intCast_le_intCast.mpr (by omega)
  show col x ≤ _
  have hx' : col x ≤ ((l + r₀ : Int) : Rat) := hx
  grind

/-- N4, the bound of the LP is not an integer: the floor is taken of the SUM `l + room`. -/
theorem N4_rule_fractional_bound {P : LP m n} {y : Fin m → Rat} {z l c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {v : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some l) (hd : 0 < d P y j)
    (hf : IsFloor v (l + (c - z) / d P y j)) :
    ValidBelow (obj P) F c (fun x => x j ≤ (v : Rat)) := by
  intro x hx hc
  have h1 := N4_strict_room h (hF x hx) j hd hl hc
  obtain ⟨k, hk⟩ := hint x hx
  show x j ≤ (v : Rat)
  rw [hk] at h1 ⊢
  apply Rat.intCast_le_intCast.mpr
  apply int_le_of_lt_add_one
  have := hf.2
  grind

/-! ### Rows valid for F may be added (cuts of the root LP) -/

/-- `P` with one more row `lo ≤ a·x ≤ hi` (a cut), as the last row. -/
def addRow (P : LP m n) (a : Fin n → Rat) (lo hi : Option Rat) : LP (m + 1) n :=
  { c := P.c, c0 := P.c0, xl := P.xl, xu := P.xu
    A := fun i => if h : i.val < m then P.A ⟨i.val, h⟩ else a
    rl := fun i => if h : i.val < m then P.rl ⟨i.val, h⟩ else lo
    ru := fun i => if h : i.val < m then P.ru ⟨i.val, h⟩ else hi }

/-- N4, cuts: a cut that holds at every point of `F` leaves `F` inside the LP, and the
objective is the same function; apply it once per cut. -/
theorem N4_cut_keeps_points {P : LP m n} {F : (Fin n → Rat) → Prop} {a : Fin n → Rat}
    {lo hi : Option Rat} (hF : ∀ x, F x → Feasible P x)
    (hcut : ∀ x, F x → (∀ l, lo = some l → l ≤ dot a x) ∧ (∀ u, hi = some u → dot a x ≤ u)) :
    (∀ x, F x → Feasible (addRow P a lo hi) x) ∧ ∀ x, obj (addRow P a lo hi) x = obj P x := by
  refine ⟨fun x hx => ⟨(hF x hx).1, fun i => ?_⟩, fun x => rfl⟩
  by_cases h : i.val < m
  · simpa [addRow, h] using (hF x hx).2 ⟨i.val, h⟩
  · simpa [addRow, h] using hcut x hx

/-- N4, cuts: the rule with `z` and `d` of ANY LP `Q` (the root LP with its cuts) that has the
objective of `P` and holds every point of `F` is valid for `F` in `P`'s objective. -/
theorem N4_rule_with_cuts {q : Nat} {P : LP m n} {Q : LP q n} {y : Fin q → Rat} {z c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {l room : Int}
    (hobj : ∀ x, obj Q x = obj P x) (hF : ∀ x, F x → Feasible Q x)
    (h : dualBound Q y = some z) (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : Q.xl j = some (l : Rat)) (hd : 0 < d Q y j)
    (hf : IsFloor room ((c - z) / d Q y j)) :
    ValidUpTo (obj P) F c (fun x => x j ≤ ((l + room : Int) : Rat)) := by
  have hU := (N4_rule_exact h hF hint hl hd hf).2
  intro x hx hc
  exact hU x hx (by rw [hobj]; exact hc)

/-! ### N4, old z and new bounds -/

/-- N4: the global lower bound moved UP from `l` to `l' ≥ l` after the LP: the inequality and
the rule with the OLD `z` and `d` and the NEW `l'` stay valid (looser than with `l`). -/
theorem N4_old_z_tighter_bound {P : LP m n} {y : Fin m → Rat} {z c : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {l l' room : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some (l : Rat)) (hll : l ≤ l') (hd : 0 < d P y j)
    (hf : IsFloor room ((c - z) / d P y j)) :
    (∀ x, F x → z + d P y j * (x j - (l' : Rat)) ≤ obj P x) ∧
    ValidUpTo (obj P) F c (fun x => x j ≤ ((l' + room : Int) : Rat)) := by
  constructor
  · intro x hx
    have h1 := N4_inequality_lower h (hF x hx) j hd hl
    have h2 : (l : Rat) ≤ (l' : Rat) := Rat.intCast_le_intCast.mpr hll
    have := Rat.mul_nonneg (Rat.le_of_lt hd) (show 0 ≤ (l' : Rat) - (l : Rat) by grind)
    grind
  · exact N4_rule_lower (zu := z) (t := 0) (D := d P y j) (c := c) h
      (fun x hx _ => hF x hx) hint hl hll hd Rat.le_refl (by grind)
      (by rw [Rat.add_zero]; exact hf)

/-- The one-column program `min x`, `l ≤ x ≤ 10`, no rows. -/
def oneCol (l : Rat) : LP 0 1 :=
  { c := fun _ => 1, c0 := 0, A := fun i => i.elim0, xl := fun _ => some l
    xu := fun _ => some 10, rl := fun i => i.elim0, ru := fun i => i.elim0 }

theorem oneCol_d (l : Rat) (y : Fin 0 → Rat) (j : Fin 1) : d (oneCol l) y j = 1 := by
  simp [d, oneCol, sumN]; try grind

theorem oneCol_dual (l : Rat) (y : Fin 0 → Rat) : dualBound (oneCol l) y = some l := by
  have := dualBound_of_all (P := oneCol l) (y := y) (fun i => i.elim0) (fun _ => l)
    (fun i => i.elim0) (fun j => by rw [oneCol_d]; simp [term, oneCol]; try grind)
  rw [this]
  simp [sumN, oneCol]; try grind

theorem oneCol_obj (l : Rat) (x : Fin 1 → Rat) : obj (oneCol l) x = x 0 := by
  unfold obj dot; rw [sumN_one]; simp [oneCol]; try grind

theorem oneCol_feasible (l : Rat) (x : Fin 1 → Rat) (h1 : l ≤ x 0) (h2 : x 0 ≤ 10) :
    Feasible (oneCol l) x := by
  refine ⟨fun j => ?_, fun i => i.elim0⟩
  have hj : j = 0 := Fin.ext (by omega)
  subst hj
  constructor
  · intro a ha; simp [oneCol] at ha; grind
  · intro a ha; simp [oneCol] at ha; grind

/-- N4, REFUTED direction: `z` of an LP with the lower bound `l = 1` used with a LOOSER bound
`l' = 0` (an older snapshot, or a parent LP solved with a tighter bound). `min x`, x in
[1, 10]: `z = 1`, `d = 1`, cutoff 7/2, room `floor(5/2) = 2`: the rule with `l' = 0` says
`x ≤ 2` and cuts off the integer point 3, value 3 < 7/2; with `l = 1` it says `x ≤ 3`. -/
theorem N4_looser_bound_cuts_a_point :
    dualBound (oneCol 1) (fun _ => 0) = some 1 ∧ d (oneCol 1) (fun _ => 0) 0 = 1 ∧
    IsFloor 2 (((7 : Rat) / 2 - 1) / 1) ∧
    ∃ x : Fin 1 → Rat, Feasible (oneCol 1) x ∧ x 0 = ((3 : Int) : Rat) ∧
      obj (oneCol 1) x < 7 / 2 ∧ ¬ x 0 ≤ ((0 + 2 : Int) : Rat) ∧
      x 0 ≤ ((1 + 2 : Int) : Rat) := by
  refine ⟨oneCol_dual 1 _, oneCol_d 1 _ 0, ⟨by grind, by grind⟩, fun _ => 3, ?_, ?_, ?_, ?_, ?_⟩
  · exact oneCol_feasible 1 _ (by grind) (by grind)
  · show (3 : Rat) = ((3 : Int) : Rat); rfl
  · rw [oneCol_obj]; grind
  · show ¬ (3 : Rat) ≤ ((2 : Int) : Rat)
    have : ((2 : Int) : Rat) = 2 := rfl
    rw [this]; grind
  · show (3 : Rat) ≤ ((3 : Int) : Rat)
    have : ((3 : Int) : Rat) = 3 := rfl
    rw [this]; grind

/-- `min x + w`, x in [0, 10], w in [1, 1]: no rows. -/
def boxP : LP 0 2 :=
  { c := fun _ => 1, c0 := 0, A := fun i => i.elim0
    xl := fun j => if j = 0 then some 0 else some 1
    xu := fun j => if j = 0 then some 10 else some 1
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

/-- N4, the hypothesis on the OTHER columns is needed: `z` counts the bound `w ≥ 1` of the LP's
box (`z = 1`). A point outside that box, (x, w) = (2, 0), has value 2 below the cutoff 5/2, and
the rule `x ≤ 0 + floor((5/2 − 1)/1) = 1` cuts it off although x's own bound never moved. -/
theorem N4_point_outside_lp_box_is_cut :
    dualBound boxP (fun _ => 0) = some 1 ∧ d boxP (fun _ => 0) 0 = 1 ∧
    IsFloor 1 (((5 : Rat) / 2 - 1) / 1) ∧
    ∃ x : Fin 2 → Rat, ¬ Feasible boxP x ∧ x 0 = ((2 : Int) : Rat) ∧ x 1 = 0 ∧
      obj boxP x < 5 / 2 ∧ ¬ x 0 ≤ ((0 + 1 : Int) : Rat) := by
  have hd : ∀ j, d boxP (fun _ => 0) j = 1 := by
    intro j; simp [d, boxP, sumN]; try grind
  have f2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by intro j; omega
  have hz : dualBound boxP (fun _ => 0) = some 1 := by
    have := dualBound_of_all (P := boxP) (y := fun _ => 0) (fun i => i.elim0)
      (fun j => if j = 0 then 0 else 1) (fun i => i.elim0)
      (fun j => by rw [hd]; rcases f2 j with rfl | rfl <;> simp [term, boxP] <;> try grind)
    rw [this, sumN_two]; simp [sumN, boxP]; try grind
  refine ⟨hz, hd 0, ⟨by grind, by grind⟩, fun j => if j = 0 then 2 else 0, ?_, ?_, ?_, ?_, ?_⟩
  · intro h
    have := (h.1 1).1 1 (by simp [boxP])
    simp at this
    grind
  · simp
  · simp
  · unfold obj dot; rw [sumN_two]; simp [boxP]; try grind
  · have h1 : ((0 + 1 : Int) : Rat) = 1 := rfl
    rw [h1]; simp; try grind

/-- N4, REFUTED for a lower bound that is not an integer: x integer, `l = 1/2`, `z = 1/2`,
`d = 1`, cutoff 5/4: `l + floor(3/4) = 1/2` cuts off x = 1 (value 1 < 5/4). The floor of the
sum, `floor(1/2 + 3/4) = 1`, keeps it (`N4_rule_fractional_bound`). -/
theorem N4_fractional_bound_cuts_a_point :
    dualBound (oneCol (1 / 2)) (fun _ => 0) = some (1 / 2) ∧
    IsFloor 0 (((5 : Rat) / 4 - 1 / 2) / 1) ∧ IsFloor 1 ((1 : Rat) / 2 + (5 / 4 - 1 / 2) / 1) ∧
    ∃ x : Fin 1 → Rat, Feasible (oneCol (1 / 2)) x ∧ x 0 = ((1 : Int) : Rat) ∧
      obj (oneCol (1 / 2)) x < 5 / 4 ∧ ¬ x 0 ≤ 1 / 2 + ((0 : Int) : Rat) := by
  refine ⟨oneCol_dual _ _, ⟨by grind, by grind⟩, ⟨by grind, by grind⟩, fun _ => 1, ?_, ?_, ?_, ?_⟩
  · exact oneCol_feasible _ _ (by grind) (by grind)
  · show (1 : Rat) = ((1 : Int) : Rat); rfl
  · rw [oneCol_obj]; grind
  · show ¬ (1 : Rat) ≤ 1 / 2 + ((0 : Int) : Rat)
    have : ((0 : Int) : Rat) = 0 := rfl
    rw [this]; grind

/-- N4, the edge: `x_j − l = (cutoff − z)/d_j` is kept, and its value is the cutoff itself:
`min x`, x in [0, 10], cutoff 2: room 2, the point 2 has value 2 and is inside. -/
theorem N4_edge_point_kept :
    dualBound (oneCol 0) (fun _ => 0) = some 0 ∧ IsFloor 2 (((2 : Rat) - 0) / 1) ∧
    obj (oneCol 0) (fun _ => 2) = 2 ∧ (2 : Rat) ≤ ((0 + 2 : Int) : Rat) := by
  refine ⟨oneCol_dual 0 _, ⟨by grind, by grind⟩, oneCol_obj 0 _, ?_⟩
  show (2 : Rat) ≤ ((2 : Int) : Rat)
  have : ((2 : Int) : Rat) = 2 := rfl
  rw [this]; grind

/-! # 4. N5: the reported objective is not the safe bound -/

/-- N5: the reported objective of a feasible LP point is never BELOW `dualBound P y`: the rule
with the reported `z` is never looser than the safe rule, and is proved only when they agree. -/
theorem N5_reported_not_below_safe {P : LP m n} {y : Fin m → Rat} {z : Rat}
    {xbar : Fin n → Rat} (h : dualBound P y = some z) (hx : Feasible P xbar) :
    z ≤ obj P xbar := weak_duality h hx

/-- N5: what is left of the inequality when the reported `zr` exceeds the safe `z` by at most
`e`: it fails by at most `e`. -/
theorem N5_inequality_with_error {P : LP m n} {y : Fin m → Rat} {z zr e l : Rat}
    {x : Fin n → Rat} (h : dualBound P y = some z) (hx : Feasible P x) (j : Fin n)
    (hd : 0 < d P y j) (hl : P.xl j = some l) (hz : zr ≤ z + e) :
    zr + d P y j * (x j - l) - e ≤ obj P x := by
  have := N4_inequality_lower h hx j hd hl
  grind

/-- N5: the size of the error. A column at its lower bound `l` with reduced cost `−ε` has the
term `−ε·u` in the safe bound and counts `−ε·l` in the reported objective: the difference is
`ε·(u − l)`. -/
theorem N5_wrong_sign_term (ε l u : Rat) (hε : 0 < ε) :
    term (-ε) (some l) (some u) = some (-ε * u) ∧ -ε * l - -ε * u = ε * (u - l) := by
  constructor
  · unfold term; rw [ite_neg (by grind), ite_pos (by grind)]
  · grind

/-- N5, the safe form: `zs = dualBound P y` computed from the reported multipliers, or anything
below it (`min(objective, dualBound)`), is a valid `z` for the rule, whatever `y` is. -/
theorem N5_safe_rule {P : LP m n} {y : Fin m → Rat} {zs c objective : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {l l' room : Int} {t : Rat}
    (h : dualBound P y = some zs) (hF : ∀ x, F x → obj P x ≤ c → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some (l : Rat)) (hll : l ≤ l') (hd : 0 < d P y j) (ht : 0 ≤ t)
    (hf : IsFloor room ((c - min objective zs) / d P y j + t)) :
    ValidUpTo (obj P) F c (fun x => x j ≤ ((l' + room : Int) : Rat)) :=
  N4_rule_lower h hF hint hl hll hd Rat.le_refl
    (by have := Rat.mul_nonneg ht (Rat.le_of_lt hd); grind) hf

/-- `min x`, x in [0, 10], one row `x ≥ 1`. -/
def rowP : LP 1 1 :=
  { c := fun _ => 1, c0 := 0, A := fun _ _ => 1, xl := fun _ => some 0
    xu := fun _ => some 10, rl := fun _ => some 1, ru := fun _ => none }

/-- N5, a trap: `z` and `d` must come from the SAME multipliers. `min x`, x in [0, 10], row
`x ≥ 1`. With y = 0: `d = 1`, `z = 0`. With y = 1: the better valid bound `z = 1` (`d = 0`).
The rule with `z = 1` and `d = 1`, cutoff 3/2, says `x ≤ floor(1/2) = 0`: it cuts off x = 1,
the optimum. So the node's or root's proven bound (a maximum over several LPs) is not a `z`
for the rule. -/
theorem N5_bound_of_other_multipliers_cuts_the_optimum :
    dualBound rowP (fun _ => 0) = some 0 ∧ d rowP (fun _ => 0) 0 = 1 ∧
    dualBound rowP (fun _ => 1) = some 1 ∧ (∀ x, Feasible rowP x → 1 ≤ obj rowP x) ∧
    IsFloor 0 (((3 : Rat) / 2 - 1) / 1) ∧
    Feasible rowP (fun _ => 1) ∧ obj rowP (fun _ => 1) = 1 ∧
    ¬ (1 : Rat) ≤ ((0 + 0 : Int) : Rat) := by
  have hd : ∀ (a : Rat) (j : Fin 1), d rowP (fun _ => a) j = 1 - a := by
    intro a j; unfold d; rw [sumN_one]; simp [rowP]; try grind
  have h0 : dualBound rowP (fun _ => 0) = some 0 := by
    have := dualBound_of_all (P := rowP) (y := fun _ => 0) (fun _ => 0) (fun _ => 0)
      (fun i => by simp [term]) (fun j => by rw [hd]; simp [term, rowP]; try grind)
    rw [this, sumN_one]; simp [rowP]; try grind
  have h1 : dualBound rowP (fun _ => 1) = some 1 := by
    have := dualBound_of_all (P := rowP) (y := fun _ => 1) (fun _ => 1) (fun _ => 0)
      (fun i => by simp [term, rowP]; try grind)
      (fun j => by rw [hd]; simp [term, rowP]; try grind)
    rw [this, sumN_one, sumN_one]; simp [rowP]; try grind
  have hf : Feasible rowP (fun _ => 1) := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp [rowP] at hl; grind
    · simp [rowP] at hu; grind
    · unfold dot; rw [sumN_one]; simp [rowP] at hl ⊢; grind
    · simp [rowP] at hu
  refine ⟨h0, by rw [hd]; grind, h1, fun x hx => weak_duality h1 hx, ⟨by grind, by grind⟩, hf,
    ?_, by have h : ((0 + 0 : Int) : Rat) = 0 := rfl
           rw [h]; grind⟩
  unfold obj dot; rw [sumN_one]; simp [rowP]; try grind

/-! ### The example: a reduced cost of the wrong sign by 1e-7

`min x − w/10⁷`, x integer in [0, 10], w in [0, 3·10⁷], row `w − 1.5·10⁷·x ≤ 0`. Reported:
the point (0, 0), y = 0, objective 0, reduced costs (1, −10⁻⁷). -/

def gP : LP 1 2 :=
  { c := fun j => if j = 0 then 1 else -1 / 10000000
    c0 := 0
    A := fun _ j => if j = 0 then -15000000 else 1
    xl := fun _ => some 0
    xu := fun j => if j = 0 then some 10 else some 30000000
    rl := fun _ => none
    ru := fun _ => some 0 }

def gY : Fin 1 → Rat := fun _ => 0
def gF (x : Fin 2 → Rat) : Prop := Feasible gP x ∧ ∃ k : Int, x 0 = (k : Rat)
def gOpt : Fin 2 → Rat := fun j => if j = 0 then 2 else 30000000

theorem fin2 (j : Fin 2) : j = 0 ∨ j = 1 := by omega

theorem g_dot (i : Fin 1) (x : Fin 2 → Rat) : dot (gP.A i) x = -15000000 * x 0 + x 1 := by
  unfold dot; rw [sumN_two]; simp [gP]; try grind

theorem g_obj (x : Fin 2 → Rat) : obj gP x = x 0 - x 1 / 10000000 := by
  unfold obj dot; rw [sumN_two]; simp [gP]; try grind

theorem g_d (j : Fin 2) : d gP gY j = gP.c j := by
  unfold d; rw [sumN_one]; simp [gY]; try grind

theorem g_feasible (x : Fin 2 → Rat) (h0 : 0 ≤ x 0) (h0' : x 0 ≤ 10) (h1 : 0 ≤ x 1)
    (h1' : x 1 ≤ 30000000) (hr : -15000000 * x 0 + x 1 ≤ 0) : Feasible gP x := by
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
  · simp [gP] at hl; rcases fin2 j with rfl | rfl <;> grind
  · rcases fin2 j with rfl | rfl <;> simp [gP] at hu <;> grind
  · simp [gP] at hl
  · rw [g_dot]; simp [gP] at hu; grind

theorem g_safe : dualBound gP gY = some (-3) := by
  have := dualBound_of_all (P := gP) (y := gY) (fun _ => 0) (fun j => if j = 0 then 0 else -3)
    (fun i => by simp [term, gY])
    (fun j => by
      rw [g_d]
      rcases fin2 j with rfl | rfl
      · simp [term, gP]; try grind
      · simp [term, gP]
        rw [ite_neg (by grind), ite_pos (by grind)]
        congr 1; grind)
  rw [this, sumN_one, sumN_two]; simp [gP]; try grind

/-- N5, REFUTED: the rule with the REPORTED objective. The reported point (0, 0) is feasible,
its reduced costs are 1 and −10⁻⁷ (dual feasible within 1e-7), `z_reported = 0`, the safe
bound is −3 (`ε·(u − l) = 3`). The incumbent (1, 0) has value 1 = cutoff. The rule with
`z = 0` says `x ≤ 0 + floor(1/1) = 1`; it cuts off (2, 3·10⁷), feasible, integer, value −1:
the optimum. The inequality fails there by exactly 3. With `z_safe = −3` the rule says
`x ≤ 4` and keeps it. -/
theorem N5_reported_rule_cuts_the_optimum :
    gF (fun _ => 0) ∧ obj gP (fun _ => 0) = 0 ∧
    d gP gY 0 = 1 ∧ d gP gY 1 = -1 / 10000000 ∧ dualBound gP gY = some (-3) ∧
    gF (fun j => if j = 0 then 1 else 0) ∧ obj gP (fun j => if j = 0 then 1 else 0) = 1 ∧
    gF gOpt ∧ obj gP gOpt = -1 ∧ (∀ x, gF x → -1 ≤ obj gP x) ∧
    IsFloor 1 (((1 : Rat) - 0) / 1) ∧ ¬ gOpt 0 ≤ ((0 + 1 : Int) : Rat) ∧
    ¬ ValidBelow (obj gP) gF 1 (fun x => x 0 ≤ ((0 + 1 : Int) : Rat)) ∧
    0 + d gP gY 0 * (gOpt 0 - 0) - 3 = obj gP gOpt ∧
    IsFloor 4 (((1 : Rat) - (-3)) / 1) ∧
    ValidUpTo (obj gP) gF 1 (fun x => x 0 ≤ ((0 + 4 : Int) : Rat)) := by
  have d0 : d gP gY 0 = 1 := by rw [g_d]; simp [gP]
  have d1 : d gP gY 1 = -1 / 10000000 := by rw [g_d]; simp [gP]
  have fO : gF gOpt := by
    refine ⟨g_feasible _ ?_ ?_ ?_ ?_ ?_, 2, ?_⟩ <;> simp [gOpt] <;> try grind
  have oO : obj gP gOpt = -1 := by rw [g_obj]; simp [gOpt]; try grind
  have c1 : ((0 + 1 : Int) : Rat) = 1 := rfl
  have hout : ¬ gOpt 0 ≤ ((0 + 1 : Int) : Rat) := by rw [c1]; simp [gOpt]; try grind
  refine ⟨⟨g_feasible _ (by grind) (by grind) (by grind) (by grind) (by grind), 0, rfl⟩, ?_,
    d0, d1, g_safe, ⟨?_, 1, by simp⟩, ?_, fO, oO, ?_, ⟨by grind, by grind⟩, hout, ?_, ?_,
    ⟨by grind, by grind⟩, ?_⟩
  · rw [g_obj]; grind
  · apply g_feasible <;> simp <;> try grind
  · rw [g_obj]; simp; try grind
  · intro x hx
    have h1 := (hx.1.1 1).2 30000000 (by simp [gP])
    have h2 := (hx.1.2 0).2 0 rfl
    rw [g_dot] at h2
    rw [g_obj]
    grind
  · intro h
    exact hout (h gOpt fO (by rw [oO]; grind))
  · rw [d0, oO]; simp [gOpt]; try grind
  · exact (N4_rule_exact (P := gP) (y := gY) (z := -3) (c := 1) (F := gF) (j := 0) (l := 0)
      (room := 4) g_safe (fun x hx => hx.1) (fun x hx => hx.2) (by simp [gP])
      (by rw [d0]; grind) (by rw [d0]; exact ⟨by grind, by grind⟩)).2

/-! # 5. N6: a node -/

section Node
variable {α : Type}

/-- N6 (a): a bound the rows imply on the node's box `N` is valid for `F ∧ N`. -/
theorem N6a_derived_on_node {F R N T : α → Prop} (hR : Sub F R)
    (himp : ∀ x, R x → N x → T x) : ValidFor (Both F N) T :=
  fun x hx => himp x (hR x hx.1) hx.2

/-- N6 (b), G valid for `F`: `D` the node's own changes, `N = G ∧ D`, `T` derived on `F ∧ N`;
merging `T` into the changes loses nothing: `F ∧ (D ∧ T) = F ∧ D`, and
`F ∧ (N ∧ T) = F ∧ N`. -/
theorem N6b_merge_same_points {F G D T : α → Prop} (hG : ValidFor F G)
    (hT : ValidFor (Both F (Both G D)) T) :
    Both F (Both D T) = Both F D ∧ Both F (Both (Both G D) T) = Both F (Both G D) := by
  constructor
  · funext x
    exact propext ⟨fun h => ⟨h.1, h.2.1⟩,
      fun h => ⟨h.1, h.2, hT x ⟨h.1, hG x h.1, h.2⟩⟩⟩
  · funext x
    exact propext ⟨fun h => ⟨h.1, h.2.1⟩, fun h => ⟨h.1, h.2, hT x h⟩⟩

/-- N6 (b), G valid only below `c`: the merged changes keep every point of the node below
`c`. -/
theorem N6b_merge_below {f : α → Rat} {F G D T : α → Prop} {c : Rat}
    (hG : ValidBelow f F c G) (hT : ValidFor (Both F (Both G D)) T) :
    ∀ x, F x → D x → f x < c → Both D T x :=
  fun x hF hD hc => ⟨hD, hT x ⟨hF, hG x hF hc, hD⟩⟩

/-- N6 (b), the children: each is inside the node's merged box, and when the two branch
conditions cover `F`, every point of the node below `c` is in one of them. -/
theorem N6b_children {f : α → Rat} {F G D T E₁ E₂ : α → Prop} {c : Rat}
    (hG : ValidBelow f F c G) (hT : ValidFor (Both F (Both G D)) T)
    (hcover : ∀ x, F x → E₁ x ∨ E₂ x) :
    Sub (Both (Both D T) E₁) (Both D T) ∧ Sub (Both (Both D T) E₂) (Both D T) ∧
    ∀ x, F x → D x → f x < c → Both (Both D T) E₁ x ∨ Both (Both D T) E₂ x := by
  refine ⟨fun x h => h.1, fun x h => h.1, fun x hF hD hc => ?_⟩
  have h := N6b_merge_below hG hT x hF hD hc
  rcases hcover x hF with h1 | h1
  · exact Or.inl ⟨h, h1⟩
  · exact Or.inr ⟨h, h1⟩

/-- N6 (c): two derived bounds of a column cross: `F ∧ N` is empty. -/
theorem N6c_crossed_is_empty {F N : α → Prop} {col : α → Rat} {l u : Rat}
    (hl : ValidFor (Both F N) (fun x => l ≤ col x))
    (hu : ValidFor (Both F N) (fun x => col x ≤ u)) (hc : u < l) : ∀ x, ¬ Both F N x := by
  intro x hx
  have h1 : l ≤ col x := hl x hx
  have h2 : col x ≤ u := hu x hx
  grind

/-- N6 (c), what a node closed by propagation proves. G valid for `F`: the node `F ∧ D` is
empty, every number bounds it (+∞). G valid only below `c`: `c` bounds it. -/
theorem N6c_closed_node {f : α → Rat} {F G D : α → Prop} {c : Rat}
    (hempty : ∀ x, ¬ Both F (Both G D) x) :
    (ValidFor F G → ∀ b, IsBound f (Both F D) b) ∧
    (ValidBelow f F c G → IsBound f (Both F D) c) := by
  constructor
  · intro hG b x hx
    exact absurd ⟨hx.1, hG x hx.1, hx.2⟩ (hempty x)
  · intro hG x hx
    by_cases h : f x < c
    · exact absurd ⟨hx.1, hG x hx.1 h, hx.2⟩ (hempty x)
    · grind

/-- N6 (c), connected to `cutoff_hand_over_rule`: the closed node hands over
`min(cut, max(inherited, cut)) = cut`, a bound of `F ∧ D` not below the inherited one. -/
theorem N6c_hand_over {f : α → Rat} {F G D : α → Prop} {inherited cut : Rat}
    (hempty : ∀ x, ¬ Both F (Both G D) x) (hG : ValidBelow f F cut G)
    (hinh : IsBound f (Both F D) inherited) (hbelow : inherited < cut) :
    min cut (max inherited cut) = cut ∧
    IsBound f (Both F D) (min cut (max inherited cut)) ∧
      inherited ≤ min cut (max inherited cut) :=
  ⟨by grind, cutoff_hand_over_rule f (Both F D) (Both F D) inherited cut cut (fun _ h => h) hinh
    ((N6c_closed_node hempty).2 hG) hbelow⟩

/-- N6 (c), the cutoff the closed node may claim: at most the SMALLEST cutoff G was tightened
with. A worker that read `cut` and then took a newer G (tightened with `cG`) may hand over
only `min(cut, cG)`. -/
theorem N6c_claim_smaller_cutoff {f : α → Rat} {F G D : α → Prop} {cut cG : Rat}
    (hempty : ∀ x, ¬ Both F (Both G D) x) (hG : ValidBelow f F cG G) :
    IsBound f (Both F D) (min cut cG) :=
  weaker_is_a_bound f _ cG _ ((N6c_closed_node hempty).2 hG) (by grind)

/-- N6 (c), (d): the general node: a bound `b` proved over the node's box WITH G (its LP bound,
or +∞) is a bound of the node only as `min(b, c)` when G is valid below `c`. This holds for a
node LP reported infeasible as well (every `b` bounds the empty box: claim `c`). -/
theorem N6_node_bound_with_G {f : α → Rat} {F G D : α → Prop} {b c : Rat}
    (hG : ValidBelow f F c G) (hb : IsBound f (Both F (Both G D)) b) :
    IsBound f (Both F D) (min b c) := by
  intro x hx
  by_cases h : f x < c
  · have := hb x ⟨hx.1, hG x hx.1 h, hx.2⟩
    grind
  · grind

/-- N6 (c), the search's final claim: if every point of `F` below `c` is in some node of the
list and each node's number bounds it, then any `b` at most `c` and at most every node's
number bounds `F`: the claim is `min(c, the nodes' bounds)`. -/
theorem N6c_final_claim {f : α → Rat} {F : α → Prop} {c b : Rat}
    (nodes : List ((α → Prop) × Rat))
    (hcover : ∀ x, F x → f x < c → ∃ p ∈ nodes, p.1 x)
    (hb : ∀ p ∈ nodes, IsBound f (Both F p.1) p.2)
    (hc : b ≤ c) (hle : ∀ p ∈ nodes, b ≤ p.2) : IsBound f F b := by
  intro x hx
  by_cases h : f x < c
  · obtain ⟨p, hp, hpx⟩ := hcover x hx h
    have h1 := hb p hp x ⟨hx, hpx⟩
    have h2 := hle p hp
    grind
  · grind

/-- N6 (d): the LP rows `R ⊇ F`; `N' ⊆ N` is the node's box with ALL tightened bounds (the
continuous ones too), keeping `F ∧ N`. The LP minimum over `N'` is not below the one over
`N`, and any bound of the LP over `N'` bounds `F ∧ N`. -/
theorem N6d_tightened_lp {f : α → Rat} {F R N N' : α → Prop} {b : Rat} {x₀ x₁ : α}
    (hR : Sub F R) (hsub : Sub N' N) (hkeep : ValidFor (Both F N) N')
    (_h₀ : Both R N x₀) (hmin : IsBound f (Both R N) (f x₀)) (h₁ : Both R N' x₁)
    (hb : IsBound f (Both R N') b) :
    f x₀ ≤ f x₁ ∧ IsBound f (Both R N') (f x₀) ∧ IsBound f (Both F N) b := by
  have hs : Sub (Both R N') (Both R N) := fun x h => ⟨h.1, hsub x h.2⟩
  have h2 := bound_of_sub_box f _ _ (f x₀) hs hmin
  exact ⟨h2 x₁ h₁, h2,
    bound_of_sub_box f (Both R N') (Both F N) b (fun x h => ⟨hR x h.1, hkeep x h⟩) hb⟩

/-- N6 (e): the children do not inherit the continuous bounds `C`: their box is looser, so it
is valid whenever the one with `C` is (N2). -/
theorem N6e_children_without_continuous {f : α → Rat} {F D T C : α → Prop} {c : Rat}
    (h : ValidBelow f (Both F D) c (Both T C)) : ValidBelow f (Both F D) c T :=
  N2_looser_below h (fun _ hx => hx.1)

/-! ## N8 (a): a propagation that stops early -/

/-- The boxes a propagation can stand at: the start `B`, or one of them met with a bound
derived on it. -/
inductive Reached (F B : α → Prop) : (α → Prop) → Prop
  | start : Reached F B B
  | step {B' T : α → Prop} : Reached F B B' → ValidFor (Both F B') T → Reached F B (Both B' T)

/-- N8 (a): wherever the work limit stops it, the box reached is valid (for `F`; with
`F ∧ {f < c}` in place of `F`, below `c`) and inside the start. -/
theorem N8a_stopped_anywhere {F B B' : α → Prop} (h : Reached F B B') (hB : ValidFor F B) :
    ValidFor F B' ∧ Sub B' B := by
  induction h with
  | start => exact ⟨hB, fun _ hx => hx⟩
  | step _ hT ih =>
    exact ⟨fun x hx => ⟨ih.1 x hx, hT x ⟨hx, ih.1 x hx⟩⟩, fun x hx => ih.2 x hx.1⟩

/-- N8 (d): a point of `F` outside G has value at least `c` when G is valid below `c`. The
converse use is refuted by `N2_global_bounds_are_no_feasibility_test`, and with an inexact
`z` even this fails (`N8d_better_point_outside_G`). -/
theorem N8d_outside_G {f : α → Rat} {F G : α → Prop} {c : Rat} (h : ValidBelow f F c G)
    {x : α} (hx : F x) (hout : ¬ G x) : c ≤ f x := by
  by_cases hc : f x < c
  · exact absurd (h x hx hc) hout
  · grind

end Node

/-- N6 (c), REFUTED: "+∞" for a node closed with a G valid only below `c`, and "the cutoff the
worker read earlier". `f x = x`, `F = {x ≥ 1}`, G empty (valid below 1), D everything: the box
is empty, yet the node holds the point 1; the older cutoff 5 is not a bound of the node. -/
theorem N6c_infinity_overclaims :
    ∃ (f : Int → Rat) (F G D : Int → Prop) (cG cut : Rat),
      cG < cut ∧ ValidBelow f F cG G ∧ (∀ x, ¬ Both F (Both G D) x) ∧
      (∃ x, Both F D x ∧ f x = cG) ∧ ¬ IsBound f (Both F D) cut := by
  refine ⟨fun x => (x : Rat), fun x => 1 ≤ x, fun _ => False, fun _ => True, 1, 5, by grind,
    ?_, fun x h => h.2.1, ⟨1, ⟨by omega, trivial⟩, by simp⟩, ?_⟩
  · intro x hx hc
    have hc' : (x : Rat) < ((1 : Int) : Rat) := by simpa using hc
    have := Rat.intCast_lt_intCast.mp hc'
    omega
  · intro h
    have h1 := h 1 ⟨by omega, trivial⟩
    have h2 : ((1 : Int) : Rat) = 1 := rfl
    simp only [h2] at h1
    grind

/-! # 6. N7: a node's derivation is not global -/

/-- N7: x, y in {0, 1}, `x + y ≤ 1`. On the child `x ≥ 1` the row gives `y ≤ 0`, valid for the
child; it is not valid for `F`: it cuts off (0, 1), a point of the sibling `x ≤ 0`. -/
theorem N7_node_bound_is_not_global :
    ∃ (F child sibling T : Int × Int → Prop),
      ValidFor (Both F child) T ∧ (∀ p, F p → child p ∨ sibling p) ∧
      (∃ p, Both F sibling p ∧ ¬ T p) ∧ ¬ ValidFor F T := by
  refine ⟨fun p => 0 ≤ p.1 ∧ p.1 ≤ 1 ∧ 0 ≤ p.2 ∧ p.2 ≤ 1 ∧ p.1 + p.2 ≤ 1,
    fun p => 1 ≤ p.1, fun p => p.1 ≤ 0, fun p => p.2 ≤ 0, ?_, ?_, ⟨(0, 1), ?_, ?_⟩, ?_⟩
  · rintro ⟨x, y⟩ ⟨h, h'⟩
    simp only at h h' ⊢
    omega
  · rintro ⟨x, y⟩ _
    simp only
    omega
  · constructor <;> simp
  · simp
  · intro h
    have := h (0, 1) (by simp)
    simp at this

/-- N8 (d), REFUTED with an inexact `z`: G written by the rule with the reported objective
(`x ≤ 1`, example of N5, cutoff 1 = the incumbent's value) leaves out a feasible point that is
BETTER than the incumbent. So a candidate is admitted by the problem as given, never by G. -/
theorem N8d_better_point_outside_G :
    ∃ x, gF x ∧ obj gP x < 1 ∧ ¬ x 0 ≤ ((0 + 1 : Int) : Rat) := by
  have h := N5_reported_rule_cuts_the_optimum
  obtain ⟨_, _, _, _, _, _, _, hF, ho, _, _, hout, _⟩ := h
  exact ⟨gOpt, hF, by rw [ho]; grind, hout⟩

end NodePropagation

/-! ## Axioms -/

#print axioms NodePropagation.N1_validFor_same_set
#print axioms NodePropagation.N1a_points_below_kept
#print axioms NodePropagation.N1b_incumbent_optimal
#print axioms NodePropagation.N1_minimum
#print axioms NodePropagation.N1_cutoff_below_incumbent
#print axioms NodePropagation.N2_both_validFor
#print axioms NodePropagation.N2_both_validBelow
#print axioms NodePropagation.N2_later_cutoff
#print axioms NodePropagation.N2_two_cutoffs
#print axioms NodePropagation.N2_looser
#print axioms NodePropagation.N2_looser_below
#print axioms NodePropagation.N2_mixed
#print axioms NodePropagation.N2_global_bounds_are_no_feasibility_test
#print axioms NodePropagation.N3_implied_is_valid
#print axioms NodePropagation.N3_implied_is_valid_below
#print axioms NodePropagation.N3_row_upper
#print axioms NodePropagation.N3_example
#print axioms NodePropagation.N4_inequality_lower
#print axioms NodePropagation.N4_inequality_upper
#print axioms NodePropagation.N4_strict_room
#print axioms NodePropagation.N4_rule_lower
#print axioms NodePropagation.N4_rule_upper
#print axioms NodePropagation.N4_rule_lower_below
#print axioms NodePropagation.N4_rule_upper_below
#print axioms NodePropagation.N4_rule_exact
#print axioms NodePropagation.N4_tolerance_only_loosens
#print axioms NodePropagation.N4_rule_fractional_bound
#print axioms NodePropagation.N4_cut_keeps_points
#print axioms NodePropagation.N4_rule_with_cuts
#print axioms NodePropagation.N4_old_z_tighter_bound
#print axioms NodePropagation.N4_looser_bound_cuts_a_point
#print axioms NodePropagation.N4_point_outside_lp_box_is_cut
#print axioms NodePropagation.N4_fractional_bound_cuts_a_point
#print axioms NodePropagation.N4_edge_point_kept
#print axioms NodePropagation.N5_reported_not_below_safe
#print axioms NodePropagation.N5_inequality_with_error
#print axioms NodePropagation.N5_wrong_sign_term
#print axioms NodePropagation.N5_safe_rule
#print axioms NodePropagation.N5_bound_of_other_multipliers_cuts_the_optimum
#print axioms NodePropagation.N5_reported_rule_cuts_the_optimum
#print axioms NodePropagation.N6a_derived_on_node
#print axioms NodePropagation.N6b_merge_same_points
#print axioms NodePropagation.N6b_merge_below
#print axioms NodePropagation.N6b_children
#print axioms NodePropagation.N6c_crossed_is_empty
#print axioms NodePropagation.N6c_closed_node
#print axioms NodePropagation.N6c_hand_over
#print axioms NodePropagation.N6c_claim_smaller_cutoff
#print axioms NodePropagation.N6_node_bound_with_G
#print axioms NodePropagation.N6c_final_claim
#print axioms NodePropagation.N6d_tightened_lp
#print axioms NodePropagation.N6e_children_without_continuous
#print axioms NodePropagation.N8a_stopped_anywhere
#print axioms NodePropagation.N8d_outside_G
#print axioms NodePropagation.N6c_infinity_overclaims
#print axioms NodePropagation.N7_node_bound_is_not_global
#print axioms NodePropagation.N8d_better_point_outside_G
