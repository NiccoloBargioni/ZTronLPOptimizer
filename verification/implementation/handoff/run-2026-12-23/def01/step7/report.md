# Review of step DEF-01.7 (the snapshots of an audited presolve run)

Reviewer model: claude-opus-5-6. Tree: state after step 8. No critical, no high finding.
Commands: `swift build --build-tests` (exit 0), `swift test --skip-build --filter 'ReviewDEF01Step7'`
(17 tests: 5 finding tests red, 12 confirmations green; output in `review.log`). Every item below is RAN
unless it says "read". The machine was loaded (load average 144 to 799): times are the smallest of 2 or 3 runs.

## Findings

**Medium**
1. *The interior point does not hand the audit on.* `InteriorPoint.swift`, the call of `Presolve.run`
   (`options: presolveOptions`, no `.auditing(context.audit)`). The row says "with `.presolve` in
   `context.audit`, `Presolve.run` keeps ...", the comments of `keepsSnapshots` ("`false` unless the solve
   runs under the `.presolve` audit") and the header of `Presolve+Snapshots.swift` ("which a solve does")
   say it of every solve. A solve by the interior point under `.presolve` keeps nothing and is not told so.
   Test: `theInteriorPointHandsTheAuditToItsPresolve` (it reads the source: the target does not link that
   module and nothing of the answer shows it). Repair: hand it on, with a replay there (row 8's), or say in
   the row and both comments that the audit is the simplex's.
2. *A false sentence: "`problem(beforeStep: stepCount)` [is] the reduced problem".* What the rules change
   after the last recorded step without a step is in no snapshot: the integer rounding (rule 6), and by
   reading the last collapse of crossed bounds in `runPasses`. Fixed column 0, integer column 1 in [0, 2.5]:
   the rebuilt problem has x1 <= 2.5, the reduced one x1 <= 2. Not reachable from a solve today: `Simplex` and
   `InteriorPoint` relax the integer columns first; reachable for a package caller with integer columns in mode
   `.full`. Test: `theProblemAfterTheLastStepIsTheReducedProblemWithIntegerColumns`. Repair: take the last
   entry from the final workspace instead of the last capture (or say "for a problem without integer columns").

**Low**
3. *The trail is ambient.* Anything that presolves inside the scope writes into it. `stop` is the caller's code
   and runs there: a `stop` that presolves another problem with the same number of steps leaves that problem's
   snapshots in the result, accepted without a word. Contrived; no caller in the package does it (read). Test:
   `aPresolveInsideTheStopQuestionLeavesTheSnapshotsAlone`. Repair: that of open choice 1 below. (Binding the
   trail to nil in an unaudited run would also do, at a cost in every run.)
4. *An audit that was asked for and could not run says nothing* (past the budget: public path, 4,000 empty
   rows and 4,000 empty columns; by reading the same with a doubleton equation). The row does not ask for a
   word; the answer looks audited. Shared with step 8. Test: `anAuditPastTheBudgetSaysThatItDidNotRun`.
   Repair: one warning in `certifiedAfterPostsolve` when the audit is asked and `pre.snapshots == nil`.
5. *Wording.* `CoreConstants.snapshotBudget`: "a snapshot holds five numbers and a flag for every row or
   column". It is three numbers per column and two per row. By arithmetic, not measured: at most 25 bytes per
   column and step, so 1.25 GB at the budget. Test: `theBudgetsCommentCountsWhatASnapshotHolds` (reads the
   source).

## The row against the code
| clause | |
|---|---|
| with `.presolve` in `context.audit` | met for `Simplex`; not met for `InteriorPoint` (finding 1) |
| `Presolve.run` keeps per step bounds, row bounds, costs, active flags from before it | met; also the constant and the rule. Captured after each step; "before step k" is "after step k-1" |
| `Presolve.Snapshot` | met |
| while steps x (m + n) <= 50,000,000 | met: equality is kept, one step more keeps none at all (not a prefix) |
| `problem(beforeStep:)` rebuilds that LP | met; not for a run with a doubleton equation (none kept) |
| Done when: 20 planted, step 0 = original, last = `reduced` | met on the 20; false in general with integer columns (finding 2) |

## Open choice 1 (the overload of `record`, the task-local trail)
**I would not keep it as the final form; it can stay until `PresolveWorkspace.swift` is free.** The cost is
not the reason:
- one read, debug: 152 and 155 ns in the two later runs, 850 ns in the first (load); a `record` is 1.2 to 2.1 us;
- share of a presolve run, debug: the cheapest steps there are (100,001 steps, 2.7 to 3.6 s): 0.4 to 2.8 %;
  the 20 planted instances (466 steps, 0.05 to 0.13 s): 0.06 to 0.3 %;
- the read alone with `-O` (`bench/main.swift`): 14 to 16 ns with no task-local bound, 60 to 64 ns with others
  bound. The share in a release presolve was not measured. `record(nil, ...)` reads nothing, so mode
  `.boundsOnly` pays nothing (read).
The reasons are finding 3, and that the capture hangs on overload resolution: a later call that passes an
`Optional` step skips it. That fails safe (the count no longer fits, no snapshots) but silently (finding 4).
Smallest repair: a stored `var trail: SnapshotTrail?` of the workspace, set by `Presolve.run`, and the capture
in `record` after `steps.append`. It removes the task-local, the overload and the file.

## What is sound
- Every recording site was read: each calls `record` after all its writes, so a capture is a whole state.
- 241 intermediate problems (all steps, not three, of the first 10 seeds without an improving column) have the
  original's optimum to 1e-7; ten rules among the steps (`everyIntermediateProblemHasTheOptimum`).
- A maximization by hand, state by state with its rule and constant (`theStatesByHand`); a model presolve
  solves alone; a run without a step; the modes `.off`, `.boundsOnly`, `.reduceMILP` keep nothing.
- The budget's edge at exactly 50,000,000; the doubleton drop; the withdrawn first run (PRE-12.3) leaves
  nothing in the trail; 24 runs at once keep their own snapshots; an audited solve does have them.
- Runs of empty rows and columns up to 4,000 steps x 4,000 cost 0.14 to 0.23 s audited, 0.11 to 0.18 s plain
  (debug). There one flag array is copied per step; a run that moves bounds copies more.

## Mutants (four, in one build; `scratch/mutants.log`)
| mutant | the author's tests | mine |
|---|---|---|
| budget `<` for `<=` | **survives** | `theBudgetsEdgeIsKept` |
| no drop on a doubleton equation | **survives** | `aDoubletonEquationDropsTheTrail` |
| the trail not cleared when the passes start again | **survives** | `aWithdrawnFirstRunLeavesNoSnapshot` |
| `Simplex.solve` without `.auditing(context.audit)` | survives both tests of step 7 (`snapshotsAreKeptUnderThePresolveAuditOnly` too, whose comment says "a solve keeps snapshots only under the audit"); killed by step 8's `theReplayNamesTheFaultyStep` | `aSolveUnderTheAuditHasSnapshots` |
Sources put back and the tree built clean afterwards (exit 0), before the lock was released.

## Not checked
A release build of the package; the memory at the budget with bounds that move; the snapshots on netlib (the
author's claim); a problem with its own scale factors (the rebuilt problem drops them, as the reduced one does:
read); the replay itself (step 8).
