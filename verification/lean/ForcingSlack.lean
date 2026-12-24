/-
  ForcingSlack.lean — what a forcing row with slack takes from the rest of the problem (repair of
  2026-12-24 of finding 1 of the closing review of group PRE-08; SPECIFICATION-v0.2.md §7.2, rule P3; the
  repair is §13.17 item 98).

  The setting.  A row `a·x ≤ u` is forcing where `a·b`, its least value over the box, attained with every
  column of the row at its bound `b_j`, is the bound u.  Rule P3 then removes the row and fixes its columns
  at b.  It does so too where the row has a slack, s = u − a·b > 0, that is rounding in the row and in
  each column (σ and ρ of §7.2).  The review found that another row can multiply what the columns lose:
  `x + y ≤ 1000 + 9e-11` beside `1e12·y − v ≥ 50` was called infeasible.  The first repair asked every
  other row and the objective whether what it loses is within a tolerance (`nothingElseTells`, `spares`).
  That is no longer the rule: since the third pass of the same day a slack is given up only where it is
  within what rounding leaves open of the row's own numbers, or where nothing else loses anything
  (`takesItsColumns`, `openDistance`, `nothingElseLoses` in PresolveRules+ForcingRows.swift;
  ForcingSlack2.lean; §13.17 item 101).  The theorems below are as they were.

  A lower side `g ≤ r·x` of another row is what the theorems speak of.  An upper side `r·x ≤ g` is the
  lower side `−g ≤ −r·x`, a forcing row at its lower side is the negated row at its upper side, and the
  objective c·x is an upper side that asks for no more than before (`the_other_way_round`).

  Map: theorem → what it backs.
  * S1 `a_column_is_within_its_range`: a point of the box that holds the row has column j within s/|a_j| of b_j.
    (BoundRulesAsBounds.lean has it for a problem, `slack_bounds_distance`.)
  * S2 `a_side_loses_at_most`: if no single column takes more than t from a side, s·|r_j| ≤ t·|a_j| for the
    columns whose way to b leads away from the side (r_j·a_j > 0) and that do not stand at b already, then
    all of them together take no more than t.  So the rule may take the largest of the columns' losses and
    not their sum, and leaves out a column whose bounds are one number.
    `the_other_way_round` is the same for an upper side and for the cost.
  * S3 `the_bound_is_attained`: column j moved alone by s/a_j uses up the slack and moves the row r by
    r_j·s/a_j.  So S2 cannot be sharpened: max_j |r_j|/|a_j| · s is what a side can lose.
  * S4 `the_fixed_point_holds_every_side`: where every side is spared, that is loses no more than t_k or holds
    within t_k with the columns at b, a point of the problem with the row's columns put at b misses no row
    by more than t_k.  (The first repair took tolerances for the t_k; the rule of the third pass takes
    t_k = 0, nothing else loses anything: `nothing_is_left_to_multiply` of ForcingSlack2.lean.)
  * S5 `the_slack_is_at_most`: the slack is at most E − d, with d the distance read and E what is not seen of it.
  * S6 `without_slack_no_point_is_lost`: a row that is met exactly, or missed, has every point it has at b.
  * S7 `the_end_moves_by_no_more_than_the_tolerance`: a row left with one column of coefficient a, which has lost
    no more than f·a, asks that column for no more than f beyond where it stood.
  * Refuted claims.
    R1 `within_rho_another_row_sees_it`: "within ρ of every column's range, nothing else can see it": the
       model of the finding.
    R2 `a_part_of_the_bound_is_not_enough`: "a loss within P1's tolerance, 1e-7 of the row's bound, is
       nothing to the row": `1e9·y + v ≥ 1e6` with v ≤ 999999.95.
    R3 `the_largest_coefficient_is_not_enough`: "a loss within the tolerance of the column with the largest
       coefficient is nothing to the row": `1e6·y + 1e3·w + 0.01·z ≥ 1000.000085` with w ≤ 1.
    R4 `a_chain_multiplies_it`: "what no row beside the columns can tell, nothing can": `w ≤ 1000·y`, `v ≤ 1e9·w`.
    R5 `the_ranges_of_the_columns_do_not_lower_the_most`: "the largest of |r_j|·min(s/|a_j|, u_j − l_j) covers
       them all": two columns of the range s/2 share the slack, and the two take twice what one takes.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles, that E covers what the sums and
  the substitutions rounded is the hypothesis of S5; nothing about what a chain of rows makes of the t_k (R4
  says that it can be anything); nothing about duals; not that the Swift code meets the hypotheses.

  Self-contained; core Lean only, no imports.  Section 0 copied from BoundRulesAsBounds.lean
  (`qabs_of_nonneg` apart).
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean ForcingSlack.lean
-/

namespace ForcingSlack

/-! # 0. Sums and sizes (copied from BoundRulesAsBounds.lean) -/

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

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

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

theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

theorem sumN_congr {n : Nat} {f g : Fin n → Rat} (h : ∀ j, f j = g j) : sumN n f = sumN n g := by
  have : f = g := funext h
  rw [this]

theorem sumN_neg (n : Nat) (f : Fin n → Rat) :
    sumN n (fun j => -(f j)) = -(sumN n f) := by
  have h := sumN_mul n (-1) f
  have e : (fun j => -(f j)) = (fun j => (-1) * f j) := by funext j; grind
  rw [e, h]; grind

/-- A sum with one nonzero term. -/
theorem sumN_single : ∀ (n : Nat) (j : Fin n) (q : Rat),
    sumN n (fun k => if k = j then q else 0) = q := by
  intro n
  induction n with
  | zero => intro j; exact j.elim0
  | succ n ih =>
    intro j q
    simp only [sumN]
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · have e : (fun i : Fin n => if i.castSucc = k.castSucc then q else (0 : Rat)) =
          (fun i => if i = k then q else 0) := by
        funext i; simp [Fin.castSucc_inj]
      have hne : ¬ (Fin.last n = k.castSucc) := by
        have := Fin.castSucc_lt_last k
        intro h; rw [h] at this; exact Fin.lt_irrefl _ this
      rw [e, ih k q]; simp [hne]; grind
    · have e : (fun i : Fin n => if i.castSucc = Fin.last n then q else (0 : Rat)) =
          (fun _ => 0) := by
        funext i
        have := Fin.castSucc_lt_last i
        have hne : ¬ (i.castSucc = Fin.last n) := by
          intro h; rw [h] at this; exact Fin.lt_irrefl _ this
        simp [hne]
      rw [e, sumN_zero]; simp; grind

variable {n : Nat}

theorem sumN_ge_term (n : Nat) (f : Fin n → Rat) (h : ∀ j, 0 ≤ f j) (k : Fin n) :
    f k ≤ sumN n f := by
  have h1 := sumN_le n (fun j => if j = k then f k else 0) f (fun j => by
    by_cases hj : j = k
    · subst hj; simp
    · simp [hj]; exact h j)
  rw [sumN_single] at h1
  exact h1

theorem dot_sub_terms (a x b : Fin n → Rat) :
    sumN n (fun j => a j * (x j - b j)) = dot a x - dot a b := by
  have e : (fun j => a j * (x j - b j)) = (fun j => a j * x j + -(a j * b j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_neg]
  unfold dot; grind

theorem dot_neg_left (a x : Fin n → Rat) : dot (fun j => -(a j)) x = -(dot a x) := by
  unfold dot
  have e : (fun j => -(a j) * x j) = (fun j => -(a j * x j)) := by funext j; grind
  rw [e, sumN_neg]

/-- If every term `a_j·(x_j − b_j)` is ≥ 0 and `a·x ≤ a·b`, then `x_j = b_j` wherever
    `a_j ≠ 0`. -/
theorem forced_of_terms (a x b : Fin n → Rat) (ht : ∀ j, 0 ≤ a j * (x j - b j))
    (hs : dot a x ≤ dot a b) : ∀ j, a j ≠ 0 → x j = b j := by
  intro j hj
  have h1 := sumN_ge_term n (fun j => a j * (x j - b j)) ht j
  rw [dot_sub_terms] at h1
  have h2 := ht j
  have h3 : a j * (x j - b j) = 0 := by grind
  rcases Rat.mul_eq_zero.mp h3 with h | h
  · exact absurd h hj
  · grind

theorem dot_congr_on_support (a x y : Fin n → Rat) (h : ∀ j, a j ≠ 0 → x j = y j) :
    dot a x = dot a y := by
  unfold dot
  apply sumN_congr
  intro j
  by_cases hj : a j = 0
  · rw [hj]; grind
  · rw [h j hj]

/-- The size of a number. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem le_qabs (q : Rat) : q ≤ qabs q := by
  unfold qabs; split <;> grind

theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by
  unfold qabs; split <;> split <;> grind

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; split <;> grind

theorem qabs_mul_of_nonneg (a t : Rat) (h : 0 ≤ a * t) : qabs a * qabs t = a * t := by
  unfold qabs
  split <;> split
  · grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ t by grind)
    grind
  · have := Rat.mul_nonneg (show 0 ≤ a by grind) (show 0 ≤ -t by grind)
    grind
  · rfl

/-! # 1. What a slack leaves the columns, and what they take from another row -/

/-- `b` has the columns of the row `a` on the bounds where the row is least over the box, and `x` is a
point of the box: no term of the row is less at `x` than at `b`. -/
def LeastAt (a b x : Fin n → Rat) : Prop := ∀ j, 0 ≤ a j * (x j - b j)

/-- **S1.** A point of the box that holds the row, whose slack at `b` is `s`, has each column within `s / |a_j|`
of its bound. -/
theorem a_column_is_within_its_range (a b x : Fin n → Rat) (s : Rat) (h : LeastAt a b x)
    (hr : dot a x ≤ dot a b + s) (j : Fin n) : qabs (a j) * qabs (x j - b j) ≤ s := by
  rw [qabs_mul_of_nonneg _ _ (h j)]
  have h1 := sumN_ge_term n (fun k => a k * (x k - b k)) h j
  rw [dot_sub_terms] at h1
  grind

/-- One term of S2, for a coefficient `a > 0`. -/
theorem term_le_of_pos {s t a r d : Rat} (hs : 0 ≤ s) (ht : 0 ≤ t) (ha : 0 < a) (hp : 0 ≤ a * d)
    (hone : 0 < r * a → s * qabs r ≤ t * qabs a) : s * (r * d) ≤ t * (a * d) := by
  have hd : 0 ≤ d := by
    by_cases h : 0 ≤ d
    · exact h
    · have h1 := Rat.mul_pos ha (show 0 < -d by grind)
      grind
  by_cases hr : 0 < r
  · have h1 := hone (Rat.mul_pos hr ha)
    rw [qabs_of_nonneg (Rat.le_of_lt hr), qabs_of_nonneg (Rat.le_of_lt ha)] at h1
    have h2 := Rat.mul_le_mul_of_nonneg_right h1 hd
    grind
  · have h1 := Rat.mul_nonneg hs (Rat.mul_nonneg (show 0 ≤ -r by grind) hd)
    have h2 := Rat.mul_nonneg ht hp
    grind

/-- One term of S2: what the column takes from the side, against its share of the row's slack. -/
theorem term_le {s t a r d : Rat} (hs : 0 ≤ s) (ht : 0 ≤ t) (hp : 0 ≤ a * d) (h0 : a = 0 → d = 0)
    (hone : 0 < r * a → s * qabs r ≤ t * qabs a) : s * (r * d) ≤ t * (a * d) := by
  by_cases h1 : 0 < a
  · exact term_le_of_pos hs ht h1 hp hone
  · by_cases h2 : a = 0
    · rw [h0 h2, h2]; grind
    · have ha : 0 < -a := by grind
      have hp' : 0 ≤ -a * -d := by grind
      have hone' : 0 < -r * -a → s * qabs (-r) ≤ t * qabs (-a) := by
        intro h
        rw [qabs_neg, qabs_neg]
        exact hone (by grind)
      have h3 := term_le_of_pos hs ht ha hp' hone'
      grind

/-- **S2.** The row `a` has the slack `s > 0` at `b`, and `x` is a point of the box that holds it and differs from `b` in the
columns of the row alone. If no single column takes more than `t` from the lower side of the row `r`, then all of
them together take no more. (`0 < r_j·a_j`: the way from `x_j` to `b_j` lowers `r·x`. The others take nothing, and neither
does a column that stands at `b_j`, as one whose two bounds are one number does.) -/
theorem a_side_loses_at_most (a b x r : Fin n → Rat) (s t : Rat) (hs : 0 < s) (ht : 0 ≤ t)
    (h : LeastAt a b x) (hr : dot a x ≤ dot a b + s) (hout : ∀ j, a j = 0 → x j = b j)
    (hone : ∀ j, 0 < r j * a j → x j ≠ b j → s * qabs (r j) ≤ t * qabs (a j)) :
    dot r x - t ≤ dot r b := by
  have hterm : ∀ j, s * (r j * (x j - b j)) ≤ t * (a j * (x j - b j)) := by
    intro j
    by_cases hx : x j = b j
    · have e : x j - b j = 0 := by grind
      rw [e]; grind
    · have h0 : a j = 0 → x j - b j = 0 := by
        intro e
        exact absurd (hout j e) hx
      exact term_le (Rat.le_of_lt hs) ht (h j) h0 (fun hp => hone j hp hx)
  have h1 : sumN n (fun j => s * (r j * (x j - b j))) ≤ sumN n (fun j => t * (a j * (x j - b j))) :=
    sumN_le n _ _ hterm
  have e1 : sumN n (fun j => s * (r j * (x j - b j))) = s * sumN n (fun j => r j * (x j - b j)) :=
    sumN_mul n s (fun j => r j * (x j - b j))
  have e2 : sumN n (fun j => t * (a j * (x j - b j))) = t * sumN n (fun j => a j * (x j - b j)) :=
    sumN_mul n t (fun j => a j * (x j - b j))
  rw [e1, e2, dot_sub_terms r x b, dot_sub_terms a x b] at h1
  have h2 := Rat.mul_le_mul_of_nonneg_left (show dot a x - dot a b ≤ s by grind) ht
  have h3 : s * (dot r x - dot r b) ≤ s * t := by grind
  have h4 := Rat.le_of_mul_le_mul_left h3 hs
  grind

/-- **S2, the other way round.** The same for an upper side and for the cost: `r·b` is no more than `t` above `r·x`. -/
theorem the_other_way_round (a b x r : Fin n → Rat) (s t : Rat) (hs : 0 < s) (ht : 0 ≤ t)
    (h : LeastAt a b x) (hr : dot a x ≤ dot a b + s) (hout : ∀ j, a j = 0 → x j = b j)
    (hone : ∀ j, r j * a j < 0 → x j ≠ b j → s * qabs (r j) ≤ t * qabs (a j)) : dot r b ≤ dot r x + t := by
  have hneg : ∀ j, 0 < -(r j) * a j → x j ≠ b j → s * qabs (-(r j)) ≤ t * qabs (a j) := by
    intro j hj hx
    rw [qabs_neg]
    exact hone j (by grind) hx
  have h1 := a_side_loses_at_most a b x (fun j => -(r j)) s t hs ht h hr hout hneg
  rw [dot_neg_left, dot_neg_left] at h1
  grind

/-- `b` with column `j` moved by `v`. -/
def moved (b : Fin n → Rat) (j : Fin n) (v : Rat) : Fin n → Rat := fun k => if k = j then b k + v else b k

theorem dot_moved (r b : Fin n → Rat) (j : Fin n) (v : Rat) :
    dot r (moved b j v) = dot r b + r j * v := by
  have e : (fun k => r k * moved b j v k) = (fun k => r k * b k + (if k = j then r j * v else 0)) := by
    funext k
    unfold moved
    by_cases hk : k = j
    · simp only [hk, ↓reduceIte]; grind
    · simp only [hk, ↓reduceIte]; grind
  unfold dot
  rw [e, sumN_add, sumN_single]

/-- **S3.** The bound of S2 is attained: column `j` moved alone by `v = s / a_j` uses up the row's slack, and the row `r`
moves by `r_j·s / a_j`. -/
theorem the_bound_is_attained (a b r : Fin n → Rat) (s v : Rat) (j : Fin n) (hv : a j * v = s) :
    dot a (moved b j v) = dot a b + s ∧ (dot r (moved b j v) - dot r b) * a j = r j * s := by
  have h1 := dot_moved a b j v
  have h2 := dot_moved r b j v
  constructor
  · rw [h1, hv]
  · rw [h2, ← hv]; grind

/-! # 2. The problem with the columns fixed -/

/-- `x` with the columns of the row `a` put at `b`. -/
def putAt (a b x : Fin n → Rat) : Fin n → Rat := fun j => if a j = 0 then x j else b j

theorem putAt_least (a b x : Fin n → Rat) (h : LeastAt a b x) : LeastAt a (putAt a b x) x := by
  intro j
  by_cases hj : a j = 0
  · rw [hj]; grind
  · have e : putAt a b x j = b j := by unfold putAt; simp only [hj, ↓reduceIte]
    rw [e]; exact h j

theorem dot_putAt (a b x : Fin n → Rat) : dot a (putAt a b x) = dot a b :=
  dot_congr_on_support a (putAt a b x) b (fun j hj => by unfold putAt; simp only [hj, ↓reduceIte])

/-- **S4.** `x` holds the rows `rl_k ≤ A_k·x` and the forcing row `a`, whose slack at `b` is `s`. Each side is spared: no column
takes more than `t_k` from it, or it holds within `t_k` with the columns at `b`. Then `x` with the columns of the row at
`b` misses no side by more than `t_k`. -/
theorem the_fixed_point_holds_every_side {m : Nat} (A : Fin m → Fin n → Rat) (rl t : Fin m → Rat)
    (a b x : Fin n → Rat) (s : Rat) (hs : 0 < s) (h : LeastAt a b x) (hr : dot a x ≤ dot a b + s)
    (ht : ∀ k, 0 ≤ t k) (hx : ∀ k, rl k ≤ dot (A k) x)
    (hspare : ∀ k, (∀ j, 0 < A k j * a j → x j ≠ b j → s * qabs (A k j) ≤ t k * qabs (a j)) ∨
      rl k - t k ≤ dot (A k) (putAt a b x)) :
    ∀ k, rl k - t k ≤ dot (A k) (putAt a b x) := by
  intro k
  rcases hspare k with h1 | h1
  · have hr' : dot a x ≤ dot a (putAt a b x) + s := by rw [dot_putAt]; exact hr
    have hout : ∀ j, a j = 0 → x j = putAt a b x j := by
      intro j hj
      unfold putAt; simp only [hj, ↓reduceIte]
    have h1' : ∀ j, 0 < A k j * a j → x j ≠ putAt a b x j → s * qabs (A k j) ≤ t k * qabs (a j) := by
      intro j hj hx
      have ha : a j ≠ 0 := by
        intro e
        rw [e] at hj
        grind
      have e : putAt a b x j = b j := by unfold putAt; simp only [ha, ↓reduceIte]
      rw [e] at hx
      exact h1 j hj hx
    have h2 := a_side_loses_at_most a (putAt a b x) x (A k) s (t k) hs (ht k) (putAt_least a b x h) hr' hout h1'
    have h3 := hx k
    grind
  · exact h1

/-- **S5.** The distance read, `d`, is within `e` of the true one, `d₀ = a·b − u`: the slack `−d₀` is at most `e − d`. -/
theorem the_slack_is_at_most {d d₀ e : Rat} (h : qabs (d - d₀) ≤ e) : -d₀ ≤ e - d := by
  have h1 := le_qabs (d - d₀)
  grind

/-- **S6.** Without slack, `u ≤ a·b`, each point of the box that holds the row has its columns at `b`: fixing them loses no
point, whatever the other rows are. -/
theorem without_slack_no_point_is_lost (a b x : Fin n → Rat) (u : Rat) (h : LeastAt a b x) (hu : u ≤ dot a b)
    (hr : dot a x ≤ u) : ∀ j, a j ≠ 0 → x j = b j :=
  forced_of_terms a x b h (by grind)

/-- **S7.** A row that is left with one column, of coefficient `a > 0`, held by `v` before it lost `l ≤ f·a`: `v + f` holds it. So
the end that the row gives the column is no more than `f` beyond `v`, and does not cross a bound that `v` holds by more. -/
theorem the_end_moves_by_no_more_than_the_tolerance {a v g l f : Rat} (hl : l ≤ f * a) (h : g - l ≤ a * v) :
    g ≤ a * (v + f) := by
  grind

/-! # 3. Refuted claims -/

/-- **R1, refuted: "within ρ of every column's range, nothing else can see it".** `x + y ≤ 1000 + s`, s = 9e-11, x ≥ 1000 and y ≥ 0:
the slack is within σ = 1e-12·1000 and ρ = 1e-10. `1e12·y − v ≥ 50`, v ≥ 0, holds at (1000, 5e-11, 0), and at no v with y = 0. -/
theorem within_rho_another_row_sees_it :
    let s : Rat := 9 / 10 ^ 11
    s ≤ 1 / 10 ^ 12 * 1000 ∧ s ≤ 1 / 10 ^ 10 * 1 ∧
      ((1000 : Rat) + 5 / 10 ^ 11 ≤ 1000 + s ∧ (50 : Rat) ≤ 10 ^ 12 * (5 / 10 ^ 11) - 0) ∧
      (∀ v : Rat, 0 ≤ v → ¬ (50 : Rat) ≤ 10 ^ 12 * 0 - v) := by
  refine ⟨by decide +kernel, by decide +kernel, ⟨by decide +kernel, by decide +kernel⟩, ?_⟩
  intro v hv h
  have h1 : (10 : Rat) ^ 12 * 0 = 0 := by decide +kernel
  rw [h1] at h
  grind

/-- **R2, refuted: "a loss within 1e-7 of the row's bound is nothing to the row".** `1e9·y + v ≥ 1e6` with v ≤ 999999.95 loses
0.09 ≤ 0.1. It holds at y = s, v = 999999.95; with y = 0 every v misses it by more than 0.04. -/
theorem a_part_of_the_bound_is_not_enough :
    let s : Rat := 9 / 10 ^ 11
    10 ^ 9 * s ≤ 1 / 10 ^ 7 * 10 ^ 6 ∧ (10 : Rat) ^ 6 ≤ 10 ^ 9 * s + (10 ^ 6 - 5 / 100) ∧
      (∀ v : Rat, v ≤ 10 ^ 6 - 5 / 100 → 10 ^ 9 * 0 + v + 4 / 100 < 10 ^ 6) := by
  refine ⟨by decide +kernel, by decide +kernel, ?_⟩
  intro v hv
  have h1 : (10 : Rat) ^ 9 * 0 = 0 := by decide +kernel
  have h2 : ((10 : Rat) ^ 6 - 5 / 100) + 4 / 100 < 10 ^ 6 := by decide +kernel
  rw [h1]
  grind

/-- **R3, refuted: "a loss within the tolerance of the column with the largest coefficient is nothing to the row".**
`1e6·y + 1e3·w + z/100 ≥ 1000.000085` with w ≤ 1 loses 9e-5, which w would make up for by 9e-8. It holds at y = s, w = 1,
z = 0. With y = 0, w stands at its bound and z has to come to 0.0085: no z up to 0.002 holds it. -/
theorem the_largest_coefficient_is_not_enough :
    let s : Rat := 9 / 10 ^ 11
    10 ^ 6 * s ≤ 1 / 10 ^ 7 * 1000 ∧ (1000 : Rat) + 85 / 10 ^ 6 ≤ 10 ^ 6 * s + 1000 * 1 + 1 / 100 * 0 ∧
      (∀ w z : Rat, w ≤ 1 → z ≤ 2 / 1000 → 10 ^ 6 * 0 + 1000 * w + 1 / 100 * z < 1000 + 85 / 10 ^ 6) := by
  refine ⟨by decide +kernel, by decide +kernel, ?_⟩
  intro w z hw hz
  have h1 : (10 : Rat) ^ 6 * 0 = 0 := by decide +kernel
  have h2 : (1000 : Rat) * 1 + 1 / 100 * (2 / 1000) < 1000 + 85 / 10 ^ 6 := by decide +kernel
  rw [h1]
  grind

/-- **R4, refuted: "what no row beside the columns can tell, nothing can".** `w ≤ 1000·y` loses 9e-8, less than its tolerance
of 1e-7, and `v ≤ 1e9·w` makes 90 of it: v = 90 can be had with the slack, and nothing above 0 without. -/
theorem a_chain_multiplies_it :
    let s : Rat := 9 / 10 ^ 11
    1000 * s ≤ 1 / 10 ^ 7 ∧
      (∃ y w v : Rat, 0 ≤ y ∧ y ≤ s ∧ w ≤ 1000 * y ∧ v ≤ 10 ^ 9 * w ∧ 90 ≤ v) ∧
      (∀ w v : Rat, w ≤ 1000 * 0 → v ≤ 10 ^ 9 * w → v ≤ 0) := by
  refine ⟨by decide +kernel,
    ⟨9 / 10 ^ 11, 9 / 10 ^ 8, 90, by decide +kernel, by decide +kernel, by decide +kernel, by decide +kernel,
      by decide +kernel⟩, ?_⟩
  intro w v hw hv
  have h1 : (1000 : Rat) * 0 = 0 := by decide +kernel
  have h2 : (10 : Rat) ^ 9 = 1000000000 := by decide +kernel
  rw [h1] at hw
  rw [h2] at hv
  grind

/-- **R5, refuted: "the largest of |r_j|·min(s/|a_j|, u_j − l_j) covers all the columns together".** `y + z ≤ s` with y and z in
[0, s/2]: either of them alone takes 45 from `1e12·y + 1e12·z ≥ 90`, and the two take 90. S2 reads s/|a_j| for each column that has
a range at all, which is 90 here. -/
theorem the_ranges_of_the_columns_do_not_lower_the_most :
    let s : Rat := 9 / 10 ^ 11
    let u : Rat := 45 / 10 ^ 12
    u + u ≤ s ∧ u < s / 1 ∧ 10 ^ 12 * u = 45 ∧ 10 ^ 12 * u + 10 ^ 12 * u = 90 ∧ 10 ^ 12 * (s / 1) = 90 := by
  decide +kernel

end ForcingSlack

#print axioms ForcingSlack.a_column_is_within_its_range
#print axioms ForcingSlack.a_side_loses_at_most
#print axioms ForcingSlack.the_other_way_round
#print axioms ForcingSlack.the_bound_is_attained
#print axioms ForcingSlack.the_fixed_point_holds_every_side
#print axioms ForcingSlack.the_slack_is_at_most
#print axioms ForcingSlack.without_slack_no_point_is_lost
#print axioms ForcingSlack.the_end_moves_by_no_more_than_the_tolerance
#print axioms ForcingSlack.within_rho_another_row_sees_it
#print axioms ForcingSlack.a_part_of_the_bound_is_not_enough
#print axioms ForcingSlack.the_largest_coefficient_is_not_enough
#print axioms ForcingSlack.a_chain_multiplies_it
#print axioms ForcingSlack.the_ranges_of_the_columns_do_not_lower_the_most
