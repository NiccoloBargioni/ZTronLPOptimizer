# Review of step TRE-03.5 (ageing of the pool; row order in a deterministic search)

Reviewer model: claude-opus-5-6. Tests: `review/step5/ReviewTRE03Step5Tests.swift` (also in `TREE`, compiled, tree clean).
Command: `swift test --skip-build --filter ReviewTRE03Step5`, output `review.log` (11 tests: 6 red on purpose, 5 green).
Fingerprint test and first full run: `run2.log`. Mutants: `mutants.log` (script `mutate.py`). Debug build, shared tree at the state after step 6.

## Findings

No critical, no high.

### 1. medium, RAN: node ids are not a clock, so a row in use is aged out and an idle one stays
`DualProofPool.age(now:)` (`DualProofPool.swift` 555) compares `now`, the id of the node handed out, with `lastActive`, the id
of the node of the last use. Ids are given at creation; a node made early and handed out late has a low id. A use there leaves
a low mark (or none: `markActive` takes the maximum), and the next 100th node usually has a new, high id.
- `aRowOfUseAtTheNodeBeforeStaysInThePool`: a row of use at every one of 99 nodes is gone at the 100th (id 600).
- `aRowFoundAtAnEarlyIdIsReadByTheNextNode`: deterministic tree; the row found at node 2, the 599th handed out, is taken and
  aged out inside the same `finish`. No node ever reads it.
- `aRowIdleForSixHundredNodesHasLeft`: a row found at node 700 (handed out first) is still there after 649 idle nodes.
- `inASearchNoRowLeavesWithinFiveHundredNodesOfItsUse`: nine real searches (knapsacks of 18 and 22 binaries, 721 to 2,282
  nodes, `dualProofs` alone): 14 rows left the pool, **12 of them within 161 nodes of their last use**. By order:
  best-bound 11 of 11 (after 8 to 161 nodes), the default order 1 of 1 (after 84), deterministic 0 of 2 (533, 551).
  The idle time measured is at least the true one. None was lost before a node had read it in these searches.
Why medium: no answer can change (`R8_any_subset`), and most rows stayed (12 lost of 369 taken). But §8.9 ("no bound and no node in
500 nodes") and "an active row stays" are not met in a search, and three comments are false: `age(now:)` ("a row that closed a
node or moved a bound less than `idleLimit` nodes ago stays"), `dualProofIdleLimit`, `dualProofAgeingInterval` ("stays up to this many more").
The author's open choice 8 names only the harmless half ("the difference is then negative and nothing leaves").
Smallest repair seen, not built: one clock, the tree's `handedOut`. Keep the use of each slot in it (a second mark, so
`lastActive` can stay the node's id for the tests that read it) and age by it. `age(now: handedOut)` alone is not enough: with
that mutant `aRowFoundAtAnEarlyId…` and `aRowIdleForSixHundred…` stay red.
Seen in TRE-02.4, same cause: a full pool drops the smallest `lastActive`, which can be the row used last (read, not run).

### 2. medium, RAN: the determinism test of the row never reaches an ageing
`deterministicRunsWithDualProofsAreIdentical`: its longest search hands out 16 nodes; the pool is first aged at the 100th.
Red: `theDeterminismTestOfTheStepReachesAnAgeing`. It stayed green with all four mutants in place. The property itself holds: see "Sound".
Smallest repair: add one model of a few hundred nodes or more (`ReviewTRE03Step5.knapsacks(11, n: 18, m: 6)`: 1,398 nodes; with both options 960 nodes and a row ages out).

### 3. low in effect (a false sentence, so medium by the letter of the table), RAN: "the pool changes only between two nodes"
Comment of `SearchTree.addProof`. The rows of a node that is out are held, its marks are not: `markProofsActive` writes
`lastActive` while the node is out. Red: `aMarkOfANodeThatIsOutWaitsLikeItsRows`. Harmless with the one worker a deterministic search has.
The author's report says it; the code does not. Repair: one sentence, or hold the marks too.

## The row, clause by clause

| Clause | |
|---|---|
| `mutating age(now:)` removes rows with node − lastActive ≥ idleLimit | met as written; 500 drawn pools against the definition |
| the tree calls it at every 100th node it hands out | met at all three places (`next`, the dive in `absorb`, `wake`) |
| deterministic: `addProof` in node order, when nodes finish | met (`finish`; dropped in `abandon`, `R8_any_subset`) |
| `idleRowsLeaveThePool` (an active row stays) | met on the struct; **not met in a search** (finding 1) |
| twenty runs agree on status, objective, nodes, `proofsAdded` | met, on searches of at most 16 nodes, so without an ageing (finding 2) |
| a 2-thread run reaches the same optimum | met; also with 3 threads on searches of 490 to 1,398 nodes (count with one worker) |

## Open choices of this step
- 8 (`now` is a node id): would not keep; finding 1.
- 9 (ageing runs on ray rows without an incumbent): keep; it is what §8.9 says of the pool.
- 12: no test of an earlier group is changed in this step's diff; nothing to judge.

## Sound
- **Option off** (RAN): `withDualProofsOffNothingChangesByOneBit` green (`run2.log`). Read: with an empty pool `age` returns before it writes;
  `heldProofs` stays empty; the cost is one count and one remainder a node. `anEmptyPoolAgesToItself`: version 0 after 1,200 nodes.
- **Deterministic searches with ageing** (RAN): `searchesWhoseRowsAgeOutRepeatAndKeepTheirOptimum`: three runs agree in status, bits of objective
  and bound, nodes, iterations, order of ids, pool ids, marks and constants; the optimum is that of all 2^18 points, in both orders and through
  `BranchAndBound` with one and three threads. By reading: one worker (`BranchAndBound.swift` 497), no iteration over the dictionary of held rows, no clock read.
- **Removal cannot change an answer** (read): what a row took from a node is already handed to the tree; `R8_any_subset` exists in `DualProofs.lean` (1575) and says this.
- Old worker copies: marks go by id and find moved rows; `version` rises, so workers refresh (`aMarkFromAnOldCopyFindsTheRowThatMoved`).
- Every path of a held row: `finish` (taken in order), `abandon` (dropped), root or a node not out (at once), retry (a new id, nothing held).

## Mutants (one build, four)
| Mutant | Result |
|---|---|
| `wake()` does not count the node | survives the step's tests that ran; killed by my `aNodeHandedToAWaitingWorkerCounts` |
| `age(now: handedOut)` instead of the node's id | survives the step's tests: in their chain id and count agree |
| rows of a node that is out are taken at once | killed by `inADeterministicSearchARowEntersThePoolWhenItsNodeFinishes` |
| `<=` for `<` in `age` | killed by `idleRowsLeaveThePool` |
The step's tests that ran: its four of TRE-03.5. A mutant of the version count was not built (read: `idleRowsLeaveThePool` asserts it).

## Not checked
Release build; models larger than 22 columns to the end; the effect of finding 1 on node counts or time; the interior point engine;
long searches under `nodePropagation` in the default order; a deterministic search ended by a time limit (timing dependent before this group too).
A first count of "never read" rows (in `run2.log`) was an error of my test for the non-deterministic orders; corrected, `review.log` holds the right one (0).
