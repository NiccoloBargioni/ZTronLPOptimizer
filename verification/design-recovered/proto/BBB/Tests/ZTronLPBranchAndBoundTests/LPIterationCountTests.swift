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

/// `Simplex` as a node engine, every call forwarded unchanged, with the pivots of each run
/// metered: a root's or a node's from its result, a probe's from the engine's own record of
/// the run it has just made.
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

/// `BranchAndBoundAnalysis.lpIterations` is the number of LP iterations the search ran: the
/// root, the nodes, the dives and the strong-branching probes, each as its engine counted it.
@Suite struct LPIterationCountTests {
    /// min −x − 0.1y  s.t.  2x + y ≤ 1, x binary, y ∈ [0, 1]. The root LP has x = ½; the probe
    /// of x ≤ 0 takes one pivot (y enters) and the probe of x ≥ 1 none (it is infeasible).
    static let tiny = denseMIP(c: [-1, -0.1], rows: [[2, 1]], rl: [-inf], ru: [1], xu: [1, 1], integer: [0])
    static let knapsack = InstanceGenerator.randomMILP(rows: 8, columns: 30, seed: 17, upper: 1)

    /// One deterministic search with `Simplex` and the same search with the metered engine.
    static func search(
        _ lp: CompiledLP, _ method: Simplex.Method, _ branching: BranchingRule, heuristics: Heuristics = .default
    ) async throws -> (reported: Int, nodePivots: Int, probePivots: Int, probeRuns: Int, meteredReport: Int) {
        var context = SolveContext()
        context.threads = 1
        let plain = try await BranchAndBound(
            engine: Simplex(method), branching: branching, heuristics: heuristics, deterministic: true
        ).solve(lp, context: context)
        let meter = PivotMeter()
        let metered = try await BranchAndBound(
            engine: MeteredSimplex(inner: Simplex(method), meter: meter), branching: branching, heuristics: heuristics,
            deterministic: true
        ).solve(lp, context: context)
        // The meter does not change the search: same answer, same tree.
        #expect(plain.status == .optimal && metered.status == .optimal)
        #expect(plain.objectiveValue == metered.objectiveValue && plain.nodesProcessed == metered.nodesProcessed)
        return (plain.lpIterations, await meter.nodes, await meter.probes, await meter.probeRuns, metered.lpIterations)
    }

    /// Control: without probes the count has always been the pivots of the root and the nodes.
    @Test func withoutProbesTheCountIsThePivotsOfTheRootAndTheNodes() async throws {
        for method in [Simplex.Method.primal, .dual] {
            for (lp, heuristics) in [(Self.tiny, Heuristics.none), (Self.knapsack, .default)] {
                let run = try await Self.search(lp, method, .mostFractional, heuristics: heuristics)
                #expect(run.probeRuns == 0)
                #expect(run.reported == run.nodePivots, "\(method): \(run.reported) reported, \(run.nodePivots) made")
            }
        }
    }

    @Test func theCountIncludesThePivotsTheProbesReallyMade() async throws {
        for method in [Simplex.Method.primal, .dual] {
            // The finding's model: one candidate, two probes, one pivot between them.
            let tiny = try await Self.search(Self.tiny, method, .strong(candidates: 1), heuristics: .none)
            #expect(tiny.probeRuns == 2 && tiny.probePivots == 1)
            #expect(
                tiny.reported == tiny.nodePivots + tiny.probePivots,
                "\(method): \(tiny.reported) reported, \(tiny.nodePivots) + \(tiny.probePivots) made")
            // A search with probes at many nodes, under both rules that probe.
            for branching in [BranchingRule.pseudocost(reliability: 4), .strong(candidates: 3)] {
                let run = try await Self.search(Self.knapsack, method, branching)
                #expect(run.probeRuns > 2)
                #expect(
                    run.reported == run.nodePivots + run.probePivots,
                    "\(method), \(branching): \(run.reported) reported, \(run.nodePivots) + \(run.probePivots) made")
            }
        }
    }
}
