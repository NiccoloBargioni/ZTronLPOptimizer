import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// Review of step TRE-02.1 (`NodeLPStrategy.infeasibilityRay`): what both suites share.
enum ReviewTRE02Step1 {
    static let inf = Double.infinity

    /// Two copies of `DualProofTests.cycle()` with no row and no column in common: columns 0 to
    /// 4 with the rows 0 to 2, columns 5 to 9 with the rows 3 to 5. The branch x ≥ 1 of the
    /// first copy (column 0) is infeasible by the rows 0 to 2 alone, that of the second (column
    /// 5) by the rows 3 to 5 alone.
    static func twoCycles() -> CompiledLP {
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for o in [0, 5] {
            rows.append(([(o + 2, 1), (o + 3, -1), (o, -2)], -1, inf))
            rows.append(([(o + 3, 1), (o + 4, -1), (o, -2)], -1, inf))
            rows.append(([(o + 4, 1), (o + 2, -1), (o, -2)], -1, inf))
        }
        return NodePropagationTests.problem(
            c: [-1, -1, 0, 0, 0, -1, -1, 0, 0, 0], xl: [Double](repeating: 0, count: 10),
            xu: [1, 1, 1000, 1000, 1000, 1, 1, 1000, 1000, 1000], integers: (0..<10).map { Int32($0) }, rows: rows)
    }

    /// What a run over many node LPs found.
    struct Tally: Sendable, CustomStringConvertible {
        var nodes = 0
        var infeasible = 0
        var withoutRay = 0
        var wrongLength = 0
        var passing = 0
        /// The rays that fail the check, and pass it once the multipliers that lean on a
        /// missing row bound are set to zero.
        var repairable = 0
        /// A ray reported although the node did not end infeasible.
        var strays = 0
        var rowsChecked = 0
        var pointsChecked = 0
        /// The largest amount a feasible point misses a ray's row by, against the sizes summed.
        var worstMiss = 0.0
        /// Node LPs that started on the factors the engine kept.
        var hotStarts = 0

        var description: String {
            "nodes \(nodes) infeasible \(infeasible) withoutRay \(withoutRay) wrongLength \(wrongLength) "
                + "passing \(passing) repairable \(repairable) strays \(strays) rows \(rowsChecked) points \(pointsChecked) "
                + "worst \(worstMiss) hot \(hotStarts)"
        }

        static func + (a: Tally, b: Tally) -> Tally {
            Tally(
                nodes: a.nodes + b.nodes, infeasible: a.infeasible + b.infeasible,
                withoutRay: a.withoutRay + b.withoutRay, wrongLength: a.wrongLength + b.wrongLength,
                passing: a.passing + b.passing, repairable: a.repairable + b.repairable, strays: a.strays + b.strays,
                rowsChecked: a.rowsChecked + b.rowsChecked, pointsChecked: a.pointsChecked + b.pointsChecked,
                worstMiss: max(a.worstMiss, b.worstMiss), hotStarts: a.hotStarts + b.hotStarts)
        }

        /// Reads what the engine reported after one node LP against that node's problem.
        mutating func read(_ ray: [Double]?, infeasible ended: Bool, lp: CompiledLP, changes: [BoundChange], points: [[Double]]) {
            nodes += 1
            guard ended else {
                if ray != nil { strays += 1 }
                return
            }
            infeasible += 1
            guard let ray else { withoutRay += 1; return }
            guard ray.count == lp.m else { wrongLength += 1; return }
            let node = lp.applying(changes)
            guard node.farkasCheck(ray).certifies else {
                var cleaned = ray
                for i in 0..<lp.m where !(ray[i] > 0 ? lp.rl[i] : lp.ru[i]).isFinite { cleaned[i] = 0 }
                if node.farkasCheck(cleaned).certifies { repairable += 1 }
                return
            }
            passing += 1
            rowsChecked += 1
            // The points of the problem searched: the presolve of a search moves bounds by the
            // costs too, and the cuts are derived inside those bounds.
            for x in points where (0..<lp.n).allSatisfy({ x[$0] >= lp.xl[$0] - 1e-6 && x[$0] <= lp.xu[$0] + 1e-6 }) {
                pointsChecked += 1
                worstMiss = max(worstMiss, ReviewTRE02Step1.miss(ray, lp: lp, at: x))
            }
        }
    }

    /// By how much `x` misses the row `(Aᵀy)·x ≥ Σ(y⁺·rl − y⁻·ru)`, against the sizes summed.
    /// Computed here, term by term; a multiplier the check reads as zero is left out, as the
    /// check does.
    static func miss(_ y: [Double], lp: CompiledLP, at x: [Double]) -> Double {
        let largest = y.map(abs).max() ?? 0
        var used = y
        var constant = 0.0, size = 1e-300
        for i in 0..<lp.m where y[i] != 0 {
            let side = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            if !side.isFinite {
                if abs(y[i]) > 1e-9 * largest { return .infinity }
                used[i] = 0
                continue
            }
            constant += y[i] * side
            size += abs(y[i] * side)
        }
        var activity = 0.0
        for j in 0..<lp.n {
            for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let term = used[Int(lp.a.rowIndex[k])] * lp.a.values[k] * x[j]
                activity += term
                size += abs(term)
            }
        }
        return (constant - activity) / size
    }

    /// Random node LPs of `lp` on ONE worker, each hot-started from the root or from the last
    /// optimal node, under one to four random bound changes; some with a cutoff, some with an
    /// iteration limit of 1.
    static func walk(
        _ engine: Simplex, _ lp: CompiledLP, seed: UInt64, nodes: Int, points: [[Double]] = []
    ) async throws -> Tally {
        var tally = Tally()
        var rng = SeededGenerator(seed: seed)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let best, _, _) = root.outcome else { return tally }
        var parent = root.state
        for _ in 0..<nodes {
            var changes: [BoundChange] = []
            for _ in 0..<rng.integer(in: 1...4) {
                let j = rng.integer(in: 0...(lp.n - 1))
                if changes.contains(where: { $0.column == Int32(j) }) { continue }
                let middle = lp.xl[j] + (lp.xu[j] - lp.xl[j]) * Double(rng.integer(in: 0...3)) / 3
                let up = rng.chance(0.5)
                changes.append(BoundChange(column: Int32(j), lower: up ? middle : lp.xl[j], upper: up ? lp.xu[j] : middle))
            }
            let kind = rng.integer(in: 0...9)
            let result = try await engine.solveNode(
                &worker, changes: changes, parent: parent, cutoff: kind == 0 ? best + 0.5 : nil,
                iterationLimit: kind == 1 ? 1 : 10_000, gate: &gate)
            var ended = false
            switch result.outcome {
            case .infeasible: ended = true
            case .optimal: parent = rng.chance(0.5) ? result.state : root.state
            default: break
            }
            tally.read(engine.infeasibilityRay(worker), infeasible: ended, lp: lp, changes: changes, points: points)
        }
        tally.hotStarts = worker.hotStarts
        return tally
    }

    /// 12 columns in [0, 1]·s_j and 10 rows with real coefficients, one-sided, around a planted
    /// point; row i is multiplied by 10^e with e drawn from [−spread, spread], and column j by
    /// the inverse of s_j, drawn the same way.
    static func stretched(_ seed: Int, spread: Int, columns stretchColumns: Bool = false, size: (m: Int, n: Int) = (10, 12)) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(90_000 + seed))
        func power() -> Double {
            var value = 1.0
            let e = spread == 0 ? 0 : rng.integer(in: -spread...spread)
            for _ in 0..<abs(e) { value *= e > 0 ? 10 : 0.1 }
            return value
        }
        let (m, n) = size
        let s = (0..<n).map { _ in stretchColumns ? power() : 1 }
        let planted = (0..<n).map { _ in Double(rng.integer(in: 0...1)) }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for _ in 0..<m {
            let r = power()
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(Swift.min(0.5, 6 / Double(n))) {
                let a = rng.uniform(in: 0.1...5) * (rng.chance(0.5) ? 1 : -1)
                entries.append((j, r * a / s[j]))
                activity += r * a * planted[j]
            }
            if entries.isEmpty { entries = [(0, r / s[0])]; activity = r * planted[0] }
            let slack = r * rng.uniform(in: 0...0.5)
            if rng.chance(0.5) { rows.append((entries, activity - slack, inf)) } else { rows.append((entries, -inf, activity + slack)) }
        }
        return NodePropagationTests.problem(
            c: (0..<n).map { rng.uniform(in: -5...5) / s[$0] }, xl: [Double](repeating: 0, count: n), xu: s,
            integers: [], rows: rows)
    }

    /// `Simplex` as the node engine of a search, with each node's ray read as soon as the node
    /// is solved.
    struct ReadingEngine: NodeLPStrategy {
        typealias State = Basis
        struct Worker: ~Copyable {
            var engine: SimplexEngine
            let lp: CompiledLP
        }

        actor Log {
            private(set) var tally = Tally()
            private(set) var rowCounts: Set<Int> = []
            func add(_ other: Tally, rows: Int) {
                tally = tally + other
                rowCounts.insert(rows)
            }
        }

        let inner: Simplex
        let points: [[Double]]
        let log = Log()

        func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
            try await inner.solve(problem, context: context)
        }
        func makeWorker(lp: CompiledLP, context: SolveContext) -> Worker {
            Worker(engine: inner.makeWorker(lp: lp, context: context), lp: lp)
        }
        func solveRoot(_ w: inout Worker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
            try await inner.solveRoot(&w.engine, gate: &gate)
        }
        func solveNode(
            _ w: inout Worker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
            gate: inout WorkGate
        ) async throws -> NodeLPResult<Basis> {
            let result = try await inner.solveNode(
                &w.engine, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
            var ended = false
            if case .infeasible = result.outcome { ended = true }
            var one = Tally()
            one.read(infeasibilityRay(w), infeasible: ended, lp: w.lp, changes: changes, points: points)
            await log.add(one, rows: w.lp.m)
            return result
        }
        func countedProbe(
            _ w: inout Worker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
        ) async throws -> ProbeResult {
            try await inner.countedProbe(&w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        }
        func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing Worker) -> SimplexAnalysis {
            inner.rootAnalysis(result, worker: worker.engine)
        }
        func infeasibilityRay(_ w: borrowing Worker) -> [Double]? { inner.infeasibilityRay(w.engine) }
    }

    /// The models 1 to 26 of the group's family with their feasible points, listed once.
    static let models: [(lp: CompiledLP, points: [[Double]])] = (1...26).map { seed in
        let lp = DualProofTests.model(seed)
        return (lp, IntegerEnumeration.feasiblePoints(of: lp) ?? [])
    }

    /// `lp` with two rows more, each `g·x ≤ the largest g·x of a feasible point` for a whole
    /// random g: rows like cuts, valid at every feasible point and tight at one.
    static func withCuts(_ lp: CompiledLP, points: [[Double]], seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: 500 + seed)
        var rows: [(columns: [Int32], coefficients: [Double], lower: Double, upper: Double)] = []
        for _ in 0..<2 {
            let g = (0..<lp.n).map { _ in Double(rng.integer(in: -3...3)) }
            let most = points.map { x in zip(g, x).map(*).reduce(0, +) }.max() ?? inf
            rows.append((columns: (0..<lp.n).map { Int32($0) }, coefficients: g, lower: -inf, upper: most))
        }
        return lp.appendingRows(rows)
    }

    /// 12 models of 30 rows and 30 columns whose rows are up to 10^12 apart (each scaled by
    /// 10^-6 to 10^6), 20 node LPs each, dual method and defaults.
    static func stretchedTally() async throws -> Tally {
        var tally = Tally()
        for seed in 1...12 {
            let lp = stretched(seed, spread: 6, size: (30, 30))
            tally = tally + (try await walk(Simplex(.dual), lp, seed: UInt64(seed), nodes: 20))
        }
        return tally
    }

    /// An infeasible node LP of `lp` on `worker`: the ray read after it.
    static func infeasibleNode(
        _ engine: Simplex, _ worker: inout SimplexEngine, _ changes: [BoundChange], from parent: Basis
    ) async throws -> [Double]? {
        var gate = WorkGate(deadline: .none)
        let result = try await engine.solveNode(
            &worker, changes: changes, parent: parent, cutoff: nil, iterationLimit: 10_000, gate: &gate)
        guard case .infeasible = result.outcome else {
            Issue.record("the node \(changes) is \(result.outcome)")
            return nil
        }
        return engine.infeasibilityRay(worker)
    }
}

// MARK: - Findings: red on the tree as it stands

@Suite struct ReviewTRE02Step1FindingTests {
    typealias R = ReviewTRE02Step1

    /// Finding 1. `InteriorPoint` solves its nodes with a dual simplex engine that ends an
    /// infeasible node with a ray (`theDualSimplexUnderInteriorPointHasTheRay` below), and
    /// reports none: with that node engine `SearchOptions.dualProofs` can keep no row. The
    /// requirement's doc gives `nil` to "an engine that has none to give".
    @Test func interiorPointReportsTheRayItsNodeEngineHas() async throws {
        let lp = DualProofTests.cycle()
        let engine = InteriorPoint()
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        _ = try await engine.solveNode(
            &worker, changes: DualProofTests.up, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
        let ray = engine.infeasibilityRay(worker) ?? []
        #expect(lp.applying(DualProofTests.up).farkasCheck(ray).certifies)
    }

    /// Finding 2. On rows of very different scales a ray that certified in the engine's scaled
    /// space fails the check on the node's problem as given, by a multiplier of rounding size
    /// on a side the row does not have, which the row's scale factor lifts above the check's
    /// 1e-9. Every one passes once those multipliers are zero
    /// (`theRaysThatFailPassWithoutTheirRounding`).
    @Test func everyRayPassesTheCheckOnRowsOfVeryDifferentScales() async throws {
        let tally = try await R.stretchedTally()
        #expect(tally.passing == tally.infeasible, "\(tally)")
    }

    /// Finding 3. "One multiplier for each row of the problem the worker was made for, in that
    /// problem's own units": a problem that arrives with scale factors gets the ray in the
    /// units it had before them.
    @Test func theRayIsInTheUnitsOfTheProblemHandedOver() async throws {
        let lp = Scaler.apply(
            Scaling(rows: [1024, 1, 1.0 / 1024], columns: [1, 1, 1, 1, 1]), to: DualProofTests.cycle())
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let ray = try await R.infeasibleNode(engine, &worker, DualProofTests.up, from: root.state)
        #expect(lp.applying(DualProofTests.up).farkasCheck(ray ?? []).certifies, "\(String(describing: ray))")
    }
}

// MARK: - Confirmations: green on the tree as it stands

@Suite struct ReviewTRE02Step1ConfirmationTests {
    typealias R = ReviewTRE02Step1

    /// The first copy's branch and the second's, turn by turn on one worker: each ray leans on
    /// the rows of its own node's reason and on none of the other's.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func eachRayIsOfItsOwnNode(_ method: Simplex.Method) async throws {
        let lp = R.twoCycles()
        let engine = Simplex(method)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        #expect(engine.infeasibilityRay(worker) == nil, "a ray before the first run")
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        for turn in 0..<6 {
            let second = turn % 2 == 1
            let changes = [BoundChange(column: second ? 5 : 0, lower: 1, upper: 1)]
            let ray = try await R.infeasibleNode(engine, &worker, changes, from: root.state) ?? []
            #expect(ray.count == 6)
            #expect(lp.applying(changes).farkasCheck(ray).certifies)
            let own = second ? ray.suffix(3) : ray.prefix(3)
            let other = second ? ray.prefix(3) : ray.suffix(3)
            #expect(own.allSatisfy { $0 > 0.1 }, "\(ray)")
            #expect(other.allSatisfy { abs($0) < 1e-9 }, "\(ray)")
        }
        #expect(worker.hotStarts > 0)
    }

    /// After an infeasible node with its ray, a run that ends any other way leaves none:
    /// at the cutoff, at the iteration limit, stopped, in a numerical failure, optimal, and
    /// with crossed bounds. The group's test has the last two.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func noOtherEndLeavesTheRayOfAnEarlierNode(_ method: Simplex.Method) async throws {
        let lp = R.twoCycles()
        let engine = Simplex(method)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let up = [BoundChange(column: 0, lower: 1, upper: 1)]
        let down = [BoundChange(column: 0, lower: 0, upper: 0)]
        var seen: [String] = []
        for end in ["cutoff", "limit", "stopped", "failure", "optimal", "crossed"] {
            if end == "cutoff" && method == .primal { continue }
            let before = try await R.infeasibleNode(engine, &worker, up, from: root.state)
            #expect(before != nil)
            var own = WorkGate(deadline: .none)
            var changes = down
            var cutoff: Double? = nil
            var limit = 10_000
            switch end {
            case "cutoff": cutoff = -100
            case "limit": limit = 0
            case "stopped":
                let flag = StopFlag()
                flag.set()
                own.stopFlag = flag
            case "failure":
                changes = up
                worker.faults.rejectedCertificates = 2
            case "crossed": changes = [BoundChange(column: 2, lower: 5, upper: 4)]
            default: break
            }
            do {
                let result = try await engine.solveNode(
                    &worker, changes: changes, parent: root.state, cutoff: cutoff, iterationLimit: limit, gate: &own)
                switch (end, result.outcome) {
                case ("cutoff", .cutoff), ("limit", .limit), ("failure", .limit), ("optimal", .optimal), ("crossed", .infeasible):
                    seen.append(end)
                default: Issue.record("\(method), \(end): \(result.outcome)")
                }
            } catch is StopSignal {
                #expect(end == "stopped")
                seen.append(end)
            }
            #expect(engine.infeasibilityRay(worker) == nil, "\(method): a ray after \(end)")
        }
        #expect(seen.count == (method == .dual ? 6 : 5), "\(seen)")
    }

    /// An "infeasible" whose first ray is refused is decided by the other method from the
    /// all-logical basis: the ray reported is that method's, and passes.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theSecondOpinionsRayIsTheOneReported(_ method: Simplex.Method) async throws {
        let lp = DualProofTests.cycle(scale: [1000, 1, 0.001])
        let engine = Simplex(method)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        worker.faults.rejectedCertificates = 1
        let ray = try await R.infeasibleNode(engine, &worker, DualProofTests.up, from: root.state)
        let warnings = worker.lastOutcome?.warnings ?? []
        #expect(warnings.contains { $0.contains("the other method") || $0.contains("method decides") })
        #expect(lp.applying(DualProofTests.up).farkasCheck(ray ?? []).certifies)
    }

    /// A probe is a run of the worker like any other: the ray after it is the probe's.
    @Test func aProbesRayReplacesTheNodes() async throws {
        let lp = R.twoCycles()
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        _ = try await R.infeasibleNode(engine, &worker, [BoundChange(column: 0, lower: 1, upper: 1)], from: root.state)
        let second = [BoundChange(column: 5, lower: 1, upper: 1)]
        let probe = try await engine.countedProbe(
            &worker, changes: second, parent: root.state, iterationLimit: 1_000, gate: &gate)
        #expect(probe.bound == .infinity)
        let ray = engine.infeasibilityRay(worker) ?? []
        #expect(lp.applying(second).farkasCheck(ray).certifies)
        _ = try await engine.countedProbe(
            &worker, changes: [BoundChange(column: 5, lower: 0, upper: 0)], parent: root.state, iterationLimit: 1_000,
            gate: &gate)
        #expect(engine.infeasibilityRay(worker) == nil)
    }

    /// More than 300 infeasible node LPs a configuration, on 26 models, each on one kept
    /// worker: every ray has the rows' length and passes the check on the node's problem, and
    /// its row holds at every feasible point of the model, listed by enumeration.
    @Test(arguments: [
        Simplex(.dual), Simplex(.primal), Simplex(.dual, scaling: .none), Simplex(.primal, scaling: .none),
        Simplex(.dual, perturbation: .always), Simplex(.primal, perturbation: .always),
    ])
    func everyRayPassesAndItsRowHoldsAtEveryFeasiblePoint(_ engine: Simplex) async throws {
        var tally = R.Tally()
        for (index, model) in R.models.enumerated() {
            #expect(!model.points.isEmpty)
            tally = tally + (try await R.walk(engine, model.lp, seed: UInt64(index + 1), nodes: 48, points: model.points))
        }
        print("TALLY \(engine.engineName) \(engine.scaling) \(engine.perturbation): \(tally)")
        #expect(tally.infeasible >= 300, "\(tally)")
        #expect(tally.passing == tally.infeasible, "\(tally)")
        #expect(tally.strays == 0, "\(tally)")
        #expect(tally.pointsChecked > 1_000, "\(tally)")
        #expect(tally.worstMiss < 1e-12, "\(tally)")
        #expect(tally.hotStarts > 0, "\(tally)")
    }

    /// The same with two rows appended as the cut loop appends its own, and under a
    /// maximization: one entry for each row, the appended ones among them.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theRayCoversAppendedRowsAndAMaximization(_ method: Simplex.Method) async throws {
        var tally = R.Tally()
        for (index, model) in R.models.enumerated() {
            let cut = R.withCuts(model.lp, points: model.points, seed: UInt64(index))
            let lp = CompiledLP(
                a: cut.a, c: cut.c, sense: .maximize, xl: cut.xl, xu: cut.xu, rl: cut.rl, ru: cut.ru,
                integerColumns: cut.integerColumns)
            #expect(lp.m == model.lp.m + 2)
            tally = tally + (try await R.walk(Simplex(method), lp, seed: UInt64(index + 1), nodes: 24, points: model.points))
        }
        print("TALLY appended \(method): \(tally)")
        #expect(tally.infeasible >= 150, "\(tally)")
        #expect(tally.passing == tally.infeasible && tally.strays == 0, "\(tally)")
        #expect(tally.worstMiss < 1e-12, "\(tally)")
    }

    /// The rays the nodes of whole searches leave, read as step 6 reads them: right after
    /// `solveNode`, with the probes, the dives and the retries of the search on the same
    /// worker.
    @Test func theRaysOfWholeSearchesPass() async throws {
        for (name, method, cuts, options, threads) in [
            ("dual", Simplex.Method.dual, Cuts.none, SearchOptions.none, 1), ("primal", .primal, .none, .none, 1),
            ("dual, cuts", .dual, Cuts(maxRounds: 1), .none, 1),
            ("dual, 4 threads", .dual, .none, .none, 4),
        ] {
            var tally = R.Tally()
            for model in R.models {
                let engine = R.ReadingEngine(inner: Simplex(method), points: model.points)
                var context = SolveContext()
                context.threads = threads
                let analysis = try await BranchAndBound(
                    engine: engine, cuts: cuts, search: options, deterministic: threads == 1
                ).solve(model.lp, context: context)
                let least = model.points.map { x in zip(model.lp.c, x).map(*).reduce(0, +) }.min() ?? R.inf
                #expect(abs((analysis.objectiveValue ?? R.inf) - least) < 1e-6, "\(name): \(analysis.status)")
                tally = tally + (await engine.log.tally)
            }
            print("TALLY search \(name): \(tally)")
            #expect(tally.passing == tally.infeasible && tally.strays == 0, "\(name): \(tally)")
            #expect(tally.worstMiss < 1e-12, "\(name): \(tally)")
            if cuts == .none { #expect(tally.infeasible > 0, "\(name): \(tally)") }
        }
    }

    /// The other half of finding 1: the engine under `InteriorPoint` has the ray.
    @Test func theDualSimplexUnderInteriorPointHasTheRay() async throws {
        let lp = DualProofTests.cycle()
        let engine = InteriorPoint()
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        _ = try await engine.solveNode(
            &worker, changes: DualProofTests.up, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
        let ray = worker.engine.lastOutcome?.dualRay ?? []
        #expect(lp.applying(DualProofTests.up).farkasCheck(ray).certifies)
    }

    /// The other half of finding 2: most rays pass there too, and each that fails does so by
    /// its rounding on sides the rows do not have. It costs rows, never a wrong one.
    @Test func theRaysThatFailPassWithoutTheirRounding() async throws {
        let tally = try await R.stretchedTally()
        print("TALLY stretched: \(tally)")
        #expect(tally.wrongLength == 0 && tally.withoutRay == 0 && tally.strays == 0, "\(tally)")
        #expect(tally.passing + tally.repairable == tally.infeasible, "\(tally)")
        #expect(Double(tally.passing) >= 0.8 * Double(tally.infeasible), "\(tally)")
    }
}
