// Open findings of the closing review of group SPX-04 (the node hot start, specification v0.2
// §5.11) on the engine, each as a test that fails until the finding is settled. The findings
// that need a search are in `Tests/ZTronLPBranchAndBoundTests/NodeHotStartReviewFindingTests.swift`.

import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct HotStartReviewFindingTests5 {
    /// Finding 3 (low, a sentence). Specification v0.2 §5.11 says of the hot start: "the
    /// engine keeps `head`, the factorization with its updates, and the DSE weights", and row
    /// SPX-04.3 says the same ("keep `head`, the factorization with its updates and the DSE
    /// weights").
    ///
    /// What happens instead: the weights are kept only when every exchange since they were
    /// last set to 1 updated them. After pivots of the primal method (and after the push of
    /// crossover) a hot start sets every weight to 1 (`keepFactorization(takingStatusesOf:)`,
    /// `SimplexEngine+Driver.swift` 105–108, on `dualWeightsStale`), as built in step SPX-04.3
    /// and as the green test `HotStartTests.weightsLeftBehindByPrimalPivotsBeginAgainFromOne`
    /// holds. Here: a model of 10 rows and 24 columns (seed 11), the root by the dual method,
    /// a child by the primal method, then the hot start of that child's child: the weights
    /// the engine held before the start are not the ones it holds after it.
    ///
    /// The code is right and the two sentences are not: nothing is to be repaired in
    /// `Sources/`.
    @Test func aHotStartKeepsTheDualWeights() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 10, columns: 24, seed: 11, integerFraction: 0.6, upper: 3, integralData: false)
        var engine = Simplex(.dual, perturbation: .off).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        try #require(root.status == .optimal)
        let isInteger = lp.integerMask()
        let column = try #require((0..<lp.n).first { isInteger[$0] && Swift.abs(root.x[$0] - root.x[$0].rounded()) > 1e-6 })
        let up = BoundChange(column: Int32(column), lower: root.x[column].rounded(.up), upper: lp.xu[column])

        let child = try await engine.run(
            method: .primal, warmStart: .incremental(parent: root.basis, changes: [up]), cutoff: nil, iterationLimit: 10_000,
            gate: &gate)
        // The controls: the child started hot and pivoted, and the weights are not all 1.
        try #require(engine.hotStarts == 1 && child.iterations > 0)
        let before = engine.dse
        try #require(before.contains { $0 != 1 })

        engine.prepare(.incremental(parent: child.basis, changes: [up]))
        try #require(engine.hotStarts == 2)
        let after = engine.dse
        let moved = zip(before, after).filter { $0 != $1 }.count
        #expect(after == before, "\(moved) of \(before.count) dual weights changed at a hot start; all are 1 now: \(after.allSatisfy { $0 == 1 })")
    }
}
