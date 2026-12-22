/-
  DualProofs.lean: the exact mathematics behind "dual proofs" in branch and bound
  (SPECIFICATION-v0.2.md §8.9 and §8.8 step 2, groups TRE-02 and TRE-03). A node the LP closes
  leaves a row for a pool: the rows aggregated with a Farkas ray (`p·x ≥ ρ`), or weak duality
  with the node's duals (`d·x ≤ U − ρ`). The row is cleaned and then used by the propagator at
  other nodes. Exact `Rat` / `Int`, core Lean only (no import).

  The model. `F` is the set of integer-feasible points (any predicate). `ValidFor F T`,
  `ValidBelow f F c T` (`f x < c`), `ValidUpTo f F c T` (`f x ≤ c`), `term`, `optSum`, the LP,
  `d = c − Aᵀy`: from NodePropagation.lean. `rho` is `none` when a multiplier that is not zero
  leans on a missing bound; `maxAct` is `none` for +∞.

  REFUTED as worded, with the nearest true statement:
  * a missing bound's term read as 0 (R1 (d), R6 (e)): `R1d_missing_bound`,
    `R6e_missing_bound` → `R1_row`, `R6_weak_duality` (they need `rho` to exist);
  * "`farkasCheck` certifies, so the box holds no point", when a column was skipped:
    `R2_skipped_column` → `R2_farkasCheck` (no skipped column, the ray `used`);
  * "p and ρ from the original rows alone is wrong" (R3 (b)): dropped from BOTH it is valid,
    `R3b_original_part_is_valid`, and only loses the certificate; what is wrong is a cut in one
    of p and ρ and not in the other: `R3b_cut_multiplier_instance`,
    `R3b_rho_without_cut_cuts_a_point` → `R3b_with_cuts`;
  * a local row among the aggregated ones: `R3c_local_row_cuts_elsewhere` → `R3c_subtree_only`;
  * cleaning at the wrong end or without the bound: `R4c_wrong_end`, `R4d_missing_bound`;
  * cleaning at a bound valid only below the cutoff, "holds at every feasible point":
    `R4e_cutoff_bound_breaks_enumeration` → `R4e_clean_below`, `R4e_original_bounds`;
  * reported reduced costs that are not `c − Aᵀy`: `R6e_reported_reduced_costs_cut_a_point`
    → `R6e_reported_repaired`;
  * bound terms inside ρ: `R6g_node_bounds_in_rho`; the constant in one of ρ and U only:
    `R6_objective_constant`;
  * "cutoff-dependent bounds add nothing new to a cutoff row" (R7), at a point with `f x = U`
    when the box is valid only strictly below U: `R7_strict_box_fails_at_the_cutoff`
    → `R7a_later_cutoff` (box valid up to U), `R7_strict_box`.

  NOT proved: anything about doubles, compensated sums or the tolerances 1e-9, 1e-7, 1e8;
  that the engine's ray or duals are what they claim (the theorems hold for ANY y); that a
  pool row helps the search.

  Compile with the 4.36.0 binary by its full path.
-/

namespace DualProofs

/-! # 0. Copied from NodePropagation.lean -/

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

end Boxes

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

/-! # 1. Rows, boxes, activities -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

/-- One row `lo ≤ a·x ≤ hi` holds at `x` (a missing bound asks for nothing). -/
def RowHolds (a : Fin n → Rat) (lo hi : Option Rat) (x : Fin n → Rat) : Prop :=
  (∀ l, lo = some l → l ≤ dot a x) ∧ (∀ u, hi = some u → dot a x ≤ u)

/-- Every row holds at `x`. The box and integrality are NOT part of it. -/
def RowsHold (A : Fin m → Fin n → Rat) (rl ru : Fin m → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ i, RowHolds (A i) (rl i) (ru i) x

/-- `x` lies in the box `lo ≤ x ≤ hi`. -/
def InBox (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- `p = Aᵀy`. -/
def agg (A : Fin m → Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => sumN m (fun i => A i j * y i)

/-- `ρ = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)`; `none` (read: −∞) as soon as a multiplier that is not
zero leans on a bound that is missing. A zero multiplier contributes 0 whatever the bounds. -/
def rho (y : Fin m → Rat) (rl ru : Fin m → Option Rat) : Option Rat :=
  optSum m (fun i => term (y i) (rl i) (ru i))

/-- The largest value of `t·s` for `s` within the bounds; `none` is +∞. -/
def top (t : Rat) (lo hi : Option Rat) : Option Rat :=
  if 0 < t then (match hi with | some u => some (t * u) | none => none)
  else if t < 0 then (match lo with | some l => some (t * l) | none => none)
  else some 0

/-- The largest activity of `p·x` over a box; `none` is +∞. -/
def maxAct (p : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  optSum n (fun j => top (p j) (lo j) (hi j))

/-- The least activity of `p·x` over a box; `none` is −∞. -/
def minAct (p : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  optSum n (fun j => term (p j) (lo j) (hi j))

/-- `p` with entry `k` replaced by `v`. -/
def setAt (k : Fin n) (v : Rat) (p : Fin n → Rat) : Fin n → Rat :=
  fun j => if j = k then v else p j

/-- The largest activity of the other columns. -/
def maxRest (p : Fin n → Rat) (lo hi : Fin n → Option Rat) (k : Fin n) : Option Rat :=
  maxAct (setAt k 0 p) lo hi

theorem term_zero (lo hi : Option Rat) : term 0 lo hi = some 0 := by
  unfold term; rw [ite_neg (by grind), ite_neg (by grind)]
theorem term_pos {t : Rat} (l : Rat) (hi : Option Rat) (h : 0 < t) :
    term t (some l) hi = some (t * l) := by unfold term; rw [ite_pos h]
theorem term_neg {t : Rat} (u : Rat) (lo : Option Rat) (h : t < 0) :
    term t lo (some u) = some (t * u) := by
  unfold term; rw [ite_neg (by grind), ite_pos h]
theorem top_zero (lo hi : Option Rat) : top 0 lo hi = some 0 := by
  unfold top; rw [ite_neg (by grind), ite_neg (by grind)]
theorem top_pos {t : Rat} (u : Rat) (lo : Option Rat) (h : 0 < t) :
    top t lo (some u) = some (t * u) := by unfold top; rw [ite_pos h]
theorem top_neg {t : Rat} (l : Rat) (hi : Option Rat) (h : t < 0) :
    top t (some l) hi = some (t * l) := by
  unfold top; rw [ite_neg (by grind), ite_pos h]
theorem top_pos_none {t : Rat} (lo : Option Rat) (h : 0 < t) : top t lo none = none := by
  unfold top; rw [ite_pos h]

/-- `top` is `term` of the negated coefficient, negated. -/
theorem top_neg_term {t v : Rat} {lo hi : Option Rat} (h : term t lo hi = some v) :
    top (-t) lo hi = some (-v) := by
  unfold term at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases lo with
    | none => cases h
    | some l => rw [top_neg l hi (by grind)]; have := Option.some.inj h; congr 1; grind
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases hi with
      | none => cases h
      | some u => rw [top_pos u lo (by grind)]; have := Option.some.inj h; congr 1; grind
    · rw [ite_neg h2] at h
      have h3 : t = 0 := by grind
      have := Option.some.inj h
      subst h3
      rw [show -(0 : Rat) = 0 by grind, top_zero]; congr 1; grind

theorem top_ge {t s v : Rat} {lo hi : Option Rat} (h : top t lo hi = some v)
    (hlo : ∀ l, lo = some l → l ≤ s) (hhi : ∀ u, hi = some u → s ≤ u) : t * s ≤ v := by
  unfold top at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases hi with
    | none => cases h
    | some u =>
      have := Option.some.inj h
      have := Rat.mul_le_mul_of_nonneg_left (hhi u rfl) (Rat.le_of_lt h1)
      grind
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases lo with
      | none => cases h
      | some l =>
        have := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hlo l rfl) (show 0 ≤ -t by grind)
        grind
    · rw [ite_neg h2] at h
      have h3 : t = 0 := by grind
      have := Option.some.inj h
      subst h3; grind

/-- The largest activity over the box is an upper bound of `p·x` in the box. -/
theorem dot_le_maxAct {p x : Fin n → Rat} {lo hi : Fin n → Option Rat} {s : Rat}
    (h : maxAct p lo hi = some s) (hx : InBox lo hi x) : dot p x ≤ s := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  exact sumN_le n _ _ (fun j => top_ge (hg j) (hx j).1 (hx j).2)

theorem minAct_le_dot {p x : Fin n → Rat} {lo hi : Fin n → Option Rat} {s : Rat}
    (h : minAct p lo hi = some s) (hx : InBox lo hi x) : s ≤ dot p x := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  exact sumN_le n _ _ (fun j => term_le (hg j) (hx j).1 (hx j).2)

theorem dot_add_left (p q x : Fin n → Rat) :
    dot (fun j => p j + q j) x = dot p x + dot q x := by
  unfold dot; rw [← sumN_add]; congr 1; funext j; grind

theorem dot_neg_left (p x : Fin n → Rat) : dot (fun j => -(p j)) x = -(dot p x) := by
  have h := sumN_mul n (-1) (fun j => p j * x j)
  have e : (fun j => -(p j) * x j) = (fun j => -1 * (p j * x j)) := by funext j; grind
  unfold dot; rw [e, h]; grind

theorem dot_diff (p p' x : Fin n → Rat) :
    dot p x = dot p' x + dot (fun j => p j - p' j) x := by
  rw [← dot_add_left]; congr 1; funext j; grind

theorem sumN_single : ∀ (n : Nat) (k : Fin n) (v : Rat),
    sumN n (fun j => if j = k then v else 0) = v := by
  intro n
  induction n with
  | zero => intro k; exact k.elim0
  | succ n ih =>
    intro k v
    simp only [sumN]
    rcases fin_cases_last k with ⟨i, rfl⟩ | rfl
    · have e : (fun j : Fin n => if j.castSucc = i.castSucc then v else 0) =
          (fun j => if j = i then v else 0) := by
        funext j; simp [Fin.ext_iff]
      have h2 : ¬ Fin.last n = i.castSucc := by
        intro h; have := congrArg Fin.val h; simp at this; omega
      rw [e, ih, ite_neg h2]; grind
    · have e : (fun j : Fin n => if j.castSucc = Fin.last n then v else 0) = (fun _ => 0) := by
        funext j
        have : ¬ j.castSucc = Fin.last n := by
          intro h; have := congrArg Fin.val h; simp at this; omega
        rw [ite_neg this]
      rw [e, sumN_zero, ite_pos rfl]; grind

/-- One coefficient changed. -/
theorem dot_setAt (k : Fin n) (v : Rat) (p x : Fin n → Rat) :
    dot (setAt k v p) x = dot p x + (v - p k) * x k := by
  rw [← sumN_single n k ((v - p k) * x k)]
  unfold dot; rw [← sumN_add]; congr 1; funext j
  unfold setAt
  by_cases h : j = k
  · subst h; simp; grind
  · simp [h]; grind

/-- One value changed. -/
theorem dot_setAt_right (k : Fin n) (v : Rat) (p x : Fin n → Rat) :
    dot p (setAt k v x) = dot p x + p k * (v - x k) := by
  rw [← sumN_single n k (p k * (v - x k))]
  unfold dot; rw [← sumN_add]; congr 1; funext j
  unfold setAt
  by_cases h : j = k
  · subst h; simp; grind
  · simp [h]; grind

/-! ### Small concrete data -/

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j = 0 then a else b
def o2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j = 0 then a else b
def r2 (a b : Fin n → Rat) : Fin 2 → Fin n → Rat := fun i => if i = 0 then a else b
def v1 (a : Rat) : Fin 1 → Rat := fun _ => a
def o1 (a : Option Rat) : Fin 1 → Option Rat := fun _ => a

theorem fin1 (j : Fin 1) : j = 0 := by omega
theorem fin2 (j : Fin 2) : j = 0 ∨ j = 1 := by omega
@[simp] theorem v2_0 (a b : Rat) : v2 a b 0 = a := rfl
@[simp] theorem v2_1 (a b : Rat) : v2 a b 1 = b := rfl
@[simp] theorem o2_0 (a b : Option Rat) : o2 a b 0 = a := rfl
@[simp] theorem o2_1 (a b : Option Rat) : o2 a b 1 = b := rfl
@[simp] theorem r2_0 (a b : Fin n → Rat) : r2 a b 0 = a := rfl
@[simp] theorem r2_1 (a b : Fin n → Rat) : r2 a b 1 = b := rfl
@[simp] theorem v1_0 (a : Rat) (j : Fin 1) : v1 a j = a := rfl
@[simp] theorem o1_0 (a : Option Rat) (j : Fin 1) : o1 a j = a := rfl

theorem dot_one (p x : Fin 1 → Rat) : dot p x = p 0 * x 0 := by unfold dot; rw [sumN_one]
theorem dot_two (p x : Fin 2 → Rat) : dot p x = p 0 * x 0 + p 1 * x 1 := by
  unfold dot; rw [sumN_two]
theorem agg_one (A : Fin 1 → Fin n → Rat) (y : Fin 1 → Rat) (j : Fin n) :
    agg A y j = A 0 j * y 0 := by unfold agg; rw [sumN_one]
theorem agg_two (A : Fin 2 → Fin n → Rat) (y : Fin 2 → Rat) (j : Fin n) :
    agg A y j = A 0 j * y 0 + A 1 j * y 1 := by unfold agg; rw [sumN_two]

theorem optSum_one' {f : Fin 1 → Option Rat} {a s : Rat} (h0 : f 0 = some a) (hs : a = s) :
    optSum 1 f = some s := by
  rw [optSum_of_all 1 f (fun _ => a) (by intro j; rw [fin1 j]; exact h0), sumN_one, hs]
theorem optSum_two' {f : Fin 2 → Option Rat} {a b s : Rat} (h0 : f 0 = some a)
    (h1 : f 1 = some b) (hs : a + b = s) : optSum 2 f = some s := by
  rw [optSum_of_all 2 f (v2 a b)
    (by intro j; rcases fin2 j with rfl | rfl <;> simp [h0, h1]), sumN_two]
  simp [hs]

/-! # R1. The aggregated row -/

/-- R1, sharp form: only the rows with a NONZERO multiplier have to hold at `x`. -/
theorem R1_support {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {y : Fin m → Rat}
    {ρ : Rat} {x : Fin n → Rat} (h : rho y rl ru = some ρ)
    (hx : ∀ i, y i ≠ 0 → RowHolds (A i) (rl i) (ru i) x) : ρ ≤ dot (agg A y) x := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  have h1 : ∀ i, g i ≤ y i * dot (A i) x := by
    intro i
    by_cases hy : y i = 0
    · have := hg i
      rw [hy, term_zero] at this
      have := Option.some.inj this
      rw [hy]; grind
    · exact term_le (hg i) (hx i hy).1 (hx i hy).2
  have h2 := sumN_le m _ _ h1
  have h3 := sumN_exchange m n A y x
  unfold dot at h2 ⊢
  unfold agg
  grind

/-- R1: ANY `y` whose `ρ` exists, any `x` that satisfies the rows. No box, no integrality,
no certificate. -/
theorem R1_row {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {y : Fin m → Rat}
    {ρ : Rat} {x : Fin n → Rat} (h : rho y rl ru = some ρ) (hx : RowsHold A rl ru x) :
    ρ ≤ dot (agg A y) x := R1_support h (fun i _ => hx i)

/-- R1: with every bound present, `ρ` is the sum the rows write. -/
theorem R1_rho_formula (y l u : Fin m → Rat) :
    rho y (fun i => some (l i)) (fun i => some (u i)) =
      some (sumN m (fun i => max (y i) 0 * l i - max (-(y i)) 0 * u i)) := by
  apply optSum_of_all
  intro i
  by_cases h1 : 0 < y i
  · rw [term_pos _ _ h1]; congr 1
    rw [show max (y i) 0 = y i by grind, show max (-(y i)) 0 = 0 by grind]; grind
  · by_cases h2 : y i < 0
    · rw [term_neg _ _ h2]; congr 1
      rw [show max (y i) 0 = 0 by grind, show max (-(y i)) 0 = -(y i) by grind]; grind
    · have h3 : y i = 0 := by grind
      rw [h3, term_zero]; congr 1
      rw [show max (0 : Rat) 0 = 0 by grind, show max (-(0 : Rat)) 0 = 0 by grind]; grind

/-- R1: `ρ` does not exist exactly when a multiplier leans on a missing bound. -/
theorem R1_rho_none_iff (y : Fin m → Rat) (rl ru : Fin m → Option Rat) :
    rho y rl ru = none ↔ ∃ i, (0 < y i ∧ rl i = none) ∨ (y i < 0 ∧ ru i = none) := by
  unfold rho
  rw [optSum_none_iff]
  constructor
  · rintro ⟨i, hi⟩; exact ⟨i, (term_eq_none_iff _ _ _).mp hi⟩
  · rintro ⟨i, hi⟩; exact ⟨i, (term_eq_none_iff _ _ _).mpr hi⟩

/-- R1 (b): `x + y ≥ 3`, `x − y ≤ 1`, ray (1, −1/2): the row is `0.5x + 1.5y ≥ 2.5`. -/
theorem R1b_example :
    agg (r2 (v2 1 1) (v2 1 (-1))) (v2 1 (-1/2)) = v2 (1/2) (3/2) ∧
    rho (v2 1 (-1/2)) (o2 (some 3) none) (o2 none (some 1)) = some (5/2) := by
  constructor
  · funext j
    rw [agg_two]
    rcases fin2 j with rfl | rfl <;> simp <;> grind
  · exact optSum_two' (term_pos 3 _ (by simp; try grind)) (term_neg 1 _ (by simp; try grind))
      (by simp; grind)

/-- R1 (c): on an equality row the term is `y·b` for `y` of either sign. -/
theorem R1c_equality (y b : Rat) : term y (some b) (some b) = some (y * b) := by
  by_cases h1 : 0 < y
  · exact term_pos b _ h1
  · by_cases h2 : y < 0
    · exact term_neg b _ h2
    · rw [show y = 0 by grind, term_zero]; congr 1; grind

/-- R1 (d), REFUTED for a multiplier on a missing bound read as 0: the row `x ≤ 2` (no lower
bound) with y = 1: "`x ≥ 0`" cuts off `x = −1`. `rho` is `none` there: the code must reject
the ray. (A negligible multiplier does the same: y = 1e-9 gives `1e-9·x ≥ 0`.) -/
theorem R1d_missing_bound (y : Rat) (hy : 0 < y) :
    rho (v1 y) (o1 none) (o1 (some 2)) = none ∧
    RowsHold (fun _ => v1 1) (o1 none) (o1 (some 2)) (v1 (-1)) ∧
    ¬ (0 ≤ dot (agg (fun _ => v1 1) (v1 y)) (v1 (-1))) := by
  refine ⟨(R1_rho_none_iff _ _ _).mpr ⟨0, Or.inl ⟨hy, rfl⟩⟩, fun i => ⟨?_, ?_⟩, ?_⟩
  · intro l hl; simp at hl
  · intro u hu; simp at hu; rw [dot_one]; simp; grind
  · rw [dot_one, agg_one]; simp; grind

/-! # R2. The certificate -/

/-- R2: the largest activity over the box below `ρ`: no point of the box satisfies the rows. -/
theorem R2_closes {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {y : Fin m → Rat}
    {ρ s : Rat} {lo hi : Fin n → Option Rat} (h : rho y rl ru = some ρ)
    (hs : maxAct (agg A y) lo hi = some s) (hlt : s < ρ) :
    ∀ x, InBox lo hi x → ¬ RowsHold A rl ru x := by
  intro x hb hr
  have := R1_row h hr
  have := dot_le_maxAct hs hb
  grind

/-- `farkasCheck`'s `used`: a multiplier that leans on a missing bound and is at most `tol`
(`1e-9·max|y|`) is set to 0. -/
def used (tol : Rat) (rl ru : Fin m → Option Rat) (y : Fin m → Rat) : Fin m → Rat :=
  fun i => if (term (y i) (rl i) (ru i)).isNone = true ∧ qabs (y i) ≤ tol then 0 else y i

theorem used_of_some {tol v : Rat} {rl ru : Fin m → Option Rat} {y : Fin m → Rat} {i : Fin m}
    (h : term (y i) (rl i) (ru i) = some v) : used tol rl ru y i = y i := by
  unfold used
  exact ite_neg (by rw [h]; simp)

/-- `farkasCheck`'s column term: the largest `z·x_j`; with the bound missing it is skipped when
`|z| ≤ tolC` (`1e-9·max|y|·` the column's largest entry), else there is no value. -/
def colTerm (tolC z : Rat) (lo hi : Option Rat) : Option Rat :=
  match top z lo hi with
  | some v => some v
  | none => if qabs z ≤ tolC then some 0 else none

/-- The exact number `farkasCheck` approximates by `value` (`none` = −∞). -/
def farkasValue (tol : Rat) (tolC : Fin n → Rat) (A : Fin m → Fin n → Rat)
    (rl ru : Fin m → Option Rat) (lo hi : Fin n → Option Rat) (y : Fin m → Rat) : Option Rat :=
  match rho (used tol rl ru y) rl ru,
    optSum n (fun j => colTerm (tolC j) (agg A (used tol rl ru y) j) (lo j) (hi j)) with
  | some ρ, some s => some (ρ - s)
  | _, _ => none

/-- R2, the converse: a positive value with NO SKIPPED COLUMN is the condition of `R2_closes`,
for the ray `used y` (the negligible multipliers set to zero in `p` AND in `ρ`). -/
theorem R2_farkasCheck {tol : Rat} {tolC : Fin n → Rat} {A : Fin m → Fin n → Rat}
    {rl ru : Fin m → Option Rat} {lo hi : Fin n → Option Rat} {y : Fin m → Rat} {v : Rat}
    (h : farkasValue tol tolC A rl ru lo hi y = some v) (hv : 0 < v)
    (hskip : ∀ j, top (agg A (used tol rl ru y) j) (lo j) (hi j) ≠ none) :
    ∃ ρ s, rho (used tol rl ru y) rl ru = some ρ ∧
      maxAct (agg A (used tol rl ru y)) lo hi = some s ∧ s < ρ ∧
      ∀ x, InBox lo hi x → ¬ RowsHold A rl ru x := by
  have e : (fun j => colTerm (tolC j) (agg A (used tol rl ru y) j) (lo j) (hi j)) =
      (fun j => top (agg A (used tol rl ru y) j) (lo j) (hi j)) := by
    funext j
    unfold colTerm
    cases ht : top (agg A (used tol rl ru y) j) (lo j) (hi j) with
    | none => exact absurd ht (hskip j)
    | some w => rfl
  unfold farkasValue at h
  rw [e] at h
  cases hr : rho (used tol rl ru y) rl ru with
  | none => rw [hr] at h; cases h
  | some ρ =>
    cases hs : optSum n (fun j => top (agg A (used tol rl ru y) j) (lo j) (hi j)) with
    | none => rw [hr, hs] at h; cases h
    | some s =>
      rw [hr, hs] at h
      have h' : ρ - s = v := Option.some.inj h
      have hlt : s < ρ := by grind
      exact ⟨ρ, s, rfl, hs, hlt, R2_closes hr hs hlt⟩

/-- R2, the converse REFUTED when a column is skipped: rows `x ≥ 1`, `(1 − 1e-10)·x ≤ 1 − 1e-10`,
`x` without bounds, y = (1, −1): `z = 1e-10` leans on the missing upper bound, is below
`1e-9·1·1` and is skipped; the value is 1e-10 > 0 and yet `x = 1` is feasible. The ROW
`1e-10·x ≥ 1e-10` is valid all the same (R1); its largest activity is +∞, so it closes
nothing. -/
theorem R2_skipped_column :
    farkasValue (1/1000000000) (v1 (1/1000000000)) (r2 (v1 1) (v1 (1 - 1/10000000000)))
      (o2 (some 1) none) (o2 none (some (1 - 1/10000000000))) (o1 none) (o1 none) (v2 1 (-1))
      = some (1/10000000000) ∧
    RowsHold (r2 (v1 1) (v1 (1 - 1/10000000000))) (o2 (some 1) none) (o2 none (some (1 - 1/10000000000)))
      (v1 1) ∧
    maxAct (agg (r2 (v1 1) (v1 (1 - 1/10000000000))) (v2 1 (-1))) (o1 none) (o1 none) = none := by
  have hu : used (1/1000000000) (o2 (some 1) none) (o2 none (some (1 - 1/10000000000))) (v2 1 (-1))
      = v2 1 (-1) := by
    funext i
    rcases fin2 i with rfl | rfl
    · exact used_of_some (term_pos 1 none (by simp; try grind))
    · exact used_of_some (term_neg _ none (by simp; try grind))
  have hz : ∀ j, agg (r2 (v1 1) (v1 (1 - 1/10000000000))) (v2 1 (-1)) j = 1/10000000000 := by
    intro j; rw [agg_two]; simp; grind
  have hr : rho (v2 1 (-1)) (o2 (some 1) none) (o2 none (some (1 - 1/10000000000)))
      = some (1/10000000000) :=
    optSum_two' (term_pos 1 _ (by simp; try grind)) (term_neg _ _ (by simp; try grind)) (by simp; grind)
  refine ⟨?_, ?_, ?_⟩
  · unfold farkasValue
    rw [hu, hr]
    have hc : optSum 1 (fun j => colTerm (v1 (1/1000000000) j)
        (agg (r2 (v1 1) (v1 (1 - 1/10000000000))) (v2 1 (-1)) j) (o1 none j) (o1 none j)) = some 0 := by
      refine optSum_one' (a := 0) ?_ rfl
      show colTerm _ _ _ _ = _
      rw [hz]
      unfold colTerm
      simp only [o1_0, v1_0]
      rw [top_pos_none none (by grind)]
      have : qabs (1/10000000000 : Rat) ≤ 1/1000000000 := by unfold qabs; rw [ite_neg (by grind)]; grind
      simp only [this, ite_true]
    rw [hc]
    show some _ = some _
    congr 1; grind
  · intro i
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => by simp at hu⟩
      simp at hl; rw [dot_one]; simp; grind
    · refine ⟨fun l hl => by simp at hl, fun u hu => ?_⟩
      simp only [o2_1, Option.some.injEq] at hu
      rw [dot_one]; simp only [r2_1, v1_0]; grind
  · apply optSum_none_iff.mpr
    refine ⟨0, ?_⟩
    rw [hz]; exact top_pos_none _ (by grind)

/-! # R3. Valid everywhere, so valid at every node -/

/-- The integer-feasible set: rows, box, and `x_j` integer for `j ∈ I`. -/
def IntFeasible (P : LP m n) (I : Fin n → Prop) (x : Fin n → Rat) : Prop :=
  Feasible P x ∧ ∀ j, I j → ∃ k : Int, x j = (k : Rat)

/-- R3, the general form: `F` any set of points all of which satisfy the rows aggregated.
(`F`: the integer-feasible set, or `F ∧ {f < c}` when a row is valid only below `c`.) -/
theorem R3_valid {F : (Fin n → Rat) → Prop} {A : Fin m → Fin n → Rat}
    {rl ru : Fin m → Option Rat} {y : Fin m → Rat} {ρ : Rat}
    (hF : ∀ x, F x → ∀ i, y i ≠ 0 → RowHolds (A i) (rl i) (ru i) x)
    (h : rho y rl ru = some ρ) : ValidFor F (fun x => ρ ≤ dot (agg A y) x) :=
  fun x hx => R1_support h (hF x hx)

/-- R3 (a): the row of the original rows holds on all of `F`. -/
theorem R3a_original_rows {P : LP m n} {I : Fin n → Prop} {y : Fin m → Rat} {ρ : Rat}
    (h : rho y P.rl P.ru = some ρ) :
    ValidFor (IntFeasible P I) (fun x => ρ ≤ dot (agg P.A y) x) :=
  R3_valid (fun _ hx i _ => hx.1.2 i) h

/-- R3 (a): a node (any box) closed by a row valid for `F` holds no point of `F`. -/
theorem R3a_closes_sibling {F : (Fin n → Rat) → Prop} {p : Fin n → Rat} {a s : Rat}
    {lo hi : Fin n → Option Rat} (hrow : ValidFor F (fun x => a ≤ dot p x))
    (hs : maxAct p lo hi = some s) (hlt : s < a) : ∀ x, F x → ¬ InBox lo hi x := by
  intro x hx hb
  have h1 : a ≤ dot p x := hrow x hx
  have := dot_le_maxAct hs hb
  grind

/-- R3 (b): the node LP's rows are the original ones and `q` cut rows valid on `F`; `z` are the
cut rows' multipliers. The row with BOTH parts in `p` and in `ρ` holds on `F`. -/
theorem R3b_with_cuts {q : Nat} {P : LP m n} {I : Fin n → Prop} {C : Fin q → Fin n → Rat}
    {cl cu : Fin q → Option Rat} {y : Fin m → Rat} {z : Fin q → Rat} {ρ σ : Rat}
    (hcut : ∀ x, IntFeasible P I x → RowsHold C cl cu x)
    (h : rho y P.rl P.ru = some ρ) (hz : rho z cl cu = some σ) :
    ValidFor (IntFeasible P I) (fun x => ρ + σ ≤ dot (fun j => agg P.A y j + agg C z j) x) := by
  intro x hx
  have h1 : ρ ≤ dot (agg P.A y) x := R3a_original_rows h x hx
  have h2 := R1_row hz (hcut x hx)
  show _ ≤ dot _ x
  rw [dot_add_left]; grind

/-- R3 (b), "from the original rows alone" in BOTH `p` and `ρ`: this row is VALID (it is R1 for
`y` with zeros on the cut rows). What it loses is the certificate, not validity. -/
theorem R3b_original_part_is_valid {F : (Fin n → Rat) → Prop} {A : Fin m → Fin n → Rat}
    {rl ru : Fin m → Option Rat} {y : Fin m → Rat} {ρ : Rat} (isCut : Fin m → Bool)
    (hF : ∀ x, F x → ∀ i, isCut i = false → RowHolds (A i) (rl i) (ru i) x)
    (h : rho (fun i => if isCut i then 0 else y i) rl ru = some ρ) :
    ValidFor F (fun x => ρ ≤ dot (agg A (fun i => if isCut i then 0 else y i)) x) := by
  refine R3_valid (fun x hx i hi => hF x hx i ?_) h
  cases hc : isCut i with
  | false => rfl
  | true => simp [hc] at hi

/-- The points of R3 (b)'s instances: `x` integer, `1 ≤ 2x ≤ 3`: only `x = 1`. -/
def oneF (x : Fin 1 → Rat) : Prop := (1 ≤ 2 * x 0 ∧ 2 * x 0 ≤ 3) ∧ ∃ k : Int, x 0 = (k : Rat)

theorem oneF_iff (x : Fin 1 → Rat) : oneF x ↔ x 0 = 1 := by
  constructor
  · rintro ⟨⟨h1, h2⟩, k, hk⟩
    have a1 : ((0 : Int) : Rat) < (k : Rat) := by rw [← hk]; simp; grind
    have a2 : (k : Rat) < ((2 : Int) : Rat) := by rw [← hk]; simp; grind
    have b1 := Rat.intCast_lt_intCast.mp a1
    have b2 := Rat.intCast_lt_intCast.mp a2
    have : k = 1 := by omega
    rw [hk, this]; simp
  · intro h; exact ⟨⟨by grind, by grind⟩, 1, by simp [h]⟩

/-- R3 (b), the instance: original row `1 ≤ 2x ≤ 3` (x integer), cut `x ≥ 1`, ray (0, 1).
* the row with the cut, `x ≥ 1`, holds on `F` and closes the node `x ≤ 0`;
* the original rows alone give `0 ≥ 0`: valid, closes no box;
* `p` from the original rows with the full `ρ` is `0 ≥ 1`: it closes EVERY node, `F`'s point
  included;
* (R9 (c)) `x = 1/2` satisfies the original row and not the pool row. -/
theorem R3b_cut_multiplier_instance :
    (∀ x, oneF x → RowsHold (r2 (v1 2) (v1 1)) (o2 (some 1) (some 1)) (o2 (some 3) none) x) ∧
    rho (v2 0 1) (o2 (some 1) (some 1)) (o2 (some 3) none) = some 1 ∧
    agg (r2 (v1 2) (v1 1)) (v2 0 1) = v1 1 ∧
    maxAct (v1 1) (o1 none) (o1 (some 0)) = some 0 ∧
    (rho (v1 0) (o1 (some 1)) (o1 (some 3)) = some 0 ∧
      agg (fun _ => v1 2 : Fin 1 → Fin 1 → Rat) (v1 0) = v1 0 ∧
      ∀ lo hi, maxAct (v1 0) lo hi = some 0) ∧
    (oneF (v1 1) ∧ ¬ ((1 : Rat) ≤ dot (v1 0) (v1 1))) ∧
    (RowHolds (v1 2) (some 1) (some 3) (v1 (1/2)) ∧ ¬ ((1 : Rat) ≤ dot (v1 1) (v1 (1/2)))) := by
  refine ⟨?_, ?_, ?_, ?_, ⟨?_, ?_, ?_⟩, ⟨?_, ?_⟩, ⟨⟨?_, ?_⟩, ?_⟩⟩
  · intro x hx
    have h := (oneF_iff x).mp hx
    intro i
    rcases fin2 i with rfl | rfl
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · simp at hl; rw [dot_one, h]; simp; grind
      · simp at hu; rw [dot_one, h]; simp; grind
    · refine ⟨fun l hl => ?_, fun u hu => by simp at hu⟩
      simp at hl; rw [dot_one, h]; simp; grind
  · exact optSum_two' (term_zero _ _) (term_pos 1 _ (by simp; try grind)) (by simp; try grind)
  · funext j; rw [agg_two]; simp; try grind
  · exact optSum_one' (top_pos 0 _ (by simp; try grind)) (by simp; try grind)
  · exact optSum_one' (term_zero _ _) rfl
  · funext j; rw [agg_one]; simp; try grind
  · intro lo hi; exact optSum_one' (top_zero _ _) rfl
  · exact (oneF_iff _).mpr rfl
  · rw [dot_one]; simp; try grind
  · intro l hl; simp at hl; rw [dot_one]; simp; grind
  · intro u hu; simp at hu; rw [dot_one]; simp; grind
  · rw [dot_one]; simp; grind

/-- R3 (b), the other mixture: cut `x ≤ 1`, ray −1 on it: the row is `−x ≥ −1`; with the cut in
`p` and left out of `ρ` it reads `−x ≥ 0` and cuts off the feasible `x = 1`. -/
theorem R3b_rho_without_cut_cuts_a_point :
    rho (v1 (-1)) (o1 none) (o1 (some 1)) = some (-1) ∧
    agg (fun _ => v1 1 : Fin 1 → Fin 1 → Rat) (v1 (-1)) = v1 (-1) ∧
    oneF (v1 1) ∧ (-1 : Rat) ≤ dot (v1 (-1)) (v1 1) ∧ ¬ ((0 : Rat) ≤ dot (v1 (-1)) (v1 1)) := by
  refine ⟨optSum_one' (term_neg 1 _ (by simp; try grind)) (by simp; try grind), ?_,
    (oneF_iff _).mpr rfl, ?_, ?_⟩
  · funext j; rw [agg_one]; simp; try grind
  · rw [dot_one]; simp; try grind
  · rw [dot_one]; simp; try grind

/-- R3 (c): rows that hold only on `F ∧ S` (a subtree `S`) give a row valid on `F ∧ S`. -/
theorem R3c_subtree_only {F S : (Fin n → Rat) → Prop} {A : Fin m → Fin n → Rat}
    {rl ru : Fin m → Option Rat} {y : Fin m → Rat} {ρ : Rat}
    (hF : ∀ x, F x → S x → ∀ i, y i ≠ 0 → RowHolds (A i) (rl i) (ru i) x)
    (h : rho y rl ru = some ρ) : ValidFor (Both F S) (fun x => ρ ≤ dot (agg A y) x) :=
  R3_valid (fun x hx i hi => hF x hx.1 hx.2 i hi) h

/-- R3 (c), the instance: row `x + y ≥ 1`, the branching `x ≤ 0` written as a row, node box
`y ≤ 0`: ray (1, −1), pooled row `y ≥ 1`. It closes its own node and cuts off the feasible
`(1, 0)` of the other subtree. -/
theorem R3c_local_row_cuts_elsewhere :
    agg (r2 (v2 1 1) (v2 1 0)) (v2 1 (-1)) = v2 0 1 ∧
    rho (v2 1 (-1)) (o2 (some 1) none) (o2 none (some 0)) = some 1 ∧
    maxAct (v2 0 1) (o2 (some 0) (some 0)) (o2 (some 1) (some 0)) = some 0 ∧
    RowHolds (v2 1 1) (some 1) none (v2 1 0) ∧ ¬ ((1 : Rat) ≤ dot (v2 0 1) (v2 1 0)) := by
  refine ⟨?_, ?_, ?_, ⟨?_, ?_⟩, ?_⟩
  · funext j; rw [agg_two]; rcases fin2 j with rfl | rfl <;> simp <;> try grind
  · exact optSum_two' (term_pos 1 _ (by simp; try grind)) (term_neg 0 _ (by simp; try grind))
      (by simp; try grind)
  · exact optSum_two' (top_zero _ _) (top_pos 0 _ (by simp; try grind)) (by simp; try grind)
  · intro l hl; simp at hl; rw [dot_two]; simp; grind
  · intro u hu; simp at hu
  · rw [dot_two]; simp; try grind

/-- R3 (d): aggregated rows (cuts) that hold only below a cutoff `c`, for instance separated
against bounds from reduced-cost fixing, give a row valid only below `c`. -/
theorem R3d_rows_valid_below {f : (Fin n → Rat) → Rat} {F : (Fin n → Rat) → Prop} {c : Rat}
    {A : Fin m → Fin n → Rat} {rl ru : Fin m → Option Rat} {y : Fin m → Rat} {ρ : Rat}
    (hF : ∀ x, F x → f x < c → ∀ i, y i ≠ 0 → RowHolds (A i) (rl i) (ru i) x)
    (h : rho y rl ru = some ρ) : ValidBelow f F c (fun x => ρ ≤ dot (agg A y) x) :=
  fun x hx hc => R1_support h (hF x hx hc)

/-! # R4. Cleaning -/

/-- R4, the general form: replace the coefficients `p` by ANY `p'` and lower the constant by the
largest value of `(p − p')·x` over the box. Dropping, raising and an error in `p` are cases. -/
theorem R4_general {p p' x : Fin n → Rat} {lo hi : Fin n → Option Rat} {a δ : Rat}
    (hδ : maxAct (fun j => p j - p' j) lo hi = some δ) (hb : InBox lo hi x)
    (hrow : a ≤ dot p x) : a - δ ≤ dot p' x := by
  have h1 := dot_le_maxAct hδ hb
  have h2 := dot_diff p p' x
  grind

/-- `p` without the columns of `S`. -/
def dropped (S : Fin n → Bool) (p : Fin n → Rat) : Fin n → Rat :=
  fun j => if S j then 0 else p j

/-- The sum of the dropped terms' largest values; `none` if a needed bound is missing. -/
def dropSum (S : Fin n → Bool) (p : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  optSum n (fun j => if S j then top (p j) (lo j) (hi j) else some 0)

theorem dropSum_eq (S : Fin n → Bool) (p : Fin n → Rat) (lo hi : Fin n → Option Rat) :
    maxAct (fun j => p j - dropped S p j) lo hi = dropSum S p lo hi := by
  unfold maxAct dropSum dropped
  congr 1; funext j
  show top (p j - (if S j = true then 0 else p j)) (lo j) (hi j) = _
  by_cases h : S j = true
  · rw [ite_pos h, ite_pos h, show p j - 0 = p j by grind]
  · rw [ite_neg h, ite_neg h, show p j - p j = 0 by grind, top_zero]

/-- R4 (a), (b): terms dropped at a box valid for `F`, the constant lowered by their largest
values and by any further `r ≥ 0`: valid for `F`. -/
theorem R4a_drop {F : (Fin n → Rat) → Prop} {S : Fin n → Bool} {p : Fin n → Rat}
    {lo hi : Fin n → Option Rat} {a δ r : Rat} (hrow : ValidFor F (fun x => a ≤ dot p x))
    (hG : ValidFor F (InBox lo hi)) (hδ : dropSum S p lo hi = some δ) (hr : 0 ≤ r) :
    ValidFor F (fun x => a - δ - r ≤ dot (dropped S p) x) := by
  intro x hx
  have h1 := R4_general (p := p) (p' := dropped S p) (by rw [dropSum_eq]; exact hδ) (hG x hx) (hrow x hx)
  show _ ≤ dot _ x
  grind

/-- R4 (b): the relaxation of the rows, `1e-9·(1 + |a|)`. -/
theorem R4b_relaxation {F : (Fin n → Rat) → Prop} {p : Fin n → Rat} {a : Rat}
    (hrow : ValidFor F (fun x => a ≤ dot p x)) :
    ValidFor F (fun x => a - 1/1000000000 * (1 + qabs a) ≤ dot p x) := by
  intro x hx
  have h1 : a ≤ dot p x := hrow x hx
  have h2 := Rat.mul_nonneg (show (0 : Rat) ≤ 1/1000000000 by grind)
    (show 0 ≤ 1 + qabs a by have := qabs_nonneg a; grind)
  show _ ≤ dot p x
  grind

/-- R4 (a), one term, `p_k > 0`: the constant falls by `p_k·u_k`; only `x_k ≤ u_k` is used. -/
theorem R4a_one_term_pos {p x : Fin n → Rat} {k : Fin n} {a u : Rat} (hp : 0 < p k)
    (hu : x k ≤ u) (hrow : a ≤ dot p x) : a - p k * u ≤ dot (setAt k 0 p) x := by
  rw [dot_setAt]
  have := Rat.mul_le_mul_of_nonneg_left hu (Rat.le_of_lt hp)
  grind

/-- R4 (a), one term, `p_k < 0`: the constant falls by `p_k·l_k`. -/
theorem R4a_one_term_neg {p x : Fin n → Rat} {k : Fin n} {a l : Rat} (hp : p k < 0)
    (hl : l ≤ x k) (hrow : a ≤ dot p x) : a - p k * l ≤ dot (setAt k 0 p) x := by
  rw [dot_setAt]
  have := Rat.mul_le_mul_of_nonneg_left hl (show 0 ≤ -(p k) by grind)
  grind

/-- CUT-03.4's other way, raising `p_k > 0` to `φ` at the LOWER bound, is valid too. -/
theorem R4f_raise_pos {p x : Fin n → Rat} {k : Fin n} {a l φ : Rat} (hφ : p k ≤ φ)
    (hl : l ≤ x k) (hrow : a ≤ dot p x) : a + (φ - p k) * l ≤ dot (setAt k φ p) x := by
  rw [dot_setAt]
  have := Rat.mul_le_mul_of_nonneg_left hl (show 0 ≤ φ - p k by grind)
  grind

/-- The mirror: `p_k < 0` lowered to `φ` at the UPPER bound. -/
theorem R4f_raise_neg {p x : Fin n → Rat} {k : Fin n} {a u φ : Rat} (hφ : φ ≤ p k)
    (hu : x k ≤ u) (hrow : a ≤ dot p x) : a + (φ - p k) * u ≤ dot (setAt k φ p) x := by
  rw [dot_setAt]
  have := Rat.mul_le_mul_of_nonneg_left hu (show 0 ≤ p k - φ by grind)
  grind

/-- R4 (c), REFUTED with the wrong end: `x + y ≥ 1` on [0, 1]²; dropping `y` at its smallest
value 0 gives `x ≥ 1`, which cuts off `(0, 1)`. -/
theorem R4c_wrong_end :
    InBox (o2 (some 0) (some 0)) (o2 (some 1) (some 1)) (v2 0 1) ∧
    (1 : Rat) ≤ dot (v2 1 1) (v2 0 1) ∧ ¬ ((1 : Rat) - 1 * 0 ≤ dot (setAt 1 0 (v2 1 1)) (v2 0 1)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp at hl <;> simp <;> grind
  · rw [dot_two]; simp; try grind
  · rw [dot_setAt, dot_two]; simp; try grind

/-- R4 (d), REFUTED without the bound: `x + y ≥ 1`, `y ≥ 0` without an upper bound: NO constant
`b` makes `x ≥ b` valid. -/
theorem R4d_missing_bound (b : Rat) :
    ∃ x : Fin 2 → Rat, InBox (o2 none (some 0)) (o2 none none) x ∧
      1 ≤ dot (v2 1 1) x ∧ ¬ (b ≤ dot (setAt 1 0 (v2 1 1)) x) := by
  have h0 := qabs_nonneg (2 - b)
  have h1 : 2 - b ≤ qabs (2 - b) := by
    unfold qabs; by_cases h : 2 - b < 0 <;> simp [h] <;> grind
  refine ⟨v2 (b - 1) (qabs (2 - b)), ?_, ?_, ?_⟩
  · intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp at hl <;> simp <;> grind
  · rw [dot_two]; simp; grind
  · rw [dot_setAt, dot_two]; simp; grind

/-- A cleaned row need not close the node it came from: `x + y ≥ 3`, node `x ≤ 0`, `y ≤ 1`:
largest activity 1 < 3; `y` dropped at its global bound 10 leaves `x ≥ −7`, which the node
satisfies. The "would close its own node" test before cleaning says nothing after it. -/
theorem R4g_cleaned_row_may_not_close :
    maxAct (v2 1 1) (o2 (some 0) (some 0)) (o2 (some 0) (some 1)) = some 1 ∧
    dropSum (fun j => j == 1) (v2 1 1) (o2 (some 0) (some 0)) (o2 (some 5) (some 10)) = some 10 ∧
    InBox (o2 (some 0) (some 0)) (o2 (some 0) (some 1)) (v2 0 0) ∧
    (3 : Rat) - 10 - 0 ≤ dot (dropped (fun j => j == 1) (v2 1 1)) (v2 0 0) := by
  refine ⟨optSum_two' (top_pos 0 _ (by simp; try grind)) (top_pos 1 _ (by simp; try grind))
      (by simp; try grind), ?_, ?_, ?_⟩
  · refine optSum_two' (a := 0) (b := 10) (by simp) ?_ (by grind)
    show (if ((1 : Fin 2) == 1) = true then top _ _ _ else some 0) = some 10
    simp only [beq_self_eq_true, ite_true, v2_1, o2_1]
    rw [top_pos 10 _ (by grind)]; congr 1; grind
  · intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp at hl <;> simp <;> grind
  · rw [dot_two]; simp [dropped]; try grind

/-! ### R4 (e): bounds valid only below the cutoff -/

/-- R4 (e), the other way out: a ray row of the original rows, cleaned at the PROBLEM's own
bounds and relaxed by `r ≥ 0`, holds at every integer-feasible point. -/
theorem R4e_original_bounds {P : LP m n} {I : Fin n → Prop} {y : Fin m → Rat} {ρ δ r : Rat}
    {S : Fin n → Bool} (h : rho y P.rl P.ru = some ρ)
    (hδ : dropSum S (agg P.A y) P.xl P.xu = some δ) (hr : 0 ≤ r) :
    ValidFor (IntFeasible P I) (fun x => ρ - δ - r ≤ dot (dropped S (agg P.A y)) x) :=
  R4a_drop (R3a_original_rows h) (fun _ hx => hx.1.1) hδ hr

/-- R4 (e), what is true: row valid for `F`, box valid below `c`: the cleaned row is valid
below `c`. -/
theorem R4e_clean_below {f : (Fin n → Rat) → Rat} {F : (Fin n → Rat) → Prop} {S : Fin n → Bool}
    {p : Fin n → Rat} {lo hi : Fin n → Option Rat} {a δ r c : Rat}
    (hrow : ValidBelow f F c (fun x => a ≤ dot p x)) (hG : ValidBelow f F c (InBox lo hi))
    (hδ : dropSum S p lo hi = some δ) (hr : 0 ≤ r) :
    ValidBelow f F c (fun x => a - δ - r ≤ dot (dropped S p) x) :=
  fun x hx hc => R4a_drop (F := fun x => F x ∧ f x < c) (fun x h => hrow x h.1 h.2)
    (fun x h => hG x h.1 h.2) hδ hr x ⟨hx, hc⟩

/-- `x ∈ {0,1}`, `y` integer in [0, 1e9], `x + 1e-9·y ≥ 1`. -/
def eF (x : Fin 2 → Rat) : Prop :=
  (x 0 = 0 ∨ x 0 = 1) ∧ (∃ k : Int, x 1 = (k : Rat)) ∧ (0 ≤ x 1 ∧ x 1 ≤ 1000000000) ∧
    1 ≤ dot (v2 1 (1/1000000000)) x

/-- R4 (e), REFUTED for "holds at every feasible point": the row `x + 1e-9·y ≥ 1`, `f = y`,
incumbent of value 1. `y ≤ 0` is valid below the cutoff 1 (the better point `(1, 0)` has it).
Cleaning at that bound gives `x ≥ 1`, relaxed by 2e-9; the feasible point `(0, 1e9)` violates
it by about 1. Cleaning at the original bound 1e9 gives `x ≥ 0`, valid everywhere. -/
theorem R4e_cutoff_bound_breaks_enumeration :
    ValidFor eF (fun x => 1 ≤ dot (v2 1 (1/1000000000)) x) ∧
    ValidBelow (fun x => x 1) eF 1 (InBox (o2 (some 0) (some 0)) (o2 (some 1) (some 0))) ∧
    dropSum (fun j => j == 1) (v2 1 (1/1000000000)) (o2 (some 0) (some 0)) (o2 (some 1) (some 0))
      = some 0 ∧
    (eF (v2 1 0) ∧ (v2 1 0) 1 < 1) ∧
    (eF (v2 0 (1000000000)) ∧
      ¬ ((1 : Rat) - 0 - 1/1000000000 * (1 + qabs 1) ≤
          dot (dropped (fun j => j == 1) (v2 1 (1/1000000000))) (v2 0 (1000000000)))) ∧
    dropSum (fun j => j == 1) (v2 1 (1/1000000000)) (o2 (some 0) (some 0)) (o2 (some 1) (some (1000000000)))
      = some 1 := by
  have q1 : qabs 1 = 1 := by unfold qabs; rw [ite_neg (by grind)]
  refine ⟨fun x hx => hx.2.2.2, ?_, ?_, ⟨⟨Or.inr rfl, ⟨0, by simp⟩, ⟨by simp, by simp; try grind⟩, ?_⟩, ?_⟩,
    ⟨⟨Or.inl rfl, ⟨1000000000, by simp⟩, ⟨by simp; try grind, by simp⟩, ?_⟩, ?_⟩, ?_⟩
  · rintro x ⟨h0, ⟨k, hk⟩, ⟨h1, _⟩, _⟩ hc
    have hc' : (k : Rat) < ((1 : Int) : Rat) := by rw [← hk]; simpa using hc
    have hk1 := Rat.intCast_lt_intCast.mp hc'
    have hk2 : (k : Rat) ≤ ((0 : Int) : Rat) := Rat.intCast_le_intCast.mpr (by omega)
    have hy : x 1 ≤ 0 := by rw [hk]; simpa using hk2
    intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp at hl <;> grind
  · refine optSum_two' (a := 0) (b := 0) (by simp) ?_ (by grind)
    show (if ((1 : Fin 2) == 1) = true then top _ _ _ else some 0) = some 0
    simp only [beq_self_eq_true, ite_true, v2_1, o2_1]
    rw [top_pos 0 _ (by grind)]; congr 1; grind
  · rw [dot_two]; simp; try grind
  · simp; try grind
  · rw [dot_two]; simp; try grind
  · rw [dot_two, q1]; simp [dropped]; grind
  · refine optSum_two' (a := 0) (b := 1) (by simp) ?_ (by grind)
    show (if ((1 : Fin 2) == 1) = true then top _ _ _ else some 0) = some 1
    simp only [beq_self_eq_true, ite_true, v2_1, o2_1]
    rw [top_pos _ _ (by grind)]; congr 1; grind

section Search
variable {α : Type}

/-- R4 (e): a node `N` closed by a row `R` valid below `c`: every point of `F` in the node has
value at least `c`. The node may claim `c`, NOT +∞. -/
theorem R4e_close {f : α → Rat} {F N R : α → Prop} {c : Rat} (hR : ValidBelow f F c R)
    (hempty : ∀ x, N x → ¬ R x) : IsBound f (Both F N) c := by
  intro x hx
  by_cases h : f x < c
  · exact absurd (hR x hx.1 h) (hempty x hx.2)
  · grind

/-- R4 (e): a bound `T` implied by such a row on a node's box keeps every point below `c`. -/
theorem R4e_tighten {f : α → Rat} {F N R T : α → Prop} {c : Rat} (hR : ValidBelow f F c R)
    (himp : ∀ x, R x → N x → T x) : ValidBelow f (Both F N) c T :=
  fun x hx hc => himp x (hR x hx.1 hc) hx.2

/-- R4 (e): the minimum over `F` is still `min(c, minimum over what is kept)`. -/
theorem R4e_minimum {f : α → Rat} {F T : α → Prop} {c : Rat} {xs x0 : α}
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

/-- R4 (e): a row cleaned under an older, larger cutoff stays valid below a later one. -/
theorem R4e_later_cutoff {f : α → Rat} {F R : α → Prop} {c c' : Rat}
    (h : ValidBelow f F c R) (hc : c' ≤ c) : ValidBelow f F c' R :=
  fun x hx hx' => h x hx (by grind)

end Search

/-! # R5. `tightenExtra`: rule M1 on a pool row -/

/-- R5 (a): the largest activity below `a`: no point of the box satisfies the row. -/
theorem R5a_closes {p : Fin n → Rat} {lo hi : Fin n → Option Rat} {a s : Rat}
    (hs : maxAct p lo hi = some s) (hlt : s < a) : ∀ x, InBox lo hi x → ¬ (a ≤ dot p x) := by
  intro x hb hr
  have := dot_le_maxAct hs hb
  grind

theorem rest_le {p x : Fin n → Rat} {lo hi : Fin n → Option Rat} {k : Fin n} {U : Rat}
    (hU : maxRest p lo hi k = some U) (hb : InBox lo hi x) : dot p x - p k * x k ≤ U := by
  have := dot_le_maxAct hU hb
  rw [dot_setAt] at this
  grind

/-- R5 (b), `p_k > 0`: a LOWER bound. -/
theorem R5b_lower {p x : Fin n → Rat} {lo hi : Fin n → Option Rat} {k : Fin n} {a U : Rat}
    (hp : 0 < p k) (hU : maxRest p lo hi k = some U) (hb : InBox lo hi x)
    (hrow : a ≤ dot p x) : (a - U) / p k ≤ x k := by
  have h1 := rest_le hU hb
  have e := mul_div_cancel_of_ne (y := a - U) (show p k ≠ 0 by grind)
  by_cases h : (a - U) / p k ≤ x k
  · exact h
  · have := Rat.mul_pos hp (show 0 < (a - U) / p k - x k by grind)
    grind

/-- R5 (b), `p_k < 0`: the same quotient is an UPPER bound. -/
theorem R5b_upper {p x : Fin n → Rat} {lo hi : Fin n → Option Rat} {k : Fin n} {a U : Rat}
    (hp : p k < 0) (hU : maxRest p lo hi k = some U) (hb : InBox lo hi x)
    (hrow : a ≤ dot p x) : x k ≤ (a - U) / p k := by
  have h1 := rest_le hU hb
  have e := mul_div_cancel_of_ne (y := a - U) (show p k ≠ 0 by grind)
  by_cases h : x k ≤ (a - U) / p k
  · exact h
  · have := Rat.mul_pos (show 0 < -(p k) by grind) (show 0 < x k - (a - U) / p k by grind)
    grind

/-- c is the ceiling of q (BoundTightening.lean). -/
def IsCeil (c : Int) (q : Rat) : Prop := q ≤ (c : Rat) ∧ (c : Rat) - 1 < q

/-- BoundTightening.lean, copied. -/
theorem int_le_of_sub_one_lt {c z : Int} (h : (c : Rat) - 1 < (z : Rat)) : c ≤ z := by
  have h1 : ((c - 1 : Int) : Rat) < ((z : Int) : Rat) := by
    rw [Rat.intCast_sub]; exact h
  have := Rat.intCast_lt_intCast.mp h1
  omega

/-- R5 (b), an integer column: the lower bound rounds up, the upper bound down, after any
outward allowance `ε ≥ 0`. This is the only place where integrality is used (R9 (d)). -/
theorem R5b_integer {q ε : Rat} {z : Int} (hε : 0 ≤ ε) :
    (∀ c, q ≤ (z : Rat) → IsCeil c (q - ε) → c ≤ z) ∧
    (∀ g, (z : Rat) ≤ q → IsFloor g (q + ε) → z ≤ g) := by
  constructor
  · intro c h hc; apply int_le_of_sub_one_lt; have := hc.2; grind
  · intro g h hg; apply int_le_of_lt_add_one; have := hg.2; grind

/-- R5 (c): `x + y ≥ 3` on [0, 2]²: both quotients are 1, both bounds are attained, and with
`x ≤ 0` the largest activity 2 is below 3. -/
theorem R5c_example :
    (∀ k, maxRest (v2 1 1) (o2 (some 0) (some 0)) (o2 (some 2) (some 2)) k = some 2) ∧
    (∀ k : Fin 2, ((3 : Rat) - 2) / (v2 1 1) k = 1) ∧
    ((3 : Rat) ≤ dot (v2 1 1) (v2 1 2) ∧ (3 : Rat) ≤ dot (v2 1 1) (v2 2 1)) ∧
    maxAct (v2 1 1) (o2 (some 0) (some 0)) (o2 (some 0) (some 2)) = some 2 := by
  refine ⟨?_, ?_, ⟨?_, ?_⟩, ?_⟩
  · intro k
    unfold maxRest maxAct
    rcases fin2 k with rfl | rfl
    · refine optSum_two' (a := 0) (b := 1 * 2) (s := 2) ?_ ?_ (by grind)
      · exact top_zero _ _
      · exact top_pos (t := 1) 2 (some 0) (by grind)
    · refine optSum_two' (a := 1 * 2) (b := 0) (s := 2) ?_ ?_ (by grind)
      · exact top_pos (t := 1) 2 (some 0) (by grind)
      · exact top_zero _ _
  · intro k; rcases fin2 k with rfl | rfl <;> simp <;> grind
  · rw [dot_two]; simp; try grind
  · rw [dot_two]; simp; try grind
  · exact optSum_two' (top_pos 0 _ (by simp; try grind)) (top_pos 2 _ (by simp; try grind))
      (by simp; try grind)

theorem exists_push {q : Rat} (hq : q ≠ 0) (w : Rat) :
    ∃ t, w ≤ q * t ∧ (0 < q → 0 ≤ t) ∧ (q < 0 → t ≤ 0) := by
  by_cases hw : w ≤ 0
  · exact ⟨0, by grind, by grind, by grind⟩
  · have e := mul_div_cancel_of_ne (y := w) hq
    refine ⟨w / q, by grind, fun h => ?_, fun h => ?_⟩
    · by_cases h1 : 0 ≤ w / q
      · exact h1
      · have := Rat.mul_pos h (show 0 < -(w / q) by grind); grind
    · by_cases h1 : w / q ≤ 0
      · exact h1
      · have := Rat.mul_pos (show 0 < -q by grind) (show 0 < w / q by grind); grind

/-- R5 (d): if ANOTHER column `i` lacks the bound the row needs, nothing follows for `x_k`:
every value `x_k` takes in the box is taken by a point of the box that satisfies the row. -/
theorem R5d_nothing_follows {p x0 : Fin n → Rat} {lo hi : Fin n → Option Rat} {i k : Fin n}
    (hik : k ≠ i) (hmiss : (0 < p i ∧ hi i = none) ∨ (p i < 0 ∧ lo i = none))
    (hx0 : InBox lo hi x0) (a : Rat) : ∃ x, InBox lo hi x ∧ x k = x0 k ∧ a ≤ dot p x := by
  obtain ⟨t, h1, h2, h3⟩ := exists_push (show p i ≠ 0 by grind) (a - dot p x0)
  refine ⟨setAt i (x0 i + t) x0, ?_, by simp [setAt, hik], ?_⟩
  · intro j
    by_cases hj : j = i
    · subst hj
      simp only [setAt, ite_true]
      rcases hmiss with ⟨hp, hn⟩ | ⟨hp, hn⟩
      · refine ⟨fun l hl => ?_, fun u hu => by rw [hn] at hu; cases hu⟩
        have := (hx0 j).1 l hl; have := h2 hp; grind
      · refine ⟨fun l hl => by (rw [hn] at hl; cases hl), fun u hu => ?_⟩
        have := (hx0 j).2 u hu; have := h3 hp; grind
    · simp only [setAt, hj, ite_false]; exact hx0 j
  · rw [dot_setAt_right]; grind

/-- R5 (e): the tolerance `τ ≥ 0`: a node closed at `a − τ` is infeasible for the row. -/
theorem R5e_tolerance {p : Fin n → Rat} {lo hi : Fin n → Option Rat} {a s τ : Rat}
    (hτ : 0 ≤ τ) (hs : maxAct p lo hi = some s) (hlt : s < a - τ) :
    ∀ x, InBox lo hi x → ¬ (a ≤ dot p x) := R5a_closes hs (by grind)

/-- R5 (e): a bound moved outward stays valid. -/
theorem R5e_outward {α : Type} {F : α → Prop} {col : α → Rat} {l l' u u' : Rat} :
    (l' ≤ l → ValidFor F (fun x => l ≤ col x) → ValidFor F (fun x => l' ≤ col x)) ∧
    (u ≤ u' → ValidFor F (fun x => col x ≤ u) → ValidFor F (fun x => col x ≤ u')) :=
  ⟨fun h hv x hx => Rat.le_trans h (hv x hx), fun h hv x hx => Rat.le_trans (hv x hx) h⟩

/-! # R6. Cutoff rows -/

/-- The stored constant: the objective's constant plus `Σ (y⁺·rl − y⁻·ru)`. No bound of a
column is in it. -/
def rhoC (P : LP m n) (y : Fin m → Rat) : Option Rat := optAdd (some P.c0) (rho y P.rl P.ru)

/-- R6: weak duality without the box: for ANY `y` whose `ρ` exists and `d = c − Aᵀy`,
`f x ≥ ρ + d·x` at every `x` that satisfies the rows. No sign condition on `d`, no optimality,
no box: this is (e), and the weakest condition is "ρ exists and d IS c − Aᵀy". -/
theorem R6_weak_duality {P : LP m n} {y : Fin m → Rat} {ρ : Rat} {x : Fin n → Rat}
    (h : rhoC P y = some ρ) (hx : RowsHold P.A P.rl P.ru x) : ρ + dot (d P y) x ≤ obj P x := by
  obtain ⟨a, b, ha, hb, hs⟩ := optAdd_eq_some.mp h
  have ha' := Option.some.inj ha
  obtain ⟨g, hg, rfl⟩ := optSum_some hb
  have h1 := sumN_le m _ _ (fun i => term_le (hg i) (hx i).1 (hx i).2)
  have h2 := gap_identity P y x
  unfold obj
  rw [h2, hs, ← ha']
  unfold dot at h1 ⊢
  grind

/-- R6, (a), (b): the row read at ANY cutoff `U` holds at every point of `F` with `f x ≤ U`;
nothing relates `U` to the cutoff at insertion. -/
theorem R6a_row_at_any_cutoff {P : LP m n} {y : Fin m → Rat} {ρ : Rat}
    {F : (Fin n → Rat) → Prop} (hF : ∀ x, F x → RowsHold P.A P.rl P.ru x)
    (h : rhoC P y = some ρ) (U : Rat) :
    ValidUpTo (obj P) F U (fun x => dot (d P y) x ≤ U - ρ) := by
  intro x hx hU
  have := R6_weak_duality h (hF x hx)
  show dot _ x ≤ _
  grind

/-- R6 (b): valid for `f x ≤ U`, so for `f x < U`; and read at `U` it is valid for the points
the search still wants, `f x ≤ U − step`. -/
theorem R6b_strict {α : Type} {f : α → Rat} {F T : α → Prop} {U : Rat} (h : ValidUpTo f F U T) :
    ValidBelow f F U T ∧ ∀ step, 0 ≤ step → ValidUpTo f F (U - step) T :=
  ⟨fun x hx hc => h x hx (Rat.le_of_lt hc), fun s hs x hx hc => h x hx (by grind)⟩

/-- R6 (c): the least `d·x` over the node's box above `U − ρ`: no point of the node satisfies
the rows with `f x ≤ U`. With "at least" in place of "above": none with `f x < U`. -/
theorem R6c_kept_rule {P : LP m n} {y : Fin m → Rat} {ρ s U : Rat}
    {lo hi : Fin n → Option Rat} (h : rhoC P y = some ρ) (hs : minAct (d P y) lo hi = some s) :
    (U - ρ < s → ∀ x, InBox lo hi x → RowsHold P.A P.rl P.ru x → ¬ obj P x ≤ U) ∧
    (U - ρ ≤ s → ∀ x, InBox lo hi x → RowsHold P.A P.rl P.ru x → ¬ obj P x < U) := by
  constructor <;> intro hk x hb hr hc <;>
    · have := R6_weak_duality h hr
      have := minAct_le_dot hs hb
      grind

/-- R6 (c): the kept rule is "the dual bound of `y` on the node's box exceeds `U`": the least
`d·x` plus `ρ` IS that bound. -/
theorem R6c_is_dual_bound {P : LP m n} {y : Fin m → Rat} {ρ s : Rat}
    (h : rhoC P y = some ρ) (hs : minAct (d P y) P.xl P.xu = some s) :
    dualBound P y = some (ρ + s) := by
  unfold rhoC rho at h
  unfold minAct at hs
  unfold dualBound
  rw [h, hs]; rfl

/-- R6 (d): `(−d)·x ≥ ρ − U` is the same inequality. -/
theorem R6d_at_least_form (d x : Fin n → Rat) (ρ U : Rat) :
    ρ - U ≤ dot (fun j => -(d j)) x ↔ dot d x ≤ U - ρ := by
  rw [dot_neg_left]; constructor <;> intro h <;> grind

/-- R6 (d): and the two node tests agree: the largest `(−d)·x` is minus the least `d·x`. -/
theorem R6d_same_test {d : Fin n → Rat} {lo hi : Fin n → Option Rat} {s : Rat}
    (h : minAct d lo hi = some s) : maxAct (fun j => -(d j)) lo hi = some (-s) := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  have h2 := optSum_of_all n (fun j => top (-(d j)) (lo j) (hi j)) (fun j => -1 * g j)
    (fun j => by rw [top_neg_term (hg j)]; congr 1; grind)
  unfold maxAct
  rw [h2, sumN_mul]; congr 1; grind

/-- An objective over one column `x` with no rows: `f = c·x + c0`, `0 ≤ x ≤ u`. -/
def noRows (c c0 u : Rat) : LP 0 1 :=
  { c := v1 c, c0 := c0, A := fun i => i.elim0, xl := o1 (some 0), xu := o1 (some u)
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

theorem noRows_d (c c0 u : Rat) (y : Fin 0 → Rat) : d (noRows c c0 u) y = v1 c := by
  funext j; simp [d, noRows, sumN]; try grind
theorem noRows_rho (c c0 u : Rat) (y : Fin 0 → Rat) : rhoC (noRows c c0 u) y = some c0 := by
  simp [rhoC, rho, optSum, optAdd, noRows]; try grind
theorem noRows_obj (c c0 u t : Rat) : obj (noRows c c0 u) (v1 t) = c * t + c0 := by
  unfold obj; rw [dot_one]; rfl
theorem noRows_feasible {c c0 u t : Rat} (h0 : 0 ≤ t) (h1 : t ≤ u) :
    Feasible (noRows c c0 u) (v1 t) := by
  refine ⟨fun j => ⟨fun l hl => ?_, fun w hw => ?_⟩, fun i => i.elim0⟩
  · simp [noRows] at hl; simp; grind
  · simp [noRows] at hw; simp; grind

/-- R6 (e), REFUTED when `d` is not `c − Aᵀy`. (1) An engine whose costs are perturbed or
shifted: true cost 1, its cost 2: `2x ≤ 5` cuts off `x = 4`, value 4 ≤ U = 5. (2) An error of
1e-9 in ONE reduced cost over a wide column (cost 0, `x ≤ 1e10`): `1e-9·x ≤ 5` cuts off
`x = 1e10`, value 0; the relaxation `1e-9·(1 + 5)` does not cover it. -/
theorem R6e_reported_reduced_costs_cut_a_point :
    (Feasible (noRows 1 0 10) (v1 4) ∧ obj (noRows 1 0 10) (v1 4) ≤ 5 ∧
      ¬ dot (v1 2) (v1 4) ≤ 5 - 0) ∧
    (Feasible (noRows 0 0 (10000000000)) (v1 (10000000000)) ∧ obj (noRows 0 0 (10000000000)) (v1 (10000000000)) ≤ 5 ∧
      ¬ dot (v1 (1/1000000000)) (v1 (10000000000)) ≤ 5 - 0 + 1/1000000000 * (1 + 5)) := by
  refine ⟨⟨noRows_feasible (by grind) (by grind), ?_, ?_⟩,
    ⟨noRows_feasible (by grind) (by grind), ?_, ?_⟩⟩
  · rw [noRows_obj]; grind
  · rw [dot_one]; simp only [v1_0]; grind
  · rw [noRows_obj]; grind
  · rw [dot_one]; simp only [v1_0]; grind

/-- R6 (e), the repair for reduced costs `d'` that differ from `c − Aᵀy`: `ρ` falls by the
largest value of `(d' − d)·x` over a valid box. -/
theorem R6e_reported_repaired {P : LP m n} {y : Fin m → Rat} {ρ e : Rat} {x d' : Fin n → Rat}
    {lo hi : Fin n → Option Rat} (h : rhoC P y = some ρ) (hx : RowsHold P.A P.rl P.ru x)
    (hb : InBox lo hi x) (he : maxAct (fun j => d' j - d P y j) lo hi = some e) :
    (ρ - e) + dot d' x ≤ obj P x := by
  have h1 := R6_weak_duality h hx
  have h2 := dot_le_maxAct he hb
  have h3 := dot_diff d' (d P y) x
  grind

/-- R6 (e), a multiplier on a missing bound read as 0: `f = 0·x`, row `x ≤ 2`, y = 1:
`d = −1`, "ρ = 0", `−x ≤ 0` at U = 0 cuts off `x = −1`, value 0. `rhoC` is `none`. -/
theorem R6e_missing_bound :
    let P : LP 1 1 := { c := v1 0, c0 := 0, A := fun _ => v1 1, xl := o1 none, xu := o1 none
                        rl := o1 none, ru := o1 (some 2) }
    rhoC P (v1 1) = none ∧ Feasible P (v1 (-1)) ∧ obj P (v1 (-1)) ≤ 0 ∧
    ¬ dot (d P (v1 1)) (v1 (-1)) ≤ 0 - 0 := by
  intro P
  refine ⟨?_, ⟨fun j => ⟨fun l hl => by simp [P] at hl, fun u hu => by simp [P] at hu⟩,
    fun i => ⟨fun l hl => by simp [P] at hl, fun u hu => ?_⟩⟩, ?_, ?_⟩
  · unfold rhoC
    rw [(R1_rho_none_iff _ _ _).mpr ⟨0, Or.inl ⟨by simp; try grind, rfl⟩⟩]; rfl
  · simp [P] at hu; rw [dot_one]; simp [P]; grind
  · unfold obj; rw [dot_one]; simp [P]; try grind
  · rw [dot_one]; unfold d; rw [sumN_one]; simp [P]; try grind

/-- R6 (f): duals of ANY LP `Q` (the node LP with its cuts) with the problem's objective whose
rows hold on `F`: the row, with the cut rows inside `d` and `ρ`, is valid. -/
theorem R6f_with_cuts {q : Nat} {P : LP m n} {Q : LP q n} {y : Fin q → Rat} {ρ : Rat}
    {F : (Fin n → Rat) → Prop} (hobj : ∀ x, obj Q x = obj P x)
    (hF : ∀ x, F x → RowsHold Q.A Q.rl Q.ru x) (h : rhoC Q y = some ρ) (U : Rat) :
    ValidUpTo (obj P) F U (fun x => dot (d Q y) x ≤ U - ρ) :=
  fun x hx hU => R6a_row_at_any_cutoff hF h U x hx (by rw [hobj]; exact hU)

/-- R6 (g), REFUTED with the node's bound terms inside `ρ`: `f = x`, `0 ≤ x ≤ 10`, node
`x ≥ 5`: `ρ = 0`; the node's objective bound is 5. At U = 6 the right row is `x ≤ 6`, the one
with the folded bound `x ≤ 1` cuts off `x = 3`, value 3. `ρ` must hold no bound term. -/
theorem R6g_node_bounds_in_rho :
    dualBound { noRows 1 0 10 with xl := o1 (some 5) } (fun i => i.elim0) = some 5 ∧
    rhoC (noRows 1 0 10) (fun i => i.elim0) = some 0 ∧
    Feasible (noRows 1 0 10) (v1 3) ∧ obj (noRows 1 0 10) (v1 3) ≤ 6 ∧
    ¬ dot (d (noRows 1 0 10) (fun i => i.elim0)) (v1 3) ≤ 6 - 5 := by
  refine ⟨?_, noRows_rho _ _ _ _, noRows_feasible (by grind) (by grind), ?_, ?_⟩
  · have h1 : rhoC { noRows 1 0 10 with xl := o1 (some 5) } (fun i => i.elim0) = some 0 :=
      noRows_rho 1 0 10 _
    have h2 : d { noRows 1 0 10 with xl := o1 (some 5) } (fun i => i.elim0) = v1 1 :=
      noRows_d 1 0 10 _
    rw [R6c_is_dual_bound (s := 5) h1 (by
      rw [h2]
      exact optSum_one' (term_pos 5 _ (by simp; try grind)) (by simp; try grind))]
    congr 1; grind
  · rw [noRows_obj]; grind
  · rw [noRows_d, dot_one]; simp only [v1_0]; grind

/-- R6: the objective's constant must be in `ρ` exactly when it is in `U`. `f = x − 10`,
U = −7 (so `x ≤ 3`): without it `x ≤ −7` cuts off 0. `f = x + 10` with a U = 3 that does NOT
hold the constant: `x ≤ 3 − 10` cuts off 0. -/
theorem R6_objective_constant :
    (obj (noRows 1 (-10) 10) (v1 0) ≤ -7 ∧ dot (v1 1) (v1 0) ≤ -7 - (-10) ∧
      ¬ dot (v1 1) (v1 0) ≤ -7 - 0) ∧
    (obj (noRows 1 10 10) (v1 0) - 10 ≤ 3 ∧ ¬ dot (v1 1) (v1 0) ≤ 3 - 10) := by
  refine ⟨⟨?_, ?_, ?_⟩, ?_, ?_⟩
  · rw [noRows_obj]; grind
  · rw [dot_one]; simp only [v1_0]; grind
  · rw [dot_one]; simp only [v1_0]; grind
  · rw [noRows_obj]; grind
  · rw [dot_one]; simp only [v1_0]; grind

/-! # R7. Cleaning a cutoff row -/

/-- The amount `ρ` falls by when the columns of `S` are dropped from `d·x ≤ U − ρ`: the largest
values of the terms `−d_j·x_j`. -/
def dropSumC (S : Fin n → Bool) (d : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  dropSum S (fun j => -(d j)) lo hi

/-- R7, the cutoff-free form: at every point that satisfies the rows and lies in the box,
`(ρ − δ − r) + d'·x ≤ f x`. No cutoff appears, so none can go stale. -/
theorem R7_cleaned_point {P : LP m n} {y : Fin m → Rat} {ρ δ r : Rat} {x : Fin n → Rat}
    {S : Fin n → Bool} {lo hi : Fin n → Option Rat} (h : rhoC P y = some ρ)
    (hx : RowsHold P.A P.rl P.ru x) (hb : InBox lo hi x)
    (hδ : dropSumC S (d P y) lo hi = some δ) (hr : 0 ≤ r) :
    (ρ - δ - r) + dot (dropped S (d P y)) x ≤ obj P x := by
  have h1 := R6_weak_duality h hx
  have h2 := R4a_drop (F := fun z => z = x) (a := -(dot (d P y) x)) (r := 0)
    (p := fun j => -(d P y j)) (S := S) (lo := lo) (hi := hi)
    (by rintro z rfl; show _ ≤ dot _ z; rw [dot_neg_left]; grind) (by rintro z rfl; exact hb)
    hδ (by grind) x rfl
  have e : dropped S (fun j => -(d P y j)) = fun j => -(dropped S (d P y) j) := by
    funext j; unfold dropped; cases S j <;> simp <;> try grind
  have h3 : -(dot (d P y) x) - δ - 0 ≤ dot (dropped S (fun j => -(d P y j))) x := h2
  rw [e, dot_neg_left] at h3
  grind

/-- R7 (a), (b): cleaned ONCE at the cutoff `U` with a box valid up to `U`; read at any later
`U' ≤ U` it is valid up to `U'`. `r` is any function of the current cutoff with values ≥ 0:
a constant fixed at insertion, or `1e-9·(1 + |ρ' − U'|)` computed anew at each use. -/
theorem R7a_later_cutoff {P : LP m n} {y : Fin m → Rat} {ρ δ U U' : Rat} {r : Rat → Rat}
    {F : (Fin n → Rat) → Prop} {S : Fin n → Bool} {lo hi : Fin n → Option Rat}
    (hF : ∀ x, F x → RowsHold P.A P.rl P.ru x) (h : rhoC P y = some ρ)
    (hG : ValidUpTo (obj P) F U (InBox lo hi)) (hδ : dropSumC S (d P y) lo hi = some δ)
    (hr : ∀ t, 0 ≤ r t) (hU : U' ≤ U) :
    ValidUpTo (obj P) F U' (fun x => dot (dropped S (d P y)) x ≤ U' - (ρ - δ - r U')) := by
  intro x hx hc
  have := R7_cleaned_point h (hF x hx) (hG x hx (by grind)) hδ (hr U')
  show dot _ x ≤ _
  grind

/-- R7 (b), the two relaxations of the rows are instances of `r`. -/
theorem R7b_relaxations (ρ' U : Rat) :
    (∀ _t : Rat, 0 ≤ 1/1000000000 * (1 + qabs (ρ' - U))) ∧
    (∀ t : Rat, 0 ≤ 1/1000000000 * (1 + qabs (ρ' - t))) := by
  constructor <;> intro t <;>
    exact Rat.mul_nonneg (by grind) (by have := qabs_nonneg (ρ' - U); have := qabs_nonneg (ρ' - t); grind)

/-- R7, a box valid only STRICTLY below `U`: the cleaned row is valid strictly below `U'` for
every `U' ≤ U`, and up to `U'` once `U' < U`. -/
theorem R7_strict_box {P : LP m n} {y : Fin m → Rat} {ρ δ r U U' : Rat}
    {F : (Fin n → Rat) → Prop} {S : Fin n → Bool} {lo hi : Fin n → Option Rat}
    (hF : ∀ x, F x → RowsHold P.A P.rl P.ru x) (h : rhoC P y = some ρ)
    (hG : ValidBelow (obj P) F U (InBox lo hi)) (hδ : dropSumC S (d P y) lo hi = some δ)
    (hr : 0 ≤ r) :
    (U' ≤ U → ValidBelow (obj P) F U' (fun x => dot (dropped S (d P y)) x ≤ U' - (ρ - δ - r))) ∧
    (U' < U → ValidUpTo (obj P) F U' (fun x => dot (dropped S (d P y)) x ≤ U' - (ρ - δ - r))) := by
  constructor <;> intro hU x hx hc <;>
    · have := R7_cleaned_point h (hF x hx) (hG x hx (by grind)) hδ hr
      show dot _ x ≤ _
      grind

/-- The program of R7's counterexample: `f = x − 1e-9·y`, row `1e9·x − y = 0`. -/
def cP : LP 1 2 :=
  { c := v2 1 (-1/1000000000), c0 := 0, A := fun _ => v2 (1000000000) (-1), xl := o2 (some 0) (some 0)
    xu := o2 (some 1) (some (1000000000)), rl := o1 (some 0), ru := o1 (some 0) }

/-- R7, "(e) of R4 does not bite" REFUTED at the edge `f x = U` for a box valid only strictly
below `U`: both feasible points `(0, 0)` and `(1, 1e9)` have value 0 = U; `y ≤ 0` is valid
below 0; the row `x − 1e-9·y ≤ 0` cleaned at it is `x ≤ 0` and fails at `(1, 1e9)`, value
exactly U. The test TRE-03.6 asks for the row at every point with value AT MOST the cutoff. -/
theorem R7_strict_box_fails_at_the_cutoff :
    rhoC cP (v1 0) = some 0 ∧
    ValidBelow (obj cP) (Feasible cP) 0 (InBox (o2 (some 0) (some 0)) (o2 (some 1) (some 0))) ∧
    dropSumC (fun j => j == 1) (d cP (v1 0)) (o2 (some 0) (some 0)) (o2 (some 1) (some 0))
      = some 0 ∧
    Feasible cP (v2 1 (1000000000)) ∧ obj cP (v2 1 (1000000000)) = 0 ∧
    ¬ (dot (dropped (fun j => j == 1) (d cP (v1 0))) (v2 1 (1000000000)) ≤ 0 - (0 - 0 - 1/1000000000)) := by
  have hd : d cP (v1 0) = v2 1 (-1/1000000000) := by
    funext j; unfold d; rw [sumN_one]
    rcases fin2 j with rfl | rfl <;> simp [cP] <;> try grind
  refine ⟨?_, ?_, ?_, ⟨?_, ?_⟩, ?_, ?_⟩
  · unfold rhoC
    rw [show rho (v1 0) cP.rl cP.ru = some 0 from optSum_one' (term_zero _ _) rfl]
    show some ((0 : Rat) + 0) = some 0
    congr 1; grind
  · intro x hx hc
    have h1 := (hx.2 0).1 0 rfl
    have h2 := (hx.2 0).2 0 rfl
    have e1 : dot (cP.A 0) x = 1000000000 * x 0 + -1 * x 1 := by rw [dot_two]; rfl
    have e2 : obj cP x = 1 * x 0 + -1/1000000000 * x 1 + 0 := by unfold obj; rw [dot_two]; rfl
    rw [e1] at h1 h2
    rw [e2] at hc
    exfalso
    grind
  · rw [hd]
    unfold dropSumC dropSum
    refine optSum_two' (a := 0) (b := 0) (by simp) ?_ (by grind)
    show (if ((1 : Fin 2) == 1) = true then top _ _ _ else some 0) = some 0
    simp only [beq_self_eq_true, ite_true, v2_1, o2_1]
    rw [top_pos 0 _ (by grind)]; congr 1; grind
  · intro j
    rcases fin2 j with rfl | rfl <;> constructor <;> intro l hl <;> simp [cP] at hl <;> simp <;> grind
  · intro i
    rw [show dot (cP.A i) (v2 1 (1000000000)) = 1000000000 * 1 + -1 * 1000000000 by rw [dot_two]; rfl]
    constructor <;> intro l hl <;> simp [cP] at hl <;> grind
  · unfold obj; rw [dot_two]; simp [cP]; try grind
  · rw [hd, dot_two]; simp [dropped]; try grind

/-! # R8. The pool's bookkeeping -/

section Pool
variable {α ι : Type}

/-- The boxes the pool step can stand at, started at `B` and using rows of `K` only: each step
meets the box with something one row of `K` implies on it. -/
inductive PoolReached (K : ι → Prop) (Row : ι → α → Prop) (B : α → Prop) : (α → Prop) → Prop
  | start : PoolReached K Row B B
  | step {B' T : α → Prop} (i : ι) : PoolReached K Row B B' → K i →
      (∀ x, Row i x → B' x → T x) → PoolReached K Row B (Both B' T)

/-- R8: any subset `K` of a pool of valid rows, in any order, stopped anywhere: no point of `F`
is lost, whatever was removed or refused; and a node closed by a row of `K` holds none. With
`F ∧ {f ≤ U}` for `F` this covers the cutoff rows read at `U`. -/
theorem R8_any_subset {K Pool : ι → Prop} {Row : ι → α → Prop} {F B B' : α → Prop}
    (hsub : ∀ i, K i → Pool i) (hvalid : ∀ i, Pool i → ValidFor F (Row i))
    (hB : ValidFor F B) (h : PoolReached K Row B B') :
    ValidFor F B' ∧ ∀ i, K i → (∀ x, B' x → ¬ Row i x) → ∀ x, ¬ F x := by
  have h1 : ValidFor F B' := by
    induction h with
    | start => exact hB
    | step i _ hi himp ih =>
      exact fun x hx => ⟨ih x hx, himp x (hvalid i (hsub i hi) x hx) (ih x hx)⟩
  exact ⟨h1, fun i hi hc x hx => hc x (h1 x hx) (hvalid i (hsub i hi) x hx)⟩

end Pool

/-! # R9. Where the claims stop -/

/-- R9 (a), harmless: the row `x ≥ 0` with y = 1 on the box [0, 1]: the value is −1, no
certificate; the row `x ≥ 0` is valid and closes nothing. This is what the check excludes. -/
theorem R9a_harmless :
    farkasValue 0 (v1 0) (fun _ => v1 1 : Fin 1 → Fin 1 → Rat) (o1 (some 0)) (o1 none)
      (o1 (some 0)) (o1 (some 1)) (v1 1) = some (-1) ∧
    rho (v1 1) (o1 (some 0)) (o1 none) = some 0 := by
  have hu : used 0 (o1 (some 0)) (o1 none) (v1 1) = v1 1 := by
    funext i
    exact used_of_some (term_pos 0 none (by simp; try grind))
  have hr : rho (v1 1) (o1 (some 0)) (o1 none) = some 0 :=
    optSum_one' (term_pos 0 _ (by simp; try grind)) (by simp; try grind)
  refine ⟨?_, hr⟩
  unfold farkasValue
  rw [hu, hr]
  have hc : optSum 1 (fun j => colTerm (v1 0 j)
      (agg (fun _ => v1 1 : Fin 1 → Fin 1 → Rat) (v1 1) j) (o1 (some 0) j) (o1 (some 1) j))
      = some 1 := by
    refine optSum_one' (a := 1) ?_ rfl
    show colTerm _ _ _ _ = _
    rw [agg_one]; unfold colTerm; simp only [v1_0, o1_0]
    rw [top_pos 1 _ (by grind)]
    show some _ = some _
    congr 1; grind
  rw [hc]
  show some _ = some _
  congr 1; grind

/-- R9 (a), harmful and NOT excluded: the row `0 ≤ x ≤ 2`, node box `x ≤ −1`, y = 1: the check
passes with value 1. The right row is `x ≥ 0`; with the sign convention flipped in `ρ` alone
(the upper bound for a positive entry) it is `x ≥ 2` and cuts off `x = 0`. The check reads y,
not the row that `fromRay` builds from it. -/
theorem R9a_flipped_sign_passes_the_check :
    farkasValue 0 (v1 0) (fun _ => v1 1 : Fin 1 → Fin 1 → Rat) (o1 (some 0)) (o1 (some 2))
      (o1 none) (o1 (some (-1))) (v1 1) = some 1 ∧
    rho (v1 1) (o1 (some 0)) (o1 (some 2)) = some 0 ∧
    rho (v1 1) (o1 (some 2)) (o1 (some 0)) = some 2 ∧
    RowHolds (v1 1) (some 0) (some 2) (v1 0) ∧ ¬ ((2 : Rat) ≤ dot (v1 1) (v1 0)) := by
  have hu : used 0 (o1 (some 0)) (o1 (some 2)) (v1 1) = v1 1 := by
    funext i
    exact used_of_some (term_pos 0 (some 2) (by simp; try grind))
  have hr : rho (v1 1) (o1 (some 0)) (o1 (some 2)) = some 0 :=
    optSum_one' (term_pos 0 _ (by simp; try grind)) (by simp; try grind)
  refine ⟨?_, hr, optSum_one' (term_pos 2 _ (by simp; try grind)) (by simp; try grind),
    ⟨fun l hl => ?_, fun u hu => ?_⟩, ?_⟩
  · unfold farkasValue
    rw [hu, hr]
    have hc : optSum 1 (fun j => colTerm (v1 0 j)
        (agg (fun _ => v1 1 : Fin 1 → Fin 1 → Rat) (v1 1) j) (o1 none j) (o1 (some (-1)) j))
        = some (-1) := by
      refine optSum_one' (a := -1) ?_ rfl
      show colTerm _ _ _ _ = _
      rw [agg_one]; unfold colTerm; simp only [v1_0, o1_0]
      rw [top_pos (-1) _ (by grind)]
      show some _ = some _
      congr 1; grind
    rw [hc]
    show some _ = some _
    congr 1; grind
  · simp at hl; rw [dot_one]; simp; grind
  · simp at hu; rw [dot_one]; simp; grind
  · rw [dot_one]; simp; try grind

end DualProofs

/-! ## Axioms -/

#print axioms DualProofs.R1_support
#print axioms DualProofs.R1_row
#print axioms DualProofs.R1_rho_formula
#print axioms DualProofs.R1_rho_none_iff
#print axioms DualProofs.R1b_example
#print axioms DualProofs.R1c_equality
#print axioms DualProofs.R1d_missing_bound
#print axioms DualProofs.R2_closes
#print axioms DualProofs.R2_farkasCheck
#print axioms DualProofs.R2_skipped_column
#print axioms DualProofs.R3_valid
#print axioms DualProofs.R3a_original_rows
#print axioms DualProofs.R3a_closes_sibling
#print axioms DualProofs.R3b_with_cuts
#print axioms DualProofs.R3b_original_part_is_valid
#print axioms DualProofs.R3b_cut_multiplier_instance
#print axioms DualProofs.R3b_rho_without_cut_cuts_a_point
#print axioms DualProofs.R3c_subtree_only
#print axioms DualProofs.R3c_local_row_cuts_elsewhere
#print axioms DualProofs.R3d_rows_valid_below
#print axioms DualProofs.R4_general
#print axioms DualProofs.R4a_drop
#print axioms DualProofs.R4b_relaxation
#print axioms DualProofs.R4a_one_term_pos
#print axioms DualProofs.R4a_one_term_neg
#print axioms DualProofs.R4f_raise_pos
#print axioms DualProofs.R4f_raise_neg
#print axioms DualProofs.R4c_wrong_end
#print axioms DualProofs.R4d_missing_bound
#print axioms DualProofs.R4g_cleaned_row_may_not_close
#print axioms DualProofs.R4e_original_bounds
#print axioms DualProofs.R4e_clean_below
#print axioms DualProofs.R4e_cutoff_bound_breaks_enumeration
#print axioms DualProofs.R4e_close
#print axioms DualProofs.R4e_tighten
#print axioms DualProofs.R4e_minimum
#print axioms DualProofs.R4e_later_cutoff
#print axioms DualProofs.R5a_closes
#print axioms DualProofs.R5b_lower
#print axioms DualProofs.R5b_upper
#print axioms DualProofs.R5b_integer
#print axioms DualProofs.R5c_example
#print axioms DualProofs.R5d_nothing_follows
#print axioms DualProofs.R5e_tolerance
#print axioms DualProofs.R5e_outward
#print axioms DualProofs.R6_weak_duality
#print axioms DualProofs.R6a_row_at_any_cutoff
#print axioms DualProofs.R6b_strict
#print axioms DualProofs.R6c_kept_rule
#print axioms DualProofs.R6c_is_dual_bound
#print axioms DualProofs.R6d_at_least_form
#print axioms DualProofs.R6d_same_test
#print axioms DualProofs.R6e_reported_reduced_costs_cut_a_point
#print axioms DualProofs.R6e_reported_repaired
#print axioms DualProofs.R6e_missing_bound
#print axioms DualProofs.R6f_with_cuts
#print axioms DualProofs.R6g_node_bounds_in_rho
#print axioms DualProofs.R6_objective_constant
#print axioms DualProofs.R7_cleaned_point
#print axioms DualProofs.R7a_later_cutoff
#print axioms DualProofs.R7b_relaxations
#print axioms DualProofs.R7_strict_box
#print axioms DualProofs.R7_strict_box_fails_at_the_cutoff
#print axioms DualProofs.R8_any_subset
#print axioms DualProofs.R9a_harmless
#print axioms DualProofs.R9a_flipped_sign_passes_the_check
