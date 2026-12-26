// A propagation as long as the domains are wide (finding B5-04): it must not run away from
// the time limit, a cancellation or the memory budget of its solve.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

/// x − y ≥ 1 and x − y ≤ 0 over [0, width]²: no solution, and bounds propagation needs about
/// 2·width bound changes, all at level 0, to see it.
private func strip(width: Double) -> CompiledLP {
    let a = SparseCSC.fromTriplets(rows: 2, cols: 2, [(0, 0, 1), (0, 1, -1), (1, 0, 1), (1, 1, -1)])
    return CompiledLP(
        a: a, c: [0, 0], xl: [0, 0], xu: [width, width], rl: [1, -.infinity], ru: [.infinity, 0],
        integerColumns: [0, 1])
}

@Suite struct PropagationStrideTests {
    /// Rule L7 inside one propagation. The budget leaves the worker one megabyte beyond its
    /// initial state; the 200,000 bound changes of the refutation need sixteen on the trail.
    @Test func aPropagationThatOutgrowsTheMemoryBudgetStops() async throws {
        let lp = strip(width: 100_000)
        let model = try CPModel(lp)
        let probe = CPWorker(model: model, options: WorkerOptions())
        let strategy = CPSAT(lpPropagator: false, deterministic: true)
        var context = SolveContext()
        context.memoryBudgetBytes = model.approximateBytes + probe.approximateBytes + 1_000_000
        let analysis = try await strategy.solve(lp, context: context)
        #expect(analysis.status == .noSolution(stoppedBy: .memoryBudget), "\(analysis.status)")
        #expect(analysis.propagations < 100_000)
        // The control: without a budget to speak of the model is refuted, in more steps.
        let unlimited = try await strategy.solve(lp)
        #expect(unlimited.status == .infeasible)
        #expect(unlimited.propagations >= 100_000)
    }
}

extension PropagationStrideTests {
    /// A propagation cut into strides ends in the same conflict, after the same bound changes.
    @Test func aPausedPropagationResumesToTheSameConflict() throws {
        let model = try CPModel(strip(width: 1_000))
        var whole = CPWorker(model: model, options: WorkerOptions())
        guard let reference = whole.propagate(), case .linear = reference else {
            Issue.record("the strip is not refuted by one propagation")
            return
        }
        #expect(!whole.propagationPaused && whole.propagations >= 1_000)

        var paused = CPWorker(model: model, options: WorkerOptions())
        var pauses = 0
        var conflict: Conflict? = nil
        while pauses < 1_000 {
            let before = paused.propagations
            conflict = paused.propagate(stride: 100)
            if conflict != nil { break }
            // No conflict: the call stopped at its stride, having made that much progress.
            guard paused.propagationPaused, paused.propagations - before >= 100 else { break }
            pauses += 1
        }
        guard let found = conflict, case .linear = found else {
            Issue.record("the paused propagation ended without the conflict, after \(pauses) pauses")
            return
        }
        #expect(pauses >= 10)
        #expect(paused.propagations == whole.propagations)
        #expect(paused.lb == whole.lb && paused.ub == whole.ub)
    }
}

extension PropagationStrideTests {
    /// The time limit is seen inside a propagation: ten million bound changes do not fit in
    /// 20 ms. Without the stride the solve would end `.infeasible` after all of them.
    @Test func aTimeLimitEndsALongPropagation() async throws {
        let lp = strip(width: 5_000_000)
        var context = SolveContext()
        context.timeLimit = 0.02
        let analysis = try await CPSAT(lpPropagator: false, deterministic: true).solve(lp, context: context)
        #expect(analysis.status == .noSolution(stoppedBy: .timeLimit), "\(analysis.status)")
        #expect(analysis.propagations < 10_000_000)
    }
}
