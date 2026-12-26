# What steps FJ-04.1 to FJ-04.3 left for the next authors (the last sections of their author's report, 2026-12-20)

Read `notes-FJ-01.md`, `notes-FJ-02.md` and `notes-FJ-03.md` first; this adds to them. Open findings are failing tests in suites named `FeasibilityJump…FindingTests…`: do not repair them.

## HiGHS: what I read, and where the code differs

Read: `HighsMipSolverData::feasibilityJump` in `highs/mip/HighsFeasibilityJump.cpp`, and `solve` and `user_terminate` in `highs/mip/feasibilityjump.hh`.

- **Effort.** HiGHS allows 1024·nnz in total and 256·nnz since the last improvement. Ours is the row's `effort × (1,000,000 + 200·nnz)`, and a quarter of what the run was given.
- **Improvement.** HiGHS counts fewer violated rows, or an objective better by 1e-4. Ours counts a lower unit-weight violation only (the row). So once a run is feasible, nothing extends it.
- **Checking.** HiGHS asks its callback every 500,000 effort. Ours ticks the gate before every step (§3.2).
- **Restarts.** HiGHS has none and tries one point. Ours restarts and returns a list (the rows).
- **Kept candidates.** Same 1e-4 rule as HiGHS; taken because the rows are silent.
- **No column.** HiGHS leaves at once. Ours takes 1-work steps until the stall rule ends each run.

## Noticed on the way

- **Finding, failing test written:** `theRunningUnitViolationIsTheOneComputedAnew` in `FeasibilityJumpFindingTests`. `unitViolation` carries rounding as `weightedViolation` does: 7.1e-15 where the fresh sum is 0. Rounding alone can therefore make or miss a "new best". The log is `steps/FJ-04.2/finding-theRunningUnitViolationIsTheOneComputedAnew.log`. The test is in the copy only; the FJ-04.3 snap command above carries it.
- **Feasible default start.** The best violation is 0 from the start, so run 0 always ends after a quarter of the budget, run 1 after a quarter of the rest, and so on. The tail is many short runs that each pay the start and the first step (for example 166, 166, 166 work on an 83-entry model).
- **Small efforts.** By my estimate (not measured), at effort 0.01 the quarter ends a run on the `randomMILP` instances before it finds a second point. That is why the test uses 0.2.
- **A run's own list judges by objective only.** A candidate `admits` refuses raises that run's bar, so a later, slightly worse, admissible candidate of the same run is not listed. The next run can start from a refused point.
- **Uncounted cost.** `admits` (n + nnz per improving candidate) and `bestPoint()` (n) are not counted in `work`. Each restart allocates a whole engine; nothing is charged to the memory ledger.
- **The release run.** After any change to a test file it relinks every test product, about 5 minutes here. That alone took step 3 past its limit.

## For the authors of FJ-04.4, FJ-04.5 and FPR-02

### Signatures
- `@discardableResult mutating func run(budget: Int, gate: inout WorkGate) async -> RunEnd`, with `RunEnd` one of `.budget`, `.stalled`, `.stopped`.
- `static func search(lp: CompiledLP, tolerances: Tolerances = .default, seed: UInt64, effort: Double, gate: inout WorkGate) async -> [Candidate]`
- `static func searchRecord(…same parameters…) async -> SearchRecord`: `candidates`, and `runs` as `[RunRecord]` with `index`, `work`, `end`. `search` is `searchRecord(…).candidates`.
- `static func budget(lp:effort:) -> Int`
- `static func improves(_:on:) -> Bool`
- `func bestPoint() -> [Double]`
- `var stepWorkLimit: Int`
- Neither `run` nor `search` throws.

### What a `Candidate` holds
- `values` and `objective`, nothing else; it is `Equatable`.
- `objective` is the run's running c·x in minimization form **without `c0`**. For `offerIncumbent`, use `lp.internalObjective(at: values)`, and `lp.reportedObjective(…)` for the reported value.
- From `search`: every candidate has passed `admits` at `tolerances.primalFeasibility`, and the list is best first with strictly rising objectives.
- From `engine.candidates`: order found, best last, **not** checked by `admits`.
- `engine.candidate` is only the latest local minimum, not the best.

### Invariants
- `search` is a function of (lp, tolerances, seed, effort). The gate enters only through the moment of a stop.
- A stop ends the run it arrives in. That run's candidates are still merged, and the search returns.
- Run r is `FeasibilityJump(lp:tolerances:seed:run: r, start:)`. Indices are 0, 1, 2, … each once.
- The work of all runs is below budget plus `stepWorkLimit`, and at least the budget unless stopped.
- A run with work left takes at least one step unless it is stopped.
- `bestUnitViolation` and `workAtBest` are updated by `run` only. Steps taken by hand do not move them, though `move` keeps the journal behind `bestPoint()` either way.

### Traps
- **FJ-04.4, bit for bit.** `Candidate ==` compares Doubles, so −0.0 equals 0.0 and NaN differs from itself. Compare `bitPattern`s for "bit for bit". `SearchRecord` is `Equatable` too, so the runs can be compared as well.
- **FJ-04.4, test time.** Effort 0.2 on 40 instances takes about 14 s in debug. Two searches on 50 instances want a smaller effort. Below about 0.05 many lists are the start point alone (an estimate).
- **FJ-04.5, where the gate is not asked.** It is ticked once per step. These stretches run without asking it:
  - `init` (n + m + nnz), again at every restart;
  - the first step of every run (every column recomputed);
  - a candidate step (n + nnz);
  - `admits` per improving candidate;
  - `bestPoint()`.
- **FJ-04.5, stride.** `WorkGate` reads the clock every 1 to 64 ticks, by its own stride.
- **FPR-02.2.** A tenth of the budget is `FeasibilityJump.budget(lp: lp, effort: effort) / 10`, passed to `engine.run`. "Its best candidate" is `engine.candidates.last`, nil when there is none and not checked by `admits`. The stall rule counts from the start's violation: a run that never gets below it ends after a quarter of what it was given.
- **FPR-02.3.** The place is the `for found in engine.candidates where improves(…) && IncumbentRule.admits(…)` loop in `searchRecord`. A completed point has a new objective, so ask `improves` again for it. Remember that the run's own list already drops what does not improve on its last kept, admitted or not.
- **HEU-01.2.** The list is best first. Offered in that order, every offer after the first is refused as no improvement.
- **Never edit by hand:** `unitViolation` and the journal. Write `values` only through `move` or `jump`.

### Test helpers
- The test file now imports `ZTronLPNumerics`.
- A free gate is `var gate = WorkGate(deadline: .none)`.
- A stopped gate is a set `StopFlag` assigned to `gate.stopFlag`, or `WorkGate(deadline: Deadline(uptimeNanoseconds: 0))`.
- `admittedInstanceCount` is a private property of the suite: 40 in debug, 200 in release.
- The instance recipe of `returnedPointsAreAdmitted` is `InstanceGenerator.randomMILP(rows: 4 + k % 9, columns: 8 + k % 23, seed: UInt64(k) + 1, integerFraction: k % 3 == 0 ? 0.6 : 1, upper: 1 + k % 4, integralData: k % 5 != 0)`, feasible at the default start.
- The replay by hand in `restartsShareOneBudget` shows how to rebuild a search run by run.
- Append tests above `// MARK: - Settled findings`.
- The filter now shows 26 green. The findings suite has 5 tests meant to fail, the reviewer's suite 3.

