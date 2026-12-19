# Review of one step of group PRE-14 (rule P7, duplicate rows: merge and postsolve)

You review ONE step of a group that adds a presolve rule to a linear and mixed-integer
solver package (Swift 6, Swift Testing). The step's id is the name of the folder this file
is in. The rows of the group, with what each step is to do and the test that says it is
done, are at the end of `spec.md`.

## Where you work

Only in this folder.

- `pkg/` is the package as it is after this step and no later one. Build, run, change and
  break it as you like. `swift test --filter 'ZTronLPCoreTests.PresolveTests'` runs the
  rule's suite and is green. Never run the whole `swift test`: other groups keep suites
  that are red on purpose.
- `before/`, `after/`, `step.diff`: the files this step changed, before and after it.
- `spec.md`: rule P7 of section 7.2 as it now stands (the paragraph "When a pair is
  merged, and when it is infeasible" was written before the build), the open questions
  31 to 33, and the six rows. `notes.md`: what earlier groups hand on, with the list
  "every later rule keeps". `DuplicateRowsMerge.lean`: the proof the rule cites, over the
  rationals (core Lean 4 at `/opt/homebrew/bin/lean`; no Mathlib).
- `author-report.md`: the author's own account of the step. Read the row and the code
  first and this last, as a list of claims to test, not as facts.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to judge

1. Does the code of this step do what its row says, and is it right in doubles and not
   only in the proof (infinite ends, λ < 0, a NaN, a stored zero, −0.0, a tiny or a huge
   ratio, a quotient that rounds, ends that cross by a rounding, a residual that is 0 in
   exact arithmetic and not in doubles or the reverse, `0·∞`)?
2. Does it keep what `notes.md` says a later rule must keep (how a row bound is written
   and its rounding recorded, how a row leaves, the step in every switch, the postsolve
   walk, one basic column per returning row)?
3. Does the row's test hold the row's claim? Find a change to this step's code that no
   test notices.
4. Are the sentences of the new comments true of the code?
5. Where the author took a decision the row leaves open: is it sound, and what follows
   from the other reading?

Judge this step. Something wrong in an earlier step or an older rule is worth one line
with its example; do not review the earlier steps again. Known and open, not yours to
find again: the open questions 31 to 33 of `spec.md` and the open findings `notes.md`
lists for the detection.

## What to hand back

One report as your final message, in plain sentences. Lead with the count of findings by
severity (critical, high, medium, low) and one line: can the step stand as it is.

- A finding: what is wrong, where (file and function), a smallest example with the numbers
  you measured, and a Swift Testing test that fails on the code as it stands and says what
  should hold. Put each test in `findings/` as a file that compiles inside
  `pkg/Tests/ZTronLPCoreTests`.
- A gap in the tests: the change to the code that no test notices (a diff in `mutants/`),
  and a test that passes on the code and fails on that change, with both runs in a log.
- A confirmation: what you checked and found right, and by which run or reading. Say
  "read, not run" where that is the case.
- Severity by consequence: a wrong answer returned as right is critical; a wrong status,
  dual or count, or a healthy case refused, is high; a weakness that needs constructed
  data is medium; wording is low.
- Say what you did not check.

Aim for 12 minutes; stop at 18 and report what you have. Do not repair anything: findings
and tests only. Leave `pkg/` with its sources as you found them (restore after a mutant)
and leave no process running.
