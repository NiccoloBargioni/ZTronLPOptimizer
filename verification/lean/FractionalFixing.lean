/-
  FractionalFixing.lean: reduced-cost fixing from a bound of an integer column that is not
  whole (SPECIFICATION-v0.2.md §9.5; `TreeSearch.applyReducedCostFixing`; the finding
  `theNodeRuleDoesNotFixFromABoundThatIsNotWhole`). Exact `Rat` / `Int`, core Lean only.

  What was proved before. `NodePropagation.lean`: `N4_rule_lower` and `N4_rule_upper` give the
  rule as the code applies it at a WHOLE bound, bound + floor(room). For a bound that is not
  whole that is false (`N4_fractional_bound_cuts_a_point`), and `N4_rule_fractional_bound`
  gives the floor of the SUM: at the lower side only, for the exact bound `z` and the exact
  reduced cost, at the LP's own bound, without the number the code adds before it rounds.

  What the code needs and is proved here, at both sides:
  * the reduced cost used, `D`, is positive and at most the true one in absolute value;
  * the bound used, `zu`, exceeds the bound `z` of the multipliers by at most `t·D`;
  * the bound in force at the node, `l'` (`u'`), is the LP's or lies inside it, and is ANY
    rational: neither it nor the LP's own has to be whole;
  * `t` is added to the room before the rounding, and any `e ≥ 0` may be added to the sum
    (an allowance for the rounding of that sum).

  F1 `F1_rule_lower`: x_j ≤ floor(l' + (c − zu)/D + t + e) for every point worth at most c.
  F1 `F1_rule_upper`: x_j ≥ ceil(u' − (c − zu)/D − t − e).
     `F1_rule_lower_below`, `F1_rule_upper_below`: the same below c, where the LP's box is only
     known to hold the points strictly below c.
  F2 `F2_whole_lower`, `F2_whole_upper`: at a whole bound the floor of the sum is the bound
     plus the floor of the room, and the ceiling of the difference the bound less that floor:
     the rule at whole bounds is the one that stands, no fixing is weaker or stronger.
  F3 `F3_nothing_left_lower`, `F3_nothing_left_upper`: where the new bound passes the bound in
     force the node holds no point worth at most c: crossed bounds are a proof, no error.
  F4 REFUTED, the mirror of `N4_fractional_bound_cuts_a_point`:
     `F4_upper_bound_less_the_floor_cuts_a_point`: u' − floor(room) at an upper bound that is
     not whole cuts off a point worth having; the ceiling of the difference keeps it.
  F5 `F5_the_finding`: the numbers of the finding, x ≥ 2/5 with the reduced cost 21/20 and
     the room 7/10: 2/5 + floor(2/3) leaves no whole value, floor(2/5 + 2/3) = 1 keeps x = 1.

  NOT proved: floating point; that the sum computed in doubles is at least the true sum less
  `t + e` (the code adds 1e-9, which covers the rounding while bound and room stay below about
  4e6, as the rule at whole bounds does); that the pair the search builds has `D ≤ |d_j|` and
  `zu ≤ z` (`CompiledLP.checkedReducedCosts`).

  Compile with the 4.36.0 binary by its full path.
-/

namespace FractionalFixing

/-! # 1. Copied verbatim from `NodePropagation.lean`: sets of points, floors, the program,
weak duality, the two inequalities of the rule -/

section Boxes
variable {α : Type}

/-- `T` is valid below `c`: every point of `F` with value below `c` is in `T`. -/
def ValidBelow (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) : Prop :=
  ∀ x, F x → f x < c → T x

/-- `T` is valid up to `c`: the same with `f x ≤ c` (stronger than `ValidBelow`). -/
def ValidUpTo (f : α → Rat) (F : α → Prop) (c : Rat) (T : α → Prop) : Prop :=
  ∀ x, F x → f x ≤ c → T x

end Boxes

/-! ## Floors (copied from BoundTightening.lean) -/

/-- f is the floor of q. -/
def IsFloor (f : Int) (q : Rat) : Prop := (f : Rat) ≤ q ∧ q < (f : Rat) + 1

theorem int_le_of_lt_add_one {z f : Int} (h : (z : Rat) < (f : Rat) + 1) : z ≤ f := by
  have h1 : ((z : Int) : Rat) < ((f + 1 : Int) : Rat) := by
    rw [Rat.intCast_add]; exact h
  have := Rat.intCast_lt_intCast.mp h1
  omega

theorem mul_div_cancel_of_ne {a y : Rat} (ha : a ≠ 0) : a * (y / a) = y := by
  grind

/-- A quotient bound: `a·w ≤ q` with `a > 0` gives `w ≤ q / a`. -/
theorem le_div_of_mul_le {a w q : Rat} (ha : 0 < a) (h : a * w ≤ q) : w ≤ q / a := by
  have e := mul_div_cancel_of_ne (y := q) (show a ≠ 0 by grind)
  by_cases hw : w ≤ q / a
  · exact hw
  · have := Rat.mul_pos ha (show 0 < w - q / a by grind)
    grind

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

/-! # 2. The rule at a bound that need not be whole -/

/-- `v` is the ceiling of `q`. -/
def IsCeil (v : Int) (q : Rat) : Prop := q ≤ (v : Rat) ∧ (v : Rat) - 1 < q

theorem int_ge_of_gt_sub_one {k v : Int} (h : (v : Rat) - 1 < (k : Rat)) : v ≤ k := by
  have h1 : ((v : Int) : Rat) < ((k + 1 : Int) : Rat) := by
    rw [Rat.intCast_add]
    have : ((1 : Int) : Rat) = 1 := rfl
    grind
  have := Rat.intCast_lt_intCast.mp h1
  omega

/-- The arithmetic of the reach: with `D` at most the true reduced cost `dj` and `zu` at most
`t·D` above the true bound `z`, a point worth at most `c` is at most `(c − zu)/D + t` from the
bound its column had in the LP. No integer in it. -/
theorem reach_arith {z zu dj D t w v c : Rat} (hD : 0 < D) (hDd : D ≤ dj) (hw : 0 ≤ w)
    (hineq : z + dj * w ≤ v) (hv : v ≤ c) (hz : zu ≤ z + t * D) : w ≤ (c - zu) / D + t := by
  have h1 := Rat.mul_nonneg (show 0 ≤ dj - D by grind) hw
  have h2 : D * (w - t) ≤ c - zu := by grind
  have h3 := le_div_of_mul_le hD h2
  grind

/-- F1, the lower side. -/
theorem F1_rule_lower {P : LP m n} {y : Fin m → Rat} {z zu D t e c l l' : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {v : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → obj P x ≤ c → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some l) (hll : l ≤ l') (hD : 0 < D) (hDd : D ≤ d P y j)
    (hz : zu ≤ z + t * D) (he : 0 ≤ e) (hf : IsFloor v (l' + (c - zu) / D + t + e)) :
    ValidUpTo (obj P) F c (fun x => x j ≤ (v : Rat)) := by
  intro x hx hc
  have hP := hF x hx hc
  have h1 := N4_inequality_lower h hP j (by grind) hl
  have h2 := (hP.1 j).1 _ hl
  have h3 := reach_arith hD hDd (show 0 ≤ x j - l by grind) h1 hc hz
  obtain ⟨k, hk⟩ := hint x hx
  show x j ≤ (v : Rat)
  rw [hk] at h3 ⊢
  apply Rat.intCast_le_intCast.mpr
  apply int_le_of_lt_add_one
  have := hf.2
  grind

/-- F1, the upper side: `D` is at most `−d_j`. -/
theorem F1_rule_upper {P : LP m n} {y : Fin m → Rat} {z zu D t e c u u' : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {v : Int}
    (h : dualBound P y = some z) (hF : ∀ x, F x → obj P x ≤ c → Feasible P x)
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hu : P.xu j = some u) (huu : u' ≤ u) (hD : 0 < D) (hDd : D ≤ -(d P y j))
    (hz : zu ≤ z + t * D) (he : 0 ≤ e) (hf : IsCeil v (u' - (c - zu) / D - t - e)) :
    ValidUpTo (obj P) F c (fun x => (v : Rat) ≤ x j) := by
  intro x hx hc
  have hP := hF x hx hc
  have h1 := N4_inequality_upper h hP j (by grind) hu
  have h2 := (hP.1 j).2 _ hu
  have h3 := reach_arith hD hDd (show 0 ≤ u - x j by grind) h1 hc hz
  obtain ⟨k, hk⟩ := hint x hx
  show (v : Rat) ≤ x j
  rw [hk] at h3 ⊢
  apply Rat.intCast_le_intCast.mpr
  apply int_ge_of_gt_sub_one
  have := hf.2
  grind

/-- F1 below the cutoff: the LP's box (a node's, with global bounds in it) is only known to
hold the points strictly below `c`. -/
theorem F1_rule_lower_below {P : LP m n} {y : Fin m → Rat} {z zu D t e c l l' : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {v : Int}
    (h : dualBound P y = some z) (hF : ValidBelow (obj P) F c (Feasible P))
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hl : P.xl j = some l) (hll : l ≤ l') (hD : 0 < D) (hDd : D ≤ d P y j)
    (hz : zu ≤ z + t * D) (he : 0 ≤ e) (hf : IsFloor v (l' + (c - zu) / D + t + e)) :
    ValidBelow (obj P) F c (fun x => x j ≤ (v : Rat)) :=
  fun x hx hc => F1_rule_lower (F := fun x => F x ∧ obj P x < c) h
    (fun x hx _ => hF x hx.1 hx.2) (fun x hx => hint x hx.1) hl hll hD hDd hz he hf x ⟨hx, hc⟩
    (Rat.le_of_lt hc)

theorem F1_rule_upper_below {P : LP m n} {y : Fin m → Rat} {z zu D t e c u u' : Rat}
    {F : (Fin n → Rat) → Prop} {j : Fin n} {v : Int}
    (h : dualBound P y = some z) (hF : ValidBelow (obj P) F c (Feasible P))
    (hint : ∀ x, F x → ∃ k : Int, x j = (k : Rat))
    (hu : P.xu j = some u) (huu : u' ≤ u) (hD : 0 < D) (hDd : D ≤ -(d P y j))
    (hz : zu ≤ z + t * D) (he : 0 ≤ e) (hf : IsCeil v (u' - (c - zu) / D - t - e)) :
    ValidBelow (obj P) F c (fun x => (v : Rat) ≤ x j) :=
  fun x hx hc => F1_rule_upper (F := fun x => F x ∧ obj P x < c) h
    (fun x hx _ => hF x hx.1 hx.2) (fun x hx => hint x hx.1) hu huu hD hDd hz he hf x ⟨hx, hc⟩
    (Rat.le_of_lt hc)

/-! ## F2. At a whole bound nothing changes -/

/-- F2: at a whole lower bound the floor of the sum is the bound plus the floor of the room. -/
theorem F2_whole_lower {l room v : Int} {q : Rat} (hr : IsFloor room q)
    (hv : IsFloor v ((l : Rat) + q)) : v = l + room := by
  have h1 : v ≤ l + room := by
    apply int_le_of_lt_add_one
    rw [Rat.intCast_add]
    have := hv.1; have := hr.2
    grind
  have h2 : l + room ≤ v := by
    apply int_le_of_lt_add_one
    rw [Rat.intCast_add]
    have := hv.2; have := hr.1
    grind
  omega

/-- F2: at a whole upper bound the ceiling of the difference is the bound less the floor of
the room. -/
theorem F2_whole_upper {u room v : Int} {q : Rat} (hr : IsFloor room q)
    (hv : IsCeil v ((u : Rat) - q)) : v = u - room := by
  have h1 : v ≤ u - room := by
    apply int_ge_of_gt_sub_one
    rw [Rat.intCast_sub]
    have := hv.2; have := hr.1
    grind
  have h2 : u - room ≤ v := by
    apply int_ge_of_gt_sub_one
    rw [Rat.intCast_sub]
    have := hv.1; have := hr.2
    grind
  omega

/-! ## F3. A new bound past the bound in force -/

/-- F3: the points worth at most `c` lie at or below `v` (F1) and at or above the bound in
force `l'`: with `v < l'` there is none. -/
theorem F3_nothing_left_lower {α : Type} {f : α → Rat} {F : α → Prop} {col : α → Rat}
    {c l' : Rat} {v : Int} (hv : ValidUpTo f F c (fun x => col x ≤ (v : Rat)))
    (hbox : ∀ x, F x → l' ≤ col x) (hcross : (v : Rat) < l') : ∀ x, F x → c < f x := by
  intro x hx
  by_cases hc : f x ≤ c
  · have h1 : col x ≤ (v : Rat) := hv x hx hc
    have h2 := hbox x hx
    grind
  · grind

theorem F3_nothing_left_upper {α : Type} {f : α → Rat} {F : α → Prop} {col : α → Rat}
    {c u' : Rat} {v : Int} (hv : ValidUpTo f F c (fun x => (v : Rat) ≤ col x))
    (hbox : ∀ x, F x → col x ≤ u') (hcross : u' < (v : Rat)) : ∀ x, F x → c < f x := by
  intro x hx
  by_cases hc : f x ≤ c
  · have h1 : (v : Rat) ≤ col x := hv x hx hc
    have h2 := hbox x hx
    grind
  · grind

/-! ## F4. The bound less the floor of the room, refuted -/

/-- The one-column program `min −x`, `0 ≤ x ≤ u`, no rows. -/
def oneCol (u : Rat) : LP 0 1 :=
  { c := fun _ => -1, c0 := 0, A := fun i => i.elim0, xl := fun _ => some 0
    xu := fun _ => some u, rl := fun i => i.elim0, ru := fun i => i.elim0 }

theorem oneCol_d (u : Rat) (y : Fin 0 → Rat) (j : Fin 1) : d (oneCol u) y j = -1 := by
  simp [d, oneCol, sumN]; try grind

theorem oneCol_dual (u : Rat) (y : Fin 0 → Rat) : dualBound (oneCol u) y = some (-u) := by
  have := dualBound_of_all (P := oneCol u) (y := y) (fun i => i.elim0) (fun _ => -u)
    (fun i => i.elim0) (fun j => by
      rw [oneCol_d]
      unfold term
      rw [ite_neg (by grind), ite_pos (by grind)]
      show some (-1 * u) = some (-u)
      congr 1; grind)
  rw [this]
  simp [sumN, oneCol]; try grind

theorem oneCol_obj (u : Rat) (x : Fin 1 → Rat) : obj (oneCol u) x = -x 0 := by
  unfold obj dot; rw [sumN_one]; simp [oneCol]; try grind

theorem oneCol_feasible (u : Rat) (x : Fin 1 → Rat) (h1 : 0 ≤ x 0) (h2 : x 0 ≤ u) :
    Feasible (oneCol u) x := by
  refine ⟨fun j => ?_, fun i => i.elim0⟩
  have hj : j = 0 := Fin.ext (by omega)
  subst hj
  constructor
  · intro a ha; simp [oneCol] at ha; grind
  · intro a ha; simp [oneCol] at ha; grind

/-- F4, REFUTED for an upper bound that is not whole: `min −x`, x integer in [0, 17/2]: `z` is
−17/2 and `d` −1. Below the cutoff −59/10 the room is 13/5: 17/2 − floor(13/5) = 13/2 cuts off
x = 6 (value −6 < −59/10). The ceiling of the difference, ceil(59/10) = 6, keeps it. -/
theorem F4_upper_bound_less_the_floor_cuts_a_point :
    dualBound (oneCol (17 / 2)) (fun _ => 0) = some (-(17 / 2)) ∧
    d (oneCol (17 / 2)) (fun _ => 0) 0 = -1 ∧
    IsFloor 2 ((-59 / 10 - -(17 / 2)) / 1) ∧ IsCeil 6 ((17 : Rat) / 2 - (-59 / 10 - -(17 / 2)) / 1) ∧
    ∃ x : Fin 1 → Rat, Feasible (oneCol (17 / 2)) x ∧ x 0 = ((6 : Int) : Rat) ∧
      obj (oneCol (17 / 2)) x < -59 / 10 ∧ ¬ (17 : Rat) / 2 - ((2 : Int) : Rat) ≤ x 0 := by
  refine ⟨oneCol_dual _ _, oneCol_d _ _ _, ⟨by grind, by grind⟩, ⟨by grind, by grind⟩,
    fun _ => 6, ?_, ?_, ?_, ?_⟩
  · exact oneCol_feasible _ _ (by grind) (by grind)
  · show (6 : Rat) = ((6 : Int) : Rat); rfl
  · rw [oneCol_obj]; grind
  · show ¬ (17 : Rat) / 2 - ((2 : Int) : Rat) ≤ 6
    have : ((2 : Int) : Rat) = 2 := rfl
    rw [this]; grind

/-! ## F5. The numbers of the finding -/

/-- F5: x ≥ 2/5, reduced cost 21/20, room 7/10 below the first incumbent. The bound plus the
floor of the room is 2/5, and no whole number lies in [2/5, 2/5]; the floor of the sum is 1. -/
theorem F5_the_finding :
    IsFloor 0 ((7 : Rat) / 10 / (21 / 20)) ∧ (∀ k : Int, ¬ ((2 : Rat) / 5 ≤ (k : Rat) ∧ (k : Rat) ≤ 2 / 5 + ((0 : Int) : Rat))) ∧
    IsFloor 1 ((2 : Rat) / 5 + 7 / 10 / (21 / 20)) := by
  refine ⟨⟨by grind, by grind⟩, ?_, ⟨by grind, by grind⟩⟩
  intro k ⟨h1, h2⟩
  have z : ((0 : Int) : Rat) = 0 := rfl
  rw [z] at h2
  have a1 : ((0 : Int) : Rat) < (k : Rat) := by rw [z]; grind
  have a2 : (k : Rat) < ((1 : Int) : Rat) := by
    have : ((1 : Int) : Rat) = 1 := rfl
    rw [this]; grind
  have b1 := Rat.intCast_lt_intCast.mp a1
  have b2 := Rat.intCast_lt_intCast.mp a2
  omega

end FractionalFixing

#print axioms FractionalFixing.F1_rule_lower
#print axioms FractionalFixing.F1_rule_upper
#print axioms FractionalFixing.F1_rule_lower_below
#print axioms FractionalFixing.F1_rule_upper_below
#print axioms FractionalFixing.F2_whole_lower
#print axioms FractionalFixing.F2_whole_upper
#print axioms FractionalFixing.F3_nothing_left_lower
#print axioms FractionalFixing.F3_nothing_left_upper
#print axioms FractionalFixing.F4_upper_bound_less_the_floor_cuts_a_point
#print axioms FractionalFixing.F5_the_finding
