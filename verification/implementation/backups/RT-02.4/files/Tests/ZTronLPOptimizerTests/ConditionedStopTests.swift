// `Conditioned` after a stop (RT-02): a solve that was cancelled or ran out of time is not
// analyzed. Nothing is timed; the stop is in place before the solve starts.

import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

@Suite struct ConditionedStopTests {
    @Test func aSolveThatRanOutOfTimeIsNotAnalyzed() async throws {
        let lp = try NetlibFixtures.load("degen2")
        var expired = SolveContext()
        expired.timeLimit = 0
        let stopped = try await Conditioned(Simplex(.dual)).solve(lp, context: expired)
        #expect(stopped.status.stopReason == .timeLimit)
        withKnownIssue("A6-03/B6-01: the whole analysis runs after the time limit has passed") {
            #expect(stopped.report.basisAnalysis == .noBasis && stopped.report.findings.isEmpty)
        }
    }

    @Test func aCancelledSolveIsNotAnalyzed() async throws {
        let lp = try NetlibFixtures.load("degen2")
        let task = Task { () -> (SolveStatus, BasisAnalysisOutcome, Int) in
            withUnsafeCurrentTask { $0?.cancel() }
            let analysis = try await Conditioned(Simplex(.dual)).solve(lp)
            return (analysis.status, analysis.report.basisAnalysis, analysis.report.findings.count)
        }
        let (status, basisAnalysis, findings) = try await task.value
        #expect(status.stopReason == .cancelled)
        withKnownIssue("A6-03/B6-01: the whole analysis runs after the cancellation") {
            #expect(basisAnalysis == .noBasis && findings == 0)
        }
    }

    /// Control: with time to spare the solve is analyzed, basis included.
    @Test func aSolveWithTimeToSpareIsAnalyzedAsBefore() async throws {
        let lp = try NetlibFixtures.load("degen2")
        var generous = SolveContext()
        generous.timeLimit = 3_600
        for context in [SolveContext(), generous] {
            let solved = try await Conditioned(Simplex(.dual)).solve(lp, context: context)
            #expect(solved.status == .optimal && solved.report.basisAnalysis == .analyzed)
            #expect(solved.report.basisConditionEstimate != nil && solved.report.dimensions.rows == lp.m)
        }
    }
}
