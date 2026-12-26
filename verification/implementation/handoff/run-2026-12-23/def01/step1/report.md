# Review of DEF-01.1 (`OptimalityViolation`, `CompiledLP.optimalityViolation`, the forwarding `Simplex.unscaledViolation`)

Model: claude-opus-5-6. Tests: `Tests/ZTronLPSimplexTests/ReviewDEF01Step1Tests.swift` (copy here), last run in `review.log`.
Command: `swift test --skip-build --filter 'ReviewDEF01Step1'`: 12 tests, 3 fail (one per finding), 9 pass.

**No critical finding, no defect in the moved code.** The move is token for token.

## Findings

### High
1. **`theMovedMeasureAgrees` stays green with most of the measure broken** (`CertifiedPostsolveTests.swift`, step 1's test).
   Test: `theAnswersOfTheStepsTestTellEveryPartOfTheMeasure`. RAN, red:
   "80 answers, not told from the measure: columnLowerBoundSkipped, columnUpperBoundSkipped, columnLimitAbsolute,
   rowLimitAbsolute, rowLimitOfTheActivity, signAtUpperSkipped, signOfFreeSkipped, rowSignsSkipped,
   columnDualLimitAbsolute, columnDualLimitOfTheCostAlone, rowDualLimitAbsolute" (11 of 14 flaws).
   Cause: the point is moved by +0.25 and the costs turned by -d - 0.125, so one large row excess and one large
   reduced cost at a lower bound decide each maximum; nothing lies near a limit.
   Confirmed on the source: see "Mutants". Graded high by the brief's sentence on tests; the code itself is right.
   Smallest repair (not built): compare on answers near their limits, as `theMoveChangedNoBitNearTheLimits` here
   does (6,000 random answers, 1,259 clean; tells all 14 flaws), or keep that test and the three `…ToTheBit` ones.

### Medium
None.

### Low
2. **A row whose activity overflows counts as kept** (`OptimalityCheck.swift`, the row's `note`; older than the step, moved with it).
   Test: `aRowWhoseActivityOverflowsIsViolated`. RAN, red: 1e200 * 1e200 <= 1 is measured as nil. The excess is
   +infinity and so is the limit (tolerance x sum of the terms), and `excess <= limit` holds. Needs values near 1e154
   and up: not seen in a solve. The comment "`nil` when every bound … holds" is false there.
   Repair: `if excess <= limit, excess < .infinity { return }`.
3. **The measure does not notice duals that do not belong to the reduced costs** (`y` is read for the size of a limit only;
   neither d_j = c_j - sum a_ij y_i nor d_(n+i) = y_i is asked; older than the step).
   Test: `dualsThatDoNotBelongToTheReducedCostsAreNoticed`. RAN, red: y = [5] beside the reduced costs of y = [0] is nil.
   Not reachable through the postsolve's callers (read): `Simplex.swift` 341 and 1121, `InteriorPoint+CertifiedPostsolve`
   and `Presolve+Audit` 62 compute d from the expanded y by `reducedCosts(forDuals:)`. The answers of an engine
   (`secondRun`, the second solve of step 4, `auditedExpand`'s first guard) carry the engine's own d and are trusted.
   Repair: one sentence in the documentation, or the comparison d against c - A'y within the same limit.

## The row, clause by clause
| Clause | |
|---|---|
| `struct OptimalityViolation` with `primal`, `dual`, `complementarity`, `basicCount` | met (the last two 0 until step 2, as said) |
| `CompiledLP.optimalityViolation(x:y:d:status:tolerances:)` | met, in the new file the row names, `package` |
| its primal and dual measures are those of `Simplex.unscaledViolation` | met: the bodies compared by a script, equal but for `lp.` and the local names |
| `Simplex.unscaledViolation` forwards to it | met; it reads `primal` and `dual` only, so step 2's parts change nothing for the scaled run |
| `theMovedMeasureAgrees`: on 20 solved LPs both functions return the same values | met as written; the author also compares a copy of the old measure (equal to the base body, checked by a script), without which the test could not fail. Weak: finding 1 |
| `ScalingOptimalityTests` passes unchanged | met: file identical to the base (`cmp`), RAN green |

## The mathematics (by hand, and RAN in `…ToTheBit`)
Minimization form, d = c - A'y, a row's reduced cost is its dual. At a lower bound d >= 0 is right, at an upper bound d <= 0,
free d = 0, basic and fixed no sign: the code's `wrongSign`, for columns and rows. Limits: |x_j| for a column's bound, the sum
of |a_ij x_j| for a row, |c_j| + sum |a_ij y_i| for a reduced cost, |y_i| for a row's; absolute below size 1. At the limit
clean, one bit beyond caught, at both ends, with exact numbers. An infinite bound gives an excess of -infinity: nothing.
A maximization must come in the minimization form; with the model's own sense it is reported (RAN).
- `.fixed` on a column that is not fixed, and `.atLower` without a lower bound, hide a wrong sign from `dual`; step 2's
  `complementarity` sees both (RAN), the scaled run's question does not, as before.
- For later steps: arrays that do not fit give `nil`, the same answer as "holds" (older rule, asserted by an older test).

## Mutants
In test code: 14 (`Flaw`), of which `theMovedMeasureAgrees`'s 80 answers see 3 (either side of a row skipped, the sign at a
lower bound skipped) and mine all 14.
On the source, `OptimalityCheck.swift`, four in all, two builds (all four; then the three of A, C, D without B):
| Mutant | `theMovedMeasureAgrees`, `ScalingOptimalityTests`, `UnscaledViolationTests` | other older tests run | mine |
|---|---|---|---|
| A: a column's lower bound not measured (`x - xu` alone) | **survives** | **survives** | killed, `aColumnIsMeasuredAtBothBoundsToTheBit` |
| B: a row's limit from its activity, not its terms | **survives** | killed by 6 tests of `RoundingFloorWarningTests` and `CrossoverRoundingFloorWarningTests` | killed, `aRowsLimitIsTheSumOfItsTermsToTheBit` |
| C: a row dual's limit absolute | **survives** | **survives** | killed, `aReducedCostsLimitIsTheSumOfItsTermsToTheBit` |
| D: a reduced cost's limit without the terms a_ij y_i | **survives** | **survives** | killed, the same test |

Other older tests run: step 2's `aBasisWithTooFewBasicEntriesIsCaught` and `aReducedCostOffItsBoundIsCaught`, `UnscaledResolveTests`,
`NearMissTests`, `KeptAnswerTests`, `SecondRunTests`, `ChosenAnswerTests`, `ChoiceBookkeepingTests`, `RoundingFloorWarningTests`, `BoundShiftTests`
(the last with A, C, D only). Four tests of `RoundingFloorWarningTests` are red on the clean tree too, the same four with A, C, D. Logs:
`scratch/mutant-old.log` (A to D), `scratch/mutant3-old.log` (A, C, D), `scratch/clean-old.log`. Not run against the mutants: the
later steps' solves on planted and netlib instances, `DualLoopTests`, the rest of the target.

## Sound
- 6,000 random answers near their limits: old copy, moved measure, forwarding function and a second writing from the
  documentation agree to the bit.
- Healthy answers of both methods are clean at 1e-5, 1e-7 and 1e-9 on 8 small models (degenerate, free, fixed, ranged, equation,
  empty row and column, maximization, large numbers). Problems without rows or without anything are measured.
- 1,200 solves of max x - y/2, a x + k y = b with b from 1e4 to 2e12 (y computed from its row): no repair.
- Cost, best of 5, three runs on a loaded machine: debug, 30,000 entries, 9 to 16 ms before the move and 26 to 84 ms now with
  step 2's tests in it; the body of step 1 alone, in the test module, 10 and 30 ms (noise of that size). An optimized stand-alone copy,
  3,000,000 entries: 14 ms before, 24 ms step 1, 59 ms after step 2. Once per presolved solve: no finding.

## Open choices
None of the author's seven is step 1's.

## Not checked
Whole test targets; release build of the package; the interior point's use of `unscaledViolation` (its call is unchanged); bounds
or costs that are NaN; netlib. Nothing was built for the repairs above.
