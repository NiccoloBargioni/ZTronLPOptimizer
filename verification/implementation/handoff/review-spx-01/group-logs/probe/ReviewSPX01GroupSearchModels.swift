import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// The models and the searches of the review of group SPX-01. Nothing the group added is used,
// so that the file compiles on the sources before the group: before against after is this
// file run in both trees.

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

/// Before against after: one line a search, the same in both trees.
@Suite(.serialized) struct ReviewSPX01GroupSearchProbe {
    static var out: String { ProcessInfo.processInfo.environment["REVIEW_OUT"] ?? "/dev/null" }
    static var tag: String { ProcessInfo.processInfo.environment["REVIEW_TAG"] ?? "" }

    /// 660 models, four deterministic searches each: dual and primal node engine, cuts off
    /// and on. With REVIEW_ORACLE=1 the listed optimum is added.
    @Test func everySearch() async throws {
        let oracle = ProcessInfo.processInfo.environment["REVIEW_ORACLE"] == "1"
        var lines: [String] = []
        for (kind, seed) in ReviewSPX01GroupSearchModel.all {
            let lp = ReviewSPX01GroupSearchModel.model(kind, seed)
            for method in [Simplex.Method.dual, .primal] {
                for cuts in [false, true] {
                    let r = try await ReviewSPX01GroupSearchModel.search(lp, method, cuts: cuts)
                    lines.append("\(kind) \(seed) \(method) \(cuts ? "cuts" : "nocuts") \(r.line)")
                }
            }
            if oracle {
                let listed = try await ReviewSPX01GroupSearchModel.listed(lp)
                lines.append("\(kind) \(seed) listed \(listed.map { "\($0)" } ?? "-")")
            }
        }
        try lines.joined(separator: "\n").write(toFile: Self.out + ".search\(Self.tag).txt", atomically: true, encoding: .utf8)
    }

    /// The audited engine on every model, both node engines, no cuts: cutoffs and how many
    /// were false, optimal node answers and how many miss a row beyond 1e-6; and whether the
    /// audited search is the plain one.
    @Test func everyAuditedSearch() async throws {
        var lines: [String] = []
        for (kind, seed) in ReviewSPX01GroupSearchModel.all {
            let lp = ReviewSPX01GroupSearchModel.model(kind, seed)
            for method in [Simplex.Method.dual, .primal] {
                let audit = ReviewSPX01GroupAudit()
                let a = try await BranchAndBound(
                    engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(method), audit: audit), deterministic: true
                ).solve(lp, context: SolveContext())
                lines.append(
                    "\(kind) \(seed) \(method) \(ReviewSPX01GroupSearchModel.name(a.status)) o\(a.objectiveValue.map { String($0.bitPattern, radix: 16) } ?? "-") n\(a.nodesProcessed) i\(a.lpIterations) nodes\(audit.nodes) cutoffs\(audit.cutoffs) false\(audit.falseCutoffs) short\(audit.worstShortfall) optimal\(audit.optimal) beyond\(audit.beyond) beyondIntegral\(audit.beyondIntegral) miss\(audit.worstMiss) limits\(audit.limits)")
                for note in audit.notes.prefix(3) { lines.append("  \(kind) \(seed) \(method) \(note)") }
            }
        }
        try lines.joined(separator: "\n").write(toFile: Self.out + ".audit\(Self.tag).txt", atomically: true, encoding: .utf8)
    }

    /// The larger ill-conditioned models, 40 seeds a kind, a limit of 250 nodes: dual and
    /// primal node engine without cuts and the dual one with the default cuts, each audited.
    /// The incumbent of the answer is measured on the model as given.
    @Test func everyHardAuditedSearch() async throws {
        var lines: [String] = []
        for kind in ReviewSPX01GroupSearchModel.hardKinds {
            for seed in 0..<40 {
                let lp = ReviewSPX01GroupSearchModel.hard(kind, seed)
                for (method, cuts) in [(Simplex.Method.dual, false), (.primal, false), (.dual, true)] {
                    let audit = ReviewSPX01GroupAudit()
                    let a = try await BranchAndBound(
                        engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(method), audit: audit), cuts: cuts ? .default : .none,
                        nodeLimit: 250, deterministic: true
                    ).solve(lp, context: SolveContext())
                    var incumbentMiss = -1.0
                    if let x = a.primal {
                        incumbentMiss = ReviewSPX01GroupAuditedSimplex.relativeMiss(lp.relaxed(), x)
                        for j in lp.integerColumns { incumbentMiss = Swift.max(incumbentMiss, abs(x[Int(j)] - x[Int(j)].rounded())) }
                    }
                    lines.append(
                        "\(kind) \(seed) \(method)\(cuts ? "+cuts" : "") \(ReviewSPX01GroupSearchModel.name(a.status)) o\(a.objectiveValue.map { String($0.bitPattern, radix: 16) } ?? "-") n\(a.nodesProcessed) i\(a.lpIterations) nodes\(audit.nodes) cutoffs\(audit.cutoffs) false\(audit.falseCutoffs) short\(audit.worstShortfall) optimal\(audit.optimal) beyond\(audit.beyond) beyondIntegral\(audit.beyondIntegral) miss\(audit.worstMiss) limits\(audit.limits) infeasible\(audit.infeasible) falseInfeasible\(audit.falseInfeasible) falseInfeasibleBelow\(audit.falseInfeasibleBelowCutoff) incumbent\(incumbentMiss)")
                    for note in audit.notes.prefix(6) { lines.append("  \(kind) \(seed) \(method)\(cuts ? "+cuts" : "") \(note)") }
                }
            }
        }
        try lines.joined(separator: "\n").write(toFile: Self.out + ".hard\(Self.tag).txt", atomically: true, encoding: .utf8)
    }
}
