/-
  FixPropagateCovering.lean — the claims of row FPR-01.4 (the fix-and-propagate dive) on
  set-covering rows, in exact terms (no numbers other than 0/1 values and counts).

  Core Lean 4.36.0 only (no Mathlib, no Batteries). Check with the binary itself:
    ~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean FixPropagateCovering.lean

  The setting. Columns are natural numbers, each a binary. A partial assignment `σ` gives
  every column one of three states: `zero` (fixed at 0), `one` (fixed at 1), `free` (bounds
  [0, 1]). A covering row is a list `S` of columns asking `Σ_{j ∈ S} x_j ≥ 1`. Every notion
  below is stated through membership `j ∈ S` and "two distinct columns `j ≠ k`", so a list
  that names a column twice is read as the set it denotes (`[3, 3]` is the singleton `{3}`).

  The propagator. A row is *infeasible* when all its columns are at 0; it *forces* `j` when
  `j ∈ S` is free and every other column of `S` is at 0 (then `j` is set to 1). A forcing
  step picks ANY row that forces and the column it forces (`Step`); `Reach rows k σ τ` is ANY
  sequence of `k` such steps. This is how "propagate in any order" is stated: a claim about
  `Reach` holds for every order of the forcings. A state is *terminal* when no row forces,
  *closed* when no row is infeasible and none forces (`Closed`, proved equal to `RowOk` on
  every row: a column at 1 or two distinct free columns).

  Contents.
  * 1  `fix_never_fails`: from a closed state, fix any free column at any value; every
       propagation (any order) keeps every row feasible, every propagation that stops is
       closed, every propagation has at most (number of free entries) steps, and one that
       stops exists. Core: `propagate_sound` (from any state without an infeasible row).
  * 2  `closed_nofree_satisfies`: closed with no free column in the rows ⇒ every row has a
       column at 1 and `Σ x ≥ 1`. The dive itself: `dive_closed`, `dive_round_shrinks`,
       `dive_exists`, `dive_end_satisfies`.
  * 3  `allFree_closed_iff`, `singleton_forced`, `duplicate_forced`, `start_never_fails`,
       `covering_dive_never_fails`: the start from the problem's own bounds.
  * 4  `empty_row_fails` (a) and `Mixed.packing_fix_fails` (b): where the claim stops.
-/

namespace FixPropagateCovering

inductive St | zero | one | free
  deriving DecidableEq, Repr

abbrev Asg := Nat → St
abbrev Row := List Nat
abbrev Sys := List Row

/-- `σ` with column `j` set to `v`. -/
def upd (σ : Asg) (j : Nat) (v : St) : Asg := fun k => if k = j then v else σ k

@[simp] theorem upd_same (σ : Asg) (j : Nat) (v : St) : upd σ j v j = v := by simp [upd]

theorem upd_ne (σ : Asg) {j k : Nat} (v : St) (h : k ≠ j) : upd σ j v k = σ k := by
  simp [upd, h]

/-! ## The propagator on covering rows -/

def Infeasible (σ : Asg) (S : Row) : Prop := ∀ j ∈ S, σ j = .zero

def Forces (σ : Asg) (S : Row) (j : Nat) : Prop :=
  j ∈ S ∧ σ j = .free ∧ ∀ k ∈ S, k ≠ j → σ k = .zero

/-- A column at 1, or two distinct free columns. -/
def RowOk (σ : Asg) (S : Row) : Prop :=
  (∃ j ∈ S, σ j = .one) ∨ (∃ j ∈ S, ∃ k ∈ S, j ≠ k ∧ σ j = .free ∧ σ k = .free)

def Closed (rows : Sys) (σ : Asg) : Prop := ∀ S ∈ rows, RowOk σ S
def NoInfeasible (rows : Sys) (σ : Asg) : Prop := ∀ S ∈ rows, ¬ Infeasible σ S
def Terminal (rows : Sys) (σ : Asg) : Prop := ∀ S ∈ rows, ∀ j, ¬ Forces σ S j

theorem free_of (σ : Asg) (j : Nat) (h0 : σ j ≠ .zero) (h1 : σ j ≠ .one) : σ j = .free := by
  cases h : σ j
  · exact absurd h h0
  · exact absurd h h1
  · rfl

/-- The brief's "closed" (no row infeasible, none forces) is `RowOk` on every row. -/
theorem rowOk_iff (σ : Asg) (S : Row) :
    RowOk σ S ↔ ¬ Infeasible σ S ∧ ∀ j, ¬ Forces σ S j := by
  constructor
  · intro h
    rcases h with ⟨j, hj, h1⟩ | ⟨j, hj, k, hk, hne, hfj, hfk⟩
    · refine ⟨fun hinf => ?_, fun m ⟨_, hfm, hall⟩ => ?_⟩
      · have := hinf j hj; rw [h1] at this; cases this
      · by_cases hjm : j = m
        · subst hjm; rw [h1] at hfm; cases hfm
        · have := hall j hj hjm; rw [h1] at this; cases this
    · refine ⟨fun hinf => ?_, fun m ⟨_, _, hall⟩ => ?_⟩
      · have := hinf j hj; rw [hfj] at this; cases this
      · by_cases hjm : j = m
        · subst hjm
          have := hall k hk (fun e => hne e.symm); rw [hfk] at this; cases this
        · have := hall j hj hjm; rw [hfj] at this; cases this
  · intro ⟨hni, hnf⟩
    by_cases hone : ∃ j ∈ S, σ j = .one
    · exact Or.inl hone
    · right
      have hex : ∃ j ∈ S, σ j ≠ .zero :=
        Classical.byContradiction fun h =>
          hni (fun j hj => Classical.byContradiction fun h' => h ⟨j, hj, h'⟩)
      obtain ⟨j, hj, hj0⟩ := hex
      have hfj : σ j = .free := free_of σ j hj0 (fun e => hone ⟨j, hj, e⟩)
      have hex2 : ∃ k ∈ S, k ≠ j ∧ σ k ≠ .zero :=
        Classical.byContradiction fun h =>
          hnf j ⟨hj, hfj, fun k hk hkj =>
            Classical.byContradiction fun h' => h ⟨k, hk, hkj, h'⟩⟩
      obtain ⟨k, hk, hkj, hk0⟩ := hex2
      have hfk : σ k = .free := free_of σ k hk0 (fun e => hone ⟨k, hk, e⟩)
      exact ⟨j, hj, k, hk, fun e => hkj e.symm, hfj, hfk⟩

theorem closed_iff (rows : Sys) (σ : Asg) :
    Closed rows σ ↔ NoInfeasible rows σ ∧ Terminal rows σ := by
  constructor
  · intro h
    exact ⟨fun S hS => ((rowOk_iff σ S).mp (h S hS)).1,
           fun S hS => ((rowOk_iff σ S).mp (h S hS)).2⟩
  · intro ⟨h1, h2⟩ S hS
    exact (rowOk_iff σ S).mpr ⟨h1 S hS, h2 S hS⟩

/-- One forcing step: any row of the system that forces, and the column it forces. -/
inductive Step (rows : Sys) : Asg → Asg → Prop
  | force {σ : Asg} (S : Row) (j : Nat) : S ∈ rows → Forces σ S j → Step rows σ (upd σ j .one)

/-- Any sequence of `k` forcing steps, in any order. -/
inductive Reach (rows : Sys) : Nat → Asg → Asg → Prop
  | refl (σ : Asg) : Reach rows 0 σ σ
  | step {σ σ' τ : Asg} {k : Nat} : Step rows σ σ' → Reach rows k σ' τ → Reach rows (k + 1) σ τ

theorem step_zero_mono {rows : Sys} {σ σ' : Asg} (h : Step rows σ σ') :
    ∀ c, σ' c = .zero → σ c = .zero := by
  cases h with
  | force S j _ _ =>
    intro c hc
    by_cases e : c = j
    · subst e; rw [upd_same] at hc; cases hc
    · rw [upd_ne σ _ e] at hc; exact hc

theorem step_free_mono {rows : Sys} {σ σ' : Asg} (h : Step rows σ σ') :
    ∀ c, σ' c = .free → σ c = .free := by
  cases h with
  | force S j _ hF =>
    intro c hc
    by_cases e : c = j
    · subst e; exact hF.2.1
    · rw [upd_ne σ _ e] at hc; exact hc

theorem step_keeps {rows : Sys} {σ σ' : Asg} (h : Step rows σ σ') :
    ∀ c, σ c ≠ .free → σ' c = σ c := by
  cases h with
  | force S j _ hF =>
    intro c hc
    have hcj : c ≠ j := by intro e; subst e; exact hc hF.2.1
    exact upd_ne σ _ hcj

theorem step_noInfeasible {rows : Sys} {σ σ' : Asg} (h : Step rows σ σ')
    (h0 : NoInfeasible rows σ) : NoInfeasible rows σ' := by
  intro S hS hinf
  exact h0 S hS (fun c hc => step_zero_mono h c (hinf c hc))

theorem reach_noInfeasible {rows : Sys} {k : Nat} {σ τ : Asg} (h : Reach rows k σ τ) :
    NoInfeasible rows σ → NoInfeasible rows τ := by
  induction h with
  | refl => exact id
  | step hs _ ih => exact fun h0 => ih (step_noInfeasible hs h0)

theorem reach_free_mono {rows : Sys} {k : Nat} {σ τ : Asg} (h : Reach rows k σ τ) :
    ∀ c, τ c = .free → σ c = .free := by
  induction h with
  | refl => exact fun _ h => h
  | step hs _ ih => exact fun c hc => step_free_mono hs c (ih c hc)

theorem reach_keeps {rows : Sys} {k : Nat} {σ τ : Asg} (h : Reach rows k σ τ) :
    ∀ c, σ c ≠ .free → τ c = σ c := by
  induction h with
  | refl => exact fun _ _ => rfl
  | step hs _ ih =>
    intro c hc
    have e := step_keeps hs c hc
    rw [ih c (by rw [e]; exact hc), e]

/-! ## Counting the free entries of a list of columns (the termination measure) -/

def countFree (σ : Asg) : List Nat → Nat
  | [] => 0
  | k :: l => (if σ k = .free then 1 else 0) + countFree σ l

theorem countFree_le {σ σ' : Asg} (h : ∀ k, σ' k = .free → σ k = .free) :
    ∀ l, countFree σ' l ≤ countFree σ l
  | [] => Nat.le_refl _
  | k :: l => by
    have ih := countFree_le h l
    simp only [countFree]
    by_cases h1 : σ' k = .free
    · rw [ite_eq_left h1, ite_eq_left (h k h1)]; omega
    · rw [ite_eq_right h1]; split <;> omega

theorem countFree_lt {σ σ' : Asg} (h : ∀ k, σ' k = .free → σ k = .free) {j : Nat}
    (hj : σ j = .free) (hj' : σ' j ≠ .free) : ∀ l, j ∈ l → countFree σ' l < countFree σ l
  | [], hm => nomatch hm
  | k :: l, hm => by
    have hle := countFree_le h l
    simp only [countFree]
    by_cases hk : k = j
    · subst hk; rw [ite_eq_right hj', ite_eq_left hj]; omega
    · have hm' : j ∈ l := by
        rcases List.mem_cons.mp hm with e | e
        · exact absurd e.symm hk
        · exact e
      have ih := countFree_lt h hj hj' l hm'
      by_cases h1 : σ' k = .free
      · rw [ite_eq_left h1, ite_eq_left (h k h1)]; omega
      · rw [ite_eq_right h1]; split <;> omega

/-- Every column named by a row, with repetitions. -/
def allCols : Sys → List Nat
  | [] => []
  | S :: rs => S ++ allCols rs

theorem mem_allCols : ∀ (rows : Sys), ∀ S ∈ rows, ∀ j ∈ S, j ∈ allCols rows
  | [], _, hS, _, _ => nomatch hS
  | _ :: rs, S, hS, j, hj => by
    simp only [allCols, List.mem_append]
    rcases List.mem_cons.mp hS with e | e
    · subst e; exact Or.inl hj
    · exact Or.inr (mem_allCols rs S e j hj)

theorem step_count_lt {rows : Sys} {l : List Nat} (hcols : ∀ S ∈ rows, ∀ j ∈ S, j ∈ l)
    {σ σ' : Asg} (h : Step rows σ σ') : countFree σ' l < countFree σ l := by
  have hm := step_free_mono h
  cases h with
  | force S j hS hF =>
    exact countFree_lt hm hF.2.1 (by rw [upd_same]; intro e; cases e) l (hcols S hS j hF.1)

theorem reach_length {rows : Sys} {l : List Nat} (hcols : ∀ S ∈ rows, ∀ j ∈ S, j ∈ l)
    {k : Nat} {σ τ : Asg} (h : Reach rows k σ τ) : k ≤ countFree σ l := by
  induction h with
  | refl => exact Nat.zero_le _
  | step hs _ ih => have := step_count_lt hcols hs; omega

theorem exists_terminal (rows : Sys) {l : List Nat} (hcols : ∀ S ∈ rows, ∀ j ∈ S, j ∈ l) :
    ∀ (m : Nat) (σ : Asg), countFree σ l < m → ∃ k τ, Reach rows k σ τ ∧ Terminal rows τ
  | 0, _, hm => absurd hm (Nat.not_lt_zero _)
  | m + 1, σ, hm => by
    by_cases ht : Terminal rows σ
    · exact ⟨0, σ, Reach.refl σ, ht⟩
    · have hex : ∃ S, S ∈ rows ∧ ∃ j, Forces σ S j :=
        Classical.byContradiction fun hno => ht (fun S hS j hF => hno ⟨S, hS, j, hF⟩)
      obtain ⟨S, hS, j, hF⟩ := hex
      have hs : Step rows σ (upd σ j .one) := Step.force S j hS hF
      have hlt := step_count_lt hcols hs
      obtain ⟨k, τ, hr, ht'⟩ := exists_terminal rows hcols m (upd σ j .one) (by omega)
      exact ⟨k + 1, τ, Reach.step hs hr, ht'⟩

/-- Propagation from any state with no infeasible row: in every order it keeps every row
    feasible, a propagation that stops is closed, it takes at most `countFree σ0 (allCols rows)`
    steps and keeps every fixed column, and one that stops exists. -/
theorem propagate_sound (rows : Sys) (σ0 : Asg) (h0 : NoInfeasible rows σ0) :
    (∀ k τ, Reach rows k σ0 τ →
        NoInfeasible rows τ ∧ (Terminal rows τ → Closed rows τ) ∧
        k ≤ countFree σ0 (allCols rows) ∧ (∀ c, σ0 c ≠ .free → τ c = σ0 c)) ∧
    ∃ k τ, Reach rows k σ0 τ ∧ Closed rows τ := by
  refine ⟨fun k τ hr => ?_, ?_⟩
  · have hni := reach_noInfeasible hr h0
    exact ⟨hni, fun ht => (closed_iff rows τ).mpr ⟨hni, ht⟩,
           reach_length (mem_allCols rows) hr, reach_keeps hr⟩
  · obtain ⟨k, τ, hr, ht⟩ :=
      exists_terminal rows (mem_allCols rows) (countFree σ0 (allCols rows) + 1) σ0
        (Nat.lt_succ_self _)
    exact ⟨k, τ, hr, (closed_iff rows τ).mpr ⟨reach_noInfeasible hr h0, ht⟩⟩

/-! ## Statement 1: a fixing never fails -/

/-- Fixing a free column of a closed state, at any value, leaves no row infeasible. -/
theorem fix_noInfeasible {rows : Sys} {σ : Asg} (hσ : Closed rows σ) {j : Nat}
    (hj : σ j = .free) (v : St) : NoInfeasible rows (upd σ j v) := by
  intro S hS hinf
  rcases hσ S hS with ⟨k, hk, h1⟩ | ⟨k, hk, m, hm, hne, hk1, hm1⟩
  · have hkj : k ≠ j := by intro e; subst e; rw [hj] at h1; cases h1
    have := hinf k hk; rw [upd_ne σ v hkj, h1] at this; cases this
  · by_cases hkj : k = j
    · subst hkj
      have hmk : m ≠ k := fun e => hne e.symm
      have := hinf m hm; rw [upd_ne σ v hmk, hm1] at this; cases this
    · have := hinf k hk; rw [upd_ne σ v hkj, hk1] at this; cases this

/-- **Statement 1.** From a closed state, fix any free column `j` at any value `v` (0 or 1,
    in fact any) and propagate in any order: no row is ever infeasible, a propagation that
    stops ends closed, it stops within `countFree` steps, it keeps every fixed column
    (the fixing of `j` included), and a propagation that stops exists. -/
theorem fix_never_fails (rows : Sys) (σ : Asg) (hσ : Closed rows σ) (j : Nat)
    (hj : σ j = .free) (v : St) :
    (∀ k τ, Reach rows k (upd σ j v) τ →
        NoInfeasible rows τ ∧ (Terminal rows τ → Closed rows τ) ∧
        k ≤ countFree (upd σ j v) (allCols rows) ∧
        (∀ c, upd σ j v c ≠ .free → τ c = upd σ j v c)) ∧
    ∃ k τ, Reach rows k (upd σ j v) τ ∧ Closed rows τ :=
  propagate_sound rows (upd σ j v) (fix_noInfeasible hσ hj v)

/-! ## Statement 2: the end point satisfies every row -/

/-- The 0/1 value of a column (a column fixed at 1 is 1, every other column 0). -/
def val (σ : Asg) (j : Nat) : Nat := if σ j = .one then 1 else 0

def rowSum (x : Nat → Nat) : Row → Nat
  | [] => 0
  | j :: S => x j + rowSum x S

theorem le_rowSum (x : Nat → Nat) : ∀ (S : Row) (j : Nat), j ∈ S → x j ≤ rowSum x S
  | [], _, h => nomatch h
  | k :: S, j, h => by
    simp only [rowSum]
    rcases List.mem_cons.mp h with e | e
    · subst e; omega
    · have := le_rowSum x S j e; omega

/-- **Statement 2.** A closed state with no free column in the rows has, in every row, a
    column at 1; so the values satisfy `Σ_{j ∈ S} x_j ≥ 1` (a repeated column only adds). -/
theorem closed_nofree_satisfies (rows : Sys) (σ : Asg) (hc : Closed rows σ)
    (hnf : ∀ S ∈ rows, ∀ j ∈ S, σ j ≠ .free) :
    ∀ S ∈ rows, (∃ j ∈ S, σ j = .one) ∧ 1 ≤ rowSum (val σ) S := by
  intro S hS
  have hone : ∃ j ∈ S, σ j = .one := by
    rcases hc S hS with h | ⟨j, hj, _, _, _, hf, _⟩
    · exact h
    · exact absurd hf (hnf S hS j hj)
  refine ⟨hone, ?_⟩
  obtain ⟨j, hj, h1⟩ := hone
  have := le_rowSum (val σ) S j hj
  simp only [val, h1, ite_eq_left] at this
  exact this

/-! ## The dive over columns `0 … n−1` -/

/-- One round of the dive: from a closed state, fix a free column `j < n` at 0 or 1, then
    propagate (any order) until nothing is forced. -/
inductive DiveStep (rows : Sys) (n : Nat) : Asg → Asg → Prop
  | fix {σ τ : Asg} (j : Nat) (v : St) (k : Nat) :
      Closed rows σ → j < n → σ j = .free → (v = .zero ∨ v = .one) →
      Reach rows k (upd σ j v) τ → Terminal rows τ → DiveStep rows n σ τ

/-- `r` rounds of the dive. -/
inductive Dive (rows : Sys) (n : Nat) : Nat → Asg → Asg → Prop
  | stop (σ : Asg) : Dive rows n 0 σ σ
  | round {σ σ' τ : Asg} {r : Nat} :
      DiveStep rows n σ σ' → Dive rows n r σ' τ → Dive rows n (r + 1) σ τ

theorem diveStep_closed {rows : Sys} {n : Nat} {σ τ : Asg} (h : DiveStep rows n σ τ) :
    Closed rows τ := by
  cases h with
  | fix j v k hc _ hj _ hr ht => exact ((fix_never_fails rows σ hc j hj v).1 k τ hr).2.1 ht

/-- Every round fixes at least one more column among `0 … n−1`. -/
theorem dive_round_shrinks {rows : Sys} {n : Nat} {σ τ : Asg} (h : DiveStep rows n σ τ) :
    countFree τ (List.range n) < countFree σ (List.range n) := by
  cases h with
  | fix j v k _ hjn hj hv hr _ =>
    have hvf : v ≠ .free := by rcases hv with e | e <;> (subst e; intro e'; cases e')
    have hmono : ∀ c, τ c = .free → σ c = .free := by
      intro c hc
      have h' := reach_free_mono hr c hc
      by_cases e : c = j
      · subst e; rw [upd_same] at h'; exact absurd h' hvf
      · rw [upd_ne σ v e] at h'; exact h'
    have hτj : τ j = v := by
      have := reach_keeps hr j (by rw [upd_same]; exact hvf); rw [this, upd_same]
    exact countFree_lt hmono hj (by rw [hτj]; exact hvf) (List.range n) (List.mem_range.mpr hjn)

/-- Every dive from a closed state stays closed after every round, whatever the choices,
    and has at most `countFree σ (range n)` ≤ n rounds. -/
theorem dive_closed {rows : Sys} {n r : Nat} {σ τ : Asg} (h : Dive rows n r σ τ) :
    Closed rows σ → Closed rows τ ∧ r ≤ countFree σ (List.range n) := by
  induction h with
  | stop => exact fun hc => ⟨hc, Nat.zero_le _⟩
  | round hs _ ih =>
    intro _
    have h1 := ih (diveStep_closed hs)
    have h2 := dive_round_shrinks hs
    exact ⟨h1.1, by omega⟩

/-- A dive from a closed state can always be carried on to the end (no free column < n). -/
theorem dive_exists (rows : Sys) (n : Nat) :
    ∀ (m : Nat) (σ : Asg), countFree σ (List.range n) < m → Closed rows σ →
      ∃ r τ, Dive rows n r σ τ ∧ ∀ j, j < n → τ j ≠ .free
  | 0, _, hm, _ => absurd hm (Nat.not_lt_zero _)
  | m + 1, σ, hm, hc => by
    by_cases hall : ∀ j, j < n → σ j ≠ .free
    · exact ⟨0, σ, Dive.stop σ, hall⟩
    · have hex : ∃ j, j < n ∧ σ j = .free :=
        Classical.byContradiction fun hno =>
          hall (fun j hj hf => hno ⟨j, hj, hf⟩)
      obtain ⟨j, hjn, hj⟩ := hex
      obtain ⟨k, τ, hr, hcτ⟩ := (fix_never_fails rows σ hc j hj .zero).2
      have ht : Terminal rows τ := ((closed_iff rows τ).mp hcτ).2
      have hs : DiveStep rows n σ τ := DiveStep.fix j .zero k hc hjn hj (Or.inl rfl) hr ht
      have hlt := dive_round_shrinks hs
      obtain ⟨r, ρ, hd, hend⟩ := dive_exists rows n m τ (by omega) hcτ
      exact ⟨r + 1, ρ, Dive.round hs hd, hend⟩

/-- The end of a dive satisfies every covering row (columns of the rows are `< n`). -/
theorem dive_end_satisfies {rows : Sys} {n r : Nat} (hn : ∀ S ∈ rows, ∀ j ∈ S, j < n)
    {σ τ : Asg} (hσ : Closed rows σ) (hd : Dive rows n r σ τ)
    (hend : ∀ j, j < n → τ j ≠ .free) :
    ∀ S ∈ rows, (∃ j ∈ S, τ j = .one) ∧ 1 ≤ rowSum (val τ) S :=
  closed_nofree_satisfies rows τ (dive_closed hd hσ).1
    (fun S hS j hj => hend j (hn S hS j hj))

/-! ## Statement 3: the start from the problem's own bounds -/

def allFree : Asg := fun _ => .free

/-- The all-free assignment is closed exactly when every row has two distinct columns. -/
theorem allFree_closed_iff (rows : Sys) :
    Closed rows allFree ↔ ∀ S ∈ rows, ∃ j ∈ S, ∃ k ∈ S, j ≠ k := by
  constructor
  · intro h S hS
    rcases h S hS with ⟨j, _, h1⟩ | ⟨j, hj, k, hk, hne, _, _⟩
    · simp [allFree] at h1
    · exact ⟨j, hj, k, hk, hne⟩
  · intro h S hS
    obtain ⟨j, hj, k, hk, hne⟩ := h S hS
    exact Or.inr ⟨j, hj, k, hk, hne, rfl, rfl⟩

theorem allFree_noInfeasible (rows : Sys) (hne : ∀ S ∈ rows, S ≠ []) :
    NoInfeasible rows allFree := by
  intro S hS hinf
  cases S with
  | nil => exact hne [] hS rfl
  | cons j S' =>
    have := hinf j (List.mem_cons_self ..)
    simp [allFree] at this

/-- A singleton row `{j}`: the all-free start is not closed, the row forces `j` to 1, and
    after that forcing the row is closed. -/
theorem singleton_forced (j : Nat) :
    Forces allFree [j] j ∧ ¬ Closed [[j]] allFree ∧ Closed [[j]] (upd allFree j .one) := by
  have hF : Forces allFree [j] j :=
    ⟨List.mem_singleton.mpr rfl, rfl, fun k hk hkj => absurd (List.mem_singleton.mp hk) hkj⟩
  refine ⟨hF, fun hc => ?_, ?_⟩
  · exact ((closed_iff _ _).mp hc).2 [j] (List.mem_singleton.mpr rfl) j hF
  · intro S hS
    rw [List.mem_singleton.mp hS]
    exact Or.inl ⟨j, List.mem_singleton.mpr rfl, upd_same _ _ _⟩

/-- A row that names one column twice, `[j, j]`, is the singleton `{j}`: it forces `j`. -/
theorem duplicate_forced (j : Nat) :
    Forces allFree [j, j] j ∧ ¬ Closed [[j, j]] allFree := by
  have hF : Forces allFree [j, j] j := by
    refine ⟨List.mem_cons_self .., rfl, fun k hk hkj => ?_⟩
    rcases List.mem_cons.mp hk with e | e
    · exact absurd e hkj
    · exact absurd (List.mem_singleton.mp e) hkj
  exact ⟨hF, fun hc => ((closed_iff _ _).mp hc).2 [j, j] (List.mem_singleton.mpr rfl) j hF⟩

/-- **Statement 3.** With non-empty rows, propagation from the all-free start never makes a
    row infeasible (any order), and ends closed. -/
theorem start_never_fails (rows : Sys) (hne : ∀ S ∈ rows, S ≠ []) :
    (∀ k τ, Reach rows k allFree τ →
        NoInfeasible rows τ ∧ (Terminal rows τ → Closed rows τ) ∧
        k ≤ countFree allFree (allCols rows)) ∧
    ∃ k τ, Reach rows k allFree τ ∧ Closed rows τ := by
  have h := propagate_sound rows allFree (allFree_noInfeasible rows hne)
  exact ⟨fun k τ hr => ⟨(h.1 k τ hr).1, (h.1 k τ hr).2.1, (h.1 k τ hr).2.2.1⟩, h.2⟩

/-- **The whole dive of a covering model.** Non-empty rows over columns `< n`: propagation
    from the problem's own bounds reaches a closed state `ρ`; every dive from `ρ`, whatever
    its choices, is closed after every round and at its end satisfies every row; and a dive
    that ends (no free column < n) exists. -/
theorem covering_dive_never_fails (rows : Sys) (n : Nat) (hne : ∀ S ∈ rows, S ≠ [])
    (hn : ∀ S ∈ rows, ∀ j ∈ S, j < n) :
    ∃ k ρ, Reach rows k allFree ρ ∧ Closed rows ρ ∧
      (∀ r τ, Dive rows n r ρ τ → Closed rows τ ∧
          ((∀ j, j < n → τ j ≠ .free) → ∀ S ∈ rows, 1 ≤ rowSum (val τ) S)) ∧
      ∃ r τ, Dive rows n r ρ τ ∧ ∀ j, j < n → τ j ≠ .free := by
  obtain ⟨k, ρ, hr, hc⟩ := (start_never_fails rows hne).2
  refine ⟨k, ρ, hr, hc, fun r τ hd => ⟨(dive_closed hd hc).1, fun hend S hS =>
    (dive_end_satisfies hn hc hd hend S hS).2⟩, ?_⟩
  exact dive_exists rows n (countFree ρ (List.range n) + 1) ρ (Nat.lt_succ_self _) hc

/-! ## Statement 4 (a): an empty row -/

/-- **Statement 4 (a).** A system with an empty row has that row infeasible under every
    assignment, so no state is closed, and no 0/1 point satisfies it (its sum is 0). -/
theorem empty_row_fails (rows : Sys) (h : [] ∈ rows) :
    ∀ σ : Asg, Infeasible σ [] ∧ ¬ NoInfeasible rows σ ∧ ¬ Closed rows σ ∧
      ∀ x : Nat → Nat, ¬ 1 ≤ rowSum x [] := by
  intro σ
  have hinf : Infeasible σ [] := fun _ hj => nomatch hj
  refine ⟨hinf, fun hn => hn [] h hinf, fun hc => ?_, fun x hx => ?_⟩
  · rcases hc [] h with ⟨_, hj, _⟩ | ⟨_, hj, _⟩ <;> exact nomatch hj
  · simp [rowSum] at hx

/-- The smallest instance: one empty row. -/
theorem empty_row_example : ¬ NoInfeasible [[]] allFree ∧ ¬ Closed [[]] allFree :=
  ⟨(empty_row_fails [[]] (List.mem_singleton.mpr rfl) allFree).2.1,
   (empty_row_fails [[]] (List.mem_singleton.mpr rfl) allFree).2.2.1⟩

/-! ## Statement 4 (b): one packing row beside covering rows -/

namespace Mixed

/-- A covering row `Σ_{j∈S} x_j ≥ 1`, or a packing row `x_a + x_b ≤ 1`. -/
inductive MRow | cover (S : List Nat) | pack (a b : Nat)
  deriving DecidableEq

def Infeasible (σ : Asg) : MRow → Prop
  | .cover S => ∀ j ∈ S, σ j = .zero
  | .pack a b => σ a = .one ∧ σ b = .one

/-- Bound propagation: a covering row forces its last non-zero free column to 1; a packing
    row with one column at 1 forces the other (free) column to 0. -/
def Forces (σ : Asg) : MRow → Nat → St → Prop
  | .cover S, j, v => v = .one ∧ j ∈ S ∧ σ j = .free ∧ ∀ k ∈ S, k ≠ j → σ k = .zero
  | .pack a b, j, v =>
      v = .zero ∧ ((j = a ∧ σ a = .free ∧ σ b = .one) ∨ (j = b ∧ σ b = .free ∧ σ a = .one))

def Closed (rows : List MRow) (σ : Asg) : Prop :=
  ∀ r ∈ rows, ¬ Infeasible σ r ∧ ∀ j v, ¬ Forces σ r j v

def Terminal (rows : List MRow) (σ : Asg) : Prop := ∀ r ∈ rows, ∀ j v, ¬ Forces σ r j v

inductive Step (rows : List MRow) : Asg → Asg → Prop
  | force {σ : Asg} (r : MRow) (j : Nat) (v : St) :
      r ∈ rows → Forces σ r j v → Step rows σ (upd σ j v)

inductive Reach (rows : List MRow) : Nat → Asg → Asg → Prop
  | refl (σ : Asg) : Reach rows 0 σ σ
  | step {σ σ' τ : Asg} {k : Nat} : Step rows σ σ' → Reach rows k σ' τ → Reach rows (k + 1) σ τ

/-- The 0/1 point satisfies the row. -/
def Satisfies (x : Nat → Nat) : MRow → Prop
  | .cover S => 1 ≤ rowSum x S
  | .pack a b => x a + x b ≤ 1

theorem forces_free {σ : Asg} {r : MRow} {j : Nat} {v : St} (h : Forces σ r j v) :
    σ j = .free := by
  cases r with
  | cover S => simp only [Forces] at h; exact h.2.2.1
  | pack a b =>
    simp only [Forces] at h
    rcases h.2 with ⟨e, h1, _⟩ | ⟨e, h1, _⟩ <;> (subst e; exact h1)

theorem step_keeps {rows : List MRow} {σ σ' : Asg} (h : Step rows σ σ') :
    ∀ c, σ c ≠ .free → σ' c = σ c := by
  cases h with
  | force r j v _ hF =>
    intro c hc
    have hcj : c ≠ j := by intro e; subst e; exact hc (forces_free hF)
    exact upd_ne σ v hcj

theorem reach_keeps {rows : List MRow} {k : Nat} {σ τ : Asg} (h : Reach rows k σ τ) :
    ∀ c, σ c ≠ .free → τ c = σ c := by
  induction h with
  | refl => exact fun _ _ => rfl
  | step hs _ ih =>
    intro c hc
    have e := step_keeps hs c hc
    rw [ih c (by rw [e]; exact hc), e]

/-- The counterexample: `x0 + x1 ≤ 1`, `x0 + x2 ≥ 1`, `x1 + x2 ≥ 1`. -/
def ex : List MRow := [.pack 0 1, .cover [0, 2], .cover [1, 2]]

theorem m0 : MRow.pack 0 1 ∈ ex := by simp [ex]
theorem m1 : MRow.cover [0, 2] ∈ ex := by simp [ex]
theorem m2 : MRow.cover [1, 2] ∈ ex := by simp [ex]

/-- The model is feasible: `x = (0, 0, 1)` satisfies every row. -/
theorem ex_feasible : ∀ r ∈ ex, Satisfies (fun j => if j = 2 then 1 else 0) r := by
  intro r hr
  simp only [ex, List.mem_cons, List.mem_nil_iff, or_false] at hr
  rcases hr with rfl | rfl | rfl <;> simp [Satisfies, rowSum]

theorem cover_force1 {τ : Asg} {a b : Nat} (ha : τ a = .free) (hb : τ b = .zero) :
    Forces τ (.cover [a, b]) a .one := by
  refine ⟨rfl, List.mem_cons_self .., ha, fun k hk hka => ?_⟩
  rcases List.mem_cons.mp hk with e | e
  · exact absurd e hka
  · rw [List.mem_singleton.mp e]; exact hb

theorem cover_inf {τ : Asg} {a b : Nat} (ha : τ a = .zero) (hb : τ b = .zero) :
    Infeasible τ (.cover [a, b]) := by
  intro k hk
  rcases List.mem_cons.mp hk with e | e
  · rw [e]; exact ha
  · rw [List.mem_singleton.mp e]; exact hb

/-- The start is closed: every covering row has two free columns, the packing row has no
    column at 1. -/
theorem ex_start_closed : Closed ex allFree := by
  intro r hr
  simp only [ex, List.mem_cons, List.mem_nil_iff, or_false] at hr
  rcases hr with rfl | rfl | rfl
  · refine ⟨fun h => ?_, fun j v h => ?_⟩
    · simp [Infeasible, allFree] at h
    · simp [Forces, allFree] at h
  · refine ⟨fun h => ?_, fun j v h => ?_⟩
    · have := h 0 (by simp); simp [allFree] at this
    · simp only [Forces] at h
      obtain ⟨_, hj, _, hall⟩ := h
      rcases List.mem_cons.mp hj with e | e
      · have := hall 2 (by simp) (by rw [e]; decide); simp [allFree] at this
      · have := hall 0 (by simp) (by rw [List.mem_singleton.mp e]; decide)
        simp [allFree] at this
  · refine ⟨fun h => ?_, fun j v h => ?_⟩
    · have := h 1 (by simp); simp [allFree] at this
    · simp only [Forces] at h
      obtain ⟨_, hj, _, hall⟩ := h
      rcases List.mem_cons.mp hj with e | e
      · have := hall 2 (by simp) (by rw [e]; decide); simp [allFree] at this
      · have := hall 1 (by simp) (by rw [List.mem_singleton.mp e]; decide)
        simp [allFree] at this

/-- Any state with column 2 at 0 at which nothing is forced has an infeasible row. -/
theorem ex_stuck (τ : Asg) (h2 : τ 2 = .zero) (ht : Terminal ex τ) :
    ∃ r ∈ ex, Infeasible τ r := by
  cases h0 : τ 0 <;> cases h1 : τ 1
  -- (0, 0), (0, 1): the row x0 + x2 ≥ 1 is infeasible
  · exact ⟨_, m1, cover_inf h0 h2⟩
  · exact ⟨_, m1, cover_inf h0 h2⟩
  -- (0, free): x1 + x2 ≥ 1 forces x1
  · exact absurd (cover_force1 h1 h2) (ht _ m2 1 .one)
  -- (1, 0): x1 + x2 ≥ 1 infeasible
  · exact ⟨_, m2, cover_inf h1 h2⟩
  -- (1, 1): the packing row is infeasible
  · exact ⟨_, m0, ⟨h0, h1⟩⟩
  -- (1, free): x1 + x2 ≥ 1 forces x1
  · exact absurd (cover_force1 h1 h2) (ht _ m2 1 .one)
  -- (free, ·): x0 + x2 ≥ 1 forces x0
  · exact absurd (cover_force1 h0 h2) (ht _ m1 0 .one)
  · exact absurd (cover_force1 h0 h2) (ht _ m1 0 .one)
  · exact absurd (cover_force1 h0 h2) (ht _ m1 0 .one)

/-- **Statement 4 (b).** In the feasible model `ex`, the all-free start is closed and column 2
    is free; fixing it at 0 and propagating, in any order, never reaches a closed state: every
    propagation that stops has an infeasible row; and one order (force x0 = 1, then the
    packing row forces x1 = 0) is exhibited, ending with `x1 + x2 ≥ 1` infeasible. -/
theorem packing_fix_fails :
    Closed ex allFree ∧ allFree 2 = .free ∧
    (∀ k τ, Reach ex k (upd allFree 2 .zero) τ → Terminal ex τ → ∃ r ∈ ex, Infeasible τ r) ∧
    (∀ k τ, Reach ex k (upd allFree 2 .zero) τ → ¬ Closed ex τ) ∧
    Reach ex 2 (upd allFree 2 .zero) (upd (upd (upd allFree 2 .zero) 0 .one) 1 .zero) ∧
    Infeasible (upd (upd (upd allFree 2 .zero) 0 .one) 1 .zero) (.cover [1, 2]) := by
  have hstuck : ∀ k τ, Reach ex k (upd allFree 2 .zero) τ → Terminal ex τ →
      ∃ r ∈ ex, Infeasible τ r := by
    intro k τ hr ht
    have h2 : τ 2 = .zero := by
      rw [reach_keeps hr 2 (by decide)]; rfl
    exact ex_stuck τ h2 ht
  refine ⟨ex_start_closed, rfl, hstuck, fun k τ hr hc => ?_, ?_, ?_⟩
  · obtain ⟨r, hr', hinf⟩ := hstuck k τ hr (fun r hr' => (hc r hr').2)
    exact (hc r hr').1 hinf
  · refine Reach.step (Step.force _ 0 .one m1 (cover_force1 (by decide) (by decide))) ?_
    refine Reach.step (Step.force (.pack 0 1) 1 .zero m0 ?_) (Reach.refl _)
    exact ⟨rfl, Or.inr ⟨rfl, by decide, by decide⟩⟩
  · exact cover_inf (by decide) (by decide)

end Mixed

end FixPropagateCovering

#print axioms FixPropagateCovering.rowOk_iff
#print axioms FixPropagateCovering.closed_iff
#print axioms FixPropagateCovering.propagate_sound
#print axioms FixPropagateCovering.fix_never_fails
#print axioms FixPropagateCovering.closed_nofree_satisfies
#print axioms FixPropagateCovering.dive_closed
#print axioms FixPropagateCovering.dive_round_shrinks
#print axioms FixPropagateCovering.dive_exists
#print axioms FixPropagateCovering.dive_end_satisfies
#print axioms FixPropagateCovering.allFree_closed_iff
#print axioms FixPropagateCovering.singleton_forced
#print axioms FixPropagateCovering.duplicate_forced
#print axioms FixPropagateCovering.start_never_fails
#print axioms FixPropagateCovering.covering_dive_never_fails
#print axioms FixPropagateCovering.empty_row_fails
#print axioms FixPropagateCovering.empty_row_example
#print axioms FixPropagateCovering.Mixed.ex_feasible
#print axioms FixPropagateCovering.Mixed.packing_fix_fails
#print axioms FixPropagateCovering.Mixed.ex_start_closed
#print axioms FixPropagateCovering.Mixed.ex_stuck
