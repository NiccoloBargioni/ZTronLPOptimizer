import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Review of step TRE-03.3 (`TreeSearch.keepCutoffProof`: a node closed by its bound feeds the
/// pool): what both suites share.
enum ReviewTRE03Step3 {
    static let inf = Double.infinity
    typealias Group = DualProofTests.DualProofCutoffTests

    /// One node LP that ended `.cutoff`: the bounds it was solved under, the cutoff it was
    /// given and the multipliers the search was handed.
    struct Closing: Sendable {
        var changes: [BoundChange]
        var cutoff: Double
        var y: [Double]
    }

    final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var last: ([BoundChange], Double) = ([], .infinity)
        private var found: [Closing] = []
        private var calls = 0
        func solving(_ changes: [BoundChange], _ cutoff: Double) { lock.withLock { last = (changes, cutoff) } }
        func asked(_ y: [Double]?) {
            lock.withLock {
                calls += 1
                if let y { found.append(Closing(changes: last.0, cutoff: last.1, y: y)) }
            }
        }
        var closings: [Closing] { lock.withLock { found } }
        var asks: Int { lock.withLock { calls } }
    }

    /// The dual simplex with a log of each pair the search asked for. For one worker.
    struct Recorder: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine
        let inner = Simplex(.dual)
        let log = Log()

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }
        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }
        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w, gate: &gate)
        }
        func solveNode(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            log.solving(changes, cutoff ?? .infinity)
            return try await inner.solveNode(
                &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        }
        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }
        func infeasibilityRay(_ w: borrowing SimplexEngine) -> [Double]? { inner.infeasibilityRay(w) }
        func lastDuals(_ w: borrowing SimplexEngine) -> (y: [Double], reducedCosts: [Double])? {
            let pair = inner.lastDuals(w)
            log.asked(pair?.y)
            return pair
        }
    }

    /// `DualProofTests.searched` with the tree's test hook on, for any engine.
    static func searched<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, options: SearchOptions, objectiveStep: Double = 0
    ) async throws -> (summary: TreeSummary, log: [(row: DualProofRow, cutoff: Double)]) {
        let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options, objectiveStep: objectiveStep)
        await rig.tree.recordCutoffProofs()
        guard case .optimal(let objective, let x, let d) = rig.root.outcome else { throw NodePropagationTests.RootNotOptimal() }
        let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
        let root = Node<Engine.State>(
            id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.expand(
            node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
            reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
        let first = await rig.tree.begin(
            root: root, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
        await rig.search.workerLoop(&worker, first: first)
        return (await rig.tree.summary(), await rig.tree.cutoffProofLog ?? [])
    }

    /// One node of `lp` processed by a worker under the incumbent value `incumbent`.
    static func processed<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, incumbent: Double, changes: [BoundChange], engine: Engine, options: SearchOptions
    ) async throws -> (expansion: Expansion<Engine.State>, rows: [DualProofRow], cutoff: Double) {
        let rig = try await NodePropagationTests.rig(lp, engine: engine, options: options)
        _ = await rig.tree.offerIncumbent(
            objective: incumbent, x: [Double](repeating: 0, count: lp.n), node: 0, source: "test", reportedObjective: incumbent)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let node = Node<Engine.State>(
            id: 7, changes: changes, bound: -inf, depth: 1, estimate: 0, parentState: nil, branch: nil, attempt: 0)
        let expansion = try await rig.search.process(node, worker: &worker, gate: &gate, scratch: &scratch)
        return (expansion, await rig.tree.proofs(ifNewerThan: -1)?.rows ?? [], rig.search.currentCutoff())
    }

    /// The rows `keepCutoffProof` leaves for one closing.
    static func kept(_ lp: CompiledLP, y: [Double], changes: [BoundChange], cutoff: Double) async throws -> [DualProofRow] {
        let rig = try await NodePropagationTests.rig(lp, options: SearchOptions(dualProofs: true))
        await rig.search.keepCutoffProof(y: y, reducedCosts: [], node: 3, changes: changes, cutoff: cutoff)
        return await rig.tree.proofs(ifNewerThan: -1)?.rows ?? []
    }

    /// `row` without the coefficients that are nothing but rounding: at most 8 units in the
    /// last place of |c_j| + Σ|a_ij·y_i|. `everywhere` false: only where the column has no
    /// bound on the side the test reads.
    static func withoutRounding(_ row: DualProofRow, y: [Double], lp: CompiledLP, everywhere: Bool) -> DualProofRow {
        var result = row
        (result.columns, result.coefficients) = ([], [])
        for (column, d) in zip(row.columns, row.coefficients) {
            let j = Int(column)
            var size = abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { size += abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])]) }
            let missing = !(d > 0 ? lp.xl[j] : lp.xu[j]).isFinite
            if abs(d) <= 8 * Double.ulpOfOne * size, missing || everywhere { continue }
            result.columns.append(column)
            result.coefficients.append(d)
        }
        return result
    }

    /// Whether steps 3 to 5 of `keepCutoffProof` keep `row`.
    static func passes(_ row: DualProofRow, _ lp: CompiledLP, _ closing: Closing) -> Bool {
        let box = lp.applying(closing.changes)
        guard row.excludes(lower: box.xl, upper: box.xu, cutoff: closing.cutoff),
            let kept = row.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        else { return false }
        return kept.excludes(lower: box.xl, upper: box.xu, cutoff: closing.cutoff)
    }

    /// How far ρ + d·x can lie above c·x + c0 at a point of the LP relaxation of `lp`: the
    /// largest value of (d − c)·x + ρ − c0, by an LP of its own. At most 0 for a valid row
    /// (`R6_weak_duality`); `nil` when that LP has no optimum.
    static func excess(_ row: DualProofRow, _ lp: CompiledLP) async throws -> Double? {
        var cost = lp.c
        for (j, d) in zip(row.columns, row.coefficients) { cost[Int(j)] -= d }
        let answer = try await Simplex(.dual).solve(lp.withObjective(cost).relaxed(), context: SolveContext())
        guard answer.status == .optimal, let x = answer.primal else { return nil }
        return row.constant - lp.c0 - zip(cost, x).map(*).reduce(0, +)
    }

    /// `lp` with 10⁴ in the place of each column bound of +∞.
    static func boxed(_ lp: CompiledLP) -> CompiledLP {
        lp.withColumnBounds(xl: lp.xl, xu: lp.xu.map { $0.isFinite ? $0 : 1e4 })
    }

    /// `lp` with a constant in the objective, of a model that maximizes.
    static func shifted(_ lp: CompiledLP, by c0: Double) -> CompiledLP {
        CompiledLP(
            a: lp.a, c: lp.c, c0: c0, sense: .maximize, xl: lp.xl, xu: lp.xu, rl: lp.rl, ru: lp.ru,
            integerColumns: lp.integerColumns)
    }

    /// Three whole columns, one of them in [0, 40] or [−20, 20], three rows whose terms cancel
    /// in part, and costs from 10⁻³ to 10⁵.
    static func uneven(_ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(93_000 + seed))
        let xl = [seed % 2 == 0 ? -20.0 : 0, 0, -3], xu = [seed % 2 == 0 ? 20.0 : 40, 12, 9]
        let point = (0..<3).map { Double(rng.integer(in: Int(xl[$0])...Int(xu[$0]))) }
        var rows: [Group.Row] = []
        for i in 0..<3 {
            let a = (0..<3).map { _ in Double(rng.integer(in: -300...300)) / 100 + 0.005 }
            let activity = zip(a, point).map(*).reduce(0, +)
            let slack = Double(rng.integer(in: 0...150)) / 100
            rows.append((a.enumerated().map { ($0, $1) }, i == 2 ? -inf : activity - slack, i == 1 ? inf : activity + slack))
        }
        let c = (0..<3).map { _ in
            Double(rng.integer(in: -99...99)) / 10 * [1e-3, 1, 1e2, 1e4][rng.integer(in: 0...3)]
        }
        return Group.problem(c: c, c0: Double(rng.integer(in: -5...5)), xl: xl, xu: xu, integers: [0, 1, 2], rows: rows)
    }

    static func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }
}

/// Findings of the review of step TRE-03.3 (2026-12-23), each as a test of what should hold.
/// Every test here fails on the tree of the group.
@Suite struct ReviewTRE03Step3FindingTests {
    typealias R = ReviewTRE03Step3

    /// min w + 2x with 5w + 7x ≥ 12, x whole in [0, 3], w ≥ 0. The node x ≥ 1 has the LP value
    /// 3 with y = 1/5, and its row is 0.6x ≤ U − 2.4. In doubles 1 − 5·(1/5) is −5.6e-17, and w
    /// has no upper bound: the least value of the row over the box is −∞, and nothing is kept.
    /// With w ≤ 1000 the row is kept.
    @Test func theRowOfANodeIsKeptWhereABasicColumnHasNoUpperBound() async throws {
        func problem(_ most: Double) -> CompiledLP {
            NodePropagationTests.problem(
                c: [1, 2], xl: [0, 0], xu: [most, 3], integers: [1], rows: [([(0, 5), (1, 7)], 12, R.inf)])
        }
        let node = [BoundChange(column: 1, lower: 1, upper: 3)]
        for most in [1000, R.inf] {
            let rows = try await R.processed(
                problem(most), incumbent: 2.6, changes: node, engine: Simplex(.dual), options: SearchOptions(dualProofs: true)
            ).rows
            #expect(rows.count == 1, "w ≤ \(most): \(rows)")
        }
    }

    /// The same in searches: mixed models with five continuous columns in [0, ∞). Of the nodes
    /// that ended `.cutoff` and whose row would be kept without the coefficients that are only
    /// rounding on a missing bound, none should lose its row. Beside it the same models with
    /// 10⁴ for the missing bounds.
    @Test func searchesKeepTheRowsOfModelsWithColumnsWithoutABound() async throws {
        var (closings, healthy, lost, models, dead, worst) = (0, 0, 0, 0, 0, -R.inf)
        var (rows, boxedRows, nodes, boxedNodes) = (0, 0, 0, 0)
        for seed in 1...100 {
            let lp = ReviewStep6.mixed(seed, unbounded: true)
            let engine = R.Recorder()
            guard let loose = try? await R.searched(lp, engine: engine, options: SearchOptions(dualProofs: true)),
                let boxed = try? await R.searched(R.boxed(lp), engine: Simplex(.dual), options: SearchOptions(dualProofs: true))
            else { continue }
            rows += loose.summary.cutoffProofsAdded
            boxedRows += boxed.summary.cutoffProofsAdded
            nodes += loose.summary.nodesProcessed
            boxedNodes += boxed.summary.nodesProcessed
            var (own, ownLost) = (0, 0)
            for closing in engine.log.closings {
                closings += 1
                guard let row = DualProofRow.fromCutoff(y: closing.y, reducedCosts: [], lp: lp) else { continue }
                let bare = R.withoutRounding(row, y: closing.y, lp: lp, everywhere: false)
                guard R.passes(bare, lp, closing) else { continue }
                own += 1
                if !R.passes(row, lp, closing) {
                    ownLost += 1
                    if let excess = try await R.excess(bare, lp) { worst = max(worst, excess) }
                }
            }
            healthy += own
            lost += ownLost
            if own > 0 { models += 1 }
            if own > 0 && ownLost == own { dead += 1 }
        }
        print("S3-F1| \(closings) nodes ended .cutoff, \(healthy) with a row worth keeping on \(models) models, \(lost) lost, "
            + "\(dead) models lose all; the rows lost, without the rounding, exceed the objective over the LP by at most \(worst); "
            + "cutoff rows added \(rows), with 1e4 for the bounds \(boxedRows); nodes \(nodes) and \(boxedNodes)")
        #expect(lost == 0, "\(lost) of \(healthy) rows are lost to a rounding error")
    }

    /// The same rounding on a column that has both bounds, beside costs of another size: w with
    /// the cost 10⁶ is basic in 49w ≥ 3, and 10⁶ − 49·(10⁶/49) is −8.7e-11 in doubles. That is
    /// above 1e-12 of the row's largest coefficient (1), so it stays in the row, and the row is
    /// refused for a span above 1e8. The row is x ≤ U − ρ, as without w.
    @Test func aRowIsNotRefusedForTheSpanOfARoundingError() async throws {
        let lp = NodePropagationTests.problem(
            c: [2, 1, 1e6], xl: [0, 0, 0], xu: [3, 3, 10], integers: [0, 1],
            rows: [([(0, 1), (1, 1)], 1.5, R.inf), ([(2, 49)], 3, R.inf)])
        let node = [BoundChange(column: 0, lower: 1, upper: 3)]
        let rho = 1.5 + 3 * (1e6 / 49)
        let rows = try await R.kept(lp, y: [1, 1e6 / 49], changes: node, cutoff: rho + 0.5)
        #expect(rows.count == 1, "\(rows)")
    }

    /// "A row that would not have closed its own node is not added." The test of the step is
    /// strict and without a tolerance; the pass that reads the pool closes a node only where a
    /// row is missed by more than its allowance, about 1e-7. A row that passes the test by
    /// less than that is added, and read at the node it came from, at the same cutoff, leaves
    /// it open.
    @Test func aRowThatIsAddedClosesItsOwnNodeWhenItIsRead() async throws {
        let lp = NodePropagationTests.problem(
            c: [2, 1], xl: [0, 0], xu: [3, 3], integers: [0, 1], rows: [([(0, 1), (1, 1)], 1.5, R.inf)])
        let node = [BoundChange(column: 0, lower: 1, upper: 3)]
        for margin in [1e-3, 5e-8] {
            let rig = try await NodePropagationTests.rig(lp, options: SearchOptions(dualProofs: true))
            let incumbent = (2.5 - margin) / (1 - 1e-4)
            _ = await rig.tree.offerIncumbent(
                objective: incumbent, x: [0, 2], node: 0, source: "test", reportedObjective: incumbent)
            let cutoff = rig.search.currentCutoff()
            await rig.search.keepCutoffProof(y: [1], reducedCosts: [], node: 3, changes: node, cutoff: cutoff)
            let added = await rig.tree.summary().proofsAdded
            var scratch = WorkerScratch()
            let closes = await rig.search.propagationCloses(node, scratch: &scratch)
            #expect(added == (closes ? 1 : 0), "margin \(2.5 - cutoff): \(added) row added, closes its node: \(closes)")
        }
    }
}

/// What the review of step TRE-03.3 checked and found right.
@Suite struct ReviewTRE03Step3ConfirmationTests {
    typealias R = ReviewTRE03Step3

    static func check<Engine: NodeLPStrategy>(
        _ name: String, _ lp: CompiledLP, _ engine: Engine, _ options: SearchOptions, step: Double = 0,
        tally: inout (searches: Int, rows: Int, atCutoff: Int, worst: Double)
    ) async throws {
        guard let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty else { return }
        let found: (summary: TreeSummary, log: [(row: DualProofRow, cutoff: Double)])
        do {
            found = try await R.searched(lp, engine: engine, options: options, objectiveStep: step)
        } catch is NodePropagationTests.RootNotOptimal { return }
        tally.searches += 1
        let values = points.map { lp.internalObjective(at: $0) }
        let best = values.min() ?? .nan
        #expect(DualProofTests.ended(found.summary), "\(name): \(found.summary.closeReason)")
        #expect(
            abs(found.summary.incumbent.objective - best) <= 1e-6 + 1.01e-4 * abs(best),
            "\(name): \(found.summary.incumbent.objective), enumeration \(best)")
        // The bound the tree claims is a bound.
        #expect(found.summary.provenBound <= best + 1e-9 * max(1, abs(best)), "\(name): bound \(found.summary.provenBound), \(best)")
        for entry in found.log {
            tally.rows += 1
            let read = R.Group.read(entry.row, at: entry.cutoff)
            for (x, value) in zip(points, values) {
                let size = 1 + zip(lp.c, x).reduce(abs(lp.c0)) { $0 + abs($1.0 * $1.1) }
                let excess = (entry.row.constant + entry.row.activity(at: x) - value) / size
                tally.worst = max(tally.worst, excess)
                #expect(excess <= 1e-11, "\(name): \(entry.row) at \(x)")
                if value <= entry.cutoff {
                    tally.atCutoff += 1
                    #expect(read.activity(at: x) >= read.constant - 1e-11 * size, "\(name): \(x) with \(value) at \(entry.cutoff)")
                }
            }
        }
    }

    /// Whole searches on pure integer models (the review's families of TRE-02, one with an
    /// objective constant in a model that maximizes, one with wide boxes, cancelling terms and
    /// costs from 1e-3 to 1e5), by the four node engines: each row added keeps every
    /// feasible point at its own value, and the answer and the bound are right.
    @Test func everyRowOfASearchKeepsEveryFeasiblePointWhateverTheEngine() async throws {
        var tally = (searches: 0, rows: 0, atCutoff: 0, worst: -R.inf)
        for seed in 1...24 {
            let models = [
                ("pure", R.shifted(ReviewStep6.pure(seed), by: 7.25)), ("covers", ReviewTRE02Step7.covers(seed)),
                ("knapsacks", ReviewTRE02Step7.knapsacks(seed)), ("uneven", R.uneven(seed)),
            ]
            for (family, lp) in models {
                for options in DualProofTests.withProofs {
                    let name = "\(family) \(seed), \(options.nodePropagation ? "both" : "alone")"
                    try await Self.check("\(name), dual", lp, Simplex(.dual), options, tally: &tally)
                    try await Self.check("\(name), no cutoff", lp, R.Group.NoCutoffEngine(), options, tally: &tally)
                    if seed <= 8 {
                        try await Self.check("\(name), primal", lp, Simplex(.primal), options, tally: &tally)
                        try await Self.check("\(name), interior point", lp, InteriorPoint(), options, tally: &tally)
                    }
                }
            }
        }
        print("S3-C1| \(tally)")
        #expect(tally.rows > 100, "\(tally)")
    }

    /// The same over the LP relaxation of mixed models: ρ + d·x is at most c·x + c0 at every
    /// point of it, by an LP for each row, and the answer is that of an enumeration of the
    /// integer columns.
    @Test func onMixedModelsEveryRowIsAWeakDualityRow() async throws {
        var (rows, checked, worst) = (0, 0, -R.inf)
        for seed in 1...20 {
            for (family, lp) in [("planted", ReviewTRE02Step7.planted(seed)), ("cycles", ReviewTRE02Step7.mixedCycles(seed))] {
                let best = try await ReviewTRE02Step7.reference(lp)
                for options in DualProofTests.withProofs {
                    guard let found = try? await R.searched(lp, engine: Simplex(.dual), options: options) else { continue }
                    if best < R.inf {
                        #expect(
                            abs(found.summary.incumbent.objective - best) <= 1e-6 + 1.01e-4 * abs(best),
                            "\(family) \(seed): \(found.summary.incumbent.objective), \(best)")
                    }
                    for entry in found.log {
                        rows += 1
                        guard let excess = try await R.excess(entry.row, lp) else { continue }
                        checked += 1
                        worst = max(worst, excess)
                        #expect(excess <= 1e-9, "\(family) \(seed): \(entry.row), \(excess)")
                    }
                }
            }
        }
        print("S3-C2| \(rows) rows, \(checked) checked, worst \(worst)")
        #expect(checked > 20)
    }

    /// With cut rows among the rows of the searched problem (`R6f_with_cuts`): rows that hold
    /// at every integer point and not over the LP. Every kept row keeps every integer point.
    @Test func withCutRowsTheRowsKeepEveryIntegerPoint() async throws {
        var tally = (searches: 0, rows: 0, atCutoff: 0, worst: -R.inf)
        for seed in 1...24 {
            for (family, lp) in [("covers", ReviewTRE02Step7.covers(seed)), ("pure", ReviewStep6.pure(seed))] {
                guard let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty else { continue }
                let cut = ReviewTRE02Step1.withCuts(lp, points: points, seed: UInt64(seed))
                for options in DualProofTests.withProofs {
                    try await Self.check("\(family) \(seed) with cuts", cut, Simplex(.dual), options, tally: &tally)
                }
            }
        }
        print("S3-C3| \(tally)")
        #expect(tally.rows > 10, "\(tally)")
    }

    /// Under an objective step the cutoff lies a step below the incumbent, and an incumbent
    /// may equal a node's bound: the answers are the enumeration's.
    @Test func underAnObjectiveStepTheRowsAndTheAnswerHold() async throws {
        var tally = (searches: 0, rows: 0, atCutoff: 0, worst: -R.inf)
        for seed in 1...24 {
            for (family, lp) in [("covers", ReviewTRE02Step7.covers(seed)), ("knapsacks", ReviewTRE02Step7.knapsacks(seed))] {
                for options in DualProofTests.withProofs {
                    try await Self.check("\(family) \(seed), step 1", lp, Simplex(.dual), options, step: 1, tally: &tally)
                }
            }
        }
        print("S3-C4| \(tally)")
        #expect(tally.rows > 0, "\(tally)")
    }

    /// `R7_strict_box_fails_at_the_cutoff`: a small term leaves at the bound of the problem and
    /// not at the tree's global one, which holds below a cutoff only. min 2x + z + 5e-13·w
    /// with x + z ≥ 1.5, w in [−1e7, 0], and a global bound w ≥ 0.
    @Test func aCutoffRowIsCleanedAtTheProblemsBounds() async throws {
        let lp = NodePropagationTests.problem(
            c: [2, 1, 5e-13], xl: [0, 0, -1e7], xu: [3, 3, 0], integers: [0], rows: [([(0, 1), (1, 1)], 1.5, R.inf)])
        let rig = try await NodePropagationTests.rig(lp, options: SearchOptions(dualProofs: true))
        await rig.tree.tightenGlobal([BoundChange(column: 2, lower: 0, upper: 0)], below: 2)
        await rig.search.keepCutoffProof(
            y: [1], reducedCosts: [], node: 3, changes: [BoundChange(column: 0, lower: 1, upper: 3)], cutoff: 2)
        let row = await rig.tree.proofs(ifNewerThan: 0)?.rows.first
        #expect(row?.columns == [0])
        let x = [0, 1.5, -1e7]
        #expect(IncumbentRule.admits(x, on: lp, feasibility: 1e-7))
        let left = (row?.constant ?? R.inf) + (row?.activity(at: x) ?? R.inf)
        #expect(left <= lp.internalObjective(at: x), "\(left), \(lp.internalObjective(at: x))")
    }

    /// The box of the kept test is that of the LP that was solved, what the propagation
    /// tightened for it included; the row itself does not depend on the box. min w + b/2 with
    /// w ≥ 3b: at b = 1 the propagation gives w ≥ 3, the LP ends there without a multiplier,
    /// and the row is the objective row, which on the node's own box excludes nothing.
    @Test func theKeptTestReadsTheBoundsOfTheLP() async throws {
        let lp = NodePropagationTests.problem(
            c: [1, 0.5], xl: [0, 0], xu: [10, 1], integers: [1], rows: [([(0, 1), (1, -3)], 0, R.inf)])
        let node = [BoundChange(column: 1, lower: 1, upper: 1)]
        let both = SearchOptions(nodePropagation: true, dualProofs: true)
        let cut = try await R.processed(lp, incumbent: 2, changes: node, engine: Simplex(.dual), options: both)
        let solved = try await R.processed(lp, incumbent: 2, changes: node, engine: R.Group.NoCutoffEngine(), options: both)
        for (name, found) in [("cutoff", cut.rows), ("optimal", solved.rows)] {
            #expect(found.count == 1, "\(name): \(found)")
            guard let row = found.first else { continue }
            let own = lp.applying(node)
            #expect(!row.excludes(lower: own.xl, upper: own.xu, cutoff: cut.cutoff), "\(name): the premise, \(row)")
        }
        let tight = node + [BoundChange(column: 0, lower: 3, upper: 10)]
        let tighter = node + [BoundChange(column: 0, lower: 5, upper: 6)]
        let a = try await R.kept(lp, y: [0], changes: tight, cutoff: 2)
        let b = try await R.kept(lp, y: [0], changes: tighter, cutoff: 2)
        #expect(a == b && a.count == 1, "\(a), \(b)")
    }

    /// The kept rule is strict: at a cutoff equal to the node's bound (a gap of 0, an incumbent
    /// of the node's own value) the row has a point in the box and is not kept.
    @Test func atACutoffEqualToTheNodesBoundNoRowIsKept() async throws {
        let row = DualProofRow(columns: [0], coefficients: [1], constant: 1.5, usesCutoff: true, lastActive: 0)
        #expect(!row.excludes(lower: [1, 0], upper: [3, 3], cutoff: 2.5))
        #expect(row.excludes(lower: [1, 0], upper: [3, 3], cutoff: 2.5.nextDown))
        let lp = NodePropagationTests.problem(
            c: [2, 1], xl: [0, 0], xu: [3, 3], integers: [0, 1], rows: [([(0, 1), (1, 1)], 1.5, R.inf)])
        let node = [BoundChange(column: 0, lower: 1, upper: 3)]
        #expect(try await R.kept(lp, y: [1], changes: node, cutoff: 2.5).isEmpty)
        #expect(try await R.kept(lp, y: [1], changes: node, cutoff: 2.4).count == 1)
    }

    /// `excludes` on both kinds of row, with a missing bound and without a cutoff.
    @Test func excludesReadsTheSideOfTheSign() {
        let cutoffRow = DualProofRow(columns: [0, 1], coefficients: [2, -3], constant: 1, usesCutoff: true, lastActive: 0)
        // least 2·1 − 3·2 = −4 on x in [1, 5], y in [0, 2]: excluded for U − 1 < −4.
        #expect(cutoffRow.excludes(lower: [1, 0], upper: [5, 2], cutoff: -3.5))
        #expect(!cutoffRow.excludes(lower: [1, 0], upper: [5, 2], cutoff: -3))
        #expect(!cutoffRow.excludes(lower: [1, 0], upper: [5, 2], cutoff: R.inf))
        #expect(!cutoffRow.excludes(lower: [-R.inf, 0], upper: [5, 2], cutoff: -100))
        #expect(!cutoffRow.excludes(lower: [1, 0], upper: [5, R.inf], cutoff: -100))
        #expect(cutoffRow.excludes(lower: [1, -R.inf], upper: [R.inf, 2], cutoff: -3.5))
        let ray = DualProofTests.row([1, 1], atLeast: 3)
        #expect(ray.excludes(lower: [0, 0], upper: [1, 1.5], cutoff: R.inf))
        #expect(!ray.excludes(lower: [0, 0], upper: [1, 2], cutoff: -100))
    }

    /// Without `dualProofs` the engine is not asked for its duals, and with it once for each
    /// node that ended `.cutoff`. The rows add nothing to the nodes' bounds: `pruned` is the same.
    @Test func withoutTheOptionTheEngineIsNotAskedForItsDuals() async throws {
        for options in [SearchOptions.none, SearchOptions(nodePropagation: true), SearchOptions(dualProofs: true)] {
            let engine = R.Recorder()
            let found = try await R.searched(NodePropagationTests.knapsack(), engine: engine, options: options)
            #expect((engine.log.asks > 0) == options.dualProofs, "\(engine.log.asks)")
            if !options.dualProofs { #expect(found.log.isEmpty && found.summary.proofsAdded == 0) }
        }
        let changes = [DualProofTests.fix(0, 0), DualProofTests.fix(1, 0), DualProofTests.fix(2, 0)]
        let lp = NodePropagationTests.knapsack()
        let on = try await R.processed(
            lp, incumbent: -31, changes: changes, engine: Simplex(.dual), options: SearchOptions(dualProofs: true))
        let off = try await R.processed(lp, incumbent: -31, changes: changes, engine: Simplex(.dual), options: .none)
        #expect(on.rows.count == 1 && off.rows.isEmpty)
        #expect(on.expansion.pruned.bitPattern == off.expansion.pruned.bitPattern)
        #expect(on.expansion.iterations == off.expansion.iterations && on.expansion.children.isEmpty)
    }

    /// The pool's comparison of two cutoff rows: symmetric, on one scale however small the
    /// numbers, and a stronger row is taken beside a weaker one.
    @Test func twoCutoffRowsAreComparedOnOneScale() {
        func row(_ d: [Double], _ rho: Double) -> DualProofRow {
            DualProofRow(
                columns: d.indices.map { Int32($0) }, coefficients: d, constant: rho, usesCutoff: true, lastActive: 0)
        }
        for s in [1e-9, 1e-3, 1, 1e6] {
            let a = row([s, -2 * s], 3 * s)
            for b in [row([2 * s, -4 * s], 6 * s), row([s, -2 * s], 3.001 * s), row([s, -2.001 * s], 3 * s)] {
                #expect(!DualProofPool.equal(a, b) && !DualProofPool.equal(b, a), "\(s): \(b)")
            }
            let near = row([s, -2 * s * (1 + 1e-12)], 3 * s)
            #expect(DualProofPool.equal(a, near) && DualProofPool.equal(near, a) && DualProofPool.equal(a, a))
        }
        var ray = row([1, -2], 3)
        ray.usesCutoff = false
        #expect(!DualProofPool.equal(ray, row([1, -2], 3)))
    }

    /// The theorems the step's file names are these seven, each looked up by hand in
    /// `verification/lean/DualProofs.lean` (2026-12-23), where each is a theorem.
    @Test func theTheoremsTheStepNamesExist() throws {
        let code = try R.source("Sources/ZTronLPBranchAndBound/TreeSearch+CutoffProofs.swift")
        let names = Set(code.matches(of: /`(R[0-9][A-Za-z0-9_]*)`/).map { String($0.1) })
        #expect(names == [
            "R4g_cleaned_row_may_not_close", "R6_weak_duality", "R6c_kept_rule",
            "R6e_reported_reduced_costs_cut_a_point", "R6f_with_cuts", "R7_strict_box_fails_at_the_cutoff",
            "R8_any_subset",
        ])
    }
}
