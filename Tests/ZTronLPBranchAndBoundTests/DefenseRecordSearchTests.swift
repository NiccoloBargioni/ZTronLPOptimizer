import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Row DEF-00.6 (specification v0.2 §13.0): an event of the search reaches the analysis.

@Suite struct DefenseRecordSearchTests {
    static let event = DefenseEvent(kind: .pruneNotConfirmed, detail: "planted before the root LP")

    static func check(_ lp: CompiledLP, context: SolveContext = SolveContext(), _ label: String) async throws {
        // Planted twice: the log keeps it once.
        var planted = BranchAndBound(engine: Simplex(.dual))
        planted.plantedDefenses = [event, event]
        let analysis = try await planted.solve(lp, context: context)
        #expect(analysis.defenses == [event], "\(label): \(analysis.defenses)")
        #expect(
            analysis.warnings.filter { $0.contains(event.kind.description) }.count == 1,
            "\(label): \(analysis.warnings)")

        let clean = try await BranchAndBound(engine: Simplex(.dual)).solve(lp, context: context)
        #expect(clean.status == analysis.status, "\(label)")
        #expect(clean.defenses.isEmpty, "\(label)")
        #expect(!clean.warnings.contains { $0.hasPrefix("defense: ") }, "\(label)")
    }

    @Test func theSearchReportsDefenses() async throws {
        // A search with a tree, a pure LP answered at the root, and a solve stopped in the
        // root LP.
        try await Self.check(NodePropagationTests.knapsack(), "knapsack")
        try await Self.check(try NetlibFixtures.load("afiro"), "afiro")
        var stopped = SolveContext()
        stopped.timeLimit = 0
        try await Self.check(NodePropagationTests.knapsack(), context: stopped, "stopped at the root")
    }
}
