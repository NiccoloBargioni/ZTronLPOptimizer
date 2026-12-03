import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// A node limit stops a search that still has work. A search that finishes with the very node
/// that reaches the limit has proved its answer, and reports the proof, not the stop.
@Suite struct NodeLimitBoundaryTests {
    /// One thread, so that the node count of the complete search is a fixed number.
    static func solve(_ lp: CompiledLP, nodeLimit: Int?) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = SolveContext()
        context.threads = 1
        return try await BranchAndBound(nodeLimit: nodeLimit, deterministic: true).solve(lp, context: context)
    }

    @Test func aLimitEqualToTheNodesOfTheCompleteSearchReportsOptimal() async throws {
        for seed in [300, 301, 302] {
            let lp = InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: UInt64(seed), upper: 1)
            let optimum = try #require(bruteForce(lp))
            let full = try await Self.solve(lp, nodeLimit: nil)
            #expect(full.status == .optimal && abs(full.objectiveValue! - optimum) <= 1e-6, "seed \(seed)")
            let nodes = full.nodesProcessed
            try #require(nodes >= 3, "seed \(seed) is solved in \(nodes) node(s): pick another instance")

            // Control: one node short, the search is not over and the limit is what stopped it.
            let short = try await Self.solve(lp, nodeLimit: nodes - 1)
            #expect(short.status.stopReason == .nodeLimit, "seed \(seed): \(short.status)")
            #expect(short.nodesProcessed == nodes - 1)

            // Exactly the nodes the search needs: the same proof as without a limit.
            let exact = try await Self.solve(lp, nodeLimit: nodes)
            #expect(exact.status == .optimal, "seed \(seed): \(exact.status)")
            #expect(exact.nodesProcessed == nodes && exact.nodesOpen == 0)
            #expect(exact.objectiveValue == full.objectiveValue && exact.bound == full.bound && exact.gap == full.gap)
            #expect(exact.primal == full.primal)

            // Control: one node to spare changes nothing.
            let spare = try await Self.solve(lp, nodeLimit: nodes + 1)
            #expect(spare.status == .optimal && spare.nodesProcessed == nodes)
        }
    }

    /// The smallest member of the family: a model whose root LP is integral, with a limit of
    /// one node (or none at all: the root is always processed).
    @Test func aModelSolvedAtTheRootIsOptimalUnderALimitOfOneNode() async throws {
        // max x + y  s.t.  x + y ≤ 4, x, y ∈ {0, …, 3}: every vertex of the relaxation is integral.
        let lp = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [4], xu: [3, 3], integer: [0, 1], sense: .maximize)
        #expect(bruteForce(lp) == 4)
        for limit in [0, 1, 2] {
            let analysis = try await BranchAndBound(nodeLimit: limit).solve(lp)
            #expect(analysis.status == .optimal, "nodeLimit \(limit): \(analysis.status)")
            #expect(analysis.objectiveValue == 4 && analysis.nodesProcessed == 1)
        }
    }

    /// The same boundary without an incumbent: 2·(x₁ + x₂ + x₃ + x₄) = 7 has no integer
    /// solution, and the search that proves it with its last node says `.infeasible`.
    @Test func aLimitEqualToTheNodesOfAnInfeasibilityProofReportsInfeasible() async throws {
        let lp = denseMIP(c: [1, 1, 1, 1], rows: [[2, 2, 2, 2]], rl: [7], ru: [7], xu: [10, 10, 10, 10], integer: [0, 1, 2, 3])
        #expect(bruteForce(lp) == nil)
        let full = try await Self.solve(lp, nodeLimit: nil)
        #expect(full.status == .infeasible)
        let nodes = full.nodesProcessed
        try #require(nodes >= 3)
        let short = try await Self.solve(lp, nodeLimit: nodes - 1)
        #expect(short.status == .noSolution(stoppedBy: .nodeLimit), "\(short.status)")
        let exact = try await Self.solve(lp, nodeLimit: nodes)
        #expect(exact.status == .infeasible, "\(exact.status)")
        #expect(exact.nodesProcessed == nodes && exact.nodesOpen == 0)
    }

    // MARK: At the tree

    static func tree(nodeLimit: Int) -> SearchTree<Int> {
        SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nodeLimit,
            memoryBudget: .max, objectiveStep: 1, started: Deadline.now)
    }

    static let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

    static func draft(bound: Double) -> NodeDraft<Int> {
        NodeDraft(changes: [], bound: bound, depth: 1, estimate: bound, parentState: nil, branch: nil)
    }

    @Test func theLastNodeOfATreeCompletesItEvenAtTheLimit() async throws {
        let tree = Self.tree(nodeLimit: 3)
        _ = await tree.begin(root: Self.root, children: [Self.draft(bound: 1), Self.draft(bound: 2)], iterations: 0)
        let first = try #require(await tree.next())
        _ = await tree.finish(first, children: [], iterations: 0)
        #expect(await tree.closeReason == nil)
        let second = try #require(await tree.next())
        _ = await tree.finish(second, children: [], iterations: 0)
        // Three nodes processed, the limit, and nothing left: complete.
        #expect(await tree.closeReason == .complete)
        #expect(await tree.next() == nil)
    }

    /// Open nodes the incumbent has overtaken are no work: they are pruned, not counted as open.
    @Test func openNodesTheIncumbentPrunesDoNotMakeItALimitStop() async throws {
        let tree = Self.tree(nodeLimit: 2)
        _ = await tree.begin(root: Self.root, children: [Self.draft(bound: 3), Self.draft(bound: 9)], iterations: 0)
        let node = try #require(await tree.next())
        #expect(node.bound == 3)
        // An incumbent of 5 found while processing it: the open node with bound 9 cannot improve on it.
        _ = await tree.offerIncumbent(objective: 5, x: [0], node: node.id, source: "test", reportedObjective: 5)
        _ = await tree.finish(node, children: [], iterations: 0)
        #expect(await tree.closeReason == .complete)
        let summary = await tree.summary()
        #expect(summary.nodesProcessed == 2 && summary.nodesOpen == 0)
        #expect(summary.provenBound == 5)
    }

    /// Controls: with a node still open below the cutoff, or one in flight, the limit stops the search.
    @Test func workLeftAtTheLimitIsALimitStop() async throws {
        let open = Self.tree(nodeLimit: 2)
        _ = await open.begin(root: Self.root, children: [Self.draft(bound: 1), Self.draft(bound: 2)], iterations: 0)
        let node = try #require(await open.next())
        _ = await open.finish(node, children: [], iterations: 0)
        #expect(await open.closeReason == .nodeLimit)
        #expect(await open.summary().nodesOpen == 1)

        let flying = Self.tree(nodeLimit: 2)
        _ = await flying.begin(root: Self.root, children: [Self.draft(bound: 1), Self.draft(bound: 2)], iterations: 0)
        let a = try #require(await flying.next())
        let b = try #require(await flying.next())
        _ = await flying.finish(a, children: [], iterations: 0)
        #expect(await flying.closeReason == .nodeLimit)
        await flying.abandon(b)
        #expect(await flying.summary().nodesOpen == 1)
    }
}
