import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPTestSupport

// `InteriorPoint(crossover: .none)` on ill-conditioned models (finding A3-06, README defect 10).
//
// Its `.optimal` is a statement about tolerances: the point holds on the model and the
// objective is proven. It is not a statement about the point, which on these models can be far
// from the only solution, x = 1. The distance is therefore not asserted here.

/// min cᵀx, H·x ≥ H·1, x ≥ 0 on the Hilbert matrix of order n with c = scale·Hᵀ·1. Every dual
/// is `scale`, so every row is active and x = 1 is the only optimum.
private func hilbertCovering(order n: Int, costScale: Double) -> (lp: CompiledLP, optimum: Double, dualNorm: Double) {
    var entries: [(row: Int, col: Int, value: Double)] = []
    var b = [Double](repeating: 0, count: n)
    var c = [Double](repeating: 0, count: n)
    for i in 0..<n {
        for j in 0..<n {
            let value = 1 / Double(i + j + 1)
            entries.append((i, j, value))
            b[i] += value
            c[j] += costScale * value
        }
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: n, cols: n, entries), c: c,
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n),
        rl: b, ru: [Double](repeating: .infinity, count: n))
    return (lp, c.reduce(0, +), costScale * Double(n))
}

@Suite struct InteriorIllConditionedTests {
    @Test func optimalWithoutCrossoverIsAStatementAboutTolerancesOnly() async throws {
        var cases: [(label: String, lp: CompiledLP, optimum: Double, dualNorm: Double)] = []
        for order in 5...7 {
            for scale in [1.0, 1e-6] {
                let built = hilbertCovering(order: order, costScale: scale)
                cases.append(("covering, order \(order), costs × \(scale)", built.lp, built.optimum, built.dualNorm))
            }
        }
        let free = InstanceGenerator.hilbert(order: 5, form: .equalityFree)
        cases.append(("equalities with free columns, order 5", free.lp, free.objective, free.dual.reduce(0) { $0 + abs($1) }))

        let strategy = InteriorPoint(crossover: .none)
        for example in cases {
            let analysis = try await strategy.solve(example.lp)
            switch analysis.status {
            case .optimal:
                let x = try #require(analysis.primal)
                #expect(strategy.unexplainedViolation(at: x, of: example.lp) == 0, "\(example.label)")
                // The gap, and 1e-7 (both feasibility tolerances) times the sizes they act on:
                // the optimal duals, the solution x = 1 and its row activities H·1.
                let sizes = example.dualNorm + Double(example.lp.n) + example.lp.rl.reduce(0) { $0 + abs($1) }
                let allowed = 2e-8 * (1 + abs(example.optimum)) + 1e-7 * sizes
                let objective = try #require(analysis.objectiveValue)
                #expect(
                    abs(objective - example.optimum) <= allowed,
                    "\(example.label): objective \(objective), optimum \(example.optimum), allowed \(allowed)")
                #expect(analysis.finalBasis == nil && analysis.crossover == nil, "\(example.label)")
            case .numericalFailure:
                break
            default:
                Issue.record("\(example.label): \(analysis.status)")
            }
        }
    }
}
