import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint

@Suite struct Pre09ProbesIPM {
    @Test func probeIPMOnAnImprovingColumn() async throws {
        let inf = Double.infinity
        // min x − y, x + y ≤ 10, x ≤ 5 free below, y in [0, 20]
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 1), (0, 1, 1)]), c: [1, -1],
            xl: [-inf, 0], xu: [5, 20], rl: [-inf], ru: [10])
        // the infeasible variant: + y + z >= 5, y + z <= 4, z >= 0
        let bad = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 3, cols: 3, [(0, 0, 1), (0, 1, 1), (1, 1, 1), (1, 2, 1), (2, 1, 1), (2, 2, 1)]),
            c: [1, -1, 0], xl: [-inf, 0, 0], xu: [5, 20, inf], rl: [-inf, 5, -inf], ru: [10, inf, 4])
        for (name, model) in [("unbounded", lp), ("infeasible", bad)] {
            for crossover in [true, false] {
                let ipm = crossover ? InteriorPoint() : InteriorPoint(crossover: .none)
                let a = try await ipm.solve(model)
                print("PROBE IPM \(name) crossover=\(crossover): \(a.status) primal=\(String(describing: a.primal)) warnings=\(a.warnings)")
            }
        }
    }
}
