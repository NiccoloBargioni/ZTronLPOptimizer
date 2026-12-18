/-
  NodeReach.lean: the lower bound of a branch-and-bound node from inexact multipliers, when a
  missing column bound is first replaced by a bound the ROOT's rows imply ("fill"), and only
  what is still missing is replaced by a box of reach `R j`.

  The model (as in LoopBound.lean / DualBound.lean).  A program is `min cᵀx + c0` subject to
  `rl ≤ A·x ≤ ru` and `xl ≤ x ≤ xu`, exact rationals, a missing bound is `none`.
  `Feasible P x`: every present bound holds at `x`.  `obj P x = cᵀx + c0`.
  `dualBound P y = c0 + Σ_i term (y i) (rl i) (ru i) + Σ_j term (d y j) (xl j) (xu j)`, with
  `d y j = c_j − Σ_i A_ij·y_i`; it is `none` when a multiplier leans on a missing side.
  `zeroY P y`: `y_i := 0` where `y_i` leans on a missing row side.
  `boxed P R`: a missing `xl_j` becomes `−R j`, a missing `xu_j` becomes `R j`.
  `InBox P R x := ∀ j, (P.xl j = none → −R j ≤ x j) ∧ (P.xu j = none → x j ≤ R j)`.
  New here:
  `fill P lo hi`: `xl j := if P.xl j = none then lo j else P.xl j`, the same for `xu`, `hi`.
  `Implied P lo hi`: every feasible x of P has `l ≤ x j` for `lo j = some l` and `x j ≤ u`
    for `hi j = some u`.
  `nodeRule P lo hi R y := dualBound (boxed (fill P lo hi) R) (zeroY P y)`
    (`zeroY (fill P lo hi) y = zeroY P y` by `rfl`: `zeroY_fill`).
  `Tightens P Q`: Q has P's costs, matrix and rows, and every present column bound of P is
    present in Q and at least as tight (a node of the tree below P).

  Theorem map (one line each).
  N1  under `Implied`, `Feasible (fill P lo hi) x ↔ Feasible P x` (→ holds always: N1_fill_le).
  N2  the rule always gives a number: `∃ b, nodeRule P lo hi R y = some b`.
  N3  under `Implied`, `b ≤ obj P x` at every feasible x of P within `R j` of 0 on every
      side still missing in `fill P lo hi`.  No sign condition on `R` is needed.
  N4  under `Implied`, if no side is missing in `fill P lo hi`, `b ≤ obj P x` at every
      feasible x (no assumption on `R`, no optimum).  N4_needs_implied: without `Implied`
      this is false (proved counterexample).
  N5  if every feasible x of Q is feasible for P, `Implied P lo hi → Implied Q lo hi`
      (no need for equal rows/costs); N5_node: the same for `Tightens P Q`;
      N5_node_bound: N3 at a node Q with the root's `lo`, `hi`.
  N6  stopped node: `cut ≤ b` ⇒ no feasible x of P in the box with `obj P x < cut`.
  N7  `max parent (min objective b)` bounds every N3 point and is `≥ parent`, for any
      `objective`.  N7_child: for a child Q (`Tightens P Q`), `max nodeBound (min objective b)`
      bounds every feasible point of Q inside the NODE's box and is `≥ nodeBound`.
      N7_child_needs_node_box: it is false at a child point that is inside the child's box
      but outside the node's (the branch filled a side that the node had to box).
  N8  one column x ≥ 0 with row x ≤ 10⁶, one column z ∈ [0,1], cost −x/10⁶ + z, y = 0,
      R = 1000: the box alone gives −1/1000 > optimum −1; the rule with the implied
      `hi x = 10⁶` gives −1 ≤ −1.

  What is NOT proved.
  * That the propagation computing `lo`, `hi` is right: `Implied P lo hi` is a hypothesis.
  * Floating point: everything is exact `Rat` arithmetic, no tolerances.
  * That a feasible (let alone optimal) point lies in the box where nothing is implied:
    the box condition of N3, N6, N7 is a hypothesis; nothing here chooses `R`.
  * That the rule is better than the box alone in general (filling with an implied bound
    larger than `R j` gives a lower, still valid, number); N8 is one case where it is.

  Core Lean only (no Mathlib, no `sorry`, no extra axioms).  Compile with the 4.36.0 binary.

  Stand-alone: the section "Copied" is copied verbatim from
  `verification/lean/LoopBound.lean` (itself copied from `DualBound.lean`); namespace changed
  to `NodeReach`; only what is needed here was taken.
-/

namespace NodeReach

/-! # Copied verbatim from `verification/lean/DualBound.lean` (via `LoopBound.lean`) -/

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

/-- A. `dualBound_none_iff`: the bound is missing exactly when some multiplier needs a bound
that is missing. -/
theorem dualBound_none_iff (P : LP m n) (y : Fin m → Rat) :
    dualBound P y = none ↔
      (∃ i, (0 < y i ∧ P.rl i = none) ∨ (y i < 0 ∧ P.ru i = none)) ∨
      (∃ j, (0 < d P y j ∧ P.xl j = none) ∨ (d P y j < 0 ∧ P.xu j = none)) := by
  unfold dualBound
  rw [optAdd_eq_none, optAdd_eq_none, optSum_none_iff, optSum_none_iff]
  simp only [term_eq_none_iff]
  constructor
  · rintro ((h | h) | h)
    · cases h
    · exact Or.inl h
    · exact Or.inr h
  · rintro (h | h)
    · exact Or.inl (Or.inr h)
    · exact Or.inr h

/-! # Copied verbatim from `verification/lean/LoopBound.lean` -/

/-- Step 1: `y_i` set to 0 where it leans on a missing row side. -/
def zeroY (P : LP m n) (y : Fin m → Rat) : Fin m → Rat := fun i =>
  if (0 < y i ∧ P.rl i = none) ∨ (y i < 0 ∧ P.ru i = none) then 0 else y i

/-- Step 2: a missing `xl_j` becomes `−R_j`, a missing `xu_j` becomes `R_j`; the rest stays. -/
def boxed (P : LP m n) (R : Fin n → Rat) : LP m n :=
  { c := P.c, c0 := P.c0, A := P.A,
    xl := fun j => some ((P.xl j).getD (-R j)),
    xu := fun j => some ((P.xu j).getD (R j)),
    rl := P.rl, ru := P.ru }

/-- `x` lies in the box: `−R_j ≤ x_j` where `xl_j` is missing, `x_j ≤ R_j` where `xu_j` is. -/
def InBox (P : LP m n) (R : Fin n → Rat) (x : Fin n → Rat) : Prop :=
  ∀ j, (P.xl j = none → -R j ≤ x j) ∧ (P.xu j = none → x j ≤ R j)

/-- The box does not change the reduced costs. -/
theorem d_boxed (P : LP m n) (R : Fin n → Rat) (y : Fin m → Rat) :
    d (boxed P R) y = d P y := rfl

/-- After step 1 every row term is present. -/
theorem term_zeroY (P : LP m n) (y : Fin m → Rat) (i : Fin m) :
    term (zeroY P y i) (P.rl i) (P.ru i) ≠ none := by
  intro h
  rw [term_eq_none_iff] at h
  unfold zeroY at h
  by_cases hc : (0 < y i ∧ P.rl i = none) ∨ (y i < 0 ∧ P.ru i = none)
  · rw [ite_pos hc] at h; grind
  · rw [ite_neg hc] at h; exact hc h

/-- L1. Step 1 leaves no row term missing; and (weak duality, for `y'`) a present
`dualBound P y'` is at most the objective at every feasible point of `P`. -/
theorem L1_zeroed_rows (P : LP m n) (y : Fin m → Rat) :
    (∀ i, term (zeroY P y i) (P.rl i) (P.ru i) ≠ none) ∧
    (∀ (b : Rat) (x : Fin n → Rat), dualBound P (zeroY P y) = some b → Feasible P x →
      b ≤ obj P x) :=
  ⟨term_zeroY P y, fun _ _ h hx => weak_duality h hx⟩

/-- L2. The bound of the rule always exists. -/
theorem L2_bound_exists (P : LP m n) (y : Fin m → Rat) (R : Fin n → Rat) :
    dualBound (boxed P R) (zeroY P y) ≠ none := by
  intro h
  rw [dualBound_none_iff] at h
  rcases h with ⟨i, hi⟩ | ⟨j, hj⟩
  · exact term_zeroY P y i ((term_eq_none_iff _ _ _).mpr hi)
  · rcases hj with ⟨_, h⟩ | ⟨_, h⟩ <;> cases h

/-- A feasible point of `P` inside the box is feasible for `boxed P R`. -/
theorem feasible_boxed {P : LP m n} {R : Fin n → Rat} {x : Fin n → Rat}
    (hx : Feasible P x) (hb : InBox P R x) : Feasible (boxed P R) x := by
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => hx.2 i⟩
  · have e : (P.xl j).getD (-R j) = l := Option.some.inj hl
    cases h : P.xl j with
    | none => rw [h] at e; simp at e; rw [← e]; exact (hb j).1 h
    | some l' => rw [h] at e; simp at e; rw [← e]; exact (hx.1 j).1 l' h
  · have e : (P.xu j).getD (R j) = u := Option.some.inj hu
    cases h : P.xu j with
    | none => rw [h] at e; simp at e; rw [← e]; exact (hb j).2 h
    | some u' => rw [h] at e; simp at e; rw [← e]; exact (hx.1 j).2 u' h

/-- L3. At a feasible point inside the box, the bound is at most the objective. -/
theorem L3_box {P : LP m n} {y : Fin m → Rat} {R : Fin n → Rat} {x : Fin n → Rat} {b : Rat}
    (hx : Feasible P x) (hb : InBox P R x)
    (h : dualBound (boxed P R) (zeroY P y) = some b) : b ≤ obj P x := by
  have := weak_duality (P := boxed P R) h (feasible_boxed hx hb)
  exact this

/-! # New: filling missing column bounds with bounds the root's rows imply -/

/-- A missing `xl_j` becomes `lo j`, a missing `xu_j` becomes `hi j`; present ones stay; the
rows, matrix and costs are left alone. -/
def fill (P : LP m n) (lo hi : Fin n → Option Rat) : LP m n :=
  { c := P.c, c0 := P.c0, A := P.A,
    xl := fun j => if P.xl j = none then lo j else P.xl j,
    xu := fun j => if P.xu j = none then hi j else P.xu j,
    rl := P.rl, ru := P.ru }

/-- `lo`, `hi` are implied by `P`: they hold at every feasible point of `P`. -/
def Implied (P : LP m n) (lo hi : Fin n → Option Rat) : Prop :=
  ∀ x, Feasible P x → ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- The rule at a node. -/
def nodeRule (P : LP m n) (lo hi : Fin n → Option Rat) (R : Fin n → Rat) (y : Fin m → Rat) :
    Option Rat :=
  dualBound (boxed (fill P lo hi) R) (zeroY P y)

/-- `fill` leaves the rows alone, so step 1 is the same on the filled program. -/
theorem zeroY_fill (P : LP m n) (lo hi : Fin n → Option Rat) (y : Fin m → Rat) :
    zeroY (fill P lo hi) y = zeroY P y := rfl

theorem obj_fill (P : LP m n) (lo hi : Fin n → Option Rat) (x : Fin n → Rat) :
    obj (fill P lo hi) x = obj P x := rfl

theorem fill_xl_cases {P : LP m n} {lo hi : Fin n → Option Rat} {j : Fin n} {l : Rat}
    (hl : (fill P lo hi).xl j = some l) : P.xl j = some l ∨ (P.xl j = none ∧ lo j = some l) := by
  change (if P.xl j = none then lo j else P.xl j) = some l at hl
  by_cases h : P.xl j = none
  · rw [ite_pos h] at hl; exact Or.inr ⟨h, hl⟩
  · rw [ite_neg h] at hl; exact Or.inl hl

theorem fill_xu_cases {P : LP m n} {lo hi : Fin n → Option Rat} {j : Fin n} {u : Rat}
    (hu : (fill P lo hi).xu j = some u) : P.xu j = some u ∨ (P.xu j = none ∧ hi j = some u) := by
  change (if P.xu j = none then hi j else P.xu j) = some u at hu
  by_cases h : P.xu j = none
  · rw [ite_pos h] at hu; exact Or.inr ⟨h, hu⟩
  · rw [ite_neg h] at hu; exact Or.inl hu

theorem fill_xl_of_some {P : LP m n} {lo hi : Fin n → Option Rat} {j : Fin n} {l : Rat}
    (h : P.xl j = some l) : (fill P lo hi).xl j = some l := by
  change (if P.xl j = none then lo j else P.xl j) = some l
  rw [ite_neg (by rw [h]; simp), h]

theorem fill_xu_of_some {P : LP m n} {lo hi : Fin n → Option Rat} {j : Fin n} {u : Rat}
    (h : P.xu j = some u) : (fill P lo hi).xu j = some u := by
  change (if P.xu j = none then hi j else P.xu j) = some u
  rw [ite_neg (by rw [h]; simp), h]

theorem fill_xl_none {P : LP m n} {lo hi : Fin n → Option Rat} {j : Fin n}
    (h : (fill P lo hi).xl j = none) : P.xl j = none ∧ lo j = none := by
  change (if P.xl j = none then lo j else P.xl j) = none at h
  by_cases hp : P.xl j = none
  · rw [ite_pos hp] at h; exact ⟨hp, h⟩
  · rw [ite_neg hp] at h; exact absurd h hp

theorem fill_xu_none {P : LP m n} {lo hi : Fin n → Option Rat} {j : Fin n}
    (h : (fill P lo hi).xu j = none) : P.xu j = none ∧ hi j = none := by
  change (if P.xu j = none then hi j else P.xu j) = none at h
  by_cases hp : P.xu j = none
  · rw [ite_pos hp] at h; exact ⟨hp, h⟩
  · rw [ite_neg hp] at h; exact absurd h hp

/-- N1, the direction that needs nothing: `fill` only adds bounds. -/
theorem N1_fill_le {P : LP m n} {lo hi : Fin n → Option Rat} {x : Fin n → Rat}
    (hx : Feasible (fill P lo hi) x) : Feasible P x :=
  ⟨fun j => ⟨fun l hl => (hx.1 j).1 l (fill_xl_of_some hl),
    fun u hu => (hx.1 j).2 u (fill_xu_of_some hu)⟩, fun i => hx.2 i⟩

/-- N1. Under `Implied P lo hi`, filling does not change the feasible set. -/
theorem N1_feasible_fill {P : LP m n} {lo hi : Fin n → Option Rat} (hI : Implied P lo hi)
    (x : Fin n → Rat) : Feasible (fill P lo hi) x ↔ Feasible P x := by
  constructor
  · exact N1_fill_le
  · intro hx
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => hx.2 i⟩
    · rcases fill_xl_cases hl with h | ⟨_, h⟩
      · exact (hx.1 j).1 l h
      · exact (hI x hx j).1 l h
    · rcases fill_xu_cases hu with h | ⟨_, h⟩
      · exact (hx.1 j).2 u h
      · exact (hI x hx j).2 u h

/-- N2. The rule always gives a number. -/
theorem N2_exists (P : LP m n) (lo hi : Fin n → Option Rat) (R : Fin n → Rat)
    (y : Fin m → Rat) : ∃ b, nodeRule P lo hi R y = some b := by
  have h := L2_bound_exists (fill P lo hi) y R
  rw [zeroY_fill] at h
  unfold nodeRule
  cases e : dualBound (boxed (fill P lo hi) R) (zeroY P y) with
  | none => exact absurd e h
  | some b => exact ⟨b, rfl⟩

/-- N3. Under `Implied P lo hi`, the number is at most the objective at every feasible point
of `P` that lies within `R j` of 0 on every side still missing after `fill`.  (The box
condition is `InBox (fill P lo hi) R x` written out.) -/
theorem N3_bound {P : LP m n} {lo hi : Fin n → Option Rat} {R : Fin n → Rat}
    {y : Fin m → Rat} {b : Rat} {x : Fin n → Rat}
    (hI : Implied P lo hi) (hx : Feasible P x)
    (hbox : ∀ j, ((fill P lo hi).xl j = none → -R j ≤ x j) ∧
      ((fill P lo hi).xu j = none → x j ≤ R j))
    (h : nodeRule P lo hi R y = some b) : b ≤ obj P x := by
  have h' : dualBound (boxed (fill P lo hi) R) (zeroY (fill P lo hi) y) = some b := h
  exact L3_box (P := fill P lo hi) (y := y) ((N1_feasible_fill hI x).mpr hx) hbox h'

/-- N4. Under `Implied P lo hi`, if no side is missing after `fill`, the number is at most
the objective at every feasible point of `P`; nothing is assumed about `R` or an optimum. -/
theorem N4_complete {P : LP m n} {lo hi : Fin n → Option Rat} {R : Fin n → Rat}
    {y : Fin m → Rat} {b : Rat}
    (hI : Implied P lo hi)
    (hfull : ∀ j, (fill P lo hi).xl j ≠ none ∧ (fill P lo hi).xu j ≠ none)
    (h : nodeRule P lo hi R y = some b) : ∀ x, Feasible P x → b ≤ obj P x :=
  fun _ hx => N3_bound hI hx
    (fun j => ⟨fun e => absurd e (hfull j).1, fun e => absurd e (hfull j).2⟩) h

/-- N5. What holds at every feasible point of `P` holds at every feasible point of `Q` when
`Q`'s feasible set lies inside `P`'s.  (Equal rows and costs are not needed for this.) -/
theorem N5_implied_at_node {P : LP m n} {Q : LP m n} {lo hi : Fin n → Option Rat}
    (hQP : ∀ x, Feasible Q x → Feasible P x) (hI : Implied P lo hi) : Implied Q lo hi :=
  fun x hx => hI x (hQP x hx)

/-- `Q` is a node below `P`: same costs, matrix and rows; every present column bound of `P`
is present in `Q` and at least as tight (`Q` may also have bounds `P` lacks). -/
def Tightens (P Q : LP m n) : Prop :=
  Q.c = P.c ∧ Q.c0 = P.c0 ∧ Q.A = P.A ∧ Q.rl = P.rl ∧ Q.ru = P.ru ∧
  ∀ j, (∀ l, P.xl j = some l → ∃ l', Q.xl j = some l' ∧ l ≤ l') ∧
       (∀ u, P.xu j = some u → ∃ u', Q.xu j = some u' ∧ u' ≤ u)

theorem feasible_of_tightens {P Q : LP m n} (hT : Tightens P Q) {x : Fin n → Rat}
    (hx : Feasible Q x) : Feasible P x := by
  obtain ⟨_, _, hA, hrl, hru, hb⟩ := hT
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ?_⟩
  · obtain ⟨l', hl', hle⟩ := (hb j).1 l hl
    exact Rat.le_trans hle ((hx.1 j).1 l' hl')
  · obtain ⟨u', hu', hle⟩ := (hb j).2 u hu
    exact Rat.le_trans ((hx.1 j).2 u' hu') hle
  · have h := hx.2 i
    rw [hA, hrl, hru] at h
    exact h

theorem obj_tightens {P Q : LP m n} (hT : Tightens P Q) (x : Fin n → Rat) :
    obj Q x = obj P x := by
  unfold obj; rw [hT.1, hT.2.1]

/-- A node's box (after `fill`) lies inside its child's box (after `fill`). -/
theorem inBox_tightens {P Q : LP m n} (hT : Tightens P Q) {lo hi : Fin n → Option Rat}
    {R : Fin n → Rat} {x : Fin n → Rat} (hb : InBox (fill P lo hi) R x) :
    InBox (fill Q lo hi) R x := by
  intro j
  refine ⟨fun h => ?_, fun h => ?_⟩
  · obtain ⟨hq, hl⟩ := fill_xl_none h
    have hp : P.xl j = none := by
      cases e : P.xl j with
      | none => rfl
      | some l =>
        obtain ⟨l', hl', _⟩ := (hT.2.2.2.2.2 j).1 l e
        rw [hq] at hl'; cases hl'
    apply (hb j).1
    change (if P.xl j = none then lo j else P.xl j) = none
    rw [ite_pos hp, hl]
  · obtain ⟨hq, hu⟩ := fill_xu_none h
    have hp : P.xu j = none := by
      cases e : P.xu j with
      | none => rfl
      | some u =>
        obtain ⟨u', hu', _⟩ := (hT.2.2.2.2.2 j).2 u e
        rw [hq] at hu'; cases hu'
    apply (hb j).2
    change (if P.xu j = none then hi j else P.xu j) = none
    rw [ite_pos hp, hu]

/-- N5 at a node of the tree: what the root's rows imply holds at every node below it. -/
theorem N5_node {P Q : LP m n} {lo hi : Fin n → Option Rat} (hT : Tightens P Q)
    (hI : Implied P lo hi) : Implied Q lo hi :=
  N5_implied_at_node (fun _ hx => feasible_of_tightens hT hx) hI

/-- N5 with N3: the rule at a node `Q` with the root's `lo`, `hi`. -/
theorem N5_node_bound {P Q : LP m n} {lo hi : Fin n → Option Rat} {R : Fin n → Rat}
    {y : Fin m → Rat} {b : Rat} (hT : Tightens P Q) (hI : Implied P lo hi)
    (h : nodeRule Q lo hi R y = some b) :
    ∀ x, Feasible Q x → InBox (fill Q lo hi) R x → b ≤ obj Q x :=
  fun _ hx hb => N3_bound (N5_node hT hI) hx hb h

/-- N6. A stopped node needs no optimum: if `cut ≤ b`, no feasible point in the box has an
objective below `cut`. -/
theorem N6_stop {P : LP m n} {lo hi : Fin n → Option Rat} {R : Fin n → Rat}
    {y : Fin m → Rat} {b cut : Rat}
    (hI : Implied P lo hi) (h : nodeRule P lo hi R y = some b) (hcut : cut ≤ b) :
    ¬ ∃ x, Feasible P x ∧ InBox (fill P lo hi) R x ∧ obj P x < cut := by
  rintro ⟨x, hx, hb, hlt⟩
  have := N3_bound hI hx hb h
  grind

theorem le_max_l (a b : Rat) : a ≤ max a b := by rw [Rat.max_def]; split <;> grind

/-- `max p (min o b)` is a bound wherever `p` and `b` are, and is `≥ p`. -/
theorem max_min_le {p o b v : Rat} (hp : p ≤ v) (hb : b ≤ v) : max p (min o b) ≤ v ∧
    p ≤ max p (min o b) := by
  refine ⟨?_, le_max_l _ _⟩
  rw [Rat.max_def, Rat.min_def]
  split <;> split <;> grind

/-- N7. What the node hands on: with `parent` a bound at the node's points (the points of
N3), `max parent (min objective b)` is a bound at those points and is `≥ parent`, whatever
`objective` is. -/
theorem N7_hand_on {P : LP m n} {lo hi : Fin n → Option Rat} {R : Fin n → Rat}
    {y : Fin m → Rat} {b : Rat} (hI : Implied P lo hi) (h : nodeRule P lo hi R y = some b)
    (parent objective : Rat)
    (hpar : ∀ x, Feasible P x → InBox (fill P lo hi) R x → parent ≤ obj P x) :
    (∀ x, Feasible P x → InBox (fill P lo hi) R x → max parent (min objective b) ≤ obj P x) ∧
    parent ≤ max parent (min objective b) := by
  refine ⟨fun x hx hb => (max_min_le (hpar x hx hb) (N3_bound hI hx hb h)).1, le_max_l _ _⟩

/-- N7 for a child `Q` of the node `P` (a branching probe, `Tightens P Q`): with `nodeBound` a
bound at the node's points and `b` the rule's number at the child, `max nodeBound (min
objective b)` is a bound at every feasible point of the child that lies in the NODE's box,
and is `≥ nodeBound`.  (Outside the node's box it can fail: `N7_child_needs_node_box`.) -/
theorem N7_child {P Q : LP m n} {lo hi : Fin n → Option Rat} {R : Fin n → Rat}
    {y : Fin m → Rat} {b : Rat} (hT : Tightens P Q) (hI : Implied P lo hi)
    (h : nodeRule Q lo hi R y = some b) (nodeBound objective : Rat)
    (hnode : ∀ x, Feasible P x → InBox (fill P lo hi) R x → nodeBound ≤ obj P x) :
    (∀ x, Feasible Q x → InBox (fill P lo hi) R x →
      max nodeBound (min objective b) ≤ obj Q x) ∧
    nodeBound ≤ max nodeBound (min objective b) := by
  refine ⟨fun x hx hb => ?_, le_max_l _ _⟩
  have h1 := hnode x (feasible_of_tightens hT hx) hb
  rw [← obj_tightens hT] at h1
  exact (max_min_le h1 (N5_node_bound hT hI h x hx (inBox_tightens hT hb))).1

/-! ## Two small helpers for the examples -/

theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide

theorem term_pos {t l : Rat} {hi : Option Rat} (h : 0 < t) : term t (some l) hi = some (t * l) := by
  unfold term; rw [ite_pos h]

theorem term_neg {t u : Rat} {lo : Option Rat} (h : t < 0) : term t lo (some u) = some (t * u) := by
  unfold term; rw [ite_neg (by grind), ite_pos h]

/-! ## N4 needs `Implied`: a wrong `lo`, `hi` gives a number above a feasible objective

`min x`, one free row `0·x`, `x` free; `lo = hi = some 1` (not implied: `x = 0` is feasible). -/

def cxP : LP 1 1 :=
  { c := fun _ => 1, c0 := 0, A := fun _ _ => 0,
    xl := fun _ => none, xu := fun _ => none, rl := fun _ => none, ru := fun _ => none }

def cxLo : Fin 1 → Option Rat := fun _ => some 1
def cxHi : Fin 1 → Option Rat := fun _ => some 1
def cxY : Fin 1 → Rat := fun _ => 0

theorem N4_needs_implied :
    (∀ j, (fill cxP cxLo cxHi).xl j ≠ none ∧ (fill cxP cxLo cxHi).xu j ≠ none) ∧
    nodeRule cxP cxLo cxHi (fun _ => 0) cxY = some 1 ∧
    Feasible cxP (fun _ => 0) ∧ obj cxP (fun _ => 0) = 0 ∧ obj cxP (fun _ => 0) < 1 ∧
    ¬ Implied cxP cxLo cxHi := by
  have hf : Feasible cxP (fun _ => 0) :=
    ⟨fun _ => ⟨fun l hl => by simp [cxP] at hl, fun u hu => by simp [cxP] at hu⟩,
     fun _ => ⟨fun l hl => by simp [cxP] at hl, fun u hu => by simp [cxP] at hu⟩⟩
  have ho : obj cxP (fun _ => 0) = 0 := by unfold obj dot; rw [sumN_one]; simp [cxP] <;> grind
  refine ⟨fun j => ⟨by simp [fill, cxP, cxLo], by simp [fill, cxP, cxHi]⟩, ?_, hf, ho,
    by rw [ho]; grind, fun hI => ?_⟩
  · unfold nodeRule
    have hz : zeroY cxP cxY = cxY := by
      funext i; unfold zeroY; rw [ite_neg]; simp [cxY]
    rw [hz]
    have := dualBound_of_all (P := boxed (fill cxP cxLo cxHi) (fun _ => 0)) (y := cxY)
      (fun _ => 0) (fun _ => 1)
      (fun i => by simp [term, cxY])
      (fun j => by
        have hd : d (boxed (fill cxP cxLo cxHi) (fun _ => 0)) cxY j = 1 := by
          unfold d; rw [sumN_one]; simp [boxed, fill, cxP, cxY] <;> grind
        rw [hd]
        refine (term_pos (by grind)).trans ?_
        simp [fill, cxP, cxLo] <;> grind)
    rw [this, sumN_one, sumN_one]; simp [boxed, fill, cxP] <;> grind
  · have := (hI _ hf 0).1 1 rfl
    grind

/-! ## N7 for a child needs the node's box

Node `P`: `min −x`, one free row, `x ≥ 0`, no upper bound, nothing implied, `R = 1`: the rule
gives `−1`.  Child `Q` (a down-branch `x ≤ 10`): the rule gives `−10`.  At `x = 10`, a
feasible point of the child inside the child's box but outside the node's box, the objective
`−10` lies below `max (−1) (min objective (−10))` whatever `objective` is. -/

def chP : LP 1 1 :=
  { c := fun _ => -1, c0 := 0, A := fun _ _ => 0,
    xl := fun _ => some 0, xu := fun _ => none, rl := fun _ => none, ru := fun _ => none }

def chQ : LP 1 1 :=
  { c := fun _ => -1, c0 := 0, A := fun _ _ => 0,
    xl := fun _ => some 0, xu := fun _ => some 10, rl := fun _ => none, ru := fun _ => none }

def chLo : Fin 1 → Option Rat := fun _ => none
def chHi : Fin 1 → Option Rat := fun _ => none
def chR : Fin 1 → Rat := fun _ => 1
def chY : Fin 1 → Rat := fun _ => 0

theorem N7_child_needs_node_box :
    Tightens chP chQ ∧ Implied chP chLo chHi ∧
    nodeRule chP chLo chHi chR chY = some (-1) ∧
    (∀ x, Feasible chP x → InBox (fill chP chLo chHi) chR x → -1 ≤ obj chP x) ∧
    nodeRule chQ chLo chHi chR chY = some (-10) ∧
    Feasible chQ (fun _ => 10) ∧ InBox (fill chQ chLo chHi) chR (fun _ => 10) ∧
    ¬ InBox (fill chP chLo chHi) chR (fun _ => 10) ∧
    obj chQ (fun _ => 10) = -10 ∧
    ∀ objective : Rat, obj chQ (fun _ => 10) < max (-1) (min objective (-10)) := by
  have hT : Tightens chP chQ :=
    ⟨rfl, rfl, rfl, rfl, rfl, fun _ => ⟨fun l hl => ⟨0, rfl, by simp [chP] at hl; grind⟩,
      fun u hu => by simp [chP] at hu⟩⟩
  have hI : Implied chP chLo chHi := fun _ _ _ =>
    ⟨fun l hl => by simp [chLo] at hl, fun u hu => by simp [chHi] at hu⟩
  have hz : ∀ P : LP 1 1, P.rl = (fun _ => none) → zeroY P chY = chY := by
    intro P _; funext i; unfold zeroY; rw [ite_neg]; simp [chY]
  have hP : nodeRule chP chLo chHi chR chY = some (-1) := by
    unfold nodeRule
    rw [hz chP rfl]
    have := dualBound_of_all (P := boxed (fill chP chLo chHi) chR) (y := chY)
      (fun _ => 0) (fun _ => -1)
      (fun i => by simp [term, chY])
      (fun j => by
        have hd : d (boxed (fill chP chLo chHi) chR) chY j = -1 := by
          unfold d; rw [sumN_one]; simp [boxed, fill, chP, chY] <;> grind
        rw [hd]
        refine (term_neg (by grind)).trans ?_
        simp [fill, chP, chHi, chR] <;> grind)
    rw [this, sumN_one, sumN_one]; simp [boxed, fill, chP] <;> grind
  have hQ : nodeRule chQ chLo chHi chR chY = some (-10) := by
    unfold nodeRule
    rw [hz chQ rfl]
    have := dualBound_of_all (P := boxed (fill chQ chLo chHi) chR) (y := chY)
      (fun _ => 0) (fun _ => -10)
      (fun i => by simp [term, chY])
      (fun j => by
        have hd : d (boxed (fill chQ chLo chHi) chR) chY j = -1 := by
          unfold d; rw [sumN_one]; simp [boxed, fill, chQ, chY] <;> grind
        rw [hd]
        refine (term_neg (by grind)).trans ?_
        simp [fill, chQ] <;> grind)
    rw [this, sumN_one, sumN_one]; simp [boxed, fill, chQ] <;> grind
  have ho : obj chQ (fun _ => 10) = -10 := by unfold obj dot; rw [sumN_one]; simp [chQ] <;> grind
  have hf : Feasible chQ (fun _ => 10) :=
    ⟨fun _ => ⟨fun l hl => by simp [chQ] at hl; grind, fun u hu => by simp [chQ] at hu; grind⟩,
     fun _ => ⟨fun l hl => by simp [chQ] at hl, fun u hu => by simp [chQ] at hu⟩⟩
  refine ⟨hT, hI, hP, fun x hx hb => N3_bound hI hx hb hP, hQ, hf, ?_, ?_, ho, ?_⟩
  · intro j
    exact ⟨fun h => by simp [fill, chQ] at h, fun h => by simp [fill, chQ] at h⟩
  · intro hb
    have := (hb 0).2 (by simp [fill, chP, chHi])
    simp [chR] at this; grind
  · intro objective
    rw [ho]
    have := (max_min_le (p := -1) (o := objective) (b := -10) (v := max (-1) (min objective (-10)))
      (le_max_l _ _) (by rw [Rat.max_def]; split <;> grind)).2
    grind

/-! ## N8: filling matters

Columns `x` (index 0) and `z` (index 1); `min −x/10⁶ + z`; row `x ≤ 10⁶`; `x ≥ 0` with no
upper bound, `0 ≤ z ≤ 1`.  Optimum `−1` at `x = 10⁶`, `z = 0`.  The row implies `x ≤ 10⁶`
(`hi 0 = some 10⁶`).  Multipliers `y = 0`, box `R = 1000`. -/

def eP : LP 1 2 :=
  { c := fun j => if j = 0 then -1 / 1000000 else 1, c0 := 0,
    A := fun _ j => if j = 0 then 1 else 0,
    xl := fun _ => some 0,
    xu := fun j => if j = 0 then none else some 1,
    rl := fun _ => none, ru := fun _ => some 1000000 }

def eLo : Fin 2 → Option Rat := fun _ => none
def eHi : Fin 2 → Option Rat := fun j => if j = 0 then some 1000000 else none
def eR : Fin 2 → Rat := fun _ => 1000
def eY : Fin 1 → Rat := fun _ => 0
def eX : Fin 2 → Rat := fun j => if j = 0 then 1000000 else 0

theorem e_zeroY : zeroY eP eY = eY := by
  funext i; unfold zeroY; rw [ite_neg]; simp [eY]

theorem e_dot (i : Fin 1) (x : Fin 2 → Rat) : dot (eP.A i) x = x 0 := by
  unfold dot; rw [sumN_two]; simp [eP] <;> grind

theorem e_obj (x : Fin 2 → Rat) : obj eP x = -1 / 1000000 * x 0 + x 1 := by
  unfold obj dot; rw [sumN_two]; simp [eP] <;> grind

theorem e_d (j : Fin 2) : d eP eY j = eP.c j := by
  unfold d; rw [sumN_one]; simp [eY] <;> grind

theorem N8_filling_matters :
    Implied eP eLo eHi ∧
    dualBound (boxed eP eR) (zeroY eP eY) = some (-1 / 1000) ∧
    nodeRule eP eLo eHi eR eY = some (-1) ∧
    Feasible eP eX ∧ obj eP eX = -1 ∧ (∀ x, Feasible eP x → -1 ≤ obj eP x) ∧
    obj eP eX < -1 / 1000 ∧
    ¬ InBox eP eR eX ∧ InBox (fill eP eLo eHi) eR eX := by
  have hI : Implied eP eLo eHi := by
    intro x hx j
    refine ⟨fun l hl => by simp [eLo] at hl, fun u hu => ?_⟩
    rcases fin2 j with rfl | rfl
    · simp [eHi] at hu
      have h := (hx.2 0).2 1000000 rfl
      rw [e_dot] at h; grind
    · simp [eHi] at hu
  have hbox : dualBound (boxed eP eR) (zeroY eP eY) = some (-1 / 1000) := by
    rw [e_zeroY]
    have := dualBound_of_all (P := boxed eP eR) (y := eY) (fun _ => 0)
      (fun j => if j = 0 then -1 / 1000 else 0)
      (fun i => by simp [term, eY])
      (fun j => by
        rw [d_boxed, e_d]
        rcases fin2 j with rfl | rfl
        · simp [term, boxed, eP, eR]; grind
        · simp [term, boxed, eP] <;> grind)
    rw [this, sumN_one, sumN_two]; simp [boxed, eP]; grind
  have hrule : nodeRule eP eLo eHi eR eY = some (-1) := by
    unfold nodeRule
    rw [e_zeroY]
    have := dualBound_of_all (P := boxed (fill eP eLo eHi) eR) (y := eY) (fun _ => 0)
      (fun j => if j = 0 then -1 else 0)
      (fun i => by simp [term, eY])
      (fun j => by
        rw [d_boxed]
        have hd : d (fill eP eLo eHi) eY j = eP.c j := e_d j
        rw [hd]
        rcases fin2 j with rfl | rfl
        · simp [term, boxed, fill, eP, eHi]; grind
        · simp [term, boxed, fill, eP] <;> grind)
    rw [this, sumN_one, sumN_two]; simp [boxed, fill, eP] <;> grind
  have hf : Feasible eP eX := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp [eP] at hl; rcases fin2 j with rfl | rfl <;> simp [eX] <;> grind
    · rcases fin2 j with rfl | rfl
      · simp [eP] at hu
      · simp [eP] at hu; simp [eX]; grind
    · simp [eP] at hl
    · rw [e_dot]; simp [eP] at hu; simp [eX]; grind
  have ho : obj eP eX = -1 := by rw [e_obj]; simp [eX]; grind
  have hopt : ∀ x, Feasible eP x → -1 ≤ obj eP x := by
    intro x hx
    have h1 := (hx.2 0).2 1000000 rfl
    rw [e_dot] at h1
    have h2 := (hx.1 1).1 0 rfl
    rw [e_obj]; grind
  refine ⟨hI, hbox, hrule, hf, ho, hopt, by rw [ho]; grind, fun hb => ?_, fun j => ?_⟩
  · have := (hb 0).2 (by simp [eP])
    simp [eX, eR] at this; grind
  · rcases fin2 j with rfl | rfl
    · exact ⟨fun h => by simp [fill, eP] at h, fun h => by simp [fill, eP, eHi] at h⟩
    · exact ⟨fun h => by simp [fill, eP] at h, fun h => by simp [fill, eP] at h⟩

end NodeReach

/-! ## Axioms -/

#print axioms NodeReach.zeroY_fill
#print axioms NodeReach.N1_fill_le
#print axioms NodeReach.N1_feasible_fill
#print axioms NodeReach.N2_exists
#print axioms NodeReach.N3_bound
#print axioms NodeReach.N4_complete
#print axioms NodeReach.N4_needs_implied
#print axioms NodeReach.N5_implied_at_node
#print axioms NodeReach.N5_node
#print axioms NodeReach.N5_node_bound
#print axioms NodeReach.N6_stop
#print axioms NodeReach.N7_hand_on
#print axioms NodeReach.N7_child
#print axioms NodeReach.N7_child_needs_node_box
#print axioms NodeReach.N8_filling_matters
