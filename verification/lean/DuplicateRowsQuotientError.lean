/-
  DuplicateRowsQuotientError.lean — the comparison of two normalized values where a quotient
  is below the normal range, over the rationals. Core Lean 4 only (no Mathlib, no imports).

  |x| is core's `Rat.abs` (`if 0 ≤ x then x else -x`). `ε` is written `eps`, `λ` is `lam`
  (a keyword of Lean), `h` (the smallest positive double) is `h`.

  Map "statement → theorem name".
  * 1 the repaired test is sound            → `repaired_sound` (both conclusions),
                                              `repaired_sound_p`, `repaired_sound_q`
  * 2 the test as built is not sound        → `as_built_not_sound` (the brief's numbers),
                                              `as_built_not_sound_exists` (the ∃ form)
  * 3 the conclusion of 1 for the entries   → `entries_of_q`, `entries_of_p`
  * 4 with the rounding of the ratio        → `rounded_ratio`
  * 5 the mixed case is refused             → `mixed_refused`
  * 6 the cost                              → `cost_refuses`, `cost_accepts`
  Helpers (copied from model-DuplicateRows.lean or new): `abs_le_iff`, `le_abs_self`,
  `neg_abs_le`, `abs_add_le`, `abs_mul`, `mul_le_mul_of_nonneg`, `abs_sub_comm`,
  `abs_sub_abs_le`, `abs_of_abs_le`.
-/

namespace DuplicateRowsQuotientError

/-! ## Absolute values -/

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

/-- The two inequalities `-|u| ≤ u ≤ |u|` in one. -/
theorem abs_bounds (u : Rat) : -Rat.abs u ≤ u ∧ u ≤ Rat.abs u :=
  ⟨neg_abs_le u, le_abs_self u⟩

theorem abs_sub_comm (u v : Rat) : Rat.abs (u - v) = Rat.abs (v - u) := by
  unfold Rat.abs; split <;> split <;> grind

/-- `|u| - |v| ≤ |u - v|`. -/
theorem abs_sub_abs_le (u v : Rat) : Rat.abs u - Rat.abs v ≤ Rat.abs (u - v) := by
  have := abs_add_le (u - v) v
  have e : u - v + v = u := by grind
  rw [e] at this
  grind

/-! ## 1. The repaired test is sound -/

/-- The core of 1, one side: with |x − xc| ≤ h/2, |y − yc| ≤ h/2, al ≤ ε·|xc| + h/2 and
|xc − yc| + 2h ≤ al, the exact values satisfy |x − y| ≤ ε·|x|. -/
theorem repaired_side (x y xc yc al eps h : Rat)
    (he0 : 0 ≤ eps) (he1 : eps ≤ 1) (hh : 0 ≤ h)
    (hx : Rat.abs (xc - x) ≤ h / 2) (hy : Rat.abs (yc - y) ≤ h / 2)
    (hal : al ≤ eps * Rat.abs xc + h / 2)
    (htest : Rat.abs (xc - yc) + 2 * h ≤ al) :
    Rat.abs (x - y) ≤ eps * Rat.abs x := by
  -- x - y = (xc - yc) - (xc - x) + (yc - y)
  have e : x - y = (xc - yc) + (-(xc - x)) + (yc - y) := by grind
  have t1 := abs_add_le ((xc - yc) + (-(xc - x))) (yc - y)
  have t2 := abs_add_le (xc - yc) (-(xc - x))
  have n1 : Rat.abs (-(xc - x)) = Rat.abs (xc - x) := by
    unfold Rat.abs; split <;> split <;> grind
  -- |x - y| ≤ |xc - yc| + h
  have hxy : Rat.abs (x - y) ≤ Rat.abs (xc - yc) + h := by
    rw [e]; grind
  -- |xc| ≤ |x| + h/2
  have hxc : Rat.abs xc ≤ Rat.abs x + h / 2 := by
    have := abs_sub_abs_le xc x
    grind
  -- ε·|xc| ≤ ε·|x| + ε·(h/2) ≤ ε·|x| + h/2
  have m1 := mul_le_mul_of_nonneg he0 hxc
  have m2 := mul_le_mul_of_nonneg (show 0 ≤ h / 2 by grind) he1
  have m3 : eps * (Rat.abs x + h / 2) = eps * Rat.abs x + h / 2 * eps := by grind
  grind

theorem repaired_sound_p (p q pc qc al eps h : Rat)
    (he0 : 0 ≤ eps) (he1 : eps ≤ 1) (hh : 0 ≤ h)
    (hp : Rat.abs (pc - p) ≤ h / 2) (hq : Rat.abs (qc - q) ≤ h / 2)
    (halp : al ≤ eps * Rat.abs pc + h / 2) (_halq : al ≤ eps * Rat.abs qc + h / 2)
    (htest : Rat.abs (pc - qc) + 2 * h ≤ al) :
    Rat.abs (p - q) ≤ eps * Rat.abs p :=
  repaired_side p q pc qc al eps h he0 he1 hh hp hq halp htest

theorem repaired_sound_q (p q pc qc al eps h : Rat)
    (he0 : 0 ≤ eps) (he1 : eps ≤ 1) (hh : 0 ≤ h)
    (hp : Rat.abs (pc - p) ≤ h / 2) (hq : Rat.abs (qc - q) ≤ h / 2)
    (_halp : al ≤ eps * Rat.abs pc + h / 2) (halq : al ≤ eps * Rat.abs qc + h / 2)
    (htest : Rat.abs (pc - qc) + 2 * h ≤ al) :
    Rat.abs (p - q) ≤ eps * Rat.abs q := by
  rw [abs_sub_comm p q]
  rw [abs_sub_comm pc qc] at htest
  exact repaired_side q p qc pc al eps h he0 he1 hh hq hp halq htest

/-- Statement 1 as written: both conclusions. -/
theorem repaired_sound (p q pc qc al eps h : Rat)
    (he0 : 0 ≤ eps) (he1 : eps ≤ 1) (hh : 0 ≤ h)
    (hp : Rat.abs (pc - p) ≤ h / 2) (hq : Rat.abs (qc - q) ≤ h / 2)
    (halp : al ≤ eps * Rat.abs pc + h / 2) (halq : al ≤ eps * Rat.abs qc + h / 2)
    (htest : Rat.abs (pc - qc) + 2 * h ≤ al) :
    Rat.abs (p - q) ≤ eps * Rat.abs p ∧ Rat.abs (p - q) ≤ eps * Rat.abs q :=
  ⟨repaired_sound_p p q pc qc al eps h he0 he1 hh hp hq halp halq htest,
   repaired_sound_q p q pc qc al eps h he0 he1 hh hp hq halp halq htest⟩

/-! ## 2. The test as built is not sound -/

/-- The brief's numbers, in units of h (h = 1), ε = 1/10^10: p = 2, q = 12/5, pc = qc = 2,
al = 0, written out as literals in the order ε, h; |pc − p|, |qc − q|; the two bounds on al,
0 ≤ al; the test as built |pc − qc| ≤ al; |p − q| > ε·|q|, |p − q| > ε·|p|. Every hypothesis of 1 except the repaired test holds, the test as built
|pc − qc| ≤ al holds, and |p − q| exceeds both ε·|q| and ε·|p|. -/
theorem as_built_not_sound :
    (0 < (1 / 10000000000 : Rat) ∧ (1 / 10000000000 : Rat) ≤ 1 ∧ (0 : Rat) < 1) ∧
    Rat.abs ((2 : Rat) - 2) ≤ 1 / 2 ∧ Rat.abs ((2 : Rat) - 12 / 5) ≤ 1 / 2 ∧
    (0 : Rat) ≤ 1 / 10000000000 * Rat.abs (2 : Rat) + 1 / 2 ∧
    (0 : Rat) ≤ 1 / 10000000000 * Rat.abs (2 : Rat) + 1 / 2 ∧ (0 : Rat) ≤ 0 ∧
    Rat.abs ((2 : Rat) - 2) ≤ 0 ∧
    Rat.abs ((2 : Rat) - 12 / 5) > 1 / 10000000000 * Rat.abs (12 / 5 : Rat) ∧
    Rat.abs ((2 : Rat) - 12 / 5) > 1 / 10000000000 * Rat.abs (2 : Rat) := by
  have a0 : Rat.abs ((2 : Rat) - 2) = 0 := by
    rw [Rat.abs_of_nonneg (by grind)]; grind
  have a1 : Rat.abs ((2 : Rat) - 12 / 5) = 2 / 5 := by
    rw [Rat.abs_of_nonpos (by grind)]; grind
  have a2 : Rat.abs (2 : Rat) = 2 := Rat.abs_of_nonneg (by grind)
  have a3 : Rat.abs (12 / 5 : Rat) = 12 / 5 := Rat.abs_of_nonneg (by grind)
  rw [a0, a1, a2, a3]
  refine ⟨⟨?_, ?_, ?_⟩, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> grind

/-- Statement 2 in its ∃ form. -/
theorem as_built_not_sound_exists :
    ∃ p q pc qc al eps h : Rat,
      0 < eps ∧ eps ≤ 1 ∧ 0 < h ∧
      Rat.abs (pc - p) ≤ h / 2 ∧ Rat.abs (qc - q) ≤ h / 2 ∧
      al ≤ eps * Rat.abs pc + h / 2 ∧ al ≤ eps * Rat.abs qc + h / 2 ∧ 0 ≤ al ∧
      Rat.abs (pc - qc) ≤ al ∧
      Rat.abs (p - q) > eps * Rat.abs q ∧ Rat.abs (p - q) > eps * Rat.abs p := by
  obtain ⟨⟨e0, e1, h0⟩, r⟩ := as_built_not_sound
  exact ⟨2, 12 / 5, 2, 2, 0, 1 / 10000000000, 1, e0, e1, h0, r⟩

/-! ## 3. What the conclusion of 1 means for the entries -/

theorem entries_of_q (a1 b1 aj bj eps : Rat) (_ha : a1 ≠ 0) (hb : b1 ≠ 0)
    (h : Rat.abs (aj / a1 - bj / b1) ≤ eps * Rat.abs (bj / b1)) :
    Rat.abs (bj - (b1 / a1) * aj) ≤ eps * Rat.abs bj := by
  -- bj - λ·aj = b1 · (bj/b1 - aj/a1)
  have e : bj - (b1 / a1) * aj = b1 * (-(aj / a1 - bj / b1)) := by grind
  have eq : bj = b1 * (bj / b1) := by grind
  have n1 : Rat.abs (-(aj / a1 - bj / b1)) = Rat.abs (aj / a1 - bj / b1) := by
    unfold Rat.abs; split <;> split <;> grind
  rw [e, abs_mul, n1]
  have m := mul_le_mul_of_nonneg (Rat.abs_nonneg (x := b1)) h
  have r : Rat.abs bj = Rat.abs b1 * Rat.abs (bj / b1) := by
    conv => lhs; rw [eq]
    rw [abs_mul]
  rw [r]
  grind

theorem entries_of_p (a1 b1 aj bj eps : Rat) (ha : a1 ≠ 0) (_hb : b1 ≠ 0)
    (h : Rat.abs (aj / a1 - bj / b1) ≤ eps * Rat.abs (aj / a1)) :
    Rat.abs (aj - (a1 / b1) * bj) ≤ eps * Rat.abs aj := by
  -- aj - (a1/b1)·bj = a1 · (aj/a1 - bj/b1)
  have e : aj - (a1 / b1) * bj = a1 * (aj / a1 - bj / b1) := by grind
  have eq : aj = a1 * (aj / a1) := by grind
  rw [e, abs_mul]
  have m := mul_le_mul_of_nonneg (Rat.abs_nonneg (x := a1)) h
  have r : Rat.abs aj = Rat.abs a1 * Rat.abs (aj / a1) := by
    conv => lhs; rw [eq]
    rw [abs_mul]
  rw [r]
  grind

/-! ## 4. With the rounding of the ratio that is returned -/

theorem rounded_ratio (aj bj lam theta t eps : Rat) (_he : 0 ≤ eps)
    (h : Rat.abs (bj - lam * aj) ≤ eps * Rat.abs bj) (ht : Rat.abs theta ≤ t) :
    Rat.abs (bj - (lam * (1 + theta)) * aj) ≤ (eps + t * (1 + eps)) * Rat.abs bj := by
  have e : bj - (lam * (1 + theta)) * aj = (bj - lam * aj) + (-theta) * (lam * aj) := by grind
  have t1 := abs_add_le (bj - lam * aj) ((-theta) * (lam * aj))
  have n1 : Rat.abs (-theta) = Rat.abs theta := by
    unfold Rat.abs; split <;> split <;> grind
  have m1 : Rat.abs ((-theta) * (lam * aj)) = Rat.abs theta * Rat.abs (lam * aj) := by
    rw [abs_mul, n1]
  -- |λ·aj| ≤ |bj| + |bj − λ·aj| ≤ (1 + ε)·|bj|
  have l1 : Rat.abs (lam * aj) ≤ (1 + eps) * Rat.abs bj := by
    have := abs_sub_abs_le (lam * aj) bj
    rw [abs_sub_comm (lam * aj) bj] at this
    grind
  have hb := Rat.abs_nonneg (x := bj)
  have hla := Rat.abs_nonneg (x := lam * aj)
  have hth := Rat.abs_nonneg (x := theta)
  have ht0 : 0 ≤ t := Rat.le_trans hth ht
  -- |θ|·|λ aj| ≤ t·|λ aj| ≤ t·(1 + ε)·|bj|
  have k1 : Rat.abs theta * Rat.abs (lam * aj) ≤ t * Rat.abs (lam * aj) := by
    have := mul_le_mul_of_nonneg hla ht
    grind
  have k2 := mul_le_mul_of_nonneg ht0 l1
  rw [e]
  grind

/-! ## 5. A quotient far above the other is refused (the mixed case) -/

theorem mixed_refused (pc qc al eps h M : Rat)
    (_he0 : 0 ≤ eps) (he1 : eps ≤ 1) (hh : 0 ≤ h) (_hM : 0 < M)
    (hpc : Rat.abs pc < M) (hqc : Rat.abs qc ≥ 2 * M)
    (hal : al ≤ eps * Rat.abs pc + h / 2) :
    ¬ (Rat.abs (pc - qc) + 2 * h ≤ al) := by
  intro htest
  have d := abs_sub_abs_le qc pc
  rw [abs_sub_comm qc pc] at d
  have hp0 := Rat.abs_nonneg (x := pc)
  -- ε·|pc| ≤ |pc|
  have m := mul_le_mul_of_nonneg hp0 he1
  grind

/-! ## 6. The cost -/

theorem cost_refuses (pc qc al eps h : Rat) (_hh : 0 < h) (_hpq : pc = qc)
    (_hal1 : eps * Rat.abs pc - h / 2 ≤ al) (hal2 : al ≤ eps * Rat.abs pc + h / 2)
    (hsmall : eps * Rat.abs pc < 3 * h / 2) :
    ¬ (Rat.abs (pc - qc) + 2 * h ≤ al) := by
  subst _hpq
  have z : Rat.abs (pc - pc) = 0 := by
    rw [show pc - pc = 0 by grind]; exact Rat.abs_zero
  rw [z]
  grind

theorem cost_accepts (pc qc al eps h : Rat) (_hh : 0 < h) (_hpq : pc = qc)
    (hal1 : eps * Rat.abs pc - h / 2 ≤ al) (_hal2 : al ≤ eps * Rat.abs pc + h / 2)
    (hlarge : eps * Rat.abs pc ≥ 5 * h / 2) :
    Rat.abs (pc - qc) + 2 * h ≤ al := by
  subst _hpq
  have z : Rat.abs (pc - pc) = 0 := by
    rw [show pc - pc = 0 by grind]; exact Rat.abs_zero
  rw [z]
  grind

end DuplicateRowsQuotientError

#print axioms DuplicateRowsQuotientError.repaired_sound
#print axioms DuplicateRowsQuotientError.repaired_sound_p
#print axioms DuplicateRowsQuotientError.repaired_sound_q
#print axioms DuplicateRowsQuotientError.as_built_not_sound
#print axioms DuplicateRowsQuotientError.as_built_not_sound_exists
#print axioms DuplicateRowsQuotientError.entries_of_q
#print axioms DuplicateRowsQuotientError.entries_of_p
#print axioms DuplicateRowsQuotientError.rounded_ratio
#print axioms DuplicateRowsQuotientError.mixed_refused
#print axioms DuplicateRowsQuotientError.cost_refuses
#print axioms DuplicateRowsQuotientError.cost_accepts
