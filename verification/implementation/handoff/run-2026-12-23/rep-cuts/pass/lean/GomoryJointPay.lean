/-
  GomoryJointPay.lean — exact-arithmetic claims behind the joint pay of the free columns of a substituted
  Gomory cut (SPECIFICATION-v0.2.md §6.5 step 4; the finding `freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut`
  of the closing review of group CUT-06).

  The finding.  A free column (no finite bound) whose coefficient carries a rounding error is paid by adding a
  non-negative multiple of a side of ONE row that holds it (`R10_free_column_paid_by_a_row` of
  GomoryFreeColumn.lean).  A row that holds a column already paid is not used again, so where every row holds both
  of two free columns, whichever is paid first takes the rows of the other, and the cut is refused.

  The pay.  p free columns are paid at once by m rows.  Row i is added `lam i` times: at or above 0 times its lower
  side, below 0 times its upper side, so that what is added is never below 0 at a point of the problem.  With
  `T k i` the entry of row i on free column k, exact coefficients `c k` and stored targets `c' k`, the multipliers
  have to solve `c k + Σ_i lam i · T k i = c' k` for every k, EXACTLY: no error may stay on a free column.  The
  code knows neither `c` (only that a computed residual is within `E k`) nor an exact inverse of T.  It has
  * base multipliers `lam0`, and `E k ≥ |c k + Σ_i lam0 i · T k i − c' k|`;
  * any matrix `Y` (an inverse computed in doubles) and `G k l ≥ |δ_kl − Σ_i T k i · Y i l|`, measured;
  * numbers `ζ k ≥ 0` with `E k + Σ_l G k l · ζ l < ζ k` (or both sides 0).
  Then multipliers that solve the system exactly EXIST within `N i = Σ_k |Y i k| · ζ k` of `lam0 i`
  (`J2_the_system_is_solved_near_the_base`), and nothing else about them is needed: the sign of each is known where
  `lam0 i` is `N i` away from 0, every other column and the constant take an error of `N i` times an entry.

  The existence is proved without limits or determinants: a system `z = f + R·z` with `|f| + |R|·ζ < ζ` has a
  solution with `|z| ≤ ζ`, by eliminating one unknown after another (`J1_a_small_system_has_a_solution`).

  What is NOT proved here: nothing about doubles (that `E`, `G`, `N` and the sums are rounded upward is what the
  Swift code has to do, with `Tableau.sumUpward`, `productUpward` and the measured sums); that a computed `Y` passes
  the test (a badly conditioned T fails it, and the row keeps its refusal; `J8_equal_columns_cannot_be_paid` is the
  singular case, where no pay exists); how much strength the pay costs in general (`J5_the_slack_of_the_new_cut`
  gives it exactly: the multipliers times the rows' slacks, 0 where the rows are at their sides).

  Self-contained; core Lean only (no Mathlib); everything over `Rat`.  The `qabs` helpers and `lsum` are copied from
  GomoryFreeColumn.lean.  Concrete numbers are checked by `decide +kernel`.
-/

namespace GomoryJointPay

/-! ## Absolute value (copied) -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind
theorem le_qabs (x : Rat) : x ≤ qabs x := by unfold qabs; split <;> grind
theorem neg_le_qabs (x : Rat) : -x ≤ qabs x := by unfold qabs; split <;> grind
theorem qabs_of_nonneg {x : Rat} (h : 0 ≤ x) : qabs x = x := by unfold qabs; split <;> grind
theorem qabs_of_nonpos {x : Rat} (h : x ≤ 0) : qabs x = -x := by unfold qabs; split <;> grind
theorem qabs_le_elim {x V : Rat} (h : qabs x ≤ V) : -V ≤ x ∧ x ≤ V := by
  unfold qabs at h; split at h <;> grind
theorem qabs_neg (x : Rat) : qabs (-x) = qabs x := by
  unfold qabs; split <;> split <;> grind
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
theorem qabs_zero : qabs 0 = 0 := by unfold qabs; grind
theorem eq_zero_of_qabs_le {x : Rat} (h : qabs x ≤ 0) : x = 0 := by
  obtain ⟨h1, h2⟩ := qabs_le_elim h; grind

/-! ## Sums over the first n numbers, and over lists -/

/-- `rsum n f = Σ_{i < n} f i`. -/
def rsum : Nat → (Nat → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => rsum n f + f n

theorem rsum_congr {f g : Nat → Rat} : ∀ (n : Nat), (∀ i, i < n → f i = g i) → rsum n f = rsum n g
  | 0, _ => rfl
  | n + 1, h => by
    simp only [rsum]
    rw [rsum_congr n (fun i hi => h i (by omega)), h n (by omega)]

theorem rsum_add (f g : Nat → Rat) : ∀ (n : Nat), rsum n (fun i => f i + g i) = rsum n f + rsum n g
  | 0 => by simp only [rsum]; grind
  | n + 1 => by simp only [rsum]; rw [rsum_add f g n]; grind

theorem rsum_mul_left (k : Rat) (f : Nat → Rat) : ∀ (n : Nat), rsum n (fun i => k * f i) = k * rsum n f
  | 0 => by simp only [rsum]; grind
  | n + 1 => by simp only [rsum]; rw [rsum_mul_left k f n]; grind

theorem rsum_zero : ∀ (n : Nat), rsum n (fun _ => 0) = 0
  | 0 => rfl
  | n + 1 => by simp only [rsum]; rw [rsum_zero n]; grind

theorem rsum_le {f g : Nat → Rat} : ∀ (n : Nat), (∀ i, i < n → f i ≤ g i) → rsum n f ≤ rsum n g
  | 0, _ => by simp only [rsum]; exact Rat.le_refl
  | n + 1, h => by
    simp only [rsum]
    have h1 := rsum_le n (fun i hi => h i (by omega))
    have h2 := h n (by omega)
    grind

theorem rsum_nonneg {f : Nat → Rat} (n : Nat) (h : ∀ i, i < n → 0 ≤ f i) : 0 ≤ rsum n f := by
  have h1 := rsum_le (f := fun _ => 0) (g := f) n h
  rw [rsum_zero] at h1
  exact h1

theorem qabs_rsum_le (f : Nat → Rat) : ∀ (n : Nat), qabs (rsum n f) ≤ rsum n (fun i => qabs (f i))
  | 0 => by simp only [rsum]; rw [qabs_zero]; exact Rat.le_refl
  | n + 1 => by
    simp only [rsum]
    have h1 := qabs_rsum_le f n
    have h2 := qabs_add_le (rsum n f) (f n)
    grind

theorem rsum_comm (f : Nat → Nat → Rat) (m : Nat) : ∀ (n : Nat),
    rsum n (fun i => rsum m (fun j => f i j)) = rsum m (fun j => rsum n (fun i => f i j))
  | 0 => by simp only [rsum]; rw [rsum_zero]
  | n + 1 => by
    simp only [rsum]
    rw [rsum_comm f m n, ← rsum_add]

/-- `Σ_{l < p} δ_kl·z l = z k` for `k < p`. -/
theorem rsum_delta (z : Nat → Rat) (k : Nat) : ∀ (p : Nat),
    rsum p (fun l => (if k = l then 1 else 0) * z l) = if k < p then z k else 0
  | 0 => by simp [rsum]
  | p + 1 => by
    simp only [rsum]
    rw [rsum_delta z k p]
    by_cases h1 : k < p
    · have h2 : ¬ k = p := by omega
      have h3 : k < p + 1 := by omega
      simp only [h1, h2, h3, ite_true, ite_false]; grind
    · by_cases h2 : k = p
      · subst h2
        have h3 : k < k + 1 := by omega
        simp only [h1, h3, ite_true, ite_false]; grind
      · have h3 : ¬ k < p + 1 := by omega
        simp only [h1, h2, h3, ite_false]; grind

/-- `lsum xs f = Σ_{x ∈ xs} f x`, in list order. -/
def lsum {α : Type} : List α → (α → Rat) → Rat
  | [], _ => 0
  | x :: xs, f => f x + lsum xs f

/-! ## J1: a system close to `z = f` has a solution -/

/-- One line of the test: `|f k| + Σ_l |R k l|·ζ l` is below `ζ k`, or both are 0. -/
def Below (n : Nat) (R : Nat → Nat → Rat) (f ζ : Nat → Rat) (k : Nat) : Prop :=
  qabs (f k) + rsum n (fun l => qabs (R k l) * ζ l) < ζ k ∨
    (ζ k = 0 ∧ qabs (f k) + rsum n (fun l => qabs (R k l) * ζ l) = 0)

/-- What the elimination of the last unknown does to a line: no larger sum. -/
theorem reduced_line (n : Nat) (R : Nat → Nat → Rat) (f ζ : Nat → Rat) (w : Rat) (k : Nat)
    (hζ : ∀ l, l < n + 1 → 0 ≤ ζ l) (hw : 0 < w)
    (hα : w * (qabs (f n) + rsum n (fun l => qabs (R n l) * ζ l)) ≤ ζ n) :
    qabs (f k + R k n * (w * f n)) +
        rsum n (fun l => qabs (R k l + R k n * (w * R n l)) * ζ l) ≤
      qabs (f k) + rsum (n + 1) (fun l => qabs (R k l) * ζ l) := by
  have hw0 : 0 ≤ w := Rat.le_of_lt hw
  have h1 : qabs (f k + R k n * (w * f n)) ≤ qabs (f k) + qabs (R k n) * (w * qabs (f n)) := by
    have a := qabs_add_le (f k) (R k n * (w * f n))
    rw [qabs_mul, qabs_mul, qabs_of_nonneg hw0] at a
    exact a
  have h2 : rsum n (fun l => qabs (R k l + R k n * (w * R n l)) * ζ l) ≤
      rsum n (fun l => qabs (R k l) * ζ l + (qabs (R k n) * w) * (qabs (R n l) * ζ l)) := by
    apply rsum_le
    intro l hl
    have a := qabs_add_le (R k l) (R k n * (w * R n l))
    rw [qabs_mul (R k n), qabs_mul w, qabs_of_nonneg hw0] at a
    have b := Rat.mul_le_mul_of_nonneg_right a (hζ l (by omega))
    grind
  rw [rsum_add, rsum_mul_left] at h2
  have h3 := Rat.mul_le_mul_of_nonneg_left hα (qabs_nonneg (R k n))
  simp only [rsum]
  grind

/-- **J1 (a small system has a solution).** `z k = f k + Σ_{l < n} R k l·z l` for every `k < n` has a solution with
`|z k| ≤ ζ k`, for any `ζ ≥ 0` with `|f k| + Σ_l |R k l|·ζ l < ζ k` on every line (or both sides 0).  Over the
rationals, by elimination: no limit is taken. -/
theorem J1_a_small_system_has_a_solution : ∀ (n : Nat) (R : Nat → Nat → Rat) (f ζ : Nat → Rat),
    (∀ k, k < n → 0 ≤ ζ k) → (∀ k, k < n → Below n R f ζ k) →
    ∃ z : Nat → Rat, (∀ k, k < n → z k = f k + rsum n (fun l => R k l * z l)) ∧
      (∀ k, k < n → qabs (z k) ≤ ζ k)
  | 0, _, _, _, _, _ => ⟨fun _ => 0, fun k hk => by omega, fun k hk => by omega⟩
  | n + 1, R, f, ζ, hζ, h => by
    have hterm : ∀ l, l < n → 0 ≤ qabs (R n l) * ζ l := fun l hl =>
      Rat.mul_nonneg (qabs_nonneg _) (hζ l (by omega))
    have hS := rsum_nonneg n hterm
    have hf := qabs_nonneg (f n)
    have hr := Rat.mul_nonneg (qabs_nonneg (R n n)) (hζ n (by omega))
    rcases h n (by omega) with hn | ⟨hz, hn⟩
    · -- The last line is strict: the last unknown is eliminated.
      simp only [rsum] at hn
      have hζn : 0 < ζ n := by grind
      have hr1 : qabs (R n n) < 1 := by
        apply Classical.byContradiction
        intro hge
        have := Rat.mul_le_mul_of_nonneg_right (show 1 ≤ qabs (R n n) by grind) (hζ n (by omega))
        grind
      have hd : 0 < 1 - R n n := by have := le_qabs (R n n); grind
      obtain ⟨w, hw1, hw⟩ : ∃ w : Rat, (1 - R n n) * w = 1 ∧ 0 < w :=
        ⟨(1 - R n n)⁻¹, Rat.mul_inv_cancel _ (by grind), Rat.inv_pos.mpr hd⟩
      have hα : w * (qabs (f n) + rsum n (fun l => qabs (R n l) * ζ l)) ≤ ζ n := by
        have a : qabs (f n) + rsum n (fun l => qabs (R n l) * ζ l) ≤ (1 - R n n) * ζ n := by
          have := Rat.mul_le_mul_of_nonneg_right (le_qabs (R n n)) (hζ n (by omega))
          grind
        have b := Rat.mul_le_mul_of_nonneg_left a (Rat.le_of_lt hw)
        have c : w * ((1 - R n n) * ζ n) = ((1 - R n n) * w) * ζ n := by grind
        rw [c, hw1] at b
        grind
      -- The system without the last unknown.
      have hred : ∀ k, k < n → Below n (fun k l => R k l + R k n * (w * R n l))
          (fun k => f k + R k n * (w * f n)) ζ k := by
        intro k hk
        have a := reduced_line n R f ζ w k hζ hw hα
        have b : 0 ≤ qabs (f k + R k n * (w * f n)) +
            rsum n (fun l => qabs (R k l + R k n * (w * R n l)) * ζ l) := by
          have b1 := qabs_nonneg (f k + R k n * (w * f n))
          have b2 : 0 ≤ rsum n (fun l => qabs (R k l + R k n * (w * R n l)) * ζ l) :=
            rsum_nonneg n (fun l hl => Rat.mul_nonneg (qabs_nonneg _) (hζ l (by omega)))
          grind
        rcases h k (by omega) with hk1 | ⟨hk0, hk1⟩
        · left; show _ < ζ k; grind
        · right; exact ⟨hk0, by show _ + _ = (0 : Rat); grind⟩
      obtain ⟨z, hz, hb⟩ := J1_a_small_system_has_a_solution n _ _ ζ (fun k hk => hζ k (by omega)) hred
      -- The last unknown from the others.
      have hsame : ∀ k, rsum n (fun l => R k l * (if l = n then w * (f n + rsum n (fun l => R n l * z l)) else z l)) =
          rsum n (fun l => R k l * z l) := by
        intro k
        apply rsum_congr
        intro l hl
        rw [ite_eq_right (by omega)]
      refine ⟨fun k => if k = n then w * (f n + rsum n (fun l => R n l * z l)) else z k, ?_, ?_⟩
      · intro k hk
        simp only [rsum]
        rw [hsame k]
        simp only [ite_true]
        by_cases hkn : k = n
        · subst hkn
          simp only [ite_true]
          have e : (1 - R k k) * (w * (f k + rsum k (fun l => R k l * z l))) =
              f k + rsum k (fun l => R k l * z l) := by
            have : (1 - R k k) * (w * (f k + rsum k (fun l => R k l * z l))) =
              ((1 - R k k) * w) * (f k + rsum k (fun l => R k l * z l)) := by grind
            rw [this, hw1]; grind
          grind
        · simp only [ite_eq_right hkn]
          have a := hz k (by omega)
          have b : rsum n (fun l => (R k l + R k n * (w * R n l)) * z l) =
              rsum n (fun l => R k l * z l) + (R k n * w) * rsum n (fun l => R n l * z l) := by
            rw [← rsum_mul_left, ← rsum_add]
            apply rsum_congr
            intro l _
            grind
          rw [b] at a
          grind
      · intro k hk
        by_cases hkn : k = n
        · subst hkn
          simp only [ite_true]
          rw [qabs_mul, qabs_of_nonneg (Rat.le_of_lt hw)]
          have a : qabs (f k + rsum k (fun l => R k l * z l)) ≤
              qabs (f k) + rsum k (fun l => qabs (R k l) * ζ l) := by
            have a1 := qabs_add_le (f k) (rsum k (fun l => R k l * z l))
            have a2 := qabs_rsum_le (fun l => R k l * z l) k
            have a3 : rsum k (fun l => qabs (R k l * z l)) ≤ rsum k (fun l => qabs (R k l) * ζ l) := by
              apply rsum_le
              intro l hl
              rw [qabs_mul]
              exact Rat.mul_le_mul_of_nonneg_left (hb l hl) (qabs_nonneg _)
            grind
          have b := Rat.mul_le_mul_of_nonneg_left a (Rat.le_of_lt hw)
          grind
        · simp only [ite_eq_right hkn]
          exact hb k (by omega)
    · -- The last line is 0: its unknown is 0.
      simp only [rsum] at hn
      rw [hz] at hn hr
      have hf0 : f n = 0 := eq_zero_of_qabs_le (by grind)
      have hS0 : rsum n (fun l => qabs (R n l) * ζ l) = 0 := by grind
      have hred : ∀ k, k < n → Below n R f ζ k := by
        intro k hk
        have hk1 := h k (by omega)
        unfold Below at hk1 ⊢
        simp only [rsum] at hk1
        rw [hz] at hk1
        rcases hk1 with hk1 | ⟨hk0, hk1⟩
        · left; grind
        · right; exact ⟨hk0, by grind⟩
      obtain ⟨z, hzs, hb⟩ := J1_a_small_system_has_a_solution n R f ζ (fun k hk => hζ k (by omega)) hred
      have hsame : ∀ k, rsum n (fun l => R k l * (if l = n then 0 else z l)) =
          rsum n (fun l => R k l * z l) := by
        intro k
        apply rsum_congr
        intro l hl
        rw [ite_eq_right (by omega)]
      refine ⟨fun k => if k = n then 0 else z k, ?_, ?_⟩
      · intro k hk
        simp only [rsum]
        rw [hsame k]
        simp only [ite_true]
        by_cases hkn : k = n
        · subst hkn
          simp only [ite_true]
          have a1 := qabs_rsum_le (fun l => R k l * z l) k
          have a2 : rsum k (fun l => qabs (R k l * z l)) ≤ rsum k (fun l => qabs (R k l) * ζ l) := by
            apply rsum_le
            intro l hl
            rw [qabs_mul]
            exact Rat.mul_le_mul_of_nonneg_left (hb l hl) (qabs_nonneg _)
          have a3 := eq_zero_of_qabs_le (x := rsum k (fun l => R k l * z l)) (by grind)
          rw [a3, hf0]; grind
        · simp only [ite_eq_right hkn]
          have a := hzs k (by omega)
          grind
      · intro k hk
        by_cases hkn : k = n
        · subst hkn
          simp only [ite_true]
          rw [qabs_zero, hz]; exact Rat.le_refl
        · simp only [ite_eq_right hkn]
          exact hb k (by omega)

/-! ## J2: the multipliers exist near the base -/

/-- The test on one free column k as the code makes it: `E k + Σ_l G k l·ζ l < ζ k`, or both 0. -/
def Tested (p : Nat) (G : Nat → Nat → Rat) (E ζ : Nat → Rat) (k : Nat) : Prop :=
  E k + rsum p (fun l => G k l * ζ l) < ζ k ∨ (ζ k = 0 ∧ E k + rsum p (fun l => G k l * ζ l) = 0)

/-- **J2 (the system is solved near the base).** p equations, m unknowns, any `Y`.  With `G k l` at least
`|δ_kl − Σ_i T k i·Y i l|` and the test passed, EVERY right-hand side `e` within `E` has an exact solution of
`Σ_i T k i·ν i = −e k`, with `|ν i| ≤ Σ_k |Y i k|·ζ k`. -/
theorem J2_the_system_is_solved_near_the_base (p m : Nat) (T Y G : Nat → Nat → Rat) (E ζ e : Nat → Rat)
    (hG : ∀ k l, k < p → l < p → qabs ((if k = l then 1 else 0) - rsum m (fun i => T k i * Y i l)) ≤ G k l)
    (hζ : ∀ k, k < p → 0 ≤ ζ k) (htest : ∀ k, k < p → Tested p G E ζ k)
    (he : ∀ k, k < p → qabs (e k) ≤ E k) :
    ∃ ν : Nat → Rat, (∀ k, k < p → rsum m (fun i => T k i * ν i) = -e k) ∧
      (∀ i, qabs (ν i) ≤ rsum p (fun k => qabs (Y i k) * ζ k)) := by
  have hbelow : ∀ k, k < p → Below p (fun k l => (if k = l then 1 else 0) - rsum m (fun i => T k i * Y i l))
      (fun k => -e k) ζ k := by
    intro k hk
    have a : rsum p (fun l => qabs ((if k = l then 1 else 0) - rsum m (fun i => T k i * Y i l)) * ζ l) ≤
        rsum p (fun l => G k l * ζ l) :=
      rsum_le p (fun l hl => Rat.mul_le_mul_of_nonneg_right (hG k l hk hl) (hζ l hl))
    have a0 : 0 ≤ rsum p (fun l => qabs ((if k = l then 1 else 0) - rsum m (fun i => T k i * Y i l)) * ζ l) :=
      rsum_nonneg p (fun l hl => Rat.mul_nonneg (qabs_nonneg _) (hζ l hl))
    have b := he k hk
    have b0 := qabs_nonneg (e k)
    unfold Below
    simp only [qabs_neg]
    rcases htest k hk with ht | ⟨h0, ht⟩
    · left; grind
    · right; exact ⟨h0, by grind⟩
  obtain ⟨z, hz, hb⟩ := J1_a_small_system_has_a_solution p _ _ ζ hζ hbelow
  refine ⟨fun i => rsum p (fun l => Y i l * z l), ?_, ?_⟩
  · intro k hk
    have a := hz k hk
    have b : rsum p (fun l => ((if k = l then 1 else 0) - rsum m (fun i => T k i * Y i l)) * z l) =
        rsum p (fun l => (if k = l then 1 else 0) * z l) +
          (-1) * rsum p (fun l => rsum m (fun i => T k i * Y i l) * z l) := by
      rw [← rsum_mul_left, ← rsum_add]
      apply rsum_congr
      intro l _
      grind
    have c : rsum p (fun l => rsum m (fun i => T k i * Y i l) * z l) =
        rsum m (fun i => T k i * rsum p (fun l => Y i l * z l)) := by
      have c1 : rsum p (fun l => rsum m (fun i => T k i * Y i l) * z l) =
          rsum p (fun l => rsum m (fun i => T k i * (Y i l * z l))) := by
        apply rsum_congr
        intro l _
        rw [show rsum m (fun i => T k i * Y i l) * z l = z l * rsum m (fun i => T k i * Y i l) by grind,
          ← rsum_mul_left]
        apply rsum_congr
        intro i _
        grind
      have c2 : rsum m (fun i => T k i * rsum p (fun l => Y i l * z l)) =
          rsum m (fun i => rsum p (fun l => T k i * (Y i l * z l))) := by
        apply rsum_congr
        intro i _
        rw [rsum_mul_left]
      rw [c1, c2, rsum_comm]
    rw [b, rsum_delta, ite_eq_left hk, c] at a
    grind
  · intro i
    have a := qabs_rsum_le (fun l => Y i l * z l) p
    have b : rsum p (fun l => qabs (Y i l * z l)) ≤ rsum p (fun k => qabs (Y i k) * ζ k) := by
      apply rsum_le
      intro l hl
      rw [qabs_mul]
      exact Rat.mul_le_mul_of_nonneg_left (hb l hl) (qabs_nonneg _)
    grind

/-! ## J3: the side a multiplier takes -/

/-- The side of a row that a multiplier takes: the lower one at or above 0, the upper one below. -/
def sideOf (lo up : Option Rat) (l : Rat) : Rat := if 0 ≤ l then lo.getD 0 else up.getD 0

/-- **J3 (what is added is never below 0).** `v` is the activity of a row within its sides.  A multiplier `l` that is
at most 0 where the row has no lower side and at least 0 where it has no upper one gives
`0 ≤ l·(v − its side)`. -/
theorem J3_the_side_holds (lo up : Option Rat) (l v : Rat) (hlo : ∀ b, lo = some b → b ≤ v)
    (hup : ∀ b, up = some b → v ≤ b) (h1 : lo = none → l ≤ 0) (h2 : up = none → 0 ≤ l) :
    0 ≤ l * (v - sideOf lo up l) := by
  unfold sideOf
  by_cases h : 0 ≤ l
  · rw [ite_eq_left h]
    cases hc : lo with
    | none => have := h1 hc; have h0 : l = 0 := by grind
              rw [h0]; grind
    | some b =>
      have := hlo b hc
      exact Rat.mul_nonneg h (by simp only [Option.getD_some]; grind)
  · rw [ite_eq_right h]
    cases hc : up with
    | none => have := h2 hc; grind
    | some b =>
      have := hup b hc
      have a := Rat.mul_nonneg (show 0 ≤ -l by grind) (show 0 ≤ b - v by grind)
      simp only [Option.getD_some]; grind

/-- The constant of one row whose side is the same for every multiplier within `N` of `lam0` (an equality row, or a
sign that is known): the shift `lam0·b` is off by at most `N·|b|`. -/
theorem known_side_shift (l lam0 N b : Rat) (h : qabs (l - lam0) ≤ N) : qabs (l * b - lam0 * b) ≤ N * qabs b := by
  rw [show l * b - lam0 * b = (l - lam0) * b by grind, qabs_mul]
  exact Rat.mul_le_mul_of_nonneg_right h (qabs_nonneg b)

/-- **J3 (when the side is known).** The three cases in which the code adds `lam0·b` and charges `N·|b|`: every
multiplier `l` within `N` of `lam0` is at least 0 and `b` is the lower side; is at most 0 and `b` is the upper side;
or the two sides are the same number `b`, and the sign does not matter. -/
theorem J3_known_side (lo up : Option Rat) (l lam0 N b : Rat) (h : qabs (l - lam0) ≤ N)
    (hb : (0 ≤ lam0 - N ∧ lo = some b) ∨ (lam0 + N ≤ 0 ∧ up = some b) ∨ (lo = some b ∧ up = some b)) :
    qabs (l * sideOf lo up l - lam0 * b) ≤ N * qabs b := by
  have he : l * sideOf lo up l = l * b := by
    obtain ⟨e1, e2⟩ := qabs_le_elim h
    unfold sideOf
    rcases hb with ⟨h1, h2⟩ | ⟨h1, h2⟩ | ⟨h1, h2⟩
    · rw [ite_eq_left (show 0 ≤ l by grind), h2, Option.getD_some]
    · by_cases h0 : 0 ≤ l
      · have : l = 0 := by grind
        rw [this]; grind
      · rw [ite_eq_right h0, h2, Option.getD_some]
    · by_cases h0 : 0 ≤ l
      · rw [ite_eq_left h0, h1, Option.getD_some]
      · rw [ite_eq_right h0, h2, Option.getD_some]
  rw [he]
  exact known_side_shift l lam0 N b h

/-- The constant of one row whose side is not known: at most `(|lam0| + N)·B` away from 0, for `B` at least the
magnitude of either side. -/
theorem unknown_side_charge (lo up : Option Rat) (l lam0 N B : Rat) (h : qabs (l - lam0) ≤ N) (hB : 0 ≤ B)
    (hlo : ∀ b, lo = some b → qabs b ≤ B) (hup : ∀ b, up = some b → qabs b ≤ B) :
    qabs (l * sideOf lo up l - 0) ≤ (qabs lam0 + N) * B := by
  have hl : qabs l ≤ qabs lam0 + N := by
    have a := qabs_add_le (l - lam0) lam0
    rw [show l - lam0 + lam0 = l by grind] at a
    grind
  have hs : qabs (sideOf lo up l) ≤ B := by
    unfold sideOf
    split
    · cases hc : lo with
      | none => simp only [Option.getD_none]; rw [qabs_zero]; exact hB
      | some b => simp only [Option.getD_some]; exact hlo b hc
    · cases hc : up with
      | none => simp only [Option.getD_none]; rw [qabs_zero]; exact hB
      | some b => simp only [Option.getD_some]; exact hup b hc
  rw [show l * sideOf lo up l - 0 = l * sideOf lo up l by grind, qabs_mul]
  have a := Rat.mul_le_mul_of_nonneg_left hs (qabs_nonneg l)
  have b := Rat.mul_le_mul_of_nonneg_right hl hB
  grind

/-! ## J4 to J6: the cut after the pay -/

/-- Another column at a point: its exact cut coefficient `c`, its entry `a i` in every row, its value `x`. -/
structure Col where
  c : Rat
  a : Nat → Rat
  x : Rat

/-- The activity of row i at a point: the other columns, then the p free ones with the values `xf`. -/
def activity (p : Nat) (T : Nat → Nat → Rat) (others : List Col) (xf : Nat → Rat) (i : Nat) : Rat :=
  lsum others (fun j => j.a i * j.x) + rsum p (fun k => T k i * xf k)

theorem lsum_moved (m : Nat) (lam : Nat → Rat) : ∀ (others : List Col),
    lsum others (fun j => (j.c + rsum m (fun i => lam i * j.a i)) * j.x) =
      lsum others (fun j => j.c * j.x) + rsum m (fun i => lam i * lsum others (fun j => j.a i * j.x))
  | [] => by
    simp only [lsum]
    have : rsum m (fun i => lam i * 0) = 0 := by
      rw [rsum_congr (g := fun _ => 0) m (fun i _ => by grind), rsum_zero]
    rw [this]; grind
  | j :: others => by
    simp only [lsum]
    rw [lsum_moved m lam others]
    have : rsum m (fun i => lam i * (j.a i * j.x + lsum others (fun j => j.a i * j.x))) =
        j.x * rsum m (fun i => lam i * j.a i) + rsum m (fun i => lam i * lsum others (fun j => j.a i * j.x)) := by
      rw [← rsum_mul_left, ← rsum_add]
      apply rsum_congr
      intro i _
      grind
    rw [this]; grind

theorem free_moved (p m : Nat) (T : Nat → Nat → Rat) (lam c xf : Nat → Rat) :
    rsum p (fun k => (c k + rsum m (fun i => lam i * T k i)) * xf k) =
      rsum p (fun k => c k * xf k) + rsum m (fun i => lam i * rsum p (fun k => T k i * xf k)) := by
  have a : rsum p (fun k => (c k + rsum m (fun i => lam i * T k i)) * xf k) =
      rsum p (fun k => c k * xf k + rsum m (fun i => lam i * (T k i * xf k))) := by
    apply rsum_congr
    intro k _
    have : rsum m (fun i => lam i * (T k i * xf k)) = xf k * rsum m (fun i => lam i * T k i) := by
      rw [← rsum_mul_left]
      apply rsum_congr
      intro i _
      grind
    rw [this]; grind
  have b : rsum m (fun i => lam i * rsum p (fun k => T k i * xf k)) =
      rsum m (fun i => rsum p (fun k => lam i * (T k i * xf k))) := by
    apply rsum_congr
    intro i _
    rw [rsum_mul_left]
  rw [a, rsum_add, b, rsum_comm (fun i k => lam i * (T k i * xf k))]

/-- **J5 (the slack of the new cut, as an equation).** At every point the slack of the cut after the pay is the slack
before it plus `Σ_i lam i·(activity of row i − b i)`: nothing is lost where every row used is at its side, as at the
point of the LP where its logical is nonbasic, and elsewhere what is lost is exactly that sum. -/
theorem J5_the_slack_of_the_new_cut (p m : Nat) (T : Nat → Nat → Rat) (c c' lam b : Nat → Rat)
    (h : ∀ k, k < p → c k + rsum m (fun i => lam i * T k i) = c' k)
    (others : List Col) (xf : Nat → Rat) (L : Rat) :
    lsum others (fun j => (j.c + rsum m (fun i => lam i * j.a i)) * j.x) + rsum p (fun k => c' k * xf k) -
        (L + rsum m (fun i => lam i * b i)) =
      (lsum others (fun j => j.c * j.x) + rsum p (fun k => c k * xf k) - L) +
        rsum m (fun i => lam i * (activity p T others xf i - b i)) := by
  have a : rsum p (fun k => c' k * xf k) = rsum p (fun k => (c k + rsum m (fun i => lam i * T k i)) * xf k) := by
    apply rsum_congr
    intro k hk
    rw [h k hk]
  have d : rsum m (fun i => lam i * (activity p T others xf i - b i)) =
      rsum m (fun i => lam i * lsum others (fun j => j.a i * j.x)) +
        (rsum m (fun i => lam i * rsum p (fun k => T k i * xf k)) + (-1) * rsum m (fun i => lam i * b i)) := by
    rw [← rsum_mul_left, ← rsum_add, ← rsum_add]
    apply rsum_congr
    intro i _
    unfold activity
    grind
  rw [a, lsum_moved, free_moved, d]
  grind

/-- **J6 (another number after the pay).** A number (a column's coefficient, or the constant) whose exact value `v`
is within `E` of the stored `vhat` gets `Σ_i lam i·a i`.  Where the i-th of these is within `h i` of a shift `s i`
the code knows, and the new stored number is within `r` of `vhat + Σ_i s i`, the new exact value is within
`E + r + Σ_i h i` of it. -/
theorem J6_another_number (m : Nat) (v vhat vhat' E r : Rat) (add s h : Nat → Rat) (hE : qabs (v - vhat) ≤ E)
    (hs : ∀ i, i < m → qabs (add i - s i) ≤ h i) (hr : qabs (vhat + rsum m s - vhat') ≤ r) :
    qabs (v + rsum m add - vhat') ≤ E + r + rsum m h := by
  have a : rsum m add = rsum m s + rsum m (fun i => add i - s i) := by
    rw [← rsum_add]
    apply rsum_congr
    intro i _
    grind
  have b := qabs_rsum_le (fun i => add i - s i) m
  have c := rsum_le (f := fun i => qabs (add i - s i)) (g := h) m hs
  have d1 := qabs_add_le (v - vhat) (vhat + rsum m s - vhat')
  have d2 := qabs_add_le (v - vhat + (vhat + rsum m s - vhat')) (rsum m (fun i => add i - s i))
  rw [show v - vhat + (vhat + rsum m s - vhat') + rsum m (fun i => add i - s i) =
    v + (rsum m s + rsum m (fun i => add i - s i)) - vhat' by grind, ← a] at d2
  grind

/-! ## J7: the whole step -/

/-- **J7 (the free columns paid together).** p free columns with the exact coefficients `c k`, m rows with the entries
`T k i` on them and the sides `lo i`, `up i`.  The code has base multipliers `lam0`, targets `c'`, any `Y`, and
* `E k ≥ |c k + Σ_i lam0 i·T k i − c' k|`, `G k l ≥ |δ_kl − Σ_i T k i·Y i l|`, `ζ ≥ 0` with the test passed,
* `N i ≥ Σ_k |Y i k|·ζ k`, and the signs: `lam0 i + N i ≤ 0` where row i has no lower side, `0 ≤ lam0 i − N i`
  where it has no upper one.
Then there are multipliers `lam`, chosen before any point, within `N` of `lam0`, such that
* every free column has EXACTLY its target: `c k + Σ_i lam i·T k i = c' k`;
* at EVERY point (any other columns with their exact coefficients, entries and values, any values of the free
  columns, any L) where the cut before the pay holds and the m rows are within their sides, the cut after it holds.
  In particular at every feasible point whose integer columns are whole, the points the cut before the pay is for;
* every other column j with `|c_j − ĉ_j| ≤ E_j`, stored after the pay as a number within `r` of
  `ĉ_j + Σ_i lam0 i·a i`, is off by at most `E_j + r + Σ_i N i·|a i|`;
* the constant likewise, with `N i·|b|` for a row whose side is known and `(|lam0 i| + N i)·B i` for one whose side
  is not (`J3_known_side` and `unknown_side_charge` give the `h i`). -/
theorem J7_free_columns_paid_together (p m : Nat) (T Y G : Nat → Nat → Rat) (E ζ c c' lam0 N : Nat → Rat)
    (lo up : Nat → Option Rat)
    (hG : ∀ k l, k < p → l < p → qabs ((if k = l then 1 else 0) - rsum m (fun i => T k i * Y i l)) ≤ G k l)
    (hζ : ∀ k, k < p → 0 ≤ ζ k) (htest : ∀ k, k < p → Tested p G E ζ k)
    (hE : ∀ k, k < p → qabs (c k + rsum m (fun i => lam0 i * T k i) - c' k) ≤ E k)
    (hN : ∀ i, i < m → rsum p (fun k => qabs (Y i k) * ζ k) ≤ N i)
    (hlo : ∀ i, i < m → lo i = none → lam0 i + N i ≤ 0) (hup : ∀ i, i < m → up i = none → 0 ≤ lam0 i - N i) :
    ∃ lam : Nat → Rat, (∀ i, i < m → qabs (lam i - lam0 i) ≤ N i) ∧
      (∀ k, k < p → c k + rsum m (fun i => lam i * T k i) = c' k) ∧
      (∀ (others : List Col) (xf : Nat → Rat) (L : Rat),
        L ≤ lsum others (fun j => j.c * j.x) + rsum p (fun k => c k * xf k) →
        (∀ i, i < m → (∀ b, lo i = some b → b ≤ activity p T others xf i) ∧
          (∀ b, up i = some b → activity p T others xf i ≤ b)) →
        L + rsum m (fun i => lam i * sideOf (lo i) (up i) (lam i)) ≤
          lsum others (fun j => (j.c + rsum m (fun i => lam i * j.a i)) * j.x) + rsum p (fun k => c' k * xf k)) ∧
      (∀ (cj chat chat' Ej r : Rat) (a : Nat → Rat), qabs (cj - chat) ≤ Ej →
        qabs (chat + rsum m (fun i => lam0 i * a i) - chat') ≤ r →
        qabs (cj + rsum m (fun i => lam i * a i) - chat') ≤ Ej + r + rsum m (fun i => N i * qabs (a i))) ∧
      (∀ (C Chat Chat' EC r : Rat) (s h : Nat → Rat), qabs (C - Chat) ≤ EC →
        (∀ i, i < m → qabs (lam i * sideOf (lo i) (up i) (lam i) - s i) ≤ h i) →
        qabs (Chat + rsum m s - Chat') ≤ r →
        qabs (C + rsum m (fun i => lam i * sideOf (lo i) (up i) (lam i)) - Chat') ≤ EC + r + rsum m h) := by
  obtain ⟨ν, hν, hb⟩ := J2_the_system_is_solved_near_the_base p m T Y G E ζ
    (fun k => c k + rsum m (fun i => lam0 i * T k i) - c' k) hG hζ htest hE
  have hnear : ∀ i, i < m → qabs (lam0 i + ν i - lam0 i) ≤ N i := by
    intro i hi
    rw [show lam0 i + ν i - lam0 i = ν i by grind]
    exact Rat.le_trans (hb i) (hN i hi)
  have hexact : ∀ k, k < p → c k + rsum m (fun i => (lam0 i + ν i) * T k i) = c' k := by
    intro k hk
    have a : rsum m (fun i => (lam0 i + ν i) * T k i) =
        rsum m (fun i => lam0 i * T k i) + rsum m (fun i => T k i * ν i) := by
      rw [← rsum_add]
      apply rsum_congr
      intro i _
      grind
    rw [a, hν k hk]
    grind
  refine ⟨fun i => lam0 i + ν i, hnear, hexact, ?_, ?_, ?_⟩
  · intro others xf L hcut hrows
    have a := J5_the_slack_of_the_new_cut p m T c c' (fun i => lam0 i + ν i)
      (fun i => sideOf (lo i) (up i) (lam0 i + ν i)) hexact others xf L
    have b : 0 ≤ rsum m (fun i => (lam0 i + ν i) *
        (activity p T others xf i - sideOf (lo i) (up i) (lam0 i + ν i))) := by
      apply rsum_nonneg
      intro i hi
      obtain ⟨e1, e2⟩ := qabs_le_elim (hnear i hi)
      apply J3_the_side_holds (lo i) (up i) _ _ (hrows i hi).1 (hrows i hi).2
      · intro hnone; have := hlo i hi hnone; grind
      · intro hnone; have := hup i hi hnone; grind
    grind
  · intro cj chat chat' Ej r a hj hr
    exact J6_another_number m cj chat chat' Ej r (fun i => (lam0 i + ν i) * a i) (fun i => lam0 i * a i)
      (fun i => N i * qabs (a i)) hj (fun i hi => known_side_shift _ _ _ _ (hnear i hi)) hr
  · intro C Chat Chat' EC r s h hC hs hr
    exact J6_another_number m C Chat Chat' EC r _ s h hC hs hr

/-- **J7 (the points it is for).** Whatever set of points `P` the cut before the pay holds on (the feasible points
whose integer columns are whole), the cut after the pay holds on all of `P` that the rows allow. -/
theorem J7_holds_wherever_the_cut_held (p m : Nat) (T : Nat → Nat → Rat) (c c' lam : Nat → Rat)
    (lo up : Nat → Option Rat) (L : Rat)
    (hexact : ∀ k, k < p → c k + rsum m (fun i => lam i * T k i) = c' k)
    (hlo : ∀ i, i < m → lo i = none → lam i ≤ 0) (hup : ∀ i, i < m → up i = none → 0 ≤ lam i)
    (P : List Col → (Nat → Rat) → Prop)
    (hcut : ∀ others xf, P others xf → L ≤ lsum others (fun j => j.c * j.x) + rsum p (fun k => c k * xf k))
    (hrows : ∀ others xf, P others xf → ∀ i, i < m → (∀ b, lo i = some b → b ≤ activity p T others xf i) ∧
      (∀ b, up i = some b → activity p T others xf i ≤ b)) :
    ∀ others xf, P others xf → L + rsum m (fun i => lam i * sideOf (lo i) (up i) (lam i)) ≤
      lsum others (fun j => (j.c + rsum m (fun i => lam i * j.a i)) * j.x) + rsum p (fun k => c' k * xf k) := by
  intro others xf hP
  have a := J5_the_slack_of_the_new_cut p m T c c' lam (fun i => sideOf (lo i) (up i) (lam i)) hexact others xf L
  have b : 0 ≤ rsum m (fun i => lam i * (activity p T others xf i - sideOf (lo i) (up i) (lam i))) := by
    apply rsum_nonneg
    intro i hi
    exact J3_the_side_holds (lo i) (up i) _ _ (hrows others xf hP i hi).1 (hrows others xf hP i hi).2
      (hlo i hi) (hup i hi)
  have := hcut others xf hP
  grind

/-! ## J8, J9: where it stops -/

/-- The entries of two free columns that are equal in every row. -/
def equalColumns : Nat → Nat → Rat := fun _ i => if i = 0 then 1 else 2

/-- **J8 (REFUTED: every set of rows that holds the free columns can pay them).** Two free columns with the same
entries (1, 2) in both rows, each coefficient known to within 1 of 0: there are no targets that multipliers reach
for every pair of exact coefficients within the errors: the difference of the two coefficients never moves, and it
is not known.  So a singular system keeps its refusal; no choice of `Y` passes the test for it. -/
theorem J8_equal_columns_cannot_be_paid :
    ¬ ∃ c' : Nat → Rat, ∀ c : Nat → Rat, (∀ k, k < 2 → qabs (c k - 0) ≤ 1) →
      ∃ lam : Nat → Rat, ∀ k, k < 2 → c k + rsum 2 (fun i => lam i * equalColumns k i) = c' k := by
  rintro ⟨c', h⟩
  obtain ⟨l1, h1⟩ := h (fun _ => 0) (fun k _ => by
    rw [show (0 : Rat) - 0 = 0 by grind, qabs_zero]; decide +kernel)
  obtain ⟨l2, h2⟩ := h (fun k => if k = 0 then 1 else 0) (fun k _ => by
    by_cases hk : k = 0
    · simp only [hk, ite_true]; decide +kernel
    · simp only [hk, ite_false]; decide +kernel)
  have a0 := h1 0 (by omega)
  have a1 := h1 1 (by omega)
  have b0 := h2 0 (by omega)
  have b1 := h2 1 (by omega)
  simp only [rsum, equalColumns, ite_true] at a0 a1 b0 b1
  have e : (1 : Nat) = 0 ↔ False := by decide
  simp only [e, ite_false] at a0 a1 b0 b1
  grind

/-- **J9 (REFUTED: the sign of a multiplier need not be asked).** The row `x ≥ 0` (no upper side) added −1/8 times to
the cut `0·x ≥ 0` gives `−x/8 ≥ 0`, which cuts off the feasible point x = 1: a base within `N` of 0 is refused on a
row with one side. -/
theorem J9_the_sign_is_asked :
    (0 : Rat) ≤ 0 * 1 ∧ (0 : Rat) ≤ 1 ∧ ¬ (0 + (-1/8) * 0 ≤ (0 + (-1/8) * 1) * (1 : Rat)) := by
  decide +kernel

/-! ## J10: the test can be passed -/

/-- The two free columns of the reviewer's problem 48, to one decimal: column 0 has (−1.7, 1.9) and column 1
(−0.3, 0.3) in rows 0 and 1; every row holds both, so no order of single pays exists. -/
def exT : Nat → Nat → Rat
  | 0, 0 => -17/10 | 0, 1 => 19/10 | 1, 0 => -3/10 | 1, 1 => 3/10 | _, _ => 0
/-- An inverse to two digits. -/
def exY : Nat → Nat → Rat
  | 0, 0 => 5 | 0, 1 => -317/10 | 1, 0 => 5 | 1, 1 => -283/10 | _, _ => 0
def exG : Nat → Nat → Rat
  | 0, 0 => 0 | 0, 1 => 13/100 | 1, 0 => 0 | 1, 1 => 3/100 | _, _ => 0
def exE : Nat → Rat := fun _ => 1/1024
def exZ : Nat → Rat := fun _ => 1/512

/-- **J10 (not vacuous).** Those numbers pass: `G` bounds the residual of `Y`, and the test holds with `ζ = 2·E`. -/
theorem J10_the_test_is_passed :
    (∀ k, k < 2 → ∀ l, l < 2 → qabs ((if k = l then 1 else 0) - rsum 2 (fun i => exT k i * exY i l)) ≤ exG k l) ∧
    (∀ k, k < 2 → exE k + rsum 2 (fun l => exG k l * exZ l) < exZ k) := by
  decide +kernel

end GomoryJointPay

#print axioms GomoryJointPay.J1_a_small_system_has_a_solution
#print axioms GomoryJointPay.J2_the_system_is_solved_near_the_base
#print axioms GomoryJointPay.J3_the_side_holds
#print axioms GomoryJointPay.J3_known_side
#print axioms GomoryJointPay.known_side_shift
#print axioms GomoryJointPay.unknown_side_charge
#print axioms GomoryJointPay.J5_the_slack_of_the_new_cut
#print axioms GomoryJointPay.J6_another_number
#print axioms GomoryJointPay.J7_free_columns_paid_together
#print axioms GomoryJointPay.J7_holds_wherever_the_cut_held
#print axioms GomoryJointPay.J8_equal_columns_cannot_be_paid
#print axioms GomoryJointPay.J9_the_sign_is_asked
#print axioms GomoryJointPay.J10_the_test_is_passed
