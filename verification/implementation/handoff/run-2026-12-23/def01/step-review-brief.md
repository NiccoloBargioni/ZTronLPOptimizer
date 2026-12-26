# Brief: review of ONE step of group DEF-01 (D1: certified postsolve)

You are the reviewer the specification names for one step ("Opus 5.5 · high, this step";
the run uses the current Opus) of a Swift 6 LP/MILP solver package. Your step number `k`
(1 to 7) is in the message that sent you here. **State your exact model id in the first
line of your final message.** The owner is away; these rules are fixed.

The group puts a check on every LP solve that went through presolve, in the default: after
postsolve the expanded point, duals, reduced costs and basis are measured on the original
problem (steps 1 to 3); a violation starts a second solve without presolve from the
expanded basis, under the rule "a second answer may only improve on the first" (4); a
fault hook proves the repair works (5); the interior point gets the same (6); with the
audit asked, presolve keeps the state before each step so that intermediate problems can
be rebuilt (7) and postsolve replayed step by step (8, reviewed by someone else). **Two
failures to look for above all: a healthy answer that the new check repairs, replaces or
fails (the owner's rule: a safety check must not refuse a healthy case), and a measure
that passes the violation it is named for.**

## Where you read and work

`S` = `/private/tmp/claude-501/s/149215044765/scratchpad/def01`, `V` = `S/review`,
`G` = `V/step<k>`, `TREE` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu06/review/tree`.

- `G/step.diff`: **your step: what kit k changed against the state before it.**
  `S/kits/DEF-01.<k>` (cumulative whole files after your step), `S/kits/DEF-01.<k-1>`
  (before; for k = 1 `S/base`). Other steps have their own reviewers: a defect wholly in
  another step's lines is one line in your report ("seen in step j"), not a finding of
  yours, unless your step makes it reachable or rests on it.
- `V/spec.md`: the eight rows, design §13.1, and §4.2 (the rule the repair of step 4
  follows). The whole specification may be read at
  `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (reading only).
- `S/authors/report.md`: the author's account: **read the section of your step and the
  list of open choices in the author's final message below first.** An open choice is not
  a finding by itself: judge it, and say in one line each whether you would keep it.
  `S/logs/DEF-01.<k>-red.log`, `-green.log`. `/private/tmp/claude-501/s/149215044765/scratchpad/briefs/def01.md`:
  what the author was asked.
- **`TREE` is shared by the seven step reviewers and is at the state after step 8** (all
  eight steps; built in debug, warm). The machine is overloaded (swap nearly full), so
  there is one tree and **one reviewer at a time builds or runs in it**:
  - `zsh /private/tmp/claude-501/s/149215044765/scratchpad/tools/def01_lock.sh take <k>`
    before any `swift` command (it waits up to 9 minutes and prints `WAIT` if the lock is
    still held: call it again; give the Bash call a timeout of 600000);
    `… def01_lock.sh release <k>` right after. **Hold the lock for one build and its
    runs, at most 12 minutes, then release and think without it.** Read, plan and write
    your tests before you take it. A lock older than 25 minutes is broken by the next
    reviewer and the sources put back.
  - Your test file is `Tests/ZTronLPSimplexTests/ReviewDEF01Step<k>Tests.swift` (step 6:
    `Tests/ZTronLPInteriorPointTests/ReviewDEF01Step6Tests.swift`). Write it in `G/` and
    copy it into `TREE` only under the lock. It stays in `TREE` only if it compiles: a
    build that fails in your file: take your file out before you release. A build that
    fails in another reviewer's file: move that file to `V/broken/`, say so in your
    report, build again.
  - Under the lock: `cd TREE && swift build --build-tests 2>&1 | tail -30` (one build;
    with only a test file changed it takes one to four minutes on this machine), then
    `swift test --skip-build --filter '<suite or test>' 2>&1 | tail -40`. **Filters only,
    never a whole test target.** The group's tests: `CertifiedPostsolveTests`,
    `CertifiedPostsolveInteriorPointTests`; older ones that touch your step:
    `ScalingOptimalityTests`, `DualLoopTests`.
  - **Source mutants**: few (at most four in all), only under the lock, several in one
    build where they do not hide each other, prefer a mutant written in test code;
    `release` puts every source file back from the reference (`V/ref`) and prints
    `RESTORED` for each: after your last mutant build once more before you release, so
    that the next reviewer finds a built clean tree. Never change `V/ref`.
- Because the tree holds all eight steps, a test of yours runs the later steps' code too
  (for step 3 the repair of step 4 is active, for step 1 the basis tests of step 2):
  attribute what you see to the step whose lines cause it, by the diffs.
- Do not write to, or run any command in, `/Users/admin/Documents/ZTronLPOptimizer`.
  Write only under `G` and your one test file in `TREE`. No git command that changes
  anything, no downloads, no sub-agent, no background job left, no `lean`/`lake`/`elan`.

## The author's open choices (its final message)

1. Row 7's capture is not in `PresolveWorkspace.record` (a file the author was told not
   to touch): an overload `record(_ step: Presolve.Step, …)` in the new
   `PresolveWorkspace+Snapshots.swift` that calls with a step resolve to; it records
   through the original and leaves the state in a task-local trail bound by
   `Presolve.run`. Cost: one task-local read per recorded step in every presolve run.
2. Row 4: (a) a violation that the reduced answer already has on the reduced problem is
   not repaired (STB-02's kept near miss); (b) STB-02's 7-argument `resolved` is called,
   the postsolved answer as a near first answer, so a certified infeasible or unbounded
   claim of the second solve replaces it, where the row says "else the first answer";
   (c) the kept answer carries both solves' counts.
3. Row 3: "`postsolveChecks == 1` per solve on 60 planted" is false for 5 seeds (15, 22,
   37, 46, 50: presolve's ray refused, answered without presolve, 0 checks). Not
   measured: a solve with no recorded step, a problem with its own scale factors.
4. Row 5: step 0 of every planted instance is a fixed column, which restores no dual; the
   hook is put on the step whose turning moves the expanded duals most. The row's
   `expandDuals` is `expandDual`.
5. Row 6: the test is in a new file of the interior-point test target; 28 of 30 measured
   and repaired with the hook. A point without basis is measured by the primal part and
   the dual part read at each column's and row's bounds, default tolerances.
6. Row 8 (not yours). 7. Steps 4 and 7 ran over 8 minutes by the wall under load.

The author's numbers on clean answers (share of each limit, 1 = at the limit): 60 planted
and 13 netlib far below 1; the whole Simplex target, 3,692 answers: primal 0.75 (a test
built at tolerance 1e-16) and 0.5, dual 4.1e-6, complementarity 7.3e-5, basic count 0;
second solves without a planted fault: 0. These are claims: check the ones your step
rests on.

## Grades

- **critical**: with the package's defaults a solve returns a wrong answer because of
  this group's code (a wrong status, an objective beyond tolerance, a point that is not
  feasible called optimal, a right first answer replaced by a wrong second one).
- **high**: a healthy answer is repaired, replaced by a failure or a warning, or made
  much slower by the check (a false alarm: give the instance and the measured value
  against its limit); the measure passes a violation of the kind it is named for on a
  case that can arise (a wrong sign rule, a row or a column class it skips, a status it
  does not read, a tolerance scaled by the wrong quantity); a result that differs by one
  bit with the hooks off where the row says nothing changes (step 3; the pins of
  `DualLoopTests`); a test that stays green with the thing it names broken, where the
  thing matters.
- **medium**: false sentences in comments or documentation; a row's "Done when" not met
  as written; a cost in the default path that is measurable (say the seconds, debug).
- **low**: the rest.
Say RAN or read for each, with the command and its output.

## What to do

1. **The row against the code**: every clause of "Do" and "Done when" of row DEF-01.<k>,
   one line each: met, met differently (how), not met.
2. **The mathematics of your step's lines, by hand**: for steps 1 and 2 the definition of
   each measure (which sign of a reduced cost is wrong at a lower bound, an upper bound,
   a free and a fixed column, a basic one; rows as well as columns; a maximization
   problem; an infinite bound; what each limit is relative to) against §13.1 and against
   what `Simplex.unscaledViolation` did before; for step 3 where the measure is taken
   (on `original`, in the caller's units, after every expansion) and that nothing of the
   answer changes; for step 4 the table of §4.2 line by line against the calls; for
   step 5 which dual a step restores; for step 6 what "any other point" is measured by;
   for step 7 that the rebuilt problem is the problem before the step (bounds, row
   sides, costs, the constant, the active flags; a doubleton equation; modes other than
   `.full`; the budget's edge).
3. **Attack your step's own lines** with cases you write (small LPs by hand, and a
   seeded family: the tests' own `planted` helper where it fits): degenerate optima, a
   free column, a fixed column, a ranged row, an equation, an empty row or column, a
   maximization, a problem presolve solves alone, a problem presolve removes nothing
   from, tolerances at the edge both ways (just inside the limit is clean, just outside
   is caught), a loose and a tight caller tolerance, a time or iteration limit that ends
   the second solve of step 4 early (what does the caller get), a problem with its own
   scale factors.
4. **The step's tests**: for each, one mutant of the step's code that should turn it
   red; say which survive.

## What you hand back

1. Findings as failing tests, confirmations as passing ones (the owner's rule: a test
   for everything found; a claim "this cannot be tested" gets its test attempt too). In
   your one Swift test file: suite `ReviewDEF01Step<k>FindingTests` (one bare failing
   test per finding, red now, named by what should hold, no `#require` before the
   expectation that must be seen red) and `ReviewDEF01Step<k>ConfirmationTests` (green:
   what you checked and found right, the mutants you killed as far as a test can hold
   them). A copy of the file in `G/`. The output of your last run of both suites in
   `G/review.log`.
2. `G/report.md`: findings by grade (file, line, test, RAN or read, the command and its
   output); the table of item 1; your one-line judgment of each open choice that is your
   step's; what is sound; mutants and which survived; the smallest repair seen for each
   finding (NOT built); what you did not check.
3. A final message of at most 30 lines: model id first; findings by grade with test
   names; the row's clauses that are not met; what you did not check.
