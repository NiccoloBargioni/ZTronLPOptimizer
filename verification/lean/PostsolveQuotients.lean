/-
  PostsolveQuotients.lean — exact-arithmetic mathematics behind the repair of the step reviews
  of group DEF-01, the certified postsolve (SPECIFICATION-v0.2.md §13.1, defense D1; §4.2).

  The postsolve gives back two kinds of numbers as quotients by an entry of the matrix, and a
  small entry makes a small error of the reduced answer a large one there:

  * a slack column that presolve took out of the row `r + a·s = b` comes back as
    `s = (b − r)/a`: at its bound `B` it is off by the rounding of the row over `|a|`
    (`Presolve.slackValue`);
  * a singleton row `a·x_j ≤ f` that presolve made a bound comes back with the dual `δ/a`, `δ` the
    reduced cost of `x_j` (`Presolve.singletonClaim`), also where `x_j` does not rest on that
    bound and `δ` is what the dual tolerance let pass.

  The measure of an answer (`CompiledLP.optimalityViolation`) compares both with tolerances
  that know nothing of the division, and called healthy answers wrong. Here is what it may
  take back, and what the repair's gate and its table rest on.

  Everything is over `Rat`; there is no floating point. What is assumed of doubles stands in the
  hypotheses, with `u = 2⁻⁵³`:
  * (M) the standard model: one operation rounded to nearest is off by at most `u` times its
    computed result (Higham, Accuracy and Stability of Numerical Algorithms, §2.2);
  * (S) an inner product of `k` terms, summed in any order, is off by at most
    `γ_k = k·u/(1 − k·u)` times the sum of its terms' sizes (Higham, §3.1).

  Map: theorem → what it backs.
  * Q1 `another_row_moves`: a slack moved from `s` to `B` moves a row by its entry there times
    `B − s`, and no other row. So a row with the entry `e` of a slack that is off by `δ` is off
    by `|e|·δ`.
  * Q2 `slack_off_by_the_rounding`: with (M), (S) and a reduced answer that misses the widened
    row by at most `u·T`, a slack that stands at `B` in exact arithmetic comes back with
    `|a·(s − B)| ≤ (n + 4)·u·T`: `n` the entries of its row, `T` the sum of its terms' sizes, for
    every `n` with `n²·u ≤ 1/1000` (`n` up to 3,000,000). This is the allowance of the measure.
  * Q3 `the_tolerance_does_not_cover_it` — REFUTED: "such a slack is within `1e-7` of its
    bound": one rounding of a row of terms of 1e9, over the entry 1, is `2⁻²²`.
  * D1 `dual_taken_off_its_row`: the row dual `y_i` set to 0 moves the reduced cost of every
    column by `a_ij·y_i`, and nothing else.
  * D2 `the_claim_goes_back`: where that dual is `δ/a_ij` and column `j` was left with the reduced
    cost 0, the column has `δ` again. D3 `a_slack_of_the_row_goes_back`: a slack of the same row
    (no cost, that entry alone) has 0 again.
  * D4 `the_claim_costs_the_same`: what the pair is off in the objective is the same number on
    the row and on the column: `(δ/a)·(a·x − f) = δ·(x − f/a)`.
  * D5 `a_claim_from_within_the_tolerance` — REFUTED: "a dual that comes from a reduced cost
    within the tolerance is within the tolerance": `δ = 1e-11` over `a = 1e-6` is `1e-5`.
  * D6 `a_claim_takes_the_cost_off_its_column`: what tells such a dual from one with the wrong
    sign. With `δ ≠ 0` the reduced cost the column has without the row's dual, the dual `δ/a_ij`
    leaves the column 0, which is not more than `|δ|`; `−δ/a_ij` leaves it `2·δ`, which is more. So
    the measure takes a dual back only where the column has no larger reduced cost with it than
    without it.
  * G1 `beyond_the_carried_part`: what an answer violates beyond what the reduced answer
    violates, by more than `τ`, was added by the postsolve. G2 `a_small_miss_excuses_a_large_one`
    — REFUTED: "an answer whose reduced answer violates is the reduced answer's to answer for":
    5e-7 carried beside 1/2 added.
  * N1 `off_bound_near_iff`, N2 `off_bound_clean_near`: the basis test "the reduced cost is within
    its limit or the value is at its bound" asked at `K` times both tolerances, the rounding of
    Q2 left as it is, is the test `near`; and an answer that holds is near. They extend
    `a3_near_iff_clean_scaled` and `a2_clean_near` of UnscaledResolve.lean, which have the primal
    and the dual part.

  What is NOT claimed: anything about doubles beyond (M) and (S); that an engine's answer
  misses its rows by at most `u·T` (measured, not proved: the tests); that a dual taken back is
  what the reduced problem had (it is the same reduced cost up to rounding).

  Core Lean only (no Mathlib).  Check with:  lean PostsolveQuotients.lean
-/

namespace PostsolveQuotients

/-! ## Sizes and sums (copied from FinalCheckAcceptance.lean and CutoffSigns.lean) -/

/-- `qabs q` is `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_bounds {q r : Rat} (h : qabs q ≤ r) : -r ≤ q ∧ q ≤ r := by
  unfold qabs at h; grind

theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q ∧ 0 ≤ qabs q := by
  unfold qabs; grind

theorem qabs_le {q r : Rat} (h1 : -r ≤ q) (h2 : q ≤ r) : qabs q ≤ r := by
  unfold qabs; grind

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)`. -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

theorem sumN_congr : ∀ (n : Nat) (f g : Fin n → Rat), (∀ k, f k = g k) → sumN n f = sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; rfl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc), h (Fin.last n)]

/-- Two families that differ in one entry have sums that differ by that entry's difference. -/
theorem sumN_one_changed : ∀ (n : Nat) (f g : Fin n → Rat) (i : Fin n),
    (∀ k, k ≠ i → f k = g k) → sumN n f - sumN n g = f i - g i := by
  intro n
  induction n with
  | zero => intro f g i _; exact i.elim0
  | succ n ih =>
    intro f g i h
    simp only [sumN]
    by_cases hi : i = Fin.last n
    · subst hi
      have e : sumN n (fun k => f k.castSucc) = sumN n (fun k => g k.castSucc) :=
        sumN_congr n _ _ (fun k => h k.castSucc (by
          intro hk
          have := congrArg Fin.val hk
          simp at this
          omega))
      rw [e]; grind
    · have hlt : i.val < n := by
        have h1 := i.isLt
        have h2 : i.val ≠ n := fun hv => hi (Fin.ext (by simp [hv]))
        omega
      have hi' : i = (⟨i.val, hlt⟩ : Fin n).castSucc := by
        apply Fin.ext; simp
      have h1 := ih (fun k => f k.castSucc) (fun k => g k.castSucc) ⟨i.val, hlt⟩ (fun k hk => h k.castSucc (by
        intro hc
        apply hk
        apply Fin.ext
        have := congrArg Fin.val hc
        simpa using this))
      have h2 : f (Fin.last n) = g (Fin.last n) := h (Fin.last n) (fun hc => hi hc.symm)
      have h3 : f i = f (⟨i.val, hlt⟩ : Fin n).castSucc := by rw [← hi']
      have h4 : g i = g (⟨i.val, hlt⟩ : Fin n).castSucc := by rw [← hi']
      rw [h3, h4, ← h1, h2]
      grind

/-! ## Q. A slack that comes back as a quotient -/

/-- **Q1.** A row in which the slack has the entry `e` moves by `e·(B − s)` when the slack is moved
from `s` to `B`; a row without the slack (`e = 0`) does not move. -/
theorem another_row_moves (r e s B : Rat) :
    (r + e * B) - (r + e * s) = e * (B - s) ∧ (r + 0 * B) - (r + 0 * s) = 0 := by
  constructor <;> grind

/-- `γ = x/(1 − x)` is at most `x + 2·x²` where `x` is at most one half. -/
theorem gamma_second_order (x g : Rat) (hx : 0 ≤ x) (hx' : x ≤ 1 / 2) (hg : g * (1 - x) = x) :
    0 ≤ g ∧ g ≤ x + 2 * (x * x) := by
  have hg0 : 0 ≤ g := by
    by_cases h : 0 ≤ g
    · exact h
    · have h1 : 0 ≤ (-g) * ((1 - x) - 1 / 2) := Rat.mul_nonneg (by grind) (by grind)
      grind
  have h2 : 0 ≤ g * (1 / 2 - x) := Rat.mul_nonneg hg0 (by grind)
  -- `g = x + g·x` and `g ≤ 2·x`
  have h3 : g ≤ 2 * x := by grind
  have h4 : 0 ≤ (2 * x - g) * x := Rat.mul_nonneg (by grind) hx
  constructor
  · exact hg0
  · grind

/-- The sum of the six errors of Q2, in the products they are made of. -/
theorem six_errors {E uE uS uR uT uq uw up ρ gr nuR nuS : Rat} (hE : E ≤ uS + uq + uw + up + ρ + gr)
    (h1 : uq ≤ uS + 1 / 1000 * uS) (h2 : uw ≤ uR + 1 / 1000 * uT) (h3 : up ≤ uS + uE) (h4 : ρ ≤ uT)
    (h5 : gr ≤ nuR - uR + 2 / 1000 * uR) (h6 : uT = uR + uS) (h7 : 0 ≤ uR) (h8 : 0 ≤ uS) (h9 : uS ≤ nuS) :
    E - uE ≤ nuR + nuS + 301 / 100 * uR + 301 / 100 * uS := by grind

/-- **Q2.** The slack's row `r + a·s = b`, `b` the working bound the presolve took the slack at,
`B` the bound of the slack. `w` is the bound of the widened row, `b − a·B` in two operations (`p`
the product); the reduced answer has the row at `w`, to `ρ ≤ u·T`. The postsolve sums the row
again, `r'`, takes the difference `q` and the quotient `s`. `rest` is the size of the row's other
terms, `T` that of all of them, `n` the number of its entries. Then `s` is off `B` by at most
`(n + 4)·u·T` over `|a|`. -/
theorem slack_off_by_the_rounding
    (u n g T rest r r' b B p w q s a ρ : Rat)
    (hu : 0 ≤ u) (hn : 1 ≤ n) (hnn : n * n * u ≤ 1 / 1000)
    (hrest : 0 ≤ rest) (hT : T = rest + qabs (a * s))
    (hr : qabs r ≤ rest)
    (hg : g * (1 - (n - 1) * u) = (n - 1) * u)
    (hsum : qabs (r' - r) ≤ g * rest)                    -- (S), at most `n − 1` terms
    (hp : qabs (p - a * B) ≤ u * qabs (a * B))           -- (M)
    (hw : qabs (w - (b - p)) ≤ u * qabs w)               -- (M)
    (hq : qabs (q - (b - r')) ≤ u * qabs q)              -- (M)
    (hs : qabs (a * s - q) ≤ u * qabs (a * s))           -- (M)
    (hρ : qabs (r - w) ≤ ρ) (hρT : ρ ≤ u * T) :
    qabs (a * (s - B)) ≤ (n + 4) * (u * T) := by
  have hS : 0 ≤ qabs (a * s) := (le_qabs (a * s)).2.2
  have hT0 : 0 ≤ T := by grind
  have hv : 0 ≤ u * T := Rat.mul_nonneg hu hT0
  -- `u ≤ 1/1000`, `n·u ≤ 1/1000`
  have hnu0 : 0 ≤ (n - 1) * u := Rat.mul_nonneg (by grind) hu
  have hnnu : 0 ≤ (n - 1) * (n * u) := Rat.mul_nonneg (by grind) (Rat.mul_nonneg (by grind) hu)
  have hnu : n * u ≤ 1 / 1000 := by grind
  have hu1 : u ≤ 1 / 1000 := by grind
  -- `γ_(n−1) ≤ (n − 1)·u + 2·((n − 1)·u)²`, and the square is at most `u/1000`
  have hg2 := (gamma_second_order ((n - 1) * u) g hnu0 (by grind) hg).2
  have hsq : ((n - 1) * u) * ((n - 1) * u) ≤ 1 / 1000 * u := by
    have a1 : 0 ≤ (1 / 1000 - n * n * u) * u := Rat.mul_nonneg (by grind) hu
    have a2 : 0 ≤ ((2 * n - 1) * u) * u := Rat.mul_nonneg (Rat.mul_nonneg (by grind) hu) hu
    grind
  have hgrest : g * rest ≤ ((n - 1) * u + 2 / 1000 * u) * rest := by
    have a1 : 0 ≤ ((n - 1) * u + 2 / 1000 * u - g) * rest := Rat.mul_nonneg (by grind) hrest
    grind
  -- sizes of the computed numbers
  have bq := qabs_bounds hq
  have bs := qabs_bounds hs
  have bp := qabs_bounds hp
  have bw := qabs_bounds hw
  have bρ := qabs_bounds hρ
  have br := qabs_bounds hr
  have bsum := qabs_bounds hsum
  have asx := le_qabs (a * s)
  have hQ : qabs q ≤ qabs (a * s) + u * qabs (a * s) := qabs_le (by grind) (by grind)
  have hW : qabs w ≤ rest + ρ := qabs_le (by grind) (by grind)
  have hP : qabs (a * B) ≤ qabs (a * s) + qabs (a * (s - B)) := by
    have e := le_qabs (a * (s - B))
    exact qabs_le (by grind) (by grind)
  have uQ : u * qabs q ≤ u * qabs (a * s) + 1 / 1000 * (u * qabs (a * s)) := by
    have a1 : 0 ≤ u * (qabs (a * s) + u * qabs (a * s) - qabs q) := Rat.mul_nonneg hu (by grind)
    have a2 : 0 ≤ (1 / 1000 - u) * (u * qabs (a * s)) := Rat.mul_nonneg (by grind) (Rat.mul_nonneg hu hS)
    grind
  have uW : u * qabs w ≤ u * rest + 1 / 1000 * (u * T) := by
    have a1 : 0 ≤ u * (rest + ρ - qabs w) := Rat.mul_nonneg hu (by grind)
    have a2 : 0 ≤ u * (u * T - ρ) := Rat.mul_nonneg hu (by grind)
    have a3 : 0 ≤ (1 / 1000 - u) * (u * T) := Rat.mul_nonneg (by grind) hv
    grind
  have hE0 : 0 ≤ qabs (a * (s - B)) := (le_qabs (a * (s - B))).2.2
  have uP : u * qabs (a * B) ≤ u * qabs (a * s) + u * qabs (a * (s - B)) := by
    have a1 : 0 ≤ u * (qabs (a * s) + qabs (a * (s - B)) - qabs (a * B)) := Rat.mul_nonneg hu (by grind)
    grind
  -- the five errors in one
  have hE : qabs (a * (s - B)) ≤
      u * qabs (a * s) + u * qabs q + u * qabs w + u * qabs (a * B) + ρ + g * rest :=
    qabs_le (by grind) (by grind)
  have huT : u * T = u * rest + u * qabs (a * s) := by rw [hT]; grind
  have hurest : 0 ≤ u * rest := Rat.mul_nonneg hu hrest
  have huS : 0 ≤ u * qabs (a * s) := Rat.mul_nonneg hu hS
  have hnrest : 0 ≤ (n - 1) * (u * qabs (a * s)) := Rat.mul_nonneg (by grind) huS
  -- `(1 − u)·E ≤ (n + 3.01)·u·T`
  have hfirst : (1 - u) * qabs (a * (s - B)) ≤ (n + 301 / 100) * (u * T) := by
    have e1 : (1 - u) * qabs (a * (s - B)) = qabs (a * (s - B)) - u * qabs (a * (s - B)) := by
      grind
    have e2 : (n + 301 / 100) * (u * T) =
        n * (u * rest) + n * (u * qabs (a * s)) + 301 / 100 * (u * rest) + 301 / 100 * (u * qabs (a * s)) := by
      rw [huT, Rat.add_mul, Rat.mul_add, Rat.mul_add]; grind
    have e3 : ((n - 1) * u + 2 / 1000 * u) * rest = n * (u * rest) - u * rest + 2 / 1000 * (u * rest) := by grind
    have e4 : (n - 1) * (u * qabs (a * s)) = n * (u * qabs (a * s)) - u * qabs (a * s) := by grind
    rw [e1, e2]
    rw [e3] at hgrest
    rw [e4] at hnrest
    exact six_errors hE uQ uW uP hρT hgrest huT hurest huS (by grind)
  -- and `(n + 3.01) ≤ (n + 4)·(1 − u)`
  have hroom : 0 ≤ ((n + 4) * (1 - u) - (n + 301 / 100)) * (u * T) := Rat.mul_nonneg (by grind) hv
  have hlast : 0 ≤ (1 - u) * ((n + 4) * (u * T) - qabs (a * (s - B))) := by
    have e5 : (1 - u) * ((n + 4) * (u * T) - qabs (a * (s - B))) =
        (((n + 4) * (1 - u) - (n + 301 / 100)) * (u * T)) +
          ((n + 301 / 100) * (u * T) - (1 - u) * qabs (a * (s - B))) := by grind
    rw [e5]
    exact Rat.add_nonneg hroom (by grind)
  generalize qabs (a * (s - B)) = E at hlast ⊢
  generalize (n + 4) * (u * T) = L at hlast ⊢
  by_cases h : E ≤ L
  · exact h
  · have h1 : 0 ≤ (1 / 2 - u) * (E - L) := Rat.mul_nonneg (by grind) (by grind)
    grind

/-- **Q3 (REFUTED: "such a slack is within `1e-7` of its bound").** The numbers of the review's
seed 36: a row of terms of 1e9, 7 entries, the slack's entry 1: `2⁻²²` off its bound is one
rounding of the row, within Q2's allowance and beyond `1e-7`. -/
theorem the_tolerance_does_not_cover_it :
    ¬ ∀ (u n T off : Rat), u = 1 / 9007199254740992 → n = 7 → T = 2000000000 →
        off ≤ (n + 4) * (u * T) → off ≤ 1 / 10000000 := by
  intro h
  have := h (1 / 9007199254740992) 7 2000000000 (1 / 4194304) rfl rfl rfl (by grind)
  grind

/-! ## D. A dual that comes back as a quotient -/

/-- The reduced cost `d_j = c_j − Σ_i a_ij·y_i`. -/
def rc {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) (j : Fin n) : Rat :=
  c j - sumN m (fun i => A i j * y i)

/-- `y` with the dual of row `i` taken off it. -/
def without {m : Nat} (y : Fin m → Rat) (i : Fin m) : Fin m → Rat := fun k => if k = i then 0 else y k

/-- **D1.** The dual of row `i` set to 0 moves the reduced cost of every column by `a_ij·y_i`; the
other rows keep their duals. -/
theorem dual_taken_off_its_row {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (i : Fin m) :
    (∀ j, rc A c (without y i) j = rc A c y j + A i j * y i) ∧ without y i i = 0 ∧
      ∀ k, k ≠ i → without y i k = y k := by
  refine ⟨?_, by simp [without], fun k hk => by simp [without, hk]⟩
  intro j
  have h := sumN_one_changed m (fun k => A k j * y k) (fun k => A k j * without y i k) i
    (fun k hk => by simp [without, hk])
  have h0 : A i j * without y i i = 0 := by simp [without]
  simp only [h0] at h
  unfold rc
  grind

/-- **D2.** A dual `δ/a_ij` that took the whole reduced cost of column `j` gives it back. -/
theorem the_claim_goes_back {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat)
    (i : Fin m) (j : Fin n) (δ : Rat) (ha : A i j ≠ 0) (hy : y i = δ / A i j) (h0 : rc A c y j = 0) :
    rc A c (without y i) j = δ := by
  rw [(dual_taken_off_its_row A c y i).1 j, h0, hy]
  have : A i j * (δ / A i j) = δ := by
    rw [Rat.div_def, ← Rat.mul_assoc, Rat.mul_comm (A i j) δ, Rat.mul_assoc, Rat.mul_inv_cancel _ ha]
    grind
  grind

/-- **D3.** A slack of the same row, without a cost and with that entry alone, had the reduced cost
`−a_is·y_i` and has 0 once the dual is taken off the row. -/
theorem a_slack_of_the_row_goes_back {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat)
    (y : Fin m → Rat) (i : Fin m) (s : Fin n) (h : rc A c y s = -(A i s * y i)) :
    rc A c (without y i) s = 0 := by
  rw [(dual_taken_off_its_row A c y i).1 s, h]; grind

/-- **D4.** What the pair is off in the objective: the same number on the row and on the column. -/
theorem the_claim_costs_the_same (δ a x f : Rat) (ha : a ≠ 0) :
    δ / a * (a * x - f) = δ * (x - f / a) := by
  have e : a * a⁻¹ = 1 := Rat.mul_inv_cancel a ha
  rw [Rat.div_def, Rat.div_def]
  have h1 : δ * a⁻¹ * (a * x - f) = δ * ((a * a⁻¹) * x) - δ * (f * a⁻¹) := by grind
  rw [h1, e]; grind

/-- **D5 (REFUTED: "a dual from a reduced cost within the tolerance is within the tolerance").**
The numbers of the review: `1e-11` over the entry `1e-6`. -/
theorem a_claim_from_within_the_tolerance :
    ¬ ∀ (δ a τ : Rat), 0 < a → 0 < τ → qabs δ ≤ τ → qabs (δ / a) ≤ τ := by
  intro h
  have h1 := h (-1 / 100000000000) (1 / 1000000) (1 / 10000000) (by grind) (by grind) (by unfold qabs; grind)
  have e : (-1 / 100000000000 : Rat) / (1 / 1000000) = -1 / 100000 := by grind
  rw [e] at h1
  unfold qabs at h1
  grind

/-- **D6.** `δ` is the reduced cost column `j` has without the dual of row `i`. The dual `δ/a_ij` leaves
the column no larger a reduced cost than it had, the same dual with its sign turned a larger one. -/
theorem a_claim_takes_the_cost_off_its_column {m n : Nat} (A : Fin m → Fin n → Rat) (c : Fin n → Rat)
    (y : Fin m → Rat) (i : Fin m) (j : Fin n) (δ : Rat) (ha : A i j ≠ 0) (hδ : δ ≠ 0)
    (h0 : rc A c (without y i) j = δ) :
    (y i = δ / A i j → qabs (rc A c y j) ≤ qabs (rc A c (without y i) j)) ∧
      (y i = -(δ / A i j) → qabs (rc A c (without y i) j) < qabs (rc A c y j)) := by
  have e : A i j * (δ / A i j) = δ := by
    rw [Rat.div_def, ← Rat.mul_assoc, Rat.mul_comm (A i j) δ, Rat.mul_assoc, Rat.mul_inv_cancel _ ha]
    grind
  have h := (dual_taken_off_its_row A c y i).1 j
  rw [h0] at h ⊢
  constructor
  · intro hy
    rw [hy, e] at h
    have h1 : rc A c y j = 0 := by grind
    rw [h1]; unfold qabs; grind
  · intro hy
    have e' : A i j * -(δ / A i j) = -δ := by rw [Rat.mul_neg, e]
    rw [hy, e'] at h
    have h1 : rc A c y j = 2 * δ := by grind
    rw [h1]; unfold qabs; grind

/-! ## G. What a reduced answer that misses may excuse -/

/-- **G1.** `after`, what the postsolved answer violates, is at most `carried`, what the reduced
answer violates, and `added`, what the postsolve did. Then a violation of more than `carried + τ`
has more than `τ` from the postsolve, and one of a postsolve that added at most `τ` is excused. -/
theorem beyond_the_carried_part (after carried added τ : Rat) (h : after ≤ carried + added) :
    (carried + τ < after → τ < added) ∧ (added ≤ τ → after ≤ carried + τ) := by
  constructor <;> intro h1 <;> grind

/-- **G2 (REFUTED: "an answer whose reduced answer violates needs no repair").** The numbers of
the review: 5e-7 carried, a restored dual of the wrong sign by 1/2. -/
theorem a_small_miss_excuses_a_large_one :
    ¬ ∀ (after carried added τ : Rat), after ≤ carried + added → 0 < τ → τ < carried → added ≤ τ := by
  intro h
  have := h (5 / 10000000 + 1 / 2) (5 / 10000000) (1 / 2) (1 / 10000000) (by grind) (by grind) (by grind)
  grind

/-! ## N. Near, with the basis test -/

/-- The basis test of one column or row: its reduced cost, of size `d`, is within `k` times its limit
`τd·D`, or its value is within `k` times its allowance `τp·P`, and the rounding `R` of Q2, of the
bound the sign names (`gap` away). -/
def offBoundHolds (k τd τp d D gap P R : Rat) : Prop := d ≤ k * (τd * D) ∨ gap ≤ k * (τp * P) + R

/-- **N1.** Asked at `K` times both tolerances it is the test at `K`. -/
theorem off_bound_near_iff (K τd τp d D gap P R : Rat) :
    offBoundHolds K τd τp d D gap P R ↔ offBoundHolds 1 (K * τd) (K * τp) d D gap P R := by
  unfold offBoundHolds
  have e1 : 1 * (K * τd * D) = K * (τd * D) := by grind
  have e2 : 1 * (K * τp * P) = K * (τp * P) := by grind
  rw [e1, e2]

/-- **N2.** A pair that holds is near. -/
theorem off_bound_clean_near (K τd τp d D gap P R : Rat) (hK : 1 ≤ K) (h1 : 0 ≤ τd * D) (h2 : 0 ≤ τp * P)
    (h : offBoundHolds 1 τd τp d D gap P R) : offBoundHolds K τd τp d D gap P R := by
  unfold offBoundHolds at *
  have a1 : 0 ≤ (K - 1) * (τd * D) := Rat.mul_nonneg (by grind) h1
  have a2 : 0 ≤ (K - 1) * (τp * P) := Rat.mul_nonneg (by grind) h2
  cases h with
  | inl h => left; grind
  | inr h => right; grind

end PostsolveQuotients

#print axioms PostsolveQuotients.another_row_moves
#print axioms PostsolveQuotients.slack_off_by_the_rounding
#print axioms PostsolveQuotients.the_tolerance_does_not_cover_it
#print axioms PostsolveQuotients.dual_taken_off_its_row
#print axioms PostsolveQuotients.the_claim_goes_back
#print axioms PostsolveQuotients.a_slack_of_the_row_goes_back
#print axioms PostsolveQuotients.the_claim_costs_the_same
#print axioms PostsolveQuotients.a_claim_from_within_the_tolerance
#print axioms PostsolveQuotients.a_claim_takes_the_cost_off_its_column
#print axioms PostsolveQuotients.beyond_the_carried_part
#print axioms PostsolveQuotients.a_small_miss_excuses_a_large_one
#print axioms PostsolveQuotients.off_bound_near_iff
#print axioms PostsolveQuotients.off_bound_clean_near
