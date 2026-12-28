# rep-reduce21b, second form of the repair of row 21 (model claude-opus-5-6)

State file of the pass; the newest entry is last. Times are UTC, 2026-12-28.

## Build 1 (12:53:45 to 12:55:06), the untouched sources of PKG with test files of mine

- `diff -rq` of S/base/Sources against PKG/Sources before it: no Swift file differs.
- `logs/red-before.log`: red are `theReducedSearchFindsThePointOfSeed78427`, `thePrimalNodesFindThePointBehindLargeSidesToo`,
  `behindLargeSidesNoAnswerIsLost` and the by-catch `theDefaultSearchFindsTheOnePointThroughPrimalNodes`. The holding tests are green.
- `.reduce` alone, dual and primal nodes on every seed: `logs/zz-reduce-before-0.log` (seeds 0 to 122,399, 41.6 s, load 5.4 to 11.1),
  `logs/zz-reduce-before-122400.log` (seeds 122,400 to 244,799, 50.4 s, load 11.1 to 27.4). The first agrees with the first pass's
  `logs/fam-before.log` on every status and objective (0 differ of 122,400).
- The family's own test on the second sample: `logs/fam-fresh-before.log` (190.8 s, load 27 to 30).
- The filter: `logs/filter-before.log`, names in `logs/filter-names-before.txt` (39 + 304 + 51 tests).
- Siblings, 200 of each: `logs/zz-siblings-before.log`.

Behind `.reduce` against the default search, before (dual nodes on every seed, primal nodes on every third):

| reduce / default | sample 1 dual | sample 2 dual | sample 1 primal | sample 2 primal |
|---|---|---|---|---|
| infeasible / infeasible | 14,656 | 14,706 | 4,869 | 4,902 |
| infeasible or unbounded / unbounded | 9,026 | 9,264 | 3,035 | 3,058 |
| feasible / feasible | 106 | 91 | 47 | 34 |
| feasible / optimal | 13 | 13 | 5 | 6 |
| infeasible / feasible | 10 | 8 | 3 | 2 |
| infeasible / optimal | 3 | 2 | 1 | 1 |

## The form (decided)

- The note: `Presolve.restsOnCoarseEnds` (package), from `PresolveWorkspace.hasWorkedWithACoarseEnd`: an end that was noted
  (`notePlainEnd`) and is known less well than `coarseEnd` over the largest entry of its column (or the growth of what stands on it), asked
  again where a doubleton equation gives the column larger entries; and an end that a row with one column left gives after a
  column has left it, where nothing is noted (before any rule computed an end, and for whole columns).
- The second run: `SecondReducedRun.swift`, a copy of the strategy with `presolve = .boundsOnly` (the searches inside it too), in
  what is left of time and nodes. The table of what is taken stands there.

## Build 2, first start (13:14:08, stopped after 5 s by the compiler)

`Deadline` needs `import ZTronLPNumerics` in the new file. `PointSearch.swift` is back to the base's text; its helper `isLeftOpen`
stands in `SecondReducedRun.swift`. `lean/SecondRun.lean` (the lines of the table) compiles without a warning or an error.

## Build 2, third start (13:19:49 to 13:20:32): the repair with the mutants' switches, my tests and the diagnosis

(The second start, 13:16:07, ended at a call in my own test file.) Log `logs/build-2c.log`, tests `logs/build-2c-tests.log`: the three
findings are green; three of my own tests had wrong expectations (corrected, to be built again): a deadline inside the search for a
point (the engine's root point passed the check, so no search was made), a doubleton whose own row holds the larger entry, and a row
whose end is known to 9e-10 where I had expected more than 1e-9.

First sample (0 to 122,399), `logs/build-2c-zz-0--.log` against `logs/zz-reduce-before-0.log` (`same.py`, `changes.py`,
`logs/changes-0-build2.txt`): **"optimal" before: 98,538 (dual), 98,529 (primal); moved in status, objective or miss: 0 and 0.**
Changed: 83 (dual) and 85 (primal), every one now the default search's answer within 1e-6:
"infeasible or unbounded" to "unbounded" 74 / 74; "infeasible" to "optimal" 78427 / 78427 and 94423; "feasible" to "optimal" 4 / 4;
"feasible" to a better or equal "feasible" 4 / 5. Ran twice 86 / 88 (two more warnings of an older second run). Time in the same
hour: with the note never set 57.1 s (load 9.5 to 42), with the repair 54.6 s (load 42 to 29).

Second sample (122,400 to 244,799), `logs/build-2c-zz-122400--.log` against `logs/zz-reduce-before-122400.log`
(`logs/changes-122400-build2.txt`): **"optimal" before: 98,281 (dual), 98,274 (primal); moved: 0 and 0.** Changed: 80 (dual), 78
(primal), every one now the default search's answer: 73 / 73 "infeasible or unbounded" to "unbounded", 6 / 5 "feasible" to "optimal",
1 / 0 "feasible" to a better "feasible". Ran twice 83 / 81. 50.7 s with the note never set (load 29 to 21), 49.0 s with the repair (load 21 to 16).

The note (`logs/build-2c-zz-*-note.log`, `notes.py`): set on 9,990 and 9,983 of 122,400; of these 9,903 and 9,899 are "optimal" with
dual nodes and are not searched again. No model without a point was searched twice in either sample. Without the note of a
row left with one column (`no-singleton-note`) it is 9,843 of the first sample, and no answer differs.

Mutants by their switches (`logs/build-2c-mutant-*.log`): every one red by its own tests.

The models that stay "infeasible" behind `.reduce` where the default search has an answer (29350, 75057, 169521, 190821 "optimal"; 26973, 41997,
54273, 63357, 64917, 73905, 92193, 96753, 108897, 115497, 161013, 172725, 173817, 181077, 186285, 191589, 202005, 217509, 240129
"feasible") have no note. In exact fractions (`logs/exact-named-2.txt`; the first ten of the "feasible" ones: the first pass's section 6) none of them has a point, as typed or as stored:
"infeasible" is right.

## Build 3 (switches, the kit's tests, the diagnosis)

Build 3 (13:30:05 to 13:31:00), `logs/build-3.log`, `logs/build-3-tests.log`: every test of the kit green but one half of
`aPointSearchThatALimitEndedIsNotMadeAgain` (behind `.reduce` a root ray is never the model's where there are integer columns, so that first run ends
by itself: the test now says so under a name of its own). Mutants by switch, `logs/build-3-mutant-*.log`, each red by its own tests:
note-never 17 names, note-always, after-a-limit, after-optimal, lost-point, worse-point, contradiction, as-reduced, and
no-singleton-note (the count of 493). Both samples once more: 0 moved of 98,538 / 98,529 and 98,281 / 98,274.
CPU seconds, note never set against the repair: 300.6 / 314.2 (load 11 to 19), 321.7 / 322.3 (load 19 to 62): the second runs are not
to be seen in it. What the note itself costs is counted in instructions, against the fix taken out (proof build).

## Build 4 (13:36): the kit's sources without a switch, but for two comments

`logs/build-4.log`, 13:36:01 to 13:39:23, no warning. The kit's tests: 23 and 13, red only the by-catch (`logs/build-4-tests.log`).
Instructions for a third of each sample, both engines: 1.0391e12 and 1.0365e12 (`logs/count-kit-*.err`).
The filter of the brief in its own hold, 13:40:12 to 13:43:00: 47 red names before, 43 after, none new. Gone: the three findings, and
`aSideThatIsLeftIsKnownToWhatTheModelsNumbersLeaveOpen` (an open low finding, seed 7063: -9.70 where the optimum is -10.05; the second run has it).

Models that are "optimal" behind `.reduce` with the note set, against the default search (`optimal-with-note.py`): 20 of 19,731 (dual) differ
by more than 1e-6. In exact fractions (`logs/exact-optimal-with-note.txt`) the value behind `.reduce` is the optimum on 103854, 80824,
45160, 196720, 170944 and others, and the default search's is one that only a point within the tolerances has (-3030008.21 for -30008.18): a second run
after "optimal" would have spoiled them. They are what they were.

Added after build 4, to be seen in build 5: the tests `theSecondRunHasWhatIsLeftOfTheTime` and `severalWorkersFindThePointToo`, and two comments that
name the theorems of `lean/SecondRun.lean`.

The other searches behind `.reduce` (26 suites of the search and presolve targets, one hold, 13:43:03 to 13:45:31, `logs/searches-after.log`): 94 red names,
93 of them in the whole lists of before; the other, `aLimitOfTheCallerLeavesTheOldAnswer` (18.7 s where a limit of 0.5 s has 10 s; the default search,
no `.reduce`), is green alone in 0.5 s (`logs/alone-aLimitOfTheCaller.log`). Red before and green now: `theReducedSearchFindsThePointOfSeed78427`.

The family's own test on the clean sources (`famcmp.py`, `badcmp.py`; `logs/famcmp-0.txt`, `logs/famcmp-122400.txt`), against `F/logs/fam-before.log` and
`logs/fam-fresh-before.log`, model by model, status, objective and miss as strings:

| | sample 1: models, differ, "optimal" before, of these moved | sample 2 |
|---|---|---|
| `.reduce`, dual | 122,400, 83, 98,538, 0 | 122,400, 81, 98,281, 0 |
| `.reduce`, primal (a third) | 40,800, 23, 32,824, 0 | 40,800, 27, 32,786, 0 |
| default, dual | 122,400, 0, 98,478, 0 | 122,400, 0, 98,199, 0 |
| default, primal (a third) | 40,800, 0, 32,789, 0 | 40,800, 0, 32,757, 0 |
| `Automatic()` (a sixth) | 20,400, 0, 16,424, 0 | 20,400, 0, 16,382, 0 |
| the LP, presolve full, default, none | 0, 0, 0 differ | 0, 0, 0 differ |

Models that the test names: 611 to 606 and 605 to 599, none new. (Its assertion `unnamed.isEmpty` is red before and after, 27 and 24 chunks.)

## Build 5 (13:54:15 to 13:54:22, no warning): the kit as it is

Two tests of the time left and of several workers, one of the second place where a limit inside the search for a point is noted, two comments. `logs/build-5-tests.log`:
26 and 13 tests, red only the by-catch. The whole family behind `.reduce`, both engines on every seed, on these sources (`logs/final-zz-*.log`, 56.9 s
at load 12 to 33, 57.7 s at load 33 to 26): **"optimal" before 98,538 (dual), 98,529 (primal); 98,281, 98,274; moved in status, objective or miss: 0, 0; 0, 0.**
Changed 83, 85; 81, 79 (`logs/changed-lists.txt`), each the default search's answer. (237429, "feasible" before and after with the
same objective, has the default search's point now; without it 80 and 78.) Second runs 86, 88; 83, 81. No model without a point was searched twice.

Lint (`logs/lint-final.log`): no finding in a file of the kit.

## The kit and the proof (13:56:33, 13:57:04 to 13:58:03)

`kits/REP-final` by `snap.sh`: 8 files. The two lines "DELETED ... .DS_Store" of its `files.txt` are Finder files that S/base has from the checkout and the lane has
not; nothing is to be deleted for them (as in rep-def01h2).

The fix taken out (`authors/mutants/fix-out`), the kit's tests left in: `logs/proof-tests.log`, 23 names red: the three findings and 20 of mine. Of mine stay
green there: the four of `ReducedAnswersThatStayTests` (they hold what is right today), `theRuleForEveryPairOfEnds` (red under lost-point, worse-point,
contradiction), `noOtherModeSetsIt` (red under note-always), `aRunThatTheMemoryEndedIsNotMadeAgain` (red under after-a-limit), and
`aPointSearchThatALimitEndedIsNotMadeAgain` and `aPointSearchBehindTheModelsOwnRayThatALimitEndedIsNotMadeAgain`, which no change of mine turned red: they hold
`!isLeftOpen &&` in line 663 of `BranchAndBound.swift`, which has no folder (eight are the most) and which I did not see red (no build left).
The kit's sources were put back and compared: every file as in the kit. The products of the lane are those of the fix taken out.

Instructions retired by the family behind `.reduce`, a third of each sample, both engines (`logs/count-*.err`): fix out 1.0316e12 and 1.0288e12, kit
1.0391e12 and 1.0365e12: 0.73 % and 0.74 % more, second runs and note together.

The eight other folders of `authors/mutants` were seen red by switches in build 3 and typecheck as they are (`logs/typecheck.out`); `prove-names.zsh` has the names.
