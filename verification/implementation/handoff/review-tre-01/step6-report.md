# Review of step TRE-01.6

Reviewer: claude-opus-5-6. 2026-12-22. Tree: `step6/tree` (debug). Line numbers are the tree's.

## Findings

### 1. High, in the DEFAULT search (no option set): a bound written just outside a row ends the search in `.numericalFailure`

Where: `TreeSearch.expand`, `Sources/ZTronLPBranchAndBound/TreeSearch.swift:437` (`unresolvedPoint`), from a
node LP that `SimplexEngine.run` (`SimplexEngine+Driver.swift`, "A whole solve ... ends with a second look")
does not refine because it has an iteration limit. Older code than this step: the step only makes it frequent.

Model (4 columns, 2 rows): s in [0, 0.3333334] continuous; w, y, t binary; 3s + 3y <= 4; 3w + 2y + 2t <= 4;
min -s - 3.3w - 2y - 1.9t. Optimum -4.23333. `BranchAndBound()` with everything at its default,
`Simplex(.dual)` and `InteriorPoint()` all end `.numericalFailure` with the incumbent -3.6333334 (ran).

What happens: at y = 1, w = 0 the row gives s <= 1/3. The engine ends on the bound 0.3333334 and misses the row
by 2e-7. On the scaled row that is inside its 1e-7; `IncumbentRule` judges the row as given and refuses the
point; every integer column is integral, nothing is left to branch on, the whole search gives up.
Eight of the 14 (bound, coefficient, right side) triples I tried by hand fail this way (0.0769231 with 13, 0.1428572 with 7,
0.33333334 with 30, ...); those whose miss is at most 1e-7 pass.

**Does a plain `Simplex` fail on the same LP? No.** `Simplex.solve` of the failing node's LP is `.optimal` with a
row miss of 0 with both methods (ran: the four F1 seeds, with and without presolve and scaling; the hand model as configured by default).
A whole solve is refined. What fails is the engine's node call and the search built on it, so
the defect is reachable without the option through `BranchAndBound`, not through `Simplex` alone.

Smallest repair (not built): in `expand`, before `unresolvedPoint` is thrown, solve that node once more as a whole
solve (no iteration limit, no cutoff, so that it is refined) and judge its point. It costs one LP at a node that
today ends the search, and refuses no healthy case. Evidence: of the 30 searches that fail with the option on over
200 mixed models (12 primal, 18 dual), a whole solve of the refused node gives an admitted point in 30.

The same symptom is on record with cuts on (section 13.17 item 48); I found no record of it with cuts and options off.

Test: `aBoundWrittenWithSevenDecimalsDoesNotEndTheDefaultSearchInAFailure`.

### F1 (the author's, high): confirmed, narrowed; no second test

- Reproduced: seeds 27, 35, 37, 57 of 21-60. Over seeds 21-220: 12 of 200 with the primal engine, 18 of 200 with
  the dual, 0 without the option, 0 with the continuous bounds dropped at the engine.
- The status is made at `TreeSearch.swift:437`. The node LP is `.optimal`: not infeasible, not a limit, no crossed pair.
- The author's guess is right: a continuous column stands on (seed 35: 2.8e-10 past) its handed bound. Rows missed by 1.008e-7 (27),
  1.011e-7 (37), 1.004e-7 (57), 8.8e-7 (35). On 27 and 57 the engine's own point misses the row; on 35 and 37 it
  does not, and rounding an integer column that is 6.1e-8 or 6.6e-9 off its integer makes the miss.
- The bounds handed over are valid (outside the row, never inside). The defect is finding 1; the step adds a
  second bound beside a row at nearly every node of a mixed model. Writing the failing node's continuous bounds into
  the model and searching with the option OFF fails on 10 of 12 (primal) and 14 of 18 (dual).

The author's two ways, neither built:
- **Drop the continuous half.** No loss measured. On 100 mixed models, where both searches answer, the nodes are the
  same in all: 1,178 and 1,178 (primal), 1,112 and 1,112 (dual). LP iterations are lower without it: 8,780 against
  8,867, and 6,250 against 6,287. With no upper bound on the continuous columns: primal 504 nodes either way, 3,612
  against 3,677; dual 462 nodes against 471, 2,472 against 2,554. On the four mixed models of the report's table: 65
  nodes both ways, 471 against 501 iterations; the eight integer ones have no continuous column. Row 6 is then not met as worded.
- **Keep it and repair finding 1.** It removes the cause for the default too, at one more LP per refused node. The
  handed bounds still buy nothing on these models.
- My suggestion: repair finding 1 whatever is chosen; offer the continuous half as a switch.

### 2. Medium: handing back k tightened columns costs k squared, outside the work limit

Where: `propagateNode` (`TreeSearch.swift:373`, `bounds(of:in:)` for each column of the trail) and `solveAndExpand`
(`:247`, `merge(_:into:)` for each). Both scan the node's changes. Every descendant inherits the k changes and pays again.
Sum x <= 1 over n binaries, the child x0 = 1 and a node below it: 0.083 s at n = 1,000 and 1.19 s at n = 4,000 (debug,
thread CPU): 11.6 to 14.3 times for four times the nonzeros. The two propagations alone take 0.014 s and 0.076 s.
Section 8.8 allows a node 10 nnz of work, and `nodePropagationWorkFactor` says it protects "a node from costing more than a
fixed number of passes before its LP". The author lists the cost as open choice 6e, not measured.
Smallest repair: an index from column to change (an array of n in `WorkerScratch`) for the lookup and the merge.
Test: `handingBackTheTightenedColumnsIsLinearInThem`.

### 3. Medium by the brief's scale (a sentence made false): `Node.changes`

`SearchTree.swift:63` says "length <= depth plus the fixings". Since this step it also holds every integer bound that
propagation tightened above the node (3,999 at depth 1 in the model of finding 2).
Repair: add "and the integer bounds propagation tightened". Test: `theLengthOfANodesChangesIsDescribedAsItIs`.

## Checked and found sound

- **Option off:** every new line is behind `options.nodePropagation`; `lpChanges` equals `changes` (read; and the group's
  `theNodesLPTakesTheContinuousBounds`).
- **Row 6 as worded:** met. The LP point respects the implied continuous bound because the LP has the row; the bound handed
  over is about 1e-7 looser.
- **N6, the merge:** what is handed back is whole, inside the node's own bounds, and keeps every feasible point of the
  node, by enumeration (`whatANodeHandsBackKeepsItsPoints`).
- **N6 (c):** a global fixing does get into a node's `changes` when the node touches the column, and is not marked there
  as cutoff-dependent. That is safe: `tightenGlobal(_:below:)` lowers the tree's pruned bound to the cutoff when it writes,
  so a later "infeasible" descendant that hands over +infinity overclaims nothing (read). In whole searches at gaps of 0.2, 0.05 and
  0.01 the bound never passed the optimum: 720 runs on mixed models (four settings, one non-deterministic, one `.reduce`; 2 of
  the 720 ended in F1's failure), and `theProvenBoundDoesNotPassTheOptimumAtWideGaps`.
- **N7:** two callers of `tightenGlobal`: `propagateRoot` and `offer`. None from a node (read).
- **No leak in the engine:** each node call puts all bounds back first (`prepare`, `resetBoundsToProblem`). After a node with
  tight bounds, the sibling, the problem without changes and the probes are right with the primal, the dual and the
  interior-point engine, also where the parent's basis names a bound the next node lacks (`noBoundOfANodeStaysInTheEngine`).
- **An engine whose state is not a `Basis`:** the same tree (`anEngineWhoseStateIsNotABasisSearchesTheSameTree`).
- **The three corrected expectations are right.** (1) The propagator does write outward. (2) On "mixed 22" at a gap of zero both
  searches give 531.6464903610723, the value the option had found; the search without it had stopped inside the gap.
  (3) The gap of zero was dropped with its reason stated, and it is F1 (seed 21).
- **Seed 33 at a zero gap:** neither F1 nor a new finding of this step. The search WITH the option is `.optimal`; the one WITHOUT ends
  `.feasible(searchExhausted)` with the same objective and a bound one last place away (relative gap 1.1e-16).
- Reading 6a is safe: bounds left out only loosen. Handing over every globally fixed column was not measured.

## Mutants (all ran, against the 27 group tests and my confirmations)

| Mutant | Group's tests | Mine |
|---|---|---|
| integer bounds not merged | killed (3) | |
| continuous bounds merged into `changes` | killed (2) | |
| the whole base level (global snapshot) merged into `changes` | **survives** | `aGlobalFixingThatReachedANodesChangesIsCoveredByTheTree` |
| no guard for crossed pairs | killed (1) | |
| the retry after an iteration limit carries `lpChanges` (continuous bounds inherited, N7) | **survives** | `aRetriedNodeCarriesItsOwnChangesOnly` |
| "own" bounds read from the problem | killed (2) | also 2 of mine |
| lower bounds not handed back | **survives** | `aTightenedLowerBoundIsHandedBack` |
| the LP without the integer bounds | killed (2) | |

The brief asks that the third be killed. By the N6 (c) argument above it is not unsound, only reading 6a changed.
`TreeSearch.swift` was put back after each; `cmp` against `scratch/` is clean for the four files.

## Test file

`ReviewTRE01Step6Tests.swift`: 12 tests, 3 red (the findings), 9 green. 23 s wall and 24 s CPU in debug on the loaded machine.
Output in `review.log`; after that run one doc comment of the file was reworded, no code.

## Not checked

- A release build; how much finding 2 costs there or on a corpus model; anything on MIPLIB.
- Finding 1 through the facade (`Automatic()`, the portfolio with CP-SAT): only `BranchAndBound` was run.
- `cuts: .default` with the option on: 22 of 2,160 runs of a probe (continuous bounds dropped) missed its checks. The 12 I printed all had
  cuts on and ended `.numericalFailure`; I take them for item 48 and did not compare with the option off. The other 10 were not looked at.
  A second probe of the other settings, without cuts, had no bound past the optimum (above).
- An unbounded root with the option on; a time limit or a cancellation inside a propagation; tolerances other than the default.
- No repair was built, so "one more whole solve cures it" is measured on the refused nodes, not in a search.
