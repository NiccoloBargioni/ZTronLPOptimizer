# Review of STB-03.5 (checked node bounds in branch and bound)

Opus 5.5 · high, as the row names; 2026-12-08; read-only (nothing built or run), on snapshot
copies of the step's start and end (`refs/steps/STB-03.5.*`), the step's own diff only. Seven
findings, none fixed, none with a test. "Checked" in brackets is what the session that ran the
review read in the code itself afterwards.

**Conclusion (the reviewer's).** The main path is as the row says. `nodeResult` passes
`SimplexOutcome.dualBound`, and that covers the `InteriorPoint` node worker too. An optimal
node's bound is `min(objective, dualBound)`, else the parent's. It is read by the two cutoff
tests, handed over by `closed`, and carried by the children and the `.limit` retry. The root
starts at −∞, which `provenBound`, `relativeGap` and `progressEvents` handle (event skipped,
gap ∞, final bound `nil`). Two paths still let the unchecked objective decide a bound the tree
uses: the engine's `.cutoff` outcome and the `solution == x` leaf. Probes are a third, which the
row defers knowingly. The new test is a guard and would stay green under every mutation of
item 6. The cost on healthy cases (fewer prunes, a gap left open) is not measured.

1. **DEFECT / SPEC MISMATCH. `TreeSearch.swift:195`.** `.cutoff` closes the node with
   `bound: cut`. The engine returns `.cutoff` when `objectiveValue() >= cutoff`, which is the
   unchecked objective (`SimplexEngine+Dual.swift:188`). Under the slack cutoff,
   `handedOver(cut)` puts `cut` into the pruned bound. `result.dualBound` reaches this point and
   is ignored. Confirmed by reading [checked: `:195` and `+Dual.swift:188`].
2. **DEFECT. `TreeSearch.swift:258`.** `if solution == x { subtreeBound = pointObjective }`
   replaces the checked `bound` with the unchecked objective at the LP point, and both exits hand
   it over. If the engine's "optimal" x is not optimal, the subtree is closed at the incumbent's
   value and the final bound passes the optimum. It does the same for an engine with no checked
   bound (−∞ raised to the objective). Confirmed by reading [checked: `:258`].
3. **SPEC MISMATCH (deferred by the row). `NodeLPStrategy.swift:172` → `TreeSearch.swift:301`.**
   An optimal probe returns `outcome.objective`, and children carry `max(bound, probed)`. A
   child's bound can therefore be an unchecked objective, which prunes in `process` (`:161`) and
   is passed down through `nodeBound(parent:)` by nodes that have no checked bound.
4. **DEFECT (minor), on healthy cases. `TreeSearch.swift:215`.** The pseudocost gain is
   `objective − node.bound`, and `node.bound` is no longer the parent's objective. It is now the
   parent's checked bound, an ancestor's, or −∞, in which case the gain is +∞ and is dropped
   (`SearchTree.swift:535`). The row says pseudocosts still read the objective. Confirmed by
   reading [checked: `:215`]; the effect on branching is not measured.
5. **DESIGN PROPOSAL / cost on healthy cases.**
   - (a) **An engine with no checked bound loses bound pruning.** Every node keeps the root's
     −∞ unless a probe raises it, so the search ends only at infeasible or integral leaves. A
     leaf admitted as incumbent is no longer closed by the test at `:259`.
   - (b) **The checked bound can sit visibly below the objective.** A reduced cost recomputed
     from y can be tiny but beyond its slack on a column with a big-M bound (1e-12·1e9 = 1e-3).
     That is above the slack cutoff for small objectives, so nodes that were pruned are branched
     and a complete search may end with a gap above `Gap.relative`. An optimum declared within
     the scaled tolerance can also give a `nil` bound on the unscaled problem.

   Suspected, not measured. Proposed: count nodes and final gaps on a few big-M sweep problems,
   before and after the step.
6. **TEST GAP. `CheckedNodeBoundTests.swift`.** `randomMILP` is healthy: the checked bound
   equals the objective to rounding, and the test was green before the step. It would stay green
   under each of these mutations:
   - `nodeBound` returns `objective`;
   - the root's `parent: -.infinity` becomes `rootObjective`;
   - `parent: node.bound` becomes `objective`;
   - the children's `max(bound, probed ?? bound)` goes back to `objective`;
   - `nodeResult` drops `dualBound:`.

   What would catch them: a stub engine whose `.optimal` objective is 0.1 above a known node
   minimum and whose `dualBound` is that minimum, asserting every `.boundImproved` and the final
   bound ≤ the minimum. Variants: a `.cutoff` outcome (item 1), an integral x (item 2),
   `dualBound: nil` (the −∞ rule). Plus a unit test of `nodeBound`.
7. **WORDING.**
   - `BranchAndBound.swift:335–336`: "the root LP's objective is all that is proven of it" is
     stale.
   - `TreeSearch.swift:233`: "at most `objective`" does not hold for an inherited bound.
   - The row's "Built" text ("what the cutoff tests read and what a closed subtree … carry") is
     not true of items 1 and 2.
   - `NodeLPStrategy.swift:34–38` ("a lower bound on the node LP's minimum") does not name the
     caveats of §13.17 item 13 (a) and (b).
