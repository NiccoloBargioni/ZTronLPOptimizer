# Brief: group FPR-02 — Repair and the LP for continuous columns (steps FPR-02.1 to FPR-02.4)

First read `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/COMMON.md` and follow it.

- **Lane:** `fj` (the lane of Feasibility Jump: this group changes `FeasibilityJump.swift`
  too, and the fix-and-propagate files of group FPR-01 have been copied into it).
  **Your copy:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/fj` (built; groups
  FJ-01 to FJ-04 and FPR-01 are in it, green).
- **Design:** §8.4 (and §8.3, §8.1) of `SPECIFICATION-v0.2.md`; §3.2.
- **Rows:** `grep -n "^| FPR-02" SPECIFICATION-v0.2.md`. **You build FPR-02.1 to FPR-02.4, in
  that order, one at a time, and stop.** FPR-02.5 is a test-only step of another author.
- **Read first, in full:** `/private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/notes-FPR-01.md`
  and the notes of Feasibility Jump in the same folder (`notes-FJ-01.md` to `notes-FJ-04.md`),
  then the two source files and their tests.
- **Files (yours alone):**
  - `Sources/ZTronLPBranchAndBound/Heuristics/ContinuousCompletion.swift` (new)
  - `Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift`
  - `Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift` (step 3 only, and the
    `start:` path of step 2 if it needs a line there)
  - `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift` (append to the suite)
  - your section of `Sources/ZTronLPBranchAndBound/Constants.swift`, opened by
    `// MARK: - Fix, propagate, repair (§8.4)`: the 10 of 10·(m + n), the tenth of the budget,
    the 100 of 100·nnz, the 3 × 2 are named constants there, each with a `/// Protects:` line
  - the findings suite `Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairFindingTests.swift`
    (it exists; add yours below; change none of the others)
- **The filter:** `swift test --filter FixPropagateRepairTests`; after step 3 also
  `swift test --filter FeasibilityJumpTests` (it must stay green; keep its output as
  `green-fj.log`).
- **Snap after each step** (k = 1…4):
  `zsh /private/tmp/claude-501/s/225754098142/scratchpad/heu/kit/snap.sh fj FPR-02.k Sources/ZTronLPBranchAndBound/Heuristics/ContinuousCompletion.swift Sources/ZTronLPBranchAndBound/Heuristics/FixPropagateRepair.swift Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairTests.swift Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift Sources/ZTronLPBranchAndBound/Constants.swift '?Tests/ZTronLPBranchAndBoundTests/FixPropagateRepairFindingTests.swift' '?Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpFindingTests.swift'`
  Red and green logs go to `/private/tmp/claude-501/s/225754098142/scratchpad/heu/steps/FPR-02.k/`.
- **Rows that count differently in a debug build** (FPR-02.2: "50 models (debug 10) … at
  least 25 (debug 5)"): the test reads the build kind as other tests of the package do, and
  **you run the filter in a release build as well before you snap that step**
  (`swift test -c release --filter FixPropagateRepairTests`, kept as `release.log`). If the
  count falls short of the row's number, report the count and stop: the number is the owner's.
- After step 4 run `Scripts/lint.sh` in your copy, output kept as `lint.log`: none of its
  lines may name a file of yours.

## What exists that you will call or imitate

- `Simplex` and its options (`Sources/ZTronLPSimplex`): how an LP is solved with a method, a
  presolve switch, an iteration limit, a `SolveContext` and a `WorkGate`
  (`grep -rn "Simplex(\.dual" Sources Tests | head`); how the search changes bounds on a
  `CompiledLP` for a node (look for how `TreeSearch` or the rounding heuristic build an LP
  with fixed columns before writing your own copy of the problem).
- `IncumbentRule.admits(_:on:feasibility:)`: the one test a point must pass.
- `FeasibilityJump`: `init(lp:tolerances:seed:run:start:)`, `run(budget:gate:)`,
  `search(lp:seed:effort:gate:)`, `Candidate` (group FJ-04; read its notes).
- `FixPropagateRepair.dive` (group FPR-01; read its notes).

## Points the rows leave open (settle each as COMMON.md says, and report it)

- **FPR-02.1** "returns the optimum": the LP is in the form the package solves (minimization
  form); what comes back is a full point (the integer columns at the given values, the
  continuous ones from the LP) or `nil` when the LP is infeasible, unbounded, or not finished
  within 10·(m + n) iterations or the gate. Say which statuses give `nil`. A fixing value
  outside a column's bounds, or not integral: say what happens (the row does not).
- **FPR-02.2** "one run … with a tenth of the usual budget": a tenth of
  `effort × (1,000,000 + 200·nnz)`. The run index and the seed of that run: every repair of
  one `run` must draw from its own stream and be a function of (seed, strategy, attempt);
  say how. "Its best candidate": `nil` when the run finds none.
- **FPR-02.3** changes `FeasibilityJump.search`: a candidate that fails `admits` on a model
  with continuous columns goes through `completeContinuous` before it is dropped. `search`
  then needs a `SolveContext`: look at how row FPR-02.4 and HEU-01.2 pass one
  (`run(lp:seed:effort:context:gate:)`, `PresolveHeuristics.run(lp:heuristics:seed:context:gate:offer:)`)
  and give `search` the parameter in a way that keeps the calls of FJ-04's tests compiling
  (a defaulted parameter, or change the calls: say which). The row's test compares the
  admitted count "before this step": measure the count before you change `search`, on the
  same 50 mixed models, and write the measured numbers into the test's comment.
- **FPR-02.4** "at most 6 attempts are counted, in the order of §8.4": strategies in the
  table's order (locks, objective, domain), attempt 0 then attempt 1 of each, or all first
  attempts and then all second ones? The row's "3 strategies × 2 attempts" and §8.4's "the
  second attempt of a strategy" do not settle it; HiGHS has no such schedule. Take the
  strategy-major order (locks 0, locks 1, objective 0, …) unless you find a reason in the
  paper the section cites, say so, and make the test state the order it checks. The gate is
  ticked between attempts; a `StopSignal` ends the run with the candidates found so far.
  A second attempt whose order equals the first's (no ties) is the same dive: say whether it
  is skipped or run again (the row counts "at most 6").
- The work of the six dives, of the repairs and of the LPs is not one budget in the rows:
  say what bounds each, and that nothing reads a clock.

## What later groups will do with this (read their rows, build none of it)

FPR-02.5 (test only): `run` returns at least one admitted point on every instance of three
generated families, 50 of each. HEU-01.2 calls `FeasibilityJump.search`, then
`FixPropagateRepair.run`, and offers each candidate to the tree.
