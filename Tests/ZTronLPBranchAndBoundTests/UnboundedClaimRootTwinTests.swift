import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// Twin of `UnverifiedRootClaimTests.findingF1BranchAndBoundWithdrawsATrueClaim`, which is left as
/// it is and is red since the repair of group DEF-01's finding I: the engines prove a ray whose
/// fall is too small for `CompiledLP.rayCheck` in whole numbers, so the root LP of these models
/// ends in its claim (specification v0.2 §4.1).
@Suite struct UnboundedClaimRootTwinTests {
    /// Without an integer column the answer is `.unbounded`. With one it is
    /// `.infeasibleOrUnbounded`: the search asks `rayCheck` once more before it looks for a
    /// feasible point (§9.5), and that check refuses the ray for its fall, as its warning says.
    @Test func branchAndBoundKeepsATrueClaimOfItsRoot() async throws {
        let models: [(c: Double, k: Double, equality: Bool)] = [
            (1e-5, 1e3, true), (1e-5, 1e3, false), (1e-3, 1e5, true), (0.05, 1e6, true),
        ]
        for (c, k, equality) in models {
            for integer in [[], [1]] as [[Int]] {
                let lp = denseMIP(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [equality ? 0 : .infinity], integer: integer)
                let expected: SolveStatus = integer.isEmpty ? .unbounded : .infeasibleOrUnbounded
                let primal = try await BranchAndBound().solve(lp)
                let dual = try await BranchAndBound(engine: Simplex(.dual), deterministic: true).solve(lp)
                let interior = try await BranchAndBound(engine: InteriorPoint()).solve(lp)
                let label = "cost \(c), ratio \(k), integer \(integer)"
                #expect(primal.status == expected, "\(label), primal: \(primal.status)")
                #expect(dual.status == expected, "\(label), dual: \(dual.status)")
                #expect(interior.status == expected, "\(label), interior point: \(interior.status)")
                for root in [primal.root, dual.root] {
                    #expect(root.primalRay == [1, k], "\(label): \(String(describing: root.primalRay))")
                }
                for warnings in [primal.warnings, dual.warnings] {
                    #expect(warnings.contains { $0.contains("CompiledLP.rayCheck") } == !integer.isEmpty, "\(label): \(warnings)")
                }
            }
        }
    }
}
