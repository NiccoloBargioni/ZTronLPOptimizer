// Review of group SPX-01: the search. Reviewer: Fable 5.2 (claude-fable-5-2), 2026-12-22.
// Report: `report.md` in the group folder of the review. The models and the audited node
// engine first, then the suite `ReviewSPX01GroupSearchConfirmationTests` (green). The review
// found nothing of the group's in the search, so there is no suite of failing tests here.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// MARK: - The models and the searches
//
// Nothing here uses what the group added: the review ran these models and searches on the
// sources before the group as well, and the literals of the tests come from there.

/// 660 seeded small models with an optimum that can be listed: 360 pure integer and healthy,
/// 120 mixed and healthy, 180 ill-conditioned (big-M rows, rows over 8 decades, near-parallel
/// rows).
enum ReviewSPX01GroupSearchModel {
    static let kinds: [(name: String, seeds: Int)] = [
        ("knapsack", 90), ("general", 90), ("packing", 90), ("cover", 90), ("mixed", 60), ("fixedCharge", 60), ("bigM", 60),
        ("rows8", 60), ("parallel", 60),
    ]
    static var all: [(kind: String, seed: Int)] { kinds.flatMap { k in (0..<k.seeds).map { (k.name, $0) } } }

    static func model(_ kind: String, _ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(seed) &* 2_654_435_761 &+ kind.utf8.reduce(UInt64(7)) { ($0 &* 131 &+ UInt64($1)) % 1_000_003 })
        let inf = Double.infinity
        var entries: [(row: Int, col: Int, value: Double)] = []
        switch kind {
        case "knapsack":
            return InstanceGenerator.randomMILP(rows: 3 + seed % 4, columns: 10 + seed % 5, seed: UInt64(seed) + 1, upper: 1)
        case "general":
            return InstanceGenerator.randomMILP(rows: 3 + seed % 3, columns: 7, seed: UInt64(seed) + 500, upper: 3)
        case "mixed":
            return InstanceGenerator.randomMILP(
                rows: 4 + seed % 3, columns: 12, seed: UInt64(seed) + 900, integerFraction: 0.6, upper: 1, integralData: false)
        case "packing", "cover", "rows8", "parallel":
            // Rows of two to four entries over binaries. "rows8": a cover whose rows are scaled
            // over 8 decades. "parallel": a cover with entries 1 to 9 in which every second row
            // is the row before it with each entry raised by up to 1e-8 of itself, so that the
            // second row is implied and the two are parallel to 1e-8.
            let n = 12 + seed % 3
            let m = 12 + rng.integer(in: 0...8)
            var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
            for i in 0..<m {
                var used: Set<Int> = []
                let size = rng.integer(in: 2...4)
                while used.count < size { used.insert(rng.integer(in: 0...(n - 1))) }
                for j in used.sorted() { rows[i][j] = kind == "parallel" ? Double(rng.integer(in: 1...9)) : 1 }
            }
            var side = [Double](repeating: 1, count: m)
            if kind == "parallel" {
                for i in 0..<m { side[i] = Double(rng.integer(in: 3...9)) }
                for i in stride(from: 1, to: m, by: 2) {
                    for j in 0..<n { rows[i][j] = rows[i - 1][j] * (1 + 1e-8 * rng.uniform()) }
                    side[i] = side[i - 1]
                }
                // A row must be coverable.
                for i in 0..<m where rows[i].reduce(0, +) < side[i] { side[i] = (rows[i].reduce(0, +) / 2).rounded(.down) }
            }
            let scale = (0..<m).map { _ in kind == "rows8" ? pow(10, Double(rng.integer(in: -4...4))) : 1 }
            for i in 0..<m { for j in 0..<n where rows[i][j] != 0 { entries.append((i, j, rows[i][j] * scale[i])) } }
            let packing = kind == "packing"
            let c = (0..<n).map { _ in Double(rng.integer(in: 1...9)) }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: packing ? c.map { -$0 } : c, sense: packing ? .maximize : .minimize,
                xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
                rl: (0..<m).map { packing ? -inf : side[$0] * scale[$0] }, ru: (0..<m).map { packing ? scale[$0] : inf },
                integerColumns: (0..<n).map { Int32($0) })
        default:
            // Facilities k (binary z_k, a fixed charge) serve customers j through flows x_kj ≥ 0:
            // Σ_k x_kj ≥ demand_j, Σ_j x_kj ≤ M z_k. "fixedCharge": M is the facility's capacity.
            // "bigM": M is the capacity times 1e2, 1e3 or 1e4, a loose big-M row, and a second
            // row caps the flows at the capacity.
            let facilities = 6 + seed % 2, customers = 3 + seed % 3
            let n = facilities + facilities * customers
            let demand = (0..<customers).map { _ in Double(rng.integer(in: 2...9)) }
            let total = demand.reduce(0, +)
            let capacity = (0..<facilities).map { _ in (total * rng.uniform(in: 0.3...0.7)).rounded(.up) }
            var c = [Double](repeating: 0, count: n), xu = [Double](repeating: inf, count: n)
            var rl: [Double] = [], ru: [Double] = []
            for j in 0..<customers {
                for k in 0..<facilities { entries.append((rl.count, facilities + k * customers + j, 1)) }
                rl.append(demand[j]); ru.append(inf)
            }
            for k in 0..<facilities {
                c[k] = Double(rng.integer(in: 5...40)); xu[k] = 1
                let loose = kind == "bigM" ? pow(10, Double(rng.integer(in: 2...4))) : 1
                for j in 0..<customers {
                    c[facilities + k * customers + j] = rng.uniform(in: 1...6)
                    entries.append((rl.count, facilities + k * customers + j, 1))
                }
                entries.append((rl.count, k, -capacity[k] * loose))
                rl.append(-inf); ru.append(0)
                if kind == "bigM" {
                    for j in 0..<customers { entries.append((rl.count, facilities + k * customers + j, 1)) }
                    rl.append(-inf); ru.append(capacity[k])
                }
            }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: rl.count, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n), xu: xu,
                rl: rl, ru: ru, integerColumns: (0..<facilities).map { Int32($0) })
        }
    }

    // MARK: Ill-conditioned, larger, no listed optimum

    static let hardKinds = ["rows8", "columns8", "both8Parallel", "parallel", "bigM", "degenerate", "nearContradictory"]

    /// A mixed model through a known point that is integral on its integer columns (every
    /// second column, in [0, 6]), with the named defect: rows over 8 decades, continuous
    /// columns over 8 decades, both with every second row parallel to the one before it to
    /// 1e-4 … 1e-9, parallel rows alone, big-M rows (1e4 to 1e6) on binary switches, a
    /// degenerate vertex, pairs of rows 1e-7 apart. 14 to 25 rows. No optimum is listed: the
    /// audited engine looks at every node.
    static func hard(_ kind: String, _ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(seed) &* 7919 &+ UInt64(hardKinds.firstIndex(of: kind) ?? 0) &* 104_729 &+ 31)
        let inf = Double.infinity
        let m = 14 + seed % 12
        let n = m + 6 + seed % 6
        func ten(_ lo: Int, _ hi: Int) -> Double { pow(10, Double(rng.integer(in: lo...hi))) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        for i in 0..<m {
            for j in 0..<n where rng.chance(0.25) { rows[i][j] = rng.uniform(in: 1...20) * (rng.chance(0.25) ? -1 : 1) }
            rows[i][rng.integer(in: 0...(n - 1))] = rng.uniform(in: 5...20)
        }
        if kind == "both8Parallel" || kind == "parallel" || kind == "nearContradictory" {
            let apart = kind == "nearContradictory" ? 0 : pow(10, -Double(4 + seed % 6))
            for i in stride(from: 1, to: m, by: 2) {
                for j in 0..<n { rows[i][j] = rows[i - 1][j] + (rows[i][j] == 0 ? 0 : apart * rows[i][j]) }
            }
        }
        var integer = (0..<n).map { $0 % 2 == 0 }
        var point = (0..<n).map { j in integer[j] ? Double(rng.integer(in: 0...5)) : (rng.chance(0.5) ? 0 : rng.uniform(in: 0...5)) }
        var xu = (0..<n).map { j in integer[j] || rng.chance(0.4) ? 6.0 : inf }
        if kind == "degenerate" { point = point.map { $0 == 0 ? 0 : ($0 > 2.5 ? 6 : 0) }; xu = xu.map { _ in 6.0 } }
        var rl = [Double](repeating: -inf, count: m), ru = [Double](repeating: inf, count: m)
        if kind == "bigM" {
            // Column k of the first third (continuous) is switched by the binary column
            // third + k: x_k ≤ M z, a fixed charge on z.
            let third = n / 3
            for k in 0..<Swift.min(third, m / 2) {
                integer[k] = false; integer[third + k] = true
                if point[k] != point[k].rounded() || point[k] > 0 { point[third + k] = 1 } else { point[third + k] = 0 }
                xu[third + k] = 1; xu[k] = inf
            }
        }
        for i in 0..<m {
            var activity = 0.0
            for j in 0..<n { activity += rows[i][j] * point[j] }
            let u = rng.uniform()
            if kind == "nearContradictory" {
                if i % 2 == 0 { rl[i] = activity } else { ru[i] = activity + 1e-7 * (1 + abs(activity)) }
            } else if u < 0.7 {
                rl[i] = activity - (u < 0.35 || kind == "degenerate" ? 0 : 0.1)
            } else if u < 0.85 {
                rl[i] = activity; ru[i] = activity
            } else {
                ru[i] = activity + (kind == "degenerate" ? 0 : 0.1); rl[i] = activity - 3
            }
        }
        var c = (0..<n).map { _ in rng.uniform(in: 0.1...10) }
        if kind == "bigM" {
            let third = n / 3
            for k in 0..<Swift.min(third, m / 2) {
                let i = m - 1 - k
                rows[i] = [Double](repeating: 0, count: n)
                rows[i][k] = 1
                rows[i][third + k] = -ten(4, 6)
                rl[i] = -inf; ru[i] = 0
                c[third + k] = rng.uniform(in: 1...50)
            }
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        let scaleRows = kind == "rows8" || kind == "both8Parallel"
        let scaleColumns = kind == "columns8" || kind == "both8Parallel"
        let r = (0..<m).map { _ in scaleRows ? ten(-4, 4) : 1 }
        let s = (0..<n).map { j in scaleColumns && !integer[j] ? ten(-4, 4) : 1 }
        for i in 0..<m { for j in 0..<n where rows[i][j] != 0 { entries.append((i, j, rows[i][j] * r[i] * s[j])) } }
        for i in 0..<m { rl[i] *= r[i]; ru[i] *= r[i] }
        for j in 0..<n { c[j] *= s[j]; xu[j] /= s[j] }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n), xu: xu, rl: rl, ru: ru,
            integerColumns: (0..<n).filter { integer[$0] }.map { Int32($0) })
    }

    /// The optimum by listing: every integer point of a pure-integer model, every integer
    /// assignment of a mixed one with its LP solved by `Simplex()`. `nil`: no list or no point.
    static func listed(_ lp: CompiledLP) async throws -> Double? {
        if lp.integerColumns.count == lp.n { return IntegerEnumeration.optimum(of: lp)?.objective }
        return try await IntegerEnumeration.mixedOptimum(of: lp) { try await Simplex().solve($0, context: SolveContext()) }?.objective
    }

    static func name(_ status: SolveStatus) -> String {
        switch status {
        case .optimal: return "optimal"
        case .infeasible: return "infeasible"
        case .unbounded: return "unbounded"
        case .infeasibleOrUnbounded: return "infeasibleOrUnbounded"
        case .feasible(let by): return "feasible(\(by))"
        case .noSolution(let by): return "noSolution(\(by))"
        case .numericalFailure: return "failure"
        }
    }

    struct Result {
        var status: String
        var objective: Double?
        var nodes: Int
        var iterations: Int
        var line: String {
            "\(status) o\(objective.map { String($0.bitPattern, radix: 16) } ?? "-") \(objective.map { "\($0)" } ?? "-") n\(nodes) i\(iterations)"
        }
    }

    /// One deterministic search.
    static func search(_ lp: CompiledLP, _ method: Simplex.Method, cuts: Bool) async throws -> Result {
        let a = try await BranchAndBound(engine: Simplex(method), cuts: cuts ? .default : .none, deterministic: true)
            .solve(lp, context: SolveContext())
        return Result(status: name(a.status), objective: a.objectiveValue, nodes: a.nodesProcessed, iterations: a.lpIterations)
    }
}

/// What the audited engine saw in one search.
final class ReviewSPX01GroupAudit: @unchecked Sendable {
    var nodes = 0
    var cutoffs = 0
    /// Cutoffs of a node whose LP, solved by itself, has an optimum below the cutoff by more
    /// than 1e-6·max(1, |cutoff|).
    var falseCutoffs = 0
    var worstShortfall = 0.0
    var optimal = 0
    /// Optimal node answers that miss a row or a bound of the node's LP by more than 1e-6,
    /// relative; of them, those whose integer columns are all integral (a candidate point).
    var beyond = 0
    var beyondIntegral = 0
    var worstMiss = 0.0
    var limits = 0
    /// Nodes answered infeasible; of them, those whose LP, solved by itself, has a point
    /// within 1e-9 (relative) of every row and bound; of those, the ones whose optimum is
    /// below the cutoff the node was given by more than 1e-6·max(1, |cutoff|), or that had no
    /// cutoff.
    var infeasible = 0
    var falseInfeasible = 0
    var falseInfeasibleBelowCutoff = 0
    var notes: [String] = []
}

struct ReviewSPX01GroupAuditWorker: ~Copyable {
    var engine: SimplexEngine
    let lp: CompiledLP
}

/// `Simplex` as a node engine, every call forwarded unchanged. After each node it looks at the
/// answer: a `.cutoff` is checked against the node's LP solved by itself, without a cutoff, by
/// the primal method from the all-logical basis; an optimal point is measured on the node's LP.
struct ReviewSPX01GroupAuditedSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = ReviewSPX01GroupAuditWorker

    let inner: Simplex
    let audit: ReviewSPX01GroupAudit

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> ReviewSPX01GroupAuditWorker {
        ReviewSPX01GroupAuditWorker(engine: inner.makeWorker(lp: lp, context: context), lp: lp)
    }

    func solveRoot(_ w: inout ReviewSPX01GroupAuditWorker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w.engine, gate: &gate)
    }

    static func relativeMiss(_ lp: CompiledLP, _ x: [Double]) -> Double {
        var activity = [Double](repeating: 0, count: lp.m), largestTerm = [Double](repeating: 0, count: lp.m)
        var worst = 0.0
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p]), term = lp.a.values[p] * x[j]
                activity[i] += term
                largestTerm[i] = Swift.max(largestTerm[i], abs(term))
            }
            worst = Swift.max(worst, (lp.xl[j] - x[j]) / Swift.max(1, abs(lp.xl[j])), (x[j] - lp.xu[j]) / Swift.max(1, abs(lp.xu[j])))
        }
        for i in 0..<lp.m {
            if lp.rl[i] > -.infinity { worst = Swift.max(worst, (lp.rl[i] - activity[i]) / Swift.max(1, largestTerm[i], abs(lp.rl[i]))) }
            if lp.ru[i] < .infinity { worst = Swift.max(worst, (activity[i] - lp.ru[i]) / Swift.max(1, largestTerm[i], abs(lp.ru[i]))) }
        }
        return worst
    }

    func solveNode(
        _ w: inout ReviewSPX01GroupAuditWorker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveNode(
            &w.engine, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        audit.nodes += 1
        var xl = w.lp.xl, xu = w.lp.xu
        for change in changes {
            xl[Int(change.column)] = change.lower
            xu[Int(change.column)] = change.upper
        }
        let node = w.lp.relaxed().withColumnBounds(xl: xl, xu: xu)
        switch result.outcome {
        case .cutoff:
            audit.cutoffs += 1
            guard let cutoff else { break }
            let alone = try await Simplex(.primal).solve(node, context: SolveContext())
            if alone.status == .optimal, let x = alone.primal {
                let shortfall = cutoff - node.internalObjective(at: x)
                if shortfall > 1e-6 * Swift.max(1, abs(cutoff)) {
                    audit.falseCutoffs += 1
                    audit.worstShortfall = Swift.max(audit.worstShortfall, shortfall)
                    audit.notes.append("false cutoff: cutoff \(cutoff), the node's LP alone \(node.internalObjective(at: x)), bound handed over \(result.dualBound.map { "\($0)" } ?? "none")")
                }
            }
        case .optimal(_, let x, _):
            audit.optimal += 1
            let miss = Self.relativeMiss(node, x)
            audit.worstMiss = Swift.max(audit.worstMiss, miss)
            if miss > 1e-6 {
                audit.beyond += 1
                if w.lp.integerColumns.allSatisfy({ abs(x[Int($0)] - x[Int($0)].rounded()) <= 1e-6 }) { audit.beyondIntegral += 1 }
            }
        case .limit:
            audit.limits += 1
        case .infeasible:
            audit.infeasible += 1
            let alone = try await Simplex(.primal).solve(node, context: SolveContext())
            if alone.status == .optimal, let x = alone.primal, Self.relativeMiss(node, x) <= 1e-9 {
                audit.falseInfeasible += 1
                let value = node.internalObjective(at: x)
                if cutoff.map({ $0 - value > 1e-6 * Swift.max(1, abs($0)) }) ?? true {
                    audit.falseInfeasibleBelowCutoff += 1
                    audit.notes.append("false infeasible: the node's LP alone has a point of value \(value) (miss \(Self.relativeMiss(node, x))), cutoff \(cutoff.map { "\($0)" } ?? "none")")
                }
            }
        default:
            break
        }
        return result
    }

    func probe(
        _ w: inout ReviewSPX01GroupAuditWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        try await inner.probe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    func countedProbe(
        _ w: inout ReviewSPX01GroupAuditWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        try await inner.countedProbe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing ReviewSPX01GroupAuditWorker) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker.engine)
    }
}

// MARK: - Confirmations

/// What the review of group SPX-01 found to hold in the search, each green on the tree after
/// step 7. The literals are those of the sources before the group (`group/tree-base`, the
/// same models and searches run there).
@Suite(.serialized) struct ReviewSPX01GroupSearchConfirmationTests {
    typealias M = ReviewSPX01GroupSearchModel

    static func digest(_ lines: [String]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return h
    }

    /// The searches of the 2,640 that do not end optimal: none, re-read on 2026-12-23. There were
    /// ten, before the group and after it, each a numerical failure with the default cuts:
    /// "mixed 22 dual cuts", "mixed 22 primal cuts", "mixed 23 dual cuts", "mixed 23 primal cuts",
    /// "mixed 45 dual cuts", "mixed 45 primal cuts", "mixed 51 dual cuts", "mixed 51 primal cuts",
    /// "fixedCharge 35 dual cuts" and "fixedCharge 47 dual cuts". A leaf whose point the
    /// rule for incumbents refuses is solved once more, whole, since the repair of §13.17 item 75
    /// (c), and that point is admitted: all ten end on the listed optimum
    /// (`SimplexOlderFindingTests.aSmallMixedModelIsSolvedWithTheDefaultCuts`).
    static let knownFailures: Set<String> = []

    /// Before against after, the whole of it: 660 seeded small models (360 pure integer, 120
    /// mixed, 180 with big-M rows, rows over 8 decades or near-parallel rows), each searched
    /// four times, deterministic: dual and primal node engine, cuts off and on. The digest of
    /// status, the bits of the objective and the number of nodes of the 2,640 searches was the
    /// one of the sources before the group: no status, no objective and no node count moved.
    /// The LP iterations were 125,047 where they had been 125,045: two searches with the dual
    /// engine took one iteration more.
    ///
    /// Re-read on 2026-12-23: the ten searches that were `knownFailures` are optimal, for the
    /// reason given there, and the other 2,630 are what they were, bit for bit. The ten take 14
    /// nodes and 134 iterations more.
    @Test func theSearchesOfTheSmallModelsAreThoseBeforeTheGroup() async throws {
        var lines: [String] = []
        var nodes = 0, iterations = 0
        var notOptimal: Set<String> = []
        for (kind, seed) in M.all {
            let lp = M.model(kind, seed)
            for method in [Simplex.Method.dual, .primal] {
                for cuts in [false, true] {
                    let r = try await M.search(lp, method, cuts: cuts)
                    let key = "\(kind) \(seed) \(method) \(cuts ? "cuts" : "nocuts")"
                    lines.append("\(key) \(r.status) o\(r.objective.map { String($0.bitPattern, radix: 16) } ?? "-") n\(r.nodes)")
                    nodes += r.nodes
                    iterations += r.iterations
                    if r.status != "optimal" { notOptimal.insert(key) }
                }
            }
        }
        let record: Comment =
            "\(lines.count) searches, \(nodes) nodes, \(iterations) LP iterations, digest 0x\(String(Self.digest(lines), radix: 16)); not optimal: \(notOptimal.sorted())"
        print("REVIEW SPX-01 group, searches: \(record)")
        // Before the ten searches were repaired: 15,826 nodes, 0x2865_cb53_4d52_75e4, 125,047.
        // Re-read on 2026-12-24 with the repair of the rows that have continuous columns beside
        // their integer columns (§13.17 item 97). Before it: 15,840 nodes, 0x8cf9_0358_1c79_4641,
        // 125,181 iterations (measured once more on the sources of 14:33 UTC that day). Two
        // searches moved, "mixed 58" with the default cuts under either node engine: the root's
        // point leaves a row open by more than an engine's error in its continuous columns, and is
        // completed now where it was refused, so the search ends there, in 1 node and 12 iterations
        // where it took 2 and 27 (28 with the primal engine), on 89.9039883483711 where it was
        // 89.90398837933836, both within the gap of the listed optimum
        // (`MixedRowsRepairTests.aRootPointThatIsCompletedEndsTheSearchOnTheListedOptimum`). Of
        // the 720 searches of the three kinds that have continuous columns (mixed, fixedCharge,
        // bigM), compared line by line, no other moved
        // (`verification/implementation/handoff/run-2026-12-23/rep-mixed-pinned-lines-before.txt`
        // and `-after.txt`), and the sums over all 2,640 moved by what these two did: 2 nodes, 31
        // iterations.
        #expect(lines.count == 2_640 && nodes == 15_838, record)
        #expect(Self.digest(lines) == UInt64(0x4fc9_4300_b9af_bdf7), record)
        #expect(notOptimal == Self.knownFailures, record)
        #expect(iterations == 125_150, record)
    }

    /// The answers are right, not only unchanged: on the first 20 seeds of each kind (180
    /// models, 720 searches) every search that ends optimal ends on the optimum found by
    /// listing the integer points (for a mixed model, by solving the LP of every integer
    /// assignment), within the gap of the search (1e-4 relative), and no model is answered
    /// infeasible. Over all 660 models the count was 2,630 of 2,640 (`report.md`).
    @Test func theSearchesOfTheSmallModelsEndOnTheListedOptimum() async throws {
        var searches = 0, optimal = 0
        var wrong: [String] = []
        for (name, _) in M.kinds {
            for seed in 0..<20 {
                let lp = M.model(name, seed)
                let listed = try await M.listed(lp)
                for method in [Simplex.Method.dual, .primal] {
                    for cuts in [false, true] {
                        let r = try await M.search(lp, method, cuts: cuts)
                        let key = "\(name) \(seed) \(method) \(cuts ? "cuts" : "nocuts")"
                        searches += 1
                        guard r.status == "optimal", let value = r.objective else {
                            if !Self.knownFailures.contains(key) { wrong.append("\(key): \(r.status)") }
                            continue
                        }
                        optimal += 1
                        guard let listed else {
                            wrong.append("\(key): optimal \(value), no point listed")
                            continue
                        }
                        if abs(value - listed) > 1.01e-4 * Swift.max(1, abs(listed)) { wrong.append("\(key): \(value), listed \(listed)") }
                    }
                }
            }
        }
        let record: Comment = "\(searches) searches, \(optimal) optimal; wrong: \(wrong.prefix(6))"
        print("REVIEW SPX-01 group, searches against the listed optimum: \(record)")
        #expect(wrong.isEmpty, record)
        #expect(searches == 720 && optimal >= 715, record)
    }

    /// No node of these searches is cut off wrongly, and no node's answer is off its LP. The
    /// node engine is `Simplex` with every call forwarded; after each node the audit solves
    /// the node's LP by itself (the primal method, no cutoff, a new engine) when the node was
    /// ended by its cutoff, and measures an optimal point on the node's LP. 660 models, dual
    /// and primal node engine, no cuts: 1,058 nodes ended by the cutoff, none with an LP
    /// optimum below the cutoff by more than 1e-6 relative; 9,977 optimal node answers, none
    /// that misses a row or a bound by more than 1e-6 of the row's largest term. The same
    /// counts on the sources before the group.
    @Test func noNodeOfTheSmallModelsIsCutOffBelowItsCutoff() async throws {
        var cutoffs = 0, falseCutoffs = 0, optimal = 0, beyond = 0, nodes = 0
        var notes: [String] = []
        for (kind, seed) in M.all {
            let lp = M.model(kind, seed)
            for method in [Simplex.Method.dual, .primal] {
                let audit = ReviewSPX01GroupAudit()
                _ = try await BranchAndBound(
                    engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(method), audit: audit), deterministic: true
                ).solve(lp, context: SolveContext())
                cutoffs += audit.cutoffs
                falseCutoffs += audit.falseCutoffs
                optimal += audit.optimal
                beyond += audit.beyond
                nodes += audit.nodes
                notes += audit.notes.prefix(2).map { "\(kind) \(seed) \(method): \($0)" }
            }
        }
        let record: Comment =
            "\(nodes) node LPs: \(cutoffs) ended by the cutoff, \(falseCutoffs) of them wrongly; \(optimal) optimal, \(beyond) beyond 1e-6; \(notes.prefix(4))"
        print("REVIEW SPX-01 group, audited searches: \(record)")
        #expect(falseCutoffs == 0 && beyond == 0, record)
        #expect(cutoffs == 1_058 && optimal == 9_977 && nodes == 12_113, record)
    }

    /// Looking for a node cut off wrongly without planting one: larger mixed models with the
    /// defects that make an LP ill-conditioned (rows and columns over 8 decades with rows
    /// parallel to 1e-4 … 1e-9, parallel rows alone, big-M rows of 1e4 to 1e6, pairs of rows
    /// 1e-7 apart), 14 to 25 rows, a limit of 250 nodes, each node audited as above. Here the
    /// first six seeds of four kinds, dual and primal node engine (48 searches): status, the
    /// bits of the objective, nodes and LP iterations of every search are those of the sources
    /// before the group, and so are the audit's counts. Among them are the nodes the audit
    /// calls cut off wrongly (an LP optimum below the cutoff by more than 1e-6 when the node's
    /// LP is solved by itself): they are as many before the group, and every search that has
    /// one ends `.feasible(stoppedBy: .searchExhausted)` or in a numerical failure, never
    /// `.optimal` (`report.md`: 33 of 14,624 cutoffs over all 840 searches, before and after).
    @Test func theLargerIllConditionedSearchesAreThoseBeforeTheGroup() async throws {
        var lines: [String] = []
        var cutoffs = 0, falseCutoffs = 0, nodes = 0, falseInfeasible = 0
        var optimalWithAFalseCutoff: [String] = []
        for kind in ["both8Parallel", "parallel", "bigM", "nearContradictory"] {
            for seed in 0..<6 {
                let lp = M.hard(kind, seed)
                for method in [Simplex.Method.dual, .primal] {
                    let audit = ReviewSPX01GroupAudit()
                    let a = try await BranchAndBound(
                        engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(method), audit: audit), nodeLimit: 250, deterministic: true
                    ).solve(lp, context: SolveContext())
                    lines.append(
                        "\(kind) \(seed) \(method) \(M.name(a.status)) o\(a.objectiveValue.map { String($0.bitPattern, radix: 16) } ?? "-") n\(a.nodesProcessed) i\(a.lpIterations)")
                    cutoffs += audit.cutoffs
                    falseCutoffs += audit.falseCutoffs
                    falseInfeasible += audit.falseInfeasible
                    nodes += audit.nodes
                    if audit.falseCutoffs > 0, a.status == .optimal { optimalWithAFalseCutoff.append("\(kind) \(seed) \(method)") }
                }
            }
        }
        let record: Comment =
            "\(lines.count) searches, \(nodes) node LPs, \(cutoffs) ended by the cutoff, \(falseCutoffs) of them wrongly by the audit, \(falseInfeasible) nodes wrongly infeasible, digest 0x\(String(Self.digest(lines), radix: 16)); optimal with a node cut off wrongly: \(optimalWithAFalseCutoff)"
        print("REVIEW SPX-01 group, larger ill-conditioned searches: \(record)")
        #expect(Self.digest(lines) == 0x66cb_0855_87d2_9cf2, record)
        #expect(cutoffs == 402 && falseCutoffs == 2 && nodes == 2_679 && falseInfeasible == 0, record)
        #expect(optimalWithAFalseCutoff.isEmpty, record)
    }
}
