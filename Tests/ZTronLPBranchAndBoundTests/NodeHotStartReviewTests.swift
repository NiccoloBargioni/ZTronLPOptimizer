import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound
@testable import ZTronLPSimplex

private let inf = Double.infinity

/// What the engines of one search did at the starts of its LPs, read from the engines' own
/// counters (`SimplexEngine.hotStarts`, `coldStarts`) and from the outcome of each run.
actor StartTally {
    struct Kind: Sendable {
        var runs = 0
        var hot = 0
        var cold = 0
        var iterations = 0
        var refactorizations = 0
        /// The runs by start ("hot", "cold"), whether they pivoted ("still", "pivoting"), their
        /// ending and the factorizations they built: "hot pivoting optimal 1" → how many.
        var histogram: [String: Int] = [:]
        /// The runs whose parent basis did not fit the engine's LP (the engine's warning).
        var misfits = 0

        var hotShare: Double { runs == 0 ? 0 : Double(hot) / Double(runs) }
        var refactorizationsPerRun: Double { runs == 0 ? 0 : Double(refactorizations) / Double(runs) }

        /// The runs whose key starts with `prefix`, and the factorizations they built.
        func total(_ prefix: String) -> (runs: Int, refactorizations: Int) {
            var result = (runs: 0, refactorizations: 0)
            for (key, count) in histogram where key.hasPrefix(prefix + " ") || key == prefix {
                result.runs += count
                result.refactorizations += count * (Int(key.split(separator: " ").last ?? "0") ?? 0)
            }
            return result
        }

        mutating func merge(_ other: Kind) {
            runs += other.runs
            hot += other.hot
            cold += other.cold
            iterations += other.iterations
            refactorizations += other.refactorizations
            misfits += other.misfits
            for (key, count) in other.histogram { histogram[key, default: 0] += count }
        }
    }

    private(set) var nodes = Kind()
    private(set) var probes = Kind()

    /// The state the last node LP returned, and the engine calls since. Read only of a search
    /// with one worker, where "the last node LP" is the one the worker solved last.
    private var lastState: Basis? = nil
    private var probesSince = 0
    /// Node LPs whose parent is the state of the node LP solved just before them: a worker
    /// going from a node into its child. How many, how many of them started hot, and the same
    /// for those with no probe between the two.
    private(set) var steps = (all: 0, hot: 0, unprobed: 0, unprobedHot: 0)

    /// Before a node LP: whether its parent is the state the last node LP returned, and how
    /// many probes ran since.
    func stepInto(_ parent: Basis) -> (follows: Bool, probes: Int) { (lastState == parent, probesSince) }

    func noteProbe() { probesSince += 1 }

    func noteNode(state: Basis, followed: Bool, probesBetween: Int, hot: Bool) {
        if followed {
            steps.all += 1
            if hot { steps.hot += 1 }
            if probesBetween == 0 {
                steps.unprobed += 1
                if hot { steps.unprobedHot += 1 }
            }
        }
        lastState = state
        probesSince = 0
    }

    func add(probe: Bool, hot: Int, cold: Int, iterations: Int, refactorizations: Int, ending: String, misfit: Bool) {
        var kind = probe ? probes : nodes
        kind.runs += 1
        kind.hot += hot
        kind.cold += cold
        kind.iterations += iterations
        kind.refactorizations += refactorizations
        if misfit { kind.misfits += 1 }
        let start = hot > 0 ? "hot" : (cold > 0 ? "cold" : "neither")
        kind.histogram["\(start) \(iterations > 0 ? "pivoting" : "still") \(ending) \(refactorizations)", default: 0] += 1
        if probe { probes = kind } else { nodes = kind }
    }
}

/// `Simplex` as a node engine, every call forwarded unchanged, with a switch and a meter that
/// the package does not have: `forceCold` drops the engine's factorization before every node
/// LP and every probe, so that each starts by loading its parent's basis and factoring it
/// (`prepare`'s cold path, and not the shortcut of `loadBasis` either); `tally` counts what the
/// engines did. With `forceCold` off and no tally it is the search of `Simplex` itself, which
/// `theObservedEngineIsTheSearchOfSimplexItself` checks.
struct ObservedSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner: Simplex
    var forceCold = false
    var tally: StartTally? = nil

    /// The name of `inner`, so that the events of a search are those of `Simplex` to the letter.
    var engineName: String { inner.engineName }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    static func ending(_ status: SimplexOutcome.Status?) -> String {
        switch status {
        case .optimal: return "optimal"
        case .infeasible: return "infeasible"
        case .unbounded: return "unbounded"
        case .cutoff: return "cutoff"
        case .iterationLimit: return "limit"
        case .numericalFailure: return "failure"
        case .stopped: return "stopped"
        case nil: return "none"
        }
    }

    /// Whether the run was handed a basis that does not number the engine's columns.
    static func misfit(_ outcome: SimplexOutcome?) -> Bool {
        outcome?.warnings.contains { $0.contains("does not fit the problem") } ?? false
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        if forceCold { w.hasFactor = false }
        let (hot, cold) = (w.hotStarts, w.coldStarts)
        let step = await tally?.stepInto(parent)
        let result = try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        if let tally {
            await tally.add(
                probe: false, hot: w.hotStarts - hot, cold: w.coldStarts - cold, iterations: result.iterations,
                refactorizations: w.lastOutcome?.refactorizations ?? 0, ending: Self.ending(w.lastOutcome?.status),
                misfit: Self.misfit(w.lastOutcome))
            await tally.noteNode(
                state: result.state, followed: step?.follows ?? false, probesBetween: step?.probes ?? 0, hot: w.hotStarts > hot)
        }
        return result
    }

    func probe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        try await countedProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate).bound
    }

    func countedProbe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        if forceCold { w.hasFactor = false }
        let (hot, cold) = (w.hotStarts, w.coldStarts)
        let result = try await simplexProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        if let tally {
            await tally.add(
                probe: true, hot: w.hotStarts - hot, cold: w.coldStarts - cold, iterations: result.iterations,
                refactorizations: w.lastOutcome?.refactorizations ?? 0, ending: Self.ending(w.lastOutcome?.status),
                misfit: Self.misfit(w.lastOutcome))
            await tally.noteProbe()
        }
        return result
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// The closing review of group SPX-04 (the node hot start, specification v0.2 §5.11): what the
/// consumers of the hot start do with it, in whole searches.
@Suite struct NodeHotStartReviewTests {
    // MARK: - Models

    /// Set covering: every row asks for one of two to four columns, costs 1 to 4. Its LPs are
    /// degenerate and have many optima of equal cost.
    static func setCovering(rows m: Int, columns n: Int, seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m {
            var chosen: [Int] = []
            let size = rng.integer(in: 2...4)
            while chosen.count < size {
                let j = rng.integer(in: 0...(n - 1))
                if !chosen.contains(j) { chosen.append(j) }
            }
            for j in chosen.sorted() { entries.append((i, j, 1)) }
        }
        let cost = (0..<n).map { _ in Double(rng.integer(in: 1...4)) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: cost,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: 1, count: m), ru: [Double](repeating: inf, count: m),
            integerColumns: (0..<n).map { Int32($0) })
    }

    /// Vertex cover on a random graph: every row is an edge and asks for one of its two ends,
    /// costs 1 to 3, or 1 throughout (`unitCosts`: every column at one half is then an optimum
    /// of the LP, and it is one of many). The LP is degenerate and has many optima of equal
    /// cost.
    static func vertexCover(vertices n: Int, edges m: Int, seed: UInt64, unitCosts: Bool = false) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        var entries: [(row: Int, col: Int, value: Double)] = []
        var seen: [[Int]] = []
        while seen.count < m {
            let a = rng.integer(in: 0...(n - 1))
            let b = rng.integer(in: 0...(n - 1))
            let edge = [min(a, b), max(a, b)]
            if a == b || seen.contains(edge) { continue }
            entries.append((seen.count, edge[0], 1))
            entries.append((seen.count, edge[1], 1))
            seen.append(edge)
        }
        let cost = (0..<n).map { _ in unitCosts ? 1 : Double(rng.integer(in: 1...3)) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: cost,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: 1, count: m), ru: [Double](repeating: inf, count: m),
            integerColumns: (0..<n).map { Int32($0) })
    }

    /// Equalities through a planted point of [0, 3]ⁿ: many children have no point.
    static func plantedEqualities(rows m: Int, columns n: Int, seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        var entries: [(row: Int, col: Int, value: Double)] = []
        let planted = (0..<n).map { _ in Double(rng.integer(in: 0...3)) }
        var side = [Double](repeating: 0, count: m)
        for i in 0..<m {
            for j in 0..<n where rng.chance(0.6) {
                let v = Double(rng.integer(in: 1...9))
                entries.append((i, j, v))
                side[i] += v * planted[j]
            }
        }
        let cost = (0..<n).map { _ in Double(rng.integer(in: -5...9)) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: cost,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 3, count: n), rl: side, ru: side,
            integerColumns: (0..<n).map { Int32($0) })
    }

    /// How many seeds a test takes: fewer in a debug build, where a search is some thirty
    /// times slower.
    static func seeds(release: UInt64, debug: UInt64) -> UInt64 {
        #if DEBUG
        return debug
        #else
        return release
        #endif
    }

    struct Model: Sendable, CustomStringConvertible {
        let name: String
        let lp: CompiledLP
        /// Whether every objective value of an integer point is a whole number, so that two
        /// searches that both end optimal must report the same number to the last bit.
        let exact: Bool
        var description: String { name }
    }

    static func models(seeds: ClosedRange<UInt64>) -> [Model] {
        var result: [Model] = []
        for seed in seeds {
            result.append(Model(name: "binary 8x24 #\(seed)", lp: InstanceGenerator.randomMILP(rows: 8, columns: 24, seed: seed, upper: 1), exact: true))
            result.append(Model(name: "integer 6x16 #\(seed)", lp: InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 3), exact: true))
            result.append(
                Model(
                    name: "mixed 8x24 #\(seed)",
                    lp: InstanceGenerator.randomMILP(
                        rows: 8, columns: 24, seed: seed, integerFraction: 0.5, upper: 3, integralData: false),
                    exact: false))
            result.append(Model(name: "covering 24x18 #\(seed)", lp: setCovering(rows: 24, columns: 18, seed: seed), exact: true))
            result.append(Model(name: "vertex cover 20/45 #\(seed)", lp: vertexCover(vertices: 20, edges: 45, seed: seed), exact: true))
            result.append(Model(name: "unit vertex cover 22/60 #\(seed)", lp: vertexCover(vertices: 22, edges: 60, seed: seed, unitCosts: true), exact: true))
            result.append(Model(name: "equalities 3x10 #\(seed)", lp: plantedEqualities(rows: 3, columns: 10, seed: seed), exact: true))
        }
        return result
    }

    // MARK: - One search

    struct Run: Sendable {
        var status: SolveStatus
        var objective: Double?
        var bound: Double?
        var nodes: Int
        var lpIterations: Int
        var nodeStarts = StartTally.Kind()
        var probeStarts = StartTally.Kind()
    }

    struct Setting: Sendable, CustomStringConvertible {
        var method: Simplex.Method
        var cuts: Bool
        var branching: BranchingRule
        var deterministic: Bool
        var threads: Int
        var description: String {
            "\(method) cuts \(cuts ? "on" : "off") \(branching) \(deterministic ? "deterministic" : "free") threads \(threads)"
        }
    }

    static func run(_ lp: CompiledLP, _ setting: Setting, cold: Bool) async throws -> Run {
        let tally = StartTally()
        var context = SolveContext()
        context.threads = setting.threads
        let engine = ObservedSimplex(inner: Simplex(setting.method), forceCold: cold, tally: tally)
        let analysis = try await BranchAndBound(
            engine: engine, branching: setting.branching, cuts: setting.cuts ? .default : .none,
            deterministic: setting.deterministic, seed: 7
        ).solve(lp, context: context)
        return Run(
            status: analysis.status, objective: analysis.objectiveValue, bound: analysis.bound,
            nodes: analysis.nodesProcessed, lpIterations: analysis.lpIterations, nodeStarts: await tally.nodes,
            probeStarts: await tally.probes)
    }

    // MARK: - The observer changes nothing

    /// Control for every test below: with the switch off, the search through `ObservedSimplex`
    /// is the search of `Simplex`, bit for bit and event for event.
    @Test(arguments: [Simplex.Method.primal, .dual])
    func theObservedEngineIsTheSearchOfSimplexItself(_ method: Simplex.Method) async throws {
        for model in Self.models(seeds: 1...2) {
            for cuts in [Cuts.none, .default] {
                let plain = try await DeterminismAcrossThreadsTests.fingerprint(
                    BranchAndBound(engine: Simplex(method), cuts: cuts, deterministic: true, seed: 7), model.lp, threads: 1)
                let observed = try await DeterminismAcrossThreadsTests.fingerprint(
                    BranchAndBound(
                        engine: ObservedSimplex(inner: Simplex(method), tally: StartTally()), cuts: cuts, deterministic: true,
                        seed: 7), model.lp, threads: 1)
                let differing = zip(plain, observed).filter { $0 != $1 }
                #expect(differing.isEmpty, "\(model), \(method): \(differing.map { "\($0.0.prefix(80)) | \($0.1.prefix(80))" })")
            }
        }
    }

    // MARK: - Whole searches, hot against cold

    static let settings: [Setting] = {
        var all: [Setting] = []
        for method in [Simplex.Method.dual, .primal] {
            for cuts in [false, true] {
                for branching in [BranchingRule.pseudocost(reliability: 4), .mostFractional] {
                    all.append(Setting(method: method, cuts: cuts, branching: branching, deterministic: true, threads: 1))
                    all.append(Setting(method: method, cuts: cuts, branching: branching, deterministic: true, threads: 4))
                    all.append(Setting(method: method, cuts: cuts, branching: branching, deterministic: false, threads: 4))
                }
            }
        }
        return all
    }()

    /// The same searches with the hot start as built and with every node LP and every probe
    /// started cold (the factorization dropped before each): 7 kinds of model, 6 of each (2 in
    /// a debug build: 1,008 pairs of searches, or 336), both
    /// simplex methods, cuts off and on, two branching rules, one thread and four, the
    /// deterministic mode and the free one. Both searches end optimal; on models with whole
    /// numbers for data they report the same objective to the last bit, on the others within
    /// the gap; and the bound of each search is at or below the objective of the other, so
    /// neither start gives a bound that the other's answer refutes (for a maximization, at or
    /// above). Node counts need not be equal; the lines say what they are.
    @Test(arguments: NodeHotStartReviewTests.models(seeds: 1...NodeHotStartReviewTests.seeds(release: 6, debug: 2)))
    func aSearchAnswersTheSameWithEveryStartCold(_ model: Model) async throws {
        for setting in Self.settings {
            let hot = try await Self.run(model.lp, setting, cold: false)
            let cold = try await Self.run(model.lp, setting, cold: true)
            let label = "\(model), \(setting)"
            print(
                "HOTCOLD | \(label) | hot \(hot.status) \(hot.objective.map { "\($0)" } ?? "nil") bound \(hot.bound.map { "\($0)" } ?? "nil") nodes \(hot.nodes) its \(hot.lpIterations) starts \(hot.nodeStarts.hot)/\(hot.nodeStarts.runs) probes \(hot.probeStarts.hot)/\(hot.probeStarts.runs) | cold \(cold.status) \(cold.objective.map { "\($0)" } ?? "nil") bound \(cold.bound.map { "\($0)" } ?? "nil") nodes \(cold.nodes) its \(cold.lpIterations) starts \(cold.nodeStarts.hot)/\(cold.nodeStarts.runs)")
            #expect(cold.nodeStarts.hot == 0 && cold.probeStarts.hot == 0, "\(label): the cold search started hot")
            #expect(hot.nodeStarts.misfits + hot.probeStarts.misfits + cold.nodeStarts.misfits + cold.probeStarts.misfits == 0, "\(label): a parent basis did not fit")
            #expect(hot.status == .optimal && cold.status == .optimal, "\(label): \(hot.status) hot, \(cold.status) cold")
            guard let a = hot.objective, let b = cold.objective, let boundA = hot.bound, let boundB = cold.bound else {
                Issue.record("\(label): no objective or no bound")
                continue
            }
            if model.exact {
                #expect(a == b, "\(label): \(a) hot, \(b) cold")
            } else {
                #expect(abs(a - b) <= 1e-4 * max(1, abs(b)), "\(label): \(a) hot, \(b) cold")
            }
            // In the sense of the model: the bound of a maximization is at or above its objective.
            let sign: Double = model.lp.sense == .maximize ? -1 : 1
            let slack = 1e-9 * max(1, abs(a))
            #expect(sign * boundA <= sign * b + slack && sign * boundA <= sign * a + slack, "\(label): the hot bound \(boundA), objectives \(a) hot and \(b) cold")
            #expect(sign * boundB <= sign * a + slack && sign * boundB <= sign * b + slack, "\(label): the cold bound \(boundB), objectives \(a) hot and \(b) cold")
        }
    }

    // MARK: - Determinism (specification v0.2 §3.2)

    /// Twenty `deterministic: true` searches of one model are one search, whatever the thread
    /// count: 1, 2, 4 and 8 threads, five runs each. Harder than `DeterminismAcrossThreadsTests`
    /// on the points where the hot start could tell: models whose LPs are degenerate and have
    /// many optima (covering, vertex cover, equalities), both simplex methods, cuts off and
    /// on, and with strong branching, whose probes run on private engines dealt by the thread
    /// count, where a probe starts hot or cold after the probe before it. The fingerprint is
    /// that suite's: status, objective, bound, the solution, the nodes, the LP iterations, the
    /// cut summary, the incumbent history and every event. 21 models (7 in a debug build),
    /// 8 settings each: 3,360 searches, or 1,120.
    @Test(arguments: NodeHotStartReviewTests.models(seeds: 1...NodeHotStartReviewTests.seeds(release: 3, debug: 1)))
    func twentyDeterministicRunsOverFourThreadCountsAreOneSearch(_ model: Model) async throws {
        for method in [Simplex.Method.dual, .primal] {
            for cuts in [Cuts.none, .default] {
                for branching in [BranchingRule.pseudocost(reliability: 4), .strong(candidates: 8)] {
                    let strategy = BranchAndBound(
                        engine: Simplex(method), branching: branching, cuts: cuts, deterministic: true, seed: 7)
                    let label = "\(model), \(method), cuts \(cuts.anyFamilyOn ? "on" : "off"), \(branching)"
                    let first = try await DeterminismAcrossThreadsTests.fingerprint(strategy, model.lp, threads: 1)
                    var differing: [String] = []
                    for run in 1..<20 {
                        let threads = [1, 2, 4, 8][run % 4]
                        let other = try await DeterminismAcrossThreadsTests.fingerprint(strategy, model.lp, threads: threads)
                        if other.count != first.count { differing.append("run \(run), \(threads) threads: \(other.count) lines for \(first.count)") }
                        for (a, b) in zip(first, other) where a != b {
                            differing.append("run \(run), \(threads) threads: \(a.prefix(70)) | \(b.prefix(70))")
                        }
                    }
                    #expect(differing.isEmpty, "\(label): \(differing.prefix(4))")
                }
            }
        }
    }

    // MARK: - The cost of a hot start (§13.17 item 55 (g))

    static func describe(_ kind: StartTally.Kind) -> String {
        kind.histogram.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: "; ")
    }

    /// The node LPs of whole searches whose node engine concludes as `conclusion` says: the
    /// dual node engine, no cuts, the default branching, one worker, over the small families
    /// and, where the corpus is fetched, six MIPLIB 3 models (one, `p0033`, in a debug build).
    /// The lines give the counts, each with `label`: the share of hot starts and the
    /// factorizations per node LP, per hot one and per cold one.
    static func costOfTheNodeLPs(
        _ conclusion: Simplex.Conclusion, label: String
    ) async throws -> (all: StartTally.Kind, fetched: Int) {
        var models = Self.models(seeds: 1...3)
        var fetched = 0
        #if DEBUG
        let corpus = ["p0033"]
        #else
        let corpus = ["p0033", "flugpl", "egout", "stein27", "misc03", "p0201"]
        #endif
        for name in corpus {
            if let lp = try Corpora.loadMIPLIB3(name) {
                models.append(Model(name: "miplib3 \(name)", lp: lp, exact: false))
                fetched += 1
            }
        }
        var all = StartTally.Kind()
        var perFamily: [String: StartTally.Kind] = [:]
        for model in models {
            let tally = StartTally()
            var context = SolveContext()
            context.threads = 1
            context.timeLimit = 120
            let analysis = try await BranchAndBound(
                engine: ObservedSimplex(inner: Simplex(.dual, conclusion: conclusion), tally: tally), cuts: .none,
                deterministic: true, seed: 7
            ).solve(model.lp, context: context)
            let nodes = await tally.nodes
            let family = model.name.hasPrefix("miplib3") ? model.name : String(model.name.split(separator: "#")[0]).trimmingCharacters(in: .whitespaces)
            perFamily[family, default: StartTally.Kind()].merge(nodes)
            all.merge(nodes)
            if model.name.hasPrefix("miplib3") {
                print("COST | \(label) | \(model.name) | \(analysis.status) nodes \(analysis.nodesProcessed) | node LPs \(nodes.runs) hot \(nodes.hot) | factorizations \(nodes.refactorizations) | iterations \(nodes.iterations)")
            }
        }
        for (family, kind) in perFamily.sorted(by: { $0.key < $1.key }) {
            let hotPivoting = kind.total("hot pivoting")
            let cold = kind.total("cold pivoting")
            print(
                "COSTFAMILY | \(label) | \(family) | node LPs \(kind.runs) hot \(kind.hot) share \(kind.hotShare) | factorizations per node LP \(kind.refactorizationsPerRun) | hot pivoting \(hotPivoting.runs) built \(hotPivoting.refactorizations) | cold pivoting \(cold.runs) built \(cold.refactorizations) | iterations \(kind.iterations)")
        }
        let (hot, cold) = (all.total("hot"), all.total("cold"))
        print("COSTALL | \(label) | fetched \(fetched) | node LPs \(all.runs) hot \(all.hot) share \(all.hotShare) | factorizations \(all.refactorizations) per node LP \(all.refactorizationsPerRun) | per hot one \(Self.perRun(hot)) | per cold one \(Self.perRun(cold)) | \(Self.describe(all))")
        return (all, fetched)
    }

    /// The factorizations per run of a total; 0 without runs.
    static func perRun(_ total: (runs: Int, refactorizations: Int)) -> Double {
        total.runs == 0 ? 0 : Double(total.refactorizations) / Double(total.runs)
    }

    /// The measurement behind §13.17 item 55 (g) and (j), on whole searches, under both
    /// conclusions of the node engine (`Simplex.Conclusion`); the lines give its table for
    /// each.
    ///
    /// With `.afterRefactoring`, the engine as it was when the measurement was first made:
    /// - a node LP that starts hot, pivots and concludes ("optimal" or "infeasible") builds
    ///   one factorization or more, never none;
    /// - one that starts hot and is cut off, or stopped at its limit, may build none;
    /// - more than one factorization for every two node LPs.
    ///
    /// With `.onKeptFactors`, the default: a node LP that starts hot, pivots and concludes
    /// builds no factorization unless the factorization itself asks for one (its interval,
    /// the fill of its updates) or the solve error of the kept factors is above the
    /// tolerance. Such node LPs with none are more than nine in ten of those that conclude,
    /// and the node LPs build fewer factorizations each, the hot ones in particular, than
    /// with `.afterRefactoring`.
    @Test func aHotNodeLPThatPivotsAndConcludesBuildsAFactorization() async throws {
        let afresh = try await Self.costOfTheNodeLPs(.afterRefactoring, label: "after refactoring").all
        let kept = try await Self.costOfTheNodeLPs(.onKeptFactors, label: "on kept factors").all
        #expect(Simplex(.dual).conclusion == .onKeptFactors)

        // After refactoring.
        #expect(afresh.hot > 500, "\(afresh.hot) hot starts")
        // Concluded after pivots on a hot start: never without a factorization of its own.
        #expect(afresh.histogram["hot pivoting optimal 0"] == nil && afresh.histogram["hot pivoting infeasible 0"] == nil, "\(Self.describe(afresh))")
        let concluded = afresh.total("hot pivoting optimal").runs + afresh.total("hot pivoting infeasible").runs
        #expect(concluded > 300, "\(concluded) hot node LPs pivoted and concluded")
        // Cut off after pivots on a hot start: such node LPs occur, and some build none.
        #expect((afresh.histogram["hot pivoting cutoff 0"] ?? 0) > 50, "\(Self.describe(afresh))")
        // So the measure of row X-01 (§11.1), "refactorizations per node below 0.2", is not
        // met by that engine: more than one factorization for every two node LPs.
        #expect(afresh.refactorizationsPerRun > 0.5, "\(afresh.refactorizationsPerRun) factorizations per node LP")

        // On kept factors.
        #expect(kept.hot > 500, "\(kept.hot) hot starts")
        let keptConcluded = kept.total("hot pivoting optimal").runs + kept.total("hot pivoting infeasible").runs
        #expect(keptConcluded > 300, "\(keptConcluded) hot node LPs pivoted and concluded")
        // Concluded after pivots on a hot start: without a factorization, but for the few of
        // which the factorization asked for one.
        let without = (kept.histogram["hot pivoting optimal 0"] ?? 0) + (kept.histogram["hot pivoting infeasible 0"] ?? 0)
        #expect(without * 10 > keptConcluded * 9, "\(without) of \(keptConcluded) concluded without a factorization: \(Self.describe(kept))")
        #expect((kept.histogram["hot pivoting optimal 0"] ?? 0) > 0 && (kept.histogram["hot pivoting infeasible 0"] ?? 0) > 0, "\(Self.describe(kept))")
        // Cut off after pivots on a hot start: as before.
        #expect((kept.histogram["hot pivoting cutoff 0"] ?? 0) > 50, "\(Self.describe(kept))")
        // Fewer factorizations per node LP, and per hot one.
        #expect(kept.refactorizationsPerRun < afresh.refactorizationsPerRun, "\(kept.refactorizationsPerRun) against \(afresh.refactorizationsPerRun)")
        #expect(
            Self.perRun(kept.total("hot")) < Self.perRun(afresh.total("hot")),
            "\(Self.perRun(kept.total("hot"))) against \(Self.perRun(afresh.total("hot"))) per hot node LP")
    }

    // MARK: - From a node into its child (§5.11)

    /// The steps of one worker from a node into its child, over the 21 small models of
    /// `models(seeds: 1...3)`: node LPs whose parent is the state of the node LP the worker
    /// solved just before. One worker, the deterministic mode, no cuts, no heuristics.
    static func steps(_ method: Simplex.Method, _ branching: BranchingRule) async throws -> (all: Int, hot: Int, unprobed: Int, unprobedHot: Int) {
        var total = (all: 0, hot: 0, unprobed: 0, unprobedHot: 0)
        for model in models(seeds: 1...3) {
            let tally = StartTally()
            var context = SolveContext()
            context.threads = 1
            _ = try await BranchAndBound(
                engine: ObservedSimplex(inner: Simplex(method), tally: tally), branching: branching, heuristics: .none,
                cuts: .none, deterministic: true, seed: 7
            ).solve(model.lp, context: context)
            let steps = await tally.steps
            total.all += steps.all
            total.hot += steps.hot
            total.unprobed += steps.unprobed
            total.unprobedHot += steps.unprobedHot
        }
        return total
    }

    /// §5.11: "A worker that plunges from a node into its child always takes the hot path."
    /// What holds: it does when nothing ran on the worker's engine between the node's LP and
    /// the child's. With the branching rule that probes nothing, every such step starts hot;
    /// with the default rule, every step without a probe between does. (With a probe between
    /// it need not: `NodeHotStartReviewFindingTests.aWorkerThatGoesFromANodeIntoItsChildAlwaysStartsHot`.)
    @Test(arguments: [Simplex.Method.dual, .primal])
    func aWorkerGoingFromANodeIntoItsChildStartsHotWhenNoProbeCameBetween(_ method: Simplex.Method) async throws {
        let plain = try await Self.steps(method, .mostFractional)
        print("STEPS \(method) mostFractional: \(plain)")
        #expect(plain.all > 300 && plain.unprobed == plain.all, "\(plain)")
        #expect(plain.hot == plain.all, "\(plain.hot) of \(plain.all) steps into a child started hot")

        let probing = try await Self.steps(method, .pseudocost(reliability: 4))
        print("STEPS \(method) pseudocost(reliability: 4): \(probing)")
        #expect(probing.unprobed > 100, "\(probing)")
        #expect(probing.unprobedHot == probing.unprobed, "\(probing.unprobedHot) of \(probing.unprobed) steps without a probe between started hot")
    }

    // MARK: - Rule L5 on a hot engine

    /// What `StoppedFirstNodeSimplex` saw of one call of `solveNode` for the first node.
    struct Attempt: Sendable {
        var limit: Int
        var parentIsRoot: Bool
        var hot: Int
        var cold: Int
        var refactorizations: Int
        var ending: String
    }

    /// The three attempts rule L5 gives a node (`TreeSearch.solveAndExpand`), on the real
    /// engine: the first node LP of the search, a child of the root, is stopped before its
    /// first pivot on its first two attempts, which leaves the engine on the basic set it was
    /// given, the root's. The third attempt, the one from the root state, then starts on the
    /// factorization the engine holds (a hot start, §5.11), builds none at its start, and
    /// solves the node; the search ends on the optimum of the undisturbed search.
    @Test(arguments: [Simplex.Method.dual, .primal])
    func theThirdAttemptOfRuleL5OnAnEngineThatHoldsTheRootsBasicSetStartsHotAndSolvesTheNode(_ method: Simplex.Method) async throws {
        for seed in UInt64(1)...4 {
            let lp = InstanceGenerator.randomMILP(rows: 6, columns: 16, seed: seed, upper: 3)
            let log = AttemptLog()
            var context = SolveContext()
            context.threads = 1
            let stopped = try await BranchAndBound(
                engine: StoppedFirstNodeSimplex(inner: Simplex(method), stoppedAttempts: 2, log: log),
                branching: .mostFractional, nodeSelection: .depthFirst, heuristics: .none, cuts: .none, deterministic: true
            ).solve(lp, context: context)
            let plain = try await BranchAndBound(
                engine: Simplex(method), branching: .mostFractional, nodeSelection: .depthFirst, heuristics: .none, cuts: .none,
                deterministic: true
            ).solve(lp, context: context)
            let attempts = await log.attempts
            let label = "seed \(seed), \(method)"
            try #require(attempts.count == 3, "\(label): \(attempts.count) attempts")
            // The tree's own limits: the budget, then four times as much twice.
            #expect(attempts[1].limit == 4 * attempts[0].limit && attempts[2].limit == attempts[1].limit, "\(label): \(attempts.map(\.limit))")
            let fromTheRoot = attempts.filter(\.parentIsRoot).count
            #expect(fromTheRoot == 3, "\(label): \(fromTheRoot) attempts from the root's basis")
            #expect(attempts[0].ending == "limit" && attempts[1].ending == "limit", "\(label): \(attempts.map(\.ending))")
            // The worker is the engine that solved the root: it holds the root's factorization,
            // and an attempt stopped before its first pivot leaves it there.
            #expect(attempts[0].hot == 1 && attempts[0].cold == 0 && attempts[0].refactorizations == 0, "\(label): \(attempts[0])")
            #expect(attempts[1].hot == 1 && attempts[1].cold == 0 && attempts[1].refactorizations == 0, "\(label): \(attempts[1])")
            // The third attempt: from the root state, hot.
            #expect(attempts[2].hot == 1 && attempts[2].cold == 0, "\(label): \(attempts[2])")
            #expect(attempts[2].ending != "limit" && attempts[2].ending != "failure", "\(label): \(attempts[2])")
            #expect(stopped.status == .optimal && plain.status == .optimal, "\(label): \(stopped.status), plain \(plain.status)")
            #expect(stopped.objectiveValue == plain.objectiveValue, "\(label): \(String(describing: stopped.objectiveValue)), plain \(String(describing: plain.objectiveValue))")
        }
    }
}

/// The calls of `solveNode` for the first node of a search, in order.
actor AttemptLog {
    private var first: [BoundChange]? = nil
    private(set) var attempts: [NodeHotStartReviewTests.Attempt] = []

    /// The number of the attempt this call is, when `changes` are those of the first node LP
    /// the search asked for; `nil` for any other node.
    func attempt(for changes: [BoundChange]) -> Int? {
        if first == nil { first = changes }
        return first == changes ? attempts.count : nil
    }

    func record(_ attempt: NodeHotStartReviewTests.Attempt) { attempts.append(attempt) }
}

/// `Simplex` as a node engine, with one disturbance: the first node LP the search asks for is
/// run under an iteration limit of 0 on its first `stoppedAttempts` attempts, so that it ends
/// at its limit before its first pivot, as a node does whose run fails before it moves. Every
/// other call is forwarded unchanged. What each attempt at that node did goes to `log`.
struct StoppedFirstNodeSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner: Simplex
    let stoppedAttempts: Int
    let log: AttemptLog
    /// The root's basis, to tell a start from the root state.
    let root = RootBasisBox()

    final class RootBasisBox: @unchecked Sendable {
        private let lock = NSLock()
        private var basis: Basis? = nil
        func set(_ value: Basis) { lock.withLock { basis = value } }
        func get() -> Basis? { lock.withLock { basis } }
    }

    var engineName: String { inner.engineName }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveRoot(&w, gate: &gate)
        root.set(result.state)
        return result
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let attempt = await log.attempt(for: changes)
        let limit = (attempt ?? .max) < stoppedAttempts ? 0 : iterationLimit
        let (hot, cold) = (w.hotStarts, w.coldStarts)
        let result = try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: limit, gate: &gate)
        if attempt != nil {
            await log.record(
                NodeHotStartReviewTests.Attempt(
                    limit: iterationLimit, parentIsRoot: parent == root.get(), hot: w.hotStarts - hot, cold: w.coldStarts - cold,
                    refactorizations: w.lastOutcome?.refactorizations ?? 0,
                    ending: ObservedSimplex.ending(w.lastOutcome?.status)))
        }
        return result
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}
