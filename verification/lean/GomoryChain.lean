/-
  GomoryChain.lean — three claims of the Gomory-cut code that were made only in prose
  (rows CUT-06.3 to CUT-06.5 of SPECIFICATION-v0.2.md; `Substitution.payFreeColumns`,
  `Substitution.pay(column:by:to:lp:)` and `GomoryCuts.gomoryCut` in GomoryCuts.swift).

  * H1: a pay charges the other columns and the constant with a computed Δ̂ ≥ Δ and products
    and sums rounded upward; any charge at least Δ̂·|a_j| keeps the error bound.
  * H2: several pays in turn, by induction over the list of pays: the last cut holds where the
    first one and the sides used hold; the stored numbers keep bounding the exact ones; a
    paid column stays exact when no later row has an entry on it (the rule of R7).
  * H3: the chain from the row to the cut returned: G4 (the cut on the shifted variables),
    F3a (the substitution, an identity), the pays (H2), the weakening (F4c), the cleaning (A4d)
    and the relaxation of §6.7, composed at one point.

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  Copied, with their
  proofs: `qabs` and helpers, `lsum` and helpers, `R4_other_column` (GomoryFreeColumn.lean),
  `moved_up`, `moved_down`, `F4a_lower_rounded`, `F4b_upper_rounded` (GomorySubstitution.lean).
  `F4c_all_columns_rounded` and `A4d_cleaned` are restated over a list of column indices
  instead of a list of records (same hypotheses, same conclusion; proved again here).  G4 and
  F3a enter H3 as hypotheses that are their conclusions, as the doc comment of H3 says.
  Check with:  lean GomoryChain.lean
-/

namespace GomoryChain

/-! # Copied -/

/-! ## Absolute value (GomoryFreeColumn.lean) -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind
theorem qabs_of_nonneg {x : Rat} (h : 0 ≤ x) : qabs x = x := by unfold qabs; split <;> grind
theorem qabs_of_nonpos {x : Rat} (h : x ≤ 0) : qabs x = -x := by unfold qabs; split <;> grind
theorem qabs_le_elim {x V : Rat} (h : qabs x ≤ V) : -V ≤ x ∧ x ≤ V := by
  unfold qabs at h; split at h <;> grind
theorem qabs_add_le (x y : Rat) : qabs (x + y) ≤ qabs x + qabs y := by
  unfold qabs; split <;> split <;> split <;> grind
theorem qabs_mul (x y : Rat) : qabs (x * y) = qabs x * qabs y := by
  by_cases hx : 0 ≤ x <;> by_cases hy : 0 ≤ y
  · rw [qabs_of_nonneg (Rat.mul_nonneg hx hy), qabs_of_nonneg hx, qabs_of_nonneg hy]
  · have h := Rat.mul_nonneg hx (show 0 ≤ -y by grind)
    rw [qabs_of_nonpos (show x * y ≤ 0 by grind), qabs_of_nonneg hx,
      qabs_of_nonpos (show y ≤ 0 by grind)]
    grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) hy
    rw [qabs_of_nonpos (show x * y ≤ 0 by grind), qabs_of_nonneg hy,
      qabs_of_nonpos (show x ≤ 0 by grind)]
    grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) (show 0 ≤ -y by grind)
    rw [qabs_of_nonneg (show 0 ≤ x * y by grind), qabs_of_nonpos (show x ≤ 0 by grind),
      qabs_of_nonpos (show y ≤ 0 by grind)]
    grind

theorem qabs_side {σ : Rat} (hσ : σ = 1 ∨ σ = -1) : qabs σ = 1 := by
  rcases hσ with h | h <;> subst h <;> decide +kernel

theorem qabs_side_mul {σ : Rat} (hσ : σ = 1 ∨ σ = -1) (a : Rat) : qabs (σ * a) = qabs a := by
  rw [qabs_mul, qabs_side hσ]; grind

/-- **R4 (GomoryFreeColumn.lean, copied).** For `0 ≤ δ ≤ Δ`, `σ = ±1`, `|c_j − ĉ_j| ≤ E_j`:
`|(c_j + δσa_j) − ĉ_j| ≤ E_j + Δ·|a_j|`. -/
theorem R4_other_column (cj chat E aj σ δ Δ : Rat) (hσ : σ = 1 ∨ σ = -1)
    (hd0 : 0 ≤ δ) (hdΔ : δ ≤ Δ) (hE : qabs (cj - chat) ≤ E) :
    qabs ((cj + δ * σ * aj) - chat) ≤ E + Δ * qabs aj := by
  have h1 := qabs_add_le (cj - chat) (δ * σ * aj)
  have h2 : qabs (δ * σ * aj) = δ * qabs aj := by
    rw [show δ * σ * aj = δ * (σ * aj) by grind, qabs_mul, qabs_side_mul hσ,
      qabs_of_nonneg hd0]
  have h3 := Rat.mul_le_mul_of_nonneg_right hdΔ (qabs_nonneg aj)
  rw [show cj - chat + δ * σ * aj = cj + δ * σ * aj - chat by grind] at h1
  grind

/-! ## `if` -/

theorem ifPos {c : Prop} [Decidable c] {α : Type} {t e : α} (hc : c) :
    (if c then t else e) = t := by simp [hc]

theorem ifNeg {c : Prop} [Decidable c] {α : Type} {t e : α} (hc : ¬c) :
    (if c then t else e) = e := by simp [hc]

/-! ## Sums over lists -/

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

theorem lsum_le {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), (∀ x ∈ xs, f x ≤ g x) → lsum xs f ≤ lsum xs g
  | [], _ => by simp only [lsum]; exact Rat.le_refl
  | x :: xs, h => by
    simp only [lsum]
    have h1 := h x (List.mem_cons_self ..)
    have h2 := lsum_le f g xs (fun y hy => h y (List.mem_cons_of_mem _ hy))
    grind

theorem lsum_sub {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x - g x) = lsum xs f - lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_sub f g xs]; grind

theorem lsum_add {α : Type} (f g : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => f x + g x) = lsum xs f + lsum xs g
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_add f g xs]; grind

theorem lsum_mul_left {α : Type} (k : Rat) (f : α → Rat) :
    ∀ (xs : List α), lsum xs (fun x => k * f x) = k * lsum xs f
  | [] => by simp only [lsum]; grind
  | x :: xs => by simp only [lsum]; rw [lsum_mul_left k f xs]; grind

/-- `Σ_j (c_j + k·a_j)·x_j = Σ_j c_j·x_j + k·Σ_j a_j·x_j`. -/
theorem lsum_add_row (cols : List Nat) (c a x : Nat → Rat) (k : Rat) :
    lsum cols (fun j => (c j + k * a j) * x j) =
      lsum cols (fun j => c j * x j) + k * lsum cols (fun j => a j * x j) := by
  have e : (fun j => (c j + k * a j) * x j) = (fun j => c j * x j + k * (a j * x j)) := by
    funext j; grind
  rw [e, lsum_add (fun j => c j * x j) (fun j => k * (a j * x j)),
    lsum_mul_left k (fun j => a j * x j)]

/-! ## F4a, F4b (GomorySubstitution.lean, copied) -/

theorem moved_up (d x l : Rat) (hd : 0 ≤ d) (hx : l ≤ x) : -(d * max 0 (-l)) ≤ d * x := by
  have h1 := Rat.mul_nonneg hd (show 0 ≤ x - l by grind)
  rw [Rat.max_def]
  split
  · have h2 := Rat.mul_nonneg hd (show 0 ≤ -l by grind); grind
  · have h2 := Rat.mul_nonneg hd (show 0 ≤ l by grind); grind

theorem moved_down (d x u : Rat) (hd : 0 ≤ d) (hx : x ≤ u) : -(d * max 0 u) ≤ -(d * x) := by
  have h1 := Rat.mul_nonneg hd (show 0 ≤ u - x by grind)
  rw [Rat.max_def]
  split
  · grind
  · have h2 := Rat.mul_nonneg hd (show 0 ≤ -u by grind); grind

/-- **F4a, general form** (GomorySubstitution.lean). -/
theorem F4a_lower_rounded (R c chat E c' x l L : Rat) (hE : qabs (c - chat) ≤ E)
    (hc' : chat + E ≤ c') (hx : l ≤ x) (hcut : L ≤ R + c * x) :
    L - (c' - chat + E) * max 0 (-l) ≤ R + c' * x := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hE
  have hm : 0 ≤ max 0 (-l) := by rw [Rat.max_def]; split <;> grind
  have h1 := moved_up (c' - c) x l (by grind) hx
  have h2 := Rat.mul_le_mul_of_nonneg_right (show c' - c ≤ c' - chat + E by grind) hm
  have h3 : (c' - c) * x = c' * x - c * x := by grind
  grind

/-- **F4b, general form** (GomorySubstitution.lean). -/
theorem F4b_upper_rounded (R c chat E c' x u L : Rat) (hE : qabs (c - chat) ≤ E)
    (hc' : c' ≤ chat - E) (hx : x ≤ u) (hcut : L ≤ R + c * x) :
    L - (chat + E - c') * max 0 u ≤ R + c' * x := by
  obtain ⟨e1, e2⟩ := qabs_le_elim hE
  have hm : 0 ≤ max 0 u := by rw [Rat.max_def]; split <;> grind
  have h1 := moved_down (c - c') x u (by grind) hx
  have h2 := Rat.mul_le_mul_of_nonneg_right (show c - c' ≤ chat + E - c' by grind) hm
  have h3 : (c - c') * x = c * x - c' * x := by grind
  grind

/-! # H1: a larger multiplier still bounds -/

/-- **H1 (a larger multiplier still bounds).** One pay (R10) adds `δ·σ·a_j` to another
column's exact coefficient and `δ·σ·b` to the constant, with `0 ≤ δ ≤ Δ` and `σ = ±1`.  The
code knows neither `δ` nor `Δ`: it charges with a `Δ̂ ≥ Δ` (the distance, the sum and the
quotient rounded upward), each product and sum again rounded upward, i.e. with any booked
`e_j ≥ Δ̂·|a_j|` and `e ≥ Δ̂·|b|`.  Then `|c_j − ĉ_j| ≤ E_j` gives
`|(c_j + δσa_j) − ĉ_j| ≤ E_j + e_j`, and `|C − Ĉ| ≤ E_C` gives `|(C + δσb) − Ĉ| ≤ E_C + e`. -/
theorem H1_larger_multiplier_still_bounds (σ δ Δ Δhat : Rat) (hσ : σ = 1 ∨ σ = -1)
    (hd0 : 0 ≤ δ) (hdΔ : δ ≤ Δ) (hΔ : Δ ≤ Δhat) :
    (∀ cj chatj Ej aj ej : Rat, Δhat * qabs aj ≤ ej → qabs (cj - chatj) ≤ Ej →
      qabs ((cj + δ * σ * aj) - chatj) ≤ Ej + ej) ∧
    (∀ C Chat EC b eb : Rat, Δhat * qabs b ≤ eb → qabs (C - Chat) ≤ EC →
      qabs ((C + δ * σ * b) - Chat) ≤ EC + eb) := by
  have hdh : δ ≤ Δhat := Rat.le_trans hdΔ hΔ
  constructor
  · intro cj chatj Ej aj ej he hE
    have := R4_other_column cj chatj Ej aj σ δ Δhat hσ hd0 hdh hE
    grind
  · intro C Chat EC b eb he hE
    have := R4_other_column C Chat EC b σ δ Δhat hσ hd0 hdh hE
    grind

/-! # H2: pays in sequence -/

/-- One pay: the column `k` paid, the side `σ = ±1` of a row `a` (a coefficient per column)
with right-hand side `b`, the multiplier `δ`, the stored `target` for column `k`, the charges
`e j` booked on the other columns and `eC` on the constant. -/
structure Pay where
  k : Nat
  σ : Rat
  a : Nat → Rat
  b : Rat
  δ : Rat
  target : Rat
  e : Nat → Rat
  eC : Rat

/-- The exact coefficients after one pay: `c_j + δ·σ·a_j`. -/
def applyPay (c : Nat → Rat) (p : Pay) : Nat → Rat := fun j => c j + p.δ * p.σ * p.a j

/-- The exact coefficients after the pays, in turn. -/
def exactAfter : (Nat → Rat) → List Pay → Nat → Rat
  | c, [] => c
  | c, p :: ps => exactAfter (applyPay c p) ps

/-- The exact right-hand side after the pays: `L + δ·σ·b`, in turn. -/
def rhsAfter : Rat → List Pay → Rat
  | L, [] => L
  | L, p :: ps => rhsAfter (L + p.δ * p.σ * p.b) ps

/-- The stored coefficients after the pays: column `k` of a pay gets its `target`; the others
are kept. -/
def storedC : (Nat → Rat) → List Pay → Nat → Rat
  | chat, [] => chat
  | chat, p :: ps => storedC (fun j => if j = p.k then p.target else chat j) ps

/-- The stored errors after the pays: column `k` of a pay gets `0`; the others grow by the
charge booked. -/
def storedE : (Nat → Rat) → List Pay → Nat → Rat
  | E, [] => E
  | E, p :: ps => storedE (fun j => if j = p.k then 0 else E j + p.e j) ps

/-- The stored error of the right-hand side after the pays. -/
def errAfter : Rat → List Pay → Rat
  | EL, [] => EL
  | EL, p :: ps => errAfter (EL + p.eC) ps

/-- What each pay must satisfy in its turn, with `c` the exact coefficients at that moment
(after the pays before it): `σ = ±1`, `δ ≥ 0`, (i) `c_k + δ·σ·a_k = target`, (ii) every other
column booked `e_j ≥ δ·|a_j|` and the constant `eC ≥ δ·|b|`. -/
def Good : (Nat → Rat) → List Pay → Prop
  | _, [] => True
  | c, p :: ps =>
    ((p.σ = 1 ∨ p.σ = -1) ∧ 0 ≤ p.δ ∧ c p.k + p.δ * p.σ * p.a p.k = p.target ∧
      (∀ j, j ≠ p.k → p.δ * qabs (p.a j) ≤ p.e j) ∧ p.δ * qabs p.b ≤ p.eC) ∧
    Good (applyPay c p) ps

/-- The rule of R7: no later pay's row has a non-zero entry on a column paid earlier, and
none books a charge on it (the code charges only the entries that are not 0). -/
def NoLater : List Pay → Prop
  | [] => True
  | p :: ps => (∀ q ∈ ps, q.a p.k = 0 ∧ q.e p.k = 0) ∧ NoLater ps

theorem exactAfter_closed : ∀ (ps : List Pay) (c : Nat → Rat) (j : Nat),
    exactAfter c ps j = c j + lsum ps (fun p => p.δ * p.σ * p.a j)
  | [], c, j => by simp only [exactAfter, lsum]; grind
  | p :: ps, c, j => by
    simp only [exactAfter, lsum]
    rw [exactAfter_closed ps (applyPay c p) j]
    simp only [applyPay]; grind

theorem rhsAfter_closed : ∀ (ps : List Pay) (L : Rat),
    rhsAfter L ps = L + lsum ps (fun p => p.δ * p.σ * p.b)
  | [], L => by simp only [rhsAfter, lsum]; grind
  | p :: ps, L => by
    simp only [rhsAfter, lsum]
    rw [rhsAfter_closed ps]; grind

/-- H2 (a), by induction: validity of the last cut. -/
theorem H2a (cols : List Nat) (x : Nat → Rat) :
    ∀ (ps : List Pay) (c : Nat → Rat) (L : Rat), Good c ps →
      L ≤ lsum cols (fun j => c j * x j) →
      (∀ p ∈ ps, 0 ≤ p.σ * (lsum cols (fun j => p.a j * x j) - p.b)) →
      rhsAfter L ps ≤ lsum cols (fun j => exactAfter c ps j * x j)
  | [], c, L, _, hcut, _ => by simp only [rhsAfter, exactAfter]; exact hcut
  | p :: ps, c, L, hg, hcut, hs => by
    simp only [rhsAfter, exactAfter]
    obtain ⟨⟨_, hd, _⟩, hg'⟩ := hg
    apply H2a cols x ps (applyPay c p) (L + p.δ * p.σ * p.b) hg'
    · have e := lsum_add_row cols c p.a x (p.δ * p.σ)
      have e2 : (fun j => applyPay c p j * x j) = (fun j => (c j + p.δ * p.σ * p.a j) * x j) := by
        funext j; simp only [applyPay]
      rw [e2, e]
      have hside := hs p (List.mem_cons_self ..)
      have := Rat.mul_nonneg hd hside
      grind
    · exact fun q hq => hs q (List.mem_cons_of_mem _ hq)

/-- H2 (b), by induction: the stored numbers keep bounding the exact ones. -/
theorem H2b : ∀ (ps : List Pay) (c chat E : Nat → Rat) (L Lhat EL : Rat), Good c ps →
    (∀ j, qabs (c j - chat j) ≤ E j) → qabs (L - Lhat) ≤ EL →
    (∀ j, qabs (exactAfter c ps j - storedC chat ps j) ≤ storedE E ps j) ∧
      qabs (rhsAfter L ps - Lhat) ≤ errAfter EL ps
  | [], c, chat, E, L, Lhat, EL, _, hE, hL => by
    simp only [exactAfter, storedC, storedE, rhsAfter, errAfter]; exact ⟨hE, hL⟩
  | p :: ps, c, chat, E, L, Lhat, EL, hg, hE, hL => by
    simp only [exactAfter, storedC, storedE, rhsAfter, errAfter]
    obtain ⟨⟨hσ, hd, hi, hii, hC⟩, hg'⟩ := hg
    apply H2b ps (applyPay c p) _ _ (L + p.δ * p.σ * p.b) Lhat (EL + p.eC) hg'
    · intro j
      by_cases hj : j = p.k
      · subst hj
        simp only [applyPay, ↓reduceIte]
        rw [hi, show p.target - p.target = 0 by grind, qabs_of_nonneg Rat.le_refl]
        exact Rat.le_refl
      · simp only [applyPay]
        rw [ifNeg hj]
        have := R4_other_column (c j) (chat j) (E j) (p.a j) p.σ p.δ p.δ hσ hd Rat.le_refl (hE j)
        have := hii j hj
        grind
    · have := R4_other_column L Lhat EL p.b p.σ p.δ p.δ hσ hd Rat.le_refl hL
      grind

/-- A column exact and stored with error 0 stays so through pays whose rows have a zero on it
and that book no charge on it (R7). -/
theorem stays_exact (j : Nat) : ∀ (ps : List Pay) (c chat E : Nat → Rat), Good c ps →
    (∀ q ∈ ps, q.a j = 0 ∧ q.e j = 0) → chat j = c j → E j = 0 →
    exactAfter c ps j = c j ∧ storedC chat ps j = c j ∧ storedE E ps j = 0
  | [], c, chat, E, _, _, hc, hE => by
    exact ⟨rfl, hc, hE⟩
  | q :: ps, c, chat, E, hg, hz, hc, hE => by
    simp only [exactAfter, storedC, storedE]
    obtain ⟨⟨_, _, hi, _, _⟩, hg'⟩ := hg
    obtain ⟨ha, he⟩ := hz q (List.mem_cons_self ..)
    have hcj : applyPay c q j = c j := by simp only [applyPay]; rw [ha]; grind
    have h := stays_exact j ps (applyPay c q) (fun i => if i = q.k then q.target else chat i)
      (fun i => if i = q.k then 0 else E i + q.e i) hg' (fun r hr => hz r (List.mem_cons_of_mem _ hr))
      (show (if j = q.k then q.target else chat j) = applyPay c q j by
        rw [hcj]
        by_cases hj : j = q.k
        · subst hj; rw [ifPos rfl, ← hi, ha]; grind
        · rw [ifNeg hj]; exact hc)
      (show (if j = q.k then 0 else E j + q.e j) = 0 by
        by_cases hj : j = q.k
        · rw [ifPos hj]
        · rw [ifNeg hj, hE, he]; grind)
    rw [hcj] at h
    exact h

/-- H2 (c), by induction: a paid column ends exact on its target with error 0. -/
theorem H2c : ∀ (ps : List Pay) (c chat E : Nat → Rat), Good c ps → NoLater ps →
    ∀ p ∈ ps, exactAfter c ps p.k = p.target ∧ storedC chat ps p.k = p.target ∧
      storedE E ps p.k = 0
  | [], _, _, _, _, _, p, hp => by simp at hp
  | p :: ps, c, chat, E, hg, hn, q, hq => by
    simp only [exactAfter, storedC, storedE]
    obtain ⟨⟨_, _, hi, _, _⟩, hg'⟩ := hg
    obtain ⟨hz, hn'⟩ := hn
    rcases List.mem_cons.mp hq with h | h
    · subst h
      have hck : applyPay c q q.k = q.target := by simp only [applyPay]; exact hi
      have := stays_exact q.k ps (applyPay c q) (fun i => if i = q.k then q.target else chat i)
        (fun i => if i = q.k then 0 else E i + q.e i) hg' hz
        (show (if q.k = q.k then q.target else chat q.k) = applyPay c q q.k by
          rw [ifPos rfl, hck])
        (show (if q.k = q.k then (0 : Rat) else E q.k + q.e q.k) = 0 by rw [ifPos rfl])
      rw [hck] at this
      exact this
    · exact H2c ps (applyPay c p) _ _ hg' hn' q h

/-- **H2 (pays in sequence).** Columns are natural numbers, the sums run over a list `cols`;
the pays `ps` are taken in turn, each with the exact coefficients `c` left by the pays before
it (`Good`).
* (a) Validity: at every point `x` where the first cut holds (`L ≤ Σ c_j·x_j`) and every side
  used holds (`0 ≤ σ_t·(Σ a^t_j·x_j − b_t)`), the last cut holds:
  `L + Σ_t δ_t·σ_t·b_t ≤ Σ_j (c_j + Σ_t δ_t·σ_t·a^t_j)·x_j`.
* (b) Bookkeeping: if `|c_j − ĉ_j| ≤ E_j` for every column and `|L − L̂| ≤ E_L` before the
  pays, then after them `|c′_j − ĉ′_j| ≤ E′_j` for every column and `|L′ − L̂| ≤ E′_L`, with
  the exact numbers after the pays (`exactAfter`, `rhsAfter`) and the stored ones updated as
  the code does (`storedC`: `target` on the paid column; `storedE`: 0 on it, `+ e_j` on the
  others; `errAfter`: `+ eC`).
* (c) A paid column stays exact: under the rule of R7 (`NoLater`), every paid column ends with
  exact coefficient = stored coefficient = its target, and stored error 0.
* (d) The closed forms: `exactAfter c ps j = c_j + Σ_t δ_t·σ_t·a^t_j`,
  `rhsAfter L ps = L + Σ_t δ_t·σ_t·b_t`.
Where the hypotheses come from.  `Good`'s (i) and the existence of each `δ_t ≥ 0` are
`R10_free_column_paid_by_a_row` (GomoryFreeColumn.lean) applied, in turn, to the exact
coefficients after the earlier pays and to the stored `(ĉ_k, E_k)` of that moment, which (b)
shows still bound them: R10 gives `δ = (c′ − c_k)/(σ·a_k)` with `0 ≤ δ ≤ Δ` and
`c_k + δσa_k = c′` (R1, R2, R3), and the code's `Δ̂` is `≥ Δ` because each of its operations
is rounded upward.  `Good`'s (ii), `e_j ≥ δ·|a_j|`, follows from the code's `e_j ≥ Δ̂·|a_j|`
and `δ ≤ Δ ≤ Δ̂`: that is H1 (the code charges `Δ̂·|a_j|` per entry, R13 for repeated
entries). -/
theorem H2_pays_in_sequence (cols : List Nat) (ps : List Pay) (c chat E : Nat → Rat)
    (L Lhat EL : Rat) (hg : Good c ps) :
    (∀ x : Nat → Rat, L ≤ lsum cols (fun j => c j * x j) →
      (∀ p ∈ ps, 0 ≤ p.σ * (lsum cols (fun j => p.a j * x j) - p.b)) →
      L + lsum ps (fun p => p.δ * p.σ * p.b) ≤
        lsum cols (fun j => (c j + lsum ps (fun p => p.δ * p.σ * p.a j)) * x j)) ∧
    ((∀ j, qabs (c j - chat j) ≤ E j) → qabs (L - Lhat) ≤ EL →
      (∀ j, qabs (exactAfter c ps j - storedC chat ps j) ≤ storedE E ps j) ∧
        qabs (rhsAfter L ps - Lhat) ≤ errAfter EL ps) ∧
    (NoLater ps → ∀ p ∈ ps, exactAfter c ps p.k = p.target ∧
      storedC chat ps p.k = p.target ∧ storedE E ps p.k = 0) ∧
    (∀ j, exactAfter c ps j = c j + lsum ps (fun p => p.δ * p.σ * p.a j)) ∧
    rhsAfter L ps = L + lsum ps (fun p => p.δ * p.σ * p.b) := by
  refine ⟨?_, fun hE hL => H2b ps c chat E L Lhat EL hg hE hL,
    fun hn => H2c ps c chat E hg hn, fun j => exactAfter_closed ps c j, rhsAfter_closed ps L⟩
  intro x hcut hs
  have h := H2a cols x ps c L hg hcut hs
  rw [rhsAfter_closed] at h
  have e : (fun j => exactAfter c ps j * x j) =
      (fun j => (c j + lsum ps (fun p => p.δ * p.σ * p.a j)) * x j) := by
    funext j; rw [exactAfter_closed]
  rw [e] at h
  exact h

/-! # H3: the chain to the cut returned -/

/-! ## F4c over column indices (GomorySubstitution.lean `F4c_all_columns_rounded`, restated) -/

/-- How the weakening moves a stored coefficient (`Move` of GomorySubstitution.lean). -/
inductive Move
  | keep
  | up (l : Rat)
  | down (u : Rat)

/-- The part of `SCol.OK` beyond `|c − ĉ| ≤ E`: `keep`: `E = 0`, `c′ = ĉ`; `up l`:
`c′ ≥ ĉ + E` and `x ≥ l` at the point; `down u`: `c′ ≤ ĉ − E` and `x ≤ u`. -/
def MoveOK (chat E c' x : Rat) : Move → Prop
  | .keep => E = 0 ∧ c' = chat
  | .up l => chat + E ≤ c' ∧ l ≤ x
  | .down u => c' ≤ chat - E ∧ x ≤ u

/-- `SCol.cost`. -/
def cost (chat E c' : Rat) : Move → Rat
  | .keep => 0
  | .up l => (c' - chat + E) * max 0 (-l)
  | .down u => (chat + E - c') * max 0 u

theorem col_move (c chat E c' x : Rat) (m : Move) (hE : qabs (c - chat) ≤ E)
    (hm : MoveOK chat E c' x m) : c * x - cost chat E c' m ≤ c' * x := by
  cases m with
  | keep =>
    simp only [MoveOK] at hm; simp only [cost]
    obtain ⟨e1, e2⟩ := qabs_le_elim hE
    have : c = c' := by grind
    rw [this]; grind
  | up l =>
    simp only [MoveOK] at hm; simp only [cost]
    have := F4a_lower_rounded 0 c chat E c' x l (c * x) hE hm.1 hm.2 (by grind)
    grind
  | down u =>
    simp only [MoveOK] at hm; simp only [cost]
    have := F4b_upper_rounded 0 c chat E c' x u (c * x) hE hm.1 hm.2 (by grind)
    grind

/-- **F4c over column indices** (`F4c_all_columns_rounded` of GomorySubstitution.lean, with
`cs : List SCol` replaced by `cols : List Nat` and the fields by functions; same proof). -/
theorem F4c_indexed (cols : List Nat) (c chat E c' x : Nat → Rat) (mv : Nat → Move)
    (L Lhat Ec D R' : Rat)
    (hok : ∀ j ∈ cols, qabs (c j - chat j) ≤ E j ∧ MoveOK (chat j) (E j) (c' j) (x j) (mv j))
    (hcut : L ≤ lsum cols (fun j => c j * x j)) (hL : qabs (L - Lhat) ≤ Ec) (hD : 0 ≤ D)
    (hR : R' ≤ Lhat - Ec - lsum cols (fun j => cost (chat j) (E j) (c' j) (mv j)) - D) :
    R' ≤ lsum cols (fun j => c' j * x j) := by
  have h1 := lsum_le (fun j => c j * x j - cost (chat j) (E j) (c' j) (mv j))
    (fun j => c' j * x j) cols
    (fun j hj => col_move (c j) (chat j) (E j) (c' j) (x j) (mv j) (hok j hj).1 (hok j hj).2)
  rw [lsum_sub] at h1
  obtain ⟨e1, e2⟩ := qabs_le_elim hL
  grind

/-! ## A4d over column indices (CutAccounting.lean `A4d_cleaned`, restated) -/

/-- A cleaning move (`Move` of CutAccounting.lean): keep; raise to `a′ ≥ a` at a lower bound
`l`; lower to `a′ ≤ a` at an upper bound `u` (a drop is a move to `a′ = 0`). -/
inductive CMove
  | keep
  | up (a' l : Rat)
  | down (a' u : Rat)

def newCoef (a : Rat) : CMove → Rat
  | .keep => a
  | .up a' _ => a'
  | .down a' _ => a'

/-- What the move adds to the right-hand side: `(a′ − a)·l` or `(a′ − a)·u`. -/
def shift (a : Rat) : CMove → Rat
  | .keep => 0
  | .up a' l => (a' - a) * l
  | .down a' u => (a' - a) * u

/-- The bound the move names holds at the point, and the move goes the right way. -/
def CMoveOK (a x : Rat) : CMove → Prop
  | .keep => True
  | .up a' l => a ≤ a' ∧ l ≤ x
  | .down a' u => a' ≤ a ∧ x ≤ u

theorem cmove_ok (a x : Rat) (m : CMove) (h : CMoveOK a x m) :
    a * x + shift a m ≤ newCoef a m * x := by
  cases m with
  | keep => simp only [shift, newCoef]; grind
  | up a' l =>
    simp only [CMoveOK] at h; simp only [shift, newCoef]
    have := Rat.mul_le_mul_of_nonneg_left h.2 (show 0 ≤ a' - a by grind)
    grind
  | down a' u =>
    simp only [CMoveOK] at h; simp only [shift, newCoef]
    have := Rat.mul_le_mul_of_nonneg_left h.2 (show 0 ≤ a - a' by grind)
    grind

/-- **A4d over column indices** (`A4d_cleaned` of CutAccounting.lean, with `cs : List CTerm`
replaced by `cols : List Nat`): wherever the cut before cleaning holds and the bounds the moves
name hold, the cleaned cut holds with any `L′ ≤ L + Σ shift`. -/
theorem A4d_indexed (cols : List Nat) (a x : Nat → Rat) (m : Nat → CMove) (L L' : Rat)
    (h : ∀ j ∈ cols, CMoveOK (a j) (x j) (m j)) (hcut : L ≤ lsum cols (fun j => a j * x j))
    (hL' : L' ≤ L + lsum cols (fun j => shift (a j) (m j))) :
    L' ≤ lsum cols (fun j => newCoef (a j) (m j) * x j) := by
  have h1 := lsum_le (fun j => a j * x j + shift (a j) (m j)) (fun j => newCoef (a j) (m j) * x j)
    cols (fun j hj => cmove_ok (a j) (x j) (m j) (h j hj))
  rw [lsum_add] at h1
  grind

/-! ## H3 -/

/-- **H3 (the cut returned holds).** The chain of `gomoryCut`, at one point `x` (a value per
structural column; `cols` the structural columns).  The point predicates: `InB x` — `x` is
within the bounds of `bounds` worked against (the n structural columns and, through the
logicals, the m rows); `Rows x` — the rows hold (the logicals equal the activities and are
within their bounds); `IntPt x` — the integer columns are integer.  What "holds" means at each
stage:
1. **G4** (`G4_relaxed_rhs` of GomoryUpward.lean): its hypotheses on the computed numbers
   (`Computed`, `|a − â| ≤ e`, `D`, `M`, `|β* − β̂| ≤ δ`, `δ/M ≤ S`, `Dr ≥ 0`) are about the
   row, not the point; its hypotheses on the point are `T0 x` (every shifted `t_j ≥ 0`),
   `TInt x` (every flagged `t_j` an integer) and `RowId x` (the tableau row
   `Σ a′_j·t_j + z = β*` with `z` an integer).  Its conclusion, `hG4`:
   `1 − S − Dr ≤ Gt x = Σ g_j·t_j(x)`.  The links to the point, stated openly as hypotheses:
   `hT0` (a `t_j` is measured from a bound of `bounds`, and a logical's from its row's bound),
   `hTint` (a term is flagged only when its column is integer AND its bound is an integer:
   `Shifted.Term.isInteger`), `hRowId` (the row is a row of the tableau; `z` collects the basic
   column and the integer columns without a bound, integer at an integer point).
2. **F3a** (`F3a_substitution_identity` of GomorySubstitution.lean), an identity at every `x`:
   `Gt x = Σ_j c⁰_j·x_j − C`, `hF3a`.  So `Σ c⁰_j·x_j ≥ L₀ := 1 − S − Dr + C` at every point of
   stage 1.  The stored `ĉ⁰_j`, `L̂` miss `c⁰_j`, `L₀` by at most `E⁰_j`, `E_L` (`hE0`, `hL0`).
3. **The pays** (H2 above, each pay R10): every side used holds at every point within `bounds`
   that satisfies the rows (`hsides`); H2 (a) gives the exact paid cut there, H2 (b) the
   stored numbers `storedC`, `storedE`, `errAfter`.
4. **The weakening** (`F4c_all_columns_rounded`, here `F4c_indexed`): every column moved by
   `mv j`, whose bound (`up l`: `l ≤ x_j`; `down u`: `x_j ≤ u`) holds at every point within
   `bounds` (`hmv`); a column kept has stored error 0 (for a free column: H2 (c)).  Any
   `R′ ≤ L̂ − E′_L − Σ cost − D`, `D ≥ 0`: `R′ ≤ Σ c′_j·x_j` with `c′ = cW`.
5. **The cleaning** (`A4d_cleaned`, here `A4d_indexed`): moves whose bounds hold at every point
   within `bounds` (`hcm`), `L′ ≤ R′ + Σ shift`: `L′ ≤ Σ newCoef_j·x_j`.
6. **The relaxation** of §6.7: the right-hand side handed out, `Rfinal ≤ L′`.
Conclusion: at every point within the bounds worked against that satisfies the rows and has
the integer columns integer, `Rfinal ≤ Σ_j newCoef(cW_j, cm_j)·x_j`: the cut returned holds. -/
theorem H3_the_cut_returned_holds (cols : List Nat)
    (InB Rows IntPt T0 TInt RowId : (Nat → Rat) → Prop) (Gt : (Nat → Rat) → Rat)
    (S Dr C : Rat) (c0 : Nat → Rat)
    -- 1. G4 and its links to the point
    (hG4 : ∀ x, T0 x → TInt x → RowId x → 1 - S - Dr ≤ Gt x)
    (hT0 : ∀ x, InB x → Rows x → T0 x) (hTint : ∀ x, InB x → IntPt x → TInt x)
    (hRowId : ∀ x, InB x → Rows x → IntPt x → RowId x)
    -- 2. F3a, and the errors of the substitution
    (hF3a : ∀ x, Gt x = lsum cols (fun j => c0 j * x j) - C)
    (chat0 E0 : Nat → Rat) (Lhat EL : Rat) (hE0 : ∀ j, qabs (c0 j - chat0 j) ≤ E0 j)
    (hL0 : qabs ((1 - S - Dr + C) - Lhat) ≤ EL)
    -- 3. the pays
    (ps : List Pay) (hg : Good c0 ps)
    (hsides : ∀ x, InB x → Rows x →
      ∀ p ∈ ps, 0 ≤ p.σ * (lsum cols (fun j => p.a j * x j) - p.b))
    -- 4. the weakening
    (cW : Nat → Rat) (mv : Nat → Move)
    (hmv : ∀ x, InB x → ∀ j ∈ cols,
      MoveOK (storedC chat0 ps j) (storedE E0 ps j) (cW j) (x j) (mv j))
    (D R' : Rat) (hD : 0 ≤ D)
    (hR' : R' ≤ Lhat - errAfter EL ps -
      lsum cols (fun j => cost (storedC chat0 ps j) (storedE E0 ps j) (cW j) (mv j)) - D)
    -- 5. the cleaning
    (cm : Nat → CMove) (hcm : ∀ x, InB x → ∀ j ∈ cols, CMoveOK (cW j) (x j) (cm j))
    (L' : Rat) (hL' : L' ≤ R' + lsum cols (fun j => shift (cW j) (cm j)))
    -- 6. the relaxation
    (Rfinal : Rat) (hRf : Rfinal ≤ L') :
    ∀ x, InB x → Rows x → IntPt x →
      Rfinal ≤ lsum cols (fun j => newCoef (cW j) (cm j) * x j) := by
  intro x hB hR hI
  -- 1 and 2: the exact structural cut
  have h1 := hG4 x (hT0 x hB hR) (hTint x hB hI) (hRowId x hB hR hI)
  rw [hF3a] at h1
  have h2 : 1 - S - Dr + C ≤ lsum cols (fun j => c0 j * x j) := by grind
  -- 3: the pays
  obtain ⟨ha, hb, _, hcl, hrl⟩ := H2_pays_in_sequence cols ps c0 chat0 E0 (1 - S - Dr + C) Lhat EL hg
  have h3 := ha x h2 (hsides x hB hR)
  rw [← hrl] at h3
  have e : (fun j => (c0 j + lsum ps (fun p => p.δ * p.σ * p.a j)) * x j) =
      (fun j => exactAfter c0 ps j * x j) := by
    funext j; rw [hcl]
  rw [e] at h3
  obtain ⟨hbc, hbl⟩ := hb hE0 hL0
  -- 4: the weakening
  have h4 := F4c_indexed cols (exactAfter c0 ps) (storedC chat0 ps) (storedE E0 ps) cW x mv
    (rhsAfter (1 - S - Dr + C) ps) Lhat (errAfter EL ps) D R'
    (fun j hj => ⟨hbc j, hmv x hB j hj⟩) h3 hbl hD hR'
  -- 5: the cleaning
  have h5 := A4d_indexed cols cW x cm R' L' (hcm x hB) h4 hL'
  -- 6: the relaxation
  exact Rat.le_trans hRf h5

end GomoryChain

#print axioms GomoryChain.H1_larger_multiplier_still_bounds
#print axioms GomoryChain.H2_pays_in_sequence
#print axioms GomoryChain.H3_the_cut_returned_holds
#print axioms GomoryChain.F4c_indexed
#print axioms GomoryChain.A4d_indexed
