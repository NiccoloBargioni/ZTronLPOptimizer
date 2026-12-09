/-
  DualBound.lean — exact-arithmetic mathematics behind the dual (Lagrangian) bound of a
  linear program: for any row multipliers `y`, a lower bound on the minimum.

  The program is `min cᵀx + c0` subject to `xl ≤ x ≤ xu` (columns) and `rl ≤ A·x ≤ ru` (rows).
  Everything here is over `Rat`; there is no floating point and no tolerance.

  Core Lean only (no Mathlib).  Check with:  lean verification/lean/DualBound.lean
  Self-contained: the helpers `sumN`, `dot`, `sumN_add`, `sumN_mul`, `sumN_le`,
  `sumN_exchange`, `sumN_one`, `sumN_two` are copies of the ones in `RayCheck.lean` and
  `UnscaledResolve.lean` (section D).

  Encoding.
  * A vector with `n` entries is a function `Fin n → Rat`; a bound vector is
    `Fin n → Option Rat`, `none` meaning the bound is missing (infinite).
  * A problem is the structure `LP m n` (fields `c c0 A xl xu rl ru`); row `i` of `A` is
    `A i`, and the row activity `(A·x)_i` is `dot (A i) x`.
  * `d P y j = c_j − Σ_i A_ij · y_i` (the reduced costs).
  * `term t lo hi` is the function of the task, mirrored exactly.
  * The "sum of optional terms" is the recursive option-sum `optSum`:
      `optSum 0 f = some 0`,
      `optSum (n+1) f = optAdd (optSum n (f ∘ castSucc)) (f last)`,
    with `optAdd (some a) (some b) = some (a + b)` and `none` otherwise.  So `optSum n f` is
    `some (Σ_j v_j)` when every `f j = some v_j`, and `none` as soon as one `f j` is `none`
    (lemmas `optSum_of_all`, `optSum_some`, `optSum_none_iff`).
  * `dualBound P y = optAdd (optAdd (some c0) (optSum m rowTerms)) (optSum n colTerms)`,
    i.e. `c0 + Σ_i term (y i) (rl i) (ru i) + Σ_j term (d y j) (xl j) (xu j)`, `none` as soon
    as one term is `none`.  `boundWith P y e` is the same with `e j` in place of `d y j`;
    `boundWith P y (d P y) = dualBound P y` holds by `rfl` (`boundWith_d`).
  * `pos t = max t 0`, `neg t = max (−t) 0` with core's `max` on `Rat`.
-/

namespace DualBound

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

/-- `pos t = max t 0`, `neg t = max (−t) 0`. -/
def pos (t : Rat) : Rat := max t 0
def neg (t : Rat) : Rat := max (-t) 0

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

/-- Under complementary slackness at `s`, the term is exactly `t · s`. -/
theorem term_eq_of_cs {t s : Rat} {lo hi : Option Rat}
    (hp : 0 < t → ∃ l, lo = some l ∧ s = l) (hn : t < 0 → ∃ u, hi = some u ∧ s = u) :
    term t lo hi = some (t * s) := by
  unfold term
  by_cases h1 : 0 < t
  · rw [ite_pos h1]
    obtain ⟨l, hl, hs⟩ := hp h1
    rw [hl, hs]
  · rw [ite_neg h1]
    by_cases h2 : t < 0
    · rw [ite_pos h2]
      obtain ⟨u, hu, hs⟩ := hn h2
      rw [hu, hs]
    · rw [ite_neg h2]
      have : t = 0 := by grind
      rw [this]; simp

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

theorem term_formula (t l u : Rat) :
    term t (some l) (some u) = some (pos t * l - neg t * u) := by
  unfold term pos neg
  by_cases h1 : 0 < t
  · rw [ite_pos h1]
    have e1 : max t 0 = t := by grind
    have e2 : max (-t) 0 = 0 := by grind
    rw [e1, e2]; simp; grind
  · rw [ite_neg h1]
    by_cases h2 : t < 0
    · rw [ite_pos h2]
      have e1 : max t 0 = 0 := by grind
      have e2 : max (-t) 0 = -t := by grind
      rw [e1, e2]; simp; grind
    · rw [ite_neg h2]
      have e0 : t = 0 := by grind
      have e1 : max t 0 = 0 := by grind
      have e2 : max (-t) 0 = 0 := by grind
      rw [e1, e2]; simp <;> grind

/-- A. `dualBound_formula`: with every bound present, the bound exists for every `y` and is
`c0 + Σ_i (pos y_i·RL_i − neg y_i·RU_i) + Σ_j (pos d_j·L_j − neg d_j·U_j)`. -/
theorem dualBound_formula (P : LP m n) (L U : Fin n → Rat) (RL RU : Fin m → Rat)
    (hxl : ∀ j, P.xl j = some (L j)) (hxu : ∀ j, P.xu j = some (U j))
    (hrl : ∀ i, P.rl i = some (RL i)) (hru : ∀ i, P.ru i = some (RU i))
    (y : Fin m → Rat) :
    dualBound P y = some (P.c0 +
      sumN m (fun i => pos (y i) * RL i - neg (y i) * RU i) +
      sumN n (fun j => pos (d P y j) * L j - neg (d P y j) * U j)) := by
  apply dualBound_of_all
  · intro i; rw [hrl i, hru i, term_formula]
  · intro j; rw [hxl j, hxu j, term_formula]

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

/-! ## B. Tightness -/

/-- Complementary slackness of `x` and `y`. -/
def CS (P : LP m n) (x : Fin n → Rat) (y : Fin m → Rat) : Prop :=
  (∀ i, (0 < y i → ∃ l, P.rl i = some l ∧ dot (P.A i) x = l) ∧
        (y i < 0 → ∃ u, P.ru i = some u ∧ dot (P.A i) x = u)) ∧
  (∀ j, (0 < d P y j → ∃ l, P.xl j = some l ∧ x j = l) ∧
        (d P y j < 0 → ∃ u, P.xu j = some u ∧ x j = u))

/-- B. `tight_of_cs`: a feasible `x` in complementary slackness with `y` makes the bound equal
to its objective. -/
theorem tight_of_cs {P : LP m n} {x : Fin n → Rat} {y : Fin m → Rat}
    (_hx : Feasible P x) (hcs : CS P x y) : dualBound P y = some (dot P.c x + P.c0) := by
  have h := dualBound_of_all (P := P) (y := y)
    (fun i => y i * dot (P.A i) x) (fun j => d P y j * x j)
    (fun i => term_eq_of_cs (hcs.1 i).1 (hcs.1 i).2)
    (fun j => term_eq_of_cs (hcs.2 j).1 (hcs.2 j).2)
  rw [h, gap_identity P y x]
  congr 1
  grind

/-- B. `optimal_of_cs`: such an `x` is optimal. -/
theorem optimal_of_cs {P : LP m n} {x : Fin n → Rat} {y : Fin m → Rat}
    (hx : Feasible P x) (hcs : CS P x y) :
    ∀ x', Feasible P x' → dot P.c x + P.c0 ≤ dot P.c x' + P.c0 :=
  fun _ hx' => weak_duality (tight_of_cs hx hcs) hx'

/-- From a term equal to `t · s` at an `s` within the bounds, complementary slackness of that
term. -/
theorem cs_of_term {t s : Rat} {lo hi : Option Rat} (h : term t lo hi = some (t * s))
    (hlo : ∀ l, lo = some l → l ≤ s) (hhi : ∀ u, hi = some u → s ≤ u) :
    (0 < t → ∃ l, lo = some l ∧ s = l) ∧ (t < 0 → ∃ u, hi = some u ∧ s = u) := by
  unfold term at h
  constructor
  · intro h1
    rw [ite_pos h1] at h
    cases hl : lo with
    | none => rw [hl] at h; cases h
    | some l =>
      rw [hl] at h
      have hv : t * l = t * s := Option.some.inj h
      refine ⟨l, rfl, ?_⟩
      have hle := hlo l hl
      apply Classical.byContradiction
      intro hne
      have := Rat.mul_lt_mul_of_pos_left (show l < s by grind) h1
      grind
  · intro h2
    have h1 : ¬ 0 < t := by grind
    rw [ite_neg h1, ite_pos h2] at h
    cases hu : hi with
    | none => rw [hu] at h; cases h
    | some u =>
      rw [hu] at h
      have hv : t * u = t * s := Option.some.inj h
      refine ⟨u, rfl, ?_⟩
      have hle := hhi u hu
      apply Classical.byContradiction
      intro hne
      have := Rat.mul_lt_mul_of_pos_left (show s < u by grind) (show 0 < -t by grind)
      grind

/-- B. `cs_of_tight` (proved as stated): a feasible `x` whose objective equals the bound is in
complementary slackness with `y`. -/
theorem cs_of_tight {P : LP m n} {x : Fin n → Rat} {y : Fin m → Rat}
    (hx : Feasible P x) (h : dualBound P y = some (dot P.c x + P.c0)) : CS P x y := by
  obtain ⟨gr, gc, hgr, hgc, hb⟩ := dualBound_some h
  have hr : ∀ i, gr i ≤ y i * dot (P.A i) x := fun i =>
    term_le (hgr i) (hx.2 i).1 (hx.2 i).2
  have hc : ∀ j, gc j ≤ d P y j * x j := fun j =>
    term_le (hgc j) (hx.1 j).1 (hx.1 j).2
  have s1 := sumN_le m _ _ hr
  have s2 := sumN_le n _ _ hc
  have gap := gap_identity P y x
  have e1 : sumN m gr = sumN m (fun i => y i * dot (P.A i) x) := by grind
  have e2 : sumN n gc = sumN n (fun j => d P y j * x j) := by grind
  have t1 := sumN_le_eq m _ _ hr e1
  have t2 := sumN_le_eq n _ _ hc e2
  refine ⟨fun i => ?_, fun j => ?_⟩
  · have ht := hgr i
    rw [t1 i] at ht
    exact cs_of_term ht (hx.2 i).1 (hx.2 i).2
  · have ht := hgc j
    rw [t2 j] at ht
    exact cs_of_term ht (hx.1 j).1 (hx.1 j).2

/-! ## C. Closing missing bounds around a known optimum -/

/-- The second problem: same `c`, `c0`, `A`, other bounds. -/
def withBounds (P : LP m n) (xl' xu' : Fin n → Option Rat) (rl' ru' : Fin m → Option Rat) :
    LP m n :=
  { P with xl := xl', xu := xu', rl := rl', ru := ru' }

/-- `Extends`: every bound present in `P` is the same in the second problem. -/
def Extends (P : LP m n) (xl' xu' : Fin n → Option Rat) (rl' ru' : Fin m → Option Rat) :
    Prop :=
  (∀ j l, P.xl j = some l → xl' j = some l) ∧ (∀ j u, P.xu j = some u → xu' j = some u) ∧
  (∀ i l, P.rl i = some l → rl' i = some l) ∧ (∀ i u, P.ru i = some u → ru' i = some u)

/-- C. `cs_extends`: complementary slackness survives closing missing bounds.  (Feasibility in
the second problem is among the hypotheses as stated, but not needed.) -/
theorem cs_extends {P : LP m n} {xl' xu' : Fin n → Option Rat} {rl' ru' : Fin m → Option Rat}
    {x : Fin n → Rat} {y : Fin m → Rat} (hext : Extends P xl' xu' rl' ru')
    (_hx : Feasible (withBounds P xl' xu' rl' ru') x) (hcs : CS P x y) :
    CS (withBounds P xl' xu' rl' ru') x y := by
  obtain ⟨exl, exu, erl, eru⟩ := hext
  refine ⟨fun i => ⟨fun h => ?_, fun h => ?_⟩, fun j => ⟨fun h => ?_, fun h => ?_⟩⟩
  · obtain ⟨l, hl, he⟩ := (hcs.1 i).1 h
    exact ⟨l, erl i l hl, he⟩
  · obtain ⟨u, hu, he⟩ := (hcs.1 i).2 h
    exact ⟨u, eru i u hu, he⟩
  · obtain ⟨l, hl, he⟩ := (hcs.2 j).1 h
    exact ⟨l, exl j l hl, he⟩
  · obtain ⟨u, hu, he⟩ := (hcs.2 j).2 h
    exact ⟨u, exu j u hu, he⟩

/-- C. `tight_after_closing`: in the second problem the bound at `y` is the objective of `x`,
and `x` is optimal there. -/
theorem tight_after_closing {P : LP m n} {xl' xu' : Fin n → Option Rat}
    {rl' ru' : Fin m → Option Rat} {x : Fin n → Rat} {y : Fin m → Rat}
    (hext : Extends P xl' xu' rl' ru')
    (hx : Feasible (withBounds P xl' xu' rl' ru') x) (hcs : CS P x y) :
    dualBound (withBounds P xl' xu' rl' ru') y = some (dot P.c x + P.c0) ∧
    ∀ x', Feasible (withBounds P xl' xu' rl' ru') x' → dot P.c x + P.c0 ≤ dot P.c x' + P.c0 := by
  have hcs' := cs_extends hext hx hcs
  exact ⟨tight_of_cs hx hcs', optimal_of_cs hx hcs'⟩

/-! ## Small vectors -/

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j.val = 0 then a else b

def ob2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j.val = 0 then a else b

theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

theorem dot_v2 (a b c e : Rat) : dot (v2 a b) (v2 c e) = a * c + b * e := by
  unfold dot; rw [sumN_two]; rfl

/-! ## D. A reduced-cost vector that is not exactly `c − Aᵀy` -/

/-- D data: one column, no row, `c = 1`, `c0 = 0`, `1000000 ≤ x ≤ 2000000`. -/
def dP : LP 0 1 :=
  { c := fun _ => 1, c0 := 0, A := fun i => i.elim0,
    xl := fun _ => some 1000000, xu := fun _ => some 2000000,
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

/-- D data: `e = 1 + 1/10000000`. -/
def dE : Fin 1 → Rat := fun _ => 1 + 1 / 10000000

def dY : Fin 0 → Rat := fun i => i.elim0

/-- D. `boundWith_unsound`: the universal claim "`boundWith y e = some b` and `x` feasible
imply `b ≤ cᵀx + c0`" is FALSE.  The specification's numbers: the minimum is `1000000`
(attained at `x = 1000000`, and every feasible `x` has `cᵀx ≥ 1000000`), `dualBound` with
the true `d = 1` is `some 1000000`, and `boundWith` with `e = 1 + 1/10^7` is
`some (1000000 + 1/10)`, above the minimum. -/
theorem boundWith_unsound :
    Feasible dP (fun _ => 1000000) ∧ dot dP.c (fun _ => 1000000) + dP.c0 = 1000000 ∧
    (∀ x, Feasible dP x → 1000000 ≤ dot dP.c x + dP.c0) ∧
    d dP dY 0 = 1 ∧
    dualBound dP dY = some 1000000 ∧
    boundWith dP dY dE = some (1000000 + 1 / 10) ∧
    ¬ (∀ (m n : Nat) (P : LP m n) (y : Fin m → Rat) (e : Fin n → Rat) (b : Rat)
        (x : Fin n → Rat), boundWith P y e = some b → Feasible P x → b ≤ dot P.c x + P.c0) := by
  have hd : d dP dY 0 = 1 := by unfold d; simp [sumN, dP] <;> grind
  have hdb : dualBound dP dY = some 1000000 := by
    have := dualBound_of_all (P := dP) (y := dY) (fun i => i.elim0) (fun _ => 1000000)
      (fun i => i.elim0)
      (fun j => by
        rw [fin1 j, hd]; unfold term; rw [ite_pos (by grind)]; simp [dP])
    rw [this, sumN_one]; simp [sumN, dP] <;> grind
  have hbw : boundWith dP dY dE = some (1000000 + 1 / 10) := by
    have := boundWith_of_all (P := dP) (y := dY) (e := dE) (fun i => i.elim0)
      (fun _ => (1 + 1 / 10000000) * 1000000)
      (fun i => i.elim0)
      (fun j => by unfold term dE; rw [ite_pos (by grind)]; simp [dP])
    rw [this, sumN_one]; simp [sumN, dP] <;> grind
  have hfeas : Feasible dP (fun _ => 1000000) := by
    refine ⟨fun j => ⟨?_, ?_⟩, fun i => i.elim0⟩ <;> intro b hb <;>
      simp [dP] at hb <;> grind
  have hobj : dot dP.c (fun _ => 1000000) + dP.c0 = 1000000 := by
    unfold dot; rw [sumN_one]; simp [dP] <;> grind
  refine ⟨hfeas, hobj, fun x hx => weak_duality hdb hx, hd, hdb, hbw, ?_⟩
  intro hall
  have := hall 0 1 dP dY dE _ _ hbw hfeas
  rw [hobj] at this
  grind

/-! ## E. Concrete examples -/

/-- E1 data: `min x0 + x1`, row `1 ≤ x0 + x1`, `0 ≤ x0, x1 ≤ 3`, `c0 = c0v`. -/
def e1P (c0v : Rat) : LP 1 2 :=
  { c := v2 1 1, c0 := c0v, A := fun _ => v2 1 1,
    xl := ob2 (some 0) (some 0), xu := ob2 (some 3) (some 3),
    rl := fun _ => some 1, ru := fun _ => none }

def yc (k : Rat) : Fin 1 → Rat := fun _ => k

theorem e1_d (c0v k : Rat) (j : Fin 2) : d (e1P c0v) (yc k) j = 1 - k := by
  unfold d; rw [sumN_one]
  rcases fin2 j with rfl | rfl <;> simp [e1P, yc, v2]

theorem e1_bound (c0v k : Rat) (gr : Rat) (gc : Rat)
    (hr : term k (some 1) none = some gr) (hc : term (1 - k) (some 0) (some 3) = some gc) :
    dualBound (e1P c0v) (yc k) = some (c0v + gr + (gc + gc)) := by
  have := dualBound_of_all (P := e1P c0v) (y := yc k) (fun _ => gr) (fun _ => gc)
    (fun i => by simp only [e1P, yc]; exact hr)
    (fun j => by
      rw [e1_d]
      rcases fin2 j with rfl | rfl <;> simp only [e1P, ob2] <;> exact hc)
  rw [this, sumN_one, sumN_two]; rfl

theorem e1_feasible_iff (c0v : Rat) (x : Fin 2 → Rat) :
    Feasible (e1P c0v) x ↔
      (0 ≤ x 0 ∧ x 0 ≤ 3 ∧ 0 ≤ x 1 ∧ x 1 ≤ 3) ∧ 1 ≤ x 0 + x 1 := by
  have hd : dot (v2 1 1) x = x 0 + x 1 := by
    unfold dot; rw [sumN_two]; simp [v2]
  constructor
  · rintro ⟨hc, hr⟩
    have a := (hc 0).1 0 rfl
    have b := (hc 0).2 3 rfl
    have c := (hc 1).1 0 rfl
    have e := (hc 1).2 3 rfl
    have f := (hr 0).1 1 rfl
    simp only [e1P] at f
    rw [hd] at f
    exact ⟨⟨a, b, c, e⟩, f⟩
  · rintro ⟨⟨a, b, c, e⟩, f⟩
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rcases fin2 j with rfl | rfl <;> simp [e1P, ob2] at hl <;> grind
    · rcases fin2 j with rfl | rfl <;> simp [e1P, ob2] at hu <;> grind
    · simp only [e1P] at hl ⊢; rw [hd]; simp at hl; grind
    · simp [e1P] at hu

/-- E1. `e1_small`. -/
theorem e1_small :
    dualBound (e1P 0) (yc 1) = some 1 ∧
    dualBound (e1P 0) (yc 0) = some 0 ∧
    dualBound (e1P 0) (yc 2) = some (-4) ∧
    dualBound (e1P 0) (yc (-1)) = none ∧
    Feasible (e1P 0) (v2 1 0) ∧ dot (e1P 0).c (v2 1 0) + (e1P 0).c0 = 1 ∧
    (∀ x, Feasible (e1P 0) x → 1 ≤ dot (e1P 0).c x + (e1P 0).c0) := by
  have b1 : dualBound (e1P 0) (yc 1) = some 1 := by
    have := e1_bound 0 1 1 0
      (by unfold term; rw [ite_pos (by grind)]; simp)
      (by unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
    rw [this]; congr 1; grind
  refine ⟨b1, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · have := e1_bound 0 0 0 0
      (by unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
      (by unfold term; rw [ite_pos (by grind)]; simp)
    rw [this]; congr 1; grind
  · have := e1_bound 0 2 2 (-3)
      (by unfold term; rw [ite_pos (by grind)]; simp)
      (by unfold term; rw [ite_neg (by grind), ite_pos (by grind)]; simp; grind)
    rw [this]; congr 1; grind
  · rw [dualBound_none_iff]
    exact Or.inl ⟨0, Or.inr ⟨by simp [yc]; grind, rfl⟩⟩
  · rw [e1_feasible_iff]; simp [v2]; grind
  · simp only [e1P]; rw [dot_v2]; grind
  · intro x hx; exact weak_duality b1 hx

/-- E2. `e2_constant`: the same problem with `c0 = 5`. -/
theorem e2_constant : dualBound (e1P 5) (yc 1) = some 6 := by
  have := e1_bound 5 1 1 0
    (by unfold term; rw [ite_pos (by grind)]; simp)
    (by unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
  rw [this]; congr 1; grind

/-- E3 data: one free column, no row, cost `cv`, `c0 = 7`. -/
def e3P (cv : Rat) : LP 0 1 :=
  { c := fun _ => cv, c0 := 7, A := fun i => i.elim0,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

/-- E3. `e3_zero_needs_no_bound`. -/
theorem e3_zero_needs_no_bound :
    dualBound (e3P 0) dY = some 7 ∧ dualBound (e3P 1) dY = none := by
  have hd : ∀ cv, d (e3P cv) dY 0 = cv := by intro cv; unfold d; simp [sumN, e3P] <;> grind
  constructor
  · have := dualBound_of_all (P := e3P 0) (y := dY) (fun i => i.elim0) (fun _ => 0)
      (fun i => i.elim0)
      (fun j => by
        rw [fin1 j, hd]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
    rw [this, sumN_one]; simp [sumN, e3P] <;> grind
  · rw [dualBound_none_iff]
    exact Or.inr ⟨0, Or.inl ⟨by rw [hd]; grind, rfl⟩⟩

/-- E4 data. -/
def a1 : Rat := 3602879701896397 / 36028797018963968
def c1 : Rat := 1351079888211149 / 4503599627370496
def bigB : Rat := 1152921504606846976

theorem c1_sub : c1 - a1 * 3 = 1 / 36028797018963968 := by unfold c1 a1; grind

def e4P : LP 1 2 :=
  { c := v2 c1 3, c0 := 0, A := fun _ => v2 a1 1,
    xl := ob2 (some (-bigB)) (some (-bigB)), xu := ob2 (some bigB) (some bigB),
    rl := fun _ => some 0, ru := fun _ => some 0 }

theorem e4_d0 : d e4P (yc 3) 0 = 1 / 36028797018963968 := by
  unfold d; rw [sumN_one]; simp only [e4P, yc, v2]; simp; exact c1_sub

theorem e4_d1 : d e4P (yc 3) 1 = 0 := by
  unfold d; rw [sumN_one]; simp [e4P, yc, v2]; grind

/-- E4. `e4_rounded_product`. -/
theorem e4_rounded_product :
    d e4P (yc 3) 0 = 1 / 36028797018963968 ∧ 0 < d e4P (yc 3) 0 ∧ d e4P (yc 3) 1 = 0 ∧
    dualBound e4P (yc 3) = some (-32) ∧
    Feasible e4P (v2 (-bigB) (a1 * bigB)) ∧
    dot e4P.c (v2 (-bigB) (a1 * bigB)) + e4P.c0 = -32 ∧
    (∀ x, Feasible e4P x → -32 ≤ dot e4P.c x + e4P.c0) ∧
    boundWith e4P (yc 3) (v2 0 0) = some 0 ∧ (-32 : Rat) < 0 := by
  have hdb : dualBound e4P (yc 3) = some (-32) := by
    have := dualBound_of_all (P := e4P) (y := yc 3) (fun _ => 0)
      (v2 (1 / 36028797018963968 * (-bigB)) 0)
      (fun i => by
        simp only [e4P, yc]; unfold term; rw [ite_pos (by grind)]; simp)
      (fun j => by
        rcases fin2 j with rfl | rfl
        · rw [e4_d0]; unfold term; rw [ite_pos (by grind)]; simp [e4P, ob2, v2]
        · rw [e4_d1]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)]; simp [v2])
    rw [this, sumN_one, sumN_two]; simp [e4P, v2, bigB]; grind
  have hrow : dot (v2 a1 1) (v2 (-bigB) (a1 * bigB)) = 0 := by rw [dot_v2]; grind
  have hfeas : Feasible e4P (v2 (-bigB) (a1 * bigB)) := by
    have hab : a1 * bigB ≤ bigB := by unfold a1 bigB; grind
    have hab' : -bigB ≤ a1 * bigB := by unfold a1 bigB; grind
    have hB : 0 ≤ bigB := by unfold bigB; grind
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rcases fin2 j with rfl | rfl <;> simp [e4P, ob2, v2] at hl ⊢ <;> grind
    · rcases fin2 j with rfl | rfl <;> simp [e4P, ob2, v2] at hu ⊢ <;> grind
    · simp only [e4P] at hl ⊢; rw [hrow]; simp at hl; grind
    · simp only [e4P] at hu ⊢; rw [hrow]; simp at hu; grind
  have hobj : dot e4P.c (v2 (-bigB) (a1 * bigB)) + e4P.c0 = -32 := by
    simp only [e4P]; rw [dot_v2]
    have := c1_sub
    have e : c1 * -bigB + 3 * (a1 * bigB) = -(c1 - a1 * 3) * bigB := by grind
    rw [e, this]; unfold bigB; grind
  have hbw : boundWith e4P (yc 3) (v2 0 0) = some 0 := by
    have := boundWith_of_all (P := e4P) (y := yc 3) (e := v2 0 0) (fun _ => 0) (fun _ => 0)
      (fun i => by
        simp only [e4P, yc]; unfold term; rw [ite_pos (by grind)]; simp)
      (fun j => by
        rcases fin2 j with rfl | rfl <;> simp only [v2] <;> unfold term <;>
          rw [ite_neg (by grind), ite_neg (by grind)])
    rw [this, sumN_one, sumN_two]; simp [e4P] <;> grind
  refine ⟨e4_d0, by rw [e4_d0]; grind, e4_d1, hdb, hfeas, hobj,
    fun x hx => weak_duality hdb hx, hbw, by grind⟩

/-! ## E (continued). Five more concrete examples (E5–E9) -/

def v3 (a b e : Rat) : Fin 3 → Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else e

def ob3 (a b e : Option Rat) : Fin 3 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else e

theorem fin3 : ∀ j : Fin 3, j = 0 ∨ j = 1 ∨ j = 2 := by decide

theorem sumN_three (f : Fin 3 → Rat) : sumN 3 f = f 0 + f 1 + f 2 := by
  simp [sumN]; grind

/-- With no row, the reduced costs are the costs. -/
theorem d_norow {n : Nat} (P : LP 0 n) (y : Fin 0 → Rat) (j : Fin n) : d P y j = P.c j := by
  unfold d; simp [sumN] <;> grind

theorem bigB_eq : bigB = 1152921504606846976 := rfl

/-- E5 data: `c = (1, 1)`, row `T ≤ 1·x0 + 0·x1` (no upper bound), `T ≤ x0 ≤ 2T`,
`−T ≤ x1 ≤ 0`, `T = bigB = 2^60`. -/
def e5P : LP 1 2 :=
  { c := v2 1 1, c0 := 0, A := fun _ => v2 1 0,
    xl := ob2 (some bigB) (some (-bigB)), xu := ob2 (some (2 * bigB)) (some 0),
    rl := fun _ => some bigB, ru := fun _ => none }

theorem e5_d0 : d e5P (yc (1 / bigB)) 0 = 1 - 1 / bigB := by
  unfold d; rw [sumN_one]; simp [e5P, yc, v2]

theorem e5_d1 : d e5P (yc (1 / bigB)) 1 = 1 := by
  unfold d; rw [sumN_one]; simp [e5P, yc, v2] <;> grind

/-- E5. `e5_low_part`. -/
theorem e5_low_part :
    d e5P (yc (1 / bigB)) 0 = 1 - 1 / bigB ∧ 0 < d e5P (yc (1 / bigB)) 0 ∧
    d e5P (yc (1 / bigB)) 1 = 1 ∧
    dualBound e5P (yc (1 / bigB)) = some 0 ∧
    Feasible e5P (v2 bigB (-bigB)) ∧ dot e5P.c (v2 bigB (-bigB)) + e5P.c0 = 0 ∧
    (∀ x, Feasible e5P x → 0 ≤ dot e5P.c x + e5P.c0) ∧
    boundWith e5P (yc (1 / bigB)) (v2 1 1) = some 1 ∧ (0 : Rat) < 1 := by
  have hy : (0 : Rat) < 1 / bigB := by rw [bigB_eq]; grind
  have hd0 : (0 : Rat) < 1 - 1 / bigB := by rw [bigB_eq]; grind
  have hinv : 1 / bigB * bigB = 1 := by rw [bigB_eq]; grind
  have hdb : dualBound e5P (yc (1 / bigB)) = some 0 := by
    have := dualBound_of_all (P := e5P) (y := yc (1 / bigB)) (fun _ => 1 / bigB * bigB)
      (v2 ((1 - 1 / bigB) * bigB) (1 * (-bigB)))
      (fun i => by simp only [e5P, yc]; unfold term; rw [ite_pos hy])
      (fun j => by
        rcases fin2 j with rfl | rfl
        · rw [e5_d0]; unfold term; rw [ite_pos hd0]; simp [e5P, ob2, v2]
        · rw [e5_d1]; unfold term; rw [ite_pos (by grind)]; simp [e5P, ob2, v2])
    rw [this, sumN_one, sumN_two]; congr 1; simp only [e5P, v2]; simp; grind
  have hrow : ∀ x : Fin 2 → Rat, dot (v2 1 0) x = x 0 := by
    intro x; unfold dot; rw [sumN_two]; simp [v2] <;> grind
  have hfeas : Feasible e5P (v2 bigB (-bigB)) := by
    have hB : 0 ≤ bigB := by rw [bigB_eq]; grind
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rcases fin2 j with rfl | rfl <;> simp [e5P, ob2, v2] at hl ⊢ <;> grind
    · rcases fin2 j with rfl | rfl <;> simp [e5P, ob2, v2] at hu ⊢ <;> grind
    · simp only [e5P] at hl ⊢; rw [hrow]; simp [v2] at hl ⊢; grind
    · simp [e5P] at hu
  have hobj : dot e5P.c (v2 bigB (-bigB)) + e5P.c0 = 0 := by
    simp only [e5P]; rw [dot_v2]; grind
  have hbw : boundWith e5P (yc (1 / bigB)) (v2 1 1) = some 1 := by
    have := boundWith_of_all (P := e5P) (y := yc (1 / bigB)) (e := v2 1 1)
      (fun _ => 1 / bigB * bigB) (v2 (1 * bigB) (1 * (-bigB)))
      (fun i => by simp only [e5P, yc]; unfold term; rw [ite_pos hy])
      (fun j => by
        rcases fin2 j with rfl | rfl <;> simp only [v2] <;> unfold term <;>
          rw [ite_pos (by grind)] <;> simp [e5P, ob2])
    rw [this, sumN_one, sumN_two]; congr 1; simp only [e5P, v2]; simp; grind
  exact ⟨e5_d0, by rw [e5_d0]; exact hd0, e5_d1, hdb, hfeas, hobj,
    fun x hx => weak_duality hdb hx, hbw, by grind⟩

theorem a1_pos : 0 < a1 := by unfold a1; grind

theorem c1_pos : 0 < c1 := by unfold c1; grind

/-- E6 data: `c = (a1, 1)`, no row, `3 ≤ x0 ≤ 4`, `−c1 ≤ x1 ≤ 0`. -/
def e6P : LP 0 2 :=
  { c := v2 a1 1, c0 := 0, A := fun i => i.elim0,
    xl := ob2 (some 3) (some (-c1)), xu := ob2 (some 4) (some 0),
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

/-- E6. `e6_term_product`. -/
theorem e6_term_product :
    dualBound e6P dY = some (-1 / 36028797018963968) ∧
    Feasible e6P (v2 3 (-c1)) ∧
    dot e6P.c (v2 3 (-c1)) + e6P.c0 = -1 / 36028797018963968 ∧
    (∀ x, Feasible e6P x → -1 / 36028797018963968 ≤ dot e6P.c x + e6P.c0) ∧
    (-1 / 36028797018963968 : Rat) < 0 := by
  have hs := c1_sub
  have hdb : dualBound e6P dY = some (-1 / 36028797018963968) := by
    have := dualBound_of_all (P := e6P) (y := dY) (fun i => i.elim0) (v2 (a1 * 3) (1 * (-c1)))
      (fun i => i.elim0)
      (fun j => by
        rw [d_norow]
        rcases fin2 j with rfl | rfl
        · simp only [e6P, v2, ob2]; simp; unfold term; rw [ite_pos a1_pos]
        · simp only [e6P, v2, ob2]; simp; unfold term; rw [ite_pos (by grind)]; simp)
    rw [this, sumN_two]; congr 1; simp [sumN, e6P, v2]; grind
  have hfeas : Feasible e6P (v2 3 (-c1)) := by
    have hc := c1_pos
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => i.elim0⟩
    · rcases fin2 j with rfl | rfl <;> simp [e6P, ob2, v2] at hl ⊢ <;> grind
    · rcases fin2 j with rfl | rfl <;> simp [e6P, ob2, v2] at hu ⊢ <;> grind
  have hobj : dot e6P.c (v2 3 (-c1)) + e6P.c0 = -1 / 36028797018963968 := by
    simp only [e6P]; rw [dot_v2]; grind
  exact ⟨hdb, hfeas, hobj, fun x hx => weak_duality hdb hx, by grind⟩

/-- E7 data: `c = (a1)`, `c0 = −c1`, `A = [1]`, row `3 ≤ x0 ≤ 4`, `0 ≤ x0 ≤ 10`. -/
def e7P : LP 1 1 :=
  { c := fun _ => a1, c0 := -c1, A := fun _ _ => 1,
    xl := fun _ => some 0, xu := fun _ => some 10,
    rl := fun _ => some 3, ru := fun _ => some 4 }

theorem e7_d : d e7P (yc a1) 0 = 0 := by
  unfold d; rw [sumN_one]; simp [e7P, yc] <;> grind

/-- E7. `e7_row_term_product`. -/
theorem e7_row_term_product :
    d e7P (yc a1) 0 = 0 ∧
    dualBound e7P (yc a1) = some (-1 / 36028797018963968) ∧
    Feasible e7P (fun _ => 3) ∧
    dot e7P.c (fun _ => 3) + e7P.c0 = -1 / 36028797018963968 ∧
    (∀ x, Feasible e7P x → -1 / 36028797018963968 ≤ dot e7P.c x + e7P.c0) := by
  have hs := c1_sub
  have hdb : dualBound e7P (yc a1) = some (-1 / 36028797018963968) := by
    have := dualBound_of_all (P := e7P) (y := yc a1) (fun _ => a1 * 3) (fun _ => 0)
      (fun i => by simp only [e7P, yc]; unfold term; rw [ite_pos a1_pos])
      (fun j => by
        rw [fin1 j, e7_d]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
    rw [this, sumN_one, sumN_one]; congr 1; simp only [e7P]; grind
  have hdx : ∀ x : Fin 1 → Rat, dot (fun _ => (1 : Rat)) x = x 0 := by
    intro x; unfold dot; rw [sumN_one]; grind
  have hfeas : Feasible e7P (fun _ => 3) := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp [e7P] at hl; grind
    · simp [e7P] at hu; grind
    · simp only [e7P] at hl ⊢; rw [hdx]; simp at hl; grind
    · simp only [e7P] at hu ⊢; rw [hdx]; simp at hu; grind
  have hobj : dot e7P.c (fun _ => 3) + e7P.c0 = -1 / 36028797018963968 := by
    simp only [e7P]; unfold dot; rw [sumN_one]; grind
  exact ⟨e7_d, hdb, hfeas, hobj, fun x hx => weak_duality hdb hx⟩

/-- E8 data: `c = (1, 1)`, no row, `10^16 ≤ x0 ≤ 2·10^16`, `−1 ≤ x1 ≤ 0`. -/
def e8P : LP 0 2 :=
  { c := v2 1 1, c0 := 0, A := fun i => i.elim0,
    xl := ob2 (some 10000000000000000) (some (-1)),
    xu := ob2 (some 20000000000000000) (some 0),
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

/-- E8. `e8_last_place`. -/
theorem e8_last_place :
    dualBound e8P dY = some 9999999999999999 ∧
    Feasible e8P (v2 10000000000000000 (-1)) ∧
    dot e8P.c (v2 10000000000000000 (-1)) + e8P.c0 = 9999999999999999 ∧
    (∀ x, Feasible e8P x → 9999999999999999 ≤ dot e8P.c x + e8P.c0) ∧
    (9999999999999999 : Rat) < 10000000000000000 := by
  have hdb : dualBound e8P dY = some 9999999999999999 := by
    have := dualBound_of_all (P := e8P) (y := dY) (fun i => i.elim0)
      (v2 (1 * 10000000000000000) (1 * (-1)))
      (fun i => i.elim0)
      (fun j => by
        rw [d_norow]
        rcases fin2 j with rfl | rfl <;> simp only [e8P, v2, ob2] <;> simp <;> unfold term <;>
          rw [ite_pos (by grind)] <;> simp)
    rw [this, sumN_two]; congr 1; simp [sumN, e8P, v2]; grind
  have hfeas : Feasible e8P (v2 10000000000000000 (-1)) := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => i.elim0⟩
    · rcases fin2 j with rfl | rfl <;> simp [e8P, ob2, v2] at hl ⊢ <;> grind
    · rcases fin2 j with rfl | rfl <;> simp [e8P, ob2, v2] at hu ⊢ <;> grind
  have hobj : dot e8P.c (v2 10000000000000000 (-1)) + e8P.c0 = 9999999999999999 := by
    simp only [e8P]; rw [dot_v2]; grind
  exact ⟨hdb, hfeas, hobj, fun x hx => weak_duality hdb hx, by grind⟩

/-- E9a data: `c = (1, 1, 1)`, no row, lower bounds `(10^16, 1, −10^16)`, upper bounds
`(2·10^16, 2, 0)`. -/
def e9aP : LP 0 3 :=
  { c := v3 1 1 1, c0 := 0, A := fun i => i.elim0,
    xl := ob3 (some 10000000000000000) (some 1) (some (-10000000000000000)),
    xu := ob3 (some 20000000000000000) (some 2) (some 0),
    rl := fun i => i.elim0, ru := fun i => i.elim0 }

/-- E9b data: `c = (0)`, three rows `0 ≤ 1·x0 ≤ 0`, `0 ≤ x0 ≤ 7`. -/
def e9bP : LP 3 1 :=
  { c := fun _ => 0, c0 := 0, A := fun _ _ => 1,
    xl := fun _ => some 0, xu := fun _ => some 7,
    rl := fun _ => some 0, ru := fun _ => some 0 }

def e9bY : Fin 3 → Rat := v3 10000000000000000 1 (-10000000000000000)

theorem e9b_d : d e9bP e9bY 0 = -1 := by
  unfold d; rw [sumN_three]; simp [e9bP, e9bY, v3]; grind

/-- E9. `e9_cancelling_terms`: (a) and (b). -/
theorem e9_cancelling_terms :
    dualBound e9aP dY = some 1 ∧
    (d e9bP e9bY 0 = -1 ∧ dualBound e9bP e9bY = some (-7)) := by
  refine ⟨?_, e9b_d, ?_⟩
  · have := dualBound_of_all (P := e9aP) (y := dY) (fun i => i.elim0)
      (v3 (1 * 10000000000000000) (1 * 1) (1 * (-10000000000000000)))
      (fun i => i.elim0)
      (fun j => by
        rw [d_norow]
        rcases fin3 j with rfl | rfl | rfl <;> simp only [e9aP, v3, ob3] <;> simp <;>
          unfold term <;> rw [ite_pos (by grind)] <;> simp)
    rw [this, sumN_three]; congr 1; simp [sumN, e9aP, v3]; grind
  · have := dualBound_of_all (P := e9bP) (y := e9bY) (fun _ => 0) (fun _ => -1 * 7)
      (fun i => by simp only [e9bP]; rw [term_formula]; congr 1; grind)
      (fun j => by
        rw [fin1 j, e9b_d]; unfold term; rw [ite_neg (by grind), ite_pos (by grind)]; rfl)
    rw [this, sumN_three, sumN_one]; congr 1; simp only [e9bP]; grind

/-- E10 data: `c = (10^16)`, three rows `0 ≤ 1·x0 ≤ 0`, a free column. -/
def e10P : LP 3 1 :=
  { c := fun _ => 10000000000000000, c0 := 0, A := fun _ _ => 1,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun _ => some 0, ru := fun _ => some 0 }

def e10Y : Fin 3 → Rat := v3 (-1) (-1) 10000000000000002

theorem e10_d : d e10P e10Y 0 = 0 := by
  unfold d; rw [sumN_three]; simp [e10P, e10Y, v3]; grind

/-- E10. `e10_parts_cancel`. -/
theorem e10_parts_cancel : d e10P e10Y 0 = 0 ∧ dualBound e10P e10Y = some 0 := by
  refine ⟨e10_d, ?_⟩
  have := dualBound_of_all (P := e10P) (y := e10Y) (fun _ => 0) (fun _ => 0)
    (fun i => by simp only [e10P]; rw [term_formula]; congr 1; grind)
    (fun j => by
      rw [fin1 j, e10_d]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
  rw [this, sumN_three, sumN_one]; congr 1; simp only [e10P]; grind

/-- E11 data: `t` (the double nearest 0.7), `k` (the double `0.1 * 0.7` evaluates to), `w`. -/
def t7 : Rat := 3152519739159347 / 4503599627370496
def k7 : Rat := 5044031582654955 / 72057594037927936
def w7 : Rat := 3458764513820541 / 5192296858534827628530496329220096

/-- E11 data: `c = (k, 1)`, row `0 ≤ a·x0 + 0·x1 ≤ 10`, `0 ≤ x0 ≤ a`, `w ≤ x1 ≤ 1`. -/
def e11P : LP 1 2 :=
  { c := v2 k7 1, c0 := 0, A := fun _ => v2 a1 0,
    xl := ob2 (some 0) (some w7), xu := ob2 (some a1) (some 1),
    rl := fun _ => some 0, ru := fun _ => some 10 }

theorem e11_d0 :
    d e11P (yc t7) 0 = -1080863910568919 / 162259276829213363391578010288128 := by
  unfold d; rw [sumN_one]; simp only [e11P, yc, v2]; simp; unfold k7 a1 t7; grind

theorem e11_d1 : d e11P (yc t7) 1 = 1 := by
  unfold d; rw [sumN_one]; simp [e11P, yc, v2] <;> grind

/-- E11. `e11_low_part_product`. -/
theorem e11_low_part_product :
    d e11P (yc t7) 0 = -1080863910568919 / 162259276829213363391578010288128 ∧
    d e11P (yc t7) 0 < 0 ∧ d e11P (yc t7) 1 = 1 ∧
    dualBound e11P (yc t7) =
      some (9007199254741 / 5846006549323611672814739330865132078623730171904) := by
  have hneg : (-1080863910568919 / 162259276829213363391578010288128 : Rat) < 0 := by grind
  refine ⟨e11_d0, by rw [e11_d0]; exact hneg, e11_d1, ?_⟩
  have := dualBound_of_all (P := e11P) (y := yc t7) (fun _ => t7 * 0)
    (v2 (-1080863910568919 / 162259276829213363391578010288128 * a1) (1 * w7))
    (fun i => by
      simp only [e11P, yc]; unfold term; rw [ite_pos (by unfold t7; grind)])
    (fun j => by
      rcases fin2 j with rfl | rfl
      · rw [e11_d0]; unfold term; rw [ite_neg (by grind), ite_pos hneg]; simp [e11P, ob2, v2]
      · rw [e11_d1]; unfold term; rw [ite_pos (by grind)]; simp [e11P, ob2, v2])
  rw [this, sumN_one, sumN_two]; congr 1; simp only [e11P, v2]; simp; unfold a1 w7; grind

/-! ## F. Reduced costs known to within a slack

`|q| ≤ S` is written throughout as the two inequalities `−S ≤ q` and `q ≤ S` (no `qabs`). -/

/-- F. `sign_of_slack`. -/
theorem sign_of_slack (e ρ S : Rat) (h1 : -S ≤ ρ) (h2 : ρ ≤ S) :
    (S < e → 0 < e + ρ) ∧ (e < -S → e + ρ < 0) := by
  constructor <;> intro h <;> grind

/-- `a·b ≤ S·W` when `−S ≤ a ≤ S` and `−W ≤ b ≤ W`. -/
theorem mul_le_slack {a b S W : Rat} (ha1 : -S ≤ a) (ha2 : a ≤ S) (hb1 : -W ≤ b)
    (hb2 : b ≤ W) : a * b ≤ S * W := by
  by_cases ha : 0 ≤ a
  · have p1 := Rat.mul_nonneg ha (show 0 ≤ W - b by grind)
    have p2 := Rat.mul_nonneg (show 0 ≤ S - a by grind) (show 0 ≤ W by grind)
    grind
  · have p1 := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ W + b by grind)
    have p2 := Rat.mul_nonneg (show 0 ≤ S + a by grind) (show 0 ≤ W by grind)
    grind

/-- F. `term_slack_le`: one term, with the multiplier `e` known to within `S` of the true
`dv`, and one of the three cases (i) certain positive sign, (ii) certain negative sign,
(iii) both bounds present; all bounds used lie in `[−W, W]`. -/
theorem term_slack_le {dv e S s W v : Rat} {lo hi : Option Rat}
    (hS1 : -S ≤ e - dv) (hS2 : e - dv ≤ S) (_hW : 0 ≤ W)
    (hlo : ∀ l, lo = some l → l ≤ s) (hhi : ∀ u, hi = some u → s ≤ u)
    (h : term e lo hi = some v)
    (hc : (S < e ∧ ∀ l, lo = some l → -W ≤ l ∧ l ≤ W) ∨
          (e < -S ∧ ∀ u, hi = some u → -W ≤ u ∧ u ≤ W) ∨
          (∃ l u, lo = some l ∧ hi = some u ∧ -W ≤ l ∧ l ≤ W ∧ -W ≤ u ∧ u ≤ W)) :
    v ≤ dv * s + S * W := by
  rcases hc with ⟨he, hb⟩ | ⟨he, hb⟩ | ⟨l, u, hl, hu, h1, h2, h3, h4⟩
  · have hpos : 0 < e := by grind
    have hdv : 0 < dv := by grind
    unfold term at h
    rw [ite_pos hpos] at h
    cases hl : lo with
    | none => rw [hl] at h; cases h
    | some l =>
      rw [hl] at h
      have hv : e * l = v := Option.some.inj h
      obtain ⟨b1, b2⟩ := hb l hl
      have m1 := mul_le_slack hS1 hS2 b1 b2
      have m2 := Rat.mul_le_mul_of_nonneg_left (hlo l hl) (show 0 ≤ dv by grind)
      have hsplit : e * l = dv * l + (e - dv) * l := by grind
      grind
  · have hneg : e < 0 := by grind
    have hnp : ¬ 0 < e := by grind
    have hdv : dv < 0 := by grind
    unfold term at h
    rw [ite_neg hnp, ite_pos hneg] at h
    cases hu : hi with
    | none => rw [hu] at h; cases h
    | some u =>
      rw [hu] at h
      have hv : e * u = v := Option.some.inj h
      obtain ⟨b1, b2⟩ := hb u hu
      have m1 := mul_le_slack hS1 hS2 b1 b2
      have m2 := Rat.mul_le_mul_of_nonneg_left (hhi u hu) (show 0 ≤ -dv by grind)
      have hsplit : e * u = dv * u + (e - dv) * u := by grind
      grind
  · have hv := term_le h hlo hhi
    have s1 := hlo l hl
    have s2 := hhi u hu
    have m1 := mul_le_slack hS1 hS2 (show -W ≤ s by grind) (show s ≤ W by grind)
    have hsplit : e * s = dv * s + (e - dv) * s := by grind
    grind

/-- F. `boundWith_slack_le`: with every column's multiplier known to within `S j` and one of
the cases (i)/(ii)/(iii) per column, the bound exceeds the objective of any feasible point
by at most `Σ_j S_j·W_j`, a number that does not depend on the point. -/
theorem boundWith_slack_le {P : LP m n} {y : Fin m → Rat} {e S W : Fin n → Rat} {b : Rat}
    {x : Fin n → Rat}
    (hS1 : ∀ j, -S j ≤ e j - d P y j) (hS2 : ∀ j, e j - d P y j ≤ S j) (hW : ∀ j, 0 ≤ W j)
    (hc : ∀ j, (S j < e j ∧ ∀ l, P.xl j = some l → -W j ≤ l ∧ l ≤ W j) ∨
          (e j < -S j ∧ ∀ u, P.xu j = some u → -W j ≤ u ∧ u ≤ W j) ∨
          (∃ l u, P.xl j = some l ∧ P.xu j = some u ∧
            -W j ≤ l ∧ l ≤ W j ∧ -W j ≤ u ∧ u ≤ W j))
    (h : boundWith P y e = some b) (hx : Feasible P x) :
    b ≤ dot P.c x + P.c0 + sumN n (fun j => S j * W j) := by
  obtain ⟨gr, gc, hgr, hgc, hb⟩ := boundWith_some h
  have hr : ∀ i, gr i ≤ y i * dot (P.A i) x := fun i =>
    term_le (hgr i) (hx.2 i).1 (hx.2 i).2
  have hcj : ∀ j, gc j ≤ d P y j * x j + S j * W j := fun j =>
    term_slack_le (hS1 j) (hS2 j) (hW j) (hx.1 j).1 (hx.1 j).2 (hgc j) (hc j)
  have s1 := sumN_le m _ _ hr
  have s2 := sumN_le n _ _ hcj
  have split : sumN n (fun j => d P y j * x j + S j * W j) =
      sumN n (fun j => d P y j * x j) + sumN n (fun j => S j * W j) :=
    sumN_add n (fun j => d P y j * x j) (fun j => S j * W j)
  have gap := gap_identity P y x
  grind

def v4 (a b c e : Rat) : Fin 4 → Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else if j.val = 2 then c else e

def ob4 (a b c e : Option Rat) : Fin 4 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else if j.val = 2 then c else e

theorem fin4 : ∀ j : Fin 4, j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 := by decide

theorem sumN_four (f : Fin 4 → Rat) : sumN 4 f = f 0 + f 1 + f 2 + f 3 := by
  simp [sumN]; grind

theorem v2_0 (a b : Rat) : v2 a b 0 = a := rfl
theorem v2_1 (a b : Rat) : v2 a b 1 = b := rfl
theorem ob2_0 (a b : Option Rat) : ob2 a b 0 = a := rfl
theorem ob2_1 (a b : Option Rat) : ob2 a b 1 = b := rfl
theorem v4_0 (a b c e : Rat) : v4 a b c e 0 = a := rfl
theorem v4_1 (a b c e : Rat) : v4 a b c e 1 = b := rfl
theorem v4_2 (a b c e : Rat) : v4 a b c e 2 = c := rfl
theorem v4_3 (a b c e : Rat) : v4 a b c e 3 = e := rfl
theorem ob4_0 (a b c e : Option Rat) : ob4 a b c e 0 = a := rfl
theorem ob4_1 (a b c e : Option Rat) : ob4 a b c e 1 = b := rfl
theorem ob4_2 (a b c e : Option Rat) : ob4 a b c e 2 = c := rfl
theorem ob4_3 (a b c e : Option Rat) : ob4 a b c e 3 = e := rfl

def p53 : Rat := 9007199254740992
def p62 : Rat := 4611686018427387904
def p115 : Rat := 41538374868278621028243970633760768

theorem p53_pos : (0 : Rat) < p53 := by unfold p53; grind
theorem p62_pos : (0 : Rat) < p62 := by unfold p62; grind
theorem p115_pos : (0 : Rat) < p115 := by unfold p115; grind
theorem p53_p62 : p53 * p62 = p115 := by unfold p53 p62 p115; grind
theorem p62_div_p60 : 1 / bigB * p62 = 4 := by rw [bigB_eq]; unfold p62; grind

/-- The review's family of problems.  `s = 1` is the problem of `uncertain_zero_unsound`
(`c = (p53, −p115)`, rows `(−1, 0)`, `(1/p60, 0)`, `(1, 0)`, `(1, 0)`); `s = −1` is its
mirror (column 0 reversed).  Row lower bounds `(−p62, 4, p62, p62)`, no row upper bounds;
column 1 fixed at `1`; column 0 has the bounds `lo0`, `hi0`.  The literal data of each instance
is checked by the `…_data` lemmas below. -/
def uzGen (s : Rat) (lo0 hi0 : Option Rat) : LP 4 2 :=
  { c := v2 (s * p53) (-p115), c0 := 0,
    A := fun i => v2 (s * v4 (-1) (1 / bigB) 1 1 i) 0,
    xl := ob2 lo0 (some 1), xu := ob2 hi0 (some 1),
    rl := ob4 (some (-p62)) (some 4) (some p62) (some p62),
    ru := fun _ => none }

/-- `y = (1, 1, 1, p53)`. -/
def uzY : Fin 4 → Rat := v4 1 1 1 p53

theorem uzG_d0 (s : Rat) (lo0 hi0 : Option Rat) :
    d (uzGen s lo0 hi0) uzY 0 = -(s * (1 / bigB)) := by
  unfold d; rw [sumN_four]; simp only [uzGen, uzY, v2_0, v4_0, v4_1, v4_2, v4_3]; grind

theorem uzG_d1 (s : Rat) (lo0 hi0 : Option Rat) : d (uzGen s lo0 hi0) uzY 1 = -p115 := by
  unfold d; rw [sumN_four]; simp only [uzGen, uzY, v2_1, v4_0, v4_1, v4_2, v4_3]; grind

theorem uzG_rowdot (s : Rat) (lo0 hi0 : Option Rat) (i : Fin 4) (x : Fin 2 → Rat) :
    dot ((uzGen s lo0 hi0).A i) x = s * v4 (-1) (1 / bigB) 1 1 i * x 0 := by
  unfold dot; rw [sumN_two]; simp only [uzGen, v2_0, v2_1]; grind

/-- The row terms at `y`: `(−p62, 4, p62, p53·p62)`. -/
theorem uzG_rowterm (s : Rat) (lo0 hi0 : Option Rat) (i : Fin 4) :
    term (uzY i) ((uzGen s lo0 hi0).rl i) ((uzGen s lo0 hi0).ru i) =
      some (v4 (1 * -p62) (1 * 4) (1 * p62) (p53 * p62) i) := by
  have hp := p53_pos
  simp only [uzGen, uzY]
  rcases fin4 i with rfl | rfl | rfl | rfl <;>
    simp only [v4_0, v4_1, v4_2, v4_3, ob4_0, ob4_1, ob4_2, ob4_3] <;>
    unfold term <;> rw [ite_pos (by grind)]

theorem uzG_rowsum : sumN 4 (v4 (1 * -p62) (1 * 4) (1 * p62) (p53 * p62)) = 4 + p115 := by
  rw [sumN_four]; simp only [v4_0, v4_1, v4_2, v4_3]; have := p53_p62; grind

/-- Every feasible point has `s·x0 = p62`, `x1 = 1` and objective `0`. -/
theorem uzG_obj_all (s : Rat) (lo0 hi0 : Option Rat) (x : Fin 2 → Rat)
    (hx : Feasible (uzGen s lo0 hi0) x) :
    dot (uzGen s lo0 hi0).c x + (uzGen s lo0 hi0).c0 = 0 ∧ s * x 0 = p62 ∧ x 1 = 1 := by
  have r0 := (hx.2 0).1 (-p62) rfl
  have r2 := (hx.2 2).1 p62 rfl
  rw [uzG_rowdot, v4_0] at r0
  rw [uzG_rowdot, v4_2] at r2
  have c1 := (hx.1 1).1 1 rfl
  have c2 := (hx.1 1).2 1 rfl
  have hsx : s * x 0 = p62 := by grind
  have hx1 : x 1 = 1 := by grind
  have e : p53 * (s * x 0) = p53 * p62 := by rw [hsx]
  have hprod := p53_p62
  refine ⟨?_, hsx, hx1⟩
  simp only [uzGen]; unfold dot; rw [sumN_two]; simp only [v2_0, v2_1]; rw [hx1]; grind

/-- The point `(x0, 1)` with `s·x0 = p62` is feasible when `x0` is within `lo0`, `hi0`. -/
theorem uzG_feas (s : Rat) (lo0 hi0 : Option Rat) (x0 : Rat) (hsx : s * x0 = p62)
    (hlo : ∀ l, lo0 = some l → l ≤ x0) (hhi : ∀ u, hi0 = some u → x0 ≤ u) :
    Feasible (uzGen s lo0 hi0) (v2 x0 1) := by
  have e0 : s * -1 * x0 = -p62 := by grind
  have e1 : s * (1 / bigB) * x0 = 4 := by
    have : s * (1 / bigB) * x0 = 1 / bigB * (s * x0) := by grind
    rw [this, hsx, p62_div_p60]
  have e2 : s * 1 * x0 = p62 := by grind
  refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
  · rcases fin2 j with rfl | rfl
    · exact hlo l hl
    · simp only [uzGen, ob2_1, v2_1, Option.some.injEq] at hl ⊢; grind
  · rcases fin2 j with rfl | rfl
    · exact hhi u hu
    · simp only [uzGen, ob2_1, v2_1, Option.some.injEq] at hu ⊢; grind
  · rw [uzG_rowdot, v2_0]
    rcases fin4 i with rfl | rfl | rfl | rfl <;>
      simp only [uzGen, ob4_0, ob4_1, ob4_2, ob4_3, v4_0, v4_1, v4_2, v4_3,
        Option.some.injEq] at hl ⊢ <;> grind
  · simp [uzGen] at hu

/-- With the reduced cost of column 0 read as zero, the bound is `4`, whatever the column-0
bounds and the sign `s`. -/
theorem uzG_bw (s : Rat) (lo0 hi0 : Option Rat) :
    boundWith (uzGen s lo0 hi0) uzY (v2 0 (-p115)) = some 4 := by
  have hp := p115_pos
  have := boundWith_of_all (P := uzGen s lo0 hi0) (y := uzY) (e := v2 0 (-p115))
    (v4 (1 * -p62) (1 * 4) (1 * p62) (p53 * p62)) (v2 0 (-p115 * 1))
    (uzG_rowterm s lo0 hi0)
    (fun j => by
      rcases fin2 j with rfl | rfl
      · simp only [v2_0]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)]
      · simp only [v2_1, uzGen, ob2_1]; unfold term
        rw [ite_neg (by grind), ite_pos (by grind)])
  rw [this, uzG_rowsum, sumN_two]
  simp only [uzGen, v2_0, v2_1]
  congr 1; grind

/-- `uzP`, the problem of `uncertain_zero_unsound`: column 0 free. -/
def uzP : LP 4 2 := uzGen 1 none none

/-- The literal data of `uzP`: `c = (p53, −p115)`, rows `(−1, 0)`, `(1/p60, 0)`, `(1, 0)`,
`(1, 0)`, column 0 free. -/
theorem uzP_data :
    uzP.c = v2 p53 (-p115) ∧
    (∀ i, uzP.A i = v2 (v4 (-1) (1 / bigB) 1 1 i) 0) ∧
    uzP.xl = ob2 none (some 1) ∧ uzP.xu = ob2 none (some 1) := by
  refine ⟨?_, fun i => ?_, rfl, rfl⟩
  · funext j; rcases fin2 j with rfl | rfl <;> simp only [uzP, uzGen, v2_0, v2_1] <;> grind
  · simp only [uzP, uzGen]; congr 1; grind

/-- F. `uncertain_zero_unsound`: the hypothesis of `boundWith_slack_le` cannot be dropped. -/
theorem uncertain_zero_unsound :
    d uzP uzY 0 = -1 / bigB ∧ d uzP uzY 0 < 0 ∧ d uzP uzY 1 = -p115 ∧
    dualBound uzP uzY = none ∧
    Feasible uzP (v2 p62 1) ∧ dot uzP.c (v2 p62 1) + uzP.c0 = 0 ∧
    (∀ x, Feasible uzP x → dot uzP.c x + uzP.c0 = 0) ∧
    boundWith uzP uzY (v2 0 (-p115)) = some 4 ∧ (0 : Rat) < 4 := by
  have hd0 : d uzP uzY 0 = -1 / bigB := by unfold uzP; rw [uzG_d0]; grind
  have hneg : d uzP uzY 0 < 0 := by rw [hd0, bigB_eq]; grind
  have hfeas : Feasible uzP (v2 p62 1) :=
    uzG_feas 1 none none p62 (by grind) (fun l h => by cases h) (fun u h => by cases h)
  have hall : ∀ x, Feasible uzP x → dot uzP.c x + uzP.c0 = 0 :=
    fun x hx => (uzG_obj_all 1 none none x hx).1
  refine ⟨hd0, hneg, uzG_d1 1 none none, ?_, hfeas, hall _ hfeas, hall, uzG_bw 1 none none,
    by grind⟩
  rw [dualBound_none_iff]
  exact Or.inr ⟨0, Or.inr ⟨hneg, rfl⟩⟩

/-- F (addendum). `second_order_excess`: column 0 has both bounds `−p62 ≤ x0 ≤ p62`. -/
theorem second_order_excess :
    dualBound (uzGen 1 (some (-p62)) (some p62)) uzY = some 0 ∧
    Feasible (uzGen 1 (some (-p62)) (some p62)) (v2 p62 1) ∧
    dot (uzGen 1 (some (-p62)) (some p62)).c (v2 p62 1) +
      (uzGen 1 (some (-p62)) (some p62)).c0 = 0 ∧
    (∀ x, Feasible (uzGen 1 (some (-p62)) (some p62)) x →
      dot (uzGen 1 (some (-p62)) (some p62)).c x + (uzGen 1 (some (-p62)) (some p62)).c0 = 0) ∧
    boundWith (uzGen 1 (some (-p62)) (some p62)) uzY (v2 0 (-p115)) = some 4 ∧
    (0 : Rat) < 4 := by
  have hp := p62_pos
  have hp115 := p115_pos
  have hdiv := p62_div_p60
  have hneg : -(1 * (1 / bigB)) < 0 := by rw [bigB_eq]; grind
  have hdb : dualBound (uzGen 1 (some (-p62)) (some p62)) uzY = some 0 := by
    have := dualBound_of_all (P := uzGen 1 (some (-p62)) (some p62)) (y := uzY)
      (v4 (1 * -p62) (1 * 4) (1 * p62) (p53 * p62))
      (v2 (-(1 * (1 / bigB)) * p62) (-p115 * 1))
      (uzG_rowterm 1 _ _)
      (fun j => by
        rcases fin2 j with rfl | rfl
        · rw [uzG_d0]; simp only [uzGen, ob2_0, v2_0]; unfold term
          rw [ite_neg (by grind), ite_pos hneg]
        · rw [uzG_d1]; simp only [uzGen, ob2_1, v2_1]; unfold term
          rw [ite_neg (by grind), ite_pos (by grind)])
    rw [this, uzG_rowsum, sumN_two]
    simp only [uzGen, v2_0, v2_1]
    congr 1; grind
  have hfeas : Feasible (uzGen 1 (some (-p62)) (some p62)) (v2 p62 1) :=
    uzG_feas 1 _ _ p62 (by grind)
      (fun l h => by simp only [Option.some.injEq] at h; subst h; grind)
      (fun u h => by simp only [Option.some.injEq] at h; subst h; grind)
  have hall := fun x hx => (uzG_obj_all 1 (some (-p62)) (some p62) x hx).1
  exact ⟨hdb, hfeas, hall _ hfeas, hall, uzG_bw 1 _ _, by grind⟩

/-- F (addendum). `uncertain_zero_one_side`: column 0 has only the lower bound `−p62`. -/
theorem uncertain_zero_one_side :
    d (uzGen 1 (some (-p62)) none) uzY 0 = -1 / bigB ∧
    d (uzGen 1 (some (-p62)) none) uzY 0 < 0 ∧
    dualBound (uzGen 1 (some (-p62)) none) uzY = none ∧
    boundWith (uzGen 1 (some (-p62)) none) uzY (v2 0 (-p115)) = some 4 := by
  have hd0 : d (uzGen 1 (some (-p62)) none) uzY 0 = -1 / bigB := by rw [uzG_d0]; grind
  have hneg : d (uzGen 1 (some (-p62)) none) uzY 0 < 0 := by rw [hd0, bigB_eq]; grind
  refine ⟨hd0, hneg, ?_, uzG_bw 1 _ _⟩
  rw [dualBound_none_iff]
  exact Or.inr ⟨0, Or.inr ⟨hneg, rfl⟩⟩

/-- `uzMirror`: the problem of `uncertain_zero_unsound` with column 0 reversed (`x0 ↦ −x0`),
bounds `xl = (none, some 1)`, `xu = (some p62, some 1)`. -/
def uzMirror : LP 4 2 := uzGen (-1) none (some p62)

/-- The literal data of the mirror: `c = (−p53, −p115)`, rows `(1, 0)`, `(−1/p60, 0)`,
`(−1, 0)`, `(−1, 0)`, `xl = (none, some 1)`, `xu = (some p62, some 1)`. -/
theorem uzMirror_data :
    uzMirror.c = v2 (-p53) (-p115) ∧
    (∀ i, uzMirror.A i = v2 (v4 1 (-1 / bigB) (-1) (-1) i) 0) ∧
    uzMirror.xl = ob2 none (some 1) ∧ uzMirror.xu = ob2 (some p62) (some 1) ∧
    uzMirror.rl = ob4 (some (-p62)) (some 4) (some p62) (some p62) ∧
    uzMirror.ru = (fun _ => none) := by
  refine ⟨?_, fun i => ?_, rfl, rfl, rfl, rfl⟩
  · funext j; rcases fin2 j with rfl | rfl <;> simp only [uzMirror, uzGen, v2_0, v2_1] <;> grind
  · simp only [uzMirror, uzGen]; congr 1
    rcases fin4 i with rfl | rfl | rfl | rfl <;> simp only [v4_0, v4_1, v4_2, v4_3] <;> grind

/-- F (addendum). `uncertain_zero_mirror`. -/
theorem uncertain_zero_mirror :
    d uzMirror uzY 0 = 1 / bigB ∧ 0 < d uzMirror uzY 0 ∧ d uzMirror uzY 1 = -p115 ∧
    dualBound uzMirror uzY = none ∧
    Feasible uzMirror (v2 (-p62) 1) ∧ dot uzMirror.c (v2 (-p62) 1) + uzMirror.c0 = 0 ∧
    (∀ x, Feasible uzMirror x → dot uzMirror.c x + uzMirror.c0 = 0) ∧
    boundWith uzMirror uzY (v2 0 (-p115)) = some 4 := by
  have hp := p62_pos
  have hd0 : d uzMirror uzY 0 = 1 / bigB := by unfold uzMirror; rw [uzG_d0]; grind
  have hpos : 0 < d uzMirror uzY 0 := by rw [hd0, bigB_eq]; grind
  have hfeas : Feasible uzMirror (v2 (-p62) 1) :=
    uzG_feas (-1) none (some p62) (-p62) (by grind) (fun l h => by cases h)
      (fun u h => by simp only [Option.some.injEq] at h; subst h; grind)
  have hall : ∀ x, Feasible uzMirror x → dot uzMirror.c x + uzMirror.c0 = 0 :=
    fun x hx => (uzG_obj_all (-1) none (some p62) x hx).1
  refine ⟨hd0, hpos, uzG_d1 (-1) none (some p62), ?_, hfeas, hall _ hfeas, hall,
    uzG_bw (-1) none (some p62)⟩
  rw [dualBound_none_iff]
  exact Or.inr ⟨0, Or.inl ⟨hpos, rfl⟩⟩

/-- `cbsP`: `uzGen 1 (some (−p62)) none` with the cost of column 0 raised to `p53 + 2`, so
`c = (p53 + 2, −p115)`; every other field is that of `uzGen 1 (some (−p62)) none`
(rows `(−1, 0)`, `(1/p60, 0)`, `(1, 0)`, `(1, 0)`, `rl = (−p62, 4, p62, p62)`, no row upper
bounds, `−p62 ≤ x0`, `x1 = 1`). -/
def cbsP : LP 4 2 := { uzGen 1 (some (-p62)) none with c := v2 (p53 + 2) (-p115) }

theorem cbs_d0 : d cbsP uzY 0 = 2 - 1 / bigB := by
  unfold d; rw [sumN_four]
  simp only [cbsP, uzGen, uzY, v2_0, v4_0, v4_1, v4_2, v4_3]; grind

theorem cbs_d1 : d cbsP uzY 1 = -p115 := by
  unfold d; rw [sumN_four]
  simp only [cbsP, uzGen, uzY, v2_1, v4_0, v4_1, v4_2, v4_3]; grind

/-- F (addendum). `certain_beside_slack`. -/
theorem certain_beside_slack :
    d cbsP uzY 0 = 2 - 1 / bigB ∧ 0 < d cbsP uzY 0 ∧ 1 < d cbsP uzY 0 ∧
    d cbsP uzY 1 = -p115 ∧
    dualBound cbsP uzY = some (8 - 2 * p62) ∧
    Feasible cbsP (v2 p62 1) ∧ dot cbsP.c (v2 p62 1) + cbsP.c0 = 2 * p62 ∧
    8 - 2 * p62 ≤ 2 * p62 ∧ (2 * p62 = 9223372036854775808) := by
  have hp := p62_pos
  have hp115 := p115_pos
  have hdiv := p62_div_p60
  have hprod := p53_p62
  have hgt : 1 < 2 - 1 / bigB := by rw [bigB_eq]; grind
  have hdb : dualBound cbsP uzY = some (8 - 2 * p62) := by
    have := dualBound_of_all (P := cbsP) (y := uzY)
      (v4 (1 * -p62) (1 * 4) (1 * p62) (p53 * p62))
      (v2 ((2 - 1 / bigB) * -p62) (-p115 * 1))
      (uzG_rowterm 1 (some (-p62)) none)
      (fun j => by
        rcases fin2 j with rfl | rfl
        · rw [cbs_d0]; simp only [cbsP, uzGen, ob2_0, v2_0]; unfold term
          rw [ite_pos (by grind)]
        · rw [cbs_d1]; simp only [cbsP, uzGen, ob2_1, v2_1]; unfold term
          rw [ite_neg (by grind), ite_pos (by grind)])
    rw [this, uzG_rowsum, sumN_two]
    simp only [cbsP, uzGen, v2_0, v2_1]
    congr 1; grind
  have hfeas : Feasible cbsP (v2 p62 1) :=
    uzG_feas 1 (some (-p62)) none p62 (by grind)
      (fun l h => by simp only [Option.some.injEq] at h; subst h; grind)
      (fun u h => by cases h)
  have hobj : dot cbsP.c (v2 p62 1) + cbsP.c0 = 2 * p62 := by
    simp only [cbsP, uzGen]; rw [dot_v2]; grind
  refine ⟨cbs_d0, by rw [cbs_d0]; grind, by rw [cbs_d0]; exact hgt, cbs_d1, hdb, hfeas, hobj,
    by unfold p62; grind, by unfold p62; grind⟩

def q112 : Rat := 5192296858534827628530496329220096
def q114 : Rat := 20769187434139310514121985316880384

/-- E13 data: the eleven row coefficients, by cases on the index:
`(−1, 1/p60, 1/q114 ×5, 2·p53, 1, −p53, −(1/p60 + 1/q112))`. -/
def e13a (i : Fin 11) : Rat :=
  match i.val with
  | 0 => -1
  | 1 => 1 / bigB
  | 2 => 1 / q114
  | 3 => 1 / q114
  | 4 => 1 / q114
  | 5 => 1 / q114
  | 6 => 1 / q114
  | 7 => 2 * p53
  | 8 => 1
  | 9 => -p53
  | _ => -(1 / bigB + 1 / q112)

/-- `sumN 11` unfolded into its eleven terms. -/
theorem sumN_eleven (f : Fin 11 → Rat) :
    sumN 11 f = f 0 + f 1 + f 2 + f 3 + f 4 + f 5 + f 6 + f 7 + f 8 + f 9 + f 10 := by
  simp [sumN]; grind

/-- E13 data: `c = (p53)`, eleven rows `0 ≤ a_i·x0 ≤ 0`, `0 ≤ x0` (no upper bound). -/
def e13P : LP 11 1 :=
  { c := fun _ => p53, c0 := 0, A := fun i _ => e13a i,
    xl := fun _ => some 0, xu := fun _ => none,
    rl := fun _ => some 0, ru := fun _ => some 0 }

def e13Y : Fin 11 → Rat := fun _ => 1

theorem e13_d : d e13P e13Y 0 = -1 / q114 := by
  unfold d; rw [sumN_eleven]; simp only [e13P, e13Y, e13a]
  have h : (4 : Rat) / q114 = 1 / q112 := by unfold q114 q112; grind
  grind

/-- E13. `e13_many_small_terms`. -/
theorem e13_many_small_terms :
    d e13P e13Y 0 = -1 / q114 ∧ d e13P e13Y 0 < 0 ∧
    dualBound e13P e13Y = none ∧
    boundWith e13P e13Y (fun _ => 1 / bigB + 1 / q112) = some 0 := by
  have hneg : d e13P e13Y 0 < 0 := by rw [e13_d]; unfold q114; grind
  refine ⟨e13_d, hneg, ?_, ?_⟩
  · rw [dualBound_none_iff]
    exact Or.inr ⟨0, Or.inr ⟨hneg, rfl⟩⟩
  · have hpos : (0 : Rat) < 1 / bigB + 1 / q112 := by rw [bigB_eq]; unfold q112; grind
    have := boundWith_of_all (P := e13P) (y := e13Y) (e := fun _ => 1 / bigB + 1 / q112)
      (fun _ => 0) (fun _ => (1 / bigB + 1 / q112) * 0)
      (fun i => by simp only [e13P]; rw [term_formula]; congr 1; grind)
      (fun j => by simp only [e13P]; unfold term; rw [ite_pos hpos])
    rw [this, sumN_zero, sumN_one]; simp only [e13P]; congr 1; grind

/-! ## Round 6: seven more exact examples -/

/-- A row term with both row bounds `0` is `0`, whatever the multiplier. -/
theorem term_zero_bounds (t : Rat) : term t (some 0) (some 0) = some 0 := by
  rw [term_formula]; congr 1; grind

/-- R6.1 data: the problem of `uncertain_zero_unsound` with its first two rows exchanged:
`c = (p53, −p115)`, rows `(1/p60, 0)`, `(−1, 0)`, `(1, 0)`, `(1, 0)`,
`rl = (4, −p62, p62, p62)`, no row upper bounds, column 0 free, column 1 fixed at `1`. -/
def uzxP : LP 4 2 :=
  { c := v2 p53 (-p115), c0 := 0,
    A := fun i => v2 (v4 (1 / bigB) (-1) 1 1 i) 0,
    xl := ob2 none (some 1), xu := ob2 none (some 1),
    rl := ob4 (some 4) (some (-p62)) (some p62) (some p62),
    ru := fun _ => none }

/-- R6.1. `uz_rows_exchanged`. -/
theorem uz_rows_exchanged :
    d uzxP uzY 0 = -1 / bigB ∧ d uzxP uzY 0 < 0 ∧ dualBound uzxP uzY = none := by
  have hd0 : d uzxP uzY 0 = -1 / bigB := by
    unfold d; rw [sumN_four]; simp only [uzxP, uzY, v2_0, v4_0, v4_1, v4_2, v4_3]; grind
  have hneg : d uzxP uzY 0 < 0 := by rw [hd0, bigB_eq]; grind
  refine ⟨hd0, hneg, ?_⟩
  rw [dualBound_none_iff]
  exact Or.inr ⟨0, Or.inr ⟨hneg, rfl⟩⟩

/-- R6.2 data: `c = (c1)`, rows `a_i·x0` with `a = (−p53, a1, 5)`, all row bounds `0`,
column free. -/
def e14P : LP 3 1 :=
  { c := fun _ => c1, c0 := 0, A := fun i _ => v3 (-p53) a1 5 i,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun _ => some 0, ru := fun _ => some 0 }

def e14Y : Fin 3 → Rat := v3 5 3 p53

/-- R6.2. `e14_product_error_lost`. -/
theorem e14_product_error_lost :
    d e14P e14Y 0 = 1 / 36028797018963968 ∧ 0 < d e14P e14Y 0 ∧
    dualBound e14P e14Y = none := by
  have hd0 : d e14P e14Y 0 = 1 / 36028797018963968 := by
    have hs := c1_sub
    unfold d; rw [sumN_three]; simp only [e14P, e14Y]; simp [v3]; grind
  have hpos : 0 < d e14P e14Y 0 := by rw [hd0]; grind
  refine ⟨hd0, hpos, ?_⟩
  rw [dualBound_none_iff]
  exact Or.inr ⟨0, Or.inl ⟨hpos, rfl⟩⟩

/-- R6.3 data: the seven row coefficients `(−1, 1/p60, 1/p60, 2·p53, 1, −p53, −(3/2)/p60)`,
by cases on the index. -/
def e15a (i : Fin 7) : Rat :=
  match i.val with
  | 0 => -1
  | 1 => 1 / bigB
  | 2 => 1 / bigB
  | 3 => 2 * p53
  | 4 => 1
  | 5 => -p53
  | _ => -((3 / 2) / bigB)

theorem sumN_seven (f : Fin 7 → Rat) :
    sumN 7 f = f 0 + f 1 + f 2 + f 3 + f 4 + f 5 + f 6 := by
  simp [sumN]; grind

/-- R6.3 data: `c = (p53)`, seven rows `0 ≤ a_i·x0 ≤ 0`, `0 ≤ x0` (no upper bound). -/
def e15P : LP 7 1 :=
  { c := fun _ => p53, c0 := 0, A := fun i _ => e15a i,
    xl := fun _ => some 0, xu := fun _ => none,
    rl := fun _ => some 0, ru := fun _ => some 0 }

def e15Y : Fin 7 → Rat := fun _ => 1

/-- R6.3. `e15_two_losses`. -/
theorem e15_two_losses :
    d e15P e15Y 0 = -(1 / 2) / bigB ∧ d e15P e15Y 0 = -1 / (2 * bigB) ∧
    d e15P e15Y 0 < 0 ∧ dualBound e15P e15Y = none := by
  have hd0 : d e15P e15Y 0 = -(1 / 2) / bigB := by
    unfold d; rw [sumN_seven]; simp only [e15P, e15Y, e15a]; grind
  have hd0' : d e15P e15Y 0 = -1 / (2 * bigB) := by rw [hd0, bigB_eq]; grind
  have hneg : d e15P e15Y 0 < 0 := by rw [hd0, bigB_eq]; grind
  refine ⟨hd0, hd0', hneg, ?_⟩
  rw [dualBound_none_iff]
  exact Or.inr ⟨0, Or.inr ⟨hneg, rfl⟩⟩

/-- R6.4 data: one free column, one row `a·x0` with both row bounds `0`, cost `cv`. -/
def e16P (cv a : Rat) : LP 1 1 :=
  { c := fun _ => cv, c0 := 0, A := fun _ _ => a,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun _ => some 0, ru := fun _ => some 0 }

theorem e16_zero (cv a k : Rat) (hd : d (e16P cv a) (yc k) 0 = 0) :
    dualBound (e16P cv a) (yc k) = some 0 := by
  have := dualBound_of_all (P := e16P cv a) (y := yc k) (fun _ => 0) (fun _ => 0)
    (fun i => by simp only [e16P]; exact term_zero_bounds _)
    (fun j => by
      rw [fin1 j, hd]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
  rw [this, sumN_one]; simp only [e16P]; congr 1; grind

/-- R6.4. `e16_exact_products`: (a) `c = 1/2`, `a = 1/2`, `y = 1`; (b) for every `h`,
`c = h·h`, `a = h`, `y = h`. -/
theorem e16_exact_products :
    (d (e16P (1 / 2) (1 / 2)) (yc 1) 0 = 0 ∧ dualBound (e16P (1 / 2) (1 / 2)) (yc 1) = some 0) ∧
    (∀ h : Rat, d (e16P (h * h) h) (yc h) 0 = 0 ∧ dualBound (e16P (h * h) h) (yc h) = some 0) := by
  have ha : d (e16P (1 / 2) (1 / 2)) (yc 1) 0 = 0 := by
    unfold d; rw [sumN_one]; simp only [e16P, yc]; grind
  refine ⟨⟨ha, e16_zero _ _ _ ha⟩, fun h => ?_⟩
  have hb : d (e16P (h * h) h) (yc h) 0 = 0 := by
    unfold d; rw [sumN_one]; simp only [e16P, yc]; grind
  exact ⟨hb, e16_zero _ _ _ hb⟩

/-- R6.5 data: one free column, rows `a_i·x0` with `a = (a, b, −a, −b)`, all row bounds `0`,
`c = (0)`, `c0 = c0v`. -/
def e17P (a b c0v : Rat) : LP 4 1 :=
  { c := fun _ => 0, c0 := c0v, A := fun i _ => v4 a b (-a) (-b) i,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun _ => some 0, ru := fun _ => some 0 }

/-- R6.5. `e17_cancelling_pairs`, for all `a b s t c0v`, with `y = (s, t, s, t)`. -/
theorem e17_cancelling_pairs (a b s t c0v : Rat) :
    d (e17P a b c0v) (v4 s t s t) 0 = 0 ∧ dualBound (e17P a b c0v) (v4 s t s t) = some c0v := by
  have hd : d (e17P a b c0v) (v4 s t s t) 0 = 0 := by
    unfold d; rw [sumN_four]; simp only [e17P, v4_0, v4_1, v4_2, v4_3]; grind
  refine ⟨hd, ?_⟩
  have := dualBound_of_all (P := e17P a b c0v) (y := v4 s t s t) (fun _ => 0) (fun _ => 0)
    (fun i => by simp only [e17P]; exact term_zero_bounds _)
    (fun j => by
      rw [fin1 j, hd]; unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
  rw [this, sumN_one, sumN_four]; simp only [e17P]; congr 1; grind

/-- R6.6. `refused_one_bound`: `uzGen 1 none (some p62)` (upper bound `p62` only on
column 0). -/
theorem refused_one_bound :
    d (uzGen 1 none (some p62)) uzY 0 = -1 / bigB ∧ d (uzGen 1 none (some p62)) uzY 0 < 0 ∧
    dualBound (uzGen 1 none (some p62)) uzY = some 0 ∧
    Feasible (uzGen 1 none (some p62)) (v2 p62 1) ∧
    dot (uzGen 1 none (some p62)).c (v2 p62 1) + (uzGen 1 none (some p62)).c0 = 0 ∧
    (∀ x, Feasible (uzGen 1 none (some p62)) x →
      dot (uzGen 1 none (some p62)).c x + (uzGen 1 none (some p62)).c0 = 0) := by
  have hp := p62_pos
  have hp115 := p115_pos
  have hdiv := p62_div_p60
  have hd0 : d (uzGen 1 none (some p62)) uzY 0 = -1 / bigB := by rw [uzG_d0]; grind
  have hneg' : -(1 * (1 / bigB)) < 0 := by rw [bigB_eq]; grind
  have hneg : d (uzGen 1 none (some p62)) uzY 0 < 0 := by rw [hd0, bigB_eq]; grind
  have hdb : dualBound (uzGen 1 none (some p62)) uzY = some 0 := by
    have := dualBound_of_all (P := uzGen 1 none (some p62)) (y := uzY)
      (v4 (1 * -p62) (1 * 4) (1 * p62) (p53 * p62))
      (v2 (-(1 * (1 / bigB)) * p62) (-p115 * 1))
      (uzG_rowterm 1 _ _)
      (fun j => by
        rcases fin2 j with rfl | rfl
        · rw [uzG_d0]; simp only [uzGen, ob2_0, v2_0]; unfold term
          rw [ite_neg (by grind), ite_pos hneg']
        · rw [uzG_d1]; simp only [uzGen, ob2_1, v2_1]; unfold term
          rw [ite_neg (by grind), ite_pos (by grind)])
    rw [this, uzG_rowsum, sumN_two]
    simp only [uzGen, v2_0, v2_1]
    congr 1; grind
  have hfeas : Feasible (uzGen 1 none (some p62)) (v2 p62 1) :=
    uzG_feas 1 none (some p62) p62 (by grind) (fun l h => by cases h)
      (fun u h => by simp only [Option.some.injEq] at h; subst h; grind)
  have hall := fun x hx => (uzG_obj_all 1 none (some p62) x hx).1
  exact ⟨hd0, hneg, hdb, hfeas, hall _ hfeas, hall⟩

/-- R6.7 data: `c = (0)`, `c0 = 0`, row `r·x0 ≥ r·K` (no upper row bound), `−K ≤ x0 ≤ K`. -/
def e18P (r K : Rat) : LP 1 1 :=
  { c := fun _ => 0, c0 := 0, A := fun _ _ => r,
    xl := fun _ => some (-K), xu := fun _ => some K,
    rl := fun _ => some (r * K), ru := fun _ => none }

/-- R6.7. `e18_tiny_product`, for every `r > 0` and `K > 0`, with `y = (r)`. -/
theorem e18_tiny_product (r K : Rat) (hr : 0 < r) (hK : 0 < K) :
    d (e18P r K) (yc r) 0 = -(r * r) ∧ d (e18P r K) (yc r) 0 < 0 ∧
    dualBound (e18P r K) (yc r) = some 0 ∧
    Feasible (e18P r K) (fun _ => K) ∧ dot (e18P r K).c (fun _ => K) + (e18P r K).c0 = 0 ∧
    (∀ x, Feasible (e18P r K) x → dot (e18P r K).c x + (e18P r K).c0 = 0) ∧
    boundWith (e18P r K) (yc r) (fun _ => 0) = some (r * (r * K)) ∧ 0 < r * (r * K) := by
  have hrr : 0 < r * r := Rat.mul_pos hr hr
  have hd : d (e18P r K) (yc r) 0 = -(r * r) := by
    unfold d; rw [sumN_one]; simp only [e18P, yc]; grind
  have hneg : d (e18P r K) (yc r) 0 < 0 := by rw [hd]; grind
  have hrow : ∀ x : Fin 1 → Rat, dot ((e18P r K).A 0) x = r * x 0 := by
    intro x; unfold dot; rw [sumN_one]; rfl
  have hobj : ∀ x : Fin 1 → Rat, dot (e18P r K).c x + (e18P r K).c0 = 0 := by
    intro x; unfold dot; rw [sumN_one]; simp only [e18P]; grind
  have hdb : dualBound (e18P r K) (yc r) = some 0 := by
    have := dualBound_of_all (P := e18P r K) (y := yc r) (fun _ => r * (r * K))
      (fun _ => -(r * r) * K)
      (fun i => by simp only [e18P, yc]; unfold term; rw [ite_pos hr])
      (fun j => by
        rw [fin1 j, hd]; simp only [e18P]; unfold term
        rw [ite_neg (by grind), ite_pos (by grind)])
    rw [this, sumN_one, sumN_one]; simp only [e18P]; congr 1; grind
  have hfeas : Feasible (e18P r K) (fun _ => K) := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp only [e18P, Option.some.injEq] at hl; grind
    · simp only [e18P, Option.some.injEq] at hu; grind
    · rw [fin1 i, hrow]; simp only [e18P, Option.some.injEq] at hl; grind
    · simp [e18P] at hu
  have hbw : boundWith (e18P r K) (yc r) (fun _ => 0) = some (r * (r * K)) := by
    have := boundWith_of_all (P := e18P r K) (y := yc r) (e := fun _ => 0)
      (fun _ => r * (r * K)) (fun _ => 0)
      (fun i => by simp only [e18P, yc]; unfold term; rw [ite_pos hr])
      (fun j => by unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
    rw [this, sumN_one, sumN_one]; simp only [e18P]; congr 1; grind
  exact ⟨hd, hneg, hdb, hfeas, hobj _, fun x _ => hobj x, hbw, Rat.mul_pos hr (Rat.mul_pos hr hK)⟩

/-! ## Round 7 -/

/-- If `a·k = b` with `k > 0`, then `a` and `b` have the same sign. -/
theorem same_sign_of_mul {a b k : Rat} (hk : 0 < k) (h : a * k = b) :
    (0 < a ↔ 0 < b) ∧ (a < 0 ↔ b < 0) := by
  refine ⟨⟨fun ha => ?_, fun hb => ?_⟩, ⟨fun ha => ?_, fun hb => ?_⟩⟩
  · rw [← h]; exact Rat.mul_pos ha hk
  · apply Classical.byContradiction; intro ha
    have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ k by grind)
    grind
  · have := Rat.mul_pos (show 0 < -a by grind) hk
    grind
  · apply Classical.byContradiction; intro ha
    have := Rat.mul_nonneg (show 0 ≤ a by grind) (show 0 ≤ k by grind)
    grind

/-- A row term is unchanged when the multiplier is divided by `k > 0` and both row bounds
are multiplied by `k`. -/
theorem term_scale_row {k : Rat} (hk : 0 < k) (t : Rat) (lo hi : Option Rat) :
    term (t / k) (lo.map (fun l => l * k)) (hi.map (fun l => l * k)) = term t lo hi := by
  have hc : t / k * k = t := Rat.div_mul_cancel (by grind)
  obtain ⟨hp, hn⟩ := same_sign_of_mul hk hc
  unfold term
  by_cases h1 : 0 < t
  · rw [ite_pos (hp.mpr h1), ite_pos h1]
    cases lo with
    | none => rfl
    | some l =>
      show some (t / k * (l * k)) = some (t * l)
      congr 1
      have : t / k * (l * k) = (t / k * k) * l := by grind
      rw [this, hc]
  · rw [ite_neg (fun h => h1 (hp.mp h)), ite_neg h1]
    by_cases h2 : t < 0
    · rw [ite_pos (hn.mpr h2), ite_pos h2]
      cases hi with
      | none => rfl
      | some u =>
        show some (t / k * (u * k)) = some (t * u)
        congr 1
        have : t / k * (u * k) = (t / k * k) * u := by grind
        rw [this, hc]
    · rw [ite_neg (fun h => h2 (hn.mp h)), ite_neg h2]

/-- A column term is unchanged when the multiplier is multiplied by `k > 0` and both column
bounds are divided by `k`. -/
theorem term_scale_col {k : Rat} (hk : 0 < k) (t : Rat) (lo hi : Option Rat) :
    term (k * t) (lo.map (fun l => l / k)) (hi.map (fun l => l / k)) = term t lo hi := by
  obtain ⟨hp, hn⟩ := same_sign_of_mul hk (show t * k = k * t by grind)
  have hdiv : ∀ l : Rat, l / k * k = l := fun l => Rat.div_mul_cancel (by grind)
  unfold term
  by_cases h1 : 0 < t
  · rw [ite_pos (hp.mp h1), ite_pos h1]
    cases lo with
    | none => rfl
    | some l =>
      show some (k * t * (l / k)) = some (t * l)
      congr 1
      have : k * t * (l / k) = t * (l / k * k) := by grind
      rw [this, hdiv]
  · rw [ite_neg (fun h => h1 (hp.mpr h)), ite_neg h1]
    by_cases h2 : t < 0
    · rw [ite_pos (hn.mp h2), ite_pos h2]
      cases hi with
      | none => rfl
      | some u =>
        show some (k * t * (u / k)) = some (t * u)
        congr 1
        have : k * t * (u / k) = t * (u / k * k) := by grind
        rw [this, hdiv]
    · rw [ite_neg (fun h => h2 (hn.mpr h)), ite_neg h2]

/-- The scaled problem: `A'_ij = R_i·A_ij·S_j`, `c'_j = c_j·S_j`, `c0' = c0`,
`xl'_j = xl_j / S_j`, `xu'_j = xu_j / S_j`, `rl'_i = rl_i·R_i`, `ru'_i = ru_i·R_i`
(a missing bound stays missing: `Option.map`). -/
def scaled (P : LP m n) (R : Fin m → Rat) (S : Fin n → Rat) : LP m n :=
  { c := fun j => P.c j * S j, c0 := P.c0, A := fun i j => R i * P.A i j * S j,
    xl := fun j => (P.xl j).map (fun l => l / S j),
    xu := fun j => (P.xu j).map (fun u => u / S j),
    rl := fun i => (P.rl i).map (fun l => l * R i),
    ru := fun i => (P.ru i).map (fun u => u * R i) }

/-- R7.1. `scaling_invariance`: with multipliers `y_i / R_i`, the scaled reduced costs are
`S_j·d_j` and the dual bound is unchanged. -/
theorem scaling_invariance (P : LP m n) (R : Fin m → Rat) (S : Fin n → Rat) (y : Fin m → Rat)
    (hR : ∀ i, 0 < R i) (hS : ∀ j, 0 < S j) :
    (∀ j, d (scaled P R S) (fun i => y i / R i) j = S j * d P y j) ∧
    dualBound (scaled P R S) (fun i => y i / R i) = dualBound P y := by
  have hd : ∀ j, d (scaled P R S) (fun i => y i / R i) j = S j * d P y j := by
    intro j
    unfold d
    have e : (fun i => (scaled P R S).A i j * (y i / R i)) =
        (fun i => S j * (P.A i j * y i)) := by
      funext i
      have hc : y i / R i * R i = y i := Rat.div_mul_cancel (by have := hR i; grind)
      simp only [scaled]
      have : R i * P.A i j * S j * (y i / R i) = S j * (P.A i j * (y i / R i * R i)) := by
        grind
      rw [this, hc]
    rw [e, sumN_mul]
    simp only [scaled]
    grind
  refine ⟨hd, ?_⟩
  have hrow : (fun i => term (y i / R i) ((scaled P R S).rl i) ((scaled P R S).ru i)) =
      (fun i => term (y i) (P.rl i) (P.ru i)) := by
    funext i; exact term_scale_row (hR i) _ _ _
  have hcol : (fun j => term (d (scaled P R S) (fun i => y i / R i) j)
        ((scaled P R S).xl j) ((scaled P R S).xu j)) =
      (fun j => term (d P y j) (P.xl j) (P.xu j)) := by
    funext j; rw [hd j]; exact term_scale_col (hS j) _ _ _
  show optAdd (optAdd (some (scaled P R S).c0)
      (optSum m (fun i => term (y i / R i) ((scaled P R S).rl i) ((scaled P R S).ru i))))
      (optSum n (fun j => term (d (scaled P R S) (fun i => y i / R i) j)
        ((scaled P R S).xl j) ((scaled P R S).xu j))) = dualBound P y
  rw [hrow, hcol]
  rfl

/-- R7.2 data: `c = (p53)`, one free column, row `x0 ≥ −1` (no upper row bound). -/
def e19P : LP 1 1 :=
  { c := fun _ => p53, c0 := 0, A := fun _ _ => 1,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun _ => some (-1), ru := fun _ => none }

/-- R7.2. `e19_drop_grows_with_cost`, with `y = (p53 − 2^29)`. -/
theorem e19_drop_grows_with_cost :
    d e19P (yc (p53 - 536870912)) 0 = 536870912 ∧ 0 < d e19P (yc (p53 - 536870912)) 0 ∧
    dualBound e19P (yc (p53 - 536870912)) = none ∧
    Feasible e19P (fun _ => -1) ∧ dot e19P.c (fun _ => -1) + e19P.c0 = -p53 ∧
    (∀ x, Feasible e19P x → -p53 ≤ dot e19P.c x + e19P.c0) ∧
    boundWith e19P (yc (p53 - 536870912)) (fun _ => 0) = some (-(p53 - 536870912)) ∧
    -p53 < -(p53 - 536870912) ∧
    (536870912 : Rat) * 10000000 ≤ p53 := by
  have hd : d e19P (yc (p53 - 536870912)) 0 = 536870912 := by
    unfold d; rw [sumN_one]; simp only [e19P, yc]; grind
  have hpos : 0 < d e19P (yc (p53 - 536870912)) 0 := by rw [hd]; grind
  have hy : (0 : Rat) < p53 - 536870912 := by unfold p53; grind
  have hrow : ∀ x : Fin 1 → Rat, dot (e19P.A 0) x = x 0 := by
    intro x; unfold dot; rw [sumN_one]; simp only [e19P]; grind
  have hobj : ∀ x : Fin 1 → Rat, dot e19P.c x + e19P.c0 = p53 * x 0 := by
    intro x; unfold dot; rw [sumN_one]; simp only [e19P]; grind
  have hnone : dualBound e19P (yc (p53 - 536870912)) = none := by
    rw [dualBound_none_iff]
    exact Or.inr ⟨0, Or.inl ⟨hpos, rfl⟩⟩
  have hfeas : Feasible e19P (fun _ => -1) := by
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp [e19P] at hl
    · simp [e19P] at hu
    · rw [fin1 i, hrow]; simp only [e19P, Option.some.injEq] at hl; grind
    · simp [e19P] at hu
  have hall : ∀ x, Feasible e19P x → -p53 ≤ dot e19P.c x + e19P.c0 := by
    intro x hx
    have r := (hx.2 0).1 (-1) rfl
    rw [hrow] at r
    rw [hobj]
    have := Rat.mul_nonneg (show 0 ≤ p53 by unfold p53; grind) (show 0 ≤ x 0 + 1 by grind)
    grind
  have hbw : boundWith e19P (yc (p53 - 536870912)) (fun _ => 0) =
      some (-(p53 - 536870912)) := by
    have := boundWith_of_all (P := e19P) (y := yc (p53 - 536870912)) (e := fun _ => 0)
      (fun _ => (p53 - 536870912) * -1) (fun _ => 0)
      (fun i => by simp only [e19P, yc]; unfold term; rw [ite_pos hy])
      (fun j => by unfold term; rw [ite_neg (by grind), ite_neg (by grind)])
    rw [this, sumN_one, sumN_one]; simp only [e19P]; congr 1; grind
  refine ⟨hd, hpos, hnone, hfeas, by rw [hobj]; grind, hall, hbw, by grind, by unfold p53; grind⟩

/-- `qabs q` is the absolute value `|q|` (as in `RayCheck.lean`). -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- R7.3. `row_limit_is_the_tolerance`: for `0 ≤ τ < 1`,
`|y| ≤ τ·max(1, |y|) ↔ |y| ≤ τ`.  (The hypothesis `0 ≤ τ` is kept as stated but is not
needed: for `τ < 0` both sides are false.) -/
theorem row_limit_is_the_tolerance (τ y : Rat) (_h0 : 0 ≤ τ) (h1 : τ < 1) :
    qabs y ≤ τ * max 1 (qabs y) ↔ qabs y ≤ τ := by
  have ha : 0 ≤ qabs y := by unfold qabs; split <;> grind
  by_cases hle : qabs y ≤ 1
  · have hm : max 1 (qabs y) = 1 := by grind
    rw [hm]; grind
  · have hm : max 1 (qabs y) = qabs y := by grind
    rw [hm]
    have hp := Rat.mul_pos (show 0 < 1 - τ by grind) (show 0 < qabs y by grind)
    constructor
    · intro h; grind
    · intro h; grind

end DualBound

/-! ## Axioms used by the main theorems -/

#print axioms DualBound.term_le
#print axioms DualBound.weak_duality
#print axioms DualBound.gap_identity
#print axioms DualBound.dualBound_formula
#print axioms DualBound.dualBound_none_iff
#print axioms DualBound.tight_of_cs
#print axioms DualBound.optimal_of_cs
#print axioms DualBound.cs_of_tight
#print axioms DualBound.cs_extends
#print axioms DualBound.tight_after_closing
#print axioms DualBound.boundWith_d
#print axioms DualBound.boundWith_le
#print axioms DualBound.boundWith_unsound
#print axioms DualBound.e1_small
#print axioms DualBound.e2_constant
#print axioms DualBound.e3_zero_needs_no_bound
#print axioms DualBound.e4_rounded_product
#print axioms DualBound.e5_low_part
#print axioms DualBound.e6_term_product
#print axioms DualBound.e7_row_term_product
#print axioms DualBound.e8_last_place
#print axioms DualBound.e9_cancelling_terms
#print axioms DualBound.e10_parts_cancel
#print axioms DualBound.e11_low_part_product
#print axioms DualBound.sign_of_slack
#print axioms DualBound.term_slack_le
#print axioms DualBound.boundWith_slack_le
#print axioms DualBound.uncertain_zero_unsound
#print axioms DualBound.second_order_excess
#print axioms DualBound.uncertain_zero_one_side
#print axioms DualBound.uncertain_zero_mirror
#print axioms DualBound.certain_beside_slack
#print axioms DualBound.e13_many_small_terms
#print axioms DualBound.uz_rows_exchanged
#print axioms DualBound.e14_product_error_lost
#print axioms DualBound.e15_two_losses
#print axioms DualBound.e16_exact_products
#print axioms DualBound.e17_cancelling_pairs
#print axioms DualBound.refused_one_bound
#print axioms DualBound.e18_tiny_product
#print axioms DualBound.scaling_invariance
#print axioms DualBound.e19_drop_grows_with_cost
#print axioms DualBound.row_limit_is_the_tolerance
