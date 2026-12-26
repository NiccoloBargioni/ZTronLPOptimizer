import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What both suites of the review of row TRE-01.5 use (propagation at a node before its LP).
private enum Step5 {
    static let inf = Double.infinity
    static let on = SearchOptions(nodePropagation: true)

    struct RootNotOptimal: Error {}

    typealias Row = (entries: [(Int, Double)], lower: Double, upper: Double)

    static func problem(c: [Double], xl: [Double], xu: [Double], integers: [Int32], rows: [Row]) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    /// `lp` with more columns and rows after its own; the entries of `rows` count columns from
    /// the first added one.
    static func adding(
        to lp: CompiledLP, c: [Double], xl: [Double], xu: [Double], integers: [Int], rows: [Row]
    ) -> CompiledLP {
        var triplets: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<lp.n {
            for p in lp.a.range(ofColumn: j) { triplets.append((Int(lp.a.rowIndex[p]), j, lp.a.values[p])) }
        }
        for (i, row) in rows.enumerated() {
            for (j, v) in row.entries { triplets.append((lp.m + i, lp.n + j, v)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: lp.m + rows.count, cols: lp.n + c.count, triplets), c: lp.c + c,
            xl: lp.xl + xl, xu: lp.xu + xu, rl: lp.rl + rows.map(\.lower), ru: lp.ru + rows.map(\.upper),
            integerColumns: lp.integerColumns + integers.map { Int32(lp.n + $0) })
    }

    /// Two integer columns in [0, top] with y ≤ 0.999x and x ≤ y: the propagation takes one
    /// unit off a bound a pass and ends at x = y = 0, some `top` passes later. The work limit
    /// of 10 passes ends it before, at the base level, call after call.
    static func withASlowPair(_ lp: CompiledLP, top: Double) -> CompiledLP {
        adding(
            to: lp, c: [0, 0], xl: [0, 0], xu: [top, top], integers: [0, 1],
            rows: [([(0, 0.999), (1, -1)], 0, inf), ([(0, -1), (1, 1)], 0, inf)])
    }

    /// Three integer columns with 2x + 2y − z = −9, x ≤ 4, y ≥ −2, z binary. With z free the
    /// bounds stand still. In a node with z = 0 there is no integer point, and the propagation
    /// moves x and y one unit a pass without end: the work limit ends it at the node's level.
    static func withACreepingBranch(_ lp: CompiledLP) -> CompiledLP {
        adding(
            to: lp, c: [0, 0, 0], xl: [-inf, -2, 0], xu: [4, inf, 1], integers: [0, 1, 2],
            rows: [([(0, 2), (1, 2), (2, -1)], -9, -9)])
    }

    /// The same with the first integer column of `lp` in the place of z: 2x + 2y − x₀ = −9 has
    /// an integer point for an odd x₀ only, so a node that fixes x₀ at 0 or 2 creeps, and the
    /// search branches on x₀ by itself.
    static func withACreepingColumn(_ lp: CompiledLP) -> CompiledLP {
        adding(
            to: lp, c: [0, 0], xl: [-inf, -2], xu: [4, inf], integers: [0, 1],
            rows: [([(0, 2), (1, 2), (Int(lp.integerColumns[0]) - lp.n, -1)], -9, -9)])
    }

    struct Rig<Engine: NodeLPStrategy> {
        let lp: CompiledLP
        let tree: SearchTree<Engine.State>
        let search: TreeSearch<Engine>
        let objective: Double
        let x: [Double]
        let reducedCosts: [Double]
    }

    static func rig<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, options: SearchOptions = on, heuristics: Heuristics = .none
    ) async throws -> Rig<Engine> {
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else { throw RootNotOptimal() }
        let state = NodeState(
            state: root.state, objective: objective, reducedCosts: Array(d.prefix(lp.n)),
            values: Array(x.prefix(lp.n)), checkedBound: root.dualBound.map { Swift.min(objective, $0) })
        let tree = SearchTree<Engine.State>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: lp.xl, upper: lp.xu)
        let tolerances = engine.searchTolerances
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: heuristics,
            gap: Gap(), objectiveStep: 0, integrality: tolerances.integrality,
            feasibility: tolerances.primalFeasibility, nodeIterationLimit: 1_000, tree: tree, sink: EventSink(nil),
            deadline: .none, rootState: state, budget: ConcurrencyBudget(threads: 1), context: SolveContext(),
            evaluator: nil, seed: 0, flip: 1, options: options)
        return Rig(lp: lp, tree: tree, search: search, objective: objective, x: x, reducedCosts: d)
    }

    static func node(_ changes: [BoundChange], id: Int = 1) -> Node<Basis> {
        Node(
            id: id, changes: changes, bound: -inf, depth: 1, estimate: 0, parentState: nil, branch: nil, attempt: 0)
    }

    /// Everything a propagator holds that its next answer depends on, as bit patterns: the
    /// bounds, both activities of every row rounded outward (the error allowances are in
    /// them), the height of the trail and the queue in its order.
    struct Held: Equatable {
        var lower: [UInt64], upper: [UInt64], minimum: [UInt64], maximum: [UInt64]
        var height: Int
        var queue: [Int]

        init(_ p: LinearPropagator) {
            lower = p.lower.map(\.bitPattern)
            upper = p.upper.map(\.bitPattern)
            minimum = (0..<p.lp.m).map { p.activity.minActivityBelow($0).bitPattern }
            maximum = (0..<p.lp.m).map { p.activity.maxActivityAbove($0).bitPattern }
            height = p.trail.count
            queue = p.queue.rows
        }
    }

    /// The base level of a worker without any node: a propagator of its own that takes the
    /// tree's global bounds when they are newer, and the rows, within the same work limit.
    struct Twin {
        var propagator: LinearPropagator
        var version = -1

        init(_ lp: CompiledLP, tolerances: Tolerances) {
            propagator = LinearPropagator(lp, tolerances: tolerances)
        }

        mutating func refresh<State: Sendable>(from tree: SearchTree<State>) async {
            if let global = await tree.globalBounds(ifNewerThan: version) {
                for j in 0..<propagator.lp.n {
                    propagator.setBounds(column: j, lower: global.lower[j], upper: global.upper[j])
                }
                version = global.version
            }
            _ = propagator.propagate(workLimit: 10 * propagator.lp.nnz)
        }
    }

    /// A contradiction by activity in the branch x ≥ 1: y ≥ x and x + y ≤ 1.5, both binary.
    static func contradiction() -> CompiledLP {
        problem(
            c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1],
            rows: [([(0, -1), (1, 1)], 0, inf), ([(0, 1), (1, 1)], -inf, 1.5)])
    }

    static let up = [BoundChange(column: 0, lower: 1, upper: 1)]

    /// A model whose rows hold with equality at a planted point: 5 rows over 10 columns in
    /// [0, 4], coefficients of three decimals and both signs, a side that is the row's sum at
    /// the point as doubles add it. Seven or all of the columns are integer.
    static func planted(seed: UInt64, allInteger: Bool) -> (lp: CompiledLP, point: [Double]) {
        var rng = SeededGenerator(seed: seed)
        let n = 10
        let integers = allInteger ? n : 7
        let point = (0..<n).map { $0 < integers ? Double(rng.integer(in: 0...4)) : rng.uniform(in: 0...4) }
        var rows: [Row] = []
        for i in 0..<5 {
            var entries: [(Int, Double)] = []
            for j in 0..<n where rng.chance(0.6) {
                let size = Double(rng.integer(in: 1...9_999)) / 1_000
                entries.append((j, rng.chance(0.3) ? -size : size))
            }
            if entries.isEmpty { entries.append((i, 1)) }
            let sum = entries.reduce(0.0) { $0 + $1.1 * point[$1.0] }
            // One equality in each model at least; the other rows touch the point from one side.
            rows.append((entries, sum, i == 0 || rng.chance(0.3) ? sum : inf))
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: 1...30)) }
        return (
            problem(
                c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 4, count: n),
                integers: (0..<integers).map { Int32($0) }, rows: rows),
            point
        )
    }

    /// A gate at its longest stride: it has just looked at the clock and the flag, and the
    /// next 63 ticks look at nothing.
    static func gateAtItsLongestStride(flag: StopFlag) async throws -> WorkGate {
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        var quiet = 0
        var ticks = 0
        while quiet < 63 && ticks < 10_000 {
            let before = gate.checks
            try await gate.tick()
            quiet = gate.checks == before ? quiet + 1 : 0
            ticks += 1
        }
        // The 64th tick is the one that looks; it starts the next stride.
        try await gate.tick()
        return gate
    }

    /// The dual simplex with a node LP that always fails.
    struct FailingEngine: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine
        struct Failure: Error {}

        let inner = Simplex(.dual)

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }
        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
            inner.makeWorker(lp: lp, context: context)
        }
        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w, gate: &gate)
        }
        func solveNode(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            throw Failure()
        }
        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }
    }
}

/// Findings of the review of row TRE-01.5, each red until it is repaired.
@Suite struct ReviewTRE01Step5FindingTests {
    /// Finding 1, low. A node that propagation closes ticks the worker's gate once (`process`)
    /// and `propagateNode` asks it nothing, so at the gate's longest stride (64 ticks) a worker
    /// goes on closing nodes after the search was stopped: 63 of them, each with up to two
    /// propagations of 10 passes over the matrix. A node with an LP ticks at every simplex
    /// iteration instead. Asked for here: at most the node that was running when the stop came.
    /// `gate.pendingStop`, read before the propagation, is enough.
    @Test func aRaisedStopEndsTheRunOfNodesClosedByPropagation() async throws {
        let engine = Simplex(.dual)
        let rig = try await Step5.rig(Step5.contradiction(), engine: engine)
        var worker = engine.makeWorker(lp: rig.lp, context: SolveContext())
        var scratch = WorkerScratch()
        // The gate shortens its stride when this task is held up, so on a loaded machine one
        // try may show nothing: the worst of up to 500.
        var worst = 0
        for _ in 0..<500 {
            if worst > 1 { break }
            let flag = StopFlag()
            var gate = try await Step5.gateAtItsLongestStride(flag: flag)
            flag.set()
            var closed = 0
            do {
                while closed < 1_000 {
                    let expansion = try await rig.search.process(
                        Step5.node(Step5.up), worker: &worker, gate: &gate, scratch: &scratch)
                    if expansion.closedByPropagation { closed += 1 }
                }
            } catch is StopSignal {}
            worst = Swift.max(worst, closed)
        }
        #expect(worst <= 1, "\(worst) nodes were propagated and closed after the stop")
    }

    /// Finding 2, medium by the brief's scale (a false sentence in a doc comment). The comment
    /// of `propagateNode` rests "its bounds are valid as far as it got", after a work limit, on
    /// the theorem `N8_work_limit_stop` of `verification/lean/NodePropagation.lean`. The file
    /// has no such theorem; the one that says it is `N8a_stopped_anywhere`.
    @Test func theTheoremNamedForTheWorkLimitExists() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/TreeSearch.swift"), encoding: .utf8)
        let proofs = try String(
            contentsOf: root.appendingPathComponent("verification/lean/NodePropagation.lean"), encoding: .utf8)
        var named: Set<String> = []
        for piece in source.split(separator: "`") where piece.hasPrefix("N8") {
            if piece.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) { named.insert(String(piece)) }
        }
        #expect(named.isEmpty == false)
        for name in named.sorted() {
            let exists = proofs.contains("theorem \(name) ")
            #expect(exists, "\(name) is no theorem of NodePropagation.lean")
        }
    }
}

/// What the review of row TRE-01.5 checked and found sound, where the group's tests do not
/// pin it.
@Suite struct ReviewTRE01Step5ConfirmationTests {
    /// No bound of one node reaches another. 100 seeded searches of up to 40 nodes (2,416
    /// propagated nodes, 267 of them closed by it): after every node the worker's propagator is
    /// bit for bit (bounds, both activities of every row with their allowances, trail, queue)
    /// a propagator that took the tree's global bounds at the same moments and never saw a
    /// node. Where the queue is empty and the global bounds have not moved since, its bounds
    /// are also those of a new propagator that is given the global bounds alone.
    ///
    /// A quarter of the models have a pair of columns that keeps the base level at its work
    /// limit for some nodes (102 in all), and a quarter a column whose branches end the node's
    /// own propagation at its limit (84).
    @Test func noBoundOfANodeStaysInTheWorkersPropagator() async throws {
        var checked = 0, closed = 0, limitedAtTheBase = 0, limitedAtTheNode = 0, likeNew = 0, versions = 0
        for seed in 1...100 {
            let mixed = seed % 3 == 0
            var lp = InstanceGenerator.randomMILP(
                rows: 5, columns: 12, seed: UInt64(seed), integerFraction: mixed ? 0.6 : 1, upper: mixed ? 3 : 2,
                integralData: !mixed)
            if seed % 4 == 1 { lp = Step5.withASlowPair(lp, top: 200) }
            if seed % 4 == 2 { lp = Step5.withACreepingColumn(lp) }
            let engine = Simplex(.dual)
            let rig = try await Step5.rig(lp, engine: engine, heuristics: .default)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var rootScratch = WorkerScratch()
            var scratch = WorkerScratch()
            var twin = Step5.Twin(lp, tolerances: engine.searchTolerances)
            let root = Step5.node([], id: 0)
            let expanded = try await rig.search.expand(
                node: root, changes: [], objective: rig.objective, bound: rig.objective, x: rig.x,
                reducedCosts: rig.reducedCosts, state: rig.search.rootState.state, worker: &worker, gate: &gate,
                scratch: &rootScratch)
            var next = await rig.tree.begin(
                root: root, children: expanded.children, iterations: 0, pruned: expanded.pruned)
            for _ in 0..<40 {
                var taken = next
                if taken == nil { taken = await rig.tree.next() }
                guard let node = taken else { break }
                // `process` drops a node at the cutoff before it propagates.
                let propagates = node.bound < rig.search.currentCutoff()
                if propagates { await twin.refresh(from: rig.tree) }
                var expansion = Expansion<Basis>(children: [], iterations: 0)
                // A node that ends in a failure (finding F1 of the group) counts like any other.
                do {
                    expansion = try await rig.search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
                } catch is SearchFailure {}
                if propagates {
                    let held = try #require(scratch.propagator)
                    checked += 1
                    if expansion.closedByPropagation { closed += 1 }
                    if !held.queue.isEmpty { limitedAtTheBase += 1 }
                    if held.queue.isEmpty {
                        var again = held
                        for change in node.changes {
                            again.setBounds(column: Int(change.column), lower: change.lower, upper: change.upper)
                        }
                        if again.propagate(workLimit: 10 * lp.nnz) == .limit { limitedAtTheNode += 1 }
                    }
                    #expect(Step5.Held(held) == Step5.Held(twin.propagator), "seed \(seed), node \(node.id)")
                    #expect(scratch.boundsVersion == twin.version)
                    if held.queue.isEmpty, let global = await rig.tree.globalBounds(ifNewerThan: -1),
                        global.version == scratch.boundsVersion
                    {
                        var new = LinearPropagator(lp, tolerances: engine.searchTolerances)
                        for j in 0..<lp.n { new.setBounds(column: j, lower: global.lower[j], upper: global.upper[j]) }
                        _ = new.propagate(workLimit: .max)
                        #expect(new.lower == held.lower && new.upper == held.upper, "seed \(seed), node \(node.id)")
                        likeNew += 1
                    }
                }
                next = await rig.tree.finish(
                    node, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned,
                    closedByPropagation: expansion.closedByPropagation)
            }
            versions += scratch.boundsVersion
        }
        // The runs held what they are meant to hold.
        #expect(checked > 1_500 && closed > 50 && limitedAtTheBase > 30 && limitedAtTheNode > 10)
        #expect(likeNew > 1_000 && versions > 50)
        print(
            "TRE-01.5 review, undo: \(checked) nodes, \(closed) closed, \(limitedAtTheBase) with the base at its limit, "
                + "\(limitedAtTheNode) with the node at its limit, \(likeNew) compared with a new propagator, "
                + "\(versions) versions")
    }

    /// A node whose LP throws, and one a stop signal ends, leave the propagator at the base
    /// level too: the undo is done before the LP starts.
    @Test func aNodeThatThrowsLeavesTheBaseLevel() async throws {
        let lp = Step5.problem(
            c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, -1), (1, 1)], 0, Step5.inf)])
        let engine = Step5.FailingEngine()
        let rig = try await Step5.rig(lp, engine: engine)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        await #expect(throws: Step5.FailingEngine.Failure.self) {
            _ = try await rig.search.process(Step5.node(Step5.up), worker: &worker, gate: &gate, scratch: &scratch)
        }
        #expect(scratch.propagator?.lower == [0, 0])
        #expect(scratch.propagator?.upper == [1, 1])
        #expect(scratch.propagator?.trail.isEmpty == true && scratch.propagator?.queue.isEmpty == true)

        let flag = StopFlag()
        flag.set()
        var stopped = WorkGate(deadline: .none)
        stopped.stopFlag = flag
        await #expect(throws: StopSignal.self) {
            _ = try await rig.search.process(Step5.node(Step5.up), worker: &worker, gate: &stopped, scratch: &scratch)
        }
        #expect(scratch.propagator?.lower == [0, 0] && scratch.propagator?.trail.isEmpty == true)
    }

    /// No node that holds a feasible point is closed, and nothing that is handed back shuts
    /// the point out. 200 models with a planted point that lies on its rows, with eight
    /// boxes around the point each, under global bounds that hold only below a cutoff just
    /// above the point's objective; one worker takes them all, with a box beside the point
    /// after each.
    @Test func aNodeWithAFeasiblePointIsNeverClosed() async throws {
        var open = 0, beside = 0, tightened = 0, fixed = 0, unsolved = 0
        for seed in 1...200 {
            let (lp, point) = Step5.planted(seed: UInt64(seed), allInteger: seed % 2 == 0)
            #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "seed \(seed)")
            guard let rig = try? await Step5.rig(lp, engine: Simplex(.dual)) else {
                unsolved += 1
                continue
            }
            let value = lp.internalObjective(at: point)
            let cut = value + 1e-6 * Swift.max(1, Swift.abs(value))
            fixed += await rig.tree.tightenGlobal(rig.search.rootFixings(below: cut), below: cut)
            var rng = SeededGenerator(seed: UInt64(1_000 + seed))
            var scratch = WorkerScratch()
            for _ in 0..<8 {
                var around: [BoundChange] = []
                for column in lp.integerColumns where rng.chance(0.5) {
                    let v = point[Int(column)]
                    around.append(
                        BoundChange(
                            column: column, lower: Swift.max(0, v - Double(rng.integer(in: 0...1))),
                            upper: Swift.min(4, v + Double(rng.integer(in: 0...1)))))
                }
                let found = await rig.search.propagateNode(around, scratch: &scratch)
                #expect(found != nil, "seed \(seed): \(around) holds \(point)")
                open += 1
                for change in (found?.integer ?? []) + (found?.continuous ?? []) {
                    let v = point[Int(change.column)]
                    #expect(change.lower <= v + 1e-9 && v - 1e-9 <= change.upper, "seed \(seed): \(change), \(v)")
                    tightened += 1
                }
                // A box that shuts the point out, for the next one to find no trace of.
                let j = rng.integer(in: 0...6)
                let other = point[j] >= 2 ? (0.0, point[j] - 1) : (point[j] + 1, 4.0)
                if await rig.search.propagationCloses(
                    around.filter { $0.column != Int32(j) }
                        + [BoundChange(column: Int32(j), lower: other.0, upper: other.1)], scratch: &scratch)
                {
                    beside += 1
                }
            }
        }
        #expect(unsolved == 0 && open == 1_600 && beside > 100 && tightened > 500)
        print("TRE-01.5 review, planted: \(open) open, \(beside) beside closed, \(tightened) bounds, \(fixed) fixings")
    }

    /// The whole search on 10 all-integer models with a planted point: with the option on it is
    /// `.optimal`, with the objective of the search without it, no worse than the planted point,
    /// and one worker or four that share the tree without `deterministic` agree.
    @Test func theSearchKeepsThePlantedPoint() async throws {
        var closed = 0
        for seed in stride(from: 2, through: 20, by: 2) {
            let (lp, point) = Step5.planted(seed: UInt64(seed), allInteger: true)
            let value = lp.objective(at: point)
            let off = try await BranchAndBound(deterministic: true).solve(lp, context: SolveContext())
            let one = try await BranchAndBound(search: Step5.on, deterministic: true).solve(lp, context: SolveContext())
            var context = SolveContext()
            context.threads = 4
            let four = try await BranchAndBound(search: Step5.on).solve(lp, context: context)
            #expect(off.nodesClosedByPropagation == 0)
            closed += one.nodesClosedByPropagation
            let best = try #require(off.objectiveValue)
            for (name, answer) in [("one", one), ("four", four)] {
                #expect(answer.status == .optimal, "seed \(seed), \(name): \(answer.status)")
                let found = answer.objectiveValue ?? .infinity
                #expect(found <= value + 1e-6, "seed \(seed), \(name): \(found), planted \(value)")
                #expect(abs(found - best) <= 1e-6, "seed \(seed), \(name): \(found), without \(best)")
                #expect((answer.bound ?? .infinity) <= best + 1e-6, "seed \(seed), \(name)")
                #expect(answer.nodesClosedByPropagation <= answer.nodesProcessed)
            }
        }
        #expect(closed > 10)
        print("TRE-01.5 review, searches: \(closed) nodes closed by propagation")
    }

    /// A propagation that its work limit ends closes nothing, at the base level or at the
    /// node's, and the limit is there: a node costs at most the two propagations of 10 passes,
    /// the row that passes each limit, and the undo. (A limit read as "closed" cuts the
    /// optimum off; no other test of the group reaches a limit.)
    @Test func aPropagationAtItsWorkLimitClosesNothingAndStops() async throws {
        let small = Step5.problem(
            c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, 1), (1, 1)], -Step5.inf, 1)])
        // At the base level: the pair ends at 0 = 0 some hundreds of passes later.
        let slow = Step5.withASlowPair(small, top: 2_000)
        let rig = try await Step5.rig(slow, engine: Simplex(.dual))
        var scratch = WorkerScratch()
        var limited = 0, before = 0
        for _ in 0..<400 {
            #expect(await rig.search.propagationCloses(Step5.up, scratch: &scratch) == false)
            let held = try #require(scratch.propagator)
            #expect(held.work - before <= 30 * slow.nnz, "\(held.work - before)")
            before = held.work
            if held.queue.isEmpty { break }
            limited += 1
        }
        #expect(limited > 5)
        // The base level got to its end, a call at a time, through the undo of every node.
        #expect(scratch.propagator?.queue.isEmpty == true)
        #expect(scratch.propagator?.upper == [1, 1, 0, 0])

        // At the node's level: z = 0 creeps without end; the base level stands still.
        let creeping = Step5.withACreepingBranch(small)
        let other = try await Step5.rig(creeping, engine: Simplex(.dual))
        var fresh = WorkerScratch()
        #expect(await other.search.propagationCloses([], scratch: &fresh) == false)
        let base = Step5.Held(try #require(fresh.propagator))
        let start = fresh.propagator?.work ?? 0
        let branch = [BoundChange(column: 4, lower: 0, upper: 0)]
        #expect(await other.search.propagationCloses(branch, scratch: &fresh) == false)
        let held = try #require(fresh.propagator)
        #expect(held.work - start > 10 * creeping.nnz && held.work - start <= 30 * creeping.nnz)
        #expect(Step5.Held(held) == base)
    }

    /// The propagator of a worker has the tolerances of the engine, those the incumbent test
    /// uses: x + y ≤ 0.999995 over binaries is met by (1, 0) at a feasibility tolerance of
    /// 1e-5, and the branch x ≥ 1 stays open there; at the default 1e-7 it is closed.
    /// (The side was 0.9999995 and the wide engine ten times as wide until 2026-12-24. Since then the rule takes (1, 0)
    /// there at the default tolerance too: such a side is read within 1e-6, as HiGHS 1.16.1 has 1 for z ≤ 0.999999.)
    @Test func thePropagatorHasTheTolerancesOfTheEngine() async throws {
        let lp = Step5.problem(
            c: [-1, -1], xl: [0, 0], xu: [1, 1], integers: [0, 1],
            rows: [([(0, 1), (1, 1)], -Step5.inf, 0.999995)])
        #expect(IncumbentRule.admits([1, 0], on: lp, feasibility: 1e-5))
        #expect(IncumbentRule.admits([1, 0], on: lp, feasibility: 1e-7) == false)
        let wide = try await Step5.rig(lp, engine: Simplex(.dual, tolerances: Tolerances().scaled(by: 100)))
        var scratch = WorkerScratch()
        #expect(await wide.search.propagationCloses(Step5.up, scratch: &scratch) == false)
        let usual = try await Step5.rig(lp, engine: Simplex(.dual))
        var other = WorkerScratch()
        #expect(await usual.search.propagationCloses(Step5.up, scratch: &other))
    }

    /// With the option off no propagator is built, and nothing of the tree's global bounds is
    /// read: the scratch of a worker is as it was made.
    @Test func withoutTheOptionNoPropagatorIsBuilt() async throws {
        let engine = Simplex(.dual)
        let rig = try await Step5.rig(Step5.contradiction(), engine: engine, options: .none)
        var worker = engine.makeWorker(lp: rig.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.process(
            Step5.node(Step5.up), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(expansion.closedByPropagation == false)
        #expect(scratch.propagator == nil)
        #expect(scratch.boundsVersion == -1 && scratch.boundsCutoff == Step5.inf)
    }
}
