// A finding of 2026-12-24 in older code, noticed while the switch of specification v0.2 §13.17
// item 103 was written. Kept as a bare failing test: nothing here is repaired.

import Foundation
import Testing
import ZTronLPBranchAndBound
import ZTronLPCore
import ZTronLPOptimizer
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct OneThreadRecordFindingTests {
    /// LOW. On a model whose columns are all integer the facade runs its search alone where the
    /// run has no thread for each member of the portfolio, and rebuilds the search's record to
    /// put its warning first (`Automatic.adding`). The rebuilt record is made without the count
    /// of final checks: the search checked the point that it returns, once, and the answer of
    /// the facade says that no check ran. (`nodesClosedByPropagation` is left out in the same
    /// place. The facade's search does not propagate at nodes, so no answer of today shows it.)
    /// Fails while the facade's record has another count than the search's own.
    @Test func theOneThreadAnswerKeepsTheSearchsCountOfFinalChecks() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 4, columns: 9, seed: 7_700)
        try #require(Automatic.choice(for: lp) == .integerPortfolio)
        var context = SolveContext()
        context.threads = 1
        context.timeLimit = 60
        let alone = try await BranchAndBound(engine: Simplex(.primal)).solve(lp, context: context)
        try #require(alone.status == .optimal && alone.finalChecks == 1, "\(alone.status), \(alone.finalChecks)")
        let facade = try await Automatic().solve(lp, context: context)
        let record = try #require(facade.unwrap(as: BranchAndBoundAnalysis<SimplexAnalysis>.self))
        #expect(record.status == .optimal && record.objectiveValue == alone.objectiveValue)
        #expect(record.finalChecks == alone.finalChecks, "the facade says \(record.finalChecks), the search \(alone.finalChecks)")
    }
}
