import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Records what a stub engine was asked to do.
actor CallLog {
    private(set) var nodeCalls: [(limit: Int, parent: Int, changes: Int)] = []
    private(set) var running = 0
    private(set) var peak = 0

    func node(limit: Int, parent: Int, changes: Int) {
        nodeCalls.append((limit, parent, changes))
    }

    func enter() {
        running += 1
        peak = max(peak, running)
    }

    func leave() {
        running -= 1
    }
}

/// A node engine that wraps the dual simplex and counts how many of its solves overlap.
struct CountingEngine: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner = Simplex(.dual)
    let log: CallLog

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        await log.enter()
        // Give overlapping solves every chance to overlap.
        await Task.yield()
        let result = try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        await log.leave()
        return result
    }

    func probe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        await log.enter()
        await Task.yield()
        let result = try await inner.probe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        await log.leave()
        return result
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

@Suite struct ConcurrencyBudgetTests {
    /// Rule C7: nested parallel regions (workers × strong-branching probes) borrow slots from
    /// the ConcurrencyBudget, so with threads = 2 the peak concurrency is at most 2.
    @Test(arguments: [false, true])
    func peakConcurrencyStaysWithinThreads(_ deterministic: Bool) async throws {
        let lp = InstanceGenerator.randomMILP(rows: 10, columns: 40, seed: 31, upper: 1)
        let log = CallLog()
        var context = SolveContext()
        context.threads = 2
        let analysis = try await BranchAndBound(
            engine: CountingEngine(log: log), branching: .strong(candidates: 8), deterministic: deterministic
        ).solve(lp, context: context)
        #expect(analysis.status == .optimal)
        let peak = await log.peak
        #expect(peak >= 1 && peak <= 2, "peak concurrency \(peak)")
        #expect(await log.running == 0)
    }
}

@Suite struct ReducedCostFixingTests {
    /// Reduced-cost fixing must never cut off the optimum: with and without it (and with an
    /// incumbent available early, from the heuristics) the optimal value is the same.
    @Test func fixingIsValid() async throws {
        for seed in 0..<25 {
            // Small enough to enumerate: 2¹² or 4⁶ points.
            let general = seed % 3 == 0
            let lp = InstanceGenerator.randomMILP(
                rows: 5, columns: general ? 6 : 12, seed: UInt64(300 + seed), upper: general ? 3 : 1)
            let expected = try #require(bruteForce(lp))
            for strategy in [
                BranchAndBound(engine: Simplex(.dual), nodeSelection: .depthFirst),
                BranchAndBound(engine: Simplex(.primal), nodeSelection: .bestBound, heuristics: .none),
            ] {
                let analysis = try await strategy.solve(lp)
                #expect(analysis.status == .optimal)
                #expect(abs(analysis.objectiveValue! - expected) <= 1e-6, "seed \(seed): \(analysis.objectiveValue!) vs \(expected)")
            }
        }
    }

    @Test func fixingTightensOnlyWhatTheBoundAllows() async throws {
        // Parent LP: z = 10, column 0 at its lower bound 0 with d = 4, column 1 at its upper
        // bound 6 with d = −2.5, column 2 basic. Cutoff 15 leaves a slack of 5.
        let lp = denseMIP(
            c: [4, -2.5, 0], rows: [[1, 1, 1]], rl: [0], ru: [100], xu: [9, 6, 9], integer: [0, 1, 2])
        let tree = SearchTree<Basis>(
            columns: 3, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        let state = NodeState(
            state: Basis(status: [], basic: []), objective: 10, reducedCosts: [4, -2.5, 0], values: [0, 6, 3],
            checkedBound: 10)
        let search = TreeSearch(
            engine: Simplex(.dual), lp: lp, isInteger: lp.integerMask(), branching: .mostFractional,
            heuristics: .none, gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: 1e-7,
            nodeIterationLimit: 100, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
        var changes: [BoundChange] = []
        search.applyReducedCostFixing(state, into: &changes, cutoff: 15, skipping: nil)
        // Column 0 can rise by at most ⌊5 / 4⌋ = 1; column 1 can fall by at most ⌊5 / 2.5⌋ = 2.
        #expect(changes.contains(BoundChange(column: 0, lower: 0, upper: 1)))
        #expect(changes.contains(BoundChange(column: 1, lower: 4, upper: 6)))
        #expect(!changes.contains { $0.column == 2 })
        // The branching column is left alone.
        var skipped: [BoundChange] = []
        search.applyReducedCostFixing(state, into: &skipped, cutoff: 15, skipping: 0)
        #expect(!skipped.contains { $0.column == 0 })
        // A slack that allows the whole range changes nothing.
        var loose: [BoundChange] = []
        search.applyReducedCostFixing(state, into: &loose, cutoff: 1_000, skipping: nil)
        #expect(loose.isEmpty)
    }
}

// MARK: - Engines with another state type (specification v0.2 §6.4; group CUT-15)

/// Holds the bases that a `BoxedBasisEngine` hands out as `Int`s.
final class BasisBox: @unchecked Sendable {
    private let lock = NSLock()
    private var bases: [Basis] = []

    func put(_ basis: Basis) -> Int {
        lock.lock()
        defer { lock.unlock() }
        bases.append(basis)
        return bases.count - 1
    }

    func get(_ id: Int) -> Basis {
        lock.lock()
        defer { lock.unlock() }
        return bases[id]
    }
}

/// A node engine whose `State` is an `Int`, not a `Basis`: the dual simplex underneath, its
/// bases kept in a box. It counts the roots it solved, by the length of its LPs' row lists.
struct BoxedBasisEngine: NodeLPStrategy {
    typealias State = Int
    typealias Worker = SimplexEngine

    let inner = Simplex(.dual)
    let box = BasisBox()
    let rootRows = RowLog()

    final class RowLog: @unchecked Sendable {
        private let lock = NSLock()
        private var rows: [Int] = []
        func add(_ m: Int) { lock.lock(); rows.append(m); lock.unlock() }
        var all: [Int] { lock.lock(); defer { lock.unlock() }; return rows }
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        rootRows.add(lp.m)
        return inner.makeWorker(lp: lp, context: context)
    }

    private func boxed(_ r: NodeLPResult<Basis>) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: {
                switch r.outcome {
                case .optimal(let o, let x, let d): return .optimal(objective: o, x: x, reducedCosts: d)
                case .infeasible: return .infeasible
                case .cutoff: return .cutoff
                case .unbounded: return .unbounded
                case .limit: return .limit
                }
            }(), state: box.put(r.state), iterations: r.iterations, dualBound: r.dualBound)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        boxed(try await inner.solveRoot(&w, gate: &gate))
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> {
        boxed(
            try await inner.solveNode(
                &w, changes: changes, parent: box.get(parent), cutoff: cutoff, iterationLimit: iterationLimit,
                gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(
            NodeLPResult(outcome: .infeasible, state: box.get(result.state), iterations: result.iterations, dualBound: nil),
            worker: worker)
    }
}

@Suite struct EngineStateTypeCutTests {
    /// Row CUT-15.1. With an engine whose state is not a `Basis` the loop solves the LP itself
    /// and runs: rounds, and cuts applied, as with a shipped engine.
    @Test func theLoopFindsItsOwnBasis() async throws {
        for minimize in [false, true] {
            let lp = BranchAndBoundCutWiringTests.knapsack(minimize: minimize)
            let analysis = try await BranchAndBound(engine: BoxedBasisEngine(), cuts: .default, deterministic: true).solve(lp)
            #expect(analysis.cuts.rounds > 0, "rounds \(analysis.cuts.rounds), minimize \(minimize)")
        }
    }

    /// Row CUT-15.2. The engine solves the LP with the cuts once more: its second worker has
    /// more rows than its first, and the search proves the optimum known by enumeration.
    @Test func aStubEngineSolvesWithCuts() async throws {
        for seed in 0..<8 {
            let lp = InstanceGenerator.randomMILP(rows: 4, columns: 10, seed: UInt64(900 + seed), upper: 1)
            let expected = try #require(bruteForce(lp))
            let engine = BoxedBasisEngine()
            let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
            #expect(analysis.status == .optimal, "seed \(seed): \(analysis.status)")
            #expect(abs(analysis.objectiveValue! - expected) <= 1e-6, "seed \(seed): \(analysis.objectiveValue!) vs \(expected)")
        }
        let lp = BranchAndBoundCutWiringTests.knapsack()
        let engine = BoxedBasisEngine()
        let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
        #expect(analysis.status == .optimal && abs(analysis.objectiveValue! - 21) <= 1e-9)
        let rows = engine.rootRows.all
        #expect(rows.count >= 2 && rows.contains { $0 > lp.m }, "workers were built on LPs of \(rows) rows; the problem has \(lp.m)")
    }

    /// Row CUT-15.3. With `cuts: .none` the stub engine's search is the one of the engine it
    /// wraps: the same nodes, the same optimum, and no LP with cuts is built.
    @Test func aStubEngineWithoutCutsIsUnchanged() async throws {
        for minimize in [false, true] {
            let lp = BranchAndBoundCutWiringTests.knapsack(minimize: minimize)
            let stub = BoxedBasisEngine()
            let boxed = try await BranchAndBound(engine: stub, cuts: .none, deterministic: true).solve(lp)
            let plain = try await BranchAndBound(engine: Simplex(.dual), cuts: .none, deterministic: true).solve(lp)
            #expect(boxed.status == plain.status)
            #expect(boxed.nodesProcessed == plain.nodesProcessed, "\(boxed.nodesProcessed) vs \(plain.nodesProcessed)")
            #expect(boxed.objectiveValue == plain.objectiveValue)
            #expect(boxed.cuts.rounds == 0)
            #expect(stub.rootRows.all.allSatisfy { $0 == lp.m })
        }
    }
}

extension EngineStateTypeCutTests {
    /// CUT-15 review, finding 2: the success path is the one that ran. With a stub engine the
    /// tree keeps cuts and its root is the engine's solve of the LP with them, so the root's
    /// bound is the loop's and the search proves the optimum.
    @Test func theStubEnginesSearchKeepsTheCuts() async throws {
        let lp = BranchAndBoundCutWiringTests.knapsack()
        let engine = BoxedBasisEngine()
        let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
        #expect(analysis.status == .optimal)
        #expect(analysis.cuts.kept > 0, "kept \(analysis.cuts.kept)")
        // The workers after the root's are built on the LP with the kept cuts.
        let rows = engine.rootRows.all
        #expect(rows.dropFirst().allSatisfy { $0 == lp.m + analysis.cuts.kept }, "rows \(rows), kept \(analysis.cuts.kept)")
    }

    /// CUT-15 review, finding 7: row CUT-15.3 in its own words, "node count and optimum". With
    /// `cuts: .none` the stub engine gives the numbers recorded for `Simplex(.dual)` on the
    /// knapsack before CUT-14 (`aSearchWithoutCutsIsWhatItWasBeforeTheLoop`: 7 nodes, optimum
    /// 21), under the same `deterministic: true`, `seed: 7` and one thread. Its LP iterations are
    /// 9, not the 19 recorded: the stub does not implement `countedProbe`, so its probes are not
    /// counted (`BranchAndBoundAnalysis.lpIterations`), and the row does not ask for them.
    @Test func aStubEngineWithoutCutsGivesTheNumbersRecordedBeforeCUT14() async throws {
        var context = SolveContext()
        context.threads = 1
        let analysis = try await BranchAndBound(engine: BoxedBasisEngine(), cuts: .none, deterministic: true, seed: 7)
            .solve(BranchAndBoundCutWiringTests.knapsack(), context: context)
        #expect(analysis.status == .optimal)
        #expect(analysis.objectiveValue == 21)
        #expect(analysis.nodesProcessed == 7, "nodes \(analysis.nodesProcessed)")
    }
}
