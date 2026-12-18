/-
  CutLoopRounds.lean: the mathematical claims behind a cutting-plane loop, in exact arithmetic.

  The loop: an LP `P₀` with integer columns; round `k` separates cuts from `P_k` and appends
  some as rows, giving `P_{k+1}`.  Every cut of round `k` is valid for the INTEGER points of
  `P_k` (a Gomory cut only for those within the column bounds `B`, computed once from `P₀`).
  Numbers `b_k` are lower bounds; the loop keeps `max(b₀ … b_k)`.

  Treatment: abstract first.  A point is `Fin n → Rat`; a feasible set is a predicate on
  points; `IsInt` is any predicate on points ("integer point"); a round's cuts are one
  predicate `Cut k` (their conjunction).  `IsLoop S Cut` says `S (k+1) = S k ∩ Cut k`.  The
  tie to the concrete LP is made once: `extend_feasible` (appending rows = intersecting with
  them) and `loop_of_lps` / `C1_lp`.  The counterexamples are concrete LPs with small numbers.

  What is proved: C1, C2, C2b, C3 (positive parts), C4 (positive part), C5, C7 (bound).
  What is refuted (explicit numbers): C2c, C3 (b_{k+1} over the LP points of P_k), C4 (the
  converse), C5 without "B as tight as the LP bounds", C7 (the two readings can differ);
  C6 is an existence claim, shown by a two-variable integer program.

  Core Lean only (no Mathlib, no `sorry`, no extra axioms).  Compile with the 4.36.0 binary.

  Stand-alone.  Copied verbatim from `verification/lean/LoopBound.lean` (namespace changed to
  `CutLoopRounds`): `sumN`, `dot`, `sumN_le`, `sumN_zero`, `sumN_one`, `sumN_two`, `LP`,
  `Feasible`, `obj`, `fin1`.  Copied verbatim from `verification/lean/ExtendedBasis.lean`:
  `qabs`, `Rows`, `app`, `app_left`, `app_right`, `LP.extend` (here applied to LoopBound's
  `LP`, whose fields are the same; the row-count variable is named `q` instead of `k`).
  `L8_keep_the_best` is not copied: C3 is proved on the abstract loop instead.
-/

namespace CutLoopRounds

/-! # Copied helpers -/

/-- `sumN n f` is the finite sum `f 0 + f 1 + … + f (n-1)` (and `0` when `n = 0`). -/
def sumN : (n : Nat) → (Fin n → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => sumN n (fun i => f i.castSucc) + f (Fin.last n)

/-- `dot c r` is the inner product `Σ_j c_j · r_j`. -/
def dot {n : Nat} (c r : Fin n → Rat) : Rat := sumN n (fun j => c j * r j)

theorem sumN_zero : ∀ (n : Nat), sumN n (fun _ => 0) = 0 := by
  intro n
  induction n with
  | zero => rfl
  | succ n ih => simp only [sumN]; rw [ih]; grind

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

theorem sumN_one (f : Fin 1 → Rat) : sumN 1 f = f 0 := by
  simp [sumN]; grind

theorem sumN_two (f : Fin 2 → Rat) : sumN 2 f = f 0 + f 1 := by
  simp [sumN]; grind

/-- A linear program `min cᵀx + c0`, `xl ≤ x ≤ xu`, `rl ≤ A·x ≤ ru`. -/
structure LP (m n : Nat) where
  c : Fin n → Rat
  c0 : Rat
  A : Fin m → Fin n → Rat
  xl : Fin n → Option Rat
  xu : Fin n → Option Rat
  rl : Fin m → Option Rat
  ru : Fin m → Option Rat

variable {m n : Nat}

/-- `Feasible P x`: every present column bound and every present row bound holds at `x`. -/
def Feasible (P : LP m n) (x : Fin n → Rat) : Prop :=
  (∀ j, (∀ l, P.xl j = some l → l ≤ x j) ∧ (∀ u, P.xu j = some u → x j ≤ u)) ∧
  (∀ i, (∀ l, P.rl i = some l → l ≤ dot (P.A i) x) ∧ (∀ u, P.ru i = some u → dot (P.A i) x ≤ u))

/-- The objective `cᵀx + c0`. -/
def obj (P : LP m n) (x : Fin n → Rat) : Rat := dot P.c x + P.c0

theorem fin1 : ∀ j : Fin 1, j = 0 := by decide

def qabs (q : Rat) : Rat := if q < 0 then -q else q

/-- The k appended rows: gl ≤ G x ≤ gu. -/
structure Rows (k n : Nat) where
  G : Fin k → Fin n → Rat
  gl : Fin k → Option Rat
  gu : Fin k → Option Rat

/-- Stack two vectors: entries 0 … m−1 from `a`, entries m … m+k−1 from `b`. -/
def app {q : Nat} {α : Type} (a : Fin m → α) (b : Fin q → α) : Fin (m + q) → α :=
  fun i => Fin.addCases (motive := fun _ => α) a b i

@[simp] theorem app_left {q : Nat} {α : Type} (a : Fin m → α) (b : Fin q → α) (i : Fin m) :
    app a b (Fin.castAdd q i) = a i := by simp [app]
@[simp] theorem app_right {q : Nat} {α : Type} (a : Fin m → α) (b : Fin q → α) (r : Fin q) :
    app a b (Fin.natAdd m r) = b r := by simp [app]

/-- The augmented LP: the rows of `R` appended below those of `P`. -/
def LP.extend {q : Nat} (P : LP m n) (R : Rows q n) : LP (m + q) n :=
  { A := app P.A R.G, c := P.c, c0 := P.c0, xl := P.xl, xu := P.xu,
    rl := app P.rl R.gl, ru := app P.ru R.gu }

/-! # New: points, rows, the tie to the concrete LP -/

abbrev Pt (n : Nat) := Fin n → Rat

/-- `RowsHold R x`: every appended row holds at `x`.  A cut `a·x ≥ b` is a row with
`G = a`, `gl = some b`, `gu = none`. -/
def RowsHold {q : Nat} (R : Rows q n) (x : Pt n) : Prop :=
  ∀ r, (∀ l, R.gl r = some l → l ≤ dot (R.G r) x) ∧ (∀ u, R.gu r = some u → dot (R.G r) x ≤ u)

/-- Appending rows intersects the feasible set with the rows (the tie to the LP). -/
theorem extend_feasible {q : Nat} (P : LP m n) (R : Rows q n) (x : Pt n) :
    Feasible (P.extend R) x ↔ Feasible P x ∧ RowsHold R x := by
  constructor
  · rintro ⟨hc, hr⟩
    refine ⟨⟨hc, fun i => ?_⟩, fun r => ?_⟩
    · have := hr (Fin.castAdd q i); simpa [LP.extend] using this
    · have := hr (Fin.natAdd m r); simpa [LP.extend] using this
  · rintro ⟨⟨hc, hr⟩, hR⟩
    refine ⟨hc, fun i => ?_⟩
    induction i using Fin.addCases with
    | left i => simpa [LP.extend] using hr i
    | right r => simpa [LP.extend] using hR r

/-- The objective does not change when rows are appended. -/
theorem obj_extend {q : Nat} (P : LP m n) (R : Rows q n) (x : Pt n) :
    obj (P.extend R) x = obj P x := rfl

/-! # The abstract loop -/

/-- A run of the loop: `S k` is the feasible set of `P_k` and `Cut k` the conjunction of the
cuts appended in round `k`, so `P_{k+1} = P_k ∩ Cut k`. -/
def IsLoop (S : Nat → Pt n → Prop) (Cut : Nat → Pt n → Prop) : Prop :=
  ∀ k x, S (k + 1) x ↔ S k x ∧ Cut k x

/-- Every point of `P_k` is a point of `P₀`. -/
theorem loop_to0 {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut) :
    ∀ k x, S k x → S 0 x := by
  intro k
  induction k with
  | zero => intro x h; exact h
  | succ k ih => intro x h; exact ih x ((hL k x).1 h).1

/-- A family of LPs, each the one before with rows appended, is a run of the loop. -/
theorem loop_of_lps (mm qq : Nat → Nat) (P : (k : Nat) → LP (mm k) n)
    (R : (k : Nat) → Rows (qq k) n)
    (hstep : ∀ k x, Feasible (P (k + 1)) x ↔ Feasible ((P k).extend (R k)) x) :
    IsLoop (fun k => Feasible (P k)) (fun k => RowsHold (R k)) := by
  intro k x
  show Feasible (P (k + 1)) x ↔ Feasible (P k) x ∧ RowsHold (R k) x
  rw [hstep, extend_feasible]

/-! # C2 and C1 -/

/-- C2 (bounds computed once).  If every integer point of `P₀` lies in `B`, and each cut of
round `k` holds at every integer point of `P_k` that lies in `B`, then each cut holds at every
integer point of `P₀`, and for every `k` the integer points of `P_k` are those of `P₀`: one
`B`, computed from `P₀`, serves every round. -/
theorem C2_bounds_once {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut) (IsInt InB : Pt n → Prop)
    (hB : ∀ x, S 0 x → IsInt x → InB x)
    (hv : ∀ k x, S k x → IsInt x → InB x → Cut k x) :
    (∀ k x, S 0 x → IsInt x → Cut k x) ∧ (∀ k x, IsInt x → (S k x ↔ S 0 x)) := by
  have inv : ∀ k x, S 0 x → IsInt x → S k x := by
    intro k
    induction k with
    | zero => intro x h _; exact h
    | succ k ih =>
      intro x h hi
      exact (hL k x).2 ⟨ih x h hi, hv k x (ih x h hi) hi (hB x h hi)⟩
  exact ⟨fun k x h hi => hv k x (inv k x h hi) hi (hB x h hi),
    fun k x hi => ⟨fun h => loop_to0 hL k x h, fun h => inv k x h hi⟩⟩

/-- C1 (the invariant).  If every cut appended in round `k` holds at every integer point of
`P_k`, then for every `k` the integer points of `P_k` are exactly those of `P₀`. -/
theorem C1_invariant {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut) (IsInt : Pt n → Prop)
    (hv : ∀ k x, S k x → IsInt x → Cut k x) :
    ∀ k x, IsInt x → (S k x ↔ S 0 x) :=
  (C2_bounds_once hL IsInt (fun _ => True) (fun _ _ _ => trivial)
    (fun k x h hi _ => hv k x h hi)).2

/-- C1 on concrete LPs: `P (k+1)` is `P k` with the rows `R k` appended (up to its feasible
set); if the rows of round `k` hold at every integer point of `P k`, the integer points of
`P k` are those of `P 0`. -/
theorem C1_lp (mm qq : Nat → Nat) (P : (k : Nat) → LP (mm k) n) (R : (k : Nat) → Rows (qq k) n)
    (hstep : ∀ k x, Feasible (P (k + 1)) x ↔ Feasible ((P k).extend (R k)) x)
    (IsInt : Pt n → Prop) (hv : ∀ k x, Feasible (P k) x → IsInt x → RowsHold (R k) x) :
    ∀ k x, IsInt x → (Feasible (P k) x ↔ Feasible (P 0) x) :=
  C1_invariant (loop_of_lps mm qq P R hstep) IsInt hv

/-! # C2b: bounds mixed per column, crossed bounds -/

/-- `x` lies within the (optional) column bounds `lo`, `up`. -/
def InOptBox (lo up : Fin n → Option Rat) (x : Pt n) : Prop :=
  ∀ j, (∀ a, lo j = some a → a ≤ x j) ∧ (∀ a, up j = some a → x j ≤ a)

/-- Per column, `B`'s bound when `pick j`, else `P₀`'s own. -/
def mix (pick : Fin n → Bool) (bB bP : Fin n → Option Rat) : Fin n → Option Rat :=
  fun j => if pick j then bB j else bP j

/-- C2b (mixed).  Taking for each column (even for each side separately) either `B`'s bound
or `P₀`'s own still contains every integer point of `P₀`. -/
theorem C2b_mixed (P : LP m n) (IsInt : Pt n → Prop) (bl bu : Fin n → Option Rat)
    (hB : ∀ x, Feasible P x → IsInt x → InOptBox bl bu x) (pickL pickU : Fin n → Bool) :
    ∀ x, Feasible P x → IsInt x → InOptBox (mix pickL bl P.xl) (mix pickU bu P.xu) x := by
  intro x hx hi j
  have hb := hB x hx hi j
  have hp := hx.1 j
  refine ⟨fun a ha => ?_, fun a ha => ?_⟩
  · unfold mix at ha; cases hpk : pickL j <;> simp [hpk] at ha
    · exact hp.1 a ha
    · exact hb.1 a ha
  · unfold mix at ha; cases hpk : pickU j <;> simp [hpk] at ha
    · exact hp.2 a ha
    · exact hb.2 a ha

/-- C2b (crossed).  If a pair of the mixed bounds is crossed (lower `a` > upper `b`), `P₀` has
no integer point.  With `pickL = pickU = true` this is the statement for `B` itself. -/
theorem C2b_crossed (P : LP m n) (IsInt : Pt n → Prop) (bl bu : Fin n → Option Rat)
    (hB : ∀ x, Feasible P x → IsInt x → InOptBox bl bu x) (pickL pickU : Fin n → Bool)
    (j : Fin n) (a b : Rat) (ha : mix pickL bl P.xl j = some a) (hb : mix pickU bu P.xu j = some b)
    (hab : b < a) : ∀ x, Feasible P x → ¬ IsInt x := by
  intro x hx hi
  have h := C2b_mixed P IsInt bl bu hB pickL pickU x hx hi j
  have h1 := h.1 a ha
  have h2 := h.2 b hb
  grind

/-! # Integer points of the examples -/

/-- `q` is an integer. -/
def IsIntQ (q : Rat) : Prop := ∃ z : Int, q = z

/-- Every coordinate of `x` is an integer (all columns are integer columns in the examples). -/
def IsIntPt (x : Pt n) : Prop := ∀ j, IsIntQ (x j)

theorem half_not_int : ¬ IsIntQ (1 / 2) := by
  rintro ⟨z, hz⟩
  have e : ((2 * z : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; rw [← hz]; grind
  have := Rat.intCast_inj.mp e
  omega

/-! # The example `exA`: min −x, x ≥ 0, 2x ≤ 1 (one integer column) -/

def exA : LP 1 1 :=
  { c := fun _ => -1, c0 := 0, A := fun _ _ => 2,
    xl := fun _ => some 0, xu := fun _ => none,
    rl := fun _ => none, ru := fun _ => some 1 }

def half : Pt 1 := fun _ => 1 / 2

theorem exA_obj (x : Pt 1) : obj exA x = -(x 0) := by
  unfold obj dot; rw [sumN_one]; simp [exA]; grind

theorem exA_feasible (x : Pt 1) : Feasible exA x ↔ 0 ≤ x 0 ∧ 2 * x 0 ≤ 1 := by
  constructor
  · intro hx
    have h1 := (hx.1 0).1 0 rfl
    have h2 := (hx.2 0).2 1 rfl
    unfold dot at h2; rw [sumN_one] at h2; simp [exA] at h2
    exact ⟨h1, h2⟩
  · rintro ⟨h1, h2⟩
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rw [fin1 j]; simp [exA] at hl; grind
    · simp [exA] at hu
    · simp [exA] at hl
    · unfold dot; rw [sumN_one]; simp [exA] at hu ⊢; grind

/-- The only integer point of `exA` is `x = 0`. -/
theorem exA_int (x : Pt 1) (hx : Feasible exA x) (hi : IsIntPt x) : x 0 = 0 := by
  rw [exA_feasible] at hx
  obtain ⟨z, hz⟩ := hi 0
  rw [hz] at hx ⊢
  have a : ((0 : Int) : Rat) ≤ (z : Rat) := by simpa using hx.1
  have b : ((2 * z : Int) : Rat) ≤ ((1 : Int) : Rat) := by push_cast; exact hx.2
  have a' := Rat.intCast_le_intCast.mp a
  have b' := Rat.intCast_le_intCast.mp b
  have : z = 0 := by omega
  rw [this]; rfl

/-- C2c (refuted).  "`B` contains every LP point of `P₀`" does not follow: for `exA`
(min −x, x ≥ 0, 2x ≤ 1, x integer) the integer-rounded `B = [⌈0⌉, ⌊1/2⌋] = [0, 0]` contains
every integer point, but the LP optimum `x = 1/2` lies outside it. -/
theorem C2c_refuted :
    (∀ x, Feasible exA x → IsIntPt x → InOptBox (fun _ => some 0) (fun _ => some 0) x) ∧
    Feasible exA half ∧ (∀ x, Feasible exA x → obj exA half ≤ obj exA x) ∧
    ¬ InOptBox (fun _ => some 0) (fun _ => some 0) half := by
  refine ⟨fun x hx hi j => ?_, ?_, fun x hx => ?_, fun h => ?_⟩
  · have := exA_int x hx hi
    rw [fin1 j]
    refine ⟨fun a ha => ?_, fun a ha => ?_⟩ <;> simp at ha <;> grind
  · rw [exA_feasible]; simp [half]; grind
  · rw [exA_feasible] at hx; rw [exA_obj, exA_obj]; simp [half]; grind
  · have := (h 0).2 0 rfl; simp [half] at this; grind

/-! # C3: the kept bound -/

/-- `keep b k = max(b₀ … b_k)`. -/
def keep (b : Nat → Rat) : Nat → Rat
  | 0 => b 0
  | k + 1 => max (keep b k) (b (k + 1))

/-- C3 (the bound, LP points).  If each `b_k` is at most the objective at every point of
`P_k` (a round that is not re-solved may set `b_k = b_{k−1}`, which keeps this true), then
`max(b₀ … b_k)` is at most the objective at every point of `P_k`.  Taken at `k`, this is also
the statement "round `k+1` thrown away, the loop returns `P_k` with `max(b₀ … b_k)`". -/
theorem C3_bound {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut) (f : Pt n → Rat)
    (b : Nat → Rat) (hb : ∀ k x, S k x → b k ≤ f x) :
    ∀ k x, S k x → keep b k ≤ f x := by
  intro k
  induction k with
  | zero => intro x h; exact hb 0 x h
  | succ k ih =>
    intro x h
    have h1 := ih x ((hL k x).1 h).1
    have h2 := hb (k + 1) x h
    simp only [keep]
    grind

/-- C3 (the bound, integer points of `P₀`).  With the cuts valid for the integer points
(the hypothesis of C1), `max(b₀ … b_k)` is at most the objective at every integer point of
`P₀`. -/
theorem C3_integer {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut) (IsInt : Pt n → Prop)
    (hv : ∀ k x, S k x → IsInt x → Cut k x) (f : Pt n → Rat)
    (b : Nat → Rat) (hb : ∀ k x, S k x → b k ≤ f x) :
    ∀ k x, S 0 x → IsInt x → keep b k ≤ f x := by
  intro k x h hi
  exact C3_bound hL f b hb k x ((C1_invariant hL IsInt hv k x hi).2 h)

/-- C3 (a thrown-away round).  If `b_{k+1}` bounds the objective over `P_{k+1}` only, it is
still a bound over every integer point of `P₀` (hence of `P_k`), given the cuts are valid for
the integer points. -/
theorem C3_thrown_round_integer {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut)
    (IsInt : Pt n → Prop) (hv : ∀ k x, S k x → IsInt x → Cut k x) (f : Pt n → Rat)
    (k : Nat) (bk1 : Rat) (hb : ∀ x, S (k + 1) x → bk1 ≤ f x) :
    ∀ x, S 0 x → IsInt x → bk1 ≤ f x := by
  intro x h hi
  exact hb x ((C1_invariant hL IsInt hv (k + 1) x hi).2 h)

/-- The cut `−x ≥ 0` (that is, `x ≤ 0`). -/
def cutA : Rows 1 1 := { G := fun _ _ => -1, gl := fun _ => some 0, gu := fun _ => none }

theorem cutA_holds (x : Pt 1) : RowsHold cutA x ↔ x 0 ≤ 0 := by
  constructor
  · intro h
    have := (h 0).1 0 rfl
    unfold dot at this; rw [sumN_one] at this; simp [cutA] at this; grind
  · intro h r
    refine ⟨fun l hl => ?_, fun u hu => ?_⟩
    · unfold dot; rw [sumN_one]; simp [cutA] at hl ⊢; grind
    · simp [cutA] at hu

/-- C3 (refuted: `b_{k+1}` over the LP points of `P_k`).  `P₀ = exA` (min −x, x ≥ 0,
2x ≤ 1), round 0 appends the cut `x ≤ 0` (valid at every integer point of `P₀`), so `P₁` is
`x = 0` and `b₁ = 0` is a true bound over `P₁`; `b₀ = −1/2` is one over `P₀`.  But at the LP
point `x = 1/2` of `P₀` the objective is `−1/2 < 0 = b₁` (and `= max(b₀, b₁)`): if round 1 is
thrown away and the loop returns `P₀`, `b₁` is not a bound over its LP points. -/
theorem C3_refuted :
    (∀ x, Feasible exA x → -1 / 2 ≤ obj exA x) ∧
    (∀ x, Feasible exA x → IsIntPt x → RowsHold cutA x) ∧
    (∀ x, Feasible (exA.extend cutA) x → (0 : Rat) ≤ obj (exA.extend cutA) x) ∧
    Feasible exA half ∧ obj exA half = -1 / 2 ∧ obj exA half < max (-1 / 2) 0 := by
  refine ⟨fun x hx => ?_, fun x hx hi => ?_, fun x hx => ?_, ?_, ?_, ?_⟩
  · rw [exA_feasible] at hx; rw [exA_obj]; grind
  · rw [cutA_holds, exA_int x hx hi]; grind
  · rw [extend_feasible, cutA_holds] at hx; rw [obj_extend, exA_obj]; grind
  · rw [exA_feasible]; simp [half]; grind
  · rw [exA_obj]; simp [half]; grind
  · rw [exA_obj]; simp [half]; grind

/-! # C4: infeasibility -/

/-- C4.  With the cuts valid for the integer points, if `P_k` has no point at all, `P₀` has no
integer point. -/
theorem C4_infeasible {S Cut : Nat → Pt n → Prop} (hL : IsLoop S Cut) (IsInt : Pt n → Prop)
    (hv : ∀ k x, S k x → IsInt x → Cut k x) (k : Nat) (hk : ∀ x, ¬ S k x) :
    ∀ x, S 0 x → ¬ IsInt x := by
  intro x h hi
  exact hk x ((C1_invariant hL IsInt hv k x hi).2 h)

/-- `exE`: 2x = 1, x free (one integer column), objective 0. -/
def exE : LP 1 1 :=
  { c := fun _ => 0, c0 := 0, A := fun _ _ => 2,
    xl := fun _ => none, xu := fun _ => none,
    rl := fun _ => some 1, ru := fun _ => some 1 }

/-- The cut `x ≥ 1`. -/
def cutE : Rows 1 1 := { G := fun _ _ => 1, gl := fun _ => some 1, gu := fun _ => none }

theorem exE_row (x : Pt 1) (hx : Feasible exE x) : 2 * x 0 = 1 := by
  have h1 := (hx.2 0).1 1 rfl
  have h2 := (hx.2 0).2 1 rfl
  unfold dot at h1 h2; rw [sumN_one] at h1 h2; simp [exE] at h1 h2; grind

/-- C4 (refuted: the converse "P_k empty ⇒ P₀ has no LP point").  `P₀ = exE` (2x = 1) has the
LP point `x = 1/2` and no integer point; the cut `x ≥ 1` holds (vacuously) at every integer
point of `P₀`, and `P₁ = P₀ + {x ≥ 1}` has no point at all. -/
theorem C4_converse_refuted :
    (∀ x, Feasible exE x → IsIntPt x → RowsHold cutE x) ∧
    (∀ x, ¬ Feasible (exE.extend cutE) x) ∧ Feasible exE half := by
  refine ⟨fun x hx hi => ?_, fun x hx => ?_, ?_⟩
  · exfalso
    have h := exE_row x hx
    obtain ⟨z, hz⟩ := hi 0
    rw [hz] at h
    have e : ((2 * z : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; exact h
    have := Rat.intCast_inj.mp e
    omega
  · rw [extend_feasible] at hx
    have h := exE_row x hx.1
    have c := (hx.2 0).1 1 rfl
    unfold dot at c; rw [sumN_one] at c; simp [cutE] at c; grind
  · refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · simp [exE] at hl
    · simp [exE] at hu
    · unfold dot; rw [sumN_one]; simp [exE, half] at hl ⊢; grind
    · unfold dot; rw [sumN_one]; simp [exE, half] at hu ⊢; grind

/-! # C5: a tighter B and the cut's violation -/

/-- The distance of the nonbasic column `j` from `B`'s bound on its side
(`side j = true`: upper, `u'_j − x_j`; `false`: lower, `x_j − l'_j`). -/
def dist (side : Fin p → Bool) (l' u' xs : Fin p → Rat) (j : Fin p) : Rat :=
  if side j then u' j - xs j else xs j - l' j

/-- C5.  One tableau row, `p` nonbasic columns; the cut is `Σ γ_j t_j ≥ 1`, `γ_j ≥ 0`, `t_j`
measured from `B`'s bound (`l'_j` or `u'_j`).  At the LP point each nonbasic column sits at its
own LP bound on that side (`xs_j = l_j` or `u_j`), and `B` is at least as tight there
(`l_j ≤ l'_j`, resp. `u'_j ≤ u_j`).  Then every `t_j ≤ 0`, `Σ γ_j t_j ≤ 0`, and the cut is
violated at the LP point by at least 1. -/
theorem C5_violated_by_one (p : Nat) (γ : Fin p → Rat) (hγ : ∀ j, 0 ≤ γ j)
    (side : Fin p → Bool) (l u l' u' xs : Fin p → Rat)
    (hat : ∀ j, xs j = if side j then u j else l j)
    (htight : ∀ j, (side j = false → l j ≤ l' j) ∧ (side j = true → u' j ≤ u j)) :
    (∀ j, dist side l' u' xs j ≤ 0) ∧
    sumN p (fun j => γ j * dist side l' u' xs j) ≤ 0 ∧
    1 - sumN p (fun j => γ j * dist side l' u' xs j) ≥ 1 := by
  have ht : ∀ j, dist side l' u' xs j ≤ 0 := by
    intro j
    have h1 := hat j
    have h2 := htight j
    unfold dist
    cases hs : side j <;> simp [hs] at h1 h2 ⊢ <;> grind
  have hs : sumN p (fun j => γ j * dist side l' u' xs j) ≤ 0 := by
    have := sumN_le p (fun j => γ j * dist side l' u' xs j) (fun _ => 0) (fun j => by
      have := Rat.mul_nonneg (hγ j) (show 0 ≤ -dist side l' u' xs j by have := ht j; grind)
      show γ j * dist side l' u' xs j ≤ 0
      grind)
    rw [sumN_zero] at this; exact this
  exact ⟨ht, hs, by grind⟩

/-- C5 needs "B at least as tight as the LP bounds": with one nonbasic column at its LP lower
bound `l = 0`, `γ = 1`, and a looser `l' = −1`, `t = 1` and `Σ γ t = 1`: the cut is not
violated at the LP point. -/
theorem C5_tight_needed :
    let side : Fin 1 → Bool := fun _ => false
    let l' : Fin 1 → Rat := fun _ => -1
    let xs : Fin 1 → Rat := fun _ => 0
    sumN 1 (fun j => (1 : Rat) * dist side l' l' xs j) = 1 := by
  simp only []
  rw [sumN_one]; simp [dist]; grind

/-! # C6: what a tighter B can cost -/

/-- Two-entry vectors. -/
def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j.val = 0 then a else b

/-- `exG`: columns `x` (0) and `y` (1), both integer; min `y`;
`−1 ≤ x ≤ 1`, `0 ≤ y ≤ 3`, `2x + y = 1`. -/
def exG : LP 1 2 :=
  { c := v2 0 1, c0 := 0, A := fun _ => v2 2 1,
    xl := fun j => some (v2 (-1) 0 j), xu := fun j => some (v2 1 3 j),
    rl := fun _ => some 1, ru := fun _ => some 1 }

theorem fin2 : ∀ j : Fin 2, j = 0 ∨ j = 1 := by decide

theorem exG_feasible (x : Pt 2) : Feasible exG x ↔
    (-1 ≤ x 0 ∧ x 0 ≤ 1) ∧ (0 ≤ x 1 ∧ x 1 ≤ 3) ∧ 2 * x 0 + x 1 = 1 := by
  constructor
  · intro hx
    have a1 := (hx.1 0).1 (-1) (by simp [exG, v2])
    have a2 := (hx.1 0).2 1 (by simp [exG, v2])
    have a3 := (hx.1 1).1 0 (by simp [exG, v2])
    have a4 := (hx.1 1).2 3 (by simp [exG, v2])
    have r1 := (hx.2 0).1 1 rfl
    have r2 := (hx.2 0).2 1 rfl
    unfold dot at r1 r2; rw [sumN_two] at r1 r2; simp [exG, v2] at r1 r2
    grind
  · rintro ⟨⟨a1, a2⟩, ⟨a3, a4⟩, e⟩
    refine ⟨fun j => ⟨fun l hl => ?_, fun u hu => ?_⟩, fun i => ⟨fun l hl => ?_, fun u hu => ?_⟩⟩
    · rcases fin2 j with rfl | rfl <;> simp [exG, v2] at hl <;> grind
    · rcases fin2 j with rfl | rfl <;> simp [exG, v2] at hu <;> grind
    · unfold dot; rw [sumN_two]; simp [exG, v2] at hl ⊢; grind
    · unfold dot; rw [sumN_two]; simp [exG, v2] at hu ⊢; grind

/-- The LP point `(x, y) = (1/2, 0)`. -/
def lpG : Pt 2 := v2 (1 / 2) 0

/-- `B`: `−1 ≤ x ≤ 0`, `1 ≤ y ≤ 3`. -/
def BlG : Fin 2 → Option Rat := fun j => some (v2 (-1) 1 j)
def BuG : Fin 2 → Option Rat := fun j => some (v2 0 3 j)

/-- The integer points of `exG` are `(0, 1)` and `(−1, 3)`; this lemma gives what is used. -/
theorem exG_int (x : Pt 2) (hx : Feasible exG x) (hi : IsIntPt x) :
    (-1 ≤ x 0 ∧ x 0 ≤ 0) ∧ (1 ≤ x 1 ∧ x 1 ≤ 3) := by
  rw [exG_feasible] at hx
  obtain ⟨z, hz⟩ := hi 0
  obtain ⟨w, hw⟩ := hi 1
  rw [hz, hw] at hx ⊢
  obtain ⟨⟨a1, _⟩, ⟨a3, a4⟩, e⟩ := hx
  have a1' : ((-1 : Int) : Rat) ≤ (z : Rat) := by simpa using a1
  have a3' : ((0 : Int) : Rat) ≤ (w : Rat) := by simpa using a3
  have a4' : (w : Rat) ≤ ((3 : Int) : Rat) := by simpa using a4
  have e' : ((2 * z + w : Int) : Rat) = ((1 : Int) : Rat) := by push_cast; exact e
  have b1 := Rat.intCast_le_intCast.mp a1'
  have b3 := Rat.intCast_le_intCast.mp a3'
  have b4 := Rat.intCast_le_intCast.mp a4'
  have be := Rat.intCast_inj.mp e'
  have g1 : z ≤ 0 := by omega
  have g2 : (1 : Int) ≤ w := by omega
  have g1' := Rat.intCast_le_intCast.mpr g1
  have g2' := Rat.intCast_le_intCast.mpr g2
  simp at g1' g2'
  exact ⟨⟨a1, g1'⟩, ⟨g2', a4⟩⟩

/-- C6.  In `exG` (min y; −1 ≤ x ≤ 1, 0 ≤ y ≤ 3, 2x + y = 1; x, y integer) the LP optimum is
`(1/2, 0)`, fractional in the basic column `x`; the tableau row is `x + (1/2)·y = 1/2`.
Measured from `y`'s own LP bound `0` (`y = 0 + t`), the right-hand side is
`1/2 − (1/2)·0 = 1/2`, not an integer: the row gives the cut `t ≥ 1`, i.e. `y ≥ 1`, valid at
every integer point and violated at the LP point.  Measured from the valid `B`
(`−1 ≤ x ≤ 0`, `1 ≤ y ≤ 3`, containing every integer point; `y = 1 + t'`) it is
`1/2 − (1/2)·1 = 0`, an integer: no cut, although the LP point lies outside `B`. -/
theorem C6_tighter_bounds_cost :
    Feasible exG lpG ∧ (∀ x, Feasible exG x → obj exG lpG ≤ obj exG x) ∧
    (∀ x, Feasible exG x → x 0 + (1 / 2) * x 1 = 1 / 2) ∧
    ¬ IsIntQ (lpG 0) ∧
    (∀ x, Feasible exG x → IsIntPt x → InOptBox BlG BuG x) ∧
    ¬ InOptBox BlG BuG lpG ∧
    ¬ IsIntQ (1 / 2 - (1 / 2) * 0) ∧ IsIntQ (1 / 2 - (1 / 2) * 1) ∧
    (∀ x, Feasible exG x → IsIntPt x → 1 ≤ x 1) ∧ ¬ (1 ≤ lpG 1) := by
  have objG : ∀ x : Pt 2, obj exG x = x 1 := by
    intro x; unfold obj dot; rw [sumN_two]; simp [exG, v2]; grind
  refine ⟨?_, fun x hx => ?_, fun x hx => ?_, ?_, fun x hx hi j => ?_, fun h => ?_, ?_, ?_,
    fun x hx hi => (exG_int x hx hi).2.1, ?_⟩
  · rw [exG_feasible]; simp [lpG, v2]; grind
  · rw [exG_feasible] at hx; rw [objG, objG]; simp [lpG, v2]; grind
  · rw [exG_feasible] at hx; grind
  · simp [lpG, v2]; exact half_not_int
  · have h := exG_int x hx hi
    rcases fin2 j with rfl | rfl <;>
      refine ⟨fun a ha => ?_, fun a ha => ?_⟩ <;> simp [BlG, BuG, v2] at ha <;> grind
  · have := (h 1).1 1 (by simp [BlG, v2]); simp [lpG, v2] at this; grind
  · have : (1 / 2 - (1 / 2) * 0 : Rat) = 1 / 2 := by grind
    rw [this]; exact half_not_int
  · exact ⟨0, by grind⟩
  · simp [lpG, v2]; grind

/-! # C7: the stall rule -/

def eps : Rat := 1 / 10000

/-- `max(1, |b|)`. -/
def scale (b : Rat) : Rat := max 1 (qabs b)

/-- The move into `b (i+1)` is small, measured against the bound after it. -/
def smallAfter (b : Nat → Rat) (i : Nat) : Prop := b (i + 1) - b i < eps * scale (b (i + 1))
/-- The move into `b (i+1)` is small, measured against the bound before it. -/
def smallBefore (b : Nat → Rat) (i : Nat) : Prop := b (i + 1) - b i < eps * scale (b i)

/-- Stop after the moves into `b (k+1)`, `b (k+2)`, `b (k+3)` are all small. -/
def stopAfter (b : Nat → Rat) (k : Nat) : Prop :=
  smallAfter b k ∧ smallAfter b (k + 1) ∧ smallAfter b (k + 2)
def stopBefore (b : Nat → Rat) (k : Nat) : Prop :=
  smallBefore b k ∧ smallBefore b (k + 1) ∧ smallBefore b (k + 2)

theorem scale_of_ge_one (q : Rat) (h : 1 ≤ q) : scale q = q := by
  unfold scale qabs
  have : ¬ q < 0 := by grind
  simp [this]; grind

/-- The example: `b_i = 1 + i/10000`. -/
def bEx (i : Nat) : Rat := 1 + (i : Rat) / 10000

/-- C7 (the readings can differ).  With `b_i = 1 + i/10000` (nondecreasing), each of the first
three moves is `1/10000`: below `ε·max(1, |b_after|) = (1 + i/10000)/10000` (so the "after"
reading stops after round 3), but not below `ε·max(1, |b_before|) = 1/10000` for the first
move (so the "before" reading does not). -/
theorem C7_readings_differ :
    (∀ i, bEx i ≤ bEx (i + 1)) ∧ stopAfter bEx 0 ∧ ¬ stopBefore bEx 0 := by
  refine ⟨fun i => ?_, ⟨?_, ?_, ?_⟩, fun h => ?_⟩
  · unfold bEx; push_cast; grind
  · unfold smallAfter bEx eps; simp
    rw [scale_of_ge_one _ (by grind)]; grind
  · unfold smallAfter bEx eps; simp
    rw [scale_of_ge_one _ (by grind)]; grind
  · unfold smallAfter bEx eps; simp
    rw [scale_of_ge_one _ (by grind)]; grind
  · have h1 := h.1
    unfold smallBefore bEx eps at h1; simp at h1
    rw [scale_of_ge_one _ (by grind)] at h1; grind

/-- C7 (the bound).  `|max(1,|b|) − max(1,|b'|)| ≤ |b − b'|`. -/
theorem C7_scale_lipschitz (b b' : Rat) : qabs (scale b - scale b') ≤ qabs (b - b') := by
  unfold scale qabs
  grind

/-- C7 (consequence).  The two readings' thresholds differ by at most `ε` times the move:
`|ε·max(1,|b'|) − ε·max(1,|b|)| ≤ ε·|b' − b|`.  So they can decide differently only when the
move `δ = b' − b` lies between the two thresholds, which are at most `ε·δ` apart. -/
theorem C7_threshold_gap (b b' : Rat) :
    qabs (eps * scale b' - eps * scale b) ≤ eps * qabs (b' - b) := by
  have h := C7_scale_lipschitz b' b
  unfold eps at *
  unfold qabs at *
  grind

/-- C7 (which reading is looser).  With `0 ≤ b ≤ b'` the "after" threshold is at least the
"before" one (the after-reading stops whenever the before-reading does); with `b ≤ b' ≤ 0`
it is the other way round. -/
theorem C7_direction (b b' : Rat) :
    (0 ≤ b → b ≤ b' → scale b ≤ scale b') ∧ (b ≤ b' → b' ≤ 0 → scale b' ≤ scale b) := by
  unfold scale qabs
  constructor <;> intros <;> grind

end CutLoopRounds

/-! ## Axioms -/

#print axioms CutLoopRounds.extend_feasible
#print axioms CutLoopRounds.C1_invariant
#print axioms CutLoopRounds.C1_lp
#print axioms CutLoopRounds.C2_bounds_once
#print axioms CutLoopRounds.C2b_mixed
#print axioms CutLoopRounds.C2b_crossed
#print axioms CutLoopRounds.C2c_refuted
#print axioms CutLoopRounds.C3_bound
#print axioms CutLoopRounds.C3_integer
#print axioms CutLoopRounds.C3_thrown_round_integer
#print axioms CutLoopRounds.C3_refuted
#print axioms CutLoopRounds.C4_infeasible
#print axioms CutLoopRounds.C4_converse_refuted
#print axioms CutLoopRounds.C5_violated_by_one
#print axioms CutLoopRounds.C5_tight_needed
#print axioms CutLoopRounds.C6_tighter_bounds_cost
#print axioms CutLoopRounds.C7_readings_differ
#print axioms CutLoopRounds.C7_scale_lipschitz
#print axioms CutLoopRounds.C7_threshold_gap
#print axioms CutLoopRounds.C7_direction
