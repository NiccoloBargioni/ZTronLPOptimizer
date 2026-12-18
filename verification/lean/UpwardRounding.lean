/-
  UpwardRounding.lean — the exact-arithmetic part of the helpers that round upward on doubles
  (`Tableau.sumUpward`, `Tableau.productUpward`, and `sumDownward(x, y) = −sumUpward(−x, −y)`),
  on which the knapsack rows (KnapsackRow.lean, K3) and the cover test (KnapsackCover.lean,
  V4, V8) rest: "the stored capacity is not below the exact one", "s is a lower bound of the
  weights' sum".

  Rationals stand for the doubles: `t` the exact result, `v` the computed one (to nearest),
  `up` its upper neighbour (nextUp), `r` the remainder.  Nothing is proved about floating
  point: the IEEE facts are hypotheses, named in each statement.  The IEEE facts assumed:
  * (N) round to nearest: the exact result is not above the midpoint between the computed
    value and its upper neighbour, `t ≤ (v + up)/2`, and `v ≤ up` (U1, U2);
  * (R) the remainder is exact: `v + r = t` — for a sum, the TwoSum remainder, exact unless an intermediate of it overflows (operands of opposite signs next to the largest double: review of CUT-09.1, finding 4);
    for a product, `fma(x, y, −p)`, exact when `|p| ≥ T = 2⁻⁹⁶⁸` (U2); below `T` it may be
    rounded, even to 0, and the code steps up regardless (U3 shows why);
  * (M) each helper's result is at least its exact result (the conclusions of U1/U2, taken as
    the per-step hypotheses of U5, U6, U7).
  No hypothesis on signs anywhere (U4).

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  Concrete numbers are
  checked by `decide +kernel`.  Check with:  lean UpwardRounding.lean
-/

namespace UpwardRounding

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order (GomorySubstitution.lean). -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-- A sub-list of non-negative terms sums to at most the whole list (KnapsackRow.lean). -/
theorem lsum_sublist_le {α : Type} (f : α → Rat) {S l : List α} (h : S.Sublist l) :
    (∀ x ∈ l, 0 ≤ f x) → lsum S f ≤ lsum l f := by
  induction h with
  | slnil => intro _; exact Rat.le_refl
  | cons a _ ih =>
    intro hf
    simp only [lsum]
    have h1 := ih (fun y hy => hf y (List.mem_cons_of_mem _ hy))
    have h2 := hf a (List.mem_cons_self ..)
    grind
  | cons_cons a _ ih =>
    intro hf
    simp only [lsum]
    have h1 := ih (fun y hy => hf y (List.mem_cons_of_mem _ hy))
    grind

/-! ## U1, U2: one operation -/

/-- **U1 (stepping up is always safe).** Under (N), `t ≤ (v + up)/2` and `v ≤ up`:
`t ≤ up`.  No sign condition on `t`, `v` or `up`. -/
theorem U1_step_up_safe (t v up : Rat) (hN : t ≤ (v + up) / 2) (hvu : v ≤ up) : t ≤ up := by
  have : (v + up) / 2 ≤ up := by
    rw [Rat.div_def]
    have : (2 : Rat)⁻¹ = 1 / 2 := by decide +kernel
    grind
  grind

/-- **U2 (an exact remainder decides).** Under (R), `v + r = t`: (a) `r ≤ 0` gives `t ≤ v`
(no step needed); (b) `0 < r` gives `v < t` (returning `v` would be below `t`) and, under (N),
`t ≤ up`.  So the rule `r > 0 ? up : v` never returns a number below `t`, and returns `v`
exactly when `v` is not below `t`.  No sign condition. -/
theorem U2_remainder_decides (t v r up : Rat) (hR : v + r = t) (hN : t ≤ (v + up) / 2)
    (hvu : v ≤ up) :
    (r ≤ 0 → t ≤ v) ∧ (0 < r → v < t ∧ t ≤ up) ∧
    t ≤ (if 0 < r then up else v) ∧ (¬ (0 < r) ↔ t ≤ v) := by
  have hu := U1_step_up_safe t v up hN hvu
  refine ⟨fun h => by grind, fun h => ⟨by grind, hu⟩, ?_, ⟨fun h => by grind, fun h => by grind⟩⟩
  by_cases h : 0 < r
  · simp only [h, ↓reduceIte]; exact hu
  · simp only [h, ↓reduceIte]; grind

/-! ## U3: why tiny products step up regardless -/

/-- **U3 (why the clause for tiny products is needed).** `x = 3·2⁻⁶⁰¹`, `y = 2⁻⁵⁰⁰` (doubles),
`t = x·y = 3·2⁻¹¹⁰¹`.  On the subnormal grid of multiples of `g = 2⁻¹⁰⁷⁴`: `0 < t < g/2`, so
the product rounds to `v = 0` and the remainder `t − v = t`, not on the grid, rounds to 0 as
well; a rule that trusts the computed remainder returns `0`, below `t`; stepping up gives
`up = g ≥ t`. -/
theorem U3_tiny_product :
    let g : Rat := 1 / ((2 ^ 1074 : Nat) : Rat)
    let x : Rat := 3 / ((2 ^ 601 : Nat) : Rat)
    let y : Rat := 1 / ((2 ^ 500 : Nat) : Rat)
    let t : Rat := x * y
    t = 3 / ((2 ^ 1101 : Nat) : Rat) ∧ 0 < t ∧ t < g / 2 ∧ ¬ (t ≤ 0) ∧ t ≤ g := by
  decide +kernel

/-! ## U4: no sign condition -/

/-- **U4 (a) (a factor negated).** U1 and U2 carry no hypothesis on signs; the code uses them
for negative factors in this shape: for any `a`, `b`, any `c ≥ (−a)·b` has `c ≥ −(a·b)`. -/
theorem U4a_negated_factor (a b c : Rat) (h : (-a) * b ≤ c) : -(a * b) ≤ c := by grind

/-- **U4 (b) (the downward sum).** `sumDownward(x, y) = −sumUpward(−x, −y)`: if
`u ≥ (−x) + (−y)` then `−u ≤ x + y`. -/
theorem U4b_downward_sum (x y u : Rat) (h : (-x) + (-y) ≤ u) : -u ≤ x + y := by grind

/-! ## U5, U6: chains -/

/-- The value at the end of a run: the last `c′` of the steps, or the start. -/
def lastVal : Rat → List (Rat × Rat × Rat) → Rat
  | c, [] => c
  | _, (_, _, c') :: rest => lastVal c' rest

/-- An upward run from `c`: each step `(d, d′, c′)` has the computed term not below the exact
one, `d ≤ d′` (a product rounded upward), and the next value `c′ ≥ c + d′` (a sum rounded
upward). -/
def UpRun : Rat → List (Rat × Rat × Rat) → Prop
  | _, [] => True
  | c, (d, d', c') :: rest => d ≤ d' ∧ c + d' ≤ c' ∧ UpRun c' rest

/-- **U5 (a chain of upward operations).** Start `c₀ ≥ e₀`; every step as `UpRun` says: the
end value is at least `e₀ + Σ d` (the exact terms).  This is "the stored capacity is not below
the exact capacity", the hypothesis `cap ≤ cap′` of K3 and V8. -/
theorem U5_up_chain : ∀ (steps : List (Rat × Rat × Rat)) (e0 c0 : Rat), e0 ≤ c0 →
    UpRun c0 steps → e0 + lsum steps (fun s => s.1) ≤ lastVal c0 steps
  | [], e0, c0, h, _ => by simp only [lsum, lastVal]; grind
  | (d, d', c') :: rest, e0, c0, h, hr => by
    obtain ⟨h1, h2, h3⟩ := hr
    simp only [lsum, lastVal]
    have := U5_up_chain rest (e0 + d) c' (by grind) h3
    grind

/-- A downward run from `s`: each step `(w, _, s′)` has `s′ ≤ s + w` (a sum rounded
downward); the middle entry is unused. -/
def DownRun : Rat → List (Rat × Rat × Rat) → Prop
  | _, [] => True
  | s, (w, _, s') :: rest => s' ≤ s + w ∧ DownRun s' rest

/-- **U6 (a chain of downward sums).** Start `s₀ ≤ e₀` (e.g. `s₀ = e₀ = 0`); every step as
`DownRun` says: the end value is at most `e₀ + Σ w`.  This is the hypothesis `s ≤ wsum C` of
`V4_certified_cover`. -/
theorem U6_down_chain : ∀ (steps : List (Rat × Rat × Rat)) (e0 s0 : Rat), s0 ≤ e0 →
    DownRun s0 steps → lastVal s0 steps ≤ e0 + lsum steps (fun s => s.1)
  | [], e0, s0, h, _ => by simp only [lsum, lastVal]; grind
  | (w, m, s') :: rest, e0, s0, h, hr => by
    obtain ⟨h1, h2⟩ := hr
    simp only [lsum, lastVal]
    have := U6_down_chain rest (e0 + w) s' (by grind) h2
    grind

/-! ## U7, U8: the row's own test -/

/-- **U7 (no cover against the stored capacity).** The weights summed upward,
`total′ ≥ Σ w`, with `total′ ≤ cap′` and every weight `≥ 0`: no sub-list of the items has
weights above `cap′` (K5 / `V6_no_cover` with the stored capacity). -/
theorem U7_no_cover (ws : List Rat) (total' cap' : Rat) (hw : ∀ w ∈ ws, 0 ≤ w)
    (ht : lsum ws (fun w => w) ≤ total') (hc : total' ≤ cap') :
    ∀ S : List Rat, S.Sublist ws → lsum S (fun w => w) ≤ cap' := by
  intro S hS
  have := lsum_sublist_le (fun w : Rat => w) hS hw
  grind

/-- **U7 (the upward total above the capacity does not give a cover).** Weights `1`, `2⁻⁵³`,
`2⁻⁵³`, `cap′ = 1 + 2⁻⁵²`: the exact sum equals `cap′`, so no sub-list exceeds it (U7 with
the exact sum), while the sum rounded upward, `1 + 2⁻⁵¹`, is above `cap′`.  The row then
comes without a cover; that is harmless only because a cover is certified again downward
(V4). -/
theorem U7_upward_total_not_a_cover :
    let ws : List Rat := [1, 1 / 9007199254740992, 1 / 9007199254740992]
    let cap' : Rat := 1 + 1 / 4503599627370496
    let sUp : Rat := 1 + 1 / 2251799813685248
    lsum ws (fun w => w) = cap' ∧ cap' < sUp ∧
    ∀ S : List Rat, S.Sublist ws → lsum S (fun w => w) ≤ cap' := by
  intro ws cap' sUp
  have h1 : lsum ws (fun w => w) = cap' := by decide +kernel
  refine ⟨h1, by decide +kernel, ?_⟩
  exact U7_no_cover ws cap' cap' (by decide +kernel) (by rw [h1]; exact Rat.le_refl)
    Rat.le_refl

/-- **U8 (what the upward capacity costs).** The lower side of `1e-300 ≤ 0.3·x`, `x` binary,
is the knapsack row `0.3·x̄ ≤ 0.3 − 1e-300`; with `a = 3/10`, `ε = 10⁻³⁰⁰`: the exact
capacity `a − ε` is below the weight `a` (`x̄` alone is a cover), while the stored capacity
`cap′ = a` (the nearest double to `a − ε`) gives no cover (`¬ (a < a)`).  A cover can be lost
to the rounding; no cut is made invalid by it. -/
theorem U8_lost_cover :
    let a : Rat := 3 / 10
    let ε : Rat := 1 / ((10 ^ 300 : Nat) : Rat)
    a - ε < a ∧ ¬ (a < a) := by
  decide +kernel

end UpwardRounding

#print axioms UpwardRounding.U1_step_up_safe
#print axioms UpwardRounding.U2_remainder_decides
#print axioms UpwardRounding.U3_tiny_product
#print axioms UpwardRounding.U4a_negated_factor
#print axioms UpwardRounding.U4b_downward_sum
#print axioms UpwardRounding.U5_up_chain
#print axioms UpwardRounding.U6_down_chain
#print axioms UpwardRounding.U7_no_cover
#print axioms UpwardRounding.U7_upward_total_not_a_cover
#print axioms UpwardRounding.U8_lost_cover
