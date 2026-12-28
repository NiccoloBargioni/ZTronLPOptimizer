118. **Cuts that healthy rows lose (two findings of the closing review of CUT-06, row 14 of
    the open high findings): repaired and proven. Free columns that share their rows are
    paid once together, and a cut that the rule of §6.7 leaves with more terms than the
    limit drops as many raised terms as it has too many** (pass `rep-cuts`, brief
    `rep-cuts.md`; Opus 5.6 at max effort, 04:23 to 05:28 UTC on 2026-12-28 and, sent back
    by the session for two guards that no test held, 05:34 to 05:52 UTC; its kit, 7 files, 4
    of them sources, is kept in `rep-cuts/pass/kits/REP-final-2/`, the kit of the first
    round in `REP-final/`; proven by the session 05:53 to 06:54 UTC, in the checkout since
    06:57 UTC on 2026-12-28; papers `handoff/run-2026-12-23/rep-cuts/`; Lean file
    `verification/lean/GomoryJointPay.lean`, 13 headline theorems, two of them refuted
    statements, compiled by the pass and again by the session with no error and no warning).

    (a) **What was wrong.** Two findings of `CutReviewFindingTests`, both in code that only
    the cut separators call; `cuts` is `.none` by default, so the default search runs none
    of it. 1. `freeColumnsThatOnlyTwoRowsTogetherCanPayKeepTheirCut` (high). §6.5 step 4
    pays the rounding of a coefficient on a free column by a non-negative multiple of one
    side of one row that holds the column, one column at a time, and a row that holds a
    column already paid is not used again. Free columns that share their rows were left
    without a side, and the row gave no cut (`.unbounded`), although the rows together can
    pay. On the family of the review (seed 2026, 4,000 problems, 18,420 accepted rows) 889
    rows ended so, 118 of 2,628 at the optimum with an exact factorization; by an exact
    linear program 114 of those 118 can be paid by some combination of sides. 2.
    `coefficientsRaisedForNothingDoNotCostTheCutItsSupport` (low at its step; high by the
    closing review, for it is the rule of §6.7). The cleaning raises a coefficient below the
    floor to the floor where the raise takes less of the violation than the drop. At a point
    where a raise takes nothing every small term was raised and kept, and a cut that then
    had more than max(100, n/2) terms was rejected, where dropping some of the raised terms
    leaves a cut within the limit. The counts of this item are the pass's unless it says
    that the session took them.

    (b) **What was built.** Sources, all in `Sources/ZTronLPBranchAndBound/`.
    `Cuts/GomoryJointPay.swift` (new) has the step in two parts:
    `Substitution.payFreeColumnsTogether(of:lp:bounds:basis:)` chooses, in plain doubles,
    and `payTogether` proves what it is handed and applies it. The first takes the free
    columns with rounding, every free column that shares a row with one of them, and those
    rows (step 1; at most `jointPayColumns` = 16 columns, a number that is chosen: no cut of
    the 4,000 problems needs more than 3); as many of the rows as there are columns and Y,
    the inverse of their entries, in doubles (step 2; `false` where the columns are not
    independent in the rows, for no pay exists then, `J8_equal_columns_cannot_be_paid`); and
    base multipliers λ⁰ (step 4), which bring to 0 a column whose coefficient the cleaning
    would refuse on a free column and give a row with one side a multiplier of the sign of
    that side, by a margin. `payTogether` measures how far Y is from an inverse, entry by
    entry and upward (step 3); finds the targets with their errors E′ and numbers ζ with
    E′_k + Σ_l G_kl·ζ_l < ζ_k, and from them the margins N_i = Σ_k |Y_ik|·ζ_k (step 5;
    `false` where no ζ passes); asks of each row with one side that λ⁰_i is at least N_i
    away from 0 on its side (step 6); and gives every other column of a row λ⁰_i·a_ij with
    the error N_i·|a_ij| and the constant λ⁰_i times the side with N_i·|side|, or, for a row
    with two sides where the sign of the multiplier is not known, the error (|λ⁰_i| + N_i)
    times the larger side (step 7). The free columns then hold their targets with the error
    0. What `true` means is `J7_free_columns_paid_together` of the Lean file: multipliers
    that solve the system exactly exist within N of λ⁰ before any point is looked at, so the
    new cut is implied by the cut before the step and the sides used at every point within
    the bounds, for any Y, any λ⁰ and any choice of the columns brought to 0. A bad choice
    costs the cut its strength or the row its cut, never its validity. In
    `Cuts/GomoryCuts.swift`, `gomoryCut` tries the joint pay once for a row whose first try
    ends in `.unbounded`, and answers what the first try answered where the second gives no
    cleaned cut; `Substitution.add` is internal instead of private. In `Cuts/Cut.swift`,
    `clean` runs the rule of §6.7 first, unchanged; only where the cleaned cut has more than
    max(100, n/2) terms are as many raised terms as there are too many dropped instead,
    those first whose drop takes least of the violation beyond the raise, the lower term on
    a tie; where fewer raised terms have a bound to be dropped at than there are too many,
    the cut is rejected as before. A drop takes its term off the right-hand side at the
    bound, as the rule's own drops do (`A4d_cleaned` of
    `verification/lean/CutAccounting.lean`). `Constants.swift` has `jointPayColumns` and
    `jointPayPivot` = 2⁻⁴⁰, below which a number is taken for the rounding of a 0 in the two
    eliminations; no cut's validity rests on it. Tests: `CutTests+JointPay.swift` (suites
    `CutJointPayTests`, 200 seeded models of the family of finding 1 for each of its two
    tests, every cut checked without rounding, and `CutSupportLimitTests`, five tests of
    finding 2) and `CutTests+JointPayParts.swift` (suite `CutJointPayPartsTests`, 16 tests
    of the step's parts), 28 tests in all; one pin of `CutTests+ReviewGaps.swift` was the
    finding itself and is read again
    (`theBoundsHandedInAreTheOnesOfThePayOfTheWeakeningAndOfTheCleaning` expected
    `.unbounded(column: 1)` and now a cut that is violated by more than 0.99 and differs
    from the node's; the old value stays in a comment). Measured by the pass on the family:
    seed 2026, cuts 17,059 to 17,873 and `.unbounded` rows 889 to 75 (at the optimum 118 to
    6: four that no combination of sides pays and two with an exact coefficient below the
    floor on a free column that no side brings to 0); seed 777 (2,000 problems), cuts 8,445
    to 8,732 and `.unbounded` rows 328 to 41. The cuts of before are the same bit for bit.
    An exact check with fractions finds no violation over 108,500 point pairs and 17,873
    recession cones of seed 2026, none on seed 777, and none on the 814 and 287 new cuts
    taken alone; the same check reports 1,000 violations when the right-hand sides of the
    814 are raised by 1e-6·(1 + |lower|). On netlib with every structural column taken for
    integer: 388 cuts and the same digest before and after, 0.958 s before and 0.912 s
    after. In 1,500 searches with Gomory cuts on (seed 9000, 300 nodes) every status is the
    same and every optimal objective the same to 1e-14; four searches apply one more cut
    each. The eleven tests of validity by enumeration are green before and after.

    (c) **The gap that the session's audit found, and how it was closed.** The pass's own
    report of the first round said that two of its twelve one-line changes left every test
    green: `sign` (step 6 not asked) and `residual` (the inverse taken for exact in step 3).
    Both are hypotheses of J7 (`hlo` and `hup`, `hG`), so two lines on which the validity of
    a cut rests were held by the proof and by no test: since step 4 keeps a margin of three,
    no input of the step reached either. The session sent the same agent back (05:34 UTC) to
    split the step, so that the part that certifies can be handed a wrong inverse and
    multipliers of the wrong sign. It came back with `REP-final-2`: no expression changed
    (step 3 now runs after step 4, and neither reads anything of the other), the dumps of
    seeds 2026 and 777 are byte for byte those of the first kit and the netlib digest is the
    same. Five tests go through `payTogether` alone:
    `anInverseThatIsNotOneIsRefusedAndNothingIsChanged`,
    `anInverseThatIsOffByAThousandthIsPaidForInTheMargins`,
    `aWrongInverseTakenForExactWouldCutOffAPoint`,
    `aRowWithOneSideNeedsTheSignOfItsMultiplierByTheMargin`,
    `aRowBeyondTheInverseMayHaveTheMultiplierZeroAndNoneOfTheWrongSign`. Two things that the
    session had assumed in its request did not hold, and the pass said so. An inverse that
    is off by 1e-3 is not wrong enough by itself: J7 holds for it and the margins grow; it
    is accepted at ordinary size and refused only where the error falls on the diagonal of
    the residual beside an entry of 7e5. And `sign` alone cuts off no point: `addSide` asks
    the sign once more, charges the side that is not there, and `weakenedCut` then refuses
    the cut for a constant that is not finite. The harm needs both gone: (2^30, 0) is then
    short of the cut by 1 for the base 0. With `residual`, (2^30, 2^30), which the cut
    before and the row admit, is short by 0.99902.

    (d) **Proven by the session.** Every changed source line read in both rounds; steps 3,
    5, 6 and 7 are the hypotheses and the conclusion of J7, the signs are those of the
    single pay, and the change to `clean` only adds cuts that were rejected for their
    support; no high finding of the kit's own seen. The Lean file compiled with the 4.36.0
    binary: 13 lines of axioms, each `propext`, `Classical.choice`, `Quot.sound` and no
    other, no `sorry`. Six mutants, each built and asked the filter
    `Cut|Gomory|MIR|Clique|Knapsack|Tableau` over every test target, and each red. The fix
    taken out (the joint pay not tried, `Cut.swift` of before): the 11 names that the pass
    had seen red, among them both findings. `sign`: the 2 names of the pass. `residual`: its
    3. Three of the session's own: every margin 0, red by 5 names
    (`twoRowsWithEntriesFarApartArePaidTogether`,
    `aRowWithTwoSidesWhoseSignIsNotKnownIsChargedItsLargerSide`,
    `aCoefficientFarBelowTheOtherIsPaidOnItsOwnScale`,
    `aRowWithOneSideNeedsTheSignOfItsMultiplierByTheMargin`,
    `anInverseThatIsOffByAThousandthIsPaidForInTheMargins`); the dearest raised terms
    dropped in place of the cheapest, red by
    `aCutOverTheLimitDropsAsManyTermsAsItHasTooManyAndTheCheapest`; a forced drop that takes
    nothing off the right-hand side, red by that test, which reads the side to the last bit,
    and by `aDropThatTakesTheViolationIsRejectedByTheEfficacy` ((f) 5). The kit's filter:
    152 red names. 146 are the expected ones, the 150 that were red before less the four
    that the kit turns green (both findings,
    `aFreeColumnWithARowOfItsOwnDoesNotSpendTheRowOfAnother`,
    `anExactTinyCoefficientOnAFreeColumnThatNoRowCanBringToZeroKeepsItsCut`); none of the
    146 is missing. The other six are of targets that the pass's filter, asked of the search
    target alone, did not reach and that the kit does not touch:
    `manyCliquesSharingTheirHighestLiteralCostAboutWhatAsManyApartCost`,
    `manyCliquesWithOneLowestLiteralCostAboutWhatAsManyApartCost` (Core) and
    `theCheckedBoundOfAWrongCutoffStaysBelowTheOptimum` (Simplex), red in the lists of item
    117, and the three finding tests of `CutsVerdictFindingTests` in the benchmarks' tests,
    red in the inventory of 2026-12-24; all six are red under each of the six mutants alike.
    The whole lists against those of item 117: the search target 319 names to 315 (gone: the
    four; new: none); Simplex 99, Core 123, InteriorPoint 17, Optimizer 17, CPSAT 3, pins 1,
    Numerics 27, the same names; Integration, Conditioning, Liveness and TestSupport green.
    At the apply (06:56 to 07:06 UTC: 7 files, the checkout and the release runner built,
    the filter in the checkout red by the lane's 152 names and by the two runner findings
    that a lane without the runner does not ask,
    `anUnsetVariableLeavesTheInitializersDefault` and
    `strategiesWithoutCutsCarryNoCutsField`; the integration list red by those two and
    `columnIsTheDefaultReading` (item 113) as at item 117; lint 91 lines as before).

    (e) **Met on the way, low, older than the kit, no test written.** The pass compared its
    1,500 searches (seed 9000) with HiGHS and with an exact search over the rationals; the
    sources of before answer the same. With cuts on, five models (105, 153, 506, 1149, 1198)
    are "optimal" at 5e14 to 9e16 where the search without cuts and HiGHS say infeasible:
    exactly, 105 and 1149 have their optimum elsewhere (2.7e15, 3.6e17), 153 and 506 have no
    point, and 1198 is not settled within 4,000 nodes. Doubles of that size tell no whole
    numbers apart. Model 800 answers 20.88 with and without cuts where the exact optimum and
    HiGHS give 99,816.9 (entries of 1e-9 beside 1e10; the pass guesses a point that the rule
    for incumbents admits by its tolerance, and did not look into it). Neither has a failing
    test: the pass had no build left. Recorded in row 14 of the open high findings as low
    and open; the session did not take the counts again.

    (f) **Left as it is, and decided without the owner.** 1. The joint pay is tried for
    `.unbounded` rows only. On the dump the same step would win 34 of the 47 rows that end
    `.cleaned` at the optimum; the brief did not ask for it and it is not built. 2. At most
    16 columns and one try: a second try of steps 4 and 5 wins nothing at an optimum or a
    node and 2 of 401 rows at random bases. 3. Only raised terms are dropped for the limit,
    never a term at or above the floor. 4. The third test of row 14,
    `aFiniteSumWithATermAtTheLargestDoubleIsMeasured` (high by the letter for the reviewer,
    low for the session), is not touched and stays red. 5. The seeded test of finding 2,
    `cutsOverTheLimitAreCleanedAndHoldWhereTheyHeld`, stays green under the mutant whose
    forced drops take nothing off the right-hand side, which the session had expected red:
    at its corners each raised term that stays gives the cut 2e-6 of slack for each unit
    that its column is away from its bound, where the mutant takes at most 1.3e-7 in all
    (the session's reckoning from the ranges of the test, not measured). The accounting of a
    drop is held by the two tests named in (d), not by the seeded one. 6. The second
    question of `addSide` for a row with one side has no test of its own; with it alone gone
    nothing turns red and nothing is harmed while step 6 stands. 7. `payTogether` assumes
    that the entries it is handed are those of the model; it reads them from step 1 and does
    not test them. 8. Not checked by anyone: corpus models with cuts on beyond the netlib
    run above; the times of a release build with cuts on.

