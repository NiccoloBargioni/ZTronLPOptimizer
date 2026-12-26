import Testing
import ZTronLPCore
import ZTronLPSimplex

// The sign convention of the reported duals and reduced costs (Analysis.swift): both are
// sensitivities of the objective in the model's own sense, and the logical reduced cost of a
// row equals its dual. Finding A2-07 (refuted) left one hole: no maximization test read a
// nonzero reduced cost.

@Suite struct ReportedDualSignTests {
    /// `sign` = 1: max 3x + 5y + z;  −1: min −3x − 5y − z.  Rows: x ≤ 4, 2y ≤ 12, 3x + 2y + 4z ≤ 18.
    /// Optimum (2, 6, 0), unique and nondegenerate. In the maximization: value 36, shadow
    /// prices (0, 1.5, 1), reduced cost of z = 1 − 4·1 = −3.
    private func check(_ method: Simplex.Method, sign: Double) async throws {
        let lp = denseLP(
            c: [3, 5, 1].map { sign * $0 }, rows: [[1, 0, 0], [0, 2, 0], [3, 2, 4]],
            rl: [-inf, -inf, -inf], ru: [4, 12, 18], sense: sign > 0 ? .maximize : .minimize)
        let expected = [0, 0, -3, 0, 1.5, 1].map { sign * $0 }
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .optimal)
            let objective = try #require(analysis.objectiveValue)
            #expect(abs(objective - sign * 36) < 1e-9)
            let dual = try #require(analysis.dual)
            let reduced = try #require(analysis.reducedCosts)
            try #require(dual.count == 3 && reduced.count == 6)
            for i in 0..<3 {
                #expect(abs(dual[i] - expected[3 + i]) < 1e-9, "dual \(dual), presolve \(presolve)")
            }
            for k in 0..<6 {
                #expect(abs(reduced[k] - expected[k]) < 1e-9, "reduced costs \(reduced), presolve \(presolve)")
            }
        }
    }

    @Test(arguments: bothMethods)
    func maximizationReportsItsOwnSense(_ method: Simplex.Method) async throws {
        try await check(method, sign: 1)
    }

    @Test(arguments: bothMethods)
    func control_minimizationTwin(_ method: Simplex.Method) async throws {
        try await check(method, sign: -1)
    }
}
