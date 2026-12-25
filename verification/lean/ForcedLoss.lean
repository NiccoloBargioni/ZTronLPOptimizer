/-
  ForcedLoss.lean: what the slack that forcing rows gave up is worth to an answer (SPECIFICATION-v0.2.md §7.2, §13.17 item 101;
  `Presolve.lossOfForcedRows(at:duals:)`, `Presolve.isNearer(_:than:to:)`, `Simplex.withWhatForcingRowsGaveUp`). Repair of the
  finding `aSlackOfTheSizeOfRoundingIsNotGivenUpWhereAnotherRowMultipliesIt`.

  Rule P3 removes a row that leaves its columns no room, and gives up a slack of the size of the rounding of the row's terms.

  F1  `the_floor_of_an_answer`: let every column with a reduced cost be at the bound that its sign leans on, and let `x` be `s_i ≥ 0`
      away from the side that the multiplier y_i of row i leans on. Then no point of the problem is better than `x` by more than
      `Σ_i |y_i|·s_i`. (Weak duality, with the slack kept.) `upper_side` and `lower_side` are its hypothesis on the rows.
  F2  `the_floor_is_reached`: `a·x + y ≤ a·x0 + s`, x ≥ x0, and `v ≤ M·y`, `min −v`: the answer (x0, 0, 0) has 0, the multipliers
      (−M, 1) put the floor at −M·s, and (x0, s, M·s) is a point of the problem that has it.
  F3  `a_loss_can_be_none`: with `v ≤ w` and `w ≤ 0` beside these rows the same multipliers put the floor at −M·s, and no point has
      less than 0. So the floor says that the problem is to be asked again, and not that the answer is wrong.
  F4  `the_slack_column_has_it`: where the row is an equation with a slack column t the slack of the row is 0, and the reduced cost
      of t times its distance from its bound is what the multiplier makes of the row with t at that bound.
      `a_merged_row_has_it`: a row that is ρ times the one that rule P3 took, with the multiplier y/ρ, has the same.
  F5  `the_nearer_one_is_better`: of two answers that are not below the floor, one that is nearer to it by more than t is better by
      more than t. `a_farther_one_is_not_taken`: one that is as far below the floor as the first is above it is not nearer.
  REFUTED by F3: "an answer whose duals leave more than the tolerance open is not an optimum".

  Where the claims stop: exact arithmetic over Rat; nothing about doubles, and nothing about how well a slack of the size of
  rounding is computed; that the columns of a postsolved answer are at the bounds that their reduced costs lean on is a hypothesis,
  which the package measures within its tolerances and does not prove; nothing about where a second solve ends; not that the Swift code
  meets the hypotheses.
  Self-contained, core Lean only, no imports. Section 0 copied from LeftOutColumns.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean ForcedLoss.lean
-/

namespace ForcedLoss

/-! # 0. Copied from LeftOutColumns.lean -/

variable {m n : Nat}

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

theorem ite_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem ite_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬ c) :
    (if c then a else b) = b := by simp [h]

/-- `|q|`. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; exact ite_neg (by grind)

theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · exact ite_pos h1
  · rw [ite_neg h1]; grind

/-! # 1. The floor -/

/-- The reduced costs `c − Aᵀy`. -/
def reduced (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => c j - sumN m (fun i => A i j * y i)

/-- An objective, split between the columns and the rows by the multipliers. -/
theorem objective_split (A : Fin m → Fin n → Rat) (c : Fin n → Rat) (y : Fin m → Rat) (z : Fin n → Rat) :
    dot c z = sumN n (fun j => reduced A c y j * z j) + sumN m (fun i => y i * dot (A i) z) := by
  have h : sumN m (fun i => y i * dot (A i) z) = sumN n (fun j => sumN m (fun i => A i j * y i) * z j) :=
    sumN_exchange m n A y z
  rw [h, ← sumN_add n (fun j => reduced A c y j * z j) (fun j => sumN m (fun i => A i j * y i) * z j)]
  have e : (fun j => c j * z j) =
      (fun j => reduced A c y j * z j + sumN m (fun i => A i j * y i) * z j) := by
    funext j
    show c j * z j = (c j - sumN m (fun i => A i j * y i)) * z j + sumN m (fun i => A i j * y i) * z j
    grind
  show sumN n (fun j => c j * z j) = _
  rw [e]

/-- **F1, the floor of an answer.** `hcol`: every column of the answer `x` is at the bound that the sign of its reduced cost leans on,
so that no value it may have in the point `z` does better. `hrow`: row `i` of `x` is `s_i` away from the side that y_i leans on
(`upper_side`, `lower_side`). Then `z` is better than `x` by no more than `Σ_i |y_i|·s_i`. -/
theorem the_floor_of_an_answer {A : Fin m → Fin n → Rat} {c : Fin n → Rat} {y : Fin m → Rat} {x z : Fin n → Rat}
    {s : Fin m → Rat}
    (hcol : ∀ j, reduced A c y j * x j ≤ reduced A c y j * z j)
    (hrow : ∀ i, y i * dot (A i) x ≤ y i * dot (A i) z + qabs (y i) * s i) :
    dot c x - sumN m (fun i => qabs (y i) * s i) ≤ dot c z := by
  have h1 := sumN_le n (fun j => reduced A c y j * x j) (fun j => reduced A c y j * z j) hcol
  have h2 := sumN_le m (fun i => y i * dot (A i) x) (fun i => y i * dot (A i) z + qabs (y i) * s i) hrow
  rw [sumN_add m (fun i => y i * dot (A i) z) (fun i => qabs (y i) * s i)] at h2
  have e1 := objective_split A c y x
  have e2 := objective_split A c y z
  grind

/-- A multiplier that is not positive leans on the upper side `u`: `ax` is `s` below it and `az` holds it. -/
theorem upper_side {yi ax az u s : Rat} (hy : yi ≤ 0) (hs : ax + s = u) (hz : az ≤ u) :
    yi * ax ≤ yi * az + qabs yi * s := by
  rw [qabs_of_nonpos hy]
  have h := Rat.mul_nonneg (show 0 ≤ -yi by grind) (show 0 ≤ u - az by grind)
  have e : -yi * (u - az) = yi * az - (yi * ax + yi * s) := by rw [← hs]; grind
  grind

/-- A multiplier that is not negative leans on the lower side `l`: `ax` is `s` above it and `az` holds it. -/
theorem lower_side {yi ax az l s : Rat} (hy : 0 ≤ yi) (hs : ax - s = l) (hz : l ≤ az) :
    yi * ax ≤ yi * az + qabs yi * s := by
  rw [qabs_of_nonneg hy]
  have h := Rat.mul_nonneg hy (show 0 ≤ az - l by grind)
  have e : yi * (az - l) = yi * az - (yi * ax - yi * s) := by rw [← hs]; grind
  grind

/-! # 2. What the floor says and what it does not -/

/-- **F2, it can be lost.** The finding: the point `(x0, s, M·s)` holds `a·x + y ≤ a·x0 + s`, `v ≤ M·y` and the bounds, and its
objective `−v` is `M·s` below the 0 of the answer `(x0, 0, 0)`. The multipliers `−M` and 1 leave the reduced costs `a·M`, 0 and 0, so
that is the floor of F1. -/
theorem the_floor_is_reached (a x0 s M : Rat) (hs : 0 ≤ s) (hM : 0 ≤ M) :
    (∃ x y v : Rat, x0 ≤ x ∧ 0 ≤ y ∧ 0 ≤ v ∧ a * x + y ≤ a * x0 + s ∧ 0 ≤ M * y - v ∧ -v = 0 - qabs (-M) * s) ∧
      0 - (a * -M + 0 * 1) = a * M ∧ 0 - (1 * -M + M * 1) = 0 ∧ -1 - (0 * -M + -1 * 1) = 0 := by
  have e : qabs (-M) = M := by rw [qabs_of_nonpos (show -M ≤ 0 by grind)]; grind
  refine ⟨⟨x0, s, M * s, Rat.le_refl, hs, Rat.mul_nonneg hM hs, Rat.le_refl, ?_, ?_⟩, ?_, ?_, ?_⟩
  · grind
  · rw [e]; grind
  · grind
  · grind
  · grind

/-- **F3, it need not be lost.** With `v ≤ w` and `w ≤ 0` beside the rows of F2 no point has less than 0, the objective of the answer
`(x0, 0, 0, 0)`, and the same multipliers, with 0 for the two rows more, put the floor `M·s` below it. -/
theorem a_loss_can_be_none (a x0 s M : Rat) (hs : 0 < s) (hM : 0 < M) :
    (∀ x y v w : Rat, a * x + y ≤ a * x0 + s → 0 ≤ M * y - v → v ≤ w → w ≤ 0 → 0 ≤ -v) ∧ 0 - qabs (-M) * s < 0 := by
  refine ⟨fun x y v w _ _ h3 h4 => by grind, ?_⟩
  have e : qabs (-M) = M := by rw [qabs_of_nonpos (show -M ≤ 0 by grind)]; grind
  have h := Rat.mul_pos hM hs
  rw [e]
  grind

/-- **F4, the row that a slack column fills.** In `ax + k·t = b` the row has no slack. The reduced cost `−yi·k` of the slack column,
whose cost is 0 and which is in no other row, times its distance from its bound `l`, is what the multiplier makes of the row
with the column at that bound. -/
theorem the_slack_column_has_it {yi ax k t l b : Rat} (h : ax + k * t = b) :
    (0 - yi * k) * (t - l) = -yi * (b - ax - k * l) := by
  rw [← h]; grind

/-- A row that is `ρ` times another has `ρ` times its slack, and the multiplier moved onto it is the `ρ`-th part. -/
theorem a_merged_row_has_it {yi s ρ : Rat} (h : ρ ≠ 0) : yi / ρ * (ρ * s) = yi * s := by
  grind

/-! # 3. Which of two answers is taken -/

/-- **F5.** Two answers with the objectives `q` and `p`, neither below the floor `f`: the one that is nearer to it by more than `t` is
better by more than `t`. -/
theorem the_nearer_one_is_better {f p q t : Rat} (hq : f ≤ q) (hp : f ≤ p) (h : qabs (q - f) + t < qabs (p - f)) :
    q + t < p := by
  rw [qabs_of_nonneg (show 0 ≤ q - f by grind), qabs_of_nonneg (show 0 ≤ p - f by grind)] at h
  grind

/-- An answer that is as far below the floor as the first one is above it, or farther, is not nearer to it. -/
theorem a_farther_one_is_not_taken {f p q t : Rat} (hp : f ≤ p) (ht : 0 ≤ t) (h : p - f ≤ f - q) :
    ¬ qabs (q - f) + t < qabs (p - f) := by
  rw [qabs_of_nonpos (show q - f ≤ 0 by grind), qabs_of_nonneg (show 0 ≤ p - f by grind)]
  grind

end ForcedLoss

#print axioms ForcedLoss.the_floor_of_an_answer
#print axioms ForcedLoss.the_floor_is_reached
#print axioms ForcedLoss.a_loss_can_be_none
#print axioms ForcedLoss.the_slack_column_has_it
#print axioms ForcedLoss.a_merged_row_has_it
#print axioms ForcedLoss.the_nearer_one_is_better
#print axioms ForcedLoss.a_farther_one_is_not_taken
