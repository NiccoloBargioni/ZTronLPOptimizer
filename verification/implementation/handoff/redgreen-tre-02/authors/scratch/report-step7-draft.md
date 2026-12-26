
## TRE-02.7: the pool's rows at the nodes

Clock: CLOCKLINE

- **Built** (`TreeSearch.swift`, `SearchTree.swift`, `DualProofPool.swift`): `solveAndExpand`
  takes the node step when `nodePropagation || dualProofs`; `propagateNode` has a `node:`
  parameter (the id; `nil` by default, for callers that have no node), refreshes the worker's
  copy of the pool (`WorkerScratch.proofs`, by `tree.proofs(ifNewerThan:)`), and after the
  node's bounds are set and **before the rows of the matrix are propagated** sends each row
  of the copy with `usesCutoff == false` once through `tightenExtra`, in slot order: `false`
  closes the node; the pass stops after the work of one propagation (10 times the nonzeros).
  The rows that closed the node or set a bound are reported to the tree after the undo
  (`markProofsActive(ids:node:)`), which writes the node's id as their `lastActive`.
- **The undo.** The bounds a pooled row sets go through `setBounds` onto the propagator's
  trail above the node's mark; the one `undo(to: mark)` of TRE-01 takes them back, whatever
  the result. **The brief's required test, `aNodeThatUsedExtraRowsLeavesNoBoundBehind`:**
  after each of five nodes (a pooled row tightened and the LP ran; a pooled row closed, twice;
  the rows said nothing, twice) the worker's propagator equals, bit for bit in bounds,
  activities, queue and trail height, a second propagator that was taken through the
  base-level steps alone; with `dualProofs` alone and beside `nodePropagation` (where the
  base level itself moves after the incumbent of node 12, which is why the reference is
  stepped and not fresh). The nodes after the closed ones are not closed.
- **What a closed node hands over** (proofs' report, points 8 and 9): what every node closed
  before its LP hands over, `scratch.boundsCutoff`: +∞ while the base level holds for every
  point, the cutoff of the global bounds otherwise. The pooled rows themselves are valid for
  every feasible point (step 6), so they add no cutoff of their own.
- **`dualProofs` without `nodePropagation`** (the rows' note): the rows of the matrix are not
  propagated, at the base level or at the node (`propagate(workLimit: -1)`, which examines no
  row), and **nothing is handed back**: the node is closed by a pooled row or goes to its LP
  with its own bounds (tested: the LP is asked for the node's bounds and nothing else). While
  the worker's copy of the pool is empty the step does nothing, not even make a propagator.
- **Open choices:**
  - *7a, activity is reported by a row's id, and a mark does not raise `version`:* the pool
    keeps `ids` beside `rows` (the version at which a row was taken); a worker names the rows
    of its copy by them, and the tree marks those still held. A slot number would name
    another row after a replacement. Were a mark a "change" (4d), every worker would copy the
    whole pool again after every node at which a row was of use.
  - *7b, with `dualProofs` alone the bounds a pooled row tightens are not handed to the LP or
    the children.* It would be sound (`R5_tighten`) and one line (the `else if` in
    `propagateNode`); I left it out because the note names the step of TRE-01.5 (closing),
    and because handing tightened bounds to the LP is where TRE-01's open finding F1 lives.
  - *7c, one counter:* a node a pooled row closes counts in `nodesClosedByPropagation`.
  - *7d, a node whose own bounds cross* is closed by the same step also with `dualProofs`
    alone (once the pool is not empty), and no row is marked for it.
  - *7e, the order of the pass* is the slot order, and under the work limit the first rows
    are the ones looked at, at every node.
- **Tests:** `aPooledRowClosesTheSiblingSubtree` (by hand, node by node: the LP of x = 1,
  w = 0 leaves the row; x = 1, w = 1 is closed with no LP started, hands over +∞, and is the
  row's `lastActive`; x = 0 goes to its LP and leaves the mark), `aSearchClosesTheSiblingWithoutItsLP`
  (the worker loop: one LP for three nodes), `aNodeThatUsedExtraRowsLeavesNoBoundBehind`;
  each for `dualProofs` alone and for both options. All three red against the tree of kit 6
  (37 issues). **Two of my tests were wrong on their first run with the code and were
  corrected** (`logs/TRE-02.7-green.log` of that run was overwritten): the first used
  TRE-01's `RecordingEngine`, which has no ray, so no row was ever kept (now `RayEngine` with
  a log); the undo test compared with a fresh propagator although the incumbent of node 12
  moves the base level beside `nodePropagation` (now the stepped reference). Neither showed
  a fault in the code. **Green before any further code, a confirmation:**
  `dualProofsOnTheModelOfTheFlagsTest` (through `BranchAndBound`: same objective and bound to
  the bit, nodes closed, fewer node LPs).
- **A test of TRE-01 changed:** `NodePropagationTests.theFlagsWithoutCodeBehindThemChangeNothing`
  held `dualProofs` among the flags that change nothing. From this kit on that is false by
  the row; the test keeps `restarts` and `symmetry`.
- **Whole targets after the step:** WHOLELINE
- **Not yet:** rows from nodes above the cutoff and their reading (`usesCutoff` rows are
  skipped here; TRE-03.1 to 03.4); ageing (TRE-03.5); with several workers (a search that is
  not deterministic: a deterministic one has one worker) a worker's copy of the pool is as
  old as its last node and the rows arrive in the order the workers find them; no
  confirmation by an LP of a node the pool closed; no test of twenty deterministic runs
  with `dualProofs` (TRE-03.5's).
