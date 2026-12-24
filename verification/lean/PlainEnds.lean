/-
  PlainEnds.lean — the ends of continuous columns that the default presolve hands to the LP engine (repair of the
  finding `theDefaultSearchHasNoValueThatNoPointHas`; SPECIFICATION-v0.2.md §13.17 item 100).

  The setting.  A problem has rows `rl ≤ a·x ≤ ru` and a box, any side and any end of which may be absent; the objective
  is c·x.  Mode `.boundsOnly` of the presolve writes for a column the end that a row implies (rule M1) and frees a side
  that the box implies (rule P2).  Each end is written moved outward by the rounding, so that nothing read from it cuts
  off a point.  The engine used to get those outward ends, beside rows whose sides were freed because the box implied
  them, and put a column with a large cost on the outer end: 29398.06 for an optimum of 29504.64 (seed 34218), −5.0533
  for −5.0 (seed 12306).  The repair notes beside each outward end the end as the numbers give it (`notePlainEnd`), read
  from the other columns at THEIR noted ends (`nearEnd`, with `plainShift(row:)` for what those ends move the rest of
  the row by, and `placed` for the end of one column), and hands the noted ends to the engine once the passes are over;
  two that have passed each other become their midpoint (`handOnPlainEnds`).  All of them are in
  PresolveWorkspace.swift and PresolveRules+MILP.swift (Sources/ZTronLPCore/Model).

  Map: theorem → what it backs.
  * E1 `upper_side_gives_an_upper_end`, `upper_side_gives_a_lower_end`, `lower_side_gives_a_lower_end`,
       `lower_side_gives_an_upper_end`: the end (side − rest)/a_j, the rest of the row at its least or greatest over a box
       that holds the point, holds for the point.  `nearEnd` computes this number, each operation rounded.
    E2 `a_step_loses_no_point`, E3 `steps_lose_no_point`: so a box made of such ends, each read from the box before it,
       holds every point, after any number of steps in any order.  Exact ends need no outward move.
  * H1 `handing_on_changes_no_point`, H2 `handing_on_changes_no_optimum`: a box that holds every point and lies inside the
       problem's own, and any set of sides freed that each point of that box holds: the same points, the same optimal
       points for every objective.  H3 `steps_and_freed_sides_change_no_optimum`: E3 and H2 together.  (`handOnPlainEnds`
       leaves the freed sides freed.)  BoundRulesAsBounds.lean has the half about the freed sides
       (`relax_same_moptimal`, `redundant_survives_tightening`), not the one about ends that rows imply.
  * P1 `an_equation_pins_the_column`: an equation whose other columns have one value each gives its column one number, as
       the lower and as the upper end.  P2 `a_pinned_column_has_one_value`: with that number handed on, the column has it
       at every point the engine can find, whatever it costs and whatever sides are freed.
  * D1 `an_end_moved_out_costs_its_distance_times_the_cost`: the defect.  Ends v ± δ and the equation freed: a point worth
       |c|·δ less than every point of the problem, that misses the equation by no more than |a|·δ.
  * N1 `the_next_end_carries_it`: an end read from an end that is out by δ is out by (w/a)·δ, and exact for δ = 0: why
       `nearEnd` reads the other columns at `placed`.  `the_next_end_is_the_implied_one`: it is the end of E1.
  * C1 `computed_ends_cross_by_at_most`, C2 `a_wider_crossing_proves_no_point`: ends computed to within ε pass each other by
       no more than 2ε where there is a point.
    C3 `the_midpoint_is_near_every_point`: the midpoint is within ε − (l − u)/2 of the column's value at every point, so
       within ε; C5 `the_midpoint_bound_is_attained`.  C4 `the_midpoint_is_near_the_interval`: the same of [L, U].
  * B1 `a_box_as_computed_holds_every_point_within_its_rounding`: ends within ε_j of ends that hold: a point moved into the
       box moves by at most ε_j in column j and misses no side of row i by more than Σ_j |a_ij|·ε_j.  This is what the
       engine's tolerance has to cover.  B5 `the_miss_is_attained`.
    B2 `the_objective_moves_by_at_most`: Σ_j |c_j|·ε_j for the objective.
    B3 `a_box_that_holds_every_point_moves_none`: the outward ends had zero there.
    B4 `the_midpoint_may_be_handed_on`: a crossed column at its midpoint is again within ε, so B1 covers it.
  * Refuted claims.
    R1 `one_rounding_of_an_end_is_not_one_of_the_objective`: "an end one rounding outside costs one rounding of the
       objective": 3e14 · 3.55e-13 = 106.5, with the freed side missed by less than 1e-9 (seed 34218).
    R2 `an_end_read_from_the_bound_as_written_is_not_harmless`: "each end may be read from the bounds as written":
       3 · 5.9e-15 · 3e12 = 0.0531 (seed 12306).
    R3 `crossed_ends_do_not_prove_that_there_is_no_point`: "ends that cross prove that the problem has no point".
    R4 `a_crossed_box_holds_nothing`: "B1 needs no word on crossed ends": the reason for the midpoint.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles but what stands in the hypotheses: that a noted
  end is within ε of an end that holds is assumed in C1 to C5 and B1 to B4, and the code neither computes ε nor compares a
  crossing with 2ε; nothing about how ε grows along a chain of ends beyond N1; nothing about an LP engine or its
  tolerances (B1 says what they have to cover, not that they do); nothing about integer columns, which are not handed on
  this way; not that the Swift code meets the hypotheses.

  Self-contained; core Lean only, no imports.  Section 0 is copied from ForcingSlack.lean (sums) and CostLoss.lean (sizes),
  the two lemmas on quotients apart.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean PlainEnds.lean
-/

namespace PlainEnds

/-! # 0. Sums and sizes (copied from ForcingSlack.lean and CostLoss.lean) -/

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

theorem dot_sub_terms {n : Nat} (a x b : Fin n → Rat) :
    sumN n (fun j => a j * (x j - b j)) = dot a x - dot a b := by
  have e : (fun j => a j * (x j - b j)) = (fun j => a j * x j + -(a j * b j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_neg]
  unfold dot; grind

theorem abs_le_iff {u c : Rat} : u.abs ≤ c ↔ -c ≤ u ∧ u ≤ c := by
  unfold Rat.abs; split <;> grind

theorem abs_nonneg' (u : Rat) : 0 ≤ u.abs := by unfold Rat.abs; split <;> grind

theorem abs_of_nonneg' {u : Rat} (h : 0 ≤ u) : u.abs = u := by unfold Rat.abs; split <;> grind

theorem abs_of_nonpos' {u : Rat} (h : u ≤ 0) : u.abs = -u := by unfold Rat.abs; split <;> grind

theorem abs_mul' (u v : Rat) : (u * v).abs = u.abs * v.abs := by
  rcases Rat.le_total (a := 0) (b := u) with hu | hu <;>
    rcases Rat.le_total (a := 0) (b := v) with hv | hv
  · rw [abs_of_nonneg' hu, abs_of_nonneg' hv, abs_of_nonneg' (Rat.mul_nonneg hu hv)]
  · have := Rat.mul_nonneg hu (show 0 ≤ -v by grind)
    rw [abs_of_nonneg' hu, abs_of_nonpos' hv, abs_of_nonpos' (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) hv
    rw [abs_of_nonpos' hu, abs_of_nonneg' hv, abs_of_nonpos' (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -u by grind) (show 0 ≤ -v by grind)
    rw [abs_of_nonpos' hu, abs_of_nonpos' hv, abs_of_nonneg' (by grind)]; grind

theorem le_div_of_pos {a x y : Rat} (ha : 0 < a) (h : a * x ≤ y) : x ≤ y / a := by
  have e : a * (y / a) = y := by grind
  exact Rat.le_of_mul_le_mul_left (show a * x ≤ a * (y / a) by grind) ha

theorem div_le_of_pos {a x y : Rat} (ha : 0 < a) (h : y ≤ a * x) : y / a ≤ x := by
  have e : a * (y / a) = y := by grind
  exact Rat.le_of_mul_le_mul_left (show a * (y / a) ≤ a * x by grind) ha

/-! # The setting -/

/-- One end per side and column; `none`: no end. -/
structure Box (n : Nat) where
  lo : Fin n → Option Rat
  hi : Fin n → Option Rat

/-- Rows `rl ≤ A·x ≤ ru`, `none` for a side that is absent or freed, and a box. -/
structure Prob (m n : Nat) where
  A : Fin m → Fin n → Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat
  box : Box n

variable {m n : Nat}

def InBox (B : Box n) (x : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, B.lo j = some l → l ≤ x j) ∧ (∀ u, B.hi j = some u → x j ≤ u)

/-- A point of the problem: in the box, and every side holds. -/
def IsPoint (P : Prob m n) (x : Fin n → Rat) : Prop :=
  InBox P.box x ∧ ∀ i, (∀ r, P.rl i = some r → r ≤ dot (P.A i) x) ∧ (∀ u, P.ru i = some u → dot (P.A i) x ≤ u)

/-- A point that no other is cheaper than. -/
def IsOptimal (P : Prob m n) (c x : Fin n → Rat) : Prop :=
  IsPoint P x ∧ ∀ y, IsPoint P y → dot c x ≤ dot c y

/-- The box `B` holds every point of the problem. -/
def HoldsAll (P : Prob m n) (B : Box n) : Prop := ∀ x, IsPoint P x → InBox B x

/-- The row `a` at `x` without its column `j`. -/
def rest (a : Fin n → Rat) (j : Fin n) (x : Fin n → Rat) : Rat :=
  sumN n (fun k => if k = j then 0 else a k * x k)

theorem dot_split (a x : Fin n → Rat) (j : Fin n) : dot a x = a j * x j + rest a j x := by
  have e : (fun k => a k * x k) =
      (fun k => (if k = j then a j * x j else 0) + (if k = j then 0 else a k * x k)) := by
    funext k
    by_cases hk : k = j
    · simp only [hk, ↓reduceIte]; grind
    · simp only [hk, ↓reduceIte]; grind
  unfold dot rest
  rw [e, sumN_add, sumN_single]

/-- The end that a side `s` gives a column of coefficient `a`, with `L` for the rest of the row. -/
def impliedEnd (s L a : Rat) : Rat := (s - L) / a

/-- `b` has the other columns of the row `a` at the finite ends of `B` where the rest of the row is least. -/
def LeastRest (a : Fin n → Rat) (B : Box n) (j : Fin n) (b : Fin n → Rat) : Prop :=
  ∀ k, k ≠ j → (0 < a k → B.lo k = some (b k)) ∧ (a k < 0 → B.hi k = some (b k))

/-- The same where the rest of the row is greatest. -/
def GreatestRest (a : Fin n → Rat) (B : Box n) (j : Fin n) (b : Fin n → Rat) : Prop :=
  ∀ k, k ≠ j → (0 < a k → B.hi k = some (b k)) ∧ (a k < 0 → B.lo k = some (b k))

/-! # 1. Ends that rows imply -/

theorem rest_least (a : Fin n → Rat) (B : Box n) (j : Fin n) (b x : Fin n → Rat) (h : LeastRest a B j b)
    (hx : InBox B x) : rest a j b ≤ rest a j x := by
  apply sumN_le
  intro k
  by_cases hk : k = j
  · simp only [hk, ↓reduceIte]; exact Rat.le_refl
  · simp only [hk, ↓reduceIte]
    by_cases h1 : 0 < a k
    · have h2 := (hx k).1 _ ((h k hk).1 h1)
      exact Rat.mul_le_mul_of_nonneg_left h2 (Rat.le_of_lt h1)
    · by_cases h3 : a k = 0
      · rw [h3]; grind
      · have h4 : a k < 0 := by grind
        have h2 := (hx k).2 _ ((h k hk).2 h4)
        have h5 := Rat.mul_le_mul_of_nonneg_left h2 (show 0 ≤ -a k by grind)
        grind

theorem rest_greatest (a : Fin n → Rat) (B : Box n) (j : Fin n) (b x : Fin n → Rat) (h : GreatestRest a B j b)
    (hx : InBox B x) : rest a j x ≤ rest a j b := by
  apply sumN_le
  intro k
  by_cases hk : k = j
  · simp only [hk, ↓reduceIte]; exact Rat.le_refl
  · simp only [hk, ↓reduceIte]
    by_cases h1 : 0 < a k
    · have h2 := (hx k).2 _ ((h k hk).1 h1)
      exact Rat.mul_le_mul_of_nonneg_left h2 (Rat.le_of_lt h1)
    · by_cases h3 : a k = 0
      · rw [h3]; grind
      · have h4 : a k < 0 := by grind
        have h2 := (hx k).1 _ ((h k hk).2 h4)
        have h5 := Rat.mul_le_mul_of_nonneg_left h2 (show 0 ≤ -a k by grind)
        grind

/-- **E1, upper side, a_j > 0:** an upper end. -/
theorem upper_side_gives_an_upper_end (a : Fin n → Rat) (B : Box n) (j : Fin n) (b x : Fin n → Rat) (u : Rat)
    (hb : LeastRest a B j b) (hx : InBox B x) (hr : dot a x ≤ u) (ha : 0 < a j) :
    x j ≤ impliedEnd u (rest a j b) (a j) := by
  have h1 := rest_least a B j b x hb hx
  have h2 := dot_split a x j
  exact le_div_of_pos ha (by grind)

/-- **E1, upper side, a_j < 0:** a lower end. -/
theorem upper_side_gives_a_lower_end (a : Fin n → Rat) (B : Box n) (j : Fin n) (b x : Fin n → Rat) (u : Rat)
    (hb : LeastRest a B j b) (hx : InBox B x) (hr : dot a x ≤ u) (ha : a j < 0) :
    impliedEnd u (rest a j b) (a j) ≤ x j := by
  have h1 := rest_least a B j b x hb hx
  have h2 := dot_split a x j
  have h3 := div_le_of_pos (a := -(a j)) (x := x j) (y := -(u - rest a j b)) (by grind) (by grind)
  have e : impliedEnd u (rest a j b) (a j) = -(u - rest a j b) / -(a j) := by unfold impliedEnd; grind
  rw [e]; exact h3

/-- **E1, lower side, a_j > 0:** a lower end. -/
theorem lower_side_gives_a_lower_end (a : Fin n → Rat) (B : Box n) (j : Fin n) (b x : Fin n → Rat) (r : Rat)
    (hb : GreatestRest a B j b) (hx : InBox B x) (hr : r ≤ dot a x) (ha : 0 < a j) :
    impliedEnd r (rest a j b) (a j) ≤ x j := by
  have h1 := rest_greatest a B j b x hb hx
  have h2 := dot_split a x j
  exact div_le_of_pos ha (by grind)

/-- **E1, lower side, a_j < 0:** an upper end. -/
theorem lower_side_gives_an_upper_end (a : Fin n → Rat) (B : Box n) (j : Fin n) (b x : Fin n → Rat) (r : Rat)
    (hb : GreatestRest a B j b) (hx : InBox B x) (hr : r ≤ dot a x) (ha : a j < 0) :
    x j ≤ impliedEnd r (rest a j b) (a j) := by
  have h1 := rest_greatest a B j b x hb hx
  have h2 := dot_split a x j
  have h3 := le_div_of_pos (a := -(a j)) (x := x j) (y := -(r - rest a j b)) (by grind) (by grind)
  have e : impliedEnd r (rest a j b) (a j) = -(r - rest a j b) / -(a j) := by unfold impliedEnd; grind
  rw [e]; exact h3

def setHi (B : Box n) (j : Fin n) (e : Rat) : Box n :=
  { lo := B.lo, hi := fun k => if k = j then some e else B.hi k }

def setLo (B : Box n) (j : Fin n) (e : Rat) : Box n :=
  { lo := fun k => if k = j then some e else B.lo k, hi := B.hi }

/-- One step of the presolve in exact arithmetic: a side of a row gives a column an end, read from the box `B`, which
takes the place of one that is no tighter. -/
inductive Step (P : Prob m n) (B : Box n) : Box n → Prop
  | upperPos (i : Fin m) (j : Fin n) (b : Fin n → Rat) (u : Rat) : P.ru i = some u → LeastRest (P.A i) B j b →
      0 < P.A i j → (∀ h, B.hi j = some h → impliedEnd u (rest (P.A i) j b) (P.A i j) ≤ h) →
      Step P B (setHi B j (impliedEnd u (rest (P.A i) j b) (P.A i j)))
  | upperNeg (i : Fin m) (j : Fin n) (b : Fin n → Rat) (u : Rat) : P.ru i = some u → LeastRest (P.A i) B j b →
      P.A i j < 0 → (∀ l, B.lo j = some l → l ≤ impliedEnd u (rest (P.A i) j b) (P.A i j)) →
      Step P B (setLo B j (impliedEnd u (rest (P.A i) j b) (P.A i j)))
  | lowerPos (i : Fin m) (j : Fin n) (b : Fin n → Rat) (r : Rat) : P.rl i = some r → GreatestRest (P.A i) B j b →
      0 < P.A i j → (∀ l, B.lo j = some l → l ≤ impliedEnd r (rest (P.A i) j b) (P.A i j)) →
      Step P B (setLo B j (impliedEnd r (rest (P.A i) j b) (P.A i j)))
  | lowerNeg (i : Fin m) (j : Fin n) (b : Fin n → Rat) (r : Rat) : P.rl i = some r → GreatestRest (P.A i) B j b →
      P.A i j < 0 → (∀ h, B.hi j = some h → impliedEnd r (rest (P.A i) j b) (P.A i j) ≤ h) →
      Step P B (setHi B j (impliedEnd r (rest (P.A i) j b) (P.A i j)))

/-- The boxes that any number of steps, in any order, lead to from the problem's own box. -/
inductive Steps (P : Prob m n) : Box n → Prop
  | start : Steps P P.box
  | step {B B' : Box n} : Steps P B → Step P B B' → Steps P B'

theorem inBox_setHi {B : Box n} {j : Fin n} {e : Rat} {x : Fin n → Rat} (hx : InBox B x) (h : x j ≤ e) :
    InBox (setHi B j e) x := by
  intro k
  refine ⟨(hx k).1, ?_⟩
  intro u hu
  by_cases hk : k = j
  · simp only [setHi, hk, ↓reduceIte, Option.some.injEq] at hu
    rw [hk, ← hu]; exact h
  · simp only [setHi, hk, ↓reduceIte] at hu
    exact (hx k).2 u hu

theorem inBox_setLo {B : Box n} {j : Fin n} {e : Rat} {x : Fin n → Rat} (hx : InBox B x) (h : e ≤ x j) :
    InBox (setLo B j e) x := by
  intro k
  refine ⟨?_, (hx k).2⟩
  intro l hl
  by_cases hk : k = j
  · simp only [setLo, hk, ↓reduceIte, Option.some.injEq] at hl
    rw [hk, ← hl]; exact h
  · simp only [setLo, hk, ↓reduceIte] at hl
    exact (hx k).1 l hl

theorem setHi_inside {B : Box n} {j : Fin n} {e : Rat} (he : ∀ h, B.hi j = some h → e ≤ h) {x : Fin n → Rat}
    (hx : InBox (setHi B j e) x) : InBox B x := by
  intro k
  refine ⟨(hx k).1, ?_⟩
  intro u hu
  by_cases hk : k = j
  · have h1 := (hx j).2 e (by simp only [setHi, ↓reduceIte])
    rw [hk] at hu ⊢
    have h2 := he u hu
    grind
  · exact (hx k).2 u (by simp only [setHi, hk, ↓reduceIte]; exact hu)

theorem setLo_inside {B : Box n} {j : Fin n} {e : Rat} (he : ∀ l, B.lo j = some l → l ≤ e) {x : Fin n → Rat}
    (hx : InBox (setLo B j e) x) : InBox B x := by
  intro k
  refine ⟨?_, (hx k).2⟩
  intro l hl
  by_cases hk : k = j
  · have h1 := (hx j).1 e (by simp only [setLo, ↓reduceIte])
    rw [hk] at hl ⊢
    have h2 := he l hl
    grind
  · exact (hx k).1 l (by simp only [setLo, hk, ↓reduceIte]; exact hl)

/-- **E2.** A box that one step makes of a box that holds every point holds every point. -/
theorem a_step_loses_no_point (P : Prob m n) (B B' : Box n) (h : HoldsAll P B) (hs : Step P B B') :
    HoldsAll P B' := by
  intro x hx
  have hB := h x hx
  cases hs with
  | upperPos i j b u hu hb ha _ =>
    exact inBox_setHi hB (upper_side_gives_an_upper_end _ B j b x u hb hB ((hx.2 i).2 u hu) ha)
  | upperNeg i j b u hu hb ha _ =>
    exact inBox_setLo hB (upper_side_gives_a_lower_end _ B j b x u hb hB ((hx.2 i).2 u hu) ha)
  | lowerPos i j b r hr hb ha _ =>
    exact inBox_setLo hB (lower_side_gives_a_lower_end _ B j b x r hb hB ((hx.2 i).1 r hr) ha)
  | lowerNeg i j b r hr hb ha _ =>
    exact inBox_setHi hB (lower_side_gives_an_upper_end _ B j b x r hb hB ((hx.2 i).1 r hr) ha)

theorem a_step_goes_inward (P : Prob m n) (B B' : Box n) (hs : Step P B B') (x : Fin n → Rat) (hx : InBox B' x) :
    InBox B x := by
  cases hs with
  | upperPos _ _ _ _ _ _ _ he => exact setHi_inside he hx
  | upperNeg _ _ _ _ _ _ _ he => exact setLo_inside he hx
  | lowerPos _ _ _ _ _ _ _ he => exact setLo_inside he hx
  | lowerNeg _ _ _ _ _ _ _ he => exact setHi_inside he hx

/-- **E3.** After any number of steps the box holds every point of the problem, and lies inside the problem's own box. -/
theorem steps_lose_no_point (P : Prob m n) (B : Box n) (hs : Steps P B) :
    HoldsAll P B ∧ ∀ x, InBox B x → InBox P.box x := by
  induction hs with
  | start => exact ⟨fun _ hx => hx.1, fun _ hx => hx⟩
  | step _ h ih => exact ⟨a_step_loses_no_point P _ _ ih.1 h, fun x hx => ih.2 x (a_step_goes_inward P _ _ h x hx)⟩

/-! # 2. The implied ends handed on, the implied sides freed -/

/-- `Q` is `P` with the box `B`, and each side of `P` stands in `Q` or is freed, every point of `B` holding it. -/
def HandedOn (P Q : Prob m n) (B : Box n) : Prop :=
  Q.A = P.A ∧ Q.box = B ∧
    (∀ i, Q.rl i = P.rl i ∨ (Q.rl i = none ∧ ∀ r, P.rl i = some r → ∀ x, InBox B x → r ≤ dot (P.A i) x)) ∧
    (∀ i, Q.ru i = P.ru i ∨ (Q.ru i = none ∧ ∀ u, P.ru i = some u → ∀ x, InBox B x → dot (P.A i) x ≤ u))

/-- **H1.** The problem that is handed on has exactly the points of the problem. -/
theorem handing_on_changes_no_point (P Q : Prob m n) (B : Box n) (hall : HoldsAll P B)
    (hin : ∀ x, InBox B x → InBox P.box x) (h : HandedOn P Q B) (x : Fin n → Rat) : IsPoint Q x ↔ IsPoint P x := by
  obtain ⟨hA, hB, hl, hu⟩ := h
  constructor
  · intro hx
    have hxB : InBox B x := by rw [← hB]; exact hx.1
    refine ⟨hin x hxB, fun i => ⟨fun r hr => ?_, fun u hu' => ?_⟩⟩
    · rcases hl i with e | ⟨_, hf⟩
      · have := (hx.2 i).1 r (by rw [e]; exact hr)
        rw [hA] at this; exact this
      · exact hf r hr x hxB
    · rcases hu i with e | ⟨_, hf⟩
      · have := (hx.2 i).2 u (by rw [e]; exact hu')
        rw [hA] at this; exact this
      · exact hf u hu' x hxB
  · intro hx
    refine ⟨by rw [hB]; exact hall x hx, fun i => ⟨fun r hr => ?_, fun u hu' => ?_⟩⟩
    · rw [hA]
      rcases hl i with e | ⟨e, _⟩
      · exact (hx.2 i).1 r (by rw [← e]; exact hr)
      · rw [e] at hr; exact absurd hr (by simp)
    · rw [hA]
      rcases hu i with e | ⟨e, _⟩
      · exact (hx.2 i).2 u (by rw [← e]; exact hu')
      · rw [e] at hu'; exact absurd hu' (by simp)

/-- **H2.** So it has the same optimal points, for every objective. -/
theorem handing_on_changes_no_optimum (P Q : Prob m n) (B : Box n) (hall : HoldsAll P B)
    (hin : ∀ x, InBox B x → InBox P.box x) (h : HandedOn P Q B) (c x : Fin n → Rat) :
    IsOptimal Q c x ↔ IsOptimal P c x := by
  have e := handing_on_changes_no_point P Q B hall hin h
  exact ⟨fun hx => ⟨(e x).1 hx.1, fun y hy => hx.2 y ((e y).2 hy)⟩,
    fun hx => ⟨(e x).2 hx.1, fun y hy => hx.2 y ((e y).1 hy)⟩⟩

/-- **H3.** The two together: any number of steps, then the sides that the last box implies freed. -/
theorem steps_and_freed_sides_change_no_optimum (P Q : Prob m n) (B : Box n) (hs : Steps P B)
    (h : HandedOn P Q B) (c x : Fin n → Rat) : IsOptimal Q c x ↔ IsOptimal P c x :=
  handing_on_changes_no_optimum P Q B (steps_lose_no_point P B hs).1 (steps_lose_no_point P B hs).2 h c x

/-! # 3. A column that an equation pins -/

/-- The other columns of the row `a` have one value each in `B`. -/
def OthersFixed (a : Fin n → Rat) (B : Box n) (j : Fin n) (w : Fin n → Rat) : Prop :=
  ∀ k, k ≠ j → a k ≠ 0 → B.lo k = some (w k) ∧ B.hi k = some (w k)

/-- **P1.** The rest of the row is least and greatest at the same values, so an equation `a·x = b` gives column `j` one number,
`impliedEnd b (rest a j w) a_j`, as its lower and as its upper end; and every point of the box that holds the row has it. -/
theorem an_equation_pins_the_column (a : Fin n → Rat) (B : Box n) (j : Fin n) (w : Fin n → Rat) (b : Rat)
    (h : OthersFixed a B j w) (ha : a j ≠ 0) :
    LeastRest a B j w ∧ GreatestRest a B j w ∧
      ∀ x, InBox B x → dot a x = b → x j = impliedEnd b (rest a j w) (a j) := by
  have h1 : LeastRest a B j w := fun k hk =>
    ⟨fun hp => (h k hk (by grind)).1, fun hp => (h k hk (by grind)).2⟩
  have h2 : GreatestRest a B j w := fun k hk =>
    ⟨fun hp => (h k hk (by grind)).2, fun hp => (h k hk (by grind)).1⟩
  refine ⟨h1, h2, fun x hx hr => ?_⟩
  have h3 := rest_least a B j w x h1 hx
  have h4 := rest_greatest a B j w x h2 hx
  have h5 := dot_split a x j
  unfold impliedEnd
  grind

/-- **P2.** With that one number handed on as both ends, every point of what the engine gets has the column at it, whatever
sides were freed, and the column's term of the objective is `c·v` for every cost. -/
theorem a_pinned_column_has_one_value (Q : Prob m n) (j : Fin n) (v : Rat) (hl : Q.box.lo j = some v)
    (hu : Q.box.hi j = some v) (x : Fin n → Rat) (hx : IsPoint Q x) : x j = v ∧ ∀ c : Rat, c * x j = c * v := by
  have h1 := (hx.1 j).1 v hl
  have h2 := (hx.1 j).2 v hu
  have h3 : x j = v := by grind
  exact ⟨h3, fun c => by rw [h3]⟩

/-! # 4. What an end that is moved out costs -/

theorem dot_one (a x : Fin 1 → Rat) : dot a x = a 0 * x 0 := by
  show (0 : Rat) + a 0 * x 0 = a 0 * x 0
  grind

theorem dot_two (a x : Fin 2 → Rat) : dot a x = a 0 * x 0 + a 1 * x 1 := by
  show (0 : Rat) + a 0 * x 0 + a 1 * x 1 = a 0 * x 0 + a 1 * x 1
  grind

/-- One column without ends of its own, and the equation `a·y = b`. -/
def pinned (a b : Rat) : Prob 1 1 where
  A := fun _ _ => a
  rl := fun _ => some b
  ru := fun _ => some b
  box := { lo := fun _ => none, hi := fun _ => none }

/-- What the engine gets: the column in `[l, h]`, both sides of the equation freed. -/
def freed (a l h : Rat) : Prob 1 1 where
  A := fun _ _ => a
  rl := fun _ => none
  ru := fun _ => none
  box := { lo := fun _ => some l, hi := fun _ => some h }

theorem pinned_value {a b : Rat} (ha : a ≠ 0) (x : Fin 1 → Rat) (hx : IsPoint (pinned a b) x) : x 0 = b / a := by
  have h1 := (hx.2 0).1 b rfl
  have h2 := (hx.2 0).2 b rfl
  rw [dot_one] at h1 h2
  simp only [pinned] at h1 h2
  grind

theorem freed_point {a l h y : Rat} (h1 : l ≤ y) (h2 : y ≤ h) : IsPoint (freed a l h) (fun _ => y) := by
  refine ⟨fun j => ⟨fun l' e => ?_, fun u' e => ?_⟩, fun i => ⟨fun r e => ?_, fun u e => ?_⟩⟩
  · simp only [freed, Option.some.injEq] at e; rw [← e]; exact h1
  · simp only [freed, Option.some.injEq] at e; rw [← e]; exact h2
  · simp only [freed] at e; exact absurd e (by simp)
  · simp only [freed] at e; exact absurd e (by simp)

/-- **D1.** The equation `a·y = b` pins y at v = b/a. With the ends v ± δ handed on and the equation freed, the engine has a point
that is worth |c|·δ less than every point of the problem, and that misses the equation by no more than |a|·δ. -/
theorem an_end_moved_out_costs_its_distance_times_the_cost (a b c d : Rat) (ha : a ≠ 0) (hd : 0 ≤ d) :
    ∃ y : Fin 1 → Rat, IsPoint (freed a (b / a - d) (b / a + d)) y ∧
      (∀ x, IsPoint (pinned a b) x → dot (fun _ => c) y = dot (fun _ => c) x - c.abs * d) ∧
      (dot (fun _ => a) y - b).abs ≤ a.abs * d := by
  have e : a * (b / a) = b := by grind
  have hm : (a * d).abs = a.abs * d := by rw [abs_mul', abs_of_nonneg' hd]
  have hm' : (a * -d).abs = a.abs * d := by
    rw [abs_mul', abs_of_nonpos' (show -d ≤ 0 by grind)]; grind
  rcases Rat.le_total (a := 0) (b := c) with hc | hc
  · refine ⟨fun _ => b / a - d, freed_point (by grind) (by grind), fun x hx => ?_, ?_⟩
    · rw [dot_one, dot_one, pinned_value ha x hx, abs_of_nonneg' hc]; grind
    · rw [dot_one, show a * (b / a - d) - b = a * -d by grind, hm']; exact Rat.le_refl
  · refine ⟨fun _ => b / a + d, freed_point (by grind) (by grind), fun x hx => ?_, ?_⟩
    · rw [dot_one, dot_one, pinned_value ha x hx, abs_of_nonpos' hc]; grind
    · rw [dot_one, show a * (b / a + d) - b = a * d by grind, hm]; exact Rat.le_refl

/-- **R1, refuted: "an end one rounding outside costs one rounding of the objective".** Seed 34218: the ends of y are
v ± 3.55e-13 and y costs 3e14. For every v the engine has a point 106.5 below every point of the problem, which misses
the freed equation by less than 1e-9; one rounding of the objective, 2^-52 of 29504.64, is less than 1e-11. -/
theorem one_rounding_of_an_end_is_not_one_of_the_objective (v : Rat) :
    let d : Rat := 355 / 10 ^ 15
    (∃ y : Fin 1 → Rat, IsPoint (freed 1 (v - d) (v + d)) y ∧
      (∀ x, IsPoint (pinned 1 v) x → dot (fun _ => 3 * 10 ^ 14) y = dot (fun _ => 3 * 10 ^ 14) x - 1065 / 10) ∧
      (dot (fun _ => 1) y - v).abs ≤ 1 / 10 ^ 9) ∧
    (2950464 : Rat) / 100 / 2 ^ 52 < 1 / 10 ^ 11 := by
  refine ⟨?_, by decide +kernel⟩
  obtain ⟨y, h1, h2, h3⟩ := an_end_moved_out_costs_its_distance_times_the_cost 1 v (3 * 10 ^ 14) (355 / 10 ^ 15)
    (by decide +kernel) (by decide +kernel)
  have e : v / 1 = v := by grind
  rw [e] at h1
  refine ⟨y, h1, fun x hx => ?_, ?_⟩
  · rw [h2 x hx]
    have e2 : Rat.abs (3 * 10 ^ 14) * (355 / 10 ^ 15) = 1065 / 10 := by decide +kernel
    rw [e2]
  · have e3 : Rat.abs 1 * (355 / 10 ^ 15) ≤ 1 / 10 ^ 9 := by decide +kernel
    grind

/-! # 5. The next end carries it -/

/-- `a·x₃ − w·x₂ = 0` with x₂ in `[0, h₂]` and x₃ from 0 up, to `h₃` where it has an upper end; `s` is what stands at both sides. -/
def nextRow (a w h₂ : Rat) (h₃ s : Option Rat) : Prob 1 2 where
  A := fun _ j => if j = 0 then -w else a
  rl := fun _ => s
  ru := fun _ => s
  box := { lo := fun _ => some 0, hi := fun j => if j = 0 then some h₂ else h₃ }

/-- **N1.** The upper end that the row `a·x₃ − w·x₂ = 0` gives x₃, read from an upper end of x₂ that is out by δ, is out by
(w/a)·δ; read from the exact one (δ = 0) it is exact. The rest of the row is −w·x₂. -/
theorem the_next_end_carries_it (a w h d : Rat) :
    impliedEnd 0 (-w * (h + d)) a = impliedEnd 0 (-w * h) a + w / a * d := by
  unfold impliedEnd; grind

/-- The end of N1 is the one of section 1: the least of the rest is at the upper end of x₂. -/
theorem the_next_end_is_the_implied_one (a w h₂ : Rat) (h₃ s : Option Rat) (hw : 0 < w) :
    LeastRest ((nextRow a w h₂ h₃ s).A 0) (nextRow a w h₂ h₃ s).box 1 (fun _ => h₂) ∧
      rest ((nextRow a w h₂ h₃ s).A 0) 1 (fun _ => h₂) = -w * h₂ := by
  constructor
  · intro k hk
    have h0 : k = 0 := by omega
    subst h0
    simp only [nextRow, ↓reduceIte]
    exact ⟨fun h => by grind, fun _ => trivial⟩
  · show (0 : Rat) + (if (0 : Fin 2) = 1 then 0 else (if (0 : Fin 2) = 0 then -w else a) * h₂) +
      (if (1 : Fin 2) = 1 then 0 else (if (1 : Fin 2) = 0 then -w else a) * h₂) = -w * h₂
    simp only [show ¬ ((0 : Fin 2) = 1) by decide, ↓reduceIte]
    grind

/-- **R2, refuted: "each end may be read from the bounds as written".** Seed 12306: `10·x₃ − 30·x₂ = 0`, x₂ = 0 written as
x₂ ≤ 5.9e-15, x₃ costs −3e12. The end of x₃ read from the bound as written is 1.77e-14. Even with the exact end of x₂ handed on,
the engine then has a point worth 0.0531 less than every point of the problem, which misses the freed row by less than
1e-9. Read from the exact end of x₂ the end is 0. -/
theorem an_end_read_from_the_bound_as_written_is_not_harmless :
    let d : Rat := 59 / 10 ^ 16
    let c : Fin 2 → Rat := fun j => if j = 0 then 0 else -(3 * 10 ^ 12)
    impliedEnd 0 (-30 * (0 + d)) 10 = 177 / 10 ^ 16 ∧ impliedEnd 0 (-30 * 0) 10 = 0 ∧
    ∃ y : Fin 2 → Rat, IsPoint (nextRow 10 30 0 (some (177 / 10 ^ 16)) none) y ∧
      (∀ x, IsPoint (nextRow 10 30 0 none (some 0)) x → dot c y = dot c x - 531 / 10000) ∧
      (dot ((nextRow 10 30 0 none (some 0)).A 0) y).abs ≤ 1 / 10 ^ 9 := by
  refine ⟨by decide +kernel, by decide +kernel, fun j => if j = 0 then 0 else 177 / 10 ^ 16, ?_, ?_, by decide +kernel⟩
  · refine ⟨fun j => ⟨fun l e => ?_, fun u e => ?_⟩, fun i => ⟨fun r e => ?_, fun u e => ?_⟩⟩
    · simp only [nextRow, Option.some.injEq] at e
      rw [← e]
      by_cases hj : j = 0
      · simp only [hj, ↓reduceIte]; exact Rat.le_refl
      · simp only [hj, ↓reduceIte]; decide +kernel
    · by_cases hj : j = 0
      · simp only [nextRow, hj, ↓reduceIte, Option.some.injEq] at e
        rw [← e]; simp only [hj, ↓reduceIte]; exact Rat.le_refl
      · simp only [nextRow, hj, ↓reduceIte, Option.some.injEq] at e
        rw [← e]; simp only [hj, ↓reduceIte]; exact Rat.le_refl
    · simp only [nextRow] at e; exact absurd e (by simp)
    · simp only [nextRow] at e; exact absurd e (by simp)
  · intro x hx
    have h1 := (hx.1 0).1 0 rfl
    have h2 := (hx.1 0).2 0 rfl
    have h3 := (hx.2 0).1 0 rfl
    have h4 := (hx.2 0).2 0 rfl
    rw [dot_two] at h3 h4
    simp only [nextRow, ↓reduceIte, show ¬ ((1 : Fin 2) = 0) by decide] at h3 h4
    have h5 : x 1 = 0 := by grind
    rw [dot_two, dot_two, h5]
    simp only [↓reduceIte, show ¬ ((1 : Fin 2) = 0) by decide]
    have e : -((3 : Rat) * 10 ^ 12) * (177 / 10 ^ 16) = -(531 / 10000) := by decide +kernel
    rw [e]; grind

/-! # 6. Two computed ends that pass each other -/

/-- **C1.** Ends `L ≤ U`, each computed to within ε: the computed ones pass each other by no more than 2ε. -/
theorem computed_ends_cross_by_at_most (L U l u e : Rat) (h : L ≤ U) (hl : (l - L).abs ≤ e) (hu : (u - U).abs ≤ e) :
    l - u ≤ 2 * e := by
  have h1 := abs_le_iff.1 hl
  have h2 := abs_le_iff.1 hu
  grind

/-- **C2.** So where they pass each other by more, no value lies between the ends that hold for every point: there is no point. -/
theorem a_wider_crossing_proves_no_point (L U l u e : Rat) (hl : (l - L).abs ≤ e) (hu : (u - U).abs ≤ e)
    (hc : 2 * e < l - u) : ¬ ∃ x : Rat, L ≤ x ∧ x ≤ U := by
  intro ⟨x, h1, h2⟩
  have h3 := computed_ends_cross_by_at_most L U l u e (by grind) hl hu
  grind

/-- **C3.** Where they pass each other, or meet, the midpoint is within `ε − (l − u)/2` of every value between the exact ends, so
within ε of every point of the problem. -/
theorem the_midpoint_is_near_every_point (L U l u e x : Rat) (hl : (l - L).abs ≤ e) (hu : (u - U).abs ≤ e)
    (hx : L ≤ x) (hx' : x ≤ U) : (x - (l + u) / 2).abs ≤ e - (l - u) / 2 := by
  have h1 := abs_le_iff.1 hl
  have h2 := abs_le_iff.1 hu
  exact abs_le_iff.2 ⟨by grind, by grind⟩

/-- **C4.** The midpoint is within ε of the interval `[L, U]`, whether or not it holds a point. -/
theorem the_midpoint_is_near_the_interval (L U l u e : Rat) (h : L ≤ U) (hl : (l - L).abs ≤ e) (hu : (u - U).abs ≤ e)
    (hc : u ≤ l) : L - e ≤ (l + u) / 2 ∧ (l + u) / 2 ≤ U + e := by
  have h1 := abs_le_iff.1 hl
  have h2 := abs_le_iff.1 hu
  exact ⟨by grind, by grind⟩

/-- **C5.** C3 is attained, for every crossing g from 0 to 2ε. -/
theorem the_midpoint_bound_is_attained (e g : Rat) (h0 : 0 ≤ g) (hg : g ≤ 2 * e) :
    ∃ L U l u x : Rat, (l - L).abs ≤ e ∧ (u - U).abs ≤ e ∧ L ≤ x ∧ x ≤ U ∧ l - u = g ∧
      (x - (l + u) / 2).abs = e - g / 2 := by
  refine ⟨0, 2 * e - g, e, e - g, 0, abs_le_iff.2 ⟨by grind, by grind⟩, abs_le_iff.2 ⟨by grind, by grind⟩,
    Rat.le_refl, by grind, by grind, ?_⟩
  rw [abs_of_nonpos' (by grind)]; grind

/-- **R3, refuted: "ends that cross prove that the problem has no point".** The equation `y = 1` has the point 1; its two ends, each
computed to within 1e-16, are 1 + 1e-16 and 1 − 1e-16. -/
theorem crossed_ends_do_not_prove_that_there_is_no_point :
    let e : Rat := 1 / 10 ^ 16
    IsPoint (pinned 1 1) (fun _ => 1) ∧ ((1 + e) - 1).abs ≤ e ∧ ((1 - e) - 1).abs ≤ e ∧ 1 - e < 1 + e := by
  refine ⟨⟨fun j => ⟨fun l h => ?_, fun u h => ?_⟩, fun i => ⟨fun r h => ?_, fun u h => ?_⟩⟩,
    by decide +kernel, by decide +kernel, by decide +kernel⟩
  · simp only [pinned] at h; exact absurd h (by simp)
  · simp only [pinned] at h; exact absurd h (by simp)
  · simp only [pinned, Option.some.injEq] at h; rw [← h, dot_one]; simp only [pinned]; decide +kernel
  · simp only [pinned, Option.some.injEq] at h; rw [← h, dot_one]; simp only [pinned]; decide +kernel

/-! # 7. A box as computed -/

/-- Each end of `B` is within ε_j of an end that holds for every point of the problem. -/
def Computed (P : Prob m n) (B : Box n) (e : Fin n → Rat) : Prop :=
  ∀ j, (∀ l, B.lo j = some l → ∃ L, (l - L).abs ≤ e j ∧ ∀ x, IsPoint P x → L ≤ x j) ∧
    (∀ u, B.hi j = some u → ∃ U, (u - U).abs ≤ e j ∧ ∀ x, IsPoint P x → x j ≤ U)

/-- No column's ends have passed each other. -/
def Uncrossed (B : Box n) : Prop := ∀ j l u, B.lo j = some l → B.hi j = some u → l ≤ u

/-- A value moved into `[lo, hi]`, an absent end being no end. -/
def into (lo hi : Option Rat) (v : Rat) : Rat :=
  match lo, hi with
  | none, none => v
  | some l, none => if v < l then l else v
  | none, some u => if u < v then u else v
  | some l, some u => if v < l then l else if u < v then u else v

theorem into_spec (lo hi : Option Rat) (v e : Rat) (he : 0 ≤ e) (hc : ∀ l u, lo = some l → hi = some u → l ≤ u)
    (hl : ∀ l, lo = some l → l - e ≤ v) (hu : ∀ u, hi = some u → v ≤ u + e) :
    (∀ l, lo = some l → l ≤ into lo hi v) ∧ (∀ u, hi = some u → into lo hi v ≤ u) ∧ (into lo hi v - v).abs ≤ e := by
  cases lo with
  | none =>
    cases hi with
    | none =>
      refine ⟨by simp, by simp, abs_le_iff.2 ?_⟩
      simp only [into]; grind
    | some u =>
      have h2 := hu u rfl
      refine ⟨by simp, fun u' h => ?_, abs_le_iff.2 ?_⟩
      · simp only [Option.some.injEq] at h; simp only [into]; split <;> grind
      · simp only [into]; split <;> grind
  | some l =>
    have h1 := hl l rfl
    cases hi with
    | none =>
      refine ⟨fun l' h => ?_, by simp, abs_le_iff.2 ?_⟩
      · simp only [Option.some.injEq] at h; simp only [into]; split <;> grind
      · simp only [into]; split <;> grind
    | some u =>
      have h2 := hu u rfl
      have h3 := hc l u rfl rfl
      refine ⟨fun l' h => ?_, fun u' h => ?_, abs_le_iff.2 ?_⟩
      · simp only [Option.some.injEq] at h; simp only [into]; split <;> (try split) <;> grind
      · simp only [Option.some.injEq] at h; simp only [into]; split <;> (try split) <;> grind
      · simp only [into]; split <;> (try split) <;> grind

/-- `x` moved into the box column by column. -/
def movedInto (B : Box n) (x : Fin n → Rat) : Fin n → Rat := fun j => into (B.lo j) (B.hi j) (x j)

/-- What a move of at most ε_j in every column does to a row, or to the objective. -/
theorem a_row_moves_by_at_most (a x y e : Fin n → Rat) (h : ∀ j, (y j - x j).abs ≤ e j) :
    (dot a y - dot a x).abs ≤ sumN n (fun j => (a j).abs * e j) := by
  have hj : ∀ j, (a j * (y j - x j)).abs ≤ (a j).abs * e j := fun j => by
    rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_left (h j) (abs_nonneg' _)
  have h1 := sumN_le n (fun j => a j * (y j - x j)) _ (fun j => (abs_le_iff.1 (hj j)).2)
  have h2 := sumN_le n (fun j => -((a j).abs * e j)) _ (fun j => (abs_le_iff.1 (hj j)).1)
  rw [dot_sub_terms] at h1 h2
  rw [sumN_neg] at h2
  exact abs_le_iff.2 ⟨h2, h1⟩

/-- **B1.** A point of the problem, moved into the box as computed, is in it, has moved by at most ε_j in column j, and misses
no side of row i by more than `Σ_j |a_ij|·ε_j`. The box must not be crossed. -/
theorem a_box_as_computed_holds_every_point_within_its_rounding (P : Prob m n) (B : Box n) (e : Fin n → Rat)
    (he : ∀ j, 0 ≤ e j) (hB : Computed P B e) (hc : Uncrossed B) (x : Fin n → Rat) (hx : IsPoint P x) :
    InBox B (movedInto B x) ∧ (∀ j, (movedInto B x j - x j).abs ≤ e j) ∧
      ∀ i, (∀ r, P.rl i = some r → r - sumN n (fun j => (P.A i j).abs * e j) ≤ dot (P.A i) (movedInto B x)) ∧
        (∀ u, P.ru i = some u → dot (P.A i) (movedInto B x) ≤ u + sumN n (fun j => (P.A i j).abs * e j)) := by
  have hs := fun j => into_spec (B.lo j) (B.hi j) (x j) (e j) (he j) (fun l u => hc j l u)
    (fun l hl => by
      obtain ⟨L, h1, h2⟩ := (hB j).1 l hl
      have h3 := abs_le_iff.1 h1
      have h4 := h2 x hx
      grind)
    (fun u hu => by
      obtain ⟨U, h1, h2⟩ := (hB j).2 u hu
      have h3 := abs_le_iff.1 h1
      have h4 := h2 x hx
      grind)
  have hm : ∀ j, (movedInto B x j - x j).abs ≤ e j := fun j => (hs j).2.2
  refine ⟨fun j => ⟨(hs j).1, (hs j).2.1⟩, hm, fun i => ?_⟩
  have h1 := abs_le_iff.1 (a_row_moves_by_at_most (P.A i) x (movedInto B x) e hm)
  refine ⟨fun r hr => ?_, fun u hu => ?_⟩
  · have h2 := (hx.2 i).1 r hr
    grind
  · have h2 := (hx.2 i).2 u hu
    grind

/-- **B2.** The objective of the moved point differs by at most `Σ_j |c_j|·ε_j`. -/
theorem the_objective_moves_by_at_most (P : Prob m n) (B : Box n) (e c : Fin n → Rat)
    (he : ∀ j, 0 ≤ e j) (hB : Computed P B e) (hc : Uncrossed B) (x : Fin n → Rat) (hx : IsPoint P x) :
    (dot c (movedInto B x) - dot c x).abs ≤ sumN n (fun j => (c j).abs * e j) :=
  a_row_moves_by_at_most c x _ e
    (a_box_as_computed_holds_every_point_within_its_rounding P B e he hB hc x hx).2.1

/-- **B3.** A box that holds every point, as the one with the outward ends does, moves none of them. -/
theorem a_box_that_holds_every_point_moves_none (P : Prob m n) (B : Box n) (hB : HoldsAll P B) (x : Fin n → Rat)
    (hx : IsPoint P x) : movedInto B x = x := by
  funext j
  have h := hB x hx j
  have h1 := (into_spec (B.lo j) (B.hi j) (x j) 0 Rat.le_refl
    (fun l u hl hu => by have := h.1 l hl; have := h.2 u hu; grind)
    (fun l hl => by have := h.1 l hl; grind) (fun u hu => by have := h.2 u hu; grind)).2.2
  have h2 := abs_le_iff.1 h1
  show into (B.lo j) (B.hi j) (x j) = x j
  grind

/-- **B4.** The midpoint of two ends that have passed each other, handed on as both, is again an end within ε of one that holds for
every point, on either side: B1 covers a box whose crossed columns are replaced so. -/
theorem the_midpoint_may_be_handed_on (P : Prob m n) (j : Fin n) (L U l u e : Rat) (hl : (l - L).abs ≤ e)
    (hu : (u - U).abs ≤ e) (hx : ∀ x, IsPoint P x → L ≤ x j ∧ x j ≤ U) (hc : u ≤ l) :
    (∃ L', ((l + u) / 2 - L').abs ≤ e ∧ ∀ x, IsPoint P x → L' ≤ x j) ∧
      (∃ U', ((l + u) / 2 - U').abs ≤ e ∧ ∀ x, IsPoint P x → x j ≤ U') := by
  have h0 : 0 ≤ e := by have := abs_nonneg' (l - L); grind
  have hn : ∀ x, IsPoint P x → (l + u) / 2 - e ≤ x j ∧ x j ≤ (l + u) / 2 + e := fun x h => by
    have h1 := abs_le_iff.1 (the_midpoint_is_near_every_point L U l u e (x j) hl hu (hx x h).1 (hx x h).2)
    grind
  exact ⟨⟨(l + u) / 2 - e, abs_le_iff.2 (by grind), fun x h => (hn x h).1⟩,
    ⟨(l + u) / 2 + e, abs_le_iff.2 (by grind), fun x h => (hn x h).2⟩⟩

/-- **B5.** The miss of B1 is attained: `a·y = b` with b/a + ε handed on as both ends. The one point moves to it and the
row is missed by |a|·ε. -/
theorem the_miss_is_attained (a b e : Rat) (ha : a ≠ 0) (he : 0 ≤ e) :
    let B : Box 1 := { lo := fun _ => some (b / a + e), hi := fun _ => some (b / a + e) }
    Computed (pinned a b) B (fun _ => e) ∧ Uncrossed B ∧
      ∀ x, IsPoint (pinned a b) x → (dot (fun _ => a) (movedInto B x) - b).abs = a.abs * e := by
  have hv : ∀ x, IsPoint (pinned a b) x → ∀ j, x j = b / a := fun x hx j => by
    have h2 : j = 0 := by omega
    rw [h2]; exact pinned_value ha x hx
  have hn : (b / a + e - b / a).abs ≤ e := abs_le_iff.2 ⟨by grind, by grind⟩
  refine ⟨fun j => ⟨fun l h => ⟨b / a, ?_, fun x hx => ?_⟩, fun u h => ⟨b / a, ?_, fun x hx => ?_⟩⟩,
    fun j l u hl hu => ?_, fun x hx => ?_⟩
  · simp only [Option.some.injEq] at h; rw [← h]; exact hn
  · rw [hv x hx j]; exact Rat.le_refl
  · simp only [Option.some.injEq] at h; rw [← h]; exact hn
  · rw [hv x hx j]; exact Rat.le_refl
  · simp only [Option.some.injEq] at hl hu; grind
  · have h1 : into (some (b / a + e)) (some (b / a + e)) (x 0) = b / a + e := by
      rw [hv x hx 0]; simp only [into]; split <;> (try split) <;> grind
    rw [dot_one]
    show (a * into (some (b / a + e)) (some (b / a + e)) (x 0) - b).abs = a.abs * e
    rw [h1, show a * (b / a + e) - b = a * e by grind, abs_mul', abs_of_nonneg' he]

/-- **R4, refuted: "B1 needs no word on crossed ends".** The equation `y = 1` with the ends 1 + 1e-16 and 1 − 1e-16, each within
1e-16 of an end that holds: the box is `Computed`, and it holds nothing at all, so no point can be moved into it. -/
theorem a_crossed_box_holds_nothing :
    let B : Box 1 := { lo := fun _ => some (1 + 1 / 10 ^ 16), hi := fun _ => some (1 - 1 / 10 ^ 16) }
    Computed (pinned 1 1) B (fun _ => 1 / 10 ^ 16) ∧ ∀ y, ¬ InBox B y := by
  have hv : ∀ x, IsPoint (pinned 1 1) x → ∀ j, x j = 1 := fun x hx j => by
    have h1 := pinned_value (by decide +kernel) x hx
    have h2 : j = 0 := by omega
    rw [h2, h1]; decide +kernel
  refine ⟨fun j => ⟨fun l h => ⟨1, ?_, fun x hx => ?_⟩, fun u h => ⟨1, ?_, fun x hx => ?_⟩⟩, fun y hy => ?_⟩
  · simp only [Option.some.injEq] at h; rw [← h]; exact (by decide +kernel : Rat.abs (1 + 1 / 10 ^ 16 - 1) ≤ 1 / 10 ^ 16)
  · rw [hv x hx j]; exact Rat.le_refl
  · simp only [Option.some.injEq] at h; rw [← h]; exact (by decide +kernel : Rat.abs (1 - 1 / 10 ^ 16 - 1) ≤ 1 / 10 ^ 16)
  · rw [hv x hx j]; exact Rat.le_refl
  · have h1 := (hy 0).1 _ rfl
    have h2 := (hy 0).2 _ rfl
    have h3 : (1 : Rat) - 1 / 10 ^ 16 < 1 + 1 / 10 ^ 16 := by decide +kernel
    grind

end PlainEnds

#print axioms PlainEnds.upper_side_gives_an_upper_end
#print axioms PlainEnds.upper_side_gives_a_lower_end
#print axioms PlainEnds.lower_side_gives_a_lower_end
#print axioms PlainEnds.lower_side_gives_an_upper_end
#print axioms PlainEnds.a_step_loses_no_point
#print axioms PlainEnds.steps_lose_no_point
#print axioms PlainEnds.handing_on_changes_no_point
#print axioms PlainEnds.handing_on_changes_no_optimum
#print axioms PlainEnds.steps_and_freed_sides_change_no_optimum
#print axioms PlainEnds.an_equation_pins_the_column
#print axioms PlainEnds.a_pinned_column_has_one_value
#print axioms PlainEnds.an_end_moved_out_costs_its_distance_times_the_cost
#print axioms PlainEnds.one_rounding_of_an_end_is_not_one_of_the_objective
#print axioms PlainEnds.the_next_end_carries_it
#print axioms PlainEnds.the_next_end_is_the_implied_one
#print axioms PlainEnds.an_end_read_from_the_bound_as_written_is_not_harmless
#print axioms PlainEnds.computed_ends_cross_by_at_most
#print axioms PlainEnds.a_wider_crossing_proves_no_point
#print axioms PlainEnds.the_midpoint_is_near_every_point
#print axioms PlainEnds.the_midpoint_is_near_the_interval
#print axioms PlainEnds.the_midpoint_bound_is_attained
#print axioms PlainEnds.crossed_ends_do_not_prove_that_there_is_no_point
#print axioms PlainEnds.a_box_as_computed_holds_every_point_within_its_rounding
#print axioms PlainEnds.the_objective_moves_by_at_most
#print axioms PlainEnds.a_box_that_holds_every_point_moves_none
#print axioms PlainEnds.the_midpoint_may_be_handed_on
#print axioms PlainEnds.the_miss_is_attained
#print axioms PlainEnds.a_crossed_box_holds_nothing
