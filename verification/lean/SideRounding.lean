/-
  SideRounding.lean: what a proof of infeasibility may not call a violation (SPECIFICATION-v0.2.md §4.3, §13.17 items 80
  and 85; the engine's `certifyInfeasibility`, `Simplex.solveReduced`). Repair of the findings
  `theDefaultSearchFindsThePointOfAMaximisedModel`, `theEngineFindsThePointOfACancelledRow`,
  `theSearchWithoutM2FindsThePointOfAModelOfATrillion`, `theDefaultLPSolveAnswersTheModelWithACancelledSideAtAHundredth`.

  A model is typed in decimals and stored in doubles: every stored number is within `u = 2⁻⁵³` of the typed one, relatively.
  A Farkas certificate read with exact arithmetic on the stored numbers proves that the STORED model has no point. The model
  that was typed can have one, and the point misses a stored row by a few units in the last place of the row's terms.

  S1  `moved_sides`, `moved_certificate_value`: with the lower side of row i moved out by e_i and the upper one by f_i the
      certificate's value falls by `Σ|y_i|·(e_i or f_i, the side it leans on)` and by nothing else.
  S2  `moved_certificate_proves`: what is left is positive, so no point of the box has every row within its moved sides.
      `moved_certificate_is_a_certificate`: it proves the claim on the sides as given too, so a claim that passes is not weaker.
  S3  `typed_term`, `clamp`, `typed_point_is_near`: a point of the typed model, put into the stored box, holds stored row i
      within `(2u + u²)·T_i + u·|b_i|`, T_i the sum of the sizes of the row's terms at that point.
  S4  `floor_covers`: that is at most `4u·T_i` (for 5u ≤ 1), so at most the 4 units in the last place of T_i which
      `CompiledLP.roundingFloors` is (`last_place`). `typed_point_is_a_point_of_the_moved_rows` puts S3 and S4 together and
      `certificate_of_the_moved_rows_proves_the_typed_model` is what the engine may then say.
  S5  `a_moved_side_is_used_only_where_the_terms_are_as_large`: at a point that needs the moved side b_i, T_i is at least
      |b_i| but for e_i. So 4 units of |b_i| may be given at every point, whatever the engine's own point is.
  REFUTED
  R1  "an exact certificate proves that the model has no point": `1e-5·x + 79759·z = 159518.00002`, z = 2, x ≤ 2 holds
      exactly at (2, 2); on the stored numbers the row alone certifies (`exact_certificate_is_no_proof`).
  R2  "half a unit of the side is enough": the row of the finding of 2.7e9 is missed by 1.29 half units of its side
      at the only whole point it can have (`half_a_unit_is_not_enough`).
  R3  "the floor may be read on the reduced row": with z taken out the row of R1 is `1e-5·x = 2.0000006771e-5`, whose own 4
      units are 1.4e-20, and the point misses it by 6.8e-12 (`the_reduced_row_does_not_know_its_floor`).
  R4  "a certificate within the floors means that there is a point": it decides nothing, both can be
      (`a_weak_certificate_decides_nothing`). The engine has to run again on the moved sides.
  R5  "the floor at the engine's point is enough": a row whose terms are 0 there and 6e8 at the typed point
      (`the_floor_of_another_point_is_not_enough`). This is the limit of the check in the code.

  That an optimum over moved sides is a bound for the problem as given is `relaxed_minimum_bounds_true_minimum` of
  BoundShift.lean. Where the claims stop: exact arithmetic over Rat; that a stored number is within u of the typed one is a
  hypothesis; nothing about doubles; not that the Swift code meets the hypotheses.
  Self-contained, core Lean only, no imports; numbers by `decide +kernel`. Helpers of section 0 copied from RowTolerance.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean SideRounding.lean
-/

namespace SideRounding

/-! # 0. Copied from RowTolerance.lean -/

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

/-- Every `j : Fin (n+1)` is a `castSucc` or the last index. -/
theorem fin_cases_last {n : Nat} (j : Fin (n + 1)) :
    (∃ k : Fin n, j = k.castSucc) ∨ j = Fin.last n := by
  by_cases hj : j.val < n
  · exact Or.inl ⟨⟨j.val, hj⟩, Fin.ext rfl⟩
  · exact Or.inr (Fin.ext (by simp; omega))

theorem ite_pos {c : Prop} [Decidable c] {α : Type} {a b : α} (h : c) :
    (if c then a else b) = a := by simp [h]

theorem ite_neg {c : Prop} [Decidable c] {α : Type} {a b : α} (h : ¬ c) :
    (if c then a else b) = b := by simp [h]

/-- One term: a positive multiplier leans on the lower bound, a negative one on the upper
bound, a zero multiplier needs no bound; a needed bound that is missing gives no term. -/
def term (t : Rat) (lo hi : Option Rat) : Option Rat :=
  if 0 < t then (match lo with | some l => some (t * l) | none => none)
  else if t < 0 then (match hi with | some u => some (t * u) | none => none)
  else some 0

/-- Sum of two optional numbers, `none` if either is `none`. -/
def optAdd : Option Rat → Option Rat → Option Rat
  | some a, some b => some (a + b)
  | _, _ => none

/-- Sum of `n` optional terms, `none` as soon as one term is `none`. -/
def optSum : (n : Nat) → (Fin n → Option Rat) → Option Rat
  | 0, _ => some 0
  | n + 1, f => optAdd (optSum n (fun i => f i.castSucc)) (f (Fin.last n))

theorem optAdd_eq_some {a b : Option Rat} {s : Rat} :
    optAdd a b = some s ↔ ∃ x z, a = some x ∧ b = some z ∧ s = x + z := by
  cases a <;> cases b <;> simp [optAdd] <;> grind

theorem optSum_of_all : ∀ (n : Nat) (f : Fin n → Option Rat) (g : Fin n → Rat),
    (∀ j, f j = some (g j)) → optSum n f = some (sumN n g) := by
  intro n
  induction n with
  | zero => intro f g _; rfl
  | succ n ih =>
    intro f g h
    simp only [optSum, sumN]
    rw [ih (fun i => f i.castSucc) (fun i => g i.castSucc) (fun i => h i.castSucc),
      h (Fin.last n)]
    rfl

theorem optSum_isSome : ∀ (n : Nat) (f : Fin n → Option Rat) (s : Rat),
    optSum n f = some s → ∀ j, ∃ v, f j = some v := by
  intro n
  induction n with
  | zero => intro f s _ j; exact j.elim0
  | succ n ih =>
    intro f s h j
    simp only [optSum] at h
    obtain ⟨a, b, ha, hb, _⟩ := optAdd_eq_some.mp h
    rcases fin_cases_last j with ⟨k, rfl⟩ | rfl
    · exact ih (fun i => f i.castSucc) a ha k
    · exact ⟨b, hb⟩

/-- `optSum n f = some s` exactly when every term is present and `s` is their sum. -/
theorem optSum_some {n : Nat} {f : Fin n → Option Rat} {s : Rat} (h : optSum n f = some s) :
    ∃ g : Fin n → Rat, (∀ j, f j = some (g j)) ∧ s = sumN n g := by
  have hall := optSum_isSome n f s h
  have hg : ∀ j, f j = some ((f j).getD 0) := by
    intro j
    obtain ⟨v, hv⟩ := hall j
    rw [hv]; rfl
  refine ⟨fun j => (f j).getD 0, hg, ?_⟩
  have := optSum_of_all n f _ hg
  rw [h] at this
  exact Option.some.inj this

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (q : Rat) : 0 ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

/-- `p = Aᵀy`. -/
def agg (A : Fin m → Fin n → Rat) (y : Fin m → Rat) : Fin n → Rat :=
  fun j => sumN m (fun i => A i j * y i)

/-- `ρ = Σ_i (y_i⁺·rl_i − y_i⁻·ru_i)`; `none` as soon as a multiplier that is not zero leans on
a bound that is missing. -/
def rho (y : Fin m → Rat) (rl ru : Fin m → Option Rat) : Option Rat :=
  optSum m (fun i => term (y i) (rl i) (ru i))

/-- The largest value of `t·s` for `s` within the bounds; `none` is +∞. -/
def top (t : Rat) (lo hi : Option Rat) : Option Rat :=
  if 0 < t then (match hi with | some u => some (t * u) | none => none)
  else if t < 0 then (match lo with | some l => some (t * l) | none => none)
  else some 0

/-- The largest activity of `p·x` over a box; `none` is +∞. -/
def maxAct (p : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  optSum n (fun j => top (p j) (lo j) (hi j))

theorem qabs_of_nonneg {q : Rat} (h : 0 ≤ q) : qabs q = q := by
  unfold qabs; exact ite_neg (by grind)

theorem qabs_of_nonpos {q : Rat} (h : q ≤ 0) : qabs q = -q := by
  unfold qabs
  by_cases h1 : q < 0
  · exact ite_pos h1
  · rw [ite_neg h1]; grind

theorem qabs_neg (q : Rat) : qabs (-q) = qabs q := by
  rcases (show 0 ≤ q ∨ q ≤ 0 by grind) with h | h
  · rw [qabs_of_nonneg h, qabs_of_nonpos (show -q ≤ 0 by grind)]; grind
  · rw [qabs_of_nonpos h, qabs_of_nonneg (show 0 ≤ -q by grind)]

theorem le_qabs (q : Rat) : q ≤ qabs q ∧ -q ≤ qabs q := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

theorem qabs_le {q b : Rat} (h1 : q ≤ b) (h2 : -q ≤ b) : qabs q ≤ b := by
  unfold qabs; by_cases h : q < 0 <;> simp [h] <;> grind

theorem qabs_add_le (a b : Rat) : qabs (a + b) ≤ qabs a + qabs b := by
  have h1 := le_qabs a
  have h2 := le_qabs b
  exact qabs_le (by grind) (by grind)

theorem qabs_mul (a b : Rat) : qabs (a * b) = qabs a * qabs b := by
  rcases (show 0 ≤ a ∨ a ≤ 0 by grind) with ha | ha <;>
    rcases (show 0 ≤ b ∨ b ≤ 0 by grind) with hb | hb
  · rw [qabs_of_nonneg ha, qabs_of_nonneg hb, qabs_of_nonneg (Rat.mul_nonneg ha hb)]
  · have := Rat.mul_nonneg ha (show 0 ≤ -b by grind)
    rw [qabs_of_nonneg ha, qabs_of_nonpos hb, qabs_of_nonpos (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) hb
    rw [qabs_of_nonpos ha, qabs_of_nonneg hb, qabs_of_nonpos (by grind)]; grind
  · have := Rat.mul_nonneg (show 0 ≤ -a by grind) (show 0 ≤ -b by grind)
    rw [qabs_of_nonpos ha, qabs_of_nonpos hb, qabs_of_nonneg (by grind)]; grind

theorem qabs_sumN_le : ∀ (n : Nat) (f : Fin n → Rat), qabs (sumN n f) ≤ sumN n (fun j => qabs (f j)) := by
  intro n
  induction n with
  | zero => intro f; simp only [sumN]; rw [qabs_of_nonneg (by grind)]; grind
  | succ n ih =>
    intro f
    simp only [sumN]
    have h1 := ih (fun i => f i.castSucc)
    have h2 := qabs_add_le (sumN n (fun i => f i.castSucc)) (f (Fin.last n))
    grind

/-- `Σ_j |p_j|·w_j`. -/
def weigh (p w : Fin n → Rat) : Rat := sumN n (fun j => qabs (p j) * w j)

/-! # S1, S2. A certificate over moved sides -/

/-- A lower side moved out by `e`; a missing one stays missing. -/
def down (o : Option Rat) (e : Rat) : Option Rat := match o with | some l => some (l - e) | none => none

/-- An upper side moved out by `e`. -/
def up (o : Option Rat) (e : Rat) : Option Rat := match o with | some u => some (u + e) | none => none

/-- `lo ≤ s ≤ hi`, a missing bound asks for nothing. -/
def Within (lo hi : Option Rat) (s : Rat) : Prop := (∀ l, lo = some l → l ≤ s) ∧ (∀ u, hi = some u → s ≤ u)

/-- **S1.** The row within `e` of its lower and `f` of its upper side is the row between the moved sides. -/
theorem moved_sides (lo hi : Option Rat) (e f s : Rat) :
    Within (down lo e) (up hi f) s ↔ (∀ l, lo = some l → l - e ≤ s) ∧ (∀ u, hi = some u → s ≤ u + f) := by
  unfold Within
  cases lo <;> cases hi <;> simp [down, up]

/-- What the side that a multiplier `t` leans on is moved by. -/
def side (t e f : Rat) : Rat := if 0 < t then e else f

theorem term_moved {t e f v : Rat} {lo hi : Option Rat} (h : term t lo hi = some v) :
    term t (down lo e) (up hi f) = some (v - qabs t * side t e f) := by
  unfold term at h ⊢
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h ⊢
    cases lo with
    | none => cases h
    | some l =>
      have hv : t * l = v := Option.some.inj h
      simp only [down]
      unfold side
      rw [ite_pos h1, qabs_of_nonneg (show 0 ≤ t by grind)]
      congr 1; grind
  · rw [ite_neg h1] at h ⊢
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h ⊢
      cases hi with
      | none => cases h
      | some w =>
        have hv : t * w = v := Option.some.inj h
        simp only [up]
        unfold side
        rw [ite_neg h1, qabs_of_nonpos (show t ≤ 0 by grind)]
        congr 1; grind
    · rw [ite_neg h2] at h ⊢
      have hv : (0 : Rat) = v := Option.some.inj h
      have h3 : t = 0 := by grind
      subst h3
      rw [qabs_of_nonneg (by grind)]
      congr 1; grind

/-- **S1.** The sum of the sides that a certificate leans on falls by `Σ|y_i|` times what those sides were moved by. -/
theorem moved_certificate_value {y e f : Fin m → Rat} {rl ru : Fin m → Option Rat} {ρ : Rat}
    (h : rho y rl ru = some ρ) :
    rho y (fun i => down (rl i) (e i)) (fun i => up (ru i) (f i)) =
      some (ρ - weigh y (fun i => side (y i) (e i) (f i))) := by
  obtain ⟨g, hg, rfl⟩ := optSum_some h
  have h1 := optSum_of_all m (fun i => term (y i) (down (rl i) (e i)) (up (ru i) (f i)))
    (fun i => g i + (-1) * (qabs (y i) * side (y i) (e i) (f i))) (by
      intro i
      show term (y i) (down (rl i) (e i)) (up (ru i) (f i)) = _
      rw [term_moved (hg i)]; congr 1; grind)
  unfold rho
  rw [h1, sumN_add, sumN_mul]
  unfold weigh
  congr 1; grind

/-- One row between its sides, times its multiplier. -/
theorem term_le {t s v : Rat} {lo hi : Option Rat} (h : term t lo hi = some v) (hx : Within lo hi s) : v ≤ t * s := by
  unfold term at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases lo with
    | none => cases h
    | some l =>
      have hv : t * l = v := Option.some.inj h
      have := Rat.mul_le_mul_of_nonneg_left (hx.1 l rfl) (show 0 ≤ t by grind)
      grind
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases hi with
      | none => cases h
      | some w =>
        have hv : t * w = v := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hx.2 w rfl) (show 0 ≤ -t by grind)
        grind
    · rw [ite_neg h2] at h
      have hv : (0 : Rat) = v := Option.some.inj h
      have h3 : t = 0 := by grind
      subst h3; grind

/-- One column within its bounds, times its part of the certificate. -/
theorem le_top {t s v : Rat} {lo hi : Option Rat} (h : top t lo hi = some v) (hx : Within lo hi s) : t * s ≤ v := by
  unfold top at h
  by_cases h1 : 0 < t
  · rw [ite_pos h1] at h
    cases hi with
    | none => cases h
    | some w =>
      have hv : t * w = v := Option.some.inj h
      have := Rat.mul_le_mul_of_nonneg_left (hx.2 w rfl) (show 0 ≤ t by grind)
      grind
  · rw [ite_neg h1] at h
    by_cases h2 : t < 0
    · rw [ite_pos h2] at h
      cases lo with
      | none => cases h
      | some l =>
        have hv : t * l = v := Option.some.inj h
        have := Rat.mul_le_mul_of_nonneg_left (hx.1 l rfl) (show 0 ≤ -t by grind)
        grind
    · rw [ite_neg h2] at h
      have hv : (0 : Rat) = v := Option.some.inj h
      have h3 : t = 0 := by grind
      subst h3; grind

/-- The certificate as the engine reads it: the columns' largest part `s` is below the rows' sum `ρ`. -/
theorem certificate_proves {A : Fin m → Fin n → Rat} {y : Fin m → Rat} {rl ru : Fin m → Option Rat}
    {lo hi : Fin n → Option Rat} {ρ s : Rat} (hr : rho y rl ru = some ρ) (hs : maxAct (agg A y) lo hi = some s)
    (hlt : s < ρ) (x : Fin n → Rat) (hx : ∀ j, Within (lo j) (hi j) (x j)) :
    ¬ ∀ i, Within (rl i) (ru i) (dot (A i) x) := by
  intro hrow
  obtain ⟨g, hg, rfl⟩ := optSum_some hr
  obtain ⟨k, hk, rfl⟩ := optSum_some hs
  have h1 := sumN_le m _ _ (fun i => term_le (hg i) (hrow i))
  have h2 := sumN_le n _ _ (fun j => le_top (hk j) (hx j))
  have h3 := sumN_exchange m n A y x
  unfold dot at h1
  unfold agg at h2
  grind

/-- **S2.** What is left of the value after the sides have been moved out is positive: no point of the box holds
every row between its moved sides. -/
theorem moved_certificate_proves {A : Fin m → Fin n → Rat} {y e f : Fin m → Rat} {rl ru : Fin m → Option Rat}
    {lo hi : Fin n → Option Rat} {ρ s : Rat} (hr : rho y rl ru = some ρ) (hs : maxAct (agg A y) lo hi = some s)
    (hlt : s < ρ - weigh y (fun i => side (y i) (e i) (f i))) (x : Fin n → Rat) (hx : ∀ j, Within (lo j) (hi j) (x j)) :
    ¬ ∀ i, Within (down (rl i) (e i)) (up (ru i) (f i)) (dot (A i) x) :=
  certificate_proves (moved_certificate_value hr) hs hlt x hx

theorem weigh_nonneg {y e : Fin m → Rat} (he : ∀ i, 0 ≤ e i) : 0 ≤ weigh y e := by
  have h := sumN_le m (fun _ => 0) (fun i => qabs (y i) * e i) (fun i => Rat.mul_nonneg (qabs_nonneg _) (he i))
  rw [sumN_zero] at h
  exact h

/-- **S2.** A claim that passes with the sides moved out passes on the sides as given. -/
theorem moved_certificate_is_a_certificate {y e f : Fin m → Rat} {ρ s : Rat} (he : ∀ i, 0 ≤ e i) (hf : ∀ i, 0 ≤ f i)
    (hlt : s < ρ - weigh y (fun i => side (y i) (e i) (f i))) : s < ρ := by
  have := weigh_nonneg (y := y) (e := fun i => side (y i) (e i) (f i)) (by
    intro i; show 0 ≤ side (y i) (e i) (f i); unfold side; by_cases h : 0 < y i <;> simp [h, he i, hf i])
  grind

/-! # S3. The typed model and the stored one -/

/-- The stored number `p` is within `u` of the typed number `q`, relatively. -/
def Near (u p q : Rat) : Prop := qabs (p - q) ≤ u * qabs p

instance (u p q : Rat) : Decidable (Near u p q) := by unfold Near; infer_instance

/-- The same for a bound that can be missing, missing in both or in none. -/
def NearO (u : Rat) (o o' : Option Rat) : Prop :=
  match o, o' with
  | some p, some q => Near u p q
  | none, none => True
  | _, _ => False

/-- `Σ_j |a_j·x_j|`. -/
def terms (a x : Fin n → Rat) : Rat := sumN n (fun j => qabs (a j * x j))

theorem terms_nonneg (a x : Fin n → Rat) : 0 ≤ terms a x := by
  have h := sumN_le n (fun _ => 0) (fun j => qabs (a j * x j)) (fun j => qabs_nonneg _)
  rw [sumN_zero] at h
  exact h

theorem dot_le_terms (a x : Fin n → Rat) : qabs (dot a x) ≤ terms a x := qabs_sumN_le n _

/-- **S3, one term.** The coefficient within `u` and the value moved by at most `u` of itself: the term moves by at most
`2u + u²` of itself. -/
theorem typed_term {a a' x z u : Rat} (hu : 0 ≤ u) (ha : Near u a a') (hx : qabs (x - z) ≤ u * qabs z) :
    qabs (a * z - a' * x) ≤ (2 * u + u * u) * qabs (a * z) := by
  unfold Near at ha
  have e : a * z - a' * x = a * (z - x) + (a - a') * x := by grind
  have h1 := qabs_add_le (a * (z - x)) ((a - a') * x)
  rw [qabs_mul, qabs_mul] at h1
  have h2 : qabs (z - x) = qabs (x - z) := by rw [← qabs_neg]; congr 1; grind
  have h3 : qabs x ≤ (1 + u) * qabs z := by
    have := qabs_add_le z (x - z)
    have e2 : z + (x - z) = x := by grind
    rw [e2] at this; grind
  have h4 := Rat.mul_le_mul_of_nonneg_left hx (qabs_nonneg a)
  have h5 := Rat.mul_le_mul_of_nonneg_left h3 (qabs_nonneg (a - a'))
  have h6 := Rat.mul_le_mul_of_nonneg_left ha (show 0 ≤ (1 + u) * qabs z from
    Rat.mul_nonneg (by grind) (qabs_nonneg z))
  rw [e, qabs_mul a z]
  rw [h2] at h1
  grind

/-- **S3, the row.** Its activity on the stored numbers at the stored point is within `(2u + u²)·T` of the typed row's. -/
theorem typed_activity {a a' x z : Fin n → Rat} {u : Rat} (hu : 0 ≤ u) (ha : ∀ j, Near u (a j) (a' j))
    (hx : ∀ j, qabs (x j - z j) ≤ u * qabs (z j)) :
    dot a z ≤ dot a' x + (2 * u + u * u) * terms a z ∧ dot a' x ≤ dot a z + (2 * u + u * u) * terms a z := by
  have h : ∀ j, a j * z j ≤ a' j * x j + (2 * u + u * u) * qabs (a j * z j) ∧
      a' j * x j ≤ a j * z j + (2 * u + u * u) * qabs (a j * z j) := by
    intro j
    have h1 := typed_term hu (ha j) (hx j)
    have h2 := le_qabs (a j * z j - a' j * x j)
    constructor <;> grind
  have h1 := sumN_le n _ _ (fun j => (h j).1)
  have h2 := sumN_le n _ _ (fun j => (h j).2)
  rw [sumN_add, sumN_mul] at h1 h2
  exact ⟨h1, h2⟩

/-- **S3, the box.** A value within the typed bounds is within `u` of itself of a value within the stored ones. -/
theorem clamp {lo hi lo' hi' : Option Rat} {u x : Rat} (hu : 0 ≤ u) (hl : NearO u lo lo') (hh : NearO u hi hi')
    (hb : ∀ l h, lo = some l → hi = some h → l ≤ h) (hx : Within lo' hi' x) :
    ∃ z, Within lo hi z ∧ qabs (x - z) ≤ u * qabs z := by
  have same : qabs (x - x) ≤ u * qabs x := by
    rw [show x - x = 0 by grind, qabs_of_nonneg (by grind)]
    exact Rat.mul_nonneg hu (qabs_nonneg x)
  have below : ∀ l l', Near u l l' → l' ≤ x → x < l → qabs (x - l) ≤ u * qabs l := by
    intro l l' h h1 h2
    unfold Near at h
    have h3 := le_qabs (l - l')
    rw [qabs_of_nonpos (show x - l ≤ 0 by grind)]
    grind
  have above : ∀ h h', Near u h h' → x ≤ h' → h < x → qabs (x - h) ≤ u * qabs h := by
    intro h h' h0 h1 h2
    unfold Near at h0
    have h3 := le_qabs (h - h')
    rw [qabs_of_nonneg (show 0 ≤ x - h by grind)]
    grind
  cases lo with
  | none =>
    cases hi with
    | none => exact ⟨x, ⟨by simp, by simp⟩, same⟩
    | some h =>
      cases hi' with
      | none => exact hh.elim
      | some h' =>
        by_cases c : h < x
        · exact ⟨h, ⟨by simp, by simp⟩, above h h' hh (hx.2 h' rfl) c⟩
        · exact ⟨x, ⟨by simp, by intro w hw; have := Option.some.inj hw; grind⟩, same⟩
  | some l =>
    cases lo' with
    | none => exact hl.elim
    | some l' =>
      by_cases c : x < l
      · refine ⟨l, ⟨by intro w hw; have := Option.some.inj hw; grind, ?_⟩, below l l' hl (hx.1 l' rfl) c⟩
        intro w hw
        exact hb l w rfl hw
      · cases hi with
        | none => exact ⟨x, ⟨by intro w hw; have := Option.some.inj hw; grind, by simp⟩, same⟩
        | some h =>
          cases hi' with
          | none => exact hh.elim
          | some h' =>
            by_cases c2 : h < x
            · refine ⟨h, ⟨?_, by intro w hw; have := Option.some.inj hw; grind⟩, above h h' hh (hx.2 h' rfl) c2⟩
              intro w hw
              have := Option.some.inj hw
              have := hb l h rfl rfl
              grind
            · exact ⟨x, ⟨by intro w hw; have := Option.some.inj hw; grind,
                by intro w hw; have := Option.some.inj hw; grind⟩, same⟩

/-- A column at a time: the whole point put into the stored box. -/
theorem clamp_all {lo hi lo' hi' : Fin n → Option Rat} {u : Rat} {x : Fin n → Rat} (hu : 0 ≤ u)
    (hl : ∀ j, NearO u (lo j) (lo' j)) (hh : ∀ j, NearO u (hi j) (hi' j))
    (hb : ∀ j l h, lo j = some l → hi j = some h → l ≤ h) (hx : ∀ j, Within (lo' j) (hi' j) (x j)) :
    ∃ z : Fin n → Rat, (∀ j, Within (lo j) (hi j) (z j)) ∧ ∀ j, qabs (x j - z j) ≤ u * qabs (z j) := by
  have h : ∀ j, ∃ z, Within (lo j) (hi j) z ∧ qabs (x j - z) ≤ u * qabs z :=
    fun j => clamp hu (hl j) (hh j) (hb j) (hx j)
  exact ⟨fun j => Classical.choose (h j), fun j => (Classical.choose_spec (h j)).1,
    fun j => (Classical.choose_spec (h j)).2⟩

/-- **S3.** A typed upper side holds at the stored point within `(2u + u²)·T + u·|b|`. -/
theorem typed_point_is_near {a a' x z : Fin n → Rat} {b b' u : Rat} (hu : 0 ≤ u) (ha : ∀ j, Near u (a j) (a' j))
    (hb : Near u b b') (hx : ∀ j, qabs (x j - z j) ≤ u * qabs (z j)) (h : dot a' x ≤ b') :
    dot a z ≤ b + (2 * u + u * u) * terms a z + u * qabs b := by
  have h1 := (typed_activity hu ha hx).1
  unfold Near at hb
  have h2 := le_qabs (b - b')
  grind

/-! # S4. Four units in the last place of the terms cover it -/

/-- **S4.** `s` the activity, `T ≥ |s|` the size of the terms, `b` the side: the miss of S3 is at most `4u·T`. -/
theorem floor_covers {u T s b : Rat} (hu0 : 0 ≤ u) (hu : 5 * u ≤ 1) (hs : qabs s ≤ T)
    (h : s ≤ b + (2 * u + u * u) * T + u * qabs b) : s ≤ b + 4 * u * T := by
  have hs1 := le_qabs s
  have hT : 0 ≤ T := by grind
  have huT := Rat.mul_nonneg hu0 hT
  have huuT := Rat.mul_nonneg (show 0 ≤ 1 - u by grind) huT
  by_cases c : s ≤ b
  · grind
  · by_cases hb : 0 ≤ b
    · rw [qabs_of_nonneg hb] at h
      have h1 := Rat.mul_nonneg hu0 (show 0 ≤ T - b by grind)
      grind
    · rw [qabs_of_nonpos (by grind)] at h
      have h5 := Rat.mul_nonneg (show 0 ≤ 1 - 5 * u by grind) hT
      have key : -b ≤ (2 - u) * T := by
        apply Classical.byContradiction
        intro hk
        have h2 := Rat.mul_pos (show 0 < 1 - u by grind) (show 0 < -b - (2 - u) * T by grind)
        grind
      have h3 := Rat.mul_nonneg hu0 (show 0 ≤ (2 - u) * T + b by grind)
      grind

/-- **S4.** `T` is below `2⁵³` of its units in the last place, so `4u·T` with `u = 2⁻⁵³` is at most 4 units. -/
theorem last_place {T w : Rat} (h : T ≤ 2 ^ 53 * w) : 4 * (1 / 2 ^ 53) * T ≤ 4 * w := by
  have := Rat.mul_le_mul_of_nonneg_left h (show (0 : Rat) ≤ 4 * (1 / 2 ^ 53) by decide +kernel)
  have e : (4 * (1 / 2 ^ 53) : Rat) * (2 ^ 53 * w) = 4 * w := by
    have : (4 * (1 / 2 ^ 53) : Rat) * 2 ^ 53 = 4 := by decide +kernel
    grind
  grind

/-- **S3 and S4 together.** Stored numbers within `u` of the typed ones, 5u ≤ 1, a stored box that is not empty: a point of the
typed model gives a point of the stored box that holds every stored row within `4u` of the size of its terms there. -/
theorem typed_point_is_a_point_of_the_moved_rows {A A' : Fin m → Fin n → Rat} {rl ru rl' ru' : Fin m → Option Rat}
    {lo hi lo' hi' : Fin n → Option Rat} {u : Rat} (hu0 : 0 ≤ u) (hu : 5 * u ≤ 1) (hA : ∀ i j, Near u (A i j) (A' i j))
    (hrl : ∀ i, NearO u (rl i) (rl' i)) (hru : ∀ i, NearO u (ru i) (ru' i)) (hlo : ∀ j, NearO u (lo j) (lo' j))
    (hhi : ∀ j, NearO u (hi j) (hi' j)) (hb : ∀ j l h, lo j = some l → hi j = some h → l ≤ h) (x : Fin n → Rat)
    (hx : ∀ j, Within (lo' j) (hi' j) (x j)) (hr : ∀ i, Within (rl' i) (ru' i) (dot (A' i) x)) :
    ∃ z : Fin n → Rat, (∀ j, Within (lo j) (hi j) (z j)) ∧
      ∀ i, Within (down (rl i) (4 * u * terms (A i) z)) (up (ru i) (4 * u * terms (A i) z)) (dot (A i) z) := by
  obtain ⟨z, hz, hd⟩ := clamp_all hu0 hlo hhi hb hx
  refine ⟨z, hz, fun i => (moved_sides _ _ _ _ _).mpr ⟨?_, ?_⟩⟩
  · intro l hl
    have h1 := (typed_activity hu0 (hA i) hd).2
    have h2 := hrl i
    rw [hl] at h2
    cases hl' : rl' i with
    | none => rw [hl'] at h2; exact h2.elim
    | some l' =>
      rw [hl'] at h2
      have h3 := (hr i).1 l' hl'
      have h4 : Near u l l' := h2
      unfold Near at h4
      have h5 := le_qabs (l - l')
      have h6 := floor_covers (u := u) (T := terms (A i) z) (s := -dot (A i) z) (b := -l) hu0 hu
        (by rw [qabs_neg]; exact dot_le_terms _ _) (by rw [qabs_neg]; grind)
      grind
  · intro w hw
    have h2 := hru i
    rw [hw] at h2
    cases hw' : ru' i with
    | none => rw [hw'] at h2; exact h2.elim
    | some w' =>
      rw [hw'] at h2
      exact floor_covers hu0 hu (dot_le_terms _ _) (typed_point_is_near hu0 (hA i) h2 hd ((hr i).2 w' hw'))

theorem within_wider {lo hi : Option Rat} {t e f s : Rat} (he : t ≤ e) (hf : t ≤ f) (hs : Within (down lo t) (up hi t) s) :
    Within (down lo e) (up hi f) s := by
  rw [moved_sides] at hs ⊢
  exact ⟨fun l hl => by have := hs.1 l hl; grind, fun w hw => by have := hs.2 w hw; grind⟩

/-- **What the engine may say.** The certificate holds with the sides moved out by `e` and `f`, and those are no less than the
floor of row `i` at every point of the stored box that holds the rows within their floors: the TYPED model has no point.
R5 below: the floor at one point is not that for all. -/
theorem certificate_of_the_moved_rows_proves_the_typed_model {A A' : Fin m → Fin n → Rat}
    {rl ru rl' ru' : Fin m → Option Rat} {lo hi lo' hi' : Fin n → Option Rat} {u ρ s : Rat} {y e f : Fin m → Rat}
    (hu0 : 0 ≤ u) (hu : 5 * u ≤ 1) (hA : ∀ i j, Near u (A i j) (A' i j))
    (hrl : ∀ i, NearO u (rl i) (rl' i)) (hru : ∀ i, NearO u (ru i) (ru' i)) (hlo : ∀ j, NearO u (lo j) (lo' j))
    (hhi : ∀ j, NearO u (hi j) (hi' j)) (hb : ∀ j l h, lo j = some l → hi j = some h → l ≤ h)
    (hr : rho y rl ru = some ρ) (hs : maxAct (agg A y) lo hi = some s)
    (hlt : s < ρ - weigh y (fun i => side (y i) (e i) (f i)))
    (he : ∀ z : Fin n → Rat, (∀ j, Within (lo j) (hi j) (z j)) →
      (∀ i, Within (down (rl i) (4 * u * terms (A i) z)) (up (ru i) (4 * u * terms (A i) z)) (dot (A i) z)) →
      ∀ i, 4 * u * terms (A i) z ≤ e i ∧ 4 * u * terms (A i) z ≤ f i) :
    ¬ ∃ x : Fin n → Rat, (∀ j, Within (lo' j) (hi' j) (x j)) ∧ ∀ i, Within (rl' i) (ru' i) (dot (A' i) x) := by
  rintro ⟨x, hx, hrow⟩
  obtain ⟨z, hz, h⟩ := typed_point_is_a_point_of_the_moved_rows hu0 hu hA hrl hru hlo hhi hb x hx hrow
  exact moved_certificate_proves hr hs hlt z hz (fun i => within_wider (he z hz h i).1 (he z hz h i).2 (h i))

/-! # S5. The side's own size -/

/-- **S5.** A point past the side `b` and within the moved one, `T ≥ |s|` the size of the row's terms there: `|b| ≤ T + e`. The
lower side is the same of the row times −1. -/
theorem a_moved_side_is_used_only_where_the_terms_are_as_large {s b e T : Rat} (h1 : b ≤ s) (h2 : s ≤ b + e)
    (hT : qabs s ≤ T) : qabs b ≤ T + e := by
  have := le_qabs s
  exact qabs_le (by grind) (by grind)

/-! # Refuted -/

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j = 0 then a else b
def v3 (a b c : Rat) : Fin 3 → Rat := fun j => if j = 0 then a else if j = 1 then b else c

/-- The stored doubles of `1e-5` and `159518.00002`. -/
def cent5 : Rat := 5902958103587057 / 590295810358705651712
def side5 : Rat := 5480996745673819 / 34359738368

/-- **R1, refuted: "an exact certificate proves that the model has no point".** `1e-5·x + 79759·z = 159518.00002`, z = 2,
0 ≤ x ≤ 2: the stored numbers are within 2⁻⁵³ of the typed ones; the typed row holds exactly at (2, 2); the certificate with the
multiplier 1 has the positive value `side5 − (2·cent5 + 159518)`, 6.8e-12, on the stored numbers; and 4 units in the last place
of the side, 2⁻³³, are more than that. -/
theorem exact_certificate_is_no_proof :
    Near (1 / 2 ^ 53) cent5 (1 / 10 ^ 5) ∧ Near (1 / 2 ^ 53) side5 (15951800002 / 10 ^ 5) ∧
      dot (v2 (1 / 10 ^ 5) 79759) (v2 2 2) = 15951800002 / 10 ^ 5 ∧
      rho (fun _ : Fin 1 => 1) (fun _ => some side5) (fun _ => some side5) = some side5 ∧
      maxAct (agg (fun _ : Fin 1 => v2 cent5 79759) (fun _ => 1)) (fun j => some (v2 0 2 j)) (fun j => some (v2 2 2 j)) =
        some (2 * cent5 + 159518) ∧
      2 * cent5 + 159518 < side5 ∧ side5 - weigh (fun _ : Fin 1 => 1) (fun _ => 1 / 2 ^ 33) < 2 * cent5 + 159518 := by
  decide +kernel

/-- **R2, refuted: "half a unit in the last place of the side is enough".** The row of the finding's model on its stored numbers,
at the whole point it was made from: it is missed by more than half a unit, 2⁻²², and by less than 4 units, 2⁻¹⁹. -/
theorem half_a_unit_is_not_enough :
    let r := v3 (-5112370313170691 / 2251799813685248) (-1) (5516597829096139 / 2251799813685248)
    let b : Rat := 2842431268012573 / 1048576
    let x := v3 (-839289366) (-344979227) 187886176
    2 ^ 31 ≤ b ∧ b < 2 ^ 32 ∧ (1 : Rat) / 2 ^ 22 < dot r x - b ∧ dot r x - b < 1 / 2 ^ 19 := by decide +kernel

/-- **R3, refuted: "the floor may be read on the reduced row".** z = 2 taken out of the row of R1 leaves `cent5·x = side5 − 159518`
with terms between 2⁻¹⁶ and 2⁻¹⁵ at x = 2: 4 units in their last place are 2⁻⁶⁶, and the row is missed by more. The 4 units of the
row as given, 2⁻³³, are enough. -/
theorem the_reduced_row_does_not_know_its_floor :
    (1 : Rat) / 2 ^ 16 ≤ 2 * cent5 ∧ 2 * cent5 < 1 / 2 ^ 15 ∧
      1 / 2 ^ 66 < (side5 - 159518) - 2 * cent5 ∧ (side5 - 159518) - 2 * cent5 < 1 / 2 ^ 33 := by decide +kernel

/-- **R4, refuted: "a certificate within the floors means that there is a point".** The rows `x ≥ 1 + d`, `z ≥ g` over x, z ≤ 1,
each side known to e = 2⁻⁴⁰, d = 2⁻⁴¹. The first row certifies with the value d < e. With g = 1 the point (1, 1) holds both rows
within e; with g = 2 no point of the box does, by the second row. The weak certificate is the same in both. -/
theorem a_weak_certificate_decides_nothing :
    let e : Rat := 1 / 2 ^ 40
    let d : Rat := 1 / 2 ^ 41
    (1 : Rat) < 1 + d ∧ 1 + d - e < 1 ∧
      (1 + d - e ≤ 1 ∧ 1 - e ≤ (1 : Rat)) ∧ (∀ z : Rat, z ≤ 1 → ¬ 2 - e ≤ z) := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel, ?_⟩
  intro z hz h
  have : (1 : Rat) < 2 - 1 / 2 ^ 40 := by decide +kernel
  grind

/-- **R5, refuted: "the floor at the engine's point is enough".** `0.1·x − 0.3·z = 0`: at (0, 0) the terms and the side are 0, and so
is the floor. The typed row holds exactly at (3e9, 1e9), where the stored one is missed by 2.7e-8; 4 units of its terms there,
which are between 2²⁹ and 2³⁰, are 2⁻²¹ and cover it. -/
theorem the_floor_of_another_point_is_not_enough :
    let a := v2 (3602879701896397 / 36028797018963968) (-5404319552844595 / 18014398509481984)
    Near (1 / 2 ^ 53) (a 0) (1 / 10) ∧ Near (1 / 2 ^ 53) (a 1) (-3 / 10) ∧ terms a (v2 0 0) = 0 ∧
      dot (v2 (1 / 10) (-3 / 10)) (v2 (3 * 10 ^ 9) (10 ^ 9)) = 0 ∧
      1 / 10 ^ 8 < dot a (v2 (3 * 10 ^ 9) (10 ^ 9)) ∧ dot a (v2 (3 * 10 ^ 9) (10 ^ 9)) < 1 / 2 ^ 21 ∧
      2 ^ 29 ≤ terms a (v2 (3 * 10 ^ 9) (10 ^ 9)) ∧ terms a (v2 (3 * 10 ^ 9) (10 ^ 9)) < 2 ^ 30 := by decide +kernel

end SideRounding

#print axioms SideRounding.moved_sides
#print axioms SideRounding.moved_certificate_value
#print axioms SideRounding.moved_certificate_proves
#print axioms SideRounding.moved_certificate_is_a_certificate
#print axioms SideRounding.typed_term
#print axioms SideRounding.clamp
#print axioms SideRounding.typed_point_is_near
#print axioms SideRounding.floor_covers
#print axioms SideRounding.last_place
#print axioms SideRounding.typed_point_is_a_point_of_the_moved_rows
#print axioms SideRounding.certificate_of_the_moved_rows_proves_the_typed_model
#print axioms SideRounding.a_moved_side_is_used_only_where_the_terms_are_as_large
#print axioms SideRounding.exact_certificate_is_no_proof
#print axioms SideRounding.half_a_unit_is_not_enough
#print axioms SideRounding.the_reduced_row_does_not_know_its_floor
#print axioms SideRounding.a_weak_certificate_decides_nothing
#print axioms SideRounding.the_floor_of_another_point_is_not_enough
