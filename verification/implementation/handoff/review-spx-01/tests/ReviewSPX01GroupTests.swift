// Review of group SPX-01 (steps SPX-01.1 to SPX-01.7) and, in full, of its last step.
// Reviewer: Fable 5.2 (claude-fable-5-2), 2026-12-22. Report: `report.md` in the group folder
// of the review. Two suites: `ReviewSPX01GroupFindingTests` (one failing test a finding) and
// `ReviewSPX01GroupConfirmationTests` (green; each was red under a mutant of the review).
// Everything before the suites is what they run on: the seeded families, a count of the
// allocator's requests by the frame that made them, a candidate kernel that counts its scans,
// and runs that follow a run ended in the middle.

import Darwin
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// MARK: - The linear programs and the runs
//
// Nothing down to the allocation count uses what the group added: the review ran these
// families and runs on the sources before the group as well, and the literals of the
// confirmation tests that say "before the group" come from there.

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

// Every request to malloc while a window is open, with the stack that made it: the hook of the
// system's allocator (`malloc_logger`), which allocates nothing itself. Other threads of the
// process are counted too: a window is compared with a longer one of the same run, and a
// request is given to the innermost frame of the package's own code.

private typealias ReviewMallocLogger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

nonisolated(unsafe) private var traceFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 28 * 80_000)
nonisolated(unsafe) private var traceLengths = UnsafeMutablePointer<Int32>.allocate(capacity: 80_000)
nonisolated(unsafe) private var traceSizes = UnsafeMutablePointer<Int>.allocate(capacity: 80_000)
nonisolated(unsafe) private var traceCount = 0
nonisolated(unsafe) private var traceRequests = 0
nonisolated(unsafe) private var traceBytes = 0
nonisolated(unsafe) private var traceBusy = false
/// Requests below `traceFloor` bytes are counted and not traced.
nonisolated(unsafe) private var traceSmall = 0
nonisolated(unsafe) private var traceFloor = 256

enum ReviewSPX01GroupAllocations {
    struct Site: Hashable {
        var symbol: String
        var offset: UInt
        var image: String
        var outerSymbol: String
        var outerOffset: UInt
    }
    struct Window {
        var requests = 0
        var bytes = 0
        /// Requests below 256 bytes, which no array of m or n numbers makes.
        var small = 0
        /// Requests by the innermost frame in the package's sources, with their sizes.
        var sites: [Site: [Int]] = [:]
        var lost = 0
    }

    private static func slot() -> UnsafeMutablePointer<ReviewMallocLogger?>? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger")?.assumingMemoryBound(to: ReviewMallocLogger?.self)
    }

    static func open() {
        _ = traceFrames; _ = traceLengths; _ = traceSizes
        var warm = [UnsafeMutableRawPointer?](repeating: nil, count: 4)
        _ = backtrace(&warm, 4)
        traceCount = 0; traceRequests = 0; traceBytes = 0; traceBusy = false; traceSmall = 0
        slot()?.pointee = { type, _, second, third, _, _ in
            // Bit 1: an allocation; with bit 2 a reallocation, whose size is the third argument.
            guard type & 2 != 0, !traceBusy else { return }
            traceBusy = true
            let size = Int(type & 4 != 0 ? third : second)
            traceRequests += 1
            traceBytes += size
            if size < traceFloor {
                traceSmall += 1
            } else if traceCount < 80_000 {
                traceLengths[traceCount] = backtrace(traceFrames + traceCount * 28, 28)
                traceSizes[traceCount] = size
                traceCount += 1
            }
            traceBusy = false
        }
    }

    /// Closes the window. A request belongs to the innermost frame whose symbol is of the
    /// modules `ZTronLPSimplex`, `ZTronLPNumerics` or `ZTronLPCore`, and with it the innermost
    /// frame of the files of the simplex engine (`offset` of the first, `outerOffset` of the
    /// second, both one byte before the return address, for `atos -offset`).
    static func close() -> Window {
        slot()?.pointee = nil
        var window = Window(requests: traceRequests, bytes: traceBytes, small: traceSmall)
        window.lost = traceRequests - traceSmall - traceCount
        var cache: [UnsafeMutableRawPointer: (String, UInt, String)?] = [:]
        func resolve(_ address: UnsafeMutableRawPointer) -> (String, UInt, String)? {
            if let known = cache[address] { return known }
            var info = Dl_info()
            var site: (String, UInt, String)? = nil
            if dladdr(address, &info) != 0, let name = info.dli_sname {
                let symbol = String(cString: name)
                let own = symbol.contains("ZTronLPSimplex") || symbol.contains("ZTronLPNumerics") || symbol.contains("ZTronLPCore")
                if own, !symbol.contains("ZTronLPSimplexTests"), !symbol.contains("ReviewSPX01") {
                    site = (symbol, UInt(bitPattern: address) - UInt(bitPattern: info.dli_fbase) - 1, info.dli_fname.map { String(cString: $0) } ?? "?")
                }
            }
            cache[address] = .some(site)
            return site
        }
        if let wanted = ProcessInfo.processInfo.environment["REVIEW_ALLOC_DUMP"] {
            var shown = 0
            for k in 0..<traceCount where shown < 2 {
                var names: [String] = []
                for f in 0..<Int(traceLengths[k]) {
                    guard let address = traceFrames[k * 28 + f] else { continue }
                    var info = Dl_info()
                    names.append(dladdr(address, &info) != 0 && info.dli_sname != nil ? String(cString: info.dli_sname) : "?")
                }
                if names.contains(where: { $0.contains(wanted) }) {
                    shown += 1
                    print("ALLOCSTACK \(traceSizes[k]) bytes: \(names.prefix(9).map { String($0.prefix(90)) })")
                }
            }
        }
        for k in 0..<traceCount {
            var inner: (String, UInt, String)? = nil
            var engine: (String, UInt, String)? = nil
            for f in 0..<Int(traceLengths[k]) {
                guard let address = traceFrames[k * 28 + f], let site = resolve(address) else { continue }
                if inner == nil { inner = site }
                if site.0.contains("12SimplexEngine") || site.0.contains("ZTronLPSimplex") { engine = site; break }
            }
            let key = Site(
                symbol: inner?.0 ?? "(not in the package)", offset: inner?.1 ?? 0, image: inner?.2 ?? "",
                outerSymbol: engine?.0 ?? "", outerOffset: engine?.1 ?? 0)
            window.sites[key, default: []].append(traceSizes[k])
        }
        return window
    }

    /// m rows of three to five ones over n columns, half of them boxed in [0, 2], sides 1 or
    /// 2 (all of them in the second form), costs near 1 to 3. `covering`: "at least", minimized, so that the all-logical basis
    /// is dual feasible and violates every row (the dual loop; the primal method's phase 1).
    /// Otherwise "at most" with larger sides, maximized: the all-logical basis is feasible
    /// (the primal method's phase 2).
    static func lp(rows m: Int, columns n: Int, covering: Bool) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(m * 1_000 + n))
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m {
            var used: Set<Int> = [i % n]
            let size = rng.integer(in: 3...5)
            while used.count < size { used.insert(rng.integer(in: 0...(n - 1))) }
            for j in used.sorted() { entries.append((i, j, 1)) }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: 1...3)) + 0.001 * rng.uniform() }
        let side = (0..<m).map { _ in Double(rng.integer(in: 1...2)) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: covering ? c : c.map { -$0 }, xl: [Double](repeating: 0, count: n),
            xu: (0..<n).map { $0 % 2 == 0 || !covering ? 2 : .infinity }, rl: covering ? side : [Double](repeating: -.infinity, count: m),
            ru: covering ? [Double](repeating: .infinity, count: m) : side.map { $0 + 3 })
    }

    struct PerPivot {
        var requests: Double
        var bytes: Double
        /// Requests of 256 bytes or more an iteration, and those below.
        var large: Double
        var small: Double
        var lost: Int
        var pivots: Int
        /// Requests a pivot by site, and the size of one.
        var sites: [(site: Site, perPivot: Double, sizes: [Int])]
        var phase1: Int
        var method: Simplex.Method
        var factorizations: [Int]
    }

    /// What `longer − shorter` more iterations of one run ask the allocator for: the run is
    /// made three times from the all-logical basis on one engine (once to let every buffer
    /// grow), with an iteration limit, and the two windows are subtracted.
    static func perPivot(
        _ lp: CompiledLP, _ method: Simplex.Method, shorter: Int = 20, longer: Int = 60, floor: Int = 256,
        context: SolveContext = SolveContext()
    ) async throws -> PerPivot {
        traceFloor = floor
        var engine = Simplex(method, pricing: .devex, factorization: .denseLU, perturbation: .onStall, scaling: .none)
            .makeEngine(for: lp, context: context)
        var gate = WorkGate(deadline: .none)
        _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: longer + 20, gate: &gate)
        var windows: [Window] = []
        var factorizations: [Int] = []
        var last: SimplexOutcome? = nil
        for limit in [shorter, longer] {
            open()
            let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &gate)
            windows.append(close())
            #expect(outcome.iterations == limit, "\(outcome.iterations) iterations for a limit of \(limit), status \(outcome.status)")
            factorizations.append(outcome.refactorizations)
            last = outcome
        }
        let pivots = longer - shorter
        var sites: [(site: Site, perPivot: Double, sizes: [Int])] = []
        for (site, sizes) in windows[1].sites {
            let more = sizes.count - (windows[0].sites[site]?.count ?? 0)
            if more != 0 { sites.append((site, Double(more) / Double(pivots), Array(Set(sizes)).sorted())) }
        }
        sites.sort { $0.perPivot > $1.perPivot }
        return PerPivot(
            requests: Double(windows[1].requests - windows[0].requests) / Double(pivots),
            bytes: Double(windows[1].bytes - windows[0].bytes) / Double(pivots),
            large: Double((windows[1].requests - windows[1].small) - (windows[0].requests - windows[0].small)) / Double(pivots),
            small: Double(windows[1].small - windows[0].small) / Double(pivots), lost: windows[1].lost + windows[0].lost,
            pivots: pivots, sites: sites,
            phase1: last?.phase1Iterations ?? -1, method: last?.finalMethod ?? method, factorizations: factorizations)
    }
}

// MARK: - A run after a run

enum ReviewSPX01GroupState {
    typealias F = ReviewSPX01GroupFamily

    /// How a run is ended before its answer.
    enum Ending: String, CaseIterable, Sendable {
        /// An iteration limit of a third of the iterations of the whole run.
        case earlyLimit
        /// An iteration limit of two thirds.
        case lateLimit
        /// A stop flag raised by the kernel at its scan in the middle (a cancellation).
        case cancellation
        /// Three residual checks in a row made to fail (`faults.failingResidualChecks`).
        case failure
    }

    static func record(_ o: SimplexOutcome, _ engine: inout SimplexEngine) -> F.Record {
        let hash = engine.pivotTraceHash
        engine.pivotTraceHash = 0
        return F.Record(
            status: F.name(o.status), iterations: o.iterations, phase1: o.phase1Iterations, factorizations: o.refactorizations,
            objective: o.objective.bitPattern, point: F.fold(o.x), hash: hash)
    }

    static func engine(_ lp: CompiledLP, kernel: ReviewSPX01GroupScans?) -> SimplexEngine {
        var context = SolveContext()
        if let kernel {
            context.metal = .forced
            context.accelerator = ReviewSPX01GroupKernel(scans: kernel)
        }
        return F.strategy(.primal, scaling: .geometricEquilibration).makeEngine(for: lp, context: context)
    }

    static func gate(_ flag: StopFlag? = nil) -> WorkGate {
        var gate = WorkGate(deadline: .none, checkEvery: 1)
        gate.stopFlag = flag
        return gate
    }

    /// One bound of a column moved to where a branch on the point `x` would put it.
    static func branch(_ lp: CompiledLP, _ x: [Double], _ rng: inout SeededGenerator) -> BoundChange {
        let j = rng.integer(in: 0...(lp.n - 1))
        var (lo, up) = (lp.xl[j], lp.xu[j])
        if rng.chance(0.5) { up = Swift.max(lo, (x[j] - 0.5).rounded(.down)) } else { lo = Swift.min(up, (x[j] + 0.5).rounded(.up)) }
        if lo == -.infinity && up == .infinity { up = x[j].rounded(.down) }
        return BoundChange(column: Int32(j), lower: lo, upper: up)
    }

    struct Tally {
        var compared = 0
        var endedInTheMiddle = 0
        var differing: [String] = []
        var statuses: [String: Int] = [:]
    }

    /// A whole run from the all-logical basis on an engine whose run before it was ended in
    /// the middle, against the same run on a new engine.
    static func coldRunsAfterAnEndedRun(_ family: String, seeds: Range<Int>, _ tally: inout Tally) async throws {
        for seed in seeds {
            let lp = F.lp(family, seed)
            for kernel in [false, true] {
                var fresh = engine(lp, kernel: kernel ? ReviewSPX01GroupScans() : nil)
                var g = gate()
                let whole = try await fresh.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g)
                let expected = record(whole, &fresh)
                for ending in Ending.allCases {
                    if ending == .cancellation, !kernel { continue }
                    if ending == .failure { continue }  // A cold run's first check is at iteration 0.
                    let scans = ReviewSPX01GroupScans(stopAt: Swift.max(2, whole.iterations / 2))
                    var kept = engine(lp, kernel: kernel ? scans : nil)
                    var limit: Int? = nil
                    var g1 = gate(ending == .cancellation ? scans.flag : nil)
                    if ending == .earlyLimit { limit = Swift.max(1, whole.iterations / 3) }
                    if ending == .lateLimit { limit = Swift.max(1, 2 * whole.iterations / 3) }
                    let first = try await kept.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &g1)
                    tally.statuses["\(ending.rawValue) \(F.name(first.status))", default: 0] += 1
                    if first.iterations > 0, first.iterations < whole.iterations { tally.endedInTheMiddle += 1 }
                    _ = record(first, &kept)
                    var g2 = gate()
                    // The kernel of the kept engine has raised its flag; the second run's gate does not hold it.
                    let second = try await kept.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g2)
                    let got = record(second, &kept)
                    tally.compared += 1
                    if got != expected {
                        tally.differing.append("\(family) \(seed) \(kernel ? "kernel" : "plain") after \(ending.rawValue) at \(first.iterations): \(got) against \(expected)")
                    }
                }
                // A dual run ended by a cutoff, then the primal run.
                if case .optimal = whole.status {
                    var kept = engine(lp, kernel: kernel ? ReviewSPX01GroupScans() : nil)
                    var g1 = gate()
                    let cutoff = whole.objective - Swift.max(1e-3, 0.3 * abs(whole.objective))
                    let first = try await kept.run(method: .dual, warmStart: .none, cutoff: cutoff, iterationLimit: nil, gate: &g1)
                    tally.statuses["dual with a cutoff \(F.name(first.status))", default: 0] += 1
                    if first.iterations > 0 { tally.endedInTheMiddle += 1 }
                    _ = record(first, &kept)
                    var g2 = gate()
                    let second = try await kept.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g2)
                    let got = record(second, &kept)
                    tally.compared += 1
                    if got != expected {
                        tally.differing.append("\(family) \(seed) \(kernel ? "kernel" : "plain") after a dual run ended by its cutoff: \(got) against \(expected)")
                    }
                }
            }
        }
    }

    /// A node from the root's basis on an engine whose node before it was ended in the middle,
    /// against the same node on an engine whose node before it ran to its answer. Compared
    /// where both engines had to load the root's basis for the second node (a cold start in
    /// both: the first node moved the basis in both).
    static func nodesAfterAnEndedNode(_ family: String, seeds: Range<Int>, _ tally: inout Tally) async throws {
        for seed in seeds {
            let lp = F.lp(family, seed)
            for kernel in [false, true] {
                var rng = SeededGenerator(seed: UInt64(seed) &* 77 &+ 5)
                let scansA = ReviewSPX01GroupScans()
                var a = engine(lp, kernel: kernel ? scansA : nil)
                var g = gate()
                let root = try await a.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g)
                guard case .optimal = root.status else { continue }
                _ = record(root, &a)
                let rootScans = scansA.scans
                let x = [branch(lp, root.x, &rng)], y = [branch(lp, root.x, &rng)]
                let wholeX = try await a.run(
                    method: .primal, warmStart: .incremental(parent: root.basis, changes: x), cutoff: nil, iterationLimit: 3_000, gate: &g)
                _ = record(wholeX, &a)
                let nodeScans = scansA.scans - rootScans
                let coldA = a.coldStarts
                let afterWhole = try await a.run(
                    method: .primal, warmStart: .incremental(parent: root.basis, changes: y), cutoff: nil, iterationLimit: 3_000, gate: &g)
                let expected = record(afterWhole, &a)
                guard a.coldStarts == coldA + 1 else { continue }
                for ending in [Ending.earlyLimit, .cancellation, .failure] {
                    if ending == .cancellation, !kernel { continue }
                    let scansB = ReviewSPX01GroupScans(stopAt: ending == .cancellation ? rootScans + Swift.max(1, nodeScans / 2) : -1)
                    var b = engine(lp, kernel: kernel ? scansB : nil)
                    var g0 = gate()
                    let rootB = try await b.run(method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &g0)
                    _ = record(rootB, &b)
                    var limit = 3_000
                    if ending == .earlyLimit { limit = Swift.max(1, wholeX.iterations / 2) }
                    if ending == .failure { b.faults.failingResidualChecks = 3 }
                    var g1 = gate(ending == .cancellation ? scansB.flag : nil)
                    let endedX = try await b.run(
                        method: .primal, warmStart: .incremental(parent: root.basis, changes: x), cutoff: nil, iterationLimit: limit, gate: &g1)
                    tally.statuses["\(ending.rawValue) \(F.name(endedX.status))", default: 0] += 1
                    b.faults.failingResidualChecks = 0
                    _ = record(endedX, &b)
                    let coldB = b.coldStarts
                    var g2 = gate()
                    let afterEnded = try await b.run(
                        method: .primal, warmStart: .incremental(parent: root.basis, changes: y), cutoff: nil, iterationLimit: 3_000, gate: &g2)
                    let got = record(afterEnded, &b)
                    guard b.coldStarts == coldB + 1 else { continue }
                    if F.name(endedX.status) != F.name(wholeX.status) || endedX.iterations != wholeX.iterations { tally.endedInTheMiddle += 1 }
                    tally.compared += 1
                    if got != expected {
                        tally.differing.append("\(family) \(seed) \(kernel ? "kernel" : "plain") node after \(ending.rawValue) (\(F.name(endedX.status)) at \(endedX.iterations) of \(wholeX.iterations)): \(got) against \(expected)")
                    }
                }
            }
        }
    }
}

// MARK: - Findings

/// One failing test a finding of the review of group SPX-01 that has no test yet: both are
/// about what two tests of step 7 read. The findings of the six step reviews and of the
/// author keep their own tests (`report.md` lists them).
///
/// The code is right in both; the finding is the test. So neither test here can show the
/// defect on the engine, and neither turns green when the author's test is repaired: each
/// shows, on a stand-in, that what the author's test reads is the same with the thing it
/// names broken. They are the attempt at a red test; the tests that fail under the mutants
/// are in `ReviewSPX01GroupConfirmationTests`. Take a test out when the author's test reads
/// more (a count of the allocator's requests; a digest of what the kernel is handed).
@Suite(.serialized) struct ReviewSPX01GroupFindingTests {
    /// Medium. `DualLoopTests.thePrimalBreakpointBufferIsReused` reads the capacity of
    /// `primalBreakpoints` after 100 iterations, at the end and after a second run, and asks
    /// that it is at least two a row and the same. A buffer that is released and reserved
    /// again at every ratio test has that capacity each time: with the primal loop doing so
    /// (mutant M1, plant 5) the test passes, as do the netlib pin and the whole of
    /// `DualLoopTests`, and the loop asks the allocator for an array at every ratio test of
    /// phase 1 (`ReviewSPX01GroupConfirmationTests.anIterationOfThePrimalLoopAsksForNoArray`
    /// fails there). Here: what the test reads, on a buffer kept and on one made anew.
    @Test func whatTheBreakpointTestReadsTellsABufferThatIsKeptFromOneMadeAnewAtEveryRatioTest() async throws {
        let m = 444  // degen2
        var kept: [PrimalBreakpoint] = []
        kept.reserveCapacity(2 * m)
        kept.removeAll(keepingCapacity: true)
        let readOnTheKeptBuffer = kept.capacity
        // What a loop that does not keep its buffer does at each ratio test.
        var anew: [PrimalBreakpoint] = []
        anew.reserveCapacity(2 * m)
        let readOnTheNewBuffer = anew.capacity
        #expect(
            readOnTheNewBuffer != readOnTheKeptBuffer || readOnTheNewBuffer < 2 * m,
            "capacity \(readOnTheKeptBuffer) on the kept buffer, \(readOnTheNewBuffer) on one made anew: the test passes on both")
    }

    /// Medium. `DualLoopTests.theKernelScanFillsTheEnginesBuffers` ("filled in place at each
    /// scan") reads the sizes of the three scan arrays after a run on share2b and the run's
    /// objective. It passes with the three arrays made anew at every scan (plant 6), with the
    /// eligibility codes written for the nonbasic columns only, so that a column that entered
    /// the basis keeps the code it had (plant 2), and with the costs of phase 2 handed over in
    /// phase 1 (plant 3): the engine looks at every candidate again, so the answer stands,
    /// and the sizes are n in all three. No test of the step reads what the arrays hold
    /// (`theCandidateKernelIsHandedWhatItWasHandedBeforeTheGroup` does, and fails under plants
    /// 2 and 3). Here: what the test reads, on arrays written in place and on arrays made anew
    /// with a stale code in them.
    @Test func whatTheKernelScanTestReadsTellsArraysWrittenInPlaceFromArraysMadeAnewOrLeftStale() async throws {
        let n = 79  // share2b
        var inPlace = [UInt8](repeating: PricingEligibility.none, count: n)
        for j in 0..<n { inPlace[j] = PricingEligibility.increase }
        // Made anew, and the code of column 0, which is basic now, not written.
        var anew = [UInt8](repeating: PricingEligibility.none, count: n)
        for j in 1..<n { anew[j] = PricingEligibility.increase }
        anew[0] = PricingEligibility.decrease
        #expect(inPlace.count != anew.count, "\(inPlace.count) and \(anew.count) entries: the sizes the test reads are the same, and it reads nothing else of the arrays")
    }
}

// MARK: - Confirmations

/// What the review of group SPX-01 found to hold, each as a test that is green on the tree
/// after step 7 and that a mutant of the review turned red (`report.md`, "Mutants").
@Suite(.serialized) struct ReviewSPX01GroupConfirmationTests {
    typealias F = ReviewSPX01GroupFamily
    typealias A = ReviewSPX01GroupAllocations

    static func digest(_ lines: [String]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return h
    }

    /// Row SPX-01.7, "No pricing or ratio-test change". The primal method on 540 seeded LPs
    /// in nine families (degenerate packing and covering rows, transport, boxes, free
    /// columns, equalities that start in phase 1, wide boxes that flip): a whole scaled run,
    /// six starts from a parent's basis on that engine, an unscaled run and a run with the
    /// defaults of `Simplex(.primal)`. 4,584 runs, 88,029 iterations, 45,287 of them in
    /// phase 1. The digest of status, iterations, phase-1 iterations, factorizations, the
    /// bits of the objective and the point of every run is the one of the sources before the
    /// group (`group/tree-base`, the same file of families run there: 0 of 4,584 lines
    /// differ). The digest of the trace hashes is the one of this tree with the primal loop
    /// of kit 6 put back (mutant M1, its check every 50 iterations and its arrays made anew,
    /// each alone and both: 0 of 540 LPs with a run that differs).
    @Test func thePrimalRunsOfTheFamiliesAreToTheBitThoseBeforeTheGroup() async throws {
        var lines: [String] = [], hashes: [String] = []
        var iterations = 0, phase1 = 0
        for name in F.names {
            for seed in 0..<F.seeds {
                let records = try await F.runs(F.lp(name, seed), .primal, seed: seed) { engine in
                    let hash = engine.pivotTraceHash
                    engine.pivotTraceHash = 0
                    return hash
                }
                for (k, r) in records.enumerated() {
                    lines.append(
                        "\(name) \(seed) \(k) \(r.status) i\(r.iterations) p\(r.phase1) f\(r.factorizations) o\(String(r.objective, radix: 16)) x\(String(r.point, radix: 16))")
                    hashes.append(String(r.hash, radix: 16))
                    iterations += r.iterations
                    phase1 += r.phase1
                }
            }
        }
        print("REVIEW SPX-01 group, primal runs: \(lines.count) runs, \(iterations) iterations, \(phase1) in phase 1, digest 0x\(String(Self.digest(lines), radix: 16)), of the hashes 0x\(String(Self.digest(hashes), radix: 16))")
        #expect(lines.count == 4_584 && iterations == 88_029 && phase1 == 45_287, "\(lines.count) runs, \(iterations) iterations, \(phase1) in phase 1")
        #expect(Self.digest(lines) == 0x5039_28bb_3fce_adfc, "status, counts, objective and point: 0x\(String(Self.digest(lines), radix: 16))")
        #expect(Self.digest(hashes) == 0x27e5_4251_496e_d5df, "the pivots: 0x\(String(Self.digest(hashes), radix: 16))")
    }

    /// The other half of "no pricing change": what a candidate kernel is handed. With an
    /// honest kernel forced, on 36 LPs of six families, the digest of every array of every
    /// scan (costs, duals, weights, eligibility codes) and of the runs they price is the one
    /// of the sources before the group, where the three arrays were made anew at each scan
    /// (`group/tree-base`, the same lines). An entry left from an earlier scan or run would
    /// show here: the codes of the columns that are basic are written at every scan, and the
    /// costs are zeros in phase 1.
    @Test func theCandidateKernelIsHandedWhatItWasHandedBeforeTheGroup() async throws {
        let (lines, scans) = try await ReviewSPX01GroupKernelRuns.lines()
        let digest = ReviewSPX01GroupKernelRuns.digest(lines)
        print("REVIEW SPX-01 group, kernel: \(lines.count) LPs, \(scans) scans, digest 0x\(String(digest, radix: 16))")
        #expect(lines.count == 36 && scans > 5_000, "\(lines.count) LPs, \(scans) scans")
        #expect(digest == 0x3102_4977_6d49_3739, "0x\(String(digest, radix: 16))")
    }

    /// The buffers of step 7 hold nothing a later run reads. A whole run of the primal method
    /// from the all-logical basis on an engine whose run before it was ended in the middle
    /// (an iteration limit at a third and at two thirds of the run, a stop flag raised by the
    /// candidate kernel at its scan in the middle, a dual run ended by its cutoff) is the run
    /// of a new engine: status, iterations, phase-1 iterations, factorizations, the bits of
    /// the objective and of the point, the trace hash. With and without a candidate kernel
    /// (the engine's scan arrays are read only with one).
    @Test func aRunOfThePrimalMethodEndedInTheMiddleLeavesNothingForTheNextRun() async throws {
        var tally = ReviewSPX01GroupState.Tally()
        for family in ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport"] {
            try await ReviewSPX01GroupState.coldRunsAfterAnEndedRun(family, seeds: 0..<10, &tally)
        }
        let record: Comment =
            "\(tally.compared) runs after an ended run, \(tally.endedInTheMiddle) of them after one ended in the middle; \(tally.statuses.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }); differing: \(tally.differing.prefix(4))"
        print("REVIEW SPX-01 group, a run after a run: \(record)")
        #expect(tally.differing.isEmpty, record)
        #expect(tally.compared >= 340 && tally.endedInTheMiddle >= 330, record)
        #expect((tally.statuses["cancellation stopped"] ?? 0) >= 45 && (tally.statuses["dual with a cutoff cutoff"] ?? 0) >= 90, record)
    }

    /// The same for an engine that then solves another node: a node from the root's basis
    /// after a node that was ended in the middle (an iteration limit at half of its
    /// iterations, a stop flag at the kernel's scan in the middle, three failing residual
    /// checks, which end the run in a numerical failure) is that node after a node that ran to
    /// its answer. Compared where both engines load the root's basis for the second node.
    @Test func aNodeEndedInTheMiddleLeavesNothingForTheNextNode() async throws {
        var tally = ReviewSPX01GroupState.Tally()
        for family in ["equalities", "wideBoxes", "constructed", "maybeInfeasible", "transport"] {
            try await ReviewSPX01GroupState.nodesAfterAnEndedNode(family, seeds: 0..<10, &tally)
        }
        let record: Comment =
            "\(tally.compared) second nodes, \(tally.endedInTheMiddle) after a node that ended otherwise than the whole one; \(tally.statuses.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }); differing: \(tally.differing.prefix(4))"
        print("REVIEW SPX-01 group, a node after a node: \(record)")
        #expect(tally.differing.isEmpty, record)
        #expect(tally.compared >= 90 && tally.endedInTheMiddle >= 90, record)
        #expect((tally.statuses["failure failure"] ?? 0) >= 30 && (tally.statuses["cancellation stopped"] ?? 0) >= 15, record)
    }

    /// Row SPX-01.7, "every array created inside the iteration loop of the primal method
    /// becomes an engine-owned buffer". Counted with the hook of the system's allocator, on
    /// an LP of 331 rows and 419 columns, as the requests of 256 bytes or more (an array of m
    /// numbers asks for 2,680) that 40 more iterations of one run make, by the frame of the
    /// package that made them: none in phase 1 (60 iterations, each with the long-step ratio
    /// test), none in phase 2, none in either with a candidate kernel scanning (the kernel's
    /// own arrays are the test's, and are not counted). Before the group the same count was
    /// 0.925 an iteration in phase 1 (the breakpoints) and 0.05 in phase 2 (the check every
    /// 50 iterations).
    @Test func anIterationOfThePrimalLoopAsksForNoArray() async throws {
        for (label, covering) in [("phase 1", true), ("phase 2", false)] {
            for kernel in [false, true] {
                var context = SolveContext()
                let scans = ReviewSPX01GroupScans()
                if kernel {
                    context.metal = .forced
                    context.accelerator = ReviewSPX01GroupKernel(scans: scans)
                }
                let r = try await A.perPivot(A.lp(rows: 331, columns: 419, covering: covering), .primal, context: context)
                let own = r.sites.filter { $0.site.symbol != "(not in the package)" }
                let record: Comment =
                    "\(label)\(kernel ? ", kernel (\(scans.scans) scans)" : ""): \(own.map(\.perPivot).reduce(0, +)) requests of 256 bytes or more an iteration from the package over \(r.pivots) iterations (\(r.phase1) of the longer run in phase 1); \(own.prefix(4).map { "\($0.perPivot) of \($0.sizes) at \($0.site.outerSymbol.suffix(60))" })"
                print("REVIEW SPX-01 group, allocations, primal loop, \(record)")
                #expect(own.isEmpty, record)
                #expect(covering ? r.phase1 == 60 : r.phase1 == 0, record)
                #expect(!kernel || scans.scans >= 60, record)
            }
        }
    }

    /// The dual loop after the group, on the same LP: three requests of the bytes of an array
    /// of m numbers an iteration, all three from the update of the dual steepest-edge weights
    /// (`Vec.multiply` twice and `Vec.clip`, `SimplexEngine+Dual.swift` lines 848, 850 and
    /// 852: finding M1 of the review of step 3, open, and as old as the sources before the
    /// group, where the count is the same). This test holds the rest: no other frame of the
    /// package asks for an array.
    @Test func anIterationOfTheDualLoopAsksForNoArrayBesideTheThreeOfItsWeightUpdate() async throws {
        let r = try await A.perPivot(A.lp(rows: 331, columns: 419, covering: true), .dual)
        let own = r.sites.filter { $0.site.symbol != "(not in the package)" }
        let known = own.filter { ($0.site.symbol.contains("3VecO8multiply") || $0.site.symbol.contains("3VecO4clip")) && $0.site.outerSymbol.contains("7runDual") }
        let other = own.filter { !(($0.site.symbol.contains("3VecO8multiply") || $0.site.symbol.contains("3VecO4clip")) && $0.site.outerSymbol.contains("7runDual")) }
        let record: Comment =
            "\(own.map(\.perPivot).reduce(0, +)) requests of 256 bytes or more an iteration over \(r.pivots) iterations, \(known.map(\.perPivot).reduce(0, +)) of them from the weight update; others: \(other.prefix(4).map { "\($0.perPivot) of \($0.sizes) at \($0.site.outerSymbol.suffix(60))" })"
        print("REVIEW SPX-01 group, allocations, dual loop: \(record)")
        #expect(other.isEmpty, record)
        #expect(known.map(\.perPivot).reduce(0, +) <= 3, record)
    }

    /// A second pin, beside the 26 netlib literals of step 2: the sequence of pivots of the
    /// dual method from the all-logical basis on twelve seeded degenerate LPs (packing and
    /// covering rows of ones with costs 1, 2, 3; transport; unit boxes), unscaled, the trace
    /// hash and the iteration count of each. Each of the twelve moves when the order of equal
    /// ratios is the one before SPX-01.1 (a stable sort by the ratio alone, a later candidate
    /// winning the second pass only when strictly larger): with that order put back (mutant
    /// M1, `REVIEW_OLD_ORDER=1`) this test fails on all twelve, and 85 of 300 such sequences
    /// move.
    @Test func theDualSequencesOfTwelveDegenerateLPsArePinned() async throws {
        let pins: [(family: String, seed: Int, hash: UInt64, iterations: Int)] = [
            ("packing", 0, 0x3762_32d3_b1c1_79fb, 18), ("packing", 4, 0x50d9_3c92_ef53_a78b, 19), ("packing", 14, 0x990d_b200_ff83_1039, 17),
            ("cover", 3, 0x6c6d_45ac_49c4_d2f7, 22), ("cover", 6, 0x8cbf_2bb5_52cb_6cab, 24), ("cover", 12, 0xfcd1_d1ba_ad21_6784, 17),
            ("transport", 1, 0xd87e_3082_9338_0af4, 52), ("transport", 2, 0x3fc2_f9e5_9ebb_cbdb, 44), ("transport", 3, 0xe36b_a1e5_3a12_6e70, 46),
            ("unitBoxes", 5, 0x98bd_a125_a895_f5ad, 20), ("unitBoxes", 8, 0x3dd6_eea4_032a_8b2a, 16), ("unitBoxes", 13, 0x2b64_9753_aac1_8118, 16),
        ]
        var gate = WorkGate(deadline: .none)
        var moved: [String] = []
        for pin in pins {
            var engine = F.strategy(.dual, scaling: .none).makeEngine(for: F.lp(pin.family, pin.seed), context: SolveContext())
            let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            if engine.pivotTraceHash != pin.hash || outcome.iterations != pin.iterations {
                moved.append("\(pin.family) \(pin.seed): 0x\(String(engine.pivotTraceHash, radix: 16)) in \(outcome.iterations) iterations")
            }
        }
        #expect(moved.isEmpty, "\(moved.count) of \(pins.count) sequences moved: \(moved)")
    }
}
