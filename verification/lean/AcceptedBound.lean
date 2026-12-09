/-
  AcceptedBound.lean — exact-arithmetic mathematics behind the proven bound of the search tree
  and its check against the incumbent (SPECIFICATION-v0.2.md §4.4, step STB-03.6), written
  for the fix pass of the closing review of group STB-03
  (verification/implementation/handoff/review-stb03-group/report.md, findings 1 and 2, the
  open finding of STB-03.6, and the tolerance case T1 of answer 1a).

  Everything here is over `Rat`; there is no floating point.  Core Lean only (no Mathlib).
  Check with:  lean verification/lean/AcceptedBound.lean

  The model.
  * The search splits the feasible set into parts (the nodes still open, those in flight, and
    what left the search unexplored).  A part is a list of the objective values of the
    feasible points it holds (`pts`) and what the tree recorded for it.
  * `Part.claim b pts`: the tree holds the number `b` for the part, a claimed lower bound.
    The claim is *valid* when `b ≤ x` for every `x` in `pts`.  An engine's wrong answer is an
    invalid claim; the tree cannot see which claims are valid.
  * `Part.closedAt zt pts` (objective step only): the part was closed at the step cutoff of
    the incumbent `zt` of that time, and what was handed over is `+∞` (`handedOver`); its
    meaning is "no point below `zt`", valid when `zt ≤ x` for every `x` in `pts`.
  * The incumbent is a feasible point: its objective `z` is in the `pts` of some part.
  * Objective step `s > 0`: every feasible objective differs from `z` by a whole multiple of
    `s` (`OnLattice`).  The cutoff is `z − s + ε` with `0 < ε` (the code's
    `1e-9·max(1, |z|)`); the gap's slack is any `slack ≥ 0` (`Gap.slack(for:)`).

  Map: theorem → finding → code it backs.
  * L1 `lowest_le_every_point`, `contradiction_names_an_invalid_part` — the premise of the
    check: with valid claims the smallest claim is at most every feasible objective, so a
    smallest claim above `z + slack` proves that a claim is invalid
    (`SearchTree.acceptedBound`, `SearchTree.checkBound`).
  * L2a `held_bound_is_no_bound` — finding 2 (a), refuted claim: the bound "held" after a
    refusal (the last accepted minimum, 9.5 in `AcceptedBoundTests`) is not a lower bound,
    in a world where exactly one claim the tree ever saw is invalid; the minimum is 9.2.
    `no_finite_bound_after_a_contradiction`, `no_finite_bound_from_the_history`: from what the
    tree holds, no finite number is a bound once its parts contradict the incumbent.
    Backs: a refusal leaves the proven bound at `−∞` (`SearchTree.checkBound`).
  * L2b `accepted_after_refusal_is_no_bound`, `a_remaining_invalid_part_taints_every_later_minimum`
    — finding 2 (b), refuted claim: a minimum accepted after a refusal is not a bound (the
    numbers of the review's item 5, second bullet: accepted 8.2, minimum 8).
    Backs: the refusal is kept for the rest of the search (no release on acceptance).
  * L3a `on_lattice_not_below`, `closed_at_step_cutoff_holds_nothing_better` — a part whose
    valid bound reaches the step cutoff of `z` holds no point below `z`.
  * L3b `absorb_check_unsound_under_step` — counterexample: at the end of a healthy search
    under a step every part left can be above the incumbent (`AcceptedBoundTests`' numbers:
    the incumbent's leaf closed at the cutoff, 12.5 open, incumbent 10).  Backs: no check at
    `absorb` under a step, also after the repair of finding 1.
  * L3c `new_incumbent_lies_in_a_claimed_part`, `check_at_an_arriving_incumbent_is_sound` —
    an incumbent better than every incumbent at which a part was closed lies in a part with a
    claim, so the check is sound where an incumbent arrives, under a step as well (the open
    finding of STB-03.6, `AcceptedBoundFindingTests`).  Backs: `checkBound` at
    `offerIncumbent` under a step, on the smallest claim (`SearchTree.partsMinimum`).
  * L3d `reported_is_a_lower_bound` — finding 1's repair: the bound reported under a step,
    `z` when the smallest claim reaches the cutoff and `min(smallest claim, z)` below it, is
    at most every feasible objective (`SearchTree.partsBound`, and `BranchAndBound` without
    the override that put the incumbent's objective in its place).
    `override_counterexample`: the override's number, the incumbent 2.5, is above a point
    at 1.5 that the checked bound 1 of a `.cutoff` node does not exclude (the review's
    finding 1).
  * L5 `t1_*` — the tolerance case T1 of answer 1a: a point admitted within the feasibility
    tolerance lies below a valid bound by more than the gap's slack (c0 = 3000, cost −1000 on
    the integer column, the row 0.1·x + y ≤ 0.29999995).  It is the measured cost of the
    check on healthy input (K1 of the review); nothing is repaired by it.

  Nothing here is weakened: every statement is the claim as the code relies on it, or its
  negation where the claim was false (L2a, L2b, L3b, the override).
-/

namespace AcceptedBound

/-! ## Parts, validity, the smallest claim -/

/-- A part of the search: a claimed lower bound `b` with the objectives of the feasible points
in the part, or (objective step) a part closed at the cutoff of the incumbent `zt`. -/
inductive Part where
  | claim (b : Rat) (pts : List Rat)
  | closedAt (zt : Rat) (pts : List Rat)

/-- The objectives of the feasible points of a part. -/
def Part.pts : Part → List Rat
  | .claim _ pts => pts
  | .closedAt _ pts => pts

/-- A part's record is valid: a claim is at most each of its points; a part closed at the
step cutoff of `zt` holds no point below `zt`. -/
def Part.Valid : Part → Prop
  | .claim b pts => ∀ x ∈ pts, b ≤ x
  | .closedAt zt pts => ∀ x ∈ pts, zt ≤ x

/-- The smallest claim of a list of parts; `none` when no part carries a claim (what the code
reads as `+∞`). -/
def lowest : List Part → Option Rat
  | [] => none
  | .claim b _ :: ps =>
    match lowest ps with
    | none => some b
    | some m => some (min b m)
  | .closedAt _ _ :: ps => lowest ps

/-- `x` is the objective of a feasible point of one of the parts. -/
def InSome (parts : List Part) (x : Rat) : Prop := ∃ p ∈ parts, x ∈ p.pts

theorem lowest_le_claim : ∀ (parts : List Part) (b : Rat) (pts : List Rat),
    Part.claim b pts ∈ parts → ∃ m, lowest parts = some m ∧ m ≤ b := by
  intro parts
  induction parts with
  | nil => intro b pts h; simp at h
  | cons p ps ih =>
    intro b pts h
    cases p with
    | claim b' pts' =>
      simp only [List.mem_cons] at h
      rcases h with h | h
      · cases h
        cases hl : lowest ps with
        | none => exact ⟨b, by simp [lowest, hl], by grind⟩
        | some m => exact ⟨min b m, by simp [lowest, hl], by grind⟩
      · obtain ⟨m, hm, hle⟩ := ih b pts h
        exact ⟨min b' m, by simp [lowest, hm], by grind⟩
    | closedAt zt pts' =>
      simp only [List.mem_cons] at h
      rcases h with h | h
      · cases h
      · obtain ⟨m, hm, hle⟩ := ih b pts h
        exact ⟨m, by simp [lowest, hm], hle⟩

/-! ## L1. The premise of the check -/

/-- L1. With valid claims and no part closed at a step cutoff, the smallest claim is at most
the objective of every feasible point. -/
theorem lowest_le_every_point (parts : List Part)
    (hclaims : ∀ p ∈ parts, ∃ b pts, p = Part.claim b pts)
    (hvalid : ∀ p ∈ parts, p.Valid) (x : Rat) (hx : InSome parts x) :
    ∃ m, lowest parts = some m ∧ m ≤ x := by
  obtain ⟨p, hp, hxp⟩ := hx
  obtain ⟨b, pts, rfl⟩ := hclaims p hp
  obtain ⟨m, hm, hle⟩ := lowest_le_claim parts b pts hp
  have hv : ∀ y ∈ pts, b ≤ y := hvalid _ hp
  exact ⟨m, hm, by have := hv x hxp; grind⟩

/-- L1, the check's conclusion: when the incumbent's point lies in one of the parts and the
smallest claim is above its objective by more than a nonnegative slack, some part's record
is invalid. -/
theorem contradiction_names_an_invalid_part (parts : List Part)
    (hclaims : ∀ p ∈ parts, ∃ b pts, p = Part.claim b pts)
    (z slack m : Rat) (hslack : 0 ≤ slack) (hz : InSome parts z)
    (hm : lowest parts = some m) (habove : z + slack < m) :
    ∃ p ∈ parts, ¬ p.Valid := by
  apply Classical.byContradiction
  intro h
  have hvalid : ∀ p ∈ parts, p.Valid := by
    intro p hp
    apply Classical.byContradiction
    intro hn
    exact h ⟨p, hp, hn⟩
  obtain ⟨m', hm', hle⟩ := lowest_le_every_point parts hclaims hvalid z hz
  rw [hm] at hm'
  cases hm'
  grind

/-! ## L2a. The bound held after a refusal (finding 2 (a)) -/

/-- The test's tree (`AcceptedBoundTests.aFinishedNodeThatPutsEveryPartAboveTheIncumbentRaisesNoBound`):
the root (bound 0) has the children A = 9 and B = 9.5; A finishes with the child A' = 10.5,
B with the child B' = 10.6; the incumbent is 10, the slack at 10 is 1/1000.  At the first
finish the parts are {A', B} and their smallest claim 9.5 is accepted; at the second they are
{A', B'} and 10.5 is refused, and the tree held 9.5.  In the world below the incumbent's point
and a point at 9.2 lie in A'.  Every claim the tree ever saw is valid except A''s, and the
minimum 9.2 is below the held 9.5. -/
theorem held_bound_is_no_bound :
    let ptsA' : List Rat := [10, 46/5]
    let ptsB' : List Rat := []
    -- the claims of the history, each with the points of its part (a parent's part is the
    -- union of its children's)
    let root := Part.claim 0 (ptsA' ++ ptsB')
    let A := Part.claim 9 ptsA'
    let B := Part.claim (19/2) ptsB'
    let A' := Part.claim (21/2) ptsA'
    let B' := Part.claim (53/5) ptsB'
    -- what the tree did: accepted 9.5 at the first finish, refused at the second
    lowest [A', B] = some (19/2) ∧ (19/2 : Rat) ≤ 10 + 1/1000 ∧
    lowest [A', B'] = some (21/2) ∧ (10 : Rat) + 1/1000 < 21/2 ∧
    -- the world: the incumbent's point is in A'; every claim but A''s is valid
    (10 : Rat) ∈ ptsA' ∧ root.Valid ∧ A.Valid ∧ B.Valid ∧ B'.Valid ∧ ¬ A'.Valid ∧
    -- the held 9.5 is above the minimum 9.2: it is not a lower bound
    (46/5 : Rat) ∈ ptsA' ∧ (46/5 : Rat) < 19/2 := by
  simp only [lowest, Part.Valid, List.mem_cons, List.not_mem_nil, List.append_nil]
  refine ⟨by simp only [Option.some.injEq]; grind, by grind, by simp only [Option.some.injEq]; grind,
    by grind, by simp, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro x hx; grind
  · intro x hx; grind
  · intro x hx; grind
  · intro x hx; grind
  · intro h; have := h 10 (by simp); grind
  · simp
  · grind

/-- L2a, in general: from the claims the tree holds when they contradict the incumbent, no
finite number is a bound.  For every `v` there is a world in which the incumbent's point lies
in the first part, every other part's claim is valid, and a point lies below `v`. -/
theorem no_finite_bound_after_a_contradiction (others : List Rat) (z v : Rat) :
    ∃ ptsFirst : List Rat,
      z ∈ ptsFirst ∧ (∃ x ∈ ptsFirst, x < v) ∧
      ∀ c ∈ others, (Part.claim c []).Valid := by
  refine ⟨[z, min z v - 1], by simp, ⟨min z v - 1, by simp, by grind⟩, ?_⟩
  intro c _ x hx
  simp at hx

/-- L2a, with the history: in the test's tree the claims on the path to the incumbent's part
(the root, A and A') can all be invalid together, while B and B' are valid; then the minimum
is below any `v`.  Nothing the tree saw tells this world from the one of
`held_bound_is_no_bound`. -/
theorem no_finite_bound_from_the_history (v : Rat) :
    let ptsA' : List Rat := [10, min 10 v - 1]
    (10 : Rat) ∈ ptsA' ∧ (Part.claim (19/2) []).Valid ∧ (Part.claim (53/5) []).Valid ∧
      ∃ x ∈ ptsA', x < v := by
  simp only [Part.Valid, List.mem_cons, List.not_mem_nil]
  refine ⟨by simp, by intro x hx; grind, by intro x hx; grind, ⟨min 10 v - 1, by simp, by grind⟩⟩

/-! ## L2b. A minimum accepted after a refusal (finding 2 (b)) -/

/-- The review's item 5, second bullet: `begin` with the parts N = 9 and P = 10.5, no
incumbent: 9 is accepted.  N is taken; the incumbent 8.5 arrives (slack 8.5/10000): the parts
{N, P} are above it and the bound is refused.  N finishes with a child C = 8.2: the parts
{C, P} have the smallest claim 8.2, within the slack of 8.5, and as built it is accepted
again.  In the world below the incumbent's point and a point at 8 lie in P; P's claim is the
only invalid one, and the accepted 8.2 is above the minimum 8. -/
theorem accepted_after_refusal_is_no_bound :
    let ptsP : List Rat := [17/2, 8]
    let N := Part.claim 9 []
    let P := Part.claim (21/2) ptsP
    let C := Part.claim (41/5) []
    -- refused when the incumbent arrived, accepted after N finished
    lowest [N, P] = some 9 ∧ 17/2 + 17/20000 < (9 : Rat) ∧
    lowest [C, P] = some (41/5) ∧ (41/5 : Rat) ≤ 17/2 + 17/20000 ∧
    -- the world: the incumbent's point is in P, the only invalid claim
    (17/2 : Rat) ∈ ptsP ∧ N.Valid ∧ C.Valid ∧ ¬ P.Valid ∧
    -- the accepted 8.2 is above the minimum 8
    (8 : Rat) ∈ ptsP ∧ (8 : Rat) < 41/5 := by
  simp only [lowest, Part.Valid, List.mem_cons, List.not_mem_nil]
  refine ⟨by grind, by grind, by grind, by grind, by simp, ?_, ?_, ?_, by simp, by grind⟩
  · intro x hx; grind
  · intro x hx; grind
  · intro h; have := h (17/2) (by simp); grind

/-- L2b, in general: a part whose invalid claim brought about the refusal and that is still
among the parts leaves every later smallest claim without force: for every `v`, a world in
which that part holds the incumbent's point and a point below `v`. -/
theorem a_remaining_invalid_part_taints_every_later_minimum (z v : Rat) :
    ∃ pts : List Rat, z ∈ pts ∧ ∃ x ∈ pts, x < v :=
  ⟨[z, min z v - 1], by simp, ⟨min z v - 1, by simp, by grind⟩⟩

/-! ## L3. The objective step (finding 1, the open finding of STB-03.6) -/

/-- Every feasible objective differs from `z` by a whole multiple of the step `s`. -/
def OnLattice (z s x : Rat) : Prop := ∃ k : Int, x - z = (k : Rat) * s

/-- L3a, the lattice: a point on the lattice of `z` above `z − s` is not below `z`. -/
theorem on_lattice_not_below (z s x : Rat) (hs : 0 < s) (hl : OnLattice z s x)
    (hgt : z - s < x) : z ≤ x := by
  obtain ⟨k, hk⟩ := hl
  rcases Int.lt_or_le k 0 with h | h
  · have hk1 : k ≤ -1 := by omega
    have hr : (k : Rat) ≤ -1 := by
      have := Rat.intCast_le_intCast.mpr hk1
      simpa using this
    have : (k : Rat) * s ≤ -1 * s := Rat.mul_le_mul_of_nonneg_right hr (by grind)
    grind
  · have hr : (0 : Rat) ≤ (k : Rat) := Rat.intCast_nonneg.mpr h
    have : (0 : Rat) * s ≤ (k : Rat) * s := Rat.mul_le_mul_of_nonneg_right hr (by grind)
    grind

/-- L3a: a part with a valid claim at or above the step cutoff `z − s + ε` (`0 < ε`) holds no
point below `z`. -/
theorem closed_at_step_cutoff_holds_nothing_better (z s ε b : Rat) (pts : List Rat)
    (hs : 0 < s) (hε : 0 < ε) (hlat : ∀ x ∈ pts, OnLattice z s x)
    (hvalid : (Part.claim b pts).Valid) (hcut : z - s + ε ≤ b) :
    ∀ x ∈ pts, z ≤ x := by
  intro x hx
  have hb : b ≤ x := hvalid x hx
  exact on_lattice_not_below z s x hs (hlat x hx) (by grind)

/-- L3b, counterexample: the end of a healthy search under a step (`AcceptedBoundTests`'
numbers).  Step 1, incumbent 10, its point in the leaf closed at the cutoff (`closedAt 10`),
12.5 open.  Every record is valid, every point on the lattice, and the only claim left,
12.5, is above the incumbent by more than the slack 1/1000: a check at `absorb` would refuse
a healthy search. -/
theorem absorb_check_unsound_under_step :
    let leaf := Part.closedAt 10 [10]
    let other := Part.claim (25/2) [13]
    leaf.Valid ∧ other.Valid ∧ InSome [leaf, other] 10 ∧
    (∀ x ∈ [10, (13 : Rat)], OnLattice 10 1 x) ∧
    lowest [leaf, other] = some (25/2) ∧ (10 : Rat) + 1/1000 < 25/2 := by
  simp only [Part.Valid, lowest, InSome, OnLattice, List.mem_cons, List.not_mem_nil]
  refine ⟨?_, ?_, ?_, ?_, by simp, by grind⟩
  · intro x hx; grind
  · intro x hx; grind
  · exact ⟨Part.closedAt 10 [10], by simp, by simp [Part.pts]⟩
  · intro x hx
    rcases hx with rfl | rfl | h
    · exact ⟨0, by grind⟩
    · exact ⟨3, by grind⟩
    · exact absurd h (by simp)

/-- L3c: an incumbent `z'` below every incumbent at which a part was closed lies in a part
that carries a claim, and that claim (when valid) is at most `z'`. -/
theorem new_incumbent_lies_in_a_claimed_part (parts : List Part) (z' : Rat)
    (hvalid : ∀ p ∈ parts, p.Valid)
    (hbetter : ∀ zt pts, Part.closedAt zt pts ∈ parts → z' < zt)
    (hz : InSome parts z') :
    ∃ b pts, Part.claim b pts ∈ parts ∧ b ≤ z' := by
  obtain ⟨p, hp, hzp⟩ := hz
  cases p with
  | claim b pts =>
    have hv : ∀ y ∈ pts, b ≤ y := hvalid _ hp
    exact ⟨b, pts, hp, hv z' hzp⟩
  | closedAt zt pts =>
    have hv : ∀ y ∈ pts, zt ≤ y := hvalid _ hp
    have := hv z' hzp
    have := hbetter zt pts hp
    grind

/-- L3c, the check where an incumbent arrives, under a step: if the smallest claim is above
the new incumbent by more than a nonnegative slack, some record is invalid. -/
theorem check_at_an_arriving_incumbent_is_sound (parts : List Part) (z' slack m : Rat)
    (hslack : 0 ≤ slack)
    (hbetter : ∀ zt pts, Part.closedAt zt pts ∈ parts → z' < zt)
    (hz : InSome parts z') (hm : lowest parts = some m) (habove : z' + slack < m) :
    ∃ p ∈ parts, ¬ p.Valid := by
  apply Classical.byContradiction
  intro h
  have hvalid : ∀ p ∈ parts, p.Valid := by
    intro p hp
    apply Classical.byContradiction
    intro hn
    exact h ⟨p, hp, hn⟩
  obtain ⟨b, pts, hp, hb⟩ := new_incumbent_lies_in_a_claimed_part parts z' hvalid hbetter hz
  obtain ⟨m', hm', hle⟩ := lowest_le_claim parts b pts hp
  rw [hm] at hm'
  cases hm'
  grind

/-- L3c, the case without any claim: an incumbent below every closing incumbent cannot lie in
the parts when none carries a claim. -/
theorem no_claim_no_better_incumbent (parts : List Part) (z' : Rat)
    (hvalid : ∀ p ∈ parts, p.Valid)
    (hbetter : ∀ zt pts, Part.closedAt zt pts ∈ parts → z' < zt)
    (hz : InSome parts z') (hnone : lowest parts = none) : False := by
  obtain ⟨b, pts, hp, _⟩ := new_incumbent_lies_in_a_claimed_part parts z' hvalid hbetter hz
  obtain ⟨m, hm, _⟩ := lowest_le_claim parts b pts hp
  rw [hnone] at hm
  cases hm

/-- What the tree reports under a step after the repair of finding 1: the incumbent's
objective when no part carries a claim below the cutoff `cut`, else the smaller of the
smallest claim and the incumbent's objective (`SearchTree.partsBound`, `provenBound`). -/
def reported (z cut : Rat) (parts : List Part) : Rat :=
  match lowest parts with
  | none => z
  | some m => if cut ≤ m then z else min m z

theorem claim_ge_lowest : ∀ (parts : List Part) (b : Rat) (pts : List Rat) (m : Rat),
    Part.claim b pts ∈ parts → lowest parts = some m → m ≤ b := by
  intro parts b pts m h hm
  obtain ⟨m', hm', hle⟩ := lowest_le_claim parts b pts h
  rw [hm] at hm'
  cases hm'
  exact hle

/-- L3d: the bound reported under a step is at most the objective of every feasible point,
when every record is valid, every point is on the lattice of the incumbent `z`, the cutoff is
`z − s + ε` with `0 < ε`, and every part closed at a cutoff was closed at an incumbent no
better than `z` (incumbents only come down). -/
theorem reported_is_a_lower_bound (parts : List Part) (z s ε : Rat)
    (hs : 0 < s) (hε : 0 < ε)
    (hvalid : ∀ p ∈ parts, p.Valid)
    (hlat : ∀ p ∈ parts, ∀ x ∈ p.pts, OnLattice z s x)
    (hclosed : ∀ zt pts, Part.closedAt zt pts ∈ parts → z ≤ zt)
    (x : Rat) (hx : InSome parts x) :
    reported z (z - s + ε) parts ≤ x := by
  obtain ⟨p, hp, hxp⟩ := hx
  have hrz : reported z (z - s + ε) parts ≤ z := by
    unfold reported
    cases lowest parts with
    | none => grind
    | some m => by_cases h : z - s + ε ≤ m <;> simp [h] <;> grind
  cases p with
  | closedAt zt pts =>
    have hv : ∀ y ∈ pts, zt ≤ y := hvalid _ hp
    have := hv x hxp
    have := hclosed zt pts hp
    grind
  | claim b pts =>
    have hv : ∀ y ∈ pts, b ≤ y := hvalid _ hp
    have hbx := hv x hxp
    obtain ⟨m, hm, hmb⟩ := lowest_le_claim parts b pts hp
    unfold reported
    rw [hm]
    by_cases h : z - s + ε ≤ m
    · simp only [h, ite_true]
      have hz : z ≤ x :=
        closed_at_step_cutoff_holds_nothing_better z s ε b pts hs hε
          (fun y hy => hlat _ hp y hy) hv (by grind) x hxp
      exact hz
    · simp only [h, ite_false]
      grind

/-- The override that the repair of finding 1 removes, refuted on the review's numbers: step 1,
incumbent 2.5, cutoff 1.5 + ε; a node stopped at the cutoff hands over its checked bound 1,
which is valid for a part holding a point at 1.5 (on the lattice of 2.5).  The override
reported 2.5, above that point; the repaired rule reports 1. -/
theorem override_counterexample :
    let parts := [Part.claim 1 [3/2], Part.closedAt (5/2) [5/2]]
    (∀ p ∈ parts, p.Valid) ∧ InSome parts (3/2) ∧ OnLattice (5/2) 1 (3/2) ∧
    (3/2 : Rat) < 5/2 ∧ reported (5/2) (5/2 - 1 + 1/100000000) parts = 1 := by
  simp only [Part.Valid, InSome, OnLattice, reported, lowest, List.mem_cons, List.not_mem_nil]
  refine ⟨?_, ⟨Part.claim 1 [3/2], by simp, by simp [Part.pts]⟩, ⟨-1, by grind⟩, by grind, ?_⟩
  · intro p hp
    rcases hp with rfl | rfl | h
    · intro x hx; simp at hx; grind
    · intro x hx; simp at hx; grind
    · exact absurd h (by simp)
  · have : ¬ ((5/2 : Rat) - 1 + 1/100000000 ≤ 1) := by grind
    simp only [this, ite_false]
    grind

/-! ## L5. The tolerance case T1 (answer 1a of the review) -/

/-- The model of T1: min 3000 − 1000·x + y, 1/10·x + y ≤ 29999995/10^8, x integer, y ≥ 0.
`t1_objective x y` is the objective. -/
def t1_objective (x y : Rat) : Rat := 3000 - 1000 * x + y

/-- The LP's optimum at x = 2.9999995, y = 0 is 1/2000 (5.0e-4). -/
theorem t1_lp_objective : t1_objective (29999995/10000000) 0 = 1/2000 := by
  unfold t1_objective; grind

/-- 1/2000 is a valid bound: every point of the relaxation (x real, y ≥ 0, the row) has an
objective of at least 1/2000; the integer points as well. -/
theorem t1_bound_valid (x y : Rat) (hy : 0 ≤ y) (hrow : 1/10 * x + y ≤ 29999995/100000000) :
    1/2000 ≤ t1_objective x y := by
  unfold t1_objective; grind

/-- The rounded point (3, 0) violates the row in exact arithmetic, by 5e-8, and is admitted
within the feasibility tolerance 1e-7 (the row's unit is 1, its largest coefficient). -/
theorem t1_point_admitted_not_feasible :
    29999995/100000000 < (1/10 : Rat) * 3 + 0 ∧
    (1/10 : Rat) * 3 + 0 ≤ 29999995/100000000 + 1/10000000 := by
  constructor <;> grind

/-- Its objective is 0, below the valid bound 1/2000 by more than the slack at 0, which is
1/10000 (`max(1e-6, 1e-4·max(1, |0|))`): the check refuses a valid bound. -/
theorem t1_refused : t1_objective 3 0 = 0 ∧ (0 : Rat) + 1/10000 < 1/2000 := by
  unfold t1_objective; constructor <;> grind

end AcceptedBound

#print axioms AcceptedBound.lowest_le_claim
#print axioms AcceptedBound.lowest_le_every_point
#print axioms AcceptedBound.contradiction_names_an_invalid_part
#print axioms AcceptedBound.held_bound_is_no_bound
#print axioms AcceptedBound.no_finite_bound_after_a_contradiction
#print axioms AcceptedBound.no_finite_bound_from_the_history
#print axioms AcceptedBound.accepted_after_refusal_is_no_bound
#print axioms AcceptedBound.a_remaining_invalid_part_taints_every_later_minimum
#print axioms AcceptedBound.on_lattice_not_below
#print axioms AcceptedBound.closed_at_step_cutoff_holds_nothing_better
#print axioms AcceptedBound.absorb_check_unsound_under_step
#print axioms AcceptedBound.new_incumbent_lies_in_a_claimed_part
#print axioms AcceptedBound.check_at_an_arriving_incumbent_is_sound
#print axioms AcceptedBound.no_claim_no_better_incumbent
#print axioms AcceptedBound.claim_ge_lowest
#print axioms AcceptedBound.reported_is_a_lower_bound
#print axioms AcceptedBound.override_counterexample
#print axioms AcceptedBound.t1_lp_objective
#print axioms AcceptedBound.t1_bound_valid
#print axioms AcceptedBound.t1_point_admitted_not_feasible
#print axioms AcceptedBound.t1_refused
