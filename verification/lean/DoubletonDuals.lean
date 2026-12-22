/-
  DoubletonDuals.lean — exact-arithmetic claims behind the DUAL and BASIS postsolve of the
  presolve rule "doubleton equations" (SPECIFICATION-v0.2.md §7.8, last bullet; group MPR-04).
  The primal side is DoubletonEquations.lean, whose structures (`Orig`, `Red`, `reduce`) and
  theorems D1, D2, D4, D5 are copied here unchanged, up to the mark "end of the copy".

  The rule.  Row i is `a_j·x_j + a_k·x_k = b`; `q = a_k/a_j`, `p = b/a_j`, `x_j = p − q·x_k`.
  `m` is the number of OTHER rows and `n` of other columns: the original has m + 1 rows.
  Duals: `d_v = c_v − Σ_r a_rv·y_r`; a row at its lower end has y ≥ 0, at its upper end y ≤ 0.

  The postsolve is written as a `Choice`:
    `keep`     x_k is basic (or nonbasic free): x_j basic, x_k as it was,       y_i = `yJ`;
    `own E`    x_k rests on its OWN bound at the end E: x_j basic, x_k there,   y_i = `yJ`;
    `trans E`  x_k rests on the TRANSFERRED end E: x_k basic, x_j nonbasic at
               the bound that supplied the end (`Orig.jEnd`),                   y_i = `yK`.
  `PrimalOK` says the end is one x_k is at; `DualOK` says d'_k has the sign of the end.
  `choose` is the function a program computes; `leansOn` is its choice of the end.

  Map.  Y1 `Y1_identity`, `Y1_other_columns` · Y2 `Y2_xj_basic` · Y3 `Y3_transferred`,
  `Y3_sign`, `Y3_rests_on_its_bound`, `Y3_four_cases` · Y4 `Y4a_…` to `Y4d_…` · Y5
  `Y5_primal`, `Y5_dual`, `Y5_KKT`, `Y5_choose`, `Y5_optimal`, `Y5_free_row_refuted` · Y6
  `Y6_count`, `Y6_nonsingular`, `Y6_spans`, `Y6c_…` · Y7 `Y7_…` · Y8 `Y8_optimal_basis`, `Y8_choose`, `Y8_example` ·
  Y9 `Y9a_…` to `Y9c_…`.  Refuted statements have `refuted` in their names.

  Exact arithmetic over `Rat`; nothing here is about doubles.  Self-contained; core Lean only.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean DoubletonDuals.lean
-/

namespace DoubletonDuals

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

/-! # end of the copy -/

/-! # Sums (copied from ExtendedBasis.lean) -/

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

theorem sumN_sub (n : Nat) (f g : Fin n → Rat) :
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  have h := sumN_add n f (fun j => (-1) * g j)
  have e : (fun j => f j + (-1) * g j) = (fun j => f j - g j) := by funext j; grind
  rw [e] at h; rw [h, sumN_mul]; grind

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

theorem sumN_nonneg : ∀ (n : Nat) (f : Fin n → Rat), (∀ j, 0 ≤ f j) → 0 ≤ sumN n f := by
  intro n
  induction n with
  | zero => intro f _; exact Rat.le_refl
  | succ n ih =>
    intro f h
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => h i.castSucc)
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

theorem sumN_single : ∀ (n : Nat) (j0 : Fin n) (x : Fin n → Rat),
    sumN n (fun j => x j * (if j = j0 then 1 else 0)) = x j0 := by
  intro n
  induction n with
  | zero => intro j0; exact j0.elim0
  | succ n ih =>
    intro j0 x
    simp only [sumN]
    by_cases hl : j0 = Fin.last n
    · subst hl
      have e : (fun i : Fin n => x i.castSucc * (if i.castSucc = Fin.last n then (1 : Rat) else 0))
          = (fun _ => 0) := by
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
      have e : (fun i : Fin n => x i.castSucc * (if i.castSucc = j0 then (1 : Rat) else 0)) =
          (fun i => (fun i => x i.castSucc) i * (if i = ⟨j0.val, hlt⟩ then 1 else 0)) := by
        funext i
        have : (i.castSucc = j0) = (i = ⟨j0.val, hlt⟩) := by simp [Fin.ext_iff]
        simp only [this]
      rw [e, ih ⟨j0.val, hlt⟩ (fun i => x i.castSucc), ← hj]
      have : ¬ Fin.last n = j0 := fun h => hl h.symm
      simp [this] <;> grind

theorem dot_sub (c x z : Fin n → Rat) : dot c (fun t => x t - z t) = dot c x - dot c z := by
  unfold dot
  rw [← sumN_sub]; congr 1; funext t; grind

/-! # Statuses (ExtendedBasis.lean, with the package's `fixed` added and δ = 0) -/

inductive Status | basic | atLower | atUpper | fixed | atZero
  deriving DecidableEq

/-- Value prescribed by the status (any for basic; atZero only for a free variable). -/
def atStatus (lo up : Option Rat) : Status → Rat → Prop
  | .basic, _ => True
  | .atLower, v => lo = some v
  | .atUpper, v => up = some v
  | .fixed, v => lo = some v ∧ up = some v
  | .atZero, v => lo = none ∧ up = none ∧ v = 0

/-- Equal finite bounds. -/
def isFixed (lo up : Option Rat) : Prop := ∃ a, lo = some a ∧ up = some a

/-- The sign asked of a reduced cost (of a row's logical: of its y). -/
def signOK (lo up : Option Rat) : Status → Rat → Prop
  | .basic, d => d = 0
  | .atLower, d => isFixed lo up ∨ 0 ≤ d
  | .atUpper, d => isFixed lo up ∨ d ≤ 0
  | .fixed, _ => isFixed lo up
  | .atZero, d => d = 0

theorem atStatus_unique {lo up : Option Rat} {st : Status} {v w : Rat} (hst : st ≠ .basic)
    (hv : atStatus lo up st v) (hw : atStatus lo up st w) : v = w := by
  cases st <;> simp_all [atStatus]

theorem term_nonneg {lo up : Option Rat} {st : Status} {d v z : Rat}
    (hd : signOK lo up st d) (hv : atStatus lo up st v) (hz : Within1 lo up z) :
    0 ≤ d * (z - v) := by
  have hfix : isFixed lo up → (lo = some v ∨ up = some v) → 0 ≤ d * (z - v) := by
    rintro ⟨a, ha, hb⟩ hv
    have h1 := hz.1 a ha; have h2 := hz.2 a hb
    have : z = v := by rcases hv with h | h <;> simp_all <;> grind
    subst this; grind
  cases st <;> simp only [signOK, atStatus] at hd hv
  · simp [hd]
  · rcases hd with hd | hd
    · exact hfix hd (.inl hv)
    · exact Rat.mul_nonneg hd (by have := hz.1 v hv; grind)
  · rcases hd with hd | hd
    · exact hfix hd (.inr hv)
    · have := Rat.mul_nonneg (show 0 ≤ -d by grind) (show 0 ≤ v - z by have := hz.2 v hv; grind)
      grind
  · exact hfix hd (.inl hv.1)
  · simp [hd]

/-- The two ends of a column's bounds. -/
inductive End | lower | upper
  deriving DecidableEq

def End.flip : End → End
  | .lower => .upper
  | .upper => .lower

def pick (lo up : Option Rat) : End → Option Rat
  | .lower => lo
  | .upper => up

/-- The sign a reduced cost must have at an end. -/
def EndSign : End → Rat → Prop
  | .lower, d => 0 ≤ d
  | .upper, d => d ≤ 0

/-- The status of a nonbasic column resting on the end `E` (`fixed` when the ends agree). -/
def endStatus (lo up : Option Rat) (E : End) : Status :=
  if lo = up then .fixed else match E with | .lower => .atLower | .upper => .atUpper

theorem endStatus_ne_basic (lo up : Option Rat) (E : End) : endStatus lo up E ≠ .basic := by
  unfold endStatus; split
  · simp
  · cases E <;> simp

theorem atStatus_end {lo up : Option Rat} {E : End} {v : Rat} (h : pick lo up E = some v) :
    atStatus lo up (endStatus lo up E) v := by
  unfold endStatus; split
  · cases E <;> simp_all [pick, atStatus]
  · cases E <;> simpa [pick, atStatus] using h

theorem signOK_end {lo up : Option Rat} {E : End} {v d : Rat} (h : pick lo up E = some v)
    (hd : EndSign E d) : signOK lo up (endStatus lo up E) d := by
  unfold endStatus; split
  · exact ⟨v, by cases E <;> simp_all [pick]⟩
  · cases E
    · exact Or.inr hd
    · exact Or.inr hd

theorem isFixed_shift (lo up : Option Rat) (s : Rat) :
    isFixed (lo.map (fun l => l - s)) (up.map (fun u => u - s)) ↔ isFixed lo up := by
  constructor
  · rintro ⟨a, h1, h2⟩
    simp only [Option.map_eq_some_iff] at h1 h2
    obtain ⟨l, hl, e1⟩ := h1; obtain ⟨u, hu, e2⟩ := h2
    exact ⟨l, hl, by rw [hu]; congr 1; grind⟩
  · rintro ⟨a, h1, h2⟩; exact ⟨a - s, by simp [h1], by simp [h2]⟩

theorem signOK_shift (lo up : Option Rat) (s : Rat) (st : Status) (d : Rat) :
    signOK (lo.map (fun l => l - s)) (up.map (fun u => u - s)) st d ↔ signOK lo up st d := by
  cases st <;> simp only [signOK, isFixed_shift]

theorem atStatus_shift (lo up : Option Rat) (s : Rat) (st : Status) (v : Rat)
    (hz : st = .atZero → s = 0)
    (h : atStatus (lo.map (fun l => l - s)) (up.map (fun u => u - s)) st v) :
    atStatus lo up st (v + s) := by
  have key : ∀ o : Option Rat, o.map (fun l => l - s) = some v → o = some (v + s) := by
    intro o ho
    simp only [Option.map_eq_some_iff] at ho
    obtain ⟨l, hl, e⟩ := ho
    rw [hl]; congr 1; grind
  cases st <;> simp only [atStatus] at h ⊢
  · exact key _ h
  · exact key _ h
  · exact ⟨key _ h.1, key _ h.2⟩
  · have := hz rfl
    refine ⟨by simpa using h.1, by simpa using h.2.1, ?_⟩
    have := h.2.2; grind

/-! # Reduced costs and the two formulae -/

/-- `d_j` of the original, with the multiplier `yi` of row i. -/
def Orig.dj (P : Orig m n) (yi : Rat) (y : Fin m → Rat) : Rat :=
  P.cj - (sumN m (fun r => P.arj r * y r) + P.aj * yi)

def Orig.dk (P : Orig m n) (yi : Rat) (y : Fin m → Rat) : Rat :=
  P.ck - (sumN m (fun r => P.ark r * y r) + P.ak * yi)

/-- Another column: its entry in row i is 0. -/
def Orig.dx (P : Orig m n) (yi : Rat) (y : Fin m → Rat) (t : Fin n) : Rat :=
  P.c t - (sumN m (fun r => P.A r t * y r) + 0 * yi)

def Red.dk (Q : Red m n) (y : Fin m → Rat) : Rat := Q.ck - sumN m (fun r => Q.ark r * y r)

def Red.dx (Q : Red m n) (y : Fin m → Rat) (t : Fin n) : Rat :=
  Q.c t - sumN m (fun r => Q.A r t * y r)

/-- Row MPR-04.1: `y_i = (c_j − Σ_{r≠i} a_rj·y_r)/a_j`. -/
def Orig.yJ (P : Orig m n) (y : Fin m → Rat) : Rat :=
  (P.cj - sumN m (fun r => P.arj r * y r)) / P.aj

/-- Row MPR-04.2: `y_i = (c_k − Σ_{r≠i} a_rk·y_r)/a_k`. -/
def Orig.yK (P : Orig m n) (y : Fin m → Rat) : Rat :=
  (P.ck - sumN m (fun r => P.ark r * y r)) / P.ak

theorem q_mul (P : Orig m n) (hj : P.aj ≠ 0) : P.q * P.aj = P.ak := div_mul_cancel' _ _ hj

/-- **Y1.** For every `y_i`: `d_k − q·d_j = d'_k`. -/
theorem Y1_identity (P : Orig m n) (hj : P.aj ≠ 0) (yi : Rat) (y : Fin m → Rat) :
    P.dk yi y - P.q * P.dj yi y = (reduce P).dk y := by
  have e : sumN m (fun r => (P.ark r - P.arj r * P.q) * y r) =
      sumN m (fun r => P.ark r * y r) - P.q * sumN m (fun r => P.arj r * y r) := by
    rw [← sumN_mul, ← sumN_sub]; congr 1; funext r; grind
  have hq := q_mul P hj
  simp only [Orig.dk, Orig.dj, Red.dk, reduce]
  rw [e]; grind

/-- **Y1, the other columns.** Same reduced cost in both problems, whatever `y_i` is. -/
theorem Y1_other_columns (P : Orig m n) (yi : Rat) (y : Fin m → Rat) (t : Fin n) :
    P.dx yi y t = (reduce P).dx y t := by
  simp only [Orig.dx, Red.dx, reduce]; grind

/-- **Y2** (row MPR-04.1): `y_i = yJ` gives `d_j = 0` and `d_k = d'_k`. -/
theorem Y2_xj_basic (P : Orig m n) (hj : P.aj ≠ 0) (y : Fin m → Rat) :
    P.dj (P.yJ y) y = 0 ∧ P.dk (P.yJ y) y = (reduce P).dk y := by
  have h0 : P.dj (P.yJ y) y = 0 := by
    have := div_mul_cancel' (P.cj - sumN m (fun r => P.arj r * y r)) P.aj hj
    unfold Orig.dj Orig.yJ; grind
  refine ⟨h0, ?_⟩
  have := Y1_identity P hj (P.yJ y) y
  rw [h0] at this; grind

/-- **Y3** (row MPR-04.2): `y_i = yK` gives `d_k = 0` and `d_j = −d'_k/q`. -/
theorem Y3_transferred (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (y : Fin m → Rat) :
    P.dk (P.yK y) y = 0 ∧ P.dj (P.yK y) y = -(reduce P).dk y / P.q := by
  have h0 : P.dk (P.yK y) y = 0 := by
    have := div_mul_cancel' (P.ck - sumN m (fun r => P.ark r * y r)) P.ak hk
    unfold Orig.dk Orig.yK; grind
  refine ⟨h0, ?_⟩
  have h1 := Y1_identity P hj (P.yK y) y
  have hq : P.q ≠ 0 := q_ne_zero _ _ hj hk
  have h2 := div_mul_cancel' (-(reduce P).dk y) P.q hq
  rw [h0] at h1
  have h3 : P.q * (P.dj (P.yK y) y - -(reduce P).dk y / P.q) = 0 := by grind
  rcases Rat.mul_eq_zero.mp h3 with h | h
  · exact absurd h hq
  · grind

/-- **Y4 (d), `d'_k = 0`.** The two formulae agree exactly when `d'_k = 0`: then the choice
does not touch the duals, only the statuses. -/
theorem Y4d_formulae_agree_iff (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (y : Fin m → Rat) :
    P.yJ y = P.yK y ↔ (reduce P).dk y = 0 := by
  have h2 := (Y2_xj_basic P hj y).2
  have h3 := (Y3_transferred P hj hk y).1
  constructor
  · intro e; rw [← h2, e]; exact h3
  · intro e
    rw [e] at h2
    unfold Orig.dk at h2 h3
    have : P.ak * (P.yJ y - P.yK y) = 0 := by grind
    have := (Rat.mul_eq_zero.mp this).resolve_left hk
    grind

/-! ## Which bound of x_j supplied an end -/

def Orig.ownEnd (P : Orig m n) (E : End) : Option Rat := pick P.lk P.uk E
def Orig.transEnd (P : Orig m n) (E : End) : Option Rat :=
  pick (transLo P.p P.q P.lj P.uj) (transHi P.p P.q P.lj P.uj) E
def Orig.redEnd (P : Orig m n) (E : End) : Option Rat := pick (reduce P).lk (reduce P).uk E

/-- The bound of x_j that supplies the end `E` of x_k: the other one for q > 0. -/
def Orig.jEnd (P : Orig m n) (E : End) : End := if 0 < P.q then E.flip else E

/-- **Y3, the place.** At a transferred end `t`, `x_j = p − q·t` IS the bound of x_j that the
end came from. -/
theorem Y3_rests_on_its_bound (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (E : End)
    (t : Rat) (h : P.transEnd E = some t) :
    pick P.lj P.uj (P.jEnd E) = some (P.p - P.q * t) := by
  have hq : P.q ≠ 0 := q_ne_zero _ _ hj hk
  have key : ∀ o : Option Rat, o.map (fun u => (P.p - u) / P.q) = some t →
      o = some (P.p - P.q * t) := by
    intro o ho
    simp only [Option.map_eq_some_iff] at ho
    obtain ⟨u, hu, e⟩ := ho
    have := div_mul_cancel' (P.p - u) P.q hq
    rw [hu]; congr 1; grind
  unfold Orig.transEnd at h
  unfold Orig.jEnd
  by_cases hp : 0 < P.q
  · cases E <;> simp only [pick, transLo, transHi, hp, ite_true, End.flip] at h ⊢ <;> exact key _ h
  · cases E <;> simp only [pick, transLo, transHi, hp, ite_false] at h ⊢ <;> exact key _ h

/-- **Y3, the sign.** The sign of `d'_k` at the end E gives `d_j = −d'_k/q` the sign asked at
the bound of x_j that supplied E. -/
theorem Y3_sign (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (E : End) (d : Rat)
    (h : EndSign E d) : EndSign (P.jEnd E) (-d / P.q) := by
  have hq : P.q ≠ 0 := q_ne_zero _ _ hj hk
  unfold Orig.jEnd
  by_cases hp : 0 < P.q
  · cases E <;> simp only [hp, ite_true, End.flip, EndSign] at h ⊢
    · rw [div_le_iff' _ _ _ hp]; grind
    · rw [le_div_iff' _ _ _ hp]; grind
  · have hn : P.q < 0 := by grind
    cases E <;> simp only [hp, ite_false, EndSign] at h ⊢
    · rw [le_div_iff_neg _ _ _ hn]; grind
    · rw [div_le_iff_neg _ _ _ hn]; grind

/-- **Y3, the four cases written out**, with `y_i = yK`, x_k = t at the transferred end. -/
theorem Y3_four_cases (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (y : Fin m → Rat) (t : Rat) :
    (0 < P.q → transLo P.p P.q P.lj P.uj = some t → 0 ≤ (reduce P).dk y →
      P.uj = some (P.p - P.q * t) ∧ P.dj (P.yK y) y ≤ 0) ∧
    (P.q < 0 → transLo P.p P.q P.lj P.uj = some t → 0 ≤ (reduce P).dk y →
      P.lj = some (P.p - P.q * t) ∧ 0 ≤ P.dj (P.yK y) y) ∧
    (0 < P.q → transHi P.p P.q P.lj P.uj = some t → (reduce P).dk y ≤ 0 →
      P.lj = some (P.p - P.q * t) ∧ 0 ≤ P.dj (P.yK y) y) ∧
    (P.q < 0 → transHi P.p P.q P.lj P.uj = some t → (reduce P).dk y ≤ 0 →
      P.uj = some (P.p - P.q * t) ∧ P.dj (P.yK y) y ≤ 0) := by
  rw [(Y3_transferred P hj hk y).2]
  have pos : ∀ E, 0 < P.q → P.jEnd E = E.flip := fun E h => by simp [Orig.jEnd, h]
  have neg : ∀ E, P.q < 0 → P.jEnd E = E := fun E h => by
    have : ¬ 0 < P.q := by grind
    simp [Orig.jEnd, this]
  refine ⟨fun hq ht hd => ?_, fun hq ht hd => ?_, fun hq ht hd => ?_, fun hq ht hd => ?_⟩
  · have a := Y3_rests_on_its_bound P hj hk .lower t ht
    have b := Y3_sign P hj hk .lower _ hd
    rw [pos _ hq] at a b; exact ⟨a, b⟩
  · have a := Y3_rests_on_its_bound P hj hk .lower t ht
    have b := Y3_sign P hj hk .lower _ hd
    rw [neg _ hq] at a b; exact ⟨a, b⟩
  · have a := Y3_rests_on_its_bound P hj hk .upper t ht
    have b := Y3_sign P hj hk .upper _ hd
    rw [pos _ hq] at a b; exact ⟨a, b⟩
  · have a := Y3_rests_on_its_bound P hj hk .upper t ht
    have b := Y3_sign P hj hk .upper _ hd
    rw [neg _ hq] at a b; exact ⟨a, b⟩

/-! # Bases, basic solutions, KKT -/

/-- Statuses of the reduced problem: x_k, the other columns, the logicals of the other rows. -/
structure RBasis (m n : Nat) where
  sk : Status
  sx : Fin n → Status
  sr : Fin m → Status

/-- Statuses of the original: also x_j and the logical of row i. -/
structure OBasis (m n : Nat) where
  sj : Status
  sk : Status
  sx : Fin n → Status
  sr : Fin m → Status
  si : Status

/-- Every nonbasic variable (a row's logical has the row's activity as value) is where its
status says. -/
structure Red.BasicSolution (Q : Red m n) (B : RBasis m n) (xk : Rat) (x : Fin n → Rat) :
    Prop where
  atk : atStatus Q.lk Q.uk B.sk xk
  atx : ∀ t, atStatus (Q.xl t) (Q.xu t) (B.sx t) (x t)
  atr : ∀ r, atStatus (Q.rl r) (Q.ru r) (B.sr r) (Q.act xk x r)

structure Orig.BasicSolution (P : Orig m n) (B : OBasis m n) (xj xk : Rat) (x : Fin n → Rat) :
    Prop where
  atj : atStatus P.lj P.uj B.sj xj
  atk : atStatus P.lk P.uk B.sk xk
  atx : ∀ t, atStatus (P.xl t) (P.xu t) (B.sx t) (x t)
  atr : ∀ r, atStatus (P.rl r) (P.ru r) (B.sr r) (P.act xj xk x r)
  ati : atStatus (some P.b) (some P.b) B.si (P.aj * xj + P.ak * xk)

/-- Every reduced cost (a row's: its y) has the sign its status asks; 0 when basic. -/
structure Red.DualFeasible (Q : Red m n) (B : RBasis m n) (y : Fin m → Rat) : Prop where
  sgk : signOK Q.lk Q.uk B.sk (Q.dk y)
  sgx : ∀ t, signOK (Q.xl t) (Q.xu t) (B.sx t) (Q.dx y t)
  sgr : ∀ r, signOK (Q.rl r) (Q.ru r) (B.sr r) (y r)

structure Orig.DualFeasible (P : Orig m n) (B : OBasis m n) (yi : Rat) (y : Fin m → Rat) :
    Prop where
  sgj : signOK P.lj P.uj B.sj (P.dj yi y)
  sgk : signOK P.lk P.uk B.sk (P.dk yi y)
  sgx : ∀ t, signOK (P.xl t) (P.xu t) (B.sx t) (P.dx yi y t)
  sgr : ∀ r, signOK (P.rl r) (P.ru r) (B.sr r) (y r)
  sgi : signOK (some P.b) (some P.b) B.si yi

/-- Primal feasible, complementary, dual feasible. -/
structure Red.KKT (Q : Red m n) (B : RBasis m n) (xk : Rat) (x : Fin n → Rat)
    (y : Fin m → Rat) : Prop where
  feas : Q.Feasible xk x
  basic : Q.BasicSolution B xk x
  dual : Q.DualFeasible B y

structure Orig.KKT (P : Orig m n) (B : OBasis m n) (xj xk : Rat) (x : Fin n → Rat) (yi : Rat)
    (y : Fin m → Rat) : Prop where
  feas : P.Feasible xj xk x
  basic : P.BasicSolution B xj xk x
  dual : P.DualFeasible B yi y

/-- The three outcomes of the postsolve (see the head of the file). -/
inductive Choice
  | keep
  | own (E : End)
  | trans (E : End)
  deriving DecidableEq

/-- What the point and the status of x_k must say for a choice (no duals in it). -/
def PrimalOK (P : Orig m n) (st : Status) (xk : Rat) : Choice → Prop
  | .keep => st = .basic ∨ st = .atZero
  | .own E => st ≠ .basic ∧ P.ownEnd E = some xk
  | .trans E => st ≠ .basic ∧ P.transEnd E = some xk

/-- What the reduced cost of x_k must say for a choice. -/
def DualOK (d : Rat) : Choice → Prop
  | .keep => True
  | .own E => EndSign E d
  | .trans E => EndSign E d

def expandBasis (P : Orig m n) (B : RBasis m n) : Choice → OBasis m n
  | .keep => ⟨.basic, B.sk, B.sx, B.sr, .fixed⟩
  | .own E => ⟨.basic, endStatus P.lk P.uk E, B.sx, B.sr, .fixed⟩
  | .trans E => ⟨endStatus P.lj P.uj (P.jEnd E), .basic, B.sx, B.sr, .fixed⟩

def expandDual (P : Orig m n) (y : Fin m → Rat) : Choice → Rat
  | .keep => P.yJ y
  | .own _ => P.yJ y
  | .trans _ => P.yK y

/-- The end x_k leans on: by the sign of `d'_k`; for `d'_k = 0` by the status. -/
def leansOn (st : Status) (d : Rat) : End :=
  if 0 < d then .lower else if d < 0 then .upper else if st = .atUpper then .upper else .lower

/-- The computable rule. A tie goes to x_k's own bound. -/
def choose (P : Orig m n) (st : Status) (d : Rat) : Choice :=
  if st = .basic ∨ st = .atZero then .keep
  else if P.redEnd (leansOn st d) = P.ownEnd (leansOn st d) then .own (leansOn st d)
  else .trans (leansOn st d)

theorem optMax_cases (a b : Option Rat) : optMax a b = a ∨ optMax a b = b := by
  cases a <;> cases b <;> simp [optMax] <;> grind

theorem optMin_cases (a b : Option Rat) : optMin a b = a ∨ optMin a b = b := by
  cases a <;> cases b <;> simp [optMin] <;> grind

theorem optMax_none {a b : Option Rat} (h : optMax a b = none) : a = none ∧ b = none := by
  cases a <;> cases b <;> simp_all [optMax]

theorem optMin_none {a b : Option Rat} (h : optMin a b = none) : a = none ∧ b = none := by
  cases a <;> cases b <;> simp_all [optMin]

theorem redEnd_cases (P : Orig m n) (E : End) :
    P.redEnd E = P.ownEnd E ∨ P.redEnd E = P.transEnd E := by
  cases E
  · exact optMax_cases _ _
  · exact optMin_cases _ _

theorem leansOn_ok {lo up : Option Rat} {st : Status} {v d : Rat}
    (hb : st ≠ .basic) (hz : st ≠ .atZero) (ha : atStatus lo up st v) (hs : signOK lo up st d) :
    pick lo up (leansOn st d) = some v ∧ EndSign (leansOn st d) d := by
  have both : isFixed lo up → (lo = some v ∨ up = some v) → lo = some v ∧ up = some v := by
    rintro ⟨a, h1, h2⟩ h; rcases h with h | h <;> simp_all
  unfold leansOn
  cases st <;> simp only [atStatus, signOK] at ha hs <;> try contradiction
  · by_cases h1 : 0 < d
    · simp [h1, pick, EndSign, ha]; grind
    · by_cases h2 : d < 0
      · have := both (hs.resolve_right (by grind)) (.inl ha)
        simp [h1, h2, pick, EndSign, this.2]; grind
      · simp [h1, h2, pick, EndSign, ha]; grind
  · by_cases h1 : 0 < d
    · have := both (hs.resolve_right (by grind)) (.inr ha)
      simp [h1, pick, EndSign, this.1]; grind
    · by_cases h2 : d < 0
      · simp [h1, h2, pick, EndSign, ha]; grind
      · simp [h1, h2, pick, EndSign, ha]; grind
  · by_cases h1 : 0 < d
    · simp [h1, pick, EndSign, ha.1]; grind
    · by_cases h2 : d < 0
      · simp [h1, h2, pick, EndSign, ha.2]; grind
      · simp [h1, h2, pick, EndSign, ha.1]; grind

/-- **Y4 (d), the right choice.** `choose` (the end by the sign of `d'_k`, then the supplier
of that end) always gives an admissible choice. -/
theorem Y4d_choose_is_right (P : Orig m n) (st : Status) (xk d : Rat)
    (ha : atStatus (reduce P).lk (reduce P).uk st xk)
    (hs : signOK (reduce P).lk (reduce P).uk st d) :
    PrimalOK P st xk (choose P st d) ∧ DualOK d (choose P st d) := by
  unfold choose
  by_cases h : st = .basic ∨ st = .atZero
  · simp only [h, ite_true]; exact ⟨h, trivial⟩
  · have hb : st ≠ .basic := fun e => h (.inl e)
    have hz : st ≠ .atZero := fun e => h (.inr e)
    obtain ⟨h1, h2⟩ := leansOn_ok hb hz ha hs
    have h1' : P.redEnd (leansOn st d) = some xk := h1
    simp only [h, ite_false]
    split
    · rename_i e; exact ⟨⟨hb, by rw [← e]; exact h1'⟩, h2⟩
    · rename_i e
      have := (redEnd_cases P (leansOn st d)).resolve_left e
      exact ⟨⟨hb, by rw [← this]; exact h1'⟩, h2⟩

/-- Without duals: `choose` with `d = 0` reads only the status of x_k and the suppliers. -/
theorem choose_without_duals (P : Orig m n) (st : Status) (xk : Rat)
    (ha : atStatus (reduce P).lk (reduce P).uk st xk) :
    PrimalOK P st xk (choose P st 0) := by
  refine (Y4d_choose_is_right P st xk 0 ha ?_).1
  cases st <;> simp only [atStatus, signOK] at ha ⊢
  · exact .inr Rat.le_refl
  · exact .inr Rat.le_refl
  · exact ⟨xk, ha⟩

/-- **Y4 (d), two transferred ends.** They agree only when `l_j = u_j`: x_j is fixed, and any
sign of `d_j` is right. -/
theorem Y4d_two_transferred_ends (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (t : Rat)
    (h1 : P.transEnd .lower = some t) (h2 : P.transEnd .upper = some t) :
    P.lj = some (P.p - P.q * t) ∧ P.uj = some (P.p - P.q * t) := by
  have a := Y3_rests_on_its_bound P hj hk _ t h1
  have b := Y3_rests_on_its_bound P hj hk _ t h2
  unfold Orig.jEnd at a b
  by_cases hp : 0 < P.q
  · simp only [hp, ite_true, End.flip, pick] at a b; exact ⟨b, a⟩
  · simp only [hp, ite_false, pick] at a b; exact ⟨a, b⟩

/-! # Y5: KKT comes back -/

/-- **Y5, the primal half** (needs no duals). The expanded point is feasible and is the
basic solution of the expanded basis. `hfree`: no nonbasic FREE row with a shifted activity
(see `Y5_free_row_refuted`). -/
theorem Y5_primal (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat) (x : Fin n → Rat)
    (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0) (ch : Choice)
    (hf : (reduce P).Feasible xk x) (hb : (reduce P).BasicSolution B xk x)
    (hc : PrimalOK P B.sk xk ch) :
    P.Feasible (P.p - P.q * xk) xk x ∧
      P.BasicSolution (expandBasis P B ch) (P.p - P.q * xk) xk x := by
  have hF := (D5b_expand P hP xk x hf).1
  refine ⟨hF, ?_⟩
  have hr : ∀ r, atStatus (P.rl r) (P.ru r) (B.sr r) (P.act (P.p - P.q * xk) xk x r) := by
    intro r
    rw [D5_activity]
    exact atStatus_shift _ _ _ _ _ (hfree r) (hb.atr r)
  have hi : atStatus (some P.b) (some P.b) .fixed (P.aj * (P.p - P.q * xk) + P.ak * xk) := by
    rw [hF.row]; exact ⟨rfl, rfl⟩
  cases ch with
  | keep =>
    refine ⟨trivial, ?_, hb.atx, hr, hi⟩
    have h := hb.atk
    show atStatus P.lk P.uk B.sk xk
    rcases hc with e | e <;> rw [e] at h ⊢
    · trivial
    · exact ⟨(optMax_none h.1).1, (optMin_none h.2.1).1, h.2.2⟩
  | own E => exact ⟨trivial, atStatus_end hc.2, hb.atx, hr, hi⟩
  | trans E =>
    exact ⟨atStatus_end (Y3_rests_on_its_bound P hP.hj hP.hk E xk hc.2), trivial, hb.atx, hr, hi⟩

/-- **Y5, the dual half.** The other rows keep their duals and the other columns their
reduced costs, with the same signs; `y_i` needs none; x_j and x_k by Y2 or Y3. -/
theorem Y5_dual (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (B : RBasis m n) (xk : Rat)
    (y : Fin m → Rat) (ch : Choice) (hd : (reduce P).DualFeasible B y)
    (hc : PrimalOK P B.sk xk ch) (hs : DualOK ((reduce P).dk y) ch) :
    P.DualFeasible (expandBasis P B ch) (expandDual P y ch) y := by
  have hr : ∀ r, signOK (P.rl r) (P.ru r) (B.sr r) (y r) := fun r =>
    (signOK_shift _ _ _ _ _).mp (hd.sgr r)
  have hx : ∀ yi t, signOK (P.xl t) (P.xu t) (B.sx t) (P.dx yi y t) := fun yi t => by
    rw [Y1_other_columns]; exact hd.sgx t
  have hi : ∀ yi, signOK (some P.b) (some P.b) .fixed yi := fun _ => ⟨P.b, rfl, rfl⟩
  have h2 := Y2_xj_basic P hj y
  have h3 := Y3_transferred P hj hk y
  cases ch with
  | keep =>
    refine ⟨h2.1, ?_, hx _, hr, hi _⟩
    show signOK P.lk P.uk B.sk (P.dk (P.yJ y) y)
    rw [h2.2]
    have h := hd.sgk
    rcases hc with e | e <;> rw [e] at h ⊢ <;> exact h
  | own E =>
    refine ⟨h2.1, ?_, hx _, hr, hi _⟩
    show signOK P.lk P.uk (endStatus P.lk P.uk E) (P.dk (P.yJ y) y)
    rw [h2.2]; exact signOK_end hc.2 hs
  | trans E =>
    refine ⟨?_, h3.1, hx _, hr, hi _⟩
    show signOK P.lj P.uj (endStatus P.lj P.uj (P.jEnd E)) (P.dj (P.yK y) y)
    rw [h3.2]
    exact signOK_end (Y3_rests_on_its_bound P hj hk E xk hc.2) (Y3_sign P hj hk E _ hs)

/-- **Y5.** For every admissible choice, KKT of the reduced problem gives KKT of the
original. -/
theorem Y5_KKT (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat) (x : Fin n → Rat)
    (y : Fin m → Rat) (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0) (ch : Choice)
    (h : (reduce P).KKT B xk x y) (hc : PrimalOK P B.sk xk ch)
    (hs : DualOK ((reduce P).dk y) ch) :
    P.KKT (expandBasis P B ch) (P.p - P.q * xk) xk x (expandDual P y ch) y := by
  obtain ⟨h1, h2⟩ := Y5_primal P hP B xk x hfree ch h.feas h.basic hc
  exact ⟨h1, h2, Y5_dual P hP.hj hP.hk B xk y ch h.dual hc hs⟩

/-- **Y5 with the computable choice.** -/
theorem Y5_choose (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat) (x : Fin n → Rat)
    (y : Fin m → Rat) (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0)
    (h : (reduce P).KKT B xk x y) :
    P.KKT (expandBasis P B (choose P B.sk ((reduce P).dk y))) (P.p - P.q * xk) xk x
      (expandDual P y (choose P B.sk ((reduce P).dk y))) y := by
  obtain ⟨h1, h2⟩ := Y4d_choose_is_right P B.sk xk _ h.basic.atk h.dual.sgk
  exact Y5_KKT P hP B xk x y hfree _ h h1 h2

/-- **Y4 (c).** A tie at the end E that has the sign of `d'_k`: both choices give KKT. -/
theorem Y4c_tie (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat) (x : Fin n → Rat)
    (y : Fin m → Rat) (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0) (E : End)
    (h : (reduce P).KKT B xk x y) (hb : B.sk ≠ .basic) (h1 : P.ownEnd E = some xk)
    (h2 : P.transEnd E = some xk) (hs : EndSign E ((reduce P).dk y)) :
    P.KKT (expandBasis P B (.own E)) (P.p - P.q * xk) xk x (P.yJ y) y ∧
      P.KKT (expandBasis P B (.trans E)) (P.p - P.q * xk) xk x (P.yK y) y :=
  ⟨Y5_KKT P hP B xk x y hfree (.own E) h ⟨hb, h1⟩ hs,
    Y5_KKT P hP B xk x y hfree (.trans E) h ⟨hb, h2⟩ hs⟩

/-- `obj = Σ d·z + Σ y·(activity) + c0` for every point and all multipliers. -/
theorem cost_split (P : Orig m n) (yi : Rat) (y : Fin m → Rat) (zj zk : Rat) (z : Fin n → Rat) :
    P.obj zj zk z = P.dj yi y * zj + P.dk yi y * zk + sumN n (fun t => P.dx yi y t * z t) +
      sumN m (fun r => y r * P.act zj zk z r) + yi * (P.aj * zj + P.ak * zk) + P.c0 := by
  have e1 : (fun r => y r * P.act zj zk z r) = (fun r => (zj * (P.arj r * y r) +
      zk * (P.ark r * y r)) + y r * sumN n (fun t => P.A r t * z t)) := by
    funext r; unfold Orig.act dot; grind
  have e2 : (fun t => P.dx yi y t * z t) =
      (fun t => P.c t * z t - sumN m (fun r => P.A r t * y r) * z t) := by
    funext t; unfold Orig.dx; grind
  rw [e1, e2, sumN_add, sumN_add, sumN_mul, sumN_mul, sumN_exchange, sumN_sub]
  unfold Orig.obj Orig.dj Orig.dk dot
  grind

/-- **Y5, KKT ⇒ optimal** in the original (weak duality, proved here). -/
theorem Y5_optimal (P : Orig m n) (B : OBasis m n) (xj xk : Rat) (x : Fin n → Rat) (yi : Rat)
    (y : Fin m → Rat) (h : P.KKT B xj xk x yi y) : P.Optimal xj xk x := by
  refine ⟨h.feas, fun zj zk z hz => ?_⟩
  rw [cost_split P yi y xj xk x, cost_split P yi y zj zk z, h.feas.row, hz.row]
  have a := term_nonneg h.dual.sgj h.basic.atj hz.boxj
  have b := term_nonneg h.dual.sgk h.basic.atk hz.boxk
  have c := sumN_nonneg n (fun t => P.dx yi y t * (z t - x t))
    (fun t => term_nonneg (h.dual.sgx t) (h.basic.atx t) (hz.box t))
  have d := sumN_nonneg m (fun r => y r * (P.act zj zk z r - P.act xj xk x r))
    (fun r => term_nonneg (h.dual.sgr r) (h.basic.atr r) (hz.rows r))
  have ec : (fun t => P.dx yi y t * (z t - x t)) =
      (fun t => P.dx yi y t * z t - P.dx yi y t * x t) := by funext t; grind
  have ed : (fun r => y r * (P.act zj zk z r - P.act xj xk x r)) =
      (fun r => y r * P.act zj zk z r - y r * P.act xj xk x r) := by funext r; grind
  rw [ec, sumN_sub] at c
  rw [ed, sumN_sub] at d
  grind

/-! # Y6: the basis -/

def isB : Status → Nat
  | .basic => 1
  | _ => 0

/-- The number of basic statuses in a list. -/
def cnt : (n : Nat) → (Fin n → Status) → Nat
  | 0, _ => 0
  | n + 1, f => cnt n (fun i => f i.castSucc) + isB (f (Fin.last n))

def RBasis.count (B : RBasis m n) : Nat := isB B.sk + cnt n B.sx + cnt m B.sr
def OBasis.count (B : OBasis m n) : Nat := isB B.sj + isB B.sk + cnt n B.sx + cnt m B.sr + isB B.si

theorem isB_ne {s : Status} (h : s ≠ .basic) : isB s = 0 := by cases s <;> simp_all [isB]

/-- **Y6 (a).** Exactly one more basic column than the reduced basis; the logical of row i is
not one of them. -/
theorem Y6_count (P : Orig m n) (B : RBasis m n) (xk : Rat) (ch : Choice)
    (hc : PrimalOK P B.sk xk ch) :
    (expandBasis P B ch).count = B.count + 1 ∧ (expandBasis P B ch).si = .fixed := by
  cases ch with
  | keep =>
    refine ⟨?_, rfl⟩
    show 1 + isB B.sk + cnt n B.sx + cnt m B.sr + 0 = isB B.sk + cnt n B.sx + cnt m B.sr + 1
    omega
  | own E =>
    refine ⟨?_, rfl⟩
    show 1 + isB (endStatus P.lk P.uk E) + cnt n B.sx + cnt m B.sr + 0 =
      isB B.sk + cnt n B.sx + cnt m B.sr + 1
    rw [isB_ne (endStatus_ne_basic _ _ _), isB_ne hc.1]; omega
  | trans E =>
    refine ⟨?_, rfl⟩
    show isB (endStatus P.lj P.uj (P.jEnd E)) + 1 + cnt n B.sx + cnt m B.sr + 0 =
      isB B.sk + cnt n B.sx + cnt m B.sr + 1
    rw [isB_ne (endStatus_ne_basic _ _ _), isB_ne hc.1]; omega

/-- `B v = 0` only for `v = 0`, over vectors supported on the basic columns of `[A −I]`. -/
def Red.Nonsingular (Q : Red m n) (B : RBasis m n) : Prop :=
  ∀ (vk : Rat) (vx : Fin n → Rat) (vs : Fin m → Rat),
    (B.sk ≠ .basic → vk = 0) → (∀ t, B.sx t ≠ .basic → vx t = 0) →
    (∀ r, B.sr r ≠ .basic → vs r = 0) → (∀ r, Q.act vk vx r - vs r = 0) →
    vk = 0 ∧ (∀ t, vx t = 0) ∧ (∀ r, vs r = 0)

/-- `B v = w` has a solution for every `w`. -/
def Red.Spans (Q : Red m n) (B : RBasis m n) : Prop :=
  ∀ w : Fin m → Rat, ∃ (vk : Rat) (vx : Fin n → Rat) (vs : Fin m → Rat),
    (B.sk ≠ .basic → vk = 0) ∧ (∀ t, B.sx t ≠ .basic → vx t = 0) ∧
    (∀ r, B.sr r ≠ .basic → vs r = 0) ∧ (∀ r, Q.act vk vx r - vs r = w r)

def Orig.Nonsingular (P : Orig m n) (B : OBasis m n) : Prop :=
  ∀ (vj vk : Rat) (vx : Fin n → Rat) (vs : Fin m → Rat) (vi : Rat),
    (B.sj ≠ .basic → vj = 0) → (B.sk ≠ .basic → vk = 0) → (∀ t, B.sx t ≠ .basic → vx t = 0) →
    (∀ r, B.sr r ≠ .basic → vs r = 0) → (B.si ≠ .basic → vi = 0) →
    (∀ r, P.act vj vk vx r - vs r = 0) → P.aj * vj + P.ak * vk - vi = 0 →
    vj = 0 ∧ vk = 0 ∧ (∀ t, vx t = 0) ∧ (∀ r, vs r = 0) ∧ vi = 0

def Orig.Spans (P : Orig m n) (B : OBasis m n) : Prop :=
  ∀ (w : Fin m → Rat) (wi : Rat),
    ∃ (vj vk : Rat) (vx : Fin n → Rat) (vs : Fin m → Rat) (vi : Rat),
    (B.sj ≠ .basic → vj = 0) ∧ (B.sk ≠ .basic → vk = 0) ∧ (∀ t, B.sx t ≠ .basic → vx t = 0) ∧
    (∀ r, B.sr r ≠ .basic → vs r = 0) ∧ (B.si ≠ .basic → vi = 0) ∧
    (∀ r, P.act vj vk vx r - vs r = w r) ∧ P.aj * vj + P.ak * vk - vi = wi

theorem act_sub_col (P : Orig m n) (s vk : Rat) (vx : Fin n → Rat) (r : Fin m) :
    P.act (s - P.q * vk) vk vx r = (reduce P).act vk vx r + P.arj r * s := by
  unfold Orig.act Red.act reduce; grind

theorem row_solved (P : Orig m n) (hj : P.aj ≠ 0) (vj vk wi : Rat) :
    P.aj * vj + P.ak * vk = wi ↔ vj = wi / P.aj - P.q * vk :=
  D1_row_iff_pq _ _ _ _ _ hj

/-- The choice is one the basis allows (all that Y6 needs from the point). -/
def BasisOK (st : Status) : Choice → Prop
  | .keep => True
  | .own _ => st ≠ .basic
  | .trans _ => st ≠ .basic

theorem PrimalOK.basisOK {P : Orig m n} {st : Status} {xk : Rat} {ch : Choice}
    (h : PrimalOK P st xk ch) : BasisOK st ch := by
  cases ch
  · trivial
  · exact h.1
  · exact h.1

/-- **Y6 (b), injective.** Column k of the original is the reduced one plus `q` times column
j (and `a_k = q·a_j` in row i): a homogeneous solution has `v_j = −q·v_k`, and the terms
cancel, so x_k basic or not makes no difference in the first case. -/
theorem Y6_nonsingular (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (B : RBasis m n)
    (ch : Choice) (hc : BasisOK B.sk ch) (h : (reduce P).Nonsingular B) :
    P.Nonsingular (expandBasis P B ch) := by
  have first : ∀ (sk : Status), (sk ≠ .basic ↔ B.sk ≠ .basic) →
      P.Nonsingular ⟨.basic, sk, B.sx, B.sr, .fixed⟩ := by
    intro sk hsk vj vk vx vs vi _ h2 h3 h4 h5 h6 h7
    have hi : vi = 0 := h5 (by simp)
    have e : vj = 0 / P.aj - P.q * vk := (row_solved P hj vj vk 0).mp (by grind)
    have e0 : (0 : Rat) / P.aj = 0 := by simp [Rat.div_def]
    rw [e0] at e
    obtain ⟨a, b, c⟩ := h vk vx vs (fun g => h2 (hsk.mpr g)) h3 h4 (fun r => by
      have := h6 r; rw [e, act_sub_col] at this; grind)
    exact ⟨by rw [e, a]; grind, a, b, c, hi⟩
  cases ch with
  | keep => exact first B.sk Iff.rfl
  | own E => exact first _ ⟨fun _ => hc, fun _ => endStatus_ne_basic _ _ _⟩
  | trans E =>
    intro vj vk vx vs vi h1 _ h3 h4 h5 h6 h7
    have hi : vi = 0 := h5 (by simp [expandBasis])
    have hj0 : vj = 0 := h1 (endStatus_ne_basic _ _ _)
    have hk0 : vk = 0 := by
      have : P.ak * vk = 0 := by rw [hi, hj0] at h7; grind
      exact (Rat.mul_eq_zero.mp this).resolve_left hk
    obtain ⟨a, b, c⟩ := h vk vx vs (fun _ => hk0) h3 h4 (fun r => by
      have := h6 r
      have e := act_sub_col P 0 vk vx r
      have e' : (0 : Rat) - P.q * vk = vj := by rw [hk0, hj0]; grind
      rw [e'] at e; grind)
    exact ⟨hj0, hk0, b, c, hi⟩

/-- **Y6 (b), surjective.** -/
theorem Y6_spans (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (B : RBasis m n)
    (ch : Choice) (hc : BasisOK B.sk ch) (h : (reduce P).Spans B) :
    P.Spans (expandBasis P B ch) := by
  have first : ∀ (sk : Status), (sk ≠ .basic ↔ B.sk ≠ .basic) →
      P.Spans ⟨.basic, sk, B.sx, B.sr, .fixed⟩ := by
    intro sk hsk w wi
    obtain ⟨vk, vx, vs, a, b, c, d⟩ := h (fun r => w r - P.arj r * (wi / P.aj))
    refine ⟨wi / P.aj - P.q * vk, vk, vx, vs, 0, fun g => absurd rfl g, fun g => a (hsk.mp g), b, c,
      fun _ => rfl, fun r => ?_, ?_⟩
    · rw [act_sub_col]; have := d r; grind
    · have := (row_solved P hj _ vk wi).mpr rfl; grind
  cases ch with
  | keep => exact first B.sk Iff.rfl
  | own E => exact first _ ⟨fun _ => hc, fun _ => endStatus_ne_basic _ _ _⟩
  | trans E =>
    intro w wi
    obtain ⟨vk, vx, vs, a, b, c, d⟩ := h (fun r => w r - P.ark r * (wi / P.ak))
    refine ⟨0, wi / P.ak, vx, vs, 0, fun _ => rfl, fun g => absurd rfl g, b, c, fun _ => rfl,
      fun r => ?_, ?_⟩
    · have h1 := d r
      rw [a hc] at h1
      unfold Red.act at h1; unfold Orig.act
      simp only [reduce] at h1; grind
    · have := div_mul_cancel' wi P.ak hk; grind

/-- **Y6 (c), first case.** `a_j = 0`, x_k nonbasic: row i of the basis matrix is empty and
the right-hand side 1 there is not reached. -/
theorem Y6c_needs_aj (P : Orig m n) (hj : P.aj = 0) (B : RBasis m n) (E : End) :
    ¬ P.Spans (expandBasis P B (.own E)) := by
  intro h
  obtain ⟨vj, vk, vx, vs, vi, _, a, _, _, b, _, d⟩ := h (fun _ => 0) 1
  rw [hj, a (endStatus_ne_basic _ _ _), b (by simp [expandBasis])] at d
  grind

/-- **Y6 (c), second case.** `a_k = 0`: the same with x_k basic and x_j nonbasic. -/
theorem Y6c_needs_ak (P : Orig m n) (hk : P.ak = 0) (B : RBasis m n) (E : End) :
    ¬ P.Spans (expandBasis P B (.trans E)) := by
  intro h
  obtain ⟨vj, vk, vx, vs, vi, a, _, _, _, b, _, d⟩ := h (fun _ => 0) 1
  rw [hk, a (endStatus_ne_basic _ _ _), b (by simp [expandBasis])] at d
  grind

/-! # Y8: the expanded basis is optimal, so a warm start needs no iteration -/

/-- d = 0 on every basic column (y = 0 for a basic logical): what BTRAN computes. -/
structure Orig.ZeroOnBasic (P : Orig m n) (B : OBasis m n) (yi : Rat) (y : Fin m → Rat) :
    Prop where
  zj : B.sj = .basic → P.dj yi y = 0
  zk : B.sk = .basic → P.dk yi y = 0
  zx : ∀ t, B.sx t = .basic → P.dx yi y t = 0
  zr : ∀ r, B.sr r = .basic → y r = 0
  zi : B.si = .basic → yi = 0

/-- **An optimal basis:** it is a basis; it has a basic solution and multipliers; and WHATEVER
basic solution and multipliers a solver computes from it are feasible and have the right
signs. A simplex started there finds nothing to price and nothing to repair. -/
structure Orig.OptimalBasis (P : Orig m n) (B : OBasis m n) : Prop where
  nonsingular : P.Nonsingular B
  spans : P.Spans B
  hasPrimal : ∃ xj xk x, P.BasicSolution B xj xk x
  hasDual : ∃ yi y, P.ZeroOnBasic B yi y
  primal : ∀ xj xk x, P.BasicSolution B xj xk x → P.Feasible xj xk x
  dual : ∀ yi y, P.ZeroOnBasic B yi y → P.DualFeasible B yi y

theorem basic_solution_unique (P : Orig m n) (B : OBasis m n) (h : P.Nonsingular B)
    {xj xk zj zk : Rat} {x z : Fin n → Rat} (h1 : P.BasicSolution B xj xk x)
    (h2 : P.BasicSolution B zj zk z) : zj = xj ∧ zk = xk ∧ z = x := by
  obtain ⟨a, b, c, _, _⟩ := h (zj - xj) (zk - xk) (fun t => z t - x t)
    (fun r => P.act zj zk z r - P.act xj xk x r)
    ((P.aj * zj + P.ak * zk) - (P.aj * xj + P.ak * xk))
    (fun g => by have := atStatus_unique g h2.atj h1.atj; grind)
    (fun g => by have := atStatus_unique g h2.atk h1.atk; grind)
    (fun t g => by have := atStatus_unique g (h2.atx t) (h1.atx t); grind)
    (fun r g => by have := atStatus_unique g (h2.atr r) (h1.atr r); grind)
    (fun g => by have := atStatus_unique g h2.ati h1.ati; grind)
    (fun r => by unfold Orig.act; rw [dot_sub]; grind)
    (by grind)
  exact ⟨by grind, by grind, funext fun t => by have := c t; grind⟩

theorem multipliers_pair (P : Orig m n) (B : OBasis m n) {yi : Rat} {y : Fin m → Rat}
    (h : P.ZeroOnBasic B yi y) {vj vk vi wi : Rat} {vx : Fin n → Rat} {vs w : Fin m → Rat}
    (h1 : B.sj ≠ .basic → vj = 0) (h2 : B.sk ≠ .basic → vk = 0)
    (h3 : ∀ t, B.sx t ≠ .basic → vx t = 0) (h4 : ∀ r, B.sr r ≠ .basic → vs r = 0)
    (h5 : B.si ≠ .basic → vi = 0) (h6 : ∀ r, P.act vj vk vx r - vs r = w r)
    (h7 : P.aj * vj + P.ak * vk - vi = wi) :
    P.obj vj vk vx = sumN m (fun r => y r * w r) + yi * wi + P.c0 := by
  have key : ∀ (s : Status) (d v : Rat), (s = .basic → d = 0) → (s ≠ .basic → v = 0) →
      d * v = 0 := by
    intro s d v a b
    by_cases g : s = .basic
    · rw [a g]; grind
    · rw [b g]; grind
  have ex : (fun t => P.dx yi y t * vx t) = fun _ => 0 :=
    funext fun t => key _ _ _ (h.zx t) (h3 t)
  have er : (fun r => y r * P.act vj vk vx r) = (fun r => y r * w r) := by
    funext r
    have a := key _ _ _ (h.zr r) (h4 r)
    have b := h6 r
    have : P.act vj vk vx r = w r + vs r := by grind
    rw [this]; grind
  have ei := key _ _ _ h.zi h5
  have e : P.aj * vj + P.ak * vk = wi + vi := by grind
  rw [cost_split P yi y, ex, er, sumN_zero, key _ _ _ h.zj h1, key _ _ _ h.zk h2, e]
  grind

theorem multipliers_unique (P : Orig m n) (B : OBasis m n) (h : P.Spans B)
    {yi zi : Rat} {y z : Fin m → Rat} (h1 : P.ZeroOnBasic B yi y) (h2 : P.ZeroOnBasic B zi z) :
    zi = yi ∧ z = y := by
  have key : ∀ (w : Fin m → Rat) (wi : Rat), sumN m (fun r => y r * w r) + yi * wi =
      sumN m (fun r => z r * w r) + zi * wi := by
    intro w wi
    obtain ⟨vj, vk, vx, vs, vi, a1, a2, a3, a4, a5, a6, a7⟩ := h w wi
    have e1 := multipliers_pair P B h1 a1 a2 a3 a4 a5 a6 a7
    have e2 := multipliers_pair P B h2 a1 a2 a3 a4 a5 a6 a7
    grind
  refine ⟨?_, funext fun r => ?_⟩
  · have := key (fun _ => 0) 1
    simp only [Rat.mul_zero, sumN_zero] at this; grind
  · have := key (fun s => if s = r then 1 else 0) 0
    rw [sumN_single, sumN_single] at this; grind

theorem DualFeasible.zero {P : Orig m n} {B : OBasis m n} {yi : Rat} {y : Fin m → Rat}
    (h : P.DualFeasible B yi y) : P.ZeroOnBasic B yi y := by
  refine ⟨fun g => ?_, fun g => ?_, fun t g => ?_, fun r g => ?_, fun g => ?_⟩
  · have := h.sgj; rw [g] at this; exact this
  · have := h.sgk; rw [g] at this; exact this
  · have := h.sgx t; rw [g] at this; exact this
  · have := h.sgr r; rw [g] at this; exact this
  · have := h.sgi; rw [g] at this; exact this

/-- **Y8.** An optimal reduced basis expands, by any admissible choice (ties included), to an
optimal basis of the original: m + 1 basic columns for the m + 1 rows, and the point
and the multipliers of the simplex are the postsolved ones. -/
theorem Y8_optimal_basis (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat)
    (x : Fin n → Rat) (y : Fin m → Rat) (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0)
    (ch : Choice) (h : (reduce P).KKT B xk x y) (hn : (reduce P).Nonsingular B)
    (hsp : (reduce P).Spans B) (hm : B.count = m) (hc : PrimalOK P B.sk xk ch)
    (hs : DualOK ((reduce P).dk y) ch) :
    P.OptimalBasis (expandBasis P B ch) ∧ (expandBasis P B ch).count = m + 1 ∧
      P.Optimal (P.p - P.q * xk) xk x := by
  have hK := Y5_KKT P hP B xk x y hfree ch h hc hs
  have hN := Y6_nonsingular P hP.hj hP.hk B ch hc.basisOK hn
  have hS := Y6_spans P hP.hj hP.hk B ch hc.basisOK hsp
  have hZ := DualFeasible.zero hK.dual
  refine ⟨⟨hN, hS, ⟨_, _, _, hK.basic⟩, ⟨_, _, hZ⟩, ?_, ?_⟩, ?_, Y5_optimal P _ _ _ _ _ _ hK⟩
  · intro zj zk z hz
    obtain ⟨a, b, c⟩ := basic_solution_unique P _ hN hK.basic hz
    rw [a, b, c]; exact hK.feas
  · intro zi z hz
    obtain ⟨a, b⟩ := multipliers_unique P _ hS hZ hz
    rw [a, b]; exact hK.dual
  · rw [(Y6_count P B xk ch hc).1, hm]

/-- **Y8 with the computable choice.** -/
theorem Y8_choose (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat)
    (x : Fin n → Rat) (y : Fin m → Rat) (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0)
    (h : (reduce P).KKT B xk x y) (hn : (reduce P).Nonsingular B) (hsp : (reduce P).Spans B)
    (hm : B.count = m) :
    P.OptimalBasis (expandBasis P B (choose P B.sk ((reduce P).dk y))) := by
  obtain ⟨h1, h2⟩ := Y4d_choose_is_right P B.sk xk _ h.basic.atk h.dual.sgk
  exact (Y8_optimal_basis P hP B xk x y hfree _ h hn hsp hm h1 h2).1

/-! # Concrete instances -/

/-- Two columns, row i alone: `aj·x_j + ak·x_k = b`. -/
def mini (aj ak b cj ck : Rat) (lj uj lk uk : Option Rat) : Orig 0 0 where
  aj := aj
  ak := ak
  b := b
  arj := fun r => r.elim0
  ark := fun r => r.elim0
  A := fun r => r.elim0
  rl := fun r => r.elim0
  ru := fun r => r.elim0
  cj := cj
  ck := ck
  c := fun t => t.elim0
  c0 := 0
  lj := lj
  uj := uj
  lk := lk
  uk := uk
  xl := fun t => t.elim0
  xu := fun t => t.elim0
  Ij := false
  Ik := false
  I := fun t => t.elim0

def none0 : Fin 0 → Rat := fun t => t.elim0
def rb (s : Status) : RBasis 0 0 := ⟨s, fun t => t.elim0, fun r => r.elim0⟩

theorem mini_applies (aj ak b cj ck : Rat) (lj uj lk uk : Option Rat) (hj : aj ≠ 0)
    (hk : ak ≠ 0) : Applies (mini aj ak b cj ck lj uj lk uk) :=
  ⟨hj, hk, fun h => by simp [mini] at h⟩

/-- Reduced KKT of a `mini` from the facts about x_k alone. -/
theorem mini_red_KKT (P : Orig 0 0) (hI : P.Ik = false) (s : Status) (xk : Rat)
    (h1 : Within1 (reduce P).lk (reduce P).uk xk)
    (h2 : atStatus (reduce P).lk (reduce P).uk s xk)
    (h3 : signOK (reduce P).lk (reduce P).uk s ((reduce P).dk none0)) :
    (reduce P).KKT (rb s) xk none0 none0 :=
  ⟨⟨fun r => r.elim0, h1, fun t => t.elim0, fun h => by simp [reduce, hI] at h,
    fun t => t.elim0⟩, ⟨h2, fun t => t.elim0, fun r => r.elim0⟩,
    ⟨h3, fun t => t.elim0, fun r => r.elim0⟩⟩

theorem within_some (a b v : Rat) (h1 : a ≤ v) (h2 : v ≤ b) : Within1 (some a) (some b) v :=
  ⟨fun _ h => by cases h; exact h1, fun _ h => by cases h; exact h2⟩

theorem bad_interior {lo up : Option Rat} {st : Status} {v d : Rat} (h1 : lo ≠ some v)
    (h2 : up ≠ some v) (hd : d ≠ 0) (ha : atStatus lo up st v) (hs : signOK lo up st d) :
    False := by
  cases st <;> simp_all [atStatus, signOK]

theorem bad_upper {lo up : Option Rat} {st : Status} {v d : Rat} (h1 : lo ≠ some v)
    (hd : 0 < d) (ha : atStatus lo up st v) (hs : signOK lo up st d) : False := by
  cases st <;> simp only [atStatus, signOK] at ha hs
  · grind
  · exact h1 ha
  · rcases hs with ⟨a, h2, h3⟩ | hs
    · rw [ha] at h3; exact h1 (h2.trans h3.symm)
    · grind
  · exact h1 ha.1
  · grind

/-- `x_j + x_k = 4`, x_j in [0, 2], x_k in [0, 5], cost `x_k`: the reduced box is [2, 4],
both ends transferred; the optimum rests on 2. -/
def exT : Orig 0 0 := mini 1 1 4 0 1 (some 0) (some 2) (some 0) (some 5)

theorem exT_reduced : (reduce exT).lk = some 2 ∧ (reduce exT).uk = some 4 ∧
    (reduce exT).KKT (rb .atLower) 2 none0 none0 := by
  have h1 : (reduce exT).lk = some 2 := by decide +kernel
  have h2 : (reduce exT).uk = some 4 := by decide +kernel
  refine ⟨h1, h2, mini_red_KKT exT rfl _ _ ?_ h1 (.inr (by decide +kernel))⟩
  rw [h1, h2]; exact within_some _ _ _ (by decide +kernel) (by decide +kernel)

/-- **Y4 (a).** Y2's formula at a transferred end: `d_k = 1` at x_k = 2, strictly inside
[0, 5]. No assignment of statuses makes it KKT. -/
theorem Y4a_first_formula_at_a_transferred_end :
    exT.dk (exT.yJ none0) none0 = 1 ∧ (0 : Rat) < 2 ∧ (2 : Rat) < 5 ∧
    ∀ B, ¬ exT.KKT B 2 2 none0 (exT.yJ none0) none0 := by
  have hd : exT.dk (exT.yJ none0) none0 = 1 := by decide +kernel
  refine ⟨hd, by decide +kernel, by decide +kernel, fun B h => ?_⟩
  have hs := h.dual.sgk
  rw [hd] at hs
  exact bad_interior (by decide +kernel) (by decide +kernel) (by decide +kernel) h.basic.atk hs

/-- `x_j + x_k = 4`, x_j in [0, 10], x_k in [1, 3], cost `x_k`: x_k rests on its own 1. -/
def exO : Orig 0 0 := mini 1 1 4 0 1 (some 0) (some 10) (some 1) (some 3)

theorem exO_reduced : (reduce exO).lk = some 1 ∧ (reduce exO).uk = some 3 ∧
    (reduce exO).KKT (rb .atLower) 1 none0 none0 := by
  have h1 : (reduce exO).lk = some 1 := by decide +kernel
  have h2 : (reduce exO).uk = some 3 := by decide +kernel
  refine ⟨h1, h2, mini_red_KKT exO rfl _ _ ?_ h1 (.inr (by decide +kernel))⟩
  rw [h1, h2]; exact within_some _ _ _ (by decide +kernel) (by decide +kernel)

/-- **Y4 (b).** Y3's formula at x_k's own bound: `d_j = −1` at x_j = 3, strictly inside
[0, 10]. -/
theorem Y4b_second_formula_at_an_own_bound :
    exO.dj (exO.yK none0) none0 = -1 ∧ (0 : Rat) < 3 ∧ (3 : Rat) < 10 ∧
    ∀ B, ¬ exO.KKT B 3 1 none0 (exO.yK none0) none0 := by
  have hd : exO.dj (exO.yK none0) none0 = -1 := by decide +kernel
  refine ⟨hd, by decide +kernel, by decide +kernel, fun B h => ?_⟩
  have hs := h.dual.sgj
  rw [hd] at hs
  exact bad_interior (by decide +kernel) (by decide +kernel) (by decide +kernel) h.basic.atj hs

/-- `x_j + x_k = 4`, x_j in [0, 2], x_k in [0, 2], cost `c·x_k`: the reduced box is [2, 2],
the lower end transferred, the upper end x_k's own. -/
def exF (c : Rat) : Orig 0 0 := mini 1 1 4 0 c (some 0) (some 2) (some 0) (some 2)

theorem exF_ends (c : Rat) : (reduce (exF c)).lk = some 2 ∧ (reduce (exF c)).uk = some 2 ∧
    (exF c).transEnd .lower = some 2 ∧ (exF c).ownEnd .upper = some 2 ∧
    (exF c).ownEnd .lower = some 0 ∧ (exF c).transEnd .upper = some 4 := by
  have h : ∀ c, ((reduce (exF c)).lk, (reduce (exF c)).uk, (exF c).transEnd .lower,
      (exF c).ownEnd .upper, (exF c).ownEnd .lower, (exF c).transEnd .upper) =
      ((reduce (exF 0)).lk, (reduce (exF 0)).uk, (exF 0).transEnd .lower,
      (exF 0).ownEnd .upper, (exF 0).ownEnd .lower, (exF 0).transEnd .upper) := fun _ => rfl
  have h0 := h c
  simp only [Prod.mk.injEq] at h0
  obtain ⟨a, b, c, d, e, f⟩ := h0
  rw [a, b, c, d, e, f]
  decide +kernel

/-- **Y4 (d), "the bound of x_k that is active came from x_j" does not decide.** Both ends are
active in [2, 2], one from x_j. For cost `x_k` (`d'_k = 1`) the first formula leaves
`d_k = 1` at x_k's own UPPER bound; for cost `−x_k` (`d'_k = −1`) the second leaves `d_j = 1`
at x_j's UPPER bound: each is the wrong choice once, whatever the statuses. -/
theorem Y4d_wrong_end_refuted :
    ((reduce (exF 1)).dk none0 = 1 ∧ (exF 1).dk ((exF 1).yJ none0) none0 = 1 ∧
      ∀ B, ¬ (exF 1).KKT B 2 2 none0 ((exF 1).yJ none0) none0) ∧
    ((reduce (exF (-1))).dk none0 = -1 ∧ (exF (-1)).dj ((exF (-1)).yK none0) none0 = 1 ∧
      ∀ B, ¬ (exF (-1)).KKT B 2 2 none0 ((exF (-1)).yK none0) none0) := by
  have h1 : (exF 1).dk ((exF 1).yJ none0) none0 = 1 := by decide +kernel
  have h2 : (exF (-1)).dj ((exF (-1)).yK none0) none0 = 1 := by decide +kernel
  refine ⟨⟨by decide +kernel, h1, fun B h => ?_⟩, ⟨by decide +kernel, h2, fun B h => ?_⟩⟩
  · have hs := h.dual.sgk
    rw [h1] at hs
    exact bad_upper (by decide +kernel) (by decide +kernel) h.basic.atk hs
  · have hs := h.dual.sgj
    rw [h2] at hs
    exact bad_upper (by decide +kernel) (by decide +kernel) h.basic.atj hs

/-- **Y4 (d), what `choose` does there**, for every nonbasic status the reduced solver may
have given a fixed column. -/
theorem Y4d_choose_on_the_instance (s : Status) (h : s = .atLower ∨ s = .atUpper ∨ s = .fixed) :
    choose (exF 1) s 1 = .trans .lower ∧ choose (exF (-1)) s (-1) = .own .upper := by
  rcases h with rfl | rfl | rfl <;> decide +kernel

/-- **"x_k as it was" (row MPR-04.3) refuted for a fixed x_k.** In `exF (−1)` the reduced
status may be `atLower` or `fixed`; the point is x_k = 2, but x_k's own bounds are [0, 2]:
both statuses are wrong in the original, `atUpper` is the right one. -/
theorem Y4d_status_as_it_was_refuted :
    (reduce (exF (-1))).KKT (rb .atLower) 2 none0 none0 ∧
    (reduce (exF (-1))).KKT (rb .fixed) 2 none0 none0 ∧
    ¬ atStatus (exF (-1)).lk (exF (-1)).uk .atLower 2 ∧
    ¬ atStatus (exF (-1)).lk (exF (-1)).uk .fixed 2 ∧
    (expandBasis (exF (-1)) (rb .fixed) (.own .upper)).sk = .atUpper := by
  obtain ⟨h1, h2, _⟩ := exF_ends (-1)
  have hw : Within1 (reduce (exF (-1))).lk (reduce (exF (-1))).uk 2 := by
    rw [h1, h2]; exact within_some _ _ _ Rat.le_refl Rat.le_refl
  refine ⟨mini_red_KKT _ rfl _ _ hw h1 (.inl ⟨2, h1, h2⟩),
    mini_red_KKT _ rfl _ _ hw ⟨h1, h2⟩ ⟨2, h1, h2⟩, ?_, ?_, by decide +kernel⟩
  · intro h; exact absurd (show (exF (-1)).lk = some 2 from h) (by decide +kernel)
  · intro h; exact absurd h.1 (by decide +kernel)

/-- **Y5, a nonbasic FREE row refuted.** A free row whose logical is nonbasic "at 0" in the
reduced problem has the activity `a_rj·p` in the original, which is 0 only by accident. (Such
a row has y = 0, so optimality is untouched; only the status is wrong.) -/
theorem Y5_free_row_refuted (s v : Rat) (hs : s ≠ 0)
    (h : atStatus ((none : Option Rat).map (fun l => l - s)) ((none : Option Rat).map (fun u => u - s))
      .atZero v) : ¬ atStatus none none .atZero (v + s) := by
  intro h'
  have h1 := h.2.2
  have h2 := h'.2.2
  grind

/-! ## An instance with other rows and another column (the hypotheses of Y8 can be met) -/

/-- The example of DoubletonEquations.lean: `x_j + 2·x_k = 4`; `x_j + x_k + x_l ≤ 10`;
`x_k − x_l ≥ −3`; `min 3·x_j + x_k + 2·x_l + 5`; x_j in [0, 2], x_k in [0, 5], `x_l ≥ 0`. -/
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

/-- Its reduced optimal basis: x_k at the upper end 2 (from `x_j ≥ 0`), x_l at 0, both
logicals basic. -/
def exampleB : RBasis 2 1 := ⟨.atUpper, fun _ => .atLower, fun _ => .basic⟩

/-- **Y8 on numbers.** The reduced cost of x_k is −5; the choice is the transferred upper end;
`y_i = 1/2`, `d_j = 5/2` at `x_j = 0`, `d_k = 0`; the expanded basis is optimal. -/
theorem Y8_example :
    (reduce exampleP).dk (fun _ => 0) = -5 ∧ choose exampleP .atUpper (-5) = .trans .upper ∧
    exampleP.yK (fun _ => 0) = 1 / 2 ∧ exampleP.dj (1 / 2) (fun _ => 0) = 5 / 2 ∧
    exampleP.dk (1 / 2) (fun _ => 0) = 0 ∧
    exampleP.OptimalBasis (expandBasis exampleP exampleB (.trans .upper)) := by
  have hd : (reduce exampleP).dk (fun _ => 0) = -5 := by decide +kernel
  have hch : choose exampleP .atUpper (-5) = .trans .upper := by decide +kernel
  refine ⟨hd, hch, by decide +kernel, by decide +kernel, by decide +kernel, ?_⟩
  have hl : (reduce exampleP).lk = some 1 := by decide +kernel
  have hu : (reduce exampleP).uk = some 2 := by decide +kernel
  have hK : (reduce exampleP).KKT exampleB 2 (fun _ => 0) (fun _ => 0) := by
    refine ⟨⟨?_, ?_, ?_, ?_, ?_⟩, ⟨hu, fun _ => rfl, fun _ => trivial⟩,
      ⟨.inr (by rw [hd]; decide +kernel), fun t => .inr ?_, fun _ => rfl⟩⟩
    · intro r
      have h : r = 0 ∨ r = 1 := by omega
      rcases h with rfl | rfl
      · have a : (reduce exampleP).rl 0 = none := by decide +kernel
        have b : (reduce exampleP).ru 0 = some 6 := by decide +kernel
        have c : (reduce exampleP).act 2 (fun _ => 0) 0 = -2 := by decide +kernel
        rw [a, b, c]
        exact ⟨fun _ h => (by cases h), fun _ h => (by cases h; decide +kernel)⟩
      · have a : (reduce exampleP).rl 1 = some (-3) := by decide +kernel
        have b : (reduce exampleP).ru 1 = none := by decide +kernel
        have c : (reduce exampleP).act 2 (fun _ => 0) 1 = 2 := by decide +kernel
        rw [a, b, c]
        exact ⟨fun _ h => (by cases h; decide +kernel), fun _ h => (by cases h)⟩
    · rw [hl, hu]; exact within_some _ _ _ (by decide +kernel) (by decide +kernel)
    · intro t; exact ⟨fun _ h => (by cases h; decide +kernel), fun _ h => (by cases h)⟩
    · intro h; exact absurd h (by decide +kernel)
    · intro t h; exact absurd (show false = true from h) (by decide +kernel)
    · have h : t = 0 := by omega
      subst h; decide +kernel
  have dot0 : ∀ (c vx : Fin 1 → Rat), (∀ t, vx t = 0) → dot c vx = 0 := by
    intro c vx h
    show (0 : Rat) + c (Fin.last 0) * vx (Fin.last 0) = 0
    rw [h]; grind
  have hn : (reduce exampleP).Nonsingular exampleB := by
    intro vk vx vs h1 h2 h3 h4
    have a : vk = 0 := h1 (by simp [exampleB])
    have b : ∀ t, vx t = 0 := fun t => h2 t (by simp [exampleB])
    refine ⟨a, b, fun r => ?_⟩
    have := h4 r
    unfold Red.act at this
    rw [a, dot0 _ _ b] at this; grind
  have hs : (reduce exampleP).Spans exampleB := by
    intro w
    refine ⟨0, fun _ => 0, fun r => -w r, fun _ => rfl, fun _ _ => rfl,
      fun r h => absurd rfl h, fun r => ?_⟩
    unfold Red.act
    rw [dot0 _ _ (fun _ => rfl)]; grind
  have := Y8_choose exampleP ⟨by decide +kernel, by decide +kernel,
    fun h => absurd h (by decide +kernel)⟩ exampleB 2 _ _
    (fun r h => absurd h (by simp [exampleB])) hK hn hs (by decide +kernel)
  rw [hd, show exampleB.sk = .atUpper from rfl, hch] at this
  exact this

/-! # Y7: without duals -/

/-- **Y7, "without duals: x_j basic" refuted.** In `exT` the reduced basis has x_k at the
transferred end 2. With x_j basic and x_k nonbasic the basis IS nonsingular, but its basic
solution has x_k = 0, x_j = 4 or x_k = 5, x_j = −1: never feasible. -/
theorem Y7_always_xj_basic_refuted :
    (reduce exT).KKT (rb .atLower) 2 none0 none0 ∧
    ∀ s, s ≠ Status.basic → ∀ xj xk x,
      exT.BasicSolution ⟨.basic, s, fun t => t.elim0, fun r => r.elim0, .fixed⟩ xj xk x →
        ((xk = 0 ∧ xj = 4) ∨ (xk = 5 ∧ xj = -1)) ∧ ¬ exT.Feasible xj xk x := by
  refine ⟨exT_reduced.2.2, fun s hs xj xk x h => ?_⟩
  have hi : (4 : Rat) = 1 * xj + 1 * xk := Option.some.inj h.ati.1
  have hk : xk = 0 ∨ xk = 5 := by
    have := h.atk
    cases s with
    | basic => exact absurd rfl hs
    | atLower => exact .inl (Option.some.inj (this : some (0 : Rat) = some xk)).symm
    | atUpper => exact .inr (Option.some.inj (this : some (5 : Rat) = some xk)).symm
    | fixed => exact .inl (Option.some.inj (this.1 : some (0 : Rat) = some xk)).symm
    | atZero => exact absurd this.1 (by decide +kernel)
  have hp : (xk = 0 ∧ xj = 4) ∨ (xk = 5 ∧ xj = -1) := by
    rcases hk with e | e
    · exact .inl ⟨e, by grind⟩
    · exact .inr ⟨e, by grind⟩
  refine ⟨hp, fun hf => ?_⟩
  have h1 := hf.boxj.1 0 rfl
  have h2 := hf.boxj.2 2 rfl
  grind

/-- **Y7:** the basis refuted above is still a basis: Y6 alone does not make it usable. -/
theorem Y7_it_is_a_basis (s : Status) (hs : s ≠ .basic) :
    exT.Nonsingular ⟨.basic, s, fun t => t.elim0, fun r => r.elim0, .fixed⟩ := by
  intro vj vk vx vs vi _ h2 _ _ h5 _ h7
  have a := h2 hs
  have b := h5 (by simp)
  have c : (1 : Rat) * vj + 1 * vk - vi = 0 := h7
  exact ⟨by grind, a, fun t => t.elim0, fun r => r.elim0, b⟩

/-- **Y7 in general, the lower end.** The transferred lower end `t` is above x_k's own `l`:
with x_k at `l`, x_j is outside its bounds. -/
theorem Y7_own_lower_is_outside (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (t l : Rat)
    (ht : P.transEnd .lower = some t) (h : l < t) : ¬ Within1 P.lj P.uj (P.p - P.q * l) := by
  intro hw
  have := ((D4_transfer P.p P.q P.lj P.uj l (q_ne_zero _ _ hj hk)).mp hw).1 t ht
  grind

/-- **Y7 in general, the upper end.** -/
theorem Y7_own_upper_is_outside (P : Orig m n) (hj : P.aj ≠ 0) (hk : P.ak ≠ 0) (t u : Rat)
    (ht : P.transEnd .upper = some t) (h : t < u) : ¬ Within1 P.lj P.uj (P.p - P.q * u) := by
  intro hw
  have := ((D4_transfer P.p P.q P.lj P.uj u (q_ne_zero _ _ hj hk)).mp hw).2 t ht
  grind

/-- **Y7, "at EITHER of its own bounds" refuted as a general claim.** As `exT` but x_k ≤ 3:
the transferred lower end 2 is active, x_k's own lower 0 gives x_j = 4 (outside), its own upper
3 gives x_j = 1, inside [0, 2]: feasible, but another vertex, with a different cost. -/
theorem Y7_other_side_refuted :
    let P := mini 1 1 4 0 1 (some 0) (some 2) (some 0) (some 3)
    P.transEnd .lower = some 2 ∧ (reduce P).lk = some 2 ∧ P.p - P.q * 3 = 1 ∧
    ((0 : Rat) ≤ 1 ∧ (1 : Rat) ≤ 2) ∧ P.obj 1 3 none0 = 3 ∧ P.obj 2 2 none0 = 2 := by
  decide +kernel

/-- **Y7, the nearest true rule.** Without duals, choose by the status of x_k and the supplier
of the end it is at (`choose` with d = 0): the expanded point is feasible and is the basic
solution of the expanded basis, which is a basis with one more basic column. -/
theorem Y7_without_duals (P : Orig m n) (hP : Applies P) (B : RBasis m n) (xk : Rat)
    (x : Fin n → Rat) (hfree : ∀ r, B.sr r = .atZero → P.arj r * P.p = 0)
    (hf : (reduce P).Feasible xk x) (hb : (reduce P).BasicSolution B xk x)
    (hn : (reduce P).Nonsingular B) (hs : (reduce P).Spans B) :
    P.Feasible (P.p - P.q * xk) xk x ∧
    P.BasicSolution (expandBasis P B (choose P B.sk 0)) (P.p - P.q * xk) xk x ∧
    P.Nonsingular (expandBasis P B (choose P B.sk 0)) ∧
    P.Spans (expandBasis P B (choose P B.sk 0)) ∧
    (expandBasis P B (choose P B.sk 0)).count = B.count + 1 := by
  have hc := choose_without_duals P B.sk xk hb.atk
  obtain ⟨h1, h2⟩ := Y5_primal P hP B xk x hfree _ hf hb hc
  exact ⟨h1, h2, Y6_nonsingular P hP.hj hP.hk B _ hc.basisOK hn,
    Y6_spans P hP.hj hP.hk B _ hc.basisOK hs, (Y6_count P B xk _ hc).1⟩

/-- **Y7, when the end is not in doubt, no duals are needed:** if x_k's reduced box is not a
point, `choose` with d = 0 gives the choice that the duals give. -/
theorem Y7_duals_only_matter_when_fixed (P : Orig m n) (st : Status) (d : Rat)
    (hnf : ¬ isFixed (reduce P).lk (reduce P).uk)
    (hs : signOK (reduce P).lk (reduce P).uk st d) : choose P st d = choose P st 0 := by
  by_cases h : st = .basic ∨ st = .atZero
  · simp [choose, h]
  · have e : leansOn st d = leansOn st 0 := by
      cases st <;> simp only [signOK] at hs
      · simp at h
      · have := hs.resolve_left hnf
        unfold leansOn
        by_cases h1 : 0 < d
        · simp [h1]
        · have h2 : ¬ d < 0 := by grind
          simp [h1, h2]
      · have := hs.resolve_left hnf
        have h1 : ¬ 0 < d := by grind
        unfold leansOn
        by_cases h2 : d < 0
        · simp [h1, h2]
        · simp [h1, h2]
      · exact absurd hs hnf
      · simp at h
    unfold choose; rw [e]

/-- **Y7, the fixed case.** `exF 1` and `exF (−1)` differ only in the cost, so nothing without
duals tells them apart; both choices are primally admissible in both, and each is dual
feasible in one and not in the other. -/
theorem Y7_fixed_case_undecided :
    (∀ c s, s ≠ Status.basic →
      PrimalOK (exF c) s 2 (.trans .lower) ∧ PrimalOK (exF c) s 2 (.own .upper)) ∧
    (DualOK ((reduce (exF 1)).dk none0) (.trans .lower) ∧
      ¬ DualOK ((reduce (exF 1)).dk none0) (.own .upper)) ∧
    (¬ DualOK ((reduce (exF (-1))).dk none0) (.trans .lower) ∧
      DualOK ((reduce (exF (-1))).dk none0) (.own .upper)) := by
  have h1 : (reduce (exF 1)).dk none0 = 1 := by decide +kernel
  have h2 : (reduce (exF (-1))).dk none0 = -1 := by decide +kernel
  refine ⟨fun c s hs => ⟨⟨hs, (exF_ends c).2.2.1⟩, ⟨hs, (exF_ends c).2.2.2.1⟩⟩, ?_, ?_⟩
  · rw [h1]; exact ⟨by simp only [DualOK, EndSign]; decide +kernel,
      by simp only [DualOK, EndSign]; decide +kernel⟩
  · rw [h2]; exact ⟨by simp only [DualOK, EndSign]; decide +kernel,
      by simp only [DualOK, EndSign]; decide +kernel⟩

/-! # Y9: where the claims stop -/

/-- **Y9 (a).** `x_j + x_k ≤ 4` treated as an equation, cost `x_j + x_k`, x_j, x_k ≥ 0. At the
"expanded" point the row leans on its upper end, where y_i ≤ 0 is asked; both formulae give
`y_i = 1`. (And the point (4, 0) costs 4, the feasible (0, 0) costs 0.) -/
theorem Y9a_inequality_refuted :
    let P := mini 1 1 4 1 1 (some 0) none (some 0) none
    P.yJ none0 = 1 ∧ P.yK none0 = 1 ∧ (1 * 4 + 1 * 0 : Rat) = 4 ∧
    ¬ signOK none (some 4) .atUpper (P.yJ none0) ∧
    P.obj 4 0 none0 = 4 ∧ P.obj 0 0 none0 = 0 := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel, ?_, by decide +kernel,
    by decide +kernel⟩
  rw [show (mini 1 1 4 1 1 (some 0) none (some 0) none).yJ none0 = 1 by decide +kernel]
  rintro (⟨a, h, _⟩ | h)
  · simp at h
  · exact absurd h (by decide +kernel)

/-- **Y9 (b).** A third column l with entry `a_il` in row i: its reduced cost moves by
`a_il·y_i`, so "unchanged" holds exactly when that product is 0. -/
theorem Y9b_third_column (cl rest ail yi : Rat) :
    cl - (rest + ail * yi) = cl - rest ↔ ail = 0 ∨ yi = 0 := by
  rw [← Rat.mul_eq_zero]; constructor <;> intro h <;> grind

/-- **Y9 (b), numbers.** `x_j + x_k + x_l = 4`, cost `x_j + x_l`: `y_i = 1`, `d_l = 0`, not 1. -/
theorem Y9b_instance_refuted :
    (mini 1 1 4 1 0 none none none none).yJ none0 = 1 ∧ (1 - (0 + 1 * 1) : Rat) ≠ 1 - 0 := by
  decide +kernel

/-- **Y9 (c).** `x_j + 2·x_k = 4`, x_j ≤ 3, x_k integer: the transferred end 1/2 is rounded to
1, where x_j = 2 is not at its bound 3. Y3 to Y8 are for the LP (mode `.full`), with
unrounded bounds. -/
theorem Y9c_rounded_end_refuted :
    transLo (4 / 1) (2 / 1) none (some 3) = some (1 / 2) ∧ ((1 / 2 : Rat).ceil : Rat) = 1 ∧
    (4 / 1 - 2 / 1 * (1 / 2) : Rat) = 3 ∧ (4 / 1 - 2 / 1 * 1 : Rat) = 2 ∧ (2 : Rat) ≠ 3 := by
  decide +kernel

end DoubletonDuals

#print axioms DoubletonDuals.Y1_identity
#print axioms DoubletonDuals.Y1_other_columns
#print axioms DoubletonDuals.Y2_xj_basic
#print axioms DoubletonDuals.Y3_transferred
#print axioms DoubletonDuals.Y3_rests_on_its_bound
#print axioms DoubletonDuals.Y3_sign
#print axioms DoubletonDuals.Y3_four_cases
#print axioms DoubletonDuals.Y4a_first_formula_at_a_transferred_end
#print axioms DoubletonDuals.Y4b_second_formula_at_an_own_bound
#print axioms DoubletonDuals.Y4c_tie
#print axioms DoubletonDuals.Y4d_choose_is_right
#print axioms DoubletonDuals.Y4d_two_transferred_ends
#print axioms DoubletonDuals.Y4d_formulae_agree_iff
#print axioms DoubletonDuals.Y4d_wrong_end_refuted
#print axioms DoubletonDuals.Y4d_choose_on_the_instance
#print axioms DoubletonDuals.Y4d_status_as_it_was_refuted
#print axioms DoubletonDuals.Y5_primal
#print axioms DoubletonDuals.Y5_dual
#print axioms DoubletonDuals.Y5_KKT
#print axioms DoubletonDuals.Y5_choose
#print axioms DoubletonDuals.Y5_optimal
#print axioms DoubletonDuals.Y5_free_row_refuted
#print axioms DoubletonDuals.Y6_count
#print axioms DoubletonDuals.Y6_nonsingular
#print axioms DoubletonDuals.Y6_spans
#print axioms DoubletonDuals.Y6c_needs_aj
#print axioms DoubletonDuals.Y6c_needs_ak
#print axioms DoubletonDuals.Y7_always_xj_basic_refuted
#print axioms DoubletonDuals.Y7_it_is_a_basis
#print axioms DoubletonDuals.Y7_own_lower_is_outside
#print axioms DoubletonDuals.Y7_own_upper_is_outside
#print axioms DoubletonDuals.Y7_other_side_refuted
#print axioms DoubletonDuals.Y7_without_duals
#print axioms DoubletonDuals.Y7_duals_only_matter_when_fixed
#print axioms DoubletonDuals.Y7_fixed_case_undecided
#print axioms DoubletonDuals.Y8_optimal_basis
#print axioms DoubletonDuals.Y8_choose
#print axioms DoubletonDuals.Y8_example
#print axioms DoubletonDuals.exT_reduced
#print axioms DoubletonDuals.Y9a_inequality_refuted
#print axioms DoubletonDuals.Y9b_third_column
#print axioms DoubletonDuals.Y9b_instance_refuted
#print axioms DoubletonDuals.Y9c_rounded_end_refuted
#print axioms DoubletonDuals.exO_reduced
