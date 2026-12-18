/-
  SlackColumns.lean — exact-arithmetic mathematics behind presolve rule P5 of
  SPECIFICATION-v0.2.md §7.2 (rows PRE-10.2 to PRE-10.5): slack column singletons.

  Everything here is over `Rat`; there is no floating point and there are no tolerances.
  Core Lean only (no Mathlib, nothing imported).  Check with:  lean SlackColumns.lean
  Self-contained: `sumN`, `dot`, `LP`, `Within1`, `act`, `obj`, `InBox`, `Feasible`, `setv`,
  `Optimal`, `Unbounded`, `rc`, `RowSign`, `RowCompl`, `ColComplAt`, `KKT`, `zeroAt`,
  `dot_setv_zeroAt`, `obj_split`, `kkt_optimal` are copied from DominatedColumns.lean.

  Encoding.
  * Problem `P : LP m n` as in DominatedColumns.lean (bounds `Option Rat`, `none` = infinite).
  * `SlackSetting P i j`: A_kj = 0 for every row k ≠ i, a = A_ij ≠ 0, c_j = 0, and the two
    consistency hypotheses of T1, `Cons (xl j) (xu j)` and `Cons (rl i) (ru i)`
    (`Cons lo hi`: lo ≤ hi when both are present).
  * Widened row: `supLo a xl xu` = the bound of x_j that supplies rl′ (xu for a > 0, xl for
    a < 0), `supHi` the one that supplies ru′ (xl for a > 0, xu for a < 0);
    `wLo a rl xl xu = rl − a·supLo`, `wHi a ru xl xu = ru − a·supHi`, `none` when either
    operand is `none` (`opsub`).
  * `Good a r rl ru xl xu t`: xl ≤ t ≤ xu and rl ≤ r + a·t ≤ ru (r = activity without j).
  * The value rule of PRE-10.3, literally (`slackValue`):
    (1) `step1`: if r = rl′ (finite) the value is supLo; else if r = ru′ (finite) supHi;
    (2) `step2`: else xl_j if finite and rl ≤ r + a·xl_j ≤ ru; else xu_j likewise;
    (3) `step3`: else (rl − r)/a if rl is finite; else (ru − r)/a if ru is finite;
    (4) else 0 — reached exactly when all four bounds are infinite (`step4_iff`).
  * Reduced problem `slackReduce P i j`: column j emptied as `dropCol` does (entries 0, cost 0,
    bounds none), row i's bounds replaced by `wLo`, `wHi`, all other rows unchanged.
    `postValue P i j x` = `slackValue` at r = `act (slackReduce P i j) x i`.
  * Basis (T5): `colP P k` = column k of A; `logCol i` = −e_i (the solver's `[A −I]`);
    `Indep b`: Σ_k v_k·b_k = 0 → v = 0 for a family of m vectors; statuses `Fin n → Bool`,
    `count`, `updB` (one status changed).
  * `IntegralOn I x`: x_k integer for every k ∈ I.

  Map: statement → status.
  * T1  as worded is FALSE: `project_crossed_column` (a = 1, xl = 1 > xu = 0, row free, r = 0)
        and `project_crossed_row` (a = 1, rl = 1 > ru = 0, column free, r = 0); in both the
        widened row is free, so r satisfies it, and no t exists.  Direction ⇒ holds with NO
        hypothesis (`project_forward`); ⇐ needs both xl_j ≤ xu_j (refuted without it by the first
        example) and rl ≤ ru (by the second).  True form: `project_iff`, both signs of a, every
        pattern of infinite bounds.
  * T2  `slack_same_feasible`, `slack_obj_same`, `slack_feasible_iff`,
        `slack_optimal_extends`, `slack_unbounded_iff` — proved (under `SlackSetting`).
  * T3  `slack_value_good` — proved: under rl′ ≤ r ≤ ru′ and `Cons` for both pairs, the rule's
        value keeps the box and the row.  No hole: step (3) is reached only when neither finite
        bound of x_j keeps the row, and then its value is inside the box (`step3_good`); step
        (4) only when all four bounds are infinite (`step4_iff`).  The order inside step (2) does
        not matter to the proof; the order in step (3) taken is lower row bound first.
        Without `Cons` the rule has a hole, the same two examples as T1.
  * T4  `slack_postsolve_kkt` (KKT for P with the same y, and d_j = −a·y_i) and
        `slack_postsolve_optimal` — proved.  The rule, which looks at r and not at y, ALWAYS
        produces a KKT pair: y_i > 0 forces r = rl′ (complementarity in P′), step (1) then
        gives supLo and the row sits at rl (`wLo_hit`); y_i < 0 forces r = ru′ and step (1)
        gives supHi (`wHi_hit`).  The only tie, r = rl′ = ru′, forces x_j's bounds equal and
        rl = ru (`wHi_hit` proves it from `Cons`), so both choices of step (1) agree.  In steps
        (2) to (4), r is at neither widened bound, so y_i = 0 and d_j = 0.
  * T5  counts: (α), (β) leave every status as in P′ (x_j nonbasic, logical i unchanged), (γ)
        `gamma_count` (+1 −1).  (γ) nonsingularity: `slack_column_is_multiple` (column of x_j
        = (−a)·(−e_i)), `scale_one_keeps_indep`, `gamma_exchange_nonsingular` — proved.  (α):
        YES, the basic set is the same set and every basic column the same vector
        (`alpha_beta_same_columns`, logicals are identical by definition), so it is nonsingular
        for the same reason; the same holds for (β).  Statuses agree with T3's values:
        `wLo_hit`/`wHi_hit` (α: x_j at the supplying bound, row at the matching original bound),
        `beta_value` (β: x_j at a finite bound, row kept), `gamma_value` (γ: row at a finite
        original bound), `rule_value_cases` (every value is one of these, or step (4)'s 0).
  * T6  `free_widened_step1`, `free_widened_good`, `free_widened_dual_zero` (y_i = 0 is forced
        by the sign rule), `free_widened_value` (step (1) is skipped: first finite bound of
        x_j that keeps the original row, else (bound − r)/a for the first finite original row
        bound), `free_row_value` (original row free: xl_j if finite, else xu_j, else 0) —
        proved.  T4 holds for such a row as it stands (y_i = 0, d_j = 0).
  * T7  `integer_slack_counterexample` — the rule is WRONG for an integer slack: one row
        x = 1/2, x ∈ [0, 1] integer; P′ (row −1/2 ≤ 0 ≤ 1/2) has the integral point 0, P has
        no integral feasible point.  True form for a continuous slack with integrality on I ∌ j:
        `continuous_slack_mfeasible`, `continuous_slack_optimal_extends` — proved.
  * T8  (no theorem) Every statement uses the bounds of x_j that P carries, both for the
        widening and for the column conditions of KKT.  Primal: if the widening used bounds
        tightened by an earlier rule, the value lies within the tightened box, hence within the
        original box.  Dual: ColComplAt at j in the ORIGINAL problem needs x_j at an original
        bound when d_j = −a·y_i ≠ 0; a value at a tightened bound strictly inside the original
        box with y_i ≠ 0 is not a KKT pair for the original problem, so the rule that made
        the tightened bound must move that dual in its own postsolve (T4 is for the bounds
        P has when P5 runs).
  * Rays (R1)  `slack_ray_good` — proved as worded, both signs of a, every pattern of infinite
        bounds, no further hypothesis: under the widened row's recession conditions the slack
        direction `slackRay` (0 when ρ alone keeps the original row's finite bounds, else −ρ/a)
        is a `RayGood` direction.  Cited facts: `slack_ray_zero_of_keeps`,
        `slack_ray_of_not_keeps`, `slack_ray_row_zero` (ρ + a·t = 0 when the condition fails).
  * Rays (R2)  `slack_ray_recession` — proved: for a `Recession` direction d of P′,
        `slackRayDir P i j d` is one of P with the same objective (uses A_kj = 0 for k ≠ i,
        a ≠ 0, c_j = 0; not `Cons`).
  * Rays (R3)  `slack_farkas_pos` (y > 0, rl′ finite), `slack_farkas_neg` (y < 0, ru′ finite) —
        proved: the row's own bound and the bound of x_j selected by z = a·y are finite and
        y·w = y·b − (a·y)·s, so a Farkas certificate of P′ is one of P with the same value.
-/

namespace SlackColumns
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

def Optimal (P : LP m n) (x : Fin n → Rat) : Prop :=
  Feasible P x ∧ ∀ z, Feasible P z → obj P x ≤ obj P z

def Unbounded (P : LP m n) : Prop := ∀ B : Rat, ∃ z, Feasible P z ∧ obj P z < B

/-- Reduced cost `d_j = c_j − Σ_i A_ij·y_i`. -/
def rc (P : LP m n) (y : Fin m → Rat) (j : Fin n) : Rat :=
  P.c j - sumN m (fun i => P.A i j * y i)

def RowSign (P : LP m n) (y : Fin m → Rat) : Prop :=
  ∀ i, (P.rl i = none → y i ≤ 0) ∧ (P.ru i = none → 0 ≤ y i)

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


/-! ## Copied from DominatedColumns.lean: the removed column, weak duality -/

/-- `a` with entry `j` set to 0. -/
def zeroAt (a : Fin n → Rat) (j : Fin n) : Fin n → Rat := fun k => if k = j then 0 else a k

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

/-! ## Signs and scaling -/

theorem scale_pos {a x y : Rat} (ha : 0 < a) : x ≤ y ↔ a * x ≤ a * y := by
  constructor
  · intro h; exact mul_le_mul_of_nonneg (Rat.le_of_lt ha) h
  · intro h
    by_cases hxy : x ≤ y
    · exact hxy
    · have := Rat.mul_pos ha (show 0 < x - y by grind)
      grind

theorem scale_neg {a x y : Rat} (ha : a < 0) : x ≤ y ↔ a * y ≤ a * x := by
  constructor
  · intro h; exact mul_le_mul_of_nonpos (Rat.le_of_lt ha) h
  · intro h
    by_cases hxy : x ≤ y
    · exact hxy
    · have := Rat.mul_pos (show 0 < -a by grind) (show 0 < x - y by grind)
      grind

/-! ## The widened row -/

/-- `p − a·q` when both are present, `none` otherwise. -/
def opsub (p q : Option Rat) (a : Rat) : Option Rat :=
  match p, q with
  | some p, some q => some (p - a * q)
  | _, _ => none

/-- The bound of x_j that supplies the widened LOWER row bound: xu_j for a > 0, xl_j for a < 0. -/
def supLo (a : Rat) (xl xu : Option Rat) : Option Rat := if 0 < a then xu else xl

/-- The bound of x_j that supplies the widened UPPER row bound: xl_j for a > 0, xu_j for a < 0. -/
def supHi (a : Rat) (xl xu : Option Rat) : Option Rat := if 0 < a then xl else xu

/-- rl′ = rl − a·xu (a > 0), rl − a·xl (a < 0). -/
def wLo (a : Rat) (rl xl xu : Option Rat) : Option Rat := opsub rl (supLo a xl xu) a

/-- ru′ = ru − a·xl (a > 0), ru − a·xu (a < 0). -/
def wHi (a : Rat) (ru xl xu : Option Rat) : Option Rat := opsub ru (supHi a xl xu) a

/-- Consistent bounds: lo ≤ hi when both are present. -/
def Cons (lo hi : Option Rat) : Prop := ∀ l u, lo = some l → hi = some u → l ≤ u

/-- `t` is a value of x_j that keeps its box and row i (activity without j: r). -/
def Good (a r : Rat) (rl ru xl xu : Option Rat) (t : Rat) : Prop :=
  Within1 xl xu t ∧ Within1 rl ru (r + a * t)

theorem supLo_pos {a : Rat} {xl xu : Option Rat} (ha : 0 < a) : supLo a xl xu = xu := by
  simp [supLo, ha]
theorem supLo_neg {a : Rat} {xl xu : Option Rat} (ha : a < 0) : supLo a xl xu = xl := by
  simp [supLo, show ¬ 0 < a by grind]
theorem supHi_pos {a : Rat} {xl xu : Option Rat} (ha : 0 < a) : supHi a xl xu = xl := by
  simp [supHi, ha]
theorem supHi_neg {a : Rat} {xl xu : Option Rat} (ha : a < 0) : supHi a xl xu = xu := by
  simp [supHi, show ¬ 0 < a by grind]

theorem supLo_mem (a : Rat) (xl xu : Option Rat) : supLo a xl xu = xl ∨ supLo a xl xu = xu := by
  unfold supLo; split
  · exact Or.inr rfl
  · exact Or.inl rfl
theorem supHi_mem (a : Rat) (xl xu : Option Rat) : supHi a xl xu = xl ∨ supHi a xl xu = xu := by
  unfold supHi; split
  · exact Or.inl rfl
  · exact Or.inr rfl

theorem bound_within {lo hi : Option Rat} {v : Rat} (hc : Cons lo hi)
    (h : lo = some v ∨ hi = some v) : Within1 lo hi v := by
  rcases h with h | h
  · exact ⟨fun l hl => by rw [h] at hl; cases hl; exact Rat.le_refl, fun u hu => hc v u h hu⟩
  · exact ⟨fun l hl => hc l v hl h, fun u hu => by rw [h] at hu; cases hu; exact Rat.le_refl⟩

theorem within_none {v : Rat} : Within1 none none v := by
  constructor <;> intro _ h <;> cases h

theorem not_within {lo hi : Option Rat} {v : Rat} (h : ¬ Within1 lo hi v) :
    (∃ p, lo = some p ∧ v < p) ∨ (∃ p, hi = some p ∧ p < v) := by
  cases lo <;> cases hi <;> simp [Within1] at h ⊢ <;> grind

theorem opsub_some {p q : Option Rat} {a w : Rat} :
    opsub p q a = some w ↔ ∃ p' q', p = some p' ∧ q = some q' ∧ w = p' - a * q' := by
  cases p <;> cases q <;> simp [opsub] <;> grind

/-! ## The value rule of PRE-10.3, literally -/

/-- Step 1 test: r equals the widened bound `p − a·q`; then the value is `q`. -/
def hitBound (a r : Rat) (p q : Option Rat) : Option Rat :=
  match p, q with
  | some p, some q => if r = p - a * q then some q else none
  | _, _ => none

/-- (1) r equals a finite widened bound (the lower one tried first): the bound of x_j that
    supplied it. -/
def step1 (a r : Rat) (rl ru xl xu : Option Rat) : Option Rat :=
  match hitBound a r rl (supLo a xl xu) with
  | some t => some t
  | none => hitBound a r ru (supHi a xl xu)

def rowOK (rl ru : Option Rat) (v : Rat) : Bool :=
  (match rl with | some p => decide (p ≤ v) | none => true) &&
  (match ru with | some p => decide (v ≤ p) | none => true)

def tryBound (a r : Rat) (rl ru q : Option Rat) : Option Rat :=
  match q with
  | some q => if rowOK rl ru (r + a * q) = true then some q else none
  | none => none

/-- (2) a finite bound of x_j that keeps rl ≤ r + a·x_j ≤ ru, the lower one tried first. -/
def step2 (a r : Rat) (rl ru xl xu : Option Rat) : Option Rat :=
  match tryBound a r rl ru xl with
  | some t => some t
  | none => tryBound a r rl ru xu

/-- (3) (bound − r)/a for a finite original row bound, the lower one tried first. -/
def step3 (a r : Rat) (rl ru : Option Rat) : Option Rat :=
  match rl with
  | some p => some ((p - r) / a)
  | none => match ru with
    | some p => some ((p - r) / a)
    | none => none

/-- The rule: (1), else (2), else (3), else (4) 0. -/
def slackValue (a r : Rat) (rl ru xl xu : Option Rat) : Rat :=
  match step1 a r rl ru xl xu with
  | some t => t
  | none => match step2 a r rl ru xl xu with
    | some t => t
    | none => match step3 a r rl ru with
      | some t => t
      | none => 0

theorem hitBound_some {a r t : Rat} {p q : Option Rat} :
    hitBound a r p q = some t ↔ ∃ p', p = some p' ∧ q = some t ∧ r = p' - a * t := by
  cases p <;> cases q <;> simp [hitBound]
  rename_i p q
  by_cases h : r = p - a * q <;> simp [h] <;> grind

theorem rowOK_iff (rl ru : Option Rat) (v : Rat) : rowOK rl ru v = true ↔ Within1 rl ru v := by
  cases rl <;> cases ru <;> simp [rowOK, Within1]

theorem tryBound_some {a r t : Rat} {rl ru q : Option Rat} :
    tryBound a r rl ru q = some t ↔ q = some t ∧ Within1 rl ru (r + a * t) := by
  cases q with
  | none => simp [tryBound]
  | some q =>
    by_cases h : rowOK rl ru (r + a * q) = true
    · simp only [tryBound, h, ite_true]
      rw [rowOK_iff] at h
      constructor
      · intro e; cases e; exact ⟨rfl, h⟩
      · rintro ⟨e, _⟩; cases e; rfl
    · simp only [tryBound, h]
      rw [rowOK_iff] at h
      constructor
      · intro e; simp at e
      · rintro ⟨e, h'⟩; cases e; exact (h h').elim

theorem tryBound_none {a r : Rat} {rl ru q : Option Rat} :
    tryBound a r rl ru q = none → ∀ t, q = some t → ¬ Within1 rl ru (r + a * t) := by
  intro h t hq hw
  have := tryBound_some.mpr ⟨hq, hw⟩
  rw [h] at this; cases this

theorem step1_some {a r t : Rat} {rl ru xl xu : Option Rat} (h : step1 a r rl ru xl xu = some t) :
    (∃ p, rl = some p ∧ supLo a xl xu = some t ∧ r = p - a * t) ∨
    (∃ p, ru = some p ∧ supHi a xl xu = some t ∧ r = p - a * t) := by
  unfold step1 at h
  cases h1 : hitBound a r rl (supLo a xl xu) with
  | some t' =>
    rw [h1] at h; simp only [Option.some.injEq] at h; subst h
    exact Or.inl (hitBound_some.mp h1)
  | none =>
    rw [h1] at h
    exact Or.inr (hitBound_some.mp h)

theorem step1_good {a r t : Rat} {rl ru xl xu : Option Rat} (hx : Cons xl xu)
    (hr : Cons rl ru) (h : step1 a r rl ru xl xu = some t) : Good a r rl ru xl xu t := by
  rcases step1_some h with ⟨p, hp, hq, he⟩ | ⟨p, hp, hq, he⟩
  · refine ⟨bound_within hx ?_, ?_⟩
    · rcases supLo_mem a xl xu with e | e <;> rw [e] at hq
      · exact Or.inl hq
      · exact Or.inr hq
    · have : r + a * t = p := by grind
      rw [this]; exact bound_within hr (Or.inl hp)
  · refine ⟨bound_within hx ?_, ?_⟩
    · rcases supHi_mem a xl xu with e | e <;> rw [e] at hq
      · exact Or.inl hq
      · exact Or.inr hq
    · have : r + a * t = p := by grind
      rw [this]; exact bound_within hr (Or.inr hp)

theorem step2_some {a r t : Rat} {rl ru xl xu : Option Rat} (h : step2 a r rl ru xl xu = some t) :
    (xl = some t ∨ xu = some t) ∧ Within1 rl ru (r + a * t) := by
  unfold step2 at h
  cases h1 : tryBound a r rl ru xl with
  | some t' =>
    rw [h1] at h; simp only [Option.some.injEq] at h; subst h
    have := tryBound_some.mp h1
    exact ⟨Or.inl this.1, this.2⟩
  | none =>
    rw [h1] at h
    have := tryBound_some.mp h
    exact ⟨Or.inr this.1, this.2⟩

theorem step2_good {a r t : Rat} {rl ru xl xu : Option Rat} (hx : Cons xl xu)
    (h : step2 a r rl ru xl xu = some t) : Good a r rl ru xl xu t :=
  ⟨bound_within hx (step2_some h).1, (step2_some h).2⟩

theorem step2_none {a r : Rat} {rl ru xl xu : Option Rat} (h : step2 a r rl ru xl xu = none) :
    tryBound a r rl ru xl = none ∧ tryBound a r rl ru xu = none := by
  unfold step2 at h
  cases h1 : tryBound a r rl ru xl with
  | some t' => rw [h1] at h; cases h
  | none => rw [h1] at h; exact ⟨rfl, h⟩

theorem step3_some {a r t : Rat} {rl ru : Option Rat} (h : step3 a r rl ru = some t) :
    (∃ p, rl = some p ∧ t = (p - r) / a) ∨ (rl = none ∧ ∃ p, ru = some p ∧ t = (p - r) / a) := by
  unfold step3 at h
  cases rl with
  | some p => simp at h; exact Or.inl ⟨p, rfl, h.symm⟩
  | none =>
    cases ru with
    | some p => simp at h; exact Or.inr ⟨rfl, p, rfl, h.symm⟩
    | none => cases h

/-- Step (3), reached only when (1) and (2) gave nothing, gives a feasible value. -/
theorem step3_good {a r t : Rat} {rl ru xl xu : Option Rat} (ha : a ≠ 0) (hr : Cons rl ru)
    (hw : Within1 (wLo a rl xl xu) (wHi a ru xl xu) r)
    (h2 : step2 a r rl ru xl xu = none) (h3 : step3 a r rl ru = some t) :
    Good a r rl ru xl xu t := by
  obtain ⟨n1, n2⟩ := step2_none h2
  have hfl := tryBound_none n1
  have hfu := tryBound_none n2
  have hwl : ∀ p q, rl = some p → supLo a xl xu = some q → p - a * q ≤ r := by
    intro p q h1 h2; exact hw.1 _ (by unfold wLo; rw [h1, h2]; rfl)
  have hwh : ∀ p q, ru = some p → supHi a xl xu = some q → r ≤ p - a * q := by
    intro p q h1 h2; exact hw.2 _ (by unfold wHi; rw [h1, h2]; rfl)
  rcases step3_some h3 with ⟨p, hp, ht⟩ | ⟨hn, p, hp, ht⟩
  · have hat : a * t = p - r := by rw [ht]; grind
    refine ⟨⟨fun l hl => ?_, fun u hu => ?_⟩, ?_⟩
    · by_cases hs : 0 < a
      · rw [scale_pos hs, hat]
        rcases not_within (hfl l hl) with ⟨p2, h4, h5⟩ | ⟨p2, h4, h5⟩
        · rw [hp] at h4; cases h4; grind
        · have := hwh p2 l h4 (by rw [supHi_pos hs]; exact hl); grind
      · have hs' : a < 0 := by grind
        rw [scale_neg hs', hat]
        have := hwl p l hp (by rw [supLo_neg hs']; exact hl); grind
    · by_cases hs : 0 < a
      · rw [scale_pos hs, hat]
        have := hwl p u hp (by rw [supLo_pos hs]; exact hu); grind
      · have hs' : a < 0 := by grind
        rw [scale_neg hs', hat]
        rcases not_within (hfu u hu) with ⟨p2, h4, h5⟩ | ⟨p2, h4, h5⟩
        · rw [hp] at h4; cases h4; grind
        · have := hwh p2 u h4 (by rw [supHi_neg hs']; exact hu); grind
    · have : r + a * t = p := by grind
      rw [this]; exact bound_within hr (Or.inl hp)
  · have hat : a * t = p - r := by rw [ht]; grind
    refine ⟨⟨fun l hl => ?_, fun u hu => ?_⟩, ?_⟩
    · by_cases hs : 0 < a
      · rw [scale_pos hs, hat]
        have := hwh p l hp (by rw [supHi_pos hs]; exact hl); grind
      · have hs' : a < 0 := by grind
        rw [scale_neg hs', hat]
        rcases not_within (hfl l hl) with ⟨p2, h4, h5⟩ | ⟨p2, h4, h5⟩
        · rw [hn] at h4; cases h4
        · rw [hp] at h4; cases h4; grind
    · by_cases hs : 0 < a
      · rw [scale_pos hs, hat]
        rcases not_within (hfu u hu) with ⟨p2, h4, h5⟩ | ⟨p2, h4, h5⟩
        · rw [hn] at h4; cases h4
        · rw [hp] at h4; cases h4; grind
      · have hs' : a < 0 := by grind
        rw [scale_neg hs', hat]
        have := hwh p u hp (by rw [supHi_neg hs']; exact hu); grind
    · have : r + a * t = p := by grind
      rw [this]; exact bound_within hr (Or.inr hp)

/-- Step (4) is reached exactly when all four bounds are infinite. -/
theorem step4_iff (a r : Rat) (rl ru xl xu : Option Rat) :
    (step1 a r rl ru xl xu = none ∧ step2 a r rl ru xl xu = none ∧ step3 a r rl ru = none) ↔
    (rl = none ∧ ru = none ∧ xl = none ∧ xu = none) := by
  constructor
  · rintro ⟨_, h2, h3⟩
    have hrl : rl = none := by
      cases rl with
      | none => rfl
      | some p => simp [step3] at h3
    have hru : ru = none := by
      cases ru with
      | none => rfl
      | some p => subst hrl; simp [step3] at h3
    subst hrl hru
    obtain ⟨n1, n2⟩ := step2_none h2
    refine ⟨rfl, rfl, ?_, ?_⟩
    · cases xl with
      | none => rfl
      | some l => exact ((tryBound_none n1) l rfl within_none).elim
    · cases xu with
      | none => rfl
      | some u => exact ((tryBound_none n2) u rfl within_none).elim
  · rintro ⟨rfl, rfl, rfl, rfl⟩
    simp [step1, hitBound, step2, tryBound, step3]

/-- T3: the value is within [xl_j, xu_j] and keeps row i. -/
theorem slack_value_good (a r : Rat) (rl ru xl xu : Option Rat) (ha : a ≠ 0)
    (hx : Cons xl xu) (hr : Cons rl ru) (hw : Within1 (wLo a rl xl xu) (wHi a ru xl xu) r) :
    Good a r rl ru xl xu (slackValue a r rl ru xl xu) := by
  unfold slackValue
  cases h1 : step1 a r rl ru xl xu with
  | some t => exact step1_good hx hr h1
  | none =>
    cases h2 : step2 a r rl ru xl xu with
    | some t => exact step2_good hx h2
    | none =>
      cases h3 : step3 a r rl ru with
      | some t => exact step3_good ha hr hw h2 h3
      | none =>
        obtain ⟨e1, e2, e3, e4⟩ := (step4_iff a r rl ru xl xu).mp ⟨h1, h2, h3⟩
        subst e1 e2 e3 e4
        exact ⟨within_none, within_none⟩

/-! ## T1: the widened row is the projection -/

/-- T1, direction ⇒, with no hypothesis on the bounds. -/
theorem project_forward (a r t : Rat) (rl ru xl xu : Option Rat) (ha : a ≠ 0)
    (h : Good a r rl ru xl xu t) : Within1 (wLo a rl xl xu) (wHi a ru xl xu) r := by
  refine ⟨fun w hw => ?_, fun w hw => ?_⟩
  · unfold wLo at hw
    obtain ⟨p, q, hp, hq, rfl⟩ := opsub_some.mp hw
    have h1 := h.2.1 p hp
    by_cases hs : 0 < a
    · rw [supLo_pos hs] at hq
      have := (scale_pos hs).mp (h.1.2 q hq); grind
    · have hs' : a < 0 := by grind
      rw [supLo_neg hs'] at hq
      have := (scale_neg hs').mp (h.1.1 q hq); grind
  · unfold wHi at hw
    obtain ⟨p, q, hp, hq, rfl⟩ := opsub_some.mp hw
    have h1 := h.2.2 p hp
    by_cases hs : 0 < a
    · rw [supHi_pos hs] at hq
      have := (scale_pos hs).mp (h.1.1 q hq); grind
    · have hs' : a < 0 := by grind
      rw [supHi_neg hs'] at hq
      have := (scale_neg hs').mp (h.1.2 q hq); grind

/-- T1 with the hypotheses it needs (both only for ⇐). -/
theorem project_iff (a r : Rat) (rl ru xl xu : Option Rat) (ha : a ≠ 0)
    (hx : Cons xl xu) (hr : Cons rl ru) :
    (∃ t, Good a r rl ru xl xu t) ↔ Within1 (wLo a rl xl xu) (wHi a ru xl xu) r :=
  ⟨fun ⟨t, ht⟩ => project_forward a r t rl ru xl xu ha ht,
   fun hw => ⟨_, slack_value_good a r rl ru xl xu ha hx hr hw⟩⟩

/-- T1 as worded is FALSE with crossed column bounds: a = 1, xl = 1 > xu = 0, row free, r = 0. -/
theorem project_crossed_column :
    ¬ ((∃ t, Good 1 0 none none (some 1) (some 0) t) ↔
       Within1 (wLo 1 none (some 1) (some 0)) (wHi 1 none (some 1) (some 0)) 0) := by
  intro h
  obtain ⟨t, ht⟩ := h.mpr ⟨fun w hw => by simp [wLo, opsub] at hw,
    fun w hw => by simp [wHi, opsub] at hw⟩
  have := ht.1.1 1 rfl
  have := ht.1.2 0 rfl
  grind

/-- T1 as worded is FALSE with crossed row bounds: a = 1, rl = 1 > ru = 0, column free, r = 0. -/
theorem project_crossed_row :
    ¬ ((∃ t, Good 1 0 (some 1) (some 0) none none t) ↔
       Within1 (wLo 1 (some 1) none none) (wHi 1 (some 0) none none) 0) := by
  intro h
  obtain ⟨t, ht⟩ := h.mpr ⟨fun w hw => by simp [wLo, opsub, supLo] at hw,
    fun w hw => by simp [wHi, opsub, supHi] at hw⟩
  have := ht.2.1 1 rfl
  have := ht.2.2 0 rfl
  grind

/-! ## T2: the reduced problem is the same problem -/

/-- The reduced problem: column j emptied (entries, cost 0, bounds none), row i widened. -/
def slackReduce (P : LP m n) (i : Fin m) (j : Fin n) : LP m n where
  A := fun k => zeroAt (P.A k) j
  c := zeroAt P.c j
  rl := fun k => if k = i then wLo (P.A i j) (P.rl i) (P.xl j) (P.xu j) else P.rl k
  ru := fun k => if k = i then wHi (P.A i j) (P.ru i) (P.xl j) (P.xu j) else P.ru k
  xl := fun k => if k = j then none else P.xl k
  xu := fun k => if k = j then none else P.xu k

/-- The setting of P5: j is in row i only, a = A_ij ≠ 0, c_j = 0, and T1's hypotheses. -/
def SlackSetting (P : LP m n) (i : Fin m) (j : Fin n) : Prop :=
  (∀ k, k ≠ i → P.A k j = 0) ∧ P.A i j ≠ 0 ∧ P.c j = 0 ∧
  Cons (P.xl j) (P.xu j) ∧ Cons (P.rl i) (P.ru i)

/-- The postsolved value of x_j: the rule of T3 at r = the reduced activity of row i. -/
def postValue (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat) : Rat :=
  slackValue (P.A i j) (act (slackReduce P i j) x i) (P.rl i) (P.ru i) (P.xl j) (P.xu j)

theorem slack_act (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat) (t : Rat) (k : Fin m) :
    act P (setv x j t) k = act (slackReduce P i j) x k + P.A k j * t :=
  dot_setv_zeroAt _ _ _ _

theorem slack_obj (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat) (t : Rat) :
    obj P (setv x j t) = obj (slackReduce P i j) x + P.c j * t :=
  dot_setv_zeroAt _ _ _ _

theorem setv_same (x : Fin n → Rat) (j : Fin n) : setv x j (x j) = x := by
  funext k; by_cases h : k = j
  · subst h; simp [setv]
  · simp [setv, h]

theorem slack_feasible_of_reduced (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat)
    (hS : SlackSetting P i j) (hf : Feasible (slackReduce P i j) x) :
    Feasible P (setv x j (postValue P i j x)) := by
  obtain ⟨hcol, ha, _, hx, hr⟩ := hS
  have hw := hf.1 i
  simp only [slackReduce, ite_true] at hw
  have hg := slack_value_good (P.A i j) (act (slackReduce P i j) x i) _ _ _ _ ha hx hr hw
  refine ⟨fun k => ?_, fun k => ?_⟩
  · rw [slack_act P i j]
    by_cases hk : k = i
    · rw [hk]; exact hg.2
    · rw [hcol k hk, Rat.zero_mul, Rat.add_zero]
      have := hf.1 k
      simp only [slackReduce, hk, ite_false] at this
      exact this
  · by_cases hk : k = j
    · rw [hk, setv_self]; exact hg.1
    · rw [setv_other _ _ _ _ hk]
      have := hf.2 k
      simp only [slackReduce, hk, ite_false] at this
      exact this

theorem reduced_of_slack_feasible (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat)
    (t : Rat) (hS : SlackSetting P i j) (hf : Feasible P (setv x j t)) :
    Feasible (slackReduce P i j) x := by
  obtain ⟨hcol, ha, _, _, _⟩ := hS
  refine ⟨fun k => ?_, fun k => ?_⟩
  · by_cases hk : k = i
    · rw [hk]
      simp only [slackReduce, ite_true]
      apply project_forward (P.A i j) _ t _ _ _ _ ha
      refine ⟨?_, ?_⟩
      · have := hf.2 j; rw [setv_self] at this; exact this
      · have := hf.1 i; rw [slack_act P i j] at this; exact this
    · have := hf.1 k
      rw [slack_act P i j, hcol k hk, Rat.zero_mul, Rat.add_zero] at this
      simp only [slackReduce, hk, ite_false]
      exact this
  · by_cases hk : k = j
    · simp only [slackReduce, hk, ite_true]; exact within_none
    · have := hf.2 k
      rw [setv_other _ _ _ _ hk] at this
      simp only [slackReduce, hk, ite_false]
      exact this

/-- T2: x′ is feasible for P′ iff some value of x_j makes it feasible for P. -/
theorem slack_same_feasible (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat)
    (hS : SlackSetting P i j) :
    Feasible (slackReduce P i j) x ↔ ∃ t, Feasible P (setv x j t) :=
  ⟨fun h => ⟨_, slack_feasible_of_reduced P i j x hS h⟩,
   fun ⟨t, h⟩ => reduced_of_slack_feasible P i j x t hS h⟩

/-- T2: the objective is the same (c_j = 0). -/
theorem slack_obj_same (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat) (t : Rat)
    (hS : SlackSetting P i j) : obj P (setv x j t) = obj (slackReduce P i j) x := by
  rw [slack_obj P i j, hS.2.2.1]; grind

theorem slack_feasible_iff (P : LP m n) (i : Fin m) (j : Fin n) (hS : SlackSetting P i j) :
    (∃ x, Feasible P x) ↔ ∃ x, Feasible (slackReduce P i j) x := by
  constructor
  · rintro ⟨x, hx⟩
    rw [← setv_same x j] at hx
    exact ⟨x, reduced_of_slack_feasible P i j x _ hS hx⟩
  · rintro ⟨x, hx⟩; exact ⟨_, slack_feasible_of_reduced P i j x hS hx⟩

theorem slack_optimal_extends (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat)
    (hS : SlackSetting P i j) (h : Optimal (slackReduce P i j) x) :
    Optimal P (setv x j (postValue P i j x)) := by
  refine ⟨slack_feasible_of_reduced P i j x hS h.1, fun z hz => ?_⟩
  rw [← setv_same z j] at hz
  have h1 := h.2 z (reduced_of_slack_feasible P i j z _ hS hz)
  rw [slack_obj_same P i j x _ hS]
  have := slack_obj_same P i j z (z j) hS
  rw [setv_same] at this
  rw [this]; exact h1

theorem slack_unbounded_iff (P : LP m n) (i : Fin m) (j : Fin n) (hS : SlackSetting P i j) :
    Unbounded P ↔ Unbounded (slackReduce P i j) := by
  constructor
  · intro h B
    obtain ⟨z, hz, hb⟩ := h B
    rw [← setv_same z j] at hz hb
    exact ⟨z, reduced_of_slack_feasible P i j z _ hS hz, by rw [← slack_obj_same P i j z _ hS]; exact hb⟩
  · intro h B
    obtain ⟨z, hz, hb⟩ := h B
    exact ⟨_, slack_feasible_of_reduced P i j z hS hz, by rw [slack_obj_same P i j z _ hS]; exact hb⟩

/-! ## T4: the duals do not move -/

theorem slack_rc_j (P : LP m n) (i : Fin m) (j : Fin n) (y : Fin m → Rat)
    (hS : SlackSetting P i j) : rc P y j = -(P.A i j * y i) := by
  obtain ⟨hcol, _, hc, _, _⟩ := hS
  unfold rc
  have e : (fun k => P.A k j * y k) = fun k => if k = i then P.A i j * y i else 0 := by
    funext k
    by_cases hk : k = i
    · subst hk; simp
    · simp [hk, hcol k hk]
  rw [e, sumN_single, hc]; grind

theorem slack_rc_other (P : LP m n) (i : Fin m) (j : Fin n) (y : Fin m → Rat) (k : Fin n)
    (hk : k ≠ j) : rc (slackReduce P i j) y k = rc P y k := by
  simp [rc, slackReduce, zeroAt, hk]

/-- r at the widened lower bound: the rule gives the bound of x_j that supplied it, and the
    row sits at its original lower bound. -/
theorem wLo_hit {a r : Rat} {rl ru xl xu : Option Rat} (h : wLo a rl xl xu = some r) :
    ∃ p q, rl = some p ∧ supLo a xl xu = some q ∧ slackValue a r rl ru xl xu = q ∧
      r + a * q = p := by
  unfold wLo at h
  obtain ⟨p, q, hp, hq, hrq⟩ := opsub_some.mp h
  have h1 : step1 a r rl ru xl xu = some q := by
    unfold step1; rw [hitBound_some.mpr ⟨p, hp, hq, hrq⟩]
  refine ⟨p, q, hp, hq, by unfold slackValue; rw [h1], by grind⟩

/-- r at the widened upper bound: the same, with the upper bounds.  When r is at both widened
    bounds, the column is fixed and the row an equation (so both choices agree). -/
theorem wHi_hit {a r : Rat} {rl ru xl xu : Option Rat} (ha : a ≠ 0) (hx : Cons xl xu)
    (hr : Cons rl ru) (h : wHi a ru xl xu = some r) :
    ∃ p q, ru = some p ∧ supHi a xl xu = some q ∧ slackValue a r rl ru xl xu = q ∧
      r + a * q = p := by
  unfold wHi at h
  obtain ⟨p, q, hp, hq, hrq⟩ := opsub_some.mp h
  cases hl : hitBound a r rl (supLo a xl xu) with
  | none =>
    have h1 : step1 a r rl ru xl xu = some q := by
      unfold step1; rw [hl, hitBound_some.mpr ⟨p, hp, hq, hrq⟩]
    exact ⟨p, q, hp, hq, by unfold slackValue; rw [h1], by grind⟩
  | some q1 =>
    have h1 : step1 a r rl ru xl xu = some q1 := by unfold step1; rw [hl]
    obtain ⟨p1, hp1, hq1, hr1⟩ := hitBound_some.mp hl
    have hpp := hr p1 p hp1 hp
    have hqq : q1 = q := by
      by_cases hs : 0 < a
      · rw [supLo_pos hs] at hq1; rw [supHi_pos hs] at hq
        have h3 := hx q q1 hq hq1
        have h4 := (scale_pos hs).mp h3
        have h5 : a * q1 ≤ a * q := by grind
        have := (scale_pos hs).mpr h5
        grind
      · have hs' : a < 0 := by grind
        rw [supLo_neg hs'] at hq1; rw [supHi_neg hs'] at hq
        have h3 := hx q1 q hq1 hq
        have h4 := (scale_neg hs').mp h3
        have h5 : a * q1 ≤ a * q := by grind
        have := (scale_neg hs').mpr h5
        grind
    subst hqq
    exact ⟨p, q1, hp, hq, by unfold slackValue; rw [h1], by grind⟩

theorem neg_prod_pos {a y : Rat} (h : 0 < -(a * y)) : (0 < a ∧ y < 0) ∨ (a < 0 ∧ 0 < y) := by
  by_cases ha : 0 < a
  · by_cases hy : y < 0
    · exact Or.inl ⟨ha, hy⟩
    · have := Rat.mul_nonneg (Rat.le_of_lt ha) (show 0 ≤ y by grind); grind
  · by_cases hy : 0 < y
    · by_cases ha0 : a = 0
      · subst ha0; grind
      · exact Or.inr ⟨by grind, hy⟩
    · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -y by grind); grind

theorem neg_prod_neg {a y : Rat} (h : -(a * y) < 0) : (0 < a ∧ 0 < y) ∨ (a < 0 ∧ y < 0) := by
  by_cases ha : 0 < a
  · by_cases hy : 0 < y
    · exact Or.inl ⟨ha, hy⟩
    · have := Rat.mul_nonneg (Rat.le_of_lt ha) (show 0 ≤ -y by grind); grind
  · by_cases hy : y < 0
    · by_cases ha0 : a = 0
      · subst ha0; grind
      · exact Or.inr ⟨by grind, hy⟩
    · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ y by grind); grind

/-- T4: the postsolved pair (setv x′ j t, y), t by the rule of T3, satisfies KKT for P, and
    d_j = −a·y_i. -/
theorem slack_postsolve_kkt (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat)
    (y : Fin m → Rat) (hS : SlackSetting P i j)
    (hf : Feasible (slackReduce P i j) x) (hs : RowSign (slackReduce P i j) y)
    (hrc : RowCompl (slackReduce P i j) x y)
    (hcc : ∀ k, k ≠ j → ColComplAt (slackReduce P i j) x y k) :
    KKT P (setv x j (postValue P i j x)) y ∧ rc P y j = -(P.A i j * y i) := by
  have hS' := hS
  obtain ⟨hcol, ha, _, hx, hr⟩ := hS'
  have hrcj := slack_rc_j P i j y hS
  -- the reduced row i at its widened bounds
  have hlo : 0 < y i → wLo (P.A i j) (P.rl i) (P.xl j) (P.xu j) =
      some (act (slackReduce P i j) x i) := by
    intro hy; have := (hrc i).1 hy; simp only [slackReduce, ite_true] at this; exact this
  have hhi : y i < 0 → wHi (P.A i j) (P.ru i) (P.xl j) (P.xu j) =
      some (act (slackReduce P i j) x i) := by
    intro hy; have := (hrc i).2 hy; simp only [slackReduce, ite_true] at this; exact this
  refine ⟨⟨slack_feasible_of_reduced P i j x hS hf, fun k => ⟨fun hn => ?_, fun hn => ?_⟩,
    fun k => ⟨fun hy => ?_, fun hy => ?_⟩, fun k => ?_⟩, hrcj⟩
  · apply (hs k).1
    by_cases hk : k = i
    · rw [hk] at hn ⊢; simp only [slackReduce, ite_true]; unfold wLo; rw [hn]; rfl
    · simp only [slackReduce, hk, ite_false]; exact hn
  · apply (hs k).2
    by_cases hk : k = i
    · rw [hk] at hn ⊢; simp only [slackReduce, ite_true]; unfold wHi; rw [hn]; rfl
    · simp only [slackReduce, hk, ite_false]; exact hn
  · by_cases hk : k = i
    · rw [hk] at hy ⊢
      obtain ⟨p, q, hp, _, hv, he⟩ := wLo_hit (hlo hy)
      rw [slack_act P i j, hp]; unfold postValue; rw [hv, he]
    · have := (hrc k).1 hy
      simp only [slackReduce, hk, ite_false] at this
      rw [slack_act P i j, hcol k hk, Rat.zero_mul, Rat.add_zero]; exact this
  · by_cases hk : k = i
    · rw [hk] at hy ⊢
      obtain ⟨p, q, hp, _, hv, he⟩ := wHi_hit ha hx hr (hhi hy)
      rw [slack_act P i j, hp]; unfold postValue; rw [hv, he]
    · have := (hrc k).2 hy
      simp only [slackReduce, hk, ite_false] at this
      rw [slack_act P i j, hcol k hk, Rat.zero_mul, Rat.add_zero]; exact this
  · by_cases hk : k = j
    · rw [hk]
      refine ⟨fun hpos => ?_, fun hneg => ?_⟩
      · rw [hrcj] at hpos
        rw [setv_self]; unfold postValue
        rcases neg_prod_pos hpos with ⟨hs1, hy⟩ | ⟨hs1, hy⟩
        · obtain ⟨p, q, _, hq, hv, _⟩ := wHi_hit ha hx hr (hhi hy)
          rw [supHi_pos hs1] at hq; rw [hv, hq]
        · obtain ⟨p, q, _, hq, hv, _⟩ := wLo_hit (rl := P.rl i) (ru := P.ru i) (hlo hy)
          rw [supLo_neg hs1] at hq; rw [hv, hq]
      · rw [hrcj] at hneg
        rw [setv_self]; unfold postValue
        rcases neg_prod_neg hneg with ⟨hs1, hy⟩ | ⟨hs1, hy⟩
        · obtain ⟨p, q, _, hq, hv, _⟩ := wLo_hit (rl := P.rl i) (ru := P.ru i) (hlo hy)
          rw [supLo_pos hs1] at hq; rw [hv, hq]
        · obtain ⟨p, q, _, hq, hv, _⟩ := wHi_hit ha hx hr (hhi hy)
          rw [supHi_neg hs1] at hq; rw [hv, hq]
    · obtain ⟨c1, c2⟩ := hcc k hk
      rw [slack_rc_other P i j y k hk] at c1 c2
      show (0 < rc P y k → P.xl k = some (setv x j _ k)) ∧
        (rc P y k < 0 → P.xu k = some (setv x j _ k))
      rw [setv_other _ _ _ _ hk]
      simp only [slackReduce, hk, ite_false] at c1 c2
      exact ⟨c1, c2⟩

/-- T4 corollary: the postsolved point is optimal for P. -/
theorem slack_postsolve_optimal (P : LP m n) (i : Fin m) (j : Fin n) (x : Fin n → Rat)
    (y : Fin m → Rat) (hS : SlackSetting P i j)
    (hf : Feasible (slackReduce P i j) x) (hs : RowSign (slackReduce P i j) y)
    (hrc : RowCompl (slackReduce P i j) x y)
    (hcc : ∀ k, k ≠ j → ColComplAt (slackReduce P i j) x y k) :
    Optimal P (setv x j (postValue P i j x)) := by
  have h := (slack_postsolve_kkt P i j x y hS hf hs hrc hcc).1
  exact ⟨h.1, kkt_optimal P _ y h⟩

/-! ## T5: the basis -/

/-- Column of structural k in `[A −I]`. -/
def colP (P : LP m n) (k : Fin n) : Fin m → Rat := fun row => P.A row k

/-- Column of row i's logical in `[A −I]`: −e_i. -/
def logCol (i : Fin m) : Fin m → Rat := fun row => if row = i then -1 else 0

/-- A family of m vectors of length m is injective as a linear map. -/
def Indep (b : Fin m → Fin m → Rat) : Prop :=
  ∀ v : Fin m → Rat, (∀ row, sumN m (fun k => v k * b k row) = 0) → ∀ k, v k = 0

/-- Number of `true` entries. -/
def count (s : Fin n → Bool) : Rat := sumN n (fun k => if s k then 1 else 0)

/-- `s` with entry `j` set to `b`. -/
def updB (s : Fin n → Bool) (j : Fin n) (b : Bool) : Fin n → Bool :=
  fun k => if k = j then b else s k

/-- The column of x_j is a·e_i = (−a)·(−e_i). -/
theorem slack_column_is_multiple (P : LP m n) (i : Fin m) (j : Fin n)
    (hcol : ∀ k, k ≠ i → P.A k j = 0) : ∀ row, colP P j row = (-(P.A i j)) * logCol i row := by
  intro row
  by_cases h : row = i
  · subst h; simp [colP, logCol]; grind
  · simp [colP, logCol, h, hcol row h]

/-- Scaling one vector of an injective family by s ≠ 0 keeps it injective. -/
theorem scale_one_keeps_indep (b : Fin m → Fin m → Rat) (p : Fin m) (s : Rat) (hs : s ≠ 0)
    (h : Indep b) : Indep (fun k row => if k = p then s * b p row else b k row) := by
  intro v hv
  have hw := h (fun k => if k = p then s * v k else v k) (by
    intro row
    rw [← hv row]
    apply sumN_congr
    intro k
    by_cases hk : k = p
    · subst hk; simp; grind
    · simp [hk])
  intro k
  have hk' := hw k
  by_cases hk : k = p
  · subst hk; simp at hk'; grind
  · simp [hk] at hk'; exact hk'

/-- (γ): replacing logical i's column by x_j's keeps a nonsingular basis nonsingular. -/
theorem gamma_exchange_nonsingular (P : LP m n) (i : Fin m) (j : Fin n)
    (hcol : ∀ k, k ≠ i → P.A k j = 0) (ha : P.A i j ≠ 0)
    (b : Fin m → Fin m → Rat) (p : Fin m) (hb : b p = logCol i) (h : Indep b) :
    Indep (fun k => if k = p then colP P j else b k) := by
  have e : (fun k => if k = p then colP P j else b k) =
      (fun k row => if k = p then (-(P.A i j)) * b p row else b k row) := by
    funext k row
    by_cases hk : k = p
    · simp only [hk, ite_true]; rw [hb]; exact slack_column_is_multiple P i j hcol row
    · simp [hk]
  rw [e]
  exact scale_one_keeps_indep b p _ (by grind) h

theorem count_updB (s : Fin n → Bool) (j : Fin n) (b : Bool) :
    count (updB s j b) = count s + ((if b then 1 else 0) - (if s j then 1 else 0)) := by
  unfold count
  have e : (fun k => if updB s j b k then (1 : Rat) else 0) =
      (fun k => (if s k then 1 else 0) +
        (if k = j then ((if b then 1 else 0) - (if s j then 1 else 0)) else 0)) := by
    funext k
    by_cases hk : k = j
    · subst hk; simp only [updB, ite_true]
      cases b <;> cases h : s k <;> simp <;> grind
    · simp [updB, hk]; grind
  rw [e, sumN_add, sumN_single]

/-- (γ): x_j enters (was not basic), logical i leaves (was basic): m basic variables stay m. -/
theorem gamma_count (sB : Fin n → Bool) (sL : Fin m → Bool) (j : Fin n) (i : Fin m)
    (hj : sB j = false) (hi : sL i = true) :
    count (updB sB j true) + count (updB sL i false) = count sB + count sL := by
  rw [count_updB, count_updB, hj, hi]; simp; grind

/-- (α), (β): the statuses are unchanged (x_j nonbasic, logical i as in P′), so the basic set is
    the same set, and every structural column other than j is the same vector in P and P′. -/
theorem alpha_beta_same_columns (P : LP m n) (i : Fin m) (j : Fin n) (k : Fin n) (hk : k ≠ j) :
    colP (slackReduce P i j) k = colP P k := by
  funext row; simp [colP, slackReduce, zeroAt, hk]

/-- (β) values: step (2) puts x_j at one of its finite bounds and keeps the row. -/
theorem beta_value {a r t : Rat} {rl ru xl xu : Option Rat}
    (h1 : step1 a r rl ru xl xu = none) (h2 : step2 a r rl ru xl xu = some t) :
    slackValue a r rl ru xl xu = t ∧ (xl = some t ∨ xu = some t) ∧ Within1 rl ru (r + a * t) := by
  refine ⟨by unfold slackValue; rw [h1, h2], step2_some h2⟩

/-- (γ) values: step (3) puts row i at one of its finite original bounds. -/
theorem gamma_value {a r t : Rat} {rl ru xl xu : Option Rat} (ha : a ≠ 0)
    (h1 : step1 a r rl ru xl xu = none) (h2 : step2 a r rl ru xl xu = none)
    (h3 : step3 a r rl ru = some t) :
    slackValue a r rl ru xl xu = t ∧ ∃ p, (rl = some p ∨ ru = some p) ∧ r + a * t = p := by
  refine ⟨by unfold slackValue; rw [h1, h2, h3], ?_⟩
  rcases step3_some h3 with ⟨p, hp, ht⟩ | ⟨_, p, hp, ht⟩
  · exact ⟨p, Or.inl hp, by rw [ht]; grind⟩
  · exact ⟨p, Or.inr hp, by rw [ht]; grind⟩

/-- Every value of the rule puts x_j at a finite bound, or row i at a finite bound, or is the
    0 of step (4) (all four bounds infinite). -/
theorem rule_value_cases (a r : Rat) (rl ru xl xu : Option Rat) (ha : a ≠ 0) :
    let t := slackValue a r rl ru xl xu
    (xl = some t ∨ xu = some t) ∨ (∃ p, (rl = some p ∨ ru = some p) ∧ r + a * t = p) ∨
    (rl = none ∧ ru = none ∧ xl = none ∧ xu = none ∧ t = 0) := by
  intro t
  cases h1 : step1 a r rl ru xl xu with
  | some q =>
    have ht : t = q := by show slackValue a r rl ru xl xu = q; unfold slackValue; rw [h1]
    rw [ht]
    rcases step1_some h1 with ⟨p, _, hq, _⟩ | ⟨p, _, hq, _⟩
    · rcases supLo_mem a xl xu with e | e <;> rw [e] at hq
      · exact Or.inl (Or.inl hq)
      · exact Or.inl (Or.inr hq)
    · rcases supHi_mem a xl xu with e | e <;> rw [e] at hq
      · exact Or.inl (Or.inl hq)
      · exact Or.inl (Or.inr hq)
  | none =>
    cases h2 : step2 a r rl ru xl xu with
    | some q =>
      have := beta_value h1 h2
      rw [show t = q from this.1]; exact Or.inl this.2.1
    | none =>
      cases h3 : step3 a r rl ru with
      | some q =>
        have := gamma_value ha h1 h2 h3
        rw [show t = q from this.1]; exact Or.inr (Or.inl this.2)
      | none =>
        obtain ⟨e1, e2, e3, e4⟩ := (step4_iff a r rl ru xl xu).mp ⟨h1, h2, h3⟩
        refine Or.inr (Or.inr ⟨e1, e2, e3, e4, ?_⟩)
        show slackValue a r rl ru xl xu = 0
        unfold slackValue; rw [h1, h2, h3]

/-! ## T6: a row left without bounds -/

theorem hitBound_opsub {a r t : Rat} {p q : Option Rat} (h : hitBound a r p q = some t) :
    opsub p q a = some r := by
  obtain ⟨p', hp, hq, hr⟩ := hitBound_some.mp h
  rw [hp, hq, hr]; rfl

/-- Both widened bounds infinite: step (1) never fires. -/
theorem free_widened_step1 {a r : Rat} {rl ru xl xu : Option Rat}
    (hl : wLo a rl xl xu = none) (hh : wHi a ru xl xu = none) : step1 a r rl ru xl xu = none := by
  unfold step1
  cases h1 : hitBound a r rl (supLo a xl xu) with
  | some t => have := hitBound_opsub h1; unfold wLo at hl; rw [hl] at this; cases this
  | none =>
    cases h2 : hitBound a r ru (supHi a xl xu) with
    | some t => have := hitBound_opsub h2; unfold wHi at hh; rw [hh] at this; cases this
    | none => rfl

/-- Both widened bounds infinite: the value is feasible for every r. -/
theorem free_widened_good (a r : Rat) (rl ru xl xu : Option Rat) (ha : a ≠ 0)
    (hx : Cons xl xu) (hr : Cons rl ru) (hl : wLo a rl xl xu = none) (hh : wHi a ru xl xu = none) :
    Good a r rl ru xl xu (slackValue a r rl ru xl xu) :=
  slack_value_good a r rl ru xl xu ha hx hr (by rw [hl, hh]; exact within_none)

/-- A reduced row with no bounds has y_i = 0 under the row sign rule. -/
theorem free_widened_dual_zero (P : LP m n) (i : Fin m) (j : Fin n) (y : Fin m → Rat)
    (hs : RowSign (slackReduce P i j) y)
    (hl : wLo (P.A i j) (P.rl i) (P.xl j) (P.xu j) = none)
    (hh : wHi (P.A i j) (P.ru i) (P.xl j) (P.xu j) = none) : y i = 0 := by
  have h1 := (hs i).1 (by simp only [slackReduce, ite_true]; exact hl)
  have h2 := (hs i).2 (by simp only [slackReduce, ite_true]; exact hh)
  grind

/-- The value when the widened row is free: step (1) is skipped. -/
theorem free_widened_value {a r : Rat} {rl ru xl xu : Option Rat}
    (hl : wLo a rl xl xu = none) (hh : wHi a ru xl xu = none) :
    slackValue a r rl ru xl xu =
      match step2 a r rl ru xl xu with
      | some t => t
      | none => match step3 a r rl ru with
        | some t => t
        | none => 0 := by
  unfold slackValue; rw [free_widened_step1 hl hh]

/-- The value when the original row has no bound: xl_j if finite, else xu_j if finite, else 0. -/
theorem free_row_value (a r : Rat) (xl xu : Option Rat) :
    slackValue a r none none xl xu = xl.getD (xu.getD 0) := by
  cases xl <;> cases xu <;> simp [slackValue, step1, hitBound, step2, tryBound, rowOK, step3]

/-! ## T7: integer columns -/

def IntegralOn (I : Fin n → Prop) (x : Fin n → Rat) : Prop := ∀ k, I k → ∃ z : Int, x k = z

theorem fin1_eq (k : Fin 1) : k = 0 := Fin.ext (by have := k.isLt; simp)

/-- x ∈ [0, 1] integer, row x = 1/2: the slack of P5 if x_j were allowed to be integer. -/
def intLP : LP 1 1 where
  A := fun _ _ => 1
  c := fun _ => 0
  rl := fun _ => some (1/2)
  ru := fun _ => some (1/2)
  xl := fun _ => some 0
  xu := fun _ => some 1

/-- T7: for an integer slack the rule is WRONG: P′ has an integral feasible point, P has none. -/
theorem integer_slack_counterexample :
    Feasible (slackReduce intLP 0 0) (fun _ => 0) ∧ IntegralOn (fun _ => True) (fun _ : Fin 1 => (0 : Rat)) ∧
    ¬ ∃ x, Feasible intLP x ∧ IntegralOn (fun _ => True) x := by
  refine ⟨⟨fun k => ?_, fun k => ?_⟩, fun k _ => ⟨0, by simp⟩, ?_⟩
  · rw [fin1_eq k]
    have hact : act (slackReduce intLP 0 0) (fun _ => 0) 0 = 0 := by
      simp [act, dot, sumN, zeroAt, slackReduce] <;> grind
    rw [hact]
    refine ⟨fun w hw => ?_, fun w hw => ?_⟩ <;>
      simp [slackReduce, wLo, wHi, opsub, supLo, supHi, intLP] at hw <;> grind
  · rw [fin1_eq k]
    exact ⟨fun w hw => by simp [slackReduce] at hw, fun w hw => by simp [slackReduce] at hw⟩
  · rintro ⟨x, hf, hI⟩
    have hact : act intLP x 0 = x 0 := by simp [act, dot, sumN, intLP]; grind
    have h1 := (hf.1 0).1 (1/2) rfl
    have h2 := (hf.1 0).2 (1/2) rfl
    rw [hact] at h1 h2
    obtain ⟨k, hk⟩ := hI 0 trivial
    have : ((2 * k : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; grind
    have := Rat.intCast_inj.mp this
    omega

theorem integral_setv_iff (I : Fin n → Prop) (x : Fin n → Rat) (j : Fin n) (t : Rat)
    (hj : ¬ I j) : IntegralOn I (setv x j t) ↔ IntegralOn I x := by
  constructor
  · intro h k hk
    have hkj : k ≠ j := fun e => hj (e ▸ hk)
    have := h k hk; rw [setv_other _ _ _ _ hkj] at this; exact this
  · intro h k hk
    have hkj : k ≠ j := fun e => hj (e ▸ hk)
    rw [setv_other _ _ _ _ hkj]; exact h k hk

/-- T7, the true form: integrality on a set I without j, the slack continuous: T2 holds. -/
theorem continuous_slack_mfeasible (P : LP m n) (i : Fin m) (j : Fin n) (I : Fin n → Prop)
    (x : Fin n → Rat) (hS : SlackSetting P i j) (hj : ¬ I j) :
    (Feasible (slackReduce P i j) x ∧ IntegralOn I x) ↔
    ∃ t, Feasible P (setv x j t) ∧ IntegralOn I (setv x j t) := by
  constructor
  · rintro ⟨hf, hI⟩
    exact ⟨_, slack_feasible_of_reduced P i j x hS hf, (integral_setv_iff I x j _ hj).mpr hI⟩
  · rintro ⟨t, hf, hI⟩
    exact ⟨reduced_of_slack_feasible P i j x t hS hf, (integral_setv_iff I x j t hj).mp hI⟩

/-- T7: an optimal integral point of P′ extends to an optimal integral point of P. -/
theorem continuous_slack_optimal_extends (P : LP m n) (i : Fin m) (j : Fin n) (I : Fin n → Prop)
    (x : Fin n → Rat) (hS : SlackSetting P i j) (hj : ¬ I j)
    (hx : Feasible (slackReduce P i j) x ∧ IntegralOn I x)
    (ho : ∀ z, Feasible (slackReduce P i j) z ∧ IntegralOn I z →
      obj (slackReduce P i j) x ≤ obj (slackReduce P i j) z) :
    (Feasible P (setv x j (postValue P i j x)) ∧ IntegralOn I (setv x j (postValue P i j x))) ∧
    ∀ z, Feasible P z ∧ IntegralOn I z → obj P (setv x j (postValue P i j x)) ≤ obj P z := by
  refine ⟨⟨slack_feasible_of_reduced P i j x hS hx.1, (integral_setv_iff I x j _ hj).mpr hx.2⟩,
    fun z ⟨hz, hI⟩ => ?_⟩
  rw [← setv_same z j] at hz
  have h1 := ho z ⟨reduced_of_slack_feasible P i j z _ hS hz, hI⟩
  rw [slack_obj_same P i j x _ hS]
  have := slack_obj_same P i j z (z j) hS
  rw [setv_same] at this
  rw [this]; exact h1
end SlackColumns

#print axioms SlackColumns.sumN_add
#print axioms SlackColumns.sumN_mul
#print axioms SlackColumns.sumN_zero
#print axioms SlackColumns.sumN_le
#print axioms SlackColumns.sumN_exchange
#print axioms SlackColumns.fin_cases_last
#print axioms SlackColumns.sumN_congr
#print axioms SlackColumns.sumN_neg
#print axioms SlackColumns.sumN_nonneg
#print axioms SlackColumns.sumN_single
#print axioms SlackColumns.mul_le_mul_of_nonneg
#print axioms SlackColumns.mul_le_mul_of_nonpos
#print axioms SlackColumns.dot_setv
#print axioms SlackColumns.act_setv
#print axioms SlackColumns.setv_self
#print axioms SlackColumns.setv_other
#print axioms SlackColumns.dot_setv_zeroAt
#print axioms SlackColumns.obj_split
#print axioms SlackColumns.kkt_optimal
#print axioms SlackColumns.scale_pos
#print axioms SlackColumns.scale_neg
#print axioms SlackColumns.supLo_pos
#print axioms SlackColumns.supLo_neg
#print axioms SlackColumns.supHi_pos
#print axioms SlackColumns.supHi_neg
#print axioms SlackColumns.supLo_mem
#print axioms SlackColumns.supHi_mem
#print axioms SlackColumns.bound_within
#print axioms SlackColumns.within_none
#print axioms SlackColumns.not_within
#print axioms SlackColumns.opsub_some
#print axioms SlackColumns.hitBound_some
#print axioms SlackColumns.rowOK_iff
#print axioms SlackColumns.tryBound_some
#print axioms SlackColumns.tryBound_none
#print axioms SlackColumns.step1_some
#print axioms SlackColumns.step1_good
#print axioms SlackColumns.step2_some
#print axioms SlackColumns.step2_good
#print axioms SlackColumns.step2_none
#print axioms SlackColumns.step3_some
#print axioms SlackColumns.step3_good
#print axioms SlackColumns.step4_iff
#print axioms SlackColumns.slack_value_good
#print axioms SlackColumns.project_forward
#print axioms SlackColumns.project_iff
#print axioms SlackColumns.project_crossed_column
#print axioms SlackColumns.project_crossed_row
#print axioms SlackColumns.slack_act
#print axioms SlackColumns.slack_obj
#print axioms SlackColumns.setv_same
#print axioms SlackColumns.slack_feasible_of_reduced
#print axioms SlackColumns.reduced_of_slack_feasible
#print axioms SlackColumns.slack_same_feasible
#print axioms SlackColumns.slack_obj_same
#print axioms SlackColumns.slack_feasible_iff
#print axioms SlackColumns.slack_optimal_extends
#print axioms SlackColumns.slack_unbounded_iff
#print axioms SlackColumns.slack_rc_j
#print axioms SlackColumns.slack_rc_other
#print axioms SlackColumns.wLo_hit
#print axioms SlackColumns.wHi_hit
#print axioms SlackColumns.neg_prod_pos
#print axioms SlackColumns.neg_prod_neg
#print axioms SlackColumns.slack_postsolve_kkt
#print axioms SlackColumns.slack_postsolve_optimal
#print axioms SlackColumns.slack_column_is_multiple
#print axioms SlackColumns.scale_one_keeps_indep
#print axioms SlackColumns.gamma_exchange_nonsingular
#print axioms SlackColumns.count_updB
#print axioms SlackColumns.gamma_count
#print axioms SlackColumns.alpha_beta_same_columns
#print axioms SlackColumns.beta_value
#print axioms SlackColumns.gamma_value
#print axioms SlackColumns.rule_value_cases
#print axioms SlackColumns.hitBound_opsub
#print axioms SlackColumns.free_widened_step1
#print axioms SlackColumns.free_widened_good
#print axioms SlackColumns.free_widened_dual_zero
#print axioms SlackColumns.free_widened_value
#print axioms SlackColumns.free_row_value
#print axioms SlackColumns.fin1_eq
#print axioms SlackColumns.integer_slack_counterexample
#print axioms SlackColumns.integral_setv_iff
#print axioms SlackColumns.continuous_slack_mfeasible
#print axioms SlackColumns.continuous_slack_optimal_extends

/-! ## Rays: the rule's direction of x_j (R1), the problem's ray (R2), the dual ray (R3)

  The keep-condition of `slackRay` is phrased with `Option.isSome` (a `Bool`, so the `if` is
  decidable without classical choice): the row direction ρ already respects the ORIGINAL row's
  finite bounds (ρ ≥ 0 when rl is finite, ρ ≤ 0 when ru is finite).  Then the slack does not
  move; otherwise it cancels the row's motion. -/

namespace SlackColumns

variable {m n : Nat}

/-- The slack's direction: 0 when ρ alone respects the original row's finite bounds, else −ρ/a. -/
def slackRay (a ρ : Rat) (rl ru : Option Rat) : Rat :=
  if (rl.isSome → 0 ≤ ρ) ∧ (ru.isSome → ρ ≤ 0) then 0 else -ρ / a

/-- `t` is a recession direction of x_j's box and of row i (row direction without j: ρ). -/
def RayGood (a ρ : Rat) (rl ru xl xu : Option Rat) (t : Rat) : Prop :=
  (rl ≠ none → 0 ≤ ρ + a * t) ∧ (ru ≠ none → ρ + a * t ≤ 0) ∧
  (xl ≠ none → 0 ≤ t) ∧ (xu ≠ none → t ≤ 0)

theorem ne_zero_cases {a : Rat} (ha : a ≠ 0) : a < 0 ∨ 0 < a := by
  by_cases hs : 0 < a
  · exact Or.inr hs
  · exact Or.inl (by grind)

theorem isSome_iff_ne_none' {o : Option Rat} : o.isSome = true ↔ o ≠ none := by
  cases o <;> simp

/-- R1, the cited fact: when the keep-condition holds the slack's direction is 0. -/
theorem slack_ray_zero_of_keeps (a ρ : Rat) (rl ru : Option Rat)
    (h : (rl ≠ none → 0 ≤ ρ) ∧ (ru ≠ none → ρ ≤ 0)) : slackRay a ρ rl ru = 0 := by
  unfold slackRay
  split
  · rfl
  · rename_i hn
    exact absurd ⟨fun hs => h.1 (isSome_iff_ne_none'.mp hs),
      fun hs => h.2 (isSome_iff_ne_none'.mp hs)⟩ hn

/-- The value when the keep-condition fails. -/
theorem slack_ray_of_not_keeps (a ρ : Rat) (rl ru : Option Rat)
    (h : ¬ ((rl ≠ none → 0 ≤ ρ) ∧ (ru ≠ none → ρ ≤ 0))) : slackRay a ρ rl ru = -ρ / a := by
  unfold slackRay
  split
  · rename_i h'
    exact absurd ⟨fun hs => h'.1 (isSome_iff_ne_none'.mpr hs),
      fun hs => h'.2 (isSome_iff_ne_none'.mpr hs)⟩ h
  · rfl

theorem mul_neg_div {a ρ : Rat} (ha : a ≠ 0) : a * (-ρ / a) = -ρ := by
  grind

/-- R1, the cited fact: when the keep-condition fails the row does not move. -/
theorem slack_ray_row_zero (a ρ : Rat) (rl ru : Option Rat) (ha : a ≠ 0)
    (h : ¬ ((rl ≠ none → 0 ≤ ρ) ∧ (ru ≠ none → ρ ≤ 0))) : ρ + a * slackRay a ρ rl ru = 0 := by
  rw [slack_ray_of_not_keeps a ρ rl ru h, mul_neg_div ha]; grind

/-- R1: under the widened row's recession conditions, the rule's direction is good for x_j's box
    and the original row, for both signs of a and every pattern of infinite bounds. -/
theorem slack_ray_good (a ρ : Rat) (rl ru xl xu : Option Rat) (ha : a ≠ 0)
    (hlo : wLo a rl xl xu ≠ none → 0 ≤ ρ) (hhi : wHi a ru xl xu ≠ none → ρ ≤ 0) :
    RayGood a ρ rl ru xl xu (slackRay a ρ rl ru) := by
  by_cases hk : (rl ≠ none → 0 ≤ ρ) ∧ (ru ≠ none → ρ ≤ 0)
  · rw [slack_ray_zero_of_keeps a ρ rl ru hk]
    refine ⟨fun h => ?_, fun h => ?_, fun _ => Rat.le_refl, fun _ => Rat.le_refl⟩
    · have := hk.1 h; grind
    · have := hk.2 h; grind
  · have hrow := slack_ray_row_zero a ρ rl ru ha hk
    rw [slack_ray_of_not_keeps a ρ rl ru hk] at hrow ⊢
    have hat := mul_neg_div (ρ := ρ) ha
    refine ⟨fun _ => by grind, fun _ => by grind, ?_, ?_⟩
    all_goals
      -- the keep-condition fails on one side; that side's widened bound is then infinite
      have hside : (rl ≠ none ∧ ρ < 0) ∨ (ru ≠ none ∧ 0 < ρ) := by
        by_cases h1 : rl ≠ none
        · by_cases h2 : 0 ≤ ρ
          · by_cases h3 : ru ≠ none
            · by_cases h4 : ρ ≤ 0
              · exact absurd ⟨fun _ => h2, fun _ => h4⟩ hk
              · exact Or.inr ⟨h3, by grind⟩
            · exact absurd ⟨fun _ => h2, fun h => absurd h h3⟩ hk
          · exact Or.inl ⟨h1, by grind⟩
        · by_cases h3 : ru ≠ none
          · by_cases h4 : ρ ≤ 0
            · exact absurd ⟨fun h => absurd h h1, fun _ => h4⟩ hk
            · exact Or.inr ⟨h3, by grind⟩
          · exact absurd ⟨fun h => absurd h h1, fun h => absurd h h3⟩ hk
      rcases ne_zero_cases ha with hs | hs
      · -- a < 0
        rcases hside with ⟨hr, hρ⟩ | ⟨hr, hρ⟩
        · have hw : wLo a rl xl xu = none := by
            by_cases e : wLo a rl xl xu = none
            · exact e
            · have := hlo e; grind
          have hxl : xl = none := by
            cases hq : rl with
            | none => exact absurd hq hr
            | some p =>
              cases hx : xl with
              | none => rfl
              | some q => simp [wLo, supLo_neg hs, hq, hx, opsub] at hw
          -- t = −ρ/a < 0
          have ht : -ρ / a ≤ 0 := by
            have h0 := (scale_neg (x := -ρ / a) (y := 0) hs).mpr (by grind)
            exact h0
          first
            | exact fun h => absurd hxl h
            | exact fun _ => ht
        · have hw : wHi a ru xl xu = none := by
            by_cases e : wHi a ru xl xu = none
            · exact e
            · have := hhi e; grind
          have hxu : xu = none := by
            cases hq : ru with
            | none => exact absurd hq hr
            | some p =>
              cases hx : xu with
              | none => rfl
              | some q => simp [wHi, supHi_neg hs, hq, hx, opsub] at hw
          -- t = −ρ/a > 0
          have ht : 0 ≤ -ρ / a := by
            have h0 := (scale_neg (x := 0) (y := -ρ / a) hs).mpr (by grind)
            exact h0
          first
            | exact fun h => absurd hxu h
            | exact fun _ => ht
      · -- a > 0
        rcases hside with ⟨hr, hρ⟩ | ⟨hr, hρ⟩
        · have hw : wLo a rl xl xu = none := by
            by_cases e : wLo a rl xl xu = none
            · exact e
            · have := hlo e; grind
          have hxu : xu = none := by
            cases hq : rl with
            | none => exact absurd hq hr
            | some p =>
              cases hx : xu with
              | none => rfl
              | some q => simp [wLo, supLo_pos hs, hq, hx, opsub] at hw
          -- t = −ρ/a > 0
          have ht : 0 ≤ -ρ / a := by
            have h0 := (scale_pos (x := 0) (y := -ρ / a) hs).mpr (by grind)
            exact h0
          first
            | exact fun h => absurd hxu h
            | exact fun _ => ht
        · have hw : wHi a ru xl xu = none := by
            by_cases e : wHi a ru xl xu = none
            · exact e
            · have := hhi e; grind
          have hxl : xl = none := by
            cases hq : ru with
            | none => exact absurd hq hr
            | some p =>
              cases hx : xl with
              | none => rfl
              | some q => simp [wHi, supHi_pos hs, hq, hx, opsub] at hw
          -- t = −ρ/a < 0
          have ht : -ρ / a ≤ 0 := by
            have h0 := (scale_pos (x := -ρ / a) (y := 0) hs).mpr (by grind)
            exact h0
          first
            | exact fun h => absurd hxl h
            | exact fun _ => ht

/-! R3: the dual ray.  A Farkas certificate's row term for the widened row equals the original
    row's term minus the slack column's term, with z = a·y. -/

/-- R3, y > 0: the widened row contributes y·rl′; rl and the bound of x_j selected by
    z = a·y (xu for z > 0, xl for z < 0) are finite and y·rl′ = y·rl − z·s. -/
theorem slack_farkas_pos (a y w : Rat) (rl xl xu : Option Rat) (ha : a ≠ 0) (hy : 0 < y)
    (hw : wLo a rl xl xu = some w) :
    ∃ b s, rl = some b ∧ (0 < a * y → xu = some s) ∧ (a * y < 0 → xl = some s) ∧
      y * w = y * b - (a * y) * s := by
  obtain ⟨b, s, hb, hs, he⟩ := opsub_some.mp hw
  refine ⟨b, s, hb, fun hz => ?_, fun hz => ?_, by rw [he]; grind⟩
  · rcases ne_zero_cases ha with ha' | ha'
    · have := Rat.mul_pos (show 0 < -a by grind) hy; grind
    · rw [supLo_pos ha'] at hs; exact hs
  · rcases ne_zero_cases ha with ha' | ha'
    · rw [supLo_neg ha'] at hs; exact hs
    · have := Rat.mul_pos ha' hy; grind

/-- R3, y < 0: the widened row contributes y·ru′; ru and the bound of x_j selected by
    z = a·y (xu for z > 0, xl for z < 0) are finite and y·ru′ = y·ru − z·s. -/
theorem slack_farkas_neg (a y w : Rat) (ru xl xu : Option Rat) (ha : a ≠ 0) (hy : y < 0)
    (hw : wHi a ru xl xu = some w) :
    ∃ b s, ru = some b ∧ (0 < a * y → xu = some s) ∧ (a * y < 0 → xl = some s) ∧
      y * w = y * b - (a * y) * s := by
  obtain ⟨b, s, hb, hs, he⟩ := opsub_some.mp hw
  refine ⟨b, s, hb, fun hz => ?_, fun hz => ?_, by rw [he]; grind⟩
  · rcases ne_zero_cases ha with ha' | ha'
    · rw [supHi_neg ha'] at hs; exact hs
    · have := Rat.mul_pos ha' (show 0 < -y by grind); grind
  · rcases ne_zero_cases ha with ha' | ha'
    · have := Rat.mul_pos (show 0 < -a by grind) (show 0 < -y by grind); grind
    · rw [supHi_pos ha'] at hs; exact hs

/-! R2: the problem's ray. -/

/-- `d` is a recession direction of P: every finite bound, of a row or of a column, is kept. -/
def Recession (P : LP m n) (d : Fin n → Rat) : Prop :=
  (∀ k, (P.rl k ≠ none → 0 ≤ act P d k) ∧ (P.ru k ≠ none → act P d k ≤ 0)) ∧
  (∀ k, (P.xl k ≠ none → 0 ≤ d k) ∧ (P.xu k ≠ none → d k ≤ 0))

/-- The direction of P built from a direction d of P′: x_j moves by the rule `slackRay`. -/
def slackRayDir (P : LP m n) (i : Fin m) (j : Fin n) (d : Fin n → Rat) : Fin n → Rat :=
  setv d j (slackRay (P.A i j) (act (slackReduce P i j) d i) (P.rl i) (P.ru i))

/-- R2: a recession direction of the reduced problem extends, by the rule, to one of P with the
    same objective (c_j = 0).  Needs only A_kj = 0 for k ≠ i, a ≠ 0, c_j = 0 (not `Cons`). -/
theorem slack_ray_recession (P : LP m n) (i : Fin m) (j : Fin n) (d : Fin n → Rat)
    (hS : SlackSetting P i j) (hd : Recession (slackReduce P i j) d) :
    Recession P (slackRayDir P i j d) ∧ obj P (slackRayDir P i j d) = obj (slackReduce P i j) d := by
  obtain ⟨hcol, ha, hc, _, _⟩ := hS
  have hrl : (slackReduce P i j).rl i = wLo (P.A i j) (P.rl i) (P.xl j) (P.xu j) := by
    simp [slackReduce]
  have hru : (slackReduce P i j).ru i = wHi (P.A i j) (P.ru i) (P.xl j) (P.xu j) := by
    simp [slackReduce]
  have hrow := hd.1 i
  rw [hrl, hru] at hrow
  have hg := slack_ray_good (P.A i j) (act (slackReduce P i j) d i) (P.rl i) (P.ru i)
    (P.xl j) (P.xu j) ha hrow.1 hrow.2
  refine ⟨⟨fun k => ?_, fun k => ?_⟩, ?_⟩
  · unfold slackRayDir
    rw [slack_act P i j]
    by_cases hk : k = i
    · subst hk; exact ⟨hg.1, hg.2.1⟩
    · rw [hcol k hk]
      have h := hd.1 k
      have e1 : (slackReduce P i j).rl k = P.rl k := by simp [slackReduce, hk]
      have e2 : (slackReduce P i j).ru k = P.ru k := by simp [slackReduce, hk]
      rw [e1, e2] at h
      exact ⟨fun e => by have := h.1 e; grind, fun e => by have := h.2 e; grind⟩
  · unfold slackRayDir
    by_cases hk : k = j
    · subst hk; rw [setv_self]; exact ⟨hg.2.2.1, hg.2.2.2⟩
    · rw [setv_other _ _ _ _ hk]
      have h := hd.2 k
      have e1 : (slackReduce P i j).xl k = P.xl k := by simp [slackReduce, hk]
      have e2 : (slackReduce P i j).xu k = P.xu k := by simp [slackReduce, hk]
      rw [e1, e2] at h
      exact h
  · unfold slackRayDir
    rw [slack_obj P i j, hc]; grind

end SlackColumns

#print axioms SlackColumns.ne_zero_cases
#print axioms SlackColumns.isSome_iff_ne_none'
#print axioms SlackColumns.slack_ray_zero_of_keeps
#print axioms SlackColumns.slack_ray_of_not_keeps
#print axioms SlackColumns.mul_neg_div
#print axioms SlackColumns.slack_ray_row_zero
#print axioms SlackColumns.slack_ray_good
#print axioms SlackColumns.slack_farkas_pos
#print axioms SlackColumns.slack_farkas_neg
#print axioms SlackColumns.slack_ray_recession
