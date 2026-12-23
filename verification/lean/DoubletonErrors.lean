/-
  DoubletonErrors.lean — how far an error of the kept column reaches the removed ones, for the
  presolve rule "doubleton equations" (SPECIFICATION-v0.2.md §7.8; repair of item 76 (a), (b),
  (c)).  The rule itself is in DoubletonEquations.lean; this file is about its errors.

  Row i is `a_j·x_j + a_k·x_k = b`; x_j leaves by `x_j = p − q·x_k`, `p = b/a_j`, `q = a_k/a_j`.

  E1  one equation: x_k off by δ puts x_j off by exactly |q|·|δ|.
  E2  the growth: a column that left earlier is `s + t·x_j`; after x_j has left it is
      `(s + t·p) + (−t·q)·x_k`.  If every |t| is at most G_j, the columns that x_k now stands
      for move by at most max(G_k, |q|·G_j) per unit of x_k (`E2_step`, for any number of
      columns, chains and trees alike).  Attained.
  E3  a chain: the ratios multiply (`E3_product`), with an error of its own at every link
      (`E3_local`, attained); with every |q| ≤ 1 nothing grows, whatever the length
      (`E3_no_growth`).  A limit on each ratio alone bounds nothing (`E3_each_ratio_refuted`,
      the chain of the finding: twenty times 10).
  E4  crossed ends: x_k's own bound is beyond the end e that a bound β of x_j gives, by g.
      At e x_k misses by g and x_j by 0, at the own bound x_k by 0 and x_j by |q|·g, between
      them the two misses share g (`E4_between`).  A point with both within their tolerances
      exists iff g ≤ εk + εj/|q| (`E4_iff`).  The midpoint is refuted (`E4_midpoint_refuted`).
  E5  an end of an integer x_k: the whole number w taken for the end e costs x_j |q|·|w − e|.
      The whole numbers at which x_j misses its bound by at most τ are exactly those from
      ⌈e − τ/|q|⌉ on (`E5_whole_iff`, both ends).  A snap in units of x_k is refuted both ways:
      too loose (`E5_snap_too_loose`), too tight (`E5_snap_too_tight`).  In whole data the
      miss is whole (`E5_integral`).
  E6  a row bound known to ±E is x_j known to ±E/|a_j| and an end known to ±E/|a_k| (`E6_row`,
      `E6_end`); a crossing within that is no crossing (`E6_crossing`).
  E7  the two roles: their ratios are q and 1/q, one of them has |ratio| ≤ 1 (`E7_role`).
  E8  the shift of another row's bound: a bound stored off by η moves the row by η, both ways.
  E9  a pair whose three numbers are each known to half a unit: the measured residual is within
      the units exactly where a whole pair lies within them (`E9_whole_pair`).

  Helpers `div_mul_cancel'`, `mul_le_mul_pos`, `abs_le_iff`, `abs_nonneg'`, `abs_mul'`,
  `abs_add_le'` are copied from DoubletonEquations.lean.  Concrete numbers by `decide +kernel`
  (no `native_decide`).  Exact arithmetic only: nothing here is about doubles.  Self-contained;
  core Lean only, no imports.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean DoubletonErrors.lean
-/

namespace DoubletonErrors

/-! # Copied helpers -/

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

/-- `|u| ≤ c`, written with the two inequalities. -/
theorem abs_le_iff {u c : Rat} : u.abs ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs; split <;> grind

theorem abs_nonneg' (u : Rat) : 0 ≤ u.abs := by unfold Rat.abs; split <;> grind

theorem abs_neg' (u : Rat) : (-u).abs = u.abs := by unfold Rat.abs; split <;> split <;> grind

theorem abs_of_nonneg' {u : Rat} (h : 0 ≤ u) : u.abs = u := by unfold Rat.abs; split <;> grind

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

/-- A product of magnitudes grows with either factor. -/
theorem mul_le_mul_of_nonneg {a b c d : Rat} (h1 : a ≤ b) (h2 : c ≤ d) (hc : 0 ≤ c) (hb : 0 ≤ b) :
    a * c ≤ b * d := by
  have := Rat.mul_nonneg (show 0 ≤ b - a by grind) hc
  have := Rat.mul_nonneg hb (show 0 ≤ d - c by grind)
  grind

/-! # E1. One equation -/

/-- **E1.** x_k off by δ puts `x_j = p − q·x_k` off by exactly `|q|·|δ|`. -/
theorem E1_move (p q v w : Rat) : ((p - q * w) - (p - q * v)).abs = q.abs * (w - v).abs := by
  rw [show (p - q * w) - (p - q * v) = -(q * (w - v)) by grind, abs_neg', abs_mul']

/-! # E2. The growth of a kept column -/

/-- Every column of the list, `s + t·x`, moves by at most `G` per unit of x. -/
def Stands (G : Rat) (columns : List (Rat × Rat)) : Prop := ∀ c ∈ columns, c.2.abs ≤ G

/-- What `Stands` says of an error: x off by δ, every column of the list off by at most G·|δ|. -/
theorem E2_error {G : Rat} {columns : List (Rat × Rat)} (h : Stands G columns)
    (c : Rat × Rat) (hc : c ∈ columns) (v w : Rat) :
    ((c.1 + c.2 * w) - (c.1 + c.2 * v)).abs ≤ G * (w - v).abs := by
  rw [show (c.1 + c.2 * w) - (c.1 + c.2 * v) = c.2 * (w - v) by grind, abs_mul']
  have := Rat.mul_nonneg (show 0 ≤ G - c.2.abs by have := h c hc; grind) (abs_nonneg' (w - v))
  grind

/-- A column `s + t·x_j`, once `x_j = p − q·x_k`. -/
def through (p q : Rat) (c : Rat × Rat) : Rat × Rat := (c.1 + c.2 * p, -(c.2 * q))

theorem E2_through (p q xk : Rat) (c : Rat × Rat) :
    c.1 + c.2 * (p - q * xk) = (through p q c).1 + (through p q c).2 * xk := by
  simp only [through]; grind

/-- **E2, one step.** x_j stands for `cj` with growth Gj ≥ 1, x_k for `ck` with growth Gk.
After `x_j = p − q·x_k` the kept column stands for its own columns, for x_j and for the
columns x_j stood for, with growth `max Gk (|q|·Gj)`: any G that is at least both. -/
theorem E2_step (p q Gj Gk G : Rat) (cj ck : List (Rat × Rat)) (h1 : 1 ≤ Gj)
    (hj : Stands Gj cj) (hk : Stands Gk ck) (hG1 : Gk ≤ G) (hG2 : q.abs * Gj ≤ G) :
    Stands G (ck ++ (p, -q) :: cj.map (through p q)) := by
  have hq := abs_nonneg' q
  intro c hc
  rcases List.mem_append.mp hc with hc | hc
  · have := hk c hc; grind
  · rcases List.mem_cons.mp hc with rfl | hc
    · show (-q).abs ≤ G
      rw [abs_neg']
      have := Rat.mul_nonneg hq (show 0 ≤ Gj - 1 by grind)
      grind
    · obtain ⟨d, hd, rfl⟩ := List.mem_map.mp hc
      show (-(d.2 * q)).abs ≤ G
      rw [abs_neg', abs_mul']
      have := Rat.mul_nonneg hq (show 0 ≤ Gj - d.2.abs by have := hj d hd; grind)
      grind

/-- **E2, attained.** A column that moves by exactly Gj per unit of x_j moves by exactly
`|q|·Gj` per unit of x_k. -/
theorem E2_attained (p q : Rat) (c : Rat × Rat) : (through p q c).2.abs = q.abs * c.2.abs := by
  show (-(c.2 * q)).abs = _
  rw [abs_neg', abs_mul']; grind

/-! # E3. A chain -/

/-- One link `x_t = p − q·x_{t+1} + e`: the ratio, the constant, and what the link's own
arithmetic adds. -/
structure Link where
  p : Rat
  q : Rat
  e : Rat

/-- The first column of the chain, exactly, from the last one. -/
def exact : List Link → Rat → Rat
  | [], v => v
  | l :: rest, v => l.p - l.q * exact rest v

/-- The first column as it comes back: every link adds its error. -/
def back : List Link → Rat → Rat
  | [], v => v
  | l :: rest, v => l.p - l.q * back rest v + l.e

/-- `Σ_t |Q_t|·|e_t| + |Q_n|·δ` with `Q_t` the product of the ratios before link t. -/
def bound : List Link → Rat → Rat
  | [], d => d
  | l :: rest, d => l.q.abs * bound rest d + l.e.abs

/-- The product of the magnitudes of the ratios. -/
def product : List Link → Rat
  | [] => 1
  | l :: rest => l.q.abs * product rest

/-- **E3, the ratios multiply.** The last column off by δ puts the first off by exactly the
product of the ratios times |δ|. -/
theorem E3_product (links : List Link) (v w : Rat) :
    (exact links w - exact links v).abs = product links * (w - v).abs := by
  induction links with
  | nil => simp only [exact, product]; grind
  | cons l rest ih =>
    simp only [exact, product]
    rw [E1_move, ih]; grind

/-- **E3, with an error at every link.** -/
theorem E3_local (links : List Link) (v w : Rat) :
    (back links w - exact links v).abs ≤ bound links (w - v).abs := by
  induction links with
  | nil => simp only [back, exact, bound]; exact Rat.le_refl
  | cons l rest ih =>
    simp only [back, exact, bound]
    rw [show l.p - l.q * back rest w + l.e - (l.p - l.q * exact rest v)
      = -(l.q * (back rest w - exact rest v)) + l.e by grind]
    have h1 := abs_add_le' (-(l.q * (back rest w - exact rest v))) l.e
    rw [abs_neg', abs_mul'] at h1
    have := Rat.mul_nonneg (abs_nonneg' l.q) (show 0 ≤ bound rest (w - v).abs
      - (back rest w - exact rest v).abs by grind)
    grind

/-- **E3, attained:** two links, every error of the sign that adds up. -/
theorem E3_local_attained :
    let links : List Link := [⟨1, -10, 1 / 100⟩, ⟨1, -10, 1 / 100⟩]
    back links (1 / 100) - exact links 0 = bound links (1 / 100) := by decide +kernel

theorem product_nonneg (links : List Link) : 0 ≤ product links := by
  induction links with
  | nil => simp only [product]; decide +kernel
  | cons l rest ih => simp only [product]; exact Rat.mul_nonneg (abs_nonneg' _) ih

/-- **E3, no growth.** With every ratio at most 1 in magnitude the first column is off by at
most what the last one is, whatever the length of the chain. -/
theorem E3_no_growth (links : List Link) (h : ∀ l ∈ links, l.q.abs ≤ 1) (v w : Rat) :
    (exact links w - exact links v).abs ≤ (w - v).abs := by
  have hp : product links ≤ 1 := by
    induction links with
    | nil => simp only [product]; decide +kernel
    | cons l rest ih =>
      simp only [product]
      have h1 := h l List.mem_cons_self
      have h2 := ih (fun m hm => h m (List.mem_cons_of_mem _ hm))
      have h3 := product_nonneg rest
      have := Rat.mul_nonneg (show 0 ≤ 1 - l.q.abs by grind) h3
      grind
  rw [E3_product]
  have := Rat.mul_nonneg (show 0 ≤ 1 - product links by grind) (abs_nonneg' (w - v))
  grind

/-- **E3, "each ratio within a limit" refuted.** Twenty links `x_t = −1 + 10·x_{t+1}` (the
chain of the finding), every ratio 10: the last column off by 2⁻⁵⁷ (half a unit in the last
place of a double near 1/9 is 2⁻⁵⁷) puts the first off by more than 690, and its box is [0, 100]. -/
theorem E3_each_ratio_refuted :
    let links : List Link := List.replicate 20 ⟨-1, -10, 0⟩
    (∀ l ∈ links, l.q.abs ≤ 10 ^ 8) ∧
      690 < exact links (1 / 9 + 1 / 2 ^ 57) - exact links (1 / 9) := by
  refine ⟨?_, by decide +kernel⟩
  intro l hl
  rw [List.eq_of_mem_replicate hl]
  decide +kernel

/-! # E4. Crossed ends -/

/-- **E4, between the two ends.** x_k has its own bound l, x_j = β gives the end `e`
(`β = p − q·e`), and `e ≤ v ≤ l`: what x_k misses its bound by at v and what x_j misses β by,
over |q|, are together the crossing `l − e`. -/
theorem E4_between (p q l e v : Rat) (hq : q ≠ 0) (h1 : e ≤ v) (h2 : v ≤ l) :
    (l - v).abs + ((p - q * v) - (p - q * e)).abs / q.abs = l - e := by
  rw [E1_move, abs_of_nonneg' (show 0 ≤ l - v by grind), abs_of_nonneg' (show 0 ≤ v - e by grind)]
  have h0 : q.abs ≠ 0 := by unfold Rat.abs; split <;> grind
  have := div_mul_cancel' (q.abs * (v - e)) q.abs h0
  have h3 : (q.abs * (v - e) / q.abs - (v - e)) * q.abs = 0 := by grind
  have h4 : q.abs * (v - e) / q.abs = v - e := by
    rcases Rat.mul_eq_zero.mp h3 with h | h
    · grind
    · exact absurd h h0
  grind

/-- **E4, the criterion.** A value v at which x_k is below its lower bound l by at most εk and
beyond the end e by at most `τ` (x_j then misses its bound by at most `|q|·τ`) exists iff
`l − e ≤ εk + τ`. -/
theorem E4_iff (l e εk τ : Rat) : (∃ v, l - εk ≤ v ∧ v ≤ e + τ) ↔ l - e ≤ εk + τ := by
  constructor
  · rintro ⟨v, h1, h2⟩; grind
  · intro h; exact ⟨l - εk, Rat.le_refl, by grind⟩

/-- **E4, what a verdict may read:** at the end e the kept column misses its own bound by g and
x_j holds its bound; at the own bound x_j misses by `|q|·g` and x_k holds. A column that x_k
stood for already, `s + t·x_k`, moves with it by `|t|·g`. -/
theorem E4_ends (p q s t l e : Rat) :
    ((p - q * e) - (p - q * e)).abs = 0 ∧
    ((p - q * l) - (p - q * e)).abs = q.abs * (l - e).abs ∧
    ((s + t * e) - (s + t * l)).abs = t.abs * (l - e).abs := by
  refine ⟨?_, E1_move p q e l, ?_⟩
  · rw [show (p - q * e) - (p - q * e) = 0 by grind]; decide +kernel
  · rw [show (s + t * e) - (s + t * l) = -(t * (l - e)) by grind, abs_neg', abs_mul']

/-- **E4, the midpoint refuted.** `x + 10⁶·y = 999999.95`, x in [0, 1], y in [1, 2]: x ≥ 0
gives y ≤ 0.99999995, crossed by 5·10⁻⁸ (within 10⁻⁷). At the midpoint x is below 0 by 0.025;
at the end x is 0 and y misses its bound by 5·10⁻⁸. -/
theorem E4_midpoint_refuted :
    let e : Rat := (99999995 / 100) / 10 ^ 6
    let middle : Rat := (1 + e) / 2
    1 - e = 5 / 10 ^ 8 ∧ (99999995 / 100 : Rat) - 10 ^ 6 * middle = -(25 / 1000) ∧
      (99999995 / 100 : Rat) - 10 ^ 6 * e = 0 := by decide +kernel

/-! # E5. Whole ends -/

theorem abs_pos' {q : Rat} (h : q ≠ 0) : 0 < q.abs := by unfold Rat.abs; split <;> grind

/-- **E5.** x_k whole, its lower end e given by the bound β of x_j (`β = p − q·e`), τ what x_j
may miss β by. Among the whole numbers below e those at which x_j misses β by at most τ are
exactly the ones that are at least `e − τ/|q|`. -/
theorem E5_whole_iff (p q e τ : Rat) (w : Int) (hq : q ≠ 0) (hw : (w : Rat) ≤ e) :
    ((p - q * (w : Rat)) - (p - q * e)).abs ≤ τ ↔ e - τ / q.abs ≤ (w : Rat) := by
  have h0 := abs_pos' hq
  have h1 := div_mul_cancel' τ q.abs (by grind)
  have h2 : ((w : Rat) - e).abs = e - (w : Rat) := by
    rw [show (w : Rat) - e = -(e - (w : Rat)) by grind, abs_neg',
      abs_of_nonneg' (show 0 ≤ e - (w : Rat) by grind)]
  rw [E1_move, h2, ← mul_le_mul_pos (e - τ / q.abs) (w : Rat) q.abs h0]
  constructor <;> intro h <;> grind

/-- **E5, the upper end:** the same with `w ≥ e`. -/
theorem E5_whole_iff_upper (p q e τ : Rat) (w : Int) (hq : q ≠ 0) (hw : e ≤ (w : Rat)) :
    ((p - q * (w : Rat)) - (p - q * e)).abs ≤ τ ↔ (w : Rat) ≤ e + τ / q.abs := by
  have h0 := abs_pos' hq
  have h1 := div_mul_cancel' τ q.abs (by grind)
  rw [E1_move, abs_of_nonneg' (show 0 ≤ (w : Rat) - e by grind),
    ← mul_le_mul_pos (w : Rat) (e + τ / q.abs) q.abs h0]
  constructor <;> intro h <;> grind

/-- **E5, a snap in units of x_k is too loose.** `x + 10⁸·y = 4·10⁸ + 1/4`, x ≤ 10⁸: the end of
y is 3 + 25·10⁻¹⁰, within 3·10⁻⁹ of 3, and at y = 3 x is above its bound by 1/4. -/
theorem E5_snap_too_loose :
    let b : Rat := 4 * 10 ^ 8 + 1 / 4
    let e : Rat := (b - 10 ^ 8) / 10 ^ 8
    e - 3 = 25 / 10 ^ 10 ∧ e - 3 ≤ 3 / 10 ^ 9 ∧ b - 10 ^ 8 * 3 - 10 ^ 8 = 1 / 4 := by decide +kernel

/-- **E5, and too tight.** `x + y/100 = b` with the end of y above the whole number 5 by 10⁻⁶,
200 times the snap 5·10⁻⁹: at y = 5 x misses its bound by 10⁻⁸ alone. -/
theorem E5_snap_too_tight :
    let e : Rat := 5 + 1 / 10 ^ 6
    5 / 10 ^ 9 < e - 5 ∧ ((0 - 1 / 100 * 5) - (0 - 1 / 100 * e) : Rat) = 1 / 10 ^ 8 := by
  decide +kernel

/-- **E5, whole data:** with p, q, the bound β and w whole the miss is whole: 0, or at least
1. No tolerance below 1 lets a point through that the exact rounding would not. -/
theorem E5_integral (p q β w : Int) (τ : Rat) (hτ : τ < 1)
    (h : ((p : Rat) - (q : Rat) * (w : Rat)) - (β : Rat) ≤ τ) : p - q * w ≤ β := by
  apply Classical.byContradiction
  intro hn
  have h1 : β + 1 ≤ p - q * w := by omega
  have h2 := Rat.intCast_le_intCast.mpr h1
  rw [Rat.intCast_add, Rat.intCast_sub, Rat.intCast_mul, show ((1 : Int) : Rat) = 1 from rfl] at h2
  grind

/-! # E6. A row bound known to ±E -/

/-- **E6, the removed column.** b and b' within E: at the same x_k the two values of x_j are
within `E/|a_j|`. -/
theorem E6_row (aj ak b b' xk E : Rat) (hj : aj ≠ 0) (h : (b - b').abs ≤ E) :
    ((b - ak * xk) / aj - (b' - ak * xk) / aj).abs ≤ E / aj.abs := by
  have h0 := abs_pos' hj
  have h1 := div_mul_cancel' (b - ak * xk) aj hj
  have h2 := div_mul_cancel' (b' - ak * xk) aj hj
  have h3 := div_mul_cancel' E aj.abs (by grind)
  rw [← mul_le_mul_pos _ _ aj.abs h0, h3, ← abs_mul',
    show ((b - ak * xk) / aj - (b' - ak * xk) / aj) * aj = b - b' by grind]
  exact h

/-- **E6, the end.** The ends that one bound β of x_j gives under b and b' are within
`E/|a_k|`. -/
theorem E6_end (aj ak b b' β E : Rat) (hk : ak ≠ 0) (h : (b - b').abs ≤ E) :
    ((b - aj * β) / ak - (b' - aj * β) / ak).abs ≤ E / ak.abs :=
  E6_row ak aj b b' β E hk h

/-- **E6, a crossing.** The computed end e is within ρ of the exact one, which is not beyond
x_k's own bound l (`l ≤ e'`): the computed crossing `l − e` is at most ρ. So a crossing above
ρ is one of the exact numbers too. -/
theorem E6_crossing (l e e' ρ : Rat) (h : (e - e').abs ≤ ρ) (hl : l ≤ e') : l - e ≤ ρ := by
  have := abs_le_iff.mp h; grind

/-! # E7. The two roles -/

/-- **E7.** The ratios of the two roles are q and 1/q, and one of them is at most 1. -/
theorem E7_role (aj ak : Rat) (hj : aj ≠ 0) (hk : ak ≠ 0) :
    (ak / aj) * (aj / ak) = 1 ∧ ((ak / aj).abs ≤ 1 ∨ (aj / ak).abs ≤ 1) := by
  have h1 := div_mul_cancel' ak aj hj
  have h2 := div_mul_cancel' aj ak hk
  have e : (ak / aj) * (aj / ak) = 1 := by
    have h3 : ((ak / aj) * (aj / ak) - 1) * ak = 0 := by grind
    rcases Rat.mul_eq_zero.mp h3 with h | h
    · grind
    · exact absurd h hk
  refine ⟨e, ?_⟩
  apply Classical.byContradiction
  intro hn
  have a := abs_mul' (ak / aj) (aj / ak)
  rw [e, show (1 : Rat).abs = 1 by decide +kernel] at a
  have h4 : 1 < (ak / aj).abs := by grind
  have h5 : 1 < (aj / ak).abs := by grind
  have := Rat.mul_pos (show 0 < (ak / aj).abs - 1 by grind) (show 0 < (aj / ak).abs by grind)
  grind

/-! # E8. The shift of a row bound -/

/-- **E8.** The row `activity ≤ u` shifted by s is `activity − s ≤ u − s`. Stored as û with
`|û − (u − s)| ≤ η`: a point of either row misses the other by at most η, and at û = u − s + η
one that holds the stored row misses by η exactly. -/
theorem E8_shift (activity u s stored η : Rat) (h : (stored - (u - s)).abs ≤ η) :
    (activity ≤ u → activity - s ≤ stored + η) ∧ (activity - s ≤ stored → activity ≤ u + η) := by
  have := abs_le_iff.mp h
  constructor <;> intro h <;> grind

/-- **E8, attained.** -/
theorem E8_attained (u s η : Rat) : ((u - s) + η) + s - u = η := by grind

/-! # E9. A whole pair within the units of its data -/

/-- **E9.** a_j and a_k are each known to within `uj` and `uk`. The residual `|Q·a_j − a_k|` is at most
`|Q|·uj + uk` exactly where numbers within the units of the two have the whole ratio Q. (The
second numbers can be the constant's, b and P.) -/
theorem E9_whole_pair (aj ak uj uk : Rat) (Q : Int) (hj : 0 ≤ uj) (hk : 0 ≤ uk) :
    ((Q : Rat) * aj - ak).abs ≤ (Q : Rat).abs * uj + uk ↔
      ∃ aj' ak' : Rat, (aj' - aj).abs ≤ uj ∧ (ak' - ak).abs ≤ uk ∧ ak' = (Q : Rat) * aj' := by
  constructor
  · intro h
    -- Move a_j by what of the residual is more than uk, over Q, and a_k by the rest.
    have hQ := abs_nonneg' (Q : Rat)
    by_cases hz : ((Q : Rat) * aj - ak).abs ≤ uk
    · refine ⟨aj, (Q : Rat) * aj, ?_, hz, rfl⟩
      rw [show aj - aj = 0 by grind]; exact hj
    · have hQ0 : (Q : Rat) ≠ 0 := by
        intro e
        rw [e] at h hz
        rw [show (0 : Rat).abs = 0 by decide +kernel] at h
        grind
      have hQp := abs_pos' hQ0
      -- r is the residual; it is moved to ±uk.
      by_cases hs : 0 ≤ (Q : Rat) * aj - ak
      · have hr := abs_of_nonneg' hs
        refine ⟨aj - ((Q : Rat) * aj - ak - uk) / (Q : Rat), ak + uk, ?_, ?_, ?_⟩
        · have hd := div_mul_cancel' ((Q : Rat) * aj - ak - uk) (Q : Rat) hQ0
          rw [show aj - ((Q : Rat) * aj - ak - uk) / (Q : Rat) - aj
            = -(((Q : Rat) * aj - ak - uk) / (Q : Rat)) by grind, abs_neg',
            ← mul_le_mul_pos _ _ (Q : Rat).abs hQp, ← abs_mul', hd,
            abs_of_nonneg' (show 0 ≤ (Q : Rat) * aj - ak - uk by grind)]
          grind
        · rw [show ak + uk - ak = uk by grind, abs_of_nonneg' hk]; exact Rat.le_refl
        · have hd := div_mul_cancel' ((Q : Rat) * aj - ak - uk) (Q : Rat) hQ0
          grind
      · have hr : ((Q : Rat) * aj - ak).abs = -((Q : Rat) * aj - ak) := by
          rw [← abs_neg', abs_of_nonneg' (by grind)]
        refine ⟨aj - ((Q : Rat) * aj - ak + uk) / (Q : Rat), ak - uk, ?_, ?_, ?_⟩
        · have hd := div_mul_cancel' ((Q : Rat) * aj - ak + uk) (Q : Rat) hQ0
          rw [show aj - ((Q : Rat) * aj - ak + uk) / (Q : Rat) - aj
            = -(((Q : Rat) * aj - ak + uk) / (Q : Rat)) by grind, abs_neg',
            ← mul_le_mul_pos _ _ (Q : Rat).abs hQp, ← abs_mul', hd,
            ← abs_neg', abs_of_nonneg' (show 0 ≤ -((Q : Rat) * aj - ak + uk) by grind)]
          grind
        · rw [show ak - uk - ak = -uk by grind, abs_neg', abs_of_nonneg' hk]; exact Rat.le_refl
        · have hd := div_mul_cancel' ((Q : Rat) * aj - ak + uk) (Q : Rat) hQ0
          grind
  · rintro ⟨aj', ak', h1, h2, h3⟩
    rw [show (Q : Rat) * aj - ak = -((Q : Rat) * (aj' - aj)) + (ak' - ak) by grind]
    have h4 := abs_add_le' (-((Q : Rat) * (aj' - aj))) (ak' - ak)
    rw [abs_neg', abs_mul'] at h4
    have := Rat.mul_nonneg (abs_nonneg' (Q : Rat)) (show 0 ≤ uj - (aj' - aj).abs by grind)
    grind

/-- **E9, tenths:** 0.3 and 3·0.1 as doubles are 2⁻⁵⁵ apart, within the half units of the two
(2⁻⁵⁵ for 0.3, three times 2⁻⁵⁷ for 0.1), and the pair is the whole one 0.1, 0.3. -/
theorem E9_tenths :
    let tenth : Rat := 3602879701896397 / 2 ^ 55
    let three : Rat := 5404319552844595 / 2 ^ 54
    (3 * tenth - three).abs = 1 / 2 ^ 55 ∧ (3 * tenth - three).abs ≤ 3 * (1 / 2 ^ 57) + 1 / 2 ^ 55 := by
  decide +kernel

end DoubletonErrors

open DoubletonErrors
#print axioms E1_move
#print axioms E2_error
#print axioms E2_through
#print axioms E2_step
#print axioms E2_attained
#print axioms E3_product
#print axioms E3_local
#print axioms E3_local_attained
#print axioms E3_no_growth
#print axioms E3_each_ratio_refuted
#print axioms E4_between
#print axioms E4_iff
#print axioms E4_ends
#print axioms E4_midpoint_refuted
#print axioms E5_whole_iff
#print axioms E5_whole_iff_upper
#print axioms E5_snap_too_loose
#print axioms E5_snap_too_tight
#print axioms E5_integral
#print axioms E6_row
#print axioms E6_end
#print axioms E6_crossing
#print axioms E7_role
#print axioms E8_shift
#print axioms E8_attained
#print axioms E9_whole_pair
#print axioms E9_tenths
