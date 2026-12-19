# Brief: step CUT-22.3 (a test only)

You write one Swift test for a linear-programming package. Work ONLY in this scratch copy of the
package: `/private/tmp/claude-501/s/642156962994/scratchpad/pkg` (call it PKG). Never read from or
write to `/Users/admin/Documents/ZTronLPOptimizer`. Do not change any file under `PKG/Sources`.
Do not start sub-agents. Stop after about 15 minutes of work whatever the state, and report.

## The row (specification v0.2, CUT-22.3)

> Test only: 200 small mixed models (debug 40), `Cuts` with only `mir` on.
> Done when: `mirCutsAreValidInTheLoop`: every applied cut has `worstCutViolation` ≤ 1e-7;
> `BranchAndBound` reaches the objective of `mixedOptimum` to 1e-6 with `mir` on and off; twenty
> deterministic runs are identical.

"mir" is the family of mixed-integer rounding cuts. Since the two steps before this one, the cut
loop separates them when `Cuts.mir` is true (`CutLoop.separate` in
`PKG/Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift`, `MIRCuts.mirCuts` at the end of
`PKG/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift`).

## What to deliver

1. A file `/private/tmp/claude-501/s/642156962994/scratchpad/kit/cut22.3-tests.swift` holding
   exactly the text to append to `PKG/Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`: a
   line `// MARK: - CUT-22.3: the cuts of the loop by enumeration`, then one
   `extension MIRCutTests { … }` with the test `mirCutsAreValidInTheLoop` and whatever small
   static helpers it needs. No new imports are needed (the file imports Testing, ZTronLPCore,
   ZTronLPNumerics, ZTronLPSimplex, ZTronLPTestSupport and `@testable ZTronLPBranchAndBound`).
2. The same text appended to `PKG/Tests/ZTronLPBranchAndBoundTests/MIRCutTests.swift`, so that
   you can run it.
3. Your final message: see "Report".

## What the test must do

- Models: 40 in a debug build, 200 in a release build (`#if DEBUG`, as
  `aggregatedCutsAreValidByMixedEnumeration` at the end of the file's first part does). Use the
  generators that are already in `MIRCutTests`: `Self.aggregationModel(k)` (small mixed models
  with every kind of bound, two of three with a variable upper bound) and `Self.mixedModel(k)`
  (every sixth one infeasible). Half of each is a sensible mix; say in the doc comment what you
  took. Do not write a new generator unless these cannot give the count.
- Options: `Self.onlyMIR` (already defined: `Cuts(gomory: false, knapsackCover: false, mir: true)`).
- Part 1, every applied cut is valid. For each model: solve the relaxation with `Self.simplex`
  (`Simplex(.dual, presolve: false)`), and where it is optimal run
  `CutLoop.runCutLoop(lp:x:basis:objective:options:tolerances:context:keepingSlackCuts: true, gate:)`
  from that optimum (the test `theLoopAppliesMIRCuts` in the same file shows the call). With
  `keepingSlackCuts: true` the result's `cuts` are all the cuts the rounds applied. For each of
  them: `IntegerEnumeration.worstCutViolation(columns:coefficients:atLeast:on:lp: Self.solveLP)`
  must not be `nil` and must be at most 1e-7 (the test `aggregatedCutsAreValidByMixedEnumeration`
  shows the call). Also expect `cut.family == .mir`.
- Part 2, the optimum is unchanged. For each model: `IntegerEnumeration.mixedOptimum(of: lp, lp:
  Self.solveLP)` is the reference (see its doc comment in
  `PKG/Sources/ZTronLPTestSupport/Enumeration.swift` for what `nil` means). Solve with
  `BranchAndBound(cuts: Self.onlyMIR)` and with `BranchAndBound(cuts: .none)`. Where the
  reference exists both must end `.optimal` with an objective within 1e-6 of it; where the model
  is infeasible both must end `.infeasible`.
- Part 3, determinism. Twenty runs of `BranchAndBound(cuts: Self.onlyMIR, deterministic: true)`
  on the same model must be identical: status, objective, primal point, node count
  (`nodesProcessed`) and `cuts.withoutTime` (the cut summary without its wall-clock time). Do it
  on a few models (three to five) on which the loop applied at least one cut, not on all.
- The test must not be vacuous: count the models solved, the models on which a cut was applied,
  the cuts checked, and the largest violation; `print` one line with them (the file's other
  counted tests do) and expect sensible minimums (for example a cut applied on at least a
  tenth of the models). Take the minimums from what you measure, with some room.
- Style of the file: a doc comment that says in plain sentences what is checked and on what;
  `Issue.record(…)` and `continue` instead of `#require` inside loops, so that a failure on one
  model does not hide the others; no `NSLock`, no `@unchecked Sendable`, no shared mutable state.
- Keep the debug run of this one test under about a minute.

## The rule that matters most

If an expectation of the row fails on some model, **do not** loosen the tolerance, drop the
model, or wrap it in `withKnownIssue`. Leave the expectation as the row states it, and report
the model (generator and k), the engine's status, the numbers, and the cut where one is at
fault. A failing test with a precise report is a good result; a passing test that hides a
failure is not. (A known open finding of this code base: a search with cuts can end
`.numericalFailure` on a small mixed model with fractional data where the search without cuts
ends `.optimal`. If you meet it, report it exactly; do not work around it.)

## How to run

    cd /private/tmp/claude-501/s/642156962994/scratchpad/pkg
    swift test --filter ZTronLPBranchAndBoundTests.MIRCutTests/mirCutsAreValidInTheLoop
    swift test -c release --filter ZTronLPBranchAndBoundTests.MIRCutTests/mirCutsAreValidInTheLoop

The debug build is incremental (under a minute). The first release build takes several minutes;
run it once, after the debug run is settled. Then run the whole suite once in debug
(`--filter ZTronLPBranchAndBoundTests.MIRCutTests`) to see that nothing else changed (166 tests
passed before yours). Save the three outputs as
`/private/tmp/claude-501/s/642156962994/scratchpad/logs/cut22.3-debug.log`,
`cut22.3-release.log` and `cut22.3-suite.log` (redirect, then grep them; do not print them whole).

## Report (your final message, plain text)

- pass or fail for the debug run and for the release run, with the test's printed line of each;
- for every failing expectation: model, status, numbers;
- which generators and how many models of each, on how many models a cut was applied, and on
  which models you ran the twenty runs;
- anything in the row you could not do as written, and why.
