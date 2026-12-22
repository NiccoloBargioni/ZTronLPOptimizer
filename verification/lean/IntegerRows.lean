/-
  IntegerRows.lean — exact-arithmetic claims behind the MILP presolve rule M3, integer rows
  (SPECIFICATION-v0.2.md §7.3 "M3 — Integer rows.", group PRE-23).

  The rule.  A row `rl ≤ Σ a_j·x_j ≤ ru` whose active columns are all integer (fixed columns
  taken out, bounds shifted by their contribution).  A scale `s` (a power of ten up to 10⁶)
  makes every `s·a_j` an integer; `G` is the gcd of those integers, `g = G/s`; the bounds are
  rounded inward: `ru ← g·⌊ru/g + t⌋`, `rl ← g·⌈rl/g − t⌉` (`t = 10⁻⁹`; the design: `t = 0`).
  Crossed rounded bounds mean `.infeasible`.

  Floors and ceilings are the core library's `Rat.floor`, `Rat.ceil` (with its lemmas
  `Rat.floor_le`, `Rat.le_floor_iff`, `Rat.floor_lt_iff`, `Rat.le_ceil`, `Rat.ceil_le_iff`);
  the gcd of a list is a fold of the core `Int.gcd`.  Columns are indices `j ∈ cols`,
  coefficients `a : Nat → Rat`, integer points `x : Nat → Int`.

  Sections R1 to R7 follow the brief.  `lsum`, `isum` and the order helpers are copied from
  MIRRounding.lean.  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Self-contained; core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean IntegerRows.lean
-/

namespace IntegerRows

/-! # Copied from MIRRounding.lean -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-- Pointwise equal summands give equal sums. -/
theorem lsum_congr {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x = g x) → lsum xs f = lsum xs g
  | [], _ => rfl
  | x :: xs, h => by
    simp only [lsum]
    rw [h x (List.mem_cons_self ..), lsum_congr f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))]

/-- Pointwise smaller summands give a smaller sum. -/
theorem lsum_le {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x ≤ g x) → lsum xs f ≤ lsum xs g
  | [], _ => by simp only [lsum]; grind
  | x :: xs, h => by
    simp only [lsum]
    have hx := h x (List.mem_cons_self ..)
    have r := lsum_le f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

/-- A sum of pointwise sums is the sum of the sums. -/
theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

/-- A constant times a sum. -/
theorem lsum_mul_left {α : Type} (c : Rat) (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => c * f x) = c * lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_mul_left c f xs]; grind

/-- The sum of a constant is the length times it. -/
theorem lsum_const {α : Type} (c : Rat) :
    ∀ (xs : List α), lsum xs (fun _ => c) = (xs.length : Rat) * c
  | [] => by simp only [lsum, List.length_nil]; grind
  | _ :: xs => by
    simp only [lsum, List.length_cons]
    rw [lsum_const c xs, Rat.natCast_add, show ((1 : Nat) : Rat) = 1 from rfl]; grind

/-- `isum xs f = Σ_{x ∈ xs} f x` over `Int`. -/
def isum {α : Type} : List α → (α → Int) → Int
  | [], _ => 0
  | x :: xs, f => f x + isum xs f

/-- The cast of an integer sum is the sum of the casts. -/
theorem isum_cast {α : Type} (f : α → Int) :
    ∀ (xs : List α), ((isum xs f : Int) : Rat) = lsum xs (fun x => (f x : Rat))
  | [] => by simp only [isum, lsum]; rfl
  | x :: xs => by simp only [isum, lsum]; rw [Rat.intCast_add, isum_cast f xs]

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

/-- `g·(a/g) = a` for `g ≠ 0`. -/
theorem mul_div_cancel'' (a g : Rat) (hg : g ≠ 0) : g * (a / g) = a := by
  have := div_mul_cancel' a g hg; grind

/-! # The rounded bounds -/

/-- The activity `Σ a_j·x_j` at an integer point. -/
def act (cols : List Nat) (a : Nat → Rat) (x : Nat → Int) : Rat :=
  lsum cols (fun j => a j * (x j : Rat))

/-- The upper bound rounded with `t = 0`: `g·⌊ru/g⌋`. -/
def roundDown (g r : Rat) : Rat := g * (((r / g).floor : Int) : Rat)

/-- The lower bound rounded with `t = 0`: `g·⌈rl/g⌉`. -/
def roundUp (g r : Rat) : Rat := g * (((r / g).ceil : Int) : Rat)

/-- The code's upper bound: `g·⌊ru/g + t⌋`. -/
def roundDownT (g t r : Rat) : Rat := g * (((r / g + t).floor : Int) : Rat)

/-- The code's lower bound: `g·⌈rl/g − t⌉`. -/
def roundUpT (g t r : Rat) : Rat := g * (((r / g - t).ceil : Int) : Rat)

/-- The gcd of a list of integers, a fold of the core `Int.gcd` (0 for the empty list). -/
def gcdList : List Int → Nat
  | [] => 0
  | c :: cs => Int.gcd c (gcdList cs : Int)

/-! # R1: the activity is a multiple of g -/

/-- **R1.** If `a_j = g·k_j` with integers `k_j`, the activity at every integer point is `g`
times the integer `Σ k_j·x_j` (no sign condition on `g` is needed). -/
theorem R1_multiple (cols : List Nat) (a : Nat → Rat) (k x : Nat → Int) (g : Rat)
    (h : ∀ j ∈ cols, a j = g * (k j : Rat)) :
    act cols a x = g * ((isum cols (fun j => k j * x j) : Int) : Rat) := by
  unfold act
  rw [isum_cast, ← lsum_mul_left]
  apply lsum_congr
  intro j hj
  rw [h j hj, Rat.intCast_mul]
  grind

/-- The gcd of a list divides every entry. -/
theorem gcdList_dvd : ∀ (cs : List Int), ∀ c ∈ cs, ((gcdList cs : Nat) : Int) ∣ c
  | [], c, hc => by cases hc
  | c0 :: cs, c, hc => by
    simp only [gcdList]
    rcases List.mem_cons.mp hc with h | h
    · rw [h]; exact Int.gcd_dvd_left _ _
    · exact Int.dvd_trans (Int.gcd_dvd_right _ _) (gcdList_dvd cs c h)

/-- Every common divisor of the list divides its gcd. -/
theorem dvd_gcdList (d : Nat) : ∀ (cs : List Int), (∀ c ∈ cs, (d : Int) ∣ c) → d ∣ gcdList cs
  | [], _ => by simp only [gcdList]; exact Nat.dvd_zero d
  | c0 :: cs, h => by
    simp only [gcdList]
    apply Int.dvd_gcd (h c0 (List.mem_cons_self ..))
    exact Int.natCast_dvd_natCast.mpr
      (dvd_gcdList d cs (fun c hc => h c (List.mem_cons_of_mem _ hc)))

/-- **R6 (the scale).** If `s·a_j = c_j` with integers `c_j`, `s > 0`, and `G` divides every
`c_j`, then `a_j = (G/s)·k_j` with the integer `k_j = c_j / G`. -/
theorem R6_scale (cols : List Nat) (a : Nat → Rat) (c : Nat → Int) (s : Rat) (G : Int)
    (hs : 0 < s) (hsc : ∀ j ∈ cols, s * a j = (c j : Rat)) (hG : ∀ j ∈ cols, G ∣ c j) :
    ∀ j ∈ cols, a j = ((G : Rat) / s) * ((c j / G : Int) : Rat) := by
  intro j hj
  have e1 : (c j : Rat) = (G : Rat) * ((c j / G : Int) : Rat) := by
    rw [← Rat.intCast_mul, Int.mul_ediv_cancel' (hG j hj)]
  have e2 := hsc j hj
  have hinv := Rat.mul_inv_cancel s (by grind)
  rw [Rat.div_def]
  grind

/-- **R1 with the gcd.** `s > 0`, `s·a_j = c_j` integers, `G = gcd(c_j)`: the activity at
every integer point is `G/s` times an integer. -/
theorem R1_gcd (cols : List Nat) (a : Nat → Rat) (c x : Nat → Int) (s : Rat) (hs : 0 < s)
    (hsc : ∀ j ∈ cols, s * a j = (c j : Rat)) :
    ∃ K : Int, act cols a x = (((gcdList (cols.map c) : Nat) : Int) : Rat) / s * (K : Rat) := by
  have hG : ∀ j ∈ cols, ((gcdList (cols.map c) : Nat) : Int) ∣ c j :=
    fun j hj => gcdList_dvd _ _ (List.mem_map_of_mem hj)
  exact ⟨_, R1_multiple cols a _ x _ (R6_scale cols a c s _ hs hsc hG)⟩

/-! # R2: the rounding keeps exactly the integer points (t = 0) -/

/-- **R2 (upper side).** For `g > 0` and an integer `n`: `g·n ≤ ru ↔ g·n ≤ g·⌊ru/g⌋`. -/
theorem R2_upper (g ru : Rat) (n : Int) (hg : 0 < g) :
    g * (n : Rat) ≤ ru ↔ g * (n : Rat) ≤ roundDown g ru := by
  unfold roundDown
  have e1 : g * (n : Rat) ≤ ru ↔ (n : Rat) ≤ ru / g := by
    rw [le_div_iff' ru n g hg, Rat.mul_comm]
  have e2 : g * (n : Rat) ≤ g * (((ru / g).floor : Int) : Rat) ↔
      (n : Rat) ≤ (((ru / g).floor : Int) : Rat) := by
    rw [Rat.mul_comm g, Rat.mul_comm g]; exact mul_le_mul_pos _ _ _ hg
  rw [e1, e2, Rat.intCast_le_intCast, Rat.le_floor_iff]

/-- **R2 (lower side).** For `g > 0` and an integer `n`: `rl ≤ g·n ↔ g·⌈rl/g⌉ ≤ g·n`. -/
theorem R2_lower (g rl : Rat) (n : Int) (hg : 0 < g) :
    rl ≤ g * (n : Rat) ↔ roundUp g rl ≤ g * (n : Rat) := by
  unfold roundUp
  have e1 : rl ≤ g * (n : Rat) ↔ rl / g ≤ (n : Rat) := by
    rw [div_le_iff' rl n g hg, Rat.mul_comm]
  have e2 : g * (((rl / g).ceil : Int) : Rat) ≤ g * (n : Rat) ↔
      (((rl / g).ceil : Int) : Rat) ≤ (n : Rat) := by
    rw [Rat.mul_comm g, Rat.mul_comm g]; exact mul_le_mul_pos _ _ _ hg
  rw [e1, e2, Rat.intCast_le_intCast, Rat.ceil_le_iff]

/-- **R2 (inside).** The rounded bounds lie inside the given ones. -/
theorem R2_inside (g rl ru : Rat) (hg : 0 < g) :
    roundDown g ru ≤ ru ∧ rl ≤ roundUp g rl := by
  unfold roundDown roundUp
  have h1 := (le_div_iff' ru _ g hg).mp (Rat.floor_le (ru / g))
  have h2 := (div_le_iff' rl _ g hg).mp (Rat.le_ceil (x := rl / g))
  exact ⟨by rw [Rat.mul_comm]; exact h1, by rw [Rat.mul_comm]; exact h2⟩

/-- **R2 (the row).** `g > 0`, `a_j = g·k_j`: at every integer point the rounded row holds
exactly when the given row does (no integer point lost, none gained). -/
theorem R2_row (cols : List Nat) (a : Nat → Rat) (k x : Nat → Int) (g rl ru : Rat)
    (hg : 0 < g) (h : ∀ j ∈ cols, a j = g * (k j : Rat)) :
    (rl ≤ act cols a x ∧ act cols a x ≤ ru) ↔
      (roundUp g rl ≤ act cols a x ∧ act cols a x ≤ roundDown g ru) := by
  rw [R1_multiple cols a k x g h, R2_lower g rl _ hg, R2_upper g ru _ hg]

/-! # R3: the largest divisor is the gcd -/

/-- **R3 (a multiple of a divisor is a divisor).** If `a_j = g·k_j` and `k_j = d·m_j`, then
`a_j = (g·d)·m_j`, so R2 holds with `g·d`. -/
theorem R3_multiple_divisor (cols : List Nat) (a : Nat → Rat) (k m : Nat → Int) (g : Rat)
    (d : Int) (h : ∀ j ∈ cols, a j = g * (k j : Rat)) (hk : ∀ j ∈ cols, k j = d * m j) :
    ∀ j ∈ cols, a j = (g * (d : Rat)) * (m j : Rat) := by
  intro j hj
  rw [h j hj, hk j hj, Rat.intCast_mul]; grind

/-- **R3 (tighter, upper).** `g > 0`, an integer `d ≥ 1`: `g·d·⌊ru/(g·d)⌋ ≤ g·⌊ru/g⌋`. -/
theorem R3_tighter_upper (g ru : Rat) (d : Int) (hg : 0 < g) (hd : 1 ≤ d) :
    roundDown (g * (d : Rat)) ru ≤ roundDown g ru := by
  have hd' := Rat.intCast_lt_intCast.mpr (show (0 : Int) < d by omega)
  rw [Rat.intCast_zero] at hd'
  have hgd : 0 < g * (d : Rat) := Rat.mul_pos hg hd'
  have hin := (R2_inside (g * (d : Rat)) 0 ru hgd).1
  have e : roundDown (g * (d : Rat)) ru =
      g * ((d * (ru / (g * (d : Rat))).floor : Int) : Rat) := by
    unfold roundDown; rw [Rat.intCast_mul]; grind
  rw [e] at hin ⊢
  exact (R2_upper g ru _ hg).mp hin

/-- **R3 (tighter, lower).** `g > 0`, an integer `d ≥ 1`: `g·⌈rl/g⌉ ≤ g·d·⌈rl/(g·d)⌉`. -/
theorem R3_tighter_lower (g rl : Rat) (d : Int) (hg : 0 < g) (hd : 1 ≤ d) :
    roundUp g rl ≤ roundUp (g * (d : Rat)) rl := by
  have hd' := Rat.intCast_lt_intCast.mpr (show (0 : Int) < d by omega)
  rw [Rat.intCast_zero] at hd'
  have hgd : 0 < g * (d : Rat) := Rat.mul_pos hg hd'
  have hin := (R2_inside (g * (d : Rat)) rl 0 hgd).2
  have e : roundUp (g * (d : Rat)) rl =
      g * ((d * (rl / (g * (d : Rat))).ceil : Int) : Rat) := by
    unfold roundUp; rw [Rat.intCast_mul]; grind
  rw [e] at hin ⊢
  exact (R2_lower g rl _ hg).mp hin

/-- **R3 (the gcd is the tightest).** `s > 0`; `D > 0` any common divisor of the integers
`c_j = s·a_j`, `G = gcd(c_j) > 0`: rounding with `G/s` is at least as tight as with `D/s`,
on both sides. -/
theorem R3_gcd_tightest (cs : List Int) (s ru rl : Rat) (D : Nat) (hs : 0 < s) (hD : 0 < D)
    (hDc : ∀ c ∈ cs, (D : Int) ∣ c) (hG : 0 < gcdList cs) :
    roundDown ((((gcdList cs : Nat) : Int) : Rat) / s) ru ≤
        roundDown (((D : Int) : Rat) / s) ru ∧
      roundUp (((D : Int) : Rat) / s) rl ≤
        roundUp ((((gcdList cs : Nat) : Int) : Rat) / s) rl := by
  obtain ⟨d, hd⟩ := dvd_gcdList D cs hDc
  have hd1 : 1 ≤ (d : Int) := by
    have : 0 < d := by
      apply Nat.pos_of_ne_zero; intro h0; rw [h0, Nat.mul_zero] at hd; omega
    omega
  have e : (((gcdList cs : Nat) : Int) : Rat) / s = (((D : Int) : Rat) / s) * (((d : Int)) : Rat) := by
    rw [hd, Int.natCast_mul, Rat.intCast_mul, Rat.div_def, Rat.div_def]; grind
  have hDs : 0 < ((D : Int) : Rat) / s := by
    have h0 := Rat.intCast_lt_intCast.mpr (show (0 : Int) < (D : Int) by omega)
    rw [Rat.intCast_zero] at h0
    apply Classical.byContradiction; intro hn
    have h1 : ((D : Int) : Rat) / s ≤ 0 := by grind
    have := (div_le_iff' ((D : Int) : Rat) 0 s hs).mp h1
    grind
  rw [e]
  exact ⟨R3_tighter_upper _ ru _ hDs hd1, R3_tighter_lower _ rl _ hDs hd1⟩

/-- **R3 (attained, examples only).** The gcd's bound is reached by an integer point on the
rows' examples: `2x + 4y ≤ 7` → `6` at `(1, 1)`; `0.5x + 1.5y ≤ 7.3` → `7` at `(2, 4)`.  The
general claim (Bézout for free columns) is not proved: the core library has no extended gcd. -/
theorem R3_attained_examples :
    roundDown 2 7 = 6 ∧ 2 * 1 + 4 * 1 = roundDown 2 7 ∧
      roundDown (1 / 2) (73 / 10) = 7 ∧ (1 / 2 : Rat) * 2 + (3 / 2) * 4 = roundDown (1 / 2) (73 / 10) := by
  decide +kernel

/-! # R4: infeasibility -/

/-- **R4 (t = 0).** `g > 0`; if `g·⌈rl/g⌉ > g·⌊ru/g⌋` no multiple `g·n` of `g` lies in
`[rl, ru]`; with R1 no integer point satisfies the row. -/
theorem R4_infeasible (g rl ru : Rat) (n : Int) (hg : 0 < g)
    (h : roundDown g ru < roundUp g rl) : ¬ (rl ≤ g * (n : Rat) ∧ g * (n : Rat) ≤ ru) := by
  intro ⟨h1, h2⟩
  have := (R2_lower g rl n hg).mp h1
  have := (R2_upper g ru n hg).mp h2
  grind

/-- **R4 (any t ≥ 0).** If `⌊ru/g + t⌋ < ⌈rl/g − t⌉` for some `t ≥ 0`, no multiple of `g`
lies in `[rl, ru]`: the infeasibility claim is sound with any `t ≥ 0`. -/
theorem R4_infeasible_tolerance (g rl ru t : Rat) (n : Int) (hg : 0 < g) (ht : 0 ≤ t)
    (h : (ru / g + t).floor < (rl / g - t).ceil) :
    ¬ (rl ≤ g * (n : Rat) ∧ g * (n : Rat) ≤ ru) := by
  intro ⟨h1, h2⟩
  have u : (n : Rat) ≤ ru / g + t := by
    have := (le_div_iff' ru n g hg).mpr (by rw [Rat.mul_comm]; exact h2); grind
  have l : rl / g - t ≤ (n : Rat) := by
    have := (div_le_iff' rl n g hg).mpr (by rw [Rat.mul_comm]; exact h1); grind
  have := Rat.le_floor_iff.mpr u
  have := Rat.ceil_le_iff.mpr l
  omega

/-- **R4 (the row's example).** `2x + 4y = 7`, `g = 2`: `⌈3.5⌉ = 4 > 3 = ⌊3.5⌋`, the rounded
bounds `8 > 6` cross, and no integer point satisfies the row. -/
theorem R4_example :
    ((7 : Rat) / 2).ceil = 4 ∧ ((7 : Rat) / 2).floor = 3 ∧ roundUp 2 7 = 8 ∧ roundDown 2 7 = 6 ∧
      ∀ x y : Int, ¬ ((7 : Rat) ≤ 2 * (x : Rat) + 4 * (y : Rat) ∧
        2 * (x : Rat) + 4 * (y : Rat) ≤ 7) := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel, by decide +kernel, ?_⟩
  intro x y
  have e : 2 * (x : Rat) + 4 * (y : Rat) = 2 * ((x + 2 * y : Int) : Rat) := by
    rw [Rat.intCast_add, Rat.intCast_mul]; grind
  rw [e]
  exact R4_infeasible 2 7 7 _ (by decide) (by decide +kernel)

/-! # R5: the tolerance t (the code's 10⁻⁹) -/

/-- **R5 (a).** For `t ≥ 0`: `⌊r⌋ ≤ ⌊r + t⌋` and `⌈r − t⌉ ≤ ⌈r⌉`. -/
theorem R5a_monotone (r t : Rat) (ht : 0 ≤ t) : r.floor ≤ (r + t).floor ∧ (r - t).ceil ≤ r.ceil := by
  constructor
  · apply Rat.le_floor_iff.mpr; have := Rat.floor_le r; grind
  · apply Rat.ceil_le_iff.mpr; have := Rat.le_ceil (x := r); grind

/-- **R5 (a), the row.** `g > 0`, `t ≥ 0`: the code's bounds are never tighter than the exact
rounding, so no multiple of `g` in `[rl, ru]` is lost. -/
theorem R5a_keeps (g rl ru t : Rat) (n : Int) (hg : 0 < g) (ht : 0 ≤ t)
    (h : rl ≤ g * (n : Rat) ∧ g * (n : Rat) ≤ ru) :
    roundUpT g t rl ≤ g * (n : Rat) ∧ g * (n : Rat) ≤ roundDownT g t ru := by
  have u := (R2_upper g ru n hg).mp h.2
  have l := (R2_lower g rl n hg).mp h.1
  have m1 := Rat.intCast_le_intCast.mpr (R5a_monotone (ru / g) t ht).1
  have m2 := Rat.intCast_le_intCast.mpr (R5a_monotone (rl / g) t ht).2
  have p1 := Rat.mul_nonneg (Rat.le_of_lt hg) (show (0 : Rat) ≤ _ - _ by grind : (0:Rat) ≤
    (((ru / g + t).floor : Int) : Rat) - (((ru / g).floor : Int) : Rat))
  have p2 := Rat.mul_nonneg (Rat.le_of_lt hg) (show (0 : Rat) ≤ _ - _ by grind : (0:Rat) ≤
    (((rl / g).ceil : Int) : Rat) - (((rl / g - t).ceil : Int) : Rat))
  unfold roundUpT roundDownT
  unfold roundUp at l; unfold roundDown at u
  constructor <;> grind

/-- **R5 (b), the outward bound.** `g > 0`: `g·⌊ru/g + t⌋ ≤ ru + g·t` (and the mirror
`rl − g·t ≤ g·⌈rl/g − t⌉`). -/
theorem R5b_outward_bound (g rl ru t : Rat) (hg : 0 < g) :
    roundDownT g t ru ≤ ru + g * t ∧ rl - g * t ≤ roundUpT g t rl := by
  unfold roundDownT roundUpT
  have f := Rat.floor_le (ru / g + t)
  have c := Rat.le_ceil (x := rl / g - t)
  have h1 := (le_div_iff' ru ((((ru / g + t).floor : Int) : Rat) - t) g hg).mp (by grind)
  have h2 := (div_le_iff' rl ((((rl / g - t).ceil : Int) : Rat) + t) g hg).mp (by grind)
  constructor <;> grind

/-- **R5 (b), within t below an integer.** `g > 0`, `0 ≤ t < 1`, `k − t ≤ ru/g < k`: the code's
bound is `g·k`, above `ru`. -/
theorem R5b_near_integer (g ru t : Rat) (k : Int) (hg : 0 < g) (ht1 : t < 1)
    (hlo : (k : Rat) - t ≤ ru / g) (hhi : ru / g < (k : Rat)) :
    roundDownT g t ru = g * (k : Rat) ∧ ru < g * (k : Rat) := by
  have e : (ru / g + t).floor = k := by
    have a1 : k ≤ (ru / g + t).floor := Rat.le_floor_iff.mpr (by grind)
    have a2 : (ru / g + t).floor < k + 1 :=
      Rat.floor_lt_iff.mpr (by rw [Rat.intCast_add, Rat.intCast_one]; grind)
    omega
  refine ⟨by unfold roundDownT; rw [e], ?_⟩
  apply Classical.byContradiction; intro hn
  have := (le_div_iff' ru k g hg).mpr (by rw [Rat.mul_comm]; grind)
  grind

/-- **R5 (b), the example.** `g = 10⁶`, `ru = 2999999.9995`, `t = 10⁻⁹`: the code's bound is
`3000000 > ru`, outward by `5·10⁻⁴ ≤ g·t = 10⁻³`; the exact rounding gives `2000000`; the
integer point `x = 3` of the row `10⁶·x ≤ ru` violates the row and satisfies the code's
bound; with the minimum the bound is `ru` itself. -/
theorem R5b_example :
    let g : Rat := 1000000
    let ru : Rat := 29999999995 / 10000
    let t : Rat := 1 / 1000000000
    roundDownT g t ru = 3000000 ∧ roundDownT g t ru - ru = 5 / 10000 ∧
      roundDownT g t ru - ru ≤ g * t ∧ roundDown g ru = 2000000 ∧
      ¬ (g * 3 ≤ ru) ∧ g * 3 ≤ roundDownT g t ru ∧
      (if ru ≤ roundDownT g t ru then ru else roundDownT g t ru) = ru := by
  decide +kernel

/-- The bound a writer that only tightens stores: the minimum of the given and the code's. -/
def tightUpper (g t ru : Rat) : Rat := if ru ≤ roundDownT g t ru then ru else roundDownT g t ru

/-- The mirror for the lower bound: the maximum. -/
def tightLower (g t rl : Rat) : Rat := if roundUpT g t rl ≤ rl then rl else roundUpT g t rl

/-- **R5 (b), with the minimum.** `g > 0`, `t ≥ 0`: the stored bounds never loosen the row,
and no multiple of `g` in `[rl, ru]` is lost (R2's "no integer point is lost"). -/
theorem R5b_min_keeps (g rl ru t : Rat) (n : Int) (hg : 0 < g) (ht : 0 ≤ t) :
    tightUpper g t ru ≤ ru ∧ rl ≤ tightLower g t rl ∧
      ((rl ≤ g * (n : Rat) ∧ g * (n : Rat) ≤ ru) →
        tightLower g t rl ≤ g * (n : Rat) ∧ g * (n : Rat) ≤ tightUpper g t ru) := by
  unfold tightUpper tightLower
  refine ⟨by split <;> grind, by split <;> grind, fun h => ?_⟩
  have := R5a_keeps g rl ru t n hg ht h
  constructor <;> split <;> grind

/-- **R5 (c), a remark.** In exact arithmetic `3/10 ÷ 1/10 = 3` and its floor is 3. -/
theorem R5c_exact_quotient : ((3 : Rat) / 10) / (1 / 10) = 3 ∧ (((3 : Rat) / 10) / (1 / 10)).floor = 3 := by
  decide +kernel

/-! # R6: the scale, the rows' examples -/

/-- `q` is no integer when its denominator is not 1. -/
theorem not_int_of_den (q : Rat) (h : q.den ≠ 1) : ¬ ∃ n : Int, q = (n : Rat) := by
  intro ⟨n, hn⟩
  apply h; rw [hn]; rfl

/-- **R6 (the examples).** `2x + 4y`: `s = 1`, `G = 2`, and `2x + 4y ≤ 7` becomes `≤ 6`.
`0.5x + 1.5y`: `s = 10` gives `5, 15`, `G = 5`, `g = 1/2`, `0.5 = g·1`, `1.5 = g·3`.
`2x + 3y`: `G = 1`. -/
theorem R6_examples :
    gcdList [2, 4] = 2 ∧ roundDown 2 7 = 6 ∧
    (10 : Rat) * (1 / 2) = 5 ∧ (10 : Rat) * (3 / 2) = 15 ∧ gcdList [5, 15] = 5 ∧
      ((5 : Int) : Rat) / 10 = 1 / 2 ∧ (1 / 2 : Rat) = (1 / 2) * 1 ∧ (3 / 2 : Rat) = (1 / 2) * 3 ∧
    gcdList [2, 3] = 1 := by
  decide +kernel

/-- **R6 (`x/3 + y`).** No power of ten up to `10⁶` makes `1/3` integral. -/
theorem R6_third :
    ∀ p ∈ ([1, 10, 100, 1000, 10000, 100000, 1000000] : List Rat),
      ¬ ∃ n : Int, p * (1 / 3) = (n : Rat) := by
  have h : ∀ p ∈ ([1, 10, 100, 1000, 10000, 100000, 1000000] : List Rat),
      (p * (1 / 3)).den ≠ 1 := by decide +kernel
  exact fun p hp => not_int_of_den _ (h p hp)

/-! # R7: where the claims stop -/

/-- **R7 (a), the counterexample.** `2x + (4 + 10⁻¹⁰)·y ≤ 7`: the coefficient is within
`10⁻⁹` of `2·2`, a test "integral to 10⁻⁹" passes with `G = 2` and the row would be rounded to
`≤ 6`; the integer point `x = 3 − 2·10⁹`, `y = 10⁹` has activity `6.1`: it satisfies the row
as given and violates the rounded one. -/
theorem R7a_near_integral_coefficient :
    let b : Rat := 4 + 1 / 10000000000
    let x : Int := 3 - 2 * 1000000000
    let y : Int := 1000000000
    b - 2 * 2 ≤ 1 / 1000000000 ∧ roundDown 2 7 = 6 ∧
      2 * (x : Rat) + b * (y : Rat) = 61 / 10 ∧
      2 * (x : Rat) + b * (y : Rat) ≤ 7 ∧ ¬ (2 * (x : Rat) + b * (y : Rat) ≤ roundDown 2 7) := by
  decide +kernel

/-- One term of R7 (a)'s bound: `|e| ≤ ε`, `|x| ≤ X` give `|e·x| ≤ ε·X`. -/
theorem prod_bound (e x ε X : Rat) (h1 : e ≤ ε) (h2 : -ε ≤ e) (h3 : x ≤ X) (h4 : -X ≤ x) :
    e * x ≤ ε * X ∧ -(ε * X) ≤ e * x := by
  have hε : 0 ≤ ε := by grind
  by_cases hx : 0 ≤ x
  · have := Rat.mul_nonneg (show 0 ≤ ε - e by grind) hx
    have := Rat.mul_nonneg (show 0 ≤ e + ε by grind) hx
    have := Rat.mul_nonneg hε (show 0 ≤ X - x by grind)
    have := Rat.mul_nonneg hε (show 0 ≤ X + x by grind)
    constructor <;> grind
  · have hx : x ≤ 0 := by grind
    have := Rat.mul_nonneg (show 0 ≤ ε - e by grind) (show 0 ≤ -x by grind)
    have := Rat.mul_nonneg (show 0 ≤ e + ε by grind) (show 0 ≤ -x by grind)
    have := Rat.mul_nonneg hε (show 0 ≤ X - x by grind)
    have := Rat.mul_nonneg hε (show 0 ≤ X + x by grind)
    constructor <;> grind

/-- **R7 (a), the bound.** `|a_j − g·k_j| ≤ ε` and `|x_j| ≤ X` on every column: the activity
is within `n·ε·X` of the multiple `g·Σ k_j·x_j` of `g` (`n` the number of columns). -/
theorem R7a_near_multiple (cols : List Nat) (a : Nat → Rat) (k x : Nat → Int) (g ε X : Rat)
    (he : ∀ j ∈ cols, a j - g * (k j : Rat) ≤ ε ∧ -ε ≤ a j - g * (k j : Rat))
    (hx : ∀ j ∈ cols, (x j : Rat) ≤ X ∧ -X ≤ (x j : Rat)) :
    act cols a x - g * ((isum cols (fun j => k j * x j) : Int) : Rat) ≤ (cols.length : Rat) * (ε * X) ∧
      -((cols.length : Rat) * (ε * X)) ≤
        act cols a x - g * ((isum cols (fun j => k j * x j) : Int) : Rat) := by
  have e : act cols a x - g * ((isum cols (fun j => k j * x j) : Int) : Rat) =
      lsum cols (fun j => (a j - g * (k j : Rat)) * (x j : Rat)) := by
    have := lsum_add (fun j => a j * (x j : Rat)) (fun j => -(g * (((k j * x j : Int)) : Rat))) cols
    rw [isum_cast, ← lsum_mul_left]
    unfold act
    have := lsum_mul_left (-1) (fun j => g * (((k j * x j : Int)) : Rat)) cols
    rw [lsum_congr (fun j => (a j - g * (k j : Rat)) * (x j : Rat))
      (fun j => a j * (x j : Rat) + -(g * (((k j * x j : Int)) : Rat))) cols
      (fun j _ => by rw [Rat.intCast_mul]; grind)]
    rw [lsum_congr (fun j => -(g * (((k j * x j : Int)) : Rat)))
      (fun j => (-1) * (g * (((k j * x j : Int)) : Rat))) cols (fun j _ => by grind)] at *
    grind
  rw [e]
  have up := lsum_le _ (fun _ => ε * X) cols (fun j hj =>
    (prod_bound _ _ ε X (he j hj).1 (he j hj).2 (hx j hj).1 (hx j hj).2).1)
  have lo := lsum_le (fun _ => -(ε * X)) _ cols (fun j hj =>
    (prod_bound _ _ ε X (he j hj).1 (he j hj).2 (hx j hj).1 (hx j hj).2).2)
  rw [lsum_const] at up lo
  constructor <;> grind

/-- **R7 (b), a continuous column.** `2x + 4y + z ≤ 7` with `z` continuous: `(1, 1, 1)`
satisfies the row and violates the rounded `≤ 6`. -/
theorem R7b_continuous_column :
    let x : Int := 1
    let y : Int := 1
    let z : Rat := 1
    2 * (x : Rat) + 4 * (y : Rat) + z ≤ 7 ∧ ¬ (2 * (x : Rat) + 4 * (y : Rat) + z ≤ roundDown 2 7) := by
  decide +kernel

/-- **R7 (c), the shift (general).** With a fixed contribution `c` and `g > 0`, an integer
part `g·n`: `g·n + c ≤ ru ↔ g·n + c ≤ g·⌊(ru − c)/g⌋ + c`: R2 applies to the shifted bound
`ru − c`, and the row's bound becomes `g·⌊(ru − c)/g⌋ + c`. -/
theorem R7c_shift (g ru c : Rat) (n : Int) (hg : 0 < g) :
    g * (n : Rat) + c ≤ ru ↔ g * (n : Rat) + c ≤ roundDown g (ru - c) + c := by
  have := R2_upper g (ru - c) n hg
  constructor
  · intro h; have := this.mp (by grind); grind
  · intro h; have := this.mpr (by grind); grind

/-- **R7 (c), the example.** `2x + 4y + w ≤ 7.5` with `w` fixed at `0.5`: the shifted bound is
`7`, rounded `6`, put back `6.5`; rounding the given `7.5` itself gives `6`, which cuts off
`(x, y) = (1, 1)` with `w = 0.5` (activity `6.5`), a point of the row and of the `6.5` row. -/
theorem R7c_example :
    let w : Rat := 1 / 2
    (15 / 2 : Rat) - w = 7 ∧ roundDown 2 7 = 6 ∧ roundDown 2 7 + w = 13 / 2 ∧
      roundDown 2 (15 / 2) = 6 ∧
      2 * 1 + 4 * 1 + w ≤ 15 / 2 ∧ 2 * 1 + 4 * 1 + w ≤ roundDown 2 7 + w ∧
      ¬ (2 * 1 + 4 * 1 + w ≤ roundDown 2 (15 / 2)) := by
  decide +kernel

/-- **R7 (d), a zero row and g ≤ 0.** Every `a_j = 0`: the gcd is `0`; "rounding" with
`g = 0` (where `r/0 = 0` in `Rat`) turns the infeasible zero row `5 ≤ 0 ≤ 7` into `0 ≤ 0 ≤ 0`,
which every point satisfies.  With `g = −2` the upper bound `7` becomes `8`: looser. -/
theorem R7d_zero_and_negative :
    gcdList [0, 0] = 0 ∧ ¬ ((5 : Rat) ≤ 0) ∧ roundUp 0 5 = 0 ∧ roundDown 0 7 = 0 ∧
      roundUp 0 5 ≤ 0 ∧ (0 : Rat) ≤ roundDown 0 7 ∧
      roundDown (-2) 7 = 8 ∧ (7 : Rat) < roundDown (-2) 7 := by
  decide +kernel

end IntegerRows

#print axioms IntegerRows.R1_multiple
#print axioms IntegerRows.gcdList_dvd
#print axioms IntegerRows.dvd_gcdList
#print axioms IntegerRows.R1_gcd
#print axioms IntegerRows.R2_upper
#print axioms IntegerRows.R2_lower
#print axioms IntegerRows.R2_inside
#print axioms IntegerRows.R2_row
#print axioms IntegerRows.R3_multiple_divisor
#print axioms IntegerRows.R3_tighter_upper
#print axioms IntegerRows.R3_tighter_lower
#print axioms IntegerRows.R3_gcd_tightest
#print axioms IntegerRows.R3_attained_examples
#print axioms IntegerRows.R4_infeasible
#print axioms IntegerRows.R4_infeasible_tolerance
#print axioms IntegerRows.R4_example
#print axioms IntegerRows.R5a_monotone
#print axioms IntegerRows.R5a_keeps
#print axioms IntegerRows.R5b_outward_bound
#print axioms IntegerRows.R5b_near_integer
#print axioms IntegerRows.R5b_example
#print axioms IntegerRows.R5b_min_keeps
#print axioms IntegerRows.R5c_exact_quotient
#print axioms IntegerRows.R6_scale
#print axioms IntegerRows.R6_examples
#print axioms IntegerRows.R6_third
#print axioms IntegerRows.R7a_near_integral_coefficient
#print axioms IntegerRows.R7a_near_multiple
#print axioms IntegerRows.R7b_continuous_column
#print axioms IntegerRows.R7c_shift
#print axioms IntegerRows.R7c_example
#print axioms IntegerRows.R7d_zero_and_negative
