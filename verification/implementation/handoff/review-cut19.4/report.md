# Review of step CUT-19.4 (`MIRCuts.variableUpperBounds`)

The row's review: one Opus 5.5 · high agent, read-only, on frozen copies of `refs/steps/CUT-19.4`
(`brief.md` and `step.diff` beside this file). 2026-12-18; 98,168 tokens, 12 tool calls,
3.6 minutes. The agent returned its report as its final message; the session saved it here,
unchanged below (its `≤` are written `<=` as it sent them). The session's grading of each
finding, and what was done, follows it.

## The reviewer's report

Review of CUT-19.4 (MIRCuts.variableUpperBounds and the CUT-19.4 tests). I found no defect in the function itself: every bound it reads holds, and the upward rounding is sound. The findings are gaps in the tests, doc sentences that say more than the code or the proofs, and one margin that CUT-20 will have to carry.

FINDINGS (most severe first)

1. MEDIUM: two mutants that produce wrong bounds survive the tests. The sign checks are only partly tested.
   File: after/Sources/ZTronLPBranchAndBound/Cuts/MIRCuts.swift, the lines `let upperSide = ...` and `let lowerSide = ...` (about lines 147-148).
   There are four sign patterns on each of two sides, so eight cases. The tests cover the upper side (+,-), (+,+) and (-,+), and the lower side (-,+) and (+,-). Nothing tests upper (-,-), lower (+,+) or lower (-,-). I established this by reading every row of the four tests.
   a) Mutant `let upperSide = lp.ru[i] == 0 && y.value < 0` (the `x.value > 0` test dropped) survives. On the row -x - 5y <= 0 (x continuous, y binary) it returns (y, 5). The row holds at x = 10, y = 0, but x <= 5y does not. A cut built on that bound would be invalid.
   b) Mutant `let lowerSide = lp.rl[i] == 0 && y.value > 0` (the `x.value < 0` test dropped) survives. On 0 <= x + 5y it returns (y, 5), which is wrong for the same reason (x = 10, y = 0).
   c) Mutant `let lowerSide = lp.rl[i] == 0 && x.value < 0` (the `y.value > 0` test dropped) survives. On 0 <= -x - 5y it returns (y, 5). That bound happens to hold (x <= -5y <= 5y when y >= 0), but it breaks the row's "other signs give none".
   Fix: add the rows -x - 5y <= 0, 0 <= x + 5y and 0 <= -x - 5y to whatIsNoVariableUpperBound.

2. LOW-MEDIUM: CUT-20 needs a margin at the points the search admits, and nothing records it yet.
   The doc's claim "x <= u*y at every point of the problem" is true in exact arithmetic for every point of the LP relaxation, not only integer points. It needs y >= 0, which y's bounds give, plus V1, V2 and V3. The cover cuts, however, are proved at the points the search admits (IncumbentRule.admits, a row tolerance of about f + r*mag), not only at exact points.
   At such a point, take y = 0 and a_x*x = tol. Then t = u*y - x = -tol/|a_x|. Rounding u upward does not help when y = 0.
   Through the MIR term -s/(delta*(1-f)), with s containing a_j*t_j, an admitted point can violate the cut by up to |a_j|*tol / (|a_x|*delta*(1-f)) for each substituted column. This is unbounded as |a_x| gets small: with a_x = 1e-6 and tol = 1e-9, t >= -1e-3.
   Not a defect of 19.4. CUT-20's right-hand-side relaxation (§6.7, "as a Gomory cut's is") has to cover it, and the doc could say that validity is exact only.

3. LOW: the doc of variableUpperBounds cites V6 for every side that is not 0, but V6 proves only one case.
   V6_nonzero_side proves only the side +1 (x - 5y <= 1, x = 1, y = 0). With a negative side the bound does hold and is refused.
   Smallest input: x - 5y <= -1 (ru = -1), or 0.5 <= -x + 5y. These give x <= 5y - 1 <= 5y, a valid bound, and the function returns none.
   The row's sentence ("x - u*y <= 0") does exclude these rows, so the code is faithful to the row. But the doc's "A side that is not 0 ... no bound is read", with V6 cited as the reason, is false for negative sides. The refusal is a choice, not a consequence of V6.

4. LOW: the doc's reason for refusing the other sign patterns is true for only one of the three on each side.
   The doc says "the other signs (they give a bound that is not above 0)". That holds for upper (+,+) and lower (-,-), which give x <= -u*y. For upper (-,+), upper (-,-), lower (+,-) and lower (+,+), the row bounds x from below (a variable lower bound) or gives nothing about x from above. The test comments say this correctly; the doc does not.

5. LOW: the guards against infinite entries and overflow are untested, and both surviving mutants store a bound.
   a) Mutant: drop `guard x.value.isFinite, y.value.isFinite`. Take a_x = +inf, a_y = -5, ru = 0. quotientUpward(5, inf) gives q = 0, then q*y = 0 < 2^-968 counts as uncertain, then nextUp. The bound stored is (y, 5e-324). No test has an infinite entry. A CompiledLP from MPS rejects non-finite coefficients (MPSFormat.swift:350), but one built by hand does not.
   b) Mutant: drop `bound.isFinite`. Take a_y = -1e300, a_x = 1e-10. The stored bound is +inf. No test has an overflowing quotient.
   c) Claim 4's "a NaN entry" has no test either. The code is safe there: NaN fails both sign tests.

6. LOW: the filter `where lp.aT.values[k] != 0` and the precondition are untested.
   a) Mutant: drop the filter. It survives because denseMIP and fromTriplets never store a 0 (I checked denseMIP in BranchAndBoundTests.swift:19). Its effect is only to refuse a healthy row that carries a stored zero, since that row then counts three entries. No test here relies on a stored zero that is not there. This step's tests make no claim about stored zeros.
   b) Mutant: drop `precondition(lp.scaling == nil)`. It survives. The project does use exit tests (for example CutReviewFindingTests.swift), so a test is possible.

7. LOW (a design note for CUT-20): keeping one bound per column, the lowest row, narrows §6.10.
   §6.10 step 1 substitutes through a variable upper bound "when a row x_j <= u*y ... exists and is tight at x*". With rows x <= 7*y1 (row 0) and x <= 2*y2 (row 2), and x* tight on row 2 only, the map returns only (y1, 7), so CUT-20 cannot use the tight one. The row CUT-19.4 asks for exactly this, so it is a tension in the specification, not a deviation from it.

CHECKED AND FOUND SOUND

- The reading: I redid V1 and V2 by hand for all eight sign/side cases. Only upper (+,-) with ru == 0 and lower (-,+) with rl == 0 give x <= u*y with u > 0, and those are exactly the two the code accepts. -0.0 == 0 holds in Swift.
- An equality row at 0: exactly one of the two sides fits for each sign pattern. I traced the tests' -5y + x = 0 (upper) and 5y - x = 0 (lower).
- The loop over the two orders: at most one order passes `!isInteger[j] && isInteger[b]`, so the second order cannot undo the first. The `found[x.column] == nil` guard runs before any write, so a later row never overwrites an earlier one.
- Duplicate stored entries cannot make a wrong bound: two entries on one column never pass the continuous/binary test, and three entries are refused.
- "Binary" (integer column with xl == 0 and xu == 1) matches the cover cuts' definition (KnapsackCoverCuts.swift:50). A fixed binary, an integer column in [0, 2], and a [0, 1] column outside integerColumns (read as continuous) are all handled as the doc says. A continuous x with a negative lower bound or finite bounds still gets a valid bound: V1 and V2 need no sign on x, and C4 needs only y >= 0.
- quotientUpward (Tableau.swift:216) with x, y > 0 finite:
  - When q is normal and q*y >= 2^-968, the remainder x - q*y is a multiple of at least 2^-1074 and fits in 53 bits, so the FMA computes it exactly and its sign is right.
  - When q is subnormal, or q*y < 2^-968, q is stepped up unconditionally.
  - Underflow to 0 is caught by q*y = 0 < 2^-968 (0.isSubnormal is false, but that test covers it).
  - Overflow gives inf, which `bound.isFinite` then refuses.
  - The returned bound is always > 0.
  - In Python I emulated it with exact Fractions over 500,000 random pairs, wide-exponent and near-exponent, plus subnormal edge pairs. It was never below the exact quotient. Scripts: /private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/scratch/arith.py and /private/tmp/claude-501/s/102467468737/scratchpad/review/19.4/scratch/arith2.py.
- The 0.7 / 0.1 test, redone in exact fractions:
  - fl(0.7)/fl(0.1) is strictly between nextDown(7) = 0x1.bffffffffffffp+2 and 7, so the claim that the quotient to nearest is below the exact one is true.
  - 7*fl(0.1) > fl(0.7) > (7 - 2^-50)*fl(0.1) holds, and nextDown(7) = 7 - 2^-50.
  - The nearest quotient is nextDown(7), below the exact one, and quotientUpward returns 7.
- The 1/3 test: fl(1/3) < 1/3, and the bound equals nextUp(fl(1/3)), which is >= 1/3.
- These mutants are killed:
  - nearest instead of upward (by the 1/3 and 0.7 tests);
  - always nextUp (by the exact bound 5);
  - first row replaced by last, or a minimum taken (theLowestRowOfAColumnWins);
  - only one order tried (the binary-first equality test);
  - `xl[b] == 0` dropped (the column fixed at [1, 1]);
  - `xu[b] == 1` dropped (the integer column in [0, 2]);
  - `!isInteger[j]` dropped (the binary/integer rows);
  - three entries accepted;
  - the side test dropped on either side;
  - `rl` and `ru` swapped;
  - `abs` dropped.
- Equivalent mutants (no test can kill them): `<=` for `<` and `>=` for `>` in the sign tests, because stored values are never 0 after the filter; `bound >= 0`, because the bound is always > 0.
- Cost O(n + m + nnz) is correct. The precondition text is fine.

DID NOT CHECK

- I did not build or run Swift; everything above comes from reading the code plus the Python arithmetic.
- I did not prove the FMA remainder-exactness theorem formally; it rests on the standard argument and the random sampling.
- I did not check the exact formula of the search's row tolerance (IncumbentRule.admits) behind finding 2, or whether CompiledLP's aT is always kept consistent with `a` outside the constructors I saw (CompiledLP.swift lines 272-379).
- I read the Lean V and C statements but did not recompile them, and did not read the S, I and O sections.
- I did not review MIRCuts code from before this step.

## The session's grading, and what was done (2026-12-18)

Nothing critical or high, by the reviewer and by me; no fix cycle, and no code line changed.

| # | Reviewer | Session | State | What |
|---|---|---|---|---|
| 1 | medium | medium, a gap | settled | `eachSideIsReadWithOnePairOfSigns`: the eight pairs of side and signs, one read on each side. |
| 2 | low to medium | medium for CUT-20, nothing wrong in this step | settled here, **handed to CUT-20** | The doc of `variableUpperBounds` now says "exact points only" and what a tolerance on the row does to the distance; `atAPointAdmittedWithAToleranceTheDistanceIsBelowZero` pins the reviewer's example (a row missed by 1e-9 with `a_x` = 1e-6 puts `u·y − x` at −0.001). What CUT-20's relaxation of the right-hand side has to carry goes into its notes. |
| 3 | low | low, a sentence | settled | The doc says which sides are not read and why: above 0 by `V6_nonzero_side`, below 0 by the row's own wording (a choice). `aSideBelowZeroIsLeftUnread` pins it. |
| 4 | low | low, a sentence | settled | The reason for each of the other pairs of signs is now the true one. |
| 5 | low | low, a gap; **5a not reproduced** | settled | `entriesThatAreNotFiniteAndAQuotientThatOverflowsGiveNoBound`. The reviewer read that without the guard on finite entries a bound of 5e-324 is stored for an infinite `a_x`. Run: nothing is stored. `quotientUpward(5, ∞)` is 0 (its remainder is a NaN, so it is not stepped up) and the next guard, `bound > 0`, refuses it; the two guards are one defence said twice, and removing either alone changes nothing. With both weakened the new test fails. |
| 6 | low | low, a gap | settled | `aStoredZeroIsNoEntryOfTheRow` (the matrix by its arrays), `theVariableUpperBoundsOfAScaledProblemStopTheProcess` (an exit test). |
| 7 | low, a note | low, **the owner's choice** | **open** | One bound per column, the lowest row, is the row's own text; §6.10 step 1 wants the bound that is tight at the point. Failing test `MIRCutReviewFindingTests.theBoundAPointIsTightOnIsToBeHad`. Ways: (a) keep the row's reading; (b) return every bound of a column and let CUT-20 pick the tight one. As I recall the HiGHS source, it keeps every variable bound of a column and picks the best at the point (`HighsImplications::getBestVub`); this was not checked against the source in this run. A switch between (a) and (b) can be built on the owner's word. |

Recorded in the journal as 7 findings, 6 fixed.

**The gaps, measured.** `redgreen-cut19/cut19.4-mutants.txt` (table `cut19.4-mutants.json`): 11
changes to `MIRCuts.swift`. With 9 of them the tests as they were before the review pass and a
new test fails; with one (the sign of `a_y` on the upper side) an older test fails too; one is
an equivalent change (finding 5a, see above).

**After the review.** `redgreen-cut19/cut19.4-after-review.log`: `MIRCutTests` 36 of 36;
`MIRCutReviewFindingTests` 7 tests failing on purpose, 7 issues.
