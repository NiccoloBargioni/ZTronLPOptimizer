import Testing
@testable import ZTronLPCore
import ZTronLPSimplex

/// Met while the finding of `CertifiedPostsolveNodeTests` was repaired, not repaired: open, low.
@Suite struct CertifiedPostsolveNodeFindingTests {
    /// The second solve of step DEF-01.4 runs without scaling (§13.1 asks for one "without presolve").
    /// Node 51 of `both8Parallel` 21 again, with the bound 0 of a column that rests on it written as
    /// a row, and the dual that the postsolve restores for that row turned: the answer is wrong,
    /// the second solve starts from its basis, which is optimal, and what it answers instead is
    /// below the optimum by 0.8 %, within the absolute tolerances of a problem with a row of size
    /// 1e-3. `Simplex(_, presolve: false)`, which scales, answers the optimum. It takes a postsolve
    /// that is wrong to get there, and no rule is known to make one.
    @Test func theSecondSolveIsNoFurtherFromTheOptimumThanTheFirst() async throws {
        let node = try #require(CertifiedPostsolveNodeTests.nodes.first { $0.number == 51 })
        let lp = node.relaxation()
        let vertex = try await Simplex(.primal, presolve: false).solve(lp)
        let costs = try #require(vertex.reducedCosts)
        let column = try #require(
            (0..<lp.n).filter { vertex.basis.status[$0] == .atLower && lp.xl[$0] == 0 && lp.xu[$0] == .infinity }
                .max { costs[$0] < costs[$1] })
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { entries.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p])) }
        }
        entries.append((lp.m, column, 1))
        var xl = lp.xl
        xl[column] = -.infinity
        let withRow = CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m + 1, cols: lp.n, entries), c: lp.c, xl: xl, xu: lp.xu, rl: lp.rl + [0],
            ru: lp.ru + [.infinity], integerColumns: [])
        let presolve = Presolve.run(withRow, tolerances: .default, mode: .full)
        let step = try #require(presolve.steps.firstIndex { Presolve.restoredDualRow(of: $0) == lp.m })
        var strategy = Simplex(.primal)
        let healthy = try await strategy.solve(withRow)
        #expect(healthy.postsolveRepairs == 0 && abs((healthy.objectiveValue ?? .nan) - node.optimum) <= 1e-7 * node.optimum)
        strategy.presolveOptions.postsolveFault = .flipDual(step: step)
        let answer = try await strategy.solve(withRow)
        try #require(answer.postsolveRepairs == 1, "\(String(describing: answer.postsolveViolation))")
        let value = answer.objectiveValue ?? .nan
        #expect(
            answer.status == .optimal && abs(value - node.optimum) <= 1e-6 * node.optimum,
            "\(answer.status) with \(value), the optimum is \(node.optimum)")
    }
}
