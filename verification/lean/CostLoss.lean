/-
  CostLoss.lean — what the rounding of a cost update is worth (presolve rule P6, free column singletons, and the doubleton
  equations, SPECIFICATION-v0.2.md §7.2, §7.8).  Repair of §13.17 item 59 (j)
  (`theDefaultSolveAnswersTheOptimumOfAFreeSingletonWithALargeCost`).

  The rule takes `x_j` out through its equation and writes `c_k − (c_j / a)·w_k` as the cost of every other column of the
  row.  In exact arithmetic the optimum is that of the model (`objective_preserved` in FreeColumnSingletons.lean).  In
  doubles the new cost is a rounded number, and where `c_j / a · w_k` is much larger than `c_k` most of `c_k` is gone.
  FreeColumnSingletonCost.lean says what the rounding does to the SIGN of one cost; here is what it does to the optimum.

  C1  a point that is best for working costs, each within e_k of the true one, is worth at most Σ e_k·|x_k − p_k| more than
      any other point x of the same set (`loss`); attained (`loss_attained`).  Over a box of width r_k: at most Σ e_k·r_k
      (`loss_over_a_box`).
  C2  where every e_k is at most τ that is no more than what a simplex engine leaves that stops with reduced costs down to
      −τ (`within_the_tolerance`, and `the_engine_leaves_as_much` for the latter).  This is the limit the rule uses.
  C3  "the updated costs, each rounded once, keep the optimum" is refuted with the numbers of the finding: the costs 0.30
      and 0.29 beside 1e14 become one number, the point (1, 0) is best for them, and it costs 0.01 more than (0, 1)
      (`rounded_once_is_refuted`, `the_two_costs_are_one`).
  C4  the error of a cost after an update: its own before, the one of c_j times |w/a|, the rounding of the quotient times
      |w|, and the rounding of what is written (`error_after_an_update`); attained (`error_attained`).  So along a chain
      an error is multiplied by the ratios, and "each update alone within τ" is refuted (`each_update_alone_refuted`).
  C5  a column that cannot move loses nothing (`fixed_column_loses_nothing`).

  Where the claims stop: rational arithmetic; the size of an error is a hypothesis (the code measures it).  Nothing says
  that a step the limit refuses would have changed the answer: C1 is a bound.
  Self-contained, core Lean only, no imports; numbers by `decide +kernel` (no `native_decide`).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean CostLoss.lean
-/

namespace CostLoss

/-! # Helpers (copied from SingletonReach.lean) -/

theorem mul_le_mul_of_nonneg {d a b : Rat} (hd : 0 ≤ d) (h : a ≤ b) : d * a ≤ d * b := by
  have := Rat.mul_nonneg hd (show 0 ≤ b - a by grind)
  grind

theorem abs_le_iff {u c : Rat} : u.abs ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs; split <;> grind

theorem abs_nonneg' (u : Rat) : 0 ≤ u.abs := by unfold Rat.abs; split <;> grind

theorem abs_neg' (u : Rat) : (-u).abs = u.abs := by unfold Rat.abs; split <;> split <;> grind

theorem abs_mul' (u v : Rat) : (u * v).abs = u.abs * v.abs := by
  have hn : ∀ w : Rat, 0 ≤ w → w.abs = w := fun w h => by unfold Rat.abs; split <;> grind
  have hm : ∀ w : Rat, w ≤ 0 → w.abs = -w := fun w h => by unfold Rat.abs; split <;> grind
  rcases Rat.le_total (a := 0) (b := u) with hu | hu <;>
    rcases Rat.le_total (a := 0) (b := v) with hv | hv
  · rw [hn u hu, hn v hv, hn _ (Rat.mul_nonneg hu hv)]
  · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
    rw [hn u hu, hm v hv, hm _ (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
    rw [hm u hu, hn v hv, hm _ (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
    rw [hm u hu, hm v hv, hn _ (by grind)]; grind

theorem abs_add_le' (u v : Rat) : (u + v).abs ≤ u.abs + v.abs := by
  have h1 := abs_le_iff.mp (Rat.le_refl (a := u.abs))
  have h2 := abs_le_iff.mp (Rat.le_refl (a := v.abs))
  exact abs_le_iff.mpr ⟨by grind, by grind⟩

/-- One product is at most the product of the magnitudes, the first of them bounded. -/
theorem mul_le_of_abs {d e v : Rat} (hd : d.abs ≤ e) : d * v ≤ e * v.abs := by
  have h1 := (abs_le_iff.mp (Rat.le_refl (a := (d * v).abs))).2
  rw [abs_mul'] at h1
  have h2 := mul_le_mul_of_nonneg (abs_nonneg' v) hd
  grind

/-! # Columns: their costs, and two points -/

/-- A column of the reduced problem. -/
structure Col where
  /-- The true cost, that of exact arithmetic. -/
  c : Rat
  /-- The working cost, the one that was written. -/
  h : Rat
  /-- A bound of the distance between the two. -/
  e : Rat
  /-- The value at the point that is best for the working costs. -/
  p : Rat
  /-- The value at another point of the same set. -/
  x : Rat

/-- `Σ f_k·g_k`. -/
def total (f g : Col → Rat) : List Col → Rat
  | [] => 0
  | k :: r => f k * g k + total f g r

/-- The distance between the two points in one column. -/
def Col.move (k : Col) : Rat := (k.x - k.p).abs

/-! # C1 -/

/-- The true costs of the two points differ by no more than the working ones and `Σ e_k·|x_k − p_k|`. -/
theorem costs_differ (l : List Col) (he : ∀ k ∈ l, (k.c - k.h).abs ≤ k.e) :
    total Col.c Col.p l - total Col.c Col.x l
      ≤ total Col.h Col.p l - total Col.h Col.x l + total Col.e Col.move l := by
  induction l with
  | nil => simp only [total]; decide +kernel
  | cons k r ih =>
    have hr := ih (fun j hj => he j (List.mem_cons_of_mem _ hj))
    have hk := mul_le_of_abs (v := k.p - k.x) (he k List.mem_cons_self)
    have hn : (k.p - k.x).abs = k.move := by
      have := abs_neg' (k.x - k.p)
      have e : -(k.x - k.p) = k.p - k.x := by grind
      rw [e] at this; exact this
    rw [hn] at hk
    simp only [total]
    grind

/-- **C1.** The point that is best for the working costs is worth at most `Σ e_k·|x_k − p_k|` more than any other. -/
theorem loss (l : List Col) (he : ∀ k ∈ l, (k.c - k.h).abs ≤ k.e)
    (best : total Col.h Col.p l ≤ total Col.h Col.x l) :
    total Col.c Col.p l ≤ total Col.c Col.x l + total Col.e Col.move l := by
  have := costs_differ l he
  grind

/-- Attained: one column whose cost `e` was written as 0. -/
theorem loss_attained (e d : Rat) (he : 0 ≤ e) (hd : 0 ≤ d) :
    let l : List Col := [⟨e, 0, e, d, 0⟩]
    (∀ k ∈ l, (k.c - k.h).abs ≤ k.e) ∧ total Col.h Col.p l ≤ total Col.h Col.x l
      ∧ total Col.c Col.p l = total Col.c Col.x l + total Col.e Col.move l := by
  intro l
  have h1 : (e - 0 : Rat).abs = e := by unfold Rat.abs; split <;> grind
  have h2 : ((0 : Rat) - d).abs = d := by unfold Rat.abs; split <;> grind
  refine ⟨?_, ?_, ?_⟩
  · intro k hk
    simp only [l, List.mem_singleton] at hk
    subst hk
    show (e - 0 : Rat).abs ≤ e
    rw [h1]; exact Rat.le_refl
  · simp only [l, total]; grind
  · simp only [l, total, Col.move]; rw [h2]; grind

/-- The columns' values lie in boxes of the widths `r`: the two points are at most that far apart. -/
theorem loss_over_a_box (r : Col → Rat) (l : List Col) (he : ∀ k ∈ l, (k.c - k.h).abs ≤ k.e)
    (hr : ∀ k ∈ l, k.move ≤ r k) (best : total Col.h Col.p l ≤ total Col.h Col.x l) :
    total Col.c Col.p l ≤ total Col.c Col.x l + total Col.e r l := by
  have h1 := loss l he best
  have h2 : total Col.e Col.move l ≤ total Col.e r l := by
    clear h1 best
    induction l with
    | nil => simp only [total]; exact Rat.le_refl
    | cons k t ih =>
      have ht := ih (fun j hj => he j (List.mem_cons_of_mem _ hj)) (fun j hj => hr j (List.mem_cons_of_mem _ hj))
      have h0 : 0 ≤ k.e := Rat.le_trans (abs_nonneg' _) (he k List.mem_cons_self)
      have hk := mul_le_mul_of_nonneg h0 (hr k List.mem_cons_self)
      simp only [total]
      grind
  grind

/-! # C2 -/

/-- **C2.** Every error at most τ: at most `τ·Σ|x_k − p_k|` is lost. -/
theorem within_the_tolerance (τ : Rat) (l : List Col) (he : ∀ k ∈ l, (k.c - k.h).abs ≤ τ)
    (best : total Col.h Col.p l ≤ total Col.h Col.x l) :
    total Col.c Col.p l ≤ total Col.c Col.x l + total (fun _ => τ) Col.move l := by
  have key : ∀ m : List Col, (∀ k ∈ m, (k.c - k.h).abs ≤ τ) →
      total Col.c Col.p m - total Col.c Col.x m
        ≤ total Col.h Col.p m - total Col.h Col.x m + total (fun _ => τ) Col.move m := by
    intro m hm
    induction m with
    | nil => simp only [total]; decide +kernel
    | cons k r ih =>
      have hr := ih (fun j hj => hm j (List.mem_cons_of_mem _ hj))
      have hk := mul_le_of_abs (v := k.p - k.x) (hm k List.mem_cons_self)
      have hn : (k.p - k.x).abs = k.move := by
        have := abs_neg' (k.x - k.p)
        have e : -(k.x - k.p) = k.p - k.x := by grind
        rw [e] at this; exact this
      rw [hn] at hk
      simp only [total]
      grind
  have := key l he
  grind

/-- What an engine leaves that stops with a reduced cost of −τ: the column `h = −τ` at its lower bound, `d` from the best
point.  The costs are exact here (`c = h`), and the point it stops at is worth `τ·d` more. -/
theorem the_engine_leaves_as_much (τ d : Rat) :
    let l : List Col := [⟨-τ, -τ, 0, 0, d⟩]
    total Col.c Col.p l = total Col.c Col.x l + τ * d := by
  intro l
  simp only [l, total]
  grind

/-! # C3 -/

/-- 0.30 − 1e14 and 0.29 − 1e14 both lie within 1/128 of the double −99999999999999.703125 (the doubles there are 1/64
apart), so that is what both costs become. -/
theorem the_two_costs_are_one :
    let n : Rat := -(99999999999999 + 45 / 64)
    ((3 : Rat) / 10 - 100000000000000 - n).abs ≤ 1 / 128 ∧ ((29 : Rat) / 100 - 100000000000000 - n).abs ≤ 1 / 128 := by
  decide +kernel

/-- **C3.** With them the point (1, 0) is best over `x1 + x2 ≤ 1`, x ≥ 0, and in the true costs it is 0.01 worse than
(0, 1): the wrong optimum of the finding. -/
theorem rounded_once_is_refuted :
    let n : Rat := -(99999999999999 + 45 / 64)
    let l : List Col := [⟨3 / 10 - 100000000000000, n, 1 / 128, 1, 0⟩, ⟨29 / 100 - 100000000000000, n, 1 / 128, 0, 1⟩]
    (∀ x1 x2 : Rat, 0 ≤ x1 → 0 ≤ x2 → x1 + x2 ≤ 1 → n * 1 + n * 0 ≤ n * x1 + n * x2)
      ∧ total Col.h Col.p l ≤ total Col.h Col.x l
      ∧ total Col.c Col.p l = total Col.c Col.x l + 1 / 100
      ∧ total Col.c Col.x l + total Col.e Col.move l = total Col.c Col.x l + 1 / 64 := by
  intro n l
  refine ⟨?_, by decide +kernel, by decide +kernel, by decide +kernel⟩
  intro x1 x2 h1 h2 h
  have hn : n ≤ 0 := by decide +kernel
  have := Rat.mul_nonneg (show 0 ≤ -n by grind) (show 0 ≤ 1 - (x1 + x2) by grind)
  grind

/-! # C4 -/

/-- **C4.** The error of a cost after an update.  `ck`, `cj` the true costs, `hk`, `hj` the working ones, `q` the working
quotient, `n` what is written. -/
theorem error_after_an_update {ck cj hk hj a w q n ek ej eq en : Rat}
    (hk' : (ck - hk).abs ≤ ek) (hj' : (cj - hj).abs ≤ ej) (hq : (hj / a - q).abs ≤ eq)
    (hn : (hk - q * w - n).abs ≤ en) :
    (ck - cj / a * w - n).abs ≤ ek + (w / a).abs * ej + w.abs * eq + en := by
  have e : ck - cj / a * w - n
      = ((ck - hk) + (-((cj - hj) * (w / a)))) + (-((hj / a - q) * w) + (hk - q * w - n)) := by
    simp only [Rat.div_def]; grind
  rw [e]
  have t1 := abs_add_le' ((ck - hk) + (-((cj - hj) * (w / a)))) (-((hj / a - q) * w) + (hk - q * w - n))
  have t2 := abs_add_le' (ck - hk) (-((cj - hj) * (w / a)))
  have t3 := abs_add_le' (-((hj / a - q) * w)) (hk - q * w - n)
  rw [abs_neg', abs_mul'] at t2
  rw [abs_neg', abs_mul'] at t3
  have m1 := mul_le_mul_of_nonneg (abs_nonneg' (w / a)) hj'
  have m2 := mul_le_mul_of_nonneg (abs_nonneg' w) hq
  grind

/-- Attained, for every size of the four errors: `a = 1`, `w = −1`. -/
theorem error_attained (ek ej eq en : Rat) :
    let ck := ek; let cj := ej; let hk : Rat := 0; let hj : Rat := 0; let a : Rat := 1; let w : Rat := -1
    let q : Rat := -eq; let n : Rat := -eq - en
    ck - hk = ek ∧ cj - hj = ej ∧ hj / a - q = eq ∧ hk - q * w - n = en
      ∧ ck - cj / a * w - n = ek + ej + eq + en := by
  intro ck cj hk hj a w q n
  have h1 : (0 : Rat) / 1 = 0 := by decide +kernel
  have h2 : ej / 1 = ej := by rw [Rat.div_def]; have : (1 : Rat)⁻¹ = 1 := by decide +kernel
                              rw [this]; grind
  refine ⟨by grind, by grind, ?_, by grind, ?_⟩
  · show (0 : Rat) / 1 - -eq = eq
    rw [h1]; grind
  · show ek - ej / 1 * -1 - (-eq - en) = ek + ej + eq + en
    rw [h2]; grind

/-- "Each update alone loses at most τ" says nothing of a chain: an error of 1e-7 in `c_j`, a ratio of −1000 and exact
arithmetic from there on leave an error of 1e-4 in `c_k`. -/
theorem each_update_alone_refuted :
    let τ : Rat := 1 / 10 ^ 7
    let cj : Rat := 1 + τ; let hj : Rat := 1; let a : Rat := 1; let w : Rat := -1000; let ck : Rat := 0; let hk : Rat := 0
    let q : Rat := hj / a; let n : Rat := hk - q * w
    (cj - hj).abs ≤ τ ∧ (hk - q * w - n).abs ≤ τ ∧ (ck - cj / a * w - n).abs = 1000 * τ := by
  decide +kernel

/-! # C5 -/

/-- **C5.** A column that has the same value at both points adds nothing, whatever its error. -/
theorem fixed_column_loses_nothing (k : Col) (h : k.x = k.p) : k.e * k.move = 0 := by
  have : k.move = 0 := by
    unfold Col.move
    have e : k.x - k.p = 0 := by grind
    rw [e]; decide +kernel
  rw [this]; grind

end CostLoss

#print axioms CostLoss.loss
#print axioms CostLoss.loss_attained
#print axioms CostLoss.loss_over_a_box
#print axioms CostLoss.within_the_tolerance
#print axioms CostLoss.the_engine_leaves_as_much
#print axioms CostLoss.the_two_costs_are_one
#print axioms CostLoss.rounded_once_is_refuted
#print axioms CostLoss.error_after_an_update
#print axioms CostLoss.error_attained
#print axioms CostLoss.each_update_alone_refuted
#print axioms CostLoss.fixed_column_loses_nothing
