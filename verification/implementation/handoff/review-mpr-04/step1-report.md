# Review of step MPR-04.1 (the dual of the equation when the removed column comes back basic)

Reviewer: claude-opus-5-6 (Opus 5.6). Read and built only in `step1/tree`, debug. Test file:
`tree/Tests/ZTronLPCoreTests/ReviewMPR04Step1Tests.swift`, 16 tests in 2 suites: 4 red (one per finding), 12 green,
4 to 9 s; output in `review.log`. P is `Sources/ZTronLPCore/Model/Presolve.swift`, D is
`PresolveRules+Doubleton.swift` beside it; line numbers are those of the tree. RAN and READ say how each thing is known.

**Verdict.** The formula is right, also after earlier substitutions, and no waiting dual goes stale in any
interleaving I could build. No critical and no high finding. Open: the time on a chain, the size of the error on a
chain whose working costs grow (known cause), one sentence, a cost of rounding size that is not this step's, and a
hole in the group's tests (closed by my green tests).

## Findings

### F1, medium. The time of the reverse walk is quadratic on a chain (D:642, `wrote`)
Test `theTimeOfTheDualExpansionGrowsWithTheChain`. RAN.

`x_{t−1} + 2x_t + x_{t+1} = 4`, and beside each equation a row `x_t + x_{t+1} + z_t ≥ 3` that the substitution leaves
with z_t alone. Every such row takes a dual in the walk, and each write computes again the dual of every equation before it.
The presolve takes the whole chain in one pass; nothing bounds its length.

| equations | presolve, debug | `expandDual`, debug | the same without the side rows |
|---|---|---|---|
| 50 | 0.004 s | 0.002 s | 0.0002 s |
| 200 | 0.017 s | 0.021 s | 0.0003 s |
| 800 | 0.075 s | 0.68 s | 0.0012 s |
| 3,200 | 0.44 s | 12.9 s | 0.0067 s |

- Optimized (`probe/time.swift`, the struct copied out of D with stand-ins for its two input types, `swiftc -O`, the
  same pattern of writes): 1,000 equations 0.017 s, 4,000 0.39 s, 16,000 5.0 s, 64,000 130 s.
- A chain without side rows is linear. A solve that expands both the duals and the basis pays twice (READ).
- It is not the known one (many equations with one kept column, where the sum over the kept column costs the time).
  **It is the same line as F3 of the review of step 2**, reached here by step 1 alone: singleton rows write, and no end is
  transferred. One repair closes both.
- The comment at P:1509 to 1511 counts only "the doubleton steps that read it"; it is also every step that reads those.
- Smallest repair: `wrote` marks the waiting readers stale, and a dual is computed when a reduced cost that reads it is
  asked for, or at the step's own turn. Not built.

### F2, medium. On a chain whose working cost grows, the duals are off by the rounding of that size (D:619)
Test `aChainOfRatiosLeavesTheRemovedColumnsReducedCostsAtZero`. RAN. The cause is known (reviews of MPR-03.6 and
MPR-04.4: nothing limits the growth along a chain); this is what it means for this step.

`x_t − 12.3·x_{t+1} = −11.3`, and a row that pays the cost 2.9 of x_0: the right dual of every equation is 0.

| equations | working cost at the end | largest reduced cost of a removed (basic) column | reduced cost of the last column (right: −1) |
|---|---|---|---|
| 4 | 6.6e4 | 0 | −1 |
| 7 | 1.2e8 | 4.3e-10 | −1.00000002 |
| 10 | 2.3e11 | 8.8e-7 | −1.00005 |

- 1e-7 is passed at a growth of about 1e10. With ratios of 3.1 and 18 equations (growth 1e9) it was 1.8e-10. The
  known damage to the point on such chains is far larger and comes first.
- The duals of the expanded basis, solved for from the model as given, leave 0 on the shorter chains. So the basis is fine
  there, and an engine started from it repairs the duals.
- Smallest repair: the limit on p and q that the earlier reviews ask for. For the duals alone: one correction after the
  walk with the same formulas on the residuals. Neither built.

### F3, medium by the brief's scale (a false sentence), small in weight (D:567 to 568)
Test `theEquationAsGivenHoldsItsTwoColumnsAlone`. RAN.
"With the first formula's dual ... the reduced cost of the kept column **in the problem as given** is that reduced cost
(Y2), and no other column has an entry in the equation." In a cascade the column of an earlier step has one (2 of the 3
equations of a chain of three), and so may a column fixed before. The code is right: the same comment's later clause
"also where the removed column of one step has an entry in the equation of a later one" is the case it handles.
Repair: "no other column still in the problem".

### F4, medium, NOT this step's: the rule leaves a cost of rounding size, and a free column "improves forever" (D:452)
Test `theRuleMakesNoColumnThatImprovesForeverOfAModelWithAnOptimum`. RAN.
Six rows, four free columns, whole coefficients from −4 to 8. ((−2, 1, 3, 2), (2, 2, 1, 0, 0, 0)) is an exactly optimal
pair. Three substitutions with ratios −1, 2/3 and 1/2 leave the last column a cost that should be 0 and is not; the
accounted rounding of one update does not cover what the updates before it left. v0.1 without the rule records nothing.
- 1 of 4,000 of my whole-number models; 13 of 4,000 in decimals, whose costs are rounded already in the data.
- Same kind as specification §13.17 items 28 and 37, but there P6 leaves the cost and here the doubleton rule does. The review of
  step 4 found no such record from the rule on the planted instances. By that review the package's callers check the ray
  first, so the price is a second solve, not a wrong answer. I did not run a solve.
- Smallest repair: carry the rounding of a cost along, as the row bounds already do. Not built.

### F5, medium: a hole in the group's tests (the code is right)
**Nine of 18 mutants leave all 423 tests of `PresolveTests` and `PresolveMILPTests` green** (RAN). They are the ones on the
bookkeeping, which is most of what this step built; see the table. All nine are killed by my green tests, so there is no
red test for this.

## Mutants (one build, switched by an environment variable; sources restored)

| mutant | the group's tests | mine |
|---|---|---|
| the cost as given for the working cost | red (`aDoubletonAfterADoubleton…`) | red |
| divide by a_k instead of a_j | red (`theDoubletonDual…`) | red |
| the sign of one term | red | red |
| `wrote` does nothing | red (`aRowRemovedAfter…`) | red |
| no write after a singleton row in `expandDual` | red (`aRowRemovedAfter…`) | red |
| the column as given for the recorded one | red, by two fingerprints (*) | red |
| no write after a merged row in `expandDual` | red, by two fingerprints only | red |
| no write after a forcing row in `expandDual` | red, by one fingerprint only | red |
| `start` in ascending order | red, by one fingerprint only | red |
| **`wrote` does not go on to the readers of a changed equation** | **green** | red |
| **`leave` does nothing (an undone step is still computed again)** | **green** | red |
| **`start` before the duals of P6** | **green** | red |
| **a ray with the costs in it** | **green** | red |
| **basis walk: `start` left out** | **green** | red |
| **basis walk: `wrote` left out, all; after a merged row; after a forcing row; after a singleton row (4 mutants)** | **green** | red |

(*) Run on the group's four tests of this step and the three fingerprints only. The nine green ones, and the three marked "only", were run on
all 423.

The basis walk's four are killed only by `theBasisWalkReadsTheWaitingDualsAsTheyAreThen` (three hand models); my random family
does not see them. "The column k in place of j" was tried as its entry a_k in the quotient, not as its whole column.

## What I found sound (green tests)

- **Cascades by hand**, each with point, duals, `d`, objective, dual objective (`b·y` plus bound terms) and the vertex of the
  expanded basis: (i) A's kept column is B's removed one, duals (−4, 3, 2, 0, 0, 0), objective 15; (ii) one kept column
  for two equations, (1, 2, 1, 0), 20; (iii) a chain of 5 with a row undone at each step, (2, −2, 1, −1, 0 | 1, 1, 1, 1, 1), 10,
  with the side rows in both orders.
- **Which cost and column**: the working ones when the step was taken, as the proofs ask (D:619, P:1521).
- **The identities, exactly**: 547 random models under the rule alone whose divisors are powers of two, 168 with an equation
  that reads another's dual, any reduced duals: every removed column has d = 0 and every kept one its reduced cost of the reduced
  problem, bit for bit; the same for a ray.
- **No waiting dual goes stale.** 4,318 random models with an optimum, both v0.1 + rule and the default rules + rule (without
  M1 and M3, which move bounds without a step), and the rules called in a drawn order. An optimal basis of the reduced
  problem, found by listing, gave an optimal pair and an optimal basis of the model every time; worst miss 3.6e-13.
- **Every writer of a dual in the walk**, READ and met in that family after a doubleton step:

| step undone while an equation waits | writes a dual | what keeps the waiting dual right |
|---|---|---|
| singleton row, forcing row, merged row | yes | `wrote` after each write |
| free column singleton (P6) | before the walk | `start` comes after it |
| redundant row | the 0 it had | nothing to do |
| slack, dominated, merged, fixed, empty column; empty row; relaxed side | no | nothing to do |

  A forcing row is right because its record has the working entry, and its own dual is still 0 when the equation is read. A dual written
  after the step is undone never changes the equation: a merged row moves the dual between two parallel rows, and a singleton row of
  x_j finds d_j = 0.
- **Signs**: the equation times 1, −1, −2, 1/2, −1/4 has the dual over that factor and nothing else moves, minimize or
  maximize. Fill and cancelled entries are in the families. No rule of the presolve scales a row; P7 records a ratio.
- **The sum** is a plain one. On 2,000 models with duals up to 1e12, |d_j| was at most 0.75·ulp(1)·Σ|a·y|: the rounding of
  its terms, as in `singletonClaim`. I see no reason for a compensated sum.
- **`duals: nil`**: no step is indexed, nothing is computed; m basic columns, the equations' logicals `.fixed`, nonsingular on
  chains of 1, 5 and 40.

One thing the drawn order showed that is documented already: where the reduced problem keeps a row without bounds, its
nonbasic logical is not at 0 in the model, and the expanded basis is not optimal (13 of 2,332 models; the duals are right). I looked at two of the 13; with
such models left out none remains. It is `Y5_free_row_refuted`; rule P2 removes such rows in a real pass. The tests leave these models out.

## State of the tree, and what I did not check

- `Presolve.swift` and `PresolveRules+Doubleton.swift` are back and equal to `scratch/` (`cmp`). The four files of kit MPR-04.1
  were compared too, after the mutants. No job left running.
- The names my tests use are in kit MPR-04.4 by its diff, and `PendingDoubletons` is unchanged there; not compiled there.
- Models with a transferred end are left out: step 1 gives them the first formula on purpose (step 2).
- Integer columns, duals that are not finite, `Simplex` or the search on any of these models, a release build of the package,
  how often long chains occur in real models.
