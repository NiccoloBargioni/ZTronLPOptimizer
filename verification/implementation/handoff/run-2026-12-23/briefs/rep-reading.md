# Brief: how a side is read on a row of integer columns: one function in three places (a high finding of tonight's repair, rule M3, and item 62 (l))

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds in all.
  Finding 1 green in the search and in CP-SAT together, in a kit, is a good hand-back; say
  what of the rest is left.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 91 whole ((d) to (h) are the repair of this morning
and what it left open) and item 62 (a), (l), (m); the repair's report
`R/verification/implementation/handoff/run-2026-12-23/rep-whole/REPORT.md`; the code:
`Sources/ZTronLPBranchAndBound/IntegerRows.swift` (`IntegerRow.reading`),
`Sources/ZTronLPCPSAT/CPModel.swift` (`sideAllowance`, `wholeSide`),
`Sources/ZTronLPCore/Model/PresolveRules+MILP.swift` (`integerRows()`, rule M3:
`integerRowsSnap`, `integerRowsCount`); the Lean headers of
`R/verification/lean/WholeSides.lean`, `WholeRows.lean` (W9), `IntegerRows.lean`.

## The state

Three places read the side of a row all of whose columns are integer columns, and since
this morning two of them use one formula: the search (`IntegerRow.reading`) and CP-SAT
(`CPModel.sideAllowance`): max(f, min(f + 2.2e-12·|activity|, 1e-6 of the row's unit)), with
f = 1e-7 · min(1, largest coefficient). Rule M3 of the presolve has its own snap. What is
wrong with that, each with its failing test:

1. **High, brought by this morning's repair:**
   `WholeRowsRepairFindingTests/aSideThatWasComputedAtALargerSizeKeepsItsPoints`. A side
   that was computed, 0.57·10¹¹ = 56999999999.99999, is one unit in the last place below
   5.7·10¹⁰, and that unit is 7.6e-6 there, more than the formula's 1e-6: the point
   x + y = 5700 of 10⁷x + 10⁷y ≤ 0.57·10¹¹ is refused, and the search goes through 5,701
   points one after another. From 2³³ on every computed side is in that case.
2. `ReviewPRE23SearchFindingTests/aBoundOffAMultipleByLessThanTheSearchAdmitsIsNotInfeasible`
   (in `Tests/ZTronLPBranchAndBoundTests/ReviewPRE23SearchTests.swift`): x + y = 10⁸ − 5e-7 is
   taken at 10⁸ by the search and by CP-SAT, and rule M3 says infeasible.
3. **Item 62 (l), decided by the session and not built: the absolute part is HiGHS's, 1e-6,
   not 1e-7.** HiGHS 1.16.1 with its default presolve takes a whole point of such a row
   exactly where it misses the side by no more than 1e-6 in the row's own units, whatever
   the size of the coefficients. Measured on these one-column models, z whole in [0, 4],
   maximise z (the files are `p1.lp` to `p10.lp` and `p3b.lp` in
   `R/verification/implementation/handoff/run-2026-12-23/whole-rows/`; run them again in
   your scratch folder, the table is the session's reading of its runs):

   | row | HiGHS | miss of z = 4 |
   |---|---|---|
   | `z ≤ 3.9999995` | 4 | 5e-7 |
   | `z ≤ 3.999998` | 3 | 2e-6 |
   | `z ≤ 3.99999` | 3 | 1e-5 |
   | `1000z ≤ 3999.9999995` | 4 | 5e-7 |
   | `1000z ≤ 3999.99992` | 3 | 8e-5 |
   | `1000000z ≤ 3999999.5` | 3 | 0.5 |
   | `37.3z ≤ 149.199999` | 4 | 1e-6 |
   | `37.3z ≤ 149.19999` | 3 | 1e-5 |
   | `50000005z ≤ 200000019.9999995` | 4 | 5e-7 |
   | `50000005z ≤ 200000019.99999` | 3 | 1e-5 |
   | `50000005z ≤ 200000019` | 3 | 1 |

   (Without its presolve HiGHS returns the LP's own 3.9999997319 on three of them, which it
   takes for whole: that is no pick to follow.) Today the search, CP-SAT and M3 say 3 on
   rows 1, 4 and 9, and on row 7 CP-SAT reads the scaled side: say what each says before you
   change anything. Since this morning a whole point that misses such a row by more than
   1e-7 and no more than 1e-6 is refused by all three, where before the search took it
   through the checker's rule: five older tests that ask for it are red (item 91 (f)).

## What to build

**One function for the reading, used by the search, by CP-SAT and by rule M3**, in the
units of the row as given, that says how far beyond a side a whole activity may lie and
still count as on it:

- **the absolute part is the integrality tolerance, 1e-6, in the model's units and in the
  row's own** (times min(1, largest coefficient), as the rule for incumbents has its
  tolerance: a row of small coefficients is read in its own units; that is stricter than
  HiGHS on such rows on purpose and stays);
- **a computed side keeps its points at every size**: where two units in the last place of
  the side are more than that, they are the allowance (the owner's rule: a defense must
  not refuse a healthy case; weaken by the measured error, and the error of a side that was
  typed or computed is its own last place);
- **it stays below one step of the row** (half a step at most: the step is the largest
  number that every coefficient is a whole multiple of, `IntegerRow.step`, M3's g), so a
  side that is a whole multiple of the step is read as itself, whatever its size: the
  critical finding of item 91 stays repaired, and `WholeSides.lean`'s `a_whole_side_stays`
  keeps its hypothesis. From the size on where two units in the last place of the side
  reach half a step there is nothing to forgive: say what the three places do there, and
  make them do the same.

The target `ZTronLPCPSAT` does not depend on `ZTronLPBranchAndBound`, and Core on neither:
put the function where all three can call it (Core), or keep three copies with one test
that compares them on a grid of rows, sides and activities to the last place
(`theTwoReadingsOfASideAreOneFormula` does that for two today). Say which and why.

Mathematics first, in `S/lean/SideReading.lean` (exact arithmetic over Rat; a header that
says what is proven, what is refuted and where the claims stop): the reading is below one
step; a whole side stays; a side within two units of its last place of a multiple of the
step is read as that multiple; the reading does not fall where the activity grows, and
grows by less than the activity does (what `IntegerRow.refusesEveryPoint` and
`refusesEveryActivity` rest on: W3, W8, W9 of `WholeRows.lean`; say which of their
hypotheses the new reading must meet and show that it does); every point within the
reading passes the rule for incumbents and the other way about (`WholeSides.lean`).

## What it must reach

- Tests 1 and 2 green; the table above as a test of your own, through the search alone
  (both node engines, `.boundsOnly` and `.reduce`, M3 on and off), and through
  `Automatic()` at one and at two threads: HiGHS's column, every time.
- `ReviewAUT01FindingTests` (the facade's "one model, two answers" tests): say for each
  what it does before and after; none may go from green to red.
- The five tests of item 91 (f): say which go green again, and for each that stays red,
  why its model is not HiGHS's pick either.
- Every pinned answer that moves: the model, the old and the new answer, HiGHS's beside it.

## What must not move

- `WholeNumbersRowFindingTests` (4 green) and the green tests of `WholeRowsRepairTests`,
  `WholeRowsRuleTests`, `WholeRowsRepairAutomaticTests`; the two seeded sets of this
  morning's pass (`onSeededWholeRowsTheSearchFindsTheEnumeratedOptimum`, 6 cases, and
  `onSeededWholeRowsTheDefaultFindsTheEnumeratedOptimum`): none wrong.
- Before and after, your own lists, each in its own hold:
  `swift test --skip-build --filter 'WholeNumbersRow|WholeRowsRepair|WholeRowsRule|ReviewPRE23|IntegerRows|WholeSides|ReviewAUT01|OneModel|SearchRepair|WiderRule|FinalCheck|IncumbentRule|PointRules|LargeIntegerBounds'`
  and the CP-SAT target whole (`--filter 'ZTronLPCPSATTests\.'`, if it ends within 20
  minutes; in two parts else). Every name new or gone is yours to explain; a test that
  reads a clock is rerun alone before it is counted.
- The corpus once at the end, each alone in its own hold: `ZTronLPIntegrationTests`
  filters `miplib3OptimaHoldOnTheReducedProblem`, `miplib3WithCutsDualNodes`.
- Rows with a continuous column: nothing changes for them (`onSeededMixedRowsTheSearchFindsTheOptimum`
  stays as it is: another pass). The checker's function and the final gate
  `FinalCheck.refusal` are not changed. No public declaration added, renamed or removed.
- The tolerance `primalFeasibility` itself and what a row with a continuous column is held
  to are not this pass's.

## Final message (at most 40 lines)

Your exact model id first; the function, where it lives and why; per finding red to green
by test name; the table, as each of the three places answered before and after; every
pinned answer that moved, with HiGHS's; the five tests of item 91 (f); the kit
(`S/kits/REP-final`, made with `snap.sh`; `S/kits/REP-1` earlier if finding 1 is green
before the rest); every test red now that was green before; the Lean file and its
theorems; what you did not check; decisions taken alone.
