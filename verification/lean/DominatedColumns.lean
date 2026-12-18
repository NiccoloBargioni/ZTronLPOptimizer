/-
  DominatedColumns.lean — exact-arithmetic mathematics behind presolve rule P4 of
  SPECIFICATION-v0.2.md §7.2: dominated columns by dual fixing.

  Everything here is over `Rat`; there is no floating point and there are no tolerances.
  Core Lean only (no Mathlib, nothing imported).  Check with:  lean DominatedColumns.lean

  Encoding.
  * A problem `P : LP m n`: `m` rows, `n` columns, `A : Fin m → Fin n → Rat`, costs `c`,
    row bounds `rl ru : Fin m → Option Rat`, column bounds `xl xu : Fin n → Option Rat`
    (`none` = infinite).  minimize `obj P x = dot c x` subject to
    `rl_i ≤ act P x i ≤ ru_i` (`act P x i = dot (A i) x`) and `xl_j ≤ x_j ≤ xu_j`.
  * `Within1 lo hi t`: every present bound holds.  `InBox P x`: all column bounds hold.
    `Feasible P x`: `InBox` and every row within its bounds.
  * `setv x j v`: `x` with entry `j` replaced by `v`.
  * `NoDownLock P j`: ∀ i, (A_ij > 0 → rl_i = none) ∧ (A_ij < 0 → ru_i = none).
    `NoUpLock P j`:   ∀ i, (A_ij > 0 → ru_i = none) ∧ (A_ij < 0 → rl_i = none).
  * `Optimal P x`: feasible and `obj P x ≤ obj P z` for every feasible `z`.
    `Unbounded P`: every `B` is beaten by a feasible point.
  * Duals `y : Fin m → Rat`; reduced cost `rc P y j = c_j − Σ_i A_ij·y_i` (`d_j`).
  * `RowSign P y`: ∀ i, (rl_i = none → y_i ≤ 0) ∧ (ru_i = none → y_i ≥ 0), two independent
    implications (so a free row, both `none`, gets y_i = 0).
    `RowSignByKind P y` is the other reading, by kind: only-upper ⇒ ≤ 0, only-lower ⇒ ≥ 0,
    anything else (boxed, ranged, FREE) unconstrained.
  * `RowCompl P x y`: ∀ i, (y_i > 0 → rl_i = some (act x i)) ∧ (y_i < 0 → ru_i = some (act x i)).
  * `ColComplAt P x y k`: (d_k > 0 → xl_k = some x_k) ∧ (d_k < 0 → xu_k = some x_k).  This is
    the column sign rule: at lower (only) ⇒ d ≥ 0, at upper (only) ⇒ d ≤ 0, strictly between
    ⇒ d = 0, at both ends of a fixed column ⇒ either sign.
  * `KKT P x y`: Feasible ∧ RowSign ∧ RowCompl ∧ ColComplAt for every column.
  * The reduced problem of S8, `dropCol P j l`, is encoded on the SAME index set: column j's
    entries and cost are set to 0 and its bounds to `none` (a free empty column, which no
    condition constrains: `dropCol_col_j_vacuous`); the rows are shifted,
    `rl'_i = rl_i − A_ij·l`, `ru'_i = ru_i − A_ij·l` (`Option.map`); the objective constant
    is `c_j·l` (`dropCol_objective`).  S8's hypotheses on columns are asked only for k ≠ j.
  * `IntegralOn I x`: ∀ k ∈ I, x_k is an integer.  `MFeasible P I x`: Feasible ∧ IntegralOn.
  * S10: `Relaxes P Q`: Q has the same A, c, xl, xu; every row side of Q is that of P or is
    `none`, and a side made `none` is redundant in P: it holds at every point of P's box.

  Map: statement → status.
  * S1  `lower_keeps_feasible` — proved as worded (`move_down_keeps_feasible`: any v with
        xl_j ≤ v ≤ x_j).
  * S2  `lower_cost_exact`, `lower_cost_le` — proved as worded.
  * S3  (a) `fixed_optimum_is_optimum`, (b) `optimum_with_lower`, (c) `feasible_iff_with_lower`
        — proved as worded.
  * S4  `raise_keeps_feasible`, `raise_cost_exact`, `raise_cost_le`,
        `fixed_optimum_is_optimum_up`, `optimum_with_upper`, `feasible_iff_with_upper`
        — proved as worded (mirror).
  * S5  `rc_ge_cost_of_no_down_lock`, `rc_le_cost_of_no_up_lock` — proved as worded; the
        sign rule as worded (two implications) forces y_i = 0 on a free row
        (`row_sign_free_row`).  Read by kind (a free row unconstrained) S5 is FALSE:
        `rc_by_kind_counterexample` (one free row, A = [1], c = 0, y = 1: d = −1 < 0 = c).
  * S6  `improves_forever`, `improves_forever_unbounded`, `improves_forever_no_optimum`, and
        the mirror `improves_forever_up`, `improves_forever_up_unbounded`,
        `improves_forever_up_no_optimum` — proved as worded.
  * S7  `set_integral` — proved as worded.  The ceiling claim is PROVED both ways:
        fixing at ⌈l⌉ is right (`ceil_lower_keeps_mfeasible`, `ceil_optimum_with_lower`,
        any integer column, any l) and fixing at l is wrong (`fix_at_fractional_l_wrong`:
        n = 1, no rows, c = 1, x ≥ 1/2 integer: no integral point has x = 1/2, the problem
        is feasible, and x = 1 = ⌈1/2⌉ is optimal, `fix_at_ceil_right`).
  * S8  as worded is FALSE: `postsolve_counterexample` (n = 1, no rows, xl = 1, xu = 0: the
        reduced problem has a point satisfying all conditions, the original has no feasible
        point at all).  Nearest true form, adding l ≤ xu_j (the column's own bounds
        consistent): `postsolve_nothing_to_repair` — proved, with column j at its lower bound
        and d_j ≥ 0.  Weak duality `kkt_optimal` — proved (any problem, any x, y).  Together:
        `postsolve_optimal`.  `RowSign` is not needed by weak duality (`RowCompl` implies it,
        `compl_implies_sign`).  Mirror (upper bound), adding xl_j ≤ u:
        `postsolve_nothing_to_repair_up` (column j at its upper bound, d_j ≤ 0) and
        `postsolve_optimal_up` — proved; no mirror counterexample is stated in this file.
  * S9  `both_bounds_keep_optimum`, `both_bounds_fixed_optimum` — proved as worded.
  * S10 `relax_same_feasible`, `relax_same_optimal`, `relax_same_unbounded` — proved; S1–S3
        through P°: `relax_lower_keeps_feasible`, `relax_fixed_optimum_is_optimum`,
        `relax_optimum_with_lower`, `relax_feasible_iff_with_lower`; S8's conditions:
        `relax_keeps_kkt` (KKT for P° ⇒ KKT for P with the same y).  S6 through P°:
        `relax_improves_forever_unbounded` — YES, P is unbounded too.  And in the S6 case the
        relaxation cannot have unlocked j at all: `relax_no_down_lock_of_free_lower`
        (xl_j = none and a nonempty box ⇒ no side of a row with A_ij ≠ 0 that locks j
        downwards is redundant, so NoDownLock P° j ⇒ NoDownLock P j); mirror
        `relax_no_up_lock_of_free_upper`.
-/

namespace DominatedColumns

/-! ## Sums (copied from DualPhaseOne.lean) -/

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

theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

theorem sumN_congr {n : Nat} {f g : Fin n → Rat} (h : ∀ j, f j = g j) : sumN n f = sumN n g := by
  have : f = g := funext h
  rw [this]

theorem sumN_neg (n : Nat) (f : Fin n → Rat) :
    sumN n (fun j => -(f j)) = -(sumN n f) := by
  have h := sumN_mul n (-1) f
  have e : (fun j => -(f j)) = (fun j => (-1) * f j) := by funext j; grind
  rw [e, h]; grind

theorem sumN_nonneg (n : Nat) (f : Fin n → Rat) (h : ∀ j, 0 ≤ f j) : 0 ≤ sumN n f := by
  have := sumN_le n (fun _ => 0) f h
  rw [sumN_zero] at this
  exact this

/-- A sum with one nonzero term. -/
theorem sumN_single : ∀ (n : Nat) (j : Fin n) (q : Rat),
    sumN n (fun k => if k = j then q else 0) = q := by
  intro n
  induction n with
  | zero => intro j; exact j.elim0
  | succ n ih =>
    intro j q
    simp only [sumN]
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · have e : (fun i : Fin n => if i.castSucc = k.castSucc then q else (0 : Rat)) =
          (fun i => if i = k then q else 0) := by
        funext i; simp [Fin.castSucc_inj]
      have hne : ¬ (Fin.last n = k.castSucc) := by
        have := Fin.castSucc_lt_last k
        intro h; rw [h] at this; exact Fin.lt_irrefl _ this
      rw [e, ih k q]; simp [hne]; grind
    · have e : (fun i : Fin n => if i.castSucc = Fin.last n then q else (0 : Rat)) =
          (fun _ => 0) := by
        funext i
        have := Fin.castSucc_lt_last i
        have hne : ¬ (i.castSucc = Fin.last n) := by
          intro h; rw [h] at this; exact Fin.lt_irrefl _ this
        simp [hne]
      rw [e, sumN_zero]; simp; grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

/-! ## The problem -/

structure LP (m n : Nat) where
  A : Fin m → Fin n → Rat
  c : Fin n → Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat

/-- `t` lies within the (optional) bounds `lo`, `hi`. -/
def Within1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (∀ l, lo = some l → l ≤ t) ∧ (∀ u, hi = some u → t ≤ u)

variable {m n : Nat}

/-- Row activity `(A·x)_i`. -/
def act (P : LP m n) (x : Fin n → Rat) (i : Fin m) : Rat := dot (P.A i) x

/-- Objective `c·x`. -/
def obj (P : LP m n) (x : Fin n → Rat) : Rat := dot P.c x

def InBox (P : LP m n) (x : Fin n → Rat) : Prop := ∀ j, Within1 (P.xl j) (P.xu j) (x j)

def Feasible (P : LP m n) (x : Fin n → Rat) : Prop :=
  (∀ i, Within1 (P.rl i) (P.ru i) (act P x i)) ∧ InBox P x

/-- `x` with entry `j` replaced by `v`. -/
def setv (x : Fin n → Rat) (j : Fin n) (v : Rat) : Fin n → Rat :=
  fun k => if k = j then v else x k

def NoDownLock (P : LP m n) (j : Fin n) : Prop :=
  ∀ i, (0 < P.A i j → P.rl i = none) ∧ (P.A i j < 0 → P.ru i = none)

def NoUpLock (P : LP m n) (j : Fin n) : Prop :=
  ∀ i, (0 < P.A i j → P.ru i = none) ∧ (P.A i j < 0 → P.rl i = none)

def Optimal (P : LP m n) (x : Fin n → Rat) : Prop :=
  Feasible P x ∧ ∀ z, Feasible P z → obj P x ≤ obj P z

def Unbounded (P : LP m n) : Prop := ∀ B : Rat, ∃ z, Feasible P z ∧ obj P z < B

/-- Reduced cost `d_j = c_j − Σ_i A_ij·y_i`. -/
def rc (P : LP m n) (y : Fin m → Rat) (j : Fin n) : Rat :=
  P.c j - sumN m (fun i => P.A i j * y i)

def RowSign (P : LP m n) (y : Fin m → Rat) : Prop :=
  ∀ i, (P.rl i = none → y i ≤ 0) ∧ (P.ru i = none → 0 ≤ y i)

/-- The sign rule read by row kind: a free row unconstrained. -/
def RowSignByKind (P : LP m n) (y : Fin m → Rat) : Prop :=
  ∀ i, (P.rl i = none → P.ru i ≠ none → y i ≤ 0) ∧ (P.ru i = none → P.rl i ≠ none → 0 ≤ y i)

def RowCompl (P : LP m n) (x : Fin n → Rat) (y : Fin m → Rat) : Prop :=
  ∀ i, (0 < y i → P.rl i = some (act P x i)) ∧ (y i < 0 → P.ru i = some (act P x i))

def ColComplAt (P : LP m n) (x : Fin n → Rat) (y : Fin m → Rat) (k : Fin n) : Prop :=
  (0 < rc P y k → P.xl k = some (x k)) ∧ (rc P y k < 0 → P.xu k = some (x k))

def KKT (P : LP m n) (x : Fin n → Rat) (y : Fin m → Rat) : Prop :=
  Feasible P x ∧ RowSign P y ∧ RowCompl P x y ∧ ∀ k, ColComplAt P x y k

/-! ## One entry changed -/

theorem dot_setv (a x : Fin n → Rat) (j : Fin n) (v : Rat) :
    dot a (setv x j v) = dot a x + a j * (v - x j) := by
  unfold dot
  have e : (fun k => a k * setv x j v k) =
      (fun k => a k * x k + (if k = j then a j * (v - x j) else 0)) := by
    funext k
    unfold setv
    by_cases h : k = j
    · subst h; simp; grind
    · simp [h]; grind
  rw [e, sumN_add, sumN_single]

theorem act_setv (P : LP m n) (x : Fin n → Rat) (j : Fin n) (v : Rat) (i : Fin m) :
    act P (setv x j v) i = act P x i + P.A i j * (v - x j) := dot_setv _ _ _ _

theorem setv_self (x : Fin n → Rat) (j : Fin n) (v : Rat) : setv x j v j = v := by
  simp [setv]

theorem setv_other (x : Fin n → Rat) (j k : Fin n) (v : Rat) (h : k ≠ j) :
    setv x j v k = x k := by
  simp [setv, h]

/-! ## S1, S2, S3: lowering -/

/-- Moving x_j down to any v ≥ xl_j keeps feasibility when nothing locks j downwards. -/
theorem move_down_keeps_feasible (P : LP m n) (j : Fin n) (x : Fin n → Rat) (v : Rat)
    (hl : NoDownLock P j) (hf : Feasible P x) (hv : v ≤ x j)
    (hlo : ∀ l, P.xl j = some l → l ≤ v) : Feasible P (setv x j v) := by
  obtain ⟨hr, hb⟩ := hf
  refine ⟨fun i => ?_, fun k => ?_⟩
  · rw [act_setv]
    obtain ⟨h1, h2⟩ := hr i
    obtain ⟨l1, l2⟩ := hl i
    have hd : v - x j ≤ 0 := by grind
    refine ⟨fun r hr' => ?_, fun u hu => ?_⟩
    · have := h1 r hr'
      by_cases hp : 0 < P.A i j
      · rw [l1 hp] at hr'; cases hr'
      · have : P.A i j * (v - x j) ≥ 0 := by
          have := Rat.mul_nonneg (show 0 ≤ -P.A i j by grind) (show 0 ≤ -(v - x j) by grind)
          grind
        grind
    · have := h2 u hu
      by_cases hp : P.A i j < 0
      · rw [l2 hp] at hu; cases hu
      · have : P.A i j * (v - x j) ≤ 0 := by
          have := Rat.mul_nonneg (show 0 ≤ P.A i j by grind) (show 0 ≤ -(v - x j) by grind)
          grind
        grind
  · by_cases hk : k = j
    · subst hk
      rw [setv_self]
      obtain ⟨b1, b2⟩ := hb k
      exact ⟨hlo, fun u hu => by have := b2 u hu; grind⟩
    · rw [setv_other _ _ _ _ hk]; exact hb k

/-- S1. -/
theorem lower_keeps_feasible (P : LP m n) (j : Fin n) (x : Fin n → Rat) (l : Rat)
    (hl : NoDownLock P j) (hxl : P.xl j = some l) (hf : Feasible P x) :
    Feasible P (setv x j l) := by
  have hv : l ≤ x j := (hf.2 j).1 l hxl
  refine move_down_keeps_feasible P j x l hl hf hv ?_
  intro l' h; rw [hxl] at h; cases h; exact Rat.le_refl

/-- S2, exact form. -/
theorem lower_cost_exact (P : LP m n) (j : Fin n) (x : Fin n → Rat) (l : Rat) :
    obj P (setv x j l) = obj P x - P.c j * (x j - l) := by
  unfold obj; rw [dot_setv]; grind

/-- S2. -/
theorem lower_cost_le (P : LP m n) (j : Fin n) (x : Fin n → Rat) (l : Rat)
    (hc : 0 ≤ P.c j) (hle : l ≤ x j) : obj P (setv x j l) ≤ obj P x := by
  rw [lower_cost_exact]
  have := Rat.mul_nonneg hc (show 0 ≤ x j - l by grind)
  grind

/-- S3 (a). -/
theorem fixed_optimum_is_optimum (P : LP m n) (j : Fin n) (l : Rat) (xs : Fin n → Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hopt : ∀ z, Feasible P z → z j = l → obj P xs ≤ obj P z) :
    ∀ z, Feasible P z → obj P xs ≤ obj P z := by
  intro z hz
  have h1 := hopt (setv z j l) (lower_keeps_feasible P j z l hl hxl hz) (setv_self _ _ _)
  have h2 := lower_cost_le P j z l hc ((hz.2 j).1 l hxl)
  grind

/-- S3 (b). -/
theorem optimum_with_lower (P : LP m n) (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l) :
    (∃ x, Optimal P x) → ∃ x, Optimal P x ∧ x j = l := by
  rintro ⟨x, hf, ho⟩
  refine ⟨setv x j l, ⟨lower_keeps_feasible P j x l hl hxl hf, fun z hz => ?_⟩, setv_self _ _ _⟩
  have h2 := lower_cost_le P j x l hc ((hf.2 j).1 l hxl)
  have := ho z hz
  grind

/-- S3 (c). -/
theorem feasible_iff_with_lower (P : LP m n) (j : Fin n) (l : Rat)
    (hl : NoDownLock P j) (hxl : P.xl j = some l) :
    (∃ x, Feasible P x) ↔ ∃ x, Feasible P x ∧ x j = l := by
  constructor
  · rintro ⟨x, hf⟩; exact ⟨setv x j l, lower_keeps_feasible P j x l hl hxl hf, setv_self _ _ _⟩
  · rintro ⟨x, hf, _⟩; exact ⟨x, hf⟩

/-! ## S4: raising (mirror) -/

theorem move_up_keeps_feasible (P : LP m n) (j : Fin n) (x : Fin n → Rat) (v : Rat)
    (hl : NoUpLock P j) (hf : Feasible P x) (hv : x j ≤ v)
    (hhi : ∀ u, P.xu j = some u → v ≤ u) : Feasible P (setv x j v) := by
  obtain ⟨hr, hb⟩ := hf
  refine ⟨fun i => ?_, fun k => ?_⟩
  · rw [act_setv]
    obtain ⟨h1, h2⟩ := hr i
    obtain ⟨l1, l2⟩ := hl i
    refine ⟨fun r hr' => ?_, fun u hu => ?_⟩
    · have := h1 r hr'
      by_cases hp : P.A i j < 0
      · rw [l2 hp] at hr'; cases hr'
      · have := Rat.mul_nonneg (show 0 ≤ P.A i j by grind) (show 0 ≤ v - x j by grind)
        grind
    · have := h2 u hu
      by_cases hp : 0 < P.A i j
      · rw [l1 hp] at hu; cases hu
      · have := Rat.mul_nonneg (show 0 ≤ -P.A i j by grind) (show 0 ≤ v - x j by grind)
        grind
  · by_cases hk : k = j
    · subst hk
      rw [setv_self]
      obtain ⟨b1, b2⟩ := hb k
      exact ⟨fun l hl' => by have := b1 l hl'; grind, hhi⟩
    · rw [setv_other _ _ _ _ hk]; exact hb k

theorem raise_keeps_feasible (P : LP m n) (j : Fin n) (x : Fin n → Rat) (u : Rat)
    (hl : NoUpLock P j) (hxu : P.xu j = some u) (hf : Feasible P x) :
    Feasible P (setv x j u) := by
  have hv : x j ≤ u := (hf.2 j).2 u hxu
  refine move_up_keeps_feasible P j x u hl hf hv ?_
  intro u' h; rw [hxu] at h; cases h; exact Rat.le_refl

theorem raise_cost_exact (P : LP m n) (j : Fin n) (x : Fin n → Rat) (u : Rat) :
    obj P (setv x j u) = obj P x + P.c j * (u - x j) := by
  unfold obj; rw [dot_setv]

theorem raise_cost_le (P : LP m n) (j : Fin n) (x : Fin n → Rat) (u : Rat)
    (hc : P.c j ≤ 0) (hle : x j ≤ u) : obj P (setv x j u) ≤ obj P x := by
  rw [raise_cost_exact]
  have := Rat.mul_nonneg (show 0 ≤ -P.c j by grind) (show 0 ≤ u - x j by grind)
  grind

theorem fixed_optimum_is_optimum_up (P : LP m n) (j : Fin n) (u : Rat) (xs : Fin n → Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hopt : ∀ z, Feasible P z → z j = u → obj P xs ≤ obj P z) :
    ∀ z, Feasible P z → obj P xs ≤ obj P z := by
  intro z hz
  have h1 := hopt (setv z j u) (raise_keeps_feasible P j z u hl hxu hz) (setv_self _ _ _)
  have h2 := raise_cost_le P j z u hc ((hz.2 j).2 u hxu)
  grind

theorem optimum_with_upper (P : LP m n) (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u) :
    (∃ x, Optimal P x) → ∃ x, Optimal P x ∧ x j = u := by
  rintro ⟨x, hf, ho⟩
  refine ⟨setv x j u, ⟨raise_keeps_feasible P j x u hl hxu hf, fun z hz => ?_⟩, setv_self _ _ _⟩
  have h2 := raise_cost_le P j x u hc ((hf.2 j).2 u hxu)
  have := ho z hz
  grind

theorem feasible_iff_with_upper (P : LP m n) (j : Fin n) (u : Rat)
    (hl : NoUpLock P j) (hxu : P.xu j = some u) :
    (∃ x, Feasible P x) ↔ ∃ x, Feasible P x ∧ x j = u := by
  constructor
  · rintro ⟨x, hf⟩; exact ⟨setv x j u, raise_keeps_feasible P j x u hl hxu hf, setv_self _ _ _⟩
  · rintro ⟨x, hf, _⟩; exact ⟨x, hf⟩

/-! ## S5: the reduced cost -/

theorem rc_ge_cost_of_no_down_lock (P : LP m n) (j : Fin n) (y : Fin m → Rat)
    (hs : RowSign P y) (hl : NoDownLock P j) : P.c j ≤ rc P y j := by
  unfold rc
  have : sumN m (fun i => P.A i j * y i) ≤ sumN m (fun _ => 0) := by
    apply sumN_le
    intro i
    obtain ⟨s1, s2⟩ := hs i
    obtain ⟨l1, l2⟩ := hl i
    by_cases hp : 0 < P.A i j
    · have := s1 (l1 hp)
      have := Rat.mul_nonneg (show 0 ≤ P.A i j by grind) (show 0 ≤ -y i by grind)
      grind
    · by_cases hq : P.A i j < 0
      · have := s2 (l2 hq)
        have := Rat.mul_nonneg (show 0 ≤ -P.A i j by grind) (show 0 ≤ y i by grind)
        grind
      · have : P.A i j = 0 := by grind
        rw [this]; grind
  rw [sumN_zero] at this
  grind

theorem rc_le_cost_of_no_up_lock (P : LP m n) (j : Fin n) (y : Fin m → Rat)
    (hs : RowSign P y) (hl : NoUpLock P j) : rc P y j ≤ P.c j := by
  unfold rc
  have : sumN m (fun _ => 0) ≤ sumN m (fun i => P.A i j * y i) := by
    apply sumN_le
    intro i
    obtain ⟨s1, s2⟩ := hs i
    obtain ⟨l1, l2⟩ := hl i
    by_cases hp : 0 < P.A i j
    · have := s2 (l1 hp)
      have := Rat.mul_nonneg (show 0 ≤ P.A i j by grind) (show 0 ≤ y i by grind)
      grind
    · by_cases hq : P.A i j < 0
      · have := s1 (l2 hq)
        have := Rat.mul_nonneg (show 0 ≤ -P.A i j by grind) (show 0 ≤ -y i by grind)
        grind
      · have : P.A i j = 0 := by grind
        rw [this]; grind
  rw [sumN_zero] at this
  grind

/-- The sign rule as worded gives y_i = 0 on a free row. -/
theorem row_sign_free_row (P : LP m n) (y : Fin m → Rat) (hs : RowSign P y) (i : Fin m)
    (h1 : P.rl i = none) (h2 : P.ru i = none) : y i = 0 := by
  have := (hs i).1 h1
  have := (hs i).2 h2
  grind

/-- One free row, one column: A = [1], c = 0, no bounds. -/
def freeRowLP : LP 1 1 where
  A := fun _ _ => 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => none
  xl := fun _ => none
  xu := fun _ => none

/-- S5 read by kind is FALSE: y = 1 on the free row passes the by-kind rule, j has no lock,
    and d_j = −1 < 0 = c_j. -/
theorem rc_by_kind_counterexample :
    RowSignByKind freeRowLP (fun _ => 1) ∧ NoDownLock freeRowLP 0 ∧ NoUpLock freeRowLP 0 ∧
    rc freeRowLP (fun _ => 1) 0 = -1 ∧ ¬ (freeRowLP.c 0 ≤ rc freeRowLP (fun _ => 1) 0) := by
  have hrc : rc freeRowLP (fun _ => 1) 0 = -1 := by
    simp [rc, freeRowLP, sumN]; grind
  refine ⟨fun i => ⟨fun _ h => (h rfl).elim, fun _ h => (h rfl).elim⟩,
    fun i => ⟨fun _ => rfl, fun _ => rfl⟩, fun i => ⟨fun _ => rfl, fun _ => rfl⟩, hrc, ?_⟩
  rw [hrc]; simp [freeRowLP]; grind

/-! ## S6: improves forever -/

theorem improves_forever (P : LP m n) (j : Fin n) (x : Fin n → Rat) (t : Rat)
    (hl : NoDownLock P j) (hxl : P.xl j = none) (hf : Feasible P x) (ht : 0 ≤ t) :
    Feasible P (setv x j (x j - t)) ∧ obj P (setv x j (x j - t)) = obj P x - t * P.c j := by
  refine ⟨move_down_keeps_feasible P j x (x j - t) hl hf (by grind) ?_, ?_⟩
  · intro l h; rw [hxl] at h; cases h
  · rw [lower_cost_exact]; grind

theorem improves_forever_unbounded (P : LP m n) (j : Fin n) (x : Fin n → Rat)
    (hc : 0 < P.c j) (hl : NoDownLock P j) (hxl : P.xl j = none) (hf : Feasible P x) :
    Unbounded P := by
  intro B
  by_cases hB : obj P x < B
  · exact ⟨x, hf, hB⟩
  · let t := (obj P x - B + 1) / P.c j
    have htc : t * P.c j = obj P x - B + 1 := by
      show (obj P x - B + 1) / P.c j * P.c j = _
      grind
    have ht : 0 ≤ t := by
      show 0 ≤ (obj P x - B + 1) / P.c j
      have : 0 ≤ (obj P x - B + 1) * (P.c j)⁻¹ :=
        Rat.mul_nonneg (by grind) (Rat.le_of_lt (Rat.inv_pos.mpr hc))
      rw [Rat.div_def]; exact this
    obtain ⟨h1, h2⟩ := improves_forever P j x t hl hxl hf ht
    exact ⟨_, h1, by rw [h2]; grind⟩

theorem unbounded_no_optimum (P : LP m n) (h : Unbounded P) : ¬ ∃ x, Optimal P x := by
  rintro ⟨x, _, ho⟩
  obtain ⟨z, hz, hlt⟩ := h (obj P x)
  have := ho z hz
  grind

theorem improves_forever_no_optimum (P : LP m n) (j : Fin n)
    (hc : 0 < P.c j) (hl : NoDownLock P j) (hxl : P.xl j = none) :
    ¬ ∃ x, Optimal P x := by
  rintro ⟨x, hx⟩
  exact unbounded_no_optimum P (improves_forever_unbounded P j x hc hl hxl hx.1) ⟨x, hx⟩

theorem improves_forever_up (P : LP m n) (j : Fin n) (x : Fin n → Rat) (t : Rat)
    (hl : NoUpLock P j) (hxu : P.xu j = none) (hf : Feasible P x) (ht : 0 ≤ t) :
    Feasible P (setv x j (x j + t)) ∧ obj P (setv x j (x j + t)) = obj P x + t * P.c j := by
  refine ⟨move_up_keeps_feasible P j x (x j + t) hl hf (by grind) ?_, ?_⟩
  · intro u h; rw [hxu] at h; cases h
  · rw [raise_cost_exact]; grind

theorem improves_forever_up_unbounded (P : LP m n) (j : Fin n) (x : Fin n → Rat)
    (hc : P.c j < 0) (hl : NoUpLock P j) (hxu : P.xu j = none) (hf : Feasible P x) :
    Unbounded P := by
  intro B
  by_cases hB : obj P x < B
  · exact ⟨x, hf, hB⟩
  · let t := (obj P x - B + 1) / (-P.c j)
    have htc : t * (-P.c j) = obj P x - B + 1 := by
      show (obj P x - B + 1) / (-P.c j) * (-P.c j) = _
      grind
    have ht : 0 ≤ t := by
      show 0 ≤ (obj P x - B + 1) / (-P.c j)
      have : 0 ≤ (obj P x - B + 1) * (-P.c j)⁻¹ :=
        Rat.mul_nonneg (by grind) (Rat.le_of_lt (Rat.inv_pos.mpr (by grind)))
      rw [Rat.div_def]; exact this
    obtain ⟨h1, h2⟩ := improves_forever_up P j x t hl hxu hf ht
    exact ⟨_, h1, by rw [h2]; grind⟩

theorem improves_forever_up_no_optimum (P : LP m n) (j : Fin n)
    (hc : P.c j < 0) (hl : NoUpLock P j) (hxu : P.xu j = none) :
    ¬ ∃ x, Optimal P x := by
  rintro ⟨x, hx⟩
  exact unbounded_no_optimum P (improves_forever_up_unbounded P j x hc hl hxu hx.1) ⟨x, hx⟩

theorem div_mul_back (a c : Rat) (hc : 0 < c) : a / c * c = a := by grind

theorem div_nonneg' (a c : Rat) (ha : 0 ≤ a) (hc : 0 < c) : 0 ≤ a / c := by
  have : 0 ≤ a * c⁻¹ := Rat.mul_nonneg ha (Rat.le_of_lt (Rat.inv_pos.mpr hc))
  rw [Rat.div_def]; exact this

/-! ## S7: integer columns -/

def IntegralOn (I : Fin n → Prop) (x : Fin n → Rat) : Prop := ∀ k, I k → ∃ z : Int, x k = z

def MFeasible (P : LP m n) (I : Fin n → Prop) (x : Fin n → Rat) : Prop :=
  Feasible P x ∧ IntegralOn I x

def MOptimal (P : LP m n) (I : Fin n → Prop) (x : Fin n → Rat) : Prop :=
  MFeasible P I x ∧ ∀ z, MFeasible P I z → obj P x ≤ obj P z

theorem set_integral (I : Fin n → Prop) (x : Fin n → Rat) (j : Fin n) (l : Int)
    (h : IntegralOn I x) : IntegralOn I (setv x j (l : Rat)) := by
  intro k hk
  by_cases hkj : k = j
  · subst hkj; exact ⟨l, setv_self _ _ _⟩
  · rw [setv_other _ _ _ _ hkj]; exact h k hk

/-- Every integral feasible value of an integer column is ≥ ⌈l⌉. -/
theorem ceil_le_integral (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat) (x : Fin n → Rat)
    (hI : I j) (hxl : P.xl j = some l) (hf : MFeasible P I x) :
    ((Rat.ceil l : Int) : Rat) ≤ x j := by
  obtain ⟨z, hz⟩ := hf.2 j hI
  have h1 : l ≤ x j := (hf.1.2 j).1 l hxl
  rw [hz] at h1 ⊢
  exact Rat.intCast_le_intCast.mpr (Rat.ceil_le_iff.mpr h1)

theorem ceil_lower_keeps_mfeasible (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (x : Fin n → Rat) (hI : I j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hf : MFeasible P I x) : MFeasible P I (setv x j ((Rat.ceil l : Int) : Rat)) := by
  refine ⟨move_down_keeps_feasible P j x _ hl hf.1 (ceil_le_integral P I j l x hI hxl hf) ?_,
    set_integral I x j _ hf.2⟩
  intro l' h; rw [hxl] at h; cases h; exact Rat.le_ceil

theorem ceil_optimum_with_lower (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hI : I j) (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l) :
    (∃ x, MOptimal P I x) → ∃ x, MOptimal P I x ∧ x j = ((Rat.ceil l : Int) : Rat) := by
  rintro ⟨x, hf, ho⟩
  refine ⟨_, ⟨ceil_lower_keeps_mfeasible P I j l x hI hl hxl hf, fun z hz => ?_⟩,
    setv_self _ _ _⟩
  have h2 := lower_cost_le P j x _ hc (ceil_le_integral P I j l x hI hxl hf)
  have := ho z hz
  grind

/-- min x subject to x ≥ 1/2, x integer: one column, no rows. -/
def halfLP : LP 0 1 where
  A := fun i => i.elim0
  c := fun _ => 1
  rl := fun _ => none
  ru := fun _ => none
  xl := fun _ => some (1/2)
  xu := fun _ => none

def allCols : Fin 1 → Prop := fun _ => True

theorem halfLP_obj (z : Fin 1 → Rat) : obj halfLP z = z 0 := by
  simp [obj, dot, sumN, halfLP]; grind

theorem fin1_eq (k : Fin 1) : k = 0 := Fin.ext (by have := k.isLt; simp)

theorem halfLP_feasible_iff (z : Fin 1 → Rat) : Feasible halfLP z ↔ 1/2 ≤ z 0 := by
  constructor
  · intro h; exact (h.2 0).1 (1/2) rfl
  · intro h
    refine ⟨fun i => i.elim0, fun k => ?_⟩
    rw [fin1_eq k]
    exact ⟨fun l hl => by simp [halfLP] at hl; rw [← hl]; exact h, fun u hu => by cases hu⟩

/-- Fixing the integer column at the fractional l = 1/2 is WRONG: no integral point has
    x = 1/2, while the problem has integral feasible points. -/
theorem fix_at_fractional_l_wrong :
    (¬ ∃ z, MFeasible halfLP allCols z ∧ z 0 = 1/2) ∧ (∃ z, MFeasible halfLP allCols z) := by
  refine ⟨?_, ⟨fun _ => 1, (halfLP_feasible_iff _).mpr (by grind), fun k _ => ⟨1, by simp⟩⟩⟩
  rintro ⟨z, hf, hz⟩
  obtain ⟨k, hk⟩ := hf.2 0 trivial
  rw [hz] at hk
  have : ((2 * k : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; grind
  have := Rat.intCast_inj.mp this
  omega

/-- Fixing at ⌈1/2⌉ = 1 is RIGHT: x = 1 is optimal for the integer problem. -/
theorem fix_at_ceil_right :
    Rat.ceil (1/2) = 1 ∧ MOptimal halfLP allCols (fun _ => ((Rat.ceil (1/2) : Int) : Rat)) := by
  have hc : Rat.ceil (1/2) = 1 := by
    have h1 : Rat.ceil (1/2) ≤ 1 := Rat.ceil_le_iff.mpr (by simp; grind)
    have h2 : (1/2 : Rat) ≤ ((Rat.ceil (1/2) : Int) : Rat) := Rat.le_ceil
    by_cases h3 : 1 ≤ Rat.ceil (1/2)
    · omega
    · have : Rat.ceil (1/2) ≤ 0 := by omega
      have : ((Rat.ceil (1/2) : Int) : Rat) ≤ ((0 : Int) : Rat) := Rat.intCast_le_intCast.mpr this
      simp at this; grind
  refine ⟨hc, ⟨(halfLP_feasible_iff _).mpr ?_, fun k _ => ⟨_, rfl⟩⟩, fun z hz => ?_⟩
  · rw [hc]; simp; grind
  · rw [halfLP_obj, halfLP_obj, hc]
    obtain ⟨k, hk⟩ := hz.2 0 trivial
    have h1 := (halfLP_feasible_iff z).mp hz.1
    rw [hk] at h1 ⊢
    by_cases h3 : 1 ≤ k
    · have := Rat.intCast_le_intCast.mpr h3; simp at this ⊢; exact this
    · have : k ≤ 0 := by omega
      have : ((k : Int) : Rat) ≤ ((0 : Int) : Rat) := Rat.intCast_le_intCast.mpr this
      simp at this; grind

/-! ## S8: nothing to repair in postsolve; weak duality -/

/-- `a` with entry `j` set to 0. -/
def zeroAt (a : Fin n → Rat) (j : Fin n) : Fin n → Rat := fun k => if k = j then 0 else a k

/-- The reduced problem: column j emptied (entries, cost 0, bounds none), rows shifted. -/
def dropCol (P : LP m n) (j : Fin n) (l : Rat) : LP m n where
  A := fun i => zeroAt (P.A i) j
  c := zeroAt P.c j
  rl := fun i => (P.rl i).map (fun r => r - P.A i j * l)
  ru := fun i => (P.ru i).map (fun r => r - P.A i j * l)
  xl := fun k => if k = j then none else P.xl k
  xu := fun k => if k = j then none else P.xu k

theorem dot_setv_zeroAt (a x : Fin n → Rat) (j : Fin n) (l : Rat) :
    dot a (setv x j l) = dot (zeroAt a j) x + a j * l := by
  unfold dot
  have e : (fun k => a k * setv x j l k) =
      (fun k => zeroAt a j k * x k + (if k = j then a j * l else 0)) := by
    funext k
    unfold setv zeroAt
    by_cases h : k = j
    · subst h; simp; grind
    · simp [h]; grind
  rw [e, sumN_add, sumN_single]

theorem dropCol_objective (P : LP m n) (j : Fin n) (l : Rat) (x : Fin n → Rat) :
    obj P (setv x j l) = obj (dropCol P j l) x + P.c j * l := dot_setv_zeroAt _ _ _ _

theorem dropCol_act (P : LP m n) (j : Fin n) (l : Rat) (x : Fin n → Rat) (i : Fin m) :
    act P (setv x j l) i = act (dropCol P j l) x i + P.A i j * l := dot_setv_zeroAt _ _ _ _

theorem dropCol_rc_other (P : LP m n) (j : Fin n) (l : Rat) (y : Fin m → Rat) (k : Fin n)
    (hk : k ≠ j) : rc (dropCol P j l) y k = rc P y k := by
  simp [rc, dropCol, zeroAt, hk]

/-- Column j of the reduced problem is constrained by nothing. -/
theorem dropCol_col_j_vacuous (P : LP m n) (j : Fin n) (l : Rat) (x : Fin n → Rat)
    (y : Fin m → Rat) (t : Rat) :
    Within1 ((dropCol P j l).xl j) ((dropCol P j l).xu j) t ∧ rc (dropCol P j l) y j = 0 ∧
    ColComplAt (dropCol P j l) x y j := by
  have hrc : rc (dropCol P j l) y j = 0 := by
    simp [rc, dropCol, zeroAt]
    have := sumN_zero m
    grind
  refine ⟨⟨fun r h => by simp [dropCol] at h, fun r h => by simp [dropCol] at h⟩, hrc, ?_, ?_⟩
  · intro h; rw [hrc] at h; grind
  · intro h; rw [hrc] at h; grind

/-- S8, the "same y" part, with l ≤ xu_j added. -/
theorem postsolve_nothing_to_repair (P : LP m n) (j : Fin n) (l : Rat) (x' : Fin n → Rat)
    (y : Fin m → Rat) (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u)
    (hf : Feasible (dropCol P j l) x') (hs : RowSign (dropCol P j l) y)
    (hrc : RowCompl (dropCol P j l) x' y)
    (hcc : ∀ k, k ≠ j → ColComplAt (dropCol P j l) x' y k) :
    KKT P (setv x' j l) y ∧ P.xl j = some (setv x' j l j) ∧ 0 ≤ rc P y j := by
  have hsP : RowSign P y := by
    intro i
    refine ⟨fun h => (hs i).1 (by simp [dropCol, h]), fun h => (hs i).2 (by simp [dropCol, h])⟩
  have hdj : 0 ≤ rc P y j := by
    have := rc_ge_cost_of_no_down_lock P j y hsP hl
    grind
  have hfP : Feasible P (setv x' j l) := by
    refine ⟨fun i => ?_, fun k => ?_⟩
    · rw [dropCol_act]
      obtain ⟨h1, h2⟩ := hf.1 i
      refine ⟨fun r hr => ?_, fun u hu => ?_⟩
      · have := h1 (r - P.A i j * l) (by simp [dropCol, hr])
        grind
      · have := h2 (u - P.A i j * l) (by simp [dropCol, hu])
        grind
    · by_cases hk : k = j
      · subst hk; rw [setv_self]
        exact ⟨fun r hr => by rw [hxl] at hr; cases hr; exact Rat.le_refl, hxu⟩
      · rw [setv_other _ _ _ _ hk]
        have := hf.2 k
        simp only [dropCol, hk, ite_false] at this
        exact this
  refine ⟨⟨hfP, hsP, fun i => ⟨fun hy => ?_, fun hy => ?_⟩, fun k => ?_⟩,
    by rw [setv_self, hxl], hdj⟩
  · have h := (hrc i).1 hy
    rw [dropCol_act]
    cases hr : P.rl i with
    | none => simp [dropCol, hr] at h
    | some r =>
      simp [dropCol, hr] at h
      have h' : act (dropCol P j l) x' i = r - P.A i j * l := h.symm
      rw [h']; congr 1; grind
  · have h := (hrc i).2 hy
    rw [dropCol_act]
    cases hr : P.ru i with
    | none => simp [dropCol, hr] at h
    | some r =>
      simp [dropCol, hr] at h
      have h' : act (dropCol P j l) x' i = r - P.A i j * l := h.symm
      rw [h']; congr 1; grind
  · by_cases hk : k = j
    · subst hk
      refine ⟨fun _ => by rw [setv_self, hxl], fun h => by grind⟩
    · obtain ⟨c1, c2⟩ := hcc k hk
      rw [dropCol_rc_other P j l y k hk] at c1 c2
      show (0 < rc P y k → P.xl k = some (setv x' j l k)) ∧
        (rc P y k < 0 → P.xu k = some (setv x' j l k))
      rw [setv_other _ _ _ _ hk]
      simp only [dropCol, hk, ite_false] at c1 c2
      exact ⟨c1, c2⟩

/-- `obj w = Σ_k d_k·w_k + Σ_i y_i·(A·w)_i`. -/
theorem obj_split (P : LP m n) (y : Fin m → Rat) (w : Fin n → Rat) :
    obj P w = sumN n (fun k => rc P y k * w k) + sumN m (fun i => y i * act P w i) := by
  have e : (fun k => rc P y k * w k) =
      (fun k => P.c k * w k + -(sumN m (fun i => P.A i k * y i) * w k)) := by
    funext k; unfold rc; grind
  rw [e, sumN_add, sumN_neg]
  have hx := sumN_exchange m n P.A y w
  simp only [act, dot, obj] at hx ⊢
  rw [hx]; grind

/-- Weak duality: the conditions make x optimal. -/
theorem kkt_optimal (P : LP m n) (x : Fin n → Rat) (y : Fin m → Rat) (h : KKT P x y) :
    ∀ z, Feasible P z → obj P x ≤ obj P z := by
  intro z hz
  obtain ⟨hf, _, hrc, hcc⟩ := h
  rw [obj_split P y x, obj_split P y z]
  have h1 : sumN n (fun k => rc P y k * x k) ≤ sumN n (fun k => rc P y k * z k) := by
    apply sumN_le; intro k
    obtain ⟨c1, c2⟩ := hcc k
    by_cases hp : 0 < rc P y k
    · have := (hz.2 k).1 (x k) (c1 hp)
      exact mul_le_mul_of_nonneg (Rat.le_of_lt hp) this
    · by_cases hq : rc P y k < 0
      · have := (hz.2 k).2 (x k) (c2 hq)
        exact mul_le_mul_of_nonpos (Rat.le_of_lt hq) this
      · have : rc P y k = 0 := by grind
        rw [this]; grind
  have h2 : sumN m (fun i => y i * act P x i) ≤ sumN m (fun i => y i * act P z i) := by
    apply sumN_le; intro i
    obtain ⟨r1, r2⟩ := hrc i
    by_cases hp : 0 < y i
    · have := (hz.1 i).1 _ (r1 hp)
      exact mul_le_mul_of_nonneg (Rat.le_of_lt hp) this
    · by_cases hq : y i < 0
      · have := (hz.1 i).2 _ (r2 hq)
        exact mul_le_mul_of_nonpos (Rat.le_of_lt hq) this
      · have : y i = 0 := by grind
        rw [this]; grind
  grind

/-- Complementarity alone implies the row sign rule. -/
theorem compl_implies_sign (P : LP m n) (x : Fin n → Rat) (y : Fin m → Rat)
    (h : RowCompl P x y) : RowSign P y := by
  intro i
  refine ⟨fun hn => ?_, fun hn => ?_⟩
  · by_cases hy : 0 < y i
    · have := (h i).1 hy; rw [hn] at this; cases this
    · grind
  · by_cases hy : y i < 0
    · have := (h i).2 hy; rw [hn] at this; cases this
    · grind

/-- S8 with weak duality: the postsolved point is optimal for the original problem. -/
theorem postsolve_optimal (P : LP m n) (j : Fin n) (l : Rat) (x' : Fin n → Rat)
    (y : Fin m → Rat) (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u)
    (hf : Feasible (dropCol P j l) x') (hs : RowSign (dropCol P j l) y)
    (hrc : RowCompl (dropCol P j l) x' y)
    (hcc : ∀ k, k ≠ j → ColComplAt (dropCol P j l) x' y k) :
    Optimal P (setv x' j l) := by
  have h := (postsolve_nothing_to_repair P j l x' y hc hl hxl hxu hf hs hrc hcc).1
  exact ⟨h.1, kkt_optimal P _ y h⟩

/-- S8 mirror, the "same y" part, with xl_j ≤ u added. -/
theorem postsolve_nothing_to_repair_up (P : LP m n) (j : Fin n) (u : Rat) (x' : Fin n → Rat)
    (y : Fin m → Rat) (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u)
    (hf : Feasible (dropCol P j u) x') (hs : RowSign (dropCol P j u) y)
    (hrc : RowCompl (dropCol P j u) x' y)
    (hcc : ∀ k, k ≠ j → ColComplAt (dropCol P j u) x' y k) :
    KKT P (setv x' j u) y ∧ P.xu j = some (setv x' j u j) ∧ rc P y j ≤ 0 := by
  have hsP : RowSign P y := by
    intro i
    refine ⟨fun h => (hs i).1 (by simp [dropCol, h]), fun h => (hs i).2 (by simp [dropCol, h])⟩
  have hdj : rc P y j ≤ 0 := by
    have := rc_le_cost_of_no_up_lock P j y hsP hl
    grind
  have hfP : Feasible P (setv x' j u) := by
    refine ⟨fun i => ?_, fun k => ?_⟩
    · rw [dropCol_act]
      obtain ⟨h1, h2⟩ := hf.1 i
      refine ⟨fun r hr => ?_, fun v hv => ?_⟩
      · have := h1 (r - P.A i j * u) (by simp [dropCol, hr])
        grind
      · have := h2 (v - P.A i j * u) (by simp [dropCol, hv])
        grind
    · by_cases hk : k = j
      · subst hk; rw [setv_self]
        exact ⟨hxl, fun v hv => by rw [hxu] at hv; cases hv; exact Rat.le_refl⟩
      · rw [setv_other _ _ _ _ hk]
        have := hf.2 k
        simp only [dropCol, hk, ite_false] at this
        exact this
  refine ⟨⟨hfP, hsP, fun i => ⟨fun hy => ?_, fun hy => ?_⟩, fun k => ?_⟩,
    by rw [setv_self, hxu], hdj⟩
  · have h := (hrc i).1 hy
    rw [dropCol_act]
    cases hr : P.rl i with
    | none => simp [dropCol, hr] at h
    | some r =>
      simp [dropCol, hr] at h
      have h' : act (dropCol P j u) x' i = r - P.A i j * u := h.symm
      rw [h']; congr 1; grind
  · have h := (hrc i).2 hy
    rw [dropCol_act]
    cases hr : P.ru i with
    | none => simp [dropCol, hr] at h
    | some r =>
      simp [dropCol, hr] at h
      have h' : act (dropCol P j u) x' i = r - P.A i j * u := h.symm
      rw [h']; congr 1; grind
  · by_cases hk : k = j
    · subst hk
      refine ⟨fun h => by grind, fun _ => by rw [setv_self, hxu]⟩
    · obtain ⟨c1, c2⟩ := hcc k hk
      rw [dropCol_rc_other P j u y k hk] at c1 c2
      show (0 < rc P y k → P.xl k = some (setv x' j u k)) ∧
        (rc P y k < 0 → P.xu k = some (setv x' j u k))
      rw [setv_other _ _ _ _ hk]
      simp only [dropCol, hk, ite_false] at c1 c2
      exact ⟨c1, c2⟩

/-- S8 mirror with weak duality: the postsolved point is optimal for the original problem. -/
theorem postsolve_optimal_up (P : LP m n) (j : Fin n) (u : Rat) (x' : Fin n → Rat)
    (y : Fin m → Rat) (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u)
    (hf : Feasible (dropCol P j u) x') (hs : RowSign (dropCol P j u) y)
    (hrc : RowCompl (dropCol P j u) x' y)
    (hcc : ∀ k, k ≠ j → ColComplAt (dropCol P j u) x' y k) :
    Optimal P (setv x' j u) := by
  have h := (postsolve_nothing_to_repair_up P j u x' y hc hl hxu hxl hf hs hrc hcc).1
  exact ⟨h.1, kkt_optimal P _ y h⟩

/-- One column, no rows, xl = 1 > xu = 0. -/
def badBoxLP : LP 0 1 where
  A := fun i => i.elim0
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => none
  xl := fun _ => some 1
  xu := fun _ => some 0

/-- S8 as worded is FALSE without l ≤ xu_j: every hypothesis holds, the original problem
    has no feasible point. -/
theorem postsolve_counterexample :
    let D := dropCol badBoxLP 0 1
    let y : Fin 0 → Rat := fun i => i.elim0
    let x' : Fin 1 → Rat := fun _ => 0
    0 ≤ badBoxLP.c 0 ∧ NoDownLock badBoxLP 0 ∧ badBoxLP.xl 0 = some 1 ∧
    Feasible D x' ∧ RowSign D y ∧ RowCompl D x' y ∧ (∀ k, k ≠ 0 → ColComplAt D x' y k) ∧
    ¬ ∃ x, Feasible badBoxLP x := by
  intro D y x'
  refine ⟨by simp [badBoxLP], fun i => i.elim0, rfl,
    ⟨fun i => i.elim0, fun k => ?_⟩, fun i => i.elim0, fun i => i.elim0,
    fun k hk => (hk (fin1_eq k)).elim, ?_⟩
  · rw [fin1_eq k]; exact (dropCol_col_j_vacuous badBoxLP 0 1 x' y (x' 0)).1
  · rintro ⟨x, hx⟩
    have h1 := (hx.2 0).1 1 rfl
    have h2 := (hx.2 0).2 0 rfl
    grind

/-! ## S9: both ways open -/

theorem both_bounds_keep_optimum (P : LP m n) (j : Fin n) (l u : Rat)
    (hc : P.c j = 0) (hd : NoDownLock P j) (hu : NoUpLock P j)
    (hxl : P.xl j = some l) (hxu : P.xu j = some u) :
    (∃ x, Optimal P x) → (∃ x, Optimal P x ∧ x j = l) ∧ (∃ x, Optimal P x ∧ x j = u) :=
  fun h => ⟨optimum_with_lower P j l (by grind) hd hxl h,
    optimum_with_upper P j u (by grind) hu hxu h⟩

theorem both_bounds_fixed_optimum (P : LP m n) (j : Fin n) (l u : Rat) (xs : Fin n → Rat)
    (hc : P.c j = 0) (hd : NoDownLock P j) (hu : NoUpLock P j)
    (hxl : P.xl j = some l) (hxu : P.xu j = some u) :
    ((∀ z, Feasible P z → z j = l → obj P xs ≤ obj P z) →
      ∀ z, Feasible P z → obj P xs ≤ obj P z) ∧
    ((∀ z, Feasible P z → z j = u → obj P xs ≤ obj P z) →
      ∀ z, Feasible P z → obj P xs ≤ obj P z) :=
  ⟨fixed_optimum_is_optimum P j l xs (by grind) hd hxl,
    fixed_optimum_is_optimum_up P j u xs (by grind) hu hxu⟩

/-! ## S10: a relaxed side -/

/-- P with its row bounds replaced. -/
def withRows (P : LP m n) (rl' ru' : Fin m → Option Rat) : LP m n :=
  { P with rl := rl', ru := ru' }

/-- Every side of the new rows is the old one, or removed and redundant over P's box. -/
def RelaxRows (P : LP m n) (rl' ru' : Fin m → Option Rat) : Prop :=
  ∀ i, (rl' i = P.rl i ∨
        (rl' i = none ∧ ∀ r, P.rl i = some r → ∀ x, InBox P x → r ≤ act P x i)) ∧
       (ru' i = P.ru i ∨
        (ru' i = none ∧ ∀ u, P.ru i = some u → ∀ x, InBox P x → act P x i ≤ u))

theorem relax_same_feasible (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (x : Fin n → Rat) :
    Feasible (withRows P rl' ru') x ↔ Feasible P x := by
  constructor
  · rintro ⟨hr, hb⟩
    refine ⟨fun i => ⟨fun r hr' => ?_, fun u hu => ?_⟩, hb⟩
    · rcases (h i).1 with he | ⟨_, hred⟩
      · exact (hr i).1 r (by show rl' i = _; rw [he]; exact hr')
      · exact hred r hr' x hb
    · rcases (h i).2 with he | ⟨_, hred⟩
      · exact (hr i).2 u (by show ru' i = _; rw [he]; exact hu)
      · exact hred u hu x hb
  · rintro ⟨hr, hb⟩
    refine ⟨fun i => ⟨fun r hr' => ?_, fun u hu => ?_⟩, hb⟩
    · change rl' i = some r at hr'
      rcases (h i).1 with he | ⟨hn, _⟩
      · rw [he] at hr'; exact (hr i).1 r hr'
      · rw [hn] at hr'; cases hr'
    · change ru' i = some u at hu
      rcases (h i).2 with he | ⟨hn, _⟩
      · rw [he] at hu; exact (hr i).2 u hu
      · rw [hn] at hu; cases hu

theorem relax_same_optimal (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (x : Fin n → Rat) :
    Optimal (withRows P rl' ru') x ↔ Optimal P x := by
  unfold Optimal
  simp only [relax_same_feasible P rl' ru' h] <;> exact Iff.rfl

theorem relax_same_unbounded (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') : Unbounded (withRows P rl' ru') ↔ Unbounded P := by
  unfold Unbounded
  simp only [relax_same_feasible P rl' ru' h] <;> exact Iff.rfl

theorem relax_lower_keeps_feasible (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (x : Fin n → Rat) (l : Rat)
    (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l) (hf : Feasible P x) :
    Feasible P (setv x j l) :=
  (relax_same_feasible P rl' ru' h _).mp
    (lower_keeps_feasible _ j x l hl hxl ((relax_same_feasible P rl' ru' h x).mpr hf))

theorem relax_fixed_optimum_is_optimum (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (l : Rat) (xs : Fin n → Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l)
    (hopt : ∀ z, Feasible P z → z j = l → obj P xs ≤ obj P z) :
    ∀ z, Feasible P z → obj P xs ≤ obj P z := by
  intro z hz
  exact fixed_optimum_is_optimum (withRows P rl' ru') j l xs hc hl hxl
    (fun z' hz' hj => hopt z' ((relax_same_feasible P rl' ru' h z').mp hz') hj) z
    ((relax_same_feasible P rl' ru' h z).mpr hz)

theorem relax_optimum_with_lower (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l) :
    (∃ x, Optimal P x) → ∃ x, Optimal P x ∧ x j = l := by
  rintro ⟨x, hx⟩
  obtain ⟨x', hx', hj⟩ := optimum_with_lower (withRows P rl' ru') j l hc hl hxl
    ⟨x, (relax_same_optimal P rl' ru' h x).mpr hx⟩
  exact ⟨x', (relax_same_optimal P rl' ru' h x').mp hx', hj⟩

theorem relax_feasible_iff_with_lower (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (l : Rat)
    (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l) :
    (∃ x, Feasible P x) ↔ ∃ x, Feasible P x ∧ x j = l := by
  constructor
  · rintro ⟨x, hf⟩; exact ⟨setv x j l, relax_lower_keeps_feasible P rl' ru' h j x l hl hxl hf,
      setv_self _ _ _⟩
  · rintro ⟨x, hf, _⟩; exact ⟨x, hf⟩

/-- S6 through P°: P is unbounded too. -/
theorem relax_improves_forever_unbounded (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (x : Fin n → Rat)
    (hc : 0 < P.c j) (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = none)
    (hf : Feasible P x) : Unbounded P :=
  (relax_same_unbounded P rl' ru' h).mp
    (improves_forever_unbounded _ j x hc hl hxl ((relax_same_feasible P rl' ru' h x).mpr hf))

/-- The conditions of S8 computed on P° hold for P with the same y. -/
theorem relax_keeps_kkt (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (x : Fin n → Rat) (y : Fin m → Rat)
    (hk : KKT (withRows P rl' ru') x y) : KKT P x y := by
  obtain ⟨hf, hs, hrc, hcc⟩ := hk
  refine ⟨(relax_same_feasible P rl' ru' h x).mp hf, fun i => ⟨fun hn => ?_, fun hn => ?_⟩,
    fun i => ⟨fun hy => ?_, fun hy => ?_⟩, hcc⟩
  · apply (hs i).1; show rl' i = none
    rcases (h i).1 with he | ⟨hn', _⟩
    · rw [he, hn]
    · exact hn'
  · apply (hs i).2; show ru' i = none
    rcases (h i).2 with he | ⟨hn', _⟩
    · rw [he, hn]
    · exact hn'
  · have := (hrc i).1 hy
    change rl' i = some (act P x i) at this
    rcases (h i).1 with he | ⟨hn', _⟩
    · rw [← he]; exact this
    · rw [hn'] at this; cases this
  · have := (hrc i).2 hy
    change ru' i = some (act P x i) at this
    rcases (h i).2 with he | ⟨hn', _⟩
    · rw [← he]; exact this
    · rw [hn'] at this; cases this

theorem inbox_setv_free (P : LP m n) (x : Fin n → Rat) (j : Fin n) (v : Rat) (hb : InBox P x)
    (hlo : ∀ l, P.xl j = some l → l ≤ v) (hhi : ∀ u, P.xu j = some u → v ≤ u) :
    InBox P (setv x j v) := by
  intro k
  by_cases hk : k = j
  · subst hk; rw [setv_self]; exact ⟨hlo, hhi⟩
  · rw [setv_other _ _ _ _ hk]; exact hb k

/-- In the S6 case (xl_j = none, a nonempty box) the relaxation unlocked nothing downwards. -/
theorem relax_no_down_lock_of_free_lower (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (hl : NoDownLock (withRows P rl' ru') j)
    (hxl : P.xl j = none) (hbox : ∃ x, InBox P x) : NoDownLock P j := by
  obtain ⟨x, hb⟩ := hbox
  intro i
  refine ⟨fun hp => ?_, fun hp => ?_⟩
  · have hn : rl' i = none := (hl i).1 hp
    rcases (h i).1 with he | ⟨_, hred⟩
    · rw [← he]; exact hn
    · cases hr : P.rl i with
      | none => rfl
      | some r =>
        exfalso
        have h0 := hred r hr x hb
        let t := (act P x i - r + 1) / P.A i j
        have ht : 0 ≤ t := div_nonneg' _ _ (by grind) hp
        have htA : t * P.A i j = act P x i - r + 1 := div_mul_back _ _ hp
        have hb' := inbox_setv_free P x j (x j - t) hb (fun l hl' => by rw [hxl] at hl'; cases hl')
          (fun u hu => by have := (hb j).2 u hu; grind)
        have h1 := hred r hr _ hb'
        rw [act_setv] at h1
        grind
  · have hn : ru' i = none := (hl i).2 hp
    rcases (h i).2 with he | ⟨_, hred⟩
    · rw [← he]; exact hn
    · cases hr : P.ru i with
      | none => rfl
      | some u =>
        exfalso
        have h0 := hred u hr x hb
        let t := (u - act P x i + 1) / (-P.A i j)
        have ht : 0 ≤ t := div_nonneg' _ _ (by grind) (by grind)
        have htA : t * (-P.A i j) = u - act P x i + 1 := div_mul_back _ _ (by grind)
        have hb' := inbox_setv_free P x j (x j - t) hb (fun l hl' => by rw [hxl] at hl'; cases hl')
          (fun u' hu => by have := (hb j).2 u' hu; grind)
        have h1 := hred u hr _ hb'
        rw [act_setv] at h1
        grind

/-- Mirror: xu_j = none and a nonempty box ⇒ the relaxation unlocked nothing upwards. -/
theorem relax_no_up_lock_of_free_upper (P : LP m n) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (j : Fin n) (hl : NoUpLock (withRows P rl' ru') j)
    (hxu : P.xu j = none) (hbox : ∃ x, InBox P x) : NoUpLock P j := by
  obtain ⟨x, hb⟩ := hbox
  intro i
  refine ⟨fun hp => ?_, fun hp => ?_⟩
  · have hn : ru' i = none := (hl i).1 hp
    rcases (h i).2 with he | ⟨_, hred⟩
    · rw [← he]; exact hn
    · cases hr : P.ru i with
      | none => rfl
      | some u =>
        exfalso
        have h0 := hred u hr x hb
        let t := (u - act P x i + 1) / P.A i j
        have ht : 0 ≤ t := div_nonneg' _ _ (by grind) hp
        have htA : t * P.A i j = u - act P x i + 1 := div_mul_back _ _ hp
        have hb' := inbox_setv_free P x j (x j + t) hb
          (fun l hl' => by have := (hb j).1 l hl'; grind)
          (fun u' hu => by rw [hxu] at hu; cases hu)
        have h1 := hred u hr _ hb'
        rw [act_setv] at h1
        grind
  · have hn : rl' i = none := (hl i).2 hp
    rcases (h i).1 with he | ⟨_, hred⟩
    · rw [← he]; exact hn
    · cases hr : P.rl i with
      | none => rfl
      | some r =>
        exfalso
        have h0 := hred r hr x hb
        let t := (act P x i - r + 1) / (-P.A i j)
        have ht : 0 ≤ t := div_nonneg' _ _ (by grind) (by grind)
        have htA : t * (-P.A i j) = act P x i - r + 1 := div_mul_back _ _ (by grind)
        have hb' := inbox_setv_free P x j (x j + t) hb
          (fun l hl' => by have := (hb j).1 l hl'; grind)
          (fun u' hu => by rw [hxu] at hu; cases hu)
        have h1 := hred r hr _ hb'
        rw [act_setv] at h1
        grind

end DominatedColumns
#print axioms DominatedColumns.sumN_add
#print axioms DominatedColumns.sumN_mul
#print axioms DominatedColumns.sumN_zero
#print axioms DominatedColumns.sumN_le
#print axioms DominatedColumns.sumN_exchange
#print axioms DominatedColumns.fin_cases_last
#print axioms DominatedColumns.sumN_congr
#print axioms DominatedColumns.sumN_neg
#print axioms DominatedColumns.sumN_nonneg
#print axioms DominatedColumns.sumN_single
#print axioms DominatedColumns.mul_le_mul_of_nonneg
#print axioms DominatedColumns.mul_le_mul_of_nonpos
#print axioms DominatedColumns.dot_setv
#print axioms DominatedColumns.act_setv
#print axioms DominatedColumns.setv_self
#print axioms DominatedColumns.setv_other
#print axioms DominatedColumns.move_down_keeps_feasible
#print axioms DominatedColumns.lower_keeps_feasible
#print axioms DominatedColumns.lower_cost_exact
#print axioms DominatedColumns.lower_cost_le
#print axioms DominatedColumns.fixed_optimum_is_optimum
#print axioms DominatedColumns.optimum_with_lower
#print axioms DominatedColumns.feasible_iff_with_lower
#print axioms DominatedColumns.move_up_keeps_feasible
#print axioms DominatedColumns.raise_keeps_feasible
#print axioms DominatedColumns.raise_cost_exact
#print axioms DominatedColumns.raise_cost_le
#print axioms DominatedColumns.fixed_optimum_is_optimum_up
#print axioms DominatedColumns.optimum_with_upper
#print axioms DominatedColumns.feasible_iff_with_upper
#print axioms DominatedColumns.rc_ge_cost_of_no_down_lock
#print axioms DominatedColumns.rc_le_cost_of_no_up_lock
#print axioms DominatedColumns.row_sign_free_row
#print axioms DominatedColumns.rc_by_kind_counterexample
#print axioms DominatedColumns.improves_forever
#print axioms DominatedColumns.improves_forever_unbounded
#print axioms DominatedColumns.unbounded_no_optimum
#print axioms DominatedColumns.improves_forever_no_optimum
#print axioms DominatedColumns.improves_forever_up
#print axioms DominatedColumns.improves_forever_up_unbounded
#print axioms DominatedColumns.improves_forever_up_no_optimum
#print axioms DominatedColumns.div_mul_back
#print axioms DominatedColumns.div_nonneg'
#print axioms DominatedColumns.set_integral
#print axioms DominatedColumns.ceil_le_integral
#print axioms DominatedColumns.ceil_lower_keeps_mfeasible
#print axioms DominatedColumns.ceil_optimum_with_lower
#print axioms DominatedColumns.halfLP_obj
#print axioms DominatedColumns.fin1_eq
#print axioms DominatedColumns.halfLP_feasible_iff
#print axioms DominatedColumns.fix_at_fractional_l_wrong
#print axioms DominatedColumns.fix_at_ceil_right
#print axioms DominatedColumns.dot_setv_zeroAt
#print axioms DominatedColumns.dropCol_objective
#print axioms DominatedColumns.dropCol_act
#print axioms DominatedColumns.dropCol_rc_other
#print axioms DominatedColumns.dropCol_col_j_vacuous
#print axioms DominatedColumns.postsolve_nothing_to_repair
#print axioms DominatedColumns.obj_split
#print axioms DominatedColumns.kkt_optimal
#print axioms DominatedColumns.compl_implies_sign
#print axioms DominatedColumns.postsolve_optimal
#print axioms DominatedColumns.postsolve_counterexample
#print axioms DominatedColumns.both_bounds_keep_optimum
#print axioms DominatedColumns.both_bounds_fixed_optimum
#print axioms DominatedColumns.relax_same_feasible
#print axioms DominatedColumns.relax_same_optimal
#print axioms DominatedColumns.relax_same_unbounded
#print axioms DominatedColumns.relax_lower_keeps_feasible
#print axioms DominatedColumns.relax_fixed_optimum_is_optimum
#print axioms DominatedColumns.relax_optimum_with_lower
#print axioms DominatedColumns.relax_feasible_iff_with_lower
#print axioms DominatedColumns.relax_improves_forever_unbounded
#print axioms DominatedColumns.relax_keeps_kkt
#print axioms DominatedColumns.inbox_setv_free
#print axioms DominatedColumns.relax_no_down_lock_of_free_lower
#print axioms DominatedColumns.relax_no_up_lock_of_free_upper
#print axioms DominatedColumns.postsolve_nothing_to_repair_up
#print axioms DominatedColumns.postsolve_optimal_up
