import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the review of the whole group TRE-02 needs (rows TRE-02.1 to TRE-02.8 and the repair
/// pass `rep-tre2`, 2026-12-23): seeded families of its own, an engine that writes down the
/// rays the search asks for, and the references the answers are held against.
enum ReviewTRE02Group {
    typealias Row = (entries: [(Int, Double)], lower: Double, upper: Double)
    static let inf = Double.infinity
    static var off: SearchOptions { SearchOptions.none }
    static var alone: SearchOptions { SearchOptions(dualProofs: true) }
    static var propagation: SearchOptions { SearchOptions(nodePropagation: true) }
    static var both: SearchOptions { SearchOptions(nodePropagation: true, dualProofs: true) }
    static var tight: Gap { Gap(relative: 1e-9, absolute: 1e-9) }
    static var settings: [(name: String, options: SearchOptions)] {
        [("off", off), ("alone", alone), ("propagation", propagation), ("both", both)]
    }

    /// How many models a test runs: `full` in a release build, or in any build with
    /// `TRE02G_FULL` set, and `debug` otherwise.
    static func cases(_ full: Int, debug: Int) -> Int {
        if ProcessInfo.processInfo.environment["TRE02G_FULL"] != nil { return full }
        #if DEBUG
            return debug
        #else
            return full
        #endif
    }

    static func problem(
        c: [Double], sense: ObjectiveSense = .minimize, xl: [Double], xu: [Double], integers: [Int32], rows: [Row]
    ) -> CompiledLP {
        let triplets = rows.enumerated().flatMap { i, row in row.entries.map { (row: i, col: $0.0, value: $0.1) } }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, triplets), c: c, sense: sense, xl: xl, xu: xu,
            rl: rows.map(\.lower), ru: rows.map(\.upper), integerColumns: integers)
    }

    // MARK: Families

    /// Pure integer, 7 columns (11 binaries for kind 7), four or five rows around a planted
    /// point: an equation, a ≥ row, a ≤ row and a ranged row. The kind is `seed % 8`:
    /// 0 plain, columns in [0, 2]; 1 columns with negative lower bounds; 2 every row times a
    /// power of ten from 1e-6 to 1e6; 3 every row times 1e5 (sides of about 1e6); 4 infeasible
    /// (the equation half a unit off its lattice); 5 costs that are not whole (no objective
    /// step); 6 a maximization; 7 eleven binaries and a second equation.
    static func pure(_ seed: Int) -> CompiledLP {
        let kind = seed % 8
        var rng = SeededGenerator(seed: UInt64(910_000 + seed))
        let n = kind == 7 ? 11 : 7
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: kind == 7 ? 1 : 2, count: n)
        if kind == 1 {
            for j in 0..<n {
                xl[j] = Double(rng.integer(in: -3...0))
                xu[j] = xl[j] + Double(rng.integer(in: 1...2))
            }
        }
        let planted = (0..<n).map { Double(rng.integer(in: Int(xl[$0])...Int(xu[$0]))) }
        var rows: [Row] = []
        for i in 0..<(kind == 7 ? 5 : 4) {
            var s = 1.0
            if kind == 2 { s = pow(10, Double(rng.integer(in: -6...6))) }
            if kind == 3 { s = 1e5 }
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where i == 0 || rng.chance(0.65) {
                var a = Double(rng.integer(in: 1...9))
                if rng.chance(kind == 7 ? 0.15 : 0.35) { a = -a }
                entries.append((j, a * s))
                activity += a * planted[j]
            }
            if entries.isEmpty {
                entries = [(i % n, 3 * s)]
                activity = 3 * planted[i % n]
            }
            let below = Double(rng.integer(in: 0...2))
            let above = Double(rng.integer(in: 0...2))
            switch i {
            case 0:
                let b = kind == 4 ? activity + 0.5 : activity
                rows.append((entries, b * s, b * s))
            case 1: rows.append((entries, (activity - below) * s, inf))
            case 2: rows.append((entries, -inf, (activity + above) * s))
            case 3: rows.append((entries, (activity - below) * s, (activity + above) * s))
            default: rows.append((entries, activity * s, activity * s))
            }
        }
        var c = (0..<n).map { _ in Double(rng.integer(in: -9...9)) }
        if kind == 5 { c = c.map { $0 + rng.uniform(in: -0.4...0.4) } }
        return problem(
            c: c, sense: kind == 6 ? .maximize : .minimize, xl: xl, xu: xu, integers: (0..<n).map { Int32($0) },
            rows: rows)
    }

    /// Mixed: five integer columns in [0, 2] and four continuous ones, five rows of
    /// fractional data around a planted point (two equations, three inequalities). The kind
    /// is `seed % 5`, the continuous columns: 0 in [0, 4]; 1 in [0, ∞); 2 two of them free
    /// (cost 0), two in [0, 4]; 3 two in [−5, 0], two in (−∞, 0]; 4 in [0, 4] with every row
    /// times a power of ten from 1e-6 to 1e6.
    static func mixed(_ seed: Int) -> (lp: CompiledLP, planted: [Double]) {
        let kind = seed % 5
        let (p, n) = (5, 9)
        var rng = SeededGenerator(seed: UInt64(920_000 + seed))
        var xl = [Double](repeating: 0, count: n)
        var xu = [Double](repeating: 2, count: n)
        var planted = (0..<p).map { _ in Double(rng.integer(in: 0...2)) }
        var c = (0..<p).map { _ in Double(rng.integer(in: -50...50)) / 10 }
        for j in p..<n {
            switch kind {
            case 1: (xl[j], xu[j]) = (0, inf)
            case 2: (xl[j], xu[j]) = j < p + 2 ? (-inf, inf) : (0, 4)
            case 3: (xl[j], xu[j]) = j < p + 2 ? (-5, 0) : (-inf, 0)
            default: (xl[j], xu[j]) = (0, 4)
            }
            let value = rng.uniform(in: 0...3)
            let cost = Double(rng.integer(in: 0...50)) / 10
            switch kind {
            case 2 where j < p + 2:
                planted.append(value - 1.5)
                c.append(0)
            case 3:
                planted.append(-value)
                c.append(-cost)
            default:
                planted.append(value)
                c.append(cost)
            }
        }
        var rows: [Row] = []
        for i in 0..<5 {
            let s = kind == 4 ? pow(10, Double(rng.integer(in: -6...6))) : 1
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(j < p ? 0.7 : 0.5) {
                let a = (rng.uniform(in: -5...7) * 100).rounded() / 100
                if a == 0 { continue }
                entries.append((j, a * s))
                activity += a * s * planted[j]
            }
            if entries.isEmpty {
                entries = [(i, 1.5 * s)]
                activity = 1.5 * s * planted[i]
            }
            switch i {
            case 0, 1: rows.append((entries, activity, activity))
            case 2: rows.append((entries, activity - rng.uniform(in: 0...0.5) * s, inf))
            default: rows.append((entries, -inf, activity + rng.uniform(in: 0...0.5) * s))
            }
        }
        return (problem(c: c, xl: xl, xu: xu, integers: (0..<p).map { Int32($0) }, rows: rows), planted)
    }

    /// A model on which the package's three judges of a point differ by decades: six binaries
    /// over a cycle of three continuous z, every row times K (1e3, 1e4 or 1e5), and one side
    /// `short` too large, so that a set of binaries that fills the three rows exactly (the
    /// planted set does) misses the cycle by `short`. An engine meets the scaled rows within
    /// its tolerance, which is about 1e-7·K on the rows as given; `IncumbentRule` allows a row
    /// 1e-7; the checker of §13.4 allows 1e-6·max(1, |side|). `short` lies between 1e-6 and
    /// 0.5e-7·K. With `cover` one more row asks for the full weight: no point without the
    /// shortage is left then.
    ///
    /// `exact` is the best value over the sets that need no tolerance (`nil`: none), `loose`
    /// the best when the shortage is read as zero; both by enumeration of the 64 sets in whole
    /// numbers, in the minimization form.
    static func edgeCycle(_ seed: Int) -> (lp: CompiledLP, short: Double, exact: Double?, loose: Double?) {
        var rng = SeededGenerator(seed: UInt64(930_000 + seed))
        let k = 6
        let scale = [1e3, 1e4, 1e5][seed % 3]
        let cover = seed % 2 == 1
        let s = pow(10, rng.uniform(in: -2.5...(-1)))
        let short = pow(10, rng.uniform(in: -6...(log10(0.5e-7 * scale))))
        var set = (0..<k).map { _ in rng.chance(0.5) }
        if !set.contains(true) { set[rng.integer(in: 0...(k - 1))] = true }
        var rows: [Row] = []
        var total = [Int](repeating: 0, count: k)
        var constant = 0
        for i in 0..<3 {
            var entries: [(Int, Double)] = [(k + i, scale), (k + (i + 1) % 3, -scale)]
            var side = 0
            for j in 0..<k where rng.chance(0.5) {
                let a = rng.integer(in: 1...4)
                total[j] += a
                if set[j] { side += a }
                entries.append((j, -scale * s * Double(a)))
            }
            constant += side
            rows.append((entries, -scale * s * Double(side) + (i == 2 ? short : 0), inf))
        }
        if cover {
            let entries = (0..<k).filter { total[$0] > 0 }.map { ($0, Double(total[$0])) }
            if !entries.isEmpty { rows.append((entries, Double(constant), inf)) }
        }
        let cost = (0..<k).map { _ in Double(rng.integer(in: 10...99)) / 10 }
        var exact: Double? = nil
        var loose: Double? = nil
        for mask in 0..<(1 << k) {
            var (weight, value) = (0, 0.0)
            for j in 0..<k where mask >> j & 1 == 1 {
                weight += total[j]
                value -= cost[j]
            }
            if cover && weight < constant { continue }
            if weight <= constant { loose = Swift.min(loose ?? inf, value) }
            if weight < constant { exact = Swift.min(exact ?? inf, value) }
        }
        let lp = problem(
            c: cost.map { -$0 } + [0, 0, 0], xl: [Double](repeating: 0, count: k + 3),
            xu: [Double](repeating: 1, count: k) + [100, 100, 100], integers: (0..<k).map { Int32($0) }, rows: rows)
        return (lp, short, exact, loose)
    }

    /// The same question in whole numbers: six integer columns in [0, 3], weights S·(1…9)
    /// with S from 1e3 to 1e6, a knapsack `w·x ≤ B − δ` whose capacity B the planted point
    /// fills, so that it misses the row by δ (between 3e-10 and 5e-7 of B), a row that counts
    /// the columns, and by `seed % 3` a band `w·x ≥ B − S·k`, a second knapsack, or `w·x ≥ B`
    /// (then no point is left without the shortage).
    static func edgeKnapsack(_ seed: Int) -> (lp: CompiledLP, short: Double, planted: [Double]) {
        var rng = SeededGenerator(seed: UInt64(940_000 + seed))
        let n = 6
        let scale = [1e3, 1e4, 1e5, 1e6][seed % 4]
        let weights = (0..<n).map { _ in scale * Double(rng.integer(in: 1...9)) }
        var planted = (0..<n).map { _ in Double(rng.integer(in: 0...3)) }
        if planted.allSatisfy({ $0 == 0 }) { planted[0] = 2 }
        let capacity = zip(weights, planted).reduce(0) { $0 + $1.0 * $1.1 }
        let short = capacity * pow(10, rng.uniform(in: -9.5...(-6.3)))
        let all = (0..<n).map { ($0, weights[$0]) }
        var rows: [Row] = [(all, -inf, capacity - short)]
        switch seed % 3 {
        case 0: rows.append((all, capacity - scale * Double(rng.integer(in: 1...3)), inf))
        case 1:
            let other = (0..<n).map { ($0, Double(rng.integer(in: 1...9))) }
            let side = other.reduce(0) { $0 + $1.1 * planted[$1.0] }
            rows.append((other, -inf, side + Double(rng.integer(in: 0...2))))
        default: rows.append((all, capacity, inf))
        }
        let count = planted.reduce(0, +)
        rows.append(((0..<n).map { ($0, 1.0) }, count - 1, count + 1))
        let c = (0..<n).map { -(weights[$0] / scale) - Double(rng.integer(in: 0...9)) / 100 }
        return (
            problem(
                c: c, xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n),
                integers: (0..<n).map { Int32($0) }, rows: rows), short, planted
        )
    }

    // MARK: The engine that writes down its rays

    /// The simplex as node engine, the search it gives being the one `Simplex` gives (its own
    /// probes, its own tolerances, which are the defaults), with a log of the problems its
    /// workers were made for, the bounds of the last node LP and every ray the search asked
    /// for. For one worker. With `reports` false it hands the search no ray.
    struct Tap: NodeLPStrategy {
        typealias State = Basis
        typealias Worker = SimplexEngine
        var method = Simplex.Method.dual
        var reports = true
        let log = ReviewStep6.Log()
        var inner: Simplex { Simplex(method) }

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
        func probe(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
        ) async throws -> Double? {
            try await inner.probe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        }
        func countedProbe(
            _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
        ) async throws -> ProbeResult {
            try await inner.countedProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        }
        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker)
        }
        func infeasibilityRay(_ w: borrowing SimplexEngine) -> [Double]? {
            let ray = inner.infeasibilityRay(w)
            log.asked(ray)
            return reports ? ray : nil
        }
    }

    // MARK: Answers

    /// What a search answered, the objective and the bound in the minimization form.
    struct Answer: Sendable {
        var status: String
        var value: Double?
        var bound: Double?
        var point: [Double]?
        var nodes = 0
        var closed = 0
        var iterations = 0
        var taken = 0

        var ended: Bool { status == "optimal" || status == "infeasible" }
        var bits: [UInt64] {
            [
                (value ?? .nan).bitPattern, (bound ?? .nan).bitPattern, UInt64(nodes), UInt64(closed), UInt64(iterations),
            ] + (point ?? []).map(\.bitPattern)
        }
    }

    /// One search. `plain` is the search the group's tests run (most-fractional branching, no
    /// heuristics), without it everything is at its default; the gap is 1e-9 in both.
    static func answer<Engine: NodeLPStrategy>(
        _ lp: CompiledLP, engine: Engine, _ options: SearchOptions, plain: Bool = true, threads: Int? = nil,
        deterministic: Bool = true, cuts: Cuts = .none, presolve: MILPPresolve = .boundsOnly, nodeLimit: Int? = 5_000
    ) async throws -> Answer {
        var context = SolveContext()
        context.threads = threads
        let strategy = plain
            ? BranchAndBound(
                engine: engine, branching: .mostFractional, heuristics: .none, cuts: cuts, presolve: presolve,
                search: options, gap: tight, nodeLimit: nodeLimit, deterministic: deterministic)
            : BranchAndBound(
                engine: engine, cuts: cuts, presolve: presolve, search: options, gap: tight, nodeLimit: nodeLimit,
                deterministic: deterministic)
        let found = try await strategy.solve(lp, context: context)
        let flip: Double = lp.sense == .maximize ? -1 : 1
        return Answer(
            status: "\(found.status)", value: found.objectiveValue.map { flip * $0 }, bound: found.bound.map { flip * $0 },
            point: found.primal, nodes: found.nodesProcessed, closed: found.nodesClosedByPropagation,
            iterations: found.lpIterations, taken: found.defenses.filter { $0.kind == .pointRulesDisagreed }.count)
    }

    /// Whether two answers are one: the same status and, where there is a value, the same to
    /// one part in a million.
    static func agree(_ a: Answer, _ b: Answer) -> Bool {
        guard a.status == b.status else { return false }
        switch (a.value, b.value) {
        case (nil, nil): return true
        case (let x?, let y?): return abs(x - y) <= 1e-6 * Swift.max(1, abs(x), abs(y))
        default: return false
        }
    }

    // MARK: The pool of a search, made again from its rays

    /// What `TreeSearch.keepProof` makes of the rays a search asked its engine for: the pool
    /// itself cannot be read through `BranchAndBound.solve`.
    struct Replay: Sendable {
        var searched: CompiledLP
        var pool = DualProofPool()
        var rays = 0
        var none = 0
        var rejected = 0
        var refused = 0
        var refusedForAMissingBound = 0
        var duplicate = 0
        var added = 0
    }

    static func replay(_ tap: Tap, _ options: SearchOptions) async -> Replay? {
        let lps = tap.log.lps
        guard let last = lps.last else { return nil }
        var out = Replay(searched: last)
        let rays = tap.log.rays.filter { $0.lp == lps.count - 1 }
        out.rays = rays.count
        if rays.isEmpty { return out }
        guard let rig = try? await NodePropagationTests.rig(last, engine: Simplex(tap.method), options: options) else {
            return nil
        }
        for (k, ray) in rays.enumerated() {
            guard let y = ray.ray else {
                out.none += 1
                continue
            }
            let before = await rig.tree.summary()
            await rig.search.keepProof(ray: y, node: k + 1, changes: ray.changes)
            let after = await rig.tree.summary()
            if after.proofRaysRejected > before.proofRaysRejected {
                out.rejected += 1
            } else if after.proofsAdded > before.proofsAdded {
                out.added += 1
            } else if DualProofRow.fromRay(y, lp: last)?.cleaned(globalLower: last.xl, globalUpper: last.xu, n: last.n) != nil {
                out.duplicate += 1
            } else {
                out.refused += 1
                if ReviewStep6.why(y, last).hasSuffix("missing bound") { out.refusedForAMissingBound += 1 }
            }
        }
        out.pool = await rig.tree.proofs(ifNewerThan: -1) ?? DualProofPool()
        return out
    }

    /// Of `points`, those `IncumbentRule` admits on `lp`; and of these, how many some row of
    /// `rows` shuts out: `tightenExtra` answers false on the box that holds the point alone,
    /// as the pass over the pool would at a leaf.
    static func shutOut(_ rows: [DualProofRow], _ points: [[Double]], on lp: CompiledLP) -> (admitted: Int, lost: Int) {
        var propagator = LinearPropagator(lp, tolerances: .default)
        _ = propagator.propagate(workLimit: -1)
        var (admitted, lost) = (0, 0)
        for x in points where IncumbentRule.admits(x, on: lp, feasibility: 1e-7) {
            let mark = propagator.mark()
            for j in 0..<lp.n { propagator.setBounds(column: j, lower: x[j], upper: x[j]) }
            if case .infeasible = propagator.propagate(workLimit: -1) {
                // A continuous value outside its bound by more than the propagator lets stand.
                propagator.undo(to: mark)
                continue
            }
            admitted += 1
            for row in rows {
                let holds = propagator.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
                if !holds {
                    lost += 1
                    break
                }
            }
            propagator.undo(to: mark)
        }
        return (admitted, lost)
    }

    /// The largest amount by which a row of `rows` is missed at a point of `points`, in units
    /// of 1 + |constant| of the row; −∞ without a row or a point.
    static func worstMiss(_ rows: [DualProofRow], _ points: [[Double]]) -> Double {
        var worst = -inf
        for row in rows {
            for x in points { worst = Swift.max(worst, (row.constant - row.activity(at: x)) / (1 + abs(row.constant))) }
        }
        return worst
    }

    /// The assignments of the integer columns of a small mixed model, an LP for each: the best
    /// value (minimization form; `nil` when no assignment has a point) and the optimal point
    /// of each assignment that has one.
    static func reference(_ lp: CompiledLP) async throws -> (best: Double?, points: [[Double]]) {
        let ints = lp.integerColumns.map { Int($0) }
        var best: Double? = nil
        var points: [[Double]] = []
        var value = ints.map { lp.xl[$0] }
        while true {
            let fixed = lp.applying(zip(ints, value).map { BoundChange(column: Int32($0), lower: $1, upper: $1) })
            let found = try await Simplex(.dual).solve(fixed.relaxed(), context: SolveContext())
            if found.status == .optimal, let x = found.primal {
                var point = x
                for (j, v) in zip(ints, value) { point[j] = v }
                best = Swift.min(best ?? inf, lp.internalObjective(at: point))
                points.append(point)
            }
            var k = 0
            while k < ints.count {
                value[k] += 1
                if value[k] <= lp.xu[ints[k]] { break }
                value[k] = lp.xl[ints[k]]
                k += 1
            }
            if k == ints.count { return (best, points) }
        }
    }

    /// What `dualProofs` does to the answers of the `edgeCycle` family: each model searched in
    /// two settings that differ by the option, plain and default search.
    struct EdgeOutcome: Sendable {
        var pairs = 0
        var changed = 0
        var kinds: [String: Int] = [:]
        var lostPoint: [String] = []
        var worse: [String] = []
        var differ: [String] = []
    }

    static func edgeCycles(method: Simplex.Method, with: SearchOptions, without: SearchOptions) async throws -> EdgeOutcome {
        var out = EdgeOutcome()
        for seed in 0..<cases(300, debug: 100) {
            let model = edgeCycle(seed)
            func kind(_ found: Answer) -> String {
                guard found.status == "optimal", let value = found.value else { return found.status.prefix(12).description }
                if let exact = model.exact, abs(value - exact) <= 1e-6 { return "exact" }
                if let loose = model.loose, abs(value - loose) <= 1e-6 { return "loose" }
                return "other"
            }
            for plain in [true, false] {
                let b = try await answer(model.lp, engine: Simplex(method), without, plain: plain)
                let a = try await answer(model.lp, engine: Simplex(method), with, plain: plain)
                out.pairs += 1
                out.kinds["\(kind(b)) -> \(kind(a))", default: 0] += 1
                if kind(a) != kind(b) { out.changed += 1 }
                let label = "cycle \(seed), \(plain ? "most fractional, no heuristics" : "default search"), short \(model.short): without "
                    + "\(b.status.prefix(44)) \(b.value ?? .nan) (taken by the final check's rule \(b.taken)), with \(a.status.prefix(44)) "
                    + "\(a.value ?? .nan); "
                    + "exact \(model.exact ?? .nan), loose \(model.loose ?? .nan)"
                if !agree(a, b) { out.differ.append(label) }
                if b.value != nil, a.value == nil {
                    out.lostPoint.append(label)
                    write(model.lp, as: "cycle-\(seed)")
                }
                if a.status == "optimal", b.status == "optimal", let x = a.value, let y = b.value, x > y + 1e-6 {
                    out.worse.append(label)
                    write(model.lp, as: "cycle-\(seed)")
                }
            }
        }
        return out
    }

    /// What the pooled rows of a search with both options do to `point`, the answer of the
    /// search with `nodePropagation` alone: by how much the point misses a pooled row, and
    /// what the pooled rows alone leave of the box that holds the point's integers
    /// (`tightenExtra` on each; a work limit of -1 examines no matrix row).
    static func atThePointOfTheOtherSearch(_ lp: CompiledLP, method: Simplex.Method, point: [Double]) async throws -> String {
        let tap = Tap(method: method)
        _ = try await answer(lp, engine: tap, both)
        guard let made = await replay(tap, both) else { return "no replay" }
        let searched = made.searched
        let rows = made.pool.rows
        guard searched.n == point.count else { return "another problem was searched" }
        var worst = -inf
        for row in rows {
            let largest = row.coefficients.reduce(0.0) { Swift.max($0, abs($1)) }
            worst = Swift.max(worst, (row.constant - row.activity(at: point)) / Swift.max(largest, 1e-300))
        }
        var propagator = LinearPropagator(searched, tolerances: .default)
        for column in searched.integerColumns {
            let j = Int(column)
            propagator.setBounds(column: j, lower: point[j].rounded(), upper: point[j].rounded())
        }
        func outside(_ lower: [Double], _ upper: [Double]) -> Double {
            var most = 0.0
            for j in 0..<point.count { most = Swift.max(most, Swift.max(lower[j] - point[j], point[j] - upper[j])) }
            return most
        }
        var matrix = "stands"
        if case .infeasible = propagator.propagate(workLimit: -1) { matrix = "has bounds that cross" }
        let outsideAfterTheRows = outside(propagator.lower, propagator.upper)
        var pool = "stands"
        if matrix == "stands" {
            for row in rows where !row.usesCutoff {
                let holds = propagator.tightenExtra(columns: row.columns, coefficients: row.coefficients, atLeast: row.constant)
                if !holds {
                    pool = "is closed by a pooled row"
                    break
                }
            }
            if pool == "stands" {
                if case .infeasible = propagator.propagate(workLimit: -1) { pool = "has bounds that cross after the pool" }
            }
        }
        let outsideAfterThePool = outside(propagator.lower, propagator.upper)
        let accepted = FinalCheck.isAcceptedByTheChecker(point, on: searched)
        let admitted = IncumbentRule.admits(point, on: searched, feasibility: 1e-7)
        let problems = tap.log.lps.count
        return "problems made \(problems), rays \(made.rays), rows in the pool \(rows.count); the point: the checker accepts it "
            + "\(accepted), IncumbentRule admits it \(admitted), it misses a pooled row by \(worst) of the row's largest "
            + "coefficient; the box of its integers, no matrix row examined: before the pool it \(matrix) (the point outside it by "
            + "\(outsideAfterTheRows)), after the pooled rows it \(pool) (the point outside it by \(outsideAfterThePool))"
    }

    /// Writes `lp` as free MPS into the folder the environment names (`TRE02G_OUT`), for the
    /// runs of HiGHS that follow a test run; nothing without the variable.
    static func write(_ lp: CompiledLP, as name: String) {
        guard let folder = ProcessInfo.processInfo.environment["TRE02G_OUT"] else { return }
        let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".mps")
        try? MPSFormat.write(lp).write(to: url, atomically: true, encoding: .utf8)
    }

    /// A source file of the package, or of the repository it stands in.
    static func source(_ path: String) -> String? {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Counts of one family, printed as one line.
    struct Tally: Sendable {
        var models = 0
        var searches = 0
        var wrong: [String] = []
        var lostToTheOption: [String] = []
        var newFailures: [String] = []
        var failuresWithout = 0
        var differ: [String] = []
        var rays = 0
        var none = 0
        var rejected = 0
        var refused = 0
        var missingBound = 0
        var duplicate = 0
        var added = 0
        var rows = 0
        var points = 0
        var admitted = 0
        var shutOut = 0
        var worst = -Double.infinity
        var closed = 0

        mutating func add(_ replay: Replay) {
            rays += replay.rays
            none += replay.none
            rejected += replay.rejected
            refused += replay.refused
            missingBound += replay.refusedForAMissingBound
            duplicate += replay.duplicate
            added += replay.added
            rows += replay.pool.rows.count
        }

        var line: String {
            "models \(models) searches \(searches) | wrong \(wrong.count) lost to the option \(lostToTheOption.count) "
                + "new failures \(newFailures.count) (failures without the option \(failuresWithout)) differ \(differ.count) | "
                + "rays \(rays): no ray \(none), rejected \(rejected), refused \(refused) (missing bound \(missingBound)), "
                + "held already \(duplicate), added \(added) | rows checked \(rows), points \(points), admitted \(admitted), "
                + "shut out \(shutOut), worst miss \(worst) | closed before their LP \(closed)"
        }
    }

    /// The searches of one model with one engine in the four settings, held against `best`
    /// (the reference's value in the minimization form; `nil` for a model without a point;
    /// `unknown` when there is no reference): what is wrong, what the option lost, what it
    /// broke. Returns the taps of the two settings with `dualProofs`.
    static func compare(
        _ lp: CompiledLP, name: String, method: Simplex.Method, best: Double?, unknown: Bool = false, plain: Bool = true,
        cuts: Cuts = .none, into tally: inout Tally
    ) async throws -> [String: Tap] {
        var answers: [String: Answer] = [:]
        var taps: [String: Tap] = [:]
        for (setting, options) in settings {
            let tap = Tap(method: method)
            let found = try await answer(lp, engine: tap, options, plain: plain, cuts: cuts)
            answers[setting] = found
            taps[setting] = tap
            tally.searches += 1
            tally.closed += options.dualProofs ? found.closed : 0
            guard !unknown else { continue }
            let label = "\(name) \(method) \(setting): \(found.status) \(found.value ?? .nan), reference \(best ?? .nan)"
            if found.status == "infeasible", best != nil { tally.wrong.append(label) }
            if found.status == "optimal", let value = found.value {
                if let best {
                    if abs(value - best) > 1e-6 * Swift.max(1, abs(best)) { tally.wrong.append(label) }
                } else {
                    tally.wrong.append(label)
                }
            }
        }
        for (with, without) in [("alone", "off"), ("both", "propagation")] {
            guard let a = answers[with], let b = answers[without] else { continue }
            let label = "\(name) \(method): \(without) \(b.status) \(b.value ?? .nan), \(with) \(a.status) \(a.value ?? .nan)"
            if !b.ended { tally.failuresWithout += 1 }
            if b.ended && !a.ended { tally.newFailures.append(label) }
            if !agree(a, b) { tally.differ.append(label) }
            if b.status == "optimal", let kept = b.value {
                if a.status == "infeasible" || (a.status == "optimal" && (a.value ?? inf) > kept + 1e-6 * Swift.max(1, abs(kept))) {
                    tally.lostToTheOption.append(label)
                }
            }
        }
        return taps
    }
}

// MARK: - What was found sound

/// What the review of the whole group checked and found right. Every test passes.
@Suite struct ReviewTRE02GroupConfirmationTests {
    typealias G = ReviewTRE02Group

    /// 800 pure integer models of eight kinds (equations, ranged rows, negative bounds, rows
    /// times 1e-6 to 1e6, sides of 1e6, infeasible ones, no objective step, a maximization),
    /// both node engines, the four settings of the two options: every answer is the
    /// enumeration's, the option loses nothing and breaks nothing, and every row the search's
    /// rays leave in the pool (with `dualProofs` alone and beside `nodePropagation`) holds at
    /// every feasible point of the searched problem, as a plain sum and as `tightenExtra`
    /// reads it on the box of that point.
    @Test(arguments: 0..<8)
    func onPureIntegerModelsTheRowsHoldAndTheAnswersAreTheEnumerations(kind: Int) async throws {
        var tally = G.Tally()
        var missesOfTheGivenModel = 0
        for index in 0..<G.cases(100, debug: 20) {
            let seed = index * 8 + kind
            let lp = G.pure(seed)
            guard let feasible = IntegerEnumeration.feasiblePoints(of: lp) else {
                Issue.record("pure \(seed): no list of points")
                continue
            }
            tally.models += 1
            let best = feasible.map { lp.internalObjective(at: $0) }.min()
            for method in [Simplex.Method.dual, .primal] {
                let taps = try await G.compare(lp, name: "pure \(seed)", method: method, best: best, into: &tally)
                for (setting, options) in [("alone", G.alone), ("both", G.both)] {
                    guard let tap = taps[setting], let replay = await G.replay(tap, options) else { continue }
                    tally.add(replay)
                    guard !replay.pool.rows.isEmpty else { continue }
                    let points = IntegerEnumeration.feasiblePoints(of: replay.searched) ?? []
                    tally.points += points.count
                    tally.worst = max(tally.worst, G.worstMiss(replay.pool.rows, points))
                    let (admitted, lost) = G.shutOut(replay.pool.rows, points, on: replay.searched)
                    tally.admitted += admitted
                    tally.shutOut += lost
                    if G.worstMiss(replay.pool.rows, feasible) > 0 { missesOfTheGivenModel += 1 }
                }
            }
        }
        print("G2|pure kind \(kind): \(tally.line); pools that miss a point of the model as given \(missesOfTheGivenModel)")
        for line in (tally.wrong + tally.lostToTheOption + tally.newFailures).prefix(12) { print("G2|pure kind \(kind)! \(line)") }
        #expect(tally.wrong.isEmpty, "\(tally.wrong.prefix(3))")
        #expect(tally.lostToTheOption.isEmpty, "\(tally.lostToTheOption.prefix(3))")
        #expect(tally.newFailures.isEmpty, "\(tally.newFailures.prefix(3))")
        #expect(tally.worst <= 0, "a row is missed at a feasible point by \(tally.worst)")
        #expect(tally.shutOut == 0, "\(tally.shutOut) of \(tally.admitted) admitted points are shut out by a row")
        // `rejected` (in the line printed) are engine rays that `farkasCheck` refuses: the known
        // finding of the review of step 1 on rows of very different scales, counted here only.
        if kind != 2 { #expect(tally.rejected == 0) }
        if kind != 4 { #expect(tally.added > 0) }
    }

    /// 500 mixed models of five kinds (continuous columns that are boxed, without an upper
    /// bound, free, negative, and rows times 1e-6 to 1e6), both node engines, four settings:
    /// the option loses nothing and breaks nothing; on the first 30 models of each kind every
    /// answer is that of the enumeration of the integer columns, and every pooled row keeps
    /// every point of that enumeration that the incumbent rule admits; on every model each
    /// pooled row holds over the whole relaxation (an LP that minimizes the row).
    @Test(arguments: 0..<5)
    func onMixedModelsTheRowsHoldAndTheOptionLosesNothing(kind: Int) async throws {
        var tally = G.Tally()
        var (lps, worstOverTheRelaxation) = (0, -G.inf)
        for index in 0..<G.cases(100, debug: 16) {
            let seed = index * 5 + kind
            let (lp, planted) = G.mixed(seed)
            tally.models += 1
            let known = index < G.cases(30, debug: 6)
            var reference: (best: Double?, points: [[Double]]) = (nil, [])
            if known { reference = try await G.reference(lp) }
            for method in [Simplex.Method.dual, .primal] {
                let taps = try await G.compare(
                    lp, name: "mixed \(seed)", method: method, best: reference.best, unknown: !known, into: &tally)
                for (setting, options) in [("alone", G.alone), ("both", G.both)] {
                    guard let tap = taps[setting], let replay = await G.replay(tap, options) else { continue }
                    tally.add(replay)
                    guard !replay.pool.rows.isEmpty else { continue }
                    let points = reference.points + [planted]
                    tally.points += points.count
                    let (admitted, lost) = G.shutOut(replay.pool.rows, points, on: replay.searched)
                    tally.admitted += admitted
                    tally.shutOut += lost
                    for row in replay.pool.rows.prefix(4) {
                        var c = [Double](repeating: 0, count: replay.searched.n)
                        var largest = 0.0
                        for (j, a) in zip(row.columns, row.coefficients) {
                            c[Int(j)] = a
                            largest = max(largest, abs(a))
                        }
                        let least = try await Simplex(.dual).solve(
                            replay.searched.withObjective(c).relaxed(), context: SolveContext())
                        guard least.status == .optimal, let x = least.primal else { continue }
                        lps += 1
                        worstOverTheRelaxation = max(
                            worstOverTheRelaxation, (row.constant - row.activity(at: x)) / max(largest, 1e-300))
                    }
                }
            }
        }
        print(
            "G2|mixed kind \(kind): \(tally.line); \(lps) rows minimized over the relaxation, worst miss "
                + "\(worstOverTheRelaxation) of the row's largest coefficient")
        for line in (tally.wrong + tally.lostToTheOption + tally.newFailures).prefix(12) { print("G2|mixed kind \(kind)! \(line)") }
        #expect(tally.wrong.isEmpty, "\(tally.wrong.prefix(3))")
        #expect(tally.lostToTheOption.isEmpty, "\(tally.lostToTheOption.prefix(3))")
        #expect(tally.newFailures.isEmpty, "\(tally.newFailures.prefix(3))")
        #expect(tally.shutOut == 0, "\(tally.shutOut) of \(tally.admitted) admitted points are shut out by a row")
        #expect(worstOverTheRelaxation <= 1e-6, "a row is missed over the relaxation by \(worstOverTheRelaxation)")
    }

    /// The same families with everything at its default but the option (pseudocost branching
    /// with its probes, the heuristics), and with the cut loop on: the option loses nothing.
    @Test(arguments: [false, true])
    func withTheDefaultSearchAndWithCutsTheOptionLosesNothing(cuts: Bool) async throws {
        var tally = G.Tally()
        for seed in 0..<G.cases(240, debug: 48) {
            let lp = seed % 2 == 0 ? G.pure(seed) : G.mixed(seed).lp
            tally.models += 1
            var best: Double? = nil
            var unknown = true
            if seed % 2 == 0, let feasible = IntegerEnumeration.feasiblePoints(of: lp) {
                best = feasible.map { lp.internalObjective(at: $0) }.min()
                unknown = false
            }
            _ = try await G.compare(
                lp, name: "default \(seed)", method: seed % 4 < 2 ? .dual : .primal, best: best, unknown: unknown,
                plain: cuts, cuts: cuts ? Cuts(gomory: true, knapsackCover: true, mir: true, clique: true) : .none,
                into: &tally)
        }
        print("G2|\(cuts ? "cuts on" : "default search"): \(tally.line)")
        for line in (tally.wrong + tally.lostToTheOption + tally.newFailures).prefix(12) { print("G2|\(cuts ? "cuts" : "default")! \(line)") }
        #expect(tally.lostToTheOption.isEmpty, "\(tally.lostToTheOption.prefix(3))")
        #expect(tally.newFailures.isEmpty, "\(tally.newFailures.prefix(3))")
        if !cuts { #expect(tally.wrong.isEmpty, "\(tally.wrong.prefix(3))") }
    }

    /// `deterministic` on: three runs give one answer to the bit (objective, bound, point,
    /// nodes, nodes closed before their LP, LP iterations), with 1 thread and with 3, and the
    /// two are one answer too; with `dualProofs` alone and beside `nodePropagation`, the plain
    /// search and the default one.
    @Test func aDeterministicSearchWithThePoolIsTheSameEachTime() async throws {
        var (runs, closed) = (0, 0)
        for seed in 0..<G.cases(40, debug: 10) {
            let lp = seed % 2 == 0 ? G.pure(seed) : G.mixed(seed).lp
            for options in [G.alone, G.both] {
                for plain in [true, false] {
                    var seen: [[UInt64]] = []
                    var status: [String] = []
                    for threads in [1, 3] {
                        for _ in 0..<3 {
                            let found = try await G.answer(lp, engine: Simplex(.dual), options, plain: plain, threads: threads)
                            seen.append(found.bits)
                            status.append(found.status)
                            closed += found.closed
                            runs += 1
                        }
                    }
                    #expect(Set(seen).count == 1 && Set(status).count == 1, "model \(seed), plain \(plain): \(status)")
                }
            }
        }
        print("G2|determinism: \(runs) runs, \(closed) nodes closed before their LP")
        #expect(closed > 0)
    }

    /// Three workers on one tree, each with its own copy of the pool: status and value are
    /// the enumeration's, on 120 pure integer models, with `dualProofs` alone and beside
    /// `nodePropagation`.
    @Test func threeWorkersWithThePoolGiveTheEnumerationsAnswer() async throws {
        var (searches, closed) = (0, 0)
        var wrong: [String] = []
        for seed in 0..<G.cases(120, debug: 32) {
            let lp = G.pure(seed)
            guard let feasible = IntegerEnumeration.feasiblePoints(of: lp) else { continue }
            let best = feasible.map { lp.internalObjective(at: $0) }.min()
            for options in [G.alone, G.both] {
                let found = try await G.answer(lp, engine: Simplex(.dual), options, threads: 3, deterministic: false)
                searches += 1
                closed += found.closed
                let right = best.map { found.status == "optimal" && abs((found.value ?? G.inf) - $0) <= 1e-6 * max(1, abs($0)) }
                    ?? (found.status == "infeasible")
                if !right { wrong.append("pure \(seed): \(found.status) \(found.value ?? .nan), enumeration \(best ?? .nan)") }
            }
        }
        print("G2|three workers: \(searches) searches, \(closed) nodes closed before their LP, wrong \(wrong.count)")
        #expect(wrong.isEmpty, "\(wrong.prefix(3))")
    }

    /// `InteriorPoint` as node engine hands the search no ray (the default of the protocol):
    /// with `dualProofs` the pool stays empty, no node is closed before its LP, and the answer
    /// is the answer without the option, to the bit. The option does nothing there.
    @Test func withTheInteriorPointAsNodeEngineTheOptionDoesNothing() async throws {
        var (searches, closed) = (0, 0)
        for seed in 0..<G.cases(40, debug: 16) where seed % 8 != 4 {
            let lp = G.pure(seed)
            let without = try await G.answer(lp, engine: InteriorPoint(), G.off)
            let with = try await G.answer(lp, engine: InteriorPoint(), G.alone)
            searches += 2
            closed += with.closed
            #expect(with.status == without.status && with.bits == without.bits, "pure \(seed): \(without.status), \(with.status)")
        }
        print("G2|interior point: \(searches) searches, \(closed) nodes closed before their LP")
        #expect(closed == 0)
    }

    /// What the option costs a search whose engine has no ray to give: nothing that shows. The
    /// search with `dualProofs` and an engine that reports none is the search without the
    /// option, to the bit, in status, objective, bound, point, nodes and LP iterations.
    @Test func withoutARayTheSearchWithTheOptionIsTheSearchWithout() async throws {
        var searches = 0
        for seed in 0..<G.cases(80, debug: 24) {
            let lp = seed % 2 == 0 ? G.pure(seed) : G.mixed(seed).lp
            for plain in [true, false] {
                let without = try await G.answer(lp, engine: G.Tap(reports: false), G.off, plain: plain)
                let with = try await G.answer(lp, engine: G.Tap(reports: false), G.alone, plain: plain)
                searches += 2
                #expect(with.status == without.status && with.bits == without.bits, "model \(seed), plain \(plain)")
            }
        }
        print("G2|no ray: \(searches) searches")
    }

    /// With `presolve: .reduce` the rows are those of the reduced problem: the option loses
    /// nothing on 160 pure integer models.
    @Test func onAReducedProblemTheOptionLosesNothing() async throws {
        var lost: [String] = []
        var (searches, closed) = (0, 0)
        for seed in 0..<G.cases(160, debug: 40) {
            let lp = G.pure(seed)
            guard let feasible = IntegerEnumeration.feasiblePoints(of: lp) else { continue }
            let best = feasible.map { lp.internalObjective(at: $0) }.min()
            let without = try await G.answer(lp, engine: Simplex(.dual), G.off, presolve: .reduce)
            let with = try await G.answer(lp, engine: Simplex(.dual), G.alone, presolve: .reduce)
            searches += 2
            closed += with.closed
            let right = best.map { with.status == "optimal" && abs((with.value ?? G.inf) - $0) <= 1e-6 * max(1, abs($0)) }
                ?? (with.status == "infeasible")
            if !right && without.ended { lost.append("pure \(seed): \(without.status) \(without.value ?? .nan), with \(with.status) \(with.value ?? .nan), enumeration \(best ?? .nan)") }
        }
        print("G2|reduce: \(searches) searches, \(closed) closed before their LP, lost \(lost.count)")
        for line in lost.prefix(8) { print("G2|reduce! \(line)") }
        #expect(lost.isEmpty, "\(lost.prefix(3))")
    }

    /// The observation of 2026-12-24, 01:30 UTC: `ReviewTRE02Step6ConfirmationTests
    /// .onMixedModelsTheOptionChangesNothingAndTheRowsHold` red with 43 searches that differ. The
    /// same 600 pairs of searches (step 6's mixed models, default search, dual node engine,
    /// without cuts and with all four families), each pair told apart: an answer that differs
    /// (status, objective or bound) and a search that differs in its nodes or LP iterations
    /// only. Status and objective are the same up to the last bits: the test of step 6 asks for
    /// the same nodes and iterations, which was true while no node read the pool (step 7).
    @Test func onTheStepSixModelsTheOptionChangesNoAnswer() async throws {
        var (pairs, sameToTheBit, workOnly, lastBits, boundOnly) = (0, 0, 0, 0, 0)
        var furthest = 0.0
        var answers: [String] = []
        for unbounded in [false, true] {
            for seed in 1...G.cases(150, debug: 150) {
                let lp = ReviewStep6.mixed(seed, unbounded: unbounded)
                for (name, cuts) in [("no cuts", Cuts.none), ("all cuts", ReviewStep6.allCuts)] {
                    var seen: [(text: String, answer: String, closed: Int, events: [String], status: String, value: Double?, bound: Double?)] = []
                    for options in [SearchOptions.none, G.alone] {
                        let found = try await BranchAndBound(
                            engine: Simplex(.dual), cuts: cuts, search: options, deterministic: true
                        ).solve(lp, context: SolveContext())
                        seen.append((
                            "\(found.nodesProcessed) nodes \(found.lpIterations) iterations",
                            "\(found.status) \(String(describing: found.objectiveValue)) \(String(describing: found.bound))",
                            found.nodesClosedByPropagation, found.defenses.map { "\($0.kind)" }, "\(found.status)",
                            found.objectiveValue, found.bound))
                    }
                    pairs += 1
                    let label = "mixed \(seed) unbounded \(unbounded), \(name): off [\(seen[0].answer), \(seen[0].text), "
                        + "events \(seen[0].events)] on [\(seen[1].answer), \(seen[1].text), closed \(seen[1].closed), "
                        + "events \(seen[1].events)]"
                    func near(_ a: Double?, _ b: Double?) -> Bool {
                        guard let a, let b else { return a == nil && b == nil }
                        furthest = max(furthest, abs(a - b) / max(1, abs(a)))
                        return abs(a - b) <= 1e-9 * max(1, abs(a))
                    }
                    if seen[0].status != seen[1].status || !near(seen[0].value, seen[1].value) {
                        answers.append(label)
                        G.write(lp, as: "step6-\(seed)-\(unbounded ? "u" : "b")")
                    } else if !near(seen[0].bound, seen[1].bound) {
                        // The same objective and another proven bound, both inside the gap.
                        boundOnly += 1
                        print("G2|step six, bound only: \(label)")
                    } else if seen[0].answer != seen[1].answer {
                        lastBits += 1
                    } else if seen[0].text != seen[1].text {
                        workOnly += 1
                    } else {
                        sameToTheBit += 1
                    }
                }
            }
        }
        print("G2|step six: \(pairs) pairs, the same in all five numbers \(sameToTheBit), nodes or iterations only \(workOnly), "
            + "the last bits of the objective or the bound as well \(lastBits), another bound inside the gap \(boundOnly) "
            + "(furthest apart \(furthest) of the value), status or objective \(answers.count)")
        for line in answers.prefix(60) { print("G2|step six! \(line)") }
        #expect(answers.isEmpty, "\(answers.count) answers differ: \(answers.prefix(2))")
    }

    /// What a full pool costs a node, measured in this build (a debug build is several times
    /// slower than a release build; the numbers are printed, and only the bounds that hold in
    /// both are asserted). A model of 1,000 rows and 400 columns (8,000 nonzeros), a pool at
    /// its capacity of 1,000 rows of 50 terms each, none of which can do anything at the node:
    /// the pass ends each row at its early exit. Time for one `propagateNode` with `dualProofs`
    /// alone, against the same call on an empty pool; and the memory of the pool.
    @Test func aFullPoolCostsANodeOnePassOverItsTerms() async throws {
        var rng = SeededGenerator(seed: 960_001)
        let (n, m) = (400, 1000)
        var rows: [G.Row] = []
        for _ in 0..<m {
            var entries: [(Int, Double)] = []
            var used = Set<Int>()
            while entries.count < 8 {
                let j = rng.integer(in: 0...(n - 1))
                if used.insert(j).inserted { entries.append((j, Double(rng.integer(in: 1...9)))) }
            }
            rows.append((entries, -G.inf, 1000))
        }
        let lp = G.problem(
            c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 5, count: n),
            integers: (0..<n).map { Int32($0) }, rows: rows)
        let full = try await NodePropagationTests.rig(lp, options: G.alone)
        let empty = try await NodePropagationTests.rig(lp, options: G.alone)
        var terms = 0
        var bytes = 0
        for k in 0..<BranchAndBoundConstants.dualProofPoolCapacity {
            var columns = Set<Int>()
            while columns.count < 50 { columns.insert(rng.integer(in: 0...(n - 1))) }
            let sorted = columns.sorted()
            let row = DualProofRow(
                columns: sorted.map { Int32($0) }, coefficients: sorted.map { _ in Double(rng.integer(in: 1...9)) },
                constant: Double(k % 7) + 0.5, usesCutoff: false, lastActive: 0)
            #expect(await full.tree.addProof(row, node: k + 1))
            terms += 50
            bytes += MemoryLayout<DualProofRow>.stride + row.columns.capacity * 4 + row.coefficients.capacity * 8 + 64
        }
        let pool = try #require(await full.tree.proofs(ifNewerThan: -1))
        #expect(pool.rows.count == 1000 && pool.capacity == 1000)
        func seconds(_ rig: NodePropagationTests.Rig<Simplex>, calls: Int) async -> (Double, Int) {
            var scratch = WorkerScratch()
            _ = await rig.search.propagateNode([BoundChange(column: 0, lower: 0, upper: 4)], node: 1, scratch: &scratch)
            var open = 0
            let start = Date()
            for k in 0..<calls {
                let change = BoundChange(column: Int32(k % n), lower: 0, upper: 4)
                if await rig.search.propagateNode([change], node: 2 + k, scratch: &scratch) != nil { open += 1 }
            }
            return (Date().timeIntervalSince(start) / Double(calls), open)
        }
        let (withPool, openWith) = await seconds(full, calls: 200)
        let (without, openWithout) = await seconds(empty, calls: 200)
        #if DEBUG
            let build = "debug"
        #else
            let build = "release"
        #endif
        print("G2|full pool (\(build) build): \(terms) terms in 1,000 rows; one node \(withPool * 1e6) microseconds with the pool, "
            + "\(without * 1e6) without; \(withPool * 1e9 / Double(terms)) ns a term; pool memory about \(bytes / 1024) KiB "
            + "(\(MemoryLayout<DualProofRow>.stride) bytes a row and its two arrays)")
        #expect(openWith == 200 && openWithout == 200)
        // Twelve bytes a term and a row's own header: under a megabyte at capacity with 50 terms.
        #expect(bytes < 1 << 20)
    }

    /// `tightenExtra` on the cases of the brief. A row with a huge coefficient closes no box
    /// that holds a point of it, sets the bound the row gives its large term, and gives the
    /// small term beside it nothing: the incumbent rule admits y = 0 beside 1e15·x, 3 being
    /// less than 2.2e-12 of the size of the terms. A row whose columns are all fixed is true
    /// where the point satisfies it, true within the allowance, false beyond it. A sum that
    /// overflows says nothing.
    @Test func anExtraRowWithAHugeCoefficientOrFixedColumnsIsReadRight() {
        let lp = G.problem(
            c: [0, 0, 0], xl: [0, 0, 0], xu: [1, 10, 4], integers: [0, 1], rows: [([(0, 1), (1, 1), (2, 1)], -G.inf, 100)])
        // 1e15·x + y ≥ 1e15 + 3 over x in {0, 1}, y in 0…10: x = 1 and y ≥ 3.
        var huge = LinearPropagator(lp, tolerances: .default)
        let hugeHolds = huge.tightenExtra(columns: [0, 1], coefficients: [1e15, 1], atLeast: 1e15 + 3)
        #expect(hugeHolds)
        print("G2|huge coefficient: x in [\(huge.lower[0]), \(huge.upper[0])], y in [\(huge.lower[1]), \(huge.upper[1])]")
        #expect(huge.lower[0] == 1 && huge.upper[0] == 1, "\(huge.lower[0])")
        // The points (1, 3) to (1, 10) of the row are in the box that is left.
        #expect(huge.lower[1] <= 3 && huge.upper[1] == 10, "y in [\(huge.lower[1]), \(huge.upper[1])]")
        // With x = 0 the box is closed.
        var closed = LinearPropagator(lp, tolerances: .default)
        closed.fix(column: 0, value: 0)
        let closedHolds = closed.tightenExtra(columns: [0, 1], coefficients: [1e15, 1], atLeast: 1e15 + 3)
        #expect(!closedHolds)
        // 1e308·x + 1e308·y ≥ 1e308: the largest activity overflows, and the row says nothing.
        var overflow = LinearPropagator(lp, tolerances: .default)
        let overflowHolds = overflow.tightenExtra(columns: [0, 1], coefficients: [1e308, 1e308], atLeast: 1e308)
        #expect(overflowHolds)
        #expect(overflow.lower[0] == 0 && overflow.lower[1] == 0 && overflow.trail.isEmpty)

        // Every column fixed: x = 1, y = 3, z = 2.5; 2x + 3y + 4z = 21.
        func fixed(_ constant: Double) -> Bool {
            var propagator = LinearPropagator(lp, tolerances: .default)
            propagator.fix(column: 0, value: 1)
            propagator.fix(column: 1, value: 3)
            propagator.fix(column: 2, value: 2.5)
            return propagator.tightenExtra(columns: [0, 1, 2], coefficients: [2, 3, 4], atLeast: constant)
        }
        #expect(fixed(21))
        #expect(fixed(20.5))
        // Within the allowance: 1e-7 for the row and 4e-7 for the continuous column.
        #expect(fixed(21 + 3e-7))
        #expect(!fixed(21 + 1e-5))
        #expect(!fixed(22))
    }

    /// A worker's copy of the pool that is older than the tree's global bounds: the row is
    /// read on the newer box, and the node it closes there leaves the worker with the cutoff
    /// under which that box was written, which is what `solveAndExpand` hands the tree for a
    /// node closed before its LP, and not +∞. With `dualProofs` alone, so that no row of the
    /// matrix is read: the pooled row is what closes the node.
    @Test func aPooledRowReadOnNewerGlobalBoundsHandsOverTheirCutoff() async throws {
        // x + y ≥ 1 over two binaries; the pooled row is that row, from the multiplier 1.
        let lp = G.problem(
            c: [1, 1], xl: [0, 0], xu: [1, 1], integers: [0, 1], rows: [([(0, 1), (1, 1)], 1, G.inf)])
        let rig = try await NodePropagationTests.rig(lp, options: G.alone)
        var scratch = WorkerScratch()
        let row = try #require(DualProofRow.fromRay([1], lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n))
        #expect(await rig.tree.addProof(row, node: 1))
        // The worker takes its copy and the bounds as they are: the node y = 0 stays open.
        let first = await rig.search.propagateNode([BoundChange(column: 1, lower: 0, upper: 0)], node: 2, scratch: &scratch)
        #expect(first != nil)
        #expect(scratch.proofs.rows.count == 1 && scratch.boundsCutoff == G.inf)
        // The tree fixes x = 0 below a cutoff of 5: the copy of the pool is the old one.
        #expect(await rig.tree.tightenGlobal([BoundChange(column: 0, lower: 0, upper: 0)], below: 5) == 1)
        let closed = await rig.search.propagateNode([BoundChange(column: 1, lower: 0, upper: 0)], node: 3, scratch: &scratch)
        #expect(closed == nil)
        #expect(scratch.boundsCutoff == 5, "\(scratch.boundsCutoff)")
        #expect(scratch.proofs.version == 1)
        // The node y = 1 of the same box stays open.
        let other = await rig.search.propagateNode([BoundChange(column: 1, lower: 1, upper: 1)], node: 4, scratch: &scratch)
        #expect(other != nil)
    }

    /// The pool's own promises, on the numbers of its doc: a row within 1e-9 of a stored one
    /// (relative to the largest coefficient) is refused and one 1e-8 away is taken; a row
    /// times a positive factor is the stored row and the mirrored row is another; a full pool
    /// gives the slot of the row idle longest; the version counts the rows taken; a mark for a
    /// row that has left does nothing.
    @Test func thePoolRefusesWhatItHoldsAndGivesUpItsIdleRow() {
        func row(_ a: Double, _ b: Double, _ constant: Double) -> DualProofRow {
            DualProofRow(columns: [0, 1], coefficients: [a, b], constant: constant, usesCutoff: false, lastActive: 0)
        }
        var pool = DualProofPool(capacity: 3)
        var taken: [Bool] = []
        taken.append(pool.add(row(2, 4, 3), node: 10))
        taken.append(pool.add(row(2, 4, 3 + 1e-9), node: 11))
        taken.append(pool.add(row(1, 2, 1.5), node: 11))
        taken.append(pool.add(row(2 + 1e-9, 4, 3), node: 11))
        #expect(taken == [true, false, false, false], "\(taken)")
        #expect(pool.version == 1 && pool.rows.count == 1 && pool.rows[0].lastActive == 10)
        taken.append(pool.add(row(2, 4, 3 + 1e-7), node: 12))
        taken.append(pool.add(row(-2, -4, -3), node: 13))
        #expect(taken.suffix(2) == [true, true], "\(taken)")
        #expect(pool.version == 3 && pool.rows.count == 3)
        // Full. The row of node 10 was of use at node 20: the one of node 12 leaves.
        pool.markActive(ids: [1], node: 20)
        #expect(pool.version == 3)
        let last = pool.add(row(1, 0.25, 7), node: 21)
        #expect(last)
        #expect(pool.rows.count == 3 && pool.version == 4)
        #expect(pool.rows.map(\.lastActive) == [20, 21, 13], "\(pool.rows.map(\.lastActive))")
        #expect(pool.ids == [1, 4, 3], "\(pool.ids)")
        pool.markActive(ids: [2], node: 99)
        #expect(pool.rows.map(\.lastActive) == [20, 21, 13])
        var none = DualProofPool(capacity: 0)
        let refused = none.add(row(1, 1, 1), node: 1)
        #expect(!refused && none.rows.isEmpty && none.version == 0)
    }

    /// The check of a ray (`farkasCheck` on the node's problem) and the row built from it read
    /// the same multipliers: a multiplier of rounding size on a side the row has not is zero
    /// in both, and one above `farkasNegligible` fails both. And whatever the multipliers are,
    /// right or wrong by a rounding error, the row holds at every feasible point: 200 models,
    /// each engine ray moved by 1e-12 of its largest entry in every entry.
    @Test func aRayWrongByARoundingErrorStillGivesAValidRow() async throws {
        var (rays, rows, accepted, points) = (0, 0, 0, 0)
        var worst = -G.inf
        for seed in 0..<G.cases(200, debug: 120) where seed % 8 != 4 {
            let lp = G.pure(seed)
            let tap = G.Tap()
            _ = try await G.answer(lp, engine: tap, G.alone)
            guard let searched = tap.log.lps.last, let feasible = IntegerEnumeration.feasiblePoints(of: searched) else { continue }
            var rng = SeededGenerator(seed: UInt64(950_000 + seed))
            for ray in tap.log.rays.prefix(6) {
                guard let y = ray.ray, y.count == searched.m else { continue }
                let largest = y.reduce(0) { max($0, abs($1)) }
                let moved = y.map { $0 + largest * 1e-12 * rng.uniform(in: -1...1) }
                rays += 1
                if searched.applying(ray.changes).farkasCheck(moved).certifies { accepted += 1 }
                guard let row = DualProofRow.fromRay(moved, lp: searched)?
                    .cleaned(globalLower: searched.xl, globalUpper: searched.xu, n: searched.n)
                else { continue }
                rows += 1
                points += feasible.count
                worst = max(worst, G.worstMiss([row], feasible))
            }
        }
        print("G2|moved rays: \(rays) rays, \(accepted) pass the check, \(rows) rows, \(points) points, worst miss \(worst)")
        #expect(rows > 50 && worst <= 0, "\(rows) rows, missed by \(worst)")
    }

    /// The edge family of the finding (`edgeCycle`), with `dualProofs` alone: no answer changes
    /// its kind against the search without any option, no point is lost and no `.optimal`
    /// value gets worse, with either node engine, the plain search and the default one.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func onTheEdgeFamilyTheOptionAloneChangesNoAnswer(method: Simplex.Method) async throws {
        let out = try await G.edgeCycles(method: method, with: G.alone, without: G.off)
        print("G2|edge cycle \(method), alone against off: \(out.pairs) pairs, kind changed \(out.changed), "
            + "a point lost \(out.lostPoint.count), an optimal value worse \(out.worse.count), differ \(out.differ.count)")
        for (name, count) in out.kinds.sorted(by: { $0.key < $1.key }) { print("G2|edge cycle \(method) alone/off kinds: \(name): \(count)") }
        #expect(out.changed == 0 && out.lostPoint.isEmpty && out.worse.isEmpty, "\(out.lostPoint.prefix(2)) \(out.worse.prefix(2))")
    }

    /// The same in whole numbers (`edgeKnapsack`: weights of 1e3 to 1e6, a capacity short by
    /// 3e-10 to 5e-7 of itself): the rows of a pure integer model carry no allowance at all,
    /// and the search takes the planted point by the final check's rule.
    /// With `dualProofs` the search answers what it answers without, in every pair.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func onWholeModelsWhereTheFinalCheckTakesALeafTheOptionLosesNothing(method: Simplex.Method) async throws {
        var tally = G.Tally()
        var kinds: [String: Int] = [:]
        var againstTheChecker: [String: Int] = [:]
        for seed in 0..<G.cases(300, debug: 60) {
            let model = G.edgeKnapsack(seed)
            tally.models += 1
            // The three judges, each by enumeration of the 4,096 points.
            var (exact, rule, checker): (Double?, Double?, Double?) = (nil, nil, nil)
            var value = [Double](repeating: 0, count: model.lp.n)
            for code in 0..<4096 {
                for j in 0..<6 { value[j] = Double(code >> (2 * j) & 3) }
                let objective = model.lp.internalObjective(at: value)
                if IncumbentRule.admits(value, on: model.lp, feasibility: 0) { exact = min(exact ?? G.inf, objective) }
                if IncumbentRule.admits(value, on: model.lp, feasibility: 1e-7) { rule = min(rule ?? G.inf, objective) }
                if FinalCheck.isAcceptedByTheChecker(value, on: model.lp) { checker = min(checker ?? G.inf, objective) }
            }
            func kind(_ a: G.Answer) -> String {
                guard a.status == "optimal", let value = a.value else { return a.status.prefix(12).description }
                if let exact, abs(value - exact) <= 1e-6 { return "exact" }
                if let rule, abs(value - rule) <= 1e-6 { return "rule" }
                if let checker, abs(value - checker) <= 1e-6 { return "checker" }
                return "other"
            }
            for plain in [true, false] {
                var answers: [String: G.Answer] = [:]
                for (setting, options) in G.settings {
                    answers[setting] = try await G.answer(model.lp, engine: Simplex(method), options, plain: plain)
                    tally.searches += 1
                }
                for (setting, found) in answers where found.status == "infeasible" && checker != nil {
                    againstTheChecker[setting, default: 0] += 1
                    if setting == "alone" || setting == "both" { G.write(model.lp, as: "knapsack-inf-\(seed)") }
                }
                for (with, without) in [("alone", "off"), ("both", "propagation")] {
                    guard let a = answers[with], let b = answers[without] else { continue }
                    kinds["\(without) \(kind(b)) -> \(with) \(kind(a))", default: 0] += 1
                    let label = "knapsack \(seed) plain \(plain) short \(model.short): \(without) \(b.status) \(b.value ?? .nan) "
                        + "(taken \(b.taken)), \(with) \(a.status) \(a.value ?? .nan); exact \(exact ?? .nan), rule \(rule ?? .nan), "
                        + "checker \(checker ?? .nan)"
                    if b.ended && !a.ended { tally.newFailures.append(label) }
                    if !G.agree(a, b) { tally.differ.append(label) }
                    if b.status == "optimal", let kept = b.value,
                       a.status == "infeasible" || (a.status == "optimal" && (a.value ?? G.inf) > kept + 1e-6) {
                        tally.lostToTheOption.append(label)
                        G.write(model.lp, as: "knapsack-\(seed)")
                    }
                }
            }
        }
        print("G2|edge knapsack \(method): models \(tally.models) searches \(tally.searches); differ \(tally.differ.count), "
            + "lost to the option \(tally.lostToTheOption.count), new failures \(tally.newFailures.count)")
        for (name, count) in kinds.sorted(by: { $0.key < $1.key }) { print("G2|edge knapsack \(method) kinds: \(name): \(count)") }
        print("G2|edge knapsack \(method): infeasible where the checker accepts a point, by setting: \(againstTheChecker.sorted { $0.key < $1.key })")
        for line in tally.lostToTheOption.prefix(10) { print("G2|edge knapsack \(method)! \(line)") }
        #expect(tally.lostToTheOption.isEmpty, "\(tally.lostToTheOption.count) searches: \(tally.lostToTheOption.prefix(2))")
        #expect(tally.newFailures.isEmpty, "\(tally.newFailures.prefix(2))")
    }

    /// The family the repairs of the default search were measured on
    /// (`ReviewTRE01Step3.planted`, mixed, at 0.9 of the tolerance; 1,000 seeds), default
    /// search, both engines: with `dualProofs` the search answers what it answers without.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func onThePlantedFamilyOfTheRepairsTheOptionLosesNothing(method: Simplex.Method) async throws {
        var tally = G.Tally()
        var taken = 0
        for seed in 1...G.cases(1000, debug: 100) {
            let lp = ReviewTRE01Step3.planted(seed: UInt64(seed), mixed: true).lp
            tally.models += 1
            var answers: [String: G.Answer] = [:]
            for (setting, options) in G.settings {
                answers[setting] = try await G.answer(lp, engine: Simplex(method), options, plain: false)
                tally.searches += 1
            }
            taken += answers["off"]?.taken ?? 0
            for (with, without) in [("alone", "off"), ("both", "propagation")] {
                guard let a = answers[with], let b = answers[without] else { continue }
                let label = "planted \(seed): \(without) \(b.status) \(b.value ?? .nan) (taken \(b.taken)), \(with) \(a.status) \(a.value ?? .nan)"
                if !b.ended { tally.failuresWithout += 1 }
                if b.ended && !a.ended { tally.newFailures.append(label) }
                if !G.agree(a, b) { tally.differ.append(label) }
                if b.status == "optimal", let kept = b.value,
                   a.status == "infeasible" || (a.status == "optimal" && (a.value ?? G.inf) > kept + 1e-6 * max(1, abs(kept))) {
                    tally.lostToTheOption.append(label)
                    G.write(lp, as: "planted-\(seed)")
                }
            }
        }
        print("G2|planted \(method): models \(tally.models) searches \(tally.searches); points taken by the final check's rule "
            + "without the option \(taken); differ \(tally.differ.count), lost to the option \(tally.lostToTheOption.count), "
            + "new failures \(tally.newFailures.count), failures without \(tally.failuresWithout)")
        for line in (tally.lostToTheOption + tally.newFailures + tally.differ).prefix(14) { print("G2|planted \(method)! \(line)") }
        #expect(tally.lostToTheOption.isEmpty, "\(tally.lostToTheOption.count) searches: \(tally.lostToTheOption.prefix(2))")
        #expect(tally.newFailures.isEmpty, "\(tally.newFailures.prefix(2))")
    }
}

// MARK: - What was found

/// What the review of the whole group found, each as a test of what should hold.
@Suite struct ReviewTRE02GroupFindingTests {
    typealias G = ReviewTRE02Group

    /// Models on which the engine's tolerance, the incumbent rule and the checker of §13.4
    /// differ by decades (`edgeCycle`: rows times 1e3 to 1e5, one side short by 1e-6 to
    /// 0.5e-7 times that factor). The search takes a leaf's point where the final check's
    /// rule passes it; the pooled rows, and the bounds `tightenExtra` takes from them, are
    /// made for the points `IncumbentRule` admits. With `dualProofs` alone a pooled row can
    /// only close a node (`propagateNode`: "the node goes to its LP as it came"); beside
    /// `nodePropagation` the bounds it tightens go into the node's LP as well. Which step
    /// loses the point is not established: on `edgeCycle(81)` the one pooled row holds at
    /// the lost point and does not close the box of its integers (the second test prints it).
    /// What should hold: a search with `nodePropagation` that returns a point returns one with
    /// `dualProofs` too, and an `.optimal` value does not get worse.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func besideNodePropagationTheOptionLosesNoPointTheFinalCheckAccepts(method: Simplex.Method) async throws {
        let out = try await G.edgeCycles(method: method, with: G.both, without: G.propagation)
        print("G2|edge cycle \(method), both against propagation: \(out.pairs) pairs, kind changed \(out.changed), "
            + "a point lost \(out.lostPoint.count), an optimal value worse \(out.worse.count), differ \(out.differ.count)")
        for (name, count) in out.kinds.sorted(by: { $0.key < $1.key }) { print("G2|edge cycle \(method) both/propagation kinds: \(name): \(count)") }
        for line in (out.lostPoint + out.worse).prefix(24) { print("G2|edge cycle \(method)! \(line)") }
        #expect(out.lostPoint.isEmpty, "\(out.lostPoint.count) of \(out.pairs) pairs: \(out.lostPoint.prefix(2))")
        #expect(out.worse.isEmpty, "\(out.worse.count) of \(out.pairs) pairs: \(out.worse.prefix(2))")
    }

    /// Two models of that family, with the reference's word. `edgeCycle(81)`: HiGHS 1.16.1 at
    /// its defaults answers optimal, -20.8999993272; the search with `nodePropagation` answers
    /// `.optimal` -20.9 (the point taken by the final check's rule, and the second search over
    /// the widened sides finds nothing better); with `dualProofs` too it answers `.infeasible`,
    /// with either node engine. `edgeCycle(26)`: HiGHS -26.3999999984, the search with
    /// `nodePropagation` -26.4, with `dualProofs` too `.optimal` -24.1 (dual node engine).
    /// What should hold: the answer with both options is the answer with `nodePropagation`.
    @Test func twoModelsThatHiGHSSolvesKeepTheirAnswerWithBothOptions() async throws {
        for method in [Simplex.Method.dual, .primal] {
            let without = try await G.answer(G.edgeCycle(81).lp, engine: Simplex(method), G.propagation)
            let with = try await G.answer(G.edgeCycle(81).lp, engine: Simplex(method), G.both)
            print("G2|cycle 81 \(method): propagation \(without.status) \(without.value ?? .nan) (\(without.nodes) nodes, \(without.closed) closed "
                + "before their LP, \(without.taken) taken by the final check's rule), both \(with.status) \(with.value ?? .nan) "
                + "(\(with.nodes) nodes, \(with.closed) closed before their LP)")
            #expect(without.status == "optimal" && abs((without.value ?? 0) + 20.9) < 1e-6, "the premise: \(without.status)")
            #expect(with.status != "infeasible", "cycle 81, \(method): \(with.status)")
            if let point = without.point {
                let note = try await G.atThePointOfTheOtherSearch(G.edgeCycle(81).lp, method: method, point: point)
                print("G2|cycle 81 \(method): \(note)")
            }
        }
        let without = try await G.answer(G.edgeCycle(26).lp, engine: Simplex(.dual), G.propagation)
        let with = try await G.answer(G.edgeCycle(26).lp, engine: Simplex(.dual), G.both)
        print("G2|cycle 26 dual: propagation \(without.status) \(without.value ?? .nan) (\(without.nodes) nodes, \(without.closed) closed "
            + "before their LP), both \(with.status) \(with.value ?? .nan) (\(with.nodes) nodes, \(with.closed) closed before their LP)")
        #expect(without.status == "optimal" && abs((without.value ?? 0) + 26.4) < 1e-6, "the premise: \(without.status)")
        #expect((with.value ?? G.inf) <= -26.4 + 1e-6, "cycle 26: \(with.status) \(with.value ?? .nan)")
        if let point = without.point {
            let note = try await G.atThePointOfTheOtherSearch(G.edgeCycle(26).lp, method: .dual, point: point)
            print("G2|cycle 26 dual: \(note)")
        }
    }

    /// Row TRE-02.8: "the pool is read from the tree's summary". The summary has two counts
    /// and no row: the group's test reads the pool from the tree itself, and a search through
    /// `BranchAndBound.solve` has no way to its rows at all.
    /// What should hold: the summary of a search that kept rows shows them.
    @Test func theTreesSummaryHoldsThePool() async throws {
        let found = try await DualProofTests.fromTheUpChild(DualProofTests.cycle(), engine: Simplex(.dual), options: G.alone)
        #expect(found.pool.rows.count == 1, "the premise: one row in the pool")
        let fields = Mirror(reflecting: found.summary).children
        #expect(
            fields.contains { "\(type(of: $0.value))".contains("DualProof") },
            "TreeSummary has \(fields.compactMap(\.label).filter { $0.lowercased().contains("proof") })")
    }

    /// The rows of the specification were not written again after the repair. TRE-02.5 says
    /// `tightenExtra` answers false "below `atLeast − τ`"; it is `atLeast − E` now, E the
    /// allowance of a row of the matrix. TRE-02.2 lists five stored properties and
    /// `fromRay(_ y:lp:)`; there is a sixth, `allowance`, and a third argument. TRE-02.3 says
    /// the constant falls by 1e-9·(1 + abs(constant)); it falls by the allowance and then by
    /// the larger of that and the coefficients' rounding.
    /// What should hold: a row says what its code does.
    @Test func theRowsOfTheSpecificationSayWhatTheRepairBuilt() throws {
        let text = try #require(
            G.source("SPECIFICATION-v0.2.md")
                ?? (try? String(contentsOfFile: "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md", encoding: .utf8)),
            "no specification beside the package")
        let rows = text.split(separator: "\n").filter { $0.hasPrefix("| TRE-02.") }
        func row(_ k: Int) -> Substring { rows.first { $0.hasPrefix("| TRE-02.\(k) ") } ?? "" }
        #expect(!row(5).contains("below `atLeast − τ`"), "TRE-02.5 still closes a box at one tolerance")
        #expect(row(2).contains("allowance"), "TRE-02.2 does not name the row's allowance")
        #expect(row(3).contains("allowance") || row(3).contains("rounding"), "TRE-02.3 knows one relaxation only")
        // What the code does, on the row's own example moved by 1.5 tolerances: the box stays.
        let lp = G.problem(c: [0, 0], xl: [0, 0], xu: [1.5, 1.5], integers: [], rows: [([(0, 1), (1, 1)], -G.inf, 10)])
        var propagator = LinearPropagator(lp, tolerances: .default)
        let holds = propagator.tightenExtra(columns: [0, 1], coefficients: [1, 1], atLeast: 3 + 1.5e-7)
        #expect(holds, "the premise")
    }
}
