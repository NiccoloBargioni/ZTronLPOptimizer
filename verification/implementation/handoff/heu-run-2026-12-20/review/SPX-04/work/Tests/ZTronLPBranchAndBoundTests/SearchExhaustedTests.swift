import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Finding 4 of the closing review of group STB-03, repaired on the owner's decision of
// 2026-12-08 (specification v0.2 §4.4, §13.17 item 14 (a)): a search whose tree runs empty
// while its proven bound is outside the gap of the incumbent ends
// `.feasible(stoppedBy: .searchExhausted)`, not `.optimal`. The finding's own tests are
// `OptimalAnswerFindingTests`; these state the new status, its edge, and what it leaves alone.
// Red before the repair: `verification/implementation/handoff/redgreen-stb03/finding-4-red.txt`.

private let inf = Double.infinity
private let exhausted = SolveStatus.feasible(stoppedBy: .searchExhausted)

/// min x0 + x1, x0 + x1 ≥ 1.5, x0 integer in [0, 5], x1 in [0, 5] (`OptimalAnswerFindingTests.lp`),
/// or the same model written as a maximization of −x0 − x1. A continuous column has a cost, so
/// there is no objective step. The engine's answers are in the minimization form: the root is
/// 1.5 at (1.5, 0); x0 ≤ 1 is optimal at (1, 0.5), objective 1.5, the optimum; x0 ≥ 2 at (2, 0),
/// objective 2. Every LP gives the checked bound `checked`.
private func solve(
    _ sense: ObjectiveSense = .minimize, checked: Double?, nodeLimit: Int? = nil
) async throws -> BranchAndBoundAnalysis<SolveRecord> {
    let s: Double = sense == .maximize ? -1 : 1
    let lp = denseMIP(c: [s, s], rows: [[1, 1]], rl: [1.5], ru: [inf], xu: [5, 5], integer: [0], sense: sense)
    let engine = ScriptedNodeEngine(
        root: OptimalAnswerFindingTests.optimal(1.5, x: [1.5, 0], checked: checked),
        node: { changes, _ in
            changes.contains { $0.column == 0 && $0.upper <= 1 }
                ? OptimalAnswerFindingTests.optimal(1.5, x: [1, 0.5], checked: checked)
                : OptimalAnswerFindingTests.optimal(2, x: [2, 0], checked: checked)
        })
    return try await solveRecording(
        BranchAndBound(
            engine: engine, branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none,
            nodeLimit: nodeLimit),
        lp
    ).analysis
}

@Suite struct SearchExhaustedTests {
    // MARK: The new status

    /// Every LP gives the valid, weak checked bound 0.3. The tree runs empty with 0.3 proven
    /// beside the objective 1.5: the answer keeps its point, its bound and its gap, and says
    /// that the search ended without a proof.
    @Test func aTreeRunEmptyWithItsBoundOutsideTheGapIsFeasibleNotOptimal() async throws {
        let analysis = try await solve(checked: 0.3)
        #expect(analysis.status == exhausted, "\(analysis.status)")
        #expect(analysis.status.hasSolution && !analysis.status.isOptimal)
        #expect(analysis.status.stopReason == .searchExhausted)
        #expect(analysis.objectiveValue == 1.5)
        #expect(analysis.primal == [1, 0.5])
        #expect(analysis.bound == 0.3)
        let gap = try #require(analysis.gap)
        #expect(Swift.abs(gap - 0.8) < 1e-12, "gap \(gap)")
        #expect(analysis.nodesOpen == 0)
    }

    /// A node engine that gives no checked bound proves nothing: the same status, no bound,
    /// an infinite gap.
    @Test func withAnEngineGivingNoCheckedBoundTheAnswerIsFeasibleWithoutABound() async throws {
        let analysis = try await solve(checked: nil)
        #expect(analysis.status == exhausted, "\(analysis.status)")
        #expect(analysis.objectiveValue == 1.5)
        #expect(analysis.bound == nil)
        #expect(analysis.gap == .infinity)
    }

    /// Just outside the gap: the slack for an objective of 1.5 is 1.5e-4, the bound is 2e-4
    /// below.
    @Test func aBoundJustOutsideTheGapIsNotOptimal() async throws {
        let analysis = try await solve(checked: 1.4998)
        #expect(analysis.status == exhausted, "\(analysis.status)")
        #expect(analysis.objectiveValue == 1.5)
        #expect(analysis.bound == 1.4998)
    }

    /// A maximizing model is judged in its own sense: the bound −0.3 is above the objective
    /// −1.5 by more than the gap.
    @Test func aMaximizingSearchIsJudgedInItsOwnSense() async throws {
        let analysis = try await solve(.maximize, checked: 0.3)
        #expect(analysis.status == exhausted, "\(analysis.status)")
        #expect(analysis.objectiveValue == -1.5)
        #expect(analysis.bound == -0.3)
    }

    /// After a refused bound the search has proven nothing (finding 2), and a tree run empty
    /// is then no proof either: the answer is the incumbent, without a bound, with the one
    /// warning. Both senses.
    @Test(arguments: [false, true])
    func afterARefusedBoundATreeRunEmptyIsFeasibleNotOptimal(_ maximizing: Bool) async throws {
        let analysis = try await RefusedBoundSearch.solve(maximizing ? .maximize : .minimize, cancellingTheDive: false).analysis
        #expect(analysis.status == exhausted, "\(analysis.status)")
        #expect(analysis.objectiveValue == (maximizing ? -1.75 : 1.75))
        #expect(analysis.bound == nil)
        #expect(analysis.gap == .infinity)
        #expect(analysis.warnings.filter { $0.contains("proven bound") }.count == 1, "\(analysis.warnings)")
    }

    /// The `.finished` event carries the status of the analysis.
    @Test func theFinishedEventCarriesTheStatus() async throws {
        let (analysis, events) = try await RefusedBoundSearch.solve(.minimize, cancellingTheDive: false)
        var finished: [SolveStatus] = []
        for case .finished(let status, _) in events { finished.append(status) }
        #expect(finished == [exhausted], "\(finished)")
        #expect(analysis.status == exhausted)
    }

    /// Under an objective step (finding 1's search): the incumbent is 2, the cutoff 1 + 2e-9,
    /// and the node x0 ≤ 1 is closed with the checked bound 0.7, which excludes no point at 1.
    /// The tree runs empty with 0.7 proven.
    @Test func underAnObjectiveStepABoundBelowTheCutoffIsNotOptimal() async throws {
        let engine = ScriptedNodeEngine(
            root: ObjectiveStepBoundFindingTests.optimal(1.5, x: [1.5, 0], checked: 0.2),
            node: { changes, _ in
                let low = changes.contains { $0.column == 0 && $0.upper <= 1 }
                return NodeLPResult(outcome: .cutoff, state: 0, iterations: 1, dualBound: low ? 0.7 : 1.5)
            })
        let analysis = try await ObjectiveStepBoundFindingTests.solve(engine)
        #expect(analysis.status == exhausted, "\(analysis.status)")
        #expect(analysis.objectiveValue == 2)
        #expect(analysis.bound == 0.7)
    }

    // MARK: What it leaves alone

    /// A bound within the gap is a proof: at the objective, and 1e-4 below it (the slack is
    /// 1.5e-4). Both senses.
    @Test(arguments: [1.5, 1.4999], [false, true])
    func aBoundWithinTheGapIsOptimal(_ checked: Double, _ maximizing: Bool) async throws {
        let analysis = try await solve(maximizing ? .maximize : .minimize, checked: checked)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.objectiveValue == (maximizing ? -1.5 : 1.5))
        #expect(analysis.bound == (maximizing ? -checked : checked))
    }

    /// Under an objective step a tree whose nodes were all closed at the cutoff with checked
    /// bounds that reach it holds no better point: optimal, with the incumbent as its bound.
    @Test func underAnObjectiveStepATreeClosedAtTheCutoffIsOptimal() async throws {
        let engine = ScriptedNodeEngine(
            root: ObjectiveStepBoundFindingTests.optimal(1.5, x: [1.5, 0], checked: 1.5),
            node: { _, _ in NodeLPResult(outcome: .cutoff, state: 0, iterations: 1, dualBound: 1.5) })
        let analysis = try await ObjectiveStepBoundFindingTests.solve(engine)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.objectiveValue == 2)
        #expect(analysis.bound == 2)
        #expect(analysis.gap == 0)
    }

    /// A tree run empty without an incumbent is infeasible, as before: the new status needs a
    /// point.
    @Test func aTreeRunEmptyWithoutAnIncumbentIsInfeasible() async throws {
        let engine = ScriptedNodeEngine(
            root: OptimalAnswerFindingTests.optimal(1.5, x: [1.5, 0], checked: 0.3),
            node: { _, _ in NodeLPResult(outcome: .infeasible, state: 0, iterations: 1) })
        let analysis = try await solveRecording(
            BranchAndBound(engine: engine, branching: .mostFractional, nodeSelection: .bestBound, heuristics: .none),
            OptimalAnswerFindingTests.lp
        ).analysis
        #expect(analysis.status == .infeasible, "\(analysis.status)")
        #expect(analysis.objectiveValue == nil)
    }

    /// A search that a limit stops is named by the limit, whatever its bound: two nodes are
    /// the root and one leaf, the other leaf stays open.
    @Test func aSearchStoppedByALimitIsNamedByTheLimit() async throws {
        let analysis = try await solve(checked: 0.3, nodeLimit: 2)
        #expect(analysis.status == .feasible(stoppedBy: .nodeLimit), "\(analysis.status)")
        #expect(analysis.nodesOpen == 1)
    }

    // MARK: The tree's own test

    private static let root = Node<Int>(
        id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

    /// A tree whose one node is closed by its worker with `handedOver`, beside the incumbent
    /// 1.5, and which then has nothing left.
    private static func emptied(handedOver: Double) async throws -> TreeSummary {
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        let draft = NodeDraft<Int>(changes: [], bound: 1, depth: 1, estimate: 1, parentState: nil, branch: nil)
        _ = await tree.begin(root: root, children: [draft], iterations: 0)
        _ = await tree.offerIncumbent(objective: 1.5, x: [0], node: 0, source: "test", reportedObjective: 1.5)
        let node = try #require(await tree.next())
        _ = await tree.finish(node, children: [], iterations: 0, pruned: handedOver)
        let summary = await tree.summary()
        #expect(summary.closeReason == .complete)
        #expect(summary.nodesOpen == 0)
        return summary
    }

    /// "Within the gap" at the end of a search is the pruning test itself (§4.4), as it is
    /// where the search closes by its gap: a bound handed over by a prune exactly at the
    /// cutoff counts as closed. For the incumbent 1.5 the difference to the cutoff, computed
    /// again, is above the slack by a rounding (1.5000000000000945e-4 against 1.5e-4); the
    /// tree does not compute it again.
    @Test func aBoundHandedOverExactlyAtTheCutoffIsWithinTheGap() async throws {
        let slack = Gap().slack(for: 1.5)
        let cutoff = 1.5 - slack
        #expect(1.5 - cutoff > slack, "the rounding this test is about")
        let at = try await Self.emptied(handedOver: cutoff)
        #expect(at.provenBound == cutoff)
        #expect(at.boundWithinGap)
        let below = try await Self.emptied(handedOver: cutoff.nextDown)
        #expect(below.provenBound == cutoff.nextDown)
        #expect(!below.boundWithinGap)
    }

    /// Without an incumbent no bound is within the gap of one.
    @Test func withoutAnIncumbentNoBoundIsWithinTheGap() async throws {
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        _ = await tree.begin(root: Self.root, children: [], iterations: 0, pruned: 3)
        let summary = await tree.summary()
        #expect(summary.incumbent.x == nil)
        #expect(!summary.boundWithinGap)
    }
}
