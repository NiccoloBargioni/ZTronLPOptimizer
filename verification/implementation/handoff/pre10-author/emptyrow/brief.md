# The empty-row check made stricter (finding G1 of the closing review of PRE-10)

The owner, 2026-12-12, on the closing review's finding G1 and the question "Should I have
the empty-row check made stricter next, with the new failing test as the target?":
**"Yes, make the empty-row check stricter, then PRE-11"**. You are the author of PRE-10;
this is one more fix package. Same rules as before: work only inside
`/private/tmp/claude-501/s/917492272677/scratchpad/pre10/`, never touch
`/Users/admin/Documents/ZTronLPOptimizer`, no network, no downloads, no sub-agents, no git
command that changes anything. Plain sentences in every comment and in the report.

## Where you start

`pkg/Sources` and `pkg/Tests` were replaced by the checkout's as they stand now (your fix
cycle and step 6 are in; a copy of that state is `base3/`). Read first:

- `brief3/closing-review.md`: the closing review; G1 is its first finding.
- `brief3/spec-revision.md`: what the specification says since today (§4.3, revised, and
  §13.17 item 27). It was written before this build; the code follows it.
- `brief3/EmptyRowCheck.lean`: the proof, compiled clean in the repository (read-only).

## The rule to build

Today a row with no column left is let through on a side that misses 0 by at most
`feasibility·(1 + shift(row:side:))`. The new tolerance of a side is

    min( feasibility·(1 + shift),
         max(feasibility, CompiledLP.roundingFloorUnits·ulp(shift)) + rounding of the side )

with `shift = shift(row:side:)` (what was moved into that side) and the rounding of the side
`rlRounding[row]` for the lower side, `ruRounding[row]` for the upper one (the accounted
rounding of that bound). Where the second number is not finite or not a number (a rounding
that is not known, a shift that is not finite) the first stands alone, as today. The
constant is the registered one (`CompiledLP.roundingFloorUnits`, 4): no new literal.

What the proof gives, to cite by name in the doc comments (`EmptyRowCheck.lean`):
`stricter_or_equal` and `never_laxer` (the new tolerance is never above the old one);
`exact_side_passes_if_it_passed_before` (a side that holds in exact arithmetic and passed
before passes); `refused_by_the_new_term_is_missed` (a side the new term refuses is missed
in exact arithmetic by more than its first part); `passed_side_is_missed_by_at_most`;
`perturbed_products` (data whose coefficients and values are each off by a relative u move
the sum of the products by at most (2u + u²) times the sum of their magnitudes: why the
floor of what was moved covers the representation of decimal data).

Only the empty-row check changes: `emptyRowTolerance(row:side:)` and what reads it. **Not**
P1's verdict (`activityVerdictTolerance`), **not** `normalizeBounds`, **not** the singleton
rows, not the engines. Mode `.boundsOnly` checks no empty row and stays so.

## Tests that exist and are your target (do not edit these four)

Red today, to pass unchanged:

- `anEmptyRowMissedByFarMoreThanItsRoundingIsRefused` and
  `theEmptyRowCheckOfExactDataIsNotWiderThanItsRoundingFloor`
  (`Tests/ZTronLPCoreTests/PresolveReviewFindingTests.swift`, the last two);
- `anInfeasibleProblemStaysInfeasibleWithTheSlackRuleAmongTheDefaults`
  (`Tests/ZTronLPSimplexTests/SlackColumnsReviewFindingTests.swift`, the review's G1).

Green today, to stay green unchanged:

- `decimalDataThatHoldsInIntentPassesTheEmptyRowCheck`
  (`Tests/ZTronLPCoreTests/PresolveTests+ReviewGaps.swift`, the last one).

## Tests that pin the old tolerance

Some existing tests hold that a row missed by more than rounding is let through because the
relative tolerance says so. Yours from the fix cycle do
(`aSideMovedByAWideningIsJudgedAtWhatMovedIntoIt` lets a miss of 500 through beside 1e10),
and so does the closing reviewer's gap test `theWideningsOfTwoSlacksOfOneRowAddUp` (in
`PresolveTests+ReviewGaps.swift`). There will be others, older ones included. For each test
that the new rule turns red:

- say what the test holds and why it is red;
- if what it holds is the old tolerance on a row with no column left, bring it up to date
  **so that it still holds what it was written for**: the same mechanism, with a miss that
  the new rule decides the same way for the right reason. A test that told two numbers
  apart must still tell them apart (the gap test must still fail on its mutant
  `brief3/../../review-pre10/group/mutants/widen-second-slack-overwrites.diff`: show that
  run). List every expectation you change with its old and new form. This time you may edit
  tests in any file for this purpose, except the four tests named above;
- if what it holds is something else, do not edit it: report it.

## New tests (in `PresolveTests`, red before where that applies)

1. *Never laxer.* On generated rows (small and large terms, both signs, exact and inexact
   data, with and without a widening) the new tolerance of each side is at most the old
   one, and equal to it where the rounding is not known.
2. *No row that holds is refused.* Generated rows whose columns all leave with a value
   (fixed columns, and slacks widened away), with bounds that hold in exact arithmetic on
   the stored data: build the bounds so that you know they hold (data whose sums are exact,
   or the compensated activity `CompiledLP.compensatedRowActivity(at:)` moved outward by an
   amount you can justify), with products and sums that do round in the presolve's own
   arithmetic. None is refused, for terms from 1e-6 to 1e12. Say how many of them the check
   lets through only because of the accounted rounding or only because of the floor.
3. *What is refused now.* On the same generator, rows missed by a chosen fraction of the
   sum of their magnitudes (1e-15, 1e-13, 1e-11, 1e-9, 1e-8, 1e-7): how many the old rule
   and the new one let through, per fraction. A test pins the two ends (a miss within
   rounding passes both; a miss of 1e-8 of large terms passes the old one and not the new
   one) and the report has the table.
4. *The asymmetry that stays* (a demonstration, passing): the review's model with the miss
   small enough for the collapse of crossed column bounds: without P5 the row ends as a
   singleton row, the bounds of the column cross by less than `feasibility·(1 + the bound)`
   and the presolve lets it through; with P5 the row ends empty and is refused. Give the
   numbers. This is §13.17 item 27 (b), not to be repaired here.

## Measurements for the report

- The review's family (`../review-pre10/group/work/GroupReviewBigRangeTests.swift`, read
  it, copy what you need into your own scratch test): of the problems that went from
  infeasible to optimal (777 of 6,000 by the reviewer's count), how many still do after
  the change, and through which verdict.
- Whole `ZTronLPCoreTests`, `ZTronLPSimplexTests`, `ZTronLPInteriorPointTests` and
  `ZTronLPOptimizerTests` before (state `base3/`, your own run) and after, compared by the
  tests that end red. Use `/private/tmp/claude-501/s/917492272677/scratchpad/tools/red.py
  <log>` for the lists (it joins the two kinds of failure line; one kind alone misses tests
  when parallel output garbles a line). For every test that changes colour: one line saying
  what it is.

## Doc comments

Every sentence about the empty-row tolerance must be true afterwards: `emptyRowTolerance`,
`emptyRowViolation`, `emptyRows`, `rowShift`, `rlWidening`/`ruWidening`,
`shift(row:side:)`, `widen`, `substitute`, the header of `Presolve.swift`, the header of
`PresolveRules+SlackColumns.swift`, and in `Sources/ZTronLPSimplex/Simplex.swift` the doc
of `roundingFloorWarning`, which says presolve accepted the rows it removed "under its own
relative rule, which can be wider than the one written here (tolerance × (1 + t) for a row
it found empty)": find what is true now (which removed rows can still be accepted beyond
the rule written there) and say that. Grep `Sources/` for other sentences.

## What you hand back

`kits3/EMPTYROW/files/`: every file you changed or added, at its path, as it must be in the
checkout. Logs beside it: `red.log` (the three target tests and your new tests on the code
before the change, or on a stub that returns the old tolerance), `green.log`
(`swift test --filter ZTronLPCoreTests.PresolveTests`), `findings-after.log`
(`PresolveReviewFindingTests` and `SlackColumnsReviewFindingTests`: which pass now),
`before/`, `after/` with the suite logs and red lists, the mutant run of the gap test.
Write no report file: your final message is the report. It starts with "Not as the brief
asks" (everything that deviates, or "nothing"), then what you built, each test you changed
with old and new expectation, the tables, what you measured, what you did not check.

Aim for 12 minutes of building and testing; the four suites take about 5 more. Stop at 25
minutes and report what stands.
