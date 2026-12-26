# Review of step TRE-03.2 (`NodeLPStrategy.lastDuals`), model claude-opus-5-6

Second and last run: 12 tests, 3 fail (the findings), 9 pass.

Tests: `Tests/ZTronLPBranchAndBoundTests/ReviewTRE03Step2Tests.swift` (copy here), last run `review.log`,
command `swift test --skip-build --filter ReviewTRE03Step2` under the lock, debug, the tree after step 6.
First run (two of my own expectations were wrong, see the end): `review-run1.log`.

## Findings

No critical, no high.

**1. Medium. The interior point's node engine reports no duals, though it has them.** RAN.
`NodeLPStrategy.swift`, `extension InteriorPoint: NodeLPStrategy` (nothing there), and the requirement's
documentation, "`nil` … for an engine that has none to give".
Test `interiorPointReportsTheDualsItsNodeEngineHas` (red: `pair?.y → nil`, expected `[1/1024, 0, 0]`); the
engine inside ends the same node `.cutoff` with the pair (`theEngineUnderInteriorPointHasThePair`, green).
What it costs: 11 searches with `dualProofs` keep 5 rows that read the cutoff with `Simplex(.dual)` and 0 with
`InteriorPoint()`, the answers being the same (`searchesWithTheInteriorPointKeepTheirAnswer`).
The row asks for `Simplex` only, so the row is met; the sentence is false and the option finds nothing to keep
with that engine. The same gap for the ray is open since TRE-02 (§13.17 item 79 (c)): settle both together.
Smallest repair (not built): in `extension InteriorPoint`,
`public func lastDuals(_ w: borrowing InteriorPointNodeWorker) -> … { nodeSimplex.lastDuals(w.engine) }`, and the
same line for `infeasibilityRay`.

**2. Low. "In that problem's own units" is false for a problem that arrives with scale factors.** RAN.
`NodeLPStrategy.swift`, documentation of `lastDuals`. Test `thePairIsInTheUnitsOfTheProblemHandedOver` (red: row 2
handed over divided by 1024, y = 1 where 1024 belongs, so d = c − Aᵀy fails). The engine unscales through every
factor `lp.scaling` holds. A row from such a y is valid all the same (`R6_weak_duality`), only weak. Low and not
medium: x, d and the ray come back in those units too, and I found no path on which the search hands its engine
such a problem (read, not run). Twin of the TRE-02.1 finding on the ray.
Smallest repair: one sentence, "or, for a problem that carries scale factors, of the problem before them".

**3. Low. The step's test tells the root's multipliers from the node's by rounding alone.** RAN.
`DualProofCutoffTests.swift`, `theSimplexReportsItsDualsAfterACutoff`: cutoff = root + 1e-6, and the pair may prove
1e-6 less, which is the root's value. d = c − Aᵀy holds for any pair of one solve. With the root's pair in the place
of the engine's at each node the test records an issue at 17 of 146 nodes cut off, and at none of them by more
than 1e-12. Test `theStepsTestTellsTheRootsPairFromTheNodes`.
The mutant is therefore killed today, by luck of the last place. Repair: `proven >= cutoff - 1e-9`; measured in
`aMarginBelowTheCutoffsDistanceTellsTheRootsPair`: the engine's pair then still passes at all 146 nodes and the
root's fails at 73 (at the other 73 the root's multipliers do prove the cutoff on the node's box).

Seen beside, not this step's: `BranchAndBound.swift` line 101, the public documentation of `SearchOptions.dualProofs`,
still says "No code stands behind this flag yet: a search with it set does exactly what it does without it" (read;
false since TRE-02, and since steps 3 and 4 of this group too).

## The row, clause by clause

| Clause | |
|---|---|
| `lastDuals(_ w: borrowing Worker) -> (y:, reducedCosts:)?` in the protocol | met |
| default `nil` | met (author's test, stub engine; also `NoCutoffEngine` of step 3) |
| `Simplex` returns the current unscaled duals and reduced costs | met: the outcome of the last run, unscaled in `makeOutcome`; `thePairIsOfTheLastNodeInTheProblemsUnits` has the exact values by hand |
| also after a run that stopped on the cutoff | met |
| Done when: d = c − Aᵀy to 1e-9 on the node's problem after `.cutoff` | met: 146 nodes in the author's test; worst absolute gap 2.6e-14 over my 9,600 node LPs |
| Done when: a stub engine returns `nil` | met |

Differently from "current": `nil` after any end but `.optimal` and `.cutoff`. The row does not say it, the
documentation does, and I would keep it: only those two ends close a node by its bound.

## The mathematics, by hand

- **Whose pair.** Every `run` that returns stores `lastOutcome` in `conclude`, crossed bounds, stops and failures
  included; `run` throws only for `SolverError.internalInconsistency`, which ends the search. No stale pair.
  The search reads it straight after `solveNode`, with no probe or dive between (`TreeSearch.swift` line 294, read).
- **Which costs.** The dual loop returns `.cutoff` only with `costsPerturbed`, `artificialBounds` and
  `phaseOneBounds` all down; `perturbCosts` and `shiftCostsToDualFeasibility` both raise the first. An optimum has its
  perturbation taken off and its duals recomputed in `drive`. So both belong to c.
- **The updates.** With θ = d_q/α_q: y ← y + θρ and d_j ← d_j − θ(ρᵀa_j), so c − Aᵀy moves with d exactly.
- **Signs.** For [A −I] the reduced cost of logical i is y_i: at its lower bound y_i ≥ 0, at its upper y_i ≤ 0, which
  is `farkasCheck`'s convention. A maximization reaches the engine already as a minimization; nothing flips here.
- **The two sources of y in step 3** (`y` at `.cutoff`, the logicals' reduced costs at `.optimal`) differ only on basic
  logicals, where one is rounding and the other 0: put into the step's test, the logicals pass at every node.
- **Theorem names**: `R6_weak_duality` exists in `DualProofs.lean` (line 1287) and carries what the text says.
- **Option off**: the diff adds one method and its default; its one caller is behind `options.dualProofs` (read).

## Confirmations (green, RAN)

- `thePairIsOfTheLastNodeInTheProblemsUnits`: both methods, with and without scaling, nine nodes turn by turn on
  one worker, exact values, a ≥ row, a ≤ row and an equation.
- `noOtherEndLeavesAPair`: infeasible, crossed bounds, limit, stop, numerical failure after a node with a pair; unbounded.
- `aProbesPairReplacesTheNodes`.
- `thePairIsTheOneTheNodesBoundWasMadeOf`: 6 configurations, 9,600 node LPs, hot and cold starts, costs perturbed at
  the start and in the middle of a run: a pair exactly after the two ends, and the node's checked bound is bit for bit
  the bound of this y on the node's problem.
  No node ended `.cutoff` with a checked bound short of its cutoff (0 of 1,216, and 0 of 153 on the larger models).
  (`relative 1.0` in the log is a column of cost 0 whose terms are rounding; the absolute gap is what is asserted.)
- `thePairHoldsOnLargerAndOnStretchedModels`: 30 × 40, rows up to 10^12 apart: gap relative to the terms at most 2.7e-13.

## Mutants (all in test code; no source mutant was built)

| Put in the place of the engine's pair | The step's test |
|---|---|
| the pair of the node before | red, 39 of 270 nodes |
| y negated | red, 270 of 270 |
| y and d of the engine's scaled space | red, 70 of 270 |
| the root's pair | red at 17 nodes, by rounding alone (finding 3) |
| the logicals' reduced costs for y | green: an equivalent |
| a pair after an iteration limit, a stop or a failure | not looked at: the author's log has "0 with another end" (read); `noOtherEndLeavesAPair` looks |

## Open choices

None of the twelve is this step's own. Choice 1 (`reducedCosts` not read) rests on it: keep; the pair here is
consistent, and rebuilding costs one pass. Choice 12: no edited test of an earlier group is in this step's diff.

## Not checked

Release build; models with more than 40 columns; a user's own engine that returns a wrong y (step 1's
`fromCutoff` answers for it); several workers (each has its own engine: read); whether the search can be handed
a scaled problem by a caller (finding 2: read only); the author's red run was not repeated.

My own errors, corrected between the two runs: my three-block model first had z ≤ 1, which leaves the root
dual degenerate, so the primal method rightly gave other multipliers than I had written down; and I expected
nodes cut off under `.always`, where the loop never tests the cutoff, as documented.
