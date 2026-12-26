# Brief: code review of step SPX-01.5 (the long step pops from the heap; the sort goes), this step alone

You are the reviewer the specification names for this step (row SPX-01.5: "Opus 5.5 ·
high, this step") of a Swift 6 LP/MILP solver package. The group SPX-01 rebuilds the
inner loop of the dual simplex method (explicit tie order, a pinned pivot trace on 13
netlib instances, engine-owned buffers, a heap in place of a sort, the residual check
by need) and promises that **the pivot sequence does not change**. **State your exact
model id in the first line of your final message.**

## Where you read and build

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review`,
`MINE` = `REVIEW/step5`.

- `MINE/tree/`: your own frozen copy of the package **as step 5 left it** (steps 1 to
  5 and nothing later), built in debug before you start. Read and build only here.
  The step's tests are in `Tests/ZTronLPSimplexTests/DualLoopTests.swift` (suite
  `DualLoopTests`; filter `ZTronLPSimplexTests.DualLoopTests`). The tests read the netlib
  files through the tree's `.corpora` link: that is allowed, and it is the only thing
  you touch outside `REVIEW`. The machine is heavily shared: one build at a time, be
  patient, **never run a whole test target** (always a filter), leave no background job.
- `MINE/step.diff`: what this step changed (against the step before it).
  `MINE/scratch/`: the step's source files as they are in the tree: after any source
  mutant put them back and `cmp` (a mutant: few, several in one build where they do not
  hide each other; prefer test code to mutants).
- `REVIEW/kits/SPX-01.1` … `SPX-01.7`: the files as each step left them (cumulative);
  `REVIEW/base/Sources`, `REVIEW/base/Tests`: the state BEFORE the group. To compare
  with the state before your step, transcribe the older routine into your test file or
  put the older file in as a mutant, run, and restore.
- `REVIEW/spec.md`: the rows of SPX-01 and design §5.10. Your row is SPX-01.5.
- `REVIEW/authors/report-spx01.md`: the author's report: **read the section of step 5**
  and the open choices at its top; `REVIEW/authors/brief-spx01.md`: what the author was
  asked. `REVIEW/author-logs/`: the author's tables (hashes before/after, residual
  checks before/after, failing names before/after per target).
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer` (except through
  the `.corpora` link above). Write only under `MINE`. No git command that changes
  anything, no downloads, no sub-agent.

## What a finding is, and its grade

Review the step as built against its row, the design and the group's promise. A claim
of the author is not a fact until you have run or read it yourself.
- **critical**: an answer (status or objective) that is wrong and returned as right; a
  pivot sequence that changed where the report says it did not; state of one run that
  leaks into the next (a kept engine is hot-started at every node of a search).
- **high**: a healthy LP refused or ended in a failure that was solved before; a
  defense removed whose loss you can show in numbers; a test that would stay green if
  the thing it names were broken, where the thing matters.
- **medium**: a false sentence in a doc or comment; a cost the row promises away and the
  code still pays; an older test re-read to a weaker statement.
- **low**: the rest.
Say for each finding whether you RAN it or only read it, and the numbers.

## What to look at in this step

- **The centre of the group: is the new long step the old one?** Before: sort, walk
  the sorted array while the flip condition holds, then the Harris two-pass over the
  rest in sorted order. Now: pop from the heap while the flip condition holds and more
  than one candidate remains, then the Harris two-pass over what is left, UNORDERED.
  Equal only if (a) the popped prefix is the sorted prefix (step 4), (b) the candidate
  popped last, the one that fails the flip condition, is still part of what the Harris
  pass scans (an off-by-one here loses the entering column), (c) "more than one
  candidate remains" stops where the old loop stopped, (d) the flip sums (slope, the
  accumulated step) are added in the same order, so the same bits, (e) the Harris pick
  does not depend on scan order: its tie rule must be a strict total order on exact
  comparisons, and the bound of pass 1 the same number whatever the order (a max or min
  is; a compensated or running sum is not).
  Build a differential test: transcribe the OLD routine (`REVIEW/kits/SPX-01.4`, the
  sorted version) into your test file and compare with the new one on at least 20,000
  random candidate sets with heavy exact ties (equal ratios, equal magnitudes, ratios
  one ulp apart, zero ratios, boxed and free columns, a flip budget that ends exactly on
  a candidate): the entering column, the flipped set IN ORDER, the step length, bit for
  bit. If the routine cannot be reached from a test without the engine, drive the
  engine on small LPs built to tie, with the old routine as a mutant in a second run,
  and compare `pivotTraceHash` and the objective bits.
- The pin: 26 literals unchanged: run it. And beyond the pin: 300 seeded degenerate LPs,
  hash before (kit 4's file as a mutant) against after: equal on all.
- The row's "`ZTronLPSimplexTests` passes": do not run the whole target; check the
  author's name lists in `REVIEW/author-logs/` by reading.
- The author's red test for this step failed against a stub on 1,208 of 2,000 sets:
  would it be green with (b) broken: mutant.

## What you hand back

1. One test file, compiled and run in your tree (it will be compiled later on the state
   after step 7: use names that exist in `REVIEW/kits/SPX-01.7` where you can, and say
   in the report which do not):
   `MINE/tree/Tests/ZTronLPSimplexTests/ReviewSPX01Step5Tests.swift` with two suites:
   `ReviewSPX01Step5FindingTests` (one bare failing test per finding, red on the tree as
   it stands, no `#require` before the failing expectation, named by what should hold)
   and `ReviewSPX01Step5ConfirmationTests` (a green test for each thing you checked and
   found right, and one that kills each mutant the group's tests let through). Use only
   what the test target can see (`@testable import ZTronLPSimplex`; look at how
   `DualLoopTests.swift` reaches the engine). Run it with
   `swift test --filter ZTronLPSimplexTests.ReviewSPX01Step5`; keep the output in
   `MINE/review.log`. Under 60 seconds in debug.
2. `MINE/report.md`: findings by grade with file and line, the test's name, RAN or read,
   numbers; what you found sound; mutants (which survive the group's tests); the
   smallest repair you can see for each finding (NOT built); what you did not check.
3. The sources of the tree restored (`cmp` against `MINE/scratch`), say so.
4. A final message of at most 25 lines: model id first, findings by grade with the
   test names, the count of tests red and green, what you did not check.

## Known, not to be reported again

- 48 names of the Simplex target are red on purpose (findings of earlier groups, kept
  as failing tests): `REVIEW/author-logs/` has the lists; they are not yours.
- The author's own finding (in no kit): after step 6 an answer of `.cutoff` can come
  after 31 pivots with 0 residual checks. If your step is 6: measure around it, do not
  repeat it.
- The steps: 1 the order made explicit and the trace hash; 2 the pin of 26 netlib
  runs; 3 engine-owned buffers and the rejected-rows flags; 4 the heap, not yet used;
  5 the heap in the long step, the sort gone; 6 the residual check by need in the dual
  loop; 7 the same for the primal loop and its buffers (step 7 is reviewed with the
  whole group, not by you).
