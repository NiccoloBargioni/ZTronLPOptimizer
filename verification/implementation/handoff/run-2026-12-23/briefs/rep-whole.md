# Brief: the default search answers `.optimal` at a point whole units beyond a side (critical)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief. Where it describes PKG, read instead: PKG is the repository's state at
the minute you were started (`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds in all.
  Part 1 below, green and in a kit, is a good hand-back; say what of parts 2 and 3 is left.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  your Lean file; write it so that it needs no Mathlib, as the files in
  `R/verification/lean/` do).

## The finding (red in the checkout since 06:04 UTC today)

`Tests/ZTronLPBranchAndBoundTests/WholeNumbersRowFindingTests.swift` (the session's file: do
not edit it; it goes green by the code) and
`Tests/ZTronLPOptimizerTests/ReviewAUT01Tests.swift`, test
`automaticHasOneAnswerOnARowOfLargeWholeNumbers`.

max 8x + 2y + 3z over integers 0…4 under `70000005x + 80000002y + 50000005z ≤ 330000024`.
Enumeration: 32 at (4, 0, 0). HiGHS 1.16.1, presolve on and off: 32. CP-SAT: 32. The search
(`BranchAndBound(engine: Simplex(.primal))` and `.dual`, 1 and 3 threads, deterministic or
not, every default): **`.optimal` 35 at (4, 0, 1), whose activity is 330000025.**
`Automatic()` at 2 threads has both answers by its race. On 150 seeded three-column models
with coefficients of 1e7 to 1e9, 34 are answered beyond the side (by 1 to 5 units).

| test | today |
|---|---|
| `theSearchReturnsNoPointBeyondAWholeSide(_:)` | red, 6 of 6 solves say 35 |
| `onSeededRowsOfLargeWholeNumbersTheSearchFindsTheEnumeratedOptimum` | red, 34 of 150 |
| `theRuleForIncumbentsTakesNoPointAUnitBeyondAWholeSide(_:)` | red (coefficients of 1e11 to 1e12: the rule for incumbents admits (4, 0, 1) itself) |
| `theSearchReturnsNoPointBeyondAWholeSideOfAMixedRow(_:)` | **green** before any repair: a guard, keep it green |
| `ReviewAUT01FindingTests/automaticHasOneAnswerOnARowOfLargeWholeNumbers` | red |

HiGHS's picks, all run by the session (`R/verification/implementation/handoff/run-2026-12-23/whole-rows/`,
`.lp` files): the model 32; with a continuous column in the row 32; with fractional
coefficients 32; with coefficients of 1e12 32; and on eleven one-column models `a·z ≤ b`
with its default presolve **HiGHS takes the whole point exactly where it misses the row by
no more than 1e-6, in the row's own units**: `1000z ≤ 3999.99992` → 3 (z = 4 misses by
8e-5), `1000z ≤ 3999.9999995` → 4, `z ≤ 3.9999995` → 4, `z ≤ 3.999998` → 3,
`1000000z ≤ 3999999.5` → 3, `37.3z ≤ 149.19999` → 3, `37.3z ≤ 149.199999` → 4,
`50000005z ≤ 200000019` → 3, `… ≤ 200000019.99999` → 3, `… ≤ 200000019.9999995` → 4.
(Without its presolve HiGHS returns the LP's own 3.99999998 on three of them: not a pick
to follow.) The owner's rule: HiGHS is the reference where a pick is open, "we make the
same pick".

## The mechanism as the session reads it (confirm it with the events before you change code)

A node LP holds a row in the row's own scale: 1e-7 of a coefficient of 8e7 is 8 units. With
x = 4 the LP has z = 50000004/50000005 = 1 − 2e-8, integral within the tolerance; rounded,
(4, 0, 1) misses the side by 1, and `IncumbentRule.admits` refuses it (it allows
1e-7 + 2.2e-12 of the terms = 7e-4). The search branches on z and x until nothing is off its
integer; the leaf's LP still "has" (4, 0, 1); `expandSolvedWhole`, then
`TreeSearch.leftUnresolved` → `takenAsTheFinalCheckDoes`, and
`FinalCheck.isAcceptedByTheChecker` passes the point: the checker's rule allows
1e-6 · max(1, |side|) = 330 units. The point becomes the incumbent, and nothing later
objects (`BranchAndBound.nothingBetterPassesTheFinalCheck` reads the same rule, and
`FinalCheck.widened` moves that side out by 330).

With coefficients of 1e12 the first rule fails by itself: `IncumbentRule.roundoff`, 1e4
units in the last place of the terms, is 7 units at terms of 3.3e12, although every term is
a whole number that a double holds exactly.

## The reading that decides (the session's; build this)

The checker's relative allowance and the 1e4 units in the last place stand for errors a
point can carry: an engine meets a scaled row within its tolerance, and the continuous
values of a point come out of an LP solve. **A whole value carries no such error.** On a
row all of whose columns are integer columns (an integer row), the activity of a point
with whole values is known up to the rounding of one sum, and a miss beyond that is a miss
of the model. So:

1. **Soundness (must).** On an integer row the search takes no point beyond what the rule
   for incumbents allows there, by no path: not `takenAsTheFinalCheckDoes`, not the second
   search's verdict, not `widened` (an integer row's side moves out by no more than the
   rule lets a whole point miss it), not `provesNoAcceptedPoint`. Go through every use of
   `isAcceptedByTheChecker` and of `widened` in `Sources/ZTronLPBranchAndBound` and say for
   each what it reads now. The checker's function itself (`isAcceptedByTheChecker`, the
   rule of `Scripts/miplib/check_solution.py`) and the final gate `FinalCheck.refusal`
   stay as they are: they are the defense at the end, wider on purpose. Rows with a
   continuous column keep today's behaviour (the guard test is green today; say what you
   measured on seeded mixed rows, see below).
2. **The rule's own allowance on an integer row (must).** There the allowance for rounding
   is what the sum can round by (a bound in the number of terms and the size of the terms,
   your choice with its proof), not 1e4 units in the last place: a point one unit beyond a
   side of whole numbers that a double holds exactly is refused. The absolute part
   (`feasibility` · min(1, largest coefficient)) stays as it is: whether it should be
   HiGHS's 1e-6 on such rows is a separate decision and not this pass.
3. **The proof (must for a green test).** The search must end `.optimal` 32 on the model,
   not with an unresolved leaf. A leaf with nothing off its integer whose point an integer
   row refuses still has columns to split (an integer column whose bounds at the node are
   not one value: split at the point's value); and a leaf in which every column of the
   refusing integer row is fixed holds no point of the model, since its one activity is
   refused: it is closed as empty. With `nodePropagation` or `dualProofs` on, the sixth
   pass's `searchedAgain` goes before that closing: a box that a pooled row narrowed is not
   the node's box. Say what the extra nodes cost on your sets, and bound the depth in
   words (each split takes a value from one column's range).

**Lean first** (the owner's rule), in `S/lean/WholeRows.lean`, exact arithmetic over Rat,
no Mathlib, with a header that says what is proven, what is refuted and where the claims
stop: at least (i) what is taken on an integer row is a point of the problem with that
row's side moved out by the rule's allowance, so the second search's bound holds for all
of them (the place of `WiderRule.lean`, `accepted_iff_in_the_widened`); (ii) a box in which
every column of a row is fixed has one activity, and where the rule refuses it no point of
the box is taken; (iii) refuted, with the numbers of the finding: the checker's allowance
is no account of a whole point's error (330000025 against 330000024). `IntegerRows.lean`,
`WholeSides.lean` and `WiderRule.lean` are there to build on.

## Measure and say

- 600 seeded models of your own against enumeration: three to five integer columns, one or
  two rows, coefficients from 1 to 1e12 (whole, and with fractions), sides whole and not,
  `≤`, `≥` and `=`; through the search alone (both engines, 1 and 3 threads), through
  `presolve: .reduce`, and through `Automatic()` at 1 and 2 threads. Every disagreement
  with the enumeration after your repair is a finding with a failing test (RULES: no
  repair unless it blocks yours), with HiGHS's answer beside it.
- 200 seeded models with one continuous column in such a row (coefficient 1 and 1e7, with
  and without room): where the search's answer is not the optimum of the model in exact
  arithmetic, say what HiGHS answers. A wrong answer there is a finding with a test, not
  this pass's repair, unless your soundness rule covers it without a new decision.
- How many points the search took by the checker's rule on integer rows before your
  change, on the tests of the filter below (the record of defenses, `.pointRulesDisagreed`),
  and what each such model answers now. A model whose answer moves is listed with the
  enumeration's or HiGHS's answer.

## What must not move

- Before and after, your own lists:
  `swift test --skip-build --filter 'SearchRepair|WiderRule|FinalCheck|IncumbentRule|IncumbentObjective|PointRules|ReviewTRE02Group|ReviewDEF04|LargeIntegerBounds|OneModel|ReviewAUT01'`.
  Every name new or gone is yours to explain. Several tests pin what the checker's rule
  took at a leaf (the fourth to sixth passes: `R/SPECIFICATION-v0.2.md` §13.17 items 88 to
  90): where such a pin is on a row with a continuous column it must not move; where it is
  on an integer row and its point is beyond the rule, the test is left as written and gets
  a green twin, and the report says which reading it asked for.
- Two tests are red today for another reason and may change their words, not their
  colour: `AutomaticBesideBranchAndBoundFindingTests` and
  `ReviewAUT01FindingTests/branchAndBoundAloneHasOneAnswerOnASideReadInTwoWays` ask for
  HiGHS's 10 on `37.3x + 37.3y = 186.5 − 1e-6`, which is the separate decision of point 2.
  After your repair the search alone should have one answer there: give the second a green
  twin that asks for one answer, whatever it is, and say what it is.
- The corpus once at the end, each alone in its own hold:
  `ZTronLPIntegrationTests` filters `miplib3OptimaHoldOnTheReducedProblem`,
  `miplib3WithCutsPrimalNodes`, `miplib3WithCutsDualNodes` (1.5 to 4 minutes each).
- No public declaration added, renamed or removed. Do not change `Sources/ZTronLPCPSAT`,
  `Sources/ZTronLPOptimizer`, `Sources/ZTronLPSimplex` or `Sources/ZTronLPCore`. If the
  repair cannot be made without one of them, stop and say why.

## Final message (at most 40 lines)

Your exact model id first; the mechanism with the events that confirm it; the repair with
file and line ranges, and each use of `isAcceptedByTheChecker` and `widened` with what it
reads now; red to green by test name; the three measurements; what it costs; the kit
(`S/kits/REP-final`, made with `snap.sh`; `S/kits/REP-part1` earlier if part 1 is green
before the rest); every test red now that was green before, with its twin; the Lean file
and its theorems; what you did not check; decisions taken alone.
