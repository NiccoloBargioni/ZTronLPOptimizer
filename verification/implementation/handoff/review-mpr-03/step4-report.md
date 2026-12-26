# Review of step MPR-03.4 (the bounds of the removed column become bounds of its partner)

Reviewer: claude-opus-5-6. Read and built only in `step4/tree`. Test file:
`tree/Tests/ZTronLPCoreTests/ReviewMPR03Step4Tests.swift` (15 tests, 0.4 s in debug: 7 red, 8 green;
output in `review.log`). Line numbers are those of
`Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift` (R+D) in the tree.

Verdict: the signs, the ends and the infinite bounds are right, and the row is met as worded. What is
wrong is **the unit of the tolerances**. The snap of an integer end and the judgement of a crossing are
taken in the units of x_k; what they cost falls on x_j, multiplied by |q|. In `singletonRows()` the same
numbers are harmless because the column stays; here row and column leave and nothing checks x_j again
(`doubletonValue`, step 6, does not clamp).

**Reach (read, not run).** Each finding is shown on `doubletonBounds` / `moveBounds` of the step-4 tree.
Kit MPR-03.7 calls both unchanged from `substitute(doubleton:)`. The rule runs only in mode
`.reduceMILP` (branch and bound with `presolve: .reduce`), not in the default. I did not run the whole
presolve of steps 5 to 7 on these models. Two things limit the reach there: P5 can take a continuous
x_j that has no other row before this rule sees it (so x_j needs an entry elsewhere), and M1 runs first.

## Findings

### F1, critical: the snap of an integer end lets x_j leave its bound by |q|·snap. R+D:269, 276
Test `theSnapOfAnIntegerEndKeepsTheRemovedColumnInItsBounds` (ran).
- Two integers, exact whole data: `x + 2000000·y = 1999999999`, x in [0, 1999999], y in [0, 2000]. Only
  point: y = 999, x = 1999999. The end 999.9999995 is within the snap (1e-6) of 1000, so y gets
  [999, 1000], and **y = 1000 expands to x = −1**. A whole unit needs |q| >= about 1e6 and |p| >= about 1e9.
- Mixed: `x + 1000000·z = 1000000`, x in [0.0005, 1000000], z binary. Only point z = 0. The end
  0.9999999995 is snapped to 1; **z = 1 gives x = 0, below its bound by 5e-4** (tolerance 1e-7).
- In general x_j misses by up to |q|·1e-9·max(1, |x_k|): above 1e-7 once |q|·max(1, |x_k|) > 100, when
  an end falls that close to a whole number.
- In fairness: without the rule a search also accepts y = 999.9999995 as whole (integrality 1e-6). There
  the row stays and is satisfied; here the point handed back is off a bound by 1 (or 5e-4).
- M1's own snap is at least as wide, so M1 does not remove these values first (computed, not run).

### F2, critical: the same snap is too tight where |q| is small; an integer point is lost. R+D:269, 276
Test `anIntegerPointWithinTheToleranceIsNotLost` (ran).
- `x + 0.01·y = 4567890.13`, x <= 4567890.1, y integer: y = 3 with x at its bound is the point the
  data mean, and the substitution puts x beyond the bound by 2.6e-10. The end is computed as
  3.000000026; the snap is 3e-9; y >= 4.
- On 4,000 random amounts in cents between 1,000 and 10,000,000 **1,048 lose the point**, and all 1,048
  are called infeasible when y's own upper bound is that value. x would have missed its bound by
  1.9e-9 at most. In 970 of them M1's snap (`boundTighteningSnap`, at least 1e-7) keeps the point.
- Strictly, the doubles as stored do exclude y = 3; it is a point within the tolerance, which the
  engines accept and which M1 is built to keep.

Smallest repair for F1 and F2 (not built): judge the nearest whole number w in the units of x_j. Take w
where x_j at w misses its bound by at most the feasibility tolerance (`|q|·|w − end| <= feasibility`,
plus the accounted rounding of the row over |a_j|); otherwise round inward with no snap.

### F3, critical: a small crossing becomes the midpoint, and x_j leaves its bound by |q|·gap/2. R+D:296
Test `aCrossingWithinTheToleranceKeepsTheRemovedColumnInItsBounds` (ran).
- `x + 1000000·y = 999999.95`, x in [0, 1], y in [1, 2]. The end 0.99999995 crosses 1 by 5e-8;
  `normalizeBounds` fixes y at 0.999999975 and **x expands to −0.025**.
- This is the defect the owner's decision of 2026-12-14 took out of `singletonRows()` ("the column takes
  the row's value"; its comment tells of `1e6·z` rows missed by 0.025). At the transferred end x is 0 and
  y misses its bound by 5e-8.
- After the midpoint neither flag is true of the value written.
- Reach: M1 judges the same row in x's units and would normally end this model as infeasible first; the
  case is open for a row that an earlier step of the same pass has changed (a chain, a singleton row).

### F4, critical: a model with an exact point is called infeasible. R+D:256, 296
Test `theRoundingOfTheRowDoesNotMakeAModelInfeasible` (ran).
- `0.1·f + x + 0.001·y = fl(0.1·1234567890) + 5`, f fixed at 1234567890, x in [0, 4], y in
  [0, 999.999995]. The point y = 999.999994, x = 3.99999999915 satisfies the row. Substituting f rounds
  the row's bound by 6.85e-9, which `rlRounding` records and this step does not read. Behind 0.001 that
  is 6.85e-6 of y: the lower end comes out as 1000 instead of 999.99999315 and crosses by 5e-6:
  "column x3 has lower bound 1000.0 above upper bound 999.999995".
- `singletonBounds(row:coefficient:)` widens by exactly that rounding, for this reason.

Smallest repair for F3 and F4 (not built), in `moveBounds`, for a continuous x_k whose ends cross by g:
g <= feasibility: x_k takes the transferred end; else `|q|·g` <= feasibility plus the accounted rounding
over |a_j|: x_k takes its own bound; else infeasible.

### F5, medium: a sentence on the cost of an outward end is false. R+D:219-220
Test `theCostOfAnOutwardEndIsNotFarInsideTheTolerance` (reads the source).
"at a bound of 1 some 4e-16·|q|, far inside the feasibility tolerance for any ratio the rule's 1e8 limit
lets through". At |q| = 1e8 that is 4.4e-8 against 1e-7. Measured with exact rationals in Python (same
formula, 3,000 rows each, |q| = 1e8), x_j misses by up to 1.3e-8 at |x_k| near 1, 1.5e-7 near 10,
1.3e-5 near 1,000. And the 1e8 limit compares coefficients of the other rows, not q. For coefficients
of ordinary size the cost is nothing (below). Repair: say the numbers.

### F6, medium: "about two units in its last place, as the bound of a singleton row does" is false. R+D:216-217
Test `theErrorOfAnEndIsNotTwoUnitsInTheLastPlace` (reads the source). True only while the row's bound is
the model's. After a substitution the end is off by `rlRounding/|a_k|`: 6.85e-6 at 1000 in F4. The bound
of a singleton row is widened there. Goes away with F4's repair and one sentence.

### F7, low: `moveBounds` "counts nothing and records nothing". R+D:289
Test `movingTheBoundsCountsNothing` (ran). `normalizeBounds` counts an `.integerRounding` firing when the
kept column's own bound is not whole (y integer in [0.5, 5]: `boundsTightened` goes 0 to 1). In a pass
those bounds are rounded beforehand, so this is a wording matter.

## Checked and found sound

- Four signs of (a_j, a_k) times finite, half-open and free x_j, 16 cases: right end from the right
  bound, no end from an infinite bound, no NaN, right flags (test).
- 10,000 random continuous rows, |a_k| from 1e-4 to 1e4: x_j at an end is on its bound to within the
  rounding of the end times |q| and of the row, always below 1e-9; no ends crossed (test). In Python
  against exact rationals, 20,000 rows: an end is at most 1.4 units off, worst miss of x_j 1.2e-13. So
  not widening is harmless for ordinary coefficients.
- 3.0000000000000004 is 3 (the step's own test).
- A crossing by 1e-12 on ordinary data is a fixed column, not an infeasible model (test).
- Ties: the partner's own bound is recorded, also when an integer end is rounded onto it (test). The
  flags come from the comparison of the values written, except after F3's midpoint.
- Order of effects: `doubletonBounds` changes nothing; in kit MPR-03.7 `moveBounds` runs only after
  every refusal, so no tightened bound stays behind without its step (read).
- An end that overflows: the row is refused, both ends (test for the upper one). Costs a reduction only.
- The row as worded is met; "opposite signs swap the ends" is read as D4 proves it, which is right. The
  step's diff touches only the rule file and its test file.

## Mutants

All four were put in together, in one build. The step's suite (`PresolveMILPTests`, 143 tests) passed;
my confirmation tests failed, one per mutant. The file is restored byte for byte (`cmp` with
`scratch/`, and with kit MPR-03.4), rebuilt and rerun.

| Mutant | Step's tests | Killed by |
|---|---|---|
| snap of the lower end 0.2 instead of `integerSnap` | pass (ran) | `anEndAThousandthOffIsRoundedInward` |
| plain numerator instead of the fused one | pass (ran) | `theNumeratorOfAnEndIsFused` |
| finiteness test of the upper end removed | pass (ran) | `anUpperEndThatOverflowsIsRefused` |
| `moveBounds` writes only where the upper end moved | pass (ran) | `aLowerEndAloneIsWritten` |

## For other steps (no test)

- Step 6: the comment of `doubletonValue` ("the bounds x_k took over keep the value inside them, to
  within |q| times the rounding of the end that moved") is false with F1 and F3.
- MPR-04: with an integer x_k an end can be flagged as the removed column's although it was rounded
  inward, and x_j is then strictly inside its bounds. "x_j nonbasic at that bound" does not hold there.

## Not checked

- The full presolve and the search on the models of F1 to F4 (steps 5 to 7 are not in this tree).
- Ends of magnitude 1e20 and more: written as finite numbers here, while the readers take 1e20 as
  infinite. I did not follow what the engines do with one.
- Release build; the corpus; how often F1 to F4 occur in real models; what HiGHS does with these cases.
- The Lean file: I used its report, not the proofs.
