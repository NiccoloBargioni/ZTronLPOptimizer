/-
  MIRAggregation.lean — exact-arithmetic claims behind the aggregation of rows for the MIR cuts
  (SPECIFICATION-v0.2.md §6.10, "Aggregation", rows CUT-21.1 to CUT-21.6).

  The setting.  A base inequality `Σ_j a_j·x_j ≤ b`; a row's side `Σ_j r_j·x_j ≤ ρ`.  The
  aggregation picks a continuous column c with `a_c ≠ 0` held by a row with `r_c ≠ 0` on the side
  where `r_c` has the sign opposite to `a_c`, the multiplier `λ = −a_c / r_c > 0`, and forms
  `Σ_j (a_j + λ·r_j)·x_j ≤ b + λ·ρ`, in which the column c has the coefficient 0.
  In doubles the multiplier is rounded, so the column c keeps a residue `δ = a_c + λ·r_c`, and
  each coefficient `c_j = a_j + λ·r_j` is stored as `ĉ_j` (written `ch` here).  The stored base
  drops the column c and stores the `ĉ_j`; both are paid for on the right-hand side from the
  bounds `l_j ≤ x_j ≤ u_j` of the columns.  (`λ` is a keyword in Lean; it is written `lam`.)

  Sections: A (the aggregate, exact), S (the base as it is stored), E (the lot-sizing example:
  a cut that one row cannot give).

  Self-contained; core Lean only (no Mathlib); everything over `Rat` (and `Int` where
  integrality is meant).  `lsum` and its lemmas and the division helpers are copied from
  MIRRounding.lean.  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRAggregation.lean
-/

namespace MIRAggregation

/-! # Copied from MIRRounding.lean -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-- A sum of pointwise sums is the sum of the sums. -/
theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

/-- Pointwise equal summands give equal sums. -/
theorem lsum_congr {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x = g x) → lsum xs f = lsum xs g
  | [], _ => rfl
  | x :: xs, h => by
    simp only [lsum]
    rw [h x (List.mem_cons_self ..), lsum_congr f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))]

/-- `Σ f = Σ g + Σ h` when `f = g + h` at every element. -/
theorem lsum_split {α : Type} (f g h : α → Rat) (xs : List α)
    (hf : ∀ x ∈ xs, f x = g x + h x) : lsum xs f = lsum xs g + lsum xs h := by
  rw [lsum_congr f (fun x => g x + h x) xs hf, lsum_add]

/-- Pointwise smaller summands give a smaller sum. -/
theorem lsum_le {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x ≤ g x) → lsum xs f ≤ lsum xs g
  | [], _ => by simp only [lsum]; grind
  | x :: xs, h => by
    simp only [lsum]
    have hx := h x (List.mem_cons_self ..)
    have r := lsum_le f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

/-- A sum times a constant. -/
theorem lsum_mul_right {α : Type} (f : α → Rat) (c : Rat) :
    ∀ (xs : List α), lsum xs f * c = lsum xs (fun x => f x * c)
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [← lsum_mul_right f c xs]; grind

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

/-- `a·(−b/a) = −b` for `a ≠ 0`. -/
theorem mul_neg_div (a b : Rat) (ha : a ≠ 0) : a * (-b / a) = -b := by
  rw [Rat.div_def]; have := Rat.mul_inv_cancel a ha; grind

/-! # Helpers -/

/-- A square of a number that is not 0 is above 0. -/
theorem sq_pos' (r : Rat) (hr : r ≠ 0) : 0 < r * r := by
  rcases (show r < 0 ∨ 0 < r by grind) with h | h
  · have := Rat.mul_pos (show 0 < -r by grind) (show 0 < -r by grind)
    grind
  · exact Rat.mul_pos h h

/-- The aggregate's left side, term by term: `Σ (a + λ·r)·x = Σ a·x + (Σ r·x)·λ`. -/
theorem agg_sum (T : List (Rat × Rat × Rat)) (lam : Rat) :
    lsum T (fun p => (p.1 + lam * p.2.1) * p.2.2) =
      lsum T (fun p => p.1 * p.2.2) + lsum T (fun p => p.2.1 * p.2.2) * lam := by
  rw [lsum_mul_right]
  exact lsum_split _ _ _ T (fun p _ => by grind)

/-- For `0 < d < M`: `0 < d/M < 1` and `d/M·M = d`. -/
theorem ratio_bounds (d M : Rat) (hd : 0 < d) (hdM : d < M) :
    0 < d / M ∧ d / M < 1 ∧ d / M * M = d := by
  have hM : 0 < M := by grind
  have e := div_mul_cancel' d M (by grind)
  refine ⟨?_, ?_, e⟩
  · apply Classical.byContradiction
    intro hn
    have := Rat.mul_nonneg (show 0 ≤ -(d / M) by grind) (show 0 ≤ M by grind)
    grind
  · apply Classical.byContradiction
    intro hn
    have := Rat.mul_nonneg (show 0 ≤ d / M - 1 by grind) (show 0 ≤ M by grind)
    grind

/-! # A: the aggregate, exact (CUT-21.3, CUT-21.4) -/

/-- **A1.** A combination with a multiplier that is at least 0 holds:
`A ≤ b`, `R ≤ ρ`, `0 ≤ λ` give `A + λ·R ≤ b + λ·ρ`. -/
theorem A1_combine (A b R ρ lam : Rat) (hA : A ≤ b) (hR : R ≤ ρ) (hlam : 0 ≤ lam) :
    A + lam * R ≤ b + lam * ρ := by
  have := Rat.mul_nonneg hlam (show 0 ≤ ρ - R by grind)
  grind

/-- **A2.** The multiplier cancels the column: `a + (−a/r)·r = 0` for `r ≠ 0`. -/
theorem A2_cancels (a r : Rat) (hr : r ≠ 0) : a + (-a / r) * r = 0 := by
  have := div_mul_cancel' (-a) r hr
  grind

/-- **A3.** The multiplier `−a/r` is above 0 exactly where `a` and `r` have opposite signs
(`a·r < 0`), for `r ≠ 0`, `a ≠ 0`.  (`a ≠ 0` is not used: for `a = 0` both sides are false.) -/
theorem A3_positive_iff (a r : Rat) (hr : r ≠ 0) (_ha : a ≠ 0) : 0 < -a / r ↔ a * r < 0 := by
  have e := div_mul_cancel' (-a) r hr
  have hrr := sq_pos' r hr
  have e2 : -a / r * (r * r) = -(a * r) := by rw [← Rat.mul_assoc, e]; grind
  constructor
  · intro hq
    have := Rat.mul_pos hq hrr
    grind
  · intro h
    apply Classical.byContradiction
    intro hn
    have := Rat.mul_nonneg (show 0 ≤ -(-a / r) by grind) (show 0 ≤ r * r by grind)
    grind

/-- **A4.** An equality always qualifies, by one of its two sides (the side `r` or the side
`−r`) and not by both: for `a ≠ 0`, `r ≠ 0`, exactly one of `−a/r`, `−a/(−r)` is above 0. -/
theorem A4_one_side (a r : Rat) (ha : a ≠ 0) (hr : r ≠ 0) :
    (0 < -a / r ∨ 0 < -a / (-r)) ∧ ¬ (0 < -a / r ∧ 0 < -a / (-r)) := by
  have hs : a * r < 0 ∨ 0 < a * r := by
    rcases (show a < 0 ∨ 0 < a by grind) with h1 | h1 <;>
      rcases (show r < 0 ∨ 0 < r by grind) with h2 | h2
    · have := Rat.mul_pos (show 0 < -a by grind) (show 0 < -r by grind); grind
    · have := Rat.mul_pos (show 0 < -a by grind) h2; grind
    · have := Rat.mul_pos h1 (show 0 < -r by grind); grind
    · have := Rat.mul_pos h1 h2; grind
  rw [A3_positive_iff a r hr ha, A3_positive_iff a (-r) (by grind) ha]
  grind

/-- **A5.** The slack of the aggregate, term by term, for triples `(a, r, x)`:
`(b + λ·ρ) − Σ (a + λ·r)·x = (b − Σ a·x) + λ·(ρ − Σ r·x)`. -/
theorem A5_slack (T : List (Rat × Rat × Rat)) (b ρ lam : Rat) :
    (b + lam * ρ) - lsum T (fun p => (p.1 + lam * p.2.1) * p.2.2) =
      (b - lsum T (fun p => p.1 * p.2.2)) + lam * (ρ - lsum T (fun p => p.2.1 * p.2.2)) := by
  rw [agg_sum]
  grind

/-- **A6.** Tight parts give a tight aggregate; and (for `0 ≤ λ`) slacks at most `e1`, `e2`
give an aggregate slack at most `e1 + λ·e2`. -/
theorem A6_tight (T : List (Rat × Rat × Rat)) (b ρ lam e1 e2 : Rat) :
    (b - lsum T (fun p => p.1 * p.2.2) = 0 → ρ - lsum T (fun p => p.2.1 * p.2.2) = 0 →
      (b + lam * ρ) - lsum T (fun p => (p.1 + lam * p.2.1) * p.2.2) = 0) ∧
    (0 ≤ lam → b - lsum T (fun p => p.1 * p.2.2) ≤ e1 →
      ρ - lsum T (fun p => p.2.1 * p.2.2) ≤ e2 →
      (b + lam * ρ) - lsum T (fun p => (p.1 + lam * p.2.1) * p.2.2) ≤ e1 + lam * e2) := by
  rw [A5_slack]
  refine ⟨fun h1 h2 => ?_, fun hlam h1 h2 => ?_⟩
  · rw [h1, h2]; grind
  · have := Rat.mul_nonneg hlam (show 0 ≤ e2 - (ρ - lsum T (fun p => p.2.1 * p.2.2)) by grind)
    grind

/-- **A7.** The aggregate over lists holds where its parts do: `0 ≤ λ`, `Σ a·x ≤ b`,
`Σ r·x ≤ ρ` give `Σ (a + λ·r)·x ≤ b + λ·ρ`. -/
theorem A7_aggregate_holds (T : List (Rat × Rat × Rat)) (b ρ lam : Rat) (hlam : 0 ≤ lam)
    (hA : lsum T (fun p => p.1 * p.2.2) ≤ b) (hR : lsum T (fun p => p.2.1 * p.2.2) ≤ ρ) :
    lsum T (fun p => (p.1 + lam * p.2.1) * p.2.2) ≤ b + lam * ρ := by
  rw [agg_sum]
  have := A1_combine _ _ _ _ lam hA hR hlam
  grind

/-! # S: the base as it is stored (CUT-21.4) -/

/-- **S1.** A coefficient rounded downward (`ĉ ≤ c`) on a column with a lower bound `l ≤ x`:
with the price `(c − ĉ)·(−l) ≤ k`, `ĉ·x ≤ c·x + k`. -/
theorem S1_round_down (c ch l x k : Rat) (hc : ch ≤ c) (hx : l ≤ x) (hk : (c - ch) * (-l) ≤ k) :
    ch * x ≤ c * x + k := by
  have := Rat.mul_nonneg (show 0 ≤ c - ch by grind) (show 0 ≤ x - l by grind)
  grind

/-- **S2.** A coefficient rounded upward (`c ≤ ĉ`) on a column with an upper bound `x ≤ u`:
with the price `(ĉ − c)·u ≤ k`, `ĉ·x ≤ c·x + k`. -/
theorem S2_round_up (c ch u x k : Rat) (hc : c ≤ ch) (hx : x ≤ u) (hk : (ch - c) * u ≤ k) :
    ch * x ≤ c * x + k := by
  have := Rat.mul_nonneg (show 0 ≤ ch - c by grind) (show 0 ≤ u - x by grind)
  grind

/-- **S3 (a).** The price as computed from an interval `[D, U]` that holds the exact
coefficient, of width at most `g`, with `m ≥ 0`, `m ≥ −l`: `(c − D)·(−l) ≤ g·m`. -/
theorem S3a_price_lower (c D U g m l : Rat) (hD : D ≤ c) (hU : c ≤ U) (hg : U - D ≤ g)
    (hm : 0 ≤ m) (hl : -l ≤ m) : (c - D) * (-l) ≤ g * m := by
  have := Rat.mul_nonneg (show 0 ≤ c - D by grind) (show 0 ≤ m - (-l) by grind)
  have := Rat.mul_nonneg (show 0 ≤ g - (c - D) by grind) hm
  grind

/-- **S3 (b).** The same with an upper bound `u ≤ m`: `(U − c)·u ≤ g·m`. -/
theorem S3b_price_upper (c D U g m u : Rat) (hD : D ≤ c) (hU : c ≤ U) (hg : U - D ≤ g)
    (hm : 0 ≤ m) (hu : u ≤ m) : (U - c) * u ≤ g * m := by
  have := Rat.mul_nonneg (show 0 ≤ U - c by grind) (show 0 ≤ m - u by grind)
  have := Rat.mul_nonneg (show 0 ≤ g - (U - c) by grind) hm
  grind

/-- **S4 (a).** The residue `δ ≥ 0` dropped on a column with a lower bound: with
`δ·(−l) ≤ k`, `0 ≤ δ·x + k`. -/
theorem S4a_residue_lower (δ l x k : Rat) (hδ : 0 ≤ δ) (hx : l ≤ x) (hk : δ * (-l) ≤ k) :
    0 ≤ δ * x + k := by
  have := Rat.mul_nonneg hδ (show 0 ≤ x - l by grind)
  grind

/-- **S4 (b).** The residue `δ ≤ 0` dropped on a column with an upper bound: with
`(−δ)·u ≤ k`, `0 ≤ δ·x + k`. -/
theorem S4b_residue_upper (δ u x k : Rat) (hδ : δ ≤ 0) (hx : x ≤ u) (hk : (-δ) * u ≤ k) :
    0 ≤ δ * x + k := by
  have := Rat.mul_nonneg (show 0 ≤ -δ by grind) (show 0 ≤ u - x by grind)
  grind

/-- **S4 (c).** As computed from an interval `[D, U]` that holds `δ`, the sign known:
`0 ≤ D`, `0 ≤ m`, `−l ≤ m`, `l ≤ x` give `0 ≤ δ·x + U·m`; and `U ≤ 0`, `0 ≤ m`, `u ≤ m`,
`x ≤ u` give `0 ≤ δ·x + (−D)·m`. -/
theorem S4c_residue_interval (δ D U m l u x : Rat) :
    (D ≤ δ → δ ≤ U → 0 ≤ D → 0 ≤ m → -l ≤ m → l ≤ x → 0 ≤ δ * x + U * m) ∧
    (D ≤ δ → δ ≤ U → U ≤ 0 → 0 ≤ m → u ≤ m → x ≤ u → 0 ≤ δ * x + (-D) * m) := by
  refine ⟨fun h1 h2 h3 h4 h5 h6 => ?_, fun h1 h2 h3 h4 h5 h6 => ?_⟩
  · have := Rat.mul_nonneg (show 0 ≤ δ by grind) (show 0 ≤ x + m by grind)
    have := Rat.mul_nonneg (show 0 ≤ U - δ by grind) h4
    grind
  · have := Rat.mul_nonneg (show 0 ≤ -δ by grind) (show 0 ≤ m - x by grind)
    have := Rat.mul_nonneg (show 0 ≤ δ - D by grind) h4
    grind

/-- **S4 (d).** The sign not known, both bounds: `D ≤ δ ≤ U`, `−D ≤ e`, `U ≤ e`, `l ≤ x ≤ u`,
`−l ≤ m`, `u ≤ m` give `0 ≤ δ·x + e·m`.  Proved as worded, without `0 ≤ e` and `0 ≤ m`:
both follow from the hypotheses (`2e ≥ U − D ≥ 0`, `2m ≥ u − l ≥ 0`); the proof uses
`(e + δ)·(m + x) ≥ 0` and `(e − δ)·(m − x) ≥ 0`, whose sum is `2·(e·m + δ·x)`. -/
theorem S4d_residue_both (δ D U e l u x m : Rat) (h1 : D ≤ δ) (h2 : δ ≤ U) (h3 : -D ≤ e)
    (h4 : U ≤ e) (h5 : l ≤ x) (h6 : x ≤ u) (h7 : -l ≤ m) (h8 : u ≤ m) :
    0 ≤ δ * x + e * m := by
  have := Rat.mul_nonneg (show 0 ≤ e + δ by grind) (show 0 ≤ m + x by grind)
  have := Rat.mul_nonneg (show 0 ≤ e - δ by grind) (show 0 ≤ m - x by grind)
  grind

/-- **S5 (a).** `0 < a`, `r < 0`, `λ ≤ a/(−r)` give the residue `0 ≤ a + λ·r`. -/
theorem S5a_residue_sign (a r lam : Rat) (_ha : 0 < a) (hr : r < 0) (h : lam ≤ a / (-r)) :
    0 ≤ a + lam * r := by
  have := (le_div_iff' a lam (-r) (by grind)).mp h
  grind

/-- **S5 (b).** `a < 0`, `0 < r`, `(−a)/r ≤ λ` give `0 ≤ a + λ·r`. -/
theorem S5b_residue_sign (a r lam : Rat) (_ha : a < 0) (hr : 0 < r) (h : (-a) / r ≤ lam) :
    0 ≤ a + lam * r := by
  have := (div_le_iff' (-a) lam r hr).mp h
  grind

/-- **S5 (c).** `0 < a`, `r < 0`, `a/(−r) ≤ λ` give `a + λ·r ≤ 0`. -/
theorem S5c_residue_sign (a r lam : Rat) (_ha : 0 < a) (hr : r < 0) (h : a / (-r) ≤ lam) :
    a + lam * r ≤ 0 := by
  have := (div_le_iff' a lam (-r) (by grind)).mp h
  grind

/-- **S5 (d).** `a < 0`, `0 < r`, `λ ≤ (−a)/r` give `a + λ·r ≤ 0`. -/
theorem S5d_residue_sign (a r lam : Rat) (_ha : a < 0) (hr : 0 < r) (h : lam ≤ (-a) / r) :
    a + lam * r ≤ 0 := by
  have := (le_div_iff' (-a) lam r hr).mp h
  grind

/-- A term of the stored base: the exact coefficient `c`, the stored one `ch` (`ĉ`), the
value `x`, the price `k`. -/
structure STerm where
  c : Rat
  ch : Rat
  x : Rat
  k : Rat

/-- **S6.** The stored base is implied (the main claim).  Terms `(c, ĉ, x, k)` with
`ĉ·x ≤ c·x + k` each; the residue `0 ≤ δ·xc + kc`; the exact aggregate
`Σ c·x + δ·xc ≤ B`; `B + Σ k + kc ≤ B̂`.  Then `Σ ĉ·x ≤ B̂`. -/
theorem S6_stored_base_implied (T : List STerm) (δ xc kc B Bh : Rat)
    (hT : ∀ p ∈ T, p.ch * p.x ≤ p.c * p.x + p.k) (hres : 0 ≤ δ * xc + kc)
    (hB : lsum T (fun p => p.c * p.x) + δ * xc ≤ B)
    (hBh : B + lsum T (fun p => p.k) + kc ≤ Bh) :
    lsum T (fun p => p.ch * p.x) ≤ Bh := by
  have h1 := lsum_le (fun p : STerm => p.ch * p.x) (fun p => p.c * p.x + p.k) T hT
  rw [lsum_add] at h1
  grind

/-- A term of the whole step: the base's coefficient `a`, the side's `r`, the stored
coefficient `ch` (`ĉ`), the value `x`, the price `k`. -/
structure WTerm where
  a : Rat
  r : Rat
  ch : Rat
  x : Rat
  k : Rat

/-- **S7.** The whole step from the two parts.  Terms `(a, r, ĉ, x, k)` with
`ĉ·x ≤ (a + λ·r)·x + k` each; `0 ≤ λ`; the base `Σ a·x + ac·xc ≤ b`; the side
`Σ r·x + rc·xc ≤ ρ`; the residue `0 ≤ (ac + λ·rc)·xc + kc`; `b + λ·ρ + Σ k + kc ≤ B̂`.
Then `Σ ĉ·x ≤ B̂`. -/
theorem S7_whole_step (T : List WTerm) (lam ac rc xc kc b ρ Bh : Rat)
    (hT : ∀ p ∈ T, p.ch * p.x ≤ (p.a + lam * p.r) * p.x + p.k) (hlam : 0 ≤ lam)
    (hb : lsum T (fun p => p.a * p.x) + ac * xc ≤ b)
    (hρ : lsum T (fun p => p.r * p.x) + rc * xc ≤ ρ)
    (hres : 0 ≤ (ac + lam * rc) * xc + kc)
    (hBh : b + lam * ρ + lsum T (fun p => p.k) + kc ≤ Bh) :
    lsum T (fun p => p.ch * p.x) ≤ Bh := by
  have h1 := lsum_le (fun p : WTerm => p.ch * p.x)
    (fun p => (p.a + lam * p.r) * p.x + p.k) T hT
  rw [lsum_add] at h1
  have h2 := lsum_split (fun p : WTerm => (p.a + lam * p.r) * p.x) (fun p => p.a * p.x)
    (fun p => p.r * p.x * lam) T (fun p _ => by grind)
  rw [← lsum_mul_right] at h2
  have := Rat.mul_nonneg hlam
    (show 0 ≤ ρ - rc * xc - lsum T (fun p => p.r * p.x) by grind)
  grind

/-- **S8 (a).** A residue that is not 0 on a column without bounds cannot be dropped for any
price: for every `K` some `x` has `δ·x + K < 0` (`x = −(K + 1)/δ`). -/
theorem S8a_free_residue (δ : Rat) (hδ : δ ≠ 0) : ∀ K : Rat, ∃ x : Rat, δ * x + K < 0 := by
  intro K
  refine ⟨-(K + 1) / δ, ?_⟩
  have := mul_neg_div δ (K + 1) hδ
  grind

/-- **S8 (b).** A coefficient stored above the exact one on a column without an upper bound
has no price: for every lower bound `l` and price `k` some `x ≥ l` has `ĉ·x > c·x + k`. -/
theorem S8b_no_upper_bound (c ch : Rat) (h : c < ch) :
    ∀ l k : Rat, ∃ x : Rat, l ≤ x ∧ ¬ (ch * x ≤ c * x + k) := by
  intro l k
  have hd : 0 < ch - c := by grind
  by_cases hl : k < (ch - c) * l
  · exact ⟨l, by grind, by grind⟩
  · have e := div_mul_cancel' (k + 1) (ch - c) (by grind)
    refine ⟨(k + 1) / (ch - c), ?_, by grind⟩
    exact (mul_le_mul_pos l ((k + 1) / (ch - c)) (ch - c) hd).mp (by grind)

/-- **S8 (c).** A coefficient stored below the exact one on a column without a lower bound
has no price: for every upper bound `u` and price `k` some `x ≤ u` has `ĉ·x > c·x + k`. -/
theorem S8c_no_lower_bound (c ch : Rat) (h : ch < c) :
    ∀ u k : Rat, ∃ x : Rat, x ≤ u ∧ ¬ (ch * x ≤ c * x + k) := by
  intro u k
  have hd : 0 < c - ch := by grind
  by_cases hu : k < (c - ch) * (-u)
  · exact ⟨u, by grind, by grind⟩
  · have e := div_mul_cancel' (-(k + 1)) (c - ch) (by grind)
    refine ⟨-(k + 1) / (c - ch), ?_, by grind⟩
    exact (mul_le_mul_pos (-(k + 1) / (c - ch)) u (c - ch) hd).mp (by grind)

/-- **S9.** To nearest is not enough: a coefficient stored one part in a thousand above the
exact one, without a price, cuts off a point: `c = 1`, `ĉ = 1 + 1/1000`, `x = 1`, `B = 1`. -/
theorem S9_nearest_cuts_off :
    ∃ c ch x B : Rat, c < ch ∧ 0 ≤ x ∧ c * x ≤ B ∧ ¬ (ch * x ≤ B) :=
  ⟨1, 1 + 1 / 1000, 1, 1, by decide +kernel⟩

/-! # E: the lot-sizing example (CUT-21.5): a cut that one row cannot give -/

/-- **E1.** The aggregate of `x − M·y ≤ 0` and the balance's side `−s0 − x + s1 ≤ −d` with the
multiplier 1 (by A1): `−M·y − s0 + s1 ≤ −d`; the column x has the coefficient
`1 + 1·(−1) = 0`. -/
theorem E1_aggregate (x y s0 s1 d M : Rat) :
    (x - M * y ≤ 0 → -s0 - x + s1 ≤ -d → -M * y - s0 + s1 ≤ -d) ∧ (1 : Rat) + 1 * (-1) = 0 := by
  refine ⟨fun h1 h2 => ?_, by decide +kernel⟩
  have := A1_combine (x - M * y) 0 (-s0 - x + s1) (-d) 1 h1 h2 (by decide +kernel)
  grind

/-- **E2.** The cut, directly: `y` an integer at least 0, `0 ≤ s0`, `0 ≤ s1`, `0 < d`,
`−M·y − s0 + s1 ≤ −d`, `d ≤ M` give `d ≤ s0 + d·y`.  (`d ≤ M` is not used.) -/
theorem E2_lot_sizing_cut (y : Int) (s0 s1 d M : Rat) (hy : 0 ≤ y) (_hs0 : 0 ≤ s0)
    (hs1 : 0 ≤ s1) (hd : 0 < d) (h : -M * (y : Rat) - s0 + s1 ≤ -d) (_hdM : d ≤ M) :
    d ≤ s0 + d * (y : Rat) := by
  rcases (show y = 0 ∨ 1 ≤ y by omega) with e | e
  · subst e
    rw [Rat.intCast_zero] at h ⊢
    grind
  · have c := Rat.intCast_le_intCast.mpr e
    rw [Rat.intCast_one] at c
    have := Rat.mul_nonneg (show 0 ≤ d by grind) (show 0 ≤ (y : Rat) - 1 by grind)
    grind

/-- **E3.** The numbers of the rounding with the divisor `δ = M`, for `0 < d < M`:
`(−d)/M = −1 + (1 − d/M)` with the fraction `1 − d/M` in `[0, 1)`, and
`1/(M·(1 − (1 − d/M))) = 1/d`.  So the formula of §6.10 step 3 gives `−ȳ − s0/d ≤ −1` for the
shifted `ȳ = y`: that is E2's cut `d ≤ s0 + d·y` divided by `d` (see `E3_cut_is_E2_divided`). -/
theorem E3_rounding_numbers (d M : Rat) (hd : 0 < d) (hdM : d < M) :
    (-d) / M = -1 + (1 - d / M) ∧ 0 ≤ 1 - d / M ∧ 1 - d / M < 1 ∧
    1 / (M * (1 - (1 - d / M))) = 1 / d := by
  have ⟨p0, p1, e⟩ := ratio_bounds d M hd hdM
  refine ⟨?_, by grind, by grind, ?_⟩
  · rw [Rat.div_def, Rat.div_def]; grind
  · have : M * (1 - (1 - d / M)) = d := by grind
    rw [this]

/-- **E3 (addition, not in the brief).** The cut of step 3 is E2's cut divided by `d > 0`:
`−y − s0/d ≤ −1 ↔ d ≤ s0 + d·y`. -/
theorem E3_cut_is_E2_divided (y s0 d : Rat) (hd : 0 < d) :
    -y - s0 / d ≤ -1 ↔ d ≤ s0 + d * y := by
  have e := div_mul_cancel' s0 d (by grind)
  rw [← mul_le_mul_pos (-y - s0 / d) (-1) d hd]
  grind

/-- **E4.** At the point of the relaxation `y = d/M`, `x = d`, `s0 = s1 = 0` (for
`0 < d < M`): the first row holds with equality, the balance holds, the bounds hold, and the
cut is violated, by `d − d·(d/M) = d·(1 − d/M) > 0`. -/
theorem E4_violated (d M : Rat) (hd : 0 < d) (hdM : d < M) :
    d - M * (d / M) = 0 ∧ (0 : Rat) + d - 0 = d ∧ 0 ≤ d / M ∧ (0 : Rat) ≤ d ∧
    (0 : Rat) + d * (d / M) < d ∧ d - (0 + d * (d / M)) = d * (1 - d / M) ∧
    0 < d * (1 - d / M) := by
  have ⟨p0, p1, e⟩ := ratio_bounds d M hd hdM
  have pos := Rat.mul_pos hd (show 0 < 1 - d / M by grind)
  refine ⟨by grind, by grind, by grind, by grind, by grind, by grind, pos⟩

/-- **E5 (a).** The first row alone does not give the cut: `y = 0`, `x = s0 = s1 = 0` meets
`x − M·y ≤ 0`, the bounds and the integrality, and violates `d ≤ s0 + d·y`. -/
theorem E5a_first_row_alone (d M : Rat) (hd : 0 < d) (_hdM : d < M) :
    ∃ (y : Int) (x s0 s1 : Rat), 0 ≤ y ∧ 0 ≤ x ∧ 0 ≤ s0 ∧ 0 ≤ s1 ∧
      x - M * (y : Rat) ≤ 0 ∧ ¬ (d ≤ s0 + d * (y : Rat)) := by
  refine ⟨0, 0, 0, 0, by decide, by decide +kernel, by decide +kernel, by decide +kernel, ?_, ?_⟩
  · rw [Rat.intCast_zero]; grind
  · rw [Rat.intCast_zero]; grind

/-- **E5 (b).** The balance alone does not give the cut: `y = 0`, `x = d`, `s0 = s1 = 0` meets
`s0 + x − s1 = d`, the bounds and the integrality, and violates `d ≤ s0 + d·y`. -/
theorem E5b_balance_alone (d M : Rat) (hd : 0 < d) (_hdM : d < M) :
    ∃ (y : Int) (x s0 s1 : Rat), 0 ≤ y ∧ 0 ≤ x ∧ 0 ≤ s0 ∧ 0 ≤ s1 ∧
      s0 + x - s1 = d ∧ ¬ (d ≤ s0 + d * (y : Rat)) := by
  refine ⟨0, d, 0, 0, by decide, by grind, by decide +kernel, by decide +kernel, by grind, ?_⟩
  rw [Rat.intCast_zero]; grind

/-- **E6.** Two periods, two aggregations: integers `y1, y2 ≥ 0`, stocks and productions at
least 0, demands above 0, `x1 ≤ M·y1`, `x2 ≤ M·y2`, the balances `s0 + x1 − s1 = d1`,
`s1 + x2 − s2 = d2`, `d1 + d2 ≤ M` give the (l, S) inequality
`d1 + d2 ≤ s0 + (d1 + d2)·y1 + d2·y2`.  Proved as worded; `d1 + d2 ≤ M`, `0 ≤ s0`, `0 ≤ x1`
and `0 ≤ x2` are not used, and of the demands only `0 ≤ d2` and `0 ≤ d1 + d2`. -/
theorem E6_two_periods (y1 y2 : Int) (s0 s1 s2 x1 x2 d1 d2 M : Rat) (hy1 : 0 ≤ y1)
    (hy2 : 0 ≤ y2) (_hs0 : 0 ≤ s0) (hs1 : 0 ≤ s1) (hs2 : 0 ≤ s2) (_hx1 : 0 ≤ x1) (_hx2 : 0 ≤ x2)
    (hd1 : 0 < d1) (hd2 : 0 < d2) (hv1 : x1 ≤ M * (y1 : Rat)) (hv2 : x2 ≤ M * (y2 : Rat))
    (hb1 : s0 + x1 - s1 = d1) (hb2 : s1 + x2 - s2 = d2) (_hM : d1 + d2 ≤ M) :
    d1 + d2 ≤ s0 + (d1 + d2) * (y1 : Rat) + d2 * (y2 : Rat) := by
  have hy2' := Rat.intCast_le_intCast.mpr hy2
  rw [Rat.intCast_zero] at hy2'
  have hm2 := Rat.mul_nonneg (show 0 ≤ d2 by grind) hy2'
  rcases (show y1 = 0 ∨ 1 ≤ y1 by omega) with e1 | e1
  · subst e1
    rw [Rat.intCast_zero] at hv1 ⊢
    rcases (show y2 = 0 ∨ 1 ≤ y2 by omega) with e2 | e2
    · subst e2
      rw [Rat.intCast_zero] at hv2 ⊢
      grind
    · have c := Rat.intCast_le_intCast.mpr e2
      rw [Rat.intCast_one] at c
      have := Rat.mul_nonneg (show 0 ≤ d2 by grind) (show 0 ≤ (y2 : Rat) - 1 by grind)
      grind
  · have c := Rat.intCast_le_intCast.mpr e1
    rw [Rat.intCast_one] at c
    have := Rat.mul_nonneg (show 0 ≤ d1 + d2 by grind) (show 0 ≤ (y1 : Rat) - 1 by grind)
    grind

end MIRAggregation

#print axioms MIRAggregation.lsum_add
#print axioms MIRAggregation.lsum_congr
#print axioms MIRAggregation.lsum_split
#print axioms MIRAggregation.lsum_le
#print axioms MIRAggregation.lsum_mul_right
#print axioms MIRAggregation.div_mul_cancel'
#print axioms MIRAggregation.mul_le_mul_pos
#print axioms MIRAggregation.div_le_iff'
#print axioms MIRAggregation.le_div_iff'
#print axioms MIRAggregation.mul_neg_div
#print axioms MIRAggregation.sq_pos'
#print axioms MIRAggregation.agg_sum
#print axioms MIRAggregation.ratio_bounds
#print axioms MIRAggregation.A1_combine
#print axioms MIRAggregation.A2_cancels
#print axioms MIRAggregation.A3_positive_iff
#print axioms MIRAggregation.A4_one_side
#print axioms MIRAggregation.A5_slack
#print axioms MIRAggregation.A6_tight
#print axioms MIRAggregation.A7_aggregate_holds
#print axioms MIRAggregation.S1_round_down
#print axioms MIRAggregation.S2_round_up
#print axioms MIRAggregation.S3a_price_lower
#print axioms MIRAggregation.S3b_price_upper
#print axioms MIRAggregation.S4a_residue_lower
#print axioms MIRAggregation.S4b_residue_upper
#print axioms MIRAggregation.S4c_residue_interval
#print axioms MIRAggregation.S4d_residue_both
#print axioms MIRAggregation.S5a_residue_sign
#print axioms MIRAggregation.S5b_residue_sign
#print axioms MIRAggregation.S5c_residue_sign
#print axioms MIRAggregation.S5d_residue_sign
#print axioms MIRAggregation.S6_stored_base_implied
#print axioms MIRAggregation.S7_whole_step
#print axioms MIRAggregation.S8a_free_residue
#print axioms MIRAggregation.S8b_no_upper_bound
#print axioms MIRAggregation.S8c_no_lower_bound
#print axioms MIRAggregation.S9_nearest_cuts_off
#print axioms MIRAggregation.E1_aggregate
#print axioms MIRAggregation.E2_lot_sizing_cut
#print axioms MIRAggregation.E3_rounding_numbers
#print axioms MIRAggregation.E3_cut_is_E2_divided
#print axioms MIRAggregation.E4_violated
#print axioms MIRAggregation.E5a_first_row_alone
#print axioms MIRAggregation.E5b_balance_alone
#print axioms MIRAggregation.E6_two_periods
