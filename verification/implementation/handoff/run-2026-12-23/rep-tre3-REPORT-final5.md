# Repair pass of group TRE-03 (cutoff rows), 2026-12-23

Model: `claude-opus-5-6`. PKG = `/private/tmp/claude-501/s/149215044765/scratchpad/lanes/t2/pkg`,
S = `/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre3`.

**FINAL, 2026-12-24 01:58 UTC.** Parts A, B, C and D are repaired, E half. Kits in `S/kits`: `REP-rounding` (A alone), `REP-final4` (everything, 9 files),
`REP-final5` (= `REP-final4` and one new failing test, 10 files: the one to apply). HELD 2026-12-23 18:54 UTC, resumed 2026-12-24 01:03 UTC; four of the
five builds used: `be1` (B, C, D, E and a probe), `be2` (new tests), `after` (the after-run, the tree of `REP-final4`), `finding` (the tree of `REP-final5`).

## After

The brief's filter (`S/logs/red-before.log`, `S/logs/green-after.log`, `S/logs/names-diff.txt`, names in `S/logs/ZTronLPBranchAndBoundTests-names-after.txt`): 59
failing names before, 41 after. 18 are green now, none is new, no pinned number was changed. `withDualProofsOffNothingChangesByOneBit` is green before and after.
`CutoffRowRoundingTests`: 13 of 13 (`S/logs/after-2.log`). `REP-final5` adds one failing name, the finding below.

Of the brief's 24 finding tests 13 are green. The 11 that are red:
- the 2 % rule: `aRowThatProvesItsNodeIsNotLostToRoundingOnAColumnWithoutABound` (4 of 741), `searchesKeepTheRowsOfModelsWithColumnsWithoutABound` (3 of 185);
- red whatever the code says, with a green twin: `theShareOfALongObjectivePassesTwoRoundoffsWhereTheCommentSays`,
  `whatActivitySaysOfARowIsTrueOfACutoffRow`, `theDeterminismTestOfTheStepReachesAnAgeing`, `theStepsTestTellsTheRootsPairFromTheNodes`;
- without a twin: `theSearchesOfTheStepAssertThatACutoffRowClosedANode` (part E);
- left open by the brief: `aLongObjectiveIsPaidForInAColumnThatDoesNotCancel` (M2), `aColumnThatCancelsInTheCutoffRowIsPaidForWhateverItsValues` (M3),
  `aRowThatIsAddedClosesItsOwnNodeWhenItIsRead` (the comment in `TreeSearch+CutoffProofs.swift` says what happens now), `aSearchAtAWideGapEndsWithAProof` (older code).

## New finding (low: the option is off by default, no answer is wrong)

`CutoffProofFindingTests.healthyRowsAreKeptWhereACostHasNoLeastValue` (red output `S/logs/red-finding-blend-share2b.log`): on netlib's blend and share2b every
healthy row is still refused, 102 of 102 and 56 of 56. A column without an upper bound that the rows imply, and beside it a cost without a least value: parts 1
and 2 have nothing for it. How far it can reach (`S/authors/scratch/miplib_open.py`, `miplib-open.txt`: my own reader, a fixpoint over "is this end finite", so an
estimate; integer columns without written bounds count as unbounded above): of the 561 models of MIPLIB 2017 of up to 600 kB, 244 have both bounds on every column, in
175 the rows imply every missing one, in 72 part 2 pays for all that is left, and **in 70 some column gets nothing** (60 by a column of cost 0, 10 by a cost without
a least value). That is where rows can be lost, not how many are.

## Line ranges of every hunk (base -> now)

- Sources/ZTronLPBranchAndBound/BranchAndBound.swift: 1 hunks; 101-102 -> 101-105
- Sources/ZTronLPBranchAndBound/Constants.swift: 2 hunks; 83-85 -> 83-97; after 92 -> 105-112
- Sources/ZTronLPBranchAndBound/DualProofPool.swift: 37 hunks; 16 -> 16-17; 20 -> 21; 26-27 -> 27-28; after 28 -> 30-33; 30 -> 35; 34 -> 39; 170-172 -> 175-216; 177-178 -> 221-222; after 210 -> 255; 214 -> 259; after 215 -> 261; 219 -> 265-267; 228 -> 276-287; 234-235 -> 293; after 237 -> 296-408; 245-246 -> 416-419; 249 -> 422-424; after 377 -> 553-555; after 389 -> 568; 442 -> 621; 454 -> 633; 457-458 -> 636-639; 468 -> 649-650; 487 -> 669; after 493 -> 676-680; 508-511 -> 695-698; 517 -> 704; after 527 -> 715; 530 -> 718; after 532 -> 721; 538-541 -> 727-732; 543-544 -> 734-736; 548-555 -> 740-748; 557 -> 750; after 560 -> 754; after 566 -> 761; 577 -> 772-773
- Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift: 4 hunks; 405 -> 405-406; 408 -> 409-419; 418 -> 429-430; after 502 -> 515-525
- Sources/ZTronLPBranchAndBound/SearchTree.swift: 11 hunks; after 262 -> 263-265; 328 -> 331-335; 330 -> 337; after 395 -> 403; 782-785 -> 790-794; 795 -> 804; 799-800 -> 808-809; 816-817 -> 825-828; 819 -> 830-836; 825 -> 842-844; 827 -> 846-850
- Sources/ZTronLPBranchAndBound/TreeSearch+CutoffProofs.swift: 2 hunks; 19 -> 19-23; 26-27 -> 30-33
- Sources/ZTronLPBranchAndBound/TreeSearch.swift: 4 hunks; 79-80 -> 79-81; 248-250 -> 249-252; 426-430 -> 428-433; 442 -> 445-446
- NEW   Tests/ZTronLPBranchAndBoundTests/CutoffProofFindingTests.swift: 68 lines
- NEW   Tests/ZTronLPBranchAndBoundTests/CutoffRowRoundingTests.swift: 474 lines
- Tests/ZTronLPBranchAndBoundTests/DualProofCutoffTests.swift: 6 hunks; after 2 -> 3; after 448 -> 450-509; 874-878 -> 935-1007; 882-886 -> 1011-1012; 892 -> 1018; after 909 -> 1036-1101

The merge onto the checkout as it stood at 01:26 UTC (`diff3`, base `tre03/base`): no conflict from this repair. One is there in `TreeSearch.swift`, in the case
`.cutoff`, between the group's own step TRE-03.3 and the checkout; it is there without the repair too. In the merged `SearchTree.swift` every place that hands a node
out or takes one back has the counter and the held rows and marks. Merged text only: not built.

## Choices for the owner

1. Part 3 (a flat reach of 1e6 for what is left; not valid beyond it): not built, by the 2 % rule. The numbers above are the case for it. Ready, never compiled:
   `S/authors/scratch/apply_a3.py`. Another way, valid at every point (`R6_weak_duality` holds for any multipliers): move one multiplier by 1 to 4 units in its last
   place. In the Python emulation it kept all 4 rows left over; not tried on blend or share2b.
2. M2 and M3 (a long objective; a column that cancels, beyond 1e6).
3. `dualProofAffordablePayment` = 1e-6 is a judgement, a hundredth of the default gap.
4. The rows of rays lose 21 of 81 to the same rounding (TRE-02's `aRayThatPassedTheCheckIsNotLostToARoundingErrorOnAColumnWithoutABound`, red). Part 1 would apply to them.

## Not checked

HiGHS's `computeDualProof` (no source tree on this machine). The whole target, a release build, and the tree merged with the other passes. The 1.23 times is a debug
build under heavy load.

## Before (run of 18:21 UTC on the untouched tree)

`S/logs/before-build.log`, `S/logs/red-before.log` (= `ZTronLPBranchAndBoundTests-before.log`), names in
`S/logs/ZTronLPBranchAndBoundTests-names-before.txt`: 307 tests in 42 suites, 59 failing names, among them **all 24 expected ones**.
The measuring probe (`S/logs/before-2.log`; the file is in `S/authors/scratch/RoundingMeasureProbe.swift`, no longer in PKG):

| | children of the roots (step 1) | nodes at the cutoff (step 3) |
|---|---|---|
| healthy rows | 741 | 302 |
| refused | 448 | 240 |
| part 1 would keep | 294 | 146 |
| part 2 would keep | 150 | 90 |
| left | 4 (0.5 %) | 4 (1.3 %) |

Under 2 % in both: **part 3 is not built.** The rows left: a continuous column of cost 0 that no row bounds (seeds 27, 59, 96).

The size of a rounding, on 114 LPs of up to 3,600 columns (MIPLIB, netlib, drawn ones; at the optimum and at a cutoff): 6,060 basic
columns with a d_j that is not 0 and is rounding, at most 166 units of 2^-52 of abs(c_j) + sum abs(a_ij y_i) (`blend`); nothing between 10^3 and
10^10 units; reduced costs that say something from there on. The constant is 1,024 units.

## A. Healthy cutoff rows lost to rounding

**Lean, before the code:** `S/lean/CutoffRowRounding.lean` (722 lines, compiles clean with 4.36.0: exit 0, no
`sorry`, axioms `propext`, `Classical.choice`, `Quot.sound` only; log `S/logs/lean-CutoffRowRounding.log`).

| Theorem | What it says |
|---|---|
| `K1_implied` | terms dropped at bounds the rows imply leave a row that holds at every feasible point, whatever the cutoff |
| `K1_a_bound_of_a_node_is_not_one` | refuted: the same with a bound of a node |
| `K2_term`, `K2_upper`, `K2_lower` | at a point worth at most U, c_j·x_j ≤ U − (floor − g_j), where floor is the sum of the least values g_k of all cost terms |
| `K2_drop_one` | one term paid for at that bound |
| `K2_cost_zero_gets_nothing` | refuted: a bound for a column without a cost |
| `K2_needs_every_least_value` | refuted: the bound when another cost has no least value |
| `K3_one`, `K3_share` | Σ W_j·abs(x_j) ≤ Σ W_j·abs(e_j) + Θ·(f(x) − floor) with Θ the LARGEST W_j/abs(c_j), not the sum |
| `K4_stored_row`, `K4_read_at_any_cutoff`, `K4_safe_side`, `K4_from_multipliers` | the stored row (1 + Θ)·U − ρ, read at any later cutoff |
| `K4_a_payment_of_an_older_cutoff_cuts_a_point` | refuted: a payment fixed at the cutoff of the day the row was made |
| `K5_rounded_objective` | the computed objective instead of the exact one: a term of second order only |

**Which bounds part 1 reads.** `CompiledLP.impliedColumnBounds`: root level, from the rows and column bounds of the
problem alone, from no cutoff and no node, so a row cleaned at them is valid wherever the pool is read.

**HiGHS's `computeDualProof` at this place: not checked** (only the Homebrew headers are on this machine).

**Emulation before any build** (`S/authors/scratch/emulate_*.py`: doubles, exact fractions as the judge): 0 points lost
in 30,000 constructed ones; without the share of the cutoff between 259 and 298 of each 3,000 are lost.

**The reviewers' two measurements in the emulation** (the same 100 models rebuilt in Python bit for bit, LPs and bases from
HiGHS, multipliers solved in doubles; a first run of `loop1.py` had solved the root instead of each upper child, because the
model writer left out raised lower bounds; its numbers are gone from here):

| | children of the roots (`loop1.py`) | nodes at the cutoff, whole searches (`loop3.py`) |
|---|---|---|
| nodes | 741 | 337 |
| healthy rows | 739 | 337 |
| refused before | 485 | 251 |
| kept now by part 1 alone (bounds the rows imply) | 327 | 156 |
| kept now with part 2 (the cutoff's bound), of these beside part 1 | 154, 43 | 95, 32 |
| left refused | 4 (0.5 %) | 0 |

The 4 left are of two models (seeds 59 and 96) whose continuous column of cost 0 no row bounds. That is under the brief's 2 %:
part 3 is not built (`apply_a3.py` holds it ready). A shift of one multiplier by one to four units in its last place would keep
all 4 and is as valid as any multipliers (`R6_weak_duality`); not built, for the owner. The counts of the package's own engine
are below.

**After the repair, in the package** (kit `REP-rounding`; logs `S/logs/a1-1.log`, `S/logs/a1-2.log`):

| | before | after |
|---|---|---|
| step 1: healthy rows refused, children of the roots | 448 of 741 | 4 of 741 (0.5 %) |
| step 1: models left without a row | 39 of 100 | 0 |
| step 3: rows worth keeping and lost, nodes at the cutoff of searches | 233 of 295 | 3 of 185 (1.6 %) |
| step 3: models that lose all | 41 | 0 |
| step 3: rows that read the cutoff, 100 searches (170 with 1e4 for the bounds) | 62 | 182 |
| step 3: nodes of those searches (2,344 with 1e4 for the bounds) | 2,488 | 2,432 |
| step 1's M1: the constant 1,000 after `cleaned` | 998.22 | 999.99999 |

By part, counted by `healthyRowsAreNotLostToTheRoundingOfTheirMultipliers`: children of the roots 446 refused before, 293 kept at
bounds the rows imply, 149 at the cutoff's, 4 left; nodes of searches 141, 89, 49, 3 left (there are fewer nodes at the cutoff
now, because rows close them before their LP).

Green now: `theRowOfANodeIsKeptWhereABasicColumnHasNoUpperBound`, `aRowIsNotRefusedForTheSpanOfARoundingError`,
`theAllowanceOfUnboundedBasicColumnsLeavesAHealthyRowItsStrength`. Still red, with 4 and 3 rows, because they ask for 0 and the brief
says to leave fewer than 2 %: `aRowThatProvesItsNodeIsNotLostToRoundingOnAColumnWithoutABound`,
`searchesKeepTheRowsOfModelsWithColumnsWithoutABound`. All 13 tests of `CutoffRowRoundingTests` are green, among them the 200
searches against HiGHS and 3,000 points at the edge (0 lost; 602 without the share of the cutoff). In the brief's filter no
name is new among the failing ones.

**Optima of the 100 mixed models by HiGHS 1.16** (`highs_table.py`, gap 0, all 100 optimal) are in the test
`searchesThatKeepTheRowsReachTheOptimaOfHiGHS`; so are the 100 boxed ones in `S/authors/scratch/highs/`.

## B. The pool's clock

Built together with C, D and E in one build (the limit on builds), so there is one kit after `REP-rounding`, `REP-final4`, and no separate
`REP-clock` and `REP-small`.

`DualProofPool` has a third array, `uses`, beside `rows` and `ids`: when a row was last of use, in nodes the tree has handed out. The tree
gives that count to `add(_:node:at:)`, `markActive(ids:node:at:)` and `age(now:)`; the eviction of a full pool (TRE-02.4) reads it too.
`lastActive` stays the id of the node, for the reader. In a deterministic tree the marks of a node that is out wait for its `finish`, as its
rows do (`heldMarks`), and are dropped with them when it is handed back. No Lean: which rows a pool holds is no matter of validity
(`R8_any_subset`).

Green now: `aRowOfUseAtTheNodeBeforeStaysInThePool`, `aRowFoundAtAnEarlyIdIsReadByTheNextNode`, `aRowIdleForSixHundredNodesHasLeft`,
`inASearchNoRowLeavesWithinFiveHundredNodesOfItsUse`, `aMarkOfANodeThatIsOutWaitsLikeItsRows`, and TRE-02.4's
`theRowOfUseAtTheLastNodeIsNotTheFirstToLeave`. Red by construction: `theDeterminismTestOfTheStepReachesAnAgeing` (its own list of six models).

Step 5's nine searches (`R5|` lines of the logs):

| | before | after |
|---|---|---|
| rows that left within 500 nodes of a use | 12 (after 8 to 161 nodes) | 0 |
| rows that left | 14 | 3 |
| nodes, nine searches together | 13,334 | 13,338 |

The reviewer's trace reads a mark while its node is out. A deterministic tree now holds the marks back there, so for that order the trace counts idle nodes
from the day the row was found (677, 779 and 914 for the three that left). `theModelsOfTheDeterminismTestReachAnAgeing` reads the marks after `finish`.

The longer model of the determinism test is `ReviewTRE03Step5.knapsacks(2, n: 22, m: 8)`: of ten candidates the only one whose pool is aged with each
setting (2 ageings in 2,287 nodes with `dualProofs` alone, 2 in 1,555 with both). It runs with both options, twice on the rig and twice through `BranchAndBound`.
Measured in its search: rows left after 538, 544 and 572 idle nodes, and none stayed for more than 571 (the row: from 500 on, at most 100 more).

## C. `InteriorPoint` hands out what its node engine has

`InteriorPoint.infeasibilityRay` and `InteriorPoint.lastDuals` forward to the dual simplex engine that solves the nodes. Both are asked for with
`dualProofs` on only. Green now: `interiorPointReportsTheDualsItsNodeEngineHas`, and TRE-02's `interiorPointReportsTheRayItsNodeEngineHas`
(§13.17 item 79 (c)). New: `searchesOnTheInteriorPointKeepRowsOfBothKinds` (32 searches: 6 rows of rays and 12 that read the cutoff, every
optimum that of the enumeration; 0 rows before).

## D. False sentences

Green now: step 4's `theCommentOfThePassDoesNotSayThatEveryPooledRowHoldsAtEveryFeasiblePoint`, `theCommentsOfAClosedNodeNameBothCutoffs`,
`theCommentsOfTheHandOverNameTheObjectiveStep`; step 2's `thePairIsInTheUnitsOfTheProblemHandedOver`, and with it TRE-02's
`theRayIsInTheUnitsOfTheProblemHandedOver` (made true in the code, `Simplex.factorsBack`: a problem that brings its own scale factors);
`theCommentOnTheDualProofsFlagSaysWhatTheFlagDoes` (`BranchAndBound.swift`; the test was there) and `theTheoremsNamedForThePoolPassExist`.
Sentences repaired, tests red whatever a comment says, because they compute and do not read it:
`theShareOfALongObjectivePassesTwoRoundoffsWhereTheCommentSays` (its own 20,001 columns), `whatActivitySaysOfARowIsTrueOfACutoffRow` (its own comparison).
Green twins of both are in `CutoffRowRoundingTests`.

## E. Tests that hold too little

- `theStepsTestTellsTheRootsPairFromTheNodes`: twin `thePairAfterACutoffIsTheNodesAndNotTheRoots`, green (146 nodes cut off; the root's pair proves
  the cutoff at 73 of them, the node's own at all).
- `theSearchesOfTheStepAssertThatACutoffRowClosedANode`: **no twin; two forms were red, so I stopped (the rule of two cycles) and took it out.**
  First form (run `be1`: the step's 17 models, gaps 1e-4 and 0.5): at 1e-4 it held (6 and 3 nodes closed with a cutoff row, no bound above the
  optimum); at 0.5 no such row closes a node, and `+∞` handed over made no claim of a whole search false, so its bound assertion had no power.
  Second form (run `be2`: every closed node judged by enumeration; 30 packings and 6 models, gaps 1e-4 and 0.1): 1 node closed in 72 searches with
  `dualProofs` alone and none with both. Learned: the closings the step's test prints are nearly all the knapsack model's; the two drawn
  families hardly exercise such a row. A next form should take `ReviewTRE03Step5.knapsacks` with 10 to 12 columns, which can be enumerated. The second
  form's code is in `S/authors/scratch/twin3-try.swift`. Until then the reviewer's `whatACutoffRowTakesLiesAtOrAboveTheCutoffHandedOver` holds the claim, node by node.
- Step 1's L1: the reviewer's confirmations hold the two parts, `theConstantOfTheAtLeastFormIsRoundedDownward` (mutant 1) and
  `aLongObjectiveIsPaidForUpToTheReach` (mutant 2).

## What a row costs, and real models (run `be1`, probe `S/authors/scratch/RealModelsProbe.swift`, log `S/logs/be1-3.log`)

26 models (ten of MIPLIB 3, thirteen of netlib, three drawn), up to 40 nodes each that the engine cut off just above the root's value, 675 nodes:
rows kept 13 before, 334 now. *Healthy* (the row passes once the terms that are nothing but rounding on a missing bound are left out): 316.

- **MIPLIB: no healthy row is lost** (flugpl 0 of 18 kept before, 18 now; enigma 2, p0033 8, misc03 1 as before).
- **netlib's blend and share2b keep none of their 35 and 32 healthy rows.** 19 and 3 of their columns have no upper bound that the rows imply, and 4
  and 1 costs have no least value (a cost below 0 on such a column), so part 2 bounds no column at all. Both are pure LPs, which no search branches on.
- Time of a row: 1.23 times what it was, summed over the models (47.0 against 38.2 ms, debug build on a machine at a load of 800: between 0.6 and 2.3
  for single models); the implied bounds once for each problem, 0.01 to 212 ms in the same build.

## Notes for the final report

- The brief says of `BranchAndBound.swift` line 101 "no test: write one first". There is one:
  `DualProofFindingTests.theCommentOnTheDualProofsFlagSaysWhatTheFlagDoes`.
- `thePairIsInTheUnitsOfTheProblemHandedOver` measures the engine, not a comment: the sentence is made true in the
  code (`Simplex.lastDuals`), which turns `ReviewTRE02Step1FindingTests.theRayIsInTheUnitsOfTheProblemHandedOver` green too.
- Red by construction whatever the code says (own copy of a loop, a list or a number): `theShareOfALongObjective…`,
  `whatActivitySays…`, `theDeterminismTestOfTheStepReachesAnAgeing`, `theStepsTestTellsTheRootsPairFromTheNodes`,
  `theSearchesOfTheStepAssert…`. Each but the last has a green twin.
