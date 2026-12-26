# Review of step TRE-01.5 (propagation at a node before its LP)

Reviewer: claude-opus-5-6. Tree: `step5/tree` (steps 1 to 6). Test file:
`tree/Tests/ZTronLPBranchAndBoundTests/ReviewTRE01Step5Tests.swift`, 9 tests, 2 red and 7 green
(`review.log`: 6.2 s of tests, 21 CPU seconds with the build, at a load average near 800).

**Verdict.** The row is met as worded. No critical, high or cost finding: no bound of one node
reached another, no node holding a feasible point was closed, and with the option off nothing
of the step runs. Two small findings.

## Findings

### 1. Medium by the brief's scale (a false sentence); harmless in itself
`TreeSearch.swift:327` (this step) and `:340` (step 6): the doc comment of `propagateNode`
rests "its bounds are valid as far as it got" on the theorem `N8_work_limit_stop` of
`NodePropagation.lean`. The file has no such theorem. The statement itself is proved, under the
name `N8a_stopped_anywhere`.
- How I know: every theorem name cited in the branch-and-bound sources and in
  `NodePropagationTests.swift` searched for in the Lean file.
- Repair: change the name in the two places.
- Test: `theTheoremNamedForTheWorkLimitExists` (red). It reads only the names starting with `N8`.

### 2. Low: a stop is not seen between nodes closed by propagation
`TreeSearch.swift:205` and `:341`. `process` ticks the gate once a node and `propagateNode` never
asks it. A tick looks at the clock and the flag only every "stride" ticks, up to 64. The author's
"at most two propagations of 10·nnz between two ticks" is right, but a tick is not a look.
- Ran: at the longest stride, **63 more nodes were propagated and closed** after the stop flag was
  raised. A deadline or a cancellation goes the same way. A node with an LP ticks at every simplex
  iteration, so it stops inside its LP.
- Why low (read, not timed): the stride is 64 only while ticks come about every 30 µs or faster,
  which means small models, and one slow interval shortens it. A normal node costs about one pass
  over the matrix. The worst case is about 25 passes a node, when both propagations reach their limit.
- One propagation on a very large model is also a stretch that cannot be stopped. README's list of
  such stretches (section on cancellation latency) does not name it.
- Repair: read `gate.pendingStop` before the propagation and throw it.
- Test: `aRaisedStopEndsTheRunOfNodesClosedByPropagation` (red, 63 against at most 1).

## Checked and found sound (ran, unless marked "read")

- **The undo.** 100 seeded searches of up to 40 nodes: 2,416 propagated nodes, 267 closed, 511
  versions of the global bounds. After every node the worker's propagator equals, bit for bit
  (bounds, both activities of every row with their allowances, trail height, queue in order), a
  propagator that took the same global bounds at the same moments and saw no node.
  - 102 nodes had the base level at its work limit, 84 had the node's own propagation at its limit.
  - In the 2,234 cases with an empty queue and current global bounds, the bounds also equal those
    of a new propagator given the global bounds alone.
  - A node whose LP throws, and a node a stop signal ends, leave the base level too.
- **Item 53 of §13.17** (read). (b), the trail that is never dropped, costs memory only. It does
  apply here: nothing undoes below the base level, so what the base derives stays on the trail
  (7,192 entries on a 38-nonzero model built to creep). (e) concerns only the row named in
  `.infeasible(row:)`, which this code does not read. Neither can carry a bound across nodes.
- **No node with a feasible point is closed.** 200 models with a point planted on their rows, 8
  boxes around it each, global fixings under a cutoff just above its objective: 1,600 of 1,600
  open, and none of the 4,714 bounds handed back shuts the point out. 591 boxes beside the point
  were closed in between by the same worker.
- **Whole searches.** 10 all-integer planted models, 601 nodes closed by propagation: `.optimal`,
  the objective of the search without the option, the bound on the right side, with one
  deterministic worker and with `threads = 4` without `deterministic`.
- **What a closed node hands over** (read). `tightenGlobal(_:below:)` already lowered
  `prunedBound` to the smallest cutoff, so the node's own hand-over can never raise the claim.
  It is sound under an objective step too (`partsBound`). A child that inherits a bound valid only
  below a cutoff, taken by a worker with an older snapshot, is covered by the same record.
- **The snapshot decides nothing that must hold for every point** (read): the incumbent test, the
  rounding heuristic and the cut loop use the problem's own bounds.
- **Tolerances.** The propagator has the engine's, those of the incumbent test: with 1e-6 a branch
  whose row is missed by 5e-7 stays open, with 1e-7 it is closed.
- **Cost.** Eight nodes down one dive: 0.45 to 1.08 passes over the matrix a node, against 2 to 12
  LP iterations on 60 × 200 (6,012 nonzeros) and 6 to 14 on 150 × 600 (44,923). At the limit a
  node costs about 25 passes (two propagations and the undo), within the 30 my test allows.
- **Option off.** No propagator is built and the scratch stays as made; the only other addition on
  that path is a counter that stays 0 (read).

## The author's readings
5a, 5c, 5d and 5f are safe. 5b (no confirmation by an LP) rests on the propagator's promise; the
planted models did not break it. 5e, not measured by the author: a base level at its limit makes
each node repeat the base's rows and throw that work away. It ended by itself in my models, since
every base call that changes a bound gets further, and one that changes none finishes.

## Mutants of `propagateNode` (ran)
All 27 tests of `NodePropagationTests` pass with each of these; the confirmation suite fails.

| Run | Change | Killed by |
|---|---|---|
| F | no undo when the node's propagation ends at `.limit` (**a leak between nodes**) | `noBoundOfANodeStaysInTheWorkersPropagator`, `aNodeWithAFeasiblePointIsNeverClosed`, `aPropagationAtItsWorkLimitClosesNothingAndStops` |
| BC | `.limit` read as "closed", at the base and at the node (**cuts off feasible points**) | `aPropagationAtItsWorkLimitClosesNothingAndStops`, `aNodeWithAFeasiblePointIsNeverClosed` |
| AD | no work limit | `aPropagationAtItsWorkLimitClosesNothingAndStops` |
| AD | the default tolerances in place of the engine's | `thePropagatorHasTheTolerancesOfTheEngine` |

The two changes of AD were run together, and so were the two of BC. The group's tests never
reach a work limit. By reading only: dropping the undo, the refresh, the cutoff handed over or the
counter is caught by the author's tests. `TreeSearch.swift` was put back from `scratch/` after each
run; all four originals compare equal (`cmp`), and the last run is on them.

## For step 6
`TreeSearch.swift:237` and `NodePropagationTests.swift:757-758` cite `N6d_child_inherits` and
`N6e_continuous_for_this_lp`; neither exists (`N6d_tightened_lp`, `N6e_children_without_continuous` do).

## Not checked
- F1, and whether step 5 alone (kit TRE-01.5) shows it; the mixed models here are judged at the
  propagation, not by a whole search.
- Seconds, a release build, MIPLIB models, a real deadline or cancellation in a whole search.
- `presolve: .reduce`, cuts, an engine whose state is not a `Basis`, the search behind an unbounded root.
- Several workers beyond the 10 models above; no thread sanitizer.
- A whole-search comparison with the option off against the files before the group.
