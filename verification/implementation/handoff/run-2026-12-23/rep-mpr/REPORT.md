# Repair of item 76 (a), (b), (c) and 78 (b): the doubleton equations

Model: claude-opus-5-6. State: repaired; the final whole-target runs are at the end.

## Before the repair

- Error analysis first: `S/lean/DoubletonErrors.lean`, compiled with the 4.36.0 binary: exit 0, no warning,
  27 `#print axioms`, only propext, Classical.choice, Quot.sound.
- `ZTronLPCoreTests`: 1306 tests, 90 failing names. `ZTronLPSimplexTests`: 642 tests, 52 failing names.
  B&B suites with `presolve: .reduce` (filter ReviewMPR02|ReducedSearch|ReviewUNB01|UnboundedRelaxation|
  ReviewPRE23Search|ReviewCUT23): 146 tests, 39 failing names. All on the untouched state.
- The eleven review files compile on this state with NO edit at all.
- `S/logs/red-before.log`: 50 red names of the reviews (MPR-03: 3+3+5+7+7+6, MPR-04: 4+4+5+6, as the brief
  expects) and `aModelWithAnOptimumGetsNoColumnThatImprovesForever` of `DoubletonFindingTests`.

## Decisions that deviate from the letter of the brief (say these first)

1. **The order of two continuous columns: 2, not 1.** The brief's decision for the owner is "remove the one that makes
   |q| smaller". Built: the row's order (fewer entries) stands while the growth (the product of the ratios along the
   chain) is at most `doubletonOrderGrowth` = 2; above it the column leaves that makes the growth smaller. Reasons: 2 is
   HiGHS's own factor (the owner's standing preference: the same pick); the example of row MPR-03.4 (`x + 2y = 4`, both
   ends supplied by x) needs it; with 1, 27 names of hand models turn red, with 2 four, each with a twin. What 2 costs
   against 1: a removed column may come back up to 2e-7 outside a bound where an engine leaves the kept one 1e-7
   outside (measured 1.8e-7 for 9e-8). One line: `CoreConstants.doubletonOrderGrowth`.
2. **A growth limit, also 2, above which neither column leaves** (`doubletonGrowthLimit`), except: the kept column's
   box is at least 1/2 wide (the error is then at most twice the tolerance as a part of the removed column's range),
   one value, or has no bound; an integer kept column; a kept column in no other row. First built as 100 (the feasibility
   tolerance over the ratio test's slack of 1e-9): REFUTED by measurement, an answer may hold a column 9e-8 outside;
   see "The growth limit" below.
3. **A longer column may leave (100 instead of 4 entries) where the row's order would let an error grow**
   (`doubletonLongestColumn`): on the corpora 12 and 13 equations have a ratio above 2 in the row's order, 3 and 6 of
   them a partner in more than 4 rows, the longest 36. Without it those reductions would be lost.

## What HiGHS 1.16.1 does (source on this machine, `HPresolve.cpp` 2269-2435, 4824-4884)

Mixed pair: the continuous column leaves. Integer pair: the smaller |coefficient| leaves, ties the sparser. Two
continuous: a column in this row only leaves first whatever the ratio; else, where the two sizes differ and
max|a| <= 2 min|a|, the shorter column; else the larger |coefficient| (|q| < 1). x_k's bound is replaced only where the
implied end is beyond it by more than the feasibility tolerance. No limit on a ratio, a chain, a row's spread or the
number of entries.

## Findings, repaired (names red in `S/logs/red-before.log`, green in `S/logs/green-after.log`)

**(a)** `aChainOfDoubletonsKeepsTheOptimum`, `aChainOfEquationsKeepsTheOptimumOfALinearProgram`.
Every column that stands for others carries a load (`PresolveWorkspace.doubletonLoads`): the growth, which is the largest
product of ratios behind it, and what those columns already miss. The choice of the column that leaves and the refusal
`.precision` read the growth. Claims `E1_move`, `E2_step`, `E2_attained`, `E3_product`, `E3_no_growth`, `E7_role`;
refuted: a limit on each ratio alone (`E3_each_ratio_refuted`). The chain of twenty rows of the finding loses 18 rows.

**(b)** `theSnapOfAnIntegerEndKeepsTheRemovedColumnInItsBounds`, `anIntegerPointWithinTheToleranceIsNotLost`,
`aCrossingWithinTheToleranceKeepsTheRemovedColumnInItsBounds`, `aCrossingWithinTheToleranceKeepsTheRemovedColumnInItsBox`,
`aCrossingWithinTheToleranceDoesNotThrowTheRemovedColumnOutOfItsBox`, `theRoundingOfTheRowDoesNotMakeAModelInfeasible`,
`theShiftOfARowBoundDoesNotLoseTheRowsOwnDigits`.
The snap of an integer end takes the outermost whole number at which x_j misses its bound by no more than it may
(`E5_whole_iff`, `E5_whole_iff_upper`; refuted both ways: `E5_snap_too_loose`, `E5_snap_too_tight`). Ends that cross settle
on the one that is missed least, not on the midpoint (`E4_between`, `E4_ends`, `E4_iff`; `E4_midpoint_refuted`), with the
row's recorded rounding on top (`E6_end`, `E6_crossing`). A shift of another row's bound that costs it more digits than the
tolerance is refused (`E8_shift`, `E8_attained`).

**(c)** `ofTwoContinuousColumnsTheTinyEntryDoesNotLeave`, `aLargeRightHandSideKeepsTheRemovedColumnInsideItsBounds`,
`theSnapOfAnIntegerPartnersEndIsWorthNoMoreThanTheTolerance`, `aWholePairInDecimalsIsTakenOverAWideBox`,
`theLimitDoesNotRefuseARowTheSubstitutionLeavesNoWorse`,
`anEndOfTheKeptColumnKeepsTheRemovedColumnInItsBoxForEveryRatioTaken`.
The order (decision 1 above), x_j at the ends of the box as the postsolve computes it, the whole pair judged by the
rounding of its own numbers (`E9_whole_pair`, `E9_tenths`), the 1e8 limit on the row as it would be (`E6_row`).

**78 (b)** `aReducedCostWithinTheToleranceIsNotMadeLargerByTheRatio`,
`anExpandedBasisOfATransferredEndReducesToTheBasisItCameFrom`, `everyExpandedBasisReducesToTheRightNumberOfBasicColumns`,
`theKeptColumnsReducedCostIsZeroAlsoWhereTheRemovedOneIsDear`.
`reduceBasis` inverts a transferred end; a d'_k within the dual tolerance is not handed on where |q| < 1 (a threshold of 0
instead of the tolerance would leave 1.28e-7 for a noise of 1e-9); the second formula is read once more after the row's
dual moved.

**Low, green on the way**: `theCommentOnTheToleratedMissNamesTheUnboundedBox`,
`theCostOfAnOutwardEndIsNotFarInsideTheTolerance`, `theErrorOfAnEndIsNotTwoUnitsInTheLastPlace`,
`movingTheBoundsCountsNothing`.

The old comments of the rule cited fifteen theorem names that are in no file; the ones I rewrote cite real names only.

## The growth limit (`S/logs/limit1.log`, `S/logs/seeds.log`)

A pair `x0 + q x1 = b`, rows of x1 up to 9e-8 beyond the end that a bound of x0 gives it, x0 made to leave whatever
the ratio; 400 models per ratio, about 255 solved. x0 missed by more than 1e-7 (dual / primal):

| q (x0 in [0, 1]) | default rules | limit 2 | limit 100 | worst with 100 |
|---|---|---|---|---|
| 3 | 0 / 0 | 0 / 0 | 1 / 2 | 2.7e-7 |
| 10 | 1 / 1 (1.0e-7) | 0 / 0 | 4 / 4 | 9.0e-7 |
| 30 | 0 / 0 | 0 / 0 | 5 / 6 | 4.8e-7 |
| 100 | 0 / 0 | 0 / 0 | 5 / 7 | 4.5e-6 |

**The exemption (box of the kept column at least 1/2 wide), what it still lets through.** The same models with a wider
box, x0 forced to leave: x1 1 wide, x0 in [0, 1e4]: 8 to 9 of 246 beyond 1e-7 in absolute terms, the worst 9.0e-4
(default rules 1 to 2, the worst 1.0e-4); x0 in [0, 1e6]: 9 to 10 of 247, the worst 0.09 (default rules 0). None is
beyond 1e-7 of x0's own range. With the box 1/100 wide (the exemption that belonged to the limit 100) 2 to 5 of 250 were
beyond 1e-7 and 1 to 4 beyond 1e-7 of the range: that is why it is 1/2 now. The exemption is reached only where the
column that makes |q| smaller cannot leave; on the corpora never. It is there because a required test asks for it
(`theLimitDoesNotRefuseARowTheSubstitutionLeavesNoWorse`: `x0 + 1e9·x1 = 5e9`, x0 in [0, 1e9], has to be taken).
Measured without it (`S/logs/nowide-campaigns.log`, `nowide-suites.log`): that test and seven of mine red; 2,104
substitutions for 2,122 on the reviewer's 200 wild chains (176 right answers for 174), 1,734 for 1,748 on the planted
family with ratios to 1e6, 1,830 for 1,840 at 1e5, no difference below 1e4. So the owner can have the strict limit for
less than 1 % of the substitutions and that one test: `errorIsSmall(inBox:_:)`, its line for two finite ends.

Cost of the
stricter limit: none on 188 MIPLIB instances in both modes and on netlib (the limits 2, 10, 100 and none give the same
4129 / 3973 / 106 substitutions, columns, rows and entries), 1 to 2 of about 1,900 substitutions on the planted
families with ratios to 1e4 and more. Test: `aColumnThatLeftIsOutByAtMostTwiceTheTolerance` (Simplex target), which
runs the same models with the limit 100 as its control.

## What it costs, and the campaigns on the final code (`S/logs/final2.log`, `limit1.log`, `chainrules-judged.txt`)

- 188 MIPLIB 2017 instances (at most 10,000 entries): `.reduceMILP` 4129 substitutions on 48 of them, left 179,581
  columns, 111,853 rows, 637,304 entries, 84 s; as linear programs in mode `.full` 3973 on 47; netlib 106. The same
  numbers with the row's order and no limit at all: the repair costs no reduction there.
- **With the rule not in the set nothing changed by one bit** (`S/logs/bits-base.txt`, `bits-final.txt`, 242 lines, 0
  differ): the reduced problem, the statistics and the postsolve (primal, ray, duals with and without the objective,
  basis both ways) of the 188 MIPLIB instances, the 13 bundled netlib problems and 4,000 planted models, under
  `Rules.all` and `.v01` in mode `.full`, `Rules.all` in `.boundsOnly` and `Rules.milp` without the rule in
  `.reduceMILP`.
- Dual simplex iterations on the 34 relaxations (netlib, and MIPLIB to 4,000 entries) on which the rule fires, in mode
  `.full`: 11,168 without the rule, 9,711 with it before the repair, 9,732 after; every objective the same, the worst
  violation the same (2.9e-11).
- Processor time of the presolve (debug build, the 48 instances on which the rule fires, best of 3): without the rule
  6.07 s and 6.18 s (before, after), with it 6.69 s and 6.91 s: the rule itself costs 0.73 s for 0.62 s.
- The reviewer's families: the rule fires on as many models as before (181, 105, 68 of 240, 159 of 200 under
  `Rules.milp`; 345, 338, 174, 240, 200 alone). My planted families: 1,972 substitutions with either order at ratios
  to 10, 1,908 for 1,910 at 1e3, 1,840 for 1,800 at 1e5, 1,748 for 1,692 at 1e6.
- **Item 76 (e), the sound part, rerun: the reviewer's 800 small mixed models (400 dense, 400 family), `.reduce` against
  `.boundsOnly` and enumeration: 0 differ, the rule fires on 286, as in the review.**
- The reviewer's 200 wild chains (growth to 1e25), judged in exact rational arithmetic. The doubleton rule alone: the
  reduced problem has the exact optimum on 199, on the last it is 8e-6 off (a column of range 1e8 behind a ratio of
  5e7, whose doubles are 2e-5 apart). `.reduce` without the rule loses it on 13, with it on 6. What still ends without
  the right answer: 16 with the rule alone, all `.feasible(searchExhausted)` of the default search on an exact reduced
  problem (new finding 2); 5 wrong `.optimal` of `.reduce` (7 without the rule), all from the older rules (new
  finding 1).
- `edge` family (a row within 9e-8 of a bound, 200 models per ratio 1e2 to 1e9, dual and primal): 0 bounds missed by more
  than 1e-7 (worst 9.3e-8); before the limit up to 6 of 200 and 5.03.
- Planted linear programs, ratios to 1e3, 1e4, 1e5, 1e6 (400 each), with the rule / default rules: points not admitted
  1/0/2/4 and 1/2/7/9; a bound missed by more than 1e-7 0/0/0/1 (3.6e-7) and 0/0/1/0.

## Tests of the reviews that stay red although their defect is gone (twins in `DoubletonRepairTwinTests.swift`)

| original | what it pins | twin |
|---|---|---|
| `aSecondRowOfTheSamePairIsJudgedAsAnEmptyRow` | x0 leaves behind a ratio of 3 | `...WhicheverColumnLeft` |
| `tenThousandExactPairsComeBackOptimal` | x0 leaves behind ratios to 128 | `...InTheRowsOrder` |
| `whatTheThresholdLeavesAroundZero` | the same | `aReducedCostWithinTheToleranceComesBackNoLarger` |
| `theRoundingOfAZeroMovesNoDual` | the same, ratio 3 | `...InTheRowsOrder` |
| `theLimitComparesAWrittenCoefficientWithTheEntriesOfItsRow` | takes x0 in [0,2] behind 1e8+1: the defect | `aCoefficientAtTheLimitIsWrittenWhereTheColumnIsWide` |
| `aChainOfRatiosLeavesTheRemovedColumnsReducedCostsAtZero` | the chain is followed to its last column | `...WithinTheTolerance` |
| `activitiesStayCurrentThroughThePasses` (older) | reads the columns as given; compares two rule sets | `activitiesStayCurrentInTheWorkingMatrix`, `theActivityTestChangesNothingButTheEndOfARun` |

## Edits to test files that are not mine

1. `ReviewMPR04Step1Tests.swift`, `aChainOfRatios...AtZero`: `guard run.pre.reduced.m == 3 else { continue }` with a
   comment, since a run that keeps another chain column would trap the process; the test stays red.
2. `PresolveMILPTests+Doubleton.swift`, `plantedDoubletonsAreRemoved`: a `switch` got `case .refused(.precision)`.
3. The same file: three fingerprints re-read, the old value in a comment (6_939_562_983_181_824_492 ->
   13_004_120_078_540_106_801; 2_587_854_365_497_848_971 -> 15_627_304_013_500_684_856; 537_309_761_245_288_596 ->
   10_429_966_604_173_156_257). The counts beside them (15 on 12; 35) did not move, and the values are the same with
   and without the repair of 78 (b).
4. `PresolveActivityTests.swift`: the two twins of the older test, appended.

## New findings (bare failing tests, no repair)

1. High, behind `presolve: .reduce`: `aChainOfFreeColumnSingletonsKeepsTheOptimum` (Core): 175.06 for -2.47 WITHOUT the
   doubleton rule (M1, P2, P4, P6). On 13 of the reviewer's 200 chains these rules lose the exact optimum in the reduced
   problem, on 2 more in the postsolve (x0 back at 0.0116 for 0).
2. High, in the default search: `aModelOfThreeRowsIsSolvedToTheEnd` (B&B): three rows, one integer column; the default
   `BranchAndBound()` ends `.feasible(searchExhausted)` with 0.0 after 1 node, the relaxation's optimum -2.4714 is
   whole and admitted. 16 of 200 reduced chains end so.
3. High by the letter (rule behind an option), `aBoundHandedOnBehindASmallRatioDoesNotMakeAModelInfeasible` (Core): a
   bound handed to x_k behind a small |q| is 1/|q| times as strict; a model with a point within 1e-14 is called
   infeasible. 6 of 1,600 planted models. None of the 6 has an exact point; HiGHS with presolve says infeasible on 3
   of the 6 (and on a seventh that we solve). CORRECTION of an earlier note of mine: the first MPS files of these
   models had a wrong right-hand side on range rows; the verdicts here are from the corrected ones.

## The whole targets on the final code against the state before (logs `S/logs/<target>-{before,after}.log`)

| target | before | after | new red names | gone |
|---|---|---|---|---|
| `ZTronLPCoreTests` | 1306 tests, 90 names | 1473 tests, 123 names (210 issues) | my two findings; the five originals with twins; and 26 of the reviews' files that were red before the repair as well (below) | none |
| `ZTronLPSimplexTests` | 642, 52 names | 649, 53 names | one of the reviews' files, red before as well (`aLargeRightHandSideCostsNoIterationInTheRestart`) | none |
| B&B suites with `presolve: .reduce` | 146, 39 names | 146, 39 names | none | none |
| `ZTronLPBranchAndBoundTests` (whole) | 1305, 236 names | 1306, 236 names | my finding `aModelOfThreeRowsIsSolvedToTheEnd`; `theObservedEngineIsTheSearchOfSimplexItself` | `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`, `theSearchWithGomoryAndMIREnds` |

The reviews' files bring 51 red names (`red-before-names.txt`): 23 green now, 28 red: item 76 (d), 78 (c), the sentences,
low ones the brief leaves, and `aChainOfRatiosLeavesTheRemovedColumnsReducedCostsAtZero` (twin above).
The last three names pass alone, twice, on both states (`S/logs/three-*.log`): two run into a time limit under load, and
the third (a default search, no doubleton rule) is the load-dependent cut round that HANDOFF.md line 940 already names.
The lint (`Scripts/lint.sh` on the lane copy, `S/logs/lint-after.log`) names no file of mine. No public declaration is
new. Every Lean name cited in the comments of the four source files exists in a file.

## Sentences of the specification that the repair makes outdated (for the coordinator; I write nothing in R)

- §7.8, "Limits": "Applied only when column j has at most `doubletonMaxColumn` = 4 other entries and no new coefficient
  differs from the old ones of its row by more than 1e8 in ratio." Now: 4 other entries, or 100 (`doubletonLongestColumn`)
  where j leaves because the other column would let an error grow above 2; the 1e8 limit is asked of the row as it would
  be, without the entry of x_j, and only where it spans more than before; and nothing is substituted that the removed
  column would pay for with more than its tolerance (`.precision`: its value at the ends of the box, the growth, the
  digits of another row's bound).
- §7.8, the choice of x_j, and row MPR-03.3 ("of two: fewer other entries, then lower index"): add "unless an error of the
  column that stays would arrive in the removed ones multiplied by more than 2 (`doubletonOrderGrowth`); then the column
  that makes it smaller".
- Row MPR-03.4 ("rounded inward for an integer x_k"): the outermost whole number at which x_j misses its bound by no more
  than it may.
- §7.8, "Postsolve (duals and basis)": a reduced cost of x_k within the dual tolerance is not handed to x_j where |q| < 1.
- §13.17: items 76 (a) to (c) and 78 (b) close with this repair; 76 (d) and 78 (c) stay open.

## Applying the kit (compared at 15:25 with the checkout R, read only)

`S/kits/REP-78b` is the lane copy's state: 22 files. In R the three rule files and the two older test files are still what
`S/base` holds, and the other files are new. **`Sources/ZTronLPCore/Constants.swift` must be merged, not copied:** R has seven
newer lines (`defenseLogCapacity`) that the kit's copy would delete. The three-way merge has no conflict; the result is
`S/authors/scratch/merge/merged.swift`. My runs were on the lane copy, not on R with its newer changes.
The Lean file `S/lean/DoubletonErrors.lean` belongs into `verification/lean/`: the comments of the rule cite it there.
