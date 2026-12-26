import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Review of group DEF-00 (specification v0.2 §13.0): the record of the search.

private let reviewDEF00Event = DefenseEvent(kind: .pruneNotConfirmed, detail: "planted")
private let reviewDEF00EngineEvent = DefenseEvent(kind: .finalCheckFailed, detail: "planted by the fault hook")
private let inf = Double.infinity

/// The dual simplex as a node engine whose workers record one event at every run.
private struct ReviewDEF00PlantedEngine: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine
    let inner = Simplex(.dual)
    /// Told, for every worker, the columns of its problem and the length of the reference.
    var seen: AsyncStream<(columns: Int, reference: Int?)>.Continuation? = nil

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        seen?.yield((lp.n, context.referenceSolution?.count))
        var engine = inner.makeWorker(lp: lp, context: context)
        engine.faults.plantedDefense = true
        return engine
    }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveRoot(&w, gate: &gate)
        #expect(w.defenseLog.events == [reviewDEF00EngineEvent])
        return result
    }
    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }
    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

@Suite struct ReviewDEF00GroupFindingTests {
    /// An event of the engine that solves the root and the nodes is in the search's record.
    @Test func theSearchReportsTheEventsOfItsEngines() async throws {
        let analysis = try await BranchAndBound(engine: ReviewDEF00PlantedEngine(), deterministic: true)
            .solve(NodePropagationTests.knapsack())
        #expect(analysis.status == .optimal)
        #expect(analysis.defenses.contains(reviewDEF00EngineEvent), "\(analysis.defenses)")
    }

    /// The caller is told that events were dropped.
    @Test func theCallerIsToldOfDroppedEvents() async throws {
        var search = BranchAndBound(engine: Simplex(.dual))
        search.plantedDefenses = (0..<40).map { DefenseEvent(kind: .fillFallback, detail: "event-\($0)") }
        let analysis = try await search.solve(NodePropagationTests.knapsack())
        #expect(analysis.defenses.count == 32)
        let others = analysis.warnings.filter { !$0.contains("event-") }
        #expect(others.contains { $0.contains("8") }, "nothing says that 8 events were dropped: \(others)")
    }

    /// 32 firings of a harmless kind do not hide the first firing of a wrong-answer defense,
    /// which gate G12 asks the record for (§13).
    @Test func aFullLogStillNamesAKindItHasNotSeen() async throws {
        var search = BranchAndBound(engine: Simplex(.dual))
        search.plantedDefenses = (0..<32).map { DefenseEvent(kind: .fillFallback, detail: "ratio \($0)") }
            + [DefenseEvent(kind: .invalidCut, detail: "gomory, row 3")]
        let analysis = try await search.solve(NodePropagationTests.knapsack())
        #expect(analysis.defenses.contains { $0.kind == .invalidCut })
        #expect(analysis.warnings.contains { $0.contains(DefenseEvent.Kind.invalidCut.description) })
    }
}

extension ReviewDEF00GroupFindingTests {
    /// `SolveContext.referenceSolution` is a point of "the problem as given": the engines of a
    /// search on a reduced problem get one of their own problem, or none.
    @Test func theReferenceFitsTheProblemItIsHandedOnWith() async throws {
        // Column 0 is fixed, so `.reduce` removes it.
        let lp = NodePropagationTests.problem(
            c: [-1, -5, -4, -3], xl: [1, 0, 0, 0], xu: [1, 1, 1, 1], integers: [0, 1, 2, 3],
            rows: [([(0, 1), (1, 2), (2, 3), (3, 1)], -inf, 5), ([(0, 2), (1, 4), (2, 1), (3, 2)], -inf, 11)])
        let (stream, continuation) = AsyncStream<(columns: Int, reference: Int?)>.makeStream()
        var context = SolveContext()
        context.threads = 1
        context.referenceSolution = [1, 1, 0, 1]
        var engine = ReviewDEF00PlantedEngine()
        engine.seen = continuation
        let analysis = try await BranchAndBound(engine: engine, presolve: .reduce).solve(lp, context: context)
        continuation.finish()
        #expect(analysis.status == .optimal)
        var workers = 0
        for await (columns, reference) in stream {
            workers += 1
            #expect(reference == nil || reference == columns, "\(columns) columns, a reference of \(reference ?? 0)")
        }
        #expect(workers > 0)
    }
}

@Suite struct ReviewDEF00GroupConfirmationTests {
    /// Solves with the event planted and without; the event is in the record once, with one
    /// line, and nothing else differs.
    @discardableResult
    static func check<Engine: NodeLPStrategy>(
        _ search: BranchAndBound<Engine>, _ lp: CompiledLP, context: SolveContext = SolveContext(),
        expecting status: SolveStatus? = nil, _ label: String
    ) async throws -> BranchAndBoundAnalysis<Engine.Analysis> {
        var planted = search
        planted.plantedDefenses = [reviewDEF00Event]
        let with = try await planted.solve(lp, context: context)
        let without = try await search.solve(lp, context: context)
        if let status { #expect(with.status == status, "\(label): \(with.status)") }
        #expect(with.defenses == [reviewDEF00Event], "\(label): \(with.defenses)")
        #expect(with.warnings.filter { $0.hasPrefix("defense: ") }.count == 1, "\(label): \(with.warnings)")
        #expect(without.defenses.isEmpty, "\(label)")
        #expect(with.status == without.status, "\(label): \(with.status), \(without.status)")
        return with
    }

    static func problem(
        _ c: [Double], _ xl: [Double], _ xu: [Double], _ integers: [Int32],
        _ rows: [(entries: [(Int, Double)], lower: Double, upper: Double)]
    ) -> CompiledLP {
        NodePropagationTests.problem(c: c, xl: xl, xu: xu, integers: integers, rows: rows)
    }

    /// x and y grow together forever, both integer.
    static func ray(_ integers: [Int32]) -> CompiledLP {
        problem([-1, 0], [0, 0], [inf, inf], integers, [([(0, 1), (1, -1)], -inf, 1)])
    }

    @Test func infeasibleByPresolve() async throws {
        let lp = Self.problem([1], [0.4], [0.6], [0], [([(0, 1)], -inf, 5)])
        let answer = try await Self.check(BranchAndBound(engine: Simplex(.dual)), lp, expecting: .infeasible, "presolve")
        #expect(answer.warnings.contains { $0.hasPrefix("bound tightening found the model infeasible") })
    }

    @Test func infeasibleByTheRootLP() async throws {
        // x − y ≥ 1 and x − y ≤ 0 on columns without bounds: activity shows nothing.
        let lp = Self.problem([0, 0, 1], [-inf, -inf, 0], [inf, inf, 1], [2], [
            ([(0, 1), (1, -1), (2, 0.5)], 2, inf), ([(0, 1), (1, -1)], -inf, 0),
        ])
        let answer = try await Self.check(BranchAndBound(engine: Simplex(.dual)), lp, expecting: .infeasible, "root LP")
        #expect(!answer.warnings.contains { $0.hasPrefix("bound tightening") })
    }

    @Test func unboundedPureLP() async throws {
        try await Self.check(BranchAndBound(engine: Simplex(.primal)), Self.ray([]), expecting: .unbounded, "pure LP")
    }

    @Test func unboundedRootWithEachAnswerOfTheSearchForAPoint() async throws {
        let lp = Self.ray([0, 1])
        var search = BranchAndBound(engine: Simplex(.primal))
        try await Self.check(search, lp, expecting: .unbounded, "a point")
        search.feasibilityOutcomeOverride = .infeasible
        try await Self.check(search, lp, expecting: .infeasible, "no point")
        search.feasibilityOutcomeOverride = .undecided
        try await Self.check(search, lp, expecting: .infeasibleOrUnbounded, "undecided")
    }

    @Test func theRecordedColumnOfAReducedSearch() async throws {
        // Column 1 is in no row and improves forever.
        let lp = Self.problem([-1, -1, -1], [0, 0, 0], [1, inf, 1], [0, 1, 2], [([(0, 2), (2, 2)], -inf, 3)])
        try await Self.check(
            BranchAndBound(engine: Simplex(.primal), presolve: .reduce), lp, expecting: .infeasibleOrUnbounded, "record")
    }

    @Test func theRootAloneOptimal() async throws {
        try await Self.check(
            BranchAndBound(engine: Simplex(.dual)), try NetlibFixtures.load("afiro"), expecting: .optimal, "LP")
        try await Self.check(
            BranchAndBound(engine: Simplex(.dual), presolve: .reduce), try NetlibFixtures.load("afiro"),
            expecting: .optimal, "LP, reduced")
        try await Self.check(
            BranchAndBound(engine: InteriorPoint()), try NetlibFixtures.load("afiro"), expecting: .optimal, "LP, IPM")
    }

    @Test func aLimitOfTheRootLP() async throws {
        let answer = try await Self.check(
            BranchAndBound(engine: Simplex(.dual, maxIterations: 1)), try NetlibFixtures.load("adlittle"), "root limit")
        #expect(answer.status == .numericalFailure("the root LP did not finish within its iteration limit"))
    }

    @Test func aStopBeforeTheRootLP() async throws {
        var context = SolveContext()
        context.timeLimit = 0
        try await Self.check(
            BranchAndBound(engine: Simplex(.dual)), NodePropagationTests.knapsack(), context: context,
            expecting: .noSolution(stoppedBy: .timeLimit), "deadline")
        try await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await Self.check(
                BranchAndBound(engine: Simplex(.dual)), NodePropagationTests.knapsack(),
                expecting: .noSolution(stoppedBy: .cancelled), "cancelled")
        }.value
    }

    @Test func theNodeLimit() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 10, columns: 30, seed: 5)
        let answer = try await Self.check(
            BranchAndBound(engine: Simplex(.dual), heuristics: .none, nodeLimit: 3, deterministic: true), lp, "node limit")
        #expect(answer.status != .optimal)
    }

    @Test func anInfeasibleIntegerRowWithNodePropagation() async throws {
        // 2x + 2y = 3 over integers is LP feasible; the search closes it one way or another.
        let lp = Self.problem([1, 1], [0, 0], [1, 1], [0, 1], [([(0, 2), (1, 2)], 3, 3)])
        try await Self.check(
            BranchAndBound(engine: Simplex(.dual), presolve: .boundsOnly, search: SearchOptions(nodePropagation: true)),
            lp, expecting: .infeasible, "integer row")
    }

    @Test func aTreeWithEightWorkersAndWithCuts() async throws {
        var context = SolveContext()
        context.threads = 8
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 20, seed: 11)
        try await Self.check(
            BranchAndBound(engine: Simplex(.dual)), lp, context: context, expecting: .optimal, "eight workers")
        try await Self.check(
            BranchAndBound(engine: Simplex(.dual), cuts: .default), lp, context: context, expecting: .optimal, "cuts")
    }

    /// The root analysis of a search on a reduced problem keeps the events of the record it is
    /// made from.
    @Test func theExpandedRootKeepsTheEvents() {
        let pre = Presolve.run(NodePropagationTests.knapsack(), mode: .off)
        let record = SolveRecord(status: .infeasible, defenses: [reviewDEF00Event])
        #expect(ReducedRoot.expandedRecord(record, through: pre).defenses == [reviewDEF00Event])
    }

    /// Two searches with one value: the second has no event of the first.
    @Test func oneSearchsEventsAreNotInTheNext() async throws {
        var search = BranchAndBound(engine: Simplex(.dual))
        search.plantedDefenses = [reviewDEF00Event]
        let lp = NodePropagationTests.knapsack()
        #expect(try await search.solve(lp).defenses == [reviewDEF00Event])
        search.plantedDefenses = []
        #expect(try await search.solve(lp).defenses.isEmpty)
    }

    /// 100 small integer models, deterministic: a recorded event changes no bit of the answer
    /// but its own line.
    @Test func anEventChangesNothingElseOfTheAnswer() async throws {
        for seed in 0..<100 {
            let lp = InstanceGenerator.randomMILP(
                rows: 3 + seed % 4, columns: 6 + seed % 7, seed: UInt64(seed), integerFraction: seed % 3 == 0 ? 0.6 : 1,
                upper: 1 + seed % 3)
            let search = BranchAndBound(engine: Simplex(seed % 2 == 0 ? .dual : .primal), deterministic: true)
            var planted = search
            planted.plantedDefenses = [reviewDEF00Event]
            let with = try await planted.solve(lp)
            let without = try await search.solve(lp)
            #expect(with.defenses == [reviewDEF00Event] && without.defenses.isEmpty, "seed \(seed)")
            #expect(with.warnings.filter { !$0.hasPrefix("defense: ") } == without.warnings, "seed \(seed)")
            #expect(with.status == without.status && with.primal == without.primal, "seed \(seed)")
            #expect(with.objectiveValue?.bitPattern == without.objectiveValue?.bitPattern, "seed \(seed)")
            #expect(with.bound?.bitPattern == without.bound?.bitPattern, "seed \(seed)")
            #expect(
                with.nodesProcessed == without.nodesProcessed && with.lpIterations == without.lpIterations, "seed \(seed)")
        }
    }
}
