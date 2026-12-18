/-
  BoundTightening.lean — the exact arithmetic of presolve rule M1, "bound tightening by
  activity", over the rationals. Core Lean 4 only (no Mathlib, no imports).

  Setting. A row implies `x ≤ v` (or `x ≥ v`) for every feasible point; that is proved in
  ImpliedFreeColumns.lean (`implied_upper_pos`, `implied_lower_pos`, `implied_lower_neg`,
  `implied_upper_neg`) and is taken as a hypothesis here. The code then
    1. rounds inward for an integer column with a tolerance ε: new upper `floor(v' + ε)`,
       new lower `ceil(v' − ε)`, where v' is the computed value of v;
    2. replaces a bound only when it improves by more than θ·max(1, range);
    3. stops as infeasible when the bounds of a column cross by more than τ.

  Floors and ceilings are given by their defining property (no library floor is used):
  * `IsFloor f q`  :  (f : Rat) ≤ q ∧ q < (f : Rat) + 1
  * `IsCeil c q`   :  q ≤ (c : Rat) ∧ (c : Rat) − 1 < q

  Map "statement → theorem name".
  * S1 inward rounding is valid within ε     → `floor_round_valid`, `ceil_round_valid`
  * S2 not valid beyond ε (refutations)      → `floor_round_invalid_beyond_eps`,
                                               `ceil_round_invalid_beyond_eps`
  * S3 exact value, and one unit looser      → `floor_round_valid_exact`,
                                               `ceil_round_valid_exact`,
                                               `witness_floor_v`, `witness_floor_v_plus_eps`,
                                               `tolerance_keeps_one_unit_more`
  * S4 the threshold bounds the replacements → `range_after_steps`,
                                               `replacements_bounded_le` (all N, `≤`),
                                               `replacements_bounded_lt` (N ≥ 1, `<`)
  * S5 the relative form                     → `relative_step_implies_absolute`,
                                               `relative_ranges_le_first`,
                                               `relative_replacements_bounded_le`,
                                               `relative_replacements_bounded_lt`
  * S6 crossing means no feasible point      → `crossed_no_point`,
                                               `floor_round_keeps_lower`,
                                               `floor_below_lower_no_integer_point`
  * S7 an unbounded range defeats the test   → `large_range_defeats_threshold`
  Helpers: `int_le_of_lt_add_one`, `int_le_of_sub_one_lt`, `IsFloor`, `IsCeil`, `maxOne`.
-/

namespace BoundTightening

/-- f is the floor of q. -/
def IsFloor (f : Int) (q : Rat) : Prop := (f : Rat) ≤ q ∧ q < (f : Rat) + 1

/-- c is the ceiling of q. -/
def IsCeil (c : Int) (q : Rat) : Prop := q ≤ (c : Rat) ∧ (c : Rat) - 1 < q

/-! ## Helpers -/

theorem int_le_of_lt_add_one {z f : Int} (h : (z : Rat) < (f : Rat) + 1) : z ≤ f := by
  have h1 : ((z : Int) : Rat) < ((f + 1 : Int) : Rat) := by
    rw [Rat.intCast_add]; exact h
  have := Rat.intCast_lt_intCast.mp h1
  omega

theorem int_le_of_sub_one_lt {c z : Int} (h : (c : Rat) - 1 < (z : Rat)) : c ≤ z := by
  have h1 : ((c - 1 : Int) : Rat) < ((z : Int) : Rat) := by
    rw [Rat.intCast_sub]; exact h
  have := Rat.intCast_lt_intCast.mp h1
  omega

/-! ## S1. Rounding inward is valid when the computed value is within ε of the true one
  (ε ≥ 0 is not used and is not a hypothesis.) -/

theorem floor_round_valid (z f : Int) (v v' ε : Rat)
    (hz : (z : Rat) ≤ v) (hv : v - ε ≤ v') (hf : IsFloor f (v' + ε)) : z ≤ f := by
  apply int_le_of_lt_add_one
  have := hf.2
  grind

theorem ceil_round_valid (z c : Int) (v v' ε : Rat)
    (hz : v ≤ (z : Rat)) (hv : v' ≤ v + ε) (hc : IsCeil c (v' - ε)) : c ≤ z := by
  apply int_le_of_sub_one_lt
  have := hc.2
  grind

/-! ## S2. Not valid beyond ε: refutations by witness
  v = 3, ε = 1/10, v' = 14/5, z = 3, f = 2 (floor of 29/10).
  Ceiling mirror: v = 3, ε = 1/10, v' = 16/5, z = 3, c = 4 (ceiling of 31/10). -/

theorem floor_round_invalid_beyond_eps :
    ∃ (z f : Int) (v v' ε : Rat), 0 < ε ∧ (z : Rat) ≤ v ∧ v' < v - ε ∧
      IsFloor f (v' + ε) ∧ f < z :=
  ⟨3, 2, 3, 14/5, 1/10, by
    refine ⟨by grind, by grind, by grind, ⟨by grind, by grind⟩, by decide⟩⟩

theorem ceil_round_invalid_beyond_eps :
    ∃ (z c : Int) (v v' ε : Rat), 0 < ε ∧ v ≤ (z : Rat) ∧ v + ε < v' ∧
      IsCeil c (v' - ε) ∧ z < c :=
  ⟨3, 4, 3, 16/5, 1/10, by
    refine ⟨by grind, by grind, by grind, ⟨by grind, by grind⟩, by decide⟩⟩

/-! ## S3. The exact value (v' = v), and a tolerance that keeps one unit more
  `0 ≤ ε` is carried as stated but is not used by the proof. -/

theorem floor_round_valid_exact (z f : Int) (v ε : Rat) (_hε : 0 ≤ ε)
    (hz : (z : Rat) ≤ v) (hf : IsFloor f (v + ε)) : z ≤ f :=
  floor_round_valid z f v v ε hz (by grind) hf

theorem ceil_round_valid_exact (z c : Int) (v ε : Rat) (_hε : 0 ≤ ε)
    (hz : v ≤ (z : Rat)) (hc : IsCeil c (v - ε)) : c ≤ z :=
  ceil_round_valid z c v v ε hz (by grind) hc

/-- The floor of v = 3 − 10⁻¹² is 2. -/
theorem witness_floor_v : IsFloor 2 (3 - 1/1000000000000) :=
  ⟨by grind, by grind⟩

/-- The floor of v + ε = 3 − 10⁻¹² + 10⁻⁹ is 3. -/
theorem witness_floor_v_plus_eps : IsFloor 3 ((3 - 1/1000000000000) + 1/1000000000) :=
  ⟨by grind, by grind⟩

/-- Together: with ε = 10⁻⁹ the rounded bound is one unit looser than the exact floor. -/
theorem tolerance_keeps_one_unit_more :
    ∃ (v ε : Rat) (f0 f1 : Int), 0 < ε ∧ IsFloor f0 v ∧ IsFloor f1 (v + ε) ∧ f1 = f0 + 1 :=
  ⟨3 - 1/1000000000000, 1/1000000000, 2, 3, by grind, witness_floor_v,
    witness_floor_v_plus_eps, by decide⟩

/-! ## S4. The threshold bounds the number of replacements
  The single form true for all N is `≤`: `(N : Rat) * θ ≤ r 0 + τ` (for N = 0 it reads
  `0 ≤ r 0 + τ`, which is `−τ ≤ r N` itself). For N ≥ 1 it is strict.
  `0 < θ` is carried as stated; the proofs do not use it. -/

theorem range_after_steps (θ : Rat) (r : Nat → Rat) :
    ∀ N : Nat, (∀ k, k < N → r (k + 1) < r k - θ) →
      r N + (N : Rat) * θ ≤ r 0 ∧ (1 ≤ N → r N + (N : Rat) * θ < r 0) := by
  intro N
  induction N with
  | zero => intro _; refine ⟨by grind, by omega⟩
  | succ n ih =>
    intro h
    have ⟨ih1, _⟩ := ih (fun k hk => h k (by omega))
    have hs := h n (by omega)
    have hc : ((n + 1 : Nat) : Rat) = (n : Rat) + 1 := by rw [Rat.natCast_add]; rfl
    rw [hc]
    constructor
    · grind
    · intro _; grind

theorem replacements_bounded_le (θ τ : Rat) (r : Nat → Rat) (N : Nat) (_hθ : 0 < θ)
    (h : ∀ k, k < N → r (k + 1) < r k - θ) (hN : -τ ≤ r N) :
    (N : Rat) * θ ≤ r 0 + τ := by
  have := (range_after_steps θ r N h).1
  grind

theorem replacements_bounded_lt (θ τ : Rat) (r : Nat → Rat) (N : Nat) (_hθ : 0 < θ)
    (hN1 : 1 ≤ N) (h : ∀ k, k < N → r (k + 1) < r k - θ) (hN : -τ ≤ r N) :
    (N : Rat) * θ < r 0 + τ := by
  have := (range_after_steps θ r N h).2 hN1
  grind

/-! ## S5. The relative form
  `maxOne x` is max 1 x. `θ < 1` is carried as stated; only `0 < θ` is used. -/

def maxOne (x : Rat) : Rat := if 1 ≤ x then x else 1

theorem relative_step_implies_absolute (θ : Rat) (hθ : 0 < θ) (a b : Rat)
    (h : b < a - θ * maxOne a) : b < a - θ := by
  have hm : 1 ≤ maxOne a := by unfold maxOne; split <;> grind
  have : θ * 1 ≤ θ * maxOne a := by
    have := Rat.mul_nonneg (Rat.le_of_lt hθ) (show 0 ≤ maxOne a - 1 by grind)
    grind
  grind

theorem relative_ranges_le_first (θ : Rat) (r : Nat → Rat) (N : Nat) (hθ : 0 < θ)
    (_hθ1 : θ < 1) (h : ∀ k, k < N → r (k + 1) < r k - θ * maxOne (r k)) :
    ∀ k, k ≤ N → r k ≤ r 0 := by
  intro k hk
  have h' : ∀ j, j < k → r (j + 1) < r j - θ := fun j hj =>
    relative_step_implies_absolute θ hθ _ _ (h j (by omega))
  have := (range_after_steps θ r k h').1
  have : 0 ≤ (k : Rat) * θ :=
    Rat.mul_nonneg (by have := Rat.natCast_nonneg (a := k); grind) (Rat.le_of_lt hθ)
  grind

theorem relative_replacements_bounded_le (θ τ : Rat) (r : Nat → Rat) (N : Nat) (hθ : 0 < θ)
    (_hθ1 : θ < 1) (h : ∀ k, k < N → r (k + 1) < r k - θ * maxOne (r k)) (hN : -τ ≤ r N) :
    (N : Rat) * θ ≤ r 0 + τ :=
  replacements_bounded_le θ τ r N hθ
    (fun k hk => relative_step_implies_absolute θ hθ _ _ (h k hk)) hN

theorem relative_replacements_bounded_lt (θ τ : Rat) (r : Nat → Rat) (N : Nat) (hθ : 0 < θ)
    (_hθ1 : θ < 1) (hN1 : 1 ≤ N) (h : ∀ k, k < N → r (k + 1) < r k - θ * maxOne (r k))
    (hN : -τ ≤ r N) : (N : Rat) * θ < r 0 + τ :=
  replacements_bounded_lt θ τ r N hθ hN1
    (fun k hk => relative_step_implies_absolute θ hθ _ _ (h k hk)) hN

/-! ## S6. Crossing means no feasible point -/

theorem crossed_no_point (x l v τ : Rat) (_hτ : 0 ≤ τ) (hc : v < l - τ) :
    ¬ (l ≤ x ∧ x ≤ v) := by
  intro ⟨h1, h2⟩
  grind

theorem floor_round_keeps_lower (z f : Int) (l v v' ε : Rat)
    (hl : l ≤ (z : Rat)) (hz : (z : Rat) ≤ v) (hv : v - ε ≤ v') (hf : IsFloor f (v' + ε)) :
    l ≤ (f : Rat) := by
  have := Rat.intCast_le_intCast.mpr (floor_round_valid z f v v' ε hz hv hf)
  grind

theorem floor_below_lower_no_integer_point (f : Int) (l v v' ε : Rat)
    (hv : v - ε ≤ v') (hf : IsFloor f (v' + ε)) (hfl : (f : Rat) < l) :
    ¬ ∃ z : Int, l ≤ (z : Rat) ∧ (z : Rat) ≤ v := by
  intro ⟨z, hl, hz⟩
  have := floor_round_keeps_lower z f l v v' ε hl hz hv hf
  grind

/-! ## S7. An unbounded range defeats any fixed improvement
  R = max M (d/θ), written with `if`. -/

theorem large_range_defeats_threshold (θ : Rat) (hθ : 0 < θ) (d M : Rat) :
    ∃ R : Rat, M ≤ R ∧ ¬ (d > θ * R) := by
  refine ⟨if M ≤ d / θ then d / θ else M, by split <;> grind, ?_⟩
  have hcancel : θ * (d / θ) = d := by
    have : θ ≠ 0 := by grind
    grind
  split
  · grind
  · rename_i hM
    have : θ * (d / θ) ≤ θ * M := by
      have := Rat.mul_nonneg (Rat.le_of_lt hθ) (show 0 ≤ M - d / θ by grind)
      grind
    grind

end BoundTightening

#print axioms BoundTightening.int_le_of_lt_add_one
#print axioms BoundTightening.int_le_of_sub_one_lt
#print axioms BoundTightening.floor_round_valid
#print axioms BoundTightening.ceil_round_valid
#print axioms BoundTightening.floor_round_invalid_beyond_eps
#print axioms BoundTightening.ceil_round_invalid_beyond_eps
#print axioms BoundTightening.floor_round_valid_exact
#print axioms BoundTightening.ceil_round_valid_exact
#print axioms BoundTightening.witness_floor_v
#print axioms BoundTightening.witness_floor_v_plus_eps
#print axioms BoundTightening.tolerance_keeps_one_unit_more
#print axioms BoundTightening.range_after_steps
#print axioms BoundTightening.replacements_bounded_le
#print axioms BoundTightening.replacements_bounded_lt
#print axioms BoundTightening.relative_step_implies_absolute
#print axioms BoundTightening.relative_ranges_le_first
#print axioms BoundTightening.relative_replacements_bounded_le
#print axioms BoundTightening.relative_replacements_bounded_lt
#print axioms BoundTightening.crossed_no_point
#print axioms BoundTightening.floor_round_keeps_lower
#print axioms BoundTightening.floor_below_lower_no_integer_point
#print axioms BoundTightening.large_range_defeats_threshold
