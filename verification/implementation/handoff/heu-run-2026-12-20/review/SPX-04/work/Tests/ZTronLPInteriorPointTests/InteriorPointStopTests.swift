// Rule L1 inside the interior point (RT-01). Nothing is timed: a stop is requested at a known
// point and what the engine did afterwards is counted.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport

@testable import ZTronLPInteriorPoint

@Suite struct InteriorPointStopTests {
    /// share2b has 96 rows (dense path, one `dpotrf` call); the transport problem takes the
    /// sparse path. Presolved and scaled as `InteriorPoint.solve` hands them to the worker.
    static func scaled(dense: Bool) throws -> CompiledLP {
        let lp = dense ? try NetlibFixtures.load("share2b") : InstanceGenerator.transport(sources: 30, sinks: 330, seed: 8)
        return Scaler.scale(Presolve.run(lp).reduced, mode: .geometricEquilibration)
    }

    /// The flag is raised by the callback that reports iteration 2, which the worker calls
    /// right after the check at the top of that iteration. Forming and factoring the normal
    /// equations, two Newton solves and the step are work done after the stop.
    @Test(arguments: [true, false])
    func aStopRaisedDuringAnIterationEndsThatIteration(_ dense: Bool) async throws {
        var worker = try IPMWorker(lp: try Self.scaled(dense: dense), config: InteriorPoint(crossover: .none))
        let flag = StopFlag()
        worker.eventSink = EventSink { event in
            if case .ipmIteration(let iteration, _, _, _) = event, iteration == 2 { flag.set() }
        }
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        let outcome = try await worker.run(gate: &gate)
        #expect(outcome.status == .stopped(.cancelled))
        #expect(outcome.iterations == 2)
    }

    /// The gate is asked at the top of an iteration, before and after the factorization and
    /// between the two solves. Control: a run that is not stopped converges as before.
    @Test(arguments: [true, false])
    func theGateIsAskedInsideEveryIteration(_ dense: Bool) async throws {
        var worker = try IPMWorker(lp: try Self.scaled(dense: dense), config: InteriorPoint(crossover: .none))
        var gate = WorkGate(deadline: .none)
        let outcome = try await worker.run(gate: &gate)
        #expect(outcome.status == .converged)
        #expect(outcome.iterations > 2 && gate.checks >= 4 * outcome.iterations)
    }

    /// min Σx with x₀ + xᵢ ≥ 1: column 0 is dense, and the worker's first act when it runs is
    /// the warning about it. A solve whose limit has passed must not get that far.
    @Test func aSolveWhoseLimitHasPassedSetsNoWorkerUp() async throws {
        let m = 20
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m {
            entries.append((i, 0, 1))
            entries.append((i, i + 1, 1))
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: m + 1, entries), c: [Double](repeating: 1, count: m + 1),
            xl: [Double](repeating: 0, count: m + 1), xu: [Double](repeating: .infinity, count: m + 1),
            rl: [Double](repeating: 1, count: m), ru: [Double](repeating: .infinity, count: m))
        var expired = SolveContext()
        expired.timeLimit = 0
        let stopped = try await InteriorPoint(presolve: false).solve(lp, context: expired)
        #expect(stopped.status == .noSolution(stoppedBy: .timeLimit))
        #expect(stopped.iterations == 0 && stopped.crossover == nil)
        #expect(!stopped.warnings.contains { $0.contains("30%") })
        #expect(stopped.finalMu == 0 && stopped.primalResidual == .infinity && stopped.dualResidual == .infinity)
        // The worker's own set-up stops too.
        let scaled = try Self.scaled(dense: false)
        #expect(throws: StopSignal.deadline) {
            _ = try IPMWorker(lp: scaled, config: InteriorPoint(), watch: WorkGate(deadline: Deadline(uptimeNanoseconds: 1)))
        }
        // Control: with time to spare the worker runs and says so.
        let solved = try await InteriorPoint(presolve: false).solve(lp)
        #expect(solved.status == .optimal && solved.warnings.contains { $0.contains("30%") })
    }
}
