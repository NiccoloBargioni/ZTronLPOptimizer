import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the two suites below share: the review of step TRE-01.6 (what the propagation of a node
/// tightened goes to its LP and to its children), 2026-12-22.
private enum Step6 {
    static let inf = Double.infinity
    static let on = SearchOptions(nodePropagation: true)

    static func problem(
        c: [Double], xl: [Double], xu: [Double], integers: [Int32],
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    /// The author's small mixed models (`NodePropagationFindingTests`).
    static func mixed(_ seed: Int) -> CompiledLP {
        InstanceGenerator.randomMILP(
            rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
    }

    /// s continuous in [0, 0.3333334], w, y, t binary: 3s + 3y ≤ 4, 3w + 2y + 2t ≤ 4;
    /// minimize −s − 3.3w − 2y − 1.9t. The optimum is y = t = 1, w = 0, s = 1/3: −4.2333….
    /// The bound of s is 1/3 written with seven decimals: with y = 1 it stands 6.7e-8 beside
    /// what the first row gives, and s on it misses the row by 2e-7.
    static func thirdWithSevenDecimals() -> CompiledLP {
        problem(
            c: [-1, -3.3, -2, -1.9], xl: [0, 0, 0, 0], xu: [0.3333334, 1, 1, 1], integers: [1, 2, 3],
            rows: [([(0, 3), (2, 3)], -inf, 4), ([(1, 3), (2, 2), (3, 2)], -inf, 4)])
    }

    /// The root of a search on `lp`, as `BranchAndBound` makes it, without presolve.
    static func search<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, options: SearchOptions = on
    ) async throws -> (search: TreeSearch<Engine>, tree: SearchTree<Engine.State>) {
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else {
            throw SolverError.internalInconsistency("the root LP of the test is not optimal")
        }
        let tree = SearchTree<Engine.State>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: lp.xl, upper: lp.xu)
        let state = NodeState(
            state: root.state, objective: objective, reducedCosts: Array(d.prefix(lp.n)), values: x,
            checkedBound: root.dualBound.map { Swift.min(objective, $0) })
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: 1e-7, nodeIterationLimit: 1_000,
            tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0,
            flip: 1, options: options)
        return (search, tree)
    }

    static func node<State>(_ changes: [BoundChange]) -> Node<State> {
        Node(
            id: 1, changes: changes, bound: -inf, depth: 1, estimate: 0, parentState: nil, branch: nil, attempt: 0)
    }

    static func threadNumber() -> UInt64 {
        var id: UInt64 = 0
        pthread_threadid_np(nil, &id)
        return id
    }

    static func failed(_ status: SolveStatus) -> Bool {
        if case .numericalFailure = status { return true }
        return false
    }
}

/// The dual or primal simplex behind a state that is not a `Basis`; the bounds of the columns
/// in `dropped` are taken out of every node LP.
private struct WrappedEngine: NodeLPStrategy {
    struct State: Sendable { let basis: Basis }
    typealias Worker = SimplexEngine
    let inner: Simplex
    var dropped: Set<Int32> = []

    private func wrapped(_ result: NodeLPResult<Basis>) -> NodeLPResult<State> {
        let outcome: NodeLPResult<State>.Outcome
        switch result.outcome {
        case .optimal(let objective, let x, let d): outcome = .optimal(objective: objective, x: x, reducedCosts: d)
        case .infeasible: outcome = .infeasible
        case .cutoff: outcome = .cutoff
        case .unbounded: outcome = .unbounded
        case .limit: outcome = .limit
        }
        return NodeLPResult(
            outcome: outcome, state: State(basis: result.state), iterations: result.iterations,
            dualBound: result.dualBound)
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        inner.makeWorker(lp: lp, context: context)
    }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<State> {
        wrapped(try await inner.solveRoot(&w, gate: &gate))
    }
    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: State, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<State> {
        wrapped(
            try await inner.solveNode(
                &w, changes: changes.filter { !dropped.contains($0.column) }, parent: parent.basis, cutoff: cutoff,
                iterationLimit: iterationLimit, gate: &gate))
    }
    func countedProbe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: State, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await inner.countedProbe(
            &w, changes: changes, parent: parent.basis, iterationLimit: iterationLimit, gate: &gate)
    }
    func rootAnalysis(_ result: NodeLPResult<State>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(
            NodeLPResult(outcome: .limit, state: result.state.basis, iterations: result.iterations), worker: worker)
    }
}

/// Findings of the review of step TRE-01.6: each test fails until its finding is repaired.
@Suite struct ReviewTRE01Step6FindingTests {
    /// Finding 1 (high; in the DEFAULT search, no option set; the cause of F1). A model of four
    /// columns and two rows ends `.numericalFailure` ("a node LP solution is integral within
    /// the integrality tolerance, but its integral point violates the problem as given and no
    /// integer column is left to branch on") with all three engines, with the incumbent
    /// −3.6333334; the optimum is −4.2333….
    ///
    /// The bound s ≤ 0.3333334 is 1/3 with seven decimals. At the node y = 1, w = 0 the row
    /// 3s + 3y ≤ 4 gives s ≤ 1/3; the engine ends on the bound, 2e-7 past the row: inside its
    /// tolerance on the scaled row (1e-7), outside `IncumbentRule`'s on the row as given
    /// (1e-7). A whole solve ends with a refinement (`SimplexEngine.run`: no cutoff and no
    /// iteration limit) and gives s = 1/3; a node solve has none. That is what the tightened
    /// continuous bounds of row TRE-01.6 meet: a second bound just outside a row.
    @Test func aBoundWrittenWithSevenDecimalsDoesNotEndTheDefaultSearchInAFailure() async throws {
        let lp = Step6.thirdWithSevenDecimals()
        let byDefault = try await BranchAndBound().solve(lp, context: SolveContext())
        #expect(byDefault.status == .optimal, "primal: \(byDefault.status)")
        #expect(abs((byDefault.objectiveValue ?? .nan) - (-3.9 - 1.0 / 3)) <= 1e-3, "\(byDefault.objectiveValue ?? .nan)")
        let dual = try await BranchAndBound(engine: Simplex(.dual)).solve(lp, context: SolveContext())
        #expect(dual.status == .optimal, "dual: \(dual.status)")
        let interior = try await BranchAndBound(engine: InteriorPoint()).solve(lp, context: SolveContext())
        #expect(interior.status == .optimal, "interior point: \(interior.status)")
    }

    /// The CPU seconds of `propagateNode` and of the merges `solveAndExpand` makes of what it
    /// hands back, at the child x₀ = 1 of Σxⱼ ≤ 1 over `n` binaries and at a node below it,
    /// which has inherited its n changes; and those of the same two propagations alone. The
    /// thread's own clock, the smallest of the samples that stayed on one thread.
    private static func seconds(_ n: Int) async throws -> (node: Double, propagation: Double) {
        let lp = Step6.problem(
            c: [Double](repeating: -1, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), integers: (0..<n).map { Int32($0) },
            rows: [((0..<n).map { ($0, 1.0) }, -Step6.inf, 1)])
        let (search, _) = try await Step6.search(lp, engine: Simplex(.dual))
        let up = [BoundChange(column: 0, lower: 1, upper: 1)]
        func bare(_ propagator: inout LinearPropagator, _ changes: [BoundChange]) {
            let mark = propagator.mark()
            for change in changes {
                propagator.setBounds(column: Int(change.column), lower: change.lower, upper: change.upper)
            }
            _ = propagator.propagate(workLimit: 10 * lp.nnz)
            propagator.undo(to: mark)
        }
        var scratch = WorkerScratch()
        _ = await search.propagateNode([], scratch: &scratch)
        var propagator = LinearPropagator(lp)
        _ = propagator.propagate(workLimit: 10 * lp.nnz)
        var node = Double.infinity
        var propagation = Double.infinity
        var samples = 0
        for _ in 0..<40 where samples < 4 {
            let thread = Step6.threadNumber()
            let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            var changes = up
            for change in await search.propagateNode(changes, scratch: &scratch)?.integer ?? [] {
                search.merge(change, into: &changes)
            }
            _ = await search.propagateNode(changes, scratch: &scratch)
            let end = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            #expect(changes.count == n)
            guard Step6.threadNumber() == thread, end > start else { continue }
            samples += 1
            node = Swift.min(node, Double(end - start) * 1e-9)
            let again = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            bare(&propagator, up)
            bare(&propagator, changes)
            propagation = Swift.min(
                propagation, Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - again) * 1e-9)
        }
        try #require(samples > 0, "no sample stayed on one thread")
        return (node, propagation)
    }

    /// Finding 2 (medium). What a node pays for handing back k tightened columns grows as k²:
    /// each is looked up in the node's changes by a linear scan (`bounds(of:in:)`) and merged
    /// by another (`merge(_:into:)`). None of it is in the work limit of 10·nnz, against
    /// `BranchAndBoundConstants.nodePropagationWorkFactor` ("protects … a node from costing
    /// more than a fixed number of passes before its LP"), and every descendant pays it again.
    /// Four times the columns is four times the nonzeros here; the CPU time grows 11.6 to 14.3 times
    /// (debug, three runs; the two propagations alone 4.2 to 5.3 times), and at 4,000 the node
    /// costs 15 times its propagation.
    @Test func handingBackTheTightenedColumnsIsLinearInThem() async throws {
        let small = try await Self.seconds(1_000)
        let large = try await Self.seconds(4_000)
        print("TRE-01.6 review: 1,000 columns \(small), 4,000 columns \(large)")
        #expect(
            large.node / small.node < 8,
            "\(large.node / small.node) times the time for 4 times the columns; the propagation alone \(large.propagation / small.propagation)")
    }

    /// Finding 3 (medium by the brief's scale: a sentence the step made false). `Node.changes`
    /// is documented as "length ≤ depth plus the fixings"; since the step it also holds every
    /// integer bound the propagation of the node's ancestors tightened, which are neither
    /// (3,999 of them at depth 1 in the model of finding 2).
    @Test func theLengthOfANodesChangesIsDescribedAsItIs() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { root.deleteLastPathComponent() }
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/SearchTree.swift"), encoding: .utf8)
        #expect(!text.contains("one entry per changed column, length ≤ depth plus the fixings."))
    }
}

/// What the review of step TRE-01.6 checked and found sound, beyond the group's own tests.
@Suite struct ReviewTRE01Step6ConfirmationTests {
    /// F1 narrowed: the node LP that a search refuses is cured by a whole solve of the same
    /// bounds. The node call ends 2e-7 past the row and the rule refuses the point; the same
    /// engine's `solve` ends on the row. The place of a repair on the simplex's side is
    /// therefore the node whose integral point was refused, before `unresolvedPoint`.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aWholeSolveCuresTheRefusedNode(method: Simplex.Method) async throws {
        let lp = Step6.thirdWithSevenDecimals()
        let bounds = [BoundChange(column: 2, lower: 1, upper: 1), BoundChange(column: 1, lower: 0, upper: 0)]
        let engine = Simplex(method)
        let whole = try await engine.solve(lp.applying(bounds).relaxed(), context: SolveContext())
        #expect(whole.status == .optimal)
        let point = try #require(whole.primal)
        #expect(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "\(point)")
        #expect(abs(point[0] - 1.0 / 3) <= 1e-9)
    }

    /// F1 narrowed: the integer half alone does not fail, and the continuous half buys no
    /// node. On the author's 40 mixed models, with the bounds of continuous columns taken out
    /// at the engine: every search is optimal, and where the search as built answers too the
    /// two take the same number of nodes (measured on 100 models and both methods: the same
    /// nodes in all, 1% fewer LP iterations without the continuous bounds).
    @Test func theContinuousHalfBuysNoNode() async throws {
        var nodes = (built: 0, without: 0)
        for seed in 21...60 {
            let lp = Step6.mixed(seed)
            let integers = Set(lp.integerColumns)
            let continuous = Set((0..<lp.n).map { Int32($0) }).subtracting(integers)
            let built = try await BranchAndBound(
                engine: WrappedEngine(inner: Simplex(.primal)), search: Step6.on, deterministic: true
            ).solve(lp, context: SolveContext())
            let without = try await BranchAndBound(
                engine: WrappedEngine(inner: Simplex(.primal), dropped: continuous), search: Step6.on,
                deterministic: true
            ).solve(lp, context: SolveContext())
            #expect(without.status == .optimal, "seed \(seed): \(without.status)")
            if Step6.failed(built.status) { continue }
            nodes.built += built.nodesProcessed
            nodes.without += without.nodesProcessed
        }
        // Re-read on 2026-12-23 with the repair of §13.17, item 75 (c); it was
        // `nodes.without == nodes.built`. Seeds 27, 35, 37 and 57 ended in a failure then and were
        // skipped above. They end `.optimal` now, and seed 57 takes 22 nodes with the continuous
        // bounds and 21 without them; the other 39 seeds take the same number as before.
        #expect(nodes.built == nodes.without + 1, "\(nodes)")
    }

    /// The bounds of a node's LP do not stay in the engine: after a node with both kinds of
    /// tightened bounds, the sibling's LP on the same worker has the objective a fresh worker
    /// gives it, and so has the problem without changes. The continuous column has no upper
    /// bound of its own, so the parent's basis can name a bound the next node does not have.
    @Test func noBoundOfANodeStaysInTheEngine() async throws {
        func check<Engine: NodeLPStrategy>(_ engine: Engine, _ name: String) async throws {
            // y binary, s ≥ 0 without an upper bound: s + 4y ≤ 5, s − t ≤ 3, t in [0, 1].
            let lp = Step6.problem(
                c: [-1, -1, 0.5], xl: [0, 0, 0], xu: [1, Step6.inf, 1], integers: [0],
                rows: [([(1, 1), (0, 4)], -Step6.inf, 5), ([(1, 1), (2, -1)], -Step6.inf, 3)])
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.solveRoot(&worker, gate: &gate)
            let tight = [BoundChange(column: 0, lower: 1, upper: 1), BoundChange(column: 1, lower: 0, upper: 0.5)]
            let first = try await engine.solveNode(
                &worker, changes: tight, parent: root.state, cutoff: nil, iterationLimit: 100, gate: &gate)
            guard case .optimal(let least, _, _) = first.outcome else { Issue.record("\(name)"); return }
            #expect(abs(least + 1.5) <= 1e-9, "\(name): \(least)")
            // From the tight node's own state, as a child or a probe of it starts.
            for (changes, objective) in [
                ([BoundChange(column: 0, lower: 1, upper: 1)], -2.0),
                ([BoundChange(column: 0, lower: 0, upper: 0)], -3.5), ([], -3.75),
            ] {
                let next = try await engine.solveNode(
                    &worker, changes: changes, parent: first.state, cutoff: nil, iterationLimit: 100, gate: &gate)
                guard case .optimal(let value, _, _) = next.outcome else { Issue.record("\(name) \(changes)"); return }
                #expect(abs(value - objective) <= 1e-9, "\(name) \(changes): \(value)")
                let probe = try await engine.countedProbe(
                    &worker, changes: changes, parent: first.state, iterationLimit: 50, gate: &gate)
                #expect((probe.bound ?? -.infinity) <= objective + 1e-9, "\(name) \(changes): \(probe)")
            }
        }
        try await check(Simplex(.primal), "primal")
        try await check(Simplex(.dual), "dual")
        try await check(InteriorPoint(), "interior point")
    }

    /// An engine whose state is not a `Basis` (the author's "not checked"): the search with the
    /// option on is the one over the engine it wraps, to the node.
    @Test func anEngineWhoseStateIsNotABasisSearchesTheSameTree() async throws {
        for seed in 1...6 {
            let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: UInt64(seed), upper: 3)
            let plain = try await BranchAndBound(engine: Simplex(.dual), search: Step6.on, deterministic: true)
                .solve(lp, context: SolveContext())
            let wrapped = try await BranchAndBound(
                engine: WrappedEngine(inner: Simplex(.dual)), search: Step6.on, deterministic: true
            ).solve(lp, context: SolveContext())
            #expect(wrapped.status == .optimal)
            #expect(wrapped.objectiveValue == plain.objectiveValue)
            #expect(wrapped.nodesProcessed == plain.nodesProcessed)
            #expect(wrapped.nodesClosedByPropagation == plain.nodesClosedByPropagation)
        }
    }

    /// N6 on numbers: on small integer models with random node boxes, what a node hands back
    /// is whole, inside the node's own bounds, and holds at every feasible point of the node
    /// (by enumeration); a node that is closed has none.
    @Test func whatANodeHandsBackKeepsItsPoints() async throws {
        var random = SeededGenerator(seed: 6)
        var (handed, closed) = (0, 0)
        for seed in 1...12 {
            let lp = InstanceGenerator.randomMILP(rows: 4, columns: 7, seed: UInt64(seed), upper: 3)
            let points = try #require(IntegerEnumeration.feasiblePoints(of: lp))
            let (search, _) = try await Step6.search(lp, engine: Simplex(.dual))
            var scratch = WorkerScratch()
            for _ in 0..<20 {
                var changes: [BoundChange] = []
                for column in 0..<Int32(3) {
                    let (a, b) = (random.integer(in: 0...3), random.integer(in: 0...3))
                    changes.append(BoundChange(column: column, lower: Double(min(a, b)), upper: Double(max(a, b))))
                }
                let inside = points.filter { point in
                    changes.allSatisfy { point[Int($0.column)] >= $0.lower && point[Int($0.column)] <= $0.upper }
                }
                guard let found = await search.propagateNode(changes, scratch: &scratch) else {
                    closed += 1
                    #expect(inside.isEmpty, "seed \(seed) \(changes)")
                    continue
                }
                #expect(found.continuous.isEmpty)
                for change in found.integer {
                    handed += 1
                    let own = search.bounds(of: Int(change.column), in: changes)
                    #expect(change.lower >= own.lower && change.upper <= own.upper && change.lower <= change.upper)
                    #expect(change.lower == change.lower.rounded() && change.upper == change.upper.rounded())
                    #expect(
                        inside.allSatisfy {
                            $0[Int(change.column)] >= change.lower && $0[Int(change.column)] <= change.upper
                        }, "seed \(seed) \(changes): \(change)")
                }
            }
        }
        #expect(handed > 50, "\(handed)")
        #expect(closed > 0, "\(closed)")
    }

    /// Lower bounds are handed back like upper ones (every tightened bound in the group's tests
    /// is an upper one): x ≥ 1 with y ≥ 0.4x and s ≥ 0.5x gives y ≥ 1, integer, and s ≥ 0.5.
    @Test func aTightenedLowerBoundIsHandedBack() async throws {
        let lp = Step6.problem(
            c: [1, 1, 1], xl: [0, 0, 0], xu: [1, 3, 1], integers: [0, 1],
            rows: [([(1, 1), (0, -0.4)], 0, Step6.inf), ([(2, 1), (0, -0.5)], 0, Step6.inf)])
        let (search, _) = try await Step6.search(lp, engine: Simplex(.dual))
        var scratch = WorkerScratch()
        let found = await search.propagateNode([BoundChange(column: 0, lower: 1, upper: 1)], scratch: &scratch)
        #expect(found?.integer == [BoundChange(column: 1, lower: 1, upper: 3)])
        #expect(found?.continuous.count == 1)
        if let s = found?.continuous.first {
            #expect(s.column == 2 && s.upper == 1)
            #expect(s.lower <= 0.5 && s.lower >= 0.5 - 1e-6, "\(s.lower)")
        }
    }

    /// N6 (c): a node may merge a bound that holds only below a cutoff, and its children keep
    /// it. What it closes is covered by the tree and not by the node: `tightenGlobal(_:below:)`
    /// takes the cutoff into the proven bound when it writes (read; the next test is the
    /// check on whole searches).
    @Test func aGlobalFixingThatReachedANodesChangesIsCoveredByTheTree() async throws {
        // x, y binary, z in {0, 1, 2}: x + z ≤ 2.5. Below the cutoff −1 the tree has z ≤ 1.
        let lp = Step6.problem(
            c: [-1, -1, -1], xl: [0, 0, 0], xu: [1, 1, 3], integers: [0, 1, 2],
            rows: [([(0, 1), (2, 1)], -Step6.inf, 2.5), ([(0, 1), (1, 1)], -Step6.inf, 1.5)])
        let (search, tree) = try await Step6.search(lp, engine: Simplex(.dual))
        await tree.tightenGlobal([BoundChange(column: 2, lower: 0, upper: 1)], below: -1)
        var scratch = WorkerScratch()
        // The node touches z: the global bound joins the node's own.
        let touched = await search.propagateNode([BoundChange(column: 2, lower: 1, upper: 3)], scratch: &scratch)
        #expect(touched?.integer == [BoundChange(column: 2, lower: 1, upper: 1)])
        #expect(await tree.globalCutoff == -1)
        #expect(scratch.boundsCutoff == -1)
        // The node does not touch z: the global bound stays the tree's.
        let other = await search.propagateNode([BoundChange(column: 1, lower: 1, upper: 1)], scratch: &scratch)
        #expect(other?.integer == [BoundChange(column: 0, lower: 0, upper: 0)])
    }

    /// The same in whole searches: at gaps so wide that the cutoff lies far below the
    /// incumbent the proven bound never passes the optimum, and the search ends optimal.
    @Test(arguments: [0.2, 0.05, 0.01]) func theProvenBoundDoesNotPassTheOptimumAtWideGaps(relative: Double) async throws {
        for seed in 21...30 {
            let lp = InstanceGenerator.randomMILP(rows: 4, columns: 9, seed: UInt64(seed), upper: 2, integralData: false)
            let points = try #require(IntegerEnumeration.feasiblePoints(of: lp))
            let optimum = try #require(points.map { lp.internalObjective(at: $0) }.min())
            let sign: Double = lp.sense == .maximize ? -1 : 1
            for method in [Simplex.Method.primal, .dual] {
                let run = try await BranchAndBound(
                    engine: Simplex(method), search: Step6.on, gap: Gap(relative: relative, absolute: 1e-6),
                    deterministic: true
                ).solve(lp, context: SolveContext())
                #expect(run.status == .optimal, "seed \(seed)")
                #expect(sign * (run.bound ?? .nan) <= optimum + 1e-9 * abs(optimum), "seed \(seed)")
                #expect(sign * (run.objectiveValue ?? .nan) <= optimum * (1 - relative) + relative * 1e-3 + 1e-6, "seed \(seed)")
            }
        }
    }

    /// A node whose LP ended by its iteration limit is put back with the bounds it came with:
    /// what its propagation tightened, the continuous bounds above all, is not in the retry,
    /// which propagates again.
    @Test func aRetriedNodeCarriesItsOwnChangesOnly() async throws {
        // x binary, s continuous: s + x ≤ 1.5; the branch x ≥ 1 gives s ≤ 0.5.
        let lp = Step6.problem(
            c: [0, -1, -1], xl: [0, 0, 0], xu: [1, 1, 1], integers: [0, 2],
            rows: [([(0, 1), (1, 1)], -Step6.inf, 1.5), ([(0, 0.4), (2, 1)], -Step6.inf, 1)])
        let (search, _) = try await Step6.search(lp, engine: LimitEngine())
        var worker = search.engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let up = [BoundChange(column: 0, lower: 1, upper: 1)]
        let found = await search.propagateNode(up, scratch: &scratch)
        #expect(found?.continuous.count == 1 && found?.integer.count == 1)
        let expansion = try await search.process(Step6.node(up), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(expansion.children.map(\.changes) == [up])
        #expect(expansion.children.first?.attempt == 1)
    }
}

/// The dual simplex at the root; every node LP ends by its iteration limit.
private struct LimitEngine: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine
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
        NodeLPResult(outcome: .limit, state: parent, iterations: iterationLimit)
    }
    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}
