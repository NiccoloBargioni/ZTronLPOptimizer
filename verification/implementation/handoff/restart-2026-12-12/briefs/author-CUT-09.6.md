# Step CUT-09.6: cover cuts are valid by enumeration (one test, no source change)

You build one step of a Swift package (a linear and mixed-integer solver; Swift 6, Swift
Testing): a test over generated instances. Work only in the scratch copy
`/private/tmp/claude-501/s/496794050816/scratchpad/pkg` and in
`/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09.6/`. Do not read or write
anything in `/Users/admin/Documents/ZTronLPOptimizer`. Nothing committed, nothing downloaded,
no other agents.

**Budget: 8 minutes of work. It is a hard stop: at 8 minutes hand back what you have and say
what is missing.** Add nothing the row does not ask for.

## The row

> CUT-09.6. Test only: 200 binary instances with knapsack rows (debug 40), covers separated
> from the LP optimum. Done when: `coverCutsAreValidByEnumeration`: every cut holds to 1e-7 at
> every point of `IntegerEnumeration.feasiblePoints`.

## What is there (read these, nothing else is needed)

- `Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift`:
  `KnapsackCoverCuts.coverCuts(lp:x:bounds:feasibility:minEfficacy:) -> [Cut]`, the round of
  cover cuts at a point `x` (`feasibility` has no default: hand it `1e-7`, the default
  feasibility tolerance of a run; `minEfficacy: 1e-5`). Its cuts are taken from a knapsack row
  whose capacity no admitted point can pass (`admittedKnapsackRow`), not from the row on the
  stored numbers (`knapsackRow`): a cover certified on the stored doubles alone can remove a
  point the solver admits (`0.8x + 1.1y ≤ 1.9` gave `x + y ≤ 1`, which removes (1, 1)).
- `Sources/ZTronLPBranchAndBound/Cuts/Cut.swift`: `Cut` (`columns`, `coefficients`, `lower`;
  stored as `Σ coefficient·x ≥ lower`), `violation(at:)` (`lower − a·x`).
- `Sources/ZTronLPTestSupport/Enumeration.swift`:
  `IntegerEnumeration.feasiblePoints(of:limit:) -> [[Double]]?`.
- `Sources/ZTronLPTestSupport/Generators.swift`: `SeededGenerator(seed:)` (`integer(in:)`,
  `chance(_:)`).
- `Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift`: the group's tests, your file; see
  `aFractionalKnapsackOptimumIsCutOff` for how a small problem is built (`denseMIP`) and its
  LP optimum found (`Simplex(.dual, presolve: false)`).

## What to build

One test, `coverCutsAreValidByEnumeration`, at the end of the `extension CutTests` in
`Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift` (the group's tests are there; the row's
file list names `CutTests.swift`, the suite they extend).

- 200 instances in a release build, 40 in a debug build (`#if DEBUG`), from one fixed seed.
- Each instance: binaries only (few enough to enumerate), one to three rows that are knapsack
  rows on at least one side, a linear objective; the LP optimum of the relaxation; the cover
  cuts at that optimum; every cut checked at every point of
  `IntegerEnumeration.feasiblePoints(of:)`: `cut.violation(at: point) <= 1e-7`.
- The instances must reach what the code does: `≤` sides and `≥` sides, negative coefficients
  (complemented items), whole coefficients and coefficients with one or two decimals,
  capacities that are the sum of a subset of the weights (the case that showed the defect
  above) and capacities that are not.
- The test must not pass empty: expect, with numbers you measured, that enough instances have
  an oracle point, enough have a fractional optimum, and enough cuts are checked. State the
  measured counts in the test's doc comment.
- A failure message names the instance (its index and data) and the point.

Show the test red twice, each against a stub of the source that you restore afterwards:
(a) the right-hand side of `coverCut` one unit smaller; (b) `coverCuts` taking `knapsackRow`
where it takes `admittedKnapsackRow`. If (b) does not turn the test red, the instances do not
reach the defect: change the instances, not the stub.

If a cut fails on the code as it is, that is a finding: do not weaken the test, the tolerance
or the instances; report the instance, the cut and the point.

## Deliverables, in `/private/tmp/claude-501/s/496794050816/scratchpad/kits/CUT-09.6/`

`files/Tests/ZTronLPBranchAndBoundTests/CutTests+Cover.swift`, `red-a.log`, `red-b.log`,
`stub-a.diff`, `stub-b.diff`, `green.log` (`swift test --filter
'ZTronLPBranchAndBoundTests.CutTests'`: 295 tests before yours), `release.log` (your test alone
in a release build: `swift test -c release --filter coverCutsAreValidByEnumeration`; skip it
and say so if it does not fit the budget), `build.log`
(`swift build --build-tests -Xswiftc -warnings-as-errors`).

## Report (your final message)

Plain declarative sentences: what the test does, the measured counts (instances, with an
oracle point, with a fractional optimum, cuts, points checked) in debug and in release, the
two red runs with their issue counts, every choice the row left open, the minutes you used,
what you did not do, anything you found wrong.
