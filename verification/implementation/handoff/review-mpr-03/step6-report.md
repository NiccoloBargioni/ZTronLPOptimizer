# Review of step MPR-03.6 (primal postsolve, the rule in the pass, six older tests)

Reviewer: `claude-opus-5-6` (Opus 5.6). Tree: `step6/tree`, debug. Test file:
`tree/Tests/ZTronLPCoreTests/ReviewMPR03Step6Tests.swift`: 12 tests, 6 red (one per finding, 15 issues), 6 green,
7 s on the loaded machine; output in `step6/review.log`.

**Who runs the rule.** `BranchAndBound()` has `presolve: .boundsOnly` and `Automatic()` never sets it: the default search does
not run the rule, and `Simplex` and `InteriorPoint` presolve in mode `.full`, where it does nothing. It runs for a user who
writes `BranchAndBound(presolve: .reduce)`, and for one who calls `Presolve.run(mode: .reduceMILP)` with `Rules.milp`. (Read.)
All findings are in that opt-in search.

## Findings

**1. CRITICAL: a chain of doubletons loses the optimum, and the search says `.optimal`.** (ran)
`PresolveRules+Doubleton.swift`, `substitute(doubleton:)`; `Presolve.swift:1041`, `doubletonValue`.
Test: `aChainOfDoubletonsKeepsTheOptimum`.
Model: `x_t − 10·x_{t+1} = −1`, t = 0..19, every x in [0, 100], min x_0 − z, z integer with `x_20 + 2z ≤ 106.5`. The data is 1, 10
and 100.
- `BranchAndBound(presolve: .boundsOnly)`: optimal, −53 (x_0 = 0, z = 53).
- `BranchAndBound(presolve: .reduce)`: **`.optimal`, objective 24.21, bound 24.21**, violation 0, no warning about it. The bound
  is false as well.
- The same model presolved with `Rules.milp` without `.doubletonEquations`, then searched: −53.

| ratio, shift, length, cost | keep all columns | `.reduce` |
|---|---|---|
| 10, −1, 12, min | −53 | −52.9999992 |
| 10, −1, 15, min | −53 | −52.99914 |
| 10, −1, 20, max | −153 | −130.21 |
| 5, −0.5, 30, max | −153 | −53.125 |
| 1000, −1, 7, max | −153 | −141.46 |
| 10, −0.5, 25, min | −53 | `.numericalFailure` |
| 1000, −1, 5, min | −53 | `.numericalFailure` |

Why: each substitution multiplies what the last column stands for by |q|. After 19 of them one unit in the last place of x_19 is
about 10^2 of x_0; the box the last column inherits is a few doubles wide, and its ends decide x_0. Nothing limits this. The 1e8
limit looks only at coefficients written into OTHER rows, and a chain column has none by the time it leaves. D5 holds in exact
arithmetic; this is the part "nothing about doubles".
Smallest repair: keep for each column how much of a removed column one unit of it stands for (`growth[k] = max(growth[k], |q|·growth[j])`,
starting at 1) and refuse the substitution where `growth[k]` times the rounding of x_k over its box is above the feasibility
tolerance. An integer x_k is exact and needs no test. By that formula a pair with q = 1e6 and |x_k| ≤ 100 is still taken.
Not built, so its cost on healthy models is not measured.

**2. HIGH: one doubleton with a large right-hand side brings x_j back outside its bounds.** (ran)
Same places. Test: `aLargeRightHandSideKeepsTheRemovedColumnInsideItsBounds`. (By the brief's wording, a point off its bound by more
than 1e-9 relative, this is critical; I grade it high because the search refuses the point and never returns it.)
`x + a·y = b`, x in [0, 1], y continuous. The end (b − 1)/a is rounded, and `b − a·y` is then off by about a unit in the last place
of b. Example: a = 3e6, b = 7.0365e9 gives x = 1.00000034; a = 3e7, b = 7.04e10 gives 1.0000031; tolerance 1e-7. 6 of the 24 models of
the test. In the search (600 seeded models, b from 1e2 to 1e12), of the models that `.boundsOnly` solves, `.reduce` does not:

| b | rule fired | `.boundsOnly` optimal | of these `.reduce` not optimal |
|---|---|---|---|
| below 1e9 | 41 of 301 | 301 | 0 |
| 1e9 to 1e10 | 95 of 97 | 88 | 23 |
| 1e10 to 1e11 | 91 of 97 | 80 | 33 |
| 1e11 to 1e12 | 80 of 85 | 76 | 24 |
| 1e12 up | 20 of 20 | 19 | 9 |

The two endings I looked at in full are `.numericalFailure` ("... dropped 1 candidate"). In a second run (240 models) `.reduce` was wrong
on 80 and the reduced problem without the member on 6; one of the 80 was an `.optimal` with an objective off by 1.3e-5 (−6.166654
for −6.166667).
Smallest repair: the test of finding 1 covers it (growth = |q|). Clamping x_j to its recorded bounds in `doubletonValue`, where the miss
is rounding, would cure the refused points but not the inexact objective.

**3. HIGH: the snap of an integer partner's end is not measured in the removed column's units.** (ran)
`doubletonBounds`: `(value − integerSnap(value)).rounded(.up)`. The code is step 4's; from this step on it decides answers.
Test: `theSnapOfAnIntegerPartnersEndIsWorthNoMoreThanTheTolerance`. (Critical by the brief's wording: the reduced problem gains a point
and its optimum is not the model's. The user sees a failure, not a wrong answer.)
`x + M·y = b`, x in [0, M], y integer. M = 1e8, b = 4e8 + 0.25: y = 3 needs x = 1e8 + 0.25, so only y = 4 is possible; the end
3.0000000025 is snapped to 3, and the reduced optimum is y = 3, x above its bound by 0.25. M = 1e9, b = 4e9 + 2 (whole data): by 2.
M = 1e6, b = 9e6 + 0.005: by 0.005. On these three the search with `.boundsOnly` is optimal and with `.reduce` `.numericalFailure`.
For fairness: on 4 other models of the family (M = 1e6, b = 4e6 + 0.002, and like it) both searches fail.
Smallest repair: snap by at most `feasibility / |q|` (`min(integerSnap(value), feasibility·|a_j|/|a_k|)`), as D8's test does for the ratio.

**4. MEDIUM: the recorded rows take n² memory for n slacks of one row.** (ran)
`PresolveWorkspace.swift`, `record(_:rule:)`. Test: `theRowsKeptForThePostsolveStayWithinTheSizeOfTheModel`.
Each slack P5 takes from a rewritten row copies the whole row: 400 slacks keep 161,200 entries for a model of 807. At 12 bytes an entry
20,000 slacks would be 4.8 GB (computed, not run). It needs a row whose slacks become singletons after the substitution. Repair: hand the
next step the same `StepRow` while the row has not been edited (the arrays then share one buffer).

**5. MEDIUM: four sentences are false since this step.** (read; the test reads the files) Test: `noSentenceSaysThatTheRuleIsNotBuilt`.
- `Presolve.swift:62`: doubleton equations "have their members in `Options.Rules` and no rule behind them yet".
- `Presolve.swift:224`: "Doubleton equations (reserved)".
- `Presolve.swift`, `Mode.reduceMILP`: a run removes "by the same forms of the rules as a run in mode `.full`, and records the same steps".
- `PresolveRules+FreeColumnSingletons.swift:237`: "(Doubleton equations are mode `.reduceMILP` and not built.)".

**6. LOW: the comments of `expandPrimalRay` and `unboundedColumnRay` do not name the doubletons** ("0 elsewhere"). The code is right.
Test: `theCommentsOfTheRayMapsNameTheDoubletons`.

## The brief's questions

- **The row as worded.** `expandPrimal` by the formula, `reducePrimal` drops x_j, the row's test passes. "≤ 1e-9 on 100 models" holds because
  the test's entries are 1 to 9 and its chains have two links; it is not a property (findings 1 and 2).
- **Does the 1e8 limit keep |q| small?** No. It never looks at q (finding 1). With q = 1e6 a reduced point inside by 1e-9 gives x_j off by
  1e-3, as the brief computes.
- **Integral pair not rounded.** Sound in the search: it rounds x_k in the reduced problem before a point is offered, and p̂ − q̂·x_k is then
  whole exactly. For a direct caller, x_k = 2.9999999996 with q̂ = 1000 gives x_j off by 4e-7. Rounding x_j would hide that, and would pick a
  wrong integer from |q̂|·δ ≥ 0.5 on. Keep as built. (Read.)
- **`reducePrimal`.** Only `Simplex` calls it, in mode `.full`. The search does not hand a caller's start to a reduced root. (Read.)
- **Duals and basis.** `.reduce` returns duals and reduced costs as `nil`, and its comment calls the basis a start and not an optimal basis. A
  direct caller of `expandDual` gets 0 on the equation; `hasDualPostsolve` is false. No wrong dual reaches a user of the engines. (Read.)
- **Termination.** Each firing removes a column. A limit of 200 passes instead of 20 changes no bit on 200 models. (Ran.)
- **The six older tests.** Diffed against `kits/base`: only the rule sets changed (seven lines of code, and comments), no assertion and no number. Each still tests
  its name. The twins pin as much as the originals.
- **The probing floor.** I agree with the author. All 37 models and 147 edges, by another way: 128 edges follow from the two-column equations
  alone, and every edge holds at every point of the reduced boxes. That second check is weak by itself: most of the 37 reduce to a single
  point (53 points in all). The optimum on all 150 is the author's test; I did not derive it again.
- **Exact pin or floor?** Keep exact what must not move (0 gained, 0 open, 0 not held, 0 wrong, 0 larger) and make floors of 43, 186, 50, 49,
  132, 15 and the sizes. They will move with the next rule and say nothing when they do.

## Checked and found sound

- **The search** (ran): two families of 400 small mixed models with doubletons of every kind (rule fired on 105 and on 181), `.reduce`
  against `.boundsOnly` against enumeration: same status and objective to 1e-9, points hold the original to 1e-9 and are whole. The one
  difference: 15 unbounded models of the first family come back `.infeasibleOrUnbounded`, 12 of them without any doubleton (older behaviour).
- 240 models with large ratios and an integer partner: no difference in the search, but the rule fires on none of them under `Rules.milp`;
  alone it fires on all 240 and is right on all.
- The ray through an unbounded partner, the ray of an integral pair, a recorded row with a fixed column: green tests.

## Mutants (ran, one build with all three; sources restored, `cmp` clean on all 15 files)

| mutant | the step's tests | mine |
|---|---|---|
| `doubletonRay`: sign turned for an integral pair | pass | killed by `theRayOfAnIntegralPairKeepsTheEquation` |
| `rowSum`: a recorded row summed without `present` | pass | killed by `aRecordedRowIsSummedOverTheColumnsItHadThen` |
| `impliedFreePromisesHold`: compiled row for the recorded one | killed | |

## For other steps

- Step 4: with the rule set reduced by the caller (no M1), bounds that cross within the tolerance go to the midpoint, which puts x_j off by
  |q| times it (0.025 at q = 1e6), and at q = 1e-6 a model feasible within the tolerance is called infeasible. With the default rules
  neither happened on the two models tried.

## Not checked

- MIPLIB, release builds, the time of the pass on large models, `InteriorPoint` as node engine, cuts and several threads with `.reduce`.
- The repairs proposed above: none was built.
- The search results are from a scratch probe, not from the handed-back file (the Core target cannot see the search):
  `step6/probe/P6ProbeTests.swift` (last version only), outputs `step6/probe/out1.log` to `out4.log`.
