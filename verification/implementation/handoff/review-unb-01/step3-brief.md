# Brief: code review of step UNB-01.3 (an unbounded root relaxation is decided), this step alone

You are the reviewer the specification names for this step (row UNB-01.3: "Opus 5.5 ·
high, this step"). Three other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/unb01/review`,
`MINE` = `REVIEW/step3`.

- `MINE/tree/`: your own frozen copy of the package **after the whole group** (steps 1 to
  5), with a warm debug build. Read and build only here
  (`cd MINE/tree && swift test --filter ZTronLPBranchAndBoundTests.UnboundedRelaxationTests`;
  the machine is shared with other builds: be patient, run one build at a time, and
  prefer reading to building where reading settles it). To run a mutant you may edit a
  file under `MINE/tree/Sources` and must put it back byte for byte (originals in
  `MINE/scratch/`, `cmp` at the end).
- `MINE/step.diff`: this step's diff (the kit of the step before against this step's kit).
  `REVIEW/group.diff`: the whole group's, for context.
- `REVIEW/spec.md`: the group's rows and design §9.5. Your row is UNB-01.3.
- `REVIEW/authors/`: the author's brief (`brief-unb01.md`) and report (`report-unb01.md`:
  read the "open choices" at its head and the section of step 3).
- `REVIEW/lean/`: `UnboundedInteger.lean` (compiled) and its `REPORT.md`: a mixed-integer
  feasible point and an EXACT ray of the relaxation make the integer problem unbounded
  (rational data); the zero-cost search looks at the same feasible set; a direction that
  is a ray only within a tolerance, a ray of another problem, or a point that is not
  integer proves nothing. `tree/verification/lean/RayCheck.lean` is the older proof
  behind `rayCheck`.
- `REVIEW/logs/`: the red and green runs of each step.
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer`. No sub-agent, no
  `git` command that writes, no background job left, nothing in `/tmp`.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user. **A model
whose root relaxation is not unbounded must not have changed by one bit** (a change there
that gives a wrong answer is critical; any change there is at least high). On a model
whose root relaxation is unbounded: a false `.unbounded` (the integer problem has a
finite optimum or no feasible point), a false `.infeasible` (it has a feasible point), a
point that the incumbent rule does not admit on the problem as given, a crash or a hang
is high; a healthy case answered `.infeasibleOrUnbounded` where the table of §9.5 gives a
decision, a false sentence in a doc comment or a row not met as worded is medium; the
rest low.

1. Does the step do what its row says, as worded? Where the author took another reading
   (its "open choices"), is that reading safe, and what does the other reading cost?
2. This step's own risks:
   - step 1 (`stopAtFirstIncumbent`, the reason `.firstIncumbent`): can the option or the
     status `.feasible(stoppedBy: .nodeLimit)` it maps to reach a caller of the public
     search? Is the first incumbent the root heuristics' point as well as a node's (every
     path that offers a point: heuristics, the root LP's integral point, a dive, a
     restart)? Does a parallel search (threads > 1) stop at one, and is the count right?
     Are events and the analysis consistent when the search closes this way?
   - step 2 (`feasibilitySearch`): is the zero-objective problem the same feasible set
     (bounds, integrality, rows; presolve mode; cuts; the objective constant; a
     maximisation)? Is it "silenced" (no event, no warning leaks, no incumbent of the
     inner search offered to the caller's sink)? Do the caller's limits (time, nodes,
     cancellation) reach it, and what does a limit give (`.undecided`)? Is the point it
     returns admitted on the problem as given, with the real objective?
   - step 3 (the `.unbounded` case in `search`): where does the ray come from, on which
     problem is it checked (the problem as given, not a presolved or scaled one), what
     if the root analysis is not a `SimplexAnalysis` (another engine), what if the ray
     passes `rayCheck` only because of a tolerance (the Lean file's U5a: say what
     `rayCheck` tolerates and whether a model exists where the answer `.unbounded` is
     then false); continuous columns (a mixed model: the point's continuous part); a
     model with no integer column (must be untouched); the table of §9.5 answer by
     answer.
   - step 4 (the `.unbounded` answer's fields): `primal` admitted on the problem as
     given; `objectiveValue`, `bound` nil; `incumbentHistory` one entry with source
     `"feasibility"`; the warning's sentence; `root.primalRay` passes `rayCheck`; what a
     caller that read `primal == nil` on `.unbounded` before sees now; the facade and
     the runner (do they print or check a point on `.unbounded`?).
3. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (a one-line change; run it if you can).
4. Anything the step makes false elsewhere (doc comments, another test's description).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step3Tests.swift` with two
   suites: `ReviewUNB01Step3FindingTests` (one bare failing test per finding, red on the
   tree as it is, with a comment saying what fails and by how much; a finding about a
   sentence gets a test that reads the source file and fails while the sentence stands)
   and `ReviewUNB01Step3ConfirmationTests` (a green test for each thing you checked and
   found sound that the group's tests do not pin, and one that kills each surviving
   mutant). Run it; keep the output in `MINE/review.log`. Under 30 seconds in debug in
   all. If you have neither a finding nor a confirmation worth a test, write no file and
   say so.
2. `MINE/report.md`: findings first, the most serious first, each with a grade, file and
   line, what happens with the numbers, how you know (ran it / read it), the smallest
   repair you would make, and its test's name; then what you checked and found sound; the
   mutants; plainly what you did not check.
3. Your final message: **at most 25 lines**: one line per finding (grade, where, what, its
   test), the counts of your test file, what you did not check. No finding is an answer
   too; do not pad.

## Added when the brief was handed over (this holds where it differs from the text above)

- The author's report (`REVIEW/authors/report-unb01.md`) lists 10 open choices. The ones
  with weight, for whichever step they fall in:
  - **1: the search for a point has no limit of its own.** On a model with an unbounded
    relaxation, no integer point and integer columns without upper bounds (min −x,
    2x − 2y = 1) the search never ends without a caller's limit, where before the group
    the answer `.infeasibleOrUnbounded` came in under a millisecond; `Automatic()` is
    affected the same way. This is step 3's to judge and to pin with a bare failing test
    (a test that runs the model under a short time limit of its own and fails because
    the answer did not come without one; it must end by itself); the other step
    reviewers do not report it again.
  - 3 and 4: the ray is checked with `rayCheck`'s default tolerance, on the problem as
    given (step 3).
  - 5: under `presolve: .reduce` the old answer stands, with a warning (step 3).
  - 6: with the option of step 1 the tree takes one point and refuses every later one, a
    better one included (step 1).
  - 8: the `.unbounded` answer sends a `.newIncumbent` event and reports 0 nodes and 0
    LP iterations; the inner search's counts are reported nowhere (step 4).
  - 9: the seam and the option are `package` (steps 1, 5).
- **Eight tests of other files fail in the tree because the answer changed as the group
  intends** (`.infeasibleOrUnbounded` became `.unbounded`, or two `.unbounded` answers
  with different points are counted as differing): `BranchAndBoundTests.infeasibleAndUnboundedModels`,
  `UnverifiedRootClaimTests.aTrueClaimOfTheRootStands`,
  `ReviewMPR02GroupTests.aModelWhoseIntegerColumnsAreAllRemovedIsUnboundedNotUndecided`,
  `ReviewMPR02Step6Tests.theRecordIsReadInTheOriginalColumnsUnderMaximization`,
  `BoundTighteningReviewProbeTests.theDefaultSearchAnswersAsWithoutM1OnMixedModels`,
  `BoundTighteningToleranceSwitchAnswerTests.theRowsReadingAnswersAsWithoutM1OnMixedModels`,
  `ReviewPRE22SearchConfirmationTests.theDefaultSearchAnswersAsWithoutM2OnMixedModels`,
  `ReviewPRE22SearchConfirmationTests.maximisedModelsAnswerAsWithoutM2`. Their
  expectations are being brought up to date by the author in another copy: do not report
  them, but do say if one of them shows a wrong answer rather than a changed one.
- Failing on purpose in the tree, known, not to be reported: the finding suites of
  earlier groups (`…FindingTests`; 198 failing names in the target before the group),
  and `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds` (another
  group's).
- The whole branch-and-bound target takes several minutes: run your own suite and the
  group's (`--filter ZTronLPBranchAndBoundTests.UnboundedRelaxationTests`), not the
  target. The machine is heavily shared right now (several other builds): one build at a
  time, and read where reading settles it.
