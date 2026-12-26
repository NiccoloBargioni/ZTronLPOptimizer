import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The repairs of 2026-12-23 in the tree search (specification §13.17, items 75 (a) to (d) and
// 79 (h)). `SearchRepairTests` is green: for each rule that was made stricter one test that
// healthy input is treated as before and one that the defect is gone.
// `SearchRepairFindingTests` holds what is open: each test fails until it is repaired.

/// Counts the whole solves a search asks of a simplex engine (`SolverStrategy.solve`); the node
/// LPs go through as they are.
private struct WholeSolveCounter: NodeLPStrategy {
    actor Tally {
        private(set) var solves = 0
        func note() { solves += 1 }
    }
    typealias State = Basis
    typealias Worker = SimplexEngine
    let inner: Simplex
    let tally = Tally()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        await tally.note()
        return try await inner.solve(problem, context: context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }
    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }
    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }
    func countedProbe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await inner.countedProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }
    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// A node engine whose node answer and whole solve the test gives.
private struct ScriptedWholeEngine: NodeLPStrategy {
    actor Log {
        private(set) var solves = 0
        private(set) var limits: [Double?] = []
        func note(_ limit: Double?) {
            solves += 1
            limits.append(limit)
        }
    }
    typealias State = Int
    struct Worker {}
    let node: NodeLPResult<Int>
    let whole: @Sendable (CompiledLP, SolveContext) async throws -> SolveRecord
    let log = Log()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        await log.note(context.timeLimit)
        return try await whole(problem, context)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }
    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> { node }
    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { node }
    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal)
    }
}

/// A node engine for whole searches: the root's answer, a node's as a function of its bound
/// changes and the whole solve's as a function of its problem.
private struct ScriptedLeavesEngine: NodeLPStrategy {
    typealias State = Int
    struct Worker {}
    let root: NodeLPResult<Int>
    let node: @Sendable ([BoundChange]) -> NodeLPResult<Int>
    let whole: @Sendable (CompiledLP) -> SolveRecord
    let log = ScriptedWholeEngine.Log()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SolveRecord {
        await log.note(context.timeLimit)
        return whole(problem)
    }
    func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker { Worker() }
    func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Int> { root }
    func solveNode(
        _ w: inout Worker, changes: [BoundChange], parent: Int, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Int> { node(changes) }
    func rootAnalysis(_ result: NodeLPResult<Int>, worker: borrowing Worker) -> SolveRecord {
        SolveRecord(status: .optimal)
    }
}

/// Searches with a planted leaf that stays unresolved: min x0 + k·x1 with x0 + x1 ≥ `demand`, x0
/// binary, x1 in [0, 5]. At x0 = 0 the optimum is k·demand, at x0 = 1 it is 1. The engine
/// answers the LP of the leaf x0 = 0 with a point that misses the row by 3e-7, in the node and
/// in the whole solve, so the incumbent rule refuses it twice; its bounds are honest. The leaf
/// is the first child for a demand up to 0.5 and the second above it.
private struct UnresolvedLeaf {
    var k = 1.5
    var demand = 0.5
    /// An upper side of the row; below 1 it leaves x0 = 1 without a point.
    var most = Double.infinity
    var sense = ObjectiveSense.minimize
    /// The checked bound of the leaf's node LP; the LP's value when there is none here.
    var nodeBound: Double?? = .none
    /// The answer of the leaf's whole solve; the refused point when there is none here.
    var answer: SolveStatus? = nil

    /// The refused leaf's value: k·demand less 3e-7·k.
    var value: Double { k * (demand - 3e-7) }

    var lp: CompiledLP {
        let s: Double = sense == .maximize ? -1 : 1
        return denseMIP(c: [s, s * k], rows: [[1, 1]], rl: [demand], ru: [most], xu: [1, 5], integer: [0], sense: sense)
    }

    var engine: ScriptedLeavesEngine {
        let (value, k, most, demand, answer, checked) = (value, k, most, demand, answer, nodeBound ?? .some(value))
        let s: Double = sense == .maximize ? -1 : 1
        func optimal(_ objective: Double, _ x: [Double], _ d: [Double], checked: Double?) -> NodeLPResult<Int> {
            NodeLPResult(outcome: .optimal(objective: objective, x: x, reducedCosts: d), state: 0, iterations: 1, dualBound: checked)
        }
        let refused = optimal(value, [0, demand - 3e-7], [1 - k, 0, k], checked: checked)
        let other = most < 1
            ? NodeLPResult<Int>(outcome: .infeasible, state: 0, iterations: 1) : optimal(1, [1, 0], [1, k, 0], checked: 1)
        return ScriptedLeavesEngine(
            root: optimal(demand, [demand, 0], [0, k - 1, 1], checked: demand),
            node: { changes in changes.contains { $0.column == 0 && $0.upper == 0 } ? refused : other },
            whole: { problem in
                #expect(problem.xu[0] == 0 && problem.integerColumns.isEmpty, "only the leaf is solved whole")
                if let answer { return SolveRecord(status: answer) }
                return SolveRecord(
                    status: .optimal, objectiveValue: s * value, primal: [0, demand - 3e-7],
                    reducedCosts: [1 - k, 0, k].map { s * $0 })
            })
    }

    func solve(threads: Int? = nil) async throws -> (answer: BranchAndBoundAnalysis<SolveRecord>, wholeSolves: Int) {
        let engine = engine
        var context = SolveContext()
        context.threads = threads
        let answer = try await BranchAndBound(
            engine: engine, branching: .mostFractional, heuristics: .none, deterministic: threads == nil, presolveRules: []
        ).solve(lp, context: context)
        return (answer, await engine.log.solves)
    }

    /// The warnings of an answer that name unresolved leaves.
    static func warnings(_ all: [String]) -> [String] { all.filter { $0.contains("unresolved") } }
}

/// What the tests build their searches from.
private enum SearchRepair {
    static let inf = Double.infinity

    static func problem(
        c: [Double], xl: [Double], xu: [Double], integers: [Int32],
        rows: [(entries: [(Int, Double)], lower: Double, upper: Double)]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    /// The model of `NodeFixingFindingTests` with other numbers, and its optimum by hand: the
    /// demand is met by the integer column x or by the binary p, the cheaper of q and r is 1,
    /// t is 1 and w is 6.5. A row with a lower side only, 4x + 3w + q + s ≥ 1 or the like, has
    /// w basic at a multiplier of the wrong sign, inside the dual tolerance.
    static func wrongSign(_ seed: UInt64) -> (lp: CompiledLP, optimum: Double) {
        var rng = SeededGenerator(seed: seed &+ 9_000)
        let demand = (rng.uniform(in: 2...12) * 10).rounded() * 1e4
        let big = demand * 2
        let c: [Double] = [
            rng.uniform(in: 1.2...3) * 1e-7, rng.uniform(in: 0.1...0.3), -rng.uniform(in: 1...3) * 1e-7,
            -rng.uniform(in: 0.3...0.7), rng.uniform(in: 0.05...0.2), rng.uniform(in: 0.1...0.3), 1e5,
        ]
        let rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [
            ([(0, 1), (1, big), (6, 1)], demand, inf), ([(4, 2), (5, 2), (6, 1)], 1, inf),
            ([(2, 1), (3, 1)], -inf, 7.5),
            ([(0, Double(rng.integer(in: 2...6))), (2, Double(rng.integer(in: 2...5))), (4, 1), (6, 1)], 1, inf),
        ]
        let lp = problem(
            c: c, xl: [Double](repeating: 0, count: 7), xu: [big, 1, 7, 1, 1, 1, 1], integers: [0, 1, 4, 5], rows: rows)
        return (lp, Swift.min(c[0] * demand, c[1]) + Swift.min(c[4], c[5]) + c[3] + 6.5 * c[2])
    }

    /// The root LP of `lp` as two states of a parent: the engine's numbers as it reports them,
    /// which is what the rule read before the repair, and the pair the search makes of them;
    /// with a search to apply the rule in.
    static func parents<Engine: NodeLPStrategy>(
        of lp: CompiledLP, _ engine: Engine
    ) async throws -> (reported: NodeState<Engine.State>, checked: NodeState<Engine.State>, search: TreeSearch<Engine>)? {
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else { return nil }
        let reported = NodeState(
            state: root.state, objective: objective, reducedCosts: Array(d.prefix(lp.n)), values: x,
            checkedBound: objective)
        let pair = try #require(
            lp.checkedReducedCosts(d, objective: objective, near: x, missing: lp.missingBoundsInSearch))
        let checked = NodeState(
            state: root.state, objective: objective, reducedCosts: pair.reducedCosts, values: x,
            checkedBound: pair.bound)
        let tree = SearchTree<Engine.State>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: Gap(), nodeLimit: nil,
            memoryBudget: .max, objectiveStep: 0, started: Deadline.now)
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: Gap(), objectiveStep: 0, integrality: 1e-6, feasibility: 1e-7, nodeIterationLimit: 1_000,
            tree: tree, sink: EventSink(nil), deadline: .none, rootState: checked,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
        return (reported, checked, search)
    }

    static func fixings<Engine: NodeLPStrategy>(
        _ search: TreeSearch<Engine>, _ parent: NodeState<Engine.State>, below cutoff: Double
    ) -> [BoundChange] {
        var changes: [BoundChange] = []
        search.applyReducedCostFixing(parent, into: &changes, cutoff: cutoff, skipping: nil)
        return changes
    }

    /// The four-column model of the review (item 75 (c)); the optimum is −3.9 − 1/3.
    static let sevenDecimals = problem(
        c: [-1, -3.3, -2, -1.9], xl: [0, 0, 0, 0], xu: [0.3333334, 1, 1, 1], integers: [1, 2, 3],
        rows: [([(0, 3), (2, 3)], -inf, 4), ([(1, 3), (2, 2), (3, 2)], -inf, 4)])

    static func small(_ seed: UInt64) -> [CompiledLP] {
        [
            InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 2),
            InstanceGenerator.randomMILP(
                rows: 6, columns: 18, seed: seed, integerFraction: 0.6, upper: 3, integralData: false),
        ]
    }

    /// Processes the node x0 = `fixed` of `ScriptedSearch.lp` (min x0 + x1, x0 + x1 ≥ 0.5, x0 an
    /// integer in [0, 5], x1 in [0, 5]; the incumbent is 2.5) with the scripted engine.
    static func leaf(
        _ engine: ScriptedWholeEngine, fixed: Double, deadline: Deadline = .none
    ) async throws -> (expansion: Expansion<Int>, incumbent: Double) {
        let search = await ScriptedTree.search(engine)
        let node = Node<Int>(
            id: 1, changes: [BoundChange(column: 0, lower: fixed, upper: fixed)], bound: 0.1, depth: 1, estimate: 0.1,
            parentState: nil, branch: nil, attempt: 0)
        var worker = engine.makeWorker(lp: search.lp, context: search.context)
        var gate = WorkGate(deadline: deadline)
        var scratch = WorkerScratch()
        let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
        return (expansion, await search.tree.incumbent.objective)
    }
}

@Suite struct SearchRepairTests {
    private typealias R = SearchRepair

    // MARK: Items 75 (a) and (b): reduced-cost fixing from one vector of multipliers

    /// Healthy input: on 120 small models and with every engine of the package, under four
    /// cutoffs each, the checked pair fixes what the reported numbers fixed, bound for bound.
    @Test func healthyModelsKeepEveryFixingOfTheReportedNumbers() async throws {
        var fixed = 0
        var lost: [String] = []
        func compare<Engine: NodeLPStrategy>(_ lp: CompiledLP, _ engine: Engine, _ label: String) async throws {
            guard let (reported, checked, search) = try await R.parents(of: lp, engine) else { return }
            let largest = lp.integerColumns.map { Swift.abs(reported.reducedCosts[Int($0)]) }.max() ?? 0
            for share in [0.1, 0.5, 1, 2.5] {
                let cutoff = reported.objective + share * largest
                let before = R.fixings(search, reported, below: cutoff)
                let after = R.fixings(search, checked, below: cutoff)
                fixed += before.count
                if after != before { lost.append("\(label), cutoff + \(share): \(before.count) before, \(after.count) after") }
            }
        }
        for seed in UInt64(1)...60 {
            for (kind, lp) in R.small(seed).enumerated() {
                try await compare(lp, Simplex(.primal), "seed \(seed) (\(kind)), primal")
                try await compare(lp, Simplex(.dual), "seed \(seed) (\(kind)), dual")
                try await compare(lp, InteriorPoint(), "seed \(seed) (\(kind)), interior point")
            }
        }
        #expect(fixed > 3_000, "\(fixed) fixings before")
        #expect(lost.isEmpty, "\(lost.count) of 1,440 comparisons differ: \(lost.prefix(5))")
    }

    /// The defect, in the pair itself: on the model of `NodeFixingFindingTests` the unscaled
    /// primal simplex ends with a multiplier of the wrong sign on a row with a lower side only.
    /// The reduced cost of x it reports is 2.97e-7; with that multiplier at 0, as the checked
    /// bound has it, 7.75e-8. The pair has the second number, and leaves the optimum
    /// x = 1e6 in under the cutoff of the incumbent −0.2140; the reported numbers cut it off.
    @Test func thePairHasTheReducedCostsOfTheMultipliersBehindItsBound() async throws {
        let lp = NodeFixingModel.lp()
        let (reported, checked, search) = try #require(
            try await R.parents(of: lp, Simplex(.primal, scaling: .none)))
        try #require(reported.reducedCosts[0] > 2.9e-7, "premise: \(reported.reducedCosts[0])")
        #expect(checked.reducedCosts[0] > 7.7e-8 && checked.reducedCosts[0] < 7.8e-8, "\(checked.reducedCosts[0])")
        #expect((checked.checkedBound ?? .infinity) <= NodeFixingModel.optimum + 1e-9)
        let cutoff = search.cutoff(for: -0.2140010725)
        func keepsTheOptimum(_ state: NodeState<Basis>) -> Bool {
            !R.fixings(search, state, below: cutoff).contains { $0.column == 0 && $0.upper < 1e6 }
        }
        #expect(!keepsTheOptimum(reported), "premise: the reported numbers cut the optimum off")
        #expect(keepsTheOptimum(checked))
    }

    /// The defect, in whole searches: 60 models of the wrong-signed kind with their optima by
    /// hand, without and with `nodePropagation`, by the engine that ends with such a multiplier.
    /// Before the repair 70 of the first 200 were answered `.optimal` at a value that is not
    /// the optimum, with the option and without it.
    @Test func noModelWithAMultiplierOfTheWrongSignLosesItsOptimum() async throws {
        for options in [SearchOptions.none, SearchOptions(nodePropagation: true)] {
            var wrong: [String] = []
            var failed: [UInt64] = []
            for seed in UInt64(1)...60 {
                let (lp, optimum) = R.wrongSign(seed)
                let answer = try await BranchAndBound(
                    engine: Simplex(.primal, scaling: .none), search: options, deterministic: true
                ).solve(lp, context: SolveContext())
                if case .numericalFailure = answer.status {
                    failed.append(seed)
                    continue
                }
                let value = answer.objectiveValue ?? .infinity
                // The default gap, 1e-4 relative to max(1, |value|), and what an unscaled LP leaves.
                if answer.status != .optimal || !(value <= optimum + 2e-4) || !(value >= optimum - 1e-6) {
                    wrong.append("seed \(seed): \(answer.status) \(value), optimum \(optimum)")
                }
            }
            #expect(wrong.isEmpty, "\(options): \(wrong.count) of 60: \(wrong.prefix(4))")
            // Seed 56 has a node LP that this engine does not finish, and the answer says so
            // (`SearchRepairFindingTests.theUnscaledPrimalSimplexFinishesTheNodesOfTheseModels`).
            #expect(failed.count <= 1, "\(options): \(failed)")
        }
    }

    /// The state the search hands to the children, on the model of
    /// `NodeBoundReachFindingTests.reducedCostFixingKeepsAPointBelowTheCutoff` with a column to
    /// branch on: min −1e-10·x + z + 1e-3·u with x in [0, `far`], z and u binary, 2u ≥ 1. The
    /// engine ends at x = 0; the bound is −1e-10·far + 5e-4. With `far` = 1e9 the point x = 1e9,
    /// z = u = 1 has 0.901 and must stay under the cutoff 0.95; with `far` = 1e3 nothing under
    /// that cutoff has z = 1, and z is fixed as before.
    @Test func theChildrensStateMeasuresFromTheCheckedBound() async throws {
        for (far, fixes) in [(1e9, false), (1e3, true)] {
            let lp = R.problem(
                c: [-1e-10, 1, 1e-3], xl: [0, 0, 0], xu: [far, 1, 1], integers: [1, 2],
                rows: [([(0, 1), (1, 1)], -R.inf, 2e9), ([(2, 2)], 1, R.inf)])
            let engine = Simplex(.dual)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let root = try await engine.solveRoot(&worker, gate: &gate)
            guard case .optimal(let objective, let x, let d) = root.outcome,
                let search = try await R.parents(of: lp, engine)?.search
            else {
                Issue.record("\(root.outcome)")
                continue
            }
            let node = Node<Basis>(
                id: 0, changes: [], bound: root.nodeBound(objective: objective, parent: -.infinity), depth: 0,
                estimate: objective, parentState: nil, branch: nil, attempt: 0)
            let expansion = try await search.expand(
                node: node, changes: [], objective: objective, bound: node.bound, x: x, reducedCosts: d,
                state: root.state, worker: &worker, gate: &gate, scratch: &scratch)
            let state = try #require(expansion.children.first?.parentState)
            #expect(try #require(state.checkedBound) <= 5e-4 - 1e-10 * far + 1e-12)
            let changes = R.fixings(search, state, below: 0.95)
            #expect(changes.contains(BoundChange(column: 1, lower: 0, upper: 0)) == fixes, "far \(far): \(changes)")
        }
    }

    /// An engine that does not report the reduced costs of the logicals gives no pair: its
    /// numbers cannot be told to be of one vector of multipliers, and nothing is fixed.
    @Test func withoutTheMultipliersThereIsNoPair() {
        let lp = ScriptedSearch.lp
        #expect(lp.checkedReducedCosts([1, 0], objective: 0.5, near: [0, 0.5], missing: lp.missingBoundsInSearch) == nil)
        let pair = lp.checkedReducedCosts([0, 0, 1], objective: 0.5, near: [0, 0.5], missing: lp.missingBoundsInSearch)
        #expect(pair?.reducedCosts == [0, 0], "\(String(describing: pair))")
        #expect((pair?.bound ?? .infinity) <= 0.5)
    }

    // MARK: The rule at the nodes, from a bound that is not whole

    /// The defect, in the rule itself: at a bound that is not whole the new bound is the floor of
    /// the sum, or the ceiling of the difference (`FractionalFixing.lean`, `F1_rule_lower_below`,
    /// `F1_rule_upper_below`), and not the bound and the floor of the room, which lost the
    /// points named here. Healthy side: a whole bound gives what it gave.
    @Test func theRuleAtTheNodesTakesTheFloorOfTheSum() async throws {
        let engine = Simplex(.dual)
        // min c·x over an integer x in [lower, upper], below a cutoff: the fixing, or none.
        let cases: [(c: Double, lower: Double, upper: Double, cutoff: Double, fixing: [BoundChange]?)] = [
            // x = 1 is worth 1: 0.5 + ⌊0.7⌋ lost it.
            (1, 0.5, 3, 1.2, [BoundChange(column: 0, lower: 0.5, upper: 1)]),
            // At the edge: x = 1 is worth the cutoff itself.
            (1, 0.5, 3, 1, [BoundChange(column: 0, lower: 0.5, upper: 1)]),
            // Nothing below 0.9 is whole.
            (1, 0.5, 3, 0.9, nil),
            // x = 6 is worth −6: 8.5 − ⌊2.6⌋ lost it.
            (-1, 0, 8.5, -5.9, [BoundChange(column: 0, lower: 6, upper: 8.5)]),
            (-1, 0, 8.5, -8.2, nil),
            (1, 1, 3, 1.7, [BoundChange(column: 0, lower: 1, upper: 1)]),
            (-1, 0, 8, -5.5, [BoundChange(column: 0, lower: 6, upper: 8)]),
            // The other end stays when it is nearer.
            (1, 0.5, 3, 9, []),
        ]
        for it in cases {
            let lp = R.problem(
                c: [it.c], xl: [it.lower], xu: [it.upper], integers: [0], rows: [([(0, 1)], -R.inf, 100)])
            let (_, checked, search) = try #require(try await R.parents(of: lp, engine))
            var changes: [BoundChange] = []
            let left = search.applyReducedCostFixing(checked, into: &changes, cutoff: it.cutoff, skipping: nil)
            #expect(left == (it.fixing != nil), "\(it)")
            if let fixing = it.fixing { #expect(changes == fixing, "\(it): \(changes)") }
        }
    }

    /// Healthy input: from a whole bound the rule is what it was, bit for bit, whatever the sizes
    /// (`F2_whole_lower`, `F2_whole_upper`). From any other that is off by more than the tolerance
    /// it is the exact floor and ceiling, or nothing where they lie outside the bound: bounds and
    /// rooms on a grid of 2⁻²⁰, where integers can say it.
    @Test func theNewBoundIsWhatItWasFromAWholeBoundAndExactFromAnyOther() {
        typealias Search = TreeSearch<Simplex>
        var generator = SeededGenerator(seed: 91)
        var differ = 0, wrong = 0, nothing = 0
        for _ in 0..<100_000 {
            let size = Double.random(in: 0...12, using: &generator)
            let bound = (Double.random(in: -1...1, using: &generator) * Swift.max(1, pow(10, size))).rounded()
            let room = pow(10, Double.random(in: -9...9, using: &generator))
            let highest = Search.highest(from: bound, room: room, tolerance: 1e-7)
            let lowest = Search.lowest(from: bound, room: room, tolerance: 1e-7)
            if highest?.bitPattern != (bound + room.rounded(.down)).bitPattern { differ += 1 }
            if lowest?.bitPattern != (bound - room.rounded(.down)).bitPattern { differ += 1 }

            let unit = 1 << 20
            let a = Int.random(in: -(1 << 40)...(1 << 40), using: &generator) | 1
            let r = Int.random(in: 0...(1 << Int.random(in: 0...40, using: &generator)), using: &generator)
            // The floor and the ceiling in units of 2⁻²⁰; `a` is odd, so at least one unit from a
            // whole number, which is more than the tolerance.
            let last = ((a + r) >> 20) << 20, first = -((-(a - r)) >> 20) << 20
            let (odd, rest) = (Double(a) / Double(unit), Double(r) / Double(unit))
            let highest20 = last >= a ? Double(last) / Double(unit) : nil
            let lowest20 = first <= a ? Double(first) / Double(unit) : nil
            if Search.highest(from: odd, room: rest, tolerance: 1e-7) != highest20 { wrong += 1 }
            if Search.lowest(from: odd, room: rest, tolerance: 1e-7) != lowest20 { wrong += 1 }
            if highest20 == nil { nothing += 1 }
        }
        #expect(differ == 0 && wrong == 0, "\(differ) moved from a whole bound, \(wrong) wrong from another")
        #expect(nothing > 100, "premise: \(nothing) rooms without a whole value")
    }

    /// The defect, on 200 small integer models whose column bounds are not whole, enumerated:
    /// under the cutoffs of a dozen or two of their points no better point is fixed away, a node
    /// called empty has none, and the searches with both simplex methods end at the optimum. The
    /// form before cut off a better point in some of them, which is counted too.
    @Test func noBetterPointIsFixedAwayFromABoundThatIsNotWhole() async throws {
        var generator = SeededGenerator(seed: 702)
        var fixed = 0, empty = 0, lost = 0, lostBefore = 0
        var wrong: [String] = []
        for index in 0..<200 {
            let n = Int.random(in: 2...4, using: &generator)
            let rows = (0..<Int.random(in: 1...2, using: &generator)).map { _ in
                (entries: (0..<n).map { ($0, Double(Int.random(in: 1...9, using: &generator))) },
                 lower: Double(Int.random(in: 4...30, using: &generator)), upper: R.inf)
            }
            let lp = R.problem(
                c: (0..<n).map { _ in Double(Int.random(in: -8...24, using: &generator)) / 4 },
                xl: (0..<n).map { _ in Double(Int.random(in: 0...3, using: &generator)) / 4 },
                xu: (0..<n).map { _ in Double(Int.random(in: 12...18, using: &generator)) / 4 },
                integers: (0..<n).map { Int32($0) }, rows: rows)
            guard let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty else { continue }
            let values = points.map { lp.internalObjective(at: $0) }
            let optimum = try #require(values.min())
            for method in [Simplex.Method.primal, .dual] {
                guard let (_, state, search) = try await R.parents(of: lp, Simplex(method)) else { continue }
                for k in stride(from: 0, to: points.count, by: Swift.max(1, points.count / 12)) {
                    let cutoff = search.cutoff(for: values[k])
                    var changes: [BoundChange] = []
                    let left = search.applyReducedCostFixing(state, into: &changes, cutoff: cutoff, skipping: nil)
                    fixed += changes.count
                    if !left { empty += 1 }
                    let better = zip(points, values).filter { $0.1 < cutoff }.map(\.0)
                    if !left { lost += better.count }
                    for change in changes {
                        let j = Int(change.column)
                        lost += better.filter { $0[j] < change.lower || $0[j] > change.upper }.count
                    }
                    // The form before: the bound and the floor of the room.
                    let slack = cutoff - Swift.min(state.objective, try #require(state.checkedBound))
                    for j in 0..<n where slack >= 0 && abs(state.reducedCosts[j]) > 1e-9 {
                        let d = state.reducedCosts[j], room = (slack / abs(d) + 1e-9).rounded(.down)
                        if d > 0, abs(state.values[j] - lp.xl[j]) <= 1e-6 {
                            lostBefore += better.contains { $0[j] > lp.xl[j] + room } ? 1 : 0
                        } else if d < 0, abs(state.values[j] - lp.xu[j]) <= 1e-6 {
                            lostBefore += better.contains { $0[j] < lp.xu[j] - room } ? 1 : 0
                        }
                    }
                }
                let answer = try await BranchAndBound(
                    engine: Simplex(method), branching: .mostFractional, heuristics: .none, deterministic: true,
                    presolveRules: []
                ).solve(lp, context: SolveContext())
                let value = answer.objectiveValue ?? .infinity
                if answer.status != .optimal || abs(value - optimum) > 1e-4 * Swift.max(1, abs(optimum)) + 1e-6 {
                    wrong.append("model \(index), \(method): \(answer.status) \(value), optimum \(optimum)")
                }
            }
        }
        #expect(lost == 0, "\(lost) better points fixed away")
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(4))")
        #expect(fixed > 500 && empty > 20 && lostBefore > 20, "\(fixed) fixings, \(empty) empty, \(lostBefore) losses before")
    }

    /// A node whose column is left without a whole value under the cutoff is closed by it, before
    /// any LP, and hands over what the cutoff closes; with room for one more unit the node goes
    /// to its LP inside [0.5, 1].
    @Test func aNodeLeftWithoutAWholeValueIsClosedAtTheCutoff() async throws {
        for (step, incumbent, closed) in [(0.0, 1.0, true), (1, 1.6, true), (0, 1.3, false)] {
            // The engine is asked only where the node is not closed, and then about [0.5, 1].
            let engine = ScriptedNodeEngine(
                root: NodeLPResult(outcome: .infeasible, state: 0, iterations: 0),
                node: { changes, _ in
                    #expect(changes == [BoundChange(column: 0, lower: 0.5, upper: 1)] && !closed)
                    return NodeLPResult(outcome: .infeasible, state: 0, iterations: 1)
                })
            let lp = R.problem(
                c: [1, 1], xl: [0.5, 0], xu: [5, 5], integers: [0], rows: [([(0, 1), (1, 1)], 0.5, R.inf)])
            let gap = Gap(relative: 0, absolute: 0.1)
            let tree = SearchTree<Int>(
                columns: 2, selection: .bestBound, deterministic: true, gap: gap, nodeLimit: nil, memoryBudget: .max,
                objectiveStep: step, started: Deadline.now)
            _ = await tree.offerIncumbent(
                objective: incumbent, x: [1, incumbent - 1], node: 0, source: "test", reportedObjective: incumbent)
            let parent = NodeState(state: 0, objective: 0.5, reducedCosts: [1, 0], values: [0.5, 0], checkedBound: 0.5)
            let search = TreeSearch(
                engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
                gap: gap, objectiveStep: step, integrality: 1e-6, feasibility: 1e-7, nodeIterationLimit: 100, tree: tree,
                sink: EventSink(nil), deadline: .none, rootState: parent, budget: ConcurrencyBudget(threads: 1),
                context: SolveContext(), evaluator: nil, seed: 0, flip: 1)
            let node = Node<Int>(
                id: 1, changes: [], bound: 0.5, depth: 1, estimate: 0.5, parentState: parent, branch: nil, attempt: 0)
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.children.isEmpty && expansion.iterations == (closed ? 0 : 1), "\(step), \(incumbent)")
            #expect(expansion.pruned == (step > 0 ? .infinity : search.currentCutoff()), "\(step), \(incumbent)")
        }
    }

    /// Healthy input at the nodes: a bound a hair off a whole number, as arithmetic leaves it
    /// (0.1·3·10 is 3.0000000000000004). The search takes the whole value beside it for a value
    /// of the column where `IncumbentRule` admits it, so the rule keeps it: from just above 3 the
    /// column is fixed at its bound and the node is not closed. Beyond that rule's tolerance
    /// there is no such value.
    @Test func aBoundAHairOffAWholeNumberKeepsThatValue() async throws {
        let ulp = 0.1 * 3 * 10
        #expect(ulp > 3 && ulp < 3 + 1e-15, "premise")
        let cases: [(c: Double, lower: Double, upper: Double, cutoff: Double, fixing: (Double, Double)?)] = [
            (1, ulp, 8, 3.5, (ulp, ulp)),
            (1, 3 + 1e-10, 8, 3.5, (3 + 1e-10, 3 + 1e-10)),
            (1, 3 + 9e-8, 8, 3.5, (3 + 9e-8, 3 + 9e-8)),
            (1, 3 + 2e-7, 8, 3.5, nil),
            (1, 3 + 1e-10, 8, 4.5, (3 + 1e-10, 4)),
            (1, 3 - 1e-10, 8, 3.5, (3 - 1e-10, 3)),
            (-1, 0, 8 - 1e-10, -7.5, (8 - 1e-10, 8 - 1e-10)),
            (-1, 0, 8 - 2e-7, -7.5, nil),
            (-1, 0, 8 - 1e-10, -6.5, (7, 8 - 1e-10)),
            (-1, 0, 8 + 1e-10, -7.5, (8, 8 + 1e-10)),
        ]
        for it in cases {
            let lp = R.problem(
                c: [it.c], xl: [it.lower], xu: [it.upper], integers: [0], rows: [([(0, 1)], -R.inf, 100)])
            let beside = it.c > 0 ? it.lower.rounded() : it.upper.rounded()
            #expect(IncumbentRule.admits([beside], on: lp, feasibility: 1e-7) == (it.fixing != nil), "premise: \(it)")
            let (_, checked, search) = try #require(try await R.parents(of: lp, Simplex(.dual)))
            var changes: [BoundChange] = []
            let left = search.applyReducedCostFixing(checked, into: &changes, cutoff: it.cutoff, skipping: nil)
            #expect(left == (it.fixing != nil), "\(it)")
            if let (lower, upper) = it.fixing {
                #expect(changes == [BoundChange(column: 0, lower: lower, upper: upper)], "\(it): \(changes)")
            }
        }
    }

    /// The same in a search: min x0 + x1 + 3y, x1 + y ≥ 0.4, x0 whole and at least a hair above
    /// 3. The first child, x1 = 0, is worth 4.2; the second, x1 ≥ 1, holds the optimum 4 at
    /// x0 = 3, with less room above the root's value than one unit of x0.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func aSearchKeepsTheWholeValueAHairBelowItsBound(method: Simplex.Method) async throws {
        for hair in [0, 0.1 * 3 * 10 - 3, 1e-12, 1e-10, 1e-8, 5e-8] {
            let lp = R.problem(
                c: [1, 1, 3], xl: [3 + hair, 0, 0], xu: [8, 5, 5], integers: [0, 1],
                rows: [([(1, 1), (2, 1)], 0.4, R.inf)])
            let answer = try await BranchAndBound(
                engine: Simplex(method), branching: .mostFractional, heuristics: .none, deterministic: true,
                presolveRules: []
            ).solve(lp, context: SolveContext())
            #expect(answer.status == .optimal, "\(hair): \(answer.status)")
            #expect(abs((answer.objectiveValue ?? .infinity) - 4) <= 1e-6, "\(hair): \(answer.objectiveValue ?? .nan)")
        }
    }

    /// On 200 small integer models, enumerated: with every bound moved off its whole number by
    /// a hair, up or down, the searches of both simplex methods without presolve rules still end
    /// at the optimum of the model with the whole bounds. Those are its points, by
    /// `IncumbentRule`. The hairs stay at 1e-10: these costs have an objective step, and a hair
    /// of 1e-8 and more moves an LP's value by more than the cutoff of a step forgives (1e-9 of
    /// the objective), so that such a point can be missed by one step. It lies outside the exact
    /// bounds, and the rule before this one missed it too.
    @Test func boundsAHairOffWholeNumbersGiveTheAnswerOfTheWholeOnes() async throws {
        var generator = SeededGenerator(seed: 703)
        // 9e-16 is one or two units in the last place at 2 to 5.
        let hairs = [0, 9e-16, 1e-14, 1e-12, 1e-10]
        var solved = 0
        var wrong: [String] = []
        for index in 0..<200 {
            let n = Int.random(in: 2...4, using: &generator)
            let rows = (0..<Int.random(in: 1...2, using: &generator)).map { _ in
                (entries: (0..<n).map { ($0, Double(Int.random(in: 1...9, using: &generator))) },
                 lower: Double(Int.random(in: 4...30, using: &generator)), upper: R.inf)
            }
            let c = (0..<n).map { _ in Double(Int.random(in: -8...24, using: &generator)) / 4 }
            let xl = (0..<n).map { _ in Double(Int.random(in: 0...2, using: &generator)) }
            let xu = (0..<n).map { _ in Double(Int.random(in: 3...5, using: &generator)) }
            func moved(_ bound: Double) -> Double {
                let hair = hairs.randomElement(using: &generator)!
                return Bool.random(using: &generator) ? bound + hair : bound - hair
            }
            let integers = (0..<n).map { Int32($0) }
            let whole = R.problem(c: c, xl: xl, xu: xu, integers: integers, rows: rows)
            let lp = R.problem(c: c, xl: xl.map(moved), xu: xu.map(moved), integers: integers, rows: rows)
            guard let points = IntegerEnumeration.feasiblePoints(of: whole), !points.isEmpty else { continue }
            #expect(points.allSatisfy { IncumbentRule.admits($0, on: lp, feasibility: 1e-7) }, "premise: model \(index)")
            let optimum = try #require(points.map { whole.internalObjective(at: $0) }.min())
            solved += 1
            for method in [Simplex.Method.primal, .dual] {
                let answer = try await BranchAndBound(
                    engine: Simplex(method), branching: .mostFractional, heuristics: .none, deterministic: true,
                    presolveRules: []
                ).solve(lp, context: SolveContext())
                let value = answer.objectiveValue ?? .infinity
                if answer.status != .optimal || abs(value - optimum) > 1e-4 * Swift.max(1, abs(optimum)) + 1e-6 {
                    wrong.append("model \(index), \(method): \(answer.status) \(value), optimum \(optimum)")
                }
            }
        }
        #expect(solved > 150, "\(solved)")
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(4))")
    }

    // MARK: Items 75 (c) and (d): one whole solve of a refused node

    /// Healthy input: 160 searches without the option, with both simplex methods, ask for no
    /// whole solve, so none of them pays for the repair.
    @Test func noHealthySearchPaysForAWholeSolve() async throws {
        for method in [Simplex.Method.primal, .dual] {
            let engine = WholeSolveCounter(inner: Simplex(method))
            for seed in UInt64(1)...40 {
                for lp in R.small(seed) {
                    let answer = try await BranchAndBound(engine: engine, deterministic: true)
                        .solve(lp, context: SolveContext())
                    #expect(answer.status == .optimal, "\(method), seed \(seed)")
                }
            }
            #expect(await engine.tally.solves == 0, "\(method)")
        }
    }

    /// The defect: the leaf of the four-column model whose node LP ends 2e-7 past a row is
    /// solved whole, once, and the search returns the optimum to the last digits.
    @Test func aRefusedLeafIsSolvedWholeOnceAndTheSearchGoesOn() async throws {
        for method in [Simplex.Method.primal, .dual] {
            let engine = WholeSolveCounter(inner: Simplex(method))
            let answer = try await BranchAndBound(engine: engine, deterministic: true)
                .solve(R.sevenDecimals, context: SolveContext())
            #expect(answer.status == .optimal, "\(method): \(answer.status)")
            #expect(abs((answer.objectiveValue ?? .nan) + 3.9 + 1.0 / 3) <= 1e-7, "\(answer.objectiveValue ?? .nan)")
            #expect((answer.bound ?? .infinity) <= -3.9 - 1.0 / 3 + 1e-7)
            #expect(await engine.tally.solves == 1, "\(method)")
        }
    }

    /// A leaf refused after its whole solve too ends the search as before: x0 = 0 and
    /// x1 = 0.4999997 miss the row by 3e-7, in the node LP and in the whole solve.
    @Test func aLeafRefusedAfterItsWholeSolveIsStillAFailure() async throws {
        let refused = [0, 0.4999997]
        let engine = ScriptedWholeEngine(
            node: ScriptedSearch.optimal(0.4999997, x: refused, checked: 0.4999997),
            whole: { _, _ in SolveRecord(status: .optimal, objectiveValue: 0.4999997, primal: refused, reducedCosts: [0, 0, 1]) })
        await #expect(throws: SearchFailure.self) { try await SearchRepair.leaf(engine, fixed: 0) }
        #expect(await engine.log.solves == 1)
    }

    /// The answers of a whole solve that settle the leaf: its point is judged as a node LP's
    /// is, and an LP without a point closes the leaf.
    @Test func theWholeSolveOfALeafSettlesIt() async throws {
        let node = ScriptedSearch.optimal(0.4999997, x: [0, 0.4999997], checked: 0.4999997)
        let solved = ScriptedWholeEngine(
            node: node,
            whole: { problem, _ in
                // The node's own bounds, and no integer column.
                #expect(problem.xl[0] == 0 && problem.xu[0] == 0 && problem.integerColumns.isEmpty)
                return SolveRecord(status: .optimal, objectiveValue: 0.5, primal: [0, 0.5], reducedCosts: [0, 0, 1])
            })
        let closed = try await SearchRepair.leaf(solved, fixed: 0)
        #expect(closed.incumbent == 0.5)
        #expect(closed.expansion.children.isEmpty)
        #expect(closed.expansion.pruned <= 0.5 && closed.expansion.pruned >= 0.5 - 0.6 - 1e-12)

        let empty = ScriptedWholeEngine(node: node, whole: { _, _ in SolveRecord(status: .infeasible) })
        let dropped = try await SearchRepair.leaf(empty, fixed: 0)
        #expect(dropped.incumbent == 2.5)
        #expect(dropped.expansion.children.isEmpty && dropped.expansion.pruned == .infinity)
    }

    /// The whole solve has what is left of the search's time and no more, and a time limit that
    /// passes in it stops the search as one: a stop signal, not a failure.
    @Test func theWholeSolveOfALeafStaysInsideTheTimeLimit() async throws {
        let engine = ScriptedWholeEngine(
            node: ScriptedSearch.optimal(0.4999997, x: [0, 0.4999997], checked: 0.4999997),
            whole: { _, context in
                try await Task.sleep(nanoseconds: UInt64((context.timeLimit ?? 0) * 1e9) + 1_000_000)
                return SolveRecord(status: .noSolution(stoppedBy: .timeLimit))
            })
        await #expect(throws: StopSignal.deadline) {
            try await SearchRepair.leaf(engine, fixed: 0, deadline: .after(seconds: 0.2))
        }
        let limits = await engine.log.limits
        #expect(limits.count == 1)
        #expect((limits.first ?? nil).map { $0 > 0 && $0 <= 0.2 } == true, "\(limits)")
    }

    // MARK: Healthy searches

    /// The healthy side of the two repairs of item 75 (c) and of the rule at the nodes: on 300 mixed
    /// models, with all of the search's defaults, no leaf stays unresolved, every column has whole
    /// bounds, and status, objective, bound, nodes and LP iterations are what they were before
    /// them, to the last bit. One number for 50 models, recorded on the state before.
    @Test(arguments: [
        (Simplex.Method.primal, [
            0xc9ec_ea52_1d6e_4ee5, 0x051a_943f_f760_5935, 0x82c2_6fa5_677c_9924, 0xd9a4_66a0_5f8a_1fa2,
            0x83d5_2821_aebe_31a8, 0xd4a3_0fc1_496b_e9e3,
        ] as [UInt64]),
        (.dual, [
            0x5d12_897f_377d_8c28, 0x547e_308e_342f_07ee, 0x595e_dcc1_4e97_1459, 0xecf4_07b5_0f8f_b0ee,
            0x1961_7b4b_e739_28b2, 0x61f9_ed5e_ad34_e9dd,
        ]),
    ]) func theSearchesOfHealthyModelsAreUnchanged(method: Simplex.Method, recorded: [UInt64]) async throws {
        var numbers: [UInt64] = []
        for start in stride(from: UInt64(21), to: 321, by: 50) {
            // FNV-1a over the bytes of the five numbers of each search.
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            func add(_ bits: UInt64) {
                for k in UInt64(0)..<8 { hash = (hash ^ ((bits >> (8 * k)) & 0xff)) &* 0x0000_0100_0000_01b3 }
            }
            for seed in start..<(start + 50) {
                let lp = InstanceGenerator.randomMILP(
                    rows: 6, columns: 18, seed: seed, integerFraction: 0.6, upper: 3, integralData: false)
                let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true)
                    .solve(lp, context: SolveContext())
                #expect(answer.status == .optimal, "seed \(seed): \(answer.status)")
                #expect(UnresolvedLeaf.warnings(answer.warnings).isEmpty, "seed \(seed)")
                add(answer.status == .optimal ? 1 : 0)
                add((answer.objectiveValue ?? .nan).bitPattern)
                add((answer.bound ?? .nan).bitPattern)
                add(UInt64(answer.nodesProcessed))
                add(UInt64(answer.lpIterations))
            }
            numbers.append(hash)
        }
        #expect(numbers == recorded, "\(numbers.map { String($0, radix: 16) })")
    }

    // MARK: Item 75 (c), what was left of it: a leaf that stays unresolved is closed with its bound kept

    /// The corrected twin of `aLeafRefusedAfterItsWholeSolveIsStillAFailure`: the same leaf, refused
    /// in the node LP and in the whole solve, no longer ends the search. It is closed, and what
    /// it hands over is its bound, the larger of its two solves', not what the cutoff closes.
    @Test func aLeafRefusedAfterItsWholeSolveIsClosedWithItsBoundKept() async throws {
        let refused = [0, 0.4999997]
        for step in [0.0, 1] {
            let engine = ScriptedWholeEngine(
                node: ScriptedSearch.optimal(0.4999997, x: refused, checked: 0.3),
                whole: { _, _ in SolveRecord(status: .optimal, objectiveValue: 0.4999997, primal: refused, reducedCosts: [0, 0, 1]) })
            let search = await ScriptedTree.search(engine, objectiveStep: step)
            let node = Node<Int>(
                id: 1, changes: [BoundChange(column: 0, lower: 0, upper: 0)], bound: 0.1, depth: 1, estimate: 0.1,
                parentState: nil, branch: nil, attempt: 0)
            var worker = engine.makeWorker(lp: search.lp, context: search.context)
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.children.isEmpty)
            #expect(expansion.pruned > 0.3 && expansion.pruned <= 0.4999997, "step \(step): \(expansion.pruned)")
            #expect(await search.tree.incumbent.objective == 2.5)
            #expect(await engine.log.solves == 1)
            #expect(await UnresolvedLeaf.warnings(search.tree.summary().warnings).count == 1)
        }
    }

    /// The corrected twin of
    /// `SearchRepairFindingTests.oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure`. The search
    /// goes on past the refused leaf and returns the optimum of exact arithmetic, but not as
    /// `.optimal`, which that test asks for: the leaf's bound is far below it. Nor would `.optimal`
    /// be true by the rule this package counts points by: `IncumbentRule` admits the planted
    /// point, which misses its rows by 9e-8 and is worth less than that optimum by far more than
    /// the gap. (HiGHS 1.16.1 gives both answers for the first two: 12 and −9.3242 at its default
    /// tolerances, 22.8158 and −5.8038 at 1e-9.) The bound holds in exact arithmetic. Seed 155
    /// takes the dual simplex and no presolve rules; with them its search is `.optimal`.
    @Test(arguments: [
        (UInt64(52), 22.815842225401262, [Simplex.Method.primal, .dual], true),
        (183, -5.803822008420002, [.primal, .dual], true),
        (155, 0.07088547611693556, [.dual], false),
    ]) func theSearchGoesOnPastARefusedLeaf(
        seed: UInt64, optimum: Double, methods: [Simplex.Method], rules: Bool
    ) async throws {
        let (lp, planted) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
        #expect(IncumbentRule.admits(planted, on: lp, feasibility: 1e-7))
        #expect(lp.internalObjective(at: planted) < optimum - 0.3)
        for method in methods {
            let answer = try await BranchAndBound(
                engine: Simplex(method), deterministic: true, presolveRules: rules ? .all : []
            ).solve(lp, context: SolveContext())
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "seed \(seed), \(method): \(answer.status)")
            #expect(abs((answer.objectiveValue ?? .infinity) - optimum) <= 1e-6 * Swift.max(1, abs(optimum)))
            #expect(IncumbentRule.admits(try #require(answer.primal), on: lp, feasibility: 1e-7))
            let bound = try #require(answer.bound)
            #expect(bound < optimum - 0.3, "seed \(seed), \(method): \(bound)")
            #expect((answer.gap ?? 0) >= 0.3 / Swift.max(1, abs(optimum)), "\(answer.gap ?? .nan)")
            let warnings = UnresolvedLeaf.warnings(answer.warnings)
            #expect(warnings.count == 1 && warnings.first?.contains("its bound is \(bound)") == true, "\(warnings)")
        }
    }

    /// A planted unresolved leaf with a bound below the incumbent. The search goes on to the
    /// other leaf and returns its point; it does not say `.optimal`, since the leaf holds the
    /// optimum, 0.75, and its bound is honest; one warning gives the number and the bound. The
    /// same in the model's sense for a maximization, and with the leaf before and after the
    /// incumbent.
    @Test func anUnresolvedLeafBelowTheIncumbentLeavesTheAnswerUnproven() async throws {
        for (demand, sense) in [(0.5, ObjectiveSense.minimize), (0.5, .maximize), (0.6, .minimize)] {
            let planted = UnresolvedLeaf(demand: demand, sense: sense)
            let flip: Double = sense == .maximize ? -1 : 1
            let (answer, solves) = try await planted.solve()
            #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(demand), \(sense): \(answer.status)")
            #expect(answer.objectiveValue == flip && answer.primal == [1, 0])
            let bound = flip * (answer.bound ?? .nan)
            #expect(bound <= 1.5 * demand && bound >= planted.value - 1e-15, "\(demand), \(sense): \(bound)")
            #expect(abs((answer.gap ?? .nan) - (1 - bound)) <= 1e-15)
            #expect(solves == 1)
            let warnings = UnresolvedLeaf.warnings(answer.warnings)
            #expect(warnings.count == 1, "\(answer.warnings)")
            #expect(warnings.first?.hasPrefix("1 leaf ") == true, "\(warnings)")
            #expect(warnings.first?.contains("its bound is \(flip * bound)") == true, "\(warnings)")
        }
    }

    /// Healthy side: with a bound that the incumbent covers within the gap the leaf holds nothing
    /// worth having, also where the incumbent came after it, and the answer is `.optimal`
    /// without a word of the leaf. Here both leaves are worth 1.
    @Test func anUnresolvedLeafTheIncumbentCoversLeavesTheProof() async throws {
        let (answer, solves) = try await UnresolvedLeaf(k: 2).solve()
        #expect(solves == 1, "premise: the leaf was refused before there was an incumbent")
        #expect(answer.status == .optimal, "\(answer.status)")
        #expect(answer.objectiveValue == 1)
        #expect((answer.bound ?? .nan) <= 1 && (answer.bound ?? .nan) >= 1 - 1e-6)
        #expect(answer.warnings.isEmpty, "\(answer.warnings)")
    }

    /// Without an incumbent at the end the answer is the failure as before, and not
    /// `.infeasible`: the model has the point x0 = 0, x1 = 0.5, which is in the leaf.
    @Test func aSearchWithAnUnresolvedLeafAndNoPointIsAFailure() async throws {
        let planted = UnresolvedLeaf(most: 0.9)
        let (answer, solves) = try await planted.solve()
        guard case .numericalFailure(let message) = answer.status else {
            Issue.record("\(answer.status)")
            return
        }
        #expect(message.contains("no integer column is left to branch on"))
        #expect(solves == 1 && answer.primal == nil && answer.objectiveValue == nil)
        #expect((answer.bound ?? .nan) <= 0.75 && (answer.bound ?? .nan) >= planted.value - 1e-15)
        #expect(UnresolvedLeaf.warnings(answer.warnings).count == 1)
        // Control: without the leaf there is no point, and that is proven.
        let empty = try await UnresolvedLeaf(most: 0.9, answer: .infeasible).solve()
        #expect(empty.answer.status == .infeasible && UnresolvedLeaf.warnings(empty.answer.warnings).isEmpty)
    }

    /// A leaf that the cutoff closes is not unresolved: before its whole solve, by the bound of
    /// its node LP, and after it, by the better bound of the whole solve.
    @Test func aLeafTheCutoffClosesIsNotUnresolved() async throws {
        // The demand 0.75 sends the search to x0 = 1 first; the leaf is worth 1 too.
        for (nodeBound, wholeSolves) in [(Double??.none, 0), (.some(.some(0.1)), 1), (.some(.none), 1)] {
            let (answer, solves) = try await UnresolvedLeaf(k: 4.0 / 3, demand: 0.75, nodeBound: nodeBound).solve()
            #expect(solves == wholeSolves, "\(nodeBound as Any): \(solves)")
            #expect(answer.status == .optimal && answer.objectiveValue == 1, "\(nodeBound as Any): \(answer.status)")
            #expect(answer.warnings.isEmpty, "\(answer.warnings)")
        }
    }

    /// A whole solve without an answer leaves the leaf the bound of its node LP, and without a
    /// checked one there the bound the leaf came with, the root's 0.5.
    @Test func aWholeSolveWithoutAnAnswerKeepsTheBoundOfTheNode() async throws {
        for status in [SolveStatus.numericalFailure("planted"), .unbounded, .noSolution(stoppedBy: .iterationLimit)] {
            for (nodeBound, expected) in [(Double??.none, UnresolvedLeaf().value), (.some(.none), 0.5)] {
                let (answer, solves) = try await UnresolvedLeaf(nodeBound: nodeBound, answer: status).solve()
                #expect(answer.status == .feasible(stoppedBy: .searchExhausted), "\(status): \(answer.status)")
                #expect(answer.objectiveValue == 1 && answer.bound == expected, "\(status): \(answer.bound ?? .nan)")
                #expect(solves == 1 && UnresolvedLeaf.warnings(answer.warnings).count == 1)
            }
        }
    }

    /// What the tree says of its unresolved leaves is judged by the last incumbent: one that comes
    /// later answers for a leaf at its cutoff or within its gap, and the others are counted.
    @Test func theTreeCountsTheUnresolvedLeavesByItsLastIncumbent() async throws {
        struct Case {
            var leaves: [Double]
            var incumbents: [Double] = []
            var step = 0.0
            var gap = Gap(relative: 0, absolute: 0.6)
            var flip = 1.0
            var count: Int
            var text = ""
            var bound: Double
        }
        let cases = [
            Case(leaves: [5, 3, 4], count: 3, text: "the weakest of their bounds is 3.0", bound: 3),
            Case(leaves: [5, 3, 4], flip: -1, count: 3, text: "is -3.0", bound: 3),
            // The cutoff of 5.5 is 4.9, that of 3.5 is 2.9.
            Case(leaves: [5, 3, 4], incumbents: [9, 5.5], count: 2, text: "the weakest of their bounds is 3.0", bound: 3),
            Case(leaves: [5, 3, 4], incumbents: [9, 5.5, 3.5], count: 0, bound: 3),
            Case(leaves: [3], incumbents: [5.5], count: 1, text: "its bound is 3.0", bound: 3),
            // With a step the cutoff of 4 is 3: a leaf at 3.5 has nothing below 4. One at 95 is below
            // the cutoff of 100 and within the gap of 10.
            Case(leaves: [5, 3.5], incumbents: [4], step: 1, count: 0, bound: 4),
            Case(leaves: [5, 2.5], incumbents: [4], step: 1, count: 1, text: "is 2.5", bound: 2.5),
            Case(leaves: [95], incumbents: [100], step: 1, gap: Gap(relative: 0, absolute: 10), count: 0, bound: 95),
            Case(leaves: [3, -.infinity], incumbents: [5.5], count: 2, text: "one of them has no bound", bound: -.infinity),
            Case(leaves: [-.infinity], incumbents: [5.5], count: 1, text: "it has no bound", bound: -.infinity),
        ]
        for (index, it) in cases.enumerated() {
            let tree = SearchTree<Int>(
                columns: 1, selection: .bestBound, deterministic: true, gap: it.gap, nodeLimit: nil, memoryBudget: .max,
                objectiveStep: it.step, started: Deadline.now, flip: it.flip)
            for leaf in it.leaves { await tree.leaveUnresolved(bound: leaf, path: "leaf \(leaf)") }
            for value in it.incumbents {
                _ = await tree.offerIncumbent(objective: value, x: [0], node: 0, source: "test", reportedObjective: value)
            }
            let root = Node<Int>(
                id: 0, changes: [], bound: it.leaves.min()!, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)
            let first = await tree.begin(root: root, children: [], iterations: 0, pruned: it.leaves.min()!)
            #expect(first == nil)
            #expect(await tree.next() == nil)
            // The summary can be asked for twice, and says the same.
            for summary in [await tree.summary(), await tree.summary()] {
                let warnings = UnresolvedLeaf.warnings(summary.warnings)
                #expect(warnings.count == (it.count > 0 ? 1 : 0), "case \(index): \(warnings)")
                if it.count > 0 {
                    #expect(warnings.first?.hasPrefix("\(it.count) lea") == true, "case \(index): \(warnings)")
                    #expect(warnings.first?.contains(it.text) == true, "case \(index): \(warnings)")
                    #expect(warnings.first?.hasSuffix("leaf \(it.leaves.min()!)") == true, "case \(index): \(warnings)")
                }
                #expect(summary.provenBound == it.bound, "case \(index): \(summary.provenBound)")
                #expect(summary.boundWithinGap == (it.count == 0 && !it.incumbents.isEmpty), "case \(index)")
                if it.incumbents.isEmpty {
                    #expect(summary.closeReason == .numericalFailure(SearchFailure.unresolvedPoint(path: "leaf 3.0").message))
                } else {
                    #expect(summary.closeReason == .complete)
                }
            }
        }
    }

    /// Twenty deterministic runs give one answer to the last bit, with the planted leaf and on two
    /// models of `theSearchGoesOnPastARefusedLeaf`. Runs with two threads give the same status and
    /// objective, and with the planted leaf the same bound and warning.
    @Test func searchesWithAnUnresolvedLeafAgree() async throws {
        func line<A: SolutionAnalysis>(_ answer: BranchAndBoundAnalysis<A>) -> String {
            "\(answer.status) \((answer.objectiveValue ?? .nan).bitPattern) \((answer.bound ?? .nan).bitPattern) "
                + "\(answer.nodesProcessed) \(answer.lpIterations) \(answer.primal ?? []) \(answer.warnings)"
        }
        for planted in [UnresolvedLeaf(), UnresolvedLeaf(k: 2), UnresolvedLeaf(most: 0.9)] {
            var lines: Set<String> = []
            for _ in 0..<20 { lines.insert(line(try await planted.solve().answer)) }
            #expect(lines.count == 1, "\(lines)")
            let one = try await planted.solve().answer
            for _ in 0..<20 {
                let two = try await planted.solve(threads: 2).answer
                #expect(two.status == one.status && two.objectiveValue == one.objectiveValue, "\(two.status), \(one.status)")
                #expect(two.bound == one.bound)
                #expect(UnresolvedLeaf.warnings(two.warnings) == UnresolvedLeaf.warnings(one.warnings))
            }
        }
        for seed in [UInt64(52), 183] {
            let (lp, _) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
            for method in [Simplex.Method.primal, .dual] {
                let strategy = BranchAndBound(engine: Simplex(method), deterministic: true)
                var lines: Set<String> = []
                for _ in 0..<20 { lines.insert(line(try await strategy.solve(lp, context: SolveContext()))) }
                #expect(lines.count == 1, "seed \(seed), \(method): \(lines)")
                let one = try await strategy.solve(lp, context: SolveContext())
                for _ in 0..<5 {
                    var context = SolveContext()
                    context.threads = 2
                    let two = try await BranchAndBound(engine: Simplex(method)).solve(lp, context: context)
                    #expect(two.status == one.status, "seed \(seed), \(method): \(two.status), \(one.status)")
                    #expect(abs((two.objectiveValue ?? .nan) - (one.objectiveValue ?? .nan)) <= 1e-9)
                }
            }
        }
    }

    /// Twin of `searchesWithAnUnresolvedLeafAgree` for its planted models (the session, 2026-12-24;
    /// specification v0.2 §13.17 item 90 (f)). With k = 2 the refused leaf is worth 0.9999994 and
    /// the other leaf 1: within the relative gap of each other, so a search with two threads ends
    /// on either, by which leaf arrives first (measured: 1.0 at (1, 0) with the bound 0.9999994,
    /// `.optimal`, in 3 of 20 runs of one process and in none of another). That is what the gap
    /// allows; the older test asks for the deterministic run's objective to the bit and is red or
    /// green by chance. What holds: the status, and an objective within the gap.
    @Test func searchesWithAnUnresolvedLeafAgreeWithinTheGap() async throws {
        let gap = Tolerances().mipRelativeGap
        for planted in [UnresolvedLeaf(), UnresolvedLeaf(k: 2), UnresolvedLeaf(most: 0.9)] {
            let one = try await planted.solve().answer
            for _ in 0..<20 {
                let two = try await planted.solve(threads: 2).answer
                #expect(two.status == one.status, "\(two.status), \(one.status)")
                #expect((two.objectiveValue == nil) == (one.objectiveValue == nil))
                if let objective = two.objectiveValue, let reference = one.objectiveValue {
                    #expect(abs(objective - reference) <= gap * max(1, abs(reference)), "\(objective), \(reference)")
                }
            }
        }
    }

    // MARK: Item 79 (h): only what can be split is branched on

    /// Healthy input: for points inside the node's bounds the candidates are the columns off
    /// their integers by more than the tolerance, each of them, as before; also where a bound
    /// is not whole.
    @Test func everyFractionalColumnInsideItsBoundsIsStillACandidate() async throws {
        let n = 12
        let lp = R.problem(
            c: [Double](repeating: 1, count: n), xl: [Double](repeating: -3, count: n),
            xu: [Double](repeating: 6, count: n), integers: (0..<Int32(n)).filter { $0 % 4 != 3 },
            rows: [((0..<n).map { ($0, 1.0) }, 0, 100)])
        let search = try #require(try await R.parents(of: lp, Simplex(.dual))).search
        var rng = SeededGenerator(seed: 17)
        var candidates = 0
        for _ in 0..<2_000 {
            var changes: [BoundChange] = []
            var x = [Double](repeating: 0, count: n)
            for j in 0..<n {
                var (lower, upper) = (-3.0, 6.0)
                if rng.chance(0.5) {
                    lower = Double(rng.integer(in: -3...6))
                    upper = Double(rng.integer(in: Int(lower)...6))
                    if rng.chance(0.3) { lower = Swift.min(upper, lower + 0.5) }
                    if rng.chance(0.3) { upper = Swift.max(lower, upper - 0.25) }
                    changes.append(BoundChange(column: Int32(j), lower: lower, upper: upper))
                }
                x[j] = rng.chance(0.3) ? rng.uniform(in: lower...upper) : (rng.uniform(in: lower...upper)).rounded()
                if rng.chance(0.2) { x[j] = Swift.min(upper, Swift.max(lower, x[j] + rng.uniform(in: -2e-6...2e-6))) }
            }
            let before = lp.integerColumns.filter { Swift.abs(x[Int($0)] - x[Int($0)].rounded()) > 1e-6 }
            let after = search.offIntegerColumns(of: x, in: changes, byMoreThan: 1e-6)
            #expect(after.map(\.column) == before)
            #expect(after.allSatisfy { $0.value == x[Int($0.column)] })
            candidates += before.count
        }
        #expect(candidates > 4_000, "\(candidates)")
    }

    /// Healthy input: without presolve rules the search keeps a bound of an integer column that
    /// is not whole. x ≥ 0.5 with the LP value 0.7 has no whole value below it, and is branched
    /// on all the same, as before the repair (`BranchSplit.lean`,
    /// `S6_the_whole_test_refuses_a_healthy_branch`). In the first model the rounded point is
    /// refused, and a search that left x alone would end in a failure; in the second it is
    /// admitted and is not the best one, and such a search would end with 1.4 for 0.4.
    @Test func aBoundThatIsNotWholeIsStillBranchedOn() async throws {
        let models: [(lp: CompiledLP, best: Double)] = [
            // max x + 2w with x + w ≤ 2.7, w ≤ 2: the LP ends at (0.7, 2), the best is (1, 1).
            (R.problem(
                c: [-1, -2], xl: [0.5, 0], xu: [3, 2], integers: [0, 1], rows: [([(0, 1), (1, 1)], -R.inf, 2.7)]), -3),
            // min 3.4x − w with x ≥ 0.7, w ≤ 3.35x − 0.345: the LP ends at (0.7, 2), the best is (1, 3).
            (R.problem(
                c: [3.4, -1], xl: [0.5, 0], xu: [3, 3], integers: [0, 1],
                rows: [([(0, 10)], 7, R.inf), ([(1, 1), (0, -3.35)], -R.inf, -0.345)]), 0.4),
        ]
        for (k, model) in models.enumerated() {
            let lp = model.lp
            var enumerated = Double.infinity
            for x in 0...3 {
                for w in 0...3 {
                    let point = [Double(x), Double(w)]
                    if IncumbentRule.admits(point, on: lp, feasibility: 1e-7) {
                        enumerated = Swift.min(enumerated, lp.internalObjective(at: point))
                    }
                }
            }
            #expect(abs(enumerated - model.best) <= 1e-12, "premise, model \(k): \(enumerated)")
            for method in [Simplex.Method.primal, .dual] {
                let answer = try await BranchAndBound(
                    engine: Simplex(method), heuristics: .none, deterministic: true, presolveRules: []
                ).solve(lp, context: SolveContext())
                #expect(answer.status == .optimal, "model \(k), \(method): \(answer.status)")
                #expect(abs((answer.objectiveValue ?? .infinity) - model.best) <= 1e-6, "model \(k), \(method): \(answer.objectiveValue ?? .nan)")
            }
        }
    }

    /// The defect: a node fixes x0 at 1 and its LP hands x0 back as 0.99998. Before the repair
    /// the node was branched on x0 again: a child with x0 fixed at 1, the same LP, without end.
    /// The leaf has one whole solve instead, and is closed: on (1, 0) where that solve ends
    /// there, and on the rounded point (1, 0) where it leaves x0 at 0.99998 as well. A column
    /// outside its bounds beside one that can be split leaves the node to the other.
    @Test func aColumnTheNodeFixesIsNotBranchedOnAgain() async throws {
        for x0 in [1, 0.99998] {
            let engine = ScriptedWholeEngine(
                node: ScriptedSearch.optimal(0.99998, x: [0.99998, 0], checked: 0.99998),
                whole: { _, _ in SolveRecord(status: .optimal, objectiveValue: x0, primal: [x0, 0], reducedCosts: [1, 1, 0]) })
            let (expansion, incumbent) = try await SearchRepair.leaf(engine, fixed: 1)
            #expect(expansion.children.isEmpty, "whole solve at \(x0)")
            #expect(incumbent == 1, "whole solve at \(x0): \(incumbent)")
            let solves = await engine.log.solves
            #expect(solves == 1, "whole solve at \(x0): \(solves)")
        }

        let lp = R.problem(
            c: [1, 1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, 1), (1, 1)], 0.5, R.inf)])
        let search = try #require(try await R.parents(of: lp, Simplex(.dual))).search
        let fixed = [BoundChange(column: 0, lower: 1, upper: 1)]
        for outside in [0.99998, 1.00002] {
            let candidates = search.offIntegerColumns(of: [outside, 0.5], in: fixed, byMoreThan: 1e-6)
            #expect(candidates.map(\.column) == [1])
        }
        // The problem's own bounds, with no change at the node, are read the same way.
        #expect(search.offIntegerColumns(of: [1.00002, -0.00002], in: [], byMoreThan: 1e-6).isEmpty)
    }

    /// The defect, on 40 variants of the finding's model at the edge of the feasibility
    /// tolerance: a search on three binaries with most-fractional branching and no heuristics
    /// ends within the 2⁴ − 1 nodes of a complete tree (`BranchSplit.lean`, `S4_three_binaries`).
    @Test func everySearchOnThreeBinariesEnds() async throws {
        for k in 1...40 {
            let s = 1e-3
            let rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = [
                ([(3, 1), (4, -1), (0, -3 * s)], -2 * s, R.inf), ([(4, 1), (5, -1), (1, -3 * s)], -2 * s, R.inf),
                ([(5, 1), (3, -1), (2, -2 * s)], -(s - Double(k) * 1e-9), R.inf),
            ]
            let lp = R.problem(
                c: [-5, -4.9, -2, 0, 0, 0], xl: [0, 0, 0, 0, 0, 0], xu: [1, 1, 1, 1000, 1000, 1000],
                integers: [0, 1, 2], rows: rows)
            for method in [Simplex.Method.primal, .dual] {
                let answer = try await BranchAndBound(
                    engine: Simplex(method), branching: .mostFractional, heuristics: .none, nodeLimit: 200,
                    deterministic: true
                ).solve(lp, context: SolveContext())
                #expect(answer.nodesProcessed <= 15, "\(k), \(method): \(answer.status), \(answer.nodesProcessed) nodes")
                #expect(answer.status == .optimal, "\(k), \(method): \(answer.status)")
            }
        }
    }
}

/// Open: each test fails until its finding is repaired.
@Suite struct SearchRepairFindingTests {
    /// Met in the family of `SearchRepairTests.noModelWithAMultiplierOfTheWrongSignLosesItsOptimum`,
    /// on the code before the repairs as on the code after them: `Simplex(.primal, scaling:
    /// .none)` does not finish the LP of the node p = 0 on 2 of 200 models: 4 rows and 7
    /// columns, not in 1,000 iterations, not in 4,000, not in 4,000 from the root's basis. The
    /// search ends `.numericalFailure`. The scaled engines solve both models in 3 nodes.
    @Test(arguments: [UInt64(56), 161]) func theUnscaledPrimalSimplexFinishesTheNodesOfTheseModels(
        seed: UInt64
    ) async throws {
        let (lp, optimum) = SearchRepair.wrongSign(seed)
        let answer = try await BranchAndBound(engine: Simplex(.primal, scaling: .none), deterministic: true)
            .solve(lp, context: SolveContext())
        #expect(answer.status == .optimal, "seed \(seed): \(answer.status), optimum \(optimum)")
    }

    /// What the repair of 75 (c) leaves: a leaf that is refused again after its whole solve ends
    /// the whole search. Each of these models has an optimum with a point in exact arithmetic
    /// (the integer columns enumerated, the rest by a rational simplex), and one other
    /// assignment of its integer columns that misses a row by 9e-8, which the engine's tolerance
    /// admits and the incumbent rule does not. The default search answers `.numericalFailure`
    /// because of the leaf of that assignment. The models are built at 0.9 of the tolerance:
    /// 3 of 250 of them, with an exact point, end so by the primal or the dual engine.
    @Test(arguments: zip([UInt64(52), 183], [22.815842225401262, -5.803822008420002]))
    func oneRefusedLeafDoesNotEndTheDefaultSearchInAFailure(seed: UInt64, optimum: Double) async throws {
        let (lp, _) = ReviewTRE01Step3.planted(seed: seed, mixed: true)
        for method in [Simplex.Method.primal, .dual] {
            let answer = try await BranchAndBound(engine: Simplex(method), deterministic: true)
                .solve(lp, context: SolveContext())
            #expect(
                answer.status == .optimal && abs((answer.objectiveValue ?? .infinity) - optimum) <= 1e-2,
                "seed \(seed), \(method): \(answer.status), \(answer.objectiveValue ?? .nan); optimum \(optimum)")
        }
    }

    /// Met while 75 (b) was repaired, and older than it: the rule at the nodes fixes from a
    /// bound of an integer column that is not whole, which the global one refuses
    /// (`TreeSearch.rootFixings`). x ≥ 0.4 has the reduced cost 1.05 and the room below the
    /// first incumbent, 1.2, is 0.7/1.05: ⌊0.66…⌋ added to 0.4 leaves x no whole value, although
    /// x = 1 is worth having (`NodePropagation.lean`, `N4_fractional_bound_cuts_a_point`; the
    /// floor of the sum keeps it, `N4_rule_fractional_bound`). Both children of the root are
    /// lost. The default root presolve rounds such a bound: this takes rules without
    /// `.integerRounding`.
    @Test(arguments: [Simplex.Method.primal, .dual]) func theNodeRuleDoesNotFixFromABoundThatIsNotWhole(
        method: Simplex.Method
    ) async throws {
        // p binary, x integer in [0.4, 3], y in [0, 1]: min 0.2p + x + 0.25y with
        // p + y − 0.25x ≥ 0.4. By hand: x = 1, and 0.2 with p = 1 or 0.1625 with y = 0.65.
        let lp = SearchRepair.problem(
            c: [0.2, 1, 0.25], xl: [0, 0.4, 0], xu: [1, 3, 1], integers: [0, 1],
            rows: [([(0, 1), (1, -0.25), (2, 1)], 0.4, SearchRepair.inf)])
        var heuristics = Heuristics.default
        heuristics.diving = false
        let answer = try await BranchAndBound(
            engine: Simplex(method), branching: .mostFractional, heuristics: heuristics, deterministic: true,
            presolveRules: []
        ).solve(lp, context: SolveContext())
        #expect(answer.status == .optimal)
        #expect(
            abs((answer.objectiveValue ?? .infinity) - 1.1625) <= 2e-4,
            "\(method), \(answer.status): \(answer.objectiveValue ?? .nan), optimum 1.1625")
    }

    /// Low, a sentence outside the search's files that the repair of 75 (c) leaves short:
    /// `StopReason.searchExhausted` says when a search ends so (checked bounds weaker than the
    /// objectives, an engine that gives none, a refused bound). A leaf left unresolved below the
    /// incumbent is one more cause (`theSearchGoesOnPastARefusedLeaf`), with a warning of its own.
    @Test func theStopReasonNamesTheUnresolvedLeaf() throws {
        var root = URL(filePath: #filePath)
        for _ in 0..<3 { root.deleteLastPathComponent() }
        let text = try String(contentsOf: root.appending(path: "Sources/ZTronLPCore/Solve/Status.swift"), encoding: .utf8)
        let end = try #require(text.range(of: "case searchExhausted"))
        let start = try #require(
            text.range(of: "case timeLimit", options: .backwards, range: text.startIndex..<end.lowerBound))
        #expect(text[start.upperBound..<end.lowerBound].contains("unresolved"))
    }

    /// Medium, older code beside item 75 (c): a node LP that claims `.unbounded` next to an optimal
    /// root is dropped with a warning, and its expansion hands over no bound. Another node's
    /// finite bound then hides that a part of the search is missing: here the dropped leaf
    /// x0 = 0 holds the optimum, 0.75, and the search answers `.optimal` with 1. (Where every
    /// node is dropped the bound is +∞ and refused:
    /// `UnverifiedNodeClaimTests.findingANodeThatClaimsUnboundedIsDroppedAndTheSearchGoesOn`.)
    /// Seen with a scripted engine only: a real one has to verify a false ray first.
    @Test func aNodeDroppedAsUnboundedLeavesTheAnswerUnproven() async throws {
        for demand in [0.5, 0.6] {
            let planted = UnresolvedLeaf(demand: demand)
            let honest = planted.engine
            let engine = ScriptedLeavesEngine(
                root: honest.root,
                node: { changes in
                    let isTheLeaf = changes.contains { $0.column == 0 && $0.upper == 0 }
                    return isTheLeaf ? NodeLPResult(outcome: .unbounded, state: 0, iterations: 1) : honest.node(changes)
                },
                whole: honest.whole)
            let answer = try await BranchAndBound(
                engine: engine, branching: .mostFractional, heuristics: .none, deterministic: true, presolveRules: []
            ).solve(planted.lp, context: SolveContext())
            #expect(answer.warnings.contains { $0.contains("the node was dropped") }, "premise: \(answer.warnings)")
            #expect(answer.status != .optimal, "\(demand): \(answer.status) \(answer.objectiveValue ?? .nan)")
        }
    }

    /// §13.17 item 75 (h), "for the group review" (the review of step TRE-01.3): with
    /// `nodePropagation` and no presolve rules, 3 of 250 pure integer models built around a
    /// point at the edge of the incumbent rule go from `.optimal` to `.infeasible`. The point
    /// each was built around is admitted by the rule, so the model has a point as the package
    /// counts points. In exact arithmetic it has none: the best choice of the integers misses a
    /// row by 9.0e-8. So `.optimal` holds within the tolerance and `.infeasible` holds exactly;
    /// what is red is that an option which only saves work changes which of the two is said.
    @Test(arguments: [UInt64(76), 124, 188]) func aModelWithAnAdmittedPointIsNotInfeasibleWithPropagation(
        seed: UInt64
    ) async throws {
        let (lp, point) = ReviewTRE01Step3.planted(seed: seed, mixed: false, edge: 0.9)
        try #require(IncumbentRule.admits(point, on: lp, feasibility: 1e-7), "premise: the planted point")
        let off = try await ReviewTRE01Step3.search(.none, rules: false).solve(lp, context: SolveContext())
        #expect(off.status == .optimal, "premise, seed \(seed): \(off.status)")
        let with = try await ReviewTRE01Step3.search(ReviewTRE01Step3.on, rules: false).solve(lp, context: SolveContext())
        #expect(with.status == .optimal, "seed \(seed): \(with.status), \(with.warnings)")
    }
}
