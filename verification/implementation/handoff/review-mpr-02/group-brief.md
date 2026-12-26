# Brief: code review of group MPR-02 (branch and bound on the reduced problem), the whole group

You are the reviewer the specification names for this group (row MPR-02.8: "Fable 5.2 ·
xhigh, the whole group"). Six reviewers have each looked at one step (1 to 6) alone; you
look at the group as a whole: what the steps do together, what no single step owns, and
whether the step reviewers' most serious findings are what they say. You change no file of
the owner's checkout (`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it
either, it may move on), start no sub-agent, run no `git` command that writes, leave no
background job, write nothing in `/tmp`.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr02/review`,
`MINE` = `REVIEW/group`.

- `MINE/tree/`: your frozen copy of the package after step 8, with the six step reviewers'
  test files in (`Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step<k>Tests.swift`). Read
  and build only here (`cd MINE/tree && swift test --filter ZTronLPBranchAndBoundTests.ReducedSearchTests`;
  the debug build is warm, a release build is not: build release only if a finding needs
  it). To run a mutant you may edit a file under `MINE/tree/Sources` and must put it back
  byte for byte (originals in `MINE/scratch/`, `cmp` at the end; say in the report that you
  did). One build at a time; another agent may be building elsewhere on the machine.
- `REVIEW/group.diff`: the group's whole diff (before step 1 against after step 7; step 8
  adds the corpus test in `Tests/ZTronLPIntegrationTests/CorpusTests.swift`).
- `REVIEW/spec.md`: the group's rows, design §7.7 and §4.1.
- `REVIEW/authors/`: the author's brief and report (`report-02.md`: its "Open choices",
  "Findings", "Not checked"), and the papers of the group before (`mpr01/`).
- `REVIEW/steps/step<k>-report.md`: the six step reviews. **Their findings are known: do
  not report them again.** Say only where one is wrong, graded wrongly, or wider than its
  reviewer saw.
- `REVIEW/logs/`: the red and green runs of each step and step 8's corpus runs.
- HiGHS v1.16.1's source: `/private/tmp/claude-501/s/894850763072/scratchpad/pre22/HiGHS`;
  `/opt/homebrew/bin/highs --presolve on|off <model.lp>` runs a model. It settles a doubt
  about what a solver should answer.

## What was built

`BranchAndBound(presolve: .reduce)` (`enum MILPPresolve { boundsOnly, reduce }`, default
`.boundsOnly`): the root presolve runs in mode `.reduceMILP` under `Rules.milp` (less what
the caller removed from `presolveRules`), the tree searches the reduced problem, every
candidate is expanded and admitted on the problem as given (`TreeSearch.offer`; a point the
original refuses is dropped and counted, with one warning), objectives in events, history
and answer are the original's, the root analysis is expanded where it can be
(`enum ReducedRoot`), the outcomes of the presolve (`.solved`, `.infeasible`, an unbounded
column with its ray check) are answered, and two tests (determinism; ten MIPLIB 3 models
at their published optima under both engines).

## Judge first

1. **Step 4's high finding** (`REVIEW/steps/step4-report.md`, finding 1): with a free
   column singleton of cost 1e14, `.reduce` answers "optimal" 0.30 where the optimum is
   0.29; the reviewer puts the cause in rule P6's cost update (cancellation). Rule P6 is
   also a member of the DEFAULT presolve of a linear program (`Presolve.run(lp)`, mode
   `.full`, which every simplex and interior-point solve of an LP goes through unless
   switched off). **Does the same cancellation give a wrong optimum on a plain linear
   program in the default path?** Build the LP twin of that model (and a few with other
   scales: cost 1e10, 1e12; entry 1e-3), solve it with the default `Simplex(.dual)` and
   `Simplex(.primal)`, compare with presolve off and with HiGHS. A wrong LP optimum in the
   default path is critical and is the first line of your report; if the LP path is sound,
   say why the mixed-integer path is not (what differs).
2. **The author's open choices** (report-02.md, "Open choices" 1 to 8), each in a line:
   sound or not, and what the other reading would cost. Above all choice 1: a search left
   without any point after a drop answers `.numericalFailure`; the model of §13.17 item
   57 (b) (`ReducedSearchFindingTests`) ends that way although `.boundsOnly` finds 0.55.
   What would the fallback "run again with `.boundsOnly`" cost, and is there any state in
   the search object that a second run would inherit?
3. **A candidate dropped while another is kept**: no model of the group has one (the
   author and step 3's reviewer read the code only). Build one (a reduced problem with two
   integer points of which the better one expands outside the original by more than the
   tolerance: the family of item 57 (b) with a second branch) and say what the search
   answers: the status, the objective, the bound (the bound must not pass the model's
   optimum; "optimal" must not be claimed below a dropped point's value unless the kept
   point is optimal for the model).

## What to look for across the steps

Grade each finding critical, high, medium or low by what can happen to a user. The default
search (`presolve: .boundsOnly`) must not have changed by one bit: a change there that
gives a wrong answer is critical. `presolve: .reduce` is not a default: a wrong answer
there is high; an answer lost (crash, hang, a false "infeasible") is high; a false sentence
in a doc comment or a row not met as worded is medium; the rest low.

1. **`.reduce` with the rest of the search switched on**: cuts (`cuts: .default` and each
   family: the cut rows are rows of the reduced problem; are they ever read with original
   indices, kept across a restart, or checked against the original?), the heuristics
   (Feasibility Jump, rounding, diving: do they offer points in the reduced space only?),
   several workers, `deterministic: false`, node, time and memory limits (what the answer
   says when a limit ends the run after a drop), `Gap` settings, maximisation, an
   objective constant, the interior point as node engine, a `Conditioned` or `Portfolio`
   wrapper if the package has one.
2. **Everything a user reads after a `.reduce` run**: `primal` (length n of the original,
   integer columns whole, within bounds), `objectiveValue`, `bound`, `gap`, `status`,
   `incumbentHistory`, events, `warnings`, `rootAnalysis`, `finalBasis`, `statistics`
   (node and iteration counts, presolve counts: of which problem?), `violation`.
3. **The presolve's outcomes**: `.solved` (no column left), `.infeasible`, unbounded
   column (ray holds / does not hold), a presolve that removes every row but not every
   column, an LP without integer columns given to `BranchAndBound(presolve: .reduce)`, a
   model with n = 0 or m = 0.
4. **Step 8 and step 7**: is the corpus test's claim as strong as the row's ("the published
   optimum under both engines")? Does the determinism test compare enough (bits of the
   point, counts, the history)? Name what a mutant could change without either noticing.
5. **The rows as worded** against the code and tests, step by step, where the step
   reviewers did not already say it.

## What you hand back

1. **Tests, in your tree** (they will be copied into the checkout as they are):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02GroupTests.swift` with two
   suites: `ReviewMPR02GroupFindingTests` (one bare failing test per finding, red on the
   tree as it is, with a comment that says what fails and by how much; a wording finding
   gets a test that reads the source file and fails while the stale sentence is there, as
   `ReviewMPR02Step3Tests.swift` does) and `ReviewMPR02GroupConfirmationTests` (a green
   test for each thing you checked and found sound that no test pins, and one that kills
   each surviving mutant). If judge-first point 1 shows a wrong LP optimum, its test goes
   to `MINE/tree/Tests/ZTronLPSimplexTests/ReviewMPR02LPFindingTests.swift` (suite of the
   same name). Run them; keep the output in `MINE/review.log`. Under a minute in debug in
   all.
2. **`MINE/report.md`**: findings first, the most serious first, each with a grade, file
   and line, what happens with the numbers, how you know (ran it / read it), the smallest
   repair you would make, and its test's name; then the judge-first points; then what you
   checked and found sound, with what you ran; the mutants; plainly what you did not check.
3. **Your final message: at most 45 lines**: one line per finding (grade, where, what, its
   test), the three judge-first points, the counts of your test file, what you did not
   check. No padding: no finding is an answer too.
