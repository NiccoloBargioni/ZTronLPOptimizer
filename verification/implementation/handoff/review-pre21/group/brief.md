# Review of group PRE-21: bound tightening by activity (rule M1, specification v0.2 §7.3)

You are the reviewer the row names for this group (Opus 5.5 at high effort; the whole group:
steps PRE-21.1 to PRE-21.6, and the repair of 2026-12-20 that came before step 6). The
package is a linear and mixed-integer solver in Swift 6 with Swift Testing. Rule M1 runs in
the presolve's mode `.boundsOnly`, the mode branch and bound's root presolve uses: every row
and column stays, and from each row and each of its columns the rule computes the bounds the
row implies on the column and replaces the column's working bounds by them.

- **PRE-21.1** `tighten(row:column:)`, the two implied bounds through `setBounds`.
- **PRE-21.2** integer columns round inward.
- **PRE-21.3** the improvement threshold (1e-3 of max(1, range), or the bound becomes finite).
- **PRE-21.4** `boundTightening()`, the pass, in `runPasses` right after P1's test.
- **PRE-21.5** a test only: validity by enumeration.
- **The repair of 2026-12-20** (the owner's word; specification §13.17 item 42 (a), (b), (c)):
  (a) the rounding's snap is `boundTighteningSnap(value)` = max(feasibility tolerance,
  rule 6's `integerSnap(value)`, two units in the last place of the value), in place of an
  absolute 1e-9; the tolerance term is what HiGHS does (`floor(value + feastol)` in
  `HPresolve.cpp` and `HighsDomain.cpp`); (b) the pass leaves a row of one active column to
  the singleton-row rule where `rules` holds `.singletonRows`; (c) `BranchAndBound` has a
  new parameter `presolveRules` (default `.all`), which six older tests use to keep the
  situation they test.
- **PRE-21.6** `.boundTightening` joins `Presolve.Options.Rules.all`: since today every
  default `BranchAndBound` runs M1 at its root.

Steps 1 to 5 were built on 2026-12-14 by the authors the rows name and applied by the
session; the repair and step 6 were built and applied by the session today. None of it has
been reviewed. `authors/` holds what each author reported. `repair.diff` is the repair,
`step6.diff` is step 6 with the parameter and the tests brought up to date.

## Where you work

Only in this folder: `REVIEW_ROOT` (the absolute path is in the message that started you).

- `pkg/` is a full copy of the package with the whole group applied. Build, run, change and
  break it as you like; run **one swift command at a time**, each wrapped in `caffeinate -i`
  (the machine sleeps when idle). The first build is a full one (about 100 s).
  `pkg/.corpora` is a link to the project's corpus files: read, never write. Suites that are
  red on purpose (open findings kept as failing tests) are the names in
  `logs/whole-with-the-group.red.txt`. The whole suite takes six to ten minutes: run a
  filter.
- `spec.md`: §7.3's paragraph on M1, the rows of PRE-21 and item 42 of §13.17 as they stand.
- `lean/BoundTightening.lean`: the exact statements (section 8 is the repair's).
- `highs/`: the two source files of HiGHS the session read, and the `.lp` models it ran
  through HiGHS 1.16.1 (`/opt/homebrew/bin/highs` is installed; you may run it on models of
  your own, files inside your folder only).

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to look for

1. **A wrong answer first.** With M1 among the default rules, does a default
   `BranchAndBound` (`Simplex(.primal)` and `Simplex(.dual)` node engines) return a status,
   an objective or a point that the same search with
   `presolveRules: .all.subtracting(.boundTightening)` does not, on a model where the
   difference is M1's fault? Use `InstanceGenerator.randomMILP` at sizes the enumeration
   (`IntegerEnumeration.feasiblePoints`) can check, mixed-integer models with continuous
   columns and fractional data (step 5's instances are pure integer with integral data),
   equality rows, negative coefficients, columns with one infinite end, large magnitudes
   (1e6 to 1e12), coefficients far from 1 (1e-6 to 1e6), and the MIPLIB 3 debug subset in
   `pkg/.corpora` if a run fits your budget. An integer point of the model as given that
   the presolve's bounds cut off is critical.
2. **The rounding (a).** Is `floor(v + snap)` / `ceil(v − snap)` valid for what the code
   computes? The session's claim: an exact integer point is kept where the activity of the
   row's other columns is exact (one rounded difference, one rounded quotient: two units in
   the last place). The activity of a row of many columns is a running sum with its own
   rounding (`RowActivity`): find a model where that rounding, not the quotient's, cuts off
   an integer point, or say why none exists at the sizes you tried. Known and filed, do not
   re-file: behind a coefficient below 1 in magnitude a point within the row's tolerance is
   cut off (`BoundTighteningSmallCoefficientFindingTests`; HiGHS does the same with its
   presolve).
3. **The pass and rows of one column (b).** `rowCount` counts the entries of a row in
   columns "not substituted out": in mode `.boundsOnly`, is `rowCount[i] == 1` exactly the
   rows the singleton-row rule takes, in every pass? A row of several columns of which all
   but one are fixed is not such a row: what does M1 do there with a crossing inside the
   tolerance (it writes the crossing and `normalizeBounds` takes the midpoint; HiGHS's
   `HighsDomain` moves the bound onto the column's opposite bound instead)? Does a default
   search answer "infeasible" on a model that is feasible within the tolerance by that
   path? Compare with HiGHS on the models you find.
4. **Bounds that cross.** Any crossing of an integer column's rounded bounds ends the run
   as infeasible: with the snap at the tolerance, can two rows that each allow the same
   integer point within the tolerance still cross?
5. **The passes.** The threshold keeps them finite: does a default search now spend
   passes (up to `maxPasses`, 20) on creeping bounds, and what does a root presolve cost on
   a model of a few thousand rows (time it against the run without M1)?
6. **The parameter (c).** Is `presolveRules` read wherever the root presolve runs
   (`BranchAndBound.search`; `rootCuts` has a presolve call of its own that does not take
   it)? Does any other caller of the search (the facade `Automatic`, the benchmarks, the
   runner) need it?
7. **Each step against its row** (`spec.md`), and **what the comments and the specification
   say against the code**, where a later step (PRE-22 runs three rules after M1 in the same
   pass; MPR-01 puts M1 into `.reduceMILP`) or a caller would rely on the sentence. Row 21.3
   is read literally (a column with one infinite end keeps its finite end): what does that
   cost on the usual column x ≥ 0 without an upper bound?

8. **Item 48 reached on more runs.** With a cut family on (cuts are off by default) the
   search can give up with "a node LP solution is integral within the integrality
   tolerance, but its integral point violates the problem as given and no integer column
   is left to branch on" (specification §13.17 item 48, open since 2026-12-18, the owner:
   "Leave for the sweep"). Since step 6 that failure shows on two runs that were green:
   `MIPLIBCorpusTests.egoutWithCutsDeterministicIsOptimal` (dual nodes, default cuts, one
   worker: an incumbent of 620.1 where the optimum is 568.1) and the model
   "aggregation 11" of `MIRCutTests.mirCutsAreValidInTheLoop` with `mir` on; two older red
   names turned green (`egoutWithTheDefaultCutsAndDualNodes`,
   `theSearchWithGomoryAndMIREnds`). The session's reading: M1 moves the failure and does
   not make it. Test that reading on "aggregation 11": are the bounds M1 leaves valid for
   every point of the model (the oracle of that test enumerates it), and is the point the
   tree refuses one that the model's rows refuse without M1's bounds too?

## Budget and what you hand over

About 20 minutes of work; at 30 minutes stop and report what you have (note `date` when you
start). One swift command at a time.

- Findings by severity (critical: a wrong answer; high: a wrong claim a later step relies
  on, or a loss on healthy models; medium; low), each with where, what, the model, the
  numbers measured, and the test. Rerun every number against the code's own constants
  before you write it (the default feasibility tolerance is 1e-7, the integrality tolerance
  1e-6). Then gaps (what no test would notice), each with its test. Then what you confirmed
  and how. Then what you did not look at.
- `findings/<Name>FindingTests.swift`: each finding as a bare failing test in a suite of its
  own, red on purpose, no repair. `gaps/…GapTests.swift`: green tests that close a gap.
  `confirmations/…Tests.swift`: green tests of what you confirmed, where one is worth
  keeping. Say for each file which test target it belongs to
  (`ZTronLPCoreTests` or `ZTronLPBranchAndBoundTests`). Every file compiles and runs in
  `pkg/` (say the filter and paste the result lines into `logs/`).
- Repair nothing. You cannot write a report file: your final message is the whole report
  (the counts by severity, each finding, the gaps, what you confirmed, the files).
