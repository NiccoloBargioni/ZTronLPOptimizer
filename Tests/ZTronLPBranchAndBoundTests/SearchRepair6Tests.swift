import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The sixth repair pass of the search (2026-12-24), for finding 1 of the review of group TRE-02: with
// `nodePropagation` and `dualProofs` together a search lost a point that the first alone returns
// (`ReviewTRE02GroupFindingTests.besideNodePropagationTheOptionLosesNoPointTheFinalCheckAccepts`). For the
// repair, tests that the defect is gone and tests that healthy input is treated as before.

private let inf = Double.infinity

@Suite struct SearchRepair6Tests {
    typealias G = ReviewTRE02Group

    // MARK: The defect

    /// A model of `ReviewTRE02Group.edgeCycle` whose point was lost, or lost to a worse one, and the
    /// value of the search with `nodePropagation` alone.
    struct Lost: Sendable, CustomTestStringConvertible {
        let seed: Int
        let method: Simplex.Method
        let value: Double
        /// The value with both options where it is a better one than `value`.
        var better: Double? = nil
        var testDescription: String { "edge cycle \(seed), \(method)" }
    }

    /// 81, 171 and 297: every leaf with a point was closed, because its whole solve found none inside the
    /// bounds that a pooled row had set. 26: so was the best one. 51: that solve had a point, which
    /// missed another row than the one where the final check allows it, and the search ended in a
    /// numerical failure. 1279 and 1387: as 81, and lost as well by a second search of the leaf alone.
    ///
    /// 51 was -15.7 with both options too until 2026-12-24. Since `Simplex.withinTheCheck` the search
    /// with both finds -15.9, at a point that misses no row by more than 0.03 of what the checker allows:
    /// in exact arithmetic no point holds the model, and -15.9 is the best value of a point that the
    /// checker accepts. HiGHS 1.16.1 answers -15.9, with presolve and without.
    static let lost = [
        Lost(seed: 81, method: .dual, value: -20.9), Lost(seed: 81, method: .primal, value: -20.9),
        Lost(seed: 171, method: .dual, value: -15.4), Lost(seed: 171, method: .primal, value: -15.4),
        Lost(seed: 297, method: .primal, value: -3.3), Lost(seed: 26, method: .dual, value: -26.4),
        Lost(seed: 51, method: .primal, value: -15.7, better: -15.9), Lost(seed: 1279, method: .primal, value: -22.2),
        Lost(seed: 1387, method: .dual, value: -9), Lost(seed: 1387, method: .primal, value: -9),
    ]

    /// The defect: the answer with both options is the one with `nodePropagation` alone, or the better one
    /// that is written beside it.
    @Test(arguments: lost) func aModelThatLostItsPointAnswersAsWithoutTheOption(_ model: Lost) async throws {
        let lp = G.edgeCycle(model.seed).lp
        let without = try await G.answer(lp, engine: Simplex(model.method), G.propagation)
        let with = try await G.answer(lp, engine: Simplex(model.method), G.both)
        try #require(abs((without.value ?? inf) - model.value) < 1e-6, "the premise: \(without.status) \(without.value ?? .nan)")
        #expect(abs((with.value ?? inf) - (model.better ?? model.value)) < 1e-6, "\(with.status) \(with.value ?? .nan)")
        #expect(with.status == without.status)
        if let point = with.point { #expect(FinalCheck.isAcceptedByTheChecker(point, on: lp)) }
    }

    /// The cause, on model 81. A pooled row fixes x_1, x_3 and x_5 at 0 under x_4 = x_6 = 1 (columns from 1
    /// on), and the point of the search without the pool has them there. Solved whole under the
    /// branchings alone, the leaf has a point, in which x_5 stands a little below 0 and pays the
    /// 1e-6 that a side is short of; its rounding is a point for the final check and none for
    /// `IncumbentRule`. Under the bounds of the pool the same solve says that there is none, and
    /// that same rounded point lies inside them. All of it on the problem the tree searches, whose
    /// bounds the root presolve has tightened; the solve of the model as given finds that point.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func whatThePoolFixesLeavesALeafNothingToPayWith(_ method: Simplex.Method) async throws {
        let model = G.edgeCycle(81).lp
        let engine = Simplex(method)
        let lp = BranchAndBound(engine: engine).rootPresolve(model, tolerances: engine.searchTolerances).reduced
        func fixed(_ column: Int32, _ value: Double) -> BoundChange { BoundChange(column: column, lower: value, upper: value) }
        let branchings = [fixed(3, 1), fixed(5, 1)]
        let narrowed = [fixed(0, 0), fixed(2, 0), fixed(3, 1), fixed(4, 0), fixed(5, 1)]
        let wide = try await engine.solve(lp.applying(branchings).relaxed())
        #expect(wide.status == .optimal)
        var point = try #require(wide.primal)
        #expect(point[4] < 0 && point[4] > -1e-7, "x_5 = \(point[4])")
        for column in lp.integerColumns { point[Int(column)] = point[Int(column)].rounded() }
        #expect(!IncumbentRule.admits(point, on: model, feasibility: Tolerances.default.primalFeasibility))
        #expect(FinalCheck.isAcceptedByTheChecker(point, on: model))
        #expect(narrowed.allSatisfy { $0.lower <= point[Int($0.column)] && point[Int($0.column)] <= $0.upper })
        let narrow = try await engine.solve(lp.applying(narrowed).relaxed())
        #expect(narrow.status == .infeasible, "\(narrow.status)")
    }

    // MARK: The defect at a node's LP

    /// A model of the kind of `ReviewTRE02Group.edgeCycle` whose binaries weigh as much in the three rows as the
    /// columns of the cycle: row i is −unit · Σ weights_j x_j + scale · (y_i − y_(i+1)) ≥ −unit · side, the last
    /// one short by `short`, and a fourth row asks of the binaries what the three together allow them.
    /// So no point meets all four, and the best ones miss the sides of the three by `short` together.
    struct LostAtTheLP: Sendable, CustomTestStringConvertible {
        let seed: Int
        let method: Simplex.Method
        /// The value of the search with `nodePropagation` alone.
        let value: Double
        let lp: CompiledLP
        var testDescription: String { "steep cycle \(seed), \(method)" }

        init(
            _ seed: Int, _ method: Simplex.Method, value: Double, scale: Double, unit: Double, short: Double,
            weights: [[Int]], sides: [Int], cost: [Double]
        ) {
            let k = cost.count
            var rows: [G.Row] = []
            for i in 0..<3 {
                var entries: [(Int, Double)] = [(k + i, scale), (k + (i + 1) % 3, -scale)]
                for j in 0..<k where weights[i][j] > 0 { entries.append((j, -unit * Double(weights[i][j]))) }
                rows.append((entries, -unit * Double(sides[i]) + (i == 2 ? short : 0), Double.infinity))
            }
            let total = (0..<k).map { j in weights.reduce(0) { $0 + $1[j] } }
            rows.append(
                ((0..<k).filter { total[$0] > 0 }.map { ($0, Double(total[$0])) }, Double(sides.reduce(0, +)), Double.infinity))
            self.seed = seed
            self.method = method
            self.value = value
            lp = G.problem(
                c: cost.map { -$0 } + [0, 0, 0], xl: [Double](repeating: 0, count: k + 3),
                xu: [Double](repeating: 1, count: k) + [100, 100, 100], integers: (0..<k).map { Int32($0) }, rows: rows)
        }
    }

    static func steep1743(_ method: Simplex.Method) -> LostAtTheLP {
        LostAtTheLP(
            1743, method, value: -46.4, scale: 1e3, unit: 455.4787958513816, short: 0.0002576924181400771,
            weights: [[0, 7, 0, 0, 4, 9, 9, 0], [2, 0, 9, 5, 0, 2, 5, 0], [6, 0, 0, 3, 0, 0, 4, 0]], sides: [16, 16, 10],
            cost: [4.3, 8.7, 9, 4.6, 9.8, 8.3, 9.8, 9.5])
    }

    static let lostAtTheLP = [
        steep1743(.dual), steep1743(.primal),
        LostAtTheLP(
            1219, .dual, value: -34.5, scale: 1e4, unit: 3394.7085155861932, short: 0.0028409232411371805,
            weights: [[0, 0, 4, 0, 4, 0, 0], [8, 0, 6, 0, 5, 6, 0], [1, 0, 2, 0, 3, 0, 8]], sides: [4, 12, 10],
            cost: [7.8, 3, 9.5, 7.6, 9.1, 7.8, 6.6]),
        LostAtTheLP(
            1177, .dual, value: -23, scale: 1e4, unit: 2116.8916821991997, short: 0.0024214306663442975,
            weights: [[2, 4, 2, 9, 0, 8, 3, 0], [0, 7, 3, 1, 9, 6, 0, 4], [7, 7, 4, 0, 8, 0, 1, 7]], sides: [15, 12, 21],
            cost: [8.6, 7.1, 5.2, 6.4, 7, 2.8, 3.7, 4.8]),
        LostAtTheLP(
            1625, .dual, value: -21.9, scale: 1e5, unit: 11550.493100054513, short: 0.01339508496982172,
            weights: [[1, 7, 2, 0, 1, 4, 8], [9, 0, 4, 0, 5, 0, 6], [0, 0, 8, 7, 0, 6, 0]], sides: [9, 11, 7],
            cost: [5.8, 3.7, 6.4, 2, 8.7, 2.3, 9.5]),
    ]

    /// The same defect one step earlier, found after the first repair by a family of 9,600 searches, ten of
    /// which still lost their point. With what a pooled row fixes the node has no LP point left that could
    /// be refused: the LP itself is infeasible, by what a binary 1.4e-7 off its value paid before, and the
    /// node was closed as one without a point.
    @Test(arguments: lostAtTheLP) func aNodeLPInsideThePoolsBoundsLosesNoPoint(_ model: LostAtTheLP) async throws {
        for plain in [true, false] {
            let without = try await G.answer(model.lp, engine: Simplex(model.method), G.propagation, plain: plain)
            let with = try await G.answer(model.lp, engine: Simplex(model.method), G.both, plain: plain)
            try #require(abs((without.value ?? inf) - model.value) < 1e-6, "the premise: \(without.status) \(without.value ?? .nan)")
            #expect((with.value ?? inf) < model.value + 1e-6, "\(with.status) \(with.value ?? .nan)")
            #expect(with.status == without.status)
            if let point = with.point { #expect(FinalCheck.isAcceptedByTheChecker(point, on: model.lp)) }
        }
    }

    /// The cause, on model 1743. In the last node that the pool leaves of it every binary is fixed, and the sum of
    /// the three rows asks for the 2.6e-4 that their sides are short of: a certificate, and a true one of the
    /// sides as they are. The final check lets those sides be missed by 1.9e-2 together, and accepts a point
    /// there. Binaries that weigh one more than the three rows allow make the same sum ask for a unit of 455,
    /// and that is a certificate of both. Without a ray, or with one that leans on a side a row does not
    /// have, nothing is proven.
    @Test func aRayWithinWhatTheFinalCheckAllowsProvesNoNodeEmpty() {
        let lp = Self.steep1743(.dual).lp
        func node(_ binaries: [Double]) -> CompiledLP {
            lp.applying(binaries.enumerated().map { BoundChange(column: Int32($0.offset), lower: $0.element, upper: $0.element) })
        }
        let point = [0, 0, 1, 0, 1, 1, 1, 1, 2.732872517415872, 0, 0]
        #expect(FinalCheck.isAcceptedByTheChecker(point, on: lp))
        let ray = [1.0, 1, 1, 0]
        let short = node(Array(point[..<8]))
        let check = short.farkasCheck(ray)
        #expect(check.certifies && abs(check.value - 0.0002576924181400771) < 1e-9, "\(check.value)")
        #expect(!FinalCheck.provesNoAcceptedPoint(ray, on: short))
        let empty = node([1, 0, 1, 1, 0, 0, 1, 1])
        #expect(empty.farkasCheck(ray).certifies)
        #expect(FinalCheck.provesNoAcceptedPoint(ray, on: empty))
        #expect(!FinalCheck.provesNoAcceptedPoint(nil, on: empty))
        #expect(!FinalCheck.provesNoAcceptedPoint([-1, -1, -1, 0], on: empty))
    }

    // MARK: Healthy models

    /// `ReviewTRE02Group.edgeCycle` with room: the sides of its three rows moved out by 0.03 of the
    /// row's smallest step, a thousand times what any judge of a point allows and too little for
    /// another set of binaries.
    static func cycleWithRoom(_ seed: Int) -> CompiledLP {
        let lp = G.edgeCycle(seed).lp
        var step = [Double](repeating: inf, count: lp.rl.count)
        for j in 0..<6 {
            for k in lp.a.range(ofColumn: j) {
                let row = Int(lp.a.rowIndex[k])
                step[row] = min(step[row], abs(lp.a.values[k]))
            }
        }
        var lower = lp.rl
        for i in 0..<3 where step[i] < inf { lower[i] -= 0.03 * step[i] }
        return CompiledLP(
            a: lp.a, c: lp.c, sense: lp.sense, xl: lp.xl, xu: lp.xu, rl: lower, ru: lp.ru, integerColumns: lp.integerColumns)
    }

    /// What the searches of a family took: nodes, and nodes closed before their LP, without the pool
    /// and with it.
    struct Work: Equatable, Sendable, CustomStringConvertible {
        var without = 0, with = 0, closedWithout = 0, closedWith = 0
        var description: String { "\(without) nodes, \(with) with the pool; \(closedWithout) and \(closedWith) closed before their LP" }
    }

    static func work(_ models: [CompiledLP], _ method: Simplex.Method) async throws -> Work {
        var work = Work()
        for lp in models {
            for plain in [true, false] {
                let without = try await G.answer(lp, engine: Simplex(method), G.propagation, plain: plain)
                let with = try await G.answer(lp, engine: Simplex(method), G.both, plain: plain)
                #expect(with.status == without.status)
                #expect(abs((with.value ?? 0) - (without.value ?? 0)) < 1e-6)
                work.without += without.nodes
                work.with += with.nodes
                work.closedWithout += without.closed
                work.closedWith += with.closed
            }
        }
        return work
    }

    /// The work of the search before the repair, read from the build in which the test above was red.
    struct Before: Sendable, CustomTestStringConvertible {
        let method: Simplex.Method
        let cycles: Work, pure: Work, mixed: Work
        var testDescription: String { "\(method)" }
    }

    static let before = [
        Before(
            method: .dual, cycles: Work(without: 718, with: 629, closedWithout: 37, closedWith: 82),
            pure: Work(without: 435, with: 431, closedWithout: 114, closedWith: 112),
            mixed: Work(without: 338, with: 336, closedWithout: 46, closedWith: 56)),
        Before(
            method: .primal, cycles: Work(without: 718, with: 627, closedWithout: 37, closedWith: 82),
            pure: Work(without: 424, with: 413, closedWithout: 111, closedWith: 106),
            mixed: Work(without: 338, with: 338, closedWithout: 46, closedWith: 57)),
    ]

    /// Healthy input: where no leaf is refused, nothing is searched again, and the search takes the
    /// nodes it took and closes those that it closed before their LP.
    @Test(arguments: before) func aHealthyModelTakesTheNodesItTook(_ before: Before) async throws {
        let cycles = try await Self.work((0..<60).map(Self.cycleWithRoom), before.method)
        let pure = try await Self.work((0..<40).map(G.pure), before.method)
        let mixed = try await Self.work((0..<40).map { G.mixed($0).lp }, before.method)
        #expect(cycles == before.cycles, "cycles: \(cycles)")
        #expect(pure == before.pure, "pure: \(pure)")
        #expect(mixed == before.mixed, "mixed: \(mixed)")
    }

    // MARK: The way back

    /// Five binaries of which 2x_0 + … + 2x_4 ≤ 5 takes two and a half, the first ones first: every
    /// node at which none of the last three is at 1 has a fractional LP point.
    static let halves = denseMIP(
        c: [-3, -2, -1.9, -1.8, -1.7], rows: [[2, 2, 2, 2, 2]], rl: [-inf], ru: [5], xu: [1, 1, 1, 1, 1],
        integer: [0, 1, 2, 3, 4])

    /// A node of `halves` at which a row of the pool, −x_0 ≥ 0, moves a bound gives its children the node
    /// as it came, and a child gives the same one on. A node at which no row does gives none. A node of
    /// a second search reads no row: it has the children it had before there was one.
    @Test func theNodesBelowABoundOfThePoolKnowWhereItCameFrom() async throws {
        let rig = try await NodePropagationTests.rig(Self.halves, options: G.both)
        var worker = rig.search.engine.makeWorker(lp: Self.halves, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        func children(_ node: Node<Basis>) async throws -> [NodeDraft<Basis>] {
            try await rig.search.process(node, worker: &worker, gate: &gate, scratch: &scratch).children
        }
        let atZero = BoundChange(column: 0, lower: 0, upper: 0)
        let came = [BoundChange(column: 4, lower: 0, upper: 0)]

        let without = try await children(NodePropagationTests.node(came, id: 3))
        #expect(without.count == 2)
        #expect(without.allSatisfy { $0.proofOrigin == nil && !$0.leavesProofsAlone && !$0.changes.contains(atZero) })

        let row = DualProofRow(columns: [0], coefficients: [-1], constant: 0, usesCutoff: false, lastActive: 0)
        #expect(await rig.tree.addProof(row, node: 0))
        let below = try await children(NodePropagationTests.node(came, id: 5))
        #expect(below.count == 2 && below.allSatisfy { $0.changes.contains(atZero) })
        #expect(below.allSatisfy { $0.proofOrigin?.node.id == 5 && $0.proofOrigin?.node.changes == came })

        // With x_3 at 1 there is one and a half left, and a fractional point again.
        let child = try #require(below.first { $0.branch?.up == true })
        let node = Node(
            id: 6, changes: child.changes, bound: child.bound, depth: child.depth, estimate: child.estimate,
            parentState: child.parentState, branch: child.branch, attempt: 0, proofOrigin: child.proofOrigin)
        let further = try await children(node)
        #expect(further.count == 2 && further.allSatisfy { $0.proofOrigin === child.proofOrigin })

        // What a refused leaf below asks for: node 5 as it came, without the pool.
        let again = try #require(rig.search.searchedAgain(node))
        #expect(again.changes == came && again.bound == -inf && again.depth == 1 && again.parentState == nil)
        #expect(again.leavesProofsAlone && again.secondSearchOf == 5 && again.proofOrigin == nil)
        #expect(rig.search.searchedAgain(NodePropagationTests.node(came, id: 3)) == nil)

        var second = NodePropagationTests.node(came, id: 8)
        second.leavesProofsAlone = true
        let there = try await children(second)
        #expect(there.map(\.changes) == without.map(\.changes))
        #expect(there.allSatisfy { $0.proofOrigin == nil && $0.leavesProofsAlone && $0.secondSearchOf == nil })
        #expect(rig.search.searchedAgain(second) == nil)
    }

    /// The tree searches an origin again once, whichever of its leaves asks first; another origin has
    /// its own second search.
    @Test func theTreeSearchesAnOriginAgainOnce() async throws {
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil, memoryBudget: .max,
            objectiveStep: 0, started: Deadline.now)
        func draft(_ bound: Double, again origin: Int? = nil) -> NodeDraft<Int> {
            NodeDraft(
                changes: [], bound: bound, depth: 1, estimate: bound, parentState: nil, branch: nil,
                leavesProofsAlone: origin != nil, secondSearchOf: origin)
        }
        let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)
        let first = try #require(await tree.begin(root: root, children: [draft(1), draft(2), draft(3)], iterations: 0))
        let again = try #require(await tree.finish(first, children: [draft(0.5, again: 7)], iterations: 0))
        #expect(again.leavesProofsAlone && again.bound == 0.5 && again.proofOrigin == nil)
        #expect(await tree.finish(again, children: [], iterations: 0) == nil)

        let second = try #require(await tree.next())
        #expect(await tree.finish(second, children: [draft(0.5, again: 7)], iterations: 0) == nil)
        #expect(await tree.nodesOpen == 1)

        let third = try #require(await tree.next())
        let other = try #require(await tree.finish(third, children: [draft(0.5, again: 9)], iterations: 0))
        #expect(other.leavesProofsAlone)
        #expect(await tree.finish(other, children: [], iterations: 0) == nil)
        #expect(await tree.next() == nil)
        let summary = await tree.summary()
        #expect(summary.closeReason == .complete && summary.nodesProcessed == 6)
    }

    /// Rule L7: a node that gives up its parent's state gives up its origin's too, which the origin would
    /// hold in memory uncounted, and can still be taken back to it.
    @Test func aNodeThatGivesUpItsStateKeepsItsOriginWithoutOne() async throws {
        let came = [BoundChange(column: 0, lower: 1, upper: 1)]
        let origin = ProofOrigin(
            Node<Int>(
                id: 4, changes: came, bound: -3, depth: 1, estimate: 0, parentState: NodePoolMemoryBudgetTests.state,
                branch: nil, attempt: 0))
        let tree = SearchTree<Int>(
            columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
            memoryBudget: NodePoolMemoryBudgetTests.full + NodePoolMemoryBudgetTests.bare, objectiveStep: 0,
            started: Deadline.now)
        let drafts = [1.0, 2.0].map {
            NodeDraft<Int>(
                changes: [], bound: $0, depth: 2, estimate: $0, parentState: NodePoolMemoryBudgetTests.state, branch: nil,
                proofOrigin: origin)
        }
        let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)
        #expect(await tree.begin(root: root, children: drafts, iterations: 0) == nil)
        let kept = try #require(await tree.next())
        #expect(kept.parentState != nil && kept.proofOrigin === origin)
        let stripped = try #require(await tree.next())
        #expect(stripped.parentState == nil)
        let held = try #require(stripped.proofOrigin?.node)
        #expect(held.parentState == nil && held.id == 4 && held.changes == came && held.bound == -3)
    }
}

/// Found beside the repair, older than it, and left open: red until the search holds what the test says.
@Suite struct SearchRepair6FindingTests {
    /// The last leaf of a search is still in flight when its point is taken by the final check's rule. Such a
    /// point can be worth a little less than every point of the leaf, here by 1.3e-7, and the tree reads
    /// the leaf's own bound as a contradiction: "a proven bound of -24.59999987093256 is above the
    /// incumbent's objective of -24.6 by more than the gap; the bound was not used". Nothing is proven from
    /// then on, and the answer is `.feasible(stoppedBy: .searchExhausted)`. What the leaf hands over is held
    /// down to the point's value for this very reason (`TreeSearch.leftUnresolved`); its bound in flight is
    /// not. It takes a gap below what the tolerances leave open (1e-9 here), and is not of the pool: the
    /// search has `nodePropagation` alone. Of 4,200 searches of this family for each engine with both options
    /// two have the weaker word where `nodePropagation` alone has `.optimal`, and three the other way round.
    /// What should hold: a search that has settled every leaf calls the best point optimal.
    @Test func theLastLeafsOwnBoundIsNoContradictionToItsPoint() async throws {
        let found = try await ReviewTRE02Group.answer(
            ReviewTRE02Group.edgeCycle(1200).lp, engine: Simplex(.dual), ReviewTRE02Group.propagation)
        #expect(abs((found.value ?? .nan) + 24.6) < 1e-6, "the premise: \(found.status) \(found.value ?? .nan)")
        #expect(found.status == "optimal", "\(found.status) \(found.value ?? .nan), bound \(found.bound ?? .nan)")
    }
}
