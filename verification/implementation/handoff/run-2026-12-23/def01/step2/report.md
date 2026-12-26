# Review of DEF-01.2 (the two basis tests `basicCount` and `complementarity`)

Reviewer: claude-opus-5-6. Test file: `Tests/ZTronLPSimplexTests/ReviewDEF01Step2Tests.swift` in TREE, copy here.
Last run: `swift test --skip-build --filter 'ReviewDEF01Step2FindingTests|ReviewDEF01Step2ConfirmationTests'`
-> `review.log`: 4 finding tests red (9 issues), 8 confirmation tests green, exit 1. Mutants: `mutants.log`.

## Findings
Critical: none.

### High 1. A slack column off its bound by the rounding of its row is reported and solved again (RAN)
`OptimalityCheck.swift`, `noteOffBound` for columns: allowance `primalFeasibility * max(1, |x_j|)`.
Test `aSurplusOffItsBoundByTheRoundingOfItsRowIsNoViolation`.
Rows `A x >= b` in standard form, `A x - s = b`, s >= 0, defaults, `Simplex(.dual)`. Presolve rule P5 removes s and
returns (b - Ax)/a (`Presolve.slackValue`, stage 3; its comment says "the supplying bound less that rounding over a").
Rows of 1e9, coefficient -1, seed 36: s = 2.384e-7 where the bound is 0 (allowance 1e-7), reduced cost 0.15 reported,
one second solve, one warning that the answer does not hold.
| coefficient | rows of | healthy answers reported and re-solved, of 40 |
| -1 | 1e9 | 1 | | -1 | 1e10 | 1 | | -0.1 | 1e8 | 2 | | -1e-3 | 1e6 | 3 |
Earlier probe (`probe1.log`, `probe2.log`; slack in [0,1], 30 models each): 3 at (1e-3, 1e6), 1 at (1e-4, 1e5), 7 at (1e-5, 1e4), 8 at
(1e-6, 1e3), with 0 at (1e-2, 1e6), (1e-3, 1e5), (1e-4, 1e4). The primal method gives the same 3 of 30 at (1e-3, 1e6).
Healthy: `theAnswersOfTheTwoHighFindingsAreHealthy` (green): the distance is at most 0.85 ulp of b over |a|, |d|·gap is
below 1e-15 of the optimum, the solve without presolve has the same objective and measures clean. The primal part is
silent because the value is inside its bounds; only step 2's test sees it. The author's families do not have it.
Smallest repair (not built): allow a column also the rounding of its rows, `k·ulp(1)·rowTerms_i/|a_ij|` with a small k (not the
tolerance times rowTerms: that would allow 100 here); or let `slackValue` take the supplying bound when r is within
rounding of the widened bound (older code, outside this step).

### High 2. The dual a loose singleton row gets from a reduced cost within tolerance is reported (RAN)
Same function, for rows: limit `dualFeasibility * max(1, |y_i|)`.
Test `theDualALooseRowGetsFromAReducedCostWithinToleranceIsNoViolation`.
min (2-1e-11)x0 + 3x1 + 3x2, x0+x1+2x2 >= 3, x0+2x1+x2 >= 3, a·x0 <= 500a. x0 is nonbasic at 0 with d = -1e-11.
`singletonClaim` gives the loose row y = d/a: a = 1e-4 -> -1.00000008e-7 (just over), a = 1e-6 -> -1e-5. The row's
logical is basic, so the dual part is 0 and only complementarity reports. Reduced answer clean, so step 4 re-solves.
No warm start is needed; both methods do it (`probe2.log`). Without presolve: same point, same basis, measure clean.
270 random models with a singleton row per column and 200 with nearly dependent columns: 0 alarms, so it needs a
near-tie in the reduced cost and a small coefficient; rarer than High 1.
The cause is shared: the postsolve does hand out a dual that rests on nothing. Smallest repair (not built): `singletonClaim`
claims only a reduced cost above the dual allowance of its column (below it the column may keep it), or the row's limit
is the column's allowance over |a_ij| for a removed singleton row.

### Medium: none. Both "Done when" clauses are met; no false sentence found in the step's comments; cost below.

### Low 3. An optimal answer with statuses missing passes (RAN)
Test `anOptimalAnswerWithoutAWholeBasisIsCaught`. 0 or n+m-1 statuses: `optimalityViolation` returns nil ("not
measured"), which step 3 reads as "holds". Documented, and the guard is step 1's; but it is "too few basic entries".
Not reachable today by reading: `expandBasis` always makes n+m. Repair: `postsolveViolation` treats a misfit as a violation.

### Low 4. A nonbasic column away from the bound its status names, with reduced cost 0, passes (RAN)
Test `aNonbasicColumnAwayFromTheBoundOfItsStatusIsCaught`. Count right, d = 0, the basis is not the point's. Beyond the row's
words and §13.1's; it makes a wrong warm start, not a wrong answer. Repair: a third test, status against value.

## The row
| clause | |
| `basicCount` = number of `.basic` minus m | met |
| `complementarity` = largest |d| beyond the dual tolerance on a column or row not at the bound its sign names | met as written; "at" is the primal allowance, too narrow for a value or a dual that is a quotient (High 1, 2) |
| `aBasisWithTooFewBasicEntriesIsCaught`, count -1 | met |
| `aReducedCostOffItsBoundIsCaught`, 0.5 inside, d = 1 -> 1 | met |

## Mathematics (by hand and by test)
d > 0 names the lower bound, d < 0 the upper; rows the same with d = y and the activity; an infinite bound cannot be
rested on, so a free column with d != 0 is reported; a fixed column or an equation is at both; basic ones are asked too.
A maximization is measured in minimization form (`postsolveViolation` flips y and d; c is stored flipped). Limits are the
primal and the dual measure's own. `Simplex.unscaledViolation` still reads only primal and dual (read; author's test).

## Sound (confirmation tests, RAN, green)
- `theSignNamesTheBoundOnEveryClass`: 5 classes, columns and rows, both signs, 5 statuses.
- `theAllowancesAreTheOnesOfThePrimalAndTheDualMeasure`: both sides of each edge; sizes 1 and 1e6; loose and tight tolerances.
- `aColumnMovedOffItsBoundIsCaughtOnTheFamily`: 60 planted (12 maximizations) clean; 1,138 moved columns all caught,
  equal to a second writing of the measure; count -1 and +1.
- `aStatusWithoutASignRuleDoesNotHideAReducedCost`: `.fixed` and `.basic` hide a wrong d from the dual part, not from this one.
- `smallShapesAreClean`: 9 shapes, both methods. `theFamilyIsCleanAtOtherTolerances`: 1e-4, 1e-9, 1e-10, 1e-12.
- `theCostOfTheMeasure` (debug, other tests running beside it): scagr7 0.3 ms of 350 ms, beaconfd 1.8 of 158, israel 47 of 1,058.
- Probe: afiro, adlittle, sc50a, blend, share2b, israel at 1e-9 and 1e-10: clean.
The author's claim "0 second solves without a planted fault" was not repeated on the whole target; it is about those tests' models
and does not carry over to the models of High 1 and 2.

## Mutants (source, one build; `mutate.sh`)
| mutant | author's two tests | mine |
| M1 column allowance without max(1,|x|) | survives | killed (line 208) |
| M2 column dual limit without the terms | survives | killed (line 210) |
| M3 no test of the rows | killed (lines 175, 181) | killed |
| M4 count left out of the final guard | killed (137, 140, 153) | killed |
`everyPresolvedSolveIsMeasuredOnce` and `aCleanRunRepairsNothing` stay green under all four.
Sources restored, tree rebuilt (exit 0), file equal to `review/ref`.

## Open choices
None of the seven is this step's. The two readings of its own, I would keep both: the test is read off values, not statuses
(it is what catches `.fixed`); allowances borrowed from the older measures, but widened as in High 1.

## Not checked
Release build; the whole Simplex target; other netlib instances at tight tolerances; false alarms from merged columns (P8),
duplicate rows with a small ratio (P7) and doubleton equations, which return quotients too (by reading they could behave like High 1
and 2; not run); models with their own scale factors; sums that overflow.
