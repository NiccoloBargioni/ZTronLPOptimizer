/-
  BoundShiftUnbounded.lean — an "unbounded" concluded while bounds are shifted
  (SPECIFICATION-v0.2.md §4.7 with §4.1); the fix cycle of the review of group STB-07,
  finding 1.

  The code: in phase 2 the primal method moves a working bound to the value of a basic
  variable that lies a little outside it (a shift, `BoundShift.lean`).  A run that ends
  `.unbounded` with shifted bounds in place returned the ray (whose check reads the true
  bounds) and a point that was never measured on the true bounds.  The repair in `drive`: on
  `.unbounded` with `boundsPerturbed`, take the perturbation off; if the point is then
  outside the true bounds, the primal method decides again on the true bounds, where no shift
  is allowed.

  Everything here is over `Rat`; there is no floating point and there are no tolerances.
  Core Lean only (no Mathlib, nothing imported).  Check with:  lean BoundShiftUnbounded.lean

  Encoding.
  * The definitions of a shift (`room`, `shiftLower`, `shiftUpper`, `shiftLo`, `shiftHi`,
    `step`, `run`, `Within1`, `WithinN`) and the theorem `run_keeps_which_bounds_exist` are
    copied from BoundShift.lean (this file imports nothing), proofs included.
  * A problem: rows `M·x = 0` over `n` variables, the logicals among them (the engine's
    `[A −I]`, as `relaxed_minimum_bounds_true_minimum`), objective `dot c x` to minimize,
    bounds `b : Bounds n` (`none` = infinite).
  * `Recedes b r`: `r_j ≥ 0` where variable `j` has a lower bound, `r_j ≤ 0` where it has an
    upper bound, so that every point within the bounds stays within them along `r`.
    `Ray M c b r`: `M·r = 0`, `Recedes b r` and `dot c r < 0`: an improving recession
    direction, the exact certificate that `CompiledLP.rayCheck` checks at τ = 0
    (RayCheck.lean, `passes_zero_iff`).  As in DualPhaseOne.lean, `InCone`/
    `improving_recession_direction`, with optional bounds in place of kinds.
  * `Feasible M b x`; `Unbounded M c b`: every `β` is beaten by a feasible point.

  Map.
  * `shift_keeps_recession_directions`: after any sequence of shifts a direction recedes
    under the working bounds iff it recedes under the true ones (a shift never creates or
    removes a bound, `run_keeps_which_bounds_exist`); `shift_keeps_rays`: the same for rays.
  * `ray_from_a_feasible_point`: a feasible point and a ray make a problem unbounded.
  * `unbounded_problem_is_feasible`: an unbounded problem has a feasible point.
  * `shifted_ray_proves_unbounded_iff_feasible`: the ray of the shifted problem proves the
    true problem unbounded if and only if the true problem has a feasible point.
  * `shifted_ray_with_a_true_point`: what the repair establishes before it lets the claim
    stand: a point within the true bounds (the one the run has once the perturbation is off,
    or the one the primal method reaches in phase 2 on the true bounds).
  * `review_model_*`: the reviewer's model, minimize −w subject to x + y = 1,
    x ≥ 1 + 1/400000, y ≥ 0, w ≥ 0; the working lower bound of y at −1/200000, which one
    shift of the limit L = 1/100000 (100 tolerances of 10⁻⁷) produces.  The relaxation is
    feasible and unbounded, the ray (0, 0, 1, 0) is a ray of the true problem too, and the
    true problem is infeasible, by 1/400000 (25 tolerances).  The variable `w` is in no row:
    the engine's model gives it a free row whose logical equals it, which adds nothing.
  * `an_unbounded_relaxation_proves_nothing`: the claim "a ray of a shifted problem that has
    a feasible point proves the true problem unbounded" is REFUTED by that model.
-/

namespace BoundShiftUnbounded

/-! ## Sums (copied from BoundShift.lean / DualPhaseOne.lean) -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

/-- `qabs q` is the absolute value `|q|` of a rational. -/
def qabs (q : Rat) : Rat := if q < 0 then -q else q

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

/-! ## Shifts (copied from BoundShift.lean) -/

/-- `room L b = L·max(1, |b|)`: the largest excess a shift of the bound `b` may absorb. -/
def room (L b : Rat) : Rat := L * max 1 (qabs b)

/-- Shift of a lower bound `l` by the value `v`. -/
def shiftLower (L l v : Rat) : Rat := if v < l ∧ l - v ≤ room L l then v else l

/-- Shift of an upper bound `u` by the value `v`. -/
def shiftUpper (L u v : Rat) : Rat := if u < v ∧ v - u ≤ room L u then v else u

/-- Shift of an optional lower bound (`none` = −∞ stays `none`). -/
def shiftLo (L : Rat) (lo : Option Rat) (v : Rat) : Option Rat := lo.map (fun l => shiftLower L l v)

/-- Shift of an optional upper bound (`none` = +∞ stays `none`). -/
def shiftHi (L : Rat) (hi : Option Rat) (v : Rat) : Option Rat := hi.map (fun u => shiftUpper L u v)

/-- `t` lies within the (optional) bounds `lo`, `hi`. -/
def Within1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (∀ l, lo = some l → l ≤ t) ∧ (∀ u, hi = some u → t ≤ u)

/-- Working bounds of `n` variables. -/
abbrev Bounds (n : Nat) := (Fin n → Option Rat) × (Fin n → Option Rat)

/-- One shift of the variable `jv.1` by the value `jv.2`; the other variables keep theirs. -/
def step {n : Nat} (L : Rat) (b : Bounds n) (jv : Fin n × Rat) : Bounds n :=
  (fun i => if i = jv.1 then shiftLo L (b.1 i) jv.2 else b.1 i,
   fun i => if i = jv.1 then shiftHi L (b.2 i) jv.2 else b.2 i)

/-- Any sequence of shifts (any variables, any order). -/
def run {n : Nat} (L : Rat) (b : Bounds n) (s : List (Fin n × Rat)) : Bounds n :=
  s.foldl (step L) b

/-- `x` lies within the bounds `b` of every variable. -/
def WithinN {n : Nat} (b : Bounds n) (x : Fin n → Rat) : Prop :=
  ∀ j, Within1 (b.1 j) (b.2 j) (x j)

/-- BoundShift.lean: a shift never creates or removes a bound. -/
theorem shift_keeps_which_bounds_exist (L : Rat) (lo hi : Option Rat) (v : Rat) :
    (shiftLo L lo v).isSome = lo.isSome ∧ (shiftHi L hi v).isSome = hi.isSome ∧
    (shiftLo L lo v = none ↔ lo = none) ∧ (shiftHi L hi v = none ↔ hi = none) := by
  cases lo <;> cases hi <;> simp [shiftLo, shiftHi]

/-- BoundShift.lean: neither does any sequence of shifts. -/
theorem run_keeps_which_bounds_exist {n : Nat} (L : Rat) :
    ∀ (s : List (Fin n × Rat)) (b : Bounds n) (j : Fin n),
      ((run L b s).1 j).isSome = (b.1 j).isSome ∧ ((run L b s).2 j).isSome = (b.2 j).isSome := by
  intro s
  induction s with
  | nil => intro b j; exact ⟨rfl, rfl⟩
  | cons jv s ih =>
    intro b j
    obtain ⟨h1, h2⟩ := ih (step L b jv) j
    have e : run L b (jv :: s) = run L (step L b jv) s := rfl
    rw [e, h1, h2]
    by_cases hj : j = jv.1
    · subst hj
      simp only [step, ite_true]
      exact ⟨(shift_keeps_which_bounds_exist L (b.1 jv.1) (b.2 jv.1) jv.2).1,
        (shift_keeps_which_bounds_exist L (b.1 jv.1) (b.2 jv.1) jv.2).2.1⟩
    · simp [step, hj]

/-! ## Rays, feasible points, unboundedness -/

/-- `t` recedes under the bounds `lo`, `hi`: not below 0 where a lower bound exists, not
above 0 where an upper bound exists.  Only which bounds exist is read, not where they are. -/
def Recedes1 (lo hi : Option Rat) (t : Rat) : Prop :=
  (lo.isSome = true → 0 ≤ t) ∧ (hi.isSome = true → t ≤ 0)

/-- The direction `r` recedes under the bounds `b` of every variable. -/
def Recedes {n : Nat} (b : Bounds n) (r : Fin n → Rat) : Prop :=
  ∀ j, Recedes1 (b.1 j) (b.2 j) (r j)

/-- An improving recession direction of the problem `M·x = 0`, bounds `b`, minimize `c·x`:
the exact certificate of an "unbounded" claim, the ray's half. -/
def Ray {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (b : Bounds n)
    (r : Fin n → Rat) : Prop :=
  (∀ i, dot (M i) r = 0) ∧ Recedes b r ∧ dot c r < 0

/-- `x` is feasible: `M·x = 0` and within the bounds `b`. -/
def Feasible {k n : Nat} (M : Fin k → Fin n → Rat) (b : Bounds n) (x : Fin n → Rat) : Prop :=
  (∀ i, dot (M i) x = 0) ∧ WithinN b x

/-- The problem is unbounded: every `β` is beaten by a feasible point. -/
def Unbounded {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (b : Bounds n) : Prop :=
  ∀ β : Rat, ∃ x, Feasible M b x ∧ dot c x < β

/-- `along x0 t x` is the point `x0 + t·x`. -/
def along {n : Nat} (x0 : Fin n → Rat) (t : Rat) (x : Fin n → Rat) : Fin n → Rat :=
  fun j => x0 j + t * x j

theorem dot_along {n : Nat} (a x0 x : Fin n → Rat) (t : Rat) :
    dot a (along x0 t x) = dot a x0 + t * dot a x := by
  unfold dot along
  have e : (fun j => a j * (x0 j + t * x j)) = (fun j => a j * x0 j + t * (a j * x j)) := by
    funext j; grind
  rw [e, sumN_add, sumN_mul]

/-- Two sets of bounds in which the same bounds exist have the same receding directions. -/
theorem recedes_of_same_bounds_exist {n : Nat} (b1 b2 : Bounds n)
    (h : ∀ j, (b1.1 j).isSome = (b2.1 j).isSome ∧ (b1.2 j).isSome = (b2.2 j).isSome)
    (r : Fin n → Rat) : Recedes b1 r ↔ Recedes b2 r := by
  constructor
  · intro hr j
    obtain ⟨h1, h2⟩ := h j
    obtain ⟨r1, r2⟩ := hr j
    exact ⟨fun hs => r1 (by rw [h1]; exact hs), fun hs => r2 (by rw [h2]; exact hs)⟩
  · intro hr j
    obtain ⟨h1, h2⟩ := h j
    obtain ⟨r1, r2⟩ := hr j
    exact ⟨fun hs => r1 (by rw [← h1]; exact hs), fun hs => r2 (by rw [← h2]; exact hs)⟩

/-- After any sequence of shifts, a direction recedes under the working bounds if and only if
it recedes under the true ones. -/
theorem shift_keeps_recession_directions {n : Nat} (L : Rat) (s : List (Fin n × Rat))
    (b : Bounds n) (r : Fin n → Rat) : Recedes (run L b s) r ↔ Recedes b r :=
  recedes_of_same_bounds_exist (run L b s) b (fun j => run_keeps_which_bounds_exist L s b j) r

/-- A ray of the shifted problem is a ray of the true problem, and conversely. -/
theorem shift_keeps_rays {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (L : Rat)
    (s : List (Fin n × Rat)) (b : Bounds n) (r : Fin n → Rat) :
    Ray M c (run L b s) r ↔ Ray M c b r := by
  unfold Ray
  rw [shift_keeps_recession_directions]

/-- A feasible point and a ray: every point along the ray is feasible, the objective falls
linearly along it, and the problem is unbounded. -/
theorem ray_from_a_feasible_point {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat)
    (b : Bounds n) (x0 r : Fin n → Rat) (hx0 : Feasible M b x0) (hr : Ray M c b r) :
    (∀ t, 0 ≤ t → Feasible M b (along x0 t r) ∧ dot c (along x0 t r) = dot c x0 + t * dot c r) ∧
    Unbounded M c b := by
  obtain ⟨hrows0, hwithin0⟩ := hx0
  obtain ⟨hrows, hrec, hneg⟩ := hr
  have feasible : ∀ t, 0 ≤ t → Feasible M b (along x0 t r) := by
    intro t ht
    refine ⟨fun i => ?_, fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rw [dot_along, hrows0 i, hrows i]; grind
    · have h1 := (hwithin0 j).1 l hl
      have h2 := (hrec j).1 (by rw [hl]; rfl)
      have := Rat.mul_nonneg ht h2
      unfold along; grind
    · have h1 := (hwithin0 j).2 u hu
      have h2 := (hrec j).2 (by rw [hu]; rfl)
      have := Rat.mul_nonneg ht (show 0 ≤ -r j by grind)
      unfold along; grind
  refine ⟨fun t ht => ⟨feasible t ht, dot_along c x0 r t⟩, ?_⟩
  intro β
  have hd : qabs (dot c x0 - β) / (-dot c r) * (-dot c r) = qabs (dot c x0 - β) :=
    Rat.div_mul_cancel (by grind)
  have hq : 0 ≤ qabs (dot c x0 - β) := by unfold qabs; grind
  have hquot : 0 ≤ qabs (dot c x0 - β) / (-dot c r) := by
    apply Classical.byContradiction
    intro hn
    have := Rat.mul_lt_mul_of_pos_left (show qabs (dot c x0 - β) / (-dot c r) < 0 by grind)
      (show 0 < -dot c r by grind)
    grind
  refine ⟨along x0 (qabs (dot c x0 - β) / (-dot c r) + 1) r, feasible _ (by grind), ?_⟩
  rw [dot_along]
  have ha : dot c x0 - β ≤ qabs (dot c x0 - β) := by unfold qabs; grind
  grind

/-- An unbounded problem has a feasible point. -/
theorem unbounded_problem_is_feasible {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat)
    (b : Bounds n) (h : Unbounded M c b) : ∃ x, Feasible M b x := by
  obtain ⟨x, hx, _⟩ := h 0
  exact ⟨x, hx⟩

/-- The ray of an unbounded relaxation (the problem under shifted bounds) proves the true
problem unbounded if and only if the true problem has a feasible point. -/
theorem shifted_ray_proves_unbounded_iff_feasible {k n : Nat} (M : Fin k → Fin n → Rat)
    (c : Fin n → Rat) (L : Rat) (b : Bounds n) (s : List (Fin n × Rat)) (r : Fin n → Rat)
    (hr : Ray M c (run L b s) r) : Unbounded M c b ↔ ∃ x, Feasible M b x := by
  constructor
  · exact unbounded_problem_is_feasible M c b
  · intro ⟨x0, hx0⟩
    exact (ray_from_a_feasible_point M c b x0 r hx0 ((shift_keeps_rays M c L s b r).1 hr)).2

/-- What the repair establishes before an "unbounded" made under shifted bounds stands: a
point within the true bounds.  With it, the ray found under the shifted bounds proves the
true problem unbounded. -/
theorem shifted_ray_with_a_true_point {k n : Nat} (M : Fin k → Fin n → Rat) (c : Fin n → Rat)
    (L : Rat) (b : Bounds n) (s : List (Fin n × Rat)) (r x : Fin n → Rat)
    (hr : Ray M c (run L b s) r) (hx : Feasible M b x) : Unbounded M c b :=
  (shifted_ray_proves_unbounded_iff_feasible M c L b s r hr).2 ⟨x, hx⟩

/-! ## The reviewer's model: variables (x, y, w, s), one row x + y − s = 0, s ∈ [1, 1] -/

/-- A four-entry rational vector `(a, b, c, d)` (as RayCheck.lean). -/
def v4 (a b c d : Rat) : Fin 4 → Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else if j.val = 2 then c else d

/-- A four-entry bound vector `(a, b, c, d)` (as RayCheck.lean). -/
def ob4 (a b c d : Option Rat) : Fin 4 → Option Rat :=
  fun j => if j.val = 0 then a else if j.val = 1 then b else if j.val = 2 then c else d

theorem v4_zero (a b c d : Rat) : v4 a b c d 0 = a := rfl
theorem v4_one (a b c d : Rat) : v4 a b c d 1 = b := rfl
theorem v4_two (a b c d : Rat) : v4 a b c d 2 = c := rfl
theorem v4_three (a b c d : Rat) : v4 a b c d 3 = d := rfl
theorem ob4_zero (a b c d : Option Rat) : ob4 a b c d 0 = a := rfl
theorem ob4_one (a b c d : Option Rat) : ob4 a b c d 1 = b := rfl
theorem ob4_two (a b c d : Option Rat) : ob4 a b c d 2 = c := rfl
theorem ob4_three (a b c d : Option Rat) : ob4 a b c d 3 = d := rfl

theorem fin4 : ∀ j : Fin 4, j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 := by decide

theorem sumN_four (f : Fin 4 → Rat) : sumN 4 f = f 0 + f 1 + f 2 + f 3 := by
  simp [sumN]; grind

theorem dot_v4 (a b c d e f g h : Rat) :
    dot (v4 a b c d) (v4 e f g h) = a * e + b * f + c * g + d * h := by
  unfold dot; rw [sumN_four]; rfl

theorem v4_eta (p : Fin 4 → Rat) : p = v4 (p 0) (p 1) (p 2) (p 3) := by
  funext j; rcases fin4 j with rfl | rfl | rfl | rfl <;> rfl

/-- The row `x + y − s = 0`, the logical `s` of `x + y = 1`. -/
def rmM : Fin 1 → Fin 4 → Rat := fun _ => v4 1 1 0 (-1)

/-- Minimize `−w`. -/
def rmC : Fin 4 → Rat := v4 0 0 (-1) 0

/-- The true bounds: `x ≥ 1 + 1/400000`, `y ≥ 0`, `w ≥ 0`, `s ∈ [1, 1]`. -/
def rmB : Bounds 4 :=
  (ob4 (some (1 + 1 / 400000)) (some 0) (some 0) (some 1), ob4 none none none (some 1))

/-- The limit of one shift: 100 tolerances of 10⁻⁷. -/
def rmL : Rat := 1 / 100000

/-- The shift that the author's `shiftLowerBoundOfY` sets by hand: y's lower bound moved to
the value −1/200000 (an excess of 5·10⁻⁶ below 0, within the room 10⁻⁵ of a bound of 0). -/
def rmShift : List (Fin 4 × Rat) := [(1, -1 / 200000)]

/-- The working bounds after that shift. -/
def rmShifted : Bounds 4 :=
  (ob4 (some (1 + 1 / 400000)) (some (-1 / 200000)) (some 0) (some 1), ob4 none none none (some 1))

/-- The point the primal method ends on under the working bounds: y basic at −1/400000. -/
def rmPoint : Fin 4 → Rat := v4 (1 + 1 / 400000) (-1 / 400000) 0 1

/-- The ray: w grows. -/
def rmRay : Fin 4 → Rat := v4 0 0 1 0

theorem rm_row (p : Fin 4 → Rat) : dot (rmM 0) p = p 0 + p 1 - p 3 := by
  rw [v4_eta p]; simp only [rmM, dot_v4]; simp [v4]; grind

theorem rm_obj (p : Fin 4 → Rat) : dot rmC p = -(p 2) := by
  rw [v4_eta p]; simp only [rmC, dot_v4]; simp [v4]; grind

/-- The working bounds are those of one shift of y's lower bound, within the limit. -/
theorem review_model_one_shift : run rmL rmB rmShift = rmShifted := by
  have hq : qabs 0 = 0 := by unfold qabs; simp
  have hm : max (1 : Rat) 0 = 1 := by rw [Rat.max_def]; split <;> grind
  have hr : room rmL 0 = 1 / 100000 := by unfold room; rw [hq, hm]; unfold rmL; grind
  have e : shiftLower rmL 0 (-1 / 200000) = -1 / 200000 := by
    unfold shiftLower; rw [hr]; split <;> grind
  apply Prod.ext
  · funext j
    rcases fin4 j with rfl | rfl | rfl | rfl
    · rfl
    · show shiftLo rmL (some 0) (-1 / 200000) = some (-1 / 200000)
      simp only [shiftLo, Option.map_some, e]
    · rfl
    · rfl
  · funext j
    rcases fin4 j with rfl | rfl | rfl | rfl <;> rfl

/-- Under the working bounds the point is feasible, the direction is a ray, and the
relaxation is unbounded. -/
theorem review_model_relaxation_unbounded :
    Feasible rmM rmShifted rmPoint ∧ Ray rmM rmC rmShifted rmRay ∧ Unbounded rmM rmC rmShifted := by
  have hp : Feasible rmM rmShifted rmPoint := by
    refine ⟨fun i => ?_, fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · have : i = 0 := Fin.ext (by omega)
      subst this; rw [rm_row]; simp only [rmPoint, v4_zero, v4_one, v4_three]; grind
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · simp only [rmShifted, ob4_zero, Option.some.injEq] at hl; subst hl
        simp only [rmPoint, v4_zero]; grind
      · simp only [rmShifted, ob4_one, Option.some.injEq] at hl; subst hl
        simp only [rmPoint, v4_one]; grind
      · simp only [rmShifted, ob4_two, Option.some.injEq] at hl; subst hl
        simp only [rmPoint, v4_two]; grind
      · simp only [rmShifted, ob4_three, Option.some.injEq] at hl; subst hl
        simp only [rmPoint, v4_three]; grind
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · simp [rmShifted, ob4_zero] at hu
      · simp [rmShifted, ob4_one] at hu
      · simp [rmShifted, ob4_two] at hu
      · simp only [rmShifted, ob4_three, Option.some.injEq] at hu; subst hu
        simp only [rmPoint, v4_three]; grind
  have hr : Ray rmM rmC rmShifted rmRay := by
    refine ⟨fun i => ?_, fun j => ⟨fun _ => ?_, fun hs => ?_⟩, ?_⟩
    · have : i = 0 := Fin.ext (by omega)
      subst this; rw [rm_row]; simp only [rmRay, v4_zero, v4_one, v4_three]; grind
    · rcases fin4 j with rfl | rfl | rfl | rfl <;>
        simp only [rmRay, v4_zero, v4_one, v4_two, v4_three] <;> grind
    · rcases fin4 j with rfl | rfl | rfl | rfl
      · simp [rmShifted, ob4_zero] at hs
      · simp [rmShifted, ob4_one] at hs
      · simp [rmShifted, ob4_two] at hs
      · simp only [rmRay, v4_three]; grind
    · rw [rm_obj]; simp only [rmRay, v4_two]; grind
  exact ⟨hp, hr, (ray_from_a_feasible_point rmM rmC rmShifted rmPoint rmRay hp hr).2⟩

/-- The same direction is a ray of the true problem: the check of the ray on the problem as
given passes (`shift_keeps_rays`). -/
theorem review_model_ray_is_a_ray_of_the_true_problem : Ray rmM rmC rmB rmRay := by
  have h := review_model_relaxation_unbounded.2.1
  rw [← review_model_one_shift] at h
  exact (shift_keeps_rays rmM rmC rmL rmShift rmB rmRay).1 h

/-- The true problem has no feasible point: x + y = 1 with x ≥ 1 + 1/400000 and y ≥ 0. -/
theorem review_model_true_problem_infeasible : ¬ ∃ x, Feasible rmM rmB x := by
  intro ⟨x, hrows, hw⟩
  have hrow := hrows 0
  rw [rm_row] at hrow
  have h0 := (hw 0).1 (1 + 1 / 400000) rfl
  have h1 := (hw 1).1 0 rfl
  have h3 := (hw 3).2 1 rfl
  grind

/-- Hence the true problem is not unbounded, although the relaxation is and the ray passes. -/
theorem review_model_not_unbounded : ¬ Unbounded rmM rmC rmB := fun h =>
  review_model_true_problem_infeasible (unbounded_problem_is_feasible rmM rmC rmB h)

/-- The point of the relaxation lies outside the true bounds: y = −1/400000 below 0, by
1/400000, 25 tolerances of 10⁻⁷. -/
theorem review_model_point_is_outside :
    ¬ WithinN rmB rmPoint ∧ (0 : Rat) - rmPoint 1 = 25 * (1 / 10000000) := by
  refine ⟨fun h => ?_, ?_⟩
  · have := (h 1).1 0 rfl
    simp [rmPoint, v4] at this
    grind
  · simp [rmPoint, v4]; grind

/-- The claim the code made before the repair: a ray of the problem under shifted bounds, with
a feasible point of that problem, proves the true problem unbounded. -/
def RelaxationRayClaim : Prop :=
  ∀ (k n : Nat) (M : Fin k → Fin n → Rat) (c : Fin n → Rat) (L : Rat) (b : Bounds n)
    (s : List (Fin n × Rat)) (r : Fin n → Rat),
    0 < L → Ray M c (run L b s) r → (∃ x, Feasible M (run L b s) x) → Unbounded M c b

/-- REFUTED by the reviewer's model. -/
theorem an_unbounded_relaxation_proves_nothing : ¬ RelaxationRayClaim := by
  intro h
  have hr := review_model_relaxation_unbounded
  rw [← review_model_one_shift] at hr
  exact review_model_not_unbounded
    (h 1 4 rmM rmC rmL rmB rmShift rmRay (by unfold rmL; grind) hr.2.1 ⟨rmPoint, hr.1⟩)

end BoundShiftUnbounded

#print axioms BoundShiftUnbounded.shift_keeps_which_bounds_exist
#print axioms BoundShiftUnbounded.run_keeps_which_bounds_exist
#print axioms BoundShiftUnbounded.recedes_of_same_bounds_exist
#print axioms BoundShiftUnbounded.shift_keeps_recession_directions
#print axioms BoundShiftUnbounded.shift_keeps_rays
#print axioms BoundShiftUnbounded.ray_from_a_feasible_point
#print axioms BoundShiftUnbounded.unbounded_problem_is_feasible
#print axioms BoundShiftUnbounded.shifted_ray_proves_unbounded_iff_feasible
#print axioms BoundShiftUnbounded.shifted_ray_with_a_true_point
#print axioms BoundShiftUnbounded.review_model_one_shift
#print axioms BoundShiftUnbounded.review_model_relaxation_unbounded
#print axioms BoundShiftUnbounded.review_model_ray_is_a_ray_of_the_true_problem
#print axioms BoundShiftUnbounded.review_model_true_problem_infeasible
#print axioms BoundShiftUnbounded.review_model_not_unbounded
#print axioms BoundShiftUnbounded.review_model_point_is_outside
#print axioms BoundShiftUnbounded.an_unbounded_relaxation_proves_nothing
