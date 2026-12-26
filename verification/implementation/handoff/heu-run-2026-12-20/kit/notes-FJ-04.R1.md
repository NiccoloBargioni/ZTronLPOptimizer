# Notes for later authors: the repair FJ-04.R1 (2026-12-20)

Read after `notes-FJ-04.md`; where the two differ, this one is right.

- `FeasibilityJump.Candidate.objective` is **c·x of `values`, summed anew over the columns in
  their order when the candidate is stored** (minimization form, without the objective's
  constant). It is no longer the run's running sum. The run's bar, the search's bar
  (`improves`, the 1e-4 relative rule) and the order of the list `search` returns all read
  it. The running `objective` of the state is written by `move` and `refreshTotals` and read
  by tests only.
- **The stop.** `run(budget:gate:)` asks its gate before every step; once
  `FeasibilityJump.checkInterval` (= `BranchAndBoundConstants.feasibilityJumpCheckInterval`,
  10,000 work) has been done since it last made the gate look, it calls `gate.check()`
  instead of `gate.tick()`. A step is not cut short: the first step of a run from a feasible
  start on a model of 200,000 nonzeros is about 450,000 work (about 10 ms in release, over
  1 s in debug), and no stop is seen inside it. `aDeadlineEndsTheRun` (debug) is still red
  for that reason.
- Still open and not to be repaired on the way (failing tests, §13.17 item 54): a candidate
  that `admits` refuses raises its own run's bar and is the next run's start, so a search
  can return no point although a run stored an admissible one; `stepWorkLimit` holds only
  when no column has two stored entries in one row; the findings of groups FJ-01 to FJ-03.
- A caller that wants a stop seen while `search` works gives it a gate with the deadline
  and the stop flag; between two runs (a restart's start, `admits` on a run's candidates)
  the search does not ask the gate more often than a run does.
