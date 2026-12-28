/-
  OpenEnds.lean: the end that rule M1 works with where columns leave (mode `.reduceMILP`, `presolve: .reduce`), and the end
  that the engine gets for it (repair of the findings `thePrimalNodesFindThePointBehindLargeSidesToo`,
  `theReducedSearchFindsThePointOfSeed78427` and `behindLargeSidesNoAnswerIsLost`; SPECIFICATION-v0.2.md §7.3, §7.8).
  It closes the case that KnownEnds.lean leaves open: the last alternative of its H3, "or the end is the one the run worked
  with", which can be inside the model's.

  The setting.  A row was typed in decimals and is stored in doubles: every stored number lies within half a unit in its last
  place of the typed one.  Rule M1 computes the end p of a column from it, `(s - Σ b_j·l_j)/a`; the end that the typed numbers
  give is T.  Two measures of the distance are kept beside p:
    known   four units in the last place of the terms (KnownEnds.lean, S1): what the rules work with (`PlainEnd.known`);
    open    half a unit for each number that was rounded, what the run itself rounded, and what the ends it was read from are
            open by: what the engine is given room for (`PlainEnd.open`).
  Where (the largest entry of the column)·known is within the limit t the end stays as it was; elsewhere the run works with
  p moved out by known, and the engine gets p moved out by open.  Upper ends below; lower ones are their mirror images.

  Map: theorem → what it backs.
  * O1 `a_term_is_known_to`, O2 `a_row_of_typed_numbers_is_known_to`: the half units of the side, the entries and the bounds add
       up: what `Doubt.halves` and `halfUnits(…)` sum.  (The product of two half units is below what the sum is rounded up by.)
    O3 `the_end_as_computed_is_open_by`: with the half unit of the entry of the column itself, over |a|.  The stored entry may
       stand for the typed one behind a factor 1 + ε: ε is at most 2^-52, and the code multiplies the sum by more.
  * O4 `the_working_end_holds`: a value of the column that the typed model has is within the end that the run works with, or
       beyond it by no more than t in the units of a row.  So what a rule reads from such an end holds.
    O5 `the_engines_end_holds`: the same for the end that the engine gets.  No third case is left.
    O6 `the_engines_end_is_not_outside`: it is never outside the end that the run worked with, so a side that rule P2 freed stays
       implied (H1 of KnownEnds.lean).
  * O7 `one_value_is_near_every_point`: two ends that meet as computed, each open by o at most, are one value v to within o:
       every point has the column within o of v, and a row with the entry a misses by |a|·o at most.  So the column is fixed at
       v where (its largest entry)·o is within the feasibility tolerance, or o within four units in the last place of v, which
       every row that reads v is given for its rounding, and keeps both ends elsewhere.
  * O8 `an_inner_end_stays_behind_a_tighter_bound`: an end that was noted behind a bound says as much behind a tighter one.
  * O9 `a_column_put_on_its_end`: a rule that takes a column away and puts it on the end as computed: a row that held with the
       column at T holds with it at p once its side is moved out by |a|·o.  The code (`placedRounding(…)`) takes for T the end
       that the stored numbers give and for o what the run rounded, and not the typed end with what that is open by: a row
       that is tight there can be missed by the difference, because a search takes no point that misses a row by more than
       the feasibility tolerance.
    O10 `a_forced_column_is_near_its_end`: a forcing row takes its columns with it, each between the end that the run works with
       and the end as computed, so far in that the row is tight: a column is then outside its T by o at most, and inside it by
       no more than what the other columns of the row are outside theirs, over its entry (0 where they are not).
  * Refuted claims.
    R1 `the_rounding_of_the_run_is_not_enough`: "an end moved out by what the run rounded holds".  Seed 78427: the typed row
       `0.003·x3 - 7·x6 = -543899999.99325` holds at x3 = 9/4, x6 = 77700000, and the end written for x3 was 2.249995867411296.
    R2 `one_value_whatever_it_is_open_by_is_not_enough`: "two ends that meet are one value".  The same row with x6 fixed gives
       both ends of x3 there; behind the entry 1.5 of the next row that is 6e-6, sixty tolerances.
  * Not vacuous: `the_end_of_seed_78427_holds`: that end moved out by half a unit of the side, 2^-25, over the entry has 9/4.

  Where the claims stop: exact arithmetic over Rat; nothing about doubles: that a stored number is within half a unit of the
  typed one is a hypothesis (a number that the caller computed is taken as typed: one that is further off is covered for the
  rules, by the four units, and not for the engine), and so is that `known` and `open` are rounded up; nothing about an engine
  or its tolerance; what an end that is moved out is worth in the objective is its cost times what it was moved by (H5 of
  KnownEnds.lean), and no bound on that is claimed; nothing about the sides of the rows that are left; not that the Swift code
  meets the hypotheses.

  Self-contained; core Lean only, no imports.  Section 0 is copied from KnownEnds.lean.
  Check with:  ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean OpenEnds.lean
-/

namespace OpenEnds

/-! # 0. Sums and sizes (copied from KnownEnds.lean) -/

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

theorem sumN_neg (n : Nat) (f : Fin n → Rat) :
    sumN n (fun j => -(f j)) = -(sumN n f) := by
  have h := sumN_mul n (-1) f
  have e : (fun j => -(f j)) = (fun j => (-1) * f j) := by funext j; grind
  rw [e, h]; grind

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

theorem a_row_moves_by_at_most {n : Nat} (a x y e : Fin n → Rat) (h : ∀ j, (y j - x j).abs ≤ e j) :
    (dot a y - dot a x).abs ≤ sumN n (fun j => (a j).abs * e j) := by
  have hj : ∀ j, (a j * (y j - x j)).abs ≤ (a j).abs * e j := fun j => by
    rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_left (h j) (abs_nonneg' _)
  have h1 := sumN_le n (fun j => a j * (y j - x j)) _ (fun j => (abs_le_iff.1 (hj j)).2)
  have h2 := sumN_le n (fun j => -((a j).abs * e j)) _ (fun j => (abs_le_iff.1 (hj j)).1)
  rw [dot_sub_terms] at h1 h2
  rw [sumN_neg] at h2
  exact abs_le_iff.2 ⟨h2, h1⟩

theorem abs_pos_of_ne {a : Rat} (ha : a ≠ 0) : 0 < a.abs := by
  unfold Rat.abs; split <;> grind

/-! # 1. Half a unit for each number -/

theorem abs_add_le' (u v : Rat) : (u + v).abs ≤ u.abs + v.abs := by
  have hu := abs_le_iff.1 (Rat.le_refl (a := u.abs))
  have hv := abs_le_iff.1 (Rat.le_refl (a := v.abs))
  exact abs_le_iff.2 ⟨by grind, by grind⟩

theorem abs_neg' (u : Rat) : (-u).abs = u.abs := by
  rcases Rat.le_total (a := 0) (b := u) with h | h
  · rw [abs_of_nonneg' h, abs_of_nonpos' (by grind)]; grind
  · rw [abs_of_nonpos' h, abs_of_nonneg' (by grind)]

/-- **O1.** An entry within h and a bound within g of the typed ones: the term is within `h·|l| + |a|·g + h·g`. -/
theorem a_term_is_known_to (a a' l l' h g : Rat) (ha : (a' - a).abs ≤ h) (hl : (l' - l).abs ≤ g) :
    (a' * l' - a * l).abs ≤ h * l.abs + a.abs * g + h * g := by
  have e : a' * l' - a * l = ((a' - a) * l + a * (l' - l)) + (a' - a) * (l' - l) := by grind
  have h0 : 0 ≤ h := Rat.le_trans (abs_nonneg' _) ha
  have h1 : ((a' - a) * l).abs ≤ h * l.abs := by
    rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_right ha (abs_nonneg' l)
  have h2 : (a * (l' - l)).abs ≤ a.abs * g := by
    rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_left hl (abs_nonneg' a)
  have h3 : ((a' - a) * (l' - l)).abs ≤ h * g := by
    rw [abs_mul']
    exact Rat.le_trans (Rat.mul_le_mul_of_nonneg_right ha (abs_nonneg' _)) (Rat.mul_le_mul_of_nonneg_left hl h0)
  rw [e]
  have h4 := abs_add_le' ((a' - a) * l + a * (l' - l)) ((a' - a) * (l' - l))
  have h5 := abs_add_le' ((a' - a) * l) (a * (l' - l))
  grind

theorem sum_abs_le {n : Nat} (f e : Fin n → Rat) (h : ∀ j, (f j).abs ≤ e j) : (sumN n f).abs ≤ sumN n e := by
  have h1 := sumN_le n f e (fun j => (abs_le_iff.1 (h j)).2)
  have h2 := sumN_le n (fun j => -(e j)) f (fun j => (abs_le_iff.1 (h j)).1)
  rw [sumN_neg] at h2
  exact abs_le_iff.2 ⟨h2, h1⟩

/-- **O2.** The numerator of an end: the side within σ, the entry b_j within h_j and the bound l_j within g_j of the typed ones. -/
theorem a_row_of_typed_numbers_is_known_to {n : Nat} (b b' l l' h g : Fin n → Rat) (s s' σ : Rat)
    (hs : (s' - s).abs ≤ σ) (hb : ∀ j, (b' j - b j).abs ≤ h j) (hl : ∀ j, (l' j - l j).abs ≤ g j) :
    ((s' - dot b' l') - (s - dot b l)).abs ≤ σ + sumN n (fun j => h j * (l j).abs + (b j).abs * g j + h j * g j) := by
  have h1 := sum_abs_le (fun j => b' j * l' j - b j * l j) _ (fun j => a_term_is_known_to _ _ _ _ _ _ (hb j) (hl j))
  have e : sumN n (fun j => b' j * l' j - b j * l j) = dot b' l' - dot b l := by
    have e1 : (fun j => b' j * l' j - b j * l j) = (fun j => b' j * l' j + -(b j * l j)) := by funext j; grind
    rw [e1, sumN_add, sumN_neg]; unfold dot; grind
  rw [e] at h1
  have h2 := abs_le_iff.1 hs
  have h3 := abs_le_iff.1 h1
  exact abs_le_iff.2 ⟨by grind, by grind⟩

/-- **O3.** The end `p = N/a` over the stored numbers against `T = N'/a'` over the typed ones: numerators within D, entries within h.
The stored |a| is at most `(1 + ε)·|a'|`. -/
theorem the_end_as_computed_is_open_by (N N' a a' D h ε : Rat) (ha : a ≠ 0) (ha' : a' ≠ 0) (hN : (N' - N).abs ≤ D)
    (hh : (a' - a).abs ≤ h) (hε : a.abs ≤ (1 + ε) * a'.abs) :
    a.abs * (N / a - N' / a').abs ≤ (1 + ε) * (D + h * (N / a).abs) := by
  have e : a' * (N / a - N' / a') = (N - N') + (a' - a) * (N / a) := by
    have h1 : a' * (N' / a') = N' := by grind
    have h2 : a * (N / a) = N := by grind
    grind
  have h1 : a'.abs * (N / a - N' / a').abs ≤ D + h * (N / a).abs := by
    rw [← abs_mul', e]
    have h2 := abs_add_le' (N - N') ((a' - a) * (N / a))
    have h3 : ((a' - a) * (N / a)).abs ≤ h * (N / a).abs := by
      rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_right hh (abs_nonneg' _)
    have h4 : (N - N').abs = (N' - N).abs := by rw [← abs_neg']; congr 1; grind
    rw [h4] at h2
    grind
  have hp := abs_pos_of_ne ha'
  have hq := abs_pos_of_ne ha
  have hε' : 0 ≤ 1 + ε := by
    rcases Rat.le_total (a := 0) (b := 1 + ε) with h0 | h0
    · exact h0
    · have := Rat.mul_le_mul_of_nonneg_right h0 (Rat.le_of_lt hp)
      grind
  have h2 := Rat.mul_le_mul_of_nonneg_right hε (abs_nonneg' (N / a - N' / a'))
  have h3 := Rat.mul_le_mul_of_nonneg_left h1 hε'
  grind

/-! # 2. The end that the run works with, and the one that the engine gets -/

/-- The upper end that the run works with: `o` (p moved out by what the run rounded) where `g·k` is within the limit, else p moved out
by k, and never inside o. -/
def working (p o k g t : Rat) : Rat :=
  if g * k ≤ t then o else if o ≤ p + k then p + k else o

/-- The upper end that the engine gets: p as computed, or moved out by what the half units leave open, no further than w. -/
def engines (p u k g t w : Rat) : Rat :=
  if g * k ≤ t then p else if p + u ≤ w then p + u else w

theorem within_the_limit (x T p k g t a : Rat) (hk : (p - T).abs ≤ k) (hx : x ≤ T) (ha : a.abs ≤ g) (h : g * k ≤ t) :
    x ≤ p ∨ a.abs * (x - p) ≤ t := by
  have h1 := abs_le_iff.1 hk
  have hk0 : 0 ≤ k := Rat.le_trans (abs_nonneg' _) hk
  rcases Rat.le_total (a := x) (b := p) with hxp | hxp
  · exact Or.inl hxp
  · right
    have h2 : x - p ≤ k := by grind
    have h3 := Rat.mul_le_mul_of_nonneg_left h2 (abs_nonneg' a)
    have h4 := Rat.mul_le_mul_of_nonneg_right ha hk0
    exact Rat.le_trans h3 (Rat.le_trans h4 h)

/-- **O4.** A value `x ≤ T` of the column against the end that the run works with. -/
theorem the_working_end_holds (x T p o k g t a : Rat) (hk : (p - T).abs ≤ k) (hx : x ≤ T) (ha : a.abs ≤ g) (ho : p ≤ o) :
    x ≤ working p o k g t ∨ a.abs * (x - working p o k g t) ≤ t := by
  have h1 := abs_le_iff.1 hk
  by_cases h : g * k ≤ t
  · have e : working p o k g t = o := by unfold working; simp [h]
    rw [e]
    rcases within_the_limit x T p k g t a hk hx ha h with h2 | h2
    · left; grind
    · right
      have h3 := Rat.mul_le_mul_of_nonneg_left (show x - o ≤ x - p by grind) (abs_nonneg' a)
      exact Rat.le_trans h3 h2
  · left
    by_cases h' : o ≤ p + k
    · have e : working p o k g t = p + k := by unfold working; simp [h, h']
      rw [e]; grind
    · have e : working p o k g t = o := by unfold working; simp [h, h']
      rw [e]; grind

/-- **O5.** The same against the end that the engine gets, with both measures: nothing is left of the third case of H3. -/
theorem the_engines_end_holds (x T p o k u g t a : Rat) (hk : (p - T).abs ≤ k) (hu : (p - T).abs ≤ u) (hx : x ≤ T)
    (ha : a.abs ≤ g) (ho : p ≤ o) :
    x ≤ engines p u k g t (working p o k g t) ∨ a.abs * (x - engines p u k g t (working p o k g t)) ≤ t := by
  have h1 := abs_le_iff.1 hu
  by_cases h : g * k ≤ t
  · have e : engines p u k g t (working p o k g t) = p := by unfold engines; simp [h]
    rw [e]; exact within_the_limit x T p k g t a hk hx ha h
  · by_cases h' : p + u ≤ working p o k g t
    · have e : engines p u k g t (working p o k g t) = p + u := by unfold engines; simp [h, h']
      rw [e]; left; grind
    · have e : engines p u k g t (working p o k g t) = working p o k g t := by unfold engines; simp [h, h']
      rw [e]; exact the_working_end_holds x T p o k g t a hk hx ha ho

/-- **O6.** Never outside the end that the run worked with. -/
theorem the_engines_end_is_not_outside (p u k g t w : Rat) (hp : p ≤ w) : engines p u k g t w ≤ w := by
  by_cases h : g * k ≤ t
  · have e : engines p u k g t w = p := by unfold engines; simp [h]
    rw [e]; exact hp
  · by_cases h' : p + u ≤ w
    · have e : engines p u k g t w = p + u := by unfold engines; simp [h, h']
      rw [e]; exact h'
    · have e : engines p u k g t w = w := by unfold engines; simp [h, h']
      rw [e]; exact Rat.le_refl

/-! # 3. Two ends that meet, and an end that stays behind a tighter bound -/

/-- **O7.** The true ends are L and U, the computed ones l and u meet (`u ≤ l`), each is open by o at most, and v lies between them:
every point of the column is within o of v, and a row with the entry a misses by no more than ε where `g·o ≤ ε`. -/
theorem one_value_is_near_every_point (x L U l u o v g ε a : Rat) (hl : (l - L).abs ≤ o) (hu : (u - U).abs ≤ o)
    (h1 : L ≤ x) (h2 : x ≤ U) (hv1 : u ≤ v) (hv2 : v ≤ l) (ha : a.abs ≤ g) (hg : g * o ≤ ε) :
    (x - v).abs ≤ o ∧ (a * x - a * v).abs ≤ ε := by
  have h3 := abs_le_iff.1 hl
  have h4 := abs_le_iff.1 hu
  have h5 : (x - v).abs ≤ o := abs_le_iff.2 ⟨by grind, by grind⟩
  have ho : 0 ≤ o := Rat.le_trans (abs_nonneg' _) hl
  refine ⟨h5, ?_⟩
  rw [show a * x - a * v = a * (x - v) by grind, abs_mul']
  exact Rat.le_trans (Rat.mul_le_mul_of_nonneg_left h5 (abs_nonneg' a))
    (Rat.le_trans (Rat.mul_le_mul_of_nonneg_right ha ho) hg)

/-- **O8.** An end p that is open by o, behind a bound e that holds and is not inside p: a point is within both. -/
theorem an_inner_end_stays_behind_a_tighter_bound (x T p o e : Rat) (ho : (p - T).abs ≤ o) (hx : x ≤ T) (he : x ≤ e) :
    x ≤ p + o ∧ x ≤ e := by
  have h1 := abs_le_iff.1 ho
  exact ⟨by grind, he⟩

/-! # 4. Refuted claims, and one case in numbers -/

/-- **O9.** The column stood at T and is put at p. -/
theorem a_column_put_on_its_end (T p o a r s : Rat) (ho : (p - T).abs ≤ o) (h : a * T + r ≤ s) :
    a * p + r ≤ s + a.abs * o := by
  have h1 : (a * (p - T)).abs ≤ a.abs * o := by
    rw [abs_mul']; exact Rat.mul_le_mul_of_nonneg_left ho (abs_nonneg' a)
  have h2 := (abs_le_iff.1 h1).2
  have h3 : a * (p - T) = a * p - a * T := by grind
  grind

/-- **O10.** Lower ends and a > 0 (the other cases are its mirror images): the row holds at the typed point, whose other columns
have r' in it; the forced point has v in this column and r in the others, no more than e above r', and is tight. -/
theorem a_forced_column_is_near_its_end (T p o v a r r' e s : Rat) (ho : (p - T).abs ≤ o) (hv : v ≤ p)
    (hrow : a * T + r' ≤ s) (htight : s ≤ a * v + r) (hr : r ≤ r' + e) : v - T ≤ o ∧ a * (T - v) ≤ e := by
  have h1 := (abs_le_iff.1 ho).2
  have h3 : a * (T - v) = a * T - a * v := by grind
  constructor <;> grind

/-- **R1, refuted: "an end moved out by what the run rounded holds".** Seed 78427: the typed row holds at x₃ = 9/4, x₆ = 77700000, and
the upper end that was written for x₃ lies 4.1e-6 inside. -/
theorem the_rounding_of_the_run_is_not_enough :
    let w : Rat := 2249995867411296 / 10 ^ 15
    3 / 1000 * (9 / 4 : Rat) - 7 * 77700000 = -(54389999999325 / 10 ^ 5) ∧ w < 9 / 4 ∧ 4 / 10 ^ 6 < 9 / 4 - w := by
  refine ⟨by decide +kernel, by decide +kernel, by decide +kernel⟩

/-- **R2, refuted: "two ends that meet are one value, whatever they are open by".** With x₆ fixed the same row gives both ends of x₃
there, and behind the entry 3/2 of the next row the value misses by more than sixty tolerances of 1e-7. -/
theorem one_value_whatever_it_is_open_by_is_not_enough :
    let v : Rat := 2249995867411296 / 10 ^ 15
    60 / 10 ^ 7 < 3 / 2 * (9 / 4 - v) := by
  decide +kernel

/-- Not vacuous: the side of that row is 5.4e8, its half unit 2^-25; over 3/1000 the end moved out by it has 9/4. -/
theorem the_end_of_seed_78427_holds :
    (9 / 4 : Rat) ≤ 2249995867411296 / 10 ^ 15 + (1 / 2 ^ 25) / (3 / 1000) := by
  decide +kernel

end OpenEnds

#print axioms OpenEnds.a_term_is_known_to
#print axioms OpenEnds.a_row_of_typed_numbers_is_known_to
#print axioms OpenEnds.the_end_as_computed_is_open_by
#print axioms OpenEnds.the_working_end_holds
#print axioms OpenEnds.the_engines_end_holds
#print axioms OpenEnds.the_engines_end_is_not_outside
#print axioms OpenEnds.one_value_is_near_every_point
#print axioms OpenEnds.an_inner_end_stays_behind_a_tighter_bound
#print axioms OpenEnds.a_column_put_on_its_end
#print axioms OpenEnds.a_forced_column_is_near_its_end
#print axioms OpenEnds.the_rounding_of_the_run_is_not_enough
#print axioms OpenEnds.one_value_whatever_it_is_open_by_is_not_enough
#print axioms OpenEnds.the_end_of_seed_78427_holds
