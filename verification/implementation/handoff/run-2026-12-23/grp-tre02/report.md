# Group review of TRE-02 (dual-proof rows, their pool, `dualProofs`, the repair `rep-tre2`)

Reviewer: `claude-fable-5-2`. Written 2026-12-24 about 03:00 UTC. Tree: `G/pkg`, sources equal to `G/ref`
(the checkout as of about 01:57 UTC, with the fourth search pass, without TRE-03's repair).
Builds: 5 of 5 used (1 failed on my own test file; 2 with eight mutant switches compiled in and off;
3, 4 and 5 on sources equal to `G/ref`, 4 and 5 rebuilt my test file only). All debug. No release build.
Every run is in `G/review.log` as printed (18 runs); the logs are `G/scratch/run-<label>.log`.
"RAN" = a command of mine printed the number; "read" = taken from the code or a log of someone else.

## Findings

### 1. Beside `nodePropagation`, `dualProofs` changes which answer a search gives (critical by the brief's letter; the owner must say)

Tests (red): `ReviewTRE02GroupFindingTests/besideNodePropagationTheOptionLosesNoPointTheFinalCheckAccepts(method:)`
and `…/twoModelsThatHiGHSSolvesKeepTheirAnswerWithBothOptions`.
RAN: `scratch/run.sh last-findings-full 240 'ReviewTRE02GroupFindingTests' TRE02G_FULL=1 TRE02G_OUT=…/scratch/models`.

Family `edgeCycle` (mine: rows times 1e3 to 1e5, one side short by 0.5e-7 to 1e-6 of that factor, so that the
engine's tolerance, `IncumbentRule` and the checker of §13.4 disagree), 300 models, plain and default search:

| engine | pairs both / propagation | kind of answer changed | a point lost | an `.optimal` value worse |
|---|---|---|---|---|
| dual | 600 | 12 | 4 | 1 |
| primal | 600 | 18 | 7 | 0 |

With `dualProofs` alone against no option: 600 pairs an engine, 0 changed (green test
`onTheEdgeFamilyTheOptionAloneChangesNoAnswer`).

| model | `nodePropagation` | both options | HiGHS 1.16.1 defaults | HiGHS, tolerances 1e-9 | exact |
|---|---|---|---|---|---|
| cycle 81, both engines, plain | `.optimal` −20.9 | `.infeasible` | Optimal −20.8999993272 | Infeasible | no point |
| cycle 81, both engines, default | `.feasible` −20.9 | `.infeasible` | the same | | |
| cycle 26, dual, plain | `.optimal` −26.4 | `.optimal` −24.1 | Optimal −26.3999999984 | Optimal −24.1 | optimum −24.1 |
| cycle 51, primal, both searches | `.feasible` −15.7 | `.numericalFailure` | Optimal −15.8999995429 | not run | no point |
| cycle 171, both engines | `.feasible` −15.4 | `.infeasible` | Infeasible | Infeasible | no point |
| cycle 297, primal, plain | `.feasible` −3.3 | `.infeasible` | Infeasible | not run | no point |

(HiGHS run from `G/scratch`; models and answers in `G/scratch/models/cycle-*.mps`, `*.highs.txt`, `*.highs-tight.txt`.)

How to read it. The point lost is one that only the checker's rule admits (`pointRulesDisagreed`, taken by the
leaf rule of the third and fourth search pass). With both options the answer is the one of the narrow rule,
which is also the exact one. So by the brief's wording (`.infeasible` where the checker of §13.4 accepts a
point; another `.optimal` value) this is critical; by the fourth pass's own criterion ("an optimal answer is
the optimum of one of the two rules") no answer is wrong, and on cycles 171 and 297 the option's answer is
HiGHS's. What is certain: an option that is meant to save work decides which of the two rules answers, on
3 of 300 such models against HiGHS's defaults. Cycle 51 (primal) is a lost healthy case in any reading (high).

Mechanism: not established. RAN on cycle 81: the pool holds one row (2 rays); the lost point satisfies it with
a slack of 2.3e-8 of its largest coefficient (4.3e-8 on cycle 26); `tightenExtra` on the box of the point's
integers does not close it; `nodesClosedByPropagation` is 0 in both runs. Read: `propagateNode` hands what
the pool pass tightened to the node's LP only with `nodePropagation` ("`dualProofs` alone: the node goes to
its LP as it came"), which fits the option alone changing nothing. Which node LP loses the point was not run
(no build left).

### 2. Rows TRE-02.2, .3 and .5 of the specification still describe the code before the repair (medium)

Test (red, 3 issues): `…/theRowsOfTheSpecificationSayWhatTheRepairBuilt`. RAN, the same command.
Row .2 lists the fields without `allowance` and `fromRay(_ y:lp:)` without `feasibility`; row .3 says "the
constant falls by 1e-9·(1 + abs(constant))" (the code takes the allowance, then the larger of that and the
rounding); row .5 says `false` "below `atLeast − τ`" (the code allows E per term and per column).

### 3. Row TRE-02.8: "the pool is read from the tree's summary" (medium)

Test (red): `…/theTreesSummaryHoldsThePool`. RAN, the same command. `TreeSummary` has the two counters
`proofsAdded` and `proofRaysRejected` and no pool; the group's test reads the pool from the tree itself.

### 4. `theAllowanceIsTheSumOfWhatTheRowsAreGiven` cannot tell the multiplier from no multiplier (low)

RAN (mutant A, see below): with `|y_i|` taken out of the allowance the test stays green. Read: its example
has the multipliers 2 and 0.5 on the units 0.5 and 1, and 2·0.5 + 0.5·1 = 0.5 + 1. Two other tests notice the
mutant, so the code is held. No test of mine for it (no build left).

### 5. The step-six test, the coordinator's observation (low: a stale expectation, no wrong answer)

`ReviewTRE02Step6ConfirmationTests/onMixedModelsTheOptionChangesNothingAndTheRowsHold`, `differing → 43`.
RAN alone: `scratch/run.sh step6-alone 420 '…onMixedModelsTheOptionChangesNothingAndTheRowsHold'`, red in
57 s with the same 43. Not the machine. My green test `onTheStepSixModelsTheOptionChangesNoAnswer` on the
same 600 pairs: 557 the same in all five numbers, 35 differ in nodes or LP iterations only, 7 in the last
bits of the objective or the bound, 1 in the proven bound inside the gap; status or objective differ in 0.
HiGHS on six of them: every value the package's (`step6-22-u`: 27.0438010351 against 27.0438020351 on and
off alike, inside the gap). Since when (read, logs in `R/verification/implementation/handoff`):
`review-tre-02/step6-review.log` of 12-22 19:03 UTC has `differing 0` (no node read the pool then);
`run-2026-12-23/filter-rep-tre2.log` of 12-23 11:44 UTC already has 43. It is red since step TRE-02.7 and
the repair were in the checkout, not since the fourth search pass; why the 15:00 list did not show it I
do not know. With TRE-03 the checkout's own log (`tre03-filter.log`) has 84; TRE-03 is not in my tree.

## The rows against the code (read)

| row | holds | note |
|---|---|---|
| .1 | yes | `lastDualRay` after `.infeasible`, default `nil`; the open red tests of step 1 stand |
| .2 | wording | finding 2 |
| .3 | wording | finding 2 |
| .4 | yes | capacity 1,000, equal to 1e-9 of the largest coefficient, `version`; green test `thePoolRefusesWhatItHoldsAndGivesUpItsIdleRow` |
| .5 | wording | finding 2 |
| .6 | yes | check on `lp.applying(changes)`, a failing ray counted only; `keepProof` passes the search's tolerance (mutant G) |
| .7 | yes | pool pass before the matrix rows; finding 1 is about what follows it |
| .8 | wording | finding 3; the test's counts (100, debug 25) are the row's |

## What is sound (RAN, full counts, `scratch/run.sh final-conf-full 840 'ReviewTRE02GroupConfirmationTests' TRE02G_FULL=1`: 17 tests green in 117 s)

- Pure integer, 8 kinds, 800 models, 6,400 searches (4 settings, 2 engines): wrong against the enumeration 0,
  lost to the option 0, differ 0. 4,235 rays, 4,218 rows; every row holds at every feasible point (slack at
  least 1e-9 of 1 + |constant|); 2,917 points `IncumbentRule` admits, shut out by a pooled row 0.
- Mixed, 5 kinds, 500 models, 4,000 searches: wrong 0, lost 0, differ 0. 1,085 rays, 993 rows; 986 rows
  minimized over the relaxation hold; 6,989 admitted points, shut out 0.
- Default search 240 models and cuts on 240 models (960 searches each): differ 0.
- Planted family of the search repairs, 1,000 models, 8,000 searches: differ 0 (48 and 44 points taken by the
  final check's rule without the option). Edge knapsack, 300 models, 4,800 searches: differ 0.
- Determinism: 960 runs (1 and 3 threads, three each), identical to the bit. Three workers: 240 searches, wrong 0.
- No pooled row cut off a feasible point in any of this (task item 3: 2,140 seeded models of mine).
- Interior point as node engine: 70 searches, no ray, identical with and without. An engine that reports no
  ray: 320 searches identical to the bit. `presolve: .reduce`: 320 searches, lost 0.
- Rays moved by 1e-12: 486 rays, 483 pass the check, 392 rows hold at 1,002 points.
- Rays refused although right: 21 of 5,320 engine rays fail `farkasCheck`, all on the two families with
  rows scaled 1e-6 to 1e6 (17 of 671 and 4 of 229); 88 rows refused for a missing bound. Rows are lost, no
  answer. This is step 1's known finding, with a count.
- `tightenExtra`: a huge coefficient, all-fixed columns and a stale snapshot are read right (3 green tests).
- Cost, DEBUG only: a full pool (1,000 rows, 50,000 terms) costs one node 89 to 166 ms, 1.8 to 3.3 µs a
  term; about 734 KiB at capacity.

Limits of these: "shut out" asks the pooled rows alone on the point's box, no matrix row; the families are
healthy ones, and none of my confirmations noticed any of the eight mutants.

## Mutants on the repair's code (RAN, build 2, `TRE02G_MUTANT=<letter>`, the group's, the repair's and the step reviews' suites plus mine)

| mutant | noticed by |
|---|---|
| A allowance without the multiplier | `aRowOfWholeNumbersIsMissedByTheNextMultipleOrNotAtAll`, `theRowKeepsEveryPointTheRuleAdmits` |
| B mirror side not negated in `misses` | the same two |
| C a whole row is never missed | the same two |
| D `cleaned` does not take the allowance | six tests, among them `aSearchWithDualProofsKeepsTheOptimumItFindsWithout` |
| E `cleaned` without the rounding | `aDroppedTermIsPaidForAtItsBound`, `theCleanedRowHoldsWhereverTheRowsDo`, `theCleanedRowKeepsAnExactlyFeasiblePointOfLargeValues` |
| G `keepProof` without the search's tolerance | `theSearchMakesItsRowsWithItsOwnTolerance` only |
| H a flat τ for a fixed row | `aRowOfWholeNumbersIs…`, `theAllowanceIsTheSumOfWhatTheRowsAreGiven`, `theRelaxationLeavesTheRowItsStrengthInOtherUnits` |
| J cancelled reach at the smaller bound | `aColumnThatCancelsIsPaidForUpToItsReach` only |

All eight are noticed. F (`tightenExtra` without the continuous columns' part) was prepared and not built.

## The step reviews' open findings

Baseline of the others' suites on my tree (RAN, `run-base.log`): 116 tests, 20 red names (list in
`scratch/names-baseline.txt`). One is red only in the scratch tree (`theTheoremsTheCommentsOfCleanedNameExist`:
the tree has no `verification/lean`). Regraded: finding 5 (low, change the expectation); the ray check on
scaled rows stays as graded, with the count above. The other 18 were not judged one by one.

## Decisions the session took alone

- Repair applied and the group released without the owner: keep (the counts above).
- Rows weakened by an allowance instead of refused: keep; it is the owner's rule of 12-03.
- Rows keep the points of `IncumbentRule` while the tree takes leaves by the checker's wider rule (third and
  fourth search pass): the owner must say (finding 1). Widening the allowance to the checker's rule costs
  strength; leaving it means the option picks the rule.
- `dualProofs` alone hands no tightening to the node LP: keep.
- The step-six test left red since 12-23: change (finding 5).
- Rows of the specification not rewritten: change (findings 2, 3).

## Seen beside, not the group's

Edge knapsack: 200 of 300 models answer `.infeasible` where the checker accepts an enumerated point, with all
four settings alike (HiGHS on one: Infeasible). The known class of
`SearchRepair3Tests.theIntegerRowsCallAModelInfeasibleThatTheCheckerTakesAPointOf`.

## Not checked, or read and not run

- The mechanism of finding 1.
- Any release build: time per node on a 1,000-row model, ns per term (the repair's 8 to 9 ns is read).
- Option off, bit for bit against the code before TRE-02 (no such tree); only "no ray = off" was run.
- Mutant F. The actor hop per node and the duplicate scan of `add` (unmeasured costs, read).
- `RayCheck.lean` beyond its first 60 lines against the Swift check; `redgreen-tre-02/rows.md`; the bodies
  of the repair's tests but one.
- The last 16 lines changed in my test file (comments and the wording of one printed line) were parsed
  (`swiftc -parse`, exit 0) and not built; the printed line in `review.log` still says "after the matrix
  rows", which is wrong: no matrix row is examined there.
