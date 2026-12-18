/-
  ExtendedBasis.lean — re-solving an LP after k rows are appended (CUT-11, "proof first"),
  SPECIFICATION-v0.2 §3.2, §6.3, §6.4.

  The model.  `LP m n`: minimize c·x + c0 s.t. rl ≤ A x ≤ ru, xl ≤ x ≤ xu; a bound is an
  `Option Rat`, `none` = infinite.  Logical form [A −I](x, s) = 0; the logical of row i is
  variable n+i, cost 0.  A basis is a status per structural (`sx`) and per logical (`ss`);
  `.basic` marks the basic columns.  `LP.extend P R` stacks the k rows `R.G` (bounds gl, gu)
  under A, giving an `LP (m+k) n` whose row m+r is `Fin.natAdd m r`; `Basis.extend` keeps the
  old statuses and makes the k new logicals basic.  Multipliers of the extended LP are
  `app y w`; (y, 0) is `app y zeroK`.

  Results (all proved as stated unless noted).
  * E1 `e1_nonsingular` — the extended basis is nonsingular (definition `Nonsingular`:
        B v = 0 over the basic columns only for v = 0), for every G.
  * E2 `e2_reduced_costs`, `e2_zero_on_basic`, `e2_unique` — (y, 0) has the old reduced costs
        on the n+m old variables and 0 on the new logicals; uniqueness carries over.
  * E3 `e3_dual_feasible` — dual feasibility within δ carries over; needs 0 ≤ δ (the new
        basic logicals must meet |0| ≤ δ), which the statement assumes.
  * E4 `e4_basic_solution`, `e4_unique`, `e4_feasible_iff`, `e4_optimal` — the extended basic
        solution is (x*, s*, G x*); it is primal feasible iff no appended row is violated, and
        then it is optimal for the augmented LP.
  * E5 `e5_feasible_sub`, `e5_bound`, `e5_dual_objective`, `weak_duality` — augmented
        feasible ⇒ old feasible; dual objective of (y, 0) = that of y, for any gl, gu, under
        the convention multiplier 0 × infinite bound = 0 (`boxMin`).
  * E6 `e6_certificate`, `e6_infeasible` — the row x_j ≥ u + 1 with x_j ≤ u.
  * E7 `e7_budget`.

  Self-contained; core Lean only (no Mathlib); exact arithmetic over `Rat`.
-/

namespace ExtendedBasis

/-! # Helpers (sums copied from GomoryBasicLogicals.lean) -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- `sumN n f` is `f 0 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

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

theorem sumN_sub (n : Nat) (f g : Fin n → Rat) :
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  have h := sumN_add n f (fun j => (-1) * g j)
  have e : (fun j => f j + (-1) * g j) = (fun j => f j - g j) := by funext j; grind
  rw [e] at h; rw [h, sumN_mul]; grind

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

/-- A sum over the m+k rows is the sum over the old m plus the sum over the new k. -/
theorem sumN_split (m : Nat) : ∀ (k : Nat) (f : Fin (m + k) → Rat),
    sumN (m + k) f = sumN m (fun i => f (Fin.castAdd k i)) + sumN k (fun r => f (Fin.natAdd m r))
  | 0, f => by show sumN m f = sumN m (fun i => f (Fin.castAdd 0 i)) + 0; rw [Rat.add_zero]; rfl
  | k + 1, f => by
    show sumN (m + k) (fun i => f i.castSucc) + f (Fin.last (m + k)) = _
    rw [sumN_split m k (fun i => f i.castSucc)]
    simp only [sumN]
    rw [Rat.add_assoc]; rfl

/-- A sum with one nonzero term (the term of `j0`). -/
theorem sumN_single : ∀ (n : Nat) (j0 : Fin n) (x : Fin n → Rat),
    sumN n (fun j => (if j = j0 then 1 else 0) * x j) = x j0 := by
  intro n
  induction n with
  | zero => intro j0; exact j0.elim0
  | succ n ih =>
    intro j0 x
    simp only [sumN]
    by_cases hl : j0 = Fin.last n
    · subst hl
      have e : (fun i : Fin n => (if i.castSucc = Fin.last n then (1 : Rat) else 0) *
          x i.castSucc) = (fun _ => 0) := by
        funext i
        have : i.castSucc ≠ Fin.last n := by
          intro h; have := congrArg Fin.val h; simp at this; omega
        simp [this]
      rw [e, sumN_zero]; simp <;> grind
    · have hlt : j0.val < n := by
        have := j0.isLt
        have : j0.val ≠ n := fun h => hl (Fin.ext (by simp [h]))
        omega
      have hj : j0 = (⟨j0.val, hlt⟩ : Fin n).castSucc := Fin.ext rfl
      have e : (fun i : Fin n => (if i.castSucc = j0 then (1 : Rat) else 0) * x i.castSucc) =
          (fun i => (if i = ⟨j0.val, hlt⟩ then 1 else 0) * (fun i => x i.castSucc) i) := by
        funext i
        have : (i.castSucc = j0) = (i = ⟨j0.val, hlt⟩) := by simp [Fin.ext_iff]
        simp only [this]
      rw [e, ih ⟨j0.val, hlt⟩ (fun i => x i.castSucc), ← hj]
      have : ¬ Fin.last n = j0 := fun h => hl h.symm
      simp [this] <;> grind

/-! # The setting -/

variable {m n k : Nat}

/-- Rows m, columns n: minimize Σ c_j x_j + c0, rl ≤ A x ≤ ru, xl ≤ x ≤ xu (`none` = ∞). -/
structure LP (m n : Nat) where
  A : Fin m → Fin n → Rat
  c : Fin n → Rat
  c0 : Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat

/-- The k appended rows: gl ≤ G x ≤ gu. -/
structure Rows (k n : Nat) where
  G : Fin k → Fin n → Rat
  gl : Fin k → Option Rat
  gu : Fin k → Option Rat

/-- `act A x i = Σ_j a_ij x_j`, the activity of row i (the value of its logical). -/
def act (A : Fin m → Fin n → Rat) (x : Fin n → Rat) (i : Fin m) : Rat :=
  sumN n (fun j => A i j * x j)

/-- Stack two vectors: entries 0 … m−1 from `a`, entries m … m+k−1 from `b`. -/
def app {α : Type} (a : Fin m → α) (b : Fin k → α) : Fin (m + k) → α :=
  fun i => Fin.addCases (motive := fun _ => α) a b i

@[simp] theorem app_left {α : Type} (a : Fin m → α) (b : Fin k → α) (i : Fin m) :
    app a b (Fin.castAdd k i) = a i := by simp [app]
@[simp] theorem app_right {α : Type} (a : Fin m → α) (b : Fin k → α) (r : Fin k) :
    app a b (Fin.natAdd m r) = b r := by simp [app]

/-- The augmented LP: the rows of `R` appended below those of `P`. -/
def LP.extend (P : LP m n) (R : Rows k n) : LP (m + k) n :=
  { A := app P.A R.G, c := P.c, c0 := P.c0, xl := P.xl, xu := P.xu,
    rl := app P.rl R.gl, ru := app P.ru R.gu }

/-- A variable's status: basic, nonbasic at a lower or upper bound, nonbasic free at 0. -/
inductive Status | basic | atLower | atUpper | atZero
  deriving DecidableEq

/-- Statuses of the n structurals (`sx`) and of the m logicals (`ss`, variable n+i). -/
structure Basis (m n : Nat) where
  sx : Fin n → Status
  ss : Fin m → Status

/-- The extended basis: old statuses, the k new logicals (variables n+m+r) basic. -/
def Basis.extend (B : Basis m n) (k : Nat) : Basis (m + k) n :=
  { sx := B.sx, ss := app B.ss (fun (_ : Fin k) => Status.basic) }

/-- B v = 0 only for v = 0, over vectors supported on the basic columns of [A −I]. -/
def Nonsingular (P : LP m n) (B : Basis m n) : Prop :=
  ∀ (vx : Fin n → Rat) (vs : Fin m → Rat),
    (∀ j, B.sx j ≠ .basic → vx j = 0) → (∀ i, B.ss i ≠ .basic → vs i = 0) →
    (∀ i, act P.A vx i - vs i = 0) → (∀ j, vx j = 0) ∧ (∀ i, vs i = 0)

/-- Value prescribed by the status (any for basic; atZero only for a free variable). -/
def atStatus (lo up : Option Rat) : Status → Rat → Prop
  | .basic, _ => True
  | .atLower, v => lo = some v
  | .atUpper, v => up = some v
  | .atZero, v => lo = none ∧ up = none ∧ v = 0

/-- Within the bounds (an infinite bound imposes nothing). -/
def inBounds (lo up : Option Rat) (v : Rat) : Prop :=
  (∀ a, lo = some a → a ≤ v) ∧ (∀ b, up = some b → v ≤ b)

/-- Equal finite bounds. -/
def isFixed (lo up : Option Rat) : Prop := ∃ a, lo = some a ∧ up = some a

/-- Sign condition on a reduced cost `d` within δ (δ = 0: the exact one).  Basic: |d| ≤ δ;
at lower: d ≥ −δ; at upper: d ≤ δ; free: |d| ≤ δ; equal bounds: any sign. -/
def signOK (δ : Rat) (lo up : Option Rat) : Status → Rat → Prop
  | .basic, d => qabs d ≤ δ
  | .atLower, d => isFixed lo up ∨ -δ ≤ d
  | .atUpper, d => isFixed lo up ∨ d ≤ δ
  | .atZero, d => qabs d ≤ δ

/-- Reduced cost of structural j: c_j − Σ_i a_ij y_i (that of the logical of row i is y_i). -/
def redX (P : LP m n) (y : Fin m → Rat) (j : Fin n) : Rat :=
  P.c j - sumN m (fun i => P.A i j * y i)

/-- d = 0 on every basic column. -/
def ZeroOnBasic (P : LP m n) (B : Basis m n) (y : Fin m → Rat) : Prop :=
  (∀ j, B.sx j = .basic → redX P y j = 0) ∧ (∀ i, B.ss i = .basic → y i = 0)

def DualFeasible (δ : Rat) (P : LP m n) (B : Basis m n) (y : Fin m → Rat) : Prop :=
  (∀ j, signOK δ (P.xl j) (P.xu j) (B.sx j) (redX P y j)) ∧
  (∀ i, signOK δ (P.rl i) (P.ru i) (B.ss i) (y i))

/-- Nonbasic values as the statuses say, and s = A x. -/
def BasicSolution (P : LP m n) (B : Basis m n) (x : Fin n → Rat) (s : Fin m → Rat) : Prop :=
  (∀ j, atStatus (P.xl j) (P.xu j) (B.sx j) (x j)) ∧
  (∀ i, atStatus (P.rl i) (P.ru i) (B.ss i) (s i)) ∧ (∀ i, act P.A x i - s i = 0)

def PrimalFeasible (P : LP m n) (x : Fin n → Rat) (s : Fin m → Rat) : Prop :=
  (∀ j, inBounds (P.xl j) (P.xu j) (x j)) ∧ (∀ i, inBounds (P.rl i) (P.ru i) (s i))

def obj (P : LP m n) (x : Fin n → Rat) : Rat := sumN n (fun j => P.c j * x j) + P.c0

/-- The k zero multipliers of the new rows. -/
def zeroK (k : Nat) : Fin k → Rat := fun _ => 0

theorem act_extend_left (P : LP m n) (R : Rows k n) (x : Fin n → Rat) (i : Fin m) :
    act (P.extend R).A x (Fin.castAdd k i) = act P.A x i := by simp [act, LP.extend]
theorem act_extend_right (P : LP m n) (R : Rows k n) (x : Fin n → Rat) (r : Fin k) :
    act (P.extend R).A x (Fin.natAdd m r) = act R.G x r := by simp [act, LP.extend]

/-! # E1 -/

theorem e1_nonsingular (P : LP m n) (R : Rows k n) (B : Basis m n) (h : Nonsingular P B) :
    Nonsingular (P.extend R) (B.extend k) := by
  intro vx vs hx hs heq
  have hold := h vx (fun i => vs (Fin.castAdd k i)) hx
    (fun i hi => hs _ (by simpa [Basis.extend] using hi))
    (fun i => by have := heq (Fin.castAdd k i); rwa [act_extend_left] at this)
  refine ⟨hold.1, fun i => ?_⟩
  refine Fin.addCases (motive := fun i => vs i = 0) (fun i => hold.2 i) (fun r => ?_) i
  have h1 := heq (Fin.natAdd m r)
  rw [act_extend_right] at h1
  have h0 : act R.G vx r = 0 := by
    have e : vx = fun _ => 0 := funext hold.1
    simp [act, e, sumN_zero]
  grind

/-! # E2 -/

theorem e2_reduced_costs (P : LP m n) (R : Rows k n) (y : Fin m → Rat) :
    (∀ j, redX (P.extend R) (app y (zeroK k)) j = redX P y j) ∧
    (∀ i, app y (zeroK k) (Fin.castAdd k i) = y i) ∧
    (∀ r, app y (zeroK k) (Fin.natAdd m r) = 0) := by
  refine ⟨fun j => ?_, fun i => by simp, fun r => by simp [zeroK]⟩
  simp only [redX, LP.extend]
  rw [sumN_split]
  simp [zeroK, sumN_zero] <;> grind

theorem e2_zero_on_basic (P : LP m n) (R : Rows k n) (B : Basis m n) (y : Fin m → Rat)
    (h : ZeroOnBasic P B y) : ZeroOnBasic (P.extend R) (B.extend k) (app y (zeroK k)) := by
  refine ⟨fun j hj => ?_, fun i hi => ?_⟩
  · rw [(e2_reduced_costs P R y).1]; exact h.1 j hj
  · refine Fin.addCases (motive := fun i => (B.extend k).ss i = .basic →
      app y (zeroK k) i = 0) (fun i hi => ?_) (fun r _ => by simp [zeroK]) i hi
    simp [Basis.extend] at hi; simp [h.2 i hi]

theorem e2_unique (P : LP m n) (R : Rows k n) (B : Basis m n) (y : Fin m → Rat)
    (huniq : ∀ y', ZeroOnBasic P B y' → ∀ i, y' i = y i) :
    ∀ y', ZeroOnBasic (P.extend R) (B.extend k) y' → ∀ i, y' i = app y (zeroK k) i := by
  intro y' hy'
  let yo : Fin m → Rat := fun i => y' (Fin.castAdd k i)
  have hy : y' = app yo (zeroK k) := by
    funext i
    refine Fin.addCases (motive := fun i => y' i = app yo (zeroK k) i) (fun i => by simp [yo])
      (fun r => ?_) i
    simp only [app_right, zeroK]
    exact hy'.2 _ (by simp [Basis.extend])
  have hz : ZeroOnBasic P B yo := by
    refine ⟨fun j hj => ?_, fun i hi => hy'.2 _ (by simpa [Basis.extend] using hi)⟩
    rw [← (e2_reduced_costs P R yo).1, ← hy]; exact hy'.1 j hj
  intro i
  rw [hy]
  have e : yo = y := funext (huniq yo hz)
  rw [e]

/-! # E3 -/

theorem e3_dual_feasible (δ : Rat) (hδ : 0 ≤ δ) (P : LP m n) (R : Rows k n) (B : Basis m n)
    (y : Fin m → Rat) (h : DualFeasible δ P B y) :
    DualFeasible δ (P.extend R) (B.extend k) (app y (zeroK k)) := by
  refine ⟨fun j => ?_, fun i => ?_⟩
  · rw [(e2_reduced_costs P R y).1]; exact h.1 j
  · refine Fin.addCases (motive := fun i => signOK δ ((P.extend R).rl i) ((P.extend R).ru i)
      ((B.extend k).ss i) (app y (zeroK k) i)) (fun i => ?_) (fun r => ?_) i
    · simpa [LP.extend, Basis.extend] using h.2 i
    · simp [Basis.extend, signOK, zeroK, qabs]; exact hδ

/-! # E4 -/

theorem atStatus_unique {lo up : Option Rat} {st : Status} {v w : Rat} (hst : st ≠ .basic)
    (hv : atStatus lo up st v) (hw : atStatus lo up st w) : v = w := by
  cases st <;> simp_all [atStatus]

theorem basic_solution_unique (P : LP m n) (B : Basis m n) (h : Nonsingular P B)
    {x x' : Fin n → Rat} {s s' : Fin m → Rat}
    (hb : BasicSolution P B x s) (hb' : BasicSolution P B x' s') :
    (∀ j, x' j = x j) ∧ (∀ i, s' i = s i) := by
  have := h (fun j => x' j - x j) (fun i => s' i - s i)
    (fun j hj => by have := atStatus_unique hj (hb'.1 j) (hb.1 j); grind)
    (fun i hi => by have := atStatus_unique hi (hb'.2.1 i) (hb.2.1 i); grind)
    (fun i => by
      have h1 := hb.2.2 i; have h2 := hb'.2.2 i
      simp only [act] at *
      have e : (fun j => P.A i j * (x' j - x j)) = (fun j => P.A i j * x' j - P.A i j * x j) := by
        funext j; grind
      rw [e, sumN_sub]; grind)
  exact ⟨fun j => by have := this.1 j; grind, fun i => by have := this.2 i; grind⟩

theorem e4_basic_solution (P : LP m n) (R : Rows k n) (B : Basis m n) (x : Fin n → Rat)
    (s : Fin m → Rat) (h : BasicSolution P B x s) :
    BasicSolution (P.extend R) (B.extend k) x (app s (act R.G x)) := by
  refine ⟨h.1, fun i => ?_, fun i => ?_⟩
  · refine Fin.addCases (motive := fun i => atStatus ((P.extend R).rl i) ((P.extend R).ru i)
      ((B.extend k).ss i) (app s (act R.G x) i)) (fun i => ?_) (fun r => ?_) i
    · simpa [LP.extend, Basis.extend] using h.2.1 i
    · simp [Basis.extend, atStatus]
  · refine Fin.addCases (motive := fun i => act (P.extend R).A x i - app s (act R.G x) i = 0)
      (fun i => ?_) (fun r => ?_) i
    · rw [act_extend_left, app_left]; exact h.2.2 i
    · rw [act_extend_right, app_right]; grind

/-- With the old basis nonsingular, (x*, s*, G x*) is the only extended basic solution. -/
theorem e4_unique (P : LP m n) (R : Rows k n) (B : Basis m n) (hn : Nonsingular P B)
    (x : Fin n → Rat) (s : Fin m → Rat) (h : BasicSolution P B x s)
    (x' : Fin n → Rat) (s' : Fin (m + k) → Rat)
    (h' : BasicSolution (P.extend R) (B.extend k) x' s') :
    (∀ j, x' j = x j) ∧ (∀ i, s' i = app s (act R.G x) i) :=
  basic_solution_unique _ _ (e1_nonsingular P R B hn) (e4_basic_solution P R B x s h) h'

theorem e4_feasible_iff (P : LP m n) (R : Rows k n) (x : Fin n → Rat) (s : Fin m → Rat)
    (h : PrimalFeasible P x s) :
    PrimalFeasible (P.extend R) x (app s (act R.G x)) ↔
      ∀ r, inBounds (R.gl r) (R.gu r) (act R.G x r) := by
  constructor
  · intro he r; simpa [LP.extend] using he.2 (Fin.natAdd m r)
  · intro hr
    refine ⟨h.1, fun i => ?_⟩
    refine Fin.addCases (motive := fun i => inBounds ((P.extend R).rl i) ((P.extend R).ru i)
      (app s (act R.G x) i)) (fun i => ?_) (fun r => ?_) i
    · simpa [LP.extend] using h.2 i
    · simpa [LP.extend] using hr r

/-- c·z = Σ_j d_j z_j + Σ_i y_i (A z)_i. -/
theorem cost_split (P : LP m n) (y : Fin m → Rat) (z : Fin n → Rat) :
    sumN n (fun j => P.c j * z j) =
      sumN n (fun j => redX P y j * z j) + sumN m (fun i => y i * act P.A z i) := by
  have hx := sumN_exchange m n P.A y z
  simp only [act]; rw [hx, ← sumN_add]
  congr 1; funext j; simp only [redX]; grind

theorem term_nonneg {lo up : Option Rat} {st : Status} {d v z : Rat}
    (hd : signOK 0 lo up st d) (hv : atStatus lo up st v) (hz : inBounds lo up z) :
    0 ≤ d * (z - v) := by
  cases st <;> simp only [signOK, atStatus, isFixed, qabs] at hd hv
  · have : d = 0 := by split at hd <;> grind
    simp [this]
  · rcases hd with ⟨a, ha, hb⟩ | hd
    · have h1 := hz.1 a ha; have h2 := hz.2 a hb; simp_all; grind
    · exact Rat.mul_nonneg (by grind) (by have := hz.1 v hv; grind)
  · rcases hd with ⟨a, ha, hb⟩ | hd
    · have h1 := hz.1 a ha; have h2 := hz.2 a hb; simp_all; grind
    · have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ v - z by have := hz.2 v hv; grind)
      grind
  · have : d = 0 := by split at hd <;> grind
    simp [this]

/-- A basic solution that is primal feasible, with multipliers dual feasible (δ = 0), is
optimal: no point feasible for the LP has a smaller objective. -/
theorem basis_optimal (P : LP m n) (B : Basis m n) (x : Fin n → Rat) (s : Fin m → Rat)
    (y : Fin m → Rat) (hb : BasicSolution P B x s) (hd : DualFeasible 0 P B y)
    (z : Fin n → Rat) (hz : PrimalFeasible P z (act P.A z)) : obj P x ≤ obj P z := by
  have hs : ∀ i, act P.A x i = s i := fun i => by have := hb.2.2 i; grind
  have h1 := sumN_le n (fun _ => 0) (fun j => redX P y j * (z j - x j))
    (fun j => term_nonneg (hd.1 j) (hb.1 j) (hz.1 j))
  have h2 := sumN_le m (fun _ => 0) (fun i => y i * (act P.A z i - s i))
    (fun i => term_nonneg (hd.2 i) (hb.2.1 i) (hz.2 i))
  have e1 : (fun j => redX P y j * (z j - x j)) =
      (fun j => redX P y j * z j - redX P y j * x j) := by funext j; grind
  have e2 : (fun i => y i * (act P.A z i - s i)) =
      (fun i => y i * act P.A z i - y i * act P.A x i) := by funext i; rw [hs]; grind
  rw [e1, sumN_sub] at h1; rw [e2, sumN_sub] at h2
  rw [sumN_zero] at h1 h2
  simp only [obj]; rw [cost_split P y z, cost_split P y x]; grind

/-- E4: with no appended row violated by x*, the extended basis is optimal (0 pivots). -/
theorem e4_optimal (P : LP m n) (R : Rows k n) (B : Basis m n) (x : Fin n → Rat)
    (s : Fin m → Rat) (y : Fin m → Rat) (hb : BasicSolution P B x s)
    (hp : PrimalFeasible P x s) (hd : DualFeasible 0 P B y)
    (hr : ∀ r, inBounds (R.gl r) (R.gu r) (act R.G x r)) :
    PrimalFeasible (P.extend R) x (app s (act R.G x)) ∧
    ∀ z, PrimalFeasible (P.extend R) z (act (P.extend R).A z) →
      obj (P.extend R) x ≤ obj (P.extend R) z :=
  ⟨(e4_feasible_iff P R x s hp).2 hr, fun z hz =>
    basis_optimal _ _ x _ _ (e4_basic_solution P R B x s hb)
      (e3_dual_feasible 0 (by decide) P R B y hd) z hz⟩

/-! # E5 -/

theorem e5_feasible_sub (P : LP m n) (R : Rows k n) (z : Fin n → Rat)
    (h : PrimalFeasible (P.extend R) z (act (P.extend R).A z)) :
    PrimalFeasible P z (act P.A z) :=
  ⟨h.1, fun i => by
    have := h.2 (Fin.castAdd k i); rw [act_extend_left] at this; simpa [LP.extend] using this⟩

/-- A lower bound of the old objective over the old feasible set bounds the augmented one. -/
theorem e5_bound (P : LP m n) (R : Rows k n) (b : Rat)
    (hb : ∀ z, PrimalFeasible P z (act P.A z) → b ≤ obj P z) :
    ∀ z, PrimalFeasible (P.extend R) z (act (P.extend R).A z) → b ≤ obj (P.extend R) z :=
  fun z hz => hb z (e5_feasible_sub P R z hz)

/-- min of d·v over lo ≤ v ≤ up; `none` = −∞.  Convention: d = 0 gives 0 even when a bound
is infinite (0 · ∞ = 0); this is what makes the new rows' terms vanish whatever gl, gu. -/
def boxMin (lo up : Option Rat) (d : Rat) : Option Rat :=
  if 0 < d then lo.map (fun a => d * a) else if d < 0 then up.map (fun b => d * b) else some 0

def optAdd : Option Rat → Option Rat → Option Rat
  | some a, some b => some (a + b)
  | _, _ => none

def optSumN : (n : Nat) → (Fin n → Option Rat) → Option Rat
  | 0, _ => some 0
  | n + 1, f => optAdd (optSumN n (fun i => f i.castSucc)) (f (Fin.last n))

/-- Dual objective of y: c0 + Σ_j min d_j x_j over the column box + Σ_i min y_i s_i over
the row range (the Lagrangian of [A −I](x,s) = 0 minimized over the boxes). -/
def dualObj (P : LP m n) (y : Fin m → Rat) : Option Rat :=
  optAdd (some P.c0) (optAdd (optSumN n (fun j => boxMin (P.xl j) (P.xu j) (redX P y j)))
    (optSumN m (fun i => boxMin (P.rl i) (P.ru i) (y i))))

theorem optAdd_assoc (a b c : Option Rat) : optAdd (optAdd a b) c = optAdd a (optAdd b c) := by
  cases a <;> cases b <;> cases c <;> simp [optAdd]; grind

theorem optSumN_split (m : Nat) : ∀ (k : Nat) (f : Fin (m + k) → Option Rat),
    optSumN (m + k) f =
      optAdd (optSumN m (fun i => f (Fin.castAdd k i))) (optSumN k (fun r => f (Fin.natAdd m r)))
  | 0, f => by
    show optSumN m f = optAdd (optSumN m f) (some 0)
    cases optSumN m f <;> simp [optAdd, Rat.add_zero]
  | k + 1, f => by
    show optAdd (optSumN (m + k) (fun i => f i.castSucc)) (f (Fin.last (m + k))) = _
    rw [optSumN_split m k (fun i => f i.castSucc)]
    simp only [optSumN]
    rw [optAdd_assoc]; rfl

theorem optSumN_zero : ∀ k : Nat, optSumN k (fun _ => some 0) = some 0
  | 0 => rfl
  | k + 1 => by simp only [optSumN]; rw [optSumN_zero k]; simp [optAdd, Rat.add_zero]

/-- E5: the dual objective of (y, 0) on the augmented LP is that of y, for any gl, gu. -/
theorem e5_dual_objective (P : LP m n) (R : Rows k n) (y : Fin m → Rat) :
    dualObj (P.extend R) (app y (zeroK k)) = dualObj P y := by
  simp only [dualObj]
  rw [funext (e2_reduced_costs P R y).1, optSumN_split]
  have e : (fun r => boxMin ((P.extend R).rl (Fin.natAdd m r)) ((P.extend R).ru (Fin.natAdd m r))
      (app y (zeroK k) (Fin.natAdd m r))) = fun _ => some 0 := by
    funext r; simp [boxMin, zeroK]
  rw [e, optSumN_zero]
  simp [LP.extend]
  cases optSumN m (fun i => boxMin (P.rl i) (P.ru i) (y i)) <;> simp [optAdd, Rat.add_zero]

theorem boxMin_le {lo up : Option Rat} {d t v : Rat} (h : boxMin lo up d = some t)
    (hv : inBounds lo up v) : t ≤ d * v := by
  unfold boxMin at h
  by_cases hd : 0 < d
  · simp only [hd, ↓reduceIte] at h
    cases hl : lo with
    | none => rw [hl] at h; simp at h
    | some a =>
      rw [hl] at h; simp at h
      have := hv.1 a hl
      have := Rat.mul_nonneg (show 0 ≤ d by grind) (show 0 ≤ v - a by grind); grind
  · simp only [hd, ↓reduceIte] at h
    by_cases hd' : d < 0
    · simp only [hd', ↓reduceIte] at h
      cases hu : up with
      | none => rw [hu] at h; simp at h
      | some b =>
        rw [hu] at h; simp at h
        have := hv.2 b hu
        have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - v by grind); grind
    · simp only [hd', ↓reduceIte] at h
      simp at h
      have : d = 0 := by grind
      subst this; grind

theorem optSumN_le : ∀ (n : Nat) (f : Fin n → Option Rat) (g : Fin n → Rat) (T : Rat),
    optSumN n f = some T → (∀ j t, f j = some t → t ≤ g j) → T ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g T h _; simp [optSumN] at h; simp [sumN, ← h]
  | succ n ih =>
    intro f g T h hf
    simp only [optSumN, sumN] at h ⊢
    cases h1 : optSumN n (fun i => f i.castSucc) <;> cases h2 : f (Fin.last n) <;>
      simp [h1, h2, optAdd] at h
    rename_i a b
    have := ih _ (fun i => g i.castSucc) a h1 (fun j t ht => hf _ t ht)
    have := hf _ b h2; grind

/-- Weak duality: a finite dual objective bounds every feasible point's objective. -/
theorem weak_duality (P : LP m n) (y : Fin m → Rat) (D : Rat) (hD : dualObj P y = some D)
    (z : Fin n → Rat) (hz : PrimalFeasible P z (act P.A z)) : D ≤ obj P z := by
  simp only [dualObj] at hD
  cases h1 : optSumN n (fun j => boxMin (P.xl j) (P.xu j) (redX P y j)) <;>
    cases h2 : optSumN m (fun i => boxMin (P.rl i) (P.ru i) (y i)) <;>
    simp [h1, h2, optAdd] at hD
  rename_i a b
  have := optSumN_le n _ (fun j => redX P y j * z j) a h1 (fun j t ht => boxMin_le ht (hz.1 j))
  have := optSumN_le m _ (fun i => y i * act P.A z i) b h2 (fun i t ht => boxMin_le ht (hz.2 i))
  simp only [obj]; rw [cost_split P y z]; grind

/-! # E6 -/

/-- The single row x_{j0} ≥ u + 1 (no upper side). -/
def cutRow (j0 : Fin n) (u : Rat) : Rows 1 n :=
  { G := fun _ j => if j = j0 then 1 else 0, gl := fun _ => some (u + 1), gu := fun _ => none }

/-- Multipliers: 0 on the m old rows, 1 on the new row. -/
def cert (m : Nat) : Fin (m + 1) → Rat := app (fun (_ : Fin m) => 0) (fun _ => 1)

/-- E6: for every x within the column bounds, Σ_i w_i (A_ext x)_i ≤ u < 1·(u+1), the lower
side the multipliers need (old rows carry multiplier 0, their sides drop out by 0·∞ = 0). -/
theorem e6_certificate (P : LP m n) (j0 : Fin n) (u : Rat) (hu : P.xu j0 = some u)
    (z : Fin n → Rat) (hz : ∀ j, inBounds (P.xl j) (P.xu j) (z j)) :
    sumN (m + 1) (fun i => cert m i * act (P.extend (cutRow j0 u)).A z i) < 1 * (u + 1) := by
  rw [sumN_split]
  have e : (fun i => cert m (Fin.castAdd 1 i) * act (P.extend (cutRow j0 u)).A z
      (Fin.castAdd 1 i)) = fun _ => 0 := by funext i; simp [cert]
  rw [e, sumN_zero]
  simp only [cert, app_right, act_extend_right]
  simp only [sumN, act, cutRow]
  rw [sumN_single]
  have := (hz j0).2 u hu
  grind

theorem e6_infeasible (P : LP m n) (j0 : Fin n) (u : Rat) (hu : P.xu j0 = some u)
    (z : Fin n → Rat) : ¬ PrimalFeasible (P.extend (cutRow j0 u)) z
      (act (P.extend (cutRow j0 u)).A z) := by
  intro h
  have h1 := (h.2 (Fin.natAdd m 0)).1 (u + 1) (by simp [LP.extend, cutRow])
  rw [act_extend_right] at h1
  simp only [act, cutRow] at h1; rw [sumN_single] at h1
  have := (h.1 j0).2 u hu
  grind

/-! # E7 -/

theorem e7_budget (s : Nat) : 4 * max 1000 (10 * s) ≤ max 50000 (100 * s) := by
  simp only [Nat.max_def]; split <;> split <;> omega

end ExtendedBasis

#print axioms ExtendedBasis.e1_nonsingular
#print axioms ExtendedBasis.e2_reduced_costs
#print axioms ExtendedBasis.e2_zero_on_basic
#print axioms ExtendedBasis.e2_unique
#print axioms ExtendedBasis.e3_dual_feasible
#print axioms ExtendedBasis.e4_basic_solution
#print axioms ExtendedBasis.e4_unique
#print axioms ExtendedBasis.e4_feasible_iff
#print axioms ExtendedBasis.e4_optimal
#print axioms ExtendedBasis.e5_feasible_sub
#print axioms ExtendedBasis.e5_bound
#print axioms ExtendedBasis.e5_dual_objective
#print axioms ExtendedBasis.weak_duality
#print axioms ExtendedBasis.e6_certificate
#print axioms ExtendedBasis.e6_infeasible
#print axioms ExtendedBasis.e7_budget
