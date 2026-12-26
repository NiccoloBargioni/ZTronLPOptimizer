# Brief: code review of group UNB-01 (an unbounded root relaxation is decided), the whole group

You are the reviewer the specification names for this group (row UNB-01.5: "Fable 5.2 ·
xhigh, the whole group"). Four reviewers have each looked at one of steps 1 to 4; their
reports and test files are in your folder. You look at the group as a whole: what the
steps do together, what no step reviewer could see, and whether the group may stand in
the default search as it is. You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/unb01/review`.

- `REVIEW/group/tree/`: a frozen copy of the package after the group (step 5 and the
  author's package "5b": eight tests of other files brought up to date), with a warm
  debug build, and with the four step reviewers' test files in
  `Tests/ZTronLPBranchAndBoundTests/ReviewUNB01Step{1,2,3,4}Tests.swift`.
  `cd REVIEW/group/tree && swift test --filter ZTronLPBranchAndBoundTests.UnboundedRelaxationTests`.
  Read and build here. To run a mutant you may edit a file under `Sources`; you must put
  every source file back byte for byte (originals in `REVIEW/group/scratch/`, `cmp` at
  the end; say in the report that you did). One build at a time; other agents build
  different copies on the machine.
- `REVIEW/group.diff`: the group's source and suite diff (before step 1 against step 5);
  `REVIEW/step5b.diff`: the eight expectation edits.
- `REVIEW/spec.md`: the group's rows and design §9.5.
- `REVIEW/authors/`: the author's brief and report (`report-unb01.md`: 10 open choices,
  the steps, "Step 5b", what was not checked).
- `REVIEW/steps/`: the four step reviews' reports (`stepK-report.md`). **Do not report
  their findings again**; say where you disagree with one, and where two of them
  together are worse than each alone.
- `REVIEW/lean/`: `UnboundedInteger.lean` (compiled) and its `REPORT.md`: a mixed-integer
  feasible point and an EXACT ray of the relaxation make the integer problem unbounded
  (rational data); a direction that is a ray only within a tolerance, a ray of another
  problem, a point that is not integer prove nothing.
- HiGHS (`/opt/homebrew/bin/highs`; source in
  `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`, read only) is the
  reference for domain picks: say what its MIP solver answers when the root relaxation
  is unbounded (read the source: `HighsMipSolverData`, the root LP's unbounded status),
  and run it on the models you judge.

## Judge first

1. **A false answer.** `.unbounded` where the mixed-integer problem has a finite optimum
   or no feasible point; `.infeasible` where it has a feasible point; a `primal` that the
   incumbent rule does not admit on the problem as given. By models of your own with an
   oracle (enumeration over a box for the integer part, the ray by exact arithmetic):
   pure-integer and mixed, minimization and maximization, an objective constant, free
   and one-sided integer columns, equality rows that make the integer problem infeasible
   while the relaxation is unbounded, a ray that touches only continuous columns, a ray
   that needs an integer column to move by a fraction per unit (the Lean file's common
   denominator), irrational-looking data in doubles (0.1, 1/3). **And the tolerance:**
   construct, if it exists, a model whose root ray passes `rayCheck` at its default
   tolerance and is not a ray in exact arithmetic, such that the answer `.unbounded` is
   false (the problem is bounded): that would be high. Say what `rayCheck` tolerates.
2. **The search without a limit of its own** (the author's open choice 1; step 3's
   reviewer has its test). Grade it for the group: which models are hit (an unbounded
   relaxation, no integer point, integer columns without finite bounds), is the default
   strategy `Automatic()` hit, what did the same model do before the group, what would a
   caller see (a call that does not return). What does HiGHS do on the same model? Name
   the smallest repair that keeps the table of §9.5 (a node or time budget of the
   feasibility search's own, then the old answer) and say what it would cost in healthy
   cases; the owner decides, nothing is repaired here.
3. **Unchanged elsewhere.** A model whose root relaxation is not unbounded: unchanged by
   one bit (status, objective, point, nodes, LP iterations, events, warnings), with one
   thread and several, with each presolve mode: by a fingerprint of your own over a
   seeded family, taken on `REVIEW/group/scratch/` copies of the three source files
   before the group (they are in `group.diff`'s minus side: rebuild them from the diff
   or ask nothing: the base files are in `REVIEW/base/`) against the tree.
4. **Every path that reaches the new code:** the facade (`Automatic`, the portfolio of
   group AUT-01: a member that answers `.unbounded` with a point, another that answers
   something else: which wins, and is the pair consistent?), `presolve: .reduce` (the
   old answer with a warning: is it consistent with `.boundsOnly`'s?), another root
   engine (`InteriorPoint`: where does the ray come from?), a warm start, cuts on, a
   node limit of 0, a time limit already passed, cancellation during the feasibility
   search, threads > 1, restarts, the runner (`Scripts/miplib/Sources/Runner/main.swift`:
   does it record a point on `.unbounded`, does its checker accept one?).
5. **The other targets:** the author ran the branch-and-bound target and the facade's.
   Run the Integration and Liveness targets' tests that can reach a search on a model
   with integer columns under a timeout of your own (`swift test --filter <suite>` with
   a watchdog: kill after 10 minutes and say which test was running), to see whether any
   test now does not end or changes its answer. Skip the corpus tests (no corpus in
   your folder).
6. **The author's open choices** (1 to 10) and the eight edited tests of "5b": each in a
   line, sound or not; for the eight: does the test still check what it was written to
   check? One test of the group is sensitive to the machine's load
   (`UnboundedRelaxationTests.aLimitOfTheCallerLeavesTheOldAnswer`: back within 10 s
   after a 0.5 s limit; it took 15.4 s in a loaded run): say whether the bound hides or
   shows a real delay, and what the test should assert.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user. A wrong
answer or a call that does not return on a model whose root relaxation is NOT unbounded
is critical. On a model whose root relaxation is unbounded: a false `.unbounded` or
`.infeasible`, an inadmissible point, a crash, a call that does not return where it
returned before is high; a healthy case left undecided where §9.5's table decides, a
false sentence in a doc comment (the author names `SolveStatus.infeasibleOrUnbounded`'s
comment in `Sources/ZTronLPCore/Solve/Status.swift` and `README.md` line 584: check that
they are in the tree and write their source-reading tests), a row not met as worded is
medium; the rest low.

Mutants: for the group as a whole name the one-line changes its tests and the step
reviewers' tests let pass (the table's rows swapped; the ray not checked; the ray
checked on the wrong problem; the point not admitted again; the zero objective not
zero; the option leaking into the outer search), and run those you can.

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/group/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01GroupTests.swift` with two suites:
   `ReviewUNB01GroupFindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewUNB01GroupConfirmationTests` (a green test for each thing you checked and found sound
   that the group's tests do not already pin, and for each surviving mutant a test that
   kills it). Run both; keep the output in `REVIEW/group/review.log`. Under a minute in debug in
   all.
2. **`REVIEW/group/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then the judge-first points;
   then what you checked and found sound, with what you ran; then the mutants table; then
   plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per judge-first point, the counts of your test file, what you did not
   check. No padding: no finding is an answer too.


## Added when the brief was handed over (this holds where it differs from the text above)

- **The four step reviews found (their tests are in your tree, red on purpose; do not
  report these again; reports in `REVIEW/steps/`):**
  - step 1, medium: the doc of `stopAtFirstIncumbent` (`BranchAndBound.swift` 332–337,
    `SearchTree.swift` 155–158) promises one status unconditionally.
  - step 2, **high**: with every cost zero every node's bound is 0, best-bound selection
    has nothing to choose by, and the search plunges along integer columns without upper
    bounds: on a FEASIBLE model (5 integer columns ≥ 0, 3 equality rows, the point
    (4, 8, 5, 5, 9)) the deterministic search for a point took 24,856 nodes in 10 s
    without a point, where the same rows with min Σx are optimal in 59 nodes; 2 of 150
    random feasible models hit the limit. The reviewer's repair idea, not built: an
    objective bounded below on the box instead of zeros (+1 where only the lower bound is
    finite, −1 for the mirror), measured on one model only.
  - step 3, **high**: the search for a point has no limit of its own (min −x,
    2x − 2y = 1 never returns without a caller's limit; before: under 0.5 ms);
    medium: `Status.swift` 12–17 and `README.md` 584–585 still say the search does not
    decide; low: with a wrapper engine that drops a row, a ray of another problem passes
    `rayCheck` within 1e-7 and a bounded model is answered `.unbounded`.
  - step 4, medium: two new doc sentences (`BranchAndBound.swift` 151–158) claim every
    `.unbounded` answer of an integer model has a point and a history entry (false under
    `.reduce`); low: the inner search's nodes and LP iterations are reported nowhere;
    low: `Scripts/miplib/run-panel.py` line 548 does not check the point of an
    `unbounded` answer.
- **What this leaves for you above all** (judge-first 2, now two findings that share a
  cause): say, for the owner, what the group does to the default search as it stands:
  which models now do not return without a caller's limit that returned before (both
  kinds: no integer point; a feasible point the zero-cost search does not find), how
  common they are in a seeded family of your own with unbounded integer columns (the
  step 2 reviewer measured 2 of 150), and what each of the repairs named would change
  (a budget of the search's own, then the old answer; an objective bounded below on the
  box; both), measured in your tree's scratch copy if you can (a scratch edit, put back
  byte for byte), on the two reviewers' models and on your family. Nothing is repaired:
  the owner decides. Also say what HiGHS answers on the two reviewers' models.
- One more point from step 4's reviewer, for judge-first 6: among the eight edited tests,
  seed 20084's point violates a row by 6.1e-5; check that answer.
- Step 2's reviewer, not run: with custom `presolveRules` without `.integerRounding`, a
  zero cost may let rule P4 fix a column at a fractional bound and give a false
  `.infeasible`: check it on a model.
- Your test file is
  `group/tree/Tests/ZTronLPBranchAndBoundTests/ReviewUNB01GroupTests.swift` (suites
  `ReviewUNB01GroupFindingTests`, red, one test per finding, each ending by itself, and
  `ReviewUNB01GroupConfirmationTests`, green). Your report is `REVIEW/group/report.md`,
  your log `REVIEW/group/review.log`.
- Failing on purpose in the tree, known: the finding suites of earlier groups, the four
  `ReviewUNB01Step…FindingTests`, and the wall-clock tests of Feasibility Jump under
  load. The whole branch-and-bound target takes several minutes: run suites by filter.
