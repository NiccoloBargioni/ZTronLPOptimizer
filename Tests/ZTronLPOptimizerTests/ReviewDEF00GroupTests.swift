import Testing
import ZTronLPTestSupport
@testable import ZTronLPOptimizer

// Review of group DEF-00 (specification v0.2 §13.0): the portfolio and the decorators.

private let reviewDEF00Event = DefenseEvent(kind: .invalidCut, detail: "of the strategy")

/// Answers with its record after `delay` seconds, or when it is cancelled.
private struct ReviewDEF00Stub: SolverStrategy {
    var name = "stub"
    var record: SolveRecord
    var waitsForCancellation = false
    var expected: SolveContext? = nil

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        if waitsForCancellation { try? await Task.sleep(nanoseconds: 20_000_000_000) }
        if let expected {
            #expect(context.audit == expected.audit)
            #expect(context.referenceSolution == expected.referenceSolution)
        }
        return record
    }
}

private func reviewDEF00Problem() -> CompiledLP {
    CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 3), (row: 0, col: 1, value: 2)]),
        c: [-2, -1], xl: [0, 0], xu: [5, 5], rl: [-.infinity], ru: [7], integerColumns: [0, 1])
}

@Suite struct ReviewDEF00GroupFindingTests {
    /// The events of a strategy that did not win are in the portfolio's analysis: `Automatic()`
    /// runs branch and bound beside CP-SAT, and what a defense of the search caught is lost
    /// when CP-SAT concludes first.
    @Test func aPortfolioReportsTheEventsOfTheOthers() async throws {
        let caught = ReviewDEF00Stub(
            name: "search", record: SolveRecord(status: .noSolution(stoppedBy: .cancelled), defenses: [reviewDEF00Event]),
            waitsForCancellation: true)
        let winner = ReviewDEF00Stub(name: "winner", record: SolveRecord(status: .infeasible))
        var context = SolveContext()
        context.threads = 2
        let analysis = try await Portfolio([caught, winner]).solve(reviewDEF00Problem(), context: context)
        #expect(analysis.winner == "winner")
        #expect(analysis.defenses.contains(reviewDEF00Event), "\(analysis.defenses)")
    }
}

@Suite struct ReviewDEF00GroupConfirmationTests {
    @Test func theWinnersEventsReachTheCallerOfAPortfolioAndOfADecorator() async throws {
        var search = BranchAndBound(engine: Simplex(.dual))
        search.plantedDefenses = [reviewDEF00Event]
        let lp = reviewDEF00Problem()
        let portfolio = try await Portfolio([search]).solve(lp)
        #expect(portfolio.defenses == [reviewDEF00Event])
        #expect(AnySolutionAnalysis(portfolio, engine: "p").defenses == [reviewDEF00Event])
        let conditioned = try await Conditioned(search).solve(lp)
        #expect(conditioned.defenses == [reviewDEF00Event])
        let both = try await Conditioned(Portfolio([search])).solve(lp)
        #expect(both.defenses == [reviewDEF00Event])
        #expect(both.warnings.filter { $0.hasPrefix("defense: ") }.count == 1)
    }

    /// The audit switch and the reference solution reach a strategy below a portfolio and a
    /// decorator.
    @Test func theAuditSwitchReachesTheStrategiesBelow() async throws {
        var context = SolveContext()
        context.audit = [.cuts, .prunes]
        context.referenceSolution = [1, 2]
        context.threads = 1
        context.progress = { _ in }
        let first = ReviewDEF00Stub(record: SolveRecord(status: .noSolution(stoppedBy: .timeLimit)), expected: context)
        let second = ReviewDEF00Stub(record: SolveRecord(status: .infeasible), expected: context)
        let analysis = try await Conditioned(Portfolio([first, second])).solve(reviewDEF00Problem(), context: context)
        #expect(analysis.status == .infeasible)
    }

    @Test func aCleanAutomaticSolveReportsNone() async throws {
        for threads in [1, 2] {
            var context = SolveContext()
            context.threads = threads
            let analysis = try await Automatic().solve(reviewDEF00Problem(), context: context)
            #expect(analysis.status == .optimal)
            #expect(analysis.defenses.isEmpty)
        }
    }
}
