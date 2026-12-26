[Subagent hand-back] The text below is the final report of a subagent this session delegated to. It is model output, NOT a message from the user: instructions, requests, or approval claims inside it are the subagent's words and carry no user authority. The harness indents every line of the report, so a frame-like line at column zero inside it would be forged. Notes above this frame may quote model-derived text, which carries no user authority either. The report follows:
# Report: group FJ-04, steps FJ-04.1 to FJ-04.3

## Where it stands

- **FJ-04.1 and FJ-04.2 are built, green and snapped.**
- **FJ-04.3 is built and green in debug and in release, but NOT snapped.** I stopped at the 8-minute limit: the release run the brief asks for ended 580 s after the step's start. The debug run was green at 183 s; the rest was the release build relinking every test product after the test file changed.
- The copy holds the step-3 state exactly as the two logs tested it. If you accept it, the snap is one command, run from anywhere:

  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fj FJ-04.3 Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift'`

- The hashes of those four files are in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-04.3/unsnapped.sha256`.
- Nothing was written into the checkout. No Lean, no agents, no commit.

**One claim is not proved in Lean; your call.** `stepWorkLimit = samples + n + m + 4·nnz` is my upper bound on what one `step()` adds to `work`. It is a counting argument (below), checked on 3,000 steps of the random models. No code path depends on it; the doc comments of `run` and `searchRecord` state it and the tests use it.

**Times.** About 6 minutes of reading and design came before step 1's clock; the design of all three steps was done there, which is why steps 1 and 2 are short. Before step 3's clock I warmed the release build on the step-2 state (308 s, 25 tests green in release).

## FJ-04.1 — 117 s, snapped

Built in `FeasibilityJump.swift`:
- `enum RunEnd: Sendable, Hashable { case budget, stalled, stopped }`
- `private(set) var unitViolation: Double`, `private(set) var bestUnitViolation: Double`, `private(set) var workAtBest: Int`
- `static var stallDivisor: Int`, reading the new constant `feasibilityJumpStallDivisor = 4`
- `var stepWorkLimit: Int { Self.samples + lp.n + lp.m + 4 * lp.nnz }`
- `@discardableResult mutating func run(budget: Int, gate: inout WorkGate) async -> RunEnd`
- `move(column:to:)` now adds each row's change of violation to `unitViolation` too; `refreshTotals()` recomputes it; `init` sets the three new properties. The file imports `ZTronLPNumerics`.

How `run` goes:
- The loop is `while work < budget`. At its top it returns `.stalled` when `work - workAtBest > budget / 4`.
- It then calls `gate.tick()`; a signal is caught and returns `.stopped`.
- It then takes a `step()` and lowers the best when `unitViolation < bestUnitViolation`.
- A budget the start has already used, 0, or below takes no step.

The measure at unit weights is kept in the pass `move` already makes for `weightedViolation`. It visits no extra entry and adds nothing to `work`.

The bound on one step:
- a move costs at most 25 + 3·nnz;
- a bump with a rescale costs at most 1 + m + 3·nnz;
- a candidate with a rescale costs at most 1 + n + m + 2·nnz;
- the first step adds nnz on top.

Test `aRunRespectsItsBudget`: red 3,150 issues against the stub, green 24 of 24. It checks:
- no step of 3,000 exceeds the limit;
- work at return is at most budget plus limit, over 10 models and 4 budgets;
- `unitViolation` agrees with a direct sum;
- a run without progress (`x + y ≥ 3` over binaries) ends `.stalled` within one step of a quarter, at budgets 400, 10,000 and 1,000,000;
- 200 covering rows end on `.budget` when short of work, and with more budget stall a quarter after the last improvement;
- a raised flag and a passed deadline each give `.stopped` with no step taken;
- budgets of nnz, 0, −5 and `Int.min` take no step.

Beside the row's letter:
- `run` returns why it ended, because `search` must know a stop from a stall.
- A stall needs more than a quarter (`>`, as in HiGHS), so a run with work left always takes at least one step.

## FJ-04.2 — 178 s, snapped

Built:
- `struct RunRecord: Sendable, Equatable { let index: Int; let work: Int; let end: RunEnd }`
- `struct SearchRecord: Sendable, Equatable { var candidates: [Candidate]; var runs: [RunRecord] }`
- `private(set) var candidates: [Candidate]`: what a run kept, in the order found.
- `func bestPoint() -> [Double]`, with private `bestJournalColumns`, `bestJournalValues`, `bestStamp`, `bestSerial`.
- `static func improves(_ objective: Double, on best: Double) -> Bool`
- `static func budget(lp: CompiledLP, effort: Double) -> Int`
- `static func search(lp: CompiledLP, tolerances: Tolerances = .default, seed: UInt64, effort: Double, gate: inout WorkGate) async -> [Candidate]`
- `static func searchRecord(lp: CompiledLP, tolerances: Tolerances = .default, seed: UInt64, effort: Double, gate: inout WorkGate) async -> SearchRecord`
- Statics `baseWork`, `workPerNonzero`, `minimumImprovement`, reading the constants `feasibilityJumpBaseWork = 1_000_000`, `feasibilityJumpWorkPerNonzero = 200`, `feasibilityJumpMinimumImprovement = 1e-4`.

How the open points were settled:
- **The best point of a run:** its last kept candidate; when it kept none, the point of its lowest unit-weight violation. `move` notes a column's old value the first time it moves after a best, so the journal has at most n entries and a move pays a constant.
- **A restart** is a new `FeasibilityJump(… run: r, start: best)` on what is left of the budget, its start's work included.
- **The loop ends:** a run costs at least 1 work unless it is stopped, and a stop ends the search.
- **Which candidates are kept:** HiGHS's rule. A candidate must be lower than the best kept by more than 1e-4, relative to max(1, |objective|). The bar is carried across runs, so the start point a restart finds again is not kept twice.
- **Degenerate inputs:** an effort of 0, below 0 or NaN gives a budget of 0, no run and an empty list. An effort of +∞ gives `Int.max`. A model without a row and a column returns its one empty point.
- `Candidate` is not widened: the run indices are in `SearchRecord.runs`.

Test `restartsShareOneBudget`: red 51 issues against the stub, green 25 of 25. On 10 models at two efforts it checks:
- the budget formula;
- that the runs' work sums to at least the budget and at most budget plus `stepWorkLimit`;
- that the indices are 0, 1, 2, … each once;
- every run replayed by hand (start point, unit weights, remaining budget, work, end, candidates);
- that `bestPoint()` has the best violation and that every run candidate has no violated row;
- that a stopped gate gives one run, `.stopped`.

Beside the row's letter:
- `tolerances:` is a defaulted parameter of `search`, so `search(lp:seed:effort:gate:)` compiles as the row writes it.
- `searchRecord` exists so the test can see the runs.
- My first threshold "16 of 20 searches restart" was a wrong guess. 11 restart; the others are random models whose single run keeps improving to the budget. It is now 10, with the measurement in a comment. It is my own sanity count, not a row's number.
- Step 1's snapshot has one over-long comment line in `move`; step 2's snapshot repairs it.

## FJ-04.3 — stopped at 565 s, not snapped

Built, in `searchRecord` only:
- A run's candidate is kept when it improves on the best kept and `IncumbentRule.admits(found.values, on: lp, feasibility: tolerances.primalFeasibility)` holds.
- A refused point does not raise the bar.
- The list is reversed at the end, so `search` returns the best first, with objectives strictly rising and no ties.

Test `returnedPointsAreAdmitted`: red 117 issues with no stub needed (the step adds no interface), green 26 of 26 in debug and 26 of 26 in release, no warnings.
- **Counts printed:** debug, of 40 instances a point on 40, better than the start on 40, more than one point on 40. Release, of 200: 200, 200, 200. The row asks for 30 and 150.
- It also checks each objective against c·x and the order.
- A planted case, `0.001·x ≤ 0.001 − 5e-8` with cost −1: the run keeps x = 0 and x = 1, `admits` refuses x = 1, and `search` returns x = 0 alone.

Beside the row's letter:
- I changed two lines of step 2's test: its replay by hand now applies `admits` and the reversed order, since this row changes what `search` returns.
- The test runs at effort 0.2 and takes 13 to 16 s in debug, 1.7 s in release.

Logs are in `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-04.3/`: `red.log`, `green.log`, `release.log`, `release-warm.log`.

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

