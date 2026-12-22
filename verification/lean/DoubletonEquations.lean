/-
  DoubletonEquations.lean — exact-arithmetic claims behind the presolve rule "doubleton
  equations" (SPECIFICATION-v0.2.md §7.8, group MPR-03, primal side only; the dual and basis
  postsolve of MPR-04 is not here).

  The rule.  Row i is `a_j·x_j + a_k·x_k = b`, `a_j ≠ 0`, `a_k ≠ 0`.  With `q = a_k/a_j`,
  `p = b/a_j` column j is removed by `x_j = p − q·x_k`; every other row r gets
  `a_rk ← a_rk − a_rj·q` and both bounds shifted by `−a_rj·p`; `c_k ← c_k − c_j·q`,
  `c0 ← c0 + c_j·p`; the bounds of x_j become bounds of x_k, intersected with its own
  (rounded inward when x_k is integer).

  Sections D1 to D9 follow the brief.  D5 is stated for any number `m` of other rows and any
  number `n` of other columns, with optional (infinite) bounds, a constant in the objective
  and integer marks on every column; the LP is the case with no mark set.
  Refuted statements have `refuted` or `not_for_every` in their names, next to the true ones.

  `sumN`, `dot`, `Within1` are copied from MILPReduction.lean; `div_mul_cancel'`,
  `mul_le_mul_pos`, `div_le_iff'`, `le_div_iff'` from IntegerRows.lean.  Concrete numbers are
  checked by `decide +kernel` (no `native_decide`).  Self-contained; core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean DoubletonEquations.lean
-/

namespace DoubletonEquations

/-! # Copied helpers -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- `t` lies within the (optional) bounds `lo`, `hi`. -/
def Within1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (∀ l, lo = some l → l ≤ t) ∧ (∀ u, hi = some u → t ≤ u)

/-- `a/p·p = a` for `p ≠ 0`. -/
theorem div_mul_cancel' (a p : Rat) (hp : p ≠ 0) : a / p * p = a := by
  rw [Rat.div_def]; have := Rat.mul_inv_cancel p hp; grind

/-- Multiplying by `c > 0` keeps the order both ways. -/
theorem mul_le_mul_pos (a b c : Rat) (hc : 0 < c) : a * c ≤ b * c ↔ a ≤ b := by
  constructor
  · intro h
    apply Classical.byContradiction
    intro hn
    have := Rat.mul_pos (show 0 < a - b by grind) hc
    grind
  · intro h
    have := Rat.mul_nonneg (show 0 ≤ b - a by grind) (show 0 ≤ c by grind)
    grind

/-- `a/p ≤ c ↔ a ≤ c·p` for `p > 0`. -/
theorem div_le_iff' (a c p : Rat) (hp : 0 < p) : a / p ≤ c ↔ a ≤ c * p := by
  have e := div_mul_cancel' a p (by grind)
  rw [← mul_le_mul_pos (a / p) c p hp, e]

/-- `c ≤ a/p ↔ c·p ≤ a` for `p > 0`. -/
theorem le_div_iff' (a c p : Rat) (hp : 0 < p) : c ≤ a / p ↔ c * p ≤ a := by
  have e := div_mul_cancel' a p (by grind)
  rw [← mul_le_mul_pos c (a / p) p hp, e]

/-- `a/p ≤ c ↔ c·p ≤ a` for `p < 0`. -/
theorem div_le_iff_neg (a c p : Rat) (hp : p < 0) : a / p ≤ c ↔ c * p ≤ a := by
  have e := div_mul_cancel' a p (by grind)
  have h := mul_le_mul_pos (a / p) c (-p) (by grind)
  constructor
  · intro h1; have := h.mpr h1; grind
  · intro h1; apply h.mp; grind

/-- `c ≤ a/p ↔ a ≤ c·p` for `p < 0`. -/
theorem le_div_iff_neg (a c p : Rat) (hp : p < 0) : c ≤ a / p ↔ a ≤ c * p := by
  have e := div_mul_cancel' a p (by grind)
  have h := mul_le_mul_pos c (a / p) (-p) (by grind)
  constructor
  · intro h1; have := h.mpr h1; grind
  · intro h1; apply h.mp; grind

/-- A number that is an integer. -/
def IsInt (r : Rat) : Prop := ∃ z : Int, r = (z : Rat)

/-- A rational with denominator other than 1 is no integer. -/
theorem not_isInt_of_den (r : Rat) (h : r.den ≠ 1) : ¬ IsInt r := by
  rintro ⟨z, hz⟩
  apply h; rw [hz]; rfl

/-! # D1: the substitution is the row -/

/-- **D1.** For `a_j ≠ 0`: the row holds exactly when `x_j = (b − a_k·x_k)/a_j`. -/
theorem D1_row_iff (aj ak b xj xk : Rat) (h : aj ≠ 0) :
    aj * xj + ak * xk = b ↔ xj = (b - ak * xk) / aj := by
  have e := div_mul_cancel' (b - ak * xk) aj h
  constructor
  · intro hr
    have h1 : aj * (xj - (b - ak * xk) / aj) = 0 := by grind
    rcases Rat.mul_eq_zero.mp h1 with h2 | h2
    · exact absurd h2 h
    · grind
  · intro hx; rw [hx]; grind

/-- **D1 (the form p − q·x_k).** `(b − a_k·x_k)/a_j = b/a_j − (a_k/a_j)·x_k`. -/
theorem D1_pq (aj ak b xk : Rat) : (b - ak * xk) / aj = b / aj - ak / aj * xk := by
  simp only [Rat.div_def]; grind

/-- **D1, both together:** the row holds exactly when `x_j = p − q·x_k`. -/
theorem D1_row_iff_pq (aj ak b xj xk : Rat) (h : aj ≠ 0) :
    aj * xj + ak * xk = b ↔ xj = b / aj - ak / aj * xk := by
  rw [D1_row_iff aj ak b xj xk h, D1_pq]

/-- `q = a_k/a_j` is not zero when `a_k` is not. -/
theorem q_ne_zero (aj ak : Rat) (hj : aj ≠ 0) (hk : ak ≠ 0) : ak / aj ≠ 0 := by
  intro h; have := div_mul_cancel' ak aj hj; rw [h] at this; grind

/-! # D2: another row -/

/-- **D2 (the activity).** -/
theorem D2_activity (arj ark rest p q xk : Rat) :
    arj * (p - q * xk) + ark * xk + rest = (ark - arj * q) * xk + rest + arj * p := by grind

/-- **D2 (lower side alone).** -/
theorem D2_lower (arj ark rest p q xk lo : Rat) :
    lo ≤ arj * (p - q * xk) + ark * xk + rest ↔
      lo - arj * p ≤ (ark - arj * q) * xk + rest := by grind

/-- **D2 (upper side alone).** -/
theorem D2_upper (arj ark rest p q xk hi : Rat) :
    arj * (p - q * xk) + ark * xk + rest ≤ hi ↔
      (ark - arj * q) * xk + rest ≤ hi - arj * p := by grind

/-- **D2 (fill).** x_k had no entry in the row: the new coefficient is `−a_rj·q`, not zero. -/
theorem D2_fill (arj rest p q xk : Rat) (hj : arj ≠ 0) (hq : q ≠ 0) :
    arj * (p - q * xk) + 0 * xk + rest = (-(arj * q)) * xk + rest + arj * p ∧
      -(arj * q) ≠ 0 := by
  refine ⟨by grind, ?_⟩
  intro h
  rcases Rat.mul_eq_zero.mp (show arj * q = 0 by grind) with h1 | h1
  · exact hj h1
  · exact hq h1

/-- **D2 (cancellation).** `a_rk = a_rj·q`: the row no longer depends on x_k and reads
`lo − a_rj·p ≤ rest ≤ hi − a_rj·p`. -/
theorem D2_cancel (arj ark rest p q xk lo hi : Rat) (h : ark = arj * q) :
    ark - arj * q = 0 ∧
    (lo ≤ arj * (p - q * xk) + ark * xk + rest ↔ lo - arj * p ≤ rest) ∧
    (arj * (p - q * xk) + ark * xk + rest ≤ hi ↔ rest ≤ hi - arj * p) := by
  subst h
  refine ⟨by grind, ?_, ?_⟩ <;> grind

/-! # D3: the objective -/

/-- **D3.** -/
theorem D3_objective (cj ck restCost p q xk : Rat) :
    cj * (p - q * xk) + ck * xk + restCost = (ck - cj * q) * xk + restCost + cj * p := by grind

/-! # D4: the bounds of the removed column become bounds of its partner -/

/-- **D4, q > 0:** the UPPER bound of x_j gives the LOWER bound of x_k. -/
theorem D4_pos_lower (p q u xk : Rat) (hq : 0 < q) :
    p - q * xk ≤ u ↔ (p - u) / q ≤ xk := by
  rw [div_le_iff' _ _ _ hq]; grind

/-- **D4, q > 0:** the LOWER bound of x_j gives the UPPER bound of x_k. -/
theorem D4_pos_upper (p q l xk : Rat) (hq : 0 < q) :
    l ≤ p - q * xk ↔ xk ≤ (p - l) / q := by
  rw [le_div_iff' _ _ _ hq]; grind

/-- **D4, q < 0:** the LOWER bound of x_j gives the LOWER bound of x_k. -/
theorem D4_neg_lower (p q l xk : Rat) (hq : q < 0) :
    l ≤ p - q * xk ↔ (p - l) / q ≤ xk := by
  rw [div_le_iff_neg _ _ _ hq]; grind

/-- **D4, q < 0:** the UPPER bound of x_j gives the UPPER bound of x_k. -/
theorem D4_neg_upper (p q u xk : Rat) (hq : q < 0) :
    p - q * xk ≤ u ↔ xk ≤ (p - u) / q := by
  rw [le_div_iff_neg _ _ _ hq]; grind

/-- **D4, both ends, q > 0.** -/
theorem D4_pos (p q l u xk : Rat) (hq : 0 < q) :
    (l ≤ p - q * xk ∧ p - q * xk ≤ u) ↔ ((p - u) / q ≤ xk ∧ xk ≤ (p - l) / q) := by
  rw [D4_pos_lower p q u xk hq, D4_pos_upper p q l xk hq]; exact And.comm

/-- **D4, both ends, q < 0.** -/
theorem D4_neg (p q l u xk : Rat) (hq : q < 0) :
    (l ≤ p - q * xk ∧ p - q * xk ≤ u) ↔ ((p - l) / q ≤ xk ∧ xk ≤ (p - u) / q) := by
  rw [D4_neg_lower p q l xk hq, D4_neg_upper p q u xk hq]

/-- **D4, the rows' example.** `x + 2y = 4`, x in [0, 2], y in [0, 5]: `q = 2 > 0`; the lower
end 1 comes from x ≤ 2, the upper end 2 from x ≥ 0; with y's own box: [1, 2]. -/
theorem D4_example_same_signs :
    ((4 / 1 - 2) / (2 / 1) = (1 : Rat) ∧ (4 / 1 - 0) / (2 / 1) = (2 : Rat)) ∧
    ∀ x y : Rat, x + 2 * y = 4 →
      ((x ≤ 2 ↔ 1 ≤ y) ∧ (0 ≤ x ↔ y ≤ 2) ∧
       ((0 ≤ x ∧ x ≤ 2 ∧ 0 ≤ y ∧ y ≤ 5) ↔ (1 ≤ y ∧ y ≤ 2))) := by
  refine ⟨by decide +kernel, ?_⟩
  intro x y h; refine ⟨?_, ?_, ?_⟩ <;> grind

/-- **D4, opposite signs.** `x − 2y = −2`, x in [0, 2]: `q = −2 < 0`; the lower end 1 comes
from x ≥ 0, the upper end 2 from x ≤ 2: again [1, 2], supplied the other way round. -/
theorem D4_example_opposite_signs :
    ((-2 / 1 - 0) / (-2 / 1) = (1 : Rat) ∧ (-2 / 1 - 2) / (-2 / 1) = (2 : Rat)) ∧
    ∀ x y : Rat, x - 2 * y = -2 →
      ((0 ≤ x ↔ 1 ≤ y) ∧ (x ≤ 2 ↔ y ≤ 2) ∧ ((0 ≤ x ∧ x ≤ 2) ↔ (1 ≤ y ∧ y ≤ 2))) := by
  refine ⟨by decide +kernel, ?_⟩
  intro x y h; refine ⟨?_, ?_, ?_⟩ <;> grind

/-! # Optional bounds: shifting, transferring, intersecting, rounding -/

/-- The larger of two optional lower bounds (`none` is −∞). -/
def optMax : Option Rat → Option Rat → Option Rat
  | none, b => b
  | some a, none => some a
  | some a, some b => some (if a ≤ b then b else a)

/-- The smaller of two optional upper bounds (`none` is +∞). -/
def optMin : Option Rat → Option Rat → Option Rat
  | none, b => b
  | some a, none => some a
  | some a, some b => some (if a ≤ b then a else b)

def LowerOK (lo : Option Rat) (t : Rat) : Prop := ∀ l, lo = some l → l ≤ t
def UpperOK (hi : Option Rat) (t : Rat) : Prop := ∀ u, hi = some u → t ≤ u

theorem within_iff (lo hi : Option Rat) (t : Rat) :
    Within1 lo hi t ↔ LowerOK lo t ∧ UpperOK hi t := Iff.rfl

theorem lower_none (t : Rat) : LowerOK none t ↔ True := by simp [LowerOK]
theorem upper_none (t : Rat) : UpperOK none t ↔ True := by simp [UpperOK]
theorem lower_some (l t : Rat) : LowerOK (some l) t ↔ l ≤ t := by simp [LowerOK]
theorem upper_some (u t : Rat) : UpperOK (some u) t ↔ t ≤ u := by simp [UpperOK]

theorem lower_max (a b : Option Rat) (t : Rat) :
    LowerOK (optMax a b) t ↔ LowerOK a t ∧ LowerOK b t := by
  cases a <;> cases b <;> simp only [optMax, lower_none, lower_some] <;> grind

theorem upper_min (a b : Option Rat) (t : Rat) :
    UpperOK (optMin a b) t ↔ UpperOK a t ∧ UpperOK b t := by
  cases a <;> cases b <;> simp only [optMin, upper_none, upper_some] <;> grind

/-- A mapped lower bound, when the map turns `l ≤ s` into `f l ≤ t`. -/
theorem lower_map (f : Rat → Rat) (lo : Option Rat) (s t : Rat) (h : ∀ l, l ≤ s ↔ f l ≤ t) :
    LowerOK lo s ↔ LowerOK (lo.map f) t := by
  cases lo <;> simp only [Option.map, lower_none, lower_some]; exact h _

theorem upper_map (f : Rat → Rat) (hi : Option Rat) (s t : Rat) (h : ∀ u, s ≤ u ↔ t ≤ f u) :
    UpperOK hi s ↔ UpperOK (hi.map f) t := by
  cases hi <;> simp only [Option.map, upper_none, upper_some]; exact h _

/-- An upper bound of s that becomes a lower bound of t. -/
theorem upper_to_lower (f : Rat → Rat) (hi : Option Rat) (s t : Rat)
    (h : ∀ u, s ≤ u ↔ f u ≤ t) : UpperOK hi s ↔ LowerOK (hi.map f) t := by
  cases hi <;> simp only [Option.map, upper_none, upper_some, lower_none, lower_some]; exact h _

theorem lower_to_upper (f : Rat → Rat) (lo : Option Rat) (s t : Rat)
    (h : ∀ l, l ≤ s ↔ t ≤ f l) : LowerOK lo s ↔ UpperOK (lo.map f) t := by
  cases lo <;> simp only [Option.map, upper_none, upper_some, lower_none, lower_some]; exact h _

/-- The lower bound of x_k supplied by x_j: from `u_j` when `q > 0`, from `l_j` otherwise. -/
def transLo (p q : Rat) (lj uj : Option Rat) : Option Rat :=
  if 0 < q then uj.map (fun u => (p - u) / q) else lj.map (fun l => (p - l) / q)

/-- The upper bound of x_k supplied by x_j: from `l_j` when `q > 0`, from `u_j` otherwise. -/
def transHi (p q : Rat) (lj uj : Option Rat) : Option Rat :=
  if 0 < q then lj.map (fun l => (p - l) / q) else uj.map (fun u => (p - u) / q)

/-- **D4 with optional bounds:** x_j is within its bounds exactly when x_k is within the
transferred ones; an infinite bound of x_j gives no bound on the end it would supply. -/
theorem D4_transfer (p q : Rat) (lj uj : Option Rat) (xk : Rat) (hq : q ≠ 0) :
    Within1 lj uj (p - q * xk) ↔ Within1 (transLo p q lj uj) (transHi p q lj uj) xk := by
  rw [within_iff, within_iff]
  unfold transLo transHi
  by_cases h : 0 < q
  · rw [ite_eq_left h, ite_eq_left h,
      upper_to_lower _ uj _ xk (fun u => D4_pos_lower p q u xk h),
      lower_to_upper _ lj _ xk (fun l => D4_pos_upper p q l xk h)]
    exact And.comm
  · have h' : q < 0 := by grind
    rw [ite_eq_right h, ite_eq_right h,
      lower_map _ lj _ xk (fun l => D4_neg_lower p q l xk h'),
      upper_map _ uj _ xk (fun u => D4_neg_upper p q u xk h')]

/-- **D2 with optional bounds.** -/
theorem D2_within (lo hi : Option Rat) (arj ark rest p q xk : Rat) :
    Within1 lo hi (arj * (p - q * xk) + ark * xk + rest) ↔
      Within1 (lo.map (fun l => l - arj * p)) (hi.map (fun u => u - arj * p))
        ((ark - arj * q) * xk + rest) := by
  rw [within_iff, within_iff,
    lower_map _ lo _ _ (fun l => D2_lower arj ark rest p q xk l),
    upper_map _ hi _ _ (fun u => D2_upper arj ark rest p q xk u)]

/-! # D7: inward rounding for an integer x_k -/

/-- **D7.** The integers in `[lo, hi]` are the integers in `[⌈lo⌉, ⌊hi⌋]`. -/
theorem D7_round (lo hi : Rat) (n : Int) :
    (lo ≤ (n : Rat) ∧ (n : Rat) ≤ hi) ↔ (lo.ceil ≤ n ∧ n ≤ hi.floor) := by
  rw [Rat.ceil_le_iff, Rat.le_floor_iff]

/-- **D7.** Crossed rounded bounds: no integer point. -/
theorem D7_crossed (lo hi : Rat) (h : hi.floor < lo.ceil) (n : Int) :
    ¬ (lo ≤ (n : Rat) ∧ (n : Rat) ≤ hi) := by
  rw [D7_round]; omega

/-- **D7 with optional bounds.** -/
theorem D7_within (lo hi : Option Rat) (n : Int) :
    Within1 lo hi (n : Rat) ↔
      Within1 (lo.map (fun l => ((l.ceil : Int) : Rat)))
        (hi.map (fun u => ((u.floor : Int) : Rat))) (n : Rat) := by
  rw [within_iff, within_iff]
  have h1 := lower_map (fun l => ((l.ceil : Int) : Rat)) lo (n : Rat) (n : Rat)
    (fun l => by rw [Rat.intCast_le_intCast, Rat.ceil_le_iff])
  have h2 := upper_map (fun u => ((u.floor : Int) : Rat)) hi (n : Rat) (n : Rat)
    (fun u => by rw [Rat.intCast_le_intCast, Rat.le_floor_iff])
  rw [← h1, ← h2]

/-! # D5: the two problems have the same points, values and optimum -/

/-- The original problem: row i, `m` other rows, columns j, k and `n` others. The marks
`Ij`, `Ik`, `I` say which columns are integer. -/
structure Orig (m n : Nat) where
  aj : Rat
  ak : Rat
  b : Rat
  arj : Fin m → Rat
  ark : Fin m → Rat
  A : Fin m → Fin n → Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  cj : Rat
  ck : Rat
  c : Fin n → Rat
  c0 : Rat
  lj : Option Rat
  uj : Option Rat
  lk : Option Rat
  uk : Option Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  Ij : Bool
  Ik : Bool
  I : Fin n → Bool

/-- The reduced problem over x_k and the others. -/
structure Red (m n : Nat) where
  ark : Fin m → Rat
  A : Fin m → Fin n → Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  ck : Rat
  c : Fin n → Rat
  c0 : Rat
  lk : Option Rat
  uk : Option Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  Ik : Bool
  I : Fin n → Bool

variable {m n : Nat}

def Orig.q (P : Orig m n) : Rat := P.ak / P.aj
def Orig.p (P : Orig m n) : Rat := P.b / P.aj

def Orig.obj (P : Orig m n) (xj xk : Rat) (x : Fin n → Rat) : Rat :=
  P.cj * xj + P.ck * xk + dot P.c x + P.c0

def Orig.act (P : Orig m n) (xj xk : Rat) (x : Fin n → Rat) (r : Fin m) : Rat :=
  P.arj r * xj + P.ark r * xk + dot (P.A r) x

def Red.obj (Q : Red m n) (xk : Rat) (x : Fin n → Rat) : Rat :=
  Q.ck * xk + dot Q.c x + Q.c0

def Red.act (Q : Red m n) (xk : Rat) (x : Fin n → Rat) (r : Fin m) : Rat :=
  Q.ark r * xk + dot (Q.A r) x

structure Orig.Feasible (P : Orig m n) (xj xk : Rat) (x : Fin n → Rat) : Prop where
  row : P.aj * xj + P.ak * xk = P.b
  rows : ∀ r, Within1 (P.rl r) (P.ru r) (P.act xj xk x r)
  boxj : Within1 P.lj P.uj xj
  boxk : Within1 P.lk P.uk xk
  box : ∀ t, Within1 (P.xl t) (P.xu t) (x t)
  intj : P.Ij = true → IsInt xj
  intk : P.Ik = true → IsInt xk
  int : ∀ t, P.I t = true → IsInt (x t)

structure Red.Feasible (Q : Red m n) (xk : Rat) (x : Fin n → Rat) : Prop where
  rows : ∀ r, Within1 (Q.rl r) (Q.ru r) (Q.act xk x r)
  boxk : Within1 Q.lk Q.uk xk
  box : ∀ t, Within1 (Q.xl t) (Q.xu t) (x t)
  intk : Q.Ik = true → IsInt xk
  int : ∀ t, Q.I t = true → IsInt (x t)

/-- Minimisers. -/
def Orig.Optimal (P : Orig m n) (xj xk : Rat) (x : Fin n → Rat) : Prop :=
  P.Feasible xj xk x ∧ ∀ yj yk y, P.Feasible yj yk y → P.obj xj xk x ≤ P.obj yj yk y

def Red.Optimal (Q : Red m n) (xk : Rat) (x : Fin n → Rat) : Prop :=
  Q.Feasible xk x ∧ ∀ yk y, Q.Feasible yk y → Q.obj xk x ≤ Q.obj yk y

/-- The rule, bounds of x_k intersected but not rounded. -/
def reduce (P : Orig m n) : Red m n where
  ark := fun r => P.ark r - P.arj r * P.q
  A := P.A
  rl := fun r => (P.rl r).map (fun l => l - P.arj r * P.p)
  ru := fun r => (P.ru r).map (fun u => u - P.arj r * P.p)
  ck := P.ck - P.cj * P.q
  c := P.c
  c0 := P.c0 + P.cj * P.p
  lk := optMax P.lk (transLo P.p P.q P.lj P.uj)
  uk := optMin P.uk (transHi P.p P.q P.lj P.uj)
  xl := P.xl
  xu := P.xu
  Ik := P.Ik
  I := P.I

/-- The rule as the rows state it: the bounds rounded inward when x_k is integer. -/
def reduceRounded (P : Orig m n) : Red m n :=
  { reduce P with
    lk := if P.Ik then (reduce P).lk.map (fun l => ((l.ceil : Int) : Rat)) else (reduce P).lk
    uk := if P.Ik then (reduce P).uk.map (fun u => ((u.floor : Int) : Rat)) else (reduce P).uk }

/-- What the rule needs: two nonzero entries, and if x_j is integer then x_k is integer and
`q` and `p` are integers (nothing for a continuous x_j: **D6 (a)**). -/
structure Applies (P : Orig m n) : Prop where
  hj : P.aj ≠ 0
  hk : P.ak ≠ 0
  int : P.Ij = true → P.Ik = true ∧ IsInt P.q ∧ IsInt P.p

/-- **D6 (b).** Integers `q`, `p`, `x_k` give an integer `p − q·x_k`. -/
theorem D6b_integral (p q xk : Rat) (hp : IsInt p) (hq : IsInt q) (hx : IsInt xk) :
    IsInt (p - q * xk) := by
  obtain ⟨a, rfl⟩ := hp; obtain ⟨b, rfl⟩ := hq; obtain ⟨c, rfl⟩ := hx
  exact ⟨a - b * c, by rw [Rat.intCast_sub, Rat.intCast_mul]⟩

/-- The objective value is the same at the expanded point (constant included). -/
theorem D5_value (P : Orig m n) (xk : Rat) (x : Fin n → Rat) :
    P.obj (P.p - P.q * xk) xk x = (reduce P).obj xk x := by
  unfold Orig.obj Red.obj reduce; grind

/-- Every other row: its activity at the expanded point is the reduced activity plus the
shift `a_rj·p`. -/
theorem D5_activity (P : Orig m n) (xk : Rat) (x : Fin n → Rat) (r : Fin m) :
    P.act (P.p - P.q * xk) xk x r = (reduce P).act xk x r + P.arj r * P.p := by
  unfold Orig.act Red.act reduce; grind

/-- **D5 (a).** A feasible point of the original has `x_j = p − q·x_k`; without x_j it is
feasible for the reduced problem, with the same value. (Needs no integrality of p, q.) -/
theorem D5a_drop (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (xj xk : Rat) (x : Fin n → Rat)
    (h : P.Feasible xj xk x) :
    xj = P.p - P.q * xk ∧ (reduce P).Feasible xk x ∧ (reduce P).obj xk x = P.obj xj xk x := by
  have e : xj = P.p - P.q * xk := (D1_row_iff_pq _ _ _ _ _ hj).mp h.row
  subst e
  refine ⟨rfl, ⟨?_, ?_, h.box, h.intk, h.int⟩, (D5_value P xk x).symm⟩
  · intro r; exact (D2_within _ _ _ _ _ _ _ _).mp (h.rows r)
  · have h1 := (D4_transfer P.p P.q P.lj P.uj xk (q_ne_zero _ _ hj hk)).mp h.boxj
    have h2 := h.boxk
    rw [within_iff] at h1 h2 ⊢
    exact ⟨(lower_max _ _ _).mpr ⟨h2.1, h1.1⟩, (upper_min _ _ _).mpr ⟨h2.2, h1.2⟩⟩

/-- **D5 (b), with D6 (a) and (b).** A feasible point of the reduced problem, expanded by
`x_j = p − q·x_k`, is feasible for the original (row i exactly, x_j inside its bounds and
integer if marked), with the same value. -/
theorem D5b_expand (P : Orig m n) (hP : Applies P) (xk : Rat) (x : Fin n → Rat)
    (h : (reduce P).Feasible xk x) :
    P.Feasible (P.p - P.q * xk) xk x ∧
      P.obj (P.p - P.q * xk) xk x = (reduce P).obj xk x := by
  have hb := h.boxk
  rw [within_iff] at hb
  have h1 := (lower_max _ _ _).mp hb.1
  have h2 := (upper_min _ _ _).mp hb.2
  refine ⟨⟨(D1_row_iff_pq _ _ _ _ _ hP.hj).mpr rfl, ?_, ?_, ⟨h1.1, h2.1⟩, h.box, ?_,
    h.intk, h.int⟩, D5_value P xk x⟩
  · intro r; exact (D2_within _ _ _ _ _ _ _ _).mpr (h.rows r)
  · exact (D4_transfer P.p P.q P.lj P.uj xk (q_ne_zero _ _ hP.hj hP.hk)).mpr ⟨h1.2, h2.2⟩
  · intro hi
    obtain ⟨hk, hq, hp⟩ := hP.int hi
    exact D6b_integral _ _ _ hp hq (h.intk hk)

/-- **D7 inside D5.** Rounding the bounds of an integer x_k changes no feasible point (and
the objective is untouched), so D5 holds for the rounded problem too. -/
theorem D5_rounded (P : Orig m n) (xk : Rat) (x : Fin n → Rat) :
    ((reduceRounded P).Feasible xk x ↔ (reduce P).Feasible xk x) ∧
      (reduceRounded P).obj xk x = (reduce P).obj xk x := by
  refine ⟨?_, rfl⟩
  have key : P.Ik = true → IsInt xk →
      (Within1 (reduceRounded P).lk (reduceRounded P).uk xk ↔
        Within1 (reduce P).lk (reduce P).uk xk) := by
    intro hk ⟨z, hz⟩
    subst hz
    simp only [reduceRounded, hk, ite_true]
    exact (D7_within _ _ z).symm
  have key' : P.Ik = false →
      (Within1 (reduceRounded P).lk (reduceRounded P).uk xk ↔
        Within1 (reduce P).lk (reduce P).uk xk) := by
    intro hk; simp [reduceRounded, hk]
  constructor
  · intro h
    refine ⟨h.rows, ?_, h.box, h.intk, h.int⟩
    cases hk : P.Ik with
    | true => exact (key hk (h.intk hk)).mp h.boxk
    | false => exact (key' hk).mp h.boxk
  · intro h
    refine ⟨h.rows, ?_, h.box, h.intk, h.int⟩
    cases hk : P.Ik with
    | true => exact (key hk (h.intk hk)).mpr h.boxk
    | false => exact (key' hk).mpr h.boxk

/-- **D5 (c), infeasibility.** -/
theorem D5c_infeasible (P : Orig m n) (hP : Applies P) :
    (¬ ∃ xj xk x, P.Feasible xj xk x) ↔ ¬ ∃ xk x, (reduceRounded P).Feasible xk x := by
  constructor
  · rintro h ⟨xk, x, hx⟩
    exact h ⟨_, xk, x, (D5b_expand P hP xk x ((D5_rounded P xk x).1.mp hx)).1⟩
  · rintro h ⟨xj, xk, x, hx⟩
    exact h ⟨xk, x, (D5_rounded P xk x).1.mpr (D5a_drop P hP.hj hP.hk xj xk x hx).2.1⟩

/-- **D5 (c), the values.** The two problems attain the same objective values, so one is
unbounded exactly when the other is. -/
theorem D5c_values (P : Orig m n) (hP : Applies P) (v : Rat) :
    (∃ xj xk x, P.Feasible xj xk x ∧ P.obj xj xk x = v) ↔
      ∃ xk x, (reduceRounded P).Feasible xk x ∧ (reduceRounded P).obj xk x = v := by
  constructor
  · rintro ⟨xj, xk, x, hx, hv⟩
    obtain ⟨_, h1, h2⟩ := D5a_drop P hP.hj hP.hk xj xk x hx
    exact ⟨xk, x, (D5_rounded P xk x).1.mpr h1, by rw [(D5_rounded P xk x).2, h2, hv]⟩
  · rintro ⟨xk, x, hx, hv⟩
    obtain ⟨h1, h2⟩ := D5b_expand P hP xk x ((D5_rounded P xk x).1.mp hx)
    exact ⟨_, xk, x, h1, by rw [h2, ← (D5_rounded P xk x).2, hv]⟩

/-- **D5 (c), an optimal reduced point expands to an optimal point.** -/
theorem D5c_optimal_expands (P : Orig m n) (hP : Applies P) (xk : Rat) (x : Fin n → Rat)
    (h : (reduceRounded P).Optimal xk x) : P.Optimal (P.p - P.q * xk) xk x := by
  obtain ⟨h1, h2⟩ := D5b_expand P hP xk x ((D5_rounded P xk x).1.mp h.1)
  refine ⟨h1, ?_⟩
  intro yj yk y hy
  obtain ⟨_, h3, h4⟩ := D5a_drop P hP.hj hP.hk yj yk y hy
  have := h.2 yk y ((D5_rounded P yk y).1.mpr h3)
  rw [(D5_rounded P xk x).2, (D5_rounded P yk y).2] at this
  rw [h2, ← h4]; exact this

/-- **D5 (c), an optimal original point, x_j dropped, is optimal for the reduced problem.** -/
theorem D5c_optimal_drops (P : Orig m n) (hP : Applies P) (xj xk : Rat) (x : Fin n → Rat)
    (h : P.Optimal xj xk x) : (reduceRounded P).Optimal xk x := by
  obtain ⟨_, h1, h2⟩ := D5a_drop P hP.hj hP.hk xj xk x h.1
  refine ⟨(D5_rounded P xk x).1.mpr h1, ?_⟩
  intro yk y hy
  obtain ⟨h3, h4⟩ := D5b_expand P hP yk y ((D5_rounded P yk y).1.mp hy)
  have := h.2 _ _ _ h3
  rw [(D5_rounded P xk x).2, (D5_rounded P yk y).2, h2, ← h4]; exact this

/-- A hand-built model: `x_j + 2·x_k = 4`; `x_j + x_k + x_l ≤ 10`; `x_k − x_l ≥ −3`;
`min 3·x_j + x_k + 2·x_l + 5`; x_j in [0, 2], x_k in [0, 5], `x_l ≥ 0`. -/
def exampleP : Orig 2 1 where
  aj := 1
  ak := 2
  b := 4
  arj := fun r => if r = 0 then 1 else 0
  ark := fun _ => 1
  A := fun r _ => if r = 0 then 1 else -1
  rl := fun r => if r = 0 then none else some (-3)
  ru := fun r => if r = 0 then some 10 else none
  cj := 3
  ck := 1
  c := fun _ => 2
  c0 := 5
  lj := some 0
  uj := some 2
  lk := some 0
  uk := some 5
  xl := fun _ => some 0
  xu := fun _ => none
  Ij := false
  Ik := false
  I := fun _ => false

/-- **D5, the example's numbers.** Reduced: `−x_k + x_l ≤ 6`; the row without x_j unchanged;
cost `−5·x_k + 2·x_l + 17`; x_k in [1, 2]. -/
theorem D5_example :
    (reduce exampleP).ark 0 = -1 ∧ (reduce exampleP).ru 0 = some 6 ∧
    (reduce exampleP).rl 0 = none ∧ (reduce exampleP).ark 1 = 1 ∧
    (reduce exampleP).rl 1 = some (-3) ∧ (reduce exampleP).ru 1 = none ∧
    (reduce exampleP).ck = -5 ∧ (reduce exampleP).c0 = 17 ∧
    (reduce exampleP).lk = some 1 ∧ (reduce exampleP).uk = some 2 := by
  decide +kernel

/-! # D6: integrality -/

/-- **D6 (c).** `q` an integer, `p` not: row i has no integer point. -/
theorem D6c_no_integer_point (aj ak b : Rat) (hj : aj ≠ 0) (hq : IsInt (ak / aj))
    (hp : ¬ IsInt (b / aj)) (xj xk : Int) : ¬ (aj * (xj : Rat) + ak * (xk : Rat) = b) := by
  intro h
  have e := (D1_row_iff_pq _ _ _ _ _ hj).mp h
  obtain ⟨Q, hQ⟩ := hq
  apply hp
  refine ⟨xj + Q * xk, ?_⟩
  rw [Rat.intCast_add, Rat.intCast_mul, ← hQ]; grind

/-- **D6 (d).** `2·x_j + x_k = 3`, both integer: removing x_j has `q = 1/2`; the integer
`x_k = 0` expands to `x_j = 3/2`, a point gained. Removing x_k instead (its ratio is 2, its
constant 3) keeps integrality; so does removing x_j in `x_j + 2·x_k = 3`. -/
theorem D6d_roles :
    ¬ IsInt (1 / 2) ∧ (3 / 2 - 1 / 2 * 0 : Rat) = 3 / 2 ∧ ¬ IsInt (3 / 2) ∧
    (IsInt (2 / 1) ∧ IsInt (3 / 1)) ∧
    (∀ xj : Int, IsInt (3 - 2 * (xj : Rat)) ∧ 2 * (xj : Rat) + (3 - 2 * (xj : Rat)) = 3) ∧
    (∀ xk : Int, IsInt (3 - 2 * (xk : Rat)) ∧ (3 - 2 * (xk : Rat)) + 2 * (xk : Rat) = 3) := by
  have key : ∀ z : Int, IsInt (3 - 2 * (z : Rat)) :=
    fun z => D6b_integral 3 2 _ ⟨3, rfl⟩ ⟨2, rfl⟩ ⟨z, rfl⟩
  exact ⟨not_isInt_of_den _ (by decide +kernel), by decide +kernel,
    not_isInt_of_den _ (by decide +kernel), ⟨⟨2, by decide +kernel⟩, ⟨3, by decide +kernel⟩⟩,
    fun z => ⟨key z, by grind⟩, fun z => ⟨key z, by grind⟩⟩

/-- **D6 (d), neither role.** `2·x_j + 3·x_k = 5` has the integer point (1, 1), but neither
ratio (3/2, 2/3) is an integer: the rule leaves the row, and must not call it infeasible. -/
theorem D6d_neither_role :
    (2 * ((1 : Int) : Rat) + 3 * ((1 : Int) : Rat) = 5) ∧ ¬ IsInt (3 / 2) ∧ ¬ IsInt (2 / 3) :=
  ⟨by decide +kernel, not_isInt_of_den _ (by decide +kernel),
    not_isInt_of_den _ (by decide +kernel)⟩

/-- **D6 (e).** `x_j + x_k = 1`, both in [0, 1], x_j integer, x_k continuous: removing the
integer x_j leaves `x_k ∈ [0, 1]`, and the reduced point `x_k = 1/2` expands to `x_j = 1/2`:
gained, even though `q = p = 1` are integers. The original has only x_k = 0 and x_k = 1. -/
theorem D6e_integer_removed :
    ((0 : Rat) ≤ 1 / 2 ∧ (1 / 2 : Rat) ≤ 1) ∧ (1 - 1 * (1 / 2) : Rat) = 1 / 2 ∧
    ¬ IsInt (1 / 2) ∧
    ∀ (xj : Int) (xk : Rat), (xj : Rat) + xk = 1 → 0 ≤ xk → xk ≤ 1 → xk = 0 ∨ xk = 1 := by
  refine ⟨by decide +kernel, by decide +kernel, not_isInt_of_den _ (by decide +kernel), ?_⟩
  intro xj xk h h0 h1
  have a1 : (xj : Rat) ≤ ((1 : Int) : Rat) := by rw [show ((1 : Int) : Rat) = 1 from rfl]; grind
  have a2 : ((0 : Int) : Rat) ≤ (xj : Rat) := by rw [show ((0 : Int) : Rat) = 0 from rfl]; grind
  have b1 := Rat.intCast_le_intCast.mp a1
  have b2 := Rat.intCast_le_intCast.mp a2
  have : xj = 0 ∨ xj = 1 := by omega
  rcases this with rfl | rfl
  · right; rw [show ((0 : Int) : Rat) = 0 from rfl] at h; grind
  · left; rw [show ((1 : Int) : Rat) = 1 from rfl] at h; grind

/-! # D8: a ratio that is integral only within a tolerance -/

/-- **D8, the wide reading refuted.** "x_j is not an integer for EVERY integer x_k with
`|x_k| ≥ 1/(2·|q − q̂|)`" is false: `q = 1 + 10⁻¹⁰`, `q̂ = 1`, `p = 0`, `x_k = 10¹⁰`
(`≥ 5·10⁹`) gives the integer `x_j = −(10¹⁰ + 1)`. -/
theorem D8_not_for_every :
    (1 / (2 * ((1 + 1 / 10 ^ 10) - 1)) : Rat) ≤ 10 ^ 10 ∧
    (0 - (1 + 1 / 10 ^ 10) * ((10 ^ 10 : Int) : Rat) : Rat) = ((-(10 ^ 10 + 1) : Int) : Rat) := by
  decide +kernel

/-- **D8, the exact form.** `q` not an integer: of two consecutive integers `n`, `n + 1` at
least one gives a non-integer x_j. So a box with two integers is already wide enough. -/
theorem D8_two_neighbours (p q : Rat) (hq : ¬ IsInt q) (k : Int) :
    ¬ (IsInt (p - q * (k : Rat)) ∧ IsInt (p - q * ((k + 1 : Int) : Rat))) := by
  rintro ⟨⟨a, ha⟩, ⟨b, hb⟩⟩
  apply hq
  refine ⟨a - b, ?_⟩
  rw [Rat.intCast_add, show ((1 : Int) : Rat) = 1 from rfl] at hb
  rw [Rat.intCast_sub, ← ha, ← hb]; grind

/-- **D8, as an equivalence.** Every integer x_k gives an integer x_j exactly when both
`p` and `q` are integers. -/
theorem D8_iff (p q : Rat) :
    (∀ k : Int, IsInt (p - q * (k : Rat))) ↔ (IsInt p ∧ IsInt q) := by
  constructor
  · intro h
    refine ⟨?_, ?_⟩
    · have h0 := h 0
      rw [show ((0 : Int) : Rat) = 0 from rfl] at h0
      have e : p - q * 0 = p := by grind
      rwa [e] at h0
    · apply Classical.byContradiction
      intro hq; exact D8_two_neighbours p q hq 0 ⟨h 0, h (0 + 1)⟩
  · rintro ⟨hp, hq⟩ k
    exact D6b_integral p q _ hp hq ⟨k, rfl⟩

/-- **D8, the example.** `|q − 1| = 10⁻¹⁰ ≤ 10⁻⁹`; `x_k = 10¹⁰/2` gives
`x_j = −5000000000.5`, exactly 1/2 from the integers on both sides, so not an integer. -/
theorem D8_example :
    ((1 + 1 / 10 ^ 10 : Rat) - 1 ≤ 1 / 10 ^ 9) ∧
    (0 - (1 + 1 / 10 ^ 10) * ((5 * 10 ^ 9 : Int) : Rat) : Rat)
      = ((-(5 * 10 ^ 9) : Int) : Rat) - 1 / 2 ∧
    ¬ IsInt (0 - (1 + 1 / 10 ^ 10) * ((5 * 10 ^ 9 : Int) : Rat)) :=
  ⟨by decide +kernel, by decide +kernel, not_isInt_of_den _ (by decide +kernel)⟩

/-- `|u| ≤ c`, written with the two inequalities. -/
theorem abs_le_iff {u c : Rat} : u.abs ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs; split <;> grind

theorem abs_nonneg' (u : Rat) : 0 ≤ u.abs := by unfold Rat.abs; split <;> grind

theorem abs_mul' (u v : Rat) : (u * v).abs = u.abs * v.abs := by
  have hn : ∀ w : Rat, 0 ≤ w → w.abs = w := fun w h => by unfold Rat.abs; split <;> grind
  have hm : ∀ w : Rat, w ≤ 0 → w.abs = -w := fun w h => by unfold Rat.abs; split <;> grind
  rcases Rat.le_total (a := 0) (b := u) with hu | hu <;>
    rcases Rat.le_total (a := 0) (b := v) with hv | hv
  · rw [hn u hu, hn v hv, hn _ (Rat.mul_nonneg hu hv)]
  · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
    rw [hn u hu, hm v hv, hm _ (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
    rw [hm u hu, hn v hv, hm _ (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
    rw [hm u hu, hm v hv, hn _ (by grind)]; grind

theorem abs_add_le' (u v : Rat) : (u + v).abs ≤ u.abs + v.abs := by
  have h1 := abs_le_iff.mp (Rat.le_refl (a := u.abs))
  have h2 := abs_le_iff.mp (Rat.le_refl (a := v.abs))
  exact abs_le_iff.mpr ⟨by grind, by grind⟩

/-- **D8, the distance.** With `|x_k| ≤ M`: `x_j = p − q·x_k` is within
`|q − q̂|·M + |p − p̂|` of the integer `X = p̂ − q̂·x_k`. -/
theorem D8_distance (p q M : Rat) (P Q xk : Int) (hM : (xk : Rat).abs ≤ M) :
    ((p - q * (xk : Rat)) - ((P - Q * xk : Int) : Rat)).abs
      ≤ (q - (Q : Rat)).abs * M + (p - (P : Rat)).abs := by
  have e : (p - q * (xk : Rat)) - ((P - Q * xk : Int) : Rat)
      = (-(q - (Q : Rat))) * (xk : Rat) + (p - (P : Rat)) := by
    rw [Rat.intCast_sub, Rat.intCast_mul]; grind
  have hneg : (-(q - (Q : Rat))).abs = (q - (Q : Rat)).abs := by
    have := abs_mul' (-1) (q - (Q : Rat))
    rw [show ((-1 : Rat)).abs = 1 by decide +kernel] at this
    rw [show -(q - (Q : Rat)) = -1 * (q - (Q : Rat)) by grind, this]; grind
  have h1 := abs_add_le' ((-(q - (Q : Rat))) * (xk : Rat)) (p - (P : Rat))
  have h2 := Rat.mul_nonneg (abs_nonneg' (q - (Q : Rat))) (show 0 ≤ M - (xk : Rat).abs by grind)
  rw [abs_mul', hneg] at h1
  rw [e]; grind

/-- **D8, the nearest integer is unique.** Two integers closer than 1/2 to the same number
are equal. -/
theorem D8_nearest_unique (t : Rat) (X Z : Int) (hX : (t - (X : Rat)).abs < 1 / 2)
    (hZ : (t - (Z : Rat)).abs < 1 / 2) : Z = X := by
  have h1 := abs_le_iff.mp (Rat.le_refl (a := (t - (X : Rat)).abs))
  have h2 := abs_le_iff.mp (Rat.le_refl (a := (t - (Z : Rat)).abs))
  have a : (Z : Rat) < ((X + 1 : Int) : Rat) := by
    rw [Rat.intCast_add, show ((1 : Int) : Rat) = 1 from rfl]; grind
  have b : (X : Rat) < ((Z + 1 : Int) : Rat) := by
    rw [Rat.intCast_add, show ((1 : Int) : Rat) = 1 from rfl]; grind
  have := Rat.intCast_lt_intCast.mp a
  have := Rat.intCast_lt_intCast.mp b
  omega

/-- **D8, what the code may assume.** `|x_k| ≤ M` and `δ = |q − q̂|·M + |p − p̂| < 1/2`:
`X = p̂ − q̂·x_k` is the only integer closer than 1/2 to x_j, it is within δ, and putting it
in row i misses `b` by at most `|a_j|·δ`. -/
theorem D8_rounding (aj ak b M : Rat) (P Q xk : Int) (hj : aj ≠ 0) (hM : (xk : Rat).abs ≤ M)
    (hd : (ak / aj - (Q : Rat)).abs * M + (b / aj - (P : Rat)).abs < 1 / 2) :
    ((b / aj - ak / aj * (xk : Rat)) - ((P - Q * xk : Int) : Rat)).abs
        ≤ (ak / aj - (Q : Rat)).abs * M + (b / aj - (P : Rat)).abs ∧
    (∀ Z : Int, ((b / aj - ak / aj * (xk : Rat)) - (Z : Rat)).abs < 1 / 2 → Z = P - Q * xk) ∧
    (aj * ((P - Q * xk : Int) : Rat) + ak * (xk : Rat) - b).abs
        ≤ aj.abs * ((ak / aj - (Q : Rat)).abs * M + (b / aj - (P : Rat)).abs) := by
  have h1 := D8_distance (b / aj) (ak / aj) M P Q xk hM
  refine ⟨h1, fun Z hZ => D8_nearest_unique _ _ Z (by grind) hZ, ?_⟩
  have hr := (D1_row_iff_pq aj ak b (b / aj - ak / aj * (xk : Rat)) (xk : Rat) hj).mpr rfl
  have e : aj * ((P - Q * xk : Int) : Rat) + ak * (xk : Rat) - b
      = (-aj) * ((b / aj - ak / aj * (xk : Rat)) - ((P - Q * xk : Int) : Rat)) := by grind
  have hneg : (-aj).abs = aj.abs := by
    have := abs_mul' (-1) aj
    rw [show ((-1 : Rat)).abs = 1 by decide +kernel] at this
    rw [show -aj = -1 * aj by grind, this]; grind
  rw [e, abs_mul', hneg]
  have := Rat.mul_nonneg (abs_nonneg' aj) (show 0 ≤
    ((ak / aj - (Q : Rat)).abs * M + (b / aj - (P : Rat)).abs) -
    ((b / aj - ak / aj * (xk : Rat)) - ((P - Q * xk : Int) : Rat)).abs by grind)
  grind

/-- **D8, integer bounds survive the rounding.** `x_j` within integer bounds and an integer
`X` closer than 1/2 to it: `X` is within them too. -/
theorem D8_box_kept (t : Rat) (X L U : Int) (hX : (t - (X : Rat)).abs < 1 / 2)
    (hl : (L : Rat) ≤ t) (hu : t ≤ (U : Rat)) : L ≤ X ∧ X ≤ U := by
  have h1 := abs_le_iff.mp (Rat.le_refl (a := (t - (X : Rat)).abs))
  have a : (L : Rat) < ((X + 1 : Int) : Rat) := by
    rw [Rat.intCast_add, show ((1 : Int) : Rat) = 1 from rfl]; grind
  have b : (X : Rat) < ((U + 1 : Int) : Rat) := by
    rw [Rat.intCast_add, show ((1 : Int) : Rat) = 1 from rfl]; grind
  have := Rat.intCast_lt_intCast.mp a
  have := Rat.intCast_lt_intCast.mp b
  omega

/-- **D8, the bound is attained, and points are gained.** `x_j + (1 + 10⁻¹⁰)·x_k = 0`,
`|x_k| ≤ 10⁹`: at `x_k = 10⁹` the rounded `x_j = −10⁹` misses the row by exactly
`1/10 = |a_j|·|q − 1|·M` (below 1/2, far above 10⁻⁹); and the only integer point of the exact
row with `|x_k| ≤ 10⁹` is (0, 0). -/
theorem D8_attained :
    (1 * ((-(10 ^ 9) : Int) : Rat) + (1 + 1 / 10 ^ 10) * ((10 ^ 9 : Int) : Rat) - 0 : Rat) = 1 / 10 ∧
    ((1 : Rat).abs * (((1 + 1 / 10 ^ 10) / 1 - ((1 : Int) : Rat)).abs * 10 ^ 9
      + ((0 : Rat) / 1 - ((0 : Int) : Rat)).abs) = 1 / 10) ∧
    ∀ xj xk : Int, -(10 ^ 9) ≤ xk → xk ≤ 10 ^ 9 →
      (xj : Rat) + (1 + 1 / 10 ^ 10) * (xk : Rat) = 0 → xj = 0 ∧ xk = 0 := by
  refine ⟨by decide +kernel, by decide +kernel, ?_⟩
  intro xj xk h1 h2 h
  have e : ((10 ^ 10 * xj + (10 ^ 10 + 1) * xk : Int) : Rat) = ((0 : Int) : Rat) := by
    rw [Rat.intCast_add, Rat.intCast_mul, Rat.intCast_mul,
      show ((10 ^ 10 : Int) : Rat) = 10000000000 by decide +kernel,
      show ((10 ^ 10 + 1 : Int) : Rat) = 10000000001 by decide +kernel,
      show ((0 : Int) : Rat) = 0 from rfl]
    grind
  have := Rat.intCast_inj.mp e
  omega

/-! # D9: where the claims stop -/

/-- **D9 (a).** `a_j = 0`: the row says `a_k·x_k = b` and nothing about x_j; two points with
different x_j satisfy `0·x_j + 1·x_k = 1`, so no formula gives x_j from x_k. -/
theorem D9a_zero_pivot :
    (∀ ak b xj xk : Rat, 0 * xj + ak * xk = b ↔ ak * xk = b) ∧
    ¬ ∃ f : Rat → Rat, ∀ xj xk : Rat, 0 * xj + 1 * xk = 1 → xj = f xk := by
  refine ⟨fun ak b xj xk => by grind, ?_⟩
  rintro ⟨f, hf⟩
  have h0 := hf 0 1 (by grind)
  have h1 := hf 1 1 (by grind)
  grind

/-- **D9 (b).** Row i rewritten by its own substitution is `0 = 0`: it is removed, not kept. -/
theorem D9b_own_row (aj ak b : Rat) (hj : aj ≠ 0) :
    ak - aj * (ak / aj) = 0 ∧ b - aj * (b / aj) = 0 := by
  have h1 := div_mul_cancel' ak aj hj
  have h2 := div_mul_cancel' b aj hj
  exact ⟨by grind, by grind⟩

/-- **D9 (c).** Three active columns: the substitution puts BOTH remaining columns in every
rewritten row, and the bound `x_j ≥ 0` of `x_j + x_k + x_l = 1` becomes the row
`x_k + x_l ≤ 1`, which no pair of upper bounds on x_k and x_l expresses. -/
theorem D9c_three_columns :
    (∀ arj ark arl rest p q s xk xl : Rat,
      arj * (p - q * xk - s * xl) + ark * xk + arl * xl + rest =
        (ark - arj * q) * xk + (arl - arj * s) * xl + rest + arj * p) ∧
    ¬ ∃ uk ul : Rat, ∀ xk xl : Rat, 0 ≤ 1 - xk - xl ↔ (xk ≤ uk ∧ xl ≤ ul) := by
  refine ⟨fun arj ark arl rest p q s xk xl => by grind, ?_⟩
  rintro ⟨uk, ul, h⟩
  have h1 := (h 1 0).mp (by decide +kernel)
  have h2 := (h 0 1).mp (by decide +kernel)
  have h3 := (h 1 1).mpr ⟨h1.1, h2.2⟩
  exact absurd h3 (by decide +kernel)

/-- **D9 (e), too tight loses points.** A lower bound of x_k too high by `ε > 0` loses the
true end `lo` itself (feasible whenever `lo ≤ hi`); too low an upper bound loses `hi`. -/
theorem D9e_inward_loses (lo hi ε : Rat) (hε : 0 < ε) (h : lo ≤ hi) :
    (lo ≤ lo ∧ lo ≤ hi ∧ ¬ lo + ε ≤ lo) ∧ (lo ≤ hi ∧ hi ≤ hi ∧ ¬ hi ≤ hi - ε) := by grind

/-- **D9 (e), outward by ε costs at most `|q|·ε`.** Both signs of q, both ends of x_k: no
point is lost, and x_j leaves the bound that supplied the end by at most `|q|·ε`. -/
theorem D9e_outward (p q l u xk ε : Rat) :
    (0 < q → (p - u) / q - ε ≤ xk → p - q * xk ≤ u + q * ε) ∧
    (0 < q → xk ≤ (p - l) / q + ε → l - q * ε ≤ p - q * xk) ∧
    (q < 0 → (p - l) / q - ε ≤ xk → l - (-q) * ε ≤ p - q * xk) ∧
    (q < 0 → xk ≤ (p - u) / q + ε → p - q * xk ≤ u + (-q) * ε) := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> intro hq h
  · have := (D4_pos_lower p q u (xk + ε) hq).mpr (by grind); grind
  · have := (D4_pos_upper p q l (xk - ε) hq).mpr (by grind); grind
  · have := (D4_neg_lower p q l (xk + ε) hq).mpr (by grind); grind
  · have := (D4_neg_upper p q u (xk - ε) hq).mpr (by grind); grind

/-- **D9 (e), attained:** at the loosened lower end x_j is out by exactly `q·ε`. -/
theorem D9e_attained (p q u ε : Rat) (hq : q ≠ 0) :
    p - q * ((p - u) / q - ε) = u + q * ε := by
  have := div_mul_cancel' (p - u) q hq; grind

/-- **D9 (e), with inward rounding the error is a whole integer.** `x + 2y = 4`, `x ≤ 2`, y
integer: the true lower end is 1 and `⌈1⌉ = 1`; computed too high by 10⁻¹² it rounds to 2
and the feasible integer y = 1 (x = 2) is lost. -/
theorem D9e_rounding_loses_an_integer :
    ((1 : Rat)).ceil = 1 ∧ ((1 : Rat) + 1 / 10 ^ 12).ceil = 2 ∧
      (2 : Rat) + 2 * ((1 : Int) : Rat) = 4 ∧ (2 : Rat) ≤ 2 := by
  decide +kernel

/-- **D9 (f), "a point gained" refuted.** An inequality row treated as an equation gains
nothing: every expanded point satisfies the inequality (with equality). -/
theorem D9f_gained_refuted (aj ak b xk : Rat) (hj : aj ≠ 0) :
    aj * (b / aj - ak / aj * xk) + ak * xk ≤ b := by
  rw [(D1_row_iff_pq aj ak b _ xk hj).mpr rfl]; exact Rat.le_refl

/-- **D9 (f), what is true: points, and the optimum, are lost.** `min x + y`, `x + y ≤ 1`,
x and y in [0, 1]: (0, 0) is feasible with value 0; it is not on the equation, and every point
of the equation has value 1. -/
theorem D9f_point_lost :
    ((0 : Rat) + 0 ≤ 1 ∧ (0 : Rat) ≠ 1 - 1 * 0) ∧
    ∀ y : Rat, (1 - 1 * y) + y = 1 := by
  refine ⟨by decide +kernel, fun y => by grind⟩

end DoubletonEquations

open DoubletonEquations
#print axioms D1_row_iff
#print axioms D1_row_iff_pq
#print axioms D2_activity
#print axioms D2_lower
#print axioms D2_upper
#print axioms D2_fill
#print axioms D2_cancel
#print axioms D3_objective
#print axioms D4_pos
#print axioms D4_neg
#print axioms D4_pos_lower
#print axioms D4_pos_upper
#print axioms D4_neg_lower
#print axioms D4_neg_upper
#print axioms D4_transfer
#print axioms D4_example_same_signs
#print axioms D4_example_opposite_signs
#print axioms D5a_drop
#print axioms D5b_expand
#print axioms D5_activity
#print axioms D5_rounded
#print axioms D5c_infeasible
#print axioms D5c_values
#print axioms D5c_optimal_expands
#print axioms D5c_optimal_drops
#print axioms D5_example
#print axioms D5_value
#print axioms D6b_integral
#print axioms D6c_no_integer_point
#print axioms D6d_roles
#print axioms D6d_neither_role
#print axioms D6e_integer_removed
#print axioms D7_round
#print axioms D7_crossed
#print axioms D7_within
#print axioms D8_not_for_every
#print axioms D8_two_neighbours
#print axioms D8_iff
#print axioms D8_example
#print axioms D8_distance
#print axioms D8_nearest_unique
#print axioms D8_rounding
#print axioms D8_box_kept
#print axioms D8_attained
#print axioms D9a_zero_pivot
#print axioms D9b_own_row
#print axioms D9c_three_columns
#print axioms D9e_inward_loses
#print axioms D9e_outward
#print axioms D9e_attained
#print axioms D9e_rounding_loses_an_integer
#print axioms D9f_gained_refuted
#print axioms D9f_point_lost
