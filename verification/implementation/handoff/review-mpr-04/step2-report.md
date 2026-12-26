# Review of step MPR-04.2 (the dual of the equation on a transferred end)

Reviewer: claude-opus-5-6. Read and built only in `step2/tree`, debug. Test file:
`tree/Tests/ZTronLPCoreTests/ReviewMPR04Step2Tests.swift`, 16 tests, 4 red (one per finding), 12 green, 7 s;
output in `review.log`. Line numbers are those of the tree. P = `Presolve.swift`,
D = `PresolveRules+Doubleton.swift`, both in `Sources/ZTronLPCore/Model`.

**Verdict.** The case split is right, in all eight cases, in the fixed case, and through chains. No critical and no
high finding. The four medium ones: two about size (small |q|, large |q|·|c_j|), one about time, one sentence.
Kit 4 has the same code in the same places (read), so they stand after step 4. No default solve runs the rule.

## Findings

### F1, medium. A reduced cost that is wrong by less than the tolerance comes back 1/|q| times as wrong (P:1552, D:714)
Test `aReducedCostWithinTheToleranceIsNotMadeLargerByTheRatio`. RAN.

`x0 + 0.001·x1 = 1`, x0 in [0, 2], x1 in [0, 1e6]. x1 rests on its own lower bound with d'_k = −1e-9. The sign points
at the other end, which x0 supplied, so the dual moves. x0, at 1 in the middle of its box, gets a reduced cost of 1e-6.
The first formula leaves −1e-9 on x1.

- From the engine (probe `probe/ReviewMPR04Step2Probe.swift.txt`, both methods, `Simplex(presolve: false)` on the
  reduced problem): it stops on that pair and the expanded pair is wrong by 1e-6; with q = 0.01, by 1e-7.
- On 10,000 seeded pairs with the reduced cost off by δ (|q| from 1/128 to 128; half of the seeds forced to d'_k = 0):

| δ | as built | threshold exactly 0 | tolerance 1e-7 |
|---|---|---|---|
| ±1e-9 | 1.28e-7 | 1.28e-7 | 1.0e-9 |
| ±1e-12 | 1.28e-10 | 1.28e-10 | 1.02e-12 |
| ±1 ulp of 1 | 1.4e-14 | 1.4e-14 (+), 2.8e-14 (−) | 2.2e-16 |

  (largest reduced cost of the wrong sign in the problem as given)
- **The author's open choice 3 has it the wrong way round.** It says the tolerance "can leave up to
  tol·max(1, 1/|q|)". The tolerance leaves at most tol; the factor 1/|q| belongs to the way that was built.
- Why not critical, though 1e-6 is above 1e-7: the simplex left at most 1e-9 in my probes, and that only beside a cost
  of 1e4 (beside a cost of 1 it left 1e-10 and priced 5e-10). On 200 solves of constructed models (830 steps) the worst was
  7e-15. The duality gap does not grow: the same δ is priced over the box of x_k after the step.
- What speaks for the built way: the moved dual always leans on a finite bound. With the first formula −δ can stand
  on an infinite own bound of x_k, as it can without presolve.
- Smallest repair (tried as a mutant): read |d'_k| ≤ the dual feasibility tolerance as 0. F1 is then green, and so are the
  12 tests of the group that I ran and the ten confirmations I had by then. Better: let the status name the end where the two ends differ,
  as the Lean report says (its item 4) and as step 3 does for the basis. `expandDual` would need the statuses.

### F2, medium. d_k is not 0 where the removed column is dear (P:1554, 2166)
Test `theKeptColumnsReducedCostIsZeroAlsoWhereTheRemovedOneIsDear`. RAN.

The second formula is written as the first plus d'_k/a_k. Both terms have the size of c_j/a_j, and the rounding of
that size stays on the kept column. Hand model, cost of x1 0.3:

| q | c_j | d_k as built | with `c_k / a_k` directly |
|---|---|---|---|
| 100.1 | 123,456.7 | 3.9e-10 | 0 |
| 1,000.1 | 123,456.7 | 9.4e-9 | 0 |
| 10,000.1 | 123,456.7 | 1.0e-7 | 0 |
| 10,000.1 | 1,234,567.8 | 6.3e-7 | 0 |

The row promises 1e-9; that is missed from about |q|·|c_j| = 1e8 on, and 1e-7 from about 1e9 to 1e10 on. Relative to
|q|·|c_j| it is one rounding, so I grade it medium.
Smallest repair (tried as a mutant): after the step, read d_k again and add d_k/a_k once more. d_k is then at most
5.6e-17 on the four, and it stays right after an earlier substitution. One fingerprint of MPR-03.6 needs a new pin.

### F3, medium. The time of the dual postsolve is quadratic on a chain (P:1555, D:642)
Test `theDualPostsolveOfAChainIsNotQuadratic`. RAN.

`−x_{t−1} + 2x_t − x_{t+1} = 0`, x_0 in [0, 1], max x_N. Every step moves its dual, and each write computes the dual
of every earlier waiting step again. `expandDual`, debug: 250 steps 0.02 to 0.05 s, 1,000 steps 0.31 to 0.93 s, ratio 15 to 20
in six runs. The presolve lets the whole chain through: 1,000 doubleton steps, also under `Rules.milp`. Multi-period models look
like this. No release build was timed.
The comment at P:1517 names only "the doubleton steps that read it" for a write; it is also every step that reads those,
and so on back.
Smallest repair: mark a waiting step as stale in `wrote`, and compute its dual when a reader or its own turn asks.
The step of a waiting doubleton then costs its own entries only. Not built.

### F4, medium by the brief's scale (a false sentence), small in weight. P:1491
Test `theDualSaidToBeThereBeforeTheWalkIsThere`. RAN.
The new paragraph on the second formula was put in front of "That dual is on the equation from before the walk". "That
dual" now reads as the second formula's. Before the walk the first formula's is there (3 in the hand model, against 1/2).
Repair: "The first formula's dual is on the equation …".

## Gaps in the group's tests (closed by my confirmations, no finding of their own)

Mutants, chosen by an environment variable in one build; M9 again by a direct edit. Asked: the 8 tests of
`PresolveTests+Doubleton.swift`, the doubleton fingerprints and `theDualSideOfADoubletonKeepsTheModelsShape`, not the
whole suites.

| mutant | group's tests | mine |
|---|---|---|
| cases swapped (the wrong end's flag) | red: 3 tests and a fingerprint; **the row's own test stays green** (both its ends are transferred) | red |
| the dual moved the wrong way (d_j of the wrong sign) | red: 4 tests, 2 fingerprints | red |
| one flag for both ends | red: 2 tests and a fingerprint | red |
| costs kept in a ray | red: 1 | – |
| threshold exactly 0 | **green** | `theRoundingOfAZeroMovesNoDual` |
| the entry of the problem as given for the recorded one | **green** | `anEntryAnEarlierSubstitutionChangedIsTheOneTheDualTakes` |
| no recomputation after the moved dual | **green** | the same |
| the basis expansion does not move the dual | **green** | `theBasisExpansionReadsTheMovedDual` |

`theFixedCaseWithACostThatLeansOnTheOwnEnd`, green before the code, does go red with the cases swapped and with one flag for both ends.

## Checked and found right

- **The eight cases by hand** (sign of q, end, min and max): duals, d_j, d_k and the point written out, equal to the last
  bit (`theEightCasesByHand`). d_j is −2 and −2 on x0's upper bound, 2.5 and 3.5 on its lower. Maximisation is the same in the
  minimisation form; the simplex flips the signs for the user (read).
- **10,000 exact pairs** (`tenThousandExactPairsComeBackOptimal`): no wrong sign at all, d_k − q·d_j = d'_k exactly, and the
  zero is on the column the supplier says. Among them 1,705 with a box of one value and 4,374 with d'_k = 0 (2,159 of these on
  one end).
- **d'_k = 0**: inside the box and on an end the two formulas agree, so the branch does not matter there. ±1 ulp: 1,390 of
  the 10,000 move as built and 1,436 with threshold 0. The threshold itself matters little.
- **Open choice 3 of the brief (4 of the report), both halves**: an exact example in which an earlier step changed the entry of x1 in
  row 1 from 3 to 1. Built: duals (−4, 5), KKT exact. The row's formula, evaluated where the walk stands, gives 11/3 and leaves
  4/3 on x1.
- **Consistency**: the simplex computes the returned reduced costs as `original.reducedCosts(forDuals: expandDual(y))`
  (`Simplex.swift:1060`, read), so the two cannot differ. The tests recompute d from the original problem throughout.
- **Ties** recorded as the partner's own: first formula, d_j = 0, d_k on its own bound. Right.
- **An end a later row made** (nobody's of the two): the singleton row takes the reduced cost, d'_k is then 0, and the first formula
  stays. With that row slack the end is x0's again (`anEndALaterRowMadeIsThatRows`).
- **A bound of x_j that an earlier singleton row made**: the dual goes on to that row.
- **M1** moves bounds without a step and runs in modes that owe no duals; with M1 on, the chain comes back with d_0 = 0, so
  not optimal. Nothing is promised there.
- **Other rules around it**: 4,584 pairs under v0.1 and 3,369 under `.all` without M1 and the integer rows, worst 2.3e-13.
  40 more pairs under `.all` were left out because their reduced pair was not optimal by my construction.
- **Several doubletons at once**: 2,115 staircases, 7,478 steps, worst 2.1e-14; a chain of 40 with all ends transferred.

## Not checked

- Whether the test file compiles in kit MPR-04.4. The names it uses are there (by grep).
- F1 to F3 in a solve in mode `.full` (kit 4); interior point duals through the rule; a release build; rays beyond the author's test.
- The older reviews' extreme ratios beyond what F1 and F2 say: a small |q| multiplies the error of d'_k by 1/|q|, a large
  |q| puts |q|·|c_j| roundings on d_k.

## State of the tree

`Presolve.swift` and `PresolveRules+Doubleton.swift` are restored (`cmp` against `scratch/`: equal). The simplex probe is out of
the tree, in `probe/`. No job of mine is running.
