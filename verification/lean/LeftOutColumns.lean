/-
  LeftOutColumns.lean: what a certificate of "infeasible" says that leaves columns out (SPECIFICATION-v0.2.md §4.3, §13.17;
  `CompiledLP.farkasCheck`, `Simplex.pastTheCertificate`). Repair of the findings
  `thePrimalSimplexFindsTheOptimumOfModel399` and `aModelWithAPointIsNotCalledInfeasible`.

  The check of a certificate leaves out a column whose multiplier is small beside the largest one, where the multiplier leans on
  a bound that the column does not have. What is left is no proof that the model has no point.

  C1  `left_out_columns_make_up_the_value`: with the columns of D left out and the value v = ρ − s, every point of the model has
      `Σ_{j∈D} p_j·x_j ≥ v`. The columns that were left out carry the whole value.
  C2  `no_point_within_the_reach`: so no point has all of them within r_j of 0 where `Σ_{j∈D} |p_j|·r_j < v`.
  C3  `what_a_short_point_misses`: a point at which the columns of D make up less than v misses the sides that the certificate
      leans on, by at least the difference, weighed with the multipliers. So a point that a tolerance lets through can do
      with a part of v; one that is a point of the model has all of it.
  With nothing left out the model has no point: `certificate_proves`, copied below.
  REFUTED
  R1  "a certificate with a column left out proves that there is no point": `x − y ≥ 1`, `(1 − d)·x − y ≤ −1`, x, y ≥ 0, with
      d = 2⁻³⁵ (2.9e-11 of the column's own terms): the value is 2, the multiplier of x is d and leans on an upper bound that
      x does not have, and `(2/d, 2/d − 1)` holds both rows exactly (`a_left_out_column_can_carry_the_value`).
  R2  "a point where they make up the value is a point of the model": it can miss a row that the certificate does not lean on
      (`the_value_made_up_is_not_enough`). So the package judges the whole basis that a run past the certificate ends at
      (`Simplex.holdsWithNoTolerance`), and not that sum.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles; nothing about the run that goes on past the
  certificate, its tolerances (chosen from measurements) or whether it finds a point where there is one; nothing about the
  check of a basis in twice the working precision, whose error is taken from its last corrections and not proven; not that the
  Swift code meets the hypotheses. That such a multiplier is within a tolerance of 0 is `R2_skipped_column` of DualProofs.lean.
  Self-contained, core Lean only, no imports. Sections 0 and 1 copied from SideRounding.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean LeftOutColumns.lean
-/

namespace LeftOutColumns

/-! # 0. Copied from SideRounding.lean -/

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

/-! # 1. Copied from SideRounding.lean: sides moved out, and a certificate over them -/

/-- A lower side moved out by `e`; a missing one stays missing. -/
def down (o : Option Rat) (e : Rat) : Option Rat := match o with | some l => some (l - e) | none => none

/-- An upper side moved out by `e`. -/
def up (o : Option Rat) (e : Rat) : Option Rat := match o with | some u => some (u + e) | none => none

/-- `lo ≤ s ≤ hi`, a missing bound asks for nothing. -/
def Within (lo hi : Option Rat) (s : Rat) : Prop := (∀ l, lo = some l → l ≤ s) ∧ (∀ u, hi = some u → s ≤ u)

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

/-! # C. Columns left out -/

/-- The largest part of the columns that are not in `D`; `none` is +∞. -/
def maxActWithout (D : Fin n → Bool) (p : Fin n → Rat) (lo hi : Fin n → Option Rat) : Option Rat :=
  optSum n (fun j => if D j = true then some 0 else top (p j) (lo j) (hi j))

/-- `Σ_{j ∈ D} p_j·x_j`. -/
def leftOut (D : Fin n → Bool) (p x : Fin n → Rat) : Rat := sumN n (fun j => if D j = true then p j * x j else 0)

/-- **C1.** The columns that a certificate leaves out make up its whole value at every point of the model. -/
theorem left_out_columns_make_up_the_value {A : Fin m → Fin n → Rat} {y : Fin m → Rat} {rl ru : Fin m → Option Rat}
    {lo hi : Fin n → Option Rat} {D : Fin n → Bool} {ρ s : Rat} (hr : rho y rl ru = some ρ)
    (hs : maxActWithout D (agg A y) lo hi = some s) (x : Fin n → Rat) (hx : ∀ j, Within (lo j) (hi j) (x j))
    (hrow : ∀ i, Within (rl i) (ru i) (dot (A i) x)) : ρ - s ≤ leftOut D (agg A y) x := by
  obtain ⟨g, hg, rfl⟩ := optSum_some hr
  obtain ⟨k, hk, rfl⟩ := optSum_some hs
  have h1 : sumN m g ≤ sumN m (fun i => y i * dot (A i) x) := sumN_le m _ _ (fun i => term_le (hg i) (hrow i))
  have h2 : sumN n (fun j => agg A y j * x j) ≤
      sumN n (fun j => k j + (if D j = true then agg A y j * x j else 0)) := by
    refine sumN_le n _ _ (fun j => ?_)
    have hj : (if D j = true then some 0 else top (agg A y j) (lo j) (hi j)) = some (k j) := hk j
    show agg A y j * x j ≤ k j + (if D j = true then agg A y j * x j else 0)
    by_cases h : D j = true
    · rw [ite_pos h] at hj
      rw [ite_pos h]
      have hv : (0 : Rat) = k j := Option.some.inj hj
      grind
    · rw [ite_neg h] at hj
      rw [ite_neg h]
      have hv := le_top hj (hx j)
      grind
  have h3 : sumN m (fun i => y i * dot (A i) x) = sumN n (fun j => agg A y j * x j) := sumN_exchange m n A y x
  have h4 : sumN n (fun j => k j + (if D j = true then agg A y j * x j else 0)) =
      sumN n k + sumN n (fun j => if D j = true then agg A y j * x j else 0) := sumN_add n k _
  show sumN m g - sumN n k ≤ sumN n (fun j => if D j = true then agg A y j * x j else 0)
  rw [h3] at h1
  rw [h4] at h2
  grind

/-- **C2.** No point of the model has every column that was left out within `r_j` of 0, where the multipliers times those
distances do not make up the value. -/
theorem no_point_within_the_reach {A : Fin m → Fin n → Rat} {y : Fin m → Rat} {rl ru : Fin m → Option Rat}
    {lo hi : Fin n → Option Rat} {D : Fin n → Bool} {ρ s : Rat} (hr : rho y rl ru = some ρ)
    (hs : maxActWithout D (agg A y) lo hi = some s) (r : Fin n → Rat)
    (hlt : sumN n (fun j => if D j = true then qabs (agg A y j) * r j else 0) < ρ - s) (x : Fin n → Rat)
    (hx : ∀ j, Within (lo j) (hi j) (x j)) (hnear : ∀ j, D j = true → qabs (x j) ≤ r j) :
    ¬ ∀ i, Within (rl i) (ru i) (dot (A i) x) := by
  intro hrow
  have h1 : ρ - s ≤ sumN n (fun j => if D j = true then agg A y j * x j else 0) :=
    left_out_columns_make_up_the_value hr hs x hx hrow
  have h2 : sumN n (fun j => if D j = true then agg A y j * x j else 0) ≤
      sumN n (fun j => if D j = true then qabs (agg A y j) * r j else 0) := by
    refine sumN_le n _ _ (fun j => ?_)
    show (if D j = true then agg A y j * x j else 0) ≤ (if D j = true then qabs (agg A y j) * r j else 0)
    by_cases h : D j = true
    · rw [ite_pos h, ite_pos h]
      have h3 := (le_qabs (agg A y j * x j)).1
      rw [qabs_mul] at h3
      have h4 := Rat.mul_le_mul_of_nonneg_left (hnear j h) (qabs_nonneg (agg A y j))
      grind
    · rw [ite_neg h, ite_neg h]
      exact Rat.le_refl
  grind

/-- **C3.** A point that misses row i by no more than e_i below and f_i above: what the columns that were left out do not make
up of the value is at most what the point misses the sides by that the certificate leans on, times their multipliers. -/
theorem what_a_short_point_misses {A : Fin m → Fin n → Rat} {y e f : Fin m → Rat} {rl ru : Fin m → Option Rat}
    {lo hi : Fin n → Option Rat} {D : Fin n → Bool} {ρ s : Rat} (hr : rho y rl ru = some ρ)
    (hs : maxActWithout D (agg A y) lo hi = some s) (x : Fin n → Rat) (hx : ∀ j, Within (lo j) (hi j) (x j))
    (hrow : ∀ i, Within (down (rl i) (e i)) (up (ru i) (f i)) (dot (A i) x)) :
    (ρ - s) - leftOut D (agg A y) x ≤ weigh y (fun i => side (y i) (e i) (f i)) := by
  have h := left_out_columns_make_up_the_value (moved_certificate_value (e := e) (f := f) hr) hs x hx hrow
  grind

/-! # Refuted -/

def v2 (a b : Rat) : Fin 2 → Rat := fun j => if j = 0 then a else b
def o2 (a b : Option Rat) : Fin 2 → Option Rat := fun j => if j = 0 then a else b
def r2 (a b : Fin 2 → Rat) : Fin 2 → Fin 2 → Rat := fun i => if i = 0 then a else b
/-- Column 0 is the one that is left out. -/
def first : Fin 2 → Bool := fun j => if j = 0 then true else false

/-- **R1, refuted: "a certificate with a column left out proves that the model has no point".** `x − y ≥ 1` and
`(1 − d)·x − y ≤ −1` over x, y ≥ 0 with d = 2⁻³⁵. The multipliers (1, −1) have the value 2 with column 0 left out; its own
multiplier is d > 0, so it leans on the upper bound that x does not have; and x = 2/d, y = 2/d − 1 holds both rows. -/
theorem a_left_out_column_can_carry_the_value :
    let d : Rat := 1 / 2 ^ 35
    let A := r2 (v2 1 (-1)) (v2 (1 - d) (-1))
    let x := v2 (2 / d) (2 / d - 1)
    rho (v2 1 (-1)) (o2 (some 1) none) (o2 none (some (-1))) = some 2 ∧
      maxActWithout first (agg A (v2 1 (-1))) (o2 (some 0) (some 0)) (o2 none none) = some 0 ∧
      agg A (v2 1 (-1)) 0 = d ∧ agg A (v2 1 (-1)) 1 = 0 ∧
      1 ≤ dot (A 0) x ∧ dot (A 1) x ≤ -1 ∧ 0 ≤ x 0 ∧ 0 ≤ x 1 := by decide +kernel

/-- **R2, refuted: "a point where the columns that were left out make up the value is a point of the model".** The rows of R1 and
`x ≤ 1` as a third one, on which the certificate does not lean: (2/d, 2/d − 1) makes up the value and misses that row. -/
theorem the_value_made_up_is_not_enough :
    let d : Rat := 1 / 2 ^ 35
    let A := r2 (v2 1 (-1)) (v2 (1 - d) (-1))
    let x := v2 (2 / d) (2 / d - 1)
    leftOut first (agg A (v2 1 (-1))) x = 2 ∧ ¬ dot (v2 1 0) x ≤ 1 := by decide +kernel

end LeftOutColumns

#print axioms LeftOutColumns.left_out_columns_make_up_the_value
#print axioms LeftOutColumns.no_point_within_the_reach
#print axioms LeftOutColumns.what_a_short_point_misses
#print axioms LeftOutColumns.a_left_out_column_can_carry_the_value
#print axioms LeftOutColumns.the_value_made_up_is_not_enough
