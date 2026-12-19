import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The closing review of group STB-03, checked dual bounds (2026-12-08):
// `verification/implementation/handoff/review-stb03-group/report.md`. Each finding suite below
// holds the tests of one finding, named by what should hold, written before the repair and red
// on the code as it stood; the assertions were not changed by the repair. Records:
// `verification/implementation/handoff/redgreen-stb03/group-review-<n>-red.txt` and
// `-green.txt`. The mathematics they rest on: `verification/lean/AcceptedBound.lean` and
// `verification/lean/NodeBound.lean`.

private let inf = Double.infinity

// MARK: - Helpers

/// Drives a `SearchTree` directly, as `AcceptedBoundTests` does: `begin`, `offerIncumbent`,
/// `next`, `finish`. The default gap's slack at 10 is 0.001.
enum TreeDriver {
    static func tree(
        objectiveStep: Double = 0, selection: NodeSelection = .bestBound, deterministic: Bool = false,
        nodeLimit: Int? = nil, memoryBudget: Int = .max
    ) -> SearchTree<Int> {
        SearchTree<Int>(
            columns: 1, selection: selection, deterministic: deterministic, gap: Gap(), nodeLimit: nodeLimit,
            memoryBudget: memoryBudget, objectiveStep: objectiveStep, started: Deadline.now)
    }

    static func draft(_ bound: Double, parentState: NodeState<Int>? = nil) -> NodeDraft<Int> {
        NodeDraft(changes: [], bound: bound, depth: 1, estimate: bound, parentState: parentState, branch: nil)
    }

    static let root = Node<Int>(
        id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

    static func offer(_ objective: Double, to tree: SearchTree<Int>) async {
        _ = await tree.offerIncumbent(objective: objective, x: [0], node: 0, source: "test", reportedObjective: objective)
    }
}

/// A node engine whose answers the test gives, its strong-branching probes included
/// (`ScriptedNodeEngine` leaves the probes to the protocol's default, which reads `solveNode`).
struct ProbingNodeEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}

    let root: NodeLPResult<Int>
    let node: @Sendable (_ changes: [BoundChange], _ cutoff: Double?) throws -> NodeLPResult<Int>
    /// The bound a probe of these bound changes returns.
    let probeBound: @Sendable (_ changes: [BoundChange]) -> Double?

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

    func countedProbe(
        _ w: inout Worker, changes: [BoundChange], parent: Int, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        ProbeResult(bound: probeBound(changes), iterations: 1)
    }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal)
    }
}

/// Scripted searches on `ScriptedSearch.lp` (min x0 + x1, x0 + x1 ≥ 0.5, x0 integer in [0, 5],
/// x1 in [0, 5]) with any scripted engine and branching rule; the incumbent 2.5 and an absolute
/// gap of 0.6 put the slack cutoff at 1.9, as in `ScriptedSearch`.
enum ScriptedTree {
    static func search<Engine: NodeLPStrategy>(
        _ engine: Engine, branching: BranchingRule = .mostFractional, objectiveStep: Double = 0
    ) async -> TreeSearch<Engine> where Engine.State == Int {
        let gap = Gap(relative: 0, absolute: 0.6)
        let lp = ScriptedSearch.lp
        let tree = SearchTree<Int>(
            columns: 2, selection: .bestBound, deterministic: false, gap: gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now)
        _ = await tree.offerIncumbent(objective: 2.5, x: [2, 0.5], node: 0, source: "test", reportedObjective: 2.5)
        let rootState = NodeState(state: 0, objective: 1.5, reducedCosts: [0, 0], values: [1.5, 0])
        return TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: branching, heuristics: .none,
            gap: gap, objectiveStep: objectiveStep, integrality: 1e-6, feasibility: 1e-7, nodeIterationLimit: 100,
            tree: tree, sink: EventSink(nil), deadline: .none, rootState: rootState,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
    }

    static func process<Engine: NodeLPStrategy>(
        _ search: TreeSearch<Engine>, bound: Double, parent: NodeState<Int>? = nil, attempt: Int = 0
    ) async throws -> Expansion<Int> where Engine.State == Int {
        let node = Node<Int>(
            id: 1, changes: [], bound: bound, depth: 1, estimate: bound, parentState: parent, branch: nil,
            attempt: attempt)
        var worker = search.engine.makeWorker(lp: search.lp, context: search.context)
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        return try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
    }

    /// Whether these changes hold the integer column x0 at or below 0.
    static func down(_ changes: [BoundChange]) -> Bool {
        changes.contains { $0.column == 0 && $0.upper <= 0 }
    }
}

/// Runs a search through `BranchAndBound.solve` on one thread, recording its events.
func solveRecording<Engine: NodeLPStrategy>(
    _ strategy: BranchAndBound<Engine>, _ lp: CompiledLP
) async throws -> (analysis: BranchAndBoundAnalysis<Engine.Analysis>, events: [SolverEvent]) {
    let tap = EventTap()
    var context = SolveContext()
    context.threads = 1
    context.progress = tap.callback
    let analysis = try await strategy.solve(lp, context: context)
    return (analysis, await tap.finish())
}

/// The `.boundImproved` values of a solve, in the model's sense.
func boundEvents(_ events: [SolverEvent]) -> [Double] {
    var values: [Double] = []
    for case .boundImproved(let value, _) in events { values.append(value) }
    return values
}

/// A search that refuses its bound. In the minimization form: min x0 + x1, x0 + x1 ≥ 0.5,
/// x0 − x1 ≤ 0.5, x0 integer in [0, 5], x1 in [0, 5]. The root LP is 0.5 at (0.5, 0), where no
/// rounding is feasible. The probes of x0 claim 2 (x0 ≤ 0) and 2.2 (x0 ≥ 1); at the node
/// x0 ≤ 0 the rounding finds (0, 1.75), objective 1.75, below both claims: the probe's claim
/// of that node is false, and the tree refuses its bound. The node then dives, the first node
/// LP solved with an incumbent in place: the engine cancels the search there, or answers the
/// dive infeasible and the tree runs empty.
enum RefusedBoundSearch {
    static func lp(_ sense: ObjectiveSense) -> CompiledLP {
        let s: Double = sense == .maximize ? -1 : 1
        return denseMIP(
            c: [s, s], rows: [[1, 1], [1, -1]], rl: [0.5, -inf], ru: [inf, 0.5], xu: [5, 5], integer: [0],
            sense: sense)
    }

    static func optimal(_ objective: Double, x: [Double]) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: [0, 0, 0, 0]), state: 0, iterations: 1,
            dualBound: objective)
    }

    static func engine(cancellingTheDive: Bool) -> ScriptedNodeEngine {
        ScriptedNodeEngine(
            root: optimal(0.5, x: [0.5, 0]),
            node: { changes, cutoff in
                if cutoff != nil {
                    if cancellingTheDive { throw StopSignal.cancelled }
                    return NodeLPResult(outcome: .infeasible, state: 0, iterations: 1)
                }
                if changes.contains(where: { $0.column == 0 && $0.lower == 1 && $0.upper == 1 }) {
                    // The root's dive.
                    return NodeLPResult(outcome: .infeasible, state: 0, iterations: 1)
                }
                return ScriptedTree.down(changes) ? optimal(2, x: [0.25, 1.75]) : optimal(2.2, x: [1, 1.2])
            })
    }

    static func solve(
        _ sense: ObjectiveSense, cancellingTheDive: Bool
    ) async throws -> (analysis: BranchAndBoundAnalysis<SolveRecord>, events: [SolverEvent]) {
        try await solveRecording(
            BranchAndBound(
                engine: engine(cancellingTheDive: cancellingTheDive), branching: .strong(candidates: 1),
                nodeSelection: .bestBound, heuristics: Heuristics(rounding: true, diving: true, divingInterval: 1)),
            lp(sense))
    }

    static func refusal(in warnings: [String]) -> String? {
        warnings.first { $0.contains("proven bound") }
    }
}

// MARK: - Finding 1: the objective step

/// Finding 1. Under an objective step a search that runs its tree empty reported the
/// incumbent's objective as its bound, whatever the tree proved (`BranchAndBound`, under
/// `.complete`). Lean: `AcceptedBound.reported_is_a_lower_bound` (the bound the repair
/// reports), `override_counterexample`.
@Suite struct ObjectiveStepBoundFindingTests {
    /// min x0 + x1, x0 + x1 ≥ 1.5, x0 and x1 integer in [0, 5]: an objective step of 1.
    static let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [1.5], ru: [inf], xu: [5, 5], integer: [0, 1])

    static func optimal(_ objective: Double, x: [Double], checked: Double?) -> NodeLPResult<Int> {
        NodeLPResult(
            outcome: .optimal(objective: objective, x: x, reducedCosts: [0, 0, 0]), state: 0, iterations: 1,
            dualBound: checked)
    }

    static func solve(_ engine: ScriptedNodeEngine) async throws -> BranchAndBoundAnalysis<SolveRecord> {
        try await solveRecording(
            BranchAndBound(
                engine: engine, branching: .mostFractional, nodeSelection: .bestBound,
                heuristics: Heuristics(rounding: true, diving: false)),
            lp
        ).analysis
    }

    /// The review's scenario, carried to the end. The root's LP is 1.5 with the checked bound
    /// 0.2; its rounding (2, 0) is the incumbent 2, the cutoff 1 + 2e-9. The node x0 ≤ 1 is
    /// stopped at the cutoff and its checked bound is 0.7: nothing checked excludes a point at
    /// 1 there, and the tree keeps 0.7. The node x0 ≥ 2 is stopped with the checked bound 1.5,
    /// which reaches the cutoff. The tree runs empty: the bound reported is at most 0.7.
    @Test func aSearchRunEmptyUnderAStepReportsNoMoreThanItsCheckedBounds() async throws {
        #expect(BranchAndBound<Simplex>.objectiveStep(of: Self.lp) == 1)
        let engine = ScriptedNodeEngine(
            root: Self.optimal(1.5, x: [1.5, 0], checked: 0.2),
            node: { changes, _ in
                let low = changes.contains { $0.column == 0 && $0.upper <= 1 }
                return NodeLPResult(outcome: .cutoff, state: 0, iterations: 1, dualBound: low ? 0.7 : 1.5)
            })
        let analysis = try await Self.solve(engine)
        #expect(analysis.objectiveValue == 2)
        let bound = try #require(analysis.bound)
        #expect(bound <= 0.7, "the bound reported is \(bound); the tree proved 0.7")
    }

    /// The same search with an engine that gives no checked bound: the root has −∞, its
    /// children too, and each leaf hands over what it came with. Nothing is proven, and no
    /// bound is reported.
    @Test func aSearchUnderAStepWhoseEngineGivesNoCheckedBoundReportsNoBound() async throws {
        let engine = ScriptedNodeEngine(
            root: Self.optimal(1.5, x: [1.5, 0], checked: nil),
            node: { changes, _ in
                let low = changes.contains { $0.column == 0 && $0.upper <= 1 }
                return low ? Self.optimal(2, x: [1, 1], checked: nil) : Self.optimal(2, x: [2, 0], checked: nil)
            })
        let analysis = try await Self.solve(engine)
        #expect(analysis.objectiveValue == 2)
        #expect(analysis.bound == nil, "the bound reported is \(analysis.bound ?? .nan); nothing was proven")
    }

    /// The tree's own prunes and the workers' `closed` agree: under a step what reaches the
    /// cutoff contributes nothing, wherever it was recorded. Incumbent 10, cutoff 9 + 1e-8: the
    /// node at 5 is closed by its worker at the cutoff (it hands over +∞); the node at 9.5,
    /// open since before the incumbent, is pruned by the tree. The tree proved 10.
    @Test func underAStepWhatTheTreePrunesAtTheCutoffCountsAsAWorkersClose() async throws {
        let tree = TreeDriver.tree(objectiveStep: 1)
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(5), TreeDriver.draft(9.5)], iterations: 0)
        await TreeDriver.offer(10, to: tree)
        let node = try #require(await tree.next())
        #expect(node.bound == 5)
        _ = await tree.finish(node, children: [], iterations: 0)
        let none = await tree.next()
        #expect(none == nil)
        #expect(await tree.provenBound == 10)
    }
}

// MARK: - Finding 2: the bound held after a refusal

/// Finding 2. The bound "held" after a refusal was the last accepted minimum, which can rest
/// on the very claim the refusal discredits; and a minimum accepted after a refusal released
/// the hold. Lean: `AcceptedBound.held_bound_is_no_bound`, `no_finite_bound_after_a_contradiction`,
/// `accepted_after_refusal_is_no_bound`: once the parts contradict the incumbent, no finite
/// number is a bound, for the rest of the search. The name starts with `AcceptedBound` so
/// that the mutation run of finding 5 (`group-review-mutants.py`) runs it.
@Suite struct AcceptedBoundRefusalFindingTests {
    /// The numbers of `AcceptedBoundTests.aFinishedNodeThatPutsEveryPartAboveTheIncumbentRaisesNoBound`:
    /// parts 9 and 9.5, incumbent 10; 9 finishes with a child at 10.5 (9.5 is accepted), 9.5
    /// with a child at 10.6 (refused). The 9.5 the tree held rests on the claim 10.5, which
    /// may be the false one: the minimum may be 9.2. Nothing is proven. An incumbent of 9.4
    /// afterwards changes nothing (the review's item 5, third bullet).
    @Test func aRefusalLeavesNoBoundAlsoWhereTheLastAcceptedOneWasWithinTheSlack() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(9), TreeDriver.draft(9.5)], iterations: 0)
        await TreeDriver.offer(10, to: tree)
        let first = try #require(await tree.next())
        _ = await tree.finish(first, children: [TreeDriver.draft(10.5)], iterations: 0)
        #expect(await tree.provenBound == 9.5)
        let second = try #require(await tree.next())
        _ = await tree.finish(second, children: [TreeDriver.draft(10.6)], iterations: 0)
        #expect(await tree.warnings.count == 1)
        #expect(await tree.provenBound == -.infinity)
        await TreeDriver.offer(9.4, to: tree)
        #expect(await tree.provenBound == -.infinity)
    }

    /// The numbers of the review's item 5, second bullet: parts 9 (taken) and 10.5; the
    /// incumbent 8.5 arrives below both and the bound is refused. The node finishes with a
    /// child at 8.2: the smallest part is within the slack of 8.5 again, but the part at 10.5,
    /// whose claim may be the false one, is still a part: the minimum may be 8. Nothing is
    /// proven for the rest of the search.
    @Test func aBoundRefusedOnceIsNotTakenBackByALaterMinimum() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(9), TreeDriver.draft(10.5)], iterations: 0)
        let node = try #require(await tree.next())
        await TreeDriver.offer(8.5, to: tree)
        #expect(await tree.warnings.count == 1)
        #expect(await tree.provenBound == -.infinity)
        _ = await tree.finish(node, children: [TreeDriver.draft(8.2)], iterations: 0)
        #expect(await tree.provenBound == -.infinity)
    }
}

// MARK: - Finding 3: a node's checked bound and the bound it came with

/// Finding 3. A node's checked bound replaced the bound the node came with, also when lower.
/// The node's box lies inside its parent's, so the inherited bound stays valid, and the larger
/// of two valid bounds is one. Lean: `NodeBound.node_bound_rule`, `cutoff_hand_over_rule`.
@Suite struct NodeBoundFindingTests {
    /// The node came with 1.0; its LP is 1.6 with the valid, weak checked bound 0.3. Its bound,
    /// and its children's, stay at least 1.0.
    @Test func aCheckedBoundNeverLowersTheBoundANodeCameWith() async throws {
        let answer = ScriptedSearch.optimal(1.6, x: [0.5, 1.1], checked: 0.3)
        #expect(answer.nodeBound(objective: 1.6, parent: 1.0) >= 1.0)
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(answer))
        let expansion = try await ScriptedSearch.process(search, bound: 1.0)
        #expect(expansion.children.count == 2)
        #expect(expansion.children.allSatisfy { $0.bound >= 1.0 }, "children at \(expansion.children.map(\.bound))")
    }

    /// The node came with 1.0 and is stopped at the cutoff 1.9 with the checked bound 0.3: it
    /// hands over at least 1.0, and at most the cutoff.
    @Test func aNodeStoppedAtTheCutoffHandsOverAtLeastTheBoundItCameWith() async throws {
        let cutoff = NodeLPResult<Int>(outcome: .cutoff, state: 0, iterations: 1, dualBound: 0.3)
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(cutoff))
        let expansion = try await ScriptedSearch.process(search, bound: 1.0)
        #expect(expansion.pruned >= 1.0 && expansion.pruned <= search.currentCutoff(), "handed over \(expansion.pruned)")
    }

    /// Through the search: min x0 + x1, 2·x0 + x1 ≥ 1, x0 integer in [0, 5], x1 in [0, 5].
    /// The root LP is 0.5 at (0.5, 0); the probes give both children 1, and the search reports
    /// the bound 1. The node x0 ≤ 0 answers 1 at (0, 1), the optimum, with the valid, weak
    /// checked bound 0.3. The final bound is not below the bound the search reported.
    @Test func theFinalBoundIsNotBelowABoundTheSearchReported() async throws {
        let lp = denseMIP(c: [1, 1], rows: [[2, 1]], rl: [1], ru: [inf], xu: [5, 5], integer: [0])
        let engine = ScriptedNodeEngine(
            root: ScriptedSearch.optimal(0.5, x: [0.5, 0], checked: 0.5),
            node: { changes, _ in
                ScriptedTree.down(changes)
                    ? ScriptedSearch.optimal(1, x: [0, 1], checked: 0.3)
                    : ScriptedSearch.optimal(1, x: [1, 0], checked: 1)
            })
        let run = try await solveRecording(
            BranchAndBound(engine: engine, branching: .strong(candidates: 1), nodeSelection: .bestBound, heuristics: .none),
            lp)
        #expect(run.analysis.objectiveValue == 1)
        let reported = boundEvents(run.events)
        #expect(reported.contains(1), "bound events \(reported)")
        let bound = run.analysis.bound ?? -.infinity
        #expect(reported.allSatisfy { bound >= $0 }, "final bound \(bound) after the bound events \(reported)")
    }
}

// MARK: - Finding 8: plunging at −∞

/// Finding 8. With a best bound of −∞, `shouldDive` compared against −∞ + ∞ = NaN and no
/// worker dived. A child at the best bound is within 10% of it, at −∞ too.
@Suite struct PlungingFindingTests {
    @Test func aChildAtTheBestBoundIsDivedIntoAlsoAtMinusInfinity() async {
        let tree = TreeDriver.tree(selection: .bestBoundWithPlunging(maxDepth: 32))
        let dive = await tree.begin(
            root: TreeDriver.root, children: [TreeDriver.draft(-.infinity), TreeDriver.draft(-.infinity)], iterations: 0)
        #expect(dive != nil)
        // Control: the same children at a finite bound.
        let control = TreeDriver.tree(selection: .bestBoundWithPlunging(maxDepth: 32))
        let controlDive = await control.begin(
            root: TreeDriver.root, children: [TreeDriver.draft(5), TreeDriver.draft(5)], iterations: 0)
        #expect(controlDive != nil)
    }
}

// MARK: - Finding 9: a probe below its node's objective

/// Finding 9. A probe whose bound is below its node's LP objective measured no gain (a child's
/// minimum is never below its parent's), yet it was recorded as a pseudocost observation of
/// zero, and counted toward reliability. Lean: `NodeBound.child_minimum_not_below_parent_minimum`,
/// `probe_below_objective_fits_every_gain`. The engine here stands for a simplex probe
/// stopped at its iteration limit with the checked bound of the multipliers it holds.
@Suite struct ProbePseudocostFindingTests {
    /// The node's LP is 1.5 at (1.5, 0.25). The probe of x0 ≤ 1 stops with the valid bound 1.2,
    /// below 1.5; the probe of x0 ≥ 2 ends at 1.7. Only the second is an observation.
    @Test func aProbeEndingBelowItsNodesObjectiveRecordsNoPseudocost() async throws {
        let engine = ProbingNodeEngine(
            root: ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.5),
            node: { _, _ in ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.5) },
            probeBound: { changes in changes.contains { $0.column == 0 && $0.upper <= 1 } ? 1.2 : 1.7 })
        let search = await ScriptedTree.search(engine, branching: .pseudocost(reliability: 4))
        let expansion = try await ScriptedTree.process(search, bound: 1.0)
        #expect(expansion.children.count == 2)
        let entry = await search.tree.pseudocosts(for: [0]).entries[0]
        #expect(entry.downCount == 0, "\(entry.downCount) observation(s) of the down side, gain \(entry.downSum)")
        #expect(entry.upCount == 1 && abs(entry.upSum - 0.4) <= 1e-12, "up: \(entry.upCount), \(entry.upSum)")
    }
}

// MARK: - Finding 10: the warning in the model's sense

/// Finding 10. The refusal's warning named both numbers in the internal minimization form;
/// every other number the search reports is in the model's sense.
@Suite struct RefusalWarningFindingTests {
    /// The refusing search on a maximizing model: the incumbent's objective is −1.75 in the
    /// model's sense, and the bound refused is −2 (an upper bound, below the incumbent).
    @Test func theRefusalWarningNamesItsNumbersInTheModelsSense() async throws {
        let run = try await RefusedBoundSearch.solve(.maximize, cancellingTheDive: true)
        #expect(run.analysis.objectiveValue == -1.75)
        let warning = try #require(RefusedBoundSearch.refusal(in: run.analysis.warnings))
        #expect(warning.contains("bound of -2.0"), "\(warning)")
        #expect(warning.contains("objective of -1.75"), "\(warning)")
    }
}

// MARK: - Finding 7: wording (demonstrations, green before the rewrite and after it)

/// Finding 7. Each test shows, as the code does it, what a rewritten sentence says. They pass
/// before and after the rewrite (records `group-review-7-before.txt`, `-after.txt`).
@Suite struct GroupReviewWordingTests {
    /// §4.4, "a bound above the incumbent's objective by more than the gap is a contradiction"
    /// (rewritten with its conditions): the tree checks the smallest bound of its parts, not one
    /// node's bound; a part above the incumbent is no contradiction while a smaller part exists.
    /// Nothing is checked before the root is recorded, and under an objective step nothing is
    /// checked where a node finishes.
    @Test func theCheckReadsTheSmallestPartOnlyAndOnlyWhereItCan() async throws {
        let tree = TreeDriver.tree()
        await TreeDriver.offer(10, to: tree)
        #expect(await tree.warnings.isEmpty)
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(9), TreeDriver.draft(12)], iterations: 0)
        #expect(await tree.warnings.isEmpty)
        #expect(await tree.provenBound == 9)
        let stepped = TreeDriver.tree(objectiveStep: 1)
        _ = await stepped.begin(root: TreeDriver.root, children: [TreeDriver.draft(9)], iterations: 0)
        let node = try #require(await stepped.next())
        await TreeDriver.offer(10, to: stepped)
        _ = await stepped.finish(node, children: [TreeDriver.draft(12.5)], iterations: 0)
        #expect(await stepped.warnings.isEmpty)
    }

    /// `SearchTree.acceptedBound`'s doc, "the bound or the incumbent's objective is wrong"
    /// (rewritten: or the incumbent was admitted within a tolerance): the tolerance case T1 of
    /// the review (Lean: `AcceptedBound.t1_*`). The bound 5.0e-4 is valid (the minimum is 1000);
    /// the point (3, 0) is admitted within the feasibility tolerance, objective 0; the bound is
    /// refused. This is the cost of the check on healthy input (rule 6), known as K1.
    @Test func aValidBoundIsRefusedBesideAnIncumbentAdmittedWithinTheTolerance() async throws {
        // min 3000 − 1000·x + y, 0.1·x + y ≤ 0.29999995, x integer in [0, 10], y in [0, 1].
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(0, 0, 0.1), (0, 1, 1)]), c: [-1000, 1], c0: 3000,
            xl: [0, 0], xu: [10, 1], rl: [-inf], ru: [0.29999995], integerColumns: [0])
        #expect(BranchAndBound<Simplex>.objectiveStep(of: lp) == 0)
        #expect(IncumbentRule.admits([3, 0], on: lp, feasibility: 1e-7))
        #expect(lp.internalObjective(at: [3, 0]) == 0)
        let lpObjective = 3000 - 1000 * 2.9999995
        let answer = NodeLPResult<Int>(
            outcome: .optimal(objective: lpObjective, x: [2.9999995, 0], reducedCosts: [0, 0, 0]), state: 0,
            iterations: 1, dualBound: lpObjective)
        let gap = Gap()
        let tree = SearchTree<Int>(
            columns: 2, selection: .bestBound, deterministic: false, gap: gap, nodeLimit: nil, memoryBudget: .max,
            objectiveStep: 0, started: Deadline.now)
        let rootState = NodeState(state: 0, objective: lpObjective, reducedCosts: [0, 0], values: [2.9999995, 0])
        let search = TreeSearch(
            engine: ScriptedNodeEngine(root: answer, node: { _, _ in answer }), lp: lp, isInteger: lp.integerMask(),
            branching: .mostFractional, heuristics: .none, gap: gap, objectiveStep: 0, integrality: 1e-6,
            feasibility: 1e-7, nodeIterationLimit: 100, tree: tree, sink: EventSink(nil), deadline: .none,
            rootState: rootState, budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil,
            seed: 0, flip: 1)
        _ = await tree.begin(
            root: Node(id: 0, changes: [], bound: lpObjective, depth: 0, estimate: lpObjective, parentState: nil, branch: nil, attempt: 0),
            children: [NodeDraft(changes: [], bound: lpObjective, depth: 1, estimate: lpObjective, parentState: nil, branch: nil)],
            iterations: 0)
        let node = try #require(await tree.next())
        var worker = search.engine.makeWorker(lp: lp, context: search.context)
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
        _ = await tree.finish(node, children: expansion.children, iterations: 0, pruned: expansion.pruned)
        #expect(await tree.incumbent.objective == 0)
        #expect(expansion.pruned == lpObjective)
        #expect(await tree.warnings.count == 1)
        #expect(await tree.provenBound == -.infinity)
    }

    /// `SearchTree.checkBound`'s doc, "under an objective step what is closed at the cutoff hands
    /// over nothing" (rewritten: what a worker closes; a node stopped at the cutoff or a leaf
    /// below it hands over its finite bound): under a step a worker's `closed` hands over +∞,
    /// and a node stopped at the cutoff whose checked bound does not reach it hands over that
    /// bound, more than a step below the incumbent 2.5 (the removed comment of `BranchAndBound`,
    /// "nothing that was closed improves on the incumbent", is shown false by the same numbers).
    @Test func underAStepOnlyWhatReachesTheCutoffHandsOverNothing() async throws {
        let cutoff = NodeLPResult<Int>(outcome: .cutoff, state: 0, iterations: 1, dualBound: 1)
        let search = await ScriptedSearch.makeSearch(ScriptedSearch.answering(cutoff), objectiveStep: 1)
        #expect(search.closed(bound: 3, iterations: 0).pruned == .infinity)
        let expansion = try await ScriptedSearch.process(search, bound: 0.5)
        #expect(expansion.pruned == 1 && expansion.pruned < 2.5 - 1)
    }

    /// `Node.bound`, "parent LP objective" (rewritten: the parent's bound, checked, or a
    /// probe's): the children of a node whose LP is 1.6 with the checked bound 1.2 carry 1.2.
    /// And `.cutoff`, "bound proven ≥ cutoff" (rewritten: the engine's own objective reached
    /// the cutoff; nothing is proven by it): a node stopped at the cutoff 1.9 with the checked
    /// bound 1 hands over 1.
    @Test func aNodesBoundIsCheckedNotItsParentsObjective() async throws {
        let branched = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(ScriptedSearch.optimal(1.6, x: [0.5, 1.1], checked: 1.2)))
        let children = try await ScriptedSearch.process(branched, bound: 0.5).children
        #expect(children.map(\.bound) == [1.2, 1.2])
        let stopped = await ScriptedSearch.makeSearch(
            ScriptedSearch.answering(NodeLPResult<Int>(outcome: .cutoff, state: 0, iterations: 1, dualBound: 1)))
        let expansion = try await ScriptedSearch.process(stopped, bound: 0.5)
        #expect(expansion.pruned == 1 && expansion.pruned < stopped.currentCutoff())
    }

    /// §4.4, "the cut loop's bound events": struck while the search ran no cut loop, and built
    /// by group CUT-14 (§6.8). Until then this test held that the search with the cut families
    /// on reports no cuts and the bound events of the search without. Now: without the
    /// families the search runs no loop and reports no cuts; with them it reports the loop's
    /// rounds, and its answer and its proven bound are those without. Both report bounds that
    /// only come down (a maximization) to the same last one. What the rounds report is in
    /// `BranchAndBoundCutWiringTests.cutRoundsReportBoundImprovements`.
    @Test func theSearchRunsNoCutLoop() async throws {
        let lp = InstanceGenerator.randomMILP(rows: 6, columns: 12, seed: 5_300, upper: 3)
        let with = try await solveRecording(BranchAndBound(cuts: .default, deterministic: true), lp)
        let without = try await solveRecording(BranchAndBound(cuts: .none, deterministic: true), lp)
        #expect(without.analysis.cuts == .empty)
        #expect(with.analysis.cuts.rounds > 0)
        #expect(with.analysis.objectiveValue == without.analysis.objectiveValue)
        #expect(with.analysis.bound == without.analysis.bound)
        for events in [boundEvents(with.events), boundEvents(without.events)] {
            #expect(zip(events, events.dropFirst()).allSatisfy { $0 > $1 }, "\(events)")
        }
        #expect(boundEvents(with.events).last == boundEvents(without.events).last)
    }
}

// MARK: - What the repairs cost on healthy input (rule 6), and what they leave as it was

/// Each test is named by what it shows; green after the repairs.
@Suite struct GroupReviewCostTests {
    /// Finding 2's repair. A tolerance case trips the check on valid bounds (K1: the incumbent 0
    /// lies below the valid bounds 0.0005 and 0.0006 by more than the slack 0.0001). With one
    /// worker the search then ends: every part is above the cutoff. With two, the other node
    /// is in flight; its LP point, admitted within the tolerance as well, is the incumbent
    /// −0.00005 and its leaf hands that over: as built the smallest part was then accepted
    /// again and the search reported −0.00005; it now reports no bound to its end. Lean:
    /// `AcceptedBound.accepted_after_refusal_is_no_bound` (the tree cannot tell this case from
    /// a false claim).
    @Test func afterAToleranceTripNoLaterMinimumIsReported() async throws {
        let tree = TreeDriver.tree()
        _ = await tree.begin(root: TreeDriver.root, children: [TreeDriver.draft(0.0005), TreeDriver.draft(0.0006)], iterations: 0)
        let first = try #require(await tree.next())
        let second = try #require(await tree.next())
        await TreeDriver.offer(0, to: tree)
        _ = await tree.finish(first, children: [], iterations: 0, pruned: 0.0005)
        #expect(await tree.warnings.count == 1)
        await TreeDriver.offer(-0.00005, to: tree)
        _ = await tree.finish(second, children: [], iterations: 0, pruned: -0.00005)
        #expect(await tree.provenBound == -.infinity)
    }

    /// Finding 1's repair, its cost: under an objective step the incumbent no longer closes the
    /// gap of an engine without checked bounds. On the first five random instances of
    /// `OptimalAnswerFindingTests`' measurement each answer has a bound below the incumbent by
    /// more than the gap, the bound its tree proved (measured on the 50: 47, the widest gap
    /// 2.9%; with the package's dual and primal simplex, none). Before the repair the answer's
    /// bound was the incumbent's objective.
    ///
    /// Changed with the repair of finding 4 (2026-12-08): the status asserted here was
    /// `.optimal`, the defect of that finding; such an answer is now
    /// `.feasible(stoppedBy: .searchExhausted)`.
    @Test func underAStepAnEngineWithoutCheckedBoundsReportsTheGapItsTreeProved() async throws {
        var open = 0
        for seed in 0..<5 {
            let problem = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(5_300 + seed), upper: 3)
            #expect(BranchAndBound<Simplex>.objectiveStep(of: problem) == 1)
            var context = SolveContext()
            context.threads = 1
            let analysis = try await BranchAndBound(engine: WithoutCheckedBound(inner: Simplex(.dual)), nodeSelection: .bestBound)
                .solve(problem, context: context)
            #expect(analysis.status == .feasible(stoppedBy: .searchExhausted))
            if analysis.bound != nil, !provenWithinTheGap(analysis, sense: problem.sense) { open += 1 }
        }
        #expect(open == 5)
    }

    /// Finding 1's repair, a search stopped by a node limit under a step: a part below the
    /// cutoff is left, it is the smallest, and the bound is the same before the repair and
    /// after it (6, the open node; incumbent 10, cutoff 9 + 1e-8).
    @Test func aSearchStoppedByALimitUnderAStepReportsItsSmallestOpenBound() async throws {
        let tree = TreeDriver.tree(objectiveStep: 1, nodeLimit: 2)
        _ = await tree.begin(
            root: TreeDriver.root, children: [TreeDriver.draft(5), TreeDriver.draft(6), TreeDriver.draft(9.5)],
            iterations: 0)
        await TreeDriver.offer(10, to: tree)
        let node = try #require(await tree.next())
        _ = await tree.finish(node, children: [], iterations: 0)
        #expect(await tree.closeReason == .nodeLimit)
        #expect(await tree.provenBound == 6)
    }
}
