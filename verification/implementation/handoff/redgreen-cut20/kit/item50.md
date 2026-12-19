50. **What group CUT-20 leaves open: choices beyond the rows' letter, and where the rule differs
    from HiGHS (§6.10; 2026-12-18; none critical or high).** Nothing of the group is called
    from the search, so no solve is concerned today. Each point has a test that fails on
    purpose in `MIRCutReviewFindingTests`, or a test that pins what is built; the records are
    `handoff/review-cut20.1/` to `review-cut20.5/`, `handoff/review-cut20/` and the notes
    section of the group. HiGHS is `highs/mip/HighsCutGeneration.cpp`, read on 2026-12-18.
    (a) *A cut is for exact points.* A point that the problem admits with a tolerance E on the
    bound of a continuous column, or on the row of a variable upper bound, and that misses
    the base by τ, can miss the cut by up to (τ + Σ|c′|·E)/(δ·(1 − f)), the sum over the
    continuous terms of the substituted row, those that the relaxation dropped among them
    (`T1_vub_tolerance`, `T2_tolerance` of `verification/lean/MIRRounding.lean`): 2e-6 for
    1e-9 on `z − 1000x ≤ 0.5`, and 1 on `z + 1e9·x ≤ 0.5`, whose cut `z ≤ 0` removes
    (1, −1e-9). No exact point of the problem is removed (the closing review: no invalid cut
    among 67,039 checked in exact fractions). The Gomory cuts stand the same way (their
    relaxation is the measured error of the derivation and the 1e-9·(1 + |lower|) of
    `Cut.clean`); what MIR adds is the distance from a variable upper bound, short by the
    row's tolerance over the column's coefficient there. Only the cover cuts keep a margin for
    the points the test oracle admits (`coverOracleFeasibility`). HiGHS keeps none: it drops
    a continuous term of positive coefficient as here, without a relaxation by a tolerance.
    The other way, which refuses no row (the closing review, point 3): after the rounding the
    side is raised by that bound, with E the tolerance of the column's bound, or of the
    bound's row over the column's coefficient in it (which `variableUpperBounds` would have
    to keep: the open finding of CUT-19, `aVariableUpperBoundCarriesItsRowAndItsCoefficient`);
    a healthy row gives away about 1e-9 times its coefficients over δ(1 − f), and
    `z + 1e9·x ≤ 0.5` loses its cut. `aPointAdmittedWithAToleranceIsNotCutOffByMoreThanThat`;
    `whatAPointOffItsBoundMissesTheCutBy` pins what is built.
    (b) *The window 0.05 ≤ f ≤ 0.95 is read on the fraction of the double.* Decimal sides at
    its ends fall in or out by how they are stored: 74 of the 100 rows `x̄ ≤ k + 0.95` with k
    below 100 are refused, and 74 of the 100 rows `x̄ ≤ k + 0.05`. HiGHS has 0.005 ≤ f₀ ≤ 0.995
    and 1/(1 − f₀) ≤ 1e6, read on the double too. The other way: the ends taken with a
    relative hair of 1e-9. (Low, by the closing review: only a fraction that is exactly the
    decimal end is concerned.) `aDecimalSideAtTheWindowsEndIsRounded`;
    `decimalSidesAtTheWindowsEndsAreMostlyRefused` pins what is built.
    (c) *"Strictly between its bounds" has no tolerance* (rows CUT-20.3 and CUT-20.5), so a
    column that sits 1e-12 off a bound gives a divisor and is tried in the complementation
    pass. HiGHS asks for a value above its feasibility tolerance in both places, a finite
    upper bound for a term to be turned, and a coefficient above 1e-4 for a divisor; it merges
    divisors within ten feasibility tolerances, absolutely, and has no cap of 6.
    `aValueThatIsNoiseAtABoundGivesNoDivisor`; `whichTermsGiveADivisor` pins what is built.
    (d) *Which divisor is "the best one", and ties.* As built, the best of the list is the one
    whose row has the highest efficacy whatever its sign, among equal ones the larger δ, and
    that one is divided by 2, 4 and 8. Two things follow. A tie of decimals is no tie of
    doubles: on `0.9x̄₁ − x̄₂ + 1.2x̄₃ ≤ 1.8` the divisors 1.2 and 1 give one row and the
    efficacies 1.5833333333333328 and 1.5833333333333333, and the last bit chooses the divisor
    that is divided (`divisorsThatGiveOneRowAreATie`). And where two divisors are level, the
    parts of the one passed over can hold the better row (0.2132 against 0.1443 on the row of
    `amongEqualEfficaciesTheLargerDivisorWins`, which pins what is built). HiGHS compares
    with a strict "greater" on a list sorted ascending, so the smaller of two level divisors
    is kept; and it multiplies the best one by 2, 4 and 8, each step from the last one kept,
    where §6.10 divides the best one. On the reviewer's row
    (`theBestOfTheListIsDividedByTwoFourAndEight`) both a compounded division and the division
    of another divisor find a more efficacious row than the rule does.
    (e) *An efficacy of 0 or below is no answer*, so the complementation pass, which compares
    the efficacy of `bestMIRRow` (row CUT-20.5), counts a row without a violated rounding as 0
    and cannot keep a change that raises a rounding which is not yet violated: a row that
    needs two terms turned gets no cut (28 of 60,000 random rows of three terms;
    `−0.5x̄₁ + 1.3x̄₂ + 3x̄₃ ≤ 2.6` at (1.75, 0.875, 0.5) loses a cut of efficacy 0.2652).
    §6.10 step 4 has "kept when the efficacy rises". HiGHS turns nothing unless a divisor gave
    a violated row first, so it loses these rows and those that need one change as well. The
    same holds of the divisors: where no divisor of the list gives a row, nothing is divided
    (`whenNoDivisorGivesARowNothingIsHalved`), as in HiGHS.
    `aRowThatNeedsTwoTermsTurnedGetsItsCut`.
    (f) *A row with a coefficient above 1.34e154 has no efficacy* (the square overflows) and is
    passed over. `aRowWithAHugeCoefficientHasAnEfficacy`.
    (g) *The complementation pass costs the square of the number of terms*, with no cap: one
    search of the divisors for each term strictly between its bounds, as row CUT-20.5 has it
    ("the efficacy of `bestMIRRow`"). Debug build: 100 terms 0.11 s, 400 terms 1.4 s, 800
    terms 7 s. HiGHS keeps the best divisor fixed during the pass: one rounding a term.
    `mirCut` takes no `WorkGate`, so a stop cannot end a call; the separator of CUT-22 makes
    such a call for each side of each row and each state of the aggregation.
    `thePassIsNotQuadraticInTheTerms`.
    (h) *Readings that refuse nothing healthy as far as measured, said here once:* every
    number of the rounding is stored on the side that keeps the cut implied, not to nearest
    (`D5_stored_cut_implied`); a term is turned only where its range is below 2⁵³
    (`K3_range_below_loses`); the way back gives no cut where a column whose coefficient is a
    product or a sum can be below 0 (in the problem the bounds were read from such a column is
    a binary); `mirCut` returns the cut uncleaned, with the efficacy 0, though step 5 of §6.10
    ends with the cleaning (row CUT-20.6 has no least efficacy in its signature): `Cut.clean`
    is the separator's (CUT-22), and it is what removes a cut that the outward roundings have
    left without a violation at the point (`aCutOfTheChainCleanedAsTheLoopWill`).
