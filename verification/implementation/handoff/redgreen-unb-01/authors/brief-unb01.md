# Brief: group UNB-01 (unbounded integer problems are decided), steps 1 to 5

You build five steps of a Swift 6 package (an LP/MILP solver; tests in Swift Testing) in a
scratch copy. You are the author the specification's rows name (Fable 5.2 at xhigh effort,
all five steps). The owner is away and has said to go on without asking: **do not stop to
ask.** Where a row's letter does not hold on the code, take the reading nearest to the row
that is safe (never a wrong answer, never a healthy case refused), build it, and put it
first in your report as an open choice with the other reading named. Stop only where every
reading would build on an unproved mathematical claim, or where a step is not green at its
hard stop.

## Where you work, and the rules

- S = `/private/tmp/claude-501/s/642156962994/scratchpad/unb01`. The package is
  PKG = `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/pkg` (its `Sources` and
  `Tests` are the repository's as of now, group CUT-23 in; built in debug). `S/base` is the
  copy `snap.sh` compares with: do not touch it.
- **Write only under `PKG/Sources`, `PKG/Tests`, `S/logs` and `S/authors`** (nothing in
  `/tmp`; scratch probes go to `S/authors/scratch/`). Never write into
  `/Users/admin/Documents/ZTronLPOptimizer` (read it freely: the specification is
  `SPECIFICATION-v0.2.md` there; design §9.5; the rows in §12 under "##### UNB-01";
  `verification/implementation/NOTES.md`, the last sections, above all "The search on the
  reduced problem" for `presolve: .reduce` and `Presolve.unboundedColumn`). No git command
  that changes anything. No downloads. Do not call `lean`, `lake` or `elan`.
- **One kit per step:** right after a step is green run `zsh S/snap.sh UNB-01.k`. Finish a
  step before you start the next.
- **A step is a 5-minute package; 8 minutes is a hard stop**, counted from the first file
  you write for the step to its kit (read and plan before the clock). If a step is not
  green at 8 minutes: stop, make no kit for it, report. Note the clock at each step's
  start and end.
- **Test first, seen red, then green.** Each step's tests are written first and run
  against a stub that compiles; keep the output (`S/logs/UNB-01.k-red.log`), then the code,
  then green (`-green.log`). A test green before the code is a confirmation: say so by
  name. Do not use `#require` where a test has to be seen red in full.
- The suite is `Tests/ZTronLPBranchAndBoundTests/UnboundedRelaxationTests.swift` (it
  exists, with two tests; its older expectations are brought up to date in step 5, as the
  row says: until then a test of it that your step turns red is named in the report and
  left, and the step's own filter is the new tests by name). Commands:
  `cd PKG && swift test --filter ZTronLPBranchAndBoundTests.UnboundedRelaxationTests`; at
  the kit of step 5 that filter passes in full. Before step 1 run the whole target
  (`--filter ZTronLPBranchAndBoundTests`, log `S/logs/bb-before.log`) and list its failing
  names with `zsh /private/tmp/claude-501/s/894850763072/scratchpad/pre22/names.sh <log>`
  into `S/logs/bb-names-before.txt` (names in it fail on purpose: findings kept red; two
  wall-clock tests of Feasibility Jump come and go with the machine's load). After step 5
  run it again and compare; then `swift build --build-tests`, and the other targets' tests
  that expect `.infeasibleOrUnbounded` on a model with integer columns (grep
  `infeasibleOrUnbounded` under `Tests` and `Scripts/miplib/Sources`): run their filters,
  and list by name each one whose expectation your steps change, with what it expected and
  what it gets; do not edit a test outside the row's file.
- Lint: `cd PKG && bash Scripts/lint.sh . 2>&1 | grep "^lint:"`: nothing new in your files.
  Rule D14: a numeric literal as a tuning constant may stand only in a file named
  `Constants.swift` (tests are exempt as the existing tests are).
- Build what the rows say. Add nothing they do not ask for. **A model whose root
  relaxation is not unbounded must not change by one bit** (a test of yours says so on a
  few models, cuts on and off, `presolve: .boundsOnly` and `.reduce`: same status,
  `primal`, `nodesProcessed`, `lpIterations`, with `deterministic: true`, numbers taken
  before step 1).
- **A mathematical claim that is not a standard theorem and is not proved in a Lean file of
  `verification/lean/` is not built on.** The group's proofs are
  `verification/lean/UnboundedInteger.lean` (report: `S/lean/REPORT.md`, read it first) and
  `RayCheck.lean`. What they settle for the code:
  - `mi_unbounded_of_point_and_ray`: a mixed-integer feasible point and an EXACT ray of
    the relaxation (of the SAME problem: bounds, rows, falling cost) make the integer
    problem unbounded; the ray's entries on integer columns need not be integers.
  - `u3_same_set`, `u3_answer_table`: the zero-cost problem has the same feasible points;
    "no point" there is `infeasible` for the problem.
  - Where it stops: `u5a_tolerance_proves_nothing` (a direction that passes the ray test
    only within a tolerance, on a problem that is bounded: the answer `unbounded` is as
    good as the ray check; the row says `lp.rayCheck(ray)`, the default tolerance, the
    same test the LP engines' `.unbounded` rests on: build the row and list the tolerance
    as an open choice with the exact test (`tolerance: 0`) as the other reading, and say
    on how many of your models the two differ); `u5b_ray_of_the_wrong_problem` (**the ray
    is checked and the point admitted on one and the same problem: the problem as given**,
    not a tightened or reduced one); `u5c_point_must_be_integer` (the point is one that
    passes `admits`).
- **A defect you notice in code that is not your step's:** finish and snap your step, then
  one bare failing test in `Tests/ZTronLPBranchAndBoundTests/UnboundedRelaxationFindingTests.swift`
  (suite `UnboundedRelaxationFindingTests`), its red output in `S/logs`, named in the
  report, no repair.
- No sub-agent, no review, no mutation run; no background job left.
- After each kit append that step's section to `S/authors/report-unb01.md`, so a stop
  loses nothing. **Your final message is at most 60 lines**: open choices first, then per
  step one or two lines (clock, tests red/green, what was built), the tests of other files
  whose expectation changed, findings, names against before, what you did not check.
  Everything longer is in the report file.

## The rows (read them in the specification; the points below are what they do not say)

1. **Where the root's ray is.** Today `search` (in `BranchAndBound.swift`) answers
   `.infeasibleOrUnbounded` with the warning "the LP relaxation is unbounded" at
   `case .unbounded` of the root's outcome, and the root's analysis is assembled with
   `primalRay: nil` in at least one place: find where the root LP's `SimplexAnalysis` (or
   the node engine's result) carries a ray, for each engine the search can run its root on
   (`Simplex(.primal)`, `.dual`, a hot-started node engine), and say which give one. Where
   the root gives no ray, or the ray does not pass, the row's own fallback holds: today's
   answer and a warning that says why (no ray, or a ray that did not pass).
2. **Which problem.** The root LP may stand on a problem other than the one given: after
   the bounds-only presolve (tightened bounds: the same columns, so a ray of it can be
   tested on the given problem as it is) or, under `presolve: .reduce`, on the reduced
   problem (other columns: its ray is no ray of the given problem, and no proved map takes
   one to the other: under `.reduce` the answer stays today's, with a warning, unless you
   find the ray in the given problem's columns; the path of `Presolve.unboundedColumn`
   just above stays as it is). `rayCheck` runs on the problem as given, and the point is
   admitted on the problem as given.
3. **The feasibility search** (row 2): "this strategy" is the `BranchAndBound` value with
   its own options (engine, cuts, presolve, heuristics), on `lp.withObjective(zeros)`,
   with the package option of row 1 set, and silenced (`SolveContext.silenced()`): none of
   its events, warnings or incumbents reach the caller's sinks. It runs under what is left
   of the caller's limits (time, nodes, memory, cancellation: read how `SolveContext`
   carries them and say what you hand on; a time limit must be the caller's remaining
   time, not a fresh one). Its root relaxation has cost zero, so it is never unbounded and
   the search does not call itself again: say so in a comment and a test. `.undecided` is
   every end that is neither a point nor a proof of infeasibility (a limit, a
   cancellation, a numerical failure).
4. **Row 1's status never reaches a caller:** `.feasible(stoppedBy: .nodeLimit)` is what
   the inner search answers; the outer maps it. A caller's own node limit that ends the
   inner search is `.undecided`, not "a point": tell the two apart by the incumbent, not
   by the status alone.
5. **Row 4**: the answer's `primal` is the point of the feasibility search (admitted on
   the given problem), `objectiveValue` and `bound` are `nil`, `incumbentHistory` has one
   entry with source `"feasibility"`; `root.primalRay` is the ray that passed. Read what
   the LP engines' `.unbounded` answers carry (`unboundedAnswer…` tests) and keep the
   same conventions where the row is silent. The events of the outer run: `.finished`
   once; whether an `.incumbent` event is sent for the point is your reading (say it).
6. **Row 5**: the override is a package seam (`@testable`), no public option.
7. **What changes for a user:** a model with integer columns and an unbounded relaxation
   now costs a second search before it answers. That is the row's purpose. Measure on the
   row's two models and on one larger model of your own (a knapsack of 30 binaries plus a
   free improving integer column) what the answer costs (nodes, seconds) against today's.

## Added when the brief was handed over (this holds where it differs from the text above)

- PKG holds group CUT-23 (clique cuts, off by default) and group AUT-01 (`Automatic` runs
  a portfolio on pure-integer models): neither is yours; `BranchAndBound.swift` was last
  changed by CUT-23 (the search hands `pre.cliqueTable` to the cut loop).
- Failing on purpose in the target, known, not to be reported: the finding suites
  (`…FindingTests`, among them `CliqueCutFindingTests`, `ReducedSearchFindingTests`,
  `ReviewMPR02…`), and the wall-clock tests of Feasibility Jump that come and go with the
  machine's load.
- Reviewers will read each of steps 1 to 4 by itself (the rows ask a review per step):
  keep each kit to its step, and say in each step's section of the report what the step
  alone leaves unfinished for the next.
- Other agents build other copies of the package on this machine at the same time: a
  build can be slower than usual; note it, it does not count against a step's clock.
