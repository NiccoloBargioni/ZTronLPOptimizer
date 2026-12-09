/-
  NodeKeepsItsBounds.lean — the exact numbers of the test `aNodeThatEntersPhaseOneKeepsItsBounds`
  (review of group STB-05, finding 3; the reviewer's `node_bounds_test_numbers.py`, in Fraction).

  The LP: minimize −x + 2y subject to x − y ≤ 1, x + y ≥ 1, x ≥ 0, y ≥ 0.
  The node: the same, with y ∈ [1/4, 3].

  Over `Rat`, core Lean only (no Mathlib).  Check with:  lean NodeKeepsItsBounds.lean

  * `node_optimum`: (5/4, 1/4) is feasible at the node, its objective is −3/4, and no point of
    the node is below −3/4 (the certificate: −x + 2y = −(x − y) + y ≥ −1 + 1/4).
  * `root_optimum`: (1, 0) is feasible for the problem, its objective is −1, and no point of the
    problem is below −1 (−x + 2y = −(x − y) + y ≥ −1 + 0).
  * `root_point_is_not_a_node_point`: (1, 0) violates the node's y ≥ 1/4, so a run that ends there
    has solved the problem's bounds and not the node's; −1 < −3/4.
-/

namespace NodeKeepsItsBounds

def obj (x y : Rat) : Rat := -x + 2 * y

def Problem (x y : Rat) : Prop := x - y ≤ 1 ∧ 1 ≤ x + y ∧ 0 ≤ x ∧ 0 ≤ y

def Node (x y : Rat) : Prop := Problem x y ∧ 1 / 4 ≤ y ∧ y ≤ 3

theorem node_optimum :
    Node (5 / 4) (1 / 4) ∧ obj (5 / 4) (1 / 4) = -3 / 4 ∧
    (∀ x y : Rat, Node x y → -3 / 4 ≤ obj x y) := by
  refine ⟨?_, ?_, ?_⟩
  · simp only [Node, Problem]; refine ⟨⟨?_, ?_, ?_, ?_⟩, ?_, ?_⟩ <;> grind
  · simp only [obj]; grind
  · intro x y h
    simp only [Node, Problem] at h
    simp only [obj]; grind

theorem root_optimum :
    Problem 1 0 ∧ obj 1 0 = -1 ∧ (∀ x y : Rat, Problem x y → -1 ≤ obj x y) := by
  refine ⟨?_, ?_, ?_⟩
  · simp only [Problem]; refine ⟨?_, ?_, ?_, ?_⟩ <;> grind
  · simp only [obj]; grind
  · intro x y h
    simp only [Problem] at h
    simp only [obj]; grind

theorem root_point_is_not_a_node_point : ¬ Node 1 0 ∧ obj 1 0 < -3 / 4 := by
  refine ⟨?_, ?_⟩
  · intro h; simp only [Node] at h; grind
  · simp only [obj]; grind

end NodeKeepsItsBounds

#print axioms NodeKeepsItsBounds.node_optimum
#print axioms NodeKeepsItsBounds.root_optimum
#print axioms NodeKeepsItsBounds.root_point_is_not_a_node_point
