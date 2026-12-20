/-
  FeasibilityJump.lean — exact-arithmetic mathematics behind the jump values of the
  Feasibility Jump heuristic (SPECIFICATION-v0.2.md, group FJ-02, rows FJ-02.1 to FJ-02.5),
  written before the Swift code that rests on it.

  Everything is over `Rat`; there is no floating point and no tolerance.
  Core Lean 4.36.0 only (no Mathlib, no Batteries). Check with the binary itself:
    ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean FeasibilityJump.lean

  The setting. One column with value `v` appears in rows i = 1…k. Row i holds when
  `rl_i ≤ rest_i + a_i·v ≤ ru_i` with `a_i ≠ 0`; a missing side is `none` (−∞ below, +∞ above).
  The row's violation is `viol_i(v) = max(rl_i − (rest_i + a_i·v), (rest_i + a_i·v) − ru_i, 0)`
  (a missing side drops its term), its weight `w_i`. The heuristic minimizes over the column's
  bounds `[l, u]` the function `F(v) = Σ_i w_i·viol_i(v) + ω·c·v`.

  Contents.
  * A  `A_interval` (and `A_pos`, `A_neg`, two instances): the interval of a row.
  * B  `B_viol`, `B_split`, `B_model`, `B_jump`: the violation through the interval, the
       piecewise-linear form of F and the slope change `w·|a|` at each finite end.
  * C  `C1_right`, `C1_left`, `C2_right`, `C2_left`, `C2_min`, `C3_base`, `C4_gap`, `C4_walk`:
       the slopes and the walk.
  * D  `D_candidates`, `D_values`, `D_refuted`, `D_rule_false`, `D_tie`: the rounding rule of
       the row is refuted by a strict counterexample.
  * E  `E_convex`, `E_between`, `E_main`, `E_attained`, `E_jump`, `E_flat`: the repair.
-/

namespace FeasibilityJump

/-! ## Small arithmetic helpers -/

/-- `qabs q` is `|q|` (core Lean has no `abs` on `Rat` here). -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs; split <;> grind

theorem le_of_mul_le_mul_pos {k x y : Rat} (hk : 0 < k) (h : x * k ≤ y * k) : x ≤ y := by
  apply Classical.byContradiction; intro hn
  have := Rat.mul_lt_mul_of_pos_right (a := y) (b := x) (c := k) (by grind) hk
  grind

theorem le_of_mul_le_mul_neg {k x y : Rat} (hk : k < 0) (h : x * k ≤ y * k) : y ≤ x := by
  apply Classical.byContradiction; intro hn
  have := Rat.mul_pos (a := y - x) (b := -k) (by grind) (by grind)
  grind

/-- `k·max x y = max (k·x) (k·y)` for `k ≥ 0`. -/
theorem mul_max {k x y : Rat} (hk : 0 ≤ k) : k * max x y = max (k * x) (k * y) := by
  rw [Rat.max_def, Rat.max_def]
  by_cases h : x ≤ y
  · have := Rat.mul_le_mul_of_nonneg_left h hk
    simp [h, this]
  · have h' : y ≤ x := by grind
    have := Rat.mul_le_mul_of_nonneg_left h' hk
    simp only [h, ite_false]
    split <;> grind

/-- The violation of three terms scales: `max(max (k·L) (k·H)) 0 = k·max(max L H) 0`. -/
theorem scale_max3 {k L H : Rat} (hk : 0 ≤ k) :
    max (max (k * L) (k * H)) 0 = k * max (max L H) 0 := by
  rw [mul_max hk, mul_max hk]; simp

/-! ## A. The interval of a row (FJ-02.1) -/

/-- The quotient `(s − rest)/a` times `a` is `s − rest`. -/
theorem quot_mul {s rest a : Rat} (ha : a ≠ 0) : (s - rest) / a * a = s - rest :=
  Rat.div_mul_cancel ha

theorem lower_pos {a rest l v : Rat} (ha : 0 < a) : l ≤ rest + a * v ↔ (l - rest) / a ≤ v := by
  have hq := quot_mul (s := l) (rest := rest) (a := a) (by grind)
  generalize (l - rest) / a = q at *
  constructor
  · intro h; exact le_of_mul_le_mul_pos ha (by grind)
  · intro h; have := Rat.mul_le_mul_of_nonneg_right h (Rat.le_of_lt ha); grind

theorem upper_pos {a rest u v : Rat} (ha : 0 < a) : rest + a * v ≤ u ↔ v ≤ (u - rest) / a := by
  have hq := quot_mul (s := u) (rest := rest) (a := a) (by grind)
  generalize (u - rest) / a = q at *
  constructor
  · intro h; exact le_of_mul_le_mul_pos ha (by grind)
  · intro h; have := Rat.mul_le_mul_of_nonneg_right h (Rat.le_of_lt ha); grind

theorem lower_neg {a rest l v : Rat} (ha : a < 0) : l ≤ rest + a * v ↔ v ≤ (l - rest) / a := by
  have hq := quot_mul (s := l) (rest := rest) (a := a) (by grind)
  generalize (l - rest) / a = q at *
  constructor
  · intro h; exact le_of_mul_le_mul_neg ha (by grind)
  · intro h
    have := Rat.mul_le_mul_of_nonneg_right h (show (0 : Rat) ≤ -a by grind)
    grind

theorem upper_neg {a rest u v : Rat} (ha : a < 0) : rest + a * v ≤ u ↔ (u - rest) / a ≤ v := by
  have hq := quot_mul (s := u) (rest := rest) (a := a) (by grind)
  generalize (u - rest) / a = q at *
  constructor
  · intro h; exact le_of_mul_le_mul_neg ha (by grind)
  · intro h
    have := Rat.mul_le_mul_of_nonneg_right h (show (0 : Rat) ≤ -a by grind)
    grind

/-- A, two-sided, `a > 0`: `rl ≤ rest + a·v ≤ ru` iff `(rl − rest)/a ≤ v ≤ (ru − rest)/a`. -/
theorem A_pos {a rest rl ru v : Rat} (ha : 0 < a) :
    (rl ≤ rest + a * v ∧ rest + a * v ≤ ru) ↔ ((rl - rest) / a ≤ v ∧ v ≤ (ru - rest) / a) := by
  rw [lower_pos ha, upper_pos ha]

/-- A, two-sided, `a < 0`: the ends swap. -/
theorem A_neg {a rest rl ru v : Rat} (ha : a < 0) :
    (rl ≤ rest + a * v ∧ rest + a * v ≤ ru) ↔ ((ru - rest) / a ≤ v ∧ v ≤ (rl - rest) / a) := by
  rw [lower_neg ha, upper_neg ha]; exact And.comm

/-- A lower side `lo` is met by `x` (a missing side is met by everything). -/
def lowOK : Option Rat → Rat → Prop
  | none, _ => True
  | some l, x => l ≤ x

/-- An upper side `hi` is met by `x`. -/
def highOK : Option Rat → Rat → Prop
  | none, _ => True
  | some u, x => x ≤ u

/-- The row `lo ≤ x ≤ hi` holds at `x`. -/
def rowHolds (lo hi : Option Rat) (x : Rat) : Prop := lowOK lo x ∧ highOK hi x

/-- A side `s` of the row seen as an end for the column: `(s − rest)/a`. -/
def endOf (a rest : Rat) (b : Option Rat) : Option Rat := b.map (fun s => (s - rest) / a)

/-- The lower end of the column's interval: from `rl` when `a > 0`, from `ru` when `a < 0`. -/
def ivLo (a rest : Rat) (rl ru : Option Rat) : Option Rat :=
  if 0 < a then endOf a rest rl else endOf a rest ru

/-- The upper end of the column's interval: from `ru` when `a > 0`, from `rl` when `a < 0`. -/
def ivHi (a rest : Rat) (rl ru : Option Rat) : Option Rat :=
  if 0 < a then endOf a rest ru else endOf a rest rl

theorem lowOK_pos {a rest v : Rat} (rl : Option Rat) (ha : 0 < a) :
    lowOK rl (rest + a * v) ↔ lowOK (endOf a rest rl) v := by
  cases rl <;> simp [lowOK, endOf, lower_pos ha]

theorem highOK_pos {a rest v : Rat} (ru : Option Rat) (ha : 0 < a) :
    highOK ru (rest + a * v) ↔ highOK (endOf a rest ru) v := by
  cases ru <;> simp [highOK, endOf, upper_pos ha]

theorem lowOK_neg {a rest v : Rat} (rl : Option Rat) (ha : a < 0) :
    lowOK rl (rest + a * v) ↔ highOK (endOf a rest rl) v := by
  cases rl <;> simp [lowOK, highOK, endOf, lower_neg ha]

theorem highOK_neg {a rest v : Rat} (ru : Option Rat) (ha : a < 0) :
    highOK ru (rest + a * v) ↔ lowOK (endOf a rest ru) v := by
  cases ru <;> simp [lowOK, highOK, endOf, upper_neg ha]

/-- **A (FJ-02.1).** For `a ≠ 0`, the row holds at the column value `v` iff `v` lies in the
interval `[ivLo, ivHi]` (either end possibly missing; for `a < 0` the ends swap). -/
theorem A_interval {a rest v : Rat} (rl ru : Option Rat) (ha : a ≠ 0) :
    rowHolds rl ru (rest + a * v) ↔ rowHolds (ivLo a rest rl ru) (ivHi a rest rl ru) v := by
  by_cases h : 0 < a
  · simp only [rowHolds, ivLo, ivHi, ite_eq_left h, lowOK_pos rl h, highOK_pos ru h]
  · have h' : a < 0 := by grind
    simp only [rowHolds, ivLo, ivHi, ite_eq_right h, lowOK_neg rl h', highOK_neg ru h']
    exact And.comm

/-- Instance 1: `2x + y ≤ 6` with `y = 2`; the interval is `x ≤ 2` with no lower end. -/
theorem A_instance1_ends : ivLo 2 2 none (some 6) = none ∧ ivHi 2 2 none (some 6) = some 2 := by
  decide +kernel

theorem A_instance1 (x : Rat) : (2 * x + 2 ≤ 6) ↔ x ≤ 2 := by
  have h := A_interval (a := 2) (rest := 2) (v := x) none (some 6) (by decide)
  rw [A_instance1_ends.1, A_instance1_ends.2] at h
  simp only [rowHolds, lowOK, highOK, true_and] at h
  rw [← h]; constructor <;> intro hh <;> grind

/-- Instance 2: `−x + y ≥ 1` with `y = 3`; `a < 0`, so the lower side becomes the upper end
`x ≤ 2`. -/
theorem A_instance2_ends : ivLo (-1) 3 (some 1) none = none ∧ ivHi (-1) 3 (some 1) none = some 2 := by
  decide +kernel

theorem A_instance2 (x : Rat) : (-x + 3 ≥ 1) ↔ x ≤ 2 := by
  have h := A_interval (a := -1) (rest := 3) (v := x) (some 1) none (by decide)
  rw [A_instance2_ends.1, A_instance2_ends.2] at h
  simp only [rowHolds, lowOK, highOK, and_true, true_and] at h
  rw [← h]; constructor <;> intro hh <;> grind

/-! ## B. The violation through the interval (FJ-02.2) -/

/-- The lower term `l − x` of the violation (`0` for a missing side: it never wins the max
against `0`). -/
def lowTerm : Option Rat → Rat → Rat
  | none, _ => 0
  | some l, x => l - x

/-- The upper term `x − u` of the violation. -/
def highTerm : Option Rat → Rat → Rat
  | none, _ => 0
  | some u, x => x - u

/-- `viol lo hi x = max(lo − x, x − hi, 0)`, a missing side dropping its term. -/
def viol (lo hi : Option Rat) (x : Rat) : Rat := max (max (lowTerm lo x) (highTerm hi x)) 0

theorem lowTerm_scale {a rest v : Rat} (b : Option Rat) (ha : a ≠ 0) :
    lowTerm b (rest + a * v) = a * lowTerm (endOf a rest b) v ∧
    lowTerm b (rest + a * v) = (-a) * highTerm (endOf a rest b) v := by
  cases b with
  | none => simp [lowTerm, highTerm, endOf]
  | some s =>
    have hq := quot_mul (s := s) (rest := rest) ha
    simp only [lowTerm, highTerm, endOf, Option.map]
    generalize (s - rest) / a = q at *
    constructor <;> grind

theorem highTerm_scale {a rest v : Rat} (b : Option Rat) (ha : a ≠ 0) :
    highTerm b (rest + a * v) = a * highTerm (endOf a rest b) v ∧
    highTerm b (rest + a * v) = (-a) * lowTerm (endOf a rest b) v := by
  cases b with
  | none => simp [lowTerm, highTerm, endOf]
  | some s =>
    have hq := quot_mul (s := s) (rest := rest) ha
    simp only [lowTerm, highTerm, endOf, Option.map]
    generalize (s - rest) / a = q at *
    constructor <;> grind

/-- **B, first part (FJ-02.2).** `viol(v) = |a|·max(lo − v, v − hi, 0)` with `[lo, hi]` the
interval of A. -/
theorem B_viol {a rest v : Rat} (rl ru : Option Rat) (ha : a ≠ 0) :
    viol rl ru (rest + a * v) = qabs a * viol (ivLo a rest rl ru) (ivHi a rest rl ru) v := by
  by_cases h : 0 < a
  · have hq : qabs a = a := by unfold qabs; rw [ite_eq_right (by grind)]
    simp only [viol, ivLo, ivHi, ite_eq_left h, hq]
    rw [(lowTerm_scale rl ha).1, (highTerm_scale ru ha).1]
    exact scale_max3 (Rat.le_of_lt h)
  · have hq : qabs a = -a := by unfold qabs; rw [ite_eq_left (by grind)]
    simp only [viol, ivLo, ivHi, ite_eq_right h, hq]
    rw [(lowTerm_scale rl ha).2, (highTerm_scale ru ha).2, scale_max3 (by grind)]
    congr 2
    rw [Rat.max_def, Rat.max_def]; split <;> split <;> grind

/-- The two ends are in order (or one is missing). -/
def Ordered : Option Rat → Option Rat → Prop
  | some l, some h => l ≤ h
  | _, _ => True

/-- The lower gap `max(lo − v, 0)` (0 for a missing end). -/
def gapLo : Option Rat → Rat → Rat
  | none, _ => 0
  | some l, v => max (l - v) 0

/-- The upper gap `max(v − hi, 0)` (0 for a missing end). -/
def gapHi : Option Rat → Rat → Rat
  | none, _ => 0
  | some h, v => max (v - h) 0

/-- With the ends in order, the three-term max is the sum of the two gaps. -/
theorem B_split {lo hi : Option Rat} (v : Rat) (h : Ordered lo hi) :
    viol lo hi v = gapLo lo v + gapHi hi v := by
  cases lo <;> cases hi <;>
    simp only [viol, lowTerm, highTerm, gapLo, gapHi, Ordered] at * <;>
    (repeat rw [Rat.max_def]) <;> (repeat split) <;> grind

/-- Sides in order give ends in order. -/
theorem Ordered_iv {a rest : Rat} {rl ru : Option Rat} (ha : a ≠ 0) (h : Ordered rl ru) :
    Ordered (ivLo a rest rl ru) (ivHi a rest rl ru) := by
  cases rl with
  | none => by_cases hp : 0 < a <;> simp [ivLo, ivHi, endOf, Ordered, hp] <;> cases ru <;> simp
  | some l =>
    cases ru with
    | none => by_cases hp : 0 < a <;> simp [ivLo, ivHi, endOf, Ordered, hp]
    | some u =>
      simp only [Ordered] at h
      have hl := quot_mul (s := l) (rest := rest) ha
      have hu := quot_mul (s := u) (rest := rest) ha
      by_cases hp : 0 < a
      · simp only [ivLo, ivHi, endOf, Option.map, ite_eq_left hp, Ordered]
        generalize (l - rest) / a = ql at *
        generalize (u - rest) / a = qu at *
        exact le_of_mul_le_mul_pos hp (by grind)
      · simp only [ivLo, ivHi, endOf, Option.map, ite_eq_right hp, Ordered]
        generalize (l - rest) / a = ql at *
        generalize (u - rest) / a = qu at *
        exact le_of_mul_le_mul_neg (k := a) (by grind) (by grind)

/-- A term of the piecewise-linear F: weight `α` and the two ends of its interval. -/
structure Term where
  alpha : Rat
  lo : Option Rat
  hi : Option Rat

/-- A term's value `α·(max(lo − v, 0) + max(v − hi, 0))`, written as two products. -/
def termVal (t : Term) (v : Rat) : Rat := t.alpha * gapLo t.lo v + t.alpha * gapHi t.hi v

/-- `F ts γ v = Σ_i α_i·(max(lo_i − v, 0) + max(v − hi_i, 0)) + γ·v`. -/
def F : List Term → Rat → Rat → Rat
  | [], γ, v => γ * v
  | t :: ts, γ, v => termVal t v + F ts γ v

/-- A row of the model: weight `w`, coefficient `a`, the rest of the activity, the sides. -/
structure Row where
  w : Rat
  a : Rat
  rest : Rat
  rl : Option Rat
  ru : Option Rat

/-- The heuristic's function as written on the rows: `Σ_i w_i·viol_i(v) + ω·c·v`. -/
def Frows : List Row → Rat → Rat → Rat → Rat
  | [], ω, c, v => ω * c * v
  | r :: rs, ω, c, v => r.w * viol r.rl r.ru (r.rest + r.a * v) + Frows rs ω c v

/-- The term of a row: `α = w·|a|` and the ends of A. -/
def toTerm (r : Row) : Term :=
  ⟨r.w * qabs r.a, ivLo r.a r.rest r.rl r.ru, ivHi r.a r.rest r.rl r.ru⟩

/-- **B, the model (FJ-02.2).** With `a ≠ 0` and the sides of each ranged row in order,
F written on the rows equals the piecewise-linear F of the terms, `α_i = w_i·|a_i|`,
`γ = ω·c`. -/
theorem B_model (rs : List Row) (ω c v : Rat)
    (hrs : ∀ r ∈ rs, r.a ≠ 0 ∧ Ordered r.rl r.ru) :
    Frows rs ω c v = F (rs.map toTerm) (ω * c) v := by
  induction rs with
  | nil => simp [Frows, F]
  | cons r rs ih =>
    have hr := hrs r (List.mem_cons_self ..)
    have ih' := ih (fun r' m => hrs r' (List.mem_cons_of_mem _ m))
    simp only [Frows, List.map, F, termVal, toTerm, ih']
    rw [B_viol r.rl r.ru hr.1, B_split v (Ordered_iv hr.1 hr.2)]
    grind

/-- `α_i = w_i·|a_i| ≥ 0` when `w_i ≥ 0`. -/
theorem B_alpha_nonneg (r : Row) (hw : 0 ≤ r.w) : 0 ≤ (toTerm r).alpha :=
  Rat.mul_nonneg hw (qabs_nonneg r.a)

/-! ## C. The slopes and the walk (FJ-02.3) -/

/-- Right-slope part of a lower end: `−α` when `lo > p`. -/
def sRLo : Option Rat → Rat → Rat → Rat
  | some l, α, p => if p < l then -α else 0
  | none, _, _ => 0

/-- Right-slope part of an upper end: `+α` when `hi ≤ p`. -/
def sRHi : Option Rat → Rat → Rat → Rat
  | some h, α, p => if h ≤ p then α else 0
  | none, _, _ => 0

/-- Left-slope part of a lower end: `−α` when `lo ≥ p`. -/
def sLLo : Option Rat → Rat → Rat → Rat
  | some l, α, p => if p ≤ l then -α else 0
  | none, _, _ => 0

/-- Left-slope part of an upper end: `+α` when `hi < p`. -/
def sLHi : Option Rat → Rat → Rat → Rat
  | some h, α, p => if h < p then α else 0
  | none, _, _ => 0

/-- `D⁺(p) = γ − Σ_{lo_i > p} α_i + Σ_{hi_i ≤ p} α_i`. -/
def Dplus : List Term → Rat → Rat → Rat
  | [], γ, _ => γ
  | t :: ts, γ, p => sRLo t.lo t.alpha p + sRHi t.hi t.alpha p + Dplus ts γ p

/-- `D⁻(p) = γ − Σ_{lo_i ≥ p} α_i + Σ_{hi_i < p} α_i`. -/
def Dminus : List Term → Rat → Rat → Rat
  | [], γ, _ => γ
  | t :: ts, γ, p => sLLo t.lo t.alpha p + sLHi t.hi t.alpha p + Dminus ts γ p

theorem right_lo (lo : Option Rat) {α p v : Rat} (hα : 0 ≤ α) (hv : p ≤ v) :
    sRLo lo α p * (v - p) ≤ α * gapLo lo v - α * gapLo lo p := by
  cases lo with
  | none => simp only [sRLo, gapLo]; grind
  | some l =>
    simp only [sRLo, gapLo]
    by_cases h : p < l
    · have hm : max (l - p) 0 = l - p := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_left h, hm]
      have := Rat.mul_le_mul_of_nonneg_left
        (show p - v ≤ max (l - v) 0 - (l - p) by rw [Rat.max_def]; split <;> grind) hα
      grind
    · have hm : max (l - p) 0 = 0 := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_right h, hm]
      have := Rat.mul_nonneg hα (show 0 ≤ max (l - v) 0 by rw [Rat.max_def]; split <;> grind)
      grind

theorem right_hi (hi : Option Rat) {α p v : Rat} (hα : 0 ≤ α) (hv : p ≤ v) :
    sRHi hi α p * (v - p) ≤ α * gapHi hi v - α * gapHi hi p := by
  cases hi with
  | none => simp only [sRHi, gapHi]; grind
  | some h =>
    simp only [sRHi, gapHi]
    by_cases hh : h ≤ p
    · have hm : max (p - h) 0 = p - h := by rw [Rat.max_def]; split <;> grind
      have hm' : max (v - h) 0 = v - h := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_left hh, hm, hm']
      grind
    · have hm : max (p - h) 0 = 0 := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_right hh, hm]
      have := Rat.mul_nonneg hα (show 0 ≤ max (v - h) 0 by rw [Rat.max_def]; split <;> grind)
      grind

theorem left_lo (lo : Option Rat) {α p v : Rat} (hα : 0 ≤ α) (hv : v ≤ p) :
    α * gapLo lo p - α * gapLo lo v ≤ sLLo lo α p * (p - v) := by
  cases lo with
  | none => simp only [sLLo, gapLo]; grind
  | some l =>
    simp only [sLLo, gapLo]
    by_cases h : p ≤ l
    · have hm : max (l - p) 0 = l - p := by rw [Rat.max_def]; split <;> grind
      have hm' : max (l - v) 0 = l - v := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_left h, hm, hm']
      grind
    · have hm : max (l - p) 0 = 0 := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_right h, hm]
      have := Rat.mul_nonneg hα (show 0 ≤ max (l - v) 0 by rw [Rat.max_def]; split <;> grind)
      grind

theorem left_hi (hi : Option Rat) {α p v : Rat} (hα : 0 ≤ α) (hv : v ≤ p) :
    α * gapHi hi p - α * gapHi hi v ≤ sLHi hi α p * (p - v) := by
  cases hi with
  | none => simp only [sLHi, gapHi]; grind
  | some h =>
    simp only [sLHi, gapHi]
    by_cases hh : h < p
    · have hm : max (p - h) 0 = p - h := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_left hh, hm]
      have := Rat.mul_le_mul_of_nonneg_left
        (show p - h - max (v - h) 0 ≤ p - v by rw [Rat.max_def]; split <;> grind) hα
      grind
    · have hm : max (p - h) 0 = 0 := by rw [Rat.max_def]; split <;> grind
      rw [ite_eq_right hh, hm]
      have := Rat.mul_nonneg hα (show 0 ≤ max (v - h) 0 by rw [Rat.max_def]; split <;> grind)
      grind

/-- **C1, right (FJ-02.3).** For `v ≥ p`: `F(v) − F(p) ≥ D⁺(p)·(v − p)`. -/
theorem C1_right (ts : List Term) (γ : Rat) {p v : Rat} (hα : ∀ t ∈ ts, 0 ≤ t.alpha)
    (hv : p ≤ v) : Dplus ts γ p * (v - p) ≤ F ts γ v - F ts γ p := by
  induction ts with
  | nil => simp only [Dplus, F]; grind
  | cons t ts ih =>
    have h0 := hα t (List.mem_cons_self ..)
    have ih' := ih (fun t' m => hα t' (List.mem_cons_of_mem _ m))
    have h1 := right_lo t.lo h0 hv
    have h2 := right_hi t.hi h0 hv
    simp only [Dplus, F, termVal]
    grind

/-- **C1, left (FJ-02.3).** For `v ≤ p`: `F(p) − F(v) ≤ D⁻(p)·(p − v)`. -/
theorem C1_left (ts : List Term) (γ : Rat) {p v : Rat} (hα : ∀ t ∈ ts, 0 ≤ t.alpha)
    (hv : v ≤ p) : F ts γ p - F ts γ v ≤ Dminus ts γ p * (p - v) := by
  induction ts with
  | nil => simp only [Dminus, F]; grind
  | cons t ts ih =>
    have h0 := hα t (List.mem_cons_self ..)
    have ih' := ih (fun t' m => hα t' (List.mem_cons_of_mem _ m))
    have h1 := left_lo t.lo h0 hv
    have h2 := left_hi t.hi h0 hv
    simp only [Dminus, F, termVal]
    grind

/-- **C2, right.** `D⁺(p) ≥ 0` gives `F(v) ≥ F(p)` for every `v ≥ p`. -/
theorem C2_right (ts : List Term) (γ : Rat) {p v : Rat} (hα : ∀ t ∈ ts, 0 ≤ t.alpha)
    (hD : 0 ≤ Dplus ts γ p) (hv : p ≤ v) : F ts γ p ≤ F ts γ v := by
  have h1 := C1_right ts γ hα hv
  have h2 := Rat.mul_nonneg hD (show 0 ≤ v - p by grind)
  grind

/-- **C2, left.** `D⁻(p) ≤ 0` gives `F(v) ≥ F(p)` for every `v ≤ p`. -/
theorem C2_left (ts : List Term) (γ : Rat) {p v : Rat} (hα : ∀ t ∈ ts, 0 ≤ t.alpha)
    (hD : Dminus ts γ p ≤ 0) (hv : v ≤ p) : F ts γ p ≤ F ts γ v := by
  have h1 := C1_left ts γ hα hv
  have h2 := Rat.mul_nonneg (show 0 ≤ -Dminus ts γ p by grind) (show 0 ≤ p - v by grind)
  grind

/-- **C2, the stopping test.** A point `p` of `[l, u]` with `D⁺(p) ≥ 0` (or `p = u`) and
`D⁻(p) ≤ 0` (or `p = l`) minimizes F over `[l, u]`. (That `p` lies in `[l, u]` is not needed
for the inequality, so it is not a hypothesis.) -/
theorem C2_min (ts : List Term) (γ : Rat) {l u p : Rat} (hα : ∀ t ∈ ts, 0 ≤ t.alpha)
    (hR : 0 ≤ Dplus ts γ p ∨ p = u) (hL : Dminus ts γ p ≤ 0 ∨ p = l) :
    ∀ v, l ≤ v → v ≤ u → F ts γ p ≤ F ts γ v := by
  intro v hv1 hv2
  by_cases h : p ≤ v
  · rcases hR with hR | hR
    · exact C2_right ts γ hα hR h
    · have : v = p := by grind
      rw [this]; exact Rat.le_refl
  · rcases hL with hL | hL
    · exact C2_left ts γ hα hL (by grind)
    · have : v = p := by grind
      rw [this]; exact Rat.le_refl

/-- The weight of a term with a finite lower end (0 otherwise). -/
def loAlpha : Option Rat → Rat → Rat
  | some _, α => α
  | none, _ => 0

/-- `Σ_{lo_i finite} α_i`. -/
def loSum : List Term → Rat
  | [] => 0
  | t :: ts => loAlpha t.lo t.alpha + loSum ts

/-- **C3, the base slope.** For `p` below every finite end, `D⁺(p) = γ − Σ_{lo_i finite} α_i`.
-/
theorem C3_base (ts : List Term) (γ p : Rat)
    (hbelow : ∀ t ∈ ts, (∀ l, t.lo = some l → p < l) ∧ (∀ h, t.hi = some h → p < h)) :
    Dplus ts γ p = γ - loSum ts := by
  induction ts with
  | nil => simp only [Dplus, loSum]; grind
  | cons t ts ih =>
    have hb := hbelow t (List.mem_cons_self ..)
    have ih' := ih (fun t' m => hbelow t' (List.mem_cons_of_mem _ m))
    have e1 : sRLo t.lo t.alpha p = -loAlpha t.lo t.alpha := by
      cases hlo : t.lo with
      | none => simp [sRLo, loAlpha]
      | some l => simp only [sRLo, loAlpha]; rw [ite_eq_left (hb.1 l hlo)]
    have e2 : sRHi t.hi t.alpha p = 0 := by
      cases hhi : t.hi with
      | none => simp [sRHi]
      | some h => simp only [sRHi]; rw [ite_eq_right (by have := hb.2 h hhi; grind)]
    simp only [Dplus, loSum, e1, e2, ih']
    grind

/-- **C4.** When no finite end lies strictly between `q < p`, `D⁻(p) = D⁺(q)`. -/
theorem C4_gap (ts : List Term) (γ : Rat) {q p : Rat} (hq : q < p)
    (hgap : ∀ t ∈ ts, (∀ l, t.lo = some l → ¬ (q < l ∧ l < p)) ∧
                      (∀ h, t.hi = some h → ¬ (q < h ∧ h < p))) :
    Dminus ts γ p = Dplus ts γ q := by
  induction ts with
  | nil => simp [Dminus, Dplus]
  | cons t ts ih =>
    have hb := hgap t (List.mem_cons_self ..)
    have ih' := ih (fun t' m => hgap t' (List.mem_cons_of_mem _ m))
    have e1 : sLLo t.lo t.alpha p = sRLo t.lo t.alpha q := by
      cases hlo : t.lo with
      | none => simp [sLLo, sRLo]
      | some l =>
        have := hb.1 l hlo
        simp only [sLLo, sRLo]
        by_cases h1 : p ≤ l
        · rw [ite_eq_left h1, ite_eq_left (by grind)]
        · rw [ite_eq_right h1, ite_eq_right (by grind)]
    have e2 : sLHi t.hi t.alpha p = sRHi t.hi t.alpha q := by
      cases hhi : t.hi with
      | none => simp [sLHi, sRHi]
      | some h =>
        have := hb.2 h hhi
        simp only [sLHi, sRHi]
        by_cases h1 : h < p
        · rw [ite_eq_left h1, ite_eq_left (by grind)]
        · rw [ite_eq_right h1, ite_eq_right (by grind)]
    simp only [Dminus, Dplus, e1, e2, ih']

/-- **C4, the walk.** If the slope right of `q` is `≤ 0`, no end lies strictly between `q < p`,
and `D⁺(p) ≥ 0`, then `p` minimizes F over all rationals: the first breakpoint where the slope
turns nonnegative is a minimizer. -/
theorem C4_walk (ts : List Term) (γ : Rat) {q p : Rat} (hα : ∀ t ∈ ts, 0 ≤ t.alpha)
    (hq : q < p)
    (hgap : ∀ t ∈ ts, (∀ l, t.lo = some l → ¬ (q < l ∧ l < p)) ∧
                      (∀ h, t.hi = some h → ¬ (q < h ∧ h < p)))
    (hneg : Dplus ts γ q ≤ 0) (hpos : 0 ≤ Dplus ts γ p) :
    ∀ v, F ts γ p ≤ F ts γ v := by
  intro v
  by_cases h : p ≤ v
  · exact C2_right ts γ hα hpos h
  · exact C2_left ts γ hα (by rw [C4_gap ts γ hq hgap]; exact hneg) (by grind)

/-- The slope change at a point: `α` for each end that equals `p`. -/
def atLo : Option Rat → Rat → Rat → Rat
  | some l, α, p => if l = p then α else 0
  | none, _, _ => 0

def atHi : Option Rat → Rat → Rat → Rat
  | some h, α, p => if h = p then α else 0
  | none, _, _ => 0

def atSum : List Term → Rat → Rat
  | [], _ => 0
  | t :: ts, p => atLo t.lo t.alpha p + atHi t.hi t.alpha p + atSum ts p

/-- **B, the breakpoints (FJ-02.2).** `D⁺(p) − D⁻(p)` is the sum of `α_i = w_i·|a_i|` over the
finite ends equal to `p`: each finite end is a breakpoint whose slope change is `w·|a|`. -/
theorem B_jump (ts : List Term) (γ p : Rat) : Dplus ts γ p - Dminus ts γ p = atSum ts p := by
  induction ts with
  | nil => simp only [Dplus, Dminus, atSum]; grind
  | cons t ts ih =>
    have e1 : sRLo t.lo t.alpha p - sLLo t.lo t.alpha p = atLo t.lo t.alpha p := by
      cases t.lo with
      | none => simp only [sRLo, sLLo, atLo]; grind
      | some l =>
        simp only [sRLo, sLLo, atLo]
        by_cases h1 : p < l
        · rw [ite_eq_left h1, ite_eq_left (Rat.le_of_lt h1), ite_eq_right (by grind)]; grind
        · by_cases h2 : l = p
          · rw [ite_eq_right h1, ite_eq_left (by grind), ite_eq_left h2]; grind
          · rw [ite_eq_right h1, ite_eq_right (by grind), ite_eq_right h2]; grind
    have e2 : sRHi t.hi t.alpha p - sLHi t.hi t.alpha p = atHi t.hi t.alpha p := by
      cases t.hi with
      | none => simp only [sRHi, sLHi, atHi]; grind
      | some h =>
        simp only [sRHi, sLHi, atHi]
        by_cases h1 : h < p
        · rw [ite_eq_left (Rat.le_of_lt h1), ite_eq_left h1, ite_eq_right (by grind)]; grind
        · by_cases h2 : h = p
          · rw [ite_eq_left (by grind), ite_eq_right h1, ite_eq_left h2]; grind
          · rw [ite_eq_right (by grind), ite_eq_right h1, ite_eq_right h2]; grind
    simp only [Dplus, Dminus, atSum]
    grind

/-! ## D. Integer columns: the row's rounding rule is refuted (FJ-02.4) -/

/-- The rounded ends of the row's rule: each lower end rounded up, each upper end rounded
down. -/
def candEnds : List Term → List Int
  | [] => []
  | t :: ts => (t.lo.map Rat.ceil).toList ++ (t.hi.map Rat.floor).toList ++ candEnds ts

/-- The row's candidates: the bounds and the rounded ends. -/
def candidates (ts : List Term) (l u : Int) : List Int := l :: u :: candEnds ts

/-- The counterexample: `x ≥ 10` with `α = 1`, `x ≤ 5/2` with `α = 11/10`, `γ = 0`,
bounds `[0, 20]`. -/
def exModel : List Term := [⟨1, some 10, none⟩, ⟨11 / 10, none, some (5 / 2)⟩]

theorem D_candidates : candidates exModel 0 20 = [0, 20, 10, 2] := by decide +kernel

/-- The values: `F(0) = 10`, `F(20) = 77/4`, `F(10) = 33/4`, `F(2) = 8`, and `F(3) = 151/20`. -/
theorem D_values :
    F exModel 0 0 = 10 ∧ F exModel 0 20 = 77 / 4 ∧ F exModel 0 10 = 33 / 4 ∧
    F exModel 0 2 = 8 ∧ F exModel 0 3 = 151 / 20 := by decide +kernel

/-- The integer 3 of `[0, 20]` is strictly better than every candidate of the rule. -/
theorem D_refuted : ∃ z : Int, 0 ≤ z ∧ z ≤ 20 ∧
    ∀ c ∈ candidates exModel 0 20, F exModel 0 z < F exModel 0 c := by
  refine ⟨3, by decide, by decide, ?_⟩
  rw [D_candidates]; decide +kernel

/-- **D (FJ-02.4), refuted.** It is not true that some candidate of the rule (bounds, lower ends
rounded up, upper ends rounded down) minimizes F over the integers of `[l, u]`, even with all
`α ≥ 0`. -/
theorem D_rule_false : ¬ (∀ (ts : List Term) (γ : Rat) (l u : Int), l ≤ u →
    (∀ t ∈ ts, 0 ≤ t.alpha) →
    ∃ c ∈ candidates ts l u, ∀ z : Int, l ≤ z → z ≤ u → F ts γ c ≤ F ts γ z) := by
  intro h
  obtain ⟨c, hc, hmin⟩ := h exModel 0 0 20 (by decide) (by decide +kernel)
  obtain ⟨z, hz1, hz2, hlt⟩ := D_refuted
  have h1 := hmin z hz1 hz2
  have h2 := hlt c hc
  grind

/-- With both weights 1 the candidate 10 ties the integer minimum `F(3) = F(10) = 15/2`
(`F(2) = 8`, `F(0) = 10`, `F(20) = 35/2`): that model only shows that 3 is missing from the
candidates, not that the rule's value is wrong. -/
def exModel1 : List Term := [⟨1, some 10, none⟩, ⟨1, none, some (5 / 2)⟩]

theorem D_tie :
    candidates exModel1 0 20 = [0, 20, 10, 2] ∧
    F exModel1 0 3 = 15 / 2 ∧ F exModel1 0 10 = 15 / 2 ∧ F exModel1 0 2 = 8 ∧
    F exModel1 0 0 = 10 ∧ F exModel1 0 20 = 35 / 2 := by decide +kernel

/-! ## E. The repair of D, proved -/

/-- Convexity over the rationals. -/
def Convex (f : Rat → Rat) : Prop :=
  ∀ x y t : Rat, 0 ≤ t → t ≤ 1 → f (t * x + (1 - t) * y) ≤ t * f x + (1 - t) * f y

theorem gap_convex {e x y t : Rat} (s : Rat) (ht0 : 0 ≤ t) (ht1 : t ≤ 1) (hs : s = 1 ∨ s = -1) :
    max (s * (e - (t * x + (1 - t) * y))) 0 ≤
      t * max (s * (e - x)) 0 + (1 - t) * max (s * (e - y)) 0 := by
  have hA : s * (e - x) ≤ max (s * (e - x)) 0 := by rw [Rat.max_def]; split <;> grind
  have hB : s * (e - y) ≤ max (s * (e - y)) 0 := by rw [Rat.max_def]; split <;> grind
  have hA0 : 0 ≤ max (s * (e - x)) 0 := by rw [Rat.max_def]; split <;> grind
  have hB0 : 0 ≤ max (s * (e - y)) 0 := by rw [Rat.max_def]; split <;> grind
  have h1 := Rat.mul_le_mul_of_nonneg_left hA ht0
  have h2 := Rat.mul_le_mul_of_nonneg_left hB (show 0 ≤ 1 - t by grind)
  have h3 := Rat.mul_nonneg ht0 hA0
  have h4 := Rat.mul_nonneg (show 0 ≤ 1 - t by grind) hB0
  generalize max (s * (e - x)) 0 = A at *
  generalize max (s * (e - y)) 0 = B at *
  rw [Rat.max_def]; split <;> rcases hs with hs | hs <;> subst hs <;> grind

theorem termVal_convex (tm : Term) (hα : 0 ≤ tm.alpha) : Convex (termVal tm) := by
  intro x y t ht0 ht1
  have hlo : gapLo tm.lo (t * x + (1 - t) * y) ≤ t * gapLo tm.lo x + (1 - t) * gapLo tm.lo y := by
    cases tm.lo with
    | none => simp only [gapLo]; grind
    | some l =>
      have := gap_convex (e := l) (x := x) (y := y) 1 ht0 ht1 (Or.inl rfl)
      simp only [gapLo, Rat.one_mul] at *; exact this
  have hhi : gapHi tm.hi (t * x + (1 - t) * y) ≤ t * gapHi tm.hi x + (1 - t) * gapHi tm.hi y := by
    cases tm.hi with
    | none => simp only [gapHi]; grind
    | some h =>
      have := gap_convex (e := h) (x := x) (y := y) (-1) ht0 ht1 (Or.inr rfl)
      have e1 : ∀ z : Rat, -1 * (h - z) = z - h := by intro z; grind
      simp only [gapHi, e1] at *; exact this
  have h1 := Rat.mul_le_mul_of_nonneg_left hlo hα
  have h2 := Rat.mul_le_mul_of_nonneg_left hhi hα
  simp only [termVal]
  grind

/-- **E, convexity.** F is convex when every `α ≥ 0`. -/
theorem E_convex (ts : List Term) (γ : Rat) (hα : ∀ t ∈ ts, 0 ≤ t.alpha) : Convex (F ts γ) := by
  induction ts with
  | nil => intro x y t _ _; simp only [F]; grind
  | cons tm ts ih =>
    have h0 := hα tm (List.mem_cons_self ..)
    have ih' := ih (fun t' m => hα t' (List.mem_cons_of_mem _ m))
    intro x y t ht0 ht1
    have h1 := termVal_convex tm h0 x y t ht0 ht1
    have h2 := ih' x y t ht0 ht1
    simp only [F]
    grind

/-- A convex function at a point between `x` and `y` is at most the larger of its two values. -/
theorem E_between {f : Rat → Rat} (hf : Convex f) {x m y : Rat} (h1 : x ≤ m) (h2 : m ≤ y) :
    f m ≤ max (f x) (f y) := by
  have hMx : f x ≤ max (f x) (f y) := by rw [Rat.max_def]; split <;> grind
  have hMy : f y ≤ max (f x) (f y) := by rw [Rat.max_def]; split <;> grind
  by_cases hxy : x = y
  · have : m = x := by grind
    rw [this]; exact hMx
  · have hpos : 0 < y - x := by grind
    have ht := Rat.div_mul_cancel (a := y - m) (b := y - x) (by grind)
    generalize (y - m) / (y - x) = t at *
    have ht0 : 0 ≤ t := by
      apply Classical.byContradiction; intro hn
      have := Rat.mul_lt_mul_of_pos_right (a := t) (b := 0) (c := y - x) (by grind) hpos
      grind
    have ht1 : t ≤ 1 := by
      apply Classical.byContradiction; intro hn
      have := Rat.mul_lt_mul_of_pos_right (a := 1) (b := t) (c := y - x) (by grind) hpos
      grind
    have hm : t * x + (1 - t) * y = m := by grind
    have hc := hf x y t ht0 ht1
    rw [hm] at hc
    have k1 := Rat.mul_le_mul_of_nonneg_left hMx ht0
    have k2 := Rat.mul_le_mul_of_nonneg_left hMy (show 0 ≤ 1 - t by grind)
    generalize max (f x) (f y) = M at *
    grind

/-- **E (FJ-02.4 repaired).** For a convex `f` and a point `p` that minimizes `f` over the
rationals of `[l, u]`, two integers `lo ≤ p ≤ hi` with `hi − lo ≤ 1` give
`f(z) ≥ min(f(lo), f(hi))` for every integer `z` of `[l, u]`. -/
theorem E_main {f : Rat → Rat} (hf : Convex f) (l u lo hi : Int) (p : Rat)
    (hmin : ∀ v : Rat, (l : Rat) ≤ v → v ≤ (u : Rat) → f p ≤ f v)
    (hlop : (lo : Rat) ≤ p) (hphi : p ≤ (hi : Rat)) (hgap : hi - lo ≤ 1) :
    ∀ z : Int, l ≤ z → z ≤ u → min (f lo) (f hi) ≤ f z := by
  intro z hz1 hz2
  have hpz := hmin z (Rat.intCast_le_intCast.mpr hz1) (Rat.intCast_le_intCast.mpr hz2)
  by_cases hz : z ≤ lo
  · have hzr : (z : Rat) ≤ lo := Rat.intCast_le_intCast.mpr hz
    have := E_between hf hzr hlop
    rw [Rat.min_def]; rw [Rat.max_def] at this
    split <;> split at this <;> grind
  · have hz' : hi ≤ z := by omega
    have hzr : (hi : Rat) ≤ z := Rat.intCast_le_intCast.mpr hz'
    have := E_between hf hphi hzr
    rw [Rat.min_def]; rw [Rat.max_def] at this
    split <;> split at this <;> grind

/-- **E, attained.** When `lo` and `hi` are integers of `[l, u]`, the better of the two is an
integer minimizer of `f` over `[l, u]`. -/
theorem E_attained {f : Rat → Rat} (hf : Convex f) (l u lo hi : Int) (p : Rat)
    (hmin : ∀ v : Rat, (l : Rat) ≤ v → v ≤ (u : Rat) → f p ≤ f v)
    (hlo : l ≤ lo) (hhi : hi ≤ u) (hlop : (lo : Rat) ≤ p) (hphi : p ≤ (hi : Rat))
    (hgap : hi - lo ≤ 1) :
    ∃ z₀ : Int, (z₀ = lo ∨ z₀ = hi) ∧ l ≤ z₀ ∧ z₀ ≤ u ∧
      ∀ z : Int, l ≤ z → z ≤ u → f z₀ ≤ f z := by
  have hlh : lo ≤ hi := Rat.intCast_le_intCast.mp (Rat.le_trans hlop hphi)
  have hE := E_main hf l u lo hi p hmin hlop hphi hgap
  by_cases h : f lo ≤ f hi
  · refine ⟨lo, Or.inl rfl, hlo, by omega, fun z hz1 hz2 => ?_⟩
    have := hE z hz1 hz2; rw [Rat.min_def, ite_eq_left h] at this; exact this
  · refine ⟨hi, Or.inr rfl, by omega, hhi, fun z hz1 hz2 => ?_⟩
    have := hE z hz1 hz2; rw [Rat.min_def, ite_eq_right h] at this; exact this

/-- **E for the jump value.** For the model F (all `α ≥ 0`) and a continuous minimizer `p` of F
over `[l, u]` (`l, u` integers), `⌊p⌋` and `⌈p⌉` are integers of `[l, u]` and the better of
the two is at most F at every integer of `[l, u]`. -/
theorem E_jump (ts : List Term) (γ : Rat) (hα : ∀ t ∈ ts, 0 ≤ t.alpha) (l u : Int) (p : Rat)
    (hl : (l : Rat) ≤ p) (hu : p ≤ (u : Rat))
    (hmin : ∀ v : Rat, (l : Rat) ≤ v → v ≤ (u : Rat) → F ts γ p ≤ F ts γ v) :
    l ≤ p.floor ∧ p.ceil ≤ u ∧
    ∀ z : Int, l ≤ z → z ≤ u → min (F ts γ p.floor) (F ts γ p.ceil) ≤ F ts γ z := by
  have hgap : p.ceil - p.floor ≤ 1 := by
    have := Rat.ceil_le_iff.mpr (Rat.le_of_lt (Rat.lt_floor_add_one p)); omega
  exact ⟨Rat.le_floor_iff.mpr hl, Rat.ceil_le_iff.mpr hu,
    E_main (E_convex ts γ hα) l u p.floor p.ceil p hmin (Rat.floor_le p) Rat.le_ceil hgap⟩

/-- **E, the flat case (for the tie rule of FJ-02.5).** If `f` is constant on `[p₁, p₂]` and
`p₁` minimizes `f` over `[l, u]` (so `p₂` does too), every integer of `[p₁, p₂]` is an integer
minimizer: at most `f` at every integer of `[l, u]`, and inside `[l, u]` when `p₁, p₂` are. -/
theorem E_flat {f : Rat → Rat} (l u : Int) (p₁ p₂ : Rat)
    (hconst : ∀ v : Rat, p₁ ≤ v → v ≤ p₂ → f v = f p₁)
    (hmin : ∀ v : Rat, (l : Rat) ≤ v → v ≤ (u : Rat) → f p₁ ≤ f v)
    (hl : (l : Rat) ≤ p₁) (hu : p₂ ≤ (u : Rat)) :
    ∀ z : Int, p₁ ≤ (z : Rat) → (z : Rat) ≤ p₂ →
      l ≤ z ∧ z ≤ u ∧ ∀ y : Int, l ≤ y → y ≤ u → f z ≤ f y := by
  intro z hz1 hz2
  refine ⟨Rat.intCast_le_intCast.mp (Rat.le_trans hl hz1),
    Rat.intCast_le_intCast.mp (Rat.le_trans hz2 hu), fun y hy1 hy2 => ?_⟩
  rw [hconst z hz1 hz2]
  exact hmin y (Rat.intCast_le_intCast.mpr hy1) (Rat.intCast_le_intCast.mpr hy2)

/-- The repair on the counterexample of D: the continuous minimizer `5/2` passes the test of
C2 (`D⁺ = 1/10 ≥ 0`, `D⁻ = −1 ≤ 0`), and the better of `⌊5/2⌋ = 2` and `⌈5/2⌉ = 3` is 3,
with `F(3) = 151/20` at most F at every integer of `[0, 20]`. -/
theorem E_on_example : ∀ z : Int, 0 ≤ z → z ≤ 20 → F exModel 0 3 ≤ F exModel 0 z := by
  have hα : ∀ t ∈ exModel, 0 ≤ t.alpha := by decide +kernel
  have hslopes : Dplus exModel 0 (5 / 2) = 1 / 10 ∧ Dminus exModel 0 (5 / 2) = -1 := by
    decide +kernel
  have hmin := C2_min exModel 0 (l := 0) (u := 20) (p := 5 / 2) hα
    (Or.inl (by rw [hslopes.1]; grind)) (Or.inl (by rw [hslopes.2]; grind))
  have hJ := (E_jump exModel 0 hα 0 20 (5 / 2) (by decide +kernel) (by decide +kernel)
    (fun v h1 h2 => hmin v (by simpa using h1) (by simpa using h2))).2.2
  have hfc : (5 / 2 : Rat).floor = 2 ∧ (5 / 2 : Rat).ceil = 3 := by decide +kernel
  rw [hfc.1, hfc.2] at hJ
  have hm : min (F exModel 0 ((2 : Int) : Rat)) (F exModel 0 ((3 : Int) : Rat)) =
      F exModel 0 3 := by decide +kernel
  intro z h1 h2
  have := hJ z h1 h2
  rw [hm] at this
  exact this

end FeasibilityJump

#print axioms FeasibilityJump.A_interval
#print axioms FeasibilityJump.A_pos
#print axioms FeasibilityJump.A_neg
#print axioms FeasibilityJump.A_instance1
#print axioms FeasibilityJump.A_instance2
#print axioms FeasibilityJump.B_viol
#print axioms FeasibilityJump.B_split
#print axioms FeasibilityJump.B_model
#print axioms FeasibilityJump.B_jump
#print axioms FeasibilityJump.C1_right
#print axioms FeasibilityJump.C1_left
#print axioms FeasibilityJump.C2_min
#print axioms FeasibilityJump.C3_base
#print axioms FeasibilityJump.C4_gap
#print axioms FeasibilityJump.C4_walk
#print axioms FeasibilityJump.D_values
#print axioms FeasibilityJump.D_refuted
#print axioms FeasibilityJump.D_rule_false
#print axioms FeasibilityJump.D_tie
#print axioms FeasibilityJump.E_convex
#print axioms FeasibilityJump.E_main
#print axioms FeasibilityJump.E_attained
#print axioms FeasibilityJump.E_jump
#print axioms FeasibilityJump.E_flat
#print axioms FeasibilityJump.E_on_example
