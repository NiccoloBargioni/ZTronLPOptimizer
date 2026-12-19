# PRE-10.6 — `.slackColumns` joins `.all`; a row left without bounds is P2's

## Not as the brief asks (read first)
1. **The sets of tests with an issue are not equal before and after.** `ZTronLPCoreTests`: equal (13 tests).
   `ZTronLPSimplexTests`: the 11 of before plus **7 new**. `ZTronLPInteriorPointTests`: 0 before, **2 new**.
   Lists: `before/*.issues.txt`, `after/*.issues.txt`, `after/*.issues.diff`; the first issue of each new one:
   `after/new-red.txt`. None was edited. The kit has `.slackColumns` in `.all`, as the row says; whether it should
   go in before these are settled is the coordinator's / owner's call (the kit of PRE-10.5 is the state without it).
   | test (file) | what it shows |
   |---|---|
   | `theRayOfAnOrdinaryModelHolds` (UnboundedClaimTests) | **a ray that is no ray**: "ray [1.0, 0.0]" |
   | `findingAScaledInputWithoutPresolveReturnsARayOfAnotherSpace` (ScaledInputTests) | the same with presolve on: ray [1, 0], excess 1.0 |
   | `onTheReviewsModelTheInteriorPointAnswersUnbounded` (CrossoverUnboundedClaimTests) | `analysis.crossover` is nil with presolve on (not looked into) |
   | `aPresolveThatRunsHandsOnAProblemWithoutFactors` (UnboundedClaimTests:1527) | pins `ran.isIdentityMapping` on a model P5 now solves: a pin of the reduction |
   | `theRuleDoesNotCarryOverFromWhatPresolveLeaves` (UnboundedClaimTests:1399) | pins `fired(.singletonRows) == 1` and the reduced size: a pin of the reduction |
   | `findingAColumnThatMayNotEnterIsReadAsOptimality`, `findingF2AToleratedCrossingIsAnEnginesOwnClaim`, `findingF5APublicRayIsNotCheckedOnTheProblemAsGiven` (Simplex), `findingF1TheInteriorPointWithdrawsATrueClaim` (InteriorPoint) | "Known issue was not recorded": a finding kept red by design no longer shows with the default presolve (its model does not reach the engine as before). Not looked into one by one. |
   **The cause of the first two, with its smallest example** (`probe.txt`, line PROBE-RAY; Core alone, no engine):
   `min −x, x − s = 0, x ≥ 0, s ≥ 0` (s without cost) is unbounded along (1, 1). With the default rules of this
   step: P5 takes s (the row becomes `x ≥ 0`), the row goes as a singleton row, x is an empty column that improves
   forever: outcome `.solved`, `unboundedColumn = 0`, `usedRulesBeyondV01 = true`. A ray on that column alone,
   (1, 0), breaks the row by 1. `expandPrimalRay` gives a removed slack 0 (PRE-10.3 left it so: §7.5 does not
   require rays of P2–P8 and relies on the second solve without presolve). Without P5 the same run is the identity
   and (1, 1) passes `rayCheck`. So with P5 among the defaults an engine that builds its ray from `unboundedColumn`
   or from `expandPrimalRay` and does not solve again returns a certificate that fails on the problem as given.
   Which of the two the engines do I did not read (other targets). A test for it, kept out of the suite:
   ```swift
   let lp = denseLP(rows: [[1, -1]], rl: [0], ru: [0], c: [-1, 0], xl: [0, 0], xu: [inf, inf])
   let pre = Presolve.run(lp)                       // .solved, unboundedColumn == 0, direction 1
   if let j = pre.unboundedColumn {
       let ray = (0..<2).map { $0 == j ? pre.unboundedDirection : 0.0 }
       #expect(lp.rayCheck(ray) == nil, "ray \(ray)")
   }
   ```
   Run once as a temporary test and removed: red, `ray [1.0, 0.0]`, `rayCheck → 1.0` (the last lines of `probe.txt`).
   Not repaired: a ray postsolve for the slack (d_j = −(a_i·d)/a where the row asks it) is not in the rows.
2. **The red run of this step trapped** instead of recording failures: with `.all` as before, `Presolve.run(lp)` in
   `aRowFreedByItsSlackIsRemoved` did not solve the model and the test called `expandPrimal([])` on a reduced
   problem with columns (`red.log`: "Index out of range"). I added a guard to the test afterwards
   (`guard pre.outcome == .solved`) and did not repeat the red run, so `slackColumnsAreInTheDefaultRules` was not
   seen red by itself (the process died first).

## Built
- `Presolve.swift` (`Presolve.since-10.5.diff`): `Rules.all = v01 ∪ {redundantRows, forcingRows, dominatedColumns,
  slackColumns}` with its doc comment; the file header's entry for P5.
- `PresolveRules+SlackColumns.swift`: the header's paragraph on a row left without bounds.
- Nothing was needed for "a row left without bounds is removed by P2": P5 sets `changed`, and on the next pass a row
  with both bounds infinite is redundant for P2 (two or more columns), a singleton row that tightens and claims
  nothing (one column), or an empty row (none): dual 0 in each case (`free_widened_dual_zero`).
- With `.redundantRows` off the freed row is removed by the singleton or the empty-row rule where it loses its
  columns, and otherwise stays free in the reduced problem; the postsolve is the same (value by stages 2 to 4, the
  row's dual handed through as the engine gives it; a logical that is nonbasic and `.free` is handed through).

## Tests
- `aRowFreedByItsSlackIsRemoved`: `x + y + s ≥ 3`, s free, default rules: P5 once, P2 once, solved; x = (0, 0, 3)
  (`free_widened_value`: stage 1 skipped, no bound, the quotient), y = [0], statuses
  [atLower, atLower, basic, atLower], factorable, reduce after expand; the steps; a slack with a lower bound in such
  a row; a row free from the start (`free_row_value`: the slack's lower bound); P2 off; P5 alone (the free row stays).
- `slackColumnsAreInTheDefaultRules`.
- Brought up to date in `PresolveTests`: `forcingRowsAreInTheDefaultRules` compared `.all` with the set of PRE-09.6;
  the composition of the default set at an earlier step is not a promise (PRE-09.6 updated the same line). No other
  test of `PresolveTests` turned red.

## The two invariant suites, with the rule on (`probe.txt`; temporary prints, removed)
- `postsolveInvariantsHoldOnRandomProblems`: P5 fires **2 times, on 1 of the 13** problems that get past the
  presolve (47 of the 60 are infeasible, with and without P5: no verdict differs).
- `postsolvedDualsAreOptimalOnConstructedProblems`: **22 times on 17 of 120**.
  Both pass. The random suite does not test the rule; the constructed one touches it. The rule is tested end to
  end by `slacksExpandToAFeasiblePoint`, `slackColumnsKeepTheRowDual` and `slackColumnsPostsolveTheBasis` (451 to
  476 slack steps per rule set on the 100 planted instances) and the hand-built tests.

## Red and green
- `red.log`: the trap (item 2). `green.log`: `ZTronLPCoreTests.PresolveTests`, 135 tests passed.
- Before: `before/` (run on the copy as it started). After: `after/` (run on the sources of this kit).
  Core 566 → 586 tests, 40 issues both times; Simplex 436 tests, 116 → 129 issues (known 85 → 77);
  InteriorPoint 90 tests, 0 → 9 issues (known 8 → 4).
