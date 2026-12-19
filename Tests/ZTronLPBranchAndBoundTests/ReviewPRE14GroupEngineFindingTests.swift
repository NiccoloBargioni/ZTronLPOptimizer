// Closing review of group PRE-14 (2026-12-14), found on the way: the engines', not rule
// P7's. Bare failing tests: red on purpose, nothing is repaired.
//
// 1. Seed 2355 of the review's families. Two rows, the second −0.002 times the first to
//    9e-11: `2.49999995 ≤ row 0 ≤ 2.5` and `row 1 ≤ −0.00500000015`, which asks row 0 for
//    2.500000075. The point (−57.142857142857146, 10, 10) is within 1.5e-10 of both rows.
//    The dual simplex without presolve answers "infeasible" and returns that point. With
//    the default presolve rule P7 moves the end and the answer is "optimal" at it; the
//    default rules without rule P7 leave the engine its "infeasible" (7 of 3,000 families).
// 2. `1048576x + 1048576y ≥ 524288`, `x + y ≥ 1 + 5e-10`, `512x + 512(1 + 2⁻³⁰)y ≤ 512`,
//    x, y ≥ 0, cost x + y: the point (1, 0) is within 5e-10 of every row. Both simplex
//    methods answer "optimal" with and without presolve; the interior point answers
//    "infeasible" with and without presolve. (HiGHS: optimal without its presolve,
//    infeasible with it.)

import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex

@Suite struct ReviewPRE14GroupEngineFindingTests {
    static let inf = Double.infinity

    static func lp(_ rows: [[Double]], rl: [Double], ru: [Double], c: [Double], xl: [Double], xu: [Double]) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) }
        }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    @Test func theDualSimplexWithoutPresolveDoesNotCallAPointWithinTheToleranceInfeasible() async throws {
        let lp = Self.lp(
            [[-0.35, -0.25, -1.5], [0.0007, 0.000499999999955, 0.003]], rl: [2.49999995, -Self.inf], ru: [2.5, -0.00500000015],
            c: [1, 0.5, 1], xl: [-10000, 0, 0], xu: [10000, 10, 10])
        let violation = lp.maxViolation(at: [-57.142857142857146, 10, 10])
        try #require(violation.rows <= 2e-10 && violation.bounds == 0, "\(violation)")
        let answer = try await Simplex(.dual, presolve: false).solve(lp)
        #expect("\(answer.status)" == "optimal", "\(answer.status)")
    }

    @Test func theInteriorPointFindsAPointTheSimplexFinds() async throws {
        let lp = Self.lp(
            [[1_048_576, 1_048_576], [1, 1], [512, 512 * (1 + 0x1p-30)]], rl: [524_288, 1 + 5e-10, -Self.inf],
            ru: [Self.inf, Self.inf, 512], c: [1, 1], xl: [0, 0], xu: [Self.inf, Self.inf])
        let violation = lp.maxViolation(at: [1, 0])
        try #require(violation.rows <= 6e-10 && violation.bounds == 0, "\(violation)")
        let simplex = try await Simplex(.dual, presolve: false).solve(lp)
        try #require("\(simplex.status)" == "optimal")
        let answer = try await InteriorPoint(presolve: false).solve(lp)
        #expect("\(answer.status)" == "optimal", "\(answer.status)")
    }
}
