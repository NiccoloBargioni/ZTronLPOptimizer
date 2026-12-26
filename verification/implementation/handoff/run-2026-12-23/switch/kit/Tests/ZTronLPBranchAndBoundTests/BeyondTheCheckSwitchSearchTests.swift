// The switch of 2026-12-24 for an optimum whose point the checker of specification v0.2 §13.4
// refuses (the owner: "Make it a switch, keep optimal with warning as default"; §13.17 item
// 103), on the search: the name itself, on records made by hand, and healthy searches both ways.
// The searches whose optimum is beyond the check are those of the family of
// `ReviewMPR03GroupTests`, which this target does not see: they are asked both ways in
// `BeyondTheCheckSwitchFacadeTests` of the facade's target.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct BeyondTheCheckSwitchSearchTests {
    static let own = SolveStatus.feasible(stoppedBy: .pointBeyondTheCheck)

    static func asked(_ name: BeyondTheCheck) -> SolveContext {
        var context = SolveContext()
        context.beyondTheCheck = name
        context.threads = 1
        return context
    }

    /// x + y <= 1 over [0, 1]², x whole.
    static let small = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
        c: [-1, -1], xl: [0, 0], xu: [1, 1], rl: [-.infinity], ru: [1], integerColumns: [0])

    /// The measure is the final check's: a point is beyond the check where
    /// `isAcceptedByTheChecker` does not accept it, by a row, by a bound or by a whole number.
    @Test func theMeasureIsTheOneOfTheFinalCheck() {
        let lp = Self.small
        let points: [[Double]] = [
            [0, 1], [1, 0], [0, 1.0000005], [0, 1.00001], [1, 0.00001], [0.5, 0.5], [0.0000005, 0.5], [0, 2], [0], [0, .nan],
        ]
        for point in points {
            #expect(
                FinalCheck.isBeyondTheCheck(point, on: lp) == !FinalCheck.isAcceptedByTheChecker(point, on: lp), "\(point)")
        }
        #expect(!FinalCheck.isBeyondTheCheck([0, 1], on: lp) && !FinalCheck.isBeyondTheCheck([0, 1.0000005], on: lp))
        #expect(FinalCheck.isBeyondTheCheck([0, 1.00001], on: lp) && FinalCheck.isBeyondTheCheck([1, 0.00001], on: lp))
        #expect(FinalCheck.isBeyondTheCheck([0.5, 0.5], on: lp) && FinalCheck.isBeyondTheCheck([0], on: lp))
    }

    /// A record is renamed by its status, the name asked for and the measure, and by nothing
    /// else; what is renamed keeps everything but its status, the record of its root too.
    @Test func aRecordIsRenamedByTheMeasureAlone() {
        let lp = Self.small
        func record(_ status: SolveStatus, _ point: [Double]?) -> BranchAndBoundAnalysis<SolveRecord> {
            var analysis = BranchAndBoundAnalysis(
                base: SolveRecord(
                    status: status, objectiveValue: -1, bound: -1.5, primal: point, warnings: ["said"],
                    defenses: [DefenseEvent(kind: .pointRulesDisagreed, detail: "planted")]),
                root: SolveRecord(status: .optimal, objectiveValue: -1.5), gap: 0.25, nodesProcessed: 5, nodesOpen: 2,
                lpIterations: 11, incumbents: 3, incumbentHistory: [], nodesClosedByPropagation: 4)
            analysis.finalChecks = 1
            return analysis
        }
        let beyond: [Double] = [0, 1.00001], within: [Double] = [0, 1]
        let limited = SolveStatus.feasible(stoppedBy: .nodeLimit)
        let exhausted = SolveStatus.feasible(stoppedBy: .searchExhausted)
        #expect(record(.optimal, beyond).named(.statusOfItsOwn, on: lp).status == Self.own)
        #expect(record(.optimal, beyond).named(.optimalWithWarning, on: lp).status == .optimal)
        #expect(record(.optimal, within).named(.statusOfItsOwn, on: lp).status == .optimal)
        #expect(record(.optimal, nil).named(.statusOfItsOwn, on: lp).status == .optimal)
        #expect(record(limited, beyond).named(.statusOfItsOwn, on: lp).status == limited)
        #expect(record(exhausted, beyond).named(.statusOfItsOwn, on: lp).status == exhausted)
        #expect(record(.infeasible, nil).named(.statusOfItsOwn, on: lp).status == .infeasible)
        #expect(record(.numericalFailure(FinalCheck.failure), nil).named(.statusOfItsOwn, on: lp).status == .numericalFailure(FinalCheck.failure))
        let renamed = record(.optimal, beyond).named(.statusOfItsOwn, on: lp)
        #expect(renamed.base.status == Self.own && renamed.primal == beyond && renamed.objectiveValue == -1)
        #expect(renamed.bound == -1.5 && renamed.gap == 0.25 && renamed.warnings == ["said"])
        #expect(renamed.defenses.map(\.kind) == [.pointRulesDisagreed] && renamed.finalChecks == 1)
        #expect(renamed.nodesProcessed == 5 && renamed.nodesOpen == 2 && renamed.lpIterations == 11)
        #expect(renamed.incumbents == 3 && renamed.nodesClosedByPropagation == 4)
        #expect(renamed.root.status == .optimal && renamed.root.objectiveValue == -1.5)
    }

    /// The name is measured on the model that the search stands for, where it is given one
    /// (`solve(_:standingFor:context:)`, which the facade calls with the model its caller has):
    /// the search is the search of `problem`, x + y = 5 at the optimum, and that point misses
    /// the side 4 of `given` by a unit. Without a model to stand for, the public `solve`, it is
    /// measured on the problem itself and is ".optimal". By default nothing is measured.
    @Test func theNameIsMeasuredOnTheModelTheSearchStandsFor() async throws {
        func model(_ side: Double) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
                c: [-1, -1], xl: [0, 0], xu: [5, 5], rl: [-.infinity], ru: [side], integerColumns: [0, 1])
        }
        let problem = model(5), given = model(4)
        let search = BranchAndBound(engine: Simplex(.dual), deterministic: true)
        let alone = try await search.solve(problem, context: Self.asked(.statusOfItsOwn))
        let standing = try await search.solve(problem, standingFor: given, context: Self.asked(.statusOfItsOwn))
        let byDefault = try await search.solve(problem, standingFor: given, context: Self.asked(.optimalWithWarning))
        let itself = try await search.solve(problem, standingFor: problem, context: Self.asked(.statusOfItsOwn))
        #expect(alone.status == .optimal && byDefault.status == .optimal && itself.status == .optimal)
        #expect(standing.status == Self.own, "\(standing.status)")
        for answer in [standing, byDefault, itself] {
            #expect(answer.primal == alone.primal && answer.objectiveValue == -5 && answer.bound == alone.bound)
            #expect(answer.warnings == alone.warnings && answer.nodesProcessed == alone.nodesProcessed)
        }
    }

    /// Healthy input, 40 seeded knapsack models (`InstanceGenerator.randomMILP`), half of them
    /// mixed, with both presolves: asked for a status of its own a deterministic search answers
    /// what it answers by default, in its status, its point, its value, its bound, its warnings
    /// and its work, and none has the status of its own. The listener hears the status that is
    /// returned, once and last.
    @Test func aHealthySearchAnswersTheSameEitherWay() async throws {
        var optimal = 0
        for seed in 0..<40 {
            let lp = InstanceGenerator.randomMILP(
                rows: 4 + seed % 5, columns: 8 + seed % 7, seed: UInt64(9_000 + seed),
                integerFraction: seed % 2 == 0 ? 1 : 0.5, upper: 1 + seed % 3)
            let presolve: MILPPresolve = seed % 4 < 2 ? .boundsOnly : .reduce
            let search = BranchAndBound(engine: Simplex(.dual), presolve: presolve, deterministic: true)
            let usual = try await search.solve(lp, context: Self.asked(.optimalWithWarning))
            var context = Self.asked(.statusOfItsOwn)
            let stream = context.makeEventStream()
            let asked = try await search.solve(lp, context: context)
            var finished: [SolveStatus] = []
            for await event in stream {
                if case .finished(let status, _) = event { finished.append(status) }
            }
            #expect(asked.status == usual.status && asked.status != Self.own, "\(seed): \(usual.status), asked \(asked.status)")
            #expect(finished == [asked.status], "\(seed): \(finished)")
            #expect(asked.primal == usual.primal && asked.objectiveValue == usual.objectiveValue, "\(seed)")
            #expect(asked.bound == usual.bound && asked.gap == usual.gap && asked.warnings == usual.warnings, "\(seed)")
            #expect(asked.nodesProcessed == usual.nodesProcessed && asked.lpIterations == usual.lpIterations, "\(seed)")
            if asked.status == .optimal {
                optimal += 1
                #expect(!FinalCheck.isBeyondTheCheck(asked.primal ?? [], on: lp), "\(seed)")
            }
        }
        #expect(optimal == 40, "\(optimal)")
    }

    /// A search hands its engine no name. Asked for a status of its own, every context that
    /// reaches the engine asks for the default: the one its worker is made with, which is the
    /// context of the root LP and of every node LP (and what the interior point as an engine
    /// solves its root with, by its own public `solve`), and the one of a whole solve that the
    /// search asks of its engine as a strategy. So nothing that a search runs inside can come
    /// back renamed, whatever its point is, and nothing the search decides depends on the
    /// switch. The engine here is the dual simplex, listening.
    ///
    /// Both kinds are heard: a search of the small model solves its root with the worker it
    /// made, and a search that is out of time before its root LP has ended asks the engine for a
    /// whole solve under the same limit. Healthy: with the listening engine the small model has
    /// its optimum, -1, by either name.
    @Test func aSearchHandsItsEngineNoName() async throws {
        for name in BeyondTheCheck.allCases {
            let heard = Heard()
            let search = BranchAndBound(engine: Listening(heard: heard), deterministic: true)
            let answer = try await search.solve(Self.small, context: Self.asked(name))
            #expect(answer.status == .optimal && answer.objectiveValue == -1, "\(name): \(answer.status)")
            var late = Self.asked(name)
            late.timeLimit = 0
            let stopped = try await search.solve(Self.small, context: late)
            let (names, wholeSolves) = (await heard.names, await heard.wholeSolves)
            print("BEYONDTHECHECK a listening engine, asked \(name): \(names.count) contexts heard, "
                + "\(wholeSolves) of them of a whole solve; out of time: \(stopped.status)")
            // As measured on 2026-12-24: the root of each of the two searches, and the whole solve.
            #expect(names.count == 3 && wholeSolves == 1, "\(names.count), \(wholeSolves)")
            #expect(names.allSatisfy { $0 == .optimalWithWarning }, "\(name): \(names)")
            #expect(stopped.status != Self.own && !stopped.status.isOptimal, "\(stopped.status)")
        }
    }
}

/// What the contexts that a search hands to its engine ask for, as the engine heard them.
actor Heard {
    private(set) var names: [BeyondTheCheck] = []
    private(set) var wholeSolves = 0

    func note(_ name: BeyondTheCheck, ofAWholeSolve: Bool) {
        names.append(name)
        if ofAWholeSolve { wholeSolves += 1 }
    }
}

/// The worker of `Listening`: the simplex's own, and what the context it was made with asks for.
struct ListeningWorker: ~Copyable {
    var engine: SimplexEngine
    let asked: BeyondTheCheck
}

/// The dual simplex as the engine of a search, writing down what every context that the search
/// hands it asks for: a worker's when its root LP starts (a worker is made outside a task and
/// keeps the name until then), a whole solve's when it starts. Everything else is the simplex's.
struct Listening: NodeLPStrategy {
    typealias Analysis = SimplexAnalysis
    typealias State = Basis
    typealias Worker = ListeningWorker

    let base = Simplex(.dual)
    let heard: Heard

    var engineName: String { base.engineName }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        await heard.note(context.beyondTheCheck, ofAWholeSolve: true)
        return try await base.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> ListeningWorker {
        ListeningWorker(engine: base.makeWorker(lp: lp, context: context), asked: context.beyondTheCheck)
    }

    func solveRoot(_ w: inout ListeningWorker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        await heard.note(w.asked, ofAWholeSolve: false)
        return try await base.solveRoot(&w.engine, gate: &gate)
    }

    func solveNode(
        _ w: inout ListeningWorker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await base.solveNode(
            &w.engine, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func probe(
        _ w: inout ListeningWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        try await base.probe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    func countedProbe(
        _ w: inout ListeningWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await base.countedProbe(
            &w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing ListeningWorker) -> SimplexAnalysis {
        base.rootAnalysis(result, worker: worker.engine)
    }

    func infeasibilityRay(_ w: borrowing ListeningWorker) -> [Double]? { base.infeasibilityRay(w.engine) }

    func lastDuals(_ w: borrowing ListeningWorker) -> (y: [Double], reducedCosts: [Double])? { base.lastDuals(w.engine) }
}
