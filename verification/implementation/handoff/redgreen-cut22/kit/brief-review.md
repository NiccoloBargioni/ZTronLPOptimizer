# Brief: code review of group CUT-22 (MIR in the loop), the whole group

You are the reviewer the specification names for this group (row CUT-22.5: "Opus 5.5 · high, the
whole group"). You are read-only: change no file anywhere, start no sub-agent, run no `git`
command that writes. You may write scratch files (Python models, small Swift programs) under
`/private/tmp/claude-501/s/642156962994/scratchpad/review/scratch/` only, and you may build and
run tests in the frozen copy named below. Your report is your final message, as plain text;
it will be saved for the owner as it is.

## What was built

Specification: `REVIEW/spec-rows.md` (the five rows and §6.10, copied from
`SPECIFICATION-v0.2.md`). The group wires the mixed-integer rounding (MIR) cuts of groups
CUT-19 to CUT-21, which were reviewed before and are not under review here, into the cut loop
and into the benchmark runner:

- **CUT-22.1** `MIRCuts.mirCuts(lp:x:limit:minEfficacy:)` and its overload with a gate: the
  separator. End of `Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`, section "CUT-22.1".
- **CUT-22.2** `CutLoop.separate` calls it when `options.mir`:
  `Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`; a doc comment in `Cuts/Cuts.swift`.
- **CUT-22.3** a test alone: `mirCutsAreValidInTheLoop`.
- **CUT-22.4** the runner's `ZTRONLP_CUTS`: `Scripts/miplib/Sources/Runner/main.swift`, a note
  in `Scripts/miplib/run-panel.py`, tests in
  `Tests/ZTronLPIntegrationTests/RunnerCutsFindingTests.swift`.
- **CUT-22.5** two runs of the quick panel and a section of `HANDBOOK.md`.

Tests: `Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`, from the mark "CUT-22.1" to the end.

`REVIEW` is `/private/tmp/claude-501/s/642156962994/scratchpad/review`:

- `REVIEW/group.diff`: the group's whole diff (the state before step 1 against the state after
  step 5), sources, tests, scripts and handbook.
- `REVIEW/tree/`: a copy of the package after step 5 (`Sources`, `Tests`, `Scripts/miplib`,
  `Package.swift`), with a build directory: `cd REVIEW/tree && swift test --filter
  ZTronLPBranchAndBoundTests.MIRCutTests` runs in about a minute. Read and build here, never in
  the owner's checkout (`/Users/admin/Documents/ZTronLPOptimizer`: do not read from it either,
  it may move on). To run a mutant you may edit a file under `REVIEW/tree/Sources` and must put
  it back, byte for byte, before your report (keep the original beside your scratch files and
  `cmp` at the end). Run one build at a time. The runner of the panel is built by
  `swift build -c release --package-path REVIEW/tree/Scripts/miplib` (binary
  `REVIEW/tree/Scripts/miplib/.build/release/Runner`; an MPS file as its argument, the
  environment variable `ZTRONLP_CUTS`, a record in JSON on standard output).
- `REVIEW/logs/`: the red and green run of each step, the release run, the panel records
  (`cuts-base.jsonl`, `cuts-mir.jsonl`) and the comparison's output.
- `REVIEW/notes-cut21.md`: what the group was handed by CUT-21 (the notes section), and the
  open findings of CUT-19 to CUT-21 that are already known and recorded (§13.17 items 50, 51).
  **Do not report those again**; do say where this group makes one of them matter more.

## What this group has found itself (known; do not report again, do build on it)

The test of CUT-22.3 as the row states it fails. With MIR alone the search ends
`.numericalFailure` on `mixedModel(4)` and `mixedModel(20)` (item 48's failure: a node's LP
point is integral within the tolerance, its integral point violates the problem, no integer
column is left to branch on), and on `mixedModel(94)` it reports an optimum 1.58e-6 below the
true minimum (the right integers; the point misses a row by 6.8e-8, inside the feasibility
tolerance of 1e-7). The three are left out of the test's comparison by name and are failing
tests in `Tests/ZTronLPBranchAndBoundTests/MIRCutReviewFindingTests.swift` (section "Group
CUT-22"). On the panel, `a1c1s1`'s root bound is lower with MIR than without, and `gt2` takes
35 times the nodes. The owner has decided that item 48 waits for a later sweep; what is asked
of you there is only whether the settlement is honest (is leaving three models out by name
sound? does the test still fail when it should? is the grade right: is model 94 "a wrong
optimum" by the rubric below, or within what the search promises with its tolerances?).

## What to look for

Grade each finding critical, high, medium or low by what can happen to a user of the solver:
critical is a wrong answer (a cut that removes a point the search should admit, a wrong
optimum, a wrong bound reported as proved); high is an answer lost (a failure or a hang where
there was an answer) or a claim of a row that is false; medium and low below that.

1. **Validity in the loop.** Each cut is valid for exact integer points of the LP it was read
   from (CUT-20, CUT-21). In the loop the LP holds cuts of earlier rounds as rows, of every
   family, cleaned and relaxed: is a MIR cut aggregated from them still valid for the original
   problem? The point handed to the separator is a re-solve's point, feasible only within the
   engine's tolerances: can that make a cut invalid, or only decide which cut is found? The
   search admits points with tolerances (`IncumbentRule`, integrality 1e-6, feasibility 1e-7):
   construct, if you can, a small model on which `BranchAndBound(cuts:` MIR alone`)` loses or
   changes the optimum that `cuts: .none` finds. A constructed counterexample in doubles, run
   in the frozen copy, is worth more than an argument.
2. **The separator** (`mirCuts`): the limit (rows tried, not cuts), the order, the cleaning and
   its `minEfficacy`, the gate, the preconditions against what `CutLoop.separate` hands in
   (`x.count == lp.n`? always?), duplicates and what the pool and the summary make of them,
   cost per round on a large LP (it is called with `maxCutsPerRound` = 100 start rows; nothing
   below it looks at the gate; `startRows` reads every row; `partner` reads every row of a
   column): can one round take minutes on a MIPLIB-sized model, with a deadline pending?
3. **The loop** (`separate`, `runCutLoop`): the order of the families, the stop between them,
   what `CutSummary` counts, the interplay with `CutPool.select` (rank of `.mir`), with
   `droppingSlackCuts` and with `Cuts.AfterDropping.solvedAgain`.
4. **The tests**: for each test of the group, name the mutant of the code that it lets pass,
   if there is one (state the mutant as a one-line change and say why every test still
   passes; run it in the frozen copy if you can). Is `mirCutsAreValidInTheLoop` able to fail?
   Are its minimums honest? Does any test assert less than its doc comment says?
5. **The runner** (CUT-22.4): the parsing (`on`, `off`, lists, unknown names, empty values),
   the exit before the file is read, the fields of the record, the note in `run-panel.py`
   (what happens to a panel run when the runner exits 2?), and the changed needle of the
   finding test `anUnsetVariableLeavesTheInitializersDefault` (it must still fail for the
   reason it states).
6. **The measurement** (CUT-22.5): are the numbers in the handbook section the numbers of the
   records? Is "root gap closed" computed as the row states, with the right reference and the
   right sign for a minimization? Is anything concluded that two runs of 15 s cannot show?
7. **The sentences**: every doc comment and every "Built" text of the rows (in
   `REVIEW/spec-rows.md`) is a claim. Name each one that is false or that says more than was
   checked.

## Report

For each finding: a number, the grade, the file and line, what is wrong in one or two
sentences, the evidence (the input and what came out, or the mutant), and what a repair or a
test would be. Then: what you checked and found sound, in a few lines; what you did not check.
Redo arithmetic in exact fractions (`python3 -I` with `fractions.Fraction`) where a number
matters. Do not pad: a short report with five real findings is better than twenty weak ones.
