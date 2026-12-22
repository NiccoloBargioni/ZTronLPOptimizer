/-
  SparseLUElimination.lean — exact-arithmetic mathematics behind the elimination steps of the
  sparse LU factorization (SPECIFICATION-v0.2.md §5.2, groups LU-02 to LU-04: singleton
  pivots, threshold pivot choice, elimination and fill).

  Core Lean only (no Mathlib, no import).  Everything is over `Rat`; no floating point.

  Encoding.
  * A matrix is `a : Nat → Nat → Rat` (`a k p` is row `k`, basis position `p`); only rows
    `k < m` and positions `p < n` matter for the sums.
  * `act : Nat → Bool` marks the active rows.  The step on pivot `(i, j)` updates every active
    row `k ≠ i`: `a' k p = a k p − ℓ_k · a i p` with `ℓ_k = a k j / a i j` (`mult`); every
    other row (the pivot row, rows already pivoted) is kept.
  * `|q|` is the local `qabs q`; sums are `sumTo n f = f 0 + … + f (n−1)`; counts are
    `cnt n f` (how many `p < n` have `f p = true`).
  * Lean's `x / 0 = 0`: a multiplier with a zero pivot is 0 (see E8 (d)).

  Headline theorems.
  E1 `e1_pivot_column_zero`, `e1_recover_row`, `e1_schur_entry`
  E2 `e2_step_keeps_solutions`, `e2_step_keeps_solutions_rows`, `e2_steps_keep_solutions`
  E3 `e3_position_singleton_mult_zero`, `e3_position_singleton_no_change`
  E4 `e4_row_singleton_keeps_others`, `e4_row_singleton_column_zero`,
     `e4_row_singleton_u_row`
  E5 `e5_change_needs_both`, `e5_fill_needs_both`, `e5_fill_count`
  E6 `e6_threshold_mult`, `e6_threshold_growth`, `e6_largest_passes`,
     `e6_candidate_exists`
  E7 `e7a_dense_schur`, `e7b_cancel_row_singleton`, `e7c_lower_triangular`,
     `e7c_upper_triangular`
  E8 `e8a_singular_example`, `e8a_singular_one_step`, `e8b_tolerance_refuses_invertible`,
     `e8c_drop_error`, `e8d_zero_pivot_recovery_holds` (REFUTES the wording of (d)),
     `e8d_zero_pivot_no_elimination` (the true statement), `e8e_unbounded_multiplier`
-/

namespace SparseLUElimination

/-! ## Definitions -/

/-- `sumTo n f` is `f 0 + f 1 + … + f (n-1)`. -/
def sumTo : Nat → (Nat → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumTo n f + f n

/-- `cnt n f` is the number of `p < n` with `f p = true`. -/
def cnt : Nat → (Nat → Bool) → Nat
  | 0, _ => 0
  | n + 1, f => cnt n f + (if f n then 1 else 0)

/-- `nsum m g` is `g 0 + … + g (m-1)` over `Nat`. -/
def nsum : Nat → (Nat → Nat) → Nat
  | 0, _ => 0
  | m + 1, g => nsum m g + g m

def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- The multiplier `ℓ_k = a k j / a i j` of row `k` for the pivot `(i, j)`. -/
def mult (a : Nat → Nat → Rat) (i j k : Nat) : Rat := a k j / a i j

/-- One elimination step on the pivot `(i, j)`: every active row `k ≠ i` becomes
row `k − ℓ_k · row i`; every other row is kept. -/
def elim (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat) : Nat → Nat → Rat :=
  fun k p => if act k = true ∧ k ≠ i then a k p - mult a i j k * a i p else a k p

/-- The same step on the right-hand side (the forward pass). -/
def elimRhs (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat) (b : Nat → Rat) :
    Nat → Rat :=
  fun k => if act k = true ∧ k ≠ i then b k - mult a i j k * b i else b k

/-- `rowDot a n x k = Σ_{p<n} a k p · x p`. -/
def rowDot (a : Nat → Nat → Rat) (n : Nat) (x : Nat → Rat) (k : Nat) : Rat :=
  sumTo n (fun p => a k p * x p)

/-- `x` satisfies every row equation `k < m`. -/
def Solves (a : Nat → Nat → Rat) (b : Nat → Rat) (m n : Nat) (x : Nat → Rat) : Prop :=
  ∀ k, k < m → rowDot a n x k = b k

/-! ## Helper lemmas -/

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by unfold qabs; split <;> grind
theorem le_qabs (q : Rat) : q ≤ qabs q := by unfold qabs; split <;> grind
theorem neg_le_qabs (q : Rat) : -q ≤ qabs q := by unfold qabs; split <;> grind
theorem qabs_le {q e : Rat} (h1 : q ≤ e) (h2 : -q ≤ e) : qabs q ≤ e := by
  unfold qabs; split <;> grind
theorem qabs_le_iff (q e : Rat) : qabs q ≤ e ↔ (q ≤ e ∧ -q ≤ e) := by
  unfold qabs; split <;> grind
theorem qabs_add_le (a b : Rat) : qabs (a + b) ≤ qabs a + qabs b := by
  unfold qabs; split <;> split <;> split <;> grind
theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by unfold qabs; split <;> grind
theorem qabs_of_neg {q : Rat} (h : q < 0) : qabs q = -q := by unfold qabs; split <;> grind
theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by unfold qabs; split <;> split <;> grind
theorem qabs_pos {q : Rat} (h : q ≠ 0) : 0 < qabs q := by unfold qabs; split <;> grind

theorem qabs_mul_le {d E : Rat} (b : Rat) (h : qabs d ≤ E) : qabs (d * b) ≤ E * qabs b := by
  rw [qabs_le_iff] at h
  by_cases hb : 0 ≤ b
  · rw [qabs_of_nonneg hb]
    have h1 := Rat.mul_le_mul_of_nonneg_right h.1 hb
    have h2 := Rat.mul_le_mul_of_nonneg_right h.2 hb
    apply qabs_le <;> grind
  · have hb' : 0 ≤ -b := by grind
    rw [qabs_of_neg (q := b) (by grind)]
    have h1 := Rat.mul_le_mul_of_nonneg_right h.1 hb'
    have h2 := Rat.mul_le_mul_of_nonneg_right h.2 hb'
    apply qabs_le <;> grind

theorem qabs_mul (x y : Rat) : qabs (x * y) = qabs x * qabs y := by
  by_cases hx : 0 ≤ x <;> by_cases hy : 0 ≤ y
  · rw [qabs_of_nonneg hx, qabs_of_nonneg hy, qabs_of_nonneg (Rat.mul_nonneg hx hy)]
  · have h := Rat.mul_nonneg hx (show 0 ≤ -y by grind)
    rw [qabs_of_nonneg hx, qabs_of_neg (q := y) (by grind)]
    rw [← qabs_neg, qabs_of_nonneg (by grind)]; grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) hy
    rw [qabs_of_nonneg hy, qabs_of_neg (q := x) (by grind)]
    rw [← qabs_neg, qabs_of_nonneg (by grind)]; grind
  · have h := Rat.mul_nonneg (show 0 ≤ -x by grind) (show 0 ≤ -y by grind)
    rw [qabs_of_neg (q := x) (by grind), qabs_of_neg (q := y) (by grind)]
    rw [qabs_of_nonneg (by grind)]; grind

theorem sumTo_lin (n : Nat) (f g : Nat → Rat) (c : Rat) :
    sumTo n (fun p => f p - c * g p) = sumTo n f - c * sumTo n g := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_add (n : Nat) (f g : Nat → Rat) :
    sumTo n (fun p => f p + g p) = sumTo n f + sumTo n g := by
  induction n with
  | zero => simp only [sumTo]; grind
  | succ n ih => simp only [sumTo]; rw [ih]; grind

theorem sumTo_single (n q : Nat) (v : Rat) (hq : q < n) :
    sumTo n (fun p => if p = q then v else 0) = v := by
  induction n with
  | zero => omega
  | succ n ih =>
    simp only [sumTo]
    by_cases h : q = n
    · subst h
      have : sumTo q (fun p => if p = q then v else 0) = 0 := by
        have hz : ∀ r, r ≤ q → sumTo r (fun p => if p = q then v else 0) = 0 := by
          intro r
          induction r with
          | zero => intro _; rfl
          | succ r ihr =>
            intro hr; simp only [sumTo]; rw [ihr (by omega)]
            have : r ≠ q := by omega
            simp [this]; grind
        exact hz q (Nat.le_refl q)
      rw [this]; simp; grind
    · rw [ih (by omega)]; simp [Ne.symm h]; grind

theorem rowDot_elim (act : Nat → Bool) (a : Nat → Nat → Rat) (i j n : Nat) (x : Nat → Rat)
    (k : Nat) :
    rowDot (elim act a i j) n x k =
      if act k = true ∧ k ≠ i then rowDot a n x k - mult a i j k * rowDot a n x i
      else rowDot a n x k := by
  unfold rowDot elim
  by_cases h : act k = true ∧ k ≠ i
  · rw [ite_eq_left h, ← sumTo_lin]; congr 1; funext p; rw [ite_eq_left h]; grind
  · rw [ite_eq_right h]; congr 1; funext p; rw [ite_eq_right h]

theorem cnt_congr (m : Nat) (f g : Nat → Bool) (h : ∀ k, k < m → f k = g k) :
    cnt m f = cnt m g := by
  induction m with
  | zero => rfl
  | succ m ih =>
    simp only [cnt]; rw [ih (fun k hk => h k (by omega)), h m (by omega)]

theorem cnt_mono (m : Nat) (f g : Nat → Bool) (h : ∀ k, k < m → f k = true → g k = true) :
    cnt m f ≤ cnt m g := by
  induction m with
  | zero => exact Nat.le_refl 0
  | succ m ih =>
    simp only [cnt]
    have := ih (fun k hk => h k (by omega))
    have hm := h m (by omega)
    cases hf : f m <;> cases hg : g m <;> simp_all <;> omega

theorem cnt_false (n : Nat) : cnt n (fun _ => false) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [cnt]; rw [ih]; rfl

theorem cnt_and_const (n : Nat) (c : Bool) (g : Nat → Bool) :
    cnt n (fun p => c && g p) = if c then cnt n g else 0 := by
  cases c
  · simp only [Bool.false_and]; rw [cnt_false]; rfl
  · simp only [Bool.true_and]; rfl

theorem nsum_mono (m : Nat) (f g : Nat → Nat) (h : ∀ k, k < m → f k ≤ g k) :
    nsum m f ≤ nsum m g := by
  induction m with
  | zero => exact Nat.le_refl 0
  | succ m ih =>
    simp only [nsum]
    have := ih (fun k hk => h k (by omega))
    have := h m (by omega)
    omega

theorem nsum_ite (m C : Nat) (A : Nat → Bool) :
    nsum m (fun k => if A k then C else 0) = cnt m A * C := by
  induction m with
  | zero => simp [nsum, cnt]
  | succ m ih =>
    simp only [nsum, cnt]; rw [ih]
    cases A m <;> simp [Nat.add_mul]

theorem cnt_remove (m i : Nat) (f : Nat → Bool) (hi : i < m) (hf : f i = true) :
    cnt m (fun k => f k && decide (k ≠ i)) + 1 = cnt m f := by
  induction m with
  | zero => omega
  | succ m ih =>
    simp only [cnt]
    by_cases h : i = m
    · subst h
      rw [cnt_congr i (fun k => f k && decide (k ≠ i)) f (fun k hk => by
        have : k ≠ i := by omega
        simp [this])]
      simp [hf]
    · have := ih (by omega)
      have hne : m ≠ i := fun e => h e.symm
      have hd : (if (f m && decide (m ≠ i)) = true then 1 else 0) =
          (if f m = true then 1 else 0 : Nat) := by
        by_cases hfm : f m = true <;> simp [hfm, hne]
      rw [hd]; omega

/-! ## E1. One elimination step -/

/-- E1 (a). The pivot position is eliminated from every updated row. -/
theorem e1_pivot_column_zero (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k : Nat)
    (hp : a i j ≠ 0) (hk : act k = true) (hki : k ≠ i) : elim act a i j k j = 0 := by
  unfold elim mult
  rw [ite_eq_left ⟨hk, hki⟩, Rat.div_mul_cancel hp]; grind

/-- E1 (b). The row of `B` is the reduced row plus its multiplier times the U row (for every
row: on a kept row it is `a' = a`, and the identity is read with `ℓ = 0`). -/
theorem e1_recover_row (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k p : Nat)
    (hk : act k = true) (hki : k ≠ i) :
    a k p = elim act a i j k p + mult a i j k * a i p := by
  unfold elim; rw [ite_eq_left ⟨hk, hki⟩]; grind

/-- E1 (c). The updated entry is the Schur complement entry `a k p − a k j · a i p / a i j`
(for every `p`; at `p = j` it is 0 by E1 (a)). -/
theorem e1_schur_entry (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k p : Nat)
    (hk : act k = true) (hki : k ≠ i) :
    elim act a i j k p = a k p - a k j * a i p / a i j := by
  unfold elim mult; rw [ite_eq_left ⟨hk, hki⟩]; simp only [Rat.div_def]; grind

/-! ## E2. The step keeps the solutions -/

/-- E2. One step: `x` solves `B x = b` exactly when it solves the stepped system (the rows of
`elim`, right-hand side `elimRhs`: row `i` and kept rows unchanged, every updated row `k`
with `b k − ℓ_k b i`).  No hypothesis on the pivot: it holds for every multiplier. -/
theorem e2_step_keeps_solutions (act : Nat → Bool) (a : Nat → Nat → Rat) (b : Nat → Rat)
    (i j m n : Nat) (x : Nat → Rat) (hi : i < m) :
    Solves a b m n x ↔ Solves (elim act a i j) (elimRhs act a i j b) m n x := by
  constructor
  · intro h k hk
    rw [rowDot_elim]; unfold elimRhs
    by_cases hc : act k = true ∧ k ≠ i
    · rw [ite_eq_left hc, ite_eq_left hc, h k hk, h i hi]
    · rw [ite_eq_right hc, ite_eq_right hc, h k hk]
  · intro h
    have hii : rowDot a n x i = b i := by
      have := h i hi
      rw [rowDot_elim] at this; unfold elimRhs at this
      have hc : ¬ (act i = true ∧ i ≠ i) := fun e => e.2 rfl
      rw [ite_eq_right hc, ite_eq_right hc] at this; exact this
    intro k hk
    have := h k hk
    rw [rowDot_elim] at this; unfold elimRhs at this
    by_cases hc : act k = true ∧ k ≠ i
    · rw [ite_eq_left hc, ite_eq_left hc, hii] at this; grind
    · rw [ite_eq_right hc, ite_eq_right hc] at this; exact this

/-- E2, as the brief words it, for the first step (every row active): `x` solves `B x = b`
exactly when it solves row `i` and, for every `k ≠ i`, `Σ_p a' k p x p = b k − ℓ_k b i`. -/
theorem e2_step_keeps_solutions_rows (a : Nat → Nat → Rat) (b : Nat → Rat)
    (i j m n : Nat) (x : Nat → Rat) (hi : i < m) :
    Solves a b m n x ↔
      (rowDot a n x i = b i ∧
        ∀ k, k < m → k ≠ i →
          rowDot (elim (fun _ => true) a i j) n x k = b k - mult a i j k * b i) := by
  constructor
  · intro h
    refine ⟨h i hi, fun k hk hki => ?_⟩
    rw [rowDot_elim, ite_eq_left ⟨rfl, hki⟩, h k hk, h i hi]
  · intro ⟨hi', h⟩ k hk
    by_cases hki : k = i
    · subst hki; exact hi'
    · have := h k hk hki
      rw [rowDot_elim, ite_eq_left ⟨rfl, hki⟩, hi'] at this
      grind

/-- A run of steps: each pivot `(i, j)` updates the active rows other than `i`, then row `i`
leaves the active set. -/
def runSteps : List (Nat × Nat) → (Nat → Bool) → (Nat → Nat → Rat) → (Nat → Rat) →
    (Nat → Nat → Rat) × (Nat → Rat)
  | [], _, a, b => (a, b)
  | (i, j) :: s, act, a, b =>
      runSteps s (fun k => act k && decide (k ≠ i)) (elim act a i j) (elimRhs act a i j b)

/-- E2, by induction over a list of steps (pivot rows inside `0..m-1`). -/
theorem e2_steps_keep_solutions (s : List (Nat × Nat)) (act : Nat → Bool)
    (a : Nat → Nat → Rat) (b : Nat → Rat) (m n : Nat) (x : Nat → Rat)
    (hs : ∀ st, st ∈ s → st.1 < m) :
    Solves a b m n x ↔ Solves (runSteps s act a b).1 (runSteps s act a b).2 m n x := by
  induction s generalizing act a b with
  | nil => exact Iff.rfl
  | cons st s ih =>
    obtain ⟨i, j⟩ := st
    simp only [runSteps]
    rw [e2_step_keeps_solutions act a b i j m n x (hs (i, j) (List.mem_cons_self ..))]
    exact ih _ _ _ (fun st h => hs st (List.mem_cons_of_mem _ h))

/-! ## E3. A position singleton -/

/-- E3. Position `j` has one active entry, in row `i`: every multiplier of an active row is 0. -/
theorem e3_position_singleton_mult_zero (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat)
    (hs : ∀ k, act k = true → k ≠ i → a k j = 0) :
    ∀ k, act k = true → k ≠ i → mult a i j k = 0 := by
  intro k hk hki; unfold mult; rw [hs k hk hki]; grind

/-- E3. ... and no row changes: no elimination, no fill, an empty eta. -/
theorem e3_position_singleton_no_change (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat)
    (hs : ∀ k, act k = true → k ≠ i → a k j = 0) :
    ∀ k p, elim act a i j k p = a k p := by
  intro k p; unfold elim
  by_cases hc : act k = true ∧ k ≠ i
  · rw [ite_eq_left hc, e3_position_singleton_mult_zero act a i j hs k hc.1 hc.2]; grind
  · rw [ite_eq_right hc]

/-! ## E4. A row singleton -/

/-- E4. Row `i` has one entry, in position `j`: outside position `j` nothing changes. -/
theorem e4_row_singleton_keeps_others (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat)
    (hs : ∀ p, p ≠ j → a i p = 0) :
    ∀ k p, p ≠ j → elim act a i j k p = a k p := by
  intro k p hp; unfold elim
  by_cases hc : act k = true ∧ k ≠ i
  · rw [ite_eq_left hc, hs p hp]; grind
  · rw [ite_eq_right hc]

/-- E4. ... the active rows lose their entry in `j`, and the eta holds the column below the
pivot divided by it. -/
theorem e4_row_singleton_column_zero (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat)
    (hp : a i j ≠ 0) :
    ∀ k, act k = true → k ≠ i → elim act a i j k j = 0 ∧ mult a i j k = a k j / a i j :=
  fun k hk hki => ⟨e1_pivot_column_zero act a i j k hp hk hki, rfl⟩

/-- E4. ... the U row is the pivot alone. -/
theorem e4_row_singleton_u_row (act : Nat → Bool) (a : Nat → Nat → Rat) (i j : Nat)
    (hs : ∀ p, p ≠ j → a i p = 0) :
    ∀ p, elim act a i j i p = if p = j then a i j else 0 := by
  intro p; unfold elim
  rw [ite_eq_right (fun e => e.2 rfl)]
  by_cases h : p = j
  · subst h; simp
  · rw [ite_eq_right h, hs p h]

/-! ## E5. Fill only where both patterns meet -/

/-- E5. An entry changes only where row `k` has an entry in the pivot position and the pivot
row has an entry in `p`. -/
theorem e5_change_needs_both (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k p : Nat)
    (h : elim act a i j k p ≠ a k p) : act k = true ∧ k ≠ i ∧ a k j ≠ 0 ∧ a i p ≠ 0 := by
  unfold elim at h
  by_cases hc : act k = true ∧ k ≠ i
  · rw [ite_eq_left hc] at h
    refine ⟨hc.1, hc.2, ?_, ?_⟩
    · intro hz; apply h; unfold mult; rw [hz]; grind
    · intro hz; apply h; rw [hz]; grind
  · rw [ite_eq_right hc] at h; exact absurd rfl h

/-- E5. A new nonzero (fill) needs both patterns, and lies outside the pivot position. -/
theorem e5_fill_needs_both (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k p : Nat)
    (hp : a i j ≠ 0) (h0 : a k p = 0) (h1 : elim act a i j k p ≠ 0) :
    act k = true ∧ k ≠ i ∧ a k j ≠ 0 ∧ p ≠ j ∧ a i p ≠ 0 := by
  have h := e5_change_needs_both act a i j k p (by rw [h0]; exact h1)
  refine ⟨h.1, h.2.1, h.2.2.1, ?_, h.2.2.2⟩
  intro hpj; rw [hpj] at h1; exact h1 (e1_pivot_column_zero act a i j k hp h.1 h.2.1)

/-- `fill k p`: a zero of `B` that the step makes nonzero. -/
def fill (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k p : Nat) : Bool :=
  decide (a k p = 0) && decide (elim act a i j k p ≠ 0)

/-- E5, the count: over `m` rows and `n` positions, the fill is at most
`(rowCount − 1)·(colCount − 1)`, with `rowCount` the active entries of the pivot position
(pivot included) and `colCount` the entries of the pivot row (pivot included). -/
theorem e5_fill_count (act : Nat → Bool) (a : Nat → Nat → Rat) (i j m n : Nat)
    (hi : i < m) (hj : j < n) (hact : act i = true) (hp : a i j ≠ 0) :
    nsum m (fun k => cnt n (fun p => fill act a i j k p)) ≤
      (cnt m (fun k => act k && decide (a k j ≠ 0)) - 1) *
      (cnt n (fun p => decide (a i p ≠ 0)) - 1) := by
  let A : Nat → Bool := fun k => (act k && decide (a k j ≠ 0)) && decide (k ≠ i)
  let B : Nat → Bool := fun p => decide (a i p ≠ 0) && decide (p ≠ j)
  have hA := cnt_remove m i (fun k => act k && decide (a k j ≠ 0)) hi (by simp [hact, hp])
  have hB := cnt_remove n j (fun p => decide (a i p ≠ 0)) hj (by simp [hp])
  have step1 : nsum m (fun k => cnt n (fun p => fill act a i j k p)) ≤
      nsum m (fun k => cnt n (fun p => A k && B p)) := by
    apply nsum_mono; intro k _; apply cnt_mono; intro p _ hf
    unfold fill at hf
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hf
    have := e5_fill_needs_both act a i j k p hp hf.1 hf.2
    simp [A, B, this.1, this.2.1, this.2.2.1, this.2.2.2.1, this.2.2.2.2]
  have step2 : nsum m (fun k => cnt n (fun p => A k && B p)) = cnt m A * cnt n B := by
    rw [show (fun k => cnt n (fun p => A k && B p)) = (fun k => if A k then cnt n B else 0)
      from funext (fun k => cnt_and_const n (A k) B)]
    exact nsum_ite m (cnt n B) A
  have eA : cnt m A = cnt m (fun k => act k && decide (a k j ≠ 0)) - 1 := by
    simp only [A]; omega
  have eB : cnt n B = cnt n (fun p => decide (a i p ≠ 0)) - 1 := by
    simp only [B]; omega
  rw [← eA, ← eB, ← step2]; exact step1

/-! ## E6. The threshold bounds the multipliers -/

/-- E6 (a). `|a i j| ≥ u·|a k j|` with `u > 0` gives `|ℓ_k| ≤ 1/u`. -/
theorem e6_threshold_mult (a : Nat → Nat → Rat) (i j k : Nat) (u : Rat) (hu : 0 < u)
    (hp : a i j ≠ 0) (ht : u * qabs (a k j) ≤ qabs (a i j)) :
    qabs (mult a i j k) ≤ 1 / u := by
  have hl : mult a i j k * a i j = a k j := by unfold mult; exact Rat.div_mul_cancel hp
  have habs : qabs (mult a i j k) * qabs (a i j) = qabs (a k j) := by
    rw [← qabs_mul, hl]
  have hpos := qabs_pos hp
  have hul : u * qabs (mult a i j k) ≤ 1 := by
    apply Classical.byContradiction; intro hc
    have := Rat.mul_lt_mul_of_pos_right (show 1 < u * qabs (mult a i j k) by grind) hpos
    have e : u * qabs (mult a i j k) * qabs (a i j) = u * qabs (a k j) := by
      rw [Rat.mul_assoc, habs]
    grind
  apply Classical.byContradiction; intro hc
  have := Rat.mul_lt_mul_of_pos_left (show 1 / u < qabs (mult a i j k) by grind) hu
  have hc1 : u * (1 / u) = 1 := by
    have := Rat.div_mul_cancel (a := 1) (show u ≠ 0 by grind); grind
  grind

/-- E6 (a), the example `u = 1/10`: the multiplier is at most 10 in magnitude. -/
theorem e6_threshold_tenth (a : Nat → Nat → Rat) (i j k : Nat)
    (hp : a i j ≠ 0) (ht : (1/10 : Rat) * qabs (a k j) ≤ qabs (a i j)) :
    qabs (mult a i j k) ≤ 10 := by
  have := e6_threshold_mult a i j k (1/10) (by decide +kernel) hp ht
  have h : (1 : Rat) / (1 / 10) = 10 := by decide +kernel
  rw [h] at this; exact this

/-- E6 (b). The growth of one entry: `|a' k p| ≤ |a k p| + (1/u)·|a i p|`. -/
theorem e6_threshold_growth (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k p : Nat) (u : Rat)
    (hu : 0 < u) (hp : a i j ≠ 0) (ht : u * qabs (a k j) ≤ qabs (a i j)) :
    qabs (elim act a i j k p) ≤ qabs (a k p) + 1 / u * qabs (a i p) := by
  unfold elim
  have hm := qabs_mul_le (a i p) (e6_threshold_mult a i j k u hu hp ht)
  have h0 := qabs_nonneg (a k p)
  have h1 := qabs_nonneg (a i p)
  have h2 : 0 ≤ 1 / u * qabs (a i p) := by
    have : 0 ≤ 1 / u := by
      apply Classical.byContradiction; intro hc
      have := Rat.mul_lt_mul_of_pos_left (show 1 / u < 0 by grind) hu
      have := Rat.div_mul_cancel (a := 1) (show u ≠ 0 by grind); grind
    exact Rat.mul_nonneg this h1
  split
  · have := qabs_add_le (a k p) (-(mult a i j k * a i p))
    rw [qabs_neg] at this
    rw [show a k p - mult a i j k * a i p = a k p + -(mult a i j k * a i p) by grind]
    grind
  · grind

/-- E6 (c). The entry of largest magnitude in its column passes the threshold for every
`u ≤ 1` (in particular every `0 < u ≤ 1`). -/
theorem e6_largest_passes (a : Nat → Nat → Rat) (i j : Nat) (u : Rat)
    (hu1 : u ≤ 1) (k : Nat) (hmax : qabs (a k j) ≤ qabs (a i j)) :
    u * qabs (a k j) ≤ qabs (a i j) := by
  have h := Rat.mul_nonneg (show 0 ≤ 1 - u by grind) (qabs_nonneg (a k j))
  grind

theorem exists_max (f : Nat → Rat) : ∀ m, 0 < m → ∃ i, i < m ∧ ∀ k, k < m → f k ≤ f i := by
  intro m
  induction m with
  | zero => intro h; omega
  | succ m ih =>
    intro _
    by_cases hm : m = 0
    · subst hm
      refine ⟨0, by omega, fun k hk => ?_⟩
      have : k = 0 := by omega
      subst this; grind
    · obtain ⟨i, hi, h⟩ := ih (by omega)
      by_cases hc : f m ≤ f i
      · exact ⟨i, by omega, fun k hk => by
          by_cases hk' : k = m
          · subst hk'; exact hc
          · exact h k (by omega)⟩
      · exact ⟨m, by omega, fun k hk => by
          by_cases hk' : k = m
          · subst hk'; grind
          · have := h k (by omega); grind⟩

/-- E6 (d). A position with a nonzero active entry always has a candidate: an active row
whose entry is nonzero and passes the threshold against every active entry of the column. -/
theorem e6_candidate_exists (act : Nat → Bool) (a : Nat → Nat → Rat) (j m : Nat) (u : Rat)
    (hu1 : u ≤ 1) (k0 : Nat) (hk0 : k0 < m) (ha0 : act k0 = true)
    (hnz : a k0 j ≠ 0) :
    ∃ i, i < m ∧ act i = true ∧ a i j ≠ 0 ∧
      ∀ k, k < m → act k = true → u * qabs (a k j) ≤ qabs (a i j) := by
  let f : Nat → Rat := fun k => if act k = true then qabs (a k j) else 0
  obtain ⟨i, hi, hmax⟩ := exists_max f m (by omega)
  have hpos := qabs_pos hnz
  have hf0 : 0 < f i := by
    have := hmax k0 hk0; simp only [f, ha0, ite_true] at this; grind
  have hacti : act i = true := by
    apply Classical.byContradiction; intro h
    simp only [f, h, ite_false] at hf0; grind
  refine ⟨i, hi, hacti, ?_, ?_⟩
  · intro hz; simp only [f, hacti, ite_true, hz] at hf0; unfold qabs at hf0; grind
  · intro k hk hak
    have := hmax k hk; simp only [f, hak, hacti, ite_true] at this
    exact e6_largest_passes a i j u hu1 k this

/-! ## E7. The examples the tests stand on, by computation -/

/-- A matrix from its rows (missing entries are 0). -/
def ofRows (rows : List (List Rat)) : Nat → Nat → Rat := fun k p => (rows.getD k []).getD p 0

def allAct : Nat → Bool := fun _ => true

/-- `drop act i`: row `i` leaves the active set. -/
def drop (act : Nat → Bool) (i : Nat) : Nat → Bool := fun k => act k && decide (k ≠ i)

def D3 : Nat → Nat → Rat := ofRows [[2, 1, 1], [4, 3, 3], [8, 7, 9]]

/-- E7 (a). The dense 3 × 3 rows (2,1,1), (4,3,3), (8,7,9), pivot (row 0, position 0):
multipliers 2 and 4; the rows become (0,1,1) and (0,3,5): the Schur complement is
[[1,1],[3,5]]. -/
theorem e7a_dense_schur :
    mult D3 0 0 1 = 2 ∧ mult D3 0 0 2 = 4 ∧
    (∀ k, k < 3 → ∀ p, p < 3 →
      elim allAct D3 0 0 k p = ofRows [[2, 1, 1], [0, 1, 1], [0, 3, 5]] k p) := by
  decide +kernel

def C3 : Nat → Nat → Rat := ofRows [[2, 1, 0], [4, 2, 1], [0, 1, 1]]

/-- E7 (b). Rows (2,1,0), (4,2,1), (0,1,1), pivot (row 0, position 0): the update of row 1
cancels exactly in position 1 and row 1 becomes (0,0,1), a row singleton in position 2;
row 2 is untouched (multiplier 0). -/
theorem e7b_cancel_row_singleton :
    (∀ k, k < 3 → ∀ p, p < 3 →
      elim allAct C3 0 0 k p = ofRows [[2, 1, 0], [0, 0, 1], [0, 1, 1]] k p) ∧
    mult C3 0 0 1 = 2 ∧ mult C3 0 0 2 = 0 ∧
    (∀ p, p < 3 → p ≠ 2 → elim allAct C3 0 0 1 p = 0) ∧ elim allAct C3 0 0 1 2 ≠ 0 := by
  decide +kernel

def L4 : Nat → Nat → Rat := ofRows [[2, 0, 0, 0], [1, 3, 0, 0], [4, 5, 6, 0], [7, 8, 9, 10]]
def L4a := elim allAct L4 0 0
def L4b := elim (drop allAct 0) L4a 1 1
def L4c := elim (drop (drop allAct 0) 1) L4b 2 2

/-- E7 (c), lower triangular. The pivots (0,0), (1,1), (2,2) are row singletons at their
step (the pivot row is zero outside the pivot position, over the 4 positions); the etas are
the columns below the pivots divided by them: (1/2, 2, 7/2), (5/3, 8/3), (3/2); the last
step leaves the diagonal (2, 3, 6, 10): every U row is its pivot alone. -/
theorem e7c_lower_triangular :
    (∀ p, p < 4 → p ≠ 0 → L4 0 p = 0) ∧
    (∀ p, p < 4 → p ≠ 1 → L4a 1 p = 0) ∧
    (∀ p, p < 4 → p ≠ 2 → L4b 2 p = 0) ∧
    (∀ p, p < 4 → p ≠ 3 → L4c 3 p = 0) ∧
    mult L4 0 0 1 = 1/2 ∧ mult L4 0 0 2 = 2 ∧ mult L4 0 0 3 = 7/2 ∧
    mult L4a 1 1 2 = 5/3 ∧ mult L4a 1 1 3 = 8/3 ∧ mult L4b 2 2 3 = 3/2 ∧
    (∀ k, k < 4 → mult L4 0 0 k = L4 k 0 / L4 0 0) ∧
    (∀ k, k < 4 → ∀ p, p < 4 →
      L4c k p = ofRows [[2, 0, 0, 0], [0, 3, 0, 0], [0, 0, 6, 0], [0, 0, 0, 10]] k p) := by
  decide +kernel

def U4 : Nat → Nat → Rat := ofRows [[2, 1, 4, 7], [0, 3, 5, 8], [0, 0, 6, 9], [0, 0, 0, 10]]

/-- E7 (c), upper triangular. The pivots (0,0), (1,1), (2,2), (3,3) are position singletons
in the active rows (rows below the pivot have 0 there), every multiplier is 0 (empty etas),
and the run of the four steps leaves the matrix as it was. -/
theorem e7c_upper_triangular :
    (∀ t, t < 4 → ∀ k, k < 4 → t < k → U4 k t = 0 ∧ mult U4 t t k = 0) ∧
    (∀ k, k < 4 → ∀ p, p < 4 →
      (runSteps [(0, 0), (1, 1), (2, 2), (3, 3)] allAct U4 (fun _ => 0)).1 k p = U4 k p) := by
  decide +kernel

/-! ## E8. Where the claims stop -/

def S2 : Nat → Nat → Rat := ofRows [[1, 2], [2, 4]]
def xS2 : Nat → Rat := fun p => if p = 0 then 2 else if p = 1 then -1 else 0

/-- E8 (a), the example: rows (1,2), (2,4); after the pivot (0,0) the remaining active
entry (row 1, position 1) is 0, and (2, −1) is a nonzero vector in the null space. -/
theorem e8a_singular_example :
    elim allAct S2 0 0 1 1 = 0 ∧ elim allAct S2 0 0 1 0 = 0 ∧
    xS2 0 ≠ 0 ∧ Solves S2 (fun _ => 0) 2 2 xS2 := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel, ?_⟩
  have h : ∀ k, k < 2 → rowDot S2 2 xS2 k = 0 := by decide +kernel
  exact h

/-- E8 (a), in general for one step from `B` (all rows active): if after the pivot `(i, j)`
a position `q ≠ j` is zero in every other row, then `x = e_q − (a i q / a i j)·e_j` is a
nonzero vector with `B x = 0`: `B` is singular. -/
theorem e8a_singular_one_step (a : Nat → Nat → Rat) (i j q m n : Nat)
    (hj : j < n) (hq : q < n) (hjq : j ≠ q) (hp : a i j ≠ 0)
    (hz : ∀ k, k < m → k ≠ i → elim allAct a i j k q = 0) :
    (fun p => if p = q then (1 : Rat) else if p = j then -(a i q / a i j) else 0) q ≠ 0 ∧
    Solves a (fun _ => 0) m n
      (fun p => if p = q then (1 : Rat) else if p = j then -(a i q / a i j) else 0) := by
  refine ⟨by simp, ?_⟩
  intro k hk
  unfold rowDot
  have hpt : (fun p => a k p * (if p = q then (1 : Rat) else if p = j then -(a i q / a i j) else 0)) =
      (fun p => (if p = q then a k q else 0) + (if p = j then a k j * -(a i q / a i j) else 0)) := by
    funext p
    by_cases h1 : p = q
    · subst h1; (simp [Ne.symm hjq]) <;> grind
    · by_cases h2 : p = j
      · subst h2; (simp [h1]) <;> grind
      · (simp [h1, h2]) <;> grind
  rw [hpt, sumTo_add, sumTo_single n q _ hq, sumTo_single n j _ hj]
  by_cases hki : k = i
  · subst hki
    have := Rat.div_mul_cancel (a := a k q) hp
    simp only [Rat.div_def] at this ⊢; grind
  · have := hz k hk hki
    unfold elim mult at this
    rw [ite_eq_left ⟨rfl, hki⟩] at this
    simp only [Rat.div_def] at this ⊢; grind

def T2 : Nat → Nat → Rat := ofRows [[1, 0], [0, 1 / 1000000000000]]
def T2inv : Nat → Nat → Rat := ofRows [[1, 0], [0, 1000000000000]]

/-- E8 (b). Rows (1,0), (0,10⁻¹²) form an invertible matrix (its inverse is given, and the
product is the identity), yet the second pivot is below 10⁻¹¹ times the largest entry (1):
a relative singularity tolerance of 10⁻¹¹ refuses an invertible matrix. -/
theorem e8b_tolerance_refuses_invertible :
    (∀ k, k < 2 → ∀ p, p < 2 →
      sumTo 2 (fun r => T2 k r * T2inv r p) = if k = p then 1 else 0) ∧
    elim allAct T2 0 0 1 1 = 1 / 1000000000000 ∧
    qabs (elim allAct T2 0 0 1 1) < (1 / 100000000000) * T2 0 0 := by
  decide +kernel

/-- `dropAt a' k0 p0`: the entry `(k0, p0)` replaced by 0 (a dropped small entry). -/
def dropAt (a' : Nat → Nat → Rat) (k0 p0 : Nat) : Nat → Nat → Rat :=
  fun k p => if k = k0 ∧ p = p0 then 0 else a' k p

/-- E8 (c). Dropping is an error, not an identity: after `a' k0 p0` is replaced by 0, the
row recovered by E1 differs from the row of `B` by exactly `a' k0 p0` in position `p0` and
nowhere else. -/
theorem e8c_drop_error (act : Nat → Bool) (a : Nat → Nat → Rat) (i j k0 p0 : Nat)
    (hk : act k0 = true) (hki : k0 ≠ i) :
    ∀ p, a k0 p - (dropAt (elim act a i j) k0 p0 k0 p + mult a i j k0 * a i p) =
      if p = p0 then elim act a i j k0 p0 else 0 := by
  intro p
  have hr := e1_recover_row act a i j k0 p hk hki
  unfold dropAt
  by_cases h : p = p0
  · subst h; rw [ite_eq_left ⟨rfl, rfl⟩, ite_eq_left rfl]; grind
  · rw [ite_eq_right (fun e => h e.2), ite_eq_right h]; grind

def Z2 : Nat → Nat → Rat := ofRows [[0, 1], [1, 1]]

/-- E8 (d), REFUTING the wording "with a pivot of 0 the formulas of E1 do not recover the
row".  The recovery `a k p = a' k p + ℓ·a i p` holds for EVERY multiplier `ℓ` (it is an
identity of the update), and on rows (0,1), (1,1) with pivot (0,0) Lean's multiplier
`1/0 = 0` leaves `a' = a` and recovers row 1 exactly. -/
theorem e8d_zero_pivot_recovery_holds :
    (∀ (x y ℓ : Rat), x = (x - ℓ * y) + ℓ * y) ∧
    mult Z2 0 0 1 = 0 ∧
    (∀ p, p < 2 → Z2 1 p = elim allAct Z2 0 0 1 p + mult Z2 0 0 1 * Z2 0 p) := by
  refine ⟨fun x y ℓ => by grind, by decide +kernel, by decide +kernel⟩

/-- E8 (d), the true statement: with a pivot of 0 no multiplier eliminates the position (E1 (a)
fails: `a k j − ℓ·0 = a k j ≠ 0` for every `ℓ`), so the step does not reduce the matrix and
the U row has a zero on its diagonal; on rows (0,1), (1,1) the entry (1, 0) stays 1. -/
theorem e8d_zero_pivot_no_elimination :
    (∀ (a : Nat → Nat → Rat) (i j k : Nat), a i j = 0 → a k j ≠ 0 →
      ∀ ℓ : Rat, a k j - ℓ * a i j ≠ 0) ∧
    elim allAct Z2 0 0 1 0 = 1 := by
  refine ⟨fun a i j k h0 h1 ℓ => by rw [h0]; grind, by decide +kernel⟩

def Eps (ε : Rat) : Nat → Nat → Rat := ofRows [[ε, 1], [1, 1]]

/-- E8 (e). Without the threshold the multiplier is unbounded: rows (ε,1), (1,1) with pivot
ε give `ℓ = 1/ε` (with ε = 1/1000, ℓ = 1000 and the entry (1,1) becomes −999), and for every
bound `M` some ε > 0 gives `ℓ > M`. -/
theorem e8e_unbounded_multiplier :
    (∀ ε : Rat, mult (Eps ε) 0 0 1 = 1 / ε) ∧
    mult (Eps (1/1000)) 0 0 1 = 1000 ∧ elim allAct (Eps (1/1000)) 0 0 1 1 = -999 ∧
    (∀ M : Rat, ∃ ε : Rat, 0 < ε ∧ M < mult (Eps ε) 0 0 1) := by
  refine ⟨fun ε => rfl, by decide +kernel, by decide +kernel, ?_⟩
  intro M
  have hx : 0 < qabs M + 1 := by have := qabs_nonneg M; grind
  have hne : qabs M + 1 ≠ 0 := by grind
  have hc : 1 / (qabs M + 1) * (qabs M + 1) = 1 := Rat.div_mul_cancel hne
  refine ⟨1 / (qabs M + 1), ?_, ?_⟩
  · apply Classical.byContradiction; intro h
    have := Rat.mul_le_mul_of_nonneg_right (show 1 / (qabs M + 1) ≤ 0 by grind)
      (show 0 ≤ qabs M + 1 by grind)
    grind
  · show M < 1 / (1 / (qabs M + 1))
    rw [Rat.div_def, Rat.div_def, Rat.one_mul, Rat.one_mul, Rat.inv_inv]
    have := le_qabs M; grind

/-! ## Axioms -/

#print axioms e1_pivot_column_zero
#print axioms e1_recover_row
#print axioms e1_schur_entry
#print axioms e2_step_keeps_solutions
#print axioms e2_step_keeps_solutions_rows
#print axioms e2_steps_keep_solutions
#print axioms e3_position_singleton_mult_zero
#print axioms e3_position_singleton_no_change
#print axioms e4_row_singleton_keeps_others
#print axioms e4_row_singleton_column_zero
#print axioms e4_row_singleton_u_row
#print axioms e5_change_needs_both
#print axioms e5_fill_needs_both
#print axioms e5_fill_count
#print axioms e6_threshold_mult
#print axioms e6_threshold_tenth
#print axioms e6_threshold_growth
#print axioms e6_largest_passes
#print axioms e6_candidate_exists
#print axioms e7a_dense_schur
#print axioms e7b_cancel_row_singleton
#print axioms e7c_lower_triangular
#print axioms e7c_upper_triangular
#print axioms e8a_singular_example
#print axioms e8a_singular_one_step
#print axioms e8b_tolerance_refuses_invertible
#print axioms e8c_drop_error
#print axioms e8d_zero_pivot_recovery_holds
#print axioms e8d_zero_pivot_no_elimination
#print axioms e8e_unbounded_multiplier

end SparseLUElimination
