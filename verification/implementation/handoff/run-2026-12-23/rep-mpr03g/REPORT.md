# Repair pass, group findings of MPR-03 (rep-mpr03g), 2026-12-24

Model: claude-opus-5-6. Working copy PKG, scratch S. State of the base: S/base (12:18 UTC).

## The three owed tests (`Tests/ZTronLPCoreTests/ReviewMPR03GroupOwedTests.swift`)
- mutant 5: `endsThatCrossWithinTheTwoTolerancesTogetherAreNoVerdict` (side 10; at a side of 1 the guard decides nothing: P1 calls the row first).
- mutant 7: `anEndThatADoubletonComputedIsNoProofThatThereIsNoPoint`.
- mutant 9: `aColumnTooCoarseForTheOneItStandsForDoesNotStandForIt`.

## Finding 1 (critical behind the option): the side a substitution leaves
Cause: seed 895. p = 749999999.979/0.3 and the products round; the accounted rounding of the two sides is 6.9e-7,
in opposite senses, and `assemble()` wrote 14.780000686645508 and −12.219999313354492 as exact sides.
Both ways built behind a switch and measured on 40,800 models of the family (seeds 0..<40800):
| variant | substitutions | answers moved > 1e-6 | planted points missed > 1e-9 |
|---|---|---|---|
| base | 29,077 | | 444 |
| o1: side outward by the accounted rounding | 29,077 | 1 (895 → 6.0) | 368 |
| o2: o1 and what the stored numbers leave open | 29,077 | 4 (895; 7063 → −10.05; 1219 by 3.6e-5; 20887 optimal → feasible) | 250 |
| r: refuse the step | 28,939 (−138) | 1 (895 → 6.0) | 496 |
Built: o1 (`handedOnSide(row:side:)`, read by `assemble()`), mode `.reduceMILP` only.

## Finding 3 (high): a column is put where the numbers say
Cause: an end that a rule computes is written moved outward (4 units in the last place of x1's computed end times
7000/0.0005 = 1.2434e-8 on seed 29346; the activity rounded outward, 1 ulp of 30 over 0.003 = 1.18e-12, on 48438), and the
rule that later fixes the column puts it on that number: distance times cost (30,000 and 7e11). Seed 109158: a row left with x6
behind −0.0001435 asked for 0.2999999999979976 against x6 >= 0.3 and got it, times 7e11.
Built (mode `.reduceMILP` only):
- `PlainEnd`, `notePlainEnd(_:column:isLower:)`, `placed(column:atUpper:)` (PresolveWorkspace.swift): the end as computed beside the
  bound that was written; noted by M1 (`nearEnd`), the singleton rows and the doubleton step; read where a column is put on a
  bound: empty, dominated and duplicate columns, forcing rows (`onPlainEnds`, only where the row holds there to `coarseEnd`).
  The rows of the column know the distance (`substitute(..., valueRounding:)`), and verdicts read the written bound as before.
- `roundingReaches(_:row:coefficient:above:)`: a singleton row that asks for a value beyond an end of its column by no more
  than its own rounding explains fixes the column on that end.

## Finding 4 (high): decimals behind large sides, in M1 and in the doubleton's ends
- `wholeEnd` (M1, integer columns) reads `numeratorDoubt` where columns leave too; a side that substitutions moved asks for
  `cancellationRounding`. (35575, 38647, 78079, 89011, 96799.)
- `storedRounding` (doubleton, continuous end): 4 ulp of the terms whose number was rounded when it was stored (b, the bound of
  x_j), at most half of what x_j may miss (`allowedMiss`), only for a column that stands for no other. (3523.) The two tests that
  want the plain quotient behind 1e9 and 1.2e8 stay green: b and the bound are exact there.
- Not built: the same room for continuous ends of M1 (switch `c`): 14 answers of 40,800 moved, all away (−9.40925 for −9.4 at a
  cost of 1e12; −21282 for 0.275).

## Finding 2 (high): a chain keeps the whole value
`doubletonBounds`: an end that is better than x_k's own by no more than it is known to is no better. 64504 green; on 40,800 models
no answer moved for it, 21 substitutions more in mode `.full` when it ran there (so it is gated to `.reduceMILP`).

## Not built: item 89 (c), asking again on "infeasible"
On 40,800 models `presolve: .reduce` answers "infeasible" 4,851 times (nearly all right: contradictory kinds); each
would be searched again: 4,851 more searches (11.9 % of the models). The second answer would differ on 3 of them
(26973, 29350, 36741: kinds 9 and 10, bounds that contradict each other within the tolerance).

## Findings of this pass (bare failing tests, suite `ReviewMPR03GroupRepairFindingTests`)
- low, behind the option, not new: `aSideThatIsLeftIsKnownToWhatTheModelsNumbersLeaveOpen` (seed 7063: "feasible" −9.70 with the
  bound −10.05, optimum −10.05; the same on S/base).
- low, behind the option, brought by this repair: `aChainOfTrillionsComesBackWithAPointTheCheckerAccepts` (15268, 22600, 110704:
  chains with values of 5.8e12 to 1e13; the value stands to 3e-15 of it, the point misses by 3.8, 7.6 and 7.6 of the checker's rule,
  0.06, 0.48 and 0.0009 before; the default search's by 3.8, 61 and 0.48). The other way round on 87136 (3.8 before, 0.0007 now).
  Graded low because the miss (1.4e-5 to 2.1e-5) is below the rounding floor of those rows (4.9e-4) and the search warns of it; who counts
  a point the checker refuses as a wrong answer grades it high. It is in none of the variants of build b2 (`logs/fam-m1-*.log`: o1, n, s, k, e, w,
  c, h) and in build b3 (`logs/fam-m3-none.log`): it came with what b3 added; the part was not isolated.
- by-catch in the default search, not new, not looked into: `theDefaultSearchHasNoValueThatNoPointHas` (34218: 29398.06 for
  29504.64; 61998: −223.06 for −9.9, `Automatic()` too). Costs of 3e14 and 3e12, a miss far inside the tolerances: the class the
  review graded high for finding 3 and left ungraded in the default (87534). Not graded here either: by the letter of the rules' scale a wrong
  value returned as "optimal" in the default is critical.

## The whole family, 122,400 models (`MPR03_PER=5100`, before `logs/family-basefull.log`, after `logs/fam-final-none.log`, the kit's build)
(The earlier run `logs/fam-full-none.log`, one build before, is the same line by line.)
Substitutions 86,449 -> 86,506 (models 44,648 -> 44,696), mode `.full` 140,263 before and after. "Infeasible" 14,671 -> 14,669.
Default search, default LP presolve, no presolve, `Automatic()`: not a bit moved on any seed.
Status: infeasible -> optimal 895, 35575; feasible -> optimal 42619, 44263, 78079, 96799; optimal -> feasible 110911 (asked
with a gap of 1e-9; value nearer the optimum than before).
Moved by more than 1e-6: 32 (the table below). By 1e-9 to 1e-6: 111, judged by an exact simplex over fractions on the typed
numbers: 72 nearer, 33 farther (by 1.0e-6 of the value at most, seed 1219; 11438 has a typed optimum both answers miss), 5 typed
infeasible, 1 not finished (`authors/scratch/small.py`).
110911 with every default (gap 1e-4) is "optimal" 5.3277838 (`logs/diag-d7-none.log`).
On 22600, 110704 and 15268 the search says so itself ("defense: a point was taken that only one of the two rules for points
passes"): rows with terms of 4e12, whose rounding floor is 4.9e-4, missed by 1.4e-5 to 2.1e-5.

| seed | before | after | exact optimum of the typed numbers | HiGHS with / without presolve |
|---|---|---|---|---|
| 895 | infeasible nan | optimal 5.999999999009796 | optimal 6.0 | Optimal 6.0 / Optimal 6.0 |
| 8887 | optimal -2.375 | optimal -2.8749999999999982 | optimal -2.375 | Optimal -2.375 / Optimal -2.875 |
| 29346 | optimal -0.9753730349362744 | optimal -0.975 | optimal -0.975 | Optimal -0.975 / Optimal -0.975 |
| 29886 | optimal 5.876637553104975 | optimal 6.1875 | optimal 6.117500000000004 | Optimal 6.1875 / Optimal 5.876637553105 |
| 30126 | optimal -20.50198951966013 | optimal -20.5 | optimal -20.5 | Optimal -20.5 / Optimal -20.5 |
| 34218 | optimal 29398.06025630244 | optimal 29504.641666666455 | optimal 29504.641666666666 | Optimal 29504.64166666667 / Optimal 29504.64166666667 |
| 35575 | infeasible nan | optimal -3750000001.0 | optimal -3750000001.0 | Infeasible nan / Optimal -3750000001.0 |
| 37050 | optimal -809.7146742020207 | optimal 2.3341666666666665 | optimal 2.3341666666666665 | Optimal 2.3341666666669 / Optimal 2.3341666666667 |
| 38647 | optimal -13.671907100076675 | optimal -16.999999999999996 | optimal -17.0 | Optimal -13.6719071512961 / Optimal -15.390625 |
| 42619 | feasible -2.12 | optimal -2.1200000000000006 | optimal -2.12 | Infeasible nan / Infeasible nan |
| 44263 | feasible -8.5 | optimal -8.5 | optimal -8.5 | Optimal -8.5 / Optimal -8.5 |
| 46506 | optimal 0.6874167332731531 | optimal 0.6875 | optimal 0.6875 | Optimal 0.6874687749774 / Optimal 0.6874687749774 |
| 48438 | optimal 1008.6615096654222 | optimal 1009.4904761904762 | optimal 1009.4904761904762 | Optimal 1009.490476190476 / Optimal 1009.490476190476 |
| 55866 | optimal 8.22467618495115 | optimal 8.225 | optimal 8.225 | Optimal 8.225 / Optimal 8.225 |
| 56394 | optimal -1.077715611723761 | optimal -1.0 | optimal -1.0 | Optimal -0.9805710970691 / Optimal -0.9805710970691 |
| 57102 | optimal 25009.938179495788 | optimal 25001.411666666667 | optimal 25001.411666666667 | Optimal 25001.41166666667 / Optimal 25001.41166666667 |
| 61998 | optimal -223.06282072803006 | optimal -9.9 | optimal -9.9 | Optimal -9.9 / Optimal -436.2256414560601 |
| 64504 | optimal 3.356691919181918 | optimal 0.4191919191919192 | infeasible None | Optimal 0.4191919191919 / Optimal 0.4191919191919 |
| 75642 | optimal 0.5274475588673988 | optimal 0.6107142857142855 | optimal 0.6107142857142858 | Optimal 0.6107142857143 / Optimal 0.5274475588674 |
| 78079 | feasible -0.291677369011773 | optimal -0.29166666666666663 | optimal -0.2916666666666667 | Infeasible nan / Infeasible nan |
| 89011 | optimal 1165479.99985 | optimal 1165477.5 | optimal 1165477.5 | Optimal 1165477.5 / Optimal 1165477.5 |
| 89886 | optimal 3.789924620463553 | optimal 3.7982142857140886 | optimal 3.7982142857142858 | Optimal 3.7982142857143 / Optimal 3.7982142857143 |
| 93124 | optimal 8.50504248575 | optimal 7.505044485300002 | optimal 8.50504248575 | Optimal 7.5050444853 / Optimal 8.50504248575 |
| 93690 | optimal -15.125033306690739 | optimal -15.125 | optimal -15.12509 | Optimal -15.125 / Optimal -14.75 |
| 94926 | optimal -8.800236847578622 | optimal -8.8 | optimal -8.8 | Optimal -8.8 / Optimal -8.8 |
| 96799 | feasible 14.624980109078543 | optimal 14.625 | optimal 14.625 | Infeasible nan / Infeasible nan |
| 106806 | optimal 7000.801572050981 | optimal 7001.000524016994 | optimal 7001.1 | Optimal 7000.996379184368 / Optimal 7001.1 |
| 107442 | optimal 34991462.50904591 | optimal 34999989.02187503 | optimal 34999989.021875 | Optimal 34999989.02187503 / Optimal 34999989.02187503 |
| 109158 | optimal 7.857940673828125 | optimal 6.45623779296875 | optimal 6.45625 | Optimal 10.8722064893675 / Optimal 11.4221221579249 |
| 110911 | optimal 5.327783792385172 | feasible 5.327783813520094 | optimal 5.3277838427947595 | Optimal 5.3277837831381 / Optimal 5.3277838464387 |
| 112842 | optimal 0.24428348734866034 | optimal 0.24431818181817988 | optimal 0.24431818181818182 | Optimal 0.2443095082008 / Optimal 0.2443095082008 |
| 121266 | optimal -17503.552041707902 | optimal -17503.49999999918 | optimal -17503.499999996 | Optimal -17503.49999999696 / Optimal -17503.49999999696 |

## Pins re-read (six fingerprints; the old value stands in a comment at each)
`theRestOfAResultIsWhatItWasBeforeTheGroup`, `aRunWithoutProbingIsWhatItWasBeforeTheGroup`, `aLinearProgramIsNotAskedForWholeValues`,
`theFingerprintOfTheLinearProgramsWithTheDoubletonRule`, `theFingerprintOfProbingsFamiliesWithTheDoubletonRule`,
`theFingerprintOfTheCliqueTablesFamiliesWithTheDoubletonRule`. All 6,710 presolve runs behind them compared, base against kit
(`logs/label-proof.log`, `logs/label-final.log`, `authors/scratch/labels.py`): 153 differ, all of mode `.reduceMILP`, on 81 models; no
outcome, no kept row or column, no count of firings differs; the largest relative change of a number is 1.5e-14. Every run of the modes
`.full` and `.boundsOnly` is the same bit for bit.

## PROOF
1. Red before (S/base): `logs/group-base.log`, `logs/sides-base.log`. Green after, unedited: `logs/mine-final.log`, `logs/group-final.log`,
   `logs/sides-final.log`.
2. The fix taken out (S/base's eight source files, the kit's tests): `logs/mine-proof.log`, 18 red (names `logs/mine-proof-names.txt`): the
   six finding tests; mine: `aColumnKeepsItsOwnEndWhereTheRowMissesItByRounding`, `aPointOfExactNumbersIsInWhatTheEngineGets` (115
   models), `aCostIsPaidAtTheEndThatTheModelGives` (119 of 200), `theEndOfDecimalNumbersHoldsTheirValue` (268), `theSearchFindsWhatItFindsWithoutRemoving`
   (2); the six pins; the open finding 7063. Green there by design: `theOptimumOfThreeBillionStays` (the brief: must stay), the three owed
   tests (their mutants: `logs/find-f3-m5.log`, `-m7`, `-m9`). `ReviewMPR03GroupRepairPartsTests` names declarations of the repair and does
   not compile without it: parts taken out one at a time instead (`logs/run-f4.txt`). Two of my three bare finding tests were written
   after that run and were never run on S/base's sources: what they say of "before" is read from the family's log on S/base
   (`logs/family-basefull.log`: `soff` of 34218 and 61998 is the same number before and after; the misses of 15268, 22600, 110704).
3. Name lists, before (S/base) and after (kit's build), in `logs/<list>-base*-names.txt`, `logs/<list>-proof-names.txt`, `logs/<list>-final-names.txt`:
   - `family` 0 red and 0 red.
   - `group` 38 -> 36: gone the five finding tests it holds; new my three open findings.
   - `sides` 3 -> 1: gone `theOptimumIsKeptWhereColumnsLeave`, `theEndADoubletonHandsOnHoldsTheValueOfLargeNumbers`; left the other pass's
     `theDefaultSearchHasTheValueOfSeed20206`.
   - `milp` 21 -> 21, the same names (after the six pins were re-read).
   - `reduce`, the other suites that run mode `.reduceMILP` or `presolve: .reduce` (34 files): 133 -> 135. With the lists above every test of the 64 files that name
     the reduced mode has run on the kit's build, but for 29 of the 30 tests in `CorpusTests.swift` (28 of them run other modes; one needs the slow flag).
     New: `aReducedRootWithinTheLastPlacesIsAskedOfTheModelAsGiven` (below); `theNodesGrowWithThePointsThatARowRefuses` and
     `theSearchForAPointFindsThePointOfParityModels`, both the default search against a clock under load, green alone in 1.1 s and 0.03 s
     (`logs/nodes-alone.log`, `logs/parity-alone.log`). Gone: `searchesWithAnUnresolvedLeafAgree`, runs with two threads, red again alone.

   - Corpus: `miplib3OptimaHoldOnTheReducedProblem` green on the kit's build (`logs/corpus-final.log`): p0033, p0201, misc03, stein27, flugpl and
     egout reach the published optimum with `presolve: .reduce` and both node engines. (Its rules are the default ones: the doubleton is not among
     them.) Not run on S/base.

## A test that was green and is red, and is right to be
`SearchRepair5Tests/aReducedRootWithinTheLastPlacesIsAskedOfTheModelAsGiven` (both methods, lines 305 to 308; its status `.optimal`
holds). It drives the second line of defence (the reduced root says "infeasible", its ray proves nothing beyond the last places, the
search runs once more on the model as given) with a model whose row 0 has terms of 7.8e7. The presolve now hands that row's side on moved
outward by its accounted rounding, 7.0e-9; with it the reduced problem has a point, and its root is the answer at once: no second run, no
warning. Exact simplex over fractions (`authors/scratch/lpwide66b.py`): with the sides as they were the reduced problem is infeasible,
with the sides as handed on its optimum is −170347.3193954, and HiGHS says the same of both. The value the run returns is not
printed by any test: not read. The test is not edited. Its twin, on the numbers of
`PresolveGrowthRepairFindingSearchTests.modelWithACancelledSide` (rounding 3.8e-9; the reduced problem stays infeasible with it, exact simplex and
HiGHS; that suite's answer is the same to the last digit before and after), is written and type-checked but **not built and not run**
(the builds were used up): `authors/not-built/ReducedRootAskedAgainTests.swift`, for `Tests/ZTronLPBranchAndBoundTests/`.

## The two answers that left the exact optimum, and why they are right
- 8887: −2.375 -> −2.875, the default search's answer. The point (0, 2, 5, 1, 4.75, 7770000000) holds every row in doubles (miss 0.0). In
  fractions it misses x5 <= 7770000000 by 2e-17, because the entry is −0.15000000000000002: that alone makes −2.375 the exact optimum.
  Before, the rule cut the whole value x1 = 2 off.
- 93124: 8.50504 -> 7.50504, the default search's answer, at a point that misses by 4.9e-9 of the checker's rule. The class of finding 2 (a chain
  loses a whole value that the checker accepts); the review lists it there. HiGHS: 7.50504 with its presolve, 8.50504 without.

## Decisions taken alone
Outward by the accounted rounding (not by what the stored numbers leave open as well, not refused); the doubleton's end moved by at most half of
what the removed column may miss; no room for the continuous ends of M1; everything only in mode `.reduceMILP` (mode `.full` with the rule
named is as it was, also where it is wrong: seed 31000 answers 8.2612 for 7.4369 before and after); forcing rows, dominated and duplicate
columns take the end as computed too; six pins re-read.

## Not checked
No release build. No whole test target, only the lists above. The twin in `authors/not-built/` was never built. The value of the reduced
root in `aReducedRootWithinTheLastPlacesIsAskedOfTheModelAsGiven` was not read. Of the five white-box tests only `aForcingRowPutsItsColumnsOnTheEndsItHoldsAt`
was seen red (its part switched off); `theRowsOfAColumnKnowHowFarItsBoundWas` came after the build with the switches: without
`valueRounding` the numbers it asks for would be 0, by arithmetic and not by a run. Two comment lines of
`ReviewMPR03GroupRepairTests.swift` were corrected after the last build (type-checked).
