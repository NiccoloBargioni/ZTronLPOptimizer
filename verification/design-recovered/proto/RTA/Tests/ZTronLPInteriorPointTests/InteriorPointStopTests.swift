// Rule L1 inside the interior point: a stop is honoured between the steps of the set-up and
// of an iteration, not only at the top of the next iteration.
//
// Nothing here is timed. A stop is requested at a known point — from the progress callback
// that reports an iteration, or before the run starts — and what the engine did afterwards is
// counted: iterations completed, factorizations performed, checks of the gate.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

@testable import ZTronLPInteriorPoint

/// The three ways the normal equations are factored.
enum NormalEquationsPath: String, CaseIterable, Sendable {
    /// At most 300 rows: one `dpotrf` call.
    case denseSmall
    /// A sparse normal matrix: Accelerate's sparse Cholesky.
    case sparse
    /// A dense normal matrix too large for one check: the blocked Cholesky.
    case denseBlocked

    /// One column with an entry in every row makes A·Aᵀ dense at any size and costs nothing
    /// to form: min Σx with x₀ + xᵢ ≥ 1 for every row i. The optimum is x₀ = 1, objective 1.
    static func denseColumn(rows m: Int) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m {
            entries.append((i, 0, 1))
            entries.append((i, i + 1, 1))
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: m + 1, entries), c: [Double](repeating: 1, count: m + 1),
            xl: [Double](repeating: 0, count: m + 1), xu: [Double](repeating: .infinity, count: m + 1),
            rl: [Double](repeating: 1, count: m), ru: [Double](repeating: .infinity, count: m))
    }

    func problem() throws -> CompiledLP {
        switch self {
        case .denseSmall: return try NetlibFixtures.load("share2b")
        case .sparse: return InstanceGenerator.transport(sources: 30, sinks: 330, seed: 8)
        case .denseBlocked: return Self.denseColumn(rows: 700)
        }
    }

    /// The problem as the worker gets it from `InteriorPoint.solve`.
    func scaled() throws -> CompiledLP {
        Scaler.scale(Presolve.run(try problem()).reduced, mode: .geometricEquilibration)
    }
}

@Suite struct InteriorPointStopTests {
    /// Numeric factorizations of the normal equations the worker holds: the sparse solver
    /// counts them; on the dense paths a factor exists or it does not.
    private static func factorizations(_ worker: borrowing IPMWorker) -> Int {
        if worker.useDense { return worker.denseCholesky == nil ? 0 : 1 }
        return worker.sparse?.factorizations ?? 0
    }

    @Test(arguments: NormalEquationsPath.allCases)
    func eachPathIsTheOneItsNameSays(_ path: NormalEquationsPath) throws {
        let worker = try IPMWorker(lp: try path.scaled(), config: InteriorPoint())
        let dense = worker.useDense
        let rows = worker.m
        #expect(dense == (path != .sparse))
        #expect((path == .denseBlocked) == (dense && rows > 669))
    }

    /// The stop is raised by the callback that reports iteration 2, which the worker calls
    /// right after the check at the top of that iteration. Everything iteration 2 still does
    /// — forming and factoring the normal equations, two Newton solves, the step — is work
    /// after the stop.
    @Test(arguments: NormalEquationsPath.allCases)
    func aStopRaisedDuringAnIterationEndsThatIteration(_ path: NormalEquationsPath) async throws {
        var worker = try IPMWorker(lp: try path.scaled(), config: InteriorPoint(crossover: .none))
        let flag = StopFlag()
        worker.eventSink = EventSink { event in
            if case .ipmIteration(let iteration, _, _, _) = event, iteration == 2 { flag.set() }
        }
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        let outcome = try await worker.run(gate: &gate)
        #expect(outcome.status == .stopped(.cancelled))
        #expect(outcome.iterations == 2, "\(path): \(outcome.iterations - 2) iteration(s) completed after the stop")
    }

    /// The same through the public API: the solve's own task is cancelled from the callback.
    @Test(arguments: NormalEquationsPath.allCases)
    func aCancellationDuringAnIterationEndsThatIteration(_ path: NormalEquationsPath) async throws {
        let lp = try path.problem()
        var context = SolveContext()
        context.progress = { event in
            if case .ipmIteration(let iteration, _, _, _) = event, iteration == 1 {
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        let stopped = context
        let analysis = try await Task { try await InteriorPoint(crossover: .none).solve(lp, context: stopped) }.value
        #expect(analysis.status == .noSolution(stoppedBy: .cancelled))
        #expect(analysis.iterations == 1, "\(path): \(analysis.iterations - 1) iteration(s) completed after the cancellation")
    }

    /// A run that is told to stop before it starts has nothing to factor: today the starting
    /// point's factorization, two solves with it and a first set of residuals come first.
    @Test(arguments: NormalEquationsPath.allCases)
    func aRunStoppedBeforeItStartsFactorsNothing(_ path: NormalEquationsPath) async throws {
        var worker = try IPMWorker(lp: try path.scaled(), config: InteriorPoint(crossover: .none))
        var gate = WorkGate(deadline: Deadline(uptimeNanoseconds: 1))
        let outcome = try await worker.run(gate: &gate)
        #expect(outcome.status == .stopped(.deadline))
        #expect(outcome.iterations == 0)
        let factored = Self.factorizations(worker)
        #expect(factored == 0, "\(path): \(factored) factorization(s) after the deadline")
    }

    /// The gate is asked several times in every iteration, and inside the blocked Cholesky.
    @Test(arguments: NormalEquationsPath.allCases)
    func theGateIsAskedInsideEveryIteration(_ path: NormalEquationsPath) async throws {
        var worker = try IPMWorker(lp: try path.scaled(), config: InteriorPoint(crossover: .none, maxIterations: 3))
        var gate = WorkGate(deadline: .none)
        let outcome = try await worker.run(gate: &gate)
        #expect(outcome.status == .iterationLimit && outcome.iterations == 3)
        // Four factorizations (the starting point and three iterations), each with a check
        // before the matrix is formed, one before it is factored and one after, and a check
        // between the two Newton solves: at least four per factorization.
        #expect(gate.checks >= 16, "\(path): \(gate.checks) checks in 3 iterations")
        if path == .denseBlocked {
            // 700 columns in blocks of 64: eleven more per factorization.
            #expect(gate.checks >= 4 * (4 + 11), "\(gate.checks) checks")
        }
    }

    /// The set-up asks too: the pattern of A·Aᵀ costs Σⱼ zⱼ² and the symbolic analysis that
    /// follows cannot be interrupted, so a stop that is pending leaves both undone.
    @Test(arguments: NormalEquationsPath.allCases)
    func theSetUpStopsWhenAskedTo(_ path: NormalEquationsPath) throws {
        let scaled = try path.scaled()
        for signal in [StopSignal.cancelled, .deadline] {
            var asked = 0
            #expect(throws: signal) {
                _ = try IPMWorker(lp: scaled, config: InteriorPoint()) {
                    asked += 1
                    return signal
                }
            }
            // Stopped at the first question, not after one per row.
            #expect(asked == 1)
        }
        // A question that never says stop is asked once per row of the pattern at least, and
        // changes nothing.
        var asked = 0
        let worker = try IPMWorker(lp: scaled, config: InteriorPoint()) {
            asked += 1
            return nil
        }
        let plain = try IPMWorker(lp: scaled, config: InteriorPoint())
        let rows = plain.m
        #expect(asked >= rows)
        let same = worker.patternRows == plain.patternRows && worker.patternStart == plain.patternStart
            && worker.useDense == plain.useDense
        #expect(same)
    }

    /// Through the public API: a solve whose time limit has already passed does not set the
    /// worker up. The dense-column warning is the first thing a worker says when it runs, so
    /// its absence shows that none ran; a solve with time to spare still reports it.
    @Test func aSolveWhoseLimitHasPassedSetsNothingUp() async throws {
        let lp = NormalEquationsPath.denseColumn(rows: 20)
        var expired = SolveContext()
        expired.timeLimit = 0
        for crossover in [InteriorPoint.Crossover.none, .lite] {
            let stopped = try await InteriorPoint(crossover: crossover, presolve: false).solve(lp, context: expired)
            #expect(stopped.status == .noSolution(stoppedBy: .timeLimit))
            #expect(stopped.iterations == 0 && stopped.crossover == nil)
            #expect(!stopped.warnings.contains { $0.contains("30%") }, "the worker ran after the limit: \(stopped.warnings)")
            // The fields of a run stopped at its first check, as before.
            #expect(stopped.finalMu == 0 && stopped.primalResidual == .infinity && stopped.dualResidual == .infinity)
        }
        // A cancelled task gets the same answer.
        let task = Task { () -> InteriorPointAnalysis in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await InteriorPoint(presolve: false).solve(lp)
        }
        let cancelled = try await task.value
        #expect(cancelled.status == .noSolution(stoppedBy: .cancelled))
        #expect(!cancelled.warnings.contains { $0.contains("30%") })
    }

    /// Control: without a stop the three problems are solved as before.
    @Test(arguments: NormalEquationsPath.allCases)
    func withoutAStopNothingChanges(_ path: NormalEquationsPath) async throws {
        let lp = try path.problem()
        let analysis = try await InteriorPoint(crossover: .none).solve(lp)
        #expect(analysis.status == .optimal)
        let expected: Double
        switch path {
        case .denseSmall: expected = try #require(ReferenceValues.netlib(named: "share2b")).optimalObjective
        case .sparse: expected = try #require(try await Simplex(.dual).solve(lp).objectiveValue)
        case .denseBlocked: expected = 1
        }
        let objective = try #require(analysis.objectiveValue)
        #expect(abs(objective - expected) <= 1e-6 * max(1, abs(expected)), "\(path): \(objective) vs \(expected)")
        #expect(analysis.primalResidual <= 1e-8 && analysis.dualResidual <= 1e-8)
        if path == .denseBlocked {
            #expect(analysis.warnings.contains { $0.contains("30%") })
        }
    }
}
