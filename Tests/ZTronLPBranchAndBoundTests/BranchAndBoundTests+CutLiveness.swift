// A stop inside the cut loop (specification v0.2 §6.8; row CUT-16.2).

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

extension BranchAndBoundCutWiringTests {
    /// Row CUT-16.2. Whatever instant the deadline falls on (before the root LP, inside the
    /// loop, in the tree), the answer is a status of the search: the incumbent's `.feasible`,
    /// `.noSolution` or `.optimal` where the search finished, with the reason of the stop, and
    /// never a thrown error or a numerical failure. At least one limit has to stop the search.
    @Test func aDeadlineInsideTheCutLoopGivesASearchStatus() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 14, columns: 70, seed: 4242, upper: 1)
        var stopped = 0
        for limit in [0.0, 1e-4, 3e-4, 1e-3, 3e-3, 1e-2, 3e-2, 0.1, 0.3] {
            var context = SolveContext()
            context.timeLimit = limit
            let analysis = try await BranchAndBound(cuts: .default).solve(lp, context: context)
            switch analysis.status {
            case .feasible(stoppedBy: let reason), .noSolution(stoppedBy: let reason):
                stopped += 1
                #expect(reason == .timeLimit, "limit \(limit): \(reason)")
            case .optimal: break
            default: Issue.record("limit \(limit): \(analysis.status)")
            }
        }
        #expect(stopped >= 5, "\(stopped) of 9 limits stopped the search")
    }
}

extension BranchAndBoundCutWiringTests {
    /// Row CUT-16.5. The same deterministic search with the default cuts, twenty times on three
    /// small models: everything but the seconds is equal in all runs.
    @Test func twentyDeterministicRunsWithCutsAreIdentical() async throws {
        let models = [
            BranchAndBoundCutWiringTests.knapsack(),
            InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: 17, upper: 1),
            BranchAndBoundCutWiringTests.model(7),
        ]
        for (index, lp) in models.enumerated() {
            var first: (line: String, cuts: CutSummary)?
            for run in 0..<20 {
                let a = try await BranchAndBound(cuts: .default, deterministic: true).solve(lp)
                var summary = a.cuts
                summary.seconds = 0
                let history = a.incumbentHistory.map { "\($0.objective)@\($0.node):\($0.source)" }
                let line = "\(a.status) \(String(describing: a.objectiveValue)) \(a.nodesProcessed) \(a.lpIterations) \(history)"
                // The summary by value: the order a dictionary prints in is not part of it.
                if let first {
                    #expect(line == first.line && summary == first.cuts, "model \(index), run \(run): \(line) vs \(first.line)")
                } else {
                    first = (line, summary)
                    #expect(a.cuts.rounds > 0 || index == 2, "model \(index) made no round")
                }
            }
        }
    }
}
