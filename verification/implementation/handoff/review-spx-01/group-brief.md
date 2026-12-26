# Brief: review of the whole group SPX-01 (a dual loop without sorting), and of its step 7

You are the reviewer the specification names for the group (row SPX-01.7: "Fable 5.2 ·
xhigh, the whole group") of a Swift 6 LP/MILP solver package. Seven steps rebuilt the
inner loops of the simplex engine: an explicit tie order and a pivot trace hash (1), a
pin of the pivot sequence on 13 netlib instances for both methods (2), engine-owned
buffers and the rejected rows as flags with a list (3), a binary heap (4) that replaces
the sort in the long step of the dual ratio test (5), the residual check by need in the
dual loop (6), and the same with engine-owned buffers in the primal loop (7). Six step
reviews are done; step 7 has had none: it is yours in full. **State your exact model
id in the first line of your final message.**

## Where you read and build

`G` = `/private/tmp/claude-501/s/149215044765/scratchpad/spx01/review/group`,
`REVIEW` = its parent.

- `G/tree/`: the package after step 7 (plus the author's finding file
  `Tests/ZTronLPSimplexTests/DualLoopFindingTests.swift`, in no kit), built in debug.
  `G/tree-base/`: the package BEFORE the group (sources and tests reset; its `.build` is
  the after-state's: the first build there recompiles the simplex and what depends on
  it). Build and run in both; write test files and probes in both; change SOURCES only
  as mutants in `G/tree`, restored afterwards (`G/scratch/` holds the six source files
  the group changed: `cmp`). One build at a time; filters, never a whole test target,
  except where this brief asks for one.
- `REVIEW/kits/SPX-01.1` … `.7` (cumulative), `REVIEW/base`, `REVIEW/spec.md` (the rows
  and design §5.10), `REVIEW/authors/` (the author's report and brief),
  `REVIEW/author-logs/` (hashes, residual-check counts, failing names per target).
- `G/step-reviews/`: the six reports and their test files (`tests/`). **Read the six
  reports first.** Their findings are known and are not to be reported again; their
  open ends are yours.
- Do not read from, write to, or run any command in `/Users/admin/Documents/ZTronLPOptimizer`
  (tests read the netlib and MIPLIB files through the trees' `.corpora` link: that alone
  is allowed). Write only under `G`. No git command that changes anything, no downloads,
  no sub-agent. Leave no background job.

## Grades

- **critical**: a wrong status or objective returned as right by a configuration a
  caller gets without hand-driving the engine (`Simplex()`, `BranchAndBound()`, their
  documented options), where the code before the group was right; state of one run
  seen by the next.
- **high**: a healthy problem refused, failed or much slower than before the group; a
  defense removed whose loss you show in numbers on unplanted data; a test that stays
  green with the thing it names broken, where the thing matters.
- **medium**: false sentences; costs the rows promise away; weaker older tests.
- **low**: the rest.
Say RAN or read for each, with numbers. Before against after means `G/tree-base`
against `G/tree`, the same seeds.

## What is yours

1. **Step 7 in full** (`SimplexEngine+Primal.swift`: every array created inside the
   primal iteration loop becomes an engine-owned buffer cleared by count; the periodic
   residual check and its counter deleted; "no pricing or ratio-test change"; the
   author also moved three arrays of the kernel scan, and reserved 2m for the primal
   breakpoints). As the step reviewers did for the dual loop: (a) the old primal ratio
   test and pricing against the new, by hash, iterations, status and objective bits on
   at least 500 seeded LPs (degenerate, boxed, free columns, hot starts on a kept
   engine, both phase 1 and phase 2), before against after: every difference explained
   (step 1's tie order moves sequences by design: separate that: compare kit 6's state
   with kit 7's by putting kit 6's primal file in as a mutant); (b) no buffer entry of
   one iteration or one run seen by the next (a run that ends by limit, cutoff, failure
   or cancellation in the middle; an engine that then solves another node); (c) what
   the removed primal check was worth: as step 6's reviewer did: the old check restored
   as a mutant on ill-conditioned LPs: how often due, how often it would have failed,
   and any status or objective that differs; (d) which answers of the primal loop can
   now rest on values no check has seen, and by how many pivots.
2. **The search.** The step reviews ran the engine; the group changes what every node
   of branch and bound does (hot starts on kept factors, a cutoff at every node, no
   refinement of a node solve). Before against after on at least 600 small integer and
   mixed models with a known optimum (enumeration or the other tree), deterministic,
   dual and primal node engine, cuts on and off: status and objective; nodes and LP
   iterations as a table. **A node cut off wrongly is a lost optimum**: step 6's review
   measured 11 false `.cutoff` against 5 in 69 runs WITH a planted solve error and none
   without; look for one WITHOUT planting, on ill-conditioned models (rows over 8
   decades, big-M rows, near-parallel rows), and say what you found, also if nothing.
   And the 4 of 3,790 unrefined answers beyond 1e-6 that step 6's reviewer saw from a
   hand-driven engine with an iteration limit: are they the same before the group
   (then not the group's), and does a search ever act on one.
3. **The pins of other groups.** The group moved two older records (`israel` phase 1;
   five `packing1` fingerprints). Run, in `G/tree`, the whole Simplex target and the
   whole branch-and-bound target ONCE each (this is the exception to the filter rule;
   long: be patient) and compare the failing names with `REVIEW/author-logs/` (the
   lists before the group): every new name explained, every name that turned green
   explained. Names that read a clock: run alone before you count them.
4. **The promise in the group's name.** "Without allocation": step 3's reviewer counted
   three arrays of m doubles per dual pivot (older code, the weight update) with a
   process-wide malloc hook; step 7 claims the primal loop's arrays are engine-owned.
   Count allocations per pivot for both loops after step 7 (their test files show how),
   and name each remaining source by file and line. A release build is NOT asked.
5. **What the pin does not see.** Step 2's reviewer: the pin cannot tell (ratio, column)
   from (ratio, arrival); no pinned run meets a rejected row, a failed residual check
   or perturbation. Say whether a second, small pin on seeded degenerate LPs (where 28 %
   of sequences moved between the two orders) would close that, by building it as a
   green confirmation test in your file and showing it red under the old order.
6. **Time.** The group exists to make the loop cheaper. Debug timing is not a
   measurement of that; do not build release. Say that it is not measured, and by
   reading: the cost of the heap against the sort per ratio test, and whether any step
   added work per iteration (the hash fold, the flag list).

## What you hand back

1. `G/tree/Tests/ZTronLPSimplexTests/ReviewSPX01GroupTests.swift` with suites
   `ReviewSPX01GroupFindingTests` (one bare failing test per finding, red on the tree,
   named by what should hold) and `ReviewSPX01GroupConfirmationTests` (green: what you
   checked and found right, the mutants you killed); what needs the search goes into
   `G/tree/Tests/ZTronLPBranchAndBoundTests/ReviewSPX01GroupSearchTests.swift` with the
   same two suite names plus `Search`. Under 90 s each in debug. Output in
   `G/review.log`.
2. `G/report.md`: findings by grade (file, line, test, RAN or read, numbers); the
   before-against-after tables; the two name comparisons; what is sound; mutants; the
   smallest repair seen for each finding (NOT built); what you did not check.
3. Sources of `G/tree` restored (`cmp` with `G/scratch`), no job left: say so.
4. A final message of at most 35 lines: model id first; findings by grade with test
   names; the three numbers the owner needs (answers that differ before against after
   in the search; new failing names; allocations per pivot); what you did not check.
