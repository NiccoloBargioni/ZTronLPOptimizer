import Testing
import ZTronLPCore

// `CompiledLP.rayCheck`: whether a direction proves that a problem improves without end.
//
// What these tests read in doubles is proved over the rationals, with no tolerance, in
// `verification/lean/RayCheck.lean` (checked by `lean verification/lean/RayCheck.lean`); a test
// that reads a theorem names it. A confirmation is a test that passes. A finding is a test that fails
// on the rule as §4.1 writes it: its assertions are in a function of their own, which a repair
// of the rule leaves as it is, and its test runs them under `withKnownIssue`, which fails in
// turn once they pass. The run of the three without it is in
// `verification/implementation/handoff/redgreen-stb01/`.

@Suite struct RayCheckTests {
    static let inf = Double.infinity

    /// `min cᵀx` over `xl ≤ x ≤ xu` and `rl ≤ rows·x ≤ ru`.
    static func problem(
        c: [Double], xl: [Double], xu: [Double], rows: [[Double]] = [], rl: [Double] = [], ru: [Double] = []
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl,
            ru: ru)
    }

    /// The check of (1, `ry`) on `min −x` with x free and y in [`yl`, `yu`]: x pays, so only
    /// what y does to its bounds can fail.
    static func besideAFreeColumn(_ yl: Double, _ yu: Double, _ ry: Double) -> Double? {
        problem(c: [-1, 0], xl: [-inf, yl], xu: [inf, yu]).rayCheck([1, ry])
    }

    // MARK: - The step's check

    /// `b1_improving_ray`, `b2_wrong_sign`, `b3_zero_cost`.
    @Test func aRayAlongAnImprovingColumnHolds() {
        // min −x, x ≥ 0.
        let lp = Self.problem(c: [-1], xl: [0], xu: [Self.inf])
        #expect(lp.rayCheck([1]) == nil)
        // Backwards, the column leaves its bound by 1 and the objective rises by 1.
        #expect(lp.rayCheck([-1]) == 1)
        // With no cost nothing improves: the excess is 0, and that is not `nil`.
        let flat = Self.problem(c: [0], xl: [0], xu: [Self.inf])
        #expect(flat.rayCheck([1]) != nil)
        #expect(flat.rayCheck([1]) == 0)
    }

    // MARK: - Confirmations

    /// `recedes_scale_iff`, `dot_scale_neg_iff`: a ray and its positive multiples are one ray.
    @Test func theLengthOfTheRayDoesNotMatter() {
        // x0 ≥ 0, x1 free, x2 ≤ 5, 0 ≤ x3 ≤ 1.
        let lp = Self.problem(c: [-1, 2, 3, 7], xl: [0, -Self.inf, -Self.inf, 0], xu: [Self.inf, Self.inf, 5, 1])
        let holds = [2.0, 0.5, -1, 0]       // cᵀr = −4
        let fails = [2.0, 0.5, 1, 0]        // x2 rises by half the largest entry; cᵀr = 2, scaled 1
        #expect(lp.rayCheck(holds) == nil)
        #expect(lp.rayCheck(fails) == 1)
        // Powers of two scale without rounding: the answers are the same doubles.
        for k in [0x1p-1000, 0x1p-3, 0x1p10, 0x1p1000] {
            #expect(lp.rayCheck(holds.map { $0 * k }) == nil, "\(k)")
            #expect(lp.rayCheck(fails.map { $0 * k }) == 1, "\(k)")
        }
        // Any other factor moves the last places only.
        for k in [3.0, 0.1, 1e-300, 1e300] {
            #expect(lp.rayCheck(holds.map { $0 * k }) == nil, "\(k)")
            #expect(lp.rayCheck(fails.map { $0 * k }).map { abs($0 - 1) <= 1e-15 } == true, "\(k)")
        }
    }

    /// `keeps_bounds`, `leaves_of_lower`, `leaves_of_upper`: a bound that exists stops the ray
    /// that crosses it, by the size of its entry; a bound that is missing stops nothing.
    @Test func aRayThatLeavesABoundIsRefused() {
        let inf = Self.inf
        #expect(Self.besideAFreeColumn(0, inf, 0.25) == nil)
        #expect(Self.besideAFreeColumn(0, inf, -0.25) == 0.25)
        #expect(Self.besideAFreeColumn(-inf, 3, -0.25) == nil)
        #expect(Self.besideAFreeColumn(-inf, 3, 0.25) == 0.25)
        #expect(Self.besideAFreeColumn(0, 1, 0) == nil)
        #expect(Self.besideAFreeColumn(0, 1, 0.25) == 0.25)
        #expect(Self.besideAFreeColumn(0, 1, -0.25) == 0.25)
        #expect(Self.besideAFreeColumn(-inf, inf, 0.25) == nil)
        #expect(Self.besideAFreeColumn(-inf, inf, -0.25) == nil)
        // A free column that pays may run either way.
        #expect(Self.problem(c: [1], xl: [-inf], xu: [inf]).rayCheck([-1]) == nil)
        // The worst excess is the largest: y leaves its bound by 0.25 and z by 0.5.
        let two = Self.problem(c: [-1, 0, 0], xl: [-inf, 0, -inf], xu: [inf, inf, 0])
        #expect(two.rayCheck([4, -1, 2]) == 0.5)
    }

    /// A bound that is not the missing one is a bound: only −∞ below and +∞ above free a
    /// column.
    @Test func aBoundThatIsNotMissingIsPresent() {
        let inf = Self.inf
        #expect(Self.besideAFreeColumn(.nan, inf, -0.25) == 0.25)
        #expect(Self.besideAFreeColumn(inf, inf, -0.25) == 0.25)
        #expect(Self.besideAFreeColumn(-inf, .nan, 0.25) == 0.25)
        #expect(Self.besideAFreeColumn(-inf, -inf, 0.25) == 0.25)
    }

    /// The tolerance is on the scaled ray: an entry on the wrong side by no more than τ of the
    /// largest entry is no excess, and one beyond it is, at its own size.
    @Test func aWrongSignWithinTheToleranceIsNoExcess() {
        // The default tolerance is the dual feasibility tolerance.
        let tau = Tolerances.default.dualFeasibility
        let lp = Self.problem(c: [-1, 0], xl: [-Self.inf, 0], xu: [Self.inf, Self.inf])
        #expect(lp.rayCheck([1, -0.5 * tau]) == nil)
        #expect(lp.rayCheck([1, -2 * tau]) == 2 * tau)
        #expect(lp.rayCheck([1, -2 * tau], tolerance: 10 * tau) == nil)
        #expect(lp.rayCheck([1024, -512 * tau]) == nil)
        #expect(lp.rayCheck([1024, -2048 * tau]) == 2 * tau)
    }

    /// Review of STB-01.1, finding 4: an entry at the tolerance exactly is within it, on
    /// either side, and with no tolerance an entry of 0 crosses nothing.
    @Test func anEntryAtTheToleranceIsWithinIt() {
        let tau = Tolerances.default.dualFeasibility
        let inf = Self.inf
        #expect(Self.besideAFreeColumn(0, inf, -tau) == nil)
        #expect(Self.besideAFreeColumn(-inf, 0, tau) == nil)
        #expect(Self.besideAFreeColumn(0, 0, tau) == nil)
        #expect(Self.besideAFreeColumn(0, 0, -tau) == nil)
        for (yl, yu) in [(0, inf), (-inf, 0), (0, 0), (-3, 7)] {
            let lp = Self.problem(c: [-1, 0], xl: [-inf, yl], xu: [inf, yu])
            #expect(lp.rayCheck([1, 0], tolerance: 0) == nil, "\(yl) \(yu)")
            #expect(lp.rayCheck([1, -0.0], tolerance: 0) == nil, "\(yl) \(yu)")
        }
        #expect(Self.problem(c: [-1, 0], xl: [-inf, -inf], xu: [inf, 0]).rayCheck([1, 0.25], tolerance: 0) == 0.25)
    }

    /// Review of STB-01.1, finding 1: the objective must fall by more than τ times the size
    /// of its terms, not only by more than τ.
    @Test func theObjectiveMustFallBeyondTheSizeOfItsTerms() {
        let tau = Tolerances.default.dualFeasibility
        // Terms of size 10: a fall of 5τ is not enough, a fall of 20τ is.
        let thin = Self.problem(c: [-5, 5 - 5 * tau], xl: [0, 0], xu: [Self.inf, Self.inf])
        #expect(thin.rayCheck([1, 1]) == 0)
        let clear = Self.problem(c: [-5, 5 - 20 * tau], xl: [0, 0], xu: [Self.inf, Self.inf])
        #expect(clear.rayCheck([1, 1]) == nil)
        // Terms below 1 are measured against 1: a fall of τ/10 is not enough (finding 3: an
        // objective that falls, but not far enough, has the excess 0).
        #expect(Self.problem(c: [-tau / 10], xl: [0], xu: [Self.inf]).rayCheck([1]) == 0)
        #expect(Self.problem(c: [-10 * tau], xl: [0], xu: [Self.inf]).rayCheck([1]) == nil)
    }

    /// Review of STB-01.1, finding 2: the result is the largest excess, not the last one.
    @Test func theWorstExcessIsTheLargest() {
        // y leaves its bound by 0.5; the objective, read last, does not fall: 0.
        let lp = Self.problem(c: [0, 0], xl: [-Self.inf, 0], xu: [Self.inf, Self.inf])
        #expect(lp.rayCheck([1, -0.5]) == 0.5)
        // The other way round: y by 0.25, then the objective by 3.
        let rising = Self.problem(c: [3, 0], xl: [-Self.inf, 0], xu: [Self.inf, Self.inf])
        #expect(rising.rayCheck([1, -0.25]) == 3)
    }

    /// Review of STB-01.1, finding 5: the scaling must not lose the sign of an entry. Beside
    /// 1e10, −1e-320 scales to −1e-330, which no double holds; the entry still crosses its
    /// bound, and with no tolerance that is a failure.
    @Test func theScalingDoesNotLoseTheSignOfAnEntry() {
        let lp = Self.problem(c: [-1, 0], xl: [-Self.inf, 0], xu: [Self.inf, Self.inf])
        #expect(lp.rayCheck([1e10, -1e-320], tolerance: 0) != nil)
        #expect(lp.rayCheck([1e10, 1e-320], tolerance: 0) == nil)
        let below = Self.problem(c: [-1, 0], xl: [-Self.inf, -Self.inf], xu: [Self.inf, 0])
        #expect(below.rayCheck([1e10, 1e-320], tolerance: 0) != nil)
        // With a tolerance the entry is far within it.
        #expect(lp.rayCheck([1e10, -1e-320]) == nil)
    }

    /// Review of STB-01.1, finding 6: with no tolerance the limit of the objective is 0, also
    /// where the size of the terms is not finite.
    @Test func withoutAToleranceAnObjectiveThatFallsWithoutMeasureHolds() {
        let lp = Self.problem(c: [-1e308, -1e308], xl: [0, 0], xu: [Self.inf, Self.inf])
        #expect(lp.rayCheck([1, 1], tolerance: 0) == nil)
    }

    /// Review of STB-01.1, findings 5 and 6, the part that is a limit of the sums and stays:
    /// a demonstration, passing before and after the fixes. The objective is summed in
    /// doubles; a product that underflows or a sum that overflows refuses a true ray.
    @Test func theSumsOfTheObjectiveHaveTheLimitsOfDoubles() {
        // 1e-200 × 1e-200 is 0 in doubles: with no tolerance the fall reads as 0.
        let faint = Self.problem(c: [-1e-200, 0], xl: [0, 0], xu: [Self.inf, Self.inf])
        #expect(faint.rayCheck([1e-200, 1], tolerance: 0) != nil)
        // 3e308 is no double: the size of the terms reads as +∞ and so does the limit.
        let vast = Self.problem(c: [1e308, -1e308, -1e308], xl: [0, 0, 0], xu: [Self.inf, Self.inf, Self.inf])
        #expect(vast.rayCheck([1, 1, 1]) != nil)
        // 1e16 + 1 is 1e16 in doubles: the sum reads −0.5 where cᵀr is 0.5. With no tolerance
        // the direction passes although the objective rises; with one, the size of the terms
        // (2e16) is what the fall is measured against, and it is refused.
        let free = [Double](repeating: -Self.inf, count: 4)
        let lost = Self.problem(c: [1e16, 1, -1e16, -0.5], xl: free, xu: free.map { -$0 })
        #expect(lost.rayCheck([1, 1, 1, 1], tolerance: 0) == nil)
        #expect(lost.rayCheck([1, 1, 1, 1]) != nil)
    }

    /// `passes_zero_iff`: without a tolerance the tests are the exact conditions. A tolerance
    /// below 0 or not a number is no tolerance, and none is large enough to pass an objective
    /// that does not fall.
    @Test func withoutAToleranceTheTestsAreTheExactConditions() {
        let lp = Self.problem(c: [-1, 0], xl: [-Self.inf, 0], xu: [Self.inf, Self.inf])
        let rising = Self.problem(c: [0.5], xl: [0], xu: [Self.inf])
        for tolerance in [0, -1, -Self.inf, Double.nan] {
            #expect(lp.rayCheck([1, 0], tolerance: tolerance) == nil, "\(tolerance)")
            #expect(lp.rayCheck([1, -5e-8], tolerance: tolerance) == 5e-8, "\(tolerance)")
            // With the limit −τ·max(1, …) turned positive by τ = −1, 0.5 would pass.
            #expect(rising.rayCheck([1], tolerance: tolerance) == 0.5, "\(tolerance)")
        }
        // Any fall of the objective counts, however small.
        #expect(Self.problem(c: [-1e-300], xl: [0], xu: [Self.inf]).rayCheck([1], tolerance: 0) == nil)
        for tolerance in [1e-7, 10, Self.inf] {
            #expect(rising.rayCheck([1], tolerance: tolerance) == 0.5, "\(tolerance)")
        }
    }

    /// What is not a direction of the problem is refused outright.
    @Test func whatIsNoRayIsRefused() {
        let lp = Self.problem(c: [-1, -1], xl: [0, 0], xu: [Self.inf, Self.inf])
        #expect(lp.rayCheck([1, 1]) == nil)
        let none: [[Double]] = [[0, 0], [-0.0, 0], [1], [1, 1, 1], [], [1, .nan], [.infinity, 1], [1, -.infinity]]
        for ray in none {
            #expect(lp.rayCheck(ray) == .infinity, "\(ray)")
        }
        #expect(Self.problem(c: [], xl: [], xu: []).rayCheck([]) == .infinity)
        // An objective that is not a number proves nothing.
        #expect(Self.problem(c: [.nan], xl: [0], xu: [Self.inf]).rayCheck([1]) == .infinity)
    }

    // MARK: - The rows (STB-01.2)

    /// The check of (1, `ry`) on `min −x` with x and y free and one row that reads y alone,
    /// `l ≤ y ≤ u`: x pays and no column has a bound, so only what the row does can fail.
    static func besideARow(_ l: Double, _ u: Double, _ ry: Double, tolerance: Double? = nil) -> Double? {
        let lp = problem(c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rows: [[0, 1]], rl: [l], ru: [u])
        if let tolerance { return lp.rayCheck([1, ry], tolerance: tolerance) }
        return lp.rayCheck([1, ry])
    }

    /// `min −x − y` over x, y ≥ 0 with the row `x − y`, at most 1 or, tied, equal to 1.
    static func diagonal(tied: Bool) -> CompiledLP {
        problem(c: [-1, -1], xl: [0, 0], xu: [inf, inf], rows: [[1, -1]], rl: [tied ? 1 : -inf], ru: [1])
    }

    /// The step's check. `g1_diagonal_ray`, `g2_row_stops`, `g3_equality_rays`.
    @Test func rowsBoundTheRay() {
        // min −x − y with x − y ≤ 1 and x, y ≥ 0.
        let lp = Self.diagonal(tied: false)
        #expect(lp.rayCheck([1, 1]) == nil)
        // Along (1, 0) the row rises by 1 for each unit, and it has an upper bound.
        #expect(lp.rayCheck([1, 0]) == 1)
        // It has no lower bound: a direction along which it falls is a ray.
        #expect(lp.rayCheck([0, 1]) == nil)
        #expect(lp.rayCheck([1, 2]) == nil)

        // With the row an equality, x − y = 1, the multiples of (1, 1) pass.
        let tied = Self.diagonal(tied: true)
        for k in [1, 0.5, 3, 1e-6, 1e6, 0x1p-900, 0x1p900] {
            #expect(tied.rayCheck([k, k]) == nil, "\(k)")
        }
        // Any other direction leaves the row on one side or the other, by the difference of
        // its entries on the scaled ray.
        #expect(tied.rayCheck([1, 0]) == 1)
        #expect(tied.rayCheck([0, 1]) == 1)
        #expect(tied.rayCheck([1, 0.5]) == 0.5)
        #expect(tied.rayCheck([0.5, 1]) == 0.5)
        #expect(tied.rayCheck([4, 3]) == 0.25)
        #expect(tied.rayCheck([3, 4]) == 0.25)
        // A negative multiple keeps the row and runs the wrong way: both columns leave their
        // bounds by 1 and the objective rises by 2.
        #expect(tied.rayCheck([-1, -1]) == 2)
    }

    /// `g4_equality_within_tolerance`, `g3_equality_rays`: on the tied row a direction whose
    /// scaled entries differ by more than 2τ is refused, and with no tolerance every direction
    /// but a multiple of (1, 1) is.
    @Test func awayFromItsRayAnEqualityRefuses() {
        let tau = Tolerances.default.dualFeasibility
        let tied = Self.diagonal(tied: true)
        let apart: [[Double]] = [[1, 1 - 3 * tau], [1 - 3 * tau, 1], [1, 0.999], [0.999, 1]]
        for ray in apart {
            #expect(tied.rayCheck(ray) != nil, "\(ray)")
        }
        #expect(tied.rayCheck([1, 1], tolerance: 0) == nil)
        // The double next below 1 is the nearest a direction can come to (1, 1).
        let nearest = (1 as Double).nextDown
        let beside: [[Double]] = [[1, 1 - 1e-8], [1 - 1e-8, 1], [1, nearest], [nearest, 1]]
        for ray in beside {
            #expect(tied.rayCheck(ray, tolerance: 0) != nil, "\(ray)")
        }
    }

    /// A finding on the wording of row STB-01.2, not on the check; a demonstration, which
    /// passes with and without the rows read. The row said that with the row an equality
    /// "only multiples of (1,1) pass", and was amended during the step
    /// (`handoff/amendments/amend_stb01_rows.py`). That is so with no tolerance
    /// (`g3_equality_rays`). With one, a direction that is no multiple of (1, 1) passes while
    /// its scaled entries differ by no more than the row's tolerance
    /// (`g5_near_diagonal_passes`); the problem is unbounded all the same, along (1, 1).
    @Test func withinTheToleranceADirectionBesideTheRayPasses() {
        let tied = Self.diagonal(tied: true)
        #expect(tied.rayCheck([1, 1 - 1e-8]) == nil)
        #expect(tied.rayCheck([1 - 1e-8, 1]) == nil)
    }

    /// `row_keeps`, `row_leaves_of_lower`, `row_leaves_of_upper`: a row stops the ray on a
    /// side where it has a bound, by what the ray does to it; where the bound stands does not
    /// matter, and a side without one stops nothing.
    @Test func aRayThatLeavesARowIsRefused() {
        let inf = Self.inf
        #expect(Self.besideARow(0, inf, 0.25) == nil)
        #expect(Self.besideARow(0, inf, -0.25) == 0.25)
        #expect(Self.besideARow(-inf, 3, -0.25) == nil)
        #expect(Self.besideARow(-inf, 3, 0.25) == 0.25)
        #expect(Self.besideARow(2, 2, 0) == nil)
        #expect(Self.besideARow(2, 2, 0.25) == 0.25)
        #expect(Self.besideARow(2, 2, -0.25) == 0.25)
        #expect(Self.besideARow(-1, 1, 0.25) == 0.25)
        #expect(Self.besideARow(-1, 1, -0.25) == 0.25)
        // A row with no bound is no constraint.
        #expect(Self.besideARow(-inf, inf, 0.25) == nil)
        #expect(Self.besideARow(-inf, inf, -0.25) == nil)
    }

    /// A row bound that is not the missing one is a bound, as a column's is.
    @Test func aRowBoundThatIsNotMissingIsPresent() {
        let inf = Self.inf
        #expect(Self.besideARow(.nan, inf, -0.25) == 0.25)
        #expect(Self.besideARow(inf, inf, -0.25) == 0.25)
        #expect(Self.besideARow(-inf, .nan, 0.25) == 0.25)
        #expect(Self.besideARow(-inf, -inf, 0.25) == 0.25)
    }

    /// Each row is read with its own coefficients and its own bounds, and the result is the
    /// largest excess over the rows, wherever the row stands.
    @Test func everyRowIsReadAndTheWorstExcessIsTheLargest() {
        let inf = Self.inf
        // Along (1, 0.5, 0.25): −x + y is −0.5, y + z is 0.75, −y + 2z is 0, x + y + z is 1.75.
        let falls: (row: [Double], l: Double, u: Double) = ([-1, 1, 0], 0, inf)        // leaves by 0.5
        let rises: (row: [Double], l: Double, u: Double) = ([0, 1, 1], -inf, 7)        // leaves by 0.75
        let still: (row: [Double], l: Double, u: Double) = ([0, -1, 2], 0, 0)          // holds
        let unbound: (row: [Double], l: Double, u: Double) = ([1, 1, 1], -inf, inf)    // no constraint
        func check(_ rows: [(row: [Double], l: Double, u: Double)]) -> Double? {
            Self.problem(
                c: [-1, 0, 0], xl: [-inf, -inf, -inf], xu: [inf, inf, inf], rows: rows.map(\.row),
                rl: rows.map(\.l), ru: rows.map(\.u)
            ).rayCheck([4, 2, 1])
        }
        #expect(check([falls, rises, still, unbound]) == 0.75)
        #expect(check([rises, falls, still, unbound]) == 0.75)
        #expect(check([unbound, still, falls]) == 0.5)
        #expect(check([still, unbound]) == nil)
        #expect(check([unbound, still]) == nil)
    }

    /// The columns, the rows and the objective are one list of tests: the result is the
    /// largest excess among them.
    @Test func theWorstExcessCountsColumnsRowsAndTheObjective() {
        let inf = Self.inf
        // x free, y ≥ 0, and the row x ≤ 5.
        func check(cost: Double, _ ray: [Double]) -> Double? {
            Self.problem(c: [cost, 0], xl: [-inf, 0], xu: [inf, inf], rows: [[1, 0]], rl: [-inf], ru: [5])
                .rayCheck(ray)
        }
        // The row leaves by 1, the column by 0.5, the objective does not fall: 0.
        #expect(check(cost: 0, [1, -0.5]) == 1)
        // The column leaves by 1, the row by 0.25.
        #expect(check(cost: 0, [0.25, -1]) == 1)
        #expect(check(cost: 0, [0.25, -0.5]) == 1)
        // The objective rises by 3.
        #expect(check(cost: 3, [1, -0.5]) == 3)
        // The row alone.
        #expect(check(cost: -1, [1, 0]) == 1)
    }

    /// The row's tolerance is τ·s_i with s_i = max(1, Σ |a_ij·r_j|) on the scaled ray: what a
    /// row does within it is no excess, and beyond it the excess is the whole amount
    /// (`row_excess_lower`, `row_excess_upper`: an excess of a row is always above τ).
    @Test func aRowWithinItsToleranceIsNoExcess() {
        let tau = Tolerances.default.dualFeasibility
        let inf = Self.inf
        // Terms below 1 are measured against 1.
        #expect(Self.besideARow(0, inf, -0.5 * tau) == nil)
        #expect(Self.besideARow(0, inf, -2 * tau) == 2 * tau)
        #expect(Self.besideARow(-inf, 0, 0.5 * tau) == nil)
        #expect(Self.besideARow(-inf, 0, 2 * tau) == 2 * tau)
        // At the tolerance exactly a row is within it, on either side.
        #expect(Self.besideARow(0, inf, -tau) == nil)
        #expect(Self.besideARow(-inf, 0, tau) == nil)
        #expect(Self.besideARow(0, 0, tau) == nil)
        #expect(Self.besideARow(0, 0, -tau) == nil)
        // The tolerance is the caller's.
        #expect(Self.besideARow(0, inf, -2 * tau, tolerance: 10 * tau) == nil)
        #expect(Self.besideARow(0, inf, -0.5 * tau, tolerance: 0.1 * tau) == 0.5 * tau)
        #expect(Self.besideARow(0, 0, 0.25, tolerance: 0.5) == nil)

        // Terms of size 10 along (1, 1): a rise of 5τ is within τ·10, a rise of 20τ is not.
        let free = [-inf, -inf]
        func rising(by rise: Double) -> Double? {
            Self.problem(c: [-1, 0], xl: free, xu: [inf, inf], rows: [[5, -(5 - rise)]], rl: [-inf], ru: [0])
                .rayCheck([1, 1])
        }
        #expect(rising(by: 5 * tau) == nil)
        // The size is the sum of the terms, 10, not the largest of them, 5.
        #expect(rising(by: 8 * tau) == nil)
        #expect(rising(by: 20 * tau).map { abs($0 - 20 * tau) <= 1e-15 } == true)
        // The same for a fall against a lower bound.
        func falling(by fall: Double) -> Double? {
            Self.problem(c: [-1, 0], xl: free, xu: [inf, inf], rows: [[-5, 5 - fall]], rl: [0], ru: [inf])
                .rayCheck([1, 1])
        }
        #expect(falling(by: 5 * tau) == nil)
        #expect(falling(by: 8 * tau) == nil)
        #expect(falling(by: 20 * tau).map { abs($0 - 20 * tau) <= 1e-15 } == true)
    }

    /// `rowPasses_zero_iff`: without a tolerance a row is its exact condition; a tolerance
    /// below 0 or not a number is no tolerance for the rows either.
    @Test func withoutAToleranceARowIsItsExactCondition() {
        let inf = Self.inf
        for tolerance in [0, -1, -inf, Double.nan] {
            #expect(Self.besideARow(0, inf, 0, tolerance: tolerance) == nil, "\(tolerance)")
            #expect(Self.besideARow(0, 0, -0.0, tolerance: tolerance) == nil, "\(tolerance)")
            #expect(Self.besideARow(0, inf, 0.25, tolerance: tolerance) == nil, "\(tolerance)")
            #expect(Self.besideARow(0, inf, -5e-8, tolerance: tolerance) == 5e-8, "\(tolerance)")
            #expect(Self.besideARow(-inf, 0, 5e-8, tolerance: tolerance) == 5e-8, "\(tolerance)")
            #expect(Self.besideARow(0, 0, 1e-300, tolerance: tolerance) == 1e-300, "\(tolerance)")
        }
        // The direction of finding F3 is refused once there is no tolerance: its row falls by
        // 5e-8 for each unit of x.
        let lp = Self.problem(c: [-1, 1e8], xl: [0, 0], xu: [inf, inf], rows: [[-5e-8, 1]], rl: [0], ru: [inf])
        #expect(lp.rayCheck([1, 0], tolerance: 0) == 5e-8)
    }

    /// `rowRecedes_scale_iff`: the rows read the ray scaled to a largest entry of 1, as the
    /// columns do, so a ray and its positive multiples get one answer.
    @Test func theLengthOfTheRayDoesNotMatterToTheRows() {
        let lp = Self.diagonal(tied: false)
        // Powers of two scale without rounding: the answers are the same doubles.
        for k in [0x1p-1000, 0x1p-3, 0x1p10, 0x1p1000] {
            #expect(lp.rayCheck([k, k]) == nil, "\(k)")
            #expect(lp.rayCheck([4 * k, 3 * k]) == 0.25, "\(k)")
        }
        // Any other factor moves the last places only.
        for k in [3.0, 0.1, 1e-300, 1e300] {
            #expect(lp.rayCheck([k, k]) == nil, "\(k)")
            #expect(lp.rayCheck([4 * k, 3 * k]).map { abs($0 - 0.25) <= 1e-15 } == true, "\(k)")
        }
    }

    /// `rowPasses_of_rowRecedes` says that a row never refuses an exact ray; in doubles that
    /// holds as far as the row's sums can be read. A demonstration of where it ends.
    @Test func theSumsOfARowHaveTheLimitsOfDoubles() {
        let inf = Self.inf
        // The terms 1, 2⁻⁶⁰, −1, −2⁻⁶⁰ cancel exactly: (1, 1, 1, 1) keeps the row at 0. Added in
        // that order in doubles, 1 + 2⁻⁶⁰ is 1 and the sum comes out as −2⁻⁶⁰ (review of
        // STB-01.2, finding 5: the decimals 0.1, 0.2 and −0.3 stood here, and as doubles they
        // do not cancel). Within the tolerance the row holds; with none the rounding of the
        // sum is all there is, and an exact ray is refused.
        let free4 = [Double](repeating: -inf, count: 4)
        let cancelling = Self.problem(
            c: [-1, 0, 0, 0], xl: free4, xu: free4.map { -$0 }, rows: [[1, 0x1p-60, -1, -0x1p-60]], rl: [0], ru: [0])
        #expect(1 + 0x1p-60 == 1)
        #expect(cancelling.rayCheck([1, 1, 1, 1]) == nil)
        #expect(cancelling.rayCheck([1, 1, 1, 1], tolerance: 0) == 0x1p-60)
        // 2e308 is no double. The row 1e308·x + 1e308·y ≤ 1 stops (1, 1), and is refused.
        func vast(_ l: Double, _ u: Double, tolerance: Double) -> Double? {
            Self.problem(c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rows: [[1e308, 1e308]], rl: [l], ru: [u])
                .rayCheck([1, 1], tolerance: tolerance)
        }
        let tau = Tolerances.default.dualFeasibility
        #expect(vast(-inf, 1, tolerance: tau) == inf)
        #expect(vast(-inf, 1, tolerance: 0) == inf)
        // As ≥ 0 the row lets (1, 1) through. With no tolerance the sign of the sum is
        // enough; with one, the size of the terms is what the sum is measured against, and a
        // size that is not finite measures nothing: the ray is refused.
        #expect(vast(0, inf, tolerance: 0) == nil)
        #expect(vast(0, inf, tolerance: tau) == inf)
        // Without a bound the same row is no constraint, whatever its numbers.
        #expect(vast(-inf, inf, tolerance: tau) == nil)
        // A coefficient that is not a number proves nothing, at any tolerance.
        for tolerance in [tau, 0] {
            let lp = Self.problem(
                c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rows: [[.nan, 1]], rl: [0], ru: [inf])
            #expect(lp.rayCheck([1, 1], tolerance: tolerance) == inf, "\(tolerance)")
        }
    }

    // MARK: - Review of STB-01.2

    /// Finding 1: the length of the ray does not matter, down to the smallest doubles. In
    /// units of 2⁻¹⁰⁷⁴ the ray (6e6, −1) scales to (1, −1/6e6): y crosses its bound by 1.67e-7,
    /// more than τ. τ times the largest entry is 0.6 of a unit there, which no double holds.
    @Test func aRayOfTheSmallestDoublesIsReadAsAnyOther() {
        let inf = Self.inf
        let unit = Double.leastNonzeroMagnitude
        let below = Self.problem(c: [-1, 0], xl: [-inf, 0], xu: [inf, inf])
        #expect(below.rayCheck([6e6, -1]) == 1 / 6e6)
        #expect(below.rayCheck([6e6 * unit, -unit]) == 1 / 6e6)
        let above = Self.problem(c: [-1, 0], xl: [-inf, -inf], xu: [inf, 0])
        #expect(above.rayCheck([6e6, 1]) == 1 / 6e6)
        #expect(above.rayCheck([6e6 * unit, unit]) == 1 / 6e6)
        // An entry within the tolerance, 5e-8, is within it at that length as well.
        #expect(below.rayCheck([2e7, -1]) == nil)
        #expect(below.rayCheck([2e7 * unit, -unit]) == nil)
    }

    /// Finding 2: the limits are τ and not a multiple of it. The next double beyond the
    /// tolerance fails a row and a column on either side, and is the least fall of the
    /// objective that counts.
    @Test func theNextDoubleBeyondTheToleranceIsBeyondIt() {
        let inf = Self.inf
        let tau = Tolerances.default.dualFeasibility
        let beyond = tau.nextUp
        #expect(Self.besideARow(0, inf, -beyond) == beyond)
        #expect(Self.besideARow(-inf, 0, beyond) == beyond)
        #expect(Self.besideAFreeColumn(0, inf, -beyond) == beyond)
        #expect(Self.besideAFreeColumn(-inf, 0, beyond) == beyond)
        // A fall of τ is not more than τ; the excess of an objective that falls is 0.
        #expect(Self.problem(c: [-tau], xl: [0], xu: [inf]).rayCheck([1]) == 0)
        #expect(Self.problem(c: [-beyond], xl: [0], xu: [inf]).rayCheck([1]) == nil)
    }

    /// Finding 3: what cannot be measured is the size of a row's terms, whatever its sum.
    /// 1e308 − 1e308 + 1e308 is 1e308, a double, and the size of those terms, 3e308, is none:
    /// the row, at most 0, is refused as one that cannot be measured.
    @Test func aRowIsMeasuredByTheSizeOfItsTermsNotByItsSum() {
        let inf = Self.inf
        let lp = Self.problem(
            c: [-1, 0, 0], xl: [-inf, -inf, -inf], xu: [inf, inf, inf], rows: [[1e308, -1e308, 1e308]], rl: [-inf],
            ru: [0])
        #expect(lp.rayCheck([1, 1, 1]) == inf)
        // With no tolerance the sum is read as it is: the row rises by 1e308.
        #expect(lp.rayCheck([1, 1, 1], tolerance: 0) == 1e308)
    }

    /// Finding 4: a sum that is not a number fails on each side that has a bound, with a
    /// tolerance and with none.
    @Test func aSumThatIsNotANumberFailsOnEitherSide() {
        let inf = Self.inf
        let sides: [(l: Double, u: Double)] = [(0, inf), (-inf, 0), (0, 0)]
        for side in sides {
            let lp = Self.problem(
                c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rows: [[.nan, 1]], rl: [side.l], ru: [side.u])
            for tolerance in [Tolerances.default.dualFeasibility, 0] {
                #expect(lp.rayCheck([1, 1], tolerance: tolerance) == inf, "\(side) \(tolerance)")
            }
        }
    }

    /// Finding 6, a limit that stays: a demonstration. The sums are taken on the scaled ray,
    /// and an entry can be too small beside the largest for any double to hold it scaled.
    @Test func aScaledEntryThatUnderflowsReadsAsNothing() {
        let inf = Self.inf
        // Beside 1e300, 1e-30 scales to 1e-330. The row 1e308·y ≤ 0 rises by 1e-22 on the
        // scaled ray, which is a double: with no tolerance the conditions of §4.1 refuse the
        // direction, and the row reads no rise at all.
        let row = Self.problem(c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rows: [[0, 1e308]], rl: [-inf], ru: [0])
        #expect(row.rayCheck([1e300, 1e-30], tolerance: 0) == nil)
        // A column is read as given with no tolerance, so the crossing is seen; its excess is
        // taken on the scaled ray and reads 0. A result of 0 is not always the objective's.
        let column = Self.problem(c: [-1, 0], xl: [-inf, 0], xu: [inf, inf])
        #expect(column.rayCheck([1e10, -1e-320], tolerance: 0) == 0)
        // With a tolerance both are far within it.
        #expect(row.rayCheck([1e300, 1e-30]) == nil)
        #expect(column.rayCheck([1e10, -1e-320]) == nil)
    }

    /// Finding 9, what the check assumes of the matrix: a demonstration. Each position is
    /// stored once, as `fromTriplets` leaves it. Stored twice, its entries are added in the
    /// row's sum and counted one by one in the size of its terms.
    @Test func aPositionStoredTwiceCountsTwiceInTheSizeOfItsRow() {
        let inf = Self.inf
        // The row is y ≥ 0, and along (1, −1e-3) it falls by 1e-3.
        let once = Self.problem(c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rows: [[0, 1]], rl: [0], ru: [inf])
        #expect(once.rayCheck([1, -1e-3]) == 1e-3)
        // The same row as (1e6 − 1e6)·x + y ≥ 0, the two coefficients of x stored apart: the
        // size of the terms reads 2e6 and the limit 0.2.
        let twice = CompiledLP(
            a: SparseCSC(rows: 1, cols: 2, colStart: [0, 2, 3], rowIndex: [0, 0, 0], values: [1e6, -1e6, 1]),
            c: [-1, 0], xl: [-inf, -inf], xu: [inf, inf], rl: [0], ru: [inf])
        #expect(twice.rayCheck([1, -1e-3]) == nil)
    }

    // MARK: - Findings: red on the rule as §4.1 writes it

    /// F1, `c3_incomplete`: a true ray is refused.
    ///
    /// `min −1e-5·x` over x, y ≥ 0 is unbounded, and (1, 1000) is an exact ray of it: the
    /// objective falls by 1e-5 for each unit of x, a hundred tolerances. Scaled to a largest
    /// entry of 1 the fall is 1e-8, and the objective test asks for more than
    /// τ·max(1, Σ |c_j·r_j|) = 1e-7.
    static func aTrueRayHolds() {
        let lp = problem(c: [-1e-5, 0], xl: [0, 0], xu: [inf, inf])
        // The same problem and the same fall, with y left where it is: this one passes.
        #expect(lp.rayCheck([1, 0]) == nil)
        #expect(lp.rayCheck([1, 1000]) == nil)
    }

    /// F2, `c2_unsound`: a direction that is no ray passes.
    ///
    /// `min 1e8·y` over y ≥ 0 with x free has the optimum 0. Along (1, −1e-7) y falls, within
    /// the column tolerance, and that fall is all the objective gains: 1e8 × −1e-7 = −10,
    /// against a limit of −τ·max(1, 10) = −1e-6.
    static func aDirectionThatGainsOnlyByCrossingABoundIsRefused() {
        let lp = problem(c: [0, 1e8], xl: [-inf, 0], xu: [inf, inf])
        #expect(lp.rayCheck([1, -1e-7]) != nil)
        // Not a matter of meeting the limit exactly: half the tolerance passes as well.
        #expect(lp.rayCheck([1, -5e-8]) != nil)
    }

    /// F3, `e1_row_unsound`: a direction that a row stops passes.
    ///
    /// `min −x + 1e8·y` with `y ≥ 5e-8·x` and x, y ≥ 0: the objective is at least 4x, so the
    /// optimum is 0. Along (1, 0) the row falls by 5e-8 and the objective by 1. The rows are
    /// read since STB-01.2 and the direction passes all the same, as the whole rule of §4.1
    /// has it: the row's limit is τ·max(1, Σ |a_ij·r_j|) = 1e-7 (`PassesAll` in the theorem).
    /// With no tolerance the row refuses it (`withoutAToleranceARowIsItsExactCondition`).
    static func aDirectionThatARowStopsIsRefused() {
        let lp = problem(c: [-1, 1e8], xl: [0, 0], xu: [inf, inf], rows: [[-5e-8, 1]], rl: [0], ru: [inf])
        #expect(lp.rayCheck([1, 0]) != nil)
    }

    @Test func findingF1ATrueRayIsRefused() {
        withKnownIssue("STB-01 finding F1 (c3_incomplete): the objective test of §4.1 refuses an exact ray") {
            Self.aTrueRayHolds()
        }
    }

    @Test func findingF2ADirectionThatGainsOnlyByCrossingABoundPasses() {
        withKnownIssue("STB-01 finding F2 (c2_unsound): §4.1 passes a direction that gains only by crossing a bound") {
            Self.aDirectionThatGainsOnlyByCrossingABoundIsRefused()
        }
    }

    @Test func findingF3ADirectionThatARowStopsPasses() {
        withKnownIssue("STB-01 finding F3 (e1_row_unsound): §4.1 passes a direction that a row stops") {
            Self.aDirectionThatARowStopsIsRefused()
        }
    }
}
