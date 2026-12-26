# Brief: code review of step MPR-02.2 (branch and bound on the reduced problem), this step alone

You are the reviewer the specification names for this step (row MPR-02.2: "Opus 5.5 ·
high, this step"). Five other reviewers look at the other steps of the group at the same
time, each in a copy of its own, and a review of the whole group follows: stay on this
step's change, and on what it breaks or leaves unsaid in the code it touches.

`REVIEW` = `/private/tmp/claude-501/s/642156962994/scratchpad/mpr02/review`,
`MINE` = `REVIEW/step2`.

- `MINE/tree/`: your own frozen copy of the package **after step 7** (all the group's code; step
  8 adds a corpus test alone). Read and build only here (`cd MINE/tree && swift test --filter ZTronLPBranchAndBoundTests.ReducedSearchTests`;
  the first build takes several minutes, and the machine is shared with five other
  builds: be patient, run one build at a time, and prefer reading to building where
  reading settles it). To run a mutant you may edit a file under `MINE/tree/Sources` and
  must put it back byte for byte (originals in `MINE/scratch/`, `cmp` at the end).
- `MINE/step.diff`: this step's diff (the kit of the step before against this step's kit).
  `REVIEW/group.diff`: the whole group's, for context.
- `REVIEW/spec.md`: the group's rows and design §7.7 and §4.1. Your row is MPR-02.2.
- `REVIEW/authors/`: the author's brief (`brief-02.md`) and report (`report-02.md`: read
  the "open choices" at its head and the section of step 2), and the papers of the group
  before (`mpr01/`: what mode `.reduceMILP` does, what was decided, what is known and kept
  as failing tests; **do not report those again**).
- `REVIEW/logs/`: the red and green runs of each step.
- Do not read from or write to `/Users/admin/Documents/ZTronLPOptimizer`. No sub-agent, no
  `git` command that writes, no background job left.

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user. The default
search (`presolve: .boundsOnly`) must not have changed by one bit: a change there that
gives a wrong answer is critical. `presolve: .reduce` is not a default: a wrong answer there
(a point that violates the original problem beyond the incumbent rule's tolerance, a wrong
status, a worse "optimal" objective than the model's optimum, a bound above the optimum for
a minimisation) is high; an answer lost (crash, hang, a false "infeasible") is high; a false
sentence in a doc comment or a row not met as worded is medium; the rest low.

1. Does the step do what its row says, as worded? Where the author took another reading
   (its "open choices"), is that reading safe, and what does the other reading cost?
2. Index spaces: after this step, does anything read the original problem with a reduced
   index or the reverse (columns, rows, bases, bound changes, cuts, heuristics' points,
   pseudocosts, events, warm starts, the root analysis)? A sequence run in your tree on a
   model where the presolve removes a column in the middle is worth more than an argument.
3. Objectives and bounds: the constant of the removed columns in every number a user sees
   (`objectiveValue`, `bound`, `gap`, events, `incumbentHistory`), under minimisation and
   maximisation.
4. The step's tests: do they meet the row's "done when" as worded? Name a mutant of this
   step's code that they let pass, if there is one (one-line change; run it if you can).
5. Anything the step makes false elsewhere (doc comments, `HANDBOOK`-style sentences in
   comments, another test's description).

## What you hand back

1. One test file, in your tree (it will be copied into the owner's checkout as it is):
   `MINE/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step2Tests.swift` with two
   suites: `ReviewMPR02Step2FindingTests` (one bare failing test per finding a test can
   show, red on the tree as it is, with a comment saying what fails and by how much) and
   `ReviewMPR02Step2ConfirmationTests` (a green test for each thing you checked and found
   sound that the group's tests do not pin, and one that kills each surviving mutant). Run
   it; keep the output in `MINE/review.log`. Under 30 seconds in debug in all. If you have
   neither a finding nor a confirmation worth a test, write no file and say so.
2. `MINE/report.md`: findings first, the most serious first, each with a grade, file and
   line, what happens with the numbers, how you know (ran it / read it), the smallest
   repair you would make, and its test's name; then what you checked and found sound; the
   mutants; plainly what you did not check.
3. Your final message: **at most 25 lines**: one line per finding (grade, where, what, its
   test), the counts of your test file, what you did not check. No finding is an answer
   too; do not pad.
