import Testing
@testable import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The bound of a node leaves nothing out (specification v0.2 §4.4, "The bound of a node"; the
// repair of 2026-12-17, after the one of `CutLoop.bound`). Proofs: `verification/lean/NodeReach.lean`,
// `LoopBound.lean`.

private let inf = Double.infinity

/// The node LPs these tests solve: those of the wide-scale re-solves of `CutTests`, started as the
/// tree starts a node, from the basis of the LP before its last rows.
private enum WideNode {
    typealias Case = (lp: CompiledLP, parent: Basis)

    static func make(_ seed: UInt64) async throws -> Case? {
        guard let (solved, cuts) = try await CutTests().loopWideCase(seed: seed) else { return nil }
        return (
            CutLoop.augmented(solved.lp, with: cuts, firstName: 1), solved.basis.extended(byRows: cuts.count)
        )
    }

    static func solve(_ node: Case, cutoff: Double? = nil) async throws -> (result: NodeLPResult<Basis>, y: [Double], x: [Double]) {
        var worker = Simplex(.dual).makeWorker(lp: node.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let result = try await Simplex(.dual).solveNode(
            &worker, changes: [], parent: node.parent, cutoff: cutoff, iterationLimit: 10_000, gate: &gate)
        let last = worker.lastOutcome
        let outcome = try #require(last)
        return (result, outcome.y, outcome.x)
    }

    /// Seeds whose bound was above a point while small terms were dropped (the first five), and
    /// seeds that had no bound at all.
    static let above: [UInt64] = [994, 1275, 1620, 2080, 5630]
    static let missing: [UInt64] = [55, 67, 174]
}

@Suite struct NodeBoundReachTests {
    // MARK: The bound that leaves nothing out

    private func problem(
        c: [Double], xl: [Double], xu: [Double], rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [],
        integers: [Int32] = []
    ) -> CompiledLP {
        let lp = CutTests().boundProblem(c: c, xl: xl, xu: xu, rows: rows)
        return CompiledLP(
            a: lp.a, c: lp.c, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru, integerColumns: integers)
    }

    /// A missing bound is the one the rows imply, where they imply one, and the reach only where
    /// they do not; each side for itself. (`CutTests` has the rest of the rule, with no implied
    /// bound.)
    @Test func anImpliedBoundIsReadBeforeTheReach() {
        let k = 0x1p-40
        func bound(_ cost: Double, _ lower: Double, _ upper: Double, implied: (Double, Double)) -> Double? {
            problem(c: [cost], xl: [lower], xu: [upper]).dualBound(
                y: [], near: [5],
                missing: MissingColumnBounds(
                    reach: 1000, implied: ImpliedColumnBounds(lower: [implied.0], upper: [implied.1])))
        }
        #expect(bound(-k, 0, inf, implied: (0, 8)) == -8 * k)
        // Farther than the reach, and still the one: it is certain and the reach is not.
        #expect(bound(-k, 0, inf, implied: (0, 1e6)) == -1e6 * k)
        #expect(bound(k, -inf, 0, implied: (-9, 0)) == -9 * k)
        // A bound that is there stays, whatever the rows say.
        #expect(bound(-k, 0, 6, implied: (1, 3)) == -6 * k)
        #expect(bound(-k, -inf, 6, implied: (1, 3)) == -6 * k)
        #expect(bound(k, 2, inf, implied: (3, 9)) == 2 * k)
        // One side implied, the other not: the reach serves the other alone.
        #expect(bound(-k, -inf, inf, implied: (-2, inf)) == -5000 * k)
        #expect(bound(k, -inf, inf, implied: (-2, inf)) == -2 * k)
        #expect(bound(-k, -inf, inf, implied: (-inf, 7)) == -7 * k)
        #expect(bound(k, -inf, inf, implied: (-inf, 7)) == -5000 * k)
    }

    /// What the rows imply: nothing is computed where every column has its bounds, a bound is
    /// that of the relaxation (2x ≤ 5 gives 2.5 for an integer x as well), and rows that
    /// contradict each other give none.
    @Test func theRowsImplyBoundsOfTheRelaxation() throws {
        let row: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [([(0, 2), (1, 1)], -inf, 5)]
        #expect(problem(c: [1, 1], xl: [0, 0], xu: [9, 9], rows: row).impliedColumnBounds == nil)
        for integers in [[], [0]] as [[Int32]] {
            let lp = problem(c: [1, 1], xl: [0, 0], xu: [inf, 4], rows: row, integers: integers)
            let implied = try #require(lp.impliedColumnBounds)
            #expect(implied.upper[0] >= 2.5 && implied.upper[0] <= 2.5 + 1e-6, "\(implied.upper[0])")
        }
        let free = problem(c: [1, 1], xl: [-inf, 0], xu: [inf, inf], rows: row)
        let implied = try #require(free.impliedColumnBounds)
        #expect(implied.lower[0] == -inf && implied.upper[0] <= 2.5 + 1e-6 && implied.upper[1] == inf)
        let contradiction = problem(
            c: [1, 1], xl: [0, 0], xu: [inf, 1], rows: [([(0, 1)], 7, inf), ([(0, 1)], -inf, 3)])
        #expect(contradiction.impliedColumnBounds == nil)
    }

    /// The bounds are no part of what a problem is, and the copies of a problem share them.
    @Test func whatTheRowsImplyChangesNoEquality() {
        let row: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [([(0, 1), (1, 1)], -inf, 5)]
        let (one, other) = (
            problem(c: [1, 1], xl: [0, 0], xu: [inf, inf], rows: row),
            problem(c: [1, 1], xl: [0, 0], xu: [inf, inf], rows: row)
        )
        _ = one.impliedColumnBounds
        #expect(one == other)
        let copy = one
        #expect(copy.impliedColumnBoundsCache === one.impliedColumnBoundsCache)
        #expect(one.applying([BoundChange(column: 0, lower: 0, upper: 1)]).impliedColumnBoundsCache !== one.impliedColumnBoundsCache)
    }

    // MARK: At a node

    /// The case of `CutReviewFindingTests.theBoundHoldsWhereTheOptimumIsOutsideTheBoxAndARowSaysSo`
    /// as a node: min −1e-10·x + z, a row x ≤ 1e9, z in [½, 1]. The simplex ends at x = 0, optimal
    /// within its tolerance, with 0.5; the minimum is 0.4. The row bounds x, and so the bound
    /// holds (`N4`) although the minimum is a million times farther out than the reach.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aNodesBoundReadsWhatTheRowsImply(_ method: Simplex.Method) async throws {
        let lp = problem(c: [-1e-10, 1], xl: [0, 0], xu: [inf, 1], rows: [([(0, 1)], -inf, 1e9)])
        var worker = Simplex(method).makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await Simplex(method).solveRoot(&worker, gate: &gate)
        let half = [BoundChange(column: 1, lower: 0.5, upper: 1)]
        let node = try await Simplex(method).solveNode(
            &worker, changes: half, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
        guard case .optimal(let objective, _, _) = node.outcome else {
            Issue.record("\(node.outcome)")
            return
        }
        let bound = node.nodeBound(objective: objective, parent: -inf)
        #expect(bound <= 0.4 + 1e-12 && bound >= 0.4 - 1e-6, "\(bound)")
        let probe = try await Simplex(method).countedProbe(
            &worker, changes: half, parent: root.state, iterationLimit: 1_000, gate: &gate)
        #expect(try #require(probe.bound) <= 0.4 + 1e-12, "\(String(describing: probe.bound))")
    }

    /// Nodes of wide scale have a bound, and it is not above the value of a point. Of 4,834 such
    /// nodes 56 had none while small terms were dropped, and 8 had one above a point.
    @Test func theBoundOfAWideScaleNodeIsNotAboveAPoint() async throws {
        #if DEBUG
            let seeds = WideNode.above + WideNode.missing
        #else
            let seeds = WideNode.above + Array(0..<300)
        #endif
        var compared = 0
        for seed in seeds {
            guard let node = try await WideNode.make(seed) else { continue }
            let (result, y, x) = try await WideNode.solve(node)
            // The bound is of the LP as given, not of the engine's scaled copy of it.
            let missing = MissingColumnBounds(
                reach: BranchAndBoundConstants.boundBox, implied: node.lp.impliedColumnBounds)
            #expect(result.dualBound == node.lp.dualBound(y: y, near: x, missing: missing), "seed \(seed)")
            guard case .optimal(let objective, _, _) = result.outcome,
                let value = try await CutTests().loopCeiling(node.lp, y: y)
            else { continue }
            let bound = result.nodeBound(objective: objective, parent: -inf)
            #expect(bound > -inf, "seed \(seed): no bound")
            #expect(bound <= value + 1e-9 * max(1, abs(value)), "seed \(seed): \(bound), a point with \(value)")
            compared += 1
        }
        #expect(compared >= 8, "\(compared) compared")
    }

    /// The bound of a branching probe is a child's bound (`TreeSearch.expand`), and follows the same
    /// rule. It was the objective of the child's LP, which is above a point wherever the engine
    /// stops within its tolerance and short of the minimum.
    @Test func theBoundOfAWideScaleProbeIsNotAboveAPoint() async throws {
        #if DEBUG
            let seeds = WideNode.above
        #else
            let seeds = WideNode.above + Array(0..<300)
        #endif
        var compared = 0
        for seed in seeds {
            guard let node = try await WideNode.make(seed) else { continue }
            var worker = Simplex(.dual).makeWorker(lp: node.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let probe = try await Simplex(.dual).countedProbe(
                &worker, changes: [], parent: node.parent, iterationLimit: 10_000, gate: &gate)
            let last = worker.lastOutcome
            let outcome = try #require(last)
            guard outcome.status == .optimal, let value = try await CutTests().loopCeiling(node.lp, y: outcome.y)
            else { continue }
            let bound = try #require(probe.bound, "seed \(seed)")
            #expect(bound <= value + 1e-9 * max(1, abs(value)), "seed \(seed): \(bound), a point with \(value)")
            compared += 1
        }
        #expect(compared >= 5, "\(compared) compared")
    }

    /// A node the engine stops at the cutoff has a bound too, though its point is no optimum: what
    /// it stands on speaks of points, not of an optimum (`N6`). Here the cutoff is a little below
    /// the minimum, and the bound is not above a point.
    @Test func aNodeStoppedAtTheCutoffHasABoundThatIsNotAboveAPoint() async throws {
        var stopped = 0
        for seed: UInt64 in 0..<60 {
            guard let node = try await WideNode.make(seed) else { continue }
            let (whole, y, _) = try await WideNode.solve(node)
            guard case .optimal(let objective, _, _) = whole.outcome,
                let value = try await CutTests().loopCeiling(node.lp, y: y)
            else { continue }
            let (result, _, _) = try await WideNode.solve(node, cutoff: objective - 0.1 * max(1, abs(objective)))
            guard case .cutoff = result.outcome else { continue }
            let bound = try #require(result.dualBound, "seed \(seed)")
            #expect(bound <= value + 1e-9 * max(1, abs(value)), "seed \(seed): \(bound), a point with \(value)")
            stopped += 1
        }
        #expect(stopped >= 5, "\(stopped) stopped at the cutoff")
    }

    /// The rule costs a healthy search nothing: on 30 instances with continuous columns, half of
    /// them with their upper bounds in rows instead, every search is optimal at the default gap,
    /// and its answer does not depend on where the bounds are written.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aHealthySearchProvesItsAnswer(_ method: Simplex.Method) async throws {
        for seed: UInt64 in 0..<15 {
            let bounded = InstanceGenerator.randomMILP(
                rows: 5, columns: 12, seed: 8_800 + seed, integerFraction: 0.5, upper: 3, integralData: false)
            var entries: [(row: Int, col: Int, value: Double)] = []
            for j in 0..<bounded.n {
                for p in bounded.a.range(ofColumn: j) {
                    entries.append((Int(bounded.a.rowIndex[p]), j, bounded.a.values[p]))
                }
                entries.append((bounded.m + j, j, 1))
            }
            let unbounded = CompiledLP(
                a: SparseCSC.fromTriplets(rows: bounded.m + bounded.n, cols: bounded.n, entries), c: bounded.c,
                sense: bounded.sense, xl: bounded.xl, xu: bounded.xu.map { _ in inf },
                rl: bounded.rl + bounded.xu.map { _ in -inf }, ru: bounded.ru + bounded.xu,
                integerColumns: bounded.integerColumns)
            var values: [Double] = []
            for lp in [bounded, unbounded] {
                let analysis = try await BranchAndBound(engine: Simplex(method), deterministic: true).solve(lp)
                #expect(analysis.status == .optimal, "seed \(seed): \(analysis.status)")
                values.append(try #require(analysis.objectiveValue))
            }
            #expect(abs(values[0] - values[1]) <= 2e-4 * abs(values[0]), "seed \(seed): \(values)")
        }
    }

    /// The engines of a search have the rule, the interior point's node engine as well, and a whole
    /// LP solve does not: its bound is that of §4.4 as it was.
    @Test func theEnginesOfASearchHaveTheRuleAndNoOtherEngine() throws {
        let lp = problem(c: [1, 1], xl: [0, 0], xu: [inf, inf], rows: [([(0, 1), (1, 1)], 1, 5)])
        let node = Simplex(.primal).makeWorker(lp: lp, context: SolveContext()).missingBounds
        #expect(node?.reach == BranchAndBoundConstants.boundBox)
        #expect(node?.implied?.upper.allSatisfy { $0 <= 5 + 1e-6 } == true)
        let interior = InteriorPoint().makeWorker(lp: lp, context: SolveContext()).engine.missingBounds
        #expect(interior?.reach == BranchAndBoundConstants.boundBox && interior?.implied != nil)
        #expect(Simplex(.primal).makeEngine(for: lp, context: SolveContext()).missingBounds == nil)
    }

    // MARK: A probe's bound and its objective

    /// The branching rule measures a child's gain from the child's objective, and the child carries
    /// the bound. The node's LP is 1.5 at (1.5, 0.25); both probes solve their child at 1.5, no
    /// gain, with a bound a little below. Both are observations of a gain of 0. Read from the bound
    /// they would be none (finding 9 of the closing review of group STB-03), and a child would carry
    /// 1.5 where 1.5 − 2^-30 is what is proven.
    @Test func aProbesGainIsItsObjectivesAndTheChildCarriesItsBound() async throws {
        let checked = 1.5 - 0x1p-30
        let engine = SolvedProbeEngine(
            answer: ScriptedSearch.optimal(1.5, x: [1.5, 0.25], checked: 1.0),
            probe: ProbeResult(bound: checked, iterations: 1, objective: 1.5))
        let gap = Gap(relative: 0, absolute: 0.6)
        let tree = SearchTree<Int>(
            columns: 2, selection: .bestBound, deterministic: false, gap: gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        let lp = ScriptedSearch.lp
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .pseudocost(reliability: 4),
            heuristics: .none, gap: gap, objectiveStep: 0, integrality: 1e-6, feasibility: 1e-7,
            nodeIterationLimit: 100, tree: tree, sink: EventSink(nil), deadline: .none,
            rootState: NodeState(state: 0, objective: 1.5, reducedCosts: [0, 0], values: [1.5, 0]),
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
        let node = Node<Int>(
            id: 1, changes: [], bound: 0.5, depth: 1, estimate: 0.5, parentState: nil, branch: nil, attempt: 0)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
        #expect(expansion.children.map(\.bound) == [checked, checked])
        let entry = await tree.pseudocosts(for: [0]).entries[0]
        #expect(entry.downCount == 1 && entry.upCount == 1, "\(entry.downCount), \(entry.upCount)")
        #expect(entry.downSum == 0 && entry.upSum == 0, "\(entry.downSum), \(entry.upSum)")
    }
}

/// A node engine with one answer for every node and one for every probe.
private struct SolvedProbeEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}

    let answer: NodeLPResult<Int>
    let probe: ProbeResult

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        SolveRecord(status: .noSolution(stoppedBy: .cancelled))
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }

    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> { answer }

    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { answer }

    func countedProbe(
        _ w: inout Worker, changes: [BoundChange], parent: Int, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult { probe }

    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal)
    }
}

/// What the repair leaves, as failing tests (§13.17, item 45).
@Suite struct NodeBoundReachFindingTests {
    /// A node of wide scale whose minimum is farther out than 1,000 times the point the engine
    /// ends at, on a column that no row bounds: 3 of 4,834, above a point by 5e-5, 8e-6 and 1.6e-9
    /// of it. The same three LPs as `CutReviewFindingTests.theBoundHoldsWhereTheOptimumIsOutsideTheBox`.
    @Test(arguments: [3070, 3379, 4431] as [UInt64])
    func theBoundOfANodeHoldsWhereTheOptimumIsOutsideTheReach(seed: UInt64) async throws {
        let node = try #require(try await WideNode.make(seed))
        let (result, y, _) = try await WideNode.solve(node)
        guard case .optimal(let objective, _, _) = result.outcome else {
            Issue.record("\(result.outcome)")
            return
        }
        let value = try #require(try await CutTests().loopCeiling(node.lp, y: y))
        let bound = result.nodeBound(objective: objective, parent: -inf)
        #expect(bound <= value + 1e-9 * max(1, abs(value)), "\(bound), a point with \(value)")
    }

    /// A bound that shuts a point out is handed down to the children
    /// (`NodeReach.N7_child_needs_node_box`). min −1e-10·x + z with x ≤ w and w ≤ 1e9 + x/2: the two
    /// rows together give x ≤ 2e9, and neither gives a bound by itself. The root ends at x = 0 and
    /// its bound stands 0.2 above the minimum. In the child x ≤ 1e9 the branch bounds x, the
    /// child's own bound is right, and the larger one it came with is kept.
    @Test func aChildDoesNotInheritABoundThatShutItsPointsOut() async throws {
        let rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [
            ([(0, 1), (1, -1)], -inf, 0), ([(0, -0.5), (1, 1)], -inf, 1e9),
        ]
        let lp = CutTests().boundProblem(c: [-1e-10, 0, 1], xl: [0, 0, 0], xu: [inf, inf, 1], rows: rows)
        var worker = Simplex(.dual).makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await Simplex(.dual).solveRoot(&worker, gate: &gate)
        guard case .optimal(let rootObjective, _, _) = root.outcome else {
            Issue.record("\(root.outcome)")
            return
        }
        let child = try await Simplex(.dual).solveNode(
            &worker, changes: [BoundChange(column: 0, lower: 0, upper: 1e9)], parent: root.state, cutoff: nil,
            iterationLimit: 1_000, gate: &gate)
        guard case .optimal(let objective, _, _) = child.outcome else {
            Issue.record("\(child.outcome)")
            return
        }
        // x = w = 1e9, z = 0 is a point of the child.
        #expect(child.nodeBound(objective: objective, parent: -inf) <= -0.1 + 1e-9)
        let bound = child.nodeBound(
            objective: objective, parent: root.nodeBound(objective: rootObjective, parent: -inf))
        #expect(bound <= -0.1 + 1e-9, "\(bound)")
    }

    /// Reduced-cost fixing measures its room from the node's unchecked objective (§13.17, items
    /// 21 (f) and 45 (c)). min −1e-10·x + z with 0 ≤ x ≤ 1e9, z binary and a row that never binds.
    /// The engine ends at x = 0 with the objective 0; the minimum is −0.1. Under a cutoff of 0.95
    /// the fixing sets z to 0, and x = 1e9, z = 1 is a point with 0.9. From the checked bound the
    /// same call leaves z alone.
    @Test func reducedCostFixingKeepsAPointBelowTheCutoff() async throws {
        let problem = CutTests().boundProblem(
            c: [-1e-10, 1], xl: [0, 0], xu: [1e9, 1], rows: [([(0, 1), (1, 1)], -inf, 2e9)])
        let lp = CompiledLP(
            a: problem.a, c: problem.c, xl: problem.xl, xu: problem.xu, rl: problem.rl, ru: problem.ru,
            integerColumns: [1])
        let cutoff = 0.95, better = [1e9, 1.0]
        try #require(IncumbentRule.admits(better, on: lp, feasibility: 0))
        try #require(lp.internalObjective(at: better) < cutoff - 0.04)

        var worker = Simplex(.dual).makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await Simplex(.dual).solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else {
            Issue.record("\(root.outcome)")
            return
        }
        func changes(from value: Double) -> [BoundChange] {
            let state = NodeState(
                state: root.state, objective: value, reducedCosts: Array(d.prefix(lp.n)), values: Array(x.prefix(lp.n)))
            let tree = SearchTree<Basis>(
                columns: lp.n, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
                memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
            let search = TreeSearch(
                engine: Simplex(.dual), lp: lp, isInteger: lp.integerMask(), branching: .mostFractional,
                heuristics: .none, gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: 1e-7,
                nodeIterationLimit: 100, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
                budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
            var changes: [BoundChange] = []
            search.applyReducedCostFixing(state, into: &changes, cutoff: cutoff, skipping: nil)
            return changes
        }
        // The cause: the checked bound is right and shuts nothing out.
        let bound = root.nodeBound(objective: objective, parent: -inf)
        try #require(bound <= -0.1 + 1e-9, "\(bound)")
        try #require(changes(from: bound).isEmpty)
        // As the search calls it.
        let cut = changes(from: objective).filter {
            better[Int($0.column)] < $0.lower || better[Int($0.column)] > $0.upper
        }
        #expect(cut.isEmpty, "the point with 0.9 is cut off by \(cut), from the objective \(objective)")
    }
}
