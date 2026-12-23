/-
  CutoffSigns.lean — exact-arithmetic mathematics behind the answer `.cutoff` of the dual
  simplex loop (`SimplexEngine.runDual`), written for the repair of SPECIFICATION-v0.2.md
  §13.17 item 77 (b) and (i) 2.

  The loop compares the objective of its current point with a cutoff: "the dual objective only
  grows; once it reaches the cutoff the node is done". The point is basic, it satisfies the
  rows, and it need NOT lie within its bounds: the dual method works outside of them until the
  end. The question here is when `cᵀp ≥ cutoff` says that no feasible point is below the cutoff.

  Everything is over `Rat`; there is no floating point.  Core Lean only (no Mathlib).
  Check with:  lean verification/lean/CutoffSigns.lean

  Encoding (that of the engine, and of StartPerturbation.lean).
  * `n` columns, structural and logical, `k` rows, the system `M·x = 0`; costs `c`; multipliers
    `y`; reduced costs `rc M c y j = c_j − Σ_i M_ij·y_i`; bounds `lo hi : Fin n → Option Rat`
    (`none` is infinite).
  * `residual M p i = (M·p)_i`, zero where the values satisfy row i.
  * `RightSigns lo hi d p`: a column with `d_j > 0` stands at its lower bound and one with
    `d_j < 0` at its upper bound. A basic column has `d_j = 0`. Nothing is asked of a column
    with `d_j = 0`, so `p` may be outside of its bounds there.

  Map: theorem → status → what it backs.
  * C1 `objective_gap` — proved: for any two points and any multipliers
    `cᵀp − cᵀx = Σ_i y_i·((M·p)_i − (M·x)_i) + Σ_j d_j·(p_j − x_j)`.
  * C2 `objective_is_a_bound` — proved: with zero residual and the right signs `cᵀp ≤ cᵀx` for
    every feasible `x`, whether or not `p` is within its bounds. So `.cutoff` is right there
    (`cutoff_is_right`).
  * C3 `zero_residual_is_not_enough` — the claim "at a point that satisfies the rows the
    objective is a bound" is REFUTED, on the LP of two rows of the test
    `theDualMethodDoesNotAnswerCutoffAboveTheOptimum`: value 31 against a feasible point of
    value 25.2, and `the_signs_there`: every choice of multipliers that prices x2 at zero, as
    those of the basis {x1, x2} do, gives x0 the reduced cost −1. This is why a residual check before `.cutoff` alone
    does not repair the finding, and why the loop also asks for the signs.
  * C4 `right_signs_are_not_enough` — the claim "with the right signs the objective is a bound"
    is REFUTED without the residual: one row, a value wrong by 4. This is why the loop also asks
    for the residual check.
  * C5 `bound_within_tolerances` — proved: with reduced costs wrong by at most `ε`, residuals
    `r_i` and a feasible `x` within `R_j` of `p_j`, `cᵀp ≤ cᵀx + Σ_i y_i·r_i + ε·Σ_j R_j`. The
    code tests `ε ≤ tol.dualFeasibility` and a residual of 1e-6 relative, so its answer is right
    up to this amount and not exactly; the bound that is handed over with it is computed apart,
    from the multipliers (`DualBound.lean`, `weak_duality`).

  What is NOT claimed: anything about doubles; that the loop reaches such a point; that the
  amount in C5 is small (the multipliers can be large).
-/

namespace CutoffSigns

/-! ## Sums (copied from NodeReach.lean) -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

theorem sumN_add : ∀ (n : Nat) (f g : Fin n → Rat),
    sumN n (fun j => f j + g j) = sumN n f + sumN n g := by
  intro n
  induction n with
  | zero => intro f g; show (0 : Rat) = 0 + 0; grind
  | succ n ih =>
    intro f g
    simp only [sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc)]
    grind

theorem sumN_mul : ∀ (n : Nat) (k : Rat) (f : Fin n → Rat),
    sumN n (fun j => k * f j) = k * sumN n f := by
  intro n
  induction n with
  | zero => intro k f; simp [sumN]
  | succ n ih =>
    intro k f
    simp only [sumN]
    rw [ih k (fun i => f i.castSucc)]
    grind

/-- Termwise `≤` gives `≤` of the sums. -/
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

/-- The exchange of sums: `Σ_i r_i·(Σ_j A_ij·x_j) = Σ_j (Σ_i A_ij·r_i)·x_j`. -/
theorem sumN_exchange : ∀ (m n : Nat) (A : Fin m → Fin n → Rat) (r : Fin m → Rat)
    (x : Fin n → Rat),
    sumN m (fun i => r i * sumN n (fun j => A i j * x j)) =
    sumN n (fun j => sumN m (fun i => A i j * r i) * x j) := by
  intro m
  induction m with
  | zero =>
    intro n A r x
    have h := sumN_mul n 0 x
    simp only [sumN]
    grind
  | succ m ih =>
    intro n A r x
    have h := ih n (fun i => A i.castSucc) (fun i => r i.castSucc) x
    simp only [sumN]
    rw [h]
    have e : (fun j => (sumN m (fun i => A i.castSucc j * r i.castSucc) +
        A (Fin.last m) j * r (Fin.last m)) * x j) =
        (fun j => sumN m (fun i => A i.castSucc j * r i.castSucc) * x j +
          r (Fin.last m) * (A (Fin.last m) j * x j)) := by
      funext j; grind
    rw [e, sumN_add, sumN_mul]

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

theorem sumN_five (f : Fin 5 → Rat) : sumN 5 f = f 0 + f 1 + f 2 + f 3 + f 4 := by
  simp [sumN]; grind

theorem fin1 : ∀ i : Fin 1, i = 0 := by decide
theorem fin2 : ∀ i : Fin 2, i = 0 ∨ i = 1 := by decide
theorem fin5 : ∀ j : Fin 5, j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 ∨ j = 4 := by decide

/-! ## The program -/

/-- The reduced cost `d_j = c_j − Σ_i M_ij·y_i`. -/
def rc {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat) (j : Fin n) : Rat :=
  c j - sumN k (fun i => M i j * y i)

/-- The residual of row `i` at `p`. -/
def residual {k n : Nat} (M : Fin k → Fin n → Rat) (p : Fin n → Rat) (i : Fin k) : Rat := dot (M i) p

/-- A feasible point: the rows hold and every column is within its bounds. -/
def Feasible {k n : Nat} (M : Fin k → Fin n → Rat) (lo hi : Fin n → Option Rat) (x : Fin n → Rat) : Prop :=
  (∀ i, residual M x i = 0) ∧ ∀ j, (∀ l, lo j = some l → l ≤ x j) ∧ (∀ u, hi j = some u → x j ≤ u)

/-- A column with a positive reduced cost stands at its lower bound, one with a negative
reduced cost at its upper bound. -/
def RightSigns {n : Nat} (lo hi : Fin n → Option Rat) (d p : Fin n → Rat) : Prop :=
  ∀ j, (0 < d j → lo j = some (p j)) ∧ (d j < 0 → hi j = some (p j))

/-! ## C1. The gap between two points -/

/-- `cᵀp = Σ_i y_i·(M·p)_i + Σ_j d_j·p_j` for every `p` and every `y`. -/
theorem objective_split {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat)
    (p : Fin n → Rat) :
    dot c p = sumN k (fun i => y i * residual M p i) + sumN n (fun j => rc M c y j * p j) := by
  have ex := sumN_exchange k n M y p
  have e : (fun j => rc M c y j * p j) =
      (fun j => c j * p j + (-1) * (sumN k (fun i => M i j * y i) * p j)) := by
    funext j; unfold rc; grind
  rw [e, sumN_add, sumN_mul]
  unfold dot residual dot
  rw [ex]
  grind

/-- **C1.** For any two points and any multipliers. -/
theorem objective_gap {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (y : Fin k → Rat)
    (p x : Fin n → Rat) :
    dot c p - dot c x = sumN k (fun i => y i * (residual M p i - residual M x i)) +
      sumN n (fun j => rc M c y j * (p j - x j)) := by
  have hp := objective_split M c y p
  have hx := objective_split M c y x
  have e1 : (fun i => y i * (residual M p i - residual M x i)) =
      (fun i => y i * residual M p i + (-1) * (y i * residual M x i)) := by funext i; grind
  have e2 : (fun j => rc M c y j * (p j - x j)) =
      (fun j => rc M c y j * p j + (-1) * (rc M c y j * x j)) := by funext j; grind
  rw [e1, e2, sumN_add, sumN_add, sumN_mul, sumN_mul]
  grind

/-! ## C2. Zero residual and right signs: the objective is a bound -/

/-- One column's part: with the right sign, `d·(p − x) ≤ 0` for every `x` within the bounds. -/
theorem term_nonpos {d p x : Rat} {lo hi : Option Rat}
    (h1 : 0 < d → lo = some p) (h2 : d < 0 → hi = some p)
    (hlo : ∀ l, lo = some l → l ≤ x) (hhi : ∀ u, hi = some u → x ≤ u) : d * (p - x) ≤ 0 := by
  by_cases hp : 0 < d
  · have h := hlo p (h1 hp)
    have := Rat.mul_le_mul_of_nonneg_left (show p - x ≤ 0 by grind) (show 0 ≤ d by grind)
    grind
  · by_cases hn : d < 0
    · have h := hhi p (h2 hn)
      have := Rat.mul_le_mul_of_nonneg_left (show 0 ≤ p - x by grind) (show 0 ≤ -d by grind)
      grind
    · have : d = 0 := by grind
      rw [this]; grind

/-- **C2.** A point that satisfies the rows exactly, with reduced costs of the right signs: its
objective is at most that of every feasible point. `p` need not be within its bounds. -/
theorem objective_is_a_bound {k n : Nat} {M : Fin k → Fin n → Rat} {c : Fin n → Rat}
    {lo hi : Fin n → Option Rat} {y : Fin k → Rat} {p x : Fin n → Rat}
    (hr : ∀ i, residual M p i = 0) (hs : RightSigns lo hi (rc M c y) p) (hx : Feasible M lo hi x) :
    dot c p ≤ dot c x := by
  have g := objective_gap M c y p x
  have z : sumN k (fun i => y i * (residual M p i - residual M x i)) ≤ sumN k (fun _ => 0 * 0) :=
    sumN_le k _ _ (fun i => by rw [hr i, hx.1 i]; grind)
  have w : sumN n (fun j => rc M c y j * (p j - x j)) ≤ sumN n (fun _ => 0 * 0) :=
    sumN_le n _ _ (fun j => by
      have := term_nonpos (hs j).1 (hs j).2 (hx.2 j).1 (hx.2 j).2
      grind)
  rw [sumN_mul k 0 (fun _ => 0)] at z
  rw [sumN_mul n 0 (fun _ => 0)] at w
  grind

/-- C2 as the loop uses it: the objective has reached the cutoff, so no feasible point is below. -/
theorem cutoff_is_right {k n : Nat} {M : Fin k → Fin n → Rat} {c : Fin n → Rat}
    {lo hi : Fin n → Option Rat} {y : Fin k → Rat} {p : Fin n → Rat} {cutoff : Rat}
    (hr : ∀ i, residual M p i = 0) (hs : RightSigns lo hi (rc M c y) p) (h : cutoff ≤ dot c p) :
    ¬ ∃ x, Feasible M lo hi x ∧ dot c x < cutoff := by
  rintro ⟨x, hx, hlt⟩
  have := objective_is_a_bound hr hs hx
  grind

/-! ## C3. A zero residual is not enough -/

/-- Five numbers as a vector. -/
def v5 (a b c d e : Rat) : Fin 5 → Rat := fun j =>
  if j = 0 then a else if j = 1 then b else if j = 2 then c else if j = 3 then d else e

/-- The two rows of the test, each with its logical column:
`5 x0 + 8 x1 + 9 x2 − s0 = 0` and `5 x0 + 8.000001 x1 + 9 x2 − s1 = 0`. -/
def tM : Fin 2 → Fin 5 → Rat := fun i =>
  if i = 0 then v5 5 8 9 (-1) 0 else v5 5 (8000001 / 1000000) 9 0 (-1)

def tc : Fin 5 → Rat := v5 4 1 9 0 0

/-- `0 ≤ x ≤ 6`, `s0 = 45`, `s1 = 45.000002`. -/
def tlo : Fin 5 → Option Rat := fun j => some (v5 0 0 0 45 (45000002 / 1000000) j)
def thi : Fin 5 → Option Rat := fun j => some (v5 6 6 6 45 (45000002 / 1000000) j)

/-- The basic point of {x1, x2} with x0 at its lower bound, where the loop stopped. -/
def tp : Fin 5 → Rat := v5 0 2 (29 / 9) 45 (45000002 / 1000000)

/-- The optimum, with x0 = 5.8. -/
def tx : Fin 5 → Rat := v5 (29 / 5) 2 0 45 (45000002 / 1000000)

theorem tp_feasible : Feasible tM tlo thi tp := by
  refine ⟨fun i => ?_, fun j => ?_⟩
  · rcases fin2 i with rfl | rfl <;> unfold residual dot <;> rw [sumN_five] <;> simp [tM, tp, v5] <;> grind
  · rcases fin5 j with rfl | rfl | rfl | rfl | rfl <;> simp [tlo, thi, tp, v5] <;> grind

theorem tx_feasible : Feasible tM tlo thi tx := by
  refine ⟨fun i => ?_, fun j => ?_⟩
  · rcases fin2 i with rfl | rfl <;> unfold residual dot <;> rw [sumN_five] <;> simp [tM, tx, v5] <;> grind
  · rcases fin5 j with rfl | rfl | rfl | rfl | rfl <;> simp [tlo, thi, tx, v5] <;> grind

theorem tp_value : dot tc tp = 31 := by
  unfold dot; rw [sumN_five]; simp [tc, tp, v5]; grind

theorem tx_value : dot tc tx = 126 / 5 := by
  unfold dot; rw [sumN_five]; simp [tc, tx, v5]; grind

/-- **C3.** The claim "the objective of a point that satisfies the rows is a bound" is false,
also for a point within its bounds: 31 against 25.2. -/
theorem zero_residual_is_not_enough :
    ¬ (∀ (k n : Nat) (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (lo hi : Fin n → Option Rat)
        (p x : Fin n → Rat), Feasible M lo hi p → Feasible M lo hi x → dot c p ≤ dot c x) := by
  intro h
  have := h 2 5 tM tc tlo thi tp tx tp_feasible tx_feasible
  rw [tp_value, tx_value] at this
  grind

/-- The signs at that point: whatever multipliers price x2 at zero, as those of the basis
{x1, x2} do, x0 has the reduced cost −1, and it stands at its lower bound. The sign condition is
what fails. -/
theorem the_signs_there (y : Fin 2 → Rat) (h : rc tM tc y 2 = 0) :
    rc tM tc y 0 = -1 ∧ ¬ RightSigns tlo thi (rc tM tc y) tp := by
  have e : rc tM tc y 0 = -1 := by
    unfold rc at h ⊢
    rw [sumN_two] at h ⊢
    simp [tM, tc, v5] at h ⊢
    grind
  refine ⟨e, fun hs => ?_⟩
  have := (hs 0).2 (by rw [e]; grind)
  simp [thi, tp, v5] at this

/-! ## C4. The right signs are not enough -/

/-- Two numbers as a vector. -/
def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j = 0 then a else b

/-- One row `x − s = 0`, `s ≥ 1`, minimize x. -/
def uM : Fin 1 → Fin 2 → Rat := fun _ => v2 1 (-1)
def uc : Fin 2 → Rat := v2 1 0
def ulo : Fin 2 → Option Rat := fun j => if j = 0 then none else some 1
def uhi : Fin 2 → Option Rat := fun _ => none

/-- x basic with a wrong value, 5 where the row says 1; s at its lower bound 1. -/
def up : Fin 2 → Rat := v2 5 1
def ux : Fin 2 → Rat := v2 1 1

theorem ux_feasible : Feasible uM ulo uhi ux := by
  refine ⟨fun i => ?_, fun j => ?_⟩
  · rcases fin1 i with rfl; unfold residual dot; rw [sumN_two]; simp [uM, ux, v2]; grind
  · rcases fin2 j with rfl | rfl <;> simp [ulo, uhi, ux, v2]

theorem up_signs : RightSigns ulo uhi (rc uM uc (fun _ => 1)) up := by
  intro j
  rcases fin2 j with rfl | rfl
  · have : rc uM uc (fun _ => 1) 0 = 0 := by unfold rc; rw [sumN_one]; simp [uM, uc, v2]; grind
    rw [this]; exact ⟨fun h => by grind, fun h => by grind⟩
  · have : rc uM uc (fun _ => 1) 1 = 1 := by unfold rc; rw [sumN_one]; simp [uM, uc, v2]; grind
    rw [this]; exact ⟨fun _ => by simp [ulo, up, v2], fun h => by grind⟩

/-- **C4.** The claim "with reduced costs of the right signs the objective is a bound" is false
where a residual is left: 5 against 1. -/
theorem right_signs_are_not_enough :
    ¬ (∀ (k n : Nat) (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (lo hi : Fin n → Option Rat)
        (y : Fin k → Rat) (p x : Fin n → Rat),
        RightSigns lo hi (rc M c y) p → Feasible M lo hi x → dot c p ≤ dot c x) := by
  intro h
  have := h 1 2 uM uc ulo uhi (fun _ => 1) up ux up_signs ux_feasible
  have a : dot uc up = 5 := by unfold dot; rw [sumN_two]; simp [uc, up, v2]; grind
  have b : dot uc ux = 1 := by unfold dot; rw [sumN_two]; simp [uc, ux, v2]; grind
  rw [a, b] at this
  grind

/-! ## C5. What the tolerances leave -/

/-- **C5.** Reduced costs wrong by at most `ε`, any residuals, and a feasible `x` within `R_j` of
`p_j` in every column: the objective exceeds that of `x` by at most `Σ_i y_i·r_i + ε·Σ_j R_j`. -/
theorem bound_within_tolerances {k n : Nat} {M : Fin k → Fin n → Rat} {c : Fin n → Rat}
    {lo hi : Fin n → Option Rat} {y : Fin k → Rat} {p x R : Fin n → Rat} {ε : Rat} (hε : 0 ≤ ε)
    (hs : ∀ j, (ε < rc M c y j → lo j = some (p j)) ∧ (rc M c y j < -ε → hi j = some (p j)))
    (hR : ∀ j, p j - x j ≤ R j ∧ x j - p j ≤ R j) (hx : Feasible M lo hi x) :
    dot c p ≤ dot c x + sumN k (fun i => y i * residual M p i) + ε * sumN n R := by
  have g := objective_gap M c y p x
  have z : (fun i => y i * (residual M p i - residual M x i)) = (fun i => y i * residual M p i) := by
    funext i; rw [hx.1 i]; grind
  have w : sumN n (fun j => rc M c y j * (p j - x j)) ≤ sumN n (fun j => ε * R j) := by
    refine sumN_le n _ _ (fun j => ?_)
    have r1 := (hR j).1
    have r2 := (hR j).2
    have rp : 0 ≤ R j := by grind
    have eR : 0 ≤ ε * R j := Rat.mul_nonneg hε rp
    by_cases h1 : ε < rc M c y j
    · have hl := (hx.2 j).1 (p j) ((hs j).1 h1)
      have := Rat.mul_le_mul_of_nonneg_left (show p j - x j ≤ 0 by grind) (show 0 ≤ rc M c y j by grind)
      grind
    · by_cases h2 : rc M c y j < -ε
      · have hu := (hx.2 j).2 (p j) ((hs j).2 h2)
        have := Rat.mul_le_mul_of_nonneg_left (show 0 ≤ p j - x j by grind) (show 0 ≤ -(rc M c y j) by grind)
        grind
      · by_cases hd : 0 ≤ rc M c y j
        · have a := Rat.mul_le_mul_of_nonneg_left r1 hd
          have b := Rat.mul_le_mul_of_nonneg_right (show rc M c y j ≤ ε by grind) rp
          grind
        · have a := Rat.mul_le_mul_of_nonneg_left r2 (show 0 ≤ -(rc M c y j) by grind)
          have b := Rat.mul_le_mul_of_nonneg_right (show -(rc M c y j) ≤ ε by grind) rp
          grind
  rw [sumN_mul] at w
  rw [z] at g
  grind

end CutoffSigns

#print axioms CutoffSigns.objective_gap
#print axioms CutoffSigns.objective_is_a_bound
#print axioms CutoffSigns.cutoff_is_right
#print axioms CutoffSigns.zero_residual_is_not_enough
#print axioms CutoffSigns.the_signs_there
#print axioms CutoffSigns.right_signs_are_not_enough
#print axioms CutoffSigns.bound_within_tolerances
