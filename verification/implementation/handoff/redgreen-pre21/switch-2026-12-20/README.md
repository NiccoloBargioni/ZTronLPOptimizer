# The switch of rule M1's tolerance (2026-12-20)

The owner, 2026-12-20, on the closing question of the PRE-21 report ("Should I build a switch
for how the rule reads the tolerance (HiGHS's way as the default, the row's own tolerance as
the other), so the sweep can decide between them?"): **"Build the switch"**.

## What it is

`Presolve.Options.boundTighteningTolerance: BoundTighteningTolerance` (`.column`, `.row`;
default `.column`) and `BranchAndBound(boundTighteningTolerance:)` (default `.column`), which
hands it to the root presolve. Read by rule M1 only (mode `.boundsOnly`).

- `.column`: the rule as it was after the repairs of the same day. Not a line of it changed.
- `.row`: `PresolveWorkspace.boundTighteningByTheRowsAllowance()`. A `LinearPropagator`
  (§8.2, group PRP-01) is made over the problem, given the run's working bounds and
  propagated; its promise is the reading (no bound excludes a point the incumbent rule
  admits). An integer column takes its bounds where they are tighter. A continuous column
  keeps its bounds. A column whose propagated bounds pass each other inside the tolerance
  keeps its bounds. `.infeasible` of the propagator ends the run.

No arithmetic of M1's own was added, so no Lean file was written: the bounds are the
propagator's, and what is new is which of them are written.

## A change of design on the way, measured

The first form wrote the propagator's bounds on every column. On the review's 300 mixed
models the search then gave up at the root on 3 models with primal nodes (seeds 58, 118, 173)
and 8 with dual nodes (20, 58, 118, 126, 127, 173, 243, 277) that it solves without M1
(`first-form-all-columns.log`). Cause, read on seed 58: a continuous column's bound with the
row's allowance lies 4e-11 beyond what the row `3150·x ≤ 6070.4` allows it; the row stays in
the problem, the engine stops at the bound within its own tolerance on the scaled row, the
row is missed by 1.27e-7 and the incumbent rule (1.13e-7 there) refuses the point; no integer
column is left to branch on (the failure of §13.17 item 48). Such a bound tells the engine
nothing the row does not. The session kept the reading to integer columns, whose bounds are
integers. **This is the session's choice, not the owner's.**

## Tests (written first)

- `Tests/ZTronLPCoreTests/BoundTighteningToleranceSwitchTests.swift`, 9 tests.
- `Tests/ZTronLPBranchAndBoundTests/BoundTighteningToleranceSwitchAnswerTests.swift`, 6 tests.

Red before the reading existed, both cases alike (`red-before-the-switch.log`): 6 tests (the
small coefficient and the large magnitude, in the presolve and as answers; the crossing; the
probe). Green after (`green-after-the-switch.log`): 9 of 9 and 6 of 6.

What they hold:

| | `.column` (default) | `.row` | without M1 |
|---|---|---|---|
| `0.05·x + y ≤ 0.05 − 2e-8`, maximize x | x ≤ 0, answer 0 | x ≤ 1, answer −1 | −1 |
| the review's large-magnitude model | infeasible | optimal, the same objective | optimal |
| the rounding model of item 42 | 60,242,702 | 60,242,702 | |
| the review's fixed-neighbour model | optimal | optimal | optimal |
| 300 mixed models, differing from "without M1" | seeds 119, 191 | seed 191 | |
| 200 instances, 216,066 integer points (release) | none lost; fired on 169, 380 bounds | none lost; fired on 174, 346 bounds | |

Seed 191: without M1 a node LP hits its iteration limit; with `.row` the root LP does; with
`.column` the search is optimal. Neither of the first two answers; the test pins that.

The two finding tests of the default stay red on purpose
(`theAnswerDoesNotDependOnM1BehindASmallCoefficient`,
`theDefaultSearchAnswersAsWithoutM1AtALargeMagnitude`): the switch decides nothing.

## Runs

- Debug, the checkout, filter `BoundTightening|Presolve` (`filter-debug.log`): the switch's
  two suites pass; 41 failing names in the filter, every one of them in the last whole
  suite's list (`../repair-2026-12-20/whole-suite/checkout-final.red.txt`), none new
  (`filter.red.txt`).
- Release, a scratch copy level with the checkout, filter
  `BoundTightening|PresolveMILPTests` (`release-filter.log`): core 40 of 40; branch and
  bound 18 tests, the two findings of the default fail on purpose.
- **The whole suite was not run** after the switch. The default path differs by one test of
  an option (`if boundTighteningTolerance == .row`).

## Not built

- The benchmark runner's setting: built afterwards, see the last section.
- `Automatic()` and `BranchAndBound.rootCuts` do not take the parameter (the second does
  not take `presolveRules` either).
- The cost of `.row` (a propagation over the whole problem in each pass) was not measured.
- What `.row` loses by leaving continuous columns alone was not measured beyond the table.

`sources-against-HEAD.diff` is the checkout's diff of the four source files against the last
commit: it holds the repairs of the same day too. `interface.py` is the first step (the
interface, both cases alike).

## The runner's setting (the same day; the owner: "Add the setting")

`ZTRONLP_M1_TOLERANCE=column|row` in `Scripts/miplib/Sources/Runner/main.swift`: the four
`BranchAndBound(...)` strategies take `boundTighteningTolerance`, and their records carry
`m1Tolerance`, the value as given. Unset: the default, no field. Any other value: exit 2
before the file is read. `Automatic()` does not take it and its record does not claim it.
`run-panel.py` passes the environment on as it does `ZTRONLP_CUTS` (its header says so); a
sweep is run once with `ZTRONLP_M1_TOLERANCE=row` and once without.

Tests, written first: `Tests/ZTronLPIntegrationTests/RunnerBoundTighteningToleranceTests.swift`,
4 tests on the small-coefficient model as an MPS file (objective 0 with `column` and unset,
−1 with `row`). Red against the runner as it was (`runner-red.log`: 3 tests, 11 issues),
green against the rebuilt release runner (`runner-green.log`: 4 of 4).

**Found on the way: the runner's binary was of 2026-12-19, older than step PRE-21.6.** Every
whole suite of 2026-12-20 ran the runner's tests against a runner without M1 among the
default rules. Rebuilt, one older test fails that did not: `theRootBoundsAreRecorded`
(`RunnerCutsFindingTests.swift`, row CUT-22.4). On its fixed-charge model the root presolve
with M1 fixes the three binaries at 1 (x_i ≥ 1 from the demand row, so y_i ≥ ½, rounded),
the search ends in one node with the right optimum, 3, and no round of cuts runs, so no
root bound is recorded; the same with `column` and with `row`. The test has lost its
situation, as eleven others did at step 6; the runner has no setting for the presolve's
rules, so it was left red and put to the owner. **The owner: "Give it a new model".** The
model has four pairs now (`PanelRunner.fixedChargeFile()`; `fixedcharge4.mps` here): the
demand row gives x_i ≥ −1, M1 tightens nothing, and the cut loop has the model. Tried on
the rebuilt runner before the test was touched, three strategies, four cut settings, both
readings: 2.5 before, 2.999999996 after with `mir`, optimum 3, the numbers the test asked
for, so no expectation changed. `runner-after-new-model.log`: the test passes; of the 11
tests of the filter the two that fail are the older ones that fail on purpose. The two other failing names of that file
are older and fail on purpose.

