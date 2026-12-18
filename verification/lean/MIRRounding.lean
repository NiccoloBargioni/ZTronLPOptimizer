/-
  MIRRounding.lean — exact-arithmetic claims behind the rounding formula, the divisor and the
  complementation of the MIR cuts (SPECIFICATION-v0.2.md §6.10 steps 2 to 5, rows CUT-20.1 to
  CUT-20.6).

  The setting.  Group CUT-19 turned one side of a problem row into
  `Σ_j a_j·x̄_j + Σ_k c_k·t_k ≤ b` with every `x̄_j` an integer at least 0 and every `t_k` a
  rational at least 0.  CUT-20:
  1. relaxation: terms with `c_k ≥ 0` are dropped, the others form `s = Σ (−c_k)·t_k ≥ 0`,
     giving `Σ a_j·x̄_j − s ≤ b`;
  2. rounding for a divisor `δ > 0`: with `β = b/δ`, `f = β − ⌊β⌋`, `ā_j = a_j/δ`,
     `f_j = ā_j − ⌊ā_j⌋`, the cut `Σ (⌊ā_j⌋ + max(0, f_j − f)/(1 − f))·x̄_j − s/(δ·(1 − f)) ≤ ⌊β⌋`;
  3. in doubles each number is rounded to the side that keeps the inequality implied;
  4. complementation the other way: `x̄` with range `R` replaced by `x̄′ = R − x̄`;
  5. back: `x̄ = x − L` or `U − x`, `t = x − l`, `u − x` or `B·y − x` are put back.
  Floors are not computed: an integer part and a fraction are given with their defining
  properties (`β = k + f`, `k : Int`, `0 ≤ f < 1`).  `G n g f` is the cut's coefficient of an
  integer term whose scaled coefficient is `n + g` (`n : Int`, `0 ≤ g < 1`).

  Sections: R (the relaxation), M (the rounding, exact), D (the divisor, and every number
  rounded to its safe side), K (complementing the other way), U (back to the structural
  columns), T (points admitted with a tolerance).

  Self-contained; core Lean only (no Mathlib); everything over `Rat` (and `Int` where
  integrality is meant).  `lsum` and its lemmas are copied from MIRSubstitution.lean /
  KnapsackRow.lean.  Concrete numbers are checked by `decide +kernel` (no `native_decide`).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean MIRRounding.lean
-/

namespace MIRRounding

/-! # Copied from MIRSubstitution.lean / KnapsackRow.lean -/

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

/-! # Helpers -/

/-- The sum of zeros. -/
theorem lsum_zero {α : Type} : ∀ (xs : List α), lsum xs (fun _ => 0) = 0
  | [] => rfl
  | _ :: xs => by simp only [lsum]; rw [lsum_zero xs]; grind

/-- Summands at least 0 give a sum at least 0. -/
theorem lsum_nonneg {α : Type} (f : α → Rat) (xs : List α) (h : ∀ x ∈ xs, 0 ≤ f x) :
    0 ≤ lsum xs f := by
  have := lsum_le (fun _ => 0) f xs h
  rw [lsum_zero] at this
  exact this

/-- A sum times a constant. -/
theorem lsum_mul_right {α : Type} (f : α → Rat) (c : Rat) :
    ∀ (xs : List α), lsum xs f * c = lsum xs (fun x => f x * c)
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [← lsum_mul_right f c xs]; grind

/-- The sum of negated summands. -/
theorem lsum_neg {α : Type} (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => -(f x)) = -(lsum xs f)
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_neg f xs]; grind

/-- A sum over a mapped list. -/
theorem lsum_map {α β : Type} (h : α → β) (f : β → Rat) :
    ∀ (xs : List α), lsum (xs.map h) f = lsum xs (fun x => f (h x))
  | [] => rfl
  | x :: xs => by simp only [List.map, lsum]; rw [lsum_map h f xs]

/-- `isum xs f = Σ_{x ∈ xs} f x` over `Int`. -/
def isum {α : Type} : List α → (α → Int) → Int
  | [], _ => 0
  | x :: xs, f => f x + isum xs f

/-- The cast of an integer sum is the sum of the casts. -/
theorem isum_cast {α : Type} (f : α → Int) :
    ∀ (xs : List α), ((isum xs f : Int) : Rat) = lsum xs (fun x => (f x : Rat))
  | [] => by simp only [isum, lsum]; rfl
  | x :: xs => by simp only [isum, lsum]; rw [Rat.intCast_add, isum_cast f xs]

/-- An integer at least 0 is at least 0 as a rational. -/
theorem cast_nonneg (x : Int) (h : 0 ≤ x) : (0 : Rat) ≤ (x : Rat) := by
  have := Rat.intCast_le_intCast.mpr h
  rw [Rat.intCast_zero] at this
  exact this

/-- An `if` whose condition holds. -/
theorem ite_of_pos {α : Type} {p : Prop} [Decidable p] (h : p) (a b : α) :
    (if p then a else b) = a := by simp only [h, ite_true]

/-- An `if` whose condition fails. -/
theorem ite_of_neg {α : Type} {p : Prop} [Decidable p] (h : ¬ p) (a b : α) :
    (if p then a else b) = b := by simp only [h, ite_false]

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

/-- `0 ≤ a/p` for `0 ≤ a`, `p > 0`. -/
theorem div_nonneg' (a p : Rat) (ha : 0 ≤ a) (hp : 0 < p) : 0 ≤ a / p := by
  rw [le_div_iff' a 0 p hp]; grind

/-- `a·(−b/a) = −b` for `a ≠ 0` (copied from MIRSubstitution.lean). -/
theorem mul_neg_div (a b : Rat) (ha : a ≠ 0) : a * (-b / a) = -b := by
  rw [Rat.div_def]; have := Rat.mul_inv_cancel a ha; grind

/-! # R: the relaxation (CUT-20.1) -/

/-- **R1.** A term `c·t` with `c ≥ 0`, `t ≥ 0` can be dropped. -/
theorem R1_drop (c t I rest b : Rat) (hc : 0 ≤ c) (ht : 0 ≤ t) (h : I + c * t + rest ≤ b) :
    I + rest ≤ b := by
  have := Rat.mul_nonneg hc ht
  grind

/-- **R2.** Over lists of pairs `(c, t)`: `P` the terms with `c ≥ 0`, `N` those with `c < 0`,
every `t ≥ 0`.  Dropping `P` keeps the row implied, and `s = Σ_N (−c)·t` is at least 0. -/
theorem R2_relax (P N : List (Rat × Rat)) (I b : Rat)
    (hP : ∀ p ∈ P, 0 ≤ p.1 ∧ 0 ≤ p.2) (hN : ∀ p ∈ N, p.1 < 0 ∧ 0 ≤ p.2) :
    (I + lsum P (fun p => p.1 * p.2) + lsum N (fun p => p.1 * p.2) ≤ b →
      I - lsum N (fun p => (-p.1) * p.2) ≤ b) ∧
    0 ≤ lsum N (fun p => (-p.1) * p.2) := by
  have h0 : 0 ≤ lsum P (fun p => p.1 * p.2) :=
    lsum_nonneg _ P (fun p hp => Rat.mul_nonneg (hP p hp).1 (hP p hp).2)
  have hn : lsum N (fun p => (-p.1) * p.2) = -(lsum N (fun p => p.1 * p.2)) := by
    rw [← lsum_neg]
    exact lsum_congr _ _ N (fun p _ => by grind)
  have h1 : 0 ≤ lsum N (fun p => (-p.1) * p.2) :=
    lsum_nonneg _ N (fun p hp => Rat.mul_nonneg (by have := (hN p hp).1; grind) (hN p hp).2)
  exact ⟨fun h => by grind, h1⟩

/-- **R3.** The row's example. -/
theorem R3_example (x t1 t2 : Rat) (ht1 : 0 ≤ t1) (h : 2 * x + 3 * t1 - 4 * t2 ≤ 5) :
    2 * x - 4 * t2 ≤ 5 := by
  grind

/-- **R4.** Not conversely: `x = 0`, `t1 = 2`, `t2 = 0`. -/
theorem R4_not_conversely :
    ∃ x t1 t2 : Rat, 0 ≤ t1 ∧ 0 ≤ t2 ∧ 2 * x - 4 * t2 ≤ 5 ∧ ¬ (2 * x + 3 * t1 - 4 * t2 ≤ 5) :=
  ⟨0, 2, 0, by decide +kernel⟩

/-! # M: the rounding, exact (CUT-20.2) -/

/-- The cut's coefficient of an integer term whose scaled coefficient is `n + g`. -/
def G (n : Int) (g f : Rat) : Rat := (n : Rat) + (if g ≤ f then 0 else (g - f) / (1 - f))

/-- **M1.** The basic inequality. -/
theorem M1_basic (z k : Int) (w f : Rat) (hw : 0 ≤ w) (hf0 : 0 ≤ f) (hf1 : f < 1)
    (h : (z : Rat) - w ≤ k + f) : (z : Rat) - w / (1 - f) ≤ k := by
  have hp : (0 : Rat) < 1 - f := by grind
  have hq0 := div_nonneg' w (1 - f) hw hp
  rcases (show z ≤ k ∨ k + 1 ≤ z by omega) with hz | hz
  · have := Rat.intCast_le_intCast.mpr hz
    grind
  · have h1 : ((k + 1 : Int) : Rat) ≤ (z : Rat) := Rat.intCast_le_intCast.mpr hz
    rw [Rat.intCast_add, Rat.intCast_one] at h1
    have key : ((z : Rat) - k) * (1 - f) ≤ w := by
      have := Rat.mul_nonneg (show 0 ≤ (z : Rat) - k - 1 by grind) hf0
      grind
    have := (le_div_iff' w ((z : Rat) - k) (1 - f) hp).mpr key
    grind

/-- **M2 (a).** -/
theorem M2a_ge_floor (n : Int) (g f : Rat) (_hg0 : 0 ≤ g) (_hg1 : g < 1) (_hf0 : 0 ≤ f)
    (hf1 : f < 1) : (n : Rat) ≤ G n g f := by
  by_cases hg : g ≤ f
  · rw [G, ite_of_pos hg]; grind
  · rw [G, ite_of_neg hg]
    have := div_nonneg' (g - f) (1 - f) (by grind) (by grind)
    grind

/-- **M2 (b).** -/
theorem M2b_le_scaled (n : Int) (g f : Rat) (hg0 : 0 ≤ g) (hg1 : g < 1) (hf0 : 0 ≤ f)
    (hf1 : f < 1) : G n g f ≤ n + g := by
  by_cases hg : g ≤ f
  · rw [G, ite_of_pos hg]; grind
  · rw [G, ite_of_neg hg]
    have : (g - f) / (1 - f) ≤ g := by
      rw [div_le_iff' _ _ _ (by grind)]
      have := Rat.mul_nonneg (show 0 ≤ 1 - g by grind) hf0
      grind
    grind

/-- **M2 (c).** -/
theorem M2c_small_fraction (n : Int) (g f : Rat) (hg : g ≤ f) : G n g f = n := by
  rw [G, ite_of_pos hg]; grind

/-- **M2 (d).** -/
theorem M2d_large_fraction (n : Int) (g f : Rat) (hf1 : f < 1) (hg : f < g) :
    G n g f = ((n : Rat) + 1) - (1 - g) / (1 - f) := by
  rw [G, ite_of_neg (by grind), Rat.div_def, Rat.div_def]
  have := Rat.mul_inv_cancel (1 - f) (by grind)
  grind

/-- The integer part of a term in the proof of M3: `n·x` or `(n + 1)·x`. -/
def zPart (f : Rat) (p : Int × Rat × Int) : Int :=
  if p.2.1 ≤ f then p.1 * p.2.2 else (p.1 + 1) * p.2.2

/-- The part moved to the slack in the proof of M3: `0` or `(1 − g)·x`. -/
def wPart (f : Rat) (p : Int × Rat × Int) : Rat :=
  if p.2.1 ≤ f then 0 else (1 - p.2.1) * (p.2.2 : Rat)

/-- **M3.** The cut, for terms `(n, g, x)`. -/
theorem M3_cut (T : List (Int × Rat × Int)) (s f : Rat) (k : Int)
    (hT : ∀ p ∈ T, 0 ≤ p.2.1 ∧ p.2.1 < 1 ∧ 0 ≤ p.2.2) (hs : 0 ≤ s) (hf0 : 0 ≤ f) (hf1 : f < 1)
    (h : lsum T (fun p => ((p.1 : Rat) + p.2.1) * (p.2.2 : Rat)) - s ≤ k + f) :
    lsum T (fun p => G p.1 p.2.1 f * (p.2.2 : Rat)) - s / (1 - f) ≤ k := by
  have hz := isum_cast (zPart f) T
  have hw0 : 0 ≤ lsum T (wPart f) := lsum_nonneg _ T (fun p hp => by
    have hp' := hT p hp
    have hx := cast_nonneg _ hp'.2.2
    unfold wPart
    split
    · grind
    · exact Rat.mul_nonneg (by grind) hx)
  -- each term: integer part minus slack part is at most `(n + g)·x`
  have hsplit := lsum_split (fun p => ((zPart f p : Int) : Rat))
    (fun p => ((zPart f p : Int) : Rat) - wPart f p) (wPart f) T (fun p _ => by grind)
  have hle := lsum_le (fun p => ((zPart f p : Int) : Rat) - wPart f p)
    (fun p => ((p.1 : Rat) + p.2.1) * (p.2.2 : Rat)) T (fun p hp => by
      have hp' := hT p hp
      have hx := cast_nonneg _ hp'.2.2
      simp only [zPart, wPart]
      split
      · rw [Rat.intCast_mul]
        have := Rat.mul_nonneg hp'.1 hx
        grind
      · rw [Rat.intCast_mul, Rat.intCast_add, Rat.intCast_one]
        grind)
  have m1 := M1_basic (isum T (zPart f)) k (s + lsum T (wPart f)) f (by grind) hf0 hf1
    (by grind)
  -- the cut's left side is `z − (s + Σ w)/(1 − f)`
  have hinv := lsum_mul_right (wPart f) (1 - f)⁻¹ T
  have hG := lsum_split (fun p => ((zPart f p : Int) : Rat))
    (fun p => G p.1 p.2.1 f * (p.2.2 : Rat)) (fun p => wPart f p * (1 - f)⁻¹) T (fun p _ => by
      simp only [zPart, wPart]
      by_cases hg : p.2.1 ≤ f
      · rw [ite_of_pos hg, ite_of_pos hg, M2c_small_fraction _ _ _ hg, Rat.intCast_mul]
        grind
      · rw [ite_of_neg hg, ite_of_neg hg, M2d_large_fraction _ _ _ hf1 (by grind), Rat.intCast_mul,
          Rat.intCast_add, Rat.intCast_one, Rat.div_def]
        grind)
  rw [Rat.div_def] at m1 ⊢
  grind

/-- **M4.** The row's worked example: the numbers, and the cut from the row (by M3 with
`T = [(1, 9/10, x1), (2, 1/4, x2)]`, `k = 3`, `f = 3/4`). -/
theorem M4_example :
    G 1 (9 / 10) (3 / 4) = 8 / 5 ∧ G 2 (1 / 4) (3 / 4) = 2 ∧ (1 : Rat) / (1 - 3 / 4) = 4 ∧
    ∀ (x1 x2 : Int) (s : Rat), 0 ≤ x1 → 0 ≤ x2 → 0 ≤ s →
      19 / 10 * (x1 : Rat) + 9 / 4 * (x2 : Rat) - s ≤ 15 / 4 →
      8 / 5 * (x1 : Rat) + 2 * (x2 : Rat) - 4 * s ≤ 3 := by
  have g1 : G 1 (9 / 10) (3 / 4) = 8 / 5 := by decide +kernel
  have g2 : G 2 (1 / 4) (3 / 4) = 2 := by decide +kernel
  refine ⟨g1, g2, by decide +kernel, fun x1 x2 s h1 h2 hs h => ?_⟩
  have c1 : ((1 : Int) : Rat) = 1 := by decide +kernel
  have c2 : ((2 : Int) : Rat) = 2 := by decide +kernel
  have c3 : ((3 : Int) : Rat) = 3 := by decide +kernel
  have i4 : (1 - 3 / 4 : Rat)⁻¹ = 4 := by decide +kernel
  have m3 := M3_cut [(1, 9 / 10, x1), (2, 1 / 4, x2)] s (3 / 4) 3
    (fun p hp => by
      simp only [List.mem_cons, List.not_mem_nil, or_false] at hp
      rcases hp with e | e <;> subst e <;> refine ⟨?_, ?_, ?_⟩ <;> dsimp only <;>
        first | decide +kernel | omega)
    hs (by decide +kernel) (by decide +kernel) (by simp only [lsum]; rw [c1, c2, c3]; grind)
  simp only [lsum] at m3
  have e : s / (1 - 3 / 4) = 4 * s := by rw [Rat.div_def, i4]; grind
  rw [g1, g2, e, c3] at m3
  grind

/-- **M5.** It needs integers: `x1 = 75/38`, `x2 = 0`, `s = 0`. -/
theorem M5_needs_integers :
    ∃ x1 x2 s : Rat, 0 ≤ x1 ∧ 0 ≤ x2 ∧ 0 ≤ s ∧ 19 / 10 * x1 + 9 / 4 * x2 - s ≤ 15 / 4 ∧
      ¬ (8 / 5 * x1 + 2 * x2 - 4 * s ≤ 3) :=
  ⟨75 / 38, 0, 0, by decide +kernel⟩

/-- **M6 (a).** It needs `0 ≤ x`: `x1 = −10`, `x2 = 10`, `s = 0`. -/
theorem M6a_needs_nonneg_x :
    ∃ x1 x2 : Int, (x1 < 0 ∨ x2 < 0) ∧
      19 / 10 * (x1 : Rat) + 9 / 4 * (x2 : Rat) - 0 ≤ 15 / 4 ∧
      ¬ (8 / 5 * (x1 : Rat) + 2 * (x2 : Rat) - 4 * 0 ≤ 3) :=
  ⟨-10, 10, by decide +kernel⟩

/-- **M6 (b).** It needs `0 ≤ s`: `x1 = x2 = 0`, `s = −1`. -/
theorem M6b_needs_nonneg_s :
    ∃ s : Rat, s < 0 ∧ 19 / 10 * (0 : Rat) + 9 / 4 * 0 - s ≤ 15 / 4 ∧
      ¬ (8 / 5 * (0 : Rat) + 2 * 0 - 4 * s ≤ 3) :=
  ⟨-1, by decide +kernel⟩

/-- **M7.** The cut is attained at `x1 = 2`, `x2 = 0`, `s = 1/20`, and any larger coefficient
on `x1` cuts that point off. -/
theorem M7_attained :
    19 / 10 * (2 : Rat) + 9 / 4 * 0 - 1 / 20 = 15 / 4 ∧
    8 / 5 * (2 : Rat) + 2 * 0 - 4 * (1 / 20) = 3 ∧
    ∀ ε : Rat, 0 < ε → (8 / 5 + ε) * 2 + 2 * 0 - 4 * (1 / 20) > 3 := by
  refine ⟨by decide +kernel, by decide +kernel, fun ε hε => by grind⟩

/-! # D: the divisor, and every number rounded to its safe side (CUT-20.2) -/

/-- **D1.** Dividing by `δ > 0` keeps the row. -/
theorem D1_divide (A s b δ : Rat) (hδ : 0 < δ) : A - s ≤ b ↔ A / δ - s / δ ≤ b / δ := by
  have hi : 0 < δ⁻¹ := Rat.inv_pos.mpr hδ
  rw [Rat.div_def A, Rat.div_def s, Rat.div_def b]
  have e : A * δ⁻¹ - s * δ⁻¹ = (A - s) * δ⁻¹ := by grind
  rw [e, mul_le_mul_pos _ _ _ hi]

/-- **D2.** A weaker row is implied: integer terms `(a, a', x)` with `a' ≤ a`, `0 ≤ x`; slack
terms `(w, w', t)` with `w ≤ w'`, `0 ≤ t`; `b ≤ b'`. -/
theorem D2_weaker_row (I S : List (Rat × Rat × Rat)) (b b' : Rat)
    (hI : ∀ p ∈ I, p.2.1 ≤ p.1 ∧ 0 ≤ p.2.2) (hS : ∀ q ∈ S, q.1 ≤ q.2.1 ∧ 0 ≤ q.2.2)
    (hb : b ≤ b')
    (h : lsum I (fun p => p.1 * p.2.2) - lsum S (fun q => q.1 * q.2.2) ≤ b) :
    lsum I (fun p => p.2.1 * p.2.2) - lsum S (fun q => q.2.1 * q.2.2) ≤ b' := by
  have h1 := lsum_le (fun p => p.2.1 * p.2.2) (fun p => p.1 * p.2.2) I (fun p hp => by
    have := Rat.mul_nonneg (show 0 ≤ p.1 - p.2.1 by grind [hI p hp]) (hI p hp).2
    grind)
  have h2 := lsum_le (fun q => q.1 * q.2.2) (fun q => q.2.1 * q.2.2) S (fun q hq => by
    have := Rat.mul_nonneg (show 0 ≤ q.2.1 - q.1 by grind [hS q hq]) (hS q hq).2
    grind)
  grind

/-- **D3.** The coefficient as it is computed, each operation to its side. -/
theorem D3_coefficient_rounded (n : Int) (g f d' m' q' G' : Rat) (_hf0 : 0 ≤ f) (hf1 : f < 1)
    (hd0 : 0 ≤ d') (hd : d' ≤ g - f) (hm : 1 - f ≤ m') (hq : q' ≤ d' / m') (hG : G' ≤ n + q') :
    G' ≤ n + (g - f) / (1 - f) := by
  have hp : (0 : Rat) < 1 - f := by grind
  have hX := div_mul_cancel' (g - f) (1 - f) (by grind)
  have hX0 := div_nonneg' (g - f) (1 - f) (by grind) hp
  have hmX := Rat.mul_nonneg hX0 (show 0 ≤ m' - (1 - f) by grind)
  have : d' / m' ≤ (g - f) / (1 - f) := by
    rw [div_le_iff' _ _ _ (by grind)]
    grind
  grind

/-- **D4.** The slack coefficient as it is computed. -/
theorem D4_slack_rounded (δ w q1 m'' f ω' : Rat) (hδ : 0 < δ) (hw : 0 ≤ w) (hq1 : w / δ ≤ q1)
    (hm0 : 0 < m'') (hm1 : m'' ≤ 1 - f) (hf1 : f < 1) (hω : q1 / m'' ≤ ω') :
    w / (δ * (1 - f)) ≤ ω' := by
  have hp : 0 < δ * (1 - f) := Rat.mul_pos hδ (by grind)
  rw [div_le_iff' _ _ _ hp]
  have a1 := (div_le_iff' w q1 δ hδ).mp hq1
  have a2 := (div_le_iff' q1 ω' m'' hm0).mp hω
  have q0 : 0 ≤ q1 := by have := div_nonneg' w δ hw hδ; grind
  have ω0 : 0 ≤ ω' := by
    apply Classical.byContradiction
    intro hn
    have := Rat.mul_pos (show 0 < -ω' by grind) hm0
    grind
  have b1 := Rat.mul_nonneg ω0 (show 0 ≤ 1 - f - m'' by grind)
  have b2 := Rat.mul_nonneg (show 0 ≤ ω' * (1 - f) - q1 by grind) (show 0 ≤ δ by grind)
  grind

/-- An integer term of D5: the coefficient `a` in the row, the integer part `n` and fraction
`g` of `a/δ` (`n + g ≤ a/δ`), the stored cut coefficient `G'`, the value `x`. -/
structure ITerm where
  a : Rat
  n : Int
  g : Rat
  G' : Rat
  x : Int

/-- A slack term of D5: the coefficient `w` of `−t` in the row, the stored cut coefficient
`ω'` of `−t`, the value `t`. -/
structure STerm where
  w : Rat
  ω' : Rat
  t : Rat

/-- **D5.** The stored cut is implied by the row (D1, D2, M3 and D2 again), for whole lists. -/
theorem D5_stored_cut_implied (I : List ITerm) (S : List STerm) (δ b f : Rat) (k : Int)
    (hδ : 0 < δ) (hf0 : 0 ≤ f) (hf1 : f < 1) (hb : b / δ ≤ k + f)
    (hI : ∀ p ∈ I, (p.n : Rat) + p.g ≤ p.a / δ ∧ 0 ≤ p.g ∧ p.g < 1 ∧ p.G' ≤ G p.n p.g f ∧
      0 ≤ p.x)
    (hS : ∀ q ∈ S, (q.w / δ) / (1 - f) ≤ q.ω' ∧ 0 ≤ q.w ∧ 0 ≤ q.t)
    (h : lsum I (fun p => p.a * (p.x : Rat)) - lsum S (fun q => q.w * q.t) ≤ b) :
    lsum I (fun p => p.G' * (p.x : Rat)) - lsum S (fun q => q.ω' * q.t) ≤ k := by
  have hi : 0 < δ⁻¹ := Rat.inv_pos.mpr hδ
  have hp : (0 : Rat) < 1 - f := by grind
  have hpi : 0 < (1 - f)⁻¹ := Rat.inv_pos.mpr hp
  -- D1: divide by δ
  have d1 := (mul_le_mul_pos _ _ _ hi).mpr h
  have e1 := lsum_mul_right (fun p : ITerm => p.a * (p.x : Rat)) δ⁻¹ I
  have e2 := lsum_mul_right (fun q : STerm => q.w * q.t) δ⁻¹ S
  rw [Rat.div_def] at hb
  -- D2: the scaled coefficients down to `n + g`
  have d2 := lsum_le (fun p : ITerm => ((p.n : Rat) + p.g) * (p.x : Rat))
    (fun p => p.a * (p.x : Rat) * δ⁻¹) I (fun p hp => by
      have h' := hI p hp
      have hx := cast_nonneg _ h'.2.2.2.2
      have ha := h'.1
      rw [Rat.div_def] at ha
      have := Rat.mul_nonneg (show 0 ≤ p.a * δ⁻¹ - ((p.n : Rat) + p.g) by grind) hx
      grind)
  -- M3 on the integer terms, with `s = Σ (w/δ)·t`
  let s := lsum S (fun q => q.w * q.t * δ⁻¹)
  have hs : 0 ≤ s := lsum_nonneg _ S (fun q hq => by
    have h' := hS q hq
    have := Rat.mul_nonneg (Rat.mul_nonneg h'.2.1 h'.2.2) (show 0 ≤ δ⁻¹ by grind)
    grind)
  have hm := lsum_map (fun p : ITerm => (p.n, p.g, p.x))
    (fun p : Int × Rat × Int => ((p.1 : Rat) + p.2.1) * (p.2.2 : Rat)) I
  have hm' := lsum_map (fun p : ITerm => (p.n, p.g, p.x))
    (fun p : Int × Rat × Int => G p.1 p.2.1 f * (p.2.2 : Rat)) I
  have m3 := M3_cut (I.map (fun p : ITerm => (p.n, p.g, p.x))) s f k
    (fun p hp => by
      rw [List.mem_map] at hp
      obtain ⟨q, hq, e⟩ := hp
      subst e
      have h' := hI q hq
      exact ⟨h'.2.1, h'.2.2.1, h'.2.2.2.2⟩)
    hs hf0 hf1 (by rw [hm]; grind)
  rw [hm'] at m3
  -- D2 again: the stored coefficients
  have d3 := lsum_le (fun p : ITerm => p.G' * (p.x : Rat))
    (fun p => G p.n p.g f * (p.x : Rat)) I (fun p hp => by
      have h' := hI p hp
      have hx := cast_nonneg _ h'.2.2.2.2
      have := Rat.mul_nonneg (show 0 ≤ G p.n p.g f - p.G' by grind) hx
      grind)
  have e3 := lsum_mul_right (fun q : STerm => q.w * q.t * δ⁻¹) (1 - f)⁻¹ S
  have d4 := lsum_le (fun q : STerm => q.w * q.t * δ⁻¹ * (1 - f)⁻¹)
    (fun q => q.ω' * q.t) S (fun q hq => by
      have h' := hS q hq
      have hw := h'.1
      rw [Rat.div_def, Rat.div_def] at hw
      have := Rat.mul_nonneg (show 0 ≤ q.ω' - q.w * δ⁻¹ * (1 - f)⁻¹ by grind) h'.2.2
      grind)
  rw [Rat.div_def] at m3
  grind

/-! # K: complementing the other way (CUT-20.5) -/

/-- **K1.** The identity, and the row before and after. -/
theorem K1_complement (a x R rest b : Rat) :
    a * x = (-a) * (R - x) + a * R ∧
    (a * x + rest ≤ b ↔ (-a) * (R - x) + rest ≤ b - a * R) := by
  constructor <;> grind

/-- **K2.** The complement of an integer in `[0, R]` is an integer in `[0, R]`. -/
theorem K2_range (x R : Int) (h0 : 0 ≤ x) (h1 : x ≤ R) :
    (0 ≤ R - x ∧ R - x ≤ R) ∧ (R : Rat) - (x : Rat) = ((R - x : Int) : Rat) := by
  exact ⟨⟨by omega, by omega⟩, (Rat.intCast_sub R x).symm⟩

/-- **K3.** A range stored below the true one loses: `R' = 0`, `R = 1`, `x = 1`. -/
theorem K3_range_below_loses :
    ∃ R' R x : Int, R' < R ∧ 0 ≤ x ∧ x ≤ R ∧ R' - x < 0 :=
  ⟨0, 1, 1, by decide⟩

/-- **K4.** Twice is the row. -/
theorem K4_twice (a x R b : Rat) : R - (R - x) = x ∧ (b - a * R) - (-a) * R = b := by
  constructor <;> grind

/-- **K5.** An integer scaled coefficient `m` (a coefficient that is a multiple of δ): the row
either way. -/
theorem K5_multiple (m R : Int) (x C k : Rat) :
    (m : Rat) * x + C ≤ k ↔ (-(m : Rat)) * ((R : Rat) - x) + C ≤ k - (m : Rat) * (R : Rat) := by
  grind

/-- **K5 (addition, not in the brief).** Its cut coefficient is the scaled coefficient itself
either way: the fraction is 0, so `G m 0 f = m` and `G (−m) 0 f = −m`. -/
theorem K5_cut_coefficient (m : Int) (f : Rat) (hf0 : 0 ≤ f) :
    G m 0 f = (m : Rat) ∧ G (-m) 0 f = -(m : Rat) := by
  refine ⟨M2c_small_fraction m 0 f hf0, ?_⟩
  rw [M2c_small_fraction (-m) 0 f hf0, Rat.intCast_neg]

/-! # U: back to the structural columns (CUT-20.6) -/

/-- **U1.** An integer term put back. -/
theorem U1_integer (G x L U : Rat) : G * (x - L) = G * x - G * L ∧ G * (U - x) = (-G) * x + G * U := by
  constructor <;> grind

/-- **U2.** A slack term `(−ω)·t` put back. -/
theorem U2_slack (ω x l u B y : Rat) :
    (-ω) * (x - l) = (-ω) * x + ω * l ∧ (-ω) * (u - x) = ω * x - ω * u ∧
    (-ω) * (B * y - x) = ω * x + (-(ω * B)) * y := by
  refine ⟨?_, ?_, ?_⟩ <;> grind

/-- **U3.** The cut has the same violation in both spaces.  `Sh`, `Co`: `(G, bound, x)`;
`Lo`, `Up`: `(ω, bound, x)`; `V`: `(ω, B, y, x)`. -/
theorem U3_same_violation (Sh Co Lo Up : List (Rat × Rat × Rat)) (V : List (Rat × Rat × Rat × Rat))
    (ρ : Rat) :
    let ρs := ρ + lsum Sh (fun j => j.1 * j.2.1) - lsum Co (fun j => j.1 * j.2.1) -
      lsum Lo (fun j => j.1 * j.2.1) + lsum Up (fun j => j.1 * j.2.1)
    lsum Sh (fun j => j.1 * (j.2.2 - j.2.1)) + lsum Co (fun j => j.1 * (j.2.1 - j.2.2)) -
      lsum Lo (fun j => j.1 * (j.2.2 - j.2.1)) - lsum Up (fun j => j.1 * (j.2.1 - j.2.2)) -
      lsum V (fun j => j.1 * (j.2.1 * j.2.2.1 - j.2.2.2)) - ρ =
    lsum Sh (fun j => j.1 * j.2.2) - lsum Co (fun j => j.1 * j.2.2) -
      lsum Lo (fun j => j.1 * j.2.2) + lsum Up (fun j => j.1 * j.2.2) +
      lsum V (fun j => j.1 * j.2.2.2 - (j.1 * j.2.1) * j.2.2.1) - ρs := by
  intro ρs
  have h1 := lsum_split (fun j : Rat × Rat × Rat => j.1 * j.2.2) (fun j => j.1 * (j.2.2 - j.2.1))
    (fun j => j.1 * j.2.1) Sh (fun j _ => by grind)
  have h2 := lsum_split (fun j : Rat × Rat × Rat => j.1 * j.2.1) (fun j => j.1 * (j.2.1 - j.2.2))
    (fun j => j.1 * j.2.2) Co (fun j _ => by grind)
  have h3 := lsum_split (fun j : Rat × Rat × Rat => j.1 * j.2.2) (fun j => j.1 * (j.2.2 - j.2.1))
    (fun j => j.1 * j.2.1) Lo (fun j _ => by grind)
  have h4 := lsum_split (fun j : Rat × Rat × Rat => j.1 * j.2.1) (fun j => j.1 * (j.2.1 - j.2.2))
    (fun j => j.1 * j.2.2) Up (fun j _ => by grind)
  have h5 : lsum V (fun j => j.1 * (j.2.1 * j.2.2.1 - j.2.2.2)) =
      -(lsum V (fun j => j.1 * j.2.2.2 - (j.1 * j.2.1) * j.2.2.1)) := by
    rw [← lsum_neg]
    exact lsum_congr _ _ V (fun j _ => by grind)
  simp only [ρs]
  grind

/-- **U4.** As stored: a smaller coefficient on `y ≥ 0` and a larger right-hand side. -/
theorem U4_stored (lhs g g' y ρs ρ' : Rat) (h : lhs + g * y ≤ ρs) (hg : g' ≤ g) (hy : 0 ≤ y)
    (hρ : ρs ≤ ρ') : lhs + g' * y ≤ ρ' := by
  have := Rat.mul_nonneg (show 0 ≤ g - g' by grind) hy
  grind

/-- **U5 (a).** The fixed-charge example, directly. -/
theorem U5a_direct (y1 y2 y3 : Int) (x1 x2 x3 : Rat)
    (_h1 : 0 ≤ y1 ∧ y1 ≤ 1) (_h2 : 0 ≤ y2 ∧ y2 ≤ 1) (_h3 : 0 ≤ y3 ∧ y3 ≤ 1)
    (hx1 : x1 ≤ 2 * (y1 : Rat)) (hx2 : x2 ≤ 2 * (y2 : Rat)) (hx3 : x3 ≤ 2 * (y3 : Rat))
    (h : 5 ≤ x1 + x2 + x3) : 3 ≤ y1 + y2 + y3 := by
  apply Classical.byContradiction
  intro hn
  have hle : y1 + y2 + y3 ≤ 2 := by omega
  have c := Rat.intCast_le_intCast.mpr hle
  rw [Rat.intCast_add, Rat.intCast_add] at c
  have c2 : ((2 : Int) : Rat) = 2 := by decide +kernel
  rw [c2] at c
  grind

/-- **U5 (b).** Its derivation, for all rationals, with `ȳ_i = 1 − y_i`, `t_i = 2·y_i − x_i`. -/
theorem U5b_derivation (y1 y2 y3 x1 x2 x3 : Rat) :
    (-x1 - x2 - x3 ≤ -5 ↔
      2 * (1 - y1) + 2 * (1 - y2) + 2 * (1 - y3) +
        (2 * y1 - x1) + (2 * y2 - x2) + (2 * y3 - x3) ≤ 1) ∧
    ((1 - y1) + (1 - y2) + (1 - y3) ≤ 0 ↔ 3 ≤ y1 + y2 + y3) := by
  constructor <;> grind

/-- **U5 (c).** The rounding with `δ = 2` (by M3 with `T = [(1, 0, ȳ_i)]`, `s = 0`, `k = 0`,
`f = 1/2`): for integers `ȳ_i ≥ 0`. -/
theorem U5c_rounding (b1 b2 b3 : Int) (h1 : 0 ≤ b1) (h2 : 0 ≤ b2) (h3 : 0 ≤ b3)
    (h : 2 * (b1 : Rat) + 2 * (b2 : Rat) + 2 * (b3 : Rat) ≤ 1) :
    (b1 : Rat) + (b2 : Rat) + (b3 : Rat) ≤ 0 := by
  have c0 : ((0 : Int) : Rat) = 0 := by decide +kernel
  have c1 : ((1 : Int) : Rat) = 1 := by decide +kernel
  have g1 : G 1 0 (1 / 2) = 1 := by decide +kernel
  have m3 := M3_cut [(1, 0, b1), (1, 0, b2), (1, 0, b3)] 0 (1 / 2) 0
    (fun p hp => by
      simp only [List.mem_cons, List.not_mem_nil, or_false] at hp
      rcases hp with e | e | e <;> subst e <;> refine ⟨?_, ?_, ?_⟩ <;> dsimp only <;>
        first | decide +kernel | omega)
    (by decide +kernel) (by decide +kernel) (by decide +kernel)
    (by simp only [lsum]; rw [c0, c1]; grind)
  simp only [lsum] at m3
  have e : (0 : Rat) / (1 - 1 / 2) = 0 := by decide +kernel
  rw [g1, e, c0] at m3
  grind

/-- **U5 (d).** At `y_i = 5/6`: the base's violation and the cut's are both `1/2`. -/
theorem U5d_violation :
    (3 : Rat) - (5 / 6 + 5 / 6 + 5 / 6) = 1 / 2 ∧ ((1 / 6 + 1 / 6 + 1 / 6) : Rat) - 0 = 1 / 2 := by
  decide +kernel

/-! # T: points admitted with a tolerance (these describe findings) -/

/-- **T1.** A two-entry row missed by `τ` gives the bound missed by `τ/ax`. -/
theorem T1_vub_tolerance (ax ay x y τ : Rat) (hax : 0 < ax) (h : ax * x + ay * y ≤ τ) :
    -(τ / ax) ≤ (-ay / ax) * y - x := by
  have e1 := mul_neg_div ax ay (by grind)
  have e2 := div_mul_cancel' τ ax (by grind)
  have e3 : ax * ((-ay / ax) * y) = -ay * y := by rw [← Rat.mul_assoc, e1]
  apply Classical.byContradiction
  intro hn
  have := Rat.mul_pos hax (show 0 < -(τ / ax) - ((-ay / ax) * y - x) by grind)
  grind

/-- **T2.** The cut where the integers are exact, the distances are short by `E` and the row
is missed by `τ`: it is missed by at most `(E + τ)/(1 − f)` (by M1 with `w + E + τ`). -/
theorem T2_tolerance (z k : Int) (E τ w f : Rat) (hE : 0 ≤ E) (hτ : 0 ≤ τ) (hw : -E ≤ w)
    (hf0 : 0 ≤ f) (hf1 : f < 1) (h : (z : Rat) - w ≤ k + f + τ) :
    (z : Rat) - w / (1 - f) ≤ k + (E + τ) / (1 - f) := by
  have m1 := M1_basic z k (w + E + τ) f (by grind) hf0 hf1 (by grind)
  simp only [Rat.div_def] at m1 ⊢
  grind

/-- **T3.** And the plain cut fails there: `z = k = 0`, `f = 1/2`, `E = 1/4`, `w = −1/4`. -/
theorem T3_plain_cut_fails :
    ∃ (z k : Int) (f E w : Rat), 0 ≤ f ∧ f < 1 ∧ 0 < E ∧ w = -E ∧
      (z : Rat) - w ≤ k + f ∧ (z : Rat) - w / (1 - f) > k :=
  ⟨0, 0, 1 / 2, 1 / 4, -1 / 4, by decide +kernel⟩

end MIRRounding

#print axioms MIRRounding.lsum_add
#print axioms MIRRounding.lsum_congr
#print axioms MIRRounding.lsum_split
#print axioms MIRRounding.lsum_le
#print axioms MIRRounding.lsum_zero
#print axioms MIRRounding.lsum_nonneg
#print axioms MIRRounding.lsum_mul_right
#print axioms MIRRounding.lsum_neg
#print axioms MIRRounding.lsum_map
#print axioms MIRRounding.isum_cast
#print axioms MIRRounding.cast_nonneg
#print axioms MIRRounding.ite_of_pos
#print axioms MIRRounding.ite_of_neg
#print axioms MIRRounding.div_mul_cancel'
#print axioms MIRRounding.mul_le_mul_pos
#print axioms MIRRounding.div_le_iff'
#print axioms MIRRounding.le_div_iff'
#print axioms MIRRounding.div_nonneg'
#print axioms MIRRounding.mul_neg_div
#print axioms MIRRounding.R1_drop
#print axioms MIRRounding.R2_relax
#print axioms MIRRounding.R3_example
#print axioms MIRRounding.R4_not_conversely
#print axioms MIRRounding.M1_basic
#print axioms MIRRounding.M2a_ge_floor
#print axioms MIRRounding.M2b_le_scaled
#print axioms MIRRounding.M2c_small_fraction
#print axioms MIRRounding.M2d_large_fraction
#print axioms MIRRounding.M3_cut
#print axioms MIRRounding.M4_example
#print axioms MIRRounding.M5_needs_integers
#print axioms MIRRounding.M6a_needs_nonneg_x
#print axioms MIRRounding.M6b_needs_nonneg_s
#print axioms MIRRounding.M7_attained
#print axioms MIRRounding.D1_divide
#print axioms MIRRounding.D2_weaker_row
#print axioms MIRRounding.D3_coefficient_rounded
#print axioms MIRRounding.D4_slack_rounded
#print axioms MIRRounding.D5_stored_cut_implied
#print axioms MIRRounding.K1_complement
#print axioms MIRRounding.K2_range
#print axioms MIRRounding.K3_range_below_loses
#print axioms MIRRounding.K4_twice
#print axioms MIRRounding.K5_multiple
#print axioms MIRRounding.K5_cut_coefficient
#print axioms MIRRounding.U1_integer
#print axioms MIRRounding.U2_slack
#print axioms MIRRounding.U3_same_violation
#print axioms MIRRounding.U4_stored
#print axioms MIRRounding.U5a_direct
#print axioms MIRRounding.U5b_derivation
#print axioms MIRRounding.U5c_rounding
#print axioms MIRRounding.U5d_violation
#print axioms MIRRounding.T1_vub_tolerance
#print axioms MIRRounding.T2_tolerance
#print axioms MIRRounding.T3_plain_cut_fails
