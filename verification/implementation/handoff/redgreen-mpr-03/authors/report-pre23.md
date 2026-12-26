# Report: group PRE-23 (M3, integer rows), steps 1 to 5

Author run of 2026-12-22. Package: /private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg (debug).
Before step 1: `--filter ZTronLPCoreTests` 1196 tests, 134 issues, 83 failing names
(`logs/core-names-before.txt`); `--filter ZTronLPBranchAndBoundTests` 1221 tests, 335 issues, 211
names (`logs/bb-names-before.txt`); `--filter ZTronLPOptimizerTests` 80 tests, 9 issues, 6 names
(`logs/optimizer-names-before.txt`).
The lint has no limit on a file's length, so the tests are in the row's file,
`Tests/ZTronLPCoreTests/PresolveMILPTests.swift`, as an extension of the suite at its end.

## PRE-23.1 `integerScale(row:)`

Clock 07:40:31 to 07:44:40 UTC (4 min 9 s; about 2 min 20 s of it the first build).
Red (`logs/PRE-23.1-red.log`): 11 issues in 4 tests of 4, against a stub that returns `nil`.
Green (`logs/PRE-23.1-green.log`): the filter `ZTronLPCoreTests.PresolveMILPTests`, 90 of 90.

Built: `PresolveWorkspace.integerScale(row:) -> Double?` and `isWhole(_:times:)` in
`PresolveRules+MILP.swift`; two constants in `Sources/ZTronLPCore/Constants.swift`
(`integerRowsMaxScale` 1e6, `integerRowsScaleStep` 10).

Tests: `integerScalesAreFound` (the row's four examples), `aCoefficientIntegralOnlyWithinTheToleranceHasNoScale`
(4 + 1e-10 and 4 − 1e-12: `nil`), `theScaleIsOfTheCoefficientItselfNotOfItsRoundedProduct`,
`scalesReadTheColumnsTheWorkspaceStillHas`. Expectations that were green against the stub (a stub
that answers `nil` is right wherever `nil` is expected): the `nil` cases of all four tests and the
five facts on doubles in the third test; every test has at least one expectation seen red.

**Open choice 1 (row 1, "integral to 1e-9"): built exact, in the reals.** A coefficient passes
when `fl(s·a)` is whole AND the product is exact (FMA remainder 0). This is stricter than the
brief's formula `(s·a).rounded() == s·a`, and the difference is measured by the test: `0.1 * 10 == 1.0`
is TRUE in doubles (the product rounds), while the double 0.1 is 1/10 + 5.55e-18, so under the
brief's formula `0.1x + 0.3y` would pass with coefficients that are not exactly g·k: the case R7 (a)
refutes in principle (the loss needs |x| near 1e14 there). Under what is built the rule takes whole
numbers and dyadic fractions down to 1/64 (0.5, 1.5, 0.25, 0.125, …) and refuses every decimal
fraction that is not one (0.1, 0.2, 0.3, 0.07: `nil`). 0.07·100 is not 7 in doubles either way.
Ways not built: (b) the brief's double test (one condition less; takes 0.1); (c) the row's 1e-9 with
bounded columns and a margin n·ε·X in the rounding (`R7a_near_multiple`); (d) a switch.

**Open choice 2 ("active columns").** `columnActive`: a column that left is not asked; a fixed
column still in the workspace (mode `.boundsOnly`) is a column like any other, so a fixed
continuous column there keeps the row from the rule (in `.reduceMILP` it is substituted first and
the row is taken). A continuous active column with any stored entry gives `nil`; a stored 0 too.

## PRE-23.2 `rowDivisor(row:scale:)`

Clock 07:45:21 to 07:47:30 UTC (2 min 9 s).
Red (`logs/PRE-23.2-red.log`): 11 issues in 3 tests of 3, against a stub that returns `nil`.
Green (`logs/PRE-23.2-green.log`): the filter, 93 of 93.

Built: `rowDivisor(row:scale:) -> Int64?` and `greatestCommonDivisor(_:_:)` (Euclid on `Int64`) in
`PresolveRules+MILP.swift`; the constant `integerRowsLargestWhole` (2⁵³) in `Constants.swift`.

Tests: `divisorsAreFound` (the row's three examples), `divisorsAreOfTheMagnitudesOfTheActiveEntries`
(signs, one column, a scale ten times the smallest, a column that left), and
`aRowWhoseScaledEntriesAreNotExactWholeNumbersHasNoDivisor`. Green against the stub: the `nil`
expectations (a row without entries; 2⁵³, 1e300, 1e16; 2⁵³ − 2 at scale 10; a half at scale 1;
0.1 at scale 10; the four bad scales).

**Open choice 3 (row 2, the bound).** A scaled entry of magnitude 2⁵³ or more gives `nil` (2⁵³ − 2
still has a divisor; tested). `nil` also for an entry the given scale does not make whole exactly,
for a scale that is not finite and above 0, and for a divisor of 0 (no active entry, or zeros alone:
R7 (d)). The function does not ask whether the columns are integer: `integerScale` has.

## PRE-23.3 `integerRows()`

Clock 07:49:19 to 07:53:30 UTC (4 min 11 s).
Red (`logs/PRE-23.3-red.log`): 25 issues in 5 tests of 5, against a stub that returns `nil` and is
not called by the pass. Green (`logs/PRE-23.3-green.log`): the filter, 98 of 98.
Two corrections of my own tests between red and green, neither bends an expectation to the code:
(1) `integerRowsAreGatedByTheirRule` asked `reduced.ru == [7]` of a run under `.all` less M3, where
the other rules free the row (red against the stub too): it now asks that M3 did not fire;
(2) `theSnapNeverLoosensARow` had one row `2000001 ≤ 1e6x + 2e6y ≤ 2999999` with an expectation
that made no sense; the rule called it infeasible, rightly (no multiple of 1e6 between); it is now
two one-sided rows.

Built: `integerRows() -> String?`, `integerRowsCount(bound:rounding:step:side:)`,
`integerRowsEnd(step:count:side:)` in `PresolveRules+MILP.swift`; the constant `integerRowsSnap`
(1e-9) in `Constants.swift`; **one line in `PresolveWorkspace.runPasses`** (the call, in the place
MPR-01.3 left as a comment: after `fixedColumns()`, before P1's test), the only edit outside the
two files and `Constants.swift`.

Tests: `anIntegerRowIsRounded` (the row's example; the counts; a second call; the three modes),
`integerRowsAreGatedByTheirRule`, `bothSidesOfARowAreRounded`, `theSnapNeverLoosensARow`,
`theShiftedBoundIsWhatIsRounded`. Green against the stub: the "nothing changes" expectations.

What differs from the row's letter, and the open choices:

- **Open choice 4: min/max (R5 (b)), as the brief asks.** `ru ← min(ru, g·⌊ru/g + 1e-9⌋)`,
  `rl ← max(rl, g·⌈rl/g − 1e-9⌉)`: the row's formula alone loosens `1e6x + 2e6y ≤ 2999999.9995`
  to 3000000 (tested: it keeps its bound).
- **Open choice 5: the threshold.** An end is written only where it moves by more than
  `boundTighteningImprovement` (1e-3) of g. M1's own form (1e-3 of max(1, range) of the bounds)
  cannot be taken as it is: a one-sided row has an infinite range and the row's own example would
  never be written. `2x + 4y ≤ 6.001` keeps 6.001; `≤ 6.01` becomes 6. Other ways: any strict
  improvement; an absolute tolerance.
- **Open choice 6: a rounded end stops at the row's other side.** `5 ≤ 2x + 4y ≤ 6 − 1e-10`: the
  upper side is inside the snap of 6 and stays; the lower side rounds to 6, which would lie above
  the upper bound, so it is written as 6 − 1e-10 and the row is an equation at the bound as given
  (and the mirror). Not in the rows; without it the rule leaves `rl > ru` by up to g·1e-9.
- **Open choice 7: the snap is 1e-9 on the quotient, as the row says**, that is g·1e-9 in the
  row's units, not the run's feasibility tolerance. M1's snap was an absolute 1e-9 until the repair
  of 2026-12-20 and is now the feasibility tolerance (§13.17 item 42). For M3: a row `… ≤ 7 − 8e-10`
  with g = 1/2 is rounded to 6.5 and the points at 7, which the search admits within 1e-9, go.
  The proofs hold for any snap in [0, 1) (R4, R5), so `max(1e-9, feasibility/g)` is covered; not
  built, the row says 1e-9.
- **Shifted bounds (row 3).** The working `rl`, `ru` are the shifted bounds in a mode that removes
  (the pass substitutes the fixed columns first); they are read as stored, moved outward by the
  side's rounding number (`ruRounding`, `rlRounding`) and one unit in the last place where that
  number is not 0, so that the rounding of earlier substitutions cannot cost a multiple. In mode
  `.boundsOnly` nothing is shifted: a fixed column stays a column of the row (open choice 2).
- **Doubles.** With the exact test of step 1, g = G/s is an exact double (checked in the code, the
  row is skipped otherwise); the division `ru/g` is rounded to nearest, which is monotone, so its
  floor is never below the exact floor while the quotient is below 2⁵³ (a side whose quotient is
  larger is left alone); `g·k` is rounded outward where the product is not exact. None of this is
  in Lean ("nothing about doubles" is proved); it is IEEE 754 arithmetic.
- **Counts.** `record(nil, rule: .integerRows, boundsTightened: 1 or 2)`: one firing per row, the
  ends counted in `Statistics.boundsTightened` (the columns' count, as the brief says), not in
  `rowBoundsTightened` (P7's). No step in any mode: the postsolve record of the rule is none, as
  for M1; the reduced problem's integer points are the model's (R2).
- **Modes.** `.boundsOnly` and `.reduceMILP`: the same place in the pass (after integer rounding
  and the fixed columns). `.full`: the rule does nothing, as M1 (that mode owes duals and bases,
  and a rounded row bound belongs to another relaxation); the table of §7.7 says "M1–M4 as
  specified" for `.reduceMILP` and nothing for `.full`. `allows(_:column:)` is not asked: M3 takes
  no column.
- A row of one column is rounded like any other (M1 leaves such a row to the singleton rule).

## PRE-23.4 a row that cannot hold; rows with a continuous column

Clock 07:54:36 to 07:56:55 UTC (2 min 19 s).
The verdict was written with the rounding in step 3 (it is in the same loop). So that this step's
tests were seen red, the stub of this step is step 3's code with the verdict switched off
(`if false, …`): red (`logs/PRE-23.4-red.log`) 9 issues in 1 test of 2. Green
(`logs/PRE-23.4-green.log`): the filter, 100 of 100, with the verdict back as it was in kit 3 plus
one comment line.
**A confirmation, green before any code of this step: `rowsWithAContinuousColumnAreLeftAlone`**
(`integerScale` has answered `nil` for such a row since step 1).

Tests: `anIntegerRowThatCannotHoldIsInfeasible` (`2x + 4y = 7` at the workspace and through
`Presolve.run` in `.boundsOnly` and `.reduceMILP`; not in `.full`, not under `.v01`; ranges without
a multiple, also with g = 1/2; no verdict with a multiple between the bounds, at a bound, inside
the snap of a bound, or with one side; on the shifted bound in `.reduceMILP`) and
`rowsWithAContinuousColumnAreLeftAlone` (R7 (b); an equation with a continuous column is not
infeasible; a stored 0 in a continuous column, built with `SparseCSC.init`, keeps the row from the
rule; the same 0 in an integer column changes nothing).

- The path: `integerRows()` returns the reason and `runPasses` returns `.infeasible(reason)`, as for
  M1 (`boundTightening()`) and P1's test. The reason: "row R cannot hold: over its integer columns
  it takes whole multiples of g alone, and none lies between its bounds rl and ru (integer rows)".
  A verdict is not a firing and writes nothing.
- The verdict is on the two counts, `⌊ru/g + 1e-9⌋ < ⌈rl/g − 1e-9⌉` (R4 with the tolerance), before
  any end is written and whatever the threshold of open choice 5 says.
- "Active" for the continuous column: any column the workspace still has (`columnActive`) with a
  stored entry in the row, a stored 0 included. (`denseLP` and `fromTriplets` store no zeros; the
  MPS reader was not asked whether it does.)
- Seen and not pinned by a test: `2x + 4y = 6 + 1e-7` is infeasible by this rule (the snap is
  1e-9 on the quotient, open choice 7).

## PRE-23.5 `.integerRows` joins `.all`; validity by enumeration — **NO KIT**

Clock 07:58:36 to 08:02:46 UTC (4 min 10 s), stopped there.
Red (`logs/PRE-23.5-red.log`): 9 issues in 2 tests of 2, before `.all` held the member (no stub is
needed: the tests read `Rules.all`). After the change (`logs/PRE-23.5-green.log`): **my two tests
pass, and the filter `ZTronLPCoreTests.PresolveMILPTests` is 100 of 102: two tests of group MPR-01
in the same file turn red.** The brief asks that the filter pass in full at a kit and that a test
of another group is not edited, so **there is no kit `PRE-23.5`**; the step's state is the working
tree of the package (`zsh snap.sh PRE-23.5` takes it once the session has decided about the two
tests; it will also take `PresolveIntegerRowsFindingTests.swift`, written after the stop).

Built: `.integerRows` in `Presolve.Options.Rules.all` (and so in `.milp`), and the doc comments of
the member and of `all`, in `Sources/ZTronLPCore/Model/Presolve.swift` (the file the set lives in;
the second edit outside the two files and `Constants.swift`).

Tests: `integerRowsAreAmongTheDefaultRules` and `integerRowsKeepEveryIntegerPoint`.
The enumeration test runs the root presolve (mode `.boundsOnly`) under the rules of M1's own
enumeration test (`withM1` less P4), which hold M3 since this step, against the same rules less
`.integerRows`, on the same family and seeds (`tighteningInstance`, `randomMILP` with integral
data; 40 in debug, 200 otherwise). Printed by the green run (debug):

    40 instances enumerated, 0 failed, 51076 feasible points in all, M3 changed the presolved
    model on 11 and fired on 12, on 40 with the planted row; of the family's 200 models M3
    changed 52 and fired on 57 (bounds counted with M3 less without: 43)

- **Of the 200 models the rule changed 52** (the reduced bounds differ from the run without it)
  and fired on 57; the count over 200 is taken in every build, without enumeration (two presolves
  per model). The points are enumerated on 40 models in this debug build: **the 200 enumerations
  of the row need a release run, which I did not make.**
- The test fails when the rule changes none of the enumerated models, none of the 200, or fires on
  no planted row (seen: all three failed in the red run, where `.all` did not hold the rule).
- Planted rows: each model is run a second time with its first row tripled and 1 added to the
  bound (`3·(a·x) ≤ 3·ru + 1`, the same row over integers): the rule fired on 40 of 40 and the
  points are those of the model as given.
- Where the two runs differ the run without the rule is enumerated too (the comparison).
- `tighteningKeepsEveryIntegerPoint` (PRE-21.5) now runs with M3 among its rules (`withM1` is
  `.all` and M1): its print changed from 79 to 84 bounds tightened, still 0 failed.

**The two tests of another group that turn red in the filter (not edited; the session decides):**

1. `reduceMILPRemovesRowsAndColumnsOfAMILP` (MPR-01.1), 20 issues, all at line 1693,
   `Self.sameBits(milp, full)`: it pins that modes `.reduceMILP` and `.full` are the same run, bit
   for bit, on 40 pure-integer models under `sharedByBothRemovingModes` = `Rules.all` less M1 ("M1
   does nothing in mode `.full` …, so the two modes are compared … under this set"). M3 is now in
   `.all`, runs in `.reduceMILP` and not in `.full`, so the set no longer makes the two modes one
   run. An expectation that pinned the reduction without M3; the set would have to lose
   `.integerRows` as it lost `.boundTightening`.
2. `aForcingRowIsLeftAloneWhereAnIntegerColumnWouldLeaveAtAFraction` (MPR-01.4), 1 issue at line
   2242, `half.outcome == .reduced`, in mode `.reduceMILP` only: on `x + y ≤ 0.5`, x integer in
   [0.5, 3], y integer in [0, 3] under `Rules.milp` less integer rounding and M1, the test pins
   that P3 leaves the row and the run is `.reduced`. With M3 in `.milp` the row is rounded to
   `≤ 0` and P1's test ends the run `.infeasible`. The model has no integer point (x ≥ 1 and
   x + y ≤ 0.5), so the answer is right and earlier than before; an expectation that pinned the
   reduction without M3, not a defect of the rule. (The reason P1 gives there has wrong numbers:
   finding 1 below.)

## Findings (bare failing tests, `Tests/ZTronLPCoreTests/PresolveIntegerRowsFindingTests.swift`, written after the stop of step 5, in no kit; red output `logs/PRE-23-findings-red.log`)

1. **High, the rule as row PRE-23.3 words it, now in the default rules: the snap of 1e-9 on the
   quotient is far inside the feasibility tolerance (1e-7 by default), and a row whose bound is off
   a multiple of g by more than g·1e-9 is rounded a whole step.**
   - `aRowWithinTheFeasibilityToleranceOfAMultipleDoesNotMakeTheModelInfeasible`: integer x in
     [2, 3], row `x ≥ 3 + 1.6e-9`. Without M3 the root presolve leaves x in [3, 3]; with M3 (default
     rules, mode `.boundsOnly`) the row becomes `x ≥ 4` and the run is
     `.infeasible("column x1 has lower bound 4.0 above upper bound 3.0")`.
   - `aPointWithinTheFeasibilityToleranceOfARowIsNotRoundedAway`: `0.5x + 1.5y ≤ 7 − 8e-10` is
     rounded to 6.5; 40 points before by enumeration, 37 after.
   - How it was met: `ReviewPRE22FindingTests.theSingletonRowAndTheRoundingDoNotTakeTurnsForever`,
     a finding kept red, passes after step 5 because its first model is now answered infeasible.
   - Not repaired (the steps were closed and the row says 1e-9). The proofs cover any snap t in
     [0, 1) (R4 with the tolerance, R5 (a), `R5b_min_keeps`), so a snap of
     `max(1e-9, feasibility/g)` on the quotient, which is the feasibility tolerance in the row's
     units, is one line in `integerRowsCount` (it needs the workspace's `feasibility`, so the
     function stops being static). M1's snap was repaired the same way on 2026-12-20 (item 42).
2. **Low, not M3's code: the reason of P1's test after a rule tightened a row bound.**
   `p1sReasonAfterARoundedRowSaysWhatTheActivityIs`: `activityInfeasibility()` adds
   `lp.ru[i] − ru[i]` to the least activity, reading it as the shift of removed columns; after M3
   (and after P7's merged ends) it is not. On `x + y ≤ 0.5`, x in [0.5, 3]: "its activity is at
   least 1.0, above its upper bound 0.5"; the least activity is 0.5 and the bound it is above is the
   rounded 0. The verdict is right.
3. Seen, no test (the finding suite the brief names is in the Core target): branch and bound's
   warning for a root presolve that proves infeasibility begins "bound tightening found the model
   infeasible:" whichever rule gave the reason; with M3 it reads "bound tightening found the model
   infeasible: row c1 cannot hold: … (integer rows)".

## Failing names, before against after step 5 (`logs/*-names-before.txt`, `logs/*-names-after.txt`)

The after runs were made with the three finding tests' file in the tree (two of the three tests at
that time), under a machine load average of about 45 (other agents building): Core 67 s against
39 s, branch and bound 274 s against 143 s, optimizer 76 s against 11 s.

**Core (`--filter ZTronLPCoreTests`): 83 names before, 90 after (1214 tests, 159 issues).**
New, 8 (9 with the third finding test, added after the run):
- mine, on purpose: `aPointWithinTheFeasibilityToleranceOfARowIsNotRoundedAway`,
  `p1sReasonAfterARoundedRowSaysWhatTheActivityIs` (and
  `aRowWithinTheFeasibilityToleranceOfAMultipleDoesNotMakeTheModelInfeasible`);
- pinned without M3, not edited:
  - `reduceMILPRemovesRowsAndColumnsOfAMILP` (PresolveMILPTests, MPR-01.1): `.reduceMILP` and
    `.full` bit for bit under `Rules.all` less M1;
  - `aForcingRowIsLeftAloneWhereAnIntegerColumnWouldLeaveAtAFraction` (PresolveMILPTests,
    MPR-01.4): outcome `.reduced` on a model without an integer point, now `.infeasible`;
  - `forcingRowsAreInTheDefaultRules` (PresolveTests.swift:1566): `Rules.all ==` the set written
    out, without `.integerRows`;
  - `aRunWithoutProbingIsWhatItWasBeforeTheGroup` (ProbingTests.swift:114),
    `theDefaultPathsAreThoseOfBeforeTheGroupBitForBit` (ReviewMPR01ConfirmationTests.swift:482),
    `theRestOfAResultIsWhatItWasBeforeTheGroup` (CliqueTableTests.swift:645): each a hash of the
    results of default runs, pinned as a number. I did not open the three to see which models the
    hash covers; that M3 firing is the whole difference is not shown.
Gone, 1: `theSingletonRowAndTheRoundingDoNotTakeTurnsForever` (ReviewPRE22FindingTests): **not
repaired; finding 1 above** (its first model ends infeasible, so nothing takes turns).

**Branch and bound: 211 names before, 220 after (1221 tests, 402 issues against 335).**
New, 11:
- pinned without M3, on models that M3 decides at the root (`2x − 2y = 1` and the like: "takes
  whole multiples of 2.0 alone, and none lies between its bounds 1.0 and 1.0"), each verdict right:
  - `aLimitEqualToTheNodesOfTheSearchGivesTheAnswerOfTheSearch` (needs a search of 3 nodes: 0 now);
  - `aLimitOfTheCallerLeavesTheOldAnswer`, `anUnboundedRelaxationIsDecidedWhereTheSearchForAPointEnds`
    (`.infeasibleOrUnbounded` pinned; `.infeasible` now, the sharper answer);
  - `anUnboundedRelaxationWithoutIntegerPointsIsInfeasible` (the warning's text pinned);
  - `aModelWhoseRelaxationIsNotUnboundedDoesNotChange` (fingerprint "infeasible|nil|5|12", now
    "infeasible|nil|0|0");
  - `anInfeasibleLoopEndsTheSearchBeforeTheTree`, `theRootAnalysisIgnoresCuts` (model 4 is
    infeasible before the cut loop runs: 0 rounds);
  - `aSearchWithoutCutsIsWhatItWasBeforeTheLoop`: 28 issues, all pinned counts (nodes 17 → 15,
    LP iterations 74 → 66, bound events, events) on models 14 and 21; no status or objective
    among them.
- load, not the rule: `theSearchForAPointFindsThePointOfParityModels` ("parity, default:
  .undecided" under a 10 s limit), `theSearchForAPointHoldsOnMixedModelsAndWithSeveralWorkers`
  ("8 threads: .undecided"), `theSearchWithGomoryAndMIREnds` (time limit after 0 nodes). The three
  pass alone on the same tree (`logs/after-rerun-of-six.log`).
Gone, 2: `aDeadlineEndsTheRun` (a latency under load, 7.5 s late in the before run; passes alone);
`theLastBoundEventIsNotAboveTheAnswersBound` (ReviewMPR02Step4Tests, a finding kept red: passes in
the after run and alone; **cause not determined**, its model is a MILP under `.reduce`, where M3
now runs: the finding may only have lost its model).

**Optimizer: 6 names before, 7 after (80 tests, 14 issues against 9).**
New, 1: `theRowThreeModelsAreWhatTheAuthorSays` (ReviewAUT01Tests.swift:515): pins that branch and
bound alone does NOT prove `2x − 2y = 1` infeasible within 2 s, and that CP-SAT wins the portfolio;
with M3 branch and bound proves it at the root and wins. Pinned without M3; the answer is right.
(Its CP-SAT line also failed on the time limit in that run: load.) The other 5 more issues are in
names that were failing before.

## Lint

`bash Scripts/lint.sh . | grep "^lint:"`: no line names `PresolveRules+MILP.swift`,
`PresolveMILPTests.swift`, `PresolveIntegerRowsFindingTests.swift`, `Constants.swift`,
`PresolveWorkspace.swift` or `Presolve.swift`. (Not run before step 1, so "nothing new" is read
from the lines' file names: C3 in other test files, C6, and one D14 in `ZTronLPBenchmarks/main.swift`.)

## Files changed against `base`

- `Sources/ZTronLPCore/Model/PresolveRules+MILP.swift`: the section "M3 of §7.3" (about 260 lines).
- `Sources/ZTronLPCore/Constants.swift`: four constants under "Integer rows (M3)".
- `Sources/ZTronLPCore/Model/PresolveWorkspace.swift`: the call in `runPasses` (4 lines for 2).
- `Sources/ZTronLPCore/Model/Presolve.swift`: `.integerRows` in `all`, two doc comments (step 5).
- `Tests/ZTronLPCoreTests/PresolveMILPTests.swift`: 16 tests in one extension at the end.
- `Tests/ZTronLPCoreTests/PresolveIntegerRowsFindingTests.swift`: new, 3 tests that fail on purpose.
Kits: `PRE-23.1` to `PRE-23.4`. None for step 5.

## What I did not check

- The 200 enumerations of row 5 (a release build): 40 were enumerated; the count of 52 changed
  models is over all 200.
- Mode `.reduceMILP` by enumeration (the enumeration test runs mode `.boundsOnly`, as M1's);
  `.reduceMILP` has the unit tests of steps 3 and 4 only.
- Whether M3 makes the search slower or faster: the after runs were under load.
- The three hash tests' contents; the cause of `theLastBoundEventIsNotAboveTheAnswersBound` passing.
- A row whose coefficients need a scale and whose bound was shifted by an inexact product: the
  code moves the bound outward by its rounding number; no test has a rounding number above 0.
- `integerRowsEnd` on a product `g·k` that is not exact (needs a bound near 1e16): no test.
- The docs outside the two edited comments that list a pass's order (`runPasses`' header, the head
  of `Presolve.swift`, §7.4 of the specification) do not name M3 yet.
- MPS files: whether a reader stores explicit zeros (the "stored 0" case of step 4).
- No release build, no MIPLIB model, no mutation run, no review.

---

# Follow-up of 2026-12-22: the snap (PRE-23.4b), step 5 proper (PRE-23.5), the other targets (PRE-23.5b)

## What HiGHS does when it rounds the sides of an all-integer row

File `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS/highs/presolve/HPresolve.cpp`.

- The tolerance is `primal_feastol`: lines 78 to 82, `options->mip_feasibility_tolerance` for a model with integer
  columns (the LP one otherwise).
- Inequality and range rows whose columns are all integer or implied integer (line 3088): the scale is
  `HighsIntegers::integralScale` (lines 3099 to 3104; `highs/util/HighsIntegers.h` lines 127 to 204: a
  denominator of 75·2ⁿ, continued fractions, divided by the gcd, so `side · intScale` is our `side / g`). The
  side is rounded by `roundRhs`, lines 3106 to 3116: `roundedRhs = direction * floor(direction * rhs + primal_feastol)`
  (line 3110), with `rhs = side · intScale` (lines 3128, 3129). So HiGHS adds its feasibility tolerance to the
  quotient, where the row said 1e-9.
- Infeasible: `roundedRhs < roundedLhs - 0.5` (lines 3184, 3185), returned at line 3232.
- A side is written only where it was tightened (lines 3234 to 3237) and, for a large scale, only where it moves
  by more than the tolerance: `roundedRhs < row_upper - primal_feastol` (lines 3248 to 3251).
- Equations (lines 2976 to 2983): scale at most 1e3, and `fractionality(rowUpper · intScale) > primal_feastol`
  is `kPrimalInfeasible`.
- HiGHS takes coefficients that are whole within `small_matrix_value` (1e-9) or, on a one-sided row, within the
  tolerance, and pays for it by relaxing the side with `ub · coefDelta` (lines 3143 to 3173). We keep the exact
  test of step 1 (R7a), so nothing has to be paid.

In the row's own units the HiGHS snap is `g · primal_feastol`; ours is `feasibility` (see open choice 9).

## The snap as built (step PRE-23.4b, kit PRE-23.4b, `.integerRows` not in `.all`)

`PresolveWorkspace.integerRowsSnap(step:)`: t = max(1e-9, feasibility / g), with `feasibility` the workspace's
`tolerances.primalFeasibility` (the number M1's snap and P1's tests use; 1e-7 by default; no new literal).
`nil` where t ≥ 1 (or not a number): `integerRows()` then leaves the row alone, no end written and no verdict.
`integerRowsCount` takes the snap as an argument. The minimum and the maximum with the bound as given stay.
Proofs: R5a_keeps and R4_infeasible_tolerance for any t ≥ 0, R5b_near_integer for t < 1, R5b_min_keeps.

Tests first, red on the code as it was (`logs/PRE-23.4b-red.log`: 10 issues in 2 tests of 3):
- `aBoundWithinTheFeasibilityToleranceOfAMultipleIsThatMultiple` (8 issues red): integer x in [2, 3] with
  `x ≥ 3 + 1.6e-9` is `.reduced` with x fixed at 3; `0.5x + 1.5y ≤ 7 − 8e-10` keeps its 40 points; `2x + 4y = 6 + 1e-8`
  is not infeasible and stays; one-sided rows 1e-8 off a multiple stay.
- `aRowWhoseStepIsWithinTheToleranceIsLeftAlone` (2 issues red): g = 1/64 under a tolerance of 0.02 is left alone
  (range row and equation); under the default tolerance the same rows are rounded, and the equation is infeasible.
- `aBoundBeyondTheToleranceIsRoundedAsBefore`: green before the code, a CONFIRMATION: `2x + 4y ≤ 7` gives 6,
  `2x + 4y = 7` infeasible, `2x + 4y = 6 + 1e-6` infeasible (also through `Presolve.run` under the default rules
  with M3), `≤ 6 − 1e-6` gives 4, and for g = 1e6 the snap is the row's 1e-9 (`≤ 2999999.9995` stays).
Green: filter 103 of 103 (`logs/PRE-23.4b-green.log`). None of the 16 earlier tests needed a new expectation.

Finding suite (`PresolveIntegerRowsFindingTests`), after the step: the two tests of finding 1 are out (settled,
their models are in the regular suite); `p1sReasonAfterARoundedRowSaysWhatTheActivityIs` (finding 2) stays;
new `rowPRE233SaysTheSnapIsTheToleranceInTheRowsUnits` reads `SPECIFICATION-v0.2.md` at the package root and
fails while row PRE-23.3 holds "ru/g + 1e-9⌋".

Finding 3: test written, red for a true reason, AFTER kit PRE-23.5b, so it is in no kit:
`/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg/Tests/ZTronLPBranchAndBoundTests/IntegerRowsSearchFindingTests.swift`,
`theWarningOfAnInfeasibleRootPresolveNamesWhatFoundIt`: on `2x + 4y = 7` the search's warning starts "bound
tightening found the model infeasible:" and carries a reason that ends "(integer rows)". Red output in
`logs/after-5b-rerun-and-finding3.log`.

### Open choice 9: the snap

Built: t = max(1e-9, feasibility / g) on the quotient, i.e. `feasibility` in the row's units; a row with
feasibility / g ≥ 1 is left alone. HiGHS: `primal_feastol` on the quotient, i.e. `g · primal_feastol` in the
row's units. The two agree for g = 1. For g > 1 HiGHS forgives more (g = 1000: a bound 1e-4 off a multiple is
read as the multiple at a tolerance of 1e-7, ours rounds it a whole step, which the search's tolerance of 1e-7
does not cover: a point 1e-4 outside a row is not one the search admits). For g < 1 HiGHS forgives less than
the search does (g = 0.01 at a tolerance of 1e-7: only a bound within 1e-9 of a multiple is read as it, and a
point that misses the row by 5e-8, which the search admits, is cut); ours does not. (HiGHS's own default for a
model with integer columns is its `mip_feasibility_tolerance`, `kDefaultMipTolerance`; the figures above put
1e-7 into its formula to compare like with like.) The other way to read it, as HiGHS, is one line (`feasibility` in place of
`feasibility / g`) and the same proofs cover it. Not built: an enumeration parameter for the two.
Also open: with the snap at the tolerance, a model whose only points miss a row by up to the tolerance is kept
(the row is clamped to its bound as given, not rounded); whether such a model should instead be rounded to the
multiple (loosening by up to the tolerance, which R5b_outward_bound allows but "a rule must not loosen" forbids).

## Step 5 proper (kit PRE-23.5)

`.integerRows` is in `Rules.all` again. My two tests green; filter 105 of 105 (`logs/PRE-23.5-green-proper.log`).
"40 instances enumerated, 0 failed, 51076 feasible points in all, M3 changed the presolved model on 11 and fired
on 12, on 40 with the planted row; of the family's 200 models M3 changed 52 and fired on 57" (the same numbers
as with the 1e-9 snap).

## Every edit of a test that is not mine

`Tests/ZTronLPCoreTests/PresolveMILPTests.swift` (step 5 proper):
1. `sharedByBothRemovingModes` (used by `reduceMILPRemovesRowsAndColumnsOfAMILP` and six more of MPR-01):
   `Rules.all.subtracting(.boundTightening)` → `Rules.all.subtracting([.boundTightening, .integerRows])`, and three
   comment lines. The subtraction, not the list plus the member: the constant's sentence is "the two removing
   modes are the same run under this set", and M3, like M1, does nothing in `.full` and acts in `.reduceMILP`.
2. `fixingPathsBare` (used by `aForcingRowIsLeftAloneWhereAnIntegerColumnWouldLeaveAtAFraction` and its
   neighbours): `Rules.milp.subtracting([.integerRounding, .boundTightening])` → `… , .integerRows])`, and three
   comment lines. The subtraction: its sentence is "the two removing modes are the same run", and M3 rounds the
   row of `forcedAt(0.5)` in `.reduceMILP` alone before the forcing row is seen.

Step 5b, Core:
3. `PresolveTests.swift`, `forcingRowsAreInTheDefaultRules`: the explicit list gets `.integerRows` and one
   comment line. The list plus the member: the test pins what `.all` is. (a)
4. `ProbingTests.swift`, `aRunWithoutProbingIsWhatItWasBeforeTheGroup`: `rules: rules` →
   `rules: rules.subtracting(.integerRows)` at the one call, two comment lines; recorded hash kept. (a)
5. `ReviewMPR01ConfirmationTests.swift`, `theDefaultPathsAreThoseOfBeforeTheGroupBitForBit`: the same edit. (a)
6. `CliqueTableTests.swift`, `theRestOfAResultIsWhatItWasBeforeTheGroup`: the same edit. (a)

Step 5b, branch and bound:
7. `BranchAndBoundTests+Cuts.swift`, the constant `withoutM1` (used by exactly three tests, the three that were
   red: `aSearchWithoutCutsIsWhatItWasBeforeTheLoop`, `anInfeasibleLoopEndsTheSearchBeforeTheTree`,
   `theRootAnalysisIgnoresCuts`): `Rules.all.subtracting(.boundTightening)` → `… ([.boundTightening, .integerRows])`,
   four comment lines. (a) for the recorded counts. For the other two it is the constant's own reason ("the
   tests whose premise M1 changes"): their models are equations with even coefficients and an odd right-hand
   side, which M3 decides at the root (rightly: an even number is not odd), before the cut loop they test.
   I did not look for models on which the cut LP is infeasible and M3 is silent.
8. `UnboundedRelaxationTests.swift`, `aModelWhoseRelaxationIsNotUnboundedDoesNotChange`: the search gets
   `presolveRules: Rules.all.subtracting(.integerRows)`; measured strings kept (M3 decides `parity` at the root). (a)
9. Same file, `anUnboundedRelaxationIsDecidedWhereTheSearchForAPointEnds`: the third model's "undecided under a
   node limit" is now asked of a new model `infeasibleBehindAContinuousColumn` (`2x − 2y + s = 1`, s continuous in
   [0, ½]: 2(x − y) in [½, 1] has no whole solution; a row with a continuous column is not M3's), with its premise
   (relaxation unbounded, a ray); one new line says the old third model is now `.infeasible` under the default
   (2x − 2y is even, 1 is odd). (b)
10. Same file, `aLimitOfTheCallerLeavesTheOldAnswer`: `Self.integerInfeasible` → `Self.infeasibleBehindAContinuousColumn`. (b)
11. Same file, `anUnboundedRelaxationWithoutIntegerPointsIsInfeasible`: `later` is the new
    `parityBehindAContinuousColumn` (`2x + 4y + 6w + s = 7`, s in [0, ½], and the free column: an even number in
    [6½, 7] does not exist); one new line says `parityWithAFreeColumn` is `.infeasible` under the default. (b)
    Two new static models in the suite, with doc comments.
12. `NodeLimitBoundaryTests.swift`, `aLimitEqualToTheNodesOfTheSearchGivesTheAnswerOfTheSearch`: the infeasible
    model `2(x₁+x₂+x₃+x₄) = 7` → `3(x₁+x₃) + 5(x₂+x₄) = 7` (3a + 5b = 7 has no solution in whole a, b ≥ 0;
    no common divisor, so the tree proves it, in 3 nodes or more as the test requires). (b)

Left red, not edited: `ZTronLPOptimizerTests/ReviewAUT01Tests.swift`, `theRowThreeModelsAreWhatTheAuthorSays`
(2 issues: line 515 "branch and bound alone does not prove `2x − 2y = 1`", line 520 "the winner is CPSAT").
I cannot keep its purpose: CP-SAT proves the model by dividing the row by its common divisor and rounding
(`CPModel.swift`, line 384), which is M3; a model CP-SAT proves that way is one branch and bound now proves at
its root, and `Automatic()` takes no rules. The new answer is right (2x − 2y is even). The same holds, unseen,
for `automaticProvesWhatCPSATProves` (green: it asks only for `.infeasible` and the members): on its model the
portfolio no longer needs CP-SAT.

## The names that still differ from before step 1

- Core (`logs/core-after-5b.log`: 1217 tests, 136 issues; 85 names against 83): new are my two finding tests
  (`p1sReasonAfterARoundedRowSaysWhatTheActivityIs`, `rowPRE233SaysTheSnapIsTheToleranceInTheRowsUnits`); none gone.
- Branch and bound (`logs/bb-after-5b.log`: 1221 tests, 338 issues against 335 before): new
  `aDeadlineEndsTheSearchWithinAStepAfterCheapSteps` and `theSearchForAPointFindsThePointOfParityModels`: both
  pass when run by filter (`logs/after-5b-rerun-and-finding3.log`), load (load average 25 during the run). Gone:
  `theLastBoundEventIsNotAboveTheAnswersBound` (below). Not in that run: my finding 3 test, written after it.
- Optimizer (`logs/optimizer-after-5b.log`: 80 tests, 9 issues): new `theRowThreeModelsAreWhatTheAuthorSays`, above.

`theSingletonRowAndTheRoundingDoNotTakeTurnsForever`: back to what it was, the same 2 issues at
`ReviewPRE22FindingTests.swift:32` before step 1 and now. It had stopped failing because its first model came
out infeasible by the 1e-9 snap (finding 1).

`theLastBoundEventIsNotAboveTheAnswersBound` (a finding test of MPR-02, not touched): determined by a probe.
On its model (`fixedColumnOfCostFive`, seed 7, `.reduce`) M3 fires once and rounds row 2 from `≤ 54` to `≤ 50`.
Same answer, same 8 nodes, but the bound events are [4.195…, 4.2167, 4.2263, 4.3999999999999995] where without M3
they are [4.195…, 4.2167, 4.2263, 4.3692, 4.4]: the event of 4.4, one unit in the last place above the answer,
is no longer sent on this model. The defect it pins is not repaired; the test lost its model.

## Lint, processes

Lint: no line names a file I touched. No build or test process of mine is left.

## Clocks (UTC)

- PRE-23.4b: 08:20:25 to kit 08:26:27, 6 min 2 s: over the 5, under the 8. The red run took 3 min 7 s
  (08:20:25 to 08:23:32) at a load of 55 falling to 23; the same build later took under a minute.
- PRE-23.5: 08:26:43 to kit 08:29:06, 2 min 23 s.
- PRE-23.5b: first written file 08:29:33 to kit 08:33:09, 3 min 36 s. The three target runs and the probe ran
  after the kit, to 08:38:45 (the branch and bound target 183 s at a load of about 25).

## Not checked in this follow-up

- No release build. No run of the whole package (three targets only). No review, no mutation run.
- The HiGHS reading is of the source, not of a run of HiGHS on the two models of finding 1.
- The snap under tolerances other than the default and 0.02; `feasibility` of 0 (then t = 1e-9, the row's).
- Whether the other users of `integerInfeasible` and `parityWithAFreeColumn` (tests that were not red) still test
  what they were written for now that the default root presolve decides both models.
