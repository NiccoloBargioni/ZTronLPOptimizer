import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

// Row DEF-04.10 (specification v0.2 §13.4): the portfolio checks the point of its winner
// against the problem it was given.

/// A strategy that returns a prepared record at once.
private struct Prepared: SolverStrategy {
    let name: String
    let record: SolveRecord

    var engineName: String { name }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord { record }
}

@Suite struct PortfolioFinalCheckTests {
    static let failure = SolveStatus.numericalFailure("the returned point failed its final check")
    static let description = DefenseEvent.Kind.finalCheckFailed.description

    /// 20 binary columns under 6 knapsack rows, a maximization; the origin is feasible.
    static let mip = InstanceGenerator.randomMILP(rows: 6, columns: 20, seed: 12)

    @Test func thePortfolioChecksItsWinner() async throws {
        let mip = Self.mip
        // Every binary at 2: above its bound. The stub calls it optimal.
        let outside = [Double](repeating: 2, count: mip.n)
        let stub = Prepared(
            name: "stub",
            record: SolveRecord(status: .optimal, objectiveValue: mip.objective(at: outside), primal: outside))
        let refused = try await Portfolio([stub]).solve(mip)
        #expect(refused.status == Self.failure, "\(refused.status)")
        #expect(refused.defenses.map(\.kind) == [.finalCheckFailed], "\(refused.defenses)")
        #expect(refused.winner == "stub")
        #expect(refused.primal == nil, "the refused point is not returned")
        #expect(refused.objectiveValue == nil, "nor its objective")
        #expect(refused.warnings.filter { $0.contains(Self.description) }.count == 1, "\(refused.warnings)")

        // A clean portfolio records none: the package's two searches, and a stub with a point
        // of the model and its objective (the check does not ask whether it is the best one).
        let clean = try await Portfolio([BranchAndBound(engine: Simplex(.dual)), CPSAT()]).solve(mip)
        #expect(clean.status == .optimal, "\(clean.status)")
        #expect(clean.primal != nil)
        #expect(clean.defenses.isEmpty, "\(clean.defenses)")
        #expect(!clean.warnings.contains { $0.contains(Self.description) }, "\(clean.warnings)")

        let origin = [Double](repeating: 0, count: mip.n)
        let honest = Prepared(name: "honest", record: SolveRecord(status: .optimal, objectiveValue: 0, primal: origin))
        let kept = try await Portfolio([honest]).solve(mip)
        #expect(kept.status == .optimal, "\(kept.status)")
        #expect(kept.primal == origin)
        #expect(kept.objectiveValue == 0)
        #expect(kept.defenses.isEmpty, "\(kept.defenses)")
    }

    @Test func aWinnerWithAnotherPointsObjectiveIsRefused() async throws {
        // The origin is a point of the model; its objective is 0, and the stub reports 1.
        let mip = Self.mip
        let origin = [Double](repeating: 0, count: mip.n)
        let stub = Prepared(name: "stub", record: SolveRecord(status: .optimal, objectiveValue: 1, primal: origin))
        let refused = try await Portfolio([stub]).solve(mip)
        #expect(refused.status == Self.failure, "\(refused.status)")
        #expect(refused.defenses.map(\.kind) == [.finalCheckFailed], "\(refused.defenses)")
        #expect(refused.primal == nil)
    }

    @Test func aWinnerWithoutAPointIsNotChecked() async throws {
        let stub = Prepared(name: "stub", record: SolveRecord(status: .infeasible))
        let analysis = try await Portfolio([stub]).solve(Self.mip)
        #expect(analysis.status == .infeasible)
        #expect(analysis.defenses.isEmpty, "\(analysis.defenses)")
    }

    @Test func theWinnersOwnEventsStayBesideTheChecks() async throws {
        // The winner reports an event of its own; the portfolio adds its check's behind it.
        let mip = Self.mip
        let own = DefenseEvent(kind: .governorLimit, detail: "the stub's own")
        let outside = [Double](repeating: 2, count: mip.n)
        let stub = Prepared(
            name: "stub",
            record: SolveRecord(
                status: .optimal, objectiveValue: mip.objective(at: outside), primal: outside, defenses: [own]))
        let refused = try await Portfolio([stub]).solve(mip)
        #expect(refused.defenses.first == own, "\(refused.defenses)")
        #expect(refused.defenses.map(\.kind) == [.governorLimit, .finalCheckFailed], "\(refused.defenses)")
    }

    @Test func theListenerIsToldTheFailure() async throws {
        // `.finished` carries the status the portfolio returns, not the winner's.
        let mip = Self.mip
        let outside = [Double](repeating: 2, count: mip.n)
        let stub = Prepared(
            name: "stub",
            record: SolveRecord(status: .optimal, objectiveValue: mip.objective(at: outside), primal: outside))
        var context = SolveContext()
        let stream = context.makeEventStream()
        let refused = try await Portfolio([stub]).solve(mip, context: context)
        var finished: [SolveStatus] = []
        for await event in stream {
            if case .finished(let status, _) = event { finished.append(status) }
        }
        #expect(refused.status == Self.failure)
        #expect(finished == [Self.failure], "\(finished)")
    }
}
