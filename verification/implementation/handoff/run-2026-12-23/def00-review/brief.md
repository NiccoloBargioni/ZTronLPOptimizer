# Brief: review of the whole group DEF-00 (the audit switch and the defense record)

You are the reviewer the specification names for the group (row DEF-00.6: "Opus 5.5 ·
medium, the whole group"; the run uses the current Opus) of a Swift 6 LP/MILP solver
package. Six small steps built the plumbing that fifteen later defense groups stand on:
`AuditOptions` and two fields of `SolveContext` (1), `DefenseEvent` with thirteen kinds
(2), `SolveRecord.defenses` and its forwarding (3), `DefenseLog` (4), the simplex engine's
log and how `Simplex` carries it into the analysis (5), the search tree's log and the
record of `BranchAndBound.search` (6). **State your exact model id in the first line of
your final message.**

## Where you read and build

`G` = `/private/tmp/claude-501/s/149215044765/scratchpad/def00/review`,
`TREE` = `/private/tmp/claude-501/s/642156962994/scratchpad/lu05/review/group/tree` (the
folder's name is old).

- `TREE`: the package after step 6, with a debug build from yesterday's state (the first
  build recompiles most targets; the machine is heavily loaded by other agents: be
  patient, one build at a time, `swift build --build-tests` once, then
  `swift test --skip-build --filter <...>`). Write test files there; change SOURCES only
  as mutants, restored afterwards (`G/scratch/` holds the nine source files of the group
  as built: `cmp`). Filters only, never a whole test target.
- `/private/tmp/claude-501/s/149215044765/scratchpad/def00/kits/DEF-00.1` … `.6`
  (cumulative whole files), `…/def00/base` (the state before the group), `…/def00/logs`
  (the author's red and green logs, failing names per target before and after, lint
  logs), `…/def00/authors/report.md` (read it first: its open choices are known and are
  not findings by themselves; judge them).
- `G/spec.md`: the rows and design §13.0. The whole specification may be read at
  `/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md` (the later DEF groups,
  line 5571 on, say what will be recorded and where).
- Do not write to, or run any command in, `/Users/admin/Documents/ZTronLPOptimizer`
  (reading the specification is allowed; tests read corpus files through `TREE/.corpora`).
  Write only under `G` and `TREE`. No git command that changes anything, no downloads, no
  sub-agent. Leave no background job.

## Grades

- **critical**: a wrong status or objective returned as right by a configuration a caller
  gets without hand-driving the engine, where the code before the group was right; state
  of one solve seen by the next.
- **high**: a healthy problem refused, failed or much slower than before the group; an
  event that a later defense records and that a caller of `Simplex()`,
  `BranchAndBound()`, `Automatic()` or `Portfolio` then does NOT find in
  `analysis.defenses` (the record exists to be read: a silent loss on a public path is
  the failure this group is there to prevent); a test that stays green with the thing it
  names broken, where the thing matters.
- **medium**: false sentences; a row's "Done when" not met; costs; weaker older tests.
- **low**: the rest.
Say RAN or read for each, with numbers.

## What is yours

1. **Every path from a log to a caller.** `SolutionAnalysis.defenses` has a default `[]`
   in a protocol extension: every analysis type that wraps another, or builds its own
   `SolveRecord`, and does not forward the field, reports none without a compile error.
   List every type that conforms to `SolutionAnalysis` in the package (all targets:
   Simplex, InteriorPoint, BranchAndBound, CPSAT, Optimizer with `Automatic`,
   `Portfolio`, the decorators, the erasers) and say for each whether an event recorded
   below it reaches the caller; one confirmation test per forwarding path that works, one
   bare failing test per path that drops the events. The author reports as not wired:
   events of engines inside the search (workers, root analysis, the nested feasibility
   search); `SimplexEngine.solve` / `analysis(from:)`. Say which later rows (DEF-01 to
   DEF-16, by reading their rows) record at a place that is not carried today.
2. **The log itself** (step 4): merge and cap together (two logs of 32 distinct events
   merged: what is held, what is `dropped`); the order of first firing after a merge;
   equality of events (kind and detail: a detail with a number in it makes every firing
   distinct: is the cap then the only bound, and what do the warnings look like at the
   cap: is the dropped count said to the caller at all?); `warnings.count ==
   events.count` at and beyond the cap.
3. **`Simplex` and its second runs** (step 5): the log across the second run after a
   refused answer, across the three returns to a solve without presolve, and in
   `postsolved`: is an event counted or warned twice (the engine's log is "over its
   life" and is merged after every run: a kept engine that solves many nodes); is a
   warning line of an event appended twice to `warnings` on any path; does a solve that
   THROWS or ends by a limit lose the events recorded before it.
4. **One solve's state seen by the next.** `Simplex.faults` is a stored `package var` of a
   public value type: does it change `Simplex`'s equality, hashing or `Sendable`
   behaviour, or any place that copies a `Simplex` (the node engine of the search, the
   portfolio)? `BranchAndBound.plantedDefenses` likewise. Two solves in a row with the
   same `Simplex` value and with the same kept engine: the second solve's record must not
   hold the first's events unless the engine is the same and the design says "over its
   life": say what a caller of the search sees.
5. **`finished(…)` became `async`** (step 6, 17 call sites): any suspension point that
   was not there before, between the moment the answer is decided and the record is
   built (a worker still running that records, or changes the summary, after the read)?
   The planted events are recorded before the root LP: are they also in the record on
   every early return (infeasible by presolve, unbounded root, the root alone optimal, a
   limit at the root, cancellation)? One test per return you can reach.
6. **With nothing recorded, nothing changes by one bit**: warnings, status, objective,
   iteration counts on 200 seeded LPs and 100 small integer models, `TREE` against the
   code before the group (put the base's nine files in as a mutant and back; the four
   new test files do not compile against the base: move them aside for that build).
7. **The rows' sentences**: step 2's thirteen kinds against the group's note; step 1's
   `nested()` and `silenced()`; step 3's "every existing call site compiles unchanged";
   step 6's "`Scripts/lint.sh` passes" (the author: exit 1 before and after, findings
   equal: compare `def00/logs/lint-base.log` with `DEF-00.6-lint.log` line by line and
   say whether the group added a line).

## What you hand back

1. `TREE/Tests/ZTronLPBranchAndBoundTests/ReviewDEF00GroupTests.swift` (and files of the
   same name in other test targets where a test belongs there), with suites
   `ReviewDEF00GroupFindingTests` (one bare failing test per finding, red on the tree,
   named by what should hold) and `ReviewDEF00GroupConfirmationTests` (green: what you
   checked and found right, the mutants you killed). Under 60 s each in debug. Copies of
   the files and their output in `G/tests/` and `G/review.log`.
2. `G/report.md`: findings by grade (file, line, test, RAN or read, numbers); the table of
   item 1; what is sound; mutants; the smallest repair seen for each finding (NOT built);
   what you did not check.
3. Sources of `TREE` restored (`cmp` with `G/scratch`), no job left: say so.
4. A final message of at most 30 lines: model id first; findings by grade with test
   names; the table of item 1 in short; what you did not check.
