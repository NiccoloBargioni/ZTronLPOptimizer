import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Finding B4-08. A node limit stops a search that still has work. A search that ends by
/// itself with the very node that reaches the limit reports its end, not the limit.
@Suite struct NodeLimitBoundaryTests {
    typealias Run = BranchAndBoundAnalysis<SimplexAnalysis>

    /// One thread and `deterministic`: the node count of the complete search is a fixed number.
    static func solve(_ lp: CompiledLP, nodeLimit: Int?) async throws -> Run {
        var context = SolveContext()
        context.threads = 1
        return try await BranchAndBound(nodeLimit: nodeLimit, deterministic: true).solve(lp, context: context)
    }

    /// The run without a limit next to the run limited to exactly its node count.
    struct Pair {
        let label: String
        let full: Run
        let exact: Run
    }

    static func expectSame(_ pair: Pair) {
        let (full, exact) = (pair.full, pair.exact)
        #expect(exact.status == full.status, "\(pair.label): \(exact.status)")
        #expect(exact.nodesProcessed == full.nodesProcessed && exact.nodesOpen == full.nodesOpen, "\(pair.label)")
        #expect(exact.objectiveValue == full.objectiveValue && exact.primal == full.primal, "\(pair.label)")
        #expect(exact.bound == full.bound && exact.gap == full.gap, "\(pair.label)")
        #expect(exact.lpIterations == full.lpIterations, "\(pair.label)")
    }

    @Test func aLimitEqualToTheNodesOfTheSearchGivesTheAnswerOfTheSearch() async throws {
        var models: [(String, CompiledLP)] = [300, 301, 302].map {
            ("seed \($0)", InstanceGenerator.randomMILP(rows: 5, columns: 12, seed: UInt64($0)))
        }
        // 3·(x₁ + x₃) + 5·(x₂ + x₄) = 7 has no integer point (3a + 5b = 7 has none with
        // a, b ≥ 0). Until PRE-23.5 (2026-12-22) the model was 2·(x₁ + x₂ + x₃ + x₄) = 7,
        // which the default root presolve now decides without a node (rule M3, integer rows:
        // the left side is even); these coefficients have no common divisor, so the tree
        // has to prove it, which is what this test needs.
        models.append((
            "infeasible",
            denseMIP(c: [1, 1, 1, 1], rows: [[3, 5, 3, 5]], rl: [7], ru: [7], xu: [10, 10, 10, 10], integer: [0, 1, 2, 3])
        ))
        var pairs: [Pair] = []
        for (label, lp) in models {
            let optimum = bruteForce(lp)
            let full = try await Self.solve(lp, nodeLimit: nil)
            #expect(full.status == (optimum == nil ? .infeasible : .optimal), "\(label): \(full.status)")
            if let optimum { #expect(abs((full.objectiveValue ?? .nan) - optimum) <= 1e-6, "\(label)") }
            let nodes = full.nodesProcessed
            try #require(nodes >= 3, "\(label) is solved in \(nodes) node(s): pick another instance")
            // Controls: one node short, work is left; one node to spare changes nothing.
            let short = try await Self.solve(lp, nodeLimit: nodes - 1)
            #expect(short.status.stopReason == .nodeLimit && short.nodesProcessed == nodes - 1, "\(label): \(short.status)")
            let spare = try await Self.solve(lp, nodeLimit: nodes + 1)
            #expect(spare.status == full.status && spare.nodesProcessed == nodes, "\(label): \(spare.status)")
            pairs.append(Pair(label: label, full: full, exact: try await Self.solve(lp, nodeLimit: nodes)))
        }
        // max x + y, x + y ≤ 4, x, y ∈ {0, …, 3}: the root LP is integral; one node under any limit.
        let rootOnly = denseMIP(c: [1, 1], rows: [[1, 1]], rl: [-inf], ru: [4], xu: [3, 3], integer: [0, 1], sense: .maximize)
        let unlimited = try await Self.solve(rootOnly, nodeLimit: nil)
        #expect(bruteForce(rootOnly) == 4 && unlimited.status == .optimal && unlimited.objectiveValue == 4)
        #expect(unlimited.nodesProcessed == 1)
        for limit in [0, 1] {
            let limited = try await Self.solve(rootOnly, nodeLimit: limit)
            pairs.append(Pair(label: "root only, limit \(limit)", full: unlimited, exact: limited))
        }
        for pair in pairs { Self.expectSame(pair) }
    }

    /// A root that was not expanded is not a finished search, whatever the limit.
    @Test func aStoppedRootIsNotAProofUnderALimitOfOneNode() async throws {
        for heuristics in [Heuristics.default, Heuristics(rounding: false)] {
            let analysis = try await BranchAndBound(
                engine: StopsAfterRootEngine(signal: .deadline), heuristics: heuristics, nodeLimit: 1
            ).solve(slackKnapsack())
            #expect(analysis.status.stopReason == .timeLimit, "\(analysis.status)")
            #expect(analysis.nodesProcessed == 1)
        }
    }

    // MARK: At the tree

    static let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

    /// A best-bound tree with an objective step of 1 and a limit of two nodes: the root with the
    /// given children, then the best child, handed back childless. With `incumbent`, a solution
    /// of that value is found while the child is processed.
    static func afterTwoNodes(children: [Double], incumbent: Double? = nil) async throws -> SearchTree<Int> {
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: 2,
            memoryBudget: .max, objectiveStep: 1, started: Deadline.now)
        let drafts = children.map {
            NodeDraft<Int>(changes: [], bound: $0, depth: 1, estimate: $0, parentState: nil, branch: nil)
        }
        _ = await tree.begin(root: root, children: drafts, iterations: 0)
        let node = try #require(await tree.next())
        if let incumbent {
            _ = await tree.offerIncumbent(objective: incumbent, x: [0], node: node.id, source: "test", reportedObjective: incumbent)
        }
        _ = await tree.finish(node, children: [], iterations: 0)
        return tree
    }

    @Test func theNodeThatEndsTheSearchAtTheLimitEndsIt() async throws {
        let last = try await Self.afterTwoNodes(children: [1])
        // The open node at 4.5 cannot improve on 5 by a step: it proves 5, and the gap closes.
        // Corrected by the closing review of group STB-03, finding 1: the assertions read
        // `.complete` for this tree, with no node open and the proven bound 4.5 ("the gap of
        // 0.5 is not closed"), the tree's bound then being the smallest part whatever the
        // cutoff. Their replacements were recorded red on the code before the repair
        // (`redgreen-stb03/group-review-1-existing-red.txt`).
        let overtaken = try await Self.afterTwoNodes(children: [3, 4.5], incumbent: 5)
        // The open node at 9 leaves the proven bound at the incumbent: the gap is closed.
        let gap = try await Self.afterTwoNodes(children: [3, 9], incumbent: 5)
        let reasons = [await last.closeReason, await overtaken.closeReason, await gap.closeReason]
        let summary = await overtaken.summary()
        #expect(reasons == [.complete, .gapReached, .gapReached], "\(reasons)")
        #expect(summary.nodesProcessed == 2 && summary.nodesOpen == 1 && summary.provenBound == 5)
        #expect(await last.next() == nil)
    }

    /// Controls: a node still open below the cutoff, or one in flight, makes it a limit stop.
    @Test func workLeftAtTheLimitIsALimitStop() async throws {
        let open = try await Self.afterTwoNodes(children: [1, 2])
        #expect(await open.closeReason == .nodeLimit)
        #expect(await open.summary().nodesOpen == 1)

        let flying = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: 2,
            memoryBudget: .max, objectiveStep: 1, started: Deadline.now)
        let drafts = [1.0, 2.0].map {
            NodeDraft<Int>(changes: [], bound: $0, depth: 1, estimate: $0, parentState: nil, branch: nil)
        }
        _ = await flying.begin(root: Self.root, children: drafts, iterations: 0)
        let first = try #require(await flying.next())
        let second = try #require(await flying.next())
        _ = await flying.finish(first, children: [], iterations: 0)
        #expect(await flying.closeReason == .nodeLimit)
        await flying.abandon(second)
        #expect(await flying.summary().nodesOpen == 1)
    }
}
