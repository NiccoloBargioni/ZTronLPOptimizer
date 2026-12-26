# Review of step MPR-04.3 (the basis postsolve of the doubleton equations)

Reviewer: claude-opus-5-6 (Opus 5.6). Read and built only in `step3/tree`. Test file:
`tree/Tests/ZTronLPCoreTests/ReviewMPR04Step3Tests.swift`: 9 tests in 2 suites, 5 red (4 findings), 4 green,
6 to 12 s in debug; output in `review.log`. "Ran" and "read" say how each thing is known. `P` is
`Sources/ZTronLPCore/Model/Presolve.swift`, `R` is `PresolveRules+Doubleton.swift` beside it.

**No critical and no high finding.** The expanded basis is right wherever the row and the proofs promise it. What is
open is the way back (`reduceBasis`), the time on one shape of problem, two sentences, and a hole in the group's tests.

## How the basis was judged

Not by the pair the postsolve hands back. For each small instance ALL optimal bases of the reduced problem were
enumerated (at most 12 kept), each was expanded, and the expanded statuses alone were factored and gave a vertex and
multipliers: what an engine started there computes. 1e-9 everywhere.

| family, rules (mode `.reduceMILP`) | instances | bases | doubleton steps | chains of 2 or more, of 3 | box of one value | defects |
|---|---|---|---|---|---|---|
| whole data, the rule alone | 2,193 | 4,620 | 4,045 | 459, 25 | 615 | 0 |
| tenths, the rule alone | 591 | 1,139 | 1,107 | 133, 9 | 125 (and 39 narrower than 1e-9) | 0 |
| whole and tenths, v0.1 + rule | 1,492 | 1,941 | 2,801 | 350, 25 | 410 | 0 |
| whole and tenths, default rules + rule | 1,050 | 1,104 | 1,771 | 249, 18 | 60 | 0 |
| split equations and singleton rows, v0.1 + rule | 742 | 1,323 | 1,085 | 87, 0 | 164 | 0 |
| the same, default rules + rule | 695 | 742 | 1,124 | 136, 8 | 82 | 0 |

"Default rules" is `Rules.all` without `.boundTightening` and `.integerRows`, which leave no step. The families hold
degenerate and dual-degenerate optima, fixed, one-sided and free columns.

## Findings

### 1. Medium: `reduceBasis` returns one basic column too many for every transferred end (P:2486)
Tests `anExpandedBasisOfATransferredEndReducesToTheBasisItCameFrom`,
`everyExpandedBasisReducesToTheRightNumberOfBasicColumns`. RAN.
- 500 instances under the rule alone: 210 have a transferred end, and all 210 come back with a wrong count (one or two
  too many). 240 come back equal. The other 50 have the right count and another status.
- Who calls it: only `Simplex.solveReduced` (`Simplex.swift:350`, `366`), for `.basis` and `.incremental` starts (read).
  `BranchAndBound.expandedSimplex` calls `expandBasis` alone. The rule does not run in mode `.full` in this tree, so
  **no caller gets such a basis today**. That is why this is medium.
- What it will cost once the rule is in the default LP presolve (step 5): the engine cuts the surplus column off and
  goes on (`loadBasis`), so no wrong answer is expected, but a warm start from the optimal basis is no longer free. Ran
  in the probe, dual method, planted instances: own basis 0 iterations on all 149; through expand and reduce 369
  iterations on the 101 with a transferred end, 84 of them not at 0. All 149 cold solves take 2,011. **It should be
  repaired before step 5; it would be high there.**
- The doc of `expandBasis` says so (P:1911 to 1913); the doc of `reduceBasis`, which has a paragraph for each other
  rule, does not name this one.
- Smallest repair: in `reduceBasis`, for `.doubleton`: where x_j is nonbasic and x_k basic, x_k gets the end that
  bound of x_j supplied (`.atUpper` gives the lower end for q > 0 and the upper one for q < 0; `.fixed` where the box
  after the step is one value), if the record's flag says that end was transferred.

### 2. Medium: with duals, the time is quadratic in the equations that share one kept column (P:2220)
Test `theTimeOfTheBasisExpansionGrowsWithTheProblem`. RAN, debug, loaded machine.
- `x_i + y = 5`, i = 1..N, all integer, `Rules.milp`: the rule takes all N in one pass and presolve is quick. Each step
  undone sums the whole column of y (`doubletonLean`). 0.034 s for N = 400, 0.566 s for 1,600: 16.6 times. Two later
  runs gave 20.5 and 13.6 times (4 would be linear; the test allows 8). For 2,000:
  1.45 s with duals, 0.004 s without, 0.26 s for the presolve itself.
- `expandDual` (P:1561, step 2) has the same sum: under the rule alone 0.11 s for N = 500, 7.4 s for 4,000.
- Reached by `BranchAndBound(presolve: .reduce)`, which expands the root basis with duals (read). Where the x_i have a
  second row, the rule's work limit bounds the steps and the time stays small beside the presolve (888 steps, 0.43 s
  against 6.1 s).
- Not measured in release.
- Smallest repair: do not ask for the lean where neither end was transferred and the status is not `.fixed`; nothing
  reads it there. In a star like this one only the first steps move an end.

### 3. Medium by the brief's scale (a sentence): not true for a rounded end (P:1897, P:1963)
Test `aNonbasicColumnOfThePairIsOnTheValueExpandPrimalGivesIt`. RAN.
"with every nonbasic column of the pair on the value `expandPrimal` gives it". Where x_k is integer and its transferred
end was rounded it is not: `x0 + 2·x1 = 5`, x0 in [0, 2], x1 integer gives x1 ≥ 2, the point has x0 = 1, and the basis
calls x0 nonbasic at 2. The basis's own vertex has x1 = 1.5. "With an optimal basis ... the expanded basis is optimal"
at P:1962 has the same exception. The proofs say it (`Y9c_rounded_end_refuted`) and so does the author's open choice
10; the code does not. The rule's only caller today is the integer mode. Nothing relies on the sentence:
`expandedSimplex` calls the basis "a start for an engine and not an optimal basis".
Repair: name the exception in both comments.

### 4. Low (a sentence): what a wrong sign by δ costs the basis (P:1964 to 1967)
Test `aReducedCostWithinTheToleranceStaysWithinItInTheExpandedBasis`. RAN.
"comes back basic with that δ" describes the pair `expandDual` gives. The multipliers of the basis, which an engine
computes, always put δ/|q| on x_j. With δ = 5e-8 (inside the tolerance 1e-7) and q = 0.01 that is 5e-6, outside it. No
other choice of statuses avoids this; only the sentence can change. Not met in practice, see open choice 1 below.

### 5. Medium (a hole in the group's tests, the code is right)
The basis walk moves the equation's dual (P:2224) and tells the waiting steps (P:2225). **All 436 tests of
`PresolveTests` and `PresolveMILPTests` stay green with either line removed** (RAN). The basis is then wrong where a step
undone later reads that dual: instance 143 of my family misses dual feasibility by 4.5 with either line gone (its twin
in tenths by 8.0). Such instances are rare: at most 2 seeds per rule set, out of 700 to 1,200.
Killed now by `aStepUndoneAfterADoubletonReadsTheDualThatMoved` and
`everyOptimalReducedBasisExpandsToAnOptimalBasis`, both green on the tree.

## The questions of the brief

- **Open choice 1's price: none seen.** Probe with the engine: 150 planted instances, both methods, the planted columns
  in units spread over 1, 1e±2 and 1e±4, so |q| from 3.3e-5 to 5.0e4: 894 solves. A status on a transferred end with the
  wrong sign: 6 to 11 per run of 149, worst δ 2.8e-14, worst δ/|q| 1.5e-11. **0 iterations from the expanded basis on
  all 894.** (1 instance of each 150 was skipped, not looked into.)
- **Open choice 5, without duals: primal feasible in every case.** 8,732 feasible bases, optimal or not, on 2,000 seeds;
  1,878 of them on problems with a fixed case. Of 4,620 optimal ones 506 come back not dual feasible (11 %), and of the
  1,139 in tenths 108. All are in the fixed case, as the doc says; outside it both forms return the same statuses.
- **Open choice 7, a box of one value: sound.** The count stays m and the end is right in 1,456 steps of that kind. The
  author's planted instances have none.
- **Open choice 8, ends ulps apart: sound**, 39 such steps in the tenths family.
- **The author's third loosening is what he says.** Seed 41: x1 has [0, 2.27e-18] after the step, the lower end its own,
  the upper one from x16; the point is at 0 and d'_k = −4.998. The sign is the only thing that can name the end, and the
  repaired test reads it so. An engine names it the same way, because its status and sign agree.
- **Cascades and other rules' steps** on the same rows and columns (singleton, duplicate, forcing, slack, dominated,
  merged, redundant, free singleton, fixed, empty): in the table, 0 defects.
- **What MPR-03's findings mean here.**
  - *A crossing within the tolerance* (MPR-03.5, finding 1), RAN: q = 1e6, x1 ≥ 1 + 8e-8, the end 1 from x0. With cost
    +x1 the own end is taken and the vertex of the expanded basis has x0 = −0.08. With cost −x1 the transferred end is
    taken and the vertex misses by 8e-8. So the basis inherits the defect; the repair belongs to MPR-03.
  - *A chain of doubletons* (MPR-03.6, finding 1), RAN as a linear program: ratio 10, lengths 12, 15 and 20, and ratio
    1000, length 7: m basic columns, the right optimum, 0 iterations. The loss shown there is not in the LP basis.
  - *The integer snap*: finding 3 above. The others were not tried here.

## Mutants

13, built once behind a switch, each run against the group's doubleton tests and my confirmation tests.

| mutant | the group's tests | mine |
|---|---|---|
| 1 x_j's bound swapped · 2 x_j always basic (statuses exchanged) · 4 the two ends swapped · 8 x_k's own bound swapped · 10 one flag for both ends · 13 the sign of q ignored | red | red |
| 3 the logical `.atLower` instead of `.fixed` | red | red |
| 5 the lean ignored in the fixed case · 6 x_k keeps the status it came with | red | red |
| 7 a one-value box read by its status · 9 no preference for an own end | red | green |
| 11 the dual not moved · 12 the waiting steps not told | **green** | red |

The logical left `.basic` was not built: the assertion at the end of `expandedBasis` stops the run on a wrong count.
The fixed case hangs on one test of the group, `theFixedCaseTakesTheEndByTheSignOfTheReducedCost`: it alone (with the
probing fingerprint for mutant 6) catches 5, 6, 7 and 9.

## State of the tree

`Presolve.swift` and `PresolveRules+Doubleton.swift` restored and equal to `scratch/` by `cmp`, before the final build and
run. The solve probe is out of the tree: `probe/ReviewMPR04Step3ProbeTests.swift` (it ran from
`Tests/ZTronLPSimplexTests/`); its output is in `review-try3.log` and `review-try4.log`, the mutants' in `mut/`. The
numbers for the crossing, seed 41 and the longer stars are in `review-try2.log` and `review-try3.log`; those probe tests
are no longer in the test file.

The names the tests use from the group (`doubletonRun`, `doubletonSteps`, `doubletonAlone`, `fixedCase`) are in kit
MPR-04.4 by name; the file was not compiled there.

## Not checked

- Mode `.full` (step 4) and a default solve; netlib; a release build, so no release times.
- Large problems: the enumerated instances have at most 6 columns before presolve; only the 150 planted ones are larger.
- What `loadBasis` keeps when it cuts a surplus column off, beyond the iterations counted.
- Integer models beyond the one by hand; a crossing or a rounded end inside a cascade.
- Rows without bounds (known to the author, `Y5_free_row_refuted`): not in my families.
