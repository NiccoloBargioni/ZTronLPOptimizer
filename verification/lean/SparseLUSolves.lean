/-
  SparseLUSolves.lean — exact-arithmetic mathematics behind the solves of the sparse LU
  factorization (SPECIFICATION-v0.2.md §5.2 to §5.4, groups LU-05 to LU-07: `ftran`, `btran`,
  singular bases and their repair, the product-form update).

  Core Lean only (no Mathlib, no import).  Everything is over `Rat`; no floating point.
  The definitions shared with `SparseLUElimination.lean` (the lane's first file) are copied
  with their names: `sumTo`, `cnt`, `qabs`, `mult`, `elim`, `runSteps`, `rowDot`, `Solves`,
  `ofRows`, `allAct`.

  Encoding.
  * A matrix is `a : Nat → Nat → Rat`; a vector is `Nat → Rat`; only indices `< m` matter.
  * S1 to S4 are proved in the IDENTITY pivot order (pivot `t` is row `t`, position `t`); the
    code's row and position permutations are a relabelling.  `L k s` (`k > s`) is the
    multiplier ℓ_{k,s} of the eta of step `s`; `U t p` (`p ≥ t`) is the U row of step `t`.
    The general pivot order is run by computation in S5 (`ftranG`, `btranG`).
  * The first loop of `btran` keeps `v_t` in place of `c[t]` (identity order: after step `t`
    the entry `c[t]` is never read again), so one vector carries both.
  * Lean's `x / 0 = 0`.

  Headline theorems.
  S1 `s1_lsweep_forward`, `s1_lsweep_solves_L`
  S2 `s2_back_substitution`, `s2_back_substitution_U`
  S3 `s3_ftran_solves`, `s3_ftran_unique`, `s3_zero_pivot_singular`
  S4 `s4_usweep_solves_Ut`, `s4_ltsweep_solves_Lt`, `s4_btran_solves`
  S5 `s5a_example`, `s5b_all_logical_example`, `s5b_all_logical_ftran`,
     `s5b_all_logical_btran`, `s5b_all_logical_btran_examples`, `s5c_empty`
  S6 `s6a_counts_pair`, `s6b_repair_one_step`, `s6b_repair_steps`,
     `s6b_repeated_column`, `s6b_zero_column`
  S7 `s7_ftran_eta_after`, `s7_btran_eta_before`, `s7_zero_alpha_singular`,
     `s7_zero_alpha_example`
  S8 `s8a_zero_pivot_skipped`, `s8b_tolerance_refuses_logical`, `s8c_repair_needs_pairing`,
     `s8d_dropped_entry_residual`, `s8d_dropped_entry_pivot_row`
-/

namespace SparseLUSolves

attribute [local simp] Rat.add_zero Rat.zero_add Rat.mul_zero Rat.zero_mul Rat.mul_one Rat.one_mul

/-! ## Definitions copied from SparseLUElimination.lean -/

def sumTo : Nat → (Nat → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumTo n f + f n

def cnt : Nat → (Nat → Bool) → Nat
  | 0, _ => 0
  | n + 1, f => cnt n f + (if f n then 1 else 0)

def qabs (q : Rat) : Rat := if q < 0 then -q else q

def mult (a : Nat → Nat → Rat) (i j k : Nat) : Rat := a k j / a i j

def elim (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat) : Nat → Nat → Rat :=
  fun k p => if act k = true ∧ k ≠ i then a k p - mult a i j k * a i p else a k p

def elimRhs (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat) (b : Nat → Rat) :
    Nat → Rat :=
  fun k => if act k = true ∧ k ≠ i then b k - mult a i j k * b i else b k

def rowDot (a : Nat → Nat → Rat) (n : Nat) (x : Nat → Rat) (k : Nat) : Rat :=
  sumTo n (fun p => a k p * x p)

def Solves (a : Nat → Nat → Rat) (b : Nat → Rat) (m n : Nat) (x : Nat → Rat) : Prop :=
  ∀ k, k < m → rowDot a n x k = b k

def runSteps : List (Nat × Nat) → (Nat → Bool) → (Nat → Nat → Rat) → (Nat → Rat) →
    (Nat → Nat → Rat) × (Nat → Rat)
  | [], _, a, b => (a, b)
  | (i, j) :: s, act, a, b =>
      runSteps s (fun k => act k && decide (k ≠ i)) (elim act a i j) (elimRhs act a i j b)

def ofRows (rows : List (List Rat)) : Nat → Nat → Rat := fun k p => (rows.getD k []).getD p 0

def allAct : Nat → Bool := fun _ => true

/-! ## Sum lemmas -/

theorem sumTo_add (n : Nat) (f g : Nat → Rat) :
    sumTo n (fun p => f p + g p) = sumTo n f + sumTo n g := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_sub (n : Nat) (f g : Nat → Rat) :
    sumTo n (fun p => f p - g p) = sumTo n f - sumTo n g := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_congr (n : Nat) (f g : Nat → Rat) (h : ∀ p, p < n → f p = g p) :
    sumTo n f = sumTo n g := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumTo]; rw [ih (fun p hp => h p (by omega)), h n (by omega)]

theorem sumTo_zero (n : Nat) : sumTo n (fun _ => 0) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_mul_left (n : Nat) (c : Rat) (f : Nat → Rat) :
    sumTo n (fun p => c * f p) = c * sumTo n f := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_mul_right (n : Nat) (c : Rat) (f : Nat → Rat) :
    sumTo n (fun p => f p * c) = sumTo n f * c := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_swap (n m : Nat) (f : Nat → Nat → Rat) :
    sumTo n (fun p => sumTo m (fun s => f s p)) = sumTo m (fun s => sumTo n (fun p => f s p)) := by
  induction n with
  | zero => simp only [sumTo]; rw [sumTo_zero]
  | succ n ih => simp only [sumTo]; rw [ih, ← sumTo_add]

theorem sumTo_single (n q : Nat) (v : Rat) (hq : q < n) :
    sumTo n (fun p => if p = q then v else 0) = v := by
  induction n with
  | zero => omega
  | succ n ih =>
    simp only [sumTo]
    by_cases h : q = n
    · subst h
      have : sumTo q (fun p => if p = q then v else 0) = 0 := by
        rw [sumTo_congr q _ (fun _ => 0) (fun p hp => by simp [show p ≠ q by omega]), sumTo_zero]
      rw [this]; simp
    · rw [ih (by omega)]; simp [Ne.symm h]

/-- `Σ_{s<n} [s < t] f s = Σ_{s<t} f s` for `t ≤ n`. -/
theorem sumTo_trunc (f : Nat → Rat) (t : Nat) :
    ∀ n, t ≤ n → sumTo n (fun s => if s < t then f s else 0) = sumTo t f
  | 0, h => by
    have : t = 0 := by omega
    subst this; rfl
  | n + 1, h => by
    by_cases ht : t = n + 1
    · subst ht
      simp only [sumTo]
      rw [sumTo_congr n _ f (fun s hs => by simp [show s < n + 1 by omega])]
      simp
    · simp only [sumTo]
      rw [sumTo_trunc f t n (by omega)]
      simp [show ¬ n < t by omega]

/-- `Σ_{p<n} [r ≤ p] f p = f r + Σ_{p<n} [r < p] f p` for `r < n`. -/
theorem sumTo_split_le (n r : Nat) (f : Nat → Rat) (hr : r < n) :
    sumTo n (fun p => if r ≤ p then f p else 0) =
      f r + sumTo n (fun p => if r < p then f p else 0) := by
  rw [sumTo_congr n _ (fun p => (if p = r then f r else 0) + (if r < p then f p else 0))
    (fun p _ => by
      by_cases h1 : p = r
      · subst h1; simp
      · by_cases h2 : r < p
        · simp [h1, h2, Nat.le_of_lt h2]
        · simp [h1, h2, show ¬ r ≤ p by omega]),
    sumTo_add, sumTo_single n r _ hr]

/-- A row of a unit lower triangular matrix: `Σ_{s<m} L t s · y s = y t + Σ_{s<t} L t s · y s`. -/
theorem unit_lower_row (L : Nat → Nat → Rat) (y : Nat → Rat) (m t : Nat) (ht : t < m)
    (h1 : L t t = 1) (h0 : ∀ s, t < s → L t s = 0) :
    sumTo m (fun s => L t s * y s) = y t + sumTo t (fun s => L t s * y s) := by
  rw [sumTo_congr m _ (fun s => (if s = t then y t else 0) + (if s < t then L t s * y s else 0))
    (fun s _ => by
      by_cases h : s = t
      · subst h; simp [h1]
      · by_cases h' : s < t
        · simp [h, h']
        · simp [h, h', h0 s (by omega)]),
    sumTo_add, sumTo_single m t _ ht, sumTo_trunc _ t m (by omega)]

/-- A column of a unit lower triangular matrix (`L t t = 1`, `L k t = 0` for `k < t`):
`Σ_{k<m} L k t · w k = w t + Σ_{k<m} [t < k] L k t · w k`. -/
theorem unit_lower_col (L : Nat → Nat → Rat) (w : Nat → Rat) (m t : Nat) (ht : t < m)
    (h1 : L t t = 1) (h0 : ∀ k, k < t → L k t = 0) :
    sumTo m (fun k => L k t * w k) =
      w t + sumTo m (fun k => if t < k then L k t * w k else 0) := by
  rw [sumTo_congr m _ (fun k => (if k = t then w t else 0) + (if t < k then L k t * w k else 0))
    (fun k _ => by
      by_cases h : k = t
      · subst h; simp [h1]
      · by_cases h' : t < k
        · simp [h, h']
        · simp [h, h', h0 k (by omega)]),
    sumTo_add, sumTo_single m t _ ht]

/-- A row of an upper triangular matrix: `Σ_{p<m} U t p · x p = Σ_{p<m} [t ≤ p] U t p · x p`. -/
theorem upper_row (U : Nat → Nat → Rat) (x : Nat → Rat) (m t : Nat)
    (h0 : ∀ p, p < t → U t p = 0) :
    sumTo m (fun p => U t p * x p) = sumTo m (fun p => if t ≤ p then U t p * x p else 0) :=
  sumTo_congr m _ _ (fun p _ => by
    by_cases h : t ≤ p
    · simp [h]
    · simp [h, h0 p (by omega)])

theorem mul_div_cancel' (a d : Rat) (hd : d ≠ 0) : d * (a / d) = a := by
  have := Rat.div_mul_cancel (a := a) hd; grind

theorem eq_zero_of_mul (d z : Rat) (hd : d ≠ 0) (h : d * z = 0) : z = 0 := by
  have e : z = (d * z) / d := by
    rw [Rat.mul_comm]; exact (Rat.mul_div_cancel hd).symm
  rw [e, h, Rat.div_def, Rat.zero_mul]

/-! ## S1. The L part of `ftran`: the column sweep is the forward substitution -/

/-- The column sweep after `r` steps: step `r` subtracts `L k r · y r` from every later row. -/
def lsweep (L : Nat → Nat → Rat) (b : Nat → Rat) : Nat → Nat → Rat
  | 0 => b
  | r + 1 => fun k => if r < k then lsweep L b r k - L k r * lsweep L b r r else lsweep L b r k

theorem lsweep_succ_le (L : Nat → Nat → Rat) (b : Nat → Rat) (r s : Nat) (h : s ≤ r) :
    lsweep L b (r + 1) s = lsweep L b r s := by
  show (if r < s then _ else _) = _
  rw [ite_eq_right (by omega)]

theorem lsweep_inv (L : Nat → Nat → Rat) (b : Nat → Rat) (r : Nat) :
    ∀ k, lsweep L b r k + sumTo r (fun s => if s < k then L k s * lsweep L b r s else 0) = b k := by
  induction r with
  | zero => intro k; simp only [lsweep, sumTo]; grind
  | succ r ih =>
    intro k
    have hs : sumTo (r + 1) (fun s => if s < k then L k s * lsweep L b (r + 1) s else 0) =
        sumTo r (fun s => if s < k then L k s * lsweep L b r s else 0) +
          (if r < k then L k r * lsweep L b r r else 0) := by
      simp only [sumTo]
      rw [sumTo_congr r _ (fun s => if s < k then L k s * lsweep L b r s else 0)
        (fun s hs => by rw [lsweep_succ_le L b r s (by omega)]),
        lsweep_succ_le L b r r (Nat.le_refl r)]
    rw [hs]
    have := ih k
    show (if r < k then _ else _) + _ = _
    by_cases h : r < k
    · rw [ite_eq_left h, ite_eq_left h]; grind
    · rw [ite_eq_right h, ite_eq_right h]; grind

/-- S1. The sweep's result `y = lsweep L b m` is the forward substitution:
`y t + Σ_{s<t} ℓ_{t,s} · y s = b t` for every `t < m`. -/
theorem s1_lsweep_forward (L : Nat → Nat → Rat) (b : Nat → Rat) (m : Nat) :
    ∀ t, t < m → lsweep L b m t + sumTo t (fun s => L t s * lsweep L b m s) = b t := by
  intro t ht
  have := lsweep_inv L b m t
  rw [sumTo_trunc _ t m (by omega)] at this
  exact this

/-- S1, as a matrix equation: with `L` unit lower triangular, `L · y = b`. -/
theorem s1_lsweep_solves_L (L : Nat → Nat → Rat) (b : Nat → Rat) (m : Nat)
    (hL1 : ∀ t, t < m → L t t = 1) (hL0 : ∀ t s, t < s → L t s = 0) :
    ∀ t, t < m → sumTo m (fun s => L t s * lsweep L b m s) = b t := by
  intro t ht
  rw [unit_lower_row L _ m t ht (hL1 t ht) (hL0 t)]
  exact s1_lsweep_forward L b m t ht

/-! ## S2. The U part of `ftran`: back substitution -/

/-- One step of the back substitution: `x t = (y t − Σ_{p>t} U t p · x p) / U t t`. -/
def bstep (U : Nat → Nat → Rat) (y : Nat → Rat) (m t : Nat) (x : Nat → Rat) : Nat → Rat :=
  fun j => if j = t then (y t - sumTo m (fun p => if t < p then U t p * x p else 0)) / U t t
    else x j

/-- `bsweep U y m r x` runs the steps `r − 1, r − 2, …, 0` (descending). -/
def bsweep (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat) : Nat → (Nat → Rat) → (Nat → Rat)
  | 0, x => x
  | r + 1, x => bsweep U y m r (bstep U y m r x)

def UEq (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat) (x : Nat → Rat) (t : Nat) : Prop :=
  sumTo m (fun p => if t ≤ p then U t p * x p else 0) = y t

theorem bstep_keeps (U : Nat → Nat → Rat) (y : Nat → Rat) (m r : Nat) (x : Nat → Rat)
    (hr : r < m) (hd : U r r ≠ 0) (h : ∀ t, r < t → t < m → UEq U y m x t) :
    ∀ t, r ≤ t → t < m → UEq U y m (bstep U y m r x) t := by
  intro t hrt htm
  unfold UEq
  by_cases e : t = r
  · subst e
    rw [sumTo_split_le m t _ htm]
    rw [sumTo_congr m (fun p => if t < p then U t p * bstep U y m t x p else 0)
      (fun p => if t < p then U t p * x p else 0) (fun p _ => by
        by_cases h' : t < p
        · simp only [ite_eq_left h', bstep, ite_eq_right (show p ≠ t by omega)]
        · simp only [ite_eq_right h'])]
    have hb : bstep U y m t x t =
        (y t - sumTo m (fun p => if t < p then U t p * x p else 0)) / U t t := ite_eq_left rfl
    rw [hb, mul_div_cancel' _ _ hd]; grind
  · have hlt : r < t := by omega
    have := h t hlt htm
    unfold UEq at this
    rw [← this]
    apply sumTo_congr
    intro p _
    by_cases h' : t ≤ p
    · simp only [ite_eq_left h', bstep, ite_eq_right (show p ≠ r by omega)]
    · simp only [ite_eq_right h']

theorem bsweep_inv (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat) :
    ∀ r x, r ≤ m → (∀ t, t < r → U t t ≠ 0) → (∀ t, r ≤ t → t < m → UEq U y m x t) →
      ∀ t, t < m → UEq U y m (bsweep U y m r x) t := by
  intro r
  induction r with
  | zero => intro x _ _ h t ht; exact h t (Nat.zero_le t) ht
  | succ r ih =>
    intro x hr hd h
    exact ih (bstep U y m r x) (by omega) (fun t ht => hd t (by omega))
      (bstep_keeps U y m r x (by omega) (hd r (by omega)) (fun t h1 h2 => h t h1 h2))

/-- The steps `r − 1, …, 0` leave every position `j ≥ r` as it was. -/
theorem bsweep_outside (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat) :
    ∀ r x j, r ≤ j → bsweep U y m r x j = x j := by
  intro r
  induction r with
  | zero => intro x j _; rfl
  | succ r ih =>
    intro x j h
    show bsweep U y m r (bstep U y m r x) j = x j
    rw [ih _ j (by omega)]
    show (if j = r then _ else _) = _
    rw [ite_eq_right (by omega)]

/-- S2. With every `U t t ≠ 0`, the back substitution for `t` descending gives `x` with
`Σ_{p≥t} U t p · x p = y t` for every `t < m`. -/
theorem s2_back_substitution (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat)
    (hd : ∀ t, t < m → U t t ≠ 0) :
    ∀ t, t < m →
      sumTo m (fun p => if t ≤ p then U t p * bsweep U y m m (fun _ => 0) p else 0) = y t :=
  bsweep_inv U y m m _ (Nat.le_refl m) hd (fun t h1 h2 => absurd h2 (by omega))

/-- S2, as a matrix equation: with `U` upper triangular, `U · x = y`. -/
theorem s2_back_substitution_U (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat)
    (hd : ∀ t, t < m → U t t ≠ 0) (hU0 : ∀ t p, p < t → U t p = 0) :
    ∀ t, t < m → sumTo m (fun p => U t p * bsweep U y m m (fun _ => 0) p) = y t := by
  intro t ht
  rw [upper_row U _ m t (hU0 t)]
  exact s2_back_substitution U y m hd t ht

/-! ## S3. `ftran` solves `B x = b`, and the solution is unique -/

/-- `ftran` in the identity pivot order: the column sweep, then the back substitution. -/
def ftran (L U : Nat → Nat → Rat) (b : Nat → Rat) (m : Nat) : Nat → Rat :=
  bsweep U (lsweep L b m) m m (fun _ => 0)

/-- `Σ_p (Σ_s L k s U s p) x p = Σ_s L k s (Σ_p U s p x p)`. -/
theorem lu_apply (L U : Nat → Nat → Rat) (x : Nat → Rat) (m k : Nat) :
    sumTo m (fun p => sumTo m (fun s => L k s * U s p) * x p) =
      sumTo m (fun s => L k s * sumTo m (fun p => U s p * x p)) := by
  rw [sumTo_congr m _ (fun p => sumTo m (fun s => L k s * (U s p * x p)))
    (fun p _ => by rw [← sumTo_mul_right]; apply sumTo_congr; intro s _; grind),
    sumTo_swap]
  apply sumTo_congr; intro s _; rw [sumTo_mul_left]

/-- `Σ_k (Σ_s L k s U s p) w k = Σ_s U s p (Σ_k L k s w k)`. -/
theorem lu_apply_t (L U : Nat → Nat → Rat) (w : Nat → Rat) (m p : Nat) :
    sumTo m (fun k => sumTo m (fun s => L k s * U s p) * w k) =
      sumTo m (fun s => U s p * sumTo m (fun k => L k s * w k)) := by
  rw [sumTo_congr m _ (fun k => sumTo m (fun s => U s p * (L k s * w k)))
    (fun k _ => by rw [← sumTo_mul_right]; apply sumTo_congr; intro s _; grind),
    sumTo_swap]
  apply sumTo_congr; intro s _; rw [sumTo_mul_left]

/-- S3. If `B = L·U` (L unit lower triangular, U upper triangular with a nonzero diagonal),
the `x` of S1 then S2 solves `B x = b`. -/
theorem s3_ftran_solves (B L U : Nat → Nat → Rat) (b : Nat → Rat) (m : Nat)
    (hB : ∀ k p, k < m → p < m → B k p = sumTo m (fun s => L k s * U s p))
    (hL1 : ∀ t, t < m → L t t = 1) (hL0 : ∀ t s, t < s → L t s = 0)
    (hU0 : ∀ t p, p < t → U t p = 0) (hd : ∀ t, t < m → U t t ≠ 0) :
    ∀ k, k < m → sumTo m (fun p => B k p * ftran L U b m p) = b k := by
  intro k hk
  rw [sumTo_congr m _ (fun p => sumTo m (fun s => L k s * U s p) * ftran L U b m p)
    (fun p hp => by rw [hB k p hk hp]), lu_apply]
  rw [sumTo_congr m _ (fun s => L k s * lsweep L b m s)
    (fun s hs => by rw [ftran, s2_back_substitution_U U _ m hd hU0 s hs])]
  exact s1_lsweep_solves_L L b m hL1 hL0 k hk

theorem lower_inj (L : Nat → Nat → Rat) (z : Nat → Rat) (m : Nat)
    (hL1 : ∀ t, t < m → L t t = 1) (hL0 : ∀ t s, t < s → L t s = 0)
    (h : ∀ k, k < m → sumTo m (fun s => L k s * z s) = 0) : ∀ k, k < m → z k = 0 := by
  have main : ∀ n k, k < n → k < m → z k = 0 := by
    intro n
    induction n with
    | zero => intro k hk; omega
    | succ n ih =>
      intro k hk hkm
      by_cases hkn : k < n
      · exact ih k hkn hkm
      · have := h k hkm
        rw [unit_lower_row L z m k hkm (hL1 k hkm) (hL0 k),
          sumTo_congr k _ (fun _ => 0) (fun s hs => by rw [ih s (by omega) (by omega)]; grind),
          sumTo_zero] at this
        grind
  exact fun k hk => main (k + 1) k (by omega) hk

theorem upper_inj (U : Nat → Nat → Rat) (d : Nat → Rat) (m : Nat)
    (hU0 : ∀ t p, p < t → U t p = 0) (hd : ∀ t, t < m → U t t ≠ 0)
    (h : ∀ t, t < m → sumTo m (fun p => U t p * d p) = 0) : ∀ t, t < m → d t = 0 := by
  have main : ∀ r t, t < m → m ≤ t + r → d t = 0 := by
    intro r
    induction r with
    | zero => intro t ht h'; omega
    | succ r ih =>
      intro t ht h'
      by_cases hr : m ≤ t + r
      · exact ih t ht hr
      · have := h t ht
        rw [upper_row U d m t (hU0 t), sumTo_split_le m t _ ht,
          sumTo_congr m _ (fun _ => 0) (fun p hp => by
            by_cases hp' : t < p
            · rw [ite_eq_left hp', ih p hp (by omega)]; grind
            · rw [ite_eq_right hp']),
          sumTo_zero] at this
        exact eq_zero_of_mul _ _ (hd t ht) (by grind)
  exact fun t ht => main m t ht (by omega)

/-- S3, uniqueness: under the same hypotheses two solutions of `B x = b` are equal (on
`0..m-1`): `B` is invertible when every pivot is nonzero. -/
theorem s3_ftran_unique (B L U : Nat → Nat → Rat) (b : Nat → Rat) (m : Nat)
    (hB : ∀ k p, k < m → p < m → B k p = sumTo m (fun s => L k s * U s p))
    (hL1 : ∀ t, t < m → L t t = 1) (hL0 : ∀ t s, t < s → L t s = 0)
    (hU0 : ∀ t p, p < t → U t p = 0) (hd : ∀ t, t < m → U t t ≠ 0)
    (x x' : Nat → Rat)
    (hx : ∀ k, k < m → sumTo m (fun p => B k p * x p) = b k)
    (hx' : ∀ k, k < m → sumTo m (fun p => B k p * x' p) = b k) :
    ∀ p, p < m → x p = x' p := by
  let d : Nat → Rat := fun p => x p - x' p
  have hBd : ∀ k, k < m → sumTo m (fun p => B k p * d p) = 0 := by
    intro k hk
    rw [sumTo_congr m _ (fun p => B k p * x p - B k p * x' p) (fun p _ => by simp only [d]; grind),
      sumTo_sub, hx k hk, hx' k hk]; grind
  have hLz : ∀ k, k < m → sumTo m (fun s => L k s * sumTo m (fun p => U s p * d p)) = 0 := by
    intro k hk
    rw [← lu_apply, ← hBd k hk]
    apply sumTo_congr; intro p hp; rw [hB k p hk hp]
  have hz := lower_inj L _ m hL1 hL0 hLz
  have hdz := upper_inj U d m hU0 hd hz
  intro p hp
  have := hdz p hp
  simp only [d] at this; grind

/-- The unit vector of position `t`. -/
def evec (t : Nat) : Nat → Rat := fun p => if p = t then 1 else 0

/-- S3, the converse: if `B = L·U` and `t` is the first zero pivot (`U t t = 0`, every
earlier pivot nonzero), the back substitution of `U x = 0` from `x = e_t` over the steps
`t − 1, …, 0` gives a vector with `x t = 1` and `B x = 0`: `B` is singular.  With S3 (unique
solution when every pivot is nonzero), `B` is invertible exactly when every pivot is
nonzero. -/
theorem s3_zero_pivot_singular (B L U : Nat → Nat → Rat) (m t : Nat)
    (hB : ∀ k p, k < m → p < m → B k p = sumTo m (fun s => L k s * U s p))
    (hU0 : ∀ t p, p < t → U t p = 0) (ht : t < m) (hz : U t t = 0)
    (hd : ∀ s, s < t → U s s ≠ 0) :
    ∃ x : Nat → Rat, x t = 1 ∧ ∀ k, k < m → sumTo m (fun p => B k p * x p) = 0 := by
  have hx := bsweep_inv U (fun _ => 0) m t (evec t) (by omega) hd (fun s hts hsm => by
    unfold UEq
    by_cases e : s = t
    · subst e
      rw [sumTo_congr m _ (fun p => if p = s then U s s else 0) (fun p _ => by
          by_cases h : p = s
          · subst h; simp [evec]
          · simp [evec, h]),
        sumTo_single m s _ hsm, hz]
    · rw [sumTo_congr m _ (fun _ => 0) (fun p _ => by
          by_cases h : s ≤ p
          · simp [evec, h, show p ≠ t by omega]
          · simp [h]),
        sumTo_zero])
  refine ⟨bsweep U (fun _ => 0) m t (evec t), ?_, fun k hk => ?_⟩
  · rw [bsweep_outside U _ m t (evec t) t (Nat.le_refl t)]; simp [evec]
  · rw [sumTo_congr m _ (fun p => sumTo m (fun s => L k s * U s p) *
        bsweep U (fun _ => 0) m t (evec t) p) (fun p hp => by rw [hB k p hk hp]), lu_apply,
      sumTo_congr m _ (fun _ => 0) (fun s hs => by
        have := hx s hs
        unfold UEq at this
        rw [upper_row U _ m s (hU0 s), this]; simp),
      sumTo_zero]

/-! ## S4. `btran` solves `Bᵀ w = c` -/

/-- One step of the first loop: `v_t = z t / U t t` (kept in `z t`), then
`z j −= U t j · v_t` for the later positions `j > t`. -/
def ustep (U : Nat → Nat → Rat) (t : Nat) (z : Nat → Rat) : Nat → Rat :=
  fun j => if j = t then z t / U t t else if t < j then z j - U t j * (z t / U t t) else z j

def usweep (U : Nat → Nat → Rat) (c : Nat → Rat) : Nat → Nat → Rat
  | 0 => c
  | r + 1 => ustep U r (usweep U c r)

theorem usweep_inv (U : Nat → Nat → Rat) (c : Nat → Rat) (m : Nat)
    (hd : ∀ t, t < m → U t t ≠ 0) :
    ∀ r, r ≤ m →
      (∀ j, r ≤ j → usweep U c r j + sumTo r (fun s => U s j * usweep U c r s) = c j) ∧
      (∀ j, j < r → sumTo r (fun s => if s ≤ j then U s j * usweep U c r s else 0) = c j) := by
  intro r
  induction r with
  | zero => intro _; refine ⟨fun j _ => ?_, fun j h => absurd h (by omega)⟩; simp [usweep, sumTo]
  | succ r ih =>
    intro hr
    obtain ⟨hA, hB⟩ := ih (by omega)
    have hdr := hd r (by omega)
    -- the entries before r are kept
    have keep : ∀ s, s < r → usweep U c (r + 1) s = usweep U c r s := by
      intro s hs
      show (if s = r then _ else _) = _
      rw [ite_eq_right (by omega), ite_eq_right (by omega)]
    have atr : usweep U c (r + 1) r = usweep U c r r / U r r := by
      show (if r = r then _ else _) = _
      rw [ite_eq_left rfl]
    refine ⟨fun j hj => ?_, fun j hj => ?_⟩
    · have later : usweep U c (r + 1) j =
          usweep U c r j - U r j * (usweep U c r r / U r r) := by
        show (if j = r then _ else _) = _
        rw [ite_eq_right (by omega), ite_eq_left (by omega)]
      simp only [sumTo]
      rw [sumTo_congr r _ (fun s => U s j * usweep U c r s)
        (fun s hs => by rw [keep s hs]), later, atr]
      have := hA j (by omega)
      grind
    · simp only [sumTo]
      rw [sumTo_congr r _ (fun s => if s ≤ j then U s j * usweep U c r s else 0)
        (fun s hs => by rw [keep s hs])]
      by_cases hjr : j < r
      · rw [ite_eq_right (show ¬ r ≤ j by omega), hB j hjr]; grind
      · have e : j = r := by omega
        subst e
        rw [ite_eq_left (Nat.le_refl j), atr, mul_div_cancel' _ _ hdr,
          sumTo_congr j _ (fun s => U s j * usweep U c j s)
            (fun s hs => by rw [ite_eq_left (by omega)])]
        have := hA j (Nat.le_refl j)
        grind

/-- S4, the first loop: `v = usweep U c m` solves `Uᵀ v = c`:
`Σ_{s≤t} U s t · v s = c t`, and with `U` upper triangular `Σ_{s<m} U s t · v s = c t`. -/
theorem s4_usweep_solves_Ut (U : Nat → Nat → Rat) (c : Nat → Rat) (m : Nat)
    (hd : ∀ t, t < m → U t t ≠ 0) (hU0 : ∀ t p, p < t → U t p = 0) :
    ∀ t, t < m →
      sumTo m (fun s => if s ≤ t then U s t * usweep U c m s else 0) = c t ∧
      sumTo m (fun s => U s t * usweep U c m s) = c t := by
  intro t ht
  have h := (usweep_inv U c m hd m (Nat.le_refl m)).2 t ht
  refine ⟨h, ?_⟩
  rw [← h]
  apply sumTo_congr; intro s _
  by_cases hs : s ≤ t
  · rw [ite_eq_left hs]
  · rw [ite_eq_right hs, hU0 s t (by omega)]; grind

/-- One step of the second loop: `w t −= Σ_{k>t} L k t · w k`. -/
def ltstep (L : Nat → Nat → Rat) (m t : Nat) (w : Nat → Rat) : Nat → Rat :=
  fun i => if i = t then w t - sumTo m (fun k => if t < k then L k t * w k else 0) else w i

/-- `ltsweep L m r w` runs the steps `r − 1, …, 0` (descending). -/
def ltsweep (L : Nat → Nat → Rat) (m : Nat) : Nat → (Nat → Rat) → (Nat → Rat)
  | 0, w => w
  | r + 1, w => ltsweep L m r (ltstep L m r w)

def LTInv (L : Nat → Nat → Rat) (m : Nat) (v w : Nat → Rat) (r : Nat) : Prop :=
  (∀ t, r ≤ t → t < m → w t + sumTo m (fun k => if t < k then L k t * w k else 0) = v t) ∧
  (∀ t, t < r → w t = v t)

theorem ltstep_keeps (L : Nat → Nat → Rat) (m r : Nat) (v w : Nat → Rat)
    (h : LTInv L m v w (r + 1)) : LTInv L m v (ltstep L m r w) r := by
  obtain ⟨hA, hB⟩ := h
  have sums : ∀ t, r ≤ t → sumTo m (fun k => if t < k then L k t * ltstep L m r w k else 0) =
      sumTo m (fun k => if t < k then L k t * w k else 0) := by
    intro t ht
    apply sumTo_congr; intro k _
    by_cases hk : t < k
    · simp only [ite_eq_left hk, ltstep, ite_eq_right (show k ≠ r by omega)]
    · simp only [ite_eq_right hk]
  refine ⟨fun t hrt htm => ?_, fun t ht => ?_⟩
  · rw [sums t hrt]
    by_cases e : t = r
    · subst e
      simp only [ltstep]
      rw [hB t (by omega)]; grind
    · simp only [ltstep, ite_eq_right e]
      exact hA t (by omega) htm
  · simp only [ltstep, ite_eq_right (show t ≠ r by omega)]
    exact hB t (by omega)

theorem ltsweep_inv (L : Nat → Nat → Rat) (m : Nat) (v : Nat → Rat) :
    ∀ r w, LTInv L m v w r → LTInv L m v (ltsweep L m r w) 0 := by
  intro r
  induction r with
  | zero => intro w h; exact h
  | succ r ih => intro w h; exact ih _ (ltstep_keeps L m r v w h)

/-- S4, the second loop: from `v`, `w = ltsweep L m m v` solves `Lᵀ w = v`. -/
theorem s4_ltsweep_solves_Lt (L : Nat → Nat → Rat) (m : Nat) (v : Nat → Rat)
    (hL1 : ∀ t, t < m → L t t = 1) (hL0 : ∀ t s, t < s → L t s = 0) :
    ∀ t, t < m → sumTo m (fun k => L k t * ltsweep L m m v k) = v t := by
  intro t ht
  have h := (ltsweep_inv L m v m v ⟨fun t h1 h2 => absurd h2 (by omega), fun _ _ => rfl⟩).1
    t (Nat.zero_le t) ht
  rw [unit_lower_col L _ m t ht (hL1 t ht) (fun k hk => hL0 k t hk)]
  exact h

/-- `btran` in the identity pivot order. -/
def btran (L U : Nat → Nat → Rat) (c : Nat → Rat) (m : Nat) : Nat → Rat :=
  ltsweep L m m (usweep U c m)

/-- S4. If `B = L·U` as in S3, `btran`'s `w` solves `Bᵀ w = c`: `Σ_k B k p · w k = c p`. -/
theorem s4_btran_solves (B L U : Nat → Nat → Rat) (c : Nat → Rat) (m : Nat)
    (hB : ∀ k p, k < m → p < m → B k p = sumTo m (fun s => L k s * U s p))
    (hL1 : ∀ t, t < m → L t t = 1) (hL0 : ∀ t s, t < s → L t s = 0)
    (hU0 : ∀ t p, p < t → U t p = 0) (hd : ∀ t, t < m → U t t ≠ 0) :
    ∀ p, p < m → sumTo m (fun k => B k p * btran L U c m k) = c p := by
  intro p hp
  rw [sumTo_congr m _ (fun k => sumTo m (fun s => L k s * U s p) * btran L U c m k)
    (fun k hk => by rw [hB k p hk hp]), lu_apply_t]
  rw [sumTo_congr m _ (fun s => U s p * usweep U c m s)
    (fun s hs => by rw [btran, s4_ltsweep_solves_Lt L m _ hL1 hL0 s hs])]
  exact (s4_usweep_solves_Ut U c m hd hU0 p hp).2

/-! ## S5. Examples by computation, in a general pivot order -/

/-- The L pass of `ftran` in a general order: step `t` (pivot row `ri t`) subtracts
`ℓ k t · y (ri t)` from every other row (`ℓ k t` is 0 outside the eta of `t`). -/
def gLstep (ri : Nat → Nat) (ℓ : Nat → Nat → Rat) (t : Nat) (y : Nat → Rat) : Nat → Rat :=
  fun k => if k = ri t then y k else y k - ℓ k t * y (ri t)

def gLpass (ri : Nat → Nat) (ℓ : Nat → Nat → Rat) : Nat → (Nat → Rat) → (Nat → Rat)
  | 0, y => y
  | t + 1, y => gLstep ri ℓ t (gLpass ri ℓ t y)

/-- The U pass, step `t`: `x[j_t] = (y[i_t] − Σ_{j≠j_t} U_t[j]·x[j]) / u_t`. -/
def gUstep (m : Nat) (ri pj : Nat → Nat) (U : Nat → Nat → Rat) (y : Nat → Rat) (t : Nat)
    (x : Nat → Rat) : Nat → Rat :=
  fun j => if j = pj t then
    (y (ri t) - sumTo m (fun p => if p = pj t then 0 else U t p * x p)) / U t (pj t) else x j

/-- Steps `t − 1, …, 0` (descending). -/
def gUpass (m : Nat) (ri pj : Nat → Nat) (U : Nat → Nat → Rat) (y : Nat → Rat) :
    Nat → (Nat → Rat) → (Nat → Rat)
  | 0, x => x
  | t + 1, x => gUpass m ri pj U y t (gUstep m ri pj U y t x)

def ftranG (m : Nat) (ri pj : Nat → Nat) (ℓ U : Nat → Nat → Rat) (b : Nat → Rat) : Nat → Rat :=
  gUpass m ri pj U (gLpass ri ℓ m b) m (fun _ => 0)

/-- The first loop of `btran`, step `t`: `v_t = c[j_t] / u_t`, `c[j] −= U_t[j]·v_t` for the
other entries, `w[i_t] = v_t`. -/
def gUTstep (_m : Nat) (ri pj : Nat → Nat) (U : Nat → Nat → Rat) (t : Nat)
    (cw : (Nat → Rat) × (Nat → Rat)) : (Nat → Rat) × (Nat → Rat) :=
  let v := cw.1 (pj t) / U t (pj t)
  (fun j => if j = pj t then cw.1 j else cw.1 j - U t j * v,
   fun i => if i = ri t then v else cw.2 i)

def gUTpass (m : Nat) (ri pj : Nat → Nat) (U : Nat → Nat → Rat) :
    Nat → (Nat → Rat) × (Nat → Rat) → (Nat → Rat) × (Nat → Rat)
  | 0, cw => cw
  | t + 1, cw => gUTstep m ri pj U t (gUTpass m ri pj U t cw)

/-- The second loop of `btran`, step `t`: `w[i_t] −= Σ_k ℓ_{k,t}·w[k]`. -/
def gLTstep (m : Nat) (ri : Nat → Nat) (ℓ : Nat → Nat → Rat) (t : Nat) (w : Nat → Rat) :
    Nat → Rat :=
  fun i => if i = ri t then w i - sumTo m (fun k => if k = ri t then 0 else ℓ k t * w k)
    else w i

def gLTpass (m : Nat) (ri : Nat → Nat) (ℓ : Nat → Nat → Rat) :
    Nat → (Nat → Rat) → (Nat → Rat)
  | 0, w => w
  | t + 1, w => gLTpass m ri ℓ t (gLTstep m ri ℓ t w)

def btranG (m : Nat) (ri pj : Nat → Nat) (ℓ U : Nat → Nat → Rat) (c : Nat → Rat) : Nat → Rat :=
  gLTpass m ri ℓ m (gUTpass m ri pj U m (c, fun _ => 0)).2

def vec (l : List Rat) : Nat → Rat := fun k => l.getD k 0
def perm (l : List Nat) : Nat → Nat := fun k => l.getD k 0

/-- The 4 × 4 example: pivot rows 2, 0, 3, 1 and positions 1, 3, 0, 2 (neither is the
identity).  U rows by step (over positions 0..3): (1,2,0,1), (1,0,2,1), (3,0,1,0), (0,0,−1,0)
with pivots 2, 1, 3, −1.  Etas: step 0 (row 2): ℓ(0) = 1, ℓ(3) = 0, ℓ(1) = 2; step 1
(row 0): ℓ(3) = 1, ℓ(1) = −1; step 2 (row 3): ℓ(1) = 1; step 3: empty. -/
def exRi := perm [2, 0, 3, 1]
def exPj := perm [1, 3, 0, 2]
def exU : Nat → Nat → Rat := ofRows [[1, 2, 0, 1], [1, 0, 2, 1], [3, 0, 1, 0], [0, 0, -1, 0]]
/-- `exL k t` is ℓ_{k,t} (row `k`, step `t`). -/
def exL : Nat → Nat → Rat := ofRows [[1, 0, 0, 0], [2, -1, 1, 0], [0, 0, 0, 0], [0, 1, 0, 0]]
def exB : Nat → Nat → Rat := ofRows [[2, 2, 2, 2], [4, 4, -2, 1], [1, 2, 0, 1], [4, 0, 3, 1]]
/-- The full L in rows × steps: 1 at (row i_t, step t), the multipliers elsewhere. -/
def exLfull : Nat → Nat → Rat := fun k s => if k = exRi s then 1 else exL k s

/-- S5 (a). `B = L·U` entrywise; the U row of step `t` is 0 on the positions pivoted before
`t`; every eta entry is on a row pivoted after its step; `ftran` of b = (1,2,3,4) gives
x = (−2, 29/2, 12, −24) with `B x = b`; `btran` of c = (1,−1,2,0) gives
w = (−7/6, −2/3, 2, 1) with `Bᵀ w = c`. -/
theorem s5a_example :
    (∀ k, k < 4 → ∀ p, p < 4 → exB k p = sumTo 4 (fun s => exLfull k s * exU s p)) ∧
    (∀ t, t < 4 → ∀ s, s < t → exU t (exPj s) = 0) ∧
    (∀ t, t < 4 → exU t (exPj t) ≠ 0) ∧
    (∀ t, t < 4 → ∀ s, s ≤ t → exL (exRi s) t = 0) ∧
    (∀ p, p < 4 → ftranG 4 exRi exPj exL exU (vec [1, 2, 3, 4]) p = vec [-2, 29/2, 12, -24] p) ∧
    (∀ k, k < 4 → sumTo 4 (fun p => exB k p * ftranG 4 exRi exPj exL exU (vec [1, 2, 3, 4]) p)
      = vec [1, 2, 3, 4] k) ∧
    (∀ k, k < 4 → btranG 4 exRi exPj exL exU (vec [1, -1, 2, 0]) k = vec [-7/6, -2/3, 2, 1] k) ∧
    (∀ p, p < 4 → sumTo 4 (fun k => exB k p * btranG 4 exRi exPj exL exU (vec [1, -1, 2, 0]) k)
      = vec [1, -1, 2, 0] p) := by
  decide +kernel

/-- The all-logical basis on 3 rows: pivots (1, 2), (2, 0), (0, 1); B has −1 at
(i_t, j_t) and nothing else; empty etas. -/
def lgRi := perm [1, 2, 0]
def lgPj := perm [2, 0, 1]
def lgU : Nat → Nat → Rat := fun t p => if p = lgPj t then -1 else 0
def lgB : Nat → Nat → Rat := ofRows [[0, -1, 0], [0, 0, -1], [-1, 0, 0]]

/-- S5 (b), by computation: `ftran` returns `x[j_t] = −b[i_t]`, `btran` returns
`w[i_t] = −c[j_t]`, and both solve. -/
theorem s5b_all_logical_example :
    (∀ t, t < 3 → ∀ p, p < 3 → lgB (lgRi t) p = lgU t p) ∧
    (∀ t, t < 3 → ftranG 3 lgRi lgPj (fun _ _ => 0) lgU (vec [5, 7, 11]) (lgPj t) =
      -(vec [5, 7, 11] (lgRi t))) ∧
    (∀ t, t < 3 → btranG 3 lgRi lgPj (fun _ _ => 0) lgU (vec [5, 7, 11]) (lgRi t) =
      -(vec [5, 7, 11] (lgPj t))) ∧
    (∀ k, k < 3 → sumTo 3 (fun p => lgB k p *
      ftranG 3 lgRi lgPj (fun _ _ => 0) lgU (vec [5, 7, 11]) p) = vec [5, 7, 11] k) := by
  decide +kernel

theorem gLpass_zero (ri : Nat → Nat) (b : Nat → Rat) :
    ∀ t, gLpass ri (fun _ _ => 0) t b = b := by
  intro t
  induction t with
  | zero => rfl
  | succ t ih =>
    funext k
    show (if k = ri t then _ else _) = _
    rw [ih]; split <;> grind

theorem gUpass_outside (m : Nat) (ri pj : Nat → Nat) (U : Nat → Nat → Rat) (y : Nat → Rat) :
    ∀ r x j, (∀ s, s < r → pj s ≠ j) → gUpass m ri pj U y r x j = x j := by
  intro r
  induction r with
  | zero => intro x j _; rfl
  | succ r ih =>
    intro x j h
    show gUpass m ri pj U y r (gUstep m ri pj U y r x) j = x j
    rw [ih _ j (fun s hs => h s (by omega))]
    show (if j = pj r then _ else _) = _
    rw [ite_eq_right (fun e => h r (by omega) e.symm)]

/-- S5 (b), in general for `ftran`: B with −1 at `(ri t, pj t)` and nothing else (`pj`
one to one on `0..m-1`, empty etas): `x[pj t] = −b[ri t]` for every `t < m`. -/
theorem s5b_all_logical_ftran (m : Nat) (ri pj : Nat → Nat) (b : Nat → Rat)
    (hinj : ∀ s t, s < m → t < m → pj s = pj t → s = t) :
    ∀ t, t < m →
      ftranG m ri pj (fun _ _ => 0) (fun t p => if p = pj t then -1 else 0) b (pj t) = -(b (ri t)) := by
  let U : Nat → Nat → Rat := fun t p => if p = pj t then -1 else 0
  have main : ∀ r x, r ≤ m → ∀ t, t < r → gUpass m ri pj U b r x (pj t) = -(b (ri t)) := by
    intro r
    induction r with
    | zero => intro x _ t ht; omega
    | succ r ih =>
      intro x hr t ht
      show gUpass m ri pj U b r (gUstep m ri pj U b r x) (pj t) = _
      by_cases htr : t < r
      · exact ih _ (by omega) t htr
      · have e : t = r := by omega
        subst e
        rw [gUpass_outside m ri pj U b t _ (pj t)
          (fun s hs h => by have := hinj s t (by omega) (by omega) h; omega)]
        show (if pj t = pj t then _ else _) = _
        rw [ite_eq_left rfl, sumTo_congr m _ (fun _ => 0) (fun p _ => by
          by_cases hp : p = pj t
          · rw [ite_eq_left hp]
          · simp only [U, ite_eq_right hp]; grind), sumTo_zero]
        simp only [U, ite_eq_left rfl]
        rw [Rat.div_def]; grind
  intro t ht
  unfold ftranG
  rw [gLpass_zero]
  exact main m _ (Nat.le_refl m) t ht

theorem gUTpass_logical (m : Nat) (ri pj : Nat → Nat) (c : Nat → Rat)
    (hinj : ∀ s t, s < m → t < m → ri s = ri t → s = t) :
    ∀ r, r ≤ m →
      (gUTpass m ri pj (fun t p => if p = pj t then -1 else 0) r (c, fun _ => 0)).1 = c ∧
      ∀ t, t < r →
        (gUTpass m ri pj (fun t p => if p = pj t then -1 else 0) r (c, fun _ => 0)).2 (ri t) =
          -(c (pj t)) := by
  intro r
  induction r with
  | zero => intro _; exact ⟨rfl, fun t h => absurd h (by omega)⟩
  | succ r ih =>
    intro hr
    obtain ⟨h1, h2⟩ := ih (by omega)
    refine ⟨?_, fun t ht => ?_⟩
    · funext j
      show (if j = pj r then _ else _) = c j
      by_cases e : j = pj r
      · rw [ite_eq_left e, h1]
      · rw [ite_eq_right e, h1]; simp [e]; grind
    · show (if ri t = ri r then _ else _) = _
      by_cases e : t = r
      · subst e; rw [ite_eq_left rfl, h1]; simp only; rw [Rat.div_def]; grind
      · rw [ite_eq_right (fun h => e (hinj t r (by omega) (by omega) h)), h2 t (by omega)]

theorem gLTpass_zero (m : Nat) (ri : Nat → Nat) :
    ∀ t w, gLTpass m ri (fun _ _ => 0) t w = w := by
  intro t
  induction t with
  | zero => intro w; rfl
  | succ t ih =>
    intro w
    show gLTpass m ri (fun _ _ => 0) t (gLTstep m ri (fun _ _ => 0) t w) = w
    rw [ih]
    funext i
    show (if i = ri t then _ else _) = w i
    split
    · rw [sumTo_congr m _ (fun _ => 0) (fun k _ => by split <;> grind), sumTo_zero]; grind
    · rfl

/-- S5 (b), in general for `btran`: on the same basis (`ri` one to one on `0..m-1`),
`w[ri t] = −c[pj t]` for every `t < m`. -/
theorem s5b_all_logical_btran (m : Nat) (ri pj : Nat → Nat) (c : Nat → Rat)
    (hinj : ∀ s t, s < m → t < m → ri s = ri t → s = t) :
    ∀ t, t < m →
      btranG m ri pj (fun _ _ => 0) (fun t p => if p = pj t then -1 else 0) c (ri t) =
        -(c (pj t)) := by
  intro t ht
  unfold btranG
  rw [gLTpass_zero]
  exact (gUTpass_logical m ri pj c hinj m (Nat.le_refl m)).2 t ht

/-- S5 (b), `btran` by computation on two permutations of 4. -/
theorem s5b_all_logical_btran_examples :
    (∀ t, t < 4 → btranG 4 (perm [3, 1, 0, 2]) (perm [2, 3, 1, 0]) (fun _ _ => 0)
      (fun t p => if p = perm [2, 3, 1, 0] t then -1 else 0) (vec [1, 2, 3, 4])
      (perm [3, 1, 0, 2] t) = -(vec [1, 2, 3, 4] (perm [2, 3, 1, 0] t))) ∧
    (∀ t, t < 4 → btranG 4 (perm [0, 1, 2, 3]) (perm [3, 2, 1, 0]) (fun _ _ => 0)
      (fun t p => if p = perm [3, 2, 1, 0] t then -1 else 0) (vec [1, -2, 3, -4])
      (perm [0, 1, 2, 3] t) = -(vec [1, -2, 3, -4] (perm [3, 2, 1, 0] t))) := by
  decide +kernel

/-- S5 (c). `m = 0`: both solves return their starting vector and there is no equation. -/
theorem s5c_empty (ri pj : Nat → Nat) (ℓ U B : Nat → Nat → Rat) (b c : Nat → Rat) :
    ftranG 0 ri pj ℓ U b = (fun _ => 0) ∧ btranG 0 ri pj ℓ U c = (fun _ => 0) ∧
    ftran ℓ U b 0 = (fun _ => 0) ∧
    Solves B b 0 0 (fun _ => 0) := by
  refine ⟨rfl, rfl, rfl, fun k hk => absurd hk (by omega)⟩

/-! ## S6. Singular bases and their repair -/

theorem cnt_congr (m : Nat) (f g : Nat → Bool) (h : ∀ k, k < m → f k = g k) :
    cnt m f = cnt m g := by
  induction m with
  | zero => rfl
  | succ m ih => simp only [cnt]; rw [ih (fun k hk => h k (by omega)), h m (by omega)]

theorem cnt_compl (m : Nat) (f : Nat → Bool) : cnt m f + cnt m (fun k => !f k) = m := by
  induction m with
  | zero => rfl
  | succ m ih => simp only [cnt]; by_cases h : f m = true <;> simp [h] <;> omega

theorem cnt_mem (m : Nat) (l : List Nat) (hnd : l.Nodup) (hlt : ∀ a, a ∈ l → a < m) :
    cnt m (fun k => decide (k ∈ l)) = l.length := by
  induction l with
  | nil => simp only [List.not_mem_nil, decide_false, List.length_nil]; exact
      (by induction m with | zero => rfl | succ m ih => simp only [cnt]; rw [ih (fun _ h => absurd h List.not_mem_nil)]; rfl)
  | cons a l ih =>
    have ha : a ∉ l := (List.nodup_cons.mp hnd).1
    have hl := ih (List.nodup_cons.mp hnd).2 (fun b hb => hlt b (List.mem_cons_of_mem _ hb))
    have ham := hlt a List.mem_cons_self
    -- remove `a` from the count
    have rm : ∀ n, a < n → cnt n (fun k => decide (k ∈ a :: l)) = cnt n (fun k => decide (k ∈ l)) + 1 := by
      intro n
      induction n with
      | zero => intro h; omega
      | succ n ihn =>
        intro h
        simp only [cnt]
        by_cases e : a = n
        · subst e
          rw [cnt_congr a (fun k => decide (k ∈ a :: l)) (fun k => decide (k ∈ l)) (fun k hk => by
            simp [show k ≠ a by omega])]
          simp [ha]
        · rw [ihn (by omega)]
          have : decide (n ∈ a :: l) = decide (n ∈ l) := by simp [Ne.symm e]
          simp only [this]; omega
    rw [rm m ham, hl]; simp

/-- S6 (a). The counts pair: after `r` pivots with distinct rows and distinct positions inside
`0..m-1`, `m − r` rows are active and `m − r` positions have no pivot. -/
theorem s6a_counts_pair (m : Nat) (rows poss : List Nat) (hlen : rows.length = poss.length)
    (hr : rows.Nodup) (hp : poss.Nodup) (hr' : ∀ a, a ∈ rows → a < m)
    (hp' : ∀ a, a ∈ poss → a < m) :
    cnt m (fun k => !decide (k ∈ rows)) = m - rows.length ∧
    cnt m (fun p => !decide (p ∈ poss)) = m - rows.length := by
  have h1 := cnt_compl m (fun k => decide (k ∈ rows))
  have h2 := cnt_compl m (fun k => decide (k ∈ poss))
  rw [cnt_mem m rows hr hr'] at h1
  rw [cnt_mem m poss hp hp'] at h2
  constructor <;> omega

/-- `B` with position `q` replaced by the logical of row `r` (−1 in row `r`, 0 elsewhere). -/
def withLogical (a : Nat → Nat → Rat) (q r : Nat) : Nat → Nat → Rat :=
  fun k p => if p = q then (if k = r then -1 else 0) else a k p

/-- The relation kept by the steps: `a'` equals `a` outside position `q`, and position `q`
of `a'` is the logical column of row `r`. -/
def Repaired (a a' : Nat → Nat → Rat) (q r : Nat) : Prop :=
  (∀ k p, p ≠ q → a' k p = a k p) ∧ (∀ k, a' k q = if k = r then -1 else 0)

/-- S6 (b), one elimination step and one replaced position.  For a pivot `(i, j)` with
`j ≠ q` and `i ≠ r`: the multipliers are the same, the pivot row is 0 in position `q`, the
step changes nothing in position `q` (it stays the logical column) and gives the same
entries as on `B` everywhere else. -/
theorem s6b_repair_one_step (act : Nat → Bool) (a a' : Nat → Nat → Rat) (i j q r : Nat)
    (hjq : j ≠ q) (hir : i ≠ r) (h : Repaired a a' q r) :
    (∀ k, mult a' i j k = mult a i j k) ∧ a' i q = 0 ∧
    Repaired (elim act a i j) (elim act a' i j) q r := by
  obtain ⟨h1, h2⟩ := h
  have hm : ∀ k, mult a' i j k = mult a i j k := by
    intro k; unfold mult; rw [h1 k j hjq, h1 i j hjq]
  have hiq : a' i q = 0 := by rw [h2 i, ite_eq_right hir]
  refine ⟨hm, hiq, fun k p hp => ?_, fun k => ?_⟩
  · unfold elim; rw [hm k, h1 k p hp, h1 i p hp]
  · unfold elim; rw [hiq, ← h2 k]; split <;> grind

/-- S6 (b), the run: over any list of pivots whose positions avoid `q` and whose rows avoid
`r`, the run on the repaired matrix keeps the relation: the same steps apply with the same
multipliers, position `q` stays the logical of row `r`, and every other entry is the run's
entry on `B`. -/
theorem s6b_repair_steps (s : List (Nat × Nat)) (act : Nat → Bool) (a a' : Nat → Nat → Rat)
    (b : Nat → Rat) (q r : Nat) (hs : ∀ st, st ∈ s → st.2 ≠ q ∧ st.1 ≠ r)
    (h : Repaired a a' q r) :
    Repaired (runSteps s act a b).1 (runSteps s act a' b).1 q r := by
  induction s generalizing act a a' b with
  | nil => exact h
  | cons st s ih =>
    obtain ⟨i, j⟩ := st
    have hij := hs (i, j) List.mem_cons_self
    have h1 := s6b_repair_one_step act a a' i j q r hij.1 hij.2 h
    have he : elimRhs act a' i j b = elimRhs act a i j b := by
      funext k; unfold elimRhs; rw [h1.1 k]
    simp only [runSteps]
    rw [he]
    exact ih _ _ _ _ (fun st hst => hs st (List.mem_cons_of_mem _ hst)) h1.2.2

/-- The 3 × 3 with a repeated column: columns 0 and 2 equal. -/
def RC : Nat → Nat → Rat := ofRows [[1, 0, 1], [2, 1, 2], [0, 1, 0]]
def RCrep : Nat → Nat → Rat := withLogical RC 2 2
def I3 : Nat → Nat → Rat := ofRows [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
def RCinv : Nat → Nat → Rat := ofRows [[1, 0, 0], [-2, 1, 0], [-2, 1, -1]]

/-- S6 (b), the repeated column: the pivots (0,0), (1,1) leave row 2 active with all zeros
(position 2 has no pivot); the repair puts the logical of row 2 in position 2; the same two
steps (same multipliers 2, 0 and 1) leave row 2 = (0, 0, −1): a third pivot −1; the
repaired matrix has an inverse. -/
theorem s6b_repeated_column :
    (∀ p, p < 3 → (runSteps [(0, 0), (1, 1)] allAct RC (fun _ => 0)).1 2 p = 0) ∧
    mult RC 0 0 1 = 2 ∧ mult RC 0 0 2 = 0 ∧ mult RCrep 0 0 1 = 2 ∧ mult RCrep 0 0 2 = 0 ∧
    (∀ p, p < 3 → (runSteps [(0, 0), (1, 1)] allAct RCrep (fun _ => 0)).1 2 p =
      if p = 2 then -1 else 0) ∧
    (∀ k, k < 3 → ∀ p, p < 3 →
      (runSteps [(0, 0), (1, 1), (2, 2)] allAct RCrep (fun _ => 0)).1 k p =
        ofRows [[1, 0, 0], [0, 1, 0], [0, 0, -1]] k p) ∧
    (∀ k, k < 3 → ∀ p, p < 3 → sumTo 3 (fun s => RCrep k s * RCinv s p) = I3 k p) := by
  decide +kernel

/-- The 3 × 3 with a zero column (position 1). -/
def ZC : Nat → Nat → Rat := ofRows [[1, 0, 2], [3, 0, 7], [5, 0, 12]]
def ZCrep : Nat → Nat → Rat := withLogical ZC 1 2
def ZCinv : Nat → Nat → Rat := ofRows [[7, -2, 0], [-1, 2, -1], [-3, 1, 0]]

/-- S6 (b), the zero column: the pivots (0,0), (1,2) (rows (1,0,2), (3,0,7), (5,0,12); multipliers 3, 5, then 2) leave row 2
active with all zeros; the repair puts the logical of row 2 in position 1; the same steps
leave row 2 = (0, −1, 0), the third pivot is (2, 1), and the repaired matrix has an inverse. -/
theorem s6b_zero_column :
    (∀ p, p < 3 → (runSteps [(0, 0), (1, 2)] allAct ZC (fun _ => 0)).1 2 p = 0) ∧
    (∀ p, p < 3 → (runSteps [(0, 0), (1, 2)] allAct ZCrep (fun _ => 0)).1 2 p =
      if p = 1 then -1 else 0) ∧
    (∀ k, k < 3 → ∀ p, p < 3 → sumTo 3 (fun s => ZCrep k s * ZCinv s p) = I3 k p) := by
  decide +kernel

/-! ## S7. The product-form update -/

/-- `B` with the column at position `p` replaced by `a`. -/
def replaceCol (B : Nat → Nat → Rat) (p : Nat) (a : Nat → Rat) : Nat → Nat → Rat :=
  fun k j => if j = p then a k else B k j

/-- S7, `ftran` with the eta applied after the base solve. -/
theorem s7_ftran_eta_after (B : Nat → Nat → Rat) (a b α x0 : Nat → Rat) (m p : Nat)
    (hp : p < m) (hα : ∀ k, k < m → sumTo m (fun j => B k j * α j) = a k)
    (hx0 : ∀ k, k < m → sumTo m (fun j => B k j * x0 j) = b k) (hαp : α p ≠ 0) :
    ∀ k, k < m → sumTo m (fun j => replaceCol B p a k j *
      (if j = p then x0 p / α p else x0 j - x0 p / α p * α j)) = b k := by
  intro k hk
  let θ := x0 p / α p
  have hθ : θ * α p = x0 p := Rat.div_mul_cancel hαp
  rw [sumTo_congr m _ (fun j => (B k j * x0 j - θ * (B k j * α j)) +
      (if j = p then θ * a k - B k p * x0 p + θ * (B k p * α p) else 0)) (fun j _ => by
    unfold replaceCol
    by_cases h : j = p
    · subst h; grind
    · simp only [ite_eq_right h]; grind),
    sumTo_add, sumTo_sub, sumTo_mul_left, sumTo_single m p _ hp, hx0 k hk, hα k hk]
  grind

/-- S7, `btran` with the eta applied before the base solve: `c′_p = (c_p − Σ_{j≠p} α_j c_j)/α_p`,
`c′_j = c_j` otherwise; a `w` with `Bᵀ w = c′` solves `B′ᵀ w = c`. -/
theorem s7_btran_eta_before (B : Nat → Nat → Rat) (a c α w : Nat → Rat) (m p : Nat)
    (hp : p < m) (hα : ∀ k, k < m → sumTo m (fun j => B k j * α j) = a k) (hαp : α p ≠ 0)
    (hw : ∀ j, j < m → sumTo m (fun k => B k j * w k) =
      if j = p then (c p - sumTo m (fun i => if i = p then 0 else α i * c i)) / α p else c j) :
    ∀ j, j < m → sumTo m (fun k => replaceCol B p a k j * w k) = c j := by
  intro j hj
  by_cases hjp : j = p
  · subst hjp
    -- Σ_k a k w k = Σ_i α i (Σ_k B k i w k) = Σ_i α i c′ i = c p
    have e1 : sumTo m (fun k => replaceCol B j a k j * w k) =
        sumTo m (fun i => α i * sumTo m (fun k => B k i * w k)) := by
      rw [sumTo_congr m _ (fun k => sumTo m (fun i => B k i * α i) * w k) (fun k hk => by
        unfold replaceCol; rw [ite_eq_left rfl, hα k hk])]
      rw [sumTo_congr m _ (fun k => sumTo m (fun i => α i * (B k i * w k))) (fun k _ => by
        rw [← sumTo_mul_right]; apply sumTo_congr; intro i _; grind), sumTo_swap]
      apply sumTo_congr; intro i _; rw [sumTo_mul_left]
    rw [e1]
    rw [sumTo_congr m _ (fun i => (if i = j then 0 else α i * c i) +
        (if i = j then α j * ((c j - sumTo m (fun i => if i = j then 0 else α i * c i)) / α j)
          else 0)) (fun i hi => by
      rw [hw i hi]
      by_cases h : i = j
      · subst h; simp
      · simp [h]), sumTo_add, sumTo_single m j _ hj, mul_div_cancel' _ _ hαp]
    grind
  · rw [← (show sumTo m (fun k => B k j * w k) = c j by rw [hw j hj, ite_eq_right hjp])]
    apply sumTo_congr; intro k _; unfold replaceCol; rw [ite_eq_right hjp]

/-- S7, `α_p = 0`: the vector `α` with `−1` in position `p` is nonzero and in the null space
of `B′`, so `B′` is singular (whatever `B` is). -/
theorem s7_zero_alpha_singular (B : Nat → Nat → Rat) (a α : Nat → Rat) (m p : Nat)
    (hp : p < m) (hα : ∀ k, k < m → sumTo m (fun j => B k j * α j) = a k) (hαp : α p = 0) :
    (fun j => if j = p then (-1 : Rat) else α j) p ≠ 0 ∧
    ∀ k, k < m → sumTo m (fun j => replaceCol B p a k j *
      (fun j => if j = p then (-1 : Rat) else α j) j) = 0 := by
  refine ⟨by show (if p = p then (-1 : Rat) else α p) ≠ 0; rw [ite_eq_left rfl]; decide,
    fun k hk => ?_⟩
  rw [sumTo_congr m _ (fun j => B k j * α j + (if j = p then -(a k) else 0)) (fun j _ => by
    unfold replaceCol
    by_cases h : j = p
    · subst h; rw [hαp]; grind
    · simp only [ite_eq_right h]; grind), sumTo_add, sumTo_single m p _ hp, hα k hk]
  grind

/-- S7, the 2 × 2: B = I, position 1 replaced by a = (1, 0): α = (1, 0) has α₁ = 0, and
B′ = [[1, 1], [0, 0]] has the null vector (1, −1). -/
theorem s7_zero_alpha_example :
    (∀ k, k < 2 → sumTo 2 (fun j => ofRows [[1, 0], [0, 1]] k j * vec [1, 0] j) = vec [1, 0] k) ∧
    vec [1, 0] 1 = 0 ∧
    (∀ k, k < 2 → ∀ j, j < 2 →
      replaceCol (ofRows [[1, 0], [0, 1]]) 1 (vec [1, 0]) k j = ofRows [[1, 1], [0, 0]] k j) ∧
    (∀ k, k < 2 → sumTo 2 (fun j => ofRows [[1, 1], [0, 0]] k j * vec [1, -1] j) = 0) := by
  decide +kernel

/-! ## S8. Where the claims stop -/

/-- The back substitution that skips a zero pivot (leaves `x[t]` as it was). -/
def bstepSkip (U : Nat → Nat → Rat) (y : Nat → Rat) (m t : Nat) (x : Nat → Rat) : Nat → Rat :=
  if U t t = 0 then x else bstep U y m t x

def bsweepSkip (U : Nat → Nat → Rat) (y : Nat → Rat) (m : Nat) :
    Nat → (Nat → Rat) → (Nat → Rat)
  | 0, x => x
  | r + 1, x => bsweepSkip U y m r (bstepSkip U y m r x)

def SkU : Nat → Nat → Rat := ofRows [[1, 1], [0, 0]]

/-- S8 (a). L = I, U = [[1, 1], [0, 0]] (u₁ = 0), B = U, b = (1, 1): the skip leaves
x₁ = 0, then x₀ = 1; x = (1, 0) gives B x = (1, 0) ≠ b, and no x solves (row 1 reads
0 = 1).  The skip is a guard against the division, not a solve. -/
theorem s8a_zero_pivot_skipped :
    bsweepSkip SkU (vec [1, 1]) 2 2 (fun _ => 0) 0 = 1 ∧
    bsweepSkip SkU (vec [1, 1]) 2 2 (fun _ => 0) 1 = 0 ∧
    rowDot SkU 2 (bsweepSkip SkU (vec [1, 1]) 2 2 (fun _ => 0)) 1 ≠ vec [1, 1] 1 ∧
    ∀ x : Nat → Rat, ¬ Solves SkU (vec [1, 1]) 2 2 x := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel, fun x h => ?_⟩
  have := h 1 (by omega)
  simp [rowDot, sumTo, SkU, ofRows, vec] at this

def BigD : Nat → Nat → Rat := ofRows [[1000000000000, 0], [0, -1]]
def BigDinv : Nat → Nat → Rat := ofRows [[1 / 1000000000000, 0], [0, -1]]

/-- S8 (b). diag(10¹², −1) (a structural column and the logical of row 1) is invertible,
yet its second pivot −1 is below 10⁻¹¹ times the largest entry: a tolerance relative to the
largest entry refuses the repaired basis. -/
theorem s8b_tolerance_refuses_logical :
    (∀ k, k < 2 → ∀ p, p < 2 →
      sumTo 2 (fun r => BigD k r * BigDinv r p) = if k = p then 1 else 0) ∧
    elim allAct BigD 0 0 1 1 = -1 ∧
    qabs (elim allAct BigD 0 0 1 1) < (1 / 100000000000) * qabs (BigD 0 0) := by
  decide +kernel

def PB : Nat → Nat → Rat := ofRows [[1, 0], [0, 0]]

/-- S8 (c). B = [[1, 0], [0, 0]]: the pivot (0,0) leaves row 1 active and position 1 without
a pivot.  The logical of the pivoted row 0 in position 1 gives B′ = [[1, −1], [0, 0]], singular
(null vector (1, 1)); the logical of the active row 1 gives diag(1, −1), invertible. -/
theorem s8c_repair_needs_pairing :
    (∀ p, p < 2 → elim allAct PB 0 0 1 p = 0) ∧
    (∀ k, k < 2 → ∀ p, p < 2 → withLogical PB 1 0 k p = ofRows [[1, -1], [0, 0]] k p) ∧
    Solves (withLogical PB 1 0) (fun _ => 0) 2 2 (vec [1, 1]) ∧ vec [1, 1] 0 ≠ 0 ∧
    (∀ k, k < 2 → ∀ p, p < 2 →
      sumTo 2 (fun r => withLogical PB 1 1 k r * withLogical PB 1 1 r p) =
        if k = p then 1 else 0) := by
  refine ⟨by decide +kernel, by decide +kernel, ?_, by decide +kernel, by decide +kernel⟩
  have h : ∀ k, k < 2 → rowDot (withLogical PB 1 0) 2 (vec [1, 1]) k = 0 := by decide +kernel
  exact h

/-- S8 (d). An entry `U t0 p0` dropped (replaced by 0): if `x` solves the changed system
`(L·Ũ) x = b` (which is what `ftran` solves, by S3, on the changed factors), the residual of
the true system `(L·U) x − b` in row `k` is `L k t0 · U t0 p0 · x p0`; in the pivot row of
`t0` (`L t0 t0 = 1`) it is exactly the dropped entry times `x p0`. -/
theorem s8d_dropped_entry_residual (L U : Nat → Nat → Rat) (b x : Nat → Rat) (m t0 p0 : Nat)
    (ht0 : t0 < m) (hp0 : p0 < m)
    (hx : ∀ k, k < m → sumTo m (fun p => sumTo m (fun s =>
      L k s * (if s = t0 ∧ p = p0 then 0 else U s p)) * x p) = b k) :
    ∀ k, k < m →
      sumTo m (fun p => sumTo m (fun s => L k s * U s p) * x p) - b k =
        L k t0 * U t0 p0 * x p0 := by
  intro k hk
  rw [← hx k hk, ← sumTo_sub]
  rw [sumTo_congr m _ (fun p => if p = p0 then L k t0 * U t0 p0 * x p0 else 0) (fun p _ => by
    rw [← sumTo_mul_right, ← sumTo_mul_right, ← sumTo_sub,
      sumTo_congr m _ (fun s => if s = t0 then (if p = p0 then L k t0 * U t0 p0 * x p0 else 0)
        else 0) (fun s _ => by
          by_cases hs : s = t0 <;> by_cases hp : p = p0 <;> simp [hs, hp] <;> grind),
      sumTo_single m t0 _ ht0])]
  exact sumTo_single m p0 _ hp0

/-- S8 (d), in the pivot row of `t0` (`L t0 t0 = 1`): the residual is exactly the dropped
entry times `x p0`.  (In another row `k` it is `ℓ_{k,t0}` times that: the error is carried
to every row of the eta of `t0`, not only to the pivot row.) -/
theorem s8d_dropped_entry_pivot_row (L U : Nat → Nat → Rat) (b x : Nat → Rat) (m t0 p0 : Nat)
    (ht0 : t0 < m) (hp0 : p0 < m) (hL1 : L t0 t0 = 1)
    (hx : ∀ k, k < m → sumTo m (fun p => sumTo m (fun s =>
      L k s * (if s = t0 ∧ p = p0 then 0 else U s p)) * x p) = b k) :
    sumTo m (fun p => sumTo m (fun s => L t0 s * U s p) * x p) - b t0 = U t0 p0 * x p0 := by
  rw [s8d_dropped_entry_residual L U b x m t0 p0 ht0 hp0 hx t0 ht0, hL1]; grind

/-! ## Axioms -/

#print axioms s1_lsweep_forward
#print axioms s1_lsweep_solves_L
#print axioms s2_back_substitution
#print axioms s2_back_substitution_U
#print axioms s3_ftran_solves
#print axioms s3_ftran_unique
#print axioms s3_zero_pivot_singular
#print axioms s4_usweep_solves_Ut
#print axioms s4_ltsweep_solves_Lt
#print axioms s4_btran_solves
#print axioms s5a_example
#print axioms s5b_all_logical_example
#print axioms s5b_all_logical_ftran
#print axioms s5b_all_logical_btran
#print axioms s5b_all_logical_btran_examples
#print axioms s5c_empty
#print axioms s6a_counts_pair
#print axioms s6b_repair_one_step
#print axioms s6b_repair_steps
#print axioms s6b_repeated_column
#print axioms s6b_zero_column
#print axioms s7_ftran_eta_after
#print axioms s7_btran_eta_before
#print axioms s7_zero_alpha_singular
#print axioms s7_zero_alpha_example
#print axioms s8a_zero_pivot_skipped
#print axioms s8b_tolerance_refuses_logical
#print axioms s8c_repair_needs_pairing
#print axioms s8d_dropped_entry_residual
#print axioms s8d_dropped_entry_pivot_row

end SparseLUSolves
