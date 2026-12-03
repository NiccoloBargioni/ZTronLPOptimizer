// A stop is a result for the conditioning analysis too (rule L1, §13): cancelled or out of
// time it returns a report that says so and claims nothing else. Nothing here is timed; the
// stops are in place before the analysis starts, and its checks are counted.

import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport

@testable import ZTronLPConditioning

@Suite struct AnalysisStopTests {
    /// A problem with something to report in every part of the analysis: a wide coefficient
    /// range, a free column, and a basis to factor.
    static let lp = ConditioningProblems.make(
        rows: [[1, -0.5, 0], [0, 4, 200], [1e-9, 0, 1]], c: [0, -3, 0.25], xl: [0, -.infinity, 1],
        xu: [.infinity, .infinity, 100], rl: [-.infinity, 2, 0], ru: [10, .infinity, 1])

    static var basis: Basis {
        var status = [BasisStatus](repeating: .atLower, count: 6)
        let basic: [Int32] = [0, 1, 2]
        for column in basic { status[Int(column)] = .basic }
        return Basis(status: status, basic: basic)
    }

    /// What a stopped report holds: the size of the problem, the reason, and nothing else.
    private func expectNothingWasAnalyzed(_ report: ConditioningReport, _ reason: StopReason, _ lp: CompiledLP) {
        #expect(report.stoppedBy == reason)
        #expect(report.dimensions.rows == lp.m && report.dimensions.columns == lp.n && report.dimensions.nonzeros == lp.nnz)
        #expect(report.findings.isEmpty && report.omittedFindings == 0 && report.worstSeverity == nil)
        #expect(report.basisConditionEstimate == nil && report.basisAnalysis == .noBasis)
        let ranges = report.coefficientRange
        #expect(ranges.matrix == 0...0 && ranges.objective == 0...0 && ranges.rhs == 0...0 && ranges.bounds == 0...0)
        // Scale factors that fit the problem and change nothing when applied.
        #expect(report.suggestedScaling.rows == [Double](repeating: 1, count: lp.m))
        #expect(report.suggestedScaling.columns == [Double](repeating: 1, count: lp.n))
        #expect(!report.scalingIsApplied)
    }

    @Test func aStoppedReportSaysSoInItsTexts() {
        let cancelled = ConditioningReport.stopped(by: .cancelled, problem: Self.lp)
        expectNothingWasAnalyzed(cancelled, .cancelled, Self.lp)
        #expect(cancelled.summary == "the conditioning analysis did not finish: its task was cancelled")
        let late = ConditioningReport.stopped(by: .timeLimit, problem: Self.lp)
        expectNothingWasAnalyzed(late, .timeLimit, Self.lp)
        #expect(late.summary == "the conditioning analysis did not finish: its time limit passed")
        for report in [cancelled, late] {
            // Not the texts of a clean problem.
            #expect(!report.summary.contains("no warnings"))
            let text = report.markdown
            #expect(text.hasPrefix("# Conditioning report\n"))
            #expect(text.contains("Problem: 3 rows × 3 columns, 6 nonzeros."))
            #expect(text.contains("**Not analyzed:**"))
            #expect(!text.contains("No basis was supplied") && !text.contains("None.") && !text.contains("## Findings"))
            #expect(text.hasSuffix("\n"))
        }
        #expect(cancelled.markdown.contains("its task was cancelled before the analysis had finished"))
        #expect(late.markdown.contains("its time limit passed before the analysis had finished"))
        // A report built the old way is complete.
        let complete = ConditioningReport(
            coefficientRange: (1...2, 0...0, 0...0, 0...0), suggestedScaling: ([1], [1]), basisConditionEstimate: nil,
            findings: [])
        #expect(complete.stoppedBy == nil)
        #expect(complete.summary.contains("no warnings") && complete.markdown.contains("## Findings\n\nNone.\n"))
    }

    @Test func aTimeLimitThatHasPassedStopsTheAnalysisBeforeItStarts() async {
        for limit in [0.0, -1] {
            var context = SolveContext()
            context.timeLimit = limit
            let report = await ConditioningAnalyzer.analyze(Self.lp, basis: Self.basis, context: context)
            expectNothingWasAnalyzed(report, .timeLimit, Self.lp)
        }
        // Control: with time to spare, or with a limit that is not a number, the report is the
        // one an unlimited analysis gives.
        let unlimited = await ConditioningAnalyzer.analyze(Self.lp, basis: Self.basis)
        #expect(unlimited.stoppedBy == nil && unlimited.basisAnalysis == .analyzed && !unlimited.findings.isEmpty)
        for limit in [3_600, Double.infinity, .nan] {
            var context = SolveContext()
            context.timeLimit = limit
            let report = await ConditioningAnalyzer.analyze(Self.lp, basis: Self.basis, context: context)
            #expect(report.stoppedBy == nil)
            #expect(report.markdown == unlimited.markdown)
            #expect(report.basisConditionEstimate == unlimited.basisConditionEstimate)
        }
    }

    @Test func aCancelledTaskStopsTheAnalysis() async {
        let lp = Self.lp
        let basis = Self.basis
        let task = Task { () -> (ConditioningReport, ConditioningReport) in
            withUnsafeCurrentTask { $0?.cancel() }
            let direct = await ConditioningAnalyzer.analyze(lp, basis: basis)
            let record = SolveRecord(status: .optimal, objectiveValue: 0, bound: 0, primal: [0, 1, 1])
            let after = await ConditioningAnalyzer.analyze(lp, after: BasisCarryingAnalysis(base: record, basis: basis))
            return (direct, after)
        }
        let (direct, after) = await task.value
        expectNothingWasAnalyzed(direct, .cancelled, lp)
        expectNothingWasAnalyzed(after, .cancelled, lp)
    }

    /// The analysis asks its gate before each part and for every column. With `checkEvery: 1`
    /// every tick is a check, so the count does not depend on how fast the loops run.
    @Test func theAnalysisAsksItsGateInEveryPart() async throws {
        let m = 200
        var rows = [[Double]](repeating: [Double](repeating: 0, count: 4), count: m)
        for i in 0..<m { rows[i] = [1, Double(i + 2), i % 2 == 0 ? 1 : 0, 0.5] }
        let lp = ConditioningProblems.make(rows: rows)
        var gate = WorkGate(deadline: .none, checkEvery: 1)
        let report = try await ConditioningAnalyzer.analyze(
            lp, basis: .allLogical(for: lp), primal: nil, context: SolveContext(), options: .init(), budget: nil,
            gate: &gate)
        #expect(report.stoppedBy == nil && report.basisAnalysis == .analyzed)
        // On entry, before the columns, a tick per column, before and after the rows, after
        // the search for parallel rows, before and after the factorization of the basis,
        // before and after the scale factors.
        #expect(gate.checks >= 9 + lp.n, "\(gate.checks) checks")

        // A gate that says stop ends the analysis at its first check.
        var late = WorkGate(deadline: .after(seconds: 0))
        await #expect(throws: StopSignal.deadline) {
            _ = try await ConditioningAnalyzer.analyze(
                lp, basis: nil, primal: nil, context: SolveContext(), options: .init(), budget: nil, gate: &late)
        }
        #expect(late.checks == 1)
    }

    /// The row loops cannot hold the gate (their blocks run on tasks of their own): they are
    /// asked a question every 64 rows and end where they are when the answer is yes.
    @Test func theRowLoopsAskWhetherToStop() {
        let m = 200
        var rows = [[Double]](repeating: [Double](repeating: 0, count: 3), count: m)
        for i in 0..<m { rows[i] = [1, Double(i + 2), 0.5] }
        let lp = ConditioningProblems.make(rows: rows)
        let isBinary = [Bool](repeating: false, count: lp.n)

        var asked = 0
        let whole = ConditioningAnalyzer.rowStatistics(lp, rows: 0..<m, isBinary: isBinary, limit: 100) {
            asked += 1
            return false
        }
        #expect(asked == 4)                                 // rows 0, 64, 128 and 192
        #expect(whole.keys.count == m)
        // The default never stops, and gives the same block.
        #expect(ConditioningAnalyzer.rowStatistics(lp, rows: 0..<m, isBinary: isBinary, limit: 100).keys.count == m)

        asked = 0
        let cut = ConditioningAnalyzer.rowStatistics(lp, rows: 0..<m, isBinary: isBinary, limit: 100) {
            asked += 1
            return asked == 2
        }
        #expect(asked == 2 && cut.keys.count == 64)         // stopped at row 64

        asked = 0
        let pairs = ConditioningAnalyzer.parallelRows(lp, keys: whole.keys) {
            asked += 1
            return false
        }
        #expect(asked == 4 && pairs.isEmpty)
        let none = ConditioningAnalyzer.parallelRows(lp, keys: whole.keys) { true }
        #expect(none.isEmpty)
    }
}
