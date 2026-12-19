# Review of CUT-05.14: `Cut.clean(against:minEfficacy:at:lower:upper:)`, the small coefficients of §6.7

Reviewer: Opus 5.5 · high, a fresh agent, read-only, on frozen copies of `refs/steps/CUT-05.14`
against its start snapshot (202,352 tokens, 34 tool calls, 12.5 minutes). The agent cannot
write files outside its scratch folder: this is its final message as delivered, saved by the
session, with the session's part at the end. Its scratch programs are in `models/`: `core.swift`
(a copy of `clean` and `loweredBound` with a mutant switch), `main.swift` and `fuzz.py` (the
validity check against exact fractions), `tests/main.swift` (the step's tests as it
transcribed them), `lb.py` (the sweep of `loweredBound`), `hand.py` (the hand values).

**Verdict.** No invalid cleaned cut was found. 340,000 adversarial cases were checked against
exact fractions and none failed; the drop, the raise and every rounding of `lower` go the safe
way. The rule is built as the row words it, and the dynamism guard is dead code. The real
problems are test gaps: four mutants that change behaviour survive the step's tests, and one
of them produces invalid cuts. Besides: a few sentences of the docs that say less than the
doubles do, and a `loweredBound` that gives away one double about a third of the time.

## Findings

**1. medium · test gap: a raise rounded in one step can give an invalid cut and no test sees it.**
The mutant (M19): `lower = loweredBound(lower, dropping: fl(a − raised), at: raiseAt)`, one call
where the code makes two. It survives every transcribed test:
`aRaisedCoefficientNeverRoundsTheRightHandSideUp` only uses a = floor/2, where floor − a is
exact, and elsewhere the tolerances are 4 ulps or 1e-12. In the fuzz it gave 2 invalid cuts of
20,000. Smallest test: x0 + 5e-10·x1 ≥ −0.0019995, `.knapsackCover`, x1 in [1000, +∞), at
(0, 1000): coefficients `[1, floor]` and `lower < 0`. The exact bound is
−6.580469927043101e-20; the code gives −5.658180087658727e-19, the mutant +1.0842021724855043e-19.

**2. medium · test gap: signed costs made absolute survive (M9).** x0 + 1e-9·x1 ≥ 1, x1 in
[0, 10], at (0, −1): `[1, floor]` and `lower == 1` (the signed raise cost is −2e-6, so the
raise wins; the mutant drops).

**3. medium · test gap: the raise cost taken as floor × distance survives (M27).** x0 +
1e-6·x1 ≥ 1, x1 in [0, 10], at (0, 4); 1e-6 is exactly floor/2. The drop costs 6e-6 and the
raise 4e-6: `[1, floor]` and `lower == 1`. The mutant drops (lower 0.9999899999999999).

**4. low · test gap: "a cost that is not a number drops the term" is not tested (M31).** x0 +
1e-9·x1 ≥ 1, x1 in [0, 10], at (0, NaN): `columns == [0]` and
`lower == loweredBound(1, dropping: 1e-9, at: 10)`. The mutant returns `nil`.

**5. low · the row's wording, and one double lost: "lower falls by exactly fl(1e-9 × 10)".**
fl(1e-9 × 10) is 1e-8, but 1 − fl(1e-8) is not a double, so the claim as worded cannot be met.
The exact bound is 1 − fl(1e-9)·10; the best double not above it is 0.99999999 =
fl(1 − 1e-8), 0.45 ulp below. The build gives 0.9999999899999998, 1.45 ulps below: one double
lost needlessly. The test only brackets the value. Sweep of `loweredBound`, 236,954 cases
against fractions: 0 above exact, 63.4% the best double, 36.6% exactly one below, never further.

**6. low · the code: a raise done as two calls loses precision in proportion to |a·bound|,
not |(floor − a)·bound|.** With a = floor.nextDown, largest 1, lower 1, raised about l, the
exact fall is tiny but `lower` loses 2.1e-12 at l = −1e10, 2.0e-7 at −1e15, 4.0e-5 at −1e17,
0.042 at −1e20. The row's own [−5, +∞) case comes out 3.2e-16 below the exact value (3.2e-11
of the fall). An intermediate overflow returns `nil` although the exact result is finite
(coefficients [1e15, 1.9e9], lower 1e308, x1 in [−1e300, ∞)): unreachable in practice.
Strength only, never validity.

**7. low · wording.** The part 2 doc of `clean` says "the ratio is at most 1 / floorRatio":
measured, it reaches 500000.0000252 for normal magnitudes and 7.5e5 for subnormal ones. The
`floorRatio` docs (`Cut.swift`, `Constants.swift`) say "a little more than 5e5": 7.5e5 at
subnormal magnitudes. "no cut is known to reach it" understates: no cut can (C).

**8. low · the row: "distance" reads as absolute; the code and the theorems (A4c) use signed
distances.** Signed is what §6.7 means by "takes less from the cut's violation": the row's
wording should change, not the code.

**9. low · tests that pin known findings.** `lowEfficacyRejects` asserts `nil` on exactly the
input of the third known finding (its `.knapsackCover` twin): a repair of it must rewrite that
green test. `aSmallCoefficientIsDroppedOrRaised` pins the first at x1 = 1e6: the row mandates it.

**10. low · a cut the old rule returned can now be refused on its support.** A raised term
counts as a term: one large coefficient plus 100 of 1e-15 on columns in [0, 1], at 0: all 100
are raised, 101 terms, refused. The old rule dropped them and returned a cut of 1 term. The
row's own rule, and the doc says so.

**11. low · near-equal costs.** When both costs underflow to 0 or overflow to ∞ the term is
dropped even where the exact raise is cheaper: about 0.13% of the fuzz cases, all at extreme
magnitudes; 0 cases where the computed costs were finite and non-zero and the choice differed
from the exact one.

**12. equivalent mutants (low).** Removing the `nil` for a free column (M14): a raise at an
infinite or NaN bound always turns `lower` into −∞ or NaN, which is rejected (reasoned; the
fuzz confirmed it on 20,000 cases). Removing the dynamism guard (M16): dead code.

## Answers A to I (shortened by the session; the numbers are the reviewer's)

- **A. Validity.** A Swift copy of `clean` and `loweredBound`, arithmetic verbatim, checked by
  Python `Fraction` against the tightest valid right-hand side over {box, a·x ≥ L}. 340,000
  cases, n from 1 to 4: coefficients 5e-324 to 1e300, stored zeros, at the floor and just
  below; bounds 0, −0, equal, inverted, NaN, infinite, up to 1.8e308; points NaN, ±∞, outside
  the bounds; `lower` up to ±1e308; both families. 308,508 cuts returned, 0 invalid, 0
  coefficients below the floor, 0 changes of the largest. The checker flags hundreds of
  invalid cuts for each mutant with a wrong bound, a wrong sign or a rounding to nearest. Not
  fuzzed: the bounds given through `lower:`/`upper:` (its test transcribed and passing).
- **B. Choice.** As the row says. Signed costs: for a point outside its bounds the way that
  adds violation is taken: valid, harmless. A NaN cost drops the term when the drop's bound
  is finite (untested: finding 4).
- **C. Floor and largest.** The largest is unchanged and no coefficient is left below the
  floor. The dynamism guard cannot be reached: worst ratio 500000.0000252 over 1e6 random
  normal magnitudes, 7.5e5 over every subnormal largest k·2⁻¹⁰⁷⁴, k < 3e6; when the floor
  rounds to 0 nothing is cleaned and the ratio is at most 2.5e5.
- **D. The row.** Every "done when" claim is asserted except "exactly fl(1e-9 × 10)", which
  is bracketed (finding 5). "to 1e-12 relative" is asserted relative to `lower`; relative to
  the fall it cannot be met (3.2e-11).
- **E. Mutants.** 25 run against the transcribed tests (M1–M21, M26–M28, M31, M34). Killed:
  tie swapped; `<=` at the floor; wrong bound for drop or raise, each sign; drop to nearest;
  raise to nearest (only the 400-case loop kills these); given bounds ignored; floor halved
  or doubled; raise sign wrong; raised term forgotten; `lower` unmoved on a raise; costs from
  the swapped bounds; drop cost as floor; zero-skip removed. Survive: M9, M19, M27, M31, and
  the equivalent M14, M16.
- **F. Rewritten tests.** No claim lost beyond what the new rule forces, with one exception:
  `dynamismRejects` no longer exercises the dynamism test (its two cuts are refused for their
  free column; "exactly 1e6 kept, the next double refused" cannot be tested any more). The
  name misleads.
- **G. Docs and Lean.** All 11 names cited exist in `CutAccounting.lean` and say what the doc
  says. "No coefficient below the floor" comes from the code, and the doc words it that way.
  False sentences: finding 7; also the odd phrase "The number of `termFloor`".
- **H. The three known findings** (the author's, with the build). Models and arithmetic right
  for all three. Grade by the rubric's letter: **medium, medium, low**: the first two are what
  the row prescribes and cost strength, not validity; high only if "a cut the solver would
  use is lost" is read without "against the row". By impact the most consequential issues of
  the step. Repair: none inside §6.7 that a named theorem backs. The only lever inside the
  rule is the bounds the cleaning works against; `CutAccounting.lean` has no theorem for an
  implied column bound. Keeping the coefficient is outside §6.7: it gives up the span.
- **I. Else.** Findings 6, 10, 11. A hazard of use: a caller that cleans against node bounds
  and keeps the cut for the whole tree would get invalid cuts; the callers were not checked.

**Not checked by the reviewer:** the netlib and generated counts; the callers of `clean`; the
real Swift test run (everything is a transcription; `supportRejects`,
`aGomoryCutThatTheRelaxationSatisfiesIsRejected` and the tableau and Gomory tests not
transcribed); the Lean file was not recompiled; no cut of more than 4 terms in the fuzz.

## What the session did (2026-12-12)

No source line changed. No finding of the review is critical or high.

| Finding | Grade | Outcome |
|---|---|---|
| 1 | medium, test gap | closed: `aRaiseWhoseGrowthIsNotADoubleStaysAtOrBelowTheExactRightHandSide`; the mutant passes the step's 122 tests and fails it alone |
| 2 | medium, test gap | closed: `whatAWayTakesIsSignedForAPointOutsideItsBounds`; its mutant fails it alone |
| 3 | medium, test gap | closed: `aRaiseCostsWhatTheCoefficientGrowsBy`; its mutant fails it alone |
| 4 | low, test gap | closed: `aCostThatIsNotANumberDropsTheTerm`; its mutant fails it alone |
| 5 | low, the row and the code | the row is amended to what is built (done before the review, on the author's report); the lost double is open: `theRightHandSideAfterADropIsTheLargestDoubleNotAboveTheExactOne` fails |
| 6 | low, the code | open: `aRaiseLosesNoMoreThanTheRoundingOfWhatTheCoefficientGrewBy` fails (about 2e-12 below the best double at a bound of −1e10) |
| 7 | low, wording | open: `theDocOfTheSpreadAfterTheCleaning` fails four times (it reads the two sources; its first lines show a ratio of 749,999 left by the cleaning) |
| 8 | low, the row's wording | settled: the row says that the distances are signed; finding 2's test holds it |
| 9 | low | nothing to do: the two tests pin what the row prescribes; a repair of the known findings rewrites them |
| 10 | low, the row's rule | open: `coefficientsRaisedForNothingDoNotCostTheCutItsSupport` fails |
| 11 | low, the code | open: `theCheaperWayIsTakenWhereBothCostsRoundToZero` fails |
| 12 | low, equivalent mutants | nothing to do |

The exact values of the tests (the bound of finding 1, the best doubles of findings 5 and 6,
the costs of findings 2, 3 and 11) were checked by the session in exact fractions. The gap
tests are in `Tests/ZTronLPBranchAndBoundTests/CutTests+ReviewGaps.swift` (green, in the filter
`CutTests`: 126 of 126 in the checkout), the open ones in `CutReviewFindingTests.swift` (31
tests failing on purpose there, 41 issues). The mutant runs:
`../redgreen-cut05/cut05.14-review-mutants.tsv` and `.json` (four mutants, 126 tests each);
the checkout run: `../redgreen-cut05/cut05.14-review-tests-checkout.log`.

**The three findings of the build** (the author's; H above): the reviewer grades them medium,
medium, low by the rubric's letter; the session keeps the first two at high by what they do
(the same loss, on the same problems, that was high and repaired at CUT-05.13), and has run no
fix cycle on them: every repair changes the rule of §6.7 (it leaves a coefficient below the
floor, or cleans against bounds no theorem gives yet), which is the owner's choice. They stay
open with their failing tests, and the choice is put to the owner as a switch that is not
built.

**Answer F**, `dynamismRejects`: the name is the row's. Whether the dynamism test can be
reached again depends on the same choice (a coefficient left below the floor reaches it), so
the name is left until that is decided.

**Answer I**: a note is added to row CUT-06.4, the first caller.

The older open finding of the group review of CUT-03 (CUT-03.6: a coefficient between the
drop ratio and 1 / `maxDynamism` of the largest rejected the cut) is closed by this step: no
coefficient is left below the floor and the ratio after the cleaning is below `maxDynamism`
(C). Its review is recorded again as 7 of 7.
