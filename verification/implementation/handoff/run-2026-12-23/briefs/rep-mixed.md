# Brief: "optimal" at a point whole units beyond a side of a row that has a continuous column (high, in the default search)

Read `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/RULES-repair.md` first: it is
part of this brief, its last section "Proof against regression" included. Where it
describes PKG, read instead: PKG is the repository's state at the minute you were started
(`S/base` = PKG then).

- PKG, S, the lock name and the clock time to hand back by are in the message that started
  you.
- **Time (the owner's word: a pass must not run for hours): hand back by that clock time
  with whatever is finished.** Read the clock with `date -u`. At most 5 builds, and one
  more for the proof run of the rules.
- **Every `swift` command goes between
  `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/build_lock.sh take <name>`
  and `… release <name>`** (take waits up to 9 minutes and prints `WAIT`: call it again;
  Bash timeout 600000; release at once; nothing of yours compiles or tests after the
  release; debug builds only; filters only, never a whole test target unless this brief
  names it). HiGHS (`/opt/homebrew/bin/highs`) only after `cd` into `S/authors/scratch`.
  No sub-agents. No downloads; never call `lean`, `lake` or `elan` (the session compiles
  a Lean file you write into `S/lean`; no Mathlib).

## Read first

`R/SPECIFICATION-v0.2.md` §13.17 item 91 whole (the repair of the same failure on rows of
integer columns alone, built on 2026-12-24: `Sources/ZTronLPBranchAndBound/IntegerRows.swift`,
`FinalCheck.isTakenByTheSearch`, `TreeSearch.integerRowRefusal`), and items 80 (f) and 88
(why the search takes a leaf's point by the checker's rule at all:
`TreeSearch.takenAsTheFinalCheckDoes`); that repair's report
`R/verification/implementation/handoff/run-2026-12-23/rep-whole/REPORT.md`; the Lean
headers of `R/verification/lean/WholeRows.lean` and `WiderRule.lean`.

## The finding

`WholeRowsRepairFindingTests/onSeededMixedRowsTheSearchFindsTheOptimum` (6 cases, red;
`Tests/ZTronLPBranchAndBoundTests/WholeRowsRepairTests.swift`, the family
`MixedRowModel.seeded`, judged by `enumerated()` in exact arithmetic). A row of large
whole numbers with one continuous column of a small range. Of 200 seeded models 25 are
wrong at one thread, 33 with `presolve: .reduce`; 23 of the 25 are `.optimal` at a point
whose whole values are 0.5 to 31 units beyond the side although the continuous column has
not the room for it. **HiGHS is no measure here**: on 22 of those 33 it says a value
beyond the optimum too, at a point such as 3.99999996 that it takes for whole. The exact
enumeration is the judge.

What is known from the integer rows: a node LP holds the scaled row to about 1e-7 of its
largest coefficient, its point has integer columns a few 1e-8 off whole numbers, the
rounded point misses the row by whole units, the rule for incumbents refuses it, and
`takenAsTheFinalCheckDoes` takes it by the checker's rule, which allows 1e-6 of the side:
hundreds of units. For a row with a continuous column that fallback was left as it was.

## Establish first, with the events of three of the wrong models

Which path takes the wrong point (the leaf's rounded point through
`takenAsTheFinalCheckDoes`, the whole solve of the node, the second search of
`nothingBetterPassesTheFinalCheck`, a heuristic)? What does the node's whole solve
(`expandSolvedWhole`, `solveWhole`) answer with the integer columns at the rounded values,
and why does it not say that the continuous column has no room: because the engine reads
the row at the scale of its largest coefficient? Print the numbers.

## What the repair must reach

**A whole value carries no error of an LP solve.** With the integer columns of a row at a
point's whole values, their part of the activity is known (exactly, for whole coefficients
below 2⁵³: `IntegerRow.rounding`), and what is left is a row in the continuous columns
alone. The checker's wide allowance may forgive a miss only as far as those columns can
explain it:

- **No completion, no point.** Where the least that the continuous columns can add to the
  activity inside their bounds (as the rule for incumbents reads a bound) still leaves the
  row beyond its side by more than the rule for incumbents allows there, no values of the
  continuous columns make a point of the model out of these whole values: the search does
  not take the point by any path, and the leaf is closed, drawn in or split as
  `TreeSearch.integerRowRefusal` does for a row of integer columns (that function with
  the continuous terms at their corner is the natural form; a row of integer columns
  alone is then the case without continuous terms). The search ends with a proof, as in
  item 91.
- **Where a continuous column has no bound on the helping side, or the completion
  exists, nothing changes**: the owner's rule is that a defense must not refuse a healthy
  case. A leaf point that misses a row by what the engine left in the continuous columns
  is still taken as items 80 (f) and 88 built it.
- If you find that the node's whole solve would decide these leaves by itself when the
  fixed integer columns are taken out of the rows first (their terms moved into the
  sides, so that the engine reads the row at the scale of what is left), say so with the
  numbers and build it only if the first point is done and a build is left; it is the
  better repair of the healthy case too (a point that holds the row to 1e-7 instead of
  one that the checker forgives), and it may be a pass of its own.

Mathematics that is no standard theorem gets its Lean proof first
(`S/lean/MixedRows.lean`, exact arithmetic over Rat, building on W1 to W5 of
`WholeRows.lean`: the box of the continuous columns, the corner, why a point beyond the
corner's activity stays beyond; a header that says what is proven, what is refuted and
where the claims stop).

## What it must reach in numbers

- The finding test green in all 6 cases; your own seeded test on 600 models of the family
  with other seeds (one continuous column and two; ranges from 0.1 to 1e4; a continuous
  column without an upper bound in a third of them, where nothing may change): none
  wrong against the enumeration, through the search alone (both node engines, one and
  three threads, `.reduce`) and through `Automatic()`.
- Look at these red tests of older reviews and say for each whether your repair turns it
  green, and why not if not (do not edit them):
  `ReviewPRE23SearchTests/aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModel…`,
  `ReviewUNB01GroupTests/withCutsAPointNear1e15DoesNotMakeAnOrdinaryModelWithoutInteger…`.
- The cost: nodes before and after on the family and on the 600 whole-row models of this
  morning's pass (`onSeededWholeRowsTheSearchFindsTheEnumeratedOptimum`).

## What must not move

- `WholeNumbersRowFindingTests`, `WholeRowsRepairTests`, `WholeRowsRuleTests`,
  `WholeRowsRepairAutomaticTests`: green stays green.
- Before and after, your own lists, each in its own hold:
  `swift test --skip-build --filter 'WholeNumbersRow|WholeRowsRepair|WholeRowsRule|SearchRepair|WiderRule|FinalCheck|IncumbentRule|IncumbentObjective|PointRules|ReviewTRE02Group|ReviewDEF04|LargeIntegerBounds|OneModel|ReviewAUT01|ReviewUNB01|ReviewPRE23'`
  and the whole branch-and-bound target once at the end (`--filter 'ZTronLPBranchAndBoundTests\.'`,
  in two holds if one would pass 20 minutes) against
  `R/verification/implementation/handoff/run-2026-12-23/rep-whole-filter-in-checkout-names.txt`
  for the filter and the list the session names in its message for the whole target.
- The corpus, each alone in its own hold: `ZTronLPIntegrationTests` filters
  `miplib3OptimaHoldOnTheReducedProblem`, `miplib3WithCutsPrimalNodes`,
  `miplib3WithCutsDualNodes`.
- The checker's function and the final gate `FinalCheck.refusal` are not changed. No
  change outside `Sources/ZTronLPBranchAndBound`. No public declaration added, renamed or
  removed. Another pass changes `IntegerRow.reading` in these days (how a side is read):
  do not change that function; call it.

## Final message (at most 40 lines)

Your exact model id first; the mechanism with the numbers of three models; the repair with
file and line ranges; PROOF as the rules ask; the counts on the family before and after;
the two older tests; the cost; the kit (`S/kits/REP-final`, made with `snap.sh`); every
test red now that was green before; the Lean file and its theorems; what you did not
check; decisions taken alone.
