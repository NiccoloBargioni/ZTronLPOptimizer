# Closing review of group PRE-14: duplicate rows, the merge and its postsolve (presolve rule P7)

You are the reviewer the row names for this group (Fable 5.2 at xhigh effort; the whole
group: steps PRE-14.1 to PRE-14.6). The package is a linear and mixed-integer solver in
Swift 6 with Swift Testing. Rule P7 of the presolve merges a row that is a multiple of an
earlier row (`a_k = λ·a_i`) into it: the earlier row takes the tighter end on each side and
the multiple leaves; the postsolve gives the removed row its dual and its basis status.
With step 6, applied today, the rule is **among the default rules**
(`Presolve.Options.Rules.all`): it runs on every solve that presolves in mode `.full`.

- **PRE-14.1** `mergedRange(kept:removed:ratio:movedOut:)`: the ends the kept row takes.
- **PRE-14.2** `duplicateRows()`: the merge test (`mergeResiduals`), the move of crossed
  ends, the verdict, the merge; the step `.duplicateRow`.
- **PRE-14.3**, **PRE-14.4** the dual and the basis of the removed row in the postsolve.
- **PRE-14.5** several multiples of one row, one after another.
- **PRE-14.6** the rule joins `.all`; the older tests that pinned the rules without it.

Steps 1 to 5 were each reviewed on their own on 2026-12-13 (`step-reviews/PRE-14.k/report.md`).
Two of their findings held step 6 back and were **repaired today by the session, on the
owner's word**; the rehearsal of step 6 then found a third defect of the same move, repaired
too. **No one has reviewed these repairs**: they are `repair.diff` (the rule's file before
the first and after the last), four changes to the rule (below). **This review is of the
group as a whole, of step 6, and above all of the repairs.**

Step **PRE-17.1** (the order of a pass, §7.4) is applied in `pkg/` as well, because it
decides which rule meets a pair of rows first: `runPasses()` now runs P7 after the empty
rows and columns and before P8 (`step17.1.diff`). It is not of this group; what it does to
this group's rule is yours to judge.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre14/review/group`.

- `pkg/` is a full copy of the package with the whole group applied, built once with its
  tests. Build, run, change and break it as you like; run **one swift command at a time**,
  and prefer a test you write to a mutant you build.
  `swift test --filter ZTronLPCoreTests.PresolveTests` runs the presolve suite (253 tests, it
  passes). The copy is not built yet: the first build is a full one (about 100 s), and
  two other builds run on this machine beside you. `pkg/.corpora` is a link to the
  project's corpus files (netlib, MIPLIB 3, SATLIB): read them, never write there.
  Suites that are red on purpose (open findings kept as failing tests) are listed in
  `logs/whole-with-the-group.red.txt`, the names red in the whole suite on this state. The
  whole suite takes five to seven minutes: run a filter.
- `spec.md`: rule P7 of the design (§7.2, with "Where the ends cross" as revised today),
  §7.4 to §7.6, the rows of PRE-14 as they stand, items 33 and 34 of the open questions.
- `notes.md`: the notes on the detection, the merge and today's repair.
- `repair.diff`: today's repairs of the rule (sources). `step6.diff`: step 6 with the
  session's additions (sources and tests). `step17.1.diff`: step PRE-17.1. `repair/`: the
  exact arithmetic (`exact-crossed-ends.py`, `exact-moved-end.py`, their `.out.txt`), what
  HiGHS does (`parallel-rows-in-highs.md`), the runs (`table.tsv`), the seven solves on
  ten models before the first repair (`engine-probe-*.txt`), the tests of the third
  defect red (`red-before.log`), the handoff note (`README.md`).
- `DuplicateRowsMerge.lean`, `DuplicateRowsCrossedEnds.lean`, `DuplicateRowsMovedEnd.lean`,
  `DuplicateRows.lean`: the proofs the group rests on, over the rationals (core Lean 4 at
  `/opt/homebrew/bin/lean`, no Mathlib).
- `step-reviews/`: the five step reviews with their findings and gap tests.
- `author-step6.md`: what the author of step 6 changed, and what the session added.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## The rule as repaired today

1. A near multiple that is not a rounded multiple is merged where `2·E` is within the
   removed row's removal tolerance (E is the deviation over the working box), and each end
   it gives is moved out by `E/|λ|`, rounded outward, so that the removed row implies it.
2. Ends that cross by a gap g are moved onto the kept row's end only where g is within
   `removalTolerance(row: kept)` and `|λ|·g` (plus `2·E` for a near multiple) within
   `removalTolerance(row: removed)`.
   The moved end keeps the rounding number of the removed row's own end
   (`mergedEndRounding(bound:ratio:record:)`); the gap is not added to it. (As built in
   step 2 the gap was added; a rule that reads an end outward by its rounding number,
   the singleton-row rule, then gave the column the room of a second gap, and
   `x + y = 1` with `x + y = 1 + 9e-8` came back at 1 − 9e-8. HiGHS answers x = 1, y = 0.)
3. The run is infeasible only where g is beyond
   `max(rowMagnitudeTolerance(kept), rowMagnitudeTolerance(removed)/|λ|)` by more than what
   the crossed ends carry (E/|λ| of a rounded multiple, finite; the ends' rounding numbers).
4. Otherwise both rows are left for the rules and the solve that follow.

## Known already — do not spend your time finding these again

Each is on file and is the owner's to decide. Judge whether the description and the test are
right and what else follows; do not re-derive them.

1. Open findings of the group, red on purpose: `PRE141FindingTests` (the flag of a moved
   end), `PRE143ReviewFindingTests`, `PRE144FindingTests`, `PRE14FindingTests` (a rounded
   multiple far out, open question 33; what substituted columns moved into the removed
   row's end; the rounding number of a merged end below the normal range; the reason text
   of the activity test on a merged row), and those of the detection (`PRE13…`).
2. Found during the repair, red on purpose (`DuplicateRowsCrossedEndsEngineFindingTests`):
   the branch and bound ends the chain model with a numerical failure with the rules as
   they were before P7; with presolve `1000x + 1000y ≥ 9e-5`, `x + y ≤ 0` comes back at
   `x + y = 0` (a row with one column read in the column's units: another rule).
3. Not closed: a chain whose first merge is a **rounded** multiple with a column without a
   bound still gets the rule's verdict from the kept row's end. No model was built. If you
   can build one with a point that satisfies every row, it is a finding.
4. Where the rule is not what HiGHS does (`repair/parallel-rows-in-highs.md`, last
   section): the session's choices. Judge them; they are not defects by themselves.
5. Since step PRE-17.1 two rows of one column that stand at the start of a pass go to the
   singleton-row rule, which reads a row against a bound as HiGHS does (the column takes
   the row's value; `RowAgainstABoundTests`, `CrossedBoundsRuleTests`). A pair that comes
   to be within a pass (after P4, P5 or P6 took a column) is P7's at the end of that
   pass, and P7 keeps the first row's end. Measured on one model
   (`PRE16NoteTests.thePointOutsideItsBoundsByRuleSet`: x1 = 1 with P7, 1 + 1e-8
   without; both within 1e-8 of every row and bound). Whether the two readings can
   differ by more than the tolerance is yours to judge (item 1 below).
6. The largest distance of a merged point from the removed row of a near multiple was
   measured at 1.002 removal tolerances (the outward roundings of the end times |λ|).

## What to judge

1. **The repair** (`repair.diff`), hardest. Try to make the rule (a) call a model
   infeasible that has a point within the feasibility tolerance of every row and bound;
   (b) return a reduced problem whose points break a row of the model by more than the
   tolerance; (c) return "reduced" or "solved" for a model the engines call infeasible
   without presolve, where the rule's own move or merge made it so. Both orders of the two
   rows; λ negative; λ far from 1 in both directions; range rows with both ends finite and
   both ends crossing; an equality against a range; three and more rows in one bucket with
   a near multiple first, in the middle, last; a near multiple of a near multiple; ends
   with large magnitudes (the verdict tolerance is 1e-7 times the largest bound of the
   row); columns with one infinite bound (E infinite); a row that substitutions have
   shifted (`rowShift`, the rounding numbers). Is `mergedEndRounding` still the right
   number for an end that was moved out? Is the verdict's `carried` what the proof asks
   for? Does a pair that is left in every pass cost anything but time? (d) The moved
   end's rounding number: does any reader of an end (the activity test, the redundant and
   forcing rows, the singleton rows, the slack and free column rules, the postsolve) need
   the gap there, so that without it a verdict comes too early or a dual goes to the
   wrong row? (e) The order of step PRE-17.1: P7 now meets rows that P2 has relaxed, P5
   has widened and P6 has used; does any of the group's claims rest on P7 running first?
2. **The rule on every solve.** No caller names the rule any more. Run the engines with
   their default options on problems that hold duplicate rows and compare with the same
   solve under `Presolve.Options(rules: .all.subtracting(.duplicateRows))` and with
   presolve off: `Simplex` (both methods), `InteriorPoint`, `BranchAndBound` (which
   presolves its root in mode `.boundsOnly`: confirm the rule cannot fire there, and what
   happens to duplicate rows with integer columns in a `.full` presolve). Status,
   objective, the point's violation on the problem as given, duals and basis where the
   engine returns them. Use the planted family (`duplicateInstance` in `PresolveTests`),
   the netlib fixtures (`NetlibFixtures`: does any instance hold duplicate rows, and is
   each answer the pinned one with the rule on?), and small problems of your own. Look for
   a wrong answer first; then for a solve that now solves again without presolve or warns
   where it did not, and count them.
3. **The postsolve through the repair.** The dual and the basis status of a removed row
   whose end was moved onto the kept row's end, and of one whose end was moved out by its
   deviation (the removed row is then not active where the merged row is): are the duals
   feasible and complementary to the tolerance the tests ask of the other merges?
4. **Each step against its row** (`spec.md`), step 6 above all: the pins of
   `author-step6.md`. Is any older test pinned away from a wrong answer of the default
   rules instead of from a count?
5. **What the comments and the specification say against the code**, where a later step or
   a caller would rely on the sentence.

## Budget and what you hand over

About 30 minutes of work; at 40 minutes stop and report what you have. One swift command
at a time.

- `report.md`: findings by severity (critical: a wrong answer; high: a wrong claim a later
  step relies on, or a loss on healthy models; medium; low), each with where, what, the
  model, the numbers measured, and the test. Then gaps (what no test would notice), each
  with its test. Then what you confirmed and how. Then what you did not look at.
- `findings/<Name>FindingTests.swift`: each finding as a bare failing test in a suite of
  its own, red on purpose, no repair. `gaps/…GapTests.swift`: green tests that close a gap.
  `confirmations/…Tests.swift`: green tests of what you confirmed, where one is worth
  keeping. Every file compiles and runs in `pkg/` (say the filter and paste the result
  lines into `logs/`).
- Repair nothing. Your final message is the summary of `report.md`: the counts by severity,
  one line per finding, the files.
