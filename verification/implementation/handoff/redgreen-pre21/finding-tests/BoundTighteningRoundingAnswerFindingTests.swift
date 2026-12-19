import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// The finding of `ZTronLPCoreTests/BoundTighteningRoundingFindingTests` as an answer of the
/// solver (session, PRE-21, 2026-12-14; kept red on purpose once `.boundTightening` is among
/// the default rules, PRE-21.6): maximize x subject to `a·x + y ≤ ru`, x integer in
/// [0, 1e9], y in [yl, 10]. The optimum is x = 60 242 702 (exact arithmetic; HiGHS 1.16.1
/// answers it with and without its presolve). With M1's absolute snap of 1e-9 the root
/// presolve leaves x ≤ 60 242 701 and branch and bound answers one less.
@Suite struct BoundTighteningRoundingAnswerFindingTests {
    @Test func branchAndBoundFindsTheOptimumOfTheRoundingModel() async throws {
        let (k, a, yl, ru) = (60_242_702.0, 10.170741928084277, 0.0006026648185619293, 612712975.0930892)
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, a), (0, 1, 1.0)]), c: [-1, 0],
            sense: .maximize, xl: [0, yl], xu: [1e9, 10], rl: [-.infinity], ru: [ru], integerColumns: [0])
        for engine in [Simplex(.primal), Simplex(.dual)] {
            let analysis = try await BranchAndBound(engine: engine).solve(lp)
            #expect(analysis.status == .optimal)
            #expect(analysis.objectiveValue == k, "branch and bound answers \(String(describing: analysis.objectiveValue)), the optimum is \(k)")
            print("PRE-21 rounding finding, branch and bound (\(engine.method)): status \(analysis.status), objective \(String(describing: analysis.objectiveValue))")
        }
    }
}
