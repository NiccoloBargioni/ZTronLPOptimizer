# Review of step MPR-02.1 (the parameter `BranchAndBound.presolve`), Opus 5.5 · high

Tree: `step1/tree` (the package after step 7). Tests: `step1/tree/Tests/ZTronLPBranchAndBoundTests/ReviewMPR02Step1Tests.swift`;
run: `step1/review.log` (debug, 3 tests, 0.04 s of test time: 1 red finding, 2 green confirmations).
No source file was edited (no mutant needed a run: see "Mutants").

## Findings

### 1. Medium: two comments still say the search hands its engine the problem in the original column space

- `Sources/ZTronLPBranchAndBound/NodeLPStrategy.swift`, lines 7–8, the convention every
  engine (also a user-defined one) is written to: "`lp` is the problem branch and bound hands
  to `makeWorker` (its own working copy, in the original column space)".
- `Sources/ZTronLPBranchAndBound/TreeSearch.swift`, lines 462–464 (`isFeasible`): "on the
  problem the search holds, which is the problem after the bounds-only presolve and not the
  problem as given: every row and column is there".

With `presolve: .reduce`, which this step introduces, both are false by design (§7.7: node LPs,
bases, bound changes live in the reduced column space). The wiring that makes them false is
step 2's (and `TreeSearch` is step 3's file), but neither the step nor the group touched
these sentences (`group.diff` does not include `NodeLPStrategy.swift` and leaves the
`isFeasible` comment as it was). A third-party engine author who relies on the convention
(for example, mapping `context.warmStart` or column indices of the model onto `lp`) is misled.
The answers are not wrong: this is a false sentence, graded medium by the brief.

- Numbers: on `middleColumnFixed(.maximize)` (4 columns, 3 rows, column 1 fixed at 2),
  `makeWorker` is handed 3 columns and 3 rows, not 4 and 3.
- How I know: ran it (a recording wrapper of `Simplex(.primal)` as the node engine).
- Smallest repair: in both places say "the problem the search runs on: with `.boundsOnly`
  the problem as given (rows and columns kept, bounds tightened); with `.reduce` the reduced
  problem of `rootPresolve`, whose points the search expands before it admits them on the
  problem as given". Then turn the test into a confirmation of the new wording.
- Test: `ReviewMPR02Step1FindingTests.theWorkerIsHandedTheProblemInTheOriginalColumnSpace`
  (red: "makeWorker was handed 3 columns and 3 rows; the original column space has 4
  columns and 3 rows").

No other finding. The step's own code (the enum, the property, both initializers) meets its
row as worded.

## Checked and found sound

- **The row, as worded.** `public enum MILPPresolve: Sendable, Hashable { case boundsOnly,
  reduce }` (two cases, nothing else); `public let presolve`; the parameter stands directly
  after `cuts:` in the generic initializer (line 328) and in the `Engine == Simplex`
  convenience initializer (line 867), default `.boundsOnly` in both, and the convenience
  initializer forwards it (line 877). Read, and pinned by the step's
  `thePresolveModeDefaultsToBoundsOnly`.
- **Every existing call site compiles unchanged.** The package with its tests builds (the
  author's `MPR-02.1-build-all.log`, and my builds of the tree). The separate runner package
  `Scripts/miplib` was not built by the author: by reading, its four calls
  (`Runner/main.swift` 92, 93, 106, 107) use labels in order with the new parameter
  defaulted, and `ZTronLPOptimizer/Automatic.swift:72` and `ZTronLPBenchmarks/main.swift`
  likewise; none uses an initializer as a function reference. They compile.
- **The default did not move (critical class): nothing.** At step 1 the search did not read
  the field; the author's red log (`MPR-02.1-red.log`) shows the "before the group" guard
  green on the code before step 1's code, so its recorded numbers are the pre-group search.
  On the tree after step 7, no mode named and `.boundsOnly` named give the same answer in
  every field a caller reads, to the bit (status, objective, bound, gap, point, warnings,
  node/iteration/incumbent counts, incumbent history without its clock, root point, duals,
  reduced costs, objective, `finalBasis`), with the primal simplex through the convenience
  initializer and the dual simplex through the generic one, on four models; the default
  root keeps its duals and carries no "presolved relaxation" warning. Test:
  `ReviewMPR02Step1ConfirmationTests.noModeNamedIsBoundsOnlyInEveryField`.
- **The parameter reaches the search through both initializers, and the constant of a
  removed column is in every number a user sees, under both senses.** On a model whose
  presolve removes column 1 of 4 (fixed at 2, cost 5), maximized (16.5) and minimized (3.5):
  `.reduce` from both initializers runs on the reduced problem (warning, `root.dual == nil`),
  ends optimal with 4 values and the removed column at 2; `objectiveValue` is the optimum and
  the model's objective at the point; `bound` and `gap` equal `.boundsOnly`'s to 1e-9; the
  bound is above the objective for the maximization and below for the minimization; the
  history ends at the objective and improves in the model's sense; every `.boundImproved`
  event is on the bound side of the optimum and every `.newIncumbent` on the other. The
  group's own objective tests are minimization-only with the removed column last
  (`fixedColumnOfCostFive`); this pins maximization and a column in the middle. Test:
  `ReviewMPR02Step1ConfirmationTests.aColumnRemovedInTheMiddleUnderBothSensesAndBothInitializers`.
- **Doc comments the step wrote.** The `.boundsOnly` case ("bounds are tightened and every
  row and column is kept … in the columns of the problem as given") matches the search's own
  comment and `rootPresolve` (mode `.boundsOnly`, rules P2/P3/P4 as bound changes, rows
  kept). The step's interim sentence on `.reduce` ("the search reads it from step MPR-02.2
  on") was replaced by step 2 and is gone from the tree. `presolveRules`'s doc says what
  `.reduce` does with it.

## Mutants

Of the step's code, by reading (each is a one-line change):
- generic initializer default `.reduce`: killed by `BranchAndBound(engine: Simplex(.dual)).presolve == .boundsOnly`;
- convenience initializer default `.reduce`: killed by `BranchAndBound().presolve == .boundsOnly`;
- convenience initializer forwards `.boundsOnly` in place of `presolve`: killed by `BranchAndBound(presolve: .reduce).presolve == .reduce`;
- generic initializer stores `.boundsOnly`: killed by `BranchAndBound(engine: Simplex(.dual), cuts: .none, presolve: .reduce, gap: Gap()).presolve == .reduce`;
- the parameter moved after `gap:`: does not compile against the test's `cuts:, presolve:, gap:` order.
No surviving mutant; none was run. My `noModeNamedIsBoundsOnlyInEveryField` also kills the
two "default `.reduce`" mutants through the search's answer (duals, warning), not only
through the stored property.

## Remarks, not findings

- `engineName` is "BranchAndBound<Simplex(.primal)>" in both modes, so a `.started` event or
  a type-erased analysis does not say which mode ran, although the root analysis has a
  different shape. The protocol's doc says a strategy overrides the name "to show its
  configuration"; `cuts` and the other parameters are not shown either, so this is the
  package's existing practice, not this step's omission. No row asks for it.
- `Automatic` (ZTronLPOptimizer) exposes `cuts` and not `presolve`; no row asks for it
  (§7.7: the default is decided by G4).
- `rootCuts` (static, no mode) describes "the cuts a search with `cuts` would hand to its
  tree" with "the bounds-only presolve" named, so it is true as written; it does not
  describe a `.reduce` search.

## What I did not check

- Steps 2 to 7's own code (index mapping in `TreeSearch.offer`, the root analysis rebuild,
  the presolve outcomes, admission): left to their reviewers; I ran only the two sequences
  above through it.
- The "before the group" numbers against a build of the pre-group code (the base tree is
  outside my folder); I relied on the author's red log of step 1.
- Non-deterministic searches, the interior point as node engine, cuts switched on, with
  either mode.
- I did not build `Scripts/miplib` (a second full build on a shared machine); compiled by
  reading only. No release build.
