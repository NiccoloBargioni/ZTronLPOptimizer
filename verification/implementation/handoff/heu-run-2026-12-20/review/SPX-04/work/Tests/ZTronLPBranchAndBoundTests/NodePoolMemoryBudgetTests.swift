import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPBranchAndBound

/// Rule L7 at the node pool: over the budget, the lowest-priority open nodes drop their parent
/// state, as few as it takes; with nothing left to drop and the pool still over, the tree
/// closes with `.memoryBudget` and keeps its incumbent. Sizes are what the tree's own
/// accounting gives a node, so the tests pin the rule and not the constants.
@Suite struct NodePoolMemoryBudgetTests {
    /// The parent state every child of the root shares.
    static let state = NodeState<Int>(state: 7, objective: 0, reducedCosts: [], values: [])

    static func nodeBytes(withState: Bool) -> Int {
        Node<Int>(
            id: 1, changes: [], bound: 0, depth: 1, estimate: 0, parentState: withState ? state : nil, branch: nil,
            attempt: 0
        ).approximateBytes
    }

    static var full: Int { nodeBytes(withState: true) }
    static var bare: Int { nodeBytes(withState: false) }

    /// A best-bound tree whose root has `children` children with bounds 1, 2, …, each holding
    /// the parent state. With `incumbent`, a solution far above those bounds exists first.
    static func tree(budget: Int, children: Int, incumbent: Bool = false) async -> SearchTree<Int> {
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: budget, objectiveStep: 0, started: Deadline.now)
        if incumbent {
            _ = await tree.offerIncumbent(objective: 1_000, x: [0], node: 0, source: "test", reportedObjective: 1_000)
        }
        let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)
        let drafts = (1...children).map {
            NodeDraft<Int>(changes: [], bound: Double($0), depth: 1, estimate: Double($0), parentState: state, branch: nil)
        }
        _ = await tree.begin(root: root, children: drafts, iterations: 0)
        return tree
    }

    /// Takes every open node, best bound first, and says which of them still hold their state.
    static func drain(_ tree: SearchTree<Int>) async -> [Bool] {
        var holdsState: [Bool] = []
        while let node = await tree.next() {
            #expect(node.bound == Double(holdsState.count + 1))
            holdsState.append(node.parentState != nil)
            _ = await tree.finish(node, children: [], iterations: 0)
        }
        return holdsState
    }

    /// Control: a pool that fits keeps every state.
    @Test func aPoolThatFitsKeepsEveryParentState() async {
        #expect(Self.bare > 0 && Self.full > Self.bare)
        let tree = await Self.tree(budget: 4 * Self.full, children: 4)
        #expect(await tree.closeReason == nil)
        #expect(await Self.drain(tree) == [true, true, true, true])
        #expect(await tree.closeReason == .complete)
    }

    /// The degrade step: four nodes with their states do not fit, two with and two without do.
    @Test func overBudgetTheLowestPriorityNodesLoseTheirStateFirst() async {
        let tree = await Self.tree(budget: 2 * Self.full + 2 * Self.bare, children: 4)
        #expect(await tree.closeReason == nil, "dropping two states is enough: the search goes on")
        #expect(await Self.drain(tree) == [true, true, false, false])
        #expect(await tree.closeReason == .complete)
    }

    @Test func onlyAsManyStatesAreDroppedAsTheBudgetRequires() async {
        let tree = await Self.tree(budget: 3 * Self.full + Self.bare, children: 4)
        #expect(await Self.drain(tree) == [true, true, true, false])
    }

    /// Four bare nodes fit in this budget and a fifth does not: with nothing left to drop the
    /// tree stops, keeping the incumbent.
    @Test func withNothingLeftToDropTheTreeClosesWithMemoryBudget() async {
        let budget = 4 * Self.bare + Self.bare / 2
        let fits = await Self.tree(budget: budget, children: 4)
        #expect(await fits.closeReason == nil)
        #expect(await Self.drain(fits) == [false, false, false, false])

        let over = await Self.tree(budget: budget, children: 5, incumbent: true)
        #expect(await over.closeReason == .memoryBudget)
        #expect(over.stopFlag.isSet)
        #expect(await over.next() == nil)
        let summary = await over.summary()
        #expect(summary.closeReason == .memoryBudget && summary.nodesOpen == 5)
        #expect(summary.incumbent.x == [0] && summary.incumbent.objective == 1_000)
    }
}
