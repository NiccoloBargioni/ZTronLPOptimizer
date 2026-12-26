import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Review of step TRE-03.5 (ageing of the dual-proof pool; the order of its rows in a
/// deterministic search): the helpers of the two suites below.
enum ReviewTRE03Step5 {
    static let inf = Double.infinity

    /// The row x_column ≥ 1.
    static func unit(_ column: Int32) -> DualProofRow {
        DualProofRow(columns: [column], coefficients: [1], constant: 1, usesCutoff: false, lastActive: 0)
    }

    static func tree(deterministic: Bool) -> SearchTree<Basis> {
        SearchTree<Basis>(
            columns: 8, selection: .bestBound, deterministic: deterministic, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: [Double](repeating: 0, count: 8),
            upper: [Double](repeating: 10, count: 8))
    }

    static func draft(_ bound: Double = -inf) -> NodeDraft<Basis> {
        NodeDraft<Basis>(changes: [], bound: bound, depth: 1, estimate: 0)
    }

    static let root = Node<Basis>(
        id: 0, changes: [], bound: -inf, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

    static func columns(_ tree: SearchTree<Basis>) async -> [[Int32]] {
        await tree.proofPool.rows.map(\.columns)
    }

    // MARK: Models

    /// `n` binaries under `m` knapsack rows with weights 10 to 60 and half the total weight as
    /// capacity; the profit of a column is its mean weight and 0 to 10 more. A minimization.
    static func knapsacks(_ seed: Int, n: Int, m: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(83_000 + seed))
        let a = (0..<m).map { _ in (0..<n).map { _ in rng.integer(in: 10...60) } }
        let c = (0..<n).map { j in -Double(a.reduce(0) { $0 + $1[j] } / m + rng.integer(in: 0...10)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            integers: (0..<n).map { Int32($0) },
            rows: a.map { row in (row.enumerated().map { ($0.offset, Double($0.element)) }, -inf, Double(row.reduce(0, +) / 2)) })
    }

    /// The optimum of `knapsacks(seed, n, m)` over its 2^n points, by a Gray code in integers.
    static func optimum(_ seed: Int, n: Int, m: Int) -> Double {
        let lp = knapsacks(seed, n: n, m: m)
        var a = [Int](repeating: 0, count: n * m)
        for j in 0..<n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { a[j * m + Int(lp.a.rowIndex[p])] = Int(lp.a.values[p]) }
        }
        let c = lp.c.map { Int($0) }
        var room = lp.ru.map { Int($0) }
        var (value, best, held) = (0, 0, 0)
        for k in 1..<(1 << n) {
            let j = k.trailingZeroBitCount
            let sign = held >> j & 1 == 0 ? 1 : -1
            held ^= 1 << j
            value += sign * c[j]
            var fits = true
            for i in 0..<m {
                room[i] -= sign * a[j * m + i]
                if room[i] < 0 { fits = false }
            }
            if fits && value < best { best = value }
        }
        return Double(best)
    }

    // MARK: A search that is watched

    struct Trace {
        /// The ids of the nodes in the order they were handed out.
        var handed: [Int] = []
        /// For every row that left the pool (none leaves by capacity while it holds fewer than
        /// 1,000): the nodes handed out between its last known use and its leaving.
        var idleWhenItLeft: [Int] = []
        /// Rows found at a node and gone before the next node was handed out: read by none.
        var neverRead = 0
        /// The largest number of nodes a row was idle for and still in the pool.
        var longestStay = 0
        var mostRows = 0
        var summary = TreeSummary(
            closeReason: .complete, incumbent: Incumbent(objective: .infinity, x: nil), provenBound: 0, relativeGap: nil,
            nodesProcessed: 0, nodesOpen: 0, lpIterations: 0, incumbentHistory: [], warnings: [], waiters: 0,
            boundWithinGap: false)
        var pool = DualProofPool()

        var line: String {
            "\(summary.closeReason) \(summary.incumbent.objective.bitPattern) \(summary.provenBound.bitPattern) "
                + "\(summary.nodesProcessed) \(summary.lpIterations) \(summary.nodesClosedByPropagation) \(summary.proofsAdded) "
                + "\(summary.cutoffProofsAdded) \(idleWhenItLeft) \(neverRead) \(pool.version) \(pool.ids) "
                + "\(pool.rows.map(\.lastActive)) \(pool.rows.map(\.constant.bitPattern)) \(handed)"
        }
    }

    /// The search of `TreeSearch.workerLoop` with one worker, node by node, on the rig of the
    /// group's tests. A use of a row is seen by its mark being this node's id; a use at a node
    /// with an id below the mark the row has is not seen, so an idle time here is at least the
    /// true one. `deterministic` false: the node order `selection`. At
    /// most `limit` nodes.
    static func traced(
        _ lp: CompiledLP, _ options: SearchOptions, deterministic: Bool, limit: Int,
        selection: NodeSelection = .bestBound
    ) async throws -> Trace {
        let made = try await NodePropagationTests.rig(lp, options: options)
        let tree: SearchTree<Basis>
        let search: TreeSearch<Simplex>
        if deterministic {
            tree = made.tree
            search = made.search
        } else {
            tree = SearchTree<Basis>(
                columns: lp.n, selection: selection, deterministic: false, gap: Gap(), nodeLimit: nil,
                memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: lp.xl, upper: lp.xu)
            let s = made.search
            search = TreeSearch(
                engine: s.engine, lp: lp, isInteger: s.isInteger, branching: s.branching, heuristics: s.heuristics,
                gap: s.gap, objectiveStep: s.objectiveStep, integrality: s.integrality, feasibility: s.feasibility,
                nodeIterationLimit: s.nodeIterationLimit, tree: tree, sink: s.sink, deadline: s.deadline,
                rootState: s.rootState, budget: s.budget, context: s.context, evaluator: nil, seed: 0, flip: 1,
                options: options)
        }
        guard case .optimal(let objective, let x, let d) = made.root.outcome else { throw NodePropagationTests.RootNotOptimal() }
        let bound = made.root.dualBound.map { min(objective, $0) } ?? objective
        let root = Node<Basis>(
            id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
        var worker = search.engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let first = try await search.expand(
            node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
            reducedCosts: Array(d.prefix(lp.n)), state: made.root.state, worker: &worker, gate: &gate, scratch: &scratch)
        var next = await tree.begin(root: root, children: first.children, iterations: first.iterations, pruned: first.pruned)

        var trace = Trace()
        var lastUse: [Int: Int] = [:]
        var known = Set<Int>()
        var added = await tree.proofsAdded
        while true {
            let current: Node<Basis>
            if let dive = next { current = dive } else if let taken = await tree.next() { current = taken } else { break }
            trace.handed.append(current.id)
            let count = trace.handed.count

            // What the pool lost and gained since the last node was processed.
            let pool = await tree.proofPool
            let total = await tree.proofsAdded
            let held = Set(pool.ids)
            for (id, use) in lastUse.sorted(by: { $0.key < $1.key }) where !held.contains(id) {
                trace.idleWhenItLeft.append(count - use)
                lastUse[id] = nil
            }
            // A row taken since the last node was handed out: in the pool now, or never read.
            let fresh = pool.ids.filter { known.insert($0).inserted }
            for id in fresh { lastUse[id] = count - 1 }
            trace.neverRead += total - added - fresh.count
            added = total
            trace.mostRows = max(trace.mostRows, pool.rows.count)
            for use in lastUse.values { trace.longestStay = max(trace.longestStay, count - use) }

            if count > limit {
                await tree.abandon(current, closing: .nodeLimit)
                break
            }
            let expansion = try await search.process(current, worker: &worker, gate: &gate, scratch: &scratch)
            let marked = await tree.proofPool
            for (slot, row) in marked.rows.enumerated() where row.lastActive == current.id && known.contains(marked.ids[slot]) {
                lastUse[marked.ids[slot]] = count
            }
            next = await tree.finish(
                current, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned,
                closedByPropagation: expansion.closedByPropagation)
        }
        trace.summary = await tree.summary()
        trace.pool = await tree.proofPool
        return trace
    }

    /// Nine searches with `dualProofs`, up to 5,000 nodes each: how many rows left the pool, how
    /// many of them within 500 nodes of a use, and how many before a node had read them.
    static func departures() async throws -> (left: Int, early: Int, never: Int) {
        try await withThrowingTaskGroup(of: (Int, Int, Int).self) { group in
            // Depth first with restarts; the default rule of `BranchAndBound`; pure best-bound.
            for (order, deterministic, selection) in [
                ("deterministic", true, NodeSelection.depthFirst), ("default order", false, .bestBoundWithPlunging(maxDepth: 32)),
                ("best bound", false, .bestBound),
            ] {
                for (seed, n, m) in [(11, 18, 6), (1, 22, 6), (2, 22, 8)] {
                    group.addTask {
                        let trace = try await traced(
                            knapsacks(seed, n: n, m: m), SearchOptions(dualProofs: true), deterministic: deterministic, limit: 5_000,
                            selection: selection)
                        let soon = trace.idleWhenItLeft.filter { $0 < BranchAndBoundConstants.dualProofIdleLimit }
                        print(
                            "R5|n \(n), seed \(seed), \(order): \(trace.handed.count) nodes, "
                                + "\(trace.summary.proofsAdded) rows, at most \(trace.mostRows) held, \(trace.idleWhenItLeft.count) left after "
                                + "\(trace.idleWhenItLeft.sorted()) idle nodes, \(trace.neverRead) never read, "
                                + "longest idle stay \(trace.longestStay), \(trace.summary.closeReason)")
                        return (trace.idleWhenItLeft.count, soon.count, trace.neverRead)
                    }
                }
            }
            var sum = (0, 0, 0)
            for try await one in group { sum = (sum.0 + one.0, sum.1 + one.1, sum.2 + one.2) }
            return sum
        }
    }
}

/// What the review of step TRE-03.5 found: red until it is repaired or decided.
@Suite struct ReviewTRE03Step5FindingTests {
    typealias R = ReviewTRE03Step5

    /// Finding 1. `age(now:)` compares ids, and ids are no clock: a node made early and handed
    /// out late has a low id. The row here is of use at each of the 99 nodes handed out (ids 1
    /// to 99); the 100th node handed out has the id 600. The row was of use one node ago, and
    /// "a row that closed a node or moved a bound less than `idleLimit` nodes ago stays"
    /// (`DualProofPool.age`; §8.9: "tightened no bound and closed no node in 500 nodes").
    @Test func aRowOfUseAtTheNodeBeforeStaysInThePool() async {
        let tree = R.tree(deterministic: false)
        await tree.addProof(R.unit(0), node: 0)
        let children = (1...600).map { R.draft($0 == 600 ? 99.5 : $0 < 100 ? Double($0) : 1_000) }
        _ = await tree.begin(root: R.root, children: children, iterations: 0)
        let ids = await tree.proofPool.ids
        for _ in 1...99 {
            guard let node = await tree.next() else { break }
            await tree.markProofsActive(ids: ids, node: node.id)
            _ = await tree.finish(node, children: [], iterations: 0)
        }
        let hundredth = await tree.next()
        let pool = await tree.proofPool
        #expect(pool.rows.count == 1, "of use at the 99th node, gone at the 100th, node \(hundredth?.id ?? -1)")
    }

    /// Finding 1, the deterministic order (depth first). Node 2, the root's second child, comes
    /// after the 598 nodes under node 1. The row found at it enters the pool in its `finish`,
    /// and the same call hands out the 600th node, id 600, and ages the pool: the row is gone
    /// before any node has read it.
    @Test func aRowFoundAtAnEarlyIdIsReadByTheNextNode() async {
        let tree = R.tree(deterministic: true)
        var node = await tree.begin(root: R.root, children: [R.draft(), R.draft()], iterations: 0)
        var count = 0
        while let current = node {
            count += 1
            if current.id == 2 {
                await tree.addProof(R.unit(0), node: 2)
                node = await tree.finish(current, children: [R.draft()], iterations: 0)
                break
            }
            node = await tree.finish(current, children: count < 598 ? [R.draft()] : [], iterations: 0)
            if node == nil { node = await tree.next() }
        }
        let (pool, added) = (await tree.proofPool, await tree.proofsAdded)
        #expect(pool.rows.count == 1, "node 2 was number \(count), the next is node \(node?.id ?? -1); \(added) row taken, version \(pool.version)")
    }

    /// Finding 1, the other direction. The row is found at node 700, the first one handed out,
    /// and is of no use at the 649 that follow, whose ids are 1 to 649. It should be gone at
    /// the 600th (`dualProofAgeingInterval`: idle for 500, "up to this many more").
    @Test func aRowIdleForSixHundredNodesHasLeft() async {
        let tree = R.tree(deterministic: false)
        _ = await tree.begin(root: R.root, children: (1...700).map { R.draft($0 == 700 ? 0 : Double($0)) }, iterations: 0)
        for count in 1...650 {
            guard let node = await tree.next() else { break }
            if count == 1 { await tree.addProof(R.unit(0), node: node.id) }
            _ = await tree.finish(node, children: [], iterations: 0)
        }
        let pool = await tree.proofPool
        #expect(pool.rows.isEmpty, "idle for 649 nodes, last of use at node \(pool.rows.first?.lastActive ?? -1)")
    }

    /// Finding 1, in searches: no row leaves the pool within 500 nodes of its last use, and
    /// none leaves before a node has read it.
    @Test func inASearchNoRowLeavesWithinFiveHundredNodesOfItsUse() async throws {
        let (left, early, never) = try await R.departures()
        #expect(early == 0 && never == 0, "\(left) rows left, \(early) within 500 nodes of a use, \(never) before a node had read them")
    }

    /// Finding 2, the comment of `SearchTree.addProof`: "the pool changes only between two
    /// nodes". A mark changes it while its node is out: the rows are held, the marks are not.
    @Test func aMarkOfANodeThatIsOutWaitsLikeItsRows() async {
        let tree = R.tree(deterministic: true)
        await tree.addProof(R.unit(0), node: 0)
        let ids = await tree.proofPool.ids
        var node = await tree.begin(root: R.root, children: [R.draft()], iterations: 0)
        if node == nil { node = await tree.next() }
        let before = await tree.proofPool.rows
        await tree.markProofsActive(ids: ids, node: node?.id ?? -1)
        let during = await tree.proofPool.rows
        #expect(before == during, "changed while node \(node?.id ?? -1) is out: \(during)")
    }

    /// Finding 3. The row's "Done when" on determinism is checked by six models whose searches
    /// have to hand out a hundred nodes before the pool is aged once. They do not: the test
    /// says nothing about a deterministic search with ageing.
    @Test func theDeterminismTestOfTheStepReachesAnAgeing() async throws {
        var longest = 0
        for lp in [NodePropagationTests.knapsack(), DualProofTests.packing(3), DualProofTests.packing(7), DualProofTests.model(2),
                   DualProofTests.model(5), DualProofTests.cycles(4)] {
            for options in DualProofTests.withProofs {
                longest = max(longest, try await R.traced(lp, options, deterministic: true, limit: .max).handed.count)
            }
        }
        #expect(longest >= BranchAndBoundConstants.dualProofAgeingInterval, "the longest search hands out \(longest) nodes")
    }
}

/// What the review of step TRE-03.5 checked and found right.
@Suite struct ReviewTRE03Step5ConfirmationTests {
    typealias R = ReviewTRE03Step5

    /// `age(now:)` against its definition on 500 drawn pools: the rows with now − lastActive
    /// below 500 stay, in order, with their ids; the version rises by one when a row left.
    @Test func ageingIsTheFilterOfItsDefinition() {
        var rng = SeededGenerator(seed: 85_001)
        for _ in 0..<500 {
            var pool = DualProofPool(capacity: 40)
            for k in 0..<rng.integer(in: 0...40) { pool.add(R.unit(Int32(k)), node: rng.integer(in: 0...1_200)) }
            let now = rng.integer(in: 0...1_800)
            let before = pool
            let stay = before.rows.indices.filter { now - before.rows[$0].lastActive < 500 }
            pool.age(now: now)
            #expect(pool.rows == stay.map { before.rows[$0] } && pool.ids == stay.map { before.ids[$0] })
            #expect(pool.version == before.version + (stay.count < before.rows.count ? 1 : 0))
        }
    }

    /// A worker's copy from before an ageing: its marks reach the rows that moved to other
    /// slots, and one for a row that left changes nothing; the tree hands it the new pool.
    @Test func aMarkFromAnOldCopyFindsTheRowThatMoved() {
        var pool = DualProofPool()
        for (k, node) in [10, 300, 400].enumerated() { pool.add(R.unit(Int32(k)), node: node) }
        let copy = pool
        pool.age(now: 600)
        #expect(pool.rows.map(\.columns) == [[1], [2]] && pool.version > copy.version)
        pool.markActive(ids: [copy.ids[2]], node: 610)
        pool.markActive(ids: [copy.ids[0]], node: 620)
        #expect(pool.rows.map(\.lastActive) == [300, 610])
        // The row that left may come back, under an id no row had.
        pool.add(R.unit(0), node: 630)
        #expect(!copy.ids.contains(pool.ids[2]) && Set(pool.ids).count == 3)
    }

    /// The third place that hands out a node: a worker that waits gets the 600th node from
    /// `finish` of the 599th, and the pool is aged there too. Ids and count agree in the chain.
    @Test func aNodeHandedToAWaitingWorkerCounts() async {
        let tree = R.tree(deterministic: false)
        await tree.addProof(R.unit(0), node: 50)
        _ = await tree.begin(root: R.root, children: [R.draft()], iterations: 0)
        for _ in 1...598 {
            guard let node = await tree.next() else { break }
            _ = await tree.finish(node, children: [R.draft()], iterations: 0)
        }
        guard let last = await tree.next() else {
            Issue.record("no 599th node")
            return
        }
        #expect(last.id == 599)
        let waiting = Task { await tree.next() }
        while await tree.summary().waiters == 0 { await Task.yield() }
        #expect(await R.columns(tree) == [[0]])
        _ = await tree.finish(last, children: [R.draft()], iterations: 0)
        let handed = await waiting.value
        #expect(handed?.id == 600)
        #expect(await R.columns(tree).isEmpty)
    }

    /// Without a row the ageing leaves no trace: version 0 and an empty pool after 1,200 nodes,
    /// which is the state of every search with the option off.
    @Test func anEmptyPoolAgesToItself() async {
        for deterministic in [true, false] {
            let tree = R.tree(deterministic: deterministic)
            var node = await tree.begin(root: R.root, children: [R.draft()], iterations: 0)
            for _ in 1...1_200 {
                if node == nil { node = await tree.next() }
                guard let current = node else { break }
                node = await tree.finish(current, children: [R.draft()], iterations: 0)
            }
            let pool = await tree.proofPool
            #expect(pool.version == 0 && pool.rows.isEmpty && pool.ids.isEmpty)
        }
    }

    /// Searches long enough for rows to age out: three deterministic runs agree in every number,
    /// the pool and the order of the nodes included, and the optimum is that of the 2^18 points,
    /// with one worker in both orders and with one and three threads through `BranchAndBound`.
    @Test func searchesWhoseRowsAgeOutRepeatAndKeepTheirOptimum() async throws {
        var left = 0
        for (seed, n, m) in [(11, 18, 6), (12, 18, 6)] {
            let lp = R.knapsacks(seed, n: n, m: m)
            let optimum = R.optimum(seed, n: n, m: m)
            // The gap of the searches is 1e-4 relative: below 1 at these values, which are whole.
            #expect(abs(optimum) * 1e-4 < 0.5)
            for options in [SearchOptions(dualProofs: true), SearchOptions(nodePropagation: true, dualProofs: true)] {
                let first = try await R.traced(lp, options, deterministic: true, limit: .max)
                for _ in 0..<2 {
                    let again = try await R.traced(lp, options, deterministic: true, limit: .max)
                    #expect(again.line == first.line)
                }
                let best = try await R.traced(lp, options, deterministic: false, limit: .max)
                #expect(abs(first.summary.incumbent.objective - optimum) < 1e-6 && abs(best.summary.incumbent.objective - optimum) < 1e-6)
                left += first.idleWhenItLeft.count + best.idleWhenItLeft.count
                for threads in [1, 3] {
                    let solved = try await ReviewTRE02Step7.solve(lp, options, deterministic: threads == 1, threads: threads)
                    #expect(abs((solved.objectiveValue ?? .nan) - optimum) < 1e-6, "\(threads) threads: \(solved.status)")
                }
                print(
                    "R5|n \(n), m \(m), seed \(seed), \(options.nodePropagation ? "both" : "alone"): deterministic \(first.handed.count) nodes, "
                        + "\(first.summary.proofsAdded) rows, \(first.idleWhenItLeft.count) left; best bound \(best.handed.count) nodes, "
                        + "\(best.summary.proofsAdded) rows, \(best.idleWhenItLeft.count) left; optimum \(optimum)")
            }
        }
        #expect(left > 0, "the premise: no row aged out")
    }
}
