/-
  BranchSplit.lean — when a branch on an integer column makes progress, and why a search that
  asks for it ends (SPECIFICATION-v0.2.md §9.5, §13.17 item 79 (h); repair REP-79h).

  A node of the search holds a box: for every integer column `j` whole bounds `lo j` and
  `hi j`. The node LP hands back a value `v` for the column, and the search makes two children
  with `k = ⌊v⌋`: `x_j ≤ k` and `x_j ≥ k + 1`. The LP keeps the column's bounds within a
  tolerance only, so `v` can lie outside `[lo j, hi j]`, and `k` can then be `lo j − 1` or
  `hi j`.

  What is proved, over the integers (core Lean only, no Mathlib):
  * `S1_cover`: the two children hold every whole value of the column, whatever `k` is.
  * `S2_both_smaller`: when `lo j ≤ k` and `k + 1 ≤ hi j` (`Splits`) both children are
    nonempty in the column and strictly narrower.
  * `S2_value_left`: the LP value itself is in neither child, when it is not whole.
  * `S3_no_split_no_progress`: without `Splits` one of the two children is the whole box again.
  * `S4_search_ends`: a search tree in which every branch splits, and in which bounds may be
    tightened further on the way, has at most `2^(W + 1) − 1` nodes, `W` the sum of the widths
    of the columns at the root. For three binaries that is 15 (`S4_three_binaries`).
  * `S5_loose_search_is_unbounded`: the same claim for a search that branches without `Splits`
    is FALSE: on one column fixed at 1 there are such trees with any number of nodes. This is
    the search that did not end (the value was 1 − 1.5e-6, so `k = 0`).
  * S6, the same for bounds that need not be whole (a search whose presolve does not round the
    bounds of integer columns has them: `0.5 ≤ x`). The condition is then `Progress`,
    `lo j < k + 1` and `k < hi j`: both children are smaller than the node.
    `S6_progress_iff`: it is `Splits` on the box rounded outward; `S6_whole_bounds`: with whole
    bounds it is `Splits` itself; `S6_no_progress`: without it one child is the whole box
    again; `S6_search_ends`: the bound of S4, `W` the width of the root's box rounded outward.
  * `S6_the_whole_test_refuses_a_healthy_branch`: `Splits` read on bounds that are not whole
    is too strict: for `0.5 ≤ x ≤ 3` and the LP value 0.7 it fails, and both children are
    smaller. A search that left such a column alone would close a node with points in it.

  Where it stops: columns with both bounds (an unbounded integer column has no width); nothing
  about doubles, about the LP, or about nodes that are taken again for their iteration limit.

  Check with the 4.36.0 binary:  bin/lean BranchSplit.lean
-/

namespace BranchSplit

/-- The box of a node: whole bounds for each of its `n` integer columns. -/
structure Box (n : Nat) where
  lo : Fin n → Int
  hi : Fin n → Int

/-- The point `x` lies in the box. -/
def Mem {n : Nat} (x : Fin n → Int) (B : Box n) : Prop := ∀ j, B.lo j ≤ x j ∧ x j ≤ B.hi j

/-- `B'` is inside `B`: every bound is at least as tight (what propagation and reduced-cost
fixing do to a node's box). -/
def Inside {n : Nat} (B' B : Box n) : Prop := ∀ j, B.lo j ≤ B'.lo j ∧ B'.hi j ≤ B.hi j

/-- The child `x_j ≤ k`. -/
def down {n : Nat} (B : Box n) (j : Fin n) (k : Int) : Box n :=
  { lo := B.lo, hi := fun i => if i = j then k else B.hi i }

/-- The child `x_j ≥ k + 1`. -/
def up {n : Nat} (B : Box n) (j : Fin n) (k : Int) : Box n :=
  { lo := fun i => if i = j then k + 1 else B.lo i, hi := B.hi }

/-- What the search asks of a branch: both children have a whole value of the column. -/
def Splits (l u k : Int) : Prop := l ≤ k ∧ k + 1 ≤ u

/-! ## S1 to S3: one branch -/

/-- S1: every point of the box is in one of the two children, whatever `k` is. -/
theorem S1_cover {n : Nat} (B : Box n) (j : Fin n) (k : Int) (x : Fin n → Int)
    (hx : Mem x B) : Mem x (down B j k) ∨ Mem x (up B j k) := by
  by_cases h : x j ≤ k
  · left
    intro i
    refine ⟨(hx i).1, ?_⟩
    by_cases hi : i = j
    · subst hi; simpa [down] using h
    · simpa [down, hi] using (hx i).2
  · right
    intro i
    refine ⟨?_, (hx i).2⟩
    by_cases hi : i = j
    · subst hi; simp [up]; omega
    · simpa [up, hi] using (hx i).1

/-- S2: a branch that splits leaves both sides nonempty and strictly narrower. -/
theorem S2_both_smaller {l u k : Int} (h : Splits l u k) :
    (l ≤ k ∧ k - l < u - l) ∧ (k + 1 ≤ u ∧ u - (k + 1) < u - l) := by
  obtain ⟨h1, h2⟩ := h
  refine ⟨⟨h1, ?_⟩, ⟨h2, ?_⟩⟩ <;> omega

/-- S2: the LP value `v`, with `k = ⌊v⌋` and `v` not whole, is in neither child. -/
theorem S2_value_left {v : Rat} {k : Int} (h1 : (k : Rat) < v) (h2 : v < ((k + 1 : Int) : Rat)) :
    ¬ v ≤ (k : Rat) ∧ ¬ ((k + 1 : Int) : Rat) ≤ v :=
  ⟨Rat.not_le.mpr h1, Rat.not_le.mpr h2⟩

/-- S3: a branch that does not split gives the whole box back as one of its children. -/
theorem S3_no_split_no_progress {n : Nat} (B : Box n) (j : Fin n) (k : Int)
    (h : ¬ Splits (B.lo j) (B.hi j) k) :
    (∀ x, Mem x B → Mem x (down B j k)) ∨ (∀ x, Mem x B → Mem x (up B j k)) := by
  by_cases h1 : B.lo j ≤ k
  · left
    have h2 : B.hi j ≤ k := by
      have : ¬ k + 1 ≤ B.hi j := fun h2 => h ⟨h1, h2⟩
      omega
    intro x hx i
    refine ⟨(hx i).1, ?_⟩
    by_cases hi : i = j
    · subst hi; have := (hx i).2; simp [down]; omega
    · simpa [down, hi] using (hx i).2
  · right
    intro x hx i
    refine ⟨?_, (hx i).2⟩
    by_cases hi : i = j
    · subst hi; have := (hx i).1; simp [up]; omega
    · simpa [up, hi] using (hx i).1

/-! ## S4: the measure -/

/-- `natSum n f = f 0 + … + f (n − 1)`. -/
def natSum : (n : Nat) → (Fin n → Nat) → Nat
  | 0, _ => 0
  | n + 1, f => natSum n (fun i => f i.castSucc) + f (Fin.last n)

theorem natSum_le : ∀ (n : Nat) (f g : Fin n → Nat), (∀ j, f j ≤ g j) → natSum n f ≤ natSum n g
  | 0, _, _, _ => Nat.le_refl _
  | n + 1, _, _, h => Nat.add_le_add (natSum_le n _ _ (fun i => h i.castSucc)) (h (Fin.last n))

theorem natSum_lt : ∀ (n : Nat) (f g : Fin n → Nat) (j : Fin n), (∀ i, f i ≤ g i) → f j < g j →
    natSum n f < natSum n g
  | 0, _, _, j, _, _ => j.elim0
  | n + 1, f, g, j, h, hj => by
    by_cases hl : j = Fin.last n
    · subst hl
      exact Nat.add_lt_add_of_le_of_lt (natSum_le n _ _ (fun i => h i.castSucc)) hj
    · have hv : j.val < n := by
        have h1 := j.isLt
        have h2 : j.val ≠ n := fun h3 => hl (Fin.ext h3)
        omega
      have hc : (⟨j.val, hv⟩ : Fin n).castSucc = j := Fin.ext rfl
      exact Nat.add_lt_add_of_lt_of_le
        (natSum_lt n _ _ ⟨j.val, hv⟩ (fun i => h i.castSucc) (by rw [hc]; exact hj)) (h (Fin.last n))

/-- The sum of the widths of the columns. -/
def width {n : Nat} (B : Box n) : Nat := natSum n (fun j => (B.hi j - B.lo j).toNat)

theorem width_inside {n : Nat} {B' B : Box n} (h : Inside B' B) : width B' ≤ width B := by
  refine natSum_le n _ _ (fun j => ?_)
  have := h j
  omega

theorem width_down {n : Nat} (B : Box n) (j : Fin n) (k : Int) (h : Splits (B.lo j) (B.hi j) k) :
    width (down B j k) < width B := by
  obtain ⟨h1, h2⟩ := h
  refine natSum_lt n _ _ j (fun i => ?_) ?_
  · by_cases hi : i = j
    · subst hi; simp only [down, ite_true]; omega
    · simp only [down, ite_eq_right hi]; omega
  · simp only [down, ite_true]; omega

theorem width_up {n : Nat} (B : Box n) (j : Fin n) (k : Int) (h : Splits (B.lo j) (B.hi j) k) :
    width (up B j k) < width B := by
  obtain ⟨h1, h2⟩ := h
  refine natSum_lt n _ _ j (fun i => ?_) ?_
  · by_cases hi : i = j
    · subst hi; simp only [up, ite_true]; omega
    · simp only [up, ite_eq_right hi]; omega
  · simp only [up, ite_true]; omega

/-- A search tree whose branches all split. A child's box may be tightened before the child is
branched on (`Inside`); a leaf is a node that is closed for whatever reason. -/
inductive Tree {n : Nat} : Box n → Type where
  | leaf (B : Box n) : Tree B
  | branch {B D U : Box n} (j : Fin n) (k : Int) (h : Splits (B.lo j) (B.hi j) k)
      (hD : Inside D (down B j k)) (hU : Inside U (up B j k)) (l : Tree D) (r : Tree U) : Tree B

/-- The number of nodes. -/
def Tree.nodes {n : Nat} : {B : Box n} → Tree B → Nat
  | _, .leaf _ => 1
  | _, .branch _ _ _ _ _ l r => l.nodes + r.nodes + 1

/-- S4: a search whose branches all split has at most `2^(W + 1) − 1` nodes, `W` the width of
the root's box. -/
theorem S4_search_ends {n : Nat} : ∀ {B : Box n} (t : Tree B), t.nodes + 1 ≤ 2 ^ (width B + 1)
  | B, .leaf _ => by
    have : 2 ^ 1 ≤ 2 ^ (width B + 1) := Nat.pow_le_pow_right (by decide) (by omega)
    simpa [Tree.nodes] using this
  | B, .branch (D := D) (U := U) j k h hD hU l r => by
    have h1 := S4_search_ends l
    have h2 := S4_search_ends r
    have hd : width D + 1 ≤ width B := Nat.lt_of_le_of_lt (width_inside hD) (width_down B j k h)
    have hu : width U + 1 ≤ width B := Nat.lt_of_le_of_lt (width_inside hU) (width_up B j k h)
    have h3 : 2 ^ (width D + 1) ≤ 2 ^ width B := Nat.pow_le_pow_right (by decide) hd
    have h4 : 2 ^ (width U + 1) ≤ 2 ^ width B := Nat.pow_le_pow_right (by decide) hu
    have h5 : 2 ^ (width B + 1) = 2 ^ width B + 2 ^ width B := by rw [Nat.pow_succ]; omega
    simp only [Tree.nodes]
    omega

/-- Three binaries. -/
def three : Box 3 := { lo := fun _ => 0, hi := fun _ => 1 }

/-- S4 on the model of the finding: 15 nodes at most. -/
theorem S4_three_binaries (t : Tree three) : t.nodes ≤ 15 := by
  have h := S4_search_ends t
  have hw : width three = 3 := by decide
  rw [hw] at h
  omega

/-! ## S5: the same claim without the condition is false -/

/-- A search tree whose branches need not split: what the search built before the repair. -/
inductive Loose {n : Nat} : Box n → Type where
  | leaf (B : Box n) : Loose B
  | branch {B : Box n} (j : Fin n) (k : Int) (l : Loose (down B j k)) (r : Loose (up B j k)) :
      Loose B

def Loose.nodes {n : Nat} : {B : Box n} → Loose B → Nat
  | _, .leaf _ => 1
  | _, .branch _ _ l r => l.nodes + r.nodes + 1

/-- One column fixed at 1. -/
def fixedAtOne : Box 1 := { lo := fun _ => 1, hi := fun _ => 1 }

/-- Branching at `k = 0` on the column fixed at 1: the upper child is the box itself. -/
theorem up_fixedAtOne : up fixedAtOne 0 0 = fixedAtOne := by
  unfold up fixedAtOne
  congr 1
  funext i
  simp

/-- S5, the refuted claim: without `Splits` no bound on the nodes follows from the box. On a
box of width 0 there is, for every `N`, such a search with more than `N` nodes. -/
theorem S5_loose_search_is_unbounded :
    width fixedAtOne = 0 ∧ ∀ N : Nat, ∃ t : Loose fixedAtOne, N < t.nodes := by
  refine ⟨by decide, fun N => ?_⟩
  induction N with
  | zero => exact ⟨.leaf _, by simp [Loose.nodes]⟩
  | succ N ih =>
    obtain ⟨t, ht⟩ := ih
    have key : ∀ (B : Box 1), B = fixedAtOne → ∃ r : Loose B, N < r.nodes := by
      intro B hB
      subst hB
      exact ⟨t, ht⟩
    obtain ⟨r, hr⟩ := key _ up_fixedAtOne
    exact ⟨.branch 0 0 (.leaf _) r, by simp only [Loose.nodes]; omega⟩

/-- And the branch of the finding does not split. -/
theorem S5_the_branch_of_the_finding : ¬ Splits 1 1 0 := fun h => by
  have := h.1
  omega

/-! ## S6: bounds that need not be whole -/

/-- What makes a branch at `k` worth it for the bounds `l` and `u`: `x ≤ k` is not the whole
range (`k < u`) and `x ≥ k + 1` is not (`l < k + 1`). -/
def Progress (l u : Rat) (k : Int) : Prop := l < ((k + 1 : Int) : Rat) ∧ (k : Rat) < u

/-- S6: the condition is `Splits` on the bounds rounded outward. -/
theorem S6_progress_iff (l u : Rat) (k : Int) : Progress l u k ↔ Splits l.floor u.ceil k := by
  unfold Progress Splits
  rw [← Rat.floor_lt_iff, ← Rat.lt_ceil_iff]
  omega

/-- S6: with whole bounds it is `Splits`. -/
theorem S6_whole_bounds (l u k : Int) : Progress (l : Rat) (u : Rat) k ↔ Splits l u k := by
  rw [S6_progress_iff, Rat.floor_intCast, Rat.ceil_intCast]

/-- S6: without it, one of the two children is the whole range again. -/
theorem S6_no_progress (l u : Rat) (k : Int) (h : ¬ Progress l u k) :
    (∀ x : Rat, l ≤ x → x ≤ u → x ≤ (k : Rat)) ∨
    (∀ x : Rat, l ≤ x → x ≤ u → ((k + 1 : Int) : Rat) ≤ x) := by
  by_cases h1 : l < ((k + 1 : Int) : Rat)
  · left
    intro x _ hx
    have h2 : u ≤ (k : Rat) := Rat.not_lt.mp (fun h2 => h ⟨h1, h2⟩)
    exact Rat.le_trans hx h2
  · right
    intro x hx _
    exact Rat.le_trans (Rat.not_lt.mp h1) hx

/-- S6: every whole value of the range is in one of the two children. -/
theorem S6_cover (l u : Rat) (k x : Int) (h1 : l ≤ (x : Rat)) (h2 : (x : Rat) ≤ u) :
    (l ≤ (x : Rat) ∧ (x : Rat) ≤ (k : Rat)) ∨ (((k + 1 : Int) : Rat) ≤ (x : Rat) ∧ (x : Rat) ≤ u) := by
  by_cases h : x ≤ k
  · exact Or.inl ⟨h1, Rat.intCast_le_intCast.mpr h⟩
  · exact Or.inr ⟨Rat.intCast_le_intCast.mpr (by omega), h2⟩

/-- The box of a node with rational bounds. -/
structure RatBox (n : Nat) where
  lo : Fin n → Rat
  hi : Fin n → Rat

/-- The box rounded outward. -/
def RatBox.out {n : Nat} (B : RatBox n) : Box n :=
  { lo := fun j => (B.lo j).floor, hi := fun j => (B.hi j).ceil }

def RInside {n : Nat} (B' B : RatBox n) : Prop := ∀ j, B.lo j ≤ B'.lo j ∧ B'.hi j ≤ B.hi j

def rDown {n : Nat} (B : RatBox n) (j : Fin n) (k : Int) : RatBox n :=
  { lo := B.lo, hi := fun i => if i = j then (k : Rat) else B.hi i }

def rUp {n : Nat} (B : RatBox n) (j : Fin n) (k : Int) : RatBox n :=
  { lo := fun i => if i = j then ((k + 1 : Int) : Rat) else B.lo i, hi := B.hi }

theorem out_down {n : Nat} (B : RatBox n) (j : Fin n) (k : Int) :
    (rDown B j k).out = down B.out j k := by
  unfold RatBox.out rDown down
  congr 1
  funext i
  by_cases h : i = j
  · simp only [h, ite_true]; exact Rat.ceil_intCast k
  · simp only [ite_eq_right h]

theorem out_up {n : Nat} (B : RatBox n) (j : Fin n) (k : Int) :
    (rUp B j k).out = up B.out j k := by
  unfold RatBox.out rUp up
  congr 1
  funext i
  by_cases h : i = j
  · simp only [h, ite_true]; exact Rat.floor_intCast (k + 1)
  · simp only [ite_eq_right h]

theorem out_inside {n : Nat} {B' B : RatBox n} (h : RInside B' B) : Inside B'.out B.out :=
  fun j => ⟨Rat.floor_monotone (h j).1, Rat.ceil_le_iff.mpr (Rat.le_trans (h j).2 Rat.le_ceil)⟩

/-- A search tree on rational bounds whose branches all make progress. -/
inductive RTree {n : Nat} : RatBox n → Type where
  | leaf (B : RatBox n) : RTree B
  | branch {B D U : RatBox n} (j : Fin n) (k : Int) (h : Progress (B.lo j) (B.hi j) k)
      (hD : RInside D (rDown B j k)) (hU : RInside U (rUp B j k)) (l : RTree D) (r : RTree U) : RTree B

def RTree.nodes {n : Nat} : {B : RatBox n} → RTree B → Nat
  | _, .leaf _ => 1
  | _, .branch _ _ _ _ _ l r => l.nodes + r.nodes + 1

/-- The same tree on the boxes rounded outward. -/
theorem out_tree {n : Nat} : ∀ {B : RatBox n} (t : RTree B), ∃ s : Tree B.out, s.nodes = t.nodes
  | B, .leaf _ => ⟨.leaf _, rfl⟩
  | B, .branch j k h hD hU l r => by
    obtain ⟨sl, hl⟩ := out_tree l
    obtain ⟨sr, hr⟩ := out_tree r
    refine ⟨.branch j k ((S6_progress_iff _ _ _).mp h) ?_ ?_ sl sr, ?_⟩
    · rw [← out_down]; exact out_inside hD
    · rw [← out_up]; exact out_inside hU
    · simp only [Tree.nodes, RTree.nodes, hl, hr]

/-- S6: the bound of S4 for bounds that need not be whole. -/
theorem S6_search_ends {n : Nat} {B : RatBox n} (t : RTree B) :
    t.nodes + 1 ≤ 2 ^ (width B.out + 1) := by
  obtain ⟨s, hs⟩ := out_tree t
  rw [← hs]
  exact S4_search_ends s

/-- S6, where the whole test stops: for `1/2 ≤ x ≤ 3` and the LP value 7/10, `k = 0`, the
branch makes progress, and `l ≤ k` fails. The rounded point `x = 1` is not all there is: 2 and
3 are in the upper child. -/
theorem S6_the_whole_test_refuses_a_healthy_branch :
    Progress (1 / 2) 3 0 ∧ ¬ ((1 / 2 : Rat) ≤ ((0 : Int) : Rat) ∧ (((0 : Int) + 1 : Int) : Rat) ≤ 3) := by
  unfold Progress
  refine ⟨⟨by grind, by grind⟩, fun h => ?_⟩
  have := h.1
  grind

end BranchSplit

#print axioms BranchSplit.S1_cover
#print axioms BranchSplit.S2_both_smaller
#print axioms BranchSplit.S2_value_left
#print axioms BranchSplit.S3_no_split_no_progress
#print axioms BranchSplit.S4_search_ends
#print axioms BranchSplit.S4_three_binaries
#print axioms BranchSplit.S5_loose_search_is_unbounded
#print axioms BranchSplit.S5_the_branch_of_the_finding
#print axioms BranchSplit.S6_progress_iff
#print axioms BranchSplit.S6_whole_bounds
#print axioms BranchSplit.S6_no_progress
#print axioms BranchSplit.S6_cover
#print axioms BranchSplit.S6_search_ends
#print axioms BranchSplit.S6_the_whole_test_refuses_a_healthy_branch
