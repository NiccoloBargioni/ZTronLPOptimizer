import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

private let inf = Double.infinity

/// Adds up the simplex pivots of every LP a search runs, as the engine itself counted them.
actor PivotMeter {
    /// The root LP, the node LPs and the LPs of the dives.
    private(set) var nodes = 0
    /// The strong-branching probes.
    private(set) var probes = 0
    private(set) var probeRuns = 0

    func add(node pivots: Int) { nodes += pivots }

    func add(probe pivots: Int) {
        probes += pivots
        probeRuns += 1
    }
}

/// `Simplex` as a node engine, every call forwarded unchanged and its pivots metered: a
/// node's from its result, a probe's from the engine's record of the run it has just made.
struct MeteredSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner: Simplex
    let meter: PivotMeter

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveRoot(&w, gate: &gate)
        await meter.add(node: result.iterations)
        return result
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        await meter.add(node: result.iterations)
        return result
    }

    func probe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        let bound = try await inner.probe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        await meter.add(probe: w.lastOutcome?.iterations ?? 0)
        return bound
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// Findings A4-07, B4-09: `lpIterations` is the number of LP iterations the search ran — the
/// root, the nodes, the dives and the strong-branching probes, each as its engine counted it.
@Suite struct LPIterationCountTests {
    /// min −x − 0.1y  s.t.  2x + y ≤ 1, x binary, y ∈ [0, 1]. The root LP has x = ½.
    static let tiny = denseMIP(c: [-1, -0.1], rows: [[2, 1]], rl: [-inf], ru: [1], xu: [1, 1], integer: [0])
    static let knapsack = InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: 17, upper: 1)

    struct Counts {
        /// `lpIterations` of the search with `Simplex`, and of the same search with the metered engine.
        let reported: Int
        let meteredReport: Int
        let nodePivots: Int
        let probePivots: Int
        let probeRuns: Int
    }

    /// One deterministic search with `Simplex` and the same search with the metered engine.
    static func search(
        _ lp: CompiledLP, _ method: Simplex.Method, _ branching: BranchingRule, heuristics: Heuristics = .default,
        threads: Int = 1, presolveRules: Presolve.Options.Rules = .all
    ) async throws -> Counts {
        var context = SolveContext()
        context.threads = threads
        let plain = try await BranchAndBound(
            engine: Simplex(method), branching: branching, heuristics: heuristics, deterministic: true,
            presolveRules: presolveRules
        ).solve(lp, context: context)
        let meter = PivotMeter()
        let metered = try await BranchAndBound(
            engine: MeteredSimplex(inner: Simplex(method), meter: meter), branching: branching, heuristics: heuristics,
            deterministic: true, presolveRules: presolveRules
        ).solve(lp, context: context)
        // The meter does not change the search.
        #expect(plain.status == .optimal && metered.status == .optimal)
        #expect(plain.objectiveValue == metered.objectiveValue && plain.nodesProcessed == metered.nodesProcessed)
        return Counts(
            reported: plain.lpIterations, meteredReport: metered.lpIterations, nodePivots: await meter.nodes,
            probePivots: await meter.probes, probeRuns: await meter.probeRuns)
    }

    /// Control: without probes the count has always been the pivots of the root and the nodes.
    @Test func withoutProbesTheCountIsThePivotsOfTheRootAndTheNodes() async throws {
        for method in [Simplex.Method.primal, .dual] {
            let small = try await Self.search(Self.tiny, method, .mostFractional, heuristics: .none)
            let larger = try await Self.search(Self.knapsack, method, .mostFractional)
            for run in [small, larger] {
                #expect(run.probeRuns == 0)
                #expect(run.reported == run.nodePivots, "\(method): \(run.reported) reported, \(run.nodePivots) made")
            }
        }
    }

    @Test func theCountIncludesThePivotsTheProbesMade() async throws {
        var runs: [(label: String, counts: Counts)] = []
        for method in [Simplex.Method.primal, .dual] {
            // The finding's model: one candidate at the root, two probes. Without bound tightening
            // by activity (rule M1, among the default rules since PRE-21.6, 2026-12-20): M1 rounds
            // x ≤ ½ to x ≤ 0 on `tiny`, the root is integral and no probe runs.
            let small = try await Self.search(
                Self.tiny, method, .strong(candidates: 1), heuristics: .none,
                presolveRules: Presolve.Options.Rules.all.subtracting(.boundTightening))
            #expect(small.probeRuns == 2)
            runs.append(("\(method), strong(1)", small))
            // Probes at many nodes; with four threads, some in child tasks.
            let larger = try await Self.search(Self.knapsack, method, .pseudocost(reliability: 4), threads: 4)
            #expect(larger.probeRuns > 0)
            runs.append(("\(method), pseudocost(4)", larger))
        }
        for (label, run) in runs {
            #expect(
                run.reported == run.nodePivots + run.probePivots,
                "\(label): \(run.reported) reported, \(run.nodePivots) + \(run.probePivots) made")
            // An engine without `countedProbe` (the metered one) contributes no probe pivots.
            #expect(run.meteredReport == run.nodePivots, "\(label): \(run.meteredReport)")
        }
    }
}

@Suite struct CountedProbeTests {
    /// The probe of x ≤ 0 on `tiny`: the optimum is −0.1 at y = 1, and x, basic at ½, must leave.
    @Test func aProbeReportsItsBoundAndItsPivots() async throws {
        let lp = LPIterationCountTests.tiny
        let down = [BoundChange(column: 0, lower: 0, upper: 0)]
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let counted = try await engine.countedProbe(&worker, changes: down, parent: root.state, iterationLimit: 50, gate: &gate)
        let made = worker.lastOutcome?.iterations
        #expect(abs((counted.bound ?? .nan) + 0.1) <= 1e-9)
        #expect(counted.iterations >= 1 && counted.iterations == made)
    }
}
