/-
  DuplicateRows.lean — the exact statements behind the detection of duplicate rows
  (presolve group PRE-13, rule P7), over the rationals. Core Lean 4 only (no Mathlib, no imports).

  Rows `a b c : Fin n → Rat`, `f : Fin n` the position of the first entry, a point
  `x : Fin n → Rat`, `dot a x = Σ_j a j * x j`. The ratio λ of the brief is written `lam`
  (`λ` is a keyword of Lean). Absolute value is core's `Rat.abs` (`if 0 ≤ a then a else -a`).

  Map "statement → theorem name".
  * S1 normalization does not see the scale  → `normalize_scale_invariant`
  * S2 equal normalized values give ratio    → `ratio_of_equal_normalized`
  * S3 the ratio is the first-entry quotient → `ratio_eq_first_quotient`, `ratio_unique`
  * S4 the pattern                           → `pattern_eq`
  * S5 exact proportionality, equivalence    → `prop_refl_one`, `prop_symm_inv`, `prop_trans_mul`,
                                               `inv_ratio_ne_zero`, `mul_ratio_ne_zero`,
                                               `exactProp_refl`, `exactProp_symm`, `exactProp_trans`
  * S6 the rule reads the dot product off    → `dot_of_prop`
  * S7 the meaning of the tolerance          → `dot_tolerance`
  * S8 tolerant relation not transitive      → fixed ratio (quotient of first entries):
                                               `tolFix_counterexample` (the brief's candidate);
                                               free ratio: `candidate_free_AC_holds` (the
                                               candidate is NOT a counterexample for the free λ),
                                               `tolProp_not_transitive` (another triple that is)
  * S9 no rounding keeps close values        → `rounding_separates`
  Helpers: `sumN`, `dot`, `sumN_mul_left`, `sumN_sub`, `sumN_le`, `abs_le_iff`,
  `abs_add_le`, `abs_mul`, `abs_sumN_le`, `mul_le_mul_of_nonneg`, `exists_nat_gt`.
-/

namespace DuplicateRows

/-! ## Sums, dot products, absolute values -/

def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

def dot {n : Nat} (a x : Fin n → Rat) : Rat := sumN n (fun j => a j * x j)

theorem sumN_le : ∀ (n : Nat) (f g : Fin n → Rat), (∀ j, f j ≤ g j) → sumN n f ≤ sumN n g := by
  intro n
  induction n with
  | zero => intro f g _; exact Rat.le_refl
  | succ n ih =>
    intro f g h
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc)
    have h2 := h (Fin.last n)
    grind

theorem sumN_mul_left : ∀ (n : Nat) (c : Rat) (f : Fin n → Rat),
    sumN n (fun j => c * f j) = c * sumN n f := by
  intro n
  induction n with
  | zero => intro c f; simp only [sumN]; grind
  | succ n ih =>
    intro c f
    simp only [sumN]
    rw [ih c (fun i => f i.castSucc)]
    grind

theorem sumN_sub : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j - g j) = sumN n f - sumN n g := by
  intro n
  induction n with
  | zero => intro f g; simp only [sumN]; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem abs_le_iff {u c : Rat} : Rat.abs u ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs
  split <;> grind

theorem le_abs_self (u : Rat) : u ≤ Rat.abs u := by
  unfold Rat.abs; split <;> grind

theorem neg_abs_le (u : Rat) : -Rat.abs u ≤ u := by
  unfold Rat.abs; split <;> grind

theorem abs_add_le (u v : Rat) : Rat.abs (u + v) ≤ Rat.abs u + Rat.abs v := by
  have h1 := le_abs_self u
  have h2 := le_abs_self v
  have h3 := neg_abs_le u
  have h4 := neg_abs_le v
  exact abs_le_iff.2 ⟨by grind, by grind⟩

theorem abs_mul (u v : Rat) : Rat.abs (u * v) = Rat.abs u * Rat.abs v := by
  by_cases hu : 0 ≤ u
  · by_cases hv : 0 ≤ v
    · have := Rat.mul_nonneg hu hv
      rw [Rat.abs_of_nonneg this, Rat.abs_of_nonneg hu, Rat.abs_of_nonneg hv]
    · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
      rw [Rat.abs_of_nonpos (show u * v ≤ 0 by grind), Rat.abs_of_nonneg hu,
        Rat.abs_of_nonpos (show v ≤ 0 by grind)]
      grind
  · by_cases hv : 0 ≤ v
    · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
      rw [Rat.abs_of_nonpos (show u * v ≤ 0 by grind), Rat.abs_of_nonpos (show u ≤ 0 by grind),
        Rat.abs_of_nonneg hv]
      grind
    · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
      rw [Rat.abs_of_nonneg (show 0 ≤ u * v by grind), Rat.abs_of_nonpos (show u ≤ 0 by grind),
        Rat.abs_of_nonpos (show v ≤ 0 by grind)]
      grind

theorem abs_sumN_le : ∀ (n : Nat) (f : Fin n → Rat),
    Rat.abs (sumN n f) ≤ sumN n (fun j => Rat.abs (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp only [sumN]; rw [Rat.abs_zero]; exact Rat.le_refl
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := abs_add_le (sumN n (fun i => f i.castSucc)) (f (Fin.last n))
    grind

/-! ## S1. Normalization does not see the scale -/

theorem normalize_scale_invariant {n : Nat} (a : Fin n → Rat) (f : Fin n) (lam : Rat)
    (hlam : lam ≠ 0) (haf : a f ≠ 0) :
    ∀ j, (lam * a j) / (lam * a f) = a j / a f := by
  intro j
  grind

/-! ## S2. Equal normalized values give the ratio -/

theorem ratio_of_equal_normalized {n : Nat} (a b : Fin n → Rat) (f : Fin n)
    (_haf : a f ≠ 0) (hbf : b f ≠ 0) (h : ∀ j, b j / b f = a j / a f) :
    ∀ j, b j = (b f / a f) * a j := by
  intro j
  have hj := h j
  grind

/-! ## S3. The ratio is the quotient of the first entries, and it is unique -/

theorem ratio_eq_first_quotient {n : Nat} (a b : Fin n → Rat) (f : Fin n) (lam : Rat)
    (h : ∀ j, b j = lam * a j) (haf : a f ≠ 0) : lam = b f / a f := by
  have hf := h f
  grind

theorem ratio_unique {n : Nat} (a b : Fin n → Rat) (f : Fin n) (lam mu : Rat)
    (h1 : ∀ j, b j = lam * a j) (h2 : ∀ j, b j = mu * a j) (haf : a f ≠ 0) : lam = mu := by
  rw [ratio_eq_first_quotient a b f lam h1 haf, ratio_eq_first_quotient a b f mu h2 haf]

/-! ## S4. The pattern -/

theorem pattern_eq {n : Nat} (a b : Fin n → Rat) (lam : Rat) (hlam : lam ≠ 0)
    (h : ∀ j, b j = lam * a j) : ∀ j, b j = 0 ↔ a j = 0 := by
  intro j
  have hj := h j
  constructor
  · intro hb
    rw [hb] at hj
    cases Rat.mul_eq_zero.1 hj.symm with
    | inl h0 => exact absurd h0 hlam
    | inr h0 => exact h0
  · intro ha; rw [hj, ha]; grind

/-! ## S5. Exact proportionality is an equivalence -/

/-- `b = lam · a` with `lam ≠ 0`, for some `lam`. -/
def exactProp {n : Nat} (a b : Fin n → Rat) : Prop :=
  ∃ lam : Rat, lam ≠ 0 ∧ ∀ j, b j = lam * a j

theorem prop_refl_one {n : Nat} (a : Fin n → Rat) : ∀ j, a j = 1 * a j := by
  intro j; grind

theorem prop_symm_inv {n : Nat} (a b : Fin n → Rat) (lam : Rat) (hlam : lam ≠ 0)
    (h : ∀ j, b j = lam * a j) : ∀ j, a j = (1 / lam) * b j := by
  intro j
  have hj := h j
  rw [hj]
  grind

theorem prop_trans_mul {n : Nat} (a b c : Fin n → Rat) (lam mu : Rat)
    (h1 : ∀ j, b j = lam * a j) (h2 : ∀ j, c j = mu * b j) : ∀ j, c j = (mu * lam) * a j := by
  intro j
  rw [h2 j, h1 j]
  grind

theorem inv_ratio_ne_zero {lam : Rat} (hlam : lam ≠ 0) : 1 / lam ≠ 0 := by
  intro h
  have : lam * (1 / lam) = 1 := by grind
  rw [h] at this
  grind

theorem mul_ratio_ne_zero {lam mu : Rat} (hlam : lam ≠ 0) (hmu : mu ≠ 0) : mu * lam ≠ 0 := by
  intro h
  cases Rat.mul_eq_zero.1 h with
  | inl h0 => exact hmu h0
  | inr h0 => exact hlam h0

theorem exactProp_refl {n : Nat} (a : Fin n → Rat) : exactProp a a :=
  ⟨1, by decide, prop_refl_one a⟩

theorem exactProp_symm {n : Nat} (a b : Fin n → Rat) (h : exactProp a b) : exactProp b a := by
  obtain ⟨lam, hlam, hb⟩ := h
  exact ⟨1 / lam, inv_ratio_ne_zero hlam, prop_symm_inv a b lam hlam hb⟩

theorem exactProp_trans {n : Nat} (a b c : Fin n → Rat) (h1 : exactProp a b)
    (h2 : exactProp b c) : exactProp a c := by
  obtain ⟨lam, hlam, hb⟩ := h1
  obtain ⟨mu, hmu, hc⟩ := h2
  exact ⟨mu * lam, mul_ratio_ne_zero hlam hmu, prop_trans_mul a b c lam mu hb hc⟩

/-! ## S6. What the rule reads off a duplicate -/

theorem dot_of_prop {n : Nat} (a b : Fin n → Rat) (lam : Rat) (h : ∀ j, b j = lam * a j) :
    ∀ x : Fin n → Rat, dot b x = lam * dot a x := by
  intro x
  unfold dot
  rw [← sumN_mul_left]
  have : (fun j => b j * x j) = (fun j => lam * (a j * x j)) := by
    funext j; rw [h j]; grind
  rw [this]

/-! ## S7. What the tolerance means -/

theorem dot_tolerance {n : Nat} (a b : Fin n → Rat) (lam ε : Rat) (_hε : 0 ≤ ε)
    (h : ∀ j, Rat.abs (b j - lam * a j) ≤ ε * Rat.abs (b j)) :
    ∀ x : Fin n → Rat,
      Rat.abs (dot b x - lam * dot a x) ≤ ε * sumN n (fun j => Rat.abs (b j) * Rat.abs (x j)) := by
  intro x
  unfold dot
  rw [← sumN_mul_left, ← sumN_sub, ← sumN_mul_left]
  have e : (fun j => b j * x j - lam * (a j * x j)) = (fun j => (b j - lam * a j) * x j) := by
    funext j; grind
  rw [e]
  apply Rat.le_trans (abs_sumN_le n _)
  apply sumN_le
  intro j
  rw [abs_mul]
  have hx := Rat.abs_nonneg (x := x j)
  have := mul_le_mul_of_nonneg hx (h j)
  grind

/-! ## S8. The tolerant relation is not transitive -/

/-- The tolerant relation with the ratio free under the ∃ (the brief's definition). -/
def tolProp {n : Nat} (ε : Rat) (a b : Fin n → Rat) : Prop :=
  ∃ lam : Rat, lam ≠ 0 ∧ ∀ j, Rat.abs (b j - lam * a j) ≤ ε * Rat.abs (b j)

/-- The tolerant relation with the ratio fixed as the quotient of the entries at `f`
(the way the detection computes it). -/
def tolFix {n : Nat} (ε : Rat) (f : Fin n) (a b : Fin n → Rat) : Prop :=
  b f / a f ≠ 0 ∧ ∀ j, Rat.abs (b j - (b f / a f) * a j) ≤ ε * Rat.abs (b j)

def eps : Rat := 1 / 10000000000

/-- A row of length 2 given by its two entries. -/
def row2 (p q : Rat) : Fin 2 → Rat := fun j => if j.val = 0 then p else q

theorem row2_0 (p q : Rat) : row2 p q ⟨0, by decide⟩ = p := rfl
theorem row2_1 (p q : Rat) : row2 p q ⟨1, by decide⟩ = q := rfl

theorem abs_le_of {u c : Rat} (h1 : -c ≤ u) (h2 : u ≤ c) : Rat.abs u ≤ c :=
  abs_le_iff.2 ⟨h1, h2⟩

theorem forall_fin2 {P : Fin 2 → Prop} (h0 : P ⟨0, by decide⟩) (h1 : P ⟨1, by decide⟩) :
    ∀ j, P j := by
  intro j
  match j with
  | ⟨0, _⟩ => exact h0
  | ⟨1, _⟩ => exact h1

/-- The test of one entry, for a positive entry `v` of the second row. -/
theorem entry_ok {u v c : Rat} (hv : 0 ≤ v) (h1 : -(c * v) ≤ u) (h2 : u ≤ c * v) :
    Rat.abs u ≤ c * Rat.abs v := by
  rw [Rat.abs_of_nonneg hv]; exact abs_le_of h1 h2

theorem entry_bounds {u v c : Rat} (hv : 0 ≤ v) (h : Rat.abs u ≤ c * Rat.abs v) :
    -(c * v) ≤ u ∧ u ≤ c * v := by
  rw [Rat.abs_of_nonneg hv] at h; exact abs_le_iff.1 h

theorem tolProp_row2 (ε p q p' q' : Rat) :
    tolProp ε (row2 p q) (row2 p' q') ↔
      ∃ lam : Rat, lam ≠ 0 ∧ Rat.abs (p' - lam * p) ≤ ε * Rat.abs p' ∧
        Rat.abs (q' - lam * q) ≤ ε * Rat.abs q' := by
  constructor
  · intro ⟨lam, hl, h⟩
    exact ⟨lam, hl, h ⟨0, by decide⟩, h ⟨1, by decide⟩⟩
  · intro ⟨lam, hl, h0, h1⟩
    exact ⟨lam, hl, forall_fin2 h0 h1⟩

theorem tolFix_row2 (ε p q p' q' : Rat) :
    tolFix ε ⟨0, by decide⟩ (row2 p q) (row2 p' q') ↔
      p' / p ≠ 0 ∧ Rat.abs (p' - (p' / p) * p) ≤ ε * Rat.abs p' ∧
        Rat.abs (q' - (p' / p) * q) ≤ ε * Rat.abs q' := by
  constructor
  · intro ⟨hl, h⟩
    exact ⟨hl, h ⟨0, by decide⟩, h ⟨1, by decide⟩⟩
  · intro ⟨hl, h0, h1⟩
    exact ⟨hl, forall_fin2 h0 h1⟩

/-- The brief's candidate rows: (1, 1), (1, 1 + 9/10^11), (1, 1 + 18/10^11). -/
def cA : Fin 2 → Rat := row2 1 1
def cB : Fin 2 → Rat := row2 1 (1 + 9 / 100000000000)
def cC : Fin 2 → Rat := row2 1 (1 + 18 / 100000000000)

/-- The candidate is a counterexample for the ratio fixed as the quotient of the first
entries (f = 0): A ~ B, B ~ C, not A ~ C. -/
theorem tolFix_counterexample :
    tolFix eps ⟨0, by decide⟩ cA cB ∧ tolFix eps ⟨0, by decide⟩ cB cC ∧
      ¬ tolFix eps ⟨0, by decide⟩ cA cC := by
  unfold cA cB cC
  rw [tolFix_row2, tolFix_row2, tolFix_row2]
  refine ⟨⟨by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩,
    ⟨by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩, ?_⟩
  all_goals try (first | grind | (unfold eps; grind))
  intro ⟨_, _, h1⟩
  have := entry_bounds (by grind) h1
  unfold eps at this
  grind

/-- With the ratio free under the ∃, the candidate is NOT a counterexample:
lam = 1 + 9/10^11 serves A and C (and lam = 1 serves A, B and B, C). -/
theorem candidate_free_AC_holds :
    tolProp eps cA cB ∧ tolProp eps cB cC ∧ tolProp eps cA cC := by
  unfold cA cB cC
  rw [tolProp_row2, tolProp_row2, tolProp_row2]
  refine ⟨⟨1, by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩,
    ⟨1, by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩,
    ⟨1 + 9 / 100000000000, by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩⟩
  all_goals (first | grind | (unfold eps; grind))

/-- A counterexample with the ratio free: (1, 1), (1, 1 + 2ε), (1, 1 + 4ε), ε = 1/10^10;
lam = 1 + ε serves A, B and B, C. -/
def fA : Fin 2 → Rat := row2 1 1
def fB : Fin 2 → Rat := row2 1 (1 + 2 / 10000000000)
def fC : Fin 2 → Rat := row2 1 (1 + 4 / 10000000000)

theorem tolProp_not_transitive :
    tolProp eps fA fB ∧ tolProp eps fB fC ∧ ¬ tolProp eps fA fC := by
  unfold fA fB fC
  rw [tolProp_row2, tolProp_row2, tolProp_row2]
  refine ⟨⟨1 + 1 / 10000000000, by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩,
    ⟨1 + 1 / 10000000000, by grind, entry_ok ?_ ?_ ?_, entry_ok ?_ ?_ ?_⟩, ?_⟩
  all_goals try (first | grind | (unfold eps; grind))
  intro ⟨lam, _, h0, h1⟩
  have b0 := entry_bounds (by grind) h0
  have b1 := entry_bounds (by grind) h1
  unfold eps at b0 b1
  grind

/-! ## S9. No rounding keeps close values together -/

theorem exists_nat_gt (t : Rat) : ∃ m : Nat, t < (m : Rat) := by
  refine ⟨(t.floor + 1).toNat, ?_⟩
  have h1 := Rat.lt_floor_add_one t
  have h2 : ((t.floor + 1 : Int) : Rat) ≤ (((t.floor + 1).toNat : Int) : Rat) :=
    Rat.intCast_le_intCast.2 (Int.self_le_toNat _)
  rw [Rat.intCast_natCast] at h2
  grind

/-- A rounding to the grid of step h (> 0): every value an integer multiple of h, and within
h/2 of its argument. Only the second property is used. -/
theorem rounding_separates (r : Rat → Rat) (h : Rat) (_hh : 0 < h)
    (_hgrid : ∀ x, ∃ k : Int, r x = (k : Rat) * h)
    (hnear : ∀ x, Rat.abs (r x - x) ≤ h / 2) :
    ∀ δ : Rat, 0 < δ → ∃ x y : Rat, Rat.abs (x - y) < δ ∧ r x ≠ r y := by
  intro δ hδ
  apply Classical.byContradiction
  intro hno
  have H : ∀ x y : Rat, Rat.abs (x - y) < δ → r x = r y := by
    intro x y hxy
    apply Classical.byContradiction
    intro hne
    exact hno ⟨x, y, hxy, hne⟩
  have hd : 0 < δ / 2 := by grind
  have chain : ∀ m : Nat, r ((m : Rat) * (δ / 2)) = r 0 := by
    intro m
    induction m with
    | zero => simp
    | succ m ih =>
      rw [← ih]
      apply H
      rw [Rat.natCast_add]
      have e : ((m : Rat) + ((1 : Nat) : Rat)) * (δ / 2) - (m : Rat) * (δ / 2) = δ / 2 := by
        simp; grind
      rw [e, Rat.abs_of_nonneg (Rat.le_of_lt hd)]
      grind
  obtain ⟨m, hm⟩ := exists_nat_gt ((r 0 + h / 2) / (δ / 2))
  have hm' : r 0 + h / 2 < (m : Rat) * (δ / 2) := by
    have e : (r 0 + h / 2) / (δ / 2) * (δ / 2) = r 0 + h / 2 := by grind
    have := Rat.mul_pos (show 0 < (m : Rat) - (r 0 + h / 2) / (δ / 2) by grind) hd
    grind
  have hn := hnear ((m : Rat) * (δ / 2))
  rw [chain m] at hn
  have := (abs_le_iff.1 hn).1
  grind

end DuplicateRows

#print axioms DuplicateRows.normalize_scale_invariant
#print axioms DuplicateRows.ratio_of_equal_normalized
#print axioms DuplicateRows.ratio_eq_first_quotient
#print axioms DuplicateRows.ratio_unique
#print axioms DuplicateRows.pattern_eq
#print axioms DuplicateRows.prop_refl_one
#print axioms DuplicateRows.prop_symm_inv
#print axioms DuplicateRows.prop_trans_mul
#print axioms DuplicateRows.inv_ratio_ne_zero
#print axioms DuplicateRows.mul_ratio_ne_zero
#print axioms DuplicateRows.exactProp_refl
#print axioms DuplicateRows.exactProp_symm
#print axioms DuplicateRows.exactProp_trans
#print axioms DuplicateRows.dot_of_prop
#print axioms DuplicateRows.dot_tolerance
#print axioms DuplicateRows.tolFix_counterexample
#print axioms DuplicateRows.candidate_free_AC_holds
#print axioms DuplicateRows.tolProp_not_transitive
#print axioms DuplicateRows.rounding_separates
