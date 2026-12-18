/-
  DroppedCuts.lean — dropping the slack cuts after a cut loop ("proof first"): the k appended
  rows whose logical is basic in the final basis are removed, the others kept in order.

  The model (definitions copied unchanged from ExtendedBasis.lean).  `LP m n`: minimize
  c·x + c0 s.t. rl ≤ A x ≤ ru, xl ≤ x ≤ xu; a bound is an `Option Rat`, `none` = infinite.
  Logical form [A −I](x, s) = 0; the logical of row i is variable n+i.  `P.extend R` stacks
  the k cut rows `R` under A (row m+r is `Fin.natAdd m r`).  A basis `B : Basis (m+k) n` of the
  augmented LP is given.  The kept rows are an arbitrary strictly increasing selection
  `sel : Fin kk → Fin k` (`StrictInc`); `Dropped B sel` is the hypothesis `hdrop`:
      ∀ r : Fin k, (∀ q, sel q ≠ r) → B.ss (Fin.natAdd m r) = .basic
  (every row not kept has a basic logical; the code keeps exactly the nonbasic ones, only
  `hdrop` is used).  `R.select sel` is the kept block, `P.extend (R.select sel) : LP (m+kk) n`
  the reduced LP, `B.restrict sel` the restricted basis, `restrictV v sel` the restriction of
  a vector over the m+k rows (multipliers y, logical values s).  No restriction to "the
  dropped rows are the last ones" is made except in D9(c), where it is asked.

  Results (proved as stated unless noted; hypotheses each really uses in brackets).
  * D1 `d1_nonsingular` — the restricted basis is nonsingular  [Nonsingular B, hdrop; `sel`
        need not be monotone or injective].  No determinant: a kernel vector of the reduced
        basis is extended by the dropped logicals' activities, supported on basic columns.
  * D2 `d2a_dropped_zero` [ZeroOnBasic, hdrop]; `d2c_reduced_costs` — same structural reduced
        costs, same multiplier on each remaining logical [y = 0 on the dropped rows, StrictInc];
        `d2b_zero_on_basic` [ZeroOnBasic, hdrop, StrictInc]; `d2d_unique` — uniqueness is
        carried over (as `e2_unique`) [huniq for B, StrictInc; hdrop not needed].
        Weaker than worded: uniqueness is NOT a consequence of `Nonsingular` in this model
        (`d2d_nonsingular_not_enough`: a basis with no basic column is nonsingular and every y
        is ZeroOnBasic); it would need a square basis and a rank argument, not done.
  * D3 REFUTED as worded for δ > 0: `d3_refuted_positive_delta` (δ = 1, a dropped basic
        logical with y = −1).  True: `d3_dual_feasible_of_zero` (any δ, y = 0 on the dropped
        rows), `d3_dual_feasible` (any δ, with ZeroOnBasic; no sign on δ),
        `d3_dual_feasible_nonpos` (δ ≤ 0, in particular δ = 0, DualFeasible alone).
  * D4 `d4_basic_solution` [nothing but BasicSolution], `d4_feasible` [PrimalFeasible],
        `d4_unique` [Nonsingular B, hdrop] — same x, restricted s, the only basic solution.
  * D5 `d5_same_objective` (rfl: the objective is the same expression), `d5_optimal`,
        `d5_same_optimum`, `d5b_bound` [BasicSolution, PrimalFeasible, DualFeasible 0, hdrop,
        StrictInc; neither ZeroOnBasic nor Nonsingular is needed].
  * D6 `d6_count`, `d6_square` — count(B.restrict sel) + (k − kk) = count B and kk ≤ k
        [hdrop, StrictInc]; m + k basic entries give m + kk.
  * D7 `d7_kept_row_needed` — min x, 0 ≤ x ≤ 10, cut x ≥ 2: logical nonbasic at the optimum
        (`¬ Dropped`), optimum 2; without the row 0 < 2 (both by `basis_optimal`).
  * D8 `d8_infeasible_basis` — 0 ≤ x ≤ 1, min −x, cut x ≥ 2, x at upper, logical basic: the
        basis is nonsingular and dual feasible, the rule drops the row, the augmented LP is
        infeasible, the reduced LP has optimum −1.  D1–D4 hold there (they never assume
        primal feasibility); D5 needs it.
  * D9 `d9a_tight_basic_dropped` (tight row, basic logical, dropped, optimum 2 kept);
        `d9b_nonbasic_zero_multiplier` (nonbasic logical, multiplier 0, removing it keeps the
        optimum 0: "kept" means "nonbasic", not "needed"); `d9c_castAdd_inc`,
        `d9c_round_trip` (dropped rows last: restrict then `Basis.extend` gives B back, index
        cast by `Nat.add_assoc`, `.basic` on the dropped logicals).

  Self-contained; core Lean only (no Mathlib); exact arithmetic over `Rat`.
-/

namespace DroppedCuts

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


/-! # Copied from ExtendedBasis.lean: uniqueness of a basic solution, optimality of a basis -/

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

/-! # Selections, the reduced LP, the restricted basis -/

variable {kk : Nat}

/-- `sel` strictly increasing: the kept rows in their order. -/
def StrictInc (sel : Fin kk → Fin k) : Prop := ∀ a b : Fin kk, a < b → sel a < sel b

theorem StrictInc.inj {sel : Fin kk → Fin k} (h : StrictInc sel) {a b : Fin kk}
    (e : sel a = sel b) : a = b := by
  apply Fin.ext
  rcases Nat.lt_trichotomy a.val b.val with hab | hab | hab
  · have h1 : (sel a).val < (sel b).val := h a b hab
    rw [e] at h1; exact absurd h1 (Nat.lt_irrefl _)
  · exact hab
  · have h1 : (sel b).val < (sel a).val := h b a hab
    rw [e] at h1; exact absurd h1 (Nat.lt_irrefl _)

/-- The kept rows: row q of the reduced block is row `sel q` of `R`. -/
def Rows.select (R : Rows k n) (sel : Fin kk → Fin k) : Rows kk n :=
  { G := fun q => R.G (sel q), gl := fun q => R.gl (sel q), gu := fun q => R.gu (sel q) }

/-- Restrict a vector over the m+k rows to the m old rows and the kept ones. -/
def restrictV {α : Type} (v : Fin (m + k) → α) (sel : Fin kk → Fin k) : Fin (m + kk) → α :=
  app (fun i => v (Fin.castAdd k i)) (fun q => v (Fin.natAdd m (sel q)))

@[simp] theorem restrictV_left {α : Type} (v : Fin (m + k) → α) (sel : Fin kk → Fin k)
    (i : Fin m) : restrictV v sel (Fin.castAdd kk i) = v (Fin.castAdd k i) := by
  simp [restrictV]
@[simp] theorem restrictV_right {α : Type} (v : Fin (m + k) → α) (sel : Fin kk → Fin k)
    (q : Fin kk) : restrictV v sel (Fin.natAdd m q) = v (Fin.natAdd m (sel q)) := by
  simp [restrictV]

/-- The restricted basis: same structurals, old logicals, kept logicals. -/
def Basis.restrict (B : Basis (m + k) n) (sel : Fin kk → Fin k) : Basis (m + kk) n :=
  { sx := B.sx, ss := restrictV B.ss sel }

/-- `hdrop`: every appended row that is not kept has a basic logical in B. -/
def Dropped (B : Basis (m + k) n) (sel : Fin kk → Fin k) : Prop :=
  ∀ r : Fin k, (∀ q, sel q ≠ r) → B.ss (Fin.natAdd m r) = Status.basic

theorem act_select (R : Rows k n) (sel : Fin kk → Fin k) (x : Fin n → Rat) (q : Fin kk) :
    act (R.select sel).G x q = act R.G x (sel q) := rfl

/-- The reindexing of a sum: a sum over the k appended rows whose terms vanish off the kept
rows equals the sum over the kept rows (needs `sel` injective; strictly increasing is used). -/
theorem sumN_select : ∀ (k : Nat) (f : Fin k → Rat) (kk : Nat) (sel : Fin kk → Fin k),
    StrictInc sel → (∀ r, (∀ q, sel q ≠ r) → f r = 0) →
    sumN k f = sumN kk (fun q => f (sel q))
  | 0, _, 0, _, _, _ => rfl
  | 0, _, _ + 1, sel, _, _ => (sel 0).elim0
  | k + 1, f, 0, _, _, hf => by
    have e : f = fun _ => 0 := funext fun r => hf r (fun q => q.elim0)
    rw [e, sumN_zero]; rfl
  | k + 1, f, kk + 1, sel, hsel, hf => by
    by_cases hl : (sel (Fin.last kk)).val = k
    · have hlt : ∀ q : Fin kk, (sel q.castSucc).val < k := fun q => by
        have h2 : (sel q.castSucc).val < (sel (Fin.last kk)).val :=
          hsel q.castSucc (Fin.last kk) (Fin.castSucc_lt_last q)
        omega
      have ih := sumN_select k (fun r => f r.castSucc) kk (fun q => ⟨(sel q.castSucc).val, hlt q⟩)
        (fun a b hab => hsel a.castSucc b.castSucc hab)
        (fun r hr => hf r.castSucc (fun q hq => by
          cases q using Fin.lastCases with
          | last => have := congrArg Fin.val hq; simp at this; omega
          | cast q' => exact hr q' (Fin.ext (by have := congrArg Fin.val hq; simpa using this))))
      have e1 : sel (Fin.last kk) = Fin.last k := Fin.ext (by simp [hl])
      show sumN k (fun i => f i.castSucc) + f (Fin.last k) =
        sumN kk (fun i => f (sel i.castSucc)) + f (sel (Fin.last kk))
      rw [ih, e1]
      rfl
    · have hle : ∀ q : Fin (kk + 1), (sel q).val ≤ (sel (Fin.last kk)).val := fun q => by
        by_cases hq : q.val = kk
        · have : q = Fin.last kk := Fin.ext hq
          rw [this]; exact Nat.le_refl _
        · have hq2 : q.val < kk := by have := q.isLt; omega
          exact Nat.le_of_lt (hsel q (Fin.last kk) hq2)
      have hlt : ∀ q, (sel q).val < k := fun q => by
        have := hle q; have := (sel (Fin.last kk)).isLt; omega
      have hfl : f (Fin.last k) = 0 := hf _ (fun q hq => by
        have := hlt q; rw [hq] at this; simp at this)
      have ih := sumN_select k (fun r => f r.castSucc) (kk + 1) (fun q => ⟨(sel q).val, hlt q⟩)
        (fun a b hab => hsel a b hab)
        (fun r hr => hf r.castSucc (fun q hq =>
          hr q (Fin.ext (by have := congrArg Fin.val hq; simpa using this))))
      show sumN k (fun i => f i.castSucc) + f (Fin.last k) = _
      rw [ih, hfl, Rat.add_zero]
      rfl

/-! # D1 -/

theorem d1_nonsingular (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hdrop : Dropped B sel) (h : Nonsingular (P.extend R) B) :
    Nonsingular (P.extend (R.select sel)) (B.restrict sel) := by
  intro vx vs hx hs heq
  have hkept : ∀ q, act R.G vx (sel q) = vs (Fin.natAdd m q) := fun q => by
    have := heq (Fin.natAdd m q); rw [act_extend_right, act_select] at this; grind
  let Vs : Fin (m + k) → Rat := app (fun i => vs (Fin.castAdd kk i)) (fun r => act R.G vx r)
  have hsupp : ∀ i, B.ss i ≠ .basic → Vs i = 0 := by
    intro i
    refine Fin.addCases (motive := fun i => B.ss i ≠ .basic → Vs i = 0)
      (fun i hi => ?_) (fun r hr => ?_) i
    · simp only [Vs, app_left]; apply hs; simpa [Basis.restrict] using hi
    · simp only [Vs, app_right]
      by_cases hex : ∃ q, sel q = r
      · obtain ⟨q, rfl⟩ := hex
        rw [hkept]; apply hs; simpa [Basis.restrict] using hr
      · exact absurd (hdrop r (fun q hq => hex ⟨q, hq⟩)) hr
  have heqb : ∀ i, act (P.extend R).A vx i - Vs i = 0 := by
    intro i
    refine Fin.addCases (motive := fun i => act (P.extend R).A vx i - Vs i = 0)
      (fun i => ?_) (fun r => ?_) i
    · rw [act_extend_left]; simp only [Vs, app_left]
      have := heq (Fin.castAdd kk i); rwa [act_extend_left] at this
    · rw [act_extend_right]; simp only [Vs, app_right]; grind
  have hbig := h vx Vs hx hsupp heqb
  refine ⟨hbig.1, fun i => ?_⟩
  refine Fin.addCases (motive := fun i => vs i = 0) (fun i => ?_) (fun q => ?_) i
  · have := hbig.2 (Fin.castAdd k i); simpa [Vs] using this
  · rw [← hkept]
    have e : vx = fun _ => 0 := funext hbig.1
    simp [act, e, sumN_zero]

/-! # D2 -/

/-- D2(a): under `ZeroOnBasic`, the multiplier of every dropped row is 0. -/
theorem d2a_dropped_zero (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hdrop : Dropped B sel) (y : Fin (m + k) → Rat)
    (h : ZeroOnBasic (P.extend R) B y) :
    ∀ r, (∀ q, sel q ≠ r) → y (Fin.natAdd m r) = 0 :=
  fun r hr => h.2 _ (hdrop r hr)

/-- D2(c): when y vanishes on the dropped rows, the restricted multipliers give every
structural the same reduced cost, and each remaining logical keeps its multiplier. -/
theorem d2c_reduced_costs (P : LP m n) (R : Rows k n) (sel : Fin kk → Fin k)
    (hsel : StrictInc sel) (y : Fin (m + k) → Rat)
    (hz : ∀ r, (∀ q, sel q ≠ r) → y (Fin.natAdd m r) = 0) :
    (∀ j, redX (P.extend (R.select sel)) (restrictV y sel) j = redX (P.extend R) y j) ∧
    (∀ i, restrictV y sel (Fin.castAdd kk i) = y (Fin.castAdd k i)) ∧
    (∀ q, restrictV y sel (Fin.natAdd m q) = y (Fin.natAdd m (sel q))) := by
  refine ⟨fun j => ?_, fun i => by simp, fun q => by simp⟩
  have hs := sumN_select k (fun r => R.G r j * y (Fin.natAdd m r)) kk sel hsel
    (fun r hr => by simp [hz r hr])
  simp only [redX, LP.extend]
  rw [sumN_split m kk, sumN_split m k]
  simp only [app_left, app_right, restrictV_left, restrictV_right]
  rw [hs]
  rfl

/-- D2(b): the restricted multipliers are `ZeroOnBasic` for the restricted basis. -/
theorem d2b_zero_on_basic (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hdrop : Dropped B sel) (hsel : StrictInc sel)
    (y : Fin (m + k) → Rat) (h : ZeroOnBasic (P.extend R) B y) :
    ZeroOnBasic (P.extend (R.select sel)) (B.restrict sel) (restrictV y sel) := by
  have hc := d2c_reduced_costs P R sel hsel y (d2a_dropped_zero P R B sel hdrop y h)
  refine ⟨fun j hj => ?_, fun i hi => ?_⟩
  · rw [hc.1]; exact h.1 j hj
  · refine Fin.addCases (motive := fun i => (B.restrict sel).ss i = .basic →
      restrictV y sel i = 0) (fun i hi => ?_) (fun q hq => ?_) i hi
    · simp [Basis.restrict] at hi; simp [h.2 _ hi]
    · simp [Basis.restrict] at hq; simp [h.2 _ hq]

/-- Lift multipliers of the reduced LP back to the m+k rows (0 on the dropped rows). -/
noncomputable def liftV (y' : Fin (m + kk) → Rat) (sel : Fin kk → Fin k) : Fin (m + k) → Rat :=
  app (fun i => y' (Fin.castAdd kk i))
    (fun r => @dite _ (∃ q, sel q = r) (Classical.propDecidable _)
      (fun h => y' (Fin.natAdd m (Classical.choose h))) (fun _ => 0))

theorem liftV_kept (y' : Fin (m + kk) → Rat) (sel : Fin kk → Fin k) (hsel : StrictInc sel)
    (q : Fin kk) : liftV y' sel (Fin.natAdd m (sel q)) = y' (Fin.natAdd m q) := by
  simp only [liftV, app_right]
  rw [dite_eq_left ⟨q, rfl⟩]
  have := hsel.inj (Classical.choose_spec (⟨q, rfl⟩ : ∃ q', sel q' = sel q))
  rw [this]

theorem liftV_dropped (y' : Fin (m + kk) → Rat) (sel : Fin kk → Fin k) (r : Fin k)
    (hr : ∀ q, sel q ≠ r) : liftV y' sel (Fin.natAdd m r) = 0 := by
  simp only [liftV, app_right]
  rw [dite_eq_right (fun ⟨q, hq⟩ => hr q hq)]

theorem restrict_liftV (y' : Fin (m + kk) → Rat) (sel : Fin kk → Fin k) (hsel : StrictInc sel) :
    restrictV (liftV y' sel) sel = y' := by
  funext i
  refine Fin.addCases (motive := fun i => restrictV (liftV y' sel) sel i = y' i)
    (fun i => by simp [liftV]) (fun q => ?_) i
  rw [restrictV_right, liftV_kept y' sel hsel]

/-- D2(d): if the multipliers of B that are `ZeroOnBasic` are unique (all equal to y), those
of the restricted basis are unique (all equal to the restriction of y).  Needs only `sel`
strictly increasing; `hdrop` is not used. -/
theorem d2d_unique (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hsel : StrictInc sel) (y : Fin (m + k) → Rat)
    (huniq : ∀ y', ZeroOnBasic (P.extend R) B y' → ∀ i, y' i = y i) :
    ∀ y', ZeroOnBasic (P.extend (R.select sel)) (B.restrict sel) y' →
      ∀ i, y' i = restrictV y sel i := by
  intro y' hy'
  let Y := liftV y' sel
  have hzY : ∀ r, (∀ q, sel q ≠ r) → Y (Fin.natAdd m r) = 0 :=
    fun r hr => liftV_dropped y' sel r hr
  have hc := d2c_reduced_costs P R sel hsel Y hzY
  have hrY : restrictV Y sel = y' := restrict_liftV y' sel hsel
  have hZ : ZeroOnBasic (P.extend R) B Y := by
    refine ⟨fun j hj => ?_, fun i hi => ?_⟩
    · rw [← hc.1, hrY]; exact hy'.1 j hj
    · refine Fin.addCases (motive := fun i => B.ss i = .basic → Y i = 0)
        (fun i hi => ?_) (fun r hr => ?_) i hi
      · simp only [Y, liftV, app_left]
        exact hy'.2 _ (by simpa [Basis.restrict] using hi)
      · by_cases hex : ∃ q, sel q = r
        · obtain ⟨q, rfl⟩ := hex
          simp only [Y]; rw [liftV_kept y' sel hsel]
          exact hy'.2 _ (by simpa [Basis.restrict] using hr)
        · exact hzY r (fun q hq => hex ⟨q, hq⟩)
  have e : Y = y := funext (huniq Y hZ)
  intro i
  rw [← hrY, e]

/-- `Nonsingular` alone does not make the `ZeroOnBasic` multipliers unique: with no basic
column (a "basis" that is not square) the condition is empty.  So D2(d) is stated as a
transfer of uniqueness (as `e2_unique` is), not as a consequence of `Nonsingular`. -/
def P1 : LP 1 1 :=
  { A := fun _ _ => 1, c := fun _ => 0, c0 := 0, xl := fun _ => some 0, xu := fun _ => some 1,
    rl := fun _ => some 0, ru := fun _ => some 1 }
def B1 : Basis 1 1 := { sx := fun _ => .atLower, ss := fun _ => .atLower }

theorem d2d_nonsingular_not_enough :
    Nonsingular P1 B1 ∧ ZeroOnBasic P1 B1 (fun _ => 0) ∧ ZeroOnBasic P1 B1 (fun _ => 1) := by
  refine ⟨fun vx vs hx hs _ => ⟨fun j => hx j (by simp [B1]), fun i => hs i (by simp [B1])⟩,
    ⟨fun j hj => by simp [B1] at hj, fun i hi => by simp [B1] at hi⟩,
    ⟨fun j hj => by simp [B1] at hj, fun i hi => by simp [B1] at hi⟩⟩

/-! # D3 -/

/-- D3, the core: if y vanishes on the dropped rows, dual feasibility within δ carries over,
for every δ (no sign condition on δ). -/
theorem d3_dual_feasible_of_zero (δ : Rat) (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hsel : StrictInc sel) (y : Fin (m + k) → Rat)
    (hz : ∀ r, (∀ q, sel q ≠ r) → y (Fin.natAdd m r) = 0)
    (h : DualFeasible δ (P.extend R) B y) :
    DualFeasible δ (P.extend (R.select sel)) (B.restrict sel) (restrictV y sel) := by
  have hc := d2c_reduced_costs P R sel hsel y hz
  refine ⟨fun j => ?_, fun i => ?_⟩
  · rw [hc.1]; exact h.1 j
  · refine Fin.addCases (motive := fun i => signOK δ ((P.extend (R.select sel)).rl i)
      ((P.extend (R.select sel)).ru i) ((B.restrict sel).ss i) (restrictV y sel i))
      (fun i => ?_) (fun q => ?_) i
    · simpa [LP.extend, Basis.restrict] using h.2 (Fin.castAdd k i)
    · simpa [LP.extend, Basis.restrict, Rows.select] using h.2 (Fin.natAdd m (sel q))

/-- D3 with `ZeroOnBasic`: for every δ. -/
theorem d3_dual_feasible (δ : Rat) (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hdrop : Dropped B sel) (hsel : StrictInc sel) (y : Fin (m + k) → Rat)
    (hzb : ZeroOnBasic (P.extend R) B y) (h : DualFeasible δ (P.extend R) B y) :
    DualFeasible δ (P.extend (R.select sel)) (B.restrict sel) (restrictV y sel) :=
  d3_dual_feasible_of_zero δ P R B sel hsel y (d2a_dropped_zero P R B sel hdrop y hzb) h

/-- D3 without `ZeroOnBasic`: for δ ≤ 0 (in particular the exact δ = 0), since then the
basic logicals of the dropped rows have |y| ≤ δ ≤ 0. -/
theorem d3_dual_feasible_nonpos (δ : Rat) (hδ : δ ≤ 0) (P : LP m n) (R : Rows k n)
    (B : Basis (m + k) n) (sel : Fin kk → Fin k) (hdrop : Dropped B sel) (hsel : StrictInc sel)
    (y : Fin (m + k) → Rat) (h : DualFeasible δ (P.extend R) B y) :
    DualFeasible δ (P.extend (R.select sel)) (B.restrict sel) (restrictV y sel) := by
  refine d3_dual_feasible_of_zero δ P R B sel hsel y (fun r hr => ?_) h
  have h1 := h.2 (Fin.natAdd m r)
  rw [hdrop r hr] at h1
  simp only [signOK, qabs] at h1
  split at h1 <;> grind

/-! # Helpers for the small examples (m = 0 old rows) -/

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  show 0 + f (Fin.last 0) = f 0
  rw [Rat.zero_add]; rfl

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  show (0 + f (Fin.last 0).castSucc) + f (Fin.last 1) = f 0 + f 1
  rw [Rat.zero_add]; rfl

theorem forall_zero_add {k : Nat} {p : Fin (0 + k) → Prop} (h : ∀ r, p (Fin.natAdd 0 r)) :
    ∀ i, p i :=
  fun i => Fin.addCases (motive := p) (fun a => a.elim0) h i

theorem fin2_cases {p : Fin 2 → Prop} (h0 : p 0) (h1 : p 1) : ∀ j, p j := by
  intro j
  rcases j with ⟨_ | _ | j, hj⟩
  · exact h0
  · exact h1
  · omega

theorem redX_extend_zero (P : LP 0 n) (R : Rows k n) (y : Fin (0 + k) → Rat) (j : Fin n) :
    redX (P.extend R) y j = P.c j - sumN k (fun r => R.G r j * y (Fin.natAdd 0 r)) := by
  simp only [redX, LP.extend]
  rw [sumN_split]
  simp only [app_right]
  show P.c j - (0 + _) = _
  rw [Rat.zero_add]

theorem extend_rl_right (P : LP m n) (R : Rows k n) (r : Fin k) :
    (P.extend R).rl (Fin.natAdd m r) = R.gl r := by simp [LP.extend]
theorem extend_ru_right (P : LP m n) (R : Rows k n) (r : Fin k) :
    (P.extend R).ru (Fin.natAdd m r) = R.gu r := by simp [LP.extend]

theorem inBounds_lower {a v : Rat} (h : a ≤ v) : inBounds (some a) none v :=
  ⟨fun a' ha => by cases ha; exact h, fun _ hb => by cases hb⟩
theorem inBounds_upper {b v : Rat} (h : v ≤ b) : inBounds none (some b) v :=
  ⟨fun _ ha => (by cases ha), fun b' hb => by cases hb; exact h⟩

/-- Keep none of the single appended row. -/
def sel0 : Fin 0 → Fin 1 := fun q => q.elim0
theorem sel0_inc : StrictInc sel0 := fun a _ _ => a.elim0

/-! # D3 refuted for δ > 0 without `ZeroOnBasic` -/

def P3 : LP 0 1 :=
  { A := fun i => i.elim0, c := fun _ => -2, c0 := 0, xl := fun _ => some 0, xu := fun _ => none,
    rl := fun i => i.elim0, ru := fun i => i.elim0 }
def R3 : Rows 1 1 := { G := fun _ _ => 1, gl := fun _ => none, gu := fun _ => none }
def B3 : Basis (0 + 1) 1 := { sx := fun _ => .atLower, ss := fun _ => .basic }
def y3 : Fin (0 + 1) → Rat := fun _ => -1

/-- D3 as worded ("for every δ" from `DualFeasible δ` alone) is false: at δ = 1 the dropped
basic logical carries y = −1 (|y| ≤ δ), and removing it moves the reduced cost of x from
−2 − (−1) = −1 (≥ −δ) to −2 (< −δ). -/
theorem d3_refuted_positive_delta :
    Dropped B3 sel0 ∧ StrictInc sel0 ∧ DualFeasible 1 (P3.extend R3) B3 y3 ∧
    ¬ DualFeasible 1 (P3.extend (R3.select sel0)) (B3.restrict sel0) (restrictV y3 sel0) := by
  refine ⟨fun _ _ => rfl, sel0_inc, ⟨fun j => ?_, forall_zero_add (fun r => ?_)⟩, fun h => ?_⟩
  · show isFixed _ _ ∨ -1 ≤ redX (P3.extend R3) y3 j
    rw [redX_extend_zero, sumN_one]
    right; simp only [P3, R3, y3]; grind
  · show qabs (-1) ≤ 1
    simp only [qabs]; grind
  · have h1 : isFixed (some 0) none ∨ -1 ≤ redX (P3.extend (R3.select sel0)) (restrictV y3 sel0) 0 :=
      h.1 0
    rw [redX_extend_zero] at h1
    rcases h1 with ⟨a, _, h2⟩ | h1
    · cases h2
    · simp only [P3] at h1
      have : sumN 0 (fun r => (R3.select sel0).G r 0 * restrictV y3 sel0 (Fin.natAdd 0 r)) = 0 :=
        rfl
      rw [this] at h1; grind

/-! # D4 -/

theorem d4_basic_solution (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (x : Fin n → Rat) (s : Fin (m + k) → Rat)
    (hb : BasicSolution (P.extend R) B x s) :
    BasicSolution (P.extend (R.select sel)) (B.restrict sel) x (restrictV s sel) := by
  refine ⟨hb.1, fun i => ?_, fun i => ?_⟩
  · refine Fin.addCases (motive := fun i => atStatus ((P.extend (R.select sel)).rl i)
      ((P.extend (R.select sel)).ru i) ((B.restrict sel).ss i) (restrictV s sel i))
      (fun i => ?_) (fun q => ?_) i
    · simpa [LP.extend, Basis.restrict] using hb.2.1 (Fin.castAdd k i)
    · simpa [LP.extend, Basis.restrict, Rows.select] using hb.2.1 (Fin.natAdd m (sel q))
  · refine Fin.addCases (motive := fun i =>
      act (P.extend (R.select sel)).A x i - restrictV s sel i = 0) (fun i => ?_) (fun q => ?_) i
    · rw [act_extend_left, restrictV_left]
      have := hb.2.2 (Fin.castAdd k i); rwa [act_extend_left] at this
    · rw [act_extend_right, act_select, restrictV_right]
      have := hb.2.2 (Fin.natAdd m (sel q)); rwa [act_extend_right] at this

theorem d4_feasible (P : LP m n) (R : Rows k n) (sel : Fin kk → Fin k) (x : Fin n → Rat)
    (s : Fin (m + k) → Rat) (hp : PrimalFeasible (P.extend R) x s) :
    PrimalFeasible (P.extend (R.select sel)) x (restrictV s sel) := by
  refine ⟨hp.1, fun i => ?_⟩
  refine Fin.addCases (motive := fun i => inBounds ((P.extend (R.select sel)).rl i)
    ((P.extend (R.select sel)).ru i) (restrictV s sel i)) (fun i => ?_) (fun q => ?_) i
  · simpa [LP.extend] using hp.2 (Fin.castAdd k i)
  · simpa [LP.extend, Rows.select] using hp.2 (Fin.natAdd m (sel q))

/-- D4: with B nonsingular and `hdrop`, the reduced basis has exactly one basic solution, the
restriction of (x, s): "the point of the reduced basis" is the same x. -/
theorem d4_unique (P : LP m n) (R : Rows k n) (B : Basis (m + k) n) (sel : Fin kk → Fin k)
    (hdrop : Dropped B sel) (hn : Nonsingular (P.extend R) B) (x : Fin n → Rat)
    (s : Fin (m + k) → Rat) (hb : BasicSolution (P.extend R) B x s)
    (x' : Fin n → Rat) (s' : Fin (m + kk) → Rat)
    (hb' : BasicSolution (P.extend (R.select sel)) (B.restrict sel) x' s') :
    (∀ j, x' j = x j) ∧ (∀ i, s' i = restrictV s sel i) :=
  basic_solution_unique _ _ (d1_nonsingular P R B sel hdrop hn)
    (d4_basic_solution P R B sel x s hb) hb'

/-! # D5 -/

/-- The objective is the same expression in the three LPs. -/
theorem d5_same_objective (P : LP m n) (R : Rows k n) (sel : Fin kk → Fin k) (z : Fin n → Rat) :
    obj (P.extend (R.select sel)) z = obj (P.extend R) z ∧ obj (P.extend R) z = obj P z :=
  ⟨rfl, rfl⟩

theorem d5_optimal (P : LP m n) (R : Rows k n) (B : Basis (m + k) n) (sel : Fin kk → Fin k)
    (hdrop : Dropped B sel) (hsel : StrictInc sel) (x : Fin n → Rat) (s : Fin (m + k) → Rat)
    (y : Fin (m + k) → Rat) (hb : BasicSolution (P.extend R) B x s)
    (hp : PrimalFeasible (P.extend R) x s) (hd : DualFeasible 0 (P.extend R) B y) :
    PrimalFeasible (P.extend (R.select sel)) x (act (P.extend (R.select sel)).A x) ∧
    ∀ z, PrimalFeasible (P.extend (R.select sel)) z (act (P.extend (R.select sel)).A z) →
      obj (P.extend (R.select sel)) x ≤ obj (P.extend (R.select sel)) z := by
  have hb' := d4_basic_solution P R B sel x s hb
  have hs : act (P.extend (R.select sel)).A x = restrictV s sel :=
    funext fun i => by have := hb'.2.2 i; grind
  refine ⟨by rw [hs]; exact d4_feasible P R sel x s hp, fun z hz => ?_⟩
  exact basis_optimal _ _ x _ _ hb'
    (d3_dual_feasible_nonpos 0 (Rat.le_refl) P R B sel hdrop hsel y hd) z hz

/-- D5: both LPs have the optimal value obj x, attained at the same x. -/
theorem d5_same_optimum (P : LP m n) (R : Rows k n) (B : Basis (m + k) n)
    (sel : Fin kk → Fin k) (hdrop : Dropped B sel) (hsel : StrictInc sel) (x : Fin n → Rat)
    (s : Fin (m + k) → Rat) (y : Fin (m + k) → Rat) (hb : BasicSolution (P.extend R) B x s)
    (hp : PrimalFeasible (P.extend R) x s) (hd : DualFeasible 0 (P.extend R) B y) :
    PrimalFeasible (P.extend R) x (act (P.extend R).A x) ∧
    (∀ z, PrimalFeasible (P.extend R) z (act (P.extend R).A z) →
      obj (P.extend R) x ≤ obj (P.extend R) z) ∧
    PrimalFeasible (P.extend (R.select sel)) x (act (P.extend (R.select sel)).A x) ∧
    (∀ z, PrimalFeasible (P.extend (R.select sel)) z (act (P.extend (R.select sel)).A z) →
      obj (P.extend (R.select sel)) x ≤ obj (P.extend (R.select sel)) z) ∧
    obj (P.extend (R.select sel)) x = obj (P.extend R) x := by
  have hs : act (P.extend R).A x = s := funext fun i => by have := hb.2.2 i; grind
  have h5 := d5_optimal P R B sel hdrop hsel x s y hb hp hd
  exact ⟨by rw [hs]; exact hp, fun z hz => basis_optimal _ _ x _ _ hb hd z hz, h5.1, h5.2, rfl⟩

/-- D5b: a lower bound of the augmented LP (the cut loop's bound) bounds the reduced LP. -/
theorem d5b_bound (P : LP m n) (R : Rows k n) (B : Basis (m + k) n) (sel : Fin kk → Fin k)
    (hdrop : Dropped B sel) (hsel : StrictInc sel) (x : Fin n → Rat) (s : Fin (m + k) → Rat)
    (y : Fin (m + k) → Rat) (hb : BasicSolution (P.extend R) B x s)
    (hp : PrimalFeasible (P.extend R) x s) (hd : DualFeasible 0 (P.extend R) B y) (b : Rat)
    (hbd : ∀ z, PrimalFeasible (P.extend R) z (act (P.extend R).A z) → b ≤ obj (P.extend R) z) :
    ∀ z, PrimalFeasible (P.extend (R.select sel)) z (act (P.extend (R.select sel)).A z) →
      b ≤ obj (P.extend (R.select sel)) z := by
  intro z hz
  have h5 := d5_same_optimum P R B sel hdrop hsel x s y hb hp hd
  have h1 := hbd x h5.1
  have h2 := h5.2.2.2.1 z hz
  rw [h5.2.2.2.2] at h2
  grind

/-! # D6 -/

/-- `natSum n f` is `f 0 + … + f (n-1)` over Nat. -/
def natSum : (n : Nat) → (Fin n → Nat) → Nat
  | 0, _ => 0
  | n + 1, f => natSum n (fun i => f i.castSucc) + f (Fin.last n)

theorem natSum_split (m : Nat) : ∀ (k : Nat) (f : Fin (m + k) → Nat),
    natSum (m + k) f = natSum m (fun i => f (Fin.castAdd k i)) + natSum k (fun r => f (Fin.natAdd m r))
  | 0, f => by show natSum m f = natSum m (fun i => f (Fin.castAdd 0 i)) + 0; rw [Nat.add_zero]; rfl
  | k + 1, f => by
    show natSum (m + k) (fun i => f i.castSucc) + f (Fin.last (m + k)) = _
    rw [natSum_split m k (fun i => f i.castSucc)]
    simp only [natSum]
    rw [Nat.add_assoc]; rfl

theorem natSum_one : ∀ k : Nat, natSum k (fun _ => 1) = k
  | 0 => rfl
  | k + 1 => by simp only [natSum]; rw [natSum_one k]

/-- The count over the appended rows: the dropped ones all count 1. -/
theorem natSum_select : ∀ (k : Nat) (f : Fin k → Nat) (kk : Nat) (sel : Fin kk → Fin k),
    StrictInc sel → (∀ r, (∀ q, sel q ≠ r) → f r = 1) →
    kk ≤ k ∧ natSum k f = natSum kk (fun q => f (sel q)) + (k - kk)
  | 0, _, 0, _, _, _ => ⟨Nat.le_refl _, rfl⟩
  | 0, _, _ + 1, sel, _, _ => (sel 0).elim0
  | k + 1, f, 0, _, _, hf => by
    have e : f = fun _ => 1 := funext fun r => hf r (fun q => q.elim0)
    rw [e, natSum_one]
    exact ⟨Nat.zero_le _, by show k + 1 = 0 + (k + 1 - 0); omega⟩
  | k + 1, f, kk + 1, sel, hsel, hf => by
    by_cases hl : (sel (Fin.last kk)).val = k
    · have hlt : ∀ q : Fin kk, (sel q.castSucc).val < k := fun q => by
        have h2 : (sel q.castSucc).val < (sel (Fin.last kk)).val :=
          hsel q.castSucc (Fin.last kk) (Fin.castSucc_lt_last q)
        omega
      have ih := natSum_select k (fun r => f r.castSucc) kk (fun q => ⟨(sel q.castSucc).val, hlt q⟩)
        (fun a b hab => hsel a.castSucc b.castSucc hab)
        (fun r hr => hf r.castSucc (fun q hq => by
          cases q using Fin.lastCases with
          | last => have := congrArg Fin.val hq; simp at this; omega
          | cast q' => exact hr q' (Fin.ext (by have := congrArg Fin.val hq; simpa using this))))
      have e1 : sel (Fin.last kk) = Fin.last k := Fin.ext (by simp [hl])
      have e2 : (fun q => f (⟨(sel q.castSucc).val, hlt q⟩ : Fin k).castSucc) =
          (fun q => f (sel q.castSucc)) := rfl
      rw [e2] at ih
      show kk + 1 ≤ k + 1 ∧ natSum k (fun i => f i.castSucc) + f (Fin.last k) =
        natSum kk (fun i => f (sel i.castSucc)) + f (sel (Fin.last kk)) + (k + 1 - (kk + 1))
      rw [ih.2, e1]
      have := ih.1
      exact ⟨by omega, by omega⟩
    · have hle : ∀ q : Fin (kk + 1), (sel q).val ≤ (sel (Fin.last kk)).val := fun q => by
        by_cases hq : q.val = kk
        · have : q = Fin.last kk := Fin.ext hq
          rw [this]; exact Nat.le_refl _
        · have hq2 : q.val < kk := by have := q.isLt; omega
          exact Nat.le_of_lt (hsel q (Fin.last kk) hq2)
      have hlt : ∀ q, (sel q).val < k := fun q => by
        have := hle q; have := (sel (Fin.last kk)).isLt; omega
      have hfl : f (Fin.last k) = 1 := hf _ (fun q hq => by
        have := hlt q; rw [hq] at this; simp at this)
      have ih := natSum_select k (fun r => f r.castSucc) (kk + 1) (fun q => ⟨(sel q).val, hlt q⟩)
        (fun a b hab => hsel a b hab)
        (fun r hr => hf r.castSucc (fun q hq =>
          hr q (Fin.ext (by have := congrArg Fin.val hq; simpa using this))))
      have e2 : (fun q => f (⟨(sel q).val, hlt q⟩ : Fin k).castSucc) = (fun q => f (sel q)) := rfl
      rw [e2] at ih
      show kk + 1 ≤ k + 1 ∧ natSum k (fun i => f i.castSucc) + f (Fin.last k) = _
      rw [ih.2, hfl]
      have := ih.1
      exact ⟨by omega, by omega⟩

/-- 1 for a basic entry, 0 otherwise. -/
def ind (st : Status) : Nat := if st = .basic then 1 else 0

/-- Number of basic entries of a basis: structurals plus logicals. -/
def Basis.count (B : Basis m n) : Nat :=
  natSum n (fun j => ind (B.sx j)) + natSum m (fun i => ind (B.ss i))

/-- D6: removing exactly the dropped logicals (all basic, by `hdrop`) removes k − kk basic
entries; needs `sel` strictly increasing (so k − kk is the number of dropped rows). -/
theorem d6_count (B : Basis (m + k) n) (sel : Fin kk → Fin k) (hdrop : Dropped B sel)
    (hsel : StrictInc sel) : kk ≤ k ∧ (B.restrict sel).count + (k - kk) = B.count := by
  have h := natSum_select k (fun r => ind (B.ss (Fin.natAdd m r))) kk sel hsel
    (fun r hr => by simp [ind, hdrop r hr])
  refine ⟨h.1, ?_⟩
  simp only [Basis.count, Basis.restrict]
  rw [natSum_split m kk, natSum_split m k]
  simp only [restrictV_left, restrictV_right]
  rw [h.2]
  omega

/-- D6, the code's wording: B with m + k basic entries gives a basis with m + kk. -/
theorem d6_square (B : Basis (m + k) n) (sel : Fin kk → Fin k) (hdrop : Dropped B sel)
    (hsel : StrictInc sel) (h : B.count = m + k) : (B.restrict sel).count = m + kk := by
  have := d6_count B sel hdrop hsel
  omega

/-! # D7 -/

/-- min x, 0 ≤ x ≤ 10; the appended row x ≥ 2. -/
def P7 : LP 0 1 :=
  { A := fun i => i.elim0, c := fun _ => 1, c0 := 0, xl := fun _ => some 0, xu := fun _ => some 10,
    rl := fun i => i.elim0, ru := fun i => i.elim0 }
def R7 : Rows 1 1 := { G := fun _ _ => 1, gl := fun _ => some 2, gu := fun _ => none }
/-- x basic, the row's logical nonbasic at its lower bound 2. -/
def B7 : Basis (0 + 1) 1 := { sx := fun _ => .basic, ss := fun _ => .atLower }
def x7 : Fin 1 → Rat := fun _ => 2
def s7 : Fin (0 + 1) → Rat := fun _ => 2
def y7 : Fin (0 + 1) → Rat := fun _ => 1
/-- The LP without the row: x at its lower bound 0. -/
def B7s : Basis (0 + 0) 1 := { sx := fun _ => .atLower, ss := fun i => i.elim0 }
def x7s : Fin 1 → Rat := fun _ => 0
def e0 : Fin (0 + 0) → Rat := fun i => i.elim0

theorem d7_big_basic : BasicSolution (P7.extend R7) B7 x7 s7 := by
  refine ⟨fun _ => trivial, forall_zero_add (fun r => ?_), forall_zero_add (fun r => ?_)⟩
  · show (P7.extend R7).rl (Fin.natAdd 0 r) = some 2
    rw [extend_rl_right]; rfl
  · rw [act_extend_right]; simp only [act, sumN_one, R7, x7, s7]; grind

theorem d7_big_dual : DualFeasible 0 (P7.extend R7) B7 y7 := by
  refine ⟨fun j => ?_, forall_zero_add (fun r => ?_)⟩
  · show qabs (redX (P7.extend R7) y7 j) ≤ 0
    rw [redX_extend_zero, sumN_one]; simp only [P7, R7, y7, qabs]; grind
  · show isFixed _ _ ∨ -0 ≤ y7 (Fin.natAdd 0 r)
    right; simp only [y7]; grind

theorem d7_small_basic : BasicSolution (P7.extend (R7.select sel0)) B7s x7s e0 :=
  ⟨fun _ => rfl, fun i => i.elim0, fun i => i.elim0⟩

theorem d7_small_dual : DualFeasible 0 (P7.extend (R7.select sel0)) B7s e0 := by
  refine ⟨fun j => ?_, fun i => i.elim0⟩
  show isFixed _ _ ∨ -0 ≤ redX (P7.extend (R7.select sel0)) e0 j
  rw [redX_extend_zero]
  right
  have : sumN 0 (fun r => (R7.select sel0).G r j * e0 (Fin.natAdd 0 r)) = 0 := rfl
  rw [this]; simp only [P7]; grind

/-- D7: the appended row's logical is nonbasic at the optimum (so the rule keeps it, and
`hdrop` fails for dropping it); the augmented optimum is 2, the optimum without the row is
0 < 2.  Both optima by `basis_optimal`. -/
theorem d7_kept_row_needed :
    B7.ss (Fin.natAdd 0 0) = .atLower ∧ ¬ Dropped B7 sel0 ∧
    PrimalFeasible (P7.extend R7) x7 (act (P7.extend R7).A x7) ∧ obj (P7.extend R7) x7 = 2 ∧
    (∀ z, PrimalFeasible (P7.extend R7) z (act (P7.extend R7).A z) →
      2 ≤ obj (P7.extend R7) z) ∧
    PrimalFeasible (P7.extend (R7.select sel0)) x7s (act (P7.extend (R7.select sel0)).A x7s) ∧
    obj (P7.extend (R7.select sel0)) x7s = 0 ∧
    (∀ z, PrimalFeasible (P7.extend (R7.select sel0)) z (act (P7.extend (R7.select sel0)).A z) →
      0 ≤ obj (P7.extend (R7.select sel0)) z) ∧
    obj (P7.extend (R7.select sel0)) x7s < obj (P7.extend R7) x7 := by
  have hobj : obj (P7.extend R7) x7 = 2 := by
    simp only [obj, sumN_one, LP.extend, P7, x7]; grind
  have hobjs : obj (P7.extend (R7.select sel0)) x7s = 0 := by
    simp only [obj, sumN_one, LP.extend, P7, x7s]; grind
  have hact : act (P7.extend R7).A x7 = s7 := funext fun i => by
    have := d7_big_basic.2.2 i; grind
  refine ⟨rfl, fun h => ?_, ?_, hobj, fun z hz => ?_, ?_, hobjs, fun z hz => ?_, ?_⟩
  · have := h 0 (fun q => q.elim0); simp [B7] at this
  · rw [hact]
    refine ⟨fun j => ⟨fun a ha => ?_, fun b hb => ?_⟩, forall_zero_add (fun r => ?_)⟩
    · simp [LP.extend, P7] at ha; subst ha; simp only [x7]; grind
    · simp [LP.extend, P7] at hb; subst hb; simp only [x7]; grind
    · rw [extend_rl_right, extend_ru_right]
      exact inBounds_lower (show (2 : Rat) ≤ 2 by grind)
  · rw [← hobj]; exact basis_optimal _ _ _ _ _ d7_big_basic d7_big_dual z hz
  · refine ⟨fun j => ⟨fun a ha => ?_, fun b hb => ?_⟩, fun i => i.elim0⟩
    · simp [LP.extend, P7] at ha; subst ha; simp only [x7s]; grind
    · simp [LP.extend, P7] at hb; subst hb; simp only [x7s]; grind
  · rw [← hobjs]; exact basis_optimal _ _ _ _ _ d7_small_basic d7_small_dual z hz
  · rw [hobj, hobjs]; grind

/-! # D8 -/

/-- min −x, 0 ≤ x ≤ 1; the appended row x ≥ 2. -/
def P8 : LP 0 1 :=
  { A := fun i => i.elim0, c := fun _ => -1, c0 := 0, xl := fun _ => some 0, xu := fun _ => some 1,
    rl := fun i => i.elim0, ru := fun i => i.elim0 }
def R8 : Rows 1 1 := { G := fun _ _ => 1, gl := fun _ => some 2, gu := fun _ => none }
/-- x nonbasic at its upper bound 1, the row's logical basic (value 1 < 2: violated). -/
def B8 : Basis (0 + 1) 1 := { sx := fun _ => .atUpper, ss := fun _ => .basic }
def x8 : Fin 1 → Rat := fun _ => 1
def s8 : Fin (0 + 1) → Rat := fun _ => 1
def y8 : Fin (0 + 1) → Rat := fun _ => 0

/-- D8: a nonsingular, dual feasible (δ = 0) basis of the augmented LP whose basic solution
is not primal feasible; the appended row's logical is basic, so the rule drops it; the
augmented LP has no feasible point, the reduced LP has the optimum −1 at x = 1 (proved
through D3, D4 and `basis_optimal`: D1–D4 apply, D5's conclusion does not). -/
theorem d8_infeasible_basis :
    Dropped B8 sel0 ∧ Nonsingular (P8.extend R8) B8 ∧ BasicSolution (P8.extend R8) B8 x8 s8 ∧
    ZeroOnBasic (P8.extend R8) B8 y8 ∧ DualFeasible 0 (P8.extend R8) B8 y8 ∧
    ¬ PrimalFeasible (P8.extend R8) x8 s8 ∧
    (∀ z, ¬ PrimalFeasible (P8.extend R8) z (act (P8.extend R8).A z)) ∧
    Nonsingular (P8.extend (R8.select sel0)) (B8.restrict sel0) ∧
    PrimalFeasible (P8.extend (R8.select sel0)) x8 (act (P8.extend (R8.select sel0)).A x8) ∧
    (∀ z, PrimalFeasible (P8.extend (R8.select sel0)) z (act (P8.extend (R8.select sel0)).A z) →
      obj (P8.extend (R8.select sel0)) x8 ≤ obj (P8.extend (R8.select sel0)) z) ∧
    obj (P8.extend (R8.select sel0)) x8 = -1 := by
  have hdrop : Dropped B8 sel0 := fun _ _ => rfl
  have hn : Nonsingular (P8.extend R8) B8 := by
    intro vx vs hx _ heq
    have hvx : ∀ j, vx j = 0 := fun j => hx j (by simp [B8])
    refine ⟨hvx, forall_zero_add (fun r => ?_)⟩
    have := heq (Fin.natAdd 0 r)
    rw [act_extend_right] at this
    simp only [act, sumN_one, R8, hvx] at this; grind
  have hb : BasicSolution (P8.extend R8) B8 x8 s8 := by
    refine ⟨fun _ => rfl, fun _ => trivial, forall_zero_add (fun r => ?_)⟩
    rw [act_extend_right]; simp only [act, sumN_one, R8, x8, s8]; grind
  have hz : ZeroOnBasic (P8.extend R8) B8 y8 :=
    ⟨fun j hj => by simp [B8] at hj, fun _ _ => rfl⟩
  have hd : DualFeasible 0 (P8.extend R8) B8 y8 := by
    refine ⟨fun j => ?_, fun i => ?_⟩
    · show isFixed _ _ ∨ redX (P8.extend R8) y8 j ≤ 0
      rw [redX_extend_zero, sumN_one]; right; simp only [P8, R8, y8]; grind
    · show qabs (y8 i) ≤ 0
      simp only [y8, qabs]; grind
  have hinf : ∀ z, ¬ PrimalFeasible (P8.extend R8) z (act (P8.extend R8).A z) := by
    intro z h
    have h1 := (h.1 0).2 1 rfl
    have h2 := (h.2 (Fin.natAdd 0 0)).1 2 rfl
    rw [act_extend_right] at h2
    simp only [act, sumN_one, R8] at h2
    grind
  have hb' := d4_basic_solution P8 R8 B8 sel0 x8 s8 hb
  have hd' := d3_dual_feasible 0 P8 R8 B8 sel0 hdrop sel0_inc y8 hz hd
  have hfs : PrimalFeasible (P8.extend (R8.select sel0)) x8
      (act (P8.extend (R8.select sel0)).A x8) := by
    refine ⟨fun j => ⟨fun a ha => ?_, fun b hb => ?_⟩, fun i => i.elim0⟩
    · simp [LP.extend, P8] at ha; subst ha; simp only [x8]; grind
    · simp [LP.extend, P8] at hb; subst hb; simp only [x8]; grind
  refine ⟨hdrop, hn, hb, hz, hd, fun h => ?_, hinf, d1_nonsingular P8 R8 B8 sel0 hdrop hn, hfs,
    fun z hz' => basis_optimal _ _ _ _ _ hb' hd' z hz', ?_⟩
  · have h2 := (h.2 (Fin.natAdd 0 0)).1 2 rfl
    simp only [s8] at h2; grind
  · simp only [obj, sumN_one, LP.extend, P8, x8]; grind

/-! # D9 -/

/-- (a) min x, 2 ≤ x ≤ 10; the appended row x ≥ 2, tight at the optimum, logical basic. -/
def P9 : LP 0 1 :=
  { A := fun i => i.elim0, c := fun _ => 1, c0 := 0, xl := fun _ => some 2, xu := fun _ => some 10,
    rl := fun i => i.elim0, ru := fun i => i.elim0 }
def R9 : Rows 1 1 := { G := fun _ _ => 1, gl := fun _ => some 2, gu := fun _ => none }
def B9 : Basis (0 + 1) 1 := { sx := fun _ => .atLower, ss := fun _ => .basic }
def x9 : Fin 1 → Rat := fun _ => 2
def s9 : Fin (0 + 1) → Rat := fun _ => 2
def y9 : Fin (0 + 1) → Rat := fun _ => 0

theorem d9a_tight_basic_dropped :
    B9.ss (Fin.natAdd 0 0) = .basic ∧ act R9.G x9 0 = 2 ∧ R9.gl 0 = some 2 ∧
    Dropped B9 sel0 ∧ obj (P9.extend R9) x9 = 2 ∧
    (∀ z, PrimalFeasible (P9.extend R9) z (act (P9.extend R9).A z) →
      obj (P9.extend R9) x9 ≤ obj (P9.extend R9) z) ∧
    PrimalFeasible (P9.extend (R9.select sel0)) x9 (act (P9.extend (R9.select sel0)).A x9) ∧
    (∀ z, PrimalFeasible (P9.extend (R9.select sel0)) z (act (P9.extend (R9.select sel0)).A z) →
      obj (P9.extend (R9.select sel0)) x9 ≤ obj (P9.extend (R9.select sel0)) z) ∧
    obj (P9.extend (R9.select sel0)) x9 = 2 := by
  have hdrop : Dropped B9 sel0 := fun _ _ => rfl
  have hact : act R9.G x9 0 = 2 := by simp only [act, sumN_one, R9, x9]; grind
  have hb : BasicSolution (P9.extend R9) B9 x9 s9 := by
    refine ⟨fun _ => rfl, fun _ => trivial, forall_zero_add (fun r => ?_)⟩
    rw [act_extend_right]; simp only [act, sumN_one, R9, x9, s9]; grind
  have hp : PrimalFeasible (P9.extend R9) x9 s9 := by
    refine ⟨fun j => ⟨fun a ha => ?_, fun b hb => ?_⟩, forall_zero_add (fun r => ?_)⟩
    · simp [LP.extend, P9] at ha; subst ha; simp only [x9]; grind
    · simp [LP.extend, P9] at hb; subst hb; simp only [x9]; grind
    · rw [extend_rl_right, extend_ru_right]
      exact inBounds_lower (show (2 : Rat) ≤ 2 by grind)
  have hd : DualFeasible 0 (P9.extend R9) B9 y9 := by
    refine ⟨fun j => ?_, fun i => ?_⟩
    · show isFixed _ _ ∨ -0 ≤ redX (P9.extend R9) y9 j
      rw [redX_extend_zero, sumN_one]; right; simp only [P9, R9, y9]; grind
    · show qabs (y9 i) ≤ 0
      simp only [y9, qabs]; grind
  have h5 := d5_same_optimum P9 R9 B9 sel0 hdrop sel0_inc x9 s9 y9 hb hp hd
  have hobj : obj (P9.extend R9) x9 = 2 := by
    simp only [obj, sumN_one, LP.extend, P9, x9]; grind
  exact ⟨rfl, hact, rfl, hdrop, hobj, h5.2.1, h5.2.2.1, h5.2.2.2.1, by rw [h5.2.2.2.2, hobj]⟩

/-- (b) min x₀, 0 ≤ x₀, x₁ ≤ 10; the appended row x₁ ≤ 5, logical nonbasic at 5 with
multiplier 0 (x₁ basic, reduced cost 0 − 1·y = 0). -/
def P9b : LP 0 2 :=
  { A := fun i => i.elim0, c := fun j => if j = 0 then 1 else 0, c0 := 0,
    xl := fun _ => some 0, xu := fun _ => some 10, rl := fun i => i.elim0, ru := fun i => i.elim0 }
def R9b : Rows 1 2 :=
  { G := fun _ j => if j = 0 then 0 else 1, gl := fun _ => none, gu := fun _ => some 5 }
def B9b : Basis (0 + 1) 2 :=
  { sx := fun j => if j = 0 then .atLower else .basic, ss := fun _ => .atUpper }
def x9b : Fin 2 → Rat := fun j => if j = 0 then 0 else 5
def s9b : Fin (0 + 1) → Rat := fun _ => 5
def y9b : Fin (0 + 1) → Rat := fun _ => 0

theorem d9b_nonbasic_zero_multiplier :
    B9b.ss (Fin.natAdd 0 0) = .atUpper ∧ y9b (Fin.natAdd 0 0) = 0 ∧ ¬ Dropped B9b sel0 ∧
    BasicSolution (P9b.extend R9b) B9b x9b s9b ∧ DualFeasible 0 (P9b.extend R9b) B9b y9b ∧
    PrimalFeasible (P9b.extend R9b) x9b (act (P9b.extend R9b).A x9b) ∧
    obj (P9b.extend R9b) x9b = 0 ∧
    (∀ z, PrimalFeasible (P9b.extend R9b) z (act (P9b.extend R9b).A z) →
      0 ≤ obj (P9b.extend R9b) z) ∧
    PrimalFeasible (P9b.extend (R9b.select sel0)) x9b (act (P9b.extend (R9b.select sel0)).A x9b) ∧
    obj (P9b.extend (R9b.select sel0)) x9b = 0 ∧
    (∀ z, PrimalFeasible (P9b.extend (R9b.select sel0)) z
      (act (P9b.extend (R9b.select sel0)).A z) → 0 ≤ obj (P9b.extend (R9b.select sel0)) z) := by
  have hb : BasicSolution (P9b.extend R9b) B9b x9b s9b := by
    refine ⟨fin2_cases ?_ ?_, forall_zero_add (fun r => ?_), forall_zero_add (fun r => ?_)⟩
    · show (P9b.extend R9b).xl 0 = some (x9b 0)
      simp [LP.extend, P9b, x9b]
    · exact trivial
    · show (P9b.extend R9b).ru (Fin.natAdd 0 r) = some 5
      rw [extend_ru_right]; rfl
    · rw [act_extend_right]; simp only [act, sumN_two, R9b, x9b, s9b]; simp; grind
  have hd : DualFeasible 0 (P9b.extend R9b) B9b y9b := by
    refine ⟨fin2_cases ?_ ?_, forall_zero_add (fun r => ?_)⟩
    · show isFixed _ _ ∨ -0 ≤ redX (P9b.extend R9b) y9b 0
      rw [redX_extend_zero, sumN_one]; right; simp [P9b, R9b, y9b]; grind
    · show qabs (redX (P9b.extend R9b) y9b 1) ≤ 0
      rw [redX_extend_zero, sumN_one]; simp [P9b, R9b, y9b, qabs]; split <;> grind
    · show isFixed _ _ ∨ y9b (Fin.natAdd 0 r) ≤ 0
      right; simp [y9b]
  have hcol : ∀ j, inBounds ((P9b.extend R9b).xl j) ((P9b.extend R9b).xu j) (x9b j) := by
    refine fin2_cases ⟨fun a ha => ?_, fun b hb => ?_⟩ ⟨fun a ha => ?_, fun b hb => ?_⟩
    · simp [LP.extend, P9b] at ha; subst ha; simp [x9b]
    · simp [LP.extend, P9b] at hb; subst hb; simp [x9b]; grind
    · simp [LP.extend, P9b] at ha; subst ha; simp [x9b]; grind
    · simp [LP.extend, P9b] at hb; subst hb; simp [x9b]; grind
  have hact : act (P9b.extend R9b).A x9b = s9b := funext fun i => by have := hb.2.2 i; grind
  have hp : PrimalFeasible (P9b.extend R9b) x9b (act (P9b.extend R9b).A x9b) := by
    rw [hact]
    refine ⟨hcol, forall_zero_add (fun r => ?_)⟩
    rw [extend_rl_right, extend_ru_right]
    exact inBounds_upper (show (5 : Rat) ≤ 5 by grind)
  have hobj : ∀ {m' : Nat} (P' : LP m' 2) (z : Fin 2 → Rat), P'.c = P9b.c → P'.c0 = 0 →
      obj P' z = z 0 := by
    intro m' P' z hc hc0
    simp only [obj, sumN_two, hc, hc0, P9b]; simp; grind
  have hlow : ∀ {m' : Nat} (P' : LP m' 2) (z : Fin 2 → Rat), P'.c = P9b.c → P'.c0 = 0 →
      P'.xl 0 = some 0 → inBounds (P'.xl 0) (P'.xu 0) (z 0) → 0 ≤ obj P' z := by
    intro m' P' z hc hc0 hl hz
    rw [hobj P' z hc hc0]; exact hz.1 0 hl
  refine ⟨rfl, rfl, fun h => ?_, hb, hd, hp, hobj _ _ rfl rfl, fun z hz => ?_,
    ⟨hcol, fun i => i.elim0⟩, hobj _ _ rfl rfl, fun z hz => ?_⟩
  · have := h 0 (fun q => q.elim0); simp [B9b] at this
  · exact hlow _ z rfl rfl rfl (hz.1 0)
  · exact hlow _ z rfl rfl rfl (hz.1 0)

/-- (c) The round trip when the dropped rows are the last d (kept: `Fin.castAdd d`): restrict,
then `Basis.extend d`, gives back B's statuses everywhere (index cast by associativity);
on the dropped logicals they are `.basic` in both, by `hdrop`. -/
theorem d9c_castAdd_inc (d : Nat) : StrictInc (Fin.castAdd d : Fin kk → Fin (kk + d)) :=
  fun _ _ h => h

theorem d9c_round_trip {d : Nat} (B : Basis (m + (kk + d)) n)
    (hdrop : Dropped B (Fin.castAdd d : Fin kk → Fin (kk + d))) :
    (∀ j, ((B.restrict (Fin.castAdd d)).extend d).sx j = B.sx j) ∧
    (∀ r : Fin d, ((B.restrict (Fin.castAdd d)).extend d).ss (Fin.natAdd (m + kk) r) = .basic) ∧
    ∀ i : Fin (m + (kk + d)),
      ((B.restrict (Fin.castAdd d)).extend d).ss (Fin.cast (Nat.add_assoc m kk d).symm i) =
        B.ss i := by
  refine ⟨fun _ => rfl, fun r => by simp [Basis.extend], fun i => ?_⟩
  refine Fin.addCases (motive := fun i =>
    ((B.restrict (Fin.castAdd d)).extend d).ss (Fin.cast (Nat.add_assoc m kk d).symm i) = B.ss i)
    (fun a => ?_) (fun b => ?_) i
  · have e : Fin.cast (Nat.add_assoc m kk d).symm (Fin.castAdd (kk + d) a) =
        Fin.castAdd d (Fin.castAdd kk a) := Fin.ext rfl
    rw [e]; simp [Basis.extend, Basis.restrict]
  · refine Fin.addCases (motive := fun b =>
      ((B.restrict (Fin.castAdd d)).extend d).ss
        (Fin.cast (Nat.add_assoc m kk d).symm (Fin.natAdd m b)) = B.ss (Fin.natAdd m b))
      (fun q => ?_) (fun r => ?_) b
    · have e : Fin.cast (Nat.add_assoc m kk d).symm (Fin.natAdd m (Fin.castAdd d q)) =
          Fin.castAdd d (Fin.natAdd m q) := Fin.ext rfl
      rw [e]; simp [Basis.extend, Basis.restrict]
    · have e : Fin.cast (Nat.add_assoc m kk d).symm (Fin.natAdd m (Fin.natAdd kk r)) =
          Fin.natAdd (m + kk) r := Fin.ext (by simp; omega)
      rw [e]
      have hb := hdrop (Fin.natAdd kk r) (fun q hq => by
        have := congrArg Fin.val hq; simp at this; have := q.isLt; omega)
      rw [hb]; simp [Basis.extend]

end DroppedCuts

#print axioms DroppedCuts.d1_nonsingular
#print axioms DroppedCuts.sumN_select
#print axioms DroppedCuts.d2a_dropped_zero
#print axioms DroppedCuts.d2b_zero_on_basic
#print axioms DroppedCuts.d2c_reduced_costs
#print axioms DroppedCuts.d2d_unique
#print axioms DroppedCuts.d2d_nonsingular_not_enough
#print axioms DroppedCuts.d3_dual_feasible_of_zero
#print axioms DroppedCuts.d3_dual_feasible
#print axioms DroppedCuts.d3_dual_feasible_nonpos
#print axioms DroppedCuts.d3_refuted_positive_delta
#print axioms DroppedCuts.d4_basic_solution
#print axioms DroppedCuts.d4_feasible
#print axioms DroppedCuts.d4_unique
#print axioms DroppedCuts.d5_same_objective
#print axioms DroppedCuts.d5_optimal
#print axioms DroppedCuts.d5_same_optimum
#print axioms DroppedCuts.d5b_bound
#print axioms DroppedCuts.natSum_select
#print axioms DroppedCuts.d6_count
#print axioms DroppedCuts.d6_square
#print axioms DroppedCuts.d7_kept_row_needed
#print axioms DroppedCuts.d8_infeasible_basis
#print axioms DroppedCuts.d9a_tight_basic_dropped
#print axioms DroppedCuts.d9b_nonbasic_zero_multiplier
#print axioms DroppedCuts.d9c_castAdd_inc
#print axioms DroppedCuts.d9c_round_trip
