import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// The linear programs and the runs of the review of group SPX-01. This file uses nothing the
// group added, so that it compiles on the sources before the group as well: before against
// after is this file run in both trees.

/// 540 seeded healthy LPs in nine families (60 seeds each) and 175 ill-conditioned ones in
/// seven kinds (25 seeds each).
enum ReviewSPX01GroupFamily {
    static let names = [
        "packing", "cover", "transport", "unitBoxes", "constructed", "continuous", "maybeInfeasible", "equalities", "wideBoxes",
    ]
    static let seeds = 60

    static func lp(_ name: String, _ seed: Int) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(seed) &* 1_000_003 &+ name.utf8.reduce(UInt64(0)) { ($0 &* 31 &+ UInt64($1)) % 1_000_000 })
        let inf = Double.infinity
        var entries: [(row: Int, col: Int, value: Double)] = []
        switch name {
        case "packing", "cover", "maybeInfeasible":
            // Rows of two to four ones over boxes [0, 1]; costs 1, 2 or 3 (the families of the
            // review of SPX-01.1, full of equal ratios).
            let m = 24 + rng.integer(in: 0...16)
            let n = 16 + rng.integer(in: 0...20)
            var rl = [Double](repeating: -inf, count: m), ru = [Double](repeating: inf, count: m)
            for i in 0..<m {
                var used: Set<Int> = []
                let size = rng.integer(in: 2...4)
                while used.count < size { used.insert(rng.integer(in: 0...(n - 1))) }
                for j in used.sorted() { entries.append((i, j, 1)) }
                switch name {
                case "packing": ru[i] = 1
                case "cover": rl[i] = 1
                default:
                    let kind = rng.integer(in: 0...5)
                    if kind == 0 { rl[i] = 1; ru[i] = 1 } else if kind < 3 { rl[i] = 1 } else { ru[i] = kind == 3 ? 1 : 2 }
                }
            }
            let sign: Double = name == "packing" ? -1 : 1
            let c = (0..<n).map { _ in sign * Double(rng.integer(in: 1...3)) }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
                xu: [Double](repeating: 1, count: n), rl: rl, ru: ru)
        case "transport":
            let s = 10 + rng.integer(in: 0...4), t = 14 + rng.integer(in: 0...4)
            var supply = [Double](repeating: 0, count: s), demand = [Double](repeating: 0, count: t)
            for _ in 0..<(3 * t) {
                supply[rng.integer(in: 0...(s - 1))] += 1
                demand[rng.integer(in: 0...(t - 1))] += 1
            }
            var c: [Double] = []
            for i in 0..<s { for j in 0..<t {
                entries.append((i, c.count, 1))
                entries.append((s + j, c.count, 1))
                c.append(Double(rng.integer(in: 1...4)))
            } }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: s + t, cols: s * t, entries), c: c, xl: [Double](repeating: 0, count: s * t),
                xu: [Double](repeating: inf, count: s * t), rl: supply.map { _ in -inf } + demand, ru: supply + demand.map { _ in inf })
        case "unitBoxes":
            let m = 24 + rng.integer(in: 0...12), n = 40 + rng.integer(in: 0...20)
            for j in 0..<n { for i in 0..<m where rng.chance(0.08) { entries.append((i, j, rng.chance(0.7) ? 1 : -1)) } }
            let c = (0..<n).map { _ in Double(rng.integer(in: -1...1)) }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n),
                xu: (0..<n).map { _ in Double(rng.integer(in: 1...2)) }, rl: (0..<m).map { _ in rng.chance(0.5) ? 1 : -inf },
                ru: [Double](repeating: 2, count: m))
        case "equalities":
            // Equalities through a known point, a third of the columns free, a third boxed: the
            // all-logical basis is infeasible in every row, so the primal method starts in
            // phase 1, and its long step meets rows with two breakpoints.
            let m = 20 + rng.integer(in: 0...16), n = 44 + rng.integer(in: 0...20)
            var point = [Double](repeating: 0, count: n)
            var xl = [Double](repeating: 0, count: n), xu = [Double](repeating: inf, count: n)
            for j in 0..<n {
                switch j % 3 {
                case 0: xl[j] = -inf; point[j] = Double(rng.integer(in: -4...4))
                case 1: xu[j] = Double(rng.integer(in: 2...6)); point[j] = Double(rng.integer(in: 0...2))
                default: point[j] = rng.chance(0.5) ? 0 : Double(rng.integer(in: 1...5))
                }
            }
            var activity = [Double](repeating: 0, count: m)
            for i in 0..<m {
                for j in 0..<n where rng.chance(0.15) || j == i {
                    let v = Double(rng.integer(in: 1...6)) * (rng.chance(0.3) ? -1 : 1)
                    entries.append((i, j, v))
                    activity[i] += v * point[j]
                }
            }
            var rl = activity, ru = activity
            for i in 0..<m where i % 4 == 3 { rl[i] = activity[i] - 2; ru[i] = activity[i] + 3 }
            // Costs that keep the LP bounded: nonnegative reduced costs at a dual point.
            let y = (0..<m).map { _ in Double(rng.integer(in: -2...2)) }
            var c = [Double](repeating: 0, count: n)
            for e in entries { c[e.col] += e.value * y[e.row] }
            for j in 0..<n where j % 3 != 0 { c[j] += Double(rng.integer(in: 0...3)) }
            return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
        case "wideBoxes":
            // Every column boxed, rows "at most" with room: the primal method flips columns to
            // their other bound without a pivot, in phase 2, and pivots where a row binds.
            let m = 22 + rng.integer(in: 0...14), n = 50 + rng.integer(in: 0...20)
            var rowSum = [Double](repeating: 0, count: m)
            let xu = (0..<n).map { _ in Double(rng.integer(in: 1...4)) }
            for j in 0..<n {
                for i in 0..<m where rng.chance(0.12) {
                    let v = Double(rng.integer(in: 1...9))
                    entries.append((i, j, v))
                    rowSum[i] += v * xu[j]
                }
            }
            let c = (0..<n).map { _ in -Double(rng.integer(in: 0...5)) }
            return CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: [Double](repeating: 0, count: n), xu: xu,
                rl: [Double](repeating: -inf, count: m), ru: rowSum.map { ($0 * (0.3 + 0.6 * rng.uniform())).rounded(.down) + 1 })
        default:
            var options = ConstructedOptions()
            options.density = 0.1
            options.degenerate = name == "constructed"
            options.freeColumns = seed % 2 == 0
            options.rangeRows = true
            return InstanceGenerator.constructedOptimum(
                rows: 24 + seed % 16, columns: 40 + seed % 25, seed: UInt64(seed), options: options).lp
        }
    }

    // MARK: Ill-conditioned

    static let illKinds = ["rows8", "columns8", "both8Parallel", "parallel", "bigM", "degenerate", "nearContradictory"]
    static let illSeeds = 25

    /// An LP through a known point with the named defect: rows over 8 decades, columns over 8
    /// decades, both with every second row parallel to the one before it to 1e-4 … 1e-9,
    /// parallel rows alone, big-M rows, a degenerate vertex, pairs of rows 1e-7 apart.
    static func ill(_ kind: String, _ seed: Int, rows m: Int = 0, columns n0: Int = 0) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(seed) &* 7919 &+ UInt64(illKinds.firstIndex(of: kind) ?? 0) &* 104_729 &+ 11)
        let inf = Double.infinity
        let m = m > 0 ? m : 60 + rng.integer(in: 0...30)
        let n = n0 > 0 ? n0 : m + 20 + rng.integer(in: 0...20)
        func ten(_ lo: Int, _ hi: Int) -> Double { pow(10, Double(rng.integer(in: lo...hi))) }
        var rows = [[Double]](repeating: [Double](repeating: 0, count: n), count: m)
        for i in 0..<m {
            for j in 0..<n where rng.chance(0.2) { rows[i][j] = rng.uniform(in: 1...20) * (rng.chance(0.25) ? -1 : 1) }
            rows[i][rng.integer(in: 0...(n - 1))] = rng.uniform(in: 5...20)
        }
        let parallel = kind == "both8Parallel" || kind == "parallel" || kind == "nearContradictory"
        if parallel {
            let apart = kind == "nearContradictory" ? 0 : pow(10, -Double(4 + seed % 6))
            for i in stride(from: 1, to: m, by: 2) {
                for j in 0..<n { rows[i][j] = rows[i - 1][j] + (rows[i][j] == 0 ? 0 : apart * rows[i][j]) }
            }
        }
        var point = (0..<n).map { _ in rng.chance(0.5) ? 0 : rng.uniform(in: 0...5) }
        var xu = (0..<n).map { _ in rng.chance(0.4) ? 6.0 : inf }
        if kind == "degenerate" { point = point.map { $0 == 0 ? 0 : ($0 > 2.5 ? 6 : 0) }; xu = xu.map { _ in 6.0 } }
        var rl = [Double](repeating: -inf, count: m), ru = [Double](repeating: inf, count: m)
        for i in 0..<m {
            var activity = 0.0
            for j in 0..<n { activity += rows[i][j] * point[j] }
            let u = rng.uniform()
            if kind == "nearContradictory" {
                // a·x ≥ b in one row and a·x ≤ b + 1e-7·(1 + |b|) in the next.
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
        var xl = [Double](repeating: 0, count: n)
        if kind == "bigM" {
            // Column j of the first third is switched by column j + third: x_j ≤ M z_j, z in
            // [0, 1], a fixed charge on z; M is 1e4, 1e5 or 1e6.
            let third = n / 3
            for k in 0..<Swift.min(third, m / 2) {
                let i = m - 1 - k
                rows[i] = [Double](repeating: 0, count: n)
                rows[i][k] = 1
                rows[i][third + k] = -ten(4, 6)
                rl[i] = -inf; ru[i] = 0
                xu[third + k] = 1; xu[k] = inf
                c[third + k] = rng.uniform(in: 1...50)
            }
        }
        var entries: [(row: Int, col: Int, value: Double)] = []
        let scaleRows = kind == "rows8" || kind == "both8Parallel"
        let scaleColumns = kind == "columns8" || kind == "both8Parallel"
        let r = (0..<m).map { _ in scaleRows ? ten(-4, 4) : 1 }
        let s = (0..<n).map { _ in scaleColumns ? ten(-4, 4) : 1 }
        for i in 0..<m { for j in 0..<n where rows[i][j] != 0 { entries.append((i, j, rows[i][j] * r[i] * s[j])) } }
        for i in 0..<m { rl[i] *= r[i]; ru[i] *= r[i] }
        for j in 0..<n { c[j] *= s[j]; xu[j] /= s[j]; xl[j] /= s[j] }
        return CompiledLP(a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    // MARK: Runs

    /// What one run left, to the bit.
    struct Record: Equatable, CustomStringConvertible {
        var status: String
        var iterations: Int
        var phase1: Int
        var factorizations: Int
        var objective: UInt64
        var point: UInt64
        var hash: UInt64
        var description: String {
            "\(status) i\(iterations) p\(phase1) f\(factorizations) o\(String(objective, radix: 16)) x\(String(point, radix: 16)) h\(String(hash, radix: 16))"
        }
    }

    static func fold(_ values: [Double]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for v in values { h = (h ^ v.bitPattern) &* 0x0000_0100_0000_01b3 }
        return h
    }

    static func name(_ status: SimplexOutcome.Status) -> String {
        switch status {
        case .optimal: return "optimal"
        case .infeasible: return "infeasible"
        case .unbounded: return "unbounded"
        case .cutoff: return "cutoff"
        case .iterationLimit: return "limit"
        case .stopped: return "stopped"
        case .numericalFailure: return "failure"
        }
    }

    static func strategy(_ method: Simplex.Method, scaling: ScalingMode) -> Simplex {
        Simplex(method, pricing: .devex, factorization: .denseLU, perturbation: .onStall, scaling: scaling, conclusion: .onKeptFactors)
    }

    /// The runs of one LP with `method`: a whole run on the scaled problem; six starts from a
    /// parent's basis on that engine, each with one more bound of a column moved to where a
    /// branch would put it (the odd ones from the run before, on the factorization the engine
    /// holds, the even ones from the first run's basis, which is loaded), with an iteration
    /// limit and so without the refinement pass, as a node's; a run of the unscaled problem
    /// with an iteration limit; and a whole run with the defaults of `Simplex(method)`.
    /// `hash` reads the engine's trace of pivots and sets it to 0, where there is one.
    static func runs(
        _ lp: CompiledLP, _ method: Simplex.Method, seed: Int, hash: (inout SimplexEngine) -> UInt64 = { _ in 0 },
        context: SolveContext = SolveContext()
    ) async throws -> [Record] {
        var records: [Record] = []
        var rng = SeededGenerator(seed: UInt64(seed) &+ 99)
        func record(_ outcome: SimplexOutcome, _ engine: inout SimplexEngine) {
            records.append(
                Record(
                    status: name(outcome.status), iterations: outcome.iterations, phase1: outcome.phase1Iterations,
                    factorizations: outcome.refactorizations, objective: outcome.objective.bitPattern, point: fold(outcome.x),
                    hash: hash(&engine)))
        }
        var gate = WorkGate(deadline: .none)
        var engine = strategy(method, scaling: .geometricEquilibration).makeEngine(for: lp, context: context)
        let root = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        record(root, &engine)
        if case .optimal = root.status {
            var bounds: [Int32: (Double, Double)] = [:]
            var last = root
            for k in 1...6 {
                let fromLast: Bool
                if case .optimal = last.status { fromLast = k % 2 == 1 } else { fromLast = false }
                let parent = fromLast ? last : root
                if !fromLast { bounds = [:] }
                let j = rng.integer(in: 0...(lp.n - 1))
                var (lo, up) = bounds[Int32(j)] ?? (lp.xl[j], lp.xu[j])
                let v = parent.x[j]
                if rng.chance(0.5) { up = Swift.max(lo, (v - 0.5).rounded(.down)) } else { lo = Swift.min(up, (v + 0.5).rounded(.up)) }
                if lo == -.infinity && up == .infinity { up = v.rounded(.down) }
                bounds[Int32(j)] = (lo, up)
                let changes = bounds.keys.sorted().map { BoundChange(column: $0, lower: bounds[$0]!.0, upper: bounds[$0]!.1) }
                last = try await engine.run(
                    method: method, warmStart: .incremental(parent: parent.basis, changes: changes), cutoff: nil,
                    iterationLimit: 3_000, gate: &gate)
                record(last, &engine)
            }
        }
        var unscaled = strategy(method, scaling: .none).makeEngine(for: lp, context: context)
        record(try await unscaled.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 5_000, gate: &gate), &unscaled)
        var plain = Simplex(method).makeEngine(for: lp, context: context)
        record(try await plain.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate), &plain)
        return records
    }

    /// The largest miss of a row or a bound of `lp` at `x`, relative to the largest of 1, the
    /// row's largest term and the side it is measured against.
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
}

// MARK: - A candidate kernel that counts

/// What the scans of one kernel saw: how many there were, a digest of everything they were
/// handed (costs, duals, weights, eligibility codes, in the order of the scans), and a flag
/// raised at the k-th scan.
final class ReviewSPX01GroupScans: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private var handed: UInt64 = 0xcbf2_9ce4_8422_2325
    private let stopAt: Int
    let flag = StopFlag()

    init(stopAt: Int = -1) { self.stopAt = stopAt }

    func scanned(costs: [Double], duals: [Double], weights: [Double], eligibility: [UInt8]) {
        lock.lock()
        count += 1
        for v in costs { handed = (handed ^ v.bitPattern) &* 0x0000_0100_0000_01b3 }
        for v in duals { handed = (handed ^ v.bitPattern) &* 0x0000_0100_0000_01b3 }
        for v in weights { handed = (handed ^ v.bitPattern) &* 0x0000_0100_0000_01b3 }
        for v in eligibility { handed = (handed ^ UInt64(v)) &* 0x0000_0100_0000_01b3 }
        if count == stopAt { flag.set() }
        lock.unlock()
    }

    var scans: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    var digest: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return handed
    }
}

/// An honest candidate kernel (the candidates of `KernelSeamTests.HonestScanner`, computed in
/// Double) that counts its scans, so that pricing reads the arrays the engine hands over and a
/// run can be cancelled at a scan of its choice.
struct ReviewSPX01GroupKernel: CandidateKernelProvider {
    let scans: ReviewSPX01GroupScans

    struct Scanner: ReducedCostScanning {
        let lp: CompiledLP
        let scans: ReviewSPX01GroupScans

        func scan(costs: [Double], duals: [Double], weights: [Double], eligibility: [UInt8], limit: Int) async -> [Int32]? {
            scans.scanned(costs: costs, duals: duals, weights: weights, eligibility: eligibility)
            var scored: [(Double, Int32)] = []
            for j in 0..<lp.n where eligibility[j] != PricingEligibility.none {
                let d = costs[j] - lp.a.dot(column: j, duals)
                let attractive: Bool
                switch eligibility[j] {
                case PricingEligibility.increase: attractive = d < 0
                case PricingEligibility.decrease: attractive = d > 0
                default: attractive = d != 0
                }
                if attractive { scored.append((d * d / weights[j], Int32(j))) }
            }
            scored.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
            return scored.prefix(limit).map(\.1)
        }
    }

    func reducedCostScanner(for lp: CompiledLP, policy: MetalPolicy) async -> (any ReducedCostScanning)? {
        Scanner(lp: lp, scans: scans)
    }

    func activityEvaluator(for lp: CompiledLP, policy: MetalPolicy) async -> (any BatchedActivityEvaluating)? { nil }
}

/// The primal method with the kernel forced on six families, six seeds each: for every LP
/// the number of scans, the digest of what the kernel was handed, and the runs.
enum ReviewSPX01GroupKernelRuns {
    static let families = ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport", "packing"]

    static func lines() async throws -> (lines: [String], scans: Int) {
        var lines: [String] = []
        var total = 0
        for name in families {
            for seed in 0..<6 {
                let scans = ReviewSPX01GroupScans()
                var context = SolveContext()
                context.metal = .forced
                context.accelerator = ReviewSPX01GroupKernel(scans: scans)
                let records = try await ReviewSPX01GroupFamily.runs(ReviewSPX01GroupFamily.lp(name, seed), .primal, seed: seed, context: context)
                total += scans.scans
                lines.append(
                    "\(name) \(seed) scans \(scans.scans) handed \(String(scans.digest, radix: 16)) "
                        + records.map { "\($0.status) i\($0.iterations) o\(String($0.objective, radix: 16)) x\(String($0.point, radix: 16))" }.joined(separator: " "))
            }
        }
        return (lines, total)
    }

    static func digest(_ lines: [String]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return h
    }
}

/// Before against after: one line a run, the same in both trees but for the trace hash, which
/// the sources before the group do not have (0 there).
@Suite(.serialized) struct ReviewSPX01GroupBeforeAfterProbe {
    static var out: String { ProcessInfo.processInfo.environment["REVIEW_OUT"] ?? "/dev/null" }

    @Test func primalAndDualRunsOfTheHealthyFamilies() async throws {
        var lines: [String] = []
        for method in [Simplex.Method.primal, .dual] {
            for name in ReviewSPX01GroupFamily.names {
                for seed in 0..<ReviewSPX01GroupFamily.seeds {
                    let records = try await ReviewSPX01GroupFamily.runs(ReviewSPX01GroupFamily.lp(name, seed), method, seed: seed)
                    for (k, r) in records.enumerated() { lines.append("\(method) \(name) \(seed) \(k) \(r)") }
                }
            }
        }
        try lines.joined(separator: "\n").write(toFile: Self.out + ".healthy.txt", atomically: true, encoding: .utf8)
    }

    /// The ill-conditioned LPs, a node's kind of run (iteration limit 1,500, no refinement),
    /// scaled and unscaled, both methods; and small ones (2 to 24 rows) with the miss of the
    /// answer on the LP as given.
    @Test func runsOfTheIllConditionedFamilies() async throws {
        var lines: [String] = []
        var gate = WorkGate(deadline: .none)
        for method in [Simplex.Method.primal, .dual] {
            for kind in ReviewSPX01GroupFamily.illKinds {
                for seed in 0..<ReviewSPX01GroupFamily.illSeeds {
                    let lp = ReviewSPX01GroupFamily.ill(kind, seed)
                    for scaling in [ScalingMode.geometricEquilibration, .none] {
                        var engine = ReviewSPX01GroupFamily.strategy(method, scaling: scaling).makeEngine(for: lp, context: SolveContext())
                        let o = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 1_500, gate: &gate)
                        lines.append(
                            "\(method) \(kind) \(seed) \(scaling == .none ? "unscaled" : "scaled") \(ReviewSPX01GroupFamily.name(o.status)) i\(o.iterations) f\(o.refactorizations) o\(String(o.objective.bitPattern, radix: 16)) x\(String(ReviewSPX01GroupFamily.fold(o.x), radix: 16))")
                    }
                }
            }
        }
        try lines.joined(separator: "\n").write(toFile: Self.out + ".ill.txt", atomically: true, encoding: .utf8)
        lines = []
        for method in [Simplex.Method.primal, .dual] {
            for kind in ReviewSPX01GroupFamily.illKinds {
                for seed in 0..<90 {
                    let m = 2 + seed % 23
                    let lp = ReviewSPX01GroupFamily.ill(kind, 1_000 + seed, rows: m, columns: m + 2 + seed % 7)
                    var engine = ReviewSPX01GroupFamily.strategy(method, scaling: .geometricEquilibration).makeEngine(for: lp, context: SolveContext())
                    let o = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 1_200, gate: &gate)
                    var miss = -1.0
                    if case .optimal = o.status { miss = ReviewSPX01GroupFamily.relativeMiss(lp, o.x) }
                    lines.append(
                        "\(method) \(kind) \(seed) m\(m) \(ReviewSPX01GroupFamily.name(o.status)) i\(o.iterations) o\(String(o.objective.bitPattern, radix: 16)) x\(String(ReviewSPX01GroupFamily.fold(o.x), radix: 16)) miss\(miss > 1e-6 ? " BEYOND \(miss)" : "ok")")
                }
            }
        }
        try lines.joined(separator: "\n").write(toFile: Self.out + ".small.txt", atomically: true, encoding: .utf8)
    }

    /// The same run four times in one process, each on a new engine: whether a run depends on
    /// what the process did before it.
    @Test func theSameRunSeveralTimes() async throws {
        var gate = WorkGate(deadline: .none)
        var varying: [String] = []
        var runs = 0
        for method in [Simplex.Method.primal, .dual] {
            for kind in ["degenerate", "bigM", "nearContradictory", "parallel"] {
                for seed in 0..<ReviewSPX01GroupFamily.illSeeds {
                    let lp = ReviewSPX01GroupFamily.ill(kind, seed)
                    for scaling in [ScalingMode.geometricEquilibration, .none] {
                        var seen: [String] = []
                        for _ in 0..<4 {
                            var engine = ReviewSPX01GroupFamily.strategy(method, scaling: scaling).makeEngine(for: lp, context: SolveContext())
                            let o = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: 1_500, gate: &gate)
                            seen.append(
                                "\(ReviewSPX01GroupFamily.name(o.status)) i\(o.iterations) f\(o.refactorizations) o\(String(o.objective.bitPattern, radix: 16)) x\(String(ReviewSPX01GroupFamily.fold(o.x), radix: 16))")
                        }
                        runs += 1
                        if Set(seen).count > 1 { varying.append("VARIES \(method) \(kind) \(seed) \(scaling == .none ? "unscaled" : "scaled"): \(seen)") }
                    }
                }
            }
        }
        for line in varying { print(line) }
        print("SAME-RUN: \(runs) runs made four times, \(varying.count) not the same each time")
    }

    /// What a candidate kernel is handed, and the runs it prices.
    @Test func whatTheKernelIsHanded() async throws {
        let (lines, scans) = try await ReviewSPX01GroupKernelRuns.lines()
        print("KERNEL: \(lines.count) LPs, \(scans) scans, digest 0x\(String(ReviewSPX01GroupKernelRuns.digest(lines), radix: 16))")
        for line in lines.prefix(2) { print("KERNEL \(line.prefix(200))") }
    }
}
