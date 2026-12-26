import Foundation
import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

/// Rule L10 with the cut loop (specification v0.2 §6.8; row CUT-16.4): a stop that lands while
/// the loop runs still ends the event stream with one `.finished`.
@Suite struct L10CutLoopTests {
    @Test func finishedIsDeliveredOnceWhenTheStopLandsInTheLoop() async throws {
        let mip = LivenessProblems.mip()
        // Without bound tightening by activity (rule M1, among the default rules since PRE-21.6,
        // 2026-12-20): with M1's bounds the root of this model no longer needs 5 rounds.
        let withoutM1 = Presolve.Options.Rules.all.subtracting(.boundTightening)
        // The model's root needs at least 5 rounds: left alone it makes them.
        var limited = SolveContext()
        limited.timeLimit = 1
        let whole = try await BranchAndBound(cuts: .default, presolveRules: withoutM1).solve(mip, context: limited)
        try #require(whole.cuts.rounds >= 5, "\(whole.cuts.rounds) rounds")
        var inLoop = 0
        for delay in [0.0, 0.0002, 0.0005, 0.001, 0.002, 0.004, 0.008, 0.016, 0.03, 0.06] {
            let recorder = EventRecorder()
            let task = Task {
                try await BranchAndBound(cuts: .default, presolveRules: withoutM1).solve(mip, context: recorder.context)
            }
            try await Task.sleep(nanoseconds: UInt64(delay * 1e9))
            task.cancel()
            let status = try? await task.value.status
            let events = await recorder.finish()
            #expect(LivenessHarness.finishesExactlyOnce(events), "delay \(delay): \(events.filter(\.isFinished).count) .finished")
            #expect(status == .optimal || status?.stopReason == .cancelled, "delay \(delay): \(String(describing: status))")
            if status?.stopReason == .cancelled { inLoop += 1 }
        }
        #expect(inLoop >= 5, "only \(inLoop) of 10 runs were cancelled")
    }
}
