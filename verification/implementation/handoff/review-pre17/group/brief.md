# Review of group PRE-17: the order of a pass, the passes of the hashing rules, every plant at once, the statistics

You are the reviewer the row names for this group (Opus 5.5 at high effort; the whole
group: steps PRE-17.1 to PRE-17.4). The package is a linear and mixed-integer solver in
Swift 6 with Swift Testing. Its presolve (`Sources/ZTronLPCore/Model/`, the workspace in
`PresolveWorkspace.swift`) runs its rules in passes until a pass changes nothing
(`runPasses(stop:)`).

- **PRE-17.1** the order of a pass as §7.4 gives it: integer rounding and fixed columns; P1;
  P2 and P3; singleton rows; P4; P5 and P6; empty rows and columns; P7; P8. One line moved
  (P7, duplicate rows, ran after P1's test). `step17.1.diff`.
- **PRE-17.2** the hashing rules P7 and P8 run in the first two passes of a run only:
  `hashingPasses`, `hashingPassLimit`; test `hashingRulesRunAtMostTwice`. `step17.2.diff`.
- **PRE-17.3** a test only: `everyPlantAtOnceReachesAFixedPoint` (50 instances that hold
  every planted kind at once). `step17.3.diff`.
- **PRE-17.4** `Presolve.Statistics` complete for P2 to P8; test `statisticsCountThePlants`.
  `step17.4.diff`.

The four steps were built today by the authors the rows name, each in a scratch copy, and
applied by the session. None has been reviewed. `authors/` holds what each author reported,
with its own doubts: **test those doubts first**, they are the cheapest findings.

## Where you work

Only in this folder: `/private/tmp/claude-501/s/665872153694/scratchpad/pre17/review`.

- `pkg/` is a full copy of the package with the whole group applied. Build, run, change
  and break it as you like; run **one swift command at a time**, each wrapped in
  `caffeinate -i` (the machine sleeps when idle). The first build is a full one (about
  100 s). `swift test --filter ZTronLPCoreTests.PresolveTests` runs the presolve suite (it
  passes). `pkg/.corpora` is a link to the project's corpus files: read, never write.
  Suites that are red on purpose (open findings kept as failing tests) are the names in
  `logs/whole-before-the-review.red.txt`. The whole suite takes five to seven minutes: run
  a filter.
- `spec.md`: §7.4 of the design and the rows of PRE-17 as they stand.
- `step17.k.diff`: each step, sources and tests.
- `authors/PRE-17.k.md`: the authors' reports.

Do not write anywhere else. Do not touch `/Users/admin/Documents/ZTronLPOptimizer`. No
network, no downloads, no sub-agents, no git commands that change anything.

## What to look for

1. **A wrong answer first.** With the order moved and the hashing rules capped, does any
   run of the presolve return a reduced problem whose expanded optimum is not an optimum of
   the problem as given, or a verdict ("infeasible", "unbounded") the problem does not
   deserve? Use the planted families of `PresolveTests` (every kind's generator, and the
   50 instances of step 3), the netlib fixtures, and small problems of your own; compare
   the default rules with each rule taken out and with presolve off, through
   `Presolve.run` and through the engines' default solves where a difference shows.
2. **Step 2's claim against its row** ("at most two passes of a solve"). The count is on
   the workspace. `Presolve.run` builds a second workspace where an implied-free promise
   fails (`impliedFreePromisesHold()`): does such a call hash in more than two passes?
   Build the model and count. Does the cap ever leave a reduced problem that a later rule
   or the postsolve reads wrongly (a duplicate left in; a row P7 would have judged
   infeasible; a pair of columns P8 would have merged and whose bounds a rule then reads)?
   Is a verdict of P7 or P8 in passes 1 and 2 still returned?
3. **Step 3's test.** Does each of the 50 instances really hold every kind the row names
   (count what each rule fired on each instance)? Is "a fixed point within 20 passes" a
   claim the test would lose if the loop stopped early or ran to its limit? Is "the known
   objective to 1e-9" compared with a value known apart from the solver under test?
4. **Step 4's statistics.** For each of P2 to P8: is `fired` counted once per firing, in
   every branch that changes the workspace, and not where the rule returns a verdict or
   changes nothing? Do rows removed, columns removed and bounds tightened add up against
   the reduced problem's size (m and n before and after) on the planted families? Is
   anything counted twice across passes, or lost when a second workspace is built?
5. **Each step against its row** (`spec.md`), and **what the comments and the
   specification say against the code**, where a later step or a caller would rely on the
   sentence.

## Budget and what you hand over

About 20 minutes of work; at 30 minutes stop and report what you have (note `date` when
you start). One swift command at a time.

- `report.md`: findings by severity (critical: a wrong answer; high: a wrong claim a later
  step relies on, or a loss on healthy models; medium; low), each with where, what, the
  model, the numbers measured, and the test. Then gaps (what no test would notice), each
  with its test. Then what you confirmed and how. Then what you did not look at.
- `findings/<Name>FindingTests.swift`: each finding as a bare failing test in a suite of
  its own, red on purpose, no repair. `gaps/…GapTests.swift`: green tests that close a gap.
  `confirmations/…Tests.swift`: green tests of what you confirmed, where one is worth
  keeping. Every file compiles and runs in `pkg/` (say the filter and paste the result
  lines into `logs/`).
- Repair nothing. Your final message is the summary of `report.md`: the counts by severity,
  one line per finding, the files.
