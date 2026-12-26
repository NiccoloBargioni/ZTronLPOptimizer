import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPTestSupport

/// A model without rows on the given column bounds; every column is integer unless
/// `integerColumns` says otherwise.
private func box(_ xl: [Double], _ xu: [Double], integerColumns: [Int32]? = nil) -> CompiledLP {
    let n = xl.count
    return CompiledLP(
        a: SparseCSC(rows: 0, cols: n), c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [],
        ru: [], integerColumns: integerColumns ?? (0..<n).map { Int32($0) })
}

/// Binaries x, y, z with `2x + 3y + 4z ≤ 5`, maximizing `3x + 4y + 5z`.
private func knapsack() -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 3, [(0, 0, 2), (0, 1, 3), (0, 2, 4)]), c: [-3, -4, -5],
        sense: .maximize, xl: [0, 0, 0], xu: [1, 1, 1], rl: [-.infinity], ru: [5], integerColumns: [0, 1, 2])
}

@Suite struct EnumerationTests {
    @Test func knapsackPointsAreListed() throws {
        let points = try #require(IntegerEnumeration.feasiblePoints(of: knapsack()))
        let expected: [[Double]] = [[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1], [1, 1, 0]]
        #expect(points.count == 5)
        #expect(Set(points) == Set(expected))
        // Lexicographic: the last column turns fastest.
        #expect(points == [[0, 0, 0], [0, 0, 1], [0, 1, 0], [1, 0, 0], [1, 1, 0]])
    }

    @Test func knapsackOptimumIsHandComputed() throws {
        // 3 + 4 at (1, 1, 0); the weight 2 + 3 = 5 fills the knapsack.
        let best = try #require(IntegerEnumeration.optimum(of: knapsack()))
        #expect(best.objective == 7)
        #expect(best.point == [1, 1, 0])
        // The same rows minimizing 3x + 4y + 5z: 0 at the origin, not the maximum negated.
        let smallest = try #require(IntegerEnumeration.optimum(of: CompiledLP(
            a: knapsack().a, c: [3, 4, 5], xl: [0, 0, 0], xu: [1, 1, 1], rl: [-.infinity], ru: [5],
            integerColumns: [0, 1, 2])))
        #expect(smallest.objective == 0)
        #expect(smallest.point == [0, 0, 0])
        // Ties go to the first point listed: with no objective, the first feasible point.
        let tied = try #require(IntegerEnumeration.optimum(of: knapsack().withObjective([0, 0, 0])))
        #expect(tied.objective == 0)
        #expect(tied.point == [0, 0, 0])
    }

    @Test func boxSizeCountsPoints() {
        // 2 · 3 · 3 points.
        #expect(IntegerEnumeration.boxSize(of: box([0, 0, -1], [1, 2, 1])) == 18)
        // The middle column is continuous.
        #expect(IntegerEnumeration.boxSize(of: box([0, 0, -1], [1, 2, 1], integerColumns: [0, 2])) == nil)
        // An infinite bound, above and below.
        #expect(IntegerEnumeration.boxSize(of: box([0, 0, -1], [1, .infinity, 1])) == nil)
        #expect(IntegerEnumeration.boxSize(of: box([0, -.infinity, -1], [1, 2, 1])) == nil)
        // 2⁶² fits in Int, 2⁶⁴ does not.
        let zeros = [Double](repeating: 0, count: 64)
        let ones = [Double](repeating: 1, count: 64)
        #expect(IntegerEnumeration.boxSize(of: box(Array(zeros.prefix(62)), Array(ones.prefix(62)))) == 1 << 62)
        #expect(IntegerEnumeration.boxSize(of: box(zeros, ones)) == nil)
        // Bounds that are not integral are rounded inwards: {1, 2} and {−1, 0}.
        #expect(IntegerEnumeration.boxSize(of: box([0.5, -1.5], [2.5, 0.5])) == 4)
        // Crossing bounds leave no point; no column leaves the empty point.
        #expect(IntegerEnumeration.boxSize(of: box([0, 2], [1, 1])) == 0)
        #expect(IntegerEnumeration.boxSize(of: box([], [])) == 1)
    }

    @Test func anInfeasibleModelHasNoPoints() throws {
        // Binaries with x + y ≥ 3: the largest activity is 2.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, 1], xl: [0, 0], xu: [1, 1],
            rl: [3], ru: [.infinity], integerColumns: [0, 1])
        // A list, and an empty one: the model was enumerated, not refused.
        let points = try #require(IntegerEnumeration.feasiblePoints(of: lp))
        #expect(points.isEmpty)
        #expect(IntegerEnumeration.optimum(of: lp) == nil)
    }

    @Test func aModelOverTheLimitIsRefused() {
        // 10²⁰ points: far above the default limit.
        let wide = box([Double](repeating: 0, count: 20), [Double](repeating: 9, count: 20))
        #expect(IntegerEnumeration.feasiblePoints(of: wide) == nil)
        #expect(IntegerEnumeration.optimum(of: wide) == nil)
        // The knapsack has 8 points in its box, above a limit of 4; at the limit it is listed.
        #expect(IntegerEnumeration.feasiblePoints(of: knapsack(), limit: 4) == nil)
        #expect(IntegerEnumeration.feasiblePoints(of: knapsack(), limit: 8)?.count == 5)
    }

    /// A bound closer than the tolerance to an integer keeps that integer: the point violates
    /// the bound by 1e-10, which the oracle's own rule calls feasible.
    @Test func aBoundWithinToleranceOfAnIntegerKeepsIt() throws {
        // Maximize x on 0 ≤ x ≤ 2.9999999999: x = 3.
        let above = CompiledLP(
            a: SparseCSC(rows: 0, cols: 1), c: [-1], sense: .maximize, xl: [0], xu: [2.9999999999], rl: [], ru: [],
            integerColumns: [0])
        #expect(IntegerEnumeration.boxSize(of: above) == 4)
        let best = try #require(IntegerEnumeration.optimum(of: above))
        #expect(best.objective == 3)
        #expect(best.point == [3])
        // The mirror: 3.0000000001 ≤ x ≤ 5 starts at 3.
        #expect(IntegerEnumeration.feasiblePoints(of: box([3.0000000001], [5])) == [[3], [4], [5]])
        // 1e-8 away is beyond the tolerance: {0, 1, 2} and {4, 5}.
        #expect(IntegerEnumeration.feasiblePoints(of: box([0], [2.99999999])) == [[0], [1], [2]])
        #expect(IntegerEnumeration.feasiblePoints(of: box([3.00000001], [5])) == [[4], [5]])
    }

    /// The row test is relative to the size of the row: an exactly feasible point whose
    /// activity carries a rounding error of 7e-9 is kept, a violation of 1 is not.
    @Test func largeCoefficientsDoNotDropAFeasiblePoint() throws {
        // 3552920.6 + 17101241.0 + 15511717.8 = 36165879.4 in decimals.
        let a = SparseCSC.fromTriplets(
            rows: 1, cols: 3, [(0, 0, 3552920.6), (0, 1, 17101241.0), (0, 2, 15511717.8)])
        func row(upTo bound: Double) -> CompiledLP {
            CompiledLP(
                a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1], rl: [-.infinity], ru: [bound],
                integerColumns: [0, 1, 2])
        }
        let all = try #require(IntegerEnumeration.feasiblePoints(of: row(upTo: 36165879.4)))
        #expect(all.count == 8)
        #expect(all.last == [1, 1, 1])
        // One unit less on the right: (1, 1, 1) is out, the other seven stay.
        let seven = try #require(IntegerEnumeration.feasiblePoints(of: row(upTo: 36165878.4)))
        #expect(seven.count == 7)
        #expect(!seven.contains([1, 1, 1]))
        // The same on the lower side of a row.
        let atLeast = CompiledLP(
            a: a, c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 1, 1], rl: [36165879.4], ru: [.infinity],
            integerColumns: [0, 1, 2])
        #expect(IntegerEnumeration.feasiblePoints(of: atLeast) == [[1, 1, 1]])
    }

    /// Beyond 2⁵³ a `Double` no longer holds every integer, so the box is refused.
    @Test func aBoundBeyondTwoToThe53IsRefused() {
        let limit = 9_007_199_254_740_992.0    // 2⁵³
        #expect(IntegerEnumeration.boxSize(of: box([limit], [limit + 2])) == nil)
        #expect(IntegerEnumeration.feasiblePoints(of: box([limit], [limit + 2])) == nil)
        #expect(IntegerEnumeration.boxSize(of: box([-limit - 2], [-limit])) == nil)
        #expect(IntegerEnumeration.boxSize(of: box([0], [1e300])) == nil)
        // At 2⁵³ itself every point is still exact.
        #expect(IntegerEnumeration.feasiblePoints(of: box([limit - 1], [limit])) == [[limit - 1], [limit]])
        #expect(IntegerEnumeration.feasiblePoints(of: box([-limit], [1 - limit])) == [[-limit], [1 - limit]])
    }

    /// `optimum` refuses at the same limit as `feasiblePoints`.
    @Test func optimumPassesItsLimitOn() {
        // The knapsack has 8 points in its box.
        #expect(IntegerEnumeration.optimum(of: knapsack(), limit: 7) == nil)
        #expect(IntegerEnumeration.optimum(of: knapsack(), limit: 8)?.objective == 7)
        #expect(IntegerEnumeration.optimum(of: knapsack(), limit: 8)?.point == [1, 1, 0])
    }

    /// A row that cannot be evaluated or satisfied admits no point; an infinite bound on the
    /// side that cannot be violated is no test.
    @Test func aRowThatCannotHoldAdmitsNoPoint() {
        func row(_ coefficient: Double, _ rl: Double, _ ru: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC(rows: 1, cols: 1, colStart: [0, 1], rowIndex: [0], values: [coefficient]), c: [0],
                xl: [0], xu: [1], rl: [rl], ru: [ru], integerColumns: [0])
        }
        #expect(IntegerEnumeration.feasiblePoints(of: row(1, -.infinity, .infinity)) == [[0], [1]])
        #expect(IntegerEnumeration.feasiblePoints(of: row(1, .infinity, .infinity)) == [])
        #expect(IntegerEnumeration.feasiblePoints(of: row(1, -.infinity, -.infinity)) == [])
        #expect(IntegerEnumeration.feasiblePoints(of: row(1, .nan, .infinity)) == [])
        #expect(IntegerEnumeration.feasiblePoints(of: row(1, -.infinity, .nan)) == [])
        #expect(IntegerEnumeration.feasiblePoints(of: row(.nan, -.infinity, 5)) == [])
        // ∞·0 is NaN and ∞·1 is ∞: neither is an activity.
        #expect(IntegerEnumeration.feasiblePoints(of: row(.infinity, -.infinity, 5)) == [])
    }

    /// The constant of the objective is part of the value, in the model's own sense.
    @Test func anObjectiveConstantIsReported() throws {
        // Maximizing 3x + 4y + 5z + 10 on the knapsack: 7 + 10 at (1, 1, 0).
        let shifted = try #require(IntegerEnumeration.optimum(of: knapsack().withObjective([3, 4, 5], constant: 10)))
        #expect(shifted.objective == 17)
        #expect(shifted.point == [1, 1, 0])
        // The same model built in the internal form: a maximization stores −c and −c₀.
        let stored = CompiledLP(
            a: knapsack().a, c: [-3, -4, -5], c0: -10, sense: .maximize, xl: [0, 0, 0], xu: [1, 1, 1],
            rl: [-.infinity], ru: [5], integerColumns: [0, 1, 2])
        #expect(IntegerEnumeration.optimum(of: stored)?.objective == 17)
    }

    /// A maximum below zero: the largest value, not the value of largest magnitude.
    @Test func aMaximumMayBeNegative() throws {
        // Maximize −3x − 4y − 5z − 2 on binaries with x + y + z ≥ 1: the cheapest single
        // column, x, gives −3 − 2.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, [(0, 0, 1), (0, 1, 1), (0, 2, 1)]), c: [3, 4, 5], c0: 2,
            sense: .maximize, xl: [0, 0, 0], xu: [1, 1, 1], rl: [1], ru: [.infinity], integerColumns: [0, 1, 2])
        let best = try #require(IntegerEnumeration.optimum(of: lp))
        #expect(best.objective == -5)
        #expect(best.point == [1, 0, 0])
    }

    @Test func aMinimizationIsHandComputed() throws {
        // Minimize 2x − 3y + z + 4 with x, y ∈ {0, 1, 2}, z ∈ {−1, 0, 1} and y − x ≤ 1.
        // z = −1. 2x − 3y over y ≤ x + 1: (0,1) → −3, (1,2) → −4, (2,2) → −2. So −4 − 1 + 4.
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 3, [(0, 0, -1), (0, 1, 1)]), c: [2, -3, 1], c0: 4,
            xl: [0, 0, -1], xu: [2, 2, 1], rl: [-.infinity], ru: [1], integerColumns: [0, 1, 2])
        let best = try #require(IntegerEnumeration.optimum(of: lp))
        #expect(best.objective == -1)
        #expect(best.point == [1, 2, -1])
        // 27 points in the box; y − x = 2 only at (0, 2, z): 3 of them are out.
        #expect(IntegerEnumeration.feasiblePoints(of: lp)?.count == 24)
    }


    /// A variant of a generated model, chosen by `seed`. The kinds are independent shares of
    /// the seeds and combine:
    ///   * minimization (seed even): the same data read as costs, not profits;
    ///   * an objective constant (seed % 3 == 1);
    ///   * negative costs (seed % 4 is 1 or 2): the sign of the cost of every second column flips;
    ///   * shifted lower bounds (seed % 5 is 1, 2 or 3): column j runs over `s_j … s_j + upper`
    ///     with `s_j` in −2…2, and for even seeds the finite row upper bounds move by `A·s`;
    ///   * no feasible point (seed % 4 == 3): a row whose lower bound is above its largest
    ///     activity (seed % 8 == 7), or an equality at a half-integer (seed % 8 == 3).
    private struct Variant {
        let lp: CompiledLP
        let minimizes: Bool
        let constant: Bool
        let negativeCost: Bool
        let shifted: Bool
        let infeasible: Bool
    }

    private static func variant(of base: CompiledLP, seed: Int) -> Variant {
        let n = base.n
        let minimizes = seed % 2 == 0
        let constant = seed % 3 == 1
        let negativeCost = seed % 4 == 1 || seed % 4 == 2
        let shifted = (1...3).contains(seed % 5)
        let infeasible = seed % 4 == 3
        // The generator stores "maximize profit" as c = −profit with sense .maximize. A
        // minimization of the same numbers as costs is c = +profit, sense .minimize: the
        // negation of the stored vector, and the reported objective is in the model's sense.
        var c = base.c.map { minimizes ? -$0 : $0 }
        if negativeCost { for j in stride(from: 0, to: n, by: 2) { c[j] = -c[j] } }
        let shift = (0..<n).map { shifted ? Double((seed + 3 * $0) % 5 - 2) : 0 }
        let xl = (0..<n).map { base.xl[$0] + shift[$0] }
        let xu = (0..<n).map { base.xu[$0] + shift[$0] }
        var rl = base.rl
        var ru = base.ru
        if shifted && seed % 2 == 0 {
            let moved = base.rowActivity(shift)
            for i in 0..<base.m where ru[i].isFinite { ru[i] += moved[i] }
        }
        if infeasible {
            // The generator's coefficients are positive integers, so a row's largest activity
            // is at the upper bounds and its smallest at the lower bounds, and both are integers.
            let i = seed % base.m
            if seed % 8 == 7 {
                rl[i] = base.rowActivity(xu)[i] + 1
                ru[i] = .infinity
            } else {
                let middle = base.rowActivity(xl)[i].rounded(.down) + 0.5
                rl[i] = middle
                ru[i] = middle
            }
        }
        let lp = CompiledLP(
            a: base.a, c: c, c0: constant ? Double(seed) - 7.5 : 0, sense: minimizes ? .minimize : .maximize,
            xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: (0..<n).map { Int32($0) })
        return Variant(
            lp: lp, minimizes: minimizes, constant: constant, negativeCost: negativeCost, shifted: shifted,
            infeasible: infeasible)
    }

    /// The oracle against the search, on 50 small pure-integer models: the optimum by
    /// enumeration and the optimum of `BranchAndBound` agree, or both find nothing. Each
    /// generated model is varied by its seed (see `variant`), so that minimization, an
    /// objective constant, negative costs, shifted lower bounds and infeasible models are all
    /// part of the 50, and the counts at the end say that none of them went missing.
    @Test func enumerationAgreesWithBranchAndBound() async throws {
        var withOptimum = 0
        var withoutPoint = 0
        var minimizations = 0
        var constants = 0
        var negativeCosts = 0
        var shiftedBounds = 0
        for seed in 0..<50 {
            let columns = 3 + seed % 6        // 3…8 columns
            let rows = 1 + seed % 4
            let upper = columns <= 5 ? 1 + (seed / 6) % 3 : 1    // at most 4⁵ = 1,024 points
            let generated = InstanceGenerator.randomMILP(
                rows: rows, columns: columns, seed: UInt64(seed), integerFraction: 1, upper: upper)
            let kind = Self.variant(of: generated, seed: seed)
            let lp = kind.lp
            let label = "seed \(seed), \(rows) rows, \(columns) columns, upper \(upper), \(lp.sense), c0 \(lp.c0), "
                + "c \(lp.c), xl \(lp.xl), xu \(lp.xu), rl \(lp.rl), ru \(lp.ru)"
            #expect(lp.integerMask().allSatisfy { $0 }, "\(label): not pure integer")
            let oracle = IntegerEnumeration.optimum(of: lp)
            let analysis = try await BranchAndBound().solve(lp)
            if let oracle {
                withOptimum += 1
                minimizations += kind.minimizes ? 1 : 0
                constants += kind.constant ? 1 : 0
                negativeCosts += kind.negativeCost ? 1 : 0
                shiftedBounds += kind.shifted ? 1 : 0
                #expect(analysis.status == .optimal, "\(label): status \(analysis.status), oracle \(oracle.objective)")
                let objective = try #require(analysis.objectiveValue, "\(label): no objective")
                #expect(
                    abs(objective - oracle.objective) <= 1e-9 * max(1, abs(oracle.objective)),
                    "\(label): search \(objective), enumeration \(oracle.objective)")
            } else {
                withoutPoint += 1
                #expect(
                    analysis.status == .infeasible && analysis.objectiveValue == nil,
                    "\(label): the oracle finds no point, the search says \(analysis.status)")
            }
            // Infeasible by construction means no point. The converse does not hold: a shift of
            // the lower bounds without a shift of the rows can push a model out of its rows.
            if kind.infeasible { #expect(oracle == nil, "\(label): infeasible by construction, a point exists") }
        }
        #expect(withOptimum + withoutPoint == 50)
        // A kind that silently disappears would leave the test agreeing on less than it claims.
        let counts = "optimum \(withOptimum), no point \(withoutPoint), min \(minimizations), "
            + "constant \(constants), negative cost \(negativeCosts), shifted \(shiftedBounds)"
        #expect(withOptimum >= 20, "\(counts)")
        #expect(withoutPoint >= 8, "\(counts)")
        #expect(minimizations >= 8, "\(counts)")
        #expect(constants >= 8, "\(counts)")
        #expect(negativeCosts >= 8, "\(counts)")
        #expect(shiftedBounds >= 8, "\(counts)")
    }
}
