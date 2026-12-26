// The repair of `aChainOfImpliedFreeColumnsKeepsItsFirstBound` (`PresolveGrowthRepairFindingTests`
// of ZTronLPCoreTests), through the engine with its default options.

import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct PresolveGrowthRepairTests {
    /// Ten links `x_i = 10·x_{i+1} − 9`, the last column in [1, 2], every other lower bound 9e-8
    /// above what the next column's implies, beside `x_10 + z ≤ 3`: minimize x_0 − z. The default
    /// solve answered −1 at x_0 = 1, "optimal" and without a warning; x_0 ≥ 100.99999997 is a
    /// bound of the model, and the optimum is 98.99999998 (without presolve; HiGHS 1.16.1 with
    /// presolve and without).
    @Test func theDefaultSolveKeepsTheBoundsOfAChain() async throws {
        let t = 10
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<t { entries += [(i, i, 1), (i, i + 1, -10)] }
        entries += [(t, t, 1), (t, t + 1, 1)]
        var lower = [Double](repeating: 0, count: t + 2)
        var upper = [Double](repeating: 10, count: t + 2)
        (lower[t], upper[t]) = (1, 2)
        for i in (0..<t).reversed() { (lower[i], upper[i]) = (10 * lower[i + 1] - 9 + 0.9e-7, 10 * upper[i + 1] - 9) }
        var c = [Double](repeating: 0, count: t + 2)
        (c[0], c[t + 1]) = (1, -1)
        let side = [Double](repeating: -9, count: t)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: t + 1, cols: t + 2, entries), c: c, c0: 0, sense: .minimize,
            xl: lower, xu: upper, rl: side + [-.infinity], ru: side + [3], integerColumns: [])
        let answer = try await Simplex().solve(lp)
        #expect(answer.status == .optimal)
        let x = try #require(answer.primal)
        let objective = try #require(answer.objectiveValue)
        #expect(abs(objective - 98.99999998437184) <= 1e-6, "\(objective), x_0 = \(x[0]) for x_0 ≥ \(lower[0])")
        #expect(lp.maxViolation(at: x).bounds <= 1.001e-7, "\(lp.maxViolation(at: x))")
    }
}
