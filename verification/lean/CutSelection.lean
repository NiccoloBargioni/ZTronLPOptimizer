/-
  CutSelection.lean — the cut pool of one round: dedupe (R1), order (R2), selection (R3),
  and the claim that the selection does not depend on the insertion order (R4).

  The model.  A cut has `efficacy : Rat`, `family : Nat`, `columns : List Int`, `lower : Rat`,
  `coefficients : List Rat` and nothing else, so two cuts equal in all five fields are equal
  as structures (`Cut.ext5`).  `near eps a b := |a − b| ≤ eps·max(|a|, |b|)`; `identical eps`
  = equal columns, coefficient lists of the same length pairwise `near`, `lower`s `near`.
  `tooParallel` is an arbitrary `Cut → Cut → Bool`.

  Results.
  * S1  `before` (R2) is irreflexive, transitive, and trichotomous up to equality of the five
        fields.
  * S2  two sorted permutations of each other are equal (any irreflexive transitive order).
  * S3  `near` is reflexive (eps ≥ 0) and symmetric, not transitive.
  * S4  first-wins (R1) depends on the insertion order: R4 is false for R1 as written.
  * S5  without two distinct members `identical`, first-wins keeps exactly the members.
  * S6  `select` (R3): sublist, ≤ cap, no kept pair too parallel, `take cap` when no pair is.
  * S7  R4 under the hypothesis of S5 (for any sort meeting two hypotheses; `isort` meets them).
  * S8  dedupe after sorting is insertion-order free with no hypothesis on near-identical cuts.

  Self-contained; core Lean only (no Mathlib); exact arithmetic.  Check with:
    lean CutSelection.lean
-/

namespace CutSelection

/-! # Absolute value and `near` -/

def qabs (q : Rat) : Rat := if q < 0 then -q else q

theorem qabs_nonneg (x : Rat) : 0 ≤ qabs x := by unfold qabs; split <;> grind

theorem qabs_sub_comm (x y : Rat) : qabs (x - y) = qabs (y - x) := by
  unfold qabs; split <;> split <;> grind

/-- `near eps a b`: `|a − b| ≤ eps · max |a| |b|`. -/
def near (eps a b : Rat) : Prop := qabs (a - b) ≤ eps * max (qabs a) (qabs b)

instance (eps a b : Rat) : Decidable (near eps a b) :=
  inferInstanceAs (Decidable (_ ≤ _))

/-! # Cuts -/

structure Cut where
  efficacy : Rat
  family : Nat
  columns : List Int
  lower : Rat
  coefficients : List Rat
  deriving DecidableEq, Repr

theorem Cut.ext5 {a b : Cut} (h1 : a.efficacy = b.efficacy) (h2 : a.family = b.family)
    (h3 : a.columns = b.columns) (h4 : a.lower = b.lower)
    (h5 : a.coefficients = b.coefficients) : a = b := by
  cases a; cases b; simp only at h1 h2 h3 h4 h5; subst h1 h2 h3 h4 h5; rfl

/-- Same length and pairwise `near`. -/
def nearList (eps : Rat) : List Rat → List Rat → Prop
  | [], [] => True
  | a :: as, b :: bs => near eps a b ∧ nearList eps as bs
  | [], _ :: _ => False
  | _ :: _, [] => False

instance nearList.dec (eps : Rat) : ∀ l m : List Rat, Decidable (nearList eps l m)
  | [], [] => isTrue trivial
  | [], _ :: _ => isFalse id
  | _ :: _, [] => isFalse id
  | a :: as, b :: bs =>
    have := nearList.dec eps as bs
    inferInstanceAs (Decidable (near eps a b ∧ nearList eps as bs))

def identical (eps : Rat) (a b : Cut) : Prop :=
  a.columns = b.columns ∧ nearList eps a.coefficients b.coefficients ∧ near eps a.lower b.lower

instance (eps : Rat) (a b : Cut) : Decidable (identical eps a b) :=
  inferInstanceAs (Decidable (_ ∧ _ ∧ _))

/-! # Strict orders, lexicographic order -/

/-- A strict total order up to equality. -/
structure StrictTotal {α : Type} (r : α → α → Prop) : Prop where
  irrefl : ∀ a, ¬ r a a
  trans : ∀ a b c, r a b → r b c → r a c
  tri : ∀ a b, r a b ∨ r b a ∨ a = b

/-- Lexicographic order on lists; a proper prefix comes first. -/
def lexLt {α : Type} (lt : α → α → Prop) : List α → List α → Prop
  | [], [] => False
  | [], _ :: _ => True
  | _ :: _, [] => False
  | a :: as, b :: bs => lt a b ∨ (a = b ∧ lexLt lt as bs)

instance lexLt.dec {α : Type} [DecidableEq α] (lt : α → α → Prop) [DecidableRel lt] :
    ∀ l m : List α, Decidable (lexLt lt l m)
  | [], [] => isFalse id
  | [], _ :: _ => isTrue trivial
  | _ :: _, [] => isFalse id
  | a :: as, b :: bs =>
    have := lexLt.dec lt as bs
    inferInstanceAs (Decidable (lt a b ∨ (a = b ∧ lexLt lt as bs)))

theorem lexLt_strictTotal {α : Type} {lt : α → α → Prop} (h : StrictTotal lt) :
    StrictTotal (lexLt lt) := by
  refine ⟨?_, ?_, ?_⟩
  · intro l
    induction l with
    | nil => exact id
    | cons a as ih =>
      intro hl
      rcases hl with hl | ⟨_, hl⟩
      · exact h.irrefl a hl
      · exact ih hl
  · intro l
    induction l with
    | nil =>
      intro m n h1 h2
      cases m with
      | nil => exact h1.elim
      | cons b bs => cases n with
        | nil => exact h2.elim
        | cons c cs => exact trivial
    | cons a as ih =>
      intro m n h1 h2
      cases m with
      | nil => exact h1.elim
      | cons b bs => cases n with
        | nil => exact h2.elim
        | cons c cs =>
          rcases h1 with h1 | ⟨rfl, h1⟩ <;> rcases h2 with h2 | ⟨rfl, h2⟩
          · exact Or.inl (h.trans _ _ _ h1 h2)
          · exact Or.inl h1
          · exact Or.inl h2
          · exact Or.inr ⟨rfl, ih bs cs h1 h2⟩
  · intro l
    induction l with
    | nil =>
      intro m
      cases m with
      | nil => exact Or.inr (Or.inr rfl)
      | cons _ _ => exact Or.inl trivial
    | cons a as ih =>
      intro m
      cases m with
      | nil => exact Or.inr (Or.inl trivial)
      | cons b bs =>
        rcases h.tri a b with hab | hab | rfl
        · exact Or.inl (Or.inl hab)
        · exact Or.inr (Or.inl (Or.inl hab))
        · rcases ih bs with h' | h' | rfl
          · exact Or.inl (Or.inr ⟨rfl, h'⟩)
          · exact Or.inr (Or.inl (Or.inr ⟨rfl, h'⟩))
          · exact Or.inr (Or.inr rfl)

/-- Lexicographic order on pairs. -/
def lexPair {α β : Type} (r : α → α → Prop) (s : β → β → Prop) (x y : α × β) : Prop :=
  r x.1 y.1 ∨ (x.1 = y.1 ∧ s x.2 y.2)

instance {α β : Type} [DecidableEq α] (r : α → α → Prop) (s : β → β → Prop)
    [DecidableRel r] [DecidableRel s] (x y : α × β) : Decidable (lexPair r s x y) :=
  inferInstanceAs (Decidable (r x.1 y.1 ∨ (x.1 = y.1 ∧ s x.2 y.2)))

theorem lexPair_strictTotal {α β : Type} {r : α → α → Prop} {s : β → β → Prop}
    (hr : StrictTotal r) (hs : StrictTotal s) : StrictTotal (lexPair r s) := by
  refine ⟨?_, ?_, ?_⟩
  · intro ⟨a, b⟩ h
    rcases h with h | ⟨_, h⟩
    · exact hr.irrefl a h
    · exact hs.irrefl b h
  · intro ⟨a1, b1⟩ ⟨a2, b2⟩ ⟨a3, b3⟩ h1 h2
    unfold lexPair at h1 h2 ⊢
    simp only at h1 h2 ⊢
    rcases h1 with h1 | ⟨rfl, h1⟩ <;> rcases h2 with h2 | ⟨rfl, h2⟩
    · exact Or.inl (hr.trans _ _ _ h1 h2)
    · exact Or.inl h1
    · exact Or.inl h2
    · exact Or.inr ⟨rfl, hs.trans _ _ _ h1 h2⟩
  · intro ⟨a1, b1⟩ ⟨a2, b2⟩
    unfold lexPair
    simp only
    rcases hr.tri a1 a2 with h | h | rfl
    · exact Or.inl (Or.inl h)
    · exact Or.inr (Or.inl (Or.inl h))
    · rcases hs.tri b1 b2 with h | h | rfl
      · exact Or.inl (Or.inr ⟨rfl, h⟩)
      · exact Or.inr (Or.inl (Or.inr ⟨rfl, h⟩))
      · exact Or.inr (Or.inr rfl)

theorem rat_lt_st : StrictTotal (fun a b : Rat => a < b) :=
  ⟨fun _ => by grind, fun _ _ _ => by grind, fun _ _ => by grind⟩
theorem rat_gt_st : StrictTotal (fun a b : Rat => b < a) :=
  ⟨fun _ => by grind, fun _ _ _ => by grind, fun _ _ => by grind⟩
theorem nat_lt_st : StrictTotal (fun a b : Nat => a < b) :=
  ⟨fun _ => by omega, fun _ _ _ => by omega, fun _ _ => by omega⟩
theorem int_lt_st : StrictTotal (fun a b : Int => a < b) :=
  ⟨fun _ => by omega, fun _ _ _ => by omega, fun _ _ => by omega⟩

/-! # S1: the order of R2 -/

/-- The five fields, in the order of the comparison. -/
def key (c : Cut) : Rat × Nat × List Int × Rat × List Rat :=
  (c.efficacy, c.family, c.columns, c.lower, c.coefficients)

/-- The order on keys: efficacy descending, then family, columns (lex), lower,
    coefficients (lex) ascending. -/
def keyLt : (Rat × Nat × List Int × Rat × List Rat) → (Rat × Nat × List Int × Rat × List Rat) → Prop :=
  lexPair (fun a b : Rat => b < a)
    (lexPair (fun a b : Nat => a < b)
      (lexPair (lexLt (fun a b : Int => a < b))
        (lexPair (fun a b : Rat => a < b) (lexLt (fun a b : Rat => a < b)))))

instance : DecidableRel keyLt := fun x y => inferInstanceAs (Decidable (lexPair _ _ x y))

/-- R2: `before a b` when `a` comes first. -/
def before (a b : Cut) : Prop := keyLt (key a) (key b)

instance : DecidableRel before := fun a b => inferInstanceAs (Decidable (keyLt (key a) (key b)))

/-- `before`, written out. -/
theorem before_iff (a b : Cut) : before a b ↔
    (b.efficacy < a.efficacy ∨ (a.efficacy = b.efficacy ∧
      (a.family < b.family ∨ (a.family = b.family ∧
        (lexLt (· < ·) a.columns b.columns ∨ (a.columns = b.columns ∧
          (a.lower < b.lower ∨ (a.lower = b.lower ∧
            lexLt (· < ·) a.coefficients b.coefficients)))))))) := Iff.rfl

theorem keyLt_st : StrictTotal keyLt :=
  lexPair_strictTotal rat_gt_st (lexPair_strictTotal nat_lt_st
    (lexPair_strictTotal (lexLt_strictTotal int_lt_st)
      (lexPair_strictTotal rat_lt_st (lexLt_strictTotal rat_lt_st))))

theorem S1_irrefl (a : Cut) : ¬ before a a := keyLt_st.irrefl (key a)

theorem S1_trans (a b c : Cut) : before a b → before b c → before a c :=
  keyLt_st.trans (key a) (key b) (key c)

theorem S1_tri (a b : Cut) : before a b ∨ before b a ∨
    (a.efficacy = b.efficacy ∧ a.family = b.family ∧ a.columns = b.columns ∧
      a.lower = b.lower ∧ a.coefficients = b.coefficients) := by
  rcases keyLt_st.tri (key a) (key b) with h | h | h
  · exact Or.inl h
  · exact Or.inr (Or.inl h)
  · simp only [key, Prod.mk.injEq] at h
    exact Or.inr (Or.inr h)

/-- Since a cut has only these five fields: a strict total order on `Cut`. -/
theorem S1_total (a b : Cut) : before a b ∨ before b a ∨ a = b := by
  rcases S1_tri a b with h | h | ⟨h1, h2, h3, h4, h5⟩
  · exact Or.inl h
  · exact Or.inr (Or.inl h)
  · exact Or.inr (Or.inr (Cut.ext5 h1 h2 h3 h4 h5))

/-! # S2: a sorted list is determined by its members -/

theorem S2_sorted_perm_eq {α : Type} (lt : α → α → Prop) (hirr : ∀ a, ¬ lt a a)
    (htr : ∀ a b c, lt a b → lt b c → lt a c) :
    ∀ (l₁ l₂ : List α), l₁.Perm l₂ → l₁.Pairwise lt → l₂.Pairwise lt → l₁ = l₂
  | [], l₂, hp, _, _ => (List.perm_nil.mp hp.symm).symm
  | a :: t, [], hp, _, _ => absurd (List.perm_nil.mp hp) (by simp)
  | a :: t, b :: s, hp, h1, h2 => by
    rw [List.pairwise_cons] at h1 h2
    have hb : b ∈ a :: t := hp.mem_iff.mpr (List.mem_cons_self ..)
    have ha : a ∈ b :: s := hp.mem_iff.mp (List.mem_cons_self ..)
    have hab : a = b := by
      rcases List.mem_cons.mp hb with hb | hb
      · exact hb.symm
      · have l1 := h1.1 b hb
        rcases List.mem_cons.mp ha with ha | ha
        · exact ha
        · exact absurd (htr _ _ _ l1 (h2.1 a ha)) (hirr a)
    subst hab
    rw [S2_sorted_perm_eq lt hirr htr t s hp.cons_inv h1.2 h2.2]

theorem S2_before (l₁ l₂ : List Cut) (hp : l₁.Perm l₂) (h1 : l₁.Pairwise before)
    (h2 : l₂.Pairwise before) : l₁ = l₂ :=
  S2_sorted_perm_eq before S1_irrefl S1_trans l₁ l₂ hp h1 h2

/-! # S3: `near` is not an equivalence -/

theorem S3_refl (eps a : Rat) (heps : 0 ≤ eps) : near eps a a := by
  unfold near
  have h0 : qabs (a - a) = 0 := by unfold qabs; split <;> grind
  rw [h0]
  have := qabs_nonneg a
  exact Rat.mul_nonneg heps (by grind)

theorem S3_symm (eps a b : Rat) : near eps a b → near eps b a := by
  unfold near; intro h
  rw [qabs_sub_comm]
  have : max (qabs b) (qabs a) = max (qabs a) (qabs b) := by grind
  rw [this]; exact h

theorem S3_not_trans :
    near (1 / 10 ^ 9) 1 (1 + 8 / 10 ^ 10) ∧
    near (1 / 10 ^ 9) (1 + 8 / 10 ^ 10) (1 + 16 / 10 ^ 10) ∧
    ¬ near (1 / 10 ^ 9) 1 (1 + 16 / 10 ^ 10) := by
  decide +kernel

/-! # S4: first-wins (R1) depends on the insertion order -/

/-- R1: append `c` unless a stored cut is `identical eps` to it (the stored one stays). -/
def addFirstWins (eps : Rat) (pool : List Cut) (c : Cut) : List Cut :=
  if pool.any (fun d => decide (identical eps d c)) then pool else pool ++ [c]

def addAll (eps : Rat) (l : List Cut) : List Cut := l.foldl (addFirstWins eps) []

def epsR : Rat := 1 / 10 ^ 9
def cutA : Cut := ⟨1, 0, [0], 0, [1]⟩
def cutB : Cut := ⟨1, 0, [0], 0, [1 + 8 / 10 ^ 10]⟩
def cutC : Cut := ⟨1, 0, [0], 0, [1 + 16 / 10 ^ 10]⟩

theorem S4_ABC : addAll epsR [cutA, cutB, cutC] = [cutA, cutC] := by decide +kernel
theorem S4_BAC : addAll epsR [cutB, cutA, cutC] = [cutB] := by decide +kernel

/-- R4 is false for R1: same members, pools of different sizes (2 and 1). -/
theorem S4_order_dependent :
    (addAll epsR [cutA, cutB, cutC]).length = 2 ∧ (addAll epsR [cutB, cutA, cutC]).length = 1 := by
  rw [S4_ABC, S4_BAC]; exact ⟨rfl, rfl⟩

/-! # S5: when first-wins keeps exactly the members -/

theorem identical_refl (eps : Rat) (heps : 0 ≤ eps) (c : Cut) : identical eps c c := by
  refine ⟨rfl, ?_, S3_refl eps _ heps⟩
  generalize c.coefficients = l
  induction l with
  | nil => exact trivial
  | cons a as ih => exact ⟨S3_refl eps a heps, ih⟩

theorem foldl_add (eps : Rat) (heps : 0 ≤ eps) :
    ∀ (l p : List Cut), p.Nodup →
      (∀ a ∈ p ++ l, ∀ b ∈ p ++ l, a ≠ b → ¬ identical eps a b) →
      (∀ c, c ∈ l.foldl (addFirstWins eps) p ↔ c ∈ p ∨ c ∈ l) ∧
        (l.foldl (addFirstWins eps) p).Nodup
  | [], p, hn, _ => ⟨fun c => by simp, hn⟩
  | c :: cs, p, hn, hd => by
    simp only [List.foldl_cons]
    by_cases hany : (p.any fun d => decide (identical eps d c)) = true
    · rw [show addFirstWins eps p c = p from ite_eq_left hany]
      obtain ⟨d, hdp, hdi⟩ := List.any_eq_true.mp hany
      have hdc : d = c := by
        apply Classical.byContradiction; intro hne
        exact hd d (by simp [hdp]) c (by simp) hne (of_decide_eq_true hdi)
      subst hdc
      have ih := foldl_add eps heps cs p hn (fun a ha b hb => hd a (by simp at ha ⊢; grind)
        b (by simp at hb ⊢; grind))
      refine ⟨fun c => ?_, ih.2⟩
      rw [ih.1]; simp only [List.mem_cons]; grind
    · rw [show addFirstWins eps p c = p ++ [c] from ite_eq_right hany]
      have hcp : c ∉ p := by
        intro hc
        apply hany
        exact List.any_eq_true.mpr ⟨c, hc, decide_eq_true (identical_refl eps heps c)⟩
      have hn' : (p ++ [c]).Nodup := by
        rw [List.nodup_append]
        refine ⟨hn, List.nodup_cons.mpr ⟨by simp, List.nodup_nil⟩, ?_⟩
        intro a ha b hb; simp at hb; subst hb; intro h; subst h; exact hcp ha
      have ih := foldl_add eps heps cs (p ++ [c]) hn' (fun a ha b hb => hd a
        (by simp at ha ⊢; grind) b (by simp at hb ⊢; grind))
      refine ⟨fun x => ?_, ih.2⟩
      rw [ih.1]; simp only [List.mem_append, List.mem_cons]
      grind

theorem S5a (eps : Rat) (heps : 0 ≤ eps) (l : List Cut)
    (hd : ∀ a ∈ l, ∀ b ∈ l, a ≠ b → ¬ identical eps a b) :
    (∀ c, c ∈ addAll eps l ↔ c ∈ l) ∧ (addAll eps l).Nodup := by
  have h := foldl_add eps heps l [] List.nodup_nil (by simpa using hd)
  exact ⟨fun c => by rw [addAll, h.1]; simp, h.2⟩

theorem S5b (eps : Rat) (heps : 0 ≤ eps) (l₁ l₂ : List Cut)
    (hsame : ∀ c, c ∈ l₁ ↔ c ∈ l₂)
    (hd : ∀ a ∈ l₁, ∀ b ∈ l₁, a ≠ b → ¬ identical eps a b) :
    (addAll eps l₁).Perm (addAll eps l₂) := by
  have hd₂ : ∀ a ∈ l₂, ∀ b ∈ l₂, a ≠ b → ¬ identical eps a b :=
    fun a ha b hb => hd a ((hsame a).mpr ha) b ((hsame b).mpr hb)
  have h1 := S5a eps heps l₁ hd
  have h2 := S5a eps heps l₂ hd₂
  exact (List.perm_ext_iff_of_nodup h1.2 h2.2).mpr
    (fun c => by rw [h1.1, h2.1]; exact hsame c)

/-! # S6: the selection (R3) -/

def selectAux (tp : Cut → Cut → Bool) (cap : Nat) : List Cut → List Cut → List Cut
  | kept, [] => kept
  | kept, c :: cs =>
    if cap ≤ kept.length then kept
    else if kept.any (fun k => tp k c) then selectAux tp cap kept cs
    else selectAux tp cap (kept ++ [c]) cs

/-- R3 on a list already in order. -/
def select (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut) : List Cut := selectAux tp cap [] l

theorem selectAux_props (tp : Cut → Cut → Bool) (cap : Nat) :
    ∀ (l kept : List Cut), kept.length ≤ cap → kept.Pairwise (fun x y => tp x y = false) →
      (selectAux tp cap kept l).Sublist (kept ++ l) ∧ (selectAux tp cap kept l).length ≤ cap ∧
        (selectAux tp cap kept l).Pairwise (fun x y => tp x y = false)
  | [], kept, hl, hp => by simp only [selectAux, List.append_nil]; exact ⟨List.Sublist.refl _, hl, hp⟩
  | c :: cs, kept, hl, hp => by
    simp only [selectAux]
    split
    · exact ⟨List.sublist_append_left _ _, hl, hp⟩
    · rename_i hcap
      split
      · have ih := selectAux_props tp cap cs kept hl hp
        exact ⟨ih.1.trans ((List.sublist_cons_self c cs).append_left kept), ih.2⟩
      · rename_i hany
        have hp' : (kept ++ [c]).Pairwise (fun x y => tp x y = false) := by
          rw [List.pairwise_append]
          refine ⟨hp, List.pairwise_singleton _ _, ?_⟩
          intro a ha b hb
          simp only [List.mem_singleton] at hb; subst hb
          cases h : tp a b
          · rfl
          · exact absurd (List.any_eq_true.mpr ⟨a, ha, h⟩) hany
        have ih := selectAux_props tp cap cs (kept ++ [c]) (by simp; omega) hp'
        refine ⟨?_, ih.2⟩
        have := ih.1; simpa using this

theorem S6a (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut) :
    (select tp cap l).Sublist l ∧ (select tp cap l).length ≤ cap := by
  have h := selectAux_props tp cap l [] (Nat.zero_le _) List.Pairwise.nil
  exact ⟨by simpa [select] using h.1, h.2.1⟩

/-- No kept cut is too parallel to a cut kept before it (`tp earlier later = false`). -/
theorem S6b (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut) :
    (select tp cap l).Pairwise (fun x y => tp x y = false) :=
  (selectAux_props tp cap l [] (Nat.zero_le _) List.Pairwise.nil).2.2

theorem selectAux_take (tp : Cut → Cut → Bool) (cap : Nat) :
    ∀ (l kept : List Cut), kept.length ≤ cap →
      (kept ++ l).Pairwise (fun x y => tp x y = false) →
      selectAux tp cap kept l = kept ++ l.take (cap - kept.length)
  | [], kept, _, _ => by simp [selectAux]
  | c :: cs, kept, hl, hp => by
    simp only [selectAux]
    split
    · rename_i hcap
      have : cap - kept.length = 0 := by omega
      rw [this]; simp
    · rename_i hcap
      have hany : kept.any (fun k => tp k c) = false := by
        rw [List.pairwise_append] at hp
        cases h : kept.any (fun k => tp k c)
        · rfl
        · obtain ⟨k, hk, hkc⟩ := List.any_eq_true.mp h
          have := hp.2.2 k hk c (List.mem_cons_self ..)
          rw [this] at hkc; exact absurd hkc (by simp)
      simp only [hany, Bool.false_eq_true, ↓reduceIte]
      have ih := selectAux_take tp cap cs (kept ++ [c]) (by simp; omega) (by simpa using hp)
      rw [ih]
      obtain ⟨m, hm⟩ : ∃ m, cap - kept.length = m + 1 := ⟨cap - kept.length - 1, by omega⟩
      have : cap - (kept ++ [c]).length = m := by simp; omega
      rw [this, hm, List.take_succ_cons]; simp

/-- If no earlier cut of the input is too parallel to a later one, `select` is `take cap`. -/
theorem S6c (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut)
    (h : l.Pairwise (fun x y => tp x y = false)) : select tp cap l = l.take cap := by
  have := selectAux_take tp cap l [] (Nat.zero_le _) (by simpa using h)
  simpa [select] using this

/-! # S7: R4, in the form that is true -/

/-- R4 for first-wins, for any `sort` that permutes and sorts lists without repeats. -/
theorem S7 (sort : List Cut → List Cut) (hperm : ∀ l, (sort l).Perm l)
    (hsort : ∀ l, l.Nodup → (sort l).Pairwise before)
    (tp : Cut → Cut → Bool) (cap : Nat) (eps : Rat) (heps : 0 ≤ eps) (l₁ l₂ : List Cut)
    (hsame : ∀ c, c ∈ l₁ ↔ c ∈ l₂)
    (hd : ∀ a ∈ l₁, ∀ b ∈ l₁, a ≠ b → ¬ identical eps a b) :
    select tp cap (sort (addAll eps l₁)) = select tp cap (sort (addAll eps l₂)) := by
  have hd₂ : ∀ a ∈ l₂, ∀ b ∈ l₂, a ≠ b → ¬ identical eps a b :=
    fun a ha b hb => hd a ((hsame a).mpr ha) b ((hsame b).mpr hb)
  have hp := S5b eps heps l₁ l₂ hsame hd
  have e := S2_before _ _ (((hperm _).trans hp).trans (hperm _).symm)
    (hsort _ (S5a eps heps l₁ hd).2) (hsort _ (S5a eps heps l₂ hd₂).2)
  rw [e]

/-- Insertion sort by `before`. -/
def insertB (c : Cut) : List Cut → List Cut
  | [] => [c]
  | d :: ds => if before c d then c :: d :: ds else d :: insertB c ds

def isort : List Cut → List Cut
  | [] => []
  | c :: cs => insertB c (isort cs)

theorem insertB_perm (c : Cut) : ∀ l : List Cut, (insertB c l).Perm (c :: l)
  | [] => List.Perm.refl _
  | d :: ds => by
    simp only [insertB]
    split
    · exact List.Perm.refl _
    · exact ((insertB_perm c ds).cons d).trans (List.Perm.swap c d ds)

theorem isort_perm : ∀ l : List Cut, (isort l).Perm l
  | [] => List.Perm.refl _
  | c :: cs => (insertB_perm c (isort cs)).trans ((isort_perm cs).cons c)

theorem insertB_sorted (c : Cut) : ∀ l : List Cut, c ∉ l → l.Pairwise before →
    (insertB c l).Pairwise before
  | [], _, _ => List.pairwise_singleton _ _
  | d :: ds, hc, hs => by
    simp only [insertB]
    rw [List.pairwise_cons] at hs
    split
    · rename_i hcd
      refine List.pairwise_cons.mpr ⟨?_, List.pairwise_cons.mpr hs⟩
      intro y hy
      rcases List.mem_cons.mp hy with rfl | hy
      · exact hcd
      · exact S1_trans _ _ _ hcd (hs.1 y hy)
    · rename_i hcd
      have hdc : before d c := by
        rcases S1_total c d with h | h | h
        · exact absurd h hcd
        · exact h
        · exact absurd (h ▸ List.mem_cons_self ..) hc
      refine List.pairwise_cons.mpr ⟨?_, insertB_sorted c ds (fun h => hc (by simp [h])) hs.2⟩
      intro y hy
      rcases List.mem_cons.mp ((insertB_perm c ds).mem_iff.mp hy) with rfl | hy
      · exact hdc
      · exact hs.1 y hy

theorem isort_sorted : ∀ l : List Cut, l.Nodup → (isort l).Pairwise before
  | [], _ => List.Pairwise.nil
  | c :: cs, hn => by
    rw [List.nodup_cons] at hn
    exact insertB_sorted c (isort cs) (fun h => hn.1 ((isort_perm cs).mem_iff.mp h))
      (isort_sorted cs hn.2)

theorem S7_isort (tp : Cut → Cut → Bool) (cap : Nat) (eps : Rat) (heps : 0 ≤ eps)
    (l₁ l₂ : List Cut) (hsame : ∀ c, c ∈ l₁ ↔ c ∈ l₂)
    (hd : ∀ a ∈ l₁, ∀ b ∈ l₁, a ≠ b → ¬ identical eps a b) :
    select tp cap (isort (addAll eps l₁)) = select tp cap (isort (addAll eps l₂)) :=
  S7 isort isort_perm isort_sorted tp cap eps heps l₁ l₂ hsame hd

/-! # S8: dedupe after sorting -/

def dedupeAux (eps : Rat) : List Cut → List Cut → List Cut
  | kept, [] => kept
  | kept, c :: cs =>
    if kept.any (fun k => decide (identical eps k c)) then dedupeAux eps kept cs
    else dedupeAux eps (kept ++ [c]) cs

/-- Walk a list in order; drop a cut `identical eps` to a cut already kept. -/
def dedupeSorted (eps : Rat) (l : List Cut) : List Cut := dedupeAux eps [] l

theorem S8 (sort : List Cut → List Cut) (hperm : ∀ l, (sort l).Perm l)
    (hsort : ∀ l, l.Nodup → (sort l).Pairwise before) (eps : Rat) (l₁ l₂ : List Cut)
    (hp : l₁.Perm l₂) (hn : l₁.Nodup) :
    dedupeSorted eps (sort l₁) = dedupeSorted eps (sort l₂) := by
  rw [S2_before _ _ (((hperm _).trans hp).trans (hperm _).symm) (hsort _ hn)
    (hsort _ (hp.nodup_iff.mp hn))]

theorem S8_isort (eps : Rat) (l₁ l₂ : List Cut) (hp : l₁.Perm l₂) (hn : l₁.Nodup) :
    dedupeSorted eps (isort l₁) = dedupeSorted eps (isort l₂) :=
  S8 isort isort_perm isort_sorted eps l₁ l₂ hp hn

/-- The three cuts of S4, all 6 insertion orders: the pool is always `[A, C]`. -/
theorem S8_eval :
    dedupeSorted epsR (isort [cutA, cutB, cutC]) = [cutA, cutC] ∧
    dedupeSorted epsR (isort [cutA, cutC, cutB]) = [cutA, cutC] ∧
    dedupeSorted epsR (isort [cutB, cutA, cutC]) = [cutA, cutC] ∧
    dedupeSorted epsR (isort [cutB, cutC, cutA]) = [cutA, cutC] ∧
    dedupeSorted epsR (isort [cutC, cutA, cutB]) = [cutA, cutC] ∧
    dedupeSorted epsR (isort [cutC, cutB, cutA]) = [cutA, cutC] := by
  decide +kernel

end CutSelection

#print axioms CutSelection.S1_irrefl
#print axioms CutSelection.S1_trans
#print axioms CutSelection.S1_tri
#print axioms CutSelection.S1_total
#print axioms CutSelection.S2_sorted_perm_eq
#print axioms CutSelection.S2_before
#print axioms CutSelection.S3_refl
#print axioms CutSelection.S3_symm
#print axioms CutSelection.S3_not_trans
#print axioms CutSelection.S4_ABC
#print axioms CutSelection.S4_BAC
#print axioms CutSelection.S4_order_dependent
#print axioms CutSelection.S5a
#print axioms CutSelection.S5b
#print axioms CutSelection.S6a
#print axioms CutSelection.S6b
#print axioms CutSelection.S6c
#print axioms CutSelection.S7
#print axioms CutSelection.S7_isort
#print axioms CutSelection.S8
#print axioms CutSelection.S8_isort
#print axioms CutSelection.S8_eval
