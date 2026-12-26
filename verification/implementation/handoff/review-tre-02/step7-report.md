# Review of step TRE-02.7 (the pool's rows at every node)

Reviewer: `claude-opus-5-6`. Tree: `review/step7/tree`, debug builds. Test file:
`Tests/ZTronLPBranchAndBoundTests/ReviewTRE02Step7Tests.swift`; final run in `review.log`: 16 tests,
**6 red (findings), 10 green (confirmations)**, 42.5 s. All names it uses exist in kit TRE-02.8, whose
`TreeSearch.swift`, `DualProofPool.swift` and `SearchTree.swift` equal this step's.

## The number the owner needs (can a search lose its optimum by the tolerance of a summed row?)

Reference values: enumeration of the integers plus one whole LP each, no search. RAN.

| models | setting | wrong value returned `.optimal` | new failures |
|---|---|---|---|
| 300 ordinary mixed models x 2 node engines (dual, primal), most-fractional branching, gap 1e-9 | `dualProofs` alone | **0 of 600 solves** (627 nodes closed) | **0** |
| the same | both options | **0 of 600** (534 closed) | **1 net** (41 failures against 40 with `nodePropagation` alone) |
| 1,500 models built at the edge of the tolerance, default search but for a 400-node limit | `dualProofs` alone | **2** worse than off, 0 better | not counted |
| the same 1,500, most-fractional, no heuristics | `dualProofs` alone | **6 (dual engine), 7 (primal)** worse than off; 8 and 9 better | not counted |
| the same 1,500, `nodePropagation` -> both | both | default 3 worse, 0 better; most-fractional 5 worse, 10 (dual) and 12 (primal) better | not counted |

**Yes, but only on models built for it.** In them a set of binaries misses one row by 2e-10 to 3e-6
(row coefficients 3e-4 to 0.4). In the seven dual-engine and default losses I looked at (seeds 440, 549, 650, 839,
1000, 1205, 1212) the shortage is 9e-10 to 1.1e-7, and for all but 839 the value returned
with `dualProofs` is the exact optimum. 839 (both options only) returns -14.6 where the exact optimum is -13.8.
At unit level the threshold is near `1e-7 x max|coefficient of the summed row|`: at coefficients
of 1e-2 the pooled row refuses from about 6e-9 to 3e-8, while the scaled node LP still accepts up to about
1e-8 to 6e-8, depending on engine and scaling. That gap is where the optimum is lost.

## Findings

### Critical (by the brief's wording; the search-level form of the author's finding 1)
1. **A search with `dualProofs` returns a worse value as `.optimal`.** RAN.
   `aSearchWithDualProofsKeepsTheOptimumItFindsWithout`. `TreeSearch.swift`, pool pass in `propagateNode`
   (l. 440-460), through `tightenExtra`'s slack.
   Everything at its default: seed 1000 gives -24.7 off and -23.6 on; seed 549 gives -15.8 off and -14.7 on.
   `IncumbentRule.admits` (1e-7) accepts the off point. What is lost is feasible within the tolerance only.
   Smallest repair: carry the row's own allowance, sum of |y_i| times the rows' tolerance (plus what cleaning
   moved), in `DualProofRow`, and let the pool pass use the larger of it and today's slack. Effect on how many nodes
   still close: not measured.

### High (known class: TRE-01's open F1)
2. **A model that `nodePropagation` solves ends in a failure when `dualProofs` is added.** RAN.
   `aModelNodePropagationSolvesIsSolvedWithDualProofsBesideIt`: `mixedCycles(24)`, primal node engine; 1 of
   300 models, none with the dual engine as a new failure in the smaller 291-model run. That the cause is F1 (bounds of
   continuous columns handed to the LP) is my reading, not traced. Repair: the one chosen for F1.

### Medium
3. **The comment cites theorems that do not exist.** `TreeSearch.swift:396, 398`. RAN (search of the file).
   `theTheoremsNamedForThePoolPassExist`. `R2b_valid_row_closes`, `R5_tighten`, `R2c` are not in
   `DualProofs.lean`; its two `R6c...` are about cutoff rows. The statements exist as `R3_valid`,
   `R5a_closes`, `R5b_lower/upper/integer`, `R4e_close`. Earlier steps' comments have the same fault, e.g.
   `R4d_cutoff_bounds_fail`, `R4h_cleaned_may_not_close`, `R4f_relax`. Repair: the names.
4. **Three comments made false by this step**: nodes closed is "0 without `nodePropagation`", and no propagator
   exists without it. `theCommentsSayThatDualProofsCloseNodesToo`. `SearchTree.swift` above l. 199,
   `BranchAndBound.swift` above l. 202 (public), `TreeSearch.swift:57-59`. With `dualProofs` alone 266 nodes were
   closed on 200 models. Repair: name both options.

### Low
5. **`lastActive` is the node's id, given at creation, not at processing.** RAN on the pool alone.
   `theRowOfUseAtTheLastNodeIsNotTheFirstToLeave`. The row says "the node's id", so the code follows it; but an
   old open node processed last marks its row as the oldest, and that row leaves a full pool first. No
   validity at stake; matters more for TRE-03.5's ageing. Repair: a counter of processed nodes. How often it
   happens in a real search: not measured.

### Outside this step (every option off), one line
6. **A search on three binaries and three rows does not end** with heuristics off: 2,000 nodes at the limit
   (`aSearchOnThreeBinariesEnds`, red). The LP returns x = 0.9999985 for a column fixed at [1, 1], and the
   search branches on it again and again. An unlimited run of a model of this kind was stopped after 11 CPU minutes.
   Default `BranchAndBound()`: 3 nodes on it, and 0 of 1,500 edge models reached 300 nodes. It touches
   this review: some of the "better with `dualProofs`" cases above may be run-away searches cut at 400 nodes
   (85 searches reached that limit with every option off, 71 with `dualProofs`; dual engine).

## Checked and right (green tests, all RAN)

- **No bound of one node at another**: 100 models x 2 settings, 1,076 nodes, 174 closed. Box at entry, LP bounds,
  children's bounds and the worker's propagator equal a recomputation that never undoes, to the bit (a model whose root LP is not
  optimal is skipped). `everyNodesBoxIsItsPathAndTheGlobalBounds`.
- **Status and value**: 200 integer models by enumeration, 81 infeasible, both settings: all right. `dualProofs` alone closed 101
  nodes on feasible and 165 on infeasible models; node LPs 1,659 -> 1,168.
- **Hand-over**: a node closed by a pooled row hands over the finite cutoff once the global box depends on it, `+inf` with
  `dualProofs` alone, where nothing is fixed.
- **`usesCutoff` rows are skipped**; **the work limit** is reached at 10 x nnz and the rows behind it are not looked at, at that node or at
  later ones, as the pass always starts at slot 0 (the author's open choice; a closing row behind 19 idle ones was never used).
- **Eviction** in a search that starts with 1,000 rows: stays at 1,000, idle rows leave, optimum right (2 models).
- **Marks**: ignored for a row that left; the worker's copy is refreshed before each node; crossed node bounds mark no row.
- **3 workers**, 50 models x 2 settings: status and value are the enumeration's.
- `dualProofs` alone hands nothing to the LP or children. The changed TRE-01 test is right and passes;
  `withDualProofsOffNothingChangesByOneBit` passes.

Observation: with the default pseudocost branching the pool hardly works: 1 node closed over 391 mixed models. Read, not
traced: strong-branching probes drop infeasible children before they become nodes, so no ray is made.

## Mutants (4 builds; run against `DualProofTests`, `NodePropagationTests` and my confirmations)

| build | mutant | group's tests | mine |
|---|---|---|---|
| A | `usesCutoff` filter removed; work limit removed; crossed bounds not tested first | **green for all three** | one red test each |
| B | a closed node hands over `+inf`; `dualProofs` alone hands bounds on; a mark on a row that left hits slot 0 | **green for all three** | red |
| C | no undo after a pool row closes; the pool copy never refreshed | red (not separated) | red |
| D | mark moved behind the pool pass | red | red |

So the author's `aNodeThatUsedExtraRowsLeavesNoBoundBehind` is **not vacuous** (red in C and D). The six mutants of A and B
passed the group's tests; the confirmations above close those gaps.

## Not checked

Release build; corpus models; time per node with a full pool; the numbers of failures on the 1,500 edge models; cuts or presolve
together with `dualProofs`; eviction with more than one worker; an edge-model sweep with several workers. Step 8 and steps 1 to 6 were read
only where step 7 rests on them.

## State of the tree

The six source files equal `scratch/` (`cmp`). My probe test files are moved to `probe/` as `.txt`; no job is left running.
Full 300-model run: `probe/full.log` (`TRE02S7_FULL=1`, 86 s); edge models: `probe/p7.log`; mutants: `probe/mut_*.log`.
