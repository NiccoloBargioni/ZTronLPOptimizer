/-
  LoopBound.lean: a lower bound on the optimum of a linear program from inexact multipliers,
  when some bounds are missing ("zero the rows, box the columns").

  The program is `min cᵀx + c0`, `rl ≤ A·x ≤ ru`, `xl ≤ x ≤ xu`; a missing bound is `none`.
  The rule: (1) `zeroY P y` sets `y_i` to 0 in every row where it leans on a missing side;
  (2) `boxed P R` replaces a missing `xl_j` by `−R_j` and a missing `xu_j` by `R_j`;
  (3) the bound is `dualBound (boxed P R) (zeroY P y)`.

  What is proved (exact arithmetic over `Rat`, no floating point, no tolerance): the bound
  always exists (L2); it is at most the objective at every feasible point that lies in the
  box (L3), and at every feasible point at all when some optimal solution lies in the box
  (L4); it equals the bound with the missing column terms left out minus `Σ |d_j|·R_j` over
  the columns that lean on a missing bound (L5); with no optimum in the box it can lie above
  the optimum (L6), and so can leaving the terms out (L7); a bound for a program stays a
  bound when rows are added (L8).  What is NOT proved: nothing here says that an optimal
  solution does lie in the box for a given `R`, nor how to choose `R`; that is a hypothesis.

  Core Lean only (no Mathlib, no `sorry`, no extra axioms).  Compile with the 4.36.0 binary.

  Stand-alone: everything from `sumN` to `dualBound_none_iff` in the section "Copied" is
  copied verbatim from `verification/lean/DualBound.lean` (namespace changed to `LoopBound`;
  only the definitions and lemmas needed here were taken).
-/

namespace LoopBound

/-! # Copied verbatim from `verification/lean/DualBound.lean` -/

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

/-- Termwise `≤` and equal sums give termwise equality. -/
theorem sumN_le_eq : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) →
    sumN n f = sumN n g → ∀ j, f j = g j := by
  intro n
  induction n with
  | zero => intro f g _ _ j; exact j.elim0
  | succ n ih =>
    intro f g h he j
    simp only [sumN] at he
    have h1 := sumN_le n (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    have e1 : sumN n (fun i => f i.castSucc) = sumN n (fun i => g i.castSucc) := by grind
    have e2 : f (Fin.last n) = g (Fin.last n) := by grind
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · exact ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc) e1 k
    · exact e2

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


/-! # The new rule -/

/-- A small sum lemma (new): `Σ (f − g) = Σ f − Σ g`. -/
theorem sumN_sub : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 - 0; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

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

/-- `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- A term, counted as 0 when it is missing. -/
def present (t : Rat) (lo hi : Option Rat) : Rat := (term t lo hi).getD 0

/-- What the box costs in one column: `|t|·r` if `t` leans on a missing bound, else 0. -/
def price (t : Rat) (lo hi : Option Rat) (r : Rat) : Rat :=
  match term t lo hi with
  | some _ => 0
  | none => qabs t * r

/-- `B`: `c0` plus every term that is present (missing ones counted as 0). -/
def dropB (P : LP m n) (y : Fin m → Rat) : Rat :=
  P.c0 + sumN m (fun i => present (y i) (P.rl i) (P.ru i)) +
    sumN n (fun j => present (d P y j) (P.xl j) (P.xu j))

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

/-- L4. If some optimal solution lies in the box, the bound is at most the objective at every
feasible point. -/
theorem L4_optimum {P : LP m n} {y : Fin m → Rat} {R : Fin n → Rat} {b : Rat}
    (hopt : ∃ xs, Feasible P xs ∧ (∀ x, Feasible P x → obj P xs ≤ obj P x) ∧ InBox P R xs)
    (h : dualBound (boxed P R) (zeroY P y) = some b) :
    ∀ x, Feasible P x → b ≤ obj P x := by
  obtain ⟨xs, hxs, hmin, hbox⟩ := hopt
  intro x hx
  have h1 := L3_box hxs hbox h
  have h2 := hmin x hx
  grind

/-- One boxed column term: the present part minus the price. -/
theorem term_boxed (t : Rat) (lo hi : Option Rat) (r : Rat) :
    term t (some (lo.getD (-r))) (some (hi.getD r)) = some (present t lo hi - price t lo hi r) := by
  rcases lo with _ | l <;> rcases hi with _ | u <;>
    by_cases h1 : 0 < t <;> by_cases h2 : t < 0 <;>
    simp [term, present, price, qabs, h1, h2] <;> grind

/-- L5. The exact price of the box: bound `= B − Σ_j |d_j|·R_j` over the columns whose reduced
cost leans on a missing bound (`B = dropB P y'`).  Holds for every `R`. -/
theorem L5_price (P : LP m n) (y : Fin m → Rat) (R : Fin n → Rat) :
    dualBound (boxed P R) (zeroY P y) =
      some (dropB P (zeroY P y) -
        sumN n (fun j => price (d P (zeroY P y) j) (P.xl j) (P.xu j) (R j))) := by
  have hr : ∀ i, term (zeroY P y i) ((boxed P R).rl i) ((boxed P R).ru i) =
      some (present (zeroY P y i) (P.rl i) (P.ru i)) := by
    intro i
    have hn := term_zeroY P y i
    show term (zeroY P y i) (P.rl i) (P.ru i) = some ((term (zeroY P y i) (P.rl i) (P.ru i)).getD 0)
    cases hh : term (zeroY P y i) (P.rl i) (P.ru i) with
    | none => exact absurd hh hn
    | some v => rfl
  rw [dualBound_of_all _ _ hr (fun j => term_boxed _ _ _ _)]
  congr 1
  unfold dropB
  rw [sumN_sub]
  simp only [d_boxed]
  show P.c0 + _ + (_ - _) = _
  grind

/-- L5, consequence: a larger box never gives a larger bound. -/
theorem L5_monotone (P : LP m n) (y : Fin m → Rat) (R R' : Fin n → Rat)
    (hRR : ∀ j, R j ≤ R' j) {b b' : Rat}
    (h : dualBound (boxed P R) (zeroY P y) = some b)
    (h' : dualBound (boxed P R') (zeroY P y) = some b') : b' ≤ b := by
  rw [L5_price] at h h'
  have e := Option.some.inj h
  have e' := Option.some.inj h'
  have hp : ∀ j, price (d P (zeroY P y) j) (P.xl j) (P.xu j) (R j) ≤
      price (d P (zeroY P y) j) (P.xl j) (P.xu j) (R' j) := by
    intro j
    unfold price
    split
    · exact Rat.le_refl
    · have ha : 0 ≤ qabs (d P (zeroY P y) j) := by unfold qabs; split <;> grind
      exact Rat.mul_le_mul_of_nonneg_left (hRR j) ha
  have := sumN_le n _ _ hp
  grind

/-- L5, consequence: where no reduced cost leans on a missing bound, the box costs nothing. -/
theorem L5_no_lean (P : LP m n) (y : Fin m → Rat) (R : Fin n → Rat)
    (hn : ∀ j, term (d P (zeroY P y) j) (P.xl j) (P.xu j) ≠ none) :
    dualBound (boxed P R) (zeroY P y) = some (dropB P (zeroY P y)) := by
  rw [L5_price]
  have hz : (fun j => price (d P (zeroY P y) j) (P.xl j) (P.xu j) (R j)) = fun _ => 0 := by
    funext j
    unfold price
    split
    · rfl
    · rename_i hh; exact absurd hh (hn j)
  rw [hz, sumN_zero]
  congr 1; grind

/-- L5, consequence: leaving the missing column terms out is the box with `R = 0`. -/
theorem drop_is_box_zero (P : LP m n) (y : Fin m → Rat) :
    dualBound (boxed P (fun _ => 0)) (zeroY P y) = some (dropB P (zeroY P y)) := by
  rw [L5_price]
  have hz : (fun j => price (d P (zeroY P y) j) (P.xl j) (P.xu j) 0) = fun _ => 0 := by
    funext j
    unfold price
    split <;> grind
  rw [hz, sumN_zero]
  congr 1; grind

/-! ## L6 and L7: one concrete program

`min −x`, one row `x ≤ 5`, `x ≥ 0`, no upper bound on `x`; optimum `−5` at `x = 5`.
Multiplier `y = −1/2` (the exact one is `−1`); reduced cost `d = −1/2` leans on the missing
upper bound of `x`.  Box `R = 1`. -/

def exP : LP 1 1 :=
  { c := fun _ => -1, c0 := 0, A := fun _ _ => 1,
    xl := fun _ => some 0, xu := fun _ => none,
    rl := fun _ => none, ru := fun _ => some 5 }

def exY : Fin 1 → Rat := fun _ => -1 / 2

def exR : Fin 1 → Rat := fun _ => 1

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

theorem ex_zeroY : zeroY exP exY = exY := by
  funext i
  unfold zeroY
  rw [ite_neg]
  simp [exP, exY]
  grind

theorem ex_d (j : Fin 1) : d exP exY j = -1 / 2 := by
  unfold d; rw [sumN_one]; simp [exP, exY]; grind

theorem ex_dot (i : Fin 1) (x : Fin 1 → Rat) : dot (exP.A i) x = x 0 := by
  unfold dot; rw [sumN_one]; simp [exP]

theorem ex_obj (x : Fin 1 → Rat) : obj exP x = -(x 0) := by
  unfold obj dot; rw [sumN_one]; simp [exP]; grind

theorem ex_feasible (v : Rat) (h0 : 0 ≤ v) (h5 : v ≤ 5) : Feasible exP (fun _ => v) := by
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
  · simp [exP] at hl; grind
  · simp [exP] at hu
  · simp [exP] at hl
  · rw [ex_dot]; simp [exP] at hu; grind

theorem ex_optimum (x : Fin 1 → Rat) (hx : Feasible exP x) : -5 ≤ obj exP x := by
  have h := (hx.2 0).2 5 rfl
  rw [ex_dot] at h
  rw [ex_obj]; grind

theorem ex_bound : dualBound (boxed exP exR) (zeroY exP exY) = some (-3) := by
  rw [ex_zeroY]
  have := dualBound_of_all (P := boxed exP exR) (y := exY) (fun _ => -5 / 2) (fun _ => -1 / 2)
    (fun i => by simp [term, boxed, exP, exY]; grind)
    (fun j => by rw [d_boxed, ex_d]; simp [term, boxed, exP, exR]; grind)
  rw [this, sumN_one, sumN_one]; simp [boxed, exP]; grind

/-- L6. The box is needed: here the bound is `−3`, the optimum is `−5` (at `x = 5`), so the
bound lies above the optimum; by L4 no optimal solution lies in the box, although the box
does hold feasible points (`x = 1`). -/
theorem L6_box_is_needed :
    exR 0 ≥ 0 ∧
    dualBound (boxed exP exR) (zeroY exP exY) = some (-3) ∧
    Feasible exP (fun _ => 5) ∧ obj exP (fun _ => 5) = -5 ∧ obj exP (fun _ => 5) < -3 ∧
    (∀ x, Feasible exP x → -5 ≤ obj exP x) ∧
    (Feasible exP (fun _ => 1) ∧ InBox exP exR (fun _ => 1)) ∧
    ¬ (∃ xs, Feasible exP xs ∧ (∀ x, Feasible exP x → obj exP xs ≤ obj exP x) ∧
        InBox exP exR xs) := by
  have hf5 := ex_feasible 5 (by grind) (by grind)
  have ho5 : obj exP (fun _ => 5) = -5 := by rw [ex_obj]
  refine ⟨by simp [exR]; grind, ex_bound, hf5, ho5, by rw [ho5]; grind, ex_optimum,
    ⟨ex_feasible 1 (by grind) (by grind), fun j => ⟨fun h => ?_, fun _ => ?_⟩⟩, ?_⟩
  · simp [exP] at h
  · simp [exR]
  · intro hopt
    have := L4_optimum hopt ex_bound _ hf5
    rw [ho5] at this; grind

/-- L7. Leaving the term out is wrong: on the same program `B = −5/2`, above the optimum
`−5`. -/
theorem L7_drop_is_wrong :
    dropB exP (zeroY exP exY) = -5 / 2 ∧
    Feasible exP (fun _ => 5) ∧ obj exP (fun _ => 5) = -5 ∧ obj exP (fun _ => 5) < -5 / 2 ∧
    (∀ x, Feasible exP x → -5 ≤ obj exP x) := by
  have hB : dropB exP (zeroY exP exY) = -5 / 2 := by
    rw [ex_zeroY]; unfold dropB
    rw [sumN_one, sumN_one, ex_d]
    simp [present, term, exP, exY]; grind
  have ho5 : obj exP (fun _ => 5) = -5 := by rw [ex_obj]
  exact ⟨hB, ex_feasible 5 (by grind) (by grind), ho5, by rw [ho5]; grind, ex_optimum⟩

/-- L8. Adding rows keeps a bound a bound; so the larger of an old bound for `P` and a new one
for `Q` bounds `Q`. -/
theorem L8_keep_the_best {m' : Nat} (P : LP m n) (Q : LP m' n)
    (hc : Q.c = P.c) (hc0 : Q.c0 = P.c0) (hQP : ∀ x, Feasible Q x → Feasible P x)
    (bOld bNew : Rat) (hOld : ∀ x, Feasible P x → bOld ≤ obj P x)
    (hNew : ∀ x, Feasible Q x → bNew ≤ obj Q x) :
    (∀ x, Feasible Q x → bOld ≤ obj Q x) ∧ (∀ x, Feasible Q x → max bOld bNew ≤ obj Q x) := by
  have e : ∀ x, obj Q x = obj P x := by intro x; unfold obj; rw [hc, hc0]
  have h1 : ∀ x, Feasible Q x → bOld ≤ obj Q x := by
    intro x hx; rw [e]; exact hOld x (hQP x hx)
  refine ⟨h1, fun x hx => ?_⟩
  have a := h1 x hx
  have b := hNew x hx
  grind

end LoopBound

/-! ## Axioms -/

#print axioms LoopBound.L1_zeroed_rows
#print axioms LoopBound.L2_bound_exists
#print axioms LoopBound.L3_box
#print axioms LoopBound.L4_optimum
#print axioms LoopBound.L5_price
#print axioms LoopBound.L5_monotone
#print axioms LoopBound.L5_no_lean
#print axioms LoopBound.drop_is_box_zero
#print axioms LoopBound.L6_box_is_needed
#print axioms LoopBound.L7_drop_is_wrong
#print axioms LoopBound.L8_keep_the_best
