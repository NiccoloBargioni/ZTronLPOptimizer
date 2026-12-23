/-
  PresolveAudit.lean: the exact mathematics behind the presolve audit and the escape check
  (SPECIFICATION-v0.2.md §13.5, group DEF-05). Exact `Rat`, core Lean only (no import). It
  continues Restarts.lean (a presolve step as two facts; what it refutes of a reduced point).

  The model. `MIP m n`: rows with optional sides, columns with optional bounds, integrality `I`,
  cost and constant. `MF` = integer-feasible, `LF` = feasible for the relaxation. All problems of
  a run live on one index set: a removed column has entries 0 and no bounds (`dropCol P j v`, the
  sides shifted by `A_ij·v`), a removed row no sides (`dropRow`). So the restriction of a point is
  the point, whose removed entries nothing reads (`drop_ignores`), and the audit's check after a
  firing P → P' is `MF P' x`. `Keeps P P'`: every integer-feasible point passes. `Moves P P' mv`:
  `mv x` passes and is no worse.

  REFUTED as worded, with the nearest true statement:
  * a first-class firing removes a column at the reference's value (A1), with "empty columns" in
    the first class: `A1_empty_column_other_value` → `A1_fixing_keeps_iff`, `A1_empty_column`;
  * the check of the active columns and rows sees a wrong fixing: `A1_wrong_fixing_is_masked`
    → `A1_own_value_check`; … a wrong row removal: `A1_wrong_row_removal_is_masked` (nothing
    here sees that one but the point's feasibility for the problem as given);
  * every second-class rule loses the restricted reference (A2): P4 by removal, P5 and P6 do not:
    `A2_P4_lower`, `A2_P4_upper`, `A2_P5_keeps`, `A2_P6_loses_nothing` (P6 loses nothing at
    all). P4 as a bound change and P8 do: `A2_P4_as_bounds_loses`, `A2_P8_fixed_loses`,
    `A2_P8_merge_loses`;
  * the first failure names an unsound rule when second-class firings ran unchecked (A3 (ii)):
    `A3_ii_refuted_P4_as_bounds`, `A3_ii_refuted_P8` → `A3_ii_true_for_identity_moves`,
    `A3a_names_only_unsound`, `A3b_failure_names_the_rule`, `A3b_run`;
  * the end check with the slack taken at the reference's value:
    `A4_slack_at_the_reference_false_alarm` → `A4_end_check` with `gap ≥ e`;
  * a point with `c x ≤ z − slack(z)` contradicts the proof: `A5_slack_is_not_enough`
    → `A5_contradiction_iff`, `A5_admitted_points`;
  * the re-solve with `.boundsOnly` uses no second-class rule:
    `A5_boundsOnly_repeats_the_P4_fault` → `A5_resolve`;
  * a removal does not grow a miss: `A6_removal_grows` → `A6_removal`, `A6_removal_own_value`;
  * "tolerance × terms" covers an implied bound: `A6_tolerance_times_terms_refuted`
    → `A6_implied_bound`; and `A6_chain`, `A6_integer_jump`.

  NOT proved: floating point; that a Swift rule meets the hypotheses here (the rules' own files);
  the mirrors that are the same line with the sign changed (M1 from below or with a negative
  entry, P3 at the lower side); the four cases of P8's domination, whose hypotheses are taken
  from DuplicateColumns.lean, and the ends of a merged row (DuplicateRowsMerge.lean).

  Compile with the 4.36.0 binary by its full path.
-/

namespace PresolveAudit

/-! # 0. Sums (copied from DominatedColumns.lean) -/

def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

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

theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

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

/-- One term of a sum of nonnegative terms is at most the sum. -/
theorem sumN_term_le (n : Nat) (f : Fin n → Rat) (h : ∀ j, 0 ≤ f j) (j : Fin n) :
    f j ≤ sumN n f := by
  have h1 := sumN_le n (fun k => if k = j then f j else 0) f (by
    intro k; split
    · next hk => rw [hk]; exact Rat.le_refl
    · exact h k)
  rw [sumN_single] at h1
  exact h1

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem mul_le_mul_of_nonpos {d a b : Rat} (hd : d ≤ 0) (h : a ≤ b) : d * b ≤ d * a := by
  have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ b - a by grind)
  grind

theorem le_of_mul_le_mul_pos {d a b : Rat} (hd : 0 < d) (h : d * a ≤ d * b) : a ≤ b := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos hd (show 0 < a - b by grind)
  grind

theorem mul_div_self' {a q : Rat} (ha : a ≠ 0) : a * (q / a) = q := by
  rw [Rat.div_def, Rat.mul_comm q, ← Rat.mul_assoc, Rat.mul_inv_cancel _ ha, Rat.one_mul]

/-! # 1. The problem, the point, the firing

All problems of a run live on ONE index set (as in DominatedColumns.lean, S8): a removed column
has entries and cost 0, no bounds and no integrality, a removed row has no sides. So the
restriction of a point to the active columns is the point itself, whose entry in a removed
column nothing reads (`drop_ignores`). -/

structure MIP (m n : Nat) where
  A : Fin m → Fin n → Rat
  c : Fin n → Rat
  c0 : Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  I : Fin n → Prop

def IsInt (q : Rat) : Prop := ∃ z : Int, (z : Rat) = q

/-- `t` lies within the (optional) bounds `lo`, `hi`. -/
def Within1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (∀ l, lo = some l → l ≤ t) ∧ (∀ u, hi = some u → t ≤ u)

variable {m n : Nat}

def act (P : MIP m n) (x : Fin n → Rat) (i : Fin m) : Rat := dot (P.A i) x
def obj (P : MIP m n) (x : Fin n → Rat) : Rat := dot P.c x + P.c0

/-- Integer-feasible. The audit's check after a firing is `MF P' x`: active columns inside the
working bounds, active rows inside the working (shifted) sides. -/
def MF (P : MIP m n) (x : Fin n → Rat) : Prop :=
  (∀ i, Within1 (P.rl i) (P.ru i) (act P x i)) ∧ (∀ j, Within1 (P.xl j) (P.xu j) (x j)) ∧
  (∀ j, P.I j → IsInt (x j))

/-- Feasible for the relaxation. -/
def LF (P : MIP m n) (x : Fin n → Rat) : Prop :=
  (∀ i, Within1 (P.rl i) (P.ru i) (act P x i)) ∧ (∀ j, Within1 (P.xl j) (P.xu j) (x j))

/-- The firing P → P' **keeps the points**: every integer-feasible point, restricted, passes. -/
def Keeps (P P' : MIP m n) : Prop := ∀ x, MF P x → MF P' x

def IsOpt (P : MIP m n) (x : Fin n → Rat) : Prop := MF P x ∧ ∀ y, MF P y → obj P x ≤ obj P y

/-- `x` with entry `j` replaced by `v`. -/
def setv (x : Fin n → Rat) (j : Fin n) (v : Rat) : Fin n → Rat := fun k => if k = j then v else x k

theorem setv_self (x : Fin n → Rat) (j : Fin n) (v : Rat) : setv x j v j = v := by simp [setv]
theorem setv_other (x : Fin n → Rat) (j k : Fin n) (v : Rat) (h : k ≠ j) : setv x j v k = x k := by
  simp [setv, h]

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

theorem dot_drop (a x : Fin n → Rat) (j : Fin n) :
    dot (fun k => if k = j then 0 else a k) x = dot a x - a j * x j := by
  unfold dot
  have e : (fun k => (if k = j then 0 else a k) * x k) =
      (fun k => a k * x k + (if k = j then -(a j * x j) else 0)) := by
    funext k
    by_cases h : k = j
    · subst h; simp; grind
    · simp [h]; grind
  rw [e, sumN_add, sumN_single]; grind

theorem dot_comb (a b x : Fin n → Rat) (q : Rat) :
    dot (fun k => a k - q * b k) x = dot a x - q * dot b x := by
  unfold dot
  have e : (fun k => (a k - q * b k) * x k) = (fun k => a k * x k + (-q) * (b k * x k)) := by
    funext k; grind
  rw [e, sumN_add, sumN_mul]; grind

theorem dot_scale (a b x : Fin n → Rat) (q : Rat) (h : ∀ k, b k = q * a k) :
    dot b x = q * dot a x := by
  unfold dot
  have e : (fun k => b k * x k) = (fun k => q * (a k * x k)) := by funext k; rw [h k]; grind
  rw [e, sumN_mul]

/-- New bounds of column j. -/
def setBounds (P : MIP m n) (j : Fin n) (lo hi : Option Rat) : MIP m n :=
  { P with xl := fun k => if k = j then lo else P.xl k, xu := fun k => if k = j then hi else P.xu k }

/-- New sides of row i. -/
def setSides (P : MIP m n) (i : Fin m) (lo hi : Option Rat) : MIP m n :=
  { P with rl := fun k => if k = i then lo else P.rl k, ru := fun k => if k = i then hi else P.ru k }

/-- Row i removed. -/
def dropRow (P : MIP m n) (i : Fin m) : MIP m n := setSides P i none none

/-- Column j removed at the value `v`: the sides shift by `A_ij·v`, the constant by `c_j·v`. -/
def dropCol (P : MIP m n) (j : Fin n) (v : Rat) : MIP m n :=
  { A := fun i k => if k = j then 0 else P.A i k
    c := fun k => if k = j then 0 else P.c k
    c0 := P.c0 + P.c j * v
    rl := fun i => (P.rl i).map (fun r => r - P.A i j * v)
    ru := fun i => (P.ru i).map (fun r => r - P.A i j * v)
    xl := fun k => if k = j then none else P.xl k
    xu := fun k => if k = j then none else P.xu k
    I := fun k => k ≠ j ∧ P.I k }

theorem within_none (t : Rat) : Within1 none none t := ⟨by simp, by simp⟩

theorem within_shift (lo hi : Option Rat) (d t s : Rat) (h : s = t + d) :
    Within1 (lo.map (fun r => r - d)) (hi.map (fun r => r - d)) t ↔ Within1 lo hi s := by
  subst h
  cases lo <;> cases hi <;> simp [Within1] <;> grind

theorem act_dropCol (P : MIP m n) (j : Fin n) (v : Rat) (x : Fin n → Rat) (i : Fin m) :
    act (dropCol P j v) x i = act P x i - P.A i j * x j := dot_drop _ _ _

/-- **The check after a removal, spelled out**: it is the check of the point with the REMOVED
VALUE put in, less what is asked of column j itself. -/
theorem drop_check (P : MIP m n) (j : Fin n) (v : Rat) (x : Fin n → Rat) :
    MF (dropCol P j v) x ↔
      (∀ i, Within1 (P.rl i) (P.ru i) (act P x i + P.A i j * (v - x j))) ∧
      (∀ k, k ≠ j → Within1 (P.xl k) (P.xu k) (x k)) ∧ (∀ k, k ≠ j → P.I k → IsInt (x k)) := by
  have hr : ∀ i, Within1 ((dropCol P j v).rl i) ((dropCol P j v).ru i) (act (dropCol P j v) x i) ↔
      Within1 (P.rl i) (P.ru i) (act P x i + P.A i j * (v - x j)) := fun i =>
    within_shift _ _ _ _ _ (by rw [act_dropCol]; grind)
  constructor
  · rintro ⟨h1, h2, h3⟩
    refine ⟨fun i => (hr i).mp (h1 i), fun k hk => ?_, fun k hk hi => h3 k ⟨hk, hi⟩⟩
    have := h2 k; simpa [dropCol, hk] using this
  · rintro ⟨h1, h2, h3⟩
    refine ⟨fun i => (hr i).mpr (h1 i), fun k => ?_, fun k hk => h3 k hk.1 hk.2⟩
    by_cases hk : k = j
    · subst hk; simpa [dropCol] using within_none (x k)
    · simpa [dropCol, hk] using h2 k hk

/-- Nothing reads the entry of a removed column. -/
theorem drop_ignores (P : MIP m n) (j : Fin n) (v w : Rat) (x : Fin n → Rat) :
    MF (dropCol P j v) (setv x j w) ↔ MF (dropCol P j v) x := by
  rw [drop_check, drop_check]
  have e : ∀ i, act P (setv x j w) i + P.A i j * (v - setv x j w j) =
      act P x i + P.A i j * (v - x j) := by
    intro i; unfold act; rw [dot_setv, setv_self]; grind
  constructor
  · rintro ⟨h1, h2, h3⟩
    exact ⟨fun i => e i ▸ h1 i, fun k hk => by have := h2 k hk; rwa [setv_other _ _ _ _ hk] at this,
      fun k hk hi => by have := h3 k hk hi; rwa [setv_other _ _ _ _ hk] at this⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨fun i => (e i).symm ▸ h1 i, fun k hk => by rw [setv_other _ _ _ _ hk]; exact h2 k hk,
      fun k hk hi => by rw [setv_other _ _ _ _ hk]; exact h3 k hk hi⟩

/-- The value of a point after a removal at `v`. -/
theorem drop_obj (P : MIP m n) (j : Fin n) (v : Rat) (x : Fin n → Rat) :
    obj (dropCol P j v) x = obj P x + P.c j * (v - x j) := by
  have : dot (dropCol P j v).c x = dot P.c x - P.c j * x j := dot_drop _ _ _
  unfold obj; rw [this]; show _ + (P.c0 + P.c j * v) = _; grind

/-! # A1. The first class keeps the restricted point -/

/-- Removed at the value the point has: the point passes and its value is the same. -/
theorem A1_removed_at_own_value (P : MIP m n) (j : Fin n) (v : Rat) (x : Fin n → Rat)
    (h : MF P x) (hv : x j = v) : MF (dropCol P j v) x ∧ obj (dropCol P j v) x = obj P x := by
  subst hv
  refine ⟨(drop_check _ _ _ _).mpr ⟨fun i => ?_, fun k _ => h.2.1 k, fun k _ => h.2.2 k⟩, ?_⟩
  · have := h.1 i
    have e : act P x i + P.A i j * (x j - x j) = act P x i := by grind
    rwa [e]
  · rw [drop_obj]; grind

/-- **A1, fixed column.** Equal bounds: every point has the value the column is removed at. -/
theorem A1_fixed_column (P : MIP m n) (j : Fin n) (v : Rat) (hl : P.xl j = some v)
    (hu : P.xu j = some v) : Keeps P (dropCol P j v) ∧ ∀ x, MF P x → x j = v := by
  have hx : ∀ x, MF P x → x j = v := by
    intro x h
    have h1 := (h.2.1 j).1 v hl
    have h2 := (h.2.1 j).2 v hu
    grind
  exact ⟨fun x h => (A1_removed_at_own_value P j v x h (hx x h)).1, hx⟩

/-- **A1, row removed (P2, empty rows).** It keeps the points with NO hypothesis on the row. -/
theorem A1_row_removed (P : MIP m n) (i : Fin m) : Keeps P (dropRow P i) := by
  intro x h
  refine ⟨fun k => ?_, h.2.1, h.2.2⟩
  by_cases hk : k = i
  · subst hk; simpa [dropRow, setSides] using within_none _
  · simpa [dropRow, setSides, hk, act] using h.1 k

/-- … the redundancy is what makes the points the SAME. -/
theorem A1_redundant_row_same (P : MIP m n) (i : Fin m)
    (hr : ∀ x, (∀ j, Within1 (P.xl j) (P.xu j) (x j)) → Within1 (P.rl i) (P.ru i) (act P x i))
    (x : Fin n → Rat) : MF P x ↔ MF (dropRow P i) x := by
  refine ⟨A1_row_removed P i x, fun h => ⟨fun k => ?_, h.2.1, h.2.2⟩⟩
  by_cases hk : k = i
  · subst hk; exact hr x h.2.1
  · have := h.1 k; simpa [dropRow, setSides, hk, act] using this

/-- **A1, implied bound** (singleton rows, M1, integer rounding, probing): any bounds that every
integer-feasible point satisfies. -/
theorem A1_implied_bound (P : MIP m n) (j : Fin n) (lo hi : Option Rat)
    (h : ∀ x, MF P x → Within1 lo hi (x j)) : Keeps P (setBounds P j lo hi) := by
  intro x hx
  refine ⟨hx.1, fun k => ?_, hx.2.2⟩
  by_cases hk : k = j
  · subst hk; simpa [setBounds] using h x hx
  · simpa [setBounds, hk] using hx.2.1 k

/-- The bound a row gives (singleton row: `L = 0`; M1: `L` the least of the other terms). -/
theorem A1_bound_from_row {a t R b L : Rat} (ha : 0 < a) (hrow : a * t + R ≤ b) (hL : L ≤ R) :
    t ≤ (b - L) / a := by
  apply le_of_mul_le_mul_pos ha
  rw [mul_div_self' (by grind)]; grind

/-- **A1, M1.** `ml k` is a lower bound of the term of column k (0 at k = j), `a_ij > 0`. -/
theorem A1_M1_upper (P : MIP m n) (i : Fin m) (j : Fin n) (b : Rat) (ml : Fin n → Rat)
    (ha : 0 < P.A i j) (hb : P.ru i = some b) (hj : ml j = 0)
    (hml : ∀ x, MF P x → ∀ k, k ≠ j → ml k ≤ P.A i k * x k) :
    Keeps P (setBounds P j (P.xl j) (some ((b - sumN n ml) / P.A i j))) := by
  apply A1_implied_bound
  intro x hx
  refine ⟨(hx.2.1 j).1, fun u hu => ?_⟩
  cases hu
  have hrow := (hx.1 i).2 b hb
  have hs := sumN_le n ml (fun k => (if k = j then 0 else P.A i k) * x k) (by
    intro k; split
    · next hk => rw [hk, hj]; grind
    · next hk => exact hml x hx k hk)
  have e : sumN n (fun k => (if k = j then 0 else P.A i k) * x k) = act P x i - P.A i j * x j :=
    dot_drop (P.A i) x j
  rw [e] at hs
  exact A1_bound_from_row ha (R := act P x i - P.A i j * x j) (by grind) hs

/-- An integer value under a bound is under its floor (above a bound: its ceiling). -/
theorem A1_integer_rounding (t : Rat) (ht : IsInt t) (b : Rat) :
    (t ≤ b → t ≤ (b.floor : Rat)) ∧ (b ≤ t → (b.ceil : Rat) ≤ t) := by
  obtain ⟨z, rfl⟩ := ht
  constructor
  · intro h
    have := Rat.le_floor_iff.mpr h
    exact Rat.intCast_le_intCast.mpr this
  · intro h
    have := Rat.ceil_le_iff.mpr h
    exact Rat.intCast_le_intCast.mpr this

/-- **A1, probing.** `b` binary; column j within `T0` when `x_b = 0`, within `T1` when `x_b = 1`:
any bounds that hold both branches are implied; an empty branch fixes `b`. -/
theorem A1_probing (P : MIP m n) (b j : Fin n) (lo hi : Option Rat) (T0 T1 : Rat → Prop)
    (hb : ∀ x, MF P x → x b = 0 ∨ x b = 1)
    (h0 : ∀ x, MF P x → x b = 0 → T0 (x j)) (h1 : ∀ x, MF P x → x b = 1 → T1 (x j))
    (hT0 : ∀ t, T0 t → Within1 lo hi t) (hT1 : ∀ t, T1 t → Within1 lo hi t) :
    Keeps P (setBounds P j lo hi) ∧
    ((∀ x, MF P x → x b ≠ 1) → Keeps P (setBounds P b (some 0) (some 0)) ∧ ∀ x, MF P x → x b = 0) := by
  refine ⟨A1_implied_bound _ _ _ _ fun x hx => ?_, fun hne => ?_⟩
  · rcases hb x hx with h | h
    · exact hT0 _ (h0 x hx h)
    · exact hT1 _ (h1 x hx h)
  · have h2 : ∀ x, MF P x → x b = 0 := fun x hx => (hb x hx).resolve_right (hne x hx)
    refine ⟨A1_implied_bound _ _ _ _ fun x hx => ?_, h2⟩
    rw [h2 x hx]; constructor <;> intro _ h <;> cases h <;> exact Rat.le_refl

/-- **A1, forcing row (P3): the values.** `b k` attains the least term of each column of row i
over the box, and the least activity `Σ a_ik·b_k` is the row's upper side: every feasible point
has `x_k = b_k` on every column of the row. -/
theorem A1_forcing_values (P : MIP m n) (i : Fin m) (b : Fin n → Rat) (r : Rat)
    (hu : P.ru i = some r) (hf : dot (P.A i) b = r)
    (hb : ∀ x, MF P x → ∀ k, P.A i k * b k ≤ P.A i k * x k) :
    ∀ x, MF P x → ∀ k, P.A i k ≠ 0 → x k = b k := by
  intro x hx k hk
  have h1 := (hx.1 i).2 r hu
  have h2 := sumN_term_le n (fun k => P.A i k * x k + (-1) * (P.A i k * b k))
    (fun k => by have := hb x hx k; grind) k
  rw [sumN_add, sumN_mul] at h2
  have h3 : sumN n (fun k => P.A i k * x k) = act P x i := rfl
  have h4 : sumN n (fun k => P.A i k * b k) = r := hf
  rw [h3, h4] at h2
  have h5 := hb x hx k
  have h6 : P.A i k * (x k - b k) = 0 := by grind
  rcases Rat.mul_eq_zero.mp h6 with h | h
  · exact absurd h hk
  · grind

/-- Several columns removed, each at its value. -/
def dropCols (P : MIP m n) (b : Fin n → Rat) : List (Fin n) → MIP m n
  | [] => P
  | j :: L => dropCols (dropCol P j (b j)) b L

/-- **A1, forcing row (P3): the firing.** Row removed, its columns removed at `b`; and the form
that keeps the columns and fixes their bounds (M2). -/
theorem A1_forcing_row (P : MIP m n) (i : Fin m) (b : Fin n → Rat) (L : List (Fin n))
    (hv : ∀ x, MF P x → ∀ k ∈ L, x k = b k) :
    Keeps P (dropCols (dropRow P i) b L) ∧
    (∀ k ∈ L, Keeps P (setBounds P k (some (b k)) (some (b k)))) := by
  constructor
  · intro x hx
    have key : ∀ (L : List (Fin n)) (Q : MIP m n), MF Q x → (∀ k ∈ L, x k = b k) →
        MF (dropCols Q b L) x := by
      intro L
      induction L with
      | nil => intro Q h _; exact h
      | cons j L ih =>
        intro Q h hL
        exact ih _ (A1_removed_at_own_value Q j (b j) x h (hL j (by simp))).1
          (fun k hk => hL k (by simp [hk]))
    exact key L _ (A1_row_removed P i x hx) (hv x hx)
  · intro k hk
    refine A1_implied_bound _ _ _ _ fun x hx => ?_
    rw [hv x hx k hk]; constructor <;> intro _ h <;> cases h <;> exact Rat.le_refl

/-- **A1, duplicate rows (P7).** `a_k = λ·a_i`; `lo, hi` any sides that hold every `t` within the
sides of i with `λ·t` within those of k (the intersection: `DuplicateRowsMerge.merge_pos`,
`merge_neg`); row k removed. -/
theorem A1_duplicate_rows (P : MIP m n) (i k : Fin m) (lam : Rat) (lo hi : Option Rat)
    (hp : ∀ j, P.A k j = lam * P.A i j)
    (hlo : ∀ t, Within1 (P.rl i) (P.ru i) t → Within1 (P.rl k) (P.ru k) (lam * t) →
      Within1 lo hi t) : Keeps P (dropRow (setSides P i lo hi) k) := by
  intro x hx
  apply A1_row_removed
  refine ⟨fun r => ?_, hx.2.1, hx.2.2⟩
  by_cases hr : r = i
  · subst hr
    have h1 := hx.1 k
    have e : act P x k = lam * act P x r := dot_scale _ _ _ _ hp
    rw [e] at h1
    simpa [setSides, act] using hlo _ (hx.1 r) h1
  · simpa [setSides, hr, act] using hx.1 r

theorem isInt_mul {a b : Rat} (ha : IsInt a) (hb : IsInt b) : IsInt (a * b) := by
  obtain ⟨p, rfl⟩ := ha; obtain ⟨q, rfl⟩ := hb
  exact ⟨p * q, by simp [Rat.intCast_mul]⟩

theorem isInt_sum : ∀ (n : Nat) (f : Fin n → Rat), (∀ j, IsInt (f j)) → IsInt (sumN n f) := by
  intro n
  induction n with
  | zero => intro f _; exact ⟨0, by simp [sumN]⟩
  | succ n ih =>
    intro f h
    obtain ⟨p, hp⟩ := ih _ (fun i => h i.castSucc)
    obtain ⟨q, hq⟩ := h (Fin.last n)
    exact ⟨p + q, by simp only [sumN]; rw [← hp, ← hq, Rat.intCast_add]⟩

/-- **A1, integer row rounded (M3).** The entries are whole multiples of `g > 0` (a rational: it
carries the power of ten too), on integer columns only: `ru ← g·⌊ru/g⌋`, `rl ← g·⌈rl/g⌉`. -/
theorem A1_M3 (P : MIP m n) (i : Fin m) (g : Rat) (hg : 0 < g)
    (hA : ∀ k, ∃ w, IsInt w ∧ P.A i k = g * w) (hI : ∀ k, P.A i k ≠ 0 → P.I k) :
    Keeps P (setSides P i ((P.rl i).map (fun r => g * ((r / g).ceil : Rat)))
      ((P.ru i).map (fun r => g * ((r / g).floor : Rat)))) := by
  intro x hx
  have hint : ∃ w, IsInt w ∧ act P x i = g * w := by
    refine ⟨sumN n (fun k => P.A i k * x k / g), isInt_sum _ _ fun k => ?_, ?_⟩
    · obtain ⟨w, hw, e⟩ := hA k
      by_cases h : P.A i k = 0
      · exact ⟨0, by rw [h, Rat.div_def]; simp⟩
      · have e2 : P.A i k * x k / g = w * x k := by
          have h1 := mul_div_self' (a := g) (q := P.A i k * x k) (by grind)
          have h2 : g * (P.A i k * x k / g - w * x k) = 0 := by rw [e] at h1 ⊢; grind
          rcases Rat.mul_eq_zero.mp h2 with h3 | h3 <;> grind
        rw [e2]; exact isInt_mul hw (hx.2.2 k (hI k h))
    · rw [← sumN_mul]
      have e : (fun k => g * (P.A i k * x k / g)) = (fun k => P.A i k * x k) := by
        funext k; exact mul_div_self' (by grind)
      rw [e]; rfl
  obtain ⟨w, hw, e⟩ := hint
  refine ⟨fun r => ?_, hx.2.1, hx.2.2⟩
  by_cases hr : r = i
  · subst hr
    have key : ∀ (a : Option Rat) (b : Option Rat), Within1 a b (act P x r) →
        Within1 (a.map (fun r => g * ((r / g).ceil : Rat)))
          (b.map (fun r => g * ((r / g).floor : Rat))) (act P x r) := by
      intro a b h
      rw [e] at h ⊢
      constructor
      · intro l hl
        cases a with
        | none => cases hl
        | some a =>
          cases hl
          refine mul_le_mul_of_nonneg (by grind) ((A1_integer_rounding w hw (a / g)).2 ?_)
          apply le_of_mul_le_mul_pos hg; rw [mul_div_self' (by grind)]; exact h.1 a rfl
      · intro u hu
        cases b with
        | none => cases hu
        | some b =>
          cases hu
          refine mul_le_mul_of_nonneg (by grind) ((A1_integer_rounding w hw (b / g)).1 ?_)
          apply le_of_mul_le_mul_pos hg; rw [mul_div_self' (by grind)]; exact h.2 b rfl
    simpa [setSides, act] using key _ _ (hx.1 r)
  · simpa [setSides, hr, act] using hx.1 r

/-- **A1, coefficient tightened (M4)**, the arithmetic: `t` binary, coefficient `a`, the other
terms `R ≤ U`, side `b`, `d = b − U`. The row `a·t + R ≤ b` becomes `(a − d)·t + R ≤ b − d`. -/
theorem A1_M4_core {a b U R t : Rat} (ht : t = 0 ∨ t = 1) (hU : R ≤ U) (h : a * t + R ≤ b) :
    (a - (b - U)) * t + R ≤ b - (b - U) := by
  rcases ht with rfl | rfl <;> grind

/-- Row i with the entry of column j changed. -/
def setEntry (P : MIP m n) (i : Fin m) (j : Fin n) (a : Rat) : MIP m n :=
  { P with A := fun r k => if r = i ∧ k = j then a else P.A r k }

theorem act_setEntry (P : MIP m n) (i : Fin m) (j : Fin n) (a : Rat) (x : Fin n → Rat) (r : Fin m) :
    act (setEntry P i j a) x r = if r = i then act P x r + (a - P.A r j) * x j else act P x r := by
  by_cases h : r = i
  · subst h
    simp only [ite_true]
    have h2 : act (setEntry P r j a) x r - a * x j = act P x r - P.A r j * x j := by
      have h3 := dot_drop ((setEntry P r j a).A r) x j
      have h4 := dot_drop (P.A r) x j
      have h5 : (fun k => if k = j then 0 else (setEntry P r j a).A r k) =
          (fun k => if k = j then 0 else P.A r k) := by
        funext k; by_cases hk : k = j <;> simp [setEntry, hk]
      have h6 : (setEntry P r j a).A r j = a := by simp [setEntry]
      rw [h5, h4, h6] at h3
      exact h3.symm
    grind
  · have : (setEntry P i j a).A r = P.A r := by funext k; simp [setEntry, h]
    simp only [act, this, h, ite_false]

/-- **A1, coefficient tightened (M4)**, the firing: a row with an upper side `b` alone, `U` at
least the other terms at every point. -/
theorem A1_M4 (P : MIP m n) (i : Fin m) (j : Fin n) (b U : Rat) (hl : P.rl i = none)
    (hu : P.ru i = some b) (hbin : ∀ x, MF P x → x j = 0 ∨ x j = 1)
    (hU : ∀ x, MF P x → act P x i - P.A i j * x j ≤ U) :
    Keeps P (setSides (setEntry P i j (P.A i j - (b - U))) i none (some (b - (b - U)))) := by
  intro x hx
  refine ⟨fun r => ?_, hx.2.1, hx.2.2⟩
  have e : act (setSides (setEntry P i j (P.A i j - (b - U))) i none (some (b - (b - U)))) x r =
      act (setEntry P i j (P.A i j - (b - U))) x r := rfl
  rw [e, act_setEntry]
  by_cases hr : r = i
  · subst hr
    have h1 := A1_M4_core (hbin x hx) (hU x hx) (a := P.A r j) (b := b)
      (by have := (hx.1 r).2 b hu; grind)
    simp only [setSides, ite_true]
    refine ⟨by simp, fun u hu' => ?_⟩
    cases hu'
    grind
  · simpa [setSides, setEntry, hr] using hx.1 r

/-- Row `i0`, an equation with right side `b` and an entry in column j, used to substitute column
j out of every other row and the cost; row and column removed. The doubleton equation (two
entries in the row) and P6 (column j in no other row) are both this map. -/
def elim (P : MIP m n) (i0 : Fin m) (j : Fin n) (b : Rat) : MIP m n :=
  { A := fun r k => P.A r k - P.A r j / P.A i0 j * P.A i0 k
    c := fun k => P.c k - P.c j / P.A i0 j * P.A i0 k
    c0 := P.c0 + P.c j / P.A i0 j * b
    rl := fun r => if r = i0 then none else (P.rl r).map (fun q => q - P.A r j / P.A i0 j * b)
    ru := fun r => if r = i0 then none else (P.ru r).map (fun q => q - P.A r j / P.A i0 j * b)
    xl := fun k => if k = j then none else P.xl k
    xu := fun k => if k = j then none else P.xu k
    I := fun k => k ≠ j ∧ P.I k }

/-- **A1, an equation used up.** The firing keeps the points and each keeps its value; the
column is gone from the matrix; its value at every feasible point is what the row gives. -/
theorem A1_equation_substituted (P : MIP m n) (i0 : Fin m) (j : Fin n) (b : Rat)
    (ha : P.A i0 j ≠ 0) (hl : P.rl i0 = some b) (hu : P.ru i0 = some b) :
    Keeps P (elim P i0 j b) ∧ (∀ x, MF P x → obj (elim P i0 j b) x = obj P x) ∧
    (∀ r, (elim P i0 j b).A r j = 0) ∧
    (∀ x, MF P x → x j = (b - (act P x i0 - P.A i0 j * x j)) / P.A i0 j) := by
  have hb : ∀ x, MF P x → act P x i0 = b := by
    intro x hx
    have h1 := (hx.1 i0).1 b hl
    have h2 := (hx.1 i0).2 b hu
    grind
  refine ⟨fun x hx => ⟨fun r => ?_, fun k => ?_, fun k hk => hx.2.2 k hk.2⟩, fun x hx => ?_,
    fun r => ?_, fun x hx => ?_⟩
  · have e : act (elim P i0 j b) x r = act P x r - P.A r j / P.A i0 j * act P x i0 :=
      dot_comb _ _ _ _
    by_cases hr : r = i0
    · subst hr; simpa [elim] using within_none _
    · have := (within_shift (P.rl r) (P.ru r) (P.A r j / P.A i0 j * b)
        (act (elim P i0 j b) x r) (act P x r) (by rw [e, hb x hx]; grind)).mpr (hx.1 r)
      simpa [elim, hr] using this
  · by_cases hk : k = j
    · subst hk; simpa [elim] using within_none _
    · simpa [elim, hk] using hx.2.1 k
  · have e : dot (elim P i0 j b).c x = dot P.c x - P.c j / P.A i0 j * act P x i0 :=
      dot_comb _ _ _ _
    unfold obj; rw [e, hb x hx]; show _ + (P.c0 + P.c j / P.A i0 j * b) = _; grind
  · show P.A r j - P.A r j / P.A i0 j * P.A i0 j = 0
    have := mul_div_self' (q := P.A r j) ha
    grind
  · rw [hb x hx]
    have e : b - (b - P.A i0 j * x j) = P.A i0 j * x j := by grind
    have h := mul_div_self' (q := P.A i0 j * x j) ha
    rw [e]
    have h2 : P.A i0 j * (P.A i0 j * x j / P.A i0 j - x j) = 0 := by grind
    rcases Rat.mul_eq_zero.mp h2 with h3 | h3
    · exact absurd h3 ha
    · grind

theorem keeps_trans {P Q R : MIP m n} (h : Keeps P Q) (h' : Keeps Q R) : Keeps P R :=
  fun x hx => h' x (h x hx)

/-- **A1, doubleton equation** `a_j x_j + a_k x_k = b`: x_k's bounds tightened to any `lo, hi`
that x_j's bounds imply through the row (`hk`), then x_j substituted out, the row removed. -/
theorem A1_doubleton (P : MIP m n) (i0 : Fin m) (j k : Fin n) (b : Rat) (lo hi : Option Rat)
    (ha : P.A i0 j ≠ 0) (hl : P.rl i0 = some b) (hu : P.ru i0 = some b) (hjk : j ≠ k)
    (h2 : ∀ l, l ≠ j → l ≠ k → P.A i0 l = 0)
    (hk : ∀ s t, Within1 (P.xl j) (P.xu j) s → P.A i0 j * s + P.A i0 k * t = b →
      Within1 (P.xl k) (P.xu k) t → Within1 lo hi t) :
    Keeps P (elim (setBounds P k lo hi) i0 j b) := by
  refine keeps_trans (A1_implied_bound P k lo hi fun x hx => hk (x j) _ (hx.2.1 j) ?_ (hx.2.1 k))
    (A1_equation_substituted (setBounds P k lo hi) i0 j b ha hl hu).1
  have h3 := (hx.1 i0).1 b hl
  have h4 := (hx.1 i0).2 b hu
  have e : act P x i0 = P.A i0 j * x j + P.A i0 k * x k := by
    unfold act dot
    have e : (fun l => P.A i0 l * x l) = (fun l => (if l = j then P.A i0 j * x j else 0) +
        (if l = k then P.A i0 k * x k else 0)) := by
      funext l
      by_cases h5 : l = j
      · subst h5; simp [hjk]; grind
      · by_cases h6 : l = k
        · subst h6; simp [h5]; grind
        · simp [h5, h6, h2 l h5 h6]; grind
    rw [e, sumN_add, sumN_single, sumN_single]
  grind

/-- The ends for `a_k/a_j > 0`, `a_j > 0`: `x_j ≤ u` gives a lower bound of x_k, `x_j ≥ l` an
upper one. -/
theorem A1_doubleton_ends {aj ak b s t l u : Rat} (hj : 0 < aj) (hk : 0 < ak)
    (h : aj * s + ak * t = b) (hl : l ≤ s) (hu : s ≤ u) :
    (b - aj * u) / ak ≤ t ∧ t ≤ (b - aj * l) / ak := by
  have h1 := mul_le_mul_of_nonneg (show 0 ≤ aj by grind) hl
  have h2 := mul_le_mul_of_nonneg (show 0 ≤ aj by grind) hu
  constructor
  · apply le_of_mul_le_mul_pos hk; rw [mul_div_self' (by grind)]; grind
  · apply le_of_mul_le_mul_pos hk; rw [mul_div_self' (by grind)]; grind

/-! ## Small problems for the examples: one row, one or two columns -/

def one (a c : Rat) (rl ru xl xu : Option Rat) (I : Prop) : MIP 1 1 :=
  ⟨fun _ _ => a, fun _ => c, 0, fun _ => rl, fun _ => ru, fun _ => xl, fun _ => xu, fun _ => I⟩

/-- Row `rl ≤ a·x + b·y ≤ ru`, cost `c·x + d·y`; both columns integer when `I`. -/
def two (a b c d : Rat) (rl ru xl xu yl yu : Option Rat) (I : Prop) : MIP 1 2 :=
  ⟨fun _ k => if k = 0 then a else b, fun k => if k = 0 then c else d, 0, fun _ => rl, fun _ => ru,
   fun k => if k = 0 then xl else yl, fun k => if k = 0 then xu else yu, fun _ => I⟩

def pt (a b : Rat) : Fin 2 → Rat := fun k => if k = 0 then a else b

theorem dot1 (a x : Fin 1 → Rat) : dot a x = a 0 * x 0 := by
  show 0 + a 0 * x 0 = _; grind

theorem dot2 (a x : Fin 2 → Rat) : dot a x = a 0 * x 0 + a 1 * x 1 := by
  show 0 + a 0 * x 0 + a 1 * x 1 = _; grind

theorem MF11 (P : MIP 1 1) (x : Fin 1 → Rat) : MF P x ↔
    Within1 (P.rl 0) (P.ru 0) (P.A 0 0 * x 0) ∧ Within1 (P.xl 0) (P.xu 0) (x 0) ∧
    (P.I 0 → IsInt (x 0)) := by
  simp only [MF, act, dot1, Fin.forall_fin_one]

theorem MF12 (P : MIP 1 2) (x : Fin 2 → Rat) : MF P x ↔
    Within1 (P.rl 0) (P.ru 0) (P.A 0 0 * x 0 + P.A 0 1 * x 1) ∧
    (Within1 (P.xl 0) (P.xu 0) (x 0) ∧ Within1 (P.xl 1) (P.xu 1) (x 1)) ∧
    ((P.I 0 → IsInt (x 0)) ∧ (P.I 1 → IsInt (x 1))) := by
  simp only [MF, act, dot2, Fin.forall_fin_one, Fin.forall_fin_two]

theorem isInt_zero : IsInt 0 := ⟨0, rfl⟩
theorem isInt_one : IsInt 1 := ⟨1, rfl⟩

theorem within_nn (t : Rat) : Within1 none none t ↔ True := by simp [Within1]
theorem within_sn (a t : Rat) : Within1 (some a) none t ↔ a ≤ t := by simp [Within1]
theorem within_ns (b t : Rat) : Within1 none (some b) t ↔ t ≤ b := by simp [Within1]
theorem within_ss (a b t : Rat) : Within1 (some a) (some b) t ↔ a ≤ t ∧ t ≤ b := by simp [Within1]

/-! ## A1: what M3 and M4 lose, and where the first class stops -/

/-- **A1, M3 needs an integer reference.** `x ≤ 1/2`, x integer: the rounded row `x ≤ 0` loses
the point 1/2 of the relaxation. -/
theorem A1_M3_loses_a_fractional_point :
    ∃ P : MIP 1 1, LF P (fun _ => 1/2) ∧ P.I 0 ∧ P.ru 0 = some (1/2) ∧
      Keeps P (setSides P 0 none (some (1 * (((1/2 : Rat) / 1).floor : Rat)))) ∧
      ¬ LF (setSides P 0 none (some (1 * (((1/2 : Rat) / 1).floor : Rat)))) (fun _ => 1/2) := by
  refine ⟨one 1 0 none (some (1/2)) (some 0) (some 1) True, ?_, trivial, rfl, ?_, ?_⟩
  · simp only [LF, act, dot1, Fin.forall_fin_one, one, within_ns, within_ss]
    refine ⟨?_, ?_, ?_⟩ <;> decide +kernel
  · exact A1_M3 (one 1 0 none (some (1/2)) (some 0) (some 1) True) 0 1 (by decide +kernel)
      (fun k => ⟨1, isInt_one, by simp [one]⟩) (fun _ _ => trivial)
  · intro h
    have := (h.1 0).2 _ (by simp [setSides]; rfl)
    revert this
    simp only [act, dot1, setSides, one]
    decide +kernel

/-- **A1, M4 needs an integer reference.** `2x + y ≤ 2`, x binary, y in [0, 1] (`U = 1`,
`d = 1`) becomes `x + y ≤ 1` and loses (1/2, 1). -/
theorem A1_M4_loses_a_fractional_point :
    ∃ (x y : Rat), 0 ≤ x ∧ x ≤ 1 ∧ 0 ≤ y ∧ y ≤ 1 ∧ 2 * x + y ≤ 2 ∧
      ¬ ((2 - (2 - 1)) * x + y ≤ 2 - (2 - 1)) := ⟨1/2, 1, by decide +kernel⟩

/-- **A1, empty column (rule 4, in §13.5's first class).** The restricted point passes whatever
value the column is removed at; its value changes by `c_j·(v − x_j)`. -/
theorem A1_empty_column (P : MIP m n) (j : Fin n) (v : Rat) (h0 : ∀ i, P.A i j = 0) :
    Keeps P (dropCol P j v) ∧
    (∀ x, obj (dropCol P j v) x = obj P x + P.c j * (v - x j)) := by
  refine ⟨fun x hx => (drop_check _ _ _ _).mpr ⟨fun i => ?_, fun k _ => hx.2.1 k, fun k _ => hx.2.2 k⟩,
    drop_obj P j v⟩
  have e : act P x i + P.A i j * (v - x j) = act P x i := by rw [h0 i]; grind
  rw [e]; exact hx.1 i

/-- **A1, "a first-class firing removes a column at the reference's value": FALSE.** One empty
column in [0, 1], cost 1, reference 1: removed at 0, where the reference does not have it. The
firing keeps the points and is right for the optimum; the reference's value falls from 1 to 0.
(It is also the smallest example of a second-class fixing, P4 with no row.) -/
theorem A1_empty_column_other_value :
    ∃ (P : MIP 1 1) (x : Fin 1 → Rat), MF P x ∧ Keeps P (dropCol P 0 0) ∧
      IsOpt P (fun _ => 0) ∧ x 0 = 1 ∧ obj P x = 1 ∧ obj (dropCol P 0 0) x = 0 := by
  have e : ∀ x : Fin 1 → Rat, obj (one 0 1 none none (some 0) (some 1) True) x = x 0 := by
    intro x; simp only [obj, dot1, one]; grind
  refine ⟨one 0 1 none none (some 0) (some 1) True, fun _ => 1, ?_, ?_, ⟨?_, ?_⟩, rfl, ?_, ?_⟩
  · simp only [MF11, one, within_nn, within_ss]
    exact ⟨trivial, by decide +kernel, fun _ => isInt_one⟩
  · exact (A1_empty_column _ 0 0 (fun _ => rfl)).1
  · simp only [MF11, one, within_nn, within_ss]
    exact ⟨trivial, by decide +kernel, fun _ => isInt_zero⟩
  · intro y hy
    rw [e, e]
    simp only [MF11, one, within_nn, within_ss] at hy
    exact hy.2.1.1
  · rw [e]
  · rw [drop_obj, e]; simp only [one]; decide +kernel

/-- **A1, the value is the reference's** whenever every point has it (fixed column, P3, probing,
two bounds that meet): and then, only then, no point is lost by FIXING the column. -/
theorem A1_fixing_keeps_iff (P : MIP m n) (j : Fin n) (v : Rat) :
    Keeps P (setBounds P j (some v) (some v)) ↔ ∀ x, MF P x → x j = v := by
  constructor
  · intro h x hx
    have := (h x hx).2.1 j
    simp only [setBounds, ite_true, within_ss] at this
    grind
  · intro h
    refine A1_implied_bound _ _ _ _ fun x hx => ?_
    rw [h x hx, within_ss]; exact ⟨Rat.le_refl, Rat.le_refl⟩

/-- **The check that sees a wrong fixing**: a feasible point passes the bounds [v, v] exactly when
its entry is v. -/
theorem A1_own_value_check (P : MIP m n) (j : Fin n) (v : Rat) (x : Fin n → Rat) (hx : MF P x) :
    MF (setBounds P j (some v) (some v)) x ↔ x j = v := by
  constructor
  · intro h
    have := h.2.1 j
    simp only [setBounds, ite_true, within_ss] at this
    grind
  · intro h
    refine ⟨hx.1, fun k => ?_, hx.2.2⟩
    by_cases hk : k = j
    · subst hk; simp only [setBounds, ite_true, within_ss]; grind
    · simpa [setBounds, hk] using hx.2.1 k

/-- **The check of the active columns and rows alone does NOT see it** (row DEF-05.3's hook).
Binaries, `x + y ≤ 2`, cost −x, reference (1, 0) of value −1. The "fixed-column rule" removes x
at 0, its wrong bound: the restricted reference passes, though the firing is unsound (every
point left has a value ≥ 0) and x was not fixed at all. -/
theorem A1_wrong_fixing_is_masked :
    ∃ (P : MIP 1 2), MF P (pt 1 0) ∧ MF (dropCol P 0 0) (pt 1 0) ∧ (pt 1 0) 0 ≠ 0 ∧
      obj P (pt 1 0) = -1 ∧ obj (dropCol P 0 0) (pt 1 0) = 0 ∧
      (∀ y, MF (dropCol P 0 0) y → 0 ≤ obj (dropCol P 0 0) y) := by
  have e : ∀ x : Fin 2 → Rat, obj (two 1 1 (-1) 0 none (some 2) (some 0) (some 1) (some 0) (some 1) True) x
      = - x 0 := by
    intro x; simp only [obj, dot2, two]; simp; grind
  refine ⟨two 1 1 (-1) 0 none (some 2) (some 0) (some 1) (some 0) (some 1) True, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [MF12, two, within_ns, within_ss, pt, isInt_zero, isInt_one]; decide +kernel
  · simp [MF12, two, dropCol, within_ns, within_ss, within_nn, pt, isInt_zero]; decide +kernel
  · simp [pt]
  · rw [e]; simp [pt]
  · rw [drop_obj, e]; simp [pt, two]; decide +kernel
  · intro y _
    rw [drop_obj, e]; simp [two]; grind

/-- **A removed row is never seen by the check either**: with a row that is NOT redundant,
`x ≥ 1` over [0, 1], cost x: the reference passes, and the proved "optimum" 0 is BETTER than the
true one, so the end check `z > r + gap` is silent too. -/
theorem A1_wrong_row_removal_is_masked :
    ∃ (P : MIP 1 1), IsOpt P (fun _ => 1) ∧ obj P (fun _ => 1) = 1 ∧ MF (dropRow P 0) (fun _ => 1) ∧
      IsOpt (dropRow P 0) (fun _ => 0) ∧ obj (dropRow P 0) (fun _ => 0) = 0 ∧ ¬ MF P (fun _ => 0) := by
  have e : ∀ x : Fin 1 → Rat, obj (one 1 1 (some 1) none (some 0) (some 1) True) x = x 0 := by
    intro x; simp only [obj, dot1, one]; grind
  have e' : ∀ x : Fin 1 → Rat, obj (dropRow (one 1 1 (some 1) none (some 0) (some 1) True) 0) x = x 0 := e
  refine ⟨one 1 1 (some 1) none (some 0) (some 1) True, ⟨?_, ?_⟩, ?_, ?_, ⟨?_, ?_⟩, ?_, ?_⟩
  · simp only [MF11, one, within_sn, within_ss]
    exact ⟨by decide +kernel, by decide +kernel, fun _ => isInt_one⟩
  · intro y hy; rw [e, e]; simp only [MF11, one, within_sn, within_ss] at hy; grind
  · rw [e]
  · apply A1_row_removed
    simp only [MF11, one, within_sn, within_ss]
    exact ⟨by decide +kernel, by decide +kernel, fun _ => isInt_one⟩
  · simp [MF11, one, dropRow, setSides, within_nn, within_ss, isInt_zero]; decide +kernel
  · intro y hy; rw [e', e']
    simp [MF11, one, dropRow, setSides, within_nn, within_ss] at hy; exact hy.1.1
  · rw [e']
  · simp only [MF11, one, within_sn, within_ss]
    intro h; exact absurd h.1 (by decide +kernel)

/-! # A2. The second class: what is lost, and the point its proof gives

`Moves P P' mv`: the firing's own proof, as a map of points: `mv x` is feasible after and no
worse. For a first-class firing `mv` is the identity. -/

def Moves (P P' : MIP m n) (mv : (Fin n → Rat) → (Fin n → Rat)) : Prop :=
  ∀ x, MF P x → MF P' (mv x) ∧ obj P' (mv x) ≤ obj P x

/-- A firing that `Moves` keeps an optimum: an optimal point of value `obj P x` gives a point of
P' of no worse value, and if P' has only points that P matches (`back`), an optimal one. -/
theorem A2_moves_keeps_an_optimum {P P' : MIP m n} {mv} (h : Moves P P' mv)
    (back : ∀ y, MF P' y → ∃ x, MF P x ∧ obj P x = obj P' y) {x : Fin n → Rat} (hx : IsOpt P x) :
    IsOpt P' (mv x) ∧ obj P' (mv x) = obj P x := by
  obtain ⟨h1, h2⟩ := h x hx.1
  have h3 : ∀ y, MF P' y → obj P x ≤ obj P' y := by
    intro y hy
    obtain ⟨w, hw, e⟩ := back y hy
    rw [← e]; exact hx.2 w hw
  have h4 := h3 _ h1
  exact ⟨⟨h1, fun y hy => by have := h3 y hy; grind⟩, by grind⟩

/-- Every first-class firing of A1 but the empty column is a `Moves` with the identity. -/
theorem A2_first_class_moves {P P' : MIP m n} (h : Keeps P P') (ho : ∀ x, MF P x → obj P' x ≤ obj P x) :
    Moves P P' (fun x => x) := fun x hx => ⟨h x hx, ho x hx⟩

/-- Bounds, sides, a removed row, a changed entry: the value is untouched. -/
theorem A2_value_untouched (P : MIP m n) (x : Fin n → Rat) (i : Fin m) (j : Fin n) (lo hi : Option Rat)
    (a : Rat) : obj (setBounds P j lo hi) x = obj P x ∧ obj (setSides P i lo hi) x = obj P x ∧
      obj (dropRow P i) x = obj P x ∧ obj (setEntry P i j a) x = obj P x := ⟨rfl, rfl, rfl, rfl⟩

/-! ## P4 -/

def NoDownLock (P : MIP m n) (j : Fin n) : Prop :=
  ∀ i, (0 < P.A i j → P.rl i = none) ∧ (P.A i j < 0 → P.ru i = none)
def NoUpLock (P : MIP m n) (j : Fin n) : Prop :=
  ∀ i, (0 < P.A i j → P.ru i = none) ∧ (P.A i j < 0 → P.rl i = none)

theorem row_down {rl ru : Option Rat} {t a d : Rat} (h : Within1 rl ru t) (h1 : 0 < a → rl = none)
    (h2 : a < 0 → ru = none) (hd : d ≤ 0) : Within1 rl ru (t + a * d) := by
  constructor
  · intro l hl
    have h3 := h.1 l hl
    have h4 : ¬ 0 < a := fun hp => by rw [h1 hp] at hl; cases hl
    have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -d by grind)
    grind
  · intro u hu
    have h3 := h.2 u hu
    have h4 : ¬ a < 0 := fun hp => by rw [h2 hp] at hu; cases hu
    have := Rat.mul_nonneg (show 0 ≤ a by grind) (show 0 ≤ -d by grind)
    grind

/-- P4 judged only by what it needs of `v`: no row minds the move of x_j to v. -/
theorem p4_core (P : MIP m n) (j : Fin n) (v : Rat) (hi : P.I j → IsInt v)
    (hb : ∀ x, MF P x → Within1 (P.xl j) (P.xu j) v)
    (hrow : ∀ x, MF P x → ∀ i, Within1 (P.rl i) (P.ru i) (act P x i + P.A i j * (v - x j)))
    (hc : ∀ x, MF P x → P.c j * (v - x j) ≤ 0) :
    -- removed at v: the reference AS IT IS passes, with a value that has not risen
    Moves P (dropCol P j v) (fun x => x) ∧
    -- fixed through its bounds (M2): the MOVED point passes
    Moves P (setBounds P j (some v) (some v)) (fun x => setv x j v) ∧
    -- and the moved point is a point of P itself
    Moves P P (fun x => setv x j v) := by
  have h3 : ∀ x, MF P x → MF P (setv x j v) ∧ obj P (setv x j v) ≤ obj P x := by
    intro x hx
    refine ⟨⟨fun i => ?_, fun k => ?_, fun k hk => ?_⟩, ?_⟩
    · have e : act P (setv x j v) i = act P x i + P.A i j * (v - x j) := dot_setv _ _ _ _
      rw [e]; exact hrow x hx i
    · by_cases h : k = j
      · subst h; rw [setv_self]; exact hb x hx
      · rw [setv_other _ _ _ _ h]; exact hx.2.1 k
    · by_cases h : k = j
      · subst h; rw [setv_self]; exact hi hk
      · rw [setv_other _ _ _ _ h]; exact hx.2.2 k hk
    · unfold obj; rw [dot_setv]; have := hc x hx; grind
  refine ⟨fun x hx => ⟨?_, ?_⟩, fun x hx => ?_, h3⟩
  · exact (drop_check _ _ _ _).mpr ⟨hrow x hx, fun k _ => hx.2.1 k, fun k _ => hx.2.2 k⟩
  · rw [drop_obj]; have := hc x hx; grind
  · obtain ⟨h1, h2⟩ := h3 x hx
    exact ⟨(A1_own_value_check P j v _ h1).mpr (setv_self _ _ _), h2⟩

/-- **A2, P4 at the lower bound** (integer column: at a whole bound). In exact arithmetic and for
an LP: `DominatedColumns.lower_keeps_feasible`, `optimum_with_lower`. -/
theorem A2_P4_lower (P : MIP m n) (j : Fin n) (l : Rat) (hl : NoDownLock P j) (hc : 0 ≤ P.c j)
    (hx : P.xl j = some l) (hi : P.I j → IsInt l) :
    Moves P (dropCol P j l) (fun x => x) ∧
    Moves P (setBounds P j (some l) (some l)) (fun x => setv x j l) ∧
    Moves P P (fun x => setv x j l) := by
  have hle : ∀ x, MF P x → l ≤ x j := fun x h => (h.2.1 j).1 l hx
  refine p4_core P j l hi (fun x h => ⟨fun q hq => ?_, fun u hu => ?_⟩)
    (fun x h i => row_down (h.1 i) (hl i).1 (hl i).2 (by have := hle x h; grind)) (fun x h => ?_)
  · rw [hx] at hq; cases hq; exact Rat.le_refl
  · have := hle x h; have := (h.2.1 j).2 u hu; grind
  · have := Rat.mul_nonneg hc (show 0 ≤ x j - l by have := hle x h; grind); grind

/-- **A2, P4 at the upper bound**, the mirror. -/
theorem A2_P4_upper (P : MIP m n) (j : Fin n) (u : Rat) (hl : NoUpLock P j) (hc : P.c j ≤ 0)
    (hx : P.xu j = some u) (hi : P.I j → IsInt u) :
    Moves P (dropCol P j u) (fun x => x) ∧
    Moves P (setBounds P j (some u) (some u)) (fun x => setv x j u) ∧
    Moves P P (fun x => setv x j u) := by
  have hle : ∀ x, MF P x → x j ≤ u := fun x h => (h.2.1 j).2 u hx
  refine p4_core P j u hi (fun x h => ⟨fun q hq => ?_, fun q hq => ?_⟩) (fun x h i => ?_) (fun x h => ?_)
  · have := hle x h; have := (h.2.1 j).1 q hq; grind
  · rw [hx] at hq; cases hq; exact Rat.le_refl
  · have h1 := row_down (a := -P.A i j) (d := x j - u) (h.1 i)
      (fun hp => (hl i).2 (by grind)) (fun hp => (hl i).1 (by grind)) (by have := hle x h; grind)
    have e : act P x i + -P.A i j * (x j - u) = act P x i + P.A i j * (u - x j) := by grind
    rwa [e] at h1
  · have := Rat.mul_nonneg (show 0 ≤ -P.c j by grind) (show 0 ≤ u - x j by have := hle x h; grind)
    grind

/-- **The way back of a removal at `v`** (`v` within the column's bounds, whole for an integer
column): every point after, with v put in, is a point before of the same value. -/
theorem A2_drop_back (P : MIP m n) (j : Fin n) (v : Rat) (hb : Within1 (P.xl j) (P.xu j) v)
    (hi : P.I j → IsInt v) (y : Fin n → Rat) (hy : MF (dropCol P j v) y) :
    MF P (setv y j v) ∧ obj P (setv y j v) = obj (dropCol P j v) y := by
  obtain ⟨h1, h2, h3⟩ := (drop_check _ _ _ _).mp hy
  refine ⟨⟨fun i => ?_, fun k => ?_, fun k hk => ?_⟩, ?_⟩
  · have e : act P (setv y j v) i = act P y i + P.A i j * (v - y j) := dot_setv _ _ _ _
    rw [e]; exact h1 i
  · by_cases h : k = j
    · subst h; rw [setv_self]; exact hb
    · rw [setv_other _ _ _ _ h]; exact h2 k h
  · by_cases h : k = j
    · subst h; rw [setv_self]; exact hi hk
    · rw [setv_other _ _ _ _ h]; exact h3 k h hk
  · rw [drop_obj]; unfold obj; rw [dot_setv]; grind

/-- **A2, P4 by removal keeps an optimum**, integer columns included: an optimal point of P, as it
is, is optimal after, with the same value. -/
theorem A2_P4_keeps_an_optimum (P : MIP m n) (j : Fin n) (l : Rat) (hl : NoDownLock P j)
    (hc : 0 ≤ P.c j) (hx : P.xl j = some l) (hi : P.I j → IsInt l) {x : Fin n → Rat}
    (h : IsOpt P x) : IsOpt (dropCol P j l) x ∧ obj (dropCol P j l) x = obj P x := by
  have hb : Within1 (P.xl j) (P.xu j) l := by
    refine ⟨fun q hq => ?_, fun u hu => ?_⟩
    · rw [hx] at hq; cases hq; exact Rat.le_refl
    · have h1 := (h.1.2.1 j).1 l hx
      have h2 := (h.1.2.1 j).2 u hu
      grind
  exact A2_moves_keeps_an_optimum (A2_P4_lower P j l hl hc hx hi).1
    (fun y hy => ⟨_, (A2_drop_back P j l hb hi y hy).1, (A2_drop_back P j l hb hi y hy).2⟩) h

/-- The model of the P4 examples: x in {0, 1}, cost x, row `x ≤ 1`. -/
def p4P : MIP 1 1 := one 1 1 none (some 1) (some 0) (some 1) True

theorem p4P_lock : NoDownLock p4P 0 := by
  intro i; exact ⟨fun _ => rfl, fun h => absurd h (by simp only [p4P, one]; decide +kernel)⟩

theorem p4P_point : MF p4P (fun _ => 1) := by
  simp only [p4P, MF11, one, within_ns, within_ss]
  exact ⟨by decide +kernel, by decide +kernel, fun _ => isInt_one⟩

/-- **A2, P4 as a bound change loses the reference** x = 1 (the column is still active and its
bounds are [0, 0]); by removal it does not. -/
theorem A2_P4_as_bounds_loses :
    MF p4P (fun _ => 1) ∧ Moves p4P (setBounds p4P 0 (some 0) (some 0)) (fun x => setv x 0 0) ∧
      ¬ MF (setBounds p4P 0 (some 0) (some 0)) (fun _ => 1) ∧ MF (dropCol p4P 0 0) (fun _ => 1) := by
  have h := A2_P4_lower p4P 0 0 p4P_lock (by simp only [p4P, one]; decide +kernel) rfl (fun _ => isInt_zero)
  refine ⟨p4P_point, h.2.1, ?_, (h.1 _ p4P_point).1⟩
  rw [A1_own_value_check _ _ _ _ p4P_point]
  decide +kernel

/-- **The P4 fault of row DEF-05.4 (fixed at the expensive bound)**: at 1 instead of 0. The
reference 0, moved to 1, is feasible after; only its VALUE, 1 against 0, shows the fault. -/
theorem A2_P4_expensive_bound_seen_by_value_only :
    MF p4P (fun _ => 0) ∧ MF (dropCol p4P 0 1) (fun _ => 0) ∧
      MF (setBounds p4P 0 (some 1) (some 1)) (setv (fun _ => 0) 0 1) ∧
      obj p4P (fun _ => 0) = 0 ∧ obj (dropCol p4P 0 1) (fun _ => 0) = 1 ∧
      obj (setBounds p4P 0 (some 1) (some 1)) (setv (fun _ => 0) 0 1) = 1 := by
  have e : ∀ x : Fin 1 → Rat, obj p4P x = x 0 := by
    intro x; simp only [obj, dot1, p4P, one]; grind
  have h1 : setv (fun _ : Fin 1 => (0 : Rat)) 0 1 = fun _ => 1 := by
    funext k; have : k = 0 := Fin.ext (by have := k.isLt; simp)
    subst this; exact setv_self _ _ _
  refine ⟨?_, ?_, ?_, e _, ?_, ?_⟩
  · simp only [p4P, MF11, one, within_ns, within_ss]
    exact ⟨by decide +kernel, by decide +kernel, fun _ => isInt_zero⟩
  · simp [p4P, MF11, one, dropCol, within_ns, within_nn]; decide +kernel
  · rw [h1]; exact (A1_own_value_check _ _ _ _ p4P_point).mpr rfl
  · rw [drop_obj, e]; simp only [p4P, one]; decide +kernel
  · rw [h1]; exact e _

/-! ## P5 -/

/-- `p − a·q`, infinite when one of them is. -/
def opsub (a : Rat) (p q : Option Rat) : Option Rat :=
  match p, q with
  | some p, some q => some (p - a * q)
  | _, _ => none

/-- P5: column j removed, row i widened by what `a·x_j` can do. -/
def slack (P : MIP m n) (i : Fin m) (j : Fin n) : MIP m n :=
  setSides (dropCol P j 0) i
    (opsub (P.A i j) (P.rl i) (if 0 < P.A i j then P.xu j else P.xl j))
    (opsub (P.A i j) (P.ru i) (if 0 < P.A i j then P.xl j else P.xu j))

/-- **A2, "P5 loses the restricted point": FALSE.** The restriction of every feasible point is
feasible in the widened row, with the same value. That every point after extends to one before:
`SlackColumns.slack_feasible_of_reduced`, `slack_value_good`. -/
theorem A2_P5_keeps (P : MIP m n) (i : Fin m) (j : Fin n) (hc : P.c j = 0)
    (h0 : ∀ r, r ≠ i → P.A r j = 0) : Moves P (slack P i j) (fun x => x) := by
  intro x hx
  have h1 : obj (slack P i j) x = obj (dropCol P j 0) x := rfl
  refine ⟨⟨fun r => ?_, fun k => ?_, fun k hk => hx.2.2 k hk.2⟩, ?_⟩
  · have e : act (slack P i j) x r = act P x r - P.A r j * x j := act_dropCol P j 0 x r
    rw [e]
    by_cases hr : r = i
    · subst hr
      have h2 := hx.1 r
      have h3 := hx.2.1 j
      simp only [slack, setSides, ite_true]
      by_cases hp : 0 < P.A r j
      · simp only [hp, ite_true]
        constructor
        · intro l hl
          cases hrl : P.rl r with
          | none => rw [hrl] at hl; simp [opsub] at hl
          | some p =>
            cases hxu : P.xu j with
            | none => rw [hrl, hxu] at hl; simp [opsub] at hl
            | some q =>
              rw [hrl, hxu] at hl; simp only [opsub, Option.some.injEq] at hl
              have := h2.1 p hrl
              have := mul_le_mul_of_nonneg (show 0 ≤ P.A r j by grind) (h3.2 q hxu)
              grind
        · intro l hl
          cases hrl : P.ru r with
          | none => rw [hrl] at hl; simp [opsub] at hl
          | some p =>
            cases hxu : P.xl j with
            | none => rw [hrl, hxu] at hl; simp [opsub] at hl
            | some q =>
              rw [hrl, hxu] at hl; simp only [opsub, Option.some.injEq] at hl
              have := h2.2 p hrl
              have := mul_le_mul_of_nonneg (show 0 ≤ P.A r j by grind) (h3.1 q hxu)
              grind
      · simp only [hp, ite_false]
        constructor
        · intro l hl
          cases hrl : P.rl r with
          | none => rw [hrl] at hl; simp [opsub] at hl
          | some p =>
            cases hxu : P.xl j with
            | none => rw [hrl, hxu] at hl; simp [opsub] at hl
            | some q =>
              rw [hrl, hxu] at hl; simp only [opsub, Option.some.injEq] at hl
              have := h2.1 p hrl
              have := mul_le_mul_of_nonpos (show P.A r j ≤ 0 by grind) (h3.1 q hxu)
              grind
        · intro l hl
          cases hrl : P.ru r with
          | none => rw [hrl] at hl; simp [opsub] at hl
          | some p =>
            cases hxu : P.xu j with
            | none => rw [hrl, hxu] at hl; simp [opsub] at hl
            | some q =>
              rw [hrl, hxu] at hl; simp only [opsub, Option.some.injEq] at hl
              have := h2.2 p hrl
              have := mul_le_mul_of_nonpos (show P.A r j ≤ 0 by grind) (h3.2 q hxu)
              grind
    · have h2 := (within_shift (P.rl r) (P.ru r) (P.A r j * 0) (act P x r - P.A r j * x j) (act P x r)
        (by rw [h0 r hr]; grind)).mpr (hx.1 r)
      simpa [slack, setSides, dropCol, hr] using h2
  · by_cases hk : k = j
    · subst hk; simpa [slack, setSides, dropCol] using within_none _
    · simpa [slack, setSides, dropCol, hk] using hx.2.1 k
  · rw [h1, drop_obj, hc]; grind

/-- **A2, P5: only with another value in the removed column.** `0 ≤ s ≤ 1` as a row and as
bounds, no other column: 0 and 1 are both feasible and restrict to the same (empty) point; the
postsolve gives one of them back, of the same value. -/
theorem A2_P5_other_value :
    ∃ P : MIP 1 1, MF P (fun _ => 0) ∧ MF P (fun _ => 1) ∧ P.c 0 = 0 ∧
      obj P (fun _ => 0) = obj P (fun _ => 1) := by
  refine ⟨one 1 0 (some 0) (some 1) (some 0) (some 1) False, ?_, ?_, rfl, ?_⟩
  · simp only [MF11, one, within_ss]; exact ⟨by decide +kernel, by decide +kernel, fun h => h.elim⟩
  · simp only [MF11, one, within_ss]; exact ⟨by decide +kernel, by decide +kernel, fun h => h.elim⟩
  · simp only [obj, dot1, one]; decide +kernel

/-! ## P6 -/

/-- **A2, "P6 loses a point": FALSE.** Column j free (or implied free) in the equation i0 alone:
every feasible point passes, with the same value, AND the postsolve gives the removed column the
very value it had. So P6 loses nothing (`FreeColumnSingletons.row_defines_column`). The other
rows' entries and sides do not change. -/
theorem A2_P6_loses_nothing (P : MIP m n) (i0 : Fin m) (j : Fin n) (b : Rat)
    (ha : P.A i0 j ≠ 0) (hl : P.rl i0 = some b) (hu : P.ru i0 = some b)
    (h0 : ∀ r, r ≠ i0 → P.A r j = 0) :
    Moves P (elim P i0 j b) (fun x => x) ∧
    (∀ x, MF P x → obj (elim P i0 j b) x = obj P x) ∧
    (∀ x, MF P x → x j = (b - (act P x i0 - P.A i0 j * x j)) / P.A i0 j) ∧
    (∀ r, r ≠ i0 → ∀ k, (elim P i0 j b).A r k = P.A r k) := by
  obtain ⟨h1, h2, _, h4⟩ := A1_equation_substituted P i0 j b ha hl hu
  refine ⟨fun x hx => ⟨h1 x hx, by rw [h2 x hx]; exact Rat.le_refl⟩, h2, h4, fun r hr k => ?_⟩
  show P.A r k - P.A r j / P.A i0 j * P.A i0 k = P.A r k
  rw [h0 r hr, Rat.div_def]; grind

/-! ## P8 -/

/-- The point of P8: `λ·(x_k − B)` is put into x_j, x_k goes to B. The merge is `B = 0`. -/
def p8pt (x : Fin n → Rat) (j k : Fin n) (lam B : Rat) : Fin n → Rat :=
  setv (setv x j (x j + lam * (x k - B))) k B

theorem p8_act (P : MIP m n) (j k : Fin n) (lam B : Rat) (hjk : j ≠ k)
    (hp : ∀ i, P.A i k = lam * P.A i j) (x : Fin n → Rat) (i : Fin m) :
    act P (p8pt x j k lam B) i = act P x i := by
  unfold act p8pt
  rw [dot_setv, dot_setv, setv_other _ _ _ _ (Ne.symm hjk), hp i]; grind

theorem p8_obj (P : MIP m n) (j k : Fin n) (lam B : Rat) (hjk : j ≠ k) (x : Fin n → Rat) :
    obj P (p8pt x j k lam B) = obj P x + (lam * P.c j - P.c k) * (x k - B) := by
  unfold obj p8pt
  rw [dot_setv, dot_setv, setv_other _ _ _ _ (Ne.symm hjk)]; grind

/-- **A2, P8, the domination** (x_k fixed at B and removed, continuous columns): the moved point
is feasible after, before, and no worse. `hj`: x_j may take the new value; `hc`: k is the dearer
way. The four cases of the rule satisfy both: `DuplicateColumns.fix_aplus_move`,
`fix_aminus_move`, `fix_b_move`, `fix_c_move`. -/
theorem A2_P8_fixed (P : MIP m n) (j k : Fin n) (lam B : Rat) (hjk : j ≠ k)
    (hp : ∀ i, P.A i k = lam * P.A i j) (hI : ¬ P.I j ∧ ¬ P.I k)
    (hB : ∀ x, MF P x → Within1 (P.xl k) (P.xu k) B)
    (hj : ∀ x, MF P x → Within1 (P.xl j) (P.xu j) (x j + lam * (x k - B)))
    (hc : ∀ x, MF P x → (lam * P.c j - P.c k) * (x k - B) ≤ 0) :
    Moves P (dropCol P k B) (fun x => p8pt x j k lam B) ∧
    Moves P P (fun x => p8pt x j k lam B) := by
  have h2 : Moves P P (fun x => p8pt x j k lam B) := by
    intro x hx
    refine ⟨⟨fun i => ?_, fun l => ?_, fun l hl => ?_⟩, ?_⟩
    · rw [p8_act P j k lam B hjk hp]; exact hx.1 i
    · by_cases h1 : l = k
      · subst h1; simp only [p8pt, setv_self]; exact hB x hx
      · by_cases h2 : l = j
        · subst h2; simp only [p8pt, setv_other _ _ _ _ h1, setv_self]; exact hj x hx
        · simp only [p8pt, setv_other _ _ _ _ h1, setv_other _ _ _ _ h2]; exact hx.2.1 l
    · have h1 : l ≠ k := fun h => hI.2 (h ▸ hl)
      have h2 : l ≠ j := fun h => hI.1 (h ▸ hl)
      simp only [p8pt, setv_other _ _ _ _ h1, setv_other _ _ _ _ h2]; exact hx.2.2 l hl
    · rw [p8_obj P j k lam B hjk]; have := hc x hx; grind
  refine ⟨fun x hx => ?_, h2⟩
  obtain ⟨h3, h4⟩ := h2 x hx
  obtain ⟨h5, h6⟩ := A1_removed_at_own_value P k B _ h3 (setv_self _ _ _)
  exact ⟨h5, by dsimp only; rw [h6]; exact h4⟩

/-- **A2, P8, the merge** (`c_k = λ·c_j`, continuous columns): column j takes `z = x_j + λ·x_k`,
with any bounds `lo, hi` that hold every such sum (`DuplicateColumnsMerge.merged_lower_pos` …).
The moved point is feasible after and of the same value. The split back:
`DuplicateColumnsMerge.exact_feasible_iff`. -/
theorem A2_P8_merged (P : MIP m n) (j k : Fin n) (lam : Rat) (lo hi : Option Rat) (hjk : j ≠ k)
    (hp : ∀ i, P.A i k = lam * P.A i j) (hc : P.c k = lam * P.c j) (hI : ¬ P.I j ∧ ¬ P.I k)
    (hz : ∀ x, MF P x → Within1 lo hi (x j + lam * x k)) :
    Moves P (setBounds (dropCol P k 0) j lo hi) (fun x => p8pt x j k lam 0) := by
  intro x hx
  refine ⟨⟨fun i => ?_, fun l => ?_, fun l hl => ?_⟩, ?_⟩
  · have e : act (setBounds (dropCol P k 0) j lo hi) (p8pt x j k lam 0) i = act P x i := by
      have h1 : act (setBounds (dropCol P k 0) j lo hi) (p8pt x j k lam 0) i =
        act (dropCol P k 0) (p8pt x j k lam 0) i := rfl
      rw [h1, act_dropCol, p8_act P j k lam 0 hjk hp]
      simp only [p8pt, setv_self]; grind
    rw [e]
    exact (within_shift (P.rl i) (P.ru i) (P.A i k * 0) (act P x i) (act P x i) (by grind)).mpr (hx.1 i)
  · by_cases h2 : l = j
    · subst h2
      have e : p8pt x l k lam 0 l = x l + lam * x k := by
        simp only [p8pt, setv_other _ _ _ _ hjk, setv_self]; grind
      show Within1 _ _ (p8pt x l k lam 0 l)
      rw [e]; simpa [setBounds] using hz x hx
    · by_cases h1 : l = k
      · subst h1; simpa [setBounds, dropCol, h2] using within_none _
      · simp only [p8pt, setv_other _ _ _ _ h1, setv_other _ _ _ _ h2]
        simpa [setBounds, dropCol, h1, h2] using hx.2.1 l
  · have h1 : l ≠ k := hl.1
    have h2 : l ≠ j := fun h => hI.1 (h ▸ hl.2)
    simp only [p8pt, setv_other _ _ _ _ h1, setv_other _ _ _ _ h2]; exact hx.2.2 l hl.2
  · have h1 : obj (setBounds (dropCol P k 0) j lo hi) (p8pt x j k lam 0) =
      obj (dropCol P k 0) (p8pt x j k lam 0) := rfl
    dsimp only
    rw [h1, drop_obj, p8_obj P j k lam 0 hjk, hc]; simp only [p8pt, setv_self]; grind

/-- **A2, the merge loses the restricted reference**: `x + y ≥ 2` over the unit box, reference
(1, 1). After the merge column x means the sum, in [0, 2], and the row says it is ≥ 2; the
reference's own x = 1 is not. -/
theorem A2_P8_merge_loses :
    ∃ P : MIP 1 2, MF P (pt 1 1) ∧
      ¬ MF (setBounds (dropCol P 1 0) 0 (some 0) (some 2)) (pt 1 1) ∧
      MF (setBounds (dropCol P 1 0) 0 (some 0) (some 2)) (p8pt (pt 1 1) 0 1 1 0) := by
  have h1 : MF (two 1 1 1 1 (some 2) none (some 0) (some 1) (some 0) (some 1) False) (pt 1 1) := by
    simp [MF12, two, within_sn, within_ss, pt]; decide +kernel
  refine ⟨_, h1, ?_, ?_⟩
  · simp [MF12, two, setBounds, dropCol, within_sn, within_ss, within_nn, pt]; decide +kernel
  · refine (A2_P8_merged _ 0 1 1 (some 0) (some 2) (by decide) (fun i => by simp [two])
      (by simp [two]) (by simp [two]) ?_ _ h1).1
    intro x hx
    simp [MF12, two, within_sn, within_ss] at hx
    rw [within_ss]; grind

/-- The model of the domination example (`coverF` of Restarts.lean): `x + y ≥ 1`, x ≥ 0 without
upper bound, y in [0, 1], cost `x + 2y`. y is dearer: fixed at 0. -/
def p8P : MIP 1 2 := two 1 1 1 2 (some 1) none (some 0) none (some 0) (some 1) False

theorem p8P_moves : Moves p8P (dropCol p8P 1 0) (fun x => p8pt x 0 1 1 0) := by
  refine (A2_P8_fixed p8P 0 1 1 0 (by decide) (fun i => by simp [p8P, two]) (by simp [p8P, two])
    ?_ ?_ ?_).1 <;> intro x hx <;> simp [p8P, MF12, two, within_sn, within_ss] at hx ⊢ <;> grind

theorem p8P_point : MF p8P (pt 0 1) := by
  simp [p8P, MF12, two, within_sn, within_ss, pt]; decide +kernel

/-- **A2, the domination loses the restricted reference** (0, 1). -/
theorem A2_P8_fixed_loses : MF p8P (pt 0 1) ∧ ¬ MF (dropCol p8P 1 0) (pt 0 1) := by
  refine ⟨p8P_point, ?_⟩
  simp [p8P, MF12, two, dropCol, within_sn, within_nn, pt]; decide +kernel

/-! # A3. The audit names the right rule, or does it?

A run: `F t` the feasible set before firing t (`F 0` the problem as given). The audit has a point
and checks `F (t+1)` after firing t. -/

section A3
variable {α : Type} {F : Nat → α → Prop} {f : Nat → α → Rat} {x : α}

/-- **A3 (i).** The point is feasible for P, every firing before t was checked and passed, the
check fails after t: firing t does not keep the points. (Checked after EVERY firing.) -/
theorem A3_first_failure_is_unsound (t : Nat) (h0 : F 0 x) (hpass : ∀ s, s < t → F (s + 1) x)
    (hfail : ¬ F (t + 1) x) : ¬ ∀ y, F t y → F (t + 1) y := by
  intro h
  apply hfail
  apply h
  cases t with
  | zero => exact h0
  | succ s => exact hpass s (by omega)

/-- **A3 (i), no false alarm**: if every firing keeps the points, no check fails. -/
theorem A3_sound_run_passes (T : Nat) (h0 : F 0 x) (h : ∀ s, s < T → ∀ y, F s y → F (s + 1) y) :
    ∀ t, t ≤ T → F t x := by
  intro t
  induction t with
  | zero => exact fun _ => h0
  | succ s ih => exact fun hs => h s (by omega) x (ih (by omega))

/-- **A3 (i), checks not after every firing**: a pass after `a`, a failure after `a + d`: ONE of the
firings between is unsound, and nothing says it is the last. -/
theorem A3_batch (a d : Nat) (ha : F a x) (hfail : ¬ F (a + d) x) :
    ∃ s, a ≤ s ∧ s < a + d ∧ ¬ ∀ y, F s y → F (s + 1) y := by
  induction d with
  | zero => exact absurd ha hfail
  | succ d ih =>
    by_cases h : F (a + d) x
    · exact ⟨a + d, by omega, by omega, fun hk => hfail (hk x h)⟩
    · obtain ⟨s, h1, h2, h3⟩ := ih h; exact ⟨s, h1, by omega, h3⟩

/-- **A3 (b), the moving audit, one step.** Every firing t claims `mv t` (the identity for the
first class): the moved point is feasible after and no worse. If the audit point `p` is feasible
before t and the moved one is not feasible after, or has a higher value, the claim of firing t is
false: the name is right, for BOTH classes. -/
theorem A3b_failure_names_the_rule (mv : Nat → α → α) (p : α) (t : Nat) (hp : F t p)
    (hfail : ¬ (F (t + 1) (mv t p) ∧ f (t + 1) (mv t p) ≤ f t p)) :
    ¬ ∀ y, F t y → F (t + 1) (mv t y) ∧ f (t + 1) (mv t y) ≤ f t y := fun h => hfail (h p hp)

/-- The audit point after t firings. -/
def audit (mv : Nat → α → α) (x : α) : Nat → α
  | 0 => x
  | t + 1 => mv t (audit mv x t)

/-- **A3 (b), the whole run**: with every claim true no check fails and the audit point's value
never rises: at the end it is at most the reference's. -/
theorem A3b_run (mv : Nat → α → α) (T : Nat) (h0 : F 0 x)
    (h : ∀ s, s < T → ∀ y, F s y → F (s + 1) (mv s y) ∧ f (s + 1) (mv s y) ≤ f s y) :
    ∀ t, t ≤ T → F t (audit mv x t) ∧ f t (audit mv x t) ≤ f 0 x := by
  intro t
  induction t with
  | zero => exact fun _ => ⟨h0, Rat.le_refl⟩
  | succ s ih =>
    intro hs
    obtain ⟨h1, h2⟩ := ih (by omega)
    obtain ⟨h3, h4⟩ := h s (by omega) _ h1
    exact ⟨h3, by simp only [audit]; grind⟩

/-- **A3 (b), the end check is sharper**: the bound proved on the last problem is held against
the audit point's own value, which is at most r. -/
theorem A3b_end_check (T : Nat) (p : α) (r z e : Rat) (hp : F T p) (hr : f T p ≤ r)
    (hz : ∀ y, F T y → z - e ≤ f T y) : z - e ≤ f T p ∧ z - e ≤ r := by
  have := hz p hp; exact ⟨this, by grind⟩

/-- **A3 (a), the audit that stops.** Every firing of either class is checked; `cls t` = first
class. If the first failure is at a first-class firing, that firing is unsound; if it is at a
second-class one the audit stops and accuses nobody. -/
theorem A3a_names_only_unsound (cls : Nat → Bool) (t : Nat) (h0 : F 0 x)
    (hpass : ∀ s, s < t → F (s + 1) x) (hfail : ¬ F (t + 1) x)
    (hsound : ∀ s, cls s = true → ∀ y, F s y → F (s + 1) y) : cls t = false := by
  cases h : cls t with
  | false => rfl
  | true => exact absurd (hsound t h) (A3_first_failure_is_unsound t h0 hpass hfail)

end A3

/-- **A3 (ii) REFUTED, P4 as a bound change (mode `.boundsOnly`).** x in {0, 1}, row `x ≤ 1`,
cost x, reference 1. Firing 1, P4: x fixed at 0 through its bounds (sound, not checked: second
class). Firing 2, P2: the row, redundant, is freed (sound, keeps every point). The check after 2
fails and names P2. -/
theorem A3_ii_refuted_P4_as_bounds :
    ∃ P Q R : MIP 1 1, MF P (fun _ => 1) ∧ Moves P Q (fun x => setv x 0 0) ∧ R = dropRow Q 0 ∧
      Keeps Q R ∧ (∀ x, MF Q x ↔ MF R x) ∧ ¬ MF R (fun _ => 1) := by
  obtain ⟨h1, h2, h3, _⟩ := A2_P4_as_bounds_loses
  have hr : ∀ x : Fin 1 → Rat, (∀ j, Within1 ((setBounds p4P 0 (some 0) (some 0)).xl j)
      ((setBounds p4P 0 (some 0) (some 0)).xu j) (x j)) →
      Within1 ((setBounds p4P 0 (some 0) (some 0)).rl 0) ((setBounds p4P 0 (some 0) (some 0)).ru 0)
        (act (setBounds p4P 0 (some 0) (some 0)) x 0) := by
    intro x h
    have := h 0
    simp only [setBounds, ite_true, within_ss] at this
    simp only [setBounds, p4P, one, act, dot1, within_ns]
    grind
  refine ⟨p4P, setBounds p4P 0 (some 0) (some 0), _, h1, h2, rfl, A1_row_removed _ _,
    A1_redundant_row_same _ _ hr, fun h => h3 ?_⟩
  exact (A1_redundant_row_same _ _ hr _).mpr h

/-- **A3 (ii) REFUTED in the mode that removes, by P8's domination** (P4, P5 and P6 cannot do it
there: next theorem). `x + y ≥ 1`, cost `x + 2y`, reference (0, 1). Firing 1: y fixed at 0 and
removed. Firing 2: the row, now `x ≥ 1`, becomes a bound of x (singleton row, keeps every
point). The check after 2 fails and names the singleton-row rule. -/
theorem A3_ii_refuted_P8 :
    ∃ P Q R : MIP 1 2, MF P (pt 0 1) ∧ Moves P Q (fun x => p8pt x 0 1 1 0) ∧
      R = setBounds Q 0 (some 1) none ∧ Keeps Q R ∧ ¬ MF R (pt 0 1) := by
  refine ⟨p8P, dropCol p8P 1 0, _, p8P_point, p8P_moves, rfl, ?_, ?_⟩
  · apply A1_implied_bound
    intro x hx
    simp [p8P, MF12, two, dropCol, within_sn, within_nn] at hx
    rw [within_sn]; grind
  · intro h
    have := h.2.1 0
    simp only [setBounds, ite_true, within_sn, pt] at this
    exact absurd this (by decide +kernel)

/-- **A3 (ii), where it is true**: P4 by REMOVAL (either bound), P5 and P6 pass the reference
through as it is (`A2_P4_lower`, `A2_P4_upper`, `A2_P5_keeps`, `A2_P6_loses_nothing`: `mv` is the
identity). A run of the first class and of these three gives no false alarm and no wrong name. -/
theorem A3_ii_true_for_identity_moves (Q : Nat → MIP m n) (x : Fin n → Rat) (T : Nat)
    (h0 : MF (Q 0) x) (h : ∀ s, s < T → Moves (Q s) (Q (s + 1)) (fun x => x)) :
    ∀ t, t ≤ T → MF (Q t) x ∧ obj (Q t) x ≤ obj (Q 0) x := by
  have h1 := A3b_run (F := fun t => MF (Q t)) (f := fun t => obj (Q t)) (fun _ x => x) T h0 h
  have h2 : ∀ t, audit (fun _ (x : Fin n → Rat) => x) x t = x := by
    intro t; induction t with
    | zero => rfl
    | succ s ih => simpa [audit] using ih
  intro t ht
  have := h1 t ht
  rw [h2] at this; exact this

/-- **A3, what tells (a) from (b).** The unit square, cost `x + y`, reference (1, 0) of value 1.
Firing 1, P4: x fixed at 0 (sound). Firing 2, UNSOUND: "a fixed column" y, fixed at 1. (a) stops
at firing 1; the optimum left is 1, not above r = 1: its end check is silent, though the true
optimum 0 is lost. (b) goes on from (0, 0): firing 2 fails its check at once and is named, and
the end check against the audit point's value 0 fires too. -/
theorem A3_a_is_blind_b_is_not :
    ∃ P Q R : MIP 1 2, MF P (pt 1 0) ∧ obj P (pt 1 0) = 1 ∧ Moves P Q (fun x => setv x 0 0) ∧
      ¬ MF Q (pt 1 0) ∧ R = setBounds Q 1 (some 1) (some 1) ∧
      IsOpt R (pt 0 1) ∧ obj R (pt 0 1) = 1 ∧ IsOpt P (pt 0 0) ∧ obj P (pt 0 0) = 0 ∧
      setv (pt 1 0) 0 0 = pt 0 0 ∧ MF Q (pt 0 0) ∧ ¬ MF R (pt 0 0) := by
  have e : ∀ x : Fin 2 → Rat,
      obj (two 1 1 1 1 none none (some 0) (some 1) (some 0) (some 1) True) x = x 0 + x 1 := by
    intro x; simp only [obj, dot2, two]; simp; grind
  have h1 : MF (two 1 1 1 1 none none (some 0) (some 1) (some 0) (some 1) True) (pt 1 0) := by
    simp [MF12, two, within_nn, within_ss, pt, isInt_zero, isInt_one]; decide +kernel
  have h2 := (A2_P4_lower (two 1 1 1 1 none none (some 0) (some 1) (some 0) (some 1) True) 0 0
    (fun i => ⟨fun _ => rfl, fun _ => rfl⟩) (by simp [two]; decide +kernel) (by simp [two])
    (fun _ => isInt_zero)).2.1
  have h3 : setv (pt 1 0) 0 0 = pt 0 0 := by funext k; simp [setv, pt]
  have h4 := (h2 _ h1).1
  dsimp only at h4
  rw [h3] at h4
  refine ⟨_, _, _, h1, ?_, h2, ?_, rfl, ⟨?_, ?_⟩, ?_, ⟨?_, ?_⟩, ?_, h3, h4, ?_⟩
  · rw [e]; simp [pt]; grind
  · rw [A1_own_value_check _ _ _ _ h1]; simp [pt]
  · simp [MF12, two, setBounds, within_nn, within_ss, pt, isInt_zero, isInt_one]
  · intro y hy
    simp [MF12, two, setBounds, within_nn, within_ss] at hy
    have e2 : ∀ x : Fin 2 → Rat, obj (setBounds (setBounds
        (two 1 1 1 1 none none (some 0) (some 1) (some 0) (some 1) True) 0 (some 0) (some 0)) 1
        (some 1) (some 1)) x = x 0 + x 1 := e
    rw [e2, e2]; simp [pt]; grind
  · have e2 : ∀ x : Fin 2 → Rat, obj (setBounds (setBounds
        (two 1 1 1 1 none none (some 0) (some 1) (some 0) (some 1) True) 0 (some 0) (some 0)) 1
        (some 1) (some 1)) x = x 0 + x 1 := e
    rw [e2]; simp [pt]; grind
  · simp [MF12, two, within_nn, within_ss, pt, isInt_zero]; decide +kernel
  · intro y hy
    simp [MF12, two, within_nn, within_ss] at hy
    rw [e, e]; simp [pt]; grind
  · rw [e]; simp [pt]; grind
  · intro h
    have := h.2.1 1
    simp only [setBounds, ite_true, within_ss, pt] at this
    exact absurd this.1 (by decide +kernel)

/-! # A4. The end check -/

section A4
variable {α : Type} {f : α → Rat} {F : α → Prop}

/-- **A4.** `z` proved within `e`: `z − e` is a bound. So `z > r + gap` with `gap ≥ e` says that the
proof, or the presolve, or the reference is wrong. -/
theorem A4_end_check {x : α} {z e gap : Rat} (hx : F x) (hz : ∀ y, F y → z - e ≤ f y)
    (hg : e ≤ gap) : z - e ≤ f x ∧ ¬ f x + gap < z := by
  have := hz x hx; exact ⟨this, by grind⟩

/-- **A4, maximisation.** -/
theorem A4_end_check_max {x : α} {z e gap : Rat} (hx : F x) (hz : ∀ y, F y → f y ≤ z + e)
    (hg : e ≤ gap) : f x ≤ z + e ∧ ¬ z < f x - gap := by
  have := hz x hx; exact ⟨this, by grind⟩

end A4

/-- `BranchAndBound.Gap.slack(for:)`. -/
def slackF (ab rel z : Rat) : Rat := max ab (rel * max 1 (max z (-z)))

/-- **A4, where it stops: a gap smaller than e** fires on a sound run (value 0, z = 1, e = 1). -/
theorem A4_small_gap_false_alarm : ∃ (F : Rat → Prop) (x z e gap : Rat),
    F x ∧ (∀ y, F y → z - e ≤ y) ∧ 0 < gap ∧ gap < e ∧ x + gap < z :=
  ⟨fun y => y = 0, 0, 1, 1, 1/2, rfl, by intro y h; subst h; decide +kernel, by decide +kernel⟩

/-- **A4, the slack has to be taken at z, not at r.** The search closes at `z − slack(z)` (its
cutoff). With the default gap (1e-4 relative, 1e-6 absolute), r = 1 and z = 10000/9999 the run is
sound, `z − slack(z) = r`, and `z > r + slack(r)`: the check with the slack of the REFERENCE
fires. -/
theorem A4_slack_at_the_reference_false_alarm :
    (10000/9999 : Rat) - slackF (1/1000000) (1/10000) (10000/9999) = 1 ∧
    1 + slackF (1/1000000) (1/10000) 1 < 10000/9999 := by decide +kernel

/-- **A4, a search that was stopped** has no bound: its z may be above r with nothing wrong. -/
theorem A4_stopped_search : ∃ (F : Rat → Prop) (x z : Rat), F x ∧ F z ∧ x + 1/2 < z :=
  ⟨fun _ => True, 0, 1, trivial, trivial, by decide +kernel⟩

/-- **A4, a reference feasible only within a tolerance** `s` (row `x ≥ 1`, x = 1 − s, cost x): the
exact optimum 1 is above its value by s. The gap has to cover that too, or r is not a value the
problem has. -/
theorem A4_tolerant_reference (s : Rat) (hs : 0 < s) :
    (∀ y : Rat, 1 ≤ y → 1 - 0 ≤ y) ∧ (1 - s) + s / 2 < 1 := by
  refine ⟨fun y h => by grind, ?_⟩
  have : s / 2 < s := by rw [Rat.div_def]; grind
  grind

/-! # A5. The escape check -/

/-- **A5, exactly when.** A point with `f x ≤ z − g + t` contradicts EVERY proof of `z − e` if and
only if `e + t < g`. -/
theorem A5_contradiction_iff (z e g t : Rat) :
    (∀ (F : Rat → Prop), (∀ y, F y → z - e ≤ y) → ∀ x, F x → x ≤ z - g + t → False) ↔ e + t < g := by
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    exact h (fun y => y = z - e) (fun y hy => by rw [hy]; exact Rat.le_refl) (z - e) rfl (by grind)
  · intro hg F hz x hx hle
    have := hz x hx
    grind

/-- The same for any problem. -/
theorem A5_contradiction {α : Type} {f : α → Rat} {F : α → Prop} {z e g t : Rat} {x : α}
    (hz : ∀ y, F y → z - e ≤ f y) (hx : F x) (hle : f x ≤ z - g + t) : g ≤ e + t := by
  have := hz x hx; grind

/-- **A5, `g = gap.slack(for: z)` is NOT enough** (row DEF-05.5 as worded): the search closes
subtrees at `z − slack(z)` and may leave a point of exactly that value. Values {0.9999, 1}, z = 1,
default gap: the proof is sound to its gap, and the point satisfies the extra row. -/
theorem A5_slack_is_not_enough : ∃ (F : Rat → Prop) (x : Rat),
    F 1 ∧ F x ∧ (∀ y, F y → 1 - slackF (1/1000000) (1/10000) 1 ≤ y) ∧
    x ≤ 1 - slackF (1/1000000) (1/10000) 1 := by
  refine ⟨fun y => y = 1 ∨ y = 9999/10000, 9999/10000, Or.inl rfl, Or.inr rfl, ?_, by decide +kernel⟩
  intro y hy
  rcases hy with rfl | rfl <;> decide +kernel

/-- **A5, a heuristic that admits points within tolerances.** `G` the admitted points; `w` how far
an admitted point's value may lie below the exact problem's bound. The contradiction needs
`g > e + t + w`. -/
theorem A5_admitted_points {α : Type} {f : α → Rat} {F G : α → Prop} {z e g t w : Rat} {x : α}
    (hz : ∀ y, F y → z - e ≤ f y) (hw : ∀ y, G y → ∃ y', F y' ∧ f y' - w ≤ f y)
    (hx : G x) (hle : f x ≤ z - g + t) : g ≤ e + t + w := by
  obtain ⟨y, h1, h2⟩ := hw x hx
  have := hz y h1; grind

/-- **A5, w is not small by itself**: row `x/1000 ≥ 1/1000`, x ≥ 0, cost x, tolerance 1/1000 on
the row: x = 0 is admitted, one whole unit below the true optimum 1. A sound proof is
"contradicted" by any g < 1. -/
theorem A5_small_coefficient_worth :
    (∀ x : Rat, 1/1000 ≤ 1/1000 * x → 1 ≤ x) ∧ (1/1000 : Rat) - 1/1000 ≤ 1/1000 * 0 := by
  refine ⟨fun x h => ?_, by decide +kernel⟩
  grind

/-- **A5, "infeasible"**: any EXACTLY feasible point contradicts it; a point admitted within a
tolerance does not (`x ≥ 1`, `x ≤ 1 − s`: empty, and 1 misses the second by s). -/
theorem A5_infeasible {α : Type} {F : α → Prop} (h : ¬ ∃ y, F y) (x : α) : ¬ F x :=
  fun hx => h ⟨x, hx⟩

theorem A5_infeasible_tolerant (s : Rat) (hs : 0 < s) :
    (¬ ∃ y : Rat, 1 ≤ y ∧ y ≤ 1 - s) ∧ ((1 : Rat) ≤ 1 ∧ 1 ≤ (1 - s) + s) := by
  refine ⟨?_, by grind, by grind⟩
  rintro ⟨y, h1, h2⟩; grind

/-- **A5, the re-solve.** What is assumed: every firing keeps every point (first class), and the
problem after has no point that is not one of P, with the same value (its postsolve is the
identity). Then its optimum is P's. No second-class rule, no audit, no reference is in it. -/
theorem A5_resolve {P Q : MIP m n} (h : Keeps P Q) (hb : Keeps Q P) (ho : ∀ x, obj Q x = obj P x)
    {y : Fin n → Rat} (hy : IsOpt Q y) : IsOpt P y :=
  ⟨hb y hy.1, fun x hx => by rw [← ho, ← ho]; exact hy.2 x (h x hx)⟩

/-- **A5, the re-solve in mode `.boundsOnly` with the default rules is NOT that**: P4 runs there as
a bound change, and with the P4 fault of row DEF-05.6 it loses the optimum again: x fixed at 1,
cost x, the only value left is 1; the optimum is 0. -/
theorem A5_boundsOnly_repeats_the_P4_fault :
    MF p4P (fun _ => 0) ∧ obj p4P (fun _ => 0) = 0 ∧
      ∀ y, MF (setBounds p4P 0 (some 1) (some 1)) y → obj (setBounds p4P 0 (some 1) (some 1)) y = 1 := by
  have h := A2_P4_expensive_bound_seen_by_value_only
  refine ⟨h.1, h.2.2.2.1, fun y hy => ?_⟩
  have h1 := hy.2.1 0
  simp only [setBounds, ite_true, within_ss] at h1
  have e : obj (setBounds p4P 0 (some 1) (some 1)) y = y 0 := by
    simp only [obj, dot1, setBounds, p4P, one]; grind
  rw [e]; grind

/-! # A6. The tolerance of the check -/

/-- **A6, removal.** The column is removed at `v`, the point's entry is within `d` of `v`, the row
of P is missed by at most `s`: the shifted row is missed by at most `s + |a|·d` (`ab ≥ |a|`). -/
theorem A6_removal (P : MIP m n) (j : Fin n) (v s d ab u : Rat) (x : Fin n → Rat) (i : Fin m)
    (hu : act P x i ≤ u + s) (hab : P.A i j ≤ ab ∧ -ab ≤ P.A i j) (h1 : v - x j ≤ d)
    (h2 : -d ≤ v - x j) : act (dropCol P j v) x i ≤ (u - P.A i j * v) + (s + ab * d) := by
  rw [act_dropCol]
  have h3 := Rat.mul_nonneg (show 0 ≤ ab - P.A i j by grind) (show 0 ≤ d + (v - x j) by grind)
  have h4 := Rat.mul_nonneg (show 0 ≤ ab + P.A i j by grind) (show 0 ≤ d - (v - x j) by grind)
  -- (ab − a)(d + δ) + (ab + a)(d − δ) = 2(ab·d − a·δ)
  grind

/-- **A6, no growth**, only when the column leaves at the point's own value. -/
theorem A6_removal_own_value (P : MIP m n) (j : Fin n) (s u : Rat) (x : Fin n → Rat) (i : Fin m)
    (hu : act P x i ≤ u + s) : act (dropCol P j (x j)) x i ≤ (u - P.A i j * x j) + s := by
  rw [act_dropCol]; grind

/-- **A6, "no growth" with bounds held within d: FALSE.** `1000x + y ≤ 1000`, x fixed at 1 by its
bounds, the point x = 1 − d, y = 1000d holds the row exactly; after the removal `y ≤ 0` is missed
by 1000d. -/
theorem A6_removal_grows (d : Rat) (_hd : 0 < d) :
    1000 * (1 - d) + 1000 * d ≤ (1000 : Rat) ∧ 1000 * d - (1000 - 1000 * 1) = 1000 * d := by
  constructor <;> grind

/-- **A6, an implied bound (M1), the bound on the miss.** `a > 0`; the row is missed by at most
`s`; the term of each other column k lies at most `e k` below the term `ml k` the rule read
(`A6_term`: `e k = |a_ik|·d_k`). The implied bound is missed by at most `(s + Σ e_k)/a`. -/
theorem A6_implied_bound (P : MIP m n) (i : Fin m) (j : Fin n) (b s : Rat) (ml e x : Fin n → Rat)
    (ha : 0 < P.A i j) (hrow : act P x i ≤ b + s) (hj : ml j = 0 ∧ e j = 0)
    (hml : ∀ k, k ≠ j → ml k - e k ≤ P.A i k * x k) :
    x j ≤ (b - sumN n ml) / P.A i j + (s + sumN n e) / P.A i j := by
  have hs := sumN_le n (fun k => ml k + (-1) * e k) (fun k => (if k = j then 0 else P.A i k) * x k) (by
    intro k; split
    · next hk => rw [hk, hj.1, hj.2]; grind
    · next hk => have := hml k hk; grind)
  have e1 : sumN n (fun k => (if k = j then 0 else P.A i k) * x k) = act P x i - P.A i j * x j :=
    dot_drop (P.A i) x j
  rw [e1, sumN_add, sumN_mul] at hs
  apply le_of_mul_le_mul_pos ha
  have h1 := mul_div_self' (a := P.A i j) (q := b - sumN n ml) (by grind)
  have h2 := mul_div_self' (a := P.A i j) (q := s + sumN n e) (by grind)
  grind

/-- The miss of one term: a column outside its bound by at most `d`, on the side the least term
reads. -/
theorem A6_term {a t lo hi d : Rat} : (0 ≤ a → lo - d ≤ t → a * lo - a * d ≤ a * t) ∧
    (a ≤ 0 → t ≤ hi + d → a * hi - (-a) * d ≤ a * t) := by
  constructor
  · intro h h1; have := mul_le_mul_of_nonneg h h1; grind
  · intro h h1; have := mul_le_mul_of_nonpos h h1; grind

/-- **A6, "tolerance × terms" is NOT enough**: for every factor K there is a row `a·x ≤ 0` missed
by exactly the tolerance `s` (so the point passes in P) whose implied bound `x ≤ 0` is missed by
more than `K·s`. One column, one term. -/
theorem A6_tolerance_times_terms_refuted (K s : Rat) (hK : 0 < K) (hs : 0 < s) :
    ∃ a x : Rat, 0 < a ∧ a * x = s ∧ x ≤ (0 - 0) / a + s / a ∧ K * s < x := by
  have h1 : (K + 1) ≠ 0 := by grind
  have h2 := Rat.mul_inv_cancel _ h1
  have h3 : 0 < (K + 1)⁻¹ := Rat.inv_pos.mpr (by grind)
  have h4 : (K + 1)⁻¹ * ((K + 1) * s) = s := by grind
  refine ⟨(K + 1)⁻¹, (K + 1) * s, h3, h4, ?_, ?_⟩
  · apply le_of_mul_le_mul_pos h3
    have h5 := mul_div_self' (a := (K + 1)⁻¹) (q := (0 : Rat) - 0) (by grind)
    have h6 := mul_div_self' (a := (K + 1)⁻¹) (q := s) (by grind)
    grind
  · grind

/-- The same in numbers: `1e-6·x ≤ 0` at x = 1 is missed by 1e-6, the usual tolerance; the implied
bound `x ≤ 0` is missed by 1. -/
theorem A6_one_unit : (1/1000000 : Rat) * 1 - 0 = 1/1000000 ∧ (1 : Rat) - 0 / (1/1000000) = 1 := by
  decide +kernel

/-- **A6, it compounds over a chain.** Rows `x/1000 ≤ 0` and `y/1000 − x ≤ 0` at (1/1000, 1): the
first is missed by 1e-6, the second holds. The implied bounds are `x ≤ 0`, missed by 1e-3, then
`y ≤ 0`, missed by 1: 1/a at each step. -/
theorem A6_chain : (1/1000 : Rat) * (1/1000) = 1/1000000 ∧ (1/1000 : Rat) * 1 - 1/1000 ≤ 0 ∧
    (∀ x : Rat, 1/1000 * x ≤ 0 → x ≤ 0) ∧ (∀ x y : Rat, x ≤ 0 → 1/1000 * y - x ≤ 0 → y ≤ 0) := by
  refine ⟨by decide +kernel, by decide +kernel, fun x h => by grind, fun x y h1 h2 => by grind⟩

/-- **A6, an integer column's rounded bound jumps by one**: `x ≤ 1 − s` (0 < s ≤ 1), x = 1 misses
the row by s, and the rounded bound is 0, missed by 1, with the coefficient 1. (Hence the snap of
§7.3; the same for the side M3 rounds.) -/
theorem A6_integer_jump (s : Rat) (h0 : 0 < s) (h1 : s ≤ 1) :
    (1 : Rat) - (1 - s) = s ∧ ((1 - s).floor : Rat) = 0 := by
  refine ⟨by grind, ?_⟩
  have h2 : (1 - s).floor = 0 := by
    have h3 : (0 : Int) ≤ (1 - s).floor := Rat.le_floor_iff.mpr (by simp; grind)
    have h4 : (1 - s).floor < 1 := Rat.floor_lt_iff.mpr (by simp; grind)
    omega
  rw [h2]; rfl

end PresolveAudit

#print axioms PresolveAudit.drop_check
#print axioms PresolveAudit.drop_ignores
#print axioms PresolveAudit.drop_obj
#print axioms PresolveAudit.A1_removed_at_own_value
#print axioms PresolveAudit.A1_fixed_column
#print axioms PresolveAudit.A1_row_removed
#print axioms PresolveAudit.A1_redundant_row_same
#print axioms PresolveAudit.A1_implied_bound
#print axioms PresolveAudit.A1_bound_from_row
#print axioms PresolveAudit.A1_M1_upper
#print axioms PresolveAudit.A1_integer_rounding
#print axioms PresolveAudit.A1_probing
#print axioms PresolveAudit.A1_forcing_values
#print axioms PresolveAudit.A1_forcing_row
#print axioms PresolveAudit.A1_duplicate_rows
#print axioms PresolveAudit.A1_M3
#print axioms PresolveAudit.A1_M4_core
#print axioms PresolveAudit.A1_M4
#print axioms PresolveAudit.A1_equation_substituted
#print axioms PresolveAudit.A1_doubleton
#print axioms PresolveAudit.A1_doubleton_ends
#print axioms PresolveAudit.A1_M3_loses_a_fractional_point
#print axioms PresolveAudit.A1_M4_loses_a_fractional_point
#print axioms PresolveAudit.A1_empty_column
#print axioms PresolveAudit.A1_empty_column_other_value
#print axioms PresolveAudit.A1_fixing_keeps_iff
#print axioms PresolveAudit.A1_own_value_check
#print axioms PresolveAudit.A1_wrong_fixing_is_masked
#print axioms PresolveAudit.A1_wrong_row_removal_is_masked
#print axioms PresolveAudit.A2_moves_keeps_an_optimum
#print axioms PresolveAudit.A2_first_class_moves
#print axioms PresolveAudit.A2_value_untouched
#print axioms PresolveAudit.p4_core
#print axioms PresolveAudit.A2_P4_lower
#print axioms PresolveAudit.A2_P4_upper
#print axioms PresolveAudit.A2_drop_back
#print axioms PresolveAudit.A2_P4_keeps_an_optimum
#print axioms PresolveAudit.A2_P4_as_bounds_loses
#print axioms PresolveAudit.A2_P4_expensive_bound_seen_by_value_only
#print axioms PresolveAudit.A2_P5_keeps
#print axioms PresolveAudit.A2_P5_other_value
#print axioms PresolveAudit.A2_P6_loses_nothing
#print axioms PresolveAudit.A2_P8_fixed
#print axioms PresolveAudit.A2_P8_merged
#print axioms PresolveAudit.A2_P8_merge_loses
#print axioms PresolveAudit.A2_P8_fixed_loses
#print axioms PresolveAudit.A3_first_failure_is_unsound
#print axioms PresolveAudit.A3_sound_run_passes
#print axioms PresolveAudit.A3_batch
#print axioms PresolveAudit.A3b_failure_names_the_rule
#print axioms PresolveAudit.A3b_run
#print axioms PresolveAudit.A3b_end_check
#print axioms PresolveAudit.A3a_names_only_unsound
#print axioms PresolveAudit.A3_ii_refuted_P4_as_bounds
#print axioms PresolveAudit.A3_ii_refuted_P8
#print axioms PresolveAudit.A3_ii_true_for_identity_moves
#print axioms PresolveAudit.A3_a_is_blind_b_is_not
#print axioms PresolveAudit.A4_end_check
#print axioms PresolveAudit.A4_end_check_max
#print axioms PresolveAudit.A4_small_gap_false_alarm
#print axioms PresolveAudit.A4_slack_at_the_reference_false_alarm
#print axioms PresolveAudit.A4_stopped_search
#print axioms PresolveAudit.A4_tolerant_reference
#print axioms PresolveAudit.A5_contradiction_iff
#print axioms PresolveAudit.A5_contradiction
#print axioms PresolveAudit.A5_slack_is_not_enough
#print axioms PresolveAudit.A5_admitted_points
#print axioms PresolveAudit.A5_small_coefficient_worth
#print axioms PresolveAudit.A5_infeasible
#print axioms PresolveAudit.A5_infeasible_tolerant
#print axioms PresolveAudit.A5_resolve
#print axioms PresolveAudit.A5_boundsOnly_repeats_the_P4_fault
#print axioms PresolveAudit.A6_removal
#print axioms PresolveAudit.A6_removal_own_value
#print axioms PresolveAudit.A6_removal_grows
#print axioms PresolveAudit.A6_implied_bound
#print axioms PresolveAudit.A6_term
#print axioms PresolveAudit.A6_tolerance_times_terms_refuted
#print axioms PresolveAudit.A6_one_unit
#print axioms PresolveAudit.A6_chain
#print axioms PresolveAudit.A6_integer_jump
