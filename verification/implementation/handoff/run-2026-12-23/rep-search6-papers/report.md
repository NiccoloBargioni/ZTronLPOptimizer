# rep-search6: with `nodePropagation` and `dualProofs` together a search loses a point

Model: claude-opus-5-6. Finding 1 of the group review of TRE-02 (§13.17 item 79, last paragraph).

## 1. The mechanism (established before any change of a source file)

How: a scratch program (`authors/scratch/probe/trace.swift`) linked against the modules PKG came with. It is the
simplex as node engine with every call written down: the bounds of each node LP, its answer, every ray with its value and
its pooled row, and every "whole solve" of a leaf. Deterministic searches, one worker, most fractional branching, no
heuristics. `authors/scratch/leaves.py` judges each leaf's rounded point by both rules in exact rational arithmetic.
Traces: `logs/trace-81d.txt`, `trace-81p.txt`, `trace-26d.txt`, `trace-51p.txt`, `trace-171d-297p.txt`.

**In one sentence.** The point is not cut off by the pooled row, nor by the node's LP. The integer bounds the pooled row
moves join the node's `changes`, and with them the box of the leaf's *whole solve* (`expandSolvedWhole`, `solveWhole`);
in that narrower box the whole solve has no free column left whose tolerance can pay the missing 1e-6 of a side, so it
answers "infeasible" (81, 26, 171, 297), or puts the miss on another row (51), and the leaf rule closes the leaf or leaves
it unresolved. The search with `nodePropagation` alone solves the same leaf whole in the wider box and takes the point.

### Cycle 81, dual and primal node engine (the two traces agree)

- The first node at which the runs part is node 4, reached by x4 = 1, x6 = 1. The pool holds one row, from the ray of
  node 2, divided by its largest coefficient: -0.375 x1 - 0.375 x3 - x4 - 0.375 x5 - 0.875 x6 >= -1.875000023.
- What the pool pass moves there: the upper bounds of x1, x3 and x5 from 1 to 0. The row leaves each of them 6.3e-8,
  against an integer rounding tolerance of 1e-6. The bounds are right: the lost point has all three at 0.
- The node's LP: without them optimal -20.8999997323, x5 = -2.85e-8; with them optimal -20.8999998816, x6 = 0.99999998780.
  Rounded, both points are refused by `IncumbentRule` (row c2 missed by 1.02e-6 and 5.84e-7, allowed 1.00e-7) and both are
  ACCEPTED by the final check (allowed 9.57e-5). So the leaf is solved whole in both runs.
- The whole solve: in the box {x4=1, x6=1} optimal, with x5 = -2.85e-8, which pays the 1.02e-6 that row c2 lacks
  (35.906 * 2.85e-8). Its rounding is refused by `IncumbentRule`, `leftUnresolved` asks the final check, the point is taken:
  -20.9. In the box {x1=0, x3=0, x4=1, x5=0, x6=1} every integer column is fixed, presolve takes them out, the scaled optimum
  misses an unscaled bound by 1.0225e-6 (> 1e-7), the solve is repeated without scaling and ends INFEASIBLE.
- What the leaf rule sees: `case .infeasible where !hasPoint` closes the leaf. The node LP's own point, which the final
  check accepts, is in hand and is not shown to it. No other leaf has a point: `.infeasible`.

### Cycle 26, dual

The same. Pooled row -x1 - 0.778 x3 - 0.111 x4 - 0.778 x5 - 0.667 x6 >= -1.5555556 fixes x5 = 0 under x3 = x6 = 1. Without it
the leaf {x1=0, x3=1, x6=1} is solved whole with x5 = -2.88e-10 and the point (-26.4) is taken. With it the first whole solve
leaves x4 at 0.999999998, x4 is branched on, and the whole solve of {x1=0, x3=1, x4=1, x5=0, x6=1} ends infeasible; the LP
point of that leaf is accepted by the final check (row c2 missed by 1.00e-6, allowed 3.73e-3). -24.1 is what is left.

### Cycles 171 (dual) and 297 (primal)

The same: every leaf with a point is closed by an infeasible whole solve in a box in which all integer columns are fixed.

### Cycle 51, primal: the same cause, another end

- Leaf {x1=1, x3=0, x5=1, x6=0}; the pooled row fixes x2 = 0 as well. Here `short` is 9.4e-6 and row c2 has the side 0, so the
  final check allows 1e-6 there and 4.3e-4 on row c3 (side -432).
- Whole solve in the wider box: x2 = -2.72e-8 pays; rounded, the miss of 9.4e-6 stands on c3: ACCEPTED, -15.7.
- Whole solve in the narrower box: optimal, all integers whole, the miss of 9.4e-6 stands on c2: refused. The LP point's rounding
  misses c2 by 4.7e-6: refused too. `leftUnresolved` leaves the leaf unresolved, and with no incumbent at the end the search
  answers `.numericalFailure`. So taking the node LP's point where the final check accepts it repairs 81, 26 and 171, and not 51.

### What it is not

- Not the pooled row's allowance: the row holds at the lost point in all five (slack 2.3e-8 on 81), and what it fixes is right.
- Not the continuous bounds handed to the node's LP: 81 and 26 have none, and the whole solve never sees them.
- Not a node LP that ends infeasible: at each of these leaves the node LP has the point.

Consequence: `dualProofs` alone is free of it because it hands nothing back (0 of 600 pairs), and the design already leaves out
of the whole solve what was tightened for the node's LP alone ("the node has the points of its own bounds", `solveWhole`); the
integer bounds of pooled rows are the exception to that rule.

## 2. What was tried first and did not reach

A prototype on a scratch copy of the module searched the refused leaf again in its own box, without what the pool had moved
in it (`authors/scratch/work/edit.py`). It repairs 81, 171, 297 and 26, and leaves of the family 0..<300 the two pairs of
cycle 51 (primal), of the seeds 300..<2100 the cycles 1387 (dual, primal) and 1279 (primal). The reason is the same in all
three (`logs/trace-new.txt`, `logs/trace-new-1387d-1279p.txt`): what the pool fixes at a node is a BRANCHING of the search
without the pool. The two searches therefore end on other leaves: on 51 that search takes its point at
{x1=1, x3=0, x5=1, x6=0}, where x2 pays; the leaf without the pool's bounds is {x1=1, x5=1, x6=0}, where x3 pays and the
miss lands on the row that has no room for it.

Taking the node LP's own rounded point where the final check accepts it would repair 81, 26 and 171 but not 51, and would
make the option answer with points that the search without it does not take; which rule an answer goes by is the owner's.

## 3. The repair

A node at which a pooled row first moves a bound is kept as it came (`Node.proofOrigin`, a reference its descendants
share). Where a leaf below it is refused below the cutoff (its whole solve finds no point although its node LP had one,
or a point that the final check refuses too), the search goes back to that node and searches it again without the pool
(`TreeSearch.searchedAgain`), as the search with `nodePropagation` alone does. The tree does this once for an origin
(`SearchTree.absorb`); the nodes of a second search read no pooled row and have no origin, so it ends. Origins never lie
below one another, so all second searches together have at most the nodes of the search without the pool.

- The pooled rows, their allowance and everything they close or tighten are as they were.
- The draft of a second search carries the origin's own bound, parent state and branching. The leaf's bound would be too
  high for the larger box, and a point found below it would make the tree refuse its proven bound.
- Deciding "once" is left to the tree and not to a flag of the origin that workers claim: between the claim of one leaf and
  the hand-over of its draft a second leaf would be closed with nothing in the tree that stands for its box.
- No Lean file: the statement needed is there (`WiderRule.lean`, `an_empty_leaf_holds_an_accepted_point`).

## 4. A second path to the same loss (found after the first repair, mechanism established before its fix)

The first repair reaches the review's family (0 lost of 8,400 pairs). A family of my own, "steep", aims at what it does not
cover: the binaries weigh as much in the rows as the continuous columns (step s from 0.1 to 10 instead of 0.003 to 0.1), so a
binary 1e-7 off its value pays more than a row may be missed by. 9,600 pairs (seeds 0..<2400, two engines, two searches):

| | lost | worse |
|---|---|---|
| before any repair | 156 | 6 |
| after the first | 10 | 0 |

The ten are four models: 1177, 1219, 1625 (dual) and 1743 (both engines). Traces `logs/trace2-s*.txt`. One cause in all of them: at the
last node that holds the lost point every binary is fixed, partly by the pool, and the **node LP itself** ends infeasible. There
is no LP point that could be refused, so nothing of section 3 is asked.

| model | the ray's value at that node | what the final check lets the sides in it miss together |
|---|---|---|
| 1743 | 6.3e-8 | 4.7e-6 |
| 1219 | 8.7e-8 | 2.7e-6 |
| 1177 | 1.5e-7 | 6.2e-6 |
| 1625 | 1.0e-7 | 2.4e-6 |

The other infeasible nodes of the same searches have values of 0.10 to 0.41, five orders above. Without the pool the node LP of
1743 is optimal with x5 = 1 - 1.41e-7, which pays the 2.58e-4 (1821.9 * 1.41e-7), and its rounding is accepted.

So the measure is at hand: the ray itself, asked of the problem with every side moved out by what the final check allows
(`FinalCheck.widened`, `verification/lean/WiderRule.lean`, `accepted_iff_a_point_of_the_widened`). If it certifies that too, no
point that the final check accepts is in the node, and the closing stands; if not, the node goes the way of section 3.
Two variants measured on scratch copies of the module (`authors/scratch/work/edit3.py`): the bounds asked about with (A) and
without (B) what the propagation gave the continuous columns. Both repair all ten. B is a proof and A is not quite one (a derived
bound of a continuous column holds for points of the narrow rule), so B is built; it costs 3 nodes of 7,139 on the review's
mixed family (primal), A none; on the pure family both cost none.

The second step as built: `TreeSearch.solveAndExpand`, `case .infeasible`. Inside bounds that go back to a pooled row
(`node.proofOrigin`), an infeasible node LP closes the node only where its ray proves that the final check accepts no point there
(`FinalCheck.provesNoAcceptedPoint`, new, internal); otherwise the origin is searched again, once, as in section 3. An infeasible LP
without a ray goes back too. Nothing changes for a node without an origin, so for every search without both options.
Test before the fix: `SearchRepair6Tests.aNodeLPInsideThePoolsBoundsLosesNoPoint(_:)`, the four models, both kinds of search:
red in `logs/red-second.log` (20 issues). That run is of build 4, which had the new function and not yet its call.

## 5. Not covered, and why I think it may stay

A pooled row takes part in three more closings, which still take the narrow rule's word:

1. a row of the matrix closes a node before its LP, on bounds that the pool moved;
2. the pooled row itself closes a node; its allowance is made for `IncumbentRule` and not for the final check;
3. a node LP inside the pool's bounds is cut off (its bound reaches the cutoff).

1 and 2 are exercised by "steep" (nodes closed before their LP: 7,912 without the pool, 11,175 with it) and by a family built for
1, "row" (a fourth row of binaries alone that is short; 2,400 pairs): none lost, none worse. 3 would show as a worse answer: none in
any family. If one is seen later: for 1 a second propagation over `FinalCheck.widened(lp)`, for 2 the wide allowance beside the
narrow one in `DualProofRow`, for 3 the multipliers' bound on the widened problem.

## 6. Found beside it, older, left open: grade low

`SearchRepair6FindingTests.theLastLeafsOwnBoundIsNoContradictionToItsPoint()` (red; `logs/red-second.log`). With `nodePropagation`
alone, cycle 1200: a search that has settled every leaf answers `.feasible(stoppedBy: .searchExhausted)` instead of `.optimal`. The
last leaf is still in flight when its point is taken by the final check's rule; the point is worth 1.3e-7 less than the leaf's own
bound; `SearchTree.checkBound(incumbentArrived:)` reads that as a contradiction, and nothing is proven from then on. The value is
right, the word is weaker than it could be. It needs a gap below what the tolerances leave open (1e-9 here). It is also why
the word of a search can differ with both options: 5 of 4,200 pairs per engine in the review's family, 2 weaker and 3 stronger,
six models (572, 835, 1145, 1200 and 1435 traced, each with that warning on the weaker side; 766 not traced).

## 7. What it costs, and what the families say at the end

The package's own modules after build 5 against the unrepaired module (`logs/end-*.txt`, `authors/scratch/after5.sh`). "Both options" against
`nodePropagation` alone; both engines and both kinds of search together; one worker unless said.

| family | pairs | lost | worse | nodes with both, before → after | nodes without the pool |
|---|---|---|---|---|---|
| healthy: the review's mixed 0..<400 | 1,600 | 0 → 0 | 0 → 0 | 7,139 → 7,142 (+0.04 %) | 7,303 |
| healthy: the review's pure 0..<160 | 640 | 0 → 0 | 0 → 0 | 3,866 → 3,866 | 3,969 |
| healthy: cycles with room 0..<600 | 2,400 | 0 → 0 | 0 → 0 | 16,425 → 16,425 | 20,060 |
| edge 0..<2100 (the review's, short by design) | 8,400 | 92 → 0 | 20 → 0 | 43,699 → 46,733 | 48,451 |
| wide 0..<1500 (short) | 6,000 | 16 → 0 | 0 → 0 | 38,046 → 45,937 | 51,163 |
| steep 0..<2400 (short) | 9,600 | 156 → 0 | 6 → 0 | 61,043 → 68,852 | 76,066 |
| edge 0..<300, `presolve: .reduce` | 1,200 | 11 → 0 | 1 → 0 | 6,159 → 6,596 | 6,851 |
| steep 0..<300, `presolve: .reduce` | 1,200 | 13 → 0 | 2 → 0 | 7,537 → 8,252 | 9,294 |
| edge and steep 0..<300, cuts | 2,400 | 0 → 0 | 0 → 0 | 7,253 → 7,522 | 8,058 |
| edge 0..<60, interior point as node engine | 120 | 0 → 0 | 1 → 0 | 656 → 686 | 716 |
| healthy, interior point: mixed 0..<60, pure 0..<40, cycles 0..<45 | 290 | 0 → 0 | 0 → 0 | 1,655 → 1,655 | 1,815 |
| edge 0..<300, four workers | 1,200 | 7 → 0 | 6 → 2 | 6,893 → 7,255 | 7,402 |

The review's own healthy runs at full size (`logs/before-conf-full.log`, `logs/after2-conf-full.log`): nodes closed before their LP 2,385 → 2,385 on the
mixed models and 9,335 → 9,335 on the pure ones; 48 of the 51 `G2|` lines equal to the character, the other three a time, the
run with three workers, and one ray more (221 → 222) on the mixed models of kind 3.
So the weakening costs healthy models nothing that counts. On the models built to be short the pool keeps between a third and a half
of the nodes it saved (edge 36 %, wide 40 %, steep 48 %), because there a part of the search is done twice: the price of the point.

**The three searches without both options** (none, `dualProofs` alone, `nodePropagation` alone), final package against the unrepaired
module, to the bit (status, value, point, nodes, nodes closed, iterations, number of warnings): 4,200 answers equal
(`logs/end-bits-*`). By reading: `Node.proofOrigin` is only set where a pooled row moved a bound that is handed back, which needs both.

**The two worse answers with four workers** are cycles 26 and 88. That search is not deterministic, so each was run 300 times with and
without the pool (`logs/repeat-four.txt`). 88: -17.6 in 236 runs without and 252 with it; no difference. 26, dual: -24.1 in 17 runs
without and 236 with it (primal 10 and 6). The trace (`logs/trace4-26d.txt`) shows the second search arrive at the leaf after another
worker has found -24.1; there the reduced-cost fixing takes the point, as it does in the 17 runs without the pool. It is section 8.

## 8. Met on the way, older, in the default search: grade medium

An incumbent keeps a better point out. The leaf x1 = 0, x3 = 1, x6 = 1 of cycle 26 has a point worth -26.4 that only the final check
passes, and the search takes it if the leaf comes first. If the search holds -24.1 already, the reduced-cost fixing at that cutoff
sets x4 = 1 and x5 = 0, rightly; every integer column is fixed, the whole solve is infeasible, and the leaf is closed. The cause is
that of section 1 with another source of bounds, and it needs none of the options. The answer is `.optimal` with the best value of the model as
written (-24.1); it is not the best the search accepts, so which of them is right is the owner's question again.
Red output: `logs/owed-red.txt` (a scratch program with the test's body, `authors/scratch/probe/owed.swift`). The test itself,
`SearchRepair6OwedFindingTests.anIncumbentKeepsNoBetterPointOut(_:)`, is in `authors/scratch/owed/SearchRepair6OwedTests.swift`:
type-checked against the final module and the test target, NOT built, because my five builds were used; so it is NOT in the kit.
A way to repair it: solve such a leaf whole in the box it came with, without what the fixing took at the cutoff.

## 9. Runs and lists

Builds: 5 of 5 (`logs/build*.log`): 1 the state I got, 2 the tests of the first step, 3 its repair, 4 the tests of the second step with the
new function not yet called, 5 its call. Everything else was compiled in scratch: one module copy or one probe file at a time.

| test | red | green |
|---|---|---|
| `ReviewTRE02GroupFindingTests.besideNodePropagationTheOptionLosesNoPointTheFinalCheckAccepts(method:)` | `red-before.log` | `green-after.log` |
| `ReviewTRE02GroupFindingTests.twoModelsThatHiGHSSolvesKeepTheirAnswerWithBothOptions()` | `red-before.log` | `green-after.log` |
| `SearchRepair6Tests.aModelThatLostItsPointAnswersAsWithoutTheOption(_:)`, 10 cases | `red-own.log` | `green-second.log` |
| `SearchRepair6Tests.aNodeLPInsideThePoolsBoundsLosesNoPoint(_:)`, 5 cases | `red-second.log` | `green-second.log` |

Green from the start or tests of the new parts: `whatThePoolFixesLeavesALeafNothingToPayWith(_:)`, `aHealthyModelTakesTheNodesItTook(_:)` (its counts were
read from the unrepaired build and hold to the node), `aRayWithinWhatTheFinalCheckAllowsProvesNoNodeEmpty()`,
`theNodesBelowABoundOfThePoolKnowWhereItCameFrom()`, `theTreeSearchesAnOriginAgainOnce()`, `aNodeThatGivesUpItsStateKeepsItsOriginWithoutOne()`.

**The filter of the brief**, before 47 names (`logs/before-union-names.txt`), after build 5: 45 names (`logs/after2-filter-names.txt`):
the two tests of the finding are gone, no name is new.

**The whole branch-and-bound target** after build 5, in four parts (1,805 tests, 12 minutes; `logs/whole-1..4.log`): 295 names
(`logs/whole-after-names.txt`).
- Against the list of my starting state, `whole-bb-after-search5-names.txt` (298). New: `theLastLeafsOwnBoundIsNoContradictionToItsPoint()` (the
  bare failing test of section 6) and `theTheoremsTheCommentsOfCleanedNameExist()` (reads `verification/lean/DualProofs.lean`, which my working
  tree does not have; red in `logs/before-filter.log` as well). Gone: the two tests of the finding; and three that are not mine:
  `searchesWithAnUnresolvedLeafAgree()` (runs two threads twenty times: red or green by chance),
  `theObservedEngineIsTheSearchOfSimplexItself(_:)` and `theSearchWithGomoryAndMIREnds()` (red in that list and not in the brief's).
- Against the brief's list, `whole-bb-after-tre03-spx2-names.txt` (293): ten new, eight gone. Nine of the new ones are in the list of my starting
  state or explained above, the tenth is the bare failing test; seven of the gone ones are gone there too, the eighth is the test with two threads.
- No test that was green before is red now, and no pinned number moved.

Outside the target: `ZTronLPLivenessTests` (27 tests; one of its files builds `SearchTree` itself) and `LayeringTests` (2) pass
(`logs/after2-other.log`).

Lint (`Scripts/lint.sh`): the same 72 lines before and after; none names a file of mine.

## 10. Decisions taken alone

1. The search goes back to the node where the pool first moved a bound, once, instead of taking the node LP's rounded point (repairs four of
   the five models and answers by a rule the search without the option does not use there) or solving the leaf on widened sides (the same).
2. The pooled rows and their allowance are untouched: at every lost point examined the row holds and what it fixes is right.
3. A second step beyond the brief's family, since a family of my own still lost 10 of 9,600. It used the second repair cycle.
4. The certificate is asked of the integer box with the continuous columns at the model's bounds: a proof, for 3 nodes in 7,139.
5. The origin's size is not in `Node.approximateBytes`; a node that gives up its parent's state gives up the origin's as well.
6. One clause in the doc comment of the public `SearchOptions.dualProofs`; no declaration changed. No Lean file: `WiderRule.lean` has the statement.
7. The specification is not edited. Suggested for row TRE-02.7: "Where a leaf's point is refused inside bounds a pooled row moved, or a node LP is
   infeasible there without a certificate that holds of the final check's sides, the node that first had such a bound is searched again,
   once, without the pool."

## 11. Slips, and what was not checked

- At 03:29:46 to 03:29:51 UTC I linked a scratch program (one file, 6 s of `swiftc`) although my hold had been released at 03:29:37. The scripts
  now refuse unless `search5` holds the lock.
- The premise test of the first repair was drafted wrongly (it read the model as given and not the presolved one); corrected before the
  repair was built, after a measurement (`logs/premise.txt`).
- At 04:31 I ended my own type-check of all test files (process 87401, started by `build4.sh`), which was too slow, and checked my file alone instead.
- HiGHS was not run. No release build. No model of MIPLIB. The kit's sources were compared with the repository at 04:37 UTC: the four
  source files there are the ones I started from; two test files are new there and use nothing whose signature changed.
- `TreeSearch.leftUnresolved` takes the node and no longer its id: internal, and no test calls it.

