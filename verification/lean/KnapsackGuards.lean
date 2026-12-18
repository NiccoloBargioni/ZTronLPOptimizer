/-
  KnapsackGuards.lean — the two guards of fix cycle 1 of the closing review of group CUT-09
  (2026-12-17): the guard (B) of `KnapsackCoverCuts.Margin.init` and the guard on the
  magnitude in `IncumbentRule.admits`.

  G1.  The margin of `admittedKnapsackRow` (T10 of KnapsackTolerance.lean) takes a binary at
  exactly 0 or 1 at an admitted point.  The search admits a column with bounds 0 and 1 when
  `v ≥ fl(0 − fl(f + fl(r·|0|)))` and `v ≤ fl(1 + fl(f + fl(r·|1|)))`, the oracle when
  `fl(0 − v) ≤ f₀` and `fl(v − 1) ≤ f₀`.  With T at least the search's tolerance at the
  bound 1 and at least f₀, and `up(1 + T) < 2`, every admitted v has −1 < v < 2: an integral
  one is 0 or 1.
  G2.  The old guard `T < 1` does not give it: T = 1 − 2⁻⁵³ is below 1, and 1 + T rounded to
  nearest, ties to even, is 2, so the search admits a binary at 2.
  G3.  If the magnitude as computed does not overflow, neither does the activity as computed:
  each computed partial sum of the activity is at most the corresponding computed partial sum
  of the magnitudes in size, and each exact sum the activity rounds is at most the one the
  magnitude rounds in size; so where no exact sum of the magnitude reaches the overflow
  threshold Ω, none of the activity does.

  The facts about rounding, as hypotheses (the style of T10 of KnapsackTolerance.lean: `rn`
  is rounding to nearest, `up` rounding upward, functions on `Rat`; each theorem states the
  instances it uses):
  * (R1) rounding to nearest is monotone: `x ≤ y → rn x ≤ rn y`;
  * (R2) rounding to nearest is not above rounding upward: `rn x ≤ up x`;
  * (R3) whole numbers are doubles, and rounding leaves a double alone: `rn k = k` for the
    whole numbers used (0, 1, 2);
  * (R4) G1 only: T is a double (the code's `columnTolerance(of: 1, …)`), so −T is one:
    `rn (−T) = −T`;
  * (R5) G3 only: rounding to nearest is symmetric, `rn (−x) = −rn x` (true of rounding to
    nearest, ties to even; false of directed rounding);
  * (Ω) G3 only: a computed sum is finite exactly where the exact sum it rounds is below Ω
    in size (Ω = 2¹⁰²⁴ − 2⁹⁷⁰ for rounding to nearest); a computed magnitude that is finite
    had no step at or above Ω (an infinite step stays infinite: ∞ + a ≥ 0 is ∞), and its
    terms are finite (an infinite term makes it infinite).
  G2 assumes nothing: it computes rounding to nearest, ties to even, on the multiples of
  2⁻⁵², which on [1, 2] are the doubles (52 bits of fraction).

  Self-contained; core Lean only (no Mathlib, no `sorry`); everything over `Rat`.  Check with
  the 4.36.0 binary:  lean KnapsackGuards.lean
-/

namespace KnapsackGuards

/-! # Copied (KnapsackTolerance.lean) -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind
theorem qabs_of_nonneg {x : Rat} (h : 0 ≤ x) : qabs x = x := by unfold qabs; split <;> grind
theorem qabs_of_nonpos {x : Rat} (h : x ≤ 0) : qabs x = -x := by unfold qabs; split <;> grind
theorem qabs_add_le (x y : Rat) : qabs (x + y) ≤ qabs x + qabs y := by
  unfold qabs; split <;> split <;> split <;> grind

/-! # G1: the guard `up(1 + T) < 2` keeps a binary at 0 or 1 -/

/-- The guard gives `T < 1` (R1, R2 at 1 + T, R3 at 2). -/
theorem G1_below_one (rn up : Rat → Rat) (T : Rat)
    (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y) (h2 : rn 2 = 2)
    (hup : rn (1 + T) ≤ up (1 + T)) (hguard : up (1 + T) < 2) : T < 1 := by
  apply Classical.byContradiction
  intro h
  have := hmono 2 (1 + T) (by grind)
  grind

/-- **G1 (the search's column).** A column with bounds 0 and 1 that the search admits,
`fl(0 − fl(f + fl(r·|0|))) ≤ v ≤ fl(1 + fl(f + fl(r·|1|)))`, with T at least the search's
tolerance at the bound 1 and `up(1 + T) < 2`: −1 < v < 2. -/
theorem G1_search (rn up : Rat → Rat) (f r T v : Rat)
    (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (h0 : rn 0 = 0) (h2 : rn 2 = 2) (hTd : rn (-T) = -T) (hr : 0 ≤ r)
    (hT : rn (f + rn (r * qabs 1)) ≤ T)
    (hup : rn (1 + T) ≤ up (1 + T)) (hguard : up (1 + T) < 2)
    (hlow : rn (0 - rn (f + rn (r * qabs 0))) ≤ v)
    (hhigh : v ≤ rn (1 + rn (f + rn (r * qabs 1)))) :
    -1 < v ∧ v < 2 := by
  have hT1 := G1_below_one rn up T hmono h2 hup hguard
  have q0 : qabs 0 = 0 := qabs_of_nonneg (by decide)
  have q1 : qabs 1 = 1 := qabs_of_nonneg (by decide)
  rw [q0] at hlow
  rw [q1] at hT hhigh
  have hr0 : r * 0 = 0 := by grind
  rw [hr0, h0] at hlow
  -- the upper side: rn(1 + t₁) ≤ rn(1 + T) ≤ up(1 + T) < 2
  have u1 := hmono (1 + rn (f + rn (r * 1))) (1 + T) (by grind)
  -- the lower side: t₀ = rn(f + 0) ≤ rn(f + rn r) = t₁ ≤ T, and rn(0 − t₀) ≥ rn(−T) = −T
  have rr := hmono 0 (r * 1) (by grind)
  rw [h0] at rr
  have t01 := hmono (f + 0) (f + rn (r * 1)) (by grind)
  have l1 := hmono (-T) (0 - rn (f + 0)) (by grind)
  rw [hTd] at l1
  constructor <;> grind

/-- **G1 (the oracle's column).** A column with bounds 0 and 1 that the oracle admits,
`fl(0 − v) ≤ f₀` and `fl(v − 1) ≤ f₀`, with `f₀ ≤ T` and `up(1 + T) < 2`: −1 < v < 2. -/
theorem G1_oracle (rn up : Rat → Rat) (f0 T v : Rat)
    (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y) (h1 : rn 1 = 1) (h2 : rn 2 = 2)
    (hf0 : f0 ≤ T) (hup : rn (1 + T) ≤ up (1 + T)) (hguard : up (1 + T) < 2)
    (hlow : rn (0 - v) ≤ f0) (hhigh : rn (v - 1) ≤ f0) :
    -1 < v ∧ v < 2 := by
  have hT1 := G1_below_one rn up T hmono h2 hup hguard
  constructor
  · apply Classical.byContradiction
    intro h
    have := hmono 1 (0 - v) (by grind)
    grind
  · apply Classical.byContradiction
    intro h
    have := hmono 1 (v - 1) (by grind)
    grind

/-- An integral value strictly between −1 and 2 is 0 or 1. -/
theorem G1_integral (k : Int) (h : -1 < (k : Rat) ∧ (k : Rat) < 2) : k = 0 ∨ k = 1 := by
  have a : ((-1 : Int) : Rat) < (k : Rat) := by
    have : ((-1 : Int) : Rat) = -1 := by decide
    rw [this]; exact h.1
  have b : (k : Rat) < ((2 : Int) : Rat) := by
    have : ((2 : Int) : Rat) = 2 := by decide
    rw [this]; exact h.2
  have a' := Rat.intCast_lt_intCast.mp a
  have b' := Rat.intCast_lt_intCast.mp b
  omega

/-- **G1 (both rules, integral).** An integral value the search or the oracle admits for a
column with bounds 0 and 1, under the guard, is 0 or 1. -/
theorem G1_binary (rn up : Rat → Rat) (f r f0 T : Rat) (k : Int)
    (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (h0 : rn 0 = 0) (h1 : rn 1 = 1) (h2 : rn 2 = 2) (hTd : rn (-T) = -T) (hr : 0 ≤ r)
    (hT : rn (f + rn (r * qabs 1)) ≤ T) (hf0 : f0 ≤ T)
    (hup : rn (1 + T) ≤ up (1 + T)) (hguard : up (1 + T) < 2)
    (hadm : (rn (0 - rn (f + rn (r * qabs 0))) ≤ (k : Rat) ∧
              (k : Rat) ≤ rn (1 + rn (f + rn (r * qabs 1)))) ∨
            (rn (0 - (k : Rat)) ≤ f0 ∧ rn ((k : Rat) - 1) ≤ f0)) :
    k = 0 ∨ k = 1 := by
  rcases hadm with ⟨l, u⟩ | ⟨l, u⟩
  · exact G1_integral k (G1_search rn up f r T k hmono h0 h2 hTd hr hT hup hguard l u)
  · exact G1_integral k (G1_oracle rn up f0 T k hmono h1 h2 hf0 hup hguard l u)

/-- **G1 (the T of the code).** The code's T, `max(up(f + up′(r·|1|)), f₀′)`, each operation
rounded upward (`Tableau.sumUpward`, `productUpward`), is at least the search's tolerance at
the bound 1 (R1, and R2 for each upward rounding). -/
theorem G1_code_T (rn upS upP : Rat → Rat) (f r o : Rat)
    (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (hS : ∀ x : Rat, rn x ≤ upS x) (hP : ∀ x : Rat, rn x ≤ upP x) :
    rn (f + rn (r * qabs 1)) ≤ max (upS (f + upP (r * qabs 1))) o := by
  have a := hP (r * qabs 1)
  have b := hmono (f + rn (r * qabs 1)) (f + upP (r * qabs 1)) (by grind)
  have c := hS (f + upP (r * qabs 1))
  have d : upS (f + upP (r * qabs 1)) ≤ max (upS (f + upP (r * qabs 1))) o := by
    rw [Rat.max_def]; split <;> grind
  grind

/-! # G2: the old guard `T < 1` does not give G1 -/

/-- Rounding to the nearest multiple of 2⁻⁵², ties to the even multiple: on [1, 2], where
the doubles are the multiples of 2⁻⁵², rounding to nearest, ties to even. -/
def rne52 (x : Rat) : Rat :=
  let q : Rat := x * 4503599627370496
  let k : Int := Rat.floor q
  let d : Rat := q - (k : Rat)
  let m : Int := if d < 1 / 2 then k else if 1 / 2 < d then k + 1 else if k % 2 = 0 then k else k + 1
  (m : Rat) / 4503599627370496

/-- Rounding upward to a multiple of 2⁻⁵²: on [1, 2], rounding upward to a double. -/
def up52 (x : Rat) : Rat := (Rat.ceil (x * 4503599627370496) : Rat) / 4503599627370496

/-- **G2.** T = 1 − 2⁻⁵³ (a double: the multiples of 2⁻⁵³ are the doubles of [1/2, 1)) passes
the old guard, `T < 1`; 1 + T = 2 − 2⁻⁵³ lies in [1, 2], midway between the doubles
2 − 2⁻⁵² and 2, and rounds to nearest, ties to even, to 2 (2 = 2⁵³·2⁻⁵², an even multiple;
2 − 2⁻⁵² = (2⁵³ − 1)·2⁻⁵², an odd one).  So where the search's tolerance at the bound 1 is T,
its threshold `fl(1 + T)` is 2 and it admits a binary at 2, which is integral and neither 0
nor 1.  The new guard refuses T: 1 + T rounded upward is 2, not below 2. -/
theorem G2_old_guard :
    let T : Rat := 1 - 1 / 9007199254740992
    T < 1 ∧ 1 ≤ 1 + T ∧ 1 + T ≤ 2 ∧
    (2 : Rat) - (1 + T) = (1 + T) - (2 - 1 / 4503599627370496) ∧
    rne52 (1 + T) = 2 ∧ (2 : Rat) ≤ rne52 (1 + T) ∧ ((2 : Int) ≠ 0 ∧ (2 : Int) ≠ 1) ∧
    ¬ (up52 (1 + T) < 2) := by
  decide +kernel

/-! # G3: a finite magnitude gives a finite activity -/

/-- The activity as computed: from the running sum `s`, each term `t` added and the sum
rounded, `s ← rn(s + t)`, in the order of the terms. -/
def actC (rn : Rat → Rat) : Rat → List Rat → Rat
  | s, [] => s
  | s, t :: ts => actC rn (rn (s + t)) ts

/-- The magnitude as computed, in the same order: `m ← rn(m + |t|)`. -/
def magC (rn : Rat → Rat) : Rat → List Rat → Rat
  | m, [] => m
  | m, t :: ts => magC rn (rn (m + qabs t)) ts

/-- Every exact sum the activity rounds is below Ω in size: no step overflows (Ω). -/
def actBelow (rn : Rat → Rat) (Ω : Rat) : Rat → List Rat → Prop
  | _, [] => True
  | s, t :: ts => qabs (s + t) < Ω ∧ actBelow rn Ω (rn (s + t)) ts

/-- Every exact sum the magnitude rounds is below Ω: no step overflows (Ω). -/
def magBelow (rn : Rat → Rat) (Ω : Rat) : Rat → List Rat → Prop
  | _, [] => True
  | m, t :: ts => m + qabs t < Ω ∧ magBelow rn Ω (rn (m + qabs t)) ts

/-- A monotone, symmetric rounding (R1, R5) keeps sizes in order:
`|y| ≤ z → |rn y| ≤ rn z`. -/
theorem G3_step (rn : Rat → Rat) (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (hsym : ∀ x : Rat, rn (-x) = -rn x) (y z : Rat) (h : qabs y ≤ z) : qabs (rn y) ≤ rn z := by
  have h00 := hsym 0
  have h0 : rn 0 = 0 := by
    have : (-0 : Rat) = 0 := by decide
    rw [this] at h00; grind
  by_cases hy : 0 ≤ y
  · rw [qabs_of_nonneg hy] at h
    have a := hmono 0 y hy
    rw [h0] at a
    rw [qabs_of_nonneg a]
    exact hmono y z h
  · rw [qabs_of_nonpos (show y ≤ 0 by grind)] at h
    have a := hmono y 0 (by grind)
    rw [h0] at a
    rw [qabs_of_nonpos a, ← hsym y]
    exact hmono (-y) z h

/-- **G3 (the partial sums).** From running sums with `|s| ≤ m`, at every step the exact sum
the activity rounds is at most the one the magnitude rounds in size,
`|s + t| ≤ m + |t|`, and so are the computed sums: `|actC s ts| ≤ magC m ts`. -/
theorem G3_partial (rn : Rat → Rat) (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (hsym : ∀ x : Rat, rn (-x) = -rn x) :
    ∀ (ts : List Rat) (s m : Rat), qabs s ≤ m → qabs (actC rn s ts) ≤ magC rn m ts
  | [], s, m, h => by simp only [actC, magC]; exact h
  | t :: ts, s, m, h => by
    simp only [actC, magC]
    have e : qabs (s + t) ≤ m + qabs t := by
      have := qabs_add_le s t
      grind
    exact G3_partial rn hmono hsym ts _ _ (G3_step rn hmono hsym _ _ e)

/-- **G3 (no overflow).** From running sums with `|s| ≤ m`: where no exact sum of the
magnitude reaches Ω, no exact sum of the activity does in size (by (Ω), the activity as
computed is finite where the magnitude as computed is). -/
theorem G3_no_overflow (rn : Rat → Rat) (Ω : Rat) (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (hsym : ∀ x : Rat, rn (-x) = -rn x) :
    ∀ (ts : List Rat) (s m : Rat), qabs s ≤ m → magBelow rn Ω m ts → actBelow rn Ω s ts
  | [], _, _, _, _ => by simp only [actBelow]
  | t :: ts, s, m, h, hm => by
    simp only [magBelow] at hm
    simp only [actBelow]
    have e : qabs (s + t) ≤ m + qabs t := by
      have := qabs_add_le s t
      grind
    exact ⟨by grind, G3_no_overflow rn Ω hmono hsym ts _ _ (G3_step rn hmono hsym _ _ e) hm.2⟩

/-- **G3 (from 0, as the rule computes).** Both sums start at 0. -/
theorem G3_from_zero (rn : Rat → Rat) (Ω : Rat) (hmono : ∀ x y : Rat, x ≤ y → rn x ≤ rn y)
    (hsym : ∀ x : Rat, rn (-x) = -rn x) (ts : List Rat) :
    qabs (actC rn 0 ts) ≤ magC rn 0 ts ∧ (magBelow rn Ω 0 ts → actBelow rn Ω 0 ts) := by
  have z : qabs 0 ≤ 0 := by rw [qabs_of_nonneg (by decide)]; decide
  exact ⟨G3_partial rn hmono hsym ts 0 0 z, G3_no_overflow rn Ω hmono hsym ts 0 0 z⟩

end KnapsackGuards

#print axioms KnapsackGuards.G1_below_one
#print axioms KnapsackGuards.G1_search
#print axioms KnapsackGuards.G1_oracle
#print axioms KnapsackGuards.G1_integral
#print axioms KnapsackGuards.G1_binary
#print axioms KnapsackGuards.G1_code_T
#print axioms KnapsackGuards.G2_old_guard
#print axioms KnapsackGuards.G3_step
#print axioms KnapsackGuards.G3_partial
#print axioms KnapsackGuards.G3_no_overflow
#print axioms KnapsackGuards.G3_from_zero
