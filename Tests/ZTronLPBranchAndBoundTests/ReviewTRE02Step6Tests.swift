import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the review of step TRE-02.6 needs: an engine that writes down what the search gives
/// it, and families of small models.
enum ReviewStep6 {
    static let inf = Double.infinity

    /// One infeasible node LP: the bounds it was solved under and the ray the engine reported.
    struct Ray: Sendable {
        var lp: Int
        var changes: [BoundChange]
        var ray: [Double]?
    }

    final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var problems: [CompiledLP] = []
        private var last: [BoundChange] = []
        private var found: [Ray] = []
        func made(_ lp: CompiledLP) { lock.withLock { problems.append(lp) } }
        func solving(_ changes: [BoundChange]) { lock.withLock { last = changes } }
        func asked(_ ray: [Double]?) { lock.withLock { found.append(Ray(lp: problems.count - 1, changes: last, ray: ray)) } }
        var lps: [CompiledLP] { lock.withLock { problems } }
        var rays: [Ray] { lock.withLock { found } }
    }

    /// The dual simplex, with a log of the problems its workers were made for, the bounds of
    /// the last node LP and each ray the search asked for. For one worker.
    struct Recorder: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine
        var method = Simplex.Method.dual
        var inner: Simplex { Simplex(method) }
        let log = Log()

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }
        func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
            log.made(lp)
            return inner.makeWorker(lp: lp, context: context)
        }
        func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w, gate: &gate)
        }
        func solveNode(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            log.solving(changes)
            return try await inner.solveNode(
                &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        }
        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }
        func infeasibilityRay(_ w: borrowing SimplexEngine) -> [Double]? {
            let ray = inner.infeasibilityRay(w)
            log.asked(ray)
            return ray
        }
    }

    static let allCuts = Cuts(gomory: true, knapsackCover: true, mir: true, clique: true)

    /// Pure integer, 7 columns in [0, 2] (2,187 points), four rows with coefficients of 2 to 9:
    /// an equation, a ≥ row and two knapsacks, around a planted point; every fourth model has
    /// an equation that is not planted and can be infeasible.
    static func pure(_ seed: Int) -> CompiledLP {
        let n = 7
        var rng = SeededGenerator(seed: UInt64(61_000 + seed))
        let planted = (0..<n).map { _ in Double(rng.integer(in: 0...2)) }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<4 {
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where i == 0 || rng.chance(0.7) {
                var a = Double(rng.integer(in: 2...9))
                if i == 1 && rng.chance(0.4) { a = -a }
                entries.append((j, a))
                activity += a * planted[j]
            }
            if entries.isEmpty { entries = [(i, 3)]; activity = 3 * planted[i] }
            switch i {
            case 0:
                let b = seed % 4 == 0 ? activity + 1 : activity
                rows.append((entries, b, b))
            case 1: rows.append((entries, activity - Double(rng.integer(in: 0...1)), inf))
            default: rows.append((entries, -inf, activity + Double(rng.integer(in: 0...1))))
            }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: -9...9)) }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 2, count: n),
            integers: (0..<n).map { Int32($0) }, rows: rows)
    }

    /// Mixed: 6 integer columns in [0, 3] and 5 continuous ones, in [0, 4] or, with
    /// `unbounded`, in [0, ∞); fractional data; two equations and three inequalities around a
    /// planted point; nonnegative costs on the continuous columns.
    static func mixed(_ seed: Int, unbounded: Bool) -> CompiledLP {
        let (p, n) = (6, 11)
        var rng = SeededGenerator(seed: UInt64(82_000 + seed))
        let planted = (0..<n).map { $0 < p ? Double(rng.integer(in: 0...3)) : rng.uniform(in: 0...3) }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for i in 0..<5 {
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(j < p ? 0.7 : 0.4) {
                let a = (rng.uniform(in: -5...7) * 100).rounded() / 100
                if a == 0 { continue }
                entries.append((j, a))
                activity += a * planted[j]
            }
            if entries.isEmpty { entries = [(i, 1.5)]; activity = 1.5 * planted[i] }
            switch i {
            case 0, 1: rows.append((entries, activity, activity))
            case 2: rows.append((entries, activity - rng.uniform(in: 0...0.5), inf))
            default: rows.append((entries, -inf, activity + rng.uniform(in: 0...0.5)))
            }
        }
        let c = (0..<n).map { _ in (rng.uniform(in: 0...5) * 10).rounded() / 10 }
        return NodePropagationTests.problem(
            c: c, xl: [Double](repeating: 0, count: n),
            xu: (0..<n).map { $0 < p ? 3 : unbounded ? inf : 4 },
            integers: (0..<p).map { Int32($0) }, rows: rows)
    }

    /// What `keepProof` made of the rays of one recorded search.
    struct Kept: Sendable {
        var feasible: CompiledLP
        var searched: CompiledLP
        var rays = 0
        var none = 0
        var added = 0
        var rejected = 0
        /// Rays that passed the check and whose row `fromRay` or `cleaned` refused.
        var refused = 0
        /// Rays with a multiplier on a cut row.
        var onCuts = 0
        var pool = DualProofPool()
        var seconds = 0.0
        var why: [String: Int] = [:]
        /// A recorded ray that leans on a cut row.
        var first: Ray?
        /// The rows refused for a term on a missing bound, without their small terms, and the
        /// largest of those against the row's largest coefficient.
        var lostRows: [(columns: [Int32], coefficients: [Double], constant: Double, dropped: Double)] = []
    }

    /// Why the row of `y` is refused, or "kept".
    static func why(_ y: [Double], _ lp: CompiledLP) -> String {
        guard let row = DualProofRow.fromRay(y, lp: lp) else { return "fromRay" }
        if row.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n) != nil { return "kept" }
        let largest = row.coefficients.reduce(0) { max($0, abs($1)) }
        if largest == 0 { return "empty" }
        var left: [Double] = []
        for (j, a) in zip(row.columns, row.coefficients) {
            if abs(a) >= 1e-12 * largest { left.append(abs(a)); continue }
            if !(a > 0 ? lp.xu[Int(j)] : lp.xl[Int(j)]).isFinite {
                var size = 0.0
                for p in lp.a.colStart[Int(j)]..<lp.a.colStart[Int(j) + 1] { size += abs(lp.a.values[p] * y[Int(lp.a.rowIndex[p])]) }
                return abs(a) <= 8 * Double.ulpOfOne * size ? "rounding on a missing bound" : "small on a missing bound"
            }
        }
        if left.count > max(50, lp.n / 5) { return "dense" }
        return "span"
    }

    /// The real search of `lp` by `BranchAndBound` with the recorder, then `keepProof` of a
    /// `TreeSearch` over the LP the workers were made for, once for each recorded infeasible node.
    static func run(
        _ lp: CompiledLP, cuts: Cuts, options: SearchOptions, method: Simplex.Method = .dual, nodeLimit: Int? = nil
    ) async throws -> (answer: BranchAndBoundAnalysis<SimplexAnalysis>, kept: Kept?) {
        let engine = Recorder(method: method)
        let answer = try await BranchAndBound(
            engine: engine, cuts: cuts, search: options, nodeLimit: nodeLimit, deterministic: true
        ).solve(lp, context: SolveContext())
        let lps = engine.log.lps
        guard let first = lps.first, let last = lps.last else { return (answer, nil) }
        var kept = Kept(feasible: first, searched: last)
        let rays = engine.log.rays
        kept.rays = rays.count
        if rays.isEmpty { return (answer, kept) }
        let rig = try await NodePropagationTests.rig(last, options: options)
        let started = Deadline.now
        for (k, ray) in rays.enumerated() {
            await rig.search.keepProof(ray: ray.ray, node: k + 1, changes: ray.changes)
        }
        kept.seconds = Double(Deadline.now &- started) / 1e9
        for ray in rays {
            guard let y = ray.ray else { kept.none += 1; continue }
            if y.count == last.m, y[first.m...].contains(where: { $0 != 0 }) {
                kept.onCuts += 1
                if kept.first == nil { kept.first = ray }
            }
            guard y.count == last.m, last.applying(ray.changes).farkasCheck(y).certifies else { continue }
            let reason = why(y, last)
            kept.why[reason, default: 0] += 1
            if reason.hasSuffix("missing bound"), let row = DualProofRow.fromRay(y, lp: last) {
                let largest = row.coefficients.reduce(0) { max($0, abs($1)) }
                let large = row.columns.indices.filter { abs(row.coefficients[$0]) >= 1e-12 * largest }
                let small = row.coefficients.filter { abs($0) < 1e-12 * largest }.reduce(0) { max($0, abs($1)) }
                kept.lostRows.append(
                    (large.map { row.columns[$0] }, large.map { row.coefficients[$0] }, row.constant, small / largest))
            }
            if DualProofRow.fromRay(y, lp: last)?.cleaned(globalLower: last.xl, globalUpper: last.xu, n: last.n) == nil {
                kept.refused += 1
            }
        }
        let summary = await rig.tree.summary()
        (kept.added, kept.rejected) = (summary.proofsAdded, summary.proofRaysRejected)
        kept.pool = await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool()
        return (answer, kept)
    }
}

/// Findings of the review of step TRE-02.6 (2026-12-22), each as a test of what should hold.
/// Every test here fails on the tree as step 6 left it.
@Suite struct ReviewTRE02Step6FindingTests {
    typealias R = ReviewStep6

    /// On a model with a continuous column that has no upper bound, a coefficient of `Aᵀy`
    /// that is zero but for the rounding of `y` stands on a missing bound: `farkasCheck`
    /// passes over it, `cleaned` refuses the whole row for it, and nothing is counted.
    /// What should hold: a ray that passed the check is not lost to such a term.
    @Test func aRayThatPassedTheCheckIsNotLostToARoundingErrorOnAColumnWithoutABound() async throws {
        var (rays, lost, models, dead) = (0, 0, 0, 0)
        var (largest, without, missed) = (0.0, 0, -Double.infinity)
        for seed in 1...150 {
            let (_, found) = try await R.run(
                R.mixed(seed, unbounded: true), cuts: .none, options: SearchOptions(dualProofs: true))
            guard let kept = found, kept.rays > 0 else { continue }
            let refused = (kept.why["rounding on a missing bound"] ?? 0) + (kept.why["small on a missing bound"] ?? 0)
            rays += kept.rays
            lost += refused
            models += 1
            if kept.added == 0 && refused > 0 { dead += 1 }
            for row in kept.lostRows {
                largest = max(largest, row.dropped)
                without += 1
                var c = [Double](repeating: 0, count: kept.searched.n)
                for (j, a) in zip(row.columns, row.coefficients) { c[Int(j)] = a }
                let least = try await Simplex(.dual).solve(kept.searched.withObjective(c).relaxed(), context: SolveContext())
                if let x = least.primal {
                    var activity = 0.0
                    for (j, a) in zip(row.columns, row.coefficients) { activity += a * x[Int(j)] }
                    missed = max(missed, (row.constant - activity) / c.reduce(0) { max($0, abs($1)) })
                }
            }
        }
        print(
            "F1| rays \(rays), lost \(lost), models with a ray \(models), of them without a row for this reason \(dead); "
                + "largest dropped term \(largest) of the row's largest; without those terms \(without) rows miss the LP by at most \(missed)")
        #expect(lost == 0, "\(lost) of \(rays) rays that passed the check left no row")
    }

    /// The comment of `keepProof` names three theorems of `verification/lean/DualProofs.lean`
    /// as the reason why the row is valid and why the tree's global bounds are not used. The
    /// file has none of them (`R3_valid`, `R3b_with_cuts`; `R4e_cutoff_bound_breaks_enumeration`;
    /// `R4g_cleaned_row_may_not_close`), and its `R4d` is about something else, a missing bound.
    @Test func theCommentOfKeepProofNamesTheoremsThatExist() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/TreeSearch.swift"), encoding: .utf8)
        for name in ["R3_with_cuts", "R4d_cutoff_bounds_fail", "R4h_cleaned_may_not_close"] {
            #expect(!text.contains(name), "\(name) is no theorem of DualProofs.lean")
        }
    }

    /// A ray that passed the check and whose row `fromRay` or `cleaned` refuses leaves the
    /// tree's summary as if the engine had reported no ray at all: a search in which every row
    /// is refused looks like one without an infeasible node. Here a row over 51 columns.
    @Test func aRowThatIsRefusedLeavesATraceInTheSummary() async throws {
        let n = 51
        let lp = NodePropagationTests.problem(
            c: [Double](repeating: 1, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), integers: (0..<n).map { Int32($0) },
            rows: [((0..<n).map { ($0, 1.0) }, 1, R.inf)])
        let down = (0..<n).map { BoundChange(column: Int32($0), lower: 0, upper: 0) }
        var seen: [String] = []
        for ray in [[1.0], nil] as [[Double]?] {
            let rig = try await NodePropagationTests.rig(lp, options: SearchOptions(dualProofs: true))
            await rig.search.keepProof(ray: ray, node: 1, changes: down)
            seen.append("\(await rig.tree.summary())")
        }
        #expect(seen[0] != seen[1], "a refused row and no ray give the same summary")
    }
}

/// What the review of step TRE-02.6 checked and found right.
@Suite struct ReviewTRE02Step6ConfirmationTests {
    typealias R = ReviewStep6
    static let on = SearchOptions(dualProofs: true)
    static let both = SearchOptions(nodePropagation: true, dualProofs: true)

    /// 200 pure-integer models with every cut family on: the search ends at the optimum of the
    /// enumeration, and every row that `keepProof` keeps of its infeasible node LPs, over the
    /// LP the search's workers were made for, cut rows included, holds at every feasible point.
    /// Rays that lean on cut rows are among them, and none is rejected for its length.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func withCutRowsEveryRowHoldsAtEveryFeasiblePoint(method: Simplex.Method) async throws {
        var (rays, added, rejected, onCuts, withCuts, shortRejected) = (0, 0, 0, 0, 0, 0)
        for seed in 1...200 {
            let lp = R.pure(seed)
            let (answer, found) = try await R.run(lp, cuts: R.allCuts, options: Self.on, method: method)
            let best = IntegerEnumeration.optimum(of: lp)?.objective
            if let best {
                #expect(answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - best) <= 1e-6, "model \(seed)")
            } else {
                #expect(answer.status == .infeasible, "model \(seed)")
            }
            guard let kept = found else { continue }
            rays += kept.rays
            added += kept.added
            rejected += kept.rejected
            onCuts += kept.onCuts
            if kept.searched.m > kept.feasible.m { withCuts += 1 }
            if !kept.pool.rows.isEmpty {
                for x in IntegerEnumeration.feasiblePoints(of: kept.feasible) ?? [] {
                    for row in kept.pool.rows {
                        #expect(!row.usesCutoff && row.activity(at: x) >= row.constant - 1e-7, "model \(seed): \(row) at \(x)")
                    }
                }
            }
            // The same ray without its entries for the cut rows is of another length: counted.
            if shortRejected == 0, kept.onCuts > 0, let ray = kept.first {
                let rig = try await NodePropagationTests.rig(kept.searched, options: Self.on)
                await rig.search.keepProof(ray: Array((ray.ray ?? []).prefix(kept.feasible.m)), node: 1, changes: ray.changes)
                let summary = await rig.tree.summary()
                #expect(summary.proofRaysRejected == 1 && summary.proofsAdded == 0)
                shortRejected += 1
            }
        }
        print("C1| \(method): rays \(rays) added \(added) rejected \(rejected) on cut rows \(onCuts) models with cuts \(withCuts)")
        #expect(added > 0 && onCuts > 0 && rejected == 0 && withCuts > 100 && shortRejected == 1)
    }

    /// The same without cuts and beside `nodePropagation`, whose bounds enter the node's LP.
    @Test func besideNodePropagationEveryRowHoldsAtEveryFeasiblePoint() async throws {
        for (name, options) in [("dualProofs", Self.on), ("both", Self.both)] {
            var (rays, added, rejected) = (0, 0, 0)
            for seed in 1...200 {
                let lp = R.pure(seed)
                let (answer, found) = try await R.run(lp, cuts: .none, options: options)
                let best = IntegerEnumeration.optimum(of: lp)?.objective
                #expect(best == nil ? answer.status == .infeasible : abs((answer.objectiveValue ?? .nan) - best!) <= 1e-6)
                guard let kept = found else { continue }
                rays += kept.rays
                added += kept.added
                rejected += kept.rejected
                if kept.pool.rows.isEmpty { continue }
                for x in IntegerEnumeration.feasiblePoints(of: kept.feasible) ?? [] {
                    for row in kept.pool.rows { #expect(row.activity(at: x) >= row.constant - 1e-7, "model \(seed)") }
                }
            }
            print("C2| \(name): rays \(rays) added \(added) rejected \(rejected)")
            #expect(added > 0 && rejected == 0)
        }
    }

    /// 300 mixed models: a search with `dualProofs` is the search without it, to the bit of the
    /// objective and the bound and to the node and the iteration, with and without cuts. The kept rows hold at every
    /// point of the LP relaxation (rows of the problem only are behind them).
    @Test func onMixedModelsTheOptionChangesNothingAndTheRowsHold() async throws {
        var (rows, differing) = (0, 0)
        var worst = -Double.infinity
        for unbounded in [false, true] {
            for seed in 1...150 {
                let lp = R.mixed(seed, unbounded: unbounded)
                for cuts in [Cuts.none, R.allCuts] {
                    var seen: [String] = []
                    for options in [SearchOptions.none, Self.on] {
                        let answer = try await BranchAndBound(
                            engine: Simplex(.dual), cuts: cuts, search: options, deterministic: true
                        ).solve(lp, context: SolveContext())
                        seen.append(
                            "\(answer.status) \(String(describing: answer.objectiveValue)) "
                                + "\(String(describing: answer.bound)) \(answer.nodesProcessed) \(answer.lpIterations)")
                    }
                    if seen[0] != seen[1] { differing += 1 }
                }
                let (_, found) = try await R.run(lp, cuts: .none, options: Self.on)
                guard let kept = found else { continue }
                for row in kept.pool.rows {
                    rows += 1
                    var c = [Double](repeating: 0, count: lp.n)
                    for (j, a) in zip(row.columns, row.coefficients) { c[Int(j)] = a }
                    let least = try await Simplex(.dual).solve(kept.searched.withObjective(c).relaxed(), context: SolveContext())
                    guard let x = least.primal else { continue }
                    worst = max(worst, (row.constant - row.activity(at: x)) / c.reduce(0) { max($0, abs($1)) })
                }
            }
        }
        print("C3| rows \(rows), worst miss against the largest coefficient \(worst), differing \(differing)")
        #expect(differing == 0)
        #expect(rows > 100 && worst <= 1e-7)
    }

    /// Two deterministic searches leave the same pool: rows, order, bits, node ids.
    @Test func twoRunsLeaveTheSamePool() async throws {
        var rows = 0
        for seed in 1...30 {
            let first = try await DualProofTests.searched(DualProofTests.model(seed), engine: Simplex(.dual), options: Self.on)
            let second = try await DualProofTests.searched(DualProofTests.model(seed), engine: Simplex(.dual), options: Self.on)
            #expect(first.pool.rows == second.pool.rows && first.pool.version == second.pool.version, "model \(seed)")
            #expect(first.summary.proofsAdded == second.summary.proofsAdded)
            rows += first.pool.rows.count
        }
        #expect(rows > 0)
    }

    /// Three workers on one tree: the optimum, and rows that hold.
    @Test func threeWorkersFeedOnePoolWithValidRows() async throws {
        var rows = 0
        for seed in 1...30 {
            let lp = DualProofTests.model(seed)
            let rig = try await NodePropagationTests.rig(lp, options: Self.on)
            guard case .optimal(let objective, let x, let d) = rig.root.outcome else { continue }
            let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
            let root = Node<Basis>(
                id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
            var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await rig.search.expand(
                node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
                reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
            if let first = await rig.tree.begin(
                root: root, children: expansion.children, iterations: 0, pruned: expansion.pruned)
            { await rig.tree.abandon(first) }
            let search = rig.search
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<3 {
                    group.addTask {
                        var own = search.engine.makeWorker(lp: search.lp, context: search.context)
                        await search.workerLoop(&own, first: nil)
                    }
                }
            }
            let summary = await rig.tree.summary()
            let best = IntegerEnumeration.optimum(of: lp)?.objective ?? .nan
            #expect(DualProofTests.ended(summary) && abs(summary.incumbent.objective - best) <= 1e-6, "model \(seed)")
            let pool = await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool()
            #expect(summary.proofsAdded == pool.rows.count)
            rows += pool.rows.count
            if pool.rows.isEmpty { continue }
            for point in IntegerEnumeration.feasiblePoints(of: lp) ?? [] {
                for row in pool.rows {
                    if row.usesCutoff {
                        // A row of group TRE-03, d·x ≤ U − ρ: it holds at every point with a
                        // value of at most U, so ρ + d·x is at most the point's own value.
                        #expect(row.constant + row.activity(at: point) <= lp.internalObjective(at: point) + 1e-7)
                    } else {
                        #expect(row.activity(at: point) >= row.constant - 1e-7)
                    }
                }
            }
        }
        #expect(rows > 0)
    }

    /// A small term leaves at the bound of the problem, not at the node's and not at the
    /// tree's global bound, which holds below a cutoff only: the row holds at a feasible point
    /// outside both.
    @Test func aRowIsCleanedAtTheProblemsBounds() async throws {
        let lp = NodePropagationTests.problem(
            c: [0, 1], xl: [0, 0], xu: [4, 1e7], integers: [1], rows: [([(0, 1), (1, 5e-13)], 1, R.inf)])
        let feasible = [1 - 5e-6, 1e7]
        #expect(IncumbentRule.admits(feasible, on: lp, feasibility: 1e-9))
        let zero = BoundChange(column: 0, lower: 0, upper: 0)
        for (name, changes, global) in [
            ("the node's bounds", [zero, BoundChange(column: 1, lower: 0, upper: 0)], false), ("the tree's", [zero], true),
        ] {
            let rig = try await NodePropagationTests.rig(lp, options: Self.on)
            if global { await rig.tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 0)], below: 0) }
            await rig.search.keepProof(ray: [1], node: 1, changes: changes)
            let row = await rig.tree.proofs(ifNewerThan: 0)?.rows.first
            #expect(row?.columns == [0])
            #expect((row?.activity(at: feasible) ?? -R.inf) >= (row?.constant ?? R.inf) - 1e-9, "cleaned at \(name)")
        }
    }

    /// The ray is checked under the bounds its LP was solved under, which are tighter than the
    /// node's own after reduced-cost fixing or propagation.
    @Test func theRayIsCheckedUnderTheBoundsOfItsLP() async throws {
        let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: Self.on)
        var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        _ = try await rig.search.solveAndExpand(
            NodePropagationTests.node([]), changes: DualProofTests.up, cut: R.inf, worker: &worker, gate: &gate,
            scratch: &scratch)
        let summary = await rig.tree.summary()
        #expect(summary.proofsAdded == 1 && summary.proofRaysRejected == 0)
    }

    /// `proofsAdded` counts rows the pool took: the same ray twice, and twice the ray, are one.
    /// A ray that fails the check leaves nothing although its row would be valid.
    @Test func whatIsCountedAndWhatIsKept() async throws {
        let rig = try await NodePropagationTests.rig(DualProofTests.cycle(), options: Self.on)
        for ray in [[1.0, 1, 1], [1, 1, 1], [2, 2, 2]] {
            await rig.search.keepProof(ray: ray, node: 1, changes: DualProofTests.up)
        }
        var summary = await rig.tree.summary()
        #expect(summary.proofsAdded == 1 && summary.proofRaysRejected == 0)
        #expect(DualProofRow.fromRay([1, 0, 0], lp: rig.lp) != nil)
        await rig.search.keepProof(ray: [1, 0, 0], node: 2, changes: DualProofTests.up)
        summary = await rig.tree.summary()
        #expect(summary.proofsAdded == 1 && summary.proofRaysRejected == 1)
        #expect(await rig.tree.proofs(ifNewerThan: -1)?.rows.count == 1)
    }

    /// Without `dualProofs` the engine is not asked for a ray.
    @Test func withoutTheOptionTheEngineIsNotAsked() async throws {
        for options in [SearchOptions.none, SearchOptions(nodePropagation: true)] {
            for seed in 1...20 {
                let (_, kept) = try await R.run(R.pure(seed), cuts: .none, options: options)
                #expect(kept?.rays == 0)
            }
        }
    }
}
