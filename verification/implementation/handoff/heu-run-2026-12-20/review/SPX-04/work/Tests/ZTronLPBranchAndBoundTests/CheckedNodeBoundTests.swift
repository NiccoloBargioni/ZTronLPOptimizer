import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// STB-03.5 (specification v0.2 §4.4): an optimal node's bound is the smaller of its objective
/// and the checked bound of its multipliers; the root's as well. Every bound the search reports
/// is then a lower bound on the optimum of the minimization form.
@Suite struct CheckedNodeBoundTests {
    /// The row's check: on 50 `randomMILP` instances every `.boundImproved` value is at most
    /// the final optimum + 1e-6, read in the minimization form (`randomMILP` maximizes, so a
    /// reported bound there is at least the optimum − 1e-6). It counts what it saw so that it
    /// cannot pass empty.
    @Test func boundEventsNeverPassTheOptimum() async throws {
        var solved = 0
        var events = 0
        var passed: [String] = []
        for seed in 0..<50 {
            let problem = InstanceGenerator.randomMILP(
                rows: 6, columns: 16, seed: UInt64(5_300 + seed), upper: 3)
            let flip: Double = problem.sense == .maximize ? -1 : 1
            let tap = EventTap()
            var context = SolveContext()
            context.threads = 1
            context.progress = tap.callback
            let analysis = try await BranchAndBound(engine: Simplex(.dual), nodeSelection: .bestBound)
                .solve(problem, context: context)
            let recorded = await tap.finish()
            guard analysis.status == .optimal, let optimum = analysis.objectiveValue else { continue }
            solved += 1
            let minimum = flip * optimum
            for case .boundImproved(let value, _) in recorded {
                events += 1
                if flip * value > minimum + 1e-6 {
                    passed.append("seed \(5_300 + seed): bound \(value), optimum \(optimum)")
                }
            }
        }
        #expect(solved == 50)
        #expect(events >= 50, "\(events) bound events in \(solved) solves")
        #expect(passed.isEmpty, "\(passed.count) bound events pass the optimum: \(passed.prefix(5))")
    }
}

// MARK: - A scripted node engine (review of STB-03.5, items 1, 2, 4 and 6)

/// A node engine whose answers the test gives: the root's, and every other node's as a
/// function of its bound changes and cutoff. The tree takes its claims as they are, so an
/// objective above the checked bound stands for an engine whose "optimal" basis is not.
struct ScriptedNodeEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}

    let root: NodeLPResult<Int>
    let node: @Sendable (_ changes: [BoundChange], _ cutoff: Double?) throws -> NodeLPResult<Int>

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        SolveRecord(status: .noSolution(stoppedBy: .cancelled))
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> { root }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> {
        try node(changes, cutoff)
    }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal)
    }
}

/// min x + y, x + y ≥ 0.5, x integer in [0, 5], y continuous in [0, 5]: y's cost leaves no
/// objective step, so what is closed at the cutoff is handed over (`handedOver`). The incumbent
/// 2.5 and an absolute gap of 0.6 put the slack cutoff at 1.9.
enum ScriptedSearch {
    static let lp = {
        let inf = Double.infinity
        return denseMIP(c: [1, 1], rows: [[1, 1]], rl: [0.5], ru: [inf], xu: [5, 5], integer: [0])
    }()

    static func optimal(_ objective: Double, x: [Double], checked: Double?) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: [0, 0, 0]), state: 0, iterations: 1,
            dualBound: checked)
    }

    /// `objectiveStep` 1 stands for a model whose objective is on the integers: the cutoff is
    /// then 2.5 − 1 + 2.5e-9, and what it closes holds no point better than the incumbent.
    static func makeSearch(
        _ engine: ScriptedNodeEngine, objectiveStep: Double = 0
    ) async -> TreeSearch<ScriptedNodeEngine> {
        let gap = Gap(relative: 0, absolute: 0.6)
        let tree = SearchTree<Int>(
            columns: 2, selection: .bestBound, deterministic: false, gap: gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now)
        _ = await tree.offerIncumbent(objective: 2.5, x: [2, 0.5], node: 0, source: "test", reportedObjective: 2.5)
        let rootState = NodeState(state: 0, objective: 1.5, reducedCosts: [0, 0], values: [1.5, 0])
        return TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: gap, objectiveStep: objectiveStep, integrality: 1e-6, feasibility: 1e-7, nodeIterationLimit: 100,
            tree: tree, sink: EventSink(nil), deadline: .none, rootState: rootState,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
    }

    /// Processes one node whose bound is `bound`, with `parent` as its parent's state and
    /// `branch` as the decision that made it.
    static func process(
        _ search: TreeSearch<ScriptedNodeEngine>, bound: Double, parent: NodeState<Int>? = nil,
        branch: BranchRecord? = nil
    ) async throws -> Expansion<Int> {
        let node = Node<Int>(
            id: 1, changes: [], bound: bound, depth: 1, estimate: bound, parentState: parent, branch: branch,
            attempt: 0)
        var worker = search.engine.makeWorker(lp: search.lp, context: search.context)
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        return try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
    }

    static func answering(_ result: NodeLPResult<Int>) -> ScriptedNodeEngine {
        ScriptedNodeEngine(root: result, node: { _, _ in result })
    }
}

/// Confirmations for item 6 of the review of STB-03.5: what the row's check, on healthy
/// problems, cannot see. Each answer here has an objective above its checked bound.
@Suite struct CheckedNodeBoundRuleTests {
    @Test func aNodesBoundIsTheSmallerOfItsObjectiveAndItsCheckedBound() {
        let x = [0.5, 0.0]
        #expect(ScriptedSearch.optimal(2, x: x, checked: 1).nodeBound(objective: 2, parent: 0.5) == 1)
        #expect(ScriptedSearch.optimal(2, x: x, checked: 3).nodeBound(objective: 2, parent: 0.5) == 2)
        #expect(ScriptedSearch.optimal(2, x: x, checked: nil).nodeBound(objective: 2, parent: 0.5) == 0.5)
        #expect(ScriptedSearch.optimal(2, x: x, checked: nil).nodeBound(objective: 2, parent: -.infinity) == -.infinity)
    }

    /// Objective 2 is above the cutoff 1.9, the checked bound 1.95 as well: the node is closed
    /// and hands over 1.95, not its objective.
    @Test func aNodeClosedOnItsCheckedBoundHandsItOver() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(2, x: [0.5, 0], checked: 1.95)))
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.children.isEmpty)
        #expect(expansion.pruned == 1.95)
    }

    /// Objective 2 is above the cutoff 1.9, the checked bound 1 is not: the node is branched,
    /// and its children carry 1.
    @Test func aNodeBelowTheCutoffByItsCheckedBoundIsBranched() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(2, x: [0.5, 0], checked: 1)))
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.children.count == 2)
        #expect(expansion.children.map(\.bound) == [1, 1])
    }

    /// No checked bound: the node keeps the bound it came with, 0.5, and so do its children.
    @Test func withNoCheckedBoundANodeKeepsItsParentsBound() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(2, x: [0.5, 0], checked: nil)))
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.children.count == 2)
        #expect(expansion.children.map(\.bound) == [0.5, 0.5])
    }

    /// The simplex's node result carries the checked bound of its outcome.
    @Test func theSimplexNodeResultCarriesItsCheckedBound() async throws {
        for engine in [Simplex(.primal), Simplex(.dual)] {
            var worker = engine.makeWorker(lp: ScriptedSearch.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.solveRoot(&worker, gate: &gate)
            guard case .optimal(let objective, _, _) = root.outcome else {
                Issue.record("\(engine.method): the root is \(root.outcome)")
                continue
            }
            let checked = try #require(root.dualBound)
            #expect(checked <= objective + 1e-12 && checked >= objective - 1e-9, "\(engine.method): \(checked)")
        }
    }

    /// The root answers 0.5 with no checked bound; its children answer with checked bounds 2
    /// and 1. No bound the search reports is the root's unchecked 0.5: every one is at least
    /// the smallest checked bound given.
    @Test func aRootWithNoCheckedBoundReportsNoBoundOfItsOwn() async throws {
        let engine = ScriptedNodeEngine(
            root: ScriptedSearch.optimal(0.5, x: [0.5, 0], checked: nil),
            node: { changes, _ in
                let down = changes.contains { $0.column == 0 && $0.upper == 0 }
                return down
                    ? ScriptedSearch.optimal(2, x: [0, 2], checked: 2)
                    : ScriptedSearch.optimal(1, x: [1, 0], checked: 1)
            })
        let tap = EventTap()
        var context = SolveContext()
        context.threads = 1
        context.progress = tap.callback
        let analysis = try await BranchAndBound(
            engine: engine, branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none
        ).solve(ScriptedSearch.lp, context: context)
        let recorded = await tap.finish()
        #expect(analysis.status == .optimal && analysis.objectiveValue == 1)
        var bounds: [Double] = []
        for case .boundImproved(let value, _) in recorded { bounds.append(value) }
        #expect(!bounds.isEmpty)
        #expect(bounds.allSatisfy { $0 >= 1 }, "\(bounds)")
    }
}

/// Demonstrations for item 7 of the review of STB-03.5 (2026-12-08): what the rewritten
/// comments say, shown as the code does it. Green before the rewrite and after it.
@Suite struct CheckedNodeBoundWordingTests {
    /// `expand`'s `bound` is not always at most the objective: without a checked bound it is the
    /// one the node came with, here 1.8 above the objective 1.5, and the children carry it.
    @Test func anInheritedBoundCanBeAboveTheNodesObjective() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(1.5, x: [0.5, 1], checked: nil)))
        let expansion = try await ScriptedSearch.process(search, bound: 1.8)
        #expect(expansion.children.map(\.bound) == [1.8, 1.8])
    }

    /// A root stopped before its expansion hands over its bound, not its objective 0.5: the
    /// checked bound 0.3, or nothing (−∞, no bound reported) without one. The stop comes from
    /// the dive at the root, the first node LP after it.
    @Test func aRootStoppedBeforeItsExpansionHandsOverItsBound() async throws {
        for checked in [0.3, nil] as [Double?] {
            let engine = ScriptedNodeEngine(
                root: ScriptedSearch.optimal(0.5, x: [0.5, 0], checked: checked),
                node: { _, _ in throw StopSignal.cancelled })
            let analysis = try await BranchAndBound(
                engine: engine, branching: .mostFractional, nodeSelection: .bestBound,
                heuristics: Heuristics(rounding: false, diving: true, divingInterval: 1)
            ).solve(ScriptedSearch.lp)
            #expect(analysis.status == .noSolution(stoppedBy: .cancelled), "\(String(describing: checked))")
            #expect(analysis.bound == checked, "checked \(String(describing: checked)): bound \(String(describing: analysis.bound))")
        }
    }
}

/// Findings of the review of STB-03.5 (2026-12-08), each failing on the code as it stands; a
/// suite of its own, no known-issue wrapper. Named by what should hold.
@Suite struct CheckedNodeBoundFindingTests {
    /// Item 1. The engine stops the node at the cutoff 1.9 and its checked bound is 1: what is
    /// closed holds points down to 1, and the node hands over at most 1.
    @Test func aNodeStoppedAtTheCutoffHandsOverNoMoreThanItsCheckedBound() async throws {
        let cutoff = NodeLPResult<Int>(outcome: .cutoff, state: 0, iterations: 1, dualBound: 1)
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(cutoff))
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.children.isEmpty)
        #expect(expansion.pruned <= 1, "handed over \(expansion.pruned)")
    }

    /// Item 1 under an objective step (found while repairing it): the cutoff is 1.5 and the
    /// checked bound 1 does not reach it, so the subtree may hold a point better than the
    /// incumbent; it hands over its checked bound, not the infinity of what a step cutoff
    /// closes.
    @Test func aNodeStoppedAtTheCutoffUnderAnObjectiveStepHandsOverNoMoreThanItsCheckedBound() async throws {
        let cutoff = NodeLPResult<Int>(outcome: .cutoff, state: 0, iterations: 1, dualBound: 1)
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(cutoff), objectiveStep: 1)
        #expect(abs(search.currentCutoff() - 1.5) <= 1e-8)
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.children.isEmpty)
        #expect(expansion.pruned <= 1, "handed over \(expansion.pruned)")
    }

    /// Item 2. The engine answers the integral point (1, 1), objective 2, with the checked
    /// bound 1. The point becomes the incumbent; the subtree is closed, and it hands over at
    /// most its checked bound, not the point's objective.
    @Test func anIntegralLeafHandsOverNoMoreThanItsCheckedBound() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(2, x: [1, 1], checked: 1)))
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.children.isEmpty)
        #expect(expansion.pruned <= 1, "handed over \(expansion.pruned)")
    }

    /// Item 2 under an objective step (found while repairing it): the point (1, 1), objective 2,
    /// becomes the incumbent and the cutoff 1 + 2e-9; the checked bound 0.5 does not reach it.
    /// Nothing is left to branch on, so the leaf is closed; it hands over its checked bound,
    /// not the infinity of what a step cutoff closes.
    @Test func anIntegralLeafUnderAnObjectiveStepHandsOverNoMoreThanItsCheckedBound() async throws {
        let search = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(2, x: [1, 1], checked: 0.5)), objectiveStep: 1)
        let expansion = try await ScriptedSearch.process(search, bound: 0.25)
        #expect(expansion.children.isEmpty)
        #expect(expansion.pruned <= 0.5, "handed over \(expansion.pruned)")
    }

    /// Item 4. A pseudocost is the objective gained per unit of fractionality removed: the
    /// child's objective 1.75 against its parent's 1.5, over the fraction 0.5, is 0.5, whatever
    /// bound the node inherited (1, the parent's checked bound; −∞, under a root without one).
    @Test func aPseudocostIsMeasuredFromTheParentsObjective() async throws {
        for inherited in [1.0, -.infinity] {
            let search = await ScriptedSearch.makeSearch(
                ScriptedSearch.answering(ScriptedSearch.optimal(1.75, x: [1.5, 0.25], checked: 1.75)))
            let parent = NodeState(state: 0, objective: 1.5, reducedCosts: [0, 0], values: [1.5, 0])
            _ = try await ScriptedSearch.process(
                search, bound: inherited, parent: parent, branch: BranchRecord(column: 0, up: true, fraction: 0.5))
            let entry = await search.tree.pseudocosts(for: [0]).entries[0]
            #expect(entry.upCount == 1, "inherited \(inherited): \(entry.upCount) gains recorded")
            #expect(entry.upSum == 0.5, "inherited \(inherited): gain \(entry.upSum)")
        }
    }
}
