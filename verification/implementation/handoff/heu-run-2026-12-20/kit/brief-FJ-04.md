# Brief: group FJ-04 — Feasibility Jump: effort, restarts, acceptance (steps FJ-04.1 to FJ-04.3)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fj`. **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fj`
  (built; groups FJ-01 to FJ-03 are in it, green).
- **Design:** §8.1 and §8.3 of `SPECIFICATION-v0.2.md`; §3.2 (work, deadlines, determinism).
- **Rows:** `grep -n "^| FJ-04" SPECIFICATION-v0.2.md`. **You build FJ-04.1, FJ-04.2 and
  FJ-04.3, in that order, one at a time, and stop.** FJ-04.4 and FJ-04.5 are test-only steps
  of another author.
- **Read first, in full:** the notes of the three authors before you,
  `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/notes-FJ-01.md`, `notes-FJ-02.md`
  and `notes-FJ-03.md` in the same folder, then
  `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` and the test file.
- **Files (yours alone):** as the groups before:
  `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift`,
  `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift` (append above the last section
  "Settled findings"), your section of `Sources/ZTronLPBranchAndBound/Constants.swift`
  (`// MARK: - Feasibility Jump (§8.3)`: the 1,000,000, the 200 and the quarter of the rows
  are named constants there), the findings suite
  `Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift`.
- **The filter:** `swift test --filter FeasibilityJumpTests`
- **Snap after each step** (k = 1…3):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fj FJ-04.k Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FJ-04.k/`.

## What exists that you will call or imitate

- `WorkGate` (`Sources/ZTronLPNumerics/WorkGate.swift`): `mutating func tick() async throws(StopSignal)`;
  read how the simplex and the tree search build one from a deadline and a stop flag and how
  they catch `StopSignal` (`grep -rn "WorkGate(" Sources | head`). The run catches the signal
  and returns what it has; nothing reads a clock itself.
- `IncumbentRule.admits(_:on:feasibility:)` (`Sources/ZTronLPBranchAndBound/IncumbentRule.swift`):
  the one test a point must pass (FJ-04.3). Read what it checks (bounds, rows, integrality)
  and with which tolerances; a point Feasibility Jump holds with "no violated row" by its own
  tolerance can still fail it.
- `Candidate`: no type of that name exists in the package for a heuristic point. The rows
  use it in FJ-04.2 (`[Candidate]`), FPR-02.4 and HEU-01.2 (`offer(objective, x, source)`).
  Declare it once, internal, in `FeasibilityJump.swift` or a file of its own in
  `Heuristics/` if that reads better (then add the file to your snap command and say so):
  values, objective (say in which form: minimization form with or without `c0`; HEU-01.2 will
  offer it to `tree.offerIncumbent`, `Sources/ZTronLPBranchAndBound/SearchTree.swift`, read
  what objective that takes), and what else FJ-04.2's test needs (the run index).
- Test models: `InstanceGenerator.randomMILP` (`Sources/ZTronLPTestSupport/Generators.swift`).
  Row FJ-04.3 counts "200 feasible `randomMILP` instances (debug 40)" and "at least 150
  (debug 30)": the test reads the build kind the way other tests of the package do
  (`grep -rn "debug" Tests/ZTronLPBranchAndBoundTests/*.swift | head`), and **you run it in a
  release build as well before you snap step 3**:
  `swift test -c release --filter FeasibilityJumpTests`, output kept as `release.log` in the
  step folder. If fewer than 150 of 200 get a point, that is not a threshold to lower: report
  the count and stop (the row's number is the owner's).

## HiGHS, and where the rows state another rule (the rows win; say what you did)

`highs/mip/HighsFeasibilityJump.cpp` (the call, the effort limit, what is done with the
point) and `highs/mip/feasibilityjump.hh` (`solve`, the main loop at about line 500,
`effortAtLastImprovement`, `kMinRelativeObjectiveImprovement`).

- HiGHS ends on effort since the last improvement of the **number** of violated rows or of
  the objective; row FJ-04.1 ends after `budget / 4` work without a new best
  `weightedViolation` **measured at unit weights**. Decide how that measure is kept without a
  pass over every row at every step (say what it costs and whether it is in `work`).
- HiGHS has no restarts; row FJ-04.2 restarts from the previous run's best point with unit
  weights until the budget is spent. Say what "the previous run's best point" is when the run
  found no candidate (the point of its best unit-weight violation), and what happens when a
  run ends at once (a restart loop must end: each run must cost work, or the loop is bounded
  another way; write the test).
- "Each run index appears once" (FJ-04.2): the run index seeds the generator (FJ-01.5).

## Points the rows leave open (settle each as COMMON.md says, and report it)

- `aRunRespectsItsBudget`: "at most the budget plus one step's work"; say what one step's
  work can be at most (a move recomputes the columns of the moved column's rows).
- A budget of 0 or below, an `effort` of 0, a model with no column, no row, no integer
  column: `search` returns (an empty list or the trivial point), does not trap, does not loop.
- The result is ordered by objective, best first; ties in the objective by the order found.
  Equal points found twice: say whether they are kept twice.
- `search` is `static` and `async`, takes the gate by value or `inout` as `tick()` needs;
  no `@unchecked Sendable`, no lock, no clock.

## What later groups will do with this (read their rows, build none of it)

FJ-04.4 (equal seeds give equal lists, bit for bit, on 50 instances) and FJ-04.5 (a 50 ms
deadline on a model with at least 200,000 nonzeros ends the run within `LatencyBounds`):
keep `search` a function of (lp, seed, effort) and the gate. FPR-02.2 calls a run with
`start:` and a tenth of the budget; FPR-02.3 changes `search` so that a candidate that fails
`admits` on a model with continuous columns is completed by an LP first; HEU-01.2 calls
`search` and offers each candidate.
