# Brief: code review of step SPX-01.2 (the pin of the pivot sequence on 13 netlib instances, both methods), this step alone

You are the reviewer the specification names for this step (row SPX-01.2: "Opus 5.5 ·
high, this step") of a Swift 6 LP/MILP solver package. The group SPX-01 rebuilds the
inner loop of the dual simplex method (explicit tie order, a pinned pivot trace on 13
netlib instances, engine-owned buffers, a heap in place of a sort, the residual check
by need) and promises that **the pivot sequence does not change**. **State your exact
model id in the first line of your final message.**

## Where you read and build

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review`,
`MINE` = `REVIEW/step2`.

- `MINE/tree/`: your own frozen copy of the package **as step 2 left it** (steps 1 to
  2 and nothing later), built in debug before you start. Read and build only here.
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
- `REVIEW/spec.md`: the rows of SPX-01 and design §5.10. Your row is SPX-01.2.
- `REVIEW/authors/report-spx01.md`: the author's report: **read the section of step 2**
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

- **What do the 26 literals pin?** For each of the 13 instances and both methods: how
  many pivots, how many of them in the DUAL loop (the report: on blend, sc105, sc50a,
  sc50b the dual run has the primal run's hash: why: does `.dual` fall to the primal
  method there, and from which point), how many long steps with more than one
  candidate, how many exact ties of ratio the tie rule had to break, how many Harris
  picks among more than one candidate within the bound. A pin that meets no tie pins
  nothing about the tie order: count, per instance. Use counters you add as a mutant,
  or recompute in test code; restore.
- Mutants (one build, restore): reverse the column tie in the comparator; reverse one
  tie of the Harris rule; fold the hash before a refused update or not. Which of the 26
  literals move for each: a mutant that moves none is a finding (high if it is the tie
  order the group promises to keep).
- The test "passes twice in a row": in one process and in two; does it depend on the
  environment (worker count, a clock, the order of a dictionary or set, the scaling
  default, `Simplex.Conclusion` default: the report says `.onKeptFactors` is named);
  what is NOT pinned and later steps of other groups will change (sparse LU,
  `.afterRefactoring`, perturbation other than `.onStall`): say it as what the pin does
  not cover, not as a finding, unless the test's name or doc claims more.
- Debug only: the row does not ask for release; do not build release; say it.
- The literals: pasted from the first run: the same in the author's
  `REVIEW/author-logs/SPX-01.1-hashes-after.txt`?

## What you hand back

1. One test file, compiled and run in your tree (it will be compiled later on the state
   after step 7: use names that exist in `REVIEW/kits/SPX-01.7` where you can, and say
   in the report which do not):
   `MINE/tree/Tests/ZTronLPSimplexTests/ReviewSPX01Step2Tests.swift` with two suites:
   `ReviewSPX01Step2FindingTests` (one bare failing test per finding, red on the tree as
   it stands, no `#require` before the failing expectation, named by what should hold)
   and `ReviewSPX01Step2ConfirmationTests` (a green test for each thing you checked and
   found right, and one that kills each mutant the group's tests let through). Use only
   what the test target can see (`@testable import ZTronLPSimplex`; look at how
   `DualLoopTests.swift` reaches the engine). Run it with
   `swift test --filter ZTronLPSimplexTests.ReviewSPX01Step2`; keep the output in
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
