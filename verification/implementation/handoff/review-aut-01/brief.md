# Brief: code review of group AUT-01 (`Automatic` as a portfolio on integer models), the whole group

You are the reviewer the specification names for this group (row AUT-01.5: "Opus 5.5 · high,
the whole group"). You change no file of the owner's checkout
(`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either, it may move on),
start no sub-agent, run no `git` command that writes, leave no background job, write
nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/aut01/review`.

- `REVIEW/tree/`: a frozen copy of the package after step 5, with a warm debug build.
  `cd REVIEW/tree && swift test --filter ZTronLPOptimizerTests.AutomaticPortfolioTests`.
  Read and build here. To run a mutant you may edit a file under `REVIEW/tree/Sources`; you
  must put every source file back byte for byte (keep the originals in `REVIEW/scratch/`
  and `cmp` at the end; say in the report that you did). Run one build at a time; other
  agents build different copies on the machine.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 5).
- `REVIEW/spec.md`: the group's rows with its Note, and design §9.4.
- `REVIEW/authors/`: the author's brief (`brief-aut01.md`) and report (`report-aut01.md`:
  its "Open choices" (5), the list for step 5, "Findings", "Not checked"), the brief of
  the test-only step 5.
- `REVIEW/logs/`: the red and green run of each step.
- HiGHS is no reference here (it has no CP-SAT); the references are the package's own
  `Portfolio` and `CPSAT` as they were before the group.

## What was built

`CPSAT.accepts(_:)` (true when the CP-SAT loader takes the model), a new
`Automatic.Choice.integerPortfolio` that `choice(for:)` returns when every column is
integer and CP-SAT accepts the model, and in `solve`: with two threads or more
`Portfolio([BranchAndBound(engine: Simplex(.primal), cuts: cuts), CPSAT()])`, below two
branch and bound alone with the warning "one thread: the integer portfolio was not used".
**This changes what the DEFAULT strategy does** on every pure-integer model that CP-SAT
accepts. No Lean file: the group states no new mathematical claim.

## Judge first

1. **A wrong answer in the default path is critical.** The portfolio picks its answer
   among its members: on pure-integer models of your own (a few thousand seeded small
   ones with an enumeration oracle, `IntegerEnumeration` in
   `Sources/ZTronLPTestSupport/Enumeration.swift`: feasible, infeasible, with large
   coefficients, with equality rows, with objective ties, with a time limit that only one
   member meets) does `Automatic()` with 2 and with 8 threads ever answer `.optimal` with
   an objective that is not the optimum, `.infeasible` on a feasible model, or a point
   that the model does not admit? Does it ever answer worse than `BranchAndBound` alone
   did (a status that was `.optimal` before and is now a limit, on models both members can
   solve)? CP-SAT scales data to integers: a model it "accepts" whose rounding changes the
   feasible set is the first place to look (the author's finding is of that family: CP-SAT
   cannot prove `2·Σx = 41` infeasible; it is known, do not report it again, but find out
   whether the rounding can make CP-SAT claim `.optimal` or `.infeasible` WRONGLY on an
   accepted model, which would now reach `Automatic`'s answer).
2. **What must not change:** an LP; a model with an integer and a continuous column; a
   model CP-SAT refuses; any model at one thread except for the warning. Check by the diff
   and by runs (status, objective, engine name, the analysis type the old tests unwrap).
3. **Limits and the loader** (rule L1 of the package: a limit is honoured): `choice(for:)`
   loads the model as CP-SAT does before the solve starts, outside the time limit and
   before `.started`, and `CPSAT().solve` loads it again (the author measured 2.45 s per
   load in debug on a model of 1.7 M nonzeros and wrote no test). Write the test: a time
   limit that the answer exceeds by the load. Cancellation during that load: is it seen?
   Memory: two loads at once?
4. **What the portfolio path loses** (the author's list, by reading only): the search's
   analysis and `finalBasis` when CP-SAT wins; half the threads and the memory limit for
   branch and bound; run-to-run identity of point, winner and events. For each: is there
   a caller in the package (the runner `Scripts/miplib`, the liveness tests, the facade's
   documented behaviour in the doc comments) that relied on it? A doc sentence that is now
   false is a finding with a source-reading test.
5. **The author's open choices** (1 to 5): each in a line, sound or not, and what the
   other reading costs. Above all 1 (the row's test model was replaced: is the replacing
   model a fair test of "automaticProvesWhatCPSATProves", and does the row's own model
   fail for the reason the author gives?) and 2 (the warning is in `warnings` and also an
   event).
6. **Events and the single `.finished`:** with the portfolio, does a caller's sink see
   `.started` once and `.finished` once, in order, and incumbents that are admitted points
   of the model? With one thread?

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user: critical is
a wrong answer in a default path (this group is one); an answer lost that the old default
gave (a crash, a hang, a limit where there was an optimum) is high; a limit not honoured,
a false sentence in a doc comment or a row not met as worded is medium; the rest low.

1. **The tests**: for each step's tests name a mutant of the code they let pass, if there
   is one, and run it if you can (for instance: `accepts` always true; the choice made
   without asking `accepts`; the portfolio built with one thread too; the members in the
   other order; the warning missing; `cuts` not handed to the member; a mixed model sent
   to the portfolio).
2. **The doc comments and the rows**: a sentence that is false after the group; a row's
   "done when" that the tests do not meet as worded (row 3's model is one: known).

## What you hand back

1. **Tests, in the frozen tree** (they will be copied into the checkout as they are):
   `REVIEW/tree/Tests/ZTronLPOptimizerTests/ReviewAUT01Tests.swift` with two suites:
   `ReviewAUT01FindingTests` (one bare failing test per finding, red on the tree as it is,
   with a comment that says what fails and by how much; a wording finding gets a test that
   reads the source file and fails while the stale sentence is there) and
   `ReviewAUT01ConfirmationTests` (a green test for each thing you checked and found sound
   that the group's tests do not already pin, and for each surviving mutant a test that
   kills it). Run both; keep the output in `REVIEW/review.log`. Under a minute in debug in
   all.
2. **`REVIEW/report.md`**: findings first, the most serious first, each with a grade, the
   file and line, what happens with the numbers, how you know (ran it / read it), the
   smallest repair you would make, and the name of its test; then the judge-first points;
   then what you checked and found sound, with what you ran; then the mutants table; then
   plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), one line per judge-first point, the counts of your test file, what you did not
   check. No padding: no finding is an answer too.


## Added when the brief was handed over (this holds where it differs from the text above)

- **A finding from step 5, yours to pin down (do this first).** The existing test
  `LargeIntegerBoundsTests.anOptimalPointStaysInsideLargeIntegerBounds`
  (`Tests/ZTronLPOptimizerTests/LargeIntegerBoundsTests.swift`), green before the group,
  failed in both runs of step 5's author: `Automatic, max x in [10000000000.0,
  10000000100.0]: optimal [10000000001.0]` — one integer column, no rows, maximize x: the
  answer is `.optimal` with a point 99 below the optimum; `BranchAndBound()` alone gives
  the bound. The group's author saw the same test pass (so it depends on the run: which
  member of the portfolio answers first). Find: which member gives that point and why
  (CP-SAT's scaling of the objective or of the bounds at 1e10; a relative gap that 99 in
  1e10 falls under; the portfolio's choice between two `.optimal` answers); whether the
  package's documented contract for `.optimal` (the gap options of `SolveContext`, the
  doc comments, the gap tests in `FacadeTests.swift`) allows that answer or not; from which
  magnitude it happens (1e6, 1e7, …, 1e12; minimize as well as maximize; with rows); how
  often by run (20 runs at 2 and at 8 threads); and whether `CPSAT()` alone and
  `Portfolio([BranchAndBound(…), CPSAT()])` alone gave it before the group (then the
  defect is older and the group brought it into the default). Its bare failing test goes
  into your finding suite, made as deterministic as the cause allows (if CP-SAT alone
  shows it, test `CPSAT()` alone and `Automatic()` both). Grade it by what a user of
  `Automatic()` gets.
- Step 5's result (Sonnet 5.5 · high): `AutomaticTests.runsTheChosenEngineAndErasesItsAnalysis`
  now sets `context.threads` and asserts both sides; a new
  `aMixedModelRunsBranchAndBoundAloneAtAnyThreadCount`. The target's run: 69 tests, 2
  failing: the author's kept finding (`AutomaticPortfolioFindingTests`, known) and the
  test above. So row 5's "`swift test --filter ZTronLPOptimizerTests` passes" is not met.
- Failing on purpose in the tree, known, not to be reported again: the finding suites of
  earlier groups (`…FindingTests`) in the other targets.
- Your test file is `tree/Tests/ZTronLPOptimizerTests/ReviewAUT01Tests.swift` (suites
  `ReviewAUT01FindingTests`, red, one test per finding, and `ReviewAUT01ConfirmationTests`,
  green). A finding about a sentence gets a test that reads the source file and fails
  while the sentence stands. A finding that depends on the run gets a test that repeats
  the run often enough to be red nearly always, and says how often it was red in 20 runs.
