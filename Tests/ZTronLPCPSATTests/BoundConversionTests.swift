// How column bounds and row sides become integers (specification §10.1): exactly for an
// integer of any accepted magnitude, inward for a fraction, and never outward by more than
// `CPModel.boundSnap`. Findings A5-01 and B5-01.

import Testing
import ZTronLPCore
@testable import ZTronLPCPSAT

@Suite struct BoundConversionTests {
    private let p50 = 1_125_899_906_842_624.0   // 2⁵⁰
    private let p52 = 4_503_599_627_370_496.0   // 2⁵²
    private let inf = Double.infinity

    /// A pure integer problem from dense rows.
    private func problem(
        rows: [(coefficients: [Double], lower: Double, upper: Double)], xl: [Double], xu: [Double],
        cost: [Double]? = nil, maximize: Bool = false
    ) -> CompiledLP {
        let n = xl.count
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.coefficients.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        let a = rows.isEmpty ? SparseCSC(rows: 0, cols: n) : SparseCSC.fromTriplets(rows: rows.count, cols: n, entries)
        let zeros = [Double](repeating: 0, count: n)
        // `CompiledLP.c` is the minimization form; `withObjective` takes the cost in the model's own sense.
        return CompiledLP(
            a: a, c: zeros, sense: maximize ? .maximize : .minimize,
            xl: xl, xu: xu, rl: rows.map { $0.lower }, ru: rows.map { $0.upper },
            integerColumns: (0..<n).map { Int32($0) }
        ).withObjective(cost ?? zeros)
    }

    // MARK: The defect

    @Test func columnBoundsOfLargeMagnitudeAreExact() throws {
        try checkColumnBounds()
    }

    @Test func rowSidesOfLargeMagnitudeAreExact() throws {
        try checkRowSides()
    }

    @Test func anOptimumLiesInsideLargeColumnBounds() async throws {
        try await checkSolvesInsideColumnBounds()
    }

    @Test func anOptimumSatisfiesLargeRowSides() async throws {
        try await checkSolvesInsideRows()
    }

    private func checkColumnBounds() throws {
        let model = try CPModel(problem(rows: [], xl: [p52 + 1, p50 + 3, -(p52 + 10)], xu: [p52 + 10, p50 + 8, -(p52 + 1)]))
        #expect(model.lower == [4_503_599_627_370_497, 1_125_899_906_842_627, -4_503_599_627_370_506])
        #expect(model.upper == [4_503_599_627_370_506, 1_125_899_906_842_632, -4_503_599_627_370_497])
    }

    private func checkRowSides() throws {
        let upper = try CPModel(problem(rows: [([1, 1], -inf, p52 + 1)], xl: [0, 0], xu: [p52 + 3, 10]))
        #expect(upper.linRHS == [4_503_599_627_370_497])
        // B5-01 M2b: an equality is two rows, Σ ≤ U and −Σ ≤ −L.
        let equality = try CPModel(problem(rows: [([1, -1], p52 + 1, p52 + 1)], xl: [0, 0], xu: [p52 + 3, 10]))
        #expect(equality.linRHS == [4_503_599_627_370_497, -4_503_599_627_370_497])
        // A5-01 (d): (2⁴⁰+1)·x ≤ 989560464999299968. 900000 exceeds the side by 32, a quarter of the distance
        // between two doubles there, and the side is read as 900000 steps since 2026-12-24 (it was [899_999], the last
        // multiple within the side as stored; HiGHS 1.16.1 has 900000). 1,024 units further in it is 899999.
        let divided = try CPModel(problem(rows: [([1_099_511_627_777], -inf, 989_560_464_999_299_968)], xl: [0], xu: [1_000_000]))
        #expect(divided.linRHS == [900_000])
        let further = try CPModel(problem(rows: [([1_099_511_627_777], -inf, 989_560_464_999_298_944)], xl: [0], xu: [1_000_000]))
        #expect(further.linRHS == [899_999])
    }

    private func checkSolvesInsideColumnBounds() async throws {
        for (lower, upper) in [(p52 + 1, p52 + 10), (p50 + 3, p50 + 8)] {
            let low = try await CPSAT().solve(problem(rows: [], xl: [lower], xu: [upper], cost: [1]))
            #expect(low.status == .optimal)
            #expect(low.primal == [lower])
            #expect(low.objectiveValue == lower)
            // The constant keeps |objective| below 10. Without it the relative gap (1e-4 of
            // |objective|, about 1e11 here) lets the search stop at any point inside the bounds.
            let high = try await CPSAT(deterministic: true).solve(
                problem(rows: [], xl: [lower], xu: [upper], maximize: true).withObjective([1], constant: -upper))
            #expect(high.primal == [upper])
        }
    }

    private func checkSolvesInsideRows() async throws {
        // x is fixed at 2⁵²+1, so x + y ≤ 2⁵²+1 leaves y = 0.
        let fixed = problem(
            rows: [([1, 1], -inf, p52 + 1)], xl: [p52 + 1, 0], xu: [p52 + 1, 10], cost: [0, 1], maximize: true)
        for strategy in [CPSAT(deterministic: true), CPSAT(lpPropagator: false, deterministic: true)] {
            let analysis = try await strategy.solve(fixed)
            #expect(analysis.status == .optimal)
            #expect(analysis.primal == [p52 + 1, 0])
            #expect(analysis.objectiveValue == 0)
        }
        // B5-01 D4g': the row, not the column bound, limits x.
        let capped = problem(rows: [([1], -inf, p50 + 5)], xl: [p50], xu: [p50 + 8], cost: [1], maximize: true)
        #expect(try await CPSAT(deterministic: true).solve(capped).primal == [p50 + 5])
    }

    // MARK: Control

    @Test func smallBoundsAndSidesRoundAsBefore() throws {
        let columns = try CPModel(problem(rows: [], xl: [0.5, -2.5, 2.0000000001], xu: [3.7, 2.2, 5]))
        #expect(columns.lower == [1, -2, 2])
        #expect(columns.upper == [3, 2, 5])
        func side(_ coefficients: [Double], _ lower: Double, _ upper: Double, xu: Double) throws -> [Int64] {
            let n = coefficients.count
            return try CPModel(problem(
                rows: [(coefficients, lower, upper)], xl: [Double](repeating: 0, count: n),
                xu: [Double](repeating: xu, count: n))).linRHS
        }
        #expect(try side([1, 1, 1], -inf, 2.9999999999, xu: 3) == [3])    // within 1e-9 of 3
        #expect(try side([1, 1, 1], -inf, 2.99999999, xu: 3) == [2])      // 1e-8 short of 3
        #expect(try side([2, 2], 3, inf, xu: 3) == [-2])                  // x + y ≥ 2
        #expect(try side([0.1, 0.1], -inf, 0.7, xu: 10) == [7])
        #expect(try side([0.1, 0.1], 0.7, inf, xu: 10) == [-7])
    }
}

@Suite struct ScaledFloorTests {
    @Test func integersStayAndFractionsRoundInward() {
        #expect(CPModel.scaledFloor(2.7, scale: 1) == 2)
        #expect(CPModel.scaledFloor(-1.2, scale: 1) == -2)
        #expect(CPModel.scaledFloor(2.9999999999, scale: 1) == 3)
        #expect(CPModel.scaledFloor(2.99999999, scale: 1) == 2)
        #expect(CPModel.scaledFloor(4_503_599_627_370_497, scale: 1) == 4_503_599_627_370_497)      // 2⁵² + 1
        #expect(CPModel.scaledFloor(-4_503_599_627_370_497, scale: 1) == -4_503_599_627_370_497)
        #expect(CPModel.scaledFloor(9_007_199_254_740_991, scale: 1) == 9_007_199_254_740_991)      // 2⁵³ − 1
        #expect(CPModel.scaledFloor(0.7, scale: 10) == 7)
        #expect(CPModel.scaledFloor(-0.7, scale: 10) == -7)
        #expect(CPModel.scaledFloor(1.2, scale: 10, divisor: 5) == 2)
        #expect(CPModel.scaledFloor(-3, scale: 1, divisor: 2) == -2)       // ⌊−1.5⌋
    }

    @Test func sidesBeyondTwoToThe53() {
        #expect(CPModel.scaledFloor(989_560_464_999_299_968, scale: 1, divisor: 1_099_511_627_777) == 899_999)
        #expect(CPModel.scaledFloor(1e17, scale: 10) == 1_000_000_000_000_000_000)
        #expect(CPModel.scaledFloor(1e18, scale: 10) == .max)
        #expect(CPModel.scaledFloor(-1e18, scale: 10) == .min)
        #expect(CPModel.scaledFloor(-.infinity, scale: 1) == .min)
    }
}
