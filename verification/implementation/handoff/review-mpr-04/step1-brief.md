# Brief: code review of step MPR-04.1 (the dual of the equation when the removed column comes back basic), this step alone

You are the reviewer the specification names for this step (row MPR-04.1: "Opus 5.5 ·
high, this step") of a Swift 6 LP/MILP solver package. Group MPR-03 built a presolve
rule that removes a column x_j through an equation of two columns,
`a_j x_j + a_k x_k = b`, so `x_j = p − q x_k`; group MPR-04 builds the way back for
linear programs: the dual of that row, the reduced costs, and the basis, so that the
simplex started from the expanded basis needs no iteration. **State your exact model
id in the first line of your final message.**

## Where you read and build

`REVIEW` = `/private/tmp/claude-501/s/149215044765/scratchpad/mpr04/review`,
`MINE` = `REVIEW/step1`.

- `MINE/tree/`: your own frozen copy of the package **as step 1 left it** (MPR-03's
  seven steps, MPR-04's steps 1 to 1, nothing later), built in debug before you start.
  Read and build only here. The group's tests: `Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift`
  and `PresolveTests+Doubleton.swift` (extensions of `PresolveMILPTests` and
  `PresolveTests`: filter by test name, e.g. `swift test --filter
  ZTronLPCoreTests.PresolveMILPTests/<name>`), from step 4 also
  `Tests/ZTronLPSimplexTests/DoubletonRoundTripTests.swift`. The machine is heavily
  shared: one build at a time, be patient, **never run a whole test target**, leave no
  background job.
- `MINE/step.diff`: what this step changed (against the step before it).
  `MINE/scratch/`: the step's source files as they are in the tree: after any source
  mutant put them back and `cmp` (few mutants, several in one build where they do not
  hide each other; prefer test code).
- `REVIEW/kits/MPR-04.1` … `MPR-04.4` (cumulative); `REVIEW/base/Sources`, `REVIEW/base/Tests`:
  the state before the group (= after MPR-03.7).
- `REVIEW/spec.md`: the rows of MPR-03 and MPR-04 and design §7.8. Your row is MPR-04.1.
- `REVIEW/authors/`: `report-mpr04.md` (**read "Design that all five steps share", the
  section of step 1, and "Open choices"**), `brief-mpr04.md` (what the author was
  asked), `DoubletonDuals.lean` with its report (the proofs: Y1 to Y9; **where the
  proofs and the row differ, the proofs are right**: e.g. the row's "without duals: x_j
  basic" is refuted there), `DoubletonEquations.lean`, `DoubletonFindingTests.swift`
  (the author's finding, in no kit). `REVIEW/author-logs/`: failing names per target
  before and after.
- `REVIEW/mpr03-reviews/step<k>-report.md`: six reviews of MPR-03, finished today.
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer` (a test may
  read the corpus through the tree's `.corpora` link). Write only under `MINE`. No git
  command that changes anything, no downloads, no sub-agent.

## What a finding is, and its grade

A claim of the author is not a fact until you have run or read it yourself.
- **critical**: duals, reduced costs or a basis that are wrong and handed on as right
  (KKT violated beyond 1e-7 on a healthy instance; a basis with other than m basic
  columns, or singular, or whose basic solution is infeasible, where the row promises
  an optimal one); a wrong status or objective of a solve.
- **high**: a healthy instance refused or solved twice; iterations where the row
  promises none, on more than a rare instance; a test that would stay green with the
  thing it names broken, where the thing matters.
- **medium**: a false sentence in a doc or comment; a cost (time, memory) that grows
  worse than linearly where nothing bounds it; an older test re-read to a weaker
  statement.
- **low**: the rest.
Say for each finding whether you RAN it or only read it, and the numbers.

## What to look at in this step

- **The formula after EARLIER substitutions.** The row says `y_i = (c_j − Σ_{r≠i} a_rj·y_r)/a_j`
  "with the original c_j and column j". After an earlier doubleton step changed column
  j or its cost (x_j was another step's kept column), which c_j and which column does
  the code read: the proofs ask for the column and cost as they were WHEN THIS STEP WAS
  TAKEN. The author says there is no hand test of a two-level cascade: build them:
  (i) doubleton A's kept column is doubleton B's removed column; (ii) two doubletons
  share one kept column; (iii) a chain of 5. Small integers, the optimum and its duals
  by hand or by exact rational arithmetic in test code; check the identity
  `d_k − q·d_j = d'_k`, `d_j = 0`, every other reduced cost unchanged, and the whole KKT
  system of the ORIGINAL problem at the expanded point (dual feasibility by status,
  complementary slackness, `b·y` plus the bound terms equal to the objective).
- **`PendingDoubletons`** (open choice 4): every doubleton equation holds its
  first-formula dual before the reverse walk, "kept current". Current against what:
  each later-postsolved step that changes a y_r or a reduced cost must update the
  pending duals that read it. Read every writer of `y` and of the reduced costs in the
  reverse walk (the other rules' postsolve: singleton rows, forcing rows, slack columns,
  free column singletons, duplicate rows, dominated columns) and say for each whether a
  pending dual can go stale; test the interleavings you can build (a doubleton, then
  another rule on a row that meets x_j or x_k, expanded in reverse). Cost: time of the
  reverse walk on a chain of 50, 200, 800 doubletons (does it grow with the square).
- Signs: a maximisation; an equation written with a negative a_j; a row the presolve
  scaled; a_rj entries that are fill or were cancelled by the substitution (the
  recorded entry against the original one).
- The sum: cancellation at large |a_rj·y_r| (which summation the code uses).
- Mutants in one build: column k in place of j; the original cost in place of the
  cost at the step; a pending dual not updated; the sign of one term. Which of the
  step's tests go red.
- With `duals: nil` (a caller that has no duals): what the walk does.

## What you hand back

1. One test file, compiled and run in your tree (use names that exist in
   `REVIEW/kits/MPR-04.4` where you can; say in the report which do not):
   `MINE/tree/Tests/ZTronLPCoreTests/ReviewMPR04Step1Tests.swift` with two suites:
   `ReviewMPR04Step1FindingTests` (one bare failing test per finding, red on the tree as
   it stands, no `#require` before the failing expectation, named by what should hold)
   and `ReviewMPR04Step1ConfirmationTests` (a green test for each thing you checked and
   found right, and one that kills each mutant the group's tests let through). The Core
   test target sees `@testable import ZTronLPCore` and `ZTronLPTestSupport` and NOT the
   simplex: what needs a solve goes into a scratch probe (say where) or, for step 4,
   into a second file `Tests/ZTronLPSimplexTests/ReviewMPR04Step4SolveTests.swift` with
   the same two suite names plus `Solve`. Run with `swift test --filter
   ZTronLPCoreTests.ReviewMPR04Step1`; output in `MINE/review.log`. Under 60 s in debug.
2. `MINE/report.md`: findings by grade with file and line, the test's name, RAN or read,
   numbers; what you found sound; mutants; the smallest repair you can see for each
   finding (NOT built); what you did not check.
3. The sources of the tree restored (`cmp` against `MINE/scratch`), say so.
4. A final message of at most 25 lines: model id first, findings by grade with the
   test names, the count of tests red and green, what you did not check.

## Known, not to be reported again

- MPR-03's reviews found the PRIMAL side unsafe at large or accumulated ratios |q| (the
  integer snap, a crossing within the tolerance, the row's rounding not read, no limit
  on p and q, a chain of doubletons, the tiny entry as divisor, the 1e8 limit refusing
  q = ±1): read the first screen of each report in `REVIEW/mpr03-reviews`. Do not
  repeat them; DO say what each means for YOUR step's duals and basis where you can
  show it (the author's instances only meet |q| from 0.037 to 12.5).
- The author's finding (in no kit): the DEFAULT LP presolve records "a column that
  improves forever" on planted instance 29, which has an optimum; `Simplex.solve`
  refuses the record and solves again.
- About 88 names of the Core target and 45 of the Simplex target are red on purpose
  (findings of earlier groups): lists in `REVIEW/author-logs/`.
- Step 5 (the rule joining the default LP presolve) was NOT built, on the session's
  word: `Rules.all` does not hold the rule; it runs in mode `.full` only when named.
- The steps: 1 the dual of the row when x_j comes back basic (first formula), and the
  pending duals kept current through the reverse walk; 2 the dual when x_k rests on an
  end that x_j supplied (second formula, d_k = 0, the sign of d_j); 3 the basis; 4 the
  rule in mode `.full` when named, and the round trip through the simplex.
