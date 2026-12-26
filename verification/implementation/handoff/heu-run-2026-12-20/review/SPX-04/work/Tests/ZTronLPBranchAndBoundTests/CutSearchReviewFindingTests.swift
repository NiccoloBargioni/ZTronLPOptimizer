// Findings of the group reviews of CUT-15 and CUT-16 (2026-12-18, Opus 5.5 · medium;
// `verification/implementation/handoff/review-cut15-18/report.md`). Each test states what should
// hold and fails on the code as it stands, with no `withKnownIssue`: red on purpose, in a suite of
// their own, so that `CutTests`, `EngineStateTypeCutTests` and `BranchAndBoundCutWiringTests`
// stay green. When a finding is repaired its test moves into the green suite of its group.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// A node engine whose state is an `Int` (the bases kept in a box), scripted for what it answers
/// on an LP with more rows than the problem: the LP with the cuts.
struct ScriptedCutEngine: NodeLPStrategy {
    typealias State = Int

    enum OnTheLPWithCuts: Sendable { case solve, infeasible, limit }

    struct Worker: ~Copyable {
        var inner: SimplexEngine
        let rows: Int
    }

    let inner = Simplex(.dual)
    let box = BasisBox()
    let problemRows: Int
    let onTheLPWithCuts: OnTheLPWithCuts
    /// `false`: the engine gives no checked bound (`dualBound` is `nil`), as §4.4 allows.
    let checkedBound: Bool

    init(problemRows: Int, onTheLPWithCuts: OnTheLPWithCuts = .solve, checkedBound: Bool = true) {
        self.problemRows = problemRows
        self.onTheLPWithCuts = onTheLPWithCuts
        self.checkedBound = checkedBound
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker {
        Worker(inner: inner.makeWorker(lp: lp, context: context), rows: lp.m)
    }

    private func boxed(_ r: NodeLPResult<Basis>) -> NodeLPResult<Int> {
        let outcome: NodeLPResult<Int>.Outcome
        switch r.outcome {
        case .optimal(let o, let x, let d): outcome = .optimal(objective: o, x: x, reducedCosts: d)
        case .infeasible: outcome = .infeasible
        case .cutoff: outcome = .cutoff
        case .unbounded: outcome = .unbounded
        case .limit: outcome = .limit
        }
        return NodeLPResult(
            outcome: outcome, state: box.put(r.state), iterations: r.iterations,
            dualBound: checkedBound ? r.dualBound : nil)
    }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> {
        let solved = boxed(try await inner.solveRoot(&w.inner, gate: &gate))
        guard w.rows > problemRows else { return solved }
        switch onTheLPWithCuts {
        case .solve: return solved
        case .infeasible: return NodeLPResult(outcome: .infeasible, state: solved.state, iterations: solved.iterations)
        case .limit: return NodeLPResult(outcome: .limit, state: solved.state, iterations: solved.iterations)
        }
    }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> {
        boxed(
            try await inner.solveNode(
                &w.inner, changes: changes, parent: box.get(parent), cutoff: cutoff, iterationLimit: iterationLimit,
                gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SimplexAnalysis {
        inner.rootAnalysis(
            NodeLPResult(outcome: .infeasible, state: box.get(result.state), iterations: result.iterations),
            worker: worker.inner)
    }
}

/// Counts the parents a node engine is handed, by their type.
final class ParentLog: @unchecked Sendable {
    private let lock = NSLock()
    private var bases = 0
    private var others = 0
    func add(isBasis: Bool) {
        lock.lock()
        if isBasis { bases += 1 } else { others += 1 }
        lock.unlock()
    }
    var counts: (bases: Int, others: Int) {
        lock.lock()
        defer { lock.unlock() }
        return (bases, others)
    }
}

/// A node engine whose `State` is `any Sendable`: its own states are `Int`s (bases kept in a box). A
/// `Basis` handed to it as a parent is not one of its states.
struct AnyStateEngine: NodeLPStrategy {
    typealias State = any Sendable
    typealias Worker = SimplexEngine

    let inner = Simplex(.dual)
    let box = BasisBox()
    let parents = ParentLog()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    private func boxed(_ r: NodeLPResult<Basis>) -> NodeLPResult<any Sendable> {
        let outcome: NodeLPResult<any Sendable>.Outcome
        switch r.outcome {
        case .optimal(let o, let x, let d): outcome = .optimal(objective: o, x: x, reducedCosts: d)
        case .infeasible: outcome = .infeasible
        case .cutoff: outcome = .cutoff
        case .unbounded: outcome = .unbounded
        case .limit: outcome = .limit
        }
        return NodeLPResult(outcome: outcome, state: box.put(r.state), iterations: r.iterations, dualBound: r.dualBound)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<any Sendable> {
        boxed(try await inner.solveRoot(&w, gate: &gate))
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: any Sendable, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<any Sendable> {
        parents.add(isBasis: parent is Basis)
        // A parent that is not one of this engine's states starts the node from scratch.
        let start: Basis? = (parent as? Int).map { box.get($0) }
        if let start {
            return boxed(
                try await inner.solveNode(
                    &w, changes: changes, parent: start, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate))
        }
        return boxed(try await inner.solveRoot(&w, gate: &gate))
    }

    func rootAnalysis(_ result: NodeLPResult<any Sendable>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(
            NodeLPResult(outcome: .infeasible, state: Basis(status: [], basic: []), iterations: result.iterations),
            worker: worker)
    }
}

@Suite struct CutSearchReviewFindingTests {
    // MARK: CUT-15

    /// CUT-15 review, finding 1 (medium). The loop's own simplex has just found the LP with the
    /// cuts feasible (its last re-solve was optimal, and dropping slack cuts only removes rows),
    /// so an engine that answers `.infeasible` on it contradicts that, and the search should not
    /// take the answer as proof: the knapsack has the integer optimum 21. Today the search
    /// answers `.infeasible` (BranchAndBound.swift, `case .infeasible:` after `solveRoot`).
    @Test func anEngineThatCallsTheLPWithCutsInfeasibleDoesNotMakeTheModelInfeasible() async throws {
        let lp = BranchAndBoundCutWiringTests.knapsack()
        let engine = ScriptedCutEngine(problemRows: lp.m, onTheLPWithCuts: .infeasible)
        let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
        try #require(analysis.cuts.rounds > 0, "the loop made no round")
        #expect(analysis.status != .infeasible, "a feasible model answered \(analysis.status)")
    }

    /// CUT-15 review, finding 3 (low). When the engine gives no answer on the LP with the cuts the
    /// search goes on without them, but the loop's bound (21 on the knapsack, below the root LP's
    /// 22) is still a bound of the problem (C1, C3 of `CutLoopRounds.lean`) and was already sent
    /// as a bound event. A search stopped at its first node should still carry it. Today the
    /// search starts from the root LP's bound and answers 22.
    @Test func aFallbackAfterTheRoundsKeepsTheLoopsBound() async throws {
        let lp = BranchAndBoundCutWiringTests.knapsack()
        let engine = ScriptedCutEngine(problemRows: lp.m, onTheLPWithCuts: .limit)
        let analysis = try await BranchAndBound(
            engine: engine, heuristics: .none, cuts: .default, nodeLimit: 1, deterministic: true
        ).solve(lp)
        let after = try #require(analysis.cuts.rootBoundAfter, "the loop made no round")
        let bound = try #require(analysis.bound, "\(analysis.status)")
        // A maximization: the bound is an upper bound, and the loop's is the lower of the two.
        #expect(bound <= after + 1e-9, "bound \(bound), the loop's \(after)")
    }

    /// CUT-15 review, finding 4 (low). Which branch runs after the rounds is chosen by whether
    /// the loop's basis casts to `Engine.State`, not by whether the root's state was a `Basis`.
    /// For an engine whose `State` is `any Sendable` the cast succeeds: the tree is handed a `Basis` as
    /// its root state, the engine's own solve of the LP with the cuts is skipped, and its
    /// `solveNode` receives a parent that is not one of its states. It should receive only its
    /// own (`Int`) states.
    @Test func anEngineWhoseStateIsAnySendableIsHandedOnlyItsOwnStates() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: 17, upper: 1)
        let engine = AnyStateEngine()
        let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
        try #require(analysis.cuts.rounds > 0, "the loop made no round")
        #expect(analysis.status == .optimal)
        let counts = engine.parents.counts
        try #require(counts.bases + counts.others > 0, "no node was solved")
        #expect(counts.bases == 0, "\(counts.bases) parents were a Basis, \(counts.others) were the engine's own")
    }

    /// CUT-15 review, finding 6 (low). The documentation of `BranchAndBoundAnalysis.cuts` says
    /// `rootBoundBefore` is "infinite where the engine gives no checked bound". On the path of an
    /// engine whose state is not a `Basis` the loop starts from the larger of the root's bound
    /// and its own simplex's checked bound, which is finite. This test holds the documentation's
    /// words; either the sentence or the code changes.
    @Test func theBoundBeforeTheCutsIsInfiniteWithoutACheckedBound() async throws {
        let lp = BranchAndBoundCutWiringTests.knapsack()
        let engine = ScriptedCutEngine(problemRows: lp.m, checkedBound: false)
        let analysis = try await BranchAndBound(engine: engine, cuts: .default, deterministic: true).solve(lp)
        let before = try #require(analysis.cuts.rootBoundBefore, "the loop made no round")
        #expect(before.isInfinite, "rootBoundBefore \(before)")
    }
}
