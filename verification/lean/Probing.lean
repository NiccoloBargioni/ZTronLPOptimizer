/-
  Probing.lean — exact-arithmetic mathematics behind group PRB-01 of SPECIFICATION-v0.2.md
  (§7.9, probing on binary columns, after Savelsbergh 1994).

  Over `Rat`; no floating point.  Core Lean only (no Mathlib, nothing imported).  Standalone:
  the preamble (`sumN`, `dot`, `LP`, `Within1`, `act`, `obj`, `InBox`, `Feasible`, `setv`,
  `IntegralOn`, `MFeasible`, `MOptimal`, `withCols`, `updOpt`, `setUpper`, `setLower`,
  `MUnbounded`, `KeepsOpt`, `KeepsFeas`, …) is copied unchanged from
  verification/lean/BoundRulesAsBounds.lean, so the files say the same thing.

  A probe is modelled by what it guarantees, not by how the propagator works (that the
  propagator's bounds have these guarantees is the subject of BoundTightening.lean and
  FixPropagateCovering.lean):
    "the probe at v is infeasible"        `∀ y, ¬ MFeasible (fixCol P x v) I y`
    "the probe at v leaves z below u"     `∀ y, MFeasible (fixCol P x v) I y → y z ≤ u`
    "the probe at v leaves z above l"     `∀ y, MFeasible (fixCol P x v) I y → l ≤ y z`

  Map: statement → theorem names.
  H1 `split_point`, `split_back`.
  H2 `both_probes_infeasible`.
  H3 `one_probe_infeasible_at_one`, `one_probe_infeasible_at_zero` (+ `_opt`, `_unb`, `_keeps`).
  H4 refuted as worded (no condition on the bound in place): `hull_loosening_counterexample`;
     proved with the condition: `hull_upper_valid`, `hull_lower_valid`, `hull_upper_same`,
     `hull_lower_same` (+ `_keeps`); degenerate case `hull_repeating_bound_not_tighter_upper`,
     `hull_repeating_bound_not_tighter_lower`.
  H5 `edge_one_zero` (a), `edge_one_one` (b), `edge_zero_zero` (c), `edge_zero_one` (d);
     the examples of PRB-01.5 `example_pack_edge`, `example_imply_edge`, `example_cover_edge`.
  H6 `same_trans`, `edge_of_same`, `chain_same`, `chain_edge`, `chain_keeps`.
  H7 (a) `relaxation_point_lost`; (b) `continuous_column_counterexample`;
     (c) `wide_integer_column_counterexample`; (d) `eps_row_no_exact_point`,
     `eps_bound_cost`, `witness_eps_point_within_tolerance`, `witness_eps_cost_beyond_tolerance`.
-/

namespace Probing

/-! ## Sums (copied from DualPhaseOne.lean) -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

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

def IntegralOn (I : Fin n → Prop) (x : Fin n → Rat) : Prop := ∀ k, I k → ∃ z : Int, x k = z

def MFeasible (P : LP m n) (I : Fin n → Prop) (x : Fin n → Rat) : Prop :=
  Feasible P x ∧ IntegralOn I x

def MOptimal (P : LP m n) (I : Fin n → Prop) (x : Fin n → Rat) : Prop :=
  MFeasible P I x ∧ ∀ z, MFeasible P I z → obj P x ≤ obj P z

/-- P with its column bounds replaced. -/
def withCols (P : LP m n) (xl' xu' : Fin n → Option Rat) : LP m n :=
  { P with xl := xl', xu := xu' }

/-- `f` with entry `k` replaced by `v`. -/
def updOpt {k : Nat} (f : Fin k → Option Rat) (i : Fin k) (v : Option Rat) : Fin k → Option Rat :=
  fun t => if t = i then v else f t

/-- Column j's upper bound set to `v`. -/
def setUpper (P : LP m n) (j : Fin n) (v : Rat) : LP m n :=
  withCols P P.xl (updOpt P.xu j (some v))

/-- Column j's lower bound set to `v`. -/
def setLower (P : LP m n) (j : Fin n) (v : Rat) : LP m n :=
  withCols P (updOpt P.xl j (some v)) P.xu

/-- Mixed-integer unbounded: every `B` is beaten by a mixed-integer feasible point. -/
def MUnbounded (P : LP m n) (I : Fin n → Prop) : Prop :=
  ∀ B : Rat, ∃ z, MFeasible P I z ∧ obj P z < B

/-- "Q keeps the optimum of P". -/
def KeepsOpt (I : Fin n → Prop) (P Q : LP m n) : Prop :=
  (∀ x, MOptimal Q I x → MOptimal P I x) ∧ ((∃ x, MOptimal P I x) ↔ (∃ x, MOptimal Q I x))

/-- "Q keeps the feasibility of P". -/
def KeepsFeas (I : Fin n → Prop) (P Q : LP m n) : Prop :=
  (∃ x, MFeasible P I x) ↔ (∃ x, MFeasible Q I x)

theorem obj_eq_of_c_eq (P Q : LP m n) (hc : Q.c = P.c) (x : Fin n → Rat) :
    obj Q x = obj P x := by
  unfold obj; rw [hc]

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

theorem fin2_cases (k : Fin 2) : k = 0 ∨ k = 1 := by
  rcases k with ⟨v, hv⟩
  by_cases h : v = 0
  · subst h; exact Or.inl rfl
  · exact Or.inr (Fin.ext (by simp; omega))

theorem fin1_eq (k : Fin 1) : k = 0 := Fin.ext (by have := k.isLt; simp)

/-! ## New definitions -/

/-- P with column x fixed at v: both bounds `some v`. -/
def fixCol (P : LP m n) (x : Fin n) (v : Rat) : LP m n :=
  withCols P (updOpt P.xl x (some v)) (updOpt P.xu x (some v))

/-- x is a binary column: integer, bounds 0 and 1. -/
def Binary (P : LP m n) (I : Fin n → Prop) (x : Fin n) : Prop :=
  I x ∧ P.xl x = some 0 ∧ P.xu x = some 1

/-- Two problems with the same mixed-integer feasible points. -/
def SameMF (I : Fin n → Prop) (P Q : LP m n) : Prop := ∀ y, MFeasible P I y ↔ MFeasible Q I y

/-- A literal: a column and a flag, true for the complement. -/
abbrev Lit (n : Nat) := Fin n × Bool

def lval (y : Fin n → Rat) : Lit n → Rat
  | (c, false) => y c
  | (c, true) => 1 - y c

/-- The edge (a, b) is valid: no mixed-integer feasible point has both literals at more than 1. -/
def EdgeValid (P : LP m n) (I : Fin n → Prop) (a b : Lit n) : Prop :=
  ∀ y, MFeasible P I y → lval y a + lval y b ≤ 1

/-- The larger and the smaller of two numbers (no `max` instance is assumed). -/
def hmax (a b : Rat) : Rat := if a ≤ b then b else a
def hmin (a b : Rat) : Rat := if a ≤ b then a else b

theorem le_hmax_left (a b : Rat) : a ≤ hmax a b := by unfold hmax; split <;> grind
theorem le_hmax_right (a b : Rat) : b ≤ hmax a b := by unfold hmax; split <;> grind
theorem hmin_le_left (a b : Rat) : hmin a b ≤ a := by unfold hmin; split <;> grind
theorem hmin_le_right (a b : Rat) : hmin a b ≤ b := by unfold hmin; split <;> grind

/-! ## Facts about `fixCol` -/

theorem fixCol_act (P : LP m n) (x : Fin n) (v : Rat) (y : Fin n → Rat) (i : Fin m) :
    act (fixCol P x v) y i = act P y i := rfl

theorem fixCol_c (P : LP m n) (x : Fin n) (v : Rat) : (fixCol P x v).c = P.c := rfl

/-- A point of the fixed problem has the column at v and every other column in P's box. -/
theorem fixCol_feasible_iff (P : LP m n) (x : Fin n) (v : Rat) (y : Fin n → Rat) :
    Feasible (fixCol P x v) y ↔
      (∀ i, Within1 (P.rl i) (P.ru i) (act P y i)) ∧
      (∀ j, j ≠ x → Within1 (P.xl j) (P.xu j) (y j)) ∧ y x = v := by
  constructor
  · rintro ⟨hr, hb⟩
    refine ⟨hr, fun j hj => ?_, ?_⟩
    · have := hb j
      simp only [fixCol, withCols, updOpt, hj, ite_false] at this
      exact this
    · have := hb x
      simp only [fixCol, withCols, updOpt, ite_true] at this
      have h1 := this.1 v rfl
      have h2 := this.2 v rfl
      grind
  · rintro ⟨hr, hb, hx⟩
    refine ⟨hr, fun j => ?_⟩
    by_cases hj : j = x
    · subst hj
      simp only [fixCol, withCols, updOpt, ite_true]
      exact ⟨fun l hl => by cases hl; grind, fun u hu => by cases hu; grind⟩
    · simp only [fixCol, withCols, updOpt, hj, ite_false]
      exact hb j hj

/-- An integer valued between 0 and 1 is 0 or 1. -/
theorem int_zero_or_one (z : Int) (h0 : (0 : Rat) ≤ (z : Rat)) (h1 : (z : Rat) ≤ 1) :
    (z : Rat) = 0 ∨ (z : Rat) = 1 := by
  have a : (0 : Int) ≤ z := Rat.intCast_le_intCast.mp (by simpa using h0)
  have b : z ≤ 1 := Rat.intCast_le_intCast.mp (by simpa using h1)
  have : z = 0 ∨ z = 1 := by omega
  rcases this with rfl | rfl
  · left; simp
  · right; simp

/-! ## H1. The split -/

/-- A mixed-integer point of P has x at 0 or 1, and is a point of the probe at its own value. -/
theorem split_point (P : LP m n) (I : Fin n → Prop) (x : Fin n) (y : Fin n → Rat)
    (hx : Binary P I x) (hy : MFeasible P I y) :
    (y x = 0 ∨ y x = 1) ∧ MFeasible (fixCol P x (y x)) I y := by
  obtain ⟨hI, hl, hu⟩ := hx
  obtain ⟨⟨hr, hb⟩, hint⟩ := hy
  refine ⟨?_, ?_, hint⟩
  · obtain ⟨z, hz⟩ := hint x hI
    have h0 := (hb x).1 0 hl
    have h1 := (hb x).2 1 hu
    rw [hz] at h0 h1 ⊢
    exact int_zero_or_one z h0 h1
  · exact (fixCol_feasible_iff P x (y x) y).mpr ⟨hr, fun j _ => hb j, rfl⟩

/-- Conversely, a mixed-integer point of a probe at 0 or 1 is a point of P with x at v. -/
theorem split_back (P : LP m n) (I : Fin n → Prop) (x : Fin n) (v : Rat) (y : Fin n → Rat)
    (hx : Binary P I x) (hv : v = 0 ∨ v = 1) (hy : MFeasible (fixCol P x v) I y) :
    MFeasible P I y ∧ y x = v := by
  obtain ⟨_, hl, hu⟩ := hx
  obtain ⟨hf, hint⟩ := hy
  obtain ⟨hr, hb, hyx⟩ := (fixCol_feasible_iff P x v y).mp hf
  refine ⟨⟨⟨hr, fun j => ?_⟩, hint⟩, hyx⟩
  by_cases hj : j = x
  · subst hj
    rw [hl, hu, hyx]
    exact ⟨fun l h => by cases h; grind, fun u h => by cases h; grind⟩
  · exact hb j hj

/-! ## H2. Both probes infeasible -/

theorem both_probes_infeasible (P : LP m n) (I : Fin n → Prop) (x : Fin n) (hx : Binary P I x)
    (h0 : ∀ y, ¬ MFeasible (fixCol P x 0) I y) (h1 : ∀ y, ¬ MFeasible (fixCol P x 1) I y) :
    ∀ y, ¬ MFeasible P I y := by
  intro y hy
  obtain ⟨hv, hp⟩ := split_point P I x y hx hy
  rcases hv with e | e
  · rw [e] at hp; exact h0 y hp
  · rw [e] at hp; exact h1 y hp

/-! ## H3. One probe infeasible -/

/-- Same mixed-integer points give the same optima, the same unboundedness, and keep both. -/
theorem same_consequences (I : Fin n → Prop) (P Q : LP m n) (hc : Q.c = P.c)
    (h : SameMF I P Q) :
    (∀ y, MOptimal P I y ↔ MOptimal Q I y) ∧ (MUnbounded P I ↔ MUnbounded Q I) ∧
      KeepsOpt I P Q ∧ KeepsFeas I P Q := by
  have hopt := moptimal_iff_of_mfeasible_iff P Q I hc h
  refine ⟨hopt, ⟨fun hu B => ?_, fun hu B => ?_⟩, ⟨fun y hy => (hopt y).mpr hy,
    ⟨fun ⟨y, hy⟩ => ⟨y, (hopt y).mp hy⟩, fun ⟨y, hy⟩ => ⟨y, (hopt y).mpr hy⟩⟩⟩,
    ⟨fun ⟨y, hy⟩ => ⟨y, (h y).mp hy⟩, fun ⟨y, hy⟩ => ⟨y, (h y).mpr hy⟩⟩⟩
  · obtain ⟨z, hz, hb⟩ := hu B
    exact ⟨z, (h z).mp hz, by rw [obj_eq_of_c_eq P Q hc]; exact hb⟩
  · obtain ⟨z, hz, hb⟩ := hu B
    exact ⟨z, (h z).mpr hz, by rw [← obj_eq_of_c_eq P Q hc]; exact hb⟩

/-- The probe at 1 infeasible: P and P with x fixed at 0 have the same points.  Nothing is
    asked of the probe at 0. -/
theorem one_probe_infeasible_at_one (P : LP m n) (I : Fin n → Prop) (x : Fin n)
    (hx : Binary P I x) (h1 : ∀ y, ¬ MFeasible (fixCol P x 1) I y) :
    SameMF I P (fixCol P x 0) := by
  intro y
  constructor
  · intro hy
    obtain ⟨hv, hp⟩ := split_point P I x y hx hy
    rcases hv with e | e
    · rw [e] at hp; exact hp
    · rw [e] at hp; exact absurd hp (h1 y)
  · intro hy
    exact (split_back P I x 0 y hx (Or.inl rfl) hy).1

/-- The mirror: the probe at 0 infeasible fixes x at 1. -/
theorem one_probe_infeasible_at_zero (P : LP m n) (I : Fin n → Prop) (x : Fin n)
    (hx : Binary P I x) (h0 : ∀ y, ¬ MFeasible (fixCol P x 0) I y) :
    SameMF I P (fixCol P x 1) := by
  intro y
  constructor
  · intro hy
    obtain ⟨hv, hp⟩ := split_point P I x y hx hy
    rcases hv with e | e
    · rw [e] at hp; exact absurd hp (h0 y)
    · rw [e] at hp; exact hp
  · intro hy
    exact (split_back P I x 1 y hx (Or.inr rfl) hy).1

theorem one_probe_infeasible_at_one_keeps (P : LP m n) (I : Fin n → Prop) (x : Fin n)
    (hx : Binary P I x) (h1 : ∀ y, ¬ MFeasible (fixCol P x 1) I y) :
    (∀ y, MOptimal P I y ↔ MOptimal (fixCol P x 0) I y) ∧
      (MUnbounded P I ↔ MUnbounded (fixCol P x 0) I) ∧
      KeepsOpt I P (fixCol P x 0) ∧ KeepsFeas I P (fixCol P x 0) :=
  same_consequences I P _ rfl (one_probe_infeasible_at_one P I x hx h1)

theorem one_probe_infeasible_at_zero_keeps (P : LP m n) (I : Fin n → Prop) (x : Fin n)
    (hx : Binary P I x) (h0 : ∀ y, ¬ MFeasible (fixCol P x 0) I y) :
    (∀ y, MOptimal P I y ↔ MOptimal (fixCol P x 1) I y) ∧
      (MUnbounded P I ↔ MUnbounded (fixCol P x 1) I) ∧
      KeepsOpt I P (fixCol P x 1) ∧ KeepsFeas I P (fixCol P x 1) :=
  same_consequences I P _ rfl (one_probe_infeasible_at_zero P I x hx h0)

/-! ## H4. The hull -/

/-- "The probe at v leaves column z at most u" (the upper side of the probe's bounds). -/
def LeavesBelow (P : LP m n) (I : Fin n → Prop) (x : Fin n) (v : Rat) (z : Fin n) (u : Rat) :
    Prop := ∀ y, MFeasible (fixCol P x v) I y → y z ≤ u

/-- "The probe at v leaves column z at least l" (the lower side). -/
def LeavesAbove (P : LP m n) (I : Fin n → Prop) (x : Fin n) (v : Rat) (z : Fin n) (l : Rat) :
    Prop := ∀ y, MFeasible (fixCol P x v) I y → l ≤ y z

theorem hull_upper_valid (P : LP m n) (I : Fin n → Prop) (x z : Fin n) (u0 u1 : Rat)
    (hx : Binary P I x) (h0 : LeavesBelow P I x 0 z u0) (h1 : LeavesBelow P I x 1 z u1) :
    ∀ y, MFeasible P I y → y z ≤ hmax u0 u1 := by
  intro y hy
  obtain ⟨hv, hp⟩ := split_point P I x y hx hy
  rcases hv with e | e
  · rw [e] at hp; have := h0 y hp; have := le_hmax_left u0 u1; grind
  · rw [e] at hp; have := h1 y hp; have := le_hmax_right u0 u1; grind

theorem hull_lower_valid (P : LP m n) (I : Fin n → Prop) (x z : Fin n) (l0 l1 : Rat)
    (hx : Binary P I x) (h0 : LeavesAbove P I x 0 z l0) (h1 : LeavesAbove P I x 1 z l1) :
    ∀ y, MFeasible P I y → hmin l0 l1 ≤ y z := by
  intro y hy
  obtain ⟨hv, hp⟩ := split_point P I x y hx hy
  rcases hv with e | e
  · rw [e] at hp; have := h0 y hp; have := hmin_le_left l0 l1; grind
  · rw [e] at hp; have := h1 y hp; have := hmin_le_right l0 l1; grind

/-- A valid upper bound no looser than the one in place can replace it. -/
theorem setUpper_same (P : LP m n) (I : Fin n → Prop) (z : Fin n) (u : Rat)
    (hv : ∀ y, MFeasible P I y → y z ≤ u) (ht : ∀ b, P.xu z = some b → u ≤ b) :
    SameMF I P (setUpper P z u) := by
  intro y
  constructor
  · intro hy
    have hu := hv y hy
    obtain ⟨⟨hr, hb⟩, hint⟩ := hy
    refine ⟨⟨hr, fun j => ?_⟩, hint⟩
    by_cases hj : j = z
    · subst hj
      simp only [setUpper, withCols, updOpt, ite_true]
      exact ⟨(hb j).1, fun w hw => by cases hw; exact hu⟩
    · simp only [setUpper, withCols, updOpt, hj, ite_false]
      exact hb j
  · rintro ⟨⟨hr, hb⟩, hint⟩
    refine ⟨⟨hr, fun j => ?_⟩, hint⟩
    by_cases hj : j = z
    · subst hj
      have h := hb j
      simp only [setUpper, withCols, updOpt, ite_true] at h
      have hyu := h.2 u rfl
      exact ⟨h.1, fun b hb' => by have := ht b hb'; grind⟩
    · have h := hb j
      simp only [setUpper, withCols, updOpt, hj, ite_false] at h
      exact h

theorem setLower_same (P : LP m n) (I : Fin n → Prop) (z : Fin n) (l : Rat)
    (hv : ∀ y, MFeasible P I y → l ≤ y z) (ht : ∀ b, P.xl z = some b → b ≤ l) :
    SameMF I P (setLower P z l) := by
  intro y
  constructor
  · intro hy
    have hl := hv y hy
    obtain ⟨⟨hr, hb⟩, hint⟩ := hy
    refine ⟨⟨hr, fun j => ?_⟩, hint⟩
    by_cases hj : j = z
    · subst hj
      simp only [setLower, withCols, updOpt, ite_true]
      exact ⟨fun w hw => by cases hw; exact hl, (hb j).2⟩
    · simp only [setLower, withCols, updOpt, hj, ite_false]
      exact hb j
  · rintro ⟨⟨hr, hb⟩, hint⟩
    refine ⟨⟨hr, fun j => ?_⟩, hint⟩
    by_cases hj : j = z
    · subst hj
      have h := hb j
      simp only [setLower, withCols, updOpt, ite_true] at h
      have hyl := h.1 l rfl
      exact ⟨fun b hb' => by have := ht b hb'; grind, h.2⟩
    · have h := hb j
      simp only [setLower, withCols, updOpt, hj, ite_false] at h
      exact h

/-- H4, upper side, with the condition the code applies (the hull is no looser than the
    bound in place, or there is none): the same mixed-integer points. -/
theorem hull_upper_same (P : LP m n) (I : Fin n → Prop) (x z : Fin n) (u0 u1 : Rat)
    (hx : Binary P I x) (h0 : LeavesBelow P I x 0 z u0) (h1 : LeavesBelow P I x 1 z u1)
    (ht : ∀ b, P.xu z = some b → hmax u0 u1 ≤ b) :
    SameMF I P (setUpper P z (hmax u0 u1)) :=
  setUpper_same P I z _ (hull_upper_valid P I x z u0 u1 hx h0 h1) ht

theorem hull_lower_same (P : LP m n) (I : Fin n → Prop) (x z : Fin n) (l0 l1 : Rat)
    (hx : Binary P I x) (h0 : LeavesAbove P I x 0 z l0) (h1 : LeavesAbove P I x 1 z l1)
    (ht : ∀ b, P.xl z = some b → b ≤ hmin l0 l1) :
    SameMF I P (setLower P z (hmin l0 l1)) :=
  setLower_same P I z _ (hull_lower_valid P I x z l0 l1 hx h0 h1) ht

theorem hull_upper_keeps (P : LP m n) (I : Fin n → Prop) (x z : Fin n) (u0 u1 : Rat)
    (hx : Binary P I x) (h0 : LeavesBelow P I x 0 z u0) (h1 : LeavesBelow P I x 1 z u1)
    (ht : ∀ b, P.xu z = some b → hmax u0 u1 ≤ b) :
    (∀ y, MOptimal P I y ↔ MOptimal (setUpper P z (hmax u0 u1)) I y) ∧
      (MUnbounded P I ↔ MUnbounded (setUpper P z (hmax u0 u1)) I) ∧
      KeepsOpt I P (setUpper P z (hmax u0 u1)) ∧ KeepsFeas I P (setUpper P z (hmax u0 u1)) :=
  same_consequences I P _ rfl (hull_upper_same P I x z u0 u1 hx h0 h1 ht)

theorem hull_lower_keeps (P : LP m n) (I : Fin n → Prop) (x z : Fin n) (l0 l1 : Rat)
    (hx : Binary P I x) (h0 : LeavesAbove P I x 0 z l0) (h1 : LeavesAbove P I x 1 z l1)
    (ht : ∀ b, P.xl z = some b → b ≤ hmin l0 l1) :
    (∀ y, MOptimal P I y ↔ MOptimal (setLower P z (hmin l0 l1)) I y) ∧
      (MUnbounded P I ↔ MUnbounded (setLower P z (hmin l0 l1)) I) ∧
      KeepsOpt I P (setLower P z (hmin l0 l1)) ∧ KeepsFeas I P (setLower P z (hmin l0 l1)) :=
  same_consequences I P _ rfl (hull_lower_same P I x z l0 l1 hx h0 h1 ht)

/-- Degenerate case: when one branch only repeats the bound b in place, the hull is not
    tighter than b. -/
theorem hull_repeating_bound_not_tighter_upper (b u1 : Rat) : ¬ (hmax b u1 < b) := by
  have := le_hmax_left b u1; grind

theorem hull_repeating_bound_not_tighter_lower (b l1 : Rat) : ¬ (b < hmin b l1) := by
  have := hmin_le_left b l1; grind

/-! ### H4 as worded (no condition on the bound in place) is false -/

/-- Column 0 binary, column 1 continuous in [0, 5], no rows. -/
def exLoose : LP 0 2 :=
  { A := fun i => i.elim0, c := fun _ => 0, rl := fun i => i.elim0, ru := fun i => i.elim0,
    xl := fun _ => some 0, xu := fun j => if j = 0 then some 1 else some 5 }

def I0 : Fin 2 → Prop := fun j => j = 0

/-- Both probes leave column 1 at most 100 (true: it is at most 5), yet replacing its upper
    bound 5 by the hull 100 admits the point (0, 50), which is not a point of the problem. -/
theorem hull_loosening_counterexample :
    Binary exLoose I0 0 ∧ LeavesBelow exLoose I0 0 0 1 100 ∧ LeavesBelow exLoose I0 0 1 1 100 ∧
      MFeasible (setUpper exLoose 1 (hmax 100 100)) I0 (fun j => if j = 0 then 0 else 50) ∧
      ¬ MFeasible exLoose I0 (fun j => if j = 0 then 0 else 50) := by
  have hle : ∀ v : Rat, LeavesBelow exLoose I0 0 v 1 100 := by
    intro v y ⟨hf, _⟩
    have := ((fixCol_feasible_iff exLoose 0 v y).mp hf).2.1 1 (by decide)
    have := this.2 5 rfl
    grind
  refine ⟨⟨rfl, rfl, rfl⟩, hle 0, hle 1, ⟨⟨fun i => i.elim0, fun j => ?_⟩, ?_⟩, ?_⟩
  · rcases fin2_cases j with rfl | rfl
    · simp [setUpper, withCols, updOpt, exLoose, Within1]; grind
    · simp [setUpper, withCols, updOpt, exLoose, Within1, hmax]; grind
  · intro k hk
    simp [I0] at hk; subst hk
    exact ⟨0, by simp⟩
  · rintro ⟨⟨_, hb⟩, _⟩
    have := (hb 1).2 5 rfl
    simp at this
    grind

/-! ## H5. Implications are edges -/

theorem bin_bounds (P : LP m n) (I : Fin n → Prop) (c : Fin n) (p : Fin n → Rat)
    (hl : P.xl c = some 0) (hu : P.xu c = some 1) (hp : MFeasible P I p) :
    0 ≤ p c ∧ p c ≤ 1 :=
  ⟨(hp.1.2 c).1 0 hl, (hp.1.2 c).2 1 hu⟩

/-- (a) the probe at 1 leaves y at 0: the edge (x, y). -/
theorem edge_one_zero (P : LP m n) (I : Fin n → Prop) (x c : Fin n) (hx : Binary P I x)
    (hl : P.xl c = some 0) (hu : P.xu c = some 1)
    (h : ∀ p, MFeasible (fixCol P x 1) I p → p c = 0) : EdgeValid P I (x, false) (c, false) := by
  intro p hp
  have hb := bin_bounds P I c p hl hu hp
  obtain ⟨hv, hq⟩ := split_point P I x p hx hp
  simp only [lval]
  rcases hv with e | e
  · grind
  · rw [e] at hq; have := h p hq; grind

/-- (b) the probe at 1 leaves y at 1: the edge (x, ȳ). -/
theorem edge_one_one (P : LP m n) (I : Fin n → Prop) (x c : Fin n) (hx : Binary P I x)
    (hl : P.xl c = some 0) (hu : P.xu c = some 1)
    (h : ∀ p, MFeasible (fixCol P x 1) I p → p c = 1) : EdgeValid P I (x, false) (c, true) := by
  intro p hp
  have hb := bin_bounds P I c p hl hu hp
  obtain ⟨hv, hq⟩ := split_point P I x p hx hp
  simp only [lval]
  rcases hv with e | e
  · grind
  · rw [e] at hq; have := h p hq; grind

/-- (c) the probe at 0 leaves y at 0: the edge (x̄, y). -/
theorem edge_zero_zero (P : LP m n) (I : Fin n → Prop) (x c : Fin n) (hx : Binary P I x)
    (hl : P.xl c = some 0) (hu : P.xu c = some 1)
    (h : ∀ p, MFeasible (fixCol P x 0) I p → p c = 0) : EdgeValid P I (x, true) (c, false) := by
  intro p hp
  have hb := bin_bounds P I c p hl hu hp
  obtain ⟨hv, hq⟩ := split_point P I x p hx hp
  simp only [lval]
  rcases hv with e | e
  · rw [e] at hq; have := h p hq; grind
  · grind

/-- (d) the probe at 0 leaves y at 1: the edge (x̄, ȳ). -/
theorem edge_zero_one (P : LP m n) (I : Fin n → Prop) (x c : Fin n) (hx : Binary P I x)
    (hl : P.xl c = some 0) (hu : P.xu c = some 1)
    (h : ∀ p, MFeasible (fixCol P x 0) I p → p c = 1) : EdgeValid P I (x, true) (c, true) := by
  intro p hp
  have hb := bin_bounds P I c p hl hu hp
  obtain ⟨hv, hq⟩ := split_point P I x p hx hp
  simp only [lval]
  rcases hv with e | e
  · rw [e] at hq; have := h p hq; grind
  · grind

/-! ### The three examples of row PRB-01.5 (two binaries, one row) -/

theorem act2 (P : LP m 2) (p : Fin 2 → Rat) (i : Fin m) :
    act P p i = P.A i 0 * p 0 + P.A i 1 * p 1 := by
  simp [act, dot, sumN]
  grind

def IAll : Fin 2 → Prop := fun _ => True

/-- `x + y ≤ 1` over binaries. -/
def exPack : LP 1 2 :=
  { A := fun _ _ => 1, c := fun _ => 0, rl := fun _ => none, ru := fun _ => some 1,
    xl := fun _ => some 0, xu := fun _ => some 1 }

/-- `x − y ≤ 0` over binaries. -/
def exImply : LP 1 2 :=
  { A := fun _ j => if j = 0 then 1 else -1, c := fun _ => 0, rl := fun _ => none,
    ru := fun _ => some 0, xl := fun _ => some 0, xu := fun _ => some 1 }

/-- `x + y ≥ 1` over binaries. -/
def exCover : LP 1 2 :=
  { A := fun _ _ => 1, c := fun _ => 0, rl := fun _ => some 1, ru := fun _ => none,
    xl := fun _ => some 0, xu := fun _ => some 1 }

theorem example_pack_edge : EdgeValid exPack IAll (0, false) (1, false) := by
  apply edge_one_zero exPack IAll 0 1 ⟨trivial, rfl, rfl⟩ rfl rfl
  intro p ⟨hf, _⟩
  obtain ⟨hr, hb, hx⟩ := (fixCol_feasible_iff exPack 0 1 p).mp hf
  have r := (hr 0).2 1 rfl
  have b := (hb 1 (by decide)).1 0 rfl
  rw [act2] at r
  simp [exPack] at r
  grind

theorem example_imply_edge : EdgeValid exImply IAll (0, false) (1, true) := by
  apply edge_one_one exImply IAll 0 1 ⟨trivial, rfl, rfl⟩ rfl rfl
  intro p ⟨hf, _⟩
  obtain ⟨hr, hb, hx⟩ := (fixCol_feasible_iff exImply 0 1 p).mp hf
  have r := (hr 0).2 0 rfl
  have b := (hb 1 (by decide)).2 1 rfl
  rw [act2] at r
  simp [exImply] at r
  grind

theorem example_cover_edge : EdgeValid exCover IAll (0, true) (1, true) := by
  apply edge_zero_one exCover IAll 0 1 ⟨trivial, rfl, rfl⟩ rfl rfl
  intro p ⟨hf, _⟩
  obtain ⟨hr, hb, hx⟩ := (fixCol_feasible_iff exCover 0 0 p).mp hf
  have r := (hr 0).1 1 rfl
  have b := (hb 1 (by decide)).2 1 rfl
  rw [act2] at r
  simp [exCover] at r
  grind

/-! ## H6. The chain -/

theorem same_refl (I : Fin n → Prop) (P : LP m n) : SameMF I P P := fun _ => Iff.rfl

theorem same_trans {I : Fin n → Prop} {P Q R : LP m n} (h1 : SameMF I P Q) (h2 : SameMF I Q R) :
    SameMF I P R := fun y => (h1 y).trans (h2 y)

/-- An edge valid for Q is valid for any P with the same mixed-integer points. -/
theorem edge_of_same {I : Fin n → Prop} {P Q : LP m n} {a b : Lit n} (h : SameMF I P Q)
    (e : EdgeValid Q I a b) : EdgeValid P I a b := fun y hy => e y ((h y).mp hy)

/-- A list of conclusions, each a map from the current problem to the next. -/
def applyAll : List (LP m n → LP m n) → LP m n → LP m n
  | [], P => P
  | f :: fs, P => applyAll fs (f P)

/-- Each conclusion, drawn on the problem it is applied to, keeps its mixed-integer points
    (what H3 and H4 prove for one step). -/
def AllSound (I : Fin n → Prop) : List (LP m n → LP m n) → LP m n → Prop
  | [], _ => True
  | f :: fs, P => SameMF I P (f P) ∧ AllSound I fs (f P)

/-- The chain: a one-line induction. -/
theorem chain_same (I : Fin n → Prop) :
    ∀ (fs : List (LP m n → LP m n)) (P : LP m n), AllSound I fs P → SameMF I P (applyAll fs P)
  | [], P, _ => same_refl I P
  | _ :: fs, _, h => same_trans h.1 (chain_same I fs _ h.2)

theorem chain_edge (I : Fin n → Prop) (fs : List (LP m n → LP m n)) (P : LP m n) (a b : Lit n)
    (h : AllSound I fs P) (e : EdgeValid (applyAll fs P) I a b) : EdgeValid P I a b :=
  edge_of_same (chain_same I fs P h) e

theorem chain_keeps (I : Fin n → Prop) (fs : List (LP m n → LP m n)) (P : LP m n)
    (h : AllSound I fs P) (hc : (applyAll fs P).c = P.c) :
    (∀ y, MOptimal P I y ↔ MOptimal (applyAll fs P) I y) ∧
      (MUnbounded P I ↔ MUnbounded (applyAll fs P) I) ∧
      KeepsOpt I P (applyAll fs P) ∧ KeepsFeas I P (applyAll fs P) :=
  same_consequences I P _ hc (chain_same I fs P h)

/-- The steps of probing keep the cost, so `hc` of `chain_keeps` holds for any list of them. -/
theorem setUpper_c (P : LP m n) (z : Fin n) (u : Rat) : (setUpper P z u).c = P.c := rfl
theorem setLower_c (P : LP m n) (z : Fin n) (l : Rat) : (setLower P z l).c = P.c := rfl

/-- A conclusion of H3 on Q (the probe at 1 infeasible there) is a sound first step. -/
theorem chain_step_fix (I : Fin n → Prop) (Q : LP m n) (x : Fin n) (hx : Binary Q I x)
    (h1 : ∀ y, ¬ MFeasible (fixCol Q x 1) I y) (fs : List (LP m n → LP m n))
    (rest : AllSound I fs (fixCol Q x 0)) : AllSound I ((fun R => fixCol R x 0) :: fs) Q :=
  ⟨one_probe_infeasible_at_one Q I x hx h1, rest⟩

/-! ## H7. Where the claims stop -/

/-! ### (a) The relaxation is not kept -/

/-- `x + y ≤ 1`, `x − y ≤ 0` over binaries (the problem of PRB-01.3). -/
def exFix : LP 2 2 :=
  { A := fun i j => if i = 0 then 1 else (if j = 0 then 1 else -1), c := fun _ => 0,
    rl := fun _ => none, ru := fun i => if i = 0 then some 1 else some 0,
    xl := fun _ => some 0, xu := fun _ => some 1 }

def half2 : Fin 2 → Rat := fun _ => 1/2

/-- H3 fixes x at 0 (the probe at 1 has no point), and the relaxation's point (1/2, 1/2) is
    lost: it is feasible for the relaxation of P, not for that of the reduced problem. -/
theorem relaxation_point_lost :
    (∀ p, ¬ MFeasible (fixCol exFix 0 1) IAll p) ∧ SameMF IAll exFix (fixCol exFix 0 0) ∧
      Feasible exFix half2 ∧ ¬ Feasible (fixCol exFix 0 0) half2 := by
  have h1 : ∀ p, ¬ MFeasible (fixCol exFix 0 1) IAll p := by
    intro p ⟨hf, _⟩
    obtain ⟨hr, _, hx⟩ := (fixCol_feasible_iff exFix 0 1 p).mp hf
    have r0 := (hr 0).2 1 rfl
    have r1 := (hr 1).2 0 rfl
    rw [act2] at r0 r1
    simp [exFix] at r0 r1
    grind
  refine ⟨h1, one_probe_infeasible_at_one exFix IAll 0 ⟨trivial, rfl, rfl⟩ h1, ⟨fun i => ?_, fun j => ?_⟩, ?_⟩
  · rcases fin2_cases i with rfl | rfl
    · simp [Within1, act2, exFix, half2]; grind
    · simp [Within1, act2, exFix, half2]; grind
  · simp [Within1, exFix, half2]; grind
  · intro hf
    have := ((fixCol_feasible_iff exFix 0 0 half2).mp hf).2.2
    simp [half2] at this; grind

/-! ### (b) x must be integer -/

theorem act1 (P : LP m 1) (p : Fin 1 → Rat) (i : Fin m) : act P p i = P.A i 0 * p 0 := by
  simp [act, dot, sumN]
  grind

/-- `2x = 1`, x continuous in [0, 1]. -/
def exCont : LP 1 1 :=
  { A := fun _ _ => 2, c := fun _ => 0, rl := fun _ => some 1, ru := fun _ => some 1,
    xl := fun _ => some 0, xu := fun _ => some 1 }

def INone : Fin 1 → Prop := fun _ => False

theorem continuous_column_counterexample :
    (∀ p, ¬ MFeasible (fixCol exCont 0 0) INone p) ∧ (∀ p, ¬ MFeasible (fixCol exCont 0 1) INone p) ∧
      MFeasible exCont INone (fun _ => 1/2) ∧ ¬ Binary exCont INone 0 := by
  have hv : ∀ v : Rat, v ≠ 1/2 → ∀ p, ¬ MFeasible (fixCol exCont 0 v) INone p := by
    intro v hne p ⟨hf, _⟩
    obtain ⟨hr, _, hx⟩ := (fixCol_feasible_iff exCont 0 v p).mp hf
    have r := (hr 0).1 1 rfl
    have r' := (hr 0).2 1 rfl
    rw [act1] at r r'
    simp [exCont] at r r'
    grind
  refine ⟨hv 0 (by grind), hv 1 (by grind), ⟨⟨fun i => ?_, fun j => ?_⟩, fun _ h => h.elim⟩,
    fun h => h.1⟩
  · rw [fin1_eq i]; simp [Within1, act1, exCont]; grind
  · simp [Within1, exCont]; grind

/-! ### (c) x must have the bounds 0 and 1 -/

/-- `x ≥ 2`, x integer in [0, 2]. -/
def exWide : LP 1 1 :=
  { A := fun _ _ => 1, c := fun _ => 0, rl := fun _ => some 2, ru := fun _ => none,
    xl := fun _ => some 0, xu := fun _ => some 2 }

def IOne : Fin 1 → Prop := fun _ => True

theorem wide_integer_column_counterexample :
    (∀ p, ¬ MFeasible (fixCol exWide 0 0) IOne p) ∧ (∀ p, ¬ MFeasible (fixCol exWide 0 1) IOne p) ∧
      MFeasible exWide IOne (fun _ => 2) ∧ ¬ Binary exWide IOne 0 := by
  have hv : ∀ v : Rat, v < 2 → ∀ p, ¬ MFeasible (fixCol exWide 0 v) IOne p := by
    intro v hlt p ⟨hf, _⟩
    obtain ⟨hr, _, hx⟩ := (fixCol_feasible_iff exWide 0 v p).mp hf
    have r := (hr 0).1 2 rfl
    rw [act1] at r
    simp [exWide] at r
    grind
  refine ⟨hv 0 (by decide), hv 1 (by decide), ⟨⟨fun i => ?_, fun j => ?_⟩, fun _ _ => ⟨2, by simp⟩⟩,
    fun h => ?_⟩
  · rw [fin1_eq i]; simp [Within1, act1, exWide]
  · simp [Within1, exWide]; grind
  · have := h.2.2; simp [exWide] at this

/-! ### (d) A point feasible only within a tolerance is not kept -/

/-- `x + y ≥ 1 + ε` with x binary and y ≤ 0: the branch x = 1 has no exact point. -/
def exEps (ε : Rat) : LP 1 2 :=
  { A := fun _ _ => 1, c := fun _ => 0, rl := fun _ => some (1 + ε), ru := fun _ => none,
    xl := fun j => if j = 0 then some 0 else none, xu := fun j => if j = 0 then some 1 else some 0 }

def IX : Fin 2 → Prop := fun j => j = 0

theorem eps_row_no_exact_point (ε : Rat) (hε : 0 < ε) :
    ∀ p, ¬ MFeasible (fixCol (exEps ε) 0 1) IX p := by
  intro p ⟨hf, _⟩
  obtain ⟨hr, hb, hx⟩ := (fixCol_feasible_iff (exEps ε) 0 1 p).mp hf
  have r := (hr 0).1 (1 + ε) rfl
  have b := (hb 1 (by decide)).2 0 rfl
  rw [act2] at r
  simp [exEps] at r
  grind

/-- The point x = 1, y = 0 misses that row by exactly ε. -/
theorem eps_point_miss (ε : Rat) :
    (1 + ε) - act (exEps ε) (fun j => if j = 0 then 1 else 0) 0 = ε := by
  rw [act2]; simp [exEps]; grind

/-- What a bound derived within ε costs another column: from y ≥ ε (the branch's bound,
    holding only within ε of y ≤ 0) and a row `z ≥ M·y`, the branch derives z ≥ M·ε; the
    point y = 0, z = 0 (feasible within ε) misses that derived bound by M·ε. -/
theorem eps_bound_cost (M ε y z : Rat) (hM : 0 ≤ M) (hy : ε ≤ y) (hr : M * y ≤ z) :
    M * ε ≤ z := by
  have := Rat.mul_nonneg hM (show 0 ≤ y - ε by grind)
  grind

/-- ε = 10⁻⁹ is within the tolerance 10⁻⁷: the point x = 1, y = 0 passes as feasible. -/
theorem witness_eps_point_within_tolerance : (1/1000000000 : Rat) ≤ 1/10000000 := by grind

/-- With M = 10⁶ the derived bound costs 10⁻³, far beyond the tolerance 10⁻⁷. -/
theorem witness_eps_cost_beyond_tolerance :
    (1000000 : Rat) * (1/1000000000) = 1/1000 ∧ (1/10000000 : Rat) < 1000000 * (1/1000000000) := by
  constructor <;> grind

end Probing

#print axioms Probing.split_point
#print axioms Probing.split_back
#print axioms Probing.both_probes_infeasible
#print axioms Probing.one_probe_infeasible_at_one_keeps
#print axioms Probing.one_probe_infeasible_at_zero_keeps
#print axioms Probing.hull_loosening_counterexample
#print axioms Probing.hull_upper_keeps
#print axioms Probing.hull_lower_keeps
#print axioms Probing.hull_repeating_bound_not_tighter_upper
#print axioms Probing.hull_repeating_bound_not_tighter_lower
#print axioms Probing.edge_one_zero
#print axioms Probing.edge_one_one
#print axioms Probing.edge_zero_zero
#print axioms Probing.edge_zero_one
#print axioms Probing.example_pack_edge
#print axioms Probing.example_imply_edge
#print axioms Probing.example_cover_edge
#print axioms Probing.chain_same
#print axioms Probing.chain_edge
#print axioms Probing.chain_keeps
#print axioms Probing.chain_step_fix
#print axioms Probing.relaxation_point_lost
#print axioms Probing.continuous_column_counterexample
#print axioms Probing.wide_integer_column_counterexample
#print axioms Probing.eps_row_no_exact_point
#print axioms Probing.eps_point_miss
#print axioms Probing.eps_bound_cost
#print axioms Probing.witness_eps_point_within_tolerance
#print axioms Probing.witness_eps_cost_beyond_tolerance
