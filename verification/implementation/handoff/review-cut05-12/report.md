# Review of CUT-05.12 (`GomoryCuts.divisors(of:)`, `gammaUpward(continuous:f0:)`, `gammaUpward(integer:f0:)`, `GomoryRow`, `gomoryRow(_:lp:basis:x:bounds:integer:)`)

Opus 5.5 · high, as the row names; read-only, on frozen copies of `refs/steps/CUT-05.12` against
the step's start snapshot, with the four Lean files; 244,075 tokens, 38 tool calls, 15.1 minutes.
Saved by the orchestrating session on 2026-12-12 from the reviewer's final message (a sub-agent
cannot write its report file). The reviewer's compiled copy of the arithmetic (`gomory.swift`:
`sumRemainder`, `sumUpward`, `quotientUpward`, `divisors`, both `gammaUpward` and the per-term
loop of `gomoryRow`, verbatim, with mutant switches 1 to 19) and its generators and checkers in
exact fractions (`fuzz.py`, `maxexcess.py`, `ops.py`, `trivial.py`, `unitcases.py`, `killers.py`,
`handvalues.py`) are in `models/`. What the session did with each finding is at the end.

**Verdict.** No defect that can make a cut invalid. About 1.46 million term coefficients were
checked against exact fractions, with adversarial families and the test's own: none was below
the exact γ(â, f₀) + e/min(f₀, 1 − f₀). The worst case lies 3 doubles above the smallest double
that is enough; for normal results the relative excess is at most 6.0e-16. Checked apart:
200,000 calls of `quotientUpward`, 200,000 of `sumUpward`, 252,241 values of f₀ for `divisors`,
600,048 pairs (δ, M) with δ < M: none failed. Every mutant tried that changes behaviour is
killed by the step's tests; three of them by the seeded sweep alone. Four findings, all low.

## Findings

**1. low · wording.** The doc of `gomoryRow`, paragraph "One kind of term is left out", says "It
is the basic column of the row itself, where that column is integer, is measured from an
integral bound and has the coefficient 1 with no rounding." That is one instance, not the kind:
any integer t whose entry is an exact integer with low 0 and error 0 is left out, nonbasic ones
included (the step's own tests drop the nonbasic x₃ with 3 and −7; in a 0/±1 problem many
nonbasic integer columns have integer entries), and so is an exact 0 on any column. Suggested:
"for instance, the basic column of the row itself, where …". Smaller: "An integer column
measured from an integral bound whose coefficient is 1 exactly has no term" should add "with no
low part and no error".

**2. low · test gap.** Three mutants are killed only by the sweep of 60,000 pairs in
`everyOperationOfGammaIsRoundedTowardTheWeakerCut`, by no hand case: **M3** (`U / D` to nearest),
**M5** (U by `+`), **M7** (the raise `error / room` to nearest). Hand cases, each checked in
exact fractions (the mutant's value is below the exact one, the code's is not):
- M3: `gammaUpward(integer: 0.079, f0: 0.01)` is `0x1.dc50adc50adc6p-1`; the mutant gives `…c5p-1`.
- M5: `gammaUpward(integer: 0.027, f0: 0.01)` is `0x1.f73544c8a9a1fp-1`; the mutant gives `…a1ep-1`.
- M7: a row with the fraction 0.03 and a continuous entry (0, 0, `0x1.8p-59`): γ is
  `0x1.9000000000001p-54`; the mutant gives `0x1.9p-54` (fl(0.03) is below 0.03).

**3. low · test gap.** The sweep does not reach: the low branch with a rounded F (a in (−1, 0)
off the grid of 2⁻⁵³), F == 1 (a tiny negative a), fractions within a few doubles of f₀, an entry
within doubles of an integer, non-integers near 2⁵¹ to 2⁵². No mutant survives because of it (the
two hand cases ±(0.25 ± ulp) at f₀ = 0.75 kill "F by `+`" and "`<=` to `<`"); the reviewer's
fuzz covers these families and finds nothing below the exact value.

**4. low · equivalent mutants.** `room` taken as `min(f0, 1 − f0)` to nearest is equivalent for
every f₀ in (0, 1): from 0.5 on the subtraction is exact, and below 0.5 both roundings of
`1 − f₀` stay at 0.5 or above. Checked on 252,241 values of f₀. The author's claim holds. Also
equivalent: `a >= 0` → `a > 0` in the continuous formula; `formula == 0` → `<= 0`;
`term.error == 0` → `<= 0`.

## Answers A–J

- **A.** Holds: every operation lands on the side `CodeCoef` assumes. `Shifted.fraction` lies in
  about [0.009999999, 0.990000001], never subnormal, 0 or 1. D is the difference to nearest or
  its `nextDown` exactly when the two-sum remainder is below 0 (48,365 of the f₀ needed the
  step). F rounds only for a in (−1, 0); a tiny negative a gives F = 1; ±0 and exact integers
  give +0; |a| ≥ 2⁵² gives 0. U rounds only for a in (0, 0.5). `quotientUpward`: none below the
  exact quotient, none 0 from a dividend that is not 0. Excess of the whole coefficient: 3
  doubles at most. About 10 refusals as `.notFinite` where the exact coefficient still fits a
  double (|a| within a few doubles of the largest, f₀ outside the shift's range): valid, and no
  LP data reaches it.
- **B.** Holds on either branch, also for F == f₀, F rounded onto or past f₀, F == 1.
  `a.rounded(.up)` is the exact ceiling for every finite a.
- **C.** Holds: γ is 0 only where the exact γ is 0; the skip needs an error of 0, which is 0
  only when low and error both are; an entry whose low part went into the error keeps its term.
- **D.** Holds: `valueError < room` refuses exactly when δ ≥ M, and M is the exact minimum, so
  no healthy row is refused. For δ ≤ M.nextDown the quotient upward is at most 1 − 2⁻⁵³.
- **E.** Holds: the shift's refusals, then `.trivial`, then `.notFinite`, then `.noTerm`; a term
  is left out only on the exact-zero skip; no path traps.
- **F.** Every hand value reproduced (`handvalues.py`): 2/7 and 1/3 at f₀ = 0.3; f₀ = 0.499999,
  1.999996000008e-12, 0.500001000002, 2.000002000004; the 13 points with a least left side of
  1.000002; the plain cut at (2, −500000, 0, 0.5) is 0.999999; the G7 measurements. Every "Done
  when" claim is asserted as worded. Not reproduced: the red and green counts.
- **G.** Killed by hand cases: the continuous quotient by `/`; the low quotient by `/`; F by `+`;
  the final sum by `+`; D to nearest; `<=` → `<`; dropping `&& term.error == 0`; dropping the
  zero-term skip; dropping `abs(a)`; swapped divisors; U/f₀; a raise by f₀ or D; `isInteger`
  ignored or forced. By reading: `continue` in place of `.notFinite`; the trivial guard `<` →
  `<=`; the guard moved after the loop; `integer` or `bounds` not passed; the guards on f₀ and
  on a finite a dropped. By the sweep only: M3, M5, M7. Equivalent: finding 4.
- **H.** The comparison without a quotient is sound: a sign is returned only when the value is
  more than twice the measured error, else `nil`, which the test counts and fails on.
- **I.** Every Lean name cited exists in the file named and says what the doc says. Wording:
  finding 1. Nothing the row asks for is missing.
- **J.** Holds: `x` and the statuses reach only `shifted`; `gomoryRow` reads neither `distance`,
  `isBasic` nor `range` and keeps the shift's order, sides and bounds.

## Not checked by the reviewer

- The exact sequence of the sweep (`SeededGenerator` is not in the frozen copy; it emulated the
  families).
- The Swift tests were not run; the Lean files were not compiled.
- `shifted`'s own semantics beyond what this step uses; `addProduct` and `renormalized`.
- The consumers of the relaxation (CUT-05.13, CUT-06.4).

## What the session did (2026-12-12)

No source line changed: no finding is critical or high.

| Finding | Grade | Outcome |
|---|---|---|
| 1 | low, wording | open: `theDocOfTheCutOfARowSaysWhichTermsAreLeftOut` fails twice (it reads the source; its first line shows the nonbasic integer column left out) |
| 2 | low, test gap | closed: `theHighBranchAndTheRaiseAreRoundedUpwardOnHandCases`, the three hand cases with the values checked again by the session in exact fractions and, in the test, without a quotient; the three mutants run in a scratch copy, 104 tests each: each fails that test and the sweep (so the real generator does reach them, which the reviewer could not confirm) |
| 3 | low, test gap | closed: `theIntegerFormulaHoldsWhereTheSweepDoesNotReach`, one case of each family (−0.3 at 0.75; −2⁻⁶⁰ at 0.5; 0.3 one double down and up at 0.3; 3 one double up and down; 2⁵¹ + 0.5): the value worked out in exact fractions, at least the exact γ, and four doubles below it is not. M3 fails it too |
| 4 | low, confirmed | green test: `theSmallerDivisorIsTheMinimumToNearestAsWell` (2,800 values of f₀ around seven centers: M is the minimum to nearest, D is never above the difference to nearest and at most one double below) |

The gap tests are in `Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift` (green, in the
filter `CutTests`: 104 of 104 in the checkout), the open one in `CutReviewFindingTests.swift`
(20 tests failing on purpose there, 26 issues). The mutant runs:
`../redgreen-cut05/cut05.12-review-mutants.tsv` and `.json`; the checkout run:
`../redgreen-cut05/cut05.12-review-tests-checkout.log`.
