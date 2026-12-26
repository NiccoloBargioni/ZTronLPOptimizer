import Testing
import ZTronLPCore
import ZTronLPTestSupport

// `CompiledLP.dualBound(y:tolerance:)`: a lower bound on a problem's minimum, from one
// multiplier per row (specification v0.2 §4.4).
//
// What these tests read in doubles is proved over the rationals, with no tolerance, in
// `verification/lean/DualBound.lean` (checked by `lean verification/lean/DualBound.lean`); a
// test that reads a theorem names it. A confirmation is a test that passes. A finding is a
// test that fails on the rule as §4.4 writes it: its assertions are in a function of their own,
// which a repair of the rule leaves as it is, and its test runs them under `withKnownIssue`,
// which fails in turn once they pass. Three tests under
// "Rounding" were red on the function as row STB-03.1 first worded it, sums compensated and
// products rounded: `aRoundedProductInAReducedCostDoesNotMoveTheBound`,
// `aRoundedProductInATermDoesNotMoveTheBound` and `aReducedCostIsUsedWithAllItCarries`. That
// function and its run are in `verification/implementation/handoff/redgreen-stb03/`, with the
// runs of the review's tests before its fixes and of finding B1 without its wrapper.

@Suite struct DualBoundTests {
    static let inf = Double.infinity

    /// `min cᵀx + c0` over `xl ≤ x ≤ xu` and `rl ≤ rows·x ≤ ru`.
    static func problem(
        c: [Double], c0: Double = 0, xl: [Double], xu: [Double], rows: [[Double]] = [], rl: [Double] = [],
        ru: [Double] = [], sense: ObjectiveSense = .minimize, integerColumns: [Int32] = []
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, c0: c0, sense: sense,
            xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integerColumns)
    }

    /// `min x0 + x1 + c0` with `x0 + x1 ≥ 1` and 0 ≤ x0, x1 ≤ 3: the minimum is 1 + c0
    /// (`e1_small`).
    static func small(c0: Double = 0) -> CompiledLP {
        problem(c: [1, 1], c0: c0, xl: [0, 0], xu: [3, 3], rows: [[1, 1]], rl: [1], ru: [inf])
    }

    // MARK: - The step's check

    /// How far from the optimal multipliers the second ten draws of `weakDualityHolds` go.
    static let reaches = [1e-1, 1e-2, 1e-3, 1e-4, 1e-5, 1e-6, 1e-7, 1e-8, 1e-9, 1e-10]

    /// The instance with every missing bound closed at a distance from the known point.
    ///
    /// A bound that is closed only takes points away, so the minimum cannot fall; the known
    /// point stays feasible, so it cannot rise above that point's objective. The point also
    /// stays in complementary slackness with the known multipliers, which lean on no bound
    /// that was missing, so they still attain the minimum (`cs_extends`,
    /// `tight_after_closing`). The generator sets the row bounds from `A·x` as doubles add it:
    /// the point is feasible to a rounding of its activities, far inside the test's 1e-9.
    static func closed(_ instance: ConstructedInstance, using rng: inout SeededGenerator) -> CompiledLP {
        let lp = instance.lp
        let activity = lp.rowActivity(instance.primal)
        var (xl, xu, rl, ru) = (lp.xl, lp.xu, lp.rl, lp.ru)
        for j in 0..<lp.n {
            if xl[j] == -inf { xl[j] = instance.primal[j] - rng.uniform(in: 1...5) }
            if xu[j] == inf { xu[j] = instance.primal[j] + rng.uniform(in: 1...5) }
        }
        for i in 0..<lp.m {
            if rl[i] == -inf { rl[i] = activity[i] - rng.uniform(in: 1...5) }
            if ru[i] == inf { ru[i] = activity[i] + rng.uniform(in: 1...5) }
        }
        return lp.withColumnBounds(xl: xl, xu: xu).withRowBounds(rl: rl, ru: ru)
    }

    /// `weak_duality`, `tight_of_cs`, `dualBound_formula`: on 50 constructed problems whose
    /// bounds are all finite, every y gives a bound, no bound is above the minimum, and the
    /// optimal multipliers give the minimum itself.
    @Test func weakDualityHolds() throws {
        var rng = SeededGenerator(seed: 0x57B0_3001)
        let suite = InstanceGenerator.constructedSuite(count: 50, seed: 0x57B0_3002)
        #expect(suite.count == 50)
        var kinds = Set<String>()
        for (k, instance) in suite.enumerated() {
            let lp = Self.closed(instance, using: &rng)
            let everyBoundIsFinite = (lp.xl + lp.xu + lp.rl + lp.ru).allSatisfy { $0.isFinite }
            #expect(everyBoundIsFinite, "problem \(k)")
            // The generator reports its optimum in the model's own sense.
            let optimum = lp.sense == .maximize ? -instance.objective : instance.objective
            let slack = 1e-9 * (1 + abs(optimum))

            let tight = try #require(lp.dualBound(y: instance.dual), "problem \(k)")
            #expect(abs(tight.bound - optimum) <= 1e-9, "problem \(k): \(tight.bound) against \(optimum)")
            #expect(tight.droppedMultipliers == 0, "problem \(k)")
            // With every bound present no tolerance has anything to decide.
            for tolerance in [0, 1e-3, -1, Self.inf, .nan] {
                let other = lp.dualBound(y: instance.dual, tolerance: tolerance)
                #expect(other?.bound == tight.bound && other?.droppedMultipliers == 0, "problem \(k), \(tolerance)")
            }

            for draw in 0..<20 {
                // Ten anywhere, a third of their entries exactly zero; ten around the optimal
                // ones, ever closer, where a bound is nearly the minimum and has the least
                // room to be wrong.
                let y: [Double]
                if draw < 10 {
                    y = (0..<lp.m).map { _ in rng.chance(1.0 / 3) ? 0 : rng.uniform(in: -4...4) }
                } else {
                    let reach = Self.reaches[draw - 10]
                    y = instance.dual.map { $0 + rng.uniform(in: -reach...reach) }
                }
                let result = try #require(lp.dualBound(y: y), "problem \(k), draw \(draw)")
                #expect(result.bound <= optimum + slack, "problem \(k), draw \(draw): \(result.bound) above \(optimum)")
                #expect(result.droppedMultipliers == 0, "problem \(k), draw \(draw)")
                kinds.insert(result.bound < optimum - 1 ? "far" : (result.bound > optimum - 1e-6 ? "near" : "between"))
            }
        }
        // The bounds met were of every kind: far below the minimum, and within 1e-6 of it.
        #expect(kinds == ["far", "between", "near"])
    }

    /// Review finding 5, a demonstration: a point that is feasible bounds the minimum from
    /// above and says nothing from below. Only the multipliers do that.
    @Test func aFeasiblePointAloneBoundsTheMinimumFromAboveOnly() {
        // min x over [0, 5]: the point 3 is feasible, and the minimum is 3 below its objective.
        let lp = Self.problem(c: [1], xl: [0], xu: [5])
        let violation = lp.maxViolation(at: [3])
        #expect(violation.bounds == 0 && violation.rows == 0)
        #expect(lp.internalObjective(at: [3]) == 3)
        #expect(lp.dualBound(y: [])?.bound == 0)
    }

    /// `boundWith_unsound`, a demonstration with the numbers of §4.4: the bound is made from
    /// the multipliers, and a reduced cost that some solve returned is no substitute for
    /// them. `min x` over [1e6, 2e6] is 1e6, and so is the bound. A reduced cost of
    /// 1 + 1e-7 in place of 1 is the reduced cost of another problem, with that cost, and
    /// the bound it gives is that problem's: 0.1 above the minimum of this one.
    @Test func aReducedCostThatIsOffMovesTheBound() throws {
        let lp = Self.problem(c: [1], xl: [1e6], xu: [2e6])
        #expect(lp.dualBound(y: [])?.bound == 1e6)
        let other = try #require(Self.problem(c: [1 + 1e-7], xl: [1e6], xu: [2e6]).dualBound(y: [])?.bound)
        #expect(other > 1e6 && abs(other - 1_000_000.1) <= 1e-9, "\(other)")
    }

    // MARK: - Confirmations

    /// `e1_small`, `e2_constant`: the bound of a problem small enough to do by hand.
    @Test func theBoundOfASmallProblem() {
        let lp = Self.small()
        // y = 1: the row gives 1·1, both reduced costs are 0. The minimum itself.
        #expect(lp.dualBound(y: [1])?.bound == 1)
        // y = 0: the reduced costs are the costs, 1 and 1, at the lower bounds 0 and 0.
        #expect(lp.dualBound(y: [0])?.bound == 0)
        // y = 2: the row gives 2, the reduced costs are −1 and −1 at the upper bounds 3 and 3.
        #expect(lp.dualBound(y: [2])?.bound == -4)
        // The constant of the objective is part of the bound.
        #expect(Self.small(c0: 5).dualBound(y: [1])?.bound == 6)
        #expect(Self.small(c0: -2.5).dualBound(y: [0])?.bound == -2.5)
    }

    /// `term`, `dualBound_formula`: a positive multiplier leans on the lower bound, a negative
    /// one on the upper bound, for rows and for columns.
    @Test func eachMultiplierLeansOnItsOwnSide() {
        // No row: the reduced cost is the cost. min 2x over [3, 5] is 6, min −2x is −10.
        #expect(Self.problem(c: [2], xl: [3], xu: [5]).dualBound(y: [])?.bound == 6)
        #expect(Self.problem(c: [-2], xl: [3], xu: [5]).dualBound(y: [])?.bound == -10)
        // One row, 2 ≤ x ≤ 7, and a multiplier that leaves no reduced cost: min x is 2 with
        // y = 1, min −x is −7 with y = −1.
        let rising = Self.problem(c: [1], xl: [0], xu: [10], rows: [[1]], rl: [2], ru: [7])
        #expect(rising.dualBound(y: [1])?.bound == 2)
        let falling = Self.problem(c: [-1], xl: [0], xu: [10], rows: [[1]], rl: [2], ru: [7])
        #expect(falling.dualBound(y: [-1])?.bound == -7)
        // The same two with the reduced cost on the column: y = 0.
        #expect(rising.dualBound(y: [0])?.bound == 0)
        #expect(falling.dualBound(y: [0])?.bound == -10)
    }

    /// `dualBound_none_iff`, `e1_small`: a multiplier that leans on a bound the problem does
    /// not have gives no bound, on each of the four sides; with the bound present it gives one.
    @Test func aNeededBoundThatIsMissingGivesNoBound() {
        let inf = Self.inf
        // The row of the small problem has no upper bound: a negative multiplier needs it.
        #expect(Self.small().dualBound(y: [-1]) == nil)
        func row(_ l: Double, _ u: Double, y: Double) -> Double? {
            // The cost y leaves no reduced cost, so only the row is asked for a bound.
            Self.problem(c: [y], xl: [0], xu: [10], rows: [[1]], rl: [l], ru: [u]).dualBound(y: [y])?.bound
        }
        #expect(row(-inf, 7, y: 1) == nil)
        #expect(row(2, 7, y: 1) == 2)
        #expect(row(2, inf, y: 1) == 2)
        #expect(row(2, inf, y: -1) == nil)
        #expect(row(2, 7, y: -1) == -7)
        #expect(row(-inf, 7, y: -1) == -7)
        func column(_ l: Double, _ u: Double, cost: Double) -> Double? {
            Self.problem(c: [cost], xl: [l], xu: [u]).dualBound(y: [])?.bound
        }
        #expect(column(-inf, 5, cost: 2) == nil)
        #expect(column(3, 5, cost: 2) == 6)
        #expect(column(3, inf, cost: 2) == 6)
        #expect(column(3, inf, cost: -2) == nil)
        #expect(column(3, 5, cost: -2) == -10)
        #expect(column(-inf, 5, cost: -2) == -10)
    }

    /// A bound that is not a finite number is no bound to lean on, whichever way it fails to
    /// be one.
    @Test func aBoundThatIsNotFiniteIsMissing() {
        let inf = Self.inf
        for missing in [inf, -inf, Double.nan] {
            #expect(Self.problem(c: [2], xl: [missing], xu: [5]).dualBound(y: []) == nil, "\(missing)")
            #expect(Self.problem(c: [-2], xl: [3], xu: [missing]).dualBound(y: []) == nil, "\(missing)")
            let lower = Self.problem(c: [1], xl: [0], xu: [10], rows: [[1]], rl: [missing], ru: [7])
            #expect(lower.dualBound(y: [1]) == nil, "\(missing)")
            let upper = Self.problem(c: [-1], xl: [0], xu: [10], rows: [[1]], rl: [2], ru: [missing])
            #expect(upper.dualBound(y: [-1]) == nil, "\(missing)")
        }
    }

    /// `e3_zero_needs_no_bound`, the third case of `term`: a multiplier of zero needs no
    /// bound, so a free column without a reduced cost and a free row without a multiplier
    /// stand in no bound's way.
    @Test func aZeroMultiplierNeedsNoBound() {
        let inf = Self.inf
        // One free column, no row: with no cost the bound is the constant; with a cost, none.
        #expect(Self.problem(c: [0], c0: 7, xl: [-inf], xu: [inf]).dualBound(y: [])?.bound == 7)
        #expect(Self.problem(c: [1], c0: 7, xl: [-inf], xu: [inf]).dualBound(y: []) == nil)
        // A reduced cost that is zero because the multipliers pay the whole cost: 6 − 2·3.
        let paid = Self.problem(c: [6], xl: [-inf], xu: [inf], rows: [[2]], rl: [4], ru: [inf])
        #expect(paid.dualBound(y: [3])?.bound == 12)
        // A row with no bound at all and no multiplier, and a negative zero for one.
        let free = Self.problem(c: [2], xl: [3], xu: [5], rows: [[1]], rl: [-inf], ru: [inf])
        #expect(free.dualBound(y: [0])?.bound == 6)
        #expect(free.dualBound(y: [-0.0])?.bound == 6)
    }

    /// `dualBound_formula`, `dualBound_none_iff`: on whole numbers, where doubles add and
    /// multiply without rounding, the function is the formula of §4.4, written here as the
    /// specification writes it and over the rows of a dense matrix.
    @Test func onWholeNumbersTheBoundIsTheFormula() {
        let inf = Self.inf
        /// `Σ (y⁺·rl − y⁻·ru) + Σ (d⁺·xl − d⁻·xu) + c0`, `nil` where a term needs a bound that
        /// is missing.
        func formula(
            c: [Double], c0: Double, xl: [Double], xu: [Double], rows: [[Double]], rl: [Double], ru: [Double],
            y: [Double]
        ) -> Double? {
            var total = c0
            for i in rows.indices {
                let (plus, minus) = (max(y[i], 0), max(-y[i], 0))
                if plus > 0 {
                    guard rl[i].isFinite else { return nil }
                    total += plus * rl[i]
                }
                if minus > 0 {
                    guard ru[i].isFinite else { return nil }
                    total -= minus * ru[i]
                }
            }
            for j in c.indices {
                var d = c[j]
                for i in rows.indices { d -= rows[i][j] * y[i] }
                let (plus, minus) = (max(d, 0), max(-d, 0))
                if plus > 0 {
                    guard xl[j].isFinite else { return nil }
                    total += plus * xl[j]
                }
                if minus > 0 {
                    guard xu[j].isFinite else { return nil }
                    total -= minus * xu[j]
                }
            }
            return total
        }
        var rng = SeededGenerator(seed: 0x57B0_3003)
        func whole(_ range: ClosedRange<Int>) -> Double { Double(rng.integer(in: range)) }
        var bounds = 0
        var refusals = 0
        for trial in 0..<400 {
            let m = rng.integer(in: 0...4)
            let n = rng.integer(in: 0...5)
            let rows = (0..<m).map { _ in (0..<n).map { _ in rng.chance(0.6) ? whole(-4...4) : 0 } }
            let c = (0..<n).map { _ in whole(-5...5) }
            let c0 = whole(-9...9)
            let xl = (0..<n).map { _ in rng.chance(0.15) ? -inf : whole(-6...0) }
            let xu = (0..<n).map { _ in rng.chance(0.15) ? inf : whole(0...6) }
            let rl = (0..<m).map { _ in rng.chance(0.15) ? -inf : whole(-8...0) }
            let ru = (0..<m).map { _ in rng.chance(0.15) ? inf : whole(0...8) }
            let y = (0..<m).map { _ in rng.chance(0.3) ? 0 : whole(-3...3) }
            let lp = Self.problem(c: c, c0: c0, xl: xl, xu: xu, rows: rows, rl: rl, ru: ru)
            let expected = formula(c: c, c0: c0, xl: xl, xu: xu, rows: rows, rl: rl, ru: ru, y: y)
            let result = lp.dualBound(y: y)
            #expect(result?.bound == expected, "trial \(trial)")
            if let result {
                #expect(result.droppedMultipliers == 0, "trial \(trial)")
                bounds += 1
            } else {
                refusals += 1
            }
        }
        // Both answers were met often enough to mean something.
        #expect(bounds >= 100 && refusals >= 100, "\(bounds) bounds, \(refusals) refusals")
    }

    /// The bound is of the minimization form the problem is stored in: for a model that
    /// maximizes, reported in its own sense it is an upper bound on the maximum.
    @Test func aMaximizationIsBoundedInItsMinimizationForm() {
        // max 2x over [3, 5], stored as min −2x: the maximum is 10.
        let lp = Self.problem(c: [-2], xl: [3], xu: [5], sense: .maximize)
        let bound = lp.dualBound(y: [])?.bound
        #expect(bound == -10)
        #expect(bound.map(lp.reportedObjective) == 10)
    }

    /// Integrality is not read: the bound is the relaxation's, and holds for the integer
    /// problem because its points are among the relaxation's (`weak_duality` asks nothing of
    /// a point but that it is feasible).
    @Test func integralityIsNotRead() {
        // min x over the integers of [0.5, 1.5] is 1; the bound is the relaxation's 0.5.
        let lp = Self.problem(c: [1], xl: [0.5], xu: [1.5], integerColumns: [0])
        #expect(lp.dualBound(y: [])?.bound == 0.5)
    }

    /// One multiplier per row, each a number: anything else gives no bound.
    @Test func whatIsNoMultiplierVectorGivesNoBound() {
        let lp = Self.small()
        #expect(lp.dualBound(y: []) == nil)
        #expect(lp.dualBound(y: [1, 1]) == nil)
        #expect(lp.dualBound(y: [.nan]) == nil)
        #expect(lp.dualBound(y: [Self.inf]) == nil)
        #expect(lp.dualBound(y: [-Self.inf]) == nil)
        // Also on a row that no column is in, where the multiplier meets no coefficient.
        let apart = Self.problem(c: [1], xl: [0], xu: [1], rows: [[0]], rl: [0], ru: [0])
        #expect(apart.dualBound(y: [0])?.bound == 0)
        #expect(apart.dualBound(y: [.nan]) == nil)
        #expect(apart.dualBound(y: [Self.inf]) == nil)
        #expect(apart.dualBound(y: [-Self.inf]) == nil)
        // And where it leans on a bound that is missing: it is no small multiplier to pass
        // over, whatever it is compared with (review finding 3).
        let open = CompiledLP(
            a: SparseCSC(rows: 1, cols: 0), c: [], xl: [], xu: [], rl: [-Self.inf], ru: [Self.inf])
        #expect(open.dualBound(y: [0])?.bound == 0)
        for tolerance in [Tolerances.default.dualFeasibility, 0, 1, Self.inf] {
            #expect(open.dualBound(y: [Self.inf], tolerance: tolerance) == nil, "\(tolerance)")
            #expect(open.dualBound(y: [-Self.inf], tolerance: tolerance) == nil, "\(tolerance)")
            #expect(open.dualBound(y: [.nan], tolerance: tolerance) == nil, "\(tolerance)")
        }
    }

    /// A problem with no row, with no column, or with neither has a bound all the same.
    @Test func aProblemWithNothingInItIsItsConstant() {
        #expect(Self.problem(c: [], c0: 4, xl: [], xu: []).dualBound(y: [])?.bound == 4)
        // No column means no activity: the rows only say −1 ≤ 0 ≤ 3 and −2 ≤ 0 ≤ 5, the
        // minimum is the constant, and a multiplier can only lower the bound.
        let rowsOnly = CompiledLP(a: SparseCSC(rows: 2, cols: 0), c: [], c0: 4, xl: [], xu: [], rl: [-1, -2], ru: [3, 5])
        #expect(rowsOnly.dualBound(y: [0, 0])?.bound == 4)
        // 4 + 2·(−1) − 1·5.
        #expect(rowsOnly.dualBound(y: [2, -1])?.bound == -3)
    }

    /// What the function assumes of the matrix: a demonstration. Each position is stored
    /// once, as `fromTriplets` leaves it. Stored twice, its entries are added, as they are in
    /// `A·x`.
    @Test func aPositionStoredTwiceCountsTwice() {
        // 2 ≤ 3x ≤ 9 with the 3 stored as 1 and 2; min 6x over [0, 10] is 4, with y = 2.
        let twice = CompiledLP(
            a: SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 2]),
            c: [6], xl: [0], xu: [10], rl: [2], ru: [9])
        #expect(twice.rowActivity([1]) == [3])
        #expect(twice.dualBound(y: [2])?.bound == 4)
    }

    /// A sum that leaves the doubles is no bound: never +∞, which would read as "no feasible
    /// point", and never −∞ or a NaN.
    @Test func aSumThatIsNotFiniteIsNoBound() {
        let (big, top) = (0x1p600, 0x1p1000)
        // 2^600 · 2^600 from a column, upwards and downwards.
        #expect(Self.problem(c: [big], xl: [big], xu: [top]).dualBound(y: []) == nil)
        #expect(Self.problem(c: [big], xl: [-big], xu: [top]).dualBound(y: []) == nil)
        // The same from a row.
        let row = Self.problem(c: [0], xl: [0], xu: [1], rows: [[0]], rl: [big], ru: [top])
        #expect(row.dualBound(y: [big]) == nil)
        // A reduced cost that overflows: 2^600 + 2^600·2^600.
        let cost = Self.problem(c: [big], xl: [1], xu: [2], rows: [[-big]], rl: [0], ru: [0])
        #expect(cost.dualBound(y: [big]) == nil)
        // Two products that overflow, one each way: +∞ and −∞ add up to no number.
        let both = Self.problem(c: [big, big], xl: [big, -big], xu: [top, top])
        #expect(both.dualBound(y: []) == nil)
        // A sum that overflows where no product does: 2^1023 + 2^1023.
        let sum = Self.problem(c: [1, 1], xl: [0x1p1023, 0x1p1023], xu: [Self.inf, Self.inf])
        #expect(sum.dualBound(y: []) == nil)
        #expect(Self.problem(c: [1], xl: [0x1p1023], xu: [Self.inf]).dualBound(y: [])?.bound == 0x1p1023)
        // Beside them, large doubles still give a bound: 2^500 · 2^500.
        #expect(Self.problem(c: [0x1p500], xl: [0x1p500], xu: [top]).dualBound(y: [])?.bound == top)
    }

    // MARK: - Rounding

    /// The double nearest to 0.1 (`a1` of the proofs).
    static let tenth = 0.1
    /// The double that `0.1 * 3` evaluates to (`c1` of the proofs): 2^-55 above three times
    /// `tenth`, which no double is.
    static let threeTenths = 0x1.3333333333334p-2

    /// The doubles of the tests below are the rationals of `e4_rounded_product` to
    /// `e7_row_term_product`, and the product of the first by 3 rounds to the second.
    @Test func theNumbersOfTheRoundingTestsAreTheOnesOfTheProofs() {
        #expect(Self.tenth == 3_602_879_701_896_397 * 0x1p-55)
        #expect(Self.threeTenths == 1_351_079_888_211_149 * 0x1p-52)
        #expect(0x1p60 == 1_152_921_504_606_846_976)
        #expect(Self.tenth * 3 == Self.threeTenths)
        // What the product rounds away: 3·a1 − c1 = −2^-55 (`c1_sub`).
        #expect((-Self.threeTenths).addingProduct(Self.tenth, 3) == -0x1p-55)
    }

    /// `e9_cancelling_terms`: the sums keep what their additions round away, in the bound's
    /// own sum and in a reduced cost's.
    @Test func theSumsCarryWhatTheirAdditionsRoundAway() {
        // 1e16 + 1 − 1e16: added one after the other in doubles, the 1 is lost.
        let terms = Self.problem(c: [1, 1, 1], xl: [1e16, 1, -1e16], xu: [2e16, 2, 0])
        #expect(terms.dualBound(y: [])?.bound == 1)
        // The reduced cost 0 − 1e16 − 1 + 1e16 = −1, at the upper bound 7; the rows are
        // equalities at 0 and add nothing.
        let cost = Self.problem(c: [0], xl: [0], xu: [7], rows: [[1], [1], [1]], rl: [0, 0, 0], ru: [0, 0, 0])
        #expect(cost.dualBound(y: [1e16, 1, -1e16])?.bound == -7)
    }

    /// `e4_rounded_product`: a product that rounds inside a reduced cost does not move the
    /// bound.
    ///
    /// `min c1·x0 + 3·x1` with `a1·x0 + x1 = 0` and both columns in [−2^60, 2^60]. At y = 3
    /// the reduced cost of x0 is c1 − 3·a1 = 2^-55, on a lower bound of −2^60: the bound is
    /// −32, and so is the minimum. In doubles `a1 * 3` rounds to c1: summed from the rounded
    /// product the reduced cost reads 0 and the bound 0, which is 32 above the minimum.
    @Test func aRoundedProductInAReducedCostDoesNotMoveTheBound() {
        let big = 0x1p60
        let lp = Self.problem(
            c: [Self.threeTenths, 3], xl: [-big, -big], xu: [big, big], rows: [[Self.tenth, 1]], rl: [0], ru: [0])
        #expect(lp.dualBound(y: [3])?.bound == -32)
    }

    /// `e6_term_product`, `e7_row_term_product`: a product that rounds in a term of the
    /// bound does not move it either, in a column's term and in a row's.
    @Test func aRoundedProductInATermDoesNotMoveTheBound() {
        // min a1·x0 + x1 over 3 ≤ x0 ≤ 4, −c1 ≤ x1 ≤ 0: the minimum is 3·a1 − c1 = −2^-55,
        // where the two rounded products, c1 and −c1, add up to 0.
        let column = Self.problem(c: [Self.tenth, 1], xl: [3, -Self.threeTenths], xu: [4, 0])
        #expect(column.dualBound(y: [])?.bound == -0x1p-55)
        // min a1·x − c1 with 3 ≤ x ≤ 4 as a row: at y = a1 no reduced cost is left, and the
        // row gives a1·3.
        let row = Self.problem(
            c: [Self.tenth], c0: -Self.threeTenths, xl: [0], xu: [10], rows: [[1]], rl: [3], ru: [4])
        #expect(row.dualBound(y: [Self.tenth])?.bound == -0x1p-55)
    }

    /// `e5_low_part`: a reduced cost that is no double is used with all of it.
    ///
    /// `min x0 + x1` with `x0 ≥ 2^60` as a row, 2^60 ≤ x0 ≤ 2^61 and −2^60 ≤ x1 ≤ 0: the
    /// minimum is 0. At y = 2^-60 the reduced cost of x0 is 1 − 2^-60, on a bound of 2^60:
    /// the bound is 1 + (2^60 − 1) − 2^60 = 0. Rounded to the double 1 before it meets its
    /// bound, it gives 1, above the minimum.
    @Test func aReducedCostIsUsedWithAllItCarries() {
        let t = 0x1p60
        let lp = Self.problem(c: [1, 1], xl: [t, -t], xu: [2 * t, 0], rows: [[1, 0]], rl: [t], ru: [Self.inf])
        #expect(lp.dualBound(y: [0x1p-60])?.bound == 0)
    }

    /// `e10_parts_cancel` (review finding 8): a reduced cost that is exactly zero is one
    /// whatever its two parts hold. 1e16 + 1 + 1 − (1e16 + 2) = 0: the sum keeps −2 and what
    /// it lost keeps 2, nothing was rounded beyond them, and the free column needs no bound.
    @Test func aReducedCostWhosePartsCancelExactlyNeedsNoBound() {
        let inf = Self.inf
        let lp = Self.problem(c: [1e16], xl: [-inf], xu: [inf], rows: [[1], [1], [1]], rl: [0, 0, 0], ru: [0, 0, 0])
        #expect(lp.dualBound(y: [-1, -1, 1e16 + 2])?.bound == 0)
    }

    /// `e11_low_part_product` (review finding 9): the low part of a reduced cost carries
    /// what its own product with the bound rounds away.
    ///
    /// The reduced cost of x0 is `fl(0.1·0.7) − 0.1·0.7`, all of it in the low part, on an
    /// upper bound of 0.1. x1 adds the double that product rounds to, with the other sign:
    /// what is left is what the product rounded away.
    @Test func theLowPartOfAReducedCostCarriesWhatItsProductRoundsAway() {
        let lp = Self.problem(
            c: [0x1.1eb851eb851ebp-4, 1], xl: [0, 0x1.89374bc6a7efap-61], xu: [Self.tenth, 1],
            rows: [[Self.tenth, 0]], rl: [0], ru: [10])
        #expect(0x1.1eb851eb851ebp-4 == Self.tenth * 0.7)
        #expect(lp.dualBound(y: [0.7])?.bound == 0x1.0624dd2f1aa00p-119)
    }

    // MARK: - A reduced cost the doubles cannot tell from zero (review finding 1)

    /// The problem of `uncertain_zero_unsound`, with the sign `s` of column 0, its cost and
    /// its bounds: `min s·cost·x0 − 2^115·x1` with x1 = 1 and the rows `−s·x0 ≥ −2^62`,
    /// `s·2^-60·x0 ≥ 4`, `s·x0 ≥ 2^62`, `s·x0 ≥ 2^62`. Its one feasible point has
    /// s·x0 = 2^62, and with the cost 2^53 the objective 0.
    static func cancelling(
        sign s: Double = 1, cost: Double = 0x1p53, _ lower: Double, _ upper: Double
    ) -> CompiledLP {
        let x = 0x1p62
        return problem(
            c: [s * cost, -0x1p115], xl: [lower, 1], xu: [upper, 1],
            rows: [[-s, 0], [s * 0x1p-60, 0], [s, 0], [s, 0]], rl: [-x, 4, x, x], ru: [inf, inf, inf, inf])
    }

    /// The multipliers of that problem. The reduced cost of x0 is
    /// s·(2^53 − (−1 + 2^-60 + 1 + 2^53)) = −s·2^-60. In doubles 2^53 + 1 keeps the 1 apart,
    /// and 1 − 2^-60 is 1 again: the 2^-60 is rounded away where the sum keeps what it lost,
    /// and both parts add up to exactly 0.
    static let cancellingY = [1, 1, 1, 0x1p53]

    /// `uncertain_zero_unsound`, `uncertain_zero_one_side`, `uncertain_zero_mirror`: a
    /// reduced cost that is not zero, and reads zero in doubles, still needs the bound it
    /// leans on. Where that bound is missing there is no bound: with the column passed over
    /// the function answers 4, above the minimum 0.
    @Test func aReducedCostThatSumsToZeroOnlyInDoublesStillNeedsItsBound() {
        let (inf, x) = (Self.inf, 0x1p62)
        let cases: [(String, CompiledLP)] = [
            ("free, the reduced cost is −2^-60", Self.cancelling(-inf, inf)),
            ("no upper bound, the reduced cost is −2^-60", Self.cancelling(-x, inf)),
            ("no lower bound, the reduced cost is 2^-60", Self.cancelling(sign: -1, -inf, x)),
        ]
        for (name, lp) in cases {
            let result = lp.dualBound(y: Self.cancellingY)
            // Once small multipliers are dropped on a missing bound, this one is said to be.
            #expect(result == nil || result!.droppedMultipliers > 0, "\(name): \(String(describing: result))")
        }
    }

    /// `certain_beside_slack`, `sign_of_slack`: a reduced cost beyond what it may be off by
    /// is taken with its sign, and the one bound that sign leans on is enough.
    ///
    /// The same problem with a cost of 2^53 + 2: the reduced cost of x0 is 2 − 2^-60. It
    /// reads 2, and the 2^-60 is what was rounded away beside it. It leans on the lower
    /// bound −2^62, and no upper bound is asked for. The exact bound is 8 − 2^63, and the
    /// double nearest to it is −2^63.
    @Test func aReducedCostBeyondWhatItMayBeOffByNeedsOneBound() {
        let lp = Self.cancelling(cost: 0x1p53 + 2, -0x1p62, Self.inf)
        #expect(lp.dualBound(y: Self.cancellingY)?.bound == -0x1p63)
        #expect(8 - 0x1p63 == -0x1p63)
    }

    /// `e13_many_small_terms`: what a reduced cost may be off by is never counted for less
    /// than it is.
    ///
    /// Eleven terms beside a cost of 2^53; the reduced cost is −2^-114, on a column with no
    /// upper bound. The two parts of its sum are left with 2^-60 + 2^-112, and what was
    /// rounded away beside them is 2^-60 and 2^-114 five times: more than the parts hold.
    /// Each 2^-114 is a quarter of a unit in the last place of 2^-60: added to the nearest
    /// double the five would count for nothing, the parts would read as beyond what they may
    /// be off by, positive, and the lower bound alone would give a bound.
    @Test func whatMayBeOffIsNeverCountedForLessThanItIs() {
        let quarter = 0x1p-114
        let rows: [[Double]] = [
            [-1], [0x1p-60], [quarter], [quarter], [quarter], [quarter], [quarter], [0x1p54], [1], [-0x1p53],
            [-(0x1p-60 + 0x1p-112)],
        ]
        let zeros = [Double](repeating: 0, count: rows.count)
        let lp = Self.problem(c: [0x1p53], xl: [0], xu: [Self.inf], rows: rows, rl: zeros, ru: zeros)
        let result = lp.dualBound(y: [Double](repeating: 1, count: rows.count))
        #expect(result == nil || result!.droppedMultipliers > 0, "\(String(describing: result))")
        // With the upper bound there, the same multipliers give a bound, and the reduced cost
        // meets no bound it does not have.
        let boxed = Self.problem(c: [0x1p53], xl: [0], xu: [1], rows: rows, rl: zeros, ru: zeros)
        #expect(boxed.dualBound(y: [Double](repeating: 1, count: rows.count)) != nil)
    }

    /// `uz_rows_exchanged` (second review 1): what the low part loses is kept whichever of
    /// the two addends loses it. With the 2^-60 row first, the low part already holds
    /// −2^-60 when the 1 arrives, and it is the low part's own share that is rounded away.
    @Test func whatTheLowPartLosesIsKeptWhicheverAddendLosesIt() {
        let (inf, x) = (Self.inf, 0x1p62)
        let lp = Self.problem(
            c: [0x1p53, -0x1p115], xl: [-inf, 1], xu: [inf, 1],
            rows: [[0x1p-60, 0], [-1, 0], [1, 0], [1, 0]], rl: [4, -x, x, x], ru: [inf, inf, inf, inf])
        let result = lp.dualBound(y: Self.cancellingY)
        #expect(result == nil || result!.droppedMultipliers > 0, "\(String(describing: result))")
    }

    /// `e14_product_error_lost` (second review 2): what the rounding of a product loses when
    /// it is added to the low part is kept as well.
    ///
    /// The cost is c1, on a free column, and the terms are 5·2^53, −a1·3 and −5·2^53. The
    /// first swallows c1, which goes to the low part. `a1 * 3` rounds to c1 and leaves 2^-55,
    /// half a unit in the last place of c1: added to it, it is rounded away. The parts end
    /// at 0 and 0, and the reduced cost is c1 − 3·a1 = 2^-55, with no lower bound to lean on.
    @Test func whatAProductsErrorLosesInTheLowPartIsKept() {
        let inf = Self.inf
        let lp = Self.problem(
            c: [Self.threeTenths], xl: [-inf], xu: [inf], rows: [[-0x1p53], [Self.tenth], [5]], rl: [0, 0, 0],
            ru: [0, 0, 0])
        let result = lp.dualBound(y: [5, 3, 0x1p53])
        #expect(result == nil || result!.droppedMultipliers > 0, "\(String(describing: result))")
    }

    /// `e15_two_losses` (second review 3): what may be off is every loss added up, not the
    /// largest one. Two losses of 2^-60 beside parts that read 1.5·2^-60: the reduced cost is
    /// −2^-61, and the column has no upper bound.
    @Test func whatMayBeOffAddsUpEveryLoss() {
        let rows: [[Double]] = [[-1], [0x1p-60], [0x1p-60], [0x1p54], [1], [-0x1p53], [-0x1.8p-60]]
        let zeros = [Double](repeating: 0, count: rows.count)
        let lp = Self.problem(c: [0x1p53], xl: [0], xu: [Self.inf], rows: rows, rl: zeros, ru: zeros)
        let result = lp.dualBound(y: [Double](repeating: 1, count: rows.count))
        #expect(result == nil || result!.droppedMultipliers > 0, "\(String(describing: result))")
    }

    /// `e16_exact_products` (second review 7): a product that is large enough for its
    /// rounding to be a double is taken as the two parts have it. 2^-484 · 2^-484 = 2^-968 is
    /// the smallest such size: the reduced cost is exactly zero, and the free column needs
    /// no bound.
    @Test func aProductAboveTheFloorIsTakenAsItIs() {
        let inf = Self.inf
        let lp = Self.problem(c: [0x1p-968], xl: [-inf], xu: [inf], rows: [[0x1p-484]], rl: [0], ru: [0])
        #expect(lp.dualBound(y: [0x1p-484])?.bound == 0)
        let half = Self.problem(c: [0.5], xl: [-inf], xu: [inf], rows: [[0.5]], rl: [0], ru: [0])
        #expect(half.dualBound(y: [1])?.bound == 0)
    }

    /// `dualBound_none_iff`, where a product is too small for a double: 2^-600 · 2^-600 is
    /// not zero, and neither is the reduced cost it leaves on a free column. The same for a
    /// product whose rounding is too small to be a double: (1 + 2^-52)²·2^-1000 is
    /// 2^-1104 above the double it rounds to.
    @Test func aProductTooSmallForADoubleIsNotZero() {
        let inf = Self.inf
        let tiny = Self.problem(c: [0], xl: [-inf], xu: [inf], rows: [[0x1p-600]], rl: [0], ru: [0])
        let first = tiny.dualBound(y: [0x1p-600])
        // Once small multipliers are dropped on a missing bound, these are said to be.
        #expect(first == nil || first!.droppedMultipliers > 0, "\(String(describing: first))")
        let factor = 0x1p-500 * (1 + 0x1p-52)
        let rounded = Self.problem(c: [factor * factor], xl: [-inf], xu: [inf], rows: [[factor]], rl: [0], ru: [0])
        #expect(factor * factor == 0x1p-1000 * (1 + 0x1p-51))
        let second = rounded.dualBound(y: [factor])
        #expect(second == nil || second!.droppedMultipliers > 0, "\(String(describing: second))")
        // A factor of zero is another matter: the product is zero, and so is the reduced cost.
        #expect(tiny.dualBound(y: [0])?.bound == 0)
        #expect(Self.problem(c: [0], xl: [-inf], xu: [inf], rows: [[0x1p-600], [1]], rl: [0, 0], ru: [0, 0])
            .dualBound(y: [0, 0])?.bound == 0)
    }

    // MARK: - Finding B1: the bound is the nearest double, not a proof

    // Each case has its own test: its bound is asked for outside the wrapper, so that no
    // answer at all is a failure, and only "above the minimum" is the known issue.

    /// B1, `e8_last_place`: `min x0 + x1` over 1e16 ≤ x0 ≤ 2e16, −1 ≤ x1 ≤ 0 is 10^16 − 1,
    /// which no double is. The doubles beside it are 10^16 − 2 and 10^16, and the function
    /// gives the nearer one, above the minimum: the last rounding, half a unit in the last
    /// place of the result.
    @Test func findingB1TheLastPlaceOfTheBoundIsRoundedToTheNearest() throws {
        let lp = Self.problem(c: [1, 1], xl: [1e16, -1], xu: [2e16, 0])
        let bound = try #require(lp.dualBound(y: [])?.bound)
        withKnownIssue("STB-03 finding B1 (e8_last_place): the bound is rounded to the nearest double, not downwards") {
            #expect(bound <= 9_999_999_999_999_998)
        }
    }

    /// B1, `second_order_excess`: a reduced cost of −2^-60 reads zero beside the 2^-60 it
    /// may be off by, on a column with both bounds, ±2^62. The bound is 4 and the minimum 0:
    /// what the reduced cost is off by, times the bound of its column
    /// (`boundWith_slack_le`), beside products of 2^115.
    @Test func findingB1AReducedCostInDoubtMovesTheBoundByItsDoubt() throws {
        let lp = Self.cancelling(-0x1p62, 0x1p62)
        let bound = try #require(lp.dualBound(y: Self.cancellingY)?.bound)
        withKnownIssue("STB-03 finding B1 (second_order_excess): a reduced cost in doubt is taken as it reads where its column has both bounds") {
            #expect(bound <= 0)
        }
    }

    /// B1, `e18_tiny_product`: a product too small for a double is not seen at all.
    /// `min 0·x0` with `2^-550·x0 ≥ 2^450` and −2^1000 ≤ x0 ≤ 2^1000: the minimum is 0, and
    /// so is the bound at y = 2^-550, the row's 2^-100 less the reduced cost −2^-1100 on the
    /// upper bound. The reduced cost reads zero, both bounds are there, and the bound is
    /// 2^-100: here what the reduced cost is off by is the whole of it.
    @Test func findingB1AProductTooSmallForADoubleLeavesItsTermOut() throws {
        let lp = Self.problem(
            c: [0], xl: [-0x1p1000], xu: [0x1p1000], rows: [[0x1p-550]], rl: [0x1p450], ru: [Self.inf])
        let bound = try #require(lp.dualBound(y: [0x1p-550])?.bound)
        withKnownIssue("STB-03 finding B1 (e18_tiny_product): a reduced cost in doubt is taken as it reads where its column has both bounds") {
            #expect(bound <= 0)
        }
    }

    // MARK: - The drop rule (STB-03.2)

    /// Row STB-03.2: a multiplier on a missing bound is dropped up to the tolerance, with its
    /// magnitude reported, and gives no bound beyond it. Called without `tolerance:`, so the
    /// default, 1e-7, is the one read.
    @Test func anInfiniteBoundNeedsAZeroMultiplier() {
        let inf = Self.inf
        let tiny = Self.problem(c: [1e-12], c0: 3, xl: [-inf], xu: [inf]).dualBound(y: [])
        #expect(tiny?.bound == 3)
        #expect(tiny?.droppedMultipliers == 1e-12)
        #expect(Self.problem(c: [1e-3], c0: 3, xl: [-inf], xu: [inf]).dualBound(y: []) == nil)
        // `x0 ≥ 1` as a row, 0 ≤ x0 ≤ 10: a negative multiplier leans on the row's missing
        // upper bound. The reduced cost, −y, leans on the lower bound of the column, 0.
        let atLeast = Self.problem(c: [0], xl: [0], xu: [10], rows: [[1]], rl: [1], ru: [inf])
        #expect(atLeast.dualBound(y: [-2e-3]) == nil)
        let dropped = atLeast.dualBound(y: [-1e-12])
        #expect(dropped?.bound == 0)
        #expect(dropped?.droppedMultipliers == 1e-12)
        // With its bounds there, the same multipliers drop nothing.
        let closed = Self.problem(c: [0], xl: [0], xu: [10], rows: [[1]], rl: [1], ru: [4])
        #expect(closed.dualBound(y: [-2e-3])?.droppedMultipliers == 0)
    }

    // MARK: - Finding B2: a reduced cost in doubt is refused where it need not be

    // What the repair of the first review's finding 1 costs. A reduced cost that is no
    // larger than what it may be off by needs both bounds of its column, and that also
    // refuses reduced costs that the formula has no quarrel with. Since the drop rule
    // (STB-03.2) such a reduced cost is dropped where it is within the tolerance: the first
    // of the two cases gives its bound, with something near 1e-36 reported as dropped; the
    // second is dropped although the bound it leans on is there, and gives 4 where the
    // minimum is 0 (§13.17 item 13 (b)).

    /// B2, `e17_cancelling_pairs`: a reduced cost that is exactly zero, because its terms
    /// cancel in pairs, on a free column. The products are of decimals and each rounds; the
    /// roundings cancel as well, but not before the low part has rounded some of them away.
    /// The formula gives the constant, 7.
    static func aReducedCostThatCancelsExactlyNeedsNoBound() {
        let lp = problem(
            c: [0], c0: 7, xl: [-inf], xu: [inf], rows: [[4.32e-7], [0.000989], [-4.32e-7], [-0.000989]],
            rl: [0, 0, 0, 0], ru: [0, 0, 0, 0])
        #expect(lp.dualBound(y: [5.99, 0.588, 5.99, 0.588])?.bound == 7)
    }

    /// No longer a known issue since the drop rule (STB-03.2): the bound is given.
    @Test func findingB2AReducedCostThatCancelsExactlyIsRefused() {
        Self.aReducedCostThatCancelsExactlyNeedsNoBound()
    }

    /// B2, `refused_one_bound`: the reduced cost is −2^-60 and leans on an upper bound that
    /// is there, 2^62; the lower bound is missing and is not needed. The formula gives 0,
    /// the minimum.
    static func aReducedCostInDoubtLeansOnTheBoundItNeeds() {
        let lp = cancelling(-inf, 0x1p62)
        #expect(lp.dualBound(y: cancellingY)?.bound == 0)
    }

    @Test func findingB2AReducedCostInDoubtIsRefusedBesideTheBoundItNeeds() {
        withKnownIssue("STB-03 finding B2 (refused_one_bound): a reduced cost in doubt is not met with the bound it leans on, although that bound is present (refused before STB-03.2, dropped since)") {
            Self.aReducedCostInDoubtLeansOnTheBoundItNeeds()
        }
    }
}
