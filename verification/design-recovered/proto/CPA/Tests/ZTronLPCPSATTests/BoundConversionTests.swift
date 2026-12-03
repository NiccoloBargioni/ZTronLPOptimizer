// How column bounds and row sides become integers (specification §10.1).
//
// An integral bound stays where it is at every magnitude below 2⁵³, a fractional one rounds
// to the integer inside it, and a row divided by the common divisor of its coefficients keeps
// its remainder. Only noise is read as the integer it stands for: a few units in the last
// place, or 1e-9, and never more than the feasibility tolerance of 1e-7.
//
// The expected values are integers worked out by hand in Int64; no test compares against
// anything the conversion computes in floating point.

import Testing
import ZTronLPCore
@testable import ZTronLPCPSAT

@Suite struct BoundConversionTests {
    private static let inf = Double.infinity

    /// Integer columns with the given bounds and no rows.
    private func columns(xl: [Double], xu: [Double]) -> CompiledLP {
        let n = xl.count
        return CompiledLP(
            a: SparseCSC(rows: 0, cols: n), c: [Double](repeating: 0, count: n), xl: xl, xu: xu, rl: [], ru: [],
            integerColumns: (0..<n).map { Int32($0) })
    }

    /// One row `lower ≤ Σ coefficients·x ≤ upper` over integer columns.
    private func row(
        _ coefficients: [Double], lower: Double = -inf, upper: Double = inf, xl: [Double], xu: [Double],
        cost: [Double]? = nil, sense: ObjectiveSense = .minimize
    ) -> CompiledLP {
        let n = coefficients.count
        let entries = coefficients.enumerated().map { (row: 0, col: $0.offset, value: $0.element) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, entries), c: cost ?? [Double](repeating: 0, count: n),
            sense: sense, xl: xl, xu: xu, rl: [lower], ru: [upper], integerColumns: (0..<n).map { Int32($0) })
    }

    // MARK: Column bounds

    /// x ∈ [2ᵉ + 1, 2ᵉ + 3] and its mirror image: the bounds are integers and must be read as they are.
    private func checkIntegralColumnBounds(exponents: [Int64]) throws {
        for exponent in exponents {
            let base = Int64(1) << exponent
            let positive = try CPModel(columns(xl: [Double(base + 1)], xu: [Double(base + 3)]))
            #expect(positive.lower == [base + 1], "lower bound 2^\(exponent) + 1")
            #expect(positive.upper == [base + 3], "upper bound 2^\(exponent) + 3")
            let negative = try CPModel(columns(xl: [-Double(base + 3)], xu: [-Double(base + 1)]))
            #expect(negative.lower == [-(base + 3)], "lower bound -(2^\(exponent) + 3)")
            #expect(negative.upper == [-(base + 1)], "upper bound -(2^\(exponent) + 1)")
        }
    }

    @Test func integralColumnBoundsAreReadExactly() throws {
        try checkIntegralColumnBounds(exponents: [50, 51, 52])
        // Control: below 2⁵⁰ nothing ever moved.
        try checkIntegralColumnBounds(exponents: [10, 48, 49])
    }

    /// A bound `whole + fraction` with a fraction that is far from both neighbours: as an upper
    /// bound it is `whole`, as a lower bound `whole + 1`.
    private func checkFractionalColumnBounds(_ cases: [(whole: Int64, fraction: Double)]) throws {
        for (whole, fraction) in cases {
            let value = Double(whole) + fraction
            #expect(value != Double(whole) && value != Double(whole + 1), "\(whole) + \(fraction) is not a Double")
            let upper = try CPModel(columns(xl: [Double(whole - 8)], xu: [value]))
            #expect(upper.upper == [whole], "upper bound \(whole) + \(fraction)")
            let lower = try CPModel(columns(xl: [value], xu: [Double(whole + 8)]))
            #expect(lower.lower == [whole + 1], "lower bound \(whole) + \(fraction)")
        }
    }

    @Test func fractionalColumnBoundsRoundInwardAtEveryMagnitude() throws {
        let two48 = Int64(1) << 48
        let two49 = Int64(1) << 49
        let two51 = Int64(1) << 51
        try checkFractionalColumnBounds([(two48 + 5, 0.75), (two48 + 5, 0.25), (two49, 0.5), (two51 + 2, 0.5)])
        // Control: the magnitudes the suite always had, and 2⁴⁰.
        try checkFractionalColumnBounds([(3, 0.7), (-3, 0.5), (Int64(1) << 40, 0.25)])
    }

    /// What `LPModel.compile` leaves in a bound when it folds a constant or divides by the
    /// coefficient of a one-variable constraint is noise, and is read as the integer meant.
    @Test func noiseInABoundIsNotAReasonToRoundAUnitAway() throws {
        // 0.1·x ≤ 0.3 is compiled to x ≤ 0.3 / 0.1 = 2.9999999999999996.
        let quotient = 0.3 / 0.1
        #expect(quotient < 3)
        #expect(try CPModel(columns(xl: [0], xu: [quotient])).upper == [3])
        // 0.7·x ≥ 21,000,000 is compiled to x ≥ 30000000.000000004.
        let large = 21_000_000 / 0.7
        #expect(large > 30_000_000)
        #expect(try CPModel(columns(xl: [large], xu: [40_000_000])).lower == [30_000_000])
        // A constant that cancels: 1e-10 below 3.
        #expect(try CPModel(columns(xl: [0], xu: [2.9999999999])).upper == [3])
        #expect(try CPModel(columns(xl: [-2.9999999999], xu: [0])).lower == [-3])
        // Not noise: 1e-6 below 3.
        #expect(try CPModel(columns(xl: [0], xu: [2.999999])).upper == [2])
    }

    @Test func noiseIsNeverMoreThanTheFeasibilityTolerance() throws {
        // 2²⁹ + 1 − 1.2e-7 is one unit in the last place below an integer, and 1.2e-7 > 1e-7.
        let value = (536_870_913.0).nextDown
        #expect(536_870_913.0 - value > 1e-7)
        #expect(try CPModel(columns(xl: [0], xu: [value])).upper == [536_870_912])
        // Control: one unit in the last place below 2²⁸ + 1 is 6e-8, which is noise.
        #expect(try CPModel(columns(xl: [0], xu: [(268_435_457.0).nextDown])).upper == [268_435_457])
    }

    // MARK: Row sides

    /// x ∈ [k, k + 20], y ∈ [0, 10]: the sides of x + y ≤ k + 1, of x − y ≥ k + 3 and of
    /// x − y = k + 1, as the stored constraints `Σ a·x ≤ rhs`.
    private func checkIntegralRowSides(exponents: [Int64]) throws {
        for exponent in exponents {
            let k = Int64(1) << exponent
            let xl = [Double(k), 0]
            let xu = [Double(k + 20), 10]
            #expect(try CPModel(row([1, 1], upper: Double(k + 1), xl: xl, xu: xu)).linRHS == [k + 1], "x + y ≤ 2^\(exponent) + 1")
            #expect(try CPModel(row([1, -1], lower: Double(k + 3), xl: xl, xu: xu)).linRHS == [-(k + 3)], "x − y ≥ 2^\(exponent) + 3")
            #expect(
                try CPModel(row([1, -1], lower: Double(k + 1), upper: Double(k + 1), xl: xl, xu: xu)).linRHS == [k + 1, -(k + 1)],
                "x − y = 2^\(exponent) + 1")
        }
    }

    @Test func integralRowSidesAreReadExactly() throws {
        try checkIntegralRowSides(exponents: [50, 51, 52])
        // Control.
        try checkIntegralRowSides(exponents: [10, 48, 49])
    }

    @Test func fractionalRowSidesRoundInwardAtEveryMagnitude() throws {
        let k = Int64(1) << 49
        let xl = [Double(k - 4), 0]
        let xu = [Double(k + 4), 0]
        // x ≤ 2⁴⁹ + 0.5 is x ≤ 2⁴⁹, and x ≥ 2⁴⁹ + 0.5 is x ≥ 2⁴⁹ + 1.
        #expect(try CPModel(row([1, 1], upper: Double(k) + 0.5, xl: xl, xu: xu)).linRHS == [k])
        #expect(try CPModel(row([1, 1], lower: Double(k) + 0.5, xl: xl, xu: xu)).linRHS == [-(k + 1)])
        // Control: the same at 2²⁰.
        let small = Int64(1) << 20
        let sl = [Double(small - 4), 0]
        let su = [Double(small + 4), 0]
        #expect(try CPModel(row([1, 1], upper: Double(small) + 0.5, xl: sl, xu: su)).linRHS == [small])
        #expect(try CPModel(row([1, 1], lower: Double(small) + 0.5, xl: sl, xu: su)).linRHS == [-(small + 1)])
    }

    /// a·x ≤ 5a − 1 is x ≤ 4 and a·x ≥ 5a + 1 is x ≥ 6, whatever a is: dividing the row by a
    /// must not turn the missing unit into a fraction small enough to be taken for noise.
    private func checkDividedRows(_ divisors: [Int64]) throws {
        for a in divisors {
            let coefficient = Double(a)
            #expect(Int64(exactly: coefficient) == a)
            let upper = try CPModel(row([coefficient], upper: Double(5 * a - 1), xl: [0], xu: [10]))
            #expect(upper.linRHS == [4], "\(a)·x ≤ 5·\(a) − 1")
            let lower = try CPModel(row([coefficient], lower: Double(5 * a + 1), xl: [0], xu: [10]))
            #expect(lower.linRHS == [-6], "\(a)·x ≥ 5·\(a) + 1")
            let two = try CPModel(row([coefficient, coefficient], upper: Double(5 * a - 1), xl: [0, 0], xu: [10, 10]))
            #expect(two.linRHS == [4], "\(a)·(x + y) ≤ 5·\(a) − 1")
        }
    }

    @Test func aRowDividedByItsCommonDivisorKeepsItsRemainder() throws {
        try checkDividedRows([999_999_999, 1_000_000_000, 1_000_000_001, (Int64(1) << 40) + 1])
        // Control: a divisor below 1e9 always worked.
        try checkDividedRows([7, 99_999_999])
    }

    /// Row sides between 2⁵³ and the activity limit of 2⁶¹ are integers too.
    @Test func rowSidesBeyondTwoToThe53AreReadExactly() throws {
        // (2⁴⁰ + 1)·x ≤ (2⁴⁰ + 1)·900000 − 32 with x ≤ 10⁶: x ≤ 899999.
        let a = (Int64(1) << 40) + 1
        let side: Int64 = 989_560_464_999_299_968
        #expect(side == a * 900_000 - 32 && Int64(exactly: Double(side)) == side)
        let model = try CPModel(row([Double(a)], upper: Double(side), xl: [0], xu: [1_000_000]))
        #expect(model.linRHS == [899_999])
        // Control: a side about half a divisor short of a multiple was never taken for one.
        let half: Int64 = 989_559_915_243_486_080
        #expect(half / a == 899_999 && Int64(exactly: Double(half)) == half)
        let control = try CPModel(row([Double(a)], upper: Double(half), xl: [0], xu: [1_000_000]))
        #expect(control.linRHS == [899_999])
    }

    /// The LP propagator forms its rows from the same integers.
    @Test func theRelaxationUsesTheSameSides() throws {
        let k = Int64(1) << 52
        let wide = row([1, 1], lower: Double(k + 1), upper: Double(k + 5), xl: [Double(k), 0], xu: [Double(k + 20), 10])
        let wideModel = try CPModel(wide)
        let data = try #require(RelaxationData(problem: wide, model: wideModel))
        #expect(data.rowLower == [k + 1])
        #expect(data.rowUpper == [k + 5])
        let divided = row([1e9, 1e9], lower: 2e9 + 1, upper: 5e9 - 1, xl: [0, 0], xu: [10, 10])
        let dividedModel = try CPModel(divided)
        let reduced = try #require(RelaxationData(problem: divided, model: dividedModel))
        #expect(reduced.rowLower == [3])
        #expect(reduced.rowUpper == [4])
        // Control.
        let small = row([2, 2], lower: 3, upper: 9, xl: [0, 0], xu: [10, 10])
        let smallModel = try CPModel(small)
        let plain = try #require(RelaxationData(problem: small, model: smallModel))
        #expect(plain.rowLower == [2] && plain.rowUpper == [4])
    }

    // MARK: Solves

    /// The point of a result as integers, and whether it satisfies the bounds and the one row
    /// of `lp` in exact Int64 arithmetic. The data of these models are integers below 2⁵³.
    private func exactlyFeasible(_ primal: [Double], in lp: CompiledLP) -> Bool {
        var activity: Int64 = 0
        let coefficients = lp.aT.values
        for j in 0..<lp.n {
            guard let x = Int64(exactly: primal[j]), let lo = Int64(exactly: lp.xl[j]), let hi = Int64(exactly: lp.xu[j]),
                  let a = Int64(exactly: coefficients[j]), x >= lo, x <= hi
            else { return false }
            activity += a * x
        }
        if lp.rl[0].isFinite, activity < Int64(exactly: lp.rl[0])! { return false }
        if lp.ru[0].isFinite, activity > Int64(exactly: lp.ru[0])! { return false }
        return true
    }

    /// x is fixed at k + 1 and x + y ≤ k + 1, so y = 0 is the only feasible value: maximizing
    /// y gives 0. With either bound of x or the row side moved outward it gives more.
    private func checkFixedColumn(exponent: Int64) async throws {
        let k = Int64(1) << exponent
        let fixed = Double(k + 1)
        let lp = row([1, 1], upper: fixed, xl: [fixed, 0], xu: [fixed, 10], cost: [0, -1], sense: .maximize)
        for strategy in [CPSAT(deterministic: true), CPSAT(lpPropagator: false, deterministic: true)] {
            let analysis = try await strategy.solve(lp)
            #expect(analysis.status == .optimal)
            #expect(analysis.objectiveValue == 0, "2^\(exponent): objective \(String(describing: analysis.objectiveValue))")
            #expect(analysis.primal == [fixed, 0])
            #expect(exactlyFeasible(analysis.primal ?? [], in: lp), "2^\(exponent): the point is infeasible")
        }
    }

    @Test func aColumnFixedAtALargeValueStaysThere() async throws {
        for exponent in [50, 52] as [Int64] { try await checkFixedColumn(exponent: exponent) }
        // Control.
        try await checkFixedColumn(exponent: 48)
    }

    /// x ∈ [k, k + 20], y ∈ [0, 10]. With x + y ≤ k + 1 the largest y is 1; with
    /// x − y = k + 1 the smallest y is 0, at x = k + 1.
    private func checkBindingRows(exponent: Int64) async throws {
        let k = Int64(1) << exponent
        let xl = [Double(k), 0]
        let xu = [Double(k + 20), 10]
        let upper = row([1, 1], upper: Double(k + 1), xl: xl, xu: xu, cost: [0, -1], sense: .maximize)
        let equality = row([1, -1], lower: Double(k + 1), upper: Double(k + 1), xl: xl, xu: xu, cost: [0, 1])
        for strategy in [CPSAT(deterministic: true), CPSAT(lpPropagator: false, deterministic: true)] {
            let first = try await strategy.solve(upper)
            #expect(first.status == .optimal)
            #expect(first.objectiveValue == 1, "2^\(exponent): max y is \(String(describing: first.objectiveValue))")
            #expect(exactlyFeasible(first.primal ?? [], in: upper), "2^\(exponent): x + y ≤ k + 1 is violated")
            let second = try await strategy.solve(equality)
            #expect(second.status == .optimal)
            #expect(second.objectiveValue == 0)
            #expect(exactlyFeasible(second.primal ?? [], in: equality), "2^\(exponent): x − y = k + 1 is violated")
        }
    }

    @Test func rowSidesOfLargeMagnitudeBindWhereTheyAre() async throws {
        for exponent in [50, 52] as [Int64] { try await checkBindingRows(exponent: exponent) }
        // Control.
        try await checkBindingRows(exponent: 48)
    }
}
