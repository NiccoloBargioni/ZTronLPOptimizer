import Testing
import ZTronLPCore
import ZTronLPSimplex
@testable import ZTronLPInteriorPoint

/// Twin of `CrossoverUnboundedClaimTests.findingF1TheInteriorPointWithdrawsATrueClaim`, which is
/// left as it is and is red since the repair of group DEF-01's finding I: the crossover's engine
/// proves a ray whose fall is too small for `CompiledLP.rayCheck` in whole numbers, and where the
/// iterations do not converge its claim is the answer (specification v0.2 §4.1).
@Suite struct UnboundedClaimInteriorPointTwinTests {
    @Test func theInteriorPointKeepsATrueClaimOfItsCrossover() async throws {
        let models: [(c: Double, k: Double, equality: Bool)] = [
            (1e-5, 1e3, true), (1e-5, 1e3, false), (1e-3, 1e5, true), (0.05, 1e6, true),
        ]
        for (c, k, equality) in models {
            let lp = CrossoverUnboundedClaimTests.dense(
                c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [equality ? 0 : .infinity])
            for presolve in [true, false] {
                let answer = try await InteriorPoint(presolve: presolve).solve(lp)
                let label = "cost \(c), ratio \(k), presolve \(presolve)"
                #expect(answer.status == .unbounded, "\(label): \(answer.status)")
                #expect(answer.crossover?.primalRay == [1, k], "\(label): \(String(describing: answer.crossover?.primalRay))")
            }
        }
    }
}
