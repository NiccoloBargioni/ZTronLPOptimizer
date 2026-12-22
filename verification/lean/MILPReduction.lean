/-
  MILPReduction.lean — exact-arithmetic mathematics behind group MPR-01 of
  SPECIFICATION-v0.2.md (§7.7, `Presolve.Mode.reduceMILP`): rules that remove rows and columns
  of a problem with integer columns, with a primal postsolve only.

  Over `Rat`; no floating point.  Core Lean only (no Mathlib, nothing imported).  Standalone:
  the preamble (`sumN`, `dot`, `LP`, `Within1`, `act`, `obj`, `InBox`, `Feasible`, `setv`,
  `IntegralOn`, `MFeasible`, `MOptimal`, …) is copied unchanged from
  verification/lean/BoundRulesAsBounds.lean, so the files say the same thing.

  Modelling (same index sets throughout): a removed row is the row with both sides free; a
  removed column is the column with zero entries, zero cost and no bounds; the expansion of a
  reduced point z is `setv z j v` with the rule's value v.

  Map: statement → theorem names (see REPORT.md for the full list).
  G1 `g1_same_relaxation`, `g1_relax_rows`.
  G2 `elimP6` (the reduced problem), `v6` (the value given back);
     (a) `p6_back_free`; (b) `p6_fwd`; (c) `p6_expands_free`; (d) `p6_expands_of_implied`,
     `p6_expands_implied_feasible`, `p6_expands_implied_box`; (e) `p6_integer_counterexample`.
  G3 `mergeP8` (the merged problem), `expandP8`; `p8_expands` (any split meeting the LP
     proof's two conditions), `p8_expands_pos` (λ > 0, four finite bounds, the split of
     DuplicateColumnsMerge.hB_pos); counterexamples `p8_both_integer_counterexample`,
     `p8_mixed_counterexample`.
  G4 (a) `fixed_fractional_no_mfeasible`; (b) `snap_act_bound`, `snap_obj_bound`;
     (c) `snap_row_miss`.
  G5 `expands_trans`, `expands_refl`, `expansion_integral`; the workhorse
     `expands_of_back_and_forth`.
-/

namespace MILPReduction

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

theorem fin1_eq (k : Fin 1) : k = 0 := Fin.ext (by have := k.isLt; simp)

theorem half_not_integer : ¬ ∃ z : Int, (1/2 : Rat) = z := by
  rintro ⟨k, hk⟩
  have : ((2 * k : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; grind
  have := Rat.intCast_inj.mp this
  omega

theorem fin2_cases (k : Fin 2) : k = 0 ∨ k = 1 := by
  rcases k with ⟨v, hv⟩
  by_cases h : v = 0
  · subst h; exact Or.inl rfl
  · exact Or.inr (Fin.ext (by simp; omega))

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

/-! ## G1. A rule that keeps the relaxation's feasible set keeps the mixed-integer problem -/

/-- G1: same feasible set of the relaxation and same costs ⇒ same mixed-integer points and
    same mixed-integer optima, for every integer set I. -/
theorem g1_same_relaxation (P Q : LP m n) (I : Fin n → Prop) (hc : Q.c = P.c)
    (h : ∀ x, Feasible P x ↔ Feasible Q x) (x : Fin n → Rat) :
    (MFeasible P I x ↔ MFeasible Q I x) ∧ (MOptimal P I x ↔ MOptimal Q I x) :=
  ⟨mfeasible_iff_of_feasible_iff P Q I h x,
   moptimal_iff_of_mfeasible_iff P Q I hc (mfeasible_iff_of_feasible_iff P Q I h) x⟩

/-- G1 for rule P2 as removal (and an empty row whose sides hold 0): sides redundant over P's
    box freed. -/
theorem g1_relax_rows (P : LP m n) (I : Fin n → Prop) (rl' ru' : Fin m → Option Rat)
    (h : RelaxRows P rl' ru') (x : Fin n → Rat) :
    (MFeasible P I x ↔ MFeasible (withRows P rl' ru') I x) ∧
    (MOptimal P I x ↔ MOptimal (withRows P rl' ru') I x) :=
  g1_same_relaxation P (withRows P rl' ru') I rfl
    (fun z => (relax_same_feasible P rl' ru' h z).symm) x

/-! ## Expansion maps (the workhorse of G2, G3 and G5) -/

/-- `E` expands Q's points to P's: mixed-integer points to mixed-integer points, mixed-integer
    optima to mixed-integer optima. -/
def Expands (P Q : LP m n) (IP IQ : Fin n → Prop) (E : (Fin n → Rat) → (Fin n → Rat)) : Prop :=
  (∀ z, MFeasible Q IQ z → MFeasible P IP (E z)) ∧
  (∀ z, MOptimal Q IQ z → MOptimal P IP (E z))

/-- A way back (E sends Q's points to P's points, cost shifted by K) and a way forward (every
    point of P has a point of Q no dearer, up to K) make E an expansion, and P and Q have
    mixed-integer optima (and mixed-integer points) together. -/
theorem expands_of_back_and_forth (P Q : LP m n) (IP IQ : Fin n → Prop)
    (E : (Fin n → Rat) → (Fin n → Rat)) (K : Rat)
    (back : ∀ z, MFeasible Q IQ z → MFeasible P IP (E z) ∧ obj P (E z) = obj Q z + K)
    (fwd : ∀ x, MFeasible P IP x → ∃ y, MFeasible Q IQ y ∧ obj Q y + K ≤ obj P x) :
    Expands P Q IP IQ E ∧ ((∃ x, MOptimal P IP x) ↔ (∃ z, MOptimal Q IQ z)) ∧
    ((∃ x, MFeasible P IP x) ↔ (∃ z, MFeasible Q IQ z)) := by
  have hopt : ∀ z, MOptimal Q IQ z → MOptimal P IP (E z) := by
    rintro z ⟨hf, ho⟩
    obtain ⟨hfe, he⟩ := back z hf
    refine ⟨hfe, fun x hx => ?_⟩
    obtain ⟨y, hy, hle⟩ := fwd x hx
    have := ho y hy
    rw [he]; grind
  refine ⟨⟨fun z hz => (back z hz).1, hopt⟩, ⟨?_, fun ⟨z, hz⟩ => ⟨E z, hopt z hz⟩⟩,
    ⟨fun ⟨x, hx⟩ => ?_, fun ⟨z, hz⟩ => ⟨E z, (back z hz).1⟩⟩⟩
  · rintro ⟨x, hf, ho⟩
    obtain ⟨y, hy, hle⟩ := fwd x hf
    refine ⟨y, hy, fun z hz => ?_⟩
    obtain ⟨hfe, he⟩ := back z hz
    have := ho (E z) hfe
    grind
  · obtain ⟨y, hy, _⟩ := fwd x hx
    exact ⟨y, hy⟩

/-! ## G5. The chain -/

theorem expands_refl (P : LP m n) (I : Fin n → Prop) : Expands P P I I (fun z => z) :=
  ⟨fun _ h => h, fun _ h => h⟩

/-- G5: Q₁ from P with expansion E₁, Q₂ from Q₁ with E₂: the composed expansion E₁ ∘ E₂
    sends Q₂'s mixed-integer points and optima to P's. -/
theorem expands_trans (P Q₁ Q₂ : LP m n) (I₀ I₁ I₂ : Fin n → Prop)
    (E₁ E₂ : (Fin n → Rat) → (Fin n → Rat))
    (h1 : Expands P Q₁ I₀ I₁ E₁) (h2 : Expands Q₁ Q₂ I₁ I₂ E₂) :
    Expands P Q₂ I₀ I₂ (fun z => E₁ (E₂ z)) :=
  ⟨fun z hz => h1.1 _ (h2.1 z hz), fun z hz => h1.2 _ (h2.2 z hz)⟩

/-- G5, existence along the chain. -/
theorem opt_exists_trans (P Q₁ Q₂ : LP m n) (I₀ I₁ I₂ : Fin n → Prop)
    (h1 : (∃ x, MOptimal P I₀ x) ↔ (∃ z, MOptimal Q₁ I₁ z))
    (h2 : (∃ x, MOptimal Q₁ I₁ x) ↔ (∃ z, MOptimal Q₂ I₂ z)) :
    (∃ x, MOptimal P I₀ x) ↔ (∃ z, MOptimal Q₂ I₂ z) := h1.trans h2

/-- G5, integrality alone: entries not removed are kept, every removed column of I gets an
    integer value ⇒ the expanded point is integral on I. -/
theorem expansion_integral (I removed : Fin n → Prop) (z w : Fin n → Rat)
    (hz : IntegralOn I z) (hkeep : ∀ k, ¬ removed k → w k = z k)
    (hint : ∀ k, removed k → I k → ∃ t : Int, w k = t) : IntegralOn I w := by
  intro k hk
  by_cases hr : removed k
  · exact hint k hr hk
  · rw [hkeep k hr]; exact hz k hk

/-- Setting a column outside I keeps integrality on I. -/
theorem set_continuous (I : Fin n → Prop) (x : Fin n → Rat) (j : Fin n) (v : Rat)
    (hj : ¬ I j) (h : IntegralOn I x) : IntegralOn I (setv x j v) := by
  intro k hk
  by_cases hkj : k = j
  · subst hkj; exact absurd hk hj
  · rw [setv_other _ _ _ _ hkj]; exact h k hk

/-! ## A row with one entry zeroed -/

theorem dot_setv_left (a x : Fin n → Rat) (j : Fin n) (w : Rat) :
    dot (setv a j w) x = dot a x + (w - a j) * x j := by
  unfold dot
  have e : (fun k => setv a j w k * x k) =
      (fun k => a k * x k + (if k = j then (w - a j) * x j else 0)) := by
    funext k
    unfold setv
    by_cases h : k = j
    · subst h; simp; grind
    · simp [h]; grind
  rw [e, sumN_add, sumN_single]

/-- `dot a (setv x j v)` is the sum over k ≠ j plus `a j · v`. -/
theorem dot_setv_split (a x : Fin n → Rat) (j : Fin n) (v : Rat) :
    dot a (setv x j v) = dot (setv a j 0) x + a j * v := by
  rw [dot_setv, dot_setv_left]; grind

/-! ## G2. Rule P6 (a free column singleton in an equality row) beside integer columns -/

/-- The problem after P6 on row i and column j: row i freed; column j zeroed in every row and
    freed; costs `c_k − c_j · A_ik / A_ij` (0 at k = j when A_ij ≠ 0: `elimP6_c_self`). -/
def elimP6 (P : LP m n) (i : Fin m) (j : Fin n) : LP m n where
  A := fun r => setv (P.A r) j 0
  c := fun k => P.c k - P.c j * P.A i k / P.A i j
  rl := fun r => if r = i then none else P.rl r
  ru := fun r => if r = i then none else P.ru r
  xl := fun k => if k = j then none else P.xl k
  xu := fun k => if k = j then none else P.xu k

/-- The value postsolve gives column j back: `(b − Σ_{k≠j} A_ik · z_k) / A_ij`. -/
def v6 (P : LP m n) (i : Fin m) (j : Fin n) (b : Rat) (z : Fin n → Rat) : Rat :=
  (b - dot (setv (P.A i) j 0) z) / P.A i j

/-- The hypotheses of P6 that do not concern the bounds of column j. -/
structure P6Hyp (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n) (b : Rat) : Prop where
  eq_l : P.rl i = some b
  eq_u : P.ru i = some b
  a_ne : P.A i j ≠ 0
  only : ∀ r, r ≠ i → P.A r j = 0
  cont : ¬ I j

theorem elimP6_c_self (P : LP m n) (i : Fin m) (j : Fin n) (ha : P.A i j ≠ 0) :
    (elimP6 P i j).c j = 0 := by
  show P.c j - P.c j * P.A i j / P.A i j = 0
  grind

theorem act_elimP6 (P : LP m n) (i : Fin m) (j : Fin n) (z : Fin n → Rat) (r : Fin m) :
    act (elimP6 P i j) z r = act P z r - P.A r j * z j := by
  show dot (setv (P.A r) j 0) z = dot (P.A r) z - P.A r j * z j
  rw [dot_setv_left]; grind

theorem obj_elimP6 (P : LP m n) (i : Fin m) (j : Fin n) (z : Fin n → Rat) :
    obj (elimP6 P i j) z = obj P z - (P.c j / P.A i j) * act P z i := by
  show sumN n (fun k => (P.c k - P.c j * P.A i k / P.A i j) * z k) =
    sumN n (fun k => P.c k * z k) - (P.c j / P.A i j) * sumN n (fun k => P.A i k * z k)
  have e : (fun k => (P.c k - P.c j * P.A i k / P.A i j) * z k) =
      (fun k => P.c k * z k + (-(P.c j / P.A i j)) * (P.A i k * z k)) := by
    funext k; rw [Rat.div_def, Rat.div_def]; grind
  rw [e, sumN_add, sumN_mul]; grind

/-- The core of G2 (a) and (d): if v(z) lies within column j's bounds, the expansion of a
    mixed-integer point of the reduced problem is one of P, at cost shifted by c_j · b / a. -/
theorem p6_back (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n) (b : Rat)
    (h : P6Hyp P I i j b) (z : Fin n → Rat) (hz : MFeasible (elimP6 P i j) I z)
    (hin : Within1 (P.xl j) (P.xu j) (v6 P i j b z)) :
    MFeasible P I (setv z j (v6 P i j b z)) ∧
    obj P (setv z j (v6 P i j b z)) = obj (elimP6 P i j) z + P.c j * b / P.A i j := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hz
  have hrowi : act P (setv z j (v6 P i j b z)) i = b := by
    show dot (P.A i) (setv z j (v6 P i j b z)) = b
    rw [dot_setv_split]
    unfold v6
    have := h.a_ne
    grind
  refine ⟨⟨⟨fun r => ?_, fun k => ?_⟩, set_continuous I z j _ h.cont hint⟩, ?_⟩
  · by_cases hri : r = i
    · subst hri; rw [hrowi]
      exact ⟨fun l hl => by rw [h.eq_l] at hl; cases hl; exact Rat.le_refl,
        fun u hu => by rw [h.eq_u] at hu; cases hu; exact Rat.le_refl⟩
    · have e1 : act P (setv z j (v6 P i j b z)) r = act P z r := by
        rw [act_setv, h.only r hri]; grind
      have e2 := act_elimP6 P i j z r
      rw [h.only r hri] at e2
      obtain ⟨h1, h2⟩ := hr r
      have hl : (elimP6 P i j).rl r = P.rl r := by simp [elimP6, hri]
      have hu : (elimP6 P i j).ru r = P.ru r := by simp [elimP6, hri]
      rw [hl, e2] at h1; rw [hu, e2] at h2
      rw [e1]
      exact ⟨fun l hl' => by have := h1 l hl'; grind, fun u hu' => by have := h2 u hu'; grind⟩
  · by_cases hkj : k = j
    · subst hkj; rw [setv_self]; exact hin
    · rw [setv_other _ _ _ _ hkj]
      have := hb k
      have hl : (elimP6 P i j).xl k = P.xl k := by simp [elimP6, hkj]
      have hu : (elimP6 P i j).xu k = P.xu k := by simp [elimP6, hkj]
      rw [hl, hu] at this; exact this
  · have e1 : obj P (setv z j (v6 P i j b z)) = obj P z + P.c j * (v6 P i j b z - z j) := by
      unfold obj; rw [dot_setv]
    have e2 := obj_elimP6 P i j z
    have e3 : act P z i = dot (setv (P.A i) j 0) z + P.A i j * z j := by
      show dot (P.A i) z = _
      rw [dot_setv_left]; grind
    rw [e1, e2, e3]
    unfold v6
    have := h.a_ne
    rw [Rat.div_def, Rat.div_def, Rat.div_def]
    grind

/-- G2 (a): column j free in P. -/
theorem p6_back_free (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n) (b : Rat)
    (h : P6Hyp P I i j b) (hl : P.xl j = none) (hu : P.xu j = none)
    (z : Fin n → Rat) (hz : MFeasible (elimP6 P i j) I z) :
    MFeasible P I (setv z j (v6 P i j b z)) ∧
    obj P (setv z j (v6 P i j b z)) = obj (elimP6 P i j) z + P.c j * b / P.A i j :=
  p6_back P I i j b h z hz ⟨fun l h' => (by rw [hl] at h'; cases h'),
    fun u h' => (by rw [hu] at h'; cases h')⟩

/-- G2 (b): a mixed-integer point of P is one of the reduced problem, cost shifted by
    c_j · b / a (no hypothesis on column j's bounds). -/
theorem p6_fwd (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n) (b : Rat)
    (h : P6Hyp P I i j b) (x : Fin n → Rat) (hx : MFeasible P I x) :
    MFeasible (elimP6 P i j) I x ∧ obj P x = obj (elimP6 P i j) x + P.c j * b / P.A i j := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hx
  have hrowi : act P x i = b := by
    have h1 := (hr i).1 b h.eq_l
    have h2 := (hr i).2 b h.eq_u
    grind
  refine ⟨⟨⟨fun r => ?_, fun k => ?_⟩, hint⟩, ?_⟩
  · by_cases hri : r = i
    · subst hri
      exact ⟨fun l hl => by simp [elimP6] at hl, fun u hu => by simp [elimP6] at hu⟩
    · have e2 := act_elimP6 P i j x r
      rw [h.only r hri] at e2
      have hl : (elimP6 P i j).rl r = P.rl r := by simp [elimP6, hri]
      have hu : (elimP6 P i j).ru r = P.ru r := by simp [elimP6, hri]
      obtain ⟨h1, h2⟩ := hr r
      refine ⟨fun l hl' => ?_, fun u hu' => ?_⟩
      · rw [hl] at hl'; have := h1 l hl'; rw [e2]; grind
      · rw [hu] at hu'; have := h2 u hu'; rw [e2]; grind
  · by_cases hkj : k = j
    · subst hkj
      exact ⟨fun l hl => by simp [elimP6] at hl, fun u hu => by simp [elimP6] at hu⟩
    · have hl : (elimP6 P i j).xl k = P.xl k := by simp [elimP6, hkj]
      have hu : (elimP6 P i j).xu k = P.xu k := by simp [elimP6, hkj]
      show Within1 ((elimP6 P i j).xl k) ((elimP6 P i j).xu k) (x k)
      rw [hl, hu]; exact hb k
  · rw [obj_elimP6, hrowi, Rat.div_def, Rat.div_def]; grind

/-- G2 (c) and (d), one statement: when v(z) lies in column j's bounds for every
    mixed-integer point z of the reduced problem (automatic for a free column; the implied
    free case otherwise), the expansion sends reduced mixed-integer points and optima to P's,
    and P has a mixed-integer optimum (a mixed-integer point) iff the reduced problem has. -/
theorem p6_expands_of_implied (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n) (b : Rat)
    (h : P6Hyp P I i j b)
    (himp : ∀ z, MFeasible (elimP6 P i j) I z → Within1 (P.xl j) (P.xu j) (v6 P i j b z)) :
    Expands P (elimP6 P i j) I I (fun z => setv z j (v6 P i j b z)) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ z, MOptimal (elimP6 P i j) I z)) ∧
    ((∃ x, MFeasible P I x) ↔ (∃ z, MFeasible (elimP6 P i j) I z)) :=
  expands_of_back_and_forth P (elimP6 P i j) I I _ (P.c j * b / P.A i j)
    (fun z hz => p6_back P I i j b h z hz (himp z hz))
    (fun x hx => ⟨x, (p6_fwd P I i j b h x hx).1, by
      rw [(p6_fwd P I i j b h x hx).2]; exact Rat.le_refl⟩)

/-- G2 (c): column j free. -/
theorem p6_expands_free (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n) (b : Rat)
    (h : P6Hyp P I i j b) (hl : P.xl j = none) (hu : P.xu j = none) :
    Expands P (elimP6 P i j) I I (fun z => setv z j (v6 P i j b z)) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ z, MOptimal (elimP6 P i j) I z)) ∧
    ((∃ x, MFeasible P I x) ↔ (∃ z, MFeasible (elimP6 P i j) I z)) :=
  p6_expands_of_implied P I i j b h (fun _ _ => ⟨fun l h' => (by rw [hl] at h'; cases h'),
    fun u h' => (by rw [hu] at h'; cases h')⟩)

/-- G2 (d), the hypothesis as "every z satisfying the reduced rows and box". -/
theorem p6_expands_implied_feasible (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n)
    (b : Rat) (h : P6Hyp P I i j b)
    (himp : ∀ z, Feasible (elimP6 P i j) z → Within1 (P.xl j) (P.xu j) (v6 P i j b z)) :
    Expands P (elimP6 P i j) I I (fun z => setv z j (v6 P i j b z)) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ z, MOptimal (elimP6 P i j) I z)) ∧
    ((∃ x, MFeasible P I x) ↔ (∃ z, MFeasible (elimP6 P i j) I z)) :=
  p6_expands_of_implied P I i j b h (fun z hz => himp z hz.1)

/-- G2 (d), the hypothesis as ImpliedFreeColumns.lean reads it (τ = 0): over the box of the
    other columns alone. -/
theorem p6_expands_implied_box (P : LP m n) (I : Fin n → Prop) (i : Fin m) (j : Fin n)
    (b : Rat) (h : P6Hyp P I i j b)
    (himp : ∀ z, InBox (elimP6 P i j) z → Within1 (P.xl j) (P.xu j) (v6 P i j b z)) :
    Expands P (elimP6 P i j) I I (fun z => setv z j (v6 P i j b z)) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ z, MOptimal (elimP6 P i j) I z)) ∧
    ((∃ x, MFeasible P I x) ↔ (∃ z, MFeasible (elimP6 P i j) I z)) :=
  p6_expands_of_implied P I i j b h (fun z hz => himp z hz.1.2)

/-! ### G2 (e). False for an integer column -/

/-- `2·x₀ + x₁ = 1`, x₀ a free integer column, x₁ integer in [0, 1], min x₁. -/
def p6cx : LP 1 2 where
  A := fun _ k => if k = 0 then 2 else 1
  c := fun k => if k = 0 then 0 else 1
  rl := fun _ => some 1
  ru := fun _ => some 1
  xl := fun k => if k = 0 then none else some 0
  xu := fun k => if k = 0 then none else some 1

def allCols2 : Fin 2 → Prop := fun _ => True

def zero2 : Fin 2 → Rat := fun _ => 0

def pt01 : Fin 2 → Rat := fun k => if k = 0 then 0 else 1

theorem p6cx_act (x : Fin 2 → Rat) (i : Fin 1) : act p6cx x i = 2 * x 0 + x 1 := by
  simp [act, dot, sumN, p6cx]; grind

theorem p6cx_obj (x : Fin 2 → Rat) : obj p6cx x = x 1 := by
  simp [obj, dot, sumN, p6cx]; grind

theorem p6cx_red_obj (x : Fin 2 → Rat) : obj (elimP6 p6cx 0 0) x = x 1 := by
  rw [obj_elimP6, p6cx_obj]; simp [p6cx]; grind

/-- Every mixed-integer point of `p6cx` has x₁ = 1. -/
theorem p6cx_points (x : Fin 2 → Rat) (hx : MFeasible p6cx allCols2 x) : x 1 = 1 := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hx
  obtain ⟨t0, h0⟩ := hint 0 trivial
  obtain ⟨t1, h1⟩ := hint 1 trivial
  have hrow := (hr 0).1 1 rfl
  have hrow2 := (hr 0).2 1 rfl
  rw [p6cx_act] at hrow hrow2
  have hl := (hb 1).1 0 (by simp [p6cx])
  have hu := (hb 1).2 1 (by simp [p6cx])
  rw [h0, h1] at hrow hrow2
  rw [h1] at hl hu ⊢
  have e : ((2 * t0 + t1 : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; grind
  have e' := Rat.intCast_inj.mp e
  have l' : ((0 : Int) : Rat) ≤ ((t1 : Int) : Rat) := by push_cast; exact hl
  have u' : ((t1 : Int) : Rat) ≤ ((1 : Int) : Rat) := by push_cast; exact hu
  have l'' := Rat.intCast_le_intCast.mp l'
  have u'' := Rat.intCast_le_intCast.mp u'
  have : t1 = 1 := by omega
  subst this; simp

/-- G2 (e): every hypothesis of P6 but `¬ I j` holds (column 0 free, in an equality row,
    alone in its column); the reduced problem has the mixed-integer optimum z = 0 of cost 0;
    its expansion puts x₀ = 1/2, not a mixed-integer point of P; P's true optimum is (0, 1),
    and every mixed-integer point of P costs more than the reduced optimum plus K. -/
theorem p6_integer_counterexample :
    p6cx.rl 0 = some 1 ∧ p6cx.ru 0 = some 1 ∧ p6cx.A 0 0 ≠ 0 ∧
    (∀ r : Fin 1, r ≠ 0 → p6cx.A r 0 = 0) ∧ allCols2 0 ∧
    p6cx.xl 0 = none ∧ p6cx.xu 0 = none ∧
    MOptimal (elimP6 p6cx 0 0) allCols2 zero2 ∧
    v6 p6cx 0 0 1 zero2 = 1/2 ∧
    ¬ MFeasible p6cx allCols2 (setv zero2 0 (v6 p6cx 0 0 1 zero2)) ∧
    MOptimal p6cx allCols2 pt01 ∧
    (∀ x, MFeasible p6cx allCols2 x →
      obj (elimP6 p6cx 0 0) zero2 + p6cx.c 0 * 1 / p6cx.A 0 0 < obj p6cx x) := by
  have hv : v6 p6cx 0 0 1 zero2 = 1/2 := by
    simp [v6, dot, sumN, zero2, p6cx]; grind
  refine ⟨rfl, rfl, by simp [p6cx], fun r hr => absurd (fin1_eq r) hr, trivial, rfl, rfl,
    ⟨⟨⟨fun r => ?_, fun k => ?_⟩, fun k _ => ⟨0, by simp [zero2]⟩⟩, fun z hz => ?_⟩,
    hv, ?_, ⟨⟨⟨fun r => ?_, fun k => ?_⟩, fun k _ => ?_⟩, fun z hz => ?_⟩, fun x hx => ?_⟩
  · rw [fin1_eq r]
    exact ⟨fun l hl => by simp [elimP6] at hl, fun u hu => by simp [elimP6] at hu⟩
  · rcases fin2_cases k with rfl | rfl
    · exact ⟨fun l hl => by simp [elimP6] at hl, fun u hu => by simp [elimP6] at hu⟩
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · simp [elimP6, p6cx] at hl; subst hl; simp [zero2]
      · simp [elimP6, p6cx] at hu; subst hu; simp [zero2] <;> grind
  · rw [p6cx_red_obj, p6cx_red_obj]
    have := (hz.1.2 1).1 0 (by simp [elimP6, p6cx])
    simp [zero2]; exact this
  · rw [hv]; rintro ⟨_, hint⟩
    obtain ⟨t, ht⟩ := hint 0 trivial
    exact half_not_integer ⟨t, by rw [← ht, setv_self]⟩
  · rw [fin1_eq r, p6cx_act]
    exact ⟨fun l hl => (by simp [p6cx] at hl; subst hl; simp [pt01] <;> grind),
      fun u hu => (by simp [p6cx] at hu; subst hu; simp [pt01] <;> grind)⟩
  · rcases fin2_cases k with rfl | rfl
    · exact ⟨fun l hl => by simp [p6cx] at hl, fun u hu => by simp [p6cx] at hu⟩
    · refine ⟨fun l hl => ?_, fun u hu => ?_⟩
      · simp [p6cx] at hl; subst hl; simp [pt01] <;> grind
      · simp [p6cx] at hu; subst hu; simp [pt01]
  · rcases fin2_cases k with rfl | rfl
    · exact ⟨0, by simp [pt01]⟩
    · exact ⟨1, by simp [pt01]⟩
  · rw [p6cx_obj, p6cx_obj, p6cx_points z hz]; simp [pt01]
  · rw [p6cx_red_obj, p6cx_obj, p6cx_points x hx]; simp [zero2, p6cx] <;> grind

/-! ## G4. An integer column leaves only at an integral value -/

/-- G4 (a): an integer column fixed at a non-integer v: no mixed-integer point. -/
theorem fixed_fractional_no_mfeasible (P : LP m n) (I : Fin n → Prop) (j : Fin n) (v : Rat)
    (hI : I j) (hl : P.xl j = some v) (hu : P.xu j = some v) (hv : ¬ ∃ z : Int, v = z) :
    ¬ ∃ x, MFeasible P I x := by
  rintro ⟨x, ⟨_, hb⟩, hint⟩
  obtain ⟨z, hz⟩ := hint j hI
  have h1 := (hb j).1 v hl
  have h2 := (hb j).2 v hu
  exact hv ⟨z, by rw [← hz]; grind⟩

theorem abs_mul (u v : Rat) : Rat.abs (u * v) = Rat.abs u * Rat.abs v := by
  by_cases hu : 0 ≤ u
  · by_cases hv : 0 ≤ v
    · have := Rat.mul_nonneg hu hv
      rw [Rat.abs_of_nonneg this, Rat.abs_of_nonneg hu, Rat.abs_of_nonneg hv]
    · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
      rw [Rat.abs_of_nonpos (show u * v ≤ 0 by grind), Rat.abs_of_nonneg hu,
        Rat.abs_of_nonpos (show v ≤ 0 by grind)]
      grind
  · by_cases hv : 0 ≤ v
    · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
      rw [Rat.abs_of_nonpos (show u * v ≤ 0 by grind), Rat.abs_of_nonpos (show u ≤ 0 by grind),
        Rat.abs_of_nonneg hv]
      grind
    · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
      rw [Rat.abs_of_nonneg (show 0 ≤ u * v by grind), Rat.abs_of_nonpos (show u ≤ 0 by grind),
        Rat.abs_of_nonpos (show v ≤ 0 by grind)]
      grind

theorem abs_le_iff {u c : Rat} : Rat.abs u ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs
  split <;> grind

theorem abs_sub_comm' (a b : Rat) : Rat.abs (a - b) = Rat.abs (b - a) := by
  unfold Rat.abs
  split <;> split <;> grind

/-- The snap moves a scaled entry by at most |coefficient| · τ. -/
theorem snap_scaled (q v w τ : Rat) (hτ : Rat.abs (v - w) ≤ τ) :
    Rat.abs (q * (w - v)) ≤ Rat.abs q * τ := by
  rw [abs_mul, abs_sub_comm']
  exact mul_le_mul_of_nonneg Rat.abs_nonneg hτ

/-- G4 (b), rows: snapping column j from v to an integer w within τ moves row i's activity by
    at most |A_ij| · τ, whatever the other entries. -/
theorem snap_act_bound (P : LP m n) (j : Fin n) (v τ : Rat) (w : Int)
    (hτ : Rat.abs (v - w) ≤ τ) (x : Fin n → Rat) (i : Fin m) :
    Rat.abs (act P (setv x j w) i - act P (setv x j v) i) ≤ Rat.abs (P.A i j) * τ := by
  rw [act_setv, act_setv]
  have e : act P x i + P.A i j * ((w : Rat) - x j) - (act P x i + P.A i j * (v - x j)) =
      P.A i j * ((w : Rat) - v) := by grind
  rw [e]; exact snap_scaled _ _ _ _ hτ

/-- G4 (b), cost: the same for the objective, with |c_j| · τ. -/
theorem snap_obj_bound (P : LP m n) (j : Fin n) (v τ : Rat) (w : Int)
    (hτ : Rat.abs (v - w) ≤ τ) (x : Fin n → Rat) :
    Rat.abs (obj P (setv x j w) - obj P (setv x j v)) ≤ Rat.abs (P.c j) * τ := by
  unfold obj; rw [dot_setv, dot_setv]
  have e : dot P.c x + P.c j * ((w : Rat) - x j) - (dot P.c x + P.c j * (v - x j)) =
      P.c j * ((w : Rat) - v) := by grind
  rw [e]; exact snap_scaled _ _ _ _ hτ

/-- P with column j fixed at v. -/
def fixAt (P : LP m n) (j : Fin n) (v : Rat) : LP m n :=
  { P with xl := fun k => if k = j then some v else P.xl k,
           xu := fun k => if k = j then some v else P.xu k }

/-- G4 (c): a point x feasible for "P with column j fixed at the integer w" gives the point
    `setv x j v` of "P with column j fixed at v", which lies in that problem's box and misses
    each of its rows by at most |A_ij| · τ. -/
theorem snap_row_miss (P : LP m n) (j : Fin n) (v τ : Rat) (w : Int)
    (hτ : Rat.abs (v - w) ≤ τ) (x : Fin n → Rat) (hx : Feasible (fixAt P j w) x) :
    InBox (fixAt P j v) (setv x j v) ∧
    ∀ i, (∀ r, (fixAt P j v).rl i = some r →
            r - Rat.abs (P.A i j) * τ ≤ act (fixAt P j v) (setv x j v) i) ∧
         (∀ u, (fixAt P j v).ru i = some u →
            act (fixAt P j v) (setv x j v) i ≤ u + Rat.abs (P.A i j) * τ) := by
  obtain ⟨hr, hb⟩ := hx
  have hxj : x j = w := by
    have h1 := (hb j).1 w (by simp [fixAt])
    have h2 := (hb j).2 w (by simp [fixAt])
    grind
  have hself : setv x j (w : Rat) = x := by
    funext k; unfold setv; by_cases hk : k = j
    · subst hk; simp [hxj]
    · simp [hk]
  refine ⟨fun k => ?_, fun i => ?_⟩
  · by_cases hk : k = j
    · subst hk; rw [setv_self]
      exact ⟨fun l hl => by simp [fixAt] at hl; subst hl; exact Rat.le_refl,
        fun u hu => by simp [fixAt] at hu; subst hu; exact Rat.le_refl⟩
    · rw [setv_other _ _ _ _ hk]
      have := hb k
      simp only [fixAt, hk, ite_false] at this ⊢
      exact this
  · have hd := snap_act_bound P j v τ w hτ x i
    rw [hself] at hd
    have hd' := (abs_le_iff.mp hd)
    have ea : ∀ y, act (fixAt P j v) y i = act P y i := fun _ => rfl
    have eb : ∀ y, act (fixAt P j w) y i = act P y i := fun _ => rfl
    obtain ⟨h1, h2⟩ := hr i
    rw [eb] at h1 h2
    refine ⟨fun r hrr => ?_, fun u hu => ?_⟩
    · have := h1 r hrr; rw [ea]; grind
    · have := h2 u hu; rw [ea]; grind

/-! ## G3. Rule P8 (two proportional columns merged) beside integer columns -/

/-- P8 merging column k into column j (column k = λ · column j, c_k = λ · c_j): column k
    zeroed (entries, cost) and freed; column j gets the merged bounds `lo`, `hi`; rows and the
    other columns untouched.  The merged column stands for `x_j + λ · x_k`. -/
def mergeP8 (P : LP m n) (j k : Fin n) (lo hi : Option Rat) : LP m n where
  A := fun r => setv (P.A r) k 0
  c := setv P.c k 0
  rl := P.rl
  ru := P.ru
  xl := fun t => if t = k then none else if t = j then lo else P.xl t
  xu := fun t => if t = k then none else if t = j then hi else P.xu t

/-- The expansion: the merged value z_j split by `sp` into (x_j, x_k). -/
def expandP8 (j k : Fin n) (sp : Rat → Rat × Rat) (z : Fin n → Rat) : Fin n → Rat :=
  setv (setv z j (sp (z j)).1) k (sp (z j)).2

/-- The hypotheses of P8, with the two conditions of the LP proof
    (DuplicateColumnsMerge.exact_feasible_iff: (A) `range`, (B) `split`). -/
structure P8Hyp (P : LP m n) (I : Fin n → Prop) (j k : Fin n) (lam : Rat)
    (lo hi : Option Rat) (sp : Rat → Rat × Rat) : Prop where
  ne : j ≠ k
  colA : ∀ r, P.A r k = lam * P.A r j
  colc : P.c k = lam * P.c j
  contj : ¬ I j
  contk : ¬ I k
  range : ∀ a b, Within1 (P.xl j) (P.xu j) a → Within1 (P.xl k) (P.xu k) b →
    Within1 lo hi (a + lam * b)
  split : ∀ w, Within1 lo hi w → Within1 (P.xl j) (P.xu j) (sp w).1 ∧
    Within1 (P.xl k) (P.xu k) (sp w).2 ∧ (sp w).1 + lam * (sp w).2 = w

theorem dot_merge_back (a z : Fin n → Rat) (j k : Fin n) (lam s1 s2 : Rat) (hne : j ≠ k)
    (hak : a k = lam * a j) (hs : s1 + lam * s2 = z j) :
    dot a (setv (setv z j s1) k s2) = dot (setv a k 0) z := by
  rw [dot_setv, dot_setv, dot_setv_left, setv_other _ _ _ _ (fun h => hne h.symm), hak, ← hs]
  grind

theorem dot_merge_fwd (a x : Fin n → Rat) (j k : Fin n) (lam : Rat) (hne : j ≠ k)
    (hak : a k = lam * a j) :
    dot (setv a k 0) (setv x j (x j + lam * x k)) = dot a x := by
  rw [dot_setv, dot_setv_left, setv_other _ _ _ _ hne, hak]
  grind

theorem p8_back (P : LP m n) (I : Fin n → Prop) (j k : Fin n) (lam : Rat) (lo hi : Option Rat)
    (sp : Rat → Rat × Rat) (h : P8Hyp P I j k lam lo hi sp) (z : Fin n → Rat)
    (hz : MFeasible (mergeP8 P j k lo hi) I z) :
    MFeasible P I (expandP8 j k sp z) ∧ obj P (expandP8 j k sp z) = obj (mergeP8 P j k lo hi) z + 0 := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hz
  have hzj : Within1 lo hi (z j) := by
    have := hb j
    have e1 : (mergeP8 P j k lo hi).xl j = lo := by simp [mergeP8, h.ne]
    have e2 : (mergeP8 P j k lo hi).xu j = hi := by simp [mergeP8, h.ne]
    rw [e1, e2] at this; exact this
  obtain ⟨s1, s2, hs⟩ := h.split (z j) hzj
  refine ⟨⟨⟨fun r => ?_, fun t => ?_⟩, ?_⟩, ?_⟩
  · have e : act P (expandP8 j k sp z) r = act (mergeP8 P j k lo hi) z r :=
      dot_merge_back (P.A r) z j k lam _ _ h.ne (h.colA r) hs
    rw [e]; exact hr r
  · by_cases htk : t = k
    · subst htk; unfold expandP8; rw [setv_self]; exact s2
    · by_cases htj : t = j
      · subst htj; unfold expandP8; rw [setv_other _ _ _ _ htk, setv_self]; exact s1
      · unfold expandP8; rw [setv_other _ _ _ _ htk, setv_other _ _ _ _ htj]
        have := hb t
        have e1 : (mergeP8 P j k lo hi).xl t = P.xl t := by simp [mergeP8, htk, htj]
        have e2 : (mergeP8 P j k lo hi).xu t = P.xu t := by simp [mergeP8, htk, htj]
        rw [e1, e2] at this; exact this
  · exact set_continuous I _ k _ h.contk (set_continuous I z j _ h.contj hint)
  · have e : obj P (expandP8 j k sp z) = obj (mergeP8 P j k lo hi) z :=
      dot_merge_back P.c z j k lam _ _ h.ne h.colc hs
    rw [e]; grind

theorem p8_fwd (P : LP m n) (I : Fin n → Prop) (j k : Fin n) (lam : Rat) (lo hi : Option Rat)
    (sp : Rat → Rat × Rat) (h : P8Hyp P I j k lam lo hi sp) (x : Fin n → Rat)
    (hx : MFeasible P I x) :
    MFeasible (mergeP8 P j k lo hi) I (setv x j (x j + lam * x k)) ∧
    obj (mergeP8 P j k lo hi) (setv x j (x j + lam * x k)) = obj P x := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hx
  refine ⟨⟨⟨fun r => ?_, fun t => ?_⟩, set_continuous I x j _ h.contj hint⟩, ?_⟩
  · have e : act (mergeP8 P j k lo hi) (setv x j (x j + lam * x k)) r = act P x r :=
      dot_merge_fwd (P.A r) x j k lam h.ne (h.colA r)
    rw [e]; exact hr r
  · by_cases htk : t = k
    · subst htk
      exact ⟨fun l hl => by simp [mergeP8] at hl, fun u hu => by simp [mergeP8] at hu⟩
    · by_cases htj : t = j
      · subst htj
        rw [setv_self]
        have := h.range _ _ (hb t) (hb k)
        have e1 : (mergeP8 P t k lo hi).xl t = lo := by simp [mergeP8, h.ne]
        have e2 : (mergeP8 P t k lo hi).xu t = hi := by simp [mergeP8, h.ne]
        show Within1 ((mergeP8 P t k lo hi).xl t) ((mergeP8 P t k lo hi).xu t) _
        rw [e1, e2]; exact this
      · rw [setv_other _ _ _ _ htj]
        have e1 : (mergeP8 P j k lo hi).xl t = P.xl t := by simp [mergeP8, htk, htj]
        have e2 : (mergeP8 P j k lo hi).xu t = P.xu t := by simp [mergeP8, htk, htj]
        show Within1 ((mergeP8 P j k lo hi).xl t) ((mergeP8 P j k lo hi).xu t) _
        rw [e1, e2]; exact hb t
  · exact dot_merge_fwd P.c x j k lam h.ne h.colc

/-- G3: j, k continuous (the other columns integer or not, untouched): the split of a
    mixed-integer optimum (point) of the merged problem is a mixed-integer optimum (point) of
    P, and the two have optima (points) together. -/
theorem p8_expands (P : LP m n) (I : Fin n → Prop) (j k : Fin n) (lam : Rat)
    (lo hi : Option Rat) (sp : Rat → Rat × Rat) (h : P8Hyp P I j k lam lo hi sp) :
    Expands P (mergeP8 P j k lo hi) I I (expandP8 j k sp) ∧
    ((∃ x, MOptimal P I x) ↔ (∃ z, MOptimal (mergeP8 P j k lo hi) I z)) ∧
    ((∃ x, MFeasible P I x) ↔ (∃ z, MFeasible (mergeP8 P j k lo hi) I z)) :=
  expands_of_back_and_forth P (mergeP8 P j k lo hi) I I (expandP8 j k sp) 0
    (fun z hz => p8_back P I j k lam lo hi sp h z hz)
    (fun x hx => ⟨_, (p8_fwd P I j k lam lo hi sp h x hx).1, by
      rw [(p8_fwd P I j k lam lo hi sp h x hx).2]; grind⟩)

theorem le_of_mul_le_mul_pos {d a b : Rat} (hd : 0 < d) (h : d * a ≤ d * b) : a ≤ b := by
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos hd (show 0 < a - b by grind)
  grind

theorem within_some (l u t : Rat) : Within1 (some l) (some u) t ↔ l ≤ t ∧ t ≤ u :=
  ⟨fun h => ⟨h.1 l rfl, h.2 u rfl⟩,
   fun h => ⟨fun l' hl => by cases hl; exact h.1, fun u' hu => by cases hu; exact h.2⟩⟩

/-- The split of DuplicateColumnsMerge.hB_pos (λ > 0): x_k at its lower bound while x_j fits,
    else x_j at its upper bound. -/
def splitPos (lam uj lk : Rat) (w : Rat) : Rat × Rat :=
  if w - lam * lk ≤ uj then (w - lam * lk, lk) else (uj, (w - uj) / lam)

/-- G3 for λ > 0 and four finite bounds, merged bounds [lj + λ·lk, uj + λ·uk], split
    `splitPos`. -/
theorem p8_expands_pos (P : LP m n) (I : Fin n → Prop) (j k : Fin n) (lam lj uj lk uk : Rat)
    (hne : j ≠ k) (hA : ∀ r, P.A r k = lam * P.A r j) (hc : P.c k = lam * P.c j)
    (hIj : ¬ I j) (hIk : ¬ I k) (hl : 0 < lam)
    (hxlj : P.xl j = some lj) (hxuj : P.xu j = some uj)
    (hxlk : P.xl k = some lk) (hxuk : P.xu k = some uk) (hj : lj ≤ uj) (hk : lk ≤ uk) :
    Expands P (mergeP8 P j k (some (lj + lam * lk)) (some (uj + lam * uk))) I I
      (expandP8 j k (splitPos lam uj lk)) ∧
    ((∃ x, MOptimal P I x) ↔
      (∃ z, MOptimal (mergeP8 P j k (some (lj + lam * lk)) (some (uj + lam * uk))) I z)) := by
  have h : P8Hyp P I j k lam (some (lj + lam * lk)) (some (uj + lam * uk)) (splitPos lam uj lk) := by
    refine ⟨hne, hA, hc, hIj, hIk, fun a b ha hb => ?_, fun w hw => ?_⟩
    · rw [hxlj, hxuj, within_some] at ha
      rw [hxlk, hxuk, within_some] at hb
      rw [within_some]
      have h1 := mul_le_mul_of_nonneg (Rat.le_of_lt hl) hb.1
      have h2 := mul_le_mul_of_nonneg (Rat.le_of_lt hl) hb.2
      grind
    · rw [within_some] at hw
      rw [hxlj, hxuj, hxlk, hxuk, within_some, within_some]
      unfold splitPos
      by_cases hc' : w - lam * lk ≤ uj
      · simp only [hc', ite_true]
        grind
      · simp only [hc', ite_false]
        have e : lam * ((w - uj) / lam) = w - uj := by grind
        refine ⟨⟨hj, Rat.le_refl⟩, ⟨?_, ?_⟩, by grind⟩
        · exact le_of_mul_le_mul_pos hl (by grind)
        · exact le_of_mul_le_mul_pos hl (by grind)
  have := p8_expands P I j k lam _ _ _ h
  exact ⟨this.1, this.2.1⟩

/-! ### G3, where it stops: integer columns merged -/

theorem int01 (q : Rat) (h : ∃ t : Int, q = t) (h0 : 0 ≤ q) (h1 : q ≤ 1) : q = 0 ∨ q = 1 := by
  obtain ⟨t, rfl⟩ := h
  have l' : ((0 : Int) : Rat) ≤ ((t : Int) : Rat) := by push_cast; exact h0
  have u' : ((t : Int) : Rat) ≤ ((1 : Int) : Rat) := by push_cast; exact h1
  have l'' := Rat.intCast_le_intCast.mp l'
  have u'' := Rat.intCast_le_intCast.mp u'
  have : t = 0 ∨ t = 1 := by omega
  rcases this with rfl | rfl
  · exact Or.inl (by simp)
  · exact Or.inr (by simp)

/-- Both columns integer in [0, 1], λ = 3: row x₀ + 3·x₁ ≤ 2, min −x₀ − 3·x₁. -/
def p8a : LP 1 2 where
  A := fun _ t => if t = 0 then 1 else 3
  c := fun t => if t = 0 then -1 else -3
  rl := fun _ => none
  ru := fun _ => some 2
  xl := fun _ => some 0
  xu := fun _ => some 1

def w2 : Fin 2 → Rat := fun t => if t = 0 then 2 else 0

def pt10 : Fin 2 → Rat := fun t => if t = 0 then 1 else 0

theorem p8a_act (x : Fin 2 → Rat) (i : Fin 1) : act p8a x i = x 0 + 3 * x 1 := by
  simp [act, dot, sumN, p8a]; grind

theorem p8a_obj (x : Fin 2 → Rat) : obj p8a x = -x 0 - 3 * x 1 := by
  simp [obj, dot, sumN, p8a]; grind

theorem p8a_m_act (lo hi : Option Rat) (x : Fin 2 → Rat) (i : Fin 1) :
    act (mergeP8 p8a 0 1 lo hi) x i = x 0 := by
  simp [act, dot, sumN, mergeP8, p8a, setv]; grind

theorem p8a_m_obj (lo hi : Option Rat) (x : Fin 2 → Rat) :
    obj (mergeP8 p8a 0 1 lo hi) x = -x 0 := by
  simp [obj, dot, sumN, mergeP8, p8a, setv]; grind

theorem p8a_points (x : Fin 2 → Rat) (hx : MFeasible p8a allCols2 x) : -1 ≤ obj p8a x := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hx
  have hrow := (hr 0).2 2 rfl
  rw [p8a_act] at hrow
  rw [p8a_obj]
  rcases int01 (x 0) (hint 0 trivial) ((hb 0).1 0 rfl) ((hb 0).2 1 rfl) with h0 | h0 <;>
  rcases int01 (x 1) (hint 1 trivial) ((hb 1).1 0 rfl) ((hb 1).2 1 rfl) with h1 | h1 <;>
  grind

/-- G3 is FALSE for two integer columns: (i) P8's hypotheses hold with λ = 3 (column 1 =
    3 · column 0, c₁ = 3·c₀, the range [0, 4] contains x₀ + 3·x₁); (ii) the merged problem,
    merged column integer in [0, 4], has the mixed-integer optimum w = 2 (cost −2); (iii) no
    integral pair of the boxes splits 2; (iv) P's optimum is (1, 0) at cost −1, and every
    mixed-integer point of P costs more than the merged optimum. -/
theorem p8_both_integer_counterexample :
    (∀ r, p8a.A r 1 = 3 * p8a.A r 0) ∧ p8a.c 1 = 3 * p8a.c 0 ∧
    (∀ a b, Within1 (p8a.xl 0) (p8a.xu 0) a → Within1 (p8a.xl 1) (p8a.xu 1) b →
      Within1 (some 0) (some 4) (a + 3 * b)) ∧
    MOptimal (mergeP8 p8a 0 1 (some 0) (some 4)) allCols2 w2 ∧
    (∀ a b, Within1 (p8a.xl 0) (p8a.xu 0) a → Within1 (p8a.xl 1) (p8a.xu 1) b →
      (∃ t : Int, a = t) → (∃ t : Int, b = t) → a + 3 * b ≠ w2 0) ∧
    MOptimal p8a allCols2 pt10 ∧
    (∀ x, MFeasible p8a allCols2 x → obj (mergeP8 p8a 0 1 (some 0) (some 4)) w2 < obj p8a x) := by
  refine ⟨fun r => by simp [p8a], by simp [p8a]; grind, fun a b ha hb => ?_,
    ⟨⟨⟨fun r => ?_, fun t => ?_⟩, fun t _ => ?_⟩, fun z hz => ?_⟩,
    fun a b ha hb hia hib => ?_, ⟨⟨⟨fun r => ?_, fun t => ?_⟩, fun t _ => ?_⟩, fun z hz => ?_⟩,
    fun x hx => ?_⟩
  · have h1 := ha.1 0 rfl; have h2 := ha.2 1 rfl; have h3 := hb.1 0 rfl; have h4 := hb.2 1 rfl
    rw [within_some]; grind
  · rw [p8a_m_act]
    exact ⟨fun l hl => by simp [mergeP8, p8a] at hl,
      fun u hu => by simp [mergeP8, p8a] at hu; subst hu; simp [w2]⟩
  · rcases fin2_cases t with rfl | rfl
    · exact ⟨fun l hl => by simp [mergeP8] at hl; subst hl; simp [w2] <;> grind,
        fun u hu => by simp [mergeP8] at hu; subst hu; simp [w2] <;> grind⟩
    · exact ⟨fun l hl => by simp [mergeP8] at hl, fun u hu => by simp [mergeP8] at hu⟩
  · rcases fin2_cases t with rfl | rfl
    · exact ⟨2, by simp [w2]⟩
    · exact ⟨0, by simp [w2]⟩
  · rw [p8a_m_obj, p8a_m_obj]
    have := (hz.1.1 0).2 2 (by simp [mergeP8, p8a])
    rw [p8a_m_act] at this
    simp [w2]; grind
  · rcases int01 a hia (ha.1 0 rfl) (ha.2 1 rfl) with h0 | h0 <;>
    rcases int01 b hib (hb.1 0 rfl) (hb.2 1 rfl) with h1 | h1 <;>
    · simp [w2]; grind
  · rw [fin1_eq r, p8a_act]
    exact ⟨fun l hl => by simp [p8a] at hl,
      fun u hu => by simp [p8a] at hu; subst hu; simp [pt10] <;> grind⟩
  · exact ⟨fun l hl => by simp [p8a] at hl; subst hl; rcases fin2_cases t with rfl | rfl <;>
        simp [pt10] <;> grind,
      fun u hu => by simp [p8a] at hu; subst hu; rcases fin2_cases t with rfl | rfl <;>
        simp [pt10] <;> grind⟩
  · rcases fin2_cases t with rfl | rfl
    · exact ⟨1, by simp [pt10]⟩
    · exact ⟨0, by simp [pt10]⟩
  · have := p8a_points z hz
    have hv : obj p8a pt10 = -1 := by rw [p8a_obj]; simp [pt10] <;> grind
    rw [hv]; exact this
  · have := p8a_points x hx
    rw [p8a_m_obj]; simp [w2]; grind

theorem le_quarter (b : Rat) (h : b ≤ 1/4) : 4 * b ≤ 1 := by
  have := mul_le_mul_of_nonneg (show (0:Rat) ≤ 4 by grind) h
  have e : (4:Rat) * (1/4) = 1 := by grind
  grind

/-- One column integer, one continuous, λ = 1: x₀ integer in [0, 1], x₁ continuous in
    [0, 1/4], row x₀ + x₁ ≤ 1/2, min −x₀ − x₁. -/
def p8b : LP 1 2 where
  A := fun _ _ => 1
  c := fun _ => -1
  rl := fun _ => none
  ru := fun _ => some (1/2)
  xl := fun _ => some 0
  xu := fun t => if t = 0 then some 1 else some (1/4)

def int0 : Fin 2 → Prop := fun t => t = 0

def noInt : Fin 2 → Prop := fun _ => False

def wh : Fin 2 → Rat := fun t => if t = 0 then 1/2 else 0

def pt0q : Fin 2 → Rat := fun t => if t = 0 then 0 else 1/4

theorem p8b_act (x : Fin 2 → Rat) (i : Fin 1) : act p8b x i = x 0 + x 1 := by
  simp [act, dot, sumN, p8b]; grind

theorem p8b_obj (x : Fin 2 → Rat) : obj p8b x = -x 0 - x 1 := by
  simp [obj, dot, sumN, p8b]; grind

theorem p8b_m_act (lo hi : Option Rat) (x : Fin 2 → Rat) (i : Fin 1) :
    act (mergeP8 p8b 0 1 lo hi) x i = x 0 := by
  simp [act, dot, sumN, mergeP8, p8b, setv]; grind

theorem p8b_m_obj (lo hi : Option Rat) (x : Fin 2 → Rat) :
    obj (mergeP8 p8b 0 1 lo hi) x = -x 0 := by
  simp [obj, dot, sumN, mergeP8, p8b, setv]; grind

theorem p8b_points (x : Fin 2 → Rat) (hx : MFeasible p8b int0 x) : -1/4 ≤ obj p8b x := by
  obtain ⟨⟨hr, hb⟩, hint⟩ := hx
  have hrow := (hr 0).2 (1/2) rfl
  rw [p8b_act] at hrow
  rw [p8b_obj]
  have l1 := (hb 1).1 0 rfl
  have u1 := (hb 1).2 (1/4) (by simp [p8b])
  rcases int01 (x 0) (hint 0 rfl) ((hb 0).1 0 rfl) ((hb 0).2 1 (by simp [p8b])) with h0 | h0 <;>
  grind

/-- G3 is FALSE for one integer and one continuous column: (i) P8's hypotheses hold with
    λ = 1 (range [0, 5/4]); (ii) the merged problem, merged column continuous in [0, 5/4], has
    the optimum w = 1/2 (cost −1/2); (iii) no pair with x₀ integral splits 1/2 (the values of
    x₀ + x₁ are [0, 1/4] ∪ [1, 5/4]); (iv) P's optimum is (0, 1/4) at cost −1/4, and every
    mixed-integer point of P costs more than the merged optimum. -/
theorem p8_mixed_counterexample :
    (∀ r, p8b.A r 1 = 1 * p8b.A r 0) ∧ p8b.c 1 = 1 * p8b.c 0 ∧ int0 0 ∧ ¬ int0 1 ∧
    (∀ a b, Within1 (p8b.xl 0) (p8b.xu 0) a → Within1 (p8b.xl 1) (p8b.xu 1) b →
      Within1 (some 0) (some (5/4)) (a + 1 * b)) ∧
    MOptimal (mergeP8 p8b 0 1 (some 0) (some (5/4))) noInt wh ∧
    (∀ a b, Within1 (p8b.xl 0) (p8b.xu 0) a → Within1 (p8b.xl 1) (p8b.xu 1) b →
      (∃ t : Int, a = t) → a + 1 * b ≠ wh 0) ∧
    MOptimal p8b int0 pt0q ∧
    (∀ x, MFeasible p8b int0 x →
      obj (mergeP8 p8b 0 1 (some 0) (some (5/4))) wh < obj p8b x) := by
  refine ⟨fun r => by simp [p8b], by simp [p8b], rfl, by simp [int0], fun a b ha hb => ?_,
    ⟨⟨⟨fun r => ?_, fun t => ?_⟩, fun t ht => ?_⟩, fun z hz => ?_⟩,
    fun a b ha hb hia => ?_, ⟨⟨⟨fun r => ?_, fun t => ?_⟩, fun t ht => ?_⟩, fun z hz => ?_⟩,
    fun x hx => ?_⟩
  · have h1 := ha.1 0 rfl; have h2 := ha.2 1 (by simp [p8b]); have h3 := hb.1 0 rfl
    have h4 := hb.2 (1/4) (by simp [p8b])
    rw [within_some]; grind
  · rw [p8b_m_act]
    exact ⟨fun l hl => by simp [mergeP8, p8b] at hl,
      fun u hu => by simp [mergeP8, p8b] at hu; subst hu; simp [wh]⟩
  · rcases fin2_cases t with rfl | rfl
    · exact ⟨fun l hl => by simp [mergeP8] at hl; subst hl; simp [wh] <;> grind,
        fun u hu => by simp [mergeP8] at hu; subst hu; simp [wh] <;> grind⟩
    · exact ⟨fun l hl => by simp [mergeP8] at hl, fun u hu => by simp [mergeP8] at hu⟩
  · exact absurd ht id
  · rw [p8b_m_obj, p8b_m_obj]
    have := (hz.1.1 0).2 (1/2) (by simp [mergeP8, p8b])
    rw [p8b_m_act] at this
    simp [wh]; grind
  · have h3 := hb.1 0 rfl
    have h4 := hb.2 (1/4) (by simp [p8b])
    have hw : wh 0 = 1/2 := by simp [wh]
    rw [hw]
    have q := le_quarter b h4
    rcases int01 a hia (ha.1 0 rfl) (ha.2 1 (by simp [p8b])) with h0 | h0
    · intro h; have e : 2 * b = 1 := by grind
      grind
    · intro h; have e : 2 * b = -1 := by grind
      grind
  · rw [fin1_eq r, p8b_act]
    exact ⟨fun l hl => by simp [p8b] at hl,
      fun u hu => by simp [p8b] at hu; subst hu; simp [pt0q] <;> grind⟩
  · rcases fin2_cases t with rfl | rfl
    · exact ⟨fun l hl => by simp [p8b] at hl; subst hl; simp [pt0q],
        fun u hu => by simp [p8b] at hu; subst hu; simp [pt0q] <;> grind⟩
    · exact ⟨fun l hl => by simp [p8b] at hl; subst hl; simp [pt0q] <;> grind,
        fun u hu => by simp [p8b] at hu; subst hu; simp [pt0q]⟩
  · have : t = 0 := ht
    subst this; exact ⟨0, by simp [pt0q]⟩
  · have := p8b_points z hz
    have hv : obj p8b pt0q = -1/4 := by rw [p8b_obj]; simp [pt0q] <;> grind
    rw [hv]; exact this
  · have := p8b_points x hx
    rw [p8b_m_obj]; simp [wh]; grind

end MILPReduction

#print axioms MILPReduction.g1_same_relaxation
#print axioms MILPReduction.g1_relax_rows
#print axioms MILPReduction.expands_of_back_and_forth
#print axioms MILPReduction.expands_refl
#print axioms MILPReduction.expands_trans
#print axioms MILPReduction.opt_exists_trans
#print axioms MILPReduction.expansion_integral
#print axioms MILPReduction.set_continuous
#print axioms MILPReduction.p6_back
#print axioms MILPReduction.p6_back_free
#print axioms MILPReduction.p6_fwd
#print axioms MILPReduction.p6_expands_of_implied
#print axioms MILPReduction.p6_expands_free
#print axioms MILPReduction.p6_expands_implied_feasible
#print axioms MILPReduction.p6_expands_implied_box
#print axioms MILPReduction.p6_integer_counterexample
#print axioms MILPReduction.fixed_fractional_no_mfeasible
#print axioms MILPReduction.snap_act_bound
#print axioms MILPReduction.snap_obj_bound
#print axioms MILPReduction.snap_row_miss
#print axioms MILPReduction.p8_back
#print axioms MILPReduction.p8_fwd
#print axioms MILPReduction.p8_expands
#print axioms MILPReduction.p8_expands_pos
#print axioms MILPReduction.p8_both_integer_counterexample
#print axioms MILPReduction.p8_mixed_counterexample
