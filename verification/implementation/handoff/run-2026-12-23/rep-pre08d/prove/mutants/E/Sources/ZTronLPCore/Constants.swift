// The named constants of the ZTronLPCore target (specification v0.2 §13.14, DEF-14), in one place,
// each with what it protects. The names the code uses (`Violation.reportThreshold`,
// `LinearPropagator.integerImprovement`, …) read their values from here; their own comments say how
// they are used. These are the ones DEF-14.4 and DEF-14.5 found; the group's review found
// `conventionalInfinity` (1e20, at file scope in `IO/MPSFormat.swift`) left out, and it is still
// where it was. A `Protects:` line that the code's own comments do not state is marked as an
// inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum CoreConstants {
    // MARK: - Rows and points

    /// `Violation.reportThreshold`: the absolute row violation above which a point the
    /// simplex accepts earns a warning (§4.3, §4.9).
    /// Protects: the caller from an accepted point whose rows miss by more than this unseen.
    static let reportThreshold = 1e-6

    /// `CompiledLP.roundingFloorUnits`: the units in the last place of the sum of a row's term
    /// magnitudes that make the row's rounding floor (§4.3, §4.9).
    /// Protects: the violation measure from reading rounding as a violation.
    static let roundingFloorUnits = 4.0

    /// `PresolveWorkspace.cancellationRounding(of:terms:)`: a difference that is a whole
    /// multiple of this many units in the last place of its terms is read as exact. Whole
    /// numbers and short binary fractions leave such a one, a rounded decimal number does by
    /// chance, once in 8192 times.
    /// Protects: an end that exact data give from being moved.
    static let exactDifferenceUnits = 8192.0

    /// `PresolveWorkspace.coarseEnd`: the part of the feasibility tolerance that the numbers
    /// behind an end of a column may leave open before a presolve rule moves the end outward
    /// by it: 1e-9 of the column at the default tolerance.
    /// Protects: an end from being moved, and a fixed column from becoming a range, for less
    /// than a hundredth of what two ends may cross by.
    static let coarseEndFraction = 0.01

    /// `CompiledLP.farkasNegligible`: the relative size below which a multiplier that leans on
    /// a missing bound is read as zero.
    /// Protects: a true infeasibility certificate from the rounding of the solve behind it,
    /// without letting a combination that relies on a missing bound prove anything.
    static let farkasNegligible = 1e-9

    /// `MeasuredAnswer.takeBack`: the rounding units of a row's terms, beside one for each of
    /// its entries, by which a value the postsolve computed from the row may be off the bound
    /// it rests on, over its entry there (§13.1, D1; `slack_off_by_the_rounding`).
    /// Protects: a healthy postsolved answer from a second solve for the rounding of a row of
    /// large terms.
    static let quotientRoundings = 4.0

    // MARK: - Rays in whole numbers

    /// `CompiledLP.wholeRay(near:)`: how closely the entries of a ray are taken to be known, over
    /// its largest, in the order they are tried.
    /// Protects: a true ray from being missed for the rounding of the solve behind it. What is
    /// found is decided in exact arithmetic, so no value here can prove too much.
    static let wholeRayAccuracies = [0x1p-44, 0x1p-36, 0x1p-28]

    /// `CompiledLP.wholeRay(near:)`: the largest error, in the unit of the whole numbers, that an
    /// entry may have by its accuracy.
    /// Protects: the search from multipliers at which every number is near a whole one.
    static let wholeRayMargin = 0.0625

    /// `CompiledLP.wholeRay(near:)`: 2⁻⁵³, the largest relative distance of a number from its
    /// double.
    /// Protects: a problem whose objective is flat along a ray, for the costs that were typed,
    /// from being called unbounded for the last place of their doubles.
    static let costRounding = 0x1p-53

    // MARK: - Exact sums and products

    /// `RowActivity.largestSummedContribution`: the largest magnitude of a contribution that
    /// is summed; a larger one is counted like an infinite one.
    /// Protects: the accuracy of a row's double-double sum next to the feasibility tolerance,
    /// and the sum from overflow, whatever the number of entries of the row.
    static let largestSummedContribution = 1e15

    /// `RowActivity.smallestExactProduct`: 2⁻⁹⁶⁸, the smallest magnitude of a contribution
    /// whose FMA remainder is certain to be exact.
    /// Protects: a row's error allowance from a remainder that underflowed (a smaller product
    /// adds the least positive double to the allowance).
    static let smallestExactProduct = 0x1p-968

    /// `PresolveWorkspace.exactRemainderFloor`: 2⁻⁹⁶⁸, the magnitude of a product below which
    /// the FMA remainder may itself be rounded.
    /// Protects: `substitute`'s exact sums from a remainder that is off by a rounding.
    static let exactRemainderFloor = 0x1p-968

    /// `NeumaierSum.exactProductFloor`: 2⁻⁹⁶⁸, the magnitude of a product from which on the
    /// amount the product rounds away is a double that FMA gives exactly.
    /// Protects: the dual bound's sum from counting an underflowed remainder as exact.
    static let exactProductFloor = 0x1p-968

    // MARK: - Propagation

    /// `LinearPropagator.roundoff`: the incumbent rule's allowance for rounding, relative to
    /// the magnitudes a value is computed from (§4.1): 1e4 units in the last place of 1. The
    /// number of `IncumbentRule.roundoff`, which this module does not see.
    /// Protects: a feasible point with large values from being refused for the rounding of
    /// A·x or of the solve behind it.
    static let roundoff = 1e4 * Double.ulpOfOne

    /// `LinearPropagator.integerImprovement`: the smallest improvement of an integer column's
    /// bound that is taken, as a fraction of max(1, |old bound|) (§8.2).
    /// Protects: a propagation over a huge integer range from creeping one unit at a time,
    /// while every whole-unit step below a million passes.
    static let integerImprovement = 1e-6

    /// `LinearPropagator.continuousImprovement`: the smallest improvement of a continuous
    /// column's bound that is taken, as a fraction of max(1, range) (rule M1 of §7.3, §8.2).
    /// Protects: the passes from tightening a bound for ever by less each time.
    static let continuousImprovement = 1e-3

    /// `LinearPropagator.oneSidedImprovement`: the same for a column whose range is not finite,
    /// as a fraction of max(1, |old bound|).
    /// Protects: the passes of a one-sided column, for the same reason, where the range gives
    /// no scale.
    static let oneSidedImprovement = 1e-3

    /// `CompiledLP.impliedBoundPasses`: the passes over the matrix that looking for the column
    /// bounds the rows imply may take, for the bound of a node (§4.4).
    /// Protects: the start of a search from rows whose bounds creep. 21 MIPLIB 2017 instances took
    /// 1.0 to 3.4 passes.
    static let impliedBoundPasses = 10

    // MARK: - Presolve

    /// `PresolveWorkspace.forcingSlackRatio`: σ's ratio, the distance between a row bound and an
    /// activity bound that is rounding in the row's units, relative to the row's magnitude.
    /// Protects: the forcing-row rule P3 from giving up more than rounding on either side of a
    /// row bound.
    static let forcingSlackRatio = 1e-12

    /// `PresolveWorkspace.forcingRangeRatio`: ρ's ratio, the same distance as a range of a
    /// column, relative to max(1, |the bound the column is fixed at|).
    /// Protects: P3 from fixing a column whose range, not only its row, is more than rounding.
    static let forcingRangeRatio = 1e-10

    /// `Presolve.allowedForcedLoss(objective:)`: how much better than an answer the optimum may be, by
    /// what the answer's own duals make of the slack that forcing rows gave up (rule P3 of §7.2), over
    /// max(1, |objective|), before the problem is solved again without the rule. It is what the
    /// checker of §13.4 allows an objective: an answer within it is an optimum by that rule. Measured on
    /// 2026-12-25: the 4,315 forcing rows of the 1,986 planted problems that solve make at most 2.3e-12 of
    /// the objective, those of the netlib problems nothing, and the row of the finding makes 18.54 of 0.
    /// Protects: an optimum from a row that multiplies the rounding of another one, and a healthy
    /// answer from a second solve.
    static let forcedLossTolerance = 1e-13

    /// `PresolveWorkspace.duplicateKeyBits`: the significant bits of a normalized value that
    /// enter the key of a row in the duplicate-row detection (rule P7 of §7.2).
    /// Protects: rows that are multiples of one another from getting different keys for the
    /// last-place rounding of their normalized values, which 23 dropped bits absorb except
    /// at a midpoint of the 30-bit grid; there the pair is missed, not merged wrongly.
    static let duplicateRowKeyBits = 30

    /// `PresolveWorkspace.duplicateRatioTolerance`: the relative distance within which the
    /// normalized values of two rows are the same value, that is within which the ratio of
    /// two rows is constant across their entries (rule P7 of §7.2).
    /// Protects: a row and its multiple, computed in doubles, from being read as two rows
    /// for the rounding of the products and the quotients (4.2e-16 at worst, measured),
    /// while rows that differ by 1e-6 in one coefficient stay two rows.
    static let duplicateRowRatioTolerance = 1e-10

    /// `PresolveWorkspace.duplicateResidualUnits`: how many rounding units (2⁻⁵³) of an entry
    /// of the removed row the residual `λ·a_ij − a_kj` of that entry may have for a pair of
    /// duplicate rows to be merged whatever the bounds of its columns (rule P7 of §7.2).
    /// Protects: a row and its multiple, computed in doubles, from staying two rows for the
    /// rounding of the products and of the ratio (proved at most 4 units, measured at most
    /// 2.77) where a column has no bound to measure the residual against; a pair further
    /// off is merged only inside its box.
    static let duplicateRowResidualUnits = 4.0

    /// `PresolveWorkspace.duplicateSmallestEntry`: 2⁻⁹⁶⁹, the smallest magnitude of an entry
    /// of either row of a pair that the merge of duplicate rows judges (rule P7 of §7.2).
    /// Protects: the merge test from a residual that underflowed. One rounding unit of a
    /// smaller entry is below the smallest normal double, and the fused residual of such
    /// an entry could be rounded a second time, or come out 0 where the residual is not.
    static let duplicateRowSmallestEntry = 0x1p-969

    /// `PresolveWorkspace.duplicateCostTolerance`: the relative distance within which the
    /// cost of the removed column of a pair of duplicate columns is λ times the kept
    /// column's: the difference of `c_k` and `fl(λ·c_j)` against the larger of their two
    /// magnitudes (rule P8 of §7.2).
    /// Protects: a column and its multiple whose cost is `fl(λ·c)`, computed in doubles,
    /// from being read as a dominated pair for the rounding of that product (exact
    /// arithmetic before the build, part 5: 0 of 40,000 planted proportional copies not
    /// classified proportional), and the comparison of the costs from naming the wrong
    /// column where they differ by rounding alone (0 of 79,878 pairs classified dominated
    /// had the wrong column named; without a band, the comparison by the quotient `c_k/λ`
    /// named the wrong one for 31,689 of 200,000 costs within three units in the last
    /// place), while a surcharge of 0.2 or more stays a domination (0 of 40,000 missed).
    static let duplicateColumnCostTolerance = 1e-10

    /// `PresolveWorkspace.boundTighteningImprovement`: the smallest improvement of a column's
    /// bound that rule M1 takes, as a fraction of max(1, range) of the column's working
    /// bounds; a bound that becomes finite is taken whatever the fraction (§7.3).
    /// Protects: the passes of the presolve from tightening a bound for ever by less each
    /// time.
    static let boundTighteningImprovement = 1e-3

    // MARK: - Integer rows (M3)

    /// `PresolveWorkspace.integerRowsMaxScale`: the largest power of ten rule M3 tries to
    /// make the coefficients of a row whole (§7.3: "a power of ten up to 10⁶").
    /// Protects (an inference): the rule from a search for a scale that never ends, and a
    /// scaled coefficient from growing by more than six digits.
    static let integerRowsMaxScale = 1e6

    /// `PresolveWorkspace.integerRowsScaleStep`: the factor from one scale rule M3 tries
    /// to the next, the ten of "a power of ten" (§7.3).
    /// Protects: nothing; it is the base the specification names.
    static let integerRowsScaleStep = 10.0

    /// `PresolveWorkspace.integerRowsLargestWhole`: 2⁵³, the magnitude below which a double
    /// holds every whole number. Rule M3 takes no scaled coefficient and no quotient of a
    /// row bound of this magnitude or more.
    /// Protects: Euclid on `Int64` from a conversion that traps or reads a rounded number
    /// as the coefficient, and a floor or ceiling from a quotient that is no longer known
    /// to the unit.
    static let integerRowsLargestWhole = 9_007_199_254_740_992.0

    /// `PresolveWorkspace.integerRowsSnap`: what rule M3 adds to the quotient of a row bound
    /// over the row's divisor before the floor, and takes from it before the ceiling (§7.3,
    /// row PRE-23.3).
    /// Protects: a bound that is a multiple of the divisor, and whose quotient the division
    /// leaves just beside the whole number, from being rounded a whole step inward.
    static let integerRowsSnap = 1e-9

    // MARK: - How a side of a row of integer columns is read

    /// `SideReading.reach`: the absolute part of the reading at activities up to 2, 0.99999e-6; it is
    /// the default `Tolerances.integrality`, 1e-6, from there on.
    /// Protects: a point that is read as on a side of 1 or less from the final check of an answer,
    /// which refuses a miss of more than 0.999999e-6 there.
    static let sideReadingAtSmallSides = 0.99999e-6

    /// `SideReading.reach`: how many units of 2⁻⁵² of an activity a side beside it may be off by because
    /// it was computed: 2.
    /// Protects: a model whose side was computed from losing the points on it, at every size: one
    /// unit in the last place is 7.6e-6 at 0.57 · 10¹¹.
    static let sideReadingUnits = 2.0

    /// `SideReading.reach`: the most of a row's step that a side forgives: 0.49.
    /// Protects: a side on a whole multiple of the step from giving way to the next one, whatever its
    /// size, and one halfway between two multiples, 2⁵¹ + ½ for a step of 1, from being read as the
    /// next.
    static let sideReadingShareOfStep = 0.49

    // MARK: - Doubleton equations (§7.8, group MPR-03)

    /// `PresolveWorkspace.doubletonMaxColumn`: how many entries in other active rows the
    /// column that a doubleton equation removes may have (§7.8: "at most 4 other entries").
    /// Protects: the pass from long columns: each such entry is a row to read and to write.
    /// (The matrix gets no entry more: an entry of the column that leaves is replaced by at
    /// most one of the column that stays.)
    static let doubletonMaxColumn = 4

    /// `PresolveWorkspace.doubletonRoles(row:)`: the same for the column that leaves against
    /// the row's order, because the shorter one would let an error grow above
    /// `doubletonOrderGrowth`: 100.
    /// Protects: the pass from the cost of rows read through the overlay, each of which walks
    /// the edited columns in it: about the square of this number per substitution.
    static let doubletonLongestColumn = 100

    /// `PresolveWorkspace.doubletonIntegralRatio`: how far `a_k/a_j` and `b/a_j` may lie
    /// from whole numbers, as absolute numbers, for two integer columns of a doubleton
    /// equation to be taken as an integral pair (§7.8: "integral to 1e-9").
    /// Protects: an integer column from being written as a whole combination of another
    /// where the row does not say so. Not by itself (`D8_attained` in
    /// `verification/lean/DoubletonEquations.lean`): the test of the miss stands beside it.
    static let doubletonIntegralRatio = 1e-9

    /// `PresolveWorkspace.doubletonCoefficientRatio`: the largest ratio between the largest
    /// and the smallest coefficient of a row that the substitution of a doubleton equation
    /// writes a coefficient into, unless the row spanned as much before (§7.8: "no new
    /// coefficient differs from the old ones of its row by more than 1e8 in ratio"). A
    /// substitution that would exceed it is not made.
    /// Protects (a judgement, not proved): a row from a coefficient eight digits away from
    /// its others, which an engine's scaling and tolerances then misread.
    static let doubletonCoefficientRatio = 1e8

    /// `PresolveWorkspace.doubletonCancellationUnits`: how many rounding units (2⁻⁵³) of
    /// the product `a_rj·q` a coefficient `a_rk − a_rj·q` may have in magnitude and still be
    /// read as a cancellation, and dropped: 4. The rounding of q alone puts up to one unit
    /// of the product into the difference, and coefficients given in decimals up to two
    /// more (`0.3 − 3·0.1` is 2.8e-17, half a unit of 0.3).
    /// Protects: a row from an entry of rounding size that stands for 0, and the 1e8 limit
    /// from refusing a substitution because of it.
    static let doubletonCancellationUnits = 4.0

    /// `PresolveWorkspace.doubletonOrderGrowth`: by how much an error of the column that stays
    /// may be multiplied on its way to a column that left (the ratios multiply along a
    /// chain) while the number of entries alone decides which of two continuous columns
    /// leaves: 2, the factor within which HiGHS chooses by the number of entries
    /// (`doubletonEq` of its presolve, 1.16.1). Above it the column leaves that makes no
    /// error grow. With 1, the strict reading, the same reductions were made on 188 instances
    /// of MIPLIB (in both modes) and on the bundled ones of netlib.
    /// Protects: the columns that left from coming back outside their bounds: what an engine
    /// leaves a column off by arrives in them times the growth.
    static let doubletonOrderGrowth = 2.0

    /// `PresolveWorkspace.doubletonGrowthLimit`: up to which growth a column that stays in a
    /// row may stand for others, whatever its box: 2. An engine may leave the column outside
    /// a bound by the whole feasibility tolerance, and a column behind it then misses its own
    /// bound by the growth times that. (Its ratio test alone passes a bound by a hundredth of
    /// the tolerance at most, but 100 was measured and is too much: with a row 9e-8 beyond
    /// the bound, ratios of 3 to 100 brought columns back 2.7e-7 to 4.5e-6 outside theirs, in
    /// 1 to 7 of 260 models.) Behind a larger growth the box has to be at least 1/2 wide: the
    /// same error is then as small a part of the range of those columns.
    /// Protects: the columns that left from coming back outside their bounds: with the
    /// factors 1e6 and 1e7 they missed them by up to 0.1.
    static let doubletonGrowthLimit = 2.0

    /// `PresolveWorkspace.doubletonWorkPerEntry` and `doubletonWorkFloor`: one pass of the
    /// doubleton equations stops taking rows once it has read this many entries per stored
    /// entry of the problem, plus the floor (the form of M1's limit).
    /// Protects: the presolve from a pass that costs more than linear time on a problem
    /// made of long chains through long rows.
    static let doubletonWorkPerEntry = 20
    static let doubletonWorkFloor = 10_000

    // MARK: - Probing

    /// `PresolveWorkspace.probingWorkFactor`: what probing may cost in one run of the
    /// passes, in the propagator's units of work (stored entries visited), as a multiple of
    /// the stored entries of the problem it stands on (§7.9, §13.6).
    /// Protects: the presolve from a probing that costs more than the search it prepares;
    /// at the limit probing stops with what it has concluded.
    static let probingWorkFactor = 50

    /// `CliqueTable.mergeLimit`: how many literals `mergeEdges()` tries on one edge, the
    /// lowest first, when it grows the edge into a larger clique (§7.9).
    /// Protects: the presolve from a merge that tests every literal near an edge against
    /// every member of the clique it grows; at the limit the clique stays as far as it
    /// has grown.
    static let cliqueMergeLimit = 32

    // MARK: - The record of a solve

    /// `DefenseLog`: how many distinct defense events one solve keeps; further ones are only
    /// counted (§13.0).
    /// Protects: the record and its warnings from a defense that fires without end.
    static let defenseLogCapacity = 32

    // MARK: - Modelling

    /// `LinearExpr._indexThreshold`: the length above which an expression keeps a dictionary
    /// index of its terms.
    /// Protects (an inference): building a long expression from a cost quadratic in its
    /// length.
    static let indexThreshold = 8

    // MARK: - Audits

    /// `Presolve.snapshots`: the largest product steps × (m + n) up to which a presolve run
    /// under the `.presolve` audit keeps a snapshot of its working state per step (§13.1,
    /// DEF-01.7). Beyond it the run keeps none, and the replay of the postsolve does not run.
    /// Protects: the memory of an audited solve; a snapshot holds three numbers for every
    /// column, two for every row, a flag for each, and the objective's constant.
    static let snapshotBudget = 50_000_000
}
