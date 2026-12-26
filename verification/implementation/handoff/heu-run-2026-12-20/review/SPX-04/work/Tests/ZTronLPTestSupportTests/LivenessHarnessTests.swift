import Testing
import ZTronLPCore
import ZTronLPTestSupport

@Suite struct LivenessHarnessTests {
    /// A solve that had returned before it was cancelled was not cancelled: it is not a
    /// latency sample, and the 0 it carries must not reach a quantile.
    @Test func aSolveThatFinishedFirstHasNoLatency() {
        let samples = [
            LivenessHarness.CancellationSample(latency: 0, status: .optimal, finishedFirst: true),
            LivenessHarness.CancellationSample(latency: 0, status: .optimal, finishedFirst: true),
            LivenessHarness.CancellationSample(latency: 0.004, status: .noSolution(stoppedBy: .cancelled), finishedFirst: false),
            // Still running at the cancellation and finished its work anyway: late, and counted.
            LivenessHarness.CancellationSample(latency: 0.002, status: .optimal, finishedFirst: false),
        ]
        let latencies = LivenessHarness.cancellationLatencies(samples)
        #expect(latencies == [0.004, 0.002])
        // Over all four samples the median is one of the zeros; over the two that were
        // running when they were cancelled it is a latency.
        #expect(LivenessHarness.quantile(samples.map(\.latency), 0.5) == 0)
        #expect(LivenessHarness.quantile(latencies, 0.5) == 0.002)
        #expect(LivenessHarness.quantile(latencies, 0.99) == 0.004)
    }

    @Test func withoutASampleThereIsNoLatency() {
        #expect(LivenessHarness.cancellationLatencies([]).isEmpty)
        let finished = LivenessHarness.CancellationSample(latency: 0, status: .optimal, finishedFirst: true)
        #expect(LivenessHarness.cancellationLatencies([finished, finished]).isEmpty)
        #expect(LivenessHarness.quantile([], 0.99) == 0)
    }
}
