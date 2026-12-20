/-
  BoundRulesAsBounds.lean — exact-arithmetic mathematics behind presolve row PRE-22 of
  SPECIFICATION-v0.2.md: rules P2, P3 and P4 applied in the mode that keeps every row and
  every column and only changes bounds, the answer handed back unchanged (postsolve = identity).

  Everything here is over `Rat`; there is no floating point and there are no tolerances.
  Core Lean only (no Mathlib, nothing imported).  Standalone: the definitions and helper lemmas
  are copied unchanged from verification/lean/DominatedColumns.lean (`sumN`, `dot`, `LP`,
  `Within1`, `act`, `obj`, `InBox`, `Feasible`, `setv`, `NoDownLock`, `NoUpLock`,
  `IntegralOn`, `MFeasible`, `MOptimal`, `withRows`, `RelaxRows`, `relax_same_feasible`,
  `lower_keeps_feasible`, `improves_forever`, …), so the two files say the same thing.

  Added.
  * `withCols P xl' xu'` replaces the column bounds; `setUpper P j v`, `setLower P j v` set one
    bound of column j.  `updOpt f i v` replaces one entry of a bound vector.
  * `MUnbounded P I`: every B is beaten by a mixed-integer feasible point.
  * `KeepsOpt I P Q`: (every MOptimal point of Q is MOptimal for P) ∧
    (P has an MOptimal point ↔ Q has one).  `KeepsFeas I P Q`: (P has an MFeasible point ↔ Q
    has one).
  * P2: `RowRedundant`, `LowerRedundant`, `UpperRedundant` (over P's box); `freeRow`,
    `freeLowerSide`, `freeUpperSide`.
  * P3: `ForcingUp P i b` (ru_i = Σ_j A_ij·b_j with b_j = xl_j where A_ij > 0, b_j = xu_j
    where A_ij < 0, those bounds finite); `ForcingDown` the mirror; `fixRowCols P i b` sets
    both bounds of every column with A_ij ≠ 0 to b_j; `BoundsConsistent P i b`: b_j lies in
    column j's own bounds for those columns.
  * P4: the lower-bound rule gives `setUpper P j l`, the upper-bound rule `setLower P j u`;
    `fixAtCeil P j l` sets both bounds of column j to ⌈l⌉.
  * D: `Step I P Q` (one rule, hypotheses read on the current problem), `Steps I P Q` (any
    finite sequence, any order).

  Map: statement → status.
  A. P2 (a redundant row freed).
  * A1  proved as worded: `free_row_same_mfeasible`, `free_row_same_moptimal` (both sides);
        `free_lower_same_mfeasible`, `free_lower_same_moptimal` (lower side alone);
        `free_upper_same_mfeasible`, `free_upper_same_moptimal` (mirror); the general form,
        any set of redundant sides at once: `relax_same_mfeasible`, `relax_same_moptimal`.
  * A2  proved as worded: `redundant_survives_tightening`; for a whole set of freed sides
        `relax_rows_survive_tightening`; bound-wise tightening gives a smaller box
        `tighter_bounds_box_contained`.
  * A3  proved: `freed_within_tolerance` (τ ≥ 0 is not even needed); the freed problem
        contains P's points `freed_contains_feasible`; the miss τ is reached
        `freed_tolerance_is_reached` (row x ≤ 1/2, box [0, 1], τ = 1/2: x = 1).
  * A4  proved: `redundant_lost_when_box_grows` (row x ≤ 1 over [0, 1] and over [0, 2]).
  B. P3 (a forcing row fixes its columns through their bounds).
  * B1  proved as worded: `forcing_up_fixes`.
  * B2  as worded is FALSE: `forcing_needs_consistent_bounds` (one row x ≤ 1, column bounds
        xl = 1 > xu = 0: forcing at upper, P has no feasible point, the fixed problem has the
        optimum x = 1).  The bound that is not used by the row may lie on the wrong side of
        b_j; fixing then repairs an empty box.  Corrected, with `BoundsConsistent P i b`
        (b_j within column j's own bounds, for the row's columns only):
        `forcing_up_same_mfeasible`, `forcing_up_same_moptimal`.  The second half needs no
        hypothesis: `fixed_box_act` (activity = L_i over the fixed box),
        `forcing_up_row_redundant_after` (upper side redundant; both sides when rl_i is absent
        or ≤ ru_i).
  * B3  proved as worded: `forcing_up_fractional_no_mfeasible` (P and the fixed problem both
        have no MFeasible point; leaving the row alone keeps P itself); the fixed side alone,
        any row: `fixed_fractional_no_mfeasible`.  Needs no consistency hypothesis.
  * B4  mirror: `forcing_down_fixes`, `forcing_down_same_mfeasible`,
        `forcing_down_same_moptimal` (with `BoundsConsistent`, same correction as B2),
        `forcing_down_row_redundant_after`, `forcing_down_fractional_no_mfeasible`.
  * B5  proved: `forcing_within_slack_loses_optimum` (any ε > 0: L = 0 = ru − ε, (0, 1) is
        optimal for P at cost −1 and outside the fixed box, the fixed optimum (0, 0) costs 0).
  C. P4 (a dominated column fixed through its bounds).
  * C1  proved as worded: (i) `fix_lower_back`, (ii) `fix_lower_forward` (and
        `fix_lower_forward_feasible`), (iii) `fix_lower_optimum_is_optimum`,
        (iv) `fix_lower_optimum_exists_iff`; as one statement `fix_lower_keeps_opt`; the
        hypothesis l ≤ u is needed: `fix_lower_needs_l_le_u`.
  * C2  mirror, proved: `fix_upper_back`, `fix_upper_forward`, `fix_upper_optimum_is_optimum`,
        `fix_upper_optimum_exists_iff`, `fix_upper_keeps_opt`.
  * C3  (a) `fix_at_fractional_l_loses_optimum` (min x, x ≥ 1/2 integer: optimum x = 1; fixed
        at 1/2 no MFeasible point); (b) `leave_alone_keeps_opt`; (c) `fix_at_ceil_keeps_opt`
        (⌈l⌉ ≤ u or no u; through `ceil_tighten_same_mfeasible`, which raises xl_j to ⌈l⌉
        without losing a point) and `ceil_above_upper_no_mfeasible` (⌈l⌉ > u: P has no
        MFeasible point).  Where (c) stops: `fix_at_ceil_above_upper_wrong` (1/2 ≤ x ≤ 1/2
        integer: P has no point, the problem fixed at ⌈1/2⌉ = 1 has x = 1; the rule must report
        infeasibility, not fix).  The floor mirror (upper bound u fractional) is not stated here.
  * C4  proved: `mimproves_forever_unbounded` (integer steps ⌈q⌉), `munbounded_no_moptimal`,
        `mimproves_forever_no_moptimal`; mirror `mimproves_forever_up_unbounded`,
        `mimproves_forever_up_no_moptimal`.
  * C5  proved as worded: `locks_on_freed_rows` (= `locks_on_freed_rows_keeps_opt`); also when
        the column is fixed in P itself, rows not freed: `locks_on_freed_rows_rows_kept`
        (through A2); mirror `locks_on_freed_rows_up_keeps_opt`,
        `locks_on_freed_rows_up_rows_kept`.
  * C6  proved: `fix_lower_drops_points`.
  D. Composition.
  * `keeps_opt_refl`, `keeps_opt_trans`, `keeps_feas_refl`, `keeps_feas_trans`; each rule:
    `relax_keeps_opt` / `free_row_keeps_opt` (A1), `forcing_up_keeps_opt` (B2),
    `forcing_down_keeps_opt` (B4), `fix_lower_keeps_opt` (C1), `fix_upper_keeps_opt` (C2),
    `fix_at_ceil_keeps_opt` (C3 (c)); `step_keeps_opt`, `step_keeps_feas`;
    conclusion `steps_keep_opt`, `steps_keep_feas`, `bound_rules_keep_optimum`.
    The steps of P3 carry `BoundsConsistent` (B2's correction).
  The workhorse is `keeps_opt_of_back_and_forth`: a way back (Q's points are P's) and a way
  forward (each point of P has a point of Q no dearer) keep the optimum.
-/

namespace BoundRulesAsBounds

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

/-! ## Copied from DominatedColumns.lean: improves forever, integer columns, a relaxed side -/

theorem improves_forever (P : LP m n) (j : Fin n) (x : Fin n → Rat) (t : Rat)
    (hl : NoDownLock P j) (hxl : P.xl j = none) (hf : Feasible P x) (ht : 0 ≤ t) :
    Feasible P (setv x j (x j - t)) ∧ obj P (setv x j (x j - t)) = obj P x - t * P.c j := by
  refine ⟨move_down_keeps_feasible P j x (x j - t) hl hf (by grind) ?_, ?_⟩
  · intro l h; rw [hxl] at h; cases h
  · rw [lower_cost_exact]; grind

theorem improves_forever_up (P : LP m n) (j : Fin n) (x : Fin n → Rat) (t : Rat)
    (hl : NoUpLock P j) (hxu : P.xu j = none) (hf : Feasible P x) (ht : 0 ≤ t) :
    Feasible P (setv x j (x j + t)) ∧ obj P (setv x j (x j + t)) = obj P x + t * P.c j := by
  refine ⟨move_up_keeps_feasible P j x (x j + t) hl hf (by grind) ?_, ?_⟩
  · intro u h; rw [hxu] at h; cases h
  · rw [raise_cost_exact]; grind

theorem div_mul_back (a c : Rat) (hc : 0 < c) : a / c * c = a := by grind

theorem div_nonneg' (a c : Rat) (ha : 0 ≤ a) (hc : 0 < c) : 0 ≤ a / c := by
  have : 0 ≤ a * c⁻¹ := Rat.mul_nonneg ha (Rat.le_of_lt (Rat.inv_pos.mpr hc))
  rw [Rat.div_def]; exact this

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

theorem fin1_eq (k : Fin 1) : k = 0 := Fin.ext (by have := k.isLt; simp)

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

/-! ## New definitions -/

/-- P with its column bounds replaced. -/
def withCols (P : LP m n) (xl' xu' : Fin n → Option Rat) : LP m n :=
  { P with xl := xl', xu := xu' }

/-- `f` with entry `k` replaced by `v`. -/
def updOpt {k : Nat} (f : Fin k → Option Rat) (i : Fin k) (v : Option Rat) : Fin k → Option Rat :=
  fun t => if t = i then v else f t

/-- Column j's upper bound set to `v` (rule P4 at the lower bound: `setUpper P j l`). -/
def setUpper (P : LP m n) (j : Fin n) (v : Rat) : LP m n :=
  withCols P P.xl (updOpt P.xu j (some v))

/-- Column j's lower bound set to `v` (rule P4 at the upper bound: `setLower P j u`). -/
def setLower (P : LP m n) (j : Fin n) (v : Rat) : LP m n :=
  withCols P (updOpt P.xl j (some v)) P.xu

/-- Mixed-integer unbounded: every `B` is beaten by a mixed-integer feasible point. -/
def MUnbounded (P : LP m n) (I : Fin n → Prop) : Prop :=
  ∀ B : Rat, ∃ z, MFeasible P I z ∧ obj P z < B

/-- "Q keeps the optimum of P" (section D). -/
def KeepsOpt (I : Fin n → Prop) (P Q : LP m n) : Prop :=
  (∀ x, MOptimal Q I x → MOptimal P I x) ∧ ((∃ x, MOptimal P I x) ↔ (∃ x, MOptimal Q I x))

/-- "Q keeps the feasibility of P" (section D). -/
def KeepsFeas (I : Fin n → Prop) (P Q : LP m n) : Prop :=
  (∃ x, MFeasible P I x) ↔ (∃ x, MFeasible Q I x)

/-! ## General tools -/

theorem obj_eq_of_c_eq (P Q : LP m n) (hc : Q.c = P.c) (x : Fin n → Rat) :
    obj Q x = obj P x := by
  unfold obj; rw [hc]

theorem act_eq_of_A_eq (P Q : LP m n) (hA : Q.A = P.A) (x : Fin n → Rat) (i : Fin m) :
    act Q x i = act P x i := by
  unfold act; rw [hA]

theorem mfeasible_iff_of_feasible_iff (P Q : LP m n) (I : Fin n → Prop)
    (h : ∀ x, Feasible P x ↔ Feasible Q x) (x : Fin n → Rat) :
    MFeasible P I x ↔ MFeasible Q I x :=
  ⟨fun ⟨a, b⟩ => ⟨(h x).mp a, b⟩, fun ⟨a, b⟩ => ⟨(h x).mpr a, b⟩⟩

theorem moptimal_iff_of_mfeasible_iff (P Q : LP m n) (I : Fin n → Prop) (hc : Q.c = P.c)
    (h : ∀ x, MFeasible P I x ↔ MFeasible Q I x) (x : Fin n → Rat) :
    MOptimal P I x ↔ MOptimal Q I x := by
  constructor
  · rintro ⟨hf, ho⟩
    refine ⟨(h x).mp hf, fun z hz => ?_⟩
    rw [obj_eq_of_c_eq P Q hc, obj_eq_of_c_eq P Q hc]
    exact ho z ((h z).mpr hz)
  · rintro ⟨hf, ho⟩
    refine ⟨(h x).mpr hf, fun z hz => ?_⟩
    rw [← obj_eq_of_c_eq P Q hc, ← obj_eq_of_c_eq P Q hc]
    exact ho z ((h z).mp hz)

/-- The workhorse of section D: a way back (every point of Q is a point of P) and a way
    forward (every point of P has a point of Q at no greater cost) keep the optimum. -/
theorem keeps_opt_of_back_and_forth (I : Fin n → Prop) (P Q : LP m n) (hc : Q.c = P.c)
    (back : ∀ x, MFeasible Q I x → MFeasible P I x)
    (fwd : ∀ x, MFeasible P I x → ∃ x', MFeasible Q I x' ∧ obj Q x' ≤ obj P x) :
    KeepsOpt I P Q := by
  have hopt : ∀ x, MOptimal Q I x → MOptimal P I x := by
    rintro x ⟨hf, ho⟩
    refine ⟨back x hf, fun z hz => ?_⟩
    obtain ⟨z', hz', hle⟩ := fwd z hz
    have h1 := ho z' hz'
    rw [obj_eq_of_c_eq P Q hc x, obj_eq_of_c_eq P Q hc z'] at h1
    rw [obj_eq_of_c_eq P Q hc z'] at hle
    exact Rat.le_trans h1 hle
  refine ⟨hopt, ⟨?_, fun ⟨x, hx⟩ => ⟨x, hopt x hx⟩⟩⟩
  rintro ⟨x, hf, ho⟩
  obtain ⟨x', hx', hle⟩ := fwd x hf
  refine ⟨x', hx', fun z hz => ?_⟩
  have h1 := ho z (back z hz)
  rw [obj_eq_of_c_eq P Q hc x'] at hle
  rw [obj_eq_of_c_eq P Q hc x', obj_eq_of_c_eq P Q hc z]
  exact Rat.le_trans hle h1

theorem keeps_feas_of_back_and_forth (I : Fin n → Prop) (P Q : LP m n)
    (back : ∀ x, MFeasible Q I x → MFeasible P I x)
    (fwd : ∀ x, MFeasible P I x → ∃ x', MFeasible Q I x') : KeepsFeas I P Q :=
  ⟨fun ⟨x, hx⟩ => fwd x hx, fun ⟨x, hx⟩ => ⟨x, back x hx⟩⟩

theorem keeps_opt_of_mfeasible_iff (I : Fin n → Prop) (P Q : LP m n) (hc : Q.c = P.c)
    (h : ∀ x, MFeasible P I x ↔ MFeasible Q I x) : KeepsOpt I P Q :=
  keeps_opt_of_back_and_forth I P Q hc (fun x hx => (h x).mpr hx)
    (fun x hx => ⟨x, (h x).mp hx, by rw [obj_eq_of_c_eq P Q hc]; exact Rat.le_refl⟩)

theorem keeps_feas_of_mfeasible_iff (I : Fin n → Prop) (P Q : LP m n)
    (h : ∀ x, MFeasible P I x ↔ MFeasible Q I x) : KeepsFeas I P Q :=
  keeps_feas_of_back_and_forth I P Q (fun x hx => (h x).mpr hx) (fun x hx => ⟨x, (h x).mp hx⟩)

theorem keeps_opt_refl (I : Fin n → Prop) (P : LP m n) : KeepsOpt I P P :=
  ⟨fun _ h => h, Iff.rfl⟩

theorem keeps_opt_trans (I : Fin n → Prop) (P Q R : LP m n)
    (h1 : KeepsOpt I P Q) (h2 : KeepsOpt I Q R) : KeepsOpt I P R :=
  ⟨fun x hx => h1.1 x (h2.1 x hx), h1.2.trans h2.2⟩

theorem keeps_feas_refl (I : Fin n → Prop) (P : LP m n) : KeepsFeas I P P := Iff.rfl

theorem keeps_feas_trans (I : Fin n → Prop) (P Q R : LP m n)
    (h1 : KeepsFeas I P Q) (h2 : KeepsFeas I Q R) : KeepsFeas I P R := h1.trans h2

theorem integral_setv (I : Fin n → Prop) (x : Fin n → Rat) (j : Fin n) (v : Rat)
    (h : IntegralOn I x) (hv : I j → ∃ z : Int, v = z) : IntegralOn I (setv x j v) := by
  intro k hk
  by_cases hkj : k = j
  · subst hkj; rw [setv_self]; exact hv hk
  · rw [setv_other _ _ _ _ hkj]; exact h k hk

theorem sumN_ge_term (n : Nat) (f : Fin n → Rat) (h : ∀ j, 0 ≤ f j) (k : Fin n) :
    f k ≤ sumN n f := by
  have h1 := sumN_le n (fun j => if j = k then f k else 0) f (fun j => by
    by_cases hj : j = k
    · subst hj; simp
    · simp [hj]; exact h j)
  rw [sumN_single] at h1
  exact h1

theorem dot_sub_terms (a x b : Fin n → Rat) :
    sumN n (fun j => a j * (x j - b j)) = dot a x - dot a b := by
  have e : (fun j => a j * (x j - b j)) = (fun j => a j * x j + -(a j * b j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_neg]
  unfold dot; grind

theorem dot_neg_left (a x : Fin n → Rat) : dot (fun j => -(a j)) x = -(dot a x) := by
  unfold dot
  have e : (fun j => -(a j) * x j) = (fun j => -(a j * x j)) := by funext j; grind
  rw [e, sumN_neg]

/-- If every term `a_j·(x_j − b_j)` is ≥ 0 and `a·x ≤ a·b`, then `x_j = b_j` wherever
    `a_j ≠ 0`. -/
theorem forced_of_terms (a x b : Fin n → Rat) (ht : ∀ j, 0 ≤ a j * (x j - b j))
    (hs : dot a x ≤ dot a b) : ∀ j, a j ≠ 0 → x j = b j := by
  intro j hj
  have h1 := sumN_ge_term n (fun j => a j * (x j - b j)) ht j
  rw [dot_sub_terms] at h1
  have h2 := ht j
  have h3 : a j * (x j - b j) = 0 := by grind
  rcases Rat.mul_eq_zero.mp h3 with h | h
  · exact absurd h hj
  · grind

theorem dot_congr_on_support (a x y : Fin n → Rat) (h : ∀ j, a j ≠ 0 → x j = y j) :
    dot a x = dot a y := by
  unfold dot
  apply sumN_congr
  intro j
  by_cases hj : a j = 0
  · rw [hj]; grind
  · rw [h j hj]

/-! ## A. Rule P2: a redundant row is freed -/

/-- Every point of P's box satisfies row i (both sides). -/
def RowRedundant (P : LP m n) (i : Fin m) : Prop :=
  ∀ x, InBox P x → Within1 (P.rl i) (P.ru i) (act P x i)

/-- Every point of P's box satisfies the lower side of row i. -/
def LowerRedundant (P : LP m n) (i : Fin m) : Prop :=
  ∀ r, P.rl i = some r → ∀ x, InBox P x → r ≤ act P x i

/-- Every point of P's box satisfies the upper side of row i. -/
def UpperRedundant (P : LP m n) (i : Fin m) : Prop :=
  ∀ u, P.ru i = some u → ∀ x, InBox P x → act P x i ≤ u

/-- Row i loses both sides. -/
def freeRow (P : LP m n) (i : Fin m) : LP m n :=
  withRows P (updOpt P.rl i none) (updOpt P.ru i none)

/-- Row i loses its lower side. -/
def freeLowerSide (P : LP m n) (i : Fin m) : LP m n :=
  withRows P (updOpt P.rl i none) P.ru

/-- Row i loses its upper side. -/
def freeUpperSide (P : LP m n) (i : Fin m) : LP m n :=
  withRows P P.rl (updOpt P.ru i none)

theorem row_redundant_sides (P : LP m n) (i : Fin m) (h : RowRedundant P i) :
    LowerRedundant P i ∧ UpperRedundant P i :=
  ⟨fun r hr x hx => (h x hx).1 r hr, fun u hu x hx => (h x hx).2 u hu⟩

theorem relax_rows_free_row (P : LP m n) (i : Fin m) (h : RowRedundant P i) :
    RelaxRows P (updOpt P.rl i none) (updOpt P.ru i none) := by
  intro k
  by_cases hk : k = i
  · subst hk
    obtain ⟨h1, h2⟩ := row_redundant_sides P k h
    exact ⟨Or.inr ⟨by simp [updOpt], h1⟩, Or.inr ⟨by simp [updOpt], h2⟩⟩
  · exact ⟨Or.inl (by simp [updOpt, hk]), Or.inl (by simp [updOpt, hk])⟩

theorem relax_rows_free_lower (P : LP m n) (i : Fin m) (h : LowerRedundant P i) :
    RelaxRows P (updOpt P.rl i none) P.ru := by
  intro k
  by_cases hk : k = i
  · subst hk; exact ⟨Or.inr ⟨by simp [updOpt], h⟩, Or.inl rfl⟩
  · exact ⟨Or.inl (by simp [updOpt, hk]), Or.inl rfl⟩

theorem relax_rows_free_upper (P : LP m n) (i : Fin m) (h : UpperRedundant P i) :
    RelaxRows P P.rl (updOpt P.ru i none) := by
  intro k
  by_cases hk : k = i
  · subst hk; exact ⟨Or.inl rfl, Or.inr ⟨by simp [updOpt], h⟩⟩
  · exact ⟨Or.inl rfl, Or.inl (by simp [updOpt, hk])⟩

/-- A1, the general form: any set of sides, each redundant over P's box, freed at once. -/
theorem relax_same_mfeasible (P : LP m n) (I : Fin n → Prop) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (x : Fin n → Rat) :
    MFeasible P I x ↔ MFeasible (withRows P rl' ru') I x :=
  mfeasible_iff_of_feasible_iff P _ I (fun z => (relax_same_feasible P rl' ru' h z).symm) x

theorem relax_same_moptimal (P : LP m n) (I : Fin n → Prop) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (x : Fin n → Rat) :
    MOptimal P I x ↔ MOptimal (withRows P rl' ru') I x :=
  moptimal_iff_of_mfeasible_iff P (withRows P rl' ru') I rfl (relax_same_mfeasible P I rl' ru' h) x

/-- A1, both sides. -/
theorem free_row_same_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : RowRedundant P i) (x : Fin n → Rat) : MFeasible P I x ↔ MFeasible (freeRow P i) I x :=
  relax_same_mfeasible P I _ _ (relax_rows_free_row P i h) x

theorem free_row_same_moptimal (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : RowRedundant P i) (x : Fin n → Rat) : MOptimal P I x ↔ MOptimal (freeRow P i) I x :=
  relax_same_moptimal P I _ _ (relax_rows_free_row P i h) x

/-- A1, the lower side alone. -/
theorem free_lower_same_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : LowerRedundant P i) (x : Fin n → Rat) :
    MFeasible P I x ↔ MFeasible (freeLowerSide P i) I x :=
  relax_same_mfeasible P I _ _ (relax_rows_free_lower P i h) x

theorem free_lower_same_moptimal (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : LowerRedundant P i) (x : Fin n → Rat) :
    MOptimal P I x ↔ MOptimal (freeLowerSide P i) I x :=
  relax_same_moptimal P I _ _ (relax_rows_free_lower P i h) x

/-- A1, the upper side alone (mirror). -/
theorem free_upper_same_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : UpperRedundant P i) (x : Fin n → Rat) :
    MFeasible P I x ↔ MFeasible (freeUpperSide P i) I x :=
  relax_same_mfeasible P I _ _ (relax_rows_free_upper P i h) x

theorem free_upper_same_moptimal (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : UpperRedundant P i) (x : Fin n → Rat) :
    MOptimal P I x ↔ MOptimal (freeUpperSide P i) I x :=
  relax_same_moptimal P I _ _ (relax_rows_free_upper P i h) x

/-- A2: a row redundant over P's box is redundant over any smaller box (same rows). -/
theorem redundant_survives_tightening (P Q : LP m n) (i : Fin m) (hA : Q.A = P.A)
    (hrl : Q.rl i = P.rl i) (hru : Q.ru i = P.ru i) (hbox : ∀ x, InBox Q x → InBox P x)
    (h : RowRedundant P i) : RowRedundant Q i := by
  intro x hx
  rw [hrl, hru, act_eq_of_A_eq P Q hA]
  exact h x (hbox x hx)

/-- A2 for a whole relaxation: the sides freed over P's box stay redundant over Q's box. -/
theorem relax_rows_survive_tightening (P Q : LP m n) (rl' ru' : Fin m → Option Rat)
    (hA : Q.A = P.A) (hrl : Q.rl = P.rl) (hru : Q.ru = P.ru)
    (hbox : ∀ x, InBox Q x → InBox P x) (h : RelaxRows P rl' ru') : RelaxRows Q rl' ru' := by
  intro i
  refine ⟨?_, ?_⟩
  · rcases (h i).1 with he | ⟨hn, hred⟩
    · exact Or.inl (by rw [hrl]; exact he)
    · refine Or.inr ⟨hn, fun r hr x hx => ?_⟩
      rw [act_eq_of_A_eq P Q hA]
      rw [hrl] at hr
      exact hred r hr x (hbox x hx)
  · rcases (h i).2 with he | ⟨hn, hred⟩
    · exact Or.inl (by rw [hru]; exact he)
    · refine Or.inr ⟨hn, fun u hu x hx => ?_⟩
      rw [act_eq_of_A_eq P Q hA]
      rw [hru] at hu
      exact hred u hu x (hbox x hx)

/-- Tighter bounds, column by column, give a smaller box (the branch-and-bound case). -/
theorem tighter_bounds_box_contained (P Q : LP m n)
    (hl : ∀ j l, P.xl j = some l → ∃ l', Q.xl j = some l' ∧ l ≤ l')
    (hu : ∀ j u, P.xu j = some u → ∃ u', Q.xu j = some u' ∧ u' ≤ u) :
    ∀ x, InBox Q x → InBox P x := by
  intro x hx j
  refine ⟨fun l h => ?_, fun u h => ?_⟩
  · obtain ⟨l', h1, h2⟩ := hl j l h
    have := (hx j).1 l' h1
    grind
  · obtain ⟨u', h1, h2⟩ := hu j u h
    have := (hx j).2 u' h1
    grind

/-- A3: a row freed under a tolerance τ: every feasible point of the freed problem satisfies
    every other row and its box exactly, and misses row i by at most τ. -/
theorem freed_within_tolerance (P : LP m n) (i : Fin m) (τ : Rat)
    (hτ : ∀ x, InBox P x → (∀ r, P.rl i = some r → r - τ ≤ act P x i) ∧
      (∀ u, P.ru i = some u → act P x i ≤ u + τ))
    (x : Fin n → Rat) (hx : Feasible (freeRow P i) x) :
    (∀ k, k ≠ i → Within1 (P.rl k) (P.ru k) (act P x k)) ∧ InBox P x ∧
    (∀ r, P.rl i = some r → r - τ ≤ act P x i) ∧ (∀ u, P.ru i = some u → act P x i ≤ u + τ) := by
  obtain ⟨hr, hb⟩ := hx
  refine ⟨fun k hk => ?_, hb, (hτ x hb).1, (hτ x hb).2⟩
  have := hr k
  simp only [freeRow, withRows, updOpt, hk, ite_false] at this
  exact this

/-- A3, the other way: the freed problem contains every feasible point of P. -/
theorem freed_contains_feasible (P : LP m n) (i : Fin m) (x : Fin n → Rat)
    (hx : Feasible P x) : Feasible (freeRow P i) x := by
  obtain ⟨hr, hb⟩ := hx
  refine ⟨fun k => ?_, hb⟩
  by_cases hk : k = i
  · subst hk
    exact ⟨fun r h => by simp [freeRow, withRows, updOpt] at h,
      fun u h => by simp [freeRow, withRows, updOpt] at h⟩
  · have := hr k
    simp only [freeRow, withRows, updOpt, hk, ite_false]
    exact this

/-- One row x ≤ u over a box [0, w]. -/
def oneRowLP (u w : Rat) : LP 1 1 where
  A := fun _ _ => 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => some u
  xl := fun _ => some 0
  xu := fun _ => some w

theorem oneRowLP_act (u w : Rat) (x : Fin 1 → Rat) (i : Fin 1) :
    act (oneRowLP u w) x i = x 0 := by
  simp [act, dot, sumN, oneRowLP]; grind

/-- A3 is reached: row x ≤ 1/2 over the box [0, 1] misses by at most τ = 1/2 at every box
    point, and the freed problem holds x = 1, which misses the row by exactly 1/2. -/
theorem freed_tolerance_is_reached :
    (∀ x, InBox (oneRowLP (1/2) 1) x → act (oneRowLP (1/2) 1) x 0 ≤ 1/2 + 1/2) ∧
    Feasible (freeRow (oneRowLP (1/2) 1) 0) (fun _ => 1) ∧
    act (oneRowLP (1/2) 1) (fun _ => 1) 0 = 1/2 + 1/2 ∧
    ¬ Feasible (oneRowLP (1/2) 1) (fun _ => 1) := by
  refine ⟨fun x hx => ?_, ⟨fun k => ?_, fun k => ?_⟩, ?_, fun h => ?_⟩
  · rw [oneRowLP_act]; have := (hx 0).2 1 rfl; grind
  · rw [fin1_eq k]
    exact ⟨fun r h => by simp [freeRow, withRows, updOpt] at h,
      fun u h => by simp [freeRow, withRows, updOpt] at h⟩
  · exact ⟨fun l h => by simp [freeRow, withRows, oneRowLP] at h; rw [← h]; grind,
      fun u h => by simp [freeRow, withRows, oneRowLP] at h; rw [← h]; grind⟩
  · rw [oneRowLP_act]; grind
  · have := (h.1 0).2 (1/2) rfl
    rw [oneRowLP_act] at this
    grind

/-- A4: where A2 stops.  Row x ≤ 1 is redundant over the box [0, 1] and not over the larger
    box [0, 2] (a bound loosened after the row was freed): x = 2 breaks it. -/
theorem redundant_lost_when_box_grows :
    RowRedundant (oneRowLP 1 1) 0 ∧
    (∀ x, InBox (oneRowLP 1 1) x → InBox (oneRowLP 1 2) x) ∧
    ¬ RowRedundant (oneRowLP 1 2) 0 := by
  refine ⟨fun x hx => ?_, fun x hx => ?_, fun h => ?_⟩
  · rw [oneRowLP_act]
    exact ⟨fun r hr => by simp [oneRowLP] at hr, fun u hu => by
      simp [oneRowLP] at hu; rw [← hu]; exact (hx 0).2 1 rfl⟩
  · intro k
    rw [fin1_eq k]
    exact ⟨fun l hl => (hx 0).1 l hl, fun u hu => by
      simp [oneRowLP] at hu; rw [← hu]; have := (hx 0).2 1 rfl; grind⟩
  · have hb : InBox (oneRowLP 1 2) (fun _ => 2) := by
      intro k
      exact ⟨fun l hl => by simp [oneRowLP] at hl; rw [← hl]; grind,
        fun u hu => by simp [oneRowLP] at hu; rw [← hu]; grind⟩
    have := (h _ hb).2 1 rfl
    rw [oneRowLP_act] at this
    grind

/-! ## B. Rule P3: a forcing row fixes its columns through their bounds -/

/-- Row i is forcing at its upper side with the bound vector `b`: b_j = xl_j where A_ij > 0,
    b_j = xu_j where A_ij < 0 (those bounds finite), and ru_i = L_i = Σ_j A_ij·b_j.  (b_j where
    A_ij = 0 plays no part.) -/
def ForcingUp (P : LP m n) (i : Fin m) (b : Fin n → Rat) : Prop :=
  P.ru i = some (dot (P.A i) b) ∧
  ∀ j, (0 < P.A i j → P.xl j = some (b j)) ∧ (P.A i j < 0 → P.xu j = some (b j))

/-- Mirror: row i is forcing at its lower side, rl_i = U_i. -/
def ForcingDown (P : LP m n) (i : Fin m) (b : Fin n → Rat) : Prop :=
  P.rl i = some (dot (P.A i) b) ∧
  ∀ j, (0 < P.A i j → P.xu j = some (b j)) ∧ (P.A i j < 0 → P.xl j = some (b j))

/-- Every column of row i (A_ij ≠ 0) gets both its bounds set to b_j; the row stays. -/
def fixRowCols (P : LP m n) (i : Fin m) (b : Fin n → Rat) : LP m n :=
  withCols P (fun j => if P.A i j = 0 then P.xl j else some (b j))
    (fun j => if P.A i j = 0 then P.xu j else some (b j))

/-- The hypothesis B2 needs and the task did not state: b_j lies within column j's own
    bounds (only the bound not used by the row can fail: xl_j ≤ xu_j for those columns). -/
def BoundsConsistent (P : LP m n) (i : Fin m) (b : Fin n → Rat) : Prop :=
  ∀ j, P.A i j ≠ 0 → Within1 (P.xl j) (P.xu j) (b j)

theorem forcing_up_terms (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingUp P i b)
    (x : Fin n → Rat) (hx : InBox P x) : ∀ j, 0 ≤ P.A i j * (x j - b j) := by
  intro j
  obtain ⟨h1, h2⟩ := h.2 j
  by_cases hp : 0 < P.A i j
  · have := (hx j).1 _ (h1 hp)
    exact Rat.mul_nonneg (Rat.le_of_lt hp) (by grind)
  · by_cases hq : P.A i j < 0
    · have := (hx j).2 _ (h2 hq)
      have := Rat.mul_nonneg (show 0 ≤ -P.A i j by grind) (show 0 ≤ b j - x j by grind)
      grind
    · have : P.A i j = 0 := by grind
      rw [this]; grind

theorem forcing_down_terms (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingDown P i b)
    (x : Fin n → Rat) (hx : InBox P x) : ∀ j, 0 ≤ (-(P.A i j)) * (x j - b j) := by
  intro j
  obtain ⟨h1, h2⟩ := h.2 j
  by_cases hp : 0 < P.A i j
  · have := (hx j).2 _ (h1 hp)
    have := Rat.mul_nonneg (show 0 ≤ P.A i j by grind) (show 0 ≤ b j - x j by grind)
    grind
  · by_cases hq : P.A i j < 0
    · have := (hx j).1 _ (h2 hq)
      exact Rat.mul_nonneg (by grind) (by grind)
    · have : P.A i j = 0 := by grind
      rw [this]; grind

/-- The least value of the row over the box is L_i = A_i·b. -/
theorem forcing_up_least (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingUp P i b)
    (x : Fin n → Rat) (hx : InBox P x) : dot (P.A i) b ≤ act P x i := by
  have h1 := sumN_nonneg n _ (forcing_up_terms P i b h x hx)
  rw [dot_sub_terms] at h1
  unfold act; grind

/-- B1: every feasible point of P has x_j = b_j on the row's columns. -/
theorem forcing_up_fixes (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingUp P i b)
    (x : Fin n → Rat) (hx : Feasible P x) : ∀ j, P.A i j ≠ 0 → x j = b j :=
  forced_of_terms (P.A i) x b (forcing_up_terms P i b h x hx.2)
    ((hx.1 i).2 _ h.1)

/-- B4, B1's mirror. -/
theorem forcing_down_fixes (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingDown P i b)
    (x : Fin n → Rat) (hx : Feasible P x) : ∀ j, P.A i j ≠ 0 → x j = b j := by
  intro j hj
  have hs : dot (fun k => -(P.A i k)) x ≤ dot (fun k => -(P.A i k)) b := by
    rw [dot_neg_left, dot_neg_left]
    have := (hx.1 i).1 _ h.1
    unfold act at this; grind
  exact forced_of_terms (fun k => -(P.A i k)) x b (forcing_down_terms P i b h x hx.2) hs j
    (by grind)

/-- A point of the fixed box has x_j = b_j on the row's columns. -/
theorem fixed_box_values (P : LP m n) (i : Fin m) (b : Fin n → Rat) (x : Fin n → Rat)
    (hx : InBox (fixRowCols P i b) x) : ∀ j, P.A i j ≠ 0 → x j = b j := by
  intro j hj
  have h1 := (hx j).1 (b j) (by simp [fixRowCols, withCols, hj])
  have h2 := (hx j).2 (b j) (by simp [fixRowCols, withCols, hj])
  grind

/-- Fixing the row's columns at values every feasible point already has, inside their own
    bounds, keeps the feasible set. -/
theorem fix_row_cols_same_feasible (P : LP m n) (i : Fin m) (b : Fin n → Rat)
    (hforced : ∀ x, Feasible P x → ∀ j, P.A i j ≠ 0 → x j = b j)
    (hcons : BoundsConsistent P i b) (x : Fin n → Rat) :
    Feasible P x ↔ Feasible (fixRowCols P i b) x := by
  constructor
  · intro hx
    refine ⟨hx.1, fun k => ?_⟩
    by_cases hk : P.A i k = 0
    · simp only [fixRowCols, withCols, hk, ite_true]; exact hx.2 k
    · simp only [fixRowCols, withCols, hk, ite_false]
      rw [hforced x hx k hk]
      exact ⟨fun l hl => by cases hl; exact Rat.le_refl, fun u hu => by cases hu; exact Rat.le_refl⟩
  · intro hx
    refine ⟨hx.1, fun k => ?_⟩
    by_cases hk : P.A i k = 0
    · have := hx.2 k
      simp only [fixRowCols, withCols, hk, ite_true] at this; exact this
    · rw [fixed_box_values P i b x hx.2 k hk]
      exact hcons k hk

/-- B2: the forcing row's columns fixed through their bounds keep the mixed-integer feasible
    set exactly (with the consistency hypothesis), hence the optima. -/
theorem forcing_up_same_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (h : ForcingUp P i b) (hcons : BoundsConsistent P i b) (x : Fin n → Rat) :
    MFeasible P I x ↔ MFeasible (fixRowCols P i b) I x :=
  mfeasible_iff_of_feasible_iff P _ I
    (fix_row_cols_same_feasible P i b (forcing_up_fixes P i b h) hcons) x

theorem forcing_up_same_moptimal (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (h : ForcingUp P i b) (hcons : BoundsConsistent P i b) (x : Fin n → Rat) :
    MOptimal P I x ↔ MOptimal (fixRowCols P i b) I x :=
  moptimal_iff_of_mfeasible_iff P (fixRowCols P i b) I rfl
    (forcing_up_same_mfeasible P I i b h hcons) x

/-- B2, second half: over the box of the fixed problem the row's activity is L_i (no
    hypothesis needed). -/
theorem fixed_box_act (P : LP m n) (i : Fin m) (b : Fin n → Rat) (x : Fin n → Rat)
    (hx : InBox (fixRowCols P i b) x) : act (fixRowCols P i b) x i = dot (P.A i) b :=
  dot_congr_on_support (P.A i) x b (fixed_box_values P i b x hx)

/-- B2: in the fixed problem the upper side is redundant, and the lower side too when it is
    absent or ≤ ru_i: P2 may free the row afterwards. -/
theorem forcing_up_row_redundant_after (P : LP m n) (i : Fin m) (b : Fin n → Rat)
    (h : ForcingUp P i b) :
    UpperRedundant (fixRowCols P i b) i ∧
    ((∀ r, P.rl i = some r → r ≤ dot (P.A i) b) → RowRedundant (fixRowCols P i b) i) := by
  refine ⟨fun u hu x hx => ?_, fun hrl x hx => ?_⟩
  · have : (fixRowCols P i b).ru i = P.ru i := rfl
    rw [this, h.1] at hu; cases hu
    rw [fixed_box_act P i b x hx]; exact Rat.le_refl
  · rw [fixed_box_act P i b x hx]
    refine ⟨fun r hr => hrl r hr, fun u hu => ?_⟩
    have : (fixRowCols P i b).ru i = P.ru i := rfl
    rw [this, h.1] at hu; cases hu; exact Rat.le_refl

/-- A column fixed at a fractional value in a fixed box has no integral point. -/
theorem fixed_fractional_no_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (j : Fin n) (hI : I j) (hj : P.A i j ≠ 0) (hfrac : ¬ ∃ z : Int, b j = z) :
    ¬ ∃ x, MFeasible (fixRowCols P i b) I x := by
  rintro ⟨x, hf, hint⟩
  obtain ⟨z, hz⟩ := hint j hI
  exact hfrac ⟨z, by rw [← fixed_box_values P i b x hf.2 j hj]; exact hz⟩

/-- B3: an integer column of a forcing row with a fractional b_j: P has no mixed-integer
    feasible point, and neither has the problem with that column fixed at b_j.  (Leaving the
    row alone keeps P itself and so loses nothing.) -/
theorem forcing_up_fractional_no_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (h : ForcingUp P i b) (j : Fin n) (hI : I j) (hj : P.A i j ≠ 0)
    (hfrac : ¬ ∃ z : Int, b j = z) :
    (¬ ∃ x, MFeasible P I x) ∧ (¬ ∃ x, MFeasible (fixRowCols P i b) I x) := by
  refine ⟨?_, fixed_fractional_no_mfeasible P I i b j hI hj hfrac⟩
  rintro ⟨x, hf, hint⟩
  obtain ⟨z, hz⟩ := hint j hI
  exact hfrac ⟨z, by rw [← forcing_up_fixes P i b h x hf j hj]; exact hz⟩

/-- B4: the mirror of B2 at the lower side. -/
theorem forcing_down_same_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (h : ForcingDown P i b) (hcons : BoundsConsistent P i b)
    (x : Fin n → Rat) : MFeasible P I x ↔ MFeasible (fixRowCols P i b) I x :=
  mfeasible_iff_of_feasible_iff P _ I
    (fix_row_cols_same_feasible P i b (forcing_down_fixes P i b h) hcons) x

theorem forcing_down_same_moptimal (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (h : ForcingDown P i b) (hcons : BoundsConsistent P i b)
    (x : Fin n → Rat) : MOptimal P I x ↔ MOptimal (fixRowCols P i b) I x :=
  moptimal_iff_of_mfeasible_iff P (fixRowCols P i b) I rfl
    (forcing_down_same_mfeasible P I i b h hcons) x

/-- B4: the mirror of B2's second half. -/
theorem forcing_down_row_redundant_after (P : LP m n) (i : Fin m) (b : Fin n → Rat)
    (h : ForcingDown P i b) :
    LowerRedundant (fixRowCols P i b) i ∧
    ((∀ u, P.ru i = some u → dot (P.A i) b ≤ u) → RowRedundant (fixRowCols P i b) i) := by
  refine ⟨fun r hr x hx => ?_, fun hru x hx => ?_⟩
  · have : (fixRowCols P i b).rl i = P.rl i := rfl
    rw [this, h.1] at hr; cases hr
    rw [fixed_box_act P i b x hx]; exact Rat.le_refl
  · rw [fixed_box_act P i b x hx]
    refine ⟨fun r hr => ?_, fun u hu => hru u hu⟩
    have : (fixRowCols P i b).rl i = P.rl i := rfl
    rw [this, h.1] at hr; cases hr; exact Rat.le_refl

/-- B4: the mirror of B3. -/
theorem forcing_down_fractional_no_mfeasible (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (b : Fin n → Rat) (h : ForcingDown P i b) (j : Fin n) (hI : I j) (hj : P.A i j ≠ 0)
    (hfrac : ¬ ∃ z : Int, b j = z) :
    (¬ ∃ x, MFeasible P I x) ∧ (¬ ∃ x, MFeasible (fixRowCols P i b) I x) := by
  refine ⟨?_, fixed_fractional_no_mfeasible P I i b j hI hj hfrac⟩
  rintro ⟨x, hf, hint⟩
  obtain ⟨z, hz⟩ := hint j hI
  exact hfrac ⟨z, by rw [← forcing_down_fixes P i b h x hf j hj]; exact hz⟩

/-- One row x ≤ 1 with the box xl = 1 > xu = 0 (an empty box). -/
def badForcingLP : LP 1 1 where
  A := fun _ _ => 1
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => some 1
  xl := fun _ => some 1
  xu := fun _ => some 0

/-- B2 is FALSE without `BoundsConsistent`: the row is forcing at its upper side (L = 1·1 =
    ru), P has no feasible point at all (its box is empty), while the fixed problem has the
    point x = 1, which is mixed-integer optimal there (cost 0) and not feasible for P. -/
theorem forcing_needs_consistent_bounds :
    ForcingUp badForcingLP 0 (fun _ => 1) ∧ ¬ BoundsConsistent badForcingLP 0 (fun _ => 1) ∧
    (¬ ∃ x, Feasible badForcingLP x) ∧
    MOptimal (fixRowCols badForcingLP 0 (fun _ => 1)) (fun _ => True) (fun _ => 1) ∧
    ¬ KeepsOpt (fun _ => True) badForcingLP (fixRowCols badForcingLP 0 (fun _ => 1)) ∧
    ¬ KeepsFeas (fun _ => True) badForcingLP (fixRowCols badForcingLP 0 (fun _ => 1)) := by
  have hnone : ¬ ∃ x, Feasible badForcingLP x := by
    rintro ⟨x, hx⟩
    have h1 := (hx.2 0).1 1 rfl
    have h2 := (hx.2 0).2 0 rfl
    grind
  have hA : ∀ k, badForcingLP.A 0 k ≠ 0 := by intro k; simp [badForcingLP]
  have hopt : MOptimal (fixRowCols badForcingLP 0 (fun _ => 1)) (fun _ => True) (fun _ => 1) := by
    refine ⟨⟨⟨fun i => ?_, fun k => ?_⟩, fun k _ => ⟨1, by simp⟩⟩, fun z _ => ?_⟩
    · rw [fin1_eq i]
      refine ⟨fun r hr => by simp [fixRowCols, withCols, badForcingLP] at hr, fun u hu => ?_⟩
      simp [fixRowCols, withCols, badForcingLP] at hu
      simp [act, dot, sumN, fixRowCols, withCols, badForcingLP]; grind
    · rw [fin1_eq k]
      exact ⟨fun l hl => by simp [fixRowCols, withCols, badForcingLP] at hl; rw [← hl]; grind,
        fun u hu => by simp [fixRowCols, withCols, badForcingLP] at hu; rw [← hu]; grind⟩
    · simp [obj, dot, sumN, fixRowCols, withCols, badForcingLP]
  refine ⟨⟨by simp [badForcingLP, dot, sumN]; grind, fun j => ⟨fun _ => by simp [badForcingLP],
    fun h => by simp [badForcingLP] at h; grind⟩⟩, fun h => ?_, hnone, hopt, fun h => ?_,
    fun h => ?_⟩
  · have := (h 0 (hA 0)).2 0 rfl
    grind
  · exact hnone ⟨_, (h.1 _ hopt).1.1⟩
  · obtain ⟨x, hx⟩ := h.mpr ⟨_, hopt.1⟩
    exact hnone ⟨x, hx.1⟩

/-! ### B5. Where P3 stops: "forcing within a slack" -/

/-- One row x + ε·w ≤ ε, x ∈ [0, 1] continuous, w ∈ {0, 1} integer, cost −w. -/
def slackLP (ε : Rat) : LP 1 2 where
  A := fun _ j => if j = 0 then 1 else ε
  c := fun j => if j = 0 then 0 else -1
  rl := fun _ => none
  ru := fun _ => some ε
  xl := fun _ => some 0
  xu := fun _ => some 1

/-- Column 1 (w) is the integer column. -/
def slackInt : Fin 2 → Prop := fun j => j = 1

def pt01 : Fin 2 → Rat := fun j => if j = 0 then 0 else 1

theorem fin2_cases (k : Fin 2) : k = 0 ∨ k = 1 := by
  rcases k with ⟨v, hv⟩
  by_cases h : v = 0
  · subst h; exact Or.inl rfl
  · exact Or.inr (Fin.ext (by simp; omega))

theorem slackLP_act (ε : Rat) (x : Fin 2 → Rat) (i : Fin 1) :
    act (slackLP ε) x i = x 0 + ε * x 1 := by
  simp [act, dot, sumN, slackLP]; grind

theorem slackLP_obj (ε : Rat) (x : Fin 2 → Rat) : obj (slackLP ε) x = -(x 1) := by
  simp [obj, dot, sumN, slackLP]; grind

theorem slack_fix_obj (ε : Rat) (x : Fin 2 → Rat) :
    obj (fixRowCols (slackLP ε) 0 (fun _ => 0)) x = -(x 1) := by
  rw [obj_eq_of_c_eq (slackLP ε) (fixRowCols (slackLP ε) 0 (fun _ => 0)) rfl]
  exact slackLP_obj ε x

theorem slack_A_ne (ε : Rat) (hε : 0 < ε) (k : Fin 2) : (slackLP ε).A 0 k ≠ 0 := by
  rcases fin2_cases k with rfl | rfl
  · simp [slackLP]
  · simp [slackLP]; grind

/-- B5: the row's least value over the box is L = 0 = ru − ε (forcing only within the slack
    ε); the point (x, w) = (0, 1) is mixed-integer optimal for P with cost −1 and lies outside
    the fixed box; the fixed problem's optimum is (0, 0) with cost 0: one worse. -/
theorem forcing_within_slack_loses_optimum (ε : Rat) (hε : 0 < ε) :
    dot ((slackLP ε).A 0) (fun _ => 0) = 0 ∧ (slackLP ε).ru 0 = some (0 + ε) ∧
    (∀ x, InBox (slackLP ε) x → 0 ≤ act (slackLP ε) x 0) ∧
    MOptimal (slackLP ε) slackInt pt01 ∧ obj (slackLP ε) pt01 = -1 ∧
    ¬ InBox (fixRowCols (slackLP ε) 0 (fun _ => 0)) pt01 ∧
    MOptimal (fixRowCols (slackLP ε) 0 (fun _ => 0)) slackInt (fun _ => 0) ∧
    obj (fixRowCols (slackLP ε) 0 (fun _ => 0)) (fun _ => 0) = 0 ∧
    obj (fixRowCols (slackLP ε) 0 (fun _ => 0)) (fun _ => 0) = obj (slackLP ε) pt01 + 1 := by
  have hp0 : pt01 0 = 0 := by simp [pt01]
  have hp1 : pt01 1 = 1 := by simp [pt01]
  have hobjP : obj (slackLP ε) pt01 = -1 := by rw [slackLP_obj, hp1]
  have hobjQ : obj (fixRowCols (slackLP ε) 0 (fun _ => 0)) (fun _ => 0) = 0 := by
    rw [slack_fix_obj]; grind
  have hbox01 : InBox (slackLP ε) pt01 := by
    intro k
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · simp [slackLP] at hl; rw [← hl]
      rcases fin2_cases k with rfl | rfl
      · rw [hp0]; grind
      · rw [hp1]; grind
    · simp [slackLP] at hu; rw [← hu]
      rcases fin2_cases k with rfl | rfl
      · rw [hp0]; grind
      · rw [hp1]; grind
  refine ⟨by simp [dot, sumN, slackLP]; grind, by simp [slackLP]; grind, fun x hx => ?_,
    ⟨⟨⟨fun i => ⟨fun r hr => by simp [slackLP] at hr, fun u hu => ?_⟩, hbox01⟩,
      fun k hk => ⟨1, by simp [slackInt] at hk; subst hk; rw [hp1]; rfl⟩⟩, fun z hz => ?_⟩,
    hobjP, fun h => ?_, ⟨⟨⟨fun i => ⟨fun r hr => ?_, fun u hu => ?_⟩, fun k => ?_⟩,
      fun k _ => ⟨0, by simp⟩⟩, fun z hz => ?_⟩, hobjQ, by rw [hobjQ, hobjP]; grind⟩
  · rw [slackLP_act]
    have h0 := (hx 0).1 0 rfl
    have h1 := (hx 1).1 0 rfl
    have := Rat.mul_nonneg (Rat.le_of_lt hε) h1
    grind
  · simp [slackLP] at hu; rw [← hu, slackLP_act, hp0, hp1]; grind
  · rw [hobjP, slackLP_obj]
    have := (hz.1.2 1).2 1 rfl
    grind
  · have := (h 1).2 0 (by simp [fixRowCols, withCols, slack_A_ne ε hε 1])
    rw [hp1] at this; grind
  · simp [fixRowCols, withCols, slackLP] at hr
  · have : (fixRowCols (slackLP ε) 0 (fun _ => 0)).ru i = some ε := by
      simp [fixRowCols, withCols, slackLP]
    rw [this] at hu; cases hu
    have e : act (fixRowCols (slackLP ε) 0 (fun _ => 0)) (fun _ => 0) i =
        act (slackLP ε) (fun _ => 0) i := rfl
    rw [e, slackLP_act]; grind
  · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · simp [fixRowCols, withCols, slack_A_ne ε hε k] at hl; rw [← hl]; exact Rat.le_refl
    · simp [fixRowCols, withCols, slack_A_ne ε hε k] at hu; rw [← hu]; exact Rat.le_refl
  · rw [hobjQ, slack_fix_obj]
    have := fixed_box_values (slackLP ε) 0 (fun _ => 0) z hz.1.2 1 (slack_A_ne ε hε 1)
    rw [this]; grind

/-! ## C. Rule P4: a dominated column fixed through its bounds -/

theorem inbox_setUpper_back (P : LP m n) (j : Fin n) (l : Rat) (x : Fin n → Rat)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hx : InBox (setUpper P j l) x) : InBox P x := by
  intro k
  by_cases hk : k = j
  · subst hk
    refine ⟨(hx k).1, fun u hu => ?_⟩
    have h1 := (hx k).2 l (by simp [setUpper, withCols, updOpt])
    have h2 := hxu u hu
    grind
  · have := hx k
    simp only [setUpper, withCols, updOpt, hk, ite_false] at this
    exact this

theorem inbox_setLower_back (P : LP m n) (j : Fin n) (u : Rat) (x : Fin n → Rat)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hx : InBox (setLower P j u) x) : InBox P x := by
  intro k
  by_cases hk : k = j
  · subst hk
    refine ⟨fun l hl => ?_, (hx k).2⟩
    have h1 := (hx k).1 u (by simp [setLower, withCols, updOpt])
    have h2 := hxl l hl
    grind
  · have := hx k
    simp only [setLower, withCols, updOpt, hk, ite_false] at this
    exact this

/-- C1 (i): every mixed-integer feasible point of P' is one of P. -/
theorem fix_lower_back (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (x : Fin n → Rat)
    (hx : MFeasible (setUpper P j l) I x) : MFeasible P I x :=
  ⟨⟨hx.1.1, inbox_setUpper_back P j l x hxu hx.1.2⟩, hx.2⟩

/-- C1 (ii), the point: a mixed-integer feasible point of P moved to x_j = l is one of P'. -/
theorem fix_lower_forward_feasible (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hint : I j → ∃ z : Int, l = z) (x : Fin n → Rat) (hx : MFeasible P I x) :
    MFeasible (setUpper P j l) I (setv x j l) := by
  have hf := lower_keeps_feasible P j x l hl hxl hx.1
  refine ⟨⟨hf.1, fun k => ?_⟩, integral_setv I x j l hx.2 hint⟩
  by_cases hk : k = j
  · subst hk
    rw [setv_self]
    refine ⟨fun l' h' => ?_, fun u' h' => ?_⟩
    · change P.xl k = some l' at h'
      rw [hxl] at h'; cases h'; exact Rat.le_refl
    · simp [setUpper, withCols, updOpt] at h'; rw [h']; exact Rat.le_refl
  · have := hf.2 k
    simp only [setUpper, withCols, updOpt, hk, ite_false]
    exact this

/-- C1 (ii): ... and no dearer. -/
theorem fix_lower_forward (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hint : I j → ∃ z : Int, l = z) (x : Fin n → Rat) (hx : MFeasible P I x) :
    MFeasible (setUpper P j l) I (setv x j l) ∧ obj (setUpper P j l) (setv x j l) ≤ obj P x :=
  ⟨fix_lower_forward_feasible P I j l hl hxl hint x hx,
    lower_cost_le P j x l hc ((hx.1.2 j).1 l hxl)⟩

/-- C1 in the form of section D. -/
theorem fix_lower_keeps_opt (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) :
    KeepsOpt I P (setUpper P j l) :=
  keeps_opt_of_back_and_forth I P _ rfl (fix_lower_back P I j l hxu)
    (fun x hx => ⟨_, fix_lower_forward P I j l hc hl hxl hint x hx⟩)

theorem fix_lower_keeps_feas (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) :
    KeepsFeas I P (setUpper P j l) :=
  keeps_feas_of_back_and_forth I P _ (fix_lower_back P I j l hxu)
    (fun x hx => ⟨_, fix_lower_forward_feasible P I j l hl hxl hint x hx⟩)

/-- C1 (iii). -/
theorem fix_lower_optimum_is_optimum (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) (x : Fin n → Rat) :
    MOptimal (setUpper P j l) I x → MOptimal P I x :=
  (fix_lower_keeps_opt P I j l hc hl hxl hxu hint).1 x

/-- C1 (iv). -/
theorem fix_lower_optimum_exists_iff (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) :
    (∃ x, MOptimal P I x) ↔ (∃ x, MOptimal (setUpper P j l) I x) :=
  (fix_lower_keeps_opt P I j l hc hl hxl hxu hint).2

/-- C2 (i): mirror. -/
theorem fix_upper_back (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (x : Fin n → Rat)
    (hx : MFeasible (setLower P j u) I x) : MFeasible P I x :=
  ⟨⟨hx.1.1, inbox_setLower_back P j u x hxl hx.1.2⟩, hx.2⟩

/-- C2 (ii), the point: mirror. -/
theorem fix_upper_forward_feasible (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hint : I j → ∃ z : Int, u = z) (x : Fin n → Rat) (hx : MFeasible P I x) :
    MFeasible (setLower P j u) I (setv x j u) := by
  have hf := raise_keeps_feasible P j x u hl hxu hx.1
  refine ⟨⟨hf.1, fun k => ?_⟩, integral_setv I x j u hx.2 hint⟩
  by_cases hk : k = j
  · subst hk
    rw [setv_self]
    refine ⟨fun l' h' => ?_, fun u' h' => ?_⟩
    · simp [setLower, withCols, updOpt] at h'; rw [h']; exact Rat.le_refl
    · change P.xu k = some u' at h'
      rw [hxu] at h'; cases h'; exact Rat.le_refl
  · have := hf.2 k
    simp only [setLower, withCols, updOpt, hk, ite_false]
    exact this

/-- C2 (ii): mirror, and no dearer. -/
theorem fix_upper_forward (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hint : I j → ∃ z : Int, u = z) (x : Fin n → Rat) (hx : MFeasible P I x) :
    MFeasible (setLower P j u) I (setv x j u) ∧ obj (setLower P j u) (setv x j u) ≤ obj P x :=
  ⟨fix_upper_forward_feasible P I j u hl hxu hint x hx,
    raise_cost_le P j x u hc ((hx.1.2 j).2 u hxu)⟩

/-- C2 in the form of section D. -/
theorem fix_upper_keeps_opt (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hint : I j → ∃ z : Int, u = z) :
    KeepsOpt I P (setLower P j u) :=
  keeps_opt_of_back_and_forth I P _ rfl (fix_upper_back P I j u hxl)
    (fun x hx => ⟨_, fix_upper_forward P I j u hc hl hxu hint x hx⟩)

theorem fix_upper_keeps_feas (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hint : I j → ∃ z : Int, u = z) :
    KeepsFeas I P (setLower P j u) :=
  keeps_feas_of_back_and_forth I P _ (fix_upper_back P I j u hxl)
    (fun x hx => ⟨_, fix_upper_forward_feasible P I j u hl hxu hint x hx⟩)

/-- C2 (iii). -/
theorem fix_upper_optimum_is_optimum (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hint : I j → ∃ z : Int, u = z) (x : Fin n → Rat) :
    MOptimal (setLower P j u) I x → MOptimal P I x :=
  (fix_upper_keeps_opt P I j u hc hl hxu hxl hint).1 x

/-- C2 (iv). -/
theorem fix_upper_optimum_exists_iff (P : LP m n) (I : Fin n → Prop) (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock P j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hint : I j → ∃ z : Int, u = z) :
    (∃ x, MOptimal P I x) ↔ (∃ x, MOptimal (setLower P j u) I x) :=
  (fix_upper_keeps_opt P I j u hc hl hxu hxl hint).2

/-- One column, no rows, xl = 1 > xu = 0, cost 0. -/
def badBoxLP : LP 0 1 where
  A := fun i => i.elim0
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => none
  xl := fun _ => some 1
  xu := fun _ => some 0

/-- C1's hypothesis l ≤ u is needed: without it P (an empty box) has no feasible point,
    while P' (both bounds 1) has the optimum x = 1. -/
theorem fix_lower_needs_l_le_u :
    0 ≤ badBoxLP.c 0 ∧ NoDownLock badBoxLP 0 ∧ badBoxLP.xl 0 = some 1 ∧
    (¬ ∃ x, MFeasible badBoxLP (fun _ => True) x) ∧
    MOptimal (setUpper badBoxLP 0 1) (fun _ => True) (fun _ => 1) ∧
    ¬ KeepsOpt (fun _ => True) badBoxLP (setUpper badBoxLP 0 1) := by
  have hnone : ¬ ∃ x, MFeasible badBoxLP (fun _ => True) x := by
    rintro ⟨x, hx⟩
    have h1 := (hx.1.2 0).1 1 rfl
    have h2 := (hx.1.2 0).2 0 rfl
    grind
  have hopt : MOptimal (setUpper badBoxLP 0 1) (fun _ => True) (fun _ => 1) := by
    refine ⟨⟨⟨fun i => i.elim0, fun k => ?_⟩, fun k _ => ⟨1, by simp⟩⟩, fun z _ => ?_⟩
    · rw [fin1_eq k]
      exact ⟨fun l hl => by simp [setUpper, withCols, badBoxLP] at hl; rw [← hl]; grind,
        fun u hu => by simp [setUpper, withCols, updOpt] at hu; rw [← hu]; grind⟩
    · simp [obj, dot, sumN, setUpper, withCols, badBoxLP]
  refine ⟨by simp [badBoxLP], fun i => i.elim0, rfl, hnone, hopt, fun h => ?_⟩
  exact hnone ⟨_, (h.1 _ hopt).1⟩

/-! ### C3. An integer column with a fractional lower bound -/

/-- min x subject to x ≥ 1/2, x integer: one column, no rows (DominatedColumns.halfLP). -/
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

theorem ceil_half : Rat.ceil (1/2) = 1 := by
  have h1 : Rat.ceil (1/2) ≤ 1 := Rat.ceil_le_iff.mpr (by simp; grind)
  have h2 : (1/2 : Rat) ≤ ((Rat.ceil (1/2) : Int) : Rat) := Rat.le_ceil
  by_cases h3 : 1 ≤ Rat.ceil (1/2)
  · omega
  · have : Rat.ceil (1/2) ≤ 0 := by omega
    have : ((Rat.ceil (1/2) : Int) : Rat) ≤ ((0 : Int) : Rat) := Rat.intCast_le_intCast.mpr this
    simp at this; grind

theorem half_not_integer : ¬ ∃ z : Int, (1/2 : Rat) = z := by
  rintro ⟨k, hk⟩
  have : ((2 * k : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; grind
  have := Rat.intCast_inj.mp this
  omega

/-- C3 (a): fixing the integer column at the fractional l = 1/2 (every hypothesis of C1 but
    the integrality of l holds) turns a problem with an optimum (x = 1) into one with no
    mixed-integer feasible point. -/
theorem fix_at_fractional_l_loses_optimum :
    0 ≤ halfLP.c 0 ∧ NoDownLock halfLP 0 ∧ halfLP.xl 0 = some (1/2) ∧
    (∀ u, halfLP.xu 0 = some u → 1/2 ≤ u) ∧ ¬ (∃ z : Int, (1/2 : Rat) = z) ∧
    MOptimal halfLP allCols (fun _ => 1) ∧
    (¬ ∃ x, MFeasible (setUpper halfLP 0 (1/2)) allCols x) := by
  refine ⟨?_, ?_, rfl, ?_, half_not_integer, ⟨⟨⟨fun i => i.elim0, fun k => ?_⟩,
    fun k _ => ⟨1, by simp⟩⟩, fun z hz => ?_⟩, ?_⟩
  · simp [halfLP]; grind
  · intro i; exact i.elim0
  · intro u hu; simp [halfLP] at hu
  · rw [fin1_eq k]
    exact ⟨fun l hl => by simp [halfLP] at hl; rw [← hl]; grind, fun u hu => by cases hu⟩
  · rw [halfLP_obj, halfLP_obj]
    obtain ⟨k, hk⟩ := hz.2 0 trivial
    have h1 := (hz.1.2 0).1 (1/2) rfl
    rw [hk] at h1 ⊢
    by_cases h3 : 1 ≤ k
    · have := Rat.intCast_le_intCast.mpr h3; simp at this ⊢; exact this
    · have : k ≤ 0 := by omega
      have : ((k : Int) : Rat) ≤ ((0 : Int) : Rat) := Rat.intCast_le_intCast.mpr this
      simp at this; grind
  · rintro ⟨x, hx⟩
    have h1 := (hx.1.2 0).1 (1/2) rfl
    have h2 := (hx.1.2 0).2 (1/2) (by simp [setUpper, withCols, updOpt])
    obtain ⟨k, hk⟩ := hx.2 0 trivial
    exact half_not_integer ⟨k, by rw [← hk]; grind⟩

/-- C3 (b): leaving the column alone is trivially sound. -/
theorem leave_alone_keeps_opt (I : Fin n → Prop) (P : LP m n) : KeepsOpt I P P :=
  keeps_opt_refl I P

/-- Raising the lower bound of an integer column from l to ⌈l⌉ keeps the mixed-integer
    feasible set exactly. -/
theorem ceil_tighten_same_mfeasible (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hI : I j) (hxl : P.xl j = some l) (x : Fin n → Rat) :
    MFeasible P I x ↔ MFeasible (setLower P j ((Rat.ceil l : Int) : Rat)) I x := by
  constructor
  · intro hx
    refine ⟨⟨hx.1.1, fun k => ?_⟩, hx.2⟩
    by_cases hk : k = j
    · subst hk
      refine ⟨fun l' h' => ?_, (hx.1.2 k).2⟩
      simp [setLower, withCols, updOpt] at h'; rw [← h']
      exact ceil_le_integral P I k l x hI hxl hx
    · have := hx.1.2 k
      simp only [setLower, withCols, updOpt, hk, ite_false]
      exact this
  · intro hx
    refine ⟨⟨hx.1.1, fun k => ?_⟩, hx.2⟩
    by_cases hk : k = j
    · subst hk
      refine ⟨fun l' h' => ?_, (hx.1.2 k).2⟩
      rw [hxl] at h'; cases h'
      have h1 := (hx.1.2 k).1 ((Rat.ceil l : Int) : Rat) (by simp [setLower, withCols, updOpt])
      have h2 : l ≤ ((Rat.ceil l : Int) : Rat) := Rat.le_ceil
      grind
    · have := hx.1.2 k
      simp only [setLower, withCols, updOpt, hk, ite_false] at this
      exact this

/-- The problem of C3 (c): column j's two bounds set to ⌈l⌉. -/
def fixAtCeil (P : LP m n) (j : Fin n) (l : Rat) : LP m n :=
  setUpper (setLower P j ((Rat.ceil l : Int) : Rat)) j ((Rat.ceil l : Int) : Rat)

theorem fixAtCeil_bounds (P : LP m n) (j : Fin n) (l : Rat) :
    (fixAtCeil P j l).xl j = some ((Rat.ceil l : Int) : Rat) ∧
    (fixAtCeil P j l).xu j = some ((Rat.ceil l : Int) : Rat) ∧
    (∀ k, k ≠ j → (fixAtCeil P j l).xl k = P.xl k ∧ (fixAtCeil P j l).xu k = P.xu k) := by
  refine ⟨by simp [fixAtCeil, setUpper, setLower, withCols, updOpt],
    by simp [fixAtCeil, setUpper, setLower, withCols, updOpt], fun k hk => ?_⟩
  simp [fixAtCeil, setUpper, setLower, withCols, updOpt, hk]

/-- C3 (c): fixing at ⌈l⌉ (both bounds) keeps the optimum, when ⌈l⌉ ≤ u (or no u). -/
theorem fix_at_ceil_keeps_opt (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hI : I j) (hc : 0 ≤ P.c j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → ((Rat.ceil l : Int) : Rat) ≤ u) :
    KeepsOpt I P (fixAtCeil P j l) :=
  keeps_opt_trans I P _ _
    (keeps_opt_of_mfeasible_iff I P (setLower P j ((Rat.ceil l : Int) : Rat)) rfl
      (ceil_tighten_same_mfeasible P I j l hI hxl))
    (fix_lower_keeps_opt (setLower P j ((Rat.ceil l : Int) : Rat)) I j _ hc hl
      (by simp [setLower, withCols, updOpt]) hxu (fun _ => ⟨_, rfl⟩))

theorem fix_at_ceil_keeps_feas (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l : Rat)
    (hI : I j) (hl : NoDownLock P j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → ((Rat.ceil l : Int) : Rat) ≤ u) :
    KeepsFeas I P (fixAtCeil P j l) :=
  keeps_feas_trans I P _ _
    (keeps_feas_of_mfeasible_iff I P _ (ceil_tighten_same_mfeasible P I j l hI hxl))
    (fix_lower_keeps_feas (setLower P j ((Rat.ceil l : Int) : Rat)) I j _ hl
      (by simp [setLower, withCols, updOpt]) hxu (fun _ => ⟨_, rfl⟩))

/-- C3 (c): when ⌈l⌉ > u, P has no mixed-integer feasible point. -/
theorem ceil_above_upper_no_mfeasible (P : LP m n) (I : Fin n → Prop) (j : Fin n) (l u : Rat)
    (hI : I j) (hxl : P.xl j = some l) (hxu : P.xu j = some u)
    (hgt : u < ((Rat.ceil l : Int) : Rat)) : ¬ ∃ x, MFeasible P I x := by
  rintro ⟨x, hx⟩
  have h1 := ceil_le_integral P I j l x hI hxl hx
  have h2 := (hx.1.2 j).2 u hxu
  grind

/-- An integer column with 1/2 ≤ x ≤ 1/2, no rows. -/
def halfBoxLP : LP 0 1 where
  A := fun i => i.elim0
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => none
  xl := fun _ => some (1/2)
  xu := fun _ => some (1/2)

/-- C3 (c), where it stops: with ⌈l⌉ = 1 > u = 1/2 the problem has no mixed-integer
    feasible point, but the problem fixed at ⌈l⌉ has one (x = 1): the rule must declare the
    problem infeasible there, not fix the column. -/
theorem fix_at_ceil_above_upper_wrong :
    (¬ ∃ x, MFeasible halfBoxLP allCols x) ∧ MFeasible (fixAtCeil halfBoxLP 0 (1/2)) allCols
      (fun _ => 1) := by
  refine ⟨ceil_above_upper_no_mfeasible halfBoxLP allCols 0 (1/2) (1/2) trivial rfl rfl
    (by rw [ceil_half]; simp; grind), ⟨⟨fun i => i.elim0, fun k => ?_⟩, fun k _ => ⟨1, by simp⟩⟩⟩
  rw [fin1_eq k]
  obtain ⟨h1, h2, _⟩ := fixAtCeil_bounds halfBoxLP 0 (1/2)
  rw [ceil_half] at h1 h2
  exact ⟨fun l hl => by rw [h1] at hl; cases hl; simp, fun u hu => by rw [h2] at hu; cases hu; simp⟩

/-! ### C4. Improves forever, over mixed-integer points -/

/-- C4: c_j > 0, no down-lock, no lower bound, one mixed-integer feasible point ⇒ every B is
    beaten by a mixed-integer feasible point (whole steps). -/
theorem mimproves_forever_unbounded (P : LP m n) (I : Fin n → Prop) (j : Fin n)
    (x : Fin n → Rat) (hc : 0 < P.c j) (hl : NoDownLock P j) (hxl : P.xl j = none)
    (hf : MFeasible P I x) : MUnbounded P I := by
  intro B
  by_cases hB : obj P x < B
  · exact ⟨x, hf, hB⟩
  · have hq0 : 0 ≤ (obj P x - B + 1) / P.c j := div_nonneg' _ _ (by grind) hc
    have hqc : (obj P x - B + 1) / P.c j * P.c j = obj P x - B + 1 := div_mul_back _ _ hc
    have ht : (obj P x - B + 1) / P.c j ≤ ((Rat.ceil ((obj P x - B + 1) / P.c j) : Int) : Rat) :=
      Rat.le_ceil
    obtain ⟨h1, h2⟩ := improves_forever P j x ((Rat.ceil ((obj P x - B + 1) / P.c j) : Int) : Rat)
      hl hxl hf.1 (by grind)
    refine ⟨_, ⟨h1, integral_setv I x j _ hf.2 (fun hI => ?_)⟩, ?_⟩
    · obtain ⟨z, hz⟩ := hf.2 j hI
      exact ⟨z - Rat.ceil ((obj P x - B + 1) / P.c j), by rw [hz, Rat.intCast_sub]⟩
    · rw [h2]
      have := mul_le_mul_of_nonneg (Rat.le_of_lt hc) ht
      grind

theorem munbounded_no_moptimal (P : LP m n) (I : Fin n → Prop) (h : MUnbounded P I) :
    ¬ ∃ x, MOptimal P I x := by
  rintro ⟨x, _, ho⟩
  obtain ⟨z, hz, hlt⟩ := h (obj P x)
  have := ho z hz
  grind

/-- C4 mirror: c_j < 0, no up-lock, no upper bound. -/
theorem mimproves_forever_up_unbounded (P : LP m n) (I : Fin n → Prop) (j : Fin n)
    (x : Fin n → Rat) (hc : P.c j < 0) (hl : NoUpLock P j) (hxu : P.xu j = none)
    (hf : MFeasible P I x) : MUnbounded P I := by
  intro B
  by_cases hB : obj P x < B
  · exact ⟨x, hf, hB⟩
  · have hc' : 0 < -P.c j := by grind
    have hq0 : 0 ≤ (obj P x - B + 1) / (-P.c j) := div_nonneg' _ _ (by grind) hc'
    have hqc : (obj P x - B + 1) / (-P.c j) * (-P.c j) = obj P x - B + 1 :=
      div_mul_back _ _ hc'
    have ht : (obj P x - B + 1) / (-P.c j) ≤
        ((Rat.ceil ((obj P x - B + 1) / (-P.c j)) : Int) : Rat) := Rat.le_ceil
    obtain ⟨h1, h2⟩ := improves_forever_up P j x
      ((Rat.ceil ((obj P x - B + 1) / (-P.c j)) : Int) : Rat) hl hxu hf.1 (by grind)
    refine ⟨_, ⟨h1, integral_setv I x j _ hf.2 (fun hI => ?_)⟩, ?_⟩
    · obtain ⟨z, hz⟩ := hf.2 j hI
      exact ⟨z + Rat.ceil ((obj P x - B + 1) / (-P.c j)), by rw [hz, Rat.intCast_add]⟩
    · rw [h2]
      have := mul_le_mul_of_nonneg (Rat.le_of_lt hc') ht
      grind

theorem mimproves_forever_no_moptimal (P : LP m n) (I : Fin n → Prop) (j : Fin n)
    (hc : 0 < P.c j) (hl : NoDownLock P j) (hxl : P.xl j = none) :
    ¬ ∃ x, MOptimal P I x := by
  rintro ⟨x, hx⟩
  exact munbounded_no_moptimal P I (mimproves_forever_unbounded P I j x hc hl hxl hx.1) ⟨x, hx⟩

theorem mimproves_forever_up_no_moptimal (P : LP m n) (I : Fin n → Prop) (j : Fin n)
    (hc : P.c j < 0) (hl : NoUpLock P j) (hxu : P.xu j = none) :
    ¬ ∃ x, MOptimal P I x := by
  rintro ⟨x, hx⟩
  exact munbounded_no_moptimal P I (mimproves_forever_up_unbounded P I j x hc hl hxu hx.1) ⟨x, hx⟩

/-! ### C5. The locks may be read on freed rows -/

/-- C5: fixing j through its bounds in P₂ (P with redundant sides freed), locks read on P₂,
    keeps the optimum of P. -/
theorem locks_on_freed_rows_keeps_opt (P : LP m n) (I : Fin n → Prop)
    (rl' ru' : Fin m → Option Rat) (h : RelaxRows P rl' ru') (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) :
    KeepsOpt I P (setUpper (withRows P rl' ru') j l) :=
  keeps_opt_trans I P _ _
    (keeps_opt_of_mfeasible_iff I P (withRows P rl' ru') rfl (relax_same_mfeasible P I rl' ru' h))
    (fix_lower_keeps_opt (withRows P rl' ru') I j l hc hl hxl hxu hint)

/-- C5 as worded: (iii) and (iv). -/
theorem locks_on_freed_rows (P : LP m n) (I : Fin n → Prop)
    (rl' ru' : Fin m → Option Rat) (h : RelaxRows P rl' ru') (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) :
    (∀ x, MOptimal (setUpper (withRows P rl' ru') j l) I x → MOptimal P I x) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ x, MOptimal (setUpper (withRows P rl' ru') j l) I x)) :=
  locks_on_freed_rows_keeps_opt P I rl' ru' h j l hc hl hxl hxu hint

/-- C5, the rows kept: the locks read on P₂, the column fixed in P itself (rows not freed).
    The freed sides stay redundant over the smaller box (A2), so this is the same. -/
theorem locks_on_freed_rows_rows_kept (P : LP m n) (I : Fin n → Prop)
    (rl' ru' : Fin m → Option Rat) (h : RelaxRows P rl' ru') (j : Fin n) (l : Rat)
    (hc : 0 ≤ P.c j) (hl : NoDownLock (withRows P rl' ru') j) (hxl : P.xl j = some l)
    (hxu : ∀ u, P.xu j = some u → l ≤ u) (hint : I j → ∃ z : Int, l = z) :
    KeepsOpt I P (setUpper P j l) := by
  have h' : RelaxRows (setUpper P j l) rl' ru' :=
    relax_rows_survive_tightening P (setUpper P j l) rl' ru' rfl rfl rfl
      (fun x hx => inbox_setUpper_back P j l x hxu hx) h
  have hiff : ∀ x, MFeasible (setUpper (withRows P rl' ru') j l) I x ↔
      MFeasible (setUpper P j l) I x := fun x =>
    (relax_same_mfeasible (setUpper P j l) I rl' ru' h' x).symm
  exact keeps_opt_trans I P _ _ (locks_on_freed_rows_keeps_opt P I rl' ru' h j l hc hl hxl hxu hint)
    (keeps_opt_of_mfeasible_iff I _ _ rfl hiff)

/-- C5 mirror (C2 read on freed rows). -/
theorem locks_on_freed_rows_up_keeps_opt (P : LP m n) (I : Fin n → Prop)
    (rl' ru' : Fin m → Option Rat) (h : RelaxRows P rl' ru') (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock (withRows P rl' ru') j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hint : I j → ∃ z : Int, u = z) :
    KeepsOpt I P (setLower (withRows P rl' ru') j u) :=
  keeps_opt_trans I P _ _
    (keeps_opt_of_mfeasible_iff I P (withRows P rl' ru') rfl (relax_same_mfeasible P I rl' ru' h))
    (fix_upper_keeps_opt (withRows P rl' ru') I j u hc hl hxu hxl hint)

theorem locks_on_freed_rows_up_rows_kept (P : LP m n) (I : Fin n → Prop)
    (rl' ru' : Fin m → Option Rat) (h : RelaxRows P rl' ru') (j : Fin n) (u : Rat)
    (hc : P.c j ≤ 0) (hl : NoUpLock (withRows P rl' ru') j) (hxu : P.xu j = some u)
    (hxl : ∀ l, P.xl j = some l → l ≤ u) (hint : I j → ∃ z : Int, u = z) :
    KeepsOpt I P (setLower P j u) := by
  have h' : RelaxRows (setLower P j u) rl' ru' :=
    relax_rows_survive_tightening P (setLower P j u) rl' ru' rfl rfl rfl
      (fun x hx => inbox_setLower_back P j u x hxl hx) h
  have hiff : ∀ x, MFeasible (setLower (withRows P rl' ru') j u) I x ↔
      MFeasible (setLower P j u) I x := fun x =>
    (relax_same_mfeasible (setLower P j u) I rl' ru' h' x).symm
  exact keeps_opt_trans I P _ _
    (locks_on_freed_rows_up_keeps_opt P I rl' ru' h j u hc hl hxu hxl hint)
    (keeps_opt_of_mfeasible_iff I _ _ rfl hiff)

/-! ### C6. P4 keeps the optimum, not the points -/

/-- No rows, cost 0, one integer column in {0, 1}. -/
def binLP : LP 0 1 where
  A := fun i => i.elim0
  c := fun _ => 0
  rl := fun _ => none
  ru := fun _ => none
  xl := fun _ => some 0
  xu := fun _ => some 1

/-- C6: every hypothesis of C1 holds (l = 0), yet x = 1 is mixed-integer feasible for P and
    not for P' (column fixed at 0). -/
theorem fix_lower_drops_points :
    0 ≤ binLP.c 0 ∧ NoDownLock binLP 0 ∧ binLP.xl 0 = some 0 ∧
    (∀ u, binLP.xu 0 = some u → 0 ≤ u) ∧ (allCols 0 → ∃ z : Int, (0 : Rat) = z) ∧
    MFeasible binLP allCols (fun _ => 1) ∧ ¬ MFeasible (setUpper binLP 0 0) allCols (fun _ => 1) := by
  refine ⟨by simp [binLP], fun i => i.elim0, rfl, fun u hu => by cases hu; grind,
    fun _ => ⟨0, by simp⟩, ⟨⟨fun i => i.elim0, fun k => ?_⟩, fun k _ => ⟨1, by simp⟩⟩, fun h => ?_⟩
  · exact ⟨fun l hl => by cases hl; grind, fun u hu => by cases hu; grind⟩
  · have := (h.1.2 0).2 0 (by simp [setUpper, withCols, updOpt])
    grind

/-! ## D. Composition -/

/-- A1 gives "keeps the optimum" (any set of redundant sides; `freeRow`, `freeLowerSide`,
    `freeUpperSide` are instances, see `relax_rows_free_row` and the two after it). -/
theorem relax_keeps_opt (P : LP m n) (I : Fin n → Prop) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') : KeepsOpt I P (withRows P rl' ru') :=
  keeps_opt_of_mfeasible_iff I P (withRows P rl' ru') rfl (relax_same_mfeasible P I rl' ru' h)

theorem free_row_keeps_opt (P : LP m n) (I : Fin n → Prop) (i : Fin m)
    (h : RowRedundant P i) : KeepsOpt I P (freeRow P i) :=
  relax_keeps_opt P I _ _ (relax_rows_free_row P i h)

/-- B2 gives "keeps the optimum". -/
theorem forcing_up_keeps_opt (P : LP m n) (I : Fin n → Prop) (i : Fin m) (b : Fin n → Rat)
    (h : ForcingUp P i b) (hcons : BoundsConsistent P i b) : KeepsOpt I P (fixRowCols P i b) :=
  keeps_opt_of_mfeasible_iff I P (fixRowCols P i b) rfl (forcing_up_same_mfeasible P I i b h hcons)

/-- B4 gives "keeps the optimum". -/
theorem forcing_down_keeps_opt (P : LP m n) (I : Fin n → Prop) (i : Fin m) (b : Fin n → Rat)
    (h : ForcingDown P i b) (hcons : BoundsConsistent P i b) : KeepsOpt I P (fixRowCols P i b) :=
  keeps_opt_of_mfeasible_iff I P (fixRowCols P i b) rfl
    (forcing_down_same_mfeasible P I i b h hcons)

/-- One application of one of the three rules, with its hypotheses read on the current
    problem. -/
inductive Step (I : Fin n → Prop) : LP m n → LP m n → Prop where
  /-- P2: any set of sides, each redundant over the current box, freed. -/
  | relax (P : LP m n) (rl' ru' : Fin m → Option Rat) (h : RelaxRows P rl' ru') :
      Step I P (withRows P rl' ru')
  /-- P3 at the upper side. -/
  | forceUp (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingUp P i b)
      (hcons : BoundsConsistent P i b) : Step I P (fixRowCols P i b)
  /-- P3 at the lower side. -/
  | forceDown (P : LP m n) (i : Fin m) (b : Fin n → Rat) (h : ForcingDown P i b)
      (hcons : BoundsConsistent P i b) : Step I P (fixRowCols P i b)
  /-- P4 at the lower bound. -/
  | domLower (P : LP m n) (j : Fin n) (l : Rat) (hc : 0 ≤ P.c j) (hl : NoDownLock P j)
      (hxl : P.xl j = some l) (hxu : ∀ u, P.xu j = some u → l ≤ u)
      (hint : I j → ∃ z : Int, l = z) : Step I P (setUpper P j l)
  /-- P4 at the upper bound. -/
  | domUpper (P : LP m n) (j : Fin n) (u : Rat) (hc : P.c j ≤ 0) (hl : NoUpLock P j)
      (hxu : P.xu j = some u) (hxl : ∀ l, P.xl j = some l → l ≤ u)
      (hint : I j → ∃ z : Int, u = z) : Step I P (setLower P j u)
  /-- P4 at the lower bound of an integer column with any l, fixed at ⌈l⌉ (C3 (c)). -/
  | domCeil (P : LP m n) (j : Fin n) (l : Rat) (hI : I j) (hc : 0 ≤ P.c j)
      (hl : NoDownLock P j) (hxl : P.xl j = some l)
      (hxu : ∀ u, P.xu j = some u → ((Rat.ceil l : Int) : Rat) ≤ u) :
      Step I P (fixAtCeil P j l)

/-- A finite sequence of steps, in any order. -/
inductive Steps (I : Fin n → Prop) : LP m n → LP m n → Prop where
  | refl (P : LP m n) : Steps I P P
  | cons (P Q R : LP m n) : Step I P Q → Steps I Q R → Steps I P R

theorem step_keeps_opt (I : Fin n → Prop) (P Q : LP m n) (h : Step I P Q) : KeepsOpt I P Q := by
  cases h with
  | relax rl' ru' h => exact relax_keeps_opt P I rl' ru' h
  | forceUp i b h hcons => exact forcing_up_keeps_opt P I i b h hcons
  | forceDown i b h hcons => exact forcing_down_keeps_opt P I i b h hcons
  | domLower j l hc hl hxl hxu hint => exact fix_lower_keeps_opt P I j l hc hl hxl hxu hint
  | domUpper j u hc hl hxu hxl hint => exact fix_upper_keeps_opt P I j u hc hl hxu hxl hint
  | domCeil j l hI hc hl hxl hxu => exact fix_at_ceil_keeps_opt P I j l hI hc hl hxl hxu

theorem step_keeps_feas (I : Fin n → Prop) (P Q : LP m n) (h : Step I P Q) :
    KeepsFeas I P Q := by
  cases h with
  | relax rl' ru' h => exact keeps_feas_of_mfeasible_iff I P _ (relax_same_mfeasible P I rl' ru' h)
  | forceUp i b h hcons =>
    exact keeps_feas_of_mfeasible_iff I P _ (forcing_up_same_mfeasible P I i b h hcons)
  | forceDown i b h hcons =>
    exact keeps_feas_of_mfeasible_iff I P _ (forcing_down_same_mfeasible P I i b h hcons)
  | domLower j l _ hl hxl hxu hint => exact fix_lower_keeps_feas P I j l hl hxl hxu hint
  | domUpper j u _ hl hxu hxl hint => exact fix_upper_keeps_feas P I j u hl hxu hxl hint
  | domCeil j l hI _ hl hxl hxu => exact fix_at_ceil_keeps_feas P I j l hI hl hxl hxu

theorem steps_keep_opt (I : Fin n → Prop) (P Q : LP m n) (h : Steps I P Q) : KeepsOpt I P Q := by
  induction h with
  | refl P => exact keeps_opt_refl I P
  | cons P Q R hs _ ih => exact keeps_opt_trans I P Q R (step_keeps_opt I P Q hs) ih

theorem steps_keep_feas (I : Fin n → Prop) (P Q : LP m n) (h : Steps I P Q) :
    KeepsFeas I P Q := by
  induction h with
  | refl P => exact keeps_feas_refl I P
  | cons P Q R hs _ ih => exact keeps_feas_trans I P Q R (step_keeps_feas I P Q hs) ih

/-- D, the conclusion: any finite sequence of the three rules, in any order, gives a problem
    whose every optimum is an optimum of P, which has an optimum exactly when P has one,
    and which has a mixed-integer feasible point exactly when P has one. -/
theorem bound_rules_keep_optimum (I : Fin n → Prop) (P Q : LP m n) (h : Steps I P Q) :
    (∀ x, MOptimal Q I x → MOptimal P I x) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ x, MOptimal Q I x)) ∧
    ((∃ x, MFeasible P I x) ↔ (∃ x, MFeasible Q I x)) :=
  ⟨(steps_keep_opt I P Q h).1, (steps_keep_opt I P Q h).2, steps_keep_feas I P Q h⟩

end BoundRulesAsBounds
#print axioms BoundRulesAsBounds.sumN_add
#print axioms BoundRulesAsBounds.sumN_mul
#print axioms BoundRulesAsBounds.sumN_zero
#print axioms BoundRulesAsBounds.sumN_le
#print axioms BoundRulesAsBounds.sumN_exchange
#print axioms BoundRulesAsBounds.fin_cases_last
#print axioms BoundRulesAsBounds.sumN_congr
#print axioms BoundRulesAsBounds.sumN_neg
#print axioms BoundRulesAsBounds.sumN_nonneg
#print axioms BoundRulesAsBounds.sumN_single
#print axioms BoundRulesAsBounds.mul_le_mul_of_nonneg
#print axioms BoundRulesAsBounds.mul_le_mul_of_nonpos
#print axioms BoundRulesAsBounds.dot_setv
#print axioms BoundRulesAsBounds.act_setv
#print axioms BoundRulesAsBounds.setv_self
#print axioms BoundRulesAsBounds.setv_other
#print axioms BoundRulesAsBounds.move_down_keeps_feasible
#print axioms BoundRulesAsBounds.lower_keeps_feasible
#print axioms BoundRulesAsBounds.lower_cost_exact
#print axioms BoundRulesAsBounds.lower_cost_le
#print axioms BoundRulesAsBounds.move_up_keeps_feasible
#print axioms BoundRulesAsBounds.raise_keeps_feasible
#print axioms BoundRulesAsBounds.raise_cost_exact
#print axioms BoundRulesAsBounds.raise_cost_le
#print axioms BoundRulesAsBounds.improves_forever
#print axioms BoundRulesAsBounds.improves_forever_up
#print axioms BoundRulesAsBounds.div_mul_back
#print axioms BoundRulesAsBounds.div_nonneg'
#print axioms BoundRulesAsBounds.set_integral
#print axioms BoundRulesAsBounds.ceil_le_integral
#print axioms BoundRulesAsBounds.fin1_eq
#print axioms BoundRulesAsBounds.relax_same_feasible
#print axioms BoundRulesAsBounds.obj_eq_of_c_eq
#print axioms BoundRulesAsBounds.act_eq_of_A_eq
#print axioms BoundRulesAsBounds.mfeasible_iff_of_feasible_iff
#print axioms BoundRulesAsBounds.moptimal_iff_of_mfeasible_iff
#print axioms BoundRulesAsBounds.keeps_opt_of_back_and_forth
#print axioms BoundRulesAsBounds.keeps_feas_of_back_and_forth
#print axioms BoundRulesAsBounds.keeps_opt_of_mfeasible_iff
#print axioms BoundRulesAsBounds.keeps_feas_of_mfeasible_iff
#print axioms BoundRulesAsBounds.keeps_opt_refl
#print axioms BoundRulesAsBounds.keeps_opt_trans
#print axioms BoundRulesAsBounds.keeps_feas_refl
#print axioms BoundRulesAsBounds.keeps_feas_trans
#print axioms BoundRulesAsBounds.integral_setv
#print axioms BoundRulesAsBounds.sumN_ge_term
#print axioms BoundRulesAsBounds.dot_sub_terms
#print axioms BoundRulesAsBounds.dot_neg_left
#print axioms BoundRulesAsBounds.forced_of_terms
#print axioms BoundRulesAsBounds.dot_congr_on_support
#print axioms BoundRulesAsBounds.row_redundant_sides
#print axioms BoundRulesAsBounds.relax_rows_free_row
#print axioms BoundRulesAsBounds.relax_rows_free_lower
#print axioms BoundRulesAsBounds.relax_rows_free_upper
#print axioms BoundRulesAsBounds.relax_same_mfeasible
#print axioms BoundRulesAsBounds.relax_same_moptimal
#print axioms BoundRulesAsBounds.free_row_same_mfeasible
#print axioms BoundRulesAsBounds.free_row_same_moptimal
#print axioms BoundRulesAsBounds.free_lower_same_mfeasible
#print axioms BoundRulesAsBounds.free_lower_same_moptimal
#print axioms BoundRulesAsBounds.free_upper_same_mfeasible
#print axioms BoundRulesAsBounds.free_upper_same_moptimal
#print axioms BoundRulesAsBounds.redundant_survives_tightening
#print axioms BoundRulesAsBounds.relax_rows_survive_tightening
#print axioms BoundRulesAsBounds.tighter_bounds_box_contained
#print axioms BoundRulesAsBounds.freed_within_tolerance
#print axioms BoundRulesAsBounds.freed_contains_feasible
#print axioms BoundRulesAsBounds.oneRowLP_act
#print axioms BoundRulesAsBounds.freed_tolerance_is_reached
#print axioms BoundRulesAsBounds.redundant_lost_when_box_grows
#print axioms BoundRulesAsBounds.forcing_up_terms
#print axioms BoundRulesAsBounds.forcing_down_terms
#print axioms BoundRulesAsBounds.forcing_up_least
#print axioms BoundRulesAsBounds.forcing_up_fixes
#print axioms BoundRulesAsBounds.forcing_down_fixes
#print axioms BoundRulesAsBounds.fixed_box_values
#print axioms BoundRulesAsBounds.fix_row_cols_same_feasible
#print axioms BoundRulesAsBounds.forcing_up_same_mfeasible
#print axioms BoundRulesAsBounds.forcing_up_same_moptimal
#print axioms BoundRulesAsBounds.fixed_box_act
#print axioms BoundRulesAsBounds.forcing_up_row_redundant_after
#print axioms BoundRulesAsBounds.fixed_fractional_no_mfeasible
#print axioms BoundRulesAsBounds.forcing_up_fractional_no_mfeasible
#print axioms BoundRulesAsBounds.forcing_down_same_mfeasible
#print axioms BoundRulesAsBounds.forcing_down_same_moptimal
#print axioms BoundRulesAsBounds.forcing_down_row_redundant_after
#print axioms BoundRulesAsBounds.forcing_down_fractional_no_mfeasible
#print axioms BoundRulesAsBounds.forcing_needs_consistent_bounds
#print axioms BoundRulesAsBounds.fin2_cases
#print axioms BoundRulesAsBounds.slackLP_act
#print axioms BoundRulesAsBounds.slackLP_obj
#print axioms BoundRulesAsBounds.slack_fix_obj
#print axioms BoundRulesAsBounds.slack_A_ne
#print axioms BoundRulesAsBounds.forcing_within_slack_loses_optimum
#print axioms BoundRulesAsBounds.inbox_setUpper_back
#print axioms BoundRulesAsBounds.inbox_setLower_back
#print axioms BoundRulesAsBounds.fix_lower_back
#print axioms BoundRulesAsBounds.fix_lower_forward_feasible
#print axioms BoundRulesAsBounds.fix_lower_forward
#print axioms BoundRulesAsBounds.fix_lower_keeps_opt
#print axioms BoundRulesAsBounds.fix_lower_keeps_feas
#print axioms BoundRulesAsBounds.fix_lower_optimum_is_optimum
#print axioms BoundRulesAsBounds.fix_lower_optimum_exists_iff
#print axioms BoundRulesAsBounds.fix_upper_back
#print axioms BoundRulesAsBounds.fix_upper_forward_feasible
#print axioms BoundRulesAsBounds.fix_upper_forward
#print axioms BoundRulesAsBounds.fix_upper_keeps_opt
#print axioms BoundRulesAsBounds.fix_upper_keeps_feas
#print axioms BoundRulesAsBounds.fix_upper_optimum_is_optimum
#print axioms BoundRulesAsBounds.fix_upper_optimum_exists_iff
#print axioms BoundRulesAsBounds.fix_lower_needs_l_le_u
#print axioms BoundRulesAsBounds.halfLP_obj
#print axioms BoundRulesAsBounds.ceil_half
#print axioms BoundRulesAsBounds.half_not_integer
#print axioms BoundRulesAsBounds.fix_at_fractional_l_loses_optimum
#print axioms BoundRulesAsBounds.leave_alone_keeps_opt
#print axioms BoundRulesAsBounds.ceil_tighten_same_mfeasible
#print axioms BoundRulesAsBounds.fixAtCeil_bounds
#print axioms BoundRulesAsBounds.fix_at_ceil_keeps_opt
#print axioms BoundRulesAsBounds.fix_at_ceil_keeps_feas
#print axioms BoundRulesAsBounds.ceil_above_upper_no_mfeasible
#print axioms BoundRulesAsBounds.fix_at_ceil_above_upper_wrong
#print axioms BoundRulesAsBounds.mimproves_forever_unbounded
#print axioms BoundRulesAsBounds.munbounded_no_moptimal
#print axioms BoundRulesAsBounds.mimproves_forever_up_unbounded
#print axioms BoundRulesAsBounds.mimproves_forever_no_moptimal
#print axioms BoundRulesAsBounds.mimproves_forever_up_no_moptimal
#print axioms BoundRulesAsBounds.locks_on_freed_rows_keeps_opt
#print axioms BoundRulesAsBounds.locks_on_freed_rows
#print axioms BoundRulesAsBounds.locks_on_freed_rows_rows_kept
#print axioms BoundRulesAsBounds.locks_on_freed_rows_up_keeps_opt
#print axioms BoundRulesAsBounds.locks_on_freed_rows_up_rows_kept
#print axioms BoundRulesAsBounds.fix_lower_drops_points
#print axioms BoundRulesAsBounds.relax_keeps_opt
#print axioms BoundRulesAsBounds.free_row_keeps_opt
#print axioms BoundRulesAsBounds.forcing_up_keeps_opt
#print axioms BoundRulesAsBounds.forcing_down_keeps_opt
#print axioms BoundRulesAsBounds.step_keeps_opt
#print axioms BoundRulesAsBounds.step_keeps_feas
#print axioms BoundRulesAsBounds.steps_keep_opt
#print axioms BoundRulesAsBounds.steps_keep_feas
#print axioms BoundRulesAsBounds.bound_rules_keep_optimum
