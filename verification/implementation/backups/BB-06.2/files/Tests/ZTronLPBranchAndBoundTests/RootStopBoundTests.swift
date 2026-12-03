import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// A dual simplex that solves the root LP and answers every node LP and probe with a stop
/// signal: the stop lands while the root is being expanded, on any machine.
struct StopsAfterRootEngine: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    let inner = Simplex(.dual)
    let signal: StopSignal

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine { inner.makeWorker(lp: lp, context: context) }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        throw signal
    }

    func probe(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        throw signal
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

/// Findings A4-05 and A6-01: a search stopped inside the root's expansion keeps the root's bound.
@Suite struct RootStopBoundTests {
    @Test func aStopDuringTheRootsExpansionKeepsTheRootsBound() async throws {
        var runs: [BoundRun] = []
        var proven: [(label: String, bound: Double?, root: Double?)] = []
        for (signal, reason) in [(StopSignal.cancelled, StopReason.cancelled), (.deadline, .timeLimit)] {
            for sense in [ObjectiveSense.maximize, .minimize] {
                let lp = slackKnapsack(sense: sense)
                let optimum = try #require(bruteForce(lp))
                let analysis = try await BranchAndBound(engine: StopsAfterRootEngine(signal: signal)).solve(lp)
                // The rounding heuristic offered (1, 1, 0, 0) before the dive asked for a node LP.
                #expect(analysis.status == .feasible(stoppedBy: reason), "\(reason), \(sense): \(analysis.status)")
                #expect(analysis.nodesProcessed == 1)
                runs.append(BoundRun(
                    label: "\(reason), \(sense)", sense: sense, optimum: optimum, objective: analysis.objectiveValue,
                    bound: analysis.bound))
                proven.append(("\(reason), \(sense)", analysis.bound, analysis.root.objectiveValue))
            }
        }
        // Without the rounding heuristic the dive throws first: no incumbent, the same bound.
        let bare = try await BranchAndBound(
            engine: StopsAfterRootEngine(signal: .deadline), heuristics: Heuristics(rounding: false)
        ).solve(slackKnapsack())
        #expect(bare.status == .noSolution(stoppedBy: .timeLimit), "\(bare.status)")
        proven.append(("no incumbent", bare.bound, bare.root.objectiveValue))
        withKnownIssue("A4-05, A6-01: a stop during the root's expansion reports the incumbent as the bound") {
            for run in runs { expectBracket(run) }
            // The root LP's value is all that was proven; the root analysis is the engine's own.
            for entry in proven {
                if let bound = entry.bound, let root = entry.root {
                    #expect(abs(bound - root) <= 1e-6, "\(entry.label): bound \(bound), root LP \(root)")
                } else {
                    Issue.record("\(entry.label): no bound")
                }
            }
        }
    }

    /// Control: a node limit that lands after the root's children are queued keeps a valid bound.
    @Test func aNodeLimitAfterTheRootKeepsAValidBound() async throws {
        let analysis = try await BranchAndBound(
            engine: Simplex(.dual), gap: Gap(relative: 0, absolute: 0), nodeLimit: 1
        ).solve(slackKnapsack())
        #expect(analysis.status == .feasible(stoppedBy: .nodeLimit) && analysis.nodesOpen > 0)
        expectBracket(BoundRun(
            label: "node limit", sense: .maximize, optimum: 10004, objective: analysis.objectiveValue,
            bound: analysis.bound))
    }
}
