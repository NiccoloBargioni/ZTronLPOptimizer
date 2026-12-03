// A stop is a result for the conditioning analysis too (RT-02): cancelled or out of time it
// returns a report that says so and claims nothing else. Nothing is timed; the stops are in
// place before the analysis starts, and its checks are counted.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

@testable import ZTronLPConditioning

@Suite struct AnalysisStopTests {
    @Test func aStopThatIsPendingEndsTheAnalysisBeforeItStarts() async {
        let lp = ConditioningProblems.diagonal([1, 2, 4])
        let basis = ConditioningProblems.structuralBasis(lp)
        var expired = SolveContext()
        expired.timeLimit = 0
        let report = await ConditioningAnalyzer.analyze(lp, basis: basis, context: expired)
        #expect(report.stoppedBy == .timeLimit)
        #expect(report.basisAnalysis == .noBasis && report.findings.isEmpty && report.basisConditionEstimate == nil)
        #expect(report.dimensions.rows == 3 && report.suggestedScaling.rows == [1, 1, 1])
        #expect(report.summary == "the conditioning analysis did not finish: its time limit passed")
        #expect(report.markdown.contains("**Not analyzed.**") && !report.markdown.contains("## Findings"))

        let task = Task { () -> StopReason? in
            withUnsafeCurrentTask { $0?.cancel() }
            return await ConditioningAnalyzer.analyze(lp, basis: basis).stoppedBy
        }
        let reason = await task.value
        #expect(reason == .cancelled)
    }

    /// Entry, columns, rows, parallel rows, twice around the factorization, scale factors.
    @Test func theAnalysisChecksItsGateBetweenItsParts() async throws {
        let lp = ConditioningProblems.diagonal([1, 2, 4])
        let basis = ConditioningProblems.structuralBasis(lp)
        var gate = WorkGate(deadline: .none)
        let report = try await ConditioningAnalyzer.analyze(
            lp, basis: basis, primal: nil, context: SolveContext(), options: .init(), budget: nil, gate: &gate)
        #expect(report.stoppedBy == nil && report.basisAnalysis == .analyzed)
        #expect(gate.checks >= 7)
        // Control: the public entry point gives the same complete report.
        let plain = await ConditioningAnalyzer.analyze(lp, basis: basis)
        #expect(plain.stoppedBy == nil && plain.summary == report.summary && plain.markdown == report.markdown)
    }
}
