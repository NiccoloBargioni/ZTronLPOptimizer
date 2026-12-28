# Repair pass rep-reduce21 (model claude-opus-5-6), 2026-12-28

**Two kits, because the repair brings two losses of its own (section 11).** `kits/REP-final` (6 sources in
`Sources/ZTronLPCore/Model/`, 3 test files) is what build 6 proved. `kits/REP-next` is the same with three more changed places
(`PresolveRules+Doubleton.swift`) and the failing tests of the two losses: it repairs one of them by the numbers of the reduced
problem, was never built as a package and never run through a search. The last state without the two losses is the untouched
source. The cause is the one that the brief calls likely. No
file outside `Sources/ZTronLPCore/Model/` was needed.

First, as the brief asks:

- **Two answers behind `.reduce` that were right are not right with the kit**, found after the last build on 122,400 seeds that no
  one had run before (122,400 to 244,799): seed 216511, "optimal" -3.8815231323 for -3.8758010864, and seed 231139, "feasible"
  299999995.339 for "optimal" 299999994.875 (section 11).
- One answer behind `.reduce` moves by more than the allowance: seed 68983, by 1.24e-6 for 1.14e-6 (section 6).
- The family of 122,400 models took 5.5 % and 5.9 % longer by the clock: 142.1 s before (once, until 10:52), 149.9 s and 150.4 s with the clean
  kit (12:15, 12:19). Build 5, the same code with a string compared at every switch on top, took 146.8 s, builds 3 and 4 142.9 s and
  143.0 s: the clock moves by more than the repair, and no before-run of the same hour was possible (no build left). The presolve of the
  review's large model alone, with and without the fix one after the other: +2.6 % (section 6).

Builds: 1 (10:53, diagnosis), 2 (11:04, candidates), 3 (11:27, first form of the repair), 4 (11:47, with the rows of placed columns),
5 (11:53, final form); 3 to 5 with every change of `authors/mutants` behind a switch (`ZZSwitch`, environment `ZZ_MUTANT`, in no kit) at
its place in the real source files. Build 6 (12:10), the proof run's, is the clean kit.

## 1. Cause (measured in the package: `logs/zz-named-1.log`, `logs/zz-siblings-1.log`)

The cause that the brief calls likely is the cause. In mode `.reduceMILP` rule M1 moves the end of a continuous column out by what
the RUN rounded, not by what the numbers of the row leave open in it (`known`, which it computed and only noted). The run and the
engine then work with an end inside the one that the model has. (The brief has 72 of the 200 siblings of 94423 with the point outside
the box, from the replica; in the package it is 36.)

| model | row, entry, column | as computed | the model's | inside by | known to (4 units) | half units |
|---|---|---|---|---|---|---|
| 94423 | row 2, 0.3, x3, upper | 0.3749974568684896 | 0.375 | 2.54e-6 | 5.09e-5 | 6.36e-6 |
| 78427 | row 4, 0.003, x3, upper | 2.249995867411296 | 2.25 | 4.13e-6 | 1.59e-4 | 1.99e-5 |
| 36 of the 200 siblings of 94423 | row 2, 0.3, x3, upper | | | up to 2.54e-6 | 5.1e-5 | |
| siblings of 5911 | row 2, -7, x3, upper | 2.82142858845847 | 2.8214285714285716 | not inside | 1.4e-7 to 5.4e-7 | |

- 94423, primal nodes: at the box above row 2 is missed by 5.65e-5, more than its 4-unit floor (1.5e-5) and the 1e-7 of the engine:
  the primal engine's "infeasible" is right for the box that it gets. No second finding. The dual nodes were right only after a
  second run with the sides moved out.
- 78427: P6 then takes x6 and row 4 away on the strength of that end, so nothing in the reduced problem says 2.25 any more.
- the 83 of the siblings of 5911 ("feasible" without a proof): the same cause. The working end holds the typed point but lies inside
  what the row's side as moved out allows; the vertex has x1 = -1.99999998 and the bound is better than the point.

## 2. Before (untouched build)

`logs/named-before.log`, `logs/filter-before.log` (38 red names, `logs/filter-names-before.txt`), `logs/fam-before.log` (122,400
models of the family of `ReviewMPR03GroupTests`, 142 s, load 10.00).

## 3. Candidates tried in the diagnosis file before a source was changed (`logs/zz-family-1..3.log`)

- both ends out by four units: the findings are right, but 57091, 81379, 68983, 114211 move beyond the allowance;
- both ends out by half units: 69688 "optimal" -> "infeasible", 58531 "optimal" -> "feasible";
- every end moved (no limit): six models come back "optimal" that the default search calls infeasible.
- chosen: the run gets the end out by four units, the engine the nearer one, out by half units, both only where the end is known to
  more than 1e-9 in a row.

## 4. Build 3: the family of 122,400 before and after (`logs/cmp-b3.txt`, `scratch/cmpfam.py`)

Default search: 122,400 dual, 40,800 primal, and the runs with M1 on, by default and off: every number the same.
Behind `.reduce`: 78427 "infeasible" -> 233099979.125; 45679 -625010.25 -> -625013 (typed optimum -625013); 7509 and 23577
"feasible" -> "optimal"; and ONE LOST: 5347, "optimal" 299999997.333 -> "feasible" 299999997.867.
Cause of that: rule P4 puts x4 on its end as computed and tells the rows that read it how far the working bound is away. That bound is
now out by four units, so a row got 3.6e-6 too much, and the check of the answer refused the optimum of the reduced problem.
Repaired: P4, the duplicate columns and P3 tell the rows what the run rounded in the end, as before the repair (`placedRounding`,
`PlainEnd.rounded`), and P3 puts the columns of a forcing row where the row holds (`onPlainEnds`), which at the working bound would
now be four units out. Telling the rows what the end is open by was tried in build 4 and does not do: 4.5e-7 for the row of 5347,
and a search takes no point that misses a row by more than 1e-7: still "feasible".

## 5. The repair as it stands (`Sources/ZTronLPCore/Model/`, six files, mode `.reduceMILP` alone)

- `PresolveRules+MILP.swift`, `tighten`: an end of a continuous column that its numbers leave open by more than `coarseEnd` (1e-9)
  over the largest entry of the column is written moved out by all of that (four units of the terms, what the ends it was read from
  are known to). Every other end: bit for bit as before. An end still beyond the column's other bound stays as computed and is
  judged as such; one that is not worth writing any more (`improves`) is not written; two ends that meet are one value only where
  what they are open by is within 1e-7 in every row of the column, or within four last places of the value.
- `PresolveRules+EndDoubt.swift`: what an end is open by when each number is the double nearest to the one typed: half a unit for
  each rounded number (`halfUnits`), what a moved side leaves open, what the run's own sums rounded away, what the ends it was read
  from are open by; rounded upward.
- `PresolveWorkspace.swift`: `PlainEnd.open` and `.rounded`; the engine gets such an end moved out by `open`, never outside the
  run's (`handedOnEnd`); an inner end stays noted behind the tighter bound of a row left with one column; `placedRounding`.
- `PresolveRules+DominatedColumns.swift`, `+DuplicateColumns.swift`, `+ForcingRows.swift`: what the rows of a placed column are told,
  and where a forcing row puts its columns (section 4).

Mathematics: `lean/OpenEnds.lean`, 13 theorems, compiled 11:52 UTC with Lean 4.36.0, and again 12:22 with the same
output, exit 0, no warning, axioms propext,
Classical.choice, Quot.sound (`lean/OpenEnds.out`). It closes the third alternative of H3 in `verification/lean/KnownEnds.lean` ("the
end is the one the run worked with").

## 6. Final form against before (build 5)

`logs/cmp-b5.txt`, `logs/moved-exact-b5.txt`; 122,400 models, `MPR03_PER=5100`.

| search | answers | the same number for number | other |
|---|---|---|---|
| default, dual nodes | 122,400 | 122,400 | none |
| default, primal nodes | 40,800 | 40,800 | none |
| LP relaxation, presolved with the search's rules, by default, not at all | 3 x 122,400 | all | none |
| Automatic | 20,400 | 20,400 | none |
| `.reduce`, dual | 122,400 | 121,602 | 731 moved < 1e-9, 60 by 1e-9..1e-6, 2 by more, 2 "feasible" moved < 1e-9, 2 "feasible" -> "optimal", 1 "infeasible" -> "optimal" |
| `.reduce`, primal | 40,800 | 40,570 | 205 moved < 1e-9, 23 by 1e-9..1e-6, 1 "feasible" -> "optimal", 1 "infeasible" -> "optimal" |

No "optimal" is lost. 78427: 233099979.125, the typed optimum and the default search's answer. 7509 and 23577: the default search's
answers (these two models have no exact point, typed or stored; the point misses a row by 1.4e-9). 45679: -625010.25 -> -625013, the
typed optimum and the default's. **68983 moves by more than 1e-6 (1.09e-6 of 1.14)**: -1.1428563278 -> -1.1428575705 for
-1.1428571429, off by 7.1e-7 before and 3.7e-7 after. The 65 models whose answer moved by more than 1e-9 were solved exactly over
fractions: 26 answers nearer to the typed optimum, 46 further, all within 1e-6 of it but 11438 (-1.9375 for -1.1875 in the default
search too, before and after: a point within the tolerance).
By the review's own comparison (`scratch/bad.py`): `.reduce` and the default search differ on 152 models before and 149 after (gone:
7509, 23577, 45679, 78427; new: 68983, by 1.24e-6 for an allowance of 1.14e-6); through primal nodes 59 and 57 (gone: 7509, 78427;
none new); an "optimal" of `.reduce` with a point that the checker refuses 11 and 5 (gone: 15268, 16528, 90148, 110704, 112744,
122116; none new). The family's test: 27 issues before, 22 now, none new.

Still "infeasible" behind `.reduce` where the default search has an answer (`scratch/lost.py`): 12 models through dual nodes (29350, 75057
"optimal" by default; 26973, 41997, 54273, 63357, 64917, 73905, 92193, 96753, 108897, 115497 "feasible") and 3 of them through primal
nodes, the same as before but for 78427. Solved exactly, none of the twelve has a point, neither as typed nor as stored; the default
search's points miss a row by 0.3 % to 15 % of the limit. The brief's sentence ("a point within the checker's limit") covers them
in its letter; this repair does not touch them, and they are not siblings of the three findings.

68983 is "a finding against the repair" by the letter of the brief: past the allowance by 9 %. The numbers as stored have the old answer
(-1.1428563278), the ones as typed -8/7. Half a unit of the side 30000000.00675 behind the entry 0.003 and the cost -2 is 1.2e-6 of the
objective: no end that is sure to hold the typed point can be nearer. Left in the kit, because it is the repair itself; the test
`theEngineGetsTheNearerOfTheTwoEnds` holds it to 1e-6 of -8/7.

Time: the family 142.1 s before (load at the end 10.00 7.60 7.13), 142.9 s with build 3 (7.90 5.14 3.75), 143.0 s with build 4 (7.37
4.83 3.67), 146.8 s with build 5 (8.73 6.39 4.62), 149.9 s (8.69 6.85 5.46) and 150.4 s (9.64 8.00 6.25; 1,090 s of processor time)
with the clean kit. The presolve of the review's model of
115,000 entries alone (`logs/cost-5-*.log`, debug, best of two, load 2.7): with the search's rules 26.55 s without the fix, 27.25 s with
it (+2.6 %); without the doubleton rule 38.47 s and 41.87 s (+8.8 %; no preset runs that). One run each.

Sizes (`logs/zz-size-5-*.log`): columns 266,653 -> 266,664, rows 189,638 -> 189,642; nodes on the 8,696 models with an open end 7,057 ->
7,056 (dual), 7,058 -> 7,057 (primal). Corpus (10 models of `.corpora/miplib3`): every size and count the same.

## 7. Tests of the kit

- `Tests/ZTronLPCoreTests/OpenEndsPartsTests.swift`, 11 tests, one for each part of the change;
  `Tests/ZTronLPOptimizerTests/OpenEndsTests.swift`, 9 tests on answers and reduced problems (siblings of 94423, 5911, 78427, 58531 and
  of a forcing row; seeds 5347, 69688, 68983, 114211, 57091, 81379, 80326) and one bare failing test (section 8).
- Re-read, not made by this pass: `Tests/ZTronLPCoreTests/ReducedEndsPartsTests.swift`, last line of
  `whatTheNumbersOfARowLeaveOpenIsKept`: the engine's end of 94423 was pinned at 0.3749974568684896, inside the 0.375 of the numbers as
  typed; now it is asked to be in 0.375 ..< 0.37501 and inside the run's. The old value is kept in a comment.
- The findings' own tests (`ReducedEndsTests.swift`) are not changed.

Guards: 27 one- or two-line changes and `fix-out` in `authors/mutants/`, names in `authors/mutants/prove-names.zsh`. All were seen red in
build 5, by a switch at their place in the real source files (`logs/mutants-5/<name>.log`), not by a build each. Every folder was
type-checked (`logs/typecheck.out`, `-2`, `-3`; `fix-out` with the kit's two core test files as well). `fix-out` has the six files as they were, with two stored numbers and
two parameters declared in `PresolveWorkspace.swift` that the kit's core tests read and no rule does: the plain base file does not
compile with them.

Two of the solve tests stay green under every one of the changes: `aLongChainBehindLargeSidesKeepsItsOptimum` (69688) and
`aColumnThatARowPinsKeepsItsOneValue` (58531 and 100 siblings). They hold answers that were right before and that a rejected candidate
(section 3) lost; they guard no single line. The line on one value is held by the core test
`twoEndsThatMeetAreOneValueOnlyWhereNoRowTellsThemApart`. Green with the fix taken out, because they hold what must not get worse, and
red under another change: `anEndThatIsKnownWellStaysWhereItWas` (every-end), `whatAnEndIsOpenByIsRoundedUpward` (upward),
`aColumnPutOnItsEndGivesTheRowsWhatTheRunRounded` (placed-distance, placed-open, dominated-distance),
`theEngineGetsTheNearerOfTheTwoEnds` (engine-known), `anInnerEndIsNotLostToTheNextRow` (carry), `aModelWithoutAPointIsStillCalledSo`
(beyond).

## 8. By-catch, not repaired

`theDefaultSearchFindsTheOnePointThroughPrimalNodes` (bare failing test, `logs/b5-ends.log`): the DEFAULT search with primal nodes
calls two of 200 models with one point infeasible (seeds 56 and 134 of `OpenEnds.behindAForcingRow`), through dual nodes all are
right. Row `0.3 x + 3 y <= S`: the stored S is 9.5e-8 below the typed one (ulp of S: 4.8e-7), the typed point misses the stored
row by 9.46e-8 and 9.48e-8, less than the tolerance. Not about the presolve and not touched by this pass. Grade: high (a wrong
"infeasible"), only where the primal nodes are asked for.

## 9. Known limits, not repaired

- A row that is tight at the numbers as typed and reads a column that P4, the duplicate columns or P3 has put on its end can miss
  that point by the entry times what the end is open by, as before the repair. No model of the families is lost by it.
- Two coarse ends in one forcing row: a column can be further in than its own end by what the other is out (theorem O10 states it).
- The working ends of the singleton rows and of the doubleton equations keep their old measure. No sibling is lost by them.
- HiGHS was not used; the exact optima are from a simplex over fractions (`scratch/exact.py`).

## 10. PROOF

1. The findings' tests, not edited: red before in `logs/red-before.log` (`logs/filter-before.log`), green on the kit in
   `logs/green-after.log`: `thePrimalNodesFindThePointBehindLargeSidesToo()`, `theReducedSearchFindsThePointOfSeed78427()`,
   `behindLargeSidesNoAnswerIsLost()`.
2. The fix taken out: `logs/mutants-5/fix-out.log`, 16 names red (`authors/mutants/prove-names.zsh`), through a switch in build 5 and not
   by a build of the base files: no build was left for it. The switch gives the untouched build's totals over the family (columns
   266,653, rows 189,638). `authors/mutants/fix-out` is there for the session's script.
3. Nothing else moved: the filter of the brief before and after (`logs/filter-names-before.txt`, `logs/filter-names-after.txt`): red now
   and not before only `theDefaultSearchFindsTheOnePointThroughPrimalNodes()`, which is new; red before and not now the three findings.
   741 more tests in 105 suites of the targets that use these rules (`logs/wider-after.log`): no red name that is not in
   the session's whole lists of before. The family with the clean kit (`logs/fam-after.log`) is build 5's number for number.
4. **High findings of its own: seeds 216511 and 231139 (section 11), found after the last build and not repaired in `REP-final`.** 5347, lost by builds 3 and 4, is right and has its test.
5. The family's counts are pinned: `noModelBehindLargeSidesLosesItsPoint` (1,200 searches), `theReducedProblemHasThePointAsTyped` (3,000
   presolves), `aForcingRowBehindALargeSideKeepsThePoint` (400), `behindLargeSidesNoAnswerIsLost` (400).

## 11. After the last build: 122,400 fresh seeds, and two losses that the kit brings

The family was run once more with the clean kit on the seeds 122,400 to 244,799 (`logs/fam-fresh-after.log`, 162.3 s, load 8.96 8.35
6.74). The untouched sources were NOT run on them through the search: all six builds were used. What was done instead: a runner of the
presolve alone (`scratch/runner-main.swift`, `scratch/probe.sh`: the sources of `ZTronLPCore` and one main file, compiled with `swiftc`
inside the lock at 12:28; three times: untouched, kit, `REP-next`) wrote the reduced problem of every model of both samples.

- Fresh sample: the kit changes the reduced problem of 3,021 of 122,400 models (first sample: 3,005). A model whose reduced problem
  is the same bit for bit has the answer that it had.
- Of the 3,021, against the default search, dual nodes: 2,973 "optimal" with the same optimum; 20 "optimal" where the default says
  "feasible"; 21 "infeasible or unbounded" where it says "unbounded" and one "unbounded" in both; one "feasible" in both (171762);
  3 "feasible" where it says "optimal" (184603, 223303, 231139); 2 optima further apart (150475, 216511). None is "infeasible"
  where the default has an answer. Primal nodes (every third seed): one "feasible" for "optimal", 231139, and no optimum apart.
- 184603 and 223303: their reduced problems differ from the ones before in the last places of one bound (2499999992.432431 for
  2499999992.4324317, 2500000.5890410994 for 2500000.589041097), with the same exact optimum at the same point before and now. No
  loss of the kit's.
- 150475: typed optimum -5.0576923, exactly infeasible as stored. Kit -5.0577057, default -5.0577877. Nearer than the default: no loss.
- **216511, a loss (high: a wrong "optimal" that was right).** `-x6 + 0.0005 x3 = -7769999999.99875`, x6 <= 7.77e9, cost of x3 -1.5. The
  optimum is -3.875 as typed and -3.8758010864 as stored, the default's answer. The end of x3 as computed is 2.5005340576171875, known
  to 3.8e-3. Before, rule M1's end stood within last places of it, the doubleton equation found nothing better, and the engine got
  2.5005340576171875: every column of the reduced problem stands on the bound that its cost pulls to, all rows hold there, and the
  sum is -3.8758010864. Now M1's working end is four units out, the doubleton equation writes its own, two units out, and the engine
  gets 2.5043487548828125: "optimal" -3.8815231323, through both engines (`logs/named-fresh-2.log`), 1.5e-3 of the optimum off.
- **231139, a loss (by kind "feasible" for "optimal").** `0.007 x3 + 2 x4 = 600000000.009625`. The same meeting of the two rules: the
  doubleton equation writes the end of x3 again, 3.4e-5 out, and its note forgets that the run had rounded only 1e-16 of it. P4 puts x3
  on that end and tells the row the whole 3.4e-5: its side is -2.4999879837 where it was -2.4999982016. The optimum of the reduced
  problem misses the row by 4.9 limits, is dropped, and the search ends "feasible" 299999995.3392797, 1.5e-9 of the optimum off
  (`logs/named-fresh.log`). Before, the exact optimum of the reduced problem was the model's own, 299999994.8749922 at (1, 3,
  0.2500008991786413), and row 2 holds there. The search on the untouched sources was not run.
- `REP-next` hands the note of the end that goes on to the doubleton equation's (`earlier:`, as the singleton rows do). By the runner it
  changes the reduced problem of 184 and 208 models of the two samples against `REP-final`, none of the pinned seeds (94423, 78427,
  7509, 23577, 5911, 5347, 68983, 45679) among them. 231139 has its row's side back (-2.4999982016). 216511 does not come right: the end is
  2.5014877319, half a unit of the side out, which is -3.8772315979, 3.7e-4 off.
- How many models are exposed: an end moved further out than before by more than 1e-6 of the optimum at the cost of its column: 14 of
  the first 122,400 (one shows in the answer: 68983), 6 of the fresh ones (one shows: 216511).
- All 6,079 models of both samples whose reduced problem the kit or `REP-next` changes, the reduced problem solved exactly before and now
  (`scratch/reduced-exact.py`, `logs/reduced-exact.txt`, `logs/seventeen.txt`; every pair the same for `REP-next` but 216511's value): 5,935 have
  the same optimum, 66 had none before and have one now, 17 had one and have another one or none. Of these 17 the search's answer with
  the kit is the default's on all but 68983 and 216511.
- **A second candidate, tried at the presolve alone and rejected** (`scratch/fix2.sh`, `scratch/probe/fix2`, `logs/fix2.out`): the end as
  computed where its cost times what it is open by is more than a millionth of the least size that the objective can have. It gives
  216511 and 68983 their old ends back and keeps 94423, 78427, 7509, 23577, 5911 and 231139, but the reduced problems of nine other models
  (47526, 73806, 10026, 81438, 194406, 130194, 228066, 176694, 240618), right before and with the kit, then have another exact optimum, up to half
  of it off, and 787 has none (`logs/seventeen2.txt`). It is in no kit.
- Why it is not a matter of a limit: in 94423 the end of a column with the cost -1.5 has to go out by 6.4e-6 for the model to have a point
  at all, in 216511 the end of a column with the cost -1.5 must not go out by 9.5e-4 because the optimum stands on it. The presolve cannot
  tell which one it has. The search can: a form without losses would leave the first run as it was before this repair, and only where
  that one ends "infeasible" (or without a proof) although an end known to more than the limit was handed on, run once more with the
  open ends, or without `.reduce`. That is outside `Sources/ZTronLPCore/Model/` and was not tried.
- Tests: `Tests/ZTronLPOptimizerTests/OpenEndsLossesFindingTests.swift` in `kits/REP-next` (type-checked against the kit's modules, exit 0,
  12:35; never run): `aDoubletonEquationKeepsWhatTheRunRoundedInAnEnd()` and
  `anEndThatIsMovedOutIsNotPaidForAtTheCostOfItsColumn()`. By the numbers above both are red on `REP-final`; on `REP-next` the second is red
  and the first is expected green.
